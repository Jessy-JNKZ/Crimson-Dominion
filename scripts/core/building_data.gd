class_name BuildingData
extends Resource

## Données statiques d'un type de bâtiment. Une instance placée sur la grille
## est représentée par Building (scripts/empire/building.gd), qui référence
## cette ressource et n'y stocke que son niveau courant.

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var size: Vector2i = Vector2i(2, 2)
@export var color: Color = Color(0.5, 0.5, 0.5)
@export var icon_text: String = "?"
@export var sprite_path: String = "" # si renseigné, remplace le bloc iso procédural par cette image (alignée sur la largeur du bâtiment et le bas de son emprise)
## Une image différente par niveau (voir sprite_path_for_level) — le Trône
## notamment (voir data/buildings/throne.tres), dont l'image se pare de plus
## en plus d'or à mesure qu'il grandit. Vide (par défaut) : `sprite_path`
## seul s'applique à tous les niveaux, comme avant pour tout autre bâtiment.
## Si renseigné mais plus court que max_level(), le dernier élément se
## répète pour les niveaux au-delà (voir _idx) — utile quand seules les
## premières montées de niveau ont une image dédiée.
@export var level_sprite_paths: Array[String] = []

@export_enum("Production", "Militaire", "Défense", "Décoration") var category: String = "Production"

@export var unlock_throne_level: int = 1
@export var unlock_flag: String = ""
@export var unlock_tech: String = "" # id de TechData requis, ou ""
@export var evolution_affinity: String = "" # "" | "war" (Sang d'Orc) | "growth" (Sang d'Elfe)
## Second palier d'évolution (voir Building.can_ascend_servant/ascend_servant) :
## id d'UnitData qu'un serviteur déjà évolué (voir evolution_affinity
## ci-dessus) peut devenir dans CE bâtiment précis — "" (défaut) = pas de
## second palier ici. Volontairement par bâtiment plutôt que par affinité :
## plusieurs bâtiments partagent "war"/"growth" pour le premier palier (voir
## leurs .tres), mais seule l'Arène des Thralls mène à un second palier pour
## l'instant (demandé).
@export var evolution_tier2_unit: String = ""
## Niveau minimum de CE bâtiment pour débloquer le second palier ci-dessus —
## sans effet tant qu'evolution_tier2_unit est vide.
@export var evolution_tier2_min_level: int = 2

## Sangs spéciaux que ce bâtiment peut préparer par rituel (voir Building.
## can_brew_blood/brew_blood/BLOOD_RECIPES) — vide pour tout bâtiment sauf
## l'Autel du Sang (seul à le déclarer). Séparé de produces_resource : un
## rituel se choisit (plusieurs Sangs possibles), une production passive non.
@export var brewable_bloods: Array[String] = []

