import Foundation

nonisolated struct WorkoutPoint: Identifiable, Sendable {
    // Index in the original FIT record array, even after sorting or trimming.
    let id: Int
    let timestamp: Date
    let power: Double?
    let rawSpeedMps: Double?
    let heartRate: Double?
    let cadence: Double?
    let altitude: Double?
    let grade: Double?
    let distanceMeters: Double?
    let temperature: Double?
    let latitude: Int32?
    let longitude: Int32?

    var speedKmh: Double? { rawSpeedMps.map { $0 * 3.6 } }
    var hasPosition: Bool { latitude != nil && longitude != nil }
}

nonisolated struct WorkoutSession: Sendable {
    let fileName: String
    let source: Data
    let points: [WorkoutPoint]
    let skippedRecords: Int

    // Keep SDK objects confined to the actor. Data and Array are copy-on-write.
    init?(fileName: String, source: Data, points: [WorkoutPoint], skippedRecords: Int) {
        guard !points.isEmpty else { return nil }
        self.fileName = fileName
        self.source = source
        self.points = points
        self.skippedRecords = skippedRecords
    }

    var startTime: Date { points[0].timestamp }
    var endTime: Date { points[points.count - 1].timestamp }
    var duration: TimeInterval { endTime.timeIntervalSince(startTime) }

    func trimmed(from start: Date, through end: Date) -> WorkoutSession? {
        guard start < end else { return nil }
        let slice = points.filter { start <= $0.timestamp && $0.timestamp <= end }
        guard let first = slice.first, let last = slice.last, first.timestamp < last.timestamp else { return nil }
        return WorkoutSession(fileName: fileName, source: source, points: slice, skippedRecords: skippedRecords)
    }
}
