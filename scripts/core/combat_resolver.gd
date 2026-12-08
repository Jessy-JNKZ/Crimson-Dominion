class_name CombatResolver
extends RefCounted

## Logique PURE (sans UI ni Node) de résolution d'un affrontement : rapport de
## force de base, momentum du mini-jeu de commandement, rapport effectif,
## tirage victoire/défaite, pertes. Partagée par CombatMinigame (commandement
## du joueur), VillageMarker/WorldMapTicker (Commandant automatique) et la
## défense de l'Empire (voir CombatFlow). Tous les réglages viennent de
## CombatMinigameConfig.

const CONFIG_PATH := "res://data/combat/combat_minigame_default.tres"

static var _config: CombatMinigameConfig


static func config() -> CombatMinigameConfig:
	if _config == null:
		_config = load(CONFIG_PATH) as CombatMinigameConfig
		if _config == null:
			_config = CombatMinigameConfig.new()
	return _config


## Même formule que WorldMapController._selection_stats (puissance = racine de
## PV totaux x dégâts/s totaux x bonus nocturne) pour qu'une troupe pèse ici
## exactement ce que le panneau du campement annonce.
static func units_power(units: Dictionary) -> float:
	var total_hp := 0.0
	var total_dps := 0.0
	for unit_id in units:
		var d: UnitData = GameData.get_unit(String(unit_id))
		if d == null:
			continue
		var count: int = int(units[unit_id])
		total_hp += float(d.hp) * count
		if d.attack_interval > 0.0:
			total_dps += (float(d.damage) / d.attack_interval) * count * TechManager.troop_damage_multiplier()
	return sqrt(total_hp * total_dps * TimeManager.night_multiplier())


static func base_ratio(player_power: float, enemy_power: float) -> float:
	var n: float = config().power_exponent
	var p: float = pow(maxf(player_power, 0.0), n)
	var c: float = pow(maxf(enemy_power, 0.0), n)
	if p + c <= 0.0:
		return 0.5
	return p / (p + c)


static func rounds_for(race: String) -> int:
	return maxi(1, int(config().rounds_by_race.get(race, config().default_rounds)))


## Momentum d'une manœuvre : score tactique (voir CombatTactics.score_choice,
## dans [-1, 1]) x tactic_scale + un bruit dont l'amplitude dépend du risque de
## la manœuvre (0 prudent, 1 équilibré, 2 audacieux).
static func tactic_momentum(score: float, risk: int, rng: RandomNumberGenerator = null) -> float:
	var c := config()
	var amp: float = [c.noise_cautious, c.noise_balanced, c.noise_bold][clampi(risk, 0, 2)]
	var noise: float = rng.randf_range(-amp, amp) if rng != null else randf_range(-amp, amp)
	return score * c.tactic_scale + noise


static func swing(momentum: float) -> float:
	var c := config()
	return c.max_swing * tanh(momentum / c.k)


static func effective_ratio(base: float, momentum: float) -> float:
	var c := config()
	return clampf(base + swing(momentum), c.ratio_min, c.ratio_max)


## Avantage TACTIQUE seul (voir CombatMinigame.AdvantageBar) — le momentum
## normalisé en [0, 1] via swing(), PAS le rapport de force de base (déjà
## affiché à part) : 0.5 tant qu'aucune manœuvre n'a encore penché la
## bataille, quel que soit l'écart de puissance de départ entre les deux
## camps. 0 = avantage ennemi maximal, 1 = avantage du joueur maximal.
static func tactical_advantage(momentum: float) -> float:
	var c := config()
	return clampf(0.5 + swing(momentum) / (2.0 * c.max_swing), 0.0, 1.0)


## Dictionnaire résultat unique, utilisé partout (mini-jeu, automatique,
## application côté campement/raid) : victory, base_ratio, momentum, swing,
## effective_ratio, loss_fraction, commanded, verdict.
static func make_result(base: float, momentum: float, commanded: bool, rng: RandomNumberGenerator = null) -> Dictionary:
	var eff: float = effective_ratio(base, momentum)
	var roll: float = rng.randf() if rng != null else randf()
	var win: bool = roll < eff
	return {
		"victory": win,
		"base_ratio": base,
		"momentum": momentum,
		"swing": swing(momentum),
		"effective_ratio": eff,
		# Tirage au sort lui-même (voir CombatMinigame.AdvantageBar.roll,
		# demandé : "d'où provient ce problème ?" — le repère qui matérialise
		# concrètement où il est tombé, plutôt qu'un pourcentage seul difficile
		# à concilier avec une défaite malgré l'avantage).
		"roll": roll,
		"loss_fraction": loss_fraction(eff, win),
		"commanded": commanded,
		"verdict": verdict(eff, win),
	}


