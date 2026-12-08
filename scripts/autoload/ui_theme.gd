extends Node

## Autoload "UiTheme". Palette et thème visuel partagés par tout le jeu,
## inspirés de la direction artistique fournie (gothique vampirique : noir
## profond, cramoisi, ivoire/os, accents or). Un seul Theme Godot construit
## ici est appliqué à la racine de la fenêtre, donc TOUS les Controls du
## jeu (menus, HUD, panneaux) en héritent automatiquement sans avoir besoin
## de le régler nœud par nœud. Quand de vrais sprites/textures arriveront,
## seules les StyleBox ci-dessous auront besoin d'être mises à jour.

## Palette recalée sur l'illustration de référence (masque ivoire, cape
## bordeaux profond, gemmes rubis, chaîne et boucle dorées) : les panneaux
## sont un bordeaux quasi noir plutôt qu'un gris neutre, les liserés par
## défaut sont dorés (la "touche d'or" du personnage) et le rouge rubis vif
## est réservé aux accents/survols plutôt qu'étalé partout.
const COL_BG := Color(0.035, 0.02, 0.024, 1.0)
const COL_PANEL := Color(0.095, 0.036, 0.046, 0.97)
const COL_PANEL_LIGHT := Color(0.145, 0.052, 0.064, 0.97)
const COL_BORDER := Color(0.56, 0.44, 0.24, 1.0)
const COL_GOLD := Color(0.8, 0.66, 0.36, 1.0)
const COL_ACCENT := Color(0.56, 0.07, 0.12, 1.0)
const COL_ACCENT_HOVER := Color(0.78, 0.13, 0.18, 1.0)
const COL_ACCENT_PRESSED := Color(0.4, 0.05, 0.09, 1.0)
const COL_DISABLED := Color(0.18, 0.13, 0.13, 0.9)
const COL_TEXT := Color(0.94, 0.9, 0.85, 1.0)
const COL_TEXT_DIM := Color(0.7, 0.6, 0.58, 1.0)
const COL_TEXT_GOLD := Color(0.87, 0.73, 0.42, 1.0)
const COL_TEXT_DISABLED := Color(0.5, 0.44, 0.44, 1.0)

## Icônes de la barre de ressources (Empire et Carte du monde — voir
## Hud.make_resource_row/world_map_controller._build_ui) : un fichier par
## id de ressource sous res://assets/images/resources/. Un id absent de
## cette table (ou dont le fichier manquerait) reste sans icône plutôt que
## de planter — voir Hud.make_resource_icon.
const RESOURCE_ICONS := {
	"blood": "res://assets/images/resources/blood.png",
	# "Poussière" renommé "Os" à l'affichage : même resource_id "bone_dust"
	# en interne (tout le coût des bâtiments/unités le référence déjà), mais
	# icône + nom repris de la ressource "Os" — voir Hud.RESOURCE_DISPLAY_NAMES.
	"bone_dust": "res://assets/images/resources/bone.png",
	"wood": "res://assets/images/resources/wood.png",
	"plank": "res://assets/images/resources/plank.png",
	"stone": "res://assets/images/resources/stone.png",
	"brick": "res://assets/images/resources/brick.png",
	"iron": "res://assets/images/resources/iron.png",
	"steel": "res://assets/images/resources/steel.png",
	"coal": "res://assets/images/resources/coal.png",
	"blood_orc": "res://assets/images/resources/blood_orc.png",
	"blood_elf": "res://assets/images/resources/blood_elf.png",
	"blood_werewolf": "res://assets/images/resources/blood_werewolf.png",
	"blood_witch": "res://assets/images/resources/blood_witch.png",
	"blood_demon": "res://assets/images/resources/blood_demon.png",
	"copper_ore": "res://assets/images/resources/copper_ore.png",
	"silver_ore": "res://assets/images/resources/silver_ore.png",
	"gold_ore": "res://assets/images/resources/gold_ore.png",
	"mithril": "res://assets/images/resources/mithril.png",
	"obsidian": "res://assets/images/resources/obsidian.png",
	"adamantine": "res://assets/images/resources/adamantine.png",
	"stone_block": "res://assets/images/resources/stone_block.png",
	"reinforced_wood": "res://assets/images/resources/reinforced_wood.png",
	"copper_ingot": "res://assets/images/resources/copper_ingot.png",
	"refined_steel": "res://assets/images/resources/refined_steel.png",
	"gold_ingot": "res://assets/images/resources/gold_ingot.png",
	"population": "res://assets/images/resources/population.png",
	"tech_point": "res://assets/images/resources/tech_point.png",
}

