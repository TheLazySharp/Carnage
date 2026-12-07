extends Label
class_name GuiCombo

var font_combo : Array = FontManager.FONTS[FontManager.types.COMBO]

func _ready() -> void:
	add_theme_font_override("font",font_combo[0])
	add_theme_font_size_override("font_size",font_combo[1])
	add_theme_color_override("font_color",font_combo[2])
	
	add_theme_color_override("font_outline_color",FontManager.UX_color)
	add_theme_constant_override("outline_size",FontManager.UX_outline)
