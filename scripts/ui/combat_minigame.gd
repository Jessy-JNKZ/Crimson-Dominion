class_name CombatMinigame
extends CanvasLayer

## Mini-jeu de commandement d'un affrontement (assaut d'un campement / du Roi
## Démon, ou défense de l'Empire face à un raid). Trois écrans successifs, tous
## construits en code comme le reste de l'UI du jeu :
##   1. Ordres : "Prendre le commandement" (mini-jeu) ou "Laisser le
##      Commandant gérer" (tirage automatique sur le rapport de base) ;
##   2. Manches : N décisions Prudent/Équilibré/Risqué qui déplacent le rapport
##      de force dans une marge bornée (voir CombatResolver) ;
##   3. Résolution : verdict, rapport effectif final, pertes.
## Ne modifie JAMAIS l'état du jeu lui-même : il émet `finished(result)` et
## laisse l'appelant (VillageMarker/CombatFlow) appliquer pertes et butin.
##
## `ctx` (voir open) : kind "assault"|"raid", title, subtitle, race (palette et
## nombre de manches), base_ratio, rounds, describe (Callable(result) -> String,
## texte de pertes affiché sur l'écran final), pause_tree (met le jeu en pause
## pendant tout le mini-jeu), timeout (secondes pour choisir avant que le
## Commandant ne gère seul, 0 = jamais).

signal finished(result: Dictionary)

## Habillage par type de campement (fond teinté, couleur d'accent) — une
## première passe simple, un fond illustré pourra les remplacer plus tard.
const PALETTES := {
	"human": {"bg": Color(0.10, 0.08, 0.06), "accent": Color(0.85, 0.7, 0.4)},
	"orc": {"bg": Color(0.06, 0.10, 0.05), "accent": Color(0.55, 0.8, 0.35)},
	"elf": {"bg": Color(0.04, 0.09, 0.09), "accent": Color(0.5, 0.85, 0.7)},
	"saurien": {"bg": Color(0.05, 0.10, 0.07), "accent": Color(0.7, 0.85, 0.3)},
	"mort_vivant": {"bg": Color(0.07, 0.07, 0.10), "accent": Color(0.7, 0.75, 0.9)},
	"nain": {"bg": Color(0.10, 0.07, 0.05), "accent": Color(0.95, 0.6, 0.25)},
	"loup_garou": {"bg": Color(0.04, 0.05, 0.11), "accent": Color(0.6, 0.7, 0.95)},
	"sorciere": {"bg": Color(0.09, 0.04, 0.11), "accent": Color(0.8, 0.5, 0.95)},
	"demon": {"bg": Color(0.12, 0.03, 0.03), "accent": Color(0.95, 0.35, 0.25)},
	"demon_king": {"bg": Color(0.13, 0.0, 0.02), "accent": Color(1.0, 0.25, 0.2)},
	"raid": {"bg": Color(0.08, 0.03, 0.06), "accent": Color(0.9, 0.3, 0.35)},
}
## Seuils du score tactique (voir CombatTactics.score_choice) au-delà desquels
## une manœuvre est jugée bien ou mal adaptée.
const GOOD_SCORE := 0.2
const BAD_SCORE := -0.08
const ALLY_PORTRAIT := "res://assets/images/characters/ashvael_framed.png"
const ALLY_COLOR := Color(0.35, 0.7, 0.42)
const FOE_COLOR := Color(0.72, 0.2, 0.22)

const VERDICT_TITLES := {
	"assault": {
		"crushing_victory": "VICTOIRE ÉCRASANTE",
		"costly_victory": "VICTOIRE CHÈREMENT ACQUISE",
		"defeat_despite_advantage": "DÉFAITE MALGRÉ L'AVANTAGE",
		"defeat": "DÉFAITE",
	},
	"raid": {
		"crushing_victory": "ASSAUT BRISÉ",
		"costly_victory": "ASSAUT REPOUSSÉ DE JUSTESSE",
		"defeat_despite_advantage": "LES DÉFENSES ONT CÉDÉ MALGRÉ L'AVANTAGE",
		"defeat": "LES DÉFENSES ONT CÉDÉ",
	},
}

## Habillage de chaque phase de bataille (voir CombatScenarios.plan) : l'écran
## change entre deux phases (pas seulement entre deux manches de la même
## phase) pour que le joueur sente que la bataille change de nature — teinte
## posée sur la carte (voir BattleMap.animate_phase_tint), couleur du bandeau
## et de l'éclair d'écran.
const PHASE_INFO := {
	"approach": {
		"title": "PHASE D'APPROCHE",
		"desc": "Les deux camps manœuvrent avant le contact : le terrain dicte l'avantage.",
		"tint": Color(0.15, 0.35, 0.18, 0.16), "color": Color(0.6, 0.85, 0.55),
	},
	"engagement": {
		"title": "PHASE D'ENGAGEMENT",
		"desc": "Les lignes se heurtent : chaque manœuvre pèse directement sur l'issue.",
		"tint": Color(0.5, 0.32, 0.08, 0.18), "color": Color(0.95, 0.75, 0.35),
	},
	"decisive": {
		"title": "MOMENT DÉCISIF",
		"desc": "Tout se joue maintenant : la bataille bascule sur ces dernières manœuvres.",
		"tint": Color(0.5, 0.06, 0.06, 0.22), "color": Color(0.95, 0.4, 0.35),
	},
}

var _ctx: Dictionary = {}
var _base: float = 0.5
var _momentum: float = 0.0
var _rounds: Array = []
var _round_idx: int = 0
## Phase de la dernière manche affichée (voir _show_round) — un changement
## déclenche l'écran de transition plutôt que d'enchaîner directement.
var _current_phase: String = ""
var _paused_by_me: bool = false
var _timeout_left: float = 0.0
var _finished: bool = false

var _accent: Color = UiTheme.COL_GOLD
var _stage: HBoxContainer
var _stage_heading: VBoxContainer
var _battle_content: MarginContainer
var _battle_frame: Control
var _stage_actions: HBoxContainer
var _bar: TroopBar
var _adv_bar: AdvantageBar
var _units_total: int = 0
var _accum_loss: float = 0.0
var _loss_shown: float = 0.0
var _ratio_shown: float = 0.5
var _bar_left_label: Label
var _bar_right_label: Label
var _countdown_label: Label
var _map: BattleMap
var _result_overlay: Control
var _player: Dictionary = {}
var _enemy: Dictionary = {}
## Composition de départ (voir _ctx["units"]) — sert à recalculer _player à
## chaque manche à partir des seules unités encore VIVANTES (voir
## _on_choice_pressed) : les unités déjà tombées au combat ne doivent plus
## peser sur le calcul des manœuvres suivantes, ni sur l'affichage de la
## carte (voir BattleMap.update_groups).
var _player_units_original: Dictionary = {}


