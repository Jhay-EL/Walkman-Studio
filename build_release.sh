#!/usr/bin/env bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

# Fallback to MacOSX26.5.sdk if available to prevent missing SwiftUIMacros in CommandLineTools
if [ -z "$SDKROOT" ] && [ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
fi

VERSION="3.2.0"
BUILD_NUM="320"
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
# Walkman Studio v3.2.0

Walkman Studio v3.2.0 introduces **Configurable & Device-Adaptive Cover Art Resolution**, **Artists vs. Album Artists** grouping with 1-click Walkman tag override, **Selective Local Library Auto-Sync** with safe manifest tracking, an **Include in Local Library?** prompt for external Walkman transfers, improved **NWZ-A15 / standalone microSD** detection, and core SQLite & M4A tagging stability fixes across Apple Silicon (`arm64`) and Intel-based Macs (`x86_64`).

---

## What's New in v3.2.0

### Configurable & Device-Adaptive Cover Art Resolution
* **Topbar Menu Control:** Added a **Cover Art Resolution** submenu directly inside the macOS topbar **Walkman Studio** menu with presets for **Adaptive (Based on Device Model)**, **Standard (600 × 600)**, **Walkman Classic (800 × 800)**, **High Resolution (1200 × 1200)**, **Ultra High (1500 × 1500)**, and **Original (Up to 3000 × 3000)**, plus a live active status indicator.
* **Smart Hardware Scaling:** Adaptive mode automatically targets `600×600` for compact/legacy Sony OS Walkmans (`NW-A10/A20/E/S/WS/B`), `800×800` for classic Sony OS Hi-Res DAPs (`NW-A30/A40/A50/ZX100/ZX300/WM1A/1Z`), and `1200×1200` for Android Walkmans (`NW-A100/A300/ZX500/ZX700/WM1AM2/ZM2`) and Local Mac Library, with bumped `0.95` Baseline RGB JPEG quality at `1200×1200+` across transfers, sync, metadata editors, and online artwork fetching.

### Artists vs. Album Artists & Walkman Tag Override
* **First-Class Album Artist Support:** Added full `ALBUMARTIST` / `TPE2` / `aART` reading, writing, and SQLite indexing across FLAC, MP3, and M4A tracks, plus dedicated Album Artist fields in both the Song and Album Metadata Editors.
* **Artists | Album Artists Toggle:** Added a Liquid Glass switcher in `ArtistsView` (both Walkman Library and Local Library) so OSTs, BGMs, and collaborative albums group cleanly under a single Album Artist.
* **1-Click Walkman Propagation (`Sync Artist ← Album Artist`):** Added a confirmation-backed batch action to overwrite Track Artist with Album Artist so Sony OS Walkman hardware displays the same clean artist grouping on-device.

### Local Library Sync & External Transfer Mirroring
* **Selective Local Library Auto-Sync:** Added per-drive sync profiles (`Sync to Walkman`) supporting **Entire Local Library** or **Selected Albums**, live diff previews (`+add / -remove`), optional auto-sync on connect, duplicate prevention (`WalkmanDuplicateGuard` + local-vs-local quality deduplication), and a Safe Sync Manifest that never touches manually copied Walkman tracks.
* **Include in Local Library Prompt:** When transferring external Finder files to a Walkman in **Transfer & Convert**, Walkman Studio now prompts whether to mirror the hardware-optimized files into your Local Music Library (`Yes`, `No`, `Always Include`, `Never Ask`), configurable anytime in **Manage Local Folders**.

### Core Stability & Hardware Compatibility
* **NWZ-A15 & Standalone MicroSD Detection:** Improved USB identification for classic Sony OS Walkmans and expanded microSD volume heuristics (`NO NAME`, `UNTITLED`, `SDCARD`, `MICROSD`, `NWZ-`) plus accurate `.microsd` inference for manually selected folders.
* **M4A/ALAC Tagging & SQLite Safety:** Fixed `AudioTagger.writeM4AMetadata` to preserve existing embedded artwork streams (`-map 0:v?`), restore original file timestamps, and drain `ffmpeg` stderr safely; switched all SQLite text bindings to `SQLITE_TRANSIENT` for memory safety.

---

## Downloads

| Installer | Architecture | Target System |
| :--- | :--- | :--- |
| **`Walkman-Studio-3.2.0-arm64.dmg`** | Apple Silicon (`arm64`) | MacBook Air, MacBook Pro, Mac mini, Mac Studio, iMac (M1, M2, M3, M4) |
| **`Walkman-Studio-3.2.0-intel.dmg`** | Intel (`x86_64`) | Intel-based MacBook, MacBook Pro, MacBook Air, iMac, Mac Pro |
| **`Walkman-Studio-3.2.0-universal.dmg`** | Universal 2 (`arm64` + `x86_64`) | Universal package running natively on all Macs (macOS 13.0+) |

### Alternative Mirror
* **Google Drive:** [Download Release Files on Google Drive](https://drive.google.com/drive/folders/1_ktqccSIntsOVpPetHvYjU1e-aKTgYoB?usp=share_link)

---

## Installation

1. Download the `.dmg` corresponding to your Mac architecture above.
2. Open the disk image and drag **Walkman Studio** into your **Applications** folder.
3. Connect your Sony Walkman in USB Mass Storage mode and launch Walkman Studio.
EOF

cat << 'EOF' > "$DIST_DIR/RELEASE_NOTES.html"
<h1>Walkman Studio v3.2.0</h1>

<p>Walkman Studio v3.2.0 introduces <strong>Configurable &amp; Device-Adaptive Cover Art Resolution</strong>, <strong>Artists vs. Album Artists</strong> grouping with 1-click Walkman tag override, <strong>Selective Local Library Auto-Sync</strong> with safe manifest tracking, an <strong>Include in Local Library?</strong> prompt for external Walkman transfers, improved <strong>NWZ-A15 / standalone microSD</strong> detection, and core SQLite &amp; M4A tagging stability fixes across Apple Silicon (<code>arm64</code>) and Intel-based Macs (<code>x86_64</code>).</p>

<hr>

<h2>What's New in v3.2.0</h2>

<h3>Configurable &amp; Device-Adaptive Cover Art Resolution</h3>
<ul>
  <li><strong>Topbar Menu Control:</strong> Added a <strong>Cover Art Resolution</strong> submenu directly inside the macOS topbar <strong>Walkman Studio</strong> menu with presets for <strong>Adaptive (Based on Device Model)</strong>, <strong>Standard (600 &times; 600)</strong>, <strong>Walkman Classic (800 &times; 800)</strong>, <strong>High Resolution (1200 &times; 1200)</strong>, <strong>Ultra High (1500 &times; 1500)</strong>, and <strong>Original (Up to 3000 &times; 3000)</strong>, plus a live active status indicator.</li>
  <li><strong>Smart Hardware Scaling:</strong> Adaptive mode automatically targets <code>600&times;600</code> for compact/legacy Sony OS Walkmans (<code>NW-A10/A20/E/S/WS/B</code>), <code>800&times;800</code> for classic Sony OS Hi-Res DAPs (<code>NW-A30/A40/A50/ZX100/ZX300/WM1A/1Z</code>), and <code>1200&times;1200</code> for Android Walkmans (<code>NW-A100/A300/ZX500/ZX700/WM1AM2/ZM2</code>) and Local Mac Library, with bumped <code>0.95</code> Baseline RGB JPEG quality at <code>1200&times;1200+</code> across transfers, sync, metadata editors, and online artwork fetching.</li>
</ul>

<h3>Artists vs. Album Artists &amp; Walkman Tag Override</h3>
<ul>
  <li><strong>First-Class Album Artist Support:</strong> Added full <code>ALBUMARTIST</code> / <code>TPE2</code> / <code>aART</code> reading, writing, and SQLite indexing across FLAC, MP3, and M4A tracks, plus dedicated Album Artist fields in both the Song and Album Metadata Editors.</li>
  <li><strong>Artists | Album Artists Toggle:</strong> Added a Liquid Glass switcher in <code>ArtistsView</code> (both Walkman Library and Local Library) so OSTs, BGMs, and collaborative albums group cleanly under a single Album Artist.</li>
  <li><strong>1-Click Walkman Propagation (<code>Sync Artist &larr; Album Artist</code>):</strong> Added a confirmation-backed batch action to overwrite Track Artist with Album Artist so Sony OS Walkman hardware displays the same clean artist grouping on-device.</li>
</ul>

<h3>Local Library Sync &amp; External Transfer Mirroring</h3>
<ul>
  <li><strong>Selective Local Library Auto-Sync:</strong> Added per-drive sync profiles (<code>Sync to Walkman</code>) supporting <strong>Entire Local Library</strong> or <strong>Selected Albums</strong>, live diff previews (<code>+add / -remove</code>), optional auto-sync on connect, duplicate prevention (<code>WalkmanDuplicateGuard</code> + local-vs-local quality deduplication), and a Safe Sync Manifest that never touches manually copied Walkman tracks.</li>
  <li><strong>Include in Local Library Prompt:</strong> When transferring external Finder files to a Walkman in <strong>Transfer &amp; Convert</strong>, Walkman Studio now prompts whether to mirror the hardware-optimized files into your Local Music Library (<code>Yes</code>, <code>No</code>, <code>Always Include</code>, <code>Never Ask</code>), configurable anytime in <strong>Manage Local Folders</strong>.</li>
</ul>

<h3>Core Stability &amp; Hardware Compatibility</h3>
<ul>
  <li><strong>NWZ-A15 &amp; Standalone MicroSD Detection:</strong> Improved USB identification for classic Sony OS Walkmans and expanded microSD volume heuristics (<code>NO NAME</code>, <code>UNTITLED</code>, <code>SDCARD</code>, <code>MICROSD</code>, <code>NWZ-</code>) plus accurate <code>.microsd</code> inference for manually selected folders.</li>
  <li><strong>M4A/ALAC Tagging &amp; SQLite Safety:</strong> Fixed <code>AudioTagger.writeM4AMetadata</code> to preserve existing embedded artwork streams (<code>-map 0:v?</code>), restore original file timestamps, and drain <code>ffmpeg</code> stderr safely; switched all SQLite text bindings to <code>SQLITE_TRANSIENT</code> for memory safety.</li>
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
      <td><strong><code>Walkman-Studio-3.2.0-arm64.dmg</code></strong></td>
      <td>Apple Silicon (<code>arm64</code>)</td>
      <td>MacBook Air, MacBook Pro, Mac mini, Mac Studio, iMac (M1, M2, M3, M4)</td>
    </tr>
    <tr>
      <td><strong><code>Walkman-Studio-3.2.0-intel.dmg</code></strong></td>
      <td>Intel (<code>x86_64</code>)</td>
      <td>Intel-based MacBook, MacBook Pro, MacBook Air, iMac, Mac Pro</td>
    </tr>
    <tr>
      <td><strong><code>Walkman-Studio-3.2.0-universal.dmg</code></strong></td>
      <td>Universal 2 (<code>arm64</code> + <code>x86_64</code>)</td>
      <td>Universal package running natively on all Macs (macOS 13.0+)</td>
    </tr>
  </tbody>
</table>

<h3>Alternative Mirror</h3>
<p><strong>Google Drive:</strong> <a href="https://drive.google.com/drive/folders/1_ktqccSIntsOVpPetHvYjU1e-aKTgYoB?usp=share_link" target="_blank" rel="noopener noreferrer">Download Release Files on Google Drive</a></p>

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
