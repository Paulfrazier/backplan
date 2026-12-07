import SwiftUI

/// One list; the most important thing floats to the top as "Do this next".
struct TodoView: View {
    @Environment(TodoStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var draft = ""
    @State private var expanded: String?
    @State private var titleDraft = ""
    @State private var showDone = false
    @State private var showSnoozed = false
    @State private var nextUp: String?
    @FocusState private var addFocused: Bool

    var body: some View {
        NavigationStack {
            let ranked = store.ranked
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    addRow
                    if let top = ranked.first {
                        hero(top.todo, top.scored)
                        if let nextUp {
                            Text(nextUp)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.bpLimeInk)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Capsule().fill(Color.bpLimeTint))
                                .transition(.opacity)
                        }
                        if ranked.count > 1 {
                            Text("THEN").font(.caption.weight(.bold)).foregroundStyle(.bpMuted).padding(.top, 4)
                            VStack(spacing: 10) {
                                ForEach(ranked.dropFirst(), id: \.todo.id) { r in
                                    row(r.todo, r.scored)
                                }
                            }
                        }
                    } else if store.snoozed.isEmpty && store.done.isEmpty && store.todos.isEmpty {
                        empty
                    } else {
                        Text("Nothing open right now.")
                            .font(.subheadline).foregroundStyle(.bpMuted)
                    }
                    snoozedSection
                    doneSection
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(.bpPaper)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("To-do").font(.display(22)).foregroundStyle(.bpPurple)
                }
            }
            .animation(.snappy, value: ranked.map(\.todo.id))
            .sensoryFeedback(.success, trigger: store.done.count)
        }
        .tint(.bpPurpleElectric)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.refresh() }
        }
        .onAppear { store.refresh() }
    }

    // MARK: Add

    private var addRow: some View {
        HStack(spacing: 8) {
            TextField("What needs doing?", text: $draft)
                .focused($addFocused)
                .submitLabel(.done)
                .onSubmit(add)
                .padding(.horizontal, 14)
                .frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.bpCard))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.bpInk, lineWidth: 2))
            Button("Add", action: add)
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.bpPurpleElectric))
        }
    }

    private func add() {
        store.add(draft)
        draft = ""
        addFocused = true
    }

    private var empty: some View {
        Text("Nothing here. Add the thing that's on your mind — Backplan will keep the most important one on top.")
            .font(.body)
            .foregroundStyle(.bpMuted)
            .padding(.vertical, 24)
    }

    // MARK: Hero

    private func hero(_ t: Todo, _ s: TodoRanker.Scored) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("DO THIS NEXT").font(.caption.weight(.bold)).foregroundStyle(.bpPurpleElectric)
            // Tapping the title opens the editor, like a row does.
            Button { toggleEditor(t) } label: {
                Text(t.title).font(.display(28)).foregroundStyle(.bpInk)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit this to-do")
            if let r = s.reason { chip(r, tone: tone(for: t, s)) }
            HStack(spacing: 10) {
                Button { finish(t) } label: {
                    Text("Done ✓").font(.headline).foregroundStyle(.bpInk)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .neoPill(fill: .bpLime)
                }
                Button { withAnimation { store.snooze(t.id) } } label: {
                    Text("Not today").font(.headline).foregroundStyle(.bpInk)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .neoPill(fill: .bpCard)
                }
            }
            .padding(.trailing, 2)
            Button { toggleEditor(t) } label: {
                Label(expanded == t.id ? "Close" : "Edit", systemImage: expanded == t.id ? "chevron.up" : "pencil")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.bpPurpleElectric)
                    .frame(minHeight: 44)
            }
            if expanded == t.id { editor(t) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .neoCard(fill: .bpCard, border: .bpPurpleElectric, padding: 18)
    }

    private func toggleEditor(_ t: Todo) {
        withAnimation(.snappy) { expanded = expanded == t.id ? nil : t.id }
    }

    private func finish(_ t: Todo) {
        store.complete(t.id)
        if let next = store.ranked.first?.todo {
            nextUp = "Nice. Next up: \(next.title)"
        } else {
            nextUp = "Nice. All clear."
        }
        let marker = nextUp
        Task {
            try? await Task.sleep(for: .seconds(3))
            if nextUp == marker { withAnimation { nextUp = nil } }
        }
    }

    // MARK: Rows

    private enum Tone { case plain, overdue, soon }

    private func tone(for t: Todo, _ s: TodoRanker.Scored) -> Tone {
        guard let due = t.due, let dd = LocalDay.start(due) else { return .plain }
        let d = LocalDay.days(from: store.now, to: dd)
        if d < 0 { return .overdue }
        if d <= 1 { return .soon }
        return .plain
    }

    private func chip(_ text: String, tone: Tone) -> some View {
        let (bg, fg): (Color, Color) = switch tone {
        case .overdue: (.bpCoralTint, .bpCoral)
        case .soon: (.bpGoldTint, .bpGoldInk)
        case .plain: (.bpBorder, .bpMuted)
        }
        return Text(text)
            .font(.footnote.weight(.bold))
            .foregroundStyle(fg)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(bg))
    }

    private func row(_ t: Todo, _ s: TodoRanker.Scored) -> some View {
        let open = expanded == t.id
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Button { finish(t) } label: {
                    Image(systemName: "circle").font(.system(size: 28)).foregroundStyle(.bpMuted)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mark \(t.title) done")
                Button {
                    withAnimation(.snappy) { expanded = open ? nil : t.id }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t.title).font(.headline).foregroundStyle(.bpInk)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: 6) {
                            if let r = s.reason { chip(r, tone: tone(for: t, s)) }
                            Circle().fill(impColor(t.importance)).frame(width: 9, height: 9)
                            if t.quick { Text("⚡").font(.footnote) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if open { editor(t).padding(.top, 10) }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(minHeight: 56)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.bpCard))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.bpInk, lineWidth: 2))
    }

    private func impColor(_ i: Int) -> Color {
        switch i { case 2: .bpCoral; case 1: .bpGold; default: .bpRule }
    }

    // MARK: Inline editor

    private func editor(_ t: Todo) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Its own draft, so the field can be cleared and retyped; the
            // stored title only takes non-empty text.
            TextField("Title", text: $titleDraft).id(t.id)
                .onAppear { titleDraft = t.title }
                .onChange(of: titleDraft) { _, v in
                    if !v.trimmingCharacters(in: .whitespaces).isEmpty, v != t.title { store.update(t.id) { $0.title = v } }
                }
                .submitLabel(.done)
                .padding(.horizontal, 12).frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.bpRule, lineWidth: 1.5))
            Picker("Importance", selection: Binding(get: { t.importance }, set: { v in store.update(t.id) { $0.importance = v } })) {
                Text("Could").tag(0)
                Text("Should").tag(1)
                Text("Must").tag(2)
            }
            .pickerStyle(.segmented)
            Text("DUE").font(.caption.weight(.bold)).foregroundStyle(.bpMuted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    dueChip("None", selected: t.due == nil) { store.update(t.id) { $0.due = nil } }
                    dueChip("Today", selected: t.due == TodoRanker.dayKey(offset: 0, now: store.now)) {
                        store.update(t.id) { $0.due = TodoRanker.dayKey(offset: 0, now: store.now) }
                    }
                    dueChip("Tomorrow", selected: t.due == TodoRanker.dayKey(offset: 1, now: store.now)) {
                        store.update(t.id) { $0.due = TodoRanker.dayKey(offset: 1, now: store.now) }
                    }
                    dueChip("This weekend", selected: t.due == TodoRanker.weekendKey(now: store.now)) {
                        store.update(t.id) { $0.due = TodoRanker.weekendKey(now: store.now) }
                    }
                    DatePicker("Pick date", selection: Binding(
                        get: { t.due.flatMap { LocalDay.start($0) } ?? store.now },
                        set: { d in store.update(t.id) { $0.due = LocalDay.key(d) } }),
                        displayedComponents: .date)
                        .labelsHidden()
                }
            }
            Toggle("Quick (5 min or less)", isOn: Binding(get: { t.quick }, set: { v in store.update(t.id) { $0.quick = v } }))
                .font(.subheadline.weight(.semibold))
                .tint(.bpPurpleElectric)
                .frame(minHeight: 44)
            HStack(spacing: 10) {
                Button { withAnimation { store.snooze(t.id) } } label: {
                    Label("Not today", systemImage: "moon.zzz").font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                Button(role: .destructive) { withAnimation { store.delete(t.id) } } label: {
                    Label("Delete", systemImage: "trash").font(.subheadline.weight(.semibold))
                        .foregroundStyle(.bpCoral)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
            }
        }
    }

    private func dueChip(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? Color.white : Color.bpInk)
                .padding(.horizontal, 14).frame(height: 40)
                .background(Capsule().fill(selected ? Color.bpPurpleElectric : Color.bpBorder))
        }
        .buttonStyle(.plain)
    }

    // MARK: Sections

    @ViewBuilder private var snoozedSection: some View {
        let list = store.snoozed
        if !list.isEmpty {
            DisclosureGroup("Snoozed (\(list.count))", isExpanded: $showSnoozed) {
                VStack(spacing: 8) {
                    ForEach(list) { t in
                        HStack {
                            Text(t.title).font(.subheadline).foregroundStyle(.bpInk)
                            Spacer()
                            Button("Bring back") { withAnimation { store.unsnooze(t.id) } }
                                .font(.subheadline.weight(.semibold))
                                .frame(minHeight: 44)
                        }
                    }
                }
                .padding(.top, 8)
            }
            .font(.headline).foregroundStyle(.bpMuted)
            .padding(.top, 6)
        }
    }

    @ViewBuilder private var doneSection: some View {
        let list = Array(store.done.prefix(30))
        if !store.done.isEmpty {
            DisclosureGroup("Done (\(store.done.count))", isExpanded: $showDone) {
                VStack(spacing: 8) {
                    ForEach(list) { t in
                        Button { withAnimation { store.undo(t.id) } } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.bpLimeInk)
                                Text(t.title).strikethrough().font(.subheadline).foregroundStyle(.bpMuted)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Tap to bring it back")
                    }
                }
                .padding(.top, 8)
            }
            .font(.headline).foregroundStyle(.bpMuted)
            .padding(.top, 6)
        }
    }
}
