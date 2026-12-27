@tool
class_name RWGenerationProfile
extends Resource

## Everything that shapes a generated level except the room templates.

@export_group("Rooms")
## Inclusive range of room count.
@export var room_count : Vector2i = Vector2i(7, 10)
## Inclusive range of rooms on the start→goal path (including both).
@export var critical_path_length : Vector2i = Vector2i(5, 7)
## Region room centres are placed in.
@export var volume : AABB = AABB(Vector3(-90, -20, -90), Vector3(180, 40, 180))
## Minimum air gap between room footprints (also the shortest bridge).
@export var min_room_gap : float = 10.0
## Footprint radius reserved per room during placement (0 = largest
## template). Bigger templates are only chosen where there is space.
@export var placement_radius : float = 0.0
## Space reserved below each room floor (supports, foundations).
@export var room_depth_below : float = 3.0

@export_group("Height")
## Low-frequency noise shaping room heights (hills and valleys, not scatter).
@export var height_noise_amplitude : float = 14.0
@export var height_noise_frequency : float = 0.012
## Extra random height per room on top of the noise.
@export var height_jitter : float = 3.0

@export_group("Graph")
## Chance to keep each extra (non-tree) edge, giving loops.
@export_range(0.0, 1.0, 0.01) var loop_chance : float = 0.25
## Extra cost per metre of height difference when choosing connections.
@export var vertical_cost : float = 1.5

@export_group("Roles")
@export var start_role : StringName = &"start"
@export var goal_role : StringName = &"goal"
@export var default_role : StringName = &"combat"
@export var role_rules : Array[RWRoleRule] = []

@export_group("Pathways")
@export var path_width : float = 3.0
@export var path_max_length : float = 80.0
## Slopes up to this are ramps.
@export_range(0.0, 45.0, 0.5, "suffix:°") var ramp_max_slope_deg : float = 10.0
## Slopes up to this are stairs; steeper climbs get a switchback.
@export_range(0.0, 60.0, 0.5, "suffix:°") var stairs_max_slope_deg : float = 32.0
## Insert a landing every this many metres of stair rise.
@export var landing_every_rise : float = 4.0
@export var landing_length : float = 2.0
## Minimum distance from a pathway to other rooms and pathways.
@export var path_clearance : float = 2.0
## Straight run out of each door before the pathway may turn or climb.
@export var door_stub_length : float = 3.0

@export_group("Modular pathways")
## Build pathways from fixed modules on a lattice (see RWStageRouteModular):
## rooms snap to the lattice, heights to rise_unit, sizes to 2 modules.
@export var modular : bool = false
## Lattice step in x/z (one straight module's run).
@export var module_length : float = 2.0
## Height quantum. Room floors and every module rise are whole multiples.
@export var rise_unit : float = 1.0 / 12.0
## Rise of one axis module per slope class (index 0 = flat), in rise units.
## Keep them even so transitions (the average of two classes) stay whole.
@export var slope_units : PackedInt32Array = PackedInt32Array([0, 6, 14, 24])
## Room floors snap to this height step. It must be a climb the modules can
## make exactly (a run of the gentlest stairs rises slope_units[1] per
## module and starts/ends flat), so use slope_units[1] * rise_unit.
@export var room_height_step : float = 0.5
## Flat modules straight out of each door.
@export var stub_modules : int = 2
@export var allow_turns : bool = true
## 45-degree turns and diagonal (flat) runs.
@export var allow_diagonal : bool = true
## Extra cost per 45 degrees of turning, in modules.
@export var turn_penalty : float = 3.0

@export_group("Search")
@export var max_attempts : int = 40
@export var placement_tries_per_room : int = 60


func duplicate_profile() -> RWGenerationProfile:
	return duplicate(true)
