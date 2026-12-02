class_name MeshFracturer
extends RefCounted

## Pure GDScript port of OpenFracture's non-Voronoi recursive half-space plane-cut algorithm.
## 1. FIFO queue starts with the source mesh.
## 2. Pop fragment -> pick random plane through its AABB center -> split triangles into top/bottom.
## 3. Collect cut-plane intersection edges -> stitch into closed 2D loop(s) -> triangulate with
##    Geometry2D.triangulate_polygon() -> write to surface 1 (inside material).
## 4. Repeat until target_count fragments are produced.

class FragMesh:
	var out_pos := PackedVector3Array()
	var out_norm := PackedVector3Array()
	var out_uv := PackedVector2Array()
	var in_pos := PackedVector3Array()
	var in_norm := PackedVector3Array()
	var in_uv := PackedVector2Array()

	func compute_aabb() -> AABB:
		var has_pt := false
		var mn := Vector3(INF, INF, INF)
		var mx := Vector3(-INF, -INF, -INF)
		for v in out_pos:
			has_pt = true
			mn = mn.min(v)
			mx = mx.max(v)
		for v in in_pos:
			has_pt = true
			mn = mn.min(v)
			mx = mx.max(v)
		if not has_pt:
			return AABB(Vector3.ZERO, Vector3.ZERO)
		return AABB(mn, mx - mn)

	func is_empty() -> bool:
		return out_pos.is_empty() and in_pos.is_empty()


