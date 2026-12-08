extends Node

const FIXTURE_PATH := "res://.test-results/save_slot4_fixture.json"
const ISOLATED_ROOT := "res://.test-results/sidebar_slot4_run"
const ITERATIONS := 40


func _ready() -> void:
	if not FileAccess.file_exists(FIXTURE_PATH):
		push_error("Copie de test manquante : " + FIXTURE_PATH)
		get_tree().quit(2)
		return
	var source := FileAccess.open(FIXTURE_PATH, FileAccess.READ)
	var fixture_text := source.get_as_text()
	source.close()
	var parsed: Variant = JSON.parse_string(fixture_text)
	if not (parsed is Dictionary) or not bool(parsed.get("game_started", false)):
		push_error("La fixture ne contient pas une sauvegarde de partie valide.")
		get_tree().quit(2)
		return
	var saved_node_count: int = (parsed.get("world_map", {}) as Dictionary).get("resource_nodes", []).size()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ISOLATED_ROOT))
	SaveManager.storage_root = ISOLATED_ROOT
	SaveManager.current_slot = 4
	var isolated_save := FileAccess.open(SaveManager.current_save_path(), FileAccess.WRITE)
	isolated_save.store_string(fixture_text)
	isolated_save.close()

	var game := preload("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(game)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Hud = game.hud
	if hud == null or ResourceManager.producers.is_empty():
		push_error("La sauvegarde n°4 n'a pas chargé de producteurs dans la vue Empire (bâtiments actifs : %d)." % ResourceManager.producers.size())
		get_tree().quit(1)
		return

	# Les premières ouvertures incluent la création et la mise en page des lignes.
	hud.open_blood_panel()
	await get_tree().process_frame
	hud.open_primary_panel()
	await get_tree().process_frame
	var frame_samples: Array[int] = []
	var started := Time.get_ticks_usec()
	for _i in range(ITERATIONS):
		var frame_started := Time.get_ticks_usec()
		hud.open_blood_panel()
		await get_tree().process_frame
		hud.open_primary_panel()
		await get_tree().process_frame
		frame_samples.append(Time.get_ticks_usec() - frame_started)
	var total_ms := float(Time.get_ticks_usec() - started) / 1000.0
	frame_samples.sort()
	var max_frame_ms := float(frame_samples[-1]) / 1000.0
	var p95_frame_ms := float(frame_samples[int(frame_samples.size() * 0.95)]) / 1000.0
	print("SIDEBAR STRESS slot=4 iterations=%d total_ms=%.1f p95_pair_ms=%.1f max_pair_ms=%.1f" % [ITERATIONS, total_ms, p95_frame_ms, max_frame_ms])
	print("SIDEBAR STRESS rows_blood=%d rows_primary=%d active_buildings=%d saved_world_nodes=%d" % [hud._blood_list.get_child_count(), hud._primary_list.get_child_count(), ResourceManager.producers.size(), saved_node_count])
	await get_tree().create_timer(GothicPanel.SLIDE_DURATION + 0.1).timeout
	var final_state_ok: bool = hud._primary_panel.visible and hud._primary_panel.is_sliding_visible() and not hud._blood_panel.visible and not hud._blood_panel.is_sliding_visible()
	var expected_primary_rows: int = 1 + Hud.PRIMARY_RESOURCE_IDS.size()
	for group: Dictionary in Hud.SECONDARY_RESOURCE_GROUPS:
		expected_primary_rows += 2 + (group["ids"] as Array).size()
	var rows_ok: bool = hud._blood_list.get_child_count() == Hud.BLOOD_IDS.size() and hud._primary_list.get_child_count() == expected_primary_rows
	if not final_state_ok or not rows_ok or max_frame_ms > 100.0:
		push_error("SIDEBAR STRESS FAIL : état final=%s, lignes=%s, temps max=%.1f ms" % [final_state_ok, rows_ok, max_frame_ms])
		get_tree().quit(1)
		return
	game.queue_free()
	await get_tree().process_frame
	var world: WorldMapController = preload("res://scenes/world_map.tscn").instantiate()
	get_tree().root.add_child.call_deferred(world)
	for _frame in range(180):
		await get_tree().process_frame
		if world._blood_panel != null and world._primary_panel != null:
			break
	if world._blood_panel == null or world._primary_panel == null:
		push_error("SIDEBAR STRESS FAIL : panneaux de la carte non initialisés")
		get_tree().quit(1)
		return
	world._toggle_blood_panel()
	await get_tree().process_frame
	world._toggle_primary_panel()
	await get_tree().process_frame
	var idle_max_us := 0
	for _i in range(ITERATIONS):
		var idle_started := Time.get_ticks_usec()
		await get_tree().process_frame
		await get_tree().process_frame
		idle_max_us = maxi(idle_max_us, Time.get_ticks_usec() - idle_started)
	var world_started := Time.get_ticks_usec()
	var world_max_us := 0
	var worst_phase := ""
	var worst_index := -1
	for _i in range(ITERATIONS):
		var pair_started := Time.get_ticks_usec()
		world._toggle_blood_panel()
		var blood_call_us := Time.get_ticks_usec() - pair_started
		await get_tree().process_frame
		var blood_frame_us := Time.get_ticks_usec() - pair_started - blood_call_us
		var primary_started := Time.get_ticks_usec()
		world._toggle_primary_panel()
		var primary_call_us := Time.get_ticks_usec() - primary_started
		await get_tree().process_frame
		var primary_frame_us := Time.get_ticks_usec() - primary_started - primary_call_us
		var pair_us := Time.get_ticks_usec() - pair_started
		if pair_us > world_max_us:
			world_max_us = pair_us
			worst_index = _i
			worst_phase = "blood_call=%d blood_frame=%d primary_call=%d primary_frame=%d" % [blood_call_us, blood_frame_us, primary_call_us, primary_frame_us]
	await get_tree().create_timer(GothicPanel.SLIDE_DURATION + 0.1).timeout
	var world_state_ok: bool = world._primary_panel.visible and world._primary_panel.is_sliding_visible() and not world._blood_panel.visible and not world._blood_panel.is_sliding_visible()
	print("SIDEBAR STRESS world_iterations=%d total_ms=%.1f idle_max_pair_ms=%.1f max_pair_ms=%.1f worst_index=%d worst_phase_us=%s final_state=%s" % [ITERATIONS, float(Time.get_ticks_usec() - world_started) / 1000.0, float(idle_max_us) / 1000.0, float(world_max_us) / 1000.0, worst_index, worst_phase, world_state_ok])
	if not world_state_ok or world_max_us > 150000:
		push_error("SIDEBAR STRESS FAIL : bascules sur la carte")
		get_tree().quit(1)
		return
	print("SIDEBAR STRESS OK")
	get_tree().quit(0)
