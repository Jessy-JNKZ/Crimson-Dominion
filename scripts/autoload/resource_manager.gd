extends Node

## Autoload "ResourceManager". Détient toutes les ressources du joueur (Sang,
## Poussière d'Ossements, Bois, Pierre, Fer, et les sangs spéciaux d'Orc/Elfe
## rapportés par certains raids) de façon générique — indexées par id de
## ressource — ainsi que leurs plafonds, et fait tourner la production
## passive des bâtiments enregistrés (Building s'enregistre lui-même quand
## sa construction se termine).

signal resources_changed

const RESOURCE_IDS := [
	"blood", "bone_dust", "wood", "stone", "iron", "coal", "plank", "brick", "steel", "blood_orc", "blood_elf",
	# Nouveaux sangs spéciaux (butin de campements pas encore présents sur la
	# Carte — voir WorldMapGenerator.VILLAGE_RACES) et matériaux rares/exotiques
	# récoltables sur leurs propres gisements (voir data/resource_nodes/).
	"blood_werewolf", "blood_witch", "blood_demon",
	"copper_ore", "silver_ore", "gold_ore", "mithril", "obsidian", "adamantine",
	# Réservés : enregistrés pour que caps/amounts existent déjà, mais aucun
	# bâtiment/gisement ne les produit encore (paliers raffinés en attente
	# d'une future chaîne de transformation, comme bois->planche existe déjà).
	# ("bone" n'existe plus séparément : "bone_dust" est désormais affiché
	# lui-même comme "Os", voir Hud.RESOURCE_DISPLAY_NAMES/UiTheme.RESOURCE_ICONS.)
	"stone_block", "reinforced_wood", "copper_ingot", "refined_steel", "gold_ingot",
	# "Technologie" : monnaie de recherche de l'arbre technologique (voir
	# TechManager/TechTreeCanvas) — ne se produit jamais passivement (aucun
	# bâtiment ne la produit), uniquement accordée par les contrats de la
	# Guilde des Aventuriers (voir GuildManager.accept_quest).
	"tech_point",
]
const BASE_CAPS := {
	"blood": 500, "bone_dust": 300, "wood": 300, "stone": 300, "iron": 200, "coal": 200, "plank": 150, "brick": 150, "steel": 100, "blood_orc": 50, "blood_elf": 50,
	"blood_werewolf": 50, "blood_witch": 50, "blood_demon": 50,
	"copper_ore": 250, "silver_ore": 150, "gold_ore": 120, "mithril": 80, "obsidian": 80, "adamantine": 60,
	"stone_block": 150, "reinforced_wood": 150, "copper_ingot": 100, "refined_steel": 80, "gold_ingot": 60,
	"tech_point": 200,
}
## Une nouvelle partie démarre désormais à 0 sur toutes les ressources (voir
## empire_view.gd._spawn_graveyard) : l'ancien pécule de départ (250 Sang,
## 200 Poussière) est remplacé par la fouille des tombes du cimetière
## d'ouverture — le joueur doit littéralement déterrer ses ressources de
## départ plutôt que les recevoir toutes faites.
const START_AMOUNTS := {}

var amounts: Dictionary = {} # resource_id -> float
var caps: Dictionary = {} # resource_id -> int
## Vrai dès que load_from_dict a tourné au moins une fois cette partie — voir
## EmpireTicker.tick, qui s'en sert pour savoir si `amounts` reflète déjà une
## vraie sauvegarde ou juste les zéros de _init_defaults (juste après le
## lancement de l'application, avant tout chargement).
var loaded_from_save: bool = false

var producers: Array = [] # Building refs (produces_resource != "")
var storages: Array = [] # Building refs (is_storage)
var _batch_depth: int = 0
var _batch_changed: bool = false


func begin_batch() -> void:
	_batch_depth += 1


func end_batch() -> void:
	assert(_batch_depth > 0)
	_batch_depth -= 1
	if _batch_depth == 0 and _batch_changed:
		_batch_changed = false
		resources_changed.emit()


func notify_changed() -> void:
	if _batch_depth > 0:
		_batch_changed = true
	else:
		resources_changed.emit()


func _ready() -> void:
	_init_defaults()
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	add_child(t)
	t.timeout.connect(_on_tick)


func _init_defaults() -> void:
	for id in RESOURCE_IDS:
		amounts[id] = float(START_AMOUNTS.get(id, 0.0))
		caps[id] = int(BASE_CAPS.get(id, 0))


func get_amount(id: String) -> float:
	return float(amounts.get(id, 0.0))


func get_cap(id: String) -> int:
	return int(caps.get(id, 0))


