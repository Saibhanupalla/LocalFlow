import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    // app.run() never returns, so `delegate` stays alive for the app's lifetime.
    app.run()
}
