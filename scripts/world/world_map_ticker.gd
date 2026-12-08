class_name WorldMapTicker
extends RefCounted

## Fait progresser les gisements de la Carte du monde MÊME quand la Carte
## n'est pas la scène active — typiquement pendant que le joueur est dans
## l'Empire. Sans ça, la barre de ressources de l'Empire ne reflétait la
## récolte en cours (bois, pierre, fer...) qu'au prochain passage sur la
## Carte du monde, où world_map_controller._catch_up_elapsed rattrape tout
## le temps écoulé d'un coup — correct, mais donnant l'impression que rien
## ne se passe tant qu'on ne retourne pas y jeter un œil.
##
## Simule aussi bien le TRAJET (une troupe encore "traveling_out" au moment
## de quitter la Carte doit pouvoir arriver et se mettre à récolter pendant
## qu'on est dans l'Empire — sans quoi la récolte restait bloquée
## indéfiniment tant qu'on ne rouvrait pas la Carte, quelle que soit la
## durée d'attente) que la récolte elle-même une fois "present", et le
## trajet retour ("traveling_back", restitution des unités à l'arrivée).
##
## Opère uniquement sur les DONNÉES sauvegardées, sans jamais instancier de
## ResourceNode/WorldTroop ni charger world_map.tscn : lit/écrit "world_map"
## dans le fichier de sauvegarde exactement comme world_map_controller.gd le
## ferait, en utilisant "travel_progress"/"travel_total_dist" (voir
## world_map_controller._save_world_map) pour calculer le temps d'arrivée
## sans avoir accès à la moindre géométrie de grille.
##
## Met à jour "last_tick_unix" à chaque appel : le rattrapage de
## world_map_controller.gd, au prochain chargement de la Carte, ne
## recomptera donc que le temps écoulé depuis le DERNIER appel ici, jamais
## deux fois la même récolte/le même trajet.


## Enregistré par EmpireView : Callable(race: String, level: int,
## village_name: String) -> bool, appelé quand un raid arrive PENDANT que le
## joueur est dans l'Empire (tick périodique) — renvoie vrai s'il prend en
## charge la résolution (notification "Prendre le commandement", voir
## CombatFlow.run_raid), faux pour laisser le Commandant gérer seul.
static var raid_arrival_handler: Callable = Callable()
## Vrai seulement pendant un tick() dont le temps rattrapé est court (le joueur
## était bien présent), jamais pendant un rattrapage d'absence.
static var _tick_is_live: bool = false
## Enregistré par EmpireView : Callable(report: Dictionary), appelé pour chaque
## bataille résolue automatiquement PENDANT que le joueur est dans l'Empire
## (voir _auto_resolve_village_entry) — sans lui, une arrivée hors Carte était
## totalement silencieuse (victoire, défaite, butin).
static var battle_report_handler: Callable = Callable()
## Rapports de bataille produits pendant le tick en cours, persistés dans
## world_map["pending_reports"] pour le journal de la Carte.
static var _reports: Array = []
const LIVE_TICK_MAX_SECONDS := 60.0

## Enregistré par EmpireView : Callable(entry: Dictionary) -> bool, appelé
## quand la troupe DU JOUEUR atteint un campement PENDANT qu'il est dans
## l'Empire (tick périodique, jamais un rattrapage d'absence — voir
## _tick_is_live). Renvoie vrai s'il affiche la notification "Prendre le
## commandement" (voir Hud.show_assault_prompt), faux s'il décline tout de
## suite (déjà un autre combat en cours de commandement, voir EmpireView.
## _commanding_battle) — dans ce cas la fenêtre posée juste avant l'appel est
## aussitôt annulée (voir _handle_village_arrived_outbound) et le Commandant
## tranche sans attendre. Contrairement à raid_arrival_handler (dont le
## booléen suffit à lui seul, la résolution d'un raid n'a pas d'état à faire
## persister le temps d'une décision), l'issue ici n'est pas connue avant la
## fin de CE tick quand la notification est bien affichée — voir
## "command_deadline_unix" sur l'entrée (posé juste avant cet appel, lu par
## _handle_in_combat_tick) qui fait foi d'un tick() à l'autre pour savoir si
## la fenêtre est encore ouverte, et resolve_village_command, appelé par
## EmpireView si le joueur clique "Prendre le commandement" avant qu'elle ne
## se referme.
static var assault_arrival_handler: Callable = Callable()
## Même délai que la fenêtre de commandement d'un raid (voir
## CombatResolver.config().raid_command_window_seconds) : pas de raison
## qu'un assaut lancé par le joueur lui accorde plus ou moins de temps pour
## réagir qu'une attaque subie.
static func assault_command_window_seconds() -> float:
	return CombatResolver.config().raid_command_window_seconds


