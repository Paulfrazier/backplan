import SwiftUI

/// Reusable routines you clear each time. List of cards -> run screen.
struct ChecklistsView: View {
    @Environment(ChecklistStore.self) private var store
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
                    ForEach(store.lists) { list in
                        NavigationLink(value: list.id) { card(list) }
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
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.resetStale() }
        }
        .onAppear { store.resetStale() }
    }

    private func card(_ list: Checklist) -> some View {
        let complete = list.isComplete
        return HStack(spacing: 14) {
            Text(list.glyph).font(.system(size: 34))
            VStack(alignment: .leading, spacing: 3) {
                Text(list.name).font(.display(19)).foregroundStyle(.bpInk)
                Text("\(list.items.count) item\(list.items.count == 1 ? "" : "s")")
                    .font(.footnote).foregroundStyle(.bpMuted)
                Text(list.statusLine())
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(complete ? .bpLimeInk : .bpPurpleElectric)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(.bpMuted)
        }
        .neoCard(fill: complete ? .bpLimeTint : .bpCard, padding: 16)
        .accessibilityElement(children: .combine)
    }
}

/// The run screen: big header, progress, large tap targets. Edit mode inline.
struct ChecklistRunView: View {
    let id: String
    @Environment(ChecklistStore.self) private var store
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
        .toolbar {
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
            if !editing {
                ProgressView(value: Double(list.checkedCount), total: Double(max(1, list.items.count)))
                    .tint(list.isComplete ? .bpLime : .bpPurpleElectric)
                    .scaleEffect(x: 1, y: 2.2)
                    .padding(.vertical, 4)
                Text(list.items.isEmpty ? "No items yet. Tap Edit to add some." : "\(list.checkedCount) of \(list.items.count) done")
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
            Text("ITEMS").font(.caption.weight(.bold)).foregroundStyle(.bpMuted).padding(.top, 6)
            ForEach(Array(list.items.enumerated()), id: \.element.id) { idx, item in
                HStack(spacing: 8) {
                    TextField("Item", text: Binding(
                        get: { item.text },
                        set: { store.editItem(item.id, in: id, text: $0) }))
                        .padding(.horizontal, 12)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.bpRule, lineWidth: 1.5))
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
