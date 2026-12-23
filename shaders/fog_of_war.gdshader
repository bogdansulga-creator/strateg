shader_type canvas_item;

// Туман войны для карты земли: облачная пелена поверх всей карты со светлыми
// прорехами там, где игрока ждёт дело (начала уровней). Всё настраивается
// полями RegionMap; прорехи карта передаёт сама по списку дел.

// Плотность пелены и её цвет: чуть холодный белый, как утренний туман.
uniform float density : hint_range(0.0, 1.0) = 0.94;
uniform vec4 fog_colour : source_color = vec4(0.87, 0.90, 0.94, 1.0);
// Насколько мелкие клочья облаков и как медленно они плывут.
uniform float grain : hint_range(0.5, 12.0) = 4.0;
uniform float drift : hint_range(0.0, 0.2) = 0.012;
// Радиус прорехи в долях высоты карты: внутри — чисто, к краю тает в туман.
uniform float clear : hint_range(0.02, 0.5) = 0.14;
// Растяжение листа (ширина к высоте): круги прорех остаются круглыми.
uniform vec2 stretch = vec2(1.3333, 1.0);
// Дела на карте: доли листа; у каждого прореха в тумане.
uniform int spot_count : hint_range(0, 12) = 0;
uniform vec2 spots[12];

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		value += amp * noise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return value;
}

void fragment() {
	vec2 p = UV * stretch * grain + vec2(TIME * drift, TIME * drift * 0.6);
	float n = fbm(p);
	// клочья: где шум гуще — пелена плотнее, но дна не видно нигде
	float a = max(density * smoothstep(0.30, 0.74, n + 0.14), density * 0.78);
	for (int i = 0; i < 12; i++) {
		if (i >= spot_count) {
			break;
		}
		vec2 d = (UV - spots[i]) * stretch;
		a *= smoothstep(clear * 0.30, clear, length(d));
	}
	COLOR = vec4(fog_colour.rgb, clamp(a, 0.0, 0.96));
}
