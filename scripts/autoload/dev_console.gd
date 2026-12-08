extends CanvasLayer

## Autoload "DevConsole". Console de commandes de développement/test,
## ouverte/fermée avec la touche "²" (le pavé physique à gauche du "1" —
## repéré via physical_keycode pour rester la même touche quel que soit le
## clavier actif, comme la convention "~" des consoles de jeu). Toujours
## présente, quelle que soit la scène active (Empire, Carte du monde,
## Assaut) : un CanvasLayer d'autoload persiste tout seul d'un changement de
## scène à l'autre, contrairement à un Node ajouté à une scène précise.
##
## Chaque commande est documentée ici ET dans D:\crimson-dominion\docs\
## commandes_debug.md — les deux doivent rester synchronisés si une
## commande est ajoutée/modifiée.

const TOGGLE_KEY := KEY_QUOTELEFT
const MAX_LOG_LINES := 200
const PANEL_HEIGHT := 260.0

var _panel: PanelContainer
var _log_list: VBoxContainer
var _log_scroll: ScrollContainer
var _input_line: LineEdit
var _history: Array[String] = []
var _history_index: int = -1


func _ready() -> void:
	# Restreint à l'éditeur et aux builds de debug (voir OS.is_debug_build) —
	# bug corrigé (signalé à l'audit) : cette console permet de tout
	# déverrouiller/octroyer sans limite (give, giveall, researchall,
	# trigger_ending...) et restait jusqu'ici active dans TOUTE build,
	# y compris un export "Release" envoyé à des testeurs (voir
	# build_watermark.gd, pensé précisément pour ces builds itch.io) —
	# n'importe qui pouvait donc fausser entièrement son propre retour
	# d'équilibrage en une commande. is_debug_build() reste vrai dans
	# l'éditeur et pour un export marqué "Debug" dans les préréglages
	# d'export, faux pour un export "Release" classique.
	if not OS.is_debug_build():
		set_process_input(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100 # au-dessus de tout le reste (Hud, panneaux, pause menu)
	_build_ui()


func _input(event: InputEvent) -> void:
	# _input (pas _unhandled_input) : doit voir la touche AVANT qu'un
	# LineEdit focus (le nôtre y compris) ne la consomme comme un simple
	# caractère tapé — sans quoi rouvrir/refermer la console en pleine
	# saisie taperait juste un "²" de plus dans le champ au lieu de bascule.
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == TOGGLE_KEY:
		_toggle()
		get_viewport().set_input_as_handled()
		return
	# Échap referme aussi la console (demandé) — seulement si elle est
	# ouverte, et consommé ICI (avant qu'un éventuel menu pause ne la voie)
	# pour qu'Échap ferme d'abord la console plutôt que d'ouvrir le menu
	# pause par-dessus.
	if _panel.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_toggle()
		get_viewport().set_input_as_handled()


func _toggle() -> void:
	_panel.visible = not _panel.visible
	if _panel.visible:
		_input_line.text = ""
		_input_line.grab_focus()
	else:
		_input_line.release_focus()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_panel.offset_top = 0.0
	_panel.offset_bottom = PANEL_HEIGHT
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.02, 0.02, 0.03, 0.92)
	box.border_color = Color(0.8, 0.66, 0.36, 1.0)
	box.set_border_width_all(0)
	box.border_width_bottom = 2
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.add_child(vbox)
	_panel.add_child(margin)

	var title := Label.new()
	title.text = "Console de développement — \"help\" pour la liste des commandes, \"²\" pour fermer"
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color(0.8, 0.66, 0.36, 1.0))
	vbox.add_child(title)

	_log_scroll = ScrollContainer.new()
	_log_scroll.custom_minimum_size = Vector2(0, PANEL_HEIGHT - 70.0)
	_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_log_scroll)
	_log_list = VBoxContainer.new()
	_log_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_scroll.add_child(_log_list)

	_input_line = LineEdit.new()
	_input_line.placeholder_text = "give blood 500"
	_input_line.text_submitted.connect(_on_submit)
	_input_line.gui_input.connect(_on_input_line_gui_input)
	vbox.add_child(_input_line)

	_log("Console prête. Tapez \"help\" pour la liste des commandes.")


