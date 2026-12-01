# VFX Starter Kit (Godot 4.4+)

Copy this folder into the game as `res://src/vfx/` (keep `shaders/` inside it) and adjust the `SHADER_PATH` / `SHADER_DIR` constants if you use another location.

| File | Role |
| --- | --- |
| `vfx_timeline.gd` | 5-beat timing, intensity curve, easings, audio cue crossing, real-delta helper |
| `vfx_effect.gd` | Base class: `trigger()`, `update(real_delta)`, pure `evaluate_at(t)`, `climax` / `cue_crossed` signals, reduced-motion flag |
| `vfx_geometry.gd` | Parametric meshes (beam, cone, open dome, flat ring, shard) and camera-facing strips (lightning, trails) |
| `procedural_vfx_textures.gd` | Seamless noise, flowmap, puff, star glint, HDR color ramps |
| `impact_post.gd` + `shaders/impact_post.gdshader` | Optical shockwave / impact frame / color wash on a `CanvasLayer` |
| `shaders/vfx_energy.gdshader` | Additive energy shell: fresnel, 2-phase flowmap noise, erosion, depth-softened contact rim |
| `shaders/vfx_smoke.gdshader` | Alpha-blended depth-softened billboard smoke/dust |
| `example_beam_strike.gd` | Worked layered effect (rail topology) showing the intended structure |

Wire-up in the game (once):

```gdscript
var shared := {
	"noise": ProceduralVfxTextures.make_noise(11),
	"flow": ProceduralVfxTextures.make_flowmap(12),
	"ramp": ProceduralVfxTextures.palette_ramp(Color("#1a0b2e"), Color("#ff5a1f"), Color(4.0, 3.2, 1.8)),
}
```

Rules the kit assumes: build once, update uniforms/transforms only; drive time from effect age (not `TIME`); randomness from a seeded `RandomNumberGenerator`; the `ImpactPost` and strobing parts honor `reduced_motion`; dynamic lights are pooled and zero at rest. Compile every shader once in a rendering run — headless mode never compiles them. Verified on Godot 4.7.2 (Forward+): every script parses and the energy shader, `ExampleBeamStrike`, and `ImpactPost.trigger_shockwave` ran and rendered without engine errors. `vfx_smoke.gdshader` and the energy shader also compiled without errors under the Mobile and Compatibility renderers, but those outputs were not inspected visually (confirm the `compat_depth` remap and the `use_depth = false` fallback by eye on the renderers you ship).
