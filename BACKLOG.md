# Backplan — Backlog

Roadmap for features beyond the MVP. Backplan is a single-file static app
(`index.html`, vanilla JS, localStorage) — keep that constraint in mind; prefer
no-backend / client-only solutions where possible.

## Done
- [x] **Type a line, see the day fill up** — web + iOS. Paul (Dec 13): "yesterday
  was going rock climbing, then lunch, then picking up kids. thinking if I have a
  flow that allows me to easily enter those tasks give them times, and visualize
  how much of the day it eats."
  - **One box.** `climbing 10-12, lunch 12:30 45m, pick up kids 3pm` → Day blocks,
    with what it understood shown as you type. Commas, new lines or "then"
    separate things. No am/pm: 7–11 is morning, 12–6 afternoon, unless the words
    (dinner, breakfast) or the thing before it on the line say otherwise. "by 5"
    pins the end. No length: a usual one, shown as "about".
  - **Placement.** Timed things go in clock order; untimed ones stay beside their
    neighbour on the line and float by the usual Day rules (backwards from the
    next pin).
  - **The bar.** The waking day to scale (8 AM–9 PM, editable, per device), travel
    hatched, now marked. Taken / free / % / longest free stretch, counted a minute
    at a time so overlaps count once. Free is only within the waking day; a late
    movie stretches the bar (shaded) and counts as taken. Tap a block to open it.
  - **Day is in Simple mode**: box, bar, one-line rows that open to the existing
    controls. Leave-by card, countdown and tray stay in Classic / Now. Simple's
    Plan now shows the "Back to your day" and set-aside banners, since a block can
    lead there.
  - A first visit starts empty; the seeded Climb / Pick-up demo blocks would have
    mixed with what you typed.
  - Mirrored: web `parseDayLine` / `addDayLine` / `computeDayBar` ↔ iOS `DayLine`,
    `PlanStore.addDayLine`, `DayBar`.
  - Verified: web headless (phone + desktop widths); iOS `-BPSelfCheck` 5d (28 new
    checks). Real taps on iOS unverified.
  - Not done: saving places from Simple (travel needs a place set up under More
    options), calendar import, looking back at past days.
- [x] **How long a checklist takes, and checklists in the Day** — web + iOS.
  Paul (Dec 7): "did you not build in how long a task takes … item is fine i
  guess, i def want ability to just set a time for whole list even if items
  don't have detail … since some might be super quick but to be able to budget
  time, want to be able to add repeat checklists to day plan."
  - **Durations.** Optional minutes per item (`item.minutes`) and for the whole
    list (`checklist.minutes`, "Takes about … min"). The list's own number wins;
    otherwise items add up. Card "8 items · ~10 min"; run header "~7 min left"
    (list number: its unticked *share*; items: unticked items' sum). Mirrored
    web `clMinutes`/`clMinutesLeft` ↔ iOS `Checklist.totalMinutes`/`minutesLeft`.
  - **Plan steps.** Linking a list sets the step to its total; if they drift
    apart the chip offers "Use 10 min" (never forced).
  - **Day.** Every checklist is a tray chip; the block is as long as the list (5
    min if untimed), carries `checklist` (web block / iOS `DayBlock.checklist`,
    `TrayItem.checklist`, payload `bp.cl.<id>`), shows "☑ 2/8 →" to open it
    (back button "← Back to your day") and "Use ~10 min" on drift.
  - Verified: web headless; iOS self-check 168/168.
- [x] **Checklists ↔ plans, and a time for a list** — web + iOS. Paul (Dec 7):
  "lets also explore linking routine lists to plans and setting an optional
  time for lists."
  - **A step can run a checklist.** ☑ on a step row (web: inline chip picker;
    iOS: menu) links a list (`step.checklist` = list id, optional, carried
    through templates). The row then shows "☑ 🚪 Leaving the house · 3/8 →";
    tap opens that list's run screen, whose back button becomes "← Back to
    plan". Progress shows on the chip on return. Deleting a list unlinks its
    steps (web; iOS just hides a chip whose list is gone).
  - **A list can have a time** (`checklist.at`, "HH:mm", every day). Set in the
    list editor. Shown on the card ("⏰ 8:15 AM").
  - **When a list is for** = the soonest of its own time today and the start of
    any plan step (either night-pair half) that runs it, if still ahead or up to
    30 min gone. Cards say "In School run · 7:50 AM" for the step case.
  - **Up next.** A list due within 90 min (or ≤30 min late) and not cleared
    since moves to the top with an "Up next" badge; the rest keep your order.
    Constants mirrored web `CL_SOON_*` ↔ iOS `ChecklistWhen`.
  - **iOS daily reminder** for a list with a time (`UNCalendarNotificationTrigger`,
    repeats, id prefix `backplan.checklist.` so arming/stopping a countdown
    never removes them). Rescheduled only when a list's time/name/size changes.
    The web has no push.
  - Verified: web headless (link, chip, open, tick, back, progress, time,
    ordering); iOS `-BPSelfCheck` 5a2 (6 checks, 161/161 pass).
  - Next: the Now / countdown hero shows the current step's checklist (needs
    the id carried through segments and armed snapshots); step-start
    notification names the list; a list with a time appears on the Day.
