class_name QuestData
extends Resource

## Entrée de journal de quête. Le contenu narratif (dialogue à choix) vit
## séparément dans DialogueDatabase, référencé par dialogue_id.

@export var id: String = ""
@export var title: String = ""
@export var summary: String = ""
@export var dialogue_id: String = ""

@export var trigger_throne_level: int = 1
@export var requires_flag: String = ""
@export var requires_flag_absent: String = ""
