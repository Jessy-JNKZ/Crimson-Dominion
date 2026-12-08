class_name WorldMapGenerator
extends RefCounted

## Génère les DONNÉES de la Carte du monde (biomes, gisements, villages) à
## partir d'une graine (seed), sans instancier le moindre Node visuel —
## contrairement à l'ancien world_map_controller._generate_map(), qui
## créait un ResourceNode/VillageMarker (avec Button/Label/ProgressBar) pour
## chacun d'entre eux. Utilisé désormais à la création d'une nouvelle partie
## (scripts/menu/new_game_setup_controller.gd), AVANT même que le joueur
## n'entre dans l'Empire : la carte est générée et sauvegardée une bonne
## fois pour toutes, et world_map_controller.gd n'a plus qu'à la LIRE et en
## instancier les entités (paresseusement, voir son second brouillard de
## chargement d'assets) plutôt que de la (re)générer à la volée.
##
## Le résultat a exactement la forme attendue par
## world_map_controller._restore_map() : un Dictionary avec "biome_seed",
## "resource_nodes" (Array de Dictionary) et "villages" (Array de
## Dictionary), chaque entité dans son état initial ("idle", réserve pleine).

const GRID_W := 360
const GRID_H := 360

## Bruit d'élévation partagé avec world_map_controller.gd (relief/hillshade
## ET texture d'eau — voir _biome_texture_for_cell/_shade_for_cell là-bas) :
## calculé UNE SEULE FOIS ici plutôt que dupliqué dans les deux scripts, pour
## garantir que "quelles cellules sont de l'eau" reste rigoureusement
## identique entre la génération (placement des gisements/villages, cette
## classe) et l'affichage/pathfinding (world_map_controller). Seed dérivée de
## la graine de la carte (+3, comme _biome_border_noise/+1 et
## _biome_variant_noise/+2 dans world_map_controller) pour rester
## indépendante des deux autres bruits tout en restant déterministe.
const WATER_THRESHOLD := -0.45
static var _elev_noise: FastNoiseLite
static var _elev_noise_seed: int = -0x7fffffff # ne correspond à aucune vraie graine


static func _elevation_noise_for(seed_value: int) -> FastNoiseLite:
	if _elev_noise == null or _elev_noise_seed != seed_value:
		_elev_noise = FastNoiseLite.new()
		_elev_noise.seed = seed_value + 3
		_elev_noise.frequency = 0.025
		_elev_noise.fractal_octaves = 3
		_elev_noise_seed = seed_value
	return _elev_noise


static func elevation_at(cell: Vector2i, seed_value: int) -> float:
	return _elevation_noise_for(seed_value).get_noise_2d(float(cell.x), float(cell.y))


## Vrai sous le seuil d'élévation le plus bas : une étendue d'eau, où aucun
## gisement/village ne doit être placé (voir _is_free) et que les troupes ne
## peuvent pas traverser (voir world_map_controller._setup_pathfinding).
## Le bruit d'élévation ignore totalement l'emplacement de l'Empire (voir
## EMPIRE_KEEPOUT_SIZE) : sans l'exception ci-dessous, le Trône pouvait se
## retrouver planté en pleine mer selon la graine — jamais d'eau sous la
## zone réservée au joueur, quoi que dise le bruit.
static func is_water(cell: Vector2i, seed_value: int) -> bool:
	if _is_in_empire_keepout(cell):
		return false
	return elevation_at(cell, seed_value) < WATER_THRESHOLD


static func _is_in_empire_keepout(cell: Vector2i) -> bool:
	var center := Vector2i(GRID_W / 2, GRID_H / 2)
	var half := EMPIRE_KEEPOUT_SIZE / 2
	return absi(cell.x - center.x) <= half and absi(cell.y - center.y) <= half

## Bruit de biome partagé (voir _elevation_noise_for ci-dessus, même
## principe) : centralisé ici plutôt que dupliqué dans world_map_controller.gd
## ET empire_view.gd (ce dernier n'a besoin de connaître le biome que d'UNE
## seule cellule — celle sous le Trône — pour habiller le sol de l'Empire du
## même sol que sur la Carte du monde, voir empire_view._setup_ground).
static var _biome_noise: FastNoiseLite
static var _biome_border_noise: FastNoiseLite
static var _biome_noise_seed: int = -0x7fffffff


static func _ensure_biome_noise(seed_value: int) -> void:
	if _biome_noise != null and _biome_noise_seed == seed_value:
		return
	_biome_noise = FastNoiseLite.new()
	_biome_noise.seed = seed_value
	_biome_noise.frequency = 0.045
	_biome_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	# Bruit à bien plus haute fréquence que _biome_noise, dérivé de la même
	# graine (mais pas identique — décalage fixe — sinon il ne ferait
	# qu'amplifier _biome_noise au lieu de le perturber différemment) : vient
	# légèrement dévier chaque cellule PRÈS d'une frontière, pour casser le
	# contour mathématiquement parfait — et donc très régulier/"carré" —
	# d'un simple bruit de Perlin à seuils fixes.
	_biome_border_noise = FastNoiseLite.new()
	_biome_border_noise.seed = seed_value + 1
	_biome_border_noise.frequency = 0.35
	_biome_border_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_biome_noise_seed = seed_value


## Identifiant de biome de sol ("mountain"/"sand"/"plains"/"forest") pour une
## cellule donnée — ne couvre PAS l'eau, une notion séparée basée sur
## l'élévation (voir is_water, à vérifier par l'appelant AVANT si besoin).
static func biome_id_at(cell: Vector2i, seed_value: int) -> String:
	_ensure_biome_noise(seed_value)
	var n: float = _biome_noise.get_noise_2d(float(cell.x), float(cell.y))
	n += _biome_border_noise.get_noise_2d(float(cell.x), float(cell.y)) * 0.06
	if n < -0.35:
		return "mountain"
	elif n < -0.05:
		return "sand"
	elif n < 0.35:
		return "plains"
	else:
		return "forest"