- [x] **Seamless Day ↔ Plan** — web + iOS. Paul (Dec 7): "need it more seamless
  to go between day view and plan view, and be able to start a plan in day view,
  can pull you into plan view." A Day block and its plan are now one thing at
  two zooms. His phone showed the friction: two "New thing 123…" blocks from
  pressing Add to Day twice.
  - **Day → Plan without a prompt.** "Edit plan" no longer asks "replace the plan
    you have open?". Unsaved, unlinked work in Plan is *set aside* (one slot,
    `backplan:draft` / `backplan.draft`) with a "Bring it back / Discard" banner
    in Plan. A linked plan is never set aside (it lives in its template). The one
    remaining prompt: setting aside would discard an *older* set-aside plan.
  - **Opens on the Day's terms.** Plan opens on the Day's date, the block's
    finish time (its "done by" pin, else its computed end rounded to 5) and
    titled with the block's name. Written into the template first so syncLinked
    doesn't read the open as a target edit.
  - **Start a plan in Day.** Tray chip "New plan" (an empty linked plan-block,
    straight into Plan; draggable too) and "Make it a plan" on any plain block
    (becomes a one-step plan of itself, pin and place kept). Names are made
    unique ("New plan 2").
  - **The opened block follows.** A target edit in Plan pins *that* block "done
    by" the new time (`dayFocusId` / `dayFocusID`, session-only), even if it was
    floating. Other blocks of the same template keep the old rule (follow only if
    still pinned at the old target).
  - **Names follow both ways.** Retitling a linked plan ("What's it for?")
    renames its template and blocks; renaming a linked block in the Day renames
    the template and the plan's title (if that matched or was blank). Only to a
    free name. Web links blocks by template *name*, so a rename rewrites
    `b.link` and both plan halves' `linked`; iOS links by UUID.
  - **Plan → Day.** Link banner leads with "← Back to your day", which lands on
    and flashes the block. "Add to Day" becomes "Show in Day" once the linked
    plan has a block, so it can't be added twice.
  - Verified: web headless run of every path; iOS `-BPSelfCheck` section 5a (11
    new checks, 155/155 pass). On-device taps unverified.
- [x] **Simple mode (default skin)** — web + iOS. Paul (Dec 6): "it was a bit
  confusing with all the options we've added … need to be able to do a plan
  easily." A third skin beside Classic and Now, and now the default: one plan
  on one screen, in the order you think it — Be ready by [time] [Today /
  Tomorrow] → Start at … → Steps (add / quick-add / reorder) → Start countdown
  → "Or start from a routine" (starters).
  - **Hidden, not deleted.** Day, Now, the night pair, track-to-sleep, travel
    lookups, places, saved templates, event name and Overview are all one
    "More options" tap away (web: title-row link; iOS: toolbar button). From
    Classic / Now, "Simple mode" (web) or the Layout menu (iOS) comes back.
  - **Entering Simple switches the night pair and track-to-sleep off** and
    forces Edit view, so the screen only ever answers one question. Off, not
    erased: the morning plan and sleep settings survive.
  - **One-time migration**: the first load after this shipped moves everyone
    onto Simple (`backplan:simpleIntro` / `backplan.simpleIntro`); choosing
    Classic or Now afterwards sticks. `?skin=simple|classic|now` / `-BPSkin`.
  - Web Simple is the Classic DOM re-ordered (flex `order`) and trimmed with
    CSS so they can't drift; iOS `SimplePlanView` reuses the result card, step
    rows, quick-add bar and arm bar. A step that already travels keeps its 🚗
    toggle so it can be turned off.
  - "Target time" now reads "Be ready by" everywhere.
- [x] Backwards time math (target → per-step start times → overall start)
- [x] Timeline strip with "now" marker + countdown
- [x] Templates saved to localStorage
- [x] Previous-day overflow detection
- [x] **Reorder steps** — drag handle (Pointer Events, mouse + touch) and keyboard
  (focus handle, ↑/↓). Smooth make-space animation; commits to `state.steps` on drop.
- [x] **Quick Add tasks** — one-tap chips that append a fully-formed step (name +
  duration, no typing). Web + iOS. Inspired by ReadyBy; our differentiator is free +
  frictionless. Presets live in a shared list (`QUICK_ADDS` / `Starters.quickAdds`).
- [x] **Starter plans (prebuilt templates)** — one-tap full routines (School
  drop-off, Out the door, Catch a flight, Dinner reservation, Bedtime). Replace the
  current step list; keep target/event. Shown above saved templates. Web + iOS.
- [x] **Day view (prototype, `day-view` branch)** — a second tab for planning a
  whole day instead of one target. Pin the blocks that can't move (pick-up at 3:00),
  drag flexible blocks (Climb 1h) in from a bottom tray; flex blocks between two
  pinned ones stack *backwards* from the later one, so slack collects at the front
  and the hero answers "leave by". Blocks can carry a saved place; legs between
  places route through the same BRouter cache (tap a leg to cycle drive/bike/walk).
  Gaps show free time or "over by N min". Saved Plan templates appear in the tray
  as one block of their total length. Web only so far; `backplan:day` +
  `backplan:mode` in localStorage.
  - **Plan → Day ("plan-blocks").** Plan's "→ Add to Day" drops the whole plan in
    as one block that keeps its steps, pinned **done by** the plan's target (pins
    can be "starts" or "done by"). Saved templates in the tray do the same,
    unpinned. Expand to see each step's clock time.
  - **Bridging.** A plan-block's first travel leg leaves from wherever the day
    has you (Climb at the gym → pick-up bikes gym → school, re-routed), not the
    plan's own start; one tap flips it back to "from Home". Its last destination
    becomes the origin for the next block.
  - **Linked.** Add to Day saves the plan as a template and links the block;
    while the Plan shows "Linked to your Day", edits write through to the
    template and every block made from it. "Edit plan" on a block reopens it
    linked. Pins stay per block.
  - **iOS:** ported — Plan | Day tabs, `DayPlanner` (pure port of
    `computeDay`), tray above the tab bar (tap, or long-press-drag into the
    List via `onInsert`), linking via template id.
  - Open: on-device touch-drag QA (web + iOS — the simulator can't inject
    touches), arming notifications for a whole day.