## Le Commandant gère seul : aucun momentum, tirage sur le rapport de base.
static func auto_battle(base: float, rng: RandomNumberGenerator = null) -> Dictionary:
	return make_result(base, 0.0, false, rng)


static func loss_fraction(effective: float, victory: bool) -> float:
	var c := config()
	if victory:
		return lerpf(c.victory_loss_min, c.victory_loss_max, clampf((1.0 - effective) / 0.5, 0.0, 1.0))
	return lerpf(c.defeat_loss_min, c.defeat_loss_max, clampf(1.0 - effective, 0.0, 1.0))


static func raid_loss_multiplier(effective: float, victory: bool) -> float:
	if victory:
		return 0.0
	return lerpf(config().raid_loss_mult_min, 1.0, clampf(1.0 - effective, 0.0, 1.0))


## "crushing_victory" | "costly_victory" | "defeat_despite_advantage" | "defeat"
static func verdict(effective: float, victory: bool) -> String:
	if victory:
		return "crushing_victory" if effective >= 0.75 else "costly_victory"
	return "defeat_despite_advantage" if effective >= 0.5 else "defeat"


static func loss_count(alive: int, fraction: float) -> int:
	return clampi(int(round(fraction * float(alive))), 0, alive)


## Alias pour les anciens appelants : l'affichage et les pertes réellement
## appliquées utilisent le même arrondi. TroopBar vide complètement chaque
## segment déjà compté comme mort.
static func visible_loss_count(alive: int, fraction: float) -> int:
	return loss_count(alive, fraction)


## Répartit un budget de dégâts (en équivalents PV d'unités) entre tous les
## survivants. Une unité sollicitée par un trait négatif de la manœuvre est
## davantage exposée ; un trait positif la protège. Le surplus d'une unité
## tombée est redistribué, sans dépendre de sa place dans la barre.
static func apply_tactical_damage(units: Array[Dictionary], choice: Dictionary, fraction: float) -> void:
	var budget: float = maxf(0.0, fraction) * float(units.size())
	var weights: Array[float] = []
	var player_weights: Dictionary = choice.get("p", {})
	for unit: Dictionary in units:
		var weight: float = 1.0
		var data: UnitData = GameData.get_unit(String(unit["id"]))
		if data != null:
			for tag: String in CombatTactics.unit_tags(data):
				var influence: float = float(player_weights.get(tag, 0.0))
				weight *= clampf(1.0 - influence * 0.65, 0.25, 2.5)
		weights.append(weight)
	for _pass in range(units.size()):
		if budget <= 0.00001:
			break
		var sum_weights: float = 0.0
		for i in range(units.size()):
			if float(units[i]["hp"]) > 0.00001:
				sum_weights += weights[i]
		if sum_weights <= 0.0:
			break
		var spent: float = 0.0
		for i in range(units.size()):
			var unit: Dictionary = units[i]
			if float(unit["hp"]) <= 0.00001:
				continue
			var hit: float = minf(float(unit["hp"]), budget * weights[i] / sum_weights)
			unit["hp"] = maxf(0.0, float(unit["hp"]) - hit)
			spent += hit
		budget -= spent


static func dead_unit_count(units: Array[Dictionary]) -> int:
	var dead: int = 0
	for unit: Dictionary in units:
		if float(unit["hp"]) <= 0.00001:
			dead += 1
	return dead


