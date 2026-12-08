class_name VillageMarker
extends Node2D

## Camp ennemi (humain, orc ou elfe) sur la carte du monde. L'assaut se joue
## désormais entièrement ici, sans changer de scène : le joueur compose sa
## troupe dans le panneau de gauche (world_map_controller.gd), "Lancer
## l'assaut" fait apparaître un WorldTroop qui voyage jusqu'ici (le camp
## clignote en rouge pendant le trajet), puis le combat s'engage
## automatiquement à l'arrivée — le joueur choisit alors de prendre le
## commandement (mini-jeu, voir CombatMinigame) ou de laisser le Commandant
## gérer (voir CombatResolver) ; la bataille se résout d'un coup. Victoire :
## butin accordé instantanément, la troupe (amputée de ses pertes) rentre.
## Défaite : les survivantes battent en retraite sans butin, ou sont toutes
## perdues.
##
## Chaque village a un niveau de difficulté (1-3, tiré au hasard à la
## génération de la carte) qui augmente à la fois ses PV et ses dégâts.

signal clicked(marker: VillageMarker)
signal changed
## Émis quand le combat se conclut de lui-même (victoire ou défaite), pour
## que world_map_controller.gd fasse apparaître le drapeau de retour — à la
## différence d'un rappel manuel (begin_travel_back), où c'est l'appelant
## qui crée déjà ce drapeau lui-même juste après ; réutiliser "changed" pour
## les deux aurait risqué un double drapeau (l'appelant du rappel n'a pas
## encore enregistré le sien au moment où "changed" part).
signal combat_resolved

enum State { IDLE, TRAVELING_OUT, IN_COMBAT, TRAVELING_BACK }

const MAX_LEVEL := 3
const STATE_NAMES := ["idle", "traveling_out", "in_combat", "traveling_back"]

const HP_BASE := 600.0
const HP_PER_LEVEL := 450.0
const DPS_BASE := 14.0
const DPS_PER_LEVEL := 11.0

## Butin rééquilibré par DIFFICULTÉ du campement — puissance de race ET
## niveau ENSEMBLE (voir power_for), pas un simple multiplicateur de niveau
## appliqué à un montant fixe par ressource comme avant ce correctif (bug
## corrigé, signalé, capture à l'appui) : un campement Humain Nv.1 — le plus
## faible accessible dès le début — rapportait déjà 540 Sang pour une limite
## de départ à 500, et un Mort-Vivant Nv.1 600 Poussière d'Ossements pour une
## limite à 300. L'ancien système ne variait QUE par niveau (LOOT_LEVEL_MULT
## seul) : un Démon Nv.1, bien plus coriace (voir RACE_POWER_MULT), rapportait
## ainsi EXACTEMENT le même Sang de Démon qu'un Loup-Garou Nv.1.
##
## Base commune proportionnelle à la puissance du camp et au plafond propre
## à la ressource. Le Sang ordinaire et les Os reçoivent un supplément ciblé
## pour que les premiers raids vaillent le trajet et les pertes potentielles ;
## les sangs spéciaux et matériaux avancés gardent leur progression actuelle.
## Le calcul centralisé dans loot_amount_for est partagé avec le rattrapage
## hors carte (WorldMapTicker), y compris l'arrondi au nombre entier.
const LOOT_WEAKEST_CAMP_POWER := 77.9
const LOOT_WEAKEST_CAMP_SHARE := 0.13
const LOOT_POWER_RATE := LOOT_WEAKEST_CAMP_SHARE / LOOT_WEAKEST_CAMP_POWER
const LOOT_RESOURCE_MULT := {"blood": 1.5, "bone_dust": 1.8}
## Un Humain Nv.1 libère un Thrall, puis 2/3 aux niveaux suivants. L'ancien
## 2/4/5 saturait très vite les logements et divisait les revenus par cinq
## via la pénalité d'humeur, annulant le bénéfice des raids successifs.
const LOOT_THRALLS_RATE := 1.0 / 91.7

## Multiplicateur de puissance par race (voir village_max_hp_for_level/
## village_dps) : reflète l'ordre de puissance demandé, du plus faible
## (Mort-Vivant) au plus redoutable (Démon, unique sur la Carte). S'ajoute
## AU niveau (1-3) du campement, pas à sa place — un campement Démon de
## niveau 1 reste déjà plus coriace qu'un campement Humain de niveau 3.
## "demon_king" (voir DemonKingMarker, qui étend cette classe pour réutiliser
## tout ce système de combat) : le Roi Démon lui-même, adversaire final,
## distinct du campement "demon" ordinaire ci-dessus (rare mais banal). Au
## niveau 3 (MAX_LEVEL, voir DemonKingMarker.setup_as_demon_king) : puissance
## ≈ 1394 (sqrt(9000 x 216), à comparer aux ≈ 581 d'un campement Démon Nv.3)
## — un cran nettement au-dessus de tout le reste, mais pas hors d'atteinte
## d'une armée tardive complète. Valeur de départ, ajustable librement (voir
## demandé : "version minimale" pour une première itération).
const RACE_POWER_MULT := {
	"mort_vivant": 0.85, "human": 1.0, "orc": 1.05, "saurien": 1.15,
	"elf": 1.15, "nain": 1.3, "loup_garou": 1.5, "sorciere": 1.75, "demon": 2.5,
	"demon_king": 6.0,
}

## Un campement vaincu reste grisé et impossible à réattaquer pendant cette
## durée (secondes) — le temps qu'il "se relève". Tunable : ajuster cette
## seule constante si 20 minutes s'avère trop long/court à l'usage.
const DEFEAT_COOLDOWN_SECONDS := 1200.0

## Vitesse à laquelle le liseré clignote (radians/s) pendant le trajet
## aller, et pendant le combat (plus rapide, pour bien distinguer les deux).
const BLINK_SPEED_TRAVEL := 4.0
const BLINK_SPEED_COMBAT := 8.0

