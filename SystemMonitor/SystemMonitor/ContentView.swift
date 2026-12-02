import SwiftUI

struct ContentView: View {
    @State private var monitor = Monitor()
    @State private var showAbout = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HealthHeader(m: monitor)
                    CPUCard(m: monitor)
                    HStack(alignment: .top, spacing: 14) {
                        MemoryCard(m: monitor)
                        StorageCard(m: monitor)
                    }
                    HStack(alignment: .top, spacing: 14) {
                        BatteryCard(m: monitor)
                        ThermalCard(m: monitor)
                    }
                    NetworkCard(m: monitor)
                    TipsCard(m: monitor)
                    DeviceCard(m: monitor)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .navigationTitle("System Monitor")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAbout = true } label: {
                        Image(systemName: "info.circle")
                    }
                    .accessibilityLabel("Why can't I see other apps?")
                }
            }
            .sheet(isPresented: $showAbout) { AboutView() }
        }
        .onAppear { monitor.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { monitor.start() } else { monitor.stop() }
        }
    }
}

// MARK: - Header

struct HealthHeader: View {
    let m: Monitor

    var body: some View {
        let h = m.health
        HStack(spacing: 14) {
            Image(systemName: h.icon)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(h.color)
                .frame(width: 52, height: 52)
                .background(h.color.opacity(0.15), in: Circle())
                .symbolEffect(.pulse, isActive: h != .good)
            VStack(alignment: .leading, spacing: 2) {
                Text(h.title).font(.title2.weight(.bold))
                Text(m.healthReason).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(h.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .animation(.easeInOut, value: h.title)
    }
}

// MARK: - CPU

struct CPUCard: View {
    let m: Monitor

    var body: some View {
        Card(title: "Processor", icon: "cpu", tint: loadColor(m.cpuTotal)) {
            if m.cpuAvailable {
                HStack(alignment: .firstTextBaseline) {
                    Text(Fmt.percent(m.cpuTotal))
                        .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                        .animation(.default, value: Int(m.cpuTotal * 100))
                    Text("in use").foregroundStyle(.secondary)
                    Spacer()
                    Text("\(m.coreCount) cores").font(.subheadline).foregroundStyle(.secondary)
                }
                HistoryChart(samples: m.cpuHistory, color: loadColor(m.cpuTotal))

                VStack(spacing: 6) {
                    ForEach(Array(m.cores.enumerated()), id: \.offset) { i, load in
                        HStack(spacing: 10) {
                            Text("Core \(i + 1)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 52, alignment: .leading)
                            Bar(fraction: load, color: loadColor(load), height: 6)
                            Text(Fmt.percent(load))
                                .font(.caption.monospacedDigit())
                                .frame(width: 38, alignment: .trailing)
                        }
                    }
                }
                Text("Total for the whole phone. iOS doesn't let apps see usage per app.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("This iOS version doesn't share processor load with apps.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Memory & storage

struct MemoryCard: View {
    let m: Monitor

    var body: some View {
        let f = m.memory?.fraction ?? 0
        Card(title: "Memory", icon: "memorychip", tint: .blue) {
            HStack { Spacer(); Ring(progress: f, color: .blue, label: Fmt.percent(f), caption: "used"); Spacer() }
            if let mem = m.memory {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Fmt.memory(mem.used)) of \(Fmt.memory(mem.total))").font(.subheadline.weight(.semibold))
                    Text("Compressed \(Fmt.memory(mem.compressed))").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct StorageCard: View {
    let m: Monitor

    var body: some View {
        let used = m.storageUsedFraction
        let color: Color = used > 0.95 ? .red : used > 0.9 ? .orange : .purple
        Card(title: "Storage", icon: "internaldrive", tint: color) {
            HStack { Spacer(); Ring(progress: used, color: color, label: Fmt.percent(used), caption: "full"); Spacer() }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Fmt.file(m.storageFree)) free").font(.subheadline.weight(.semibold))
                Text("of \(Fmt.file(m.storageTotal))").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Battery & heat

struct BatteryCard: View {
    let m: Monitor

    private var stateText: String {
        switch m.batteryState {
        case .charging: "Charging"
        case .full: "Fully charged"
        case .unplugged: "On battery"
        default: "Unknown"
        }
    }

    private var icon: String {
        if m.batteryState == .charging || m.batteryState == .full { return "battery.100percent.bolt" }
        switch m.batteryLevel {
        case ..<0.13: return "battery.0percent"
        case ..<0.38: return "battery.25percent"
        case ..<0.63: return "battery.50percent"
        case ..<0.88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    var body: some View {
        let color: Color = m.lowPower ? .yellow : (m.batteryLevel >= 0 && m.batteryLevel < 0.2 ? .red : .green)
        Card(title: "Battery", icon: icon, tint: color) {
            if m.batteryLevel >= 0 {
                Text(Fmt.percent(Double(m.batteryLevel)))
                    .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                Bar(fraction: Double(m.batteryLevel), color: color)
                Text(stateText).font(.subheadline)
                if m.lowPower {
                    Text("Low Power Mode on").font(.caption).foregroundStyle(.yellow)
                }
            } else {
                Text("Not available").foregroundStyle(.secondary)
            }
        }
    }
}

struct ThermalCard: View {
    let m: Monitor

    private var info: (text: String, color: Color, detail: String) {
        switch m.thermal {
        case .nominal: ("Normal", .green, "Running cool")
        case .fair: ("Warm", .yellow, "Nothing to worry about")
        case .serious: ("Hot", .orange, "iOS may slow things down")
        case .critical: ("Very hot", .red, "Let it cool down now")
        @unknown default: ("Unknown", .gray, "")
        }
    }

    var body: some View {
        let i = info
        Card(title: "Temperature", icon: "thermometer.medium", tint: i.color) {
            Text(i.text)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(i.color)
            HStack(spacing: 4) {
                ForEach(0..<4) { level in
                    Capsule()
                        .fill(level <= m.thermal.rawValue ? i.color : i.color.opacity(0.18))
                        .frame(height: 8)
                }
            }
            Text(i.detail).font(.subheadline)
        }
    }
}

// MARK: - Network

struct NetworkCard: View {
    let m: Monitor

    var body: some View {
        Card(title: "Network", icon: "arrow.up.arrow.down", tint: .teal) {
            HStack {
                VStack(alignment: .leading) {
                    Label("Download", systemImage: "arrow.down").font(.caption).foregroundStyle(.secondary)
                    Text(Fmt.rate(m.downRate)).font(.title3.weight(.bold).monospacedDigit())
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Label("Upload", systemImage: "arrow.up").font(.caption).foregroundStyle(.secondary)
                    Text(Fmt.rate(m.upRate)).font(.title3.weight(.bold).monospacedDigit())
                }
            }
            HistoryChart(samples: m.netHistory, color: .teal, maxY: nil, height: 70)
            Text("Since you opened this screen: \(Fmt.file(Int64(clamping: m.sessionDown))) down, \(Fmt.file(Int64(clamping: m.sessionUp))) up")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Tips

struct TipsCard: View {
    let m: Monitor
    @Environment(\.openURL) private var openURL

    var body: some View {
        Card(title: "Optimise", icon: "wand.and.stars", tint: .indigo) {
            ForEach(m.tips) { tip in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: tip.icon)
                        .font(.title3)
                        .foregroundStyle(color(tip.level))
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tip.title).font(.subheadline.weight(.semibold))
                        Text(tip.detail).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if tip.id != m.tips.last?.id { Divider() }
            }
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                Label("Open Settings", systemImage: "gear")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
            .controlSize(.large)
            .padding(.top, 4)
        }
    }

    private func color(_ level: Tip.Level) -> Color {
        switch level {
        case .info: .indigo
        case .warning: .orange
        case .alert: .red
        }
    }
}

// MARK: - Device

struct DeviceCard: View {
    let m: Monitor

    var body: some View {
        Card(title: "This iPhone", icon: "iphone", tint: .gray) {
            row("Model", m.model)
            row("iOS", UIDevice.current.systemVersion)
            row("Memory", Fmt.memory(m.memory?.total ?? ProcessInfo.processInfo.physicalMemory))
            row("On since restart", Fmt.duration(m.uptime))
            row("This app is using", Fmt.memory(m.memory?.appFootprint ?? 0))
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(.subheadline)
    }
}

// MARK: - About

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Apple keeps every app in its own sandbox. No app from the App Store can list other running apps, see their processor use, or close them. Apps that claim to \"boost\" or \"clean\" an iPhone can't actually do it.")
                } header: { Text("Why can't I see each app?") }

                Section {
                    Text("iOS freezes apps you're not using and frees their memory on its own. Force-closing them makes them start from scratch next time, which usually uses more battery, not less.")
                } header: { Text("Do I need to close apps?") }

                Section {
                    Label("Settings › Battery shows which apps used the most power.", systemImage: "battery.75percent")
                    Label("Swipe an app up in the app switcher only if it's frozen or misbehaving.", systemImage: "rectangle.stack")
                    Label("Restart your iPhone every so often.", systemImage: "arrow.clockwise")
                    Label("Keep at least 10% of storage free.", systemImage: "internaldrive")
                    Label("Install iOS updates; they fix battery and speed bugs.", systemImage: "arrow.down.circle")
                } header: { Text("What actually helps") }

                Section {
                    Text("Total processor and memory load, storage, battery, temperature and network speed. It updates every second while the app is open and stops when you leave it, so it doesn't drain your battery.")
                } header: { Text("What this app measures") }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

#Preview {
    ContentView()
}
