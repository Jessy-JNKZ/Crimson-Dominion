extends Node

## Autoload "ArmyManager". Détient l'armée (Population) du joueur, la
## capacité de logement (fournie par tout bâtiment avec trains_units ou
## provides_housing), la file d'entraînement, et l'Humeur : quand la
## Population dépasse le Logement disponible, l'Humeur chute et pénalise le
## rendement de toute production (voir Building.production_per_min).

signal army_changed

var _batch_depth: int = 0
var _batch_changed: bool = false


func begin_batch() -> void:
	_batch_depth += 1


func end_batch() -> void:
	assert(_batch_depth > 0)
	_batch_depth -= 1
	if _batch_depth == 0 and _batch_changed:
		_batch_changed = false
		army_changed.emit()


func notify_changed() -> void:
	if _batch_depth > 0:
		_batch_changed = true
	else:
		army_changed.emit()
## Émis à chaque frame tant qu'AU MOINS UN bâtiment a une exhumation en
## cours (voir Building._tick_train_queue) — Hud s'y abonne une seule fois
## et se contente de relire la file du bâtiment dont le panneau est ouvert
## (voir Hud._refresh_training_queue), qu'elle ait bougé ou non ce frame-là.
signal training_changed

## Capacité de file par BÂTIMENT (voir Building.train_queue/queue_train) —
## avant ce correctif, une seule file de 4 emplacements était partagée par
## tous les bâtiments d'entraînement du jeu : lancer 4 exhumations n'importe
## où bloquait tous les autres, et une seule tête de file avançait à la fois
## quel que soit le bâtiment d'origine.
const MAX_QUEUE := 4
const BASE_HOUSING := 4 # logement de base fourni par le Trône, avant tout bâtiment dédié
const MOOD_STEP_PER_SEC := 0.05
## Paliers de pénalité appliqués à la production de tout bâtiment/gisement
## (voir mood_multiplier) : au-delà de 80% d'Humeur, aucune pénalité ; entre
## 50% et 80%, la moitié de la production ; en dessous de 50%, un cinquième.
const MOOD_THRESHOLD_HIGH := 0.8
const MOOD_THRESHOLD_LOW := 0.5
const MOOD_MULT_MID := 0.5
const MOOD_MULT_LOW := 0.2

var army: Dictionary = {} # unit_id -> count
## Vrai dès que load_from_dict a tourné au moins une fois cette partie — voir
## ResourceManager.loaded_from_save/EmpireTicker.tick, même raisonnement.
var loaded_from_save: bool = false
## Unités actuellement en assaut sur la Carte du monde (voir VillageMarker) :
## indisponibles pour toute autre affectation (comme si dépensées de army),
## mais toujours comptées dans housing_used() — contrairement aux serviteurs
## assignés à un bâtiment ou un gisement, un assaut ne libère pas de
## logement, la troupe reste "chez elle" en Population tant qu'elle n'est
## pas rentrée (voir deploy_unit/return_deployed_unit).
var deployed_army: Dictionary = {} # unit_id -> count
## Unités actuellement affectées comme serviteur d'un bâtiment (voir
## Building.assign_unit) OU postées sur un gisement de la Carte du monde
## (voir ResourceNode.assign_unit) : indisponibles pour une autre
## affectation (comme si dépensées de army), mais toujours comptées dans
## housing_used()/total_army_count() — au même titre que deployed_army : ces
## unités travaillent, elles n'ont pas disparu de la Population pour
## autant. Bug corrigé : jusqu'ici, spend_unit() seul les retirait de army
## sans qu'aucun autre compteur ne les recompte, les faisant purement et
## simplement disparaître de la Population affichée.
var assigned_army: Dictionary = {} # unit_id -> count
var housing_cap: int = BASE_HOUSING
var housing_providers: Array = [] # Building refs (trains_units ou provides_housing)
var mood: float = 1.0 # 0.0 - 1.0, multiplie le rendement de production

## Nombre total d'exhumations LANCÉES (mises en file, voir
## register_queued_training/Building.queue_train), jamais décrémenté —
## contrairement à total_army_count(), insensible à tout ce qui fait
## fluctuer la Population sans rapport avec une exhumation volontaire (dons
## de quête/dialogue, butin de raid, assignation/désassignation de
## serviteurs...). Sert exclusivement à empire_view._check_first_thralls_quest,
## qui doit valider la quête dès que le joueur LANCE sa première exhumation
## via la Crypte (demande explicite : pas besoin d'attendre la fin de la
## fabrication) — pas n'importe quelle hausse de army_changed (bug signalé :
## un don de Thralls reçu avant même d'avoir construit la Crypte faisait
## passer total_army_count() au-dessus du seuil, et le premier army_changed
## suivant — ex. assigner un serviteur pour booster le rendement — validait
## la quête à tort).
var units_queued_count: int = 0