func _on_input_line_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	# Bug corrigé (signalé : "la flèche haute doit afficher les dernières
	# commandes comme dans cmd") : les deux directions étaient inversées —
	# Haut appelait _navigate_history(-1), qui DIMINUE _history_index à
	# partir de -1 (déjà son minimum, voir clampi ci-dessous) et ne bougeait
	# donc jamais d'un cran ; Bas, qui devrait au contraire ramener vers la
	# saisie vide, l'AUGMENTAIT. Haut doit AUGMENTER l'index (0 = la toute
	# dernière commande, puis de plus en plus ancien), Bas le diminuer
	# jusqu'à revenir à une saisie vide — exactement le sens attendu d'une
	# console (cmd.exe, PowerShell, terminaux Unix...).
	if event.keycode == KEY_UP:
		_navigate_history(1)
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_DOWN:
		_navigate_history(-1)
		get_viewport().set_input_as_handled()


func _navigate_history(direction: int) -> void:
	if _history.is_empty():
		return
	_history_index = clampi(_history_index + direction, -1, _history.size() - 1)
	_input_line.text = "" if _history_index < 0 else _history[_history.size() - 1 - _history_index]
	_input_line.caret_column = _input_line.text.length()


func _on_submit(text: String) -> void:
	var trimmed: String = text.strip_edges()
	_input_line.text = ""
	if trimmed == "":
		return
	_history.append(trimmed)
	_history_index = -1
	_log("> " + trimmed)
	_execute(trimmed)
	# Reste sur la zone de saisie pour enchaîner directement une nouvelle
	# commande (demandé) — text_submitted ne retire pas le focus tout seul,
	# mais le clavier semblait "s'échapper" du champ dès qu'une touche
	# WASD/flèche était retapée : elle bougeait aussi la caméra en dessous
	# (voir IsoCamera._process, corrigé séparément) sans que ce champ n'ait
	# pourtant perdu le focus. grab_focus() ici garantit le focus quoi qu'il
	# arrive — SAUF si la commande elle-même a fermé la console entre-temps
	# (voir _cmd_trigger_ending, qui appelle _toggle() et bascule même de
	# scène) : la rouvrir/refocaliser aussitôt après irait à l'encontre de
	# ce qu'elle vient de faire.
	if _panel.visible:
		_input_line.grab_focus()


func _log(line: String) -> void:
	var lbl := Label.new()
	lbl.text = line
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	lbl.add_theme_font_size_override("font_size", 13)
	_log_list.add_child(lbl)
	while _log_list.get_child_count() > MAX_LOG_LINES:
		_log_list.get_child(0).queue_free()
	await get_tree().process_frame
	_log_scroll.scroll_vertical = int(_log_scroll.get_v_scroll_bar().max_value)


func _log_error(line: String) -> void:
	var lbl := Label.new()
	lbl.text = line
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.35, 0.3))
	_log_list.add_child(lbl)
	await get_tree().process_frame
	_log_scroll.scroll_vertical = int(_log_scroll.get_v_scroll_bar().max_value)


## Point d'entrée unique de toutes les commandes — voir le fichier de
## documentation D:\crimson-dominion\docs\commandes_debug.md pour le détail
## de chacune.
func _execute(line: String) -> void:
	var parts: PackedStringArray = line.split(" ", false)
	if parts.is_empty():
		return
	var cmd: String = parts[0].to_lower()
	var args: Array = []
	for i in range(1, parts.size()):
		args.append(parts[i])

	match cmd:
		"help":
			_cmd_help()
		"give":
			_cmd_give(args)
		"giveall":
			_cmd_giveall(args)
		"giveunit":
			_cmd_giveunit(args)
		"settech":
			_cmd_settech(args)
		"researchall":
			_cmd_researchall()
		"maxcap":
			_cmd_maxcap(args)
		"setmood":
			_cmd_setmood(args)
		"unlockflag":
			_cmd_unlockflag(args)
		"trigger_ending":
			_cmd_trigger_ending()
		"clear":
			_cmd_clear()
		_:
			_log_error("Commande inconnue : \"%s\" (tapez \"help\")" % cmd)


