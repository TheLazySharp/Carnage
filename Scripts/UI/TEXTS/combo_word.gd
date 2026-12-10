class_name ComboWord
extends GuiCombo
## "COMBO" word used as the combo window gauge: a shader fills it from the left

var shader_material: ShaderMaterial = null
var current_fill: float = -1.0  # last value sent to the shader (avoids redundant updates)
@export var hud: BloodHud                      # owns the blue scale (multiplier bar colors)
var current_segment: int = -1                  # last segment whose color was sent to the shader

func _ready() -> void:
	super()  # font, size, color and outline from FontManager
	shader_material = material as ShaderMaterial
	shader_material.set_shader_parameter(&"fill_ratio", 0.0)
	resized.connect(_update_text_bounds)
	_update_text_bounds()


## ratio: 0 = plain base color, 1 = fully filled
func set_fill(ratio: float) -> void:
	if is_equal_approx(ratio, current_fill):
		return
	current_fill = ratio
	shader_material.set_shader_parameter(&"fill_ratio", ratio)


## The fill follows the drawn text, not the whole Label rect
func _update_text_bounds() -> void:
	var font: Font = get_theme_font(&"font")
	var font_size: int = get_theme_font_size(&"font_size")
	var text_width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	var text_start_x: float = 0.0
	match horizontal_alignment:
		HORIZONTAL_ALIGNMENT_CENTER:
			text_start_x = (size.x - text_width) * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT:
			text_start_x = size.x - text_width
	shader_material.set_shader_parameter(&"text_start_x", text_start_x)
	shader_material.set_shader_parameter(&"text_width", maxf(text_width, 1.0))

## Fill color = color of the multiplier bar segment being filled
func set_segment(segment_number: int) -> void:
	if segment_number == current_segment or hud == null:
		return
	current_segment = segment_number
	shader_material.set_shader_parameter(&"fill_color", hud.get_segment_color(segment_number))