## Portraits de la troupe : les grands effectifs sont regroupés par type.
class TroopBar extends Control:
	signal unit_portrait_pressed(unit_id: String)
	const MAX_SEGMENTS := 30
	var segments: int = 10
	var slots: Array[Dictionary] = []
	var casualty_order: Array[String] = []
	var unit_hps: Array[Dictionary] = []
	var use_unit_hps: bool = false
	var lost_fraction: float = 0.0:
		set(v):
			lost_fraction = clampf(v, 0.0, 1.0)
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(0, 42)
		mouse_filter = Control.MOUSE_FILTER_STOP
		resized.connect(queue_redraw)

	func setup(units: Dictionary, starting_hp: Dictionary = {}) -> void:
		var total: int = 0
		for id in units:
			total += maxi(0, int(units[id]))
		var batch: int = maxi(1, int(ceil(float(total) / 24.0)))
		for id in units:
			var count: int = maxi(0, int(units[id]))
			for i in range(count):
				casualty_order.append(String(id))
				var initial: Array = starting_hp.get(id, [])
				var data: UnitData = GameData.get_unit(String(id))
				unit_hps.append({"id": String(id), "hp": clampf(float(initial[i]), 0.0, 1.0) if i < initial.size() else 1.0, "max_hp": float(data.hp) if data != null else 1.0})
			var offset: int = 0
			while offset < count:
				var amount: int = mini(batch, count - offset)
				slots.append({"id": String(id), "offset": offset, "start": casualty_order.size() - count + offset, "count": amount, "texture": BattleMap.tex(BattleMap.UNIT_PORTRAIT_DIR + String(id) + ".png")})
				offset += amount
		casualty_order.reverse()
		segments = slots.size()

	func losses() -> Dictionary:
		var result: Dictionary = {}
		if use_unit_hps:
			for unit: Dictionary in unit_hps:
				if float(unit["hp"]) <= 0.00001:
					var id: String = String(unit["id"])
					result[id] = int(result.get(id, 0)) + 1
			return result
		for i in range(CombatResolver.loss_count(casualty_order.size(), lost_fraction)):
			var id: String = casualty_order[i]
			result[id] = int(result.get(id, 0)) + 1
		return result

	func segment_fill(slot: Dictionary) -> float:
		if use_unit_hps:
			var hp_sum: float = 0.0
			var hp_max: float = 0.0
			for i in range(int(slot["start"]), int(slot["start"]) + int(slot["count"])):
				hp_sum += float(unit_hps[i]["hp"]) * float(unit_hps[i]["max_hp"])
				hp_max += float(unit_hps[i]["max_hp"])
			return hp_sum / maxf(hp_max, 1.0)
		# La résolution retire round(total * fraction) unités. Dès qu'une
		# unité est comptée perdue, son segment doit être ENTIEREMENT vide,
		# même si la fraction continue ne l'avait vidé qu'à 90 %.
		var total: int = casualty_order.size()
		var lost: float = maxf(float(CombatResolver.loss_count(total, lost_fraction)), float(total) * lost_fraction)
		var alive: float = float(total) - lost
		return clampf((alive - int(slot["start"])) / int(slot["count"]), 0.0, 1.0)

	func _draw() -> void:
		if slots.is_empty():
			return
		var gap: float = 3.0
		var width: float = (size.x - gap * (slots.size() - 1)) / slots.size()
		var font: Font = get_theme_default_font()
		for i in range(slots.size()):
			var slot: Dictionary = slots[i]
			var fill: float = segment_fill(slot)
			var x: float = i * (width + gap)
			var rect := Rect2(x, 0, width, size.y)
			draw_rect(rect, Color(0.16, 0.06, 0.07, 0.95))
			var tint: Color = CombatMinigame.ALLY_COLOR.lerp(CombatMinigame.FOE_COLOR, clampf(lost_fraction * 1.3, 0.0, 1.0))
			if fill > 0:
				draw_rect(Rect2(x, 0, width * fill, size.y), tint)
				draw_rect(Rect2(x, 0, width * fill, size.y * 0.28), Color(1, 1, 1, 0.11))
			var texture: Texture2D = slot["texture"]
			if texture != null:
				var side: float = minf(width * 0.38, size.y * 0.65)
				draw_texture_rect(texture, Rect2(x + 3, size.y - side - 3, side, side), false, Color.WHITE if fill > 0 else Color(0.3, 0.22, 0.22, 0.6))
			draw_rect(rect, Color(UiTheme.COL_BORDER, 0.55), false, 1.0)
			if use_unit_hps:
				var hp_now: float = 0.0
				var hp_max: float = 0.0
				var alive_count: int = 0
				for unit_index in range(int(slot["start"]), int(slot["start"]) + int(slot["count"])):
					var unit: Dictionary = unit_hps[unit_index]
					hp_now += float(unit["hp"]) * float(unit["max_hp"])
					hp_max += float(unit["max_hp"])
					if float(unit["hp"]) > 0.00001:
						alive_count += 1
				var hp_label: String = "%d/%d HP" % [int(round(hp_now)), int(round(hp_max))]
				draw_string(font, Vector2(x + 2, 10), hp_label, HORIZONTAL_ALIGNMENT_CENTER, width - 4, 9, Color(1, 0.96, 0.86))
				if int(slot["count"]) > 1:
					draw_string(font, Vector2(x + width * 0.4, size.y - 8), "%d/%d" % [alive_count, int(slot["count"])], HORIZONTAL_ALIGNMENT_RIGHT, width * 0.55, 11, Color(0.95, 0.88, 0.8))
			elif width > 45 and (int(slot["count"]) > 1 or fill <= 0):
				var caption: String = "%d/%d" % [int(ceil(fill * int(slot["count"]))), int(slot["count"])] if fill > 0 else "PERDU"
				draw_string(font, Vector2(x + width * 0.4, size.y - 8), caption, HORIZONTAL_ALIGNMENT_RIGHT, width * 0.55, 11, Color(0.95, 0.88, 0.8))
	func _gui_input(event: InputEvent) -> void:
		if slots.is_empty():
			return
		if event is InputEventMouseMotion or event is InputEventMouseButton:
			var gap := 3.0
			var width := (size.x - gap * (slots.size() - 1)) / slots.size()
			var index: int = clampi(int(event.position.x / (width + gap)), 0, slots.size() - 1)
			var slot: Dictionary = slots[index]
			var unit = GameData.get_unit(String(slot["id"]))
			var lost: int = 0
			if use_unit_hps:
				for i in range(int(slot["start"]), int(slot["start"]) + int(slot["count"])):
					if float(unit_hps[i]["hp"]) <= 0.00001:
						lost += 1
			else:
				lost = clampi(int(losses().get(slot["id"], 0)) - int(slot["offset"]), 0, int(slot["count"]))
			var hp_text: String = ""
			if use_unit_hps:
				var now: float = 0.0
				var cap: float = 0.0
				for i in range(int(slot["start"]), int(slot["start"]) + int(slot["count"])):
					now += float(unit_hps[i]["hp"]) * float(unit_hps[i]["max_hp"])
					cap += float(unit_hps[i]["max_hp"])
				hp_text = " — %d/%d HP" % [int(round(now)), int(round(cap))]
			tooltip_text = "%s : %d vivants / %d — %d perdus%s" % [Loc.t(unit.display_name) if unit != null else String(slot["id"]), int(slot["count"]) - lost, int(slot["count"]), lost, hp_text]
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				unit_portrait_pressed.emit(String(slot["id"]))
				accept_event()