## Affinité de biome par type de gisement (demandé) : "preferred" augmente
## fortement la chance d'apparaître sur l'un de ces biomes SANS l'imposer
## (voir _place, une partie des tentatives seulement l'exige, le reste
## retombe sur n'importe quel biome autorisé — pour ne jamais bloquer la
## génération si un biome donné est rare sur la carte) ; "excluded" est en
## revanche un INTERDIT absolu (ex. jamais de forêt sur les zones rocheuses),
## vérifié à chaque tentative, y compris celles qui ignorent "preferred".
## Un type absent de ce dictionnaire n'a aucune affinité (apparaît partout,
## comme avant ce changement).
const NODE_BIOME_AFFINITY := {
	"forest": {"preferred": ["forest", "plains"], "excluded": ["mountain"]},
	"quarry": {"preferred": ["mountain"], "excluded": []},
	"iron_deposit": {"preferred": ["mountain"], "excluded": []},
	"coal_deposit": {"preferred": ["mountain"], "excluded": []},
	"copper_deposit": {"preferred": ["mountain"], "excluded": []},
	"silver_deposit": {"preferred": ["mountain"], "excluded": []},
	"gold_deposit": {"preferred": ["mountain", "sand"], "excluded": []},
	"mithril_deposit": {"preferred": ["mountain"], "excluded": []},
	"obsidian_deposit": {"preferred": ["mountain", "sand"], "excluded": []},
	"adamantine_deposit": {"preferred": ["mountain"], "excluded": []},
}

## Affinité de biome par race de campement (demandé), même principe que
## NODE_BIOME_AFFINITY ci-dessus. Humain et Mort-Vivant sont volontairement
## ABSENTS de ce dictionnaire ("apparaissent partout", demandé) : _place()
## traite une entrée manquante comme "aucune affinité", exactement comme
## l'ancien comportement uniforme.
const VILLAGE_BIOME_AFFINITY := {
	"elf": {"preferred": ["forest", "plains"], "excluded": []},
	"saurien": {"preferred": ["sand"], "excluded": []},
	"orc": {"preferred": ["plains", "mountain"], "excluded": []},
	"nain": {"preferred": ["mountain"], "excluded": []},
	"loup_garou": {"preferred": ["forest"], "excluded": []},
	"sorciere": {"preferred": ["forest"], "excluded": []},
	"demon": {"preferred": ["mountain", "sand"], "excluded": []},
}

## Exposant de la distribution polaire biaisée en distance (voir _place) :
## un exposant > 1 tasse les tirages près du centre (r = max_radius *
## rng.randf()^exposant, et randf()^k pour k>1 reste statistiquement proche
## de 0), un exposant < 1 les étale au contraire vers les bords. Utilisé pour
## qu'un campement/gisement faible ait plus de chance d'apparaître PRÈS de
## l'Empire, et un campement/gisement fort ou rare plus de chance d'apparaître
## LOIN (demandé) — un simple biais statistique, jamais un mur dur : rien
## n'empêche un campement puissant d'apparaître par chance tout près.
## Adouci (2.5 -> 1.6, signalé) : à 2.5, le biais "faible/commun = proche"
## entassait la plupart des ressources communes et campements faibles dans un
## tout petit rayon autour de l'Empire, cumulé aux grosses plages de comptage
## d'alors (voir NODE_COUNT_RANGE/HUMAN_COUNT_RANGE, réduites aussi) — la
## zone de départ devenait illisible. Reste un vrai biais statistique (voir
## _place), juste moins agressif.
const DIST_BIAS_NEAR_EXPONENT := 1.6
## Adouci (0.4 -> 0.6, signalé) : à 0.4 (r moyen ≈ 71% du rayon max, soit
## ~125 cases sur une carte 360x360), les ressources/campements les plus
## puissants finissaient trop souvent tirés jusqu'aux confins de la carte —
## combiné à leur faible nombre d'alors, cela pouvait obliger le joueur à
## traverser toute la carte pour la moindre pépite d'Adamantite ou le
## campement Démon. Reste significativement plus loin que le biais "proche"
## (voir DIST_BIAS_NEAR_EXPONENT) : juste moins extrême.
const DIST_BIAS_FAR_EXPONENT := 0.6

const NODE_TYPES := ["forest", "quarry", "iron_deposit", "coal_deposit"]
## Densité revue nettement À LA BAISSE (signalé : la carte précédente
## entassait gisements et campements au point de se chevaucher visuellement,
## surtout tout près de l'Empire — voir aussi DIST_BIAS_NEAR_EXPONENT
## ci-dessous, dont l'effet s'ajoutait à des plages déjà trop hautes). Reste
## volontairement très en dessous du nombre de cellules disponibles
## (360*360=129 600), la carte est donc loin d'être saturée même à cette
## densité réduite.
const NODE_COUNT_RANGE := Vector2i(40, 55) # par type

## Plancher de distance_bias_t pour les ressources de départ (voir generate()
## ci-dessous) — demandé : "augmente la distance max d'apparition des zones
## de premier niveau... cela devrait mieux les dispatcher", puis ajusté à
## 0.5 (Zone 1, valeur exacte demandée) une fois Or/Fer/Charbon constatés
## encore trop souvent proches de l'Empire malgré un premier essai à 0.3 —
## voir aussi RARE_NODE_TYPES (Zone 2 : 0.8, ajustée en même temps) et
## EXOTIC_NODE_TYPES (Zone 3 : 1.0, déjà à sa valeur finale) plus bas.
const NODE_NEAR_DIST_T := 0.5