var village_name: String = ""
var village_color: Color = Color(0.5, 0.4, 0.3)
var icon_text: String = "V"
var size_cells: Vector2i = Vector2i(2, 2)
var race: String = "human" # "human" | "orc" | "elf" | "saurien" | "mort_vivant" | "nain" | "loup_garou" | "sorciere" | "demon"
## Ressources octroyées en cas de victoire (voir _loot_amounts/_resolve_victory) —
## un village peut en octroyer une ou deux (ex. Elfe : sang elfique + Bois).
## "blood" (le Sang classique) déclenche EN PLUS un petit butin de Thralls ;
## aucune autre entrée n'y donne droit.
var loot_resources: Array[String] = ["blood"]
var level: int = 1
## Illustrations remplaçant le bloc isométrique procédural (voir
## _build_sprite_visual) — plusieurs variantes possibles par race pour
## varier l'aspect des nombreux campements humains sur une grande carte ;
## voir world_map_controller.VILLAGE_RACES.
var sprite_paths: Array[String] = []
## Laquelle des deux variantes afficher, et si elle est retournée en
## miroir horizontal — tirés une fois pour toutes à la génération de la
## carte (voir WorldMapGenerator._roll_sprite_variant) et persistés.
var sprite_variant: int = 0
var sprite_mirrored: bool = false

var state: State = State.IDLE
var assigned_units: Dictionary = {} # unit_id -> count, composition de la troupe en cours d'assaut
var max_hp: float = 0.0
var hp: float = 0.0
var troop_max_hp: float = 0.0
var troop_hp: float = 0.0
## Une entrée par unité individuelle de la troupe (et non par type comme
## assigned_units) : {"unit_id": String, "hp": float, "max_hp": float}.
## Mélangée une fois pour toutes dans begin_assault (ordre aléatoire des
## blocs de vie affichés, voir troop_hp_blocks). Les dégâts subis
## s'appliquent séquentiellement à la première entrée encore en vie (voir
## _apply_damage_to_troop) : quand son hp tombe à 0, cette unité précise est
## perdue pour de bon (voir _lose_unit) — retirée de la Population, pas
## seulement "de retour au foyer" comme un assaut gagné/rappelé.
var roster: Array = []
var last_outcome: String = "" # "" | "victory" | "defeat" | "recalled"
var last_loot_text: String = ""
## Butin de la dernière victoire, structuré : {"resources": {id: montant},
## "thralls": n} — sert aux icônes du journal (voir last_loot_text pour le
## texte).
var last_loot: Dictionary = {}
## Détails de la dernière bataille (voir resolve_battle) : chance de victoire
## annoncée, troupe engagée, pertes, et qui a commandé. Sert au journal de la
## Carte.
var last_battle: Dictionary = {}

## Faux tant qu'aucune troupe n'est arrivée sur place (aller simple, pas
## besoin d'un assaut complet — un unique Thrall envoyé en éclaireur suffit,
## voir on_arrived_outbound) : nom/niveau restent masqués au-dessus de
## l'image (voir _level_label/_name_label) et la side bar (voir
## world_map_controller._refresh_village_panel) affiche un texte générique à
## la place. Ne redevient JAMAIS faux une fois vrai — persisté (voir
## load_combat_state/world_map_controller._save_world_map) comme le
## brouillard de guerre, une découverte reste acquise.
var scouted: bool = false

## Vrai dès que `level` a été verrouillé pour de bon — voir
## world_map_controller._instantiate_village_entry/WorldMapGenerator.
## random_level_for_throne : le niveau d'un campement n'est plus figé une
## fois pour toutes à la génération de la carte (demandé, suite à l'audit :
## la difficulté doit suivre la progression du Trône du joueur), mais reste
## néanmoins verrouillé DÉFINITIVEMENT dès la toute première fois que ce
## campement est instancié (donc devient accessible) — jamais retouché
## ensuite, y compris si le Trône continue de monter après coup, pour ne
## jamais surprendre le joueur sur un campement déjà repéré. Persisté comme
## `scouted` ci-dessus (voir world_map_controller._save_world_map).
var level_finalized: bool = false

## Horodatage Unix auquel le campement redevient attaquable après une
## victoire du joueur (voir _resolve_victory/DEFEAT_COOLDOWN_SECONDS) — 0
## tant qu'il n'a jamais été vaincu. Persiste avec le reste de l'état de
## combat (voir load_combat_state / world_map_controller._save_world_map).
var cooldown_end_unix: float = 0.0

var _corners: Dictionary = {}
var _height: float = 0.0
var _hovered: bool = false
var _blink_t: float = 0.0
var _was_on_cooldown: bool = false
var _button: Button
var _hp_bars: Control
var _village_hp_bar: ProgressBar
## Remplace un unique ProgressBar par un bloc de PV par unité (voir roster/
## troop_hp_blocks) : reconstruit à chaque changement d'effectif (arrivée au
## combat, unité perdue) par _rebuild_troop_hp_block_bars, valeurs
## rafraîchies à chaque tick par _refresh_troop_hp_block_bars.
var _troop_hp_blocks_box: HBoxContainer
var _troop_hp_block_bars: Array = []
var _combat_label: Label
var _cooldown_label: Label
var _sprite_rect: TextureRect
var _level_label: Label
var _name_label: Label
var _flame_particles: CPUParticles2D
var _flame_origin: Vector2
var _flame_half_width: float = 20.0
static var _flame_texture: Texture2D


func setup(p_name: String, p_color: Color, p_icon: String, p_size: Vector2i, p_race: String = "human", p_loot_resources: Array[String] = ["blood"], p_level: int = 1, p_sprite_paths: Array[String] = [], p_sprite_variant: int = 0, p_sprite_mirrored: bool = false) -> void:
	village_name = p_name
	village_color = p_color
	icon_text = p_icon
	size_cells = p_size
	race = p_race
	loot_resources = p_loot_resources.duplicate()
	level = clampi(p_level, 1, MAX_LEVEL)
	sprite_paths = p_sprite_paths
	sprite_variant = p_sprite_variant
	sprite_mirrored = p_sprite_mirrored
	_corners = IsoGrid.footprint_corners(size_cells)
	_height = IsoGrid.block_height(size_cells)
	_build_visuals()
	queue_redraw()


