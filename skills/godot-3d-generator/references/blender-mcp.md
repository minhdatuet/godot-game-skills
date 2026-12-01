# Blender MCP (optional)

Use this when a Blender MCP server is connected to the agent and a 3D task needs a real DCC tool: cleaning a generated model, fixing a rig, building a hard-surface prop by hand, or exporting a Godot-friendly glTF. It is a complement to Tripo, not a replacement: Tripo generates, Blender repairs and prepares, Godot imports.

## Is it available?

Tool names depend on how the server was registered, so look at the tools the runner actually exposes (for the common `blender-mcp` server they are along the lines of `get_scene_info`, `get_object_info`, `get_viewport_screenshot`, and `execute_blender_code`, often prefixed `mcp__blender__`). The Blender side needs the add-on installed and its server started (the "Connect to Claude" button in the sidebar) while Blender is open.

- Not connected, or the user did not want it: do not stop. Use Tripo's own postprocess (`conversion`, `decimate`, `texture_model`), Godot's import settings, or procedural geometry, and say what quality gap remains.
- Connected: use it only for the cases below. A task that Tripo plus the Godot importer already handle well does not need Blender.

## When Blender is worth it

| Situation | Why Blender |
| --- | --- |
| Generated model has the wrong scale, orientation, or pivot that conversion flags cannot fix | apply transforms, set origin to the feet, rotate to face -Z |
| Mesh is too dense or has bad topology for the budget | decimate or remesh, then re-bake or keep textures |
| Auto-rig is degenerate, asymmetric, or has bad weights | inspect and fix weights, mirror, re-parent, re-run `validate-rig` on the result |
| Several parts or props must be merged, split, or joined into a kit | join/separate, instance, name for Godot import hints |
| Collision proxies, LOD meshes, or occluders are needed | build simple shapes named with Godot suffixes (below) |
| Mixamo/external clips on a Blender Z-up GLB lie face-down | compensate the Hips bind (`godot-integration.md`) or re-author the clip |
| Animation `NlaTrack` clips need real names, loop flags, or in-place root | rename actions, mark loops, strip horizontal root translation |
| A hard-surface prop is faster to model than to generate | procedural modeling with Python, then export |
| You need a visual check of an asset before importing it | `get_viewport_screenshot` from several angles |

## Safe workflow

1. **Never edit the only copy.** Import the downloaded Tripo GLB into a new scene, or save a `.blend` copy first (`bpy.ops.wm.save_as_mainfile(filepath=...)` to `artifacts/blender/<asset>-work.blend`). Keep the original download untouched so a bad cleanup can be redone without spending credits.
2. **Inspect before changing**: get the scene info, object dimensions, modifier stack, armature bones, and take a viewport screenshot. Write down units and the up axis.
3. **Small, reviewable code steps.** `execute_blender_code` runs arbitrary Python inside the user's Blender session. Send one focused operation at a time, print what changed, and look at a screenshot after each structural edit. Do not run destructive scene-wide operations (delete all, purge, overwrite saved files) unless the user asked for them.
4. **No secrets, no surprise network.** Never put API keys in code sent to Blender. The server's optional integrations (Poly Haven, Sketchfab, Hyper3D/Hunyuan3D generation) are separate sourcing paths with their own accounts, costs, and licenses: use them only when the user wants them, record the license of anything imported, and prefer the pack's Tripo path for generated hero assets.
5. **Export with Godot's expectations**, validate, then import (below). Record the Blender version, the operations performed, and the output paths in `artifacts/game-progress.md`; mark the source Tripo task ID as consumed so it is not regenerated.

## Cleanup snippets

Run inside `execute_blender_code`; adapt names, and check each against the installed Blender version (the `bpy` API shifts between releases).

```python
import bpy

obj = bpy.context.active_object

# Apply rotation and scale so Godot sees 1 unit = 1 meter and a clean transform.
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Pivot at the feet (what a CharacterBody3D wants): move the origin to the bottom-center of the bounds.
import mathutils
corners = [obj.matrix_world @ mathutils.Vector(c) for c in obj.bound_box]
feet = mathutils.Vector((sum(c.x for c in corners) / 8, sum(c.y for c in corners) / 8, min(c.z for c in corners)))
bpy.context.scene.cursor.location = feet
bpy.ops.object.origin_set(type='ORIGIN_CURSOR')

# Report size so the wrapper scale in Godot can be verified (humanoids are ~1.7-1.9 m tall).
print("dimensions (m):", tuple(round(v, 3) for v in obj.dimensions))

# Reduce triangles for a mobile/Web budget with a Decimate modifier (apply it afterwards).
mod = obj.modifiers.new("Decimate", 'DECIMATE')
mod.ratio = 0.35
bpy.ops.object.modifier_apply(modifier=mod.name)

# Recalculate normals if shading looks inside-out.
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.mesh.normals_make_consistent(inside=False)
bpy.ops.object.mode_set(mode='OBJECT')
```

