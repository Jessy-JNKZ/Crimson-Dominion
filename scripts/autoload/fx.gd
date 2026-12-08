extends Node

## Autoload "Fx" : effets visuels réutilisables (particules et petites
## animations) — confettis, feux d'artifice, étincelles, poussière, débris,
## fumée, anneau d'onde, secousse de caméra, éclair d'écran — et animations
## d'interface automatiques (voir _on_node_added). Chaque effet se pose sous un
## `parent` (Node2D du monde OU Control/CanvasLayer de l'interface) à la
## position `pos` de ce parent, et se libère tout seul.
##
## Tout est fait de CPUParticles2D sans asset externe (petits carrés colorés, ou
## gouttes de sang dessinées en code, voir _drop_texture) : aucun asset requis, coût négligeable, et rien ne plante si le parent disparaît.

const GOLD := Color(1.0, 0.82, 0.3)
## Rouge sang vif : couleur par défaut des anneaux, éclairs et halos (le doré
## reste réservé aux ornements de l'interface et aux textes de récompense).
const BLOOD := Color(0.85, 0.08, 0.14)
## Palette des gouttes de sang (voir _drop_texture) : du rouge presque noir du
## sang caillé au rouge vif du sang frais.
const CONFETTI_COLORS := [
	Color(0.35, 0.0, 0.03), Color(0.55, 0.02, 0.06), Color(0.75, 0.05, 0.1),
	Color(0.9, 0.12, 0.15), Color(0.6, 0.03, 0.08), Color(0.28, 0.0, 0.05),
]
## Éclatements "feux d'artifice" : nuances de sang, de pourpre et de braise —
## plus aucune couleur qui n'ait sa place dans un jeu de vampires.
const FIREWORK_PALETTES := [
	[Color(0.95, 0.1, 0.15), Color(1.0, 0.45, 0.35)],
	[Color(0.7, 0.03, 0.1), Color(0.95, 0.25, 0.3)],
	[Color(0.55, 0.1, 0.45), Color(0.9, 0.35, 0.6)],
	[Color(0.85, 0.1, 0.2), Color(1.0, 0.7, 0.6)],
	[Color(0.45, 0.02, 0.12), Color(0.85, 0.2, 0.25)],
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	# Différé : les autoloads suivants (Sfx, Music...) ne sont pas encore prêts
	# à cet instant, et la scène de démarrage n'est pas encore montée.
	# Pas de fondu d'ouverture dans les tests sans fenêtre (smoke test).
	if DisplayServer.get_name() != "headless":
		_intro_fade.call_deferred()


# --------------------------------------------------------------- primitives --
func _gradient(colors: Array, fade_out: bool = false) -> Gradient:
	var g := Gradient.new()
	var n: int = colors.size()
	var offsets := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in range(n):
		offsets.append(0.0 if n == 1 else float(i) / float(n - 1))
		cols.append(colors[i])
	if n == 1:
		offsets.append(1.0)
		cols.append(colors[0])
	g.offsets = offsets
	g.colors = cols
	return g


func _fade_ramp(hold: float = 0.55) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, hold, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	return g


func _particles(parent: Node, pos: Vector2, count: int, life: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = life
	p.position = pos
	p.z_index = 200
	p.color_ramp = _fade_ramp()
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	return p


# ------------------------------------------------------------------- effets --
var _drop_tex: ImageTexture


## Goutte de sang (pointe en haut, ventre rond en bas), dessinée en code : aucun
## asset requis, teintée ensuite par color_initial_ramp.
func _drop_texture() -> Texture2D:
	if _drop_tex == null:
		var w: int = 16
		var h: int = 22
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 0))
		for y in range(h):
			for x in range(w):
				var px: float = float(x) + 0.5 - float(w) * 0.5
				var py: float = float(y) + 0.5
				# Ventre : disque centré en (0, 14.5), rayon 6.8.
				var belly: float = 6.8 - Vector2(px, py - 14.5).length()
				# Pointe : triangle dont la largeur croît de 0 (y=1) à 5.6 (y=12).
				var tip: float = -1.0
				if py > 1.0 and py < 12.0:
					tip = (clampf((py - 1.0) / 11.0, 0.0, 1.0) * 5.6) - absf(px)
				var edge: float = maxf(belly, tip)
				if edge > 0.0:
					var shade: float = 1.0 - clampf(Vector2(px, py - 14.5).length() / 9.0, 0.0, 1.0) * 0.25
					img.set_pixel(x, y, Color(shade, shade, shade, clampf(edge * 1.5, 0.0, 1.0)))
		_drop_tex = ImageTexture.create_from_image(img)
	return _drop_tex


