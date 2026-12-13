import SwiftUI

/// Reusable routines you clear each time. List of cards -> run screen.
struct ChecklistsView: View {
    @Environment(ChecklistStore.self) private var store
    @Environment(PlanStore.self) private var plans
    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [String] = []
    /// Id to open straight into edit mode (a freshly made checklist).
    @State private var editOnOpen: String?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    Text("Tick things off as you go. The ones left stay on top, so you always know what's missing.")
                        .font(.subheadline)
                        .foregroundStyle(.bpMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // The list you're about to need comes first; the rest keep your order.
                    let now = Date()
                    let rows = store.lists.map { l -> (list: Checklist, when: ChecklistWhen?, soon: Bool) in
                        let w = ChecklistWhen.make(l, plans: plans, now: now)
                        return (l, w, w?.isSoon(for: l, now: now) ?? false)
                    }
                    let ordered = rows.filter(\.soon).sorted { $0.when!.date < $1.when!.date } + rows.filter { !$0.soon }
                    ForEach(ordered, id: \.list.id) { row in
                        NavigationLink(value: row.list.id) { card(row.list, when: row.when, soon: row.soon) }
                            .buttonStyle(.plain)
                    }
                    Button {
                        let id = store.addList()
                        editOnOpen = id
                        path.append(id)
                    } label: {
                        Label("New checklist", systemImage: "plus")
                            .font(.headline)
                            .foregroundStyle(.bpPurpleElectric)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Color.bpPurpleElectric, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            )
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .background(.bpPaper)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Checklists").font(.display(22)).foregroundStyle(.bpPurple)
                }
            }
            .navigationDestination(for: String.self) { id in
                ChecklistRunView(id: id, startEditing: editOnOpen == id)
                    .onAppear { if editOnOpen == id { editOnOpen = nil } }
            }
        }
        .tint(.bpPurpleElectric)
        // A Plan step's checklist chip: open that list's run screen.
        .onChange(of: store.openRequest, initial: true) { _, id in
            guard let id else { return }
            store.openRequest = nil
            path = [id]
        }
        .onChange(of: path) { _, p in if p.isEmpty { store.from = nil } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.resetStale() }
        }
        .onAppear { store.resetStale() }
    }

    private func card(_ list: Checklist, when: ChecklistWhen?, soon: Bool) -> some View {
        let complete = list.isComplete
        return HStack(spacing: 14) {
            Text(list.glyph).font(.system(size: 34))
            VStack(alignment: .leading, spacing: 3) {
                if soon {
                    Text("UP NEXT")
                        .font(.caption2.weight(.bold)).tracking(0.6)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.bpPurpleElectric))
                }
                Text(list.name).font(.display(19)).foregroundStyle(.bpInk)
                if let when {
                    Text(when.text).font(.footnote.weight(.semibold)).foregroundStyle(.bpPurple)
                }
                Text("\(list.items.count) item\(list.items.count == 1 ? "" : "s")"
                     + (list.totalMinutes > 0 ? " · ~\(Fmt.duration(list.totalMinutes))" : ""))
                    .font(.footnote).foregroundStyle(.bpMuted)
                Text(list.statusLine())
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(complete ? .bpLimeInk : .bpPurpleElectric)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(.bpMuted)
        }
        .neoCard(fill: complete ? .bpLimeTint : .bpCard, border: soon ? .bpPurpleElectric : .bpInk, padding: 16)
        .accessibilityElement(children: .combine)
    }
}

/// When a list is for: its own time today, or the start of a plan step that
/// runs it, whichever is soonest and still ahead (or up to 30 min gone). KEEP
/// IN SYNC with the web clWhen / clSoon, constants too.
struct ChecklistWhen {
    let date: Date
    /// The plan's name when it comes from a step.
    let via: String?

    static let soonBefore: TimeInterval = 90 * 60
    static let soonAfter: TimeInterval = 30 * 60

    var text: String {
        via.map { "In \($0) · \(Fmt.time(date))" } ?? "⏰ \(Fmt.time(date))"
    }

    @MainActor
    static func make(_ list: Checklist, plans: PlanStore, now: Date = Date()) -> ChecklistWhen? {
        var cands: [ChecklistWhen] = []
        if let at = list.at { cands.append(ChecklistWhen(date: Plan.at(at, on: now), via: nil)) }
        for key in [PlanKey.evening, .morning] {
            let plan = plans.pair[key]
            guard plan.steps.contains(where: { $0.checklist == list.id }) else { continue }
            let starts = plans.result(for: key, now: now).startTimes
            let name = plan.eventName.trimmingCharacters(in: .whitespaces)
            for (i, st) in plan.steps.enumerated() where st.checklist == list.id && starts.indices.contains(i) {
                cands.append(ChecklistWhen(date: starts[i], via: name.isEmpty ? "your plan" : name))
            }
        }
        return cands.filter { $0.date > now.addingTimeInterval(-soonAfter) }.min { $0.date < $1.date }
    }

