class_name EmpireTicker
extends RefCounted

## Fait progresser les bâtiments de l'Empire (construction, production,
## consommation des convertisseurs) MÊME quand l'Empire n'est pas la scène
## active — typiquement pendant que le joueur est sur la Carte du monde.
## change_scene_to_file libère TOUTE la scène main.tscn : chaque Building
## et son propre _process (qui fait avancer la construction) disparaît, et
## les listes ResourceManager.producers/storages (qui pilotent la
## production — voir ResourceManager._on_tick) ne contiennent plus que des
## références invalides. Sans ce rattrapage, un chantier en cours ou une
## production restaient figés exactement là où le joueur les avait
## laissés jusqu'à son retour PUIS attente en temps réel.
##
## Contrairement à WorldMapTicker (rappelé PÉRIODIQUEMENT pendant que
## l'Empire est actif, pour une barre de ressources qui se met à jour en
## direct), celui-ci n'a besoin d'être rappelé qu'UNE fois, à l'entrée de
## l'Empire (voir empire_view._ready(), avant la reconstruction des
## Building) : aucun affichage ne montre l'état de l'Empire en direct
## pendant l'absence, seul le résultat au retour compte.
##
## Opère uniquement sur les DONNÉES sauvegardées (aucun Building n'est
## jamais instancié ici) : lit/écrit "buildings" dans le fichier de
## sauvegarde, et crédite/débite ResourceManager directement (l'autoload
## reste vivant et à jour quelle que soit la scène active, contrairement
## aux Building qui le pilotent normalement).


