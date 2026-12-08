class_name CombatTactics
extends RefCounted

## Modèle tactique du mini-jeu de commandement : à partir des unités du joueur
## et de la composition de l'ennemi, évalue à quel point chaque manœuvre
## proposée (voir CombatScenarios) est ADAPTÉE — un score entre -1 et 1 qui
## remplace le hasard pur d'avant (le hasard ne garde qu'un léger bruit, voir
## CombatResolver.tactic_momentum).
##
## Chaque force (troupe du joueur ou camp ennemi) est résumée en "traits" :
## la part de sa puissance qui est de mêlée, à distance, volante, rapide ou
## lourde (un trait n'est pas exclusif : un Loup-Garou est mêlée ET rapide).
## Une manœuvre déclare un poids par trait pour le camp du joueur ("p") et
## pour l'ennemi ("e") : ex. "tenir la colline" est excellent avec des tireurs
## (p.ranged > 0) et pénalise un ennemi cuirassé (e.tank < 0).

const TAGS := ["melee", "ranged", "flying", "fast", "tank"]
const TAG_LABELS := {
	"melee": "combattants de mêlée",
	"ranged": "tireurs",
	"flying": "unités volantes",
	"fast": "unités rapides",
	"tank": "unités lourdes",
}
const UNIT_TRAIT_LABELS := {
	"melee": "Corps à corps",
	"ranged": "À distance",
	"flying": "Volante",
	"fast": "Rapide",
	"tank": "Lourde",
}
## Somme pondérée maximale plausible : ramène le score dans [-1, 1].
const SCORE_NORMALIZER := 1.5

## Bonus de score maximal qu'une manœuvre liée à une classe d'unité
## (CombatScenarios.choice["requires_class"], voir class_count ci-dessous) peut
## recevoir grâce au NOMBRE d'unités de cette classe présentes dans l'assaut —
## demandé : "le taux de réussite d'une décision peut prendre en compte le
## nombre d'unités de la classe demandée dont dispose le joueur". Atteint son
## plein effet à CLASS_SCALE_REFERENCE unités encore vivantes de cette classe,
## jamais au-delà (clampé) : une poignée d'unités légères ne doit pas suffire à
## garantir une "bonne" issue à elle seule, seulement l'y aider.
const CLASS_SCALE_WEIGHT := 0.35
const CLASS_SCALE_REFERENCE := 5.0
## En-dessous de cette contribution (en valeur absolue), un trait n'est pas
## cité dans le compte rendu de la manche.
const MIN_REPORTED_CONTRIBUTION := 0.12

