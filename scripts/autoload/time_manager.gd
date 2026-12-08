extends Node

## Autoload "TimeManager". Horloge du jeu : une journée in-game dure
## DAY_CYCLE_SECONDS de temps réel (24 "heures" in-game réparties dessus),
## la nuit couvrant NIGHT_START_HOUR -> NIGHT_END_HOUR. Autoload indépendant
## de la scène (comme ResourceManager/GuildManager) : tourne en continu quelle
## que soit la scène active (Empire, Carte du monde), pour que l'heure et le
## jour/nuit restent cohérents en changeant de scène.
##
## Thème vampirique : la nuit reste la période "forte" du Dominion (voir
## night_multiplier) — production ET dégâts de troupe à l'assaut augmentés de
## 50%, voir Building.production_per_min/ResourceNode._current_rate_per_min/
## EmpireTicker.production_per_min_for_entry/VillageMarker.troop_dps.

signal is_night_changed(is_night: bool)
signal hour_changed(hour: float)
## Émis quand `hour` boucle de 24h à 0h (voir _on_tick). La Guilde utilise
## désormais son propre délai entre contrats ; le cycle jour/nuit reste fixe.
signal day_changed(day: int)

## Une journée complète (24h in-game) dure 10 minutes réelles.
const DAY_CYCLE_SECONDS := 600.0
const HOURS_PER_DAY := 24.0
const SECONDS_PER_HOUR := DAY_CYCLE_SECONDS / HOURS_PER_DAY

## Nuit de 20h à 6h (10h in-game), jour de 6h à 20h (14h) — la nuit reste la
## période "active" (déplacements) mais pas la majorité du cycle.
const NIGHT_START_HOUR := 20.0
const NIGHT_END_HOUR := 6.0

## Démarre en pleine nuit : la toute première session ne doit pas obliger le
## joueur à attendre pour comprendre/tester le déplacement de troupes.
var hour: float = 22.0
var day: int = 0
var _was_night: bool = true

## Horodatage (Unix) auquel CE PROCESS a démarré — jamais persisté (recalculé
## à chaque lancement de l'application, contrairement aux horodatages
## sauvegardés comme empire_last_tick_unix/world_map.last_tick_unix) : sert à
## borner tout rattrapage de temps écoulé (EmpireTicker.tick/
## WorldMapController._catch_up_elapsed, voir clamp_elapsed_to_session) au
## temps RÉELLEMENT passé avec le jeu ouvert cette session, jamais au temps
## où il était fermé (demandé : "je ne veux pas que le temps hors jeu soit
## décompté").
var _process_start_unix: float = 0.0


func _ready() -> void:
	_process_start_unix = Time.get_unix_time_from_system()
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	add_child(t)
	t.timeout.connect(_on_tick)


## Borne `elapsed` (secondes, calculé à partir d'un horodatage SAUVEGARDÉ) au
## temps réellement passé avec le jeu ouvert depuis le lancement de cette
## session (voir _process_start_unix) — sans cela, un horodatage sauvegardé
## largement antérieur au lancement de l'application (le jeu est resté fermé
## entre-temps) ferait porter le rattrapage sur TOUT ce temps hors jeu.
## N'affecte PAS un appel normal pendant que l'application tourne déjà
## (Carte du monde <-> Empire) : l'horodatage sauvegardé y est alors déjà
## récent, l'`elapsed` naturel reste sous ce plafond et n'est jamais réduit.
func clamp_elapsed_to_session(elapsed: float) -> float:
	var max_elapsed: float = maxf(0.0, Time.get_unix_time_from_system() - _process_start_unix)
	return minf(elapsed, max_elapsed)


func _on_tick() -> void:
	var prev_hour: float = hour
	hour = fmod(hour + 1.0 / SECONDS_PER_HOUR, HOURS_PER_DAY)
	hour_changed.emit(hour)
	if hour < prev_hour:
		day += 1
		day_changed.emit(day)
	var night: bool = is_night()
	if night != _was_night:
		_was_night = night
		is_night_changed.emit(night)


## Temps réel restant avant le prochain passage à 0h (voir day_changed).
## Sert aussi à migrer les anciennes sauvegardes de la Guilde vers son
## compteur indépendant.
func seconds_until_next_day() -> float:
	return (HOURS_PER_DAY - hour) * SECONDS_PER_HOUR


## Version paramétrée de is_night(), à une heure quelconque plutôt que
## l'heure ACTUELLE (`hour`) — voir average_night_multiplier ci-dessous, qui
## doit évaluer si une heure passée (reconstruite, pas vécue) tombait de nuit
## ou de jour. is_night() délègue désormais ici avec `hour` pour ne garder
## qu'une seule version de la règle.
func is_night_at(at_hour: float) -> bool:
	if NIGHT_START_HOUR > NIGHT_END_HOUR:
		return at_hour >= NIGHT_START_HOUR or at_hour < NIGHT_END_HOUR
	return at_hour >= NIGHT_START_HOUR and at_hour < NIGHT_END_HOUR


func is_night() -> bool:
	return is_night_at(hour)


