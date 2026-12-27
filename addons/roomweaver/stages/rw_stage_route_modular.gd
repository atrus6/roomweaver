@tool
class_name RWStageRouteModular
extends RWStage

## Modular pathways (profile.modular): every pathway is a chain of fixed
## modules on a lattice, so a game can build it from authored pieces that are
## never stretched.
##
## Lattice: profile.module_length in x/z; heights in profile.rise_unit steps.
## Modules (each one lattice step, axis or diagonal):
##   run        axis, constant slope class c (signed: + up, - down)
##   transition axis, slope class a -> b (same sign or through 0)
##   diag       diagonal, flat
##   turn       two steps (in-leg, out-leg) with a 45 or 90 degree heading
##              change at the corner, flat (90 only from an axis heading)
## Slope class k rises profile.slope_units[k] per axis module; a transition
## a -> b rises (units[a] + units[b]) / 2.
##
## Routing: doors (on the lattice, facing an axis) get a flat stub of
## profile.stub_modules. The floor plan between the stubs is an A* search
## over (cell, heading), avoiding rooms and other pathways; then a dynamic
## programme picks each axis module's slope so the climb matches exactly. If
## the plan is too short to climb, detours through offset waypoints are tried.
##
## Output on RWPathway: points (module ends, plus transition midpoints and
## turn corners), segment_kinds, and per-module arrays (module_kinds,
## module_point, module_class_in/out, module_turn).

const DIRS : Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
		Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
## Waypoint offsets (in modules, perpendicular to the straight line) tried
## when the direct plan fails or is too short to climb.
const DETOURS : Array[int] = [0, 3, -3, 5, -5, 8, -8, 12, -12, 16, -16]
const MAX_EXPANSIONS := 8000

## Why routes failed (diagnostics for tests and tuning).
static var stats := {}


static func _note(why : String) -> void:
	stats[why] = stats.get(why, 0) + 1


func stage_name() -> String:
	return "route_modular"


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
			ctx.report.warn("dropped loop %d-%d (no modular route)" % [e.x, e.y])
			continue
		var pw := RWPathway.new()
		pw.id = lvl.pathways.size()
		pw.room_a = e.x
		pw.room_b = e.y
		pw.door_a = da.id
		pw.door_b = db.id
		pw.points = route.points
		pw.segment_kinds = route.kinds
		pw.module_kinds = route.module_kinds
		pw.module_point = route.module_point
		pw.module_class_in = route.module_class_in
		pw.module_class_out = route.module_class_out
		pw.module_turn = route.module_turn
		pw.width = ctx.profile.path_width
		pw.tags = PackedStringArray(["tree" if is_tree else "loop", "modular"])
		pw.compute_length()
		da.pathway = pw.id
		db.pathway = pw.id
		lvl.pathways.append(pw)
	return true


static func _edge_len(rooms : Array[RWRoom], e : Vector2i) -> float:
	return rooms[e.x].position.distance_to(rooms[e.y].position)


static func dir_index(v : Vector3) -> int:
	var f := Vector2(v.x, v.z)
	if f.length_squared() < 1e-6:
		return -1
	var a := atan2(f.y, f.x)
	var k := int(round(a / (PI / 4.0)))
	if absf(a - k * PI / 4.0) > deg_to_rad(5.0):
		return -1
	return posmod(k, 8)


static func cell_of(p : Vector3, l : float) -> Vector2i:
	return Vector2i(int(round(p.x / l)), int(round(p.z / l)))


