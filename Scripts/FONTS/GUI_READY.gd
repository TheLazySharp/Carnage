extends Label

var font_ready : Array = FontManager.FONTS[FontManager.types.READY]

func _ready() -> void:
	add_theme_font_override("font",font_ready[0])
	add_theme_font_size_override("font_size",font_ready[1])
	add_theme_color_override("font_color",font_ready[2])
	
	add_theme_color_override("font_outline_color",FontManager.UX_color)
	add_theme_constant_override("outline_size",FontManager.UX_outline)