## Métaux précieux : nettement plus rares que bois/pierre/fer/charbon, mais
## pas exotiques — de vrais gisements existent, juste moins nombreux.
## Relevé (8-14 -> 20-28, signalé) : contrairement à NODE_COUNT_RANGE
## ci-dessus (biais "proche", voir DIST_BIAS_NEAR_EXPONENT), ces gisements
## sont tirés vers les zones ÉLOIGNÉES de l'Empire (voir dist_t dans
## generate()) — une zone bien plus vaste (l'anneau externe d'un cercle
## couvre bien plus de cases que son cœur), donc un compte plus élevé ici ne
## recrée PAS l'entassement près de l'Empire signalé précédemment : au
## contraire, ça évite qu'un gisement rare se retrouve isolé quelque part
## sur une carte de 129 600 cases, obligeant le joueur à la traverser en
## entier pour la moindre pépite.
const RARE_NODE_TYPES := ["copper_deposit", "silver_deposit", "gold_deposit"]
const RARE_NODE_COUNT_RANGE := Vector2i(20, 28) # par type

## Matériaux exotiques (mithril, obsidienne, adamantine) : les plus rares de
## la carte, mais pas au point d'être introuvables (relevé 3-5 -> 10-14,
## même signalement que RARE_NODE_COUNT_RANGE ci-dessus) — une rareté
## relative (moitié moins nombreux que les métaux précieux) plutôt
## qu'absolue.
const EXOTIC_NODE_TYPES := ["mithril_deposit", "obsidian_deposit", "adamantine_deposit"]
const EXOTIC_NODE_COUNT_RANGE := Vector2i(10, 14) # par type

## Les campements humains sont la ressource première alimentant la
## Population (Sang classique + Thralls, voir VillageMarker._resolve_victory) :
## nettement plus nombreux que les raids des autres races, et générés à la
## volée (voir _generate_human_village_name) plutôt que limités à une liste
## figée. Les autres races ont chacune leur propre plage ("count_range" dans
## VILLAGE_RACES ci-dessous) plutôt qu'une plage unique partagée : l'ordre
## de puissance demandé (voir VillageMarker.RACE_POWER_MULT) va de pair avec
## un ordre de rareté inverse — Mort-Vivant/Orc/Saurien/Elfe très communs,
## jusqu'au Démon, UNIQUE sur toute la Carte (le campement le plus puissant).
## Plage réduite (comme NODE_COUNT_RANGE ci-dessus, même signalement) puis
## encore abaissée (80-110 -> 50-65, signalé à nouveau) : même avec le rang
## de distance désormais fixe par race (voir VILLAGE_DISTANCE_TIER),
## Mort-Vivant ET Humain restent les deux races les plus PROCHES de
## l'Empire (rangs 0 et 1) — un total encore trop élevé à eux deux y
## recréait un entassement près du Trône.
const HUMAN_COUNT_RANGE := Vector2i(50, 65)

const LEVEL_WEIGHTS := [[1, 55], [2, 32], [3, 13]]

## Distribution de niveau SELON le niveau du Trône du joueur au moment où un
## campement est révélé pour la PREMIÈRE fois (voir world_map_controller.
## _instantiate_village_entry/VillageMarker.level_finalized) — demandé (suite
## à l'audit) : la difficulté doit suivre la progression du joueur, mais
## seulement pour les campements qui deviennent accessibles APRÈS coup,
## jamais en retouchant un campement déjà repéré (verrouillé une bonne fois
## pour toutes à sa première instanciation). Indexé par (niveau du Trône - 1) ;
## le palier 1 reprend exactement LEVEL_WEIGHTS (utilisée telle quelle à la
## génération de la carte, où le Trône est toujours au niveau 1 ou pas encore
## posé) ; chaque palier suivant déplace progressivement le poids vers les
## niveaux de campement les plus élevés.
const LEVEL_WEIGHTS_BY_THRONE := [
	[[1, 55], [2, 32], [3, 13]], # Trône Nv.1 (= LEVEL_WEIGHTS)
	[[1, 45], [2, 35], [3, 20]], # Trône Nv.2
	[[1, 30], [2, 40], [3, 30]], # Trône Nv.3
	[[1, 15], [2, 35], [3, 50]], # Trône Nv.4
	[[1, 5], [2, 25], [3, 70]], # Trône Nv.5
]