func _cmd_help() -> void:
	_log("Commandes disponibles :")
	_log("  help — affiche cette liste")
	_log("  give <ressource> <montant> — ajoute une ressource (ex: give blood 500)")
	_log("  giveall <montant> — ajoute ce montant à TOUTES les ressources")
	_log("  giveunit <unité> <nombre> — ajoute des unités à l'armée (ex: giveunit thrall 5)")
	_log("  settech <id_techno> — marque une technologie recherchée instantanément")
	_log("  researchall — recherche instantanément TOUTES les technologies")
	_log("  maxcap [ressource] — relève très haut le plafond d'une ressource (ou de toutes)")
	_log("  setmood <0-1> — force la valeur d'Humeur")
	_log("  unlockflag <drapeau> — débloque un drapeau de quête")
	_log("  trigger_ending — déclenche la cinématique de fin (victoire sur le Roi Démon), depuis la Carte du monde")
	_log("  clear — efface le journal affiché ici")
	_log("Voir aussi D:\\crimson-dominion\\docs\\commandes_debug.md pour le détail.")


func _cmd_give(args: Array) -> void:
	if args.size() < 2:
		_log_error("Usage : give <ressource> <montant>")
		return
	var id: String = String(args[0])
	if not ResourceManager.RESOURCE_IDS.has(id):
		_log_error("Ressource inconnue : \"%s\"" % id)
		return
	var amount: float = float(args[1])
	if amount == 0.0 and String(args[1]) != "0":
		_log_error("Montant invalide : \"%s\"" % String(args[1]))
		return
	var new_amount: float = ResourceManager.get_amount(id) + amount
	ResourceManager.amounts[id] = new_amount
	if ResourceManager.get_cap(id) < int(new_amount):
		ResourceManager.caps[id] = int(new_amount)
	ResourceManager.resources_changed.emit()
	_log("OK : %s = %d" % [id, int(new_amount)])


func _cmd_giveall(args: Array) -> void:
	if args.size() < 1:
		_log_error("Usage : giveall <montant>")
		return
	var amount: float = float(args[0])
	for id in ResourceManager.RESOURCE_IDS:
		var new_amount: float = ResourceManager.get_amount(String(id)) + amount
		ResourceManager.amounts[id] = new_amount
		if ResourceManager.get_cap(String(id)) < int(new_amount):
			ResourceManager.caps[id] = int(new_amount)
	ResourceManager.resources_changed.emit()
	_log("OK : +%d à toutes les ressources" % int(amount))


func _cmd_giveunit(args: Array) -> void:
	if args.size() < 2:
		_log_error("Usage : giveunit <unité> <nombre>")
		return
	var id: String = String(args[0])
	if GameData.get_unit(id) == null:
		_log_error("Unité inconnue : \"%s\"" % id)
		return
	var count: int = int(args[1])
	if count <= 0:
		_log_error("Nombre invalide : \"%s\"" % String(args[1]))
		return
	ArmyManager.grant_unit(id, count)
	_log("OK : +%d %s" % [count, id])


func _cmd_settech(args: Array) -> void:
	if args.size() < 1:
		_log_error("Usage : settech <id_techno>")
		return
	var id: String = String(args[0])
	if GameData.get_tech(id) == null:
		_log_error("Technologie inconnue : \"%s\"" % id)
		return
	if TechManager.is_researched(id):
		_log("Déjà recherchée : %s" % id)
		return
	_force_research(id)
	_log("OK : %s recherchée" % id)


