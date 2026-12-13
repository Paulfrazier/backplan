import SwiftUI

/// The two notes above a plan: "this is in your Day" and "an earlier plan is
/// set aside". Shared by PlanView and SimplePlanView.
struct PlanBanners: View {
    @Environment(PlanStore.self) private var store
    @AppStorage("backplan.mode") private var mode = "plan"
    @AppStorage("backplan.simpleTab") private var simpleTab = "plan"

    var body: some View {
        if let linked = store.linkedTemplate { linkBanner(linked) }
        if let draft = store.draft { draftBanner(draft) }
    }

    private func backToDay() {
        store.requestBackToDay()
        mode = "day"
        simpleTab = "day"
    }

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
}

private extension View {
    func plainRow() -> some View {
        self
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 20))
    }
}
