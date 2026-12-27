extends Node3D
## Roomweaver demo: generates a level from the example templates and draws
## rooms as boxes and pathways as walkways (ramps and stairs included).
## Drag with the left mouse button to orbit, scroll to zoom.

const ROLE_COLORS := {
	&"start": Color(0.35, 0.8, 0.45), &"goal": Color(0.9, 0.35, 0.3), &"boss": Color(0.9, 0.35, 0.3),
	&"finale": Color(0.9, 0.35, 0.3), &"elite": Color(0.85, 0.55, 0.35),
	&"loot": Color(0.95, 0.8, 0.3), &"shrine": Color(0.6, 0.5, 0.95), &"combat": Color(0.62, 0.66, 0.74),
}

@onready var level_root: Node3D = $Level
@onready var camera: Camera3D = $Camera3D
@onready var info: Label = %Info

var _seed := 1234
var _yaw := 0.7
var _pitch := -0.75
var _distance := 120.0
var _center := Vector3.ZERO


func _ready() -> void:
	%NewLevel.pressed.connect(func():
		_seed = randi_range(1, 1 << 30)
		_build())
	%Boss.toggled.connect(func(_on): _build())
	_build()


func _build() -> void:
	for c in level_root.get_children():
		c.queue_free()
	var boss: bool = %Boss.button_pressed
	var profile: RWGenerationProfile = RWExampleConfig.boss_profile() if boss else RWExampleConfig.normal_profile(3)
	var templates := RWExampleConfig.templates_for_depth(3)
	var gen := RWGenerator.new()
	var t0 := Time.get_ticks_usec()
	var level := gen.generate(profile, templates, _seed)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	if level == null:
		info.text = "Seed %d failed: %s" % [_seed, gen.last_report]
		return
	for room in level.rooms:
		_add_room(room)
	for pw in level.pathways:
		_add_pathway(pw)
	_center = level.bounds.get_center()
	_distance = level.bounds.size.length() * 0.7
	_update_camera()
	info.text = "Seed %d · %d rooms · %d pathways · critical path %d rooms · %.0f ms" % [
		_seed, level.rooms.size(), level.pathways.size(), level.critical_path.size(), ms]


func _add_room(room: RWRoom) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(room.size.x, 1.5, room.size.z)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ROLE_COLORS.get(room.role, Color(0.6, 0.6, 0.65))
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = room.position + Vector3(0, -0.75, 0)
	mi.rotation.y = room.yaw
	level_root.add_child(mi)
	var label := Label3D.new()
	label.text = String(room.role)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0015
	label.font_size = 28
	label.outline_size = 8
	label.position = room.position + Vector3(0, 2.5, 0)
	level_root.add_child(label)


func _add_pathway(pw: RWPathway) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.82, 0.75)
	for i in pw.points.size() - 1:
		var a := pw.points[i]
		var b := pw.points[i + 1]
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		var mesh := BoxMesh.new()
		mesh.size = Vector3(pw.width, 0.25, length)
		mesh.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		level_root.add_child(mi)
		mi.look_at_from_position((a + b) * 0.5, b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_yaw -= event.relative.x * 0.01
		_pitch = clampf(_pitch - event.relative.y * 0.01, -1.5, -0.1)
		_update_camera()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance *= 0.9
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance *= 1.1
		_update_camera()


func _update_camera() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch))
	camera.look_at_from_position(_center + dir * _distance, _center)
