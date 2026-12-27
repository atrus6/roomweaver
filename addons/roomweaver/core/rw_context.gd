@tool
class_name RWContext
extends RefCounted

## Working state shared by the generation stages during one attempt.

var profile : RWGenerationProfile
var templates : Array[RWRoomTemplate] = []
var level_seed : int = 0
var attempt : int = 0
var level : RWLevel
var report : RWValidationReport

## Largest template radius; rooms are placed with this so any template fits.
var placement_radius : float = 0.0
## Candidate connections: [{a, b, cost}] with a < b.
var candidate_edges : Array = []
## Chosen connections as Vector2i(a, b), a < b.
var edges : Array[Vector2i] = []
var tree_edges : Array[Vector2i] = []
var loop_edges : Array[Vector2i] = []
## room id -> RWRoomTemplate
var room_templates : Dictionary = {}
## Vector2i edge -> [door id on edge.x's room, door id on edge.y's room]
var edge_doors : Dictionary = {}

var failure : String = ""


func _init(p_profile : RWGenerationProfile, p_templates : Array[RWRoomTemplate], p_seed : int, p_attempt : int) -> void:
	profile = p_profile
	templates = p_templates
	level_seed = p_seed
	attempt = p_attempt
	level = RWLevel.new()
	level.level_seed = p_seed
	level.attempt = p_attempt
	if profile.placement_radius > 0.0:
		placement_radius = profile.placement_radius
	else:
		for t in templates:
			placement_radius = maxf(placement_radius, t.max_radius())


## A fresh RNG for a stage; independent streams keep seeds stable when one
## stage changes. Deterministic across runs.
func rng(stage_name : String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = derive_seed(level_seed, "%s#%d" % [stage_name, attempt])
	return r


static func derive_seed(base : int, salt : String) -> int:
	# Two 32-bit string hashes combined into one 64-bit seed.
	var h1 := ("%d|%s" % [base, salt]).hash()
	var h2 := ("%s|%d|rw" % [salt, base]).hash()
	return (h1 << 32) ^ h2


func fail(stage_name : String, reason : String) -> bool:
	failure = "%s: %s" % [stage_name, reason]
	return false


static func edge_key(a : int, b : int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


func neighbours(room_id : int) -> Array[int]:
	var out : Array[int] = []
	for e in edges:
		if e.x == room_id:
			out.append(e.y)
		elif e.y == room_id:
			out.append(e.x)
	out.sort()
	return out


func degree(room_id : int) -> int:
	return neighbours(room_id).size()


## Hop distances from [param from] over [member edges]; -1 = unreachable.
func bfs(from : int) -> PackedInt32Array:
	var n := level.rooms.size()
	var dist := PackedInt32Array()
	dist.resize(n)
	dist.fill(-1)
	dist[from] = 0
	var queue : Array[int] = [from]
	var head := 0
	while head < queue.size():
		var u := queue[head]
		head += 1
		for v in neighbours(u):
			if dist[v] < 0:
				dist[v] = dist[u] + 1
				queue.append(v)
	return dist


## Shortest hop path from a to b (ties broken by lower room id).
func path(a : int, b : int) -> PackedInt32Array:
	var dist := bfs(b)
	var out := PackedInt32Array()
	if dist[a] < 0:
		return out
	var cur := a
	out.append(cur)
	while cur != b:
		var nxt := -1
		for v in neighbours(cur):
			if dist[v] == dist[cur] - 1:
				nxt = v
				break
		cur = nxt
		out.append(cur)
	return out


func is_connected_graph() -> bool:
	if level.rooms.is_empty():
		return true
	for d in bfs(0):
		if d < 0:
			return false
	return true