## Liseré affiché autour d'un bâtiment/gisement/village survolé à la souris
## (Building, ResourceNode, VillageMarker) — plus vif que COL_GOLD pour bien
## ressortir sur n'importe quel fond de la carte.
const COL_HOVER_OUTLINE := Color(0.92, 0.78, 0.42, 0.95)

## Liserés permanents (pas seulement au survol) de la Carte du monde : vert
## sur un gisement déjà occupé par une troupe (repérable de loin), rouge
## sur un village ennemi pour le distinguer d'une zone de ressource.
const COL_OCCUPIED_OUTLINE := Color(0.35, 0.85, 0.4, 0.9)
const COL_ENEMY_OUTLINE := Color(0.88, 0.2, 0.22, 0.9)

var theme: Theme


func _ready() -> void:
	theme = _build_theme()
	get_tree().root.theme = theme
	_apply_custom_cursor()


## Curseur fourni (voir pour_claude/interface, "fleche1" — une flèche
## pointant vers la DROITE dans le fichier source) : tourné de 240° au
## préalable (270° puis 30° de plus dans le sens ANTI-horaire, demandes
## successives — voir assets/images/ui/cursor.png, déjà la version finale,
## pas de rotation à faire ici en code, Godot ne tourne pas un curseur
## personnalisé), pointe maintenant vers le HAUT-GAUCHE. Réglé une seule
## fois, ici, pour toute la fenêtre — pas besoin de le refaire scène par
## scène.
const CURSOR_PATH := "res://assets/images/ui/cursor.png"

func _apply_custom_cursor() -> void:
	var texture: Texture2D = load(CURSOR_PATH)
	Input.set_custom_mouse_cursor(texture, Input.CURSOR_ARROW, Vector2(4, 3))


func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16

	_style_button(t)
	_style_panels(t)
	_style_label(t)
	_style_progress_bar(t)
	_style_slider(t)
	_style_check_box(t)
	return t


func _flat_box(bg: Color, border: Color, border_w: int = 1, radius: int = 6, margin: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_border_width_all(border_w)
	sb.border_color = border
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	sb.shadow_size = 6
	sb.shadow_color = Color(0, 0, 0, 0.35)
	return sb


func _style_button(t: Theme) -> void:
	var normal := _flat_box(COL_PANEL_LIGHT, COL_BORDER, 2, 5, 12)
	var hover := _flat_box(COL_ACCENT, COL_GOLD, 2, 5, 12)
	var pressed := _flat_box(COL_ACCENT_PRESSED, COL_GOLD, 2, 5, 12)
	var disabled := _flat_box(COL_DISABLED, Color(0.3, 0.2, 0.2, 0.6), 1, 5, 12)
	disabled.shadow_size = 0

	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", normal)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_color("font_color", "Button", COL_TEXT)
	t.set_color("font_hover_color", "Button", COL_TEXT_GOLD)
	t.set_color("font_pressed_color", "Button", COL_TEXT_GOLD)
	t.set_color("font_disabled_color", "Button", COL_TEXT_DISABLED)
	t.set_font_size("font_size", "Button", 16)


func _style_panels(t: Theme) -> void:
	var panel := _flat_box(COL_PANEL, COL_BORDER, 1, 8, 4)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("panel", "Window", _flat_box(COL_PANEL, COL_BORDER, 1, 8, 16))


func _style_label(t: Theme) -> void:
	t.set_color("font_color", "Label", COL_TEXT)
	t.set_font_size("font_size", "Label", 16)


func _style_progress_bar(t: Theme) -> void:
	var bg := _flat_box(Color(0.08, 0.04, 0.05, 0.9), COL_BORDER, 1, 3, 0)
	var fill := _flat_box(COL_ACCENT_HOVER, COL_GOLD, 0, 3, 0)
	t.set_stylebox("background", "ProgressBar", bg)
	t.set_stylebox("fill", "ProgressBar", fill)


func _style_slider(t: Theme) -> void:
	# Fond nettement plus sombre que les panneaux environnants (sans quoi la
	# piste du curseur s'y fond visuellement et devient invisible), avec une
	# hauteur minimale propre pour qu'elle ne se réduise pas à un fil.
	var bg := _flat_box(Color(0.02, 0.012, 0.015, 1.0), COL_BORDER, 1, 4, 0)
	bg.content_margin_top = 7.0
	bg.content_margin_bottom = 7.0
	var fill := _flat_box(COL_ACCENT_HOVER, COL_GOLD, 0, 4, 0)
	t.set_stylebox("slider", "HSlider", bg)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)