func _route(ctx : RWContext, e : Vector2i, da : RWDoor, db : RWDoor) -> Dictionary:
	var p := ctx.profile
	var l := p.module_length
	var a0 := cell_of(da.position, l)
	var b0 := cell_of(db.position, l)
	var ha := int(round(da.position.y / p.rise_unit))
	var hb := int(round(db.position.y / p.rise_unit))
	var dir_a := dir_index(da.normal)
	var dir_b := dir_index(db.normal)
	if dir_a < 0 or dir_b < 0 or dir_a % 2 == 1 or dir_b % 2 == 1:
		_note("door not facing an axis")
		return {}
	var a1 := a0 + DIRS[dir_a] * p.stub_modules
	var b1 := b0 + DIRS[dir_b] * p.stub_modules
	var arrive := (dir_b + 4) % 8
	var blocked := _blocked(ctx, e, da.position.y, db.position.y)
	for k in range(1, p.stub_modules + 1):  # the door cell itself is on the room edge
		if blocked.has(a0 + DIRS[dir_a] * k) or blocked.has(b0 + DIRS[dir_b] * k):
			_note("stub blocked")
			return {}

	var line := Vector2(b1 - a1)
	var perp := Vector2(-line.y, line.x).normalized() if line.length_squared() > 0.0 else Vector2(DIRS[(dir_a + 2) % 8])
	var mid := (Vector2(a1) + Vector2(b1)) * 0.5
	for off in DETOURS:
		var plan : Array = []
		if off == 0:
			plan = _astar(a1, dir_a, b1, arrive, blocked, p)
			if plan.is_empty() and not (a1 == b1 and dir_a == arrive):
				_note("no direct plan")
				continue
		else:
			var w := Vector2i((mid + perp * off).round())
			if blocked.has(w):
				continue
			var first := _astar(a1, dir_a, w, -1, blocked, p)
			if first.is_empty():
				continue
			var h_mid : int = first[first.size() - 1][3]
			# The second leg keeps clear of the first (except near the waypoint).
			var blocked2 := blocked.duplicate()
			_block_leg(blocked2, a1, first, w, p)
			var second := _astar(w, h_mid, b1, arrive, blocked2, p)
			if second.is_empty() and not (w == b1 and h_mid == arrive):
				continue
			plan = first + second
		var modules := _modules(a0, dir_a, b0, dir_b, plan, p)
		if not _self_clear(modules, l, p):
			_note("crosses itself")
			continue
		if _plan_length(modules, l) > p.path_max_length:
			_note("too long")
			continue
		var classes := _profile(modules, hb - ha, p)
		if classes.is_empty():
			_note("no slope profile")
			continue
		return _emit(modules, classes, ha, p)
	_note("all detours failed")
	return {}


## Lattice cells a new pathway may not use: room footprints (with clearance)
## that overlap its height band, and the corridors of existing pathways.
func _blocked(ctx : RWContext, e : Vector2i, ya : float, yb : float) -> Dictionary:
	var p := ctx.profile
	var l := p.module_length
	var out := {}
	var lo := minf(ya, yb) - 2.0
	var hi := maxf(ya, yb) + 4.0
	for room in ctx.level.rooms:
		var own := room.id == e.x or room.id == e.y
		if not own and (room.position.y + room.size.y < lo or room.position.y - p.room_depth_below > hi):
			continue
		# Own rooms too keep the whole deck (half width) plus a margin clear of
		# the footprint; the stub leaves through the doorway cell, which the
		# stub check skips.
		var clear := (p.path_width * 0.5 + 0.5) if own else (p.path_width * 0.5 + p.path_clearance)
		var r := room.radius + clear
		var c := cell_of(room.position, l)
		var n := int(ceil(r / l)) + 1
		for i in range(-n, n + 1):
			for j in range(-n, n + 1):
				var cell := c + Vector2i(i, j)
				var w := Vector3(cell.x * l, room.position.y + 0.5, cell.y * l)
				if _in_footprint(w, room, clear):
					out[cell] = true
	var corridor := p.path_width + p.path_clearance
	for q in ctx.level.pathways:
		for k in q.points.size() - 1:
			var s0 := q.points[k]
			var s1 := q.points[k + 1]
			var steps := maxi(1, int(ceil(s0.distance_to(s1) / (l * 0.5))))
			for t in steps + 1:
				var s := s0.lerp(s1, float(t) / steps)
				var c := cell_of(s, l)
				var n := int(ceil(corridor / l))
				for i in range(-n, n + 1):
					for j in range(-n, n + 1):
						var cell := c + Vector2i(i, j)
						if Vector2(cell.x * l - s.x, cell.y * l - s.z).length() < corridor:
							out[cell] = true
	return out


