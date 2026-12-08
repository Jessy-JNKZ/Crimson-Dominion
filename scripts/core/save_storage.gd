class_name SaveStorage
extends RefCounted

## Écriture vérifiée ; une erreur ne supprime jamais le fichier principal.
## La copie .bak contient la précédente version lisible.
static func read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parser := JSON.new()
	var error := parser.parse(file.get_as_text())
	file.close()
	return parser.data if error == OK and parser.data is Dictionary else {}


## Termine ou annule un remplacement interrompu, en s'appuyant sur le secours
## vérifié avant toute opération qui a déplacé le fichier principal.
static func recover_staging_files(path: String) -> Error:
	var backup := path + ".bak"
	var previous_backup := backup + ".previous.tmp"
	var old_main := path + ".old.tmp"
	# Le chemin normal n'a aucun remplacement interrompu. Éviter de parser
	# principal et secours à chaque lecture/tick de production quand aucun
	# fichier de staging n'existe ; le repli .bak reste géré par load_game.
	if not FileAccess.file_exists(old_main) and not FileAccess.file_exists(previous_backup) and not FileAccess.file_exists(path + ".tmp") and not FileAccess.file_exists(backup + ".tmp"):
		return OK
	var main := read_json(path)
	var saved_backup := read_json(backup)
	if main.is_empty() and not read_json(old_main).is_empty():
		if FileAccess.file_exists(path):
			# L'ancienne version reste sous .old.tmp et le secours a été validé
			# avant le déplacement : le fichier principal illisible peut partir.
			var error := DirAccess.remove_absolute(path)
			if error != OK:
				return error
		var error := DirAccess.rename_absolute(old_main, path)
		if error != OK:
			return error
		main = read_json(path)
	elif FileAccess.file_exists(old_main) and (not main.is_empty() or not saved_backup.is_empty()):
		var error := DirAccess.remove_absolute(old_main)
		if error != OK:
			return error
	if saved_backup.is_empty() and not read_json(previous_backup).is_empty():
		if FileAccess.file_exists(backup):
			var error := DirAccess.remove_absolute(backup)
			if error != OK:
				return error
		var error := DirAccess.rename_absolute(previous_backup, backup)
		if error != OK:
			return error
	elif not saved_backup.is_empty() and FileAccess.file_exists(previous_backup):
		var error := DirAccess.remove_absolute(previous_backup)
		if error != OK:
			return error
	# Les .tmp sont des écritures non validées. Le JSON complet reste dans main
	# ou .bak ; repartir d'un temporaire neuf évite qu'un crash bloque les saves.
	for temporary in [path + ".tmp", backup + ".tmp"]:
		if FileAccess.file_exists(temporary):
			var error := DirAccess.remove_absolute(temporary)
			if error != OK:
				return error
	return OK


static func write_json(path: String, data: Dictionary, known_valid_main: bool = false) -> Error:
	var recovery_error := recover_staging_files(path)
	if recovery_error != OK:
		return recovery_error
	var temporary := path + ".tmp"
	var error := write_verified(temporary, data)
	if error != OK:
		return error
	if known_valid_main or not read_json(path).is_empty():
		var backup := path + ".bak"
		var backup_temp := backup + ".tmp"
		var previous_backup := backup + ".previous.tmp"
		error = DirAccess.copy_absolute(path, backup_temp)
		if error != OK:
			return error
		if not read_json(backup_temp).is_empty():
			if FileAccess.file_exists(backup):
				error = DirAccess.rename_absolute(backup, previous_backup)
				if error != OK:
					return error
			error = DirAccess.rename_absolute(backup_temp, backup)
			if error != OK:
				if FileAccess.file_exists(previous_backup):
					DirAccess.rename_absolute(previous_backup, backup)
				return error
			if FileAccess.file_exists(previous_backup):
				DirAccess.remove_absolute(previous_backup)
	# Windows may reject rename-over-existing. Move the original aside only
	# after making a verified backup, then restore it if installation fails.
	error = DirAccess.rename_absolute(temporary, path)
	if error == OK or not FileAccess.file_exists(path):
		return error
	var old_path := path + ".old.tmp"
	var move_error := DirAccess.rename_absolute(path, old_path)
	if move_error != OK:
		return error
	var install_error := DirAccess.rename_absolute(temporary, path)
	if install_error != OK:
		var restore_error := DirAccess.rename_absolute(old_path, path)
		return restore_error if restore_error != OK else install_error
	DirAccess.remove_absolute(old_path)
	return OK


static func write_verified(path: String, data: Dictionary) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var text := JSON.stringify(data, "\t")
	file.store_string(text)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	# Comparer les octets écrits : re-sérialiser des floats relus du JSON
	# peut changer leur arrondi sans que le fichier soit corrompu.
	return OK if FileAccess.get_file_as_string(path) == text and not read_json(path).is_empty() else ERR_FILE_CORRUPT
