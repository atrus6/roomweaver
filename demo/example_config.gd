class_name RWExampleConfig
extends RefCounted

## The game's room templates and generation profiles for roomweaver.
## Code-defined for now (easy to diff and tweak); can be exported to .tres
## once the room scenes exist and templates are generated from them.
##
## Roles: start, combat, elite, loot, shrine, finale (normal goal), boss.

const BOSS_EVERY := 5


static func is_boss_depth(depth : int) -> bool:
	return depth > 0 and depth % BOSS_EVERY == 0


## Profile for a run depth (1-based). Every 5th depth is a boss level.
static func profile_for_depth(depth : int) -> RWGenerationProfile:
	return boss_profile() if is_boss_depth(depth) else normal_profile(depth)


static func templates_for_depth(depth : int) -> Array[RWRoomTemplate]:
	var out : Array[RWRoomTemplate] = []
	for t in all_templates():
		if is_boss_depth(depth):
			if t.id == &"finale_cathedral":
				continue
		elif t.id == &"boss_arena":
			continue
		out.append(t)
	return out


static func normal_profile(depth : int = 1) -> RWGenerationProfile:
	var p := RWGenerationProfile.new()
	# Room count creeps from 8-10 toward 11-13 with depth.
	var lo := clampi(8 + (depth - 1) / 3, 8, 11)
	p.room_count = Vector2i(lo, lo + 2)
	p.critical_path_length = Vector2i(5, 10)
	p.volume = AABB(Vector3(-135, -22, -135), Vector3(270, 44, 270))
	p.placement_radius = 13.0
	p.min_room_gap = 12.0
	p.height_noise_amplitude = 16.0
	p.height_jitter = 3.0
	p.loop_chance = 0.3
	p.start_role = &"start"
	p.goal_role = &"finale"
	p.default_role = &"combat"
	p.role_rules = [
		RWRoleRule.make(&"loot", Vector2i(1, 2), RWRoleRule.Placement.DEAD_END, 0.0, 1.0, 5),
		RWRoleRule.make(&"shrine", Vector2i(0, 1), RWRoleRule.Placement.CRITICAL_PATH, 0.55, 0.9, 4),
		RWRoleRule.make(&"elite", Vector2i(0, 1), RWRoleRule.Placement.CRITICAL_PATH, 0.3, 0.75, 3),
	]
	p.path_width = 3.0
	p.path_max_length = 95.0
	p.ramp_max_slope_deg = 10.0
	p.stairs_max_slope_deg = 46.0
	p.landing_every_rise = 4.0
	p.path_clearance = 2.0
	p.door_stub_length = 4.0
	# Bridges from fixed 2 m modules (DESIGN §7): flat, ~15, ~30 and 45
	# degree stairs with transitions between every pair, 45/90 degree turns.
	# 1/12 m rise units: 15 -> 6 units (0.5 m, 14.0 deg), 30 -> 14 (1.17 m,
	# 30.3 deg), 45 -> 24 (2.0 m).
	p.modular = true
	p.module_length = 2.0
	p.rise_unit = 1.0 / 12.0
	p.slope_units = PackedInt32Array([0, 6, 14, 24])
	p.stub_modules = 2
	return p


static func boss_profile() -> RWGenerationProfile:
	var p := normal_profile(1)
	p.room_count = Vector2i(6, 8)
	p.critical_path_length = Vector2i(4, 7)
	p.goal_role = &"boss"
	p.role_rules = [
		RWRoleRule.make(&"loot", Vector2i(1, 1), RWRoleRule.Placement.DEAD_END, 0.0, 1.0, 5),
		RWRoleRule.make(&"shrine", Vector2i(1, 1), RWRoleRule.Placement.CRITICAL_PATH, 0.5, 0.95, 4),
	]
	return p