## Chances croissantes vers la droite : vert à gauche, rouge à droite.
class AdvantageBar extends Control:
	const MARKER := preload("res://assets/images/ui/assault_frame/decohorizontale.png")
	var ratio: float = 0.5:
		set(v):
			ratio = clampf(v, 0.0, 1.0)
			queue_redraw()
	var roll: float = -1.0:
		set(v):
			roll = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(0, 26)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _x_for(v: float) -> float:
		return size.x * v

	func _draw() -> void:
		var w: float = size.x
		var mid: float = size.y * 0.5
		var track := Rect2(0, mid - 5, w, 10)
		var split: float = _x_for(ratio)
		draw_rect(Rect2(0, track.position.y, split, track.size.y), Color(0.35, 0.7, 0.42, 0.55))
		draw_rect(Rect2(split, track.position.y, w - split, track.size.y), Color(0.72, 0.2, 0.22, 0.55))
		draw_rect(track, UiTheme.COL_BORDER, false, 1.5)
		var marker_size := Vector2(24.0 * float(MARKER.get_width()) / float(MARKER.get_height()), 24.0)
		draw_texture_rect(MARKER, Rect2(Vector2(clampf(split, marker_size.x * 0.5, w - marker_size.x * 0.5), mid) - marker_size * 0.5, marker_size), false)
		if roll >= 0.0:
			# Repère de tirage : un losange doré bien distinct de la frontière
			# ivoire ci-dessus, pour rester lisible même tout proche d'elle.
			var rx: float = _x_for(roll)
			var ry: float = mid
			var pts := PackedVector2Array([Vector2(rx, ry - 9), Vector2(rx + 7, ry), Vector2(rx, ry + 9), Vector2(rx - 7, ry)])
			draw_colored_polygon(pts, Color(0.05, 0.03, 0.02, 0.9))
			draw_polyline(pts + PackedVector2Array([pts[0]]), UiTheme.COL_GOLD, 2.0)


## Point d'entrée unique : crée le mini-jeu sous `host`, prêt à l'emploi.
static func open(host: Node, ctx: Dictionary) -> CombatMinigame:
	var scene: PackedScene = load("res://scenes/combat_minigame.tscn")
	var mg: CombatMinigame = scene.instantiate()
	mg._ctx = ctx
	host.add_child(mg)
	return mg


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 95
	_base = clampf(float(_ctx.get("base_ratio", 0.5)), 0.0, 1.0)
	_timeout_left = float(_ctx.get("timeout", 0.0))
	var palette: Dictionary = PALETTES.get(String(_ctx.get("race", "human")), PALETTES["human"])
	_accent = palette["accent"]
	_player_units_original = (_ctx.get("units", {}) as Dictionary).duplicate()
	_player = CombatTactics.player_profile(_player_units_original)
	_enemy = CombatTactics.enemy_profile(String(_ctx.get("enemy_race", _ctx.get("race", "human"))))
	if bool(_ctx.get("pause_tree", true)):
		_set_paused(true)
	_build_ui()
	_show_orders()
	Sfx.play("mg_open")


func _exit_tree() -> void:
	if not _finished:
		Music.end_session()
	if _paused_by_me:
		get_tree().paused = false


func _process(delta: float) -> void:
	_fit_screen_content()
	if _finished or _timeout_left <= 0.0 or _countdown_label == null:
		return
	_timeout_left -= delta
	if _timeout_left <= 0.0:
		_emit_finished(_auto_result(true))
		return
	_countdown_label.text = Loc.t("Le Commandant gérera seul dans %d s") % int(ceil(_timeout_left))


## Empêche ESC d'ouvrir le menu pause de la scène en dessous pendant le
## mini-jeu.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()


func _set_paused(paused: bool) -> void:
	if paused and not get_tree().paused:
		get_tree().paused = true
		_paused_by_me = true
	elif not paused and _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false


func _open_unit_info(unit_id: String) -> void:
	UnitInfoWindow.show_for(GameData.get_unit(unit_id), layer + 10)


func _open_enemy_info(group: Dictionary) -> void:
	UnitInfoWindow.show_enemy_group(group, layer + 10)