func _on_tick() -> void:
	var changed := false
	for b in producers:
		if not is_instance_valid(b) or b.is_building:
			continue
		var res_id: String = b.data.produces_resource
		if res_id == "":
			continue
		# Bâtiment à production manuelle (voir BuildingData.manual_production,
		# demandé pour la Scierie et les autres bâtiments de production "au-
		# dessus" du Puits de Sang/Charnier Ancestral) : ne produit RIEN tant
		# qu'aucun lot n'a été lancé (voir Building.start_manual_production) —
		# à l'inverse d'un producteur passif classique, qui tourne en continu
		# dès sa construction achevée.
		if b.data.manual_production and b.production_batch_remaining <= 0.0:
			continue
		var per_sec: float = b.production_per_min() / 60.0
		if per_sec <= 0.0:
			continue
		if b.data.manual_production:
			# Ne produit jamais plus que ce qu'il reste du lot demandé (voir
			# Building.production_batch_remaining) : une fois le lot épuisé,
			# ce bâtiment redevient inactif jusqu'au prochain lancement manuel.
			per_sec = minf(per_sec, b.production_batch_remaining)
		var produced := BuildingSimulation.produce(b.data, per_sec)
		changed = changed or produced > 0.0
		if b.data.manual_production:
			b.production_batch_remaining = maxf(0.0, b.production_batch_remaining - produced)
	if changed:
		notify_changed()


func register_producer(b) -> void:
	if not producers.has(b):
		producers.append(b)


func unregister_producer(b) -> void:
	producers.erase(b)


## Suspend le recalc_caps() automatique de register_storage ci-dessous —
## voir empire_view._load_game() : chaque bâtiment d'une sauvegarde s'enregistre
## ICI UN PAR UN pendant la boucle de chargement, dans l'ordre où il apparaît
## dans "buildings". Bug corrigé (signalé : "le Sang retombe de 501 à 500 en
## ouvrant la carte") : sans cette suspension, l'Entrepôt (par exemple)
## s'enregistrant AVANT l'Ossuaire déclenchait un recalc_caps() qui ne
## connaissait encore QUE l'Entrepôt — le plafond de Sang retombait alors
## temporairement à sa base (500, sans le bonus de l'Ossuaire pas encore
## enregistré) et ÉCRÊTAIT DÉFINITIVEMENT le Sang à ce plafond trop bas (501
## -> 500) via le clamp de recalc_caps ci-dessous — un montant clampé ne se
## restaure JAMAIS tout seul, même une fois le plafond corrigé par
## l'enregistrement de l'Ossuaire l'instant d'après. empire_view._load_game()
## active cette suspension pour toute la boucle de chargement puis appelle
## recalc_caps() UNE SEULE FOIS à la fin, une fois TOUS les bâtiments (donc
## TOUTES leurs bonus de stockage) enregistrés.
var _suspend_recalc: bool = false


func register_storage(b) -> void:
	if not storages.has(b):
		storages.append(b)
	if not _suspend_recalc:
		recalc_caps()


func unregister_storage(b) -> void:
	storages.erase(b)
	if not _suspend_recalc:
		recalc_caps()


func recalc_caps() -> void:
	for id in RESOURCE_IDS:
		caps[id] = int(BASE_CAPS.get(id, 0))
	for s in storages:
		if not is_instance_valid(s):
			continue
		var bonus: int = s.storage_bonus()
		for res_id: String in s.data.storage_resources:
			caps[res_id] = get_cap(res_id) + bonus
	for id in RESOURCE_IDS:
		amounts[id] = minf(get_amount(id), float(get_cap(id)))
	notify_changed()


func can_afford(cost: Dictionary) -> bool:
	for id in cost.keys():
		if get_amount(String(id)) < float(cost[id]):
			return false
	return true


func spend(cost: Dictionary) -> void:
	for id in cost.keys():
		amounts[String(id)] = get_amount(String(id)) - float(cost[id])
	notify_changed()


func grant(resource: String, amount: float) -> void:
	if not amounts.has(resource):
		return
	amounts[resource] = minf(get_amount(resource) + amount, float(get_cap(resource)))
	notify_changed()


func reset() -> void:
	producers.clear()
	storages.clear()
	_init_defaults()
	notify_changed()


func to_save_dict() -> Dictionary:
	return {"amounts": amounts.duplicate()}


## Voir ArmyManager._safe_dict (même garde, dupliquée ici plutôt que
## partagée : chaque autoload reste indépendant) — sans elle, un champ
## "amounts" corrompu (type incompatible dans le JSON, ex. un tableau ou une
## chaîne au lieu d'un objet) ferait échouer l'assignation à `loaded` typé
## Dictionary ci-dessous, plutôt que de retomber proprement sur les valeurs
## déjà en mémoire (amounts.get(id, 0.0) reste alors la seule source, comme
## si "amounts" avait simplement été absent).
static func _safe_dict(v: Variant) -> Dictionary:
	return v if typeof(v) == TYPE_DICTIONARY else {}


func load_from_dict(d: Dictionary) -> void:
	var loaded: Dictionary = _safe_dict(d.get("amounts", {}))
	for id in RESOURCE_IDS:
		amounts[id] = float(loaded.get(id, amounts.get(id, 0.0)))
	loaded_from_save = true
	notify_changed()
