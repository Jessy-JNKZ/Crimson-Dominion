shader_type canvas_item;

// Utilisé par les bâtiments habillés d'une image (Building._sprite_button) :
// pendant la construction, la partie encore grisée se réduit du bas vers le
// haut à mesure que "progress" (0..1) augmente ; à 1.0, l'image est
// entièrement dans ses couleurs d'origine.
uniform float progress : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 tex_color = texture(TEXTURE, UV);
	float threshold = 1.0 - progress;
	if (UV.y < threshold) {
		float gray = dot(tex_color.rgb, vec3(0.299, 0.587, 0.114));
		COLOR = vec4(vec3(gray) * 0.55, tex_color.a);
	} else {
		COLOR = tex_color;
	}
}
