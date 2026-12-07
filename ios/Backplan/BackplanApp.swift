import SwiftUI
import UIKit

@main
struct BackplanApp: App {
    @State private var store: PlanStore
    @State private var timer: TimerController
    @State private var checklists = ChecklistStore()
    @State private var todos = TodoStore()
    /// `backplan://` links and the wake-up sheet they (and the moon button) open.
    @State private var router = DeepLinkRouter()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Before anything can be scheduled, so a boundary that fires while the
        // app is open is shown rather than dropped.
        NotificationService.shared.installDelegate()
        Skin.migrateToSimpleOnce()
        #if DEBUG
        DebugSeed.applyIfRequested()
        #endif
        let store = PlanStore()
        let timer = TimerController()
        // The launch case. After the armed snapshot is restored, because a roll
        // has to wait while its plan is the armed one.
        store.normalizeDates(hold: timer.dateHold)
        // Widget / Live Activity / Siri buttons run here (they're
        // `LiveActivityIntent`s), possibly in a background launch made just for
        // them — so the handler goes in before anything else can ask for it.
        IntentHandler.install(store: store, timer: timer)
        store.publishCountdownInputs(real: true)
        #if DEBUG
        DebugSeed.afterLaunch(store)
        #endif
        _store = State(initialValue: store)
        _timer = State(initialValue: timer)
    }

    @ViewBuilder private var root: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-BPWidgetGallery") {
            SleepWidgetGallery()
        } else if ProcessInfo.processInfo.arguments.contains("-BPCountdownGallery") {
            CountdownWidgetGallery()
        } else {
            RootView()
        }
        #else
        RootView()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            root
                .environment(store)
                .environment(timer)
                .environment(router)
                .environment(checklists)
                .environment(todos)
                .onOpenURL { router.handle($0, armedIsDay: timer.armedIsDay) }
                .sheet(isPresented: Binding(get: { router.showSleep }, set: { router.showSleep = $0 })) {
                    SleepSheet()
                        .environment(store)
                }
                // Palette is an intentionally light "paper" neobrutalist look with no
                // dark variants — pin to light so native controls don't render as
                // unreadable dark boxes on the white cards.
                .preferredColorScheme(.light)
                // A Live Activity can only be updated while the app is running,
                // so returning to the foreground is our one guaranteed chance to
                // catch up on boundaries that went by while we were suspended.
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        // Back from overnight: "tomorrow" may now be today.
                        store.normalizeDates(hold: timer.dateHold)
                        timer.syncLiveActivity()
                        checklists.resetStale()
                        todos.refresh()
                    }
                }
                // Midnight (or a clock / time-zone change) while the app is open.
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
                    .receive(on: DispatchQueue.main)) { _ in store.normalizeDates(hold: timer.dateHold) }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
                    .receive(on: DispatchQueue.main)) { _ in store.normalizeDates(hold: timer.dateHold) }
                // A held date (the armed plan, or last night's linked evening)
                // rolls once the hold lifts — a disarm, this morning's target
                // going by — which no notification announces. The web catches
                // it on its 1s tick; a minute is plenty, and it's a string
                // compare until something is actually stale.
                .task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(60))
                        store.normalizeDates(hold: timer.dateHold)
                    }
                }
                #if DEBUG
                .task {
                    // -BPArmDay: arm the Day at launch, for screenshots.
                    let args = ProcessInfo.processInfo.arguments
                    if args.contains("-BPArmDay") {
                        await timer.armDay(store.day, result: DayPlanner.armable(store.dayResult()))
                    }
                    // Now skin: -BPArmPlan arms the open plan; -BPDone and
                    // -BPLate N then drive Done / Running late, since the
                    // simulator can't take injected taps. -BPNowDemo alone
                    // means "preview": clear any countdown the timer restored.
                    if args.contains("-BPArmPlan") {
                        await timer.arm(key: store.activeKey, plan: store.resolved(store.activeKey))
                    } else if args.contains("-BPNowDemo") && timer.armed {
                        timer.disarm()
                    }
                    if args.contains("-BPDone") { await timer.finishCurrentStep() }
                    // -BPOpenURL backplan://sleep: follow a link at launch, for
                    // screenshots of what a widget tap opens.
                    if let i = args.firstIndex(of: "-BPOpenURL"), args.indices.contains(i + 1),
                       let url = URL(string: args[i + 1]) {
                        // A sheet asked for before the window is up is dropped.
                        try? await Task.sleep(for: .seconds(1))
                        router.handle(url, armedIsDay: timer.armedIsDay)
                    }
                    if let i = args.firstIndex(of: "-BPLate"), args.indices.contains(i + 1),
                       let n = Int(args[i + 1]) {
                        await timer.slip(minutes: n)
                    }
                    // Countdown widget: the intent handler driven as a tap
                    // would drive it, and the App Group chain checked against
                    // the timer (see DebugSeed.widgetLaunchArgs).
                    await DebugSeed.widgetLaunchArgs(store: store, timer: timer)
                    if timer.armed, let r = timer.armedResult {
                        let segs = r.segments.map { "\($0.name)@\(Fmt.time($0.start))-\(Fmt.time($0.end))" }
                        print("BPDEBUG armed slack=\(String(describing: timer.armedResult?.slack(at: Date()))) adj=\(String(describing: timer.adjustments)) alerts=\(timer.scheduledCount) segs=\(segs)")
                        fflush(stdout)
                    }
                }
                #endif
        }
    }
}