func _style_check_box(t: Theme) -> void:
	t.set_color("font_color", "CheckBox", COL_TEXT)


## Bouton compact pour la barre de ressources du haut : le style de Button
## par défaut (12px de marge interne) le rend bien plus haut que les Labels
## de ressources voisins une fois leur police réduite (voir
## Hud.RESOURCE_LABEL_FONT_SIZE), au point de déborder de la barre — cette
## variante garde la même palette avec des marges minimales.
## Ligne fine dorée/bordure réutilisée pour séparer visuellement des
## sections dans un panneau (boîte de dialogue, panneau de bâtiment, panneau
## d'infos de la carte du monde...), plutôt que de ne compter que sur
## l'espacement des conteneurs.
const SEPARATOR_TEXTURE_PATH := "res://assets/images/ui/separator.png"

## Séparateur doré orné (illustration fournie, voir pour_claude/interface —
## "separe1", un filet avec un gros médaillon/gemme central et une pointe à
## chaque extrémité) remplaçant l'ancien ColorRect plat 1px. Bug corrigé :
## un NinePatchRect avec marges (l'approche naturelle pour étirer
## UNIQUEMENT le filet, de part et d'autre du médaillon central, et garder
## les zones ornées à taille fixe) répétait cette texture précise en boucle
## sur toute la largeur au lieu de l'étirer — cause non identifiée (repro en
## isolant juste ce NinePatchRect), abandonné pour une image à taille FIXE
## (n'occupe pas toute la largeur de la side bar, mais rendu fiable)
## centrée horizontalement.
func build_separator() -> CenterContainer:
	var wrap := CenterContainer.new()
	wrap.custom_minimum_size = Vector2(0, 16)
	var sep := TextureRect.new()
	sep.texture = load(SEPARATOR_TEXTURE_PATH)
	# Réduit (était 260x40, séparateur jugé trop épais) : l'aspect natif de
	# separator.png (203x32) reste préservé par STRETCH_KEEP_ASPECT_CENTERED
	# ci-dessous, donc réduire la hauteur réduit les deux dimensions à la
	# fois, sans déformation.
	sep.custom_minimum_size = Vector2(190, 20)
	sep.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sep.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sep.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	wrap.add_child(sep)
	return wrap


## Simple ligne dorée fine, PAS l'image ornementale ci-dessus — demandé pour
## séparer deux sections À L'INTÉRIEUR d'un cadre (encadré, voir
## compact_panel_stylebox) : l'image de build_separator convient entre les
## GRANDES sections du panneau, mais paraît trop chargée une fois réduite à
## l'intérieur d'une carte compacte.
func build_gold_line_separator() -> HSeparator:
	var sep := HSeparator.new()
	var sb := StyleBoxLine.new()
	sb.color = COL_GOLD
	sb.thickness = 1
	sep.add_theme_stylebox_override("separator", sb)
	return sep


## Même fond que style_compact_button, mais renvoyé en StyleBox nu plutôt
## qu'appliqué à un Button — pour un PanelContainer habillé à l'identique
## (voir Hud.make_multi_resource_button : un "gros bouton" composite
## contenant plusieurs paires icône+montant, où le clic est capté par un
## Button invisible superposé plutôt que le PanelContainer lui-même, qui ne
## gère pas nativement les clics).
func compact_panel_stylebox() -> StyleBoxFlat:
	return _flat_box(COL_PANEL_LIGHT, COL_BORDER, 1, 4, 4)


