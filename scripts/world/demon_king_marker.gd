class_name DemonKingMarker
extends VillageMarker

## Le Roi Démon, adversaire final du jeu. Étend VillageMarker pour RÉUTILISER
## tel quel tout son système de combat (composition de troupe, trajet,
## barres de vie, victoire/défaite) plutôt que d'en réinventer un second en
## parallèle (demandé, suite à l'audit : "réutiliser le système d'assaut
## existant" pour cette première version). Race dédiée "demon_king" (voir
## RACE_POWER_MULT dans VillageMarker et WorldMapController.VILLAGE_RACES)
## distincte de la race "demon" ordinaire (un campement rare mais classique,
## qui continue d'exister séparément sur la Carte) : le Roi Démon N'EST PAS
## un simple campement, seulement techniquement bâti sur la même classe.
##
## Apparition : voir world_map_controller._maybe_spawn_demon_king, qui
## l'ajoute dès que TechManager atteint l'Âge de l'Argent et de l'Or
## (TechManager.AGE_NAMES[4]) et déclenche par ailleurs (voir empire_view.
## _on_tech_age_advanced) le dialogue "dlg_demon_king_war" — purement
## narratif, aucun rapport avec l'attaquabilité.
##
## Inattaquable tant que le joueur n'a pas terminé une seconde série de
## dialogue, déclenchée à l'Âge des Reliques Primordiales (voir
## DialogueDatabase.dlg_demon_king_confrontation) : voir can_configure_assault
## ci-dessous, qui ajoute cette condition à celles de VillageMarker.
##
## Une victoire ici ne suit PAS le chemin normal de VillageMarker._resolve_
## victory (butin + cooldown, réattaquable plus tard, voir "loot_resources"
## vide dans WorldMapController.VILLAGE_RACES["demon_king"]) : voir
## world_map_controller._on_village_combat_resolved, qui distingue ce cas
## précis pour déclencher la cinématique de fin à la place — vaincu une
## bonne fois pour toutes, jamais rejouable (voir QuestManager flag
## "demon_king_defeated").

const SPRITE_PATH := "res://assets/images/world_map/roi_demon.png"
const RACE_ID := "demon_king"


## Remplace l'ancien setup(size_cells) (voir historique) : délègue
## entièrement à VillageMarker.setup, qui construit déjà tout le visuel
## nécessaire (image dédiée via sprite_paths, nom/niveau, barres de combat)
## — plus besoin d'un _build_visual() séparé ici.
func setup_as_demon_king(size_cells: Vector2i) -> void:
	setup(Loc.t("Empire du Roi Démon"), Color(0.35, 0.05, 0.08), "!", size_cells, RACE_ID, [], MAX_LEVEL, [SPRITE_PATH], 0, false)
	# Contrairement à un campement ordinaire, son identité n'a jamais eu
	# besoin d'être "découverte" par une troupe (voir VillageMarker.scouted) —
	# il s'annonce lui-même dès son apparition (voir dlg_demon_king_war).
	scouted = true
	# Son niveau (MAX_LEVEL, fixe) n'a pas à suivre la progression du Trône
	# comme un campement ordinaire (voir WorldMapGenerator.
	# random_level_for_throne/world_map_controller._instantiate_village_entry) :
	# verrouillé dès la création, une bonne fois pour toutes.
	level_finalized = true


## Voir le commentaire d'en-tête : la confrontation finale reste verrouillée
## tant que le joueur n'a pas terminé le dialogue dédié, même si l'entité
## elle-même est déjà visible et scoutée depuis l'Âge de l'Argent et de l'Or.
func can_configure_assault() -> bool:
	return super.can_configure_assault() and QuestManager.has_flag("demon_king_confrontation_ready")