## Éclaboussure de sang : gouttes projetées en éventail qui retombent sous
## l'effet de la gravité (impact, éclatement d'un groupe, célébration).
func blood_splash(parent: Node, pos: Vector2, count: int = 20, power: float = 1.0) -> void:
	var p := _particles(parent, pos, count, 1.1)
	p.texture = _drop_texture()
	p.direction = Vector2.UP
	p.spread = 75.0
	p.initial_velocity_min = 90.0 * power
	p.initial_velocity_max = 300.0 * power
	p.gravity = Vector2(0, 720)
	p.damping_min = 8.0
	p.damping_max = 30.0
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.2
	p.color_initial_ramp = _gradient(CONFETTI_COLORS)
	p.emitting = true


## Gerbe de gouttes de sang qui retombent (bâtiment terminé, victoire...) —
## anciennement des confettis multicolores.
func confetti(parent: Node, pos: Vector2, count: int = 60, power: float = 1.0) -> void:
	var p := _particles(parent, pos, count, 1.9)
	p.texture = _drop_texture()
	p.direction = Vector2.UP
	p.spread = 55.0
	p.initial_velocity_min = 180.0 * power
	p.initial_velocity_max = 420.0 * power
	p.gravity = Vector2(0, 520)
	p.damping_min = 20.0
	p.damping_max = 60.0
	p.angular_velocity_min = -90.0
	p.angular_velocity_max = 90.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	p.color_initial_ramp = _gradient(CONFETTI_COLORS)
	p.emitting = true


## Pluie de sang sur toute une largeur (bannières, écran de victoire) —
## anciennement une pluie de confettis.
func confetti_rain(parent: Node, top_center: Vector2, width: float, count: int = 90) -> void:
	var p := _particles(parent, top_center, count, 2.6)
	p.texture = _drop_texture()
	p.explosiveness = 0.25
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(width * 0.5, 4.0)
	p.direction = Vector2.DOWN
	p.spread = 12.0
	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 200.0
	p.gravity = Vector2(0, 320)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	p.color_initial_ramp = _gradient(CONFETTI_COLORS)
	p.emitting = true


## Une explosion de feu d'artifice (étoile de particules qui ralentissent puis
## retombent en scintillant).
func firework(parent: Node, pos: Vector2, scale_mult: float = 1.0) -> void:
	var palette: Array = FIREWORK_PALETTES[randi() % FIREWORK_PALETTES.size()]
	var p := _particles(parent, pos, int(70.0 * scale_mult), 1.3)
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 90.0 * scale_mult
	p.initial_velocity_max = 220.0 * scale_mult
	p.damping_min = 70.0
	p.damping_max = 110.0
	p.gravity = Vector2(0, 90)
	p.scale_amount_min = 4.0
	p.scale_amount_max = 7.0
	p.color_initial_ramp = _gradient(palette)
	p.emitting = true
	# Cœur lumineux bref.
	var core := _particles(parent, pos, 14, 0.5)
	core.spread = 180.0
	core.initial_velocity_min = 10.0
	core.initial_velocity_max = 50.0
	core.scale_amount_min = 6.0
	core.scale_amount_max = 10.0
	core.color_initial_ramp = _gradient([Color(1.0, 0.85, 0.8)])
	core.emitting = true


