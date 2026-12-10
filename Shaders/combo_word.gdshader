shader_type canvas_item;

// Share of the word filled from the left (0..1)
uniform float fill_ratio : hint_range(0.0, 1.0) = 0.0;
// Text horizontal bounds in the Label's local space (pixels), set by ComboWord
uniform float text_start_x = 0.0;
uniform float text_width = 1.0;
// Tint of the unfilled part (multiplies the font color)
uniform vec4 base_tint : source_color = vec4(1.0);
// Tint of the filled part: color of the multiplier bar segment being filled, set by ComboWord
uniform vec4 fill_color : source_color = vec4(1.0);

varying float local_x;

void vertex() {
	// VERTEX is in the Label's local space here
	local_x = VERTEX.x;
}

void fragment() {
	float fill_edge_x = text_start_x + text_width * fill_ratio;
	// Hard edge, and nothing filled at 0
	float is_filled = step(local_x, fill_edge_x) * step(0.0001, fill_ratio);
	// COLOR already holds font color * glyph texture: multiplying keeps the outline dark
	COLOR *= mix(base_tint, fill_color, is_filled);
}