static func tick() -> void:
	var save: Dictionary = SaveManager.load_game()
	var world_map: Dictionary = save.get("world_map", {})
	if world_map.is_empty():
		return

	var now := Time.get_unix_time_from_system()
	var last_tick: float = float(world_map.get("last_tick_unix", now))
	# Borné au temps RÉELLEMENT passé avec le jeu ouvert cette session (voir
	# TimeManager.clamp_elapsed_to_session/EmpireTicker.tick, même
	# raisonnement) — demandé : "je ne veux pas que le temps hors jeu soit
	# décompté". Ce tick() est appelé IMMÉDIATEMENT à l'entrée de l'Empire
	# (voir empire_view._ready), donc souvent le tout premier rattrapage
	# après un lancement d'application : sans ce plafond, un last_tick_unix
	# datant d'avant la fermeture aurait fait rattraper récolte/combats de
	# village sur tout le temps hors jeu.
	var elapsed: float = TimeManager.clamp_elapsed_to_session(maxf(0.0, now - last_tick))
	if elapsed <= 0.0:
		return

	_tick_is_live = elapsed <= LIVE_TICK_MAX_SECONDS
	_reports = []
	var nodes: Array = world_map.get("resource_nodes", [])
	for entry: Variant in nodes:
		if entry is Dictionary:
			_record_off_map_trail(world_map, entry, elapsed)
			_tick_node_entry(entry, elapsed)

	# Bug corrigé : seuls les gisements progressaient pendant l'absence de la
	# Carte — un assaut envoyé vers un campement (ou son rappel) restait
	# figé "en route" indéfiniment tant qu'on ne rouvrait pas la Carte,
	# quelle que soit la durée réelle de l'absence dans l'Empire.
	var villages: Array = world_map.get("villages", [])
	for entry: Variant in villages:
		if entry is Dictionary:
			_record_off_map_trail(world_map, entry, elapsed)
			_tick_village_entry(entry, elapsed)

	# Bug corrigé (signalé à l'audit) : la vigie de raids ennemis (voir
	# section "raids" plus bas) ne progressait jusqu'ici QUE sur l'instance
	# de scène WorldMapController, jamais pendant l'absence de la Carte —
	# rester dans l'Empire annulait donc entièrement le risque de raid, une
	# stratégie strictement dominante et non voulue.
	_tick_raid_watch(world_map, elapsed)
	_tick_is_live = false

	if not _reports.is_empty():
		var pending: Array = world_map.get("pending_reports", [])
		pending.append_array(_reports)
		world_map["pending_reports"] = pending
		var to_notify: Array = _reports
		_reports = []
		if battle_report_handler.is_valid():
			for report in to_notify:
				battle_report_handler.call(report)

	world_map["last_tick_unix"] = now
	SaveManager.save_world_map(world_map)


## Le ticker n'instancie pas la grille. Il mémorise donc les trajets parcourus
## hors carte (y compris ceux terminés avant le retour du joueur) ; la scène
## les repeint sur son vrai chemin A* à sa prochaine ouverture.
static func _record_off_map_trail(world_map: Dictionary, entry: Dictionary, elapsed: float) -> void:
	var state: String = String(entry.get("state", ""))
	if state != "traveling_out" and state != "traveling_back":
		return
	var progress: float = float(entry.get("travel_progress", 0.0))
	var total_dist: float = float(entry.get("travel_total_dist", 0.0))
	var reached: float = 1.0 if total_dist <= 0.001 else minf(1.0, progress + elapsed * WorldTroop.SPEED / total_dist)
	var trails: Array = world_map.get("pending_corruption_trails", [])
	var outbound: bool = state == "traveling_out"
	var cell_x: int = int(entry.get("cell_x", -1))
	var cell_y: int = int(entry.get("cell_y", -1))
	for trail in trails:
		if int(trail.get("cell_x", -2)) == cell_x and int(trail.get("cell_y", -2)) == cell_y and bool(trail.get("outbound", false)) == outbound:
			trail["progress"] = maxf(float(trail.get("progress", 0.0)), reached)
			return
	trails.append({"cell_x": cell_x, "cell_y": cell_y, "outbound": outbound, "progress": reached})
	world_map["pending_corruption_trails"] = trails


## Au redémarrage, le mini-jeu n'existe plus alors qu'un camp peut rester
## enregistré "in_combat". Résout ce combat une seule fois avant le premier
## tick, même si aucun temps de jeu ne s'est écoulé hors de l'application.
## Réconcilie aussi les anciennes sauvegardes qui gardent des unités
## déployées sans aucun assaut associé (impossible à rejouer sans camp).
static func recover_interrupted_assaults() -> void:
	var save: Dictionary = SaveManager.load_game()
	var world_map: Dictionary = save.get("world_map", {})
	if world_map.is_empty():
		return
	_reports = []
	var changed: bool = false
	for raw_entry in world_map.get("villages", []):
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		if String(entry.get("state", "")) != "in_combat":
			continue
		if (entry.get("roster", []) as Array).is_empty():
			var rebuilt: Array = []
			for unit_id in entry.get("assigned_units", {}):
				for _i in range(maxi(0, int(entry["assigned_units"][unit_id]))):
					rebuilt.append({"unit_id": String(unit_id), "hp": 1.0, "max_hp": 1.0})
			entry["roster"] = rebuilt
		if (entry["roster"] as Array).is_empty():
			entry["state"] = "idle"
			entry["assigned_units"] = {}
			changed = true
			continue
		entry.erase("command_deadline_unix")
		_auto_resolve_village_entry(entry)
		changed = true
	var expected: Dictionary = {}
	for raw_entry in world_map.get("villages", []):
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		if not String(entry.get("state", "idle")) in ["traveling_out", "traveling_back", "in_combat"]:
			continue
		var roster: Array = entry.get("roster", [])
		if roster.is_empty():
			for unit_id in entry.get("assigned_units", {}):
				expected[String(unit_id)] = int(expected.get(String(unit_id), 0)) + int(entry["assigned_units"][unit_id])
		else:
			for raw_unit in roster:
				if raw_unit is Dictionary and float(raw_unit.get("hp", 0.0)) > 0.0:
					var unit_id: String = String(raw_unit.get("unit_id", ""))
					expected[unit_id] = int(expected.get(unit_id, 0)) + 1
	for unit_id in ArmyManager.deployed_army.keys().duplicate():
		var extra: int = int(ArmyManager.deployed_army[unit_id]) - int(expected.get(String(unit_id), 0))
		if extra > 0:
			ArmyManager.return_deployed_unit(String(unit_id), extra)
			changed = true
	if not changed:
		return
	var pending: Array = world_map.get("pending_reports", [])
	pending.append_array(_reports)
	world_map["pending_reports"] = pending
	save["world_map"] = world_map
	save["army"] = ArmyManager.to_save_dict()
	save["resources"] = ResourceManager.to_save_dict()
	if not SaveManager.save_raw(save):
		push_error("Impossible de sauvegarder la résolution des assauts interrompus.")
	elif battle_report_handler.is_valid():
		for report: Dictionary in _reports:
			battle_report_handler.call(report)
	_reports = []