static func tick() -> void:
	var save: Dictionary = SaveManager.load_game()
	if save.is_empty():
		return
	# Bug corrigé (signalé : "je perds toutes mes ressources en relançant le
	# jeu") : ce tout premier tick() de la partie tourne AVANT empire_view.
	# _load_game() (voir le commentaire d'en-tête), donc avant le seul autre
	# endroit qui appelle ResourceManager/ArmyManager.load_from_dict() — sur
	# un lancement d'application tout frais, ces deux autoloads démarrent à
	# zéro (ResourceManager._init_defaults/ArmyManager.army = {}). Écrire
	# ensuite ResourceManager.to_save_dict()/ArmyManager.to_save_dict() (donc
	# ces zéros) plus bas ÉCRASERAIT les vrais montants sauvegardés dans le
	# fichier avant même que _load_game() n'ait la moindre chance de les
	# relire. Les précharge donc ici, une seule fois par partie (voir
	# loaded_from_save) — les appels ultérieurs (Carte du monde, tout Empire.
	# _ready() suivant) trouvent déjà les autoloads à jour et n'écrasent donc
	# jamais rien de plus récent qu'eux-mêmes.
	if not ResourceManager.loaded_from_save:
		ResourceManager.load_from_dict(save.get("resources", {}))
	if not ArmyManager.loaded_from_save:
		ArmyManager.load_from_dict(save.get("army", {}))
	var now := Time.get_unix_time_from_system()
	var last_tick: float = float(save.get("empire_last_tick_unix", now))
	# Borné au temps RÉELLEMENT passé avec le jeu ouvert cette session (voir
	# TimeManager.clamp_elapsed_to_session) — demandé : "je ne veux pas que
	# le temps hors jeu soit décompté". Sans ce plafond, empire_last_tick_unix
	# datant d'avant la fermeture de l'application aurait fait rattraper
	# TOUT le temps où le jeu était fermé, pas seulement celui passé ailleurs
	# (Carte du monde) pendant que l'application tournait déjà.
	var elapsed: float = TimeManager.clamp_elapsed_to_session(maxf(0.0, now - last_tick))
	save["empire_last_tick_unix"] = now
	var buildings: Array = save.get("buildings", [])
	if elapsed <= 0.0:
		# Toujours recalculé même sans temps écoulé (voir _recalc_caps_from_
		# entries/_recalc_housing_from_entries ci-dessous) : un appel peut
		# suivre de très près une action qui vient de changer `buildings`
		# (ex. lancement d'une amélioration côté Carte du monde) sans qu'aucun
		# temps réel ne se soit encore écoulé pour autant.
		_recalc_caps_from_entries(buildings)
		_recalc_housing_from_entries(buildings)
		# Bug corrigé (signalé : "la ressource gagnée en attaquant un
		# campement redescend en retournant dans l'Empire") : ce `save` a été
		# chargé tout en haut de cette fonction, AVANT que quoi que ce soit ne
		# touche ResourceManager/ArmyManager ici — son "resources"/"army"
		# restait donc celui du DISQUE, potentiellement dépassé (ex. juste
		# après SaveManager.sync_live_state() au départ de la Carte du monde,
		# si cet appel-ci suit d'assez près pour qu'elapsed retombe à 0 —
		# précision de Time.get_unix_time_from_system()/deux tick() dans la
		# même fenêtre). save_raw(save) réécrivait alors ce contenu déjà
		# obsolète PAR-DESSUS le butin fraîchement crédité (ResourceManager.
		# grant() en direct sur l'autoload, jamais persisté nulle part
		# d'autre entre-temps), l'effaçant purement et simplement. Même
		# correctif que la branche principale plus bas.
		save["resources"] = ResourceManager.to_save_dict()
		save["army"] = ArmyManager.to_save_dict()
		SaveManager.save_raw(save)
		return

	advance_entries(buildings, elapsed)

	# Plafonds de stockage/Logement recalculés à partir des mêmes données
	# sauvegardées (voir _recalc_caps_from_entries/_recalc_housing_from_entries) :
	# sans ceci, ResourceManager.caps/ArmyManager.housing_cap ne bougeaient
	# JAMAIS pendant que le joueur reste sur la Carte du monde, où aucune
	# instance Building vivante n'existe pour déclencher ResourceManager.
	# recalc_caps()/ArmyManager.recalc_housing() (voir Building._register(),
	# jamais appelé ici) — un entrepôt (ou un logement) dont l'amélioration se
	# terminait pendant l'absence semblait alors n'avoir servi à rien tant que
	# le joueur ne retournait pas dans l'Empire (bug signalé : "l'amélioration
	# du stockage n'est pas pris en compte dans la map").
	_recalc_caps_from_entries(buildings)
	_recalc_housing_from_entries(buildings)

	# _tick_building_entry crédite/débite ResourceManager EN DIRECT (l'autoload,
	# pas le fichier) : sans réécrire "resources" ici, empire_view._load_game(),
	# appelé juste après, écraserait ce rattrapage avec l'ancien contenu du
	# fichier (ResourceManager.load_from_dict) — exactement le même principe
	# que SaveManager.sync_live_state() au départ de la Carte du monde. Même
	# raisonnement pour "army" depuis l'ajout du rattrapage de la file
	# d'entraînement (voir _tick_building_entry) : ArmyManager.grant_unit
	# crédite lui aussi l'autoload EN DIRECT, sans quoi ArmyManager.load_from_dict
	# écraserait juste après les unités fraîchement exhumées pendant l'absence
	# avec l'ancien contenu du fichier (signalé : une unité en cours de
	# fabrication au départ pour la Carte du monde disparaissait purement et
	# simplement).
	save["resources"] = ResourceManager.to_save_dict()
	save["army"] = ArmyManager.to_save_dict()
	SaveManager.save_raw(save)


## Même ordre de production qu'en vue Empire, par pas d'au plus une seconde.
## L'heure est reconstruite pour chaque pas, puis restaurée sans émettre de signaux.
static func advance_entries(buildings: Array, elapsed: float) -> void:
	# Le rattrapage peut faire plusieurs pas d'une seconde. Les signaux de
	# chaque pas forçaient la carte à recalculer toutes ses ressources alors
	# que seul l'état final de ce tick doit être affiché.
	ResourceManager.begin_batch()
	ArmyManager.begin_batch()
	_recalc_caps_from_entries(buildings)
	_recalc_housing_from_entries(buildings)
	var final_hour := TimeManager.hour
	var remaining := maxf(0.0, elapsed)
	while remaining > 0.000001:
		var step := minf(1.0, remaining)
		# Lire l'heure au milieu de la seconde correspond au tic live :
		# la production réelle survient entre deux incréments de l'horloge.
		TimeManager.hour = fposmod(final_hour - (remaining - step * 0.5) / TimeManager.SECONDS_PER_HOUR, 24.0)
		for entry: Variant in buildings:
			if entry is Dictionary:
				_tick_building_entry(entry, step)
		_recalc_caps_from_entries(buildings)
		_recalc_housing_from_entries(buildings)
		remaining -= step
	TimeManager.hour = final_hour
	ResourceManager.end_batch()
	ArmyManager.end_batch()