## Composition type de chaque camp ennemi (voir enemy_profile) : des groupes
## avec leur part de la force et leurs traits. "foe" = comment en parler dans
## les textes de manche.
const CAMP_PROFILES := {
	"human": {"foe": "les humains", "groups": [
		{"name": "fantassins", "glyph": "F", "share": 0.45, "tags": ["melee"]},
		{"name": "archers", "glyph": "A", "share": 0.30, "tags": ["ranged"]},
		{"name": "hommes d'armes en armure", "glyph": "H", "share": 0.25, "tags": ["melee", "tank"]},
	]},
	"orc": {"foe": "les orcs", "groups": [
		{"name": "guerriers orcs", "glyph": "G", "share": 0.50, "tags": ["melee"]},
		{"name": "brutes cuirassées", "glyph": "B", "share": 0.25, "tags": ["melee", "tank"]},
		{"name": "chevaucheurs de loups", "glyph": "C", "share": 0.25, "tags": ["melee", "fast"]},
	]},
	"elf": {"foe": "les elfes", "groups": [
		{"name": "archers elfes", "glyph": "A", "share": 0.50, "tags": ["ranged"]},
		{"name": "lames sylvestres", "glyph": "L", "share": 0.30, "tags": ["melee", "fast"]},
		{"name": "cavaliers-faucons", "glyph": "F", "share": 0.20, "tags": ["ranged", "flying"]},
	]},
	"saurien": {"foe": "les sauriens", "groups": [
		{"name": "guerriers-lézards", "glyph": "G", "share": 0.50, "tags": ["melee"]},
		{"name": "rampants des marais", "glyph": "R", "share": 0.30, "tags": ["melee", "fast"]},
		{"name": "cuirassés des marais", "glyph": "C", "share": 0.20, "tags": ["melee", "tank"]},
	]},
	"mort_vivant": {"foe": "les morts-vivants", "groups": [
		{"name": "squelettes", "glyph": "S", "share": 0.60, "tags": ["melee"]},
		{"name": "revenants en armure", "glyph": "R", "share": 0.25, "tags": ["melee", "tank"]},
		{"name": "spectres hurlants", "glyph": "H", "share": 0.15, "tags": ["ranged", "flying"]},
	]},
	"nain": {"foe": "les nains", "groups": [
		{"name": "boucliers de fer", "glyph": "B", "share": 0.45, "tags": ["melee", "tank"]},
		{"name": "arbalétriers", "glyph": "A", "share": 0.30, "tags": ["ranged"]},
		{"name": "berserkers", "glyph": "K", "share": 0.25, "tags": ["melee"]},
	]},
	"loup_garou": {"foe": "les loups-garous", "groups": [
		{"name": "loups-garous", "glyph": "L", "share": 0.70, "tags": ["melee", "fast"]},
		{"name": "alphas", "glyph": "A", "share": 0.15, "tags": ["melee", "tank"]},
		{"name": "éclaireurs de la meute", "glyph": "E", "share": 0.15, "tags": ["fast"]},
	]},
	"sorciere": {"foe": "les sorcières", "groups": [
		{"name": "sorcières", "glyph": "S", "share": 0.50, "tags": ["ranged"]},
		{"name": "familiers ailés", "glyph": "F", "share": 0.25, "tags": ["flying", "fast"]},
		{"name": "gardes du cercle", "glyph": "G", "share": 0.25, "tags": ["melee", "tank"]},
	]},
	"demon": {"foe": "les légions infernales", "groups": [
		{"name": "légionnaires infernaux", "glyph": "L", "share": 0.35, "tags": ["melee"]},
		{"name": "démons cuirassés", "glyph": "D", "share": 0.30, "tags": ["melee", "tank"]},
		{"name": "ailés infernaux", "glyph": "A", "share": 0.20, "tags": ["ranged", "flying"]},
		{"name": "traqueurs", "glyph": "T", "share": 0.15, "tags": ["melee", "fast"]},
	]},
	"demon_king": {"foe": "les troupes du Roi Démon", "groups": [
		{"name": "garde du Roi Démon", "glyph": "G", "share": 0.35, "tags": ["melee", "tank"]},
		{"name": "légions démoniaques", "glyph": "L", "share": 0.25, "tags": ["melee"]},
		{"name": "chevaucheurs de cauchemar", "glyph": "C", "share": 0.20, "tags": ["flying", "fast"]},
		{"name": "sorciers de guerre", "glyph": "S", "share": 0.20, "tags": ["ranged", "flying"]},
	]},
}

## Repli quand le joueur n'a aucune unité à opposer (défense d'un Empire sans
## garnison) : ses murailles et ses tours.
const DEFENSE_PROFILE := {"groups": [
	{"name": "murailles", "glyph": "M", "share": 0.5, "tags": ["tank", "melee"], "count": 0},
	{"name": "tours de garde", "glyph": "T", "share": 0.5, "tags": ["ranged"], "count": 0},
]}


static func unit_tags(d: UnitData) -> Array:
	var tags: Array = []
	tags.append("ranged" if d.attack_range >= 40.0 else "melee")
	if d.is_flying:
		tags.append("flying")
	# Les manœuvres réservées à la classe Légère s'appuient sur ce trait.
	# Le seuil seul excluait Thralls et Thralls Ascendants malgré leur classe.
	if d.unit_class == "Légère" or d.move_speed >= 65.0:
		tags.append("fast")
	# La classe explicite prime sur les seuils de statistiques : le Garde
	# d'Airain est Lourde malgré ses 130 PV et 12 points de défense.
	if d.unit_class == "Lourde" or d.defense >= 20 or d.hp >= 250:
		tags.append("tank")
	return tags


