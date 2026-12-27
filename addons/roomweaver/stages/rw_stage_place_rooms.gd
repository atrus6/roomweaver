@tool
class_name RWStagePlaceRooms
extends RWStage

## Places room centres inside the profile volume by dart throwing.
## Heights follow low-frequency noise (hills and valleys) plus jitter.
## Rooms use the largest template radius so any template fits later.


func stage_name() -> String:
	return "place_rooms"


func run(ctx : RWContext) -> bool:
	var p := ctx.profile
	var rng := ctx.rng(stage_name())
	var count := rng.randi_range(p.room_count.x, p.room_count.y)

	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = rng.randi()
	noise.frequency = p.height_noise_frequency

	var r := ctx.placement_radius
	var headroom := 0.0
	for t in ctx.templates:
		headroom = maxf(headroom, t.size_max.y)
	var vol := p.volume
	var cy := vol.position.y + vol.size.y * 0.5
	# Rooms must stay within reach of each other so pathways can connect them.
	var max_link := 2.0 * r + p.path_max_length * 0.6

	var placed : Array[Vector3] = []
	for i in count:
		var ok := false
		for _try in p.placement_tries_per_room:
			var x := _range(rng, vol.position.x + r, vol.end.x - r)
			var z := _range(rng, vol.position.z + r, vol.end.z - r)
			var y := cy + noise.get_noise_2d(x, z) * p.height_noise_amplitude + rng.randf_range(-p.height_jitter, p.height_jitter)
			y = clampf(y, vol.position.y, vol.end.y)
			var c := Vector3(x, y, z)
			if p.modular:
				# Room centres on the lattice, floors on whole rise units.
				var l := p.module_length
				var hs := maxf(p.room_height_step, p.rise_unit)
				c = Vector3(round(x / l) * l, round(y / hs) * hs, round(z / l) * l)
			if _fits(c, placed, r, headroom, p) and (placed.is_empty() or _nearest(c, placed) <= max_link):
				placed.append(c)
				ok = true
				break
		if not ok:
			return ctx.fail(stage_name(), "could not place room %d of %d" % [i + 1, count])

	for i in placed.size():
		var room := RWRoom.new()
		room.id = i
		room.position = placed[i]
		room.radius = r
		ctx.level.rooms.append(room)
	return true


static func _range(rng : RandomNumberGenerator, lo : float, hi : float) -> float:
	return rng.randf_range(lo, hi) if hi > lo else (lo + hi) * 0.5


static func _fits(c : Vector3, placed : Array[Vector3], r : float, headroom : float, p : RWGenerationProfile) -> bool:
	var vertical_sep := headroom + p.room_depth_below + p.min_room_gap
	for q in placed:
		if RWGeom.horizontal_distance(c, q) < 2.0 * r + p.min_room_gap and absf(c.y - q.y) < vertical_sep:
			return false
	return true


static func _nearest(c : Vector3, placed : Array[Vector3]) -> float:
	var best := INF
	for q in placed:
		best = minf(best, c.distance_to(q))
	return best
