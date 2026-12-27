@tool
class_name RWStageAssignRoles
extends RWStage

## Assigns start/goal roles, then role rules by priority, then the default
## role. Also sets each room's difficulty (0..1 progress through the level).


func stage_name() -> String:
	return "assign_roles"


func run(ctx : RWContext) -> bool:
	var rng := ctx.rng(stage_name())
	var p := ctx.profile
	var lvl := ctx.level
	var path := lvl.critical_path
	var max_depth := 1
	for room in lvl.rooms:
		max_depth = maxi(max_depth, room.depth)

	for room in lvl.rooms:
		room.role = &""
		var idx := path.find(room.id)
		if idx >= 0:
			room.difficulty = float(idx) / maxf(path.size() - 1, 1)
		else:
			room.difficulty = float(room.depth) / max_depth
	lvl.rooms[lvl.start_room].role = p.start_role
	lvl.rooms[lvl.goal_room].role = p.goal_role

	# Stable order: priority desc, then declaration order.
	var rules : Array = []
	for i in p.role_rules.size():
		rules.append([p.role_rules[i], i])
	rules.sort_custom(func(x, y): return x[0].priority > y[0].priority or (x[0].priority == y[0].priority and x[1] < y[1]))

	for pair in rules:
		var rule : RWRoleRule = pair[0]
		var candidates : Array[int] = []
		for room in lvl.rooms:
			if room.role != &"" or not _matches(ctx, rule, room):
				continue
			candidates.append(room.id)
		var want := rng.randi_range(rule.count.x, rule.count.y)
		if candidates.size() < rule.count.x:
			return ctx.fail(stage_name(), "role '%s' needs %d room(s), only %d eligible" % [rule.role, rule.count.x, candidates.size()])
		_shuffle(candidates, rng)
		for i in mini(want, candidates.size()):
			lvl.rooms[candidates[i]].role = rule.role

	for room in lvl.rooms:
		if room.role == &"":
			room.role = p.default_role
	return true


static func _matches(ctx : RWContext, rule : RWRoleRule, room : RWRoom) -> bool:
	var lvl := ctx.level
	if room.id == lvl.start_room or room.id == lvl.goal_room:
		return false
	if room.difficulty < rule.min_progress - 1e-6 or room.difficulty > rule.max_progress + 1e-6:
		return false
	match rule.placement:
		RWRoleRule.Placement.CRITICAL_PATH:
			return room.on_critical_path
		RWRoleRule.Placement.BRANCH:
			return not room.on_critical_path
		RWRoleRule.Placement.DEAD_END:
			return ctx.degree(room.id) == 1
		_:
			return true


static func _shuffle(arr : Array[int], rng : RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := arr[i]
		arr[i] = arr[j]
		arr[j] = t
