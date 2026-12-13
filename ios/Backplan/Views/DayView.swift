import SwiftUI
import UniformTypeIdentifiers

/// The Day tab: pin the times that can't move, drop everything else in, see
/// when to leave. Port of the web Day view.
struct DayView: View {
    @Environment(PlanStore.self) private var store
    @Environment(ChecklistStore.self) private var checklists
    @Environment(\.simpleSkin) private var simple
    @AppStorage("backplan.mode") private var mode = "plan"
    @AppStorage("backplan.simpleTab") private var simpleTab = "plan"
    @AppStorage(Skin.storageKey) private var skin = Skin.simple
    @AppStorage(DayBar.fromKey) private var wakeFrom = DayBar.defaultFrom
    @AppStorage(DayBar.toKey) private var wakeTo = DayBar.defaultTo
    /// Simple's rows are one line until opened.
    @State private var opened: Set<UUID> = []
    @State private var editMode: EditMode = .inactive
    @State private var expanded: Set<UUID> = DayView.debugExpanded
    @State private var scrollTarget: UUID?
    /// A Day → Plan move waiting on "discard your older set-aside plan?".
    @State private var pending: PendingOpen?
    /// The block "Back to your day" landed on, outlined for a moment.
    @State private var flashID: UUID?

    enum PendingOpen: Equatable {
        case open(UUID)
        case makePlan(UUID)
        case newPlan(Int?)
    }