static func unit_trait_names(d: UnitData) -> Array[String]:
	var names: Array[String] = []
	for tag: String in unit_tags(d):
		names.append(Loc.t(String(UNIT_TRAIT_LABELS[tag])))
	return names


## Nombre d'unités ENCORE VIVANTES d'une classe donnée (UnitData.unit_class :
## "Légère"/"Lourde"/"Distance") dans un profil déjà construit (voir
## player_profile) — lu depuis groups[i]["unit_id"]/["count"], jamais depuis
## profile["tags"] (fractions de PUISSANCE, pas des effectifs). Sert à la fois
## à FILTRER une manœuvre qui exige une classe que le joueur n'a pas du tout
## (voir CombatMinigame._show_round_content, demandé : "je ne veux plus d'une
## décision qui propose de tirer à distance si le joueur ne dispose pas
## d'unité distante") et à faire varier son SCORE (voir CLASS_SCALE_WEIGHT).
## Toujours 0 pour un profil ennemi ou de repli (CAMP_PROFILES/DEFENSE_PROFILE,
## dont les groupes n'ont pas de unit_id réel) — c'est voulu, la garnison n'a
## pas de "classe" au sens de UnitData.
static func class_count(profile: Dictionary, unit_class: String) -> int:
	var total := 0
	for g: Dictionary in profile.get("groups", []):
		var unit_id: String = String(g.get("unit_id", ""))
		if unit_id == "":
			continue
		var d: UnitData = GameData.get_unit(unit_id)
		if d != null and d.unit_class == unit_class:
			total += int(g.get("count", 0))
	return total


## Bonus de score (voir CLASS_SCALE_WEIGHT/CLASS_SCALE_REFERENCE) à ajouter au
## score d'une manœuvre dont choice["requires_class"] n'est pas vide.
static func class_scale_bonus(profile: Dictionary, unit_class: String) -> float:
	if unit_class == "":
		return 0.0
	var n: int = class_count(profile, unit_class)
	return clampf(float(n) / CLASS_SCALE_REFERENCE, 0.0, 1.0) * CLASS_SCALE_WEIGHT


static func unit_weight(d: UnitData) -> float:
	var dps: float = float(d.damage) / d.attack_interval if d.attack_interval > 0.0 else 0.0
	return sqrt(maxf(float(d.hp) * dps, 1.0))


## Profil d'une troupe du joueur (dictionnaire unit_id -> effectif) : groupes
## par type d'unité (couleur/glyphe de l'unité, part = part de puissance) et
## fractions par trait.
static func player_profile(units: Dictionary) -> Dictionary:
	var groups: Array = []
	var total := 0.0
	for unit_id in units:
		var d: UnitData = GameData.get_unit(String(unit_id))
		var count: int = int(units[unit_id])
		if d == null or count <= 0:
			continue
		var w: float = unit_weight(d) * float(count)
		total += w
		groups.append({"name": d.display_name, "glyph": d.icon_text, "color": d.color, "share": w, "count": count, "tags": unit_tags(d), "unit_id": String(unit_id)})
	if groups.is_empty():
		return _finalize(DEFENSE_PROFILE["groups"].duplicate(true), "")
	for g: Dictionary in groups:
		g["share"] = float(g["share"]) / total
	groups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["share"]) > float(b["share"]))
	return _finalize(groups, "")


static func enemy_profile(race: String) -> Dictionary:
	var info: Dictionary = CAMP_PROFILES.get(race, CAMP_PROFILES["human"])
	var groups: Array = (info["groups"] as Array).duplicate(true)
	return _finalize(groups, String(info["foe"]))


