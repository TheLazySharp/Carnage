extends Node2D
## Spawne des chiffres de dégâts aléatoires au clic gauche (POC).
## À attacher à un Node2D du MONDE (pas sous le CanvasLayer du HUD) :
## les chiffres restent ainsi ancrés dans le monde quand la caméra bouge.

@export_group("Texte")
# Police pixel (.ttf importé sans antialiasing), à sa taille native
@export var font: Font
@export var font_size := 8
@export var outline_color := Color.BLACK
@export var outline_size := 1

@export_group("Valeurs")
@export var min_damage := 5
@export var max_damage := 99

@export_group("Animation")
# Durée de vie totale (secondes)
@export var duration := 0.8
# Hauteur de l'arc (pixels)
@export var arc_height := 14.0
# Distance horizontale parcourue (pixels)
@export var horizontal_distance := 18.0
# Retombée finale sous le point de départ (pixels)
@export var end_drop := 6.0
# Dispersion aléatoire du point de départ (pixels)
@export var spread := 4.0
# Échelle au départ : garde un entier en pixel art (2.0, 3.0...)
@export var pop_scale := 2.0
# Durée pendant laquelle l'échelle de départ est appliquée (secondes)
@export var pop_duration := 0.08
# Arrondit la position au pixel entier
@export var snap_to_pixel := true
# Couleur ET transparence sur la durée de vie (0 = apparition, 1 = disparition)
@export var color_over_time: Gradient


func _ready() -> void:
	if color_over_time == null:
		color_over_time = _make_default_gradient()


func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		spawn(randi_range(min_damage, max_damage), get_global_mouse_position())


## Appelle cette fonction depuis ton code de combat :
## damage_spawner.spawn(42, enemy.global_position)
func spawn(value: int, world_pos: Vector2) -> void:
	var label := Label.new()
	label.text = str(value)
	label.z_index = 100
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", outline_color)
	label.add_theme_constant_override("outline_size", outline_size)
	add_child(label)

	# Taille minimale du texte, puis pivot au centre (pour l'échelle de départ)
	label.reset_size()
	label.pivot_offset = label.size / 2.0

	var start := world_pos + Vector2(
		randf_range(-spread, spread),
		randf_range(-spread, spread))
	var dir := 1.0 if randf() < 0.5 else -1.0   # arc vers la gauche ou la droite

	_animate(0.0, label, start, dir)             # évite une image à la position (0, 0)
	var tween := label.create_tween()
	tween.tween_method(_animate.bind(label, start, dir), 0.0, 1.0, duration)
	tween.tween_callback(label.queue_free)


# t va de 0 à 1 sur toute la durée de vie
func _animate(t: float, label: Label, start: Vector2, dir: float) -> void:
	# Horizontal : ease-out (part vite, ralentit)
	var tx := 1.0 - (1.0 - t) * (1.0 - t)
	# Vertical : parabole (monte puis redescend) + retombée progressive
	var offset := Vector2(
		dir * horizontal_distance * tx,
		-arc_height * 4.0 * t * (1.0 - t) + end_drop * t)

	var pos := start + offset - label.size / 2.0   # centré sur le point
	label.global_position = pos.round() if snap_to_pixel else pos

	label.modulate = color_over_time.sample(t)
	# Échelle en un seul cran (pas d'interpolation) pour rester net
	var s := pop_scale if t * duration < pop_duration else 1.0
	label.scale = Vector2(s, s)


func _make_default_gradient() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)                      # départ : blanc
	g.set_color(1, Color(1.0, 0.23, 0.23, 0.0))      # fin : rouge transparent
	g.add_point(0.35, Color("ffd84a"))               # jaune
	g.add_point(0.75, Color("ff3b3b"))               # rouge
	return g
