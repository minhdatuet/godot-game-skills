---
name: godot-aaa-vfx-builder
description: "Author AAA real-time Godot 4 game VFX: combat abilities, spells, weapon fire, melee slashes, explosions, shields, portals, boosts, and environmental FX. Covers 5-beat choreography, anti-circle 3D topology diversity, depth-softened spatial shaders (hint_depth_texture), procedural noise/flowmap textures, GPUParticles3D, dynamic trails and lightning, socket-anchored anticipation, HDR glow, and optical shockwave/impact-frame post passes. Use when building or upgrading game VFX; not for base hero/world modeling (godot-aaa-graphics-builder) or core gameplay/hitstop mechanics (godot-gameplay-systems)."
---

# Godot AAA VFX Builder

Build real-time VFX that read like crafted studio effects: bold shapes, disciplined timing, depth-softened scene integration, allocation-free updates, and selective HDR glow.

Resolve `<this-skill-dir>` from the actual loaded skill file; resolve sibling skills beside it before runner-discovered alternatives.

## References and Starter Kit

Load only what the current VFX task needs:

| Resource | Read / copy when |
| --- | --- |
| `references/vfx-architecture.md` | designing effect choreography, selecting non-circular 3D silhouettes, deciding the glow/depth/post pipeline per renderer, or setting mobile/QA budgets |
| `references/vfx-shaders-and-textures.md` | baking the shared noise/flowmap/ramp textures, writing depth-softened shaders, two-phase flow advection, erosion, SDF sigils, or configuring the impact post pass |
| `references/vfx-geometry-and-motion.md` | building parametric ribbons/domes/beams/shards, `GPUParticles3D` bursts and trails, lightning strips, swarms, socket-anchored anticipation, pooled lights, or audio-VFX sync |
| `<this-skill-dir>/assets/vfx-kit/` | drop-in typed GDScript + `.gdshader` modules (`vfx_timeline.gd`, `vfx_effect.gd`, `vfx_geometry.gd`, `procedural_vfx_textures.gd`, `impact_post.gd`, `shaders/`, `example_beam_strike.gd`) ready to copy into `src/vfx/` and adapt |

## Six Non-Negotiable Laws

1. **Shape and value before glow.** Every effect must read as a crisp dark-to-bright silhouette with `Environment.glow_enabled = false`. Then use glow only on hot cores, impact edges, and flares: `glow_hdr_threshold >= 1.0` with authored HDR emission (`intensity > 1`) so only the hottest pixels bloom, restrained strength, and no wash over lit surfaces.
2. **5-beat timing grammar.** Signature VFX are never flat loops or instant pop-ins: *Anticipation* (socket buildup / inward suction) → *Telegraph* (readable threat/lane shape) → *Hold + Impact Climax* (brief 50–110 ms stillness/implosion dip before a 1–3 frame visual punch + optical shockwave) → *Sustained Payload* → *Cooling Aftermath* (scorch, embers, settling smoke).
3. **Anti-"spinning circle" topology diversity.** Distinct abilities, weapons, or hazards must use distinct 3D silhouettes (linear rails, 60° cones, 90° orthogonal cages, spline-growth tendrils, catenary chains, cresting fluid waves, flocking swarms, sculpted summons, vertical architectural drops, curved barriers, fault-line ruptures) — never recolored spinning toruses.
4. **Depth-softened scene integration.** Smoke puffs, shields, beams, and energy domes sample the engine's `hint_depth_texture` to fade hard intersections and paint luminous contact rims where VFX touch floors, walls, and characters. Godot supplies the depth texture itself (no manual pre-pass): it is available in Forward+ and Mobile, and in Compatibility with a different depth encoding (the kit's `compat_depth` uniform handles it). Provide a `use_depth = false` fallback for low-end tiers.
5. **Allocation-free, NaN-safe, deterministic.** Create every mesh, material, texture, particle node, and light at init (or from a pool); per frame only change transforms and shader uniforms. Guard fractional powers with `pow(max(x, 1e-4), p)` and `normalize(v + vec3(1e-5))` — a NaN in a glowing pixel can smear across the glow chain. Drive effects from effect age (accumulated real delta) plus a seeded `RandomNumberGenerator` — never the built-in `TIME`, `randf()`, or wall clock — so `set_state`, `set_paused_for_screenshot`, and `set_reduced_motion` stay deterministic.
6. **Character, camera, and audio coupling.** Anchor anticipation VFX to real bones/sockets (`BoneAttachment3D`, `Marker3D` on hands, muzzle, blade tip, thruster), drive reactive rim light and secondary motion, trigger gameplay hitstop/shake/FOV via `godot-gameplay-systems`, and align phase-specific SFX via `godot-audio-generator`.

