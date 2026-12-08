class_name ResourceNodeData
extends Resource

## Données statiques d'un gisement de la carte du monde (forêt, carrière,
## gisement de fer...). Une instance sur la carte est représentée par
## ResourceNode (scripts/world/resource_node.gd), qui référence cette
## ressource et n'y stocke que la quantité restante et les serviteurs
## assignés.

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var resource_id: String = "" # "wood" | "stone" | "iron"
@export var color: Color = Color(0.4, 0.4, 0.4)
@export var icon_text: String = "?"
@export var size: Vector2i = Vector2i(2, 2)
@export var base_amount: int = 500
@export var gather_rate_per_servant: float = 6.0 # unités/min par serviteur assigné

## Id de TechData qui doit être recherché avant de pouvoir assigner QUI QUE
## CE SOIT ici (voir ResourceNode.gathering_block_reason) — "" = aucune
## technologie requise (forêt/carrière/gisement de charbon, ouverts dès le
## début). Le Cuivre/Fer/Mithril/Obsidienne/Adamantine s'ouvrent ainsi sans
## changer QUI peut les travailler (voir allowed_unit_ids) ; l'Argent/l'Or
## combinent en plus une restriction d'unité ci-dessous.
@export var required_tech: String = ""
## Liste blanche des unit_id autorisés à travailler CE TYPE de gisement (voir
## ResourceNode.can_assign_unit_type) — vide = n'importe quelle unité déjà
## possédée, une fois required_tech satisfaite. Les Thralls, par exemple, ne
## sont listés que pour forêt/carrière/charbon/cuivre/fer : l'Argent et l'Or
## exigent chacun une unité dédiée, résistante au métal qu'elle manipule.
@export var allowed_unit_ids: Array[String] = []

## Illustrations remplaçant le bloc isométrique procédural (voir
## ResourceNode._build_sprite_visual) — plusieurs variantes possibles pour
## éviter que tous les gisements du même type se ressemblent trait pour
## trait sur une grande carte ; la variante choisie pour une case donnée
## reste stable (déterminée par sa position, voir _pick_sprite_variant).
## Vide = revient au bloc coloré procédural (comportement d'origine).
@export var sprite_paths: Array[String] = []