static func _finalize(groups: Array, foe: String) -> Dictionary:
	# "remaining" (voir apply_enemy_losses/refresh_tags) : part encore vivante
	# du groupe, 1.0 au début d'une bataille toute neuve — jamais persisté
	# d'une bataille à l'autre, ces profils sont reconstruits à chaque fois.
	for g: Dictionary in groups:
		g["remaining"] = 1.0
	var profile: Dictionary = {"groups": groups, "tags": {}, "foe": foe}
	refresh_tags(profile)
	return profile


## Recalcule profile["tags"] à partir des parts RESTANTES de chaque groupe
## (share x remaining) plutôt que de leur part d'origine — appelé après
## apply_enemy_losses pour qu'un groupe entamé ou anéanti pèse moins (ou plus
## du tout) sur le calcul des manœuvres suivantes : des archers déjà décimés
## ne rendent plus une manœuvre "tenir la crête" aussi payante qu'au premier
## round.
static func refresh_tags(profile: Dictionary) -> void:
	var fractions: Dictionary = {}
	for tag in TAGS:
		fractions[tag] = 0.0
	for g: Dictionary in profile["groups"]:
		var alive_share: float = float(g["share"]) * float(g.get("remaining", 1.0))
		for tag in g["tags"]:
			fractions[tag] = float(fractions[tag]) + alive_share
	profile["tags"] = fractions


## Répartit `total_loss` (fraction de la force ADVERSE D'ORIGINE, voir
## CombatResolver.round_enemy_loss_fraction) entre ses groupes encore vivants,
## au prorata de leur EXPOSITION à la manœuvre choisie — un groupe dont les
## traits sont directement visés par les poids "e" de `choice` encaisse le
## plus gros des pertes, jamais une simple moyenne uniforme sur toute l'armée
## adverse. Renvoie {nom_du_groupe: perte infligée CE tour, en fraction DE CE
## GROUPE} pour les groupes réellement touchés — sert au compte rendu de
## manche (voir CombatMinigame).
static func apply_enemy_losses(profile: Dictionary, choice: Dictionary, total_loss: float) -> Dictionary:
	var hit: Dictionary = {}
	if total_loss <= 0.0:
		return hit
	var weights_e: Dictionary = choice.get("e", {})
	var exposures: Array[float] = []
	var sum_exposure := 0.0
	for g: Dictionary in profile["groups"]:
		var alive: float = float(g["share"]) * float(g.get("remaining", 1.0))
		if alive <= 0.0:
			exposures.append(0.0)
			continue
		var exposure := 0.0
		for tag in g["tags"]:
			exposure += maxf(0.0, float(weights_e.get(tag, 0.0)))
		# Plancher (0.15) : même un groupe non spécifiquement visé par cette
		# manœuvre encaisse un minimum d'attrition générale — aucun groupe
		# n'est totalement épargné juste parce que la manœuvre visait
		# ailleurs.
		exposure = maxf(exposure, 0.15) * alive
		exposures.append(exposure)
		sum_exposure += exposure
	if sum_exposure <= 0.0:
		return hit
	for i in range(profile["groups"].size()):
		var g: Dictionary = profile["groups"][i]
		var alive: float = float(g["share"]) * float(g.get("remaining", 1.0))
		if alive <= 0.0:
			continue
		var share_of_loss: float = total_loss * (exposures[i] / sum_exposure)
		var remaining: float = float(g.get("remaining", 1.0))
		var delta: float = clampf(share_of_loss / float(g["share"]), 0.0, remaining)
		if delta > 0.0001:
			g["remaining"] = remaining - delta
			hit[String(g["name"])] = delta / remaining
	refresh_tags(profile)
	return hit


