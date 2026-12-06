<p align="center">
  <img src="docs/icon.png" width="128" alt="Keysy icon">
</p>

<h1 align="center">Keysy</h1>

<p align="center">A tiny macOS menu bar app: remap keys, move windows, switch audio output devices with global shortcuts, and change macOS's own shortcuts (screenshots, input sources).</p>

<p align="center">
  <a href="https://github.com/jojonki/Keysy/releases/latest"><img src="https://img.shields.io/github/v/release/jojonki/Keysy" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-blue" alt="macOS">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License"></a>
  <a href="https://github.com/sponsors/jojonki"><img src="https://img.shields.io/github/sponsors/jojonki?label=Sponsor&logo=GitHub" alt="Sponsor"></a>
</p>

<p align="center">
  <img src="docs/screenshot.png" width="640" alt="Keysy settings — macOS Features">
</p>

## Features

The sidebar has two groups: **Shortcuts** (by what the shortcut does) and **Keysy** (app settings).

### Shortcuts ▸ Custom Shortcuts

<img src="docs/screenshot-custom-shortcuts.png" width="560" alt="Custom Shortcuts">

- **Any number of shortcuts** that type other keys, each with its own on/off switch
- **Record by typing** — click a field and press the keys, or **pick from a list** (⌄ button) for keys your
  keyboard doesn't have (F13–F20, Home/End, keypad, JIS/ISO keys…) or that macOS grabs first
- Example: ⌘9 → ⌃⇧⇥ (previous tab), ⌘0 → ⌃⇥ (next tab)
- Starts empty; nothing is remapped until you add it

### Shortcuts ▸ Window Layouts

<img src="docs/screenshot-window-layouts.png" width="560" alt="Window Layouts">

Global shortcuts that move the front window — in **every app** (including ones without a Window menu),
effective immediately. Nothing is assigned until you set it.

| Section  | Commands |
|----------|----------|
| Halves   | Left, Right, Top, Bottom |
| Quarters | Top Left, Top Right, Bottom Left, Bottom Right |
| Arrange  | Left & Right, Right & Left, Top & Bottom, Bottom & Top (front window + the one behind it) |
| General  | Fill Screen, Center, Restore Previous Size |

Keysy moves the window itself through the Accessibility API.

> **Replacing Snappy:** set Left Half → ⌃⌘←, Right Half → ⌃⌘→, Fill Screen → ⌃⌘↑, then quit
> [Snappy](https://github.com/jojonki/Snappy).

### Shortcuts ▸ Audio Output

Global shortcuts to switch macOS's sound output device (speakers, headphones, external displays, USB DACs…) — nothing is assigned until you set it:

- **Next Output Device** — cycle through currently connected output devices with one shortcut
- **Per-device shortcuts** — assign a shortcut directly to any output device; disconnected devices keep their shortcuts until you remove them
- Shows a brief on-screen HUD confirming the device you switched to

### Shortcuts ▸ macOS Features
Change macOS's own system-wide shortcuts — only the ones you pick:

| Group          | Features |
|----------------|----------|
| Screenshots    | Save/copy screen, save/copy selected area, Screenshot & recording options |
| Input Sources  | Select previous / next input source |

Keysy writes your shortcut into macOS's settings (the same place System Settings ▸ Keyboard ▸
Keyboard Shortcuts uses), so they work even when Keysy isn't running. Each row shows macOS's
official shortcut with a **Default / Custom / Off** badge; ↩︎ resets that row to the official one.

### Keysy ▸ Import & Export
Export all your settings (Custom Shortcuts, Window Layouts, Audio Output, and the macOS Features you changed) to a
JSON file and import it on another Mac. Importing replaces the current settings after asking.

### Also
- Launch at login, automatic update check from GitHub Releases
- Compact menu bar menu: counts per section, click to open that page
- Links to this repository and to sponsorship from the menu

## Install

Download `Keysy.dmg` from [Releases](https://github.com/jojonki/Keysy/releases), drag Keysy to Applications,
then grant **Accessibility** permission when prompted
(System Settings → Privacy & Security → Accessibility). Custom Shortcuts, Window Layouts, and Audio Output need it;
macOS Features don't.

## Build

```sh
./build.sh                            # builds build/Keysy.app, .zip and .dmg
VERSION=0.1.0 ./build.sh              # set the version
NOTARY_PROFILE=<profile> ./build.sh   # also notarize
```

The app icon is generated from `Resources/icon.png`.
Releases: `./release.sh X.Y.Z` (Developer ID signed + notarized). See [RELEASING.md](RELEASING.md).

## Support

If Keysy is useful to you, please consider [sponsoring me on GitHub](https://github.com/sponsors/jojonki) ♥
You can also reach it from the menu bar: **Support the Developer ♥**.

Bug reports and feature requests are welcome in [Issues](https://github.com/jojonki/Keysy/issues).

## License

[MIT](LICENSE) © Junki Ohmura
