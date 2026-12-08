extends Node

var failures: Array[String] = []
var checks := 0


func _ready() -> void:
	assert(SaveManager.test_mode, "Exécution isolée obligatoire")
	await get_tree().process_frame
	seed(20260930)
	_test_saves()
	await _test_building_sidebar_width()
	_test_assault_sidebar_width()
	await _test_save_slot_menu()
	await _test_main_menu_save_buttons()
	_test_production()
	_test_tech_passives()
	_test_ossuary_balance()
	_test_manual_batch_progress()
	_test_training()
	_test_training_discount()
	_test_off_map_trails()
	_test_construction()
	_test_raids()
	_test_village_cooldown_visuals()
	_test_village_loot_parity()
	_test_panel()
	await _test_battle_log_layout()
	_test_journal()
	await get_tree().process_frame
	print("REGRESSION TEST OK (%d assertions)" % checks if failures.is_empty() else "REGRESSION TEST FAIL: " + str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)


func _check(label: String, condition: bool) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		print("FAIL: " + label)


func _reset() -> void:
	ResourceManager.reset()
	ArmyManager.reset()
	TechManager.reset()
	TimeManager.hour = 12.0
	ResourceManager.amounts["blood"] = 100.0
	ResourceManager.amounts["wood"] = 100.0
	ResourceManager.amounts["iron"] = 100.0
	ResourceManager.amounts["coal"] = 100.0
	ResourceManager.amounts["stone"] = 100.0


func _test_saves() -> void:
	_check("sauvegardes isolées du joueur", SaveManager.current_save_path().begins_with("res://.test-results/"))
	_check("première écriture", SaveManager.save_raw({"marker": 1}))
	_check("remplacement d'un fichier existant", SaveManager.save_raw({"marker": 2}))
	var path := SaveManager.current_save_path()
	_check("secours = précédente version", int(SaveStorage.read_json(path + ".bak").get("marker", 0)) == 1)
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	corrupt.store_string("{incomplete")
	corrupt.close()
	_check("récupération du secours", int(SaveManager.load_game().get("marker", 0)) == 1)
	_check("emplacement récupérable visible dans le menu", bool(SaveManager.slot_info(1).get("exists", false)))
	_check("écrire après récupération", SaveManager.save_raw({"marker": 3}))
	_check("un principal corrompu ne remplace jamais le secours", int(SaveStorage.read_json(path + ".bak").get("marker", 0)) == 1)
	# Verrou exclusif natif simulé par un dossier à la place du temporaire.
	var blocked := path + ".tmp"
	DirAccess.make_dir_absolute(blocked)
	var errors: Array = []
	var handler := func(_path: String, code: int) -> void: errors.append(code)
	SaveManager.save_failed.connect(handler)
	print("EXPECTED_SAVE_FAILURE_BEGIN")
	_check("échec d'écriture renvoyé à l'appelant", not SaveManager.save_raw({"marker": 4}))
	print("EXPECTED_SAVE_FAILURE_END")
	SaveManager.save_failed.disconnect(handler)
	_check("signal et état d'erreur explicites", errors.size() == 1 and SaveManager.last_save_error != OK)
	_check("principal préservé après échec", int(SaveStorage.read_json(path).get("marker", 0)) == 3)
	_check("secours préservé après échec", int(SaveStorage.read_json(path + ".bak").get("marker", 0)) == 1)
	DirAccess.remove_absolute(blocked)
	_check("réessai réussi", SaveManager.save_raw({"marker": 5}))
	_check("état d'erreur remis à zéro", SaveManager.last_save_error == OK)
	_check("préparer un remplacement interrompu", SaveStorage.write_verified(path + ".old.tmp", {"marker": 5, "save_version": SaveManager.SAVE_VERSION}) == OK)
	_check("simuler l'arrêt entre déplacement et installation", DirAccess.remove_absolute(path) == OK)
	_check("restaurer automatiquement le fichier de staging", int(SaveManager.load_game().get("marker", 0)) == 5 and FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".old.tmp"))
	_check("suppression explicite", SaveManager.delete_save())
	_check("aucune résurrection par le secours", not SaveManager.has_save() and SaveManager.load_game().is_empty())


func _test_save_slot_menu() -> void:
	SaveManager.current_slot = 2
	_check("préparer le slot à supprimer", SaveManager.save_raw({"marker": 2}) and SaveManager.save_raw({"marker": 3}))
	SaveManager.current_slot = 3
	_check("préparer un autre slot", SaveManager.save_raw({"marker": 4}))
	SaveManager.current_slot = 1
	var diagnostic_base := SaveManager.storage_root.path_join("diagnostics/slot2")
	_check("journal du slot présent avant suppression", FileAccess.file_exists(diagnostic_base + ".jsonl"))
	SaveSlotsController.mode = "load"
	var menu := SaveSlotsController.new()
	add_child(menu)
	await get_tree().process_frame

	if OS.get_cmdline_user_args().has("--capture-slots"):
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.test-results/save-slots-delete.png")
	var slot_card := menu._slots_grid.get_child(1)
	var delete_button: Button
	for node in slot_card.find_children("*", "Button", true, false):
		if (node as Button).text == Loc.t("Supprimer"):
			delete_button = node
	_check("bouton de suppression sur le slot occupé", delete_button != null and not delete_button.disabled)
	var load_frame: Control = slot_card.get_child(0)
	_check("supprimer est hors de la carte cliquable, avec un espace visible", delete_button != null and delete_button.get_parent() == slot_card and delete_button.get_global_rect().position.y >= load_frame.get_global_rect().end.y + 8.0)
	menu._request_delete_slot(2)
	_check("avertissement avant suppression", menu._delete_dialog.visible and menu._delete_dialog.dialog_text.contains("2"))
	if OS.get_cmdline_user_args().has("--capture-slots"):
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.test-results/save-slots-delete-confirm.png")
	menu._delete_dialog.hide()
	_check("annulation préserve la sauvegarde", SaveManager.slot_exists(2))
	menu._request_delete_slot(2)
	menu._delete_dialog.confirmed.emit()
	_check("suppression retire principal et secours", not SaveManager.slot_exists(2))
	_check("suppression retire journal et checkpoint", not FileAccess.file_exists(diagnostic_base + ".jsonl") and not FileAccess.file_exists(diagnostic_base + ".session_start.json"))
	_check("autre emplacement et sélection active préservés", SaveManager.slot_exists(3) and SaveManager.current_slot == 1)
	_check("carte rafraîchie après suppression", (menu._slots_grid.get_child(1) as Control).find_children("*", "Button", true, false).all(func(button: Button) -> bool: return button.text != Loc.t("Supprimer") or button.disabled))
	menu.queue_free()
	SaveManager.delete_slot(3)
	await get_tree().process_frame


