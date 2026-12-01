---
name: godot-game-ui-designer
description: "Design premium Godot 4 game UI with Control nodes: HUDs, menus, overlays, pause/win/lose screens, settings, icon controls, touch UI, Theme and StyleBox styling, containers, anchors, stretch and safe-area handling, text fit, focus/gamepad navigation, and UI/world cohesion. Use for HUD and overlay layout or styling; not for 3D scene rendering, shaders, or VFX (godot-aaa-graphics-builder, godot-aaa-vfx-builder)."
---

# Godot Game UI Designer

Make game UI intentional, readable, responsive, and specific to the genre.

Resolve `<this-skill-dir>` from the actual loaded skill file; resolve sibling skills beside it before runner-discovered alternatives.

Preserve the user's requested scope and style. For a narrow HUD fix, retain the existing design and check the changed state and target viewports. For a complete UI pass, use the full workflow below. Mobile input is required when mobile is a target, not because a desktop-only game has UI.

## Reference

`references/ui-patterns.md` — hierarchy and required states, HUD zones, menus, Control/Theme construction, touch controls, responsive constraints, gamepad focus, style cohesion, and state wiring. Read it before designing HUDs, menus, overlays, touch controls, or responsive layout.

Load `godot-image-generator` when logos, icons, GUI art, faction marks, menu backgrounds, or 2D HUD assets would raise the quality. `godot-3d-generator` only for genuine 3D menu objects and diegetic props, not flat HUD elements.

## Workflow

1. Capture desktop and mobile screenshots of what exists (`godot-qa-release/scripts/run_godot_evidence.py`).
2. Inventory the UI states: gameplay, pause, settings, fail and retry, win or milestone, loading, touch controls.
3. Set the hierarchy: survival and status, then objective, then feedback, then flavor.
4. Replace utility stat cards with authored clusters, meters (`TextureProgressBar`), badges, icons, alerts, and modal states; put the look in one `Theme` resource rather than per-node overrides.
5. Use containers, anchors, stable minimum sizes, safe-area margins, text-fit constraints, and hover/pressed/focus/disabled states.
6. Wire UI to game state through signals or a single read-only state object rather than duplicating game rules inside UI scripts.
7. Check text fit and overlap with the longest likely values (and longer translations), safe areas, touch targets, gamepad focus order, and real state changes on both viewports.

## What goes wrong

A generic dashboard of stat cards · UI covering the player, threats, or the next decision · text that shifts and clips on mobile · decorative panels that reduce readability · touch controls that look right but emit no input actions · `Control`s with the default Stop mouse filter swallowing gameplay input · menus that cannot be operated with a gamepad or keyboard · fonts that are too small after stretch scaling.

## Report

UI intent and states covered, files changed, target-viewport screenshots, text-fit and overlap findings, safe-area, touch-target, and focus-navigation evidence where applicable, and remaining risks. Feed these results into the lead's consolidated pass rather than rerunning unchanged game-wide checks.