func _cmd_researchall() -> void:
	var count := 0
	for id in GameData.techs.keys():
		if not TechManager.is_researched(String(id)):
			_force_research(String(id))
			count += 1
	_log("OK : %d technologie(s) recherchée(s)" % count)


## Marque une technologie recherchée sans dépenser son coût ni vérifier ses
## prérequis (contrairement à TechManager.research(), pensé pour le jeu
## normal) — reproduit les mêmes effets de bord (signal + avancée d'ère).
func _force_research(id: String) -> void:
	var old_age := TechManager.current_age_index()
	TechManager.researched.append(id)
	TechManager.tech_researched.emit(id)
	var new_age := TechManager.current_age_index()
	if new_age > old_age:
		TechManager.age_advanced.emit(new_age, String(TechManager.AGE_NAMES[new_age]))


func _cmd_maxcap(args: Array) -> void:
	if args.is_empty():
		for id in ResourceManager.RESOURCE_IDS:
			ResourceManager.caps[id] = 999999
		ResourceManager.resources_changed.emit()
		_log("OK : plafond de toutes les ressources relevé à 999999")
		return
	var id: String = String(args[0])
	if not ResourceManager.RESOURCE_IDS.has(id):
		_log_error("Ressource inconnue : \"%s\"" % id)
		return
	ResourceManager.caps[id] = 999999
	ResourceManager.resources_changed.emit()
	_log("OK : plafond de %s relevé à 999999" % id)


func _cmd_setmood(args: Array) -> void:
	if args.size() < 1:
		_log_error("Usage : setmood <0-1>")
		return
	var value: float = clampf(float(args[0]), 0.0, 1.0)
	ArmyManager.mood = value
	ArmyManager.army_changed.emit()
	_log("OK : Humeur = %.2f" % value)


func _cmd_unlockflag(args: Array) -> void:
	if args.size() < 1:
		_log_error("Usage : unlockflag <drapeau>")
		return
	var flag: String = String(args[0])
	QuestManager.set_flag(flag)
	_log("OK : drapeau \"%s\" débloqué" % flag)


## Déclenche la cinématique de fin (voir WorldMapController.
## trigger_ending_cinematic) — désormais aussi atteignable en jeu normal en
## vainquant réellement le Roi Démon (voir DemonKingMarker/
## world_map_controller._on_village_combat_resolved), mais cette commande
## reste utile pour la tester indépendamment, DEPUIS N'IMPORTE QUELLE SCÈNE
## (demandé : le joueur peut très bien être dans l'Empire au moment où le Roi
## Démon tombe). La
## cinématique elle-même ne peut se jouer que sur la Carte du monde (c'est
## là que vivent la caméra/le sol à faire défiler) — si la scène courante
## n'est pas déjà la Carte, on y bascule d'abord (comme le bouton "Attaque"
## de l'Empire, voir empire_view._on_attack_pressed) et un drapeau statique
## (WorldMapController.ending_pending) la déclenche automatiquement une fois
## cette scène chargée.
func _cmd_trigger_ending() -> void:
	var scene: Node = get_tree().current_scene
	if scene is WorldMapController:
		_log("OK : cinématique de fin déclenchée.")
		_toggle()
		scene.trigger_ending_cinematic()
		return
	_log("OK : bascule vers la Carte du monde pour lancer la cinématique de fin.")
	_toggle()
	SaveManager.sync_live_state()
	WorldMapController.ending_pending = true
	# Voir empire_view._suspend_recalc_before_teardown pour le bug que ceci
	# évite (perte de ressources en quittant l'Empire) : cette commande quitte
	# la scène exactement de la même façon que le bouton "Attaque".
	ResourceManager._suspend_recalc = true
	Fx.goto_scene("res://scenes/world_map.tscn")


func _cmd_clear() -> void:
	for c in _log_list.get_children():
		c.queue_free()
