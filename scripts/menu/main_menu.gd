extends Node2D

## Racine de main_menu.tscn : écran-titre. Trois entrées distinctes (demandé) :
## "Nouvelle Partie" mène au choix d'un emplacement de sauvegarde (voir
## save_slots_controller.gd, mode "new") ; "Continuer" reprend directement
## l'emplacement le plus récemment utilisé (SaveManager.last_used_slot()),
## absent tant qu'aucune partie n'a jamais été commencée ; "Charger une
## sauvegarde" affiche les mêmes emplacements en mode "load" (seuls les
## occupés sont cliquables).

const MUSIC_PATH := "res://audio/music/blood_oath_menu.ogg"

var _settings: SettingsPanel
## Voir _on_continue — averti si le dernier emplacement utilisé s'avère
## illisible (voir SaveManager.slot_info) plutôt que de basculer
## silencieusement sur une partie neuve dans main.tscn (empire_view.gd décide
## _new_game() vs _load_game() sur has_game_started(), lui-même "false" pour
## une sauvegarde corrompue — indiscernable d'un slot jamais commencé sans
## cette vérification faite ICI, avant même de changer de scène).
var _corrupted_dialog: AcceptDialog


## Fond animé fourni (voir pour_claude/menu/menu_anime.gif, 9 images à 0.15s
## chacune) : Godot n'importe un GIF que comme image fixe (première image),
## donc extrait une fois pour toutes en séquence de PNG (voir assets/images/
## menu/bg_anim/, ImageMagick -coalesce pour aplatir les deltas d'animation
## du GIF) et rejoué ici via un AnimatedTexture construit en code (voir
## _build_background) — pas de nœud AnimatedSprite2D : un TextureRect avec
## un AnimatedTexture comme texture s'anime tout seul, sans script de plus.
const BACKGROUND_FRAME_DIR := "res://assets/images/menu/bg_anim/"
const BACKGROUND_FRAME_COUNT := 9
const BACKGROUND_FRAME_DURATION := 0.15


