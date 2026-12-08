class_name SaveSlotsController
extends Node2D

## Racine de save_slots.tscn : écran de sélection d'un des SaveManager.
## SLOT_COUNT emplacements de sauvegarde, partagé par "Nouvelle Partie" et
## "Charger une sauvegarde" (voir main_menu.gd) — seul `mode` change entre
## les deux. Posé en `static var` (comme WorldMapController.ending_pending)
## par l'appelant JUSTE avant de charger cette scène : un changement de scène
## perd toute variable d'instance, mais pas les statiques de classe.
##
## mode == "new" : chaque emplacement est cliquable (vide -> démarre
## directement la page de graine ; déjà occupé -> confirmation d'écrasement
## avant).
## mode == "load" : seuls les emplacements occupés sont cliquables (chargent
## directement l'Empire) ; les vides sont grisés.

const MUSIC_PATH := "res://audio/music/blood_oath_menu.ogg"

## Cartes de taille modeste, SANS cadre illustré (demandé — voir
## _build_slot_card) et en GRILLE 2x2 plutôt qu'en rangée de 4 : le cadre de
## fenêtre (window_horizontal.png, voir _ready) a son médaillon central
## gravé directement dans l'image (pas retiré comme sur d'autres fenêtres),
## qui se déforme visiblement dès que le 9-slice l'étire trop en LARGEUR
## (signalé : gemme du haut allongée) — une rangée de 4 aurait forcé la
## fenêtre à plus du double de sa largeur native (~508px). En grille 2x2, la
## largeur nécessaire reste proche du natif (seule la HAUTEUR grandit, ce
## qui n'affecte jamais la largeur du médaillon dans un étirement 9-slice).
const SLOT_CARD_SIZE := Vector2(205, 194)
const PANEL_DESIGN_SIZE := Vector2(560.0, 788.0)

static var mode: String = "load"

var _confirm_dialog: ConfirmationDialog
var _pending_slot: int = -1
var _delete_dialog: ConfirmationDialog
var _delete_error_dialog: AcceptDialog
var _pending_delete_slot: int = -1
var _slots_grid: GridContainer
var _panel_holder: Control
var _panel_root: Control


func _ready() -> void:
	MusicUtil.play_looping(self, MUSIC_PATH)

	var ui := CanvasLayer.new()
	add_child(ui)

	var bg := ColorRect.new()
	bg.color = UiTheme.COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(center)

	# Largeur proche du natif de window_horizontal.png (~508px, voir
	# SLOT_CARD_SIZE ci-dessus) : seule la HAUTEUR grandit pour accueillir la
	# grille 2x2 + le texte, la largeur du 9-slice reste quasi inchangée pour
	# ne jamais étirer visiblement le médaillon central.
	# Hauteur calée sur le contenu réel (marges du cadre 165 haut + 40 bas,
	# titre, indice, 2 rangées de cartes, bouton Retour, séparations) avec une
	# marge de sécurité — bug déjà corrigé une fois (une hauteur annoncée trop
	# COURTE laissait le contenu déborder sous la boîte centrée, qui elle
	# restait centrée sur la mauvaise taille) : box.alignment = CENTER
	# ci-dessous absorbe symétriquement tout écart plutôt que de le pousser
	# tout en bas.
	_panel_holder = Control.new()
	center.add_child(_panel_holder)
	var panel_root := Control.new()
	_panel_root = panel_root
	panel_root.custom_minimum_size = PANEL_DESIGN_SIZE
	_panel_holder.add_child(panel_root)
	_fit_panel()
	get_viewport().size_changed.connect(_fit_panel)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", UiTheme.image_panel_stylebox(UiTheme.PANEL_SETTINGS_TEXTURE_PATH, 80.0, 110.0, 78.0, 51.0, 60.0, 165.0, 58.0, 40.0))
	panel_root.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	# ALIGNMENT_CENTER (pas BEGIN, par défaut) : absorbe symétriquement tout
	# écart entre la hauteur annoncée ci-dessus et la hauteur réelle du
	# contenu plutôt que de le pousser tout en bas — un filet de sécurité
	# de plus contre le même bug de centrage si ce calcul devient imprécis
	# après une future modification du contenu.
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)

	var title := Label.new()
	title.text = Loc.t("Nouvelle Partie") if mode == "new" else Loc.t("Charger une sauvegarde")
	var title_settings := LabelSettings.new()
	title_settings.font = UiTheme.speaker_name_font()
	title_settings.font_size = 28
	title_settings.font_color = UiTheme.COL_ACCENT_HOVER
	title_settings.shadow_color = Color(0, 0, 0, 0.8)
	title_settings.shadow_size = 3
	title_settings.shadow_offset = Vector2(2, 2)
	title.label_settings = title_settings
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var hint := Label.new()
	hint.text = Loc.t("Choisissez un emplacement — l'écraser effacera la partie qui s'y trouve.") if mode == "new" else Loc.t("Choisissez la partie à reprendre.")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	box.add_child(hint)

	var slots_grid := GridContainer.new()
	_slots_grid = slots_grid
	slots_grid.columns = 2
	slots_grid.add_theme_constant_override("h_separation", 20)
	slots_grid.add_theme_constant_override("v_separation", 20)
	slots_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(slots_grid)
	for slot in range(1, SaveManager.SLOT_COUNT + 1):
		slots_grid.add_child(_build_slot_card(slot))

	var back_btn := Button.new()
	back_btn.text = Loc.t("Retour")
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_btn.pressed.connect(func() -> void: Fx.goto_scene("res://scenes/main_menu.tscn"))
	box.add_child(back_btn)

	# Un CanvasLayer n'hérite pas du thème posé sur get_tree().root.theme :
	# chaque Control ajouté directement dessus doit le recevoir explicitement.
	for c in ui.get_children():
		if c is Control:
			(c as Control).theme = UiTheme.theme

	_confirm_dialog = ConfirmationDialog.new()
	_confirm_dialog.theme = UiTheme.theme
	_confirm_dialog.confirmed.connect(func() -> void: _enter_slot(_pending_slot))
	add_child(_confirm_dialog)
	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = Loc.t("Supprimer une sauvegarde")
	_delete_dialog.ok_button_text = Loc.t("Supprimer définitivement")
	_delete_dialog.cancel_button_text = Loc.t("Annuler")
	_delete_dialog.theme = UiTheme.theme
	_delete_dialog.confirmed.connect(_confirm_delete_slot)
	add_child(_delete_dialog)
	_delete_error_dialog = AcceptDialog.new()
	_delete_error_dialog.title = Loc.t("Suppression impossible")
	_delete_error_dialog.theme = UiTheme.theme
	add_child(_delete_error_dialog)


