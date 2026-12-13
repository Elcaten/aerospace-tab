# AeroSpace Tab

<p align="center">
  <strong>A workspace-aware window switcher for AeroSpace on macOS</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13.0%2B-blue" alt="macOS 13.0+">
  <img src="https://img.shields.io/badge/Swift-6.0-orange" alt="Swift 6.0">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License">
</p>

---

AeroSpace Tab switches between windows in the [AeroSpace](https://github.com/nikitabobko/AeroSpace) window manager. Use one shortcut for all workspaces and another for the current workspace.

## Features

- 🖥️ **Workspace-Aware** — Shows all AeroSpace windows or only those in the current workspace
- 🔄 **Window-Level Switching** — Switch between individual windows, not just apps
- 📋 **Two View Modes** — Horizontal (icons) or List (detailed) layout
- 🕐 **Smart Sorting** — Sort by last used or alphabetically
- ⚡ **Native Performance** — Built with Swift and AppKit for a native macOS experience
- 🎨 **Native UI** — Follows macOS Human Interface Guidelines
- ⌨️ **Familiar Controls** — Tab to cycle, Shift+Tab to cycle in reverse, and Escape to cancel

## Screenshots

### Horizontal View
Shows app icons with window titles — great for quick visual scanning.

### List View  
Shows detailed window information — ideal when you have many windows with similar icons.

## Requirements

- **macOS 13.0** (Ventura) or later
- **[AeroSpace](https://github.com/nikitabobko/AeroSpace) 0.21.0-Beta or later**. The running app supplies the Unix socket.
- **Accessibility permissions** (required for keyboard interception)

## Installation

### Using the Build Script (Recommended)

```bash
git clone https://github.com/your-username/aerospace-tab.git
cd aerospace-tab
./scripts/build-app.sh
```

This creates `AeroSpaceTab.app` in the project directory.

### Manual Build

```bash
swift build -c release
```

The executable will be at `.build/release/AeroSpaceTab`.

## Setup

### 1. Grant Accessibility Permissions

AeroSpace Tab needs Accessibility permission for its window switching shortcuts.

1. Open **System Settings** → **Privacy & Security** → **Accessibility**
2. Click the **+** button
3. Navigate to and select `AeroSpaceTab.app`
4. Enable the toggle for AeroSpace Tab

### 2. Launch the App

```bash
open AeroSpaceTab.app
```

Or with console output for debugging:

```bash
open --stdout $(tty) --stderr $(tty) AeroSpaceTab.app
```

### 3. Enable the Switcher

1. Click the keyboard icon (⌨) in the menu bar
2. Toggle **Enable Tab Switcher** to ON

## Usage

| Default shortcut | Windows shown |
|------------------|---------------|
| `Command+Tab` | All AeroSpace workspaces |
| `Option+Tab` | The current AeroSpace workspace |

Keep the shortcut modifier down and press Tab to select the next window. Add Shift to select the previous window. Release the shortcut modifier to switch to the selected window, or press Escape to cancel.

With either shortcut, keep the modifier down and type letters from an app name or window title to filter the list. Press Delete (`⌫`) to remove the last character.

Press `1` through `9` on the number row to switch immediately to the window at that position in the visible list. If there is no window at that position, the switcher stays open.

## Configuration

Click the menu bar icon to open Settings:

### Enable Tab Switcher
Turn the workspace-aware switcher on or off.

### Switcher Style
- **Horizontal** — Icons in a row with titles below (default)
- **List** — Vertical list with app name and window title

### Sort Order
- **Last Used** — Most recently focused windows first (default)
- **Alphabetical** — Sorted by app name, then window title

### Switch All Windows Hotkey and Switch Workspace Windows Hotkey

Choose Command, Option, or Control for each shortcut. Choose **None** to disable a shortcut. If you select the modifier used by the other shortcut, the two modifiers swap.

## Architecture

```
AeroSpaceTab/
├── Sources/
│   ├── App/                    # Application entry point
│   ├── Core/                   # Core functionality
│   │   ├── AeroSpace/          # AeroSpace socket client
│   │   ├── HotkeyInterceptor   # Keyboard event handling
│   │   ├── Settings            # User preferences
│   │   └── StatusBar           # Menu bar icon
│   └── Features/
│       └── AppSwitcher/        # Window switcher UI
└── Tests/                      # Unit and socket tests
```

## Technical Details

### How It Works

1. **Hotkey Interception**. Uses a CGEvent tap to handle the configured window switching shortcuts.
2. **AeroSpace Integration**. Sends workspace and window queries to AeroSpace over a Unix socket.
3. **Window Focusing**: Uses AeroSpace's `focus` command to switch windows

### Why Accessibility Permissions?

macOS requires Accessibility permissions for any app that monitors global keyboard events. This is a security feature to prevent keyloggers. AeroSpace Tab uses keyboard events for its shortcuts and for input while the switcher is open.

### AeroSpace Socket

AeroSpace Tab connects to `/tmp/bobko.aerospace-<username>.sock` for each command. A manual installation of `AeroSpace.app` is sufficient. [AeroSpace socket protocol](https://nikitabobko.github.io/AeroSpace/guide#socket-protocol)

## Development

### Prerequisites

- Xcode 15.0+ or Swift 6.0+
- macOS 13.0+

### Building

```bash
# Debug build
swift build

# Release build
swift build -c release

# Run tests
swift test
```

### Running Tests

```bash
swift test
```

The tests cover the following.
- Settings persistence
- Window order tracking
- AeroSpace socket requests and error handling
- App switcher state management

## Troubleshooting

### "Accessibility permission denied" error

1. Open System Settings → Privacy & Security → Accessibility
2. Remove AeroSpace Tab if present
3. Re-add the app and ensure it's enabled
4. Restart AeroSpace Tab

### AeroSpace connection error

1. Start `AeroSpace.app` under the same macOS user account as AeroSpace Tab.
2. Check that you have AeroSpace 0.21.0-Beta or later.
3. Try a window switching shortcut again. If the error continues, open Console and filter for `com.aerospacelab.AeroSpaceTab`.

### Window switching shortcut has no effect

1. Check that the app is enabled (menu bar icon should not be dimmed)
2. Verify Accessibility permissions are granted
3. Try toggling the Enable switch off and on

### No windows shown

1. Ensure you have windows in the current AeroSpace workspace
2. Check that `AeroSpace.app` is running.

## App Store Distribution Note

⚠️ **Important**: Due to the Accessibility permissions requirement, this app cannot be distributed through the Mac App Store in its current form. Mac App Store apps must be sandboxed, which prevents the CGEvent tap functionality needed for hotkey interception.

**Distribution Options**:
- Direct download (current method)
- Homebrew cask
- Developer ID signed and notarized DMG

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Run tests (`swift test`)
4. Commit your changes (`git commit -m 'Add amazing feature'`)
5. Push to the branch (`git push origin feature/amazing-feature`)
6. Open a Pull Request

## License

MIT License — see [LICENSE](LICENSE) for details.

## Acknowledgments

- [AeroSpace](https://github.com/nikitabobko/AeroSpace) — The excellent tiling window manager this app is built for
- Inspired by i3wm's workspace-focused design philosophy