func _test_main_menu_save_buttons() -> void:
	var menu_scene: PackedScene = load("res://scenes/main_menu.tscn")
	var empty_menu := menu_scene.instantiate()
	add_child(empty_menu)
	await get_tree().process_frame
	if OS.get_cmdline_user_args().has("--capture-main-menu"):
		await get_tree().create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.test-results/main-menu-no-save.png")
	_check("menu sans sauvegarde masque Continuer", not _menu_has_label(empty_menu, Loc.t("Continuer")))
	_check("menu sans sauvegarde masque Charger", not _menu_has_label(empty_menu, Loc.t("Charger une sauvegarde")))
	empty_menu.queue_free()
	await get_tree().process_frame
	_check("préparer une sauvegarde pour le menu", SaveManager.save_raw({"marker": 1}))
	var occupied_menu := menu_scene.instantiate()
	add_child(occupied_menu)
	await get_tree().process_frame
	_check("menu avec sauvegarde montre Continuer", _menu_has_label(occupied_menu, Loc.t("Continuer")))
	_check("menu avec sauvegarde montre Charger", _menu_has_label(occupied_menu, Loc.t("Charger une sauvegarde")))
	occupied_menu.queue_free()
	SaveManager.delete_save()
	await get_tree().process_frame


func _menu_has_label(menu: Node, label_text: String) -> bool:
	for node in menu.find_children("*", "Label", true, false):
		if (node as Label).text == label_text:
			return true
	return false


func _building(id: String, level: int = 1, left: float = 0.0) -> Building:
	var building := Building.new()
	add_child(building)
	building.setup(GameData.get_building(id), level, Vector2i.ZERO, left)
	building.set_process(false)
	return building


func _entry(building: Building) -> Dictionary:
	return {"id": building.data.id, "level": building.level, "is_building": building.is_building,
		"time_left": building.time_left, "assigned_units": building.assigned_units.duplicate(),
		"train_queue": building.train_queue.duplicate(true), "production_batch_remaining": building.production_batch_remaining,
		"production_batch_total": building.production_batch_total}


func _same_resources(expected: Dictionary) -> bool:
	for id in expected:
		if not is_equal_approx(float(expected[id]), ResourceManager.get_amount(String(id))):
			return false
	return true


func _test_production() -> void:
	for id in GameData.buildings:
		var data: BuildingData = GameData.get_building(id)
		if data.produces_resource.is_empty():
			continue
		for hour in [12.0, 22.0]:
			for scenario in ["normal", "cap", "input", "batch"]:
				_reset()
				TimeManager.hour = hour
				var building := _building(id)
				building.assigned_units.append("thrall")
				building.production_batch_remaining = 0.2 if scenario == "batch" else 100.0
				if scenario == "cap":
					ResourceManager.amounts[data.produces_resource] = ResourceManager.get_cap(data.produces_resource) - 0.1
				if scenario == "input":
					for input_id in data.consumes_resources:
						ResourceManager.amounts[input_id] = 0.1
				var entry := _entry(building)
				var initial := ResourceManager.amounts.duplicate()
				_check("débit %s/%s/%s" % [id, hour, scenario], is_equal_approx(building.production_per_min(), EmpireTicker.production_per_min_for_entry(entry)))
				var batched_yields := Hud.total_yields_per_min()
				_check("débit groupé %s/%s/%s" % [id, hour, scenario], is_equal_approx(float(batched_yields.get(data.produces_resource, 0.0)), building.production_per_min()))
				_check("API débit singulier identique %s/%s/%s" % [id, hour, scenario], is_equal_approx(Hud.total_yield_per_min(data.produces_resource), float(batched_yields.get(data.produces_resource, 0.0))))
				for second in range(6):
					ResourceManager._on_tick()
				var expected := ResourceManager.amounts.duplicate()
				var batch := building.production_batch_remaining
				ResourceManager.amounts = initial
				EmpireTicker._tick_building_entry(entry, 6.0)
				_check("stocks %s/%s/%s" % [id, hour, scenario], _same_resources(expected))
				_check("lot %s/%s/%s" % [id, hour, scenario], is_equal_approx(batch, float(entry.production_batch_remaining)))
				building.free()