func _fit_panel() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var factor := minf(1.0, minf((viewport_size.x - 24.0) / PANEL_DESIGN_SIZE.x, (viewport_size.y - 24.0) / PANEL_DESIGN_SIZE.y))
	_panel_holder.custom_minimum_size = PANEL_DESIGN_SIZE * factor
	_panel_root.size = PANEL_DESIGN_SIZE
	_panel_root.scale = Vector2.ONE * factor


## Carte d'un emplacement : cadre GothicPanel simple (liserés d'angle fins,
## PAS le cadre illustré — retiré, demandé : deux coins ornés voisins se
## chevauchaient visiblement en haut d'une carte aussi petite, visible comme
## un "X" rouge parasite). Même famille visuelle que les autres petites
## cartes du jeu (voir _servant_slots_frame dans Hud). Contient un Button
## "flat" qui couvre toute la carte — même principe que Hud.make_plate_button
## (Button avec un Control-contenu en plein cadre) mais sans plaque
## illustrée : le cadre GothicPanel joue déjà ce rôle ici.
func _build_slot_card(slot: int) -> Control:
	var outer := VBoxContainer.new()
	outer.custom_minimum_size = SLOT_CARD_SIZE
	outer.add_theme_constant_override("separation", 12)
	var frame := GothicPanel.new()
	frame.custom_minimum_size = Vector2(SLOT_CARD_SIZE.x, SLOT_CARD_SIZE.y - 42.0)
	outer.add_child(frame)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	frame.add_padded_child(content, 12)

	var btn := Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(btn)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 8)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vbox)

	var title := Label.new()
	title.text = Loc.t("Emplacement %d") % slot
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	vbox.add_child(title)

	var divider := ColorRect.new()
	divider.color = UiTheme.COL_BORDER
	divider.custom_minimum_size = Vector2(140, 1)
	var divider_center := CenterContainer.new()
	divider_center.add_child(divider)
	vbox.add_child(divider_center)

	var info: Dictionary = SaveManager.slot_info(slot)
	if bool(info.get("exists", false)):
		_add_info_label(vbox, Loc.t("Trône Nv. %d") % int(info.get("throne_level", 1)))
		_add_info_label(vbox, Loc.t("Jour %d") % int(info.get("day", 0)))
		_add_info_label(vbox, _format_playtime(float(info.get("playtime_seconds", 0.0))))
		btn.pressed.connect(func() -> void: _on_slot_pressed(slot, true))
	elif bool(info.get("corrupted", false)):
		# Fichier présent mais illisible (voir SaveManager.slot_info) — distinct
		# d'un emplacement réellement vide (branche ci-dessous) : bug corrigé
		# (signalé à l'audit), affichait auparavant "— Vide —" pour une partie
		# potentiellement corrompue par une écriture interrompue, invitant à
		# l'écraser sans le moindre avertissement.
		var corrupted_lbl := Label.new()
		corrupted_lbl.text = Loc.t("⚠ Sauvegarde illisible")
		corrupted_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		corrupted_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		corrupted_lbl.add_theme_color_override("font_color", Color(1.0, 0.55, 0.3))
		vbox.add_child(corrupted_lbl)
		if mode == "new":
			# Même traitement qu'un emplacement occupé (voir _on_slot_pressed) :
			# on ne sait pas ce qu'il reste de récupérable dans ce fichier,
			# mieux vaut prévenir avant d'écraser plutôt que de laisser croire
			# à un emplacement vierge, sans aucun risque à l'écraser.
			btn.pressed.connect(func() -> void: _on_slot_pressed(slot, true, true))
		else:
			# En mode "load", rien de valide à charger — grisé comme un
			# emplacement vide, mais le libellé ci-dessus prévient qu'il ne
			# s'agit PAS d'un emplacement vierge.
			btn.disabled = true
	else:
		var empty_lbl := Label.new()
		empty_lbl.text = Loc.t("— Vide —")
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_DISABLED)
		vbox.add_child(empty_lbl)
		if mode == "new":
			btn.pressed.connect(func() -> void: _on_slot_pressed(slot, false))
		else:
			btn.disabled = true
	var delete_btn := Button.new()
	delete_btn.text = Loc.t("Supprimer")
	delete_btn.custom_minimum_size = Vector2(100, 30)
	delete_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	delete_btn.add_theme_font_size_override("font_size", 13)
	delete_btn.add_theme_color_override("font_color", Color(0.86, 0.48, 0.43))
	delete_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.67, 0.59))
	var delete_style := StyleBoxFlat.new()
	delete_style.bg_color = Color(0.12, 0.045, 0.05)
	delete_style.border_color = Color(0.48, 0.18, 0.18)
	delete_style.set_border_width_all(1)
	delete_style.set_corner_radius_all(4)
	delete_btn.add_theme_stylebox_override("normal", delete_style)
	var delete_hover: StyleBoxFlat = delete_style.duplicate()
	delete_hover.bg_color = Color(0.22, 0.07, 0.075)
	delete_btn.add_theme_stylebox_override("hover", delete_hover)
	delete_btn.disabled = not SaveManager.slot_exists(slot)
	delete_btn.tooltip_text = Loc.t("Supprimer la sauvegarde, son secours et son journal")
	delete_btn.pressed.connect(_request_delete_slot.bind(slot))
	outer.add_child(delete_btn)

	return outer


