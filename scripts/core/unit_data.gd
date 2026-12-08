class_name UnitData
extends Resource

## Données statiques d'une unité entraînable (Crypte des Thralls).

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var color: Color = Color(0.5, 0.5, 0.5)
@export var icon_text: String = "?"

@export var cost_blood: int = 0
@export var cost_bone_dust: int = 0
@export var train_seconds: float = 10.0
@export var housing_space: int = 1

@export var hp: int = 50
@export var damage: int = 10
@export var defense: int = 0
@export var attack_interval: float = 1.0
@export var move_speed: float = 60.0
@export var attack_range: float = 18.0
@export var is_flying: bool = false

@export var unlock_throne_level: int = 1
@export var unlock_flag: String = ""
@export var unlock_tech: String = "" # id de TechData requis, ou ""

## Rôle tactique affiché sur la fiche d'unité (voir UnitInfoWindow) — attribué
## à la main plutôt que dérivé des stats, pour rester un choix de design
## explicite : "Légère" (rapide, PV/Défense faibles), "Lourde" (PV/Défense
## élevés, corps-à-corps), "Distance" (portée d'attaque longue, souvent
## fragile). Orthogonal à is_flying (déjà géré séparément, affiché à part sur
## la fiche) : une unité peut très bien être "Distance" ET volante (ex.
## Ailenoire). Sert de base à un futur système d'efficacité par rôle dans le
## mini-jeu d'assaut, en plus des synergies nominatives ci-dessous.
@export_enum("Légère", "Lourde", "Distance") var unit_class: String = "Légère"

## Id de BuildingData qui entraîne CETTE unité (voir GameData.trainable_units)
## — un bâtiment peut en entraîner plusieurs (ex. le Cercle d'Invocation
## forme les 3 invocations ultimes), mais chaque unité n'a qu'UN seul
## bâtiment d'origine. Signalé : un bâtiment proposait auparavant TOUTES les
## unités débloquées, y compris celles d'un tout autre bâtiment.
@export var trained_by: String = ""

## Ressource RARE additionnelle exigée pour l'exhumation (voir
## ArmyManager.train_cost) — en plus de cost_blood/cost_bone_dust, jamais à
## leur place. "" = aucune (toutes les unités sauf les 3 invocations ultimes,
## voir dread_progenitor/void_wraith/adamant_colossus, qui consomment
## respectivement Mithril/Obsidienne/Adamantine).
@export var summon_resource_id: String = ""
@export var summon_resource_amount: int = 0

## Sang spécial exigé pour l'exhumation (voir ArmyManager.train_cost), EN
## PLUS de cost_blood/cost_bone_dust — demandé : "pour la production des
## unités, il faille du sang correspondant" (loup_garou -> Sang de Loup-Garou,
## banshee -> Sang d'Elfe, etc.). "" = aucun (le Thrall de base et les 3
## invocations ultimes, déjà gardées par summon_resource_id ci-dessus, n'en
## demandent pas). Obtenu par raid de campement (voir VillageMarker) ou
## désormais par rituel à l'Autel du Sang (voir Building.BLOOD_RECIPES/
## BuildingData.brewable_bloods).
@export var cost_blood_special_id: String = ""
@export var cost_blood_special_amount: int = 0

## Synergies de troupe (voir VillageMarker.troop_dps, appliqué au moment de
## l'assaut) : cette unité inflige summon_bonus_mult DE PLUS si au moins une
## unité d'un des ID de synergy_bonus_unit_ids compose la MÊME troupe, et
## synergy_penalty_mult DE MOINS si un ID de synergy_penalty_unit_ids y
## figure. Rare et à double tranchant par construction (voir la demande de
## synergies "très rares" et parfois négatives) : la plupart des unités
## n'ont ni l'un ni l'autre (tableaux vides, aucun effet).
@export var synergy_bonus_unit_ids: Array[String] = []
@export var synergy_bonus_mult: float = 0.15
@export var synergy_penalty_unit_ids: Array[String] = []
@export var synergy_penalty_mult: float = 0.15
