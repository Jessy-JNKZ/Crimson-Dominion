class_name WorldMapController
extends Node2D

## Racine de world_map.tscn : la Carte du monde, entre l'Empire et les
## assauts — génère procéduralement des gisements de ressources
## (bois/pierre/fer/charbon, postables en continu par des serviteurs) et des
## villages (cibles d'assaut). L'assaut se joue entièrement ici, sans
## changer de scène (voir VillageMarker) : composer sa troupe dans le
## panneau de gauche, l'envoyer comme un drapeau vers le village, combat en
## temps réel à l'arrivée, butin instantané puis retour de la troupe.

## Reprises directement de WorldMapGenerator (plutôt que dupliquées ici) :
## la génération et l'affichage doivent impérativement s'accorder sur la
## même taille de grille, sous peine de cellules hors limites / mal alignées.
const GRID_W := WorldMapGenerator.GRID_W
const GRID_H := WorldMapGenerator.GRID_H
const MAP_OFFSET := Vector2(40, 40)
const MUSIC_PATH := "res://audio/music/candlelit_crimson_map.ogg"
## Élargi de 10 à 22 : laisse la place au médaillon (deco_up_center) des
## side bars ornate, qui dépasse de 14px au-dessus de leur bord haut (voir
## GothicPanel.ORNATE_DECO_STRADDLE) sans jamais chevaucher la barre du haut.
const INFO_PANEL_TOP_GAP := 22.0
## Plus large que Hud.QUEST_PANEL_WIDTH (420, les autres side bar) — demandé,
## capture à l'appui : "les infos affichées sont légèrement coupées". Ses
## cartes de bataille (voir _build_battle_card) empilent portrait, titre,
## butin/pertes et une rangée de 3 statistiques côte à côte, nettement plus
## dense qu'une simple liste — la même largeur que les autres panneaux les
## serrait trop, même une fois le texte capable de revenir à la ligne (voir
## _small_label).
const LOG_PANEL_WIDTH := 480.0
const THRONE_REVEAL_RADIUS := 14
const TROOP_REVEAL_RADIUS := 7
## Voir _corrupt_area/_place_player_empire : sol "vampiric" (voir
## BIOME_TEXTURE_PATHS) débordant de quelques cellules autour du Trône du
## joueur, au même titre que DEMON_KING_CORRUPTION_MARGIN pour son
## équivalent ennemi.
const PLAYER_EMPIRE_CORRUPTION_MARGIN := 4
## Second brouillard, jamais dessiné (voir _asset_fog plus bas) : une case
## qu'il dévoile n'est PAS forcément visible pour le joueur, mais autorise
## l'instanciation des entités qui s'y trouvent. Toujours strictement plus
## large que le brouillard visuel correspondant, pour qu'un gisement/village
## sur le point de devenir visible ait déjà son Node prêt (pas de pop-in
## brutal juste sous les yeux du joueur) sans pour autant instancier toute
## la carte d'un coup (voir _instantiate_pending_in_range).
const ASSET_LOAD_RADIUS := 30
const ASSET_TROOP_RADIUS := 18
const STATE_NAMES := ["idle", "staged", "traveling_out", "present", "traveling_back"]
const MAX_LOG_ENTRIES := 40

## Empire du Roi Démon (voir DemonKingMarker) : apparaît dès que TechManager
## atteint l'Âge de l'Argent et de l'Or (voir _maybe_spawn_demon_king), à un
## emplacement fixe réservé dès la génération de la carte (voir
## WorldMapGenerator.DEMON_KING_CELL/_SIZE) — toujours en haut de la carte,
## comme demandé.
const DEMON_KING_CELL := WorldMapGenerator.DEMON_KING_CELL
const DEMON_KING_SIZE := WorldMapGenerator.DEMON_KING_SIZE
## Brouillard retiré automatiquement autour de lui dès son apparition (voir
## THRONE_REVEAL_RADIUS ci-dessus pour l'équivalent côté Trône du joueur) —
## plus large : un empire ennemi de cette importance ne reste pas caché.
const DEMON_KING_FOG_RADIUS := 20
## Intervalle (secondes) entre deux patrouilles cosmétiques envoyées vers un
## campement au hasard (voir _send_demon_king_patrol) — purement décoratif,
## aucune incidence sur le jeu, juste un signe que l'ennemi s'active.
const DEMON_KING_PATROL_INTERVAL := Vector2(45.0, 90.0)
## Voir WorldTroop.DEFAULT_FLAG_TEXTURE/set_banner_texture : bannière dédiée
## (fournie, pour_claude/zones "drapeaux_roi_demon") plutôt que la bannière du
## joueur, pour que ses patrouilles ne soient jamais confondues avec les
## troupes envoyées par le joueur lui-même.
const DEMON_KING_BANNER := preload("res://assets/images/ui/troop_banner_demon_king.png")
## Le sol "demonic" (voir BIOME_TEXTURE_PATHS/_corrupt_area) déborde de
## quelques cellules au-delà de l'emprise réservée elle-même (DEMON_KING_SIZE)
## — demandé : "le sol qui apparaîtra AUTOUR de l'empire", pas seulement sous
## ses propres fondations.
const DEMON_KING_CORRUPTION_MARGIN := 4
## Emprise au sol d'un village, toujours la même quelle que soit sa race/son
## niveau (voir _create_village) — reprise ici pour la réconciliation du
## brouillard (voir _instantiate_pending_in_range/FogOfWar.
## reveal_footprint_if_any_revealed), sans dupliquer le Vector2i(2, 2) en dur.
const VILLAGE_SIZE := Vector2i(2, 2)
## Même intervalle que WORLD_MAP_TICK_INTERVAL dans empire_view.gd (voir
## _ready ci-dessous) : les deux minuteurs sont le pendant symétrique l'un de
## l'autre, aucune raison qu'ils diffèrent.
const EMPIRE_TICK_INTERVAL := 2.0

## Raids ennemis (demandé) : toutes les RAID_CHECK_INTERVAL (15 minutes
## fixes, quel que soit le niveau du Trône — seule la CHANCE en dépend, voir
## _on_raid_check_timeout), un campement actuellement visible (hors
## brouillard de guerre) peut envoyer une troupe vers l'Empire. Comme les
## patrouilles du Roi Démon (_start_demon_king_patrols) : jamais sauvegardé,
## jamais rattrapé après une absence, remis à zéro à chaque ouverture de
## cette scène — "le compteur ne sera pas visible", demandé.
const RAID_CHECK_INTERVAL := 900.0
## Chance qu'un raid se déclenche à l'expiration du minuteur : niveau du
## Trône (1 à 4) / ce diviseur — un sixième à un rang 1, les deux tiers à un
## rang 4, demandé tel quel.
const RAID_CHANCE_DIVISOR := 6.0
## Part du stock ACTUEL de chaque ressource éligible perdue à la défaite
## (voir compute_raid_loss/_on_raid_troop_arrived) — rééquilibré (demandé,
## suite à l'audit) : une perte FIXE (40 Sang, quel que soit le stock)
## n'avait aucun rapport avec l'ampleur réelle de la partie ni avec le coût
## des bâtiments défensifs censés en protéger (un Bastion de Fer, 900+ Sang,
## ne pouvait jamais "rentabiliser" une perte évitée aussi faible). Un
## pourcentage du stock actuel reste douloureux à tout stade de la partie,
## quelle que soit l'échelle atteinte.
const RAID_LOSS_STOCK_PERCENT := 0.20
## Sévérité d'un raid subi SELON LE NIVEAU du village qui l'envoie (voir
## compute_raid_loss ci-dessous) — reprise telle quelle de l'ancienne
## VillageMarker.LOOT_LEVEL_MULT (retirée, le rééquilibrage du butin des
## campements ne concerne QUE ce que le joueur rapporte lui-même d'un assaut,
## jamais ce qu'un raid subi lui prend) : un raid de niveau 3 reste presque
## trois fois plus douloureux qu'un niveau 1, comme avant ce correctif.
const RAID_LEVEL_MULT := {1: 0.6, 2: 1.0, 3: 1.6}
## Bannière fournie mais encore inutilisée nulle part dans le code (voir
## DEMON_KING_BANNER ci-dessus pour le même principe) : distingue une
## troupe de raid ennemie de celles du joueur (troop_banner_ashvael) et du
## Roi Démon (troop_banner_demon_king).
const RAID_BANNER := preload("res://assets/images/ui/troop_banner.png")
## Signal sonore joué au moment précis où un raid est annoncé (voir
## _launch_raid) — sur le bus "SFX" (voir SettingsManager.sfx_volume/
## audio/bus_layout.tres), pour que le joueur remarque l'alerte même s'il ne
## regarde pas activement ce coin de l'écran (demandé à l'audit : jusqu'ici
## purement visuel, un joueur concentré ailleurs pouvait manquer l'aller
## complet d'un raid).
const RAID_ALERT_SOUND := preload("res://audio/sfx/corne.ogg")


## La génération elle-même (placement des gisements/villages, niveaux,
## noms) vit désormais dans WorldMapGenerator — une classe de pures données,
## sans dépendance de scène, appelée UNE SEULE FOIS avant même que la partie
## ne commence (voir new_game_setup_controller.gd). Ce fichier n'a plus qu'à
## LIRE la carte déjà générée et en instancier les entités visuelles.

## Chaque race octroie une ou deux ressources au pillage (voir
## VillageMarker._loot_amounts/_resolve_victory) — les sangs spéciaux
## alimentent l'évolution de serviteurs (Building.evolve_servant) une fois
## rapportés à l'Empire ; les autres races donnent des matériaux bruts.
## "sprites" : illustrations remplaçant le bloc procédural (voir
## VillageMarker._build_sprite_visual) — plusieurs variantes par race pour
## varier l'aspect des nombreux campements sur une grande carte ; laquelle
## des deux (et si retournée en miroir) est tirée une fois pour toutes à la
## génération de la carte (voir WorldMapGenerator._roll_sprite_variant) et
## persistée, pas recalculée ici. Liste VIDE = pas encore d'illustration
## dédiée : repli sur le bloc coloré procédural, déjà le comportement par
## défaut de _build_sprite_visual (plus aucune race dans ce cas actuellement).
const VILLAGE_RACES := {
	"human": {
		"loot_resources": ["blood"], "icon": "V", "color": Color(0.55, 0.42, 0.28),
		"sprites": ["res://assets/images/world_map/village_human_1.png", "res://assets/images/world_map/village_human_2.png"],
	},
	"orc": {
		"loot_resources": ["blood_orc", "bone_dust"], "icon": "G", "color": Color(0.3, 0.42, 0.18),
		"sprites": ["res://assets/images/world_map/village_orc_1.png", "res://assets/images/world_map/village_orc_2.png"],
	},
	"elf": {
		"loot_resources": ["blood_elf", "wood"], "icon": "S", "color": Color(0.22, 0.42, 0.38),
		"sprites": ["res://assets/images/world_map/village_elf_1.png", "res://assets/images/world_map/village_elf_2.png"],
	},
	"saurien": {
		"loot_resources": ["wood", "stone"], "icon": "R", "color": Color(0.45, 0.32, 0.16),
		"sprites": ["res://assets/images/world_map/village_saurien_1.png", "res://assets/images/world_map/village_saurien_2.png"],
	},
	"mort_vivant": {
		"loot_resources": ["bone_dust"], "icon": "M", "color": Color(0.2, 0.28, 0.22),
		"sprites": ["res://assets/images/world_map/village_mort_vivant_1.png", "res://assets/images/world_map/village_mort_vivant_2.png"],
	},
	"nain": {
		"loot_resources": ["copper_ore", "iron"], "icon": "D", "color": Color(0.4, 0.4, 0.46),
		"sprites": ["res://assets/images/world_map/village_nain_1.png", "res://assets/images/world_map/village_nain_2.png"],
	},
	"loup_garou": {
		"loot_resources": ["blood_werewolf", "iron"], "icon": "L", "color": Color(0.32, 0.28, 0.24),
		"sprites": ["res://assets/images/world_map/village_loup_garou_1.png", "res://assets/images/world_map/village_loup_garou_2.png"],
	},
	"sorciere": {
		"loot_resources": ["blood_witch", "silver_ore"], "icon": "W", "color": Color(0.4, 0.24, 0.46),
		"sprites": ["res://assets/images/world_map/village_sorciere_1.png", "res://assets/images/world_map/village_sorciere_2.png"],
	},
	"demon": {
		"loot_resources": ["blood_demon", "obsidian"], "icon": "†", "color": Color(0.5, 0.08, 0.1),
		"sprites": ["res://assets/images/world_map/village_demon_1.png", "res://assets/images/world_map/village_demon_2.png"],
	},
	## Le Roi Démon lui-même (voir DemonKingMarker) — pas de butin (vaincu une
	## bonne fois pour toutes via la cinématique de fin, jamais via
	## VillageMarker._resolve_victory, voir _on_village_combat_resolved) ni de
	## variante de sprite (une image dédiée fixe, voir DemonKingMarker.
	## SPRITE_PATH) : entrée présente surtout pour que les lookups génériques
	## (voir compute_raid_loss/_instantiate_village_entry) ne retombent jamais
	## par erreur sur "human".
	"demon_king": {"loot_resources": [], "icon": "!", "color": Color(0.35, 0.05, 0.08), "sprites": []},
}

## Biomes du sol : une SEULE grande illustration par biome (voir
## pour_claude/bg), plaquée en continu sur toute la zone concernée plutôt
## qu'une petite texture répétée cellule par cellule (voir historique —
## l'ancien système à variantes 1/2, une image par cellule, créait un effet
## de grille très marqué ET chargeait 2x plus d'images). BuildGrid
## (BIOME_TEXTURE_COVERAGE_CELLS) échantillonne cette grande image par
## position ABSOLUE de cellule plutôt que de la répéter dès la 1ère cellule
## de chaque bande : le motif reste continu d'une bande/colonne à l'autre.
const BIOME_TEXTURE_PATHS := {
	"plains": "res://assets/images/world_map/ground_plains.png",
	"forest": "res://assets/images/world_map/ground_forest.png",
	"sand": "res://assets/images/world_map/ground_sand.png",
	"mountain": "res://assets/images/world_map/ground_mountain.png",
	"water": "res://assets/images/world_map/ground_water.png",
	## Ni "demonic" ni "vampiric" ne sont des biomes procéduraux comme les
	## autres (jamais renvoyés par WorldMapGenerator.biome_id_at) : appliqués
	## à la demande sur des cellules précises (voir _corrupted_cells/
	## _corrupt_cell), à titre PERMANENT (jamais réinitialisés, contrairement
	## au brouillard de guerre, propre à chaque carte régénérée) — "demonic"
	## sur le pourtour de l'Empire du Roi Démon et sous ses patrouilles
	## cosmétiques, "vampiric" sur le pourtour de l'Empire du joueur (son
	## ancre sur cette Carte, voir _place_player_empire) et sous les troupes
	## qu'IL envoie (voir _spawn_troop/_process).
	"demonic": "res://assets/images/world_map/ground_demonic.png",
	"vampiric": "res://assets/images/world_map/ground_vampiric.png",
}

## Rayon (en cellules) de la zone corrompue à chaque pas d'un drapeau (voir
## _process/_corrupt_area) — élargi au-delà de sa seule cellule (demandé) :
## 2 donne une bande de 5x5 à chaque pas, qui se chevauche largement d'un pas
## au suivant (un drapeau change de cellule bien plus souvent que ça), donc
## une trace continue plutôt qu'un chapelet de petits carrés espacés.
const TROOP_CORRUPTION_TRAIL_RADIUS := 2

var grid_node: BuildGrid
var entities: Node2D
var fog: FogOfWar
var camera: IsoCamera
var map_root: Node2D
var rng := RandomNumberGenerator.new()
var _biome_textures: Dictionary = {} # "plains", "forest", ... -> Texture2D, chargées une fois
var _biome_seed: int = 0

## Pathfinding des troupes (voir _setup_pathfinding/_compute_path) : une
## étendue d'eau (WorldMapGenerator.is_water) est infranchissable, donc plus
## une simple ligne droite entre le point de départ et la cible — construite
## une fois par chargement de carte (marquer chacune des 129 600 cellules en
## "solide" ou non est le seul passage de cette taille, tout le reste
## n'échantillonne le bruit qu'aux extrémités des trajets/bandes).
var _astar := AStarGrid2D.new()
var _empire_anchor: Vector2 = Vector2.ZERO

## Brouillard de chargement d'assets (voir ASSET_LOAD_RADIUS) : jamais
## ajouté à l'arbre de scène (donc jamais dessiné — pure comptabilité, voir
## FogOfWar.is_revealed/reveal_circle, indépendantes du rendu).
var _asset_fog: FogOfWar
## Entrées de la sauvegarde encore purement des Dictionary (aucun Node
## instancié) car hors de portée de _asset_fog ET jamais interagies (état
## "idle") — voir _restore_map_lazy/_instantiate_pending_in_range. Toute
## entrée avec un état actif (troupe en route, présente, combat...) est
## TOUJOURS instanciée immédiatement, quelle que soit sa position : elle a
## besoin d'un Node vivant pour continuer à progresser.
var _pending_nodes: Array = []
var _pending_villages: Array = []

## Troupes actuellement en déplacement (aller ou retour), et dernière
## cellule connue de chacune pour ne dissiper le brouillard qu'au
## changement de cellule plutôt qu'à chaque frame (voir _process()).
var _active_troops: Array[WorldTroop] = []
var _troop_last_cell: Dictionary = {}
var _node_troops: Dictionary = {} # ResourceNode -> WorldTroop en cours
var _village_troops: Dictionary = {} # VillageMarker -> WorldTroop en cours (aller ou retour, pas pendant le combat)

## Voir _maybe_spawn_demon_king/DemonKingMarker. _all_village_cells sert
## uniquement à tirer une cible au hasard pour les patrouilles cosmétiques
## (voir _send_demon_king_patrol) : une simple liste de cellules issue de la
## sauvegarde, indépendante des VillageMarker réellement instanciés (voir
## _pending_villages) — inutile d'attendre qu'un village soit "en portée"
## pour pouvoir lui envoyer une patrouille purement visuelle.
var _demon_king_marker: DemonKingMarker = null
var _demon_king_patrol_timer: Timer = null
var _all_village_cells: Array[Vector2i] = []

## Raid ennemi en cours (voir RAID_CHECK_INTERVAL) — _raid_troop/_raid_village
## restent null tant qu'aucun raid n'est en route ; _raid_timer, lui, tourne
## en continu dès _ready() (voir _start_raid_watch).
var _raid_timer: Timer = null
var _raid_troop: WorldTroop = null
var _raid_village: VillageMarker = null
## Vrai tant qu'un mini-jeu de combat commandé par le joueur est ouvert — un
## assaut (_begin_battle_command) OU un raid (_on_raid_troop_arrived) : un
## seul à la fois, jamais deux mini-jeux superposés (demandé : "le joueur ne
## pouvant pas prendre le commandement de 2 assauts en même temps" — étendu
## au raid par cohérence, même contrainte). Une arrivée pendant que ce drapeau
## est levé est résolue par le Commandant tout de suite, sans notification ni
## mini-jeu, exactement comme empire_view._commanding_battle le fait côté
## Empire.
var _commanding_battle: bool = false
## Vrai pendant _catch_up_elapsed : une troupe qui arrive alors (le joueur
## n'était pas là) laisse le Commandant mener la bataille, sans mini-jeu.
var _catching_up: bool = false
## Empile en haut à droite, de haut en bas : l'alerte de raid, le toast de
## résultat, la liste de barres de progression (voir _build_raid_alert_ui/
## _build_toast_ui/_build_assault_progress_ui) — un VBoxContainer plutôt que
## trois panneaux à décalage fixe indépendants (même correctif que Hud.
## _notif_stack, même raison) : la hauteur réelle de chacun pousse
## naturellement les suivants, jamais un chevauchement.
var _notif_stack: VBoxContainer
var _raid_alert_panel: GothicPanel
var _raid_alert_label: Label
var _raid_progress_bar: ProgressBar

## Voir _build_toast_ui/_show_toast — ajouté suite à l'audit UI.
var _toast_panel: GothicPanel
## Contenu du toast (voir _show_battle_toast) : un MarginContainer vide dans
## lequel chaque appel pose sa propre carte (Hud.build_battle_toast_card),
## reconstruite à chaque fois plutôt qu'un Label unique réutilisé — la carte
## diffère trop d'un appel à l'autre (portrait, couleur, butin ou pertes)
## pour se contenter de changer un texte en place.
var _toast_content: MarginContainer
var _toast_request_id: int = 0

## Barres de progression des troupes actuellement EN ROUTE vers un campement
## (voir _refresh_assault_progress ci-dessous, demandé : "suivre la
## progression de ces assauts", plusieurs en même temps) — sous le toast de
## résultat, jamais superposée. Même mécanique de rangées que Hud (voir
## Hud.sync_progress_rows), mais son propre panneau/sa propre liste : cet
## écran n'a pas d'instance de Hud à lui (voir _toast_panel ci-dessus, déjà
## construit indépendamment pour la même raison).
var _assault_progress_panel: GothicPanel
var _assault_progress_list: VBoxContainer
## VillageMarker -> {"row": Control, "bar": ProgressBar} (identité par objet, voir _refresh_assault_progress)
var _assault_progress_rows: Dictionary = {}
## Voir trigger_ending_cinematic ci-dessous — bloque les entrées normales
## (clic caméra, Échap) pendant que la cinématique de fin se joue.
var _cinematic_active: bool = false
var _ending_box: GothicPanel
var _ending_speaker_label: Label
var _ending_text_label: RichTextLabel
var _ending_index: int = 0
var _ending_credits_layer: CanvasLayer
## Rayon final (cases) de l'éclosion en disque autour de l'Empire — le coin
## le plus éloigné de la Carte (voir _ending_bloom_target_radius), calculé
## une fois au déclenchement, de sorte que le disque recouvre la Carte
## ENTIÈRE (demandé : "fait uniquement l'éclosion" — le couloir directionnel
## introduit pour limiter les saccades à grand rayon a été retiré, jugé peu
## convaincant visuellement ; voir _reveal_around_camera pour la façon dont
## le coût de chargement des VISUELS, distinct du sol, reste borné malgré ce
## grand rayon).
var _ending_bloom_max_radius: float = 0.0
## Direction (normalisée) de l'Empire vers le Roi Démon — voir
## trigger_ending_cinematic. Pendant le travelling, l'éclosion ne remplit en
## PRIORITÉ que le secteur angulaire autour de cette direction (voir
## _advance_ending_ground/_corrupt_ring) : c'est la SEULE portion du disque
## que la caméra peut voir tant qu'elle avance vers le Roi Démon, inutile de
## calculer/redessiner tout le reste (les autres directions, jamais visibles
## avant l'arrivée) au même rythme — signalé : "l'éclosion saccade encore".
## Le reste du disque est rempli d'un coup une fois la caméra arrivée (voir
## _finish_ending_ground_fill/_on_ending_camera_arrived).
var _ending_travel_dir: Vector2 = Vector2.UP
## Empêche _finish_ending_ground_fill de démarrer deux fois.
var _ending_ground_finish_started: bool = false
## Rayon (cases) couvrant la visibilité de la caméra à son zoom de
## cinématique (voir _ending_camera_view_radius_cells) — sert UNIQUEMENT à
## _reveal_around_camera pour ne dévoiler brouillard/instancier gisements et
## campements que dans la zone RÉELLEMENT visible à l'écran à chaque instant
## (demandé : "tu ne charges les visuels que si ils sont dans la caméra pour
## limiter les ressources"), jamais tout le trajet par avance.
var _ending_camera_view_radius: float = 0.0
## Dernière cellule autour de laquelle _reveal_around_camera a déjà dévoilé
## le brouillard/instancié les visuels — évite de refaire ce travail à
## chaque frame tant que la caméra n'a pas parcouru au moins
## ENDING_CAMERA_REVEAL_STEP cases depuis (voir cette fonction).
var _ending_last_reveal_cell: Vector2 = Vector2(-99999.0, -99999.0)
## Dernier rayon déjà traité par _advance_ending_ground — voir _corrupt_ring,
## qui n'a besoin que de CE rayon (pas de l'historique complet) pour ne
## retraiter que le nouvel anneau à chaque appel.
var _ending_ground_last_progress: float = -1.0
## Cellules dont le sol a définitivement basculé sur un biome "à la demande"
## (voir BIOME_TEXTURE_PATHS/_biome_texture_for_cell/_corrupt_cell) —
## persistées avec le reste de la Carte (voir _save_world_map), donc jamais
## réinitialisées tant que cette carte existe. Vector2i -> biome_id ("demonic"
## ou "vampiric") plutôt qu'un simple booléen : les deux empires laissent une
## marque différente, une cellule déjà marquée par l'un ne doit pas être
## écrasée silencieusement par l'autre (voir _corrupt_cell, idempotent une
## fois une valeur posée). _troop_corruption_biome (WorldTroop -> biome_id)
## associe à chaque drapeau la marque que son passage laisse au sol — posé
## une fois pour toutes à sa création (voir _spawn_troop/_send_demon_king_patrol).
var _corrupted_cells: Dictionary = {} # Vector2i -> String (biome_id)
var _troop_corruption_biome: Dictionary = {} # WorldTroop -> String (biome_id)
## Calque d'affichage de _corrupted_cells (voir GroundCorruptionLayer) —
## séparé de grid_node pour ne jamais avoir à redessiner toute la grille de
## biomes quand une cellule se corrompt.
var _corruption_layer: GroundCorruptionLayer

var _selected_node: ResourceNode = null
var _selected_village: VillageMarker = null
var _assault_selection: Dictionary = {} # unit_id -> nombre choisi, remis à zéro à chaque sélection/lancement

## Historique des derniers événements (récolte/rappel de troupe, issue d'un
## assaut...), le plus récent en tête — voir _log_event. Persisté avec le
## reste de la carte (_save_world_map) pour survivre à un aller-retour vers
## l'Empire. Remplace l'ancien bouton "Retour à l'Empire" de la barre du
## haut (le clic sur le Trône remplit déjà ce rôle — voir _place_player_empire).
var _event_log: Array = []

var _ui: CanvasLayer
var _blood_button: Button
## Voir Hud._blood_rate_label — même ajout, pour rester cohérent avec
## l'Empire (suite à l'audit UI).
var _blood_rate_label: Label
## resource_id -> Label, rempli par Hud.make_multi_resource_button pour le
## "gros bouton" des ressources primaires (voir _build_ui).
var _primary_labels: Dictionary = {}
## Population + Humeur (voir _refresh_top_bar) : mêmes indicateurs que dans
## l'Empire (Hud._build_top_bar), pour que le joueur n'ait pas besoin d'y
## retourner juste pour vérifier s'il est en surpopulation. Label, pas Button
## (voir Hud.make_icon_value_button) : l'icône Population et ce texte "X/Y"
## partagent le même fond intégré, un Button transparent séparé (À L'INTÉRIEUR
## de ce fond) captant le clic pour ouvrir le même panneau que dans l'Empire
## (voir _build_population_panel) — reste bien cliquable malgré le type Label.
var _population_button: Label
## Voir Hud._population_rendered_signature (même correctif, même
## raisonnement) : évite de détruire/reconstruire ce panneau à chaque
## resources_changed (~1x/s) quand la composition de l'armée n'a pas changé.
var _population_rendered_signature: String = ""
var _population_panel: GothicPanel
var _population_list: VBoxContainer
var _mood_smiley: Control
var _day_night_clock: Control
## Voir _refresh_exploration_label — ajouté suite à l'audit UI.
var _exploration_label: Label
var _night_tint: ColorRect
var _info_panel: GothicPanel
## Contenu défilant de _info_panel (voir _build_ui) — gardé pour appeler
## Hud.collapse_separators dessus après chaque rafraîchissement (voir
## _refresh_node_panel/_refresh_village_panel), comme pour le panneau
## bâtiment de l'Empire (Hud._building_content_box).
var _info_content_box: VBoxContainer
## Portrait du campement sélectionné (voir _refresh_camp_portrait) — cadre
## coloré selon la race (VILLAGE_RACES[race]["color"], voir portrait_frame_
## stylebox/UiTheme.framed_portrait_stylebox), masqué pour un gisement ou un
## campement pas encore reconnu (voir _refresh_node_panel/_refresh_village_
## panel) puisqu'il révélerait la race avant l'heure.
var _village_portrait_frame: PanelContainer
var _village_portrait: TextureRect
var _info_title: RichTextLabel
## Description/loot/statut du campement ou gisement sélectionné — plus de
## carte encadrée autour de ces 3 lignes (retiré, demandé), qui restent
## directement dans le flux du panneau.
var _info_desc: Label
var _info_resources: Label
var _info_status: Label
## Badge doré séparé (voir UiTheme.framed_portrait_stylebox) : la puissance
## d'un campement reconnu (voir
## VillageMarker.power_score/_village_power_text) est LE chiffre que le
## joueur compare à sa troupe avant d'attaquer — posé juste sous le titre,
## toujours visible sans avoir à faire défiler, avec un chiffre bien plus
## grand que le texte ambiant plutôt que noyé dans _info_status comme
## avant. Masqué pour un gisement ou un campement non reconnu.
var _village_power_badge: PanelContainer
var _village_power_label: Label
## Cadre encadrant les deux sections ci-dessous (voir Hud._servant_slots_frame,
## même stylebox — demandé : "encadré comme dans la seconde image") — avant,
## "Unités présentes"/"Unités à envoyer" flottaient directement dans le
## panneau, sans bordure ni fond propre pour les distinguer du reste.
var _node_info_card: PanelContainer
var _node_slots_label: Label
var _node_slots_row: HBoxContainer
## Panier/"Unités envoyées" (voir ResourceNode.pending_units) : rangée
## distincte de _node_slots_row ("Unités présentes"), pour que les deux
## catégories demandées restent visuellement séparées plutôt que mélangées
## dans la même liste.
var _node_pending_label: Label
var _node_pending_row: HBoxContainer
var _node_compose_label: Label
var _node_unit_rows: VBoxContainer
## Index (dans ResourceNode.assigned_units) sélectionnés pour un rappel
## partiel — voir _toggle_present_selection/_on_recall_pressed. Remise à
## vide à chaque changement de sélection de nœud (_select_node/_deselect)
## pour ne jamais rappeler par erreur une sélection d'un AUTRE gisement.
var _node_recall_selection: Dictionary = {} # index (int) -> true
## Bloc "action" encadré (composition de troupe + stats agrégées) — sépare
## visuellement "ce qu'est ce campement" de "ce que j'y engage" (signalé :
## tout s'enchaînait à plat, sans hiérarchie). Basculé visible/invisible EN
## MÊME TEMPS que
## _village_compose_label (voir _refresh_node_panel/_refresh_village_panel) :
## les gisements utilisent leur propre carte de composition (voir
## _node_info_card).
var _village_action_card: PanelContainer
var _village_compose_label: Label
var _village_unit_rows: VBoxContainer
## Remplace l'ancien Label "Attaque totale : X/s | PV totaux : Y" par une
## rangée d'icônes épée/bouclier/cœur (voir Hud.make_stat_pair), cohérente
## avec l'affichage par unité du panneau Population — voir
## _refresh_village_stats_row.
var _village_stats_row: HBoxContainer
var _village_combat_bars: Control
var _combat_village_hp_bar: ProgressBar
## La barre de vie de la troupe se scinde en un bloc de PV par unité envoyée
## (voir VillageMarker.troop_hp_blocks) plutôt qu'un unique ProgressBar
## agrégé : reconstruite par _rebuild_troop_hp_blocks à chaque changement
## d'effectif, valeurs rafraîchies par _update_combat_bars à chaque tick.
var _combat_troop_hp_blocks: HBoxContainer
var _troop_hp_block_bars: Array = []
var _send_btn: Button
var _recall_btn: Button
var _attack_btn: Button
var _actions_separator: Control
var _corner_nav_button: Button

