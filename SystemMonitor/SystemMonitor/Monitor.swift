import Foundation
import Observation
import SwiftUI
import UIKit

struct Sample: Identifiable {
    let id: Int
    let value: Double
}

struct Tip: Identifiable {
    enum Level { case info, warning, alert }
    let id: String
    let icon: String
    let title: String
    let detail: String
    let level: Level
}

enum HealthStatus {
    case good, busy, attention

    var title: String {
        switch self {
        case .good: "Running well"
        case .busy: "Working hard"
        case .attention: "Needs attention"
        }
    }

    var color: Color {
        switch self {
        case .good: .green
        case .busy: .orange
        case .attention: .red
        }
    }

    var icon: String {
        switch self {
        case .good: "checkmark.seal.fill"
        case .busy: "gauge.with.needle.fill"
        case .attention: "exclamationmark.triangle.fill"
        }
    }
}

/// Polls the system once a second while the app is on screen and keeps a
/// short history for the charts.
@MainActor
@Observable
final class Monitor {
    static let historyLength = 60

    // CPU
    var cpuAvailable = true
    var cpuTotal: Double = 0
    var cores: [Double] = []
    var cpuHistory: [Sample] = []

    // Memory
    var memory: MemoryInfo?
    var memHistory: [Sample] = []

    // Storage
    var storageTotal: Int64 = 0
    var storageFree: Int64 = 0

    // Power & heat
    var batteryLevel: Float = -1
    var batteryState: UIDevice.BatteryState = .unknown
    var lowPower = false
    var thermal: ProcessInfo.ThermalState = .nominal

    // Network (bytes per second)
    var downRate: Double = 0
    var upRate: Double = 0
    var netHistory: [Sample] = []
    var sessionDown: UInt64 = 0
    var sessionUp: UInt64 = 0

    // Device
    var uptime: TimeInterval = 0
    let model = SystemReader.modelIdentifier()
    let coreCount = ProcessInfo.processInfo.activeProcessorCount