# --------------------------------------------------------------------- UI --
func _build_ui() -> void:
	var root := Control.new()
	root.name = "BattleScreen"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.theme
	add_child(root)

	var backdrop := TextureRect.new()
	backdrop.name = "Background"
	backdrop.texture = load("res://assets/images/ui/bordeau.png")
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(backdrop)

	# La scène appelante reste en mémoire pour conserver troupes et callbacks.
	var content := MarginContainer.new()
	content.name = "Content"
	_battle_content = content
	content.add_theme_constant_override("margin_left", 100)
	content.add_theme_constant_override("margin_right", 100)
	content.add_theme_constant_override("margin_top", 120)
	content.add_theme_constant_override("margin_bottom", 100)
	root.add_child(content)

	var frame := preload("res://scripts/ui/assault_frame.gd").new()
	frame.name = "AssaultFrame"
	_battle_frame = frame
	root.add_child(frame)
	frame.set_anchors_preset(Control.PRESET_TOP_LEFT)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	content.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	vbox.add_child(header)
	header.add_child(_portrait_slot(ALLY_PORTRAIT, false))

	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_child(titles)

	# RichTextLabel + Hud.vampiric_title_bbcode plutôt qu'un simple Label
	# (voir son commentaire d'en-tête) : le titre peut désormais contenir le
	# niveau du campement ("Nv.%d", voir VillageMarker.battle_context), et la
	# police vampirique n'a pas de glyphe pour les chiffres — ce mécanisme
	# les laisse hériter de la police par défaut plutôt que de s'afficher en
	# rectangle vide, tout en gardant le reste du titre dans cette police.
	var title := RichTextLabel.new()
	title.bbcode_enabled = true
	title.fit_content = true
	title.scroll_active = false
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("normal_font_size", 30)
	title.add_theme_color_override("default_color", _accent)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	title.add_theme_constant_override("shadow_outline_size", 3)
	title.text = "[center]%s[/center]" % Hud.vampiric_title_bbcode(String(_ctx.get("title", Loc.t("Bataille"))))
	titles.add_child(title)

	var subtitle := Label.new()
	subtitle.text = String(_ctx.get("subtitle", ""))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD
	subtitle.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	titles.add_child(subtitle)

	var enemy_race: String = String(_ctx.get("enemy_race", _ctx.get("race", "human")))
	if enemy_race == "demon_king":
		header.add_child(_portrait_slot(BattleMap.DEMON_KING_PORTRAIT, false))
	else:
		header.add_child(_portrait_slot(BattleMap.RACE_PORTRAIT_DIR + enemy_race + ".png", true))

	var labels := HBoxContainer.new()
	vbox.add_child(labels)
	_bar_left_label = Label.new()
	_bar_left_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar_left_label.add_theme_color_override("font_color", ALLY_COLOR.lightened(0.3))
	labels.add_child(_bar_left_label)
	_bar_right_label = Label.new()
	_bar_right_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bar_right_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar_right_label.add_theme_color_override("font_color", FOE_COLOR.lightened(0.35))
	labels.add_child(_bar_right_label)

	_adv_bar = AdvantageBar.new()
	# _base (le rapport de force de départ), pas tactical_advantage(0) — voir
	# le commentaire de classe : synchronisé dès le départ avec le texte
	# "Chances de victoire" (_ratio_shown = _base juste en dessous).
	_adv_bar.ratio = _base
	vbox.add_child(_adv_bar)

	_bar = TroopBar.new()
	_segment_count()
	_bar.setup(_player_units_original, _ctx.get("unit_hp_by_type", {}))
	_bar.unit_portrait_pressed.connect(_open_unit_info)
	vbox.add_child(_bar)
	_ratio_shown = _base
	_refresh_bar_labels()

	_map = BattleMap.new()
	_map.custom_minimum_size = Vector2(640, 290)
	_map.setup(_player["groups"], _enemy["groups"], _accent, String(_ctx.get("ally_label", "")), String(_ctx.get("foe_label", "")), String(_ctx.get("enemy_race", _ctx.get("race", "human"))))
	_map.unit_portrait_pressed.connect(_open_unit_info)
	_map.enemy_portrait_pressed.connect(_open_enemy_info)
	_map.custom_minimum_size = Vector2(0, 300)
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_map)
	var commands := VBoxContainer.new()
	commands.size_flags_vertical = Control.SIZE_FILL
	commands.add_theme_constant_override("separation", 10)
	vbox.add_child(commands)
	_stage_heading = VBoxContainer.new()
	_stage_heading.add_theme_constant_override("separation", 4)
	commands.add_child(_stage_heading)
	_stage = HBoxContainer.new()
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.size_flags_vertical = Control.SIZE_FILL
	_stage.add_theme_constant_override("separation", 14)
	commands.add_child(_stage)
	_stage_actions = HBoxContainer.new()
	_stage_actions.add_theme_constant_override("separation", 14)
	commands.add_child(_stage_actions)

## Conserve tout le contenu visible, même sur une fenêtre plus petite.
## Les minima des textes sont recalculés à chaque changement de manche.
func _fit_screen_content() -> void:
	if _battle_content == null:
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	_battle_frame.size = viewport_size
	if _result_overlay != null:
		_result_overlay.size = _map.size
	var design_width: float = maxf(1600.0, viewport_size.x)
	_battle_content.size.x = design_width
	var minimum: Vector2 = _battle_content.get_combined_minimum_size()
	var design_size := Vector2(maxf(design_width, minimum.x), maxf(900.0, minimum.y))
	var factor: float = minf(viewport_size.x / design_size.x, viewport_size.y / design_size.y)
	_battle_content.size = Vector2(design_size.x, maxf(design_size.y, viewport_size.y / factor))
	_battle_content.scale = Vector2.ONE * factor
	_battle_content.position = Vector2((viewport_size.x - design_size.x * factor) * 0.5, 0)

## Emplacement de portrait de l'en-tête : les portraits déjà ornés
## (Ashvael, Roi Démon) sont posés tels quels, les autres reçoivent le cadre
## doré des vignettes d'unités.
func _portrait_slot(path: String, add_frame: bool) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = Vector2(96, 96)
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var t: Texture2D = BattleMap.tex(path)
	if t == null:
		return slot
	# Le cadre doré est opaque en son centre : il passe DERRIÈRE le portrait.
	if add_frame:
		var frame := TextureRect.new()
		frame.texture = BattleMap.tex(BattleMap.FRAME_PATH)
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.stretch_mode = TextureRect.STRETCH_SCALE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		slot.add_child(frame)
	var pic := TextureRect.new()
	pic.texture = t
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	if add_frame:
		pic.offset_left = 10
		pic.offset_top = 10
		pic.offset_right = -10
		pic.offset_bottom = -10
	slot.add_child(pic)
	return slot


func _segment_count() -> int:
	var total: int = 0
	for count in _ctx.get("units", {}).values():
		total += int(count)
	_units_total = total
	return total if total > 0 else 10