func _test_manual_batch_progress() -> void:
	_reset()
	ResourceManager.amounts["wood"] = 100.0
	ResourceManager.amounts["plank"] = 0.0
	var scierie := _building("scierie")
	_check("lot manuel : lancement suivi", scierie.start_manual_production(9) == 9 and is_equal_approx(scierie.production_batch_total, 9.0) and is_equal_approx(scierie.production_batch_remaining, 9.0))
	var entry: Dictionary = _entry(scierie)
	EmpireTicker._tick_building_entry(entry, 2.0)
	_check("lot manuel hors vue : total préservé et reliquat diminué", is_equal_approx(float(entry.production_batch_total), 9.0) and float(entry.production_batch_remaining) < 9.0)
	scierie.free()


func _test_training() -> void:
	for upgrading in [false, true]:
		_reset()
		var building := _building("thrall_arena", 2 if upgrading else 1, 5.0 if upgrading else 0.0)
		building.assigned_units.append("thrall_ascendant")
		building.train_queue = [{"unit_id": "thrall", "time_left": 2.0}, {"unit_id": "thrall", "time_left": 3.0}, {"unit_id": "thrall", "time_left": 20.0}]
		var entry := _entry(building)
		building._tick_train_queue(10.0)
		var army := ArmyManager.army.duplicate()
		var queue := building.train_queue.duplicate(true)
		ArmyManager.army.clear()
		EmpireTicker._tick_building_entry(entry, 10.0)
		_check("entraînement et dépassement de plusieurs unités (amélioration=%s)" % upgrading, ArmyManager.army == army and entry.train_queue == queue)
		building.free()


func _test_training_discount() -> void:
	for id in GameData.buildings:
		var data: BuildingData = GameData.get_building(id)
		if not data.trains_units or id == "thrall_arena":
			continue
		_check("Nv.2 disponible pour %s" % id, data.max_level() >= 2)
		var trainables: Array[UnitData] = GameData.trainable_units(4, id)
		if trainables.is_empty():
			continue
		var building := _building(id, 2)
		var unit_data: UnitData = trainables[0]
		var base_cost: Dictionary = ArmyManager.train_cost(unit_data)
		var reduced: Dictionary = building.train_cost(unit_data)
		for resource_id in base_cost:
			_check("Coût Nv.2 de %s/%s" % [id, resource_id], int(reduced[resource_id]) == int(ceil(float(base_cost[resource_id]) / 2.0)))
		building.free()
	_reset()
	ResourceManager.amounts["bone_dust"] = 100.0
	var crypt := _building("crypt_of_thralls", 2)
	var thrall: UnitData = GameData.get_unit("thrall")
	var start_blood: float = ResourceManager.get_amount("blood")
	var reduced_cost: Dictionary = crypt.train_cost(thrall)
	_check("entraînement réduit prélevé", crypt.queue_train(thrall) and is_equal_approx(ResourceManager.get_amount("blood"), start_blood - float(reduced_cost["blood"])))
	_check("annulation restitue le coût réellement payé", crypt.cancel_queued(0) and is_equal_approx(ResourceManager.get_amount("blood"), start_blood))
	crypt.free()
	var upgrading_crypt := _building("crypt_of_thralls", 2, 10.0)
	_check("remise active après fin du chantier seulement", upgrading_crypt.train_cost(thrall) == ArmyManager.train_cost(thrall))
	upgrading_crypt.free()
	var arena := _building("thrall_arena", 2)
	_check("Arène exclue de la remise", arena.train_cost(thrall) == ArmyManager.train_cost(thrall))
	arena.free()


func _test_tech_passives() -> void:
	_reset()
	var crypt := _building("crypt_of_thralls")
	var base_housing: int = ArmyManager.housing_cap
	TechManager.researched.append("siderurgie")
	ResourceManager.amounts["tech_point"] = 2.0
	_check("Legs de Fer : recherche effectuée", TechManager.research("legs_de_fer"))
	_check("Legs de Fer : logement recalculé immédiatement", ArmyManager.housing_cap == roundi(float(base_housing) * 1.3))
	crypt.free()
	_reset()
	var ossuary := _building("ossuary")
	var base_blood_cap: int = ResourceManager.get_cap("blood")
	TechManager.researched.append("jardin_eternel")
	ResourceManager.amounts["tech_point"] = 2.0
	_check("Catacombes renforcées : recherche effectuée", TechManager.research("catacombes_renforcees"))
	_check("Catacombes renforcées : stockage recalculé immédiatement", ResourceManager.get_cap("blood") > base_blood_cap)
	ossuary.free()
	_reset()
	var units := {"thrall": 3}
	var base_power: float = CombatResolver.units_power(units)
	TechManager.researched.append("fureur_orc")
	_check("Fureur Orc : bonus appliqué à la puissance réelle d'assaut", CombatResolver.units_power(units) > base_power)
	var map_ctrl := WorldMapController.new()
	_check("Fureur Orc : puissance affichée identique au combat", is_equal_approx(float(map_ctrl._selection_stats(units)["power"]), CombatResolver.units_power(units)))
	_reset()
	for tech in GameData.techs.values():
		if not tech is TechData or tech.passive_type == "":
			continue
		TechManager.researched.append(tech.id)
		var actual: float = 0.0
		match tech.passive_type:
			"production_mult": actual = TechManager.production_multiplier() - 1.0
			"storage_mult": actual = TechManager.storage_multiplier() - 1.0
			"evolution_war": actual = TechManager.evolution_bonus_multiplier("war")
			"evolution_growth": actual = TechManager.evolution_bonus_multiplier("growth")
			"troop_damage_mult": actual = TechManager.troop_damage_multiplier() - 1.0
			"gather_mult": actual = TechManager.gather_multiplier() - 1.0
			"housing_mult": actual = TechManager.housing_multiplier() - 1.0
			"defense_damage_mult": actual = TechManager.defense_damage_multiplier() - 1.0
			"defense_hp_mult": actual = TechManager.defense_hp_multiplier() - 1.0
			"defense_garrison_mult": actual = TechManager.defense_garrison_multiplier() - 1.0
		_check("Passif %s (%s) activé" % [tech.id, tech.passive_type], actual >= tech.passive_value - 0.001)
		TechManager.researched.erase(tech.id)
	_reset()


