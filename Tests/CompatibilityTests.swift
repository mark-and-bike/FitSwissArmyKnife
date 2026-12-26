import Foundation
import FITSwiftSDK
import Testing
@testable import FitCore

// Synthetic sensor readings only. No private ride data is needed.
private func fixture(gps: Bool = true) throws -> Data {
    let encoder = FITSwiftSDK.Encoder()
    let file = FileIdMesg()
    try file.setType(.activity)
    try file.setManufacturer(.igpsport)
    try file.setProduct(42)
    try file.setSerialNumber(1234)
    try file.setTimeCreated(DateTime(timestamp: 1_100_000_000))
    encoder.write(mesg: file)
    for i in 0...10 {
        let time = DateTime(timestamp: 1_100_000_000 + UInt32(i))
        if [0, 3, 6, 10].contains(i) {
            let event = EventMesg()
            try event.setEvent(.timer)
            try event.setEventType(i == 0 || i == 6 ? .start : .stopAll)
            try event.setTimestamp(time)
            encoder.write(mesg: event)
        }
        let record = RecordMesg()
        try record.setTimestamp(time)
        if gps {
            try record.setPositionLat(0)
            try record.setPositionLong(Int32(-100 - i))
        }
        try record.setDistance(500 + Double(i) * 5)
        try record.setCadence(UInt8(i))
        try record.setTemperature(-5)
        try record.setPower(UInt16(100 + i))
        if i != 4 { try record.setHeartRate(UInt8(130 + i)) }
        if i != 1 {
            try record.setSpeed(8.049)
            try record.setAltitude(40)
        }
        if i < 3 {
            try record.setEnhancedSpeed(10)
            try record.setEnhancedAltitude(-4.2)
        }
        if i == 8 { try record.setEnhancedSpeed(70) }
        encoder.write(mesg: record)
    }
    encoder.write(mesg: RecordMesg()) // no timestamp
    let session = SessionMesg()
    try session.setSport(.cycling)
    try session.setSubSport(.road)
    encoder.write(mesg: session)
    return encoder.close()
}

@Test func trimAndReopen() async throws {
    let ride = try await FitParser.shared.parse(data: fixture(), fileName: "sample.fit")
    #expect(ride.skippedRecords == 1)
    #expect(ride.points.count == 11)
    #expect(ride.points[1].rawSpeedMps == 10)
    #expect(ride.points[2].rawSpeedMps == 10)
    #expect(ride.points[3].rawSpeedMps == 8.049)
    #expect(ride.points[4].heartRate == nil)
    let part = try #require(ride.trimmed(from: ride.points[1].timestamp, through: ride.points[9].timestamp))
    let data = try await FitExporter.shared.encode(session: part)
    let messages = try decodeFIT(data)
    let records = messages.recordMesgs
    #expect(records.count == 9)
    #expect(records.first?.getPositionLat() == 0)
    #expect(records.last?.getPositionLong() == -109)
    #expect(records.first?.getDistance() == 0)
    #expect(records.last?.getDistance() == 40)
    #expect(records.first?.getSpeed() == 10)
    #expect(records[7].getSpeed() == nil)
    #expect(records[7].getEnhancedSpeed() == 70)
    #expect(records.first?.getTemperature() == -5)
    #expect(records[3].getHeartRate() == nil)
    #expect(messages.fileIdMesgs.first?.getManufacturer() == .igpsport)
    #expect(messages.fileIdMesgs.first?.getSerialNumber() == 1234)
    #expect(messages.eventMesgs.compactMap { $0.getEventType() } == [.start, .stopAll, .start, .stopAll])
    #expect(messages.lapMesgs.first?.getTotalTimerTime() == 5)
    #expect(messages.lapMesgs.first?.getTotalDistance() == 40)
    #expect(messages.sessionMesgs.first?.getTotalElapsedTime() == 8)
    #expect(messages.sessionMesgs.first?.getAvgSpeed() == 8)
    #expect(messages.sessionMesgs.first?.getAvgPower() == 105)
    #expect(messages.sessionMesgs.first?.getMaxCadence() == 9)
    #expect(messages.sessionMesgs.first?.getSubSport() == .road)
    #expect(messages.activityMesgs.first?.getTotalTimerTime() == 5)
    let reopened = try await FitParser.shared.parse(data: data, fileName: "trimmed.fit")
    #expect(reopened.points.map(\.rawSpeedMps) == part.points.map(\.rawSpeedMps))
    #expect(reopened.points.map(\.altitude) == part.points.map(\.altitude))
}

@Test func indoorAndPausedIntervals() async throws {
    let ride = try await FitParser.shared.parse(data: fixture(gps: false), fileName: "indoor.fit")
    let points = ride.points
    #expect(ride.trimmed(from: points[1].timestamp, through: points[1].timestamp) == nil)
    let pause = try #require(ride.trimmed(from: points[4].timestamp, through: points[5].timestamp))
    await #expect(throws: FitError.noActiveTime) { try await FitExporter.shared.encode(session: pause) }
    let part = try #require(ride.trimmed(from: points[4].timestamp, through: points[9].timestamp))
    let data = try await FitExporter.shared.encode(session: part)
    let messages = try decodeFIT(data)
    #expect(messages.sessionMesgs.first?.getTotalTimerTime() == 3)
    #expect(messages.recordMesgs.allSatisfy { $0.getPositionLat() == nil && $0.getPositionLong() == nil })
}

@Test func rejectDamagedFile() throws {
    var data = try fixture()
    data[data.count - 1] ^= 1
    #expect(throws: FitError.invalidCRC) { try decodeFIT(data) }
}

// Optional local regression. Keep real GPS tracks outside the checkout.
@Test(.enabled(if: ProcessInfo.processInfo.environment["FIT_SAMPLE_DIR"] != nil))
func localActivityFiles() async throws {
    let path = try #require(ProcessInfo.processInfo.environment["FIT_SAMPLE_DIR"])
    let urls = try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: path),
        includingPropertiesForKeys: nil).filter { $0.pathExtension.lowercased() == "fit" }
    try #require(!urls.isEmpty)
    for url in urls {
        let ride = try await FitParser.shared.parse(data: Data(contentsOf: url), fileName: url.lastPathComponent)
        let start = ride.points[ride.points.count / 5].timestamp
        let end = ride.points[ride.points.count * 4 / 5].timestamp
        let cut = try #require(ride.trimmed(from: start, through: end))
        let data = try await FitExporter.shared.encode(session: cut)
        let result = try decodeFIT(data)
        try #require(result.recordMesgs.count == cut.points.count)
        #expect(result.lapMesgs.count == 1 && result.sessionMesgs.count == 1 && result.activityMesgs.count == 1)
        #expect(result.sessionMesgs.first?.getTotalElapsedTime() == cut.duration)
        #expect(result.recordMesgs.compactMap { $0.getDistance() }.first.map { $0 == 0 } ?? true)
        for (point, record) in zip(cut.points, result.recordMesgs) {
            let same = point.timestamp == record.getTimestamp()?.date &&
                point.latitude == record.getPositionLat() && point.longitude == record.getPositionLong() &&
                point.power == record.getPower().map(Double.init) && point.cadence == record.getCadence().map(Double.init) &&
                point.rawSpeedMps == record.getEnhancedSpeed() && point.altitude == record.getEnhancedAltitude() &&
                point.heartRate == record.getHeartRate().map(Double.init)
            try #require(same, "Record mismatch at source index \(point.id)")
        }
        print("Verified \(cut.points.count) records, \(cut.points.count(where: \.hasPosition)) with GPS.")
    }
}
