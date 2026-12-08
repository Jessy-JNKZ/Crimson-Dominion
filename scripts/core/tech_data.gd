class_name TechData
extends Resource

## Donnée statique d'une technologie de l'arbre technologique. Coûte des
## ressources (typiquement du Sang, parfois un sang spécial), peut exiger
## des prérequis déjà recherchés, et applique un effet en une fois :
## débloquer un bâtiment et/ou un passif global (voir TechManager).

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var icon_text: String = "?"
@export var color: Color = Color(0.5, 0.4, 0.6)

## Toujours exprimé dans la ressource "Technologie" (tech_point, voir
## ResourceManager) depuis le passage à un coût unifié 1 (première techno) à
## 10 (dernière) selon la profondeur (tier) dans l'arbre — plus de Sang/Os
## ici, uniquement accordée par les contrats de la Guilde des Aventuriers
## (voir GuildManager.accept_quest).
@export var cost: Dictionary = {} # {"tech_point": 1..10}
## Chaque entrée est requise (ET) — sauf si elle contient "|", auquel cas
## c'est un groupe d'alternatives dont UNE SEULE suffit (OU), ex.
## "tech_copper_extraction|tech_iron_extraction" — voir TechManager.
## prereqs_met et TechTreeCanvas, qui découpent pareil.
@export var prerequisites: Array[String] = []

@export var unlocks_building: String = "" # id de BuildingData débloqué, ou ""
@export var passive_type: String = "" # "" | production_mult | storage_mult | evolution_war | evolution_growth | troop_damage_mult | gather_mult | housing_mult | defense_damage_mult | defense_hp_mult | defense_garrison_mult
@export var passive_value: float = 0.0 # ex. 0.10 pour +10%

## Position dans l'arbre (UN SEUL graphe — production et militaire
## entremêlés, rendu par TechTreeCanvas) : tier = colonne (gauche -> droite,
## profondeur/puissance croissante), branch = rangée. branch = 0 est LE
## TRONC (uniquement des technologies structurelles menant réellement d'une
## ère à la suivante — jamais un buff, voir passive_type) ; branch > 0 des
## bâtiments (ou de leurs buffs dérivés) sur des branches parallèles sous le
## tronc, branch < 0 des buffs au-dessus, toujours en dérivation, jamais sur
## le tronc. Plus d'unique technologie de passage d'ère par palier (voir
## TechManager.AGE_TRIGGER_TECHS) : chaque ère a plusieurs déclencheurs
## alternatifs, tous alignés sur le même tier (voir data/techs/*.tres) pour
## que TechTreeCanvas positionne l'en-tête/la ligne de séparation de l'ère
## exactement sur leur colonne.
@export var tier: int = 0
@export var branch: int = 0

## Id de ressource (voir UiTheme.RESOURCE_ICONS) illustrée en fond de carte
## dans TechTreeCanvas — ex. "mithril" pour une techno d'ouvraison de
## minerai. Prioritaire sur l'illustration de bâtiment débloqué (voir
## TechTreeCanvas._build_node) quand les deux seraient applicables.
@export var bg_resource_id: String = ""

## Contenu pas encore disponible dans cette mise à jour : rendue dans un
## second onglet séparé de TechTreeCanvas (voir TechTreeCanvas.
## show_locked_preview), toujours verrouillée quels que soient ses
## prérequis/son coût — voir TechManager.can_research.
@export var locked_preview: bool = false