var _log_panel: GothicPanel
var _log_list: VBoxContainer
## Panneaux du Sang et des "autres ressources" (voir _build_blood_panel/
## _build_primary_panel) : même emplacement à gauche que _info_panel — les
## trois se ferment mutuellement (voir _select_node/_select_village/
## _toggle_blood_panel/_toggle_primary_panel).
var _blood_panel: GothicPanel
var _blood_list: VBoxContainer
var _primary_panel: GothicPanel
var _primary_list: VBoxContainer

## Menu pause (☰) de la Carte — mêmes signaux/comportement que dans l'Empire
## (voir empire_view.gd) : reprendre, sauvegarder (la Carte + l'Empire, voir
## _save_world_map/SaveManager.sync_live_state), ou quitter vers le menu
## principal.
var pause_menu: PauseMenu

var _loading_screen: CanvasLayer


func _ready() -> void:
	MusicUtil.play_looping(self, MUSIC_PATH)
	rng.randomize()

	# La génération/reconstruction de la carte (biomes, gisements, villages —
	# voir plus bas) prend un instant sur une carte de cette taille : un
	# écran de chargement affiché AVANT de s'y lancer, avec deux frames pour
	# le laisser réellement s'afficher, évite que le jeu ait l'air figé
	# pendant ce temps plutôt que d'éliminer l'attente elle-même.
	_show_loading_screen()
	await get_tree().process_frame
	await get_tree().process_frame

	map_root = Node2D.new()
	map_root.position = MAP_OFFSET
	add_child(map_root)

	grid_node = BuildGrid.new()
	grid_node.resize(GRID_W, GRID_H)
	grid_node.draw_grid_lines = false # pas de quadrillage visible sur la Carte du monde
	map_root.add_child(grid_node)

	# Entre grid_node (sol procédural) et entities (bâtiments/troupes/villages) :
	# doit peindre PAR-DESSUS le sol, mais rester SOUS tout le reste. Voir
	# GroundCorruptionLayer — _biome_textures est rempli plus tard par
	# _setup_biomes, mais c'est le MÊME Dictionary passé par référence ici :
	# ses entrées "demonic"/"vampiric" seront visibles du calque dès qu'elles
	# y seront chargées, sans avoir à le repasser en paramètre après coup.
	_corruption_layer = GroundCorruptionLayer.new()
	_corruption_layer.setup(grid_node, _biome_textures)
	map_root.add_child(_corruption_layer)

	entities = Node2D.new()
	entities.y_sort_enabled = true
	map_root.add_child(entities)

	fog = FogOfWar.new()
	fog.setup(grid_node, true)
	map_root.add_child(fog)

	camera = IsoCamera.new()
	add_child(camera)
	camera.position = MAP_OFFSET + grid_node.cell_to_world(Vector2i(GRID_W / 2, GRID_H / 2))
	var b: Dictionary = grid_node.bounds_corners()
	camera.set_bounds(MAP_OFFSET + Vector2(b["left"].x, b["top"].y), MAP_OFFSET + Vector2(b["right"].x, b["bottom"].y))
	camera.min_zoom = 0.2

	_asset_fog = FogOfWar.new()
	_asset_fog.setup(grid_node)

	# La carte est désormais générée UNE SEULE FOIS, avant même que la
	# partie ne commence (voir new_game_setup_controller.gd) : par
	# construction, une carte du monde déjà sauvegardée existe donc
	# toujours ici, avec un brouillard encore entièrement vierge
	# ("fog_revealed": [], jamais exploré). Le seul cas où la carte
	# elle-même manquerait encore est une sauvegarde d'avant ce système (ou
	# un lancement direct de cette scène en test) — filet de sécurité : en
	# générer une à la volée plutôt que de planter.
	var saved_map: Dictionary = SaveManager.load_game().get("world_map", {})
	var freshly_generated := saved_map.is_empty()
	if freshly_generated:
		saved_map = WorldMapGenerator.generate(rng.randi())
	_reconcile_assigned_army_from_nodes(saved_map)

	_setup_biomes(int(saved_map.get("biome_seed", 0)))
	# Voir _corrupt_cell/_biome_texture_for_cell : indices encodés en (y *
	# GRID_W + x), même principe que fog.get/set_revealed_indices — mais
	# groupés PAR biome_id ({"demonic": [...], "vampiric": [...]}) puisque
	# _corrupted_cells retient désormais LEQUEL des deux s'applique à chaque
	# cellule, pas un simple booléen.
	var saved_corrupted: Dictionary = saved_map.get("corrupted_cells", {})
	for biome_id in saved_corrupted:
		for idx in saved_corrupted[biome_id]:
			var i: int = int(idx)
			_corrupted_cells[Vector2i(i % GRID_W, i / GRID_W)] = String(biome_id)
	_corruption_layer.load_cells(_corrupted_cells)
	_empire_anchor = grid_node.cell_to_world(Vector2i(GRID_W / 2, GRID_H / 2))
	_place_player_empire()
	# Restaurer les deux brouillards AVANT de rejouer les trajets et de
	# réinstancier les troupes. Sinon set_revealed_indices reconstruit le
	# masque visuel après leur passage et efface les découvertes du trajet.
	var saved_fog: Array = saved_map.get("fog_revealed", [])
	fog.set_revealed_indices(saved_fog)
	# Bug corrigé (signalé : "des zones de ressources/campements qui
	# apparaissent en dehors de la zone éclairée peuvent disparaître en
	# revenant sur la Carte") : _asset_fog (rayon TOUJOURS plus large que
	# `fog`, voir ASSET_LOAD_RADIUS/ASSET_TROOP_RADIUS — sert à instancier un
	# gisement/village AVANT que le brouillard visuel ne l'atteigne, pas de
	# pop-in) était jusqu'ici réinitialisé à partir du MÊME "fog_revealed"
	# que `fog`, qui ne connaît QUE le rayon visuel, plus étroit. Toute
	# cellule instanciée uniquement grâce à cette marge plus large (ex. le
	# passage d'une troupe, voir _reveal_troop_path_so_far/ASSET_TROOP_RADIUS)
	# retombait donc hors de portée d'_asset_fog au rechargement suivant —
	# _instantiate_pending_in_range() ne la réinstanciait plus, l'entité
	# semblait avoir disparu. Sauvegardé désormais séparément (voir
	# "asset_fog_revealed" plus bas) ; repli sur saved_fog pour une
	# sauvegarde d'avant ce correctif, qui n'a jamais connu cette clé.
	_asset_fog.set_revealed_indices(saved_map.get("asset_fog_revealed", saved_fog))
	# Un brouillard jamais exploré ("fog_revealed" vide) doit dévoiler un
	# cercle par défaut autour du Trône plutôt que recouvrir toute la
	# carte — que la carte vienne d'être générée à l'instant (filet de
	# sécurité ci-dessus) OU qu'elle ait déjà été pré-générée avant même
	# main.tscn (cas normal désormais) : dans les deux cas, c'est la
	# première fois que CE joueur regarde la carte, donc le même cercle de
	# bienvenue s'applique. Sans ce test sur saved_fog (et non sur
	# freshly_generated), la première ouverture de la Carte du monde
	# affichait un brouillard entièrement opaque, le Trône lui-même caché.
	if saved_fog.is_empty():
		fog.reveal_circle(Vector2i(GRID_W / 2, GRID_H / 2), THRONE_REVEAL_RADIUS)
	_asset_fog.reveal_circle(Vector2i(GRID_W / 2, GRID_H / 2), ASSET_LOAD_RADIUS)
	_apply_off_map_trails(saved_map)
	_restore_map_lazy(saved_map)

	_event_log.clear()
	for entry in saved_map.get("event_log", []):
		_event_log.append(entry)

	_all_village_cells.clear()
	for entry in saved_map.get("villages", []):
		_all_village_cells.append(Vector2i(int(entry.get("cell_x", 0)), int(entry.get("cell_y", 0))))
	_maybe_spawn_demon_king()

	_instantiate_pending_in_range()
	if freshly_generated:
		_save_world_map()

	# Filtre nocturne (voir night_tint.gd/TimeManager) : sa propre CanvasLayer
	# de calque 1, ajoutée AVANT celle du Hud (_build_ui, juste en dessous)
	# — le Hud reste toujours au-dessus, jamais teinté (voir le commentaire
	# d'en-tête de night_tint.gd pour le détail de cet ordre).
	var night_layer := CanvasLayer.new()
	night_layer.layer = 1
	add_child(night_layer)
	_night_tint = preload("res://scripts/ui/night_tint.gd").new()
	night_layer.add_child(_night_tint)
	TimeManager.is_night_changed.connect(func(is_night: bool) -> void: _night_tint.set_night(is_night))
	# Cendres et poussière portées par le vent au-dessus de la carte.
	Fx.ambient(night_layer, "ash", 0.5)
	Fx.ambient(night_layer, "dust", 0.7)

	# Météo (voir WeatherManager/world_weather_overlay.gd) : même calque que le
	# filtre nocturne juste au-dessus (ajoutée APRÈS lui pour se dessiner
	# par-dessus la teinte de nuit), toujours sous le Hud.
	night_layer.add_child(preload("res://scripts/ui/world_weather_overlay.gd").new())

	_build_ui()

	# Rattrape le temps passé loin de la Carte (dans l'Empire, ou dans un
	# Assaut classique) : sans ça, une troupe en trajet, un gisement en
	# cours de récolte ou un combat de village restaient figés exactement
	# là où le joueur les avait laissés jusqu'à ce qu'il revienne PUIS
	# attende de nouveau en temps réel — donnant l'impression que la Carte
	# se "met en pause" dès qu'on regarde ailleurs. Fait APRÈS _build_ui()
	# (et non juste après _restore_map_lazy) : une arrivée déclenchée ici
	# émet "changed", qui rafraîchit le panneau d'infos — inexistant tant
	# que _build_ui() n'a pas encore tourné.
	var now := Time.get_unix_time_from_system()
	var last_tick: float = float(saved_map.get("last_tick_unix", now))
	# Borné au temps RÉELLEMENT passé avec le jeu ouvert cette session (voir
	# TimeManager.clamp_elapsed_to_session/EmpireTicker.tick, même
	# raisonnement) — demandé : "je ne veux pas que le temps hors jeu soit
	# décompté". Sans ce plafond, un last_tick_unix datant d'avant la
	# fermeture de l'application aurait fait rattraper récolte/trajets/
	# combats sur TOUT ce temps hors jeu, pas seulement le temps passé dans
	# l'Empire pendant que l'application tournait déjà.
	var elapsed: float = TimeManager.clamp_elapsed_to_session(maxf(0.0, now - last_tick))
	if elapsed > 0.0:
		_catch_up_elapsed(elapsed)
	# Une bataille jamais résolue (sauvegarde ancienne ou quittée en plein
	# combat) : le Commandant la mène à terme, il n'y a plus de combat en
	# temps réel à reprendre.
	for n in entities.get_children():
		if n is VillageMarker and n.state == VillageMarker.State.IN_COMBAT:
			n.auto_resolve()
	_show_pending_reports()

	# APRÈS le rattrapage ci-dessus (et non avant, comme auparavant) : voir
	# _start_raid_watch, qui doit connaître `elapsed` pour rattraper la vigie
	# de raids exactement comme WorldMapTicker le fait pendant que l'Empire
	# est actif (bug corrigé, signalé à l'audit).
	_start_raid_watch(elapsed)

	# Sans ce minuteur, la production de l'Empire (ex. un Puits de Sang) ne se
	# répercutait dans ResourceManager qu'au prochain retour dans l'Empire
	# (voir EmpireTicker.tick(), jusqu'ici appelé UNE SEULE FOIS, à l'entrée
	# de l'Empire — voir empire_view._ready) : la barre de ressources du haut
	# restait figée pour le Sang/la Poussière d'Ossements pendant tout le
	# temps passé sur la Carte, alors même qu'elle doit rester identique dans
	# les deux scènes. Pendant symétrique de world_map_ticker dans
	# empire_view.gd, qui fait l'inverse (rattraper la Carte pendant que
	# l'Empire est actif) — bug corrigé, seule cette moitié manquait.
	var empire_ticker := Timer.new()
	empire_ticker.wait_time = EMPIRE_TICK_INTERVAL
	empire_ticker.autostart = true
	empire_ticker.timeout.connect(EmpireTicker.tick)
	add_child(empire_ticker)
	EmpireTicker.tick()

	ResourceManager.resources_changed.connect(_refresh_top_bar)
	ArmyManager.army_changed.connect(_refresh_info_panel)
	ArmyManager.army_changed.connect(_refresh_top_bar)
	TimeManager.is_night_changed.connect(func(_night: bool) -> void: _refresh_info_panel(); _refresh_top_bar())
	TimeManager.hour_changed.connect(func(_h: float) -> void: _refresh_top_bar())
	_refresh_top_bar()

	# Minuteur DÉDIÉ (pas raccroché à _refresh_top_bar, appelé bien plus
	# souvent — voir resources_changed ci-dessus, qui bat au rythme de la
	# production) : l'exploration n'avance que lentement (déplacement de
	# caméra/troupe), un intervalle large évite de scanner la grille de
	# révélation (voir FogOfWar.revealed_ratio) à chaque tick de ressources
	# pour rien.
	var exploration_timer := Timer.new()
	exploration_timer.wait_time = 5.0
	exploration_timer.autostart = true
	exploration_timer.timeout.connect(_refresh_exploration_label)
	add_child(exploration_timer)
	_refresh_exploration_label()

	_hide_loading_screen()
	# Bascule automatique depuis l'Empire (voir DevConsole._cmd_trigger_ending
	# et le drapeau statique ending_pending ci-dessous) : le joueur peut être
	# dans l'Empire au moment où le Roi Démon est déchu — cette scène
	# n'existant pas encore à cet instant, la cinématique ne peut démarrer
	# qu'une fois la Carte du monde chargée, d'où ce drapeau consommé ici.
	if WorldMapController.ending_pending:
		WorldMapController.ending_pending = false
		trigger_ending_cinematic()


## Simule instantanément `elapsed` secondes écoulées loin de cette scène
## (voir _ready). Traite d'abord les entités qui avaient une troupe en
## trajet (aller ou retour) au moment de la dernière sauvegarde — une
## troupe encore en chemin vers un gisement/village ne doit compter du
## temps de récolte/combat qu'à PARTIR de son arrivée, pas depuis le début
## de l'absence, sans quoi le temps de trajet lui-même serait aussi compté
## comme temps de récolte. Les entités déjà stationnées/en plein combat
## SANS troupe en trajet (le cas le plus courant : le joueur les avait
## laissées ainsi) rattrapent directement tout `elapsed`.
func _catch_up_elapsed(elapsed: float) -> void:
	_catching_up = true
	# Photographie AVANT tout traitement : une arrivée déclenchée plus bas
	# efface l'entrée correspondante de _node_troops/_village_troops, la
	# boucle générique qui suit ne doit donc pas s'y fier après coup sous
	# peine de rattraper deux fois la même entité (une fois via son trajet,
	# une fois via la boucle générique qui la croirait "sans troupe").
	var nodes_with_troop: Dictionary = {}
	for node in _node_troops.keys():
		nodes_with_troop[node] = true
	var villages_with_troop: Dictionary = {}
	for village in _village_troops.keys():
		villages_with_troop[village] = true

	for node in nodes_with_troop.keys():
		var troop: WorldTroop = _node_troops.get(node)
		if troop != null and is_instance_valid(troop) and is_instance_valid(node):
			_catch_up_node_troop(node, troop, elapsed)
	for village in villages_with_troop.keys():
		var troop: WorldTroop = _village_troops.get(village)
		if troop != null and is_instance_valid(troop) and is_instance_valid(village):
			_catch_up_village_troop(village, troop, elapsed)

	for n in entities.get_children():
		if n is ResourceNode and n.state == ResourceNode.State.PRESENT and not nodes_with_troop.has(n):
			n._process(elapsed)
		elif n is VillageMarker and n.state == VillageMarker.State.IN_COMBAT and not villages_with_troop.has(n):
			n.auto_resolve()
	_catching_up = false


## Les unités DÉJÀ présentes (assigned_units) produisent pour toute la
## durée de l'absence, qu'un renfort voyage encore (TRAVELING_OUT) ou qu'un
## rappel partiel emmène D'AUTRES unités (TRAVELING_BACK) — voir
## ResourceNode._process/_current_rate_per_min, qui ne dépendent que
## d'assigned_units, plus de `state` seul. Un trajet qui s'achève PENDANT
## `elapsed` fait donc produire l'ANCIENNE composition jusqu'à l'arrivée
## (avant que troop._process ne la fasse changer), PUIS la NOUVELLE pour le
## reste — pas un simple avant/après tout ou rien.
func _catch_up_node_troop(node: ResourceNode, troop: WorldTroop, elapsed: float) -> void:
	var total_dist: float = troop.total_distance
	var time_to_arrival: float = ((1.0 - troop.progress) * total_dist) / WorldTroop.SPEED if total_dist > 0.001 else 0.0
	var pre_arrival: float = minf(elapsed, time_to_arrival)
	if pre_arrival > 0.0:
		node._process(pre_arrival)
	_corrupt_troop_path_between(troop, troop.progress, minf(1.0, troop.progress + elapsed * WorldTroop.SPEED / maxf(total_dist, 0.001)))
	troop._process(elapsed) # avance/téléporte le drapeau ; émet "arrived" (donc _on_troop_arrived) s'il atteint sa cible
	var leftover: float = elapsed - time_to_arrival
	if leftover > 0.0 and is_instance_valid(node):
		node._process(leftover)


func _catch_up_village_troop(village: VillageMarker, troop: WorldTroop, elapsed: float) -> void:
	# Une arrivée pendant ce rattrapage déclenche _on_village_troop_arrived, qui
	# laisse alors le Commandant mener la bataille (voir _catching_up).
	_corrupt_troop_path_between(troop, troop.progress, minf(1.0, troop.progress + elapsed * WorldTroop.SPEED / maxf(troop.total_distance, 0.001)))
	troop._process(elapsed)


func _show_loading_screen() -> void:
	_loading_screen = CanvasLayer.new()
	_loading_screen.layer = 100 # au-dessus de tout, y compris l'UI construite ensuite par _build_ui()
	add_child(_loading_screen)
	var dim := ColorRect.new()
	dim.color = UiTheme.COL_BG
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading_screen.add_child(dim)
	var label := Label.new()
	label.text = Loc.t("Chargement de la Carte du monde...")
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	label.theme = UiTheme.theme
	_loading_screen.add_child(label)


func _hide_loading_screen() -> void:
	if _loading_screen != null:
		_loading_screen.queue_free()
		_loading_screen = null


## Une troupe restaurée depuis une sauvegarde peut être déjà bien avancée
## dans son trajet (voir WorldMapTicker, qui la fait progresser pendant que
## le joueur est resté dans l'Empire) — sans ce rattrapage, le brouillard le
## long du chemin déjà parcouru restait opaque tant qu'on ne repassait pas
## dessus EN DIRECT (bug signalé : after un assaut envoyé puis rattrapé
## pendant une absence, le trajet entier restait dans le brouillard alors
## que la troupe l'avait déjà traversé). Échantillonne le chemin de 0 à sa
## progression actuelle et révèle un cercle à chaque pas, comme le ferait
## _process ci-dessous frame par frame si la troupe avait voyagé en direct.
func _reveal_troop_path_so_far(troop: WorldTroop) -> void:
	if troop.progress <= 0.0 or troop.total_distance <= 0.001:
		return
	var step: float = (float(TROOP_REVEAL_RADIUS) * 0.5) / troop.total_distance
	step = maxf(step, 0.02)
	var p: float = 0.0
	while true:
		var cell: Vector2i = grid_node.world_to_cell(troop._position_at_progress(p))
		fog.reveal_circle(cell, TROOP_REVEAL_RADIUS)
		_asset_fog.reveal_circle(cell, ASSET_TROOP_RADIUS)
		_corrupt_troop_cell(cell, String(_troop_corruption_biome.get(troop, "vampiric")))
		if p >= troop.progress:
			break
		p = minf(p + step, troop.progress)
	_instantiate_pending_in_range()


## Rejoue les portions franchies pendant que l'Empire était affiché. Garder
## ces traces séparées des troupes encore actives couvre aussi un aller ou
## retour entièrement terminé avant la réouverture de la carte.
func _apply_off_map_trails(saved_map: Dictionary) -> void:
	var trails: Array = saved_map.get("pending_corruption_trails", []).duplicate(true)
	# Anciennes sauvegardes : un assaut achevé hors carte n'a encore aucune
	# trace différée. Un campement reconnu a forcément été atteint au moins
	# une fois ; restituer son aller comble aussi les coupures déjà présentes.
	if not bool(saved_map.get("corruption_trails_repaired", false)):
		for entry in saved_map.get("villages", []):
			if entry is Dictionary and bool(entry.get("scouted", false)):
				trails.append({"cell_x": entry.get("cell_x", -1), "cell_y": entry.get("cell_y", -1), "outbound": true, "progress": 1.0})
		for entry in saved_map.get("resource_nodes", []):
			if entry is Dictionary and not (entry.get("assigned_units", []) as Array).is_empty():
				trails.append({"cell_x": entry.get("cell_x", -1), "cell_y": entry.get("cell_y", -1), "outbound": true, "progress": 1.0})
		saved_map["corruption_trails_repaired"] = true
	for raw_trail in trails:
		if not raw_trail is Dictionary:
			continue
		var trail: Dictionary = raw_trail
		var target_cell := Vector2i(int(trail.get("cell_x", -1)), int(trail.get("cell_y", -1)))
		if target_cell.x < 0 or target_cell.y < 0 or target_cell.x >= GRID_W or target_cell.y >= GRID_H:
			continue
		var target: Vector2 = grid_node.cell_to_world(target_cell)
		var outbound: bool = bool(trail.get("outbound", true))
		var path: PackedVector2Array = _compute_path(_empire_anchor if outbound else target, target if outbound else _empire_anchor)
		var total: float = 0.0
		var last_reveal_cell := Vector2i(-99999, -99999)
		for i in range(path.size() - 1):
			total += path[i].distance_to(path[i + 1])
		var remaining: float = total * clampf(float(trail.get("progress", 0.0)), 0.0, 1.0)
		for i in range(path.size() - 1):
			var segment: float = path[i].distance_to(path[i + 1])
			var covered: float = minf(segment, remaining)
			if covered <= 0.0:
				break
			var steps: int = maxi(1, int(ceil(covered / 12.0)))
			for step in range(steps + 1):
				var pos: Vector2 = path[i].lerp(path[i + 1], (covered / segment) * float(step) / float(steps))
				var cell: Vector2i = grid_node.world_to_cell(pos)
				_corrupt_troop_cell(cell, "vampiric")
				# Les traces comprennent aussi les voyages terminés hors carte :
				# aucune WorldTroop active ne pourra les révéler au rechargement.
				if step == steps or Vector2(cell).distance_to(Vector2(last_reveal_cell)) >= float(TROOP_REVEAL_RADIUS) * 0.5:
					fog.reveal_circle(cell, TROOP_REVEAL_RADIUS)
					_asset_fog.reveal_circle(cell, ASSET_TROOP_RADIUS)
					last_reveal_cell = cell
			remaining -= covered
	saved_map.erase("pending_corruption_trails")


func _corrupt_troop_cell(cell: Vector2i, biome_id: String) -> void:
	if biome_id == "":
		return
	var radius := TROOP_CORRUPTION_TRAIL_RADIUS
	_corrupt_area(cell - Vector2i(radius, radius), Vector2i(1 + radius * 2, 1 + radius * 2), biome_id)


func _corrupt_troop_path_between(troop: WorldTroop, from_progress: float, to_progress: float) -> void:
	if troop.total_distance <= 0.001:
		return
	var biome_id: String = String(_troop_corruption_biome.get(troop, "vampiric"))
	if biome_id == "":
		return
	var steps: int = maxi(1, int(ceil((to_progress - from_progress) * troop.total_distance / 12.0)))
	for step in range(steps + 1):
		var progress: float = lerpf(from_progress, to_progress, float(step) / float(steps))
		_corrupt_troop_cell(grid_node.world_to_cell(troop._position_at_progress(progress)), biome_id)


## Fait office d'éclaireur pour chaque troupe en déplacement : dévoile le
## brouillard autour d'elle. Ne recalcule/ne redessine que lorsqu'une
## troupe a changé de cellule depuis la dernière frame (et reveal_circle
## lui-même ne redessine que si une cellule est réellement nouvelle), pour
## rester bon marché même avec plusieurs troupes en route. Tant que le
## panneau d'un village en plein combat est ouvert, ses barres de vie sont
## aussi rafraîchies ici (VillageMarker fait tourner le combat lui-même,
## voir son _process — pas besoin de reconstruire tout le panneau à chaque
## frame pour autant, juste les deux valeurs de barre).
func _process(_delta: float) -> void:
	for troop in _active_troops:
		if not is_instance_valid(troop):
			continue
		var cell: Vector2i = grid_node.world_to_cell(troop.position)
		if _troop_last_cell.get(troop) != cell:
			_troop_last_cell[troop] = cell
			fog.reveal_circle(cell, TROOP_REVEAL_RADIUS)
			_asset_fog.reveal_circle(cell, ASSET_TROOP_RADIUS)
			_instantiate_pending_in_range(cell, ASSET_TROOP_RADIUS)
			# Voir _corrupt_area/_troop_corruption_biome : le passage de
			# CHAQUE drapeau corrompt le sol autour de lui (pas seulement sa
			# propre cellule — élargi, demandé) de façon permanente
			# ("vampiric" pour une troupe du joueur, "demonic" pour une
			# patrouille du Roi Démon) — contrairement au brouillard révélé
			# ci-dessus, propre à chaque troupe et sans lien avec cette
			# corruption.
			# Chaîne vide (voir _launch_raid) = troupe de raid ennemie : ne
			# doit PAS laisser la corruption du joueur sur son passage.
			var biome_id: String = String(_troop_corruption_biome.get(troop, "vampiric"))
			if biome_id != "":
				var trail_margin := TROOP_CORRUPTION_TRAIL_RADIUS
				_corrupt_area(cell - Vector2i(trail_margin, trail_margin), Vector2i(1, 1) + Vector2i(trail_margin, trail_margin) * 2, biome_id)

	if _raid_troop != null and is_instance_valid(_raid_troop):
		_raid_progress_bar.value = _raid_troop.progress * 100.0

	_refresh_assault_progress()

	if _selected_village != null and is_instance_valid(_selected_village) and _selected_village.state == VillageMarker.State.IN_COMBAT:
		_update_combat_bars(_selected_village)
		if _selected_village.state != VillageMarker.State.IN_COMBAT:
			_refresh_info_panel() # combat vient de se conclure ce tick : reconstruit la vue "retour"
	elif _selected_village != null and is_instance_valid(_selected_village) and _selected_village.state == VillageMarker.State.IDLE and _selected_village.is_on_cooldown():
		# Fait vivre le compte à rebours affiché dans le panneau d'infos sans
		# reconstruire tout le panneau à chaque frame pour autant.
		_village_compose_label.text = Loc.t("Campement défait — se relève dans %s") % _format_cooldown(_selected_village)


## Seul point de création d'un WorldTroop (voir _troop_corruption_biome) :
## "vampiric" par défaut, écrasé en "demonic" juste après par
## _send_demon_king_patrol pour ses propres patrouilles.
func _spawn_troop(start: Vector2, target: Vector2, progress: float = 0.0) -> WorldTroop:
	var troop := WorldTroop.new()
	entities.add_child(troop)
	troop.setup(_compute_path(start, target), progress)
	_active_troops.append(troop)
	_troop_corruption_biome[troop] = "vampiric"
	return troop


