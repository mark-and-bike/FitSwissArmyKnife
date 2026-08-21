import Foundation
import FITSwiftSDK

enum FitParserError: Error {
    case decodeFailed(String)
}

/// 使用 Garmin 官方 FIT Swift SDK 解析 FIT 文件，并转换为应用内的 WorkoutSession / WorkoutPoint
actor FitParser {
    static let shared = FitParser()

    private init() {}

    func parse(data: Data, fileName: String) async throws -> WorkoutSession {
        // 根据官方示例（DecoderMesgBroadcasterTests）进行适配：
        // 1. 创建 InputStream + Decoder
        // 2. 使用 MesgBroadcaster + FitListener 收集 Record 消息
        // 3. 将 Record 中的时间、功率、速度、心率、海拔、坡度等字段映射到 WorkoutPoint

        // Decoder 期望 FITSwiftSDK.InputStream，这里用模块前缀消除与 Foundation.InputStream 的歧义
        let stream = FITSwiftSDK.InputStream(data: data)
        let decoder = FITSwiftSDK.Decoder(stream: stream)

        let broadcaster = FITSwiftSDK.MesgBroadcaster()
        let collector = RecordCollector()
        broadcaster.addListener(collector as FITSwiftSDK.RecordMesgListener)
        
        // 先将broadcaster添加为decoder的消息监听器
        decoder.addMesgListener(broadcaster)
        
        // 然后开始解码，这样消息会被正确传递给collector
        // Decoder.read() 为同步阻塞方法，此处无需等待异步结果
        try decoder.read()
        
        let points = await collector.points
        guard let first = points.first, let last = points.last else {
            throw FitParserError.decodeFailed("解析后没有有效数据点")
        }

        return WorkoutSession(
            fileName: fileName,
            startTime: first.timestamp,
            endTime: last.timestamp,
            points: points
        )
    }
}

/// 负责把 FITSwiftSDK 的 Record 消息转换成 WorkoutPoint
class RecordCollector: FITSwiftSDK.FitListener, FITSwiftSDK.RecordMesgListener {
    private var _points: [WorkoutPoint] = []
    private let pointsLock = NSLock()
    
    var points: [WorkoutPoint] {
        pointsLock.lock()
        defer { pointsLock.unlock() }
        return _points
    }
    
    nonisolated override init() {}

    nonisolated func onMesg(_ mesg: RecordMesg) {
        // 根据 SDK 示例，用 getter 获取各字段值
        let timestamp = mesg.getTimestamp()?.date ?? Date()
        let power = mesg.getPower().map { Double($0) }
        let speedMps = mesg.getSpeed().map { Double($0) }           // FIT 标准单位 m/s
        let speedKmh = speedMps.map { $0 * 3.6 }
        let heartRate = mesg.getHeartRate().map { Double($0) }
        let altitude = mesg.getAltitude().map { Double($0) }
        let grade = mesg.getGrade().map { Double($0) }
        let distance = mesg.getDistance().map { Double($0) }        // FIT 标准单位 米

        let point = WorkoutPoint(
            timestamp: timestamp,
            power: power,
            speedKmh: speedKmh,
            rawSpeedMps: speedMps,
            heartRate: heartRate,
            altitude: altitude,
            grade: grade,
            distanceMeters: distance
        )
        pointsLock.lock()
        defer { pointsLock.unlock() }
        _points.append(point)
    }
}

enum FitExporterError: Error {
    case emptyPoints
}

/// 将裁剪后的 WorkoutSession 重新编码为 FIT 数据
actor FitExporter {
    static let shared = FitExporter()
    
    private init() {}
    
    func encode(session: WorkoutSession) throws -> Data {
        guard !session.points.isEmpty else {
            throw FitExporterError.emptyPoints
        }
        
        let encoder = FITSwiftSDK.Encoder()
        let firstDistance = session.points.compactMap { $0.distanceMeters }.first
        
        // FileId 描述文件元信息，便于其它工具识别
        let fileId = FITSwiftSDK.FileIdMesg()
        try? fileId.setType(.activity)
        try? fileId.setManufacturer(.development)
        try? fileId.setTimeCreated(DateTime(date: session.startTime))
        encoder.write(mesg: fileId)
        
        // Session 概要信息
        let sessionMesg = FITSwiftSDK.SessionMesg()
        try? sessionMesg.setStartTime(DateTime(date: session.startTime))
        try? sessionMesg.setTimestamp(DateTime(date: session.endTime))
        let duration = session.endTime.timeIntervalSince(session.startTime)
        try? sessionMesg.setTotalElapsedTime(duration)
        try? sessionMesg.setTotalTimerTime(duration)
        if let firstDistance, let lastDistance = session.points.compactMap({ $0.distanceMeters }).last {
            let distanceDelta = max(0, lastDistance - firstDistance)
            try? sessionMesg.setTotalDistance(distanceDelta)
        }
        try? sessionMesg.setSport(.cycling)          // 给一个常见运动类型，便于解析工具识别
        try? sessionMesg.setSubSport(.generic)
        try? sessionMesg.setNumLaps(1)
        encoder.write(mesg: sessionMesg)
        
        // Lap 信息（很多解析工具期望至少一个 Lap）
        let lapMesg = FITSwiftSDK.LapMesg()
        try? lapMesg.setStartTime(DateTime(date: session.startTime))
        try? lapMesg.setTimestamp(DateTime(date: session.endTime))
        try? lapMesg.setTotalElapsedTime(duration)
        try? lapMesg.setTotalTimerTime(duration)
        if let firstDistance, let lastDistance = session.points.compactMap({ $0.distanceMeters }).last {
            let distanceDelta = max(0, lastDistance - firstDistance)
            try? lapMesg.setTotalDistance(distanceDelta)
        }
        encoder.write(mesg: lapMesg)
        
        // 逐条写入 Record
        for point in session.points {
            let record = FITSwiftSDK.RecordMesg()
            try? record.setTimestamp(DateTime(date: point.timestamp))
            
            if let power = point.power {
                let value = UInt16(clamping: Int(power.rounded()))
                try? record.setPower(value)
            }
            if let speedMps = point.rawSpeedMps {
                try? record.setSpeed(speedMps)
            } else if let speedKmh = point.speedKmh {
                try? record.setSpeed(speedKmh / 3.6) // 兜底：界面用 km/h，导出转回 m/s
            }
            if let heartRate = point.heartRate {
                let value = UInt8(clamping: Int(heartRate.rounded()))
                try? record.setHeartRate(value)
            }
            if let altitude = point.altitude {
                try? record.setAltitude(altitude)
            }
            if let grade = point.grade {
                try? record.setGrade(grade)
            }
            if let distance = point.distanceMeters {
                if let firstDistance {
                    try? record.setDistance(max(0, distance - firstDistance))
                } else {
                    try? record.setDistance(distance)
                }
            }
            
            encoder.write(mesg: record)
        }
        
        // Activity 总结（用来封闭文件，部分工具依赖）
        let activityMesg = FITSwiftSDK.ActivityMesg()
        try? activityMesg.setTimestamp(DateTime(date: session.endTime))
        try? activityMesg.setTotalTimerTime(duration)
        try? activityMesg.setNumSessions(1)
        try? activityMesg.setType(.manual)
        encoder.write(mesg: activityMesg)
        
        return encoder.close()
    }
}
