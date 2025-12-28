import AppKit
import AeroSpaceTabCore
import AeroSpaceTabFeatures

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
    private var appSwitcherController: AppSwitcherController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusBar()
        setupAppSwitcher()
        restoreEnabledState()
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

    private func setupAppSwitcher() {
        appSwitcherController = AppSwitcherController()
    }

    /// Restores the enabled state from persisted settings
    private func restoreEnabledState() {
        if Settings.shared.isEnabled {
            startInterceptor()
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
            try hotkeyInterceptor?.start { [weak self] event in
                self?.handleHotkeyEvent(event)
            }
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

    private func handleHotkeyEvent(_ event: HotkeyEvent) {
        guard let controller = appSwitcherController else { return }

        Task { @MainActor in
            switch event {
            case .tabPressed:
                await controller.activate()

            case .shiftTabPressed:
                if controller.currentState == .active {
                    controller.selectPrevious()
                } else {
                    await controller.activate()
                    controller.selectPrevious()
                    controller.selectPrevious() // Go to last item
                }

            case .commandReleased:
                await controller.commit()

            case .escapePressed:
                controller.cancel()
            }
        }
    }
}
