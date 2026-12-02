class_name VfxFactory
extends RefCounted
## Lightweight procedural 3D VFX for the Godot 4.7 demo:
## shockwave rings, hit sparks, delayed-swing golden glint, fire-blade aura, and slash trails.


static func spawn_shockwave(parent: Node, pos: Vector3, max_radius: float, color: Color, duration: float = 0.55) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 12
	ring.mesh = torus

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.2
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = mat

	parent.add_child(ring)
	ring.global_position = Vector3(pos.x, pos.y + 0.12, pos.z)
	ring.scale = Vector3(0.35, 0.18, 0.35)

	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(max_radius, 0.08, max_radius), duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ring.queue_free)


static func spawn_sparks(parent: Node, pos: Vector3, color: Color, amount: int = 24, burst_speed: float = 6.5) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = amount
	p.lifetime = 0.42
	p.emitting = true

	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 110.0
	pm.initial_velocity_min = burst_speed * 0.55
	pm.initial_velocity_max = burst_speed
	pm.gravity = Vector3(0, -14.0, 0)
	pm.scale_min = 0.06
	pm.scale_max = 0.15
	pm.color = color
	p.process_material = pm

	var sphere := SphereMesh.new()
	sphere.radius = 0.45
	sphere.height = 0.9
	sphere.radial_segments = 6
	sphere.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.0
	sphere.material = mat
	p.draw_pass_1 = sphere

	parent.add_child(p)
	p.global_position = pos

	var tw := p.create_tween()
	tw.tween_interval(0.75)
	tw.tween_callback(p.queue_free)


static func spawn_glint(parent: Node, target_node: Node3D, color: Color = Color(1.0, 0.82, 0.25, 1.0), duration: float = 0.55) -> void:
	if not is_instance_valid(target_node):
		return
	var star := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.64
	star.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 5.0
	star.material_override = mat

	target_node.add_child(star)
	star.position = Vector3(0.0, 1.1, 0.0)
	star.scale = Vector3(0.15, 0.15, 0.15)

	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 4.5
	light.omni_range = 4.5
	star.add_child(light)

	var tw := star.create_tween()
	tw.tween_property(star, "scale", Vector3(1.5, 0.22, 1.5), duration * 0.45).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(light, "light_energy", 7.0, duration * 0.45)
	tw.tween_property(star, "scale", Vector3(0.05, 0.05, 0.05), duration * 0.55).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, duration * 0.55)
	tw.parallel().tween_property(light, "light_energy", 0.0, duration * 0.55)
	tw.tween_callback(star.queue_free)


static func attach_blade_fire(weapon_node: Node3D) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Phase2BladeFire"
	holder.visible = false
	weapon_node.add_child(holder)

	# Glowing emissive core blade sleeve
	var glow := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.11
	cyl.height = 1.45
	glow.mesh = cyl
	glow.position = Vector3(0.0, 0.95, 0.0)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.38, 0.08, 0.65)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.05)
	mat.emission_energy_multiplier = 4.2
	glow.material_override = mat
	holder.add_child(glow)

	# Rising ember particles along the blade
	var embers := GPUParticles3D.new()
	embers.name = "Embers"
	embers.position = Vector3(0.0, 0.95, 0.0)
	embers.amount = 36
	embers.lifetime = 0.55
	embers.emitting = true

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.09, 0.68, 0.09)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.9
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3(0, 1.5, 0)
	pm.scale_min = 0.05
	pm.scale_max = 0.13
	pm.color = Color(1.0, 0.52, 0.12, 1.0)
	embers.process_material = pm

	var dot := SphereMesh.new()
	dot.radius = 0.4
	dot.height = 0.8
	dot.radial_segments = 6
	dot.rings = 4
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dmat.albedo_color = Color(1.0, 0.65, 0.15)
	dmat.emission_enabled = true
	dmat.emission = Color(1.0, 0.48, 0.08)
	dmat.emission_energy_multiplier = 4.5
	dot.material = dmat
	embers.draw_pass_1 = dot
	holder.add_child(embers)

	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.0, 0.0)
	light.light_color = Color(1.0, 0.45, 0.12)
	light.light_energy = 3.2
	light.omni_range = 5.5
	holder.add_child(light)

	return holder
