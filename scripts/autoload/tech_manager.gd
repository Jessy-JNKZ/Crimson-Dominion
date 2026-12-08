extends Node

## Autoload "TechManager". Suit les technologies recherchées et expose les
## multiplicateurs passifs qu'elles accordent (production, stockage, bonus
## d'évolution de serviteurs). Rechercher une techno dépense ses ressources
## une fois pour toutes ; ses effets s'appliquent tant qu'elle est acquise.

signal tech_researched(tech_id: String)
signal age_advanced(age_index: int, age_name: String)

## Plus d'unique technologie dédiée par ère (les anciennes "avancee_age_*",
## supprimées — demandé) : chaque ère commence dès que le joueur a recherché
## N'IMPORTE LAQUELLE des technologies listées ici pour elle (typiquement
## celles qui débloquent 2 à 4 bâtiments alternatifs de ce palier — voir
## data/techs/*.tres, ces technologies partagent toutes le même `tier` pour
## que TechTreeCanvas les aligne verticalement et positionne la ligne de
## séparation d'ère exactement sur leur colonne). Index = ère ; l'ère 0
## (Pierre) n'a pas de déclencheur, elle est acquise dès le début.
const AGE_TRIGGER_TECHS: Array = [
	[],
	["jardin_eternel", "sylve_benie", "rites_de_lamentation"],
	["menuiserie", "forge_dairain"],
	["metallurgie_precoce", "meute_de_guerre"],
	["tech_gold_ward", "tech_silver_ward"],
	["tech_mithril_working", "tech_obsidian_working", "tech_adamantine_working"],
]
const AGE_NAMES := ["Âge de la Pierre", "Âge de l'Outil", "Âge du Bronze", "Âge du Fer", "Âge de l'Argent et de l'Or", "Âge des Reliques Primordiales"]

var researched: Array = []


func _ready() -> void:
	tech_researched.connect(_refresh_instant_passive)


## Les multiplicateurs sont lus à la demande, mais les plafonds sont des
## valeurs mises en cache : les actualiser dès l'acquisition du passif.
func _refresh_instant_passive(tech_id: String) -> void:
	var tech: TechData = GameData.get_tech(tech_id)
	if tech == null:
		return
	match tech.passive_type:
		"housing_mult":
			ArmyManager.recalc_housing()
		"storage_mult":
			ResourceManager.recalc_caps()


## Ère la plus avancée dont le déclencheur (voir AGE_TRIGGER_TECHS) est déjà
## satisfait, en s'arrêtant à la première ère non satisfaite — la chaîne de
## prérequis garantit déjà que les ères précédentes le sont forcément aussi
## (une techno d'ère N a toujours une techno d'ère N-1 quelque part dans ses
## prérequis), donc ce "premier échec" suffit sans avoir à re-vérifier
## chaque palier intermédiaire un par un.
func current_age_index() -> int:
	var idx := 0
	for age_idx in range(1, AGE_TRIGGER_TECHS.size()):
		var satisfied := false
		for trigger_id in AGE_TRIGGER_TECHS[age_idx]:
			if is_researched(String(trigger_id)):
				satisfied = true
				break
		if not satisfied:
			break
		idx = age_idx
	return idx


## Vrai si `id` fait partie des déclencheurs d'une ère quelconque (voir
## AGE_TRIGGER_TECHS) — utilisé par TechTreeCanvas pour lui ajouter la
## mention "Fait progresser vers l'ère suivante" dans sa carte.
func is_age_trigger(id: String) -> bool:
	for triggers in AGE_TRIGGER_TECHS:
		if triggers.has(id):
			return true
	return false


func current_age_name() -> String:
	return String(AGE_NAMES[current_age_index()])


func is_researched(id: String) -> bool:
	return researched.has(id)