func _cleanup_troop(troop: WorldTroop) -> void:
	_active_troops.erase(troop)
	_troop_last_cell.erase(troop)
	_troop_corruption_biome.erase(troop)
	if is_instance_valid(troop):
		troop.queue_free()


## Gestionnaire d'arrivée commun aux trajets aller et retour (envoi frais
## comme troupe reprise après rechargement d'une sauvegarde en cours de
## route) : bind(node, outbound) précise vers quel gisement et dans quel
## sens sur chaque appel.
func _on_troop_arrived(troop: WorldTroop, node: ResourceNode, outbound: bool) -> void:
	if outbound:
		Sfx.play("troop_arrive")
	if not is_instance_valid(node):
		_cleanup_troop(troop)
		return
	if outbound:
		node.on_arrived_outbound()
		_log_event(Loc.t("Acquisition : %s") % Loc.t(node.data.display_name), -1.0, "good", node.data.resource_id)
	else:
		node.on_arrived_home()
	_node_troops.erase(node)
	_cleanup_troop(troop)
	if _selected_node == node:
		_refresh_info_panel()


## Équivalent pour un village : à l'aller, engage le combat (VillageMarker
## se charge lui-même de le faire tourner en temps réel) ; au retour,
## restitue les unités à ArmyManager.
func _on_village_troop_arrived(troop: WorldTroop, village: VillageMarker, outbound: bool) -> void:
	if outbound and not _catching_up:
		Sfx.play("troop_arrive")
		Fx.dust(village, Vector2(0, -6), 12)
	if not is_instance_valid(village):
		_cleanup_troop(troop)
		return
	if outbound:
		village.on_arrived_outbound()
	else:
		village.on_arrived_home()
	_village_troops.erase(village)
	_cleanup_troop(troop)
	if outbound:
		if _catching_up or _commanding_battle:
			village.auto_resolve()
		else:
			_begin_battle_command(village)
	if _selected_village == village:
		_refresh_info_panel()


## Arrivée d'une troupe devant un campement (ou le Roi Démon) : le joueur
## choisit entre prendre le commandement (mini-jeu de manches, voir
## CombatMinigame) et laisser le Commandant gérer seul. Le mini-jeu met le jeu
## en pause ; l'état n'est modifié qu'à sa fin (VillageMarker.resolve_battle).
func _begin_battle_command(village: VillageMarker) -> void:
	# Le combat doit être durablement marqué engagé AVANT l'ouverture du
	# mini-jeu : après un arrêt du processus, aucun callback de fin ne court.
	# La reprise dans l'Empire pourra alors appliquer la résolution auto.
	if not _save_world_map() or not SaveManager.sync_live_state():
		village.auto_resolve()
		return
	_commanding_battle = true
	var mg: CombatMinigame = CombatMinigame.open(self, village.battle_context())
	mg.finished.connect(func(result: Dictionary) -> void:
		_commanding_battle = false
		if is_instance_valid(village):
			village.resolve_battle(result)
			if _selected_village == village:
				_refresh_info_panel()
	)


func _setup_biomes(seed_value: int = -1) -> void:
	_biome_seed = seed_value if seed_value >= 0 else rng.randi()
	if _biome_textures.is_empty():
		for biome_id: String in BIOME_TEXTURE_PATHS:
			_biome_textures[biome_id] = load(String(BIOME_TEXTURE_PATHS[biome_id]))
	grid_node.biome_texture_fn = _biome_texture_for_cell
	grid_node.queue_redraw()
	_setup_pathfinding()


## Purement procédural, plus aucune notion de corruption ici (voir
## GroundCorruptionLayer, un calque à part qui peint le sol "demonic"/
## "vampiric" PAR-DESSUS ce fond plutôt que de le remplacer dans le même
## passage) — sans quoi chaque nouvelle cellule corrompue forçait un
## redessin de la grille ENTIÈRE via ce callback (gels signalés en jeu).
func _biome_texture_for_cell(cell: Vector2i) -> Texture2D:
	if WorldMapGenerator.is_water(cell, _biome_seed):
		return _biome_textures.get("water")
	return _biome_textures.get(WorldMapGenerator.biome_id_at(cell, _biome_seed))


## Bascule DÉFINITIVEMENT une cellule sur le sol `biome_id` ("demonic" ou
## "vampiric", voir BIOME_TEXTURE_PATHS/_corrupted_cells) — utilisé pour le
## pourtour de chaque Empire (voir _maybe_spawn_demon_king/
## _place_player_empire) et pour chaque cellule foulée par un drapeau (voir
## _process/_troop_corruption_biome). Idempotent : une cellule déjà marquée
## (par ce biome ou par l'autre) ne change plus jamais — le premier empire à
## l'atteindre laisse sa marque, elle ne s'écrase pas ensuite. Peint par
## GroundCorruptionLayer (calque séparé, voir _corruption_layer) plutôt que
## de forcer un redessin de la grille de biomes elle-même — voir ce fichier
## pour le détail des gels que ça évite.
func _corrupt_cell(cell: Vector2i, biome_id: String) -> void:
	if _corrupted_cells.has(cell):
		return
	# L'eau ne change jamais d'aspect (demandé) : un drapeau qui longe une
	# étendue d'eau ne doit pas la faire passer au sol démonique/vampirique —
	# ni la marquer dans _corrupted_cells (sans quoi elle resterait "prise"
	# pour de bon dès qu'une seule troupe serait passée à côté une fois).
	if WorldMapGenerator.is_water(cell, _biome_seed):
		return
	_corrupted_cells[cell] = biome_id
	if _corruption_layer != null:
		_corruption_layer.set_cell(cell, biome_id)


func _corrupt_area(center_cell: Vector2i, size: Vector2i, biome_id: String) -> void:
	for x in range(center_cell.x, center_cell.x + size.x):
		for y in range(center_cell.y, center_cell.y + size.y):
			_corrupt_cell(Vector2i(x, y), biome_id)


## Version ronde de _corrupt_area (même principe que FogOfWar.reveal_circle) —
## utilisée pour le sol vampirique/démonique autour de l'Empire du joueur et
## du Roi Démon (demandé : "plus rond que carré", capture à l'appui montrant
## un carré très marqué autour des deux) ; _corrupt_area reste un simple
## rectangle pour la traînée d'une troupe en déplacement (_process), un cas
## bien plus discret où la forme importe peu. `center`/`radius_cells` en
## cases (fractionnaires acceptés, `center` tombe généralement au MILIEU
## d'une empreinte paire).
func _corrupt_circle(center: Vector2, radius_cells: float, biome_id: String) -> void:
	var r: int = int(ceil(radius_cells))
	var r2: float = radius_cells * radius_cells
	var cx: int = int(floor(center.x))
	var cy: int = int(floor(center.y))
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			var dx: float = float(x) + 0.5 - center.x
			var dy: float = float(y) + 0.5 - center.y
			if dx * dx + dy * dy <= r2:
				_corrupt_cell(Vector2i(x, y), biome_id)


## Construit (une fois par chargement de carte) la grille de pathfinding
## utilisée par _compute_path : chaque cellule d'eau (WorldMapGenerator.
## is_water, la MÊME fonction que _biome_texture_for_cell et le placement des
## gisements/villages à la génération — une seule source de vérité) devient
## infranchissable. DIAGONAL_MODE_ALWAYS : rien n'empêche une troupe de couper
## en diagonale sur cette carte (pas de notion de coin de mur à ne pas
## "couper" comme dans un jeu à salles).
func _setup_pathfinding() -> void:
	_astar.region = Rect2i(0, 0, GRID_W, GRID_H)
	_astar.cell_size = Vector2.ONE
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
	_astar.update()
	for x in range(GRID_W):
		for y in range(GRID_H):
			var cell := Vector2i(x, y)
			if WorldMapGenerator.is_water(cell, _biome_seed):
				_astar.set_point_solid(cell, true)


## Chemin (en coordonnées MONDE) évitant l'eau entre deux positions — utilisé
## par _spawn_troop pour que le drapeau d'une troupe suive un vrai trajet au
## sol plutôt qu'une ligne droite qui traverserait un lac. Si la cible est
## isolée par l'eau (aucun chemin possible), retombe sur la ligne droite
## d'origine plutôt que de laisser la troupe bloquée sans le moindre trajet.
func _compute_path(from_world: Vector2, to_world: Vector2) -> PackedVector2Array:
	var from_cell: Vector2i = grid_node.world_to_cell(from_world)
	var to_cell: Vector2i = grid_node.world_to_cell(to_world)
	from_cell = Vector2i(clampi(from_cell.x, 0, GRID_W - 1), clampi(from_cell.y, 0, GRID_H - 1))
	to_cell = Vector2i(clampi(to_cell.x, 0, GRID_W - 1), clampi(to_cell.y, 0, GRID_H - 1))
	var cell_path: PackedVector2Array = _astar.get_point_path(from_cell, to_cell)
	if cell_path.is_empty():
		return PackedVector2Array([from_world, to_world])
	var world_path := PackedVector2Array()
	for p in cell_path:
		world_path.append(grid_node.cell_to_world(Vector2i(int(round(p.x)), int(round(p.y)))))
	return world_path


## Place le Trône du joueur (même visuel/niveau que dans l'Empire, lu depuis
## la sauvegarde) au centre de la carte, là où la caméra démarre — ancre
## visuelle "c'est ici chez moi" sur la Carte du monde. Ses cellules sont
## réservées dès la génération de la carte (voir
## WorldMapGenerator.EMPIRE_KEEPOUT_SIZE), qu'un Trône existe déjà ou non à
## ce moment-là : un gisement/village ne peut donc plus jamais s'y
## superposer, même si le joueur visite la Carte avant d'avoir construit son
## Trône dans l'Empire (l'ancien bug : le Trône, placé après coup au même
## endroit qu'une entité déjà sauvegardée là, se retrouvait recouvert).
## Cliquer dessus ramène directement à l'Empire.
func _place_player_empire() -> void:
	var throne_data: BuildingData = GameData.get_building("throne")
	if throne_data == null:
		return
	var lvl: int = _saved_throne_level()
	if lvl <= 0:
		return # aucun Trône encore placé dans l'Empire : pas d'ancre à afficher
	var cell := Vector2i(GRID_W / 2 - throne_data.size.x / 2, GRID_H / 2 - throne_data.size.y / 2)
	var marker := Building.new()
	entities.add_child(marker)
	# Voir Building.use_world_map_z_index : cette ancre est seule sur la
	# Carte, elle doit suivre le y-sort normal de `entities` (comme les
	# autres marqueurs) plutôt que le calage sur la position Y absolue
	# utilisé dans l'Empire — sans quoi elle recouvrait en permanence les
	# drapeaux de troupe (WorldTroop) qui la traversent (signalé en jeu).
	marker.use_world_map_z_index()
	marker.setup(throne_data, lvl, cell, 0.0)
	marker.position = grid_node.cell_to_world(cell)
	grid_node.occupy(cell, throne_data.size, marker)
	marker.clicked.connect(func(_b: Building) -> void: _return_to_empire())
	var margin := PLAYER_EMPIRE_CORRUPTION_MARGIN
	var throne_center: Vector2 = Vector2(cell) + Vector2(throne_data.size) / 2.0
	var throne_radius: float = float(maxi(throne_data.size.x, throne_data.size.y)) / 2.0 + float(margin)
	_corrupt_circle(throne_center, throne_radius, "vampiric")


## Retourne -1 si aucun Trône n'a encore été placé dans l'Empire (nouvelle
## partie dont le joueur a ouvert la Carte avant de suivre le tutoriel).
func _saved_throne_level() -> int:
	if not SaveManager.has_save():
		return -1
	var save: Dictionary = SaveManager.load_game()
	for entry: Dictionary in save.get("buildings", []):
		var d: BuildingData = GameData.get_building(String(entry.get("id", "")))
		if d != null and d.is_town_hall:
			return int(entry.get("level", 1))
	return -1


## Plafond total d'unités envoyées dans UN SEUL assaut, selon le niveau du
## Trône (demandé : "cela évitera que le joueur clean le jeu en envoyant des
## centaines de thralls") — 10/15/20/25 aux niveaux 1 à 4. clampi borne aussi
## le cas -1 (aucun Trône encore placé, voir _saved_throne_level) au plafond
## le plus bas plutôt que de le traiter à part partout ailleurs.
func _max_assault_units() -> int:
	var lvl: int = clampi(_saved_throne_level(), 1, 4)
	return 5 + lvl * 5


## Fait apparaître l'Empire du Roi Démon (voir DemonKingMarker) dès que le
## joueur a atteint l'Âge de l'Argent et de l'Or (TechManager.
## current_age_index() >= 4 — voir TechManager.AGE_NAMES) : recalculé à
## chaque ouverture de la Carte plutôt que déclenché une fois pour toutes par
## TechManager.age_advanced, puisque ce signal ne se déclenche QUE pendant la
## progression réelle (voir TechManager.research) — il ne dirait rien à cette
## scène si l'ère avait déjà été atteinte pendant que le joueur était dans
## l'Empire (cas le plus courant, la recherche s'y faisant). La déclaration
## de guerre elle-même (dialogue) est déclenchée séparément, directement par
## ce signal, depuis empire_view.gd (voir _on_tech_age_advanced).
func _maybe_spawn_demon_king() -> void:
	# Vaincu pour de bon (voir _on_ending_continue_pressed) : ne réapparaît
	# plus jamais, quelle que soit l'ère atteinte — bug évité (signalé à
	# l'audit avant même que le combat n'existe) plutôt qu'un cooldown
	# temporaire comme un campement ordinaire.
	if QuestManager.has_flag("demon_king_defeated"):
		return
	if TechManager.current_age_index() < 4:
		return
	if _demon_king_marker == null:
		var marker := DemonKingMarker.new()
		entities.add_child(marker)
		marker.setup_as_demon_king(Vector2i(DEMON_KING_SIZE, DEMON_KING_SIZE))
		marker.position = grid_node.cell_to_world(DEMON_KING_CELL)
		# Même câblage que _create_village (voir aussi combat_resolved,
		# distingué de la résolution normale d'un campement dans
		# _on_village_combat_resolved) : jamais fait jusqu'ici, cette entité
		# étant purement décorative avant ce combat final.
		marker.clicked.connect(_select_village)
		marker.combat_resolved.connect(_on_village_combat_resolved.bind(marker))
		_demon_king_marker = marker
		var margin := DEMON_KING_CORRUPTION_MARGIN
		var demon_center: Vector2 = Vector2(DEMON_KING_CELL) + Vector2(DEMON_KING_SIZE, DEMON_KING_SIZE) / 2.0
		var demon_radius: float = float(DEMON_KING_SIZE) / 2.0 + float(margin)
		_corrupt_circle(demon_center, demon_radius, "demonic")
	var reveal_center: Vector2i = DEMON_KING_CELL + Vector2i(DEMON_KING_SIZE / 2, DEMON_KING_SIZE / 2)
	fog.reveal_circle(reveal_center, DEMON_KING_FOG_RADIUS)
	_asset_fog.reveal_circle(reveal_center, DEMON_KING_FOG_RADIUS + (ASSET_LOAD_RADIUS - THRONE_REVEAL_RADIUS))
	_start_demon_king_patrols()


## Patrouilles cosmétiques (voir DEMON_KING_PATROL_INTERVAL/DemonKingMarker) :
## un minuteur à délai aléatoire relancé indéfiniment tant que cette scène
## reste ouverte, purement décoratif — jamais sauvegardé, jamais rattrapé
## après une absence (contrairement aux troupes du joueur, voir
## _catch_up_elapsed) puisque sans la moindre incidence sur la partie.
func _start_demon_king_patrols() -> void:
	if _demon_king_patrol_timer != null:
		return
	_demon_king_patrol_timer = Timer.new()
	_demon_king_patrol_timer.one_shot = true
	add_child(_demon_king_patrol_timer)
	_demon_king_patrol_timer.timeout.connect(_on_demon_king_patrol_timeout)
	_schedule_next_demon_king_patrol()


func _schedule_next_demon_king_patrol() -> void:
	_demon_king_patrol_timer.start(rng.randf_range(DEMON_KING_PATROL_INTERVAL.x, DEMON_KING_PATROL_INTERVAL.y))


func _on_demon_king_patrol_timeout() -> void:
	_send_demon_king_patrol()
	_schedule_next_demon_king_patrol()


## Envoie un drapeau (WorldTroop réutilisé tel quel, seule sa bannière change
## — voir DEMON_KING_BANNER) du Royaume du Roi Démon vers un campement tiré
## au sort parmi TOUS ceux de la carte (voir _all_village_cells, indépendant
## des VillageMarker réellement instanciés) — puis le fait disparaître à
## l'arrivée sans déclencher le moindre combat ni octroyer/retirer quoi que
## ce soit : juste un signal visuel que l'ennemi s'active, comme demandé.
## Écrase _troop_corruption_biome (voir _process/_spawn_troop, "vampiric" par
## défaut) en "demonic" : le sol que CETTE troupe traverse bascule en
## permanence sur ce biome plutôt que celui du joueur.
func _send_demon_king_patrol() -> void:
	if _demon_king_marker == null or _all_village_cells.is_empty():
		return
	var target_cell: Vector2i = _all_village_cells[rng.randi_range(0, _all_village_cells.size() - 1)]
	var troop: WorldTroop = _spawn_troop(_demon_king_marker.center(), grid_node.cell_to_world(target_cell))
	troop.set_banner_texture(DEMON_KING_BANNER)
	_troop_corruption_biome[troop] = "demonic"
	troop.arrived.connect(_cleanup_troop) # voir _cleanup_troop : libère déjà le nœud lui-même


# --------------------------------------------------------------- raids --
## Lance le minuteur de fond (voir RAID_CHECK_INTERVAL).
##
## Bug corrigé (signalé à l'audit) : ce minuteur était auparavant remis à
## zéro à CHAQUE ouverture de cette scène, sans jamais rien persister — rien
## de tout ce système (minuteur, éventuel raid déjà en trajet) ne survivait à
## un passage par l'Empire, ce qui annulait entièrement le risque de raid dès
## que le joueur y restait : une stratégie strictement dominante et non
## voulue. `elapsed` (secondes RÉELLEMENT passées loin de cette scène, voir
## l'appelant) permet de rattraper ce qui se serait produit entre-temps —
## voir WorldMapTicker.catch_up_raid_watch, symétrique de WorldMapTicker.tick()
## qui fait le même travail en boucle tant que l'Empire reste actif.
func _start_raid_watch(elapsed: float = 0.0) -> void:
	var full_save: Dictionary = SaveManager.load_game()
	if elapsed > 0.0:
		WorldMapTicker.catch_up_raid_watch(full_save, elapsed)
	var raid_watch: Dictionary = full_save.get("world_map", {}).get("raid_watch", {})
	# catch_up_raid_watch garantit qu'un raid encore "traveling" à l'issue du
	# rattrapage est résolu tout de suite (voir son commentaire) : à ce stade,
	# `raid_watch` est donc toujours "idle" s'il n'est pas vide.
	var wait_time: float = RAID_CHECK_INTERVAL
	if not raid_watch.is_empty():
		wait_time = maxf(1.0, float(raid_watch.get("next_check_seconds", RAID_CHECK_INTERVAL)))
	_persist_raid_watch({"state": "idle", "next_check_seconds": wait_time})

	_raid_timer = Timer.new()
	_raid_timer.one_shot = true
	_raid_timer.wait_time = wait_time
	add_child(_raid_timer)
	_raid_timer.timeout.connect(_on_raid_check_timeout)
	_raid_timer.start()


## Persiste l'état de la vigie de raids (voir WorldMapTicker, qui lit/écrit
## le même champ "raid_watch" pendant que cette scène n'est PAS active) —
## appelée à chaque transition (lancement, résolution, contrôle sans suite).
## Bug corrigé (signalé à l'audit) : ce système n'écrivait jusqu'ici RIEN
## dans la sauvegarde, contrairement à tout le reste de la Carte. "last_tick_
## unix" avancé au passage : un futur rattrapage (WorldMapTicker.tick(),
## appelé pendant que l'Empire est actif) ne doit compter le temps qu'à
## PARTIR de cet instant précis, jamais deux fois la même fenêtre.
func _persist_raid_watch(raid_watch: Dictionary) -> void:
	var world_map: Dictionary = SaveManager.load_game().get("world_map", {})
	if world_map.is_empty():
		return
	world_map["raid_watch"] = raid_watch
	world_map["last_tick_unix"] = Time.get_unix_time_from_system()
	SaveManager.save_world_map(world_map)


## À l'expiration des 15 minutes : tire une chance de niveau du Trône / 6.
## En cas d'échec (ou aucun campement visible actuellement éligible), le
## minuteur repart aussitôt pour 15 minutes de plus. En cas de succès, RIEN
## ne relance le minuteur ici — voir _on_raid_troop_arrived, qui s'en charge
## une fois le raid entièrement résolu ("une fois que l'attaque est
## terminée, le timer est réinitialisé", demandé : jamais deux raids en
## parallèle).
func _on_raid_check_timeout() -> void:
	var throne_lvl: int = clampi(_saved_throne_level(), 1, 4)
	var chance: float = float(throne_lvl) / RAID_CHANCE_DIVISOR
	var candidates: Array[VillageMarker] = _visible_raid_candidates()
	if candidates.is_empty() or rng.randf() >= chance:
		_persist_raid_watch({"state": "idle", "next_check_seconds": RAID_CHECK_INTERVAL})
		_raid_timer.start(RAID_CHECK_INTERVAL)
		return
	_launch_raid(candidates[rng.randi_range(0, candidates.size() - 1)])


## Campements éligibles à l'envoi d'un raid : réellement instanciés (un
## campement encore "en attente", hors de _asset_fog, est nécessairement
## aussi hors du brouillard VISIBLE, plus étroit — jamais choisi de toute
## façon), révélés par le brouillard visible (fog, pas _asset_fog — "hors
## brouillard de guerre", demandé) et pas déjà en train de se relever d'une
## défaite récente face au joueur (is_on_cooldown).
func _visible_raid_candidates() -> Array[VillageMarker]:
	var result: Array[VillageMarker] = []
	for n in entities.get_children():
		if n is VillageMarker and not (n as VillageMarker).is_on_cooldown():
			if fog.is_revealed(grid_node.world_to_cell(n.position)):
				result.append(n)
	return result


## Ressources et montants qu'un raid réussi du village `race`/`level` prélève
## sur le joueur (voir _on_raid_troop_arrived pour la version en direct et
## WorldMapTicker._resolve_raid_arrival pour la résolution hors-ligne, TOUTES
## DEUX appellent cette même fonction) — demandé (suite à l'audit) : "les
## raids réussis... doivent récupérer du sang et d'autres ressources,
## aléatoirement". Le hasard porte sur QUEL village lance le raid (race,
## niveau), pas sur ce qu'il embarque une fois sur place : TOUTES les
## ressources que CE village laisserait en butin s'il était vaincu (voir
## VILLAGE_RACES[race]["loot_resources"] — un Humain n'a que le Sang, un
## Elfe Sang+Bois...) sont prélevées à chaque raid réussi, jamais une seule
## tirée au hasard parmi elles. Montant par ressource : RAID_LOSS_STOCK_PERCENT
## du stock ACTUEL du joueur pour cette ressource précise, multiplié par
## RAID_LEVEL_MULT au niveau du village.
static func compute_raid_loss(race: String, level: int) -> Dictionary:
	var race_info: Dictionary = VILLAGE_RACES.get(race, VILLAGE_RACES["human"])
	var mult: float = float(RAID_LEVEL_MULT.get(level, 1.0))
	var result: Dictionary = {}
	for raw_id in race_info.get("loot_resources", ["blood"]):
		var id: String = String(raw_id)
		var amount: int = int(round(ResourceManager.get_amount(id) * RAID_LOSS_STOCK_PERCENT * mult))
		if amount > 0:
			result[id] = amount
	return result


## Envoie une troupe (WorldTroop réutilisé, voir _spawn_troop) du campement
## choisi vers _empire_anchor, bannière dédiée (RAID_BANNER) pour ne jamais
## la confondre avec une troupe du joueur ou une patrouille du Roi Démon, et
## affiche l'avertissement demandé (message + barre de progression).
func _launch_raid(village: VillageMarker) -> void:
	_raid_village = village
	_raid_troop = _spawn_troop(village.position, _empire_anchor, 0.0)
	# Troupe ENNEMIE : ne doit pas laisser derrière elle la corruption
	# "vampiric" du joueur (_troop_corruption_biome vaut ce nom par défaut
	# pour toute troupe fraîchement créée, voir _spawn_troop) — chaîne vide
	# = aucune corruption pour ce trajet (voir le garde ajouté dans _process).
	_troop_corruption_biome[_raid_troop] = ""
	_raid_troop.set_banner_texture(RAID_BANNER)
	_raid_troop.arrived.connect(_on_raid_troop_arrived)
	# Persisté (voir _persist_raid_watch) : identifie le campement assaillant
	# par sa cellule (un village ne bouge jamais) plutôt que par référence
	# directe — WorldMapTicker (qui n'a accès à aucun Node vivant pendant
	# l'absence de cette scène) le retrouve ainsi dans les seules données
	# sauvegardées.
	var village_cell: Vector2i = grid_node.world_to_cell(village.position)
	_persist_raid_watch({
		"state": "traveling",
		"village_cell_x": village_cell.x, "village_cell_y": village_cell.y,
		"travel_progress": 0.0,
		"travel_total_dist": _raid_troop.total_distance,
	})
	_play_raid_alert_sound()
	_show_raid_alert(Loc.t("⚠ %s envoie une troupe vers votre Dominion !") % village.village_name)


## Résolution à l'arrivée (demandé) : puissance du campement assaillant
## (VillageMarker.power_for — race+niveau, aucune composition de troupe
## distincte n'existe pour un campement, voir village_marker.gd) comparée à
## la puissance défensive totale de l'Empire (voir _empire_defense_power,
## calculée depuis la sauvegarde puisqu'aucun Building vivant n'existe tant
## qu'on reste sur cette scène). Défense au moins égale : raid repoussé,
## aucune conséquence. Sinon : perte de ressources — voir compute_raid_loss.
func _on_raid_troop_arrived(troop: WorldTroop) -> void:
	Sfx.play("raid_arrive")
	Fx.shake_camera(camera, 12.0, 0.5)
	_cleanup_troop(troop)
	_raid_troop = null
	_raid_progress_bar.value = 100.0
	var village: VillageMarker = _raid_village
	_raid_village = null
	if not is_instance_valid(village):
		_persist_raid_watch({"state": "idle", "next_check_seconds": RAID_CHECK_INTERVAL})
		_raid_timer.start(RAID_CHECK_INTERVAL)
		return
	# Un autre combat est déjà en cours de commandement (voir
	# _commanding_battle) : le Commandant tranche tout de suite, sans
	# notification ni mini-jeu qui viendrait se superposer à celui déjà
	# ouvert (demandé : un seul à la fois).
	if _commanding_battle:
		_on_raid_resolved(CombatFlow.auto_raid(village.race, village.level))
		return
	# Notification "prendre le commandement" (voir CombatFlow.run_raid) : le
	# joueur dispose d'un court délai ; sans réponse, le Commandant gère seul.
	# L'état "traveling" reste persisté jusqu'à la résolution : quitter la
	# Carte pendant ce délai laisse WorldMapTicker résoudre l'arrivée.
	_show_raid_alert(Loc.t("⚠ L'assaut de %s atteint votre Dominion !") % village.village_name)
	_commanding_battle = true
	CombatFlow.run_raid(self, village.race, village.level, village.village_name, func(result: Dictionary) -> void:
		_commanding_battle = false
		_on_raid_resolved(result)
	)


## Fin d'une défense de l'Empire (commandée ou non, voir CombatFlow.run_raid) :
## les pertes sont déjà appliquées ; affiche l'issue et relance la vigie.
func _on_raid_resolved(result: Dictionary) -> void:
	Sfx.play("raid_repelled" if bool(result["victory"]) else "raid_breach")
	var vp_r: Vector2 = get_viewport().get_visible_rect().size
	if bool(result["victory"]):
		Fx.confetti_rain(_ui, Vector2(vp_r.x * 0.5, -10.0), vp_r.x * 0.5, 60)
	else:
		Fx.embers(_ui, Vector2(vp_r.x * 0.5, vp_r.y + 5.0), vp_r.x * 0.5, 40)
		Fx.shake_camera(camera, 10.0, 0.4)
	if bool(result["victory"]):
		_show_raid_alert(Loc.t("Le raid a été repoussé par vos défenses !"), 4.0)
	else:
		_show_raid_alert(Loc.t("Vos défenses ont cédé : vous perdez %s !") % CombatFlow.loss_text(result.get("loss", {})), 4.0)
	_persist_raid_watch({"state": "idle", "next_check_seconds": RAID_CHECK_INTERVAL})
	_raid_timer.start(RAID_CHECK_INTERVAL)


## Puissance défensive totale de l'Empire, recalculée depuis la sauvegarde —
## voir EmpireTicker.total_defense_power (formule partagée avec la résolution
## d'un raid pendant l'absence de cette scène, voir WorldMapTicker). 0 si
## aucun bâtiment de défense n'a encore été construit : un Dominion sans la
## moindre fortification n'a, à raison, aucune chance de repousser quoi que
## ce soit.
func _empire_defense_power() -> float:
	return EmpireTicker.total_defense_power(SaveManager.load_game().get("buildings", []))


## Joue RAID_ALERT_SOUND une fois (voir _launch_raid) — AudioStreamPlayer
## jetable, libéré tout seul dès la fin de la lecture (voir "finished") :
## pas besoin d'un lecteur persistant pour un signal aussi ponctuel, et un
## second raid qui se déclencherait plus tard en créera simplement un autre.
func _play_raid_alert_sound() -> void:
	var player := AudioStreamPlayer.new()
	player.stream = RAID_ALERT_SOUND
	player.bus = "SFX"
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


