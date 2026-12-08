extends Node

## Autoload "SaveManager". Sérialise/désérialise l'état de partie en JSON
## dans l'un de SLOT_COUNT emplacements distincts (user://save_slotN.json,
## voir slot_path) — le joueur en choisit un à la création d'une partie (voir
## save_slots_controller.gd) et toute lecture/écriture de CE module vise
## ensuite `current_slot` tant qu'il n'est pas changé (au lancement d'une
## partie, jamais en cours de partie). Le format lui-même est une simple
## liste de bâtiments (id + niveau + cellule + état de construction) plus
## l'état des autres autoloads, pour rester facile à faire évoluer.

const SLOT_COUNT := 4

## Version du format de sauvegarde, injectée automatiquement dans CHAQUE
## écriture par _write_json_atomic ci-dessous (donc toujours à jour, y
## compris sur les écritures partielles comme save_raw/save_world_map) — sert
## de point d'ancrage pour une future migration explicite plutôt que de
## deviner l'ancienneté d'une sauvegarde au cas par cas (voir par exemple
## GuildManager.load_from_dict, qui doit aujourd'hui déduire "sauvegarde
## antérieure à cette fonctionnalité" de champs manquants). Absent (0, via
## .get) sur toute sauvegarde écrite avant l'ajout de ce champ.
const SAVE_VERSION := 1

## Emplacement actif pour toute cette classe — posé par save_slots_
## controller.gd/main_menu.gd (Continuer -> last_used_slot()) juste avant de
## charger main.tscn, jamais modifié pendant qu'une partie tourne. Démarre à
## 1 par défaut (utile si main.tscn est atteint sans passer par le menu,
## comme lors d'un test isolé).
signal save_failed(path: String, error: int)
signal save_recovered(path: String)

var current_slot: int = 1
var last_save_error: Error = OK
var storage_root: String = "user://"
var test_mode: bool = false
var _recovery_notified: Dictionary = {}
var _notice: AcceptDialog


func _init() -> void:
	# Détection avant tout accès aux sauvegardes, y compris lancement direct F6.
	var args := OS.get_cmdline_args()
	test_mode = OS.get_cmdline_user_args().has("--test-run")
	for arg in args:
		if "dev_smoke_test" in arg or "dev_regression_test" in arg:
			test_mode = true
	if test_mode:
		storage_root = "res://.test-results/run_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
		var error := DirAccess.make_dir_recursive_absolute(storage_root)
		if error != OK:
			push_error("Impossible de créer le dossier de test : " + storage_root)
			# Aucun repli vers user://, même en cas d'échec.


func _show_notice(message: String) -> void:
	if test_mode or DisplayServer.get_name() == "headless":
		return
	if not is_instance_valid(_notice):
		_notice = AcceptDialog.new()
		_notice.title = Loc.t("Sauvegarde")
		_notice.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_notice)
	_notice.dialog_text = message
	_notice.popup_centered(Vector2i(560, 160))


func _report_error(path: String, error: Error) -> bool:
	last_save_error = error
	push_error("SaveManager: %s (%s)" % [path, error_string(error)])
	save_failed.emit(path, error)
	SessionLog.record("save_failed", {"path": path, "error": error_string(error)})
	_show_notice.call_deferred(Loc.t("Échec de la sauvegarde. Votre partie reste ouverte. Vérifiez l'espace disque et les droits d'accès, puis réessayez.") + "\n" + error_string(error))
	return false


func slot_path(slot: int) -> String:
	return storage_root.path_join("save_slot%d.json" % slot)


## Chemin réellement utilisé par toutes les méthodes ci-dessous — voir
## current_slot.
func current_save_path() -> String:
	return slot_path(current_slot)


func slot_exists(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot)) or FileAccess.file_exists(slot_path(slot) + ".bak")


