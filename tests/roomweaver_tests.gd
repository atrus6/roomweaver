extends SceneTree

## Roomweaver test + batch validator (headless).
##   godot --headless --xr-mode off -s res://tests/roomweaver_tests.gd -- [seeds=1000]
## Uses the example templates and profiles in demo/example_config.gd.

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond : bool, msg : String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		_failures += 1


func _run() -> void:
	var seeds := 1000
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seeds="):
			seeds = int(a.substr(6))

	print("== determinism")
	var prof := RWExampleConfig.normal_profile(1)
	var temps := RWExampleConfig.templates_for_depth(1)
	var same := true
	for s in 50:
		var a := RWGenerator.new().generate(prof, temps, s)
		var b := RWGenerator.new().generate(prof, temps, s)
		if (a == null) != (b == null) or (a and a.to_json() != b.to_json()):
			same = false
			print("    seed %d differs" % s)
			break
	_check(same, "same seed -> identical level (50 seeds)")

	print("== json round trip")
	var lvl := RWGenerator.new().generate(prof, temps, 7)
	if lvl:
		var back := RWLevel.from_json(lvl.to_json())
		_check(back != null and back.to_json() == lvl.to_json(), "to_json/from_json round trip")
	else:
		_check(false, "seed 7 generated")

	print("== batch: normal levels (depth 1), %d seeds" % seeds)
	_batch(prof, temps, seeds, 0, 0.995)
	print("== batch: normal levels (depth 12), %d seeds" % (seeds / 2))
	_batch(RWExampleConfig.normal_profile(12), RWExampleConfig.templates_for_depth(12), seeds / 2, 100000, 0.99)
	print("== batch: boss levels, %d seeds" % (seeds * 3 / 10))
	_batch(RWExampleConfig.boss_profile(), RWExampleConfig.templates_for_depth(5), seeds * 3 / 10, 200000, 0.99)

	print("RESULT: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures else 0)


func _batch(prof : RWGenerationProfile, temps : Array[RWRoomTemplate], count : int, base : int, min_success : float) -> void:
	var ok := 0
	var invalid := 0
	var intersect := 0
	var times : Array[float] = []
	var attempts := 0
	var room_hist := {}
	var path_hist := {}
	var roles := {}
	var loops := 0
	var dropped := 0
	var path_len_sum := 0.0
	var path_count := 0
	var longest := 0.0
	var fail_reasons := {}

	for i in count:
		var s := base + i
		var gen := RWGenerator.new()
		var level := gen.generate(prof, temps, s)
		var rep := gen.last_report
		attempts += rep.attempts
		times.append(rep.generation_msec)
		for f in rep.attempt_failures:
			var key := f.split(" ", true, 2)[1] if f.split(" ").size() > 1 else f
			key = key.split(":")[0]
			fail_reasons[key] = fail_reasons.get(key, 0) + 1
		for w in rep.warnings:
			if w.begins_with("dropped loop"):
				dropped += 1
		if level == null:
			continue
		ok += 1
		var check := RWValidationReport.new()
		RWStageFinalize.validate(level, prof, check)
		if not check.ok():
			invalid += 1
			if invalid <= 3:
				print("    seed %d invalid: %s" % [s, "; ".join(check.errors)])
		if _pathways_cross_rooms(level, prof):
			intersect += 1
			if intersect <= 3:
				print("    seed %d: pathway passes through a room" % s)
		room_hist[level.rooms.size()] = room_hist.get(level.rooms.size(), 0) + 1
		path_hist[level.critical_path.size()] = path_hist.get(level.critical_path.size(), 0) + 1
		for r in level.rooms:
			roles[r.role] = roles.get(r.role, 0) + 1
		for pw in level.pathways:
			if pw.tags.has("loop"):
				loops += 1
			path_len_sum += pw.length
			path_count += 1
			longest = maxf(longest, pw.length)

	times.sort()
	var rate := float(ok) / maxf(count, 1)
	print("    success %d/%d (%.1f%%), avg attempts %.2f" % [ok, count, rate * 100.0, float(attempts) / maxf(count, 1)])
	print("    time ms: median %.1f  p95 %.1f  max %.1f" % [times[times.size() / 2], times[int(times.size() * 0.95)], times[times.size() - 1]])
	print("    rooms: %s" % _fmt(room_hist))
	print("    critical path: %s" % _fmt(path_hist))
	print("    roles: %s" % str(roles))
	print("    pathways: avg %.1f m, longest %.1f m, loops kept %d, loops dropped %d" % [path_len_sum / maxf(path_count, 1), longest, loops, dropped])
	print("    rejected attempts by stage: %s" % str(fail_reasons))
	_check(rate >= min_success, "success rate >= %.1f%%" % (min_success * 100.0))
	_check(invalid == 0, "all generated levels pass independent validation")
	_check(intersect == 0, "no pathway passes through another room")


func _pathways_cross_rooms(level : RWLevel, prof : RWGenerationProfile) -> bool:
	for pw in level.pathways:
		var n := pw.points.size()
		for room in level.rooms:
			var own := room.id == pw.room_a or room.id == pw.room_b
			var first := 1 if own else 0
			var last := n - 2 if own else n - 1
			for i in range(first, last):
				if RWGeom.segment_hits_room(pw.points[i], pw.points[i + 1], room, 0.0, 0.0):
					return true
	return false


static func _fmt(h : Dictionary) -> String:
	var keys := h.keys()
	keys.sort()
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s:%d" % [k, h[k]])
	return " ".join(parts)
