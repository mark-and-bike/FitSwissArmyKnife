import Foundation
import FITSwiftSDK

actor FitExporter {
    static let shared = FitExporter()

    func encode(session: WorkoutSession) throws -> Data {
        let source = try decodeFIT(session.source)
        let start = DateTime(date: session.startTime)
        let end = DateTime(date: session.endTime)
        let parts = source.sessionMesgs.filter {
            ($0.getStartTime()?.timestamp ?? 0) < end.timestamp &&
            ($0.getTimestamp()?.timestamp ?? UInt32.max) > start.timestamp
        }
        guard parts.count <= 1 else { throw FitError.multipleSports }
        let original = parts.first ?? source.sessionMesgs.first
        let sport = original?.getSport() ?? source.sportMesgs.first?.getSport() ?? .cycling
        let subSport = original?.getSubSport() ?? .generic

        let timer = TrimTimer(source.eventMesgs, start: start.timestamp, end: end.timestamp)
        guard timer.duration > 0 else { throw FitError.noActiveTime }
        let encoder = FITSwiftSDK.Encoder()
        let file = source.fileIdMesgs.first ?? FileIdMesg()
        try file.setType(.activity)
        try file.setTimeCreated(start)
        if file.getManufacturer() == nil { try file.setManufacturer(.development) }
        if file.getProduct() == nil { try file.setProduct(0) }
        encoder.write(mesg: file)

        // Describe Connect IQ fields before emitting any message that uses them.
        encoder.write(mesgs: source.developerDataIdMesgs)
        encoder.write(mesgs: source.fieldDescriptionMesgs)
        if let creator = source.deviceInfoMesgs.first(where: { $0.getDeviceIndex() == DeviceIndexValues.creator }) {
            try creator.setTimestamp(start)
            encoder.write(mesg: creator)
        }

        var counters = Counters()
        var events = try timer.timeline(source.eventMesgs, from: start.timestamp, through: end.timestamp)[...]
        for point in session.points {
            let timestamp = DateTime(date: point.timestamp).timestamp
            while let event = events.first, event.time <= timestamp && event.time < end.timestamp {
                encoder.write(mesg: event.message)
                events.removeFirst()
            }

            // Use the original record, not a new message built from chart values.
            // The SDK may have appended expanded components to explicit fields.
            let record = source.recordMesgs[point.id]
            let accumulatedPower = record.getAccumulatedPower()
            record.removeExpandedFields()
            record.removeField(fieldNum: RecordMesg.compressedSpeedDistanceFieldNum)
            record.removeField(fieldNum: RecordMesg.compressedAccumulatedPowerFieldNum)
            if let speed = point.rawSpeedMps {
                try record.setEnhancedSpeed(speed)
                if speed <= 65.534 { try record.setSpeed(speed) }
                else { record.removeField(fieldNum: RecordMesg.speedFieldNum) }
            }
            if let altitude = point.altitude {
                try record.setEnhancedAltitude(altitude)
                if (-500...12606.8).contains(altitude) { try record.setAltitude(altitude) }
                else { record.removeField(fieldNum: RecordMesg.altitudeFieldNum) }
            }
            if let hr = point.heartRate { try record.setHeartRate(UInt8(hr)) }
            try counters.rebase(record, distance: point.distanceMeters, accumulatedPower: accumulatedPower)
            encoder.write(mesg: record)
        }
        for event in events { encoder.write(mesg: event.message) }

        let lap = LapMesg()
        let summary = SessionMesg()
        for message in [lap, summary] as [any ActivitySummary] {
            try message.setMessageIndex(0)
            try message.setEventType(.stop)
            try message.setSport(sport)
            try message.setSubSport(subSport)
            try message.setStartTime(start)
            try message.setTimestamp(end)
            try message.setTotalElapsedTime(session.duration)
            try message.setTotalTimerTime(timer.duration)
            try message.addStats(session.points, distance: counters.distance, seconds: timer.duration)
            if let calories = counters.calories { try message.setTotalCalories(calories) }
        }
        try lap.setEvent(.lap)
        try lap.setLapTrigger(.sessionEnd)
        encoder.write(mesg: lap)
        try summary.setEvent(.session)
        try summary.setFirstLapIndex(0)
        try summary.setNumLaps(1)
        try summary.setTrigger(.activityEnd)
        encoder.write(mesg: summary)

        let activity = ActivityMesg()
        try activity.setTimestamp(end)
        try activity.setTotalTimerTime(timer.duration)
        try activity.setNumSessions(1)
        try activity.setType(.manual)
        try activity.setEvent(.activity)
        try activity.setEventType(.stop)
        if let original = source.activityMesgs.last,
           let local = original.getLocalTimestamp(), let utc = original.getTimestamp(),
           let shifted = UInt32(exactly: Int(end.timestamp) + Int(local) - Int(utc.timestamp)) {
            try activity.setLocalTimestamp(shifted)
        }
        encoder.write(mesg: activity)
        return encoder.close()
    }
}