func _test_ossuary_balance() -> void:
	_reset()
	var vault_data: BuildingData = GameData.get_building("bone_vault")
	var ossuary_data: BuildingData = GameData.get_building("ossuary")
	_check("Coffre-Fort Osseux limité à un exemplaire", vault_data.is_unique)
	_check("Ossuaire disponible en plusieurs exemplaires", not ossuary_data.is_unique)
	_check("Ossuaire : progression de stockage rééquilibrée", ossuary_data.level_storage_bonus == [300, 800, 1500])
	_check("Ossuaire : améliorations moins coûteuses", ossuary_data.cost_for_level(2) == {"blood": 350, "bone_dust": 130} and ossuary_data.cost_for_level(3) == {"blood": 650, "bone_dust": 280})
	TechManager.researched.append("tresorerie_souterraine")
	var available: Array[BuildingData] = GameData.buildable_buildings(1, "", true, {"bone_vault": true})
	_check("Coffre-Fort déjà construit absent du menu de construction", not available.any(func(data: BuildingData) -> bool: return data.id == "bone_vault"))
	var vault := _building("bone_vault", 2)
	var first_ossuary := _building("ossuary", 3)
	var second_ossuary := _building("ossuary", 3)
	var throne_cost: Dictionary = GameData.get_building("throne").cost_for_level(4)
	_check("Un coffre et deux ossuaires permettent le Trône Nv.4", ResourceManager.get_cap("blood") >= int(throne_cost["blood"]) and ResourceManager.get_cap("bone_dust") >= int(throne_cost["bone_dust"]))
	vault.free()
	first_ossuary.free()
	second_ossuary.free()
	_reset()


func _test_off_map_trails() -> void:
	var world: Dictionary = {}
	var entry: Dictionary = {"state": "traveling_out", "cell_x": 31, "cell_y": 32, "travel_progress": 0.2, "travel_total_dist": 280.0}
	WorldMapTicker._record_off_map_trail(world, entry, 2.0)
	_check("trajet hors carte enregistré", (world.get("pending_corruption_trails", []) as Array).size() == 1)
	WorldMapTicker._record_off_map_trail(world, entry, 20.0)
	_check("trajet terminé conservé", is_equal_approx(float(world["pending_corruption_trails"][0]["progress"]), 1.0))
	var map_ctrl := WorldMapController.new()
	map_ctrl.grid_node = BuildGrid.new()
	map_ctrl.grid_node.resize(WorldMapController.GRID_W, WorldMapController.GRID_H)
	map_ctrl.fog = FogOfWar.new()
	map_ctrl.fog.setup(map_ctrl.grid_node)
	map_ctrl._asset_fog = FogOfWar.new()
	map_ctrl._asset_fog.setup(map_ctrl.grid_node)
	map_ctrl._empire_anchor = map_ctrl.grid_node.cell_to_world(Vector2i(WorldMapController.GRID_W / 2, WorldMapController.GRID_H / 2))
	map_ctrl._astar.region = Rect2i(0, 0, WorldMapController.GRID_W, WorldMapController.GRID_H)
	map_ctrl._astar.cell_size = Vector2.ONE
	map_ctrl._astar.update()
	var destination := Vector2i(31, 32)
	_check("trajet hors carte : destination encore cachée avant rattrapage", not map_ctrl.fog.is_revealed(destination))
	map_ctrl._apply_off_map_trails(world)
	_check("trajet hors carte : brouillard dévoilé jusqu'à destination", map_ctrl.fog.is_revealed(destination) and map_ctrl._asset_fog.is_revealed(destination))
	_check("trajet hors carte : trace consommée après rattrapage", not world.has("pending_corruption_trails"))


