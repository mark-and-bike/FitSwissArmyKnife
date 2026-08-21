//
//  ContentView.swift
//  FIT瑞士军刀
//
//  Created by 陈建潮 on 2026/1/18.
//

import SwiftUI
import UniformTypeIdentifiers
import Charts
import Combine

struct WorkoutPoint: Identifiable {
    let id = UUID()
    let timestamp: Date
    let power: Double?
    let speedKmh: Double?
    let rawSpeedMps: Double?
    let heartRate: Double?
    let altitude: Double?
    let grade: Double?
    let distanceMeters: Double?
}

struct WorkoutSession {
    let fileName: String
    let startTime: Date
    let endTime: Date
    let points: [WorkoutPoint]

    var duration: TimeInterval {
        endTime.timeIntervalSince(startTime)
    }
}

enum WorkoutMetric: String, CaseIterable, Identifiable {
    case power = "功率"
    case speed = "速度"
    case heartRate = "心率"
    case altitude = "海拔"
    case grade = "坡度"

    var id: String { rawValue }
}

struct ContentView: View {
    @State private var isImporterPresented = false
    @State private var isExporterPresented = false

    @State private var rawFitData: Data?
    @State private var session: WorkoutSession?
    @State private var parseError: String?

    @State private var exportURL: URL?
    @State private var exportError: String?

    @State private var selectedMetric: WorkoutMetric = .power
    @State private var selectedPoint: WorkoutPoint?

    @State private var isPlaying = false
    @State private var playbackSpeed: Double = 1
    @State private var playbackIndex: Int = 0

    @State private var trimStart: Date?
    @State private var trimEnd: Date?

    private let playbackTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    fileSection