## Applique les PV affichés pendant un assaut commandé au roster sauvegardé.
## Les listes sont groupées par type, dans le même ordre que les unités
## encore vivantes au début du combat.
static func apply_tactical_hp_to_roster(roster: Array, hp_by_type: Dictionary) -> int:
	var offsets: Dictionary = {}
	var dead: int = 0
	for entry: Dictionary in roster:
		if float(entry["hp"]) <= 0.0:
			continue
		var id: String = String(entry["unit_id"])
		var index: int = int(offsets.get(id, 0))
		offsets[id] = index + 1
		var values: Array = hp_by_type.get(id, [])
		if index >= values.size():
			continue
		var fraction: float = clampf(float(values[index]), 0.0, 1.0)
		entry["hp"] = minf(float(entry["hp"]), float(entry["max_hp"]) * fraction)
		if float(entry["hp"]) <= 0.00001:
			entry["hp"] = 0.0
			ArmyManager.remove_deployed_unit_permanently(id, 1)
			dead += 1
	return dead


## Retire au hasard loss_count(...) unités encore en vie du roster (entrées
## {"unit_id","hp","max_hp"}, même forme pour VillageMarker et WorldMapTicker) :
## chacune est perdue pour de bon (Population). Renvoie le nombre retiré.
static func apply_losses_to_roster(roster: Array, fraction: float, casualty_order: Array = []) -> int:
	var alive: Array = []
	for entry: Variant in roster:
		if float((entry as Dictionary)["hp"]) > 0.0:
			alive.append(entry)
	var count: int = loss_count(alive.size(), fraction)
	if casualty_order.is_empty():
		alive.shuffle()
	else:
		var ordered: Array = []
		for id in casualty_order:
			for entry in alive:
				if String(entry["unit_id"]) == String(id):
					ordered.append(entry)
					alive.erase(entry)
					break
		ordered.append_array(alive)
		alive = ordered
	for i in range(count):
		var e: Dictionary = alive[i]
		e["hp"] = 0.0
		ArmyManager.remove_deployed_unit_permanently(String(e["unit_id"]), 1)
	return count


## Part de la troupe perdue pendant UNE manche jouée en commandant : d'autant
## plus faible quand la manœuvre est adaptée ET le rapport de force favorable.
## Une victoire écrasante avec de bons choix peut se terminer sans mort.
static func round_loss_fraction(score: float, rounds: int, effective: float = 0.5) -> float:
	var quality: float = clampf((score + 1.0) * 0.5, 0.0, 1.0)
	var tactical_factor: float = lerpf(1.0, 0.08, quality)
	if score >= 0.2:
		tactical_factor *= 0.75
	var advantage: float = clampf((effective - 0.5) / 0.48, 0.0, 1.0)
	var advantage_factor: float = lerpf(1.0, 0.22, advantage)
	return config().victory_loss_max * tactical_factor * advantage_factor / float(maxi(rounds, 1))


## Symétrique de round_loss_fraction, côté ADVERSE (voir CombatTactics.
## apply_enemy_losses, qui répartit ce total entre ses groupes) : d'autant
## PLUS élevé que la manœuvre était bien adaptée (quality proche de 1) — une
## excellente manœuvre coûte peu au joueur ET fait mal à l'ennemi, une
## mauvaise l'inverse.
static func round_enemy_loss_fraction(score: float, rounds: int) -> float:
	var quality: float = clampf((score + 1.0) * 0.5, 0.0, 1.0)
	return config().enemy_round_loss_max * lerpf(0.08, 1.0, quality) / float(maxi(rounds, 1))


## Pertes adverses totales pour une bataille résolue SANS manche jouée (voir
## CombatMinigame._on_delegate_pressed/timeout) : appliquée en une seule fois
## (voir CombatTactics.apply_enemy_losses avec un choix vide) plutôt que
## manche par manche, pour que l'écran de résultat reste cohérent même quand
## le joueur a laissé le Commandant gérer.
static func delegated_enemy_loss_fraction(effective: float, victory: bool) -> float:
	if victory:
		return lerpf(0.35, 0.85, clampf(effective, 0.0, 1.0))
	return lerpf(0.05, 0.2, clampf(effective, 0.0, 1.0))


## Pertes finales d'une bataille commandée : les pertes déjà subies manche après
## manche (`accumulated`) — bornées aux pertes maximales d'une victoire,
## sans minimum forcé si le joueur a bien commandé. En défaite, le minimum
## de la formule de défaite reste appliqué.
static func commanded_loss_fraction(accumulated: float, effective: float, victory: bool) -> float:
	var c := config()
	if victory:
		return clampf(accumulated, 0.0, c.victory_loss_max)
	return maxf(accumulated, loss_fraction(effective, false))