## Workflow

1. **Audit the game context.** Check the renderer (Forward+/Mobile/Compatibility), camera distance/angle, `WorldEnvironment` glow and tonemapper, art-direction palette, and the gameplay signals that need VFX.
2. **Author a VFX brief per effect.** Assign each effect a unique 3D topology, a 3-value palette (dark rim, mid body, hot HDR core), duration, 5-beat timing markers, socket anchors, and gameplay-clarity clearance (must never hide hitboxes, telegraphs, or the next player decision).
3. **Stand up shared infrastructure once.** Copy or adapt `<this-skill-dir>/assets/vfx-kit/` into `src/vfx/`: one shared texture set (`noise`, `flow`, `puff`, `star glint`, color ramps), the glow settings on the `Environment`, an `ImpactPost` layer, and a pooled `OmniLight3D` or two.
4. **Build layered effects, not single meshes.** Combine 3–5 complementary layers per signature effect (dark contrast backing + carved shader shell/ribbon + `GPUParticles3D` debris/glints + socket anticipation + brief pooled light + optical shockwave) sharing meshes/materials and respecting the budget below.
5. **Wire deterministic hooks & disposal.** Expose clean `trigger()`, `update(real_delta)`, `evaluate_at(t)` (for scrubbable abilities/cutscenes), `set_reduced_motion(on)`, and `dispose()` that frees everything. Register named VFX states (`vfx-anticipation`, `vfx-climax`) with `TestHooks.set_state` so baselines can assert silhouettes.
6. **Verify in motion.** Record unpaused Movie Maker clips (not only paused stills) through `godot-qa-release` covering anticipation, impact frame/climax, sustain, and cool-off; inspect with glow on/off and check desktop + mobile rendering diagnostics on each renderer you ship.

## VFX Budget Guardrails

Stay inside the game's render budget (`godot-aaa-graphics-builder/references/technical-art.md`):

| Budget item (peak combat) | Desktop target | Mobile target |
| --- | --- | --- |
| Additional VFX draw calls | `<= 45` | `<= 20` |
| Shared procedural VFX textures | `4` (`<= 384 px`, created once) | `4` (`<= 256 px`) |
| Dynamic lights for VFX | `<= 3` (pooled, energy `0` at rest, shadows off) | `0–1` (prefer fake floor light cards) |
| Transparent full-screen overdraw layers | `<= 3` stacked | `<= 1–2` stacked |
| Depth-softened shaders (`use_depth`) | Enabled | Optional (`use_depth = false` fallback) |
| GPU particles alive at peak | `<= 2000` | `<= 500` |
| Optical post pass (`ImpactPost`) | Enabled (hidden when idle) | Shockwave/wash only or bypassed on low-end |

## Anti-Patterns

- Spinning glowing toruses + a spherical `GPUParticles3D` burst standing in for authored VFX.
- Glow threshold below ~0.9 or emission everywhere, washing out the whole scene.
- Unguarded `pow(x, frac)` or `normalize(vec3(0.0))` in custom shaders.
- Hard planar clipping where smoke, domes, or beams intersect the floor.
- Creating `ShaderMaterial`, `Mesh`, or nodes inside `_process`; allocating arrays per frame; instancing a fresh `OmniLight3D` per hit.
- Calling `randf()` or reading `TIME`/`Time.get_ticks_msec()` inside VFX trajectories (breaks scrub reproducibility and visual baselines).
- Mutating one shared material to animate one effect instance (use instance uniforms or a duplicated material).
- Blocking player visibility, or leaving lights, `ImpactPost` uniforms, or `Engine.time_scale` stuck non-default after an effect ends or restarts.
- Trusting a shader that only compiled in Forward+ on a Compatibility/mobile target.

## Report

Return the VFX inventory (topologies, palettes, beat timings), shared pipeline changes (glow settings, depth-softening, `ImpactPost`, mobile fallback), active-play + motion evidence covering anticipation/impact/aftermath, peak vs idle rendering diagnostics per renderer, and any reduced-motion or budget tradeoffs to the lead for the consolidated verification pass.