## Affiche le message donné dans le panneau d'alerte (voir _build_raid_alert_ui)
## — appelée aussi bien pour l'annonce de départ (reste affichée, hide_after
## laissé à 0) que pour le message de résolution (repoussé/perte), qui se
## referme tout seul après `hide_after` secondes.
func _show_raid_alert(text: String, hide_after: float = 0.0) -> void:
	_raid_alert_label.text = text
	_raid_alert_panel.visible = true
	if hide_after > 0.0:
		await get_tree().create_timer(hide_after).timeout
		if is_instance_valid(_raid_alert_panel):
			_raid_alert_panel.visible = false


# --------------------------------------------------------- restauration --
## Sépare les entrées sauvegardées entre celles instanciées TOUT DE SUITE
## (état actif : troupe en route, présente, combat en cours — besoin d'un
## Node vivant pour continuer à progresser, quelle que soit leur position)
## et celles laissées en attente ("idle", jamais interagies) tant qu'elles
## restent hors de portée de _asset_fog (voir _instantiate_pending_in_range,
## appelé juste après par _ready()). C'est cette mise en attente qui rend le
## chargement d'une grande carte rapide : sur 360x360, la vaste majorité des
## gisements/villages sont "idle" et loin du Trône à l'ouverture de la
## Carte.
func _restore_map_lazy(saved: Dictionary) -> void:
	var still_pending_nodes: Array = []
	for entry: Dictionary in saved.get("resource_nodes", []):
		if String(entry.get("state", "idle")) == "idle":
			still_pending_nodes.append(entry)
		else:
			_instantiate_node_entry(entry)
	_pending_nodes = still_pending_nodes

	var still_pending_villages: Array = []
	for entry: Dictionary in saved.get("villages", []):
		if String(entry.get("state", "idle")) == "idle":
			still_pending_villages.append(entry)
		else:
			_instantiate_village_entry(entry)
	_pending_villages = still_pending_villages


func _instantiate_node_entry(entry: Dictionary) -> void:
	var data: ResourceNodeData = GameData.get_resource_node(String(entry.get("type", "")))
	if data == null:
		return
	var cell := Vector2i(int(entry.get("cell_x", 0)), int(entry.get("cell_y", 0)))
	var node: ResourceNode = _create_resource_node(data, cell, int(entry.get("level", 1)), int(entry.get("sprite_variant", 0)), bool(entry.get("sprite_mirrored", false)))
	node.set_remaining(float(entry.get("remaining", data.base_amount)))
	var state_idx: int = maxi(0, STATE_NAMES.find(String(entry.get("state", "idle"))))
	node.load_state(state_idx, entry.get("assigned_units", []), entry.get("pending_units", []))
	if state_idx == ResourceNode.State.TRAVELING_OUT or state_idx == ResourceNode.State.TRAVELING_BACK:
		var progress: float = float(entry.get("travel_progress", 0.0))
		var outbound: bool = state_idx == ResourceNode.State.TRAVELING_OUT
		var start: Vector2 = _empire_anchor if outbound else node.position
		var target: Vector2 = node.position if outbound else _empire_anchor
		var troop: WorldTroop = _spawn_troop(start, target, progress)
		_node_troops[node] = troop
		troop.arrived.connect(_on_troop_arrived.bind(node, outbound))
		troop.clicked.connect(func(_t: WorldTroop) -> void: _select_node(node))
		_reveal_troop_path_so_far(troop)


func _instantiate_village_entry(entry: Dictionary) -> void:
	var race_id: String = String(entry.get("race", "human"))
	var race_info: Dictionary = VILLAGE_RACES.get(race_id, VILLAGE_RACES["human"])
	var cell := Vector2i(int(entry.get("cell_x", 0)), int(entry.get("cell_y", 0)))
	var name: String = String(entry.get("name", ""))
	# Verrouille le niveau à la toute PREMIÈRE instanciation de ce campement
	# (voir VillageMarker.level_finalized/WorldMapGenerator.
	# random_level_for_throne) — jamais retouché aux instanciations
	# suivantes (ex. un campement déjà engagé dans un trajet, restauré à
	# chaque rechargement de cette scène, voir _restore_map_lazy).
	var level: int = int(entry.get("level", 1))
	if not bool(entry.get("level_finalized", false)):
		level = WorldMapGenerator.random_level_for_throne(_saved_throne_level())
		entry["level"] = level
		entry["level_finalized"] = true
	var v: VillageMarker = _create_village(name, race_id, race_info, cell, level, int(entry.get("sprite_variant", 0)), bool(entry.get("sprite_mirrored", false)))
	v.level_finalized = true
	var state_idx: int = maxi(0, VillageMarker.STATE_NAMES.find(String(entry.get("state", "idle"))))
	var raw_units: Dictionary = entry.get("assigned_units", {})
	var units: Dictionary = {}
	for unit_id in raw_units:
		units[String(unit_id)] = int(raw_units[unit_id])
	v.load_combat_state(state_idx, units, float(entry.get("hp", 0.0)), float(entry.get("max_hp", 0.0)), float(entry.get("troop_hp", 0.0)), float(entry.get("troop_max_hp", 0.0)), String(entry.get("last_outcome", "")), float(entry.get("cooldown_end_unix", 0.0)), bool(entry.get("scouted", false)), entry.get("roster", []))
	if state_idx == VillageMarker.State.TRAVELING_OUT or state_idx == VillageMarker.State.TRAVELING_BACK:
		var progress: float = float(entry.get("travel_progress", 0.0))
		var outbound: bool = state_idx == VillageMarker.State.TRAVELING_OUT
		var start: Vector2 = _empire_anchor if outbound else v.position
		var target: Vector2 = v.position if outbound else _empire_anchor
		var troop: WorldTroop = _spawn_troop(start, target, progress)
		_village_troops[v] = troop
		troop.arrived.connect(_on_village_troop_arrived.bind(v, outbound))
		troop.clicked.connect(func(_t: WorldTroop) -> void: _select_village(v))
		_reveal_troop_path_so_far(troop)


## Appelé après toute extension du brouillard de chargement (ouverture de
## la Carte, déplacement d'une troupe — voir _process) : instancie les
## entrées encore en attente qui viennent d'entrer dans son rayon. Les
## listes d'attente ne font que rétrécir au fil d'une visite.
##
## Profite aussi de cet appel pour réconcilier le brouillard VISIBLE (`fog`,
## distinct du chargement `_asset_fog` ci-dessus) avec l'emprise de chaque
## gisement/village : un gisement/village occupe plusieurs cellules (voir
## BuildGrid.occupy), et reveal_circle pouvait n'en dévoiler qu'une partie
## (son centre tombant près d'un bord de l'entité plutôt que pile sur son
## ancre) — l'illustration se retrouvait alors coupée en deux par le
## brouillard (bug signalé). Voir FogOfWar.reveal_footprint_if_any_revealed :
## dès qu'une seule cellule de l'emprise est révélée, la totalité l'est.
## Bug corrigé (ralentissements/saccades signalés pendant les déplacements
## de troupe) : cette fonction tourne à CHAQUE changement de cellule de
## CHAQUE troupe en chemin (voir _process) — elle bouclait pourtant sur la
## TOTALITÉ de _pending_nodes/_pending_villages (potentiellement des
## centaines d'entrées sur une grande carte, la plupart à l'autre bout de
## la carte) pour un simple raccord de brouillard (voir
## FogOfWar.reveal_footprint_if_any_revealed) qui, pour une entrée encore
## EN ATTENTE, ne pouvait de toute façon jamais rien changer : le rayon de
## _asset_fog est TOUJOURS plus grand que celui de `fog` (ASSET_LOAD_RADIUS
## > THRONE_REVEAL_RADIUS, ASSET_TROOP_RADIUS > TROOP_REVEAL_RADIUS,
## voir les constantes en tête de fichier) — une entrée encore dans une
## liste d'attente (pas encore révélée par _asset_fog, le plus grand des
## deux) ne peut donc pas non plus l'être par `fog`, le plus petit. Seule la
## boucle sur les entités déjà VIVANTES (juste en dessous) peut légitimement
## avoir besoin de ce raccord — y compris pour une entrée qui vient tout
## juste d'être instanciée PAR CET APPEL, puisqu'elle rejoint `entities`
## immédiatement (voir _instantiate_node_entry/_instantiate_village_entry).
## `near_cell`/`radius` (optionnels, voir l'appelant dans _process) : bornent
## la seconde boucle ci-dessous (entités déjà vivantes) aux seules entités
## physiquement PRÈS de la zone qui vient d'être révélée — seules ELLES
## peuvent avoir basculé "partiellement" -> "entièrement" révélées suite à
## CET appel précis. Bug d'optimisation corrigé (signalé, audit perf) :
## cette fonction est appelée à CHAQUE changement de cellule de CHAQUE
## troupe en déplacement, donc potentiellement plusieurs fois par seconde
## avec plusieurs troupes actives — reparcourir TOUTES les entités de la
## carte à chaque fois était O(troupes x entités), un vrai point chaud sur
## une carte bien peuplée. `radius` < 0 (par défaut) désactive la borne :
## utilisé par les 2 autres appelants (chargement initial de la carte,
## tracé d'un trajet déjà parcouru en une fois) — tous deux peu fréquents,
## sans un point de référence unique pertinent, donc inchangés.
func _instantiate_pending_in_range(near_cell: Vector2i = Vector2i.ZERO, radius: int = -1) -> void:
	if not _pending_nodes.is_empty():
		var still: Array = []
		for entry: Dictionary in _pending_nodes:
			var cell := Vector2i(int(entry.get("cell_x", 0)), int(entry.get("cell_y", 0)))
			if _asset_fog.is_revealed(cell):
				_instantiate_node_entry(entry)
			else:
				still.append(entry)
		_pending_nodes = still

	if not _pending_villages.is_empty():
		var still: Array = []
		for entry: Dictionary in _pending_villages:
			var cell := Vector2i(int(entry.get("cell_x", 0)), int(entry.get("cell_y", 0)))
			if _asset_fog.is_revealed(cell):
				_instantiate_village_entry(entry)
			else:
				still.append(entry)
		_pending_villages = still

	# Entités déjà vivantes : leur emprise peut avoir basculé de
	# "partiellement révélée" à "entièrement révélée" entre deux appels,
	# tant qu'elle ne l'était pas déjà complètement. `entities` peut être
	# null dans un test unitaire qui appelle cette fonction sur un
	# WorldMapController construit à la main, sans passer par le _ready()
	# complet (voir smoke_test.gd) — d'où ce garde-fou.
	if entities == null:
		return
	var bounded: bool = radius >= 0
	# +4 : marge de sécurité pour couvrir l'empreinte (quelques cases) d'un
	# gisement/campement dont la position de référence (coin haut-gauche)
	# serait juste hors du rayon révélé même si un autre de ses coins y est.
	var max_dist: float = float(radius + 4)
	for e in entities.get_children():
		var ecell: Vector2i
		var size: Vector2i
		if e is ResourceNode:
			ecell = grid_node.world_to_cell(e.position)
			size = e.data.size
		elif e is VillageMarker:
			ecell = grid_node.world_to_cell(e.position)
			size = e.size_cells
		else:
			continue
		if bounded and Vector2(ecell - near_cell).length() > max_dist:
			continue
		fog.reveal_footprint_if_any_revealed(ecell, size)


## Garantit que ArmyManager.assigned_army compte bien chaque unité présente
## OU en transit sur un gisement (assigned_units ET pending_units) — un
## "cliquet" qui ne fait QUE relever le compte, jamais le réduire (voir
## _all_village_cells/max ci-dessous), donc sans risque de revenir sur un
## compte déjà à jour ou plus élevé pour une autre raison. Bug corrigé
## (signalé : "les unités présentes dans les zones de ressources ne sont pas
## comptabilisées dans la population") : sur une sauvegarde plus ancienne
## (units déjà assignées avant l'ajout de cette comptabilisation), ce lien
## n'avait jamais été posé — la Population affichait alors moins que ce que
## la Carte montrait réellement posté sur ses gisements. Lit les DONNÉES
## sauvegardées (saved_map), pas les ResourceNode déjà instanciés
## (_pending_nodes reste non instancié tant qu'aucun brouillard ne l'a
## révélé, voir _instantiate_pending_in_range) : sans quoi la quasi-totalité
## de la Carte, encore en attente au premier chargement, resterait ignorée.
func _reconcile_assigned_army_from_nodes(saved_map: Dictionary) -> void:
	var counts: Dictionary = {} # unit_id (String) -> int
	for entry: Variant in saved_map.get("resource_nodes", []):
		if not (entry is Dictionary):
			continue
		for u in (entry as Dictionary).get("assigned_units", []):
			counts[String(u)] = int(counts.get(String(u), 0)) + 1
		for u in (entry as Dictionary).get("pending_units", []):
			counts[String(u)] = int(counts.get(String(u), 0)) + 1
	for unit_id: String in counts:
		var needed: int = counts[unit_id]
		var have: int = int(ArmyManager.assigned_army.get(unit_id, 0))
		if needed > have:
			ArmyManager.assigned_army[unit_id] = needed
	if not counts.is_empty():
		ArmyManager.army_changed.emit()


## Sérialise la disposition actuelle (biomes, gisements avec leur quantité
## restante, villages avec un éventuel assaut en cours, brouillard dissipé)
## pour que la prochaine visite retrouve exactement la même carte au lieu
## d'en régénérer une nouvelle. Les entrées encore en attente (jamais
## instanciées, voir _pending_nodes/_pending_villages) sont ré-écrites telles
## quelles : rien n'a changé pour elles depuis la génération.
func _save_world_map() -> bool:
	var nodes_data: Array = _pending_nodes.duplicate(true)
	var villages_data: Array = _pending_villages.duplicate(true)
	for n in entities.get_children():
		if n is ResourceNode:
			# Un panier composé (STAGED, ou renfort en préparation) mais
			# jamais confirmé via "Envoyer la troupe" ne doit PAS être
			# sauvegardé comme s'il l'était — sans quoi rouvrir ce gisement
			# plus tard (ou revenir dans l'Empire puis sur la Carte) faisait
			# croire à tort que des unités étaient déjà engagées, alors
			# qu'elles n'ont en réalité jamais quitté l'Empire (voir
			# ResourceNode.cancel_unsent_composition).
			n.cancel_unsent_composition()
			var cell: Vector2i = grid_node.world_to_cell(n.position)
			var entry: Dictionary = {
				"type": n.data.id, "cell_x": cell.x, "cell_y": cell.y, "remaining": n.remaining,
				"state": STATE_NAMES[n.state], "assigned_units": n.assigned_units, "pending_units": n.pending_units, "level": n.level,
				"sprite_variant": n.sprite_variant, "sprite_mirrored": n.sprite_mirrored,
			}
			var troop: WorldTroop = _node_troops.get(n)
			if troop != null and is_instance_valid(troop):
				entry["travel_progress"] = troop.progress
				# Distance totale du trajet : permet à WorldMapTicker (qui
				# n'a accès à aucune géométrie de grille, seulement à ces
				# données) de calculer lui-même le temps d'arrivée restant
				# pendant que le joueur est dans l'Empire, sans cette scène.
				entry["travel_total_dist"] = troop.total_distance
			nodes_data.append(entry)
		elif n is VillageMarker:
			var cell: Vector2i = grid_node.world_to_cell(n.position)
			var entry: Dictionary = {
				"name": n.village_name, "race": n.race, "cell_x": cell.x, "cell_y": cell.y, "level": n.level,
				"state": VillageMarker.STATE_NAMES[n.state], "assigned_units": n.assigned_units,
				"hp": n.hp, "max_hp": n.max_hp, "troop_hp": n.troop_hp, "troop_max_hp": n.troop_max_hp,
				"roster": n.roster,
				"last_outcome": n.last_outcome, "cooldown_end_unix": n.cooldown_end_unix,
				"sprite_variant": n.sprite_variant, "sprite_mirrored": n.sprite_mirrored,
				"scouted": n.scouted, "level_finalized": n.level_finalized,
			}
			var troop: WorldTroop = _village_troops.get(n)
			if troop != null and is_instance_valid(troop):
				entry["travel_progress"] = troop.progress
				entry["travel_total_dist"] = troop.total_distance
			villages_data.append(entry)
	# Voir _ready() : groupé par biome_id, pas une simple liste plate.
	var corrupted_by_biome: Dictionary = {}
	for cell: Vector2i in _corrupted_cells:
		var biome_id: String = String(_corrupted_cells[cell])
		var list: Array = corrupted_by_biome.get(biome_id, [])
		list.append(cell.y * GRID_W + cell.x)
		corrupted_by_biome[biome_id] = list
	return SaveManager.save_world_map({
		"biome_seed": _biome_seed,
		"resource_nodes": nodes_data,
		"villages": villages_data,
		"fog_revealed": fog.get_revealed_indices(),
		# Sauvegardé À PART de fog_revealed (voir _ready()) : _asset_fog a
		# toujours un rayon plus large que `fog` (ASSET_LOAD_RADIUS/
		# ASSET_TROOP_RADIUS), sans quoi une entité instanciée uniquement
		# grâce à cette marge (le passage d'une troupe hors de la zone
		# éclairée, par exemple) redevenait "en attente" — donc invisible —
		# au rechargement suivant (bug signalé).
		"asset_fog_revealed": _asset_fog.get_revealed_indices(),
		"corrupted_cells": corrupted_by_biome,
		"corruption_trails_repaired": true,
		"event_log": _event_log,
		# Horodatage de cette sauvegarde : au prochain chargement de la
		# Carte, le temps écoulé depuis cet instant est rattrapé
		# instantanément (voir _catch_up_elapsed) pour que troupes en
		# trajet, récolte et combats n'aient pas semblé figés pendant que
		# le joueur était ailleurs (Empire, Assaut...).
		"last_tick_unix": Time.get_unix_time_from_system(),
	})


func _create_resource_node(data: ResourceNodeData, cell: Vector2i, level: int = 1, sprite_variant: int = 0, sprite_mirrored: bool = false) -> ResourceNode:
	var node := ResourceNode.new()
	entities.add_child(node)
	node.position = grid_node.cell_to_world(cell)
	node.setup(data, level, sprite_variant, sprite_mirrored)
	node.changed.connect(_refresh_info_panel)
	node.depleted.connect(_on_node_depleted)
	var btn := _make_clickable(node)
	btn.pressed.connect(func() -> void: _select_node(node))
	grid_node.occupy(cell, data.size, node)
	return node


func _create_village(village_name: String, race_id: String, race_info: Dictionary, cell: Vector2i, level: int = 1, sprite_variant: int = 0, sprite_mirrored: bool = false) -> VillageMarker:
	var size := VILLAGE_SIZE
	var marker := VillageMarker.new()
	entities.add_child(marker)
	marker.position = grid_node.cell_to_world(cell)
	var sprite_paths: Array[String] = []
	for p in race_info.get("sprites", []):
		sprite_paths.append(String(p))
	var loot_resources: Array[String] = []
	for r in race_info.get("loot_resources", ["blood"]):
		loot_resources.append(String(r))
	marker.setup(village_name, race_info["color"], String(race_info["icon"]), size, race_id, loot_resources, level, sprite_paths, sprite_variant, sprite_mirrored)
	marker.clicked.connect(_select_village)
	marker.changed.connect(func() -> void:
		if _selected_village == marker:
			_refresh_info_panel()
	)
	marker.combat_resolved.connect(_on_village_combat_resolved.bind(marker))
	grid_node.occupy(cell, size, marker)
	return marker


## ResourceNode n'a pas de bouton propre (contrairement à VillageMarker) :
## on superpose un Button invisible pour rester cohérent avec le reste du
## projet (input via Control, pas de _input_event manuel sur Area2D).
func _make_clickable(node: ResourceNode) -> Button:
	var corners: Dictionary = IsoGrid.footprint_corners(node.data.size)
	var height: float = IsoGrid.block_height(node.data.size)
	var top: Vector2 = corners["top"]
	var right: Vector2 = corners["right"]
	var left: Vector2 = corners["left"]
	var bottom: Vector2 = corners["bottom"]
	var min_x: float = minf(minf(top.x, right.x), minf(left.x, bottom.x))
	var max_x: float = maxf(maxf(top.x, right.x), maxf(left.x, bottom.x))
	var btn := Button.new()
	btn.position = Vector2(min_x, top.y - height)
	btn.size = Vector2(max_x - min_x, bottom.y - (top.y - height))
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	var empty_sb := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty_sb)
	btn.add_theme_stylebox_override("hover", empty_sb)
	btn.add_theme_stylebox_override("pressed", empty_sb)
	btn.add_theme_stylebox_override("focus", empty_sb)
	node.add_child(btn)
	btn.mouse_entered.connect(func() -> void: node.set_hovered(true))
	btn.mouse_exited.connect(func() -> void: node.set_hovered(false))
	return btn


func _on_node_depleted(node: ResourceNode) -> void:
	if _selected_node == node:
		_refresh_info_panel()


