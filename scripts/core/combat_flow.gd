class_name CombatFlow
extends RefCounted

## Colle entre CombatResolver/CombatMinigame et l'état du jeu pour la DÉFENSE
## DE L'EMPIRE face à un raid (les assauts de campements passent, eux, par
## VillageMarker.battle_context/resolve_battle). Utilisée à la fois par la
## Carte (WorldMapController._on_raid_troop_arrived) et par l'Empire
## (EmpireView, via WorldMapTicker.raid_arrival_handler) : un seul endroit
## pour la formule de pertes, qu'un raid soit commandé, laissé au Commandant
## ou résolu hors-ligne.


static var defense_power_provider: Callable


static func defense_base_ratio(race: String, level: int) -> float:
	var raid_power: float = VillageMarker.power_for(race, level)
	var defense_power: float
	if defense_power_provider.is_valid():
		defense_power = float(defense_power_provider.call())
	else:
		defense_power = EmpireTicker.total_defense_power(SaveManager.load_game().get("buildings", []))
	return CombatResolver.base_ratio(defense_power, raid_power)


## Pertes de ressources résultantes : compute_raid_loss (butin habituel du
## raid) x multiplicateur de CombatResolver.raid_loss_multiplier (0 si repoussé).
static func raid_loss_for(race: String, level: int, result: Dictionary) -> Dictionary:
	var mult: float = CombatResolver.raid_loss_multiplier(float(result["effective_ratio"]), bool(result["victory"]))
	var loss: Dictionary = {}
	if mult <= 0.0:
		return loss
	var full: Dictionary = WorldMapController.compute_raid_loss(race, level)
	for id in full:
		var amount: int = int(round(float(full[id]) * mult))
		if amount > 0:
			loss[id] = amount
	return loss


static func loss_text(loss: Dictionary) -> String:
	var parts: Array[String] = []
	for resource_id in loss:
		parts.append("%d %s" % [int(loss[resource_id]), Hud.resource_display_name(String(resource_id))])
	return ", ".join(parts) if not parts.is_empty() else Loc.t("rien de valeur")


## Applique un résultat (ResourceManager.spend) et renvoie les pertes.
static func apply_raid_result(race: String, level: int, result: Dictionary) -> Dictionary:
	SessionLog.record("apply_raid_result", {"race": race, "level": level, "result": result})
	var loss: Dictionary = raid_loss_for(race, level, result)
	if not loss.is_empty():
		ResourceManager.spend(loss)
	return loss


## Le Commandant gère seul (joueur absent, ou délai de commandement écoulé).
static func auto_raid(race: String, level: int) -> Dictionary:
	var result: Dictionary = CombatResolver.auto_battle(defense_base_ratio(race, level))
	result["loss"] = apply_raid_result(race, level, result)
	return result


## Notification "prendre le commandement" : ouvre le mini-jeu sous `host` avec
## un délai (CombatMinigameConfig.raid_command_window_seconds) au bout duquel
## le Commandant gère seul. `on_done` reçoit le résultat, dont "loss" (pertes
## déjà appliquées).
static func run_raid(host: Node, race: String, level: int, village_name: String, on_done: Callable) -> void:
	var cfg := CombatResolver.config()
	var ctx := {
		"kind": "raid",
		"title": Loc.t("Défense du Dominion"),
		"subtitle": Loc.t("Assaillants : %s") % village_name,
		"race": "raid",
		"enemy_race": race,
		"units": ArmyManager.army.duplicate(),
		"intro": Loc.t("⚠ %s lance un assaut contre votre Dominion ! Vos défenses tiendront-elles ?") % village_name,
		"ally_label": Loc.t("Vos défenses"),
		"foe_label": Loc.t("Assaillants"),
		"base_ratio": defense_base_ratio(race, level),
		"rounds": cfg.raid_rounds,
		"timeout": cfg.raid_command_window_seconds,
		"pause_tree": false,
		"weather": WeatherManager.current,
		"describe": func(result: Dictionary) -> String:
			var preview: Dictionary = raid_loss_for(race, level, result)
			if bool(result["victory"]):
				return Loc.t("Aucune perte : vos défenses ont tenu.")
			return Loc.t("Pertes : %s") % loss_text(preview),
	}
	var mg: CombatMinigame = CombatMinigame.open(host, ctx)
	mg.finished.connect(func(result: Dictionary) -> void:
		result["loss"] = apply_raid_result(race, level, result)
		if on_done.is_valid():
			on_done.call(result)
	)