## Plusieurs feux d'artifice qui éclatent à la suite dans un rectangle
## (relatif à `parent`).
func fireworks(parent: Node, area: Rect2, bursts: int = 4, interval: float = 0.35) -> void:
	for i in range(bursts):
		var timer := get_tree().create_timer(float(i) * interval, true)
		timer.timeout.connect(func() -> void:
			if is_instance_valid(parent):
				firework(parent, area.position + Vector2(randf() * area.size.x, randf() * area.size.y), randf_range(0.9, 1.3))
				Sfx.play("fx_firework")
		)


## Petites gouttelettes cramoisies qui jaillissent (unité prête, technologie,
## récompense) — anciennement des étincelles dorées.
func sparkles(parent: Node, pos: Vector2, count: int = 16) -> void:
	var p := _particles(parent, pos, count, 0.9)
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 90.0
	p.damping_min = 40.0
	p.damping_max = 70.0
	p.gravity = Vector2(0, -20)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.color_initial_ramp = _gradient([Color(0.9, 0.08, 0.14), Color(1.0, 0.5, 0.5), Color(1.0, 0.88, 0.85)])
	p.emitting = true


## Nuage de poussière (pose d'un bâtiment, arrivée d'une troupe, fouille).
func dust(parent: Node, pos: Vector2, count: int = 14, tint: Color = Color(0.6, 0.52, 0.42)) -> void:
	var p := _particles(parent, pos, count, 0.8)
	p.direction = Vector2.UP
	p.spread = 100.0
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 85.0
	p.damping_min = 30.0
	p.damping_max = 60.0
	p.gravity = Vector2(0, -15)
	p.scale_amount_min = 5.0
	p.scale_amount_max = 10.0
	p.color_initial_ramp = _gradient([tint, tint.darkened(0.25), tint.lightened(0.15)])
	p.emitting = true


## Éclats de démolition qui retombent.
func debris(parent: Node, pos: Vector2, count: int = 24) -> void:
	var p := _particles(parent, pos, count, 1.0)
	p.direction = Vector2.UP
	p.spread = 70.0
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 280.0
	p.gravity = Vector2(0, 640)
	p.angular_velocity_min = -720.0
	p.angular_velocity_max = 720.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 7.0
	p.color_initial_ramp = _gradient([Color(0.45, 0.32, 0.2), Color(0.5, 0.5, 0.52), Color(0.35, 0.25, 0.15)])
	p.emitting = true
	smoke(parent, pos, 8)


## Fumée sombre qui monte (défaite, démolition).
func smoke(parent: Node, pos: Vector2, count: int = 10, tint: Color = Color(0.22, 0.2, 0.22)) -> void:
	var p := _particles(parent, pos, count, 1.5)
	p.direction = Vector2.UP
	p.spread = 40.0
	p.initial_velocity_min = 20.0
	p.initial_velocity_max = 55.0
	p.gravity = Vector2(0, -35)
	p.scale_amount_min = 9.0
	p.scale_amount_max = 16.0
	p.color_initial_ramp = _gradient([tint, tint.lightened(0.12)])
	p.emitting = true


## Braises rouges qui montent (défaite, raid).
func embers(parent: Node, pos: Vector2, width: float = 200.0, count: int = 30) -> void:
	var p := _particles(parent, pos, count, 2.0)
	p.explosiveness = 0.3
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(width * 0.5, 6.0)
	p.direction = Vector2.UP
	p.spread = 25.0
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 110.0
	p.gravity = Vector2(0, -10)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.color_initial_ramp = _gradient([Color(0.95, 0.2, 0.12), Color(0.8, 0.08, 0.1), Color(1.0, 0.5, 0.25)])
	p.emitting = true