## Rendement par minute d'une entrée de bâtiment SAUVEGARDÉE (voir
## Building.production_per_min, dont ceci reproduit exactement la formule à
## partir des seules données de save_game — aucune instance Building
## vivante requise) : 0.0 si en construction, si ce type de bâtiment ne
## produit rien, ou introuvable. Utilisé par Hud.total_yield_per_min
## (affichage du "X/min" quand on n'est PAS dans l'Empire — Carte du monde,
## où aucun Building vivant n'existe pour répondre à production_per_min()
## lui-même) : lit donc bien le multiplicateur jour/nuit ACTUEL
## (TimeManager.night_multiplier()), puisqu'il s'agit d'un affichage "en
## direct", pas d'un rattrapage sur une durée passée. _tick_building_entry
## ci-dessous (rattrapage réel) délègue à _production_per_min_for_entry_at
## avec un multiplicateur MOYENNÉ sur la durée rattrapée plutôt qu'à cette
## fonction-ci — voir son commentaire.
static func production_per_min_for_entry(entry: Dictionary) -> float:
	return _production_per_min_for_entry_at(entry, TimeManager.night_multiplier())


## Même formule que production_per_min_for_entry, avec un multiplicateur
## jour/nuit fourni explicitement plutôt que lu depuis l'horloge ACTUELLE.
## Bug corrigé (signalé à l'audit) : un cycle jour/nuit complet ne dure que
## 10 minutes réelles (voir TimeManager.DAY_CYCLE_SECONDS) — appliquer
## TimeManager.night_multiplier() (l'instant présent) sur toute la durée d'un
## rattrapage pouvant couvrir plusieurs heures d'absence pouvait s'écarter de
## jusqu'à ±42% de la moyenne réellement alternée pendant cette absence. Voir
## TimeManager.average_night_multiplier, que _tick_building_entry fournit ici
## à la place.
static func _production_per_min_for_entry_at(entry: Dictionary, night_mult: float) -> float:
	if bool(entry.get("is_building", false)):
		return 0.0
	var data: BuildingData = GameData.get_building(String(entry.get("id", "")))
	if data == null or data.produces_resource == "":
		return 0.0
	var assigned: Array = entry.get("assigned_units", [])
	# Voir Building.production_per_min/BuildingData.requires_staff_to_produce
	# (Carrière Bénie/Verger Nocturne) : zéro tant qu'aucun serviteur n'est
	# assigné, avant même de calculer quoi que ce soit d'autre.
	if data.requires_staff_to_produce and assigned.is_empty():
		return 0.0
	# Bâtiments à rendement linéaire par serviteur (voir
	# BuildingData.flat_yield_per_servant, actuellement inutilisé par aucun
	# bâtiment — le Puits de Sang et le Charnier Ancestral utilisent tous
	# deux la formule générique ci-dessous depuis leur passage à une base
	# fixe/min +25% par serviteur, demande explicite) : formule à part, sans
	# base de niveau ni bonus multiplicatif de staff_mult — même branchement
	# que Building.production_per_min, gardé disponible pour un futur
	# bâtiment qui en aurait besoin.
	if data.flat_yield_per_servant > 0.0:
		return float(assigned.size()) * data.flat_yield_per_servant * TechManager.production_multiplier() * ArmyManager.mood_multiplier() * night_mult
	var staff_mult: float = 1.0 + Building.SERVANT_BONUS_PER_UNIT * float(assigned.size())
	if data.evolution_affinity != "":
		staff_mult += TechManager.evolution_bonus_multiplier(data.evolution_affinity) * float(_elite_assigned_count_for_entry(assigned, data))
	var level: int = int(entry.get("level", 1))
	return data.production_for_level(level) * staff_mult * TechManager.production_multiplier() * ArmyManager.mood_multiplier() * night_mult


