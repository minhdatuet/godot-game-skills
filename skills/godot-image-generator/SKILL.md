---
name: godot-image-generator
description: "Generate and edit 2D image assets for Godot 4 games with Google's Gemini image API: concept sheets, image-to-3D inputs, texture and material references, sky and background plates, decals, logos, icons, GUI art, title and menu art, sprites, and marketing stills. Use for 2D asset creation or image editing; not for runtime procedural VFX noise/flowmaps (godot-aaa-vfx-builder) or 3D mesh generation (godot-3d-generator)."
---

# Godot Image Generator

The 2D layer for Godot games: concepts, textures, decals, UI art, sprites, and the source images that feed `godot-3d-generator` for image-to-3D.

Resolve `<this-skill-dir>` from the actual loaded skill file. Resolve sibling skills beside it first, then use the runner's discovered paths. Do not mix installed versions or assume a particular home directory.

## When to use

- Image-to-3D references: characters, creatures, buildings, ships, cars, weapons, props, pickups, terrain modules.
- Texture and material references: terrain, road, rock, sand, metal, sci-fi panels, trim sheets, decals, hazard labels, signs.
- Environment plates: skies (panoramas for `PanoramaSkyMaterial`), backdrops, city horizons, nebulas, menu backgrounds, parallax layers.
- UI art: logos, faction marks, icons, item cards, ability badges, cockpit decals, GUI panels (`StyleBoxTexture`), title art.
- 2D game art: sprites, tilesets, parallax layers for `Sprite2D`/`TileMapLayer` games (keep style and palette consistent with repeated `--input-image` references).
- Editing an existing image: style variants, cleanup, palette alignment, concept refinement.

For premium graphics work with generation in scope, generate the high-value 2D surfaces rather than defaulting to hand-built StyleBoxes and flat colors. Respect explicitly procedural art and external-service restrictions. Choose assets from the game's design, not a fixed quota of logos, skies, or icons.

## API key

The script reads `--api-key` or `GEMINI_API_KEY`. Keys never go in skill files, game code, `project.godot`, or reports.

```bash
uv run <this-skill-dir>/scripts/generate_image.py probe             # GEMINI_API_KEY=SET|MISSING
uv run <this-skill-dir>/scripts/generate_image.py probe --validate  # verifies key + model access (no image credits)
```

Keys defined only in a shell profile can be absent from the process env. If the plain probe unexpectedly prints MISSING, use `godot-game-director/scripts/probe_asset_credentials.sh`, which sources the profile and probes all three providers.

## Models and Aspect Ratios

> **Preview retirement:** `gemini-3-pro-image-preview` and `gemini-3.1-flash-image-preview` were shut down on June 25, 2026. Use the stable GA models below.

| Model (`--model`) | Best for | Resolutions (`--resolution`) |
| --- | --- | --- |
| `gemini-3-pro-image` *(default)* | Hero concepts, crisp UI/title typography, complex image-to-3D inputs, multi-turn edits | `1K`, `2K` *(default)*, `4K` |
| `gemini-3.1-flash-image` | Fast production textures, skies, multi-reference asset consistency, wide banners/trim sheets (`1:4`, `4:1`, `1:8`, `8:1`) | `512px`, `1K`, `2K`, `4K` |
| `gemini-3.1-flash-lite-image` | Rapid low-cost draft icons and concept exploration | `512px`, `1K`, `2K` |

Recommended `--aspect-ratio` by asset role: `1:1` for textures, decals, icons, and single-prop 3D inputs · `3:4` for full-body T-pose character sheets · `16:9` or `21:9` for skies, horizon plates, and menu backgrounds (`2:1` equirectangular skies are not guaranteed — verify the seam and pole distortion before using one as a panorama) · `4:1` (with `gemini-3.1-flash-image`) for trim sheets and HUD banners.

## Commands

Run from the Godot project so output lands in it (under `assets/`, i.e. `res://assets/...`):