## Toute écriture conserve la précédente version valide dans .bak.
func _write_json_atomic(path: String, data: Dictionary) -> bool:
	# Ne pas écraser une partie endommagée sans secours avec un état vide.
	var valid_main := FileAccess.file_exists(path) and not SaveStorage.read_json(path).is_empty()
	if FileAccess.file_exists(path) and not valid_main and SaveStorage.read_json(path + ".bak").is_empty():
		return _report_error(path, ERR_FILE_CORRUPT)
	data["save_version"] = SAVE_VERSION
	var error := SaveStorage.write_json(path, data, valid_main)
	last_save_error = error
	if error != OK:
		return _report_error(path, error)
	SessionLog.record("save_committed", {"sha256": FileAccess.get_sha256(path)})
	return true


## Emplacement le plus récemment écrit (Empire ou Carte du monde y ont tous
## deux régulièrement écrit, voir sync_live_state/save_game) parmi les
## SLOT_COUNT — sert au bouton "Continuer" du menu principal, sans avoir à
## tenir un compteur séparé qui pourrait diverger. -1 si aucun emplacement
## n'a jamais été utilisé.
func last_used_slot() -> int:
	var best_slot := -1
	var best_time := -1
	for s in range(1, SLOT_COUNT + 1):
		if slot_exists(s):
			var t: int = FileAccess.get_modified_time(slot_path(s))
			if t > best_time:
				best_time = t
				best_slot = s
	return best_slot


## Résumé d'un emplacement pour l'écran de sélection (save_slots_controller.gd)
## — lit le fichier SANS toucher à current_slot ni au reste du jeu (aucun
## autre autoload n'est chargé/modifié).
##
## "corrupted" (voir save_slots_controller._build_slot_card) distingue un
## fichier PRÉSENT mais illisible comme sauvegarde (JSON invalide ou tronqué —
## typiquement une écriture interrompue par un crash avant l'introduction de
## _write_json_atomic, ou une édition manuelle ratée) d'un emplacement
## réellement vierge ("exists": false tout court) — bug corrigé (signalé à
## l'audit) : les deux cas étaient auparavant indiscernables, l'écran des
## emplacements affichait "— Vide —" pour une partie corrompue de plusieurs
## heures, invitant à l'écraser sans le moindre avertissement plutôt que de
## signaler qu'il y avait quelque chose à récupérer ou, à défaut, à déplorer.
func slot_info(slot: int) -> Dictionary:
	var path := slot_path(slot)
	var save := SaveStorage.read_json(path)
	var recovered := false
	if save.is_empty():
		save = SaveStorage.read_json(path + ".bak")
		recovered = not save.is_empty()
	if save.is_empty():
		return {"exists": false, "corrupted": slot_exists(slot)}
	var throne_level := 1
	for entry: Dictionary in save.get("buildings", []):
		if String(entry.get("id", "")) == "throne":
			throne_level = int(entry.get("level", 1))
	return {
		"exists": true,
		"corrupted": false,
		"recovered": recovered,
		"throne_level": throne_level,
		"day": int(save.get("time", {}).get("day", 0)),
		"playtime_seconds": float(save.get("playtime_seconds", 0.0)),
		"modified_unix": FileAccess.get_modified_time(path),
	}