const VILLAGE_RACES := {
	"human": {"loot_resources": ["blood"], "icon": "V", "color": Color(0.55, 0.42, 0.28)},
	"mort_vivant": {
		"loot_resources": ["bone_dust"], "icon": "M", "color": Color(0.2, 0.28, 0.22),
		# Relevé (14-18 -> 35-45, signalé) puis abaissé avec HUMAN_COUNT_RANGE
		# (35-45 -> 20-26, même signalement) : le biais de distance (voir
		# _village_distance_bias/VILLAGE_DISTANCE_TIER) place Mort-Vivant et
		# Humain sur deux rangs ADJACENTS (0 et 1) — un écart volontairement
		# modeste, ces deux races étant censées rester comparables (les plus
		# "communes/faibles" de la Carte), mais toutes deux TROP nombreuses
		# ensemble près de l'Empire à ces niveaux.
		"count_range": Vector2i(20, 26),
		"names": ["Charnier-Gris", "Veillée-des-Cendres", "Crypte-Oubliée", "Nécropole-Basse", "Camp des Linceuls", "Ossuaire-Errant"],
	},
	"orc": {
		"loot_resources": ["blood_orc", "bone_dust"], "icon": "G", "color": Color(0.3, 0.42, 0.18),
		# Relevé (10-14 -> 22-28, signalé, même raisonnement que
		# RARE_NODE_COUNT_RANGE — voir plus haut) : biaisé loin de l'Empire,
		# une zone bien plus vaste, donc un compte plus élevé n'y recrée pas
		# l'entassement observé près de l'Empire avec les races faibles.
		"count_range": Vector2i(22, 28),
		"names": [
			"Krag-Dur", "Gorge-de-Fer", "Camp du Croc", "Rocs-Brisés", "Hurlebois", "Dent-Noire",
			"Poing-de-Sang", "Tanière du Loup", "Crâne-Fendu", "Ravin-Hurlant", "Camp des Cendres",
			"Griffe-Noire", "Bastion d'Os", "Terre-Brûlée",
		],
	},
	"saurien": {
		"loot_resources": ["wood", "stone"], "icon": "R", "color": Color(0.45, 0.32, 0.16),
		"count_range": Vector2i(18, 24),
		"names": ["Fange-Écailles", "Marais-du-Croc", "Nid-des-Brumes", "Vase-Profonde", "Camp du Serpent", "Rive-Putride"],
	},
	"elf": {
		"loot_resources": ["blood_elf", "wood"], "icon": "S", "color": Color(0.22, 0.42, 0.38),
		"count_range": Vector2i(16, 20),
		"names": [
			"Sylvenoire", "Lame-de-Lune", "Aubelune", "Cœur-Vert", "Étoile-Feuille", "Brume-d'Argent",
			"Rêve-d'Argent", "Ombre-Feuille", "Larme-de-Saule", "Clair-de-Brume", "Val-des-Fées",
			"Chant-du-Vent", "Racine-d'Ombre", "Voile-Céleste",
		],
	},
	"nain": {
		"loot_resources": ["copper_ore", "iron"], "icon": "D", "color": Color(0.4, 0.4, 0.46),
		"count_range": Vector2i(12, 16),
		"names": ["Forge-Profonde", "Barbe-de-Granit", "Puits-du-Marteau", "Halle-des-Braises", "Camp de l'Enclume", "Roc-Tonnerre"],
	},
	"loup_garou": {
		"loot_resources": ["blood_werewolf", "iron"], "icon": "L", "color": Color(0.32, 0.28, 0.24),
		"count_range": Vector2i(8, 11),
		"names": ["Croc-Hurlant", "Tanière-Sanglante", "Meute-des-Ombres", "Griffe-Lunaire", "Antre-du-Loup", "Ravin-des-Hurleurs"],
	},
	"sorciere": {
		"loot_resources": ["blood_witch", "silver_ore"], "icon": "W", "color": Color(0.4, 0.24, 0.46),
		"count_range": Vector2i(5, 7),
		"names": ["Chaudron-Noir", "Bois-des-Sortilèges", "Cercle-Maudit", "Marais-des-Murmures", "Flèche-d'Ébène", "Nid-de-Corbeaux"],
	},
	## Le campement le plus puissant des raids "ordinaires" (voir
	## VillageMarker.RACE_POWER_MULT) — mais PLUS l'unique ennemi spécial de
	## la Carte (demandé) : ce rôle revient désormais au Roi Démon
	## (DemonKingMarker, race dédiée "demon_king" nettement plus puissante
	## encore — étend VillageMarker mais reste une entité séparée, spawnée
	## à part par world_map_controller._maybe_spawn_demon_king, jamais via
	## cette génération de campements). Sans plus rien
	## d'unique à protéger ici, ce campement suit le même rééquilibrage que
	## les autres races (voir plus haut) : toujours le plus rare (mult 2.5,
	## la plus haute), mais pas au point d'être unique — plusieurs
	## exemplaires, un peu moins nombreux que Sorcière.
	"demon": {
		"loot_resources": ["blood_demon", "obsidian"], "icon": "†", "color": Color(0.5, 0.08, 0.1),
		"count_range": Vector2i(3, 5),
		"names": [
			"Gouffre des Damnés", "Faille Ardente", "Autel des Cendres", "Brasier Infernal",
			"Cratère Maudit", "Fosse des Suppliciés",
		],
	},
}

const HUMAN_NAME_PREFIXES := ["Val", "Fosse", "Pierre", "Haute", "Bas", "Pont", "Grise", "Puits", "Ronce", "Cendre", "Nuit", "Brume", "Sombre", "Larme", "Corbeau", "Vieux", "Malfort", "Loup", "Frisson", "Noir"]
const HUMAN_NAME_SUFFIXES := ["mare", "crique", "brume", "clos", "gris", "vieux", "noire", "fontaine", "bourg", "champ", "bois", "roche", "combe", "lande", "creux", "ruisseau", "val", "moulin", "rive", "essart"]