func _request_delete_slot(slot: int) -> void:
	_pending_delete_slot = slot
	_delete_dialog.dialog_text = (Loc.t("Supprimer définitivement l'emplacement %d ?") % slot
		+ "\n\n" + Loc.t("La partie et sa copie de secours seront effacées.")
		+ "\n" + Loc.t("Le journal de diagnostic sera aussi supprimé.")
		+ "\n\n" + Loc.t("Cette action est irréversible."))
	_delete_dialog.popup_centered(Vector2i(560, 220))


func _confirm_delete_slot() -> void:
	if _pending_delete_slot < 1:
		return
	var slot := _pending_delete_slot
	_pending_delete_slot = -1
	if not SaveManager.delete_slot(slot):
		_delete_error_dialog.dialog_text = Loc.t("Impossible de supprimer l'emplacement %d. Vérifiez les droits d'accès aux fichiers.") % slot
		_delete_error_dialog.popup_centered(Vector2i(480, 150))
		return
	for card in _slots_grid.get_children():
		_slots_grid.remove_child(card)
		card.queue_free()
	for number in range(1, SaveManager.SLOT_COUNT + 1):
		_slots_grid.add_child(_build_slot_card(number))


func _add_info_label(vbox: VBoxContainer, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	lbl.add_theme_font_size_override("font_size", 14)
	vbox.add_child(lbl)


func _format_playtime(seconds: float) -> String:
	var total_min: int = int(seconds) / 60
	var h: int = total_min / 60
	var m: int = total_min % 60
	if h > 0:
		return Loc.t("%dh %02dm de jeu") % [h, m]
	return Loc.t("%dm de jeu") % m


func _on_slot_pressed(slot: int, needs_confirm: bool, corrupted: bool = false) -> void:
	if mode == "new" and needs_confirm:
		_pending_slot = slot
		_confirm_dialog.dialog_text = (
			Loc.t("L'emplacement %d contient une sauvegarde illisible (fichier corrompu). L'écraser et démarrer une nouvelle partie ?") % slot
			if corrupted else
			Loc.t("L'emplacement %d contient déjà une partie. L'écraser et démarrer une nouvelle partie ?") % slot
		)
		_confirm_dialog.popup_centered()
	else:
		_enter_slot(slot)


func _enter_slot(slot: int) -> void:
	SaveManager.current_slot = slot
	if mode == "new":
		Fx.goto_scene("res://scenes/new_game_setup.tscn")
	else:
		Fx.goto_scene("res://scenes/main.tscn")
