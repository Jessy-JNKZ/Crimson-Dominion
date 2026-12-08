extends Node

## Autoload "WeatherManager". Météo de la Carte du monde : un état global
## partagé (comme TimeManager pour l'heure), qui change spontanément à
## intervalles irréguliers selon une table de transition pondérée — jamais du
## pur hasard uniforme (voir TRANSITIONS) pour que la pluie précède plus
## souvent l'orage qu'elle ne lui succède, et que le beau temps reste l'état
## le plus fréquent/stable.
##
## Sert deux écrans : l'effet visuel plein écran de la Carte du monde (voir
## world_weather_overlay.gd, instancié par WorldMapController comme le filtre
## nocturne night_tint.gd) ET, DIRECTEMENT, la météo du mini-jeu d'assaut (voir
## VillageMarker.battle_context/WorldMapTicker.build_assault_context/
## CombatFlow.run_raid, qui lisent `current` au moment où un affrontement
## s'ouvre) — demandé : "la météo du mini jeu d'assault sera directement liée
## à la météo sur la map".

signal weather_changed(weather: String)

const SUNNY := "sunny"
const RAIN := "rain"
const STORM := "storm"
const FOG := "fog"
const ALL := [SUNNY, RAIN, STORM, FOG]

## Probabilité de transition VERS chaque état DEPUIS l'état courant (clé
## absente = 0) — volontairement asymétrique : un orage retombe presque
## toujours en pluie plutôt que de repasser au beau temps d'un coup, et la
## pluie mène plus souvent à l'orage que le beau temps directement.
const TRANSITIONS := {
	"sunny": {"sunny": 0.55, "rain": 0.25, "fog": 0.15, "storm": 0.05},
	"rain": {"rain": 0.35, "sunny": 0.30, "storm": 0.25, "fog": 0.10},
	"storm": {"storm": 0.30, "rain": 0.50, "sunny": 0.20},
	"fog": {"fog": 0.35, "sunny": 0.45, "rain": 0.20},
}

## Un contrôle de transition toutes les CHECK_SECONDS secondes RÉELLES — pas à
## chaque tick d'heure de TimeManager (trop fréquent, la météo semblerait
## erratique) ni une seule fois par jour in-game (trop rare pour qu'un joueur
## en voie varier plusieurs pendant une même session de jeu).
const CHECK_SECONDS := 90.0

var current: String = SUNNY


func _ready() -> void:
	var t := Timer.new()
	t.wait_time = CHECK_SECONDS
	t.autostart = true
	add_child(t)
	t.timeout.connect(_maybe_transition)


func _maybe_transition() -> void:
	var table: Dictionary = TRANSITIONS.get(current, TRANSITIONS[SUNNY])
	var roll: float = randf()
	var acc: float = 0.0
	for weather in ALL:
		acc += float(table.get(weather, 0.0))
		if roll <= acc:
			_set_weather(String(weather))
			return


func _set_weather(weather: String) -> void:
	if weather == current:
		return
	current = weather
	weather_changed.emit(current)


## "" = pas de terrain forcé dans le mini-jeu (voir CombatScenarios.draw) —
## seuls rain/storm/fog ont un scénario dédié ; le beau temps laisse le tirage
## habituel, sans contrainte météo.
func battle_terrain_hint() -> String:
	return current if current in [RAIN, STORM, FOG] else ""


func reset() -> void:
	current = SUNNY


func to_save_dict() -> Dictionary:
	return {"current": current}


func load_from_dict(d: Dictionary) -> void:
	current = String(d.get("current", SUNNY))
	if not ALL.has(current):
		current = SUNNY