## Unités perdues affichées pour une part de troupe perdue (segments vides) —
## voir CombatResolver.visible_loss_count, partagé avec le texte "Unités
## perdues" de battle_context/build_assault_context pour rester cohérent
## avec cette même barre.
func _lost_units(fraction: float) -> int:
	if _units_total <= 0:
		return 0
	if _bar != null and _bar.use_unit_hps:
		return CombatResolver.dead_unit_count(_bar.unit_hps)
	return CombatResolver.loss_count(_units_total, fraction)


func _refresh_bar_labels() -> void:
	var mine: String = String(_ctx.get("ally_label", Loc.t("Votre troupe")))
	if _units_total > 0:
		_bar_left_label.text = Loc.t("%s — %d/%d unités") % [mine, _units_total - _lost_units(_loss_shown), _units_total]
	else:
		_bar_left_label.text = Loc.t("%s — %d %% d'intégrité") % [mine, int(round((1.0 - _loss_shown) * 100.0))]
	_bar_right_label.text = Loc.t("Chances de victoire : %d %%") % int(round(_ratio_shown * 100.0))


## Met à jour les chances de victoire affichées EN TEXTE ET dans la barre
## d'avantage (voir AdvantageBar) avec le MÊME nombre — bug corrigé, signalé :
## la barre affichait jusqu'ici CombatResolver.tactical_advantage(_momentum),
## le momentum SEUL, une grandeur DIFFÉRENTE de `ratio` (le pourcentage
## "Chances de victoire" réellement annoncé, base comprise) passé ici par les
## deux appelants (_on_choice_pressed, _show_result) — les deux pouvaient
## diverger sans que rien ne l'indique.
func _set_bar_ratio(ratio: float, _animate: bool = true) -> void:
	_ratio_shown = ratio
	_refresh_bar_labels()
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_adv_bar, "ratio", ratio, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Fait glisser la barre de troupe vers une nouvelle part de pertes.
func _set_troop_loss(fraction: float) -> void:
	_loss_shown = clampf(fraction, 0.0, 1.0)
	_refresh_bar_labels()
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_bar, "lost_fraction", _loss_shown, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Rang d'apparition du prochain élément de l'écran (voir _reveal_next) : remis à
## zéro à chaque nouvel écran, pour que textes et boutons se dévoilent en
## escalier plutôt que d'un bloc.
var _stage_index: int = 0


func _clear_stage() -> void:
	_stage_index = 0
	_countdown_label = null
	_stage_actions.alignment = BoxContainer.ALIGNMENT_BEGIN
	if _result_overlay != null:
		_result_overlay.queue_free()
		_result_overlay = null
	for c in _stage_heading.get_children():
		_stage_heading.remove_child(c)
		c.queue_free()
	for c in _stage.get_children():
		_stage.remove_child(c)
		c.queue_free()
	for c in _stage_actions.get_children():
		_stage_actions.remove_child(c)
		c.queue_free()


