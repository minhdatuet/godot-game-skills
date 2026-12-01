# Physics and Node Selection (Godot 4)

Godot ships its physics. Choosing the right node type and engine setting matters more than adding a library. Physics runs in `_physics_process` at a fixed tick (`physics/common/physics_ticks_per_second`, default 60); rendering interpolates or not, depending on settings.

## The ladder

1. **No physics — transform and overlap math.** Arcade triggers, lanes, bullets with simple distance checks, endless runners, rails, transform-driven racers. Anywhere authored feel matters more than simulation. Use `Area3D`/`Area2D` for overlap events or plain distance checks.
2. **`CharacterBody3D` / `CharacterBody2D` + `move_and_slide()`** — kinematic player and enemy movement with sliding, floor/wall detection, and moving-platform support. Default for anything the player steers directly.
3. **`RigidBody3D` / `RigidBody2D`** — real simulation: balls, crates, ragdoll pieces, pool, pinball, mini golf, stacks. Drive with forces/impulses in `_integrate_forces`, not by writing `position`.
4. **`AnimatableBody3D` / `AnimatableBody2D`** — moving platforms and doors that push bodies (move in `_physics_process`, or via `AnimationPlayer` with physics callback mode).
5. **`VehicleBody3D`** — raycast vehicle for simulation-leaning cars; arcade cars are often simpler as `CharacterBody3D`/`RigidBody3D` with custom steering.
6. **`SoftBody3D`, joints, `PhysicalBone3D` ragdolls** — only when the design needs them; they cost and destabilize.

## Engine setting

Godot 4.4+ includes **Jolt Physics** as an alternative 3D engine (`Project Settings → Physics → 3D → Physics Engine = Jolt Physics`; newer releases may default to it). Prefer Jolt for stacks, many bodies, fast bodies, and character-heavy 3D. Some properties differ between GodotPhysics and Jolt (joint nodes, soft bodies, some shape cast edge cases) — read the release notes for the installed version and set the engine explicitly in `project.godot` so every machine agrees. 2D uses Godot Physics 2D.

Third-party engines are rarely needed. If a project already depends on one, keep it behind a single wrapper system.

## Layers, masks, and groups

Name the physics layers in Project Settings (`layer_names/3d_physics/layer_1="world"`, `layer_2="player"`, `layer_3="enemy"`, `layer_4="pickup"`, `layer_5="projectile"`, `layer_6="trigger"`). A body's **layer** is what it *is*; its **mask** is what it *scans for*. Set both deliberately on every body and area — the default (layer 1, mask 1) makes everything collide with everything and hides trigger bugs. Use groups (`add_to_group("enemy")`) for gameplay queries, layers for physics.

## Colliders

Never collide against detailed visual meshes. Use primitive shapes (`BoxShape3D`, `SphereShape3D`, `CapsuleShape3D`, `CylinderShape3D`), compound shapes (several `CollisionShape3D` children), convex hulls (`MeshInstance3D → Create Convex Collision Sibling`) for props, and trimesh (`ConcavePolygonShape3D`) for **static** level geometry only. Imported glTF scenes get their own collision proxy; keep the visual mesh visual-only. Do not scale collision shapes non-uniformly; resize the shape resource instead. Do not share one mutable `Shape3D` resource between bodies whose shapes are resized at runtime.

## Triggers and sensors

`Area3D` with `monitoring = true` emits `body_entered` / `area_entered`. Common bugs: the area's **mask** does not include the target's layer; the body is on no layer; `monitorable` is false on the thing being detected (for area-to-area); signals connect in `_ready` after the overlap already exists (use `get_overlapping_bodies()` once); a fast body tunnels through a thin area. Set `CollisionShape3D.disabled` via `set_deferred("disabled", true)` when changing it inside a physics callback.

## Fast bodies

`RigidBody3D.continuous_cd = true` enables continuous collision detection for tunneling bullets and balls (cost: extra); `CharacterBody3D` tunnels less but can still miss thin walls at high speed — thicken colliders or use a ray/shape cast along the motion vector. Jolt handles fast bodies better than GodotPhysics.

## Architecture

- One physics owner per concern: player movement in the player script, projectile stepping in a projectile system, spawn/despawn in one place. Never move the same body from two scripts.
- Update order: input intents → `_physics_process` movement/forces → collisions/signals → game state → VFX/camera/UI → render. Camera follow and visual smoothing belong in `_process` (or use physics interpolation).
- Physics interpolation (`physics/common/physics_interpolation`, Godot 4.4+) removes jitter between the physics tick and a higher render rate; enable it for 3D games that move bodies in `_physics_process`, and call `reset_physics_interpolation()` after teleporting a node.
- Entities free their bodies on restart (`queue_free`), disconnect long-lived signals, and never keep references to freed nodes (`is_instance_valid`).
- Keep a debug overlay: `Debug → Visible Collision Shapes` in the editor, and for exported builds a toggle that shows body counts and contact info via `Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)`.
- Sleeping bodies save CPU; do not wake them every frame.

## Tuning

Tune in units that map to scene scale (1 unit = 1 meter in 3D), with named constants. Set friction, bounce, damping, mass, gravity scale, and layers explicitly via `PhysicsMaterial`.

- Balls, mini golf, pool, pinball: `linear_damp`/`angular_damp`, bounce, rolling friction, max velocity clamp, hole capture by an `Area3D` plus a speed threshold.
- Arcade vehicles: kinematic control logic with collision response, rather than raw simulation.
- Character controllers: capsule collider, `floor_snap_length`, `floor_max_angle`, coyote-time and jump-buffer timers, `up_direction` set deliberately.

## Failure modes

Mesh and body drift apart because both are moved · writing `position` of a `RigidBody3D` every frame (teleports, breaks simulation; use `_integrate_forces` or `PhysicsServer3D.body_set_state`) · all bodies on layer 1 · sensors silent because of masks · bodies surviving a restart · detailed imported meshes as colliders · fast projectiles tunneling · moving platforms that move visually but not physically (use `AnimatableBody3D`, move it in `_physics_process`) · jitter from camera follow in `_physics_process` while rendering above 60 Hz · time scale left at `0.05` after hitstop.

Report engine (GodotPhysics vs Jolt), tick rate, body/shape counts (`Performance` monitors), layer map, CCD bodies, sensors, and interpolation setting when physics is in scope.
