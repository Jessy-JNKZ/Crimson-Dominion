extends Node

var failures: Array[String] = []
var captured: bool = false
var captured_orders: bool = false
var captured_choices: bool = false
var captured_result: bool = false

func _ready() -> void:
	var battle := CombatMinigame.open(self, {"kind": "assault", "race": "demon", "units": {"thrall": 12, "nightwing": 8}, "pause_tree": false, "title": "Assaut de test", "intro": "Une armée ennemie défend ce campement.", "rounds": 3})
	for viewport_size in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1024, 768)]:
		get_viewport().size = viewport_size
		battle._show_orders()
		await check_layout(battle, "ordres")
		battle._on_command_pressed()
		await check_layout(battle, "transition")
		for i in range(battle._rounds.size()):
			battle._round_idx = i
			battle._show_round_content()
			await check_layout(battle, "choix")
			battle._on_choice_pressed(0)
			await check_layout(battle, "bilan de manche")
		battle._show_result(battle._auto_result(false))
		await check_layout(battle, "résultat")
	# Le mode délégué conserve l'ancien aperçu global ; les manches commandées
	# utilisent désormais les PV de chaque unité.
	battle._bar.use_unit_hps = false
	battle._bar.lost_fraction = 0.025
	if not is_zero_approx(battle._bar.segment_fill(battle._bar.slots.back())) or not is_equal_approx(battle._bar.segment_fill(battle._bar.slots.front()), 1.0):
		failures.append("Une unité comptée perdue doit avoir une barre vide")
	battle._bar.lost_fraction = 0.5
	var losses: Dictionary = battle._bar.losses()
	var total_lost: int = 0
	for count in losses.values():
		total_lost += int(count)
	if total_lost != 10 or battle._bar.slots.size() != 20:
		failures.append("Portraits ou pertes incohérents avec la troupe")
	battle._bar.use_unit_hps = true
	battle._bar.unit_hps[0]["hp"] = 0.5
	battle._bar.unit_hps[19]["hp"] = 0.0
	if not is_equal_approx(battle._bar.segment_fill(battle._bar.slots.front()), 0.5) or not is_zero_approx(battle._bar.segment_fill(battle._bar.slots.back())) or CombatResolver.dead_unit_count(battle._bar.unit_hps) != 1:
		failures.append("Les PV individuels et la mort à zéro doivent correspondre aux segments")
	var chosen_units: Array[String] = []
	battle._bar.unit_portrait_pressed.connect(func(id: String) -> void: chosen_units.append(id))
	var bar_click := InputEventMouseButton.new()
	bar_click.button_index = MOUSE_BUTTON_LEFT
	bar_click.pressed = true
	bar_click.position = Vector2(5, 12)
	battle._bar._gui_input(bar_click)
	if chosen_units.is_empty() or chosen_units[0] != String(battle._bar.slots[0].id):
		failures.append("Un portrait de la barre doit ouvrir son unité")
	battle._map.unit_portrait_pressed.connect(func(id: String) -> void: chosen_units.append(id))
	var map_click := InputEventMouseButton.new()
	map_click.button_index = MOUSE_BUTTON_LEFT
	map_click.pressed = true
	map_click.position = battle._map._group_pos(true, 0)
	battle._map._gui_input(map_click)
	if chosen_units.size() < 2 or chosen_units[1] != String(battle._map._player_groups[0].unit_id):
		failures.append("Un portrait sur le champ de bataille doit ouvrir son unité")
	var chosen_enemies: Array[String] = []
	battle._map.enemy_portrait_pressed.connect(func(group: Dictionary) -> void: chosen_enemies.append(String(group.get("name", ""))))
	map_click.position = battle._map._group_pos(false, 0)
	battle._map._gui_input(map_click)
	if chosen_enemies.is_empty() or chosen_enemies[0] != String(battle._map._enemy_groups[0].name):
		failures.append("Un portrait ennemi doit ouvrir sa formation")
	battle._open_unit_info("thrall")
	for frame in range(2):
		await get_tree().process_frame
	var info_window: UnitInfoWindow
	for child in get_tree().root.get_children():
		if child is UnitInfoWindow:
			info_window = child
	if info_window == null or info_window.layer <= battle.layer:
		failures.append("La fiche doit apparaître devant le jeu d'assaut")
	else:
		var found_traits := false
		for label: Label in info_window.find_children("*", "Label", true, false):
			if label.text.contains("Traits tactiques"):
				found_traits = true
		if not found_traits:
			failures.append("La fiche doit afficher les traits tactiques")
	for child in get_tree().root.get_children():
		if child is UnitInfoWindow:
			child.queue_free()
	battle._emit_finished(battle._auto_result(false))
	await get_tree().process_frame
	if get_tree().paused:
		failures.append("Le jeu reste en pause après la bataille")
	for failure in failures:
		print("FAIL: " + failure)
	print("COMBAT LAYOUT OK" if failures.is_empty() else "COMBAT LAYOUT FAILED")
	get_tree().quit(0 if failures.is_empty() else 1)