## Fait progresser une entrée de gisement de `elapsed` secondes : trajet
## aller jusqu'à son arrivée (puis récolte pour le reste du temps), trajet
## retour jusqu'à son arrivée (restitution des unités), ou récolte directe
## si déjà "present" — réplique en pur Dictionary ce qu'un WorldTroop/
## ResourceNode feraient en direct sur la Carte (voir world_map_controller
## ._catch_up_node_troop).
## assigned_units (units déjà présentes) produisent en continu, QUE l'état
## soit "present", "traveling_out" (un renfort voyage encore, voir
## ResourceNode._process) ou "traveling_back" (un rappel PARTIEL emmène
## d'autres unités, voir ResourceNode.recall_selected) : seul pending_units
## ne contribue jamais. Un trajet qui s'achève PENDANT `elapsed` fait donc
## produire l'ancienne composition jusqu'à l'arrivée, PUIS la nouvelle pour
## le reste — pas un simple avant/après tout ou rien.
static func _tick_node_entry(node_entry: Dictionary, elapsed: float) -> void:
	var state: String = String(node_entry.get("state", "idle"))

	if state == "traveling_out" or state == "traveling_back":
		var leftover: float = _advance_travel(node_entry, elapsed)
		if leftover < 0.0:
			_produce(node_entry, elapsed) # encore en trajet : l'ancienne composition produit pour tout ce temps
			return
		_produce(node_entry, elapsed - leftover) # ancienne composition jusqu'à l'arrivée
		if state == "traveling_out":
			# Le panier (pending_units) rejoint assigned_units à l'arrivée —
			# pas avant (voir ResourceNode.on_arrived_outbound).
			var assigned_arr: Array = node_entry.get("assigned_units", [])
			for u in node_entry.get("pending_units", []):
				assigned_arr.append(u)
			node_entry["assigned_units"] = assigned_arr
		else:
			# Seules les unités RAPPELÉES (pending_units) sont restituées —
			# pas tout assigned_units : les autres n'ont jamais cessé d'être
			# présentes (voir ResourceNode.on_arrived_home). mark_unassigned
			# ici aussi (bug corrigé, à l'origine d'une désynchronisation
			# Population signalée) : sans lui, ArmyManager.assigned_army
			# gardait ces unités marquées "assignées" pour de bon dès qu'un
			# retour de gisement se terminait pendant l'absence du joueur
			# (Empire) — refund_unit seul les rend disponibles dans `army`,
			# mais assigned_army ne redescendait JAMAIS, gonflant
			# artificiellement housing_used() à chaque retour traité hors
			# ligne. ResourceNode.on_arrived_home (chemin en direct sur la
			# Carte) appelle déjà les deux ensemble.
			for unit_id in node_entry.get("pending_units", []):
				ArmyManager.refund_unit(String(unit_id), 1)
				ArmyManager.mark_unassigned(String(unit_id), 1)
		node_entry["pending_units"] = []
		var still_assigned: Array = node_entry.get("assigned_units", [])
		node_entry["state"] = "present" if not still_assigned.is_empty() else "idle"
		_produce(node_entry, leftover) # nouvelle composition pour le temps restant après l'arrivée
		return

	if state != "present":
		return
	_produce(node_entry, elapsed)


static func _produce(node_entry: Dictionary, elapsed: float) -> void:
	if elapsed <= 0.0:
		return
	var assigned: Array = node_entry.get("assigned_units", [])
	if assigned.is_empty():
		return
	var data: ResourceNodeData = GameData.get_resource_node(String(node_entry.get("type", "")))
	if data == null:
		return
	var remaining: float = float(node_entry.get("remaining", 0.0))
	if remaining <= 0.0:
		return
	# TimeManager.average_night_multiplier(elapsed), pas night_multiplier()
	# (l'instant présent) : bug corrigé (signalé à l'audit), voir
	# EmpireTicker._production_per_min_for_entry_at pour le même raisonnement
	# — `elapsed` ici couvre potentiellement plusieurs cycles jour/nuit
	# complets (10 minutes réelles chacun, voir TimeManager.DAY_CYCLE_SECONDS)
	# pendant une longue absence de la Carte du monde. Ancré sur `elapsed`
	# secondes avant l'heure ACTUELLE : une approximation légèrement décalée
	# dans le cas où cet appel couvre seulement une PARTIE d'un `elapsed`
	# plus large déjà découpé par _tick_node_entry (trajet puis récolte, voir
	# ses deux appels à _produce) — nettement plus précis que l'ancien
	# instantané unique dans tous les cas, sans viser une simulation
	# parfaitement alignée dans le temps qui exigerait de faire remonter des
	# horodatages absolus jusqu'ici.
	var per_sec: float = data.gather_rate_per_servant * float(assigned.size()) / 60.0 * TechManager.gather_multiplier() * ArmyManager.mood_multiplier() * TimeManager.average_night_multiplier(elapsed)
	var take: float = minf(per_sec * elapsed, remaining)
	if take <= 0.0:
		return
	node_entry["remaining"] = remaining - take
	ResourceManager.grant(data.resource_id, take)


## Avance "travel_progress" de `elapsed` secondes de trajet (à la vitesse
## WorldTroop.SPEED, sur la distance "travel_total_dist" enregistrée au
## départ du voyage). Retourne le temps restant APRÈS arrivée (>= 0) si la
## troupe arrive pendant cet appel, ou -1.0 si elle est encore en trajet à
## la fin de cet appel (auquel cas travel_progress est simplement mis à jour
## pour le prochain appel).
static func _advance_travel(node_entry: Dictionary, elapsed: float) -> float:
	var progress: float = float(node_entry.get("travel_progress", 0.0))
	var total_dist: float = float(node_entry.get("travel_total_dist", 0.0))
	if total_dist <= 0.001:
		node_entry["travel_progress"] = 1.0
		return elapsed
	var time_to_arrival: float = ((1.0 - progress) * total_dist) / WorldTroop.SPEED
	if elapsed >= time_to_arrival:
		node_entry["travel_progress"] = 1.0
		return elapsed - time_to_arrival
	node_entry["travel_progress"] = progress + (elapsed * WorldTroop.SPEED) / total_dist
	return -1.0


