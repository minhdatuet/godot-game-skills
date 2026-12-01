# Technical Art For Godot Games

Readable authored detail that survives active gameplay, mobile viewports, and renderer limits — not maximum detail.

## Pick the renderer first

| Renderer | Pick it for | Notes |
| --- | --- | --- |
| **Forward+** | desktop showpieces | Richest feature set: SDFGI, VoxelGI, volumetric fog, SSAO/SSIL/SSR, decals, FSR2, clustered lights, depth/normal-roughness textures for shaders |
| **Mobile** | phones/tablets, mid desktop | Vulkan, fewer features and cheaper lights; no SSAO/SSIL/SDFGI/volumetric fog; decals and glow available |
| **Compatibility** | Web export, old GPUs, widest reach | OpenGL-based; reduced feature set (check the release notes for the installed version: glow, tonemapping, decals, depth-texture shader features, and light counts vary); required for Web |

The renderer is chosen per project (`rendering/renderer/rendering_method`, with a `.mobile` override for mobile devices). Design to the lowest renderer you ship: a shader or effect that exists only in Forward+ needs a fallback path or an explicit "not on this target" decision. Read `RenderingServer.get_current_rendering_method()` at runtime to branch quality tiers.

## Render budget starting points

Starting contracts, not universal limits. Measure on the target game; document every deliberate overrun as a tradeoff. The capture runner compares live `Performance` monitors against these numbers and reports over-budget rows.

| Metric (worst active-play view) | Desktop | Mobile |
| --- | --- | --- |
| Draw calls (`RENDER_TOTAL_DRAW_CALLS_IN_FRAME`) | <= 300 | <= 150 |
| Primitives (`RENDER_TOTAL_PRIMITIVES_IN_FRAME`) | <= 750k | <= 300k |
| Texture memory (`RENDER_TEXTURE_MEM_USED`) | <= 256 MB | <= 128 MB |
| Shadow-casting lights | <= 2 (+ the sun) | 1 |
| Directional shadow atlas | <= 4096 | <= 2048 |
| 3D resolution scale | 1.0 (FSR/TAA to scale) | 0.67–1.0 |
| Post effects (SSAO, glow, DOF, volumetric fog, full-screen shaders) | <= 3 | 0–1 |

Where to spend: draw calls go to `MultiMesh` or material-merged repeats; triangles go to silhouettes near the camera, with LOD or impostors behind; unique material count grows faster than mesh count, so share roles aggressively; real shadows go to hero objects and grounding anchors, with blob/contact decals for small repeated props. `Performance.RENDER_TOTAL_OBJECTS_IN_FRAME` helps spot over-fragmentation. Godot's built-in profilers (Debugger → Monitors, Video RAM, and the Visual Profiler) show where the GPU time goes; the viewport's Debug Draw modes (Overdraw, Wireframe, Unshaded, Lighting) answer "why".

Report actual diagnostics after a graphics pass: draw calls, primitives, objects, texture/video memory, post effects, shadow settings, resolution scale, renderer, and the bottleneck.

## Material kit

Named shared roles, saved as `.tres` resources (or built once by a factory) and reused across every mesh that plays the same part — not one-off colors:

`body_primary` (dominant shell) · `body_secondary` (panel contrast) · `trim` (rails, bevels, edge highlights) · `hazard` (danger, damage, warning stripes) · `reward` (collectibles) · `shield_boost` (shield/boost/status) · `glass` (cockpit, lens, visor) · `emissive_signal` (authored glow strips, status lights) · `ground_contact` (dark matte, shadow receivers) · `decal_dark` / `decal_light` (panel lines, scratches, numbers).

UI signal colors and world signal colors come from the same set (a shared `Resource` of named `Color`s used by both materials and `Theme`).

