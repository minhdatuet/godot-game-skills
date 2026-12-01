# Authoring Recipes — Models, World, Render (Godot 4)

Concrete recipes for building premium game art in Godot: what to model, how to lay the graphics code out, and how to set up the environment behind it.

## Contents

- Modeling principles · Minimum premium asset pass
- Hero vehicle / hero character / obstacle families / rewards / world prop kit
- Procedural geometry techniques
- Graphics architecture and the factory contract
- Environment, camera, lighting, shadows
- Fog, sky, post

## Modeling principles

- Silhouette first. A model should be recognizable as a dark shape before materials or glow.
- Combine primitive bases with authored geometry: extrusions (`CSGPolygon3D` baked to a mesh, or `SurfaceTool`), bevels, curves, tubes, lathes, custom `ArrayMesh`, decals, trim, instanced micro-detail.
- Asymmetry and functional parts: hinges, fins, vents, handles, rails, brackets, sensors, cables, panels, bolts.
- Detail goes where the camera looks — player-facing surfaces, not hidden undersides.
- State variants come from material swaps, animated child parts, emission strips, and VFX anchor nodes (`Marker3D` / `BoneAttachment3D`).
- Collision proxy stays separate from the detailed visual: a `CollisionShape3D` with a primitive or convex shape, never the render mesh.
- Shared meshes/materials and `MultiMeshInstance3D` for repeated bolts, panels, lights, windows, spikes, rocks, rail segments.
- Name important child nodes: `CockpitGlass`, `LeftEngine`, `HazardTeeth`, `PickupCore`, `Muzzle` (these become `%UniqueNames` and VFX sockets).
- **CSG nodes are for blocking out.** They rebuild on change and cost at runtime; bake finished CSG to a mesh (`CSGShape3D.bake_static_mesh()` in 4.4+, or right-click → Bake) and replace the node before shipping.

## Minimum premium asset pass

A game asking for premium/AAA/showcase quality needs a design-derived asset pass:

- Its focal subject at actual camera scale, with the state cues the core loop needs. This may be a player model, a table and cue, or a set of puzzle pieces.
- Distinct forms and telegraphs for gameplay roles that players must distinguish. A wave game may need several enemies; pool does not need enemies at all.
- Authored interactables and feedback for the actions that exist, without inventing pickups or reward systems to satisfy a quota.
- A reusable world kit sized to the level plan, with enough variation to avoid accidental repetition at the playable camera distance.
- A coherent material kit appropriate to the art direction: trim, decals, roughness variation, or emission masks where they serve the design.
- Collision proxies where needed and rendering diagnostics for the integrated scene.

Prove one representative playable scene before expanding the kit. The recipes below are options for their genres, not a required shopping list for every game.

## Hero vehicle

Runners, racers, hovercraft, spaceships, drones, arcade vehicles.

- Core hull: an extruded or tapered custom mesh (`ArrayMesh` via `SurfaceTool`) or an imported glTF.
- Nose: wedge, intake, sensor strip, bumper, or blade.
- Cockpit: glass dome from `SphereMesh` segments or a beveled capsule, with a glass `StandardMaterial3D` (transparency, high specular, low roughness).
- Engines: cylinders/cones with nozzle rings, inner emissive discs, heat fins, trail sockets (`Marker3D`).
- Wings/fins: extruded plates with trim lines.
- Undercarriage: skids, landing pads, rail clamps, suspension arms, thruster pods.
- Decals: panel lines, numeric marks, faction glyph, hazard ticks, bolts (`Decal` node or thin offset quads).
- State cues: boost flares, shield shell, damage scorch, pickup glow, overheat red — all driven by material parameters or child nodes toggled by signals.
- Collision proxy: one capsule/box/convex shape matching the gameplay footprint.

A box with two cylinders and a glow is a placeholder, not a hero.

## Hero character

Arena fighters, brawlers, platformers, stylized third-person.

- Body mass: torso, pelvis, head/helmet, limbs from tapered capsules and cylinders at custom scales — or a rigged imported model (`Skeleton3D` + `AnimationTree`).
- Rig illusion for procedural characters: separate shoulders, elbows, knees, wrists, ankles, belt, backpack, armor plates under named joint `Node3D`s.
- Identity: visor, mask, hair or helmet crest, color-blocked silhouette, weapon or tool.
- Material zones: skin, fabric, armor, metal, glass, emission accents (surface material overrides per zone).
- State cues: hit flash (instance shader parameter), shield ring, attack trail socket (`BoneAttachment3D`), stamina/charge glow.
- Collision proxy: capsule independent of mesh detail.

