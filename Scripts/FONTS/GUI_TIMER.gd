extends RichTextLabel

var font_timer : Array = FontManager.FONTS[FontManager.types.TIMER]

func _ready() -> void:
	add_theme_font_override("font",font_timer[0])
	add_theme_font_size_override("font_size",font_timer[1])
	add_theme_color_override("font_color",font_timer[2])
	
	add_theme_color_override("font_outline_color",FontManager.UX_color)
	add_theme_constant_override("outline_size",FontManager.UX_outline)
