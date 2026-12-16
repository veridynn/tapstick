import Carbon.HIToolbox
import SwiftUI

enum SettingsPane: String, CaseIterable {
    case pointer, sound, tryOut, shortcuts

    var title: String { self == .tryOut ? "Try Out" : rawValue.capitalized }

    var symbol: String {
        switch self {
        case .pointer: "hand.point.up.left"
        case .sound: "speaker.wave.2"
        case .tryOut: "flask"
        case .shortcuts: "command"
        }
    }
}

/// Hosted by the app delegate: `openSettings` is only reachable from inside a SwiftUI view.
struct SettingsOpener: View {
    static let request = Notification.Name("TapstickOpenSettings")
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Color.clear.onReceive(NotificationCenter.default.publisher(for: Self.request)) { _ in openSettings() }
    }
}

/// The content of the `Settings` scene, which draws the pane toolbar and names the window after the pane.
struct SettingsView: View {
    @ObservedObject private var prefs = Prefs.shared
    @Environment(\.colorScheme) private var scheme
    // `@State` needs a macro plugin that ships only with Xcode; this also reopens on the last pane.
    @AppStorage("settingsPane") private var pane = SettingsPane.pointer

    var body: some View {
        TabView(selection: $pane) {
            ForEach(SettingsPane.allCases, id: \.self) { pane in
                Form {
                    switch pane {
                    case .pointer: pointerPage
                    case .sound: soundPage
                    case .tryOut: tryOutPage
                    case .shortcuts: shortcutsPage
                    }
                }
                .formStyle(.grouped)
                .fixedSize(horizontal: false, vertical: true)
                .tabItem { Label(pane.title, systemImage: pane.symbol) }
                .tag(pane)
            }
        }
        .frame(width: 500)
    }

    private func preview() {
        let cursor = CursorController.shared
        guard !cursor.isEnabled else { return }
        cursor.enable()
        cursor.poke()
    }

    // MARK: Pages

    private var color: Binding<Color> {
        Binding(get: { Color(nsColor: prefs.color(for: prefs.pointer)) },
                set: { prefs.colors[prefs.pointer.rawValue] = NSColor($0).usingColorSpace(.sRGB)?.hexString })
    }

