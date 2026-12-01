# Godot Integration

Use this after `godot-3d-generator` generates or post-processes a model.

## Preferred outputs

- Godot runtime: **GLB (glTF 2.0) with PBR** first. Godot imports `.glb`/`.gltf` natively and keeps materials, skins, animations, and cameras.
- FBX: Godot 4.3+ imports FBX through the built-in FBX2glTF-based importer (needs the FBX2glTF binary path in Editor Settings) — prefer GLB conversion up front (`postprocess --type conversion --format GLB`) to avoid the dependency.
- OBJ for static meshes only; no materials worth keeping. STL/3MF are print formats, USDZ is Apple AR — none are game runtime.

## Import

1. Save into the project: `assets/models/<name>/<name>.glb` (keep `res://` casing exact; exported Linux/Android/Web builds are case-sensitive).
2. Run `godot --headless --path <project> --import` (or focus the editor) so `.import` files and `.godot/imported/` are created before any script `load()`s it.
3. Instance it: `var scene := load("res://assets/models/hero/hero.glb") as PackedScene` → `scene.instantiate()` gives a `Node3D` root containing `MeshInstance3D`s, a `Skeleton3D` when rigged, and an `AnimationPlayer` when clips exist. Wrap it in a game-owned scene (`Hero.tscn`) instead of editing the `.glb` import (changes are lost on reimport) — use **New Inherited Scene** for per-asset tweaks.

Import dock → Advanced Import Settings worth setting deliberately: root type (`Node3D`/`CharacterBody3D`) and name · `Meshes → Ensure Tangents` (normal maps) · `Generate LODs`, `Create Shadow Meshes`, `Light Baking`/`Lightmap Texel Size` when baking · per-animation `Import`, loop mode, and trimming · `Extract Materials` / `Extract Meshes` to `.tres` when you want to edit them · skeleton `Retarget → Bone Map` (humanoid) when sharing animation libraries.

## Scale, axes, pivot

- Godot: 1 unit = 1 meter, **-Z forward, +Y up**. glTF is already Y-up/+Z-forward-facing models; check that the model faces -Z in Godot (rotate the wrapper, not the mesh, if not). Tripo `--pivot-to-center-bottom` puts the pivot at the feet, which is what a `CharacterBody3D` wants; `export_orientation` and `scale_factor` on `convert` can fix a model at the source.
- Normalize size in the wrapper scene (`Visual` node scale) rather than the root body, and **never scale a `CollisionShape3D`/physics body non-uniformly** — size the shape resource.
- Measure: `AABB aabb = mesh_instance.get_aabb()` in a diagnostic script; expect humanoids ~1.7–1.9 m high.

## Materials

glTF PBR imports as `StandardMaterial3D`. Check: albedo sRGB, roughness/metallic packed channels (glTF ORM) mapped correctly, normal map flagged and tangents present, emission strength, alpha mode (opaque vs blend vs mask → `transparency` mode; blended hero materials sort badly, prefer alpha scissor/hash), double-sided (`cull_mode`), and **vertex colors**: a `COLOR_0` attribute holding a weight mask makes `vertex_color_use_as_albedo` darken the mesh — turn it off in the material if the model renders black in places. Evaluate under the game's own `WorldEnvironment` and lights, not the preview.

Per-instance variation (hit flash, tint): `set_instance_shader_parameter` with an `instance uniform` shader, or `material_override = mat.duplicate()` — never edit the imported material shared by every instance.

## Collision proxies

Keep the visual mesh visual-only. Add a primitive `CollisionShape3D` (capsule for characters, box/sphere/convex for props) matched to the gameplay footprint, a `Area3D` hurtbox/hitbox set per body part when combat needs it, and trimesh (`ConcavePolygonShape3D`) only for static environment pieces. `MeshInstance3D → Create Convex Collision Sibling` is a quick start for props; generate it from a decimated copy for dense meshes.

## Skeleton and animation

