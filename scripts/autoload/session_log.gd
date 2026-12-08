extends Node

## Journal local, borné et vidé sur disque après chaque événement.
## Aide au diagnostic et à la reproduction manuelle ; ce n'est pas un replay.
const MAX_BYTES := 2 * 1024 * 1024
const ARCHIVE_COUNT := 2
var session_id := "%d_%d" % [int(Time.get_unix_time_from_system()), OS.get_process_id()]
var _sequence := 0
var _started: Dictionary = {}
var _disabled := false


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	# Le début d'un clic est écrit avant les callbacks métier (et leurs crashs).
	if node is BaseButton:
		node.button_down.connect(_record_button.bind(node))


func _record_button(button: BaseButton) -> void:
	var label: String = button.text if button is Button else ""
	if label.is_empty():
		for child in button.find_children("*", "Label", true, false):
			if not child.text.is_empty():
				label = child.text
				break
	record("ui_button_down", {"node": str(button.get_path()), "label": label, "tooltip": button.tooltip_text})


func directory() -> String:
	return SaveManager.storage_root.path_join("diagnostics")


## Après effacement d'un emplacement, une nouvelle partie recommence un journal neuf.
func forget_slot(slot: int) -> void:
	_started.erase(slot)


func record(event: String, details: Dictionary = {}) -> void:
	if _disabled:
		return
	var dir := directory()
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		_disable()
		return
	var slot := SaveManager.current_slot
	var path := dir.path_join("slot%d.jsonl" % slot)
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE_READ)
	if file == null:
		_disable()
		return
	if file.get_length() >= MAX_BYTES:
		file.close()
		if not _rotate(path):
			_disable()
			return
		file = FileAccess.open(path, FileAccess.WRITE_READ)
		if file == null:
			_disable()
			return
	file.seek_end()
	if not _started.has(slot):
		_started[slot] = true
		var checkpoint := dir.path_join("slot%d.session_start.json" % slot)
		var save_path := SaveManager.current_save_path()
		var save := SaveStorage.read_json(save_path)
		if save.is_empty():
			save_path += ".bak"
			save = SaveStorage.read_json(save_path)
		var checkpoint_ok := false
		if not save.is_empty():
			if FileAccess.file_exists(checkpoint):
				DirAccess.copy_absolute(checkpoint, checkpoint + ".previous")
			checkpoint_ok = SaveStorage.write_verified(checkpoint, save) == OK
		file.store_line(JSON.stringify(_entry("session_start", {
			"engine": Engine.get_version_info().get("string", ""),
			"platform": OS.get_name(), "test": SaveManager.test_mode,
			"checkpoint": checkpoint if checkpoint_ok else "",
			"checkpoint_sha256": FileAccess.get_sha256(checkpoint) if checkpoint_ok else "",
			"biome_seed": save.get("world_map", {}).get("biome_seed", 0),
		})))
	file.store_line(JSON.stringify(_entry(event, details)))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		_disable()


func _entry(event: String, details: Dictionary) -> Dictionary:
	_sequence += 1
	var scene := get_tree().current_scene
	return {"session": session_id, "sequence": _sequence,
		"utc": Time.get_datetime_string_from_system(true), "ticks_ms": Time.get_ticks_msec(),
		"slot": SaveManager.current_slot, "scene": scene.scene_file_path if scene != null else "",
		"day": TimeManager.day, "hour": TimeManager.hour, "weather": WeatherManager.current,
		"event": event, "details": details}


func _rotate(path: String) -> bool:
	var oldest := path + ".%d" % ARCHIVE_COUNT
	if FileAccess.file_exists(oldest) and DirAccess.remove_absolute(oldest) != OK:
		return false
	for index in range(ARCHIVE_COUNT - 1, 0, -1):
		var source := path + ".%d" % index
		if FileAccess.file_exists(source) and DirAccess.rename_absolute(source, path + ".%d" % (index + 1)) != OK:
			return false
	return DirAccess.rename_absolute(path, path + ".1") == OK


func _disable() -> void:
	_disabled = true
	push_warning("Journal de diagnostic indisponible : vérifier l'espace disque et les droits d'accès.")
