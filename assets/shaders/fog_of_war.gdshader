shader_type canvas_item;

// Brouillard de guerre de la Carte du monde (voir scripts/world/fog_of_war.gd) :
// un unique quad couvrant toute la grille est dessiné avec ce shader, la
// texture liée au draw_polygon() (échantillonnée ici via TEXTURE/UV) étant
// le masque de révélation (blanc = révélé, noir = brouillard profond,
// dégradé entre les deux pour un contour doux autour de chaque cercle
// révélé). Remplace l'ancien dessin d'un quad par cellule/bande de
// brouillard (des milliers d'appels de dessin sur une grande carte) par UN
// seul quad + une lecture de texture par pixel.
uniform vec4 fog_color : source_color = vec4(0.02, 0.012, 0.016, 0.88);

void fragment() {
	float revealed = texture(TEXTURE, UV).r;
	COLOR = vec4(fog_color.rgb, fog_color.a * (1.0 - revealed));
}
