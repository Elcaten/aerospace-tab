#!/bin/bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
APP_NAME="AeroSpaceTab"
BUNDLE_ID="com.aerospacelab.AeroSpaceTab"
VERSION="1.0.0"
BUILD_NUMBER="1"
BUILD_DIR="$PROJECT_DIR/.build/release"
APP_BUNDLE="$PROJECT_DIR/$APP_NAME.app"

echo "Building $APP_NAME v$VERSION ($BUILD_NUMBER)..."

# Build release version
cd "$PROJECT_DIR"

# Set DEVELOPER_DIR if Xcode is available
if [ -d "/Applications/Xcode.app" ]; then
    export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

swift build -c release

echo "Creating app bundle..."

# Remove old bundle if exists
rm -rf "$APP_BUNDLE"

# Create app bundle structure
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

# Copy executable
cp "$BUILD_DIR/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/"

# Create Info.plist
cat > "$APP_BUNDLE/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>AeroSpace Tab</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>
    <string>$BUILD_NUMBER</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticTermination</key>
    <false/>
    <key>NSSupportsSuddenTermination</key>
    <false/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2024 AeroSpace Tab Contributors. MIT License.</string>
    <key>NSAccessibilityUsageDescription</key>
    <string>AeroSpace Tab needs Accessibility access to intercept Cmd+Tab and provide workspace-aware window switching.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>AeroSpace Tab needs to send Apple Events to control window focus.</string>
</dict>
</plist>
EOF

# Create PkgInfo
echo -n "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"

# Create entitlements file (for code signing)
cat > "$PROJECT_DIR/AeroSpaceTab.entitlements" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.automation.apple-events</key>
    <true/>
</dict>
</plist>
EOF

# Create a simple app icon (placeholder - should be replaced with real icon)
# This creates a basic icns file structure
ICONSET_DIR="$PROJECT_DIR/AppIcon.iconset"
if [ ! -d "$ICONSET_DIR" ]; then
    echo "Note: No app icon found. Using system default."
    echo "To add a custom icon, create an AppIcon.iconset directory with icon files."
else
    # Convert iconset to icns if iconutil is available
    if command -v iconutil &> /dev/null; then
        iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
        echo "App icon created."
    fi
fi

echo ""
echo "✅ App bundle created: $APP_BUNDLE"
echo ""
echo "Version: $VERSION (Build $BUILD_NUMBER)"
echo "Bundle ID: $BUNDLE_ID"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "IMPORTANT: Accessibility Permission Required"
echo ""
echo "To grant Accessibility permissions:"
echo "  1. Open System Settings → Privacy & Security → Accessibility"
echo "  2. Click + and navigate to: $APP_BUNDLE"
echo "  3. Enable the toggle for AeroSpaceTab"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "To run the app:"
echo "  open $APP_BUNDLE"
echo ""
echo "To run with logs visible:"
echo "  open --stdout \$(tty) --stderr \$(tty) $APP_BUNDLE"
echo ""
echo "Or run directly:"
echo "  $APP_BUNDLE/Contents/MacOS/$APP_NAME"
echo ""

# Optional: Code sign if identity is available
if [ -n "$CODESIGN_IDENTITY" ]; then
    echo "Code signing with identity: $CODESIGN_IDENTITY"
    codesign --force --options runtime --entitlements "$PROJECT_DIR/AeroSpaceTab.entitlements" --sign "$CODESIGN_IDENTITY" "$APP_BUNDLE"
    echo "✅ Code signing complete"
fi
