import AppKit
import Carbon.HIToolbox

// MARK: - Errors

/// Errors that can occur when setting up hotkey interception
public enum HotkeyInterceptorError: Error, Equatable, LocalizedError {
    case accessibilityPermissionDenied
    case eventTapCreationFailed
    case runLoopSourceCreationFailed

    public var errorDescription: String? {
        switch self {
        case .accessibilityPermissionDenied:
            return "Accessibility permission is required to intercept keyboard events"
        case .eventTapCreationFailed:
            return "Failed to create event tap for keyboard monitoring"
        case .runLoopSourceCreationFailed:
            return "Failed to create run loop source for event processing"
        }
    }
}

// MARK: - Hotkey Events

/// Events that can occur during app switching
public enum HotkeyEvent: Equatable, Sendable, CustomStringConvertible {
    case activate(scope: WorkspaceScope, backwards: Bool)
    case cycle(backwards: Bool)
    case modifierReleased
    case escapePressed           // Escape pressed (cancel)

    // Type-to-search events
    case characterTyped(String)  // Alphanumeric character typed for search
    case backspacePressed        // Backspace to delete search character

    // Number shortcuts (1-9)
    case numberPressed(Int)      // Number key 1-9 to jump to window

    // Quick actions
    case closeWindow             // Cmd+W - close selected window
    case hideWindow              // Cmd+H - hide selected window
    case quitApp                 // Q - quit selected app

    public var description: String {
        switch self {
        case .activate(let scope, let backwards):
            return "Activate \(scope.displayName) (backwards: \(backwards))"
        case .cycle(let backwards):
            return backwards ? "Previous Window" : "Next Window"
        case .modifierReleased:
            return "Shortcut Modifier Released"
        case .escapePressed:
            return "Escape"
        case .characterTyped(let char):
            return "Character: \(char)"
        case .backspacePressed:
            return "Backspace"
        case .numberPressed(let num):
            return "Number: \(num)"
        case .closeWindow:
            return "Cmd+W (Close)"
        case .hideWindow:
            return "Cmd+H (Hide)"
        case .quitApp:
            return "Q (Quit)"
        }
    }
}

// MARK: - Hotkey Interceptor

/// Intercepts global window switching shortcuts by installing a CGEvent tap.
/// Requires Accessibility permissions to function.
public final class HotkeyInterceptor {

    // MARK: - Types

    public typealias HotkeyHandler = (HotkeyEvent) -> Void

    // MARK: - Properties

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var hotkeyHandler: HotkeyHandler?
    private let settings: Settings
    private var activeModifier: CGEventFlags?

    // MARK: - Initialization

    public init(settings: Settings = .shared) {
        self.settings = settings
    }

    deinit {
        stop()
    }

    // MARK: - Public API

    /// Starts intercepting window switching shortcuts.
    /// - Parameter handler: Closure called with hotkey events
    /// - Throws: `HotkeyInterceptorError` if setup fails
    public func start(handler: HotkeyHandler? = nil) throws {
        self.hotkeyHandler = handler

        Logger.debug("Checking accessibility permissions", category: .hotkey)

        guard checkAccessibilityPermissions() else {
            Logger.warning("Accessibility permission denied", category: .hotkey)
            throw HotkeyInterceptorError.accessibilityPermissionDenied
        }

        Logger.debug("Installing event tap", category: .hotkey)
        try installEventTap()
        Logger.info("Hotkey interceptor started", category: .hotkey)
    }

