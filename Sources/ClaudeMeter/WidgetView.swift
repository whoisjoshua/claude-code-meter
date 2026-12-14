import SwiftUI
import Charts
import AppKit

extension Color {
    static let claude = Color(red: 0.851, green: 0.467, blue: 0.341)   // #D97757
    static let claudeSoft = Color(red: 0.851, green: 0.467, blue: 0.341).opacity(0.18)
}

func meterColor(_ pct: Double) -> Color {
    switch pct {
    case 90...: return Color(red: 0.90, green: 0.30, blue: 0.28)
    case 75..<90: return Color(red: 0.93, green: 0.65, blue: 0.25)
    default: return .claude
    }
}

func compactNumber(_ n: Int) -> String {
    let d = Double(n)
    switch d {
    case 1_000_000_000...: return String(format: "%.1fB", d / 1_000_000_000)
    case 1_000_000...: return String(format: "%.1fM", d / 1_000_000)
    case 1_000...: return String(format: "%.1fK", d / 1_000)
    default: return "\(n)"
    }
}

func resetText(_ date: Date?, now: Date) -> String {
    guard let date else { return "" }
    let secs = date.timeIntervalSince(now)
    if secs <= 0 { return "Resetting…" }
    if secs < 24 * 3600 {
        let h = Int(secs) / 3600, m = (Int(secs) % 3600) / 60
        return h > 0 ? "Resets in \(h)h \(m)m" : "Resets in \(m)m"
    }
    let f = DateFormatter()
    f.dateFormat = "EEE h:mm a"
    return "Resets \(f.string(from: date))"
}

// MARK: - Blur background that samples the desktop behind the window

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

// MARK: - Widget

struct WidgetView: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            VStack(alignment: .leading, spacing: 14) {
                header
                accountSection(now: ctx.date)
                Divider().opacity(0.5)
                localSection
                footer(now: ctx.date)
            }
            .padding(18)
            .frame(width: 300)
        }
        .background(VisualEffectBackground())
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
        )
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkle")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.claude)
            Text("Claude Usage")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
            if let plan = store.account?.plan {
                Text(plan.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(Color.claudeSoft))
                    .foregroundStyle(Color.claude)
            }
            Spacer()
            Button { store.refresh() } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .rotationEffect(.degrees(store.isRefreshing ? 360 : 0))
                    .animation(store.isRefreshing ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default,
                               value: store.isRefreshing)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Refresh now")
        }
    }

    @ViewBuilder
    private func accountSection(now: Date) -> some View {
        if let error = store.accountError, store.account == nil {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else if let account = store.account {
            VStack(spacing: 12) {
                ForEach(account.limits) { LimitRow(limit: $0, now: now) }
            }
            if let error = store.accountError {
                Text(error).font(.system(size: 10)).foregroundStyle(.orange)
            }
        } else {
            HStack { ProgressView().controlSize(.small); Text("Loading…").foregroundStyle(.secondary) }
                .font(.system(size: 11))
        }
    }

    @ViewBuilder
    private var localSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CLAUDE CODE · THIS MAC")
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
            if let local = store.local {
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(compactNumber(local.today.totalTokens))
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("tokens today")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(compactNumber(local.today.outputTokens)) out")
                        Text("\(local.today.messages) responses")
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                }
                WeekChart(days: local.days)
                    .frame(height: 54)
            } else {
                ProgressView().controlSize(.small)
            }
        }
    }

    private func footer(now: Date) -> some View {
        HStack {
            if let at = store.account?.fetchedAt {
                Text("Updated \(at.formatted(.relative(presentation: .named)))")
            }
            Spacer()
            Text("Drag to move · right-click for options")
        }
        .font(.system(size: 9))
        .foregroundStyle(.tertiary)
    }
}

struct LimitRow: View {
    let limit: UsageLimit
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(limit.label).font(.system(size: 12, weight: .medium))
                Spacer()
                Text("\(Int(limit.utilization.rounded()))%")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(meterColor(limit.utilization))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.1))
                    Capsule()
                        .fill(LinearGradient(colors: [meterColor(limit.utilization).opacity(0.75),
                                                      meterColor(limit.utilization)],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, geo.size.width * min(limit.utilization, 100) / 100))
                }
            }
            .frame(height: 6)
            .animation(.easeOut(duration: 0.6), value: limit.utilization)
            Text(resetText(limit.resetsAt, now: now))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }
}

struct WeekChart: View {
    let days: [DayUsage]

    var body: some View {
        Chart(days) { d in
            BarMark(
                x: .value("Day", d.day, unit: .day),
                y: .value("Tokens", d.totalTokens)
            )
            .cornerRadius(3)
            .foregroundStyle(Calendar.current.isDateInToday(d.day) ? Color.claude : Color.claude.opacity(0.4))
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                    .font(.system(size: 9))
            }
        }
    }
}