## Fait progresser une entrée de VILLAGE de `elapsed` secondes : trajet
## aller jusqu'à l'arrivée (puis combat pour le reste du temps), combat en
## cours, ou trajet retour jusqu'à l'arrivée (restitution des survivantes) —
## réplique en pur Dictionary ce qu'un VillageMarker ferait en direct sur la
## Carte (voir VillageMarker._process/fast_forward/_resolve_victory/
## _resolve_defeat/on_arrived_home), pour qu'un assaut lancé (ou son rappel)
## continue bien de progresser pendant qu'on est dans l'Empire — jusqu'ici
## seuls les gisements (_tick_node_entry ci-dessus) en bénéficiaient.
static func _tick_village_entry(entry: Dictionary, elapsed: float) -> void:
	var state: String = String(entry.get("state", "idle"))

	if state == "traveling_out" or state == "traveling_back":
		var leftover: float = _advance_travel(entry, elapsed)
		if leftover < 0.0:
			return # encore en trajet, rien de plus à faire ce tick
		if state == "traveling_out":
			# Une troupe (même un unique Thrall envoyé en éclaireur) qui
			# atteint le campement révèle son identité pour de bon — voir
			# VillageMarker.on_arrived_outbound/`scouted`.
			entry["state"] = "in_combat"
			entry["scouted"] = true
			_handle_village_arrived_outbound(entry)
		else:
			_resolve_village_arrived_home(entry)
		return

	if state == "in_combat":
		_handle_in_combat_tick(entry)


## Arrivée devant un campement : propose de prendre le commandement si le
## joueur est bien présent dans l'Empire à cet instant (voir
## assault_arrival_handler/_tick_is_live) — sinon (absence, ou aucun
## gestionnaire enregistré, ex. sur la Carte elle-même où VillageMarker gère
## déjà ça en direct) le Commandant résout tout de suite, comme avant ce
## correctif. Le gestionnaire renvoie faux (demandé : "si le joueur est déjà
## en mini-jeu... cette dernière passera en automatique") quand EmpireView a
## déjà un autre combat en cours de commandement — la fenêtre posée juste
## avant est alors aussitôt annulée, pas question de la laisser courir 20s
## pour rien puisque personne ne pourra jamais cliquer dessus.
static func _handle_village_arrived_outbound(entry: Dictionary) -> void:
	if _tick_is_live and assault_arrival_handler.is_valid():
		entry["command_deadline_unix"] = Time.get_unix_time_from_system() + assault_command_window_seconds()
		if bool(assault_arrival_handler.call(entry)):
			return
		entry.erase("command_deadline_unix")
	_auto_resolve_village_entry(entry)


## Rappelé à chaque tick tant qu'une troupe reste "in_combat" : tant que
## "command_deadline_unix" n'est pas encore atteint, la fenêtre de
## commandement est toujours ouverte (voir _handle_village_arrived_outbound)
## — on patiente sans rien résoudre. Passé ce délai (ou si le champ est
## absent, cas normal d'une résolution jamais proposée au joueur), le
## Commandant tranche.
static func _handle_in_combat_tick(entry: Dictionary) -> void:
	var deadline: float = float(entry.get("command_deadline_unix", 0.0))
	if deadline > 0.0:
		if Time.get_unix_time_from_system() < deadline:
			return
		entry.erase("command_deadline_unix")
	_auto_resolve_village_entry(entry)


## Le Commandant gère seul la bataille d'une troupe arrivée pendant l'absence
## du joueur (voir VillageMarker.auto_resolve, MÊME logique en pur
## Dictionary) : tirage sur le rapport de base via CombatResolver, aucun
## mini-jeu possible hors de la Carte.
static func _auto_resolve_village_entry(entry: Dictionary) -> void:
	var roster: Array = entry.get("roster", [])
	if roster.is_empty():
		return
	var units: Dictionary = {}
	for raw_e in roster:
		var e: Dictionary = raw_e
		if float(e["hp"]) > 0.0:
			var id: String = String(e["unit_id"])
			units[id] = int(units.get(id, 0)) + 1
	var camp_power: float = VillageMarker.power_for(String(entry.get("race", "human")), int(entry.get("level", 1)))
	var result: Dictionary = CombatResolver.auto_battle(CombatResolver.base_ratio(CombatResolver.units_power(units), camp_power))
	_apply_battle_result(entry, result)


## Extrait de _auto_resolve_village_entry (voir son commentaire) pour être
## réutilisable avec un résultat qui ne vient PAS d'un tirage automatique :
## voir resolve_village_command, appelé quand le joueur a commandé lui-même
## la bataille (mini-jeu ouvert depuis l'Empire, voir assault_arrival_
## handler/build_assault_context) — même application des pertes, même
## victoire/défaite, même rapport, quelle que soit la source du résultat.
static func _apply_battle_result(entry: Dictionary, result: Dictionary) -> void:
	var roster: Array = entry.get("roster", [])
	var sent: int = roster.size()
	var lost: int = CombatResolver.apply_tactical_hp_to_roster(roster, result["unit_hp_by_type"]) if result.has("unit_hp_by_type") else CombatResolver.apply_losses_to_roster(roster, float(result["loss_fraction"]), result.get("casualty_order", []))
	entry["roster"] = roster
	entry["troop_hp"] = _roster_total_hp(roster)
	var loot_text := ""
	var loot_data: Dictionary = {}
	if bool(result["victory"]):
		loot_data = _resolve_village_victory(entry, roster)
		loot_text = String(loot_data["text"])
		GuildManager.record_camp_victory(String(entry.get("race", "human")), int(entry.get("level", 1)), lost, bool(result.get("commanded", false)))
	else:
		_resolve_village_defeat(entry)
	_reports.append({
		"village": String(entry.get("name", "")), "race": String(entry.get("race", "human")), "level": int(entry.get("level", 1)),
		"victory": bool(result["victory"]), "loot": loot_text, "sent": sent, "lost": lost,
		"loot_res": loot_data.get("resources", {}), "thralls": int(loot_data.get("thralls", 0)),
		"base_ratio": float(result.get("base_ratio", 0.0)), "time_unix": Time.get_unix_time_from_system(),
	})