func _ready() -> void:
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	add_child(t)
	t.timeout.connect(_on_mood_tick)


func _on_mood_tick() -> void:
	var target: float = _target_mood()
	if absf(mood - target) < 0.001:
		return
	mood = move_toward(mood, target, MOOD_STEP_PER_SEC)
	notify_changed()


## Une surpopulation (Population > Logement, même d'une seule unité) fait
## chuter la cible d'Humeur à 50% d'un coup plutôt qu'une pénalité douce
## proportionnelle au dépassement — puis continue de se dégrader au-delà si
## le dépassement s'aggrave. mood lui-même converge vers cette cible à
## MOOD_STEP_PER_SEC par seconde (voir _on_mood_tick), donc la pénalité de
## mood_multiplier() ne s'installe pas plus vite que ça.
func _target_mood() -> float:
	if housing_cap <= 0:
		return 1.0 if housing_used() == 0 else 0.0
	var ratio: float = float(housing_used()) / float(housing_cap)
	if ratio <= 1.0:
		return 1.0
	return clampf(0.5 - (ratio - 1.0), 0.0, 0.5)


## Multiplicateur appliqué à la production de tout bâtiment/gisement (voir
## Building.production_per_min, EmpireTicker, ResourceNode._process,
## WorldMapTicker._tick_node_entry) : par paliers plutôt que proportionnel à
## mood, pour que l'effet reste lisible d'un coup d'œil au smiley de la
## barre du haut (voir Hud/mood_smiley.gd) plutôt qu'un pourcentage continu.
func mood_multiplier() -> float:
	if mood > MOOD_THRESHOLD_HIGH:
		return 1.0
	if mood >= MOOD_THRESHOLD_LOW:
		return MOOD_MULT_MID
	return MOOD_MULT_LOW


func register_housing_provider(b) -> void:
	if not housing_providers.has(b):
		housing_providers.append(b)
	recalc_housing()


func unregister_housing_provider(b) -> void:
	housing_providers.erase(b)
	recalc_housing()


func recalc_housing() -> void:
	var total := BASE_HOUSING
	for b in housing_providers:
		if not is_instance_valid(b):
			continue
		total += b.housing_bonus()
	housing_cap = int(round(float(total) * TechManager.housing_multiplier()))
	notify_changed()


func housing_used() -> int:
	var used := 0
	for id in army.keys():
		var data: UnitData = GameData.get_unit(id)
		if data:
			used += data.housing_space * int(army[id])
	for id in deployed_army.keys():
		var data: UnitData = GameData.get_unit(id)
		if data:
			used += data.housing_space * int(deployed_army[id])
	for id in assigned_army.keys():
		var data: UnitData = GameData.get_unit(id)
		if data:
			used += data.housing_space * int(assigned_army[id])
	for b in housing_providers:
		if not is_instance_valid(b):
			continue
		for q: Dictionary in b.train_queue:
			var data: UnitData = GameData.get_unit(String(q["unit_id"]))
			if data:
				used += data.housing_space
	return used


func housing_free() -> int:
	return housing_cap - housing_used()


## Coût total d'une exhumation : Sang + Poussière comme toujours, PLUS une
## éventuelle ressource rare de sommation (voir UnitData.summon_resource_id —
## seules les 3 invocations ultimes en ont une, Mithril/Obsidienne/
## Adamantine). Centralisé ici pour que Building.can_queue_train/queue_train
## (qui dépensent) et Hud (qui affiche, voir Hud.build_cost_row) restent
## forcément d'accord sur ce qu'une unité coûte réellement.
func train_cost(data: UnitData) -> Dictionary:
	var cost: Dictionary = {"blood": data.cost_blood, "bone_dust": data.cost_bone_dust}
	if data.summon_resource_id != "" and data.summon_resource_amount > 0:
		cost[data.summon_resource_id] = data.summon_resource_amount
	if data.cost_blood_special_id != "" and data.cost_blood_special_amount > 0:
		cost[data.cost_blood_special_id] = data.cost_blood_special_amount
	return cost


