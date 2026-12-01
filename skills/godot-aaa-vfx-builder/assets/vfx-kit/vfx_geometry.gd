class_name VfxGeometry
extends RefCounted
## Parametric VFX meshes and dynamic strips. Build meshes ONCE at init and share
## them; only transforms/uniforms change per frame. UVs: x runs along the
## length/around the circumference, y across (0..1), so flowmap shaders scroll
## naturally.


## Tapered tube along -Z (rail beams, lances). Rings are `segments` around.
static func beam(length: float, radius_start: float, radius_end: float, segments: int = 12, rings: int = 8) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings:
		var z0 := -length * float(r) / rings
		var z1 := -length * float(r + 1) / rings
		var r0 := lerpf(radius_start, radius_end, float(r) / rings)
		var r1 := lerpf(radius_start, radius_end, float(r + 1) / rings)
		for s in segments:
			var a0 := TAU * float(s) / segments
			var a1 := TAU * float(s + 1) / segments
			var p00 := Vector3(cos(a0) * r0, sin(a0) * r0, z0)
			var p10 := Vector3(cos(a1) * r0, sin(a1) * r0, z0)
			var p01 := Vector3(cos(a0) * r1, sin(a0) * r1, z1)
			var p11 := Vector3(cos(a1) * r1, sin(a1) * r1, z1)
			var u0 := float(s) / segments
			var u1 := float(s + 1) / segments
			var v0 := float(r) / rings
			var v1 := float(r + 1) / rings
			_tri(st, p00, p10, p11, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1))
			_tri(st, p00, p11, p01, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1))
	st.generate_normals()
	return st.commit()


## Open cone along -Z with its apex at the origin (breath, flame, fan sweeps).
static func cone(length: float, radius: float, segments: int = 24, rings: int = 6) -> ArrayMesh:
	return beam(length, 0.001, radius, segments, rings)


## Partial dome (cupola) opening toward -Y: shields and barriers. `arc` in radians
## of the polar angle covered (PI * 0.5 = hemisphere).
static func open_dome(radius: float, arc: float = PI * 0.5, segments: int = 32, rings: int = 12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings:
		var t0 := arc * float(r) / rings
		var t1 := arc * float(r + 1) / rings
		for s in segments:
			var a0 := TAU * float(s) / segments
			var a1 := TAU * float(s + 1) / segments
			var p00 := _sphere(radius, t0, a0)
			var p10 := _sphere(radius, t0, a1)
			var p01 := _sphere(radius, t1, a0)
			var p11 := _sphere(radius, t1, a1)
			var u0 := float(s) / segments
			var u1 := float(s + 1) / segments
			var v0 := float(r) / rings
			var v1 := float(r + 1) / rings
			_tri(st, p00, p11, p10, Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0))
			_tri(st, p00, p01, p11, Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1))
	st.generate_normals()
	return st.commit()


## Flat ring on the XZ plane (telegraphs, shockwave rims). Thin by design.
static func flat_ring(inner: float, outer: float, segments: int = 48) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in segments:
		var a0 := TAU * float(s) / segments
		var a1 := TAU * float(s + 1) / segments
		var i0 := Vector3(cos(a0) * inner, 0.0, sin(a0) * inner)
		var i1 := Vector3(cos(a1) * inner, 0.0, sin(a1) * inner)
		var o0 := Vector3(cos(a0) * outer, 0.0, sin(a0) * outer)
		var o1 := Vector3(cos(a1) * outer, 0.0, sin(a1) * outer)
		var u0 := float(s) / segments
		var u1 := float(s + 1) / segments
		_tri(st, i0, o1, o0, Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0))
		_tri(st, i0, i1, o1, Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0))
	st.generate_normals()
	return st.commit()


## Faceted shard (debris, crystals). Deterministic from `rng`.
static func shard(rng: RandomNumberGenerator, size: float = 0.3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(rng.randf_range(-0.1, 0.1), size * rng.randf_range(0.9, 1.4), rng.randf_range(-0.1, 0.1))
	var bottom := Vector3(0.0, -size * rng.randf_range(0.4, 0.8), 0.0)
	var ring: Array[Vector3] = []
	for i in 4:
		var a := TAU * float(i) / 4.0 + rng.randf_range(-0.3, 0.3)
		var radius := size * rng.randf_range(0.35, 0.6)
		ring.append(Vector3(cos(a) * radius, rng.randf_range(-0.05, 0.05) * size, sin(a) * radius))
	for i in 4:
		var a := ring[i]
		var b := ring[(i + 1) % 4]
		_tri(st, a, b, top, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1))
		_tri(st, b, a, bottom, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1))
	st.generate_normals()
	return st.commit()


## Jittered polyline from `from` to `to` for lightning; endpoints stay fixed and
## jitter tapers toward them. Re-roll at ~24 fps for the stepped look.
static func lightning_points(from: Vector3, to: Vector3, rng: RandomNumberGenerator,
		segments: int = 14, jitter: float = 0.35) -> PackedVector3Array:
	var points := PackedVector3Array()
	var axis := to - from
	var length := axis.length()
	var direction := axis / maxf(length, 1e-4)
	var side := direction.cross(Vector3.UP)
	if side.length() < 0.01:
		side = direction.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := direction.cross(side).normalized()
	for i in segments + 1:
		var t := float(i) / segments
		var taper := sin(t * PI)
		var offset := side * rng.randf_range(-1.0, 1.0) + up * rng.randf_range(-1.0, 1.0)
		points.append(from.lerp(to, t) + offset * jitter * taper)
	return points


## Camera-facing triangle strip along `points`, rebuilt each frame into an
## ImmediateMesh (few strips only). `camera_local` is the camera position in the
## mesh instance's local space (mesh_instance.to_local(camera.global_position)).
static func rebuild_strip(mesh: ImmediateMesh, points: PackedVector3Array, camera_local: Vector3,
		width: float, taper_ends: bool = true) -> void:
	mesh.clear_surfaces()
	if points.size() < 2:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var last := points.size() - 1
	for i in points.size():
		var prev := points[maxi(i - 1, 0)]
		var next := points[mini(i + 1, last)]
		var tangent := (next - prev).normalized()
		var to_camera := (camera_local - points[i]).normalized()
		var side := tangent.cross(to_camera)
		if side.length() < 1e-4:
			side = tangent.cross(Vector3.UP)
		side = side.normalized()
		var t := float(i) / last
		var w := width * (sin(t * PI) if taper_ends else 1.0) * 0.5
		mesh.surface_set_uv(Vector2(t, 0.0))
		mesh.surface_add_vertex(points[i] - side * w)
		mesh.surface_set_uv(Vector2(t, 1.0))
		mesh.surface_add_vertex(points[i] + side * w)
	mesh.surface_end()


# --- helpers -----------------------------------------------------------------------

static func _sphere(radius: float, polar: float, azimuth: float) -> Vector3:
	return Vector3(sin(polar) * cos(azimuth), -cos(polar), sin(polar) * sin(azimuth)) * radius


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_uv(uc)
	st.add_vertex(c)
