@tool
class_name RWPathway
extends Resource

## A walkable connection between two doors.
##
## [member points] is the deck centreline in world space, starting at the
## door of room_a and ending at the door of room_b. Segment i runs from
## points[i] to points[i+1] and has kind segment_kinds[i]. Any interior
## point where the direction changes should get a landing platform.

enum SegmentKind { FLAT, RAMP, STAIRS, LANDING }

@export var id : int = -1
@export var room_a : int = -1
@export var room_b : int = -1
@export var door_a : int = -1
@export var door_b : int = -1
@export var points : PackedVector3Array = PackedVector3Array()
@export var segment_kinds : PackedByteArray = PackedByteArray()
@export var width : float = 3.0
@export var length : float = 0.0
@export var tags : PackedStringArray = []
## Modular pathways only (one entry per module, see RWStageRouteModular):
## "run", "transition", "diag" or "turn"; the index into points where the
## module starts; signed slope class at its start and end (+ up, - down,
## along the pathway); for turns the heading change in 45-degree steps
## (+ = counter-clockwise seen from above in x/z, i.e. toward +z from +x).
@export var module_kinds : PackedStringArray = []
@export var module_point : PackedInt32Array = []
@export var module_class_in : PackedInt32Array = []
@export var module_class_out : PackedInt32Array = []
@export var module_turn : PackedInt32Array = []


func is_modular() -> bool:
	return not module_kinds.is_empty()


func segment_count() -> int:
	return maxi(points.size() - 1, 0)


func compute_length() -> float:
	var l := 0.0
	for i in segment_count():
		l += points[i].distance_to(points[i + 1])
	length = l
	return l


func to_dict() -> Dictionary:
	var pts : Array = []
	for p in points:
		pts.append(RWLevel.v3(p))
	return {
		"id": id, "room_a": room_a, "room_b": room_b, "door_a": door_a, "door_b": door_b,
		"points": pts, "segment_kinds": Array(segment_kinds), "width": width,
		"length": length, "tags": Array(tags),
		"module_kinds": Array(module_kinds), "module_point": Array(module_point),
		"module_class_in": Array(module_class_in), "module_class_out": Array(module_class_out),
		"module_turn": Array(module_turn),
	}


static func from_dict(d : Dictionary) -> RWPathway:
	var o := RWPathway.new()
	o.id = d.id
	o.room_a = d.room_a
	o.room_b = d.room_b
	o.door_a = d.door_a
	o.door_b = d.door_b
	for p in d.points:
		o.points.append(RWLevel.to_v3(p))
	o.segment_kinds = PackedByteArray(d.segment_kinds)
	o.width = d.width
	o.length = d.length
	o.tags = PackedStringArray(d.tags)
	o.module_kinds = PackedStringArray(d.get("module_kinds", []))
	o.module_point = PackedInt32Array(d.get("module_point", []))
	o.module_class_in = PackedInt32Array(d.get("module_class_in", []))
	o.module_class_out = PackedInt32Array(d.get("module_class_out", []))
	o.module_turn = PackedInt32Array(d.get("module_turn", []))
	return o
