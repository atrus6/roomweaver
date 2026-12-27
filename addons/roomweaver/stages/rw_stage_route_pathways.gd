@tool
class_name RWStageRoutePathways
extends RWStage

## Routes a walkable pathway for every connection:
## door stub → body → door stub. The body is straight if it can climb at a
## walkable slope, bent around obstacles if needed, or a switchback when the
## climb is too steep. Segments are classified FLAT / RAMP / STAIRS, long
## stair runs get LANDING segments. Every route is checked against all rooms
## and earlier pathways. Tree connections must route (else the attempt is
## retried); loop connections that can't route are dropped.

const BEND_OFFSETS : Array[float] = [6.0, -6.0, 11.0, -11.0, 17.0, -17.0]
const SWITCHBACK_SCALES : Array[float] = [1.0, -1.0, 1.35, -1.35, 1.8, -1.8]


func stage_name() -> String:
	return "route_pathways"


func run(ctx : RWContext) -> bool:
	var lvl := ctx.level
	var rooms := lvl.rooms
	var order : Array[Vector2i] = ctx.tree_edges.duplicate()
	order.sort_custom(func(x, y): return _edge_len(rooms, x) < _edge_len(rooms, y))
	var loops : Array[Vector2i] = ctx.loop_edges.duplicate()
	loops.sort_custom(func(x, y): return _edge_len(rooms, x) < _edge_len(rooms, y))
	order.append_array(loops)

	for e in order:
		var is_tree := ctx.tree_edges.has(e)
		var slot : Array = ctx.edge_doors[e]
		var da : RWDoor = rooms[e.x].doors[slot[0]]
		var db : RWDoor = rooms[e.y].doors[slot[1]]
		var route := _route(ctx, e, da, db)
		if route.is_empty():
			if is_tree:
				return ctx.fail(stage_name(), "could not route %d-%d" % [e.x, e.y])
			ctx.edges.erase(e)
			ctx.loop_edges.erase(e)
			ctx.edge_doors.erase(e)
			ctx.report.warn("dropped loop %d-%d (no clear route)" % [e.x, e.y])
			continue

		var pw := RWPathway.new()
		pw.id = lvl.pathways.size()
		pw.room_a = e.x
		pw.room_b = e.y
		pw.door_a = da.id
		pw.door_b = db.id
		pw.points = route.points
		pw.segment_kinds = route.kinds
		pw.width = ctx.profile.path_width
		pw.tags = PackedStringArray(["tree" if is_tree else "loop"])
		pw.compute_length()
		da.pathway = pw.id
		db.pathway = pw.id
		lvl.pathways.append(pw)
	return true


static func _edge_len(rooms : Array[RWRoom], e : Vector2i) -> float:
	return rooms[e.x].position.distance_to(rooms[e.y].position)


func _route(ctx : RWContext, e : Vector2i, da : RWDoor, db : RWDoor) -> Dictionary:
	var p := ctx.profile
	var a0 := da.position
	var a1 := a0 + da.normal * p.door_stub_length
	var b0 := db.position
	var b1 := b0 + db.normal * p.door_stub_length

	var flat := RWGeom.horizontal(b1 - a1)
	var h := flat.length()
	var v := b1.y - a1.y
	var tan_max := tan(deg_to_rad(p.stairs_max_slope_deg))
	var need := absf(v) / tan_max
	var dir := flat / h if h > 1e-4 else da.normal
	var perp := dir.cross(Vector3.UP).normalized()
	var mid := (a1 + b1) * 0.5

	var options : Array = []
	if h >= need:
		options.append([])
		for d in BEND_OFFSETS:
			options.append([mid + perp * d])
	else:
		# Extra run for the landing at the bend.
		var l := need * 1.1 + p.path_width * 1.5
		var off := sqrt(maxf(l * l * 0.25 - h * h * 0.25, 0.0))
		for k in SWITCHBACK_SCALES:
			options.append([mid + perp * off * k])

	for interior in options:
		var body : Array[Vector3] = [a1]
		for q in interior:
			body.append(q)
		body.append(b1)
		if not _slopes_ok(body, p.stairs_max_slope_deg + 0.25):
			continue
		var pts : Array[Vector3] = [a0]
		pts.append_array(body)
		pts.append(b0)
		pts = _add_bend_landings(pts, p.path_width)
		if pts.is_empty() or not _slopes_ok(pts, p.stairs_max_slope_deg + 0.25):
			continue
		if _length(pts) > p.path_max_length:
			continue
		if not _clear_of_rooms(ctx, e, pts):
			continue
		if not _clear_of_pathways(ctx, e, pts):
			continue
		return _classify(p, pts)
	return {}


