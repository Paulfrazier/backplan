import SwiftUI

struct PlanView: View {
    @Environment(PlanStore.self) private var store
    @State private var showingClearConfirm = false
    /// Edit vs. Overview for the Steps section. Persisted because checking the
    /// schedule is what most sessions open the app for.
    @AppStorage("backplan.view") private var overviewMode = false
    /// Drives the List's edit mode from `reorderButton`.
    @State private var editMode: EditMode = .inactive
    @AppStorage("backplan.mode") private var mode = "plan"
    /// Add to Day: asking for a name, or confirming an overwrite.
    @State private var askingDayName = false
    @State private var dayName = ""
    @State private var confirmOverwrite: String?
    /// Add to Day when the Day holds blocks for another date: the name to add
    /// under, and both dates in words.
    @State private var dateClash: (name: String, plan: String, day: String)?
    /// Add to Day refused outright (a plan dated outside today / tomorrow).
    @State private var dateRefusal: String?

    var body: some View {
        @Bindable var store = store
        let result = store.result()

        NavigationStack {
            List {
                header
                // Track mode is a different question asked of the same record,
                // so the surfaces that answer the *other* one step back: the
                // result card and the bridge both read out from a bedtime you
                // typed, and in this mode you didn't type one. The Steps section
                // stays — it *is* the wind-down, and trimming it is the one
                // lever the sleep figure answers to.
                if store.track.on {
                    trackSection
                } else {
                    planTabsSection
                    resultSection(result)
                    if let linked = store.linkedTemplate { linkBanner(linked) }
                    if let draft = store.draft { draftBanner(draft) }
                    bridgeSection
                    targetSection(store: $store)
                }
                stepsSection(store: $store, result: result)
                placesSection
                templatesSection
            }
            .listStyle(.plain)
            .listSectionSpacing(16)
            .environment(\.editMode, $editMode)
            .scrollContentBackground(.hidden)
            .background(.bpPaper)
            .scrollDismissesKeyboard(.interactively)
            // The arm bar arms the evening plan against its own target time,
            // which track mode doesn't use — "Arm plan" beside a card that
            // derives lights-out from now would be arming a different question.
            .safeAreaInset(edge: .bottom) {
                if !store.track.on { ArmBar() }
            }
            // A List is lazy, so a travel row below the fold never gets to fetch
            // its own leg — which would leave the plan's start time wrong until
            // the user happened to scroll to it. Resolve every leg up front.
            .task { await store.refreshAllTravel() }
            .alert("Name this plan", isPresented: $askingDayName) {
                TextField("Pick-up", text: $dayName)
                Button("Cancel", role: .cancel) {}
                Button("Add to Day") { addToDay(named: dayName) }
            } message: {
                Text("Your Day block stays linked to it — edit the plan and the block follows.")
            }
            .confirmationDialog(
                "Update your saved “\(confirmOverwrite ?? "")” template?",
                isPresented: Binding(get: { confirmOverwrite != nil }, set: { if !$0 { confirmOverwrite = nil } }),
                titleVisibility: .visible
            ) {
                Button("Update and add to Day") {
                    if let name = confirmOverwrite { commitAddToDay(name) }
                    confirmOverwrite = nil
                }
                Button("Cancel", role: .cancel) { confirmOverwrite = nil }
            } message: {
                Text("A template with that name exists. This plan replaces it and links it to your Day.")
            }
            .confirmationDialog(
                "Switch your Day to \(dateClash?.plan ?? "that day")?",
                isPresented: Binding(get: { dateClash != nil }, set: { if !$0 { dateClash = nil } }),
                titleVisibility: .visible
            ) {
                Button("Switch to \(dateClash?.plan ?? "that day")") {
                    if let name = dateClash?.name, store.addPlanToDay(name: name, moveDay: true) != nil {
                        mode = "day"
                    }
                    dateClash = nil
                }
                // Cancel adds nothing.
                Button("Cancel", role: .cancel) { dateClash = nil }
            } message: {
                // KEEP IN SYNC with the web confirm.
                Text("This plan is for \(dateClash?.plan ?? ""), and your Day is planning \(dateClash?.day ?? ""). "
                     + "Switch your Day to \(dateClash?.plan ?? "")? Its blocks move with it.")
            }
            .alert("Can't add to your Day",
                   isPresented: Binding(get: { dateRefusal != nil }, set: { if !$0 { dateRefusal = nil } })) {
                Button("OK", role: .cancel) { dateRefusal = nil }
            } message: {
                Text(dateRefusal ?? "")
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Backplan")
                        .font(.display(22))
                        .foregroundStyle(.bpPurple)
                }
                ToolbarItem(placement: .topBarTrailing) { SkinSwitchButton() }
                ToolbarItem(placement: .topBarLeading) { SleepSheetButton() }
            }
        }
        .tint(.bpPurpleElectric)
    }

    // MARK: Sections

    private var header: some View {
        Section {
            Text("Work backwards from when you need to be ready.")
                .font(.subheadline)
                .foregroundStyle(.bpMuted)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 0, trailing: 16))
        }
    }

    /// Only present when the pair is on. A lone plan keeps the app exactly as it
    /// was — no tabs, no bridge, nothing extra to read past. Sits above the
    /// result card rather than in the Steps header, which the Edit/Overview
    /// toggle already occupies.
    @ViewBuilder
    private var planTabsSection: some View {
        if store.link.enabled {
            Section {
                PlanTabsView(
                    activeKey: store.activeKey,
                    subtitle: tabSubtitle,
                    onSelect: { store.switchTo($0) }
                )
                .plainRow()
            }
        }
    }

    /// Each tab carries its own headline time, so switching is never blind.
    private func tabSubtitle(_ key: PlanKey) -> String {
        let plan = store.pair[key]
        guard !plan.steps.isEmpty else { return "no steps yet" }
        let result = store.result(for: key)
        switch key {
        case .evening:
            return result.overallStart.map { "start \(Fmt.time($0))" } ?? "no steps yet"
        case .morning:
            return result.overallStart.map { "wake \(Fmt.time($0))" } ?? "no steps yet"
        }
    }

    /// The bridge counts down, so it gets its own second-ticking context rather
    /// than forcing the whole List to rebuild each second.
    @ViewBuilder
    private var bridgeSection: some View {
        if store.link.enabled {
            Section {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    if let bridge = store.bridge(now: context.date) {
                        NightBridgeView(
                            bridge: bridge,
                            sleepNeed: store.link.sleepNeed,
                            sleeper: store.link.sleeper,
                            morningEventName: store.pair.morning.eventName,
                            now: context.date
                        )
                    }
                }
                .neoCard()
                .plainRow()
            }
        }
    }

    /// The tracker card stands in for the result card, the tabs and the bridge
    /// all at once — it is the same chain read the other way round.
    private var trackSection: some View {
        Section {
            SleepTrackerView()
                .neoCard()
                .plainRow()
        }
    }

    private func resultSection(_ result: PlanResult) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 16) {
                ResultHeaderView(
                    result: result,
                    eventName: store.plan.eventName,
                    targetLabel: heroTargetLabel
                )
                if result.isPast {
                    pastTargetNotice
                } else if result.hasSteps {
                    PlanTimeline()
                }
            }
            .neoCard()
            .plainRow()
        }
    }

    /// Shown when the resolved target time has already passed. Offers a one-tap
    /// jump to Tomorrow rather than leaving the user with a dead, all-past plan.
    private var pastTargetNotice: some View {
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
    }

    private func targetSection(store: Bindable<PlanStore>) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    fieldLabel("What's it for?")
                    TextField("Optional event name", text: store.plan.eventName)
                        .font(.body)
                        .textFieldStyle(.roundedBorder)
                }
                HStack(alignment: .bottom, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        fieldLabel(targetFieldLabel)
                        DatePicker("", selection: targetBinding(store), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        // Before this morning's target, a linked evening is
                        // still last night's (normalizeDates holds it there).
                        fieldLabel(dayIsDerived ? "Day — follows tonight"
                                   : store.wrappedValue.isLastNight(store.wrappedValue.activeKey) ? "Day — last night" : "Day")
                        Picker("Day", selection: store.plan.day) {
                            ForEach(TargetDay.allCases) { d in
                                Text(d.label).tag(d)
                            }
                        }
                        .pickerStyle(.segmented)
                        // Chained, the morning plan is always the day after the
                        // evening one, so this stops being a choice.
                        .disabled(dayIsDerived)
                        .opacity(dayIsDerived ? 0.5 : 1)
                    }
                }
                Rectangle()
                    .fill(.bpRule)
                    .frame(height: 1.5)
                nightControls(store: store)
            }
            .neoCard()
            .plainRow()
        }
    }

    /// The pair is opt-in, and everything it adds appears only once it is on.
    @ViewBuilder
    private func nightControls(store: Bindable<PlanStore>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: Binding(
                get: { store.wrappedValue.link.enabled },
                set: { store.wrappedValue.setLinkEnabled($0) }
            )) {
                Text("Chain tomorrow morning")
                    .font(.display(15))
                    .foregroundStyle(.bpInk)
            }
            .tint(.bpPurple)

            // The way in. Sits beside the chain toggle because it is the same
            // edge asked the other way round, not a separate feature.
            Button {
                store.wrappedValue.setTrackMode(true)
            } label: {
                Label("Track to sleep", systemImage: "moon.zzz.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.bpInk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .neoPill(fill: .bpCard)
            }
            .buttonStyle(.plain)

            if store.wrappedValue.link.enabled {
                HStack(alignment: .bottom, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        fieldLabel("Sleep needed")
                        HStack(spacing: 6) {
                            TextField("11", value: sleepHoursBinding(store), format: .number)
                                .keyboardType(.decimalPad)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 72)
                            Text("hours")
                                .font(.footnote)
                                .foregroundStyle(.bpMuted)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        fieldLabel("Who's sleeping")
                        TextField("Optional", text: Binding(
                            get: { store.wrappedValue.link.sleeper },
                            set: { store.wrappedValue.link.sleeper = $0 }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }
                }
            }
        }
    }

    /// Sleep need is stored in minutes and edited in hours, matching the web.
    private func sleepHoursBinding(_ store: Bindable<PlanStore>) -> Binding<Double> {
        Binding(
            get: { Double(store.wrappedValue.link.sleepNeed) / 60 },
            set: { hours in
                guard hours.isFinite, hours >= 0 else { return }
                store.wrappedValue.link.sleepNeed = Int((hours * 60).rounded())
            }
        )
    }

    private var dayIsDerived: Bool {
        store.link.enabled && store.activeKey == .morning
    }

    private var targetFieldLabel: String {
        guard store.link.enabled else { return "Be ready by" }
        return store.activeKey == .evening ? "Lights out at" : "Be there by"
    }

    private var heroTargetLabel: String {
        guard store.link.enabled else { return "Be ready by" }
        return store.activeKey == .evening ? "Lights out" : "Be there by"
    }

    private func stepsSection(store: Bindable<PlanStore>, result: PlanResult) -> some View {
        Section {
            if overviewMode {
                overviewRows(store: store, result: result)
            } else {
                editorRows(store: store, result: result)
            }
        } header: {
            HStack {
                // In track mode this list is the wind-down between the front
                // door and lights out, so it says so.
                sectionTitle(store.wrappedValue.track.on ? "Wind-down" : "Steps")
                Spacer()
                viewToggle
                if !overviewMode && store.wrappedValue.plan.steps.count > 1 {
                    // Not EditButton(): it labels itself "Edit", which collides with
                    // the toggle's own EDIT half right beside it — two controls
                    // reading the same and doing different things. This one is about
                    // reordering and deleting rows, so it says so.
                    reorderButton
                }
            }
        }
        .confirmationDialog("Clear all steps?", isPresented: $showingClearConfirm, titleVisibility: .visible) {
            Button("Clear all", role: .destructive) { store.wrappedValue.clearSteps() }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// Enters the List's own edit mode for drag-reorder and swipe-delete.
    private var reorderButton: some View {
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

    /// Segmented Edit / Overview control, matching the web `.view-toggle`.
    private var viewToggle: some View {
        HStack(spacing: 0) {
            toggleHalf("Edit", active: !overviewMode) { overviewMode = false }
            Rectangle().fill(.bpInk).frame(width: 2)
            toggleHalf("Overview", active: overviewMode) { overviewMode = true }
        }
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(.bpInk, lineWidth: 2))
        .textCase(nil)
    }

    private func toggleHalf(_ label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .bold))
                .kerning(0.5)
                .textCase(.uppercase)
                .foregroundStyle(active ? Color.white : .bpInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(active ? Color.bpPurpleElectric : .bpCard)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }

    @ViewBuilder
    private func overviewRows(store: Bindable<PlanStore>, result: PlanResult) -> some View {
        let steps = store.wrappedValue.plan.steps
        if steps.isEmpty {
            Text("No steps yet. Switch to Edit to add some.")
                .font(.subheadline)
                .foregroundStyle(.bpMuted)
                .plainRow()
        } else {
            let now = Date()
            let dayStart = Calendar.current.startOfDay(for: result.target)
            ForEach(Array(steps.enumerated()), id: \.element.id) { idx, step in
                let start = idx < result.startTimes.count ? result.startTimes[idx] : nil
                OverviewRowView(
                    step: step,
                    start: start,
                    overflow: (start.map { $0 < dayStart }) ?? false,
                    state: rowState(start: start, minutes: step.minutes, now: now),
                    origin: store.wrappedValue.resolveOrigin(for: step.id)?.place
                )
                .plainRow()
            }
            // In track mode the list closes on being asleep, not on being ready.
            OverviewTargetRow(target: result.target,
                              eventName: store.wrappedValue.track.on
                                ? "Asleep" : store.wrappedValue.plan.eventName)
                .plainRow()
        }
    }

    private func rowState(start: Date?, minutes: Int, now: Date) -> OverviewRowView.RowState {
        guard let start else { return .upcoming }
        let end = start.addingTimeInterval(TimeInterval(minutes) * 60)
        if now >= end { return .done }
        if now >= start { return .now }
        return .upcoming
    }

    @ViewBuilder
    private func editorRows(store: Bindable<PlanStore>, result: PlanResult) -> some View {
            // Iterate the *binding* so each row holds an identity-resolved
            // binding. `store.plan.steps[idx]` looked equivalent but captured a
            // fixed index: a row that outlived its element by even one frame —
            // a swipe-delete, Clear all, a starter swapping the list, a tab
            // switch to a shorter plan — read past the end and trapped with
            // "Index out of range". The position
            // still comes from the array, but only to look up a start time,
            // and only when it's in range.
            ForEach(store.plan.steps) { $step in
                let idx = store.wrappedValue.plan.steps.firstIndex { $0.id == step.id }
                let start: Date? = idx.flatMap { $0 < result.startTimes.count ? result.startTimes[$0] : nil }
                StepRowView(
                    step: $step,
                    startTime: step.minutes > 0 ? start : nil,
                    overflow: (start.map { $0 < Calendar.current.startOfDay(for: result.target) }) ?? false
                )
                // A bordered card per row, inset to the same gutter as the cards
                // above. Edge-to-edge white slabs on paper read as floating.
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

                Button {
                    store.wrappedValue.addTravelStep()
                } label: {
                    Label("Travel", systemImage: "car.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.bpInk)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .neoPill(fill: .bpCard)
                }
                .buttonStyle(.plain)

                Spacer()
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            HStack(spacing: 10) {
                if !store.wrappedValue.plan.steps.isEmpty {
                    Button {
                        startAddToDay()
                    } label: {
                        Label(store.wrappedValue.planInDay ? "Show in Day" : "Add to Day",
                              systemImage: store.wrappedValue.planInDay ? "calendar" : "calendar.badge.plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.bpInk)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .neoPill(fill: Color(hex: 0xEFE6FB))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Adds this plan to your Day as one block, done by the target time")

                    Button(role: .destructive) {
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
    }

    private var placesSection: some View {
        Section {
            PlacesView()
                .plainRow()
        } header: {
            sectionTitle("Places")
        }
    }

    private var templatesSection: some View {
        Section {
            TemplatesView()
                .plainRow()
        } header: {
            sectionTitle("Templates")
        }
    }

    // MARK: Plan → Day

    /// Shown while the open plan writes through to a template and its Day blocks.
    private func linkBanner(_ template: Template) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Button(action: backToDay) {
                        Label("Back to your day", systemImage: "chevron.left")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .neoPill(fill: .bpPurpleElectric)
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 4)
                    Menu {
                        Button("Unlink", systemImage: "link.badge.plus", role: .destructive) { store.unlink() }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                            .foregroundStyle(.bpPurpleElectric)
                    }
                    .accessibilityLabel("Link options")
                }
                (Text(Image(systemName: "link")) + Text(" ") + Text(template.name).bold().foregroundColor(.bpPurple)
                    + Text(" is in your Day. Edits here update it."))
                    .font(.footnote)
                    .foregroundStyle(.bpInk)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0xF3EEFC)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.bpPurpleElectric, lineWidth: 2))
            .plainRow()
        }
    }

    /// Unsaved work set aside when a Day block's plan was opened over it.
    private func draftBanner(_ draft: Plan) -> some View {
        let title = draft.eventName.trimmingCharacters(in: .whitespaces)
        let n = draft.steps.count
        return Section {
            VStack(alignment: .leading, spacing: 10) {
                (Text(Image(systemName: "tray.and.arrow.down")) + Text(" Your earlier plan ")
                    + Text(title.isEmpty ? "(\(n) step\(n == 1 ? "" : "s"))" : "“\(title)”").bold()
                    + Text(" is set aside."))
                    .font(.footnote)
                    .foregroundStyle(.bpInk)
                HStack(spacing: 10) {
                    Button { store.restoreDraft() } label: {
                        Text("Bring it back")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.bpInk)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .neoPill(fill: .bpCard)
                    }
                    .buttonStyle(.plain)
                    Button { store.draft = nil } label: {
                        Text("Discard")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.bpMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(.bpCard))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.bpRule, lineWidth: 2))
            .plainRow()
        }
    }

    /// Plan → Day, landing on (and outlining) this plan's block.
    private func backToDay() {
        store.requestBackToDay()
        mode = "day"
    }

    private func startAddToDay() {
        // Already in the Day: go to it rather than add it twice.
        if store.planInDay { backToDay(); return }
        if let name = store.addToDayName {
            addToDay(named: name)
        } else {
            dayName = ""
            askingDayName = true
        }
    }

    private func addToDay(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        if store.addToDayConflicts(trimmed) {
            confirmOverwrite = trimmed
        } else {
            commitAddToDay(trimmed)
        }
    }

    private func commitAddToDay(_ name: String) {
        // Never drop a plan onto a Day showing some other date; ask first.
        switch store.addToDayDate() {
        case .refused(let why):
            dateRefusal = why
            return
        case .move(let plan, let day):
            dateClash = (name, plan, day)
            return
        case .fits:
            break
        }
        if store.addPlanToDay(name: name) != nil { mode = "day" }
    }

    // MARK: Helpers

    /// The card surface behind a step row. Drawn as a row background rather than
    /// wrapping the steps in one `VStack` card, because `.onMove` / `.onDelete`
    /// / `EditButton` only work on real `List` rows.
    private var stepRowBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(.bpCard)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.bpInk, lineWidth: 2)
            )
    }

    /// Section title: purple like the web `h2`, with the same rule trailing off
    /// the end so sections read as anchored rather than free-floating.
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

    /// Bridge the "HH:mm" string in the model to a DatePicker Date binding.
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

private extension View {
    /// Make a List row borderless/transparent with comfortable horizontal insets.
    func plainRow() -> some View {
        self
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 20))
    }
}