func _ready() -> void:
	MusicUtil.play_looping(self, MUSIC_PATH)

	var ui := CanvasLayer.new()
	add_child(ui)

	var bg := TextureRect.new()
	bg.texture = _build_background_texture()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ui.add_child(bg)

	# Dégradé sombre du bord gauche vers le centre (pur code, pas d'asset) :
	# l'illustration est déjà sombre à gauche, mais le menu (texte clair sur
	# fond très détaillé) reste plus lisible avec ce voile supplémentaire —
	# sans assombrir la moitié droite où se tient le personnage.
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0.7))
	gradient.set_color(1, Color(0, 0, 0, 0.0))
	var gradient_tex := GradientTexture2D.new()
	gradient_tex.gradient = gradient
	gradient_tex.fill_from = Vector2(0.0, 0.5)
	gradient_tex.fill_to = Vector2(0.62, 0.5)
	var vignette := TextureRect.new()
	vignette.texture = gradient_tex
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	ui.add_child(vignette)

	# Zone gauche de l'écran (voir _build_background_texture) : le menu y est
	# centré indépendamment du reste de l'écran, plutôt qu'au centre de
	# l'écran entier comme avant l'ajout de cette illustration.
	var left_zone := Control.new()
	left_zone.anchor_left = 0.0
	left_zone.anchor_right = 0.46
	left_zone.anchor_top = 0.0
	left_zone.anchor_bottom = 1.0
	ui.add_child(left_zone)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	left_zone.add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)

	var title := Label.new()
	# Bug corrigé : l'espacement lettre par lettre (_spaced(), pensé pour la
	# police par défaut) forçait un retour à la ligne en plein milieu des
	# mots avec la police vampirique ci-dessous, plus large par caractère
	# (chaque lettre isolée par des espaces devenait un "mot" à part entière
	# pour AUTOWRAP_WORD) — une police à l'identité déjà marquée n'en a de
	# toute façon pas besoin.
	title.text = Loc.t("CRIMSON DOMINION")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Police vampirique dédiée (voir UiTheme.speaker_name_font, déjà utilisée
	# pour le nom du personnage qui parle en dialogue) plutôt que la police
	# par défaut du thème — le titre du jeu mérite la même identité visuelle.
	title.add_theme_font_override("font", UiTheme.speaker_name_font())
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", UiTheme.COL_ACCENT_HOVER)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_constant_override("shadow_outline_size", 2)
	box.add_child(title)

	var divider := ColorRect.new()
	divider.color = UiTheme.COL_GOLD
	divider.custom_minimum_size = Vector2(320, 2)
	var divider_center := CenterContainer.new()
	divider_center.add_child(divider)
	box.add_child(divider_center)

	var subtitle := Label.new()
	subtitle.text = Loc.t("Bâtissez votre empire vampirique")
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	subtitle.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	subtitle.add_theme_constant_override("shadow_offset_x", 1)
	subtitle.add_theme_constant_override("shadow_offset_y", 1)
	box.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 24)
	box.add_child(spacer)

	_add_menu_button(box, "Nouvelle Partie", _on_new_game)
	if SaveManager.last_used_slot() >= 0:
		_add_menu_button(box, "Continuer", _on_continue, "res://assets/images/ui/nav_play.png")
		_add_menu_button(box, "Charger une sauvegarde", _on_load)
	_add_menu_button(box, "Paramètres", func() -> void: _settings.visible = true, "res://assets/images/ui/nav_config.png")
	_add_menu_button(box, "Quitter", func() -> void: get_tree().quit())

	# Bug corrigé : une position en pixels fixes (16, 620) ne plaçait ce
	# label en bas à droite que pour une résolution de fenêtre donnée — voir
	# le même souci sur `glow` ci-dessus. Ancré au coin bas-droit de l'écran
	# à la place, comme prévu. Le texte lui-même a aussi changé : "Tranche
	# verticale" est un terme de développement (l'anglais "vertical slice",
	# une démo qui couvre la boucle de jeu de bout en bout mais sans tout son
	# contenu final) qui n'a pas de sens pour un joueur — remplacé par un
	# nom de build simple et explicite.
	var version_label := Label.new()
	version_label.text = Loc.t("Crimson Dominion — Alpha 0.1")
	version_label.anchor_left = 1.0
	version_label.anchor_right = 1.0
	version_label.anchor_top = 1.0
	version_label.anchor_bottom = 1.0
	version_label.offset_left = -320.0
	version_label.offset_right = -16.0
	version_label.offset_top = -30.0
	version_label.offset_bottom = -10.0
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	version_label.add_theme_font_size_override("font_size", 12)
	ui.add_child(version_label)

	_settings = SettingsPanel.new()
	# Ancré au centre (comme celui du menu pause, voir pause_menu.gd) plutôt
	# qu'une position en pixels fixes qui ne le centrait que pour une seule
	# résolution de fenêtre donnée.
	_settings.anchor_left = 0.5
	_settings.anchor_right = 0.5
	_settings.anchor_top = 0.5
	_settings.anchor_bottom = 0.5
	_settings.offset_left = -260.0
	_settings.offset_right = 260.0
	_settings.offset_top = -290.0
	_settings.offset_bottom = 290.0
	_settings.visible = false
	ui.add_child(_settings)

	# Un CanvasLayer n'hérite pas du thème posé sur get_tree().root.theme :
	# chaque Control ajouté directement dessus doit le recevoir explicitement.
	for c in ui.get_children():
		if c is Control:
			(c as Control).theme = UiTheme.theme

	# Voir _on_continue — même principe que ConfirmationDialog dans
	# save_slots_controller.gd (enfant direct de la racine, pas du CanvasLayer,
	# pour hériter correctement du thème via cette seule ligne).
	_corrupted_dialog = AcceptDialog.new()
	_corrupted_dialog.theme = UiTheme.theme
	add_child(_corrupted_dialog)

	_animate_entrance(ui, bg, title, divider, box)