func _build_visuals() -> void:
	var top: Vector2 = _corners["top"]
	var right: Vector2 = _corners["right"]
	var left: Vector2 = _corners["left"]
	var bottom: Vector2 = _corners["bottom"]
	var min_x: float = minf(minf(top.x, right.x), minf(left.x, bottom.x))
	var max_x: float = maxf(maxf(top.x, right.x), maxf(left.x, bottom.x))
	var min_y: float = top.y - _height
	var max_y: float = bottom.y

	_button = Button.new()
	_button.position = Vector2(min_x, min_y)
	_button.size = Vector2(max_x - min_x, max_y - min_y)
	_button.flat = true
	_button.focus_mode = Control.FOCUS_NONE
	var empty_sb := StyleBoxEmpty.new()
	_button.add_theme_stylebox_override("normal", empty_sb)
	_button.add_theme_stylebox_override("hover", empty_sb)
	_button.add_theme_stylebox_override("pressed", empty_sb)
	_button.add_theme_stylebox_override("focus", empty_sb)
	add_child(_button)
	_button.pressed.connect(func() -> void: clicked.emit(self))
	_button.mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
	_button.mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())

	# L'illustration remplace entièrement le bloc procédural et son
	# icône-lettre (voir _draw, qui saute le bloc coloré dans ce cas) ;
	# min_y glisse alors au sommet réel de l'image plutôt que du bloc
	# générique, pour que nom/niveau/barres de vie restent bien au-dessus.
	if not sprite_paths.is_empty():
		var sprite_height: float = _build_sprite_visual(min_x, max_x, bottom)
		if sprite_height > 0.0:
			min_y = bottom.y - sprite_height
	else:
		var roof_center: Vector2 = (top + right + bottom + left) / 4.0 - Vector2(0, _height)
		var icon := Label.new()
		icon.text = icon_text
		icon.size = Vector2(48, 20)
		icon.position = roof_center - Vector2(24, 10)
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.add_theme_font_size_override("font_size", 15)
		icon.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
		add_child(icon)

	# Nom et niveau flottent AU-DESSUS du toit, centrés sur la largeur réelle
	# de l'emprise (et non sur le seul coin "bottom", qui ne coïncide avec le
	# centre que pour une empreinte carrée).
	var center_x: float = (min_x + max_x) / 2.0
	_flame_origin = Vector2(center_x, min_y + (max_y - min_y) * 0.58)
	_flame_half_width = clampf((max_x - min_x) * 0.27, 16.0, 40.0)

	# Compte à rebours du temps de recharge (voir _refresh_cooldown_label) :
	# encore plus haut que le niveau/nom, masqué tant que le campement n'est
	# pas sur le flanc.
	_cooldown_label = Label.new()
	_cooldown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cooldown_label.size = Vector2(90, 14)
	_cooldown_label.position = Vector2(center_x - 45, min_y - 46)
	_cooldown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cooldown_label.add_theme_font_size_override("font_size", 9)
	_cooldown_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.3))
	_cooldown_label.visible = false
	add_child(_cooldown_label)

	_level_label = Label.new()
	_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_label.size = Vector2(80, 14)
	_level_label.position = Vector2(center_x - 40, min_y - 32)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.add_theme_font_size_override("font_size", 9)
	_level_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_level_label.text = "Nv.%d" % level
	add_child(_level_label)

	_name_label = Label.new()
	_name_label.text = village_name
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.position = Vector2(center_x - 40, min_y - 18)
	_name_label.size = Vector2(80, 16)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 9)
	add_child(_name_label)

	# Masqués tant que le campement n'a jamais été atteint par une troupe
	# (voir scouted/_refresh_scout_visibility) — restaurés visibles par
	# load_combat_state si la sauvegarde le sait déjà découvert.
	_refresh_scout_visibility()

	# Barres de vie du combat (camp vs troupe) : construites masquées, ne
	# s'affichent que pendant l'état IN_COMBAT (voir _refresh_combat_visual).
	_hp_bars = Control.new()
	_hp_bars.position = Vector2(center_x - 45, min_y - 60)
	_hp_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bars.visible = false
	add_child(_hp_bars)

	_combat_label = Label.new()
	_combat_label.text = Loc.t("⚔ Combat en cours")
	_combat_label.size = Vector2(90, 14)
	_combat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combat_label.add_theme_font_size_override("font_size", 9)
	_combat_label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.2))
	_hp_bars.add_child(_combat_label)

	_village_hp_bar = ProgressBar.new()
	_village_hp_bar.position = Vector2(0, 14)
	_village_hp_bar.size = Vector2(90, 6)
	_village_hp_bar.show_percentage = false
	# ProgressBar réserve de la hauteur pour son texte de pourcentage selon la
	# taille de police par défaut du thème (16px) même quand show_percentage
	# est faux — sans ce réglage, la barre s'affiche ~27px de haut au lieu
	# des 6px demandés et recouvre nom/niveau juste en dessous (voir
	# _level_label/_name_label, révélés au même instant que ces barres —
	# voir on_arrived_outbound).
	_village_hp_bar.add_theme_font_size_override("font_size", 8)
	_village_hp_bar.add_theme_color_override("font_color", Color(0.8, 0.2, 0.2))
	var village_fill := StyleBoxFlat.new()
	village_fill.bg_color = Color(0.75, 0.15, 0.15)
	_village_hp_bar.add_theme_stylebox_override("fill", village_fill)
	_hp_bars.add_child(_village_hp_bar)
	# La taille grimpe seule à ~27px de haut dès l'entrée dans l'arbre (le
	# cache de thème utilisé par le calcul de taille minimale d'un
	# ProgressBar ne semble pas retenir tout de suite le font_size réduit
	# ci-dessus) : réaffirmée après coup plutôt qu'avant, seul ordre qui
	# fonctionne de manière fiable (vérifié).
	_village_hp_bar.size = Vector2(90, 6)

	_troop_hp_blocks_box = HBoxContainer.new()
	_troop_hp_blocks_box.position = Vector2(0, 22)
	_troop_hp_blocks_box.size = Vector2(90, 6)
	_troop_hp_blocks_box.add_theme_constant_override("separation", 1)
	_troop_hp_blocks_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bars.add_child(_troop_hp_blocks_box)


## Affiche l'illustration dédiée de la race (voir sprite_paths) à la place
## du bloc isométrique procédural — même technique que
## ResourceNode._build_sprite_visual : ancrée par son bas sur le point bas
## de l'emprise, mise à l'échelle sur la largeur réelle, hauteur déduite du
## ratio d'origine de l'image. Retourne la hauteur obtenue (0.0 si aucune
## texture n'a pu être chargée).
func _build_sprite_visual(min_x: float, max_x: float, bottom: Vector2) -> float:
	if sprite_paths.is_empty():
		return 0.0
	var idx: int = clampi(sprite_variant, 0, sprite_paths.size() - 1)
	var path: String = sprite_paths[idx]
	if path == "":
		return 0.0
	var tex: Texture2D = load(path)
	if tex == null:
		return 0.0
	var width: float = max_x - min_x
	var height: float = width * (float(tex.get_height()) / float(tex.get_width()))
	_sprite_rect = TextureRect.new()
	_sprite_rect.texture = tex
	_sprite_rect.flip_h = sprite_mirrored
	_sprite_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_sprite_rect.position = Vector2(min_x, bottom.y - height)
	_sprite_rect.size = Vector2(width, height)
	_sprite_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sprite_rect)
	move_child(_sprite_rect, 0) # sous le bouton de clic et les étiquettes
	_refresh_sprite_tint()
	return height


