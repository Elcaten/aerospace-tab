import AppKit
import AeroSpaceTabCore

@main
struct AeroSpaceTabApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var hotkeyInterceptor: HotkeyInterceptor?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupHotkeyInterceptor()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyInterceptor?.stop()
    }

    private func setupHotkeyInterceptor() {
        hotkeyInterceptor = HotkeyInterceptor()

        do {
            try hotkeyInterceptor?.start()
        } catch {
            print("Failed to start hotkey interceptor: \(error)")
            NSApplication.shared.terminate(nil)
        }
    }
}