## Pendant statique de Building._elite_assigned_count(), pour une entrée
## sauvegardée : depuis que Thrall Ascendant/Seigneur Thrall sont de vraies
## unités de assigned_units (voir Building.ASCENDANT_UNIT_ID), plus besoin
## d'un dict evolved_servants séparé — on recompte directement le tableau.
static func _elite_assigned_count_for_entry(assigned: Array, data: BuildingData) -> int:
	var count := 0
	for u in assigned:
		if String(u) == Building.ASCENDANT_UNIT_ID or (data.evolution_tier2_unit != "" and String(u) == data.evolution_tier2_unit):
			count += 1
	return count


## Fait progresser une entrée de bâtiment sauvegardée de `elapsed`
## secondes : construction (accélérée par les serviteurs assignés, comme
## Building._process) jusqu'à son terme, ou production/consommation une
## fois achevé (même formule que Building.production_per_min/
## ResourceManager._on_tick, mais en une seule fois sur toute la durée
## plutôt que seconde par seconde).
static func _tick_building_entry(entry: Dictionary, elapsed: float) -> void:
	var data: BuildingData = GameData.get_building(String(entry.get("id", "")))
	if data == null:
		return
	var assigned: Array = entry.get("assigned_units", [])
	var staff_mult: float = 1.0 + Building.SERVANT_BONUS_PER_UNIT * float(assigned.size())

	var productive_elapsed := elapsed
	var training_elapsed := elapsed
	if bool(entry.get("is_building", false)):
		var construction_seconds := maxf(0.0, float(entry.get("time_left", 0.0))) / staff_mult
		productive_elapsed = maxf(0.0, elapsed - construction_seconds)
		if int(entry.get("level", 1)) <= 1:
			training_elapsed = productive_elapsed
		entry["time_left"] = maxf(0.0, (construction_seconds - elapsed) * staff_mult)
		if float(entry["time_left"]) <= 0.0:
			entry["is_building"] = false
			_release_finished_construction_staff(entry)
			assigned = entry.get("assigned_units", [])
			staff_mult = 1.0 + Building.SERVANT_BONUS_PER_UNIT * float(assigned.size())
	# L'entraînement continue durant une amélioration, comme dans Building.
	# Le bonus des serviteurs évolués accélère également la file hors vue.
	var training_mult := staff_mult
	if data.evolution_affinity != "":
		training_mult += TechManager.evolution_bonus_multiplier(data.evolution_affinity) * float(_elite_assigned_count_for_entry(assigned, data))
	var queue: Array = entry.get("train_queue", [])
	if training_elapsed > 0.0:
		BuildingSimulation.grant_completed(BuildingSimulation.advance_queue(queue, training_elapsed * training_mult))
	entry["train_queue"] = queue
	if productive_elapsed <= 0.0:
		return
	elapsed = productive_elapsed

	if data.produces_resource == "":
		return
	# Bâtiment à production manuelle (voir BuildingData.manual_production) :
	# aucun rattrapage tant qu'aucun lot n'était en cours au moment de
	# quitter l'Empire (voir Building.production_batch_remaining, persisté
	# dans "production_batch_remaining" — voir SaveManager.save_game) — sans
	# ce garde, une Scierie jamais lancée se serait remise à produire toute
	# seule dès le premier passage par la Carte du monde.
	var batch_remaining: float = float(entry.get("production_batch_remaining", 0.0))
	if data.manual_production and batch_remaining <= 0.0:
		return
	# TimeManager.average_night_multiplier(elapsed), pas
	# production_per_min_for_entry(entry) (qui lit l'instant PRÉSENT) : voir
	# _production_per_min_for_entry_at pour le raisonnement — `elapsed` ici
	# est la durée RATTRAPÉE, potentiellement plusieurs cycles jour/nuit.
	var per_sec: float = _production_per_min_for_entry_at(entry, TimeManager.average_night_multiplier(elapsed)) / 60.0
	if per_sec <= 0.0:
		return

	var requested := per_sec * elapsed
	if data.manual_production:
		requested = minf(requested, batch_remaining)
	var produced := BuildingSimulation.produce(data, requested)
	if data.manual_production:
		entry["production_batch_remaining"] = maxf(0.0, batch_remaining - produced)
	if produced > 0.0:
		ResourceManager.notify_changed()


