@tool
class_name RWLevel
extends Resource

## A generated level: rooms, doors and pathways. Pure data.

@export var level_seed : int = 0
@export var attempt : int = 0
@export var rooms : Array[RWRoom] = []
@export var pathways : Array[RWPathway] = []
@export var start_room : int = -1
@export var goal_room : int = -1
@export var critical_path : PackedInt32Array = PackedInt32Array()
@export var bounds : AABB
## Free-form data for games to extend.
@export var metadata : Dictionary = {}


func get_room(id : int) -> RWRoom:
	return rooms[id] if id >= 0 and id < rooms.size() else null


func get_door(room_id : int, door_id : int) -> RWDoor:
	var r := get_room(room_id)
	if not r:
		return null
	for d in r.doors:
		if d.id == door_id:
			return d
	return null


## Room ids adjacent to [param room_id] through pathways.
func neighbours(room_id : int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for p in pathways:
		if p.room_a == room_id:
			out.append(p.room_b)
		elif p.room_b == room_id:
			out.append(p.room_a)
	return out


func compute_bounds() -> AABB:
	var b := AABB()
	var first := true
	for r in rooms:
		var rb := AABB(r.position - Vector3(r.radius, 0.0, r.radius), Vector3(r.radius * 2.0, r.size.y, r.radius * 2.0))
		b = rb if first else b.merge(rb)
		first = false
	for p in pathways:
		for pt in p.points:
			b = b.expand(pt)
	bounds = b
	return b


func to_dict() -> Dictionary:
	var rs : Array = []
	for r in rooms:
		rs.append(r.to_dict())
	var ps : Array = []
	for p in pathways:
		ps.append(p.to_dict())
	return {
		"format": "roomweaver-level", "version": 1,
		"seed": level_seed, "attempt": attempt, "rooms": rs, "pathways": ps,
		"start_room": start_room, "goal_room": goal_room,
		"critical_path": Array(critical_path),
		"bounds": {"position": v3(bounds.position), "size": v3(bounds.size)},
		"metadata": metadata,
	}


static func from_dict(d : Dictionary) -> RWLevel:
	var o := RWLevel.new()
	o.level_seed = d.seed
	o.attempt = d.get("attempt", 0)
	for r in d.rooms:
		o.rooms.append(RWRoom.from_dict(r))
	for p in d.pathways:
		o.pathways.append(RWPathway.from_dict(p))
	o.start_room = d.start_room
	o.goal_room = d.goal_room
	o.critical_path = PackedInt32Array(d.critical_path)
	o.bounds = AABB(to_v3(d.bounds.position), to_v3(d.bounds.size))
	o.metadata = d.get("metadata", {})
	return o


func to_json(indent : String = "  ") -> String:
	return JSON.stringify(to_dict(), indent, false)


static func from_json(text : String) -> RWLevel:
	var d = JSON.parse_string(text)
	return from_dict(d) if d is Dictionary else null


# JSON helpers: vectors as [x, y, z] rounded to millimetres.
static func v3(v : Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


static func to_v3(a) -> Vector3:
	return Vector3(a[0], a[1], a[2])