- [x] **Travel steps / map support** (was item #2 below) — a step can carry a
  drive/bike/walk leg with a From and To, and Backplan fills in the real routed
  duration. Web + iOS, no backend and no API keys.
  - **Routing: `brouter.de`**, key-free and `Access-Control-Allow-Origin: *`.
    Profiles `car-eco` / `trekking` / `hiking-beta`. Rejected `router.project-osrm.org`:
    its demo host ignores the profile entirely and only runs the car graph
    (`driving`, `cycling`, `foot` and even a bogus `bike` all return identical
    results), so `trip-shift/frontend/src/lib/geo.js`'s walk/bike numbers are
    actually car routes. openrouteservice needs a key.
  - **Search: Photon**, two passes merged (proximity-biased + bbox), ranked by
    textual match then distance from the anchor. Each bias alone fails the other's
    cases — measured: proximity-only sends "salt and straw" to Anaheim, bbox sends
    "Forest Grove Oregon" to "South Forest Grove Loop". Nominatim is the fallback.
  - **Saved places + chaining** — a leg with no explicit origin inherits the
    previous leg's destination, else the place marked home.
  - Times are **free-flow** (BRouter has no traffic model); the UI says so and
    padding stays the user's call via the Buffer chip.
- [x] **UI polish pass** — one line system and real containers, web + iOS.
  - **Lines.** Four competing border treatments collapsed to two tokens:
    `--line-strong` (2px ink) bounds a surface, `--line-hair` (1.5px `--rule`)
    divides inside one. The old `--border: #e6e6e6` was invisible on white, which
    is why the From/To fields read as unbounded; it's gone. iOS mirrors this with
    `Color.bpRule` — `bpBorder` survives only as a fill.
  - **Containers.** The result strip, timeline, and countdown were three floating
    blocks describing one fact; they're now one hero card (event name on its own
    line, so the two times share a baseline). Steps / Places / Templates each get
    a real panel instead of bare chips on the page background, and step rows are
    hairline-divided rows inside the Steps panel rather than N mini-cards. On iOS
    step rows became bordered cards (kept as `List` rows — a single `VStack` card
    would break `.onMove` / `.onDelete`).
- [x] **Overview mode** — the Steps section toggles between Edit and Overview
  (web + iOS, persisted: `backplan:view` / `@AppStorage("backplan.view")`).
  - **Why.** The old bar printed step names inside its segments, so it doubled as a
    schedule you could read. Making it a real progress bar took that away, and no
    amount of colour brings it back: at 390px with 7 steps a 15-minute segment has
    no room for a label, which is what put `Dr…` and `S.` on screen. The bar is a
    status indicator; the schedule needed its own surface.
  - **Rows**: start time · name · duration, with travel legs as the same one-line
    summary the collapsed editor row uses (`🚗 from → to · 0.9 mi · 4 min`). State
    mirrors the bar — past steps dim to 45%, the current one gets a lime row and a
    `NOW` badge. The list closes on the target itself in purple, so it ends where
    the plan does.
  - **Editing is fully hidden** in Overview — no text fields, steppers, drag handles,
    or delete buttons. That is the whole point: readable at arm's length.
  - Web gotcha: `.steps` / `.add-row` / `.quick-add` set an author `display`, which
    beats the `hidden` attribute's UA `display:none` — they need it stated
    explicitly. Init must run `applyViewMode()` before the `compute()` that renders
    the overview, or it renders empty.

- [x] **Timeline is a progress bar now** — web + iOS. The strip tinted segments from
  a four-colour cycle (`i % 4`) and drew step names inside them. Past four steps the
  colours repeated and meant nothing, and a 15-minute step inside a 2h35m plan had no
  room for its name — `.narrow` dropped it, `.tiny` dropped the duration too, so most
  segments were anonymous blocks ("Drive to airport" → `Dr…` at 390px).
  - **Colour encodes state**: one lime fill for the elapsed span at 28% opacity,
    `--lime-tint` on the current segment's full span, paper for what's left. The fill
    cuts across the active segment, so progress *through* the current step is free.
    Overrun turns the fill coral to match its status pill — a full lime bar would read
    as "all good" when it actually means the target is blown.
  - **Segments are tick boundaries only.** No text inside the bar at any width, so
    nothing truncates; `.narrow` / `.tiny` are gone. Ticks are ink at 24% alpha, not
    `--rule`, which washes out to nothing under the fill.
  - **The now-flag left the track.** Clipped to the capsule it collided with the corner
    radius and punched a white notch through the last segment; it now rides an unclipped
    rail above, clamped so the pill never hangs off the card.
  - **Upcoming segments alternate two tones of one hue** (`rgba(74,21,75,.16)` on
    even children / `Color.bpPurple.opacity(0.16)` on iOS — shipped at .07 first,
    which read on a desktop monitor and vanished on a phone). State-colour alone left
    the bar an empty white capsule before the plan started — which is the state you
    open a planning app in — so the shape preview the old rainbow gave for free had
    to come back, without meaning attaching to any particular colour. The flag rail
    collapses to 4px outside the plan window rather than holding open empty white.
  - **Naming moved below** into a NOW/NEXT block. iOS renders the timeline only while
    the target is still ahead (`PlanView` swaps in a "time has already passed" banner),
    so the coral overrun state is reachable on web only.
  - **Web splits render from tick.** `compute()` is on a 30s interval and rebuilt the
    strip via `innerHTML`; `tickTimeline()` now moves the fill/marker/text on a 1s
    interval without building DOM, which is what makes the fill glide. Text writes are
    change-guarded because `.hero` is an `aria-live` region.
  - **`PlanStatus`** (`Services/BackwardsPlanner.swift`) is the one place that turns a
    result + "now" into words; `ArmBar` and `PlanTimeline` were computing near-identical
    strings separately.