func save_game(grid: BuildGrid) -> bool:
	var buildings_data: Array = []
	var graves_data: Array = []
	var seen: Dictionary = {}
	for cell in grid.occupied.keys():
		var occ: Node = grid.occupied[cell]
		if not is_instance_valid(occ) or seen.has(occ):
			continue
		seen[occ] = true
		# La grille de l'Empire peut aussi contenir le cimetière d'ouverture
		# (voir GraveMarker/empire_view.gd._spawn_graveyard), bien plus léger
		# qu'un Building (pas de niveau, de construction...) : sauvegardé à
		# part plutôt que de forcer les mêmes champs sur les deux.
		if occ is GraveMarker:
			graves_data.append(occ.to_save_dict())
			continue
		var b: Building = occ
		buildings_data.append({
			"id": b.data.id,
			"level": b.level,
			"cell_x": b.cell.x,
			"cell_y": b.cell.y,
			"is_building": b.is_building,
			"time_left": b.time_left,
			"mirrored": b.mirrored,
			"assigned_units": b.assigned_units,
			"construction_staff_flags": b.construction_staff_flags,
			# Voir Building.train_queue/load_train_queue — sans ça, une
			# exhumation en cours disparaissait purement et simplement dès que
			# la scène de l'Empire était déchargée (Carte du monde, Menu),
			# ressources déjà dépensées comprises (signalé en jeu).
			"train_queue": b.train_queue,
			# Voir BuildingData.manual_production/Building.production_batch_remaining
			# — sans ça, un lot de production manuelle en cours (Scierie...)
			# reviendrait toujours à 0 au rechargement, comme s'il n'avait
			# jamais été lancé.
			"production_batch_remaining": b.production_batch_remaining,
			"production_batch_total": b.production_batch_total,
		})
	# Préserve la carte du monde déjà générée (voir save_world_map), le
	# marqueur game_started (voir has_game_started/mark_game_started) et
	# l'horodatage de pose du Trône (voir throne_placed_unix/
	# mark_throne_placed_now) : ce save_game côté Empire ne les connaît pas
	# et ne doit pas les effacer.
	var existing: Dictionary = load_game()
	var save := {
		"resources": ResourceManager.to_save_dict(),
		"quests": QuestManager.to_save_dict(),
		"army": ArmyManager.to_save_dict(),
		"tech": TechManager.to_save_dict(),
		"guild": GuildManager.to_save_dict(),
		"time": TimeManager.to_save_dict(),
		"weather": WeatherManager.to_save_dict(),
		"buildings": buildings_data,
		"graves": graves_data,
		"world_map": existing.get("world_map", {}),
		"game_started": existing.get("game_started", false),
		"throne_placed_unix": existing.get("throne_placed_unix", 0.0),
		# Voir empire_corruption_seconds/add_empire_corruption_seconds : ce
		# save_game côté Empire ne les connaît pas non plus et ne doit pas les
		# effacer, même raison que throne_placed_unix ci-dessus.
		"empire_corruption_seconds": existing.get("empire_corruption_seconds", 0.0),
		"empire_corruption_last_unix": existing.get("empire_corruption_last_unix", 0.0),
		# Horodatage : au prochain chargement de main.tscn (retour de la
		# Carte du monde, ou simplement rouvrir le jeu), EmpireTicker
		# rattrape le temps écoulé depuis CET instant pour que chantiers et
		# production n'aient pas semblé figés pendant l'absence (les
		# Building — et donc leur _process, ainsi que les listes de
		# ResourceManager.producers/storages qu'ils alimentent — n'existent
		# plus une fois main.tscn déchargé).
		"empire_last_tick_unix": Time.get_unix_time_from_system(),
	}
	save = _flush_playtime(save, existing)
	return _write_json_atomic(current_save_path(), save)


## Écrit le Dictionary donné tel quel (déjà chargé puis modifié par
## l'appelant, voir EmpireTicker.tick()) — sans passer par grid, pour un
## rattrapage qui opère uniquement sur les données déjà sauvegardées, sans
## qu'aucun Building ne soit jamais instancié.
func save_raw(save: Dictionary) -> bool:
	return _write_json_atomic(current_save_path(), save)


## La carte du monde n'est générée qu'une fois (au premier passage) puis
## réutilisée telle quelle à chaque visite — voir world_map_controller.gd.
## Fusionnée dans le même fichier que save_game() sans toucher au reste.
func save_world_map(data: Dictionary) -> bool:
	var save: Dictionary = load_game()
	save["world_map"] = data
	return _write_json_atomic(current_save_path(), save)


