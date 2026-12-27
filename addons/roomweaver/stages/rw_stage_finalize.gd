@tool
class_name RWStageFinalize
extends RWStage

## Recomputes the critical path over the routed graph, validates the level
## (connectivity, overlaps, doors, slopes, role rules) and computes bounds.
## Validation problems are reported as errors, which reject the attempt.


func stage_name() -> String:
	return "finalize"


func run(ctx : RWContext) -> bool:
	var lvl := ctx.level
	var p := ctx.profile

	if not ctx.is_connected_graph():
		return ctx.fail(stage_name(), "graph disconnected after routing")

	lvl.critical_path = ctx.path(lvl.start_room, lvl.goal_room)
	var depth := ctx.bfs(lvl.start_room)
	for room in lvl.rooms:
		room.depth = depth[room.id]
		room.on_critical_path = lvl.critical_path.has(room.id)

	validate(lvl, p, ctx.report)
	lvl.compute_bounds()
	return true


## Standalone validator, usable on any level (e.g. one loaded from JSON).
static func validate(lvl : RWLevel, p : RWGenerationProfile, report : RWValidationReport) -> void:
	var n := lvl.rooms.size()
	if n == 0:
		report.error("no rooms")
		return

	# Room overlaps (footprint circles, with vertical separation allowed).
	for i in n:
		var a := lvl.rooms[i]
		if a.id != i:
			report.error("room index %d has id %d" % [i, a.id])
		if a.template_id == &"":
			report.error("room %d has no template" % i)
		for j in range(i + 1, n):
			var b := lvl.rooms[j]
			var horiz := RWGeom.horizontal_distance(a.position, b.position) < a.radius + b.radius
			var a_lo := a.position.y - p.room_depth_below
			var b_lo := b.position.y - p.room_depth_below
			var vert := a_lo < b.position.y + b.size.y and b_lo < a.position.y + a.size.y
			if horiz and vert:
				report.error("rooms %d and %d overlap" % [i, j])

	# Doors and pathways agree.
	for pw in lvl.pathways:
		var da := lvl.get_door(pw.room_a, pw.door_a)
		var db := lvl.get_door(pw.room_b, pw.door_b)
		if not da or not db or da.pathway != pw.id or db.pathway != pw.id:
			report.error("pathway %d door mismatch" % pw.id)
			continue
		if pw.points.size() < 2 or pw.segment_kinds.size() != pw.points.size() - 1:
			report.error("pathway %d malformed" % pw.id)
			continue
		if not pw.points[0].is_equal_approx(da.position) or not pw.points[pw.points.size() - 1].is_equal_approx(db.position):
			report.error("pathway %d does not start/end at its doors" % pw.id)
		if pw.length > p.path_max_length + 0.01:
			report.error("pathway %d too long (%.1f m)" % [pw.id, pw.length])
		for k in pw.segment_count():
			var s := RWGeom.slope_deg(pw.points[k], pw.points[k + 1])
			if s > p.stairs_max_slope_deg + 0.5:
				report.error("pathway %d segment %d too steep (%.1f°)" % [pw.id, k, s])
			if pw.segment_kinds[k] == RWPathway.SegmentKind.RAMP and s > p.ramp_max_slope_deg + 0.5:
				report.error("pathway %d segment %d ramp too steep (%.1f°)" % [pw.id, k, s])

	# Every used door belongs to exactly one pathway.
	var seen := {}
	for room in lvl.rooms:
		for d in room.doors:
			if d.pathway >= 0:
				if d.pathway >= lvl.pathways.size():
					report.error("room %d door %d references missing pathway" % [room.id, d.id])
				seen[d.pathway] = seen.get(d.pathway, 0) + 1
	for pw in lvl.pathways:
		if seen.get(pw.id, 0) != 2:
			report.error("pathway %d is referenced by %d doors" % [pw.id, seen.get(pw.id, 0)])

	# Start/goal and critical path.
	if lvl.start_room < 0 or lvl.goal_room < 0 or lvl.start_room == lvl.goal_room:
		report.error("invalid start/goal")
	if lvl.critical_path.is_empty() or lvl.critical_path[0] != lvl.start_room or lvl.critical_path[lvl.critical_path.size() - 1] != lvl.goal_room:
		report.error("critical path does not join start and goal")
	if lvl.critical_path.size() < p.critical_path_length.x:
		report.error("critical path too short (%d)" % lvl.critical_path.size())

	# Role rule minimums.
	var counts := {}
	for room in lvl.rooms:
		counts[room.role] = counts.get(room.role, 0) + 1
	for rule in p.role_rules:
		var c : int = counts.get(rule.role, 0)
		if c < rule.count.x:
			report.error("role '%s' has %d room(s), needs %d" % [rule.role, c, rule.count.x])
	if counts.get(p.goal_role, 0) < 1:
		report.error("no goal room")
	if counts.get(p.start_role, 0) < 1:
		report.error("no start room")

	# Reachability over pathways.
	var reach := {lvl.start_room: true}
	var frontier : Array[int] = [lvl.start_room]
	while not frontier.is_empty():
		var u : int = frontier.pop_back()
		for v in lvl.neighbours(u):
			if not reach.has(v):
				reach[v] = true
				frontier.append(v)
	if reach.size() != n:
		report.error("%d room(s) unreachable from start" % (n - reach.size()))
