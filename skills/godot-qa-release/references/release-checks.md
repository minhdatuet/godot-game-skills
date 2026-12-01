# Release Checks

What to check beyond the QA pass in this skill's `SKILL.md`, and the traps that repeatedly ship broken games.

Apply the full list for a release or a complete game. For a narrow change select the affected behavior and shared risks, and reuse the lead's checks from the same code/asset revision. Mobile checks apply when mobile is a supported target. Changes to animated models need the motion pass in `visual-test-harness.md`.

## Mobile

- Touch controls emit input actions, not just visual press states.
- Touch release, focus loss (`NOTIFICATION_APPLICATION_FOCUS_OUT`), and scene exit cannot leave an action stuck pressed.
- Safe areas respected (`DisplayServer.get_display_safe_area()`); touch targets about 44 dp and separated.
- Orientation (`display/window/handheld/orientation`) matches the design; resize and rotation preserve camera framing and HUD.
- Stretch mode and aspect (`canvas_items` + `expand`) tested at phone and tablet ratios.
- Renderer: Mobile (Vulkan) or Compatibility chosen on purpose; glow, SDFGI, volumetric fog, and heavy SSR/SSAO cost real frame time on phones.
- Frame time acceptable on a real device; headless/desktop numbers do not predict a phone.
- Desktop input still works unless it was intentionally removed.

## Exporting

- Export templates for the exact editor version are installed; presets exist in `export_presets.cfg` (commit it, keep keystores and passwords out via `export_credentials.cfg`, which stays untracked).
- Command-line export: `godot --headless --path . --export-release "Linux" build/game.x86_64` (`--export-debug` for a debug build, `--export-pack` for a PCK). Check the process printed no errors and the file exists and has plausible size.
- The exported artifact, not the editor run, is what gets tested. Resources not referenced by scenes (loaded by string path) are dropped unless the preset's include filter lists them (`*.json, data/*`); dynamic `load("res://...")` of missing files is a classic export-only crash.
- Debug UI, F3 overlay, `OS.is_debug_build()` branches, `TestHooks` autoplay, and evidence arguments must not affect the player build. `OS.has_feature("template")`/`"editor"` distinguish exported from editor runs.
- Application name, version, icon, and window settings are set in Project Settings, not left as "Godot Game".
- No API keys in `project.godot`, scripts, `.tres`, or exported PCKs. Generation keys live only in the agent's shell.

## Web export

- Web builds require the Compatibility renderer (Forward+/Mobile are not available on web). Verify visuals under it: glow, fog volumes, SDFGI, SSR, and some depth-texture shaders behave differently or not at all.
- Serve over HTTP(S), not `file://`. The `.wasm`/`.pck` need correct MIME types; threaded builds need cross-origin isolation headers (`Cross-Origin-Opener-Policy: same-origin`, `Cross-Origin-Embedder-Policy: require-corp`), and single-threaded builds avoid that requirement at a performance cost. Test on the real host.
- Audio starts only after a user gesture; test first-input behavior in the browser.
- Check download size (`.wasm` + `.pck`), compress with the host's gzip/brotli, and trim unused assets and large audio.
- Test in at least Chromium and Firefox, plus mobile Safari if targeted.

## Android / iOS

- Export keystore, package name, min/target SDK, and permissions reviewed; gradle build enabled only when needed. Test an installed build, not just the editor remote debug.
- Touch controls, safe area, back button, pause on app focus loss, and audio focus behave on device.
- Thermal throttling: run five minutes of active play before trusting a frame time.

## Performance evidence

When draw calls, asset counts, shaders, shadows, or glow changed: `Performance` monitors (draw calls, primitives, objects, texture and video memory), FPS or frame time, resolution scale (`Viewport.scaling_3d_scale`/`scaling_3d_mode`), MSAA and shadow settings; physics engine, tick rate, body counts, and active islands when physics changed. Measure during active gameplay, not the idle view, on the exported build when user-facing performance is the claim, and compare before/after when performance work was the request. Software renderers (the capture runner flags them) make frame times meaningless.

## Traps

These are the failures that actually reach players:

- Editor run tested, export shipped untested (missing resources, wrong feature tags, wrong renderer).
- Debug UI or test hooks visible or active in the player build.
- Mobile UI passes a screenshot but the controls do not work.
- `Engine.time_scale` left at a hitstop value, or the tree left paused, after a scene change.
- Physics looks right on screen while layers/masks, sensors, or restart cleanup were never exercised.
- Screenshots are title or idle views rather than active play.
- A capture was labeled with a requested state that its hook never applied, or old reports were reused as current-run evidence.
- A shader that compiles in Forward+ fails or renders black in Compatibility or on a mobile GPU.
- A premium claim with no scorecard and no rendering diagnostics.
- A generation API key or a temporary provider URL left in the project.
