@tool
class_name RWStageStartGoal
extends RWStage

## Start and goal are the two rooms furthest apart (graph diameter in hops).
## The attempt is retried if the critical path length is out of range.


func stage_name() -> String:
	return "start_goal"


func run(ctx : RWContext) -> bool:
	var rng := ctx.rng(stage_name())
	var n := ctx.level.rooms.size()
	var best := -1
	var pairs : Array[Vector2i] = []
	for a in n:
		var dist := ctx.bfs(a)
		for b in range(a + 1, n):
			if dist[b] > best:
				best = dist[b]
				pairs = [Vector2i(a, b)]
			elif dist[b] == best:
				pairs.append(Vector2i(a, b))
	if pairs.is_empty():
		return ctx.fail(stage_name(), "no room pairs")

	var pick := pairs[rng.randi_range(0, pairs.size() - 1)]
	var start := pick.x
	var goal := pick.y
	if rng.randf() < 0.5:
		start = pick.y
		goal = pick.x

	var path := ctx.path(start, goal)
	var range_ := ctx.profile.critical_path_length
	if path.size() < range_.x or path.size() > range_.y:
		return ctx.fail(stage_name(), "critical path has %d rooms, want %d..%d" % [path.size(), range_.x, range_.y])

	var lvl := ctx.level
	lvl.start_room = start
	lvl.goal_room = goal
	lvl.critical_path = path
	var depth := ctx.bfs(start)
	for room in lvl.rooms:
		room.depth = depth[room.id]
		room.on_critical_path = path.has(room.id)
	return true
