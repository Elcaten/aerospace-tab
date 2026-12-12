import AppKit
import AeroSpaceTabCore
import AeroSpaceTabFeatures

// MARK: - Application Entry Point

@main
struct AeroSpaceTabApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate

        // Set activation policy to accessory (menu bar app without dock icon)
        app.setActivationPolicy(.accessory)

        app.run()
    }
}

// MARK: - App Delegate

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    // MARK: - Properties

    private var hotkeyInterceptor: HotkeyInterceptor?
    private var hotkeyEventTask: Task<Void, Never>?
    private var statusBarController: StatusBarController?
    private var appSwitcherController: AppSwitcherController?

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        Logger.info("AeroSpace Tab launching", category: .general)

        setupStatusBar()
        setupAppSwitcher()
        restoreEnabledState()

        Logger.info("AeroSpace Tab launched successfully", category: .general)
    }

    func applicationWillTerminate(_ notification: Notification) {
        Logger.info("AeroSpace Tab terminating", category: .general)

        stopHandlingHotkeys()
        statusBarController?.teardown()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        return true
    }

    // MARK: - Setup

    private func setupStatusBar() {
        statusBarController = StatusBarController()
        statusBarController?.setup { [weak self] enabled in
            self?.handleEnableToggle(enabled)
        }
        Logger.debug("Status bar controller initialized", category: .general)
    }

    private func setupAppSwitcher() {
        appSwitcherController = AppSwitcherController()
        Logger.debug("App switcher controller initialized", category: .switcher)
    }

    /// Restores the enabled state from persisted settings
    private func restoreEnabledState() {
        if Settings.shared.isEnabled {
            Logger.info("Restoring enabled state from settings", category: .settings)
            startInterceptor()
        }
    }

    // MARK: - Enable/Disable Handling

    private func handleEnableToggle(_ enabled: Bool) {
        Logger.info("Enable toggled: \(enabled)", category: .settings)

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

        let input = AppSwitcherController.HotkeyInput()
        do {
            try hotkeyInterceptor?.start { event in
                // The event tap delivers events on the main run loop.
                MainActor.assumeIsolated {
                    input.yield(event)
                }
            }
            hotkeyEventTask = Task { @MainActor [weak controller = appSwitcherController] in
                await controller?.handleHotkeyEvents(input)
            }
            statusBarController?.setEnabled(true)
            Logger.info("Hotkey interceptor started successfully", category: .hotkey)
        } catch HotkeyInterceptorError.accessibilityPermissionDenied {
            stopHandlingHotkeys()
            Logger.error("Accessibility permission denied - cannot intercept hotkeys", category: .hotkey)
            statusBarController?.setEnabled(false)
            showAccessibilityPermissionAlert()
        } catch {
            stopHandlingHotkeys()
            Logger.error("Failed to start hotkey interceptor", error: error, category: .hotkey)
            statusBarController?.setEnabled(false)
        }
    }

    private func stopInterceptor() {
        stopHandlingHotkeys()
        statusBarController?.setEnabled(false)
        Logger.info("Hotkey interceptor stopped", category: .hotkey)
    }

    private func stopHandlingHotkeys() {
        hotkeyInterceptor?.stop()
        hotkeyEventTask?.cancel()
        hotkeyEventTask = nil
        appSwitcherController?.cancel()
    }

    // MARK: - User Alerts

    private func showAccessibilityPermissionAlert() {
        let alert = NSAlert()
        alert.messageText = "Accessibility Permission Required"
        alert.informativeText = """
            AeroSpace Tab needs Accessibility permission to use the window switching shortcuts.

            Please grant permission in:
            System Settings → Privacy & Security → Accessibility

            Then toggle the Enable switch again.
            """
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")

        let response = alert.runModal()

        if response == .alertFirstButtonReturn {
            openAccessibilitySettings()
        }
    }

    private func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
        Logger.info("Opened Accessibility settings", category: .general)
    }
}