# --------------------------------------------------------------- UI --
func _build_ui() -> void:
	_ui = CanvasLayer.new()
	add_child(_ui)

	var top := GothicPanel.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = Hud.TOP_BAR_HEIGHT
	_ui.add_child(top)
	var top_box := HBoxContainer.new()
	top_box.add_theme_constant_override("separation", 14)
	top.add_padded_child(top_box, 10)

	# Même barre de ressources que l'Empire, au champ près (voir Hud —
	# make_resource_icon/make_multi_resource_button/resource_display_name,
	# exposées en static exprès pour ça) : bouton "Sang" (icône + montant,
	# ouvre la liste de tous les sangs) suivi du "gros bouton" des
	# ressources primaires (Os/Bois/Pierre/Cuivre/Fer/Charbon, ouvre le
	# reste des ressources groupé par catégorie).
	# Bug corrigé : Button.icon/expand_icon ne s'affichait jamais (voir le
	# même correctif dans Hud._build_top_bar) — icône (TextureRect à part,
	# voir Hud.make_resource_icon) et bouton posés côte à côte plutôt que
	# l'icône DANS le bouton.
	_blood_button = Button.new()
	_blood_button.add_theme_color_override("font_color", UiTheme.COL_ACCENT_HOVER)
	UiTheme.style_compact_button(_blood_button)
	_blood_button.pressed.connect(_toggle_blood_panel)
	var blood_row := HBoxContainer.new()
	blood_row.add_theme_constant_override("separation", 4)
	blood_row.add_child(Hud.make_resource_icon("blood"))
	blood_row.add_child(_blood_button)
	_blood_rate_label = Label.new()
	_blood_rate_label.add_theme_font_size_override("font_size", Hud.RESOURCE_LABEL_FONT_SIZE - 3)
	_blood_rate_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	blood_row.add_child(_blood_rate_label)
	top_box.add_child(blood_row)

	_primary_labels.clear()
	top_box.add_child(Hud.make_multi_resource_button(Hud.PRIMARY_RESOURCE_IDS, _primary_labels, _toggle_primary_panel))

	# Population + Humeur (voir _refresh_top_bar) : mêmes indicateurs que
	# dans l'Empire — la barre de ressources de la Carte doit rester
	# cohérente avec celle de l'Empire (voir aussi le Puits de Sang dont le
	# rendement doit s'afficher pareil des deux côtés, corrigé plus tôt).
	var population_widget: Dictionary = Hud.make_icon_value_button(Hud.make_resource_icon("population", 24.0), _toggle_population_panel)
	_population_button = population_widget["label"]
	top_box.add_child(population_widget["panel"])
	_mood_smiley = preload("res://scripts/ui/mood_smiley.gd").new()
	top_box.add_child(_mood_smiley)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_box.add_child(spacer)

	# Horloge jour/nuit (voir TimeManager, day_night_clock.gd) : déplacée à
	# droite de la barre (demandé), même widget que dans l'Empire (voir
	# Hud._build_top_bar) — les troupes ne se déplacent que la nuit (voir
	# WorldTroop._process), le joueur doit pouvoir suivre l'heure sans
	# quitter cet écran.
	_day_night_clock = preload("res://scripts/ui/day_night_clock.gd").new()
	top_box.add_child(_day_night_clock)

	# Pourcentage de la Carte révélée (voir _refresh_exploration_label) —
	# ajouté suite à l'audit UI : aucun indicateur de progression
	# d'exploration n'existait nulle part jusqu'ici.
	_exploration_label = Label.new()
	_exploration_label.add_theme_font_size_override("font_size", Hud.RESOURCE_LABEL_FONT_SIZE - 2)
	_exploration_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	_exploration_label.tooltip_text = Loc.t("Portion de la Carte du monde déjà explorée.")
	top_box.add_child(_exploration_label)

	# Recentre la caméra sur le Trône du joueur (voir _empire_anchor) — ajouté
	# suite à l'audit UI : aucun contrôle de caméra n'existait dans l'interface
	# (ni zoom, ni recentrage, ni mini-carte — le pan/zoom souris/molette de
	# IsoCamera restait le seul moyen de naviguer). Recentrer sur le Trône est
	# le geste le plus utile à couvrir en premier : se retrouver perdu loin de
	# son Empire après avoir suivi une troupe ou exploré est le cas le plus
	# fréquent.
	var recenter_btn := Button.new()
	recenter_btn.custom_minimum_size = Vector2(44, 44)
	Hud.set_button_icon(recenter_btn, "res://assets/images/ui/nav_crown.png", 32.0)
	recenter_btn.tooltip_text = Loc.t("Recentrer sur le Trône")
	recenter_btn.pressed.connect(func() -> void: camera.position = MAP_OFFSET + _empire_anchor)
	top_box.add_child(recenter_btn)

	# Bascule le journal des événements récents (panneau en bas à droite,
	# voir plus bas). Icône seule (voir Hud.set_button_icon).
	var log_btn := Button.new()
	log_btn.custom_minimum_size = Vector2(44, 44)
	Hud.set_button_icon(log_btn, "res://assets/images/ui/nav_journal.png", 36.0)
	log_btn.tooltip_text = Loc.t("Journal des événements")
	log_btn.pressed.connect(_toggle_log_panel)
	top_box.add_child(log_btn)

	# Retour direct à l'Empire, sans passer par le Trône (voir
	# _place_player_empire) — remplace l'ancien bouton de secours qui ne
	# s'affichait qu'en l'absence de Trône : désormais toujours visible.
	# Collé au coin bas-droit de l'ÉCRAN plutôt qu'aligné ici (demande
	# explicite, voir Hud.build_corner_nav_button — même bouton que "Carte"
	# côté Empire, en miroir). Bug corrigé : ajouté à `_ui` (le CanvasLayer,
	# comme tout le reste de cette interface), pas à `self` (WorldMapController
	# est un Node2D — un Control qui y est ajouté directement se retrouve
	# mêlé à l'ordre de dessin des éléments du monde plutôt que de rester
	# au-dessus de tout comme une vraie UI, et n'apparaissait pas du tout).
	_corner_nav_button = Hud.build_corner_nav_button(_ui, _return_to_empire, Loc.t("Retour à l'Empire"))

	_build_notif_stack()
	_build_raid_alert_ui()
	_build_toast_ui()
	_build_assault_progress_ui()

	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.visible = false
	pause_menu.resume_requested.connect(_on_pause_resume)
	pause_menu.save_requested.connect(_on_pause_save)
	pause_menu.quit_to_menu_requested.connect(_on_pause_quit_to_menu)
	top_box.add_child(Hud.make_menu_button(_toggle_pause_menu))

	# Titre centré indépendamment des deux groupes ci-dessus (dont les
	# largeurs diffèrent) : un Label séparé, superposé en plein cadre du
	# panneau, plutôt que calé entre deux "spacers" de l'HBoxContainer — deux
	# spacers de largeurs égales ne centrent le texte QUE si les deux
	# groupes qui les entourent font eux-mêmes la même largeur, ce qui
	# n'était pas le cas ici (d'où le titre visiblement décalé).
	var title := Label.new()
	title.text = Loc.t("CARTE DU MONDE")
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	title.add_theme_font_override("font", UiTheme.speaker_name_font())
	top.add_child(title)

	# Ancrée sous la barre du haut avec une vraie marge (INFO_PANEL_TOP_GAP)
	# — collée pile contre le bas de la barre sans marge, elle chevauchait
	# visuellement les boutons de ressources.
	_info_panel = GothicPanel.new()
	_info_panel.anchor_left = 0.0
	_info_panel.anchor_right = 0.0
	_info_panel.anchor_top = 0.0
	_info_panel.anchor_bottom = 1.0
	_info_panel.offset_left = -Hud.SIDEBAR_EDGE_BLEED
	_info_panel.offset_right = Hud.QUEST_PANEL_WIDTH - Hud.SIDEBAR_EDGE_BLEED
	_info_panel.offset_top = Hud.TOP_BAR_HEIGHT + INFO_PANEL_TOP_GAP
	_info_panel.offset_bottom = -14.0
	_info_panel.visible = false
	_info_panel.ornate = true
	_info_panel.slide_edge = "left"
	_ui.add_child(_info_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	# Le contenu d'un assaut (noms, stats, compteurs) peut momentanément
	# demander plus que 420 px, surtout après une défaite et la reconstruction
	# de la sélection. Ne jamais propager ce minimum au cadre lui-même.
	_info_panel.add_fixed_padded_child(outer, 34)

	# Titre + bouton de fermeture carré sur la même rangée (voir
	# Hud.make_close_button) — titre dynamique (gisement ou village, voir
	# _refresh_node_panel/_refresh_village_panel) donc pas construit via
	# Hud.make_panel_title_row (titre statique) comme les autres side bars.
	var title_row := HBoxContainer.new()
	outer.add_child(title_row)
	# RichTextLabel (pas Label) + Hud.vampiric_title_bbcode : ce titre inclut
	# le niveau du gisement/campement ("Nv.%d"), et la police Vampetica ne
	# gère pas les chiffres — un Label ne peut pas mélanger deux polices
	# dans une seule chaîne, un RichTextLabel avec BBCode le peut.
	_info_title = RichTextLabel.new()
	_info_title.bbcode_enabled = true
	_info_title.fit_content = true
	_info_title.scroll_active = false
	_info_title.add_theme_color_override("default_color", UiTheme.COL_TEXT_GOLD)
	_info_title.add_theme_font_size_override("normal_font_size", 20)
	_info_title.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_info_title)
	title_row.add_child(Hud.make_close_button(_deselect))

	# Badge de puissance (voir VillageMarker.power_score/Hud.StatIconScript.
	# Kind.POWER) : hors du ScrollContainer ci-dessous, DIRECTEMENT sous le
	# titre — le chiffre que le joueur compare à sa troupe avant d'attaquer
	# doit rester visible sans défiler, et se distinguer nettement du texte
	# ambiant (bordure dorée + police bien plus grande, voir plus bas) plutôt
	# que de se fondre dans _info_status comme avant (signalé, lisibilité).
	# Masqué par défaut (gisement, ou campement pas encore reconnu) — voir
	# _refresh_node_panel/_refresh_village_panel.
	_village_power_badge = PanelContainer.new()
	_village_power_badge.add_theme_stylebox_override("panel", UiTheme.framed_portrait_stylebox(UiTheme.COL_GOLD, 2))
	_village_power_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_village_power_badge.visible = false
	outer.add_child(_village_power_badge)
	var power_pair: HBoxContainer = Hud.make_stat_pair(Hud.StatIconScript.Kind.POWER, "0")
	_village_power_label = power_pair.get_child(1)
	_village_power_label.add_theme_font_size_override("font_size", 18)
	_village_power_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_village_power_badge.add_child(power_pair)

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var box := VBoxContainer.new()
	_info_content_box = box
	box.add_theme_constant_override("separation", 14)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)

	# Portrait du campement (voir _refresh_camp_portrait) : au-dessus de la
	# description, centré — masqué par défaut (gisement sélectionné, ou
	# aucune sélection) et pour un campement pas encore reconnu.
	_village_portrait_frame = PanelContainer.new()
	_village_portrait_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_village_portrait_frame.custom_minimum_size = Vector2(96, 96)
	_village_portrait_frame.visible = false
	box.add_child(_village_portrait_frame)
	_village_portrait = TextureRect.new()
	_village_portrait.custom_minimum_size = Vector2(96, 96)
	_village_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_village_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_village_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_village_portrait_frame.add_child(_village_portrait)

	# Description, butin et statut du campement/gisement — demandé (retire
	# l'encadré) : plus de fond bordé autour de ces 3 lignes, qui restent
	# directement dans le flux du panneau comme le titre/la description
	# juste au-dessus.
	_info_desc = Label.new()
	_info_desc.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	_info_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_info_desc)
	_info_resources = Label.new()
	_info_resources.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info_resources.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	box.add_child(_info_resources)
	_info_status = Label.new()
	_info_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info_status.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	box.add_child(_info_status)
	box.add_child(UiTheme.build_separator())

	# --- Section gisement : unités présentes (rappel partiel), composition
	# avec compteurs +/- et troupe en route. Le panier reste porté par
	# ResourceNode.pending_units, même lorsque les portraits ne sont plus
	# affichés pendant sa préparation.
	_node_info_card = PanelContainer.new()
	_node_info_card.add_theme_stylebox_override("panel", UiTheme.compact_panel_stylebox())
	box.add_child(_node_info_card)
	var node_info_box := VBoxContainer.new()
	node_info_box.add_theme_constant_override("separation", 8)
	_node_info_card.add_child(node_info_box)

	_node_slots_label = Label.new()
	_node_slots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node_info_box.add_child(_node_slots_label)
	_node_slots_row = HBoxContainer.new()
	_node_slots_row.add_theme_constant_override("separation", 10)
	_node_slots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	node_info_box.add_child(_node_slots_row)

	# Sépare visuellement "présentes" de "à envoyer/en route/rappelées"
	# (demandé) — les deux restent dans le MÊME cadre (voir plus haut), mais
	# ce trait fin évite qu'elles se lisent comme une seule liste continue.
	# Une ligne dorée simple (voir UiTheme.build_gold_line_separator), pas
	# l'image ornementale : demandé pour tout séparateur À L'INTÉRIEUR d'un
	# encadré, celle-ci restant réservée aux grandes sections du panneau.
	node_info_box.add_child(UiTheme.build_gold_line_separator())

	_node_pending_label = Label.new()
	_node_pending_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_node_pending_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	node_info_box.add_child(_node_pending_label)
	_node_pending_row = HBoxContainer.new()
	_node_pending_row.add_theme_constant_override("separation", 10)
	_node_pending_row.alignment = BoxContainer.ALIGNMENT_CENTER
	node_info_box.add_child(_node_pending_row)
	_node_compose_label = Label.new()
	_node_compose_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	node_info_box.add_child(_node_compose_label)
	_node_unit_rows = VBoxContainer.new()
	_node_unit_rows.add_theme_constant_override("separation", 6)
	node_info_box.add_child(_node_unit_rows)

	# --- Section village : composition de troupe (sans limite, un rang par
	# type d'unité possédé avec un compteur +/-) ou récapitulatif en lecture
	# seule selon l'état de l'assaut en cours (voir _refresh_village_panel).
	# Carte "action" (voir _village_action_card ci-dessus) : sépare "ce qu'est
	# ce campement" de "ce que j'y engage" — visible/masquée EN MÊME TEMPS
	# que _village_compose_label
	# (aucun contenu propre à un gisement ici, voir _refresh_node_panel).
	_village_action_card = PanelContainer.new()
	_village_action_card.add_theme_stylebox_override("panel", UiTheme.compact_panel_stylebox())
	box.add_child(_village_action_card)
	var action_card_box := VBoxContainer.new()
	action_card_box.add_theme_constant_override("separation", 10)
	_village_action_card.add_child(action_card_box)

	_village_compose_label = Label.new()
	_village_compose_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	action_card_box.add_child(_village_compose_label)
	_village_unit_rows = VBoxContainer.new()
	_village_unit_rows.add_theme_constant_override("separation", 6)
	action_card_box.add_child(_village_unit_rows)
	_village_stats_row = HBoxContainer.new()
	_village_stats_row.add_theme_constant_override("separation", 14)
	action_card_box.add_child(_village_stats_row)

	_village_combat_bars = VBoxContainer.new()
	_village_combat_bars.add_theme_constant_override("separation", 4)
	_village_combat_bars.visible = false
	action_card_box.add_child(_village_combat_bars)
	var village_hp_row := HBoxContainer.new()
	village_hp_row.add_theme_constant_override("separation", 8)
	_village_combat_bars.add_child(village_hp_row)
	var village_hp_lbl := Label.new()
	village_hp_lbl.text = Loc.t("Campement :")
	village_hp_lbl.custom_minimum_size = Vector2(80, 0)
	village_hp_row.add_child(village_hp_lbl)
	_combat_village_hp_bar = ProgressBar.new()
	_combat_village_hp_bar.custom_minimum_size = Vector2(0, 14)
	_combat_village_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_combat_village_hp_bar.show_percentage = false
	var village_fill := StyleBoxFlat.new()
	village_fill.bg_color = Color(0.75, 0.15, 0.15)
	_combat_village_hp_bar.add_theme_stylebox_override("fill", village_fill)
	village_hp_row.add_child(_combat_village_hp_bar)
	var troop_hp_row := HBoxContainer.new()
	troop_hp_row.add_theme_constant_override("separation", 8)
	_village_combat_bars.add_child(troop_hp_row)
	var troop_hp_lbl := Label.new()
	troop_hp_lbl.text = Loc.t("Notre troupe :")
	troop_hp_lbl.custom_minimum_size = Vector2(80, 0)
	troop_hp_row.add_child(troop_hp_lbl)
	_combat_troop_hp_blocks = HBoxContainer.new()
	_combat_troop_hp_blocks.add_theme_constant_override("separation", 2)
	_combat_troop_hp_blocks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_combat_troop_hp_blocks.custom_minimum_size = Vector2(0, 14)
	troop_hp_row.add_child(_combat_troop_hp_blocks)

	# Envoyer/Rappeler/Lancer l'assaut restent hors de la zone défilante,
	# collés en bas du panneau (au plus un seul visible à la fois selon
	# l'état, voir _refresh_node_panel/_refresh_village_panel) — au même
	# titre que le bouton de fermeture, désormais dans title_row.
	# Bug corrigé : ce séparateur vivait hors de _info_content_box (voir
	# commentaire ci-dessus), donc hors de portée de Hud.collapse_separators
	# — restait affiché même quand aucun des 3 boutons ci-dessous ne l'était
	# (ex. gisement dont la technologie requise n'est pas encore recherchée),
	# laissant un filet dans le vide en bas du panneau. Sa visibilité est
	# maintenant recalculée à la fin de _refresh_node_panel/_refresh_village_panel.
	_actions_separator = UiTheme.build_separator()
	outer.add_child(_actions_separator)
	_send_btn = Button.new()
	_send_btn.text = Loc.t("Envoyer la troupe")
	_send_btn.pressed.connect(_on_send_troop_pressed)
	outer.add_child(_send_btn)
	_recall_btn = Button.new()
	_recall_btn.text = Loc.t("Rappeler la troupe")
	_recall_btn.pressed.connect(_on_recall_pressed)
	outer.add_child(_recall_btn)

	_attack_btn = Button.new()
	_attack_btn.text = Loc.t("Lancer l'assaut")
	_attack_btn.pressed.connect(_on_launch_assault_pressed)
	outer.add_child(_attack_btn)

	_build_log_panel()
	_build_blood_panel()
	_build_primary_panel()
	_build_population_panel()

	# Bug corrigé : construit avant les panneaux ci-dessus, ce bouton se
	# retrouvait derrière eux dans l'ordre de dessin dès qu'un panneau
	# chevauchait le coin bas-droit (voir Hud._ready(), même correction
	# côté Empire). move_to_front() une fois toute l'UI construite.
	if _corner_nav_button != null:
		_corner_nav_button.move_to_front()

	# Un CanvasLayer n'hérite pas du thème posé sur get_tree().root.theme :
	# chaque Control ajouté directement dessus doit le recevoir explicitement.
	for c in _ui.get_children():
		if c is Control:
			(c as Control).theme = UiTheme.theme


## Voir _notif_stack ci-dessus : conteneur commun des 3 notifications
## empilables en haut à droite (alerte de raid, toast, progression).
func _build_notif_stack() -> void:
	_notif_stack = VBoxContainer.new()
	_notif_stack.anchor_left = 1.0
	_notif_stack.anchor_right = 1.0
	_notif_stack.offset_left = -340.0
	_notif_stack.offset_right = -14.0
	_notif_stack.offset_top = Hud.TOP_BAR_HEIGHT + INFO_PANEL_TOP_GAP
	_notif_stack.add_theme_constant_override("separation", 10)
	_notif_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_notif_stack)


