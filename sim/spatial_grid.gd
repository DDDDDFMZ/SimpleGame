class_name SpatialGrid
extends RefCounted

## Lightweight 2D spatial hash for O(N) average-case unit proximity queries
## (targeting, clustering, local avoidance, healing, splash damage).

var cell_size: float = 64.0
var _inv_cell: float = 1.0 / 64.0
var _buckets: Dictionary = {}


func _init(p_cell_size: float = 64.0) -> void:
	cell_size = maxf(8.0, p_cell_size)
	_inv_cell = 1.0 / cell_size


func clear() -> void:
	_buckets.clear()


func rebuild(units: Array) -> void:
	_buckets.clear()
	for u in units:
		if u == null or not u.alive:
			continue
		var key := _cell_key(int(floor(u.pos.x * _inv_cell)), int(floor(u.pos.y * _inv_cell)))
		if not _buckets.has(key):
			_buckets[key] = [u]
		else:
			(_buckets[key] as Array).append(u)


func query_radius(pos: Vector2, radius: float, team_filter: int = -1) -> Array:
	var result: Array = []
	var r := maxf(0.0, radius)
	var r_sq := r * r
	var min_cx := int(floor((pos.x - r) * _inv_cell))
	var max_cx := int(floor((pos.x + r) * _inv_cell))
	var min_cy := int(floor((pos.y - r) * _inv_cell))
	var max_cy := int(floor((pos.y + r) * _inv_cell))
	for cy in range(min_cy, max_cy + 1):
		for cx in range(min_cx, max_cx + 1):
			var key := _cell_key(cx, cy)
			if not _buckets.has(key):
				continue
			for u in _buckets[key]:
				if not u.alive:
					continue
				if team_filter >= 0 and u.team != team_filter:
					continue
				if u.pos.distance_squared_to(pos) <= r_sq:
					result.append(u)
	return result


func _cell_key(cx: int, cy: int) -> int:
	return ((cx + 32768) << 16) | ((cy + 32768) & 0xFFFF)