func check_layout(battle: CombatMinigame, phase: String) -> void:
	for frame in range(8):
		await get_tree().process_frame
	if OS.get_cmdline_user_args().has("--capture-combat") and phase == "ordres" and not captured_orders:
		captured_orders = true
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.test-results/combat-orders.png")
	if OS.get_cmdline_user_args().has("--capture-combat") and phase == "choix" and not captured_choices:
		captured_choices = true
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.test-results/combat-choices.png")
	if OS.get_cmdline_user_args().has("--capture-combat") and phase == "résultat" and not captured_result:
		captured_result = true
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.test-results/combat-result.png")
	if OS.get_cmdline_user_args().has("--capture-combat") and phase == "bilan de manche" and not captured:
		captured = true
		await get_tree().create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.test-results/combat-interface.png")
	if phase == "choix" and battle._stage.get_child_count() != 1:
		failures.append("Le récit de manche doit occuper une seule case pleine largeur")
	if phase == "choix" or phase == "bilan de manche" or phase == "transition":
		for button in battle._stage_actions.get_children():
			if button.find_children("*", "TextureRect", true, false).is_empty():
				failures.append(phase + " : bouton sans plaque ornée")
	if phase == "ordres":
		if battle._bar.size.y > 44.0:
			failures.append("La jauge des unités est trop haute")
		if battle._stage_actions.get_child_count() != 2:
			failures.append("Les deux choix de commandement sont absents")
		else:
			for button in battle._stage_actions.get_children():
				if button.find_children("*", "TextureRect", true, false).is_empty():
					failures.append("Le bouton de commandement n'utilise pas sa plaque")
	if phase == "bilan de manche":
		if battle._stage.get_child_count() != 2 or not is_equal_approx((battle._stage.get_child(0) as Control).size_flags_stretch_ratio, 2.0):
			failures.append("Le bilan doit être réparti en récit 2/3 et pertes 1/3")
	if phase == "résultat":
		if battle._stage.get_child_count() != 1 or battle._result_overlay == null or battle._result_overlay.find_children("*", "Label", true, false).is_empty():
			failures.append("Le verdict doit recouvrir la carte sans bloc de résultat")
	var bounds := get_viewport().get_visible_rect()
	var frame_node := battle.get_node("BattleScreen/AssaultFrame") as Control
	if frame_node.size.x < bounds.size.x - 1.0 or frame_node.size.y < bounds.size.y - 1.0:
		failures.append("Cadre d'assaut trop petit : %s pour %s" % [frame_node.size, bounds.size])
	if not battle.find_children("*", "ScrollContainer", true, false).is_empty():
		failures.append(phase + " : zone défilante présente")
	for node in battle.get_node("BattleScreen/Content").find_children("*", "Control", true, false):
		var control := node as Control
		if control is Label or control is Button or control is BattleMap:
			var rect := control.get_global_rect()
			if rect.position.x < -1 or rect.position.y < -1 or rect.end.x > bounds.end.x + 1 or rect.end.y > bounds.end.y + 1:
				failures.append("%s : %s déborde à %s" % [phase, control.get_class(), bounds.size])
