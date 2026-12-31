class_name FormationLayout
extends RefCounted

## Pure formation ordering. Members are dictionaries with at least:
## id, attack_type, armor_type, range, body_width, body_height, station_rank.
## The returned slots are ordered front row to back row, left to right. Each
## slot contains id,row,col,lateral,depth,front.


static func is_front(member: Dictionary) -> bool:
	return String(member.get("attack_type", "")) == "melee" or String(member.get("armor_type", "")) == "heavy"


static func slot_width(members: Array, gap: float) -> float:
	var widest := 12.0
	for member in members:
		widest = maxf(widest, float(member.get("body_width", 12.0)))
	return widest + gap


static func row_depth(members: Array, gap: float) -> float:
	var deepest := 18.0
	for member in members:
		deepest = maxf(deepest, float(member.get("body_height", 18.0)))
	return deepest + gap


static func target_frontage(unit_count: int, corridor_width: float, slot_w: float, edge_margin: float, max_frontage: int, p_row_depth: float) -> int:
	var usable := maxf(0.0, corridor_width - edge_margin * 2.0)
	var corridor_cols := int(floor(usable / maxf(1.0, slot_w)))
	var square_cols := int(ceil(sqrt(maxf(1.0, float(unit_count) * p_row_depth / maxf(1.0, slot_w)))))
	return clampi(mini(corridor_cols, square_cols), 1, maxi(1, max_frontage))


static func layout(members: Array, cols: int, mode: String, station_rank: Dictionary, p_slot_w: float, p_row_depth: float, lateral_hints: Dictionary = {}) -> Array:
	if members.is_empty():
		return []
	cols = maxi(1, cols)
	var rows: Array = []
	if mode == "custom":
		var ordered := members.duplicate()
		ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ra := int(a.get("station_rank", station_rank.get(String(a.get("id", "")), 99)))
			var rb := int(b.get("station_rank", station_rank.get(String(b.get("id", "")), 99)))
			if ra == rb:
				return int(a.get("id", 0)) < int(b.get("id", 0))
			return ra < rb
		)
		rows = _chunk(ordered, cols)
	else:
		var front: Array = []
		var back: Array = []
		for member in members:
			if is_front(member):
				front.append(member)
			else:
				back.append(member)
		front.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var aa := 0 if String(a.get("armor_type", "")) == "heavy" else 1
			var bb := 0 if String(b.get("armor_type", "")) == "heavy" else 1
			if aa != bb:
				return aa < bb
			var ra := int(a.get("station_rank", station_rank.get(String(a.get("id", "")), 99)))
			var rb := int(b.get("station_rank", station_rank.get(String(b.get("id", "")), 99)))
			if ra == rb:
				return int(a.get("id", 0)) < int(b.get("id", 0))
			return ra < rb
		)
		back.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ar := float(a.get("range", 0.0))
			var br := float(b.get("range", 0.0))
			if not is_equal_approx(ar, br):
				return ar > br
			var aa := 0 if String(a.get("armor_type", "")) == "light" else 1
			var bb := 0 if String(b.get("armor_type", "")) == "light" else 1
			if aa != bb:
				return aa < bb
			var sa := int(a.get("station_rank", station_rank.get(String(a.get("id", "")), 99)))
			var sb := int(b.get("station_rank", station_rank.get(String(b.get("id", "")), 99)))
			if sa == sb:
				return int(a.get("id", 0)) < int(b.get("id", 0))
			return sa < sb
		)
		var front_rows := _chunk(front, cols)
		var back_rows := _chunk(back, cols)
		# Front block first. Back block is built from the rear forward so the
		# longest-range, lightest units end up in the last row.
		for row_units in front_rows:
			rows.append(row_units)
		back_rows.reverse()
		for row_units in back_rows:
			rows.append(row_units)
	var slots: Array = []
	for row_index in range(rows.size()):
		var row_units: Array = rows[row_index]
		if not lateral_hints.is_empty() and row_units.size() > 1:
			row_units = row_units.duplicate()
			row_units.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var la := float(lateral_hints.get(String(a.get("id", "")), 0.0))
				var lb := float(lateral_hints.get(String(b.get("id", "")), 0.0))
				if is_equal_approx(la, lb):
					return int(a.get("id", 0)) < int(b.get("id", 0))
				return la < lb
			)
		var count := row_units.size()
		for col in range(count):
			var member: Dictionary = row_units[col]
			var lateral := (float(col) - (float(count) - 1.0) * 0.5) * p_slot_w
			slots.append({
				"id": String(member.get("id", "")),
				"row": row_index,
				"col": col,
				"lateral": lateral,
				"depth": float(row_index) * p_row_depth,
				"front": is_front(member),
			})
	return slots


static func _chunk(items: Array, cols: int) -> Array:
	var rows: Array = []
	var current: Array = []
	for item in items:
		current.append(item)
		if current.size() >= cols:
			rows.append(current)
			current = []
	if not current.is_empty():
		rows.append(current)
	return rows