## Contexte de mini-jeu (voir CombatMinigame.open) construit à partir d'une
## entrée de village en pur Dictionary — même contenu que VillageMarker.
## battle_context(), pour le cas où le joueur commande lui-même l'issue
## depuis l'Empire (voir assault_arrival_handler) : aucune scène de Carte du
## monde n'est chargée à cet instant, donc pas de VillageMarker vivant à
## interroger. `timeout` à 0 (contrairement à CombatFlow.run_raid) : la
## fenêtre de décision a déjà eu lieu côté notification (voir
## Hud.show_assault_prompt) avant même d'ouvrir ce mini-jeu — une fois
## ouvert, plus de compte à rebours superposé.
static func build_assault_context(entry: Dictionary) -> Dictionary:
	var units: Dictionary = {}
	var hp_by_type: Dictionary = {}
	for raw_e in entry.get("roster", []):
		var e: Dictionary = raw_e
		if float(e.get("hp", 0.0)) > 0.0:
			var id: String = String(e["unit_id"])
			units[id] = int(units.get(id, 0)) + 1
			if not hp_by_type.has(id):
				hp_by_type[id] = []
			(hp_by_type[id] as Array).append(float(e["hp"]) / maxf(float(e.get("max_hp", 1.0)), 1.0))
	var race: String = String(entry.get("race", "human"))
	var level: int = int(entry.get("level", 1))
	var village_name: String = String(entry.get("name", ""))
	var player_power: float = CombatResolver.units_power(units)
	var camp_power: float = VillageMarker.power_for(race, level)
	var alive_total: int = 0
	for count in units.values():
		alive_total += int(count)
	return {
		"kind": "assault", "title": "%s — Nv.%d" % [village_name, level],
		"subtitle": Loc.t("Puissance de la troupe : %d — puissance du campement : %d") % [int(round(player_power)), int(round(camp_power))],
		"race": race, "enemy_race": race, "units": units, "unit_hp_by_type": hp_by_type,
		"intro": Loc.t("Votre troupe est arrivée devant %s. Qui mènera la bataille ?") % village_name,
		"ally_label": Loc.t("Votre troupe"), "foe_label": Loc.t("Campement"),
		"base_ratio": CombatResolver.base_ratio(player_power, camp_power),
		"rounds": CombatResolver.rounds_for(race),
		"timeout": 0.0, "pause_tree": true,
		"weather": WeatherManager.current,
		"describe": func(result: Dictionary) -> String:
			# Même arrondi que les portraits et les pertes réellement appliquées.
			var count: int = CombatResolver.loss_count(alive_total, float(result["loss_fraction"]))
			if count <= 0:
				return Loc.t("Aucune unité perdue.")
			return Loc.t("Unités perdues : %d sur %d.") % [count, alive_total],
	}


## Voir assault_arrival_handler : appelé par EmpireView une fois le mini-jeu
## commandé par le joueur terminé. Recharge la sauvegarde À CET INSTANT
## (jamais l'entrée reçue par le handler, celle d'un tick() déjà terminé et
## sauvegardé) pour ne jamais écraser ce qui a changé ailleurs sur la Carte
## depuis (récolte, un autre village...), retrouve CE village par sa
## cellule — identité stable, jamais son nom (voir _find_village_by_cell) —
## et lui applique le résultat exactement comme une résolution automatique
## (voir _apply_battle_result), avant de notifier le Journal/la notification
## de résultat comme le ferait tick().
static func resolve_village_command(village_cell: Vector2i, result: Dictionary) -> void:
	var save: Dictionary = SaveManager.load_game()
	var world_map: Dictionary = save.get("world_map", {})
	var villages: Array = world_map.get("villages", [])
	for raw_e in villages:
		var entry: Dictionary = raw_e
		if int(entry.get("cell_x", -1)) != village_cell.x or int(entry.get("cell_y", -1)) != village_cell.y:
			continue
		if String(entry.get("state", "")) != "in_combat":
			return # déjà résolu entre-temps (ex. le délai est tombé pile avant le clic)
		entry.erase("command_deadline_unix")
		_reports = []
		_apply_battle_result(entry, result)
		world_map["villages"] = villages
		var pending: Array = world_map.get("pending_reports", [])
		pending.append_array(_reports)
		world_map["pending_reports"] = pending
		var to_notify: Array = _reports
		_reports = []
		SaveManager.save_world_map(world_map)
		if battle_report_handler.is_valid():
			for report in to_notify:
				battle_report_handler.call(report)
		return


static func _roster_total_hp(roster: Array) -> float:
	var total := 0.0
	for raw_e in roster:
		var e: Dictionary = raw_e
		total += float(e["hp"])
	return total