static func _release_finished_construction_staff(entry: Dictionary) -> void:
	var assigned: Array = entry.get("assigned_units", [])
	var saved_flags: Variant = entry.get("construction_staff_flags", null)
	var has_flags: bool = saved_flags is Array and saved_flags.size() == assigned.size()
	var flags: Array = saved_flags.duplicate() if has_flags else []
	for index in range(assigned.size() - 1, -1, -1):
		if (bool(flags[index]) if has_flags else int(entry.get("level", 1)) <= 1):
			var unit_id := String(assigned[index])
			assigned.remove_at(index)
			if has_flags:
				flags.remove_at(index)
			ArmyManager.refund_unit(unit_id, 1)
			ArmyManager.mark_unassigned(unit_id, 1)
	entry["assigned_units"] = assigned
	entry["construction_staff_flags"] = flags


## Équivalent de Building.storage_bonus() à partir des seules données
## sauvegardées d'une entrée (voir ResourceManager.recalc_caps, dont ceci
## reproduit exactement la formule par bâtiment). `level - 1` pendant
## is_building : même raisonnement que Building._output_level (un bâtiment
## démarre toujours à level=1, "is_building" à un level > 1 ne peut donc être
## qu'une amélioration en cours, pas une construction neuve) — le plafond
## qu'il fournissait avant cette amélioration ne doit pas retomber à zéro le
## temps du chantier. `level <= 1` pendant is_building, en revanche, EST une
## construction neuve (jamais achevée une seule fois) : 0, pas le bonus du
## Nv.1 en avance — storage_for_level(0) ne clampe PAS à 0 mais au Nv.1 (voir
## BuildingData._idx), donc jamais appelé directement pour ce cas précis.
static func storage_bonus_for_entry(entry: Dictionary) -> int:
	var data: BuildingData = GameData.get_building(String(entry.get("id", "")))
	if data == null or not data.is_storage:
		return 0
	var level: int = int(entry.get("level", 1))
	var is_building: bool = bool(entry.get("is_building", false))
	if is_building and level <= 1:
		return 0
	var effective_level: int = level - 1 if is_building else level
	var assigned: Array = entry.get("assigned_units", [])
	var staff_mult: float = 1.0 + Building.SERVANT_BONUS_PER_UNIT * float(assigned.size())
	if data.evolution_affinity != "":
		staff_mult += TechManager.evolution_bonus_multiplier(data.evolution_affinity) * float(_elite_assigned_count_for_entry(assigned, data))
	return int(round(float(data.storage_for_level(effective_level)) * staff_mult * TechManager.storage_multiplier()))


## Équivalent de Building.housing_bonus() à partir des seules données
## sauvegardées d'une entrée — voir storage_bonus_for_entry ci-dessus pour le
## raisonnement sur `level - 1`/`level <= 1` pendant is_building. Pas de
## staff_multiplier ici, comme Building.housing_bonus (le Logement fourni est
## structurel, pas lié aux serviteurs assignés).
static func housing_bonus_for_entry(entry: Dictionary) -> int:
	var data: BuildingData = GameData.get_building(String(entry.get("id", "")))
	if data == null or not (data.trains_units or data.provides_housing):
		return 0
	var level: int = int(entry.get("level", 1))
	var is_building: bool = bool(entry.get("is_building", false))
	if is_building and level <= 1:
		return 0
	var effective_level: int = level - 1 if is_building else level
	return data.housing_for_level(effective_level)


## Équivalent de Building.defense_damage()/defense_hp() à partir d'une
## entrée sauvegardée plutôt que d'un Building vivant — utilisé par
## world_map_controller.gd (_empire_defense_power, résolution des raids
## ennemis) puisqu'aucun Building n'existe tant qu'on reste sur la Carte du
## monde. Même formule exacte des deux côtés : base (BuildingData.
## damage_for_level/hp_for_level) + garnison (assigned_units), avec les
## mêmes multiplicateurs TechManager.
static func defense_damage_for_entry(entry: Dictionary) -> float:
	var data: BuildingData = GameData.get_building(String(entry.get("id", "")))
	if data == null or not data.is_defense or bool(entry.get("is_building", false)):
		return 0.0
	var level: int = int(entry.get("level", 1))
	var base: float = float(data.damage_for_level(level))
	var garrison := 0.0
	for unit_id in entry.get("assigned_units", []):
		var u: UnitData = GameData.get_unit(String(unit_id))
		if u != null and u.attack_interval > 0.0:
			garrison += float(u.damage) / u.attack_interval
	return (base + garrison * TechManager.defense_garrison_multiplier()) * TechManager.defense_damage_multiplier()


