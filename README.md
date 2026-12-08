<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Stoke USB icon">
</p>

<h1 align="center">Stoke USB</h1>

<p align="center">
  <strong>A native Apple Silicon macOS USB file manager for modern MTP Kindle devices.</strong><br>
  Zero Rosetta 2. Zero telemetry. Sandboxed with minimum viable permissions.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/arch-Apple%20Silicon%20(arm64)-orange" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/Apple-Notarized-34C759?logo=apple&logoColor=white" alt="Apple Notarized">
  <img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License">
</p>

---

## Why Stoke USB?

Modern Kindles (Paperwhite 12th Gen, Colorsoft, Scribe, and newer) switched from USB Mass Storage to **MTP (Media Transfer Protocol)**, which macOS Finder does not mount natively. Amazon's official *USB File Manager* app is an Intel-only (`x86_64`) binary that will stop working once Rosetta 2 is removed from macOS.

**Stoke USB** is a lightweight, native SwiftUI + AppKit replacement built specifically for Apple Silicon. It bundles its own `arm64` `libmtp` and `libusb` libraries inside the `.app` so it runs cleanly with no external runtime dependencies.

## Screenshots

### Browsing & Transferring Books
![Stoke USB file browser connected to a Kindle Paperwhite](docs/screenshots/browser.png)

### Onboarding & USB Auto-Detection
![Stoke USB waiting for a Kindle USB connection](docs/screenshots/disconnected.png)

---

## Installation

### Option 1: Homebrew (Recommended)
```bash
brew install --cask dankatri/stoke/stoke-usb
```

### Option 2: GitHub Releases
1. Download **`Stoke-USB-0.1.0-arm64.dmg`** (or `.zip`) from the [Releases](https://github.com/dankatri/stoke/releases) page.
2. Open the `.dmg` and drag **Stoke USB.app** into **Applications**.
3. Launch **Stoke USB** — releases are signed with Developer ID and Apple-notarized.

---

## Usage

1. **Connect your Kindle** to your Mac using a USB data cable and unlock the Kindle screen.
2. **Stoke USB** automatically detects your device via IOKit and displays its model name, available storage, and a quick-access **Documents** shortcut in the sidebar.
3. **Transfer books and documents**:
   - **Drag and drop** `.epub`, `.kfx`, `.azw3`, `.mobi`, `.pdf`, `.txt`, or entire folders from Finder directly onto the file browser. macOS metadata files (`.DS_Store`, `._*`) are automatically skipped.
   - Or click **Upload** (`⌘U`) to choose files/folders via the macOS file picker.
4. **Download to your Mac**: Double-click any file (or right-click → **Download to Mac…**) to save a copy locally.
5. **Organize your library**:
   - Create folders with **New Folder** (`⇧⌘N`).
   - Right-click any item to **Rename…** or **Delete…** (or press `⌫` with items selected).
   - Click column headers (**Name**, **Size**, **Modified**) to sort, or use the search bar to filter the current folder.
   - Click **Cancel** in the bottom progress bar at any time to abort an active transfer.

### Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘U` | Upload files or folders to current Kindle folder |
| `⇧⌘N` | Create a new folder |
| `⌘R` | Refresh current folder and storage info |
| `⇧⌘R` | Rescan USB devices |
| `⌫` | Delete selected items (with confirmation) |

---

## Permissions & Privacy

Stoke USB runs inside the **macOS App Sandbox** with only the two entitlements strictly required to transfer files over USB:

| Entitlement / Capability | Status | Purpose |
| --- | --- | --- |
| `com.apple.security.app-sandbox` | Enabled | Isolates the app from the rest of your Mac |
| `com.apple.security.device.usb` | Enabled | Communicates with your Kindle over USB MTP |
| `com.apple.security.files.user-selected.read-write` | Enabled | Reads/writes only files you explicitly pick or drag-and-drop |
| Network / Internet access | **Disabled** | Completely offline — zero telemetry or analytics |
| Full Disk Access / Accessibility / Root | **Not required** | Never requested |

---

## Troubleshooting

- **"The Kindle USB interface is busy"**: macOS's Photos, Image Capture, or Amazon's Send to Kindle can claim exclusive access to an MTP device. Quit those apps and click **Scan USB**.
- **Kindle not detected**:
  - Make sure your Kindle is unlocked.
  - Try a different USB-C cable (many charging cables lack data pins).
  - Unplug and replug the cable; Stoke USB watches USB attach/detach events automatically.

---

## Building from Source

### Prerequisites
- macOS 14+ on Apple Silicon (`arm64`)
- Xcode / Xcode Command Line Tools (`swift`)
- Homebrew `libmtp` and `pkg-config`:
  ```bash
  brew install libmtp pkg-config
  ```

### Test & Build
```bash
# Run unit tests
swift test

# Build self-contained Stoke USB.app, .dmg, and .zip in dist/
./scripts/build-app.sh
```

### Signed & Notarized Builds
To sign with your Developer ID and notarize with Apple:
```bash
# One-time Keychain setup
xcrun notarytool store-credentials "stoke-notary" \
  --apple-id "you@example.com" \
  --team-id "YOUR_TEAM_ID"

# Build, sign, notarize, and staple
CODESIGN_IDENTITY="Developer ID Application: Your Name (YOUR_TEAM_ID)" \
NOTARY_PROFILE="stoke-notary" \
./scripts/build-app.sh
```

## License

MIT — see [LICENSE](LICENSE).