## Panneau en haut à droite pour l'avertissement de raid — demandé : un
## message ET une barre de progression affichant le délai avant l'arrivée des
## troupes. Invisible par défaut, affiché uniquement pendant qu'un raid est
## en cours (voir _launch_raid/_show_raid_alert).
func _build_raid_alert_ui() -> void:
	_raid_alert_panel = GothicPanel.new()
	_raid_alert_panel.visible = false
	_notif_stack.add_child(_raid_alert_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_raid_alert_panel.add_padded_child(vbox, 14)

	_raid_alert_label = Label.new()
	_raid_alert_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_raid_alert_label.add_theme_color_override("font_color", UiTheme.COL_ACCENT_HOVER)
	_raid_alert_label.add_theme_font_size_override("font_size", 15)
	vbox.add_child(_raid_alert_label)

	_raid_progress_bar = ProgressBar.new()
	_raid_progress_bar.min_value = 0.0
	_raid_progress_bar.max_value = 100.0
	_raid_progress_bar.show_percentage = false
	_raid_progress_bar.custom_minimum_size = Vector2(0, 14)
	vbox.add_child(_raid_progress_bar)
	# Thème appliqué automatiquement plus bas (voir la boucle "for c in
	# _ui.get_children()" en fin de _build_ui, appelée APRÈS ce panneau).


## Petit encart transitoire générique (voir _show_toast) — ajouté suite à
## l'audit UI : la résolution d'un combat de campement (victoire/défaite)
## n'était jusqu'ici visible que dans le panneau latéral du campement
## concerné (si encore sélectionné) ou dans le Journal (s'il est ouvert) — un
## joueur qui a changé d'écran/de sélection entre-temps n'avait AUCUN moyen
## de savoir qu'un combat s'était conclu sans aller vérifier lui-même.
## Positionné juste SOUS l'alerte de raid (jamais superposé, voir ses propres
## offsets) : les deux peuvent en théorie se déclencher à des instants
## proches sans jamais se recouvrir l'un l'autre.
func _build_toast_ui() -> void:
	_toast_panel = GothicPanel.new()
	_toast_panel.visible = false
	_notif_stack.add_child(_toast_panel)

	_toast_content = MarginContainer.new()
	_toast_content.add_theme_constant_override("margin_left", 4)
	_toast_content.add_theme_constant_override("margin_right", 4)
	_toast_content.add_theme_constant_override("margin_top", 4)
	_toast_content.add_theme_constant_override("margin_bottom", 4)
	_toast_panel.add_child(_toast_content)


## Voir _assault_progress_panel ci-dessus.
func _build_assault_progress_ui() -> void:
	_assault_progress_panel = GothicPanel.new()
	_assault_progress_panel.visible = false
	_notif_stack.add_child(_assault_progress_panel)

	_assault_progress_list = VBoxContainer.new()
	_assault_progress_list.add_theme_constant_override("separation", 8)
	_assault_progress_panel.add_padded_child(_assault_progress_list, 12)


## Reflète la liste des troupes actuellement EN ROUTE vers un campement (voir
## _process ci-dessous, demandé : "suivre la progression de ces assauts") —
## lues directement depuis les WorldTroop/VillageMarker en direct (contraste
## avec empire_view._init_assault_progress/_push_assault_progress, qui n'a
## aucune scène vivante à lire et simule la progression localement) :
## `troop.progress` est déjà animé frame par frame, pas besoin de la moindre
## extrapolation pour une valeur à jour.
func _refresh_assault_progress() -> void:
	# Bug corrigé (trouvé en testant un autre correctif) : _process tourne
	# déjà pendant les deux frames d'écran de chargement au tout début de
	# _ready() (voir son commentaire), AVANT que _build_assault_progress_ui
	# n'ait eu la moindre chance de créer ce panneau.
	if _assault_progress_panel == null:
		return
	var entries: Array = []
	for village: VillageMarker in _village_troops:
		if village.state != VillageMarker.State.TRAVELING_OUT:
			continue
		var troop: WorldTroop = _village_troops[village]
		if not is_instance_valid(troop):
			continue
		entries.append({
			# Identifiant de rangée (voir Hud.sync_progress_rows, générique :
			# n'importe quelle clé de Dictionary valide convient) : le marqueur
			# lui-même ici plutôt qu'une cellule de grille, que VillageMarker
			# ne connaît pas — contrairement à empire_view (pur Dictionary,
			# où cell_x/cell_y sont la seule identité disponible).
			"cell": village, "village": village.village_name, "race": village.race,
			"progress": troop.progress,
		})
	Hud.sync_progress_rows(_assault_progress_list, _assault_progress_rows, entries)
	_assault_progress_panel.visible = not _assault_progress_rows.is_empty()


## Affiche le résultat d'une bataille (voir Hud.build_battle_toast_card) dans
## l'encart transitoire ci-dessus pendant `duration` secondes. `d` : même
## dictionnaire que celui déjà construit pour le Journal (voir _battle_entry/
## _show_pending_reports) — les deux affichages partagent la même donnée,
## pas seulement le nom du campement comme avant ce correctif (demandé :
## différencier victoire/défaite par l'image, la couleur, le butin/les
## pertes, pas seulement le texte). `_toast_request_id` (incrémenté à chaque
## appel) évite qu'un PREMIER appel encore en attente de son délai n'efface
## un SECOND message affiché entre-temps : seul l'appel le plus récent est
## autorisé à masquer le panneau à l'expiration de SON délai à lui.
func _show_battle_toast(d: Dictionary, duration: float = 6.0) -> void:
	Sfx.play("ui_notify")
	_toast_request_id += 1
	var this_request: int = _toast_request_id
	for c in _toast_content.get_children():
		c.queue_free()
	_toast_content.add_child(Hud.build_battle_toast_card(d))
	_toast_panel.visible = true
	Fx.pop_in(_toast_panel, 0.82, 0.32)
	await get_tree().create_timer(duration).timeout
	if is_instance_valid(_toast_panel) and this_request == _toast_request_id:
		_toast_panel.visible = false


func _build_blood_panel() -> void:
	_blood_panel = GothicPanel.new()
	_blood_panel.anchor_left = 0.0
	_blood_panel.anchor_right = 0.0
	_blood_panel.anchor_top = 0.0
	_blood_panel.anchor_bottom = 1.0
	_blood_panel.offset_left = -Hud.SIDEBAR_EDGE_BLEED
	_blood_panel.offset_right = Hud.QUEST_PANEL_WIDTH - Hud.SIDEBAR_EDGE_BLEED
	_blood_panel.offset_top = Hud.TOP_BAR_HEIGHT + INFO_PANEL_TOP_GAP
	_blood_panel.offset_bottom = -14.0
	_blood_panel.visible = false
	_blood_panel.ornate = true
	_blood_panel.slide_edge = "left"
	_ui.add_child(_blood_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_blood_panel.add_padded_child(box, 34)
	box.add_child(Hud.make_panel_title_row("Sangs", func() -> void: _blood_panel.set_sliding_visible(false)))

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_blood_list = VBoxContainer.new()
	_blood_list.add_theme_constant_override("separation", 8)
	_blood_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_blood_list)


func _toggle_blood_panel() -> void:
	var opening: bool = not _blood_panel.is_sliding_visible()
	_deselect()
	_primary_panel.set_sliding_visible(false)
	_population_panel.visible = false
	_blood_panel.set_sliding_visible(opening)
	if opening:
		_refresh_blood_panel()


func _refresh_blood_panel(yields: Dictionary = {}) -> void:
	if yields.is_empty():
		yields = Hud.total_yields_per_min()
	# Voir Hud._refresh_blood_panel (même correctif, même raisonnement) :
	# Hud.BLOOD_IDS est figé, un refresh ultérieur met juste les rangées déjà
	# construites à jour en place au lieu de tout détruire/recréer.
	if _blood_list.get_child_count() > 0:
		for c in _blood_list.get_children():
			Hud.refresh_resource_list_row(c, yields)
		return
	for id: String in Hud.BLOOD_IDS:
		_blood_list.add_child(Hud.make_resource_list_row(id, yields))


## Panneau des "autres ressources" (matériaux raffinés, lingots, minerais
## précieux/exotiques — voir Hud.SECONDARY_RESOURCE_GROUPS), groupées par
## catégorie avec séparateurs — ouvert depuis le "gros bouton" des
## ressources primaires. Identique à celui de l'Empire (voir
## Hud._build_primary_panel).
func _build_primary_panel() -> void:
	_primary_panel = GothicPanel.new()
	_primary_panel.anchor_left = 0.0
	_primary_panel.anchor_right = 0.0
	_primary_panel.anchor_top = 0.0
	_primary_panel.anchor_bottom = 1.0
	_primary_panel.offset_left = -Hud.SIDEBAR_EDGE_BLEED
	_primary_panel.offset_right = Hud.QUEST_PANEL_WIDTH - Hud.SIDEBAR_EDGE_BLEED
	_primary_panel.offset_top = Hud.TOP_BAR_HEIGHT + INFO_PANEL_TOP_GAP
	_primary_panel.offset_bottom = -14.0
	_primary_panel.visible = false
	_primary_panel.ornate = true
	_primary_panel.slide_edge = "left"
	_ui.add_child(_primary_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_primary_panel.add_padded_child(box, 34)
	box.add_child(Hud.make_panel_title_row("Autres ressources", func() -> void: _primary_panel.set_sliding_visible(false)))
	box.add_child(UiTheme.build_separator())

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_primary_list = VBoxContainer.new()
	_primary_list.add_theme_constant_override("separation", 6)
	_primary_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_primary_list)


func _toggle_primary_panel() -> void:
	var opening: bool = not _primary_panel.is_sliding_visible()
	_deselect()
	_blood_panel.set_sliding_visible(false)
	_population_panel.visible = false
	_primary_panel.set_sliding_visible(opening)
	if opening:
		_refresh_primary_panel()


func _refresh_primary_panel(yields: Dictionary = {}) -> void:
	if yields.is_empty():
		yields = Hud.total_yields_per_min()
	# Voir Hud._refresh_primary_panel (même correctif, même raisonnement).
	if _primary_list.get_child_count() > 0:
		for c in _primary_list.get_children():
			if c.has_meta("resource_id"):
				Hud.refresh_resource_list_row(c, yields)
		return
	var primary_title := Label.new()
	primary_title.text = Loc.t("Ressources primaires")
	primary_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_primary_list.add_child(primary_title)
	for id in Hud.PRIMARY_RESOURCE_IDS:
		_primary_list.add_child(Hud.make_resource_list_row(String(id), yields))
	# Séparateur posé AVANT chaque groupe (plutôt qu'après) : le dernier
	# groupe ne se retrouve plus avec un séparateur affiché dans le vide, sans
	# rien après lui.
	for group: Dictionary in Hud.SECONDARY_RESOURCE_GROUPS:
		_primary_list.add_child(UiTheme.build_separator())
		var title := Label.new()
		title.text = Loc.t(String(group["title"]))
		title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
		_primary_list.add_child(title)
		for id in group["ids"]:
			_primary_list.add_child(Hud.make_resource_list_row(String(id), yields))


## Identique à celui de l'Empire (voir Hud._build_population_panel), même
## emplacement à gauche que les panneaux Sang/Ressources primaires.
func _build_population_panel() -> void:
	_population_panel = GothicPanel.new()
	_population_panel.anchor_left = 0.0
	_population_panel.anchor_right = 0.0
	_population_panel.anchor_top = 0.0
	_population_panel.anchor_bottom = 1.0
	_population_panel.offset_left = -Hud.SIDEBAR_EDGE_BLEED
	_population_panel.offset_right = Hud.QUEST_PANEL_WIDTH - Hud.SIDEBAR_EDGE_BLEED
	_population_panel.offset_top = Hud.TOP_BAR_HEIGHT + INFO_PANEL_TOP_GAP
	_population_panel.offset_bottom = -14.0
	_population_panel.visible = false
	_population_panel.ornate = true
	_population_panel.slide_edge = "left"
	_ui.add_child(_population_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_population_panel.add_padded_child(box, 34)
	box.add_child(Hud.make_panel_title_row("POPULATION", func() -> void: _population_panel.visible = false))

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_population_list = VBoxContainer.new()
	_population_list.add_theme_constant_override("separation", 6)
	_population_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_population_list)


func _toggle_population_panel() -> void:
	var opening: bool = not _population_panel.visible
	_deselect()
	_blood_panel.set_sliding_visible(false)
	_primary_panel.set_sliding_visible(false)
	_population_panel.visible = opening
	if opening:
		_refresh_population_panel()


## Même contenu que Hud._refresh_population_panel — dupliqué plutôt que
## partagé (aucune instance de Hud n'existe sur la Carte du monde), mais basé
## sur les mêmes autoloads (ArmyManager/GameData) donc toujours cohérent avec
## l'Empire.
func _refresh_population_panel() -> void:
	var sig := ""
	for unit_id in ArmyManager.army.keys():
		sig += "a:%s:%d;" % [unit_id, int(ArmyManager.army[unit_id])]
	for unit_id in ArmyManager.deployed_army.keys():
		sig += "d:%s:%d;" % [unit_id, int(ArmyManager.deployed_army[unit_id])]
	for unit_id in ArmyManager.assigned_army.keys():
		sig += "s:%s:%d;" % [unit_id, int(ArmyManager.assigned_army[unit_id])]
	if sig == _population_rendered_signature and _population_list.get_child_count() > 0:
		return
	_population_rendered_signature = sig
	for c in _population_list.get_children():
		c.queue_free()
	if ArmyManager.army.is_empty() and ArmyManager.deployed_army.is_empty() and ArmyManager.assigned_army.is_empty():
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucune unité pour l'instant.")
		_population_list.add_child(empty_label)
		return
	for unit_id in ArmyManager.army.keys():
		var unit_data: UnitData = GameData.get_unit(String(unit_id))
		var name_str: String = Loc.t(unit_data.display_name) if unit_data != null else String(unit_id)
		var icon: String = unit_data.icon_text if unit_data != null else "?"
		var label_text: String = "%s (%s) : %d" % [name_str, icon, int(ArmyManager.army[unit_id])]
		_population_list.add_child(Hud.make_unit_population_row(unit_data, label_text))
	for unit_id in ArmyManager.deployed_army.keys():
		var unit_data: UnitData = GameData.get_unit(String(unit_id))
		var name_str: String = Loc.t(unit_data.display_name) if unit_data != null else String(unit_id)
		var icon: String = unit_data.icon_text if unit_data != null else "?"
		var label_text: String = Loc.t("%s (%s) : %d (en assaut)") % [name_str, icon, int(ArmyManager.deployed_army[unit_id])]
		_population_list.add_child(Hud.make_unit_population_row(unit_data, label_text, true))
	for unit_id in ArmyManager.assigned_army.keys():
		var unit_data: UnitData = GameData.get_unit(String(unit_id))
		var name_str: String = Loc.t(unit_data.display_name) if unit_data != null else String(unit_id)
		var icon: String = unit_data.icon_text if unit_data != null else "?"
		var label_text: String = Loc.t("%s (%s) : %d (serviteur)") % [name_str, icon, int(ArmyManager.assigned_army[unit_id])]
		_population_list.add_child(Hud.make_unit_population_row(unit_data, label_text, true))


func _build_log_panel() -> void:
	_log_panel = GothicPanel.new()
	_log_panel.anchor_left = 1.0
	_log_panel.anchor_right = 1.0
	_log_panel.anchor_top = 0.0
	_log_panel.anchor_bottom = 1.0
	_log_panel.offset_left = -LOG_PANEL_WIDTH + Hud.SIDEBAR_EDGE_BLEED
	_log_panel.offset_right = Hud.SIDEBAR_EDGE_BLEED
	_log_panel.offset_top = Hud.TOP_BAR_HEIGHT + INFO_PANEL_TOP_GAP
	_log_panel.offset_bottom = -14.0
	_log_panel.visible = false
	_log_panel.ornate = true
	_log_panel.slide_edge = "right"
	_ui.add_child(_log_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_log_panel.add_padded_child(box, 34)

	box.add_child(Hud.make_panel_title_row("Journal des événements", func() -> void: _log_panel.visible = false))
	box.add_child(UiTheme.build_separator())

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_log_list = VBoxContainer.new()
	_log_list.add_theme_constant_override("separation", 6)
	_log_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_log_list)


func _toggle_log_panel() -> void:
	var opening: bool = not _log_panel.visible
	_log_panel.visible = opening
	if opening:
		_refresh_log_panel()


func _refresh_log_panel() -> void:
	for c in _log_list.get_children():
		c.queue_free()
	if _event_log.is_empty():
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucun événement pour l'instant.")
		empty_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		_log_list.add_child(empty_label)
		return
	# Ligne dorée fine (voir UiTheme.build_gold_line_separator, déjà utilisée
	# pour séparer deux sections À L'INTÉRIEUR d'un cadre) entre chaque
	# entrée — demandé. Insérée AVANT chaque entrée sauf la première, pas
	# après chacune, pour ne jamais en laisser une flotter seule après le
	# dernier événement.
	for i in range(_event_log.size()):
		if i > 0:
			_log_list.add_child(UiTheme.build_gold_line_separator())
		_log_list.add_child(_build_log_entry(_event_log[i]))


## Cadre doré animé (pulsation) marquant une case "Unités présentes"
## sélectionnée pour un rappel — un Tween qui boucle sur la couleur de
## bordure d'un StyleBoxFlat dédié à CE bouton (jamais partagé entre cases,
## sinon les tweens de plusieurs sélections se marcheraient dessus).
## Bug corrigé (sélection de rappel devenue invisible, signalée) : ce
## surlignage reposait sur une StyleBox de bouton ("normal"/"hover"/
## "pressed") — invisible depuis que Hud.add_centered_unit_portrait force
## `slot.flat = true` sur ces cases (pour régler le décalage double-cadre
## du portrait, voir son historique), qui supprime justement le dessin de
## ces StyleBox. Remplacé par un Panel séparé, superposé PAR-DESSUS le
## portrait (bordure dorée pulsante, centre transparent) plutôt qu'un fond
## de bouton — indépendant de `flat`, donc jamais affecté par ce réglage.
func _apply_selection_style(slot: Button, selected: bool) -> void:
	# get_meta(name, default) lève quand même une erreur (au lieu de
	# renvoyer default) si la clé n'existe pas encore sur cette version du
	# moteur — has_meta() d'abord plutôt que de se fier au défaut.
	var existing_tween: Variant = slot.get_meta("selection_tween") if slot.has_meta("selection_tween") else null
	if existing_tween != null and is_instance_valid(existing_tween):
		existing_tween.kill()
	var highlight: Control = slot.get_meta("selection_highlight") if slot.has_meta("selection_highlight") else null
	if not selected:
		if highlight != null and is_instance_valid(highlight):
			highlight.visible = false
		return
	if highlight == null or not is_instance_valid(highlight):
		highlight = Panel.new()
		highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
		highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(highlight)
		slot.set_meta("selection_highlight", highlight)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_border_width_all(3)
	sb.border_color = UiTheme.COL_GOLD
	sb.set_corner_radius_all(4)
	highlight.add_theme_stylebox_override("panel", sb)
	highlight.visible = true
	var tween := slot.create_tween().set_loops()
	tween.tween_property(sb, "border_color", Color(1.0, 0.95, 0.6, 1.0), 0.5).set_trans(Tween.TRANS_SINE)
	tween.tween_property(sb, "border_color", UiTheme.COL_GOLD, 0.5).set_trans(Tween.TRANS_SINE)
	slot.set_meta("selection_tween", tween)



## Reconstruit à la fois "Unités présentes" (_node_slots_row, sélectionnable
## pour un rappel partiel — voir _on_recall_pressed) et le panier "Unités
## envoyées" (_node_pending_row, voir ResourceNode.pending_units) : deux
## rangées bien séparées plutôt qu'une liste mélangeant les deux, pour que
## le joueur voie toujours ce qui contribue réellement à la récolte
## (présentes) et ce qui n'y contribue pas encore (envoyées/en chemin).
func _rebuild_node_slots(node: ResourceNode) -> void:
	for c in _node_slots_row.get_children():
		c.queue_free()
	for c in _node_pending_row.get_children():
		c.queue_free()

	var can_select: bool = node.state == ResourceNode.State.PRESENT
	_node_slots_label.text = Loc.t("Unités présentes :") if not node.assigned_units.is_empty() else Loc.t("Unités présentes : aucune")
	for i in range(node.assigned_units.size()):
		var unit_id: String = node.assigned_units[i]
		var unit_data: UnitData = GameData.get_unit(unit_id)
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(40, 40)
		slot.toggle_mode = true
		Hud.add_centered_unit_portrait(slot, unit_data, 32.0)
		slot.tooltip_text = Loc.t(unit_data.display_name) if unit_data != null else unit_id
		slot.disabled = not can_select
		var idx := i
		var is_selected: bool = _node_recall_selection.has(idx)
		slot.button_pressed = is_selected
		_apply_selection_style(slot, is_selected)
		if can_select:
			slot.toggled.connect(func(pressed: bool) -> void:
				if pressed:
					_node_recall_selection[idx] = true
				else:
					_node_recall_selection.erase(idx)
				_apply_selection_style(slot, pressed)
				_refresh_info_panel()
			)
		_node_slots_row.add_child(slot)

	# "En préparation" : panier pas encore dépêché (STAGED, ou PRESENT avec
	# un renfort en attente) — éditable, "+" pour compléter. "Envoyées"/
	# "rappelées" : déjà en chemin (TRAVELING_OUT/BACK) — affichage seul.
	var composing: bool = node.state == ResourceNode.State.STAGED or (node.state == ResourceNode.State.PRESENT and not node.pending_units.is_empty())
	# Gisement verrouillé (technologie manquante, voir ResourceNodeData.
	# required_tech/ResourceNode.gathering_block_reason) : message
	# d'avertissement explicite en rouge à la place de "Unités à envoyer :",
	# plutôt qu'une case "+" muette qui aurait refusé silencieusement toute
	# assignation sans que le joueur comprenne pourquoi.
	var block_reason: String = node.gathering_block_reason()
	match node.state:
		ResourceNode.State.TRAVELING_OUT:
			_node_pending_label.text = Loc.t("Unités en route :")
			_node_pending_label.remove_theme_color_override("font_color")
		ResourceNode.State.TRAVELING_BACK:
			_node_pending_label.text = Loc.t("Unités rappelées :")
			_node_pending_label.remove_theme_color_override("font_color")
		_:
			if block_reason != "":
				_node_pending_label.text = block_reason
				_node_pending_label.add_theme_color_override("font_color", Color(0.9, 0.3, 0.25))
			else:
				_node_pending_label.text = Loc.t("Unités à envoyer :")
				_node_pending_label.remove_theme_color_override("font_color")
	# Bug corrigé (signalé : "le titre troupes en route n'apparaît pas, et
	# lors du rappel, le titre n'apparaît pas non plus") : ni `composing`
	# (STAGED, ou PRESENT avec un renfort en attente) ni can_assign()
	# (toujours faux tant qu'une troupe est déjà en chemin) ne couvraient
	# TRAVELING_OUT/TRAVELING_BACK — le libellé restait donc masqué pile
	# pendant les deux seuls états où ce match ci-dessus lui donne un texte
	# ("Unités en route :"/"Unités rappelées :"), alors que la rangée de
	# portraits juste en dessous, elle, restait bien visible.
	var traveling: bool = node.state == ResourceNode.State.TRAVELING_OUT or node.state == ResourceNode.State.TRAVELING_BACK
	_node_pending_label.visible = (traveling or block_reason != "") and _node_pending_label.text != ""
	_node_pending_row.visible = traveling
	for i in range(node.pending_units.size()):
		var unit_id: String = node.pending_units[i]
		var unit_data: UnitData = GameData.get_unit(unit_id)
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(40, 40)
		Hud.add_centered_unit_portrait(slot, unit_data, 32.0)
		slot.tooltip_text = Loc.t(unit_data.display_name) if unit_data != null else unit_id
		if composing:
			var idx := i
			slot.pressed.connect(func() -> void:
				node.unassign_pending(idx)
				_refresh_info_panel()
			)
		else:
			slot.disabled = true
		_node_pending_row.add_child(slot)
	_rebuild_node_composition(node, composing, block_reason)


## Même présentation et mêmes boutons +/- que la troupe d'assaut, mais le
## panier réel du gisement reste ResourceNode.pending_units : son API garde
## les vérifications de technologie, capacité et types d'unité autorisés.
func _rebuild_node_composition(node: ResourceNode, composing: bool, block_reason: String) -> void:
	for child in _node_unit_rows.get_children():
		child.queue_free()
	var show_composer: bool = block_reason == "" and (node.can_assign() or composing)
	_node_compose_label.visible = show_composer
	_node_unit_rows.visible = show_composer
	if not show_composer:
		return
	var limit: int = maxi(0, ResourceNode.MAX_SERVANTS - node.assigned_units.size())
	_node_compose_label.text = Loc.t("Composez votre troupe : (%d/%d unités)") % [node.pending_units.size(), limit]
	var eligible: Array[String] = eligible_gather_units(node)
	for unit_id in eligible:
		var available: int = int(ArmyManager.army.get(unit_id, 0))
		var selected: int = node.pending_units.count(unit_id)
		var unit_data: UnitData = GameData.get_unit(String(unit_id))
		var label_text: String = "%s (%s)" % [Loc.t(unit_data.display_name) if unit_data != null else String(unit_id), unit_data.icon_text if unit_data != null else "?"]
		var row: HBoxContainer = Hud.make_unit_population_row(unit_data, label_text)
		row.add_theme_constant_override("separation", 6)
		_node_unit_rows.add_child(row)
		var count_label := Label.new()
		count_label.text = "%d/%d" % [selected, selected + available]
		count_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		row.add_child(count_label)
		if selected > 0:
			var minus_btn := Button.new()
			Hud.set_button_icon(minus_btn, Hud.ICON_MINUS, 22.0)
			minus_btn.custom_minimum_size = Vector2(28, 0)
			minus_btn.pressed.connect(func() -> void:
				var index: int = node.pending_units.rfind(String(unit_id))
				if index >= 0:
					node.unassign_pending(index)
					_refresh_info_panel()
			)
			row.add_child(minus_btn)
		if available > 0 and node.can_assign():
			var plus_btn := Button.new()
			Hud.set_button_icon(plus_btn, Hud.ICON_PLUS, 22.0)
			plus_btn.custom_minimum_size = Vector2(28, 0)
			plus_btn.pressed.connect(func() -> void:
				if node.assign_unit(String(unit_id)):
					_refresh_info_panel()
			)
			row.add_child(plus_btn)
	if eligible.is_empty():
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucune unité disponible ne peut exploiter ce gisement.")
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		_node_unit_rows.add_child(empty_label)


## Seuls les types possédés et utilisables ici figurent dans le composeur.
## Les unités déjà sélectionnées restent visibles pour pouvoir les retirer,
## même si le stock disponible est désormais à zéro.
static func eligible_gather_units(node: ResourceNode) -> Array[String]:
	var candidates: Dictionary = {}
	for unit_id in ArmyManager.army:
		candidates[String(unit_id)] = true
	for unit_id in node.pending_units:
		candidates[String(unit_id)] = true
	var result: Array[String] = []
	for unit_id in candidates:
		if node.can_assign_unit_type(String(unit_id)) and (int(ArmyManager.army.get(unit_id, 0)) > 0 or node.pending_units.has(String(unit_id))):
			result.append(String(unit_id))
	return result


func _refresh_top_bar() -> void:
	_blood_button.text = "%d/%d" % [int(ResourceManager.get_amount("blood")), ResourceManager.get_cap("blood")]
	var yields := Hud.total_yields_per_min()
	var blood_rate: float = float(yields.get("blood", 0.0))
	_blood_rate_label.text = "(+%.0f/min)" % blood_rate if blood_rate > 0.0 else ""
	for id in _primary_labels.keys():
		var lbl: Label = _primary_labels[id]
		lbl.text = "%d/%d" % [int(ResourceManager.get_amount(String(id))), ResourceManager.get_cap(String(id))]
	_population_button.text = "%d/%d" % [ArmyManager.housing_used(), ArmyManager.housing_cap]
	if ArmyManager.mood < 0.99:
		_population_button.add_theme_color_override("font_color", UiTheme.COL_ACCENT_HOVER)
	else:
		_population_button.remove_theme_color_override("font_color")
	_mood_smiley.set_mood(ArmyManager.mood)
	_day_night_clock.set_time(TimeManager.hour, TimeManager.is_night())
	if _blood_panel != null and _blood_panel.is_sliding_visible():
		_refresh_blood_panel(yields)
	if _primary_panel != null and _primary_panel.is_sliding_visible():
		_refresh_primary_panel(yields)
	if _population_panel != null and _population_panel.visible:
		_refresh_population_panel()


## Voir l'appelant (minuteur dédié dans _ready) — ajouté suite à l'audit UI :
## aucun indicateur de progression d'exploration n'existait auparavant.
func _refresh_exploration_label() -> void:
	if _exploration_label == null or fog == null:
		return
	_exploration_label.text = Loc.t("Exploré : %d%%") % int(round(fog.revealed_ratio() * 100.0))


func _select_node(node: ResourceNode) -> void:
	# Voir cancel_unsent_composition : un panier composé mais jamais envoyé
	# sur le gisement qu'on quitte ne doit pas rester engagé.
	if _selected_node != null and is_instance_valid(_selected_node) and _selected_node != node:
		_selected_node.cancel_unsent_composition()
	_selected_village = null
	_selected_node = node
	# Une sélection de rappel appartient à UN gisement précis (de simples
	# index dans son assigned_units) : la vider ici évite qu'elle ne
	# s'applique par erreur à un autre gisement sélectionné ensuite (voir
	# _on_recall_pressed) — sans quoi les mêmes index pourraient rappeler
	# les mauvaises unités.
	_node_recall_selection.clear()
	_blood_panel.set_sliding_visible(false)
	_primary_panel.set_sliding_visible(false)
	_population_panel.visible = false
	_info_panel.visible = true
	_refresh_info_panel()


func _select_village(marker: VillageMarker) -> void:
	if _selected_node != null and is_instance_valid(_selected_node):
		_selected_node.cancel_unsent_composition()
	_selected_node = null
	_node_recall_selection.clear()
	_selected_village = marker
	_assault_selection.clear()
	_blood_panel.set_sliding_visible(false)
	_primary_panel.set_sliding_visible(false)
	_population_panel.visible = false
	_info_panel.visible = true
	_refresh_info_panel()


func _deselect() -> void:
	if _selected_node != null and is_instance_valid(_selected_node):
		_selected_node.cancel_unsent_composition()
	_selected_node = null
	_selected_village = null
	_node_recall_selection.clear()
	_info_panel.visible = false


func _refresh_info_panel() -> void:
	if _selected_node != null and is_instance_valid(_selected_node):
		_refresh_node_panel(_selected_node)
	elif _selected_village != null and is_instance_valid(_selected_village):
		_refresh_village_panel(_selected_village)
	else:
		_info_panel.visible = false


func _refresh_node_panel(node: ResourceNode) -> void:
	# Pas de portrait fourni pour un gisement (contrairement à un campement,
	# voir _refresh_village_panel) — le cadre reste masqué.
	_village_portrait_frame.visible = false
	# Identifiant entre parenthèses (ex. "(C)") retiré (demandé) : le nom du
	# gisement seul suffit, pas besoin d'un code lettre en plus.
	_info_title.text = Hud.vampiric_title_bbcode("%s — Nv.%d" % [Loc.t(node.data.display_name), node.level])
	_info_desc.text = Loc.t(node.data.description)
	_info_resources.text = Loc.t("Ressources collectables : %s") % Hud.resource_display_name(node.data.resource_id)
	# Taux de récolte actuel affiché ici aussi (pas seulement sur la
	# mini-étiquette flottante au-dessus du gisement, voir
	# ResourceNode._refresh_reserve_label) : recalculé à partir du nombre
	# RÉEL de serviteurs présents (voir ResourceNode._current_rate_per_min),
	# donc à 0/min tant que personne n'est encore arrivé.
	var rate_suffix: String = ""
	if not node.assigned_units.is_empty():
		rate_suffix = " (%.0f/min)" % node._current_rate_per_min()
	_info_status.text = Loc.t("Réserve : %d/%d — %s%s") % [int(node.remaining), int(node.max_amount()), _node_state_text(node), rate_suffix]
	_info_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_village_power_badge.visible = false
	_node_info_card.visible = true
	_node_slots_label.visible = true
	_node_slots_row.visible = true
	_node_pending_row.visible = true
	_rebuild_node_slots(node)
	_village_action_card.visible = false
	_village_compose_label.visible = false
	_village_unit_rows.visible = false
	_village_stats_row.visible = false
	_village_combat_bars.visible = false
	for c in _village_unit_rows.get_children():
		c.queue_free()
	_send_btn.visible = node.can_send()
	# Rappeler s'affiche soit qu'au moins une unité "présente" est
	# sélectionnée (voir _rebuild_node_slots/_on_recall_pressed), soit qu'un
	# renfort est encore en route (jamais arrivé, voir
	# ResourceNode.can_recall_outbound) — auquel cas tout le panier en
	# transit rebrousse chemin d'un coup, sans sélection à faire.
	_recall_btn.visible = (node.can_recall() and not _node_recall_selection.is_empty()) or node.can_recall_outbound()
	_attack_btn.visible = false
	_actions_separator.visible = _send_btn.visible or _recall_btn.visible or _attack_btn.visible
	Hud.collapse_separators(_info_content_box)


func _node_state_text(node: ResourceNode) -> String:
	match node.state:
		ResourceNode.State.STAGED:
			return Loc.t("troupe en attente de départ")
		ResourceNode.State.TRAVELING_OUT:
			return Loc.t("troupe en route")
		ResourceNode.State.PRESENT:
			return Loc.t("troupe présente — récolte en cours")
		ResourceNode.State.TRAVELING_BACK:
			return Loc.t("troupe en chemin vers l'Empire")
		_:
			return Loc.t("aucune troupe assignée")


func _on_send_troop_pressed() -> void:
	Sfx.play("troop_send")
	if _selected_node == null or not is_instance_valid(_selected_node):
		return
	var node: ResourceNode = _selected_node
	if not node.can_send():
		return
	node.begin_travel_out()
	var troop: WorldTroop = _spawn_troop(_empire_anchor, node.position, 0.0)
	_node_troops[node] = troop
	troop.arrived.connect(_on_troop_arrived.bind(node, true))
	troop.clicked.connect(func(_t: WorldTroop) -> void: _select_node(node))
	_refresh_info_panel()
	# Ajouté (signalé à l'audit UI) : seul le RAPPEL d'une troupe de gisement
	# était journalisé (voir _on_recall_pressed ci-dessous), jamais son envoi
	# initial — l'action la plus répétée de cette scène ne laissait donc
	# aucune trace dans le Journal.
	_log_event(Loc.t("Troupe envoyée vers : %s") % Loc.t(node.data.display_name), -1.0, "info", node.data.resource_id)
	# Étape 4 du tutoriel (voir DialogueDatabase.dlg_send_gather_intro) :
	# aucune fenêtre de dialogue ici (la Carte du monde n'en a pas), donc
	# juste enregistrée — le dialogue de suite (étape 5) ne s'affichera
	# qu'au prochain retour dans l'Empire (voir
	# empire_view._check_pending_tutorial_dialogue).
	if not QuestManager.is_completed("quest_send_gather"):
		QuestManager.complete("quest_send_gather")
		QuestManager.set_flag("send_gather_done")
		QuestManager.queue_tutorial_dialogue("dlg_send_scout_intro", "quest_send_scout")
		_log_event(Loc.t("Quête accomplie : Au-delà des murs"), -1.0, "gold")


## Rappel générique : agit sur le gisement OU le village actuellement
## sélectionné, selon lequel des deux est valide (jamais les deux à la
## fois — voir _select_node/_select_village).
func _on_recall_pressed() -> void:
	Sfx.play("troop_recall")
	if _selected_node != null and is_instance_valid(_selected_node):
		var node: ResourceNode = _selected_node
		if node.can_recall_outbound():
			# Renfort encore en route vers le gisement (jamais arrivé) :
			# fait rebrousser chemin au drapeau DÉJÀ en route plutôt que
			# d'en spawn un second — même correctif que pour un assaut de
			# village (voir WorldTroop.reverse plus bas).
			node.begin_recall_outbound()
			var out_troop: WorldTroop = _node_troops.get(node)
			if out_troop != null and is_instance_valid(out_troop):
				# Détache TOUTES les connexions existantes sur "arrived" plutôt
				# que disconnect(bind(node, true)) : si ce Callable précis ne
				# correspondait plus EXACTEMENT à celui utilisé lors de la
				# connexion d'origine (ex. après un rechargement de la carte),
				# le disconnect échouait silencieusement et l'ANCIEN
				# gestionnaire ("outbound=true", qui marque les unités comme
				# arrivées SUR le gisement) restait branché en même temps que
				# le nouveau ("outbound=false", retour) — les deux se
				# déclenchaient alors ensemble à l'arrivée, laissant l'unité
				# rappelée réapparaître comme "présente" sur place (signalé).
				for conn in out_troop.arrived.get_connections():
					out_troop.arrived.disconnect(conn["callable"])
				# Le nouveau gestionnaire DOIT être connecté AVANT reverse() (et
				# non après) : un drapeau qui n'avait pas encore bougé (bloqué en
				# plein jour) émet "arrived" dès reverse()/setup() elles-mêmes
				# (voir WorldTroop.setup) — connecté seulement après, ce signal
				# partirait dans le vide et la troupe resterait coincée.
				out_troop.arrived.connect(_on_troop_arrived.bind(node, false))
				out_troop.reverse()
			else:
				out_troop = _spawn_troop(node.position, _empire_anchor, 0.0)
				_node_troops[node] = out_troop
				out_troop.arrived.connect(_on_troop_arrived.bind(node, false))
				out_troop.clicked.connect(func(_t: WorldTroop) -> void: _select_node(node))
			_log_event(Loc.t("Rappel en cours de route : %s") % Loc.t(node.data.display_name), -1.0, "dim", node.data.resource_id)
			_refresh_info_panel()
			return
		var indices: Array = _node_recall_selection.keys()
		if not node.recall_selected(indices):
			return
		_node_recall_selection.clear()
		_log_event(Loc.t("Retrait : %s") % Loc.t(node.data.display_name), -1.0, "dim", node.data.resource_id)
		var troop: WorldTroop = _spawn_troop(node.position, _empire_anchor, 0.0)
		_node_troops[node] = troop
		troop.arrived.connect(_on_troop_arrived.bind(node, false))
		troop.clicked.connect(func(_t: WorldTroop) -> void: _select_node(node))
		_refresh_info_panel()
	elif _selected_village != null and is_instance_valid(_selected_village):
		var v: VillageMarker = _selected_village
		if not v.can_recall():
			return
		v.begin_travel_back()
		# Fait rebrousser chemin au drapeau DÉJÀ en route plutôt que d'en
		# spawn un second (voir WorldTroop.reverse) : l'ancien code faisait
		# apparaître un nouveau drapeau de retour tout en laissant l'ancien
		# poursuivre son trajet aller — il arrivait quand même à destination
		# et déclenchait le combat malgré le rappel. Un seul drapeau par
		# village désormais, qui rebrousse chemin depuis sa position réelle.
		var troop: WorldTroop = _village_troops.get(v)
		if troop != null and is_instance_valid(troop):
			# Voir le commentaire équivalent ci-dessus (rappel d'un gisement) :
			# détache TOUTES les connexions existantes (pas juste bind(v, true),
			# qui pouvait ne plus correspondre EXACTEMENT et laisser l'ancien
			# gestionnaire branché en même temps que le nouveau) et connecte le
			# nouveau gestionnaire AVANT reverse(), pas après — reverse()/setup()
			# peuvent émettre "arrived" elles-mêmes si le drapeau n'avait pas
			# encore bougé.
			for conn in troop.arrived.get_connections():
				troop.arrived.disconnect(conn["callable"])
			troop.arrived.connect(_on_village_troop_arrived.bind(v, false))
			troop.reverse()
		else:
			troop = _spawn_troop(v.position, _empire_anchor, 0.0)
			_village_troops[v] = troop
			troop.arrived.connect(_on_village_troop_arrived.bind(v, false))
			troop.clicked.connect(func(_t: WorldTroop) -> void: _select_village(v))
		_refresh_info_panel()




func _format_cooldown(v: VillageMarker) -> String:
	var remaining: float = maxf(0.0, v.cooldown_end_unix - Time.get_unix_time_from_system())
	var secs: int = int(ceil(remaining))
	return "%d:%02d" % [secs / 60, secs % 60]


## Ajouté suite à l'audit UI : ni le trajet (aller/retour) ni le combat d'un
## campement n'affichaient la moindre estimation de temps restant,
## contrairement au cooldown d'un campement vaincu (voir _format_cooldown
## ci-dessus) ou à la barre de progression de l'alerte de raid. Même formule
## que _catch_up_village_troop pour le temps de trajet restant.
func _format_travel_eta(v: VillageMarker) -> String:
	var troop: WorldTroop = _village_troops.get(v)
	if troop == null or not is_instance_valid(troop) or troop.total_distance <= 0.001:
		return "?:??"
	var seconds_left: float = ((1.0 - troop.progress) * troop.total_distance) / WorldTroop.SPEED
	return "%d:%02d" % [int(ceil(seconds_left)) / 60, int(ceil(seconds_left)) % 60]



## Remplace l'ancien texte "Défenses faibles/modérées/redoutables." (demandé)
## par une valeur de puissance unique, DIRECTEMENT comparable à celle de la
## troupe du joueur (voir _selection_stats/_refresh_village_stats_row, MÊME
## formule via VillageMarker.power_for) — d'un coup d'œil le joueur voit s'il
## est plus fort ou plus faible que ce campement. Affichée dans
## _village_power_badge (voir _build_ui), PAS dans _info_status comme lors du
## premier jet (signalé, lisibilité) — ne s'applique qu'aux campements
## reconnus (v.scouted), un campement inconnu n'affiche toujours que
## "Défenses inconnues." dans _info_status, badge masqué.
func _refresh_village_power_badge(v: VillageMarker) -> void:
	_village_power_label.text = "%.0f" % v.power_score()
	_village_power_badge.visible = true


func _village_description(race_id: String) -> String:
	match race_id:
		"orc":
			return Loc.t("Un village orc. Un assaut victorieux rapportera du Sang d'Orc et de la Poussière d'Ossements.")
		"elf":
			return Loc.t("Une enclave elfique. Un assaut victorieux rapportera du Sang d'Elfe et du Bois.")
		"saurien":
			return Loc.t("Un campement saurien tapi dans les marais. Un assaut victorieux rapportera du Bois et de la Pierre.")
		"mort_vivant":
			return Loc.t("Un campement de morts-vivants erratiques, sans sang à donner. Un assaut victorieux rapportera une grande quantité d'Os.")
		"nain":
			return Loc.t("Une forge naine fortifiée. Un assaut victorieux rapportera du Cuivre et du Fer.")
		"loup_garou":
			return Loc.t("Une tanière de Loups-Garous. Un assaut victorieux rapportera du Sang de Loup-Garou et du Fer.")
		"sorciere":
			return Loc.t("Un cercle de Sorcières. Un assaut victorieux rapportera du Sang de Sorcière et de l'Argent.")
		"demon":
			return Loc.t("Le repaire d'un Démon — le campement le plus redoutable du Dominion. Un assaut victorieux rapportera du Sang de Démon et de l'Obsidienne.")
		_:
			return Loc.t("Un village humain. Un assaut victorieux rapportera du Sang et quelques Thralls.")


## Dossier des portraits carrés 1:1 fournis pour chaque race de campement
## (voir pour_claude/profils) — un fichier par clé de VILLAGE_RACES,
## résolutions sources variables mais toujours affichées à la même taille
## ici (STRETCH_KEEP_ASPECT_COVERED, comme les portraits d'unité — voir
## Hud.make_unit_portrait). Cadre à la couleur PROPRE à la race
## (VILLAGE_RACES[race]["color"], déjà utilisée pour teinter le marqueur sur
## la carte) plutôt que doré : seules les unités DU JOUEUR ont un cadre doré
## (voir Hud.make_unit_portrait) — un campement ennemi n'en est pas une.
const CAMP_PORTRAIT_DIR := "res://assets/images/villages/"


func _refresh_camp_portrait(race_id: String) -> void:
	var path: String = CAMP_PORTRAIT_DIR + race_id + ".png"
	if not ResourceLoader.exists(path):
		_village_portrait_frame.visible = false
		return
	var race_info: Dictionary = VILLAGE_RACES.get(race_id, VILLAGE_RACES["human"])
	_village_portrait_frame.add_theme_stylebox_override("panel", UiTheme.framed_portrait_stylebox(race_info["color"], 3))
	_village_portrait.texture = load(path)
	_village_portrait_frame.visible = true


## Calcule Attaque totale (dégâts/s cumulés) et PV totaux pour une
## composition de troupe donnée — utilisé aussi bien pour la sélection en
## cours (avant de lancer l'assaut) que pour une troupe déjà engagée
## (VillageMarker.assigned_units).
func _selection_stats(units: Dictionary) -> Dictionary:
	var total_hp := 0.0
	var total_dps := 0.0
	var total_def := 0
	for unit_id in units:
		var d: UnitData = GameData.get_unit(String(unit_id))
		if d == null:
			continue
		var count: int = int(units[unit_id])
		total_hp += float(d.hp) * count
		total_def += d.defense * count
		if d.attack_interval > 0.0:
			total_dps += (float(d.damage) / d.attack_interval) * count * TechManager.troop_damage_multiplier()
	# Puissance (demandé) : même formule que VillageMarker.power_for (moyenne
	# géométrique PV/dégâts-s) pour qu'un coup d'œil suffise à comparer troupe
	# et campement. Les dégâts/s utilisés ici incluent le bonus nocturne
	# (TimeManager.night_multiplier — seul l'ASSAUT du joueur en profite, pas
	# la défense d'un campement, voir village_marker.gd) : la puissance
	# affichée reflète donc la force RÉELLE de la troupe à l'instant présent,
	# pas seulement sa fiche de statistiques de base.
	var power: float = sqrt(total_hp * total_dps * TimeManager.night_multiplier())
	return {"hp": total_hp, "dps": total_dps, "def": total_def, "power": power}


## Remplace l'ancien Label "Attaque totale : X/s | PV totaux : Y" par 3
## icônes épée/bouclier/cœur (voir Hud.make_stat_pair), cohérentes avec
## l'affichage par unité juste au-dessus (_rebuild_assault_selection_rows /
## _rebuild_assigned_units_readonly) plutôt qu'un texte à part.
func _refresh_village_stats_row(stats: Dictionary) -> void:
	for c in _village_stats_row.get_children():
		c.queue_free()
	_village_stats_row.add_child(Hud.make_stat_pair(Hud.StatIconScript.Kind.POWER, "%.0f" % stats["power"]))
	_village_stats_row.add_child(Hud.make_stat_pair(Hud.StatIconScript.Kind.SWORD, Loc.t("%.0f totale") % stats["dps"]))
	_village_stats_row.add_child(Hud.make_stat_pair(Hud.StatIconScript.Kind.SHIELD, Loc.t("%d totale") % stats["def"]))
	_village_stats_row.add_child(Hud.make_stat_pair(Hud.StatIconScript.Kind.HEART, Loc.t("%.0f totale") % stats["hp"]))


func _refresh_village_panel(v: VillageMarker) -> void:
	# Nom, niveau, race (donc type de butin) et difficulté restent masqués
	# tant qu'aucune troupe n'a atteint ce campement (voir VillageMarker.
	# scouted) — un texte générique à la place, jusqu'à ce qu'un éclaireur
	# (même un simple Thrall) y arrive. Ne s'applique qu'aux campements : les
	# gisements de ressources (_refresh_node_panel) restent toujours visibles.
	if v.scouted:
		_info_title.text = Hud.vampiric_title_bbcode("%s — Nv.%d" % [v.village_name, v.level])
		_info_desc.text = _village_description(v.race)
		var loot_names: Array[String] = []
		for resource_id in v.loot_resources:
			loot_names.append(Hud.resource_display_name(String(resource_id)))
		_info_resources.text = Loc.t("Ressources collectables : %s") % ", ".join(loot_names)
		# _info_status ne porte plus la puissance (voir _refresh_village_power_badge,
		# badge à part sous le titre) : plus rien à afficher ici pour un
		# campement reconnu au repos, voir le state IDLE plus bas pour les
		# rares cas où cette ligne redevient utile (combat/trajet).
		_info_status.text = ""
		_refresh_village_power_badge(v)
		_refresh_camp_portrait(v.race)
	else:
		_info_title.text = Hud.vampiric_title_bbcode(Loc.t("Campement non identifié"))
		_info_desc.text = Loc.t("Envoyez une troupe (même un simple éclaireur) pour reconnaître ce lieu.")
		_info_resources.text = Loc.t("Ressources collectables : ???")
		_info_status.text = Loc.t("Défenses inconnues.")
		_village_power_badge.visible = false
		# Le portrait révélerait la race avant même qu'un éclaireur n'ait
		# atteint le campement (voir le commentaire ci-dessus sur `scouted`)
		# — masqué tant que l'identité elle-même l'est.
		_village_portrait_frame.visible = false
	_node_info_card.visible = false
	_node_slots_label.visible = false
	_node_slots_row.visible = false
	for c in _node_slots_row.get_children():
		c.queue_free()
	# Bug corrigé : _node_pending_row/_node_pending_label (panier "Unités
	# envoyées" d'un gisement, voir _rebuild_node_slots) n'étaient jamais
	# masqués ici — une case "+" laissée d'un gisement précédemment
	# consulté restait visible (et cliquable, liée à CE gisement-là) dans
	# le panneau d'un campement, sans le moindre rapport avec lui.
	_node_pending_label.visible = false
	_node_pending_row.visible = false
	for c in _node_pending_row.get_children():
		c.queue_free()
	_send_btn.visible = false

	for c in _village_unit_rows.get_children():
		c.queue_free()

	match v.state:
		VillageMarker.State.IDLE:
			if v.is_on_cooldown():
				# Campement vaincu récemment : grisé sur la carte, aucune
				# composition de troupe possible tant qu'il n'a pas repris
				# des forces (voir VillageMarker.DEFEAT_COOLDOWN_SECONDS).
				_village_action_card.visible = true
				_village_compose_label.visible = true
				_village_compose_label.text = Loc.t("Campement défait — se relève dans %s") % _format_cooldown(v)
				_village_unit_rows.visible = false
				_village_stats_row.visible = false
				_village_combat_bars.visible = false
				_recall_btn.visible = false
				_attack_btn.visible = false
			elif v is DemonKingMarker and not v.can_configure_assault():
				# Bug corrigé (signalé à l'audit) : sans ce cas à part, le
				# panneau proposait normalement de composer une troupe, mais
				# "Lancer l'assaut" échouait ensuite en silence (voir
				# DemonKingMarker.can_configure_assault/_on_launch_assault_
				# pressed) tant que le dialogue de confrontation finale
				# (DialogueDatabase.dlg_demon_king_confrontation, Âge des
				# Reliques Primordiales) n'était pas terminé — aucune
				# indication de la raison n'était donnée au joueur.
				_village_action_card.visible = true
				_village_compose_label.visible = true
				_village_compose_label.text = Loc.t("Un présage doit d'abord s'accomplir avant que l'assaut ne soit possible.")
				_village_unit_rows.visible = false
				_village_stats_row.visible = false
				_village_combat_bars.visible = false
				_recall_btn.visible = false
				_attack_btn.visible = false
			else:
				_village_action_card.visible = true
				_village_compose_label.visible = true
				var total_selected_preview := 0
				for c in _assault_selection.values():
					total_selected_preview += int(c)
				_village_compose_label.text = Loc.t("Composez votre troupe : (%d/%d unités)") % [total_selected_preview, _max_assault_units()]
				_village_unit_rows.visible = true
				_rebuild_assault_selection_rows()
				var stats: Dictionary = _selection_stats(_assault_selection)
				_village_stats_row.visible = true
				_refresh_village_stats_row(stats)
				_village_combat_bars.visible = false
				_recall_btn.visible = false
				_attack_btn.visible = not _assault_selection.is_empty()
		VillageMarker.State.TRAVELING_OUT:
			_info_status.text = Loc.t("Troupe en route vers le campement... (%s)") % _format_travel_eta(v)
			_village_action_card.visible = true
			_village_compose_label.visible = true
			_village_compose_label.text = Loc.t("Unités engagées :")
			_village_unit_rows.visible = true
			_rebuild_assigned_units_readonly(v.assigned_units)
			var stats: Dictionary = _selection_stats(v.assigned_units)
			_village_stats_row.visible = true
			_refresh_village_stats_row(stats)
			_village_combat_bars.visible = false
			_recall_btn.visible = true
			_attack_btn.visible = false
		VillageMarker.State.IN_COMBAT:
			_info_status.text = Loc.t("⚔ Bataille engagée — en attente des ordres du commandement")
			_village_action_card.visible = true
			_village_compose_label.visible = true
			_village_compose_label.text = Loc.t("Unités engagées :")
			_village_unit_rows.visible = true
			_rebuild_assigned_units_readonly(v.assigned_units)
			_village_stats_row.visible = false
			_village_combat_bars.visible = false
			_recall_btn.visible = false
			_attack_btn.visible = false
		VillageMarker.State.TRAVELING_BACK:
			_info_status.text = "%s (%s)" % [_outcome_text(v), _format_travel_eta(v)]
			_village_action_card.visible = true
			_village_compose_label.visible = true
			_village_compose_label.text = Loc.t("Unités restantes :")
			_village_unit_rows.visible = true
			_rebuild_assigned_units_readonly(v.assigned_units)
			var stats: Dictionary = _selection_stats(v.assigned_units)
			_village_stats_row.visible = true
			_refresh_village_stats_row(stats)
			_village_combat_bars.visible = false
			_recall_btn.visible = false
			_attack_btn.visible = false
	_actions_separator.visible = _send_btn.visible or _recall_btn.visible or _attack_btn.visible
	Hud.collapse_separators(_info_content_box)


func _outcome_text(v: VillageMarker) -> String:
	match v.last_outcome:
		"victory":
			return Loc.t("Victoire ! Butin : %s") % v.last_loot_text
		"defeat":
			return Loc.t("Défaite — la troupe bat en retraite.")
		_:
			return Loc.t("La troupe rentre vers l'Empire...")


func _update_combat_bars(v: VillageMarker) -> void:
	_combat_village_hp_bar.value = (v.hp / v.max_hp) * 100.0 if v.max_hp > 0.0 else 0.0
	var blocks: Array = v.troop_hp_blocks()
	if blocks.size() != _troop_hp_block_bars.size():
		_rebuild_troop_hp_blocks(blocks)
	else:
		for i in range(blocks.size()):
			var block: Dictionary = blocks[i]
			var max_hp: float = float(block["max_hp"])
			_troop_hp_block_bars[i].value = (float(block["hp"]) / max_hp) * 100.0 if max_hp > 0.0 else 0.0


## Reconstruit la barre de vie de la troupe en autant de segments que
## `blocks` compte d'unités (voir VillageMarker.troop_hp_blocks) — chaque
## segment est un mini ProgressBar indépendant, dans l'ordre aléatoire déjà
## fixé par VillageMarker.begin_assault.
func _rebuild_troop_hp_blocks(blocks: Array) -> void:
	for c in _combat_troop_hp_blocks.get_children():
		c.queue_free()
	_troop_hp_block_bars.clear()
	for block: Dictionary in blocks:
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(8, 14)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.show_percentage = false
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.35, 0.75, 0.4)
		bar.add_theme_stylebox_override("fill", fill)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.25, 0.1, 0.1, 0.85)
		bar.add_theme_stylebox_override("background", bg)
		var max_hp: float = float(block["max_hp"])
		bar.value = (float(block["hp"]) / max_hp) * 100.0 if max_hp > 0.0 else 0.0
		_combat_troop_hp_blocks.add_child(bar)
		_troop_hp_block_bars.append(bar)