## Multiplicateur jour/nuit (demandé) : +50% la nuit, -25% le jour, appliqué
## à la production de l'Empire ET aux dégâts d'une troupe du joueur en plein
## assaut selon is_night() — voir les appelants cités dans le commentaire
## d'en-tête. Le débuff diurne (DAY_PENALTY_MULT, était 1.0 — aucun
## malus) est nouveau : sans lui, le bonus nocturne n'était qu'un avantage
## pur plutôt qu'un VRAI cycle jour/nuit à deux tranchants.
const NIGHT_BONUS_MULT := 1.5
const DAY_PENALTY_MULT := 0.75

## Version paramétrée de night_multiplier(), voir is_night_at ci-dessus pour
## le même raisonnement.
func night_multiplier_at(at_hour: float) -> float:
	return NIGHT_BONUS_MULT if is_night_at(at_hour) else DAY_PENALTY_MULT


func night_multiplier() -> float:
	return night_multiplier_at(hour)


## Heure (0-24) de la prochaine frontière jour/nuit strictement après
## `from_hour` — suppose NIGHT_END_HOUR < NIGHT_START_HOUR (vrai aujourd'hui :
## 6h puis 20h), donc au plus deux frontières par jour in-game. Boucle sur la
## première frontière du lendemain (NIGHT_END_HOUR) si `from_hour` est déjà
## après la dernière du jour courant.
func _next_boundary_hour(from_hour: float) -> float:
	for boundary in [NIGHT_END_HOUR, NIGHT_START_HOUR]:
		if boundary > from_hour:
			return boundary
	return NIGHT_END_HOUR


## Secondes RÉELLES jusqu'à la prochaine frontière jour/nuit après
## `from_hour` (qui n'est pas forcément l'heure actuelle, voir
## average_night_multiplier ci-dessous) — même conversion que
## seconds_until_next_day, mais sur la frontière jour/nuit la plus proche
## plutôt que sur minuit.
func seconds_until_period_change_from(from_hour: float) -> float:
	var boundary: float = _next_boundary_hour(from_hour)
	var hours_left: float = (boundary - from_hour) if boundary > from_hour else (HOURS_PER_DAY - from_hour) + boundary
	return hours_left * SECONDS_PER_HOUR


## Multiplicateur jour/nuit MOYEN, pondéré par le temps réellement passé de
## chaque côté pendant les `elapsed` dernières secondes menant à l'heure
## ACTUELLE (`hour`) — pour un rattrapage hors-ligne (EmpireTicker/
## WorldMapTicker) qui ne doit pas appliquer un simple instantané de
## night_multiplier() à toute une absence pouvant couvrir plusieurs cycles
## complets. Bug corrigé (signalé à l'audit) : un cycle jour/nuit complet ne
## dure que DAY_CYCLE_SECONDS (10 minutes réelles) — sans cette moyenne, un
## retour au hasard en pleine nuit ou en plein jour après une longue absence
## appliquait ×1.5 ou ×0.75 à TOUTE la durée rattrapée d'un coup, jusqu'à
## ±42% d'écart par rapport à la moyenne réellement alternée pendant
## l'absence. Reconstruit l'heure de départ (`elapsed` avant l'heure
## actuelle) puis avance par segments bornés à chaque frontière jour/nuit,
## comme VillageMarker.fast_forward le fait déjà pour le combat par
## segments bornés à chaque mort d'unité.
func average_night_multiplier(elapsed: float) -> float:
	if elapsed <= 0.0:
		return night_multiplier()
	var remaining: float = elapsed
	var cur_hour: float = fposmod(hour - elapsed / SECONDS_PER_HOUR, HOURS_PER_DAY)
	var weighted_sum: float = 0.0
	# Garde-fou : au plus 2 frontières par cycle de 24h in-game, plus une
	# marge — n'a jamais besoin d'être atteint (`elapsed` est déjà borné par
	# clamp_elapsed_to_session ailleurs), simple filet contre une boucle
	# interminable si cette hypothèse changeait un jour.
	var safety: int = int(ceil(elapsed / (DAY_CYCLE_SECONDS / 2.0))) + 4
	while remaining > 0.0 and safety > 0:
		safety -= 1
		var seg: float = minf(remaining, seconds_until_period_change_from(cur_hour))
		if seg <= 0.0:
			break
		weighted_sum += night_multiplier_at(cur_hour) * seg
		cur_hour = fposmod(cur_hour + seg / SECONDS_PER_HOUR, HOURS_PER_DAY)
		remaining -= seg
	return weighted_sum / elapsed


## "23:45" — voir Hud/WorldMapController pour l'affichage dans la barre du
## haut, et _sun_moon_icon pour l'icône jour/nuit qui l'accompagne.
func formatted_time() -> String:
	var h: int = int(hour)
	var m: int = int((hour - float(h)) * 60.0)
	return "%02d:%02d" % [h, m]


func reset() -> void:
	hour = 22.0
	day = 0
	_was_night = true


func to_save_dict() -> Dictionary:
	return {"hour": hour, "day": day}


func load_from_dict(d: Dictionary) -> void:
	hour = float(d.get("hour", 22.0))
	day = int(d.get("day", 0))
	_was_night = is_night()