## Grise l'illustration (via modulate, l'image ne peut pas être redessinée
## désaturée comme le bloc procédural — voir _draw) tant que le campement
## est sur le flanc après une victoire. Appelé à chaque bascule de cooldown
## détectée dans _process, et à la restauration d'une sauvegarde.
func _refresh_sprite_tint() -> void:
	if _sprite_rect == null:
		return
	_sprite_rect.modulate = Color(0.5, 0.5, 0.5, 1.0) if is_on_cooldown() else Color(1.0, 1.0, 1.0, 1.0)


## Texture légère, créée une seule fois, pour que les particules aient une
## silhouette de flamme plutôt qu'un carré blanc.
static func _get_flame_texture() -> Texture2D:
	if _flame_texture != null:
		return _flame_texture
	var image := Image.create(16, 24, false, Image.FORMAT_RGBA8)
	for y in range(24):
		var progress := (float(y) + 0.5) / 24.0
		var half_width := (1.0 + 6.5 * pow(progress, 0.7)) * (1.0 - 0.35 * progress)
		for x in range(16):
			var edge := 1.0 - absf(float(x) - 7.5) / half_width
			var alpha := clampf(edge * 2.0, 0.0, 1.0) * pow(sin(PI * progress), 0.6)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	_flame_texture = ImageTexture.create_from_image(image)
	return _flame_texture


func _start_cooldown_flames() -> void:
	if _flame_particles != null:
		return
	var flames := CPUParticles2D.new()
	flames.texture = _get_flame_texture()
	flames.position = _flame_origin
	flames.z_index = 2
	flames.amount = 22
	flames.lifetime = 0.85
	flames.preprocess = flames.lifetime
	flames.one_shot = false
	flames.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	flames.emission_rect_extents = Vector2(_flame_half_width, 3.0)
	flames.direction = Vector2.UP
	flames.spread = 18.0
	flames.initial_velocity_min = 13.0
	flames.initial_velocity_max = 32.0
	flames.gravity = Vector2(0.0, -7.0)
	flames.scale_amount_min = 0.45
	flames.scale_amount_max = 0.85
	var colors := Gradient.new()
	colors.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	colors.colors = PackedColorArray([
		Color(1.0, 0.95, 0.48, 0.15), Color(1.0, 0.65, 0.12, 0.9),
		Color(0.92, 0.22, 0.04, 0.72), Color(0.35, 0.04, 0.02, 0.0),
	])
	flames.color_ramp = colors
	add_child(flames)
	_flame_particles = flames
	flames.emitting = true


func _sync_cooldown_visuals() -> void:
	var on_cooldown := is_on_cooldown()
	_was_on_cooldown = on_cooldown
	queue_redraw()
	_refresh_sprite_tint()
	if on_cooldown:
		_refresh_cooldown_label()
		_start_cooldown_flames()
	else:
		if _cooldown_label != null:
			_cooldown_label.visible = false
		if _flame_particles != null:
			_flame_particles.emitting = false
			_flame_particles.queue_free()
			_flame_particles = null


## Bascule nom/niveau visibles au-dessus de l'image — voir `scouted`.
func _refresh_scout_visibility() -> void:
	if _level_label != null:
		_level_label.visible = scouted
	if _name_label != null:
		_name_label.visible = scouted


func _draw() -> void:
	if _corners.is_empty():
		return
	var top: Vector2 = _corners["top"]
	var right: Vector2 = _corners["right"]
	var left: Vector2 = _corners["left"]
	var bottom: Vector2 = _corners["bottom"]

	if not sprite_paths.is_empty():
		# Le bloc coloré procédural est entièrement remplacé par l'image
		# (voir _build_visuals) — seuls les liserés d'état restent dessinés,
		# sur le contour au sol de l'emprise (pas de décalage "up" : ce
		# décalage simulait la hauteur du bloc procédural que l'image
		# remplace déjà visuellement). Le grisé de cooldown, lui, passe par
		# le modulate de l'image (voir _refresh_sprite_tint) plutôt que par
		# une couleur de remplissage recalculée ici.
		var flat_outline := PackedVector2Array([top, right, bottom, left, top])
		if state == State.TRAVELING_OUT:
			var pulse: float = 0.5 + 0.5 * sin(_blink_t * BLINK_SPEED_TRAVEL)
			draw_polyline(flat_outline, Color(1.0, 0.15, 0.15, 0.5 + 0.5 * pulse), 3.0 + pulse * 2.0)
		elif state == State.IN_COMBAT:
			var pulse: float = 0.5 + 0.5 * sin(_blink_t * BLINK_SPEED_COMBAT)
			draw_polyline(flat_outline, Color(1.0, 0.55, 0.1, 0.6 + 0.4 * pulse), 3.0 + pulse * 1.5)
		else:
			draw_polyline(flat_outline, UiTheme.COL_ENEMY_OUTLINE, 3.0)
		if _hovered:
			draw_polyline(flat_outline, UiTheme.COL_HOVER_OUTLINE, 3.5)
		return

	var up := Vector2(0, -_height)

	# Grisé (désaturé et assombri) tant qu'il est sur le flanc après une
	# victoire (voir DEFEAT_COOLDOWN_SECONDS) — repérable de loin, sans
	# avoir à survoler/cliquer pour découvrir qu'il est inattaquable. Pas de
	# Color.desaturated() en GDScript (n'existe pas) : mélange manuel vers
	# un gris neutre à la place.
	var grey: float = (village_color.r + village_color.g + village_color.b) / 3.0
	var base_color: Color = village_color.lerp(Color(grey, grey, grey, village_color.a), 0.75).darkened(0.35) if is_on_cooldown() else village_color
	var left_face: Color = base_color.darkened(0.28)
	var right_face: Color = base_color.darkened(0.45)
	draw_colored_polygon(PackedVector2Array([left, bottom, bottom + up, left + up]), left_face)
	draw_colored_polygon(PackedVector2Array([right, bottom, bottom + up, right + up]), right_face)
	draw_colored_polygon(PackedVector2Array([top + up, right + up, bottom + up, left + up]), base_color)
	var outline := PackedVector2Array([top + up, right + up, bottom + up, left + up, top + up])
	draw_polyline(outline, Color(0, 0, 0, 0.5), 1.5)

	if state == State.TRAVELING_OUT:
		# Clignote en rouge pour signaler que c'est bien cette zone que la
		# troupe en approche s'apprête à attaquer.
		var pulse: float = 0.5 + 0.5 * sin(_blink_t * BLINK_SPEED_TRAVEL)
		draw_polyline(outline, Color(1.0, 0.15, 0.15, 0.5 + 0.5 * pulse), 3.0 + pulse * 2.0)
	elif state == State.IN_COMBAT:
		# Pulsation orange distincte pendant l'engagement lui-même — les
		# barres de vie qui s'affrontent restent l'indicateur principal.
		var pulse: float = 0.5 + 0.5 * sin(_blink_t * BLINK_SPEED_COMBAT)
		draw_polyline(outline, Color(1.0, 0.55, 0.1, 0.6 + 0.4 * pulse), 3.0 + pulse * 1.5)
	else:
		draw_polyline(outline, UiTheme.COL_ENEMY_OUTLINE, 3.0)
	if _hovered:
		draw_polyline(outline, UiTheme.COL_HOVER_OUTLINE, 3.5)