## Variante survolée de compact_panel_stylebox, même palette que le survol
## d'un Button normal (voir _style_button) — utilisée par
## Hud.make_multi_resource_button, dont le fond est un PanelContainer statique
## plutôt qu'un Button (dont le survol serait autrement géré tout seul par le
## thème) : bascule manuelle via mouse_entered/mouse_exited du Button
## invisible superposé.
func compact_panel_stylebox_hover() -> StyleBoxFlat:
	return _flat_box(COL_ACCENT, COL_GOLD, 1, 4, 4)


## Petit bouton carré "✕" en haut à droite d'une side bar (voir
## Hud.make_close_button) — à la manière d'un bouton de fermeture de
## fenêtre Windows, y compris le survol qui vire au rouge.
func style_close_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _flat_box(COL_PANEL_LIGHT, COL_BORDER, 1, 3, 0))
	btn.add_theme_stylebox_override("hover", _flat_box(Color(0.75, 0.15, 0.15, 1.0), Color(0.95, 0.35, 0.32, 1.0), 1, 3, 0))
	btn.add_theme_stylebox_override("pressed", _flat_box(Color(0.5, 0.08, 0.08, 1.0), Color(0.95, 0.35, 0.32, 1.0), 1, 3, 0))
	btn.add_theme_stylebox_override("focus", _flat_box(COL_PANEL_LIGHT, COL_BORDER, 1, 3, 0))
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	btn.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 1))


func style_compact_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _flat_box(COL_PANEL_LIGHT, COL_BORDER, 1, 4, 4))
	btn.add_theme_stylebox_override("hover", _flat_box(COL_ACCENT, COL_GOLD, 1, 4, 4))
	btn.add_theme_stylebox_override("pressed", _flat_box(COL_ACCENT_PRESSED, COL_GOLD, 1, 4, 4))
	btn.add_theme_stylebox_override("focus", _flat_box(COL_PANEL_LIGHT, COL_BORDER, 1, 4, 4))
	btn.add_theme_stylebox_override("disabled", _flat_box(COL_DISABLED, Color(0.3, 0.2, 0.2, 0.6), 1, 4, 4))


## Fonds d'écran illustrés fournis (voir pour_claude/fenetres,
## window_horizontal/window_vertical) remplaçant le fond plat + liserés
## dessinés de GothicPanel pour les fenêtres les plus "vitrine" (paramètres,
## graine de génération, menu pause — voir image_panel_stylebox ci-dessous).
## Un seul et même médaillon (deco_up_center) pour les deux désormais, là où
## chaque fond avait auparavant son propre petit fichier de médaillon dédié.
const PANEL_SETTINGS_TEXTURE_PATH := "res://assets/images/ui/window_horizontal.png"
const PANEL_TALL_TEXTURE_PATH := "res://assets/images/ui/window_vertical.png"
const PANEL_SETTINGS_GEM_PATH := "res://assets/images/ui/deco_up_center.png"
const PANEL_TALL_GEM_PATH := "res://assets/images/ui/deco_up_center.png"

## StyleBoxTexture en 9-slice pour habiller un PanelContainer avec une
## illustration de cadre ornée : les 4 coins/bords (texture_margin_*) restent
## à taille NATIVE (pas de déformation de l'ornementation dorée/du drapé),
## seule la zone plate centrale s'étire pour remplir la taille réelle du
## panneau — contrairement au NinePatchRect utilisé pour build_separator
## (qui, pour une raison non identifiée, répétait toute la texture au lieu
## de l'étirer), StyleBoxTexture s'est avéré fiable ici. content_margin_*
## (légèrement plus grand que texture_margin_*, +content_pad) définit la
## zone où vient se poser le contenu du PanelContainer, pour ne jamais
## chevaucher l'ornementation.
## content_margin_* est réglé INDÉPENDAMMENT de texture_margin_* (plutôt
## qu'un simple padding ajouté par-dessus, voir historique) : texture_margin_*
## protège l'ornementation des coins de toute déformation par l'étirement,
## alors que content_margin_* ne fait que garder le CONTENU (texte/boutons)
## à bonne distance de cette ornementation — deux préoccupations différentes,
## le premier étant souvent bien plus grand que ce dont le second a besoin
## (signalé : contenu inutilement loin du cadre sur les 3 côtés).
func image_panel_stylebox(texture_path: String, tex_margin_left: float, tex_margin_top: float, tex_margin_right: float, tex_margin_bottom: float, content_left: float, content_top: float, content_right: float, content_bottom: float) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load(texture_path)
	sb.texture_margin_left = tex_margin_left
	sb.texture_margin_top = tex_margin_top
	sb.texture_margin_right = tex_margin_right
	sb.texture_margin_bottom = tex_margin_bottom
	sb.content_margin_left = content_left
	sb.content_margin_top = content_top
	sb.content_margin_right = content_right
	sb.content_margin_bottom = content_bottom
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return sb


