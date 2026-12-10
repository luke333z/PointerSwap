import AppKit
import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers
import Carbon

// Private CoreGraphics call: lets us keep the system cursor hidden while other apps are frontmost.
@_silgen_name("_CGSDefaultConnection") func _CGSDefaultConnection() -> Int32
@_silgen_name("CGSSetConnectionProperty") func CGSSetConnectionProperty(_ cid: Int32, _ target: Int32, _ key: CFString, _ value: CFTypeRef) -> Int32
@_silgen_name("CGCursorIsVisible") func cursorIsVisible() -> Int32 // deprecated, hidden from Swift, still exported

let defaults = UserDefaults.standard

final class App: NSObject, NSApplicationDelegate, ObservableObject {
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 48, height: 48),
                          styleMask: .borderless, backing: .buffered, defer: false)
    let imageView = NSImageView()
    let toggleItem = NSMenuItem(title: "Custom Cursor", action: #selector(App.toggle), keyEquivalent: "")
    var settingsWindow: NSWindow?
    var timer: Timer?
    var hidden = false
    var hotKey: EventHotKeyRef?
    var size: CGFloat = 48
    var centerHotspot = true
    var recording = false { didSet { registerHotKey() } } // free the hotkey while the settings recorder listens
    @Published var active = false { didSet { updateIcon() } }

    func applicationDidFinishLaunching(_ n: Notification) {
        defaults.register(defaults: ["size": 48.0, "opacity": 1.0, "centerHotspot": true, "showIcon": true,
                                     "keyCode": kVK_ANSI_C, "keyMods": cmdKey | optionKey | controlKey, "keyLabel": "⌃⌥⌘C"])
        let menu = NSMenu()
        menu.addItem(toggleItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Choose Image…", action: #selector(choose), keyEquivalent: "o")
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit PointerSwap", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.items.dropLast().forEach { $0.target = self }
        status.menu = menu
        updateIcon()

        // Transparent, click-through window that floats above everything, on every Space.
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.cursorWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        imageView.imageScaling = .scaleProportionallyUpOrDown
        window.contentView = imageView

        // Global hotkey toggles the custom cursor (Carbon hotkeys need no Accessibility permission).
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, ctx in
            Unmanaged<App>.fromOpaque(ctx!).takeUnretainedValue().toggle(); return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)

        let cid = _CGSDefaultConnection()
        _ = CGSSetConnectionProperty(cid, cid, "SetsCursorInBackground" as CFString, kCFBooleanTrue)

        applySettings()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.applySettings()
        }

        if let path = defaults.string(forKey: "image"), let img = NSImage(contentsOfFile: path) { apply(img) }
        // Login-item launches carry this flag in the launch event; stay quiet then, show Settings on manual opens.
        let launchEvent = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = launchEvent?.eventID == kAEOpenApplication &&
            launchEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !atLogin { openSettings() }
    }

    // Opening the app again (Finder, `open`) shows Settings: the way back when the menu bar icon is off.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings(); return false
    }

    var applying = false

    func applySettings() {
        guard !applying else { return } // isVisible posts a defaults change before it updates, which re-enters here
        applying = true; defer { applying = false }
        size = CGFloat(defaults.double(forKey: "size"))
        centerHotspot = defaults.bool(forKey: "centerHotspot")
        imageView.imageAlignment = centerHotspot ? .alignCenter : .alignTopLeft
        window.setContentSize(NSSize(width: size, height: size))
        window.alphaValue = CGFloat(defaults.double(forKey: "opacity"))
        let show = defaults.bool(forKey: "showIcon")
        if status.isVisible != show { status.isVisible = show }
        registerHotKey()
        follow()
    }

    func registerHotKey() {
        if let hotKey { UnregisterEventHotKey(hotKey); self.hotKey = nil }
        guard !recording else { return }
        RegisterEventHotKey(UInt32(defaults.integer(forKey: "keyCode")), UInt32(defaults.integer(forKey: "keyMods")),
                            EventHotKeyID(signature: 0x43535750, id: 1), GetApplicationEventTarget(), 0, &hotKey)
    }

    func updateIcon() {
        status.button?.image = NSImage(systemSymbolName: active ? "cursorarrow.rays" : "cursorarrow",
                                       accessibilityDescription: "PointerSwap")
        toggleItem.state = active ? .on : .off
    }

    @objc func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(app: self)))
            w.title = "PointerSwap Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url) else { return }
        defaults.set(url.path, forKey: "image")
        apply(img)
    }

    func apply(_ img: NSImage) {
        imageView.image = img
        if !window.isVisible { // fade in to match the system's fade-out on orderOut
            window.alphaValue = 0
            window.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.2; window.animator().alphaValue = CGFloat(defaults.double(forKey: "opacity")) }
        }
        if !hidden { CGDisplayHideCursor(CGMainDisplayID()); hidden = true }
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in self?.follow() }
        RunLoop.main.add(t, forMode: .common) // .common keeps it ticking while menus are open
        timer = t
        active = true
        follow()
    }

    func follow() {
        let p = NSEvent.mouseLocation // click point = image center, or top-left corner
        window.setFrameOrigin(centerHotspot ? NSPoint(x: p.x - size / 2, y: p.y - size / 2) : NSPoint(x: p.x, y: p.y - size))
        // Other apps (e.g. "hide while typing" in editors) unhide the system cursor; hide it again.
        if hidden && cursorIsVisible() != 0 { CGDisplayHideCursor(CGMainDisplayID()) }
    }

    @objc func toggle() {
        if timer != nil { disable(); return }
        if let path = defaults.string(forKey: "image"), let img = NSImage(contentsOfFile: path) {
            apply(img)
        } else {
            choose()
        }
    }

    func disable() {
        timer?.invalidate(); timer = nil
        window.orderOut(nil)
        if hidden {
            // Re-hides can stack up the hide count; show until it is really visible (bounded so it can't spin).
            for _ in 0..<16 where cursorIsVisible() == 0 { CGDisplayShowCursor(CGMainDisplayID()) }
            hidden = false
        }
        active = false
    }

    func reset() {
        disable()
        defaults.removeObject(forKey: "image")
    }
}