    @ObservationIgnored private var lastTicks: [CPUTicks] = []
    @ObservationIgnored private var lastNet: NetCounters?
    @ObservationIgnored private var lastNetTime = Date()
    @ObservationIgnored private var tick = 0
    @ObservationIgnored private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        UIDevice.current.isBatteryMonitoringEnabled = true
        lastTicks = SystemReader.cpuTicks()
        lastNet = nil
        refresh(full: true)
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh(full: false) }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func refresh(full: Bool) {
        tick += 1
        readCPU()
        readMemory()
        readNetwork()
        readPower()
        uptime = ProcessInfo.processInfo.systemUptime
        if full || tick % 10 == 0 { readStorage() }
    }

    private func append(_ value: Double, to history: inout [Sample]) {
        history.append(Sample(id: tick, value: value))
        if history.count > Self.historyLength {
            history.removeFirst(history.count - Self.historyLength)
        }
    }

    private func readCPU() {
        let ticks = SystemReader.cpuTicks()
        guard !ticks.isEmpty else { cpuAvailable = false; return }
        defer { lastTicks = ticks }
        guard ticks.count == lastTicks.count else { return }

        var busyAll: UInt64 = 0
        var totalAll: UInt64 = 0
        var perCore: [Double] = []
        for (old, new) in zip(lastTicks, ticks) {
            let d = new.delta(since: old)
            busyAll += d.busy
            totalAll += d.total
            perCore.append(d.total == 0 ? 0 : Double(d.busy) / Double(d.total))
        }
        guard totalAll > 0 else { return }
        cpuTotal = Double(busyAll) / Double(totalAll)
        cores = perCore
        append(cpuTotal * 100, to: &cpuHistory)
    }

    private func readMemory() {
        guard let m = SystemReader.memory() else { return }
        memory = m
        append(m.fraction * 100, to: &memHistory)
    }

    private func readStorage() {
        guard let s = SystemReader.storage() else { return }
        storageTotal = s.total
        storageFree = s.free
    }

    private func readNetwork() {
        let now = Date()
        let counters = SystemReader.network()
        defer { lastNet = counters; lastNetTime = now }
        guard let old = lastNet else { return }
        let seconds = max(now.timeIntervalSince(lastNetTime), 0.1)
        // Counters can wrap or reset when an interface reconnects: treat that as zero.
        let down = counters.totalIn >= old.totalIn ? counters.totalIn - old.totalIn : 0
        let up = counters.totalOut >= old.totalOut ? counters.totalOut - old.totalOut : 0
        sessionDown += down
        sessionUp += up
        downRate = Double(down) / seconds
        upRate = Double(up) / seconds
        append(downRate, to: &netHistory)
    }

    private func readPower() {
        batteryLevel = UIDevice.current.batteryLevel
        batteryState = UIDevice.current.batteryState
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        thermal = ProcessInfo.processInfo.thermalState
    }

    // MARK: Derived

    var storageUsedFraction: Double {
        storageTotal == 0 ? 0 : 1 - Double(storageFree) / Double(storageTotal)
    }

    /// Average CPU over the last 10 seconds, so one spike doesn't flip the status.
    var recentCPU: Double {
        let recent = cpuHistory.suffix(10)
        guard !recent.isEmpty else { return cpuTotal * 100 }
        return recent.map(\.value).reduce(0, +) / Double(recent.count)
    }

    var health: HealthStatus {
        if thermal == .serious || thermal == .critical { return .attention }
        if storageTotal > 0 && storageUsedFraction > 0.95 { return .attention }
        if recentCPU > 70 || thermal == .fair { return .busy }
        if storageTotal > 0 && storageUsedFraction > 0.9 { return .busy }
        return .good
    }

    var healthReason: String {
        switch thermal {
        case .critical: return "Your iPhone is very hot. Let it cool down."
        case .serious: return "Your iPhone is hot and may slow itself down."
        default: break
        }
        if storageTotal > 0 && storageUsedFraction > 0.95 { return "Storage is almost full." }
        if recentCPU > 70 { return "The processor has been busy for a while." }
        if thermal == .fair { return "Your iPhone is a little warm." }
        if storageTotal > 0 && storageUsedFraction > 0.9 { return "Storage is getting full." }
        return "No problems found right now."
    }

    var tips: [Tip] {
        var list: [Tip] = []

        switch thermal {
        case .serious, .critical:
            list.append(Tip(id: "heat", icon: "thermometer.sun.fill",
                            title: "Let your iPhone cool down",
                            detail: "Take it out of direct sun or its case, stop charging for a while, and close games or the camera. iOS slows the processor when it's hot.",
                            level: .alert))
        case .fair:
            list.append(Tip(id: "warm", icon: "thermometer.medium",
                            title: "Running warm",
                            detail: "Normal while charging, gaming or using GPS. If it stays warm while idle, check Settings › Battery for an app using lots of power.",
                            level: .info))
        default: break
        }

        if storageTotal > 0 && storageUsedFraction > 0.9 {
            list.append(Tip(id: "storage", icon: "externaldrive.fill.badge.exclamationmark",
                            title: "Free up storage",
                            detail: "Below 10% free, iOS has less room to work and can feel slower. Go to Settings › General › iPhone Storage to offload apps you rarely use and clear large videos.",
                            level: storageUsedFraction > 0.95 ? .alert : .warning))
        }

        if recentCPU > 70 {
            list.append(Tip(id: "cpu", icon: "cpu.fill",
                            title: "Processor busy for a while",
                            detail: "To see which app is responsible, open Settings › Battery and look at activity by app. You can close an app yourself by swiping it up in the app switcher.",
                            level: .warning))
        }

        if batteryLevel >= 0 && batteryLevel < 0.2 && !lowPower && batteryState != .charging {
            list.append(Tip(id: "battery", icon: "battery.25percent",
                            title: "Turn on Low Power Mode",
                            detail: "Battery is under 20%. Low Power Mode cuts background activity. Turn it on in Control Center or Settings › Battery.",
                            level: .warning))
        }

        if uptime > 7 * 24 * 3600 {
            list.append(Tip(id: "restart", icon: "arrow.clockwise.circle.fill",
                            title: "Restart your iPhone",
                            detail: "It's been on for over a week. A restart clears memory and stuck background tasks, which is the safest way to \"clean up\" an iPhone.",
                            level: .info))
        }

        list.append(Tip(id: "perapp", icon: "list.bullet.rectangle",
                        title: "See which apps use the most",
                        detail: "Settings › Battery shows each app's activity over the last 24 hours and 10 days. It's the only per-app view iOS provides.",
                        level: .info))

        list.append(Tip(id: "background", icon: "arrow.triangle.2.circlepath",
                        title: "Limit Background App Refresh",
                        detail: "Settings › General › Background App Refresh lets you stop apps you don't need from updating in the background.",
                        level: .info))

        return list
    }
}
