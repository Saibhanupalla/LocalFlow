import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var statusLineItem: NSMenuItem!
    private var enableItem: NSMenuItem!

    private let hud = HUDController()
    private let transcriber = Transcriber()
    private let hotkey = HotkeyMonitor()
    private var controller: DictationController!

    private var settingsWindow: NSWindow?
    private var modelStatus = "loading…"

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller = DictationController(transcriber: transcriber, hud: hud)
        controller.onStateChange = { [weak self] in self?.refreshStatusItem() }

        setupStatusItem()
        requestPermissions()
        startHotkey()
        loadWhisperModel(AppSettings.whisperModel)

        Task {
            if await !OllamaClient.isRunning() {
                OllamaClient.tryAutoLaunch()
            }
        }
    }

    // MARK: Status item / menu

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        refreshStatusItem()

        let menu = NSMenu()

        statusLineItem = NSMenuItem(title: "Model: loading…", action: nil, keyEquivalent: "")
        statusLineItem.isEnabled = false
        menu.addItem(statusLineItem)

        let howTo = NSMenuItem(title: "Hold fn to dictate, release to insert", action: nil, keyEquivalent: "")
        howTo.isEnabled = false
        menu.addItem(howTo)

        menu.addItem(.separator())

        enableItem = NSMenuItem(title: "Enable Dictation", action: #selector(toggleEnabled), keyEquivalent: "")
        enableItem.target = self
        enableItem.state = .on
        menu.addItem(enableItem)

        menu.addItem(.separator())

        let permissionsMenu = NSMenu()
        for (title, selector) in [
            ("Microphone", #selector(openMicrophonePane)),
            ("Accessibility", #selector(openAccessibilityPane)),
            ("Input Monitoring", #selector(openInputMonitoringPane)),
        ] {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
            item.target = self
            permissionsMenu.addItem(item)
        }
        let permissionsItem = NSMenuItem(title: "Permissions", action: nil, keyEquivalent: "")
        permissionsItem.submenu = permissionsMenu
        menu.addItem(permissionsItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit LocalFlow", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        menu.delegate = self
        statusItem.menu = menu
    }

    private func refreshStatusItem() {
        let symbol: String
        if !(controller?.enabled ?? true) {
            symbol = "mic.slash"
        } else {
            switch controller?.state {
            case .recording: symbol = "mic.fill"
            case .processing: symbol = "waveform"
            default: symbol = "mic"
            }
        }
        statusItem.button?.image = NSImage(
            systemSymbolName: symbol,
            accessibilityDescription: "LocalFlow"
        )
    }

    // MARK: Whisper model

    private func loadWhisperModel(_ model: String) {
        controller.modelReady = false
        modelStatus = "loading \(model)…"
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.transcriber.ensureLoaded(model: model)
                self.controller.modelReady = true
                self.modelStatus = "\(model) ready"
            } catch {
                self.modelStatus = "failed: \(error.localizedDescription)"
                self.hud.showMessage("Model load failed", success: false, duration: 3)
            }
        }
    }

    // MARK: Hotkey

    private func startHotkey() {
        hotkey.onFnDown = { [weak self] in self?.controller.fnDown() }
        hotkey.onFnUp = { [weak self] in self?.controller.fnUp() }
        hotkey.onEscape = { [weak self] in self?.controller.escapePressed() }

        guard !hotkey.start() else { return }

        // Missing Input Monitoring grant: retry until the user grants it.
        Permissions.requestInputMonitoring()
        Task { @MainActor [weak self] in
            while true {
                guard let self else { return }
                if self.hotkey.start() { return }
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    // MARK: Permissions

    private func requestPermissions() {
        if !Permissions.microphoneGranted {
            Permissions.requestMicrophone { _ in }
        }
        if !Permissions.accessibilityGranted {
            Permissions.promptAccessibility()
        }
        if !Permissions.inputMonitoringGranted {
            Permissions.requestInputMonitoring()
        }
    }

    // MARK: Actions

    @objc private func toggleEnabled() {
        controller.enabled.toggle()
        enableItem.state = controller.enabled ? .on : .off
        refreshStatusItem()
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView { [weak self] model in
                self?.loadWhisperModel(model)
            }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "LocalFlow Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func openMicrophonePane() { Permissions.openSystemSettings(.microphone) }
    @objc private func openAccessibilityPane() { Permissions.openSystemSettings(.accessibility) }
    @objc private func openInputMonitoringPane() { Permissions.openSystemSettings(.inputMonitoring) }
}

// MARK: - NSMenuDelegate

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        statusLineItem.title = "Model: \(modelStatus)"

        let mic = Permissions.microphoneGranted ? "✓" : "✗"
        let ax = Permissions.accessibilityGranted ? "✓" : "✗"
        let im = Permissions.inputMonitoringGranted ? "✓" : "✗"
        if let permissionsItem = menu.items.first(where: { $0.title == "Permissions" }),
           let submenu = permissionsItem.submenu, submenu.items.count == 3 {
            submenu.items[0].title = "\(mic) Microphone"
            submenu.items[1].title = "\(ax) Accessibility"
            submenu.items[2].title = "\(im) Input Monitoring"
        }
    }
}