struct SettingsView: View {
    @ObservedObject var app: App
    @AppStorage("image") var image: String?
    @AppStorage("size") var size = 48.0
    @AppStorage("opacity") var opacity = 1.0
    @AppStorage("centerHotspot") var centerHotspot = true
    @AppStorage("showIcon") var showIcon = true
    @AppStorage("keyLabel") var keyLabel = "⌃⌥⌘C"
    @State var recording = false
    @State var monitor: Any?
    @State var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("Cursor") {
                Toggle("Use custom cursor", isOn: Binding(get: { app.active }, set: { _ in app.toggle() }))
                HStack(spacing: 12) {
                    Group {
                        if let image, let img = NSImage(contentsOfFile: image) {
                            Image(nsImage: img).resizable().scaledToFit()
                        } else {
                            Image(systemName: "photo").font(.title2).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 40, height: 40)
                    Text(image.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "No image selected")
                        .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    if image != nil { Button("Remove") { app.reset() } }
                    Button("Choose…") { app.choose() }
                }
            }
            Section("Appearance") {
                LabeledContent("Size") {
                    Slider(value: $size, in: 16...256, step: 4)
                    Text("\(Int(size)) pt").monospacedDigit().frame(width: 52, alignment: .trailing)
                }
                LabeledContent("Opacity") {
                    Slider(value: $opacity, in: 0.2...1)
                    Text("\(Int(opacity * 100))%").monospacedDigit().frame(width: 52, alignment: .trailing)
                }
                Picker("Click point", selection: $centerHotspot) {
                    Text("Center").tag(true)
                    Text("Top-left").tag(false)
                }
                .pickerStyle(.segmented)
            }
            Section {
                LabeledContent("Toggle custom cursor") {
                    Button(recording ? "Type shortcut…" : keyLabel) { recording ? stopRecording() : record() }
                        .monospaced()
                }
            } header: { Text("Keyboard Shortcut") } footer: {
                Text("Include ⌘, ⌥ or ⌃. Press Esc to cancel.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Show in menu bar", isOn: $showIcon)
                Toggle("Open at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
            } header: { Text("General") } footer: {
                Text("With the menu bar icon hidden, open PointerSwap again from Finder to get back here.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Button("Quit PointerSwap") { NSApp.terminate(nil) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onDisappear(perform: stopRecording)
    }

    func record() {
        recording = true; app.recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == UInt16(kVK_Escape) { stopRecording(); return nil }
            let m = e.modifierFlags.intersection([.control, .option, .shift, .command])
            guard !m.subtracting(.shift).isEmpty else { NSSound.beep(); return nil } // bare keys would hijack typing
            var carbon = 0, label = ""
            if m.contains(.control) { carbon |= controlKey; label += "⌃" }
            if m.contains(.option) { carbon |= optionKey; label += "⌥" }
            if m.contains(.shift) { carbon |= shiftKey; label += "⇧" }
            if m.contains(.command) { carbon |= cmdKey; label += "⌘" }
            // shortcut: label uses the typed character, so F-keys/arrows show odd glyphs; add a keyCode→name map if that matters
            label += e.keyCode == UInt16(kVK_Space) ? "Space" : (e.charactersIgnoringModifiers ?? "?").uppercased()
            defaults.set(Int(e.keyCode), forKey: "keyCode")
            defaults.set(carbon, forKey: "keyMods")
            keyLabel = label
            stopRecording()
            return nil
        }
    }

    func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false; app.recording = false // re-registers the hotkey with the saved keys
    }

    func setLaunchAtLogin(_ on: Bool) {
        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch { NSSound.beep() }
        if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
app.run()