## Préfixes/suffixes combinés au hasard (même principe que HUMAN_NAME_
## PREFIXES/SUFFIXES ci-dessus, voir _generate_race_village_name) pour
## chaque race NON humaine une fois sa liste de noms écrits à la main
## (VILLAGE_RACES[race]["names"]) épuisée — bug corrigé (signalé) : un
## numéro en suffixe ("Ossuaire-Errant 4") comblait jusqu'ici ce manque, mais
## la police vampirique du mini-jeu de combat (voir CombatMinigame/UiTheme.
## speaker_name_font) n'a pas de glyphe pour les chiffres, affichant un
## rectangle vide à la place. Un mot de plus, jamais un chiffre, quelle que
## soit la race ou son nombre de campements.
const RACE_NAME_PREFIXES := {
	"mort_vivant": ["Charnier", "Veillée", "Crypte", "Nécropole", "Ossuaire", "Sépulcre", "Catacombe", "Linceul", "Tombeau", "Suaire", "Reliquaire", "Mausolée", "Cendre", "Charogne"],
	"orc": ["Krag", "Gorge", "Rocs", "Hurle", "Dent", "Poing", "Tanière", "Crâne", "Ravin", "Griffe", "Bastion", "Terre", "Camp", "Dague"],
	"saurien": ["Fange", "Marais", "Nid", "Vase", "Rive", "Bourbier", "Lagune", "Tourbière", "Écume", "Croc", "Vasière", "Mangrove"],
	"elf": ["Sylve", "Lame", "Aube", "Cœur", "Étoile", "Brume", "Rêve", "Ombre", "Larme", "Clair", "Val", "Chant", "Racine", "Voile"],
	"nain": ["Forge", "Barbe", "Puits", "Halle", "Roc", "Veine", "Marteau", "Enclume", "Galerie", "Foyer", "Pic", "Fournaise"],
	"loup_garou": ["Croc", "Tanière", "Meute", "Griffe", "Antre", "Ravin", "Hurle", "Repaire", "Terrier", "Clairière"],
	"sorciere": ["Chaudron", "Bois", "Cercle", "Marais", "Flèche", "Nid", "Autel", "Grimoire", "Sabbat", "Brasero"],
}
const RACE_NAME_SUFFIXES := {
	"mort_vivant": ["Gris", "des-Cendres", "Oubliée", "Basse", "Errant", "des-Brumes", "Livide", "Sombre", "des-Corbeaux", "Décharné", "Silencieux", "des-Ossements", "Blafard", "des-Linceuls"],
	"orc": ["Dur", "de-Fer", "du-Croc", "Brisés", "bois", "Noire", "de-Sang", "du-Loup", "Fendu", "Hurlant", "des-Cendres", "d'Os", "Brûlée", "Rouillée"],
	"saurien": ["Écailles", "du-Croc", "des-Brumes", "Profonde", "du-Serpent", "Putride", "des-Roseaux", "Visqueuse", "du-Lézard", "Stagnante", "des-Sangsues", "Croupie"],
	"elf": ["noire", "de-Lune", "lune", "Vert", "Feuille", "d'Argent", "d'Argent", "Feuille", "de-Saule", "de-Brume", "des-Fées", "du-Vent", "d'Ombre", "Céleste"],
	"nain": ["Profonde", "de-Granit", "du-Marteau", "des-Braises", "de-l'Enclume", "Tonnerre", "de-Fer", "des-Forges", "Ancestrale", "du-Filon"],
	"loup_garou": ["Hurlant", "Sanglante", "des-Ombres", "Lunaire", "du-Loup", "des-Hurleurs", "de-la-Meute", "Écorché", "des-Crocs", "Nocturne"],
	"sorciere": ["Noir", "des-Sortilèges", "Maudit", "des-Murmures", "d'Ébène", "de-Corbeaux", "des-Cendres", "Ensorcelé", "du-Chaos", "Interdit"],
}


## Voir RACE_NAME_PREFIXES/SUFFIXES ci-dessus : combine les deux au hasard
## pour cette race une fois sa liste de noms écrits à la main épuisée — même
## principe que _generate_human_village_name, jamais de chiffre en repli
## (voir son commentaire).
static func _generate_race_village_name(rng: RandomNumberGenerator, used: Dictionary, race_id: String) -> String:
	var prefixes: Array = RACE_NAME_PREFIXES.get(race_id, HUMAN_NAME_PREFIXES)
	var suffixes: Array = RACE_NAME_SUFFIXES.get(race_id, HUMAN_NAME_SUFFIXES)
	var name: String = ""
	for attempt in range(200):
		name = "%s-%s" % [prefixes[rng.randi_range(0, prefixes.size() - 1)], suffixes[rng.randi_range(0, suffixes.size() - 1)]]
		if not used.has(name):
			used[name] = true
			return name
	# Repli ultime (200 tirages tous entrés en collision : pratiquement
	# jamais atteint vu la taille de ces listes face au nombre de campements
	# par race) : un doublon occasionnel entre deux campements, sans intérêt
	# de jeu l'un pour l'autre, passe totalement inaperçu — un chiffre à la
	# place, lui, casserait l'affichage dans la police vampirique.
	used[name] = true
	return name

## Case du Trône réservée en plein centre (voir world_map_controller
## _place_player_empire) + une marge de sécurité : réservée ICI, à la
## génération, plutôt que seulement au moment d'afficher le marqueur — sinon
## un gisement/village généré AVANT que le joueur n'ait placé son Trône
## pouvait s'y superposer (le Trône n'apparaissait alors plus, recouvert).
const EMPIRE_KEEPOUT_SIZE := 7

## Emplacement de l'Empire du Roi Démon (voir DemonKingMarker/
## world_map_controller._maybe_spawn_demon_king) — TOUJOURS en haut de la
## carte (demandé), réservé dès la génération comme EMPIRE_KEEPOUT_SIZE
## ci-dessus même si le marqueur lui-même n'apparaît que bien plus tard (à
## l'Âge de l'Argent et de l'Or, voir TechManager.AGE_NAMES) : sans cette
## réservation précoce, un village/gisement déjà généré à cet endroit avant
## que le joueur n'atteigne cette ère se retrouverait recouvert d'un coup.
const DEMON_KING_SIZE := 6
const DEMON_KING_TOP_MARGIN := 10
const DEMON_KING_CELL := Vector2i(GRID_W / 2 - DEMON_KING_SIZE / 2, DEMON_KING_TOP_MARGIN)