func _process(delta: float) -> void:
	if state == State.TRAVELING_OUT or state == State.IN_COMBAT:
		_blink_t += delta
		queue_redraw()

	var on_cooldown: bool = is_on_cooldown()
	if on_cooldown != _was_on_cooldown:
		_sync_cooldown_visuals()
	if on_cooldown:
		_refresh_cooldown_label()





## Aucun combat en temps réel : à l'arrivée d'une troupe (state IN_COMBAT), la
## bataille se résout d'un coup — soit par le mini-jeu de commandement (voir
## battle_context/CombatMinigame puis resolve_battle), soit par le Commandant
## automatique (auto_resolve : tirage sur le rapport de base, sans manches).
## Voir CombatResolver. (Remplace l'ancien duel de barres de vie en temps réel
## et son rattrapage fast_forward.)
func battle_context() -> Dictionary:
	var hp_by_type: Dictionary = {}
	for entry: Dictionary in roster:
		if float(entry["hp"]) > 0.0:
			var id: String = String(entry["unit_id"])
			if not hp_by_type.has(id):
				hp_by_type[id] = []
			(hp_by_type[id] as Array).append(float(entry["hp"]) / maxf(float(entry["max_hp"]), 1.0))
	var player_power: float = CombatResolver.units_power(_alive_units())
	var camp_power: float = power_score()
	return {
		"kind": "assault",
		# Niveau du campement ajouté au titre (demandé) — voir CombatMinigame,
		# qui l'affiche via Hud.vampiric_title_bbcode/RichTextLabel : la police
		# vampirique de ce titre n'a pas de glyphe pour les chiffres (voir son
		# commentaire), le "Nv.%d" doit donc passer par ce même mécanisme
		# plutôt qu'un simple Label, sans quoi le niveau s'afficherait comme
		# un rectangle vide.
		"title": "%s — Nv.%d" % [village_name, level],
		"subtitle": Loc.t("Puissance de la troupe : %d — puissance du campement : %d") % [int(round(player_power)), int(round(camp_power))],
		"race": race,
		"enemy_race": race,
		"units": _alive_units(), "unit_hp_by_type": hp_by_type,
		"intro": Loc.t("Votre troupe est arrivée devant %s. Qui mènera la bataille ?") % village_name,
		"ally_label": Loc.t("Votre troupe"),
		"foe_label": Loc.t("Campement"),
		"base_ratio": CombatResolver.base_ratio(player_power, camp_power),
		"rounds": CombatResolver.rounds_for(race),
		"timeout": 0.0,
		"pause_tree": true,
		# Voir WeatherManager/CombatScenarios.draw : la météo DE LA CARTE au
		# moment où la troupe arrive devient celle du mini-jeu d'assaut.
		"weather": WeatherManager.current,
		"describe": func(result: Dictionary) -> String:
			var alive: int = _alive_count()
			# Même arrondi que les portraits et les pertes réellement appliquées.
			var count: int = CombatResolver.loss_count(alive, float(result["loss_fraction"]))
			if count <= 0:
				return Loc.t("Aucune unité perdue.")
			return Loc.t("Unités perdues : %d sur %d.") % [count, alive],
	}


func _alive_units() -> Dictionary:
	var units: Dictionary = {}
	for entry: Dictionary in roster:
		if float(entry["hp"]) > 0.0:
			var id: String = String(entry["unit_id"])
			units[id] = int(units.get(id, 0)) + 1
	return units


func _alive_count() -> int:
	var n := 0
	for entry: Dictionary in roster:
		if float(entry["hp"]) > 0.0:
			n += 1
	return n


## Le Commandant gère seul : tirage sur le rapport de base, sans manches.
func auto_resolve() -> Dictionary:
	if state != State.IN_COMBAT:
		return {}
	var result: Dictionary = CombatResolver.auto_battle(float(battle_context()["base_ratio"]))
	resolve_battle(result)
	return result


## Applique un résultat de CombatResolver : pertes de troupe (unités retirées
## de la Population pour de bon, voir CombatResolver.apply_losses_to_roster)
## puis victoire (butin, retour, cooldown) ou défaite (retraite des survivants).
func resolve_battle(result: Dictionary) -> void:
	if state != State.IN_COMBAT:
		return
	var alive_before: int = _alive_count()
	if result.has("unit_hp_by_type"):
		CombatResolver.apply_tactical_hp_to_roster(roster, result["unit_hp_by_type"])
	else:
		CombatResolver.apply_losses_to_roster(roster, float(result["loss_fraction"]), result.get("casualty_order", []))
	last_battle = {
		"chance": float(result.get("base_ratio", 0.0)), "effective": float(result.get("effective_ratio", 0.0)),
		"sent": alive_before, "lost": alive_before - _alive_count(), "commanded": bool(result.get("commanded", false)),
	}
	troop_hp = 0.0
	for entry: Dictionary in roster:
		troop_hp += float(entry["hp"])
	if bool(result["victory"]):
		_resolve_victory()
	else:
		_resolve_defeat()


## Résumé normalisé de l'issue du dernier combat — même forme que les
## rapports hors ligne de WorldMapTicker._reports (voir empire_view.gd.
## _on_battle_report) : les deux chemins (ici en direct sur la Carte, là-bas
## pendant que le joueur est dans l'Empire) alimentent ainsi la même carte
## visuelle (voir Hud.build_battle_result_card) sans code dupliqué ni
## distinction chez l'appelant.
func toast_data() -> Dictionary:
	return {
		"village": village_name, "race": race, "level": level,
		"victory": last_outcome == "victory",
		"lost": int(last_battle.get("lost", 0)),
		"loot_res": last_loot.get("resources", {}), "thralls": int(last_loot.get("thralls", 0)),
	}