## Chaque entrée de TechData.prerequisites est normalement un seul id, mais
## PEUT être plusieurs ids séparés par "|" (ex. "tech_copper_extraction|
## tech_iron_extraction") — un groupe d'alternatives dont UNE SEULE suffit
## (OU), alors que les entrées du tableau restent, elles, toutes requises
## entre elles (ET) — voir Taille de Pierre (Cuivre OU Fer, pas les deux).
## TechTreeCanvas doit connaître le même découpage pour dessiner un trait
## par alternative et lister les prérequis manquants correctement.
func prereqs_met(id: String) -> bool:
	var tech: TechData = GameData.get_tech(id)
	if tech == null:
		return false
	for prereq in tech.prerequisites:
		var any_met := false
		for alt in String(prereq).split("|"):
			if is_researched(alt):
				any_met = true
				break
		if not any_met:
			return false
	return true


func can_research(id: String) -> bool:
	if is_researched(id):
		return false
	var tech: TechData = GameData.get_tech(id)
	if tech == null:
		return false
	if tech.locked_preview:
		return false
	if not prereqs_met(id):
		return false
	return ResourceManager.can_afford(tech.cost)


func research(id: String) -> bool:
	SessionLog.record("research", {"id": id})
	if not can_research(id):
		return false
	var tech: TechData = GameData.get_tech(id)
	var old_age := current_age_index()
	ResourceManager.spend(tech.cost)
	researched.append(id)
	tech_researched.emit(id)
	# Recalculée après coup (plutôt que de tester si `id` est LE déclencheur,
	# voir historique) : avec plusieurs déclencheurs alternatifs par ère, ce
	# n'est qu'en comparant l'ère avant/après qu'on sait si CETTE recherche
	# vient de la faire progresser.
	var new_age := current_age_index()
	if new_age > old_age:
		age_advanced.emit(new_age, String(AGE_NAMES[new_age]))
	return true


func production_multiplier() -> float:
	return 1.0 + _sum_passive("production_mult")


func storage_multiplier() -> float:
	return 1.0 + _sum_passive("storage_mult")


func evolution_bonus_multiplier(affinity: String) -> float:
	if affinity == "war":
		return _sum_passive("evolution_war")
	if affinity == "growth":
		return _sum_passive("evolution_growth")
	return 0.0


func troop_damage_multiplier() -> float:
	return 1.0 + _sum_passive("troop_damage_mult")


func gather_multiplier() -> float:
	return 1.0 + _sum_passive("gather_mult")


func housing_multiplier() -> float:
	return 1.0 + _sum_passive("housing_mult")


## Multiplicateur des dégâts/PV des bâtiments de défense (voir
## BuildingData.is_defense/Building.defense_damage/defense_hp) — branche
## dédiée de l'arbre technologique (voir data/techs/*.tres, branch=4),
## distincte de troop_damage_multiplier() (les propres troupes du joueur en
## assaut, sans rapport).
func defense_damage_multiplier() -> float:
	return 1.0 + _sum_passive("defense_damage_mult")


func defense_hp_multiplier() -> float:
	return 1.0 + _sum_passive("defense_hp_mult")


## Multiplie la contribution des unités EN GARNISON (voir
## Building.defense_damage/defense_hp) — pas la base du bâtiment elle-même
## (déjà couverte par defense_damage_multiplier/defense_hp_multiplier
## ci-dessus) : une technologie qui rend spécifiquement les défenseurs postés
## plus efficaces, plutôt que la structure en elle-même.
func defense_garrison_multiplier() -> float:
	return 1.0 + _sum_passive("defense_garrison_mult")


func _sum_passive(passive_type: String) -> float:
	var total := 0.0
	for id in researched:
		var tech: TechData = GameData.get_tech(String(id))
		if tech != null and tech.passive_type == passive_type:
			total += tech.passive_value
	return total


func reset() -> void:
	researched.clear()


func to_save_dict() -> Dictionary:
	return {"researched": researched}


func load_from_dict(d: Dictionary) -> void:
	researched = d.get("researched", [])