## Voir VillageMarker._resolve_victory : butin accordé immédiatement, le
## village grisé pour DEFEAT_COOLDOWN_SECONDS, "Unités restantes" recomptées
## à partir des seules survivantes, puis trajet retour engagé — la distance
## déjà connue du trajet ALLER (travel_total_dist) est réutilisée telle
## quelle pour le retour (mêmes deux points, sens inverse), seul
## travel_progress repart de 0.
static func _resolve_village_victory(entry: Dictionary, roster: Array) -> Dictionary:
	entry["hp"] = 0.0
	entry["roster"] = roster
	entry["troop_hp"] = _roster_total_hp(roster)
	entry["last_outcome"] = "victory"
	entry["cooldown_end_unix"] = Time.get_unix_time_from_system() + VillageMarker.DEFEAT_COOLDOWN_SECONDS
	var survivors: Dictionary = {}
	for raw_e in roster:
		var e: Dictionary = raw_e
		if float(e["hp"]) > 0.0:
			var id: String = String(e["unit_id"])
			survivors[id] = int(survivors.get(id, 0)) + 1
	entry["assigned_units"] = survivors

	var level: int = int(entry.get("level", 1))
	var race_id: String = String(entry.get("race", "human"))
	var race_info: Dictionary = WorldMapController.VILLAGE_RACES.get(race_id, WorldMapController.VILLAGE_RACES["human"])
	var loot_resources: Array = race_info.get("loot_resources", ["blood"])
	# Même fonction et même arrondi que VillageMarker._loot_amounts : le
	# rattrapage d'un assaut hors carte doit verser exactement le même butin.
	var power: float = VillageMarker.power_for(race_id, level)
	var loot_parts: Array[String] = []
	var loot_res: Dictionary = {}
	var loot_thralls_total: int = 0
	for raw_id in loot_resources:
		var id: String = String(raw_id)
		var requested: int = VillageMarker.loot_amount_for(race_id, level, id)
		var before: float = ResourceManager.get_amount(id)
		ResourceManager.grant(id, float(requested))
		var amount: int = roundi(ResourceManager.get_amount(id) - before)
		loot_res[id] = amount
		loot_parts.append("%d %s" % [amount, Loc.t("Os") if id == "bone_dust" else Hud.resource_display_name(id)])
	if loot_resources.has("blood"):
		var loot_thralls: int = int(round(VillageMarker.LOOT_THRALLS_RATE * power))
		if loot_thralls > 0:
			ArmyManager.grant_unit("thrall", loot_thralls)
			loot_thralls_total = loot_thralls
			loot_parts.append("%d %s" % [loot_thralls, Loc.t("Thralls")])

	entry["state"] = "traveling_back"
	entry["travel_progress"] = 0.0
	return {"text": ", ".join(loot_parts), "resources": loot_res, "thralls": loot_thralls_total}


## Voir VillageMarker._resolve_defeat : les survivantes éventuelles battent en
## retraite (trajet retour, sans butin ni cooldown) ; s'il n'en reste aucune,
## retour direct à IDLE.
static func _resolve_village_defeat(entry: Dictionary) -> void:
	entry["last_outcome"] = "defeat"
	var survivors: Dictionary = {}
	for raw_e in entry.get("roster", []):
		var e: Dictionary = raw_e
		if float(e.get("hp", 0.0)) > 0.0:
			var id: String = String(e["unit_id"])
			survivors[id] = int(survivors.get(id, 0)) + 1
	if not survivors.is_empty():
		entry["assigned_units"] = survivors
		entry["state"] = "traveling_back"
		entry["travel_progress"] = 0.0
		return
	entry["roster"] = []
	entry["assigned_units"] = {}
	entry["troop_hp"] = 0.0
	entry["troop_max_hp"] = 0.0
	entry["state"] = "idle"


## Voir VillageMarker.on_arrived_home : seules les entrées du roster encore
## en vie rentrent réellement (une unité déjà perdue en combat est déjà
## retirée de deployed_army pour de bon, voir _apply_damage_to_roster).
static func _resolve_village_arrived_home(entry: Dictionary) -> void:
	for raw_e in entry.get("roster", []):
		var e: Dictionary = raw_e
		if float(e.get("hp", 0.0)) > 0.0:
			ArmyManager.return_deployed_unit(String(e.get("unit_id", "")), 1)
	entry["roster"] = []
	entry["assigned_units"] = {}
	entry["state"] = "idle"
	entry["hp"] = 0.0
	entry["troop_hp"] = 0.0


# ------------------------------------------------------------------ raids --
## Fait progresser la vigie de raids ennemis (voir world_map_controller.gd,
## section "raids" — _raid_timer/_start_raid_watch/_launch_raid/_on_raid_
## troop_arrived) exactement comme le reste de ce fichier fait progresser
## gisements et villages pendant que l'Empire est actif. Bug corrigé (signalé
## à l'audit) : jusqu'ici, tout cet état (minuteur, éventuel raid en trajet)
## ne vivait QUE sur l'instance de scène WorldMapController — jamais
## persisté, jamais rattrapé — ce qui annulait entièrement le risque de raid
## dès que le joueur restait dans l'Empire, une stratégie strictement
## dominante et non voulue. "world_map.raid_watch" reprend ici les MÊMES
## règles (RAID_CHECK_INTERVAL, RAID_CHANCE_DIVISOR, RAID_LOSS_STOCK_PERCENT —
## voir leurs constantes dans world_map_controller.gd) pour qu'un raid ait
## une chance égale de survenir, réussir ou échouer, que le joueur regarde la
## Carte ou non. world_map_controller.gd persiste désormais ce même champ à
## chaque lancement/résolution en direct (voir _persist_raid_watch), pour que
## ce système-ci sache toujours reprendre exactement où l'autre s'est arrêté.
##
## Forme de "raid_watch" :
## {"state": "idle", "next_check_seconds": float} — en attente, countdown
## avant le prochain contrôle (mêmes rôle et unité que Timer.wait_time côté
## scène).
## {"state": "traveling", "village_cell_x"/"village_cell_y": int (identifie
## le campement assaillant par sa cellule — un village ne bouge jamais),
## "travel_progress"/"travel_total_dist": float} — raid en route, mêmes deux
## champs et même convention que tout autre trajet de ce fichier (voir
## _advance_travel, directement réutilisée ci-dessous).
static func _tick_raid_watch(world_map: Dictionary, elapsed: float) -> void:
	var raid: Dictionary = world_map.get("raid_watch", {})
	if raid.is_empty():
		# Jamais initialisée par world_map_controller._start_raid_watch (carte
		# neuve, ou sauvegarde antérieure à cette fonctionnalité) : programme
		# le premier contrôle sans rien résoudre ce tick-ci, comme le ferait
		# la scène elle-même à son propre premier _ready().
		world_map["raid_watch"] = {"state": "idle", "next_check_seconds": WorldMapController.RAID_CHECK_INTERVAL}
		return
	if String(raid.get("state", "idle")) == "traveling":
		var leftover: float = _advance_travel(raid, elapsed)
		world_map["raid_watch"] = raid
		if leftover < 0.0:
			return # encore en trajet, rien de plus à faire ce tick
		_resolve_raid_arrival(world_map, raid)
		world_map["raid_watch"] = {"state": "idle", "next_check_seconds": WorldMapController.RAID_CHECK_INTERVAL}
		# Le temps restant après l'arrivée peut suffire à atteindre (voire
		# dépasser) le PROCHAIN contrôle — jamais deux raids en parallèle
		# (même règle qu'en direct, voir world_map_controller._on_raid_troop_
		# arrived, qui ne relance le minuteur qu'une fois le raid précédent
		# entièrement résolu).
		_tick_raid_idle(world_map, leftover)
		return
	_tick_raid_idle(world_map, elapsed)