## Anneau de lumière qui s'élargit puis s'efface (technologie, montée de
## niveau, impact).
func ring(parent: Node, pos: Vector2, color: Color = BLOOD, radius: float = 70.0, duration: float = 0.7) -> void:
	var node := _RingFx.new()
	node.color = color
	node.max_radius = radius
	node.position = pos
	node.z_index = 199
	parent.add_child(node)
	var tw := node.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(node, "t", 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(node.queue_free)


## Enchaînement de fête (confettis + étincelles + éclaboussure de sang, feu
## d'artifice si `big`) au point donné d'un nœud du monde — sans anneau qui
## s'élargit (retiré, demandé, voir ring : mal perçu partout où il apparaissait).
func celebrate(parent: Node, pos: Vector2, big: bool = false) -> void:
	confetti(parent, pos, 70 if big else 45)
	sparkles(parent, pos, 22 if big else 12)
	blood_splash(parent, pos, 26 if big else 14)
	if big:
		fireworks(parent, Rect2(pos + Vector2(-90, -170), Vector2(180, 80)), 3, 0.3)


## Secousse d'une Camera2D.
func shake_camera(camera: Camera2D, strength: float = 10.0, duration: float = 0.35) -> void:
	if camera == null or not is_instance_valid(camera):
		return
	var origin: Vector2 = camera.offset
	var tw := camera.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var steps: int = int(duration / 0.03)
	for i in range(steps):
		var fall: float = 1.0 - float(i) / float(steps)
		tw.tween_property(camera, "offset", origin + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * fall, 0.03)
	tw.tween_property(camera, "offset", origin, 0.05)


## Éclair de couleur plein écran (bref) — `parent` peut être un Control ou une
## CanvasLayer (ex. CombatMinigame), le ColorRect lui-même porte l'ancrage.
func screen_flash(parent: Node, color: Color = Color(1, 1, 1, 0.35), duration: float = 0.35) -> void:
	var rect := ColorRect.new()
	rect.color = color
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	var tw := rect.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(rect, "modulate:a", 0.0, duration)
	tw.tween_callback(rect.queue_free)


## Rebond d'un Control (ex. un compteur qui vient de changer).
func bump(node: Control, amount: float = 1.15, duration: float = 0.25) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.pivot_offset = node.size * 0.5
	var tw := node.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(node, "scale", Vector2(amount, amount), duration * 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2.ONE, duration * 0.6)


# ------------------------------------------------- transitions de scène --
## Couche de fondu au noir (au-dessus de TOUT, y compris l'écran de chargement
## de la carte du monde, voir world_map_controller._loading_screen à 100) :
## partagée par goto_scene et par le fondu d'ouverture du jeu.
var _transition_layer: CanvasLayer
var _transition_rect: ColorRect
var _transitioning: bool = false


func _ensure_transition_layer() -> void:
	if _transition_layer != null:
		return
	_transition_layer = CanvasLayer.new()
	_transition_layer.layer = 128
	_transition_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_transition_layer)
	_transition_rect = ColorRect.new()
	_transition_rect.color = Color(0.02, 0.0, 0.02, 1.0)
	_transition_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_rect.modulate.a = 0.0
	_transition_layer.add_child(_transition_rect)
	# Liseré rouge sombre sur les bords pendant le fondu : un noir uni fait
	# "écran figé", un voile qui se referme depuis les coins fait "transition".
	var vignette_grad := Gradient.new()
	vignette_grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	vignette_grad.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0.08, 0.0, 0.02, 0.0), Color(0.16, 0.01, 0.03, 0.9)])
	var vignette_tex := GradientTexture2D.new()
	vignette_tex.gradient = vignette_grad
	vignette_tex.fill = GradientTexture2D.FILL_RADIAL
	vignette_tex.fill_from = Vector2(0.5, 0.5)
	vignette_tex.fill_to = Vector2(1.0, 0.5)
	var vignette := TextureRect.new()
	vignette.texture = vignette_tex
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_rect.add_child(vignette)


