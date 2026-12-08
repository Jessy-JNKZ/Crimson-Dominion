extends Node

## Autoload "GuildManager". Gère le tableau de la Guilde des Aventuriers
## (voir BuildingData.is_guild) : jusqu'à BOARD_SIZE contrats proposés à la
## fois, piochés dans GameData.guild_quests. Un seul NOUVEAU contrat est
## ajouté par intervalle propre à la Guilde (10 min à l'Âge de la Pierre,
## puis -10 % par âge jusqu'à 5 min aux Reliques Primordiales), pas de
## renouvellement en bloc — un contrat refusé (ou simplement ignoré) reste
## affiché tel quel jusqu'à ce qu'il devienne le plus ancien et se fasse
## remplacer (voir _add_one_quest : au-delà de BOARD_SIZE, le plus ancien
## disparaît pour laisser la place). accept_quest ne fait que retirer l'id du
## tableau, jamais l'inverse.
##
## Accepter (voir accept_quest) déplace le contrat vers active_ids SANS
## accorder la récompense — ce n'est qu'une prise en charge, pas une fin de
## quête. La récompense n'est accordée qu'à la VALIDATION (voir
## validate_quest, bouton "Valider" du Journal des Quêtes), et seulement si
## sa condition (GuildQuestData.objective_type — ressource à livrer, unité à
## envoyer, temps à laisser filer, technologie à avoir recherchée) est
## remplie (voir can_validate) — signalé : un bouton "Valider" toujours actif
## ne représentait aucun effort réel du joueur.
##
## Autoload indépendant de la scène Empire (comme ResourceManager) : tourne
## en continu tant que l'application est ouverte, quelle que soit la scène
## active, pour que l'arrivée des contrats ET le décompte des objectifs "time"
## restent vrais même en dehors de l'Empire.

signal board_changed
signal active_changed

const BOARD_SIZE := 3
const BASE_CONTRACT_INTERVAL := 600.0 # 10 minutes réelles, comme l'ancien jour de jeu
const INTERVAL_REDUCTION_PER_AGE := 0.10

var board_ids: Array = []
var active_ids: Array = []
## id de contrat actif -> secondes écoulées depuis son acceptation — n'a de
## sens que pour objective_type == "time" (voir can_validate), mais tenu à
## jour pour TOUS les contrats actifs par simplicité (coût négligeable).
var _active_elapsed: Dictionary = {}
## Victoires intervenues pendant chaque contrat actif, sauvegardées pour que
## le progrès ne dépende pas de la scène ou d'un redémarrage.
var _victories_by_id: Dictionary = {}
var _next_contract_elapsed: float = 0.0


func _ready() -> void:
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	add_child(t)
	t.timeout.connect(_on_tick)


func _on_tick() -> void:
	for id in active_ids:
		_active_elapsed[id] = float(_active_elapsed.get(id, 0.0)) + 1.0
	if not QuestManager.has_flag("guild_contract_done"):
		return
	_next_contract_elapsed += 1.0
	var interval: float = seconds_between_quests()
	if _next_contract_elapsed >= interval:
		_next_contract_elapsed -= interval
		_add_one_quest()


## La réduction est additive par âge : 0/10/20/30/40/50 %, jamais une
## capitalisation de 10 % sur l'intervalle précédent.
static func interval_for_age(age: int) -> float:
	return BASE_CONTRACT_INTERVAL * (1.0 - INTERVAL_REDUCTION_PER_AGE * float(clampi(age, 0, TechManager.AGE_NAMES.size() - 1)))


func seconds_between_quests() -> float:
	return interval_for_age(TechManager.current_age_index())


## Pioche UN contrat (parmi ceux ni déjà proposés, ni déjà actifs) et
## l'ajoute au tableau. Au-delà de BOARD_SIZE, le plus ancien (board_ids[0] —
## l'ordre d'insertion fait office d'ancienneté) est retiré pour lui laisser
## la place, qu'il ait été lu ou non : un contrat ignoré n'est pas protégé.
## Silencieux si le pool restant est épuisé.
func _add_one_quest() -> void:
	var pool: Array = _available_pool()
	if pool.is_empty():
		return
	board_ids.append(pool[randi() % pool.size()])
	if board_ids.size() > BOARD_SIZE:
		board_ids.pop_front()
	board_changed.emit()


## Force l'apparition d'un contrat PRÉCIS sur le tableau, en ignorant le
## tirage aléatoire de _add_one_quest — utilisé UNE FOIS par le tutoriel
## (voir empire_view._handle_building_placed_quests) pour garantir un
## contrat trivialement validable dès la construction de la Guilde, plutôt
## que de dépendre du tirage habituel qui pourrait proposer un contrat long
## ou coûteux à ce stade. Sans effet si `id` est déjà sur le tableau ou déjà
## actif (jamais de doublon).
func force_add_quest(id: String) -> void:
	if id == "" or board_ids.has(id) or active_ids.has(id):
		return
	board_ids.append(id)
	if board_ids.size() > BOARD_SIZE:
		board_ids.pop_front()
	board_changed.emit()