func is_on_cooldown() -> bool:
	return Time.get_unix_time_from_system() < cooldown_end_unix


func _refresh_cooldown_label() -> void:
	if _cooldown_label == null:
		return
	var remaining: float = maxf(0.0, cooldown_end_unix - Time.get_unix_time_from_system())
	var secs: int = int(ceil(remaining))
	_cooldown_label.text = "%d:%02d" % [secs / 60, secs % 60]
	_cooldown_label.visible = true


func village_max_hp_for_level() -> float:
	return (HP_BASE + HP_PER_LEVEL * float(level - 1)) * float(RACE_POWER_MULT.get(race, 1.0))


func village_dps() -> float:
	return (DPS_BASE + DPS_PER_LEVEL * float(level - 1)) * float(RACE_POWER_MULT.get(race, 1.0))


## Statistique unique et comparable résumant la force d'un campement (voir
## _selection_stats/power_for_units côté world_map_controller.gd pour
## l'équivalent d'une troupe du joueur — MÊME formule des deux côtés,
## demandé, pour qu'un coup d'œil suffise à comparer les deux) : moyenne
## géométrique des PV et des dégâts/s, pas une simple somme — un campement
## avec beaucoup de PV mais peu de dégâts (ou l'inverse) ne doit pas
## paraître aussi redoutable qu'un campement équilibré sur les deux plans à
## valeurs comparables.
func power_score() -> float:
	return power_for(race, level)


## Version statique de power_score, utilisable SANS instance (voir Hud/
## world_map_controller.gd pour l'affichage, et WorldMapGenerator pour la
## comparaison à la puissance d'une troupe du joueur).
## N'est PLUS utilisée pour décider de l'éloignement d'un campement à la
## génération (voir WorldMapGenerator.VILLAGE_DISTANCE_TIER/
## _village_distance_bias) : les multiplicateurs de race réels sont trop
## resserrés pour les races faibles/moyennes une fois mélangés à la variance
## de niveau, ce qui collait Orc/Saurien/Elfe au même rayon que Humain/
## Mort-Vivant au lieu de les repousser plus loin (signalé) — un rang FIXE
## par race sépare nettement chaque palier, indépendamment du niveau tiré.
static func power_for(p_race: String, p_level: int) -> float:
	var mult: float = float(RACE_POWER_MULT.get(p_race, 1.0))
	var hp: float = (HP_BASE + HP_PER_LEVEL * float(p_level - 1)) * mult
	var dps: float = (DPS_BASE + DPS_PER_LEVEL * float(p_level - 1)) * mult
	return sqrt(hp * dps)


## Ne compte que les unités encore en vie du roster (voir roster) : un bloc
## de vie tombé à 0 ne participe plus aux dégâts infligés au campement, la
## troupe s'affaiblit donc réellement à mesure qu'elle perd des unités.
## Applique aussi les synergies de troupe (voir UnitData.synergy_bonus_*/
## synergy_penalty_* et _synergy_multiplier) : certaines unités frappent plus
## fort en présence de certains alliés, plus rarement moins fort en présence
## de certains autres. +50% la nuit (voir TimeManager.night_multiplier,
## demandé) — un bonus au JOUEUR qui assaille, jamais au campement qui se
## défend (voir village_dps, jamais multiplié par ceci).
func troop_dps() -> float:
	var total := 0.0
	var present_types: Dictionary = {} # unit_id -> true, unités encore vivantes de CETTE troupe
	for entry: Dictionary in roster:
		if float(entry["hp"]) > 0.0:
			present_types[String(entry["unit_id"])] = true
	for entry: Dictionary in roster:
		if float(entry["hp"]) <= 0.0:
			continue
		var d: UnitData = GameData.get_unit(String(entry["unit_id"]))
		if d != null and d.attack_interval > 0.0:
			total += (float(d.damage) / d.attack_interval) * _synergy_multiplier(d, present_types)
	return total * TimeManager.night_multiplier()


## Multiplicateur de dégâts d'une unité selon la composition ACTUELLE de sa
## troupe : +synergy_bonus_mult si un allié listé dans synergy_bonus_unit_ids
## est présent (vivant), -synergy_penalty_mult si un "rival" listé dans
## synergy_penalty_unit_ids l'est aussi — les deux peuvent se cumuler (une
## unité peut apprécier certains compagnons et en détester d'autres à la
## fois). Jamais sous 0.1 : une synergie négative affaiblit, ne réduit
## jamais l'unité à une contribution nulle ou négative.
func _synergy_multiplier(d: UnitData, present_types: Dictionary) -> float:
	var mult := 1.0
	for ally_id in d.synergy_bonus_unit_ids:
		if present_types.has(String(ally_id)):
			mult += d.synergy_bonus_mult
			break
	for foe_id in d.synergy_penalty_unit_ids:
		if present_types.has(String(foe_id)):
			mult -= d.synergy_penalty_mult
			break
	return maxf(mult, 0.1)


func _compute_troop_hp() -> float:
	var total := 0.0
	for unit_id in assigned_units:
		var d: UnitData = GameData.get_unit(String(unit_id))
		if d != null:
			total += float(d.hp) * float(assigned_units[unit_id])
	return total


## Construit la troupe unité par unité (voir roster) à partir de la
## composition choisie, dans un ordre aléatoire — c'est cet ordre qui
## détermine quel bloc de vie encaisse les dégâts en premier (voir
## _apply_damage_to_troop).
func _build_roster(units: Dictionary) -> void:
	roster.clear()
	for unit_id in units:
		var d: UnitData = GameData.get_unit(String(unit_id))
		if d == null:
			continue
		for i in range(int(units[unit_id])):
			roster.append({"unit_id": String(unit_id), "hp": float(d.hp), "max_hp": float(d.hp)})
	roster.shuffle()


## Un bloc par unité de la troupe (survivante ou non), dans l'ordre où elles
## encaissent les dégâts — pour que la barre de vie de la troupe (voir
## world_map_controller._update_combat_bars et le mini-affichage au-dessus du
## marqueur) se scinde visuellement en autant de segments que d'unités
## envoyées, chacun représentant le PV de CETTE unité précise.
func troop_hp_blocks() -> Array:
	var blocks: Array = []
	for entry: Dictionary in roster:
		blocks.append({"hp": float(entry["hp"]), "max_hp": float(entry["max_hp"])})
	return blocks