## Temps de jeu total affiché sur les cartes d'emplacement (voir
## save_slots_controller.gd) : accumulé uniquement pendant que le jeu est
## RÉELLEMENT ouvert (même filet que TimeManager.clamp_elapsed_to_session
## ailleurs — "je ne veux pas que le temps hors jeu soit décompté" s'applique
## aussi ici), calé sur les points où l'état est de toute façon déjà persisté
## (save_game/sync_live_state) plutôt qu'un minuteur dédié.
func _flush_playtime(save: Dictionary, existing: Dictionary) -> Dictionary:
	var now: float = Time.get_unix_time_from_system()
	var last: float = float(existing.get("playtime_last_unix", now))
	var delta: float = TimeManager.clamp_elapsed_to_session(maxf(0.0, now - last))
	save["playtime_seconds"] = float(existing.get("playtime_seconds", 0.0)) + delta
	save["playtime_last_unix"] = now
	return save


## empire_view.gd recharge toujours resources/quêtes/armée/technologies
## depuis le fichier dès que main.tscn s'ouvre (SaveManager.has_save() ->
## _load_game()), y compris en y REVENANT depuis la Carte du monde ou un
## Assaut. Comme ces deux scènes n'ont pas accès au grid de l'Empire (donc
## ne peuvent pas appeler save_game()), tout gain de ressource obtenu
## là-bas (récolte, butin de pillage) resterait en mémoire mais serait
## écrasé par l'ancien fichier au retour si on ne le persiste pas ici avant
## de changer de scène. Ne touche ni aux bâtiments ni à la carte du monde.
func sync_live_state() -> bool:
	var existing: Dictionary = load_game()
	var save: Dictionary = existing.duplicate()
	save["resources"] = ResourceManager.to_save_dict()
	save["quests"] = QuestManager.to_save_dict()
	save["army"] = ArmyManager.to_save_dict()
	save["tech"] = TechManager.to_save_dict()
	save["guild"] = GuildManager.to_save_dict()
	save["time"] = TimeManager.to_save_dict()
	save["weather"] = WeatherManager.to_save_dict()
	save = _flush_playtime(save, existing)
	return _write_json_atomic(current_save_path(), save)


func has_save() -> bool:
	return slot_exists(current_slot)


## Distinct de has_save() : la nouvelle page de graine (voir
## new_game_setup_controller.gd) écrit désormais le fichier de sauvegarde
## AVANT même que le joueur n'entre dans l'Empire (pour y stocker la carte
## du monde déjà générée) — has_save() seul renverrait donc "true" trop tôt
## et empire_view.gd sauterait à tort le dialogue d'introduction
## (_load_game() au lieu de _new_game()). Ce marqueur explicite, posé
## seulement une fois l'Empire réellement atteint, fait la distinction.
func has_game_started() -> bool:
	return bool(load_game().get("game_started", false))


func mark_game_started() -> void:
	var save: Dictionary = load_game()
	if bool(save.get("game_started", false)):
		return
	save["game_started"] = true
	_write_json_atomic(current_save_path(), save)


## Horodatage posé UNE SEULE FOIS, à l'instant précis où le Trône est bâti
## (voir empire_view._confirm_placement) — sert uniquement de garde
## "corruption déjà initialisée pour cette partie" désormais (voir
## empire_view._refresh_empire_corruption) : le rayon corrompu lui-même se
## déduit d'empire_corruption_seconds ci-dessous, PAS d'un simple "temps
## écoulé depuis cet instant" (voir son commentaire — ne compte plus le temps
## hors jeu, demandé).
func throne_placed_unix() -> float:
	return float(load_game().get("throne_placed_unix", 0.0))


func mark_throne_placed_now() -> void:
	var save: Dictionary = load_game()
	if float(save.get("throne_placed_unix", 0.0)) > 0.0:
		return
	save["throne_placed_unix"] = Time.get_unix_time_from_system()
	_write_json_atomic(current_save_path(), save)


