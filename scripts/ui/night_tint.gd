extends ColorRect

## Filtre bleuté plein écran pendant la nuit (voir TimeManager.is_night) —
## volontairement discret (NIGHT_COLOR.a) pour que tout reste bien visible,
## avec un fondu progressif plutôt qu'un changement brutal au crépuscule/à
## l'aube. Même widget réutilisé dans l'Empire et sur la Carte du monde (voir
## empire_view.gd/world_map_controller.gd) : instancié dans SA PROPRE
## CanvasLayer de calque 1, ajoutée à l'arbre avant celle du Hud — les deux
## partagent le même calque, et un CanvasLayer ajouté plus tard se dessine
## par-dessus les précédentes à calque égal, donc le Hud reste TOUJOURS
## au-dessus du filtre (jamais teinté lui-même), lui-même toujours au-dessus
## du sol/des bâtiments/troupes (calque de base 0, non enveloppés dans une
## CanvasLayer).
##
## Pas de class_name : instancié via preload(...).new(), comme mood_smiley.gd.

const NIGHT_COLOR := Color(0.08, 0.14, 0.34, 0.16)
const FADE_SECONDS := 3.0

var _tween: Tween


func _ready() -> void:
	# Bug corrigé : set_anchors_preset(PRESET_FULL_RECT) laissait ce
	# ColorRect à size=(0,0) dans ce contexte précis (CanvasLayer "orpheline"
	# créée à la volée, sans autre Control dedans) — contrairement à
	# _dialogue_backdrop (même ColorRect plein cadre, mais enfant direct du
	# Hud lui-même) qui, lui, se dimensionne correctement. Plutôt que de
	# chercher pourquoi cette seule combinaison échoue à hériter du rect du
	# viewport via les ancres, la taille est fixée EXPLICITEMENT ici et
	# re-synchronisée sur size_changed (redimensionnement de fenêtre).
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = NIGHT_COLOR
	modulate.a = 1.0 if TimeManager.is_night() else 0.0
	_sync_to_viewport()
	get_viewport().size_changed.connect(_sync_to_viewport)


func _sync_to_viewport() -> void:
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size


func set_night(is_night: bool) -> void:
	var target: float = 1.0 if is_night else 0.0
	if is_equal_approx(modulate.a, target):
		return
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", target, FADE_SECONDS)