- [x] **Timer integration — live tracking** (was Backlog #1) — a plan can now be
  armed against the real clock: a countdown to the moment you have to start, a
  phase, browser/local notifications at every step, and an iOS Live Activity on
  the Lock Screen and Dynamic Island. Web + iOS.
  - **"Start countdown", not "Arm".** The internal vocabulary stays *armed*
    (`TimerController`, `KEY_ARMED`), but the button says what it does. iOS's
    old "Arm plan" / "Disarm" moved to match the web rather than the reverse —
    "arm" is a word this app's users never say out loud.
  - **The snapshot is the feature.** Arming freezes the resolved chain
    (segments, absolute start/end times, the target) to `backplan:armed` /
    `backplan.armed`. Re-deriving it on every tick was the obvious alternative
    and it is wrong: an edit — or a midnight rollover — would silently slide the
    countdown under someone who is currently *relying* on it. Frozen, any
    divergence gets **reported** instead. The stale banner ("Plan changed since
    you started the countdown" + Re-arm) is that report, and it is compared
    against the armed *half* of the night pair, not the half being edited —
    switching tabs is not a change to the armed plan.
  - **Two clocks, deliberately.** `PlanStatus` says what is *happening*
    ("Get dressed · 4 min left"). The new `PlanCountdown` / `tickArm()` says what
    to *count to*: the chain start before the plan begins, the end of the running
    step while it does, the target once the last step is running. A clock aimed
    at anything else runs past zero and stops meaning anything. Phase words are
    Not started / Start now / Step N of M / Running over — "Start now" is the
    last minute before the chain start, because at T-30s "not started" is the
    wrong thing to tell someone.
  - **Web got the `PlanStatus` consolidation too.** iOS already had one place
    that turns a result + "now" into words; web had that logic inlined in
    `tickTimeline`. It is now `planStatus(segments, chainEnd, now, precise)`,
    shared by the timeline strip and the arm strip, with `precise` swapping
    minutes for an H:MM:SS clock. `compute()` also lost its copy of the backwards
    walk to `planSegments(plan)` — arming and the stale check need that walk for
    a plan that isn't the one on screen.
  - **The arm strip lives outside `.hero` on purpose.** The hero is an
    `aria-live` region; a clock that reprints every second inside one never stops
    announcing itself. Only the phase word is live, and it changes at boundaries.
    Same reason the clock uses `font-variant-numeric: tabular-nums` /
    `.monospacedDigit()` — proportional figures make it jitter sideways once a
    second, and it is the only thing on the page repainting that fast.
  - **Guards, both platforms:** never arm a target that has already passed, never
    arm a plan with no *timed* steps. A plan of zero-duration steps produces no
    segments and would arm a countdown with nothing in it. The button disables
    itself and says which one it is.
  - **Notifications degrade rather than block.** Permission is requested on the
    click that arms (browsers drop a request with no gesture behind it), and the
    note under the button states the outcome — granted / blocked / unsupported —
    with the countdown running either way. Boundaries already in the past are
    marked fired *silently* on arm and on restore: reopening the tab after lunch
    should not dump six alerts about steps that finished an hour ago.
  - **Live Activity (iOS).** New `BackplanWidgets` app-extension target; the
    `ActivityAttributes` lives in `ios/Shared` and compiles into both processes so
    the payload's shape can't drift. Lock Screen card + Dynamic Island compact /
    minimal / expanded.
    - Every countdown is `Text(timerInterval:)`, never a formatted string. **The
      system owns the seconds**, so the app pushes a new state only when the
      *words* change — at a step boundary. A one-second push loop would be
      rate-limited into uselessness; a seven-step plan needs eight updates, and
      `TimerController` gets them by sleeping until the next boundary rather than
      polling.
    - **`Activity` is not `Sendable`.** Holding one in a `@MainActor` property and
      then `await`ing a method on it is a hard Swift 6 error ("sending 'activity'
      risks causing data races"). `LiveActivityService` is therefore a stateless
      enum that looks the live activity up from `Activity.activities` inside each
      call — which also means it survives a relaunch, where a stored handle would
      have been lost while the card kept running.
    - **The Dynamic Island's ground is black and cannot be tinted**, unlike the
      Lock Screen card (`activityBackgroundTint(.bpPaper)` keeps that one on
      paper). The first build used the paper palette's inks there — `bpPurple`
      #4A154B, `bpLimeInk` #3F6212 — and the island opened to its wider Live
      Activity shape with nothing legible inside it. `islandAccent` is the same
      three hues lifted for a dark ground; the Lock Screen keeps `accent`.
    - `NSSupportsLiveActivities: true` is required in the *app's* Info.plist.
      Without it `Activity.request` throws and nothing appears — no error in the
      UI, no card, no log worth reading.
    - Once the target is behind us there is nothing left to say, so the card is
      ended with `.after(target + 1h)` rather than left open: an overrun nobody
      disarms would otherwise sit on the Lock Screen until the system's own
      8-hour cap. Disarm still ends it `.immediate` — a disarm that leaves the
      card up reads as the button not having worked.
    - **Known limit:** local `Activity.update` only lands while the app is alive.
      A suspended app cannot advance the step name, so every state carries a
      `staleDate` set to the next boundary and the system dims the card rather
      than showing a confidently wrong step. Foregrounding re-syncs
      (`scenePhase`). Doing better needs push tokens and a server.
  - **iOS armed state now persists** (`backplan.armed`, `PlanResult` became
    `Codable`) to match the web's reload behaviour. Both sides discard a snapshot
    whose target is more than 6 hours behind — otherwise the app reopens onto a
    dead countdown insisting you are nine hours late for yesterday.

- [x] **Track to sleep** — the night edge (#5) read forwards from *now*. Web + iOS.
  - **The question.** You're out somewhere at 10pm. The pair answers "given the
    bedtime I set, does tomorrow survive?" — but standing in someone else's
    kitchen you never set a bedtime, and the thing you actually want is *"if I
    walk out the door right now, how much sleep do I get?"*, ticking down while
    you decide. Chain: **leave now → travel home → the wind-down → asleep →
    wake**. Output is a live sleep figure plus its inverse, the latest departure
    that still buys the full need.
  - **One model, three lenses — not two sleep models.** This is the decision that
    mattered. Wake, sleep need and the real lights-out deadline all still come
    from the pair's record; the shared arithmetic was extracted into
    `solveNight()` / `NightSolve.solve` so the bridge and the tracker can never
    drift into two answers for "when is lights out really". The tracker adds
    exactly two things the pair has nowhere to put: **the ride home**, and a near
    end anchored to the wall clock instead of to a typed target. Turning the mode
    on turns the pair's edge on, and turning that edge off takes the mode with
    it. Rejected: a standalone `trackSleepNeed` / `trackWake`, which would have
    been quicker and would have left two half-overlapping sleep models in a
    3,700-line file.
  - **Same edge, opposite anchor.** The pair pins *both* ends (a lights-out you
    chose, a morning you can't move) and measures the gap. The tracker pins only
    the far end and lets the near one ride the clock — one minute of sleep lost
    per minute spent deciding. That is the whole difference, and it is why this
    does **not** violate #5's guard: it is a third framing of the *same single
    edge*, not a second edge, not a chain of days.
  - **This subsumes #5's live line as the headline.** The pair already computed
    `startNowLightsOut` / `latestStart` and printed them as a grey footnote
    ("Start the evening by 10:04 — 22 min from now"). That footnote *was* this
    feature in miniature; track mode promotes it to 56px and adds the leg it was
    missing. The bridge keeps the footnote for the at-home case, where there is
    no trip to count.
  - **The ride home reuses the travel machinery wholesale** — same `routeLeg` /
    `RouteService`, same cache, same "free-flow" wording, same place search. But
    it is **not** a step in the evening plan: the wind-down routine is the same
    every night and the ride home is tonight-only, so parking it in the step list
    would leave a phantom "Drive home" in the bedtime plan forever and would
    double-count against the pair's own `latestStart`. It lives on the track
    record as a plain `Travel`.
  - **Destination is home, and only the origin is a field.** "Back-plan to home"
    is the premise; making the destination editable turns this back into a trip
    planner. `to` is resolved from the home place at refresh time rather than
    stored, so moving house doesn't strand the leg. No home place → the ride
    contributes **zero minutes** and says so. An unrouted leg contributing a
    guess would be indistinguishable from a routed one in the headline figure.
  - **Wake is editable only where it is genuinely free.** With an empty morning
    plan, wake *is* the morning target, so the field writes straight through.
    With a morning routine present, wake is derived (obligation − routine) and
    the field is disabled with the derivation spelled out — a control that
    silently moved the school bell would be a lie. Entering track mode therefore
    enables the pair *without* seeding `MORNING_SEED`, unlike the Chain checkbox:
    the tracker's question is sleep, and an empty morning is what makes the wake
    time directly settable.
  - **The morning offset is the one piece of genuinely new math.** The pair
    derives which day the morning lands on from the *evening plan's*
    Today/Tomorrow toggle. Track mode has no such toggle and, worse, is the one
    mode routinely used after midnight — so it takes the **next occurrence of
    wake after now** (`solveNight(0).wake > now ? 0 : 1`). Without this, a 12:40am
    departure plans for the 6am 29 hours away and reports 28 hours of sleep.
  - **Sleep is floored, not rounded.** Claiming a minute you don't have is the
    one error the headline number is not allowed to make.
  - **Two clock resolutions on purpose.** The sleep figure is minute-grain (it
    visibly drops once a minute); the departure deadline carries a H:MM:SS hand,
    because that is the thing genuinely running out. Verdict bands match the
    bridge exactly — on track / tight (≤15 min short) / short — so one night
    can't read "tight" in one lens and "fine" in the other.
  - **The mode swaps surfaces, it doesn't stack.** Hero, plan tabs, bridge and
    the target card all step back: every one of them reads out from a bedtime you
    didn't type here. The Steps list stays and is retitled **Wind-down**, because
    trimming it is the one lever the figure answers to. Wake and sleep need come
    along into the tracker card, since the card that normally holds them is the
    one being hidden. iOS additionally hides the arm bar — "Arm plan" beside a
    card deriving lights-out from now would be arming a different question.
  - **Web gotchas.** The whole section is `aria-live`, so it keeps the same
    render-once / tick-often split the bridge uses: `renderTrack()` rebuilds the
    ride controls and never touches them via `innerHTML` (the origin is a live
    text input someone may be mid-search in), `renderTrackLive()` runs on the 1s
    interval. `.field` only stacks its label inside `.target-row`, so `.track-tail`
    has to restate it. The origin autocomplete gets its own handler pair rather
    than joining the step list's delegation — the same shape the Places
    add-field already has — while reusing `renderPlaceMenu` / `menuResults` so
    the three fields can't drift.
  - **iOS gotchas.** `TrackState` needs a hand-written lenient `init(from:)` and
    `PairSnapshot.track` has to be `Optional`: a default value does **not** make
    a key optional to the synthesized decoder (same trap `PlaceRef` documents),
    and one missing key would take the whole saved pair down with it. The
    ticking `TimelineView` wraps only the figure and verdict — wrapping the ride
    controls too would rebuild their sheet/loading `@State` every second.
  - **Mode state is persisted.** Losing it on a refresh mid-evening is worse than
    opening in it once, and Exit is one tap. The storage record stays `v: 2` with
    an additive `track` key, so it round-trips through a build that predates it.

- [x] **Collapsible travel legs** — once both endpoints resolve, a leg folds to a
  one-line summary (`🚗 from → to · 0.9 mi · 4 min`) with a chevron to reopen. An
  error or a missing endpoint always renders expanded, since the fields are what
  needs fixing. Open/closed state is in-memory only (`travelOpen` / `userExpanded`),
  so reopening the app on a settled leg shows the tidy version.

- [x] **Now skin (experiment, behind a toggle)** — a second layout where the
  timer *is* the app, so the current version and the new idea can be lived with
  side by side. Web + iOS.
  - **A skin, not a fork.** Same data, same engine, same storage; Classic is
    untouched apart from one quiet switch ("Try the Now layout" / a toolbar "Now").
    Persisted as `backplan:skin` / `@AppStorage("backplan.skin")`, default classic;
    web also honours `?skin=now|classic`. Flipping mid-countdown loses nothing.
  - **Layout.** Tabs become Now | Plan | Day; Plan and Day are the Classic screens
    reused as *setup*, with their arm strip hidden (start/stop lives on Now). Now
    reads top to bottom: headline (the one next thing), the big clock + phase
    pill, a slack line, Done / Running late +5 +10, Up next, a lights-out line when
    the night pair is on (reuses `solveNight` / the bridge — no new sleep math),
    Start/Stop. Unarmed it previews the **Day** if anything is armable today, else
    the active Plan ("Start my day" / "Start countdown for …").
  - **Web gained Day arming** (iOS had it): `dayArmable()` ports
    `DayPlanner.armable`; the snapshot carries `kind: "day"`. Countdown wording
    moved into a shared `armCountdown()` with iOS's gap words (Next up in / Free).
  - **Done and Running late edit the frozen snapshot, never the plan** — it's the
    thing the user is relying on. Optional `adj {origEnd, slipMin, bankedMin}`;
    old snapshots decode as "no adjustments", and the stale check still compares
    against the plan/day, so adjusting never raises "Plan changed".
  - **The run model** (decided after a first cut gave wrong answers — Done mid-plan
    read "on time", Done then +10 read "10 behind" beside an unused 20-min gap):
    a *run* is a back-to-back stretch of segments (a Plan is one run; a Day has
    one per stretch between gaps). **Done** ends the running step now and pulls
    the rest of its run earlier — the next step can start immediately. **Late +N**
    pushes the rest of the run later (or the whole next run when nothing's
    running). Neither ever moves the target or another run: an overlap *is* what
    "behind" means. **Slack** = next fixed start (or the target) − end of the
    current run, rounded to the nearest minute: "N min to spare before X" /
    "On time" / "N min behind for X"; a Day's own end reads "the end of your day".
  - **Whole-minute Done.** Done credits `ceil` minutes so the chain stays on the
    minute grid; crediting the exact 9m20s left "+10" a 40s sliver of "1 min behind".
  - iOS: `NotificationService` rescheduling now awaits removal before re-adding —
    ids are positional, so a fire-and-forget cancel could delete the new alerts.
  - Open: the overlap case (a late block running into a pinned one) keeps counting
    to the late block's end; live alert delivery and Live Activity updates after an
    adjustment are untested headlessly; re-arming clears adjustments.
- [x] **Morning fixes — "Tomorrow" is a date now** (branch `morning-fixes`, from
  the Oct 2026 four-agent design review). Web + iOS.
  - **The bug.** `day: 'tomorrow'` was resolved against *now* on every read, so a
    9 PM plan for "8:05 tomorrow" meant the day after once midnight passed: hero,
    countdown and armed snapshot disagreed, "Plan changed" fired falsely, and
    Re-arm armed a day late — no alerts on the actual school morning.
  - **Model.** Plans (single, evening, morning) and the Day carry `baseDate`
    (local `YYYY-MM-DD`); real date = baseDate + (tomorrow ? 1 : 0). Templates stay
    relative. `normalizeDates` (web: load, tab focus, 1s tick; iOS: launch,
    foreground, day-change, 1-min) re-says the same moment from today, or rolls a
    days-stale plan to the next occurrence of its clock time. Rolls are **held**
    while that plan is armed, and a linked evening is held until this morning's
    target has passed (else 6:55 AM would roll last night to tonight and push
    school to tomorrow). Stale checks compare absolute times/dates.
  - **Pair.** Linked morning = first morning target *after* lights-out (fixed "23 hr
    of sleep"); >16 hr lights-out→wake reads "Check times" (a PM-typed morning).
  - **Past target** offers one-tap "Plan for tomorrow" instead of a dead end.
  - Smaller: Send to Day lands on the plan's real date (asks before switching the
    Day); a linked block's pin follows the plan's target (only if still on the old
    one); sleep fields hidden with the chain off (CSS specificity); Track to sleep
    says "11 hr 34 min ago"; Now list in time order with an "Up next" divider.
  - **iOS only:** foreground notification delegate (alerts were silent while the
    app was open); Stop's teardown is one task every arm awaits (Stop→Start race);
    Live Activity progress span rides the content state so Done/Late move it;
    clock times follow the locale (24-hour). DEBUG `-BPSelfCheck` runs 39 date
    checks.
  - Open: foreground alerts, the Stop→Start ordering and the Live Activity bar
    after Done/Late are code-verified only (sim can't tap or lock).
- [x] **Sleep Left widget (iOS, `sleep-widget` branch)** — Home Screen (small,
  medium), Lock Screen (circular gauge, rectangular, inline) and StandBy: hours of
  sleep left before tomorrow's wake *if the wind-down starts now*. It is the
  track-to-sleep figure with the wall clock as its near end — wake (next morning
  target not yet passed − morning routine) − (now + evening plan + ride home in
  track mode), floored. Green/gold/coral at the tracker's own 15-min band; footer
  says when to start ("Start by 8:15 PM") or how short ("1 hr 15 min short").
  - **No app process needed.** The figure falls one minute per minute, so the app
    publishes plan-level *inputs* (not a solved wake, which goes stale at wake) to
    App Group `group.website.fairpoint.backplan` on every save, and the provider
    lays out one entry per minute for 3 h (`.atEnd`, ~8 reloads/day). The app
    reloads the timeline only when the inputs actually change.
  - `ios/Shared/SleepLeft.swift` mirrors `NightSolve`/`SleepTrack`; `-BPSelfCheck`
    asserts widget == tracker card (evening, past midnight, a second before wake,
    after wake) and that the store's published inputs reproduce the card. DEBUG
    `-BPWidgetGallery` renders every family for screenshots.
  - Needs the night pair ("Chain tomorrow morning") on; otherwise it says so.
  - iOS only — the web has no widget surface. Open: verified in-app (gallery,
    self-check, App Group write), not yet placed on a real Home/Lock Screen.
- [x] **Widget push (iOS, Nov 2026)** — roadmap item 0 #4 and #5, built by four
  parallel branches merged into `sleep-widget`. Everything reads App Group
  snapshots the app writes on save; nothing needs a server.
  - **Wake-up sheet** (`SleepSheet.swift`, moon button in both skins, and
    `backplan://sleep` from any sleep widget): Wake at, or "Be at <morning> by"
    when the morning has steps (wake derived, same rule as the tracker); sleep
    need; who. Writes the existing fields and turns the night link on without
    seeding a morning routine. Empty widgets now say "Tap to set a wake-up".
  - **Deep links** (`DeepLink.swift`, scheme `backplan`): sleep, now, day, kid.
  - **Tonight widget** — "Lights out by 7:55 PM, or tomorrow starts short", live
    start-by, verdict on the bedtime you set. `Tonight.swift` mirrors
    `NightBridge` word for word (42 self-checks, cold and warm launches).
  - **StandBy** faces for Sleep Left and Tonight (huge figure, system night tint).
  - **Countdown widget** — the armed chain flattened to the App Group
    (`ArmedChain.swift`); an entry at every boundary, so the step *name*
    advances with the app closed (the Live Activity's stale-name problem).
    Falls back to the **morning countdown** (wake−1h … bell) from the morning
    plan, else an idle "Tomorrow: School 8:05" face.
  - **Done / +5 / Start morning** as `LiveActivityIntent`s (run in the app
    process) on the countdown widget and the Live Activity; Start morning also
    as an iOS 18 Control Center control and Siri phrases.
  - **Day widget** — next pinned block + leave-by, free / over time, mini
    timeline on medium.
  - **Kid view** (`KidView.swift`, `backplan://kid`, Kid view buttons on Now and
    the arm bar): Time-Timer wedge, step icon, giant Done, next + dots, All done,
    long-press-to-exit for grown-ups.
  - **Smart Stack relevance** on every widget (evening for sleep/tonight, armed
    and morning window for countdown, lead-in for Day).
  - Verified: 126 `-BPSelfCheck` checks pass on the merged tree; every face
    screenshot in `-BPWidgetGallery`. Open: real taps on widget/Live Activity
    buttons and the control, Siri, StandBy/Lock Screen placement and kid-view
    landscape/long-press are unverified (simulator can't tap, lock or rotate).
  - Product calls left open: Tonight ignores the armed-plan date hold; "Start
    school morning" arms whatever the morning plan is.
- [x] **ADHD tools: Checklists + To-do (`adhd-tools` branch, Dec 2026)** — first
  step from "backwards planner" toward an ADHD app. Two new top-level tabs in
  every skin: Simple is now Plan · Checklists · To-do; Classic adds them after
  Day; Now has five tabs. Web + iOS. Hand-mirrored (web `todoScore` ↔
  `TodoRanker.swift`, starters, 3h rule) — keep in sync.
  - **Checklists** — reusable routines cleared each time (starters: Leaving the
    house, Gym, Before bed, Overnight trip). Ticked items sink with the time
    ticked, so what's left is on top; "All clear ✓ · Cleared at 8:42 AM" is the
    answer to "did I lock the door?". A run older than 3h starts fresh. Counted
    once per run (`run.clearedAt`). Edit: rename, emoji, add/remove/reorder.
    `backplan:checklists` / UserDefaults `backplan.checklists`.
  - **To-do** — one list, the top item shown as **Do this next** (Done ✓ / Not
    today). Score = importance (0/20/50) + due (overdue 60+5/day cap 80, today
    50, tomorrow 30, ≤3d 20, ≤7d 10) + waiting (2/day cap 20, so nothing rots)
    + quick win 5; the reason chip is the biggest part. Snoozed and Done
    collapse below; done items older than 60 days are dropped.
    `backplan:todos` / `backplan.todos`.
  - Verified: web flows driven headless (tick/clear/re-tick/stale, edit, rank,
    done/snooze, editor), web and Swift rankers give identical scores on the
    same cases; iOS builds; iOS tabs screenshotted. Open: on-device taps of the
    iOS run screen / editor (simulator can't tap), emoji showed as "?" in the
    newest simulator runtime.
  - Next ideas: link a Plan step to a checklist ("Out the door" opens Leaving
    the house); a to-do can become a Day block; checklist reminders/widget;
    "Do this next" widget; body-doubling focus timer on the hero to-do.

## Backlog

### 0. Design review roadmap (Oct 2026) — "close to great → amazing"
Four parallel reviews (visual, flow, iOS, product) converged on:
1. **Now is the app, not a skin.** Three tabs: Now (home) · Day (real-date strip;
   bedtime = the sleep block before tomorrow's first pin, replacing Track-to-sleep
   and the Chain checkbox) · Routines (step lists with no time). Classic behind a
   hidden flag for one release. *Paul's call.*
2. **School mornings arm themselves** — weekday → routine map, countdown already
   running at wake. Ship a local Done-tap log alongside (learned durations need
   ~2 weeks of history).
3. **Polish:** dark mode (none on either platform, in a bedtime app); Now clock
   ~30vw with status colour, Done the primary and Stop a text link; Dynamic Type
   (AX sizes push Done off-screen on iOS); haptics (none); tokenise ~30 stray hex
   colours; fix the khaki elapsed fill; first run starts with a question
   ("School 8:05") not a demo already in progress.
4. **iOS surfaces:** Done/+5 on the Live Activity and notification actions (each tap
   refreshes the card, no server) → Home/Lock/StandBy widgets (timeline can change
   the step name while suspended) → App Intents ("When do I leave?", "I'm running
   late") → AlarmKit "leave now", MapKit ETA for traffic (free, no key).
5. **Later bets:** behind → offer cuts (skip buffer, quick breakfast); kid view (big
   wedge, giant Done); partner share link; calendar pins. Edge vs. Rutin (closest
   competitor): tomorrow's bell → tonight's bedtime, key-free bike/walk legs, free.

### 1. Timer integration — what's still missing
The core shipped (see Done). Still open:
- **Surviving a closed tab (web).** v1 is explicitly tab-open-only: the countdown
  and its alerts run on the page's own 1s interval, so closing the tab stops
  both. Fixing it means a Service Worker plus scheduled notifications
  (`showTrigger`), which only Chromium ships — Safari and Firefox have neither,
  and Safari is where a phone-shaped user actually is. A Service Worker that only
  helps one browser is worth doing once there is a second reason to add one.
- **Pushing the Live Activity from outside the app (iOS).** Same shape of
  problem: local updates only land while the app is running, so a card the user
  never opens the app for goes stale at the first boundary. Real fix is
  ActivityKit push tokens and a server to send them, which Backplan does not have
  and which would break the no-backend constraint.
- **Sound / vibration on step transitions.** Notifications carry the default
  sound today. A distinct per-step tone, or a haptic on iOS, is unclaimed.
- **Snooze / "I'm running late".** The countdown reports overrun but offers
  nothing to do about it. Shifting the whole remaining chain by N minutes is the
  obvious move and it interacts with the night bridge (#5), which already knows
  what a slip costs tomorrow.

### 2. Travel steps — what's still missing
The core is shipped (see Done). Still open:
- **Transit.** No key-free service provides it. Would mean TriMet/OpenTripPlanner,
  which is its own project.
- **Traffic-aware driving times.** BRouter is free-flow only. Real traffic means a
  keyed provider (Google/Mapbox) plus a proxy to hide the key.
- **Route maps.** Duration + distance only today; no map library is loaded.
- **Departure-time awareness.** Backplan knows each step's clock time, so it could
  in principle ask for a time-of-day-specific estimate — but only against a
  provider that models traffic, so this is gated on the item above.

### 3. Sharing
Share a plan with someone else.
- Encode full plan state (event, target, day, steps) into the URL hash / query so
  it's shareable with **no backend** — recipient opens the link and sees the plan.
- "Copy link" button; optionally a "Save as my template" on the receiving end.
- Watch URL length for big plans; compress (e.g. base64 of compact JSON) if needed.

### 4. Saving (cross-device)
Today saving is localStorage only — per-device, no sync.
- Cloud-backed save so templates follow the user across devices.
- Implies accounts/auth and a backend, which is a bigger step than the others —
  scope carefully. A lightweight option: export/import plans as a file or via the
  share-link mechanism (#3) before committing to full accounts.

### 5. Next-day impact (day-pair planning)
**Shipped** — see the pair and **Track to sleep** in Done. Track mode is a third
lens on this same one edge, anchored at *now* instead of at a bedtime you typed;
it promoted this item's "if the evening started right now" line from a footnote
to the headline and gave it the ride home the pair had nowhere to put. The
original write-up is kept below because the model reasoning is still the model.

Today a plan is an island. But the question that actually matters at 8pm isn't
"when do I start bath" — it's *"if lights-out slips to 9:15, what does tomorrow
morning cost?"* Backwards planning hides that by construction: the target is the
end of the story.
- **Model: two plans, one elastic edge.** The evening plan ends at lights-out;
  the morning plan starts at wake; between them sits a **sleep need** (a minimum,
  not a duration). The morning target is usually fixed and non-negotiable (school
  bell, first meeting), which makes the system solvable in one direction:
  fixed morning target → required wake → minus sleep need → **the real bedtime
  deadline** — which is routinely earlier than the one you set.
- **The headline output** is a second time on the hero card: "lights out by 8:40,
  or tomorrow starts short." And while the evening plan runs late, live: "20 min
  over → wake moves to 6:25 → 15 min short."
- **One sleeper first.** Sleep need is per-person (a 3-year-old's 11h vs an
  adult's 7.5h), and the binding constraint is whichever chain is tightest.
  Ship the kid's chain alone; a second sleeper is a second lane and drags in the
  "who is even in this plan" question that #6 owns.
- **Already seeded.** `overflowsPrevDay` + the "← previous day" tag are the
  degenerate case — a plan whose start lands yesterday. Generalize from "does
  this cross midnight" to "what does this cost the adjacent day."
- Client-only: two plan objects in one localStorage record plus a link field.
- **Guard the scope.** The wedge is *the pair* (tonight → tomorrow morning), one
  edge. A general chain of linked days is a calendar app, and that isn't this.
- Deferred: week-over-week sleep-debt tracking. It needs actual-vs-planned
  logging every night, which is a habit app. The value here is the single
  decision at 8pm, not the trend.

### 6. Two-person plans (assignment + agreement)
The 5pm failure mode isn't arithmetic — it's that both parents assumed the other
one had pickup. Two cheap pieces of this belong in Backplan. The full
coordination product does not.

**In scope, client-only:**
- **Assignee per step.** A step carries an owner. The timeline then draws one
  lane per person, which is the entire point: two steps stacked in one lane at
  the same clock time is a conflict you can *see*, and "every step is in one
  lane" is the argument you were actually having. Unassigned stays a valid,
  visible default — never auto-assign.
- **Share-link round trip** (builds on #3). Send the encoded plan, they edit,
  they send it back. Asynchronous agreement with no backend and no accounts —
  the same shape as texting about it, except the thing being sent has times in
  it. Frame the copy as a *proposal*, not a decision.

**Out of scope — this is the separate app.** Shared live state, two accounts,
push when the other person moves something, recurring weekly patterns ("Tue/Thu
are mine"), multiple kids with per-kid assignment. That's the market gap already
written up in `../family_scheduling/family_scheduling_apps_research.md` — no
existing app combines drag-and-drop + carpool + per-kid parent assignment. It
needs a backend and auth, which breaks the no-signup identity that makes
Backplan free and frictionless.

**The split:** Backplan is the single-plan engine; the coordination app is the
multi-person layer that *consumes* plans. If both get built, the coordination
app imports and exports Backplan share-links instead of reimplementing the math.

**Design note for whichever app ships it:** the hard problem here is social, not
technical. Make disagreement cheap — propose/counter rather than assign; show
slack (whose chain is loosest) rather than a fairness score; and never notify in
a way that reads as nagging.

### 7. Where the Now skin goes next
The unifying idea: **a Day is blocks between anchors**. A Plan is a Day with one
anchor; the night pair is the Day's tail (a sleep block with an elastic minimum,
anchored by tomorrow's first pin); track-to-sleep is that tail with *now* as the
near anchor; the timer is running the Day. Next, roughly by value per effort:
- **Learned durations (local).** Done taps already timestamp the real end of each
  step; after a few runs: "Get dressed usually takes 14, not 10 — update?"
- **Calendar pins.** iOS EventKit read (web: paste .ics) → fixed blocks, then drag
  flex blocks from the tray. A 30-second morning setup.
- **Sleep block in the Day.** Lights-out as a computed pin at the end of the Day;
  retires track-to-sleep as a separate mode and its open seams.
- **Free-time finder.** In a gap, sort the tray by what fits.
- **Flex absorption.** Late +N could shrink flex blocks before reporting "behind".
- Decide Classic vs Now after living with both; promote what wins.