## Démarre l'alimentation normale après le contrat forcé du tutoriel : un
## premier tirage immédiat, puis un intervalle complet avant le suivant.
func begin_normal_feed() -> void:
	_add_one_quest()
	_next_contract_elapsed = 0.0


## Temps réel restant, issu du même compteur que le tirage. Un changement
## d'âge raccourcit immédiatement le délai sans perdre le temps déjà passé.
func seconds_until_next_quest() -> float:
	return maxf(0.0, seconds_between_quests() - _next_contract_elapsed)


## Exclut aussi les contrats dont l'âge minimum (voir GuildQuestData.min_age)
## n'est pas encore atteint (demande explicite : certains contrats — liés à
## une technologie ou une ressource tardive — ne doivent être proposés
## qu'une fois l'ère correspondante atteinte, pas dès le début).
func _available_pool() -> Array:
	var pool: Array = []
	var age: int = TechManager.current_age_index()
	for id in GameData.guild_quests.keys():
		if board_ids.has(id) or active_ids.has(id):
			continue
		# Osric est présenté par Ashvael après la première recherche ; le
		# tirage périodique ne doit pas le proposer avant ce déclencheur.
		if id == "guild_q_human_veilleur" and not QuestManager.has_flag("research_tech_done"):
			continue
		var def: GuildQuestData = GameData.get_guild_quest(String(id))
		if def != null and def.min_age > age:
			continue
		pool.append(id)
	return pool


## Idempotent : rejouer le dialogue d'un contrat déjà accepté (voir "Parler"
## depuis le Journal des Quêtes) déclenche à nouveau ce même effet sans
## dupliquer l'entrée ni remettre son décompte "time" à zéro. N'accorde
## AUCUNE récompense (voir validate_quest) — ne fait que prendre le contrat
## en charge.
func accept_quest(id: String) -> void:
	SessionLog.record("accept_quest", {"id": id})
	if id == "" or active_ids.has(id):
		return
	board_ids.erase(id)
	active_ids.append(id)
	_active_elapsed[id] = 0.0
	_victories_by_id[id] = []
	active_changed.emit()
	board_changed.emit()


## Secondes écoulées depuis l'acceptation d'un contrat actif (0 s'il n'est
## pas actif) — utilisé par Hud pour afficher un décompte "45/90s" sur les
## contrats à objectif "time".
func elapsed_for(id: String) -> float:
	return float(_active_elapsed.get(id, 0.0))


func record_camp_victory(race: String, level: int, lost: int, commanded: bool) -> void:
	var event := {"race": race, "level": level, "lost": lost, "commanded": commanded}
	for id in active_ids:
		var def: GuildQuestData = GameData.get_guild_quest(String(id))
		if def == null or def.requirements.is_empty():
			continue
		var has_victory := false
		for req in def.requirements:
			if String(req.get("type", "")) == "victory":
				has_victory = true
				break
		if has_victory:
			var history: Array = _victories_by_id.get(id, [])
			history.append(event.duplicate())
			_victories_by_id[id] = history
	if not active_ids.is_empty():
		active_changed.emit()


func requirement_progress(quest_id: String, req: Dictionary) -> float:
	var target: String = String(req.get("id", ""))
	match String(req.get("type", "")):
		"resource": return ResourceManager.get_amount(target)
		"unit": return float(ArmyManager.army.get(target, 0))
		"time": return elapsed_for(quest_id)
		"tech": return 1.0 if TechManager.is_researched(target) else 0.0
		"victory":
			var count := 0
			for event in _victories_by_id.get(quest_id, []):
				if String(req.get("race", "")) != "" and String(event.get("race", "")) != String(req["race"]):
					continue
				if int(event.get("level", 0)) < int(req.get("min_level", 1)):
					continue
				if req.has("max_losses") and int(event.get("lost", 0)) > int(req["max_losses"]):
					continue
				if bool(req.get("commanded", false)) and not bool(event.get("commanded", false)):
					continue
				count += 1
			return float(count)
	return 0.0


func _advanced_requirements_met(quest_id: String, def: GuildQuestData) -> bool:
	for req in def.requirements:
		var needed: float = float(req.get("amount", 1.0))
		if requirement_progress(quest_id, req) < needed:
			return false
	return true


