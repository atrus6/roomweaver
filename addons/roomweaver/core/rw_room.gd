@tool
class_name RWRoom
extends Resource

## A placed room.

@export var id : int = -1
@export var template_id : StringName
@export var role : StringName
@export var tags : PackedStringArray = []
## Floor centre, world space.
@export var position : Vector3
## Rotation about +Y, radians.
@export var yaw : float = 0.0
## Resolved footprint (x, z) and headroom (y).
@export var size : Vector3
@export var shape : int = 0
@export var doors : Array[RWDoor] = []
## Graph distance (hops) from the start room.
@export var depth : int = 0
## 0..1 progress used for difficulty (path index ratio, or depth ratio off-path).
@export var difficulty : float = 0.0
@export var on_critical_path : bool = false
## Bounding radius of the footprint (rotation independent).
@export var radius : float = 0.0


func transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), position)


func door_count_used() -> int:
	var n := 0
	for d in doors:
		if d.pathway >= 0:
			n += 1
	return n


func to_dict() -> Dictionary:
	var ds : Array = []
	for d in doors:
		ds.append(d.to_dict())
	return {
		"id": id, "template_id": String(template_id), "role": String(role), "tags": Array(tags),
		"position": RWLevel.v3(position), "yaw": yaw, "size": RWLevel.v3(size), "shape": shape,
		"doors": ds, "depth": depth, "difficulty": difficulty,
		"on_critical_path": on_critical_path, "radius": radius,
	}


static func from_dict(d : Dictionary) -> RWRoom:
	var o := RWRoom.new()
	o.id = d.id
	o.template_id = StringName(d.template_id)
	o.role = StringName(d.role)
	o.tags = PackedStringArray(d.tags)
	o.position = RWLevel.to_v3(d.position)
	o.yaw = d.yaw
	o.size = RWLevel.to_v3(d.size)
	o.shape = d.shape
	for dd in d.doors:
		o.doors.append(RWDoor.from_dict(dd))
	o.depth = d.depth
	o.difficulty = d.difficulty
	o.on_critical_path = d.on_critical_path
	o.radius = d.radius
	return o