static func fracture(
	source_mesh: Mesh,
	target_count: int,
	outside_mat: Material,
	inside_mat: Material,
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var root := _from_mesh(source_mesh)
	var queue: Array[FragMesh] = [root]

	var guard := 0
	var max_iters := target_count * 6
	while queue.size() < target_count and guard < max_iters:
		guard += 1
		var cur: FragMesh = queue.pop_front()
		var aabb := cur.compute_aabb()
		var center := aabb.get_center()

		var sliced := false
		for _attempt in range(4):
			var n := Vector3(
				rng.randf_range(-1.0, 1.0),
				rng.randf_range(-1.0, 1.0),
				rng.randf_range(-1.0, 1.0)
			)
			if n.length_squared() < 0.001:
				n = Vector3.UP
			n = n.normalized()

			var pair := _slice(cur, center, n)
			var top: FragMesh = pair[0]
			var bot: FragMesh = pair[1]
			if not top.is_empty() and not bot.is_empty():
				queue.push_back(top)
				queue.push_back(bot)
				sliced = true
				break

		if not sliced:
			queue.push_back(cur)

	var results: Array[Dictionary] = []
	for frag in queue:
		if frag.is_empty():
			continue
		var aabb := frag.compute_aabb()
		var center := aabb.get_center()
		var vol := maxf(aabb.size.x * aabb.size.y * aabb.size.z, 0.001)
		var arr_mesh := _to_array_mesh(frag, center, outside_mat, inside_mat)
		if arr_mesh != null:
			results.append({
				"mesh": arr_mesh,
				"center": center,
				"volume": vol,
			})
	return results


static func _from_mesh(mesh: Mesh) -> FragMesh:
	var f := FragMesh.new()
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices = arrays[Mesh.ARRAY_INDEX]

	if indices != null and indices.size() > 0:
		for i in range(0, indices.size(), 3):
			for k in range(3):
				var idx: int = indices[i + k]
				f.out_pos.append(verts[idx])
				f.out_norm.append(norms[idx] if idx < norms.size() else Vector3.UP)
				f.out_uv.append(uvs[idx] if idx < uvs.size() else Vector2.ZERO)
	else:
		for i in range(verts.size()):
			f.out_pos.append(verts[i])
			f.out_norm.append(norms[i] if i < norms.size() else Vector3.UP)
			f.out_uv.append(uvs[i] if i < uvs.size() else Vector2.ZERO)
	return f


static func _slice(src: FragMesh, origin: Vector3, normal: Vector3) -> Array:
	var top := FragMesh.new()
	var bot := FragMesh.new()
	var cut_segments: Array[PackedVector3Array] = []

	_split_surface(src.out_pos, src.out_norm, src.out_uv, origin, normal, top.out_pos, top.out_norm, top.out_uv, bot.out_pos, bot.out_norm, bot.out_uv, cut_segments)
	_split_surface(src.in_pos, src.in_norm, src.in_uv, origin, normal, top.in_pos, top.in_norm, top.in_uv, bot.in_pos, bot.in_norm, bot.in_uv, cut_segments)

	if not cut_segments.is_empty():
		_fill_cut_face(cut_segments, origin, normal, top, bot)

	return [top, bot]


static func _split_surface(
	pos: PackedVector3Array,
	norm: PackedVector3Array,
	uv: PackedVector2Array,
	origin: Vector3,
	normal: Vector3,
	top_pos: PackedVector3Array,
	top_norm: PackedVector3Array,
	top_uv: PackedVector2Array,
	bot_pos: PackedVector3Array,
	bot_norm: PackedVector3Array,
	bot_uv: PackedVector2Array,
	cut_segments: Array[PackedVector3Array]
) -> void:
	var count := pos.size()
	for i in range(0, count, 3):
		var p0 := pos[i]
		var p1 := pos[i + 1]
		var p2 := pos[i + 2]
		var n0 := norm[i]
		var n1 := norm[i + 1]
		var n2 := norm[i + 2]
		var u0 := uv[i]
		var u1 := uv[i + 1]
		var u2 := uv[i + 2]

		var d0 := (p0 - origin).dot(normal)
		var d1 := (p1 - origin).dot(normal)
		var d2 := (p2 - origin).dot(normal)

		var s0 := d0 >= 0.0
		var s1 := d1 >= 0.0
		var s2 := d2 >= 0.0

		if s0 and s1 and s2:
			_append_tri(top_pos, top_norm, top_uv, p0, p1, p2, n0, n1, n2, u0, u1, u2)
		elif not s0 and not s1 and not s2:
			_append_tri(bot_pos, bot_norm, bot_uv, p0, p1, p2, n0, n1, n2, u0, u1, u2)
		else:
			# Rotate indices so that vertex 0 is the solo vertex on its side
			var ps: Array[Vector3]
			var ns: Array[Vector3]
			var us: Array[Vector2]
			var ds: Array[float]
			var solo_above: bool

			if s0 != s1 and s0 != s2:
				ps = [p0, p1, p2]
				ns = [n0, n1, n2]
				us = [u0, u1, u2]
				ds = [d0, d1, d2]
				solo_above = s0
			elif s1 != s0 and s1 != s2:
				ps = [p1, p2, p0]
				ns = [n1, n2, n0]
				us = [u1, u2, u0]
				ds = [d1, d2, d0]
				solo_above = s1
			else:
				ps = [p2, p0, p1]
				ns = [n2, n0, n1]
				us = [u2, u0, u1]
				ds = [d2, d0, d1]
				solo_above = s2

			var t_a := ds[0] / (ds[0] - ds[1])
			var t_b := ds[0] / (ds[0] - ds[2])
			var pa := ps[0].lerp(ps[1], t_a)
			var pb := ps[0].lerp(ps[2], t_b)
			var na := ns[0].lerp(ns[1], t_a).normalized()
			var nb := ns[0].lerp(ns[2], t_b).normalized()
			var ua := us[0].lerp(us[1], t_a)
			var ub := us[0].lerp(us[2], t_b)

			if solo_above:
				_append_tri(top_pos, top_norm, top_uv, ps[0], pa, pb, ns[0], na, nb, us[0], ua, ub)
				_append_tri(bot_pos, bot_norm, bot_uv, pa, ps[1], ps[2], na, ns[1], ns[2], ua, us[1], us[2])
				_append_tri(bot_pos, bot_norm, bot_uv, pa, ps[2], pb, na, ns[2], nb, ua, us[2], ub)
			else:
				_append_tri(bot_pos, bot_norm, bot_uv, ps[0], pa, pb, ns[0], na, nb, us[0], ua, ub)
				_append_tri(top_pos, top_norm, top_uv, pa, ps[1], ps[2], na, ns[1], ns[2], ua, us[1], us[2])
				_append_tri(top_pos, top_norm, top_uv, pa, ps[2], pb, na, ns[2], nb, ua, us[2], ub)

			if pa.distance_squared_to(pb) > 1e-10:
				cut_segments.append(PackedVector3Array([pa, pb]))


static func _append_tri(
	pos: PackedVector3Array,
	norm: PackedVector3Array,
	uv: PackedVector2Array,
	p0: Vector3, p1: Vector3, p2: Vector3,
	n0: Vector3, n1: Vector3, n2: Vector3,
	u0: Vector2, u1: Vector2, u2: Vector2
) -> void:
	pos.append(p0)
	pos.append(p1)
	pos.append(p2)
	norm.append(n0)
	norm.append(n1)
	norm.append(n2)
	uv.append(u0)
	uv.append(u1)
	uv.append(u2)


static func _fill_cut_face(
	segments: Array[PackedVector3Array],
	origin: Vector3,
	normal: Vector3,
	top: FragMesh,
	bot: FragMesh
) -> void:
	# Orthonormal basis on the cut plane
	var ref_up := Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var u_axis := ref_up.cross(normal).normalized()
	var v_axis := normal.cross(u_axis).normalized()

	# Project segments to 2D
	var segs_2d: Array[Array] = []
	for seg in segments:
		var a3 := seg[0] - origin
		var b3 := seg[1] - origin
		var a2 := Vector2(a3.dot(u_axis), a3.dot(v_axis))
		var b2 := Vector2(b3.dot(u_axis), b3.dot(v_axis))
		if a2.distance_squared_to(b2) > 1e-8:
			segs_2d.append([a2, b2])

	# Stitch 2D segments into closed loops
	var loops := _stitch_loops(segs_2d)

	var uv_scale := 1.2
	for loop in loops:
		if loop.size() < 3:
			continue
		var tris := Geometry2D.triangulate_polygon(loop)
		if tris.is_empty():
			# Fallback: fan from centroid if polygon had tiny numerical degeneracy
			var centroid := Vector2.ZERO
			for pt in loop:
				centroid += pt
			centroid /= float(loop.size())
			for i in range(loop.size()):
				var a2: Vector2 = loop[i]
				var b2: Vector2 = loop[(i + 1) % loop.size()]
				_emit_cap_tri(origin, u_axis, v_axis, normal, centroid, a2, b2, uv_scale, top, bot)
		else:
			for i in range(0, tris.size(), 3):
				var a2: Vector2 = loop[tris[i]]
				var b2: Vector2 = loop[tris[i + 1]]
				var c2: Vector2 = loop[tris[i + 2]]
				_emit_cap_tri(origin, u_axis, v_axis, normal, a2, b2, c2, uv_scale, top, bot)


static func _emit_cap_tri(
	origin: Vector3,
	u_axis: Vector3,
	v_axis: Vector3,
	normal: Vector3,
	a2: Vector2, b2: Vector2, c2: Vector2,
	uv_scale: float,
	top: FragMesh,
	bot: FragMesh
) -> void:
	var p0 := origin + u_axis * a2.x + v_axis * a2.y
	var p1 := origin + u_axis * b2.x + v_axis * b2.y
	var p2 := origin + u_axis * c2.x + v_axis * c2.y

	var uv0 := a2 * uv_scale + Vector2(0.5, 0.5)
	var uv1 := b2 * uv_scale + Vector2(0.5, 0.5)
	var uv2 := c2 * uv_scale + Vector2(0.5, 0.5)

	var face_n := (p1 - p0).cross(p2 - p0)
	if face_n.length_squared() < 1e-12:
		return

	# Top slice cap faces -normal; Bottom slice cap faces +normal
	var bot_n := normal
	var top_n := -normal
	if face_n.dot(bot_n) >= 0.0:
		_append_tri(bot.in_pos, bot.in_norm, bot.in_uv, p0, p1, p2, bot_n, bot_n, bot_n, uv0, uv1, uv2)
		_append_tri(top.in_pos, top.in_norm, top.in_uv, p0, p2, p1, top_n, top_n, top_n, uv0, uv2, uv1)
	else:
		_append_tri(bot.in_pos, bot.in_norm, bot.in_uv, p0, p2, p1, bot_n, bot_n, bot_n, uv0, uv2, uv1)
		_append_tri(top.in_pos, top.in_norm, top.in_uv, p0, p1, p2, top_n, top_n, top_n, uv0, uv1, uv2)


static func _stitch_loops(segs: Array[Array]) -> Array[PackedVector2Array]:
	var used: Array[bool] = []
	used.resize(segs.size())
	used.fill(false)

	var loops: Array[PackedVector2Array] = []
	var eps_sq := 1e-5

	for start_idx in range(segs.size()):
		if used[start_idx]:
			continue
		used[start_idx] = true
		var loop := PackedVector2Array()
		var first_pt: Vector2 = segs[start_idx][0]
		var cur_pt: Vector2 = segs[start_idx][1]
		loop.append(first_pt)
		loop.append(cur_pt)

		var progressed := true
		while progressed:
			progressed = false
			var best_idx := -1
			var best_dist := eps_sq
			var flip := false
			for j in range(segs.size()):
				if used[j]:
					continue
				var d0 := cur_pt.distance_squared_to(segs[j][0])
				if d0 < best_dist:
					best_dist = d0
					best_idx = j
					flip = false
				var d1 := cur_pt.distance_squared_to(segs[j][1])
				if d1 < best_dist:
					best_dist = d1
					best_idx = j
					flip = true
			if best_idx != -1:
				used[best_idx] = true
				var next_pt: Vector2 = segs[best_idx][0] if flip else segs[best_idx][1]
				if next_pt.distance_squared_to(first_pt) < eps_sq:
					break
				loop.append(next_pt)
				cur_pt = next_pt
				progressed = true

		if loop.size() >= 3:
			loops.append(loop)
	return loops


static func _to_array_mesh(
	frag: FragMesh,
	center: Vector3,
	outside_mat: Material,
	inside_mat: Material
) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var surface_idx := 0

	if not frag.out_pos.is_empty():
		var shifted := PackedVector3Array()
		shifted.resize(frag.out_pos.size())
		for i in range(frag.out_pos.size()):
			shifted[i] = frag.out_pos[i] - center
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = shifted
		arrays[Mesh.ARRAY_NORMAL] = frag.out_norm
		arrays[Mesh.ARRAY_TEX_UV] = frag.out_uv
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if outside_mat != null:
			mesh.surface_set_material(surface_idx, outside_mat)
		surface_idx += 1

	if not frag.in_pos.is_empty():
		var shifted_in := PackedVector3Array()
		shifted_in.resize(frag.in_pos.size())
		for i in range(frag.in_pos.size()):
			shifted_in[i] = frag.in_pos[i] - center
		var arrays_in := []
		arrays_in.resize(Mesh.ARRAY_MAX)
		arrays_in[Mesh.ARRAY_VERTEX] = shifted_in
		arrays_in[Mesh.ARRAY_NORMAL] = frag.in_norm
		arrays_in[Mesh.ARRAY_TEX_UV] = frag.in_uv
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays_in)
		if inside_mat != null:
			mesh.surface_set_material(surface_idx, inside_mat)
		surface_idx += 1

	return mesh if surface_idx > 0 else null
