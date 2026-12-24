# tinyNotch Development Plan (Lean MVP)

## Goal
Ship an ultra-lean, zero-dependency macOS notch decoration app: a cute pixel-art cat (`Mochi`) living inside a ~38pt pure-black `#000000` extension seamlessly attached to the physical MacBook notch.

## MVP Scope
### Included
- Seamless `#000000` ~38pt single-side extension (default right; switchable via `TINYNOTCH_SIDE=left|right`) with concave top-outer shoulder fillets hugging the bezel.
- Cute 20×20 pixel-art cat (`Mochi`) rendered from `spritesheet.png` + `pet.json` using nearest-neighbor interpolation.
- Interactions:
  - **Petting**: hovering/gliding cursor over the cat wakes it and triggers happy reaction (smiling eyes, rosy cheeks, tiny pixel heart).
  - **Occasional Mouse Gaze**: while awake and cursor moves within a calm radius around/below the notch, eyes subtly track direction (`left`, `downLeft`, `down`, `downRight`, `right`, `center`).
  - **Auto-Sleep**: after ~25s of calm inactivity, cat closes eyes and sleeps gently at low FPS. Distant cursor motion does NOT wake it.
- Multi-display & sleep/wake recovery: prefer built-in notched screen; fallback to a centered top floating pure-black capsule when no physical notch is present (e.g., clamshell / external display).
- Clean internal seams (decoupled `TinyNotchCore`, external skin loader path, minimal zero-UI `NotchPlugin` protocol).

### Explicitly Out of Scope (MVP)
- Mood meter / stats
- Menu bar tray icon (`MenuBarExtra`)
- Expanded interaction card / feed buttons / settings popover
- Third-party dependencies (`DynamicNotchKit`, etc.)

## Milestones
- **M0 — SwiftPM Scaffold & Verify Harness**: `Package.swift`, `scripts/bundle-app.sh`, `scripts/stop.sh`, `scripts/verify.sh`, minimal `--self-check`.
- **M1 — `TinyNotchCore` Domain Layer + Swift Testing Suite**: `NotchGeometry`, `PetStateMachine`, `SkinManifest` / `SkinLoader`, minimal `NotchPlugin` protocol, full unit test coverage.
- **M2 — `Mochi` Pixel Skin & Sprite Renderer**: pure-stdlib `scripts/generate-default-skin.py` generating `spritesheet.png` + `pet.json`, lazy-cached `SpriteSheetCache`, nearest-neighbor `PetSpriteView`.
- **M3 — Native `NotchHost` & Mouse Interactions**: `NotchPanel`, `NotchShape`, `PetTrackingOverlay`, `NotchRootView`, `NotchWindowController`, full `--self-check` JSON report, live verification.
- **Review Pass**: independent read-only audit, fixes, final `./scripts/verify.sh` check, user on-device visual verification.

## Deferred Phases
- **Phase 2**: desktop roaming overlay (drag cat out of notch), user-facing skin picker / GIF import.
- **Phase 3**: concrete plugins (Pomodoro, AI coding status, music), optional Rive renderer, Developer ID notarization & Sparkle auto-update.
