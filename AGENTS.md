# tinyNotch — Agent Guidelines

## Product Soul
`tinyNotch` is pure **MacBook notch decoration (`刘海装修`)**: a tiny, cute pixel-art cat (`Mochi`) living seamlessly inside a ~38pt pure-black extension growing out of the physical MacBook notch.
- Aesthetic: cute pixel art (`可爱像素萌系`), cozy, quiet delight.
- Philosophy: decorate the ugly notch without getting in the way. When you glide the mouse over the cat to pet it, it smiles and perks up; when awake and you move nearby, it subtly glances toward your cursor; after a calm stretch, it curls up and sleeps.

## Anti-Bloat & UI Guardrails
- **Never** add unrequested UI, settings switches, popovers, tray icons, stats, or copy without explicit user confirmation.
- Explicitly cut from MVP (do NOT add):
  - Mood meter / stats (`心情值`)
  - Menu bar tray icon (`MenuBarExtra`)
  - Always-visible expanded interaction card / feed buttons / settings popover
  - Global `ignoresMouseEvents = true`
  - Unactivated `.contextMenu` that flashes/dismisses without temporary app activation
- Approved hidden native menu exception (v0.1.2+):
  - Invisible-by-default **Right-Click or `Option + Left-Click`** true macOS native `NSMenu` (with SF Symbols, temporary `NSApp.activate()`, and automatic focus restoration to the previous foreground app) containing only: Side (`刘海左侧`/`刘海右侧`), Skins submenu (`皮肤` + `打开皮肤目录…`), Launch at Login (`SMAppService`), and Quit.

## Rejected Approaches (Do Not Re-Propose)
- Rust / Tauri / pure Rust GUI (high friction with macOS `NSPanel`, notch geometry, and fullscreen Space behavior)
- `DynamicNotchKit` dependency (we own our lightweight ~200-line native AppKit `NotchHost` with zero external dependencies)
- Requiring `Xcode.app` / `.xcodeproj` (use pure SwiftPM + `scripts/bundle-app.sh`)
- App Store App Sandbox (non-sandboxed local/GitHub distribution to keep future plugins unobstructed)

## Toolchain & Verification
- Environment: Apple Silicon macOS with **Swift 6.4 Command Line Tools** (no `Xcode.app`).
- Testing: **`XCTest` is NOT available** in Command Line Tools. Always use **Swift Testing** (`import Testing`, `@Suite`, `@Test`, `#expect`).
- Every milestone MUST pass `./scripts/verify.sh` before committing:
  1. Swift Testing unit tests (`TinyNotchCoreTests`)
  2. `scripts/bundle-app.sh` producing ad-hoc signed `build/TinyNotch.app` with `LSUIElement = true` and `TinyNotch_TinyNotchApp.bundle`
  3. `build/TinyNotch.app/Contents/MacOS/TinyNotchApp --self-check` returning exit code `0` and valid JSON

## Collaboration & Git Hygiene
- When the user says "看看 / 分析 / 聊聊", only read and analyze — do not edit files.
- Keep commits small, atomic, and milestone-scoped. Include `What`, `Verified`, and `Rollback` sections in commit messages.
- Every bug reported by the user should get a regression test (unit test or `--self-check` check) when feasible.
- Debugging stop-loss: after 2 failed bugfix attempts, add structured logs to inspect real runtime state before editing again; after 3 failed attempts, stop and escalate / reset context.
- Code review: decouple implementation from review (max 2–3 rounds; subsequent rounds inspect only new diffs).