static func generate(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var occupied: Dictionary = {} # Vector2i -> true, occupation légère (pas de BuildGrid complet nécessaire ici)
	var used_human_names: Dictionary = {}

	var center := Vector2i(GRID_W / 2, GRID_H / 2)
	var keepout_start := center - Vector2i(EMPIRE_KEEPOUT_SIZE / 2, EMPIRE_KEEPOUT_SIZE / 2)
	_occupy(occupied, keepout_start, Vector2i(EMPIRE_KEEPOUT_SIZE, EMPIRE_KEEPOUT_SIZE))
	_occupy(occupied, DEMON_KING_CELL, Vector2i(DEMON_KING_SIZE, DEMON_KING_SIZE))

	var resource_nodes: Array = []
	for type_id in NODE_TYPES + RARE_NODE_TYPES + EXOTIC_NODE_TYPES:
		var data: ResourceNodeData = GameData.get_resource_node(type_id)
		if data == null:
			continue
		var count_range: Vector2i = NODE_COUNT_RANGE
		# Éloignement de l'Empire selon la rareté (demandé) : les ressources de
		# départ (bois/pierre/fer/charbon, NODE_TYPES) ont plus de chance
		# d'apparaître PRÈS de l'Empire, les minéraux rares un peu plus loin,
		# les matériaux exotiques nettement plus loin encore (t=1) — voir
		# DIST_BIAS_*_EXPONENT/_place. NODE_NEAR_DIST_T (plus 0.0, demandé :
		# "augmente la distance max d'apparition des zones de premier
		# niveau... cela devrait mieux les dispatcher") : à t=0 exactement, le
		# biais "proche" (DIST_BIAS_NEAR_EXPONENT) entassait trop de
		# bois/pierre/fer/charbon dans un petit rayon autour de l'Empire — un
		# plancher plutôt que de toucher à l'exposant lui-même (partagé avec
		# les gisements rares/exotiques et les campements les plus puissants,
		# jamais visés par cette demande).
		var dist_t := NODE_NEAR_DIST_T # Zone 1 : 0.5
		if RARE_NODE_TYPES.has(type_id):
			count_range = RARE_NODE_COUNT_RANGE
			dist_t = 0.8 # Zone 2 : 0.8 (était 0.55)
		elif EXOTIC_NODE_TYPES.has(type_id):
			count_range = EXOTIC_NODE_COUNT_RANGE
			dist_t = 1.0 # Zone 3 : 1.0 (déjà à cette valeur, inchangée)
		var affinity: Dictionary = NODE_BIOME_AFFINITY.get(type_id, {})
		var preferred_biomes: Array = affinity.get("preferred", [])
		var excluded_biomes: Array = affinity.get("excluded", [])
		var count: int = rng.randi_range(count_range.x, count_range.y)
		for i in range(count):
			var entry: Dictionary = _place(rng, occupied, data.size, seed_value, preferred_biomes, excluded_biomes, dist_t)
			if entry.is_empty():
				continue
			var level: int = _random_level(rng)
			var variant: Dictionary = _roll_sprite_variant(rng)
			resource_nodes.append({
				"type": type_id, "cell_x": entry["cell"].x, "cell_y": entry["cell"].y, "level": level,
				"remaining": float(data.base_amount) * float(ResourceNode.LEVEL_AMOUNT_MULT.get(level, 1.0)),
				"state": "idle", "assigned_units": [], "pending_units": [],
				"sprite_variant": variant["variant"], "sprite_mirrored": variant["mirrored"],
			})

	var villages: Array = []
	for race_id in VILLAGE_RACES.keys():
		var race_info: Dictionary = VILLAGE_RACES[race_id]
		var count_range: Vector2i = HUMAN_COUNT_RANGE if race_id == "human" else race_info.get("count_range", Vector2i(10, 14))
		var count: int = rng.randi_range(count_range.x, count_range.y)
		var size := Vector2i(2, 2)
		var affinity: Dictionary = VILLAGE_BIOME_AFFINITY.get(race_id, {})
		var preferred_biomes: Array = affinity.get("preferred", [])
		var excluded_biomes: Array = affinity.get("excluded", [])
		# Biais de distance calculé UNE FOIS par race (voir
		# _village_distance_bias/VILLAGE_DISTANCE_TIER) — il ne dépend plus
		# du niveau tiré (voir le commentaire de VILLAGE_DISTANCE_TIER), donc
		# plus besoin de tirer le niveau AVANT le placement pour ce calcul ;
		# gardé quand même avant _place ici pour ne pas changer l'ordre de
		# consommation du RNG entre deux runs avec la même graine.
		var dist_t: float = _village_distance_bias(race_id)
		if race_id == "human":
			for i in range(count):
				var level: int = _random_level(rng)
				var entry: Dictionary = _place(rng, occupied, size, seed_value, preferred_biomes, excluded_biomes, dist_t)
				if entry.is_empty():
					continue
				var variant: Dictionary = _roll_sprite_variant(rng)
				villages.append(_village_entry(_generate_human_village_name(rng, used_human_names), race_id, entry["cell"], level, variant))
		else:
			var names: Array = race_info["names"].duplicate()
			names.shuffle() # ordre non déterministe par la graine, mais purement cosmétique (quel nom va à quel village) : sans effet sur la disposition de la carte elle-même
			# Une fois la liste écrite à la main épuisée, complète au hasard
			# (voir _generate_race_village_name) plutôt que de plafonner le
			# nombre de campements à sa taille (mini(count, names.size()))
			# ou de répéter un nom avec un numéro en suffixe (bug corrigé,
			# signalé — la police vampirique du mini-jeu de combat n'a pas
			# de glyphe pour les chiffres) : Mort-Vivant et Orc, par exemple,
			# ont besoin de bien plus de campements que de noms écrits à la
			# main. Les noms déjà pris (liste ET générés) alimentent le même
			# dictionnaire de déduplication, pour ne jamais générer un
			# doublon d'un nom écrit à la main.
			var used_race_names: Dictionary = {}
			for existing_name in names:
				used_race_names[existing_name] = true
			for i in range(count):
				var level: int = _random_level(rng)
				var entry: Dictionary = _place(rng, occupied, size, seed_value, preferred_biomes, excluded_biomes, dist_t)
				if entry.is_empty():
					continue
				var variant: Dictionary = _roll_sprite_variant(rng)
				var village_name: String = String(names[i]) if i < names.size() else _generate_race_village_name(rng, used_race_names, race_id)
				villages.append(_village_entry(village_name, race_id, entry["cell"], level, variant))

	return {
		"biome_seed": seed_value,
		"resource_nodes": resource_nodes,
		"villages": villages,
		"fog_revealed": [],
	}


static func _village_entry(village_name: String, race_id: String, cell: Vector2i, level: int, variant: Dictionary) -> Dictionary:
	return {
		"name": village_name, "race": race_id, "cell_x": cell.x, "cell_y": cell.y, "level": level,
		"state": "idle", "assigned_units": {}, "hp": 0.0, "max_hp": 0.0, "troop_hp": 0.0, "troop_max_hp": 0.0,
		"last_outcome": "", "sprite_variant": variant["variant"], "sprite_mirrored": variant["mirrored"],
		# Nom/niveau masqués tant qu'aucune troupe n'est arrivée sur place —
		# voir VillageMarker.scouted/on_arrived_outbound.
		"scouted": false,
	}


## Choisit, au moment de la génération (donc de façon déterministe pour une
## même graine — pas recalculé plus tard), quelle variante d'illustration
## (0 ou 1, voir *_deposit.tres/VILLAGE_RACES "sprites") afficher pour cette
## entité, et si elle est retournée en miroir horizontal — casse la
## répétition visuelle entre les nombreuses instances d'un même type sur la
## carte. Toujours tiré, même pour un type sans illustration (ResourceNode/
## VillageMarker ignorent alors simplement ces deux champs).
static func _roll_sprite_variant(rng: RandomNumberGenerator) -> Dictionary:
	return {"variant": rng.randi_range(0, 1), "mirrored": rng.randi() % 2 == 0}


## Rang FIXE de chaque race dans l'ordre de puissance (voir VillageMarker.
## RACE_POWER_MULT) — Saurien et Elfe partagent le même rang (même
## multiplicateur, 1.15). Utilisé par _village_distance_bias ci-dessous à la
## place de la puissance RÉELLE (mult x niveau) : les multiplicateurs des
## races "faibles/moyennes" sont trop resserrés (Mort-Vivant 0.85, Humain
## 1.0, Orc 1.05, Saurien/Elfe 1.15, contre Démon à 2.5) — une fois mélangés
## à la variance de NIVEAU (1-3, 55% de niveau 1, voir LEVEL_WEIGHTS), un
## campement Orc de niveau 1 calculait une puissance quasiment IDENTIQUE à un
## Humain ou un Mort-Vivant du même niveau, les collant tous au même rayon
## près de l'Empire (signalé — Orc/Saurien/Elfe se retrouvaient mélangés aux
## races les plus faibles au lieu d'être repoussés plus loin). Un rang FIXE
## par race, indépendant du niveau tiré, sépare nettement chaque palier tout
## en conservant le même ordre croissant de puissance.
const VILLAGE_DISTANCE_TIER := {
	"mort_vivant": 0, "human": 1, "orc": 2, "saurien": 3, "elf": 3,
	"nain": 4, "loup_garou": 5, "sorciere": 6, "demon": 7,
}
const VILLAGE_DISTANCE_TIER_MAX := 7


## Fraction [0, 1] directement utilisable comme distance_bias_t par _place —
## voir VILLAGE_DISTANCE_TIER ci-dessus : un campement faible (fraction
## proche de 0) est tiré vers l'Empire, un campement fort (fraction proche de
## 1) vers les bords, voir demande "les campements avec une faible valeur de
## puissance auront plus de chance d'apparaitre proche de l'empire". Replié
## sur [NODE_NEAR_DIST_T, 1.0] plutôt que [0, 1] (demandé, même plancher que
## les ressources de départ — "augmente la distance max d'apparition des
## zones de premier niveau... campement humain, mort vivant... cela devrait
## mieux les dispatcher") : Mort-Vivant (tier 0) obtient désormais
## NODE_NEAR_DIST_T au lieu de 0.0 exactement, Humain (tier 1) un peu plus,
## sans changer l'ordre ni resserrer l'écart entre eux et les races plus
## fortes — Démon (tier max) reste inchangé à 1.0.
static func _village_distance_bias(race_id: String) -> float:
	var tier: int = int(VILLAGE_DISTANCE_TIER.get(race_id, 0))
	var t: float = float(tier) / float(VILLAGE_DISTANCE_TIER_MAX)
	return lerpf(NODE_NEAR_DIST_T, 1.0, t)


static func _random_level(rng: RandomNumberGenerator) -> int:
	return _weighted_level(rng, LEVEL_WEIGHTS)


## Voir LEVEL_WEIGHTS_BY_THRONE — `throne_level` -1 (Trône pas encore posé,
## voir world_map_controller._saved_throne_level) ou 0 retombe sur la
## distribution de base (palier 1), jamais une erreur de tableau hors
## limites ; au-delà de 5 (ne devrait pas arriver, voir BuildingData.
## max_level du Trône), reste sur le dernier palier connu plutôt que planter.
## Pas de RandomNumberGenerator SEEDÉ en paramètre (contrairement à
## _random_level ci-dessus, dont le déterminisme sert la reproductibilité de
## la génération de carte à partir d'une graine) : appelée bien plus tard, à
## la révélation d'un campement — un moment qui n'a par nature plus rien de
## déterministe (dépend du moment réel où le joueur explore), le générateur
## global (randi_range) convient donc ici.
static func random_level_for_throne(throne_level: int) -> int:
	var idx: int = clampi(throne_level - 1, 0, LEVEL_WEIGHTS_BY_THRONE.size() - 1)
	var weights: Array = LEVEL_WEIGHTS_BY_THRONE[idx]
	var roll: int = randi_range(1, 100)
	var acc := 0
	for entry in weights:
		acc += int(entry[1])
		if roll <= acc:
			return int(entry[0])
	return 1


static func _weighted_level(rng: RandomNumberGenerator, weights: Array) -> int:
	var roll: int = rng.randi_range(1, 100)
	var acc := 0
	for entry in weights:
		acc += int(entry[1])
		if roll <= acc:
			return int(entry[0])
	return 1


## Combine un préfixe et un suffixe au hasard (ex. "Fosse" + "crique" ->
## "Fossecrique") pour nommer un campement humain sans être limité à une
## liste figée — vu leur nombre désormais bien plus élevé (voir
## HUMAN_COUNT_RANGE), une liste écrite à la main les aurait plafonnés.
static func _generate_human_village_name(rng: RandomNumberGenerator, used: Dictionary) -> String:
	# 200 tirages plutôt que 30 (bug corrigé, signalé) : sur les 50 à 65
	# campements humains d'une carte (HUMAN_COUNT_RANGE) tirés parmi
	# seulement 400 combinaisons (20x20), 30 tirages laissaient une chance
	# non négligeable (plusieurs pourcents, cumulée sur autant de campements)
	# de tomber sur CE campement précis épuisant son quota d'essais et
	# retombant sur l'ancien repli numéroté — voir RACE_NAME_PREFIXES/
	# SUFFIXES pour le même souci côté races non humaines.
	var name: String = ""
	for attempt in range(200):
		name = HUMAN_NAME_PREFIXES[rng.randi_range(0, HUMAN_NAME_PREFIXES.size() - 1)] + HUMAN_NAME_SUFFIXES[rng.randi_range(0, HUMAN_NAME_SUFFIXES.size() - 1)]
		if not used.has(name):
			used[name] = true
			return name
	# Repli ultime, jamais numéroté (voir RACE_NAME_PREFIXES/SUFFIXES) : un
	# doublon occasionnel plutôt qu'un chiffre que la police vampirique du
	# mini-jeu de combat ne sait pas afficher.
	used[name] = true
	return name


## Espace minimum imposé entre deux entités (demandé, signalé : certaines
## zones s'entassaient malgré la densité déjà réduite) : au moins cette
## marge de cases VIDES entre l'empreinte de deux campements/gisements
## distincts, jamais bord à bord. Ne s'applique PAS à l'eau (voir juste
## en dessous) : un gisement peut border une rive sans case tampon imposée.
const PLACEMENT_MIN_GAP := 1


static func _is_free(occupied: Dictionary, cell: Vector2i, size: Vector2i, seed_value: int) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x + size.x > GRID_W or cell.y + size.y > GRID_H:
		return false
	for x in range(cell.x, cell.x + size.x):
		for y in range(cell.y, cell.y + size.y):
			if is_water(Vector2i(x, y), seed_value):
				return false
	# Teste une zone ÉLARGIE d'une marge de PLACEMENT_MIN_GAP cases dans
	# chaque direction contre `occupied`, alors que _occupy (plus bas)
	# ne marque que l'empreinte RÉELLE — sinon la marge se cumulerait
	# d'une entité à l'autre au lieu de rester fixe à 1 case partout.
	for x in range(cell.x - PLACEMENT_MIN_GAP, cell.x + size.x + PLACEMENT_MIN_GAP):
		for y in range(cell.y - PLACEMENT_MIN_GAP, cell.y + size.y + PLACEMENT_MIN_GAP):
			if occupied.has(Vector2i(x, y)):
				return false
	return true


static func _occupy(occupied: Dictionary, cell: Vector2i, size: Vector2i) -> void:
	for x in range(cell.x, cell.x + size.x):
		for y in range(cell.y, cell.y + size.y):
			occupied[Vector2i(x, y)] = true


## preferred_biomes/excluded_biomes : voir NODE_BIOME_AFFINITY/VILLAGE_BIOME_AFFINITY.
## distance_bias_t (0..1, ou -1 pour "aucun biais") : 0 = tiré vers le centre
## (l'Empire), 1 = tiré vers les bords de la carte — voir DIST_BIAS_*_EXPONENT.
## Les deux biais ne consomment qu'une PARTIE des tentatives (voir
## biome_biased_attempts/dist_biased_attempts) : le reste retombe sur un tirage
## non biaisé, pour ne jamais empêcher totalement le placement d'une entité
## si son biome/sa zone de distance préférée est saturée ou absente.
static func _place(rng: RandomNumberGenerator, occupied: Dictionary, size: Vector2i, seed_value: int, preferred_biomes: Array = [], excluded_biomes: Array = [], distance_bias_t: float = -1.0, attempts: int = 30) -> Dictionary:
	var biome_biased_attempts: int = 0 if preferred_biomes.is_empty() else int(attempts * 0.7)
	var dist_biased_attempts: int = 0 if distance_bias_t < 0.0 else int(attempts * 0.7)
	var center := Vector2(GRID_W / 2.0, GRID_H / 2.0)
	var max_radius: float = minf(GRID_W, GRID_H) / 2.0 - 4.0
	var k: float = lerpf(DIST_BIAS_NEAR_EXPONENT, DIST_BIAS_FAR_EXPONENT, clampf(distance_bias_t, 0.0, 1.0))
	for a in range(attempts):
		var cell: Vector2i
		if a < dist_biased_attempts:
			var r: float = max_radius * pow(rng.randf(), k)
			var theta: float = rng.randf() * TAU
			cell = Vector2i(int(round(center.x + r * cos(theta))), int(round(center.y + r * sin(theta))))
		else:
			cell = Vector2i(rng.randi_range(1, GRID_W - size.x - 2), rng.randi_range(1, GRID_H - size.y - 2))
		if not _is_free(occupied, cell, size, seed_value):
			continue
		if not excluded_biomes.is_empty() or a < biome_biased_attempts:
			var biome: String = biome_id_at(cell, seed_value)
			if excluded_biomes.has(biome):
				continue
			if a < biome_biased_attempts and not preferred_biomes.has(biome):
				continue
		_occupy(occupied, cell, size)
		return {"cell": cell}
	return {}


## Convertit le texte saisi par le joueur (page de graine, voir
## new_game_setup_controller.gd) en graine numérique : un nombre tel quel,
## ou le hash du texte pour accepter n'importe quelle chaîne (comme Minecraft).
static func seed_from_text(text: String) -> int:
	var trimmed: String = text.strip_edges()
	if trimmed.is_valid_int():
		return int(trimmed)
	return trimmed.hash()
