shader_type canvas_item;

// Портрет говорящего: низ мягко растворяется, чтобы карточка «входила»
// в нижнюю плашку, а не висела прямоугольной наклейкой (правка 16.12).
// Красится в редакторе: fade_start — где начинается растворение (0 сверху,
// 1 низ), fade_end — где портрет полностью исчез.
uniform float fade_start : hint_range(0.0, 1.0) = 0.58;
uniform float fade_end : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float keep = 1.0 - smoothstep(fade_start, fade_end, UV.y);
	COLOR = vec4(tex.rgb, tex.a * keep);
}
