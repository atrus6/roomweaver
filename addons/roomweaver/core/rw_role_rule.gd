@tool
class_name RWRoleRule
extends Resource

## How many rooms get a role, and where in the graph they may go.

enum Placement {
	CRITICAL_PATH,  ## On the start→goal path (not start/goal themselves)
	BRANCH,         ## Off the critical path
	DEAD_END,       ## Rooms with a single connection (not start/goal)
	ANY,            ## Anywhere still unassigned
}

@export var role : StringName = &"loot"
## Inclusive min/max number of rooms. If min can't be met the attempt is retried.
@export var count : Vector2i = Vector2i(1, 1)
@export var placement : Placement = Placement.ANY
## Allowed progress range, 0 = start, 1 = goal (on-path index or depth ratio).
@export_range(0.0, 1.0, 0.01) var min_progress : float = 0.0
@export_range(0.0, 1.0, 0.01) var max_progress : float = 1.0
## Higher priority rules claim rooms first.
@export var priority : int = 0


static func make(p_role : StringName, p_count : Vector2i, p_placement : Placement,
		p_min : float = 0.0, p_max : float = 1.0, p_priority : int = 0) -> RWRoleRule:
	var r := RWRoleRule.new()
	r.role = p_role
	r.count = p_count
	r.placement = p_placement
	r.min_progress = p_min
	r.max_progress = p_max
	r.priority = p_priority
	return r
