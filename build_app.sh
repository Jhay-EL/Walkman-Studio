#!/usr/bin/env bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

# Fallback to MacOSX26.5.sdk if available to prevent missing SwiftUIMacros in CommandLineTools
if [ -z "$SDKROOT" ] && [ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
fi

ARCH="${1:-universal}"
VERSION="${2:-${WALKMAN_VERSION:-3.1.3}}"
BUILD_NUM="${3:-${WALKMAN_BUILD_NUM:-313}}"

APP_NAME="Walkman Studio"
APP_BUNDLE="$DIR/$APP_NAME.app"
MACOS_DIR="$APP_BUNDLE/Contents/MacOS"
RESOURCES_DIR="$APP_BUNDLE/Contents/Resources"

echo "Packaging $APP_BUNDLE (Architecture: $ARCH)..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"
mkdir -p "$DIR/.build/bin"

if [ "$ARCH" = "universal" ]; then
    echo "Building native Swift release binary for Universal (Apple Silicon arm64 + Intel x86_64)..."
    swift build -c release --triple arm64-apple-macosx
    cp "$DIR/.build/out/Products/Release/WalkmanStudio" "$DIR/.build/bin/WalkmanStudio-arm64"
    swift build -c release --triple x86_64-apple-macosx
    cp "$DIR/.build/out/Products/Release/WalkmanStudio" "$DIR/.build/bin/WalkmanStudio-x86_64"
    lipo -create -output "$MACOS_DIR/WalkmanStudio" "$DIR/.build/bin/WalkmanStudio-arm64" "$DIR/.build/bin/WalkmanStudio-x86_64"
elif [ "$ARCH" = "x86_64" ] || [ "$ARCH" = "intel" ]; then
    echo "Building native Swift release binary for Intel x86_64..."
    swift build -c release --triple x86_64-apple-macosx
    cp "$DIR/.build/out/Products/Release/WalkmanStudio" "$MACOS_DIR/WalkmanStudio"
else
    echo "Building native Swift release binary for Apple Silicon arm64..."
    swift build -c release --triple arm64-apple-macosx
    cp "$DIR/.build/out/Products/Release/WalkmanStudio" "$MACOS_DIR/WalkmanStudio"
fi
chmod +x "$MACOS_DIR/WalkmanStudio"

# Copy App Icon & Device Assets
if [ -f "$DIR/assets/AppIcon.icns" ]; then
    cp "$DIR/assets/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi
if [ -d "$DIR/assets/devices" ]; then
    mkdir -p "$RESOURCES_DIR/devices"
    cp -R "$DIR/assets/devices/"* "$RESOURCES_DIR/devices/"
    cp "$DIR/assets/devices/"*.png "$RESOURCES_DIR/" 2>/dev/null || true
fi
if [ -f "$DIR/assets/walkman_device_cropped.png" ]; then
    cp "$DIR/assets/walkman_device_cropped.png" "$RESOURCES_DIR/walkman_device_cropped.png"
fi
if [ -f "$DIR/assets/walkman_device.png" ]; then
    cp "$DIR/assets/walkman_device.png" "$RESOURCES_DIR/walkman_device.png"
fi
if [ -f "$DIR/assets/hires_audio_logo.png" ]; then
    cp "$DIR/assets/hires_audio_logo.png" "$RESOURCES_DIR/hires_audio_logo.png"
fi
if [ -f "$DIR/assets/hires_audio_logo.svg" ]; then
    cp "$DIR/assets/hires_audio_logo.svg" "$RESOURCES_DIR/hires_audio_logo.svg"
fi
if [ -f "$DIR/assets/walkman_logo_emblem.png" ]; then
    cp "$DIR/assets/walkman_logo_emblem.png" "$RESOURCES_DIR/walkman_logo_emblem.png"
fi
if [ -f "$DIR/assets/bg.jpg" ]; then
    cp "$DIR/assets/bg.jpg" "$RESOURCES_DIR/bg.jpg"
fi
if [ -f "$DIR/assets/developer_avatar.jpg" ]; then
    cp "$DIR/assets/developer_avatar.jpg" "$RESOURCES_DIR/developer_avatar.jpg"
fi

# Copy SensMe Channel Cover Artworks
if [ -d "$DIR/assets/SensMe Channel cover" ]; then
    echo "Bundling SensMe Channel covers into $RESOURCES_DIR/senseme..."
    mkdir -p "$RESOURCES_DIR/senseme"
    mkdir -p "$RESOURCES_DIR/SensMe Channel cover"
    cp -R "$DIR/assets/SensMe Channel cover/"* "$RESOURCES_DIR/senseme/" 2>/dev/null || true
    cp -R "$DIR/assets/SensMe Channel cover/"* "$RESOURCES_DIR/SensMe Channel cover/" 2>/dev/null || true
    cp "$DIR/assets/SensMe Channel cover/"*.jpg "$RESOURCES_DIR/" 2>/dev/null || true
fi

# Create Info.plist
cat << EOF > "$APP_BUNDLE/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>WalkmanStudio</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.sony.walkmanstudio</string>
    <key>CFBundleName</key>
    <string>Walkman Studio</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUM}</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSRemovableVolumesUsageDescription</key>
    <string>Walkman Studio requires access to your Sony Walkman and removable SD card storage to read, write, and update music tags, cover art, and synchronized lyrics.</string>
    <key>NSDesktopFolderUsageDescription</key>
    <string>Walkman Studio requires access to your Desktop folder to import music files into your library and transfer them to your Walkman.</string>
    <key>NSDocumentsFolderUsageDescription</key>
    <string>Walkman Studio requires access to your Documents folder to import music and save Walkman backups.</string>
    <key>NSDownloadsFolderUsageDescription</key>
    <string>Walkman Studio requires access to your Downloads folder to import downloaded music files.</string>
    <key>NSFileProviderDomainUsageDescription</key>
    <string>Walkman Studio requires access to files to manage your Walkman music library.</string>
</dict>
</plist>
EOF

# Create PkgInfo
echo -n "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"

# Ad-hoc sign app bundle for local execution
echo "Signing $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "Successfully built $APP_BUNDLE"