- Rigged GLB imports a `Skeleton3D` and an `AnimationPlayer` with one `Animation` per clip. A batched Tripo retarget returns clips named `NlaTrack`, `NlaTrack.001`, … in request order: map by index against the order you requested, rename them in the Advanced Import dialog (or a one-time script that creates an `AnimationLibrary`), then select by your own names (`idle`, `walk`, `run`, `jump`).
- Log `animation.get_track_count()` per clip after import. A healthy humanoid clip drives dozens of bone tracks; a handful of tracks means the auto-rig was degenerate — fix the rig, not the runtime.
- Build an `AnimationTree` with a state machine/blend space (`idle`/`walk`/`run` on a speed blend, one-shot `jump`/`attack`) and drive it with `animation_tree.set("parameters/locomotion/blend_position", speed)`; call `animation_tree.active = true`. Loop modes must be set on the import (`Loop Mode: Linear`) for locomotion clips.
- Do NOT strip twist-bone tracks on legacy v1.0 rigs: the limb mesh is skinned to them and removing the tracks collapses limbs.
- **Root motion**: never retarget with `animate_in_place=true` (see `api-notes.md`). Keep root motion baked, then either (a) use Godot's root-motion track (`AnimationTree.root_motion_track = NodePath("Skeleton3D:Root")`, consume `get_root_motion_position()` in `CharacterBody3D` movement) when the clip should drive movement, or (b) make clips in-place at import: in the Advanced Import dialog, on the animation set *Root Motion* off and zero the horizontal root translation with an import script — touch ONLY the top root bone's position track, zero only the horizontal (X/Z) components, and keep Y (vertical motion IS the jump). Applying root motion in both the clip and the script double-moves the character.
- Foot sliding: compare the animation's planar speed to the controller's `velocity.length()` and scale `AnimationTree` `TimeScale` by `speed / clip_speed`.
- External clip libraries (Mixamo, Unity/Unreal/VRM specs): set the skeleton's `Retarget → Bone Map` with the humanoid profile in the import dialog and import both rig and animation files with the same `BoneMap`; verify the bind pose orientation — a character that lies face-down or twists means the rest poses differ (fix with the importer's `Rest Fixer`, or re-export the rig with matching T-pose).

## FBX specifics

If FBX is unavoidable: one FBX per animation, import with the same skeleton profile, keep the take whose name matches the preset (names like `walk_normal_m_remap`; select by keyword, not index), and expect Phong-looking materials — convert FBX→GLB offline (Blender or FBX2glTF) for PBR parity; the corrected animation survives conversion.

## Asset intake checklist

Inspect before shipping:

- File size and triangle count (`Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME` in the real scene).
- Mesh, surface, material, and texture counts and dimensions.
- PBR behavior under the game lighting rig on every shipped renderer.
- Scale in meters, forward axis, pivot/origin, and bounds.
- Collision proxy separate from the detailed mesh.
- Animation clip names, durations, loop flags, root motion, and in-place behavior.
- Texture compression (VRAM-compressed for 3D; mipmaps on) and mobile memory impact.

## Performance discipline

- Use `face_limit`, `smart_low_poly`, conversion, or the low-poly postprocess for mobile and Web budgets; Godot's import-time LOD generation then handles distance.
- Prefer one high-fidelity hero asset plus instanced/procedural supporting detail (`MultiMeshInstance3D`) over many unique heavy models.
- Share meshes and materials between instances; `duplicate()` only what must differ.
- Free scenes when leaving levels; use `ResourceLoader.load_threaded_request` behind a loading screen for large models.
- Run the diagnostics after importing: draw calls, primitives, texture/video memory, file sizes, export size.

## Common fixes

- Model too large/small: normalize the wrapper `Visual` scale; fix at the source with `scale_factor`.
- Wrong orientation: rotate the wrapper, or use Tripo image `orientation=align_image` for image inputs.
- Animations move out of place: keep exported root motion, then use the root-motion track or strip horizontal root translation as described. Do not retarget with `animate_in_place=true`.
- Too expensive: lower `face_limit`, use `smart_low_poly`, reduce texture quality/size, or convert with a face limit.
- Materials too dark/bright: check sRGB flags, tonemapper, `Environment` ambient, light energy, and exposure.
- Collision too complex: build primitive proxies in the scene and keep the Tripo mesh visual-only.
- Pink/black meshes after import: missing `.import` (run `--import`), vertex-color mask, or a texture that failed to import.