    /// Stops intercepting hotkey events and cleans up resources.
    public func stop() {
        if let runLoopSource = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            self.runLoopSource = nil
        }

        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            self.eventTap = nil
        }

        hotkeyHandler = nil
        activeModifier = nil

        Logger.debug("Hotkey interceptor stopped and cleaned up", category: .hotkey)
    }

    /// Checks if the app has accessibility permissions.
    /// - Returns: `true` if permissions are granted
    public func checkAccessibilityPermissions() -> Bool {
        // Using string literal to avoid Swift 6 concurrency issues with kAXTrustedCheckOptionPrompt
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    // MARK: - Private - Event Tap Setup

    private func installEventTap() throws {
        // Listen for key down, key up, and flags changed (modifier keys)
        let eventMask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)

        // Store self in a pointer to pass to the callback
        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: Self.eventTapCallback,
            userInfo: userInfo
        ) else {
            Logger.error("Failed to create CGEvent tap", category: .hotkey)
            throw HotkeyInterceptorError.eventTapCreationFailed
        }

        self.eventTap = tap

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            Logger.error("Failed to create run loop source", category: .hotkey)
            throw HotkeyInterceptorError.runLoopSourceCreationFailed
        }

        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        Logger.debug("Event tap installed and enabled", category: .hotkey)
    }

    // MARK: - Private - Event Handling

    private static let eventTapCallback: CGEventTapCallBack = { proxy, type, event, userInfo in
        guard let userInfo = userInfo else {
            return Unmanaged.passRetained(event)
        }

        let interceptor = Unmanaged<HotkeyInterceptor>.fromOpaque(userInfo).takeUnretainedValue()
        return interceptor.handleEvent(proxy: proxy, type: type, event: event)
    }

    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // Handle tap disabled events (system can disable taps if they're too slow)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            Logger.warning("Event tap was disabled, re-enabling", category: .hotkey)
            if activeModifier != nil {
                activeModifier = nil
                hotkeyHandler?(.escapePressed)
            }
            if let eventTap = eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passRetained(event)
        }

        let flags = event.flags
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

        if type == .flagsChanged {
            handleFlagsChanged(flags: flags, handler: hotkeyHandler)
        }

        if type == .keyDown && handleKeyDown(keyCode: keyCode, flags: flags, handler: hotkeyHandler) {
            return nil
        }

        return Unmanaged.passRetained(event)
    }

    func handleFlagsChanged(flags: CGEventFlags, handler: HotkeyHandler?) {
        guard let activeModifier, !flags.contains(activeModifier) else { return }
        self.activeModifier = nil
        handler?(.modifierReleased)
    }

    func handleKeyDown(keyCode: Int64, flags: CGEventFlags, handler: HotkeyHandler?) -> Bool {
        if keyCode == kVK_Tab {
            return handleTab(flags: flags, handler: handler)
        }

        guard activeModifier != nil else { return false }

        if keyCode == kVK_Escape {
            activeModifier = nil
            handler?(.escapePressed)
            return true
        }

        // Quick actions with Cmd held
        if flags.contains(.maskCommand) {
            switch Int(keyCode) {
            case kVK_ANSI_W:
                Logger.debug("Cmd+W detected (close window)", category: .hotkey)
                handler?(.closeWindow)
                return true
            case kVK_ANSI_H:
                Logger.debug("Cmd+H detected (hide window)", category: .hotkey)
                handler?(.hideWindow)
                return true
            default:
                break
            }
        }

        // Number keys 1-9 for quick selection (without Cmd)
        if let number = numberFromKeyCode(Int(keyCode)), !flags.contains(.maskCommand) {
            Logger.debug("Number \(number) pressed for quick selection", category: .hotkey)
            activeModifier = nil
            handler?(.numberPressed(number))
            return true
        }

        // Q key for quit (without Cmd)
        if keyCode == kVK_ANSI_Q && !flags.contains(.maskCommand) {
            Logger.debug("Q pressed (quit app)", category: .hotkey)
            handler?(.quitApp)
            return true
        }

        // Backspace for search
        if keyCode == kVK_Delete {
            Logger.debug("Backspace pressed", category: .hotkey)
            handler?(.backspacePressed)
            return true
        }

        // Alphanumeric keys for type-to-search (without Cmd modifier)
        if !flags.contains(.maskCommand) {
            if let character = characterFromKeyCode(Int(keyCode), shift: flags.contains(.maskShift)) {
                Logger.debug("Character typed: \(character)", category: .hotkey)
                handler?(.characterTyped(character))
                return true
            }
        }

        return false
    }

    private func handleTab(flags: CGEventFlags, handler: HotkeyHandler?) -> Bool {
        let modifiers = flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskSecondaryFn])
        let backwards = flags.contains(.maskShift)
        if let activeModifier {
            guard modifiers.contains(activeModifier) else { return false }
            if modifiers == activeModifier {
                handler?(.cycle(backwards: backwards))
            }
            return true
        }

        let bindings = settings.hotkeyBindings
        let scope: WorkspaceScope
        switch modifiers {
        case modifierMaskFor(bindings.allWindows):
            scope = .allWorkspaces
        case modifierMaskFor(bindings.currentWorkspace):
            scope = .currentWorkspace
        default:
            return false
        }

        activeModifier = modifiers
        handler?(.activate(scope: scope, backwards: backwards))
        return true
    }

    // MARK: - Key Code Helpers

    /// Converts number key codes to their numeric value (1-9)
    private func numberFromKeyCode(_ keyCode: Int) -> Int? {
        switch keyCode {
        case kVK_ANSI_1: return 1
        case kVK_ANSI_2: return 2
        case kVK_ANSI_3: return 3
        case kVK_ANSI_4: return 4
        case kVK_ANSI_5: return 5
        case kVK_ANSI_6: return 6
        case kVK_ANSI_7: return 7
        case kVK_ANSI_8: return 8
        case kVK_ANSI_9: return 9
        default: return nil
        }
    }

    /// Converts key codes to their character representation for search
    private func characterFromKeyCode(_ keyCode: Int, shift: Bool) -> String? {
        let lowercaseMap: [Int: String] = [
            kVK_ANSI_A: "a", kVK_ANSI_B: "b", kVK_ANSI_C: "c", kVK_ANSI_D: "d",
            kVK_ANSI_E: "e", kVK_ANSI_F: "f", kVK_ANSI_G: "g", kVK_ANSI_H: "h",
            kVK_ANSI_I: "i", kVK_ANSI_J: "j", kVK_ANSI_K: "k", kVK_ANSI_L: "l",
            kVK_ANSI_M: "m", kVK_ANSI_N: "n", kVK_ANSI_O: "o", kVK_ANSI_P: "p",
            kVK_ANSI_Q: "q", kVK_ANSI_R: "r", kVK_ANSI_S: "s", kVK_ANSI_T: "t",
            kVK_ANSI_U: "u", kVK_ANSI_V: "v", kVK_ANSI_W: "w", kVK_ANSI_X: "x",
            kVK_ANSI_Y: "y", kVK_ANSI_Z: "z",
            kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3",
            kVK_ANSI_4: "4", kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7",
            kVK_ANSI_8: "8", kVK_ANSI_9: "9",
            kVK_Space: " ",
            kVK_ANSI_Minus: "-", kVK_ANSI_Period: "."
        ]

        guard let char = lowercaseMap[keyCode] else { return nil }
        return shift ? char.uppercased() : char
    }

    /// Returns the CGEventFlags mask for a given hotkey modifier setting
    private func modifierMaskFor(_ modifier: HotkeyModifier) -> CGEventFlags {
        switch modifier {
        case .command:
            return .maskCommand
        case .option:
            return .maskAlternate
        case .control:
            return .maskControl
        }
    }
}
