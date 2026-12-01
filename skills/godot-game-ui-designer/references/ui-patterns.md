# Game UI Patterns (Godot 4 Control nodes)

Build the game interface, not an app form.

## Hierarchy and states

Order: survival/status → objective/progress → immediate feedback → flavor. Reach for meters, icons, reticles, badges, alert strips, cooldown rings, inventory slots, minimaps, diegetic labels, and compact clusters before generic stat cards. UI stays outside the play path and clear of threats, pickups, the player, and the next decision, and it carries the world's art direction through material cues, color roles, icon shapes, and motion.

Inventory the states before designing: gameplay HUD, pause/resume, settings (audio/accessibility/controls) when useful, fail/retry, win or milestone, loading/empty/error when assets load async, touch controls when mobile is in scope, and debug UI gated separately. A premium game has more than one HUD state.

Where an icon, affordance, or direct interaction can carry the meaning, use it instead of text explaining an obvious control.

## Building blocks

- **Layers**: HUD on a `CanvasLayer` (`layer` 10), touch controls above it (11), modals above that (20+), full-screen post above all. Each `CanvasLayer` is independent of the 3D camera and of `Control` parent transforms.
- **Layout**: `MarginContainer`, `HBoxContainer`/`VBoxContainer`, `GridContainer`, `CenterContainer`, `PanelContainer`, `ScrollContainer`, and anchors presets (`set_anchors_preset`). Containers size children; avoid manual `position` except for floating widgets (touch sticks, world-space markers).
- **Theme**: one `Theme` resource (`.tres`) assigned to the root control or `ProjectSettings → GUI → Theme → Custom`. Define fonts, font sizes, `StyleBoxFlat` for `panel`/`normal`/`hover`/`pressed`/`focus`/`disabled`, and theme variations for `HudChip`, `PrimaryButton`, `DangerLabel`. Per-node `add_theme_*_override` is for one-offs only.
- **Meters and gauges**: `TextureProgressBar` (radial fill for cooldown rings, `fill_mode`), `ProgressBar` with a styled `fill`, or a `ShaderMaterial` on a `ColorRect` for anything with glow. Animate values with `Tween`, not per-frame `value =` jumps.
- **Rich text**: `RichTextLabel` with BBCode for inline icons and color; set `fit_content = true` and `autowrap_mode` deliberately. Use `Label` with a fixed `custom_minimum_size` for changing numbers.
- **World-attached UI**: project with `Camera3D.unproject_position(world_pos)` and hide when `is_position_behind`; clamp to the viewport edge for off-screen threat indicators. Or use `Label3D`/`Sprite3D` for diegetic labels (billboard, fixed size, `no_depth_test` for markers).

## HUD composition

Zones: top-left for objective, wave, distance, timer, route · top-right for score, currency, combo, inventory, pause · bottom corners for touch movement and action controls · center-top or near-player for short event banners, combos, warnings · near-world for diegetic prompts, target markers, offscreen indicators.

- Fixed-width numeric containers for score, timer, ammo, speed, health, best — values that change width shift layout mid-play (`custom_minimum_size`, right-aligned numerals).
- Icons plus short labels for unfamiliar resources; meter fills for quantities read at a glance.
- Consistent alert colors across danger, reward, shield, boost, objective, disabled (the same named colors the material kit uses).
- Brief state animation: count-up, meter fill, pulse, slide, snap, ring cooldown (`Tween` or `AnimationPlayer`).
- Never stack multiple large banners over the play path.

## Menus and overlays

Primary action first (resume, retry, continue, next), then secondary (settings, quit, restart, level select). Restrained panels with meaningful geometry, borders, ticks, glow accents, and material cues — not nested panels or a marketing hero layout inside a game. Icon buttons for pause, sound, restart, fullscreen, settings. Focus, hover, pressed, and disabled states on everything interactive. Debug panels sit behind `OS.is_debug_build()` or a dev flag.

**Pause**: set `get_tree().paused = true` and give the pause menu `process_mode = PROCESS_MODE_ALWAYS`; restore `Engine.time_scale` and unpause on resume. **Gamepad/keyboard focus**: call `grab_focus()` on the first button when a menu opens, set `focus_neighbor_*` where automatic order is wrong, make the focus style visible (a `focus` StyleBox), and handle `ui_cancel` to back out. Keep `ui_*` actions mapped; they power built-in navigation.

## Touch controls