```bash
uv run <this-skill-dir>/scripts/generate_image.py \
  --prompt "your image description" --filename assets/concepts/output.png \
  --aspect-ratio 1:1 --resolution 2K

uv run <this-skill-dir>/scripts/generate_image.py \
  --model gemini-3.1-flash-image --aspect-ratio 16:9 --resolution 2K \
  --prompt "wide twilight cyberpunk skyline backdrop plate, readable horizon, no foreground subject" \
  --filename assets/textures/sky-backdrop.png

# Edit or enforce multi-reference consistency (repeat --input-image for multiple references):
uv run <this-skill-dir>/scripts/generate_image.py \
  --input-image assets/concepts/ship.png \
  --prompt "battle-worn red racing livery with clearer material zones" \
  --filename assets/concepts/ship-red-livery.png --resolution 2K
```

Resolution: `512px` (Flash) / `1K` for quick concepts, icons, and drafts · `2K` (default) for production references, image-to-3D, textures, backgrounds, UI panels · `4K` for hero splash art, high-detail texture references, and large sky plates.

## Prompt patterns

Image-to-3D reference:
> Create a clean 3D-generation reference image of [asset]. Centered single object, full object visible, plain light background, readable silhouette, clear material zones, game-ready [genre/style], no motion blur, no cropped parts, no text.

Riggable character or creature:
> Create a full-body [T-pose / A-pose / side-view creature] reference for 3D rigging: [details]. Symmetric stance, visible hands/feet/limbs, plain background, readable costume and anatomy layers, no weapon fused to hands.

Texture or material:
> Create a seamless game texture reference for [surface]. Orthographic top-down, PBR-friendly albedo, clear material variation, no perspective, no baked strong shadows, [style details].

Logo, icon, or UI art:
> Create a crisp game UI [logo/icon/badge/panel] for [faction/item/ability]. Transparent-friendly silhouette, high contrast at small size, [genre styling], no tiny unreadable text.

Sky or background:
> Create a wide game background plate of [environment]. Layered depth, readable horizon, [time/weather/style], suitable behind a real-time Godot scene, no foreground subject.

2D sprite sheet:
> Create a [style] sprite sheet of [character/props]: [N] frames of [animation] on a plain flat background, consistent proportions and lighting, evenly spaced grid, no overlap, no text.

## Integration

Save concepts and image-to-3D sources under `assets/concepts/`; textures, decals, icons, and GUI sources under `assets/textures/`, `assets/decals/`, or `assets/ui/`. Hand image-to-3D sources to `godot-3d-generator` by path.

Let Godot's importer do the conversion deliberately, per file in the Import dock (or a `.import` preset): **Lossless/PNG** where alpha and crispness matter (UI, icons, decals), **VRAM Compressed** with mipmaps for 3D textures and large opaque art, **Detect 3D** on textures used in both, **Mipmaps off** for UI/pixel art, **Filter nearest** for pixel art, and a normal-map flag for normal maps. Panels become `StyleBoxTexture` with nine-patch margins; icons become `TextureRect`/`TextureButton`; seamless textures set `Repeat` on the material (`uv1_scale` or triplanar); sky plates become `PanoramaSkyMaterial` panoramas. Remove an opaque generated background to alpha in an image tool before importing icons, or ask for a transparent-friendly silhouette and verify.

The API is a tooling step — never called from game code. Run `godot --headless --path . --import` after adding files so imports exist before scripts reference them.

Inspect the image before spending on image-to-3D or dependent variants. Check how runtime images look in the game, not just that the file was written. Preserve useful existing images when the user changes requirements, and update the project note instead of regenerating everything.

## Recovery

For coordinated games use `godot-game-director/references/asset-recovery.md`. Missing credentials or exhausted credits permit an honest local alternative; a transient error does not. Distinguish invalid input and authentication from service failures. Do not blindly retry an uncertain paid generation: preserve existing files and reconcile the provider result first. This command has no Tripo-style task resume interface. Continue independent game work while only the dependent image work is blocked.

## Report

Prompt and purpose, output path, resolution, whether it was used directly, edited further, or handed to `godot-3d-generator`, import settings applied in Godot, and any remaining work such as compression, nine-patch margins, alpha cleanup, or atlas packing.