## Fondu au noir -> changement de scène -> fondu d'ouverture. Remplace tous les
## `get_tree().change_scene_to_file` du jeu. Ignore les appels pendant une
## transition déjà en cours (double clic sur un bouton) et bloque la souris
## pendant le fondu — sans quoi un clic tombait dans la scène qui s'en va.
func goto_scene(path: String, duration: float = 0.28) -> void:
	SessionLog.record("goto_scene", {"target": path, "resources": ResourceManager.to_save_dict(), "army": ArmyManager.to_save_dict()})
	if _transitioning:
		return
	_transitioning = true
	_ensure_transition_layer()
	_transition_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_transition_rect, "modulate:a", 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: get_tree().change_scene_to_file(path))
	# Laisse la nouvelle scène s'installer (et la carte du monde afficher son
	# propre écran de chargement) avant de dévoiler quoi que ce soit.
	tw.tween_interval(0.15)
	tw.tween_property(_transition_rect, "modulate:a", 0.0, duration * 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_transitioning = false
	)


## Fondu d'ouverture du tout premier écran du jeu.
func _intro_fade() -> void:
	_ensure_transition_layer()
	_transition_rect.modulate.a = 1.0
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_interval(0.15)
	tw.tween_property(_transition_rect, "modulate:a", 0.0, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# ------------------------------------------------ apparitions et textes --
## Apparition "pop" d'un Control : fondu + léger grossissement avec rebond.
func pop_in(c: Control, from_scale: float = 0.94, duration: float = 0.24) -> void:
	if c == null or not is_instance_valid(c) or not c.is_inside_tree():
		return
	if c.has_meta("fx_pop_tween"):
		var old: Variant = c.get_meta("fx_pop_tween")
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
	c.pivot_offset = c.size * 0.5
	c.modulate.a = 0.0
	c.scale = Vector2(from_scale, from_scale)
	var tw := c.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, duration * 0.7)
	tw.tween_property(c, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	c.set_meta("fx_pop_tween", tw)


## Apparition différée (escalier) d'un Control déjà placé dans un conteneur :
## seuls le fondu et l'échelle sont animés — jamais la position, que le
## conteneur réimpose à chaque mise en page.
func reveal(c: Control, delay: float = 0.0, duration: float = 0.3) -> void:
	if c == null or not is_instance_valid(c) or not c.is_inside_tree():
		return
	c.modulate.a = 0.0
	var tw := c.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		c.pivot_offset = c.size * 0.5
		c.scale = Vector2(0.9, 0.9)
	)
	tw.set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, duration)
	tw.tween_property(c, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Texte flottant qui monte en grossissant d'abord puis s'efface (gain de
## ressource, dégâts...). `parent` : Control, CanvasLayer OU Node2D du monde.
func float_text(parent: Node, pos: Vector2, text: String, color: Color = GOLD, font_size: int = 18, rise: float = 42.0, duration: float = 1.0) -> void:
	var l := Label.new()
	l.text = text
	l.size = Vector2(220, 30)
	l.position = pos - Vector2(110, 15)
	l.pivot_offset = Vector2(110, 15)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.z_index = 4096
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.scale = Vector2(0.4, 0.4)
	parent.add_child(l)
	var tw := l.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", l.position.y - rise, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, duration * 0.45).set_delay(duration * 0.55)
	tw.chain().tween_callback(l.queue_free)


## Halo rouge qui pulse autour d'un titre (contour de police animé).
func glow_pulse(label: Label, color: Color = Color(0.9, 0.1, 0.15), max_alpha: float = 0.6, outline: int = 7, period: float = 2.6) -> void:
	label.add_theme_constant_override("outline_size", outline)
	var apply := func(a: float) -> void:
		label.add_theme_color_override("font_outline_color", Color(color.r, color.g, color.b, a))
	apply.call(0.0)
	var tw := label.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_loops()
	tw.tween_method(apply, 0.05, max_alpha, period * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(apply, max_alpha, 0.05, period * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Écrasement/étirement d'un nœud du monde (bâtiment posé ou amélioré).
func squash(node: Node2D, amount: float = 0.16, duration: float = 0.5) -> void:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return
	var base: Vector2 = node.scale
	var tw := node.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(node, "scale", base * Vector2(1.0 + amount, 1.0 - amount), duration * 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", base * Vector2(1.0 - amount * 0.5, 1.0 + amount * 0.7), duration * 0.27).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", base, duration * 0.55).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------ ambiance en continu --
var _glow_tex: GradientTexture2D


func _glow_texture() -> Texture2D:
	if _glow_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = g
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		_glow_tex.width = 32
		_glow_tex.height = 32
	return _glow_tex


## Particules d'ambiance qui couvrent tout l'écran, en continu (braises qui
## montent, poussière en suspension, cendres qui tombent). `parent` doit être
## une CanvasLayer (les particules restent donc fixes à l'écran, quel que soit
## le défilement de la caméra). Se redimensionne avec la fenêtre.
func ambient(parent: Node, kind: String = "embers", intensity: float = 1.0) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = _glow_texture()
	p.emitting = true
	p.one_shot = false
	p.local_coords = false
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	match kind:
		"dust":
			p.amount = int(34.0 * intensity)
			p.lifetime = 16.0
			p.direction = Vector2(1.0, -0.15)
			p.spread = 70.0
			p.initial_velocity_min = 4.0
			p.initial_velocity_max = 14.0
			p.scale_amount_min = 0.35
			p.scale_amount_max = 1.0
			p.color_ramp = _gradient([Color(0.9, 0.85, 0.75, 0.0), Color(0.9, 0.85, 0.75, 0.16), Color(0.9, 0.85, 0.75, 0.16), Color(0.9, 0.85, 0.75, 0.0)])
		"ash":
			p.amount = int(40.0 * intensity)
			p.lifetime = 12.0
			p.direction = Vector2(0.4, 1.0)
			p.spread = 30.0
			p.gravity = Vector2(6.0, 4.0)
			p.initial_velocity_min = 8.0
			p.initial_velocity_max = 22.0
			p.scale_amount_min = 0.12
			p.scale_amount_max = 0.3
			p.color_ramp = _gradient([Color(0.7, 0.68, 0.7, 0.0), Color(0.7, 0.68, 0.7, 0.55), Color(0.6, 0.58, 0.6, 0.45), Color(0.5, 0.5, 0.5, 0.0)])
		_:
			var add_mat := CanvasItemMaterial.new()
			add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			p.material = add_mat
			p.amount = int(46.0 * intensity)
			p.lifetime = 9.0
			p.direction = Vector2(0.15, -1.0)
			p.spread = 25.0
			p.gravity = Vector2(0.0, -6.0)
			p.initial_velocity_min = 10.0
			p.initial_velocity_max = 32.0
			p.scale_amount_min = 0.10
			p.scale_amount_max = 0.34
			p.color_ramp = _gradient([Color(1.0, 0.55, 0.15, 0.0), Color(1.0, 0.55, 0.2, 0.9), Color(0.9, 0.2, 0.1, 0.6), Color(0.6, 0.1, 0.1, 0.0)])
	p.preprocess = p.lifetime
	parent.add_child(p)
	var fit := func() -> void:
		if not is_instance_valid(p) or not p.is_inside_tree():
			return
		var vp: Vector2 = p.get_viewport().get_visible_rect().size
		p.position = vp * 0.5
		p.emission_rect_extents = vp * 0.5
	fit.call()
	p.get_viewport().size_changed.connect(fit)
	return p


## Anneau dessiné (voir ring).
class _RingFx extends Node2D:
	var color: Color = Color(1, 0.82, 0.3)
	var max_radius: float = 70.0
	var t: float = 0.0:
		set(v):
			t = v
			queue_redraw()

	func _draw() -> void:
		var r: float = max_radius * t
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(color.r, color.g, color.b, 1.0 - t), 3.0 * (1.0 - t) + 1.0)
		draw_arc(Vector2.ZERO, r * 0.7, 0.0, TAU, 32, Color(1, 1, 1, (1.0 - t) * 0.6), 1.5)


# -------------------------------------------------------- animations d'UI --
## Tous les boutons grossissent légèrement au survol et s'enfoncent au clic ;
## les grands panneaux latéraux (GothicPanel) apparaissent en fondu. Un
## bouton peut s'exclure avec set_meta("fx_silent", true).
func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("fx_silent"):
		var b: BaseButton = n
		b.mouse_entered.connect(func() -> void:
			if not b.disabled:
				_tween_scale(b, Vector2(1.04, 1.04), 0.10)
				# Léger tilt (demandé), alterné à chaque survol plutôt que
				# toujours dans le même sens — un bouton qui penche toujours
				# pareil finit par paraître statique lui aussi. Angle réduit
				# pour un bouton large/allongé (signalé : une barre de choix
				# du mini-jeu ou "Parler" tournait du même angle qu'une icône
				# carrée, donc de bien plus de pixels au bout, chevauchant
				# son voisin) — voir _hover_tilt_deg.
				var tilt: float = _hover_tilt_deg(b)
				_tween_rotation(b, deg_to_rad(tilt if randf() < 0.5 else -tilt), 0.10)
		)
		b.mouse_exited.connect(func() -> void:
			_tween_scale(b, Vector2.ONE, 0.12)
			_tween_rotation(b, 0.0, 0.14)
		)
		b.button_down.connect(func() -> void: _tween_scale(b, Vector2(0.96, 0.96), 0.06))
		b.button_up.connect(func() -> void: _tween_scale(b, Vector2(1.04, 1.04) if b.is_hovered() else Vector2.ONE, 0.10))
	elif n is GothicPanel and (n as GothicPanel).slide_edge == "":
		# Un panneau avec slide_edge s'anime déjà lui-même (voir
		# GothicPanel._on_visibility_changed) : lui superposer ce fondu ferait
		# doublon avec le glissement.
		var panel: Control = n
		panel.visibility_changed.connect(func() -> void:
			if panel.is_visible_in_tree():
				pop_in(panel, 0.965, 0.22)
		)


func _tween_scale(b: Control, target: Vector2, duration: float) -> void:
	if not is_instance_valid(b):
		return
	b.pivot_offset = b.size * 0.5
	var tw := b.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(b, "scale", target, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Angle de tilt (degrés) pour un bouton de largeur/hauteur `b.size` : borne le
## déplacement vertical au bord du bouton à quelques pixels quelle que soit sa
## largeur, plutôt qu'un angle fixe qui déplace démesurément le bord d'un
## bouton large (barre de choix du mini-jeu, "Parler"...) au point de
## chevaucher le bouton voisin.
const HOVER_TILT_MAX_SHIFT := 3.0
const HOVER_TILT_MAX_DEG := 3.0
const HOVER_TILT_MIN_DEG := 0.6


func _hover_tilt_deg(b: Control) -> float:
	var half_width: float = maxf(b.size.x, 1.0) * 0.5
	var deg: float = rad_to_deg(atan2(HOVER_TILT_MAX_SHIFT, half_width))
	return clampf(deg, HOVER_TILT_MIN_DEG, HOVER_TILT_MAX_DEG)


func _tween_rotation(b: Control, target: float, duration: float) -> void:
	if not is_instance_valid(b):
		return
	b.pivot_offset = b.size * 0.5
	var tw := b.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(b, "rotation", target, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