## Voir defense_damage_for_entry ci-dessus — reste valable même EN
## CONSTRUCTION (pas de garde is_building), même raison que Building.
## defense_hp().
static func defense_hp_for_entry(entry: Dictionary) -> float:
	var data: BuildingData = GameData.get_building(String(entry.get("id", "")))
	if data == null or not data.is_defense:
		return 0.0
	var level: int = int(entry.get("level", 1))
	var base: float = float(data.hp_for_level(level))
	var garrison := 0.0
	for unit_id in entry.get("assigned_units", []):
		var u: UnitData = GameData.get_unit(String(unit_id))
		if u != null:
			garrison += float(u.hp)
	return (base + garrison * TechManager.defense_garrison_multiplier()) * TechManager.defense_hp_multiplier()


## Puissance défensive totale de l'Empire à partir d'une liste de bâtiments
## SAUVEGARDÉS (voir defense_damage_for_entry/defense_hp_for_entry) — même
## moyenne géométrique dégâts/PV que VillageMarker.power_for, pour rester
## directement comparable à la puissance d'un raid ennemi. Partagée entre
## world_map_controller._empire_defense_power (résolution en direct) et
## WorldMapTicker (résolution d'un raid pendant que le joueur est ailleurs
## que la Carte, voir sa section "raids") : un seul endroit pour cette
## formule plutôt que deux copies à tenir manuellement synchronisées.
static func total_defense_power(buildings: Array) -> float:
	var total_damage := 0.0
	var total_hp := 0.0
	for entry: Variant in buildings:
		if entry is Dictionary:
			total_damage += defense_damage_for_entry(entry)
			total_hp += defense_hp_for_entry(entry)
	return sqrt(total_damage * total_hp)


## Reproduit ResourceManager.recalc_caps() à partir des entrées sauvegardées
## plutôt que de ResourceManager.storages (vide tant qu'aucun Building vivant
## n'existe, voir le commentaire d'en-tête de ce fichier).
static func _recalc_caps_from_entries(buildings: Array) -> void:
	var previous_caps := ResourceManager.caps.duplicate()
	var previous_amounts := ResourceManager.amounts.duplicate()
	for id in ResourceManager.RESOURCE_IDS:
		ResourceManager.caps[id] = int(ResourceManager.BASE_CAPS.get(id, 0))
	for entry: Variant in buildings:
		if not (entry is Dictionary):
			continue
		var data: BuildingData = GameData.get_building(String((entry as Dictionary).get("id", "")))
		if data == null or not data.is_storage:
			continue
		var bonus: int = storage_bonus_for_entry(entry)
		for res_id: String in data.storage_resources:
			ResourceManager.caps[res_id] = ResourceManager.get_cap(res_id) + bonus
	for id in ResourceManager.RESOURCE_IDS:
		ResourceManager.amounts[id] = minf(ResourceManager.get_amount(id), float(ResourceManager.get_cap(id)))
	if ResourceManager.caps != previous_caps or ResourceManager.amounts != previous_amounts:
		ResourceManager.notify_changed()


## Reproduit ArmyManager.recalc_housing() à partir des entrées sauvegardées —
## voir _recalc_caps_from_entries ci-dessus pour le même raisonnement.
static func _recalc_housing_from_entries(buildings: Array) -> void:
	var previous_cap: int = ArmyManager.housing_cap
	var total: int = ArmyManager.BASE_HOUSING
	for entry: Variant in buildings:
		if entry is Dictionary:
			total += housing_bonus_for_entry(entry)
	ArmyManager.housing_cap = int(round(float(total) * TechManager.housing_multiplier()))
	if ArmyManager.housing_cap != previous_cap:
		ArmyManager.notify_changed()
