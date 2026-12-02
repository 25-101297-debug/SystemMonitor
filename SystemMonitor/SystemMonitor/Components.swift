import SwiftUI
import Charts

enum Fmt {
    static func memory(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .memory)
    }

    static func file(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytesPerSecond), countStyle: .file) + "/s"
    }

    static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let f = DateComponentsFormatter()
        f.allowedUnits = seconds >= 86_400 ? [.day, .hour] : [.hour, .minute]
        f.unitsStyle = .abbreviated
        return f.string(from: seconds) ?? "—"
    }
}

/// Rounded panel with a small labelled header.
struct Card<Content: View>: View {
    let title: String
    let icon: String
    var tint: Color = .accentColor
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// Circular meter with a value in the middle.
struct Ring: View {
    let progress: Double
    let color: Color
    let label: String
    var caption: String? = nil

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: 10)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.6), value: progress)
            VStack(spacing: 0) {
                Text(label)
                    .font(.title3.weight(.bold).monospacedDigit())
                    .contentTransition(.numericText())
                if let caption {
                    Text(caption).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 92, height: 92)
    }
}

/// Small area chart of a rolling history.
struct HistoryChart: View {
    let samples: [Sample]
    let color: Color
    var maxY: Double? = 100
    var height: CGFloat = 90

    var body: some View {
        Chart(samples) { s in
            AreaMark(x: .value("Time", s.id), y: .value("Value", s.value))
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.35), color.opacity(0.02)],
                                                startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
            LineMark(x: .value("Time", s.id), y: .value("Value", s.value))
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 2))
                .interpolationMethod(.monotone)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: 0...(maxY ?? max(samples.map(\.value).max() ?? 1, 1)))
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Thin horizontal bar used for per-core load and storage.
struct Bar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.18))
                Capsule().fill(color)
                    .frame(width: geo.size.width * max(0, min(fraction, 1)))
                    .animation(.easeOut(duration: 0.5), value: fraction)
            }
        }
        .frame(height: height)
    }
}

func loadColor(_ fraction: Double) -> Color {
    switch fraction {
    case ..<0.5: .green
    case ..<0.8: .orange
    default: .red
    }
}
