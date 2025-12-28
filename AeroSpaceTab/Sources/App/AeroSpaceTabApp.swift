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
    private var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusBar()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyInterceptor?.stop()
        statusBarController?.teardown()
    }

    private func setupStatusBar() {
        statusBarController = StatusBarController()
        statusBarController?.setup { [weak self] enabled in
            self?.handleEnableToggle(enabled)
        }
    }

    private func handleEnableToggle(_ enabled: Bool) {
        if enabled {
            startInterceptor()
        } else {
            stopInterceptor()
        }
    }

    private func startInterceptor() {
        if hotkeyInterceptor == nil {
            hotkeyInterceptor = HotkeyInterceptor()
        }

        do {
            try hotkeyInterceptor?.start()
            statusBarController?.setEnabled(true)
        } catch {
            print("Failed to start hotkey interceptor: \(error)")
            statusBarController?.setEnabled(false)
        }
    }

    private func stopInterceptor() {
        hotkeyInterceptor?.stop()
        statusBarController?.setEnabled(false)
    }
}
