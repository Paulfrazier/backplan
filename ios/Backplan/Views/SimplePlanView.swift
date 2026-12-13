import SwiftUI

/// The Simple skin: one plan, one screen, top to bottom in the order you
/// think it — when do I need to be ready, what do I have to do first, so when
/// do I start — then Start countdown. No tabs, no night pair, no sleep
/// tracking, no travel, places, saved templates or Overview. Those aren't
/// gone: "More options" opens the full app on the same plan.
///
/// Built from the same pieces as `PlanView` (result card, step rows, quick-add
/// bar, starters, arm bar) so the two can't drift on the plan itself.
struct SimplePlanView: View {
    @Environment(PlanStore.self) private var store
    @AppStorage(Skin.storageKey) private var skin = Skin.simple
    @AppStorage("backplan.view") private var overviewMode = false
    @State private var editMode: EditMode = .inactive
    @State private var showingClearConfirm = false

    var body: some View {
        @Bindable var store = store
        let result = store.result()

        NavigationStack {
            List {
                Section {
                    Text("When do you need to be ready? Add what you have to do first, and see when to start.")
                        .font(.subheadline)
                        .foregroundStyle(.bpMuted)
                        .plainRow()
                }
                PlanBanners()
                targetSection(store: $store)
                resultSection(result)
                stepsSection(store: $store, result: result)
                Section {
                    SimpleStartersView().plainRow()
                } header: {
                    sectionTitle("Or start from a routine")
                }
            }
            .listStyle(.plain)
            .listSectionSpacing(16)
            .environment(\.editMode, $editMode)
            .environment(\.simpleSkin, true)
            .scrollContentBackground(.hidden)
            .background(.bpPaper)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { ArmBar() }
            .task { await store.refreshAllTravel() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Backplan")
                        .font(.display(22))
                        .foregroundStyle(.bpPurple)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("More options") { skin = Skin.classic }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.bpPurpleElectric)
                        .accessibilityHint("Opens the full app: Now, sleep, travel, places and templates")
                }
            }
            .confirmationDialog("Clear all steps?", isPresented: $showingClearConfirm, titleVisibility: .visible) {
                Button("Clear all", role: .destructive) { store.clearSteps() }
                Button("Cancel", role: .cancel) {}
            }
        }
        .tint(.bpPurpleElectric)
        // Simple is one plan with one target. Switch off what would make this
        // screen answer a different question — off, not erased: the morning
        // plan and sleep settings stay, and More options turns them back on.
        .onAppear {
            if store.track.on { store.setTrackMode(false) }
            if store.link.enabled { store.setLinkEnabled(false) }
            overviewMode = false
        }
    }

    // MARK: Sections

    private func targetSection(store: Bindable<PlanStore>) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
            // The name shows in the hero (and comes in with a routine), so it
            // has to be editable here too, not only in Classic.
            VStack(alignment: .leading, spacing: 6) {
                fieldLabel("What for?")
                TextField("Soccer pickup, dentist… (optional)", text: store.plan.eventName)
                    .submitLabel(.done)
                    .padding(.horizontal, 12).frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.bpRule, lineWidth: 1.5))
            }
            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    fieldLabel("Be ready by")
                    DatePicker("", selection: targetBinding(store), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                }
                VStack(alignment: .leading, spacing: 6) {
                    fieldLabel("Day")
                    Picker("Day", selection: store.plan.day) {
                        ForEach(TargetDay.allCases) { d in
                            Text(d.label).tag(d)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            }
            .neoCard()
            .plainRow()
        }
    }

    private func resultSection(_ result: PlanResult) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 16) {
                ResultHeaderView(result: result, eventName: store.plan.eventName, targetLabel: "Be ready by")
                if result.isPast {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.bpCoral)
                        Text("That time has already passed today.")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.bpInk)
                        Spacer(minLength: 8)
                        Button {
                            store.planForTomorrow(store.activeKey)
                        } label: {
                            Text("Plan for tomorrow")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .neoPill(fill: .bpLime)
                                .foregroundStyle(.bpInk)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.bpCoralTint))
                } else if result.hasSteps {
                    PlanTimeline()
                }
            }
            .neoCard()
            .plainRow()
        }
    }

    private func stepsSection(store: Bindable<PlanStore>, result: PlanResult) -> some View {
        Section {
            // Same identity-resolved binding iteration as PlanView (see the
            // "Index out of range" note there).
            ForEach(store.plan.steps) { $step in
                let idx = store.wrappedValue.plan.steps.firstIndex { $0.id == step.id }
                let start: Date? = idx.flatMap { $0 < result.startTimes.count ? result.startTimes[$0] : nil }
                StepRowView(
                    step: $step,
                    startTime: step.minutes > 0 ? start : nil,
                    overflow: (start.map { $0 < Calendar.current.startOfDay(for: result.target) }) ?? false
                )
                .listRowBackground(stepRowBackground)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 20))
            }
            .onMove { store.wrappedValue.moveStep(from: $0, to: $1) }
            .onDelete { store.wrappedValue.removeStep(at: $0) }

            HStack(spacing: 10) {
                Button {
                    store.wrappedValue.addStep()
                } label: {
                    Label("Add step", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.bpInk)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .neoPill(fill: .bpLime)
                }
                .buttonStyle(.plain)
                if !store.wrappedValue.plan.steps.isEmpty {
                    Button {
                        showingClearConfirm = true
                    } label: {
                        Text("Clear all")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.bpMuted)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .neoPill(fill: .bpCard)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            QuickAddBar()
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 12))
        } header: {
            HStack {
                sectionTitle("Steps")
                Spacer()
                if store.wrappedValue.plan.steps.count > 1 {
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
        }
    }

    // MARK: Helpers

    private var stepRowBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(.bpCard)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.bpInk, lineWidth: 2)
            )
    }

    private func sectionTitle(_ text: String) -> some View {
        HStack(spacing: 12) {
            Text(text)
                .font(.display(17))
                .foregroundStyle(.bpPurple)
                .textCase(nil)
            Rectangle()
                .fill(.bpRule)
                .frame(height: 1.5)
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .tracking(0.5)
            .foregroundStyle(.bpMuted)
            .textCase(.uppercase)
    }

    private func targetBinding(_ store: Bindable<PlanStore>) -> Binding<Date> {
        Binding(
            get: { store.wrappedValue.plan.targetDate() },
            set: { newDate in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                store.wrappedValue.plan.target = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
            }
        )
    }
}

/// Just the starter routines from `TemplatesView`, as a wrapping list rather
/// than a sideways scroll — in Simple they're the main alternative to typing
/// steps, so all of them should be visible at once.
private struct SimpleStartersView: View {
    @Environment(PlanStore.self) private var store
    @State private var pending: Starters.Starter?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Starters.plans) { starter in
                Button {
                    if store.hasMeaningfulSteps { pending = starter } else { store.loadStarter(starter) }
                } label: {
                    HStack(spacing: 6) {
                        Text(starter.glyph)
                        Text(starter.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.bpInk)
                        Text("\(starter.stepCount) steps")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.bpMuted)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .neoPill(fill: .bpGold.opacity(0.22))
                }
                .buttonStyle(.plain)
            }
        }
        .confirmationDialog(
            "Replace your current steps?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            titleVisibility: .visible
        ) {
            if let starter = pending {
                Button("Load \(starter.name)", role: .destructive) {
                    store.loadStarter(starter)
                    pending = nil
                }
            }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: {
            Text("This swaps in the routine's steps. Your ready-by time stays.")
        }
    }
}

private extension View {
    func plainRow() -> some View {
        self
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 20))
    }
}