func _test_construction() -> void:
	_reset()
	var crypt_data := GameData.get_building("crypt_of_thralls")
	var guild_data := GameData.get_building("guild")
	_check("Crypte et Guilde acceptent les ouvriers pendant leur chantier", crypt_data.max_servants > 0 and guild_data.max_servants > 0)
	var legacy := _building("crypt_of_thralls", 1, 0.0)
	ArmyManager.grant_unit("thrall", 3)
	ArmyManager.spend_unit("thrall", 3)
	ArmyManager.mark_assigned("thrall", 3)
	legacy.load_assigned_units(["thrall", "thrall"])
	legacy.reconcile_finished_staff()
	_check("ancienne sauvegarde : ouvriers de Crypte libérés, autre affectation préservée", legacy.assigned_units.is_empty() and int(ArmyManager.army.get("thrall", 0)) == 2 and int(ArmyManager.assigned_army.get("thrall", 0)) == 1)
	legacy.free()
	_reset()
	var guild := _building("guild", 1, 1.0)
	ArmyManager.grant_unit("thrall", 1)
	_check("Guilde : affectation pendant construction", guild.assign_unit("thrall"))
	guild._process(1.0)
	_check("chantier en vue : ouvrier libéré à la fin", not guild.is_building and guild.assigned_units.is_empty() and int(ArmyManager.army.get("thrall", 0)) == 1 and int(ArmyManager.assigned_army.get("thrall", 0)) == 0)
	guild.free()
	_reset()
	ArmyManager.grant_unit("thrall", 1)
	ArmyManager.spend_unit("thrall", 1)
	ArmyManager.mark_assigned("thrall", 1)
	var guild_entry := {"id": "guild", "level": 1, "is_building": true, "time_left": 1.0, "assigned_units": ["thrall"], "construction_staff_flags": [true], "train_queue": []}
	EmpireTicker._tick_building_entry(guild_entry, 1.0)
	_check("chantier hors vue : ouvrier libéré à la fin", not guild_entry.is_building and guild_entry.assigned_units.is_empty() and int(ArmyManager.army.get("thrall", 0)) == 1 and int(ArmyManager.assigned_army.get("thrall", 0)) == 0)
	_reset()
	var entry := {"id": "blood_well", "level": 1, "is_building": true, "time_left": 2.0, "assigned_units": [], "train_queue": []}
	var before := ResourceManager.get_amount("blood")
	EmpireTicker._tick_building_entry(entry, 8.0)
	_check("production après fin de chantier pendant l'absence", is_equal_approx(ResourceManager.get_amount("blood") - before, GameData.get_building("blood_well").production_for_level(1) * 0.75 * 6.0 / 60.0))
	_reset()
	var entries: Array = [{"id": "blood_well", "level": 1, "is_building": false}, {"id": "scierie", "level": 1, "production_batch_remaining": 50.0}]
	var start := ResourceManager.amounts.duplicate()
	var once := entries.duplicate(true)
	EmpireTicker.advance_entries(once, 10.0)
	var expected := ResourceManager.amounts.duplicate()
	ResourceManager.amounts = start
	var split := entries.duplicate(true)
	for second in range(10):
		EmpireTicker.advance_entries(split, 1.0)
	_check("découpage du rattrapage stable", _same_resources(expected) and once == split)


func _test_raids() -> void:
	_reset()
	SaveManager.save_raw({"buildings": [{"id": "bone_spire", "level": 1, "assigned_units": ["thrall"]}]})
	var world := {"villages": [{"cell_x": 3, "cell_y": 4, "race": "human", "level": 2}]}
	var initial := ResourceManager.amounts.duplicate()
	seed(991)
	CombatFlow.auto_raid("human", 2)
	var expected := ResourceManager.amounts.duplicate()
	ResourceManager.amounts = initial
	seed(991)
	WorldMapTicker._resolve_raid_arrival(world, {"village_cell_x": 3, "village_cell_y": 4})
	_check("même raid automatique dans les deux vues à tirage identique", _same_resources(expected))
	CombatFlow.defense_power_provider = func() -> float: return 500.0
	_check("défenses vivantes prioritaires sur l'ancienne sauvegarde", is_equal_approx(CombatFlow.defense_base_ratio("human", 2), CombatResolver.base_ratio(500.0, VillageMarker.power_for("human", 2))))
	CombatFlow.defense_power_provider = Callable()


func _test_village_cooldown_visuals() -> void:
	_reset()
	var village := VillageMarker.new()
	add_child(village)
	village.setup("Camp test", Color(0.7, 0.3, 0.2), "V", Vector2i(2, 2), "human", [], 1, ["res://assets/images/world_map/village_human_1.png"])
	_check("campement illustré chargé", village._sprite_rect != null)
	village._resolve_victory()
	_check("victoire : grisé, délai et flammes immédiats", village.is_on_cooldown() and village._sprite_rect.modulate == Color(0.5, 0.5, 0.5, 1.0) and village._cooldown_label.visible and village._flame_particles != null and village._flame_particles.emitting)
	village.load_combat_state(VillageMarker.State.IDLE, {}, 0.0, 0.0, 0.0, 0.0, "victory", Time.get_unix_time_from_system() + 60.0, true)
	_check("rechargement : flammes et grisé restaurés", village._flame_particles != null and village._sprite_rect.modulate == Color(0.5, 0.5, 0.5, 1.0))
	village.cooldown_end_unix = Time.get_unix_time_from_system() - 1.0
	village._process(0.016)
	_check("fin du délai : couleur et flammes retirées", not village.is_on_cooldown() and village._sprite_rect.modulate == Color.WHITE and not village._cooldown_label.visible and village._flame_particles == null)
	village.queue_free()