    @ViewBuilder private var pointerPage: some View {
        Section {
            PicturePicker(items: PointerKind.allCases, selection: $prefs.pointer, title: \.title) {
                PreviewRenderer.tile($0, dark: scheme == .dark)
            }
        }
        if !prefs.pointer.styles.isEmpty {
            Section {
                PicturePicker(items: prefs.pointer.styles, selection: $prefs.gloveStyle, title: \.title) {
                    PreviewRenderer.tile(prefs.pointer, style: $0, dark: scheme == .dark)
                }
            } header: {
                Text("Tap Style")
            } footer: {
                Text(prefs.gloveStyle.blurb)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        Section {
            LabeledContent("Size") {
                Slider(value: $prefs.size, in: 24...120) {
                    Text("Size")
                } minimumValueLabel: { Text("S") } maximumValueLabel: { Text("XL") }
                    .labelsHidden()
            }
            if prefs.pointer.hasStick {
                LabeledContent("Stick length") {
                    Slider(value: $prefs.stickLength, in: 1...6) {
                        Text("Stick length")
                    } minimumValueLabel: { Text("Short") } maximumValueLabel: { Text("Long") }
                        .labelsHidden()
                }
            }
            LabeledContent("Color") {
                HStack(spacing: 8) {
                    if prefs.colors[prefs.pointer.rawValue] != nil {
                        Button {
                            prefs.colors[prefs.pointer.rawValue] = nil
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                        }
                        .buttonStyle(.borderless)
                        .help("Reset color")
                        .accessibilityLabel("Reset color")
                    }
                    ColorPicker("Color", selection: color, supportsOpacity: false)
                        .labelsHidden()
                }
            }
            if prefs.pointer.hasStick {
                Picker(selection: $prefs.stickColor) {
                    ForEach(StickColor.allCases) { Text($0.title).tag($0) }
                } label: {
                    Text("Stick")
                    Text("Fades out toward the end.")
                }
            }
        }
    }

    /// Temporary: numbered variants to compare live, so feedback can be "motion 2, sound 5".
    @ViewBuilder private var tryOutPage: some View {
        Section {
            Picker("Motion", selection: $prefs.motion) {
                ForEach(MotionPreset.all) { Text("\($0.id) \($0.name)").tag($0.id) }
            }
            Picker("Sound", selection: $prefs.soundOverride) {
                Text("Tap style's own").tag("")
                ForEach(Array(TapSound.allCases.enumerated()), id: \.element) { index, sound in
                    Text("\(index + 1) \(sound.rawValue.capitalized)").tag(sound.rawValue)
                }
            }
            Picker("Gets bigger with", selection: $prefs.escalation) {
                ForEach(Escalation.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            LabeledContent {
                Button("Try a Tap", action: preview)
            } label: {
                Text("Effects")
                Text("Change the tap style on the Pointer pane, then click anywhere.")
            }
        } footer: {
            Text("Temporary, for picking favourites. This pane goes away once you've chosen.")
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var soundPage: some View {
        Section {
            LabeledContent("Mood") {
                Slider(value: $prefs.mood, in: 0...1) {
                    Text("Mood")
                } minimumValueLabel: { Text("Polite") } maximumValueLabel: { Text("Wild") }
                    .labelsHidden()
            }
            Toggle(isOn: $prefs.flashes) {
                Text("Tap effects")
                Text("Click faster for bigger effects.")
            }
        }
        Section {
            Toggle(isOn: $prefs.soundOn) {
                Text("Tap sound")
                Text("To let others hear it, share system audio in Zoom, Meet or Loom.")
            }
            LabeledContent("Volume") {
                Slider(value: $prefs.volume, in: 0...1) { Text("Volume") }
                    .labelsHidden()
            }
            .disabled(!prefs.soundOn)
        }
        Section {
            LabeledContent {
                Button("Try a Tap", action: preview)
            } label: {
                Text("Preview")
                Text("Share your entire screen, not a single window, so others see the pointer.")
            }
        }
    }

    @ViewBuilder private var shortcutsPage: some View {
        Section {
            LabeledContent {
                ShortcutRecorder()
            } label: {
                Text("Show or hide pointer")
                Text("Click the shortcut, then press new keys with ⌃, ⌥ or ⌘. Esc cancels.")
            }
        }
    }
}

// MARK: - Building blocks

/// Thumbnails with a selection ring and a caption below, like the Appearance picker.
private struct PicturePicker<Item: Identifiable & Equatable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: KeyPath<Item, String>
    let image: (Item) -> NSImage

    init(items: [Item], selection: Binding<Item>, title: KeyPath<Item, String>, image: @escaping (Item) -> NSImage) {
        self.items = items
        _selection = selection
        self.title = title
        self.image = image
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ForEach(items) { item in
                let selected = item == selection
                Button {
                    selection = item
                } label: {
                    VStack(spacing: 6) {
                        Image(nsImage: image(item))
                            .frame(width: 88, height: 76)
                            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .padding(3)
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 3))
                        Text(item[keyPath: title])
                            .font(.caption)
                            .fontWeight(selected ? .semibold : .regular)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item[keyPath: title])
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

private struct KeyCap: View {
    let label: String
    init(_ label: String) { self.label = label }

    var body: some View {
        Text(label)
            .font(.system(.body, design: .rounded).weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// Records a new show/hide shortcut. The current one is paused meanwhile, so pressing it records it.
private struct ShortcutRecorder: View {
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var recording = Recording.shared

    var body: some View {
        HStack(spacing: 8) {
            if let problem = recording.problem {
                Text(problem).font(.caption).foregroundStyle(.red)
            }
            if prefs.shortcut != .standard, !recording.isOn {
                Button {
                    if HotKeys.shared.register(.standard) { prefs.shortcut = .standard }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(.borderless)
                .help("Reset shortcut")
                .accessibilityLabel("Reset shortcut")
            }
            Button(recording.isOn ? "Type shortcut…" : prefs.shortcut.label) {
                recording.isOn ? recording.stop() : recording.start()
            }
            .font(.system(.body, design: .rounded).weight(.medium))
            .accessibilityLabel(recording.isOn ? "Recording shortcut" : "Shortcut \(prefs.shortcut.label), change")
        }
    }

    final class Recording: ObservableObject {
        static let shared = Recording()
        @Published private(set) var isOn = false
        @Published private(set) var problem: String?
        private var monitor: Any?

        func start() {
            problem = nil
            isOn = true
            HotKeys.shared.pause()
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.handle(event)
                return nil
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            isOn = false
            HotKeys.shared.resume()
        }

        private func handle(_ event: NSEvent) {
            if Int(event.keyCode) == kVK_Escape { return stop() }
            guard let shortcut = HotKeys.Shortcut(event: event) else {
                problem = "Use ⌃, ⌥ or ⌘ with a key."
                return
            }
            stop()
            if HotKeys.shared.register(shortcut) {
                Prefs.shared.shortcut = shortcut
            } else {
                problem = "\(shortcut.label) is taken by another app."
            }
        }
    }
}