## Flat landings around every bend: the deck stays level for a little over
## half the path width on each side of a direction change, so sloped decks
## never overlap at a corner (which would leave a lip or a step-wall).
## Returns [] if a leg is too short to fit its landings.
static func _add_bend_landings(pts : Array[Vector3], width : float) -> Array[Vector3]:
	var reach := width * 0.5 + 0.25
	var out : Array[Vector3] = [pts[0]]
	var n := pts.size()
	for i in range(1, n - 1):
		var prev := out[out.size() - 1]
		var p := pts[i]
		var nxt := pts[i + 1]
		var d_in := RWGeom.horizontal(p - prev)
		var d_out := RWGeom.horizontal(nxt - p)
		var bend := d_in.length() > 1e-4 and d_out.length() > 1e-4 \
				and d_in.normalized().angle_to(d_out.normalized()) > deg_to_rad(1.0)
		if not bend:
			out.append(p)
			continue
		# Incoming: level stretch before the bend (unless already flat).
		if absf(p.y - prev.y) > 0.01:
			if d_in.length() < reach * 2.0:
				return []
			out.append(Vector3(p.x, p.y, p.z) - d_in.normalized() * reach)
		out.append(p)
		# Outgoing: level stretch after the bend (unless already flat).
		if absf(nxt.y - p.y) > 0.01:
			if d_out.length() < reach * 2.0:
				return []
			out.append(p + d_out.normalized() * reach)
	out.append(pts[n - 1])
	return out


static func _slopes_ok(pts : Array[Vector3], max_deg : float) -> bool:
	for i in pts.size() - 1:
		if RWGeom.slope_deg(pts[i], pts[i + 1]) > max_deg:
			return false
	return true


static func _length(pts : Array[Vector3]) -> float:
	var l := 0.0
	for i in pts.size() - 1:
		l += pts[i].distance_to(pts[i + 1])
	return l


func _clear_of_rooms(ctx : RWContext, e : Vector2i, pts : Array[Vector3]) -> bool:
	var p := ctx.profile
	# Own rooms: keep the whole deck (half width) plus a margin clear of the
	# footprint, but never more than the stub can provide.
	var own_clear := minf(p.path_width * 0.5 + 0.5, p.door_stub_length - 0.5)
	for room in ctx.level.rooms:
		var own := room.id == e.x or room.id == e.y
		# Own rooms: body only (stubs start at their doors). Others: everything.
		var first := 1 if own else 0
		var last := pts.size() - 2 if own else pts.size() - 1
		var clear := own_clear if own else p.path_clearance
		for i in range(first, last):
			if RWGeom.segment_hits_room(pts[i], pts[i + 1], room, p.room_depth_below, clear):
				return false
	return true


func _clear_of_pathways(ctx : RWContext, _e : Vector2i, pts : Array[Vector3]) -> bool:
	var p := ctx.profile
	var min_dist := p.path_width + p.path_clearance
	# The new route's body (not its stubs) against every segment of every
	# existing pathway, stubs included.
	for q in ctx.level.pathways:
		for j in q.points.size() - 1:
			for i in range(1, pts.size() - 2):
				if RWGeom.segment_segment_distance(pts[i], pts[i + 1], q.points[j], q.points[j + 1]) < min_dist:
					return false
	return true


## Segment kinds, with landings inserted into long stair runs.
static func _classify(p : RWGenerationProfile, pts : Array[Vector3]) -> Dictionary:
	var out_pts := PackedVector3Array([pts[0]])
	var kinds := PackedByteArray()
	var n := pts.size()
	for i in n - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var is_stub := i == 0 or i == n - 2
		var slope := RWGeom.slope_deg(a, b)
		if is_stub or slope < 0.5:
			out_pts.append(b)
			kinds.append(RWPathway.SegmentKind.FLAT)
		elif slope <= p.ramp_max_slope_deg:
			out_pts.append(b)
			kinds.append(RWPathway.SegmentKind.RAMP)
		else:
			_stairs_with_landings(p, a, b, out_pts, kinds)
	return {"points": out_pts, "kinds": kinds}


static func _stairs_with_landings(p : RWGenerationProfile, a : Vector3, b : Vector3,
		out_pts : PackedVector3Array, kinds : PackedByteArray) -> void:
	var rise := b.y - a.y
	var flat := RWGeom.horizontal(b - a)
	var h := flat.length()
	var pieces := maxi(1, int(ceil(absf(rise) / maxf(p.landing_every_rise, 0.1))))
	var landing_total := (pieces - 1) * p.landing_length
	var stair_h := (h - landing_total) / pieces
	var ok := pieces > 1 and stair_h > 0.0 \
			and rad_to_deg(atan(absf(rise) / pieces / stair_h)) <= p.stairs_max_slope_deg + 0.25
	if not ok:
		out_pts.append(b)
		kinds.append(RWPathway.SegmentKind.STAIRS)
		return
	var dir := flat / h
	var cur := a
	for k in pieces:
		cur = cur + dir * stair_h + Vector3(0.0, rise / pieces, 0.0)
		out_pts.append(cur)
		kinds.append(RWPathway.SegmentKind.STAIRS)
		if k < pieces - 1:
			cur = cur + dir * p.landing_length
			out_pts.append(cur)
			kinds.append(RWPathway.SegmentKind.LANDING)
	# Snap the final point exactly onto b to avoid float drift.
	out_pts[out_pts.size() - 1] = b
