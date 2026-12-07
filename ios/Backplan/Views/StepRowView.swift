import SwiftUI

struct StepRowView: View {
    @Environment(PlanStore.self) private var store
    @Environment(ChecklistStore.self) private var checklists
    /// The chip jumps to the Checklists tab, whichever skin is showing.
    @AppStorage("backplan.mode") private var mode = "plan"
    @AppStorage("backplan.simpleTab") private var simpleTab = "plan"
    @Binding var step: Step
    let startTime: Date?
    let overflow: Bool

    @FocusState private var durationFocused: Bool
    @Environment(\.simpleSkin) private var simpleSkin

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("Step name", text: $step.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.bpInk)
                    .submitLabel(.done)

                // Simple leaves travel out; a step that already travels keeps
                // its toggle so it can be switched off.
                if !simpleSkin || step.travel != nil {
                Button {
                    store.toggleTravel(stepID: step.id)
                } label: {
                    Image(systemName: step.travel?.mode.symbol ?? "car.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(step.travel != nil ? .bpInk : .bpMuted)
                        .frame(width: 30, height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 9)
                                .fill(step.travel != nil ? Color.bpLimeTint : Color.bpCard)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9)
                                .strokeBorder(step.travel != nil ? Color.bpInk : Color.bpRule, lineWidth: 1.5)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(step.travel != nil ? "Turn off travel lookup" : "Look up real travel time")
                }
                checklistMenu
            }

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    TextField("0", value: $step.duration, format: .number)
                        .keyboardType(.decimalPad)
                        .focused($durationFocused)
                        // Typing over an auto-filled number claims it; refreshes
                        // stop overwriting from here on.
                        .onChange(of: step.duration) { _, _ in
                            if durationFocused, step.travel != nil { step.travel?.manual = true }
                        }
                        .multilineTextAlignment(.center)
                        .frame(width: 56)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(.bpRule, lineWidth: 1.5)
                        )
                        .toolbar {
                            if durationFocused {
                                ToolbarItemGroup(placement: .keyboard) {
                                    Spacer()
                                    Button("Done") { durationFocused = false }
                                }
                            }
                        }

                    Picker("Unit", selection: $step.unit) {
                        ForEach(DurationUnit.allCases) { u in
                            Text(u.label).tag(u)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 110)
                }

                Spacer()

                if let t = startTime {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("start")
                            .font(.caption2)
                            .foregroundStyle(.bpMuted)
                            .textCase(.uppercase)
                        Text(Fmt.time(t))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(overflow ? .bpCoral : .bpLimeInk)
                    }
                }
            }

            if step.travel != nil {
                TravelDetailView(stepID: step.id)
            }
            if let id = step.checklist, let list = checklists.list(id) {
                checklistChip(list)
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: Checklist — a step can run a routine list. KEEP IN SYNC with the
    // web stepChecklistHTML.

    private var checklistMenu: some View {
        let on = step.checklist.flatMap { checklists.list($0) } != nil
        return Menu {
            Section("Run a checklist at this step") {
                ForEach(checklists.lists) { l in
                    Button {
                        step.checklist = l.id
                        // A list that knows how long it takes sets the step to that.
                        if l.totalMinutes > 0 { step.duration = Double(l.totalMinutes); step.unit = .min }
                    } label: {
                        if l.id == step.checklist { Label("\(l.glyph) \(l.name)", systemImage: "checkmark") }
                        else { Text("\(l.glyph) \(l.name)") }
                    }
                }
            }
            if on {
                Button("No checklist", role: .destructive) { step.checklist = nil }
            }
        } label: {
            Image(systemName: on ? "checklist.checked" : "checklist")
                .font(.caption.weight(.semibold))
                .foregroundStyle(on ? .bpPurpleElectric : .bpMuted)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 9).fill(on ? Color(hex: 0xF3EEFC) : Color.bpCard))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(on ? Color.bpPurpleElectric : Color.bpRule, lineWidth: 1.5))
        }
        .accessibilityLabel(on ? "Change the checklist for this step" : "Run a checklist at this step")
    }

    private func checklistChip(_ list: Checklist) -> some View {
        let n = list.items.count
        let status = (list.isComplete ? "all clear ✓" : list.run != nil ? "\(list.checkedCount)/\(n)" : "\(n) item\(n == 1 ? "" : "s")")
            + (list.totalMinutes > 0 ? " · ~\(Fmt.duration(list.totalMinutes))" : "")
        return HStack(spacing: 8) {
            chipButton(list, status: status)
            // Offer, never force, to match the list's length.
            if list.totalMinutes > 0, step.minutes != list.totalMinutes {
                Button("Use \(Fmt.duration(list.totalMinutes))") {
                    step.duration = Double(list.totalMinutes)
                    step.unit = .min
                    if step.travel != nil { step.travel?.manual = true }
                }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.bordered)
            }
        }
    }

    private func chipButton(_ list: Checklist, status: String) -> some View {
        Button {
            checklists.open(list.id, from: "plan")
            mode = "lists"
            simpleTab = "lists"
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "checklist")
                Text("\(list.glyph) \(list.name)").fontWeight(.bold)
                Text("· \(status)").foregroundStyle(.bpMuted)
                Image(systemName: "chevron.right").font(.caption2.weight(.bold))
            }
            .font(.footnote)
            .foregroundStyle(.bpPurple)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0xF3EEFC)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.bpPurpleElectric, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the checklist")
    }
}
