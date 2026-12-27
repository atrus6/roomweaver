@tool
class_name RWStagePickTemplates
extends RWStage

## Weighted template choice per room, filtered by role, depth, socket count
## (must have a door for every connection), max copies per level and the
## free space around the room (sizes shrink toward size_min to fit).


func stage_name() -> String:
	return "pick_templates"


func run(ctx : RWContext) -> bool:
	var rng := ctx.rng(stage_name())
	var used := {}
	# Goal and start first so scarce special templates are claimed before
	# generic rooms use up max_per_level budgets.
	var order : Array[int] = [ctx.level.goal_room, ctx.level.start_room]
	for room in ctx.level.rooms:
		if not order.has(room.id):
			order.append(room.id)

	var assigned := {}
	for id in order:
		var room := ctx.level.rooms[id]
		var deg := ctx.degree(id)
		var space := _free_radius(ctx, id, assigned)
		var pool : Array[RWRoomTemplate] = []
		var total := 0.0
		for t in ctx.templates:
			if not t.allows_role(room.role) or t.sockets.size() < deg or t.weight <= 0.0:
				continue
			if room.depth < t.min_depth or (t.max_depth >= 0 and room.depth > t.max_depth):
				continue
			if t.max_per_level >= 0 and used.get(t.id, 0) >= t.max_per_level:
				continue
			if Vector2(t.size_min.x, t.size_min.z).length() * 0.5 > space:
				continue
			pool.append(t)
			total += t.weight
		if pool.is_empty():
			return ctx.fail(stage_name(), "no template for room %d (role '%s', %d connections)" % [id, room.role, deg])

		var roll := rng.randf() * total
		var chosen := pool[pool.size() - 1]
		for t in pool:
			roll -= t.weight
			if roll <= 0.0:
				chosen = t
				break
		used[chosen.id] = used.get(chosen.id, 0) + 1

		room.template_id = chosen.id
		room.shape = chosen.shape
		room.tags = chosen.tags.duplicate()
		room.size = _fit_size(chosen, chosen.resolve_size(rng), space)
		if ctx.profile.modular:
			# Footprints in whole multiples of two modules, so face-centre
			# doors land on the lattice when the centre does.
			var q := ctx.profile.module_length * 2.0
			room.size.x = maxf(q * 2.0, floor(room.size.x / q) * q)
			room.size.z = maxf(q * 2.0, floor(room.size.z / q) * q)
		room.radius = Vector2(room.size.x, room.size.z).length() * 0.5
		ctx.room_templates[id] = chosen
		assigned[id] = true
	return true


## Largest footprint radius room [param id] can take without crowding others
## (unassigned rooms are assumed to use the placement radius).
static func _free_radius(ctx : RWContext, id : int, assigned : Dictionary) -> float:
	var p := ctx.profile
	var room := ctx.level.rooms[id]
	var best := INF
	for other in ctx.level.rooms:
		if other.id == id:
			continue
		var other_r := other.radius if assigned.has(other.id) else ctx.placement_radius
		var headroom := maxf(room.size.y, 12.0)
		if absf(other.position.y - room.position.y) >= headroom + p.room_depth_below + p.min_room_gap:
			continue
		best = minf(best, RWGeom.horizontal_distance(room.position, other.position) - other_r - p.min_room_gap)
	return best


## Shrink x/z toward the template minimum until the footprint fits.
static func _fit_size(t : RWRoomTemplate, size : Vector3, space : float) -> Vector3:
	var r := Vector2(size.x, size.z).length() * 0.5
	if r <= space:
		return size
	var lo := Vector2(t.size_min.x, t.size_min.z)
	var hi := Vector2(size.x, size.z)
	var k := 1.0
	for i in 20:
		k -= 0.05
		var s := lo.lerp(hi, maxf(k, 0.0))
		if s.length() * 0.5 <= space or k <= 0.0:
			return Vector3(s.x, size.y, s.y)
	return Vector3(lo.x, size.y, lo.y)