## Coût récupérable d'une unité. Les deux évolutions du Thrall reprennent
## son coût initial ; leurs coûts rituels s'ajoutent à cette base.
func sacrifice_cost(id: String) -> Dictionary:
	var data: UnitData = GameData.get_unit(id)
	if data == null:
		return {}
	if id == "thrall_ascendant" or id == "thrall_lord":
		var base: UnitData = GameData.get_unit("thrall")
		var cost: Dictionary = train_cost(base) if base != null else {}
		cost["blood_orc"] = 1 + (Building.ASCEND_BLOOD_COST if id == "thrall_lord" else 0)
		return cost
	return train_cost(data)


## Arrondi après addition du lot : deux unités ayant coûté 1 sang spécial
## chacune en rendent 1, tandis qu'une seule n'en rend pas.
func sacrifice_refund(id: String, count: int) -> Dictionary:
	return sacrifice_batch_refund({id: count})


## Tous les coûts du lot sont additionnés AVANT l'arrondi : deux unités de
## types différents ayant chacune coûté 1 Sang d'Orc en rendent aussi 1.
func sacrifice_batch_refund(selection: Dictionary) -> Dictionary:
	var invested: Dictionary = {}
	for raw_id in selection:
		var id: String = String(raw_id)
		var count: int = int(selection[raw_id])
		if count <= 0:
			continue
		for resource_id in sacrifice_cost(id):
			invested[resource_id] = int(invested.get(resource_id, 0)) + int(sacrifice_cost(id)[resource_id]) * count
	var refund: Dictionary = {}
	for resource_id in invested:
		var amount: int = int(invested[resource_id]) / 2
		if amount > 0:
			refund[resource_id] = amount
	return refund


## Valide tout le lot avant de retirer la moindre unité. Aucune sélection
## périmée ne peut produire un sacrifice partiel.
func sacrifice_batch(selection: Dictionary) -> bool:
	var total: int = 0
	for raw_id in selection:
		var id: String = String(raw_id)
		var count: int = int(selection[raw_id])
		if count < 0 or count > int(army.get(id, 0)) or (count > 0 and GameData.get_unit(id) == null):
			return false
		total += count
	if total <= 0:
		return false
	var refund: Dictionary = sacrifice_batch_refund(selection)
	begin_batch()
	for raw_id in selection:
		var count: int = int(selection[raw_id])
		if count > 0:
			spend_unit(String(raw_id), count)
	end_batch()
	for resource_id in refund:
		ResourceManager.grant(String(resource_id), float(refund[resource_id]))
	return true


## Sacrifice un lot du stock DISPONIBLE et rend la moitié des ressources
## investies, arrondie par ressource après addition du lot.
func sacrifice_unit(id: String, count: int) -> bool:
	return sacrifice_batch({id: count})


func _add_unit(id: String, count: int) -> void:
	army[id] = int(army.get(id, 0)) + count
	notify_changed()


## Octroie des unités sans passer par l'entraînement (ex. serviteurs de
## départ d'une nouvelle partie, butin de raid, récompense de dialogue, ET
## unité qui sort d'une file d'entraînement — voir Building._tick_train_queue)
## : le lancement d'une exhumation (voir register_queued_training) est déjà
## compté à part, PAS sa fin, donc plus besoin ici d'une variante dédiée.
func grant_unit(id: String, count: int) -> void:
	_add_unit(id, count)


## Voir units_queued_count : appelé par Building.queue_train dès que le
## joueur LANCE une exhumation (pas quand elle se termine, voir grant_unit
## ci-dessus) — AVANT ArmyManager.training_changed.emit() (et non après) :
## empire_view._check_first_thralls_quest, abonné à ce signal, lit
## units_queued_count pendant cette même émission — l'incrémenter après coup
## le laisserait lire l'ancienne valeur au moment décisif (même piège que
## pour army_changed/_add_unit, voir historique).
func register_queued_training() -> void:
	units_queued_count += 1


func spend_unit(id: String, count: int) -> bool:
	if int(army.get(id, 0)) < count:
		return false
	army[id] = int(army[id]) - count
	if int(army[id]) <= 0:
		army.erase(id)
	notify_changed()
	return true


func refund_unit(id: String, count: int) -> void:
	_add_unit(id, count)


