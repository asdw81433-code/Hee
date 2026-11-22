## Debug: builds the full world, loads every cell once and reports stats/errors.
extends Node3D


func _ready() -> void:
	var cb := CityBuilder.new()
	var t0 := Time.get_ticks_msec()
	cb.build(self, 1984)
	print("PROBE data pass %d ms, total build %d ms" % [cb.stats.data_ms, Time.get_ticks_msec() - t0])
	print("PROBE places %d, nav nodes %d, components %d, urban blocks %d, districts %s" % [cb.places.size(), cb.graph.node_count(), cb.graph.component_count(), CityMap.urban_block_count(), str(CityMap.district_names())])
	var comp := cb.graph.components()
	var sizes := {}
	for id in comp.keys():
		sizes[comp[id]] = sizes.get(comp[id], 0) + 1
	if sizes.size() > 1:
		var small: Array = []
		for id in comp.keys():
			if sizes[comp[id]] < 50 and small.size() < 12:
				small.append([comp[id], cb.graph.pos(id)])
		print("PROBE component sizes ", sizes, " sample small: ", small)
	var jobs := 0
	var types := {}
	for p in cb.places:
		types[(p as Place).type] = types.get((p as Place).type, 0) + 1
		for jj in (p as Place).jobs:
			jobs += int(jj.slots)
	print("PROBE job slots %d, place types %s" % [jobs, str(types)])
	var worst := 0.0
	var worst_key := Vector2i.ZERO
	var t1 := Time.get_ticks_msec()
	var by_type := {}
	for key in CityMap.all_cells():
		var a := Time.get_ticks_usec()
		cb.load_cell(key)
		var ms := (Time.get_ticks_usec() - a) / 1000.0
		var ty := CityMap.cell_type(key.x, key.y)
		by_type[ty] = maxf(by_type.get(ty, 0.0), ms)
		if ms > worst:
			worst = ms
			worst_key = key
	var slow: Array = by_type.keys()
	slow.sort_custom(func(x: String, y: String) -> bool: return by_type[x] > by_type[y])
	var top := []
	for ty in slow.slice(0, 12):
		top.append("%s %.0f" % [ty, by_type[ty]])
	print("PROBE slowest cell types (ms): ", ", ".join(top))
	print("PROBE loaded all %d cells in %d ms (worst %.1f ms at %s %s)" % [cb.stats.loaded, Time.get_ticks_msec() - t1, worst, str(worst_key), CityMap.cell_type(worst_key.x, worst_key.y)])
	var seats := 0
	var bound := 0
	for p in cb.places:
		for s in (p as Place).spots:
			if (s as Dictionary).has("seat"):
				seats += 1
				if s.seat != null:
					bound += 1
	print("PROBE seat spots %d bound %d" % [seats, bound])
	var bad_nodes := 0
	for p in cb.places:
		if not cb.graph.astar.has_point((p as Place).entry_node):
			bad_nodes += 1
		for s in (p as Place).spots:
			if (s as Dictionary).has("node") and not cb.graph.astar.has_point(int(s.node)):
				bad_nodes += 1
	print("PROBE dangling node ids after streaming: %d" % bad_nodes)
	for key in CityMap.all_cells():
		cb.unload_cell(key)
	await get_tree().process_frame
	print("PROBE unloaded, loaded=%d nodes=%d" % [cb.stats.loaded, get_tree().get_node_count()])
	get_tree().quit()