    var body: some View {
        // 30s is plenty: the hero's countdown is minute-granular.
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let result = store.dayResult(now: ctx.date)
            content(result, now: ctx.date)
                .task(id: result.needed.map(\.key)) { await store.fetchDayLegs(result.needed) }
        }
    }

    private func content(_ result: DayResult, now: Date) -> some View {
        @Bindable var store = store
        let status = DayStatus.make(result, now: now)
        return NavigationStack {
            ScrollViewReader { proxy in
                List {
                    Section {
                        // Simple is the box, the bar and the list.
                        if !simple { DayHeroView(status: status).plainDayRow() }
                        DayQuickEntry().plainDayRow()
                        dayBar(result, now: now).plainDayRow()
                    }
                    Section {
                        blockRows(result, now: now, store: $store)
                        footer(result)
                    } header: {
                        header(store: $store)
                    }
                }
                .listStyle(.plain)
                .environment(\.editMode, $editMode)
                .scrollContentBackground(.hidden)
                .background(.bpPaper)
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    if !simple {
                        VStack(spacing: 0) {
                            ArmBar(source: .day)
                            DayTrayView(onAdd: { id in scrollTarget = id }, onNewPlan: { request(.newPlan(nil)) })
                        }
                    }
                }
                .onChange(of: scrollTarget) { _, id in
                    guard let id else { return }
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                    scrollTarget = nil
                }
                // Plan's "Back to your day": land on the block and outline it.
                .onChange(of: store.dayScrollRequest, initial: true) { _, id in
                    guard let id else { return }
                    store.dayScrollRequest = nil
                    land(on: id)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Your day")
                        .font(.display(22))
                        .foregroundStyle(.bpPurple)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if simple {
                        Button("More options") { mode = "day"; skin = Skin.classic }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.bpPurpleElectric)
                    } else {
                        SkinSwitchButton()
                    }
                }
            }
        }
        .tint(.bpPurpleElectric)
        .confirmationDialog(
            "Set this plan aside instead?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            titleVisibility: .visible
        ) {
            Button("Set aside and open", role: .destructive) {
                if let p = pending { perform(p) }
                pending = nil
            }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: {
            // KEEP IN SYNC with the web setAsideOpenPlan confirm.
            Text("You already have a plan set aside. The one open in Plan takes its place; the older one is discarded.")
        }
    }

    private func dayBar(_ result: DayResult, now: Date) -> some View {
        let dayStart = store.day.effectiveDay(now: now)
        return DayBarView(
            bar: DayBar(result, dayStart: dayStart, from: wakeFrom, to: wakeTo),
            now: store.day.isToday(now: now) ? DayBar.minute(now, dayStart: dayStart) : nil,
            onTap: { id in
                withAnimation { _ = opened.insert(id) }
                land(on: id)
            },
            onClear: { withAnimation { store.day.blocks = [] } }
        )
    }

    /// Scroll to a block and outline it for a moment.
    private func land(on id: UUID) {
        scrollTarget = id
        withAnimation { flashID = id }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation { if flashID == id { flashID = nil } }
        }
    }

    @ViewBuilder
    private func blockRows(_ result: DayResult, now: Date, store: Bindable<PlanStore>) -> some View {
        let s = store.wrappedValue
        ForEach(store.day.blocks) { $block in
            // Resolve by id: a row can outlive its index for a frame mid-delete.
            if let item = result.items.first(where: { $0.id == block.id }) {
                DayBlockRow(
                    block: $block,
                    item: item,
                    gap: result.gap(before: item.index),
                    nextAnchorName: result.gap(before: item.index).map { g in
                        let n = s.day.blocks.indices.contains(g.q) ? s.day.blocks[g.q].name : ""
                        return n.trimmingCharacters(in: .whitespaces).isEmpty ? "the next fixed time" : n
                    },
                    places: s.places,
                    linked: block.link.map { id in s.templates.contains { $0.id == id } } ?? false,
                    now: now,
                    expanded: Binding(
                        get: { expanded.contains(block.id) },
                        set: { if $0 { expanded.insert(block.id) } else { expanded.remove(block.id) } }
                    ),
                    opened: Binding(
                        get: { opened.contains(block.id) },
                        set: { if $0 { opened.insert(block.id) } else { opened.remove(block.id) } }
                    ),
                    onEditPlan: { request(.open(block.id)) },
                    onMakePlan: { request(.makePlan(block.id)) }
                )
                .overlay {
                    if flashID == block.id {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.bpLime, lineWidth: 4)
                            .allowsHitTesting(false)
                    }
                }
                .id(block.id)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 16))
            }
        }
        .onMove { s.day.blocks.move(fromOffsets: $0, toOffset: $1) }
        .onDelete { s.day.blocks.remove(atOffsets: $0) }
        // Drops from the tray: a long-press on a chip lifts it, and the List
        // opens a gap wherever it's held.
        .onInsert(of: [.plainText]) { index, providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: NSString.self) { obj, _ in
                    guard let payload = obj as? String, let item = TrayItem(payload: payload) else { return }
                    Task { @MainActor in
                        if item == .newPlan {
                            request(.newPlan(index))
                        } else if case .checklist(let lid) = item, let l = checklists.list(lid) {
                            scrollTarget = s.addChecklistBlock(l, at: index)
                        } else if let id = s.addBlock(item, at: index), item == .flex || item == .anchor {
                            scrollTarget = id
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func footer(_ result: DayResult) -> some View {
        let s = store
        if result.items.isEmpty {
            Text(simple ? "Nothing planned yet. Type what’s on in the box above."
                 : "Nothing planned yet. Type what’s on in the box above, or tap a block in the tray below.")
                .font(.subheadline)
                .foregroundStyle(.bpMuted)
                .plainDayRow()
        } else if !simple, !s.day.blocks.contains(where: { $0.placeID != nil || ($0.steps?.contains { $0.travel?.to != nil } ?? false) }) {
            Text(s.places.isEmpty
                 ? "Tip: save home and a few spots under Plan → Places, then give blocks a place — travel time between them fills itself in."
                 : "Tip: give a block a place and the travel time from the previous place (or home) fills itself in.")
                .font(.footnote)
                .foregroundStyle(.bpMuted)
                .plainDayRow()
        }
    }

    private func header(store: Bindable<PlanStore>) -> some View {
        HStack(spacing: 10) {
            Picker("Which day", selection: store.day.date) {
                ForEach(TargetDay.allCases) { d in Text(d.label).tag(d) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 220)
            Spacer()
            if store.wrappedValue.day.blocks.count > 1 {
                Button {
                    withAnimation { editMode = editMode == .active ? .inactive : .active }
                } label: {
                    Text(editMode == .active ? "Done" : "Reorder")
                        .font(.subheadline.weight(.semibold))
                        .textCase(nil)
                        .foregroundStyle(.bpPurpleElectric)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    /// Day → Plan, no "replace your plan?": unsaved work in Plan is set
    /// aside. Asks only when that would discard an older set-aside plan.
    private func request(_ p: PendingOpen) {
        let link: UUID?
        if case .open(let id) = p { link = store.day.blocks.first { $0.id == id }?.link } else { link = nil }
        if store.setAsideWouldDiscard(for: link) {
            pending = p
            return
        }
        perform(p)
    }

    private func perform(_ p: PendingOpen) {
        switch p {
        case .open(let id): store.openBlockInPlan(id)
        case .makePlan(let id): store.blockToPlan(id)
        case .newPlan(let index): store.newPlanBlock(at: index)
        }
        mode = "plan"
        simpleTab = "plan"
    }

    private static var debugExpanded: Set<UUID> {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-BPExpand") {
            return Set(PlanStore.debugDayBlockIDs())
        }
        #endif
        return []
    }
}

// MARK: - Hero

struct DayHeroView: View {
    let status: DayStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    label(status.label)
                    Text(status.time)
                        .font(.display(40))
                        .foregroundStyle(status.late ? .bpCoral : .bpLimeInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(status.meta)
                        .font(.footnote)
                        .foregroundStyle(.bpMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 6) {
                    label("Next fixed")
                    Text(status.nextFixedTime)
                        .font(.display(26))
                        .foregroundStyle(.bpPurple)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(status.nextFixedName)
                        .font(.footnote)
                        .foregroundStyle(.bpMuted)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(2)
                }
                .frame(maxWidth: 130, alignment: .trailing)
            }
            if let warning = status.warning {
                Text(warning)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(hex: 0x9A2A16))
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.bpCoralTint))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.bpCoral, lineWidth: 2))
            }
        }
        .neoCard()
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .tracking(0.6)
            .foregroundStyle(.bpMuted)
            .textCase(.uppercase)
    }
}

extension View {
    func plainDayRow() -> some View {
        self
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 20))
    }
}
