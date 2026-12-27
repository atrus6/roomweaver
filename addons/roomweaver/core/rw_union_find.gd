@tool
class_name RWUnionFind
extends RefCounted

var _parent : PackedInt32Array


func _init(n : int) -> void:
	_parent.resize(n)
	for i in n:
		_parent[i] = i


func find(x : int) -> int:
	while _parent[x] != x:
		_parent[x] = _parent[_parent[x]]
		x = _parent[x]
	return x


## Returns true if a and b were in different sets.
func union(a : int, b : int) -> bool:
	var ra := find(a)
	var rb := find(b)
	if ra == rb:
		return false
	_parent[maxi(ra, rb)] = mini(ra, rb)
	return true


func components() -> int:
	var roots := {}
	for i in _parent.size():
		roots[find(i)] = true
	return roots.size()
