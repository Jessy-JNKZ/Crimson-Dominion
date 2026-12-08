extends Node

## Autoload "QuestManager". Suit les drapeaux narratifs posés par les choix
## de dialogue et les quêtes terminées. Les bâtiments/unités peuvent exiger
## un drapeau (unlock_flag) pour devenir disponibles (voir GameData).

signal flags_changed
signal quest_completed(quest_id: String)

var flags: Dictionary = {}
var completed_quests: Array = []
## File d'attente des dialogues de suite du tutoriel (voir DialogueDatabase
## dlg_blood_well_intro et suivants) : une action de jeu (bâtiment posé,
## thrall exhumé, troupe envoyée...) peut se produire dans n'importe quelle
## scène (Empire OU Carte du monde, qui n'a pas de fenêtre de dialogue),
## alors que seul empire_view.gd/Hud peut réellement AFFICHER un dialogue.
## Empilée ici (persistée, voir to_save_dict) plutôt qu'un signal transitoire
## qui serait perdu si aucune scène ne l'écoute au bon moment : consommée
## par empire_view.gd dès que l'Empire redevient la scène active, avec le
## délai de quelques secondes demandé, qu'on y soit déjà ou qu'on y revienne.
var pending_dialogue_chain: Array = [] # [{"dialogue_id": String, "quest_id": String}]


func has_flag(f: String) -> bool:
	return bool(flags.get(f, false))


func set_flag(f: String, value: bool = true) -> void:
	flags[f] = value
	flags_changed.emit()


## Bâtiment que le tutoriel demande actuellement de construire (voir
## empire_view._handle_building_placed_quests, qui pose ces mêmes drapeaux
## dans le même ordre) — "" une fois la Guilde bâtie (guild_done, fin de la
## restriction), pendant une étape qui ne demande aucun bâtiment (ex. former
## le premier thrall, entre crypt_done et first_thralls_done), OU tant que le
## dialogue d'introduction de l'étape en cours n'a pas été refermé (voir les
## drapeaux "*_intro_seen", posés au dernier choix de chaque dlg_*_intro
## correspondant dans DialogueDatabase) — demandé : le bâtiment ne doit
## apparaître dans le tiroir qu'UNE FOIS le dialogue qui le présente terminé,
## pas dès que l'étape précédente s'achève.
## Utilisé par Hud._select_build_category pour limiter le menu Bâtiments à
## ce seul bâtiment pendant l'apprentissage — demande explicite : exposer
## tout le catalogue dès la première nuit noyait ce qu'on demandait vraiment
## au joueur.
func tutorial_required_building_id() -> String:
	if not has_flag("throne_placed_done"):
		return "throne"
	if not has_flag("blood_well_intro_seen"):
		return ""
	if not has_flag("blood_well_done"):
		return "blood_well"
	if not has_flag("sanctuary_intro_seen"):
		return ""
	if not has_flag("sanctuary_done"):
		return "sanctuary"
	if not has_flag("crypt_intro_seen"):
		return ""
	if not has_flag("crypt_done"):
		return "crypt_of_thralls"
	if not has_flag("first_thralls_done"):
		return ""
	if not has_flag("guild_intro_seen"):
		return ""
	if not has_flag("guild_done"):
		return "guild"
	return ""


func is_completed(quest_id: String) -> bool:
	return completed_quests.has(quest_id)


func complete(quest_id: String) -> void:
	if not completed_quests.has(quest_id):
		completed_quests.append(quest_id)
	quest_completed.emit(quest_id)


func available_quests(throne_level: int) -> Array[QuestData]:
	var result: Array[QuestData] = []
	for q: QuestData in GameData.quests.values():
		if is_completed(q.id):
			continue
		if q.trigger_throne_level > throne_level:
			continue
		if q.requires_flag != "" and not has_flag(q.requires_flag):
			continue
		if q.requires_flag_absent != "" and has_flag(q.requires_flag_absent):
			continue
		result.append(q)
	return result


## Empile le prochain dialogue de la suite du tutoriel — voir
## pending_dialogue_chain. Appelé au moment même où l'étape précédente se
## termine (bâtiment posé, thrall exhumé, troupe envoyée...), quelle que
## soit la scène active.
func queue_tutorial_dialogue(dialogue_id: String, quest_id: String) -> void:
	pending_dialogue_chain.append({"dialogue_id": dialogue_id, "quest_id": quest_id})


## Retire et renvoie le prochain dialogue en attente ({} s'il n'y en a
## aucun) — voir empire_view.gd._check_pending_tutorial_dialogue.
func pop_pending_dialogue() -> Dictionary:
	if pending_dialogue_chain.is_empty():
		return {}
	return pending_dialogue_chain.pop_front()


func reset() -> void:
	flags = {}
	completed_quests = []
	pending_dialogue_chain = []
	flags_changed.emit()


func to_save_dict() -> Dictionary:
	return {"flags": flags, "completed_quests": completed_quests, "pending_dialogue_chain": pending_dialogue_chain}


func load_from_dict(d: Dictionary) -> void:
	flags = d.get("flags", {})
	completed_quests = d.get("completed_quests", [])
	pending_dialogue_chain = d.get("pending_dialogue_chain", [])
	flags_changed.emit()
