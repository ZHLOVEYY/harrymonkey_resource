class_name PotBuilder
extends RefCounted

## Builds a guaranteed-closed (watertight), outward-wound terracotta pot ArrayMesh.
## Single surface (surface 0) with clean normals and UVs.
static func build_pot_mesh(radial_segments: int = 20) -> ArrayMesh:
	# Profile points (radius, y) from bottom center to top center
	var profile: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(0.32, 0.0),
		Vector2(0.38, 0.08),
		Vector2(0.52, 0.30),
		Vector2(0.56, 0.56),
		Vector2(0.46, 0.82),
		Vector2(0.30, 0.98),
		Vector2(0.36, 1.12),
		Vector2(0.34, 1.18),
		Vector2(0.0, 1.18),
	]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var ring_count := profile.size()
	for i in range(ring_count - 1):
		var p0 := profile[i]
		var p1 := profile[i + 1]
		var v0_t := float(i) / float(ring_count - 1)
		var v1_t := float(i + 1) / float(ring_count - 1)

		for s in range(radial_segments):
			var a0 := TAU * float(s) / float(radial_segments)
			var a1 := TAU * float((s + 1) % radial_segments) / float(radial_segments)
			var u0 := float(s) / float(radial_segments)
			var u1 := float(s + 1) / float(radial_segments)

			var b0 := Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var b1 := Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var t0 := Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
			var t1 := Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)

			# Outward-facing winding (CCW when viewed from outside)
			if p0.x < 0.0001:
				# Bottom cap fan (faces -Y)
				st.set_uv(Vector2(u0, v0_t))
				st.add_vertex(b0)
				st.set_uv(Vector2(u1, v1_t))
				st.add_vertex(t1)
				st.set_uv(Vector2(u0, v1_t))
				st.add_vertex(t0)
			elif p1.x < 0.0001:
				# Top cap fan (faces +Y)
				st.set_uv(Vector2(u0, v0_t))
				st.add_vertex(b0)
				st.set_uv(Vector2(u0, v1_t))
				st.add_vertex(t0)
				st.set_uv(Vector2(u1, v0_t))
				st.add_vertex(b1)
			else:
				# Quad -> 2 triangles (outward-facing winding)
				st.set_uv(Vector2(u0, v0_t))
				st.add_vertex(b0)
				st.set_uv(Vector2(u1, v1_t))
				st.add_vertex(t1)
				st.set_uv(Vector2(u0, v1_t))
				st.add_vertex(t0)

				st.set_uv(Vector2(u0, v0_t))
				st.add_vertex(b0)
				st.set_uv(Vector2(u1, v0_t))
				st.add_vertex(b1)
				st.set_uv(Vector2(u1, v1_t))
				st.add_vertex(t1)

	st.generate_normals()
	return st.commit()