## Fait progresser l'attente entre deux contrôles de raid — peut en couvrir
## PLUSIEURS d'affilée si `elapsed` est assez long (plusieurs heures
## d'absence), chacun avec sa propre chance indépendante, exactement comme
## des contrôles successifs en direct (voir world_map_controller._on_raid_
## check_timeout) les auraient joués un par un.
static func _tick_raid_idle(world_map: Dictionary, elapsed: float) -> void:
	if elapsed <= 0.0:
		return
	var remaining: float = elapsed
	var next_check: float = float(world_map.get("raid_watch", {}).get("next_check_seconds", WorldMapController.RAID_CHECK_INTERVAL))
	# Garde-fou : `elapsed` est déjà borné à la session (voir TimeManager.
	# clamp_elapsed_to_session), donc un nombre de contrôles toujours
	# raisonnable même pour une longue session — ce plafond ne devrait jamais
	# être atteint en pratique.
	var safety := 256
	while remaining >= next_check and safety > 0:
		safety -= 1
		remaining -= next_check
		next_check = WorldMapController.RAID_CHECK_INTERVAL
		if _attempt_raid(world_map):
			var raid: Dictionary = world_map.get("raid_watch", {})
			var leftover: float = _advance_travel(raid, remaining)
			world_map["raid_watch"] = raid
			if leftover < 0.0:
				return # encore en trajet à la fin de l'elapsed rattrapé
			_resolve_raid_arrival(world_map, raid)
			world_map["raid_watch"] = {"state": "idle", "next_check_seconds": WorldMapController.RAID_CHECK_INTERVAL}
			_tick_raid_idle(world_map, leftover)
			return
	world_map["raid_watch"] = {"state": "idle", "next_check_seconds": next_check - remaining}


## Tire une chance de raid (niveau du Trône / RAID_CHANCE_DIVISOR, voir
## world_map_controller._on_raid_check_timeout pour la version en direct) et,
## en cas de succès, fait basculer world_map["raid_watch"] en "traveling" —
## renvoie faux sans rien modifier si aucun campement n'est éligible ou si le
## tirage échoue (l'appelant garde alors la main sur next_check_seconds).
static func _attempt_raid(world_map: Dictionary) -> bool:
	var throne_lvl: int = clampi(_saved_throne_level(), 1, 4)
	var chance: float = float(throne_lvl) / WorldMapController.RAID_CHANCE_DIVISOR
	var candidates: Array = _raid_candidates(world_map)
	if candidates.is_empty() or randf() >= chance:
		return false
	var village: Dictionary = candidates[randi() % candidates.size()]
	_ensure_village_level_finalized(village)
	var village_cell := Vector2i(int(village.get("cell_x", 0)), int(village.get("cell_y", 0)))
	var empire_cell := Vector2i(WorldMapGenerator.GRID_W / 2, WorldMapGenerator.GRID_H / 2)
	world_map["raid_watch"] = {
		"state": "traveling",
		"village_cell_x": village_cell.x, "village_cell_y": village_cell.y,
		"travel_progress": 0.0,
		"travel_total_dist": _distance_between_cells(village_cell, empire_cell),
	}
	return true


## Même repli que world_map_controller._saved_throne_level (-1 si aucun
## Trône encore posé, clampé à 1 par l'appelant ci-dessus) — dupliqué ici
## plutôt que partagé : cette classe n'a jamais accès à l'instance de scène.
static func _saved_throne_level() -> int:
	for entry: Variant in SaveManager.load_game().get("buildings", []):
		if entry is Dictionary:
			var d: BuildingData = GameData.get_building(String((entry as Dictionary).get("id", "")))
			if d != null and d.is_town_hall:
				return int((entry as Dictionary).get("level", 1))
	return -1


## Verrouille le niveau de `village` (voir VillageMarker.level_finalized/
## WorldMapGenerator.random_level_for_throne) s'il ne l'est pas déjà. Un
## campement peut devenir candidat à un raid (voir _raid_candidates, qui ne
## filtre que sur le brouillard révélé et le cooldown) avant même d'avoir
## jamais été instancié côté scène (voir world_map_controller.
## _instantiate_village_entry, l'AUTRE endroit qui verrouille ce même champ,
## réservé aux campements que le joueur regarde/approche réellement) : sans
## ce même verrouillage ici, un tel campement lancerait son raid avec son
## niveau encore "brut" de génération (non pondéré par le Trône) — et ce
## niveau ne serait alors JAMAIS mis à jour ensuite, y compris à sa toute
## première visite en direct, puisque level_finalized serait déjà (à tort)
## absent de toute mise à jour ultérieure. `village` est une référence directe
## dans world_map["villages"] (voir _raid_candidates) : la modifier ici suffit,
## sans étape de sauvegarde séparée.
static func _ensure_village_level_finalized(village: Dictionary) -> void:
	if bool(village.get("level_finalized", false)):
		return
	village["level"] = WorldMapGenerator.random_level_for_throne(_saved_throne_level())
	village["level_finalized"] = true