func _test_village_loot_parity() -> void:
	# Un camp peut être résolu sur la Carte ou pendant le rattrapage depuis
	# l'Empire. Les deux chemins doivent créditer les mêmes entiers, y compris
	# le Thrall humain ; l'ancien rattrapage créditait des fractions cachées.
	for scenario in [
		{"race": "human", "level": 1, "resources": ["blood"]},
		{"race": "human", "level": 3, "resources": ["blood"]},
		{"race": "mort_vivant", "level": 1, "resources": ["bone_dust"]},
		{"race": "orc", "level": 2, "resources": ["blood_orc", "bone_dust"]},
		{"race": "human", "level": 1, "resources": ["blood"], "near_cap": "blood", "initial": 490.0},
		{"race": "mort_vivant", "level": 1, "resources": ["bone_dust"], "near_cap": "bone_dust", "initial": 295.0},
	]:
		_reset()
		if scenario.has("near_cap"):
			ResourceManager.amounts[String(scenario.near_cap)] = float(scenario.initial)
		var marker := VillageMarker.new()
		add_child(marker)
		var loot_ids: Array[String] = []
		for id in scenario.resources:
			loot_ids.append(String(id))
		marker.setup("Camp test", Color.WHITE, "V", Vector2i(2, 2), String(scenario.race), loot_ids, int(scenario.level))
		marker._resolve_victory()
		var map_loot: Dictionary = marker.last_loot.duplicate(true)
		var map_amounts: Dictionary = ResourceManager.amounts.duplicate()
		var map_thralls: int = int(ArmyManager.army.get("thrall", 0))
		marker.queue_free()
		_reset()
		if scenario.has("near_cap"):
			ResourceManager.amounts[String(scenario.near_cap)] = float(scenario.initial)
		var entry: Dictionary = {"race": scenario.race, "level": scenario.level}
		var ticker_loot: Dictionary = WorldMapTicker._resolve_village_victory(entry, [])
		var label: String = "%s Nv.%d%s" % [String(scenario.race), int(scenario.level), " proche plafond" if scenario.has("near_cap") else ""]
		_check("butin identique Carte/Empire : %s" % label, map_loot.resources == ticker_loot.resources and map_loot.thralls == ticker_loot.thralls)
		_check("stocks identiques Carte/Empire : %s" % label, map_amounts == ResourceManager.amounts and map_thralls == int(ArmyManager.army.get("thrall", 0)))
		if scenario.has("near_cap"):
			var gained: int = ResourceManager.BASE_CAPS[String(scenario.near_cap)] - int(scenario.initial)
			_check("journal : gain réellement stocké près du plafond", int(ticker_loot.resources[String(scenario.near_cap)]) == gained)


func _test_panel() -> void:
	var panel := DefensePanel.new()
	add_child(panel)
	panel.refresh([])
	_check("panneau extrait initialisé avec ses ornements", panel.ornate and panel._corner_ul != null and panel._defense_summary_label.text.contains("0"))
	panel.queue_free()


func _test_assault_sidebar_width() -> void:
	var world := WorldMapController.new()
	for id in ["banshee", "thrall", "thrall_lord", "garde_dairain"]:
		var unit_data: UnitData = GameData.get_unit(id)
		var row: VBoxContainer = world._make_assault_unit_row(unit_data, Loc.t(unit_data.display_name) + " x999")["root"]
		_check("composition d'assaut contenue : %s" % id, row.get_combined_minimum_size().x <= Hud.QUEST_PANEL_WIDTH - 68.0)
		row.free()
	world.free()


func _labels_text(parent: Node) -> String:
	var result := ""
	for label in parent.find_children("*", "Label", true, false):
		result += String(label.text) + " "
	return result


