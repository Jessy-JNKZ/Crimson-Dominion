class_name MusicUtil
extends RefCounted

## Lance une musique de fond en boucle sur le bus "Music", partagé par le
## menu principal, l'Empire et la Carte du monde.

static func play_looping(parent: Node, path: String) -> AudioStreamPlayer:
	var stream: AudioStream = load(path)
	if stream == null:
		return null
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = "Music"
	player.add_to_group("scene_music")
	# La musique de scène ne doit pas se taire quand l'arbre est mis en pause
	# (menu pause, mini-jeu de commandement).
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.autoplay = true
	parent.add_child(player)
	player.play()
	return player