Stacked spheres with no costume, joints, or silhouette is a placeholder.

## Obstacle and enemy families

Distinct gameplay reads, each with a unique silhouette, a danger material cue, a telegraph visible from distance, an animation or state change, a collision proxy, and low-cost repeated detail:

- Low barrier: ground-hugging slab, spikes, rails, caution panels, animated warning light.
- Gate/arch: overhead frame, side posts, pulsing pass/avoid lane, moving shutters.
- Moving hazard: rotating arm, sweeper beam, drone, crusher, sliding block, orbiting mines.
- Trap/zone: laser grid, electric puddle, collapsing tile, gravity well, proximity mine.
- Enemy: body core, sensor/head, weapon, shield, locomotion or hover base, attack telegraph.

Recolored cubes and cones are one variant, not a family. Build each as its own scene (`.tscn`) with a consistent root type and exported tuning.

## Rewards and interactables

Readable and desirable while the player is moving.

- Token: outer ring, inner core, value icon, shimmer cards, collect burst socket.
- Shard: faceted crystal, metal bracket, orbiting chips, emissive seam.
- Capsule: glass shell, suspended item, end caps, rotating label strip.
- Power-up: icon silhouette matched to its effect; color and shape differ from score pickups.
- Objective item: larger scale, unique motion, UI echo, stronger lighting and VFX.

For moving collectibles, useful states are idle (rotation, pulse, bob), attract (when attraction is a real mechanic), and collect (vanish, burst, score trail, HUD update). Other interactables use their own transitions, such as aim/contact/settle for a ball or hover/place/upgrade for a tower.

## World prop kit

Modular, instanceable, recombinable:

- Track/road: lane plates, seams, arrows, side rails, guard segments, repair panels.
- Arena: boundary rings, floor tiles, spawn pads, cover blocks, goal markers.
- City/sci-fi: window strips, antennas, rooftop units, bridge trusses, pylons, billboards.
- Nature: rocks from custom faceted meshes, cliffs, roots, crystals, grass cards (or `MultiMesh` grass with a wind shader).
- Industrial: pipes, vents, cables, tanks, crates, gantries, lights, warning signs.
- Space/air: debris panels, satellites, buoys, asteroid chunks, parallax dust.

Layer it: near props create speed and scale, mid props define the playable corridor, far props create depth without stealing draw calls. Build the world as play / near / mid / far / motion layers, and keep every layer clear of threats and the next decision. Build levels from instanced scenes on a grid or `GridMap` (with a `MeshLibrary`) for modular tile worlds.

## Procedural geometry techniques

| Tool | Use for |
| --- | --- |
| Built-in `PrimitiveMesh` (`BoxMesh`, `CylinderMesh`, `CapsuleMesh`, `PrismMesh`, `TorusMesh`) | quick forms that become authored by scaling, bevel-faking, and material work |
| `SurfaceTool` / `ArrayMesh` | tapered hulls, rocks, shards, wedges, low-poly terrain, ribbons, lathe-style meshes |
| `CSGPolygon3D` (path/spin modes) then bake | extrusions, rails, pipes, lathe shapes, blockouts |
| `Path3D` + `Curve3D` samples | cables, rails, trails, conduits, spline-placed props |
| `TubeTrailMesh` / `RibbonTrailMesh` | particle trails and ribbons |
| `MultiMeshInstance3D` | windows, bolts, lane markers, debris, grass, lights |
| `Decal` | hazard marks, faction symbols, lane glyphs, scuffs (Forward+/Mobile) |
| Visibility ranges / mesh LOD | hero/background variants, dense prop reductions |

When real bevel geometry is too expensive, fake it: duplicate thin trim meshes, edge strips, or slightly offset darker panels.

Minimal `SurfaceTool` mesh:

```gdscript
static func make_wedge(width: float, height: float, length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-width * 0.5, 0.0, 0.0)
	var b := Vector3(width * 0.5, 0.0, 0.0)
	var c := Vector3(0.0, height, 0.0)
	var tip := Vector3(0.0, height * 0.35, -length)
	for tri in [[a, b, c], [a, tip, b], [b, tip, c], [c, tip, a]]:
		for v: Vector3 in tri:
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(v)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()
```

