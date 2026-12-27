@tool
class_name RWGeom
extends RefCounted

## Small deterministic geometry helpers.


static func horizontal(v : Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func horizontal_distance(a : Vector3, b : Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Closest distance between segments p1-q1 and p2-q2 (Ericson, RTCD 5.1.9).
static func segment_segment_distance(p1 : Vector3, q1 : Vector3, p2 : Vector3, q2 : Vector3) -> float:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	const EPS := 1e-9
	if a <= EPS and e <= EPS:
		return p1.distance_to(p2)
	if a <= EPS:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= EPS:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denom := a * e - b * b
			s = clampf((b * f - c * e) / denom, 0.0, 1.0) if denom > EPS else 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return (p1 + d1 * s).distance_to(p2 + d2 * t)


## True if segment a-b comes within [param clearance] of the vertical
## cylinder (centre c on the floor, radius r, spanning y in [c.y - below, c.y + above]).
static func segment_hits_cylinder(a : Vector3, b : Vector3, c : Vector3, r : float,
		below : float, above : float, clearance : float) -> bool:
	var length := a.distance_to(b)
	var steps := maxi(1, int(ceil(length / 0.5)))
	var rr := r + clearance
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		if p.y < c.y - below - clearance or p.y > c.y + above + clearance:
			continue
		if horizontal_distance(p, c) < rr:
			return true
	return false


## True if p is inside room's footprint grown by clearance (shape aware:
## circles use the x size as diameter, everything else its rotated box),
## between [param below] metres under the floor and the room's headroom.
static func point_in_room(p : Vector3, room : RWRoom, below : float, clearance : float) -> bool:
	if p.y < room.position.y - below - clearance or p.y > room.position.y + room.size.y + clearance:
		return false
	var local := (p - room.position).rotated(Vector3.UP, -room.yaw)
	var hx := room.size.x * 0.5
	var hz := room.size.z * 0.5
	if room.shape == RWRoomTemplate.Shape.CIRCLE:
		return Vector2(local.x, local.z).length() < hx + clearance
	if absf(local.x) >= hx + clearance or absf(local.z) >= hz + clearance:
		return false
	if room.shape == RWRoomTemplate.Shape.OCTAGON:
		# Regular octagon with apothem h: |x| + |z| <= h * sqrt(2).
		var h := minf(hx, hz)
		return absf(local.x) + absf(local.z) < (h + clearance) * 1.41421356
	return true


static func segment_hits_room(a : Vector3, b : Vector3, room : RWRoom, below : float, clearance : float) -> bool:
	var steps := maxi(1, int(ceil(a.distance_to(b) / 0.5)))
	for i in steps + 1:
		if point_in_room(a.lerp(b, float(i) / steps), room, below, clearance):
			return true
	return false


## Heading of a horizontal vector: rotating by yaw about +Y adds yaw.
static func heading(v : Vector3) -> float:
	return atan2(v.x, v.z)


## Slope of a segment in degrees (0 = flat).
static func slope_deg(a : Vector3, b : Vector3) -> float:
	var h := horizontal_distance(a, b)
	var v := absf(b.y - a.y)
	if h < 1e-6:
		return 90.0 if v > 1e-6 else 0.0
	return rad_to_deg(atan(v / h))
