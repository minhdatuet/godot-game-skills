# AAA VFX Architecture — Choreography, Topologies, and the Godot Glow/Depth/Post Pipeline

Design reference for real-time VFX in Godot 4.4+ (Forward+, Mobile, Compatibility).

## 1. The 5-Beat Timing Grammar

Great game VFX is music in 3D space. Flat constant-intensity effects feel amateur even with expensive shaders; deliberate contrast between **stillness**, **compression**, and **release** makes simple geometry feel explosive.

| Beat | Typical share | Visual & Motion Purpose | Key Techniques |
| --- | --- | --- | --- |
| **1. Anticipation** | 15–25% | Signals who is acting and builds energy before release. | Socket plasma core (`Marker3D`/`BoneAttachment3D`), inward suction sparks, hand/muzzle SDF sigil, rising pitch SFX. |
| **2. Telegraph** | 10–20% | Communicates *where* and *what shape* the effect covers so players can react. | Ground decal/lane quad, converging target reticle, crisp edge rim with low interior alpha. |
| **3. Pre-Impact Hold + Climax** | 5–12% | **The AAA secret**: a 50–110 ms implosion dip / silence beat immediately followed by a 1–3 frame visual peak. | Intensity curve drops toward `0` briefly, then spikes to `2.5–3.0×` HDR + 1–3 frame impact frame + radial optical shockwave + hitstop (`godot-gameplay-systems`). |
| **4. Sustained Payload** | 30–45% | Carries the signature 3D silhouette and gameplay read (damage zone, shield, beam, swarm). | Multi-layered authored geometry + 2-phase flowmap erosion + depth-softened contact rims + trails/lightning. |
| **5. Cooling Aftermath** | 15–25% | Grounds the event back into the world without popping out. | Eroding alpha dissolve (hot glowing edge → dark soot), scorch `Decal`, drifting ember/ash glints, smooth light decay to `0`. |

`VfxTimeline` in the kit encodes this grammar as pure functions of effect age.

### Intensity Curve Design

Drive every major effect from an analytical curve (or piecewise ease table) so lighting, glow, camera punch, and audio stay locked together:

- **Fast attack, expressive settle**: use `ease_out_expo` / `ease_out_back` for bursts and `ease_in_cubic` for implosion pull-ins.
- **Avoid symmetric sine fades** for impacts — impacts snap open in 30–70 ms and decay asymmetrically over 400–1200 ms.
- **Scrubbable evaluation**: prefer pure functions of effect age `t` (`evaluate_at(t)`) over frame-integrated drift wherever possible. Even pooled projectile/particle bursts can evaluate parametrically (`pos(t) = p0 + v0*t + 0.5*g*t²`), making pause, hitstop, slow-mo, and visual baselines deterministic. `GPUParticles3D` is simulated on the GPU: set `use_fixed_seed = true` and a `seed`, and freeze it with `speed_scale = 0` for paused captures.

---

## 2. Anti-"Spinning Circle" Topology Diversity Matrix

Defaults drift toward horizontal glowing rings and spherical particle clouds. Enforce structural silhouette diversity across an ability kit or enemy roster by assigning each effect a distinct geometric family from this matrix:

| Topology Family | Structural Silhouette | Best Game Uses | Signature Layer Stack |
| --- | --- | --- | --- |
| **Linear Rail / Corridor** | Long ground lane + collimated lance + chevron accelerator gates | Railguns, sniper beams, dash lanes, piercers | Tapered beam mesh + helical wrap + muzzle crescent rings + scorched lane decal |
| **Angular Cone / Wedge (45°–75°)** | Sweeping volumetric fan anchored at emitter | Flamethrowers, dragon breath, shotgun blasts, shock cones | Layered crescent flame/plasma ribbons + depth-softened smoke puffs + drifting ember glints |
| **90° Orthogonal Cage / Grid** | Hard-edged rectilinear pillars, scan planes, wireframe prisms | Sci-fi traps, cyber hacks, stasis cells, shield walls | Sharp box/frame `MultiMesh` + scrolling scanline shader + digital glitch impact frame |
| **Spline-Growth Organic Tendrils** | Rising/snaking tapered tubes with thorns or leaves | Roots, corruption, lightning-vines, tentacle snares | Progressive tube mesh (shader `grow` uniform along UV.x) + instanced petal/thorn burst + ground crack decal |
| **Catenary Chains / Tethers** | Sagging physical links binding caster/anchor to target | Grappling hooks, soul shackles, energy tethers, tow beams | `MultiMesh` chain links sampled along a sagging catenary + tension flash at lock |
| **Cresting Fluid Wave & Crown** | Sweeping asymmetric curl crest + upward splash crown | Water/lava/acid surges, tsunami slams, slime bursts | Custom bent-wave mesh + 2-phase flowmap foam + radial splash crown + foam rings |
| **Flocking / Murmuration Swarm** | 40–180 coherent instanced bodies orbiting or diving in streams | Homing missiles, insect/bird flocks, blade storms, nanites | One `MultiMeshInstance3D` (folded darts/blades) + curled spline paths + ribbon wisps |
| **Sculpted Architectural Drop** | Monolithic geometric form descending vertically onto target | Meteor/anvil slams, guillotine blades, orbital strikes, turrets | High-contrast hero VFX mesh + vertical descent trail + radial dust/debris ring + fracture cracks |
| **Curved Refractive Wall / Dome** | Asymmetric faceted shield or cupped hemisphere with glowing base seam | Forcefields, time bubbles, ward barriers, cloak fields | Open cupola / curved panel mesh + depth-fade floor seam + fresnel rim + screen-texture lens warp |
| **Gravitational Singularity** | Dark absorbing center + warped accretion disc + infalling debris | Black holes, void rifts, EMP implosions, vortex pulls | Pitch-black core + bright photon ring + orbiting `MultiMesh` debris + screen-space lensing |
| **Zigzag Fault-Line Rupture** | Jagged segmented ground fissure + erupting magma/shard slabs | Earthquakes, tectonic slams, mine chains, ice spikes | Multi-segment jagged path + raised beveled basalt/crystal slabs + localized heat-haze shimmer |
| **Stepped Fractal Arcs** | 24 fps crisp camera-facing lightning bolts jumping between nodes | Chain lightning, tesla coils, plasma overloads, short-circuits | Dynamic camera-facing strips (`ImmediateMesh`) + node sparks + stepped chromatic pulse |

