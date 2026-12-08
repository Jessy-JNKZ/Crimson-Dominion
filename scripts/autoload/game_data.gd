extends Node

## Autoload "GameData". Charge et indexe tout le contenu data-driven
## (res://data/**/*.tres) au démarrage. Ajouter un bâtiment/unité/quête au
## jeu = ajouter un .tres dans le dossier correspondant, sans toucher au code.

var buildings: Dictionary = {} # id -> BuildingData
var units: Dictionary = {} # id -> UnitData
var quests: Dictionary = {} # id -> QuestData
var resource_nodes: Dictionary = {} # id -> ResourceNodeData
var techs: Dictionary = {} # id -> TechData
var guild_quests: Dictionary = {} # id -> GuildQuestData


func _ready() -> void:
	_load_folder("res://data/buildings", buildings)
	_load_folder("res://data/units", units)
	_load_folder("res://data/quests", quests)
	_load_folder("res://data/resource_nodes", resource_nodes)
	_load_folder("res://data/techs", techs)
	_load_folder("res://data/guild_quests", guild_quests)


## Bug corrigé (signalé : menu de construction entièrement vide dans le
## build exporté, alors qu'identique en éditeur) : une fois le projet
## exporté, chaque .tres est remplacé dans le .pck par un stub .remap —
## DirAccess.list_dir_begin() y liste alors "xxx.tres.remap", jamais
## "xxx.tres". Le filtre `ends_with(".tres")` ne correspondait donc plus à
## RIEN dès l'export (contrairement à l'éditeur, où les .tres restent bruts
## sur disque), et buildings/units/quests/... restaient tous vides. On
## retire d'abord un éventuel suffixe ".remap" avant de comparer/charger :
## load() résout ensuite la bonne ressource dans les deux cas, remap ou non.
func _load_folder(path: String, target: Dictionary) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		push_warning("GameData: dossier introuvable %s" % path)
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		var clean_name := file_name.trim_suffix(".remap")
		if clean_name.ends_with(".tres"):
			var res: Resource = load(path + "/" + clean_name)
			if res != null and "id" in res and String(res.id) != "":
				target[res.id] = res
		file_name = dir.get_next()
	dir.list_dir_end()


func get_building(id: String) -> BuildingData:
	return buildings.get(id)


func get_unit(id: String) -> UnitData:
	return units.get(id)


func get_quest(id: String) -> QuestData:
	return quests.get(id)


func get_resource_node(id: String) -> ResourceNodeData:
	return resource_nodes.get(id)


func get_tech(id: String) -> TechData:
	return techs.get(id)


func get_guild_quest(id: String) -> GuildQuestData:
	return guild_quests.get(id)


## `built_unique_ids` : ids de BuildingData.is_unique déjà construits (voir
## empire_view.built_unique_ids/Hud.set_built_unique_ids) — filtré comme
## is_town_hall/throne_placed, généralisé pour tout bâtiment limité à 1
## exemplaire (ex. la Guilde des Aventuriers), pas seulement le Trône.
func buildable_buildings(throne_level: int, category: String = "", throne_placed: bool = true, built_unique_ids: Dictionary = {}) -> Array[BuildingData]:
	var result: Array[BuildingData] = []
	for b: BuildingData in buildings.values():
		if b.is_town_hall and throne_placed:
			continue
		if b.is_unique and built_unique_ids.has(b.id):
			continue
		if category != "" and b.category != category:
			continue
		if b.unlock_throne_level > throne_level:
			continue
		if b.unlock_flag != "" and not QuestManager.has_flag(b.unlock_flag):
			continue
		if b.unlock_tech != "" and not TechManager.is_researched(b.unlock_tech):
			continue
		result.append(b)
	result.sort_custom(func(a: BuildingData, b: BuildingData) -> bool: return a.display_name < b.display_name)
	return result


## `building_id` ("" par défaut) restreint le résultat aux unités dont
## UnitData.trained_by correspond — signalé : un bâtiment d'entraînement
## proposait auparavant TOUTES les unités débloquées du jeu, y compris
## celles d'un tout autre bâtiment. "" reste utile pour les appels qui
## veulent la liste globale (ex. le décompte du smoke test).
func trainable_units(throne_level: int, building_id: String = "") -> Array[UnitData]:
	var result: Array[UnitData] = []
	for u: UnitData in units.values():
		if building_id != "" and u.trained_by != building_id:
			continue
		if u.unlock_throne_level > throne_level:
			continue
		if u.unlock_flag != "" and not QuestManager.has_flag(u.unlock_flag):
			continue
		if u.unlock_tech != "" and not TechManager.is_researched(u.unlock_tech):
			continue
		result.append(u)
	result.sort_custom(func(a: UnitData, b: UnitData) -> bool: return a.display_name < b.display_name)
	return result


## Pendant de trainable_units() pour les unités PAS ENCORE débloquées de ce
## bâtiment précis (demandé : "les conditions pour débloquer la production
## de l'unité si il y en a") — trainable_units() les cache purement et
## simplement, ne laissant rien deviner qu'une autre unité existe. `""` en
## seconde position du tuple = déjà débloquée (ne devrait jamais arriver ici
## puisque déjà filtrée par trainable_units, gardé par sécurité).
func locked_units_for_building(building_id: String, throne_level: int) -> Array[Array]:
	var result: Array[Array] = []
	for u: UnitData in units.values():
		if u.trained_by != building_id:
			continue
		var reason: String = unit_lock_reason(u, throne_level)
		if reason != "":
			result.append([u, reason])
	result.sort_custom(func(a: Array, b: Array) -> bool: return String((a[0] as UnitData).display_name) < String((b[0] as UnitData).display_name))
	return result


## Raison lisible pour laquelle `u` n'est pas (encore) entraînable, ou "" si
## elle l'est déjà — un seul texte à la fois (le premier obstacle rencontré),
## plutôt que de tous les lister : suffisant pour orienter le joueur sans
## noyer une petite carte de production sous plusieurs lignes de conditions.
func unit_lock_reason(u: UnitData, throne_level: int) -> String:
	if u.unlock_throne_level > throne_level:
		return Loc.t("Nécessite le Trône Nv.%d") % u.unlock_throne_level
	if u.unlock_tech != "":
		if not TechManager.is_researched(u.unlock_tech):
			var tech: TechData = get_tech(u.unlock_tech)
			return Loc.t("Nécessite %s") % (Loc.t(tech.display_name) if tech != null else u.unlock_tech)
	if u.unlock_flag != "" and not QuestManager.has_flag(u.unlock_flag):
		return Loc.t("Condition spéciale non remplie")
	return ""
