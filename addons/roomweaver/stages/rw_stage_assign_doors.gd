@tool
class_name RWStageAssignDoors
extends RWStage

## Rotates each room so its sockets face its neighbours, creates a door for
## every socket, and records which door each connection uses.


func stage_name() -> String:
	return "assign_doors"


func run(ctx : RWContext) -> bool:
	var rooms := ctx.level.rooms
	for room in rooms:
		var t : RWRoomTemplate = ctx.room_templates[room.id]
		var nbrs := ctx.neighbours(room.id)
		var dirs : Array[Vector3] = []
		for n in nbrs:
			dirs.append(RWGeom.horizontal(rooms[n].position - room.position).normalized())

		var best_score := -INF
		var best_yaw := 0.0
		var best_assign : Array[int] = []
		var yaws := _candidate_yaws(t, dirs)
		if ctx.profile.modular:
			yaws = [0.0, PI * 0.5, PI, PI * 1.5]  # doors must face the lattice axes
		for yaw in yaws:
			var res := _greedy(t, yaw, dirs)
			if res.score > best_score + 1e-6:
				best_score = res.score
				best_yaw = yaw
				best_assign = res.assign
		if best_assign.size() != nbrs.size() or best_assign.has(-1):
			return ctx.fail(stage_name(), "room %d: not enough sockets" % room.id)

		room.yaw = wrapf(best_yaw, 0.0, TAU)
		for si in t.sockets.size():
			var s := t.sockets[si]
			var d := RWDoor.new()
			d.id = si
			d.room = room.id
			d.socket = si
			d.local_position = Vector3(s.position.x * room.size.x, s.position.y, s.position.z * room.size.z)
			d.local_normal = s.normal.normalized()
			d.position = room.position + d.local_position.rotated(Vector3.UP, room.yaw)
			d.normal = d.local_normal.rotated(Vector3.UP, room.yaw)
			d.width = s.width
			room.doors.append(d)

		for i in nbrs.size():
			var key := RWContext.edge_key(room.id, nbrs[i])
			var slot : Array = ctx.edge_doors.get(key, [-1, -1])
			slot[0 if room.id == key.x else 1] = best_assign[i]
			ctx.edge_doors[key] = slot
	return true


static func _candidate_yaws(t : RWRoomTemplate, dirs : Array[Vector3]) -> Array[float]:
	var out : Array[float] = []
	if t.yaw_step_deg > 0.0:
		var steps := maxi(1, int(round(360.0 / t.yaw_step_deg)))
		for k in steps:
			out.append(deg_to_rad(k * t.yaw_step_deg))
		return out
	for k in 24:
		out.append(TAU * k / 24.0)
	# Exact alignments of every socket with every neighbour direction.
	for d in dirs:
		for s in t.sockets:
			out.append(wrapf(RWGeom.heading(d) - RWGeom.heading(s.normal), 0.0, TAU))
	return out


## Greedy best-dot matching of neighbour directions to sockets at a yaw.
static func _greedy(t : RWRoomTemplate, yaw : float, dirs : Array[Vector3]) -> Dictionary:
	var pairs : Array = []
	for ni in dirs.size():
		for si in t.sockets.size():
			var n := t.sockets[si].normal.normalized().rotated(Vector3.UP, yaw)
			pairs.append([n.dot(dirs[ni]), ni, si])
	pairs.sort_custom(func(x, y): return x[0] > y[0] or (x[0] == y[0] and (x[1] < y[1] or (x[1] == y[1] and x[2] < y[2]))))
	var assign : Array[int] = []
	assign.resize(dirs.size())
	assign.fill(-1)
	var used := {}
	var score := 0.0
	for pr in pairs:
		if assign[pr[1]] != -1 or used.has(pr[2]):
			continue
		assign[pr[1]] = pr[2]
		used[pr[2]] = true
		score += pr[0]
	return {"assign": assign, "score": score}