## Équivalent de world_map_controller._visible_raid_candidates à partir des
## seules données sauvegardées : un campement "fog_revealed" (même
## information que le brouillard VISIBLE en direct, voir FogOfWar.get/
## set_revealed_indices — indices plats y*GRID_W+x) et pas déjà sur le flanc
## (cooldown_end_unix, voir VillageMarker.is_on_cooldown) est candidat —
## mêmes deux conditions, ni plus ni moins, que la version en direct.
static func _raid_candidates(world_map: Dictionary) -> Array:
	var revealed: Dictionary = {}
	for idx in world_map.get("fog_revealed", []):
		revealed[int(idx)] = true
	var result: Array = []
	var now := Time.get_unix_time_from_system()
	for entry: Variant in world_map.get("villages", []):
		if not (entry is Dictionary):
			continue
		var v: Dictionary = entry
		if float(v.get("cooldown_end_unix", 0.0)) > now:
			continue
		var cell := Vector2i(int(v.get("cell_x", 0)), int(v.get("cell_y", 0)))
		if not revealed.has(cell.y * WorldMapGenerator.GRID_W + cell.x):
			continue
		result.append(v)
	return result


## Distance (mêmes unités que WorldTroop.SPEED/travel_total_dist ailleurs
## dans ce fichier) entre deux cellules de la Carte, en pure projection
## isométrique (voir IsoGrid.cell_to_world) — un décalage constant (l'origin)
## s'annule dans une distance entre deux points qui le partagent tous les
## deux, donc IsoGrid.origin_for_grid(GRID_H) convient ici sans avoir accès
## au grid_node réel de la scène (inexistant tant que l'Empire, pas la
## Carte, est actif).
static func _distance_between_cells(a: Vector2i, b: Vector2i) -> float:
	var origin: Vector2 = IsoGrid.origin_for_grid(WorldMapGenerator.GRID_H)
	return IsoGrid.cell_to_world(a, origin).distance_to(IsoGrid.cell_to_world(b, origin))


## Résolution à l'arrivée (voir world_map_controller._on_raid_troop_arrived
## pour la version en direct, MÊME formule via EmpireTicker.total_defense_
## power) : puissance du campement assaillant comparée à la puissance
## défensive totale de l'Empire — défense au moins égale, aucune
## conséquence ; sinon perte de Sang plafonnée au stock actuel.
static func _resolve_raid_arrival(world_map: Dictionary, raid: Dictionary) -> void:
	var village_cell := Vector2i(int(raid.get("village_cell_x", 0)), int(raid.get("village_cell_y", 0)))
	var village: Dictionary = _find_village_by_cell(world_map, village_cell)
	if village.is_empty():
		return
	var race: String = String(village.get("race", "human"))
	var level: int = int(village.get("level", 1))
	# Le joueur est présent dans l'Empire (tick périodique, pas un rattrapage
	# d'absence) : EmpireView peut lui proposer de prendre le commandement (voir
	# raid_arrival_handler) — c'est alors lui qui applique le résultat.
	if _tick_is_live and raid_arrival_handler.is_valid():
		if bool(raid_arrival_handler.call(race, level, String(village.get("name", "")))):
			return
	# Sinon (absence, ou personne pour répondre) : le Commandant gère seul, MÊME
	# formule que la Carte en direct — voir CombatFlow.auto_raid.
	CombatFlow.auto_raid(race, level)


static func _find_village_by_cell(world_map: Dictionary, cell: Vector2i) -> Dictionary:
	for entry: Variant in world_map.get("villages", []):
		if entry is Dictionary and int(entry.get("cell_x", -1)) == cell.x and int(entry.get("cell_y", -1)) == cell.y:
			return entry
	return {}


## Point d'entrée utilisé par world_map_controller._start_raid_watch à
## l'ouverture de la Carte, pour rattraper le temps écoulé depuis la
## dernière fois que CE système (raid_watch) a tourné — pendant symétrique
## de tick() ci-dessus, mais appelable isolément (sans retoucher aux
## gisements/villages, déjà traités par _catch_up_elapsed côté scène) et sur
## un `save` complet plutôt que sur les seules données déjà chargées par
## tick(). Contrairement à tick() (rappelée en boucle tant que l'Empire
## reste actif, où laisser un raid "en trajet" pour le prochain appel est
## sans conséquence), celle-ci n'a qu'UNE SEULE chance de rattraper ce temps
## avant que la scène ne reprenne la main visuellement : un raid encore
## "en trajet" à l'issue de ce rattrapage est donc résolu tout de suite
## (traité comme arrivé) plutôt que de rester sans troupe visible à l'écran
## pour le représenter — plus simple qu'une reconstruction visuelle d'un
## trajet entamé hors-ligne, pour un cas déjà rare (il faudrait que le raid
## se soit déclenché PENDANT cette absence précise, sans avoir eu le temps
## d'arriver).
static func catch_up_raid_watch(save: Dictionary, elapsed: float) -> void:
	if elapsed <= 0.0:
		return
	var world_map: Dictionary = save.get("world_map", {})
	if world_map.is_empty():
		return
	_tick_raid_watch(world_map, elapsed)
	var raid: Dictionary = world_map.get("raid_watch", {})
	if String(raid.get("state", "idle")) == "traveling":
		_resolve_raid_arrival(world_map, raid)
		world_map["raid_watch"] = {"state": "idle", "next_check_seconds": WorldMapController.RAID_CHECK_INTERVAL}