## Évalue une manœuvre (dictionnaire de CombatScenarios avec "p"/"e") :
## {"score": [-1, 1], "parts": [{"side": "p"|"e", "tag", "value"}...]} triées
## par importance décroissante.
static func score_choice(choice: Dictionary, player: Dictionary, enemy: Dictionary) -> Dictionary:
	var parts: Array = []
	var total := 0.0
	for side in ["p", "e"]:
		var fractions: Dictionary = (player if side == "p" else enemy)["tags"]
		var weights: Dictionary = choice.get(side, {})
		for tag in weights:
			var value: float = float(weights[tag]) * float(fractions.get(tag, 0.0))
			total += value
			parts.append({"side": side, "tag": String(tag), "value": value})
	parts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(float(a["value"])) > absf(float(b["value"])))
	return {"score": clampf(total / SCORE_NORMALIZER, -1.0, 1.0), "parts": parts}


## Cite les types encore présents qui portent le trait, par ordre de part
## de puissance. Un seul nom masquait les Gardes d'Airain lorsque les
## Seigneurs Thralls dominaient la troupe.
static func _group_names_for_tag(profile: Dictionary, tag: String) -> String:
	var matching: Array[Dictionary] = []
	for g: Dictionary in profile["groups"]:
		if (g["tags"] as Array).has(tag) and float(g.get("remaining", 1.0)) > 0.0 and int(g.get("count", 1)) > 0:
			matching.append(g)
	matching.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["share"]) > float(b["share"]))
	var names: Array[String] = []
	for index in range(matching.size()):
		names.append(Loc.t(String(matching[index]["name"])))
	if names.size() == 1:
		return names[0]
	if names.size() == 2:
		return "%s et %s" % [names[0], names[1]]
	if names.size() > 2:
		var last_name: String = names.pop_back()
		return "%s et %s" % [", ".join(names), last_name]
	return ""


## Compte rendu lisible d'une manœuvre : pourquoi elle a bien ou mal
## fonctionné compte tenu des unités en présence.
static func explain(choice: Dictionary, evaluation: Dictionary, player: Dictionary, enemy: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	# Un trait clé de la manœuvre que le joueur n'a quasiment pas.
	var key_tag := ""
	var key_weight := 0.0
	for tag in choice.get("p", {}):
		var w: float = float(choice["p"][tag])
		if w > key_weight:
			key_weight = w
			key_tag = String(tag)
	if key_weight >= 0.6:
		var key_frac: float = float(player["tags"].get(key_tag, 0.0))
		# Distinction "aucun" (zéro pile) / "presque aucun" (une poignée, mais
		# pas zéro) — signalé : les deux étaient confondus sous "presque
		# aucun", faux quand le joueur n'en avait STRICTEMENT aucun(e).
		if key_frac <= 0.0001:
			lines.append(Loc.t("Vous n'aviez aucun(e) %s pour exploiter cette manœuvre.") % Loc.t(String(TAG_LABELS[key_tag])))
		elif key_frac < 0.1:
			lines.append(Loc.t("Vous n'aviez presque aucun(e) %s pour exploiter cette manœuvre.") % Loc.t(String(TAG_LABELS[key_tag])))
	var shown := 0
	for part: Dictionary in evaluation["parts"]:
		if shown >= 2 or absf(float(part["value"])) < MIN_REPORTED_CONTRIBUTION:
			break
		var tag: String = String(part["tag"])
		var positive: bool = float(part["value"]) > 0.0
		if String(part["side"]) == "p":
			var unit_name: String = _group_names_for_tag(player, tag)
			var label: String = Loc.t(String(TAG_LABELS[tag])) + (" (%s)" % unit_name if unit_name != "" else "")
			lines.append((Loc.t("Vos %s ont tiré parti de la manœuvre.") if positive else Loc.t("Vos %s étaient mal adaptés à la manœuvre.")) % label)
		else:
			var foe_name: String = _group_names_for_tag(enemy, tag)
			if foe_name == "":
				foe_name = Loc.t(String(TAG_LABELS[tag]))
			lines.append((Loc.t("Leurs %s se sont retrouvés exposés.") if positive else Loc.t("Leurs %s ont tenu bon face à la manœuvre.")) % foe_name)
		shown += 1
	return lines
