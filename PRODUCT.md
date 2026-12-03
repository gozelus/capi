# Product Context: Capi

## Positioning
Capi is an open-source, pure native macOS launcher and clipboard history manager built in Swift (AppKit + SwiftUI) with zero third-party dependencies, zero accounts, zero upsell banners, and zero telemetry.

## Problem It Solves
Modern macOS launchers have drifted toward noisy SaaS platforms: upgrade prompts hijacking the default Return key, persistent walkthrough banners, forced AI entry points, and heavy memory footprints. Capi returns to the essence of a daily keyboard instrument: open an app or recover a copied item in under two keystrokes.

## Core Scope (v1 MVP)
1. **App Launcher**
   - Instant fuzzy, acronym, and Chinese Pinyin / Pinyin-initial search (`wx` / `weixin` / `微信` -> WeChat; `vsc` -> Visual Studio Code).
   - Frequency + recency (Frecency) ranking with zero ad slots or pinned promotional rows.
   - Running-app status indicators and contextual keyboard actions (`⌘K`: Open, Reveal in Finder, Copy Path, Quit / Force Quit).
2. **Clipboard History**
   - Automatic background capture for plain text, URLs, hex/RGB colors, images (PNG/TIFF), and copied file paths.
   - Privacy-first filtering: ignores concealed/transient pasteboard types (1Password, Apple Passwords, Bitwarden, Keychain) and user-excluded apps.
   - Split-pane search & rich preview with pinning (`⌘P`), deduplication, and one-keystroke paste back into the previously active app (`↵`) or copy-only (`⌘↵`).
3. **Configurable Global Hotkeys**
   - Never hardcode shortcuts: users can freely record, rebind, or disable global triggers in Settings with live UI keycap updates.
   - Native support for **modifier double-tap** (default `⌘⌘` Double Command for Launcher, using bare-tap duration + `CGEventSource` key-down guard so `⌘C`/`⌘V` chords never misfire) alongside **standard key chords** (default `⇧⌘V` for Clipboard History via Carbon `RegisterEventHotKey`).

## Non-Goals (v1)
- No third-party plugin/extension runtime.
- No cloud sync, accounts, AI chat sidebar, or promotional banners.
- macOS-only (Swift 6, macOS 14+ baseline with native macOS 26 Liquid Glass enhancement).

## Surface Mode
**Operate** — Every pixel serves speed, scanability, keyboard muscle memory, and calm visual restraint across 100+ daily invocations.