                    if let session {
                        overviewSection(for: session)
                        metricPicker
                        chartSection(for: session)
                        timelineSection(for: session)
                        trimSection(for: session)
                        exportSection(for: session)
                    } else if let parseError {
                        Text(parseError)
                            .foregroundStyle(.red)
                    } else {
                        Text("请先导入一个 FIT 文件以查看运动数据。")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle("FIT 瑞士军刀")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    importButton
                }
            }
        }
        .onReceive(playbackTimer) { _ in
            guard isPlaying, let session else { return }
            guard !session.points.isEmpty else { return }

            let step = max(1, Int(playbackSpeed))
            playbackIndex = min(playbackIndex + step, session.points.count - 1)
            selectedPoint = session.points[playbackIndex]

            if playbackIndex >= session.points.count - 1 {
                isPlaying = false
            }
        }
        .fileImporter(isPresented: $isImporterPresented,
                      allowedContentTypes: [UTType(filenameExtension: "fit") ?? .data],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                loadFitFile(from: url)
            case .failure(let error):
                parseError = "导入失败：" + error.localizedDescription
            }
        }
    }

    private var importButton: some View {
        Button {
            isImporterPresented = true
        } label: {
            Label("导入 FIT 文件", systemImage: "tray.and.arrow.down")
        }
    }

    private var metricPicker: some View {
        Picker("指标", selection: $selectedMetric) {
            ForEach(WorkoutMetric.allCases) { metric in
                Text(metric.rawValue).tag(metric)
            }
        }
        .pickerStyle(.segmented)
    }

    private var fileSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("📁 文件信息")
                .font(.headline)

            if let session {
                Text("文件名：\(session.fileName)")
                    .font(.subheadline)
                Text("数据点数量：\(session.points.count)")
                    .font(.subheadline)
            } else {
                Text("尚未导入文件")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Button(action: { isImporterPresented = true }) {
                Label("从文件应用、邮件或 AirDrop 导入 FIT 文件", systemImage: "doc.badge.plus")
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 4)
        }
    }

    private func overviewSection(for session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("📊 运动数据概览")
                .font(.headline)

            Text("开始时间：\(format(date: session.startTime))")
            Text("结束时间：\(format(date: session.endTime))")
            Text("运动时长：\(format(duration: session.duration))")
        }
    }

    private func chartSection(for session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("📈 时间线图表")
                .font(.headline)

            if session.points.isEmpty {
                Text("当前文件中没有可用的数据点。")
                    .foregroundStyle(.secondary)
            } else {
                Chart(session.points) { point in
                    if let value = value(for: selectedMetric, in: point) {
                        LineMark(
                            x: .value("时间", point.timestamp),
                            y: .value(selectedMetric.rawValue, value)
                        )
                    }
                }
                .frame(height: 220)
            }
        }
    }

    private func timelineSection(for session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("▶️ 时间线播放")
                .font(.headline)

            HStack(spacing: 16) {
                Button {
                    if isPlaying {
                        isPlaying = false
                    } else {
                        if playbackIndex >= session.points.count - 1 {
                            playbackIndex = 0
                        }
                        isPlaying = true
                    }
                } label: {
                    Label(isPlaying ? "暂停" : "播放", systemImage: isPlaying ? "pause.fill" : "play.fill")
                }

                Menu {
                    Button("1x") { playbackSpeed = 1 }
                    Button("2x") { playbackSpeed = 2 }
                    Button("5x") { playbackSpeed = 5 }
                    Button("10x") { playbackSpeed = 10 }
                } label: {
                    Label("速度：\(Int(playbackSpeed))x", systemImage: "speedometer")
                }
            }

            if let selectedPoint {
                VStack(alignment: .leading, spacing: 4) {
                    Text("当前时间：\(format(date: selectedPoint.timestamp))")
                    if let power = selectedPoint.power {
                        Text("功率：\(Int(power)) W")
                    }
                    if let speed = selectedPoint.speedKmh {
                        Text("速度：\(String(format: "%.1f", speed)) km/h")
                    }
                    if let hr = selectedPoint.heartRate {
                        Text("心率：\(Int(hr)) bpm")
                    }
                    if let altitude = selectedPoint.altitude {
                        Text("海拔：\(Int(altitude)) m")
                    }
                    if let grade = selectedPoint.grade {
                        Text("坡度：\(String(format: "%.1f", grade)) %")
                    }
                }
                .font(.subheadline)
                .padding(.top, 4)
            }
        }
    }

    private func trimSection(for session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("✂️ 数据裁剪")
                .font(.headline)

            HStack {
                DatePicker("开始时间", selection: Binding(
                    get: { trimStart ?? session.startTime },
                    set: {
                        trimStart = $0
                        exportURL = nil
                        exportError = nil
                    }
                ),
                in: session.startTime...session.endTime,
                displayedComponents: [.hourAndMinute, .date])

                DatePicker("结束时间", selection: Binding(
                    get: { trimEnd ?? session.endTime },
                    set: {
                        trimEnd = $0
                        exportURL = nil
                        exportError = nil
                    }
                ),
                in: session.startTime...session.endTime,
                displayedComponents: [.hourAndMinute, .date])
            }

            HStack {
                Button("+30 秒") {
                    applyQuickTrim(to: session, seconds: 30)
                }
                Button("+1 分钟") {
                    applyQuickTrim(to: session, seconds: 60)
                }
                Button("+5 分钟") {
                    applyQuickTrim(to: session, seconds: 300)
                }
                Button("+10 分钟") {
                    applyQuickTrim(to: session, seconds: 600)
                }
            }
            .buttonStyle(.bordered)

            if let trimmed = trimmedSession(from: session) {
                Text("预览：数据点 \(trimmed.points.count) 个，时长 \(format(duration: trimmed.duration))")
                    .font(.subheadline)
            } else {
                Text("请设置有效的裁剪时间范围。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func exportSection(for session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("📤 导出裁剪后的 FIT 文件")
                .font(.headline)

            if let trimmed = trimmedSession(from: session) {
                if let exportURL {
                    ShareLink(item: exportURL) {
                        Label("分享/导出 FIT 文件", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button {
                        generateExportFile(from: trimmed)
                    } label: {
                        Label("生成导出文件", systemImage: "doc.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)
                }

                if let exportError {
                    Text(exportError)
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
            } else {
                Text("裁剪结果无效或尚未导入原始 FIT 数据，无法导出。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func loadFitFile(from url: URL) {
        Task {
            // 对于文件应用/邮件/AirDrop 导入的外部文件，需要申请沙盒安全作用域权限
            let securityGranted = url.startAccessingSecurityScopedResource()
            defer {
                if securityGranted {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            
            do {
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                rawFitData = data
                parseError = nil
                exportURL = nil
                exportError = nil
                
                do {
                    let parsedSession = try await FitParser.shared.parse(data: data, fileName: url.lastPathComponent)
                    await MainActor.run {
                        session = parsedSession
                        playbackIndex = 0
                        selectedPoint = session?.points.first
                        trimStart = session?.startTime
                        trimEnd = session?.endTime
                    }
                } catch {
                    await MainActor.run {
                        parseError = "FIT文件解析失败：" + error.localizedDescription
                        session = nil
                    }
                }
            } catch {
                await MainActor.run {
                    let permissionHint = securityGranted ? "" : "（请重试并允许访问该文件）"
                    parseError = "读取文件失败：" + error.localizedDescription + permissionHint
                    session = nil
                    rawFitData = nil
                    exportURL = nil
                    exportError = nil
                }
            }
        }
    }

    private func value(for metric: WorkoutMetric, in point: WorkoutPoint) -> Double? {
        switch metric {
        case .power:
            return point.power
        case .speed:
            return point.speedKmh
        case .heartRate:
            return point.heartRate
        case .altitude:
            return point.altitude
        case .grade:
            return point.grade
        }
    }

    private func format(date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .medium
        return formatter.string(from: date)
    }

    private func format(duration: TimeInterval) -> String {
        let totalSeconds = Int(duration)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }

    private func applyQuickTrim(to session: WorkoutSession, seconds: TimeInterval) {
        let start = trimStart ?? session.startTime
        var end = start.addingTimeInterval(seconds)
        if end > session.endTime {
            end = session.endTime
        }
        trimEnd = end
        exportURL = nil
        exportError = nil
    }

    private func trimmedSession(from session: WorkoutSession) -> WorkoutSession? {
        let start = trimStart ?? session.startTime
        let end = trimEnd ?? session.endTime
        guard start < end else { return nil }

        let filtered = session.points.filter { point in
            point.timestamp >= start && point.timestamp <= end
        }

        guard !filtered.isEmpty else { return nil }

        return WorkoutSession(
            fileName: session.fileName,
            startTime: filtered.first!.timestamp,
            endTime: filtered.last!.timestamp,
            points: filtered
        )
    }

    private func writeFitToTemporaryFile(data: Data, originalFileName: String) throws -> URL {
        let baseName = sanitizeFileBaseName(originalFileName)
        let fileName = baseName.isEmpty ? "trimmed.fit" : "\(baseName)-trimmed.fit"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName, conformingTo: .data)
        try data.write(to: url, options: [.atomic])
        return url
    }

    private func generateExportFile(from trimmed: WorkoutSession) {
        Task {
            do {
                let data = try await FitExporter.shared.encode(session: trimmed)
                let url = try writeFitToTemporaryFile(data: data, originalFileName: trimmed.fileName)
                await MainActor.run {
                    exportURL = url
                    exportError = nil
                }
            } catch {
                await MainActor.run {
                    exportURL = nil
                    exportError = "生成导出文件失败：" + error.localizedDescription
                }
            }
        }
    }

    private func sanitizeFileBaseName(_ fileName: String) -> String {
        let name = (fileName as NSString).deletingPathExtension
        // 只保留较安全的文件名字符，避免分享时出现奇怪的路径/字符问题
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_ ")
        let filteredScalars = name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let filtered = String(filteredScalars).trimmingCharacters(in: .whitespacesAndNewlines)
        return filtered.replacingOccurrences(of: "--", with: "-")
    }
}

#Preview {
    ContentView()
}