## Médaillon/garde central des cadres ci-dessus, découpé à part (voir
## panel_settings_gem.png/panel_tall_gem.png) — la texture de fond a été
## "vidée" (remplie de la couleur d'intérieur unie) à cet endroit précis
## (assets/images/ui/panel_settings.png et panel_tall.png), car cette pièce
## est un ornement UNIQUE au centre du bord haut, pas un motif répétable :
## étirée par le 9-slice ci-dessus comme le reste du bord, elle se
## déformait visiblement (signalé : gemme centrale élargie/floutée). Reposée
## ici en taille FIXE, non étirée, par-dessus le fond (une zone unie
## s'étire sans aucun artefact, contrairement à un motif détaillé).
## Ajoutée en SIBLING du PanelContainer (PAS en enfant : un PanelContainer
## force la mise en page de tous ses enfants directs — voir
## tech_tree_canvas.gd/GothicPanel, un second enfant y perdrait son ancrage
## manuel) — `root` doit donc être un Control neutre contenant à la fois le
## PanelContainer et cet overlay.
func add_top_gem_overlay(root: Control, gem_path: String, gem_size: Vector2, straddle_y: float) -> void:
	var gem := TextureRect.new()
	gem.texture = load(gem_path)
	gem.custom_minimum_size = gem_size
	gem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gem.anchor_left = 0.5
	gem.anchor_right = 0.5
	gem.offset_left = -gem_size.x / 2.0
	gem.offset_right = gem_size.x / 2.0
	gem.offset_top = -straddle_y
	gem.offset_bottom = gem_size.y - straddle_y
	root.add_child(gem)


## Cadre "premium" générique (bordure épaisse et colorée) pour toute
## vignette de portrait — unité du joueur (doré), campement (couleur propre
## à sa race, voir WorldMapController.VILLAGE_RACES), personnage de dialogue.
## border_width plus fin par défaut que portrait_frame_stylebox (2 plutôt que
## 3) : ce cadre générique est surtout utilisé en petit format (rangées de
## population, cases de la file d'entraînement), où une bordure aussi épaisse
## que celle du portrait de dialogue (bien plus grand) mangerait le visuel.
func framed_portrait_stylebox(border_color: Color, border_width: int = 2) -> StyleBoxFlat:
	return _flat_box(COL_PANEL, border_color, border_width, 4, 3)


## Cadre doré "premium" utilisé autour du portrait du personnage qui parle
## dans la boîte de dialogue (scripts/ui/hud.gd) — bordure large et dorée,
## nettement plus marquée que les liserés fins des GothicPanel classiques.
func portrait_frame_stylebox() -> StyleBoxFlat:
	return _flat_box(COL_PANEL, COL_GOLD, 3, 4, 6)


const SPEAKER_NAME_FONT_PATH := "res://assets/fonts/Vampetica-Bold.ttf"
var _speaker_name_font: Font

## Police gothique dédiée au NOM du personnage qui parle dans la boîte de
## dialogue (scripts/ui/hud.gd) — le reste du texte garde la police par
## défaut du Theme, cette fonte très stylisée resterait peu lisible sur un
## paragraphe entier. Chargée à la demande et mise en cache (pas de
## préchargement au démarrage : seul un dialogue l'utilise).
func speaker_name_font() -> Font:
	if _speaker_name_font == null:
		_speaker_name_font = load(SPEAKER_NAME_FONT_PATH) as Font
	return _speaker_name_font