static func _in_footprint(p : Vector3, room : RWRoom, clear : float) -> bool:
	var local := (p - room.position).rotated(Vector3.UP, -room.yaw)
	var hx := room.size.x * 0.5
	var hz := room.size.z * 0.5
	if room.shape == RWRoomTemplate.Shape.CIRCLE:
		return Vector2(local.x, local.z).length() < hx + clear
	return absf(local.x) < hx + clear and absf(local.z) < hz + clear


## A* over (cell, heading). Moves: one straight step, or a turn piece (two
## steps with a heading change at the corner). Returns
## [[kind, from, to, heading_out, heading_in], ...] or [] if no plan.
## goal_heading -1 = any.
static func _astar(start : Vector2i, h0 : int, goal : Vector2i, goal_heading : int, blocked : Dictionary, p : RWGenerationProfile) -> Array:
	if start == goal and (goal_heading < 0 or goal_heading == h0):
		return []
	var open : Array = [[_octile(start, goal), 0.0, start, h0]]
	var came := {}
	var best := {_key(start, h0): 0.0}
	var expansions := 0
	while not open.is_empty():
		expansions += 1
		if expansions > MAX_EXPANSIONS:
			return []
		var cur : Array = open.pop_back()
		var g : float = cur[1]
		var c : Vector2i = cur[2]
		var h : int = cur[3]
		var key := _key(c, h)
		if g > best.get(key, INF) + 1e-6:
			continue
		if c == goal and (goal_heading < 0 or h == goal_heading):
			var plan : Array = []
			var k := key
			while came.has(k):
				var step : Array = came[k]
				plan.push_front(step[1])
				k = step[0]
			return plan
		var moves : Array = []
		var n := c + DIRS[h]
		if not blocked.has(n):
			moves.append(["S", c, n, h, h, DIRS[h].length()])
		if p.allow_turns:
			for dh in [-2, -1, 1, 2]:
				if absf(dh) == 1 and not p.allow_diagonal:
					continue
				if absf(dh) == 2 and h % 2 == 1:
					continue  # 90-degree turns only from an axis heading
				var h2 := posmod(h + dh, 8)
				var corner := c + DIRS[h]
				var after := corner + DIRS[h2]
				if blocked.has(corner) or blocked.has(after):
					continue
				moves.append(["T", c, after, h2, h, DIRS[h].length() + DIRS[h2].length() + p.turn_penalty * absf(dh)])
		for m in moves:
			var ng : float = g + m[5]
			var nk := _key(m[2], m[3])
			if ng < best.get(nk, INF) - 1e-6:
				best[nk] = ng
				came[nk] = [key, m.slice(0, 5)]
				var f := ng + _octile(m[2], goal)
				_insert(open, [f, ng, m[2], m[3]])
	return []


static func _key(c : Vector2i, h : int) -> int:
	return ((c.x + 4096) * 8192 + (c.y + 4096)) * 8 + h


static func _octile(a : Vector2i, b : Vector2i) -> float:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	return maxi(dx, dy) + 0.41421356 * mini(dx, dy)


## Keep `open` sorted with the lowest f last (pop_back = best).
static func _insert(open : Array, item : Array) -> void:
	var lo := 0
	var hi := open.size()
	while lo < hi:
		@warning_ignore("integer_division")
		var mid := (lo + hi) / 2
		if open[mid][0] > item[0]:
			lo = mid + 1
		else:
			hi = mid
	open.insert(lo, item)


