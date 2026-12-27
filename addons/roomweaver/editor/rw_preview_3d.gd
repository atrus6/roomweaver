@tool
class_name RWPreview3D
extends Node3D

## Editor/debug visualisation of a generated level. Rooms are slabs coloured
## by role, doors are arrows (bright = used), pathways are ribbons coloured
## by segment kind, the critical path is a gold line between room centres.
##
## Set profile + templates (or override [method _resolve_inputs]), then
## change the seed or press "Generate".

signal generated(level : RWLevel)

const KIND_COLORS := {
	RWPathway.SegmentKind.FLAT: Color(0.75, 0.75, 0.78),
	RWPathway.SegmentKind.RAMP: Color(0.45, 0.85, 0.45),
	RWPathway.SegmentKind.STAIRS: Color(1.0, 0.6, 0.2),
	RWPathway.SegmentKind.LANDING: Color(0.4, 0.6, 1.0),
}
const ROLE_COLORS := {
	&"start": Color(0.3, 0.9, 0.4),
	&"goal": Color(0.95, 0.25, 0.25),
	&"finale": Color(0.95, 0.25, 0.25),
	&"boss": Color(0.7, 0.1, 0.4),
	&"combat": Color(0.55, 0.55, 0.6),
	&"elite": Color(0.85, 0.5, 0.15),
	&"loot": Color(0.95, 0.85, 0.2),
	&"shrine": Color(0.35, 0.7, 1.0),
}

@export var profile : RWGenerationProfile:
	set(v):
		profile = v
		_maybe_regenerate()
@export var templates : Array[RWRoomTemplate] = []:
	set(v):
		templates = v
		_maybe_regenerate()
@export var level_seed : int = 1:
	set(v):
		level_seed = v
		_maybe_regenerate()
@export var auto_regenerate : bool = true
@export var show_labels : bool = true:
	set(v):
		show_labels = v
		_maybe_regenerate()
@warning_ignore("unused_private_class_variable")
@export_tool_button("Generate") var _generate_button = generate
@warning_ignore("unused_private_class_variable")
@export_tool_button("Re-roll seed") var _reroll_button = reroll
@warning_ignore("unused_private_class_variable")
@export_tool_button("Export JSON to user://") var _export_button = export_json

var level : RWLevel
var report : RWValidationReport
var _root : Node3D


func _ready() -> void:
	generate()


func reroll() -> void:
	level_seed = randi()


func generate() -> void:
	if not is_inside_tree():
		return
	var inputs := _resolve_inputs()
	_clear()
	if inputs.is_empty():
		return
	var gen := RWGenerator.new()
	level = gen.generate(inputs.profile, inputs.templates, level_seed)
	report = gen.last_report
	if level == null:
		push_warning("Roomweaver: seed %d failed\n%s" % [level_seed, str(report)])
		return
	_draw_level(level)
	generated.emit(level)


func export_json() -> void:
	if not level:
		return
	var path := "user://roomweaver_seed_%d.json" % level_seed
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(level.to_json())
	print("Roomweaver: exported ", ProjectSettings.globalize_path(path))


## Override to supply inputs from elsewhere. Return {} to skip.
func _resolve_inputs() -> Dictionary:
	if not profile or templates.is_empty():
		return {}
	return {"profile": profile, "templates": templates}


func _maybe_regenerate() -> void:
	if auto_regenerate and is_inside_tree():
		generate.call_deferred()


func _clear() -> void:
	if _root and is_instance_valid(_root):
		_root.queue_free()
	_root = Node3D.new()
	_root.name = "_RWPreviewRoot"
	add_child(_root, false, Node.INTERNAL_MODE_BACK)


static func role_color(role : StringName) -> Color:
	if ROLE_COLORS.has(role):
		return ROLE_COLORS[role]
	var h := float(String(role).hash() % 1000) / 1000.0
	return Color.from_hsv(h, 0.6, 0.9)