Blender is Z-up and Godot is Y-up; the glTF exporter converts when `export_yup=True` (the default). Orientation problems usually mean an unapplied armature rotation, not a wrong export flag — apply it and re-export. For rigged characters do not apply scale on a posed armature without checking the bind pose.

## Godot import hints from node and animation names

Godot reads suffixes on node names in imported scenes (glTF included), so Blender is the cheapest place to author collision and LOD helpers:

| Suffix on a mesh node name | Godot result |
| --- | --- |
| `Crate-col` | adds a trimesh `StaticBody3D` + collider sibling |
| `Crate-convcol` | adds a convex collider |
| `Crate-colonly` / `Crate-convcolonly` | a collider only; the mesh is not imported (the clean way to ship a collision proxy) |
| `Level-navmesh` | becomes a `NavigationRegion3D` mesh |
| `Wall-occ` / `Wall-occonly` | an `OccluderInstance3D` (occlusion culling) |
| `Part-noimp` | skipped on import |
| `Ball-rigid`, `Car-vehicle`, `Wheel-wheel` | `RigidBody3D`, `VehicleBody3D`, `VehicleWheel3D` |

Animation names ending in `-loop` or `_loop` (also `-cycle`) import with looping enabled. Name Blender actions `idle-loop`, `walk-loop`, `run-loop`, `jump`, `attack`, so the Godot clip names are your own rather than `NlaTrack*`. Verify the result in the Advanced Import dialog.

Keep visual meshes and collision helpers as separate objects: a `Hero-colonly` capsule next to the detailed `Hero` mesh, rather than collision generated from the render mesh.

## Rig and animation fixes

- Inspect the armature: bone count, root bone name, symmetry, and a few weight-paint views. A handful of bones or wildly asymmetric chains means the auto-rig was degenerate — re-rig from Tripo (within the retry budget) before hand-fixing many weights.
- Keep the skeleton's rest pose a clean T/A pose; apply the armature's object transform and re-parent meshes with automatic weights only as a last resort (it overwrites Tripo's skinning).
- For clips: bake to actions, rename them, set the scene frame rate to the game's (30 or 60), keep root motion baked, and remove only horizontal root translation when you need in-place clips (zero X/Z, keep Y). Do not touch twist-bone tracks on legacy v1.0 rigs.
- After any rig edit run `python3 <this-skill-dir>/scripts/godot_3d_asset.py validate-rig <exported.glb> --rig-type <type>` and `validate-animation` on exported clips before spending retarget credits.

## Export for Godot

```python
import bpy

bpy.ops.export_scene.gltf(
    filepath="/abs/path/to/project/assets/models/hero/hero.glb",
    export_format='GLB',
    export_apply=True,        # apply modifiers
    export_yup=True,          # Godot is Y-up
    export_materials='EXPORT',
    export_animations=True,
    use_selection=False,
)
```

Notes: `export_apply` bakes modifiers but can break shape keys; `export_animations` writes every action that is active or in NLA tracks; check for a stray `COLOR_0` attribute (a weight or mask layer exported as vertex color darkens meshes in Godot — remove it or disable `vertex_color_use_as_albedo`); texture formats and sizes should already match the budget. Parameter names differ slightly between Blender versions: read the exporter's error if a keyword is rejected and adjust rather than guessing.

Write the file under the Godot project's `assets/models/<name>/`, then run `godot --headless --path <project> --import` and follow `godot-integration.md` (wrapper scene, collision proxy, animation tree, diagnostics). Inspect it in the real game scene at gameplay camera distance and, for animated assets, in an unpaused motion capture (`godot-qa-release`).

## Procedural modeling with Python

For repeated hard-surface props (crates, rails, pylons, panels), a short Python script in Blender is often better than a generated mesh: exact dimensions, shared materials, instanced parts, and tidy topology. Generate one prop, check it with a screenshot, parameterize the script for variants, name the collision helper, export to GLB, and keep the script under `artifacts/blender/` so the kit can be regenerated. Use this for the surrounding prop kit and Tripo for hero models, matching the pack's "generated hero, procedural kit" split.

## Report

Blender version, MCP tools used, the source Tripo task ID or `.blend` path, each operation performed, before/after dimensions and triangle counts, the export path and settings, screenshots, import notes for Godot (scale, root type, collision, clip names), and anything that failed or still needs manual attention.
