import Foundation
import FITSwiftSDK

nonisolated enum FitError: LocalizedError {
    case missingRecords, noActiveTime, multipleSports, compressedTimestamp, invalidCRC

    var errorDescription: String? {
        switch self {
        case .missingRecords: return "文件中没有带有效时间戳的运动记录。"
        case .noActiveTime: return "所选区间没有有效计时时长，请扩大裁剪范围。"
        case .multipleSports: return "所选区间跨越多个运动项目，请只裁剪其中一项。"
        case .compressedTimestamp: return "当前 Garmin SDK 不支持此文件的压缩时间戳。"
        case .invalidCRC: return "FIT 文件校验失败，请重新获取原文件。"
        }
    }
}

nonisolated func decodeFIT(_ data: Data) throws -> FitMessages {
    let decoder = FITSwiftSDK.Decoder(stream: FITSwiftSDK.InputStream(data: data))
    let listener = FitListener()
    decoder.addMesgListener(listener)
    do {
        try decoder.read()
    } catch FITSwiftSDK.Decoder.DecoderError.compressedTimestampDataMessageNotSupported {
        throw FitError.compressedTimestamp
    } catch FITSwiftSDK.Decoder.DecoderError.crcFailed {
        throw FitError.invalidCRC
    }
    return listener.fitMessages
}

actor FitParser {
    static let shared = FitParser()

    func parse(data: Data, fileName: String) throws -> WorkoutSession {
        let messages = try decodeFIT(data)
        let heartRates = bufferedHeartRates(messages.hrMesgs)
        var points: [WorkoutPoint] = []
        points.reserveCapacity(messages.recordMesgs.count)
        for (index, record) in messages.recordMesgs.enumerated() {
            guard let time = record.getTimestamp(), time.timestamp > 0,
                  time.timestamp <= UInt32.max - DateTime.unixEpochToFITEpoch else { continue }
            // SDK 21.192 appends the legacy component AFTER any native enhanced
            // value. When it is the only entry, take the original scalar to avoid
            // truncation during component expansion (e.g. 8.049 -> 8.048 m/s).
            func measurement(_ standard: Double?, _ enhanced: Double?, _ field: UInt8) -> Double? {
                if let standard, record.getField(fieldNum: field)?.getRawValue(index: 1) == nil {
                    return standard
                }
                return enhanced ?? standard
            }
            let hr = record.getHeartRate().map(Double.init) ?? heartRates[time.timestamp]
            points.append(WorkoutPoint(
                id: index, timestamp: time.date,
                power: record.getPower().map(Double.init),
                rawSpeedMps: measurement(record.getSpeed(), record.getEnhancedSpeed(), RecordMesg.enhancedSpeedFieldNum),
                heartRate: hr, cadence: record.getCadence().map(Double.init),
                altitude: measurement(record.getAltitude(), record.getEnhancedAltitude(), RecordMesg.enhancedAltitudeFieldNum),
                grade: record.getGrade(), distanceMeters: record.getDistance(),
                temperature: record.getTemperature().map(Double.init),
                latitude: record.getPositionLat(), longitude: record.getPositionLong()
            ))
        }
        points.sort { $0.timestamp < $1.timestamp }
        guard let session = WorkoutSession(fileName: fileName, source: data, points: points,
                                           skippedRecords: messages.recordMesgs.count - points.count)
        else { throw FitError.missingRecords }
        return session
    }

    // Some straps send HR messages separately. Average only samples actually
    // measured in (t-1, t], and never overwrite a device's Record heart rate.
    private func bufferedHeartRates(_ messages: [HrMesg]) -> [UInt32: Double] {
        var anchor: (time: Double, event: Double)?
        var buckets: [UInt32: (sum: Double, count: Double)] = [:]
        for message in messages {
            if let time = message.getTimestamp() {
                anchor = nil
                guard let event = message.getEventTimestamp(index: 0) else { continue }
                anchor = (Double(time.timestamp) + (message.getFractionalTimestamp() ?? 0), event)
            }
            guard let anchor, let events = message.getEventTimestamp(),
                  let bpm = message.getFilteredBpm(), events.count == bpm.count else { continue }
            for (event, rate) in zip(events, bpm) {
                guard let event, let rate else { continue }
                var delta = event - anchor.event
                if delta < -2_097_152 { delta += 4_194_304 }
                guard delta >= 0, let second = UInt32(exactly: ceil(anchor.time + delta)) else { continue }
                buckets[second, default: (0, 0)].sum += Double(rate)
                buckets[second, default: (0, 0)].count += 1
            }
        }
        return buckets.mapValues { ($0.sum / $0.count).rounded() }
    }
}
