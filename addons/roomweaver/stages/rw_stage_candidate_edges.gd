@tool
class_name RWStageCandidateEdges
extends RWStage

## Candidate connections: a Gabriel graph in "cost space" (height scaled by
## vertical_cost), minus edges that are too long or pass through a room.


func stage_name() -> String:
	return "candidate_edges"


func run(ctx : RWContext) -> bool:
	var p := ctx.profile
	var rooms := ctx.level.rooms
	var n := rooms.size()
	var pts : Array[Vector3] = []
	for room in rooms:
		pts.append(Vector3(room.position.x, room.position.y * p.vertical_cost, room.position.z))

	for a in n:
		for b in range(a + 1, n):
			var mid := (pts[a] + pts[b]) * 0.5
			var half := pts[a].distance_to(pts[b]) * 0.5
			var gabriel := true
			for c in n:
				if c != a and c != b and pts[c].distance_to(mid) < half:
					gabriel = false
					break
			if not gabriel:
				continue
			var pa := rooms[a].position
			var pb := rooms[b].position
			# Rough door-to-door length.
			var span := pa.distance_to(pb) - rooms[a].radius - rooms[b].radius
			if span > p.path_max_length:
				continue
			if _blocked(ctx, a, b):
				continue
			ctx.candidate_edges.append({"a": a, "b": b, "cost": pts[a].distance_to(pts[b])})

	ctx.candidate_edges.sort_custom(_by_cost)
	# Connectivity check on candidates.
	var uf := RWUnionFind.new(n)
	for e in ctx.candidate_edges:
		uf.union(e.a, e.b)
	if uf.components() != 1:
		return ctx.fail(stage_name(), "candidate graph disconnected (%d components)" % uf.components())
	return true


static func _by_cost(x : Dictionary, y : Dictionary) -> bool:
	if x.cost != y.cost:
		return x.cost < y.cost
	return x.a * 100000 + x.b < y.a * 100000 + y.b


## True if the straight line between rooms a and b passes through another room.
static func _blocked(ctx : RWContext, a : int, b : int) -> bool:
	var rooms := ctx.level.rooms
	var pa := rooms[a].position
	var pb := rooms[b].position
	for c in rooms.size():
		if c == a or c == b:
			continue
		var rc := rooms[c]
		if RWGeom.segment_hits_cylinder(pa, pb, rc.position, rc.radius, ctx.profile.room_depth_below, 12.0, ctx.profile.path_clearance):
			return true
	return false
