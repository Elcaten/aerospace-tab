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

        hotkeyInterceptor?.stop()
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

        do {
            try hotkeyInterceptor?.start { [weak self] event in
                self?.handleHotkeyEvent(event)
            }
            statusBarController?.setEnabled(true)
            Logger.info("Hotkey interceptor started successfully", category: .hotkey)
        } catch HotkeyInterceptorError.accessibilityPermissionDenied {
            Logger.error("Accessibility permission denied - cannot intercept hotkeys", category: .hotkey)
            statusBarController?.setEnabled(false)
            showAccessibilityPermissionAlert()
        } catch {
            Logger.error("Failed to start hotkey interceptor", error: error, category: .hotkey)
            statusBarController?.setEnabled(false)
        }
    }

    private func stopInterceptor() {
        hotkeyInterceptor?.stop()
        statusBarController?.setEnabled(false)
        Logger.info("Hotkey interceptor stopped", category: .hotkey)
    }

    // MARK: - Hotkey Event Handling

    private func handleHotkeyEvent(_ event: HotkeyEvent) {
        guard let controller = appSwitcherController else {
            Logger.warning("App switcher controller not available", category: .switcher)
            return
        }

        Logger.debug("Hotkey event received: \(event)", category: .hotkey)

        Task { @MainActor in
            switch event {
            case .tabPressed:
                await controller.activate()
                hotkeyInterceptor?.isSwitcherActive = true

            case .shiftTabPressed:
                if controller.currentState == .active {
                    controller.selectPrevious()
                } else {
                    await controller.activate()
                    hotkeyInterceptor?.isSwitcherActive = true
                    controller.selectPrevious()
                    controller.selectPrevious() // Go to last item
                }

            case .commandReleased:
                await controller.commit()
                hotkeyInterceptor?.isSwitcherActive = false

            case .escapePressed:
                controller.cancel()
                hotkeyInterceptor?.isSwitcherActive = false

            // Type-to-search
            case .characterTyped(let character):
                controller.handleCharacterInput(character)

            case .backspacePressed:
                controller.handleBackspace()

            // Number shortcuts (1-9)
            case .numberPressed(let number):
                await controller.selectAndCommit(index: number - 1)
                hotkeyInterceptor?.isSwitcherActive = false

            // Quick actions
            case .closeWindow:
                await controller.closeSelectedWindow()

            case .hideWindow:
                await controller.hideSelectedWindow()

            case .quitApp:
                await controller.quitSelectedApp()
            }
        }
    }

    // MARK: - User Alerts

    private func showAccessibilityPermissionAlert() {
        let alert = NSAlert()
        alert.messageText = "Accessibility Permission Required"
        alert.informativeText = """
            AeroSpace Tab needs Accessibility permission to intercept Cmd+Tab.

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
