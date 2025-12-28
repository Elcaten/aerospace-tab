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

AeroSpace Tab replaces macOS's default Cmd+Tab app switcher with a workspace-aware alternative that integrates seamlessly with [AeroSpace](https://github.com/nikitabobko/AeroSpace) window manager. Switch only between windows in your current workspace, not across your entire system.

## Features

- 🖥️ **Workspace-Aware** — Only shows windows in your current AeroSpace workspace
- 🔄 **Window-Level Switching** — Switch between individual windows, not just apps
- 📋 **Two View Modes** — Horizontal (icons) or List (detailed) layout
- 🕐 **Smart Sorting** — Sort by last used or alphabetically
- ⚡ **Native Performance** — Built with Swift and AppKit for a native macOS experience
- 🎨 **Native UI** — Follows macOS Human Interface Guidelines
- ⌨️ **Familiar Controls** — Cmd+Tab, Cmd+Shift+Tab, Escape to cancel

## Screenshots

### Horizontal View
Shows app icons with window titles — great for quick visual scanning.

### List View  
Shows detailed window information — ideal when you have many windows with similar icons.

## Requirements

- **macOS 13.0** (Ventura) or later
- **[AeroSpace](https://github.com/nikitabobko/AeroSpace)** window manager installed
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

AeroSpace Tab needs Accessibility permissions to intercept Cmd+Tab:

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

| Shortcut | Action |
|----------|--------|
| `Cmd+Tab` | Open switcher, select next window |
| `Cmd+Shift+Tab` | Open switcher, select previous window |
| `Tab` (while Cmd held) | Move to next window |
| `Shift+Tab` (while Cmd held) | Move to previous window |
| `Escape` | Cancel and close switcher |
| Release `Cmd` | Switch to selected window |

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

## Architecture

```
AeroSpaceTab/
├── Sources/
│   ├── App/                    # Application entry point
│   ├── Core/                   # Core functionality
│   │   ├── AeroSpace/          # AeroSpace CLI integration
│   │   ├── HotkeyInterceptor   # Keyboard event handling
│   │   ├── Settings            # User preferences
│   │   └── StatusBar           # Menu bar icon
│   └── Features/
│       └── AppSwitcher/        # Window switcher UI
└── Tests/                      # Unit tests (127 tests)
```

## Technical Details

### How It Works

1. **Hotkey Interception**: Uses a CGEvent tap to intercept Cmd+Tab before macOS handles it
2. **AeroSpace Integration**: Queries the AeroSpace CLI for windows in the current workspace
3. **Window Focusing**: Uses AeroSpace's `focus` command to switch windows

### Why Accessibility Permissions?

macOS requires Accessibility permissions for any app that monitors global keyboard events. This is a security feature to prevent keyloggers. AeroSpace Tab only listens for Cmd+Tab combinations and does not log or transmit any keystrokes.

### AeroSpace CLI Commands Used

```bash
aerospace list-workspaces --focused    # Get current workspace
aerospace list-windows --workspace N   # List windows in workspace
aerospace focus --window-id ID         # Focus a specific window
```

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

All 127 tests should pass. Tests cover:
- Settings persistence
- Window order tracking
- AeroSpace client mocking
- App switcher state management

## Troubleshooting

### "Accessibility permission denied" error

1. Open System Settings → Privacy & Security → Accessibility
2. Remove AeroSpace Tab if present
3. Re-add the app and ensure it's enabled
4. Restart AeroSpace Tab

### AeroSpace not found

Ensure AeroSpace is installed and accessible:

```bash
which aerospace
# Should output: /opt/homebrew/bin/aerospace (or similar)
```

### Cmd+Tab not intercepted

1. Check that the app is enabled (menu bar icon should not be dimmed)
2. Verify Accessibility permissions are granted
3. Try toggling the Enable switch off and on

### No windows shown

1. Ensure you have windows in the current AeroSpace workspace
2. Check that AeroSpace is running: `aerospace list-windows --all`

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

---

<p align="center">
  Made with ❤️ for the AeroSpace community
</p>