`StandardMaterial3D` for most surfaces (packed ORM textures via `ORMMaterial3D` or the Standard material's channel remapping); enable `clearcoat`, `rim`, `anisotropy`, `subsurface scattering`, `refraction`, `backlight` selectively for hero details. `ShaderMaterial` earns its place through state readability (shield ripple, heat, cloak, damage pulse), surface identity (water, forcefield, hologram, energy core), cheap procedural variation replacing textures, or separating player/threat/reward from background. Per-instance variation without new materials: `GeometryInstance3D.set_instance_shader_parameter()` with `instance uniform` in the shader (hit flash, tint, dissolve amount).

Do not mutate a shared material to animate one object: `duplicate()` it, or use instance uniforms.

## VFX

Event-driven, tied to gameplay state, pooled, with meshes and materials reused. For multi-phase combat/ability/spell/weapon/explosion VFX, depth-softened particles, flowmap shaders, trails, and optical impact post-passes, load `godot-aaa-vfx-builder` (which also defines peak transparent-overdraw and dynamic-light VFX budgets).

Baseline gameplay state cues:

- Pickup: ring contraction, shard burst, score trail, brief HUD echo.
- Hit/fail: impact ring, debris, damage flash, hit pause, camera impulse.
- Boost/speed: engine trail, lane streaks, FOV ease, side streaks, audio pitch.
- Near miss/combo: side spark, line snap, badge pulse, streak counter.
- Shield: refractive shell, rim pulse, absorbed-impact ripple, material swap.
- Spawn/despawn: anticipation pulse, telegraph, dissolve or scale snap.

Each effect should point at the player, a threat, a reward, or an impact, and clear the collision volume, the HUD, and the next decision. Heavy shake, strobing impact frames, and flashes need a reduced-motion fallback.

Threats read differently from rewards by shape and motion, not only hue; interactables separate from background by silhouette, value, and material. Anything conveyed by color alone needs a shape, icon, or motion backup.

## Instancing, LOD, culling

- `MultiMeshInstance3D`: many copies sharing a mesh and material with varying transforms/colors/custom data — windows, bolts, lane markers, city lights, debris, grass, repeated pickups, background modules. Set `instance_count` once, fill transforms in one pass, and set `custom_aabb` when instances spread widely (culling uses it). `MultiMesh` instances cull as one unit.
- Different materials or constantly changing transforms erase the win — instancing is not free. Collision stays separate from instanced visual detail.
- **Mesh LOD**: the importer generates LODs for imported meshes automatically (`meshes/generate_lods`); tune `lod_bias` / the project's `rendering/mesh_lod/lod_change/threshold_pixels`.
- **Visibility ranges (HLOD)**: `GeometryInstance3D.visibility_range_begin/end` with `visibility_range_fade_mode` (dependencies) swap whole models by distance with a dithered fade; give begin/end margins so transitions do not pop, and check them under gameplay camera motion rather than a static orbit.
- **Occlusion culling**: `OccluderInstance3D` boxes/quads in dense indoor or city scenes plus `rendering/occlusion_culling/use_occlusion_culling` (Forward+/Mobile); bake occluders for static geometry.
- Frustum culling is automatic; set sensible `custom_aabb`/`extra_cull_margin` on vertex-animated or shader-displaced meshes so they do not vanish at screen edges.

## Imported and generated asset cleanup

For every imported glTF/GLB hero asset: confirm scale (1 unit = 1 meter), pivot and forward axis (Godot forward is -Z, up is +Y), bounds, and the active-play silhouette; build a collision proxy independent of the visual mesh; inspect file size, triangles, mesh/material/texture counts, and animation names; simplify excessive materials and textures; add an LOD or simplified variant when reused many times; check PBR readability under the game's own lighting rather than the preview.

Import settings that matter (Import dock → Advanced): root type and name, `meshes/ensure_tangents` (needed for normal maps on meshes without tangents), `meshes/generate_lods`, `meshes/create_shadow_meshes`, `meshes/light_baking` and `lightmap_texel_size` when baking, animation `import` and loop mode per clip, `Skeleton3D` bone mapping/retarget (humanoid `BoneMap`), and `Extract materials/meshes` so edits survive reimport. Textures: VRAM-compressed (BPTC/S3TC desktop, ETC2/ASTC mobile, enabled in Project Settings → Rendering → Textures → VRAM Compression), mipmaps on for 3D, Detect 3D on, normal maps flagged, large UI art as lossless/uncompressed only where needed.

API keys and temporary download URLs stay out of project files.

## Surface detail

Reusable systems beat one-off geometry: generated trim sheets for panel lines, markings, arrows and numbers; thin offset `Decal` nodes or quads for hazard marks, faction symbols, lane glyphs, scuffs; shared small noise/wear textures instead of unique full-size images; triplanar materials (`uv1_triplanar`) for UV-independent detail on repeated hard-surface props and terrain.

Surface detail reinforces scale, function, faction, route, or state.
