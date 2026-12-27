@tool
class_name RWRoomTemplate
extends Resource

## A kind of room the generator may place. Supplied by the game; the
## generator only chooses, sizes, rotates and connects them.

enum Shape { RECT, CIRCLE, OCTAGON, CROSS, L, CUSTOM }

@export var id : StringName = &"room"
@export var shape : Shape = Shape.RECT
## Footprint x/z and headroom y (metres). The generator picks each axis
## within [size_min, size_max]; equal values give a fixed size.
@export var size_min : Vector3 = Vector3(16.0, 8.0, 16.0)
@export var size_max : Vector3 = Vector3(16.0, 8.0, 16.0)
@export var sockets : Array[RWDoorSocket] = []
## Roles this template may fill (empty = any role).
@export var roles : PackedStringArray = []
@export var tags : PackedStringArray = []
@export var weight : float = 1.0
## Graph depth limits from the start room (-1 = no limit).
@export var min_depth : int = 0
@export var max_depth : int = -1
## Max copies per level (-1 = unlimited).
@export var max_per_level : int = -1
## Rotation step in degrees (90 = grid aligned; 0 = any yaw).
@export var yaw_step_deg : float = 90.0


func allows_role(role : StringName) -> bool:
	return roles.is_empty() or roles.has(String(role))


## Radius of a circle containing the largest footprint, in any rotation.
func max_radius() -> float:
	return Vector2(size_max.x, size_max.z).length() * 0.5


func resolve_size(rng : RandomNumberGenerator) -> Vector3:
	return Vector3(
		rng.randf_range(size_min.x, size_max.x),
		rng.randf_range(size_min.y, size_max.y),
		rng.randf_range(size_min.z, size_max.z))