Use roughness/metallic contrast rather than hue contrast alone; emission for authored signals rather than whole objects; glass and clearcoat (`clearcoat_enabled`) sparingly on hero details; a darker contact material under important objects; decals to imply scale and function; UI icon shapes reused as world decals for cohesion.

## Graphics architecture

Keep these concepts separate even when a small project puts several in one file: materials, authored geometry, repeated props, effects, environment/render settings, diagnostics.

```text
src/assets/material_library.gd      src/assets/procedural_textures.gd
src/assets/model_factories/{hero,obstacle,reward}_factory.gd
src/assets/world_prop_kit.gd        src/assets/imported_asset_registry.gd
src/systems/lighting_rig.gd         src/systems/quality_settings.gd
src/systems/vfx_system.gd           (diagnostics: src/core/diagnostics.gd)
```

Factories return the node plus metadata:

```gdscript
class_name ModelResult
extends RefCounted

var root: Node3D
var collision: CollisionShape3D      # primitive proxy, independent of the visual
var bounds: AABB
var sockets: Dictionary = {}         # name -> Marker3D (muzzle, thruster, hand)
var diagnostics: Dictionary = {}     # meshes, materials, surfaces, triangles
```

Imported glTF scenes get a loader wrapper returning the same shape plus animation names. Generation API calls never appear in game runtime code.

Procedural texture and decal kit — `Image`/`NoiseTexture2D`/`GradientTexture2D` for panel lines, trim sheets, edge bands, window strips, hazard stripes and arrows, scratches and wear and scorch. Set filtering, mipmaps, repeat, compression, and anisotropic filtering deliberately (`rendering/textures/default_filters/anisotropic_filtering_level`); avoid unique full-size textures for tiny repeated marks.

## Environment, camera, lighting, shadows

- Build one `WorldEnvironment` with an `Environment` resource (+ `CameraAttributesPractical` or `…Physical` for exposure/DOF). Choose the tonemapper deliberately: Filmic or ACES suit cinematic stylized scenes, AgX (4.4+) is neutral and handles saturated highlights well, Linear/Reinhard can read better for bright arcade games.
- Tune exposure and white point against active gameplay, not a static title view.
- Ambient: `AMBIENT_SOURCE_SKY` with a real sky for outdoor, or a flat color for stylized interiors; add a `ReflectionProbe` or sky reflection so metals read.
- Camera keeps the next decision visible — player, immediate threat or reward, and route — with foreground speed elements, playable midground, and background scale cues. Check mobile framing separately; narrow viewports usually need different offsets or FOV (`keep_aspect`).
- Resolution: `Viewport.scaling_3d_scale` (and `scaling_3d_mode` FSR on Forward+/Mobile) as the main quality dial; MSAA 3D for clean edges on stylized scenes, FXAA/TAA when MSAA is too costly or shaders alias.

A small readable light stack: key (`DirectionalLight3D`, defines form), fill (ambient/sky or a weak second light), rim/back (separates player and hazards from background), practical/emission lights (beacons, engines, pickups, arena markers), and contact shadows or blobs (grounding).

Real shadows go to hero, major hazards, and large world anchors. Use `directional_shadow_max_distance` tight to the play space, PSSM 2 splits (not 4) for fixed cameras, smaller shadow atlases and fewer casters when profiling shows cost; cheap blob decals for pickups and hovering objects; tune `shadow_bias`/`shadow_normal_bias` against acne and peter-panning. Prefer baked (`LightmapGI`) lighting for static scenes — especially for the Mobile and Compatibility renderers — and emission cues, light cards, and small unshaded decals over many unmeasured dynamic omni/spot lights (each shadowed light is a render pass).

## Fog, sky, post

Fog reveals depth and mood; it does not stand in for an empty world. Layer background silhouettes at varied scales and heights, add parallax for motion-heavy games, and keep hazards and rewards readable against fog values (`Environment.fog_*`; volumetric fog is Forward+ only and expensive).

Post is a finishing pass: glow on authored emission only (`glow_hdr_threshold` above 1.0), subtle vignette, low-opacity grain, chromatic aberration only for brief event-driven impacts, `SSAO` for contact depth where affordable (Forward+), and mesh trails in preference to motion blur. Compare screenshots with post on and off, and profile the cost — concrete settings and shader snippets are in `shader-cookbook.md`.

When performance drops, cut post and shadow cost first (shadow distance/atlas, SSAO, volumetric fog, glow levels), then cull/LOD/instance (visibility ranges, occluders, `MultiMesh`), then reduce asset density where it is least visible.