@export var is_town_hall: bool = false
@export var produces_resource: String = "" # "blood" | "bone_dust" | "wood" | "stone" | "iron" | "coal" | "plank" | "brick" | "steel" | ""
@export var consumes_resources: Dictionary = {} # bâtiment de transformation (ex. Scierie) : {"wood": 2.0} = 2 bois consommés par unité de produces_resource fabriquée ; vide = producteur passif classique
## Si vrai, produces_resource ne se fabrique plus tout seul en continu : le
## joueur doit lancer un lot d'une quantité choisie (voir Building.
## start_manual_production/max_manual_batch, ResourceManager._on_tick, qui ne
## fait avancer un bâtiment manual_production que tant qu'il reste un lot en
## cours) — demandé pour la Scierie et les autres bâtiments de production
## "au-dessus" (Aciérie, Briqueterie, Carrière Bénie, Autel du Sang, Fonderie
## de Fer, Verger Nocturne), à l'exclusion explicite du Puits de Sang et du
## Charnier Ancestral, qui restent des producteurs passifs classiques.
@export var manual_production: bool = false
@export var trains_units: bool = false
@export var provides_housing: bool = false # bâtiment de logement pur (n'entraîne pas d'unités)
@export var is_defense: bool = false
## Ne peut être posé que sur le pourtour de la zone constructible (voir
## BuildGrid.is_on_perimeter/empire_view._confirm_placement) — Mur d'Os
## (demandé) : une palissade n'a de sens qu'en bordure du domaine, jamais en
## son centre. Repoussé automatiquement sur le NOUVEAU pourtour à chaque
## agrandissement du terrain (voir empire_view._resize_grid_for_throne_level/
## _reposition_perimeter_walls), plutôt que de rester figé sur son ancien
## contour désormais intérieur.
@export var perimeter_only: bool = false
@export var is_storage: bool = false
## Bâtiment de type Autel du Sacrifice (voir Hud._refresh_building_panel,
## ArmyManager.sacrifice_unit) : remplace la section "Entraîner" par une
## liste des unités possédées, chacune sacrifiable contre la moitié de son
## coût d'entraînement en ressources ET une réduction définitive de la
## Population. Mutuellement exclusif avec trains_units en pratique (aucun
## bâtiment n'a besoin des deux), mais rien ne l'impose techniquement.
@export var is_sacrificial: bool = false
## Bâtiment de type Guilde des Aventuriers (voir Hud._refresh_building_panel,
## GuildManager) : remplace ENTIÈREMENT les sections serviteurs/entraînement/
## sacrifice/évolution par le tableau des contrats proposés (jusqu'à 3, voir
## GuildManager.board_ids).
@export var is_guild: bool = false
## Limite la construction à UN SEUL exemplaire à la fois (voir
## GameData.buildable_buildings/empire_view.built_unique_ids) — même
## mécanisme que is_town_hall/throne_placed, généralisé pour ne plus être
## câblé en dur pour le seul Trône.
@export var is_unique: bool = false
@export var storage_resources: Array[String] = [] # ressources dont ce bâtiment augmente le plafond
@export var max_servants: int = 0 # nombre de serviteurs assignables (0 à 4)


## Certains bâtiments n'utilisent des ouvriers que pendant leur chantier.
## Leurs cases disparaissent une fois terminés : aucun serviteur ne doit
## rester affecté derrière un panneau qui ne permet plus de le rappeler.
func supports_permanent_staff() -> bool:
	if is_town_hall or is_guild or is_sacrificial or trains_units or is_storage or provides_housing or not brewable_bloods.is_empty():
		return false
	return produces_resource != "" or is_defense
## Si > 0, remplace ENTIÈREMENT level_production_per_min/staff_multiplier
## pour ce bâtiment (voir Building.production_per_min) : production =
## nombre de serviteurs ASSIGNÉS × cette valeur, linéaire, zéro sans
## serviteur — plutôt qu'une base de niveau boostée par un bonus
## multiplicatif. Laissé à 0 (désactivé) : plus aucun bâtiment ne s'en sert
## actuellement (le Puits de Sang, seul à l'utiliser jusqu'ici, est repassé
## à la formule générique — base fixe/min +25% par serviteur, demande
## explicite), gardé disponible pour un futur bâtiment qui en aurait besoin.
@export var flat_yield_per_servant: float = 0.0

## Si vrai, produces_resource tombe à ZÉRO tant qu'aucun serviteur n'est
## assigné (voir Building.production_per_min/production_stall_reason) —
## contrairement au producteur passif classique (Puits de Sang, Charnier
## Ancestral), qui produit sa base même sans personne. La base de niveau et
## le bonus par serviteur (staff_multiplier) restent sinon inchangés une fois
## staffé : seul le "tout ou rien" à zéro serviteur diffère. Demandé pour la
## Carrière Bénie/le Verger Nocturne ("je veux que la ressource se farm
## automatiquement quand une unité est présente dans le bâtiment"), en
## remplacement de leur ancienne production manuelle par lots (voir
## manual_production, désormais false pour ces deux — retiré du même geste).
@export var requires_staff_to_produce: bool = false

## Recette de fabrication MANUELLE, distincte de produces_resource/
## consumes_resources (production passive continue) — voir Building.
## craft_secondary/Hud._build_craft_row. Débloquée à secondary_unlock_level,
## déclenchée par le joueur pour une QUANTITÉ choisie plutôt que produite en
## continu (demandé pour Bois renforcé/Bloc de Pierre, Nv.3 de la Scierie/
## Briqueterie) : convertit secondary_consumes_ratio unités de
## secondary_consumes_resource en 1 unité de secondary_produces_resource, par
## lot demandé, plafonné par le stock d'intrant ET la place restante dans le
## plafond de la ressource produite (jamais de gaspillage d'intrant au-delà
## de ce qui peut réellement être stocké, contrairement à la production
## passive automatique ci-dessus).
@export var secondary_produces_resource: String = ""
@export var secondary_consumes_resource: String = ""
@export var secondary_consumes_ratio: float = 2.0
@export var secondary_unlock_level: int = 0

