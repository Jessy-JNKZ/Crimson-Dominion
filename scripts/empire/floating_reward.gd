class_name FloatingReward
extends Node2D

## Petit encart flottant (icône + montant, une ligne par gain) qui monte
## puis s'efface, affiché à la fouille d'une tombe (voir empire_view.gd.
## _on_grave_clicked) — signalé : cliquer une tombe faisait gagner des
## ressources sans le moindre retour visuel, seule la barre de ressources en
## haut de l'écran (facilement manquée) en témoignait. Correction demandée :
## la première version n'affichait que du texte ("+22 Sang") — reprend
## désormais la même icône que partout ailleurs dans le jeu (voir
## Hud.make_resource_icon/make_unit_portrait), pas seulement le nom.
## Autonome (pas un enfant de GraveMarker, qui disparaît immédiatement) :
## spawn() l'ajoute directement à buildings_container et se libère lui-même
## une fois l'animation terminée.

const RISE_DISTANCE := 46.0
const DURATION := 1.1
const ICON_SIZE := 20.0


## world_pos : position de la tombe fouillée (voir GraveMarker.position).
## entries : une entrée par gain, {"amount": int} + soit {"resource_id":
## String} (voir Hud.make_resource_icon), soit {"unit_data": UnitData} (voir
## Hud.make_unit_portrait).
static func spawn(parent: Node, world_pos: Vector2, entries: Array[Dictionary]) -> void:
	var fx := FloatingReward.new()
	parent.add_child(fx)
	fx.position = world_pos
	fx.z_index = 4096 # toujours au-dessus de tout le reste, voir Building._update_z_index

	var box := VBoxContainer.new()
	box.position = Vector2(-55, -52)
	box.custom_minimum_size = Vector2(110, 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	fx.add_child(box)

	for entry: Dictionary in entries:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 4)
		box.add_child(row)

		var unit_data: UnitData = entry.get("unit_data")
		if unit_data != null:
			row.add_child(Hud.make_unit_portrait(unit_data, ICON_SIZE))
		else:
			row.add_child(Hud.make_resource_icon(String(entry.get("resource_id", "")), ICON_SIZE))

		var lbl := Label.new()
		lbl.text = "+%d" % int(entry.get("amount", 0))
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
		lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
		lbl.add_theme_constant_override("shadow_offset_x", 1)
		lbl.add_theme_constant_override("shadow_offset_y", 1)
		row.add_child(lbl)

	var tween := fx.create_tween()
	tween.set_parallel(true)
	tween.tween_property(fx, "position:y", fx.position.y - RISE_DISTANCE, DURATION).set_trans(Tween.TRANS_SINE)
	tween.tween_property(box, "modulate:a", 0.0, DURATION * 0.5).set_delay(DURATION * 0.5)
	tween.chain().tween_callback(fx.queue_free)
