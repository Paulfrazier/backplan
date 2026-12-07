import SwiftUI

/// The three skins over the same data, engine and armed snapshot — flipping
/// mid-countdown loses nothing.
///  - Simple (the default): one plan on one screen. Time, steps, answer,
///    Start countdown. Everything else is behind "More options".
///  - Classic: the full app, Plan | Day.
///  - Now: the countdown is the home screen, Plan / Day are setup tabs.
enum Skin {
    static let storageKey = "backplan.skin"
    static let simple = "simple"
    static let classic = "classic"
    static let now = "now"
    /// Set once Simple has been made the default on this device, so someone who
    /// later picks Classic or Now stays there.
    static let simpleIntroKey = "backplan.simpleIntro"

    /// The first launch after Simple shipped moves everyone onto it, once.
    /// Runs before any view reads the skin (and before the debug seed, so
    /// `-BPSkin` still wins).
    static func migrateToSimpleOnce(_ defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: simpleIntroKey) else { return }
        defaults.set(simple, forKey: storageKey)
        defaults.set(true, forKey: simpleIntroKey)
    }
}

private struct NowSkinKey: EnvironmentKey {
    static let defaultValue = false
}

private struct SimpleSkinKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True inside the Now skin. The reused Plan / Day screens read it to drop
    /// their arm bar — starting and stopping lives on the Now screen there.
    var nowSkin: Bool {
        get { self[NowSkinKey.self] }
        set { self[NowSkinKey.self] = newValue }
    }
    /// True inside the Simple skin. Reused rows read it to drop the controls
    /// Simple leaves out (the travel lookup).
    var simpleSkin: Bool {
        get { self[SimpleSkinKey.self] }
        set { self[SimpleSkinKey.self] = newValue }
    }
}

/// Classic / Now's way between layouts, Simple included. Simple has its own
/// single "More options" button instead.
struct SkinSwitchButton: View {
    @AppStorage(Skin.storageKey) private var skin = Skin.simple

    var body: some View {
        Menu {
            Button("Simple") { skin = Skin.simple }
            Button { skin = Skin.classic } label: {
                if skin == Skin.classic { Label("Classic", systemImage: "checkmark") } else { Text("Classic") }
            }
            Button { skin = Skin.now } label: {
                if skin == Skin.now { Label("Now", systemImage: "checkmark") } else { Text("Now") }
            }
        } label: {
            Text("Layout")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.bpPurpleElectric)
        }
        .accessibilityLabel("Change layout")
    }
}