## Reconstruit la mini-barre au-dessus du marqueur en autant de segments que
## roster compte d'unités — appelé quand l'effectif change (arrivée au
## combat, unité perdue), pas à chaque frame (voir _refresh_troop_hp_block_bars).
func _rebuild_troop_hp_block_bars() -> void:
	if _troop_hp_blocks_box == null:
		return
	for c in _troop_hp_blocks_box.get_children():
		c.queue_free()
	_troop_hp_block_bars.clear()
	if roster.is_empty():
		return
	var width_per_block: float = 90.0 / float(roster.size())
	for i in range(roster.size()):
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(maxf(1.0, width_per_block - 1.0), 6)
		bar.show_percentage = false
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.35, 0.75, 0.4)
		bar.add_theme_stylebox_override("fill", fill)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.2, 0.1, 0.1, 0.8)
		bar.add_theme_stylebox_override("background", bg)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_troop_hp_blocks_box.add_child(bar)
		_troop_hp_block_bars.append(bar)
	_refresh_troop_hp_block_bars()


## Rafraîchit seulement les valeurs (voir _rebuild_troop_hp_block_bars pour
## la reconstruction des segments eux-mêmes) — appelé à chaque tick de combat.
func _refresh_troop_hp_block_bars() -> void:
	var blocks: Array = troop_hp_blocks()
	if blocks.size() != _troop_hp_block_bars.size():
		_rebuild_troop_hp_block_bars()
		return
	for i in range(blocks.size()):
		var block: Dictionary = blocks[i]
		var max_hp: float = float(block["max_hp"])
		_troop_hp_block_bars[i].value = (float(block["hp"]) / max_hp) * 100.0 if max_hp > 0.0 else 0.0


## Applique `amount` de dégâts séquentiellement en partant du DERNIER bloc
## du roster (le plus à droite dans l'affichage, voir troop_hp_blocks) vers
## le premier — l'unité encore en vie la plus à droite encaisse en
## priorité, le surplus éventuel (elle meurt avant d'avoir absorbé tous les
## dégâts) rejaillit sur la suivante à sa gauche — jamais de dégâts
## "perdus" au moment où un bloc se vide.
func _apply_damage_to_troop(amount: float) -> void:
	var remaining: float = amount
	for i in range(roster.size() - 1, -1, -1):
		if remaining <= 0.0:
			break
		var entry: Dictionary = roster[i]
		if float(entry["hp"]) <= 0.0:
			continue
		var take: float = minf(remaining, float(entry["hp"]))
		entry["hp"] = float(entry["hp"]) - take
		remaining -= take
		if float(entry["hp"]) <= 0.0:
			entry["hp"] = 0.0
			_lose_unit(entry)
	troop_hp = 0.0
	for entry2: Dictionary in roster:
		troop_hp += float(entry2["hp"])


## Une unité dont le bloc de vie vient de tomber à 0 est perdue pour de bon —
## retirée de la Population (voir ArmyManager.remove_deployed_unit_permanently),
## contrairement à une troupe qui rentre victorieuse ou rappelée à temps.
func _lose_unit(entry: Dictionary) -> void:
	ArmyManager.remove_deployed_unit_permanently(String(entry["unit_id"]), 1)


## Recompte assigned_units (par type, pour l'affichage "Unités restantes :")
## à partir des seules entrées encore en vie du roster — après un combat, ce
## n'est plus forcément la composition envoyée au départ.
func _rebuild_assigned_units_from_survivors() -> void:
	var survivors: Dictionary = {}
	for entry: Dictionary in roster:
		if float(entry["hp"]) > 0.0:
			var id: String = String(entry["unit_id"])
			survivors[id] = int(survivors.get(id, 0)) + 1
	assigned_units = survivors


func can_configure_assault() -> bool:
	return state == State.IDLE and not is_on_cooldown()


## Appelé par world_map_controller une fois les unités choisies déjà
## déployées via ArmyManager.deploy_unit (voir _on_launch_assault_pressed) :
## calcule les PV des deux camps et passe en trajet aller. Le WorldTroop
## lui-même est créé par l'appelant, qui connaît l'ancre de l'Empire.
func begin_assault(units: Dictionary) -> void:
	SessionLog.record("begin_assault", {"village": village_name, "position": str(position), "race": race, "level": level, "units": units})
	if not can_configure_assault():
		return
	assigned_units = units.duplicate()
	_build_roster(units)
	max_hp = village_max_hp_for_level()
	hp = max_hp
	troop_max_hp = _compute_troop_hp()
	troop_hp = troop_max_hp
	last_outcome = ""
	last_loot_text = ""
	last_loot = {}
	state = State.TRAVELING_OUT
	_blink_t = 0.0
	changed.emit()
	queue_redraw()


func on_arrived_outbound() -> void:
	state = State.IN_COMBAT
	_blink_t = 0.0
	# Une troupe (même un unique Thrall envoyé en éclaireur) qui atteint le
	# campement révèle son identité pour de bon — voir `scouted`.
	scouted = true
	_refresh_scout_visibility()
	# Plus de barres de vie en temps réel au-dessus du campement : la bataille
	# se résout d'un coup (voir battle_context/resolve_battle).
	changed.emit()
	queue_redraw()


## Rappel manuel : seulement possible avant que le combat ne s'engage
## ("annuler l'envoi" en cas d'erreur) — une fois IN_COMBAT, le combat se
## joue jusqu'à son terme automatiquement.
func can_recall() -> bool:
	return state == State.TRAVELING_OUT


func begin_travel_back() -> void:
	if not can_recall():
		return
	last_outcome = "recalled"
	state = State.TRAVELING_BACK
	changed.emit()
	queue_redraw()