## Mise en scène de l'écran-titre : le fond respire lentement (léger zoom
## aller-retour), des braises montent devant lui (sous le menu), le titre
## s'écrase à l'écran puis pulse d'un halo rouge, le trait doré s'ouvre depuis
## le centre et le reste du menu apparaît en escalier.
func _animate_entrance(ui: CanvasLayer, bg: TextureRect, title: Label, divider: ColorRect, box: VBoxContainer) -> void:
	var embers: CPUParticles2D = Fx.ambient(ui, "embers", 1.3)
	ui.move_child(embers, 2) # au-dessus du fond et du voile, sous le menu
	var dust: CPUParticles2D = Fx.ambient(ui, "dust", 0.8)
	ui.move_child(dust, 2)
	# Les tailles des Controls ne sont connues qu'après la première mise en page.
	await get_tree().process_frame
	if not is_instance_valid(bg):
		return
	bg.pivot_offset = bg.size * 0.5
	var breathe := bg.create_tween()
	breathe.set_loops()
	breathe.tween_property(bg, "scale", Vector2(1.05, 1.05), 14.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	breathe.tween_property(bg, "scale", Vector2.ONE, 14.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var index: int = 0
	for child in box.get_children():
		if child == title:
			child.modulate.a = 0.0
			continue
		Fx.reveal(child as Control, 0.55 + 0.1 * float(index), 0.42)
		index += 1
	title.pivot_offset = title.size * 0.5
	title.scale = Vector2(1.4, 1.4)
	var slam := title.create_tween()
	slam.set_parallel(true)
	slam.tween_property(title, "modulate:a", 1.0, 0.35).set_delay(0.2)
	slam.tween_property(title, "scale", Vector2.ONE, 0.55).set_delay(0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Pas d'anneau de lumière ici (retiré, demandé : les cercles colorés sur
	# l'écran d'accueil ne plaisaient pas) : seul le halo du titre pulse.
	slam.chain().tween_callback(func() -> void: Fx.glow_pulse(title))
	divider.pivot_offset = divider.size * 0.5
	divider.scale = Vector2(0.0, 1.0)
	var open := divider.create_tween()
	open.tween_property(divider, "scale", Vector2.ONE, 0.6).set_delay(0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Construit l'AnimatedTexture du fond à partir des PNG extraits du GIF (voir
## BACKGROUND_FRAME_DIR ci-dessus) — boucle indéfiniment par défaut (aucun
## réglage de bouclage à faire : AnimatedTexture n'a pas de mode "une fois").
func _build_background_texture() -> AnimatedTexture:
	var tex := AnimatedTexture.new()
	tex.frames = BACKGROUND_FRAME_COUNT
	for i in range(BACKGROUND_FRAME_COUNT):
		var frame_path := "%sframe_%02d.png" % [BACKGROUND_FRAME_DIR, i]
		tex.set_frame_texture(i, load(frame_path))
		tex.set_frame_duration(i, BACKGROUND_FRAME_DURATION)
	return tex


## Délègue à Hud.make_plate_button (partagé avec le menu pause, voir
## pause_menu.gd) : même cadre orné, même style, pour que les deux écrans
## les plus "vitrine" du jeu restent visuellement cohérents.
func _add_menu_button(parent: VBoxContainer, text: String, on_press: Callable, icon_path: String = "") -> Button:
	var btn: Button = Hud.make_plate_button(text, on_press, icon_path, 340.0)
	parent.add_child(btn)
	return btn


## Reprend automatiquement l'emplacement le plus récemment utilisé — bouton
## absent (voir _ready) tant qu'aucun emplacement n'a jamais été utilisé, donc
## last_used_slot() ne renvoie -1 qu'à un moment où cette fonction est de
## toute façon inatteignable.
##
## Bug corrigé (signalé à l'audit) : last_used_slot() ne vérifie que la date
## de modification du fichier (voir SaveManager.slot_exists), pas qu'il soit
## effectivement lisible. Sans ce garde, reprendre un emplacement corrompu
## (écriture interrompue par un crash, fichier édité à la main...) envoyait
## silencieusement le joueur dans main.tscn, où empire_view.gd — ne pouvant
## pas non plus faire la différence via has_game_started() — bascule alors
## sur _new_game() : une reprise de partie qui recommence à zéro sans le
## moindre avertissement, indiscernable d'un emplacement jamais commencé.
func _on_continue() -> void:
	var slot: int = SaveManager.last_used_slot()
	if slot < 0:
		return
	if bool(SaveManager.slot_info(slot).get("corrupted", false)):
		_corrupted_dialog.dialog_text = Loc.t("La dernière sauvegarde utilisée (Emplacement %d) semble corrompue et n'a pas pu être chargée. Consultez \"Charger une sauvegarde\" pour voir l'état de vos autres emplacements.") % slot
		_corrupted_dialog.popup_centered()
		return
	SaveManager.current_slot = slot
	Fx.goto_scene("res://scenes/main.tscn")


## Choix de l'emplacement (vide ou à écraser) puis page de graine — voir
## save_slots_controller.gd, mode "new". L'effacement de la sauvegarde et la
## remise à zéro des managers n'interviennent pas ici : la page de graine
## (new_game_setup_controller.gd) s'en charge juste avant de générer la
## carte, seulement une fois le joueur ayant confirmé sa graine — pas avant,
## pour ne rien perdre s'il revient en arrière sans valider.
func _on_new_game() -> void:
	SaveSlotsController.mode = "new"
	Fx.goto_scene("res://scenes/save_slots.tscn")


func _on_load() -> void:
	SaveSlotsController.mode = "load"
	Fx.goto_scene("res://scenes/save_slots.tscn")