## True si le contrat `id` est actif ET que sa condition de validation (voir
## GuildQuestData.objective_type) est actuellement remplie. Ne consomme
## rien — voir validate_quest pour la dépense effective.
func can_validate(id: String) -> bool:
	if not active_ids.has(id):
		return false
	var def: GuildQuestData = GameData.get_guild_quest(id)
	if def == null:
		return false
	if not def.requirements.is_empty():
		return _advanced_requirements_met(id, def)
	match def.objective_type:
		"resource":
			return ResourceManager.get_amount(def.objective_id) >= def.objective_amount
		"unit":
			return int(ArmyManager.army.get(def.objective_id, 0)) >= int(def.objective_amount)
		"time":
			return elapsed_for(id) >= def.objective_amount
		"tech":
			return TechManager.is_researched(def.objective_id)
	return false


## Dépense l'objectif (ressource/unité — "time"/"tech" ne consomment rien),
## accorde la récompense et retire le contrat de active_ids pour de bon —
## le geste qui "termine" réellement un contrat pris en charge (voir bouton
## "Valider" du Journal des Quêtes, Hud._rebuild_quest_journal). Refuse
## silencieusement (renvoie null) si le contrat n'est pas actif ou que sa
## condition n'est pas encore remplie — jamais de récompense "gratuite".
## Renvoie la définition accordée pour que l'appelant affiche une bannière
## de complétion avec le détail du gain, sans avoir à relire GameData.
func validate_quest(id: String) -> GuildQuestData:
	SessionLog.record("validate_quest", {"id": id})
	if not can_validate(id):
		return null
	var def: GuildQuestData = GameData.get_guild_quest(id)
	if def == null:
		return null
	if not def.requirements.is_empty():
		var resources := {}
		for req in def.requirements:
			match String(req.get("type", "")):
				"resource":
					var resource_id: String = String(req.get("id", ""))
					resources[resource_id] = float(resources.get(resource_id, 0.0)) + float(req.get("amount", 0.0))
				"unit":
					ArmyManager.spend_unit(String(req.get("id", "")), int(req.get("amount", 0)))
		if not resources.is_empty():
			ResourceManager.spend(resources)
	else:
		match def.objective_type:
			"resource": ResourceManager.spend({def.objective_id: def.objective_amount})
			"unit": ArmyManager.spend_unit(def.objective_id, int(def.objective_amount))
	ResourceManager.grant("tech_point", float(def.reward_tech_points))
	if def.reward_resource != "":
		ResourceManager.grant(def.reward_resource, def.reward_resource_amount)
	active_ids.erase(id)
	_active_elapsed.erase(id)
	_victories_by_id.erase(id)
	active_changed.emit()
	return def


func remove_active_quest(id: String) -> void:
	if not active_ids.has(id):
		return
	active_ids.erase(id)
	_active_elapsed.erase(id)
	_victories_by_id.erase(id)
	active_changed.emit()


func reset() -> void:
	board_ids = []
	active_ids = []
	_active_elapsed = {}
	_victories_by_id = {}
	_next_contract_elapsed = 0.0
	# Plus de premier contrat offert d'office ici (retiré, demandé) : le
	# tableau doit rester VIDE jusqu'à ce que le tutoriel de la Guilde force
	# puis valide son propre contrat garanti (voir force_add_quest/
	# begin_normal_feed) — sans ça, un contrat tiré au hasard dès le début de
	# partie se serait retrouvé sur le tableau à côté de celui du tutoriel,
	# alors que le joueur ne doit avoir accès qu'à lui seul pendant cette
	# étape.


func to_save_dict() -> Dictionary:
	return {"board_ids": board_ids, "active_ids": active_ids, "active_elapsed": _active_elapsed, "victories_by_id": _victories_by_id, "next_contract_elapsed": _next_contract_elapsed}


func load_from_dict(d: Dictionary) -> void:
	board_ids = d.get("board_ids", [])
	active_ids = d.get("active_ids", [])
	_active_elapsed = d.get("active_elapsed", {})
	_victories_by_id = d.get("victories_by_id", {})
	# Anciennes sauvegardes : conserver la phase du cycle quotidien plutôt
	# que redémarrer arbitrairement un délai complet au chargement.
	_next_contract_elapsed = maxf(0.0, float(d.get("next_contract_elapsed", (1.0 - TimeManager.seconds_until_next_day() / TimeManager.DAY_CYCLE_SECONDS) * seconds_between_quests())))
	# Repli de compatibilité UNIQUEMENT pour une sauvegarde antérieure à cette
	# fonctionnalité, qui n'a donc AUCUNE clé "guild" du tout (d vide) — à
	# distinguer d'un tableau simplement vide à raison aujourd'hui (tutoriel
	# de la Guilde pas encore terminé, voir reset/_on_tick, ou tous les
	# contrats déjà pris en charge) : tester d.is_empty() plutôt que
	# board_ids/active_ids vides évite de peupler un contrat surprise dans
	# ces deux cas légitimes.
	if d.is_empty():
		_add_one_quest()
	board_changed.emit()