@export var level_costs: Array[Dictionary] = []
@export var level_build_seconds: Array[float] = []
@export var level_hp: Array[int] = []
@export var level_production_per_min: Array[float] = []
@export var level_storage_bonus: Array[int] = []
@export var level_damage: Array[int] = []
@export var level_range: Array[float] = []
@export var level_attack_interval: Array[float] = []
@export var level_housing_bonus: Array[int] = []
@export var level_grid_size: Array[int] = [] # is_town_hall only : taille (côté) de la grille par niveau
## Id de TechData requis pour ATTEINDRE ce niveau (voir Building.can_upgrade,
## Hud._refresh_building_panel) — "" = aucune condition au-delà du coût
## habituel. Générique : n'importe quel bâtiment peut s'en servir.
@export var level_required_tech: Array[String] = []
## Ère minimale (TechManager.current_age_index()) requise pour ATTEINDRE ce
## niveau (voir Building.can_upgrade) — -1 = aucune condition d'ère à ce
## niveau. is_town_hall only pour l'instant (voir throne.tres : chaque
## montée de niveau du Trône exige d'avoir atteint l'ère correspondante).
## Remplace, pour le Trône, l'ancien schéma "une techno dédiée par niveau"
## (level_required_tech ci-dessus) : les seules technologies qui y étaient
## référencées ("avancee_age_*") ont été supprimées — chaque ère se calcule
## désormais à partir de plusieurs déclencheurs alternatifs possibles (voir
## TechManager.AGE_TRIGGER_TECHS), plus une techno unique qu'on pourrait
## encore nommer ici.
@export var level_required_age: Array[int] = []


func _idx(lvl: int, arr: Array) -> int:
	if arr.is_empty():
		return -1
	return clampi(lvl - 1, 0, arr.size() - 1)


func max_level() -> int:
	return level_costs.size()


func cost_for_level(lvl: int) -> Dictionary:
	var i := _idx(lvl, level_costs)
	return level_costs[i] if i >= 0 else {}


func build_seconds_for_level(lvl: int) -> float:
	var i := _idx(lvl, level_build_seconds)
	return level_build_seconds[i] if i >= 0 else 0.0


func hp_for_level(lvl: int) -> int:
	var i := _idx(lvl, level_hp)
	return level_hp[i] if i >= 0 else 1


func production_for_level(lvl: int) -> float:
	var i := _idx(lvl, level_production_per_min)
	return level_production_per_min[i] if i >= 0 else 0.0


func storage_for_level(lvl: int) -> int:
	var i := _idx(lvl, level_storage_bonus)
	return level_storage_bonus[i] if i >= 0 else 0


func damage_for_level(lvl: int) -> int:
	var i := _idx(lvl, level_damage)
	return level_damage[i] if i >= 0 else 0


func range_for_level(lvl: int) -> float:
	var i := _idx(lvl, level_range)
	return level_range[i] if i >= 0 else 0.0


func attack_interval_for_level(lvl: int) -> float:
	var i := _idx(lvl, level_attack_interval)
	return level_attack_interval[i] if i >= 0 else 1.0


func housing_for_level(lvl: int) -> int:
	var i := _idx(lvl, level_housing_bonus)
	return level_housing_bonus[i] if i >= 0 else 0


func grid_size_for_level(lvl: int) -> int:
	var i := _idx(lvl, level_grid_size)
	return level_grid_size[i] if i >= 0 else 24


func required_tech_for_level(lvl: int) -> String:
	var i := _idx(lvl, level_required_tech)
	return String(level_required_tech[i]) if i >= 0 else ""


func required_age_for_level(lvl: int) -> int:
	var i := _idx(lvl, level_required_age)
	return int(level_required_age[i]) if i >= 0 else -1


## Voir level_sprite_paths — replie sur sprite_path (identique à tous les
## niveaux) quand level_sprite_paths est vide, exactement comme avant pour
## tout bâtiment sans variante par niveau.
func sprite_path_for_level(lvl: int) -> String:
	var i := _idx(lvl, level_sprite_paths)
	return String(level_sprite_paths[i]) if i >= 0 else sprite_path