## Total (secondes) accumulé pour la corruption vampirique progressive du
## sol de l'Empire (voir empire_view._refresh_empire_corruption/
## EMPIRE_CORRUPTION_SECONDS_PER_CELL_RADIUS) — UNIQUEMENT du temps réel
## passé avec le jeu ouvert depuis la pose du Trône (voir
## add_empire_corruption_seconds/TimeManager.clamp_elapsed_to_session),
## jamais du temps où il était fermé (demandé : "je ne veux pas que le temps
## hors jeu soit décompté", déjà appliqué à la production — voir
## EmpireTicker.tick/WorldMapTicker.tick).
func empire_corruption_seconds() -> float:
	return float(load_game().get("empire_corruption_seconds", 0.0))


## Dernier instant où empire_corruption_seconds a été mis à jour — sert à
## calculer, à l'appel suivant, le delta RÉEL écoulé depuis (avant d'être
## borné à la session par l'appelant). Retombe sur throne_placed_unix tant
## qu'aucun appel n'a encore eu lieu (jamais 0.0 sec, qui donnerait un delta
## énorme dès le tout premier appel — sans conséquence puisque de toute façon
## borné à la session, mais évite de dépendre de ce filet de sécurité).
func empire_corruption_last_unix() -> float:
	var save: Dictionary = load_game()
	return float(save.get("empire_corruption_last_unix", save.get("throne_placed_unix", 0.0)))


## Ajoute `delta` (déjà borné à la session par l'appelant) au total persisté
## et avance empire_corruption_last_unix à `now` pour le prochain appel — un
## seul read-modify-write plutôt que deux appels séparés (évite de calculer
## le prochain delta sur un total déjà obsolète entre les deux). Renvoie le
## nouveau total, prêt à diviser par EMPIRE_CORRUPTION_SECONDS_PER_CELL_RADIUS.
func add_empire_corruption_seconds(delta: float, now: float) -> float:
	var save: Dictionary = load_game()
	var total: float = float(save.get("empire_corruption_seconds", 0.0)) + delta
	save["empire_corruption_seconds"] = total
	save["empire_corruption_last_unix"] = now
	_write_json_atomic(current_save_path(), save)
	return total


func delete_save() -> bool:
	return delete_slot(current_slot)


## Supprime un emplacement précis depuis le menu, sans modifier la partie active.
func delete_slot(slot: int) -> bool:
	if slot < 1 or slot > SLOT_COUNT:
		return _report_error("slot %d" % slot, ERR_INVALID_PARAMETER)
	# Retirer secours et diagnostics : le checkpoint contient une copie de la partie.
	var base_path := slot_path(slot)
	var paths: Array[String] = []
	for suffix in [".bak.previous.tmp", ".bak.tmp", ".old.tmp", ".bak", ".tmp", ""]:
		paths.append(base_path + suffix)
	var diagnostic_base := storage_root.path_join("diagnostics").path_join("slot%d" % slot)
	for suffix in [".jsonl", ".jsonl.1", ".jsonl.2", ".session_start.json", ".session_start.json.previous"]:
		paths.append(diagnostic_base + suffix)
	for path in paths:
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(path)
			if error != OK:
				return _report_error(path, error)
	_recovery_notified.erase(base_path)
	SessionLog.forget_slot(slot)
	last_save_error = OK
	return true


func load_game() -> Dictionary:
	var path := current_save_path()
	var recovery_error := SaveStorage.recover_staging_files(path)
	if recovery_error != OK:
		_report_error(path, recovery_error)
	var data := SaveStorage.read_json(path)
	if not data.is_empty():
		return data
	data = SaveStorage.read_json(path + ".bak")
	if not data.is_empty():
		if not _recovery_notified.has(path):
			_recovery_notified[path] = true
			save_recovered.emit(path)
			SessionLog.record("save_recovered", {"path": path})
			_show_notice.call_deferred(Loc.t("La sauvegarde principale est illisible. La copie de secours a été chargée ; les dernières actions peuvent manquer."))
		return data
	if has_save():
		_report_error(path, ERR_FILE_CORRUPT)
	return {}