func _draw_level(lvl : RWLevel) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	for room in lvl.rooms:
		_draw_room(room)

	var im := ImmediateMesh.new()
	# Pathway ribbons.
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for pw in lvl.pathways:
		for i in pw.segment_count():
			_ribbon(im, pw.points[i], pw.points[i + 1], pw.width, KIND_COLORS.get(pw.segment_kinds[i], Color.WHITE))
	im.surface_end()

	# Doors, critical path and pathway centre lines.
	im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for room in lvl.rooms:
		for d in room.doors:
			var c := Color(1, 1, 1) if d.pathway >= 0 else Color(0.35, 0.35, 0.35)
			var a := d.position + Vector3.UP * 0.3
			var b := a + d.normal * 2.0
			_line(im, a, b, c)
			var side := d.normal.cross(Vector3.UP) * 0.6
			_line(im, b, b - d.normal * 0.8 + side, c)
			_line(im, b, b - d.normal * 0.8 - side, c)
	var cp := lvl.critical_path
	for i in cp.size() - 1:
		var a := lvl.rooms[cp[i]].position + Vector3.UP * 6.0
		var b := lvl.rooms[cp[i + 1]].position + Vector3.UP * 6.0
		_line(im, a, b, Color(1.0, 0.8, 0.2))
	for pw in lvl.pathways:
		for i in pw.segment_count():
			_line(im, pw.points[i] + Vector3.UP * 0.15, pw.points[i + 1] + Vector3.UP * 0.15, Color(0.1, 0.1, 0.1))
	im.surface_end()

	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mi)


func _draw_room(room : RWRoom) -> void:
	var col := role_color(room.role)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	var slab := MeshInstance3D.new()
	if room.shape == RWRoomTemplate.Shape.CIRCLE:
		var cyl := CylinderMesh.new()
		cyl.top_radius = room.size.x * 0.5
		cyl.bottom_radius = room.size.x * 0.5
		cyl.height = 1.0
		cyl.radial_segments = 32
		slab.mesh = cyl
	else:
		var box := BoxMesh.new()
		box.size = Vector3(room.size.x, 1.0, room.size.z)
		slab.mesh = box
	slab.material_override = m
	slab.transform = Transform3D(Basis(Vector3.UP, room.yaw), room.position - Vector3(0, 0.5, 0))
	_root.add_child(slab)

	# Headroom outline.
	var ghost := StandardMaterial3D.new()
	ghost.albedo_color = Color(col, 0.08)
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost.cull_mode = BaseMaterial3D.CULL_DISABLED
	var vol := MeshInstance3D.new()
	if room.shape == RWRoomTemplate.Shape.CIRCLE:
		var vc := CylinderMesh.new()
		vc.top_radius = room.size.x * 0.5
		vc.bottom_radius = room.size.x * 0.5
		vc.height = room.size.y
		vc.radial_segments = 32
		vol.mesh = vc
	else:
		var vb := BoxMesh.new()
		vb.size = room.size
		vol.mesh = vb
	vol.material_override = ghost
	vol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vol.transform = Transform3D(Basis(Vector3.UP, room.yaw), room.position + Vector3(0, room.size.y * 0.5, 0))
	_root.add_child(vol)

	if show_labels:
		var l := Label3D.new()
		l.text = "#%d %s\n%s  d%d" % [room.id, room.role, room.template_id, room.depth]
		l.font_size = 64
		l.pixel_size = 0.03
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.outline_size = 10
		l.position = room.position + Vector3.UP * (room.size.y + 2.0)
		_root.add_child(l)


static func _line(im : ImmediateMesh, a : Vector3, b : Vector3, c : Color) -> void:
	im.surface_set_color(c)
	im.surface_add_vertex(a)
	im.surface_set_color(c)
	im.surface_add_vertex(b)


static func _ribbon(im : ImmediateMesh, a : Vector3, b : Vector3, width : float, c : Color) -> void:
	var d := RWGeom.horizontal(b - a)
	if d.length_squared() < 1e-8:
		return
	var side := d.normalized().cross(Vector3.UP) * width * 0.5
	var lift := Vector3.UP * 0.05
	var v := [a + side + lift, a - side + lift, b - side + lift, b + side + lift]
	for idx in [0, 1, 2, 0, 2, 3]:
		im.surface_set_color(c)
		im.surface_add_vertex(v[idx])