---

## 3. The Godot Pipeline: Glow, Depth, and Optical Post

Godot removes most of the plumbing a hand-built web pipeline needs. What remains are deliberate settings.

### Glow (selective HDR bloom)

Set on the scene's `Environment` (Forward+ and Mobile; Compatibility support depends on the engine version — verify on the target):

- `glow_enabled = true`, `glow_hdr_threshold` about `1.0–1.3`, `glow_intensity`/`glow_strength` about `0.4–0.8`, few levels on mobile.
- Author hot pixels above 1.0 (`emission_energy_multiplier` > 1, shader `ALBEDO`/`EMISSION` > 1) so only cores, impact edges, and flares glow. Lit surfaces stay below threshold and stay crisp.
- Verify silhouettes with glow disabled first (law 1), then compare with glow on.

### Depth softening

Spatial shaders declare `uniform sampler2D depth_texture : hint_depth_texture;` and reconstruct view depth with `INV_PROJECTION_MATRIX`. No manual pre-pass or scene-graph split is needed, because transparent materials are drawn after the opaque pass that produced the depth. Notes:

- Do not combine a depth-sampling transparent material with a refraction/`hint_screen_texture` read in a way that forces extra buffer copies on mobile; each screen/depth read can cost a copy.
- Compatibility stores depth in `[0,1]` and needs `ndc_z = depth * 2.0 - 1.0` (the kit's `compat_depth` uniform).
- Low-end tiers set `use_depth = false` and rely on `depth_draw_never` + soft alpha edges.

### Optical impact post

A full-screen `ColorRect` with a `canvas_item` shader on a `CanvasLayer` samples the finished 3D frame (`hint_screen_texture`) for shockwave refraction, chromatic split, impact frames, and washes (`ImpactPost` in the kit). It is hidden while idle. For depth-aware or HDR-aware post (heat haze with depth masks, lensing before tonemapping), use a `CompositorEffect` (Forward+, 4.3+) instead — only when the simple pass cannot express the effect.

### Per-frame order

Gameplay signal → `VfxEffect.trigger()` → `update(real_delta)` each frame (real, not scaled, delta) → `ImpactPost.tick(real_delta)` → engine renders (opaque → transparent → glow → tonemap → canvas layers). Keep VFX meshes on a dedicated `VisualInstance3D` layer if the opaque-only passes (a minimap camera, a reflection probe) must not see them.

---

## 4. Mobile & Low-End Tiering

Degrade gracefully without rewriting shaders; branch on `RenderingServer.get_current_rendering_method()` and `OS.has_feature("mobile")`:

| Quality Tier | 3D scale | Depth softening | MSAA | Glow | Optical `ImpactPost` |
| --- | --- | --- | --- | --- | --- |
| **Desktop / High (Forward+)** | `1.0` | On (`use_depth`) | `2–4×` | On | Full (shockwave, aberration, impact frames) |
| **Mobile / Mid (Mobile)** | `0.75–1.0` | Optional | `0–2×` | On, fewer levels | Shockwave & color wash only |
| **Low-End / Web (Compatibility)** | `0.67–0.85` | Off (`use_depth = false`, or `compat_depth = true` if supported) | `0×` | Off or minimal | Bypassed (a one-frame `ColorRect` flash for heavy impacts) |

---

## 5. Deterministic Testing & Reduced-Motion Contract

Every VFX system integrated into a game verified with `godot-qa-release` must honor the scaffold hooks:

- **`seed_run(n)`**: seed all trajectory/lightning/shard generators and `GPUParticles3D.seed` from `RandomNumberGenerator` — never `randf()`.
- **`set_paused_for_screenshot(true)`**: freeze effect age `t` immediately and set particle `speed_scale = 0`; keep rendering so paused captures show crisp mid-climax frames.
- **`set_reduced_motion(true)`**: clamp or disable strobing impact frames (`ImpactPost.trigger_impact_frame` is a no-op), rapid chromatic aberration, and heavy camera shake while preserving readable 3D shapes, telegraphs, and color washes.
- **Named VFX states**: expose representative combat states (e.g., `vfx-anticipation`, `vfx-climax`) in `apply_test_state(name)` by calling `evaluate_at()` with a fixed `t`, so visual baselines can assert both silhouettes and post-pass integration.
