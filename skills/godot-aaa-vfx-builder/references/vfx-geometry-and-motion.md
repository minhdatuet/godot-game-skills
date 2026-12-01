# VFX Geometry and Motion (Godot 4)

Parametric meshes, particles, trails, lightning, swarms, socket anchors, pooled lights, and audio sync. Build once; update transforms and uniforms only.

## Parametric meshes

`VfxGeometry` (kit) builds `ArrayMesh` shapes with `SurfaceTool` and gives UVs that run along length/circumference so flow shaders scroll naturally:

| Builder | Shape | Typical use |
| --- | --- | --- |
| `beam(length, r_start, r_end)` | tapered tube along -Z | rail beams, lances, tethers |
| `cone(length, radius)` | open cone, apex at origin | breath, fans, flame sweeps |
| `open_dome(radius, arc)` | cupola/hemisphere | shields, barriers, time bubbles |
| `flat_ring(inner, outer)` | flat annulus on XZ | telegraphs, shockwave rims, muzzle rings |
| `shard(rng, size)` | faceted splinter | debris, crystals (share ONE mesh across instances) |

Scale effect meshes with the node transform instead of rebuilding them. For growth along a path (tendrils, chains) pass a `grow` uniform and discard fragments beyond it in the shader, rather than rebuilding geometry per frame.

## GPUParticles3D recipes

Use `GPUParticles3D` for debris, sparks, embers, and smoke bodies; `CPUParticles3D` only where GPU particles are unavailable (some Compatibility/web cases) or for a handful of particles needing script access.

```gdscript
var sparks := GPUParticles3D.new()
sparks.amount = 28
sparks.lifetime = 0.7
sparks.one_shot = true
sparks.explosiveness = 1.0                 # burst: all particles at once
sparks.emitting = false
sparks.use_fixed_seed = true               # deterministic for baselines
sparks.seed = rng.randi()
var pm := ParticleProcessMaterial.new()
pm.direction = Vector3.UP
pm.spread = 55.0
pm.initial_velocity_min = 3.0
pm.initial_velocity_max = 8.0
pm.gravity = Vector3(0.0, -9.8, 0.0)
pm.color_ramp = fade_gradient_texture      # alpha fade over life
pm.scale_curve = shrink_curve_texture
sparks.process_material = pm
sparks.draw_pass_1 = spark_quad_mesh       # QuadMesh with billboard or the vfx_smoke shader
sparks.restart()                           # fire again on the next trigger
```

- **Pause/scrub**: `speed_scale = 0` freezes the system; `0.0 → 1.0` resumes. Under hitstop, particles follow `Engine.time_scale` — keep impact sparks at `speed_scale = 1.0 / Engine.time_scale` if they must fly through the freeze.
- **Collision/attractors** (`GPUParticlesCollision3D`, `GPUParticlesAttractor3D`) add cost; use them only for hero effects (sparks bouncing on the floor).
- **Trails**: `GPUParticles3D.trail_enabled` with `RibbonTrailMesh`/`TubeTrailMesh` draw passes gives per-particle ribbons (`trail_lifetime`, mesh `size`/`curve`). For a single weapon or hand trail use a dynamic strip instead (below).
- **Pooling**: keep a pool of particle systems per effect type; `restart()` instead of `instantiate()`/`queue_free()`.

## Dynamic strips: trails and lightning

`VfxGeometry.rebuild_strip(mesh, points, camera_local, width)` rebuilds a camera-facing triangle strip into an `ImmediateMesh` each frame — fine for a few strips (weapon trails, 1–4 lightning bolts). For many, use trail particles.

- **Weapon/hand trail**: sample the tip socket's global position every frame into a ring buffer of 16–32 points (`PackedVector3Array`, preallocated), convert to the mesh instance's local space, and rebuild. Taper the width at the ends, fade alpha by UV.x in the shader.
- **Lightning**: `lightning_points(from, to, rng, segments, jitter)` makes a jittered polyline; **re-roll at ~24 fps** (every `1/24 s` of effect time, not every frame) for the stepped, crisp look, and keep endpoints pinned to sockets/targets. Add 2–3 thin side branches and node sparks at the ends. Seed from the effect's `rng`.

## Swarms and chains

- **Swarm** (40–180 bodies): one `MultiMeshInstance3D` with a folded dart/blade mesh; update instance transforms from curl/spline paths in a single loop (`multimesh.set_instance_transform`), allocation-free; set `custom_aabb`.
- **Chains/tethers**: `MultiMesh` of links placed along a sagging catenary `y = a * (cosh((x - c)/a) - cosh(c/a))`, re-solved as the endpoints move, with a tension flash at lock.

## Socket-anchored anticipation

Anchor anticipation to real attachment points, not world guesses:

- `BoneAttachment3D` on the character's `Skeleton3D` (hand, weapon bone, jaw) or a `Marker3D` child of the weapon scene named `Muzzle` / `Tip` / `Thruster`.
- Parent the anticipation layer to the socket; detach (reparent with `global_transform` preserved) the payload at release so it does not follow the animation.
- Drive a character **rim glow** during the buildup (instance uniform on the character material) and a short cloth/hair wind gust through a shader parameter, so the character visibly participates.
- Anticipation needs a character animation event: add an `AnimationPlayer` method-call track (or `AnimationTree` event) that calls `VfxEffect.trigger()` on the cast frame instead of a timer guess.

## Pooled lights

A short `OmniLight3D` flash sells impacts. Keep 1–3 pooled lights, `light_energy = 0` at rest, `shadow_enabled = false`, and a tight `omni_range`; reuse them round-robin and animate energy from the timeline (`intensity * k`). On mobile prefer a fake floor light: an additive soft quad (the blob shader inverted) under the effect. Dynamic light count affects every lit material in range — measure it.

## Character, camera, and audio coupling

- **Camera/feel**: at the climax call `hitstop(60–90 ms)`, `add_trauma`, `punch_fov` from `godot-gameplay-systems/references/game-feel.md`, and `ImpactPost.trigger_shockwave` + `trigger_impact_frame`. The effect emits `climax`; the game decides the feel stack, so the effect stays reusable.
- **Audio sync**: author the cue sheet as `{id, at}` pairs (`charge`, `release`, `impact`, `tail`) and let `VfxEffect` emit `cue_crossed(id)` using `VfxTimeline.collect_crossed_cues(cues, prev_t, curr_t)`; the audio manager plays the sample on that signal. On pause, reset, ability switch, or a scrub jump (`curr_t < prev_t` or a large `dt`), stop active ability sources and reset the cue cursor so scrubbing never stacks overlapping audio. Under hitstop set the source `pitch_scale` to `Engine.time_scale` and duck music (`AudioServer.set_bus_volume_db`).
- **Reduced motion**: `set_reduced_motion(true)` scales intensity, skips impact frames and aberration, and shortens or disables shake; readable shapes and telegraphs remain.

## Disposal and pooling checklist

`dispose()` frees the effect's nodes, and shared textures/shaders are owned by the VFX system, not the effect. Cancel pending tweens/timers on dispose. After an effect ends or restarts: lights back to `0`, `ImpactPost` cleared, `speed_scale` restored, `Engine.time_scale` untouched by the effect. Count nodes before/after a trigger→dispose loop (`Performance.OBJECT_NODE_COUNT`, `OBJECT_ORPHAN_NODE_COUNT`) to prove there is no leak.