## The full module chain: stub out of A, the plan, stub into B.
## Each module: {kind, cells: [from, (corner,) to], heading, heading_out}.
static func _modules(a0 : Vector2i, dir_a : int, b0 : Vector2i, dir_b : int, plan : Array, p : RWGenerationProfile) -> Array:
	var out : Array = []
	var c := a0
	for k in p.stub_modules:
		out.append({"kind": "run", "cells": [c, c + DIRS[dir_a]], "heading": dir_a, "fixed": true})
		c += DIRS[dir_a]
	for m in plan:
		var from : Vector2i = m[1]
		if m[0] == "S":
			var h : int = m[3]
			out.append({"kind": "diag" if h % 2 == 1 else "run", "cells": [from, m[2]], "heading": h, "fixed": h % 2 == 1})
		else:
			var hin : int = m[4]
			out.append({"kind": "turn", "cells": [from, from + DIRS[hin], m[2]], "heading": hin, "heading_out": m[3], "fixed": true})
	var back := (dir_b + 4) % 8
	var b1 := b0 + DIRS[dir_b] * p.stub_modules
	c = b1
	for k in p.stub_modules:
		out.append({"kind": "run", "cells": [c, c + DIRS[back]], "heading": back, "fixed": true})
		c += DIRS[back]
	return out


## Mark the corridor around a planned leg as blocked, except cells within
## two modules of `keep` (where the next leg starts).
static func _block_leg(blocked : Dictionary, start : Vector2i, leg : Array, keep : Vector2i, p : RWGenerationProfile) -> void:
	var cells : Array[Vector2i] = [start]
	for m in leg:
		cells.append(m[2])
	var r := int(ceil((p.path_width + 0.5) / p.module_length))
	for c in cells:
		for i in range(-r, r + 1):
			for j in range(-r, r + 1):
				var cell := c + Vector2i(i, j)
				if Vector2(cell - keep).length() > 2.5 and Vector2(i, j).length() * p.module_length < p.path_width + 0.5:
					blocked[cell] = true


## A pathway may not cross or crowd itself: any two points more than 8 m
## apart along it must be at least a deck width plus 1 m apart in plan.
static func _self_clear(modules : Array, l : float, p : RWGenerationProfile) -> bool:
	var pts : Array[Vector2] = []
	var along : Array[float] = []
	var s := 0.0
	for m in modules:
		var cells : Array = m.cells
		if pts.is_empty():
			pts.append(Vector2(cells[0]) * l)
			along.append(0.0)
		for k in range(1, cells.size()):
			var q := Vector2(cells[k]) * l
			s += q.distance_to(pts[pts.size() - 1])
			pts.append(q)
			along.append(s)
	var min_gap := p.path_width + 1.0
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			if along[j] - along[i] > 8.0 and pts[i].distance_to(pts[j]) < min_gap:
				return false
	return true


static func _plan_length(modules : Array, l : float) -> float:
	var total := 0.0
	for m in modules:
		var cells : Array = m.cells
		for i in cells.size() - 1:
			total += Vector2(cells[i + 1] - cells[i]).length() * l
	return total


## Slope classes per module so the total rise is exactly `target` units.
## Returns [[class_in, class_out], ...] or [] if impossible.
static func _profile(modules : Array, target : int, p : RWGenerationProfile) -> Array:
	var units := p.slope_units
	var nc := units.size() - 1
	var lo := mini(0, target) - units[nc] * 2
	var hi := maxi(0, target) + units[nc] * 2
	# dp[k]: state key (class, sum) -> [cost, prev_key, class_in, class_out]
	var dp : Array = []
	var start := {_skey(0, 0): [0.0, -1, 0, 0]}
	var prev := start
	for m in modules:
		var cur := {}
		for k in prev:
			var cls_in := _scls(k)
			var sum := _ssum(k)
			var cost0 : float = prev[k][0]
			var options : Array = []
			if m.fixed:
				if cls_in == 0:
					options.append([0, 0, 0.0])
			else:
				for c2 in range(-nc, nc + 1):
					if cls_in * c2 < 0:
						continue  # up to down goes through flat
					var rise := 0
					var cost := 0.0
					if c2 == cls_in:
						rise = signi(c2) * units[absi(c2)]
						cost = 0.12 * absi(c2)
					else:
						var sgn := signi(c2) if c2 != 0 else signi(cls_in)
						@warning_ignore("integer_division")
						rise = sgn * (units[absi(cls_in)] + units[absi(c2)]) / 2
						cost = 1.0 + 0.12 * (absi(cls_in) + absi(c2)) * 0.5
					options.append([c2, rise, cost])
			for o in options:
				var ns : int = sum + o[1]
				if ns < lo or ns > hi:
					continue
				var nk := _skey(o[0], ns)
				var nc2 : float = cost0 + o[2]
				if nc2 < cur.get(nk, [INF])[0]:
					cur[nk] = [nc2, k, cls_in, o[0]]
		dp.append(cur)
		prev = cur
		if prev.is_empty():
			return []
	var end_key := _skey(0, target)
	if not prev.has(end_key):
		return []
	var out : Array = []
	out.resize(modules.size())
	var key := end_key
	for i in range(modules.size() - 1, -1, -1):
		var st : Array = dp[i][key]
		out[i] = [st[2], st[3]]
		key = st[1]
	return out