## Un rang par type d'unité possédé (disponible dans ArmyManager.army), avec
## un compteur +/- plafonné par le nombre réellement disponible ET par
## _max_assault_units() au total tous types confondus (demandé : éviter les
## assauts à coup de centaines d'unités, quel que soit le type envoyé).
func _make_assault_unit_row(unit_data: UnitData, label_text: String) -> Dictionary:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 2)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	root.add_child(header)
	header.add_child(Hud.make_unit_portrait(unit_data, 32.0, UiTheme.COL_GOLD, true))
	var name_label := Label.new()
	name_label.text = label_text
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	if unit_data != null:
		var stats := HBoxContainer.new()
		stats.add_theme_constant_override("separation", 10)
		stats.add_child(Hud.make_stat_pair(Hud.StatIconScript.Kind.SWORD, str(int(round(float(unit_data.damage) * TechManager.troop_damage_multiplier())))))
		stats.add_child(Hud.make_stat_pair(Hud.StatIconScript.Kind.SHIELD, str(unit_data.defense)))
		stats.add_child(Hud.make_stat_pair(Hud.StatIconScript.Kind.HEART, str(unit_data.hp)))
		root.add_child(stats)
	return {"root": root, "header": header}


func _rebuild_assault_selection_rows() -> void:
	var any_available := false
	var max_units: int = _max_assault_units()
	var total_selected := 0
	for c in _assault_selection.values():
		total_selected += int(c)
	for unit_id in ArmyManager.army.keys():
		var available: int = int(ArmyManager.army[unit_id])
		if available <= 0:
			continue
		any_available = true
		var unit_data: UnitData = GameData.get_unit(String(unit_id))
		var selected: int = int(_assault_selection.get(unit_id, 0))

		var label_text: String = "%s (%s)" % [Loc.t(unit_data.display_name) if unit_data != null else String(unit_id), unit_data.icon_text if unit_data != null else "?"]
		var parts: Dictionary = _make_assault_unit_row(unit_data, label_text)
		var row: HBoxContainer = parts["header"]
		_village_unit_rows.add_child(parts["root"])

		var avail_lbl := Label.new()
		avail_lbl.text = "%d/%d" % [selected, available]
		avail_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		row.add_child(avail_lbl)

		if selected > 0:
			var minus_btn := Button.new()
			Hud.set_button_icon(minus_btn, Hud.ICON_MINUS, 22.0)
			minus_btn.custom_minimum_size = Vector2(28, 0)
			minus_btn.pressed.connect(func() -> void:
				_assault_selection[unit_id] = maxi(0, int(_assault_selection.get(unit_id, 0)) - 1)
				if _assault_selection[unit_id] <= 0:
					_assault_selection.erase(unit_id)
				_refresh_info_panel()
			)
			row.add_child(minus_btn)

		if selected < available and total_selected < max_units:
			var plus_btn := Button.new()
			Hud.set_button_icon(plus_btn, Hud.ICON_PLUS, 22.0)
			plus_btn.custom_minimum_size = Vector2(28, 0)
			plus_btn.pressed.connect(func() -> void:
				_assault_selection[unit_id] = int(_assault_selection.get(unit_id, 0)) + 1
				_refresh_info_panel()
			)
			row.add_child(plus_btn)

	if not any_available:
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucune unité disponible.")
		_village_unit_rows.add_child(empty_label)


## Version lecture seule (troupe déjà en route, en combat, ou de retour) :
## liste simplement la composition, sans compteur +/- modifiable.
func _rebuild_assigned_units_readonly(units: Dictionary) -> void:
	if units.is_empty():
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucune unité.")
		_village_unit_rows.add_child(empty_label)
		return
	for unit_id in units:
		var unit_data: UnitData = GameData.get_unit(String(unit_id))
		var label_text: String = "%s (%s) x%d" % [Loc.t(unit_data.display_name) if unit_data != null else String(unit_id), unit_data.icon_text if unit_data != null else "?", int(units[unit_id])]
		_village_unit_rows.add_child(_make_assault_unit_row(unit_data, label_text)["root"])


## Déploie la composition choisie (ArmyManager.deploy_unit : retirée du
## stock disponible mais toujours comptée en Population), engage l'assaut
## sur le village, et fait apparaître le drapeau vers sa position.
func _on_launch_assault_pressed() -> void:
	Sfx.play("assault_launch")
	if _selected_village == null or not is_instance_valid(_selected_village):
		return
	var v: VillageMarker = _selected_village
	if not v.can_configure_assault() or _assault_selection.is_empty():
		return
	# Garde-fou en plus du plafonnage déjà fait à la sélection (voir
	# _rebuild_assault_selection_rows) : au cas où _assault_selection aurait
	# été rempli autrement (ex. commande de la Console de développement).
	var total_selected := 0
	for c in _assault_selection.values():
		total_selected += int(c)
	if total_selected > _max_assault_units():
		return
	for unit_id in _assault_selection.keys():
		var count: int = int(_assault_selection[unit_id])
		if count > 0:
			ArmyManager.deploy_unit(String(unit_id), count)
	v.begin_assault(_assault_selection)
	_assault_selection.clear()
	var troop: WorldTroop = _spawn_troop(_empire_anchor, v.position, 0.0)
	_village_troops[v] = troop
	troop.arrived.connect(_on_village_troop_arrived.bind(v, true))
	troop.clicked.connect(func(_t: WorldTroop) -> void: _select_village(v))
	_refresh_info_panel()
	# Ajouté (signalé à l'audit UI) : le lancement d'un assaut n'était jamais
	# journalisé (seule sa RÉSOLUTION l'était, voir _on_village_combat_resolved) —
	# un joueur qui change d'écran avant la fin du combat n'avait alors aucune
	# trace de l'avoir même lancé.
	_push_log({"kind": "assault", "time": _log_stamp(), "village": v.village_name, "race": v.race, "level": v.level, "units": v.assigned_units.duplicate()})
	# Étape 5 (dernière) du tutoriel : n'importe quelle troupe envoyée vers un
	# campement suffit à la valider (ne vérifie pas qu'il s'agit d'un unique
	# Thrall — l'objectif est de faire découvrir l'action elle-même, pas de
	# l'imposer). Voir le commentaire équivalent sur _on_send_troop_pressed.
	if not QuestManager.is_completed("quest_send_scout"):
		QuestManager.complete("quest_send_scout")
		QuestManager.set_flag("send_scout_done")
		_log_event(Loc.t("Quête accomplie : L'Éclaireur"), -1.0, "gold")


## Le combat vient de se conclure de lui-même (victoire ou défaite, voir
## VillageMarker._resolve_victory/_resolve_defeat) : fait apparaître le
## drapeau de retour, comme pour un rappel manuel (_on_recall_pressed) mais
## déclenché automatiquement plutôt que par le joueur.
func _on_village_combat_resolved(village: VillageMarker) -> void:
	if not is_instance_valid(village):
		return
	if village.last_outcome == "victory":
		if village is DemonKingMarker:
			# Victoire finale : COURT-CIRCUITE délibérément la suite normale
			# de VillageMarker._resolve_victory (butin + cooldown, réattaquable
			# plus tard — qui n'a pas de sens pour un adversaire vaincu une
			# bonne fois pour toutes) pour basculer directement sur la
			# cinématique de fin, déjà fonctionnelle (voir
			# trigger_ending_cinematic, jusqu'ici seulement accessible via
			# DevConsole._cmd_trigger_ending).
			_log_event(Loc.t("Le Roi Démon est tombé."), -1.0, "gold")
			trigger_ending_cinematic()
			return
		var victory_entry: Dictionary = _battle_entry(village, true, "")
		_push_log(victory_entry)
		# Ajouté (signalé à l'audit UI) : cette notification s'affiche QUELLE
		# QUE SOIT la sélection actuelle — auparavant, changer d'écran ou de
		# sélection avant la fin du combat privait le joueur de tout retour
		# hormis une ligne à découvrir soi-même dans le Journal.
		_show_battle_toast(victory_entry)
		Fx.celebrate(village, Vector2(0, -40), true)
		_spawn_return_troop(village)
	elif village.last_outcome == "defeat":
		if village.state == VillageMarker.State.TRAVELING_BACK:
			# Défaite sans anéantissement (voir VillageMarker._resolve_defeat) :
			# les survivantes battent en retraite, comme après une victoire mais
			# sans butin.
			var defeat_entry: Dictionary = _battle_entry(village, false, Loc.t("La troupe bat en retraite."))
			_push_log(defeat_entry)
			_show_battle_toast(defeat_entry)
			Fx.smoke(village, Vector2(0, -40), 12)
			_spawn_return_troop(village)
		else:
			# Défaite totale : plus personne à ramener, donc pas de trajet retour.
			var wipeout_entry: Dictionary = _battle_entry(village, false, Loc.t("La troupe est anéantie."))
			_push_log(wipeout_entry)
			_show_battle_toast(wipeout_entry)
			Fx.smoke(village, Vector2(0, -40), 14)
			Fx.embers(village, Vector2(0, -20), 120.0, 24)
		if _selected_village == village:
			_refresh_info_panel()


func _spawn_return_troop(village: VillageMarker) -> void:
	var troop: WorldTroop = _spawn_troop(village.position, _empire_anchor, 0.0)
	_village_troops[village] = troop
	troop.arrived.connect(_on_village_troop_arrived.bind(village, false))
	troop.clicked.connect(func(_t: WorldTroop) -> void: _select_village(village))


func _race_label(race_id: String) -> String:
	match race_id:
		"orc":
			return Loc.t("orc")
		"elf":
			return Loc.t("elfe")
		"saurien":
			return Loc.t("saurien")
		"mort_vivant":
			return Loc.t("mort-vivant")
		"nain":
			return Loc.t("nain")
		"loup_garou":
			return Loc.t("loup-garou")
		"sorciere":
			return Loc.t("sorcière")
		"demon":
			return Loc.t("démon")
		_:
			return Loc.t("humain")


## Ajoute un événement en tête du journal (voir _event_log — bouton
## "Journal" de la barre du haut, qui a remplacé "Retour à l'Empire").
func _log_event(text: String, at_unix: float = -1.0, tone: String = "info", res_icon: String = "") -> void:
	_push_log({"kind": "text", "time": _log_stamp(at_unix), "text": text, "tone": tone, "res": res_icon})


func _push_log(entry: Dictionary) -> void:
	_event_log.push_front(entry)
	if _event_log.size() > MAX_LOG_ENTRIES:
		_event_log.resize(MAX_LOG_ENTRIES)
	if _log_panel != null and _log_panel.visible:
		_refresh_log_panel()


# ------------------------------------------------------- cinématique de fin --
## Séquence de victoire sur le Roi Démon (demandé) : masque toute
## l'interface, joue une courte narration, puis fait défiler lentement la
## caméra du Trône du joueur jusqu'à l'Empire du Roi Démon pendant que le sol
## vampirique s'étend sur TOUTE la Carte, avant d'animer son effondrement et
## d'afficher un paragraphe de remerciement/crédits sur la gauche (caméra
## légèrement décalée pour ne pas le faire chevaucher l'action). Se termine
## sur un choix (voir _show_ending_finale) : retour au menu principal, ou
## reprendre la partie (voir _on_ending_continue_pressed).
##
## Déclenchée soit par une victoire réelle contre le Roi Démon (voir
## DemonKingMarker/_on_village_combat_resolved), soit par la commande
## "trigger_ending" de la console de développement (voir DevConsole.
## _cmd_trigger_ending), utile pour la tester indépendamment.
const ENDING_NARRATION := [
	{"speaker": "Ashvael", "text": "Le Roi Démon n'est plus. Ses légions se dispersent dans la nuit, sa citadelle se fissure sous son propre poids."},
	{"speaker": "Ashvael", "text": "Que son sang rejoigne le nôtre — le Dominion Écarlate s'étend désormais sur ces terres tout entières, sans plus aucun rival dans l'ombre."},
]
## Ralentie (était 16.0) — demandé ("déplace la caméra plus lentement") :
## désormais sans lien de calcul avec le rythme du sol (voir
## ENDING_GROUND_SPEED, réglée séparément), les deux se contentent de tourner
## en parallèle sur le même Tween.
const ENDING_CAMERA_DURATION := 28.0
## Décalage de la caméra (voir Camera2D.offset) : pousse l'action visible
## vers la droite de l'écran pour laisser la bande de gauche libre au
## paragraphe de remerciement (voir _build_ending_credits), sans qu'il ne le
## recouvre.
const ENDING_CAMERA_OFFSET := Vector2(-320.0, 0.0)
const ENDING_CREDIT_TEXT := "Crimson Dominion\n\nMerci d'avoir joué.\n\nRéalisé par\nJessy JONKISZ"
## Plus zoomé (était 0.55) — demandé ("plus zoomé") : une valeur de zoom PLUS
## GRANDE cadre sur une zone plus PETITE du monde (Camera2D.zoom), donc plus
## proche visuellement.
const ENDING_CAMERA_ZOOM := Vector2(0.85, 0.85)
## Marge appliquée au rayon "plein écran" (voir
## _ending_camera_view_radius_cells, utilisé pour la révélation du brouillard
## qui suit la caméra) pour déborder légèrement du cadre plutôt que de
## s'arrêter pile aux bords visibles.
const ENDING_BLOOM_SCREEN_MARGIN := 1.15
## Distance minimale (cases) parcourue par la caméra entre deux révélations
## de brouillard/instanciations successives (voir _reveal_around_camera) —
## pas la peine de refaire ce travail à chaque frame tant que la caméra n'a
## quasiment pas bougé depuis le dernier appel.
const ENDING_CAMERA_REVEAL_STEP := 8.0
## Ralentie (était 16.0) — demandé ("diminue la vitesse de l'éclosion") :
## cases/seconde de l'éclosion du sol vampirique en disque autour de
## l'Empire (voir _advance_ending_ground), calée pour atteindre
## _ending_bloom_max_radius (le coin le plus éloigné de la Carte, voir
## _ending_bloom_target_radius) à peu près en même temps que la caméra
## termine son travelling (voir ENDING_CAMERA_DURATION), sans lien de calcul
## direct entre les deux : juste une vitesse choisie en conséquence. Le
## rendu du sol est désormais reparti en chunks indépendants (voir
## GroundCorruptionLayer/GroundCorruptionChunk) — la lenteur ici n'est plus
## nécessaire pour éviter les saccades (déjà réglées à la source), seulement
## pour l'effet visuel demandé.
const ENDING_GROUND_SPEED := 10.0
## Demande de cinématique de fin en attente d'un chargement de CETTE scène
## (voir DevConsole._cmd_trigger_ending) — un drapeau STATIQUE plutôt qu'une
## variable d'instance : il doit survivre au changement de scène complet
## Empire -> Carte du monde (change_scene_to_file détruit l'instance actuelle
## de ce contrôleur ET toute variable d'instance avec elle), alors qu'une
## variable statique persiste tant que le processus tourne, indépendamment
## de quelle scène est chargée.
static var ending_pending: bool = false


func trigger_ending_cinematic() -> void:
	Sfx.play("ending_rumble")
	Music.play_ending()
	var ending_fx := CanvasLayer.new()
	ending_fx.layer = 90
	add_child(ending_fx)
	var vp_e: Vector2 = get_viewport().get_visible_rect().size
	Fx.fireworks(ending_fx, Rect2(vp_e.x * 0.1, vp_e.y * 0.1, vp_e.x * 0.8, vp_e.y * 0.35), 36, 1.3)
	if _cinematic_active:
		return
	_cinematic_active = true
	# Le Roi Démon est vaincu : plus aucune nouvelle patrouille ne doit partir
	# de son Royaume (demandé). Le Timer est "one_shot" et se reprogramme lui-
	# même à chaque déclenchement (voir _schedule_next_demon_king_patrol) —
	# l'arrêter ici suffit donc à couper définitivement la chaîne, sans avoir
	# à toucher _on_demon_king_patrol_timeout.
	if _demon_king_patrol_timer != null:
		_demon_king_patrol_timer.stop()
	if _raid_timer != null:
		_raid_timer.stop()
	_ui.visible = false
	camera.set_process(false)
	camera.set_process_unhandled_input(false)
	camera.zoom = ENDING_CAMERA_ZOOM
	# Point de départ imposé (demandé) : peu importe où le joueur regardait
	# sur la Carte au moment de déclencher la fin (voire qu'il vienne tout
	# juste de basculer depuis l'Empire, voir DevConsole._cmd_trigger_ending/
	# WorldMapController.ending_pending plus bas) — un cut instantané
	# (jamais un travelling) recentre la caméra sur son Empire AVANT même la
	# narration, pour que tout le reste de la séquence parte d'un point fixe
	# et connu.
	camera.position = MAP_OFFSET + grid_node.cell_to_world(Vector2i(GRID_W / 2, GRID_H / 2))
	_ending_bloom_max_radius = _ending_bloom_target_radius()
	_ending_camera_view_radius = _ending_camera_view_radius_cells()
	var empire_cell := Vector2(GRID_W / 2.0, GRID_H / 2.0)
	var demon_cell: Vector2 = Vector2(DEMON_KING_CELL) + Vector2(DEMON_KING_SIZE, DEMON_KING_SIZE) / 2.0
	_ending_travel_dir = (demon_cell - empire_cell).normalized()
	_ending_ground_last_progress = -1.0
	_ending_last_reveal_cell = Vector2(-99999.0, -99999.0)
	_ending_ground_finish_started = false
	_ending_index = 0
	# Dévoile tout de suite les alentours de l'Empire (la caméra y est encore
	# au moment précis du déclenchement, juste avant la narration) — le reste
	# du trajet est dévoilé au fil de l'eau par ce même mécanisme, voir
	# _advance_ending_ground qui rappelle _reveal_around_camera à chaque tick
	# du travelling.
	_reveal_around_camera()
	_build_ending_narration_box()
	_show_ending_narration_line()


## Distance depuis `from_cell` jusqu'au coin le plus éloigné du rectangle
## [0,GRID_W]x[0,GRID_H] — le rayon nécessaire pour que l'éclosion du sol
## vampirique (voir _advance_ending_ground) atteigne bien TOUTE la Carte
## depuis l'Empire (au centre de la grille, les 4 coins sont équidistants ;
## cette formule reste correcte même si l'Empire n'était pas exactement au
## centre).
func _ending_bloom_target_radius() -> float:
	var from_cell := Vector2(GRID_W / 2.0, GRID_H / 2.0)
	var max_dist := 0.0
	for corner in [Vector2(0, 0), Vector2(GRID_W, 0), Vector2(0, GRID_H), Vector2(GRID_W, GRID_H)]:
		max_dist = maxf(max_dist, from_cell.distance_to(corner))
	return max_dist


## Rayon (cases) couvrant la visibilité de la caméra à son zoom de
## cinématique (voir ENDING_CAMERA_ZOOM) — sert à _reveal_around_camera, PAS
## à l'éclosion du sol (voir _ending_bloom_max_radius, sans rapport). Calcule
## le coin visible le plus éloigné du centre de l'écran EN ESPACE MONDE
## (demi-taille du viewport divisée par le zoom), puis le convertit en
## distance de grille via la transformation isométrique inverse (voir
## IsoGrid.world_to_cell) — les axes X/Y écran ne correspondent PAS 1:1 aux
## axes de la grille en vue isométrique, une simple division par la taille de
## tuile serait fausse.
func _ending_camera_view_radius_cells() -> float:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var half_extent: Vector2 = (viewport_size / 2.0) / ENDING_CAMERA_ZOOM
	var a: float = half_extent.x / (IsoGrid.TILE_W / 2.0)
	var b: float = half_extent.y / (IsoGrid.TILE_H / 2.0)
	var cx: float = (a + b) / 2.0
	var cy: float = (b - a) / 2.0
	return Vector2(cx, cy).length() * ENDING_BLOOM_SCREEN_MARGIN


## Dévoile le brouillard (les DEUX calques — voir fog/_asset_fog) et force
## l'instanciation des gisements/campements autour de la position ACTUELLE de
## la caméra — jamais plus loin (demandé : "tu ne charges les visuels que si
## ils sont dans la caméra pour limiter les ressources", en remplacement
## d'un balayage à l'avance de tout le trajet vers le Roi Démon, retiré).
## Appelée à chaque tick du travelling (voir _advance_ending_ground) mais ne
## refait le travail que si la caméra a réellement avancé d'au moins
## ENDING_CAMERA_REVEAL_STEP cases depuis le dernier appel (voir
## _ending_last_reveal_cell) — inutile de rappeler reveal_circle/
## _instantiate_pending_in_range à chaque frame quand la caméra n'a quasiment
## pas bougé entre deux.
func _reveal_around_camera() -> void:
	var local_pos: Vector2 = camera.position - MAP_OFFSET
	var cell_f: Vector2 = Vector2(grid_node.world_to_cell(local_pos))
	if cell_f.distance_to(_ending_last_reveal_cell) < ENDING_CAMERA_REVEAL_STEP:
		return
	_ending_last_reveal_cell = cell_f
	var cell := Vector2i(cell_f)
	var reveal_radius: int = int(ceil(_ending_camera_view_radius))
	fog.reveal_circle(cell, reveal_radius)
	# Voir _maybe_spawn_demon_king : même marge fixe entre les deux calques de
	# brouillard partout ailleurs dans ce fichier (_asset_fog toujours un peu
	# plus généreux que `fog`, pour que les gisements/campements soient déjà
	# instanciés — voir _instantiate_pending_in_range — avant même que `fog`
	# ne les dévoile réellement à l'écran).
	var asset_radius: int = reveal_radius + (ASSET_LOAD_RADIUS - THRONE_REVEAL_RADIUS)
	_asset_fog.reveal_circle(cell, asset_radius)
	_instantiate_pending_in_range(cell, asset_radius)