static func all_templates() -> Array[RWRoomTemplate]:
	var four := _four_sockets()
	var out : Array[RWRoomTemplate] = []
	out.append(_t(&"start_platform", RWRoomTemplate.Shape.RECT, Vector3(14, 8, 14), Vector3(14, 8, 14), four, ["start"], 1.0))
	out.append(_t(&"courtyard", RWRoomTemplate.Shape.RECT, Vector3(16, 10, 16), Vector3(22, 12, 22), four, ["combat", "elite", "loot"], 3.0))
	# Modular bridges need doors facing the lattice axes: four per room.
	out.append(_t(&"rotunda", RWRoomTemplate.Shape.CIRCLE, Vector3(16, 12, 16), Vector3(22, 14, 22), four, ["combat", "shrine", "elite"], 2.0))
	out.append(_t(&"chapel", RWRoomTemplate.Shape.RECT, Vector3(12, 14, 20), Vector3(14, 16, 24), four, ["combat", "shrine", "elite"], 2.0))
	out.append(_t(&"bell_platform", RWRoomTemplate.Shape.OCTAGON, Vector3(14, 10, 14), Vector3(16, 12, 16), four, ["loot", "shrine", "combat"], 1.5))
	var crypt := _t(&"crypt_island", RWRoomTemplate.Shape.RECT, Vector3(10, 8, 10), Vector3(12, 8, 12), _two_sockets(), ["loot", "combat"], 1.0)
	out.append(crypt)
	var finale := _t(&"finale_cathedral", RWRoomTemplate.Shape.RECT, Vector3(22, 18, 28), Vector3(28, 22, 36), four, ["finale"], 1.0)
	finale.max_per_level = 1
	out.append(finale)
	var boss := _t(&"boss_arena", RWRoomTemplate.Shape.CIRCLE, Vector3(30, 24, 30), Vector3(38, 28, 38), _four_sockets(), ["boss"], 1.0)
	boss.max_per_level = 1
	out.append(boss)
	return out


static func _t(id : StringName, shape : RWRoomTemplate.Shape, smin : Vector3, smax : Vector3,
		sockets : Array[RWDoorSocket], roles : Array, weight : float) -> RWRoomTemplate:
	var t := RWRoomTemplate.new()
	t.id = id
	t.shape = shape
	t.size_min = smin
	t.size_max = smax
	for s in sockets:
		t.sockets.append(s.duplicate())
	t.roles = PackedStringArray(roles)
	t.weight = weight
	t.yaw_step_deg = 90.0
	return t


static func _four_sockets() -> Array[RWDoorSocket]:
	return [
		RWDoorSocket.make(Vector3(0, 0, -0.5), Vector3(0, 0, -1)),
		RWDoorSocket.make(Vector3(0.5, 0, 0), Vector3(1, 0, 0)),
		RWDoorSocket.make(Vector3(0, 0, 0.5), Vector3(0, 0, 1)),
		RWDoorSocket.make(Vector3(-0.5, 0, 0), Vector3(-1, 0, 0)),
	]


static func _two_sockets() -> Array[RWDoorSocket]:
	return [
		RWDoorSocket.make(Vector3(0, 0, -0.5), Vector3(0, 0, -1)),
		RWDoorSocket.make(Vector3(0, 0, 0.5), Vector3(0, 0, 1)),
	]


static func _ring_sockets(n : int) -> Array[RWDoorSocket]:
	var out : Array[RWDoorSocket] = []
	for k in n:
		var a := TAU * k / n
		var dir := Vector3(sin(a), 0, cos(a))
		out.append(RWDoorSocket.make(dir * 0.5, dir))
	return out


static func _octagon_sockets() -> Array[RWDoorSocket]:
	# Four straight sides plus four diagonal faces (inset so they sit on the
	# octagon, inside the bounding box).
	var out := _four_sockets()
	for k in 4:
		var a := TAU * (k + 0.5) / 4.0
		var dir := Vector3(sin(a), 0, cos(a))
		out.append(RWDoorSocket.make(dir * 0.5, dir, 2.5))
	return out
