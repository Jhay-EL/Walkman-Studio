#!/usr/bin/env bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

# Fallback to MacOSX26.5.sdk if available to prevent missing SwiftUIMacros in CommandLineTools
if [ -z "$SDKROOT" ] && [ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
fi

VERSION="3.1.3"
BUILD_NUM="313"
export WALKMAN_VERSION="$VERSION"
export WALKMAN_BUILD_NUM="$BUILD_NUM"
DIST_DIR="$DIR/dist"
APP_NAME="Walkman Studio"
APP_BUNDLE="$DIR/$APP_NAME.app"

echo "=== Building Walkman Studio v$VERSION Release Artifacts (Apple Silicon & Intel) ==="

rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

package_dist() {
    local ARCH="$1"
    local SUFFIX="$2"
    echo ""
    echo "=========================================================="
    echo " Building & Packaging for $ARCH ($SUFFIX)..."
    echo "=========================================================="
    
    ./build_app.sh "$ARCH"
    
    if [ ! -d "$APP_BUNDLE" ]; then
        echo "Error: App bundle $APP_BUNDLE does not exist!"
        exit 1
    fi
    
    local ZIP_NAME="Walkman-Studio-${VERSION}-${SUFFIX}.zip"
    echo "Packaging $ZIP_NAME..."
    ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$DIST_DIR/$ZIP_NAME"
    
    local DMG_NAME="Walkman-Studio-${VERSION}-${SUFFIX}.dmg"
    echo "Packaging $DMG_NAME with custom background artwork and layout..."
    rm -f "$DIST_DIR/$DMG_NAME"
    if command -v dmgbuild &>/dev/null; then
        dmgbuild -s "$DIR/scripts/dmg_settings.py" -D app_path="$APP_BUNDLE" -D project_dir="$DIR" "Walkman Studio" "$DIST_DIR/$DMG_NAME"
    elif python3 -m dmgbuild --help &>/dev/null; then
        python3 -m dmgbuild -s "$DIR/scripts/dmg_settings.py" -D app_path="$APP_BUNDLE" -D project_dir="$DIR" "Walkman Studio" "$DIST_DIR/$DMG_NAME"
    elif [ -x "$HOME/Library/Python/3.9/bin/dmgbuild" ]; then
        "$HOME/Library/Python/3.9/bin/dmgbuild" -s "$DIR/scripts/dmg_settings.py" -D app_path="$APP_BUNDLE" -D project_dir="$DIR" "Walkman Studio" "$DIST_DIR/$DMG_NAME"
    else
        echo "Warning: dmgbuild not found, creating fallback DMG with hdiutil..."
        local DMG_TEMP_DIR="$(mktemp -d /tmp/walkman-dmg-XXXXXX)"
        cp -R "$APP_BUNDLE" "$DMG_TEMP_DIR/"
        ln -s /Applications "$DMG_TEMP_DIR/Applications"
        hdiutil create -volname "Walkman Studio" -srcfolder "$DMG_TEMP_DIR" -ov -format UDZO "$DIST_DIR/$DMG_NAME"
        rm -rf "$DMG_TEMP_DIR"
    fi
}

# 1. Package Apple Silicon (arm64) distribution
package_dist "arm64" "arm64"

# 2. Package Intel-based Mac (x86_64) distribution
package_dist "x86_64" "intel"

# 3. Package Universal Binary (arm64 + x86_64) distribution
package_dist "universal" "universal"

# 4. Generate SHA256 Checksums
echo ""
echo "Generating SHA256 checksums..."
cd "$DIST_DIR"
shasum -a 256 *.zip *.dmg > SHA256SUMS.txt

# 5. Generate Release Notes (Markdown & HTML)
cat << 'EOF' > "$DIST_DIR/RELEASE_NOTES.md"
# Walkman Studio v3.1.3

Walkman Studio v3.1.3 refines the macOS desktop experience with a native Liquid Glass navigation sidebar, globally autohiding overlay scrollbars, centered modal sheets, an updated About Walkman Studio window, custom DMG installer artwork, and modernized async media loading across Apple Silicon (`arm64`) and Intel-based Macs (`x86_64`).

---

## What's New in v3.1.3

### Liquid Glass Navigation & Window Polish
* **Native Liquid Glass Sidebar:** Added macOS `NSVisualEffectView` translucent sidebar vibrancy with specular edge highlights, refined uppercase section headers, updated badge alignment, and a `268pt` fixed sidebar column.
* **Global Autohiding Overlay Scrollbars:** Enforced `.overlay` scroller styling and autohiding behavior application-wide so scrollbars stay out of the way until scrolling regardless of system scrollbar preferences.
* **Centered Modal Sheets & Native Window Controls:** Centered the About dialog and modal sheets cleanly over the full main window while preserving native macOS traffic light sizing and positioning.
* **Refined Action Buttons:** Enlarged the Device Overview action controls (*Select Storage Folder...*, *Detect Drives*, *Mac Transfer Guide*) to `44pt` height with larger icons and typography, and restyled the Duplicates **Rescan** button from gold to Liquid Glass.

### About Walkman Studio Updates
* **Original App Icon & Live GitHub Developer Avatar:** Updated the About header to load the bundled `AppIcon.icns` directly and display the developer's `@Jhay-EL` GitHub profile avatar via `AsyncImage` with an offline bundled fallback.
* **Cleaner Header & Profile Card:** Removed the parenthetical build number from the version label, the architecture status pill in the header, and the `Creator` badge next to the developer name.

### Media Engine & Build Pipeline
* **Async AVAsset Modernization:** Replaced deprecated synchronous `AVAsset` `duration`, `metadata`, `dataValue`, and `tracks(withMediaType:)` calls with modern async `load(_:)` and `loadTracks(withMediaType:)` APIs in `AudioPlayerService`, `AudioTagger`, and `SenseMeEngine`.
* **Branded DMG Installer:** Added custom `1x`/`2x` Retina background artwork and `dmgbuild` layout configuration (`660×400` canvas, `120pt` icons) for `.dmg` release packages.
* **Release Build Reliability:** Resolved Swift release-mode type-checking timeouts in `DuplicatesView` and `TransferQueueItemEditorSheet`, and added an automatic CommandLineTools `SDKROOT` fallback in `build_app.sh` and `build_release.sh`.

---

## Downloads

| Installer | Architecture | Target System |
| :--- | :--- | :--- |
| **`Walkman-Studio-3.1.3-arm64.dmg`** | Apple Silicon (`arm64`) | MacBook Air, MacBook Pro, Mac mini, Mac Studio, iMac (M1, M2, M3, M4) |
| **`Walkman-Studio-3.1.3-intel.dmg`** | Intel (`x86_64`) | Intel-based MacBook, MacBook Pro, MacBook Air, iMac, Mac Pro |
| **`Walkman-Studio-3.1.3-universal.dmg`** | Universal 2 (`arm64` + `x86_64`) | Universal package running natively on all Macs (macOS 13.0+) |

### Alternative Mirror
* **Google Drive:** [Download Release Files on Google Drive](https://drive.google.com/drive/folders/1K_lnoAEbpX_2zY9xL1PG3zv0KOFlonR-?usp=share_link)

---

## Installation

1. Download the `.dmg` corresponding to your Mac architecture above.
2. Open the disk image and drag **Walkman Studio** into your **Applications** folder.
3. Connect your Sony Walkman in USB Mass Storage mode and launch Walkman Studio.
EOF

cat << 'EOF' > "$DIST_DIR/RELEASE_NOTES.html"
<h1>Walkman Studio v3.1.3</h1>

<p>Walkman Studio v3.1.3 refines the macOS desktop experience with a native Liquid Glass navigation sidebar, globally autohiding overlay scrollbars, centered modal sheets, an updated About Walkman Studio window, custom DMG installer artwork, and modernized async media loading across Apple Silicon (<code>arm64</code>) and Intel-based Macs (<code>x86_64</code>).</p>

<hr>

<h2>What's New in v3.1.3</h2>

<h3>Liquid Glass Navigation &amp; Window Polish</h3>
<ul>
  <li><strong>Native Liquid Glass Sidebar:</strong> Added macOS <code>NSVisualEffectView</code> translucent sidebar vibrancy with specular edge highlights, refined uppercase section headers, updated badge alignment, and a <code>268pt</code> fixed sidebar column.</li>
  <li><strong>Global Autohiding Overlay Scrollbars:</strong> Enforced <code>.overlay</code> scroller styling and autohiding behavior application-wide so scrollbars stay out of the way until scrolling regardless of system scrollbar preferences.</li>
  <li><strong>Centered Modal Sheets &amp; Native Window Controls:</strong> Centered the About dialog and modal sheets cleanly over the full main window while preserving native macOS traffic light sizing and positioning.</li>
  <li><strong>Refined Action Buttons:</strong> Enlarged the Device Overview action controls (<em>Select Storage Folder...</em>, <em>Detect Drives</em>, <em>Mac Transfer Guide</em>) to <code>44pt</code> height with larger icons and typography, and restyled the Duplicates <strong>Rescan</strong> button from gold to Liquid Glass.</li>
</ul>

<h3>About Walkman Studio Updates</h3>
<ul>
  <li><strong>Original App Icon &amp; Live GitHub Developer Avatar:</strong> Updated the About header to load the bundled <code>AppIcon.icns</code> directly and display the developer's <code>@Jhay-EL</code> GitHub profile avatar via <code>AsyncImage</code> with an offline bundled fallback.</li>
  <li><strong>Cleaner Header &amp; Profile Card:</strong> Removed the parenthetical build number from the version label, the architecture status pill in the header, and the <code>Creator</code> badge next to the developer name.</li>
</ul>

<h3>Media Engine &amp; Build Pipeline</h3>
<ul>
  <li><strong>Async AVAsset Modernization:</strong> Replaced deprecated synchronous <code>AVAsset</code> <code>duration</code>, <code>metadata</code>, <code>dataValue</code>, and <code>tracks(withMediaType:)</code> calls with modern async <code>load(_:)</code> and <code>loadTracks(withMediaType:)</code> APIs in <code>AudioPlayerService</code>, <code>AudioTagger</code>, and <code>SenseMeEngine</code>.</li>
  <li><strong>Branded DMG Installer:</strong> Added custom <code>1x</code>/<code>2x</code> Retina background artwork and <code>dmgbuild</code> layout configuration (<code>660&times;400</code> canvas, <code>120pt</code> icons) for <code>.dmg</code> release packages.</li>
  <li><strong>Release Build Reliability:</strong> Resolved Swift release-mode type-checking timeouts in <code>DuplicatesView</code> and <code>TransferQueueItemEditorSheet</code>, and added an automatic CommandLineTools <code>SDKROOT</code> fallback in <code>build_app.sh</code> and <code>build_release.sh</code>.</li>
</ul>

<hr>

<h2>Downloads</h2>

<table>
  <thead>
    <tr>
      <th>Installer</th>
      <th>Architecture</th>
      <th>Target System</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><strong><code>Walkman-Studio-3.1.3-arm64.dmg</code></strong></td>
      <td>Apple Silicon (<code>arm64</code>)</td>
      <td>MacBook Air, MacBook Pro, Mac mini, Mac Studio, iMac (M1, M2, M3, M4)</td>
    </tr>
    <tr>
      <td><strong><code>Walkman-Studio-3.1.3-intel.dmg</code></strong></td>
      <td>Intel (<code>x86_64</code>)</td>
      <td>Intel-based MacBook, MacBook Pro, MacBook Air, iMac, Mac Pro</td>
    </tr>
    <tr>
      <td><strong><code>Walkman-Studio-3.1.3-universal.dmg</code></strong></td>
      <td>Universal 2 (<code>arm64</code> + <code>x86_64</code>)</td>
      <td>Universal package running natively on all Macs (macOS 13.0+)</td>
    </tr>
  </tbody>
</table>

<h3>Alternative Mirror</h3>
<p><strong>Google Drive:</strong> <a href="https://drive.google.com/drive/folders/1K_lnoAEbpX_2zY9xL1PG3zv0KOFlonR-?usp=share_link" target="_blank" rel="noopener noreferrer">Download Release Files on Google Drive</a></p>

<hr>

<h2>Installation</h2>
<ol>
  <li>Download the <code>.dmg</code> corresponding to your Mac architecture above.</li>
  <li>Open the disk image and drag <strong>Walkman Studio</strong> into your <strong>Applications</strong> folder.</li>
  <li>Connect your Sony Walkman in USB Mass Storage mode and launch Walkman Studio.</li>
</ol>
EOF

echo ""
echo "=== Release Artifacts Generated Successfully ==="
ls -lh "$DIST_DIR"
echo ""
echo "Checksums:"
cat "$DIST_DIR/SHA256SUMS.txt"
