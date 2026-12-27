@tool
class_name RWDoorSocket
extends Resource

## A place on a room template where a pathway may attach.
##
## [member position] x and z are NORMALIZED to the room footprint
## (-0.5..0.5, so 0.5 is the +X edge whatever size the room resolves to);
## y is in metres above the room floor. [member normal] points outward.

@export var position : Vector3 = Vector3(0.0, 0.0, -0.5)
@export var normal : Vector3 = Vector3(0.0, 0.0, -1.0)
@export var width : float = 3.0


static func make(p_position : Vector3, p_normal : Vector3, p_width : float = 3.0) -> RWDoorSocket:
	var s := RWDoorSocket.new()
	s.position = p_position
	s.normal = p_normal.normalized()
	s.width = p_width
	return s
