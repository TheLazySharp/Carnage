shader_type canvas_item;

// Share of the word filled from the left (0..1)
uniform float fill_ratio : hint_range(0.0, 1.0) = 0.0;
// Text horizontal bounds in the Label's local space (pixels), set by ComboWord
uniform float text_start_x = 0.0;
uniform float text_width = 1.0;
// Tint of the unfilled part (multiplies the font color)
uniform vec4 base_tint : source_color = vec4(1.0);
// Fill tint read at fill_ratio: the color evolves as the word fills
uniform sampler2D fill_gradient : source_color, hint_default_white, filter_linear, repeat_disable;

varying float local_x;

void vertex() {
	// VERTEX is in the Label's local space here
	local_x = VERTEX.x;
}

void fragment() {
	float fill_edge_x = text_start_x + text_width * fill_ratio;
	// Hard edge, and nothing filled at 0
	float is_filled = step(local_x, fill_edge_x) * step(0.0001, fill_ratio);
	vec4 fill_tint = texture(fill_gradient, vec2(fill_ratio, 0.5));
	// COLOR already holds font color * glyph texture: multiplying keeps the outline dark
	COLOR *= mix(base_tint, fill_tint, is_filled);
}