func _test_building_sidebar_width() -> void:
	var original_size: Vector2i = get_viewport().size
	get_viewport().size = Vector2i(2559, 1439)
	var hud := Hud.new()
	add_child(hud)
	var crypt := _building("crypt_of_thralls", 1, 0.0)
	crypt.load_train_queue([{"unit_id": "thrall", "time_left": 13.0, "total": 15.0}, {"unit_id": "thrall", "time_left": 15.0, "total": 15.0}])
	hud.open_building_panel(crypt)
	for frame in range(3):
		await get_tree().process_frame
	_check("slot 1 : file de Crypte sans élargissement", hud._building_panel.size.x <= Hud.QUEST_PANEL_WIDTH + 1.0)
	for id: String in GameData.buildings:
		var building := _building(id, 1, 0.0)
		hud.open_building_panel(building)
		for frame in range(3):
			await get_tree().process_frame
		_check("largeur de sidebar après %s" % id, hud._building_panel.size.x <= Hud.QUEST_PANEL_WIDTH + 1.0)
		building.queue_free()
	hud.open_building_panel(crypt)
	for frame in range(3):
		await get_tree().process_frame
	_check("retour à la Crypte après les autres bâtiments", hud._building_panel.size.x <= Hud.QUEST_PANEL_WIDTH + 1.0)
	var sanctuary := _building("sanctuaire_de_bronze", 1, 0.0)
	sanctuary.load_train_queue([{"unit_id": "garde_dairain", "time_left": 3.0, "total": 16.0}, {"unit_id": "garde_dairain", "time_left": 16.0, "total": 16.0}, {"unit_id": "garde_dairain", "time_left": 16.0, "total": 16.0}])
	hud.open_building_panel(sanctuary)
	for frame in range(40):
		hud.refresh_open_building_panel()
		await get_tree().process_frame
	_check("Sanctuaire avec trois Gardes en file sans élargissement", hud._building_panel.size.x <= Hud.QUEST_PANEL_WIDTH + 1.0)
	_check("Description contenue dans la sidebar", hud._building_desc.size.x > 200.0 and hud._building_desc.size.x < Hud.QUEST_PANEL_WIDTH)
	# Reproduit la taille minimale temporairement excessive qui agrandissait
	# définitivement la sidebar : un label large doit rester à l'intérieur
	# d'un panneau dont le bord droit ne bouge pas.
	hud._building_desc.custom_minimum_size.x = 900.0
	await get_tree().process_frame
	_check("contenu transitoire large : bord de sidebar fixe", hud._building_panel.size.x <= Hud.QUEST_PANEL_WIDTH + 1.0)
	hud._building_desc.custom_minimum_size.x = 0.0
	hud._building_panel.offset_right = 900.0
	for frame in range(3):
		await get_tree().process_frame
	_check("ancien offset étiré corrigé", hud._building_panel.size.x <= Hud.QUEST_PANEL_WIDTH + 1.0)
	var scierie := _building("scierie", 3, 0.0)
	var old_wood: float = ResourceManager.get_amount("wood")
	var old_plank: float = ResourceManager.get_amount("plank")
	var old_reinforced: float = ResourceManager.get_amount("reinforced_wood")
	ResourceManager.amounts["wood"] = 19.0
	ResourceManager.amounts["plank"] = 0.0
	ResourceManager.amounts["reinforced_wood"] = 0.0
	hud.open_building_panel(scierie)
	await get_tree().process_frame
	_check("Scierie : recette primaire visible par unité", hud._produce_recipe.visible and _labels_text(hud._produce_recipe).contains("2 Bois"))
	_check("Scierie : recette secondaire visible par unité", hud._craft_recipe.visible and _labels_text(hud._craft_recipe).contains("2 Planche"))
	_check("Sélecteurs avec Max contenus dans la sidebar", hud._building_panel.size.x <= Hud.QUEST_PANEL_WIDTH + 1.0)
	_check("Scierie : Max compte le Bois réellement transformable", scierie.max_manual_batch() == 9)
	_check("Sélecteurs de transformation éditables", hud._produce_qty_label is LineEdit and hud._craft_qty_label is LineEdit)
	_check("Plus et moins illustrés", not hud._produce_plus_btn.find_children("*", "TextureRect", true, false).is_empty() and not hud._produce_minus_btn.find_children("*", "TextureRect", true, false).is_empty())
	hud._produce_max_btn.pressed.emit()
	_check("Production : Max saisit le plafond", hud._produce_quantity == 9 and hud._produce_qty_label.text == "9")
	hud._produce_qty_label.text = "999"
	hud._produce_qty_label.text_changed.emit("999")
	_check("Production : saisie excessive rabattue au plafond", hud._produce_quantity == 9 and hud._produce_qty_label.text == "9")
	hud._produce_qty_label.text = "3"
	hud._produce_qty_label.text_changed.emit("3")
	_check("Production : quantité saisie directement", hud._produce_quantity == 3)
	hud._produce_qty_label.grab_focus()
	hud._produce_qty_label.text = ""
	hud._produce_qty_label.text_changed.emit("")
	_check("Champ effacé pendant la saisie sans lancement ambigu", hud._produce_qty_label.text.is_empty() and hud._produce_btn.disabled)
	hud._produce_qty_label.release_focus()
	_check("Champ vide restauré à la sortie", hud._produce_qty_label.text == "3")
	hud._produce_plus_btn.pressed.emit()
	_check("Production : plus illustré incrémente", hud._produce_quantity == 4)
	hud._produce_minus_btn.pressed.emit()
	_check("Production : moins illustré décrémente", hud._produce_quantity == 3)
	ResourceManager.amounts["wood"] = 4.0
	hud.refresh_open_building_panel()
	_check("Production : baisse du stock recadre la saisie", hud._produce_quantity == 2 and hud._produce_qty_label.text == "2")
	ResourceManager.amounts["plank"] = 9.0
	hud.refresh_open_building_panel()
	hud._craft_max_btn.pressed.emit()
	_check("Raffinage : Max saisit le plafond des intrants", hud._craft_quantity == 4 and hud._craft_qty_label.text == "4")
	hud._craft_qty_label.text = "99"
	hud._craft_qty_label.text_changed.emit("99")
	_check("Raffinage : saisie excessive rabattue au plafond", hud._craft_quantity == 4 and hud._craft_qty_label.text == "4")
	ResourceManager.amounts["wood"] = old_wood
	ResourceManager.amounts["plank"] = old_plank
	ResourceManager.amounts["reinforced_wood"] = old_reinforced
	var acierie := _building("acierie", 1, 0.0)
	hud.open_building_panel(acierie)
	_check("Aciérie : recette avec intrant fractionnaire", _labels_text(hud._produce_recipe).contains("1,5 Fer") and _labels_text(hud._produce_recipe).contains("1 Charbon"))
	var briqueterie := _building("briqueterie", 1, 0.0)
	hud.open_building_panel(briqueterie)
	_check("Briqueterie : coût de la Brique explicite", _labels_text(hud._produce_recipe).contains("2 Pierre"))
	briqueterie.production_batch_total = 800.0
	briqueterie.production_batch_remaining = 156.0
	hud.refresh_open_building_panel()
	_check("Briqueterie : avancement du lot visible", hud._produce_status_label.text.contains("644/800") and hud._produce_status_label.text.contains("156"))
	_check("Briqueterie : barre d'avancement du lot", hud._produce_progress_bar.visible and absf(hud._produce_progress_bar.value - 80.5) < 0.1)
	_check("Briqueterie : intrants restant à transformer", hud._produce_pending_label.text.contains("312 Pierre"))
	briqueterie.production_batch_total = 0.0
	hud.refresh_open_building_panel()
	_check("Ancienne sauvegarde : reliquat sans progression inventée", hud._produce_status_label.text.contains("156") and not hud._produce_progress_bar.visible)
	var arena := _building("thrall_arena", 1, 0.0)
	ArmyManager.grant_unit("thrall", 1)
	ResourceManager.amounts["blood_orc"] = 2.0
	hud.open_building_panel(arena)
	await get_tree().process_frame
	var evolve_button: Button
	for button: Button in hud._train_list.find_children("*", "Button", true, false):
		if button.text == "Évoluer":
			evolve_button = button
	_check("bouton Évoluer disponible", evolve_button != null and not evolve_button.disabled)
	ResourceManager.amounts["blood"] = float(ResourceManager.amounts.get("blood", 0.0)) + 1.0
	hud.refresh_open_building_panel()
	var same_button := false
	for button: Button in hud._train_list.find_children("*", "Button", true, false):
		if button.text == "Évoluer":
			same_button = button == evolve_button
	_check("production ordinaire : survol Évoluer conservé", same_button)
	ResourceManager.amounts["blood_orc"] = 0.0
	hud.refresh_open_building_panel()
	var evolution_disabled := false
	for button: Button in hud._train_list.find_children("*", "Button", true, false):
		if button.text == "Évoluer":
			evolution_disabled = button.disabled
	_check("sang requis épuisé : bouton Évoluer actualisé", evolution_disabled)
	var altar := _building("sacrificial_altar", 1, 0.0)
	ArmyManager.grant_unit("garde_dairain", 2)
	hud.open_building_panel(altar)
	await get_tree().process_frame
	_check("autel : portraits et sélection +/- sans SpinBox", not hud._sacrifice_list.find_children("*", "TextureRect", true, false).is_empty() and hud._sacrifice_list.find_children("*", "SpinBox", true, false).is_empty())
	hud._change_sacrifice_selection("garde_dairain", 1)
	hud._change_sacrifice_selection("garde_dairain", 1)
	await get_tree().process_frame
	_check("autel : le lot peut être porté à deux unités", int(hud._sacrifice_selection.get("garde_dairain", 0)) == 2)
	var sacrifice_buttons: Array[Node] = hud._sacrifice_footer.find_children("*", "Button", true, false).filter(func(button: Button) -> bool: return button.text == Loc.t("Sacrifier"))
	_check("autel : un seul bouton Sacrifier pour toute la composition", sacrifice_buttons.size() == 1 and not (sacrifice_buttons[0] as Button).disabled)
	_check("autel : bilan et validation restent hors de la liste défilante", hud._sacrifice_footer.get_parent() != hud._sacrifice_list.get_parent())
	var submitted_batches: Array[Dictionary] = []
	hud.sacrifice_requested.connect(func(selection: Dictionary) -> void: submitted_batches.append(selection))
	if sacrifice_buttons.size() == 1:
		(sacrifice_buttons[0] as Button).pressed.emit()
	_check("autel : validation transmet la composition entière", submitted_batches.size() == 1 and int(submitted_batches[0].get("garde_dairain", 0)) == 2)
	var total_refund_visible: bool = false
	for label: Label in hud._sacrifice_footer.find_children("*", "Label", true, false):
		if label.text == "+1":
			total_refund_visible = true
	_check("autel : bilan global du sang spécial après deux unités", total_refund_visible)
	hud.open_build_menu()
	var normal_tab: StyleBoxFlat = hud._category_buttons[Hud.BUILD_CATEGORIES[0]].get_theme_stylebox("normal")
	_check("onglets bâtiment : bordure visible au repos", normal_tab.border_width_left > 0)
	hud.close_building_panel()
	hud.queue_free()
	crypt.queue_free()
	arena.queue_free()
	altar.queue_free()
	sanctuary.queue_free()
	scierie.queue_free()
	acierie.queue_free()
	briqueterie.queue_free()
	get_viewport().size = original_size