## Boîte de narration minimale (pas le système de dialogue complet de Hud —
## celui-ci vit uniquement dans l'Empire, voir hud.gd, absent de cette scène)
## — suffisant pour une fin linéaire sans embranchement de choix.
func _build_ending_narration_box() -> void:
	var layer := CanvasLayer.new()
	layer.name = "EndingNarrationLayer"
	layer.layer = 20
	add_child(layer)
	_ending_box = GothicPanel.new()
	_ending_box.ornate = true
	_ending_box.anchor_left = 0.5
	_ending_box.anchor_right = 0.5
	_ending_box.anchor_top = 1.0
	_ending_box.anchor_bottom = 1.0
	_ending_box.offset_left = -360.0
	_ending_box.offset_right = 360.0
	_ending_box.offset_top = -230.0
	_ending_box.offset_bottom = -50.0
	layer.add_child(_ending_box)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_ending_box.add_padded_child(box, 26)
	_ending_speaker_label = Label.new()
	_ending_speaker_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_ending_speaker_label.add_theme_font_size_override("font_size", 18)
	box.add_child(_ending_speaker_label)
	_ending_text_label = RichTextLabel.new()
	_ending_text_label.bbcode_enabled = false
	_ending_text_label.fit_content = true
	_ending_text_label.scroll_active = false
	_ending_text_label.add_theme_color_override("default_color", UiTheme.COL_TEXT)
	box.add_child(_ending_text_label)
	var hint := Label.new()
	hint.text = Loc.t("Cliquez pour continuer...")
	hint.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(hint)
	# Bouton invisible superposé (voir Hud.make_multi_resource_button, même
	# idiome) : capte le clic sur toute la boîte plutôt que d'exiger de viser
	# un petit bouton "Suivant".
	var overlay := Button.new()
	overlay.flat = true
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.pressed.connect(_on_ending_narration_advance)
	_ending_box.add_child(overlay)


func _show_ending_narration_line() -> void:
	if _ending_index >= ENDING_NARRATION.size():
		_ending_box.get_parent().queue_free() # la CanvasLayer entière
		_start_ending_camera_sequence()
		return
	var line: Dictionary = ENDING_NARRATION[_ending_index]
	_ending_speaker_label.text = Loc.t(String(line["speaker"]))
	_ending_text_label.text = Loc.t(String(line["text"]))


func _on_ending_narration_advance() -> void:
	_ending_index += 1
	_show_ending_narration_line()


## Distance minimale (cases) entre deux appels successifs de
## _advance_ending_ground avant de retraiter quoi que ce soit — évite de
## refaire un anneau/segment quasi vide à chaque tick du Tween (plusieurs
## fois par frame de différence de rayon), l'essentiel du coût par appel
## n'étant de toute façon pas dans la boucle elle-même mais dans le
## parcours de sa zone englobante.
const ENDING_GROUND_MIN_STEP := 4.0


## Lance à la fois le travelling caméra vers l'Empire du Roi Démon ET
## l'éclosion du sol vampirique en disque tout autour de l'Empire du joueur,
## dans TOUTES les directions, jusqu'à recouvrir la Carte ENTIÈRE (demandé :
## "fait uniquement l'éclosion" — le couloir directionnel d'une version
## précédente a été retiré, jugé peu convaincant visuellement). Le sol suit
## SON PROPRE rythme (ENDING_GROUND_SPEED, en cases/seconde) plutôt que
## d'être calé sur ENDING_CAMERA_DURATION : les deux tournent en parallèle
## sur le même Tween, mais _advance_ending_ground reçoit le temps écoulé, pas
## une fraction du trajet caméra.
func _start_ending_camera_sequence() -> void:
	var empire_cell := Vector2(GRID_W / 2.0, GRID_H / 2.0)
	camera.offset = ENDING_CAMERA_OFFSET
	_build_ending_credits()
	var demon_center_world: Vector2 = _demon_king_marker.center() if _demon_king_marker != null else grid_node.cell_to_world(WorldMapGenerator.DEMON_KING_CELL)
	var target_pos: Vector2 = MAP_OFFSET + demon_center_world
	var tween := create_tween()
	tween.tween_property(camera, "position", target_pos, ENDING_CAMERA_DURATION).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_method(_advance_ending_ground.bind(empire_cell), 0.0, ENDING_CAMERA_DURATION, ENDING_CAMERA_DURATION)
	tween.tween_callback(_on_ending_camera_arrived)


## Fait grandir le disque de corruption jusqu'au temps écoulé `t` (secondes,
## voir _start_ending_camera_sequence), ET dévoile le brouillard/instancie
## les visuels autour de la caméra à cette même occasion (voir
## _reveal_around_camera — appelée ici à chaque tick plutôt qu'à part, son
## propre throttle interne évite tout travail superflu).
##
## Ne remplit QUE le secteur angulaire autour de _ending_travel_dir (voir
## cette variable) — demandé ("priorise le chargement dans les chunks en
## direction du roi démon, les autres chargeront à la fin du déplacement de
## caméra") : tant que la caméra avance vers le Roi Démon, c'est la SEULE
## portion du disque qu'elle peut voir, inutile de calculer/redessiner (voir
## GroundCorruptionChunk) tout le reste au même rythme. Le demi-angle du
## secteur RÉTRÉCIT avec le rayon (atan2(vue caméra, rayon)) plutôt que de
## rester fixe : près de l'Empire, le secteur couvre presque tout l'horizon
## (cohérent avec une caméra encore proche du centre) ; loin, il se resserre
## pour ne couvrir que la largeur réellement visible autour du trajet en
## ligne droite vers le Roi Démon — une approximation simple d'une "capsule"
## le long du trajet, largement suffisante ici. Le reste du disque (tout ce
## qui est hors secteur) est rempli d'un coup une fois la caméra arrivée
## (voir _finish_ending_ground_fill/_on_ending_camera_arrived).
##
## Ne retraite QUE l'ANNEAU nouvellement ajouté depuis le dernier appel (voir
## _ending_ground_last_progress/_corrupt_ring) — jamais le disque entier
## depuis 0 à chaque appel — pour que le coût de chaque appel reste
## proportionnel à la surface de l'anneau (environ LINÉAIRE en rayon), jamais
## à l'aire du disque entier (quadratique).
func _advance_ending_ground(t: float, empire_cell: Vector2) -> void:
	_reveal_around_camera()
	var progress: float = t * ENDING_GROUND_SPEED
	if progress - _ending_ground_last_progress < ENDING_GROUND_MIN_STEP and progress < _ending_bloom_max_radius:
		return
	var prev_radius: float = maxf(0.0, _ending_ground_last_progress)
	_ending_ground_last_progress = progress
	var radius: float = minf(progress, _ending_bloom_max_radius)
	var half_angle: float = atan2(_ending_camera_view_radius, maxf(radius, 1.0))
	_corrupt_ring(empire_cell, prev_radius, radius, _ending_travel_dir, cos(half_angle))


## Corrompt l'anneau [prev_radius, radius] autour de `center` (phase 1),
## décomposé en 4 bandes rectangulaires (haut/bas/gauche/droite) qui
## encadrent une zone "déjà faite" à exclure — voir _advance_ending_ground
## pour pourquoi cet anneau plutôt que le disque entier. `dir`/
## `cos_half_angle` (voir _advance_ending_ground) restreignent en plus au
## secteur angulaire autour de `dir` — passer cos_half_angle <= -2.0 (voir
## _finish_ending_ground_fill) désactive cette restriction (tout l'anneau).
##
## Bug corrigé (signalé : seulement ~25% de la Carte se corrompait au lieu
## de la quasi-totalité) : la zone exclue utilisait `prev_radius` comme
## demi-côté d'un CARRÉ, alors que ce qui est RÉELLEMENT déjà corrompu à ce
## stade est un CERCLE de rayon prev_radius — les 4 coins de ce carré
## (en dehors du cercle inscrit) ne sont PAS encore corrompus, mais se
## retrouvaient exclus de TOUTE bande future (chaque étape suivante exclut à
## son tour un carré encore plus grand), les laissant orphelins pour de bon.
## En utilisant `prev_radius / sqrt(2)` comme demi-côté, le carré exclu est
## au contraire INSCRIT dans le cercle déjà fait (son propre coin le plus
## éloigné tombe exactement sur le cercle) : jamais rien d'exclu à tort,
## juste une fine marge autour de ce carré (entre lui et le vrai cercle)
## revérifiée sans y être réellement due — un léger surcoût, largement
## préférable à re-balayer le disque entier à chaque étape.
func _corrupt_ring(center: Vector2, prev_radius: float, radius: float, dir: Vector2 = Vector2.ZERO, cos_half_angle: float = -2.0) -> void:
	var ox0: int = maxi(0, int(floor(center.x - radius)))
	var ox1: int = mini(GRID_W, int(ceil(center.x + radius)))
	var oy0: int = maxi(0, int(floor(center.y - radius)))
	var oy1: int = mini(GRID_H, int(ceil(center.y + radius)))
	var inner_half: float = prev_radius / sqrt(2.0)
	var ix0: int = clampi(int(floor(center.x - inner_half)), ox0, ox1)
	var ix1: int = clampi(int(ceil(center.x + inner_half)), ox0, ox1)
	var iy0: int = clampi(int(floor(center.y - inner_half)), oy0, oy1)
	var iy1: int = clampi(int(ceil(center.y + inner_half)), oy0, oy1)
	var r2: float = radius * radius
	_corrupt_ring_strip(center, r2, ox0, ox1, oy0, iy0, dir, cos_half_angle) # haut
	_corrupt_ring_strip(center, r2, ox0, ox1, iy1, oy1, dir, cos_half_angle) # bas
	_corrupt_ring_strip(center, r2, ox0, ix0, iy0, iy1, dir, cos_half_angle) # gauche
	_corrupt_ring_strip(center, r2, ix1, ox1, iy0, iy1, dir, cos_half_angle) # droite


func _corrupt_ring_strip(center: Vector2, r2: float, x0: int, x1: int, y0: int, y1: int, dir: Vector2, cos_half_angle: float) -> void:
	var check_angle: bool = cos_half_angle > -1.5
	for x in range(x0, x1):
		for y in range(y0, y1):
			var cell := Vector2i(x, y)
			if _corrupted_cells.get(cell) == "vampiric":
				continue
			var d: Vector2 = Vector2(cell) - center
			var dist2: float = d.x * d.x + d.y * d.y
			if dist2 > r2:
				continue
			if check_angle and dist2 > 1.0 and (d / sqrt(dist2)).dot(dir) < cos_half_angle:
				continue
			_corrupt_cell_ending(cell)


## Remplace d'un coup tout le reste du disque (hors secteur, voir
## _advance_ending_ground) par le sol vampirique une fois la caméra arrivée
## sur le Roi Démon (voir _on_ending_camera_arrived) — demandé ("les autres
## [chunks] chargeront à la fin du déplacement de caméra"). Étalé sur
## plusieurs frames par tranches de lignes plutôt qu'en un seul bloc : à ce
## stade une bonne partie de la Carte reste à traiter, un unique appel
## synchrone provoquerait justement la saccade qu'on cherche à éviter.
func _finish_ending_ground_fill() -> void:
	var chunk_rows := 24
	var y := 0
	while y < GRID_H:
		var y_end: int = mini(GRID_H, y + chunk_rows)
		for yy in range(y, y_end):
			for x in range(GRID_W):
				_corrupt_cell_ending(Vector2i(x, yy))
		y = y_end
		await get_tree().process_frame


## Version de _corrupt_cell dédiée à la cinématique de fin : contrairement à
## _corrupt_cell (idempotent, ne touche jamais une cellule déjà marquée),
## celle-ci ÉCRASE le sol démonique existant par le vampirique (demandé : "le
## sol doit aussi remplacer le sol démonique") — seule une cellule DÉJÀ
## vampirique est ignorée (sans quoi chaque case redessinerait indéfiniment).
func _corrupt_cell_ending(cell: Vector2i) -> void:
	if WorldMapGenerator.is_water(cell, _biome_seed):
		return
	if _corrupted_cells.get(cell) == "vampiric":
		return
	_corrupted_cells[cell] = "vampiric"
	_corruption_layer.set_cell(cell, "vampiric")


## Paragraphe de remerciement, fondu progressif sur la bande gauche de
## l'écran (voir ENDING_CAMERA_OFFSET, qui dégage cette zone de l'action) —
## un CanvasLayer à l'écran, indépendant du défilement de la caméra.
func _build_ending_credits() -> void:
	_ending_credits_layer = CanvasLayer.new()
	_ending_credits_layer.name = "EndingCreditsLayer"
	_ending_credits_layer.layer = 20
	add_child(_ending_credits_layer)
	var backing := ColorRect.new()
	backing.color = Color(0.03, 0.01, 0.02, 0.55)
	backing.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	backing.offset_right = 420.0
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backing.modulate.a = 0.0
	_ending_credits_layer.add_child(backing)
	var credits := RichTextLabel.new()
	credits.bbcode_enabled = false
	credits.scroll_active = false
	credits.anchor_left = 0.0
	credits.anchor_right = 0.0
	credits.anchor_top = 0.5
	credits.anchor_bottom = 0.5
	credits.offset_left = 40.0
	credits.offset_right = 380.0
	credits.offset_top = -160.0
	credits.offset_bottom = 160.0
	credits.add_theme_color_override("default_color", UiTheme.COL_TEXT_GOLD)
	credits.add_theme_font_size_override("normal_font_size", 17)
	credits.text = Loc.t(ENDING_CREDIT_TEXT)
	credits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credits.modulate.a = 0.0
	_ending_credits_layer.add_child(credits)
	var tw := create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(backing, "modulate:a", 1.0, 3.0)
	tw.parallel().tween_property(credits, "modulate:a", 1.0, 3.0)


## Le travelling est arrivé sur l'Empire du Roi Démon : anime son
## effondrement (mise à l'échelle vers 0, rotation, fondu — pas d'asset dédié
## d'animation, ce triptyque suffit à lire "il s'effondre") puis enchaîne sur
## l'écran de fin.
func _on_ending_camera_arrived() -> void:
	if not _ending_ground_finish_started:
		_ending_ground_finish_started = true
		_finish_ending_ground_fill()
	if _demon_king_marker != null and is_instance_valid(_demon_king_marker):
		var particles := CPUParticles2D.new()
		particles.emitting = true
		particles.one_shot = true
		particles.amount = 48
		particles.lifetime = 2.5
		particles.explosiveness = 0.9
		particles.direction = Vector2.UP
		particles.spread = 180.0
		particles.initial_velocity_min = 40.0
		particles.initial_velocity_max = 140.0
		particles.gravity = Vector2(0, 60.0)
		particles.scale_amount_min = 3.0
		particles.scale_amount_max = 6.0
		particles.color = Color(0.35, 0.05, 0.08, 0.9)
		entities.add_child(particles)
		particles.global_position = _demon_king_marker.center()
		var t2 := create_tween()
		t2.tween_property(_demon_king_marker, "scale", Vector2.ZERO, 3.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t2.parallel().tween_property(_demon_king_marker, "modulate:a", 0.0, 3.0)
		t2.parallel().tween_property(_demon_king_marker, "rotation", deg_to_rad(20.0), 3.0)
		t2.tween_callback(_show_ending_finale)
	else:
		_show_ending_finale()


func _show_ending_finale() -> void:
	var finale := Label.new()
	finale.text = Loc.t("FIN")
	finale.add_theme_font_size_override("font_size", 48)
	finale.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	finale.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	finale.anchor_left = 0.5
	finale.anchor_right = 0.5
	finale.anchor_top = 0.4
	finale.anchor_bottom = 0.4
	finale.offset_left = -160.0
	finale.offset_right = 160.0
	finale.offset_top = -40.0
	finale.offset_bottom = 40.0
	finale.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finale.modulate.a = 0.0
	_ending_credits_layer.add_child(finale)
	# Deux issues (demandé, suite à l'audit : "le joueur peut continuer à
	# jouer ensuite") — voir _on_ending_continue_pressed pour le détail de ce
	# que la seconde option défait/nettoie.
	var continue_btn := Button.new()
	continue_btn.text = Loc.t("Continuer à jouer")
	continue_btn.anchor_left = 0.5
	continue_btn.anchor_right = 0.5
	continue_btn.anchor_top = 0.4
	continue_btn.anchor_bottom = 0.4
	continue_btn.offset_left = -90.0
	continue_btn.offset_right = 90.0
	continue_btn.offset_top = 30.0
	continue_btn.offset_bottom = 68.0
	continue_btn.modulate.a = 0.0
	continue_btn.pressed.connect(_on_ending_continue_pressed)
	_ending_credits_layer.add_child(continue_btn)
	var menu_btn := Button.new()
	menu_btn.text = Loc.t("Retour au menu")
	menu_btn.anchor_left = 0.5
	menu_btn.anchor_right = 0.5
	menu_btn.anchor_top = 0.4
	menu_btn.anchor_bottom = 0.4
	menu_btn.offset_left = -90.0
	menu_btn.offset_right = 90.0
	menu_btn.offset_top = 78.0
	menu_btn.offset_bottom = 116.0
	menu_btn.modulate.a = 0.0
	menu_btn.pressed.connect(_on_pause_quit_to_menu)
	_ending_credits_layer.add_child(menu_btn)
	var t3 := create_tween()
	t3.tween_property(finale, "modulate:a", 1.0, 2.0)
	t3.parallel().tween_property(continue_btn, "modulate:a", 1.0, 2.0)
	t3.parallel().tween_property(menu_btn, "modulate:a", 1.0, 2.0)


## Alternative à "Retour au menu" ci-dessus : défait précisément ce que
## trigger_ending_cinematic() avait mis en place (caméra bloquée, UI masquée)
## et retire le Roi Démon de la Carte pour de bon (voir QuestManager flag
## "demon_king_defeated", consulté par _maybe_spawn_demon_king pour ne
## jamais le faire réapparaître) — sans quoi rouvrir cette scène plus tard le
## retrouverait intact, prêt à rejouer indéfiniment la même cinématique.
## _demon_king_patrol_timer/_raid_timer restent arrêtés pour de bon (déjà
## fait par trigger_ending_cinematic) : la menace est éliminée, pas
## suspendue. La corruption "demonic" déjà répandue au sol n'est PAS retirée
## (aucun mécanisme de retrait de corruption n'existe dans le jeu, voir
## GroundCorruptionLayer — une cicatrice visuelle de l'affrontement plutôt
## que de construire ce mécanisme pour ce seul cas d'usage, jugé disponible
## pour un futur passage plus riche sur cette fonctionnalité).
func _on_ending_continue_pressed() -> void:
	Music.end_session()
	QuestManager.set_flag("demon_king_defeated")
	if _demon_king_marker != null and is_instance_valid(_demon_king_marker):
		_demon_king_marker.queue_free()
	_demon_king_marker = null
	if _ending_credits_layer != null and is_instance_valid(_ending_credits_layer):
		_ending_credits_layer.queue_free()
	_cinematic_active = false
	_ui.visible = true
	camera.set_process(true)
	camera.set_process_unhandled_input(true)
	_save_world_map()
	SaveManager.sync_live_state()


func _return_to_empire() -> void:
	if not _save_world_map() or not SaveManager.sync_live_state():
		return
	Fx.goto_scene("res://scenes/main.tscn")


# --------------------------------------------------------------- pause menu --
## Même comportement que empire_view._toggle_pause_menu, dupliqué ici plutôt
## que partagé : les deux scènes n'ont pas de classe commune au-dessus de
## Node2D à laquelle l'accrocher proprement.
func _toggle_pause_menu() -> void:
	if pause_menu.visible:
		_on_pause_resume()
	else:
		pause_menu.open()
		get_tree().paused = true


func _on_pause_resume() -> void:
	pause_menu.close()
	get_tree().paused = false


## Sauvegarde à la fois la Carte (gisements/villages/brouillard) et l'état
## partagé avec l'Empire (voir _save_world_map/SaveManager.sync_live_state) —
## contrairement à l'Empire, il n'y a pas de BuildGrid à sauvegarder ici.
func _on_pause_save() -> void:
	if not _save_world_map() or not SaveManager.sync_live_state():
		return


func _on_pause_quit_to_menu() -> void:
	if not _save_world_map() or not SaveManager.sync_live_state():
		return
	get_tree().paused = false
	Fx.goto_scene("res://scenes/main_menu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if _cinematic_active:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_toggle_pause_menu()


# ------------------------------------------------------------------ journal --
const LOG_GOOD := Color(0.55, 0.88, 0.55)
const LOG_BAD := Color(0.95, 0.45, 0.4)
const LOG_WARN := Color(1.0, 0.72, 0.35)
const LOG_DIM_SIZE := 12

## Batailles résolues automatiquement pendant que le joueur était dans l'Empire
## (voir WorldMapTicker._auto_resolve_village_entry) : chacune devient une carte
## de bataille du journal, à l'instant réel où elle s'est produite. Les
## rapports sont retirés de la sauvegarde par le prochain _save_world_map, qui
## ne les reprend pas.
func _show_pending_reports() -> void:
	var reports: Array = SaveManager.load_game().get("world_map", {}).get("pending_reports", [])
	var last_entry: Dictionary = {}
	for raw: Variant in reports:
		var r: Dictionary = raw
		var entry := {
			"kind": "battle", "time": _log_stamp(float(r.get("time_unix", -1.0))),
			"victory": bool(r.get("victory", false)), "village": String(r.get("village", "")),
			"race": String(r.get("race", "human")), "level": int(r.get("level", 1)),
			"resources": r.get("loot_res", {}), "thralls": int(r.get("thralls", 0)),
			"sent": int(r.get("sent", 0)), "lost": int(r.get("lost", 0)),
			"chance": float(r.get("base_ratio", 0.0)), "commanded": false, "absent": true, "note": "",
		}
		_push_log(entry)
		last_entry = entry
	if not last_entry.is_empty():
		_show_battle_toast(last_entry)


## Date et heure locales d'une entrée de journal ("26/09 14:32:07") ; at_unix < 0
## = maintenant.
func _log_stamp(at_unix: float = -1.0) -> String:
	var d: Dictionary
	if at_unix < 0.0:
		d = Time.get_datetime_dict_from_system()
	else:
		var bias_seconds: int = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		d = Time.get_datetime_dict_from_unix_time(int(at_unix) + bias_seconds)
	return "%02d/%02d %02d:%02d:%02d" % [d["day"], d["month"], d["hour"], d["minute"], d["second"]]


## Entrée de journal d'une bataille jouée en direct (voir
## _on_village_combat_resolved) — les détails viennent de VillageMarker
## (last_battle, last_loot).
func _battle_entry(village: VillageMarker, victory: bool, note: String) -> Dictionary:
	var b: Dictionary = village.last_battle
	return {
		"kind": "battle", "time": _log_stamp(), "victory": victory, "village": village.village_name,
		"race": village.race, "level": village.level,
		"resources": village.last_loot.get("resources", {}), "thralls": int(village.last_loot.get("thralls", 0)),
		"sent": int(b.get("sent", 0)), "lost": int(b.get("lost", 0)), "chance": float(b.get("chance", 0.0)),
		"commanded": bool(b.get("commanded", false)), "absent": false, "note": note,
	}


func _small_label(text: String, color: Color = UiTheme.COL_TEXT_DIM, size: int = LOG_DIM_SIZE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	# Bug corrigé (signalé, capture à l'appui : "Commandement : le Commandant
	# (pendant votr[e absence]" coupé net) : sans retour à la ligne, un texte
	# un peu long (le "qui a commandé" d'une carte de bataille, notamment)
	# débordait du Journal et se faisait rogner par le ScrollContainer plutôt
	# que de simplement passer à la ligne suivante.
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	return l


## Un montant de butin doit conserver toute sa largeur dans le HFlowContainer.
## Le retour à la ligne de _small_label convient aux descriptions longues,
## mais réduit ici la largeur minimale du chip et laisse le portrait suivant
## recouvrir le nombre.
func _loot_amount_label(amount: int) -> Label:
	var label := _small_label("+%d" % amount, UiTheme.COL_TEXT_GOLD, 15)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label


func _log_race_portrait(race: String, border: Color) -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiTheme.framed_portrait_stylebox(border, 2))
	frame.custom_minimum_size = Vector2(60, 60)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var pic := TextureRect.new()
	pic.texture = BattleMap.tex(BattleMap.RACE_PORTRAIT_DIR + race + ".png")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	return frame


func _log_card(accent: Color) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r * 0.16, accent.g * 0.16, accent.b * 0.16, 0.6)
	sb.border_color = accent
	sb.border_width_left = 3
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 9
	sb.content_margin_right = 8
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	card.add_theme_stylebox_override("panel", sb)
	return card


func _build_log_entry(entry: Variant) -> Control:
	if not (entry is Dictionary):
		var legacy := Label.new()
		legacy.text = String(entry)
		legacy.autowrap_mode = TextServer.AUTOWRAP_WORD
		return legacy
	var d: Dictionary = entry
	match String(d.get("kind", "text")):
		"battle":
			return _build_battle_card(d)
		"assault":
			return _build_assault_card(d)
	return _build_text_row(d)


func _build_battle_card(d: Dictionary) -> Control:
	var win: bool = bool(d.get("victory", false))
	var accent: Color = LOG_GOOD if win else LOG_BAD
	var card := _log_card(accent)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	row.add_child(_log_race_portrait(String(d.get("race", "human")), accent))

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	row.add_child(col)

	var title := Label.new()
	title.text = (Loc.t("Victoire contre %s") if win else Loc.t("Défaite contre %s")) % String(d.get("village", ""))
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", accent)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD
	col.add_child(title)
	col.add_child(_small_label("%s  ·  %s %s Nv.%d" % [String(d.get("time", "")), Loc.t("Campement"), _race_label(String(d.get("race", "human"))), int(d.get("level", 1))]))

	# Butin (images de ressources) ou mention d'absence de butin.
	var resources: Dictionary = d.get("resources", {})
	var thralls: int = int(d.get("thralls", 0))
	if win and (not resources.is_empty() or thralls > 0):
		var loot := HFlowContainer.new()
		loot.add_theme_constant_override("h_separation", 12)
		loot.add_theme_constant_override("v_separation", 2)
		for res_id in resources:
			var chip := HBoxContainer.new()
			chip.add_theme_constant_override("separation", 4)
			chip.add_child(Hud.make_resource_icon(String(res_id), 20.0))
			chip.add_child(_loot_amount_label(int(resources[res_id])))
			loot.add_child(chip)
		if thralls > 0:
			var thrall_data: UnitData = GameData.get_unit("thrall")
			var chip2 := HBoxContainer.new()
			chip2.add_theme_constant_override("separation", 4)
			if thrall_data != null:
				chip2.add_child(Hud.make_unit_portrait(thrall_data, 24.0, UiTheme.COL_GOLD, true))
			chip2.add_child(_loot_amount_label(thralls))
			loot.add_child(chip2)
		col.add_child(loot)
	elif not win:
		col.add_child(_small_label(Loc.t("Aucun butin"), LOG_BAD, 13))

	# Troupe, pertes, chances.
	var stats := HFlowContainer.new()
	stats.add_theme_constant_override("h_separation", 14)
	stats.add_child(Hud.make_stat_pair(Hud.StatIconScript.Kind.SWORD, Loc.t("%d engagés") % int(d.get("sent", 0))))
	var lost: int = int(d.get("lost", 0))
	var lost_pair := Hud.make_stat_pair(Hud.StatIconScript.Kind.HEART, Loc.t("%d perdus") % lost)
	if lost > 0:
		lost_pair.modulate = Color(1.0, 0.65, 0.6)
	stats.add_child(lost_pair)
	stats.add_child(Hud.make_stat_pair(Hud.StatIconScript.Kind.POWER, Loc.t("%d %% de chances") % int(round(float(d.get("chance", 0.0)) * 100.0))))
	col.add_child(stats)

	var note: String = String(d.get("note", ""))
	if note != "":
		col.add_child(_small_label(note, UiTheme.COL_TEXT_DIM, 13))
	var who: String = Loc.t("Commandement : vous") if bool(d.get("commanded", false)) else Loc.t("Commandement : le Commandant")
	if bool(d.get("absent", false)):
		who += Loc.t(" (pendant votre absence)")
	col.add_child(_small_label(who))
	return card


func _build_assault_card(d: Dictionary) -> Control:
	var card := _log_card(LOG_WARN)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	row.add_child(_log_race_portrait(String(d.get("race", "human")), LOG_WARN))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	row.add_child(col)
	var title := Label.new()
	title.text = Loc.t("Assaut lancé contre %s") % String(d.get("village", ""))
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", LOG_WARN)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD
	col.add_child(title)
	col.add_child(_small_label("%s  ·  %s %s Nv.%d" % [String(d.get("time", "")), Loc.t("Campement"), _race_label(String(d.get("race", "human"))), int(d.get("level", 1))]))
	var troop := HFlowContainer.new()
	troop.add_theme_constant_override("h_separation", 10)
	var units: Dictionary = d.get("units", {})
	for unit_id in units:
		var ud: UnitData = GameData.get_unit(String(unit_id))
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 3)
		if ud != null:
			chip.add_child(Hud.make_unit_portrait(ud, 28.0, UiTheme.COL_GOLD, true))
		chip.add_child(_small_label("×%d" % int(units[unit_id]), UiTheme.COL_TEXT, 14))
		troop.add_child(chip)
	col.add_child(troop)
	return card


func _build_text_row(d: Dictionary) -> Control:
	var color: Color = UiTheme.COL_TEXT
	match String(d.get("tone", "info")):
		"good":
			color = LOG_GOOD
		"bad":
			color = LOG_BAD
		"gold":
			color = UiTheme.COL_TEXT_GOLD
		"dim":
			color = UiTheme.COL_TEXT_DIM
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var res_id: String = String(d.get("res", ""))
	if res_id != "":
		var icon: TextureRect = Hud.make_resource_icon(res_id, 22.0)
		icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(icon)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)
	col.add_child(_small_label(String(d.get("time", ""))))
	var text := Label.new()
	text.text = String(d.get("text", ""))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD
	text.add_theme_color_override("font_color", color)
	col.add_child(text)
	return row
