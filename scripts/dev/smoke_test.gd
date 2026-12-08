extends Node

## Suite permanente de non-régression. SaveManager isole automatiquement
## ses fichiers sous res://.test-results, même lors d'un lancement direct.
var failures: Array[String] = []


func _ready() -> void:
	assert(SaveManager.test_mode, "Les tests doivent être isolés")
	seed(20260930)
	await get_tree().process_frame
	# TimeManager.hour démarre à 22.0 (voir time_manager.gd), en pleine nuit —
	# sans ce recalage, TOUTES les assertions de production/dégâts ci-dessous
	# hériteraient du bonus nocturne (+50%, voir TimeManager.night_multiplier)
	# et échoueraient contre leurs valeurs de base attendues. Fixé à midi,
	# loin de toute frontière jour/nuit, pour rester déterministe. Le bonus
	# nocturne lui-même est vérifié plus loin (voir "Bonus nocturne").
	TimeManager.hour = 12.0
	_check("GameData charge 29 bâtiments", GameData.buildings.size() == 29)
	# 11 (était 10) : +1 avec Seigneur Thrall (thrall_lord.tres — second
	# palier d'évolution de l'Arène des Thralls, jamais entraîné directement).
	_check("GameData charge 12 unités", GameData.units.size() == 12)
	# 12 (était 11) : +1 avec quest_demon_king_confrontation.tres (Journal de
	# la confrontation finale contre le Roi Démon, voir DialogueDatabase.
	# dlg_demon_king_confrontation).
	_check("GameData charge 12 quêtes", GameData.quests.size() == 12)
	# 37 (était 32) : +5 avec la branche Défense (tech_mur_dos,
	# tech_fleche_ossements, tech_defense_damage, tech_defense_hp,
	# tech_defense_garrison — voir data/techs/) et l'activation de
	# charognards_de_guerre/fortification_de_fer (déjà comptées avant, seul
	# locked_preview change).
	_check("GameData charge 37 technologies", GameData.techs.size() == 37)
	_check("GameData charge 10 gisements", GameData.resource_nodes.size() == 10)
	_check("GameData charge 84 contrats de Guilde", GameData.guild_quests.size() == 84)
	var advanced_count := 0
	for guild_id in GameData.guild_quests:
		var advanced_id: String = String(guild_id)
		if not advanced_id.begins_with("guild_adv_"):
			continue
		advanced_count += 1
		var advanced: GuildQuestData = GameData.get_guild_quest(advanced_id)
		var original: GuildQuestData = GameData.get_guild_quest("guild_q_" + advanced_id.trim_prefix("guild_adv_"))
		_check("Contrat avancé avec PNJ et portrait réutilisés : %s" % advanced_id, original != null and advanced.npc_name == original.npc_name and advanced.npc_portrait == original.npc_portrait)
		_check("Contrat avancé multi-objectifs et âge défini : %s" % advanced_id, advanced.requirements.size() >= 2 and advanced.min_age >= 1 and advanced.min_age <= 5)
		var tree: Dictionary = DialogueDatabase.get_tree(advanced.dialogue_id)
		_check("Dialogue complet du contrat : %s" % advanced_id, tree.has("start") and tree.has("offer") and tree.has("reward"))
		for req in advanced.requirements:
			var kind: String = String(req.get("type", ""))
			var target: String = String(req.get("id", ""))
			var valid := false
			match kind:
				"resource": valid = ResourceManager.BASE_CAPS.has(target)
				"unit": valid = GameData.get_unit(target) != null
				"tech": valid = GameData.get_tech(target) != null
				"time": valid = true
				"victory": valid = VillageMarker.RACE_POWER_MULT.has(String(req.get("race", "")))
			_check("Objectif valide de %s : %s" % [advanced_id, kind], valid)
	_check("42 nouveaux contrats de Guilde", advanced_count == 42)
	# Le premier palier doit rester finançable depuis les gains du tutoriel,
	# et les producteurs de matières brutes doivent pouvoir être amorcés avec
	# une expédition courte plutôt qu'une récolte de plusieurs dizaines de minutes.
	for building_id in ["bone_vault", "thrall_arena"]:
		var entry_cost: Dictionary = GameData.get_building(building_id).cost_for_level(1)
		_check("Premier palier %s accessible" % building_id, int(entry_cost.get("blood", -1)) == 180 and int(entry_cost.get("bone_dust", -1)) == 80)
		# Cas prudent : toutes les tombes sont fouillées avant de construire,
		# donc les gains initiaux sont plafonnés à 500 Sang et 300 Os. Les
		# dépenses du tutoriel comprennent un Thrall formé (300/215 au total),
		# puis le contrat tutoriel rend 60 Sang et consomme un Thrall.
		_check("%s finançable même après plafonnement des tombes" % building_id, ResourceManager.BASE_CAPS["blood"] - 300 + 60 >= int(entry_cost["blood"]) and ResourceManager.BASE_CAPS["bone_dust"] - 215 >= int(entry_cost["bone_dust"]))
	for building_id in ["night_orchard", "blessed_quarry"]:
		var entry_cost: Dictionary = GameData.get_building(building_id).cost_for_level(1)
		var raw_id: String = "wood" if building_id == "night_orchard" else "stone"
		_check("Producteur %s amorçable" % building_id, int(entry_cost.get("blood", -1)) == 200 and int(entry_cost.get(raw_id, -1)) == 80)
	_check("Forêt : dix Bois par Thrall et par minute", is_equal_approx(GameData.get_resource_node("forest").gather_rate_per_servant, 10.0))
	_check("Carrière : huit Pierre par Thrall et par minute", is_equal_approx(GameData.get_resource_node("quarry").gather_rate_per_servant, 8.0))

	var throne_data: BuildingData = GameData.get_building("throne")
	_check("Throne trouvé", throne_data != null)

	var grid := BuildGrid.new()
	add_child(grid)
	var b := Building.new()
	add_child(b)
	b.setup(throne_data, 1, Vector2i(4, 4), 0.0)
	grid.occupy(Vector2i(4, 4), throne_data.size, b)
	_check("Grille occupée après placement", not grid.is_area_free(Vector2i(4, 4), Vector2i(1, 1)))
	_check("Zone hors grille occupée reste libre", grid.is_area_free(Vector2i(0, 0), Vector2i(1, 1)))

	var well_data: BuildingData = GameData.get_building("blood_well")
	var before_blood: float = ResourceManager.get_amount("blood")
	var well := Building.new()
	add_child(well)
	well.setup(well_data, 1, Vector2i(0, 0), 0.0)
	# Formule générique (voir BuildingData.production_for_level/
	# Building.staff_multiplier, demande explicite) : une base de 10/min
	# active MÊME sans serviteur, +25% par serviteur assigné en plus —
	# remplace l'ancien rendement linéaire (flat_yield_per_servant), qui
	# donnait zéro sans personne assigné.
	# * TimeManager.night_multiplier() (voir plus haut, hour=12.0 = plein
	# jour) : débuff diurne de -25% désormais appliqué à toute production
	# (demandé) — sans quoi une base "14/min" resterait à 14 même en plein
	# jour, alors que ce multiplicateur générique s'applique déjà partout où
	# Building.production_per_min/EmpireTicker.production_per_min_for_entry
	# sont appelés.
	_check("Le Puits de Sang produit sa base même sans serviteur assigné", is_equal_approx(well.production_per_min(), 14.0 * TimeManager.night_multiplier()))
	ArmyManager.grant_unit("thrall", 1)
	_check("Assignation d'un serviteur au Puits de Sang (avant envoi en production)", well.assign_unit("thrall"))
	_check("1 serviteur au Puits de Sang = base +25% = 17.5/min", is_equal_approx(well.production_per_min(), 17.5 * TimeManager.night_multiplier()))

	# --- Rendement du Puits de Sang/Charnier Ancestral SELON LE NIVEAU (bug
	# corrigé, signalé : "recalcule aussi les rendements des bâtiments") : la
	# production restait IDENTIQUE à tous les niveaux — améliorer
	# ces deux bâtiments ne rapportait donc jamais rien, contrairement à
	# n'importe quel autre bâtiment de production (Scierie, Aciérie...).
	_check("Le Puits de Sang produit plus à mesure qu'il monte de niveau (Nv.1 < Nv.2 < Nv.3)", well_data.production_for_level(1) < well_data.production_for_level(2) and well_data.production_for_level(2) < well_data.production_for_level(3))
	var sanctuary_data: BuildingData = GameData.get_building("sanctuary")
	_check("Le Charnier Ancestral produit plus à mesure qu'il monte de niveau (Nv.1 < Nv.2)", sanctuary_data.production_for_level(1) < sanctuary_data.production_for_level(2))
	_check("Le premier Puits produit 14 Sang/min de base", is_equal_approx(well_data.production_for_level(1), 14.0))
	_check("Le premier Charnier produit 12 Os/min de base", is_equal_approx(sanctuary_data.production_for_level(1), 12.0))
	_check("Améliorations de Sang et d'Os rémunératrices", is_equal_approx(well_data.production_for_level(2), 26.0) and is_equal_approx(well_data.production_for_level(3), 44.0) and is_equal_approx(sanctuary_data.production_for_level(2), 23.0))

	# --- Bonus nocturne (+50% production/assaut, demandé) : voir
	# TimeManager.night_multiplier/is_night. Remis à midi juste après pour ne
	# pas fausser les assertions de production suivantes, qui supposent
	# toutes hour=12.0 (voir le recalage en tête de _ready).
	TimeManager.hour = 22.0
	_check("Bonus nocturne : +50% production (Puits de Sang, 1 serviteur)", is_equal_approx(well.production_per_min(), 17.5 * 1.5))
	TimeManager.hour = 12.0

	# --- EmpireTicker.production_per_min_for_entry / _tick_building_entry
	# (voir Hud.total_yield_per_min et l'appel périodique sur la Carte du
	# monde) : doit suivre exactement la même formule que Building.
	# production_per_min ci-dessus, y compris hors de l'Empire (pendant
	# l'absence, ou pour le "X/min" affiché sur la Carte du monde).
	var saved_well_entry: Dictionary = {"id": "blood_well", "level": 1, "is_building": false, "assigned_units": ["thrall"]}
	_check("production_per_min_for_entry retrouve 17.5/min à partir des seules données sauvegardées", is_equal_approx(EmpireTicker.production_per_min_for_entry(saved_well_entry), 17.5 * TimeManager.night_multiplier()))
	var blood_before_ticker: float = ResourceManager.get_amount("blood")
	EmpireTicker._tick_building_entry(saved_well_entry, 6.0)
	_check("_tick_building_entry crédite bien du Sang pour un Puits de Sang sauvegardé", ResourceManager.get_amount("blood") > blood_before_ticker)

	await get_tree().create_timer(1.2).timeout
	_check("Puits de sang produit du sang une fois un serviteur assigné", ResourceManager.get_amount("blood") > before_blood)
	well.unassign_unit(0) # remis à vide : le test dédié aux serviteurs, plus bas, réassigne lui-même

	var ossuary_data: BuildingData = GameData.get_building("ossuary")
	var cap_before: int = ResourceManager.get_cap("blood")
	var ossuary := Building.new()
	add_child(ossuary)
	ossuary.setup(ossuary_data, 1, Vector2i(2, 2), 0.0)
	_check("Ossuaire augmente le plafond de sang", ResourceManager.get_cap("blood") > cap_before)

	var warehouse_data: BuildingData = GameData.get_building("warehouse")
	var wood_cap_before: int = ResourceManager.get_cap("wood")
	var warehouse := Building.new()
	add_child(warehouse)
	warehouse.setup(warehouse_data, 1, Vector2i(2, 4), 0.0)
	_check("Entrepôt augmente le plafond de bois", ResourceManager.get_cap("wood") > wood_cap_before)
	ResourceManager.grant("wood", 50.0)
	ResourceManager.grant("stone", 50.0)
	ResourceManager.grant("iron", 50.0)
	_check("Ressources génériques (bois/pierre/fer) créditées", ResourceManager.get_amount("wood") >= 50.0 and ResourceManager.get_amount("stone") >= 50.0 and ResourceManager.get_amount("iron") >= 50.0)

	_check("village_drained absent avant dialogue", not QuestManager.has_flag("village_drained"))
	var thrall_data: UnitData = GameData.get_unit("thrall")
	var nightwing_locked: bool = true
	for u: UnitData in GameData.trainable_units(2):
		if u.id == "nightwing":
			nightwing_locked = false
	_check("Ailenoire verrouillée avant le choix", nightwing_locked)

	QuestManager.set_flag("village_drained")
	ResourceManager.grant("blood", 300)
	# Une nouvelle partie démarre désormais à 0 sur toutes les ressources (voir
	# ResourceManager.START_AMOUNTS) : la Poussière d'Ossements, utilisée plus
	# bas pour l'exhumation d'un Thrall, doit être accordée explicitement ici.
	ResourceManager.grant("bone_dust", 100)
	QuestManager.complete("quest_emissary")
	var nightwing_unlocked: bool = false
	for u: UnitData in GameData.trainable_units(2):
		if u.id == "nightwing":
			nightwing_unlocked = true
	_check("Ailenoire débloquée après le choix 'drain'", nightwing_unlocked)
	_check("Quête marquée terminée", QuestManager.is_completed("quest_emissary"))

	# --- Restriction du menu Bâtiments pendant le tutoriel (voir
	# QuestManager.tutorial_required_building_id / Hud._select_build_category,
	# demande explicite) : un seul bâtiment réclamé à la fois, dans l'ordre où
	# empire_view._handle_building_placed_quests pose ces mêmes drapeaux.
	_check("Avant tout drapeau : le tutoriel réclame le Trône", QuestManager.tutorial_required_building_id() == "throne")
	QuestManager.set_flag("throne_placed_done")
	# Voir dlg_blood_well_intro et suivants (DialogueDatabase) : chaque
	# bâtiment n'apparaît dans le tiroir qu'UNE FOIS son dialogue
	# d'introduction refermé (drapeau "*_intro_seen", demande explicite) —
	# pas dès que l'étape précédente s'achève.
	_check("Trône placé, dialogue du Puits pas encore vu : aucun bâtiment réclamé", QuestManager.tutorial_required_building_id() == "")
	QuestManager.set_flag("blood_well_intro_seen")
	_check("Dialogue du Puits refermé : le tutoriel réclame le Puits de Sang", QuestManager.tutorial_required_building_id() == "blood_well")
	QuestManager.set_flag("blood_well_done")
	_check("Puits bâti, dialogue du Charnier pas encore vu : aucun bâtiment réclamé", QuestManager.tutorial_required_building_id() == "")
	QuestManager.set_flag("sanctuary_intro_seen")
	_check("Dialogue du Charnier refermé : le tutoriel réclame le Charnier Ancestral", QuestManager.tutorial_required_building_id() == "sanctuary")
	QuestManager.set_flag("sanctuary_done")
	_check("Charnier bâti, dialogue de la Crypte pas encore vu : aucun bâtiment réclamé", QuestManager.tutorial_required_building_id() == "")
	QuestManager.set_flag("crypt_intro_seen")
	_check("Dialogue de la Crypte refermé : le tutoriel réclame la Crypte des Thralls", QuestManager.tutorial_required_building_id() == "crypt_of_thralls")
	QuestManager.set_flag("crypt_done")
	_check("Crypte bâtie, premier thrall pas encore formé : aucun bâtiment réclamé", QuestManager.tutorial_required_building_id() == "")
	QuestManager.set_flag("first_thralls_done")
	_check("Premier thrall formé, dialogue de la Guilde pas encore vu : aucun bâtiment réclamé", QuestManager.tutorial_required_building_id() == "")
	QuestManager.set_flag("guild_intro_seen")
	_check("Dialogue de la Guilde refermé : le tutoriel réclame la Guilde", QuestManager.tutorial_required_building_id() == "guild")
	QuestManager.set_flag("guild_done")
	_check("Guilde bâtie : le tutoriel ne réclame plus rien (menu complet)", QuestManager.tutorial_required_building_id() == "")

	# Coût de la Guilde réduit pour rester accessible à ce stade (demande
	# explicite — l'ancien prix, 500 Sang + 200 Os, dépassait largement ce
	# qu'un joueur peut avoir accumulé juste après avoir formé son premier
	# thrall, voir data/buildings/crypt_of_thralls.tres pour comparaison).
	var guild_cost: Dictionary = GameData.get_building("guild").cost_for_level(1)
	_check("Le coût de la Guilde reste accessible à ce stade du tutoriel", float(guild_cost.get("blood", 0)) <= 200.0 and float(guild_cost.get("bone_dust", 0)) <= 150.0)

	var crypt_data: BuildingData = GameData.get_building("crypt_of_thralls")
	var crypt := Building.new()
	add_child(crypt)
	crypt.setup(crypt_data, 1, Vector2i(6, 6), 0.0)
	_check("Logement disponible après Crypte", ArmyManager.housing_cap > 0)
	var trained: bool = crypt.queue_train(thrall_data)
	_check("Mise en file d'entraînement d'un Thrall", trained)
	await get_tree().create_timer(thrall_data.train_seconds + 0.5).timeout
	_check("Thrall entraîné après le délai", int(ArmyManager.army.get("thrall", 0)) >= 1)

	# La Crypte terminée ne doit plus accepter de serviteur caché : les
	# ouvriers du chantier sont rendus à l'armée à son achèvement.
	var housing_before_servant: int = ArmyManager.housing_cap
	ArmyManager.grant_unit("thrall", 1)
	_check("Crypte terminée : pas de nouvelle affectation cachée", not crypt.assign_unit("thrall"))
	_check("Un ouvrier de chantier ne modifie pas le Logement", ArmyManager.housing_cap == housing_before_servant)

	var army_before_assign: int = int(ArmyManager.army.get("thrall", 0))
	# Bug corrigé : un serviteur assigné disparaissait purement et simplement
	# de la Population (spend_unit() le retire de army sans qu'aucun autre
	# compteur ne le recompte) — voir ArmyManager.assigned_army, désormais
	# inclus dans housing_used()/total_army_count().
	var total_before_assign: int = ArmyManager.total_army_count()
	var housing_used_before_assign: int = ArmyManager.housing_used()
	_check("Assignation d'un serviteur au Puits de Sang", well.assign_unit("thrall"))
	_check("L'assignation prélève un Thrall de l'armée", int(ArmyManager.army.get("thrall", 0)) == army_before_assign - 1)
	_check("Le serviteur assigné augmente le rendement", well.staff_multiplier() > 1.0)
	_check("Un serviteur assigné ne fait PAS baisser la Population totale", ArmyManager.total_army_count() == total_before_assign)
	_check("Un serviteur assigné ne fait PAS baisser le Logement utilisé", ArmyManager.housing_used() == housing_used_before_assign)
	_check("Retrait du serviteur", well.unassign_unit(0))
	_check("Le retrait rend le Thrall à l'armée", int(ArmyManager.army.get("thrall", 0)) == army_before_assign)
	_check("Le retrait laisse la Population totale inchangée", ArmyManager.total_army_count() == total_before_assign)
	well.assign_unit("thrall") # ré-assigné pour vérifier la persistance dans la sauvegarde plus bas
	grid.occupy(Vector2i(0, 0), well_data.size, well)

	crypt.queue_train(thrall_data) # un second Thrall pour le test de gisement ci-dessous
	await get_tree().create_timer(thrall_data.train_seconds + 0.5).timeout

	var forest_data: ResourceNodeData = GameData.get_resource_node("forest")
	_check("Forêt trouvée dans GameData", forest_data != null)
	var node := ResourceNode.new()
	add_child(node)
	node.setup(forest_data)
	var wood_before: float = ResourceManager.get_amount("wood")

	# --- Premier envoi : "unités envoyées" (pending_units) tant que le
	# drapeau n'est pas arrivé, AUCUNE contribution à la récolte pendant ce
	# temps (bug demandé à corriger : distinguer présentes/envoyées).
	_check("Assignation d'une unité à la Forêt (mise en attente)", node.assign_unit("thrall"))
	_check("L'assignation passe le gisement en attente (STAGED)", node.state == ResourceNode.State.STAGED)
	_check("L'unité assignée va dans pending_units, pas assigned_units", node.pending_units.size() == 1 and node.assigned_units.is_empty())
	_check("Pas de récolte tant que la troupe n'est pas partie", not node.can_recall())
	node.begin_travel_out()
	_check("L'envoi passe en TRAVELING_OUT", node.state == ResourceNode.State.TRAVELING_OUT)
	_check("En chemin, l'unité reste dans pending_units (aucune récolte)", node.assigned_units.is_empty())
	await get_tree().create_timer(0.5).timeout
	_check("Aucune récolte tant que le drapeau n'est pas arrivé", ResourceManager.get_amount("wood") == wood_before)
	node.on_arrived_outbound() # simule l'arrivée du WorldTroop (mouvement testé séparément)
	_check("L'arrivée passe le gisement en PRESENT", node.state == ResourceNode.State.PRESENT)
	_check("L'arrivée déplace l'unité vers assigned_units (présente)", node.assigned_units.size() == 1 and node.pending_units.is_empty())
	await get_tree().create_timer(1.2).timeout
	_check("La forêt produit du bois une fois la troupe présente", ResourceManager.get_amount("wood") > wood_before)
	_check("La réserve de la forêt diminue", node.remaining < float(forest_data.base_amount))

	# --- Renfort en préparation : doit VOYAGER (pending_units), pas rejoindre
	# assigned_units tout de suite — contrairement à un renfort instantané.
	ArmyManager.grant_unit("thrall", 2)
	var assigned_before_reinforce: int = node.assigned_units.size()
	var wood_before_reinforce: float = ResourceManager.get_amount("wood")
	_check("Un renfort peut être mis en préparation sur un gisement PRESENT", node.can_assign() and node.assign_unit("thrall"))
	_check("Le gisement reste PRESENT pendant la préparation du renfort", node.state == ResourceNode.State.PRESENT)
	_check("Le renfort en préparation ne rejoint PAS assigned_units tout de suite", node.assigned_units.size() == assigned_before_reinforce)
	_check("Le renfort en préparation est annulable (panier, pas encore parti)", node.unassign_pending(0))
	_check("L'annulation restitue le Thrall immédiatement", int(ArmyManager.army.get("thrall", 0)) >= 1)

	# Re-prépare le renfort pour de bon, cette fois jusqu'au bout.
	node.assign_unit("thrall")
	node.begin_travel_out()
	_check("Le renfort en trajet ne change pas assigned_units", node.assigned_units.size() == assigned_before_reinforce)
	await get_tree().create_timer(0.6).timeout
	_check("BUG CORRIGÉ : l'unité déjà présente continue de produire pendant qu'un renfort voyage", ResourceManager.get_amount("wood") > wood_before_reinforce)
	_check("Impossible d'ajouter un second renfort tant que le premier voyage (panier scellé)", not node.can_assign())
	node.on_arrived_outbound()
	_check("Le renfort arrivé rejoint enfin assigned_units", node.assigned_units.size() == assigned_before_reinforce + 1)

	# --- Rappel partiel : seules les unités SÉLECTIONNÉES quittent
	# assigned_units, immédiatement (pas à l'arrivée) — les autres continuent
	# de produire pendant tout le trajet retour.
	var present_before_recall: int = node.assigned_units.size()
	_check("Au moins 2 unités présentes avant le test de rappel partiel", present_before_recall >= 2)
	_check("Sélection invalide (vide) refusée", not node.can_recall_selection([]))
	_check("Sélection invalide (hors bornes) refusée", not node.can_recall_selection([99]))
	_check("Sélection invalide (doublon) refusée", not node.can_recall_selection([0, 0]))
	var wood_before_partial_recall: float = ResourceManager.get_amount("wood")
	_check("Rappel partiel (1 unité) accepté", node.recall_selected([0]))
	_check("L'unité rappelée quitte assigned_units immédiatement", node.assigned_units.size() == present_before_recall - 1)
	_check("Le rappel partiel passe en TRAVELING_BACK", node.state == ResourceNode.State.TRAVELING_BACK)
	_check("Impossible de lancer un second rappel pendant que le premier est en cours", not node.can_recall())
	await get_tree().create_timer(0.6).timeout
	_check("Les unités restantes continuent de produire pendant le trajet retour", ResourceManager.get_amount("wood") > wood_before_partial_recall)
	var army_before_return: int = int(ArmyManager.army.get("thrall", 0))
	node.on_arrived_home()
	_check("Le retour à l'Empire ne rend QUE l'unité rappelée", int(ArmyManager.army.get("thrall", 0)) == army_before_return + 1)
	_check("Le gisement redevient PRESENT (il reste des unités)", node.state == ResourceNode.State.PRESENT)
	_check("assigned_units est vidé de pending_units après le retour", node.pending_units.is_empty())

	# --- Rappel complet (tout le monde) : IDLE ensuite.
	var all_indices: Array = range(node.assigned_units.size())
	node.recall_selected(all_indices)
	node.on_arrived_home()
	_check("Un rappel complet repasse le gisement en IDLE", node.state == ResourceNode.State.IDLE)

	# --- Phase B : arbre technologique ---
	# Plafonds relevés directement pour le test : blood_orc/blood_elf restent
	# nécessaires plus bas pour l'évolution de serviteurs (mécanique séparée,
	# voir Building.evolve_servant), pas pour le coût des technologies
	# elle-même — toutes exprimées en "tech_point" (voir ResourceManager,
	# TechData.cost) depuis le passage à un coût unifié 1 à 10.
	ResourceManager.caps["blood"] = 100000
	ResourceManager.caps["blood_orc"] = 1000
	ResourceManager.caps["blood_elf"] = 1000
	ResourceManager.grant("blood", 2000.0)
	ResourceManager.grant("tech_point", 50.0)
	# Arbre technologique refondu de fond en comble (voir data/techs/*.tres) :
	# fourni intégralement par le joueur (positions, prérequis) — remplace
	# l'ancien arbre organique. Racine de la branche "production/croissance" :
	# Trésorerie Souterraine (Coffre-Fort Osseux), qui n'a plus aucun
	# prérequis (c'est elle qui bloquait tout auparavant, en amont de Rites
	# de Sang).
	_check("Peut rechercher Trésorerie Souterraine", TechManager.can_research("tresorerie_souterraine"))
	_check("Recherche de Trésorerie Souterraine réussie", TechManager.research("tresorerie_souterraine"))
	_check("Trésorerie Souterraine marquée recherchée", TechManager.is_researched("tresorerie_souterraine"))
	_check("Recherche de Jardin Éternel réussie", TechManager.research("jardin_eternel"))
	_check("Recherche de Sylve Bénie réussie", TechManager.research("sylve_benie"))
	ResourceManager.grant("blood_orc", 10.0)
	ResourceManager.grant("blood", 2000.0)
	# Rites de Sang exige désormais Jardin Éternel OU Sylve Bénie (groupe
	# d'alternatives, voir data/techs/rites_de_sang.tres) — l'une des deux
	# ailes de la branche production suffit avant l'Autel du Sang.
	_check("Recherche de Rites de Sang réussie", TechManager.research("rites_de_sang"))
	var altar_unlocked: bool = false
	for bd: BuildingData in GameData.buildable_buildings(1):
		if bd.id == "blood_altar":
			altar_unlocked = true
	_check("Autel du Sang débloqué après Rites de Sang", altar_unlocked)
	_check("Recherche de Menuiserie réussie", TechManager.research("menuiserie"))
	# Sang Éternel dépend de Menuiserie (pas Rites de Sang directement, voir
	# data/techs/sang_eternel.tres).
	_check("Multiplicateur de production = 1 sans Sang Éternel", TechManager.production_multiplier() == 1.0)
	_check("Recherche de Sang Éternel réussie", TechManager.research("sang_eternel"))
	_check("Multiplicateur de production > 1 après Sang Éternel", TechManager.production_multiplier() > 1.0)
	_check("Recherche de Communion Sylvestre réussie", TechManager.research("communion_sylvestre"))
	# Travail de l'Outil dépend désormais de tech_iron_extraction (voir
	# data/techs/travail_de_loutil.tres), recherchée bien plus bas — sa
	# recherche et les vérifications de gather_multiplier associées sont
	# donc déplacées après cette technologie (voir plus bas).

	# --- Phase C : nouveaux passifs (dégâts de troupe) + branche militaire ---
	ResourceManager.grant("blood_orc", 20.0)
	ResourceManager.grant("blood", 5000.0)
	_check("Recherche de Discipline Martiale réussie", TechManager.research("discipline_martiale"))
	var arena_unlocked: bool = false
	for bd2: BuildingData in GameData.buildable_buildings(1):
		if bd2.id == "thrall_arena":
			arena_unlocked = true
	_check("Arène des Thralls débloquée après Discipline Martiale", arena_unlocked)

	# --- Case dédiée de l'arbre technologique pour l'Antre des Lamentations
	# (voir data/techs/rites_de_lamentation.tres) : dépend directement de
	# Discipline Martiale dans ce nouvel arbre (branche militaire).
	var antre_data: BuildingData = GameData.get_building("antre_des_lamentations")
	_check("L'Antre des Lamentations exige Rites de Lamentation", antre_data.unlock_tech == "rites_de_lamentation")
	_check("Rites de Lamentation non recherchée : Antre pas encore débloqué", not GameData.buildable_buildings(1).any(func(bd5: BuildingData) -> bool: return bd5.id == "antre_des_lamentations"))
	_check("Recherche de Rites de Lamentation réussie", TechManager.research("rites_de_lamentation"))
	_check("Antre des Lamentations débloqué après Rites de Lamentation", GameData.buildable_buildings(1).any(func(bd6: BuildingData) -> bool: return bd6.id == "antre_des_lamentations"))
	_check("Banshee entraînable après Rites, avant Fureur Orc", not TechManager.is_researched("fureur_orc") and GameData.trainable_units(1, "antre_des_lamentations").any(func(unit: UnitData) -> bool: return unit.id == "banshee"))
	# Sang de Guerre dépend de Rites de Lamentation (pas Discipline Martiale
	# directement, voir data/techs/sang_de_guerre.tres) — recherchée ici,
	# une fois ce prérequis satisfait.
	_check("Recherche de Sang de Guerre réussie", TechManager.research("sang_de_guerre"))

	_check("Recherche de Forge d'Airain réussie", TechManager.research("forge_dairain"))
	# Fureur Orc dépend de Forge d'Airain (pas Rites de Lamentation
	# directement, voir data/techs/fureur_orc.tres).
	_check("Multiplicateur de dégâts de troupe = 1 sans Fureur Orc", TechManager.troop_damage_multiplier() == 1.0)
	_check("Recherche de Fureur Orc réussie", TechManager.research("fureur_orc"))
	_check("Multiplicateur de dégâts de troupe > 1 après Fureur Orc", TechManager.troop_damage_multiplier() > 1.0)

	# --- Case dédiée de l'arbre technologique pour la Fosse aux Loups (voir
	# data/techs/meute_de_guerre.tres) : sa recherche est différée après la
	# section Cuivre/Fer/Taille de Pierre plus bas (voir "Meute de Guerre
	# exige maintenant Taille de Pierre EN PLUS de Forge d'Airain" un peu
	# plus loin dans ce fichier) — Fosse aux Loups a besoin de Planche ET
	# Brique pour être bâtie (voir fosse_aux_loups.tres), donc sa technologie
	# ne peut plus se débloquer avant que Scierie/Briqueterie le soient
	# elles-mêmes (softlock corrigé : Meute de Guerre dépendait auparavant
	# UNIQUEMENT de la branche militaire, indépendante de Taille de Pierre).
	var fosse_data: BuildingData = GameData.get_building("fosse_aux_loups")
	_check("La Fosse aux Loups exige Meute de Guerre", fosse_data.unlock_tech == "meute_de_guerre")
	_check("Meute de Guerre non recherchée : Fosse aux Loups pas encore débloquée", not GameData.buildable_buildings(1).any(func(bd3: BuildingData) -> bool: return bd3.id == "fosse_aux_loups"))

	# --- Évolution réservée à l'Arène des Thralls (Sang d'Orc). ---
	# Depuis le découplage de l'évolution de l'assignation (demandé : "le
	# bouton évoluer doit automatiquement utiliser un thrall de libre sans
	# avoir besoin de le mettre dans le bâtiment"), evolve_servant() consomme
	# un Thrall LIBRE de ArmyManager.army, jamais un serviteur assigné à l'Arène
	# précisément — d'où ce grant_unit direct plutôt qu'un assign_unit. Depuis
	# le délai ajouté (demandé : "comme la production d'unités"), la
	# conversion passe désormais par train_queue au lieu d'octroyer l'unité
	# tout de suite — on force donc sa tête à expirer pour vérifier l'octroi
	# final sans attendre son vrai temps d'entraînement.
	ResourceManager.grant("blood_orc", 10.0)
	ArmyManager.grant_unit("thrall", 1)
	var ritual_arena := Building.new()
	add_child(ritual_arena)
	ritual_arena.setup(GameData.get_building("thrall_arena"), 1, Vector2i(8, 8), 0.0)
	_check("Le Puits de Sang ne peut plus créer de Thrall Ascendant", not well.can_evolve_servant("growth"))
	_check("Un Thrall libre est évoluable dans l'Arène", ritual_arena.can_evolve_servant("war"))
	_check("Évolution du serviteur réussie (mise en file)", ritual_arena.evolve_servant("war"))
	_check("Le Thrall Ascendant est en file, pas encore octroyé", ritual_arena.train_queue.size() == 1 and String(ritual_arena.train_queue[0].get("unit_id", "")) == "thrall_ascendant" and int(ArmyManager.army.get("thrall_ascendant", 0)) == 0)
	ritual_arena.train_queue[0]["time_left"] = 0.0
	ritual_arena._tick_train_queue(0.0)
	_check("La conversion a produit 1 Thrall Ascendant libre une fois la file écoulée", int(ArmyManager.army.get("thrall_ascendant", 0)) == 1)
	ResourceManager.grant("blood", 2000.0)
	ResourceManager.grant("blood_elf", 10.0)
	_check("Bonus d'évolution 'growth' actif après Communion Sylvestre", TechManager.evolution_bonus_multiplier("growth") > 0.0)

	SaveManager.save_game(grid)
	_check("Fichier de sauvegarde créé", SaveManager.has_save())
	var loaded: Dictionary = SaveManager.load_game()
	_check("Sauvegarde relue contient des bâtiments", loaded.get("buildings", []).size() > 0)
	var well_entry: Dictionary = {}
	for entry: Dictionary in loaded.get("buildings", []):
		if String(entry.get("id", "")) == "blood_well":
			well_entry = entry
	_check("La sauvegarde inclut les serviteurs assignés", (well_entry.get("assigned_units", []) as Array).size() == 1)
	# Le Thrall Ascendant n'est plus rattaché à un bâtiment précis (voir Phase
	# B ci-dessus) : c'est l'armée du joueur, pas l'entrée du Puits de Sang,
	# qui doit le retenir après une sauvegarde/relecture.
	var loaded_army: Dictionary = loaded.get("army", {}).get("army", {})
	_check("La sauvegarde inclut le Thrall Ascendant obtenu par évolution", int(loaded_army.get("thrall_ascendant", 0)) == 1)
	var loaded_techs: Array = loaded.get("tech", {}).get("researched", [])
	_check("La sauvegarde inclut les technologies recherchées", loaded_techs.has("tresorerie_souterraine") and loaded_techs.has("rites_de_sang"))

	# --- Phase D : logement, serviteurs de départ, Humeur, accélération de construction ---
	var housing_before_extra_crypt: int = ArmyManager.housing_cap
	var extra_crypt := Building.new()
	add_child(extra_crypt)
	extra_crypt.setup(crypt_data, 1, Vector2i(9, 9), 0.0)
	_check("Une Crypte des Thralls supplémentaire augmente le Logement", ArmyManager.housing_cap > housing_before_extra_crypt)

	ArmyManager.reset()
	ArmyManager.grant_unit("thrall", 2)
	_check("Une nouvelle partie octroie 2 serviteurs de départ", int(ArmyManager.army.get("thrall", 0)) == 2)
	_check("Le Trône seul loge au moins 2 serviteurs sans pénalité", ArmyManager.housing_cap >= 2 and ArmyManager.mood >= 0.99)

	# --- File d'entraînement PROPRE à chaque bâtiment (voir Building.
	# train_queue) : bug corrigé — une seule file de ArmyManager.MAX_QUEUE
	# emplacements était jusqu'ici PARTAGÉE par tous les bâtiments
	# d'entraînement du jeu (remplir la file de l'un bloquait tous les
	# autres, et une seule tête de file avançait à la fois quel que soit le
	# bâtiment d'origine).
	ResourceManager.grant("blood", 1000.0)
	ResourceManager.grant("bone_dust", 1000.0)
	for i in range(ArmyManager.MAX_QUEUE):
		_check("Remplissage de la file de la Crypte (%d/%d)" % [i + 1, ArmyManager.MAX_QUEUE], crypt.queue_train(thrall_data))
	_check("La file de la Crypte est pleine", crypt.train_queue.size() == ArmyManager.MAX_QUEUE)
	_check("...et refuse une exhumation de plus", not crypt.can_queue_train(thrall_data))
	_check("...mais la file d'une AUTRE Crypte reste libre malgré tout", extra_crypt.queue_train(thrall_data))
	_check("La file pleine de la première Crypte n'a pas bougé", extra_crypt.train_queue.size() == 1 and crypt.train_queue.size() == ArmyManager.MAX_QUEUE)
	while not crypt.train_queue.is_empty():
		crypt.cancel_queued(0)
	while not extra_crypt.train_queue.is_empty():
		extra_crypt.cancel_queued(0)

	for i in range(ArmyManager.housing_cap + 20):
		ArmyManager.grant_unit("thrall", 1)
	_check("La Population peut dépasser le Logement (plafond souple)", ArmyManager.housing_used() > ArmyManager.housing_cap)
	_check("L'entraînement reste possible malgré la surpopulation", extra_crypt.can_queue_train(thrall_data))
	await get_tree().create_timer(2.2).timeout
	_check("L'Humeur diminue en cas de surpopulation", ArmyManager.mood < 1.0)
	# Surpopulation extrême ici (housing_cap + 20 serviteurs) : la cible
	# d'Humeur est proche de 0 (voir ArmyManager._target_mood), mais mood n'y
	# converge qu'à MOOD_STEP_PER_SEC (0.05) par seconde — attendre assez
	# longtemps pour être certain d'être passé sous le palier des 50% (voir
	# MOOD_THRESHOLD_LOW), sans quoi le multiplicateur par palier resterait à
	# 1.0 malgré une Humeur déjà entamée.
	await get_tree().create_timer(9.0).timeout
	_check("L'Humeur passe sous le palier des 50% avec une surpopulation prolongée", ArmyManager.mood < ArmyManager.MOOD_THRESHOLD_LOW)
	_check("Le multiplicateur d'Humeur pénalise le rendement (palier bas)", ArmyManager.mood_multiplier() == ArmyManager.MOOD_MULT_LOW)

	var arena_data: BuildingData = GameData.get_building("thrall_arena")
	var arena := Building.new()
	add_child(arena)
	arena.setup(arena_data, 1, Vector2i(9, 12))
	_check("Un nouveau bâtiment démarre en construction", arena.is_building)
	_check("Un serviteur peut être assigné pendant la construction", arena.can_assign_slot())
	_check("Assignation pendant la construction réussie", arena.assign_unit("thrall"))
	var time_before_speedup: float = arena.time_left
	await get_tree().create_timer(1.0).timeout
	var elapsed: float = time_before_speedup - arena.time_left
	_check("Un serviteur assigné accélère la construction (>1s de progression pour 1s réelle)", elapsed > 1.05)

	var biome_grid := BuildGrid.new()
	add_child(biome_grid)
	_check("Sans biome_texture_fn, le rendu reste celui par défaut", not biome_grid.biome_texture_fn.is_valid())
	var placeholder_tex := PlaceholderTexture2D.new()
	biome_grid.biome_texture_fn = func(_cell: Vector2i) -> Texture2D: return placeholder_tex
	_check("biome_texture_fn peut être branché et appelé par cellule", biome_grid.biome_texture_fn.is_valid() and biome_grid.biome_texture_fn.call(Vector2i(0, 0)) == placeholder_tex)

	var test_grid := BuildGrid.new()
	add_child(test_grid)
	_check("Grille par défaut 12x12", test_grid.grid_w == 12 and test_grid.grid_h == 12)
	test_grid.resize(24, 24)
	_check("Grille agrandie à 24x24", test_grid.grid_w == 24 and test_grid.grid_h == 24)
	test_grid.resize(10, 10)
	_check("La grille ne rétrécit jamais", test_grid.grid_w == 24 and test_grid.grid_h == 24)
	_check("Trône Nv.1 -> grille 14", throne_data.grid_size_for_level(1) == 14)
	_check("Trône Nv.2 -> grille 20 (croît avec le niveau)", throne_data.grid_size_for_level(2) == 20)
	_check("Trône Nv.4 -> grille 36", throne_data.grid_size_for_level(4) == 36)
	_check("Trône a 4 niveaux", throne_data.max_level() == 4)
	_check("Trône Nv.1 -> aucune techno requise", throne_data.required_tech_for_level(1) == "")
	_check("Trône Nv.1 -> aucune ère requise", throne_data.required_age_for_level(1) == -1)
	_check("Trône Nv.2 -> Âge de l'Outil requis", throne_data.required_age_for_level(2) == 1)
	_check("Trône Nv.4 -> Âge du Fer requis", throne_data.required_age_for_level(4) == 3)

	# --- Image du Trône par niveau (voir BuildingData.level_sprite_paths,
	# Building._build_sprite_visual) : une image dédiée par niveau (1 à 4,
	# le Trône n'en a plus que 4) — et un bâtiment SANS level_sprite_paths
	# (n'importe quel autre) replie toujours sur son sprite_path unique, peu
	# importe le niveau demandé.
	_check("Trône Nv.1 -> thronelv1.png", throne_data.sprite_path_for_level(1) == "res://assets/images/buildings/thronelv1.png")
	_check("Trône Nv.4 -> thronelv4.png", throne_data.sprite_path_for_level(4) == "res://assets/images/buildings/thronelv4.png")
	# crypt_of_thralls a depuis reçu ses propres images par niveau (voir plus
	# bas) : guild sert désormais de témoin pour un bâtiment SANS
	# level_sprite_paths (un seul niveau, aucune image dédiée fournie).
	var guild_sprite_data: BuildingData = GameData.get_building("guild")
	_check("Bâtiment sans level_sprite_paths -> toujours sprite_path, quel que soit le niveau", guild_sprite_data.sprite_path_for_level(3) == guild_sprite_data.sprite_path)

	# --- Images par niveau des bâtiments (voir BuildingData.level_sprite_paths) :
	# vérifie qu'une image dédiée existe pour chaque niveau réellement
	# atteignable (le repli sur la dernière image disponible au-delà, voir
	# BuildingData._idx, est déjà couvert ailleurs par grid_size_for_level/
	# required_tech_for_level — même mécanisme).
	_check("Crypte des Thralls Nv.3 -> image dédiée", crypt_data.sprite_path_for_level(3) == "res://assets/images/buildings/crypt_of_thrallslv3.png")
	var ossuary_sprite_data: BuildingData = GameData.get_building("ossuary")
	_check("Ossuaire Nv.3 -> image dédiée", ossuary_sprite_data.sprite_path_for_level(3) == "res://assets/images/buildings/ossuarylv3.png")

	var troop := WorldTroop.new()
	add_child(troop)
	troop.setup(PackedVector2Array([Vector2(0, 0), Vector2(1000, 0)]), 0.0)
	_check("Une troupe démarre à sa position de départ", troop.position.distance_to(Vector2(0, 0)) < 0.01)
	troop._process(1.0)
	_check("La troupe avance vers sa cible avec le temps", troop.position.x > 0.0 and troop.position.x < 1000.0)
	_check("Pas encore arrivée à mi-chemin", troop.progress < 1.0)
	troop._process(50.0) # largement plus que 1000/WorldTroop.SPEED, quelle que soit la vitesse réglée
	_check("La troupe atteint sa cible (progress à 1.0)", troop.progress >= 1.0 and troop.position.distance_to(Vector2(1000, 0)) < 0.01)
	var resumed := WorldTroop.new()
	add_child(resumed)
	resumed.setup(PackedVector2Array([Vector2(0, 0), Vector2(1000, 0)]), 0.5)
	_check("Une troupe restaurée reprend à la progression sauvegardée", resumed.position.distance_to(Vector2(500, 0)) < 0.01)
	# Chemin en plusieurs segments (contournement d'eau, voir
	# world_map_controller._compute_path) : la distance totale doit être la
	# somme des segments, pas la ligne droite départ->arrivée, et la troupe
	# doit suivre le coude au milieu plutôt que le couper.
	var bent := WorldTroop.new()
	add_child(bent)
	bent.setup(PackedVector2Array([Vector2(0, 0), Vector2(0, 300), Vector2(600, 300)]), 0.0)
	_check("Chemin en coude : distance totale = somme des segments", absf(bent.total_distance - 900.0) < 0.01)
	bent.progress = 300.0 / 900.0
	_check("Chemin en coude : mi-parcours du 1er segment suit le coude, ne coupe pas", bent._position_at_progress(bent.progress).distance_to(Vector2(0, 300)) < 0.01)

	# --- Assaut de village : ArmyManager.deploy_unit/return_deployed_unit et
	# le combat en temps réel de VillageMarker (voir world_map_controller.gd,
	# qui a remplacé l'ancien battle.tscn par un assaut joué sur place).
	ArmyManager.grant_unit("thrall", 5)
	var army_before_deploy: int = int(ArmyManager.army.get("thrall", 0))
	var housing_before_deploy: int = ArmyManager.housing_used()
	ArmyManager.deploy_unit("thrall", 3)
	_check("deploy_unit retire du stock disponible", int(ArmyManager.army.get("thrall", 0)) == army_before_deploy - 3)
	_check("deploy_unit compte toujours en Population (housing_used inchangé)", ArmyManager.housing_used() == housing_before_deploy)
	ArmyManager.return_deployed_unit("thrall", 3)
	_check("return_deployed_unit restitue le stock disponible", int(ArmyManager.army.get("thrall", 0)) == army_before_deploy)

	var village := VillageMarker.new()
	add_child(village)
	village.setup("Testville", Color(0.5, 0.4, 0.3), "V", Vector2i(2, 2), "human", ["blood"], 1)
	_check("Un campement fraîchement généré n'est pas encore reconnu", not village.scouted)
	village.begin_assault({"thrall": 3})
	_check("Un assaut composé passe le village en TRAVELING_OUT", village.state == VillageMarker.State.TRAVELING_OUT)
	_check("Toujours pas reconnu tant que la troupe n'est pas arrivée", not village.scouted)
	village.on_arrived_outbound()
	_check("L'arrivée de la troupe engage le combat (IN_COMBAT)", village.state == VillageMarker.State.IN_COMBAT)
	_check("L'arrivée de la troupe révèle le campement (scouted)", village.scouted)
	village.resolve_battle({"victory": true, "loss_fraction": 0.0, "effective_ratio": 0.9})
	_check("Le camp à 0 PV résout une victoire", village.state == VillageMarker.State.TRAVELING_BACK and village.last_outcome == "victory")
	village.on_arrived_home()
	_check("Le retour à l'Empire remet le village à IDLE", village.state == VillageMarker.State.IDLE)

	# --- Barre de vie de la troupe fractionnée en bloc de PV par unité
	# (roster) : dégâts séquentiels avec débordement sur le bloc suivant,
	# perte DÉFINITIVE de l'unité dont le bloc est vidé (retirée de
	# deployed_army sans être remboursée à army, donc de la Population),
	# sans pour autant faire perdre le combat si le reste de la troupe tient
	# encore (voir VillageMarker.roster/_apply_damage_to_troop/_lose_unit).
	ArmyManager.grant_unit("thrall", 3)
	var army_before_roster_test: int = int(ArmyManager.army.get("thrall", 0))
	var total_before_roster_test: int = ArmyManager.total_army_count()
	ArmyManager.deploy_unit("thrall", 3)
	var village2 := VillageMarker.new()
	add_child(village2)
	# blood_id "blood_orc" plutôt que "blood" : évite le butin de Thralls
	# gratuits accordé par _resolve_victory quand blood_id == "blood" (loot
	# hors-sujet pour ce test, qui ne porte que sur le roster/la Population).
	village2.setup("Testville2", Color(0.5, 0.4, 0.3), "V", Vector2i(2, 2), "orc", ["blood_orc"], 1)
	village2.begin_assault({"thrall": 3})
	_check("begin_assault construit une entrée de roster par unité envoyée", village2.roster.size() == 3)
	_check("Chaque entrée du roster part à pleins PV (3x60)", absf(village2.troop_hp - 180.0) < 0.01 and absf(village2.troop_max_hp - 180.0) < 0.01)
	village2.on_arrived_outbound()
	village2._apply_damage_to_troop(70.0) # 60 PV pour vider le 1er bloc + 10 de surplus sur le 2e
	_check("Le surplus de dégâts d'un bloc vidé rejaillit sur le suivant", absf(village2.troop_hp - 110.0) < 0.01)
	_check("L'unité dont le bloc est vidé est retirée de la Population pour de bon", ArmyManager.total_army_count() == total_before_roster_test - 1)
	_check("...retirée de deployed_army seulement : pas remboursée à army", int(ArmyManager.army.get("thrall", 0)) == army_before_roster_test - 3)
	village2.resolve_battle({"victory": true, "loss_fraction": 0.0, "effective_ratio": 0.9})
	_check("Victoire possible malgré la perte d'une unité en cours de route", village2.state == VillageMarker.State.TRAVELING_BACK and village2.last_outcome == "victory")
	_check("'Unités restantes' ne compte que les 2 survivantes", int(village2.assigned_units.get("thrall", 0)) == 2)
	village2.on_arrived_home()
	_check("Seules les unités survivantes rentrent au stock disponible", int(ArmyManager.army.get("thrall", 0)) == army_before_roster_test - 1)
	_check("La Population reflète la perte définitive, même après le retour", ArmyManager.total_army_count() == total_before_roster_test - 1)

	# --- Défaite totale (barre de vie complète à 0) : la troupe entière a
	# déjà été perdue unité par unité pendant le combat, donc PAS de trajet
	# retour (contrairement à une victoire ou un rappel) et aucun remboursement.
	ArmyManager.grant_unit("thrall", 3)
	var army_before_defeat_test: int = int(ArmyManager.army.get("thrall", 0))
	var total_before_defeat_test: int = ArmyManager.total_army_count()
	ArmyManager.deploy_unit("thrall", 3)
	var village3 := VillageMarker.new()
	add_child(village3)
	village3.setup("Testville3", Color(0.5, 0.4, 0.3), "V", Vector2i(2, 2), "human", ["blood"], 1)
	village3.begin_assault({"thrall": 3})
	village3.on_arrived_outbound()
	village3._apply_damage_to_troop(9999.0)
	_check("Un déluge de dégâts vide toute la troupe", village3.troop_hp <= 0.0)
	village3.resolve_battle({"victory": false, "loss_fraction": 1.0, "effective_ratio": 0.1})
	_check("Défaite totale : toutes les unités de la troupe sont perdues", ArmyManager.total_army_count() == total_before_defeat_test - 3)
	_check("Défaite totale : pas de trajet retour, le village repasse directement à IDLE", village3.state == VillageMarker.State.IDLE)
	_check("Défaite totale : composition et roster entièrement vidés", village3.assigned_units.is_empty() and village3.roster.is_empty())
	_check("Défaite totale : le stock disponible ne récupère rien", int(ArmyManager.army.get("thrall", 0)) == army_before_defeat_test - 3)

	# --- Annulation d'une exhumation en file (bouton "-", voir
	# Building.cancel_queued/Hud._build_queue_slot_row) : rembourse
	# intégralement le coût prélevé par queue_train et retire l'entrée.
	var blood_before_cancel_test: float = ResourceManager.get_amount("blood")
	var bone_before_cancel_test: float = ResourceManager.get_amount("bone_dust")
	_check("Mise en file d'un Thrall pour le test d'annulation", extra_crypt.queue_train(thrall_data))
	var cancel_index: int = extra_crypt.train_queue.size() - 1
	_check("cancel_queued retire l'entrée de la file", extra_crypt.cancel_queued(cancel_index))
	_check("cancel_queued rembourse le Sang dépensé", absf(ResourceManager.get_amount("blood") - blood_before_cancel_test) < 0.01)
	_check("cancel_queued rembourse la Poussière d'Ossements dépensée", absf(ResourceManager.get_amount("bone_dust") - bone_before_cancel_test) < 0.01)
	_check("cancel_queued sur un index invalide échoue proprement", not extra_crypt.cancel_queued(999))

	# --- Ordre de consommation des blocs de vie inversé (de droite à
	# gauche, voir VillageMarker._apply_damage_to_troop) : le DERNIER bloc du
	# roster (le plus à droite affiché, voir troop_hp_blocks) doit encaisser
	# en premier, pas le premier.
	var village4 := VillageMarker.new()
	add_child(village4)
	village4.setup("Testville4", Color(0.5, 0.4, 0.3), "V", Vector2i(2, 2), "orc", ["blood_orc"], 1)
	village4.begin_assault({"thrall": 3})
	village4.on_arrived_outbound()
	village4._apply_damage_to_troop(70.0) # vide le bloc de droite (60) + 10 de surplus sur celui d'avant
	var blocks4: Array = village4.troop_hp_blocks()
	_check("Le bloc le plus à DROITE encaisse en premier", float(blocks4[2]["hp"]) <= 0.0)
	_check("Le surplus rejaillit sur le bloc suivant vers la GAUCHE", absf(float(blocks4[1]["hp"]) - 50.0) < 0.01)
	_check("Le bloc le plus à gauche n'est pas touché tant que les autres tiennent", absf(float(blocks4[0]["hp"]) - 60.0) < 0.01)

	# --- WorldTroop.reverse() (voir world_map_controller._on_recall_pressed,
	# qui l'utilise pour faire rebrousser chemin au drapeau déjà en route au
	# lieu d'en faire apparaître un second) : mêmes points dans l'autre sens,
	# repart de la position déjà atteinte (1 - progress), pas du départ.
	var reversible := WorldTroop.new()
	add_child(reversible)
	reversible.setup(PackedVector2Array([Vector2(0, 0), Vector2(100, 0)]), 0.0)
	reversible.progress = 0.3
	reversible.position = reversible._position_at_progress(0.3)
	var pos_before_reverse: Vector2 = reversible.position
	reversible.reverse()
	_check("reverse() repart de la progression déjà atteinte (1 - progress)", absf(reversible.progress - 0.7) < 0.01)
	_check("reverse() ne téléporte pas le drapeau : même position qu'avant l'appel", reversible.position.distance_to(pos_before_reverse) < 0.01)
	_check("reverse() vise maintenant le point de départ d'origine", reversible.target_position.distance_to(Vector2(0, 0)) < 0.01)

	# --- Ressource manquante en rouge (voir Hud.build_cost_row) : le joueur
	# doit voir précisément QUELLE ressource bloque un achat/une exhumation.
	var affordable_blood: float = ResourceManager.get_amount("blood")
	var cost_row: HBoxContainer = Hud.build_cost_row({"blood": affordable_blood + 100000.0, "bone_dust": 0})
	var blood_cost_lbl: Label = cost_row.get_child(0)
	var bone_cost_lbl: Label = cost_row.get_child(2) # 0=Sang, 1=séparateur " + ", 2=Os
	_check("build_cost_row colore en rouge la ressource manquante", blood_cost_lbl.get_theme_color("font_color").r > 0.8 and blood_cost_lbl.get_theme_color("font_color").g < 0.4)
	_check("build_cost_row NE colore PAS en rouge une ressource suffisante", bone_cost_lbl.get_theme_color("font_color") != blood_cost_lbl.get_theme_color("font_color"))

	# --- Cuivre et Fer (voir tech_copper_extraction/tech_iron_extraction) :
	# dans l'arbre refondu, les deux dépendent en parallèle de Menuiserie
	# (déjà recherchée plus haut) — ni l'un ni l'autre ne se bloquent
	# mutuellement — et Taille de Pierre (tailledepierre) n'exige que L'UN
	# DES DEUX (groupe d'alternatives "X|Y", voir TechData.prerequisites/
	# TechManager.prereqs_met), pas les deux à la fois : rien n'empêche pour
	# autant de rechercher les deux (voir plus bas), juste un seul suffit.
	_check("tech_copper_extraction déjà accessible (ne dépend que de Menuiserie)", TechManager.prereqs_met("tech_copper_extraction"))
	_check("tech_iron_extraction déjà accessible (ne dépend que de Menuiserie, pas de Cuivre)", TechManager.prereqs_met("tech_iron_extraction"))
	var tailledepierre_data: TechData = GameData.get_tech("tailledepierre")
	_check("Taille de Pierre a Cuivre OU Fer comme groupe d'alternatives", tailledepierre_data.prerequisites.has("tech_copper_extraction|tech_iron_extraction"))
	_check("Taille de Pierre pas encore accessible avant l'une de ces deux recherches", not TechManager.prereqs_met("tailledepierre"))

	# Plafonds relevés pour ce test : le coût du Progéniteur Redouté (Mithril,
	# voir plus bas) et les montants de Sang/Os encore nécessaires par
	# ailleurs dépassent les plafonds de stockage par défaut, qu'aucun
	# bâtiment de stockage n'est monté pour élever dans ce test isolé —
	# ResourceManager.grant écrête toujours au plafond courant. Les
	# technologies elles-mêmes ne coûtent plus que du "tech_point" (voir plus
	# bas) : plus besoin d'élever silver_ore/gold_ore ici.
	for capped_id in ["blood", "bone_dust", "mithril"]:
		ResourceManager.caps[capped_id] = 999999

	# Aucun scaffolding requis ici : Menuiserie (seul prérequis commun du
	# Cuivre et du Fer dans l'arbre refondu) a déjà été recherchée plus haut.
	ResourceManager.grant("blood", 10000.0)
	ResourceManager.grant("tech_point", 50.0)
	_check("Recherche de tech_copper_extraction", TechManager.research("tech_copper_extraction"))
	_check("Taille de Pierre devient accessible dès Cuivre SEUL recherché (OU, pas ET)", TechManager.prereqs_met("tailledepierre"))
	# Rien n'empêche de rechercher Fer aussi (voir commentaire plus haut) —
	# vérifié ici plutôt qu'omis, pour couvrir aussi ce cas.
	_check("Recherche de tech_iron_extraction (les deux peuvent être acquis)", TechManager.research("tech_iron_extraction"))
	# Travail de l'Outil dépend de tech_iron_extraction (voir
	# data/techs/travail_de_loutil.tres, voir aussi le commentaire plus haut
	# où sa recherche se faisait auparavant, juste après Menuiserie).
	_check("Multiplicateur de récolte = 1 sans Travail de l'Outil", TechManager.gather_multiplier() == 1.0)
	_check("Recherche de Travail de l'Outil réussie", TechManager.research("travail_de_loutil"))
	_check("Multiplicateur de récolte > 1 après Travail de l'Outil", TechManager.gather_multiplier() > 1.0)
	_check("Recherche de Taille de Pierre réussie", TechManager.research("tailledepierre"))
	_check("Recherche de Métallurgie Précoce réussie", TechManager.research("metallurgie_precoce"))
	# Sidérurgie (Aciérie) recherchée ICI plutôt que plus bas (voir
	# l'ancienne position, section Coffre de l'Avarice) : Meute de Guerre EN A
	# DÉSORMAIS BESOIN indirectement (voir juste en dessous), et
	# tech_silver_ward en a besoin directement (Sanctuaire d'Argent a
	# maintenant besoin de Bloc de Pierre/Lingot d'Acier, donc d'une Aciérie
	# déjà bâtie) — softlock corrigé, voir aussi le commentaire de
	# fosse_aux_loups plus haut.
	_check("Recherche de Sidérurgie réussie", TechManager.research("siderurgie"))
	# Meute de Guerre (Fosse aux Loups) exige maintenant Taille de Pierre EN
	# PLUS de Forge d'Airain (voir data/techs/meute_de_guerre.tres) — les deux
	# prérequis sont satisfaits à ce stade (Forge d'Airain plus haut, Taille
	# de Pierre juste au-dessus).
	_check("Recherche de Meute de Guerre réussie", TechManager.research("meute_de_guerre"))
	_check("Fosse aux Loups débloquée après Meute de Guerre", GameData.buildable_buildings(1).any(func(bd4: BuildingData) -> bool: return bd4.id == "fosse_aux_loups"))
	# Armure de Bronze dépend de Meute de Guerre (pas Forge d'Airain
	# directement, voir data/techs/armure_de_bronze.tres).
	_check("Recherche d'Armure de Bronze réussie", TechManager.research("armure_de_bronze"))

	# --- Gating des gisements par type d'unité/technologie (voir
	# ResourceNodeData.required_tech/allowed_unit_ids, ResourceNode.
	# gathering_block_reason/can_assign_unit_type) : les Thralls ne
	# travaillent QUE forêt/carrière/charbon (+ cuivre/fer une fois les
	# technologies ci-dessus acquises) — jamais l'Argent, réservé au
	# Faucheur d'Argent.
	var forest_node := ResourceNode.new()
	add_child(forest_node)
	forest_node.setup(forest_data)
	_check("Un Thrall peut travailler une Forêt", forest_node.can_assign_unit_type("thrall"))
	_check("Une Forêt n'est jamais verrouillée par une technologie", forest_node.gathering_block_reason() == "")

	var copper_data: ResourceNodeData = GameData.get_resource_node("copper_deposit")
	var copper_node := ResourceNode.new()
	add_child(copper_node)
	copper_node.setup(copper_data)
	_check("Un Thrall peut travailler un gisement de Cuivre (technologie déjà acquise)", copper_node.can_assign_unit_type("thrall"))

	var silver_data: ResourceNodeData = GameData.get_resource_node("silver_deposit")
	var silver_node := ResourceNode.new()
	add_child(silver_node)
	silver_node.setup(silver_data)
	_check("Un gisement d'Argent est verrouillé avant tech_silver_ward", silver_node.gathering_block_reason() != "")
	_check("Un Thrall ne peut PAS travailler un gisement d'Argent", not silver_node.can_assign_unit_type("thrall"))
	ArmyManager.grant_unit("thrall", 1)
	_check("assign_unit refuse un Thrall sur un gisement d'Argent verrouillé", not silver_node.assign_unit("thrall"))
	# Aucun scaffolding requis non plus pour tech_silver_ward : toute la
	# branche militaire dont elle dépend (Discipline Martiale -> Rites de
	# Lamentation -> Forge d'Airain -> Meute de Guerre) a déjà été recherchée
	# plus haut, ainsi que Sidérurgie (exigée EN PLUS depuis le softlock
	# corrigé sur Sanctuaire d'Argent — voir plus haut).
	ResourceManager.grant("blood", 20000.0)
	ResourceManager.grant("bone_dust", 10000.0)
	_check("Recherche de tech_silver_ward", TechManager.research("tech_silver_ward"))
	_check("Un gisement d'Argent se déverrouille après tech_silver_ward", silver_node.gathering_block_reason() == "")
	_check("...mais un Thrall reste incapable de le travailler (réservé au Faucheur d'Argent)", not silver_node.can_assign_unit_type("thrall"))
	_check("Un Faucheur d'Argent, lui, le peut", silver_node.can_assign_unit_type("silver_reaper"))
	_check("Le composeur d'Argent masque les Thralls non autorisés", not WorldMapController.eligible_gather_units(silver_node).has("thrall"))
	silver_node.pending_units.append("silver_reaper")
	_check("Une unité éligible déjà choisie reste affichée même sans stock disponible", WorldMapController.eligible_gather_units(silver_node).has("silver_reaper") and not WorldMapController.eligible_gather_units(silver_node).has("thrall"))
	silver_node.pending_units.clear()

	# --- Invocation ultime : coût en ressource rare (voir UnitData.
	# summon_resource_id/ArmyManager.train_cost) — un Progéniteur Redouté
	# coûte du Mithril EN PLUS du Sang/de la Poussière, jamais à leur place.
	# Coffre de l'Avarice (tech_gold_ward) dépend de la branche production
	# (Sidérurgie, déjà recherchée plus haut — voir le commentaire sur son
	# nouveau point de recherche, softlock corrigé).
	_check("Recherche de tech_gold_ward", TechManager.research("tech_gold_ward"))
	_check("Recherche de tech_mithril_working", TechManager.research("tech_mithril_working"))
	# Le Cercle d'Invocation (voir data/techs/cercle_invocation.tres) exige
	# désormais L'UNE des trois ouvraisons (groupe d'alternatives, pas les
	# trois) — Mithril seul, recherché ci-dessus, suffit déjà — ET, depuis le
	# softlock corrigé (Coffre de l'Avarice/Cercle d'Invocation ont besoin
	# d'Or/Argent pour être bâtis), tech_gold_ward ET tech_silver_ward, toutes
	# deux déjà recherchées plus haut.
	ResourceManager.grant("tech_point", 20.0)
	_check("Cercle d'Invocation pas encore débloqué avant sa propre recherche", not GameData.buildable_buildings(1).any(func(bd7: BuildingData) -> bool: return bd7.id == "summoning_ritual"))
	_check("Recherche de Cercle d'Invocation réussie (Mithril seul suffit)", TechManager.research("cercle_invocation"))
	_check("Cercle d'Invocation débloqué après sa recherche", GameData.buildable_buildings(1).any(func(bd8: BuildingData) -> bool: return bd8.id == "summoning_ritual"))
	var ritual := Building.new()
	add_child(ritual)
	ritual.setup(GameData.get_building("summoning_ritual"), 1, Vector2i(11, 11), 0.0)
	var dread_data: UnitData = GameData.get_unit("dread_progenitor")
	var dread_cost: Dictionary = ArmyManager.train_cost(dread_data)
	_check("Le coût du Progéniteur Redouté inclut le Mithril", int(dread_cost.get("mithril", 0)) == dread_data.summon_resource_amount)
	_check("Le Progéniteur Redouté reste inabordable sans Mithril", not ritual.can_queue_train(dread_data))
	ResourceManager.grant("mithril", float(dread_data.summon_resource_amount))
	_check("Le Progéniteur Redouté devient exhumable une fois le Mithril réuni", ritual.can_queue_train(dread_data))

	# --- Autel du Sacrifice (voir ArmyManager.sacrifice_unit) : rembourse la
	# MOITIÉ du coût d'entraînement et réduit la Population pour de bon (le
	# sacrifié ne revient dans AUCUN autre compteur, contrairement à un
	# rappel).
	var blood_before_sacrifice: float = ResourceManager.get_amount("blood")
	var bone_before_sacrifice: float = ResourceManager.get_amount("bone_dust")
	var thrall_army_before_sacrifice: int = int(ArmyManager.army.get("thrall", 0))
	var total_before_sacrifice: int = ArmyManager.total_army_count()
	_check("Sacrifice d'un Thrall réussi", ArmyManager.sacrifice_unit("thrall", 1))
	_check("Le Thrall sacrifié quitte le stock disponible", int(ArmyManager.army.get("thrall", 0)) == thrall_army_before_sacrifice - 1)
	# minf(..., cap) : le remboursement peut être écrêté par le plafond de
	# stockage actuel (des tests précédents ont pu déjà remplir les
	# réserves) — ResourceManager.grant écrête toujours de la même façon.
	var expected_blood_after_sacrifice: float = minf(blood_before_sacrifice + float(thrall_data.cost_blood / 2), float(ResourceManager.get_cap("blood")))
	var expected_bone_after_sacrifice: float = minf(bone_before_sacrifice + float(thrall_data.cost_bone_dust / 2), float(ResourceManager.get_cap("bone_dust")))
	_check("Le sacrifice rembourse la moitié du Sang de son coût", absf(ResourceManager.get_amount("blood") - expected_blood_after_sacrifice) < 0.01)
	_check("Le sacrifice rembourse la moitié de la Poussière de son coût", absf(ResourceManager.get_amount("bone_dust") - expected_bone_after_sacrifice) < 0.01)
	_check("Le sacrifice réduit la Population pour de bon", ArmyManager.total_army_count() == total_before_sacrifice - 1)
	_check("Une ressource rare coûtant 1 revient à partir de deux unités", not ArmyManager.sacrifice_refund("garde_dairain", 1).has("blood_orc") and int(ArmyManager.sacrifice_refund("garde_dairain", 2).get("blood_orc", 0)) == 1)
	_check("Le lot additionne les coûts avant la division", int(ArmyManager.sacrifice_refund("thrall", 2).get("bone_dust", 0)) == 15)
	_check("Thrall Ascendant : remboursement du Thrall initial et du sang rituel fixe", ArmyManager.sacrifice_cost("thrall_ascendant").get("blood", 0) == thrall_data.cost_blood and int(ArmyManager.sacrifice_refund("thrall_ascendant", 2).get("blood_orc", 0)) == 1)
	_check("Seigneur Thrall : remboursement de toute la chaîne d'évolution", int(ArmyManager.sacrifice_refund("thrall_lord", 1).get("blood_orc", 0)) == 2 and int(ArmyManager.sacrifice_refund("thrall_lord", 1).get("bone_dust", 0)) == 7)
	ArmyManager.grant_unit("garde_dairain", 2)
	var special_before: float = ResourceManager.get_amount("blood_orc")
	var population_before_batch: int = ArmyManager.total_army_count()
	_check("Un lot de deux Gardes d'Airain est sacrifiable", ArmyManager.sacrifice_unit("garde_dairain", 2))
	_check("Le lot retire deux unités et restitue son sang spécial", ArmyManager.total_army_count() == population_before_batch - 2 and is_equal_approx(ResourceManager.get_amount("blood_orc"), minf(special_before + 1.0, ResourceManager.get_cap("blood_orc"))))
	_check("Deux types différents partagent l'arrondi du Sang d'Orc", int(ArmyManager.sacrifice_batch_refund({"garde_dairain": 1, "thrall_ascendant": 1}).get("blood_orc", 0)) == 1)
	var population_before_rejected_batch: int = ArmyManager.total_army_count()
	_check("Lot périmé refusé sans sacrifice partiel", not ArmyManager.sacrifice_batch({"thrall": 1, "garde_dairain": 999}) and ArmyManager.total_army_count() == population_before_rejected_batch)

	# --- Synergies de troupe (voir UnitData.synergy_bonus_*/synergy_penalty_*
	# et VillageMarker.troop_dps/_synergy_multiplier) : un Loup-Garou frappe
	# plus fort entouré de Thralls, moins fort aux côtés d'une Ailenoire.
	var loup_data: UnitData = GameData.get_unit("loup_garou")
	var base_loup_dps: float = float(loup_data.damage) / loup_data.attack_interval
	var village_synergy := VillageMarker.new()
	add_child(village_synergy)
	village_synergy.setup("TestvilleSynergie", Color(0.5, 0.4, 0.3), "V", Vector2i(2, 2), "orc", ["blood_orc"], 1)
	village_synergy.roster = [{"unit_id": "loup_garou", "hp": float(loup_data.hp), "max_hp": float(loup_data.hp)}, {"unit_id": "thrall", "hp": float(thrall_data.hp), "max_hp": float(thrall_data.hp)}]
	# * TimeManager.night_multiplier() des deux côtés (voir plus haut,
	# hour=12.0 = plein jour = -25% désormais, voir troop_dps) : la
	# comparaison ne doit isoler QUE le bonus de synergie, pas se laisser
	# fausser par le débuff diurne qui s'applique de toute façon aux DEUX
	# membres de l'inégalité.
	_check("Synergie positive : Loup-Garou + Thrall frappe plus fort qu'isolé", village_synergy.troop_dps() > (base_loup_dps + (float(thrall_data.damage) / thrall_data.attack_interval)) * TimeManager.night_multiplier())
	var nightwing_data: UnitData = GameData.get_unit("nightwing")
	village_synergy.roster = [{"unit_id": "loup_garou", "hp": float(loup_data.hp), "max_hp": float(loup_data.hp)}, {"unit_id": "nightwing", "hp": float(nightwing_data.hp), "max_hp": float(nightwing_data.hp)}]
	_check("Synergie négative : Loup-Garou + Ailenoire frappe moins fort qu'isolé", village_synergy.troop_dps() < base_loup_dps + (float(nightwing_data.damage) / nightwing_data.attack_interval))

	# --- Mini-jeu de commandement (voir CombatResolver/CombatRoundPool/
	# CombatFlow) : rapport de force, bascule bornée, pertes, manches.
	var cr_cfg: CombatMinigameConfig = CombatResolver.config()
	_check("Config du mini-jeu chargée depuis data/combat (max_swing 0.22, k 8)", is_equal_approx(cr_cfg.max_swing, 0.22) and is_equal_approx(cr_cfg.k, 8.0))
	_check("Nombre de manches : 5 pour le Roi Démon, 3 par défaut", CombatResolver.rounds_for("demon_king") == 5 and CombatResolver.rounds_for("human") == 3)
	_check("Rapport de base à puissance égale = 0.5", is_equal_approx(CombatResolver.base_ratio(100.0, 100.0), 0.5))
	_check("Deux fois plus puissant (n=2) ≈ 80 %", absf(CombatResolver.base_ratio(200.0, 100.0) - 0.8) < 0.001)
	_check("Sans aucune puissance, rapport de base 0", is_equal_approx(CombatResolver.base_ratio(0.0, 50.0), 0.0))
	_check("Bascule nulle sans momentum", is_zero_approx(CombatResolver.swing(0.0)))
	_check("La bascule ne dépasse jamais max_swing, même à momentum extrême", absf(CombatResolver.swing(100000.0)) <= cr_cfg.max_swing + 0.0001 and absf(CombatResolver.swing(-100000.0)) <= cr_cfg.max_swing + 0.0001)
	_check("Rapport effectif borné à [0.02, 0.98]", is_equal_approx(CombatResolver.effective_ratio(0.0, -100000.0), 0.02) and is_equal_approx(CombatResolver.effective_ratio(1.0, 100000.0), 0.98))
	_check("Un écart écrasant (base 0.02) ne peut pas être renversé au-delà de 0.02 + max_swing", CombatResolver.effective_ratio(0.02, 100000.0) <= 0.02 + cr_cfg.max_swing + 0.0001)
	var cr_rng := RandomNumberGenerator.new()
	cr_rng.seed = 12345
	var cr_in_range := true
	for i in range(300):
		if absf(CombatResolver.tactic_momentum(0.0, 0, cr_rng)) > cr_cfg.noise_cautious + 0.0001 or absf(CombatResolver.tactic_momentum(0.0, 2, cr_rng)) > cr_cfg.noise_bold + 0.0001:
			cr_in_range = false
	_check("Le bruit du momentum reste dans l'amplitude de son niveau de risque", cr_in_range)
	_check("Un score tactique de 1 donne un momentum ≈ tactic_scale", absf(CombatResolver.tactic_momentum(1.0, 0, cr_rng) - cr_cfg.tactic_scale) <= cr_cfg.noise_cautious + 0.0001)
	_check("Avantage tactique centré (0.5) à momentum nul", is_equal_approx(CombatResolver.tactical_advantage(0.0), 0.5))
	_check("Avantage tactique : proche de 1 quand le momentum est très favorable, proche de 0 s'il est très défavorable", CombatResolver.tactical_advantage(1000.0) > 0.95 and CombatResolver.tactical_advantage(-1000.0) < 0.05)
	# --- CombatResolver.make_result : "roll" (bug corrigé, signalé, capture à
	# l'appui : "le curseur était dans le vert, pourtant j'ai perdu" — voir
	# CombatMinigame.AdvantageBar, qui matérialise désormais ce tirage).
	var cr_seeded_rng := RandomNumberGenerator.new()
	cr_seeded_rng.seed = 7
	var cr_mr: Dictionary = CombatResolver.make_result(0.5, 0.0, false, cr_seeded_rng)
	_check("make_result expose le tirage au sort ('roll', dans [0, 1[)", cr_mr.has("roll") and float(cr_mr["roll"]) >= 0.0 and float(cr_mr["roll"]) < 1.0)
	_check("make_result : victory est bien cohérent avec roll < effective_ratio", bool(cr_mr["victory"]) == (float(cr_mr["roll"]) < float(cr_mr["effective_ratio"])))
	# --- AdvantageBar : la frontière ET le repère de tirage utilisent la même
	# transformation (_x_for), qui place toujours un tirage GAGNANT (roll <
	# ratio) du côté VERT (droite de la frontière) et un tirage PERDANT de
	# l'autre côté — sans quoi le repère contredirait visuellement l'issue.
	var cr_adv_bar := CombatMinigame.AdvantageBar.new()
	cr_adv_bar.size = Vector2(300, 26)
	cr_adv_bar.ratio = 0.79
	var cr_split: float = cr_adv_bar._x_for(cr_adv_bar.ratio)
	var cr_win_roll_x: float = cr_adv_bar._x_for(0.3) # 0.3 < 0.79 : victoire
	var cr_lose_roll_x: float = cr_adv_bar._x_for(0.9) # 0.9 >= 0.79 : défaite
	_check("AdvantageBar : un tirage GAGNANT se place du côté VERT (à gauche de la frontière)", cr_win_roll_x < cr_split)
	_check("AdvantageBar : un tirage PERDANT se place du côté ROUGE (à droite de la frontière)", cr_lose_roll_x > cr_split)
	_check("AdvantageBar : la largeur verte vaut exactement ratio (79 % de la barre)", is_equal_approx(cr_split / cr_adv_bar.size.x, 0.79))
	cr_adv_bar.queue_free()
	var bm_map := BattleMap.new()
	add_child(bm_map)
	bm_map.setup([], [], Color(1, 1, 1), "", "", "human")
	bm_map.set_terrain("marsh")
	bm_map.move_player("retreat", 0.05)
	await get_tree().create_timer(0.15).timeout
	_check("Se replier fait glisser le décor vers la droite (scene_pan > 0)", bm_map.scene_pan > 0.05)
	_check("Se replier fait avancer la troupe ennemie vers le joueur (enemy_offset.x < 0)", bm_map.enemy_offset.x < -0.05)
	bm_map.reset_player(0.05)
	await get_tree().create_timer(0.15).timeout
	_check("reset_player remet le décor et la troupe ennemie à leur place", is_zero_approx(bm_map.scene_pan) and bm_map.enemy_offset.is_zero_approx())
	bm_map.size = Vector2(900, 340)
	bm_map.setup([{"name": "Thrall", "share": 1.0, "count": 6, "tags": ["melee"]}], CombatTactics.enemy_profile("human")["groups"], Color.WHITE)
	bm_map.play_scenario_intro("volley")
	_check("La volée crée des flèches depuis le groupe de tireurs vers le joueur", bm_map._scenario_shots.size() == 14 and String(bm_map._scenario_shots[0]["kind"]) == "arrow" and (bm_map._scenario_shots[0]["start"] as Vector2).x > (bm_map._scenario_shots[0]["target"] as Vector2).x)
	bm_map.play_scenario_intro("sorcery")
	_check("Un nouveau récit remplace la volée par des projectiles magiques", bm_map._scenario_shots.size() == 5 and String(bm_map._scenario_shots[0]["kind"]) == "arcane")
	bm_map.stop_scenario_intro()
	_check("Les effets narratifs cessent dès le choix du joueur", bm_map._scenario_shots.is_empty() and bm_map._scenario_id == "")
	bm_map.queue_free()
	var combat_ui: CombatMinigame = CombatMinigame.open(self, {"kind": "assault", "race": "human", "units": {"thrall": 2}, "pause_tree": false, "title": "Camp de test"})
	await get_tree().process_frame
	var combat_screen: Control = combat_ui.get_node("BattleScreen")
	var combat_image: TextureRect = combat_screen.get_node("Background")
	var combat_content: MarginContainer = combat_screen.get_node("Content")
	_check("Le combat utilise sa scène dédiée et le fond bordeau.png", combat_ui.scene_file_path == "res://scenes/combat_minigame.tscn" and combat_image.texture.resource_path.ends_with("bordeau.png"))
	_check("Le combat occupe tout l'écran sans réduction du cadre", combat_screen.size.is_equal_approx(get_viewport().get_visible_rect().size) and combat_content.size.x * combat_content.scale.x <= combat_screen.size.x + 1.0 and combat_content.size.y * combat_content.scale.y <= combat_screen.size.y + 1.0)
	_check("Les commandes restent visibles au bas de la scène", combat_ui._stage_actions.global_position.y + combat_ui._stage_actions.size.y * combat_content.scale.y <= combat_screen.size.y + 1.0)
	_check("Le combat ne contient aucune zone défilante", combat_ui.find_children("*", "ScrollContainer", true, false).is_empty())
	combat_ui.queue_free()
	var progress_list := VBoxContainer.new()
	add_child(progress_list)
	var progress_rows: Dictionary = {}
	Hud.sync_progress_rows(progress_list, progress_rows, [{"cell": Vector2i(4, 8), "village": "Camp de test", "race": "human", "level": 9, "progress": 0.5}])
	var progress_row: HBoxContainer = progress_rows[Vector2i(4, 8)]["row"]
	var progress_content: VBoxContainer = progress_row.get_child(1)
	_check("La notification d'assaut affiche un portrait avant le nom et la barre, sans révéler le niveau", progress_row.get_child(0) is PanelContainer and (progress_row.get_child(0) as PanelContainer).get_child(0) is TextureRect and (progress_content.get_child(0) as Label).text == "Camp de test" and progress_content.get_child(1) is ProgressBar)
	progress_list.queue_free()
	_check("Victoire : pertes plus faibles quand le rapport effectif est écrasant", CombatResolver.loss_fraction(0.9, true) < CombatResolver.loss_fraction(0.55, true))
	_check("Défaite : pertes plus lourdes quand le rapport effectif est mauvais", CombatResolver.loss_fraction(0.1, false) > CombatResolver.loss_fraction(0.7, false))
	_check("Pertes dans les bornes de la config", CombatResolver.loss_fraction(0.5, true) <= cr_cfg.victory_loss_max + 0.0001 and CombatResolver.loss_fraction(0.5, false) >= cr_cfg.defeat_loss_min - 0.0001)
	_check("Verdicts : écrasante / chèrement acquise / malgré l'avantage / défaite", CombatResolver.verdict(0.9, true) == "crushing_victory" and CombatResolver.verdict(0.6, true) == "costly_victory" and CombatResolver.verdict(0.6, false) == "defeat_despite_advantage" and CombatResolver.verdict(0.2, false) == "defeat")
	_check("Tags d'unités : Thrall mêlée et rapide, Ailenoire distance/volante/rapide, Colosse lourd", CombatTactics.unit_tags(GameData.get_unit("thrall")) == ["melee", "fast"] and CombatTactics.unit_tags(GameData.get_unit("nightwing")).has("ranged") and CombatTactics.unit_tags(GameData.get_unit("nightwing")).has("flying") and CombatTactics.unit_tags(GameData.get_unit("nightwing")).has("fast") and CombatTactics.unit_tags(GameData.get_unit("adamant_colossus")).has("tank"))
	_check("Un camp elfe est surtout composé de tireurs", float(CombatTactics.enemy_profile("elf")["tags"]["ranged"]) >= 0.5)
	# --- Attrition des groupes adverses en cours de bataille (voir
	# CombatTactics.apply_enemy_losses/refresh_tags) : les % affichés doivent
	# baisser à mesure que des groupes précis sont visés, jusqu'à 0 s'ils sont
	# anéantis, sans jamais recompter des unités déjà tombées au combat.
	var cr_human: Dictionary = CombatTactics.enemy_profile("human")
	for cr_g: Dictionary in cr_human["groups"]:
		_check("Un profil tout neuf part avec chaque groupe à 100 %% (remaining)", is_equal_approx(float(cr_g["remaining"]), 1.0))
	var cr_ranged_hit: Dictionary = CombatTactics.apply_enemy_losses(cr_human, {"e": {"ranged": 0.9}}, 0.3)
	_check("Une manœuvre qui vise les tireurs concentre les pertes sur eux", cr_ranged_hit.has("archers"))
	var cr_archers_left := 1.0
	var cr_fantassins_left := 1.0
	for cr_g: Dictionary in cr_human["groups"]:
		if cr_g["name"] == "archers":
			cr_archers_left = float(cr_g["remaining"])
		if cr_g["name"] == "fantassins":
			cr_fantassins_left = float(cr_g["remaining"])
	_check("Le groupe visé perd nettement plus que les autres", cr_archers_left < cr_fantassins_left - 0.1)
	_check("refresh_tags répercute la perte sur la fraction 'ranged' globale", float(cr_human["tags"]["ranged"]) < 0.3 - 0.001)
	for i in range(10):
		CombatTactics.apply_enemy_losses(cr_human, {"e": {"ranged": 0.9}}, 0.3)
	for cr_g: Dictionary in cr_human["groups"]:
		if cr_g["name"] == "archers":
			_check("Un groupe martelé assez longtemps finit anéanti (remaining = 0)", float(cr_g["remaining"]) <= 0.0001)
	_check("Un trait entièrement anéanti retombe à 0 dans les fractions globales", is_zero_approx(float(cr_human["tags"]["ranged"])))
	_check("round_enemy_loss_fraction : une excellente manœuvre coûte plus cher à l'ennemi qu'une mauvaise", CombatResolver.round_enemy_loss_fraction(1.0, 3) > CombatResolver.round_enemy_loss_fraction(-1.0, 3))
	_check("delegated_enemy_loss_fraction : une victoire du Commandant entame plus l'ennemi qu'une défaite", CombatResolver.delegated_enemy_loss_fraction(0.9, true) > CombatResolver.delegated_enemy_loss_fraction(0.3, false))
	# --- Phrasé "aucun" vs "presque aucun" (signalé : les deux étaient confondus)
	var cr_player_zero: Dictionary = CombatTactics.player_profile({"thrall": 5})
	var at_orc: Dictionary = CombatTactics.enemy_profile("orc")
	var cr_needs_ranged := {"p": {"ranged": 0.9}, "e": {}}
	var cr_eval_zero: Dictionary = CombatTactics.score_choice(cr_needs_ranged, cr_player_zero, at_orc)
	var cr_lines_zero: Array = CombatTactics.explain(cr_needs_ranged, cr_eval_zero, cr_player_zero, at_orc)
	_check("Zéro unité à distance -> phrasé 'aucun(e)', pas 'presque aucun(e)'", not cr_lines_zero.is_empty() and String(cr_lines_zero[0]).begins_with("Vous n'aviez aucun"))
	var cr_player_few: Dictionary = CombatTactics.player_profile({"thrall": 20, "nightwing": 1})
	var cr_eval_few: Dictionary = CombatTactics.score_choice(cr_needs_ranged, cr_player_few, at_orc)
	var cr_lines_few: Array = CombatTactics.explain(cr_needs_ranged, cr_eval_few, cr_player_few, at_orc)
	_check("Une poignée d'unités à distance -> phrasé 'presque aucun(e)'", not cr_lines_few.is_empty() and String(cr_lines_few[0]).begins_with("Vous n'aviez presque aucun"))
	var cr_hill: Dictionary = {}
	for s: Dictionary in CombatScenarios.SCENARIOS:
		if s["id"] == "hill":
			cr_hill = s
	var cr_shooters: Dictionary = CombatTactics.player_profile({"nightwing": 5})
	var cr_brawlers: Dictionary = CombatTactics.player_profile({"thrall": 10})
	var cr_orc: Dictionary = CombatTactics.enemy_profile("orc")
	var cr_hold_shooters: float = float(CombatTactics.score_choice(cr_hill["choices"][0], cr_shooters, cr_orc)["score"])
	var cr_charge_shooters: float = float(CombatTactics.score_choice(cr_hill["choices"][2], cr_shooters, cr_orc)["score"])
	var cr_hold_brawlers: float = float(CombatTactics.score_choice(cr_hill["choices"][0], cr_brawlers, cr_orc)["score"])
	var cr_charge_brawlers: float = float(CombatTactics.score_choice(cr_hill["choices"][2], cr_brawlers, cr_orc)["score"])
	_check("Colline : des tireurs préfèrent tenir la crête à charger", cr_hold_shooters > cr_charge_shooters)
	_check("Colline : des combattants de mêlée préfèrent charger à tenir la crête", cr_charge_brawlers > cr_hold_brawlers)
	var cr_scenarios_ok := true
	for s: Dictionary in CombatScenarios.SCENARIOS:
		if (s["choices"] as Array).size() != 3 or (String(s["terrain"]) != "" and not BattleMap.TERRAIN_GROUND.has(s["terrain"])):
			cr_scenarios_ok = false
		for ch: Dictionary in s["choices"]:
			if not BattleMap.MOVES.has(ch["move"]) or int(ch["risk"]) < 0 or int(ch["risk"]) > 2:
				cr_scenarios_ok = false
			for side in ["p", "e"]:
				for tag in ch[side]:
					if not CombatTactics.TAGS.has(tag) or absf(float(ch[side][tag])) > 1.0:
						cr_scenarios_ok = false
	_check("Tous les scénarios : 3 choix, mouvement/risque/traits/poids valides", cr_scenarios_ok)
	var cr_assets_ok := true
	for unit_id in GameData.units:
		if BattleMap.tex(BattleMap.UNIT_PORTRAIT_DIR + String(unit_id) + ".png") == null:
			cr_assets_ok = false
	for race_id in CombatTactics.CAMP_PROFILES:
		if String(race_id) == "demon_king":
			if BattleMap.tex(BattleMap.DEMON_KING_PORTRAIT) == null or BattleMap.tex(BattleMap.DEMON_KING_CAMP) == null:
				cr_assets_ok = false
		elif BattleMap.tex(BattleMap.RACE_PORTRAIT_DIR + String(race_id) + ".png") == null or BattleMap.tex(BattleMap.CAMP_SPRITE_TEMPLATE % String(race_id)) == null:
			cr_assets_ok = false
	for ground_path in BattleMap.GROUND_PATHS.values():
		if BattleMap.tex(String(ground_path)) == null:
			cr_assets_ok = false
	_check("Images du mini-jeu : portraits de toutes les unités, chefs/camps de toutes les races, sols", cr_assets_ok)
	var cr_decor_ok := true
	for decor_name in ["arbre1", "arbre2", "arbre3", "arbremort", "arbres", "buissonrouge", "buissonvert", "souche", "troncsol", "rocher", "rocher2", "petitrocher", "amatrocher", "amatrocher2", "coline", "falaise", "petitefalaise", "entreeruine", "ruinediagonal", "murangle", "mur", "porte", "tour", "palissade", "palissadecourbe", "palissadedroit", "bellier", "echelle", "flaque", "flaque2", "gue", "pont", "riviere", "brume1", "brume2", "brume3", "brume4", "pluiefaible", "pluieforte", "eclaire", "eclaire2", "eclaire3"]:
		if BattleMap.tex(BattleMap.DECOR_DIR + decor_name + ".png") == null:
			cr_decor_ok = false
	_check("Décors du champ de bataille : les 42 images existent", cr_decor_ok)
	_check("Pertes par manche : plus faibles avec une bonne manœuvre", CombatResolver.round_loss_fraction(0.9, 3) < CombatResolver.round_loss_fraction(-0.5, 3))
	_check("Pertes cumulées d'une bataille perdue par de mauvaises manœuvres = victory_loss_max", absf(CombatResolver.round_loss_fraction(-1.0, 3) * 3.0 - CombatResolver.config().victory_loss_max) < 0.0001)
	_check("Bataille commandée gagnée : aucune perte minimale imposée", CombatResolver.commanded_loss_fraction(0.9, 0.7, true) <= CombatResolver.config().victory_loss_max + 0.0001 and is_zero_approx(CombatResolver.commanded_loss_fraction(0.0, 0.7, true)))
	var excellent_loss: float = CombatResolver.commanded_loss_fraction(CombatResolver.round_loss_fraction(0.5, 3, 0.98) * 3.0, 0.98, true)
	_check("15 unités, avantage 98 % et trois bons choix : aucune mort", CombatResolver.loss_count(15, excellent_loss) == 0)
	_check("Le rapport de force et la qualité du choix réduisent réellement les pertes", CombatResolver.round_loss_fraction(0.5, 3, 0.98) < CombatResolver.round_loss_fraction(0.5, 3, 0.5) and CombatResolver.round_loss_fraction(0.5, 3, 0.98) < CombatResolver.round_loss_fraction(-0.5, 3, 0.98))
	_check("Bataille commandée perdue : les survivants sont emportés (formule de défaite)", CombatResolver.commanded_loss_fraction(0.1, 0.4, false) >= CombatResolver.config().defeat_loss_min - 0.0001)
	var tactical_roster: Array[Dictionary] = [
		{"id": "garde_dairain", "hp": 1.0},
		{"id": "thrall", "hp": 1.0},
		{"id": "thrall", "hp": 1.0},
	]
	var flank_choice: Dictionary = CombatScenarios.SCENARIOS[0]["choices"][1]
	CombatResolver.apply_tactical_damage(tactical_roster, flank_choice, 0.2)
	_check("Une manœuvre rapide expose davantage l'unité lourde que les Thralls", float(tactical_roster[0]["hp"]) < float(tactical_roster[1]["hp"]) and float(tactical_roster[1]["hp"]) < 1.0)
	CombatResolver.apply_tactical_damage(tactical_roster, flank_choice, 0.5)
	_check("Une unité à zéro PV disparaît, les autres conservent leurs blessures", CombatResolver.dead_unit_count(tactical_roster) >= 1 and float(tactical_roster[0]["hp"]) <= 0.00001 and float(tactical_roster[1]["hp"]) > 0.0)
	var restored_roster: Array = [{"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}, {"unit_id": "garde_dairain", "hp": 90.0, "max_hp": 90.0}]
	var restored: Dictionary = {"thrall": [0.5], "garde_dairain": [0.25]}
	CombatResolver.apply_tactical_hp_to_roster(restored_roster, restored)
	_check("Les PV partiels du mini-jeu sont conservés dans le roster", absf(float(restored_roster[0]["hp"]) - 30.0) < 0.001 and absf(float(restored_roster[1]["hp"]) - 22.5) < 0.001)
	var fx_holder := Node2D.new()
	add_child(fx_holder)
	Fx.confetti(fx_holder, Vector2.ZERO)
	Fx.confetti_rain(fx_holder, Vector2.ZERO, 400.0)
	Fx.firework(fx_holder, Vector2.ZERO)
	Fx.sparkles(fx_holder, Vector2.ZERO)
	Fx.dust(fx_holder, Vector2.ZERO)
	Fx.debris(fx_holder, Vector2.ZERO)
	Fx.smoke(fx_holder, Vector2.ZERO)
	Fx.embers(fx_holder, Vector2.ZERO)
	Fx.ring(fx_holder, Vector2.ZERO)
	Fx.celebrate(fx_holder, Vector2.ZERO, true)
	_check("Fx : tous les effets de particules s'instancient sous un parent", fx_holder.get_child_count() >= 10)
	# Fx.celebrate(big=true) programme aussi 3 rafales de feux d'artifice
	# différées (voir Fx.fireworks, jusqu'à 0.6s plus tard) : les laisser
	# s'exécuter avant de libérer fx_holder, sans quoi leur lambda capture un
	# `parent` déjà libéré ("Lambda capture... was freed", inoffensif — le
	# is_instance_valid() de fireworks() s'en protège déjà — mais bruyant).
	await get_tree().create_timer(0.7, true).timeout
	fx_holder.queue_free()
	# --- Animations "AAA" : apparitions, texte flottant, ambiance, carte de combat
	var fx2_layer := CanvasLayer.new()
	add_child(fx2_layer)
	var fx2_rect := Control.new()
	fx2_rect.size = Vector2(100, 40)
	fx2_layer.add_child(fx2_rect)
	Fx.pop_in(fx2_rect)
	_check("Fx.pop_in : le Control démarre transparent et légèrement réduit", is_zero_approx(fx2_rect.modulate.a) and fx2_rect.scale.x < 1.0)
	Fx.reveal(fx2_rect, 0.1)
	_check("Fx.reveal : le Control démarre transparent", is_zero_approx(fx2_rect.modulate.a))
	var fx2_before: int = fx2_layer.get_child_count()
	Fx.float_text(fx2_layer, Vector2(50, 50), "+12")
	_check("Fx.float_text : un texte flottant est ajouté", fx2_layer.get_child_count() == fx2_before + 1)
	for fx2_kind: String in ["embers", "dust", "ash"]:
		var fx2_amb: CPUParticles2D = Fx.ambient(fx2_layer, fx2_kind)
		_check("Fx.ambient(%s) : émetteur continu qui couvre l'écran" % fx2_kind, fx2_amb.emitting and not fx2_amb.one_shot and fx2_amb.emission_rect_extents.x > 0.0)
	var fx2_node := Node2D.new()
	add_child(fx2_node)
	Fx.squash(fx2_node)
	_check("Fx.squash : lance une animation sur le nœud sans le déplacer", fx2_node.position == Vector2.ZERO)
	var bm2_enemy: Dictionary = CombatTactics.enemy_profile("human")
	var bm2_player: Dictionary = CombatTactics.player_profile({"thrall": 6, "nightwing": 2})
	var bm2_map := BattleMap.new()
	bm2_map.size = Vector2(900, 340)
	add_child(bm2_map)
	bm2_map.setup(bm2_player["groups"], bm2_enemy["groups"], Color(1, 0.8, 0.3))
	var bm2_hit: Dictionary = CombatTactics.apply_enemy_losses(bm2_enemy, {"e": {"ranged": 0.9}}, 0.3)
	bm2_map.update_groups(bm2_player["groups"], bm2_enemy["groups"])
	bm2_map.show_hits(bm2_hit, 2)
	_check("BattleMap.show_hits : les impacts sont mis en attente (charge d'abord)", bm2_map._pending_hits.size() >= 2)
	for bm2_step in range(9):
		bm2_map._process(0.05)
	_check("BattleMap : après les impacts, nombres flottants, éclats et secousse", bm2_map._pops.size() >= 2 and not bm2_map._hit_flash.is_empty() and bm2_map._shake > 0.0)
	_check("BattleMap : la position d'un groupe suit la grille du camp (slot 0 à gauche du slot 1)", bm2_map._group_pos(false, 0).x < bm2_map._group_pos(false, 1).x)
	bm2_map.queue_free()
	# --- GothicPanel : glissement des side bar (voir slide_edge, demandé)
	var gp_holder := Control.new()
	gp_holder.size = Vector2(1200, 800)
	add_child(gp_holder)
	var gp := GothicPanel.new()
	gp.anchor_left = 0.0
	gp.anchor_right = 0.0
	gp.anchor_top = 0.0
	gp.anchor_bottom = 1.0
	gp.offset_right = 300.0
	gp.slide_edge = "left"
	gp.visible = false
	gp_holder.add_child(gp)
	await get_tree().process_frame
	var gp_rest: Vector2 = gp.position
	gp.visible = true
	_check("GothicPanel.slide_edge : démarre hors champ à gauche puis glisse vers sa position de repos", gp.position.x < gp_rest.x - 100.0)
	await get_tree().create_timer(GothicPanel.SLIDE_DURATION + 0.15, true).timeout
	_check("GothicPanel.slide_edge : arrivé à sa position de repos", absf(gp.position.x - gp_rest.x) < 1.0 and gp.visible)
	gp.visible = false
	_check("GothicPanel.slide_edge : reste visible le temps de glisser en sortant (pas de coupure nette)", gp.visible)
	await get_tree().create_timer(GothicPanel.SLIDE_DURATION + 0.15, true).timeout
	_check("GothicPanel.slide_edge : caché pour de bon une fois hors champ, position restaurée", not gp.visible and absf(gp.position.x - gp_rest.x) < 1.0)
	gp_holder.queue_free()
	# --- Bouton : léger tilt au survol (voir Fx._on_node_added/_tween_rotation)
	var hov_holder := Control.new()
	add_child(hov_holder)
	var hov_btn := Button.new()
	hov_btn.size = Vector2(140, 40)
	hov_holder.add_child(hov_btn)
	_check("Bouton : rotation nulle avant tout survol", is_zero_approx(hov_btn.rotation))
	hov_btn.mouse_entered.emit()
	await get_tree().create_timer(0.05, true).timeout
	_check("Survol : le bouton a commencé à s'incliner", not is_zero_approx(hov_btn.rotation))
	hov_btn.mouse_exited.emit()
	await get_tree().create_timer(0.2, true).timeout
	_check("Sortie du survol : le bouton revient bien droit", is_zero_approx(hov_btn.rotation))
	hov_holder.queue_free()
	# --- Un bouton large incline beaucoup moins qu'un bouton carré (signalé :
	# les boutons du mini-jeu/le "Parler" du Journal se chevauchaient).
	var tilt_narrow := Control.new()
	tilt_narrow.size = Vector2(46, 46)
	var tilt_wide := Control.new()
	tilt_wide.size = Vector2(1300, 52)
	var narrow_deg: float = Fx._hover_tilt_deg(tilt_narrow)
	var wide_deg: float = Fx._hover_tilt_deg(tilt_wide)
	_check("Fx._hover_tilt_deg : un bouton large incline nettement moins qu'un bouton carré", wide_deg < narrow_deg * 0.5)
	_check("Fx._hover_tilt_deg : jamais nul, même très large (reste perceptible)", wide_deg > 0.0)
	tilt_narrow.queue_free()
	tilt_wide.queue_free()
	# --- Hud.vampiric_title_bbcode : les chiffres restent HORS du tag [font]
	# (voir son commentaire) — sans quoi le niveau ajouté au titre du mini-jeu
	# de combat ("Nv.%d", voir VillageMarker.battle_context) s'afficherait en
	# rectangle vide, la police vampirique n'ayant pas de glyphe pour eux.
	var vb_bbcode: String = Hud.vampiric_title_bbcode("Ossuaire-Errant — Nv.3")
	_check("vampiric_title_bbcode : le chiffre est hors du tag [font]", not vb_bbcode.contains("Nv.3[/font]") and vb_bbcode.contains("3"))
	_check("vampiric_title_bbcode : le reste du texte est bien dans la police vampirique", vb_bbcode.contains("[font=%s]Ossuaire-Errant — Nv.[/font]" % UiTheme.SPEAKER_NAME_FONT_PATH))
	# --- Hud.build_battle_toast_card (voir world_map_controller._show_battle_
	# toast/empire_view._on_battle_report, demandé : différencier victoire et
	# défaite par la couleur/l'image/le butin ou les pertes).
	var bt_win: Control = Hud.build_battle_toast_card({"village": "Loupchamp", "race": "orc", "level": 2, "victory": true, "resources": {"blood": 40}, "thralls": 1, "lost": 0})
	var bt_lose: Control = Hud.build_battle_toast_card({"village": "Loupchamp", "race": "orc", "level": 2, "victory": false, "loot_res": {}, "lost": 3})
	_check("build_battle_toast_card : s'instancie pour une victoire ET une défaite", bt_win != null and bt_lose != null)
	var bt_win_sb: StyleBoxFlat = bt_win.get_theme_stylebox("panel")
	var bt_lose_sb: StyleBoxFlat = bt_lose.get_theme_stylebox("panel")
	_check("build_battle_toast_card : couleurs d'accent différentes entre victoire et défaite", bt_win_sb.border_color != bt_lose_sb.border_color)
	bt_win.queue_free()
	bt_lose.queue_free()
	# --- Hud.sync_progress_rows (voir empire_view/world_map_controller.
	# _refresh_assault_progress, demandé : "plusieurs assauts en même temps",
	# une rangée par troupe, ajoutée/mise à jour/retirée sans tout reconstruire).
	var spr_holder := Control.new()
	add_child(spr_holder)
	var spr_list := VBoxContainer.new()
	spr_holder.add_child(spr_list)
	var spr_rows: Dictionary = {}
	Hud.sync_progress_rows(spr_list, spr_rows, [{"cell": Vector2i(1, 1), "village": "A", "level": 1, "progress": 0.2}, {"cell": Vector2i(2, 2), "village": "B", "level": 2, "progress": 0.5}])
	_check("sync_progress_rows : une rangée par entrée", spr_rows.size() == 2 and spr_list.get_child_count() == 2)
	var spr_row_a: Control = spr_rows[Vector2i(1, 1)]["row"]
	Hud.sync_progress_rows(spr_list, spr_rows, [{"cell": Vector2i(1, 1), "village": "A", "level": 1, "progress": 0.9}])
	_check("sync_progress_rows : une rangée disparue de la liste est retirée", spr_rows.size() == 1 and not spr_rows.has(Vector2i(2, 2)))
	_check("sync_progress_rows : une rangée encore présente est mise à jour EN PLACE (même nœud), pas reconstruite", spr_rows[Vector2i(1, 1)]["row"] == spr_row_a and is_equal_approx((spr_rows[Vector2i(1, 1)]["bar"] as ProgressBar).value, 90.0))
	spr_holder.queue_free()
	# Les morts affichées, la barre et le roster doivent suivre le même
	# arrondi ; une fraction de 0,1875 sur huit unités tue bien deux unités.
	_check("pertes affichées identiques aux pertes réelles", CombatResolver.visible_loss_count(8, 0.1875) == CombatResolver.loss_count(8, 0.1875))
	# --- GothicPanel : les coins ornés du côté COLLÉ au bord de l'écran
	# disparaissent (voir slide_edge, demandé sur le modèle du Journal :
	# "je veux la même chose sur toutes les side bar").
	var gp_edge_holder := Control.new()
	gp_edge_holder.size = Vector2(1200, 800)
	add_child(gp_edge_holder)
	var gp_left := GothicPanel.new()
	gp_left.ornate = true
	gp_left.slide_edge = "left"
	gp_left.size = Vector2(300, 400)
	gp_edge_holder.add_child(gp_left)
	var gp_right := GothicPanel.new()
	gp_right.ornate = true
	gp_right.slide_edge = "right"
	gp_right.size = Vector2(300, 400)
	gp_edge_holder.add_child(gp_right)
	var gp_popup := GothicPanel.new()
	gp_popup.ornate = true
	gp_popup.size = Vector2(300, 400)
	gp_edge_holder.add_child(gp_popup)
	_check("GothicPanel slide_edge=left : coins GAUCHE (près du bord) masqués, DROITE (loin du bord) gardés", not gp_left._shows_left_corners() and gp_left._shows_right_corners())
	_check("GothicPanel slide_edge=right : coins DROITE (près du bord) masqués, GAUCHE (loin du bord) gardés", not gp_right._shows_right_corners() and gp_right._shows_left_corners())
	_check("GothicPanel sans slide_edge (popup centré) : les 4 coins restent, pas concerné", gp_popup._shows_left_corners() and gp_popup._shows_right_corners())
	# _draw() (donc _draw_ornate, quels que soient les coins gardés) ne plante pas.
	gp_left.queue_redraw()
	gp_right.queue_redraw()
	gp_popup.queue_redraw()
	await get_tree().process_frame
	gp_edge_holder.queue_free()
	# --- AssetWarmer (bug corrigé, signalé : "certaines side bar saccadent à
	# leur ouverture, surtout les sidebar de ressources" — puis étendu à
	# TOUTES les images du jeu, demandé : "charger toutes les images du jeu
	# au démarrage, cela évitera les ralentissements"). Échantillon plutôt
	# que les ~290 fichiers d'assets/images/ un par un : une icône de
	# ressource (le déclencheur d'origine), un portrait d'unité, un portrait
	# de race de campement et un décor de champ de bataille — des dossiers
	# différents, tous censés être couverts par le même parcours récursif.
	var aw_uncached: Array[String] = []
	for aw_path in [
		String(UiTheme.RESOURCE_ICONS["blood"]), Hud.UNIT_PORTRAIT_DIR + "thrall.png",
		BattleMap.RACE_PORTRAIT_DIR + "human.png", BattleMap.DECOR_DIR + "arbre1.png",
	]:
		if not ResourceLoader.has_cached(aw_path):
			aw_uncached.append(aw_path)
	_check("AssetWarmer précharge les images du jeu au démarrage, tous dossiers confondus (" + str(aw_uncached) + ")", aw_uncached.is_empty())
	# Laisse les tweens de Fx.reveal/Fx.pop_in ci-dessus (jusqu'à ~0.4s) se
	# terminer avant de libérer leurs cibles — sans ça, leur tween_callback
	# s'exécute sur un nœud déjà libéré ("Lambda capture... was freed").
	await get_tree().create_timer(0.5, true).timeout
	fx2_layer.queue_free()
	fx2_node.queue_free()
	_check("Catalogue Sfx : tous les fichiers sonores référencés existent (" + str(Sfx.missing_files()) + ")", Sfx.missing_files().is_empty())
	var mu_paths: Array = Music.ASSAULT_TRACKS + Music.RAID_TRACKS + [Music.DEMON_KING_TRACK, Music.VICTORY_JINGLE, Music.DEFEAT_JINGLE, Music.ENDING_TRACK] + Music.AMBIENCE.values()
	var mu_missing: Array = mu_paths.filter(func(p: String) -> bool: return not ResourceLoader.exists(p))
	_check("Music : toutes les pistes de bataille, jingles, fin et ambiances existent (" + str(mu_missing) + ")", mu_missing.is_empty())
	var mu_assault_seen: Dictionary = {}
	var mu_raid_seen: Dictionary = {}
	for i in range(200):
		mu_assault_seen[Music.pick_battle_track("assault", "orc")] = true
		mu_raid_seen[Music.pick_battle_track("raid", "orc")] = true
	_check("Assaut : tirage aléatoire parmi 3 morceaux ; raid : parmi 2", mu_assault_seen.size() == 3 and mu_raid_seen.size() == 2)
	_check("Roi Démon : toujours son propre morceau", Music.pick_battle_track("assault", "demon_king") == Music.DEMON_KING_TRACK)
	_check("Au moins 8 scénarios d'assaut par phase-clé et 2 de raid par phase", CombatScenarios.SCENARIOS.filter(func(s: Dictionary) -> bool: return s["kind"] == "raid" and s["phase"] == "approach").size() >= 2 and CombatScenarios.SCENARIOS.filter(func(s: Dictionary) -> bool: return s["kind"] == "assault" and s["phase"] == "approach").size() >= 8)
	var cr_plan5: Array = CombatScenarios.plan(5)
	_check("Plan de 5 manches : approche, 2 engagements, 2 décisifs", cr_plan5 == ["approach", "engagement", "engagement", "decisive", "decisive"])
	var cr_draw: Array = CombatScenarios.draw("assault", 5, cr_rng)
	var cr_ids: Dictionary = {}
	for s: Dictionary in cr_draw:
		cr_ids[s["id"]] = true
	_check("Une bataille de 5 manches tire 5 scénarios d'assaut sans répétition", cr_draw.size() == 5 and cr_ids.size() == 5)
	_check("Les scénarios de raid couvrent les 3 phases", CombatScenarios.draw("raid", 3, cr_rng).all(func(s: Dictionary) -> bool: return s["kind"] == "raid"))
	_check("Texte de scénario : {foe} capitalisé en début de phrase, {de_foe} contracté", CombatScenarios.format_text("{foe} attaquent.", "les orcs") == "Les orcs attaquent." and CombatScenarios.format_text("Le camp {de_foe}.", "les orcs") == "Le camp des orcs." and CombatScenarios.format_text("Le camp {de_foe}.", "les troupes du Roi Démon") == "Le camp des troupes du Roi Démon.")
	ArmyManager.grant_unit("thrall", 4)
	ArmyManager.deploy_unit("thrall", 4)
	var cr_roster: Array = []
	for i in range(4):
		cr_roster.append({"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0})
	var cr_lost: int = CombatResolver.apply_losses_to_roster(cr_roster, 0.5)
	var cr_alive := 0
	for e: Dictionary in cr_roster:
		if float(e["hp"]) > 0.0:
			cr_alive += 1
	_check("50 % de pertes sur 4 unités en retire exactement 2", cr_lost == 2 and cr_alive == 2)
	var cr_defeat_entry: Dictionary = {"roster": cr_roster, "state": "in_combat", "assigned_units": {}}
	WorldMapTicker._resolve_village_defeat(cr_defeat_entry)
	_check("Une défaite avec survivants les fait battre en retraite (traveling_back)", String(cr_defeat_entry["state"]) == "traveling_back" and int((cr_defeat_entry["assigned_units"] as Dictionary).get("thrall", 0)) == 2)
	var cr_win_result: Dictionary = CombatResolver.make_result(0.98, 0.0, true)
	cr_win_result["victory"] = true
	_check("Un raid repoussé ne coûte aucune ressource", CombatFlow.raid_loss_for("human", 1, cr_win_result).is_empty())
	_check("Un raid réussi coûte moins cher si le rapport effectif était bon", CombatResolver.raid_loss_multiplier(0.9, false) < CombatResolver.raid_loss_multiplier(0.1, false))

	# --- WorldMapTicker : un assaut de village (aller ou rappel) doit
	# continuer de progresser pendant l'absence de la Carte du monde (voir
	# _tick_village_entry) — jusqu'ici seuls les gisements en bénéficiaient
	# (_tick_node_entry), un assaut lancé restait figé "en route" tant qu'on
	# ne rouvrait pas la Carte.
	ArmyManager.grant_unit("thrall", 3)
	ArmyManager.deploy_unit("thrall", 3)
	var ticker_village_entry: Dictionary = {
		"name": "TestvilleTicker", "race": "orc", "level": 1,
		"state": "traveling_out", "assigned_units": {"thrall": 3},
		"hp": 600.0, "max_hp": 600.0, "troop_hp": 180.0, "troop_max_hp": 180.0,
		"roster": [{"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}, {"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}, {"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}],
		"last_outcome": "", "cooldown_end_unix": 0.0, "scouted": false,
		"travel_progress": 0.99, "travel_total_dist": 100.0,
	}
	WorldMapTicker._tick_village_entry(ticker_village_entry, 10.0) # arrive puis le Commandant résout la bataille
	_check("WorldMapTicker fait arriver une troupe en route vers un village et résout la bataille (retour ou anéantissement)", String(ticker_village_entry.get("state", "")) in ["traveling_back", "idle"])
	_check("WorldMapTicker marque le village découvert (scouted) à l'arrivée", bool(ticker_village_entry.get("scouted", false)))
	_check("La bataille résolue par WorldMapTicker a un résultat (victoire ou défaite)", String(ticker_village_entry.get("last_outcome", "")) in ["victory", "defeat"])
	_check("La bataille résolue hors Carte produit un rapport (village, victoire, butin, pertes)", WorldMapTicker._reports.size() >= 1 and (WorldMapTicker._reports[-1] as Dictionary).has("victory") and (WorldMapTicker._reports[-1] as Dictionary).has("loot") and (WorldMapTicker._reports[-1] as Dictionary).has("lost"))
	if String(ticker_village_entry.get("last_outcome", "")) == "victory":
		_check("Une victoire hors Carte annonce son butin", String((WorldMapTicker._reports[-1] as Dictionary)["loot"]) != "")
	WorldMapTicker._reports = []

	# --- Notification "prendre le commandement" d'un assaut pendant que le
	# joueur est dans l'Empire (voir WorldMapTicker.assault_arrival_handler/
	# empire_view._on_assault_arrival, demandé) : contrairement au test
	# ci-dessus (_tick_is_live resté à son défaut "false", résolution
	# automatique immédiate), un handler enregistré ET _tick_is_live=true
	# doit suspendre la résolution le temps de la fenêtre de commandement.
	ArmyManager.grant_unit("thrall", 2)
	ArmyManager.deploy_unit("thrall", 2)
	var at_handler_calls: Array = []
	WorldMapTicker.assault_arrival_handler = func(e: Dictionary) -> bool: at_handler_calls.append(e); return true
	WorldMapTicker._tick_is_live = true
	var at_entry: Dictionary = {
		"name": "TestvilleCommand", "race": "orc", "level": 2, "cell_x": 7, "cell_y": 9,
		"state": "traveling_out", "assigned_units": {"thrall": 2},
		"hp": 400.0, "max_hp": 400.0, "troop_hp": 120.0, "troop_max_hp": 120.0,
		"roster": [{"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}, {"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}],
		"last_outcome": "", "cooldown_end_unix": 0.0, "scouted": false,
		"travel_progress": 0.99, "travel_total_dist": 100.0,
	}
	WorldMapTicker._tick_village_entry(at_entry, 10.0)
	WorldMapTicker._tick_is_live = false
	_check("Arrivée en direct : le gestionnaire d'assaut est prévenu au lieu d'une résolution silencieuse", at_handler_calls.size() == 1 and at_handler_calls[0] == at_entry)
	_check("La troupe reste in_combat le temps de la fenêtre de commandement (pas résolue tout de suite)", String(at_entry.get("state", "")) == "in_combat" and String(at_entry.get("last_outcome", "")) == "")
	_check("Une échéance de commandement est posée sur l'entrée", float(at_entry.get("command_deadline_unix", 0.0)) > Time.get_unix_time_from_system())
	# Un tick() supplémentaire PENDANT la fenêtre ne doit toujours rien résoudre.
	WorldMapTicker._tick_village_entry(at_entry, 1.0)
	_check("Un tick pendant la fenêtre encore ouverte ne résout toujours rien", String(at_entry.get("last_outcome", "")) == "")
	# Échéance dans le passé (fenêtre écoulée) : le prochain tick doit résoudre
	# tout seul, comme si le joueur n'avait pas répondu.
	at_entry["command_deadline_unix"] = Time.get_unix_time_from_system() - 1.0
	WorldMapTicker._tick_village_entry(at_entry, 1.0)
	_check("Fenêtre expirée : le Commandant résout tout seul au tick suivant", String(at_entry.get("last_outcome", "")) in ["victory", "defeat"] and not at_entry.has("command_deadline_unix"))
	WorldMapTicker._reports = []

	# --- Le joueur est déjà en mini-jeu (raid ou assaut précédent) quand un
	# AUTRE assaut arrive (demandé) : le gestionnaire refuse (renvoie faux,
	# voir EmpireView._commanding_battle) et l'arrivée doit se résoudre TOUT
	# DE SUITE, sans la moindre fenêtre de commandement qu'un joueur déjà
	# occupé ne pourrait de toute façon jamais honorer.
	WorldMapTicker.assault_arrival_handler = func(e: Dictionary) -> bool: return false
	var at_busy_entry: Dictionary = at_entry.duplicate()
	at_busy_entry["state"] = "traveling_out"
	at_busy_entry["last_outcome"] = ""
	at_busy_entry["roster"] = [{"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}, {"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}]
	WorldMapTicker._tick_is_live = true
	WorldMapTicker._tick_village_entry(at_busy_entry, 10.0)
	WorldMapTicker._tick_is_live = false
	_check("Gestionnaire occupé (renvoie faux) : résolution immédiate, pas de fenêtre laissée en suspens", String(at_busy_entry.get("last_outcome", "")) in ["victory", "defeat"] and not at_busy_entry.has("command_deadline_unix"))
	WorldMapTicker.assault_arrival_handler = Callable()
	WorldMapTicker._reports = []

	# --- Le joueur commande lui-même l'issue depuis l'Empire (voir
	# WorldMapTicker.build_assault_context/resolve_village_command) : un
	# contexte de mini-jeu valide construit à partir du pur Dictionary reçu
	# par le handler, puis le résultat choisi ré-appliqué à LA MÊME entrée
	# retrouvée par sa cellule dans une sauvegarde rechargée (jamais
	# l'ancienne référence, voir son commentaire) — SaveManager.test_mode
	# isole cette écriture dans le dossier .test-results du projet.
	var at_ctx: Dictionary = WorldMapTicker.build_assault_context({
		"name": "Val-du-Commandement", "race": "orc", "level": 3,
		"roster": [{"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}, {"unit_id": "thrall", "hp": 0.0, "max_hp": 60.0}],
	})
	_check("build_assault_context : titre avec le niveau, une seule unité vivante comptée", String(at_ctx["title"]).ends_with("Nv.3") and int((at_ctx["units"] as Dictionary).get("thrall", 0)) == 1)
	_check("build_assault_context : kind assaut, en pause (comme VillageMarker.battle_context)", at_ctx["kind"] == "assault" and bool(at_ctx["pause_tree"]))
	var at_save: Dictionary = SaveManager.load_game()
	var at_world_map: Dictionary = at_save.get("world_map", {})
	var at_villages: Array = at_world_map.get("villages", [])
	at_villages.append({
		"name": "TestvilleCommand2", "race": "orc", "level": 1, "cell_x": 12, "cell_y": 3,
		"state": "in_combat", "assigned_units": {"thrall": 2},
		"roster": [{"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}, {"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}],
		"last_outcome": "", "scouted": true, "command_deadline_unix": Time.get_unix_time_from_system() + 20.0,
	})
	at_world_map["villages"] = at_villages
	SaveManager.save_world_map(at_world_map)
	var at_forced_result: Dictionary = CombatResolver.make_result(0.95, 0.0, true)
	at_forced_result["victory"] = true
	WorldMapTicker.resolve_village_command(Vector2i(12, 3), at_forced_result)
	var at_reloaded: Dictionary = SaveManager.load_game().get("world_map", {})
	var at_resolved: Dictionary = {}
	for raw_v in at_reloaded.get("villages", []):
		if int((raw_v as Dictionary).get("cell_x", -1)) == 12 and int((raw_v as Dictionary).get("cell_y", -1)) == 3:
			at_resolved = raw_v
	_check("resolve_village_command : la victoire commandée est bien appliquée à CETTE entrée, rechargée depuis le disque", String(at_resolved.get("last_outcome", "")) == "victory" and not at_resolved.has("command_deadline_unix"))
	_check("resolve_village_command : produit aussi un rapport de bataille (Journal/notification)", SaveManager.load_game().get("world_map", {}).get("pending_reports", []).any(func(r: Dictionary) -> bool: return String(r.get("village", "")) == "TestvilleCommand2"))

	# --- Rappel d'un renfort encore EN ROUTE vers un gisement (voir
	# ResourceNode.can_recall_outbound/begin_recall_outbound), au même titre
	# qu'un assaut de village peut être annulé pendant son trajet aller.
	var recall_node := ResourceNode.new()
	add_child(recall_node)
	recall_node.setup(forest_data)
	ArmyManager.grant_unit("thrall", 1)
	_check("Assignation pour test de rappel en cours de route", recall_node.assign_unit("thrall"))
	recall_node.begin_travel_out()
	_check("can_recall_outbound() vrai pendant TRAVELING_OUT", recall_node.can_recall_outbound())
	recall_node.begin_recall_outbound()
	_check("begin_recall_outbound() bascule le gisement en TRAVELING_BACK", recall_node.state == ResourceNode.State.TRAVELING_BACK)
	_check("Le panier en transit n'est pas perdu (toujours 1 unité)", recall_node.pending_units.size() == 1)

	# --- Panier composé mais jamais envoyé : ne doit pas persister comme si
	# les unités étaient engagées (voir ResourceNode.cancel_unsent_composition,
	# appelé à la fermeture du panneau / juste avant de sauvegarder la Carte).
	var unsent_node := ResourceNode.new()
	add_child(unsent_node)
	unsent_node.setup(forest_data)
	var army_before_unsent: int = int(ArmyManager.army.get("thrall", 0))
	ArmyManager.grant_unit("thrall", 2)
	_check("Composition d'un panier pour test d'annulation", unsent_node.assign_unit("thrall") and unsent_node.assign_unit("thrall"))
	_check("Le panier retire bien les Thralls du stock disponible avant annulation", int(ArmyManager.army.get("thrall", 0)) == army_before_unsent)
	unsent_node.cancel_unsent_composition()
	_check("cancel_unsent_composition rend les unités jamais envoyées", int(ArmyManager.army.get("thrall", 0)) == army_before_unsent + 2)
	_check("cancel_unsent_composition vide le panier", unsent_node.pending_units.is_empty())
	_check("cancel_unsent_composition remet le gisement à IDLE", unsent_node.state == ResourceNode.State.IDLE)

	# --- Console de développement (voir DevConsole, touche "²") : quelques
	# commandes de test appelées directement (sans simuler la frappe clavier).
	var blood_before_console: float = ResourceManager.get_amount("blood")
	DevConsole._cmd_give(["blood", "250"])
	_check("Commande 'give' crédite la ressource demandée", absf(ResourceManager.get_amount("blood") - (blood_before_console + 250.0)) < 0.01)

	var thrall_before_console: int = int(ArmyManager.army.get("thrall", 0))
	DevConsole._cmd_giveunit(["thrall", "4"])
	_check("Commande 'giveunit' crédite les unités demandées", int(ArmyManager.army.get("thrall", 0)) == thrall_before_console + 4)

	_check("tech_adamantine_working pas encore recherché avant la commande", not TechManager.is_researched("tech_adamantine_working"))
	DevConsole._cmd_settech(["tech_adamantine_working"])
	_check("Commande 'settech' marque la technologie recherchée sans coût ni prérequis", TechManager.is_researched("tech_adamantine_working"))

	DevConsole._cmd_maxcap(["wood"])
	_check("Commande 'maxcap' relève le plafond de la ressource visée", ResourceManager.get_cap("wood") >= 999999)

	DevConsole._cmd_setmood(["0.25"])
	_check("Commande 'setmood' force la valeur d'Humeur", is_equal_approx(ArmyManager.mood, 0.25))

	# --- Nouveau bâtiment de logement (voir data/buildings/
	# reposoir_serviteurs.tres) : +2 Logement au niveau 1, aucune case
	# serviteur. Coût en Sang/Os uniquement (voir demande explicite : les
	# bâtiments de base ne doivent coûter que ces deux ressources) — corrigé
	# au passage, il ne coûtait jusqu'ici que du Bois.
	var reposoir_data: BuildingData = GameData.get_building("reposoir_serviteurs")
	_check("Le Reposoir des Serviteurs existe dans GameData", reposoir_data != null)
	_check("Le Reposoir ne coûte que Sang et Os", reposoir_data.cost_for_level(1).keys() as Array == ["blood", "bone_dust"])
	var housing_cap_before_reposoir: int = ArmyManager.housing_cap
	var reposoir := Building.new()
	add_child(reposoir)
	reposoir.setup(reposoir_data, 1, Vector2i(20, 20), 0.0)
	_check("Le Reposoir augmente le Logement maximal de +2", ArmyManager.housing_cap == housing_cap_before_reposoir + 2)

	# --- Brouillard de guerre le long d'un trajet déjà bien avancé au
	# moment où la Carte recharge (voir world_map_controller.
	# _reveal_troop_path_so_far) : sans ce rattrapage, un assaut envoyé puis
	# rattrapé pendant une absence dans l'Empire (voir WorldMapTicker)
	# laissait tout le chemin déjà parcouru dans le brouillard. Le mapping
	# monde -> cellule isométrique n'étant pas trivial à prédire à la main
	# (une position monde (0,0) ne tombe pas forcément sur la cellule (0,0)),
	# le test vérifie un comportement plutôt que des cellules précises :
	# un trajet plus avancé doit dévoiler AU MOINS autant de terrain.
	# Pas de add_child() sur le WorldMapController lui-même : son _ready()
	# est lourd et asynchrone (génération de carte, écran de chargement) —
	# on veut juste appeler _reveal_troop_path_so_far() directement sur un
	# objet configuré à la main, sans déclencher tout ce pipeline.
	var revealed_count_by_progress: Dictionary = {}
	for test_progress in [0.2, 0.9]:
		var map_ctrl := WorldMapController.new()
		map_ctrl.grid_node = BuildGrid.new()
		map_ctrl.grid_node.resize(200, 200)
		add_child(map_ctrl.grid_node)
		map_ctrl.fog = FogOfWar.new()
		map_ctrl.fog.setup(map_ctrl.grid_node)
		add_child(map_ctrl.fog)
		map_ctrl._asset_fog = FogOfWar.new()
		map_ctrl._asset_fog.setup(map_ctrl.grid_node)
		add_child(map_ctrl._asset_fog)
		# Extrémités dérivées de cell_to_world (plutôt que des coordonnées
		# monde arbitraires) : garantit un chemin qui reste dans les bornes
		# de la grille une fois reconverti par world_to_cell, quelle que
		# soit la formule de projection isométrique exacte utilisée.
		var path_start: Vector2 = map_ctrl.grid_node.cell_to_world(Vector2i(20, 100))
		var path_end: Vector2 = map_ctrl.grid_node.cell_to_world(Vector2i(180, 100))
		var fog_test_troop := WorldTroop.new()
		add_child(fog_test_troop)
		fog_test_troop.setup(PackedVector2Array([path_start, path_end]), test_progress)
		map_ctrl._reveal_troop_path_so_far(fog_test_troop)
		revealed_count_by_progress[test_progress] = map_ctrl.fog.get_revealed_indices().size()
	_check("_reveal_troop_path_so_far dévoile au moins une cellule pour un trajet déjà avancé", int(revealed_count_by_progress[0.2]) > 0)
	_check("_reveal_troop_path_so_far dévoile davantage pour un trajet plus avancé", int(revealed_count_by_progress[0.9]) > int(revealed_count_by_progress[0.2]))

	# --- Nouvelles races de campements (voir world_map_controller/
	# world_map_generator.VILLAGE_RACES) : butin à double ressource (Elfe),
	# butin sans sang (Mort-Vivant, seulement de l'Os), et le Démon bien plus
	# puissant qu'un village humain de même niveau (voir RACE_POWER_MULT).
	var elf_village := VillageMarker.new()
	add_child(elf_village)
	elf_village.setup("TestvilleElfe", Color(0.5, 0.4, 0.3), "S", Vector2i(2, 2), "elf", ["blood_elf", "wood"], 1)
	var elf_loot: Dictionary = elf_village._loot_amounts()
	_check("Un village Elfe octroie du Sang d'Elfe ET du Bois", elf_loot.has("blood_elf") and elf_loot.has("wood"))
	_check("Le Bois d'un butin Elfe conserve la formule sans bonus Sang/Os", int(elf_loot["wood"]) == roundi(VillageMarker.LOOT_POWER_RATE * float(ResourceManager.BASE_CAPS["wood"]) * elf_village.power_score()))

	# --- Rééquilibrage du butin par difficulté (bug corrigé, signalé, capture
	# à l'appui) : un campement Humain Nv.1 rapportait 540 Sang pour une
	# limite de départ à 500 (108 %), un Mort-Vivant Nv.1 600 Poussière
	# d'Ossements pour une limite à 300 (200 %) — plus aucune ressource de
	# butin ne doit désormais dépasser son propre plafond de base, MÊME au
	# campement le plus fort du jeu (Démon Nv.3), et le campement le plus
	# faible (Mort-Vivant Nv.1) doit rester nettement en dessous.
	var lb_weakest := VillageMarker.new()
	add_child(lb_weakest)
	lb_weakest.setup("TestBalanceFaible", Color(0.5, 0.4, 0.3), "M", Vector2i(2, 2), "mort_vivant", ["bone_dust"], 1)
	var lb_weakest_loot: Dictionary = lb_weakest._loot_amounts()
	_check("Mort-Vivant Nv.1 : 70 Os, gain utile sans remplir la réserve", int(lb_weakest_loot["bone_dust"]) == 70)
	var lb_human1 := VillageMarker.new()
	add_child(lb_human1)
	lb_human1.setup("TestBalanceHumain1", Color(0.5, 0.4, 0.3), "V", Vector2i(2, 2), "human", ["blood"], 1)
	_check("Humain Nv.1 : 115 Sang et un seul Thrall", int(lb_human1._loot_amounts()["blood"]) == 115 and roundi(VillageMarker.LOOT_THRALLS_RATE * lb_human1.power_score()) == 1)
	_check("Campement Humain Nv.1 : le Sang obtenu reste sous le plafond de départ (500)", float(lb_human1._loot_amounts()["blood"]) < 500.0)
	var lb_strongest := VillageMarker.new()
	add_child(lb_strongest)
	lb_strongest.setup("TestBalanceForte", Color(0.5, 0.08, 0.1), "†", Vector2i(2, 2), "demon", ["blood_demon", "obsidian"], 3)
	var lb_strongest_loot: Dictionary = lb_strongest._loot_amounts()
	for lb_res_id in lb_strongest_loot:
		_check("Campement le plus fort (Démon Nv.3) : %s reste sous son propre plafond de base, même sans stockage" % lb_res_id, float(lb_strongest_loot[lb_res_id]) < float(ResourceManager.BASE_CAPS[lb_res_id]))
	# Difficulté croissante (race ET niveau, pas juste le niveau seul comme
	# avant ce correctif) : un Démon Nv.1 doit rapporter PLUS qu'un
	# Loup-Garou Nv.1, alors que les deux avaient jusqu'ici le même
	# multiplicateur de niveau, sans le moindre égard pour la race.
	var lb_demon1 := VillageMarker.new()
	add_child(lb_demon1)
	lb_demon1.setup("TestBalanceDemon1", Color(0.5, 0.08, 0.1), "†", Vector2i(2, 2), "demon", ["blood_demon"], 1)
	var lb_wolf1 := VillageMarker.new()
	add_child(lb_wolf1)
	lb_wolf1.setup("TestBalanceLoup1", Color(0.3, 0.3, 0.3), "L", Vector2i(2, 2), "loup_garou", ["blood_werewolf"], 1)
	_check("Un Démon Nv.1 rapporte plus qu'un Loup-Garou Nv.1 (la RACE compte, pas seulement le niveau)", float(lb_demon1._loot_amounts()["blood_demon"]) > float(lb_wolf1._loot_amounts()["blood_werewolf"]))

	var undead_village := VillageMarker.new()
	add_child(undead_village)
	undead_village.setup("TestvilleMortsVivants", Color(0.5, 0.4, 0.3), "M", Vector2i(2, 2), "mort_vivant", ["bone_dust"], 1)
	var undead_loot: Dictionary = undead_village._loot_amounts()
	_check("Un village Mort-Vivant n'octroie aucun Sang", not undead_loot.keys().any(func(id): return String(id).begins_with("blood")))
	_check("...seulement de l'Os (en plus de la base systématique)", undead_loot.has("bone_dust"))
	_check("Un village Mort-Vivant ne rapporte jamais de Thralls", not undead_village.loot_resources.has("blood"))

	var demon_village := VillageMarker.new()
	add_child(demon_village)
	demon_village.setup("Gouffre des Damnés", Color(0.5, 0.08, 0.1), "†", Vector2i(2, 2), "demon", ["blood_demon", "obsidian"], 1)
	var human_village_power := VillageMarker.new()
	add_child(human_village_power)
	human_village_power.setup("TestvilleHumainPuissance", Color(0.5, 0.4, 0.3), "V", Vector2i(2, 2), "human", ["blood"], 1)
	_check("Un village Démon est nettement plus puissant qu'un village humain de même niveau", demon_village.village_max_hp_for_level() > human_village_power.village_max_hp_for_level() * 2.0)
	_check("...aussi bien en PV qu'en dégâts", demon_village.village_dps() > human_village_power.village_dps() * 2.0)

	# --- Génération de la Carte (voir WorldMapGenerator.generate) : le
	# village Démon (le plus puissant des raids "ordinaires", voir
	# count_range) n'est PLUS unique — ce rôle revient au Roi Démon
	# (DemonKingMarker, une entité à part), voir VILLAGE_RACES["demon"]. Reste
	# le plus rare (dans sa plage désormais), et chaque village généré porte
	# bien les loot_resources de sa race.
	var generated: Dictionary = WorldMapGenerator.generate(12345)
	var demon_count := 0
	var race_ids_seen: Dictionary = {}
	for raw_entry in generated.get("villages", []):
		var v_entry: Dictionary = raw_entry
		var v_race: String = String(v_entry.get("race", ""))
		race_ids_seen[v_race] = true
		if v_race == "demon":
			demon_count += 1
	var demon_range: Vector2i = WorldMapGenerator.VILLAGE_RACES["demon"]["count_range"]
	_check("Le nombre de villages Démon générés respecte count_range", demon_count >= demon_range.x and demon_count <= demon_range.y)
	_check("Les nouvelles races (Loup-Garou/Sorcière/Démon) apparaissent bien sur la Carte générée", race_ids_seen.has("loup_garou") and race_ids_seen.has("sorciere") and race_ids_seen.has("demon"))
	# Bug corrigé (signalé) : un nom de campement répété au-delà de sa liste
	# écrite à la main recevait un numéro en suffixe ("Ossuaire-Errant 4"),
	# invisible dans la police vampirique du mini-jeu de combat (aucun glyphe
	# pour les chiffres) — voir RACE_NAME_PREFIXES/SUFFIXES/
	# _generate_race_village_name, plus aucun chiffre ne doit apparaître,
	# quelle que soit la race, même avec beaucoup plus de campements que de
	# noms écrits à la main (Mort-Vivant/Orc/Saurien, voir leurs count_range).
	var wm_has_digit := false
	var wm_name_seen: Dictionary = {}
	for raw_entry2 in generated.get("villages", []):
		var v_name: String = String((raw_entry2 as Dictionary).get("name", ""))
		wm_name_seen[v_name] = int(wm_name_seen.get(v_name, 0)) + 1
		for wm_ch in v_name:
			if wm_ch >= "0" and wm_ch <= "9":
				wm_has_digit = true
	_check("Aucun nom de campement généré ne contient de chiffre (police vampirique du mini-jeu)", not wm_has_digit)
	var wm_dup_count := 0
	for wm_count in wm_name_seen.values():
		if int(wm_count) > 1:
			wm_dup_count += int(wm_count) - 1
	_check("Doublons de noms de campements rarissimes (repli ultime seulement, voir son commentaire)", wm_dup_count <= 2)

	# --- L'Empire ne doit jamais apparaître sur une étendue d'eau (voir
	# WorldMapGenerator.is_water/_is_in_empire_keepout) : le bruit d'élévation
	# ignore complètement l'emplacement réservé au joueur, donc sans cette
	# exception, le Trône pouvait se retrouver planté en pleine mer selon la
	# graine — testé sur plusieurs graines plutôt qu'une seule, pour ne pas
	# dépendre d'un cas particulier où le bruit y aurait de toute façon donné
	# une élévation positive.
	var empire_center := Vector2i(WorldMapGenerator.GRID_W / 2, WorldMapGenerator.GRID_H / 2)
	var empire_never_water := true
	for test_seed in [1, 12345, 999999, 42, 777]:
		if WorldMapGenerator.is_water(empire_center, test_seed):
			empire_never_water = false
	_check("Le centre de la Carte (zone réservée à l'Empire) n'est jamais de l'eau, quelle que soit la graine", empire_never_water)

	# --- Guilde des Aventuriers (voir GuildManager/BuildingData.is_guild) :
	# tableau peuplé au premier appel ; accepter un contrat le prend en
	# charge (déplacé vers la liste active) SANS accorder de récompense.
	# Valider n'accorde la récompense QUE si la condition propre au contrat
	# (voir GuildQuestData.objective_type — ressource/unité/temps/techno,
	# voir _satisfy_guild_objective_for_test plus bas) est remplie — signalé :
	# un bouton "Valider" toujours actif ne représentait aucun effort réel
	# du joueur. Persistance vérifiée via to_save_dict/load_from_dict (voir
	# SaveManager.save_game).

	# --- Contrats gatés par âge (voir GuildQuestData.min_age / GuildManager.
	# _available_pool) : demande explicite — certains contrats (liés à une
	# technologie/ressource tardive) ne doivent être proposés qu'une fois
	# l'âge requis atteint. D'abord un contrôle d'intégrité des données (les
	# min_age attendus sont bien chargés depuis les .tres), puis un test de
	# la logique de filtrage via un contrat FICTIF injecté temporairement
	# dans GameData.guild_quests — pas un contrat réel, pour rester valide
	# quel que soit l'âge déjà atteint à ce stade du smoke test (très avancé,
	# voir les recherches de technologies plus haut dans ce fichier).
	_check("guild_q_missing_goat reste proposable dès l'Âge de la Pierre (min_age 0)", GameData.get_guild_quest("guild_q_missing_goat").min_age == 0)
	_check("guild_q_dwarf_debt exige l'Âge du Bronze (min_age 2)", GameData.get_guild_quest("guild_q_dwarf_debt").min_age == 2)
	_check("guild_q_gold_warden_relic exige l'Âge de l'Argent et de l'Or (min_age 4)", GameData.get_guild_quest("guild_q_gold_warden_relic").min_age == 4)
	_check("guild_q_adamant_colossus_repair exige l'Âge des Reliques Primordiales (min_age 5)", GameData.get_guild_quest("guild_q_adamant_colossus_repair").min_age == 5)
	var age_probe := GuildQuestData.new()
	age_probe.id = "__guild_age_gate_probe__"
	age_probe.min_age = 99 # au-delà de tout âge atteignable
	GameData.guild_quests[age_probe.id] = age_probe
	_check("_available_pool exclut un contrat dont le min_age dépasse l'âge atteint", not GuildManager._available_pool().has(age_probe.id))
	age_probe.min_age = 0
	_check("...mais l'y inclut dès que min_age <= âge atteint (0 = toujours vrai)", GuildManager._available_pool().has(age_probe.id))
	GameData.guild_quests.erase(age_probe.id)
	var osric_id := "guild_q_human_veilleur"
	var research_done_before: bool = QuestManager.has_flag("research_tech_done")
	QuestManager.set_flag("research_tech_done", false)
	_check("Le contrat d'Osric attend la première recherche", not GuildManager._available_pool().has(osric_id))
	QuestManager.set_flag("research_tech_done")
	_check("Le contrat d'Osric devient disponible après la recherche", GuildManager._available_pool().has(osric_id))
	QuestManager.set_flag("research_tech_done", research_done_before)
	var osric: GuildQuestData = GameData.get_guild_quest(osric_id)
	_check("Le contrat ciblé finance la branche matériaux après tout premier choix", osric.reward_tech_points == 3 and osric.objective_type == "time" and osric.objective_amount == 120.0)
	_check("Osric dispose d'un dialogue d'acceptation", DialogueDatabase.get_tree(osric.dialogue_id).has("offer"))

	GuildManager.reset()
	# Voir GuildManager.reset (retiré, demandé) : le tableau ne se peuple plus
	# tout seul — le joueur ne doit avoir accès qu'au contrat forcé par le
	# tutoriel de la Guilde (voir force_add_quest) tant qu'il n'est pas
	# terminé. begin_normal_feed() simule ici la fin de ce tutoriel pour
	# pouvoir tester le reste du cycle accepter/valider sur un contrat réel.
	_check("GuildManager.reset() ne peuple plus le tableau (tutoriel de la Guilde pas encore terminé)", GuildManager.board_ids.is_empty())
	# Simule la fin du tutoriel de la Guilde (voir empire_view._on_guild_
	# reward_collected) : sans ce drapeau, _on_tick (testé plus bas) resterait
	# bloqué et begin_normal_feed() serait le seul moyen de peupler le tableau.
	QuestManager.set_flag("guild_contract_done")
	GuildManager.begin_normal_feed()
	_check("begin_normal_feed() peuple le tableau d'un premier contrat", GuildManager.board_ids.size() == 1)
	var guild_first_id: String = String(GuildManager.board_ids[0])
	var guild_first_def: GuildQuestData = GameData.get_guild_quest(guild_first_id)
	var tech_before: float = ResourceManager.get_amount("tech_point")
	GuildManager.accept_quest(guild_first_id)
	_check("Un contrat accepté quitte le tableau", not GuildManager.board_ids.has(guild_first_id))
	_check("Un contrat accepté rejoint la liste active", GuildManager.active_ids.has(guild_first_id))
	_check("Accepter seul n'accorde encore aucune Technologie", ResourceManager.get_amount("tech_point") == tech_before)
	GuildManager.accept_quest(guild_first_id)
	_check("Ré-accepter le même contrat est sans effet (idempotent)", GuildManager.active_ids.count(guild_first_id) == 1)
	# Force la condition à "non remplie" avant de tester l'échec : le reste de
	# ce smoke test a déjà accumulé beaucoup de Sang/Os/Thralls/technologies
	# plus haut (tests de l'arbre technologique, etc.), qui pourrait déjà
	# satisfaire par accident l'objectif du contrat tiré au hasard ici.
	_unsatisfy_guild_objective_for_test(guild_first_def, guild_first_id)
	_check("Valider échoue tant que la condition n'est pas remplie", GuildManager.validate_quest(guild_first_id) == null)
	_check("Un essai de validation raté laisse le contrat actif", GuildManager.active_ids.has(guild_first_id))
	_satisfy_guild_objective_for_test(guild_first_def, guild_first_id)
	_check("can_validate passe à vrai une fois la condition remplie", GuildManager.can_validate(guild_first_id))
	var validated: GuildQuestData = GuildManager.validate_quest(guild_first_id)
	_check("Valider un contrat satisfait accorde de la Technologie", ResourceManager.get_amount("tech_point") > tech_before)
	_check("Valider retourne bien la définition du contrat", validated != null and validated.id == guild_first_id)
	_check("Un contrat validé quitte la liste active", not GuildManager.active_ids.has(guild_first_id))
	_check("Revalider un contrat déjà validé est sans effet", GuildManager.validate_quest(guild_first_id) == null)

	# Le rythme de la Guilde suit son propre compteur, indépendant du passage
	# à minuit. La réduction demandée est linéaire : 600, 540, ... 300 s.
	for age_idx in range(TechManager.AGE_NAMES.size()):
		_check("Délai Guilde à l'âge %d" % age_idx, is_equal_approx(GuildManager.interval_for_age(age_idx), 600.0 - 60.0 * age_idx))
	var researched_before_guild_timer: Array = TechManager.researched.duplicate()
	TechManager.researched = []
	for age_idx in range(1, TechManager.AGE_NAMES.size()):
		TechManager.researched.append(TechManager.AGE_TRIGGER_TECHS[age_idx][0])
		GuildManager._next_contract_elapsed = 120.0
		_check("Âge courant : compteur Guilde adapté immédiatement", is_equal_approx(GuildManager.seconds_until_next_quest(), GuildManager.interval_for_age(age_idx) - 120.0))
	TechManager.researched = researched_before_guild_timer
	GuildManager._next_contract_elapsed = 0.0
	var day_before: int = TimeManager.day
	TimeManager.hour = 23.999
	TimeManager._on_tick()
	_check("hour bouclant à 0h fait avancer TimeManager.day", TimeManager.day == day_before + 1)
	_check("Minuit seul ne déclenche plus de contrat", GuildManager.board_ids.is_empty())
	GuildManager._next_contract_elapsed = GuildManager.seconds_between_quests() - 2.0
	GuildManager._on_tick()
	_check("Avant la fin du délai, aucun nouveau contrat", GuildManager.board_ids.is_empty() and is_equal_approx(GuildManager.seconds_until_next_quest(), 1.0))
	GuildManager._on_tick()
	_check("À la fin du délai, un seul contrat arrive", GuildManager.board_ids.size() == 1)
	var guild_second_id: String = String(GuildManager.board_ids[0])
	GuildManager.accept_quest(guild_second_id)
	GuildManager.remove_active_quest(guild_second_id)
	_check("Un contrat actif supprimé (sans validation) quitte la liste active", not GuildManager.active_ids.has(guild_second_id))

	# --- Plafond à BOARD_SIZE contrats : au-delà, le plus ancien (board_ids[0]
	# — l'ordre d'insertion fait office d'ancienneté) cède sa place au nouveau
	# (demande explicite : "au-delà de 3, la quête la plus ancienne disparaît
	# pour laisser place à la nouvelle"). board_ids est vide ici (le contrat du
	# jour précédent a été retiré sans remplacement) — point de départ
	# déterministe pour ce test.
	GuildManager._add_one_quest()
	var evict_id: String = String(GuildManager.board_ids[0])
	GuildManager._add_one_quest()
	GuildManager._add_one_quest()
	_check("Le tableau plafonne à BOARD_SIZE contrats", GuildManager.board_ids.size() == GuildManager.BOARD_SIZE)
	GuildManager._add_one_quest()
	_check("Un ajout au-delà de BOARD_SIZE ne fait pas grossir le tableau", GuildManager.board_ids.size() == GuildManager.BOARD_SIZE)
	_check("...et le plus ancien contrat disparaît pour laisser sa place", not GuildManager.board_ids.has(evict_id))

	GuildManager._next_contract_elapsed = 123.0
	var guild_save: Dictionary = GuildManager.to_save_dict()
	GuildManager.board_ids.clear()
	GuildManager.active_ids.clear()
	GuildManager.load_from_dict(guild_save)
	_check("GuildManager.load_from_dict restaure board_ids/active_ids", GuildManager.board_ids.size() == guild_save.get("board_ids", []).size())
	_check("Le délai restant de la Guilde persiste dans la sauvegarde", is_equal_approx(GuildManager._next_contract_elapsed, 123.0))
	var legacy_guild_save: Dictionary = guild_save.duplicate()
	legacy_guild_save.erase("next_contract_elapsed")
	var previous_hour: float = TimeManager.hour
	TimeManager.hour = 12.0
	GuildManager.load_from_dict(legacy_guild_save)
	_check("Ancienne sauvegarde : la phase du jour initialise le nouveau compteur", is_equal_approx(GuildManager._next_contract_elapsed, GuildManager.seconds_between_quests() * 0.5))
	TimeManager.hour = previous_hour
	GuildManager.load_from_dict(guild_save)
	# Une victoire de la bonne race mais sans commandement ne remplit pas un
	# contrat qui l'exige ; sa progression reste dans la sauvegarde.
	var advanced_probe := "guild_adv_masked_courier"
	var prior_thralls: int = int(ArmyManager.army.get("thrall", 0))
	ArmyManager.army.erase("thrall")
	GuildManager.accept_quest(advanced_probe)
	GuildManager.record_camp_victory("orc", 2, 0, true)
	GuildManager.record_camp_victory("human", 2, 0, false)
	_check("Les victoires hors cible ne comptent pas", int(GuildManager.requirement_progress(advanced_probe, {"type": "victory", "race": "human", "min_level": 2, "amount": 1, "max_losses": 2, "commanded": true})) == 0)
	GuildManager.record_camp_victory("human", 2, 1, true)
	var advanced_save: Dictionary = GuildManager.to_save_dict()
	GuildManager.load_from_dict(advanced_save)
	_check("Une victoire qualifiante persiste dans la sauvegarde", int(GuildManager.requirement_progress(advanced_probe, {"type": "victory", "race": "human", "min_level": 2, "amount": 1, "max_losses": 2, "commanded": true})) == 1)
	_check("La victoire seule ne livre pas les Thralls", not GuildManager.can_validate(advanced_probe))
	ArmyManager.army["thrall"] = maxi(int(ArmyManager.army.get("thrall", 0)), 2)
	_check("Les deux objectifs réunis permettent la validation", GuildManager.can_validate(advanced_probe))
	var thralls_before_contract: int = int(ArmyManager.army.get("thrall", 0))
	_check("Le contrat avancé se valide", GuildManager.validate_quest(advanced_probe) != null)
	_check("Les Thralls demandés sont réellement remis", int(ArmyManager.army.get("thrall", 0)) == thralls_before_contract - 2)
	ArmyManager.army["thrall"] = prior_thralls

	# --- Montée de niveau du Trône conditionnée à l'ère (voir BuildingData.
	# level_required_age/Building.can_upgrade) : passer du Trône Nv.1 à
	# Nv.2 exige d'avoir atteint l'Âge de l'Outil, désormais calculé à partir
	# de PLUSIEURS déclencheurs alternatifs (voir TechManager.
	# AGE_TRIGGER_TECHS[1]) plutôt que d'une seule technologie dédiée comme
	# avant — on les retire tous temporairement pour vérifier le blocage.
	var throne_upgrade_test := Building.new()
	add_child(throne_upgrade_test)
	throne_upgrade_test.setup(GameData.get_building("throne"), 1, Vector2i(0, 0), 0.0)
	var outil_triggers: Array = TechManager.AGE_TRIGGER_TECHS[1]
	var researched_outil_triggers: Array = []
	for trig in outil_triggers:
		if TechManager.is_researched(String(trig)):
			researched_outil_triggers.append(String(trig))
			TechManager.researched.erase(String(trig))
	_check("Le Trône Nv.1 ne peut pas monter Nv.2 sans l'Âge de l'Outil recherché", not throne_upgrade_test.can_upgrade())
	for trig in researched_outil_triggers:
		TechManager.researched.append(trig)
	_check("...mais peut une fois la technologie recherchée", throne_upgrade_test.can_upgrade())
	throne_upgrade_test.despawn()

	# --- Un bâtiment d'entraînement ne propose plus QUE ses propres unités
	# (voir UnitData.trained_by/GameData.trainable_units) — la Crypte des
	# Thralls ne doit plus lister le Loup-Garou (Fosse aux Loups) ni aucune
	# autre unité d'un bâtiment tiers (signalé : elle proposait auparavant
	# TOUTES les unités débloquées du jeu).
	var crypt_trainables: Array[UnitData] = GameData.trainable_units(6, "crypt_of_thralls")
	_check("La Crypte des Thralls ne propose que le Thrall", crypt_trainables.size() == 1 and crypt_trainables[0].id == "thrall")
	var banshee: UnitData = GameData.get_unit("banshee")
	_check("La Banshee ne dépend pas de Fureur Orc", banshee.unlock_tech == "" and GameData.unit_lock_reason(banshee, 1) == "")
	var ritual_ids: Array = []
	for u3: UnitData in GameData.trainable_units(6, "summoning_ritual"):
		ritual_ids.append(u3.id)
	_check("Le Cercle d'Invocation ne propose que ses propres invocations", not ritual_ids.has("thrall") and not ritual_ids.has("loup_garou"))
	_check("...dont au moins le Progéniteur Redouté (Mithril déjà recherché)", ritual_ids.has("dread_progenitor"))
	_check("La liste non filtrée (building_id vide) reste globale, inchangée", GameData.trainable_units(6).size() >= crypt_trainables.size() + ritual_ids.size())

	# --- Fabrication manuelle à quantité choisie (voir BuildingData.
	# secondary_produces_resource/Building.craft_secondary/max_craftable_secondary) :
	# la Scierie Nv.3 peut raffiner de la Planche en Bois renforcé (2:1).
	var craft_scierie := Building.new()
	add_child(craft_scierie)
	craft_scierie.setup(GameData.get_building("scierie"), 1, Vector2i(20, 20), 0.0)
	_check("Recette secondaire pas encore débloquée à Nv.1", not craft_scierie.can_craft_secondary())
	craft_scierie.level = 3
	_check("Recette secondaire débloquée à Nv.3", craft_scierie.can_craft_secondary())
	var wood_before_manual_limit: float = ResourceManager.get_amount("wood")
	ResourceManager.amounts["wood"] = 19.0
	ResourceManager.amounts["plank"] = 0.0
	_check("Scierie : 19 Bois permettent au plus 9 Planches", craft_scierie.max_manual_batch() == 9)
	craft_scierie.production_batch_remaining = 2.0
	_check("Un lot existant réserve ses intrants avant le prochain Max", craft_scierie.max_manual_batch() == 7)
	craft_scierie.production_batch_remaining = 0.0
	ResourceManager.amounts["wood"] = wood_before_manual_limit
	ResourceManager.amounts["plank"] = 0.0
	ResourceManager.amounts["reinforced_wood"] = 0.0
	_check("Rien à fabriquer sans stock de Planche", craft_scierie.max_craftable_secondary() == 0)
	ResourceManager.amounts["plank"] = 9.0
	_check("Le stock d'intrant borne la quantité fabricable (9 Planches = 4 Bois renforcé, pas 5)", craft_scierie.max_craftable_secondary() == 4)
	var crafted: int = craft_scierie.craft_secondary(10)
	_check("craft_secondary plafonne la quantité RÉELLEMENT fabriquée à la limite calculée", crafted == 4)
	_check("La Planche consommée correspond exactement (4 x 2.0)", is_equal_approx(ResourceManager.get_amount("plank"), 1.0))
	_check("Le Bois renforcé produit correspond exactement", is_equal_approx(ResourceManager.get_amount("reinforced_wood"), 4.0))
	# Plafond de stockage de la ressource PRODUITE (voir ResourceManager.
	# BASE_CAPS["reinforced_wood"]) : jamais de gaspillage d'intrant au-delà
	# de ce qui peut réellement être stocké, contrairement à la production
	# passive automatique (voir ResourceManager._on_tick, où l'intrant EST
	# consommé même si le plafond de sortie est déjà atteint).
	ResourceManager.amounts["plank"] = 200.0
	ResourceManager.caps["reinforced_wood"] = 5
	ResourceManager.amounts["reinforced_wood"] = 3.0
	_check("La place restante sous le plafond de sortie borne aussi la quantité fabricable (2 de marge)", craft_scierie.max_craftable_secondary() == 2)
	var plank_before_cap_test: float = ResourceManager.get_amount("plank")
	craft_scierie.craft_secondary(10)
	_check("Aucune Planche gaspillée au-delà de ce que le plafond de sortie permet", is_equal_approx(ResourceManager.get_amount("plank"), plank_before_cap_test - 2.0 * 2.0))
	_check("Le Bois renforcé produit s'arrête pile au plafond", is_equal_approx(ResourceManager.get_amount("reinforced_wood"), 5.0))
	craft_scierie.despawn()

	# --- Classes d'unité (UnitData.unit_class) et fiche d'unité ---
	_check("Le Thrall est classé Légère", GameData.get_unit("thrall").unit_class == "Légère")
	_check("L'Ailenoire est classée Distance", GameData.get_unit("nightwing").unit_class == "Distance")
	_check("Le Colosse d'Adamantine est classé Lourde", GameData.get_unit("adamant_colossus").unit_class == "Lourde")

	# --- Décisions du mini-jeu d'assaut adaptées à la classe d'unité (CombatTactics) ---
	var heavy_profile: Dictionary = CombatTactics.player_profile({"garde_dairain": 6})
	_check("Garde d'Airain : classe Lourde reconnue comme trait tactique lourd", CombatTactics.unit_tags(GameData.get_unit("garde_dairain")).has("tank") and float(heavy_profile.tags.get("tank", 0.0)) > 0.0)
	_check("Fiche : classe et traits tactiques cohérents", CombatTactics.unit_trait_names(GameData.get_unit("garde_dairain")).has("Lourde"))
	for unit: UnitData in GameData.units.values():
		var tags: Array = CombatTactics.unit_tags(unit)
		var expected_tag := "tank" if unit.unit_class == "Lourde" else ("fast" if unit.unit_class == "Légère" else "ranged")
		_check("Classe tactique respectée : %s" % unit.id, tags.has(expected_tag))
	for scenario: Dictionary in CombatScenarios.SCENARIOS:
		for choice: Dictionary in scenario.get("choices", []):
			var required: String = String(choice.get("requires_class", ""))
			if required == "":
				continue
			var main_tag := "tank" if required == "Lourde" else ("fast" if required == "Légère" else "ranged")
			var weights: Dictionary = choice.get("p", {})
			_check("Manœuvre %s : classe et trait compatibles" % String(scenario.get("id", "?")), float(weights.get(main_tag, 0.0)) > 0.0 or (required == "Distance" and float(weights.get("flying", 0.0)) > 0.0))
	_check("class_count compte les unités Lourde présentes dans le profil", CombatTactics.class_count(heavy_profile, "Lourde") == 6)
	var heavy_choice := {"p": {"tank": 1.0}, "e": {}}
	var heavy_explanation: String = " ".join(CombatTactics.explain(heavy_choice, CombatTactics.score_choice(heavy_choice, heavy_profile, CombatTactics.enemy_profile("human")), heavy_profile, CombatTactics.enemy_profile("human")))
	_check("Compte rendu : aucun faux manque d'unités lourdes", not heavy_explanation.contains("aucun(e) unités lourdes"))
	var mixed_heavy: Dictionary = CombatTactics.player_profile({"thrall_lord": 10, "garde_dairain": 4})
	var mixed_report: String = " ".join(CombatTactics.explain(heavy_choice, CombatTactics.score_choice(heavy_choice, mixed_heavy, CombatTactics.enemy_profile("human")), mixed_heavy, CombatTactics.enemy_profile("human")))
	_check("Compte rendu : les deux types lourds sont nommés", mixed_report.contains("Seigneur Thrall") and mixed_report.contains("Garde d'Airain"))
	_check("class_count renvoie 0 pour une classe absente (Distance) du profil", CombatTactics.class_count(heavy_profile, "Distance") == 0)
	_check("class_scale_bonus est nul sans unité de la classe demandée", is_equal_approx(CombatTactics.class_scale_bonus(heavy_profile, "Distance"), 0.0))
	_check("class_scale_bonus est positif avec des unités de la classe demandée", CombatTactics.class_scale_bonus(heavy_profile, "Lourde") > 0.0)
	var few_ranged_profile: Dictionary = CombatTactics.player_profile({"nightwing": 1})
	var many_ranged_profile: Dictionary = CombatTactics.player_profile({"nightwing": 10})
	_check("class_scale_bonus augmente avec le nombre d'unités de la classe demandée", CombatTactics.class_scale_bonus(many_ranged_profile, "Distance") > CombatTactics.class_scale_bonus(few_ranged_profile, "Distance"))
	_check("class_scale_bonus plafonne à CLASS_SCALE_WEIGHT au-delà de CLASS_SCALE_REFERENCE unités", is_equal_approx(CombatTactics.class_scale_bonus(many_ranged_profile, "Distance"), CombatTactics.CLASS_SCALE_WEIGHT))

	# --- Météo liée au mini-jeu d'assaut (WeatherManager/CombatScenarios.draw) ---
	var weather_before_test: String = WeatherManager.current
	WeatherManager.current = "sunny"
	_check("battle_terrain_hint ne force rien par beau temps", WeatherManager.battle_terrain_hint() == "")
	WeatherManager.current = "storm"
	_check("battle_terrain_hint force le terrain d'orage sous la pluie battante", WeatherManager.battle_terrain_hint() == "storm")
	WeatherManager.current = weather_before_test
	var storm_rounds: Array = CombatScenarios.draw("assault", 2, null, "storm")
	_check("Un tirage météo 'orage' force le scénario d'approche dédié", String(storm_rounds[0]["id"]) == "storm")
	var fog_rounds: Array = CombatScenarios.draw("assault", 2, null, "fog")
	_check("Un tirage météo 'brouillard' force le scénario d'approche dédié", String(fog_rounds[0]["id"]) == "fog")
	var rain_rounds: Array = CombatScenarios.draw("assault", 2, null, "rain")
	_check("Un tirage météo 'pluie' force le scénario d'approche dédié", String(rain_rounds[0]["id"]) == "rain")
	var sunny_ids: Dictionary = {}
	for i in range(30):
		var r: Array = CombatScenarios.draw("assault", 2, null, "sunny")
		sunny_ids[String(r[0]["id"])] = true
	_check("Par beau temps, les scénarios d'approche météo dédiés (orage/pluie/brouillard) ne sortent jamais", not sunny_ids.has("storm") and not sunny_ids.has("rain") and not sunny_ids.has("fog"))

	# Reprise après fermeture au milieu du mini-jeu : résolution immédiate,
	# rapport unique et restitution d'un déploiement orphelin d'ancienne save.
	var recovery_original: Dictionary = SaveManager.load_game().duplicate(true)
	var recovery_army: Dictionary = ArmyManager.to_save_dict().duplicate(true)
	var recovery_resources: Dictionary = ResourceManager.to_save_dict().duplicate(true)
	var recovery_fixture: Dictionary = recovery_original.duplicate(true)
	var recovery_army_data: Dictionary = recovery_army.duplicate(true)
	recovery_army_data["deployed_army"] = {"thrall": 3}
	recovery_fixture["army"] = recovery_army_data
	recovery_fixture["world_map"] = {"villages": [{
		"name": "Camp interrompu", "race": "orc", "level": 1,
		"state": "in_combat", "assigned_units": {"thrall": 2},
		"roster": [{"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}, {"unit_id": "thrall", "hp": 60.0, "max_hp": 60.0}],
		"command_deadline_unix": Time.get_unix_time_from_system() + 120.0,
	}], "pending_reports": []}
	SaveManager.save_raw(recovery_fixture)
	ArmyManager.load_from_dict(recovery_army_data)
	var available_before_recovery: int = int(ArmyManager.army.get("thrall", 0))
	WorldMapTicker.recover_interrupted_assaults()
	var recovered_map: Dictionary = SaveManager.load_game().get("world_map", {})
	var recovered_village: Dictionary = recovered_map.get("villages", [])[0]
	_check("Une bataille interrompue se résout dès la reprise, même avant la fin de la fenêtre de commandement", String(recovered_village.get("state", "")) != "in_combat" and String(recovered_village.get("last_outcome", "")) in ["victory", "defeat"])
	_check("La reprise enregistre un seul rapport et libère l'unité orpheline", recovered_map.get("pending_reports", []).size() == 1 and int(ArmyManager.army.get("thrall", 0)) == available_before_recovery + 1)
	WorldMapTicker.recover_interrupted_assaults()
	_check("Relancer la reprise ne rejoue pas le combat ni son butin", SaveManager.load_game().get("world_map", {}).get("pending_reports", []).size() == 1)
	SaveManager.save_raw(recovery_original)
	ArmyManager.load_from_dict(recovery_army)
	ResourceManager.load_from_dict(recovery_resources)

	if failures.is_empty():
		print("SMOKE TEST OK")
	else:
		for f in failures:
			print("SMOKE TEST FAIL: " + f)
	get_tree().quit(0 if failures.is_empty() else 1)


func _check(label: String, condition: bool) -> void:
	if not condition:
		failures.append(label)


## Inverse de _satisfy_guild_objective_for_test ci-dessous : force l'objectif
## à l'état "non rempli", au cas où l'état déjà accumulé plus haut dans ce
## smoke test (Sang/Os/Thralls/technologies en abondance) satisferait par
## accident le contrat tiré au hasard.
func _unsatisfy_guild_objective_for_test(def: GuildQuestData, id: String) -> void:
	if not def.requirements.is_empty():
		var first: Dictionary = def.requirements[0]
		match String(first.get("type", "")):
			"resource": ResourceManager.amounts[String(first.get("id", ""))] = 0.0
			"unit": ArmyManager.army.erase(String(first.get("id", "")))
			"time": GuildManager._active_elapsed[id] = 0.0
			"tech": TechManager.researched.erase(String(first.get("id", "")))
			"victory": GuildManager._victories_by_id[id] = []
		return
	match def.objective_type:
		"resource":
			ResourceManager.amounts[def.objective_id] = 0.0
		"unit":
			ArmyManager.army.erase(def.objective_id)
		"time":
			GuildManager._active_elapsed[id] = 0.0
		"tech":
			TechManager.researched.erase(def.objective_id)


## Comble artificiellement l'objectif d'un contrat de Guilde (voir
## GuildQuestData.objective_type) pour pouvoir tester validate_quest sans
## dépendre de QUEL contrat précis le tirage aléatoire du tableau a servi.
func _satisfy_guild_objective_for_test(def: GuildQuestData, id: String) -> void:
	if not def.requirements.is_empty():
		for req in def.requirements:
			var target: String = String(req.get("id", ""))
			var amount: int = int(req.get("amount", 1))
			match String(req.get("type", "")):
				"resource": ResourceManager.amounts[target] = maxi(int(ResourceManager.get_amount(target)), amount)
				"unit": ArmyManager.army[target] = maxi(int(ArmyManager.army.get(target, 0)), amount)
				"time": GuildManager._active_elapsed[id] = float(amount)
				"tech":
					if not TechManager.is_researched(target):
						TechManager.researched.append(target)
				"victory":
					for i in amount:
						GuildManager.record_camp_victory(String(req.get("race", "")), int(req.get("min_level", 1)), 0, true)
		return
	match def.objective_type:
		"resource":
			ResourceManager.grant(def.objective_id, def.objective_amount)
		"unit":
			ArmyManager.grant_unit(def.objective_id, int(def.objective_amount))
		"time":
			GuildManager._active_elapsed[id] = def.objective_amount
		"tech":
			if not TechManager.is_researched(def.objective_id):
				TechManager.researched.append(def.objective_id)