func _add_text(text: String, size: int = 16, color: Color = UiTheme.COL_TEXT, center: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	_stage_heading.add_child(l)
	_reveal_next(l)
	return l


## Regroupe les informations de combat par rôle au lieu d'aligner des
## paragraphes centrés, difficiles à parcourir pendant une manche.
func _add_stage_card(title: String, accent: Color) -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.025, 0.035, 0.62)
	style.border_color = Color(accent.r, accent.g, accent.b, 0.32)
	style.border_width_top = 1
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", style)
	_stage.add_child(card)
	_reveal_next(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	card.add_child(box)
	if title != "":
		var heading := HBoxContainer.new()
		heading.add_theme_constant_override("separation", 7)
		box.add_child(heading)
		var icon_path := "res://assets/images/ui/nav_combat.png"
		if title == Loc.t("Forces adverses"):
			icon_path = "res://assets/images/ui/nav_population.png"
		elif title == Loc.t("Pertes"):
			icon_path = "res://assets/images/ui/icon_exclamation.png"
		elif title == Loc.t("Bilan") or title == Loc.t("Déroulement de la manche"):
			icon_path = "res://assets/images/ui/nav_journal.png"
		elif title == Loc.t("Si le Commandant dirige seul"):
			icon_path = "res://assets/images/ui/nav_crown.png"
		var icon := TextureRect.new()
		icon.texture = BattleMap.tex(icon_path)
		icon.custom_minimum_size = Vector2(18, 18)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = accent
		heading.add_child(icon)
		_card_text(heading, title, 14, accent)
	return box


func _card_text(box: BoxContainer, content: String, font_size: int = 16, color: Color = UiTheme.COL_TEXT) -> Label:
	var label := Label.new()
	label.text = content
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	box.add_child(label)
	return label


func _add_button(text: String, on_press: Callable, min_height: float = 48.0, _pinned: bool = true) -> Button:
	var b := Button.new()
	b.name = "PlateAction"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(420, maxf(min_height, 420.0 / Hud.PLATE_ASPECT))
	b.pressed.connect(on_press)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_stage_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	_stage_actions.add_child(b)
	var plate := TextureRect.new()
	plate.texture = BattleMap.tex(Hud.PLATE_TEXTURE_PATH)
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_SCALE
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var caption := Label.new()
	caption.text = text
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size", 16)
	caption.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	caption.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	caption.add_theme_constant_override("shadow_offset_x", 1)
	caption.add_theme_constant_override("shadow_offset_y", 1)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.offset_left = 46
	caption.offset_right = -46
	b.mouse_entered.connect(func() -> void: plate.modulate = Color(1.18, 1.18, 1.18))
	b.mouse_exited.connect(func() -> void: plate.modulate = Color.WHITE)
	_reveal_next(b)
	return b


## Dévoile un élément de l'écran avec un léger retard proportionnel à son rang
## (voir _stage_index).
func _reveal_next(c: Control) -> void:
	Fx.reveal(c, 0.07 * float(_stage_index), 0.3)
	_stage_index += 1


# ----------------------------------------------------------- écran 1 : ordres --
func _show_orders() -> void:
	_clear_stage()
	var situation: VBoxContainer = _add_stage_card(Loc.t("Situation"), _accent)
	_card_text(situation, String(_ctx.get("intro", "")), 17)
	var intel: VBoxContainer = _add_stage_card(Loc.t("Forces adverses"), FOE_COLOR.lightened(0.3))
	for g: Dictionary in _enemy["groups"]:
		_card_text(intel, "• %s — %d %%" % [Loc.t(String(g["name"])), int(round(float(g["share"]) * 100.0))], 15)
	var odds: VBoxContainer = _add_stage_card(Loc.t("Si le Commandant dirige seul"), _accent)
	_card_text(odds, Loc.t("Chances de victoire : %d %%") % int(round(_base * 100.0)), 19, _accent)
	_card_text(odds, Loc.t("En prenant le commandement, vos choix peuvent modifier ces chances."), 14, UiTheme.COL_TEXT_DIM)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.queue_free()
	if _timeout_left > 0.0:
		_countdown_label = _add_text("", 14, UiTheme.COL_TEXT_GOLD)
	_stage_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	var command := Hud.make_plate_button("Prendre le commandement", _on_command_pressed, "res://assets/images/ui/nav_crown.png", 360.0)
	var delegate := Hud.make_plate_button("Laisser le Commandant gérer", _on_delegate_pressed, "res://assets/images/ui/nav_combat.png", 360.0)
	_stage_actions.add_child(command)
	_stage_actions.add_child(delegate)
	_reveal_next(command)
	_reveal_next(delegate)


func _on_command_pressed() -> void:
	_timeout_left = 0.0
	_set_paused(true)
	Music.start_battle(String(_ctx.get("kind", "assault")), String(_ctx.get("enemy_race", _ctx.get("race", "human"))))
	_rounds = CombatScenarios.draw(String(_ctx.get("kind", "assault")), maxi(1, int(_ctx.get("rounds", 3))), null, String(_ctx.get("weather", "")))
	_round_idx = 0
	_momentum = 0.0
	_accum_loss = 0.0
	_bar.use_unit_hps = true
	_show_round()


func _on_delegate_pressed() -> void:
	_timeout_left = 0.0
	_set_paused(true)
	_show_result(_auto_result(false))


## Le Commandant gère seul, sans la moindre manche (délégué ou temps écoulé) :
## personne n'a choisi de manœuvre pour répartir les pertes adverses groupe
## par groupe (voir CombatTactics.apply_enemy_losses), donc un seul lot global
## (voir CombatResolver.delegated_enemy_loss_fraction) réparti au hasard entre
## groupes encore vivants — pour que l'écran de résultat n'affiche pas une
## armée adverse restée à 100 % après une victoire écrasante du Commandant.
func _auto_result(timed_out: bool) -> Dictionary:
	var res: Dictionary = CombatResolver.auto_battle(_base)
	res["auto_timeout"] = timed_out
	var enemy_loss: float = CombatResolver.delegated_enemy_loss_fraction(float(res["effective_ratio"]), bool(res["victory"]))
	var auto_hit: Dictionary = CombatTactics.apply_enemy_losses(_enemy, {}, enemy_loss)
	_map.update_groups(_player["groups"], _enemy["groups"])
	_map.show_hits(auto_hit, int(round(float(res["loss_fraction"]) * float(_units_total))))
	return res


# ---------------------------------------------------------- écran 2 : manches --
## Point d'entrée d'une manche : si sa phase diffère de la dernière affichée
## (y compris la toute première, _current_phase valant "" au départ), l'écran
## de transition (_show_phase_transition) s'intercale avant son contenu —
## sinon (deuxième manche d'engagement, par ex.) on enchaîne directement.
func _show_round() -> void:
	var phase: String = String((_rounds[_round_idx] as Dictionary)["phase"])
	if phase != _current_phase:
		_current_phase = phase
		_show_phase_transition(phase)
	else:
		_show_round_content()


## Écran intercalaire annonçant la nouvelle phase : bandeau titré, ambiance
## visuelle (teinte de la carte, éclair d'écran) et sonore propres à cette
## phase, avant de laisser la main à _show_round_content.
func _show_phase_transition(phase: String) -> void:
	_clear_stage()
	var info: Dictionary = PHASE_INFO.get(phase, PHASE_INFO["approach"])
	var color: Color = info["color"]
	_map.animate_phase_tint(info["tint"])
	Fx.screen_flash(self, Color(color.r, color.g, color.b, 0.3), 0.5)
	Sfx.play("mg_phase_transition")
	var spacer_top := Control.new()
	spacer_top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer_top.queue_free()
	var title := _add_text(Loc.t(String(info["title"])), 30, color)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UiTheme.speaker_name_font())
	_add_text(Loc.t(String(info["desc"])), 16, UiTheme.COL_TEXT_DIM)
	var spacer_bottom := Control.new()
	spacer_bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer_bottom.queue_free()
	_add_button(Loc.t("Continuer"), _show_round_content, 54)


func _show_round_content() -> void:
	_clear_stage()
	var scenario: Dictionary = _rounds[_round_idx]
	if String(scenario["terrain"]) != "":
		_map.set_terrain(String(scenario["terrain"]))
		Music.set_ambience(_map.terrain)
	_map.play_scenario_intro(String(scenario["id"]))
	_add_text(Loc.t("Manche %d / %d") % [_round_idx + 1, _rounds.size()], 15, _accent, false)
	var situation: VBoxContainer = _add_stage_card(Loc.t("Sur le terrain"), _accent)
	_card_text(situation, CombatScenarios.format_text(String(scenario["text"]), String(_enemy["foe"])), 18)
	_add_text(Loc.t("Choisissez une manœuvre"), 15, UiTheme.COL_TEXT_GOLD, false)
	var choices: Array = scenario["choices"]
	# Ne propose jamais une manœuvre qui exige une classe d'unité dont le
	# joueur ne dispose d'AUCUN exemplaire encore vivant dans cette troupe
	# (voir CombatTactics.class_count, choice["requires_class"]) — demandé :
	# "je ne veux plus d'une décision qui propose de tirer à distance si il ne
	# dispose pas d'unité distante". Filet de sécurité : si ce filtrage ne
	# laissait AUCUN choix (armée entièrement anéantie sur une classe rare, cas
	# extrême), les 3 choix d'origine restent affichés plutôt que de bloquer
	# la manche sans aucun bouton.
	var visible_indices: Array[int] = []
	for i in range(choices.size()):
		var req: String = String((choices[i] as Dictionary).get("requires_class", ""))
		if req == "" or CombatTactics.class_count(_player, req) > 0:
			visible_indices.append(i)
	if visible_indices.is_empty():
		for i in range(choices.size()):
			visible_indices.append(i)
	for shown_i in range(visible_indices.size()):
		var i: int = visible_indices[shown_i]
		_add_button("%d.  %s" % [shown_i + 1, Loc.t(String(choices[i]["text"]))], _on_choice_pressed.bind(i), 52, false)