- Drive input **actions** (`Input.action_press/release(name, strength)`), identical to keyboard and gamepad (see the scaffold's `touch_controls.gd`). Never fork gameplay logic for touch.
- Handle `InputEventScreenTouch` press/release and `InputEventScreenDrag` by `index`; release everything on touch-up, `NOTIFICATION_APPLICATION_FOCUS_OUT`, `NOTIFICATION_WM_WINDOW_FOCUS_OUT`, and `_exit_tree` — a missed release leaves an action stuck.
- Safe-area insets (`DisplayServer.get_display_safe_area()` converted to logical units); touch targets around 44 dp (about 100 px at a 1280-wide design); adjacent controls separated enough to prevent mispresses.
- Floating sticks anchor where the thumb lands; fixed buttons stay in the corners; neither covers the HUD warnings or the play path.
- Desktop testing: `input_devices/pointing/emulate_touch_from_mouse=true` turns clicks into touches.

## Responsive constraints

- Stretch: `display/window/stretch/mode = canvas_items`, `aspect = expand` for UI that adapts to any ratio (layout width grows; anchors and containers keep edges pinned). `keep_height`/`keep` for fixed-composition games. Set a sensible base size (1280×720 landscape or 720×1280 portrait) and test other ratios.
- Orientation (`display/window/handheld/orientation`) must match the design; portrait games need a portrait base size or a separate portrait layout.
- Stable dimensions from containers, minimum sizes, and fixed icon slots; do not scale text purely with viewport size. Check desktop, laptop, narrow tablet, and phone, using the longest likely values — high score, long labels, multi-digit timers, localized strings (German and Russian run ~30% longer).
- `Control.clip_text`/`autowrap_mode`/`text_overrun_behavior` decide overflow; nothing may clip, overlap, shrink unreadably, or shift as values change; menus stay reachable on every viewport.
- Content scale factor (`Window.content_scale_factor`) lets players scale UI; keep 16 px as the smallest body size at the base resolution.

## Style and cohesion

Match the genre: arcade racers need speed and status readability, fighters need health/round/impact hierarchy, exploration needs inventory and objective clarity. A limited status palette over neutral surfaces. Connect UI motifs to world decals, faction marks, vehicle panels, pickups, and hazards. One-note purple/blue gradient UI needs a reason from the game world. Unless the art direction calls for them, also avoid web-page defaults, which read as generic in a game: cream or off-white cards, italic accent words in titles, numbered "01/02/03" section labels, monospace text labels (tabular numerals for changing values are still right), pill-shaped buttons, and the stock grey Godot theme. After the first pass, check which defaults crept in and replace them with motifs from the world.

## Generated 2D assets

`godot-image-generator` covers what hand-built StyleBoxes and icons cannot: faction logos, team crests, title marks; pickup/ability/weapon/inventory/achievement/objective icons; hazard signs, decals, lane glyphs, cockpit labels, item badges; menu, loading, and background plates; GUI material references such as glass panels, metal frames, holographic strips, parchment, tactical screens. Import as `Texture2D`, use `StyleBoxTexture` with nine-patch margins for panels, and `TextureRect` (`expand_mode`, `stretch_mode`) for icons.

`godot-3d-generator` is for UI that needs a real 3D object — rotating character preview (`SubViewportContainer` + `SubViewport` with its own `Camera3D`, `own_world_3d = true`, transparent background), vehicle garage, weapon inspect, trophy, diorama, diegetic menu prop.

## State wiring

UI reads from a single source of truth and dispatches intents rather than mutating simulation internals: the game emits signals (`score_changed`, `health_changed`, `run_failed`) or exposes a read-only state; the UI connects in `_ready` and disconnects on free. It updates on pause, restart, resize, orientation, mute, fail/win, score, health, boost, combo, inventory, and accessibility changes — with no stale values after a restart. Never read gameplay nodes by long `$Path` strings from UI scripts; pass references or use unique-name nodes.

## Godot-specific traps

- `Control` nodes default to `MOUSE_FILTER_STOP`: a full-rect wrapper swallows clicks and touches meant for the game. Set decorative/container controls to `MOUSE_FILTER_IGNORE` and let only buttons stop or pass.
- `theme_override` constants on `MarginContainer` (`margin_left`…) are the way to set margins; setting `offset_*` on a container child is overwritten by the container.
- Containers resize children on the next frame: reading `size` in `_ready` returns 0. Use `await get_tree().process_frame` or `resized`/`size_changed` signals for pivot offsets and centering.
- Animating `scale` on a container child fights the container; wrap the widget in a plain `Control` or animate `custom_minimum_size`/shader parameters.
- `Label` text changes of different widths shift siblings in an `HBoxContainer`; reserve width with `custom_minimum_size`.
- Fonts: import dynamic fonts with MSDF for crisp scaling across resolutions; enable `antialiasing`/hinting deliberately; bundle fonts that cover the supported scripts (the default font lacks CJK and many symbols — use a font fallback list).
- Pixel-art UI needs `texture_filter = nearest` and an integer-scale stretch mode, or it blurs.
- UI that runs while paused needs `process_mode = PROCESS_MODE_ALWAYS` (on the node and its scripted children).

## Recurring failures

Generic stat-card HUD · nested panels and oversized decorative frames · UI covering threats, pickups, player, or the next decision · full-screen containers eating input · text explaining controls that should have been designed as affordances · ignored safe areas · touch controls that look right but emit nothing · layout shifting as values change · debug UI shipped as player UI · menus unreachable by gamepad.
