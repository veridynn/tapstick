import SwiftUI

// Developer flags: `--render-preview out.png` draws every pointer and tap style, `--render-motion out.png`
// a filmstrip of each motion preset, `--export-sounds dir` writes the tap sounds.
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--render-preview"), i + 1 < args.count {
    exit(PreviewRenderer.render(to: args[i + 1]) ? 0 : 1)
}
if let i = args.firstIndex(of: "--render-motion"), i + 1 < args.count {
    exit(PreviewRenderer.renderMotion(to: args[i + 1]) ? 0 : 1)
}
if let i = args.firstIndex(of: "--export-sounds"), i + 1 < args.count {
    exit(TapSoundPlayer.export(to: args[i + 1]) ? 0 : 1)
}

struct TapstickApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // Otherwise a Settings window left open at quit comes back at the next launch.
        Settings { SettingsView() }.restorationBehavior(.disabled)
    }
}

TapstickApp.main()