func _on_choice_pressed(index: int) -> void:
	SessionLog.record("_on_choice_pressed", {"index": index})
	_map.stop_scenario_intro()
	var scenario: Dictionary = _rounds[_round_idx]
	var choice: Dictionary = scenario["choices"][index]
	var evaluation: Dictionary = CombatTactics.score_choice(choice, _player, _enemy)
	var explanation: Array = CombatTactics.explain(choice, evaluation, _player, _enemy)
	# Bonus lié au NOMBRE d'unités de la classe exigée (voir
	# CombatTactics.class_scale_bonus/CLASS_SCALE_WEIGHT) — demandé : le taux
	# de réussite doit varier avec l'effectif disponible, pas seulement avec
	# un simple "en a / n'en a pas".
	var req_class: String = String(choice.get("requires_class", ""))
	if req_class != "":
		evaluation["score"] = clampf(float(evaluation["score"]) + CombatTactics.class_scale_bonus(_player, req_class), -1.0, 1.0)
	var score: float = float(evaluation["score"])
	var gain: float = CombatResolver.tactic_momentum(score, int(choice["risk"]))
	_momentum += gain
	_set_bar_ratio(CombatResolver.effective_ratio(_base, _momentum))
	var lost_before: int = _lost_units(_accum_loss)
	var round_damage: float = CombatResolver.round_loss_fraction(score, _rounds.size(), CombatResolver.effective_ratio(_base, _momentum))
	CombatResolver.apply_tactical_damage(_bar.unit_hps, choice, round_damage)
	_accum_loss = float(_lost_units(0.0)) / float(maxi(_units_total, 1))
	_set_troop_loss(_accum_loss)
	var lost_this_round: int = _lost_units(_accum_loss) - lost_before
	# Les unités déjà tombées ne pèsent plus sur les manœuvres SUIVANTES (voir
	# _player_units_original en tête de fichier) : on ne touche jamais aux
	# manches déjà résolues, seulement au profil utilisé à partir d'ici.
	var alive_units: Dictionary = {}
	var casualties: Dictionary = {}
	casualties = _bar.losses()
	for unit_id in _player_units_original:
		alive_units[unit_id] = maxi(0, int(_player_units_original[unit_id]) - int(casualties.get(unit_id, 0)))
	_player = CombatTactics.player_profile(alive_units)
	# Symétrique côté ennemi (voir CombatResolver.round_enemy_loss_fraction/
	# CombatTactics.apply_enemy_losses) : leurs groupes s'amenuisent aussi,
	# concentré sur ceux que CETTE manœuvre exposait plutôt qu'étalé au hasard.
	var enemy_loss_frac: float = CombatResolver.round_enemy_loss_fraction(score, _rounds.size())
	var enemy_hit: Dictionary = CombatTactics.apply_enemy_losses(_enemy, choice, enemy_loss_frac)
	_map.update_groups(_player["groups"], _enemy["groups"])
	# Charge des deux camps, éclats et balafres sur les groupes touchés, nombres
	# flottants (-38 %, ANÉANTI !), secousse : voir BattleMap.show_hits.
	_map.show_hits(enemy_hit, lost_this_round)
	_map.move_player(String(choice["move"]))
	Sfx.play("mg_choice_%d" % clampi(int(choice["risk"]), 0, 2))
	Sfx.play("mg_move_" + String(choice["move"]))
	Sfx.play("ui_tick")
	var good: bool = score >= GOOD_SCORE
	var bad: bool = score <= BAD_SCORE
	if good or bad:
		_map.flash(good)
	Sfx.play("mg_good" if good else ("mg_bad" if bad else "mg_neutral"))
	if good:
		Fx.sparkles(self, get_viewport().get_visible_rect().size * Vector2(0.5, 0.45), 26)
	_clear_stage()
	var outcome: String = Loc.t(String(choice["good"])) if good else (Loc.t(String(choice["bad"])) if bad else Loc.t("L'affrontement reste indécis : la manœuvre n'a rien de décisif."))
	var outcome_color: Color = Color(0.55, 0.88, 0.55) if good else (Color(0.95, 0.45, 0.4) if bad else UiTheme.COL_TEXT_GOLD)
	var report: VBoxContainer = _add_stage_card(Loc.t("Déroulement de la manche"), outcome_color)
	(report.get_parent() as Control).size_flags_stretch_ratio = 2.0
	var action: String = Loc.t(String(choice["text"])).trim_suffix(".")
	if action.contains(":"):
		action = action.get_slice(":", 1).strip_edges()
	var narrative: String = Loc.t("Vous avez donné l'ordre de %s.") % (action.left(1).to_lower() + action.substr(1))
	narrative += " " + outcome
	for line in explanation:
		if not String(line).begins_with("Vous n'aviez"):
			narrative += " " + String(line)
	for line in explanation:
		if String(line).begins_with("Vous n'aviez"):
			narrative += " Cependant, " + String(line).left(1).to_lower() + String(line).substr(1)
	_card_text(report, narrative, 18)
	var losses: VBoxContainer = _add_stage_card(Loc.t("Pertes"), Color(0.95, 0.62, 0.45))
	if _units_total > 0:
		_card_text(losses, Loc.t("Votre troupe : %d cette manche — %d/%d au total") % [lost_this_round, _lost_units(_accum_loss), _units_total], 15, Color(0.95, 0.6, 0.55) if lost_this_round > 0 else UiTheme.COL_TEXT)
	for group_name in enemy_hit:
		var fraction_lost: float = float(enemy_hit[group_name])
		if fraction_lost <= 0.004:
			continue
		var group_dead: bool = false
		for g2: Dictionary in _enemy["groups"]:
			if String(g2["name"]) == group_name and float(g2.get("remaining", 1.0)) <= 0.0015:
				group_dead = true
		if group_dead:
			_card_text(losses, Loc.t("Ennemi : %s — anéantis") % Loc.t(group_name), 15, Color(0.95, 0.55, 0.5))
		else:
			_card_text(losses, Loc.t("Ennemi : %s — −%d %%") % [Loc.t(group_name), int(round(fraction_lost * 100.0))], 15, Color(0.9, 0.68, 0.5))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.queue_free()
	var last: bool = _round_idx >= _rounds.size() - 1
	_add_button(Loc.t("Voir l'issue de la bataille") if last else Loc.t("Manche suivante"), _on_next_pressed, 54)


