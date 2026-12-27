@tool
class_name RWDoor
extends Resource

## A door on a placed room. Unused doors (pathway == -1) can be walled off.

@export var id : int = -1
@export var room : int = -1
## Index into the room template's socket list.
@export var socket : int = -1
## Room-local position (metres, unrotated) and outward normal.
@export var local_position : Vector3
@export var local_normal : Vector3
## World-space position (on the floor at the room edge) and outward normal.
@export var position : Vector3
@export var normal : Vector3
@export var width : float = 3.0
@export var pathway : int = -1


func to_dict() -> Dictionary:
	return {
		"id": id, "room": room, "socket": socket,
		"local_position": RWLevel.v3(local_position), "local_normal": RWLevel.v3(local_normal),
		"position": RWLevel.v3(position), "normal": RWLevel.v3(normal),
		"width": width, "pathway": pathway,
	}


static func from_dict(d : Dictionary) -> RWDoor:
	var o := RWDoor.new()
	o.id = d.id
	o.room = d.room
	o.socket = d.socket
	o.local_position = RWLevel.to_v3(d.local_position)
	o.local_normal = RWLevel.to_v3(d.local_normal)
	o.position = RWLevel.to_v3(d.position)
	o.normal = RWLevel.to_v3(d.normal)
	o.width = d.width
	o.pathway = d.pathway
	return o
