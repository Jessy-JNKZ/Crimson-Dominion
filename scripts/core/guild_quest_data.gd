class_name GuildQuestData
extends Resource

## Contrat proposé sur le tableau de la Guilde des Aventuriers (voir
## BuildingData.is_guild, GuildManager). Contrairement à QuestData
## (progression narrative fixe, liée à des drapeaux) : piochés aléatoirement
## dans ce pool (res://data/guild_quests/*.tres), un nouveau contrat rejoint
## le tableau chaque jour in-game jusqu'à GuildManager.BOARD_SIZE, le plus
## ancien cédant sa place au-delà (voir GuildManager._add_one_quest).
## Le dialogue référencé (voir DialogueDatabase) doit se terminer par un
## choix "Accepter" (effet {"type": "accept_guild_quest"}) et un choix
## "Refuser" (aucun effet — rester sur le tableau jusqu'au renouvellement
## EST le comportement par défaut, voir GuildManager.accept_quest).

@export var id: String = ""
@export var npc_name: String = ""
@export var npc_portrait: String = ""
@export var title: String = ""
@export var summary: String = ""
@export var dialogue_id: String = ""

## Âge minimum (voir TechManager.current_age_index/AGE_NAMES, 0 = Pierre) à
## avoir atteint pour que ce contrat puisse apparaître sur le tableau (voir
## GuildManager._available_pool) — 0 = toujours proposable dès le début. Ne
## gate QUE les contrats dont l'objectif dépend mécaniquement d'une
## technologie/ressource plus tardive (ex. objective_type "tech", ou une
## ressource dont le gisement exige un required_tech avancé, voir
## data/resource_nodes/*.tres) — pas les contrats déjà librement accessibles
## dès l'Âge de la Pierre (bois/pierre/os/sang/thrall/temps).
@export var min_age: int = 0

## Toujours accordé à la VALIDATION (voir GuildManager.validate_quest) —
## c'est la seule vraie source de la ressource "Technologie" (voir
## ResourceManager, TechData.cost).
@export var reward_tech_points: int = 1
## Bonus optionnel, second effet occasionnel évoqué par le joueur
## ("ressources de temps en temps") — "" = aucun.
@export var reward_resource: String = ""
@export var reward_resource_amount: float = 0.0

## Condition à remplir pour pouvoir VALIDER un contrat déjà accepté (voir
## GuildManager.can_validate/validate_quest) — signalé : un simple bouton
## toujours actif ne représentait aucun effort réel du joueur. Chaque
## contrat a sa propre condition, pas de solution unique :
##   "resource" : posséder objective_amount de la ressource objective_id
##                (dépensée à la validation, voir ResourceManager.spend).
##   "unit"     : posséder objective_amount d'unités objective_id
##                (envoyées/sacrifiées à la validation, voir
##                ArmyManager.spend_unit).
##   "time"     : avoir laissé le contrat actif au moins objective_amount
##                secondes (voir GuildManager._active_elapsed) — rien à
##                dépenser, juste laisser le temps faire son oeuvre.
##   "tech"     : avoir recherché la technologie objective_id (voir
##                TechManager.is_researched) — rien n'est consommé.
@export_enum("resource", "unit", "time", "tech") var objective_type: String = "resource"
@export var objective_id: String = "" # id de ressource/unité/techno ; ignoré pour "time"
@export var objective_amount: float = 0.0 # quantité (resource/unit) ou secondes (time) ; ignoré pour "tech"

## Contrats avancés : toutes les conditions doivent être remplies. Les
## ressources et unités sont remises ensemble à la validation. Une victoire
## ne compte que si elle survient après l'acceptation du contrat.
## Clés : type, id, amount ; victoire : race, min_level, max_losses, commanded.
@export var requirements: Array[Dictionary] = []
@export_multiline var dialogue_intro: String = ""
@export_multiline var dialogue_offer: String = ""
@export_multiline var dialogue_reward: String = ""