func _on_next_pressed() -> void:
	_round_idx += 1
	_map.reset_player()
	if _round_idx >= _rounds.size():
		var final_result: Dictionary = CombatResolver.make_result(_base, _momentum, true)
		var required_fraction: float = CombatResolver.commanded_loss_fraction(_accum_loss, float(final_result["effective_ratio"]), bool(final_result["victory"]))
		var extra: int = maxi(0, CombatResolver.loss_count(_units_total, required_fraction) - CombatResolver.dead_unit_count(_bar.unit_hps))
		for _i in range(extra):
			var target: Dictionary = {}
			for unit: Dictionary in _bar.unit_hps:
				if float(unit["hp"]) > 0.00001 and (target.is_empty() or float(unit["hp"]) < float(target["hp"])):
					target = unit
			if not target.is_empty():
				target["hp"] = 0.0
		final_result["loss_fraction"] = float(CombatResolver.dead_unit_count(_bar.unit_hps)) / float(maxi(_units_total, 1))
		_show_result(final_result)
	else:
		_show_round()


# ------------------------------------------------------ écran 3 : résolution --
func _show_result(result: Dictionary) -> void:
	_clear_stage()
	_set_bar_ratio(float(result["effective_ratio"]))
	# Repère de tirage (voir AdvantageBar.roll/CombatResolver.make_result) :
	# montre concrètement où le sort est tombé par rapport à la frontière —
	# posé seulement ICI, une fois l'issue connue, jamais pendant les manches.
	_adv_bar.roll = float(result.get("roll", -1.0))
	_set_troop_loss(float(result["loss_fraction"]))
	var kind: String = String(_ctx.get("kind", "assault"))
	var titles: Dictionary = VERDICT_TITLES.get(kind, VERDICT_TITLES["assault"])
	var win: bool = bool(result["victory"])
	Music.play_jingle(win)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if win:
		Fx.confetti_rain(self, Vector2(vp.x * 0.5, -10.0), vp.x * 0.7, 110)
		if String(result["verdict"]) == "crushing_victory":
			Fx.fireworks(self, Rect2(vp.x * 0.25, vp.y * 0.1, vp.x * 0.5, vp.y * 0.25), 5, 0.35)
	else:
		Fx.embers(self, Vector2(vp.x * 0.5, vp.y + 5.0), vp.x * 0.5, 40)
	var verdict_color: Color = Color(0.6, 0.92, 0.55) if win else Color(0.95, 0.4, 0.38)
	_show_verdict_overlay(Loc.t(String(titles[String(result["verdict"])])), win, verdict_color)
	var report: VBoxContainer = _add_stage_card(Loc.t("Bilan"), _accent)
	if bool(result.get("commanded", false)):
		_card_text(report, Loc.t("Chances finales : %d %% (au départ : %d %%)") % [int(round(float(result["effective_ratio"]) * 100.0)), int(round(float(result["base_ratio"]) * 100.0))], 16, UiTheme.COL_TEXT_DIM)
	else:
		_card_text(report, Loc.t("Le Commandant a dirigé la bataille — %d %% de chances.") % int(round(float(result["effective_ratio"]) * 100.0)), 16, UiTheme.COL_TEXT_DIM)
	var describe: Callable = _ctx.get("describe", Callable())
	if describe.is_valid():
		_card_text(report, String(describe.call(result)), 17)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.queue_free()
	_add_button(Loc.t("Continuer"), func() -> void: _emit_finished(result), 54)


func _show_verdict_overlay(title: String, victory: bool, accent: Color) -> void:
	var overlay := Control.new()
	overlay.name = "VerdictOverlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.add_child(overlay)
	_result_overlay = overlay
	overlay.position = Vector2.ZERO
	overlay.size = _map.size
	var veil := ColorRect.new()
	veil.color = Color(0.025, 0.01, 0.015, 0.76)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 12)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(stack)
	var crest := TextureRect.new()
	crest.texture = BattleMap.tex("res://assets/images/ui/assault_frame/decohautcentre.png")
	crest.custom_minimum_size = Vector2(80, 90)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(crest)
	var eyebrow := Label.new()
	eyebrow.text = Loc.t("VICTOIRE") if victory else Loc.t("DÉFAITE")
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.add_theme_font_size_override("font_size", 22)
	eyebrow.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	stack.add_child(eyebrow)
	var verdict := Label.new()
	verdict.name = "VerdictTitle"
	verdict.text = title
	verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	verdict.custom_minimum_size.x = minf(1000.0, _map.size.x * 0.85)
	verdict.add_theme_font_override("font", UiTheme.speaker_name_font())
	verdict.add_theme_font_size_override("font_size", 54)
	verdict.add_theme_color_override("font_color", accent)
	verdict.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	verdict.add_theme_constant_override("shadow_outline_size", 8)
	stack.add_child(verdict)
	var flourish := TextureRect.new()
	flourish.texture = BattleMap.tex("res://assets/images/ui/assault_frame/decohorizontale.png")
	flourish.custom_minimum_size = Vector2(64, 54)
	flourish.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flourish.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flourish.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(flourish)
	veil.modulate.a = 0.0
	stack.modulate.a = 0.0
	stack.scale = Vector2(1.35, 1.35)
	stack.pivot_offset = stack.get_combined_minimum_size() * 0.5
	var intro := overlay.create_tween().set_parallel(true)
	intro.tween_property(veil, "modulate:a", 1.0, 0.45)
	intro.tween_property(stack, "modulate:a", 1.0, 0.45).set_delay(0.15)
	intro.tween_property(stack, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var pulse := crest.create_tween().set_loops(3)
	pulse.tween_property(crest, "modulate", Color(1.35, 1.22, 1.05), 0.9)
	pulse.tween_property(crest, "modulate", Color.WHITE, 0.9)
	if victory:
		Fx.sparkles(self, get_viewport().get_visible_rect().size * Vector2(0.5, 0.43), 42)


func _emit_finished(result: Dictionary) -> void:
	if _finished:
		return
	_finished = true
	Music.end_session()
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false
	if _bar.use_unit_hps:
		var hp_by_type: Dictionary = {}
		for unit: Dictionary in _bar.unit_hps:
			var id: String = String(unit["id"])
			if not hp_by_type.has(id):
				hp_by_type[id] = []
			(hp_by_type[id] as Array).append(float(unit["hp"]))
		result["unit_hp_by_type"] = hp_by_type
	else:
		result["casualty_order"] = _bar.casualty_order.duplicate()
	finished.emit(result)
	queue_free()