private nonisolated struct Counters {
    private var firstDistance: Double?
    private var firstCalories: UInt16?
    private var firstPower: UInt32?
    private var firstCycles: UInt32?
    var distance: Double?
    var calories: UInt16?

    mutating func rebase(_ record: RecordMesg, distance meters: Double?, accumulatedPower: UInt32?) throws {
        if let meters {
            let origin = firstDistance ?? meters
            firstDistance = origin
            let value = max(distance ?? 0, meters - origin)
            distance = value
            try record.setDistance(value)
        }
        if let value = record.getCalories() {
            let origin = firstCalories ?? value
            firstCalories = origin
            let delta = value - min(value, origin)
            calories = delta
            try record.setCalories(delta)
        }
        if let value = accumulatedPower {
            let origin = firstPower ?? value
            firstPower = origin
            try record.setAccumulatedPower(value - min(value, origin))
        }
        if let value = record.getTotalCycles() {
            let origin = firstCycles ?? value
            firstCycles = origin
            try record.setTotalCycles(value - min(value, origin))
        }
    }
}

private nonisolated struct TrimTimer {
    struct Change {
        let time: UInt32
        let running: Bool
    }
    var events: [Change] = []
    var duration = 0.0

    init(_ source: [EventMesg], start: UInt32, end: UInt32) {
        let changes = source.compactMap { event -> Change? in
            guard event.getEvent() == .timer, let t = event.getTimestamp()?.timestamp else { return nil }
            switch event.getEventType() {
            case .start: return Change(time: t, running: true)
            case .stop, .stopAll, .stopDisable, .stopDisableAll: return Change(time: t, running: false)
            default: return nil
            }
        }.sorted { $0.time < $1.time }
        var running = changes.last(where: { $0.time <= start })?.running ?? true
        var cursor = start
        if running { events.append(Change(time: start, running: true)) }
        for change in changes where change.time > start && change.time < end && change.running != running {
            if running { duration += Double(change.time - cursor) }
            cursor = change.time
            running = change.running
            events.append(change)
        }
        if running {
            duration += Double(end - cursor)
            events.append(Change(time: end, running: false))
        }
    }
    // Keep timestamped cycling events inside the cut. Timer edges are
    // reconstructed above, so a pause that began before the cut is respected.
    func timeline(_ source: [EventMesg], from start: UInt32, through end: UInt32) throws
        -> [(time: UInt32, message: EventMesg)] {
        var result: [(time: UInt32, message: EventMesg)] = []
        for change in events {
            let event = EventMesg()
            try event.setTimestamp(DateTime(timestamp: change.time))
            try event.setEvent(.timer)
            try event.setEventType(change.running ? .start : .stopAll)
            try event.setEventGroup(0)
            result.append((change.time, event))
        }
        for event in source {
            guard let time = event.getTimestamp()?.timestamp, (start...end).contains(time) else { continue }
            switch event.getEvent() {
            case .frontGearChange, .rearGearChange, .riderPositionChange:
                event.removeExpandedFields()
                result.append((time, event))
            default: continue
            }
        }
        return result.sorted { $0.time < $1.time }
    }
}