    /// Up next: due within 90 min (or up to 30 min late) and not cleared since.
    func isSoon(for list: Checklist, now: Date = Date()) -> Bool {
        guard date.timeIntervalSince(now) <= Self.soonBefore else { return false }
        return (list.lastCleared ?? .distantPast) < date.addingTimeInterval(-Self.soonBefore)
    }
}

/// The run screen: big header, progress, large tap targets. Edit mode inline.
struct ChecklistRunView: View {
    let id: String
    @Environment(ChecklistStore.self) private var store
    @Environment(PlanStore.self) private var plans
    @AppStorage("backplan.mode") private var mode = "plan"
    @AppStorage("backplan.simpleTab") private var simpleTab = "plan"
    @Environment(\.dismiss) private var dismiss
    @State private var editing: Bool
    @State private var newItem = ""
    @State private var confirmDelete = false
    @FocusState private var addFocused: Bool

    init(id: String, startEditing: Bool = false) {
        self.id = id
        _editing = State(initialValue: startEditing)
    }

    var body: some View {
        Group {
            if let list = store.list(id) {
                content(list)
            } else {
                Color.bpPaper
            }
        }
        .onAppear { store.resetStale() }
    }

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm"
        return f
    }()

    @ViewBuilder
    private func content(_ list: Checklist) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(list)
                if editing { editor(list) } else { runBody(list) }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.bpPaper)
        .navigationBarTitleDisplayMode(.inline)
        // Opened from a Plan step: the way back is to the plan, not the index.
        .navigationBarBackButtonHidden(store.from != nil)
        .toolbar {
            if let from = store.from {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        store.from = nil
                        mode = from == "day" ? "day" : "plan"
                        simpleTab = from == "day" ? "day" : "plan"
                        dismiss()
                    } label: {
                        Label(from == "day" ? "Back to your day" : "Back to plan", systemImage: "chevron.left")
                            .labelStyle(.titleAndIcon)
                    }
                    .font(.body.weight(.semibold))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(editing ? "Done" : "Edit") {
                    withAnimation { editing.toggle() }
                }
                .font(.body.weight(.semibold))
            }
        }
        .sensoryFeedback(.success, trigger: list.isComplete) { old, new in !old && new }
        .sensoryFeedback(.selection, trigger: list.checkedCount)
        .confirmationDialog("Delete \"\(list.name)\"?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete checklist", role: .destructive) {
                store.delete(id)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func header(_ list: Checklist) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(list.glyph).font(.system(size: 44))
                Text(list.name).font(.display(30)).foregroundStyle(.bpInk)
            }
            if !editing, let when = ChecklistWhen.make(list, plans: plans) {
                Text(when.text).font(.subheadline.weight(.semibold)).foregroundStyle(.bpPurple)
            }
            if !editing {
                ProgressView(value: Double(list.checkedCount), total: Double(max(1, list.items.count)))
                    .tint(list.isComplete ? .bpLime : .bpPurpleElectric)
                    .scaleEffect(x: 1, y: 2.2)
                    .padding(.vertical, 4)
                Text(list.items.isEmpty ? "No items yet. Tap Edit to add some."
                     : "\(list.checkedCount) of \(list.items.count) done"
                       + (list.totalMinutes > 0
                          ? " · ~" + Fmt.duration(list.run != nil && !list.isComplete ? list.minutesLeft : list.totalMinutes)
                            + (list.run != nil && !list.isComplete ? " left" : "")
                          : ""))
                    .font(.footnote.weight(.semibold)).foregroundStyle(.bpMuted)
            }
        }
    }

    // MARK: Run

    @ViewBuilder
    private func runBody(_ list: Checklist) -> some View {
        if list.isComplete, let at = list.completedAt {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.bpLimeInk)
                VStack(alignment: .leading, spacing: 2) {
                    Text("All clear ✓").font(.display(20)).foregroundStyle(.bpLimeInk)
                    Text("Cleared at " + at.formatted(date: .omitted, time: .shortened))
                        .font(.subheadline).foregroundStyle(.bpLimeInk)
                }
                Spacer(minLength: 0)
            }
            .neoCard(fill: .bpLimeTint, border: .bpLimeInk, padding: 14)
            .accessibilityElement(children: .combine)
        }
        VStack(spacing: 10) {
            ForEach(list.orderedItems) { item in
                runRow(item, list: list)
            }
        }
        .animation(.snappy, value: list.orderedItems.map(\.id))
        if list.run != nil {
            Button { withAnimation { store.startOver(id) } } label: {
                Label("Start over", systemImage: "arrow.counterclockwise")
                    .font(.headline)
                    .foregroundStyle(.bpPurpleElectric)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .padding(.top, 6)
        }
    }

    private func runRow(_ item: ChecklistItem, list: Checklist) -> some View {
        let at = list.run?.checked[item.id]
        let done = at != nil
        return Button {
            store.toggle(item.id, in: id)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 28))
                    .foregroundStyle(done ? .bpLimeInk : .bpMuted)
                Text(item.text)
                    .font(.title3.weight(.semibold))
                    .strikethrough(done)
                    .foregroundStyle(done ? .bpMuted : .bpInk)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let at {
                    Text(Self.timeFmt.string(from: at))
                        .font(.footnote.monospacedDigit()).foregroundStyle(.bpMuted)
                } else if let m = item.minutes {
                    Text(Fmt.duration(m)).font(.footnote.monospacedDigit()).foregroundStyle(.bpMuted)
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(done ? Color.bpLimeTint : Color.bpCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(done ? Color.bpLime.opacity(0.6) : Color.bpInk, lineWidth: done ? 1.5 : 2)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.text)
        .accessibilityValue(done ? "Done" : "Not done")
        .accessibilityHint(done ? "Tap to untick" : "Tap to tick")
    }

    // MARK: Edit

    @ViewBuilder
    private func editor(_ list: Checklist) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("NAME").font(.caption.weight(.bold)).foregroundStyle(.bpMuted)
            HStack(spacing: 10) {
                TextField("✅", text: Binding(get: { list.glyph }, set: { store.setGlyph(id, $0) }))
                    .font(.system(size: 28))
                    .multilineTextAlignment(.center)
                    .frame(width: 56, height: 52)
                    .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.bpRule, lineWidth: 1.5))
                TextField("Checklist name", text: Binding(get: { list.name }, set: { store.rename(id, $0) }))
                    .font(.title3.weight(.semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 52)
                    .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.bpRule, lineWidth: 1.5))
            }
            Text("TIME").font(.caption.weight(.bold)).foregroundStyle(.bpMuted).padding(.top, 6)
            Toggle(isOn: Binding(
                get: { list.at != nil },
                set: { store.setTime(id, $0 ? (list.at ?? "08:00") : nil) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Every day at a time").font(.body.weight(.semibold))
                    Text("Floats it to Up next and reminds you.").font(.caption).foregroundStyle(.bpMuted)
                }
            }
            .tint(.bpPurpleElectric)
            if let at = list.at {
                DatePicker("Time", selection: Binding(
                    get: { Plan.at(at, on: Date()) },
                    set: { d in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                        store.setTime(id, String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0))
                    }), displayedComponents: .hourAndMinute)
                    .font(.body.weight(.semibold))
            }
            Text("TAKES ABOUT").font(.caption.weight(.bold)).foregroundStyle(.bpMuted).padding(.top, 6)
            HStack(spacing: 8) {
                TextField(list.itemMinutes > 0 ? "\(list.itemMinutes)" : "0", value: Binding(
                    get: { list.minutes }, set: { store.setMinutes(id, $0) }), format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .frame(width: 64, height: 44)
                    .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.bpRule, lineWidth: 1.5))
                Text("min for the whole list").font(.subheadline).foregroundStyle(.bpMuted)
            }
            Text("ITEMS").font(.caption.weight(.bold)).foregroundStyle(.bpMuted).padding(.top, 6)
            ForEach(Array(list.items.enumerated()), id: \.element.id) { idx, item in
                HStack(spacing: 8) {
                    TextField("Item", text: Binding(
                        get: { item.text },
                        set: { store.editItem(item.id, in: id, text: $0) }))
                        .padding(.horizontal, 12)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.bpRule, lineWidth: 1.5))
                    TextField("min", value: Binding(
                        get: { item.minutes }, set: { store.setItemMinutes(item.id, in: id, $0) }), format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .frame(width: 48, height: 48)
                        .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.bpRule, lineWidth: 1.5))
                        .accessibilityLabel("Minutes for \(item.text)")
                    iconButton("chevron.up", enabled: idx > 0) { store.moveItem(item.id, by: -1, in: id) }
                    iconButton("chevron.down", enabled: idx < list.items.count - 1) { store.moveItem(item.id, by: 1, in: id) }
                    iconButton("trash", tint: .bpCoral) { store.deleteItem(item.id, in: id) }
                }
            }
            HStack(spacing: 8) {
                TextField("Add an item", text: $newItem)
                    .focused($addFocused)
                    .submitLabel(.done)
                    .onSubmit(commitNew)
                    .padding(.horizontal, 12)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.bpRule, lineWidth: 1.5))
                Button("Add", action: commitNew)
                    .font(.headline)
                    .padding(.horizontal, 16)
                    .frame(height: 48)
                    .foregroundStyle(.white)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.bpPurpleElectric))
            }
            Button(role: .destructive) { confirmDelete = true } label: {
                Label("Delete checklist", systemImage: "trash")
                    .font(.headline)
                    .foregroundStyle(.bpCoral)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .padding(.top, 16)
        }
    }

    private func commitNew() {
        store.addItem(newItem, to: id)
        newItem = ""
        addFocused = true
    }

    private func iconButton(_ name: String, tint: Color = .bpPurpleElectric, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.body.weight(.semibold))
                .foregroundStyle(enabled ? tint : Color.bpRule)
                .frame(width: 40, height: 48)
        }
        .disabled(!enabled)
    }
}
