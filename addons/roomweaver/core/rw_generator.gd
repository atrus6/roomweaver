@tool
class_name RWGenerator
extends RefCounted

## Generates an [RWLevel] from a profile, room templates and a seed.
##
##   var gen := RWGenerator.new()
##   var level := gen.generate(profile, templates, 1234)
##   if level == null:
##       push_error(str(gen.last_report))
##
## The same inputs always give the same level.

var stages : Array[RWStage] = []
var last_report : RWValidationReport


func _init() -> void:
	stages = default_stages()


static func default_stages() -> Array[RWStage]:
	return [
		RWStagePlaceRooms.new(),
		RWStageCandidateEdges.new(),
		RWStageSpanningTree.new(),
		RWStageStartGoal.new(),
		RWStageAssignRoles.new(),
		RWStagePickTemplates.new(),
		RWStageAssignDoors.new(),
		RWStageRoutePathways.new(),
		RWStageFinalize.new(),
	]


func generate(profile : RWGenerationProfile, templates : Array[RWRoomTemplate], level_seed : int) -> RWLevel:
	var t0 := Time.get_ticks_usec()
	last_report = RWValidationReport.new()
	if templates.is_empty():
		last_report.error("No room templates given")
		return null

	var use := stages
	if profile.modular:
		use = []
		for s in stages:
			use.append(RWStageRouteModular.new() if s is RWStageRoutePathways else s)
	for attempt in maxi(profile.max_attempts, 1):
		last_report.attempts = attempt + 1
		var ctx := RWContext.new(profile, templates, level_seed, attempt)
		ctx.report = RWValidationReport.new()
		var ok := true
		for stage in use:
			if not stage.run(ctx):
				ok = false
				last_report.attempt_failures.append("#%d %s" % [attempt, ctx.failure])
				break
		if ok and ctx.report.ok():
			last_report.warnings.append_array(ctx.report.warnings)
			last_report.generation_msec = (Time.get_ticks_usec() - t0) / 1000.0
			return ctx.level
		elif ok:
			last_report.attempt_failures.append("#%d validation: %s" % [attempt, "; ".join(ctx.report.errors)])

	last_report.error("No valid level after %d attempts" % last_report.attempts)
	last_report.generation_msec = (Time.get_ticks_usec() - t0) / 1000.0
	return null