// The profile assigns different field numbers to Lap and Session.
// Use their typed setters so both summaries describe exactly the same slice.
private nonisolated protocol ActivitySummary {
    func setMessageIndex(_ value: MessageIndex) throws
    func setStartTime(_ value: DateTime) throws
    func setTimestamp(_ value: DateTime) throws
    func setEventType(_ value: EventType) throws
    func setSport(_ value: Sport) throws
    func setSubSport(_ value: SubSport) throws
    func setTotalElapsedTime(_ value: Double) throws
    func setTotalTimerTime(_ value: Double) throws
    func setTotalDistance(_ value: Double) throws
    func setTotalCalories(_ value: UInt16) throws
    func setStartPositionLat(_ value: Int32) throws
    func setStartPositionLong(_ value: Int32) throws
    func setEndPositionLat(_ value: Int32) throws
    func setEndPositionLong(_ value: Int32) throws
    func setAvgSpeed(_ value: Double) throws
    func setMaxSpeed(_ value: Double) throws
    func setEnhancedAvgSpeed(_ value: Double) throws
    func setEnhancedMaxSpeed(_ value: Double) throws
    func setAvgPower(_ value: UInt16) throws
    func setMaxPower(_ value: UInt16) throws
    func setAvgHeartRate(_ value: UInt8) throws
    func setMaxHeartRate(_ value: UInt8) throws
    func setAvgCadence(_ value: UInt8) throws
    func setMaxCadence(_ value: UInt8) throws
    func setAvgTemperature(_ value: Int8) throws
    func setMaxTemperature(_ value: Int8) throws
}

extension LapMesg: ActivitySummary {}
extension SessionMesg: ActivitySummary {}

private extension ActivitySummary {
    nonisolated func addStats(_ points: [WorkoutPoint], distance: Double?, seconds: Double) throws {
        if let p = points.first(where: \.hasPosition), let lat = p.latitude, let lon = p.longitude {
            try setStartPositionLat(lat)
            try setStartPositionLong(lon)
        }
        if let p = points.last(where: \.hasPosition), let lat = p.latitude, let lon = p.longitude {
            try setEndPositionLat(lat)
            try setEndPositionLong(lon)
        }
        func stats(_ key: KeyPath<WorkoutPoint, Double?>) -> (avg: Double, max: Double)? {
            let values = points.compactMap { $0[keyPath: key] }
            guard let peak = values.max() else { return nil }
            return (values.reduce(0, +) / Double(values.count), peak)
        }
        if let distance { try setTotalDistance(distance) }
        let speeds = stats(\.rawSpeedMps)
        if let avg = distance.map({ $0 / seconds }) ?? speeds?.avg, avg <= 4_294_967.294 {
            try setEnhancedAvgSpeed(avg)
            if avg <= 65.534 { try setAvgSpeed(avg) }
        }
        if let peak = speeds?.max {
            try setEnhancedMaxSpeed(peak)
            if peak <= 65.534 { try setMaxSpeed(peak) }
        }
        if let hr = stats(\.heartRate) {
            try setAvgHeartRate(UInt8(hr.avg.rounded()))
            try setMaxHeartRate(UInt8(hr.max))
        }
        if let cadence = stats(\.cadence) {
            try setAvgCadence(UInt8(cadence.avg.rounded()))
            try setMaxCadence(UInt8(cadence.max))
        }
        if let power = stats(\.power) {
            try setAvgPower(UInt16(power.avg.rounded()))
            try setMaxPower(UInt16(power.max))
        }
        if let temp = stats(\.temperature) {
            try setAvgTemperature(Int8(temp.avg.rounded()))
            try setMaxTemperature(Int8(temp.max))
        }
    }
}