## Marque une unité "occupée" (serviteur de bâtiment ou postée sur un
## gisement) mais toujours comptée en Population — appelé juste après le
## spend_unit() qui la retire de army (voir Building.assign_unit/
## ResourceNode.assign_unit).
func mark_assigned(id: String, count: int = 1) -> void:
	assigned_army[id] = int(assigned_army.get(id, 0)) + count
	notify_changed()


## Inverse de mark_assigned — appelé juste après le refund_unit() qui la
## rend disponible dans army (voir Building.unassign_unit/
## ResourceNode.unassign_pending/on_arrived_home).
func mark_unassigned(id: String, count: int = 1) -> void:
	var have: int = int(assigned_army.get(id, 0))
	var take: int = mini(have, count)
	if take <= 0:
		return
	assigned_army[id] = have - take
	if int(assigned_army[id]) <= 0:
		assigned_army.erase(id)
	notify_changed()


## Envoie des unités en assaut (Carte du monde, voir VillageMarker) : les
## retire de army (indisponibles pour une autre affectation) sans réduire
## housing_used(), puisqu'elles restent comptées via deployed_army.
func deploy_unit(id: String, count: int) -> bool:
	if not spend_unit(id, count):
		return false
	deployed_army[id] = int(deployed_army.get(id, 0)) + count
	notify_changed()
	return true


## Ramène des unités déployées dans le stock disponible (assaut gagné, perdu,
## ou rappelé) — à l'inverse de deploy_unit.
func return_deployed_unit(id: String, count: int) -> void:
	var have: int = int(deployed_army.get(id, 0))
	var take: int = mini(have, count)
	if take <= 0:
		return
	deployed_army[id] = have - take
	if int(deployed_army[id]) <= 0:
		deployed_army.erase(id)
	refund_unit(id, take)


## Perte définitive d'une unité déployée en assaut (bloc de PV individuel
## tombé à 0 en plein combat, voir VillageMarker._lose_unit) : contrairement
## à return_deployed_unit, ne la restitue PAS à army — elle disparaît pour de
## bon de deployed_army, donc de la Population totale (total_army_count).
func remove_deployed_unit_permanently(id: String, count: int = 1) -> void:
	var have: int = int(deployed_army.get(id, 0))
	var take: int = mini(have, count)
	if take <= 0:
		return
	deployed_army[id] = have - take
	if int(deployed_army[id]) <= 0:
		deployed_army.erase(id)
	notify_changed()


func total_army_count() -> int:
	var total := 0
	for c in army.values():
		total += int(c)
	for c in deployed_army.values():
		total += int(c)
	for c in assigned_army.values():
		total += int(c)
	return total


func reset() -> void:
	army = {}
	deployed_army = {}
	assigned_army = {}
	housing_providers.clear()
	housing_cap = BASE_HOUSING
	mood = 1.0
	units_queued_count = 0
	notify_changed()


func to_save_dict() -> Dictionary:
	return {"army": army, "deployed_army": deployed_army, "assigned_army": assigned_army, "mood": mood, "units_queued_count": units_queued_count}


## Repli sûr pour un champ censé être un Dictionary dans le fichier de
## sauvegarde (voir load_from_dict ci-dessous) : `d.get(key, {})` renvoie tel
## quel n'importe quelle valeur présente sous cette clé, y compris un type
## incompatible (ex. un fichier corrompu ou édité à la main où "army" serait
## devenu un tableau ou une chaîne) — l'assigner directement à une variable
## typée Dictionary (voir army/deployed_army/assigned_army ci-dessous)
## provoquerait alors une erreur au chargement plutôt que de retomber
## proprement sur un stock vide, seul cas déjà géré ailleurs dans ce fichier
## (EmpireTicker.tick() filtre déjà ainsi chaque entrée de "buildings" avec
## `is Dictionary` — même garde, généralisé ici aux dictionnaires de ce
## module).
static func _safe_dict(v: Variant) -> Dictionary:
	return v if typeof(v) == TYPE_DICTIONARY else {}


func load_from_dict(d: Dictionary) -> void:
	army = _safe_dict(d.get("army", {}))
	deployed_army = _safe_dict(d.get("deployed_army", {}))
	assigned_army = _safe_dict(d.get("assigned_army", {}))
	mood = float(d.get("mood", 1.0))
	units_queued_count = int(d.get("units_queued_count", 0))
	loaded_from_save = true
	notify_changed()
