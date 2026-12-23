shader_type canvas_item;
// Плёночный слой катсцены: лёгкое живое зерно и тёмная виньетка.
// Кладётся поверх всех кадров; в редакторе почти незаметен, в движении
// даёт эффект «хроники», а не слайдшоу.

uniform float grain_strength : hint_range(0.0, 0.2) = 0.05;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.55;
uniform float time_scale = 24.0;

float rand(vec2 co) {
	return fract(sin(dot(co, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float grain = rand(UV * vec2(1920.0, 1080.0) + vec2(TIME * time_scale, TIME * time_scale * 0.7)) - 0.5;
	float vig = smoothstep(0.45, 0.95, length(UV - vec2(0.5)) * 1.2) * vignette_strength;
	float alpha = clamp(vig + grain * grain_strength + grain_strength * 0.5, 0.0, 1.0);
	COLOR = vec4(0.01, 0.01, 0.015, alpha);
}