func _test_battle_log_layout() -> void:
	var controller := WorldMapController.new()
	var card := controller._build_battle_card({
		"victory": true, "village": "Nuitbrume", "race": "human", "level": 1,
		"resources": {"blood": 24, "wood": 10}, "thralls": 2,
		"sent": 8, "lost": 2, "chance": 0.8,
	})
	add_child(card)
	card.size = Vector2(350, 180)
	await get_tree().process_frame
	var row: HBoxContainer = card.get_child(0)
	var col: VBoxContainer = row.get_child(1)
	var loot: HFlowContainer = col.get_child(2)
	var all_fit := loot.get_child_count() == 3
	var previous: Control
	for chip: Control in loot.get_children():
		var amount: Label = chip.get_child(chip.get_child_count() - 1)
		all_fit = all_fit and amount.autowrap_mode == TextServer.AUTOWRAP_OFF
		all_fit = all_fit and amount.size.x + 0.5 >= amount.get_combined_minimum_size().x
		all_fit = all_fit and amount.position.x + amount.size.x <= chip.size.x + 0.5
		if previous != null:
			all_fit = all_fit and (previous.position.x + previous.size.x <= chip.position.x + 0.5 if is_equal_approx(previous.position.y, chip.position.y) else previous.position.y + previous.size.y <= chip.position.y + 0.5)
		previous = chip
	_check("butin du journal : montants et portraits sans chevauchement", all_fit)
	card.queue_free()
	controller.free()


func _test_journal() -> void:
	SessionLog.record("regression_probe", {"quantity": 3})
	var path := SessionLog.directory().path_join("slot1.jsonl")
	var lines := FileAccess.get_file_as_string(path).strip_edges().split("\n")
	var last: Dictionary = JSON.parse_string(lines[-1])
	_check("journal lisible et contexte de reproduction", last.event == "regression_probe" and last.details.quantity == 3 and last.has("session") and last.has("scene") and last.has("hour"))
