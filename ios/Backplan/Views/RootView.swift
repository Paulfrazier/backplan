import SwiftUI

/// Plan | Day | Checklists | To-do. The selected tab is persisted, and either side can switch it —
/// "Add to Day" jumps to Day, a linked block's "Edit plan" jumps back.
///
/// The Now skin wraps the same two screens behind a Now tab. Classic's tab
/// storage holds "plan" / "day" / "lists" / "todo"; whether Now is showing is held
/// separately, so flipping back to Classic can never land on a tag it lacks.
struct RootView: View {
    @AppStorage("backplan.mode") private var mode = "plan"
    /// Simple's tab: "plan" / "day" / "lists" / "todo". Anything else reads as "plan".
    @AppStorage("backplan.simpleTab") private var simpleTab = "plan"
    @AppStorage(Skin.storageKey) private var skin = Skin.simple
    /// Now tab showing (Now skin only). Entering the skin always opens on it.
    @State private var onNow = true
    /// Kid view takes the whole screen; the `backplan://kid` link sets this too.
    @AppStorage(KidView.storageKey) private var kidView = false
    @Environment(DeepLinkRouter.self) private var router

    var body: some View {
        Group {
            if skin == Skin.now {
                nowTabs
            } else if skin == Skin.simple {
                simpleTabs
            } else {
                classicTabs
            }
        }
        // `backplan://now` / `backplan://day`. Initial too: a cold launch from a
        // widget can deliver the link before this view first appears.
        .onChange(of: router.tabRequest, initial: true) { _, request in
            guard let request else { return }
            // Simple has no Now; that link opens its plan.
            if skin == Skin.simple { simpleTab = request.tab == "day" ? "day" : "plan"; return }
            if request.tab == "now" {
                if skin == Skin.now { onNow = true } else { mode = request.classicTab }
            } else {
                onNow = false
                mode = request.tab
            }
        }
        .fullScreenCover(isPresented: $kidView) { KidView() }
    }

    private var simpleTabs: some View {
        let selection = Binding<String>(
            get: { ["plan", "day", "lists", "todo"].contains(simpleTab) ? simpleTab : "plan" },
            set: { simpleTab = $0 }
        )
        return TabView(selection: selection) {
            SimplePlanView()
                .tabItem { Label("Plan", systemImage: "arrow.uturn.backward.circle") }
                .tag("plan")
            DayView()
                .environment(\.simpleSkin, true)
                .tabItem { Label("Day", systemImage: "calendar.day.timeline.left") }
                .tag("day")
            ChecklistsView()
                .tabItem { Label("Checklists", systemImage: "checklist") }
                .tag("lists")
            TodoView()
                .tabItem { Label("To-do", systemImage: "list.number") }
                .tag("todo")
        }
        .tint(.bpPurpleElectric)
    }

    private var classicTabs: some View {
        TabView(selection: $mode) {
            PlanView()
                .tabItem { Label("Plan", systemImage: "arrow.uturn.backward.circle") }
                .tag("plan")
            DayView()
                .tabItem { Label("Day", systemImage: "calendar.day.timeline.left") }
                .tag("day")
            ChecklistsView()
                .tabItem { Label("Checklists", systemImage: "checklist") }
                .tag("lists")
            TodoView()
                .tabItem { Label("To-do", systemImage: "list.number") }
                .tag("todo")
        }
        .tint(.bpPurpleElectric)
    }

    private var nowTabs: some View {
        // Plan / Day still write `mode` to jump between each other; that only
        // happens from those tabs, i.e. while Now isn't showing.
        let selection = Binding<String>(
            get: { onNow ? "now" : mode },
            set: { tag in
                if tag == "now" { onNow = true } else { onNow = false; mode = tag }
            }
        )
        return TabView(selection: selection) {
            NowView(open: { selection.wrappedValue = $0 })
                .tabItem { Label("Now", systemImage: "timer") }
                .tag("now")
            PlanView()
                .tabItem { Label("Plan", systemImage: "arrow.uturn.backward.circle") }
                .tag("plan")
            DayView()
                .tabItem { Label("Day", systemImage: "calendar.day.timeline.left") }
                .tag("day")
            ChecklistsView()
                .tabItem { Label("Checklists", systemImage: "checklist") }
                .tag("lists")
            TodoView()
                .tabItem { Label("To-do", systemImage: "list.number") }
                .tag("todo")
        }
        .environment(\.nowSkin, true)
        .tint(.bpPurpleElectric)
        .onAppear { onNow = true }
    }
}
