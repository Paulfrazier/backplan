import SwiftUI

/// One line in, blocks out: "climbing 10-12, lunch 12:30 45m, kids 3pm".
struct DayQuickEntry: View {
    @Environment(PlanStore.self) private var store
    @State private var text = DayQuickEntry.debugText
    @FocusState private var focused: Bool

    var body: some View {
        let parsed = DayLine.parse(text)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                TextField("climbing 10-12, lunch 12:30, kids 3pm", text: $text)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .padding(.horizontal, 12).frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.bpCard))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.bpInk, lineWidth: 2))
                    .accessibilityLabel("What’s on? Separate things with commas")
                Button(action: add) {
                    Text("Add")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 11)
                        .neoPill(fill: .bpPurpleElectric)
                }
                .buttonStyle(.plain)
            }
            ForEach(Array(parsed.enumerated()), id: \.offset) { _, e in
                (Text(e.name).bold().foregroundColor(.bpInk) + Text("  \(DayLine.describe(e))").foregroundColor(.bpMuted))
                    .font(.footnote)
            }
        }
    }

    private func add() {
        let parsed = DayLine.parse(text)
        guard !parsed.isEmpty else { return }
        withAnimation { store.addDayLine(parsed) }
        text = ""
        focused = false
    }

    private static var debugText: String {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-BPDayText"), args.indices.contains(i + 1) { return args[i + 1] }
        #endif
        return ""
    }
}

/// The waking day as one bar, to scale. Tap a block to change it.
struct DayBarView: View {
    let bar: DayBar
    /// Clock minute of now, when the Day is today.
    let now: Int?
    let onTap: (UUID) -> Void
    let onClear: () -> Void

    @AppStorage(DayBar.fromKey) private var from = DayBar.defaultFrom
    @AppStorage(DayBar.toKey) private var to = DayBar.defaultTo
    @State private var editingWindow = false
    @State private var confirmClear = false

    /// KEEP IN SYNC with the web DAY_COLORS.
    static func color(_ index: Int) -> Color {
        [Color(hex: 0xA3E635), Color(hex: 0xC4B5FD), Color(hex: 0xFCD34D), Color(hex: 0x7DD3FC), Color(hex: 0xF9A8D4)][index % 5]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(bar.taken > 0 ? "\(Fmt.duration(bar.taken)) taken" : "Nothing on yet").foregroundStyle(.bpInk)
                Spacer(minLength: 8)
                Text("\(Fmt.duration(bar.free)) free").foregroundStyle(.bpLimeInk)
            }
            .font(.title3.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            GeometryReader { geo in strip(geo.size.width) }
                .frame(height: 56)
                .background(.bpCard)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.bpInk, lineWidth: 2))
            GeometryReader { geo in ticks(geo.size.width) }
                .frame(height: 14)
                .accessibilityHidden(true)

            if let note = bar.note {
                Text(note).font(.footnote).foregroundStyle(.bpMuted).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 18) {
                Button("Day runs \(DayBar.clock(bar.from))–\(DayBar.clock(bar.to))") {
                    withAnimation { editingWindow.toggle() }
                }
                if !bar.segments.isEmpty {
                    Button("Clear day") { confirmClear = true }
                }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.bpPurpleElectric)
            .buttonStyle(.borderless)
            if editingWindow {
                HStack(spacing: 8) {
                    DatePicker("Day starts", selection: time($from), displayedComponents: .hourAndMinute).labelsHidden()
                    Text("to").font(.footnote)
                    DatePicker("Day ends", selection: time($to), displayedComponents: .hourAndMinute).labelsHidden()
                }
            }
        }
        .neoCard()
        .confirmationDialog("Clear everything from your day?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear day", role: .destructive, action: onClear)
            Button("Cancel", role: .cancel) {}
        }
    }

    private func strip(_ width: CGFloat) -> some View {
        let scale = width / CGFloat(bar.hi - bar.lo)
        func x(_ m: Int) -> CGFloat { CGFloat(m - bar.lo) * scale }
        return ZStack(alignment: .topLeading) {
            // Outside the waking day.
            Color(hex: 0xECE9F3).frame(width: x(bar.from))
            Color(hex: 0xECE9F3).frame(width: x(bar.hi) - x(bar.to)).offset(x: x(bar.to))
            ForEach(bar.segments) { s in
                let w = max(2, CGFloat(s.end - s.start) * scale)
                Button { onTap(s.blockID) } label: {
                    ZStack {
                        if s.travel { TravelHatch() } else { Self.color(s.index) }
                        if !s.travel, w >= min(44, CGFloat(s.name.count) * 6 + 6) {
                            Text(s.name).font(.system(size: 11, weight: .bold)).foregroundStyle(.bpInk)
                                .lineLimit(1).padding(.horizontal, 2)
                        }
                    }
                    .frame(width: w, height: 56)
                    .overlay(Rectangle().strokeBorder(s.over ? Color.bpCoral : .bpInk, lineWidth: s.over ? 3 : 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(s.name), \(DayBar.clock(s.start)) to \(DayBar.clock(s.end)), \(Fmt.duration(s.end - s.start))")
                .offset(x: x(s.start))
            }
            if let now, now > bar.lo, now < bar.hi {
                Color.bpCoral.frame(width: 3, height: 56).offset(x: x(now) - 1.5).allowsHitTesting(false)
            }
        }
        .frame(width: width, height: 56, alignment: .topLeading)
    }

    private func ticks(_ width: CGFloat) -> some View {
        let total = bar.hi - bar.lo
        let marks = Array(stride(from: bar.lo, through: bar.hi, by: total > 14 * 60 ? 180 : 120))
        return ZStack(alignment: .topLeading) {
            ForEach(marks, id: \.self) { t in
                let h = (((t % 1440) + 1440) % 1440) / 60, m = ((t % 60) + 60) % 60
                Text("\(h % 12 == 0 ? 12 : h % 12)\(m > 0 ? String(format: ":%02d", m) : "")\(h < 12 ? "a" : "p")")
                    .font(.caption2).monospacedDigit().foregroundStyle(.bpMuted)
                    .frame(width: 44, alignment: t == bar.lo ? .leading : t == bar.hi ? .trailing : .center)
                    .offset(x: CGFloat(t - bar.lo) / CGFloat(total) * width - (t == bar.lo ? 0 : t == bar.hi ? 44 : 22))
            }
        }
    }

    private func time(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { Plan.at(String(format: "%02d:%02d", minutes.wrappedValue / 60, minutes.wrappedValue % 60),
                           on: Calendar.current.startOfDay(for: Date())) },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                minutes.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }
}

private struct TravelHatch: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0xF3F1F7)))
            var p = Path()
            for x in stride(from: -size.height, to: size.width, by: 8) {
                p.move(to: CGPoint(x: x, y: size.height))
                p.addLine(to: CGPoint(x: x + size.height, y: 0))
            }
            ctx.stroke(p, with: .color(Color(hex: 0xB9B4C6)), lineWidth: 3)
        }
    }
}
