# Quick Command to run w/ terminal output
open --stdout $(tty) --stderr $(tty) AeroSpaceTab.app

# AeroSpaceTab

A macOS utility that intercepts Cmd+Tab to provide custom window switching functionality.

## Requirements

- macOS 13.0 (Ventura) or later
- Xcode 15.0+ or Swift 5.9+

## Building

```bash
swift build
```

To build a release version:

```bash
swift build -c release
```

## Running

```bash
swift run AeroSpaceTab
```

Or run the built executable directly:

```bash
.build/debug/AeroSpaceTab
```

## Permissions

This app requires **Accessibility permissions** to intercept global hotkeys.

### Granting Accessibility Permissions

1. Open **System Settings** → **Privacy & Security** → **Accessibility**
2. Click the lock icon and authenticate
3. Click the **+** button
4. Navigate to and select the AeroSpaceTab executable
5. Ensure the toggle is enabled

The app will prompt for permissions on first launch. If denied, the app will exit.

### Why Accessibility Permissions?

To intercept Cmd+Tab before macOS handles it, the app installs a CGEvent tap at the session level. This requires accessibility permissions as it monitors keyboard events globally.

## Testing

```bash
swift test
```

## Project Structure

```
AeroSpaceTab/
├── Sources/
│   ├── App/              # Application entry point
│   │   └── AeroSpaceTabApp.swift
│   └── Core/             # Core functionality
│       └── HotkeyInterceptor.swift
└── AeroSpaceTabTests/    # Unit tests
```

## Architecture

### HotkeyInterceptor

The `HotkeyInterceptor` class is responsible for:

- Checking accessibility permissions
- Installing a CGEvent tap to intercept keyboard events
- Filtering for Cmd+Tab and Cmd+Shift+Tab key combinations
- Consuming these events to prevent default macOS app switching
- Calling a handler when the hotkey is detected

## License

MIT