static func _skey(cls : int, sum : int) -> int:
	return (cls + 8) * 100000 + (sum + 50000)


static func _scls(k : int) -> int:
	@warning_ignore("integer_division")
	return k / 100000 - 8


static func _ssum(k : int) -> int:
	return k % 100000 - 50000


## Points, segment kinds and module arrays for the chosen modules/classes.
static func _emit(modules : Array, classes : Array, h0 : int, p : RWGenerationProfile) -> Dictionary:
	var l := p.module_length
	var u := p.rise_unit
	var units := p.slope_units
	var pts := PackedVector3Array()
	var kinds := PackedByteArray()
	var mk := PackedStringArray()
	var mp := PackedInt32Array()
	var ci := PackedInt32Array()
	var co := PackedInt32Array()
	var mt := PackedInt32Array()
	var h := h0
	var first : Vector2i = modules[0].cells[0]
	pts.append(Vector3(first.x * l, h * u, first.y * l))
	for i in modules.size():
		var m : Dictionary = modules[i]
		var c_in : int = classes[i][0]
		var c_out : int = classes[i][1]
		var cells : Array = m.cells
		mp.append(pts.size() - 1)
		ci.append(c_in)
		co.append(c_out)
		var kind : String = m.kind
		if kind == "run" and c_in != c_out:
			kind = "transition"
		mk.append(kind)
		mt.append(posmod(m.get("heading_out", m.heading) - m.heading + 4, 8) - 4 if kind == "turn" else 0)
		match kind:
			"turn":
				for k in [1, 2]:
					var c : Vector2i = cells[k]
					pts.append(Vector3(c.x * l, h * u, c.y * l))
					kinds.append(RWPathway.SegmentKind.FLAT)
			"transition":
				var a : Vector2i = cells[0]
				var b : Vector2i = cells[1]
				var sgn := signi(c_out) if c_out != 0 else signi(c_in)
				var mid := (Vector2(a) + Vector2(b)) * 0.5
				@warning_ignore("integer_division")
				h += sgn * units[absi(c_in)] / 2
				pts.append(Vector3(mid.x * l, h * u, mid.y * l))
				kinds.append(RWPathway.SegmentKind.STAIRS)
				@warning_ignore("integer_division")
				h += sgn * units[absi(c_out)] / 2
				pts.append(Vector3(b.x * l, h * u, b.y * l))
				kinds.append(RWPathway.SegmentKind.STAIRS)
			_:
				var b : Vector2i = cells[1]
				h += signi(c_in) * units[absi(c_in)]
				pts.append(Vector3(b.x * l, h * u, b.y * l))
				kinds.append(RWPathway.SegmentKind.FLAT if c_in == 0 else RWPathway.SegmentKind.STAIRS)
	return {"points": pts, "kinds": kinds, "module_kinds": mk, "module_point": mp,
		"module_class_in": ci, "module_class_out": co, "module_turn": mt}