func _resolve_victory() -> void:
	last_outcome = "victory"
	GuildManager.record_camp_victory(race, level, int(last_battle.get("lost", 0)), bool(last_battle.get("commanded", false)))
	# Certaines unités engagées peuvent avoir péri en cours de route (leur
	# bloc de vie individuel tombé à 0, voir _apply_damage_to_troop) même si
	# la troupe l'emporte au global — assigned_units (utilisé par
	# l'affichage "Unités restantes :") doit refléter les survivantes
	# seulement, pas la composition envoyée au départ.
	_rebuild_assigned_units_from_survivors()
	state = State.TRAVELING_BACK
	# Le campement vaincu reste grisé et inattaquable un long moment (voir
	# DEFEAT_COOLDOWN_SECONDS, can_configure_assault) — évite de pouvoir le
	# repiller en boucle immédiatement après l'avoir déjà vidé.
	cooldown_end_unix = Time.get_unix_time_from_system() + DEFEAT_COOLDOWN_SECONDS
	_sync_cooldown_visuals()
	if _hp_bars != null:
		_hp_bars.visible = false
	# Plus de Poussière d'Ossements "de base" implicite pour tous les
	# campements (retiré, demandé) : chaque ressource octroyée vient
	# uniquement de loot_resources désormais (voir _loot_amounts, qui donne
	# plus d'Os au Mort-Vivant qu'à l'Orc).
	var loot: Dictionary = _loot_amounts()
	var loot_data: Dictionary = {}
	var loot_thralls_total: int = 0
	var parts: Array[String] = []
	for resource_id in loot:
		var requested: int = int(loot[resource_id])
		var before: float = ResourceManager.get_amount(String(resource_id))
		ResourceManager.grant(String(resource_id), float(requested))
		var amount: int = roundi(ResourceManager.get_amount(String(resource_id)) - before)
		loot_data[String(resource_id)] = amount
		var label: String = Loc.t("Os") if String(resource_id) == "bone_dust" else Hud.resource_display_name(String(resource_id))
		parts.append("%d %s" % [amount, label])
	if loot_resources.has("blood"):
		var loot_thralls: int = int(round(LOOT_THRALLS_RATE * power_score()))
		if loot_thralls > 0:
			ArmyManager.grant_unit("thrall", loot_thralls)
			loot_thralls_total = loot_thralls
			parts.append("%d %s" % [loot_thralls, Loc.t("Thralls")])
	last_loot_text = ", ".join(parts)
	last_loot = {"resources": loot_data, "thralls": loot_thralls_total}
	changed.emit()
	combat_resolved.emit()
	queue_redraw()


func _resolve_defeat() -> void:
	last_outcome = "defeat"
	# Défaite totale : chaque unité de la troupe est déjà morte une par une
	# pendant le combat (son bloc de vie individuel vidé, voir
	# _apply_damage_to_troop/_lose_unit et remove_deployed_unit_permanently)
	# au moment où la barre globale atteint 0 — il ne reste donc plus
	# personne à ramener. Pas de trajet retour (contrairement à une victoire
	# ou un rappel manuel) : retour direct à IDLE, sans passer par
	# TRAVELING_BACK/on_arrived_home.
	# Depuis le mini-jeu de commandement (voir resolve_battle), une défaite ne
	# tue plus forcément TOUTE la troupe : les survivantes éventuelles battent
	# en retraite (trajet retour, sans butin ni cooldown pour le campement) ;
	# s'il n'en reste aucune, comportement d'origine.
	if _alive_count() > 0:
		_rebuild_assigned_units_from_survivors()
		state = State.TRAVELING_BACK
	else:
		roster.clear()
		assigned_units.clear()
		troop_hp = 0.0
		troop_max_hp = 0.0
		state = State.IDLE
	if _hp_bars != null:
		_hp_bars.visible = false
	last_loot_text = ""
	last_loot = {}
	changed.emit()
	combat_resolved.emit()
	queue_redraw()


## Montant octroyé pour CHAQUE ressource de loot_resources — voir
## LOOT_POWER_RATE : son propre plafond de base (ResourceManager.BASE_CAPS)
## fois ce taux fois power_score() de CE campement. Un seul calcul pour le
## Sang, la Poussière d'Ossements, un sang spécial ou un matériau brut : plus
## de montant "de base" distinct par catégorie de ressource comme avant ce
## correctif — c'est déjà LE PLAFOND de chacune qui les différencie.
static func loot_amount_for(p_race: String, p_level: int, resource_id: String) -> int:
	var cap: float = float(ResourceManager.BASE_CAPS.get(resource_id, 0))
	var resource_mult: float = float(LOOT_RESOURCE_MULT.get(resource_id, 1.0))
	return roundi(cap * LOOT_POWER_RATE * power_for(p_race, p_level) * resource_mult)


func _loot_amounts() -> Dictionary:
	var result: Dictionary = {}
	for resource_id in loot_resources:
		var id: String = String(resource_id)
		result[id] = loot_amount_for(race, level, id)
	return result


## Rend les unités à ArmyManager (stock disponible) et remet le village à
## l'état IDLE, prêt pour un nouvel assaut.
func on_arrived_home() -> void:
	# Seules les entrées du roster encore en vie rentrent réellement — une
	# unité déjà perdue en cours de combat (voir _lose_unit) est retirée de
	# deployed_army pour de bon dès l'instant de sa mort, il n'y a donc rien
	# à restituer pour elle ici.
	for entry: Dictionary in roster:
		if float(entry["hp"]) > 0.0:
			ArmyManager.return_deployed_unit(String(entry["unit_id"]), 1)
	roster.clear()
	assigned_units.clear()
	state = State.IDLE
	hp = 0.0
	troop_hp = 0.0
	changed.emit()
	queue_redraw()


## Restaure l'état depuis une sauvegarde (voir world_map_controller._restore_map).
func load_combat_state(p_state: int, units: Dictionary, p_hp: float, p_max_hp: float, p_troop_hp: float, p_troop_max_hp: float, p_outcome: String, p_cooldown_end_unix: float = 0.0, p_scouted: bool = false, p_roster: Array = []) -> void:
	state = p_state
	assigned_units = units.duplicate()
	hp = p_hp
	max_hp = p_max_hp
	troop_hp = p_troop_hp
	troop_max_hp = p_troop_max_hp
	last_outcome = p_outcome
	cooldown_end_unix = p_cooldown_end_unix
	scouted = p_scouted
	# Sauvegardé explicitement (voir world_map_controller._save_world_map) :
	# sans ça, un combat repris après rechargement re-régénérerait un roster
	# tout neuf à pleins PV pour chaque unité, effaçant les dégâts déjà subis
	# individuellement par chacune.
	roster.clear()
	for raw_entry in p_roster:
		var entry: Dictionary = raw_entry
		roster.append({"unit_id": String(entry.get("unit_id", "")), "hp": float(entry.get("hp", 0.0)), "max_hp": float(entry.get("max_hp", 0.0))})
	_sync_cooldown_visuals()
	_refresh_scout_visibility()
	if _hp_bars != null:
		_hp_bars.visible = false
		if max_hp > 0.0:
			_village_hp_bar.value = (hp / max_hp) * 100.0
		_rebuild_troop_hp_block_bars()
	queue_redraw()


func center() -> Vector2:
	var c: Dictionary = _corners
	return global_position + (Vector2(c["top"]) + c["right"] + c["bottom"] + c["left"]) / 4.0
