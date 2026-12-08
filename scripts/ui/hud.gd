class_name Hud
extends CanvasLayer

## Toute l'interface de la vue Empire, construite en code (aucun .tscn) :
## barre de ressources, menu de construction, panneau de bâtiment (avec
## entraînement d'unités), journal de quêtes et boîte de dialogue à choix.
## empire_view.gd pilote cette classe via ses méthodes publiques et écoute
## ses signaux pour les actions qui touchent la grille/les ressources.

signal build_requested(data: BuildingData)
signal upgrade_requested(building: Building)
signal train_requested(unit_data: UnitData, building: Building)
signal attack_pressed
signal menu_requested
signal servant_assign_requested(building: Building, unit_id: String)
signal servant_unassign_requested(building: Building, slot_index: int)
signal servant_evolve_requested(building: Building, affinity: String)
## Second palier (voir Building.ascend_servant) — pas d'affinité en
## paramètre : ascend_servant() lit déjà data.evolution_affinity lui-même,
## un seul palier possible par bâtiment.
signal servant_ascend_requested(building: Building)
## Rituel de l'Autel du Sang (voir Building.brew_blood/BLOOD_RECIPES) — même
## principe que servant_evolve_requested : Hud ne fait qu'émettre l'intention,
## empire_view.gd effectue le geste réel puis rafraîchit le panneau.
signal brew_blood_requested(building: Building, blood_id: String)
## Fabrication manuelle d'une quantité choisie (voir BuildingData.
## secondary_produces_resource/Building.craft_secondary) — empire_view.gd
## effectue le geste réel (spend/grant), Hud ne fait qu'exprimer l'intention
## du joueur, comme le reste des signaux ci-dessus.
signal craft_requested(building: Building, amount: int)
## Lance un lot de production manuelle (voir BuildingData.manual_production/
## Building.start_manual_production) — même principe que craft_requested :
## Hud exprime seulement l'intention, empire_view.gd effectue le geste réel.
signal produce_requested(building: Building, amount: int)
signal tech_research_requested(tech_id: String)
signal move_requested(building: Building)
signal destroy_requested(building: Building)
signal destroy_confirmed(building: Building, refund: Dictionary)
signal sacrifice_requested(selection: Dictionary)
## Émis quand un contrat de Guilde est réellement validé (voir _apply_effect,
## "collect_guild_reward") — empire_view.gd s'y abonne pour détecter la toute
## première validation du joueur (voir quest_guild_contract).
signal guild_reward_collected(guild_quest_id: String)

const TOP_BAR_HEIGHT := 56.0
const BOTTOM_BAR_HEIGHT := 68.0
const BUILD_TRAY_HEIGHT := 158.0
const BUILD_CATEGORIES := ["Production", "Militaire", "Défense", "Décoration"]
## +40 par rapport à l'ancienne largeur (380) : compense exactement le
## padding intérieur des side bars, lui aussi élargi de 14 à 34 (voir
## _build_population_panel et consorts) pour dégager les coins illustrés
## ornate de GothicPanel (bien plus larges que les fins liserés d'avant) —
## la largeur de contenu utile reste donc inchangée.
const QUEST_PANEL_WIDTH := 420.0
## Largeur de plus dépassant du bord de l'écran côté COLLÉ à ce bord (demandé,
## capture à l'appui : "je voudrais qu'elle soit légèrement en dehors de
## l'écran, pour ne pas voir la bordure") — chaque side bar (Population,
## Sangs, Autres ressources, Bâtiment, Journal des quêtes, Défense, panneau
## d'info et Journal des événements de la Carte du monde) déborde désormais
## de cette valeur côté écran, tout en gardant sa largeur ET son bord
## INTÉRIEUR (côté jeu, jamais tronqué) inchangés — seul le bord côté écran
## (jusqu'ici visible avec un fin espace avant la bordure) sort du cadre.
const SIDEBAR_EDGE_BLEED := 20.0
const TOOLTIP_WIDTH := 460.0
## +20 par rapport à l'ancienne valeur (170) : marge de sécurité pour les
## bâtiments de Défense (voir _building_tooltip_stats/is_defense), dont la
## ligne de stats cumule Dégâts+Portée ET Serviteurs assignables ET Coût —
## sensiblement plus longue que les 1-2 bits des autres catégories, ce qui
## faisait déborder le popup hors de son cadre fixe au survol (bug signalé :
## "le popin clignote" sur les bâtiments de Défense du menu bâtiments).
const TOOLTIP_HEIGHT := 190.0
const TOOLTIP_GAP := 8.0
## Icônes épée/bouclier/cœur du panneau Population (voir stat_icon.gd) — pas
## de class_name sur ce script (voir son commentaire d'en-tête), chargé ici
## comme mood_smiley.gd/dashed_slot.gd.
const StatIconScript := preload("res://scripts/ui/stat_icon.gd")
const TYPING_CHARS_PER_SEC := 45.0
const RESOURCE_LABEL_FONT_SIZE := 12
## Élargi de 10 à 22 : laisse la place au médaillon (deco_up_center) des
## side bars ornate, qui dépasse de 14px au-dessus de leur bord haut (voir
## GothicPanel.ORNATE_DECO_STRADDLE) sans jamais chevaucher la barre du haut.
const SIDE_PANEL_TOP_GAP := 22.0

## Tous les noms d'affichage de ressources en un seul endroit — repris par
## resource_display_name(), utilisé aussi bien ici que sur la Carte du monde
## (voir world_map_controller.gd) pour ne plus dupliquer ces libellés dans
## chaque fichier.
const RESOURCE_DISPLAY_NAMES := {
	"blood": "Sang", "bone_dust": "Os", "wood": "Bois", "stone": "Pierre", "iron": "Fer", "coal": "Charbon",
	"plank": "Planche", "brick": "Brique", "steel": "Acier",
	"blood_orc": "Sang d'Orc", "blood_elf": "Sang d'Elfe",
	"blood_werewolf": "Sang de Loup-Garou", "blood_witch": "Sang de Sorcière", "blood_demon": "Sang de Démon",
	"copper_ore": "Minerai de Cuivre", "silver_ore": "Minerai d'Argent", "gold_ore": "Minerai d'Or",
	"mithril": "Mithril", "obsidian": "Obsidienne", "adamantine": "Adamantine",
	"reinforced_wood": "Bois Renforcé", "stone_block": "Bloc de Pierre",
	"copper_ingot": "Lingot de Cuivre", "gold_ingot": "Lingot d'Or", "refined_steel": "Acier Raffiné",
	"population": "Population",
	"tech_point": "Technologie",
}

## Ordre d'affichage dans le bouton "Sang" et son panneau (voir
## _build_blood_panel) : le sang classique d'abord, puis les sangs spéciaux.
const BLOOD_IDS := ["blood", "blood_orc", "blood_elf", "blood_werewolf", "blood_witch", "blood_demon"]

## Ressources "primaires" (brutes, non raffinées) affichées inline dans le
## long bouton à côté du Sang — identique sur la Carte du monde.
const PRIMARY_RESOURCE_IDS := ["bone_dust", "wood", "stone", "copper_ore", "iron", "coal"]

## Le reste des ressources (raffinées, lingots, minerais précieux/exotiques),
## groupées avec un titre de section (séparateurs) — affichées dans le
## panneau ouvert depuis le bouton "Ressources primaires".
const SECONDARY_RESOURCE_GROUPS := [
	{"title": "Matériaux raffinés", "ids": ["plank", "brick", "steel", "reinforced_wood", "stone_block"]},
	{"title": "Lingots", "ids": ["copper_ingot", "gold_ingot", "refined_steel"]},
	{"title": "Minerais et matériaux précieux", "ids": ["silver_ore", "gold_ore", "mithril", "obsidian", "adamantine"]},
]

var throne_level: int = 1
var throne_placed: bool = true
## Référence arrière vers empire_view.gd (pas de class_name sur ce script,
## voir son commentaire d'en-tête — Node non typé) posée juste après sa
## création (hud.empire_view = self), à l'inverse de tout le reste de cette
## classe qui n'exprime que des intentions via signal : seul point d'accès de
## la Hud à buildings_container, nécessaire pour lister les bâtiments de
## défense posés (voir _refresh_defense_panel/empire_view.get_defense_buildings).
var empire_view: Node
## Voir empire_view.built_unique_ids / BuildingData.is_unique — poussé ici
## par set_built_unique_ids à chaque changement, lu par _select_build_category
## (via GameData.buildable_buildings) exactement comme throne_placed.
var built_unique_ids: Dictionary = {}

var _top_bar: HBoxContainer
var _top_bar_panel: GothicPanel
var _bottom_bar_panel: GothicPanel
var _blood_button: Button
## Débit affiché à côté du montant (voir _build_top_bar/_refresh_top_bar) —
## ajouté suite à l'audit UI.
var _blood_rate_label: Label
## resource_id -> Label, rempli par Hud.make_multi_resource_button pour le
## "gros bouton" des ressources primaires (voir _build_top_bar).
var _primary_labels: Dictionary = {}
var _throne_label: RichTextLabel
## Bouton transparent superposé à _throne_label (demandé : transformer
## "Trône" en bouton) — un Button séparé plutôt que rendre _throne_label
## cliquable lui-même : un RichTextLabel capte mal les clics et perdrait la
## mise en forme BBCode (voir vampiric_title_bbcode) si on le remplaçait par
## un Button à texte simple.
var _throne_button: Button
## Label, pas Button (voir make_icon_value_button) : l'icône Population et
## le texte "X/Y" partagent désormais le même fond intégré, le clic étant
## capté par un Button transparent séparé à l'intérieur de ce fond.
var _population_button: Label
var _quests_button: Button
var _tech_button: Button

var _population_panel: GothicPanel
var _population_list: VBoxContainer

## Sidebar résumant les défenses de la cité (voir _refresh_defense_panel) —
## ouverte depuis _throne_button (demandé). _defense_summary_label : les
## totaux (Attaque/PV/bâtiments/défenseurs) ; _defense_list : une rangée par
## bâtiment de défense (voir BuildingData.is_defense).
var _defense_panel: DefensePanel
var _mood_smiley: Control
var _day_night_clock: Control

var _blood_panel: GothicPanel
var _blood_list: VBoxContainer
var _primary_panel: GothicPanel
var _primary_list: VBoxContainer

var _build_menu: GothicPanel
var _build_list: HBoxContainer
var _build_menu_button: Button
var _current_build_category: String = ""
var _category_buttons: Dictionary = {}

var _placement_hint: Label

var _build_tooltip: GothicPanel
var _tooltip_title: Label
var _tooltip_desc: Label
var _tooltip_stats: Label
var _tooltip_missing: Label

var _building_panel: GothicPanel
## Contenu défilant du panneau bâtiment (voir _build_building_panel) — gardé
## pour appeler Hud.collapse_separators dessus après chaque rafraîchissement
## (voir _refresh_building_panel).
var _building_content_box: VBoxContainer
var _building_title: RichTextLabel
var _building_desc: Label
var _building_stats: Label
## Cadre autour du libellé + de la rangée de cases (voir
## _rebuild_servant_slots) — demande explicite : la zone d'ajout de
## serviteurs doit être visuellement délimitée, pas flotter entre deux
## séparateurs.
var _servant_slots_frame: PanelContainer
var _servant_slots_label: Label
var _servant_slots_row: HBoxContainer
## Pendant de _servant_slots_frame pour les bâtiments de stockage (Entrepôt/
## Ossuaire/Coffre-Fort Osseux) — demandé : "retire la zone d'ajout de
## serviteur... ajoute l'augmentation de stockage pour chaque ressource
## augmentée, avec les images". Même cadre que _servant_slots_frame (même
## bloc de collapse_separators, voir _rebuild_servant_slots) : jamais visible
## en même temps que lui, l'un remplace l'autre selon data.is_storage.
var _storage_bonus_frame: PanelContainer
var _storage_bonus_list: HFlowContainer
## L'évolution (premier ET second palier, voir BuildingData.
## evolution_affinity/evolution_tier2_unit) n'a plus de boutons dédiés
## séparés depuis l'harmonisation demandée ("l'affichage de l'évolution des
## thralls tranche trop avec le reste des bâtiments") : elle apparaît
## désormais comme deux cartes de plus dans _train_list, au même titre que
## les unités entraînables, chacune portant son propre bouton d'action (voir
## _build_evolution_recipe_row) — rien à déclarer ici.
## Fabrication manuelle (voir Building.craft_secondary/craft_requested) :
## sélecteur de quantité (+/-) borné à [1, Building.max_craftable_secondary()]
## et bouton de validation, visible seulement quand can_craft_secondary().
var _craft_row: HBoxContainer
var _craft_recipe: VBoxContainer
var _craft_icon: TextureRect
var _craft_qty_label: LineEdit
var _craft_minus_btn: Button
var _craft_plus_btn: Button
var _craft_max_btn: Button
var _craft_btn: Button
## Remis à 1 à chaque ouverture du panneau bâtiment (voir open_building_panel)
## — pas de raison de garder la quantité choisie pour un AUTRE bâtiment.
var _craft_quantity: int = 1
## Production manuelle (voir BuildingData.manual_production/Building.
## start_manual_production/produce_requested) : même sélecteur -/valeur/+ que
## la fabrication manuelle ci-dessus, mais pour produces_resource lui-même
## (Scierie, Aciérie, Briqueterie, Carrière Bénie, Autel du Sang, Fonderie de
## Fer, Verger Nocturne) — plus un statut affichant le lot en cours, s'il y
## en a un (voir Building.production_batch_remaining).
var _produce_row: HBoxContainer
var _produce_recipe: VBoxContainer
var _produce_status_label: Label
var _produce_progress_bar: ProgressBar
var _produce_pending_label: Label
var _produce_pause_label: Label
var _produce_icon: TextureRect
var _produce_qty_label: LineEdit
var _produce_minus_btn: Button
var _produce_plus_btn: Button
var _produce_max_btn: Button
var _produce_btn: Button
var _produce_quantity: int = 1
## Dimensions PARTAGÉES par les rangées fabrication/production/activité du
## panneau bâtiment (voir _build_craft_row et alentours) — demandé
## ("normalise la taille des barres etc") : icône, boutons -/+ et étiquette
## de quantité prennent tous la même taille d'une rangée à l'autre plutôt que
## des valeurs choisies indépendamment.
const PANEL_ROW_ICON_SIZE := 20.0
const PANEL_ROW_BUTTON_SIZE := Vector2(28, 24)
const PANEL_ROW_QTY_LABEL_SIZE := Vector2(48, 24)
## Barre d'activité générique (voir Building._refresh_activity_visual, son
## équivalent au-dessus du bâtiment dans l'Empire) : icône de ce qui est
## produit/entraîné + barre de progression — entraînement (progression
## réelle), sinon production active (manuelle en cours OU passive continue,
## Puits de Sang/Charnier Ancestral compris), sous forme d'un cycle répété
## (voir Building._passive_cycle_time). Masquée en construction (déjà
## couvert par _building_stats) ou si rien n'est en cours.
var _activity_row: HBoxContainer
var _activity_icon: TextureRect
var _activity_bar: ProgressBar
var _activity_label: Label
## Carte encadrée (même stylebox que _servant_slots_frame) pour l'amélioration
## de niveau — demandé ("intègre le bouton de façon plus ergonomique, plus
## jolie") : remplace l'ancien bouton géant au texte façon
## "Améliorer (Nv.X) — 350 Sang, 200 Os" par un titre, une rangée d'icônes de
## coût (colorées en rouge celles qui manquent, voir _refresh_building_panel)
## puis un bouton "Améliorer" compact — même langage visuel que les rangées
## de fabrication/production juste au-dessus.
var _building_upgrade_card: PanelContainer
var _building_upgrade_title: Label
## Voir BuildingData.evolution_tier2_unit — annonce l'unité que ce niveau
## débloquera (ex. "Débloque l'unité « Seigneur Thrall »"), quand ce prochain
## niveau est justement celui-là (evolution_tier2_min_level). Vide/masqué
## sinon : la plupart des niveaux ne débloquent aucune unité par ce biais.
var _building_upgrade_unlock_label: Label
var _building_upgrade_cost_row: HBoxContainer
var _building_upgrade_btn: Button
## Voir BuildingData.level_required_tech — message en rouge affiché à la
## place du bouton "Améliorer" quand le SEUL blocage est une technologie
## manquante (jamais les ressources, déjà couvertes par le bouton grisé/
## masqué existant).
var _building_upgrade_lock_label: Label
var _building_move_btn: Button
var _building_destroy_btn: Button
var _train_title: Label
var _train_list: VBoxContainer
var _sacrifice_title: Label
var _sacrifice_list: VBoxContainer
var _sacrifice_footer: VBoxContainer
var _sacrifice_selection: Dictionary = {}
## Section de la Guilde des Aventuriers (voir BuildingData.is_guild) :
## remplace entraînement/sacrifice/serviteurs quand le bâtiment ouvert en est
## une — un contrat par ligne (portrait, titre, résumé, bouton "Lire"), voir
## _refresh_building_panel.
var _guild_board_title: Label
## Décompte "Nouveau contrat dans : Xm Ys" (voir GuildManager.
## seconds_until_next_quest/_guild_next_quest_text) — tenu à jour par
## _refresh_building_panel comme le reste du panneau, tant que la Guilde est
## le bâtiment ouvert.
var _guild_next_label: Label
var _guild_board_list: VBoxContainer
## Une rangée par unité en file (icône + barre de progression, voir
## _refresh_training_queue) — remplace l'ancien résumé en une ligne de
## texte, pour voir d'un coup d'œil combien d'unités sont en préparation et
## où en est chacune.
var _queue_rows: VBoxContainer
## "Signature" de la dernière reconstruction de _queue_rows (un id d'unité
## par emplacement, "" pour un emplacement vide) + le bâtiment pour lequel
## elle a été construite — voir _refresh_training_queue : tant que ni l'un
## ni l'autre ne change, les boutons existants sont réutilisés TELS QUELS
## (juste leurs valeurs mises à jour) au lieu d'être détruits et recréés.
var _queue_rows_signature: Array = []
var _queue_rows_building: Building = null

## Même principe que _queue_rows_signature ci-dessus, pour le tableau de la
## Guilde et la liste de sacrifice — bug signalé : le bouton "Lire" d'un
## contrat restait impossible à cliquer, exactement le même mécanisme que
## celui décrit ci-dessus pour les cases d'entraînement (voir
## _refresh_training_queue) : _refresh_building_panel tout entier tourne à
## CHAQUE frame tant qu'une exhumation est en cours n'importe où dans
## l'Empire (ArmyManager.training_changed) — sans ce garde-fou, il détruisait
## et recréait le bouton "Lire" à chaque frame, et un vrai clic souris (appui
## puis relâchement sur deux frames distinctes) tombait presque toujours à
## cheval entre l'ancien bouton et son remplaçant, qui ne reçoivent chacun
## qu'une moitié du clic.
var _guild_board_signature: String = ""
var _guild_board_building: Building = null
var _sacrifice_signature: String = ""
var _sacrifice_building: Building = null
## Même principe pour les cases d'assignation de serviteurs (voir
## _rebuild_servant_slots) — bug signalé : les cases "+" restaient
## impossibles à cliquer, même cause que "Lire"/"Sacrifier" ci-dessus.
var _servant_slots_signature: String = ""
var _servant_slots_building: Building = null

## Même principe pour la liste de cartes "Production :" (voir _refresh_
## building_panel) — bug signalé ("le bouton Évoluer n'est plus cliquable
## tant que l'évolution en cours n'est pas terminée") : ArmyManager.
## training_changed est émis à CHAQUE frame tant qu'une file d'entraînement
## tourne quelque part (voir Building._tick_train_queue), et refresh_open_
## building_panel y est abonné — sans garde, cette liste entière (icônes,
## styleboxes, boutons) était détruite et reconstruite 60 fois par seconde
## dès qu'une évolution (ou n'importe quel entraînement) était en cours,
## exactement le même piège déjà corrigé pour les cases de serviteurs et la
## file elle-même ci-dessus/ci-dessous — un vrai clic tombait alors presque
## toujours entre l'ancienne carte et sa remplaçante.
var _train_list_signature: String = ""
var _train_list_building: Building = null

var _destroy_confirm_panel: GothicPanel
## Fond assombri bloquant les clics (voir _dialogue_backdrop pour le même
## principe) — bug corrigé, signalé à l'audit UI : ni cette popin ni
## _unit_pick_panel n'en avaient jusqu'ici, contrairement à la boîte de
## dialogue, laissant les boutons/la carte sous-jacents visibles ET
## potentiellement cliquables pendant qu'une confirmation reste ouverte.
var _destroy_confirm_backdrop: ColorRect
var _destroy_confirm_label: Label
var _pending_destroy_building: Building = null
var _pending_destroy_refund: Dictionary = {}

var _unit_pick_panel: GothicPanel
## Voir _destroy_confirm_backdrop ci-dessus, même principe.
var _unit_pick_backdrop: ColorRect
var _unit_pick_title: Label
var _unit_pick_list: VBoxContainer
var _picker_building: Building = null

var _tech_panel: GothicPanel
var _tech_scroll: ScrollContainer
var _tech_canvas: TechTreeCanvas
## Rappel du solde de Technologie (voir ResourceManager) affiché en tête du
## panneau — demande explicite : cette ressource doit être visible dans la
## fenêtre des technologies elle-même, pas seulement sur chaque carte de
## coût (voir Hud.build_cost_row, déjà générique sur tech.cost).
var _tech_resource_label: Label
## Info-bulle affichée au survol d'une techno de BÂTIMENT (voir
## TechTreeCanvas.tech_hover_started/_show_tech_tooltip) : ajoutée comme
## sibling de _tech_panel directement sur le Hud (comme _build_tooltip),
## PAS comme second enfant de _tech_panel (un PanelContainer, qui imposerait
## sa propre taille et casserait l'ancrage manuel — même bug déjà rencontré
## avec le cadenas de TechTreeCanvas._build_node).
var _tech_tooltip: GothicPanel
var _tech_tooltip_title: Label
var _tech_tooltip_desc: Label

var _age_banner: Control
var _age_banner_label: Label
var _age_banner_timer: Timer

var _quest_journal: GothicPanel
var _quest_list: VBoxContainer
## Identifiants ("quest:<id>"/"guild:<gid>") des lignes actuellement
## affichées, dans l'ORDRE d'affichage — voir _rebuild_quest_journal, qui
## compare ce tableau à l'ensemble désiré à chaque rafraîchissement pour
## savoir s'il peut se contenter d'une mise à jour EN PLACE plutôt que de
## détruire tous les boutons.
var _quest_journal_rendered_ids: Array = []
## Widgets d'un contrat de Guilde affiché (objective_lbl/validate_btn) —
## voir _rebuild_quest_journal, mis à jour en place quand l'ensemble des
## lignes n'a pas changé.
var _guild_row_widgets: Dictionary = {} # gid (String) -> {"objective": Label, "validate_btn": Button}

var _dialogue_backdrop: ColorRect
var _dialogue_panel: GothicPanel
var _dialogue_portrait_frame: PanelContainer
var _dialogue_portrait: TextureRect
var _dialogue_speaker: Label
var _dialogue_text: Label
var _dialogue_choices: VBoxContainer

## Historique des répliques déjà lues PENDANT la conversation en cours
## (voir start_dialogue, qui le vide à chaque nouvelle conversation, et
## _show_dialogue_node, qui y ajoute chaque nœud affiché) — ajouté suite à
## l'audit UI : aucun moyen de relire une ligne qui a déjà défilé n'existait
## auparavant. [{"speaker": String, "text": String}].
var _dialogue_history: Array = []
var _dialogue_history_btn: Button
var _dialogue_history_panel: GothicPanel
var _dialogue_history_list: VBoxContainer

var _dialogue_id: String = ""
var _dialogue_node_id: String = ""
var _dialogue_quest_id: String = ""
## True quand ce dialogue est REJOUÉ depuis un contrat de Guilde déjà actif
## ("Parler" du Journal des Quêtes, voir _rebuild_quest_journal) plutôt que
## lu pour la première fois — voir _show_dialogue_node, qui remplace alors
## le choix final Accepter/Refuser par un simple "Fermer" (signalé :
## proposer Accepter/Refuser une seconde fois sur un contrat déjà pris en
## charge n'a aucun sens).
var _dialogue_replay: bool = false

var _typing_active: bool = false
var _typing_full_text: String = ""
var _typing_chars_shown: float = 0.0
var _current_building: Building = null

var _known_available_quest_ids: Array = []
var _quests_highlight_active: bool = false
var _quests_pulse_tween: Tween

## Badge "nouveauté" sur le bouton Arbre technologique (voir _refresh_tech_
## badge) — même mécanisme que le badge Quêtes ci-dessus (demandé, suite à
## l'audit UI : seul le bouton Quêtes signalait une nouveauté, alors qu'une
## technologie nouvellement chercheable — ses prérequis viennent d'être
## satisfaits — passe tout aussi facilement inaperçue au milieu d'un arbre
## de 37 cases).
var _tech_badge_exclamation: TextureRect
var _known_researchable_tech_ids: Array = []
var _tech_highlight_active: bool = false
var _tech_pulse_tween: Tween
var _quests_badge_exclamation: TextureRect

var _quest_banner: Control
var _quest_banner_label: Label
var _quest_banner_timer: Timer

## Empile en haut à droite, de haut en bas : le toast de résultat, la liste de
## prompts "prendre le commandement" et la liste de barres de progression
## (voir _build_toast_ui/_build_assault_prompt_ui/_build_assault_progress_ui)
## — un VBoxContainer plutôt que trois panneaux à décalage fixe indépendants
## (bug corrigé, signalé par capture : deux prompts empilés poussaient déjà
## sous le panneau de progression suivant, à décalage fixe) : la hauteur
## réelle de chacun (variable — un prompt de plus, un butin affiché ou non...)
## pousse naturellement les suivants, jamais un chevauchement.
var _notif_stack: VBoxContainer

## Notification de résultat de bataille en haut à droite (voir
## show_battle_toast) — même principe que world_map_controller._toast_panel/
## _show_battle_toast (voir Hud.build_battle_toast_card pour la carte
## partagée par les deux écrans), pour que "Le Commandant a résolu un assaut
## pendant que vous étiez dans l'Empire" (voir empire_view._on_battle_report)
## reçoive le même traitement qu'une bataille résolue en direct sur la Carte,
## plutôt que l'ancienne grande bannière "Quête accomplie" — signalé, une
## défaite n'est pas une quête accomplie.
var _toast_panel: GothicPanel
var _toast_content: MarginContainer
var _toast_request_id: int = 0

## Notifications "prendre le commandement d'un assaut" (voir show_assault_
## prompt/empire_view._on_assault_arrival) — une LISTE (demandé : "il peut
## avoir plusieurs assauts en même temps"), une rangée par campement dont la
## troupe vient d'arriver, chacune avec son propre compte à rebours cliquable
## — jamais un encart unique réutilisé/écrasé par la prochaine arrivée. Sous
## le toast de résultat ci-dessus, jamais superposée (même principe que
## world_map_controller._raid_alert_panel/_toast_panel). Le compte à rebours
## de chaque rangée est purement cosmétique : l'autorité réelle sur le délai
## reste WorldMapTicker.command_deadline_unix (voir son commentaire).
var _assault_prompt_panel: GothicPanel
var _assault_prompt_list: VBoxContainer
var _assault_prompt_timer: Timer
## cell (Vector2i) -> {"row": Control, "timer_label": Label, "deadline": float}
var _assault_prompt_rows: Dictionary = {}

## Barres de progression des troupes actuellement EN ROUTE vers un campement
## (voir refresh_assault_progress/empire_view._init_assault_progress/_push_assault_progress,
## demandé : "suivre la progression de ces assauts", plusieurs en même
## temps) — sous les notifications ci-dessus, jamais superposée.
var _assault_progress_panel: GothicPanel
var _assault_progress_list: VBoxContainer
## cell (Vector2i) -> {"row": Control, "bar": ProgressBar}
var _assault_progress_rows: Dictionary = {}

var _corner_nav_button: Button
var _tutorial_highlight: TutorialHighlight


func _ready() -> void:
	_build_top_bar()
	_build_bottom_bar()
	_build_placement_hint()
	_build_build_menu()
	_build_build_tooltip()
	_build_population_panel()
	_build_defense_panel()
	_build_blood_panel()
	_build_primary_panel()
	_build_building_panel()
	_build_destroy_confirm_panel()
	_build_unit_picker()
	_build_quest_journal()
	_build_tech_panel()
	_build_age_banner()
	_build_quest_complete_banner()
	_build_notif_stack()
	_build_toast_ui()
	_build_assault_prompt_ui()
	_build_assault_progress_ui()
	# Boîte de dialogue construite en dernier : ses enfants (dont le fond
	# assombri qui bloque les clics) doivent rester au-dessus de tous les
	# autres panneaux du Hud tant qu'un dialogue est actif.
	_build_dialogue_box()

	# Bug corrigé : ce bouton était construit tôt (_build_bottom_bar, 2e
	# appel ci-dessus) donc tous les panneaux construits après lui dans ce
	# _ready() (bâtiments, journal de quêtes, arbre technologique...) se
	# retrouvaient au-dessus de lui dans l'ordre de dessin dès qu'ils
	# chevauchaient le coin bas-droit — le bouton "Carte" disparaissait
	# derrière eux. move_to_front() ici, après la construction de TOUT le
	# Hud, garantit qu'il reste toujours au premier plan.
	if _corner_nav_button != null:
		_corner_nav_button.move_to_front()

	# Contour du tutoriel (voir TutorialHighlight/set_tutorial_highlight) :
	# construit et passé au premier plan en tout dernier, pour pouvoir
	# entourer N'IMPORTE quel élément déjà construit ci-dessus, boutons de
	# navigation compris.
	_tutorial_highlight = TutorialHighlight.new()
	add_child(_tutorial_highlight)
	_tutorial_highlight.move_to_front()

	# Un CanvasLayer (Hud en est un) n'hérite pas automatiquement du thème
	# posé sur get_tree().root.theme : chaque Control ajouté directement
	# dessus doit recevoir le thème explicitement, sinon il retombe sur le
	# thème par défaut de Godot (bordures/couleurs génériques).
	for c in get_children():
		if c is Control:
			(c as Control).theme = UiTheme.theme

	ResourceManager.resources_changed.connect(_refresh_top_bar)
	ResourceManager.resources_changed.connect(_refresh_tech_resource_label)
	ResourceManager.resources_changed.connect(refresh_open_quest_journal)
	# Voir la barre d'activité (production/entraînement) du panneau bâtiment,
	# _refresh_building_panel — sans ceci, elle ne bougeait qu'aux actions
	# explicites (craft/produce...), jamais au simple écoulement du temps
	# pendant que le panneau reste ouvert.
	ResourceManager.resources_changed.connect(refresh_open_building_panel)
	ArmyManager.army_changed.connect(_refresh_top_bar)
	ArmyManager.army_changed.connect(refresh_open_quest_journal)
	ArmyManager.training_changed.connect(_refresh_training_queue)
	ArmyManager.training_changed.connect(refresh_open_building_panel)
	QuestManager.flags_changed.connect(_refresh_quest_badge)
	QuestManager.quest_completed.connect(func(_id: String) -> void: _refresh_quest_badge())
	TechManager.age_advanced.connect(_on_age_advanced)
	TechManager.tech_researched.connect(func(_id: String) -> void: refresh_open_quest_journal())
	TechManager.tech_researched.connect(func(_id: String) -> void: _refresh_tech_badge())
	TechManager.tech_researched.connect(func(_id: String) -> void:
		Fx.sparkles(self, _tech_button.get_global_rect().get_center(), 20)
	)
	GuildManager.board_changed.connect(_on_guild_board_changed)
	TimeManager.hour_changed.connect(func(_h: float) -> void: _refresh_top_bar())

	# Décompte "time" des contrats de Guilde actifs (voir GuildQuestData.
	# objective_type == "time") : rien ne le fait avancer visuellement sans
	# ce battement régulier tant que le Journal reste ouvert dessus.
	var guild_ticker := Timer.new()
	guild_ticker.wait_time = 1.0
	guild_ticker.autostart = true
	add_child(guild_ticker)
	guild_ticker.timeout.connect(refresh_open_quest_journal)

	_refresh_top_bar()
	_refresh_quest_badge()
	_refresh_tech_badge()
	_refresh_tech_resource_label()


func set_throne_level(lvl: int) -> void:
	throne_level = lvl
	_refresh_top_bar()
	_refresh_quest_badge()


func set_throne_placed(placed: bool) -> void:
	throne_placed = placed
	_refresh_top_bar()


func set_built_unique_ids(ids: Dictionary) -> void:
	built_unique_ids = ids
	if _build_menu != null and _build_menu.visible:
		_select_build_category(_current_build_category)


# ---------------------------------------------------------------- top bar --
## static : réutilisé tel quel par world_map_controller.gd pour que la barre
## de ressources de la Carte du monde soit visuellement identique à celle de
## l'Empire (même police compacte, mêmes colonnes empilées).
static func make_resource_label(color: Color) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", RESOURCE_LABEL_FONT_SIZE)
	return l


## Nom d'affichage d'une ressource (voir RESOURCE_DISPLAY_NAMES) — repris à
## la fois par l'Empire et la Carte du monde (voir
## world_map_controller._resource_display_name, qui délègue ici) pour ne
## plus dupliquer ces libellés dans chaque fichier.
static func resource_display_name(resource_id: String) -> String:
	return Loc.t(String(RESOURCE_DISPLAY_NAMES.get(resource_id, resource_id)))


## Construit une rangée "25 Sang + 5 Os" à partir d'un coût générique (voir
## BuildingData.cost_for_level/TechData.cost/UnitData.cost_blood+cost_bone_dust) :
## un Label par ressource, colorée en rouge dès qu'elle manque
## (ResourceManager n'en a pas assez pour ce montant précis) — pour que le
## joueur repère d'un coup d'œil l'origine exacte d'un blocage (bâtiment,
## technologie, unité) plutôt qu'un simple bouton grisé sans détail.
static func build_cost_row(cost: Dictionary, prefix: String = "", font_size: int = 0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	if prefix != "":
		var prefix_lbl := Label.new()
		prefix_lbl.text = prefix
		prefix_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		if font_size > 0:
			prefix_lbl.add_theme_font_size_override("font_size", font_size)
		row.add_child(prefix_lbl)
	var ids: Array = cost.keys()
	for i in range(ids.size()):
		var id: String = String(ids[i])
		var amount: float = float(cost[id])
		var lbl := Label.new()
		lbl.text = "%d %s" % [int(amount), resource_display_name(id)]
		if font_size > 0:
			lbl.add_theme_font_size_override("font_size", font_size)
		var missing: bool = ResourceManager.get_amount(id) < amount
		lbl.add_theme_color_override("font_color", Color(0.95, 0.25, 0.2) if missing else UiTheme.COL_TEXT_DIM)
		row.add_child(lbl)
		if i < ids.size() - 1:
			var sep := Label.new()
			sep.text = " + "
			if font_size > 0:
				sep.add_theme_font_size_override("font_size", font_size)
			sep.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
			row.add_child(sep)
	return row


## Icône de ressource + montant, coloré en rouge si CE montant précis manque
## (même logique que build_cost_row, mais avec une icône — voir
## make_resource_icon — plutôt qu'un nom en toutes lettres) : utilisée pour
## l'amélioration de bâtiment et l'entraînement d'unités (demandé : "encore
## aussi les zones de production d'unités"), plus compact et cohérent avec
## les rangées de fabrication/production.
static func make_cost_icon_pair(resource_id: String, amount: float, icon_size: float = PANEL_ROW_ICON_SIZE, font_size: int = 0) -> HBoxContainer:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 4)
	pair.add_child(make_resource_icon(resource_id, icon_size))
	var amount_lbl := Label.new()
	amount_lbl.text = str(int(amount))
	if font_size > 0:
		amount_lbl.add_theme_font_size_override("font_size", font_size)
	var missing: bool = ResourceManager.get_amount(resource_id) < amount
	amount_lbl.add_theme_color_override("font_color", UiTheme.COL_ENEMY_OUTLINE if missing else UiTheme.COL_TEXT)
	pair.add_child(amount_lbl)
	return pair


## Une rangée de make_cost_icon_pair, une par ressource du coût — voir cette
## fonction pour le détail.
static func build_icon_cost_row(cost: Dictionary, icon_size: float = PANEL_ROW_ICON_SIZE, separation: int = 16, font_size: int = 0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", separation)
	for res_id in cost:
		row.add_child(make_cost_icon_pair(String(res_id), float(cost[res_id]), icon_size, font_size))
	return row


## Icône de ressource + montant, pour un BONUS (jamais un coût — voir
## make_cost_icon_pair pour ce cas) : pas de rouge "manquant" possible ici,
## demandé pour lister l'augmentation de stockage d'un Entrepôt/Ossuaire/
## Coffre-Fort Osseux ressource par ressource plutôt qu'un seul total agrégé.
static func make_storage_bonus_pair(resource_id: String, bonus: int, icon_size: float = PANEL_ROW_ICON_SIZE) -> HBoxContainer:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 4)
	pair.add_child(make_resource_icon(resource_id, icon_size))
	var amount_lbl := Label.new()
	amount_lbl.text = "+%d" % bonus
	amount_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT)
	pair.add_child(amount_lbl)
	return pair


## Texture dédiée d'une ressource (voir UiTheme.RESOURCE_ICONS), ou null si
## l'id n'a pas encore d'icône associée (ou que le fichier manque).
static func resource_texture(resource_id: String) -> Texture2D:
	var path: String = String(UiTheme.RESOURCE_ICONS.get(resource_id, ""))
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path)


## Texture de portrait d'une unité (voir make_unit_portrait/UNIT_PORTRAIT_DIR),
## sans le cadre — utilisée par Building.current_activity/_refresh_activity_
## visual pour l'icône "en cours d'entraînement" au-dessus du bâtiment/dans
## le panneau, où un simple TextureRect suffit (pas besoin du cadre carré
## complet de make_unit_portrait, prévu pour les listes/portraits).
static func unit_texture(unit_data: UnitData) -> Texture2D:
	if unit_data == null:
		return null
	var path: String = UNIT_PORTRAIT_DIR + unit_data.id + ".png"
	if not ResourceLoader.exists(path):
		return null
	return load(path)


## Icône dédiée d'une ressource, prête à être ajoutée à côté d'un Label
## (voir make_resource_row/make_resource_column) — reste de taille nulle si
## l'id n'a pas encore d'icône associée, pour que la barre garde son
## alignement au lieu d'un trou/point d'interrogation en attendant qu'on lui
## en fournisse une.
## `size` optionnel (16 par défaut, inchangé pour tous les appels existants)
## — l'icône Population passe 28 (voir _build_top_bar/world_map_controller.
## _build_ui) : trop petite à 16 à côté du smiley d'Humeur (signalé), sans
## pour autant agrandir les icônes de ressources classiques (Sang, Bois...)
## qui, elles, restent bien à leur taille actuelle dans le "gros bouton".
static func make_resource_icon(resource_id: String, size: float = 16.0) -> TextureRect:
	var tex := TextureRect.new()
	var texture: Texture2D = resource_texture(resource_id)
	if texture != null:
		tex.texture = texture
		tex.custom_minimum_size = Vector2(size, size)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tex


## Dossier des portraits carrés 1:1 fournis pour chaque unité (voir
## pour_claude/profils) — un fichier par UnitData.id, résolutions sources
## variables (220/239/240px) mais toujours affichées à la même taille ici
## (STRETCH_KEEP_ASPECT_COVERED, comme le portrait de dialogue). Toute unité
## sans fichier associé retombe sur son icon_text (une seule lettre), pour ne
## jamais casser l'affichage si un futur type d'unité est ajouté avant que
## son portrait n'arrive.
const UNIT_PORTRAIT_DIR := "res://assets/images/units/"


## Vignette de portrait d'unité carrée, prête à être insérée dans une rangée
## (HBox/VBoxContainer — voir make_unit_population_row) ou centrée dans un
## Control libre (voir add_centered_unit_portrait, pour les cases de la file
## d'entraînement/d'assignation de serviteurs). Cadre coloré (doré par
## défaut : TOUTE unité listée ici appartient au joueur, voir
## UiTheme.framed_portrait_stylebox) — un campement utilise sa propre couleur
## de race (voir WorldMapController._make_camp_portrait).
## `clickable` (demandé : fiche d'unité complète au clic sur son portrait,
## voir UnitInfoWindow — plutôt qu'une info-bulle au survol, jugée trop
## chargée pour tout ce qu'il y a à montrer) — désactivé par défaut : de
## nombreux appelants posent ce portrait DIRECTEMENT sur un Button qui a déjà
## sa propre action (file d'entraînement, assignation de serviteur, voir
## add_centered_unit_portrait) et un clic dessus ne doit jamais intercepter
## celui-là. À activer seulement là où le portrait est purement informatif
## (liste de recrutement, panneau Population, journal des événements...).
static func make_unit_portrait(unit_data: UnitData, size: float = 40.0, frame_color: Color = UiTheme.COL_GOLD, clickable: bool = false) -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiTheme.framed_portrait_stylebox(frame_color))
	frame.custom_minimum_size = Vector2(size, size)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if clickable and unit_data != null:
		frame.mouse_filter = Control.MOUSE_FILTER_STOP
		frame.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		frame.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				UnitInfoWindow.show_for(unit_data)
				frame.accept_event()
		)
	else:
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path: String = ""
	if unit_data != null:
		path = UNIT_PORTRAIT_DIR + unit_data.id + ".png"
	if path != "" and ResourceLoader.exists(path):
		var rect := TextureRect.new()
		rect.texture = load(path)
		rect.custom_minimum_size = Vector2(size, size)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(rect)
	else:
		var lbl := Label.new()
		lbl.text = unit_data.icon_text if unit_data != null else "?"
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(lbl)
	return frame


## Cadre de portrait de PERSONNAGE (voir UiTheme.portrait_frame_stylebox) —
## même principe que make_unit_portrait mais pour un interlocuteur (PNG de
## la Guilde, voir GuildQuestData.npc_portrait — déjà utilisé tel quel dans
## _rebuild_guild_board — ou porteur d'une quête principale, voir
## _rebuild_quest_journal qui le dérive du portrait de dialogue). Repli
## silencieux sur un cadre vide si `portrait_path` est vide ou introuvable,
## même convention que partout ailleurs dans ce fichier.
static func make_npc_portrait(portrait_path: String, size: float = 56.0) -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiTheme.portrait_frame_stylebox())
	frame.custom_minimum_size = Vector2(size, size)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(size, size)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if portrait_path != "" and ResourceLoader.exists(portrait_path):
		portrait.texture = load(portrait_path)
	frame.add_child(portrait)
	return frame


## Ajoute un portrait d'unité CENTRÉ dans un Control libre (une case de la
## file d'entraînement ou d'assignation de serviteurs, ex. un Button — pas un
## HBox/VBoxContainer) : les size_flags de make_unit_portrait n'y ont aucun
## effet (ignorés hors d'un conteneur), donc centré ici par ancres, comme
## _throne_label (voir _build_top_bar). Bug corrigé (portrait visiblement
## décalé par rapport au cadre de la case, signalé) : le cadre carré du
## thème par défaut du Button (bordure pas forcément symétrique) restait
## visible tout autour, donnant l'impression que SON cadre à lui (le
## portrait a bien le sien, doré, déjà bien centré) était décalé. `flat`
## retire ce second cadre redondant, ne laissant que celui du portrait.
static func add_centered_unit_portrait(parent: Control, unit_data: UnitData, size: float = 36.0, frame_color: Color = UiTheme.COL_GOLD, clickable: bool = false) -> void:
	if parent is Button:
		(parent as Button).flat = true
	var portrait: Control = make_unit_portrait(unit_data, size, frame_color, clickable)
	portrait.anchor_left = 0.5
	portrait.anchor_right = 0.5
	portrait.anchor_top = 0.5
	portrait.anchor_bottom = 0.5
	portrait.offset_left = -size / 2.0
	portrait.offset_right = size / 2.0
	portrait.offset_top = -size / 2.0
	portrait.offset_bottom = size / 2.0
	if not clickable:
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(portrait)


const ICON_PLUS := "res://assets/images/ui/action_plus.png"
const ICON_MINUS := "res://assets/images/ui/action_minus.png"
const ICON_LOCK := "res://assets/images/ui/action_lock.png"
const ICON_TRASH := "res://assets/images/ui/action_trash.png"
const ICON_MOVE := "res://assets/images/ui/action_move.png"
const ICON_VALID := "res://assets/images/ui/action_valid.png"
const ICON_EXCLAMATION := "res://assets/images/ui/icon_exclamation.png"

## Remplace TOUT le contenu ET le fond d'un Button par une icône seule
## centrée (voir pour_claude/interface) — `flat = true` : ces icônes ont
## déjà leur propre cadre/fond dessiné (losange doré, cercle...), une
## StyleBox de bouton par-dessus faisait double emploi (bug signalé : cadre
## carré du thème visible derrière/autour du losange fourni). Utilisé pour
## les icônes +/-/verrou/corbeille/validation ET les boutons de navigation
## réduits à une icône seule (Quêtes, Technologies, Bâtiments, Journal...),
## partagés par hud.gd et world_map_controller.gd. Taille par défaut relevée
## (22 -> 32) : trop petites une fois seules à représenter tout un bouton de
## menu (signalé).
static func set_button_icon(btn: Button, texture_path: String, size: float = 32.0) -> void:
	btn.text = ""
	btn.flat = true
	var icon := TextureRect.new()
	icon.texture = load(texture_path)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.anchor_left = 0.5
	icon.anchor_right = 0.5
	icon.anchor_top = 0.5
	icon.anchor_bottom = 0.5
	icon.offset_left = -size / 2.0
	icon.offset_right = size / 2.0
	icon.offset_top = -size / 2.0
	icon.offset_bottom = size / 2.0
	btn.add_child(icon)
	btn.mouse_entered.connect(func() -> void: icon.modulate = Color(1.25, 1.25, 1.25))
	btn.mouse_exited.connect(func() -> void: icon.modulate = Color(1, 1, 1))


const CLOSE_ICON_PATH := "res://assets/images/ui/nav_close.png"

## Bouton rond doré (illustration fournie, voir pour_claude/interface),
## utilisé en haut à droite de CHAQUE side bar (voir make_panel_title_row) à
## la place de l'ancien bouton "Fermer" en bas du panneau. `flat = true` :
## l'icône fournie a déjà son propre cadre circulaire/son propre fond, une
## StyleBox de bouton par-dessus (voir l'ancien UiTheme.style_close_button)
## ferait double emploi. Survol/appui simulés par modulate sur l'icône
## plutôt que par un changement de StyleBox (il n'y en a plus).
static func make_close_button(on_press: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(26, 26)
	# Bug corrigé : sans ceci, un HBoxContainer étire par défaut chaque
	# enfant sur TOUTE la hauteur de la rangée (axe transversal) — un titre
	# assez long pour passer sur 2 lignes (ex. "Gisement de Charbon (C) —
	# Nv.1", voir world_map_controller._build_ui) rendait alors ce bouton
	# rectangulaire (26 de large, bien plus de haut) au lieu du carré
	# voulu. SHRINK_BEGIN le fige à sa taille minimale, aligné en haut de
	# la rangée quelle que soit la hauteur prise par le titre à côté.
	btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	btn.focus_mode = Control.FOCUS_NONE
	btn.flat = true
	var icon := TextureRect.new()
	icon.texture = load(CLOSE_ICON_PATH)
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(icon)
	btn.mouse_entered.connect(func() -> void: icon.modulate = Color(1.3, 1.3, 1.3))
	btn.mouse_exited.connect(func() -> void: icon.modulate = Color(1, 1, 1))
	btn.pressed.connect(on_press)
	return btn


## Rangée de titre standard d'une side bar : le titre (absorbe l'espace
## disponible) puis le bouton de fermeture carré collé à droite — partagée
## entre hud.gd et world_map_controller.gd pour que toutes les side bars du
## jeu se ferment de la même façon.
static func make_panel_title_row(title_text: String, on_close: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	var title := Label.new()
	title.text = Loc.t(title_text)
	title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	# Police vampirique (demandé, voir UiTheme.speaker_name_font — même
	# police que le nom du locuteur en dialogue et les titres de
	# settings_panel.gd/pause_menu.gd) partagée par TOUTE side bar utilisant
	# ce helper (population, sangs, ressources, journal des quêtes, arbre
	# technologique — Empire ET Carte du monde).
	title.add_theme_font_override("font", UiTheme.speaker_name_font())
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	row.add_child(make_close_button(on_close))
	return row


## Titre en police vampirique SAUF les chiffres (Vampetica ne les gère pas
## proprement, voir historique) — pour un titre dynamique qui inclut un
## niveau ("Nv.%d", voir Hud._building_title/WorldMapController._info_title)
## là où make_panel_title_row ci-dessus suffit pour un titre statique. Un
## Label ne peut pas mélanger deux polices dans une seule chaîne : seuls
## les segments NON numériques sont enveloppés dans la balise BBCode
## [font=...], les chiffres restent nus et héritent donc de la police par
## défaut du RichTextLabel qui affiche ce texte (voir ses appelants).
static func vampiric_title_bbcode(text: String) -> String:
	var out := ""
	var i := 0
	var n := text.length()
	while i < n:
		var is_digit: bool = text[i] >= "0" and text[i] <= "9"
		var j := i + 1
		while j < n and (text[j] >= "0" and text[j] <= "9") == is_digit:
			j += 1
		var segment := text.substr(i, j - i)
		if is_digit:
			out += segment
		else:
			out += "[font=%s]%s[/font]" % [UiTheme.SPEAKER_NAME_FONT_PATH, segment]
		i = j
	return out


## Petite carte de résultat de bataille (portrait de race, titre coloré vert
## victoire / rouge défaite, butin ou pertes) pour la notification en haut à
## droite (voir world_map_controller._show_battle_toast/empire_view.
## _on_battle_report) — demandé : "différencie les notifications de victoire
## et de défaite... des couleurs, les images des unités du campement, les
## ressources gagnées ou perdues". Accepte indifféremment la forme d'une
## entrée de journal (world_map_controller._battle_entry, clé "resources")
## ou d'un rapport hors ligne de WorldMapTicker (clé "loot_res") : les deux
## se recoupent sur le reste des clés lues ici (village/race/level/victory/
## lost), inutile de les harmoniser pour ce seul usage.
static func build_battle_toast_card(d: Dictionary) -> Control:
	var win: bool = bool(d.get("victory", false))
	var accent: Color = Color(0.55, 0.88, 0.55) if win else Color(0.95, 0.45, 0.4)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r * 0.14, accent.g * 0.14, accent.b * 0.14, 0.7)
	sb.border_color = accent
	sb.border_width_left = 3
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 9
	sb.content_margin_right = 8
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var race: String = String(d.get("race", "human"))
	var portrait_path: String = "res://assets/images/villages/%s.png" % race
	if race == "demon_king":
		portrait_path = "res://assets/images/characters/roi_demon_framed.png"
	if ResourceLoader.exists(portrait_path):
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", UiTheme.framed_portrait_stylebox(accent, 2))
		frame.custom_minimum_size = Vector2(44, 44)
		frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var pic := TextureRect.new()
		pic.texture = load(portrait_path)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(pic)
		row.add_child(frame)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)

	var title := Label.new()
	title.text = "%s  %s" % ["⚔" if win else "☠", (Loc.t("Victoire contre %s") if win else Loc.t("Défaite contre %s")) % String(d.get("village", ""))]
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", accent)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD
	col.add_child(title)

	var sub := Label.new()
	sub.text = "%s Nv.%d" % [Loc.t("Campement"), int(d.get("level", 1))]
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	col.add_child(sub)

	var resources: Dictionary = d.get("resources", d.get("loot_res", {}))
	var thralls: int = int(d.get("thralls", 0))
	if win and (not resources.is_empty() or thralls > 0):
		var loot := HBoxContainer.new()
		loot.add_theme_constant_override("separation", 10)
		for res_id in resources:
			var chip := HBoxContainer.new()
			chip.add_theme_constant_override("separation", 3)
			chip.add_child(make_resource_icon(String(res_id), 16.0))
			var amt := Label.new()
			amt.text = "+%d" % int(resources[res_id])
			amt.add_theme_font_size_override("font_size", 12)
			amt.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
			chip.add_child(amt)
			loot.add_child(chip)
		if thralls > 0:
			var thrall_data: UnitData = GameData.get_unit("thrall")
			if thrall_data != null:
				var chip2 := HBoxContainer.new()
				chip2.add_theme_constant_override("separation", 3)
				chip2.add_child(make_unit_portrait(thrall_data, 18.0, UiTheme.COL_GOLD, true))
				var amt2 := Label.new()
				amt2.text = "+%d" % thralls
				amt2.add_theme_font_size_override("font_size", 12)
				amt2.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
				chip2.add_child(amt2)
				loot.add_child(chip2)
		col.add_child(loot)
	var lost: int = int(d.get("lost", 0))
	if lost > 0:
		var lost_lbl := Label.new()
		lost_lbl.text = Loc.t("%d unité(s) perdue(s)") % lost
		lost_lbl.add_theme_font_size_override("font_size", 12)
		lost_lbl.add_theme_color_override("font_color", Color(1.0, 0.65, 0.6))
		col.add_child(lost_lbl)
	elif not win:
		var none_lbl := Label.new()
		none_lbl.text = Loc.t("Aucun butin")
		none_lbl.add_theme_font_size_override("font_size", 12)
		none_lbl.add_theme_color_override("font_color", accent)
		col.add_child(none_lbl)
	return card


## Bouton "menu pause" partagé par la barre du haut de l'Empire et celle de
## la Carte du monde (voir world_map_controller._build_ui) — remplace
## l'ancien bouton texte "Menu" (puis le glyphe "☰", voir historique) par
## l'icône ronde fournie (voir pour_claude/interface) : c'est bien ce bouton
## qui ouvre le menu PAUSE, une icône de pause est donc plus juste qu'un
## menu burger générique, en plus d'être bien plus premium. Même technique
## que make_close_button (flat=true, icône seule, pas de StyleBox de bouton
## par-dessus — celle-ci a déjà son propre cadre circulaire).
static func make_menu_button(on_press: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(40, 40)
	btn.focus_mode = Control.FOCUS_NONE
	btn.flat = true
	btn.tooltip_text = Loc.t("Menu (Échap)")
	var icon := TextureRect.new()
	icon.texture = load("res://assets/images/ui/nav_pause.png")
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Rotation demandée (90°) : les deux barres verticales de l'icône
	# "pause" fournie deviennent horizontales, un peu comme un "=" — reste
	# reconnaissable comme bouton de menu tout en gardant l'icône ronde
	# fournie plutôt qu'un glyphe à part. pivot_offset au centre (taille
	# fixe 40x40 ci-dessus, donc connue à l'avance) : sans lui, la rotation
	# tourne autour du coin haut-gauche par défaut.
	icon.pivot_offset = Vector2(20, 20)
	icon.rotation_degrees = 90.0
	btn.add_child(icon)
	btn.mouse_entered.connect(func() -> void: icon.modulate = Color(1.3, 1.3, 1.3))
	btn.mouse_exited.connect(func() -> void: icon.modulate = Color(1, 1, 1))
	btn.pressed.connect(on_press)
	return btn


const CARDINAL_ICON_PATH := "res://assets/images/ui/nav_cardinal.png"

## Bouton de navigation entre l'Empire et la Carte du monde (dans les deux
## sens — voir hud.gd/world_map_controller.gd) collé au coin bas-droit de
## L'ÉCRAN plutôt qu'aligné dans une barre parmi d'autres boutons (demande
## explicite) : plus grand, ajouté en dernier (donc au-dessus visuellement)
## pour bien ressortir comme LE bouton de bascule entre les deux vues.
## Collé pile dans le coin (offsets à 0, pas d'espacement) : bien plus
## visible qu'un bouton de nav parmi d'autres, à la fois pour l'Empire
## ("Carte") et la Carte ("Empire"). L'icône remplit tout le bouton (pas de
## marge interne, voir historique) : l'image source elle-même n'a
## quasiment pas de marge, son contenu réel occupe déjà la quasi-totalité
## de son canevas.
const CORNER_BUTTON_SIZE := 144.0
const CORNER_BUTTON_ICON_SIZE := 144.0

static func build_corner_nav_button(parent: Node, on_press: Callable, tooltip: String = "") -> Button:
	var btn := Button.new()
	btn.anchor_left = 1.0
	btn.anchor_right = 1.0
	btn.anchor_top = 1.0
	btn.anchor_bottom = 1.0
	btn.offset_right = 0.0
	btn.offset_left = -CORNER_BUTTON_SIZE
	btn.offset_bottom = 0.0
	btn.offset_top = -CORNER_BUTTON_SIZE
	btn.focus_mode = Control.FOCUS_NONE
	set_button_icon(btn, CARDINAL_ICON_PATH, CORNER_BUTTON_ICON_SIZE)
	# Signalé à l'audit UI : ce bouton (utilisé pour DEUX sens de navigation
	# opposés — "Attaque" côté Empire, "Retour à l'Empire" côté Carte du
	# monde, voir chaque appelant) n'avait jusqu'ici aucune info-bulle, tooltip
	# laissé vide par défaut pour ne rien changer si un appelant ne le précise pas.
	if tooltip != "":
		btn.tooltip_text = tooltip
	btn.pressed.connect(on_press)
	parent.add_child(btn)
	return btn


const PLATE_TEXTURE_PATH := "res://assets/images/ui/button_plate.png"
## Aspect natif de button_plate.png (582x119) : la largeur du bouton
## détermine sa hauteur via ce ratio, pour ne jamais déformer le cadre orné.
const PLATE_ASPECT := 582.0 / 119.0

## Bouton habillé du cadre orné fourni (voir pour_claude/interface,
## "notif4") — texte (et icône optionnelle) posés dessus avec une ombre
## portée pour rester lisibles sur un fond chargé. Partagé par le menu
## principal (voir main_menu.gd) et le menu pause (voir pause_menu.gd),
## les deux écrans les plus "vitrine" du jeu — les boutons du reste du jeu
## gardent le style de thème habituel, désormais tous réduits à une icône
## seule (voir set_button_icon) plutôt qu'icône + texte.
## `flat = true` : le cadre fourni a déjà son propre fond/bordure.
static func make_plate_button(text: String, on_press: Callable, icon_path: String = "", width: float = 300.0) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(width, width / PLATE_ASPECT)
	btn.focus_mode = Control.FOCUS_NONE
	btn.flat = true
	btn.pressed.connect(on_press)

	var plate := TextureRect.new()
	plate.texture = load(PLATE_TEXTURE_PATH)
	plate.set_anchors_preset(Control.PRESET_FULL_RECT)
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_SCALE
	plate.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(plate)

	var content := HBoxContainer.new()
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 8)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(content)

	if icon_path != "":
		var icon := TextureRect.new()
		icon.texture = load(icon_path)
		icon.custom_minimum_size = Vector2(28, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(icon)

	var label := Label.new()
	label.text = Loc.t(text)
	label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	content.add_child(label)

	# Pas de StyleBox à changer au survol (flat + cadre déjà stylé) : un
	# modulate un peu plus clair sur le cadre en tient lieu.
	btn.mouse_entered.connect(func() -> void: plate.modulate = Color(1.2, 1.2, 1.2))
	btn.mouse_exited.connect(func() -> void: plate.modulate = Color(1, 1, 1))
	return btn


## Rendement total actuel d'une ressource, en unités/minute — tous
## producteurs confondus, technologies et Humeur déjà appliquées : bâtiments
## de l'Empire vivants (ResourceManager.producers, voir Building.
## production_per_min, qui inclut déjà TechManager.production_multiplier()
## et ArmyManager.mood_multiplier()) ET gisements de la Carte du monde
## postés ("present"), relus depuis la sauvegarde plutôt que des instances
## vivantes — seul moyen de les compter depuis N'IMPORTE QUELLE scène (les
## ResourceNode de la Carte n'existent pas tant qu'on est dans l'Empire, et
## réciproquement). Légèrement en retard sur l'état réel de la Carte (pas
## resauvegardée à la frame près) : un compromis jugé acceptable pour un
## simple affichage informatif, pas une valeur qui conditionne une décision
## de jeu au tick près.
static func total_yield_per_min(resource_id: String) -> float:
	return float(total_yields_per_min().get(resource_id, 0.0))


## Calcule tous les débits en une seule passe. Les sidebars contiennent
## jusqu'à 19 ressources : leur demander chacune son débit relisait plusieurs
## fois la sauvegarde et reparcourait producteurs et gisements à chaque ligne.
static func total_yields_per_min() -> Dictionary:
	var totals: Dictionary = {}
	for id: String in ResourceManager.RESOURCE_IDS:
		totals[id] = 0.0
	var any_valid_producer := false
	for b in ResourceManager.producers:
		if not is_instance_valid(b):
			continue
		any_valid_producer = true
		if b.is_building or b.data.produces_resource.is_empty():
			continue
		# Un bâtiment à production manuelle (voir BuildingData.
		# manual_production) n'apporte rien à ce total tant qu'aucun lot n'est
		# en cours (voir Building.production_batch_remaining) — afficher son
		# débit théorique ici laisserait croire qu'il produit encore tout
		# seul, justement ce qui a changé.
		if b.data.manual_production and b.production_batch_remaining <= 0.0:
			continue
		totals[b.data.produces_resource] = float(totals.get(b.data.produces_resource, 0.0)) + b.production_per_min()
	var needs_save := not any_valid_producer
	var tree := Engine.get_main_loop() as SceneTree if Engine.get_main_loop() is SceneTree else null
	var live_nodes: Array[Node] = []
	if tree != null:
		for n: Node in tree.get_nodes_in_group("world_nodes"):
			if is_instance_valid(n):
				live_nodes.append(n)
	if live_nodes.is_empty():
		needs_save = true
	var saved: Dictionary = SaveManager.load_game() if needs_save else {}
	if not any_valid_producer:
		# Aucun Building VIVANT (voir Building._register/_exit_tree) : on
		# n'est PAS dans l'Empire en ce moment (Carte du monde, ou un
		# assaut) — sans ce repli, un Puits de Sang bien réel affichait
		# "0/min" ici dès qu'on quittait l'Empire, alors que EmpireTicker le
		# fait pourtant progresser pendant l'absence (voir
		# EmpireTicker.production_per_min_for_entry, la même formule
		# utilisée ici à partir des données sauvegardées). Vérifie une
		# entrée VALIDE plutôt que producers.is_empty() : le tableau peut
		# contenir de VIEILLES références à présent invalides (voir
		# Building._exit_tree, qui n'existait pas avant ce correctif) sans
		# jamais redevenir vide pour autant.
		for entry: Variant in saved.get("buildings", []):
			if not (entry is Dictionary):
				continue
			var entry_data: BuildingData = GameData.get_building(String(entry.get("id", "")))
			if entry_data == null or entry_data.produces_resource.is_empty():
				continue
			if entry_data.manual_production and float(entry.get("production_batch_remaining", 0.0)) <= 0.0:
				continue
			var id := entry_data.produces_resource
			totals[id] = float(totals.get(id, 0.0)) + EmpireTicker.production_per_min_for_entry(entry)
	# Même principe que producers/any_valid_producer ci-dessus, pour les
	# gisements de la Carte du monde (voir ResourceNode.setup, qui les ajoute
	# au groupe "world_nodes") : priorité aux nœuds VIVANTS (donc à jour à la
	# seconde près) et repli sur les données sauvegardées seulement si aucun
	# n'existe (pas sur la Carte du monde en ce moment). Bug corrigé : ce
	# repli était utilisé INCONDITIONNELLEMENT, y compris en étant sur la
	# Carte à regarder un gisement fraîchement staffé — le fichier de
	# sauvegarde n'étant réécrit qu'en quittant la Carte (voir
	# world_map_controller._save_world_map, jamais appelé en continu), le
	# "X/min" y restait bloqué à son ancienne valeur (souvent 0) jusqu'au
	# retour dans l'Empire.
	if not live_nodes.is_empty():
		for n: Node in live_nodes:
			if n is ResourceNode and n.data != null:
				var id: String = n.data.resource_id
				totals[id] = float(totals.get(id, 0.0)) + n._current_rate_per_min()
	else:
		var world_map: Dictionary = saved.get("world_map", {})
		for entry: Variant in world_map.get("resource_nodes", []):
			if entry is Dictionary and String(entry.get("state", "")) == "present":
				var node_data: ResourceNodeData = GameData.get_resource_node(String(entry.get("type", "")))
				if node_data != null:
					var assigned: Array = entry.get("assigned_units", [])
					var id: String = node_data.resource_id
					totals[id] = float(totals.get(id, 0.0)) + node_data.gather_rate_per_servant * float(assigned.size()) * TechManager.gather_multiplier() * ArmyManager.mood_multiplier() * TimeManager.night_multiplier()
	return totals


## Ligne standard d'une ressource dans les side bars Sangs/Ressources :
## icône, "Nom : X/Y" (absorbe l'espace disponible), et le rendement par
## minute collé à droite de la side bar (voir total_yield_per_min) —
## partagée entre hud.gd et world_map_controller.gd, identique des deux
## côtés. À ne pas confondre avec make_resource_row (rangée compacte de la
## barre du haut, avec un Label déjà préparé par l'appelant).
static func make_resource_list_row(resource_id: String, yields: Dictionary = {}) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(make_resource_icon(resource_id))
	var lbl := Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var rate_lbl := Label.new()
	rate_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(rate_lbl)
	# Metadata plutôt que de nouvelles variables d'instance : voir
	# refresh_resource_list_row, qui doit retrouver CES DEUX Labels précis
	# pour les mettre à jour EN PLACE sans reconstruire la rangée (bug de
	# performance corrigé, signalé — audit perf ; cette liste était détruite/
	# recréée à chaque resources_changed, ~1x/s, alors que l'ENSEMBLE des
	# ressources affichées, lui, ne change jamais en cours de partie).
	row.set_meta("resource_id", resource_id)
	row.set_meta("value_label", lbl)
	row.set_meta("rate_label", rate_lbl)
	refresh_resource_list_row(row, yields)
	return row


## Recalcule et applique le texte dynamique (stock/plafond, rendement/min,
## surbrillance nocturne) d'une rangée déjà construite par
## make_resource_list_row — SANS la détruire. Voir le commentaire de
## make_resource_list_row pour le bug de performance corrigé que ceci
## permet d'éviter.
static func refresh_resource_list_row(row: HBoxContainer, yields: Dictionary = {}) -> void:
	var resource_id: String = String(row.get_meta("resource_id"))
	var lbl: Label = row.get_meta("value_label")
	lbl.text = "%s : %d/%d" % [resource_display_name(resource_id), int(ResourceManager.get_amount(resource_id)), ResourceManager.get_cap(resource_id)]
	# Ne pas placer total_yield_per_min() comme valeur par défaut de Dictionary.get :
	# GDScript évalue cet argument même si la clé existe. Cela relancerait le
	# parcours producteurs/sauvegarde pour chaque ligne et annulerait le calcul groupé.
	var rate: float = float(yields[resource_id]) if yields.has(resource_id) else total_yield_per_min(resource_id)
	var rate_lbl: Label = row.get_meta("rate_label")
	# Voir TimeManager.night_multiplier (+50% nocturne/-25% diurne, demandé) :
	# mis en valeur (couleur + pourcentage écrit en toutes lettres, demandé —
	# avant : seule la lune l'indiquait, sans le chiffre) plutôt qu'un simple
	# nombre plus élevé/plus bas sans indice, pour que le joueur comprenne
	# d'un coup d'œil quel modificateur est actif — seulement si CE rendement
	# précis en profite/en pâtit vraiment (rate > 0, sans quoi une ressource
	# non produite n'a rien à mettre en valeur).
	var boosted: bool = TimeManager.is_night() and rate > 0.0
	var penalized: bool = not TimeManager.is_night() and rate > 0.0
	if boosted:
		rate_lbl.text = "🌙 +50%% %.0f/min" % rate
		rate_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
		rate_lbl.tooltip_text = Loc.t("Bonus nocturne : production +50%")
	elif penalized:
		rate_lbl.text = "☀ -25%% %.0f/min" % rate
		rate_lbl.add_theme_color_override("font_color", UiTheme.COL_ENEMY_OUTLINE)
		rate_lbl.tooltip_text = Loc.t("Débuff diurne : production -25%")
	else:
		rate_lbl.text = "%.0f/min" % rate
		rate_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		rate_lbl.tooltip_text = ""


## Rangée icône + valeur, pour un Label de ressource simple (Poussière,
## Charbon...) — voir make_resource_column pour la variante empilée
## brut/raffiné.
static func make_resource_row(resource_id: String, label: Label) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.add_child(make_resource_icon(resource_id))
	row.add_child(label)
	return row


## Colonne à deux étages (ressource brute au-dessus, sa version raffinée
## en dessous — ex. Bois puis Planche), chaque étage précédé de sa propre
## icône (voir make_resource_row) : les deux rangées sont empilées sans
## espacement pour tenir dans la hauteur de la barre malgré le texte plus
## petit (voir RESOURCE_LABEL_FONT_SIZE).
static func make_resource_column(top_id: String, top_label: Label, bottom_id: String, bottom_label: Label) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.add_child(make_resource_row(top_id, top_label))
	col.add_child(make_resource_row(bottom_id, bottom_label))
	return col


## "Gros bouton" composite regroupant plusieurs paires icône+montant côte à
## côte (voir PRIMARY_RESOURCE_IDS) — un Button classique ne peut afficher
## qu'UNE icône et UN texte, donc ceci empile les paires dans un
## PanelContainer habillé au même style (voir UiTheme.compact_panel_stylebox),
## avec un Button invisible superposé pour capter le clic sur toute sa
## surface (PanelContainer, contrairement à Button, ajuste sa taille à son
## contenu — voir _tmp_check_panelcontainer, vérifié : un PanelContainer à
## plusieurs enfants Control les ajuste TOUS au même rectangle). Remplit
## `labels_out` avec un Label par id (resource_id -> Label), pour que
## l'appelant puisse les rafraîchir ensuite sans reconstruire le bouton.
static func make_multi_resource_button(ids: Array, labels_out: Dictionary, on_press: Callable) -> PanelContainer:
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", UiTheme.compact_panel_stylebox())

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	bg.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)

	for id in ids:
		var item := HBoxContainer.new()
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_theme_constant_override("separation", 3)
		item.add_child(make_resource_icon(String(id)))
		var lbl := make_resource_label(UiTheme.COL_TEXT)
		labels_out[String(id)] = lbl
		item.add_child(lbl)
		row.add_child(item)

	var overlay := Button.new()
	overlay.flat = true
	overlay.focus_mode = Control.FOCUS_NONE
	var empty_sb := StyleBoxEmpty.new()
	overlay.add_theme_stylebox_override("normal", empty_sb)
	overlay.add_theme_stylebox_override("hover", empty_sb)
	overlay.add_theme_stylebox_override("pressed", empty_sb)
	overlay.add_theme_stylebox_override("focus", empty_sb)
	overlay.pressed.connect(on_press)
	# Le survol change la couleur DU FOND (bg, le PanelContainer visible),
	# pas du Button lui-même (transparent par construction ci-dessus, voir
	# commentaire de la fonction) : bascule manuelle plutôt qu'un thème de
	# Button classique, qui n'aurait rien eu à colorer.
	overlay.mouse_entered.connect(func() -> void: bg.add_theme_stylebox_override("panel", UiTheme.compact_panel_stylebox_hover()))
	overlay.mouse_exited.connect(func() -> void: bg.add_theme_stylebox_override("panel", UiTheme.compact_panel_stylebox()))
	bg.add_child(overlay)

	return bg


## Bouton composite icône+valeur UNIQUE (voir make_multi_resource_button
## juste au-dessus, même idiome — PanelContainer + Button transparent
## superposé pour le clic, survol basculé à la main sur le fond) : utilisé
## pour la Population (demandé), dont l'icône vivait auparavant à CÔTÉ d'un
## Button classique (voir style_compact_button) — deux éléments séparés de
## hauteurs différentes (icône 28px vs pilule dimensionnée sur le texte
## seul), qui donnaient l'impression d'un badge flottant mal aligné plutôt
## que d'un seul bouton (signalé). Ici l'icône est un enfant du MÊME fond
## que le texte : un seul bloc visuel cohérent, comme les paires
## icône+montant du "gros bouton" de ressources primaires.
static func make_icon_value_button(icon: Control, on_press: Callable) -> Dictionary:
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", UiTheme.compact_panel_stylebox())

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	bg.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	margin.add_child(row)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var lbl: Label = make_resource_label(UiTheme.COL_TEXT)
	row.add_child(lbl)

	var overlay := Button.new()
	overlay.flat = true
	overlay.focus_mode = Control.FOCUS_NONE
	var empty_sb2 := StyleBoxEmpty.new()
	overlay.add_theme_stylebox_override("normal", empty_sb2)
	overlay.add_theme_stylebox_override("hover", empty_sb2)
	overlay.add_theme_stylebox_override("pressed", empty_sb2)
	overlay.add_theme_stylebox_override("focus", empty_sb2)
	overlay.pressed.connect(on_press)
	overlay.mouse_entered.connect(func() -> void: bg.add_theme_stylebox_override("panel", UiTheme.compact_panel_stylebox_hover()))
	overlay.mouse_exited.connect(func() -> void: bg.add_theme_stylebox_override("panel", UiTheme.compact_panel_stylebox()))
	bg.add_child(overlay)

	return {"panel": bg, "label": lbl}


func _build_top_bar() -> void:
	var panel := GothicPanel.new()
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.offset_top = 0
	panel.offset_bottom = TOP_BAR_HEIGHT
	add_child(panel)
	_top_bar_panel = panel
	_top_bar = HBoxContainer.new()
	_top_bar.add_theme_constant_override("separation", 14)
	panel.add_padded_child(_top_bar, 10)

	# Sang classique : icône + montant seuls (le nom n'est plus répété en
	# toutes lettres, l'icône suffit) — clic ouvre la liste de tous les
	# sangs (voir _build_blood_panel). Identique sur la Carte du monde.
	# Bug corrigé : Button.icon/expand_icon ne s'affichait jamais (le thème
	# global ne semble pas rendre l'icône d'un Button de cette façon — voir
	# la même icône fonctionner sans problème via make_resource_icon, un
	# TextureRect à part entière, technique déjà éprouvée pour les ressources
	# secondaires ci-dessous). Icône + bouton posés côte à côte plutôt que
	# l'icône DANS le bouton.
	_blood_button = Button.new()
	_blood_button.add_theme_color_override("font_color", UiTheme.COL_ACCENT_HOVER)
	_blood_button.add_theme_font_size_override("font_size", RESOURCE_LABEL_FONT_SIZE)
	UiTheme.style_compact_button(_blood_button)
	_blood_button.pressed.connect(toggle_blood_panel)
	var blood_row := HBoxContainer.new()
	blood_row.add_theme_constant_override("separation", 4)
	blood_row.add_child(make_resource_icon("blood"))
	blood_row.add_child(_blood_button)
	# Débit ajouté (signalé à l'audit UI) : le rendement/minute n'était visible
	# qu'en ouvrant le panneau Sang (voir make_resource_list_row) — jamais sur
	# la barre elle-même, là où le joueur regarde le plus souvent. Réutilise
	# total_yield_per_min, déjà calculé pour ce même panneau.
	_blood_rate_label = Label.new()
	_blood_rate_label.add_theme_font_size_override("font_size", RESOURCE_LABEL_FONT_SIZE - 3)
	_blood_rate_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	blood_row.add_child(_blood_rate_label)
	_top_bar.add_child(blood_row)

	# Ressources primaires (Os/Bois/Pierre/Cuivre/Fer/Charbon) regroupées
	# dans un seul "gros bouton" (voir make_multi_resource_button) — clic
	# ouvre le reste des ressources, groupé par catégorie (voir
	# _build_primary_panel). Identique sur la Carte du monde.
	_primary_labels.clear()
	_top_bar.add_child(make_multi_resource_button(PRIMARY_RESOURCE_IDS, _primary_labels, toggle_primary_panel))

	# Centré sur la largeur de l'écran plutôt qu'inséré dans le flux de
	# _top_bar (où sa position horizontale dépendait de la largeur des
	# groupes de boutons à sa gauche, jamais vraiment "au milieu") : ancré
	# directement sur `panel`, indépendamment de l'HBoxContainer.
	# RichTextLabel (pas Label) + vampiric_title_bbcode (voir _refresh_top_bar
	# plus bas) : la police Vampetica rend mal les chiffres (voir
	# vampiric_title_bbcode) — "Trône Nv." reste en Vampetica, seul le
	# niveau lui-même reste en police normale, plus lisible. Pas de
	# fit_content (contrairement à _building_title) : ce label reste ancré à
	# une taille FIXE (voir offsets ci-dessous), pas dans un conteneur en
	# flux — un texte aussi court ("Trône Nv.12") y tient sans retour à la
	# ligne ni recadrage nécessaire.
	# Control simple (pas un Container) intercalé entre `panel` (un
	# PanelContainer, voir GothicPanel) et le label/bouton du Trône — un
	# PanelContainer impose le plein rect à TOUS ses enfants directs en
	# ignorant leurs ancres/offsets (voir Container.fit_child_in_rect), donc
	# tout enfant ajouté directement à `panel` couvrirait en réalité TOUTE la
	# barre du haut (bug corrigé : un premier essai de bouton transparent
	# superposé au texte "Trône" couvrait ainsi toute la barre, pas
	# seulement la zone du texte) — Control (pas Container) respecte, lui,
	# les ancres de ses propres enfants normalement.
	var throne_widget := Control.new()
	throne_widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(throne_widget)

	_throne_label = RichTextLabel.new()
	_throne_label.bbcode_enabled = true
	_throne_label.scroll_active = false
	_throne_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_throne_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_throne_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Même taille que le titre "CARTE DU MONDE" de la Carte du monde (voir
	# WorldMapController._build_ui, taille par défaut du thème — 16, plus
	# grande que RESOURCE_LABEL_FONT_SIZE hérité de make_resource_label) +
	# même police vampirique (demandé) pour le texte, hors chiffres.
	_throne_label.add_theme_color_override("default_color", UiTheme.COL_TEXT_GOLD)
	_throne_label.add_theme_font_size_override("normal_font_size", 16)
	_throne_label.anchor_left = 0.5
	_throne_label.anchor_right = 0.5
	_throne_label.anchor_top = 0.5
	_throne_label.anchor_bottom = 0.5
	_throne_label.offset_left = -160.0
	_throne_label.offset_right = 160.0
	_throne_label.offset_top = -16.0
	_throne_label.offset_bottom = 16.0
	throne_widget.add_child(_throne_label)

	# Bouton distinct (icône fournie, voir pour_claude/interface) collé à
	# DROITE du texte "Trône" plutôt que le texte lui-même transformé en
	# bouton (demandé) — set_button_icon (voir plus haut, déjà utilisé par
	# _tech_button/_quests_button) pour la même icône ronde que le reste de
	# la barre du haut.
	_throne_button = Button.new()
	_throne_button.custom_minimum_size = Vector2(36, 36)
	_throne_button.focus_mode = Control.FOCUS_NONE
	set_button_icon(_throne_button, "res://assets/images/ui/nav_crown.png", 32.0)
	_throne_button.anchor_left = 0.5
	_throne_button.anchor_right = 0.5
	_throne_button.anchor_top = 0.5
	_throne_button.anchor_bottom = 0.5
	_throne_button.offset_left = _throne_label.offset_right + 8.0
	_throne_button.offset_right = _throne_label.offset_right + 8.0 + _throne_button.custom_minimum_size.x
	_throne_button.offset_top = -_throne_button.custom_minimum_size.y / 2.0
	_throne_button.offset_bottom = _throne_button.custom_minimum_size.y / 2.0
	_throne_button.tooltip_text = Loc.t("Défenses de la cité")
	_throne_button.pressed.connect(toggle_defense_panel)
	throne_widget.add_child(_throne_button)

	var population_widget: Dictionary = make_icon_value_button(make_resource_icon("population", 24.0), toggle_population_panel)
	_population_button = population_widget["label"]
	_top_bar.add_child(population_widget["panel"])

	# Smiley d'Humeur (voir mood_smiley.gd) : à côté du nombre de Population
	# plutôt que dans le panneau Population (voir _build_population_panel,
	# dont le texte "Humeur : X%" a été retiré) — visible en permanence sans
	# avoir à ouvrir ce panneau.
	_mood_smiley = preload("res://scripts/ui/mood_smiley.gd").new()
	_top_bar.add_child(_mood_smiley)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_bar.add_child(spacer)

	# Horloge jour/nuit (voir TimeManager, day_night_clock.gd) : déplacée à
	# droite de la barre (demandé), même widget que sur la Carte du monde
	# (voir WorldMapController._build_ui).
	_day_night_clock = preload("res://scripts/ui/day_night_clock.gd").new()
	_top_bar.add_child(_day_night_clock)

	_tech_button = Button.new()
	_tech_button.custom_minimum_size = Vector2(44, 44)
	set_button_icon(_tech_button, "res://assets/images/ui/nav_journal.png", 36.0)
	_tech_button.tooltip_text = Loc.t("Arbre technologique")
	_tech_button.pressed.connect(toggle_tech_panel)
	_top_bar.add_child(_tech_button)
	# Badge "nouveauté" (voir _refresh_tech_badge) — même widget que
	# _quests_badge_exclamation (voir _build_bottom_bar).
	_tech_badge_exclamation = TextureRect.new()
	_tech_badge_exclamation.texture = load(ICON_EXCLAMATION)
	_tech_badge_exclamation.custom_minimum_size = Vector2(18, 18)
	_tech_badge_exclamation.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tech_badge_exclamation.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tech_badge_exclamation.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tech_badge_exclamation.anchor_left = 1.0
	_tech_badge_exclamation.anchor_right = 1.0
	_tech_badge_exclamation.offset_left = -14.0
	_tech_badge_exclamation.offset_right = 4.0
	_tech_badge_exclamation.offset_top = -4.0
	_tech_badge_exclamation.offset_bottom = 14.0
	_tech_badge_exclamation.visible = false
	_tech_button.add_child(_tech_badge_exclamation)

	_top_bar.add_child(make_menu_button(func() -> void: menu_requested.emit()))


## Dernier montant entier vu de chaque ressource de la barre du haut (voir
## _animate_resource_delta) : sert à détecter un gain ou une dépense.
var _last_amounts: Dictionary = {}


func _refresh_top_bar() -> void:
	_blood_button.text = "%d/%d" % [int(ResourceManager.get_amount("blood")), ResourceManager.get_cap("blood")]
	_animate_resource_delta("blood", _blood_button, int(ResourceManager.get_amount("blood")))
	var yields := total_yields_per_min()
	var blood_rate: float = float(yields.get("blood", 0.0))
	_blood_rate_label.text = "(+%.0f/min)" % blood_rate if blood_rate > 0.0 else ""
	for id in _primary_labels.keys():
		var lbl: Label = _primary_labels[id]
		lbl.text = "%d/%d" % [int(ResourceManager.get_amount(String(id))), ResourceManager.get_cap(String(id))]
		_animate_resource_delta(String(id), lbl, int(ResourceManager.get_amount(String(id))))
	_throne_label.text = vampiric_title_bbcode(Loc.t("Trône Nv.%d") % throne_level if throne_placed else Loc.t("Trône : à ériger"))
	_population_button.text = "%d/%d" % [ArmyManager.housing_used(), ArmyManager.housing_cap]
	if ArmyManager.mood < 0.99:
		_population_button.add_theme_color_override("font_color", UiTheme.COL_ACCENT_HOVER)
	else:
		_population_button.remove_theme_color_override("font_color")
	_mood_smiley.set_mood(ArmyManager.mood)
	_day_night_clock.set_time(TimeManager.hour, TimeManager.is_night())
	if _population_panel.visible:
		_refresh_population_panel()
	if _blood_panel.visible:
		_refresh_blood_panel(yields)
	if _primary_panel.visible:
		_refresh_primary_panel(yields)
	if _building_panel.visible and _current_building != null:
		_refresh_building_panel()


## Retour visuel sur la barre de ressources : la valeur rebondit à chaque gain
## ou dépense, et un texte flottant (+N vert, -N rouge) apparaît sous elle dès
## que le changement est notable — un achat, un butin ou une récolte se
## voient enfin sans avoir à surveiller le compteur.
func _animate_resource_delta(id: String, node: Control, amount: int) -> void:
	if _last_amounts.has(id):
		var delta: int = amount - int(_last_amounts[id])
		if delta != 0 and node.is_visible_in_tree():
			Fx.bump(node, 1.08 if delta > 0 else 0.93, 0.28)
			if absi(delta) >= 5:
				var col: Color = Color(0.55, 0.95, 0.55) if delta > 0 else Color(1.0, 0.5, 0.45)
				Fx.float_text(self, node.global_position + Vector2(node.size.x * 0.5, node.size.y + 8.0), "%+d" % delta, col, 16, 28.0, 0.95)
	_last_amounts[id] = amount


# ---------------------------------------------------------- population --
## Petit panneau qui liste la composition de la Population (tous les types
## d'unités possédés, assignés ou non) et l'Humeur actuelle.
## Même ancrage que le journal des quêtes (bande à gauche, entre les deux
## barres) plutôt qu'une fenêtre flottante à taille fixe — voir
## _build_quest_journal pour le même traitement.
func _build_population_panel() -> void:
	_population_panel = GothicPanel.new()
	_population_panel.anchor_left = 0.0
	_population_panel.anchor_right = 0.0
	_population_panel.anchor_top = 0.0
	_population_panel.anchor_bottom = 1.0
	_population_panel.offset_left = -SIDEBAR_EDGE_BLEED
	_population_panel.offset_right = QUEST_PANEL_WIDTH - SIDEBAR_EDGE_BLEED
	_population_panel.offset_top = TOP_BAR_HEIGHT + SIDE_PANEL_TOP_GAP
	_population_panel.offset_bottom = -BOTTOM_BAR_HEIGHT
	_population_panel.visible = false
	_population_panel.ornate = true
	_population_panel.slide_edge = "left"
	add_child(_population_panel)

	var box := VBoxContainer.new()
	_population_panel.add_padded_child(box, 34)
	box.add_child(make_panel_title_row("POPULATION", close_population_panel))

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_population_list = VBoxContainer.new()
	_population_list.add_theme_constant_override("separation", 6)
	_population_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_population_list)


func open_population_panel() -> void:
	close_build_menu()
	close_quest_journal()
	close_building_panel()
	close_blood_panel()
	close_primary_panel()
	close_tech_panel()
	close_defense_panel()
	_refresh_population_panel()
	_population_panel.visible = true


## À appeler APRÈS avoir mis à jour la visibilité de chaque bloc de contenu
## d'une side bar (voir _refresh_building_panel) : ne laisse visible qu'AU
## PLUS un séparateur entre deux blocs eux-mêmes visibles (signalé : un
## bâtiment sans serviteurs/évolution/amélioration/entraînement possibles,
## par exemple le Trône, empilait 4 séparateurs à la suite sans rien entre
## eux). Générique — reconnaît un séparateur par son TYPE exact (le
## CenterContainer renvoyé par UiTheme.build_separator), pas par un flag à
## maintenir à la main sur chaque appelant : découpe les enfants directs de
## `container` en blocs séparés par ces CenterContainer, un bloc étant
## "visible" si au moins un de ses enfants directs l'est, puis n'affiche un
## séparateur QUE si les deux blocs qu'il sépare le sont tous les deux.
static func collapse_separators(container: Container) -> void:
	var blocks: Array = [[]]
	var separators: Array[Control] = []
	for child in container.get_children():
		if child is CenterContainer:
			separators.append(child)
			blocks.append([])
		else:
			blocks[blocks.size() - 1].append(child)
	var block_visible: Array[bool] = []
	for block: Array in blocks:
		var any_visible := false
		for c in block:
			if c is Control and (c as Control).visible:
				any_visible = true
				break
		block_visible.append(any_visible)
	for i in range(separators.size()):
		separators[i].visible = block_visible[i] and block_visible[i + 1]


## Icône (épée/bouclier/cœur, voir stat_icon.gd) + valeur, pour une seule
## statistique — brique de base de make_unit_population_row. static (et
## préfixée "make_", comme make_close_button/make_panel_title_row) pour être
## réutilisée hors de cette classe, notamment par world_map_controller.gd
## (panneau Population de la Carte + side bar d'un campement).
static func make_stat_pair(kind: int, value_text: String) -> HBoxContainer:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 2)
	var icon: Control = StatIconScript.new()
	icon.kind = kind
	pair.add_child(icon)
	var val_lbl := Label.new()
	val_lbl.text = value_text
	val_lbl.add_theme_font_size_override("font_size", 12)
	pair.add_child(val_lbl)
	return pair


## Une ligne du panneau Population : portrait (voir make_unit_portrait,
## toujours doré ici — cette liste n'affiche QUE des unités du joueur) puis
## nom/effectif, Attaque + Défense + PV du TYPE d'unité collés à droite
## (icônes épée/bouclier/cœur). L'Attaque reflète TechManager.
## troop_damage_multiplier() (seul multiplicateur de combat existant, voir
## tech_manager.gd) — Défense et PV restent des valeurs statiques faute
## d'équivalent tech pour elles. static (voir make_stat_pair) :
## world_map_controller.gd s'en sert aussi bien pour son propre panneau
## Population que pour la side bar d'un campement (chaque unité de la
## composition de troupe affiche désormais les mêmes icônes).
static func make_unit_population_row(unit_data: UnitData, label_text: String, dim: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(make_unit_portrait(unit_data, 32.0, UiTheme.COL_GOLD, true))
	var name_lbl := Label.new()
	name_lbl.text = label_text
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	if dim:
		name_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	row.add_child(name_lbl)
	if unit_data != null:
		var atk: int = int(round(float(unit_data.damage) * TechManager.troop_damage_multiplier()))
		row.add_child(make_stat_pair(StatIconScript.Kind.SWORD, str(atk)))
		row.add_child(make_stat_pair(StatIconScript.Kind.SHIELD, str(unit_data.defense)))
		row.add_child(make_stat_pair(StatIconScript.Kind.HEART, str(unit_data.hp)))
	return row


## Reconstruction évitée quand rien n'a changé (bug de performance corrigé,
## signalé — audit perf) : appelée à chaque resources_changed (~1x/s tant
## que le panneau est ouvert, voir _refresh_top_bar), cette fonction
## détruisait et recréait TOUS les Label/portraits à chaque fois — alors que
## la composition de l'armée elle-même (ce qui varie réellement d'une
## rangée à l'autre) ne change presque jamais à cette fréquence. Une simple
## signature texte de army/deployed_army/assigned_army sert à sauter la
## reconstruction quand rien n'a bougé.
var _population_rendered_signature: String = ""


func _refresh_population_panel() -> void:
	var sig := ""
	for unit_id in ArmyManager.army.keys():
		sig += "a:%s:%d;" % [unit_id, int(ArmyManager.army[unit_id])]
	for unit_id in ArmyManager.deployed_army.keys():
		sig += "d:%s:%d;" % [unit_id, int(ArmyManager.deployed_army[unit_id])]
	for unit_id in ArmyManager.assigned_army.keys():
		sig += "s:%s:%d;" % [unit_id, int(ArmyManager.assigned_army[unit_id])]
	if sig == _population_rendered_signature and _population_list.get_child_count() > 0:
		return
	_population_rendered_signature = sig
	for c in _population_list.get_children():
		c.queue_free()
	if ArmyManager.army.is_empty() and ArmyManager.deployed_army.is_empty() and ArmyManager.assigned_army.is_empty():
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucune unité pour l'instant.")
		_population_list.add_child(empty_label)
		return
	for unit_id in ArmyManager.army.keys():
		var unit_data: UnitData = GameData.get_unit(String(unit_id))
		var name_str: String = Loc.t(unit_data.display_name) if unit_data != null else String(unit_id)
		var icon: String = unit_data.icon_text if unit_data != null else "?"
		var label_text: String = "%s (%s) : %d" % [name_str, icon, int(ArmyManager.army[unit_id])]
		_population_list.add_child(make_unit_population_row(unit_data, label_text))
	# Unités actuellement en assaut : toujours comptées dans la Population,
	# mais indisponibles pour une nouvelle affectation tant qu'elles ne sont
	# pas rentrées (voir ArmyManager.deploy_unit).
	for unit_id in ArmyManager.deployed_army.keys():
		var unit_data: UnitData = GameData.get_unit(String(unit_id))
		var name_str: String = Loc.t(unit_data.display_name) if unit_data != null else String(unit_id)
		var icon: String = unit_data.icon_text if unit_data != null else "?"
		var label_text: String = Loc.t("%s (%s) : %d (en assaut)") % [name_str, icon, int(ArmyManager.deployed_army[unit_id])]
		_population_list.add_child(make_unit_population_row(unit_data, label_text, true))
	# Serviteurs affectés à un bâtiment ou postés sur un gisement (voir
	# ArmyManager.assigned_army) : comptent aussi dans la Population, au
	# même titre qu'un assaut — occupés, mais pas partis de l'Empire.
	for unit_id in ArmyManager.assigned_army.keys():
		var unit_data: UnitData = GameData.get_unit(String(unit_id))
		var name_str: String = Loc.t(unit_data.display_name) if unit_data != null else String(unit_id)
		var icon: String = unit_data.icon_text if unit_data != null else "?"
		var label_text: String = Loc.t("%s (%s) : %d (serviteur)") % [name_str, icon, int(ArmyManager.assigned_army[unit_id])]
		_population_list.add_child(make_unit_population_row(unit_data, label_text, true))


func close_population_panel() -> void:
	_population_panel.visible = false


func toggle_population_panel() -> void:
	if _population_panel.visible:
		close_population_panel()
	else:
		open_population_panel()


## Sidebar ouverte depuis _throne_button (demandé : "transforme le texte
## 'Trône' en haut de l'écran en bouton qui affichera la sidebar résumant les
## défenses actuelles de la cité, attaque, défenses, pv, bâtiments défensifs,
## les unités en défense") — même géométrie que _build_population_panel/
## _build_building_panel (sidebar gauche standard), toutes mutuellement
## exclusives via les close_x_panel() de chaque open_x_panel().
func _build_defense_panel() -> void:
	_defense_panel = DefensePanel.new()
	_defense_panel.close_requested.connect(close_defense_panel)
	add_child(_defense_panel)


func open_defense_panel() -> void:
	close_build_menu()
	close_quest_journal()
	close_building_panel()
	close_population_panel()
	close_blood_panel()
	close_primary_panel()
	close_tech_panel()
	_refresh_defense_panel()
	_defense_panel.visible = true


## Attaque/PV totaux = somme de Building.defense_damage()/defense_hp() (déjà
## augmentés de la garnison + des techs, voir building.gd) sur tous les
## bâtiments is_defense actuellement posés — voir empire_view.get_defense_
## buildings, seule source de vérité pour la liste des bâtiments (Hud n'en a
## pas la sienne, voir hud.empire_view).
func _refresh_defense_panel() -> void:
	if is_instance_valid(empire_view):
		_defense_panel.refresh(empire_view.get_defense_buildings())


func close_defense_panel() -> void:
	_defense_panel.visible = false


func toggle_defense_panel() -> void:
	if _defense_panel.visible:
		close_defense_panel()
	else:
		open_defense_panel()


# ----------------------------------------------------------------- sangs --
## Petite fenêtre ouverte depuis le bouton "Sang" de la barre du haut :
## chaque sang (classique compris, voir BLOOD_IDS) avec son icône, son nom
## et son montant — identique à la fenêtre équivalente de la Carte du monde
## (voir world_map_controller._build_blood_panel).
func _build_blood_panel() -> void:
	_blood_panel = GothicPanel.new()
	_blood_panel.anchor_left = 0.0
	_blood_panel.anchor_right = 0.0
	_blood_panel.anchor_top = 0.0
	_blood_panel.anchor_bottom = 1.0
	_blood_panel.offset_left = -SIDEBAR_EDGE_BLEED
	_blood_panel.offset_right = QUEST_PANEL_WIDTH - SIDEBAR_EDGE_BLEED
	_blood_panel.offset_top = TOP_BAR_HEIGHT + SIDE_PANEL_TOP_GAP
	_blood_panel.offset_bottom = -BOTTOM_BAR_HEIGHT
	_blood_panel.visible = false
	_blood_panel.ornate = true
	_blood_panel.slide_edge = "left"
	add_child(_blood_panel)

	var box := VBoxContainer.new()
	_blood_panel.add_padded_child(box, 34)
	box.add_child(make_panel_title_row("SANGS", close_blood_panel))

	# Bug corrigé (incohérence visuelle) : seule cette liste, parmi les 4
	# fenêtres de ressources (Population/Défenses/Sangs/Autres, voir leurs
	# _build_*_panel respectifs), n'était pas défilable — un risque de
	# débordement bien réel dès qu'un nouveau Sang spécial est ajouté (voir
	# BLOOD_IDS), en plus de trancher avec le reste sans raison.
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_blood_list = VBoxContainer.new()
	_blood_list.add_theme_constant_override("separation", 6)
	_blood_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_blood_list)


func open_blood_panel() -> void:
	close_build_menu()
	close_quest_journal()
	close_building_panel()
	close_population_panel()
	close_tech_panel()
	close_primary_panel()
	close_defense_panel()
	_refresh_blood_panel(total_yields_per_min())
	_blood_panel.set_sliding_visible(true)


func close_blood_panel() -> void:
	_blood_panel.set_sliding_visible(false)


func toggle_blood_panel() -> void:
	if _blood_panel.is_sliding_visible():
		close_blood_panel()
	else:
		open_blood_panel()


func _refresh_blood_panel(yields: Dictionary = {}) -> void:
	if yields.is_empty():
		yields = total_yields_per_min()
	# BLOOD_IDS est un ensemble FIGÉ (jamais modifié en cours de partie) :
	# une fois les rangées construites, un refresh ultérieur n'a qu'à mettre
	# à jour leur texte en place (voir refresh_resource_list_row) plutôt que
	# de tout détruire/recréer.
	if _blood_list.get_child_count() > 0:
		for c in _blood_list.get_children():
			refresh_resource_list_row(c, yields)
		return
	for blood_id: String in BLOOD_IDS:
		_blood_list.add_child(make_resource_list_row(blood_id, yields))


# ------------------------------------------------------- ressources primaires --
## Fenêtre ouverte depuis le "gros bouton" des ressources primaires (voir
## _build_top_bar) : le reste des ressources (matériaux raffinés, lingots,
## minerais précieux/exotiques), groupées avec un titre de section — voir
## SECONDARY_RESOURCE_GROUPS. Identique à la fenêtre équivalente de la Carte
## du monde (voir world_map_controller._build_primary_panel).
func _build_primary_panel() -> void:
	_primary_panel = GothicPanel.new()
	_primary_panel.anchor_left = 0.0
	_primary_panel.anchor_right = 0.0
	_primary_panel.anchor_top = 0.0
	_primary_panel.anchor_bottom = 1.0
	_primary_panel.offset_left = -SIDEBAR_EDGE_BLEED
	_primary_panel.offset_right = QUEST_PANEL_WIDTH - SIDEBAR_EDGE_BLEED
	_primary_panel.offset_top = TOP_BAR_HEIGHT + SIDE_PANEL_TOP_GAP
	_primary_panel.offset_bottom = -BOTTOM_BAR_HEIGHT
	_primary_panel.visible = false
	_primary_panel.ornate = true
	_primary_panel.slide_edge = "left"
	add_child(_primary_panel)

	var box := VBoxContainer.new()
	_primary_panel.add_padded_child(box, 34)
	box.add_child(make_panel_title_row("AUTRES RESSOURCES", close_primary_panel))

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_primary_list = VBoxContainer.new()
	_primary_list.add_theme_constant_override("separation", 6)
	_primary_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_primary_list)


func open_primary_panel() -> void:
	close_build_menu()
	close_quest_journal()
	close_building_panel()
	close_population_panel()
	close_tech_panel()
	close_blood_panel()
	close_defense_panel()
	_refresh_primary_panel(total_yields_per_min())
	_primary_panel.set_sliding_visible(true)


func close_primary_panel() -> void:
	_primary_panel.set_sliding_visible(false)


func toggle_primary_panel() -> void:
	if _primary_panel.is_sliding_visible():
		close_primary_panel()
	else:
		open_primary_panel()


func _refresh_primary_panel(yields: Dictionary = {}) -> void:
	if yields.is_empty():
		yields = total_yields_per_min()
	# Structure FIGÉE (PRIMARY_RESOURCE_IDS/SECONDARY_RESOURCE_GROUPS ne
	# changent jamais en cours de partie) : un refresh ultérieur ne touche
	# QUE les rangées de ressource (repérées par leur metadata "resource_id",
	# voir refresh_resource_list_row), jamais les titres/séparateurs, sans
	# rien reconstruire.
	if _primary_list.get_child_count() > 0:
		for c in _primary_list.get_children():
			if c.has_meta("resource_id"):
				refresh_resource_list_row(c, yields)
		return
	# Ressources primaires (Os/Bois/Pierre/Cuivre/Fer/Charbon) : déjà visibles
	# icône+montant dans le "gros bouton" de la barre du haut, mais listées
	# ici aussi pour bénéficier du rendement/minute affiché par
	# make_resource_list_row, que ce bouton compact n'a pas la place de montrer.
	var primary_title := Label.new()
	primary_title.text = Loc.t("Ressources primaires")
	primary_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_primary_list.add_child(primary_title)
	for id in PRIMARY_RESOURCE_IDS:
		_primary_list.add_child(make_resource_list_row(String(id), yields))
	# Séparateur posé AVANT chaque groupe (plutôt qu'après, voir même
	# correctif côté Carte du monde) : le dernier groupe ne se retrouve plus
	# avec un séparateur affiché dans le vide, sans rien après lui.
	for group: Dictionary in SECONDARY_RESOURCE_GROUPS:
		_primary_list.add_child(UiTheme.build_separator())
		var title := Label.new()
		title.text = Loc.t(String(group["title"]))
		title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
		_primary_list.add_child(title)
		for id in group["ids"]:
			_primary_list.add_child(make_resource_list_row(String(id), yields))


# ------------------------------------------------------------- bottom bar --
func _build_bottom_bar() -> void:
	var panel := GothicPanel.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -BOTTOM_BAR_HEIGHT
	panel.offset_bottom = 0
	add_child(panel)
	_bottom_bar_panel = panel
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_padded_child(box, 10)

	# Icône seule (voir set_button_icon), plus le "!" clignotant en badge
	# (voir _quests_badge_exclamation/_start_quest_highlight) — remplace
	# l'ancien texte "Quêtes (N) !" : plus lisible, cohérent avec les autres
	# boutons de navigation désormais réduits à une icône.
	# Icône agrandie (36 -> 60, demandé — direction artistique) VOLONTAIREMENT
	# plus grande que le bouton lui-même (custom_minimum_size reste à 44,
	# inchangé) : agrandir aussi custom_minimum_size ferait grossir la
	# hauteur minimale de HBoxContainer, que PanelContainer (GothicPanel)
	# répercute alors sur sa propre taille (Control ne peut jamais descendre
	# sous sa taille minimale calculée) — la barre s'agrandirait simplement
	# pour tout contenir, sans jamais laisser rien dépasser. En ne touchant
	# que l'icône (un TextureRect enfant du bouton, positionné par ancres/
	# offsets indépendamment de la taille du bouton — voir set_button_icon —
	# donc absent du calcul de taille minimale), elle déborde librement de
	# chaque côté du bouton tout en gardant la barre à sa hauteur normale.
	_quests_button = Button.new()
	_quests_button.custom_minimum_size = Vector2(44, 44)
	set_button_icon(_quests_button, "res://assets/images/ui/nav_quest.png", 60.0)
	# Signalé à l'audit UI : ce bouton (comme _build_menu_button juste après)
	# n'a ni texte ni info-bulle — seule l'icône devait porter tout le sens.
	_quests_button.tooltip_text = Loc.t("Journal des quêtes")
	_quests_button.pressed.connect(toggle_quest_journal)
	box.add_child(_quests_button)
	_quests_badge_exclamation = TextureRect.new()
	_quests_badge_exclamation.texture = load(ICON_EXCLAMATION)
	_quests_badge_exclamation.custom_minimum_size = Vector2(18, 18)
	_quests_badge_exclamation.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_quests_badge_exclamation.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_quests_badge_exclamation.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quests_badge_exclamation.anchor_left = 1.0
	_quests_badge_exclamation.anchor_right = 1.0
	_quests_badge_exclamation.offset_left = -14.0
	_quests_badge_exclamation.offset_right = 4.0
	_quests_badge_exclamation.offset_top = -4.0
	_quests_badge_exclamation.offset_bottom = 14.0
	_quests_badge_exclamation.visible = false
	_quests_button.add_child(_quests_badge_exclamation)

	var spacer_left := Control.new()
	spacer_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(spacer_left)

	# Icône agrandie — même traitement que _quests_button ci-dessus.
	_build_menu_button = Button.new()
	_build_menu_button.custom_minimum_size = Vector2(44, 44)
	set_button_icon(_build_menu_button, "res://assets/images/ui/nav_craft.png", 60.0)
	_build_menu_button.tooltip_text = Loc.t("Construire")
	_build_menu_button.pressed.connect(toggle_build_menu)
	box.add_child(_build_menu_button)

	# Bug corrigé : sans ce second spacer, Bâtiments se retrouvait collé au
	# bord droit de la barre — pile sous le bouton "Carte" (voir plus bas,
	# build_corner_nav_button), qui le recouvrait complètement une fois
	# ajouté par-dessus (même coin de l'écran, plus grand). Un spacer de
	# chaque côté le centre entre les deux, à l'écart du coin.
	var spacer_right := Control.new()
	spacer_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(spacer_right)

	# Bouton "Carte" retiré de cette rangée : voir build_corner_nav_button,
	# collé au coin bas-droit de l'ÉCRAN plutôt qu'aligné avec les autres
	# boutons de cette barre (demande explicite).
	_corner_nav_button = build_corner_nav_button(self, func() -> void: attack_pressed.emit(), Loc.t("Carte du monde"))


# --------------------------------------------------- indice de placement --
func _build_placement_hint() -> void:
	_placement_hint = Label.new()
	_placement_hint.anchor_left = 0.5
	_placement_hint.anchor_right = 0.5
	_placement_hint.anchor_top = 1.0
	_placement_hint.anchor_bottom = 1.0
	_placement_hint.offset_left = -160.0
	_placement_hint.offset_right = 160.0
	_placement_hint.offset_bottom = -(BOTTOM_BAR_HEIGHT + 8.0)
	_placement_hint.offset_top = _placement_hint.offset_bottom - 24.0
	_placement_hint.text = Loc.t("R : Pivoter (miroir)")
	_placement_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placement_hint.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_placement_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_placement_hint.add_theme_constant_override("shadow_offset_x", 1)
	_placement_hint.add_theme_constant_override("shadow_offset_y", 1)
	_placement_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_placement_hint.visible = false
	add_child(_placement_hint)


func show_placement_hint() -> void:
	_placement_hint.visible = true


func hide_placement_hint() -> void:
	_placement_hint.visible = false


# ------------------------------------------------------------- build menu --
## Le menu de construction est un plateau horizontal qui s'ouvre juste
## au-dessus de la barre du bas (comme une barre d'outils qui se déploie),
## et non plus une fenêtre modale centrée.
func _build_build_menu() -> void:
	_build_menu = GothicPanel.new()
	_build_menu.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_build_menu.offset_bottom = -BOTTOM_BAR_HEIGHT
	_build_menu.offset_top = -(BOTTOM_BAR_HEIGHT + BUILD_TRAY_HEIGHT)
	_build_menu.visible = false
	add_child(_build_menu)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_build_menu.add_padded_child(box, 10)

	# Onglets ET cartes de bâtiments toujours centrés sur la largeur de la
	# barre (demande explicite) — le tiroir de construction occupe toute la
	# largeur de l'écran, alors que son contenu réel reste bien plus étroit,
	# ce qui le laissait plaqué à gauche avec un grand vide à droite.
	var category_row := HBoxContainer.new()
	category_row.add_theme_constant_override("separation", 8)
	category_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(category_row)
	for category: String in BUILD_CATEGORIES:
		var cat_btn := Button.new()
		cat_btn.text = Loc.t(category)
		cat_btn.toggle_mode = true
		cat_btn.focus_mode = Control.FOCUS_NONE
		# Style explicite (signalé à l'audit UI) : ces onglets restaient au
		# style de bouton par défaut du thème, seul endroit du tiroir de
		# construction sans traitement visuel personnalisé — un fond clair et
		# un liseré doré marquent désormais l'onglet actif, cohérent avec le
		# reste de l'habillage du jeu (voir UiTheme.COL_PANEL_LIGHT/COL_GOLD).
		var tab_normal_sb := StyleBoxFlat.new()
		tab_normal_sb.bg_color = UiTheme.COL_PANEL_LIGHT.darkened(0.18)
		tab_normal_sb.border_color = UiTheme.COL_GOLD.darkened(0.35)
		tab_normal_sb.set_border_width_all(1)
		tab_normal_sb.set_corner_radius_all(4)
		tab_normal_sb.content_margin_left = 14.0
		tab_normal_sb.content_margin_right = 14.0
		tab_normal_sb.content_margin_top = 6.0
		tab_normal_sb.content_margin_bottom = 6.0
		var tab_pressed_sb: StyleBoxFlat = tab_normal_sb.duplicate()
		tab_pressed_sb.bg_color = UiTheme.COL_PANEL_LIGHT
		tab_pressed_sb.border_color = UiTheme.COL_GOLD
		tab_pressed_sb.set_border_width_all(2)
		var tab_hover_sb: StyleBoxFlat = tab_normal_sb.duplicate()
		tab_hover_sb.bg_color = UiTheme.COL_PANEL_LIGHT
		tab_hover_sb.border_color = UiTheme.COL_GOLD
		cat_btn.add_theme_stylebox_override("normal", tab_normal_sb)
		cat_btn.add_theme_stylebox_override("hover", tab_hover_sb)
		cat_btn.add_theme_stylebox_override("pressed", tab_pressed_sb)
		cat_btn.add_theme_stylebox_override("hover_pressed", tab_pressed_sb)
		cat_btn.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
		cat_btn.add_theme_color_override("font_hover_color", UiTheme.COL_GOLD)
		cat_btn.add_theme_color_override("font_pressed_color", UiTheme.COL_TEXT_GOLD)
		cat_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cat_btn.pressed.connect(func() -> void: _select_build_category(category))
		category_row.add_child(cat_btn)
		_category_buttons[category] = cat_btn

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	# CenterContainer intermédiaire (voir plus haut) : un ScrollContainer ne
	# centre jamais son contenu tout seul, il le colle en haut à gauche dès
	# qu'il tient sans défiler — ce wrapper le centre quand il tient, et
	# n'empêche pas le défilement normal dès qu'une catégorie déborde
	# (auquel cas il s'étire simplement à la largeur de son contenu, comme
	# n'importe quel CenterContainer avec un enfant plus large que lui).
	var build_list_center := CenterContainer.new()
	build_list_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_list_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(build_list_center)
	_build_list = HBoxContainer.new()
	_build_list.add_theme_constant_override("separation", 10)
	build_list_center.add_child(_build_list)


func open_build_menu() -> void:
	close_building_panel()
	close_quest_journal()
	close_population_panel()
	close_blood_panel()
	close_primary_panel()
	close_tech_panel()
	close_defense_panel()
	_select_build_category(_current_build_category if _current_build_category != "" else BUILD_CATEGORIES[0])
	_build_menu.visible = true


## Change l'onglet actif ("Production"/"Militaire"/"Décoration") et
## reconstruit le plateau de bâtiments avec uniquement ceux de cette
## catégorie. Rappelé à chaque ouverture du menu pour rafraîchir l'état
## "achetable" des cartes (les ressources ont pu changer entre-temps).
func _select_build_category(category: String) -> void:
	_current_build_category = category
	for cat: String in _category_buttons:
		_category_buttons[cat].button_pressed = (cat == category)
	for c in _build_list.get_children():
		c.queue_free()
	var available: Array[BuildingData] = GameData.buildable_buildings(throne_level, category, throne_placed, built_unique_ids)
	# Pendant le tutoriel (voir QuestManager.tutorial_required_building_id),
	# restreint le tiroir au SEUL bâtiment demandé par l'étape en cours —
	# demande explicite : tout le catalogue déjà "débloqué" (unlock_throne_level
	# 1 pour presque tout) noyait ce qu'on demandait vraiment au joueur. Tant
	# que la Guilde n'est pas bâtie (fin de cette phase), une étape qui ne
	# réclame aucun bâtiment (ex. former le premier thrall) doit vider le
	# tiroir plutôt que de laisser voir tout le catalogue — d'où le filtre
	# sur "not guild_done", pas sur l'id retourné lui-même (qui vaut aussi ""
	# une fois le tutoriel terminé, où le catalogue complet redevient voulu).
	# Distingue un tiroir vidé par le filtre du tutoriel d'une catégorie
	# GENUINEMENT sans bâtiment disponible (signalé à l'audit UI) : sans ça,
	# le même message générique s'affichait dans les deux cas, laissant le
	# joueur croire qu'une catégorie entière n'a rien à proposer alors qu'elle
	# est simplement mise de côté le temps du tutoriel.
	var tutorial_filtered := false
	if not QuestManager.has_flag("guild_done"):
		var had_buildings_before_filter: bool = not available.is_empty()
		var tutorial_building_id: String = QuestManager.tutorial_required_building_id()
		available = available.filter(func(bd: BuildingData) -> bool: return bd.id == tutorial_building_id)
		tutorial_filtered = had_buildings_before_filter and available.is_empty()
	if available.is_empty():
		var empty_label := Label.new()
		empty_label.text = (
			Loc.t("Terminez d'abord l'étape en cours du tutoriel — le catalogue complet reviendra une fois la Guilde bâtie.")
			if tutorial_filtered else
			Loc.t("Aucun bâtiment disponible dans cette catégorie pour l'instant.")
		)
		empty_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		_build_list.add_child(empty_label)
		return
	for data: BuildingData in available:
		var cost: Dictionary = data.cost_for_level(1)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(126, 88)
		btn.disabled = not ResourceManager.can_afford(cost)
		# Voir get_tutorial_highlight_target : seul moyen de retrouver la carte
		# d'un bâtiment précis dans ce tiroir reconstruit à chaque ouverture.
		btn.set_meta("building_id", data.id)
		btn.pressed.connect(func() -> void:
			build_requested.emit(data)
		)
		btn.mouse_entered.connect(func() -> void:
			_show_build_tooltip(data)
			if btn.disabled:
				_flash_insufficient_resources(cost)
		)
		btn.mouse_exited.connect(_hide_build_tooltip)

		var vbox := VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox.add_theme_constant_override("separation", 2)
		btn.add_child(vbox)

		if data.sprite_path != "":
			var tex_rect := TextureRect.new()
			tex_rect.texture = load(data.sprite_path)
			tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tex_rect.custom_minimum_size = Vector2(0, 36)
			tex_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
			tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(tex_rect)
		else:
			var icon_label := Label.new()
			icon_label.text = data.icon_text
			icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			icon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			icon_label.custom_minimum_size = Vector2(0, 36)
			icon_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
			icon_label.add_theme_font_size_override("font_size", 24)
			icon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(icon_label)

		var name_label := Label.new()
		name_label.text = Loc.t(data.display_name)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		name_label.add_theme_font_size_override("font_size", 11)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(name_label)

		# Icônes de ressource (voir build_icon_cost_row), pas un nom en toutes
		# lettres (signalé : "le nom de la ressource agrandit la largeur de
		# la case") — la carte a une largeur FIXE (126px, voir plus haut),
		# un nom long ("Poussière d'Ossements"...) la faisait déborder.
		# Icône réduite (10px) et espacement resserré (6px) : plusieurs
		# ressources doivent encore tenir côte à côte dans cette largeur.
		var cost_row: HBoxContainer = build_icon_cost_row(cost, 10.0, 6, 9)
		cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
		cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(cost_row)

		_build_list.add_child(btn)


func close_build_menu() -> void:
	_build_menu.visible = false
	_hide_build_tooltip()


func toggle_build_menu() -> void:
	if _build_menu.visible:
		close_build_menu()
	else:
		open_build_menu()


# --------------------------------------------------------- building tooltip --
## Fenêtre d'information qui apparaît au survol d'une carte de bâtiment dans
## le plateau "Bâtiments" : description complète + à quoi il sert (avec ses
## stats de niveau 1, puisqu'il n'est pas encore construit).
func _build_build_tooltip() -> void:
	_build_tooltip = GothicPanel.new()
	_build_tooltip.anchor_left = 0.5
	_build_tooltip.anchor_right = 0.5
	_build_tooltip.anchor_top = 1.0
	_build_tooltip.anchor_bottom = 1.0
	_build_tooltip.offset_left = -TOOLTIP_WIDTH / 2.0
	_build_tooltip.offset_right = TOOLTIP_WIDTH / 2.0
	_build_tooltip.offset_bottom = -(BOTTOM_BAR_HEIGHT + BUILD_TRAY_HEIGHT + TOOLTIP_GAP)
	_build_tooltip.offset_top = _build_tooltip.offset_bottom - TOOLTIP_HEIGHT
	_build_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_tooltip.visible = false
	add_child(_build_tooltip)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_tooltip.add_padded_child(box, 12)

	_tooltip_title = Label.new()
	_tooltip_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_tooltip_title.add_theme_font_size_override("font_size", 18)
	box.add_child(_tooltip_title)

	_tooltip_desc = Label.new()
	_tooltip_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_desc.custom_minimum_size = Vector2(TOOLTIP_WIDTH - 24.0, 0)
	_tooltip_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	_tooltip_desc.add_theme_color_override("font_color", UiTheme.COL_TEXT)
	box.add_child(_tooltip_desc)

	_tooltip_stats = Label.new()
	_tooltip_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_stats.custom_minimum_size = Vector2(TOOLTIP_WIDTH - 24.0, 0)
	_tooltip_stats.autowrap_mode = TextServer.AUTOWRAP_WORD
	_tooltip_stats.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	box.add_child(_tooltip_stats)

	# Bug corrigé (incohérence avec le reste du jeu — voir le journal des
	# quêtes/l'arbre technologique, où un bouton désactivé dit toujours
	# POURQUOI) : une carte de bâtiment inabordable se contentait de
	# désactiver sa case sans un mot, cette fenêtre au survol n'expliquant
	# que le rôle du bâtiment, jamais ce qui manque précisément pour
	# l'acheter.
	_tooltip_missing = Label.new()
	_tooltip_missing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_missing.custom_minimum_size = Vector2(TOOLTIP_WIDTH - 24.0, 0)
	_tooltip_missing.autowrap_mode = TextServer.AUTOWRAP_WORD
	# Même rouge que _building_upgrade_lock_label (voir plus bas) — un seul
	# ton d'avertissement partagé dans tout le panneau, pas un de plus.
	_tooltip_missing.add_theme_color_override("font_color", Color(0.92, 0.32, 0.28))
	box.add_child(_tooltip_missing)


func _show_build_tooltip(data: BuildingData) -> void:
	_tooltip_title.text = "%s — %s" % [data.icon_text, Loc.t(data.display_name)]
	_tooltip_desc.text = Loc.t(data.description)
	_tooltip_stats.text = _building_role_summary(data) + "\n" + _building_tooltip_stats(data)
	var missing: Array[String] = []
	var cost: Dictionary = data.cost_for_level(1)
	for res_id in cost:
		if ResourceManager.get_amount(String(res_id)) < float(cost[res_id]):
			missing.append(resource_display_name(String(res_id)))
	_tooltip_missing.text = Loc.t("Ressources insuffisantes : %s") % ", ".join(missing) if not missing.is_empty() else ""
	_tooltip_missing.visible = not missing.is_empty()
	_build_tooltip.visible = true


func _hide_build_tooltip() -> void:
	if _build_tooltip != null:
		_build_tooltip.visible = false


## Alerte proactive "ressource insuffisante" (ajoutée suite à l'audit UI) :
## fait clignoter en rouge la ressource manquante DIRECTEMENT sur la barre du
## haut dès que le joueur survole une carte non-achetable du tiroir de
## construction — jusqu'ici, seule l'infobulle (déjà ouverte au même instant,
## voir _show_build_tooltip/_tooltip_missing) le signalait, jamais la barre
## elle-même, là où le regard se pose le plus naturellement pour vérifier ce
## qui manque exactement.
func _flash_insufficient_resources(cost: Dictionary) -> void:
	for res_id in cost.keys():
		var id: String = String(res_id)
		if ResourceManager.get_amount(id) >= float(cost[res_id]):
			continue
		var target: Control = null
		if id == "blood":
			target = _blood_button
		elif _primary_labels.has(id):
			target = _primary_labels[id]
		if target == null:
			continue
		var tw := create_tween()
		tw.tween_property(target, "modulate", Color(1.8, 0.35, 0.35), 0.12)
		tw.tween_property(target, "modulate", Color(1, 1, 1), 0.5)


## Une phrase résumant à quoi sert ce bâtiment (production, stockage,
## entraînement, défense, ou le Trône lui-même).
func _building_role_summary(data: BuildingData) -> String:
	if data.is_town_hall:
		return Loc.t("Rôle : cœur de l'empire, débloque bâtiments/unités/quêtes et agrandit le territoire.")
	if data.produces_resource == "blood":
		return Loc.t("Rôle : génère du Sang au fil du temps.")
	if data.produces_resource == "bone_dust":
		return Loc.t("Rôle : génère des Os au fil du temps.")
	if data.produces_resource != "":
		return Loc.t("Rôle : génère des ressources au fil du temps.")
	if data.is_storage:
		# Liste nommée seulement pour une poignée de ressources (Ossuaire/
		# Coffre-Fort Osseux : "Sang, Os") — l'Entrepôt en couvre désormais 18
		# (toutes sauf Sang/Os, voir warehouse.tres) et cette même liste,
		# jointe en toutes lettres, débordait alors largement du popin fixe
		# du tiroir Bâtiments (bug signalé : "l'Entrepôt clignote au survol",
		# même cause que le popin des bâtiments de Défense — voir
		# TOOLTIP_HEIGHT/_building_tooltip_stats).
		var storage_names: Array[String] = _resource_display_names(data.storage_resources)
		if storage_names.size() > 4:
			return Loc.t("Rôle : augmente les réserves maximales de la plupart des ressources (hors Sang et Os).")
		return Loc.t("Rôle : augmente les réserves maximales de %s.") % ", ".join(storage_names)
	if data.trains_units:
		return Loc.t("Rôle : entraîne des unités et augmente la Population maximale.")
	if data.provides_housing:
		return Loc.t("Rôle : loge vos serviteurs et augmente la Population maximale.")
	if data.is_defense:
		# Texte corrigé (signalé à l'audit UI) : les raids ennemis sont
		# désormais réellement implémentés (voir world_map_controller.gd,
		# section raids) — ce bâtiment n'annonce plus une fonctionnalité "à
		# venir" qui existe déjà.
		return Loc.t("Rôle : défense contre les raids ennemis.")
	return Loc.t("Rôle : bâtiment de soutien.")


func _resource_display_names(ids: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for id in ids:
		result.append(resource_display_name(String(id)))
	return result


func _building_tooltip_stats(data: BuildingData) -> String:
	var bits: Array[String] = []
	if data.produces_resource != "":
		bits.append(Loc.t("Production Nv.1 : %.0f/min") % data.production_for_level(1))
	if data.is_storage:
		bits.append(Loc.t("Stockage Nv.1 : +%d") % data.storage_for_level(1))
	if data.trains_units or data.provides_housing:
		bits.append(Loc.t("Logement Nv.1 : +%d") % data.housing_for_level(1))
	if data.is_defense:
		bits.append(Loc.t("Dégâts Nv.1 : %d — Portée : %.0f") % [data.damage_for_level(1), data.range_for_level(1)])
	if data.max_servants > 0 and data.is_defense:
		# Formule différente de staff_multiplier (+25%/serviteur des bâtiments
		# de production) : la garnison AJOUTE directement sa propre puissance
		# (dégâts/PV) aux stats du bâtiment (voir Building.defense_damage/
		# defense_hp) — "+25% de rendement" serait faux ici.
		bits.append(Loc.t("Garnison : jusqu'à %d défenseurs") % data.max_servants)
	elif data.max_servants > 0 and data.supports_permanent_staff():
		bits.append(Loc.t("Serviteurs assignables : jusqu'à %d (+25%% de rendement chacun)") % data.max_servants)
	elif data.max_servants > 0:
		bits.append(Loc.t("Chantier : jusqu'à %d ouvriers pour accélérer la construction") % data.max_servants)
	var cost: Dictionary = data.cost_for_level(1)
	bits.append(Loc.t("Coût : %d Sang, %d Os — PV : %d — Construction : %ds") % [
		int(cost.get("blood", 0)), int(cost.get("bone_dust", 0)), data.hp_for_level(1), int(data.build_seconds_for_level(1))
	])
	return " | ".join(bits)


# --------------------------------------------------------- building panel --
## Positionné exactement comme le journal des quêtes (bande ancrée à gauche,
## entre la barre du haut et celle du bas) plutôt qu'une fenêtre flottante à
## taille fixe : ça élimine le chevauchement avec la barre de ressources et
## laisse largement la place de bien séparer chaque section (voir les
## build_separator() ci-dessous) au lieu de tout entasser dans une petite
## boîte de 420px de haut.
func _build_building_panel() -> void:
	_building_panel = GothicPanel.new()
	_building_panel.anchor_left = 0.0
	_building_panel.anchor_right = 0.0
	_building_panel.anchor_top = 0.0
	_building_panel.anchor_bottom = 1.0
	_building_panel.offset_left = -SIDEBAR_EDGE_BLEED
	_building_panel.offset_right = QUEST_PANEL_WIDTH - SIDEBAR_EDGE_BLEED
	_building_panel.offset_top = TOP_BAR_HEIGHT + SIDE_PANEL_TOP_GAP
	_building_panel.offset_bottom = -BOTTOM_BAR_HEIGHT
	_building_panel.visible = false
	_building_panel.ornate = true
	_building_panel.slide_edge = "left"
	add_child(_building_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	_building_panel.add_fixed_padded_child(outer, 34)

	# Titre + bouton de fermeture carré (voir Hud.make_close_button) sur la
	# même rangée : titre dynamique (nom + niveau, voir _refresh_building_panel)
	# donc pas construit via make_panel_title_row (titre statique) comme les
	# autres side bars.
	var title_row := HBoxContainer.new()
	outer.add_child(title_row)
	# RichTextLabel (pas Label) + vampiric_title_bbcode ci-dessous : ce titre
	# inclut le niveau du bâtiment ("Nv.%d"), et la police Vampetica ne gère
	# pas les chiffres — un Label ne peut pas mélanger deux polices dans une
	# seule chaîne, un RichTextLabel avec BBCode le peut (voir Hud.
	# vampiric_title_bbcode).
	_building_title = RichTextLabel.new()
	_building_title.bbcode_enabled = true
	_building_title.fit_content = true
	_building_title.scroll_active = false
	_building_title.add_theme_color_override("default_color", UiTheme.COL_TEXT_GOLD)
	_building_title.add_theme_font_size_override("normal_font_size", 20)
	_building_title.autowrap_mode = TextServer.AUTOWRAP_WORD
	_building_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_building_title)
	title_row.add_child(make_close_button(close_building_panel))
	_building_desc = Label.new()
	_building_desc.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	_building_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	outer.add_child(_building_desc)

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var box := VBoxContainer.new()
	_building_content_box = box
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)

	_building_stats = Label.new()
	_building_stats.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_building_stats)

	# Barre d'activité générique (voir _refresh_building_panel) : icône de la
	# ressource/unité en cours + barre de progression — demandé ("une barre
	# de production dans la sidebar"), même principe que Building.
	# _refresh_activity_visual au-dessus du bâtiment dans l'Empire.
	_activity_row = HBoxContainer.new()
	_activity_row.add_theme_constant_override("separation", 8)
	box.add_child(_activity_row)
	_activity_icon = TextureRect.new()
	_activity_icon.custom_minimum_size = Vector2(PANEL_ROW_ICON_SIZE, PANEL_ROW_ICON_SIZE)
	_activity_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_activity_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_activity_row.add_child(_activity_icon)
	var activity_bar_col := VBoxContainer.new()
	activity_bar_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	activity_bar_col.add_theme_constant_override("separation", 2)
	_activity_row.add_child(activity_bar_col)
	_activity_label = Label.new()
	_activity_label.add_theme_font_size_override("font_size", 11)
	_activity_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	activity_bar_col.add_child(_activity_label)
	_activity_bar = ProgressBar.new()
	_activity_bar.custom_minimum_size = Vector2(0, 8)
	_activity_bar.show_percentage = false
	activity_bar_col.add_child(_activity_bar)
	box.add_child(UiTheme.build_separator())

	_servant_slots_frame = PanelContainer.new()
	_servant_slots_frame.add_theme_stylebox_override("panel", UiTheme.compact_panel_stylebox())
	box.add_child(_servant_slots_frame)
	var servant_slots_inner := VBoxContainer.new()
	servant_slots_inner.add_theme_constant_override("separation", 8)
	_servant_slots_frame.add_child(servant_slots_inner)
	_servant_slots_label = Label.new()
	_servant_slots_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_servant_slots_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_servant_slots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	servant_slots_inner.add_child(_servant_slots_label)
	_servant_slots_row = HBoxContainer.new()
	_servant_slots_row.add_theme_constant_override("separation", 10)
	_servant_slots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	servant_slots_inner.add_child(_servant_slots_row)

	_storage_bonus_frame = PanelContainer.new()
	_storage_bonus_frame.add_theme_stylebox_override("panel", UiTheme.compact_panel_stylebox())
	box.add_child(_storage_bonus_frame)
	var storage_bonus_inner := VBoxContainer.new()
	storage_bonus_inner.add_theme_constant_override("separation", 8)
	_storage_bonus_frame.add_child(storage_bonus_inner)
	var storage_bonus_title := Label.new()
	storage_bonus_title.text = Loc.t("Augmentation du stockage :")
	storage_bonus_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	storage_bonus_title.autowrap_mode = TextServer.AUTOWRAP_WORD
	storage_bonus_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	storage_bonus_inner.add_child(storage_bonus_title)
	_storage_bonus_list = HFlowContainer.new()
	_storage_bonus_list.add_theme_constant_override("h_separation", 14)
	_storage_bonus_list.add_theme_constant_override("v_separation", 6)
	_storage_bonus_list.alignment = FlowContainer.ALIGNMENT_CENTER
	storage_bonus_inner.add_child(_storage_bonus_list)

	box.add_child(UiTheme.build_separator())

	# Fabrication manuelle (voir BuildingData.secondary_produces_resource) :
	_craft_recipe = VBoxContainer.new()
	_craft_recipe.add_theme_constant_override("separation", 2)
	box.add_child(_craft_recipe)
	# Fabrication manuelle (voir BuildingData.secondary_produces_resource) :
	# icône de la ressource fabriquée, sélecteur -/valeur/+ borné côté
	# _refresh_building_panel, puis un bouton qui déclenche le craft pour la
	# quantité affichée — voir craft_requested/Building.craft_secondary.
	# Aligné à GAUCHE (pas centré, demandé — "normalise la taille des
	# barres") : avec le bouton d'action en SIZE_EXPAND_FILL, la rangée
	# entière retombe systématiquement sur la même largeur/le même point de
	# départ que la rangée de production juste en dessous.
	_craft_row = HBoxContainer.new()
	_craft_row.add_theme_constant_override("separation", 6)
	box.add_child(_craft_row)
	_craft_icon = make_resource_icon("", PANEL_ROW_ICON_SIZE)
	_craft_icon.custom_minimum_size = Vector2(PANEL_ROW_ICON_SIZE, PANEL_ROW_ICON_SIZE)
	_craft_row.add_child(_craft_icon)
	_craft_minus_btn = Button.new()
	_craft_minus_btn.custom_minimum_size = PANEL_ROW_BUTTON_SIZE
	set_button_icon(_craft_minus_btn, ICON_MINUS, 22.0)
	_craft_minus_btn.pressed.connect(func() -> void:
		_craft_quantity = maxi(1, _craft_quantity - 1)
		_refresh_building_panel()
	)
	_craft_row.add_child(_craft_minus_btn)
	_craft_qty_label = LineEdit.new()
	_craft_qty_label.custom_minimum_size = PANEL_ROW_QTY_LABEL_SIZE
	_craft_qty_label.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_craft_qty_label.max_length = 9
	_craft_qty_label.select_all_on_focus = true
	_craft_qty_label.tooltip_text = Loc.t("Saisissez la quantité à transformer")
	_craft_qty_label.text_changed.connect(func(value: String) -> void: _on_conversion_quantity_changed(false, value))
	_craft_qty_label.text_submitted.connect(func(_value: String) -> void: _finish_conversion_quantity(false))
	_craft_qty_label.focus_exited.connect(func() -> void: _finish_conversion_quantity(false))
	_craft_row.add_child(_craft_qty_label)
	_craft_plus_btn = Button.new()
	_craft_plus_btn.custom_minimum_size = PANEL_ROW_BUTTON_SIZE
	set_button_icon(_craft_plus_btn, ICON_PLUS, 22.0)
	_craft_plus_btn.pressed.connect(func() -> void:
		if _current_building != null:
			_craft_quantity = mini(_craft_quantity + 1, maxi(1, _current_building.max_craftable_secondary()))
			_refresh_building_panel()
	)
	_craft_row.add_child(_craft_plus_btn)
	_craft_max_btn = Button.new()
	_craft_max_btn.text = Loc.t("Max")
	_craft_max_btn.custom_minimum_size = Vector2(42, PANEL_ROW_BUTTON_SIZE.y)
	_craft_max_btn.add_theme_font_size_override("font_size", 11)
	_craft_max_btn.pressed.connect(func() -> void:
		if _current_building != null:
			_craft_quantity = maxi(1, _current_building.max_craftable_secondary())
			_refresh_building_panel()
	)
	_craft_row.add_child(_craft_max_btn)
	_craft_btn = Button.new()
	_craft_btn.custom_minimum_size = Vector2(0, PANEL_ROW_BUTTON_SIZE.y)
	_craft_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_craft_btn.pressed.connect(func() -> void:
		if _current_building != null:
			craft_requested.emit(_current_building, _craft_quantity)
			_craft_quantity = 1
	)
	_craft_row.add_child(_craft_btn)

	# Production manuelle (voir BuildingData.manual_production) : même idiome
	# que la fabrication ci-dessus (sélecteur -/valeur/+ puis bouton), plus un
	# statut affichant le lot en cours (voir _refresh_building_panel) — les
	# bâtiments concernés ne produisent plus tout seuls, voir
	# ResourceManager._on_tick.
	_produce_status_label = Label.new()
	_produce_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_produce_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_produce_status_label.add_theme_font_size_override("font_size", 12)
	_produce_status_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	box.add_child(_produce_status_label)
	_produce_progress_bar = ProgressBar.new()
	_produce_progress_bar.custom_minimum_size = Vector2(0, 12)
	_produce_progress_bar.show_percentage = false
	box.add_child(_produce_progress_bar)
	_produce_pending_label = Label.new()
	_produce_pending_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_produce_pending_label.add_theme_font_size_override("font_size", 12)
	_produce_pending_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	box.add_child(_produce_pending_label)
	_produce_pause_label = Label.new()
	_produce_pause_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_produce_pause_label.add_theme_font_size_override("font_size", 12)
	_produce_pause_label.add_theme_color_override("font_color", UiTheme.COL_ENEMY_OUTLINE)
	box.add_child(_produce_pause_label)
	_produce_recipe = VBoxContainer.new()
	_produce_recipe.add_theme_constant_override("separation", 2)
	box.add_child(_produce_recipe)
	# Alignée à GAUCHE (pas centrée, demandé — voir la rangée de fabrication
	# ci-dessus, même raisonnement) : bouton d'action en SIZE_EXPAND_FILL
	# pour retomber sur la même largeur/le même point de départ qu'elle.
	_produce_row = HBoxContainer.new()
	_produce_row.add_theme_constant_override("separation", 6)
	box.add_child(_produce_row)
	_produce_icon = make_resource_icon("", PANEL_ROW_ICON_SIZE)
	_produce_icon.custom_minimum_size = Vector2(PANEL_ROW_ICON_SIZE, PANEL_ROW_ICON_SIZE)
	_produce_row.add_child(_produce_icon)
	_produce_minus_btn = Button.new()
	_produce_minus_btn.custom_minimum_size = PANEL_ROW_BUTTON_SIZE
	set_button_icon(_produce_minus_btn, ICON_MINUS, 22.0)
	_produce_minus_btn.pressed.connect(func() -> void:
		_produce_quantity = maxi(1, _produce_quantity - 1)
		_refresh_building_panel()
	)
	_produce_row.add_child(_produce_minus_btn)
	_produce_qty_label = LineEdit.new()
	_produce_qty_label.custom_minimum_size = PANEL_ROW_QTY_LABEL_SIZE
	_produce_qty_label.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_produce_qty_label.max_length = 9
	_produce_qty_label.select_all_on_focus = true
	_produce_qty_label.tooltip_text = Loc.t("Saisissez la quantité à produire")
	_produce_qty_label.text_changed.connect(func(value: String) -> void: _on_conversion_quantity_changed(true, value))
	_produce_qty_label.text_submitted.connect(func(_value: String) -> void: _finish_conversion_quantity(true))
	_produce_qty_label.focus_exited.connect(func() -> void: _finish_conversion_quantity(true))
	_produce_row.add_child(_produce_qty_label)
	_produce_plus_btn = Button.new()
	_produce_plus_btn.custom_minimum_size = PANEL_ROW_BUTTON_SIZE
	set_button_icon(_produce_plus_btn, ICON_PLUS, 22.0)
	_produce_plus_btn.pressed.connect(func() -> void:
		if _current_building != null:
			_produce_quantity = mini(_produce_quantity + 1, maxi(1, _current_building.max_manual_batch()))
			_refresh_building_panel()
	)
	_produce_row.add_child(_produce_plus_btn)
	_produce_max_btn = Button.new()
	_produce_max_btn.text = Loc.t("Max")
	_produce_max_btn.custom_minimum_size = Vector2(42, PANEL_ROW_BUTTON_SIZE.y)
	_produce_max_btn.add_theme_font_size_override("font_size", 11)
	_produce_max_btn.pressed.connect(func() -> void:
		if _current_building != null:
			_produce_quantity = maxi(1, _current_building.max_manual_batch())
			_refresh_building_panel()
	)
	_produce_row.add_child(_produce_max_btn)
	_produce_btn = Button.new()
	_produce_btn.custom_minimum_size = Vector2(0, PANEL_ROW_BUTTON_SIZE.y)
	_produce_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_produce_btn.pressed.connect(func() -> void:
		if _current_building != null:
			produce_requested.emit(_current_building, _produce_quantity)
			_produce_quantity = 1
	)
	_produce_row.add_child(_produce_btn)
	box.add_child(UiTheme.build_separator())

	_train_title = Label.new()
	_train_title.text = Loc.t("Production :")
	_train_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	box.add_child(_train_title)
	_train_list = VBoxContainer.new()
	_train_list.add_theme_constant_override("separation", 4)
	box.add_child(_train_list)

	_queue_rows = VBoxContainer.new()
	_queue_rows.add_theme_constant_override("separation", 6)
	box.add_child(_queue_rows)

	# Section de l'Autel du Sacrifice (voir BuildingData.is_sacrificial) :
	# remplace "Entraîner" pour ce type de bâtiment précis — jamais les deux
	# en même temps (voir _refresh_building_panel).
	_sacrifice_title = Label.new()
	_sacrifice_title.text = Loc.t("Sacrifier :")
	_sacrifice_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	box.add_child(_sacrifice_title)
	_sacrifice_list = VBoxContainer.new()
	_sacrifice_list.add_theme_constant_override("separation", 4)
	box.add_child(_sacrifice_list)
	# Validation unique hors de la zone défilante, juste au-dessus des actions
	# fixes du bâtiment : reste accessible même avec beaucoup de types d'unités.
	_sacrifice_footer = VBoxContainer.new()
	_sacrifice_footer.add_theme_constant_override("separation", 8)
	outer.add_child(_sacrifice_footer)

	# Tableau de la Guilde (voir BuildingData.is_guild) : remplace tout ce qui
	# précède (serviteurs/entraînement/sacrifice) pour ce bâtiment précis.
	_guild_board_title = Label.new()
	_guild_board_title.text = Loc.t("Contrats proposés :")
	_guild_board_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	box.add_child(_guild_board_title)
	_guild_next_label = Label.new()
	_guild_next_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	_guild_next_label.add_theme_font_size_override("font_size", 11)
	box.add_child(_guild_next_label)
	_guild_board_list = VBoxContainer.new()
	_guild_board_list.add_theme_constant_override("separation", 10)
	box.add_child(_guild_board_list)

	# Amélioration de niveau : hors de la zone défilante (voir action_row
	# juste en dessous, même principe) — demandé ("doit être collé en bas de
	# la sidebar, au-dessus des boutons déplacer et suppr") : TOUJOURS visible
	# juste au-dessus de Déplacer/Détruire, quelle que soit la longueur du
	# contenu défilant au-dessus (serviteurs, entraînement, fabrication...).
	_building_upgrade_card = PanelContainer.new()
	_building_upgrade_card.add_theme_stylebox_override("panel", UiTheme.compact_panel_stylebox())
	outer.add_child(_building_upgrade_card)
	var upgrade_card_box := VBoxContainer.new()
	upgrade_card_box.add_theme_constant_override("separation", 8)
	_building_upgrade_card.add_child(upgrade_card_box)
	_building_upgrade_title = Label.new()
	_building_upgrade_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_building_upgrade_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	upgrade_card_box.add_child(_building_upgrade_title)
	# Voir BuildingData.evolution_tier2_unit/evolution_tier2_min_level —
	# demandé : plutôt qu'un message sur la carte d'évolution elle-même
	# ("cette unité est déblocable au niveau 2"), l'unité concernée (voir
	# _train_list ci-dessous) reste entièrement MASQUÉE tant que ce niveau
	# n'est pas atteint, et c'est CETTE carte d'amélioration qui annonce ce
	# qu'elle débloque.
	_building_upgrade_unlock_label = Label.new()
	_building_upgrade_unlock_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_building_upgrade_unlock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_building_upgrade_unlock_label.add_theme_font_size_override("font_size", 11)
	_building_upgrade_unlock_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	upgrade_card_box.add_child(_building_upgrade_unlock_label)
	_building_upgrade_cost_row = HBoxContainer.new()
	_building_upgrade_cost_row.add_theme_constant_override("separation", 16)
	_building_upgrade_cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
	upgrade_card_box.add_child(_building_upgrade_cost_row)
	_building_upgrade_btn = Button.new()
	_building_upgrade_btn.text = Loc.t("Améliorer")
	_building_upgrade_btn.custom_minimum_size = Vector2(0, PANEL_ROW_BUTTON_SIZE.y)
	_building_upgrade_btn.pressed.connect(func() -> void:
		if _current_building != null:
			upgrade_requested.emit(_current_building)
	)
	upgrade_card_box.add_child(_building_upgrade_btn)
	_building_upgrade_lock_label = Label.new()
	_building_upgrade_lock_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_building_upgrade_lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_building_upgrade_lock_label.add_theme_color_override("font_color", Color(0.92, 0.32, 0.28))
	upgrade_card_box.add_child(_building_upgrade_lock_label)

	# Déplacer/Détruire restent hors de la zone défilante, collés en bas du
	# panneau quelle que soit la position de défilement — au même titre que
	# le bouton de fermeture, désormais dans title_row (voir plus haut).
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(action_row)
	# Icône seule (voir set_button_icon, pour_claude/interface/move.png) —
	# remplace le texte "Déplacer", même traitement que "Détruire" juste en
	# dessous (demande explicite).
	_building_move_btn = Button.new()
	_building_move_btn.custom_minimum_size = Vector2(44, 44)
	_building_move_btn.tooltip_text = Loc.t("Déplacer")
	set_button_icon(_building_move_btn, ICON_MOVE, 32.0)
	_building_move_btn.pressed.connect(func() -> void:
		if _current_building != null:
			move_requested.emit(_current_building)
	)
	action_row.add_child(_building_move_btn)
	# Icône seule (voir set_button_icon) — remplace le texte "Détruire" +
	# icône corbeille en sibling (demande explicite).
	_building_destroy_btn = Button.new()
	_building_destroy_btn.custom_minimum_size = Vector2(44, 44)
	_building_destroy_btn.tooltip_text = Loc.t("Détruire")
	set_button_icon(_building_destroy_btn, ICON_TRASH, 32.0)
	_building_destroy_btn.pressed.connect(func() -> void:
		if _current_building != null:
			destroy_requested.emit(_current_building)
	)
	action_row.add_child(_building_destroy_btn)


## Popin de confirmation ouverte avant toute destruction de bâtiment : liste
## les ressources récupérables (75% du coût total investi, cumulé sur tous
## les niveaux) afin que le joueur valide en connaissance de cause.
func _build_destroy_confirm_panel() -> void:
	# Voir _destroy_confirm_backdrop (déclaration) — rattaché à
	# visibility_changed plutôt que dupliqué dans chaque endroit qui bascule
	# _destroy_confirm_panel.visible : garantit que le fond reste toujours
	# synchronisé avec le panneau, quel que soit le chemin de fermeture
	# emprunté (bouton "X", "Annuler", confirmation).
	_destroy_confirm_backdrop = ColorRect.new()
	_destroy_confirm_backdrop.color = Color(0, 0, 0, 0.55)
	_destroy_confirm_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_destroy_confirm_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_destroy_confirm_backdrop.visible = false
	add_child(_destroy_confirm_backdrop)

	_destroy_confirm_panel = GothicPanel.new()
	_destroy_confirm_panel.visibility_changed.connect(func() -> void: _destroy_confirm_backdrop.visible = _destroy_confirm_panel.visible)
	# Bug corrigé (incohérence visuelle) : position/taille FIXES en pixels,
	# calées sur une seule résolution — contrairement à toute autre fenêtre
	# de ce fichier (voir _build_build_tooltip pour le même centrage par
	# ancres), elle ne restait donc PAS centrée sur un viewport différent.
	_destroy_confirm_panel.anchor_left = 0.5
	_destroy_confirm_panel.anchor_right = 0.5
	_destroy_confirm_panel.anchor_top = 0.5
	_destroy_confirm_panel.anchor_bottom = 0.5
	_destroy_confirm_panel.offset_left = -180.0
	_destroy_confirm_panel.offset_right = 180.0
	_destroy_confirm_panel.offset_top = -100.0
	_destroy_confirm_panel.offset_bottom = 100.0
	_destroy_confirm_panel.visible = false
	add_child(_destroy_confirm_panel)

	var box := VBoxContainer.new()
	_destroy_confirm_panel.add_padded_child(box)
	# Bug corrigé (incohérence visuelle) : ce titre était un Label isolé sans
	# bouton "X", contrairement à TOUTE autre fenêtre du jeu (voir
	# make_panel_title_row, utilisé par Population/Sangs/Ressources/Journal/
	# Tech...) — seul un bouton "Annuler" tout en bas fermait la popin, un
	# aller-retour de souris inutile pour un simple clic-hors-de-propos.
	box.add_child(make_panel_title_row("Détruire ce bâtiment ?", close_destroy_confirm))
	_destroy_confirm_label = Label.new()
	_destroy_confirm_label.custom_minimum_size = Vector2(330, 0)
	_destroy_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_destroy_confirm_label)

	var confirm_btn := Button.new()
	confirm_btn.text = Loc.t("Confirmer la destruction")
	confirm_btn.pressed.connect(func() -> void:
		if _pending_destroy_building != null:
			destroy_confirmed.emit(_pending_destroy_building, _pending_destroy_refund)
		close_destroy_confirm()
	)
	box.add_child(confirm_btn)


## Ouverte par empire_view.gd une fois le remboursement calculé (voir
## Building et empire_view._compute_refund) — n'effectue aucune destruction
## elle-même, se contente d'afficher le récapitulatif et d'attendre la
## confirmation du joueur.
func show_destroy_confirm(b: Building, refund: Dictionary) -> void:
	Sfx.play("ui_open")
	_pending_destroy_building = b
	_pending_destroy_refund = refund
	var parts: Array[String] = []
	for res_id in refund:
		parts.append("%d %s" % [int(refund[res_id]), resource_display_name(String(res_id))])
	_destroy_confirm_label.text = Loc.t("Vous récupérerez : %s") % (", ".join(parts) if not parts.is_empty() else Loc.t("rien"))
	_destroy_confirm_panel.visible = true


func close_destroy_confirm() -> void:
	_destroy_confirm_panel.visible = false
	_pending_destroy_building = null
	_pending_destroy_refund = {}


## Petite fenêtre qui s'ouvre au clic sur une case d'assignation vide :
## liste toutes les unités possédées non assignées, groupées par type, avec
## leur nombre — cliquer une ligne l'assigne au bâtiment concerné.
func _build_unit_picker() -> void:
	# Voir _unit_pick_backdrop (déclaration) — même principe que
	# _destroy_confirm_backdrop juste au-dessus.
	_unit_pick_backdrop = ColorRect.new()
	_unit_pick_backdrop.color = Color(0, 0, 0, 0.55)
	_unit_pick_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_unit_pick_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_unit_pick_backdrop.visible = false
	add_child(_unit_pick_backdrop)

	_unit_pick_panel = GothicPanel.new()
	_unit_pick_panel.visibility_changed.connect(func() -> void: _unit_pick_backdrop.visible = _unit_pick_panel.visible)
	# Bug corrigé : même incohérence que _build_destroy_confirm_panel
	# (position/taille fixes en pixels plutôt qu'un centrage par ancres).
	_unit_pick_panel.anchor_left = 0.5
	_unit_pick_panel.anchor_right = 0.5
	_unit_pick_panel.anchor_top = 0.5
	_unit_pick_panel.anchor_bottom = 0.5
	_unit_pick_panel.offset_left = -140.0
	_unit_pick_panel.offset_right = 140.0
	_unit_pick_panel.offset_top = -120.0
	_unit_pick_panel.offset_bottom = 120.0
	_unit_pick_panel.visible = false
	add_child(_unit_pick_panel)

	var box := VBoxContainer.new()
	_unit_pick_panel.add_padded_child(box, 12)
	# Bug corrigé (même incohérence que _build_destroy_confirm_panel) : titre
	# isolé sans "X", fermeture reléguée à un bouton "Annuler" tout en bas.
	var title_row := make_panel_title_row("Assigner une unité", func() -> void: _unit_pick_panel.visible = false)
	_unit_pick_title = title_row.get_child(0) as Label
	box.add_child(title_row)

	_unit_pick_list = VBoxContainer.new()
	_unit_pick_list.add_theme_constant_override("separation", 6)
	box.add_child(_unit_pick_list)


func _open_unit_picker(b: Building) -> void:
	_picker_building = b
	_unit_pick_title.text = Loc.t("Assigner une unité")
	for c in _unit_pick_list.get_children():
		c.queue_free()
	var any_available := false
	for unit_id in ArmyManager.army.keys():
		var count: int = int(ArmyManager.army[unit_id])
		if count <= 0:
			continue
		any_available = true
		var unit_data: UnitData = GameData.get_unit(String(unit_id))
		var name_str: String = Loc.t(unit_data.display_name) if unit_data != null else String(unit_id)
		var btn := Button.new()
		btn.text = "%s x%d" % [name_str, count]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			servant_assign_requested.emit(_picker_building, String(unit_id))
			_unit_pick_panel.visible = false
			refresh_open_building_panel()
		)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(make_unit_portrait(unit_data, 36.0, UiTheme.COL_GOLD, true))
		row.add_child(btn)
		_unit_pick_list.add_child(row)
	if not any_available:
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucune unité disponible.")
		_unit_pick_list.add_child(empty_label)
	_unit_pick_panel.visible = true


## Réutilise le même panneau que _open_unit_picker (liste de boutons, clic =
## choix) pour un usage différent : choisir QUEL type entraîner, quand un
## bâtiment peut en entraîner PLUSIEURS (voir GameData.trainable_units,
## global — pas filtré par bâtiment — donc dès qu'un second type se
## débloque, ex. Ailenoire via le drapeau "village_drained"). Sans ce
## picker, la case "+" pleine largeur de la file (voir _build_queue_slot_row)
## n'aurait aucun moyen non ambigu de savoir quoi mettre en file dès que
## single_trainable devient null — c'était le bug corrigé ici : les cases
## restaient alors désactivées en permanence, quel que soit le nombre
## d'emplacements de file encore libres.
func _open_train_picker(b: Building) -> void:
	_picker_building = b
	_unit_pick_title.text = Loc.t("Choisir l'unité à exhumer")
	for c in _unit_pick_list.get_children():
		c.queue_free()
	var trainables: Array[UnitData] = GameData.trainable_units(throne_level, b.data.id)
	if trainables.is_empty():
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucune unité entraînable pour l'instant.")
		_unit_pick_list.add_child(empty_label)
	for unit_data: UnitData in trainables:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(make_unit_portrait(unit_data, 36.0, UiTheme.COL_GOLD, true))
		var name_lbl := Label.new()
		name_lbl.text = Loc.t(unit_data.display_name)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)
		# Coût avec la ressource manquante en rouge (voir Hud.build_cost_row) :
		# le bouton "Exhumer" désactivé seul ne disait pas LAQUELLE bloquait.
		row.add_child(build_cost_row(b.train_cost(unit_data)))
		var btn := Button.new()
		btn.text = Loc.t("Exhumer")
		btn.disabled = not b.can_queue_train(unit_data)
		btn.pressed.connect(func() -> void:
			train_requested.emit(unit_data, _picker_building)
			_unit_pick_panel.visible = false
		)
		row.add_child(btn)
		_unit_pick_list.add_child(row)
	_unit_pick_panel.visible = true


func open_building_panel(building: Building) -> void:
	SessionLog.record("open_building_panel", {"building": building.data.id, "cell": str(building.cell), "level": building.level})
	close_build_menu()
	close_quest_journal()
	close_population_panel()
	close_blood_panel()
	close_primary_panel()
	close_tech_panel()
	close_defense_panel()
	if _current_building != building:
		_sacrifice_selection.clear()
	_current_building = building
	_craft_quantity = 1
	_produce_quantity = 1
	_building_panel.visible = true
	_refresh_building_panel()


## Reconstruit la rangée de cases d'assignation : une case pleine par
## emplacement occupé (clic = désassigner), une case "+" par emplacement
## libre (clic = ouvrir le choix d'unité). Fonctionne pendant la construction
## (accélère le chantier, tout bâtiment confondu) et, une fois achevé, pour
## le rendement/la garnison — mais plus pour l'entraînement (voir hide_zone
## ci-dessous, la carte "Production :" gère désormais tout seule aussi bien
## l'entraînement que l'évolution, voir _build_evolution_recipe_row).
func _rebuild_servant_slots(b: Building, data: BuildingData) -> void:
	# Demandé : "supprime les zones 'personnel assigné' des bâtiments de
	# production d'unité, le bouton évoluer doit automatiquement utiliser un
	# thrall de libre sans avoir besoin de le mettre dans le bâtiment" — un
	# bâtiment d'entraînement (data.trains_units) achevé n'a donc plus cette
	# zone du tout. Même demande étendue aux bâtiments de stockage (Entrepôt/
	# Ossuaire/Coffre-Fort Osseux, data.is_storage) : remplacée une fois
	# achevés par _storage_bonus_frame (voir _refresh_storage_bonus_frame),
	# le détail de l'augmentation de stockage ressource par ressource plutôt
	# qu'un bouton d'assignation. Reste actif PENDANT la construction
	# (b.is_building) dans les deux cas : l'accélération de chantier par
	# serviteur assigné est une mécanique commune à tout bâtiment, sans
	# rapport avec l'entraînement ou le stockage eux-mêmes.
	# L'Autel du Sang (data.brewable_bloods, voir Building.brew_blood) suit la
	# même règle que l'entraînement : le geste se lance depuis sa propre
	# carte de recette, jamais en assignant un serviteur.
	var hide_zone: bool = data.max_servants <= 0 or data.is_town_hall or (not b.is_building and not data.supports_permanent_staff())
	if hide_zone:
		# Bug corrigé : sans ceci, ce cadre restait "visible" (mais vide) —
		# Hud.collapse_separators le voyait alors comme un bloc de contenu
		# réel et gardait ses séparateurs allumés même pour un bâtiment sans
		# le moindre serviteur (ex. le Trône).
		_servant_slots_frame.visible = false
		_servant_slots_signature = ""
		_servant_slots_building = null
		for c in _servant_slots_row.get_children():
			c.queue_free()
		return
	_servant_slots_frame.visible = true
	# Bug corrigé (adjacent au signalement sur l'Arène des Thralls) : ce
	# libellé ne distinguait jamais QUEL effet le personnel assigné produit
	# réellement ici — "rendement" pour TOUT bâtiment achevé, y compris une
	# défense (où le personnel ajoute ses PROPRES dégâts/PV de garnison, voir
	# Building.defense_damage/defense_hp — staff_multiplier() n'y intervient
	# même pas, un pourcentage y serait donc un chiffre inventé, sans rapport
	# avec le vrai calcul).
	if b.is_building:
		var speed_pct: int = int(round(Building.SERVANT_BONUS_PER_UNIT * float(b.assigned_units.size()) * 100.0))
		_servant_slots_label.text = Loc.t("Serviteurs (+%d%% vitesse de construction) :") % speed_pct
	elif data.is_defense:
		_servant_slots_label.text = Loc.t("Garnison (renforce dégâts et PV) :")
	else:
		var yield_pct: int = int(round((b.staff_multiplier() - 1.0) * 100.0))
		_servant_slots_label.text = Loc.t("Serviteurs (+%d%% rendement) :") % yield_pct

	# Reconstruit seulement si les emplacements occupés ont changé depuis la
	# dernière fois (voir _guild_board_signature/_sacrifice_signature pour le
	# même principe) : sans ce garde, les cases "+" restaient impossibles à
	# cliquer, détruites et recréées à chaque frame tant qu'une exhumation
	# tournait n'importe où dans l'Empire (ArmyManager.training_changed), un
	# vrai clic tombant alors presque toujours entre l'ancienne case et sa
	# remplaçante.
	var sig := "%s|%d" % [",".join(b.assigned_units), data.max_servants]
	if sig == _servant_slots_signature and _servant_slots_building == b:
		return
	_servant_slots_signature = sig
	_servant_slots_building = b
	for c in _servant_slots_row.get_children():
		c.queue_free()
	for i in range(data.max_servants):
		var slot: Button
		if i < b.assigned_units.size():
			slot = Button.new()
			var unit_id: String = b.assigned_units[i]
			var unit_data: UnitData = GameData.get_unit(unit_id)
			add_centered_unit_portrait(slot, unit_data, 36.0)
			slot.tooltip_text = Loc.t(unit_data.display_name) if unit_data != null else unit_id
			var slot_index := i
			slot.pressed.connect(func() -> void: servant_unassign_requested.emit(b, slot_index))
		else:
			# Cadre en pointillé (voir dashed_slot.gd) — même traitement que
			# les cases encore libres de la file d'entraînement (voir
			# _build_queue_slot_row), demandé pour marquer clairement un
			# emplacement d'AJOUT plutôt qu'un simple "+" flottant sans cadre.
			slot = preload("res://scripts/ui/dashed_slot.gd").new()
			set_button_icon(slot, ICON_PLUS, 28.0)
			slot.pressed.connect(func() -> void: _open_unit_picker(b))
		slot.custom_minimum_size = Vector2(44, 44)
		slot.size = Vector2(44, 44)
		_servant_slots_row.add_child(slot)


## Remplace _rebuild_servant_slots pour un bâtiment de stockage achevé (voir
## son hide_zone) : une carte par ressource dont ce bâtiment augmente la
## réserve maximale (BuildingData.storage_resources), icône + bonus actuel
## (Building.storage_bonus(), IDENTIQUE pour chacune — voir ResourceManager.
## recalc_caps, le même bonus s'applique à toute la liste) — demandé : "ajoute
## l'augmentation de stockage pour chaque ressource augmentée, avec les
## images", plutôt qu'un seul total agrégé sans détail.
func _refresh_storage_bonus_frame(b: Building, data: BuildingData) -> void:
	if not data.is_storage or b.is_building:
		_storage_bonus_frame.visible = false
		for c in _storage_bonus_list.get_children():
			c.queue_free()
		return
	_storage_bonus_frame.visible = true
	for c in _storage_bonus_list.get_children():
		c.queue_free()
	var bonus: int = b.storage_bonus()
	for res_id: String in data.storage_resources:
		_storage_bonus_list.add_child(make_storage_bonus_pair(res_id, bonus, 20.0))


## Décrit ce que le PROCHAIN niveau apporte, affiché sur la carte
## "Amélioration disponible" (voir _building_upgrade_unlock_label) — demandé
## : "c'est très bien la ligne indiquant ce qu'octroie l'amélioration...
## je veux que tu fasses la même chose sur tous les bâtiments", généralisé
## depuis l'annonce du second palier d'évolution de l'Arène des Thralls
## (seul cas d'origine). Valeurs BRUTES de niveau (BuildingData.xxx_for_level),
## jamais les méthodes d'instance (Building.production_per_min...), qui
## mélangent les bonus de serviteurs/technologie : ceux-ci s'appliquent de
## toute façon aussi bien au niveau actuel qu'au suivant, ils ne disent rien
## de ce que CE niveau précis change à lui seul.
func _upgrade_benefit_text(data: BuildingData, next_level: int) -> String:
	if data.evolution_tier2_unit != "" and next_level == data.evolution_tier2_min_level:
		var tier2_data: UnitData = GameData.get_unit(data.evolution_tier2_unit)
		var tier2_name: String = Loc.t(tier2_data.display_name) if tier2_data != null else data.evolution_tier2_unit
		return Loc.t("Débloque l'unité « %s »") % tier2_name
	if data.is_town_hall:
		var size: int = data.grid_size_for_level(next_level)
		return Loc.t("Agrandit le territoire (%dx%d)") % [size, size]
	# PV toujours en tête (voir _building_stats, même convention juste
	# au-dessus dans ce panneau) : garantit une ligne non vide même pour un
	# bâtiment sans production/stockage/logement/défense particuliers.
	var bits: Array[String] = [Loc.t("PV : %d") % data.hp_for_level(next_level)]
	if data.produces_resource != "":
		bits.append(Loc.t("Production : %.0f/min") % data.production_for_level(next_level))
	if data.is_storage:
		bits.append(Loc.t("Stockage : +%d") % data.storage_for_level(next_level))
	if data.trains_units or data.provides_housing:
		bits.append(Loc.t("Logement : +%d") % data.housing_for_level(next_level))
	if data.trains_units and data.id != "thrall_arena" and next_level == 2:
		bits.append(Loc.t("Coût des unités : -50 %"))
	if data.is_defense and data.damage_for_level(next_level) > 0:
		bits.append(Loc.t("Dégâts : %d, Portée : %.0f") % [data.damage_for_level(next_level), data.range_for_level(next_level)])
	return Loc.t("Nv.%d : %s") % [next_level, " | ".join(bits)]


func _change_sacrifice_selection(unit_id: String, delta: int) -> void:
	var selected: int = clampi(int(_sacrifice_selection.get(unit_id, 0)) + delta, 0, int(ArmyManager.army.get(unit_id, 0)))
	if selected > 0:
		_sacrifice_selection[unit_id] = selected
	else:
		_sacrifice_selection.erase(unit_id)
	_refresh_building_panel()


## Un seul bilan pour toute la composition, avec un arrondi par ressource
## après addition des coûts de TOUS les types choisis.
func _build_sacrifice_total() -> void:
	for child in _sacrifice_footer.get_children():
		_sacrifice_footer.remove_child(child)
		child.queue_free()
	var selected_total: int = 0
	for count in _sacrifice_selection.values():
		selected_total += int(count)
	_sacrifice_title.text = Loc.t("Sacrifier : %d unités sélectionnées") % selected_total
	var total_title := Label.new()
	total_title.text = Loc.t("Ressources récupérées :")
	total_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_sacrifice_footer.add_child(total_title)
	var refund_row := HFlowContainer.new()
	refund_row.add_theme_constant_override("h_separation", 12)
	refund_row.add_theme_constant_override("v_separation", 5)
	_sacrifice_footer.add_child(refund_row)
	var refund: Dictionary = ArmyManager.sacrifice_batch_refund(_sacrifice_selection)
	for resource_id in refund:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 3)
		refund_row.add_child(pair)
		pair.add_child(make_resource_icon(String(resource_id), 18.0))
		var label := Label.new()
		label.text = "+%d" % int(refund[resource_id])
		label.tooltip_text = resource_display_name(String(resource_id))
		pair.add_child(label)
	if refund.is_empty():
		var empty := Label.new()
		empty.text = Loc.t("Aucune pour cette sélection")
		empty.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		refund_row.add_child(empty)
	var sacrifice_btn := Button.new()
	sacrifice_btn.text = Loc.t("Sacrifier")
	sacrifice_btn.disabled = selected_total <= 0
	sacrifice_btn.custom_minimum_size.y = 38
	sacrifice_btn.pressed.connect(func() -> void: sacrifice_requested.emit(_sacrifice_selection.duplicate()))
	_sacrifice_footer.add_child(sacrifice_btn)


## Un même sélecteur sert aux lots de production et au raffinage secondaire.
## Le champ accepte les chiffres tapés, recadre aussitôt au maximum courant
## et laisse temporairement vide le champ pendant un remplacement au clavier.
func _on_conversion_quantity_changed(produce: bool, raw: String) -> void:
	if _current_building == null or not is_instance_valid(_current_building):
		return
	if raw.is_empty():
		_refresh_building_panel()
		return
	var input: LineEdit = _produce_qty_label if produce else _craft_qty_label
	if not raw.is_valid_int():
		input.text = str(_produce_quantity if produce else _craft_quantity)
		return
	var maximum: int = _current_building.max_manual_batch() if produce else _current_building.max_craftable_secondary()
	var quantity: int = clampi(raw.to_int(), 1, maxi(1, maximum))
	if produce:
		_produce_quantity = quantity
	else:
		_craft_quantity = quantity
	_refresh_building_panel()


func _finish_conversion_quantity(produce: bool) -> void:
	var input: LineEdit = _produce_qty_label if produce else _craft_qty_label
	if input == null or _current_building == null:
		return
	if input.text.is_empty():
		input.text = str(_produce_quantity if produce else _craft_quantity)
	else:
		_on_conversion_quantity_changed(produce, input.text)


## Recette statique à côté du sélecteur de lot : les infobulles du bouton
## indiquent le total du lot, mais le joueur doit voir les intrants par
## unité avant même de choisir une quantité. Reconstruit seulement lorsque
## le bâtiment/sa recette change, jamais au rythme de la production.
func _show_conversion_recipe(container: VBoxContainer, output_id: String, inputs: Dictionary) -> void:
	var key: String = output_id + ":" + str(inputs)
	container.visible = true
	if String(container.get_meta("recipe_key", "")) == key:
		return
	container.set_meta("recipe_key", key)
	for child in container.get_children():
		child.queue_free()
	var result := HBoxContainer.new()
	result.add_theme_constant_override("separation", 4)
	container.add_child(result)
	var intro := Label.new()
	intro.text = Loc.t("Pour 1")
	intro.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	result.add_child(intro)
	result.add_child(make_resource_icon(output_id, 16.0))
	var output_name := Label.new()
	output_name.text = resource_display_name(output_id) + " :"
	output_name.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	result.add_child(output_name)
	var consumed := HBoxContainer.new()
	consumed.add_theme_constant_override("separation", 5)
	container.add_child(consumed)
	var consumed_title := Label.new()
	consumed_title.text = Loc.t("Consomme")
	consumed_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	consumed.add_child(consumed_title)
	var first := true
	for input_id in inputs:
		if not first:
			var plus := Label.new()
			plus.text = "+"
			consumed.add_child(plus)
		first = false
		consumed.add_child(make_resource_icon(String(input_id), 16.0))
		var amount := Label.new()
		var ratio: float = float(inputs[input_id])
		amount.text = (str(int(round(ratio))) if is_equal_approx(ratio, round(ratio)) else str(ratio).replace(".", ",")) + " " + resource_display_name(String(input_id))
		amount.add_theme_font_size_override("font_size", 12)
		consumed.add_child(amount)


func _conversion_amount_text(amount: float) -> String:
	if is_equal_approx(amount, round(amount)):
		return str(int(round(amount)))
	return ("%.1f" % (ceil(amount * 10.0) / 10.0)).replace(".", ",")


func _refresh_building_panel() -> void:
	if _current_building == null or not is_instance_valid(_current_building):
		close_building_panel()
		return
	var b: Building = _current_building
	var data: BuildingData = b.data
	_building_title.text = vampiric_title_bbcode("%s — Nv.%d" % [Loc.t(data.display_name), b.level])
	_building_desc.text = Loc.t(data.description)
	# Revenu sur la demande initiale ("les bâtiments constructibles qu'une
	# seule fois ne doivent pas avoir de bouton pour le supprimer") : un
	# bâtiment is_unique (Guilde, Arène des Thralls, Fosse aux Loups...) GARDE
	# son bouton "Supprimer" — le détruire libère déjà correctement son id de
	# built_unique_ids (voir empire_view._on_destroy_confirmed), le faisant
	# aussitôt réapparaître dans le tiroir Bâtiments pour le rebâtir ailleurs.
	# SEUL le Trône (is_town_hall) reste exclu, à la demande explicite : "le
	# trône ne doit pas pouvoir être supprimable" — perdre le seul point
	# d'ancrage de l'Empire n'a pas d'équivalent "on le rebâtit et voilà".
	_building_destroy_btn.visible = not data.is_town_hall
	if b.is_building:
		_building_stats.text = Loc.t("Construction en cours... (%d s restantes)") % int(ceil(b.time_left))
	else:
		var stat_bits: Array[String] = []
		if data.produces_resource != "":
			if data.manual_production:
				stat_bits.append(Loc.t("Production: %.0f/min (manuelle, voir ci-dessous)") % b.production_per_min())
			else:
				stat_bits.append(Loc.t("Production: %.0f/min") % b.production_per_min())
		if data.is_storage:
			stat_bits.append(Loc.t("Stockage: +%d") % b.storage_bonus())
		if data.trains_units or data.provides_housing:
			stat_bits.append(Loc.t("Logement: +%d") % b.housing_bonus())
		if data.is_defense and data.damage_for_level(b.level) > 0.0:
			# defense_damage() (voir Building) inclut déjà la contribution de
			# la garnison (demandé : "la puissance d'unité rendra le bâtiment
			# plus puissant") — jamais juste la base du niveau comme avant.
			# Masqué pour Mur d'Os (0 dégâts, jamais garni) : "Dégâts: 0"
			# n'apporterait rien, seul le PV (juste au-dessus) le concerne.
			stat_bits.append(Loc.t("Dégâts: %d, Portée: %.0f") % [int(round(b.defense_damage())), data.range_for_level(b.level)])
		_building_stats.text = Loc.t("PV: %d | %s") % [data.hp_for_level(b.level), " | ".join(stat_bits)]

	# Barre d'activité générique (voir Building.current_activity, même source
	# que la barre au-dessus du bâtiment dans l'Empire) — demandé ("une barre
	# de production dans la sidebar").
	var activity: Dictionary = b.current_activity(b._passive_cycle_time)
	if activity.is_empty():
		_activity_row.visible = false
	else:
		_activity_row.visible = true
		_activity_icon.texture = activity.get("texture")
		_activity_bar.value = clampf(float(activity.get("progress", 0.0)) * 100.0, 0.0, 100.0)
		# Message + couleur d'alerte quand la production est bloquée (demandé
		# — "si le max stockable est atteint, la production sera mise en
		# pause avec un message rouge") : couvre aussi bien un lot manuel en
		# cours qu'un producteur passif classique (Puits de Sang, Charnier
		# Ancestral...), qui n'a pas de ligne "Lancer" dédiée où l'afficher —
		# voir Building.production_stall_reason, même calcul qu'
		# ResourceManager._on_tick.
		var stall: String = b.production_stall_reason()
		if stall == "cap":
			_activity_label.text = Loc.t("En pause : stock de %s plein") % resource_display_name(data.produces_resource)
			_activity_label.add_theme_color_override("font_color", UiTheme.COL_ENEMY_OUTLINE)
		elif stall == "no_staff":
			# Voir BuildingData.requires_staff_to_produce — pas une ressource
			# manquante, resource_display_name n'aurait ici rien à afficher.
			_activity_label.text = Loc.t("En pause : aucun serviteur assigné")
			_activity_label.add_theme_color_override("font_color", UiTheme.COL_ENEMY_OUTLINE)
		elif stall != "":
			_activity_label.text = Loc.t("En pause : %s insuffisant") % resource_display_name(stall)
			_activity_label.add_theme_color_override("font_color", UiTheme.COL_ENEMY_OUTLINE)
		else:
			_activity_label.text = Loc.t(String(activity.get("label", "")))
			_activity_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)

	_rebuild_servant_slots(b, data)
	_refresh_storage_bonus_frame(b, data)

	if not b.is_building and b.can_craft_secondary():
		_show_conversion_recipe(_craft_recipe, data.secondary_produces_resource, {data.secondary_consumes_resource: data.secondary_consumes_ratio})
		var max_qty: int = b.max_craftable_secondary()
		_craft_quantity = clampi(_craft_quantity, 1, maxi(1, max_qty))
		_craft_icon.texture = resource_texture(data.secondary_produces_resource)
		if not (_craft_qty_label.has_focus() and _craft_qty_label.text.is_empty()):
			_craft_qty_label.text = str(_craft_quantity)
		_craft_minus_btn.disabled = _craft_quantity <= 1
		_craft_plus_btn.disabled = _craft_quantity >= max_qty
		_craft_max_btn.disabled = max_qty <= 0 or _craft_quantity >= max_qty
		var craft_cost: int = int(ceil(float(_craft_quantity) * data.secondary_consumes_ratio))
		_craft_btn.tooltip_text = Loc.t("Fabriquer %d %s (%d %s)") % [
			_craft_quantity, resource_display_name(data.secondary_produces_resource),
			craft_cost, resource_display_name(data.secondary_consumes_resource),
		]
		_craft_btn.text = Loc.t("Fabriquer ×%d") % _craft_quantity
		_craft_btn.disabled = max_qty <= 0 or _craft_qty_label.text.is_empty()
		_craft_row.visible = true
	else:
		_craft_recipe.visible = false
		_craft_row.visible = false

	if data.manual_production and not b.is_building:
		_produce_recipe.visible = not data.consumes_resources.is_empty()
		if _produce_recipe.visible:
			_show_conversion_recipe(_produce_recipe, data.produces_resource, data.consumes_resources)
		var max_produce: int = b.max_manual_batch()
		_produce_quantity = clampi(_produce_quantity, 1, maxi(1, max_produce))
		_produce_icon.texture = resource_texture(data.produces_resource)
		if not (_produce_qty_label.has_focus() and _produce_qty_label.text.is_empty()):
			_produce_qty_label.text = str(_produce_quantity)
		_produce_minus_btn.disabled = _produce_quantity <= 1
		_produce_plus_btn.disabled = _produce_quantity >= max_produce
		_produce_max_btn.disabled = max_produce <= 0 or _produce_quantity >= max_produce
		if not data.consumes_resources.is_empty():
			var cost_bits: Array[String] = []
			for input_id in data.consumes_resources:
				var ratio: float = float(data.consumes_resources[input_id])
				cost_bits.append("%d %s" % [int(ceil(float(_produce_quantity) * ratio)), resource_display_name(String(input_id))])
			_produce_btn.tooltip_text = Loc.t("Lancer %d %s (%s)") % [_produce_quantity, resource_display_name(data.produces_resource), ", ".join(cost_bits)]
		else:
			_produce_btn.tooltip_text = Loc.t("Lancer %d %s") % [_produce_quantity, resource_display_name(data.produces_resource)]
		_produce_btn.text = Loc.t("Lancer ×%d") % _produce_quantity
		_produce_btn.disabled = max_produce <= 0 or _produce_qty_label.text.is_empty()
		if b.production_batch_remaining > 0.0:
			var remaining: float = b.production_batch_remaining
			var total: float = maxf(b.production_batch_total, remaining)
			if b.production_batch_total > 0.0:
				_produce_status_label.text = Loc.t("Lot : %d/%d %s produits — %d restant(s)") % [int(floor(maxf(0.0, total - remaining))), int(round(total)), resource_display_name(data.produces_resource), int(ceil(remaining))]
				_produce_progress_bar.value = clampf((total - remaining) / total * 100.0, 0.0, 100.0)
				_produce_progress_bar.visible = true
			else:
				# Une ancienne sauvegarde ne contenait que le reliquat du lot.
				# Ne pas inventer sa taille initiale ni un faux pourcentage.
				_produce_status_label.text = Loc.t("Lot en cours : %d %s restant(s)") % [int(ceil(remaining)), resource_display_name(data.produces_resource)]
				_produce_progress_bar.visible = false
			_produce_status_label.visible = true
			var pending_bits: Array[String] = []
			for input_id in data.consumes_resources:
				pending_bits.append("%s %s" % [_conversion_amount_text(remaining * float(data.consumes_resources[input_id])), resource_display_name(String(input_id))])
			_produce_pending_label.text = Loc.t("Encore à transformer : %s") % ", ".join(pending_bits)
			_produce_pending_label.visible = not pending_bits.is_empty()
			# La progression reste visible si le lot est bloqué ; la cause est
			# affichée séparément pour ne jamais masquer le compte restant.
			var stall: String = b.production_stall_reason()
			if stall == "cap":
				_produce_pause_label.text = Loc.t("En pause : stock de %s plein") % resource_display_name(data.produces_resource)
			elif stall != "":
				_produce_pause_label.text = Loc.t("En pause : %s insuffisant") % resource_display_name(stall)
			else:
				_produce_pause_label.text = ""
			_produce_pause_label.visible = stall != ""
		else:
			_produce_status_label.visible = false
			_produce_progress_bar.visible = false
			_produce_pending_label.visible = false
			_produce_pause_label.visible = false
		_produce_row.visible = true
	else:
		_produce_recipe.visible = false
		_produce_row.visible = false
		_produce_status_label.visible = false
		_produce_progress_bar.visible = false
		_produce_pending_label.visible = false
		_produce_pause_label.visible = false

	var next_level: int = b.level + 1
	var required_tech_id: String = data.required_tech_for_level(next_level) if next_level <= data.max_level() else ""
	var required_age: int = data.required_age_for_level(next_level) if next_level <= data.max_level() else -1
	for c in _building_upgrade_cost_row.get_children():
		c.queue_free()
	# Voir _building_upgrade_unlock_label ci-dessus et _upgrade_benefit_text :
	# affiché dès qu'un prochain niveau existe, que ce niveau soit déjà
	# atteignable ou encore verrouillé par une technologie/ère manquante (les
	# deux méritent l'info).
	if next_level <= data.max_level():
		var benefit_text: String = _upgrade_benefit_text(data, next_level)
		_building_upgrade_unlock_label.text = benefit_text
		_building_upgrade_unlock_label.visible = benefit_text != ""
	else:
		_building_upgrade_unlock_label.visible = false
	if b.can_upgrade():
		var cost: Dictionary = b.upgrade_cost()
		_building_upgrade_card.visible = true
		_building_upgrade_title.text = Loc.t("Amélioration disponible — Nv.%d") % (b.level + 1)
		# Une icône + un montant par ressource du coût RÉEL (bug corrigé,
		# signalé : "les niveaux supérieurs... ne nécessitent '0'
		# ressources" — l'ancien texte n'affichait QUE Sang/Os quel que soit
		# le contenu réel de level_costs, correct pour la plupart des
		# bâtiments mais faux pour un bâtiment de production comme la
		# Scierie/l'Aciérie/la Briqueterie, coûtant en Bois/Pierre/Fer/
		# Charbon — voir leurs .tres). can_upgrade()/ResourceManager.
		# can_afford utilisaient déjà le bon coût : seul l'AFFICHAGE
		# mentait. Chaque montant se colore en rouge s'il manque À LUI SEUL
		# (voir make_cost_icon_pair), comme les rangées juste au-dessus.
		for res_id in cost:
			_building_upgrade_cost_row.add_child(make_cost_icon_pair(String(res_id), float(cost[res_id])))
		# Bug corrigé (signalé : "ne peut pas passer niveau 3 alors que l'Age
		# nécessaire a bien été passé") : le bouton restait ici entièrement
		# INVISIBLE (pas seulement grisé) dès que le coût n'était pas encore
		# affordable, sans le moindre message — rien ne distinguait alors ce
		# cas d'un blocage par ère/technologie manquante (voir les branches
		# ci-dessous), qui elles affichent un message explicite. Le bouton
		# reste maintenant TOUJOURS visible dès que can_upgrade() l'autorise,
		# simplement désactivé (grisé, comportement Button standard) tant que
		# le coût affiché n'est pas encore couvert.
		_building_upgrade_btn.visible = not b.is_building
		_building_upgrade_btn.disabled = not ResourceManager.can_afford(cost)
		_building_upgrade_lock_label.visible = false
	elif not b.is_building and b.level < data.max_level() and required_tech_id != "" and not TechManager.is_researched(required_tech_id):
		# Voir BuildingData.level_required_tech/Building.can_upgrade : le seul
		# blocage est une technologie manquante (jamais les ressources, qui
		# restent couvertes par le bouton grisé habituel) — un message rouge
		# dédié plutôt qu'un bouton qui disparaît sans explication (signalé).
		_building_upgrade_card.visible = true
		_building_upgrade_title.text = Loc.t("Amélioration Nv.%d") % next_level
		_building_upgrade_btn.visible = false
		var required_tech_data: TechData = GameData.get_tech(required_tech_id)
		var required_tech_name: String = Loc.t(required_tech_data.display_name) if required_tech_data != null else required_tech_id
		_building_upgrade_lock_label.text = Loc.t("Verrouillée — recherchez « %s ».") % required_tech_name
		_building_upgrade_lock_label.visible = true
	elif not b.is_building and b.level < data.max_level() and required_age >= 0 and TechManager.current_age_index() < required_age:
		# Voir BuildingData.level_required_age/Building.can_upgrade : même
		# principe que le blocage par technologie ci-dessus, mais nommant
		# l'ÈRE manquante (plusieurs technologies alternatives peuvent
		# chacune y faire progresser, voir TechManager.AGE_TRIGGER_TECHS —
		# aucune n'est LA condition à nommer individuellement ici).
		_building_upgrade_card.visible = true
		_building_upgrade_title.text = Loc.t("Amélioration Nv.%d") % next_level
		_building_upgrade_btn.visible = false
		_building_upgrade_lock_label.text = Loc.t("Verrouillée — atteignez l'« %s ».") % Loc.t(String(TechManager.AGE_NAMES[required_age]))
		_building_upgrade_lock_label.visible = true
	else:
		_building_upgrade_card.visible = false
		_building_upgrade_btn.visible = false
		_building_upgrade_lock_label.visible = false

	# Harmonisation demandée ("l'affichage de l'évolution des thralls
	# tranche trop avec le reste des bâtiments") : une SEULE liste de cartes
	# "Production", qu'il s'agisse d'entraîner une unité (avec sa file
	# chronométrée juste en dessous, voir _queue_rows) ou de faire évoluer un
	# serviteur (délai propre, voir _build_evolution_recipe_row/Building.
	# evolve_servant, bouton directement sur la carte). Montre aussi les
	# unités PAS ENCORE débloquées de ce bâtiment (voir GameData.
	# locked_units_for_building, demandé : "les conditions pour débloquer la
	# production... si il y en a"), grisées avec leur condition à la place
	# du coût.
	#
	# Bug corrigé (signalé à l'origine : "j'ai fait évoluer le bâtiment, ce
	# qui a fait disparaître les unités en production") : cette section
	# restait masquée pour TOUTE amélioration (pas seulement la toute
	# première construction) — la file continuait pourtant bel et bien
	# d'avancer en coulisses (voir Building._tick_train_queue/_process,
	# jamais conditionné à is_building), l'unité en cours semblait donc
	# s'être volatilisée puisque plus rien ne l'affichait avant son
	# achèvement silencieux. Affichée depuis lors quel que soit l'état de
	# construction — MAIS demande ultérieure ("retire simplement la partie
	# Production durant la construction du bâtiment") : masquée à nouveau
	# pour le tout PREMIER chantier d'un bâtiment neuf (`is_building and
	# level <= 1`, même distinction que Building.can_queue_train/
	# _output_level) — rien n'a jamais pu y être mis en file avant que ce
	# premier chantier ne s'achève (voir ce même correctif), donc rien à
	# perdre à la masquer ; une AMÉLIORATION d'un bâtiment déjà achevé, elle,
	# reste affichée pour ne pas répéter le bug d'origine.
	# data.evolution_affinity (voir Building.staff_multiplier/TechManager.
	# evolution_bonus_multiplier) est partagé par 13 bâtiments pour le bonus
	# technologique — bien plus large que les bâtiments qui doivent proposer
	# le GESTE d'évolution lui-même (signalé : la carte "Thrall Ascendant"
	# apparaissait dans la sidebar de tout bâtiment "war"/"growth", ex. la
	# Crypte des Thralls, pas seulement l'Arène des Thralls qui en est
	# l'unique responsable, voir data.evolution_tier2_unit ci-dessous, réservé
	# à elle seule). On utilise donc evolution_tier2_unit, jamais
	# evolution_affinity, pour décider d'afficher ce geste.
	var can_show_production: bool = not (b.is_building and b.level <= 1)
	if can_show_production and (data.trains_units or data.evolution_tier2_unit != "" or not data.brewable_bloods.is_empty()):
		# Les montants bruts changent à chaque tic de production. Leur inclusion
		# détruisait les boutons sous la souris toutes les secondes. Seuls les
		# changements d'accessibilité et de couleur des coûts reconstruisent
		# désormais les cartes.
		var train_sig := _train_cards_signature(b, data)
		if train_sig != _train_list_signature or _train_list_building != b:
			_train_list_signature = train_sig
			_train_list_building = b
			for c in _train_list.get_children():
				c.queue_free()
			for unit_data: UnitData in GameData.trainable_units(throne_level, data.id):
				_train_list.add_child(_build_trainable_recipe_row(unit_data, ""))
			for pair: Array in GameData.locked_units_for_building(data.id, throne_level):
				_train_list.add_child(_build_trainable_recipe_row(pair[0], String(pair[1])))
			if data.evolution_tier2_unit != "":
				_train_list.add_child(_build_evolution_recipe_row(b, data, data.evolution_affinity, false))
				# Demandé : plutôt qu'un message sur cette carte expliquant
				# qu'elle se débloque à tel niveau, elle reste entièrement
				# masquée tant que ce niveau n'est pas atteint — cette info
				# vit maintenant sur la carte d'amélioration elle-même (voir
				# _building_upgrade_unlock_label).
				if b.level >= data.evolution_tier2_min_level:
					_train_list.add_child(_build_evolution_recipe_row(b, data, data.evolution_affinity, true))
			# Rituels de l'Autel du Sang (voir BuildingData.brewable_bloods/
			# Building.BLOOD_RECIPES) : une carte par Sang préparable, dans
			# l'ordre déclaré (du plus commun au plus redoutable).
			for blood_id: String in data.brewable_bloods:
				_train_list.add_child(_build_brew_recipe_row(b, blood_id))
		_train_title.visible = true
		_train_list.visible = true
		# Une file chronométrée (4 cases, voir _queue_rows/ArmyManager.
		# MAX_QUEUE) n'a de sens QUE pour l'entraînement — ni une évolution
		# (instantanée à lancer, voir _build_evolution_recipe_row) ni un
		# rituel de l'Autel (demandé : "une limitation à un rituel à la fois",
		# sa progression s'affiche uniquement via la barre d'activité
		# générique en haut du panneau, voir current_activity) n'en affichent.
		_queue_rows.visible = data.trains_units
		if data.trains_units:
			_refresh_training_queue()
	else:
		_train_list_signature = ""
		_train_list_building = null
		for c in _train_list.get_children():
			c.queue_free()
		_train_title.visible = false
		_train_list.visible = false
		_queue_rows.visible = false


	if data.is_sacrificial and not b.is_building:
		# Comme la composition d'assaut : un compteur par type, +/- iconiques,
		# puis un bilan et un unique bouton de validation pour tout le lot.
		# La signature inclut le choix pour ne reconstruire qu'après un clic
		# ou un changement d'effectif, jamais à chaque tick d'entraînement.
		var sac_sig := ""
		for unit_id in ArmyManager.army.keys():
			var available: int = int(ArmyManager.army[unit_id])
			var selected: int = mini(int(_sacrifice_selection.get(unit_id, 0)), available)
			if selected > 0:
				_sacrifice_selection[unit_id] = selected
			else:
				_sacrifice_selection.erase(unit_id)
			sac_sig += "%s:%d:%d;" % [String(unit_id), available, selected]
		for unit_id in _sacrifice_selection.keys():
			if not ArmyManager.army.has(unit_id):
				_sacrifice_selection.erase(unit_id)
		if sac_sig != _sacrifice_signature or _sacrifice_building != b:
			_sacrifice_signature = sac_sig
			_sacrifice_building = b
			for c in _sacrifice_list.get_children():
				c.queue_free()
			var any_owned := false
			for unit_id in ArmyManager.army.keys():
				var count: int = int(ArmyManager.army[unit_id])
				if count <= 0:
					continue
				any_owned = true
				var unit_data: UnitData = GameData.get_unit(String(unit_id))
				var selected: int = int(_sacrifice_selection.get(unit_id, 0))
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 6)
				_sacrifice_list.add_child(row)
				if unit_data != null:
					row.add_child(make_unit_portrait(unit_data, 32.0, UiTheme.COL_GOLD, true))
				var name_label := Label.new()
				name_label.text = Loc.t(unit_data.display_name) if unit_data != null else String(unit_id)
				name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(name_label)
				var count_label := Label.new()
				count_label.text = "%d/%d" % [selected, count]
				count_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
				row.add_child(count_label)
				if selected > 0:
					var minus_btn := Button.new()
					set_button_icon(minus_btn, ICON_MINUS, 22.0)
					minus_btn.custom_minimum_size = Vector2(28, 28)
					minus_btn.pressed.connect(_change_sacrifice_selection.bind(String(unit_id), -1))
					row.add_child(minus_btn)
				if selected < count:
					var plus_btn := Button.new()
					set_button_icon(plus_btn, ICON_PLUS, 22.0)
					plus_btn.custom_minimum_size = Vector2(28, 28)
					plus_btn.pressed.connect(_change_sacrifice_selection.bind(String(unit_id), 1))
					row.add_child(plus_btn)
			if not any_owned:
				var empty_label := Label.new()
				empty_label.text = Loc.t("Aucune unité à sacrifier.")
				empty_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
				_sacrifice_list.add_child(empty_label)
			_build_sacrifice_total()
		_sacrifice_title.visible = true
		_sacrifice_list.visible = true
		_sacrifice_footer.visible = true
	else:
		_sacrifice_signature = ""
		_sacrifice_building = null
		for c in _sacrifice_list.get_children():
			c.queue_free()
		_sacrifice_title.visible = false
		_sacrifice_list.visible = false
		_sacrifice_footer.visible = false


	if data.is_guild and not b.is_building:
		# Reconstruit seulement si le tableau de contrats a changé depuis la
		# dernière fois (voir _guild_board_signature/_sacrifice_signature
		# pour le même principe) — bug signalé : le bouton "Lire" restait
		# impossible à cliquer, détruit et recréé à chaque frame tant qu'une
		# exhumation tournait n'importe où dans l'Empire.
		var board_sig := ""
		for id in GuildManager.board_ids:
			board_sig += String(id) + "|"
		if board_sig != _guild_board_signature or _guild_board_building != b:
			_guild_board_signature = board_sig
			_guild_board_building = b
			for c in _guild_board_list.get_children():
				c.queue_free()
			_rebuild_guild_board()
		_guild_board_title.visible = true
		_guild_next_label.visible = true
		_guild_next_label.text = _guild_next_quest_text()
		_guild_board_list.visible = true
	else:
		_guild_board_signature = ""
		_guild_board_building = null
		for c in _guild_board_list.get_children():
			c.queue_free()
		_guild_board_title.visible = false
		_guild_next_label.visible = false
		_guild_board_list.visible = false

	# Toujours en dernier : une fois la visibilité de CHAQUE bloc à jour
	# (serviteurs, évolution, amélioration, entraînement, sacrifice), ne
	# laisse plus qu'un séparateur entre deux blocs eux-mêmes visibles (voir
	# Hud.collapse_separators — bug signalé : un bâtiment sans rien de tout
	# ça, ex. le Trône, empilait sinon 4 séparateurs à la suite).
	collapse_separators(_building_content_box)


## "Nouveau contrat dans : 3 min 12 s" — délai réel avant le prochain ajout
## automatique au tableau (voir GuildManager.seconds_until_next_quest, délai
## raccourci de 10 % par âge dès l'Âge de l'Outil).
func _guild_next_quest_text() -> String:
	var secs: int = int(ceil(GuildManager.seconds_until_next_quest()))
	var m: int = secs / 60
	var s: int = secs % 60
	return Loc.t("Nouveau contrat dans : %d min %02d s") % [m, s]


## Décrit la condition de validation d'un contrat (voir GuildQuestData.
## objective_type/GuildManager.can_validate) avec la progression ACTUELLE du
## joueur ("40/100 Sang", "0/1 Thrall"...) — affiché aussi bien sur le
## tableau (avant acceptation, `gid` vide : juste informatif) que sur un
## contrat actif du Journal (`gid` renseigné : ajoute le décompte "time" et
## une coche une fois la condition remplie).
func _guild_objective_text(def: GuildQuestData, gid: String = "") -> String:
	if not def.requirements.is_empty():
		var lines: Array[String] = []
		for req in def.requirements:
			var kind: String = String(req.get("type", ""))
			var target: String = String(req.get("id", ""))
			var needed: int = int(req.get("amount", 1))
			var have: int = mini(int(GuildManager.requirement_progress(gid, req)), needed)
			var label: String = ""
			match kind:
				"resource": label = resource_display_name(target)
				"unit":
					var unit_data: UnitData = GameData.get_unit(target)
					label = Loc.t(unit_data.display_name) if unit_data != null else target
				"time": label = "secondes écoulées"
				"tech":
					var tech_data: TechData = GameData.get_tech(target)
					label = "Recherche : %s" % (Loc.t(tech_data.display_name) if tech_data != null else target)
				"victory":
					label = "victoire(s) contre %s (camp Nv.%d+)" % [String(req.get("race", "")), int(req.get("min_level", 1))]
					if req.has("max_losses"):
						label += ", %d perte(s) max" % int(req["max_losses"])
					if bool(req.get("commanded", false)):
						label += ", sous votre commandement"
			lines.append("%s%d/%d %s" % ["✓ " if have >= needed else "• ", have, needed, label])
		return "\n".join(lines)
	var met: bool = gid != "" and GuildManager.can_validate(gid)
	var prefix: String = "✓ " if met else ""
	match def.objective_type:
		"resource":
			var have: int = int(ResourceManager.get_amount(def.objective_id))
			return "%sObjectif : %d/%d %s" % [prefix, mini(have, int(def.objective_amount)), int(def.objective_amount), resource_display_name(def.objective_id)]
		"unit":
			var unit_data: UnitData = GameData.get_unit(def.objective_id)
			var unit_name: String = Loc.t(unit_data.display_name) if unit_data != null else def.objective_id
			var have_u: int = int(ArmyManager.army.get(def.objective_id, 0))
			return "%sObjectif : %d/%d %s" % [prefix, mini(have_u, int(def.objective_amount)), int(def.objective_amount), unit_name]
		"time":
			var elapsed: int = int(GuildManager.elapsed_for(gid)) if gid != "" else 0
			return "%sObjectif : %d/%ds écoulées" % [prefix, mini(elapsed, int(def.objective_amount)), int(def.objective_amount)]
		"tech":
			var tech_data: TechData = GameData.get_tech(def.objective_id)
			var tech_name: String = Loc.t(tech_data.display_name) if tech_data != null else def.objective_id
			return "%sObjectif : technologie « %s » recherchée" % [prefix, tech_name]
	return ""


## Libellé du bouton de validation, adapté à ce que le contrat réclame
## réellement ("Donner 100 Sang", "Donner 1 Thrall") plutôt qu'un "Valider"
## générique — demande explicite, pour que l'action du bouton soit lisible
## sans avoir à relire la ligne d'objectif au-dessus. Les objectifs qui ne
## se "donnent" pas (temps écoulé, technologie déjà acquise) gardent
## "Valider", rien à livrer physiquement dans ces cas.
## "2 Technologie + 40 Bois" — détail brut de la récompense d'un contrat,
## partagé entre le libellé du choix de dialogue (_guild_reward_text) et la
## bannière de complétion (voir "collect_guild_reward" ci-dessous).
func _guild_reward_amount_text(def: GuildQuestData) -> String:
	var parts: Array[String] = []
	parts.append("%d %s" % [def.reward_tech_points, resource_display_name("tech_point")])
	if def.reward_resource != "":
		parts.append("%d %s" % [int(def.reward_resource_amount), resource_display_name(def.reward_resource)])
	return " + ".join(parts)


## Libellé du choix de dialogue qui collecte réellement la récompense (voir
## effet "collect_guild_reward") — "Récupérer : 2 Technologie + 40 Bois".
func _guild_reward_text(def: GuildQuestData) -> String:
	return Loc.t("Récupérer : %s") % _guild_reward_amount_text(def)


func _guild_validate_button_text(def: GuildQuestData) -> String:
	if not def.requirements.is_empty():
		for req in def.requirements:
			if String(req.get("type", "")) in ["resource", "unit"]:
				return Loc.t("Remettre le lot et valider")
		return Loc.t("Valider")
	match def.objective_type:
		"resource":
			return Loc.t("Donner %d %s") % [int(def.objective_amount), resource_display_name(def.objective_id)]
		"unit":
			var unit_data: UnitData = GameData.get_unit(def.objective_id)
			var unit_name: String = Loc.t(unit_data.display_name) if unit_data != null else def.objective_id
			return Loc.t("Donner %d %s") % [int(def.objective_amount), unit_name]
	return Loc.t("Valider")


## Une ligne par contrat proposé (voir GuildManager.board_ids) : portrait du
## PNJ déposant, titre, résumé court, condition de validation, bouton "Lire"
## qui lance son arbre de dialogue complet (voir DialogueDatabase) — le
## choix final Accepter/Refuser y est géré comme un effet générique (voir
## Hud._apply_effect, "accept_guild_quest"), pas ici.
func _rebuild_guild_board() -> void:
	for id in GuildManager.board_ids:
		var def: GuildQuestData = GameData.get_guild_quest(String(id))
		if def == null:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_guild_board_list.add_child(row)

		var portrait_frame := PanelContainer.new()
		portrait_frame.add_theme_stylebox_override("panel", UiTheme.portrait_frame_stylebox())
		portrait_frame.custom_minimum_size = Vector2(56, 56)
		portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(portrait_frame)
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(56, 56)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		if def.npc_portrait != "" and ResourceLoader.exists(def.npc_portrait):
			portrait.texture = load(def.npc_portrait)
		portrait_frame.add_child(portrait)

		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(vbox)
		var title_lbl := Label.new()
		title_lbl.text = Loc.t(def.title)
		title_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
		title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		vbox.add_child(title_lbl)
		var npc_lbl := Label.new()
		npc_lbl.text = Loc.t(def.npc_name)
		npc_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		npc_lbl.add_theme_font_size_override("font_size", 11)
		vbox.add_child(npc_lbl)
		var summary_lbl := Label.new()
		summary_lbl.text = Loc.t(def.summary)
		summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		vbox.add_child(summary_lbl)
		var objective_lbl := Label.new()
		objective_lbl.text = Loc.t(_guild_objective_text(def))
		objective_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		objective_lbl.add_theme_font_size_override("font_size", 11)
		objective_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		vbox.add_child(objective_lbl)
		var read_btn := Button.new()
		read_btn.text = Loc.t("Lire")
		read_btn.pressed.connect(func() -> void:
			close_building_panel()
			start_dialogue(def.dialogue_id, def.id)
		)
		vbox.add_child(read_btn)

	if GuildManager.board_ids.is_empty():
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucun contrat pour l'instant. Revenez plus tard.")
		empty_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		_guild_board_list.add_child(empty_label)


## Voir GuildManager.board_changed (renouvellement périodique, acceptation) —
## garde le panneau à jour s'il reste ouvert sur la Guilde pendant que le
## tableau change.
func _on_guild_board_changed() -> void:
	if _current_building != null and is_instance_valid(_current_building) and _current_building.data.is_guild and _building_panel.visible:
		_refresh_building_panel()


## Une rangée par emplacement de file — seule la première avance réellement
## (ArmyManager ne fait progresser que queue[0] : la production se fait bien
## une à la fois), les suivantes restent affichées à 0% en attendant leur tour.
##
## N'EST PAS un simple "tout détruire puis tout reconstruire" malgré l'appel
## à chaque frame (ArmyManager.training_changed est émis à chaque frame tant
## qu'une exhumation est en cours, voir ArmyManager._process) : bug corrigé
## ici — reconstruire les boutons "+" à CHAQUE frame les remplaçait sans
## cesse par de nouvelles instances, et un vrai clic souris (appui puis
## relâchement sur deux frames distinctes, contrairement à un
## `pressed.emit()` simulé) tombait alors souvent à cheval entre l'ancien
## bouton (qui reçoit l'appui) et son remplaçant tout juste recréé (qui
## reçoit le relâchement) — Godot n'émet "pressed" que si LE MÊME bouton
## reçoit les deux, donc le clic ne déclenchait jamais rien : les cases "+"
## semblaient non cliquables tant qu'une exhumation restait active (donc
## que ce signal n'arrêtait pas de retomber). Désormais, la structure
## (_queue_rows_signature/_queue_rows_building) n'est reconstruite que
## lorsqu'elle change réellement (une entrée rejoint/quitte la file, ou le
## panneau change de bâtiment) ; sinon seules les VALEURS (barre de
## progression, temps restant, état désactivé) sont mises à jour en place
## sur les mêmes instances.
## time_left (voir Building.train_queue/_tick_train_queue) est exprimé en "secondes de
## travail à vitesse de base" — décrémenté de delta×multiplicateur, PAS de
## delta seul. L'afficher tel quel mentirait dès que le multiplicateur
## n'est plus 1.0 : avec 4 serviteurs (+100% rendement, multiplicateur 2.0),
## time_left=15 à l'instant du calcul se videra en 7,5 VRAIES secondes, pas
## 15 — bug signalé : l'affichage restait bloqué sur le temps de base et ne
## reflétait jamais le nombre de serviteurs actuellement assignés. Convertit
## ici en "vraies secondes restantes" via le multiplicateur ACTUEL du
## bâtiment d'origine de cette entrée (voir queue_train), recalculé à
## chaque rappel — donc mis à jour tout de suite si on ajoute/retire un
## serviteur en cours de route.
func _train_cards_signature(b: Building, data: BuildingData) -> String:
	var parts: Array[String] = [str(b.level), str(throne_level), str(b.train_queue.size())]
	for unit_data: UnitData in GameData.trainable_units(throne_level, data.id):
		var cost: Dictionary = b.train_cost(unit_data)
		parts.append(unit_data.id + ":" + str(cost))
		for resource_id in cost:
			parts.append(str(ResourceManager.get_amount(String(resource_id)) >= float(cost[resource_id])))
	if data.evolution_tier2_unit != "":
		parts.append(str(b.can_evolve_servant(data.evolution_affinity)))
		if b.level >= data.evolution_tier2_min_level:
			parts.append(str(b.can_ascend_servant()))
	for blood_id: String in data.brewable_bloods:
		parts.append(str(b.can_brew_blood(blood_id)))
	return "|".join(parts)


func _effective_seconds_left(q: Dictionary, source_building: Building) -> float:
	var time_left: float = maxf(0.0, float(q.get("time_left", 0.0)))
	var mult: float = 1.0
	if source_building != null and is_instance_valid(source_building):
		mult = source_building.staff_multiplier()
	return time_left / mult if mult > 0.0 else time_left


## Une carte par unité entraînable ICI (voir GameData.trainable_units/
## locked_units_for_building) — portrait, nom, et coût OU raison de
## verrouillage à sa place (jamais les deux à la fois : inutile d'afficher
## un coût pour quelque chose qu'on ne peut de toute façon pas encore
## produire). Purement informative comme avant l'harmonisation : la file
## chronométrée plus bas (_queue_rows) reste le seul endroit où lancer
## réellement une exhumation.
func _build_trainable_recipe_row(unit_data: UnitData, locked_reason: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var icon_box := Control.new()
	icon_box.custom_minimum_size = Vector2(40, 40)
	add_centered_unit_portrait(icon_box, unit_data, 36.0, UiTheme.COL_GOLD, true)
	if locked_reason != "":
		icon_box.modulate = Color(1, 1, 1, 0.4)
	row.add_child(icon_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var name_label := Label.new()
	name_label.text = Loc.t(unit_data.display_name)
	name_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DISABLED if locked_reason != "" else UiTheme.COL_TEXT)
	col.add_child(name_label)
	if locked_reason != "":
		var lock_label := Label.new()
		lock_label.text = locked_reason
		lock_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		lock_label.add_theme_font_size_override("font_size", 11)
		lock_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		col.add_child(lock_label)
	else:
		col.add_child(build_icon_cost_row(_current_building.train_cost(unit_data), 14.0, 8))
	return row


## Une carte par palier d'évolution (voir BuildingData.evolution_affinity/
## evolution_tier2_unit) — même langage visuel que _build_trainable_recipe_row
## ci-dessus (portrait, nom, coût), mais avec son bouton d'action DIRECTEMENT
## dessus. Le geste lui-même (voir Building.evolve_servant/ascend_servant)
## prélève son coût tout de suite puis place le résultat dans LA MÊME file
## d'entraînement que ce bâtiment (voir train_queue/_queue_rows, demandé :
## un délai "comme la production d'unités") — visible et annulable comme
## n'importe quelle exhumation, ce bouton ne fait donc que la LANCER, jamais
## octroyer l'unité lui-même. Toujours désactivé plutôt que masqué quand la
## condition n'est pas remplie, avec une info-bulle qui en donne la raison —
## même principe que le reste de ce panneau (voir l'amélioration de
## bâtiment plus haut).
func _build_evolution_recipe_row(b: Building, data: BuildingData, affinity: String, tier2: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var icon_box := Control.new()
	icon_box.custom_minimum_size = Vector2(40, 40)
	var blood_id: String = String(Building.EVOLUTION_BLOOD.get(affinity, ""))
	var blood_name: String = Loc.t("Sang d'Orc") if affinity == "war" else Loc.t("Sang d'Elfe")
	var base_unit: UnitData = GameData.get_unit("thrall")
	var result_name: String
	var source_name: String
	var cost: int
	var can_do: bool
	var tooltip: String
	var result_unit: UnitData
	if tier2:
		result_unit = GameData.get_unit(data.evolution_tier2_unit)
		add_centered_unit_portrait(icon_box, result_unit, 36.0, UiTheme.COL_GOLD, true)
		result_name = Loc.t(result_unit.display_name) if result_unit != null else data.evolution_tier2_unit
		source_name = Loc.t("Thrall Ascendant")
		cost = Building.ASCEND_BLOOD_COST
		can_do = b.can_ascend_servant()
		if can_do:
			tooltip = ""
		elif b.is_building and b.level <= 1:
			tooltip = Loc.t("Construction du bâtiment pas encore achevée.")
		# Pas de branche "Nécessite le niveau X" ici : cette carte n'est plus
		# jamais construite du tout tant que ce niveau n'est pas atteint (voir
		# _refresh_building_panel, demandé), ce cas ne peut donc plus survenir.
		elif b.train_queue.size() >= ArmyManager.MAX_QUEUE:
			tooltip = Loc.t("File d'entraînement pleine.")
		elif int(ArmyManager.army.get(Building.ASCENDANT_UNIT_ID, 0)) <= 0:
			tooltip = Loc.t("Vous n'avez aucun Thrall Ascendant disponible.")
		else:
			tooltip = Loc.t("%s insuffisant (x%d).") % [blood_name, cost]
	else:
		result_unit = GameData.get_unit(Building.ASCENDANT_UNIT_ID)
		add_centered_unit_portrait(icon_box, result_unit, 36.0, UiTheme.COL_GOLD, true)
		result_name = Loc.t("Thrall Ascendant")
		source_name = Loc.t(base_unit.display_name) if base_unit != null else "Thrall"
		cost = 1
		can_do = b.can_evolve_servant(affinity)
		if can_do:
			tooltip = ""
		elif b.is_building and b.level <= 1:
			tooltip = Loc.t("Construction du bâtiment pas encore achevée.")
		elif b.train_queue.size() >= ArmyManager.MAX_QUEUE:
			tooltip = Loc.t("File d'entraînement pleine.")
		elif int(ArmyManager.army.get("thrall", 0)) <= 0:
			tooltip = Loc.t("Vous n'avez aucun Thrall disponible.")
		else:
			tooltip = Loc.t("%s insuffisant.") % blood_name
	if not can_do:
		icon_box.modulate = Color(1, 1, 1, 0.7)
	row.add_child(icon_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var name_label := Label.new()
	name_label.text = result_name
	col.add_child(name_label)
	var desc_label := Label.new()
	# Durée affichée (voir result_unit.train_seconds, la même valeur que
	# Building.evolve_servant/ascend_servant place dans train_queue) : demandé
	# "un délai comme la production d'unités", le joueur doit donc savoir à
	# quoi s'attendre AVANT de lancer le geste, pas seulement une fois la case
	# apparue dans la file (voir _build_queue_slot_row).
	var seconds: int = int(round(result_unit.train_seconds)) if result_unit != null else 0
	desc_label.text = Loc.t("Consomme 1 %s disponible (%ds)") % [source_name, seconds]
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	desc_label.add_theme_font_size_override("font_size", 11)
	desc_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	col.add_child(desc_label)
	if blood_id != "":
		col.add_child(build_icon_cost_row({blood_id: cost}, 14.0, 8))
	var action_btn := Button.new()
	action_btn.text = Loc.t("Élever") if tier2 else Loc.t("Évoluer")
	action_btn.disabled = not can_do
	action_btn.tooltip_text = tooltip
	action_btn.pressed.connect(func() -> void:
		if tier2:
			servant_ascend_requested.emit(b)
		else:
			servant_evolve_requested.emit(b, affinity)
	)
	row.add_child(action_btn)
	return row


## Une carte par Sang préparable à l'Autel du Sang (voir BuildingData.
## brewable_bloods/Building.BLOOD_RECIPES/brew_blood) — même langage visuel
## que les deux cartes ci-dessus : icône, coût, bouton d'action direct qui ne
## fait que LANCER le rituel dans train_queue (voir _build_evolution_recipe_
## row, même principe, jamais d'octroi instantané). Toujours désactivée
## plutôt que masquée quand la condition n'est pas remplie, avec une
## info-bulle qui en donne la raison.
func _build_brew_recipe_row(b: Building, blood_id: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var icon_box := Control.new()
	icon_box.custom_minimum_size = Vector2(40, 40)
	icon_box.add_child(make_resource_icon(blood_id, 36.0))
	var recipe: Dictionary = Building.BLOOD_RECIPES.get(blood_id, {})
	var cost: Dictionary = recipe.get("cost", {})
	var seconds: int = int(round(float(recipe.get("seconds", 0.0))))
	var sac_unit: String = String(recipe.get("sacrifice_unit", ""))
	var can_do: bool = b.can_brew_blood(blood_id)
	var tooltip: String
	if can_do:
		tooltip = ""
	elif b.is_building and b.level <= 1:
		tooltip = Loc.t("Construction du bâtiment pas encore achevée.")
	elif not b.train_queue.is_empty():
		tooltip = Loc.t("Un rituel est déjà en cours.")
	elif sac_unit != "" and int(ArmyManager.army.get(sac_unit, 0)) <= 0:
		var sac_unit_data: UnitData = GameData.get_unit(sac_unit)
		tooltip = Loc.t("Vous n'avez aucun %s disponible à sacrifier.") % (Loc.t(sac_unit_data.display_name) if sac_unit_data != null else sac_unit)
	else:
		tooltip = Loc.t("Ressources insuffisantes.")
	if not can_do:
		icon_box.modulate = Color(1, 1, 1, 0.7)
	row.add_child(icon_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var name_label := Label.new()
	name_label.text = resource_display_name(blood_id)
	col.add_child(name_label)
	var desc_label := Label.new()
	if sac_unit != "":
		var sac_unit_data2: UnitData = GameData.get_unit(sac_unit)
		var sac_name: String = Loc.t(sac_unit_data2.display_name) if sac_unit_data2 != null else sac_unit
		desc_label.text = Loc.t("Rituel interdit : sacrifie 1 %s disponible (%ds)") % [sac_name, seconds]
	else:
		desc_label.text = Loc.t("Rituel de sang (%ds)") % seconds
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	desc_label.add_theme_font_size_override("font_size", 11)
	desc_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	col.add_child(desc_label)
	col.add_child(build_icon_cost_row(cost, 14.0, 8))
	var action_btn := Button.new()
	action_btn.text = Loc.t("Rituel")
	action_btn.disabled = not can_do
	action_btn.tooltip_text = tooltip
	action_btn.pressed.connect(func() -> void:
		brew_blood_requested.emit(b, blood_id)
	)
	row.add_child(action_btn)
	return row


func _refresh_training_queue() -> void:
	if not _building_panel.visible or _current_building == null or not _current_building.data.trains_units:
		return
	var signature: Array = []
	for i in range(ArmyManager.MAX_QUEUE):
		signature.append(String(_current_building.train_queue[i]["unit_id"]) if i < _current_building.train_queue.size() else "")

	var unchanged: bool = (
		signature == _queue_rows_signature
		and _queue_rows_building == _current_building
		and _queue_rows.get_child_count() == ArmyManager.MAX_QUEUE
	)
	if unchanged:
		_update_queue_slot_rows_in_place()
		return

	_queue_rows_signature = signature
	_queue_rows_building = _current_building
	for c in _queue_rows.get_children():
		c.queue_free()
	# Une case unique se dégage sans ambiguïté SI ce bâtiment ne peut
	# entraîner qu'un seul type d'unité débloqué à cet instant (typiquement
	# la Crypte en tout début de partie, avant que d'autres unités ne se
	# débloquent) : cliquer une case vide lance directement son exhumation.
	# Sinon (plusieurs choix possibles), elle ouvre un choix — voir
	# _open_train_picker.
	var trainables: Array[UnitData] = GameData.trainable_units(throne_level, _current_building.data.id)
	var single_trainable: UnitData = trainables[0] if trainables.size() == 1 else null
	for i in range(ArmyManager.MAX_QUEUE):
		_queue_rows.add_child(_build_queue_slot_row(i, single_trainable, _current_building))


## Met à jour les valeurs qui changent frame par frame SANS toucher aux
## instances de Control existantes (voir _refresh_training_queue ci-dessus) :
## barre de progression + temps restant d'une entrée active, état désactivé
## d'une case encore vide (les ressources disponibles ont pu changer).
func _update_queue_slot_rows_in_place() -> void:
	var trainables: Array[UnitData] = GameData.trainable_units(throne_level, _current_building.data.id)
	var single_trainable: UnitData = trainables[0] if trainables.size() == 1 else null
	for i in range(_queue_rows.get_child_count()):
		var row: Control = _queue_rows.get_child(i)
		if row.get_child_count() < 2:
			continue
		var widget: Control = row.get_child(1)
		if i < _current_building.train_queue.size():
			var q: Dictionary = _current_building.train_queue[i]
			var total: float = float(q.get("total", 1.0))
			var time_left: float = maxf(0.0, float(q.get("time_left", 0.0)))
			var percent: float = clampf((1.0 - time_left / total) * 100.0, 0.0, 100.0) if total > 0.0 else 100.0
			if widget.get_child_count() >= 2:
				var bar: ProgressBar = widget.get_child(0)
				bar.value = percent
				var time_label: Label = widget.get_child(1)
				time_label.text = "%ds" % int(ceil(_effective_seconds_left(q, _current_building)))
		elif widget is Button and single_trainable != null:
			widget.disabled = not _current_building.can_queue_train(single_trainable)


## Une rangée par emplacement de la file d'entraînement (ArmyManager.
## MAX_QUEUE emplacements, mais une file PROPRE à CHAQUE bâtiment
## d'entraînement — voir Building.train_queue) : occupée (icône + large barre affichant
## le temps restant EN CLAIR, ex. "12s") ou encore libre — un rectangle en
## pointillé PLEINE LARGEUR (voir dashed_slot.gd), cliquable pour lancer
## directement l'exhumation quand un seul type d'unité est disponible.
## Le temps affiché se met à jour tout seul en temps réel (ArmyManager.
## training_changed est émis à chaque frame par ArmyManager._process, qui
## rappelle _refresh_training_queue) : ajouter/retirer un serviteur au
## bâtiment change le multiplicateur de vitesse (voir Building.
## staff_multiplier), donc la vitesse à laquelle time_left décroît déjà —
## rien de plus à faire ici que relire sa valeur courante à chaque rappel.
func _build_queue_slot_row(index: int, single_trainable: UnitData, source_building: Building) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	# Control simple (pas un Label) : sert de cadre d'accueil au portrait
	# (voir add_centered_unit_portrait) une fois la case occupée, ou reste un
	# simple espaceur vide de la même taille pour garder l'alignement quand
	# elle est libre (voir plus bas, cas "+").
	var icon_box := Control.new()
	icon_box.custom_minimum_size = Vector2(44, 36)

	if index < source_building.train_queue.size():
		var q: Dictionary = source_building.train_queue[index]
		var total: float = float(q.get("total", 1.0))
		var time_left: float = maxf(0.0, float(q.get("time_left", 0.0)))
		var percent: float = clampf((1.0 - time_left / total) * 100.0, 0.0, 100.0) if total > 0.0 else 100.0
		# "kind" (voir Building.brew_blood) : un rituel de l'Autel place une
		# RESSOURCE en file, pas une unité — GameData.get_unit() y renverrait
		# null (repli "?" de make_unit_portrait), il faut donc son icône de
		# ressource à la place.
		if String(q.get("kind", "")) == "resource":
			var res_icon: TextureRect = make_resource_icon(String(q.get("unit_id", "")), 32.0)
			res_icon.anchor_left = 0.5
			res_icon.anchor_right = 0.5
			res_icon.anchor_top = 0.5
			res_icon.anchor_bottom = 0.5
			res_icon.offset_left = -16.0
			res_icon.offset_right = 16.0
			res_icon.offset_top = -16.0
			res_icon.offset_bottom = 16.0
			icon_box.add_child(res_icon)
		else:
			var unit_data: UnitData = GameData.get_unit(String(q.get("unit_id", "")))
			add_centered_unit_portrait(icon_box, unit_data, 32.0)
		row.add_child(icon_box)

		var bar_wrap := Control.new()
		bar_wrap.custom_minimum_size = Vector2(0, 36)
		bar_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(bar_wrap)
		var bar := ProgressBar.new()
		bar.set_anchors_preset(Control.PRESET_FULL_RECT)
		bar.show_percentage = false
		# add_theme_font_size_override AVANT toute chose : un ProgressBar
		# réserve de la hauteur pour son pourcentage selon la police par
		# défaut du thème (16px) même avec show_percentage=false, sans quoi
		# il s'affiche bien plus haut que le custom_minimum_size demandé
		# (vérifié — voir le même correctif sur resource_node.gd).
		bar.add_theme_font_size_override("font_size", 8)
		bar.value = percent
		bar_wrap.add_child(bar)
		var time_label := Label.new()
		time_label.text = "%ds" % int(ceil(_effective_seconds_left(q, source_building)))
		time_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		time_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		time_label.add_theme_font_size_override("font_size", 16)
		time_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
		time_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
		time_label.add_theme_constant_override("shadow_offset_x", 1)
		time_label.add_theme_constant_override("shadow_offset_y", 1)
		bar_wrap.add_child(time_label)

		# Annule cette exhumation et rembourse son coût (voir
		# Building.cancel_queued) — capturé par valeur à la construction de
		# la rangée : un index resterait faux si une entrée PRÉCÉDENTE de la
		# file venait à disparaître sans reconstruction, mais _refresh_training_queue
		# reconstruit systématiquement toutes les rangées dès que la
		# composition de la file change (voir sa "signature"), donc juste
		# après une annulation — pas de désynchronisation possible.
		var cancel_btn := Button.new()
		cancel_btn.text = "-"
		cancel_btn.custom_minimum_size = Vector2(36, 36)
		cancel_btn.tooltip_text = Loc.t("Annuler cette exhumation")
		var cancel_border := StyleBoxFlat.new()
		cancel_border.bg_color = Color(0.15, 0.05, 0.05, 1.0)
		cancel_border.border_color = Color(0.75, 0.15, 0.15, 1.0)
		cancel_border.set_border_width_all(2)
		cancel_border.set_corner_radius_all(3)
		cancel_btn.add_theme_stylebox_override("normal", cancel_border)
		cancel_btn.add_theme_color_override("font_color", Color(0.9, 0.35, 0.3))
		cancel_btn.pressed.connect(func() -> void: source_building.cancel_queued(index))
		row.add_child(cancel_btn)
		return row

	row.add_child(icon_box)
	var slot: Button = preload("res://scripts/ui/dashed_slot.gd").new()
	slot.custom_minimum_size = Vector2(0, 36)
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if single_trainable != null:
		set_button_icon(slot, ICON_PLUS, 26.0)
		slot.disabled = not source_building.can_queue_train(single_trainable)
		if slot.disabled and source_building.is_building and source_building.level <= 1:
			# Bug corrigé (signalé, capture à l'appui) : cette case restait
			# cliquable — et l'exhumation lancée progressait réellement, voir
			# Building.can_queue_train — tant que le bâtiment lui-même n'avait
			# pas fini son tout premier chantier.
			slot.tooltip_text = Loc.t("Construction du bâtiment pas encore achevée.")
		slot.pressed.connect(func() -> void: train_requested.emit(single_trainable, source_building))
	elif not GameData.trainable_units(throne_level, source_building.data.id).is_empty():
		# Plusieurs types entraînables à la fois (voir _open_train_picker) :
		# la case reste cliquable, elle ouvre un choix au lieu de lancer un
		# type précis directement — bug corrigé, elle restait désactivée en
		# permanence auparavant, quel que soit le nombre d'emplacements de
		# file encore libres.
		set_button_icon(slot, ICON_PLUS, 26.0)
		slot.pressed.connect(func() -> void: _open_train_picker(source_building))
	else:
		# Bug corrigé (signalé : "le joueur essaie de cliquer dessus") : le
		# "+" restait affiché même quand RIEN n'est actuellement entraînable
		# ici (ex. l'Arène des Thralls tant qu'Ailenoire n'est pas débloquée,
		# où seules les cartes "Évoluer"/"Élever" au-dessus font quoi que ce
		# soit) — un symbole d'ajout qui n'ajoutait jamais rien. Le cadre en
		# pointillé (voir dashed_slot.gd) reste visible pour indiquer un
		# emplacement de file encore libre, mais sans icône qui invite au clic.
		slot.disabled = true
		# Tooltip ajoutée (signalé à l'audit UI) : un cadre en pointillé
		# désactivé, sans la moindre explication, restait ambigu — le joueur
		# ne pouvait deviner PAR LUI-MÊME que "rien n'est entraînable ici pour
		# l'instant" sans consulter les cartes plus haut dans le panneau.
		slot.tooltip_text = Loc.t("Aucune unité entraînable dans ce bâtiment pour l'instant.")
	row.add_child(slot)
	# Bug corrigé (signalé : "la zone déborde à droite") : rien ne bornait la
	# largeur du cadre en pointillé côté droit sur une case VIDE, alors que la
	# même rangée occupée (voir plus haut) réserve toujours 36+8px pour
	# cancel_btn — le cadre en pointillé s'étirait donc bien plus loin que la
	# barre de progression qu'il remplace, jusqu'au bord réel du panneau.
	# Un espaceur de la même largeur garde le même rythme visuel dans les
	# deux cas et réduit d'autant la zone cliquable/dessinée.
	var slot_spacer := Control.new()
	slot_spacer.custom_minimum_size = Vector2(44, 0)
	slot_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(slot_spacer)
	return row


func close_building_panel() -> void:
	_building_panel.visible = false
	_current_building = null


## Rafraîchit le panneau de bâtiment ouvert (utilisé par empire_view.gd
## après une action qui change l'état du bâtiment, ex. assignation de
## serviteur), sans effet s'il est fermé.
func refresh_open_building_panel() -> void:
	if _building_panel.visible:
		_refresh_building_panel()


# ---------------------------------------------------------- quest journal --
## Le journal des quêtes est un panneau latéral fixé sur le bord gauche de
## l'écran, entre la barre du haut et celle du bas.
func _build_quest_journal() -> void:
	_quest_journal = GothicPanel.new()
	_quest_journal.anchor_left = 0.0
	_quest_journal.anchor_right = 0.0
	_quest_journal.anchor_top = 0.0
	_quest_journal.anchor_bottom = 1.0
	_quest_journal.offset_left = -SIDEBAR_EDGE_BLEED
	_quest_journal.offset_right = QUEST_PANEL_WIDTH - SIDEBAR_EDGE_BLEED
	_quest_journal.offset_top = TOP_BAR_HEIGHT + SIDE_PANEL_TOP_GAP
	_quest_journal.offset_bottom = -BOTTOM_BAR_HEIGHT
	_quest_journal.visible = false
	_quest_journal.ornate = true
	_quest_journal.slide_edge = "left"
	add_child(_quest_journal)

	var box := VBoxContainer.new()
	_quest_journal.add_padded_child(box, 34)
	box.add_child(make_panel_title_row("JOURNAL DES QUÊTES", close_quest_journal))

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_quest_list = VBoxContainer.new()
	_quest_list.add_theme_constant_override("separation", 10)
	_quest_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_quest_list)


func open_quest_journal() -> void:
	close_build_menu()
	close_building_panel()
	close_population_panel()
	close_blood_panel()
	close_primary_panel()
	close_tech_panel()
	close_defense_panel()
	_stop_quest_highlight()
	_rebuild_quest_journal()
	_quest_journal.visible = true


## Extrait d'open_quest_journal (voir plus haut) pour pouvoir rafraîchir le
## journal SANS le rouvrir (bouton Supprimer d'un contrat de Guilde actif,
## voir plus bas) — sépare la reconstruction du contenu de la bascule de
## visibilité/fermeture des autres panneaux.
func _rebuild_quest_journal() -> void:
	var available: Array[QuestData] = QuestManager.available_quests(throne_level)
	var desired_ids: Array = []
	for quest: QuestData in available:
		desired_ids.append("quest:%s" % quest.id)
	for gid in GuildManager.active_ids:
		desired_ids.append("guild:%s" % String(gid))

	# Mise à jour EN PLACE si l'ensemble des lignes affichées (mêmes quêtes,
	# mêmes contrats, même ordre) n'a pas changé depuis le dernier
	# rafraîchissement — SANS détruire un seul bouton. Signalé : refresh_open_
	# quest_journal() est appelé quasi en continu (ResourceManager.
	# resources_changed à chaque tick de production, battement de la Guilde
	# toutes les secondes...), et détruire/recréer les boutons à chaque fois
	# leur faisait perdre leur état "survolé" AU MILIEU d'un survol réel de la
	# souris — Godot ne redéclenche pas mouse_entered sur un nouveau nœud
	# apparu sous un curseur immobile. Les quêtes normales (title/summary
	# statiques) n'ont de toute façon jamais besoin d'être retouchées tant que
	# l'ensemble ne change pas ; seuls les contrats de Guilde ont des champs
	# réellement dynamiques (progression, bouton Valider), mis à jour ici sans
	# recréer leurs boutons.
	if not desired_ids.is_empty() and desired_ids == _quest_journal_rendered_ids:
		for gid in GuildManager.active_ids:
			var gid_str := String(gid)
			var widgets: Dictionary = _guild_row_widgets.get(gid_str, {})
			if widgets.is_empty():
				continue
			var def: GuildQuestData = GameData.get_guild_quest(gid_str)
			if def == null:
				continue
			var can_validate_now: bool = GuildManager.can_validate(gid_str)
			var objective_lbl: Label = widgets["objective"]
			objective_lbl.text = Loc.t(_guild_objective_text(def, gid_str))
			objective_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD if can_validate_now else UiTheme.COL_TEXT_DIM)
			var validate_btn: Button = widgets["validate_btn"]
			validate_btn.disabled = not can_validate_now
			validate_btn.tooltip_text = "" if can_validate_now else Loc.t("Condition non remplie.")
		return

	_quest_journal_rendered_ids = desired_ids
	_guild_row_widgets.clear()
	for c in _quest_list.get_children():
		c.queue_free()
	if available.is_empty() and GuildManager.active_ids.is_empty():
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucune quête disponible pour l'instant. Développez votre Trône.")
		empty_label.custom_minimum_size = Vector2(320, 0)
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		_quest_list.add_child(empty_label)
	for quest: QuestData in available:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_quest_list.add_child(row)
		# Aucun portrait dédié sur QuestData (les quêtes principales n'ont
		# qu'un titre/résumé, voir quest_data.gd) : repris directement du
		# nœud "start" du dialogue qu'ouvre "Parler" (DialogueDatabase.
		# get_tree), qui porte déjà un "portrait" pour l'affichage du
		# dialogue lui-même — évite un champ redondant à tenir à jour.
		var quest_portrait_path: String = String(DialogueDatabase.get_tree(quest.dialogue_id).get("start", {}).get("portrait", ""))
		row.add_child(make_npc_portrait(quest_portrait_path))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var title_lbl := Label.new()
		title_lbl.text = Loc.t(quest.title)
		title_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
		title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		title_lbl.custom_minimum_size = Vector2(250, 0)
		col.add_child(title_lbl)
		var summary_lbl := Label.new()
		summary_lbl.text = Loc.t(quest.summary)
		summary_lbl.custom_minimum_size = Vector2(250, 0)
		summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		col.add_child(summary_lbl)
		var talk_btn := Button.new()
		talk_btn.text = Loc.t("Parler")
		# Bug corrigé (signalé) : sans size_flags, VBoxContainer étire ce
		# bouton à la pleine largeur de `col` (donc de la side bar entière),
		# largeur que le ScrollContainer parent (voir _quest_list) rogne net
		# sur la droite plutôt que de l'afficher en entier. Une largeur fixe
		# et modeste, comme n'importe quel bouton d'action isolé, au lieu
		# d'un bouton qui prétend occuper toute la ligne.
		talk_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		talk_btn.custom_minimum_size = Vector2(130, 0)
		talk_btn.pressed.connect(func() -> void:
			close_quest_journal()
			start_dialogue(quest.dialogue_id, quest.id)
		)
		col.add_child(talk_btn)

	if not GuildManager.active_ids.is_empty():
		_quest_list.add_child(UiTheme.build_separator())
		var guild_title := Label.new()
		guild_title.text = Loc.t("CONTRATS DE LA GUILDE")
		guild_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
		_quest_list.add_child(guild_title)
		for gid in GuildManager.active_ids:
			var gid_str := String(gid)
			var def: GuildQuestData = GameData.get_guild_quest(gid_str)
			if def == null:
				continue
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			_quest_list.add_child(row)
			# Même portrait que celui déjà affiché sur le tableau de la
			# Guilde (voir _rebuild_guild_board) : GuildQuestData.npc_portrait
			# identifie déjà ce PNJ, pas besoin de le dériver d'un dialogue.
			row.add_child(make_npc_portrait(def.npc_portrait))
			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(col)
			var title_lbl := Label.new()
			title_lbl.text = Loc.t(def.title)
			title_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
			title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
			title_lbl.custom_minimum_size = Vector2(250, 0)
			col.add_child(title_lbl)
			var summary_lbl := Label.new()
			summary_lbl.text = Loc.t(def.summary)
			summary_lbl.custom_minimum_size = Vector2(250, 0)
			summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
			col.add_child(summary_lbl)
			var can_validate_now: bool = GuildManager.can_validate(gid_str)
			var objective_lbl := Label.new()
			objective_lbl.text = Loc.t(_guild_objective_text(def, gid_str))
			objective_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD if can_validate_now else UiTheme.COL_TEXT_DIM)
			objective_lbl.custom_minimum_size = Vector2(250, 0)
			objective_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
			col.add_child(objective_lbl)
			var btn_row := HBoxContainer.new()
			btn_row.add_theme_constant_override("separation", 8)
			col.add_child(btn_row)
			var talk_btn := Button.new()
			talk_btn.text = Loc.t("Parler")
			talk_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			talk_btn.pressed.connect(func() -> void:
				close_quest_journal()
				start_dialogue(def.dialogue_id, gid_str, true)
			)
			btn_row.add_child(talk_btn)
			# Le geste qui prend la condition en compte (voir GuildQuestData.
			# objective_type/GuildManager.can_validate) — ne dépense/n'accorde
			# plus rien tout seul : ouvre le dialogue de remerciement du PNG
			# (nœud "reward" de chaque contrat, voir DialogueDatabase), qui se
			# termine par le VRAI geste de collecte ("Récupérer...", effet
			# "collect_guild_reward" — voir Hud._apply_effect). Signalé :
			# une récompense silencieuse + une simple bannière ne
			# représentaient pas assez la remise en main propre du contrat.
			var validate_btn := Button.new()
			validate_btn.text = _guild_validate_button_text(def)
			validate_btn.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
			validate_btn.disabled = not can_validate_now
			validate_btn.tooltip_text = "" if can_validate_now else Loc.t("Condition non remplie.")
			validate_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			validate_btn.pressed.connect(func() -> void:
				close_quest_journal()
				start_dialogue(def.dialogue_id, gid_str, false, "reward")
			)
			btn_row.add_child(validate_btn)
			_guild_row_widgets[gid_str] = {"objective": objective_lbl, "validate_btn": validate_btn}
			var delete_btn := Button.new()
			delete_btn.custom_minimum_size = Vector2(36, 36)
			delete_btn.tooltip_text = Loc.t("Supprimer")
			set_button_icon(delete_btn, ICON_TRASH, 24.0)
			delete_btn.pressed.connect(func() -> void:
				GuildManager.remove_active_quest(gid_str)
				_rebuild_quest_journal()
			)
			btn_row.add_child(delete_btn)


## Reconstruit le Journal en place s'il est ouvert (voir les connexions dans
## _ready — ResourceManager.resources_changed/ArmyManager.army_changed/
## TechManager.tech_researched/le battement 1s dédié) pour que la
## progression des objectifs de Guilde (voir _guild_objective_text) et
## l'état activé/désactivé de "Valider" restent à jour EN DIRECT pendant que
## le joueur regarde, sans qu'il ait besoin de fermer/rouvrir le panneau.
func refresh_open_quest_journal() -> void:
	if _quest_journal.visible:
		_rebuild_quest_journal()


func close_quest_journal() -> void:
	_quest_journal.visible = false


func toggle_quest_journal() -> void:
	if _quest_journal.visible:
		close_quest_journal()
	else:
		open_quest_journal()


## Repère l'apparition d'une NOUVELLE quête disponible (par rapport au dernier
## appel) pour déclencher la surbrillance sur le bouton Quêtes — attire
## l'oeil du joueur sans qu'il ait besoin de rouvrir le journal par hasard.
## La surbrillance s'éteint dès que le joueur ouvre le journal (voir
## _stop_quest_highlight, appelé depuis open_quest_journal).
func _refresh_quest_badge() -> void:
	if _quests_button == null:
		return
	var available: Array[QuestData] = QuestManager.available_quests(throne_level)
	var ids: Array = []
	var has_new_quest := false
	for q: QuestData in available:
		ids.append(q.id)
		if not _known_available_quest_ids.has(q.id):
			has_new_quest = true
	_known_available_quest_ids = ids
	if has_new_quest:
		_start_quest_highlight()
	var count: int = available.size()
	_quests_badge_exclamation.visible = count > 0 and _quests_highlight_active


## Fait clignoter LENTEMENT (voir DASH_CYCLE-like constante ci-dessous) le
## badge "!" (voir _build_bottom_bar) plutôt que l'ancien pulse de teinte
## sur tout le bouton Quêtes — celui-ci est désormais réduit à une icône
## seule (voir set_button_icon), le texte "Quêtes (N) !" qui portait le
## pulse a disparu avec.
func _start_quest_highlight() -> void:
	_quests_highlight_active = true
	_quests_badge_exclamation.visible = true
	_quests_badge_exclamation.modulate.a = 1.0
	if _quests_pulse_tween != null:
		_quests_pulse_tween.kill()
	_quests_pulse_tween = create_tween().set_loops()
	_quests_pulse_tween.tween_property(_quests_badge_exclamation, "modulate:a", 0.15, 0.9).set_trans(Tween.TRANS_SINE)
	_quests_pulse_tween.tween_property(_quests_badge_exclamation, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)


func _stop_quest_highlight() -> void:
	if not _quests_highlight_active:
		return
	_quests_highlight_active = false
	if _quests_pulse_tween != null:
		_quests_pulse_tween.kill()
		_quests_pulse_tween = null
	_quests_badge_exclamation.modulate.a = 1.0
	_refresh_quest_badge()


## Voir _refresh_quest_badge — même principe pour l'Arbre technologique
## (ajouté suite à l'audit UI). "Chercheable" (prérequis satisfaits, pas
## encore recherchée) plutôt que "abordable" : une fluctuation normale des
## ressources ne doit jamais faire clignoter ce badge, seul un VRAI
## déblocage de prérequis (donc TechManager.tech_researched) le doit.
func _refresh_tech_badge() -> void:
	if _tech_badge_exclamation == null:
		return
	var ids: Array = []
	var has_new := false
	for t: TechData in GameData.techs.values():
		if t.locked_preview or TechManager.is_researched(t.id) or not TechManager.prereqs_met(t.id):
			continue
		ids.append(t.id)
		if not _known_researchable_tech_ids.has(t.id):
			has_new = true
	_known_researchable_tech_ids = ids
	if has_new:
		_start_tech_highlight()
	_tech_badge_exclamation.visible = not ids.is_empty() and _tech_highlight_active


func _start_tech_highlight() -> void:
	Sfx.play("tech_badge")
	_tech_highlight_active = true
	_tech_badge_exclamation.visible = true
	_tech_badge_exclamation.modulate.a = 1.0
	if _tech_pulse_tween != null:
		_tech_pulse_tween.kill()
	_tech_pulse_tween = create_tween().set_loops()
	_tech_pulse_tween.tween_property(_tech_badge_exclamation, "modulate:a", 0.15, 0.9).set_trans(Tween.TRANS_SINE)
	_tech_pulse_tween.tween_property(_tech_badge_exclamation, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)


func _stop_tech_highlight() -> void:
	if not _tech_highlight_active:
		return
	_tech_highlight_active = false
	if _tech_pulse_tween != null:
		_tech_pulse_tween.kill()
		_tech_pulse_tween = null
	_tech_badge_exclamation.modulate.a = 1.0
	_refresh_tech_badge()


# ---------------------------------------------------------------- tech tree --
## L'arbre est un vrai graphe à branches (TechTreeCanvas) : tiers de gauche
## à droite reliés par des lignes à leurs prérequis, dans un panneau large
## défilant dans les deux sens vu le nombre de technologies.
func _build_tech_panel() -> void:
	_tech_panel = GothicPanel.new()
	_tech_panel.anchor_left = 0.0
	_tech_panel.anchor_right = 1.0
	_tech_panel.anchor_top = 0.0
	_tech_panel.anchor_bottom = 1.0
	_tech_panel.offset_left = 60.0
	_tech_panel.offset_right = -60.0
	_tech_panel.offset_top = TOP_BAR_HEIGHT + 20.0
	_tech_panel.offset_bottom = -(BOTTOM_BAR_HEIGHT + 20.0)
	_tech_panel.visible = false
	_tech_panel.ornate = true
	add_child(_tech_panel)

	var box := VBoxContainer.new()
	_tech_panel.add_padded_child(box, 34)
	box.add_child(make_panel_title_row("ARBRE TECHNOLOGIQUE", close_tech_panel))

	var resource_row := HBoxContainer.new()
	resource_row.add_theme_constant_override("separation", 6)
	box.add_child(resource_row)
	var tech_icon: Texture2D = resource_texture("tech_point")
	if tech_icon != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = tech_icon
		icon_rect.custom_minimum_size = Vector2(22, 22)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		resource_row.add_child(icon_rect)
	_tech_resource_label = Label.new()
	_tech_resource_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_tech_resource_label.add_theme_font_size_override("font_size", 16)
	resource_row.add_child(_tech_resource_label)

	box.add_child(UiTheme.build_separator())

	_tech_scroll = ScrollContainer.new()
	_tech_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_tech_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_tech_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# follow_focus (désactivé) : sans ça, une ScrollContainer fait défiler
	# automatiquement jusqu'au contrôle qui reçoit le focus clavier — un
	# bouton "Rechercher" quelconque prenant le focus (voir le correctif de
	# focus_mode dans TechTreeCanvas._build_node) aurait rouvert le panneau
	# déjà défilé n'importe où plutôt qu'au tout début, à gauche (signalé).
	_tech_scroll.follow_focus = false
	box.add_child(_tech_scroll)
	_tech_canvas = TechTreeCanvas.new()
	_tech_canvas.tech_pressed.connect(func(tech_id: String) -> void: tech_research_requested.emit(tech_id))
	_tech_canvas.tech_hover_started.connect(_show_tech_tooltip)
	_tech_canvas.tech_hover_ended.connect(_hide_tech_tooltip)
	_tech_scroll.add_child(_tech_canvas)

	_build_tech_tooltip()


## Info-bulle affichée au survol d'une carte de technologie de BÂTIMENT dans
## l'arbre (voir TechTreeCanvas.tech_hover_started) : description complète
## du bâtiment débloqué, SANS ses stats/coûts (contrairement à
## _build_tooltip ci-dessus, qui les affiche pour un bâtiment déjà
## constructible) — la techno n'est pas encore recherchée, ses stats de
## niveau 1 n'ont pas encore de sens pour le joueur à ce stade. Ancrée en
## bas de _tech_panel (mêmes offsets left/right/bottom que lui) plutôt
## qu'ajoutée comme second enfant DIRECT de _tech_panel (un PanelContainer,
## voir le commentaire sur le champ _tech_tooltip).
func _build_tech_tooltip() -> void:
	_tech_tooltip = GothicPanel.new()
	_tech_tooltip.anchor_left = 0.5
	_tech_tooltip.anchor_right = 0.5
	_tech_tooltip.anchor_top = 1.0
	_tech_tooltip.anchor_bottom = 1.0
	_tech_tooltip.offset_left = -TOOLTIP_WIDTH / 2.0
	_tech_tooltip.offset_right = TOOLTIP_WIDTH / 2.0
	_tech_tooltip.offset_bottom = -(BOTTOM_BAR_HEIGHT + 20.0 + TOOLTIP_GAP)
	_tech_tooltip.offset_top = _tech_tooltip.offset_bottom - 120.0
	_tech_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tech_tooltip.visible = false
	add_child(_tech_tooltip)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tech_tooltip.add_padded_child(box, 12)

	_tech_tooltip_title = Label.new()
	_tech_tooltip_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tech_tooltip_title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_tech_tooltip_title.add_theme_font_size_override("font_size", 18)
	box.add_child(_tech_tooltip_title)

	_tech_tooltip_desc = Label.new()
	_tech_tooltip_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tech_tooltip_desc.custom_minimum_size = Vector2(TOOLTIP_WIDTH - 24.0, 0)
	_tech_tooltip_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	_tech_tooltip_desc.add_theme_color_override("font_color", UiTheme.COL_TEXT)
	box.add_child(_tech_tooltip_desc)


func _show_tech_tooltip(tech_id: String) -> void:
	var t: TechData = GameData.get_tech(tech_id)
	if t == null or t.unlocks_building == "":
		return
	var b: BuildingData = GameData.get_building(t.unlocks_building)
	if b == null:
		return
	_tech_tooltip_title.text = "%s — %s" % [b.icon_text, Loc.t(b.display_name)]
	_tech_tooltip_desc.text = Loc.t(b.description)
	_tech_tooltip.visible = true


func _hide_tech_tooltip() -> void:
	if _tech_tooltip != null:
		_tech_tooltip.visible = false


## Grand message plein écran (façon Age of Empires) félicitant le passage à
## une nouvelle ère, déclenché par TechManager.age_advanced quand une
## recherche fait progresser l'ère courante (voir
## TechManager.AGE_TRIGGER_TECHS). Se referme tout seul après quelques secondes.
func _build_age_banner() -> void:
	_age_banner = Control.new()
	_age_banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	_age_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_age_banner.visible = false
	add_child(_age_banner)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_age_banner.add_child(dim)

	# Même plaque ornée que la bannière de quête complétée (voir
	# _build_quest_complete_banner, "notif4") — harmonisé suite à l'audit UI :
	# les deux étaient les seules "grandes annonces" du jeu à partager la
	# même intention (fond neutre assombri ici, plaque ornée là-bas) sans
	# jamais partager le moindre habillage. Plus large (700 vs 520) pour
	# accueillir un texte de titre d'ère, potentiellement long une fois
	# localisé — voir PLATE_ASPECT, qui dérive la hauteur sans jamais déformer
	# le cadre quelle que soit la largeur choisie.
	var width := 700.0
	var height := width / PLATE_ASPECT
	var plate := TextureRect.new()
	plate.texture = load(PLATE_TEXTURE_PATH)
	plate.set_anchors_preset(Control.PRESET_CENTER)
	plate.position = Vector2(-width / 2.0, -height / 2.0)
	plate.custom_minimum_size = Vector2(width, height)
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_SCALE
	plate.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_age_banner.add_child(plate)

	_age_banner_label = Label.new()
	_age_banner_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_age_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_age_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_age_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_age_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_age_banner_label.add_theme_font_override("font", UiTheme.speaker_name_font())
	_age_banner_label.add_theme_font_size_override("font_size", 30)
	_age_banner_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_age_banner_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_age_banner_label.add_theme_constant_override("shadow_offset_x", 2)
	_age_banner_label.add_theme_constant_override("shadow_offset_y", 2)
	var age_label_margin := MarginContainer.new()
	age_label_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	age_label_margin.add_theme_constant_override("margin_left", 70)
	age_label_margin.add_theme_constant_override("margin_right", 70)
	age_label_margin.add_theme_constant_override("margin_top", 10)
	age_label_margin.add_theme_constant_override("margin_bottom", 10)
	age_label_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(age_label_margin)
	age_label_margin.add_child(_age_banner_label)

	_age_banner_timer = Timer.new()
	_age_banner_timer.one_shot = true
	# Harmonisé à 4.5s (était 4.0s), même durée que la bannière de quête
	# complétée juste en dessous — deux durées différentes sans raison
	# apparente pour la même catégorie d'annonce (signalé à l'audit UI).
	_age_banner_timer.wait_time = 4.5
	_age_banner_timer.timeout.connect(func() -> void: _age_banner.visible = false)
	_age_banner.add_child(_age_banner_timer)


func _on_age_advanced(_age_index: int, age_name: String) -> void:
	Sfx.play("banner_age")
	var vp: Vector2 = get_viewport().get_visible_rect().size
	Fx.fireworks(self, Rect2(vp.x * 0.15, vp.y * 0.12, vp.x * 0.7, vp.y * 0.3), 7, 0.4)
	Fx.confetti_rain(self, Vector2(vp.x * 0.5, -10.0), vp.x * 0.9, 110)
	_age_banner_label.text = Loc.t("Bienvenue dans l'%s !") % Loc.t(age_name)
	_age_banner.visible = true
	# 2e enfant = la plaque (le 1er est le voile sombre, voir _build_age_banner).
	Fx.pop_in(_age_banner.get_child(1) as Control, 0.6, 0.55)
	Fx.screen_flash(self, Color(0.85, 0.05, 0.1, 0.32), 0.8)
	_age_banner_timer.start()


## Bannière transitoire (même gabarit que la bannière d'ère, en plus discret)
## annonçant la complétion d'une quête suivie d'un aperçu des récompenses —
## voir show_quest_complete_banner, appelée par empire_view.gd.
func _build_quest_complete_banner() -> void:
	_quest_banner = Control.new()
	_quest_banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quest_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_banner.visible = false
	add_child(_quest_banner)

	# Même plaque ornée que les boutons du menu principal/pause (voir
	# make_plate_button, "notif4") plutôt que GothicPanel : hauteur dérivée
	# de la largeur via PLATE_ASPECT (582x119 natif), donc jamais déformée
	# quelle que soit la largeur choisie ici.
	var width := 520.0
	var height := width / PLATE_ASPECT
	var panel := TextureRect.new()
	panel.texture = load(PLATE_TEXTURE_PATH)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-width / 2.0, -height / 2.0)
	panel.custom_minimum_size = Vector2(width, height)
	panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel.stretch_mode = TextureRect.STRETCH_SCALE
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_banner.add_child(panel)

	_quest_banner_label = Label.new()
	_quest_banner_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quest_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quest_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_quest_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_quest_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_banner_label.add_theme_font_size_override("font_size", 20)
	_quest_banner_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_quest_banner_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_quest_banner_label.add_theme_constant_override("shadow_offset_x", 2)
	_quest_banner_label.add_theme_constant_override("shadow_offset_y", 2)
	var label_margin := MarginContainer.new()
	label_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	label_margin.add_theme_constant_override("margin_left", 60)
	label_margin.add_theme_constant_override("margin_right", 60)
	label_margin.add_theme_constant_override("margin_top", 10)
	label_margin.add_theme_constant_override("margin_bottom", 10)
	label_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label_margin)
	label_margin.add_child(_quest_banner_label)

	_quest_banner_timer = Timer.new()
	_quest_banner_timer.one_shot = true
	_quest_banner_timer.wait_time = 4.5
	_quest_banner_timer.timeout.connect(func() -> void: _quest_banner.visible = false)
	_quest_banner.add_child(_quest_banner_timer)


## title : titre de la quête achevée. reward_text : description courte des
## récompenses déjà accordées (ex. "2 Thralls") — laisser vide si aucune.
func show_quest_complete_banner(title: String, reward_text: String = "") -> void:
	Sfx.play("banner_quest")
	var vp_q: Vector2 = get_viewport().get_visible_rect().size
	Fx.confetti_rain(self, Vector2(vp_q.x * 0.5, -10.0), vp_q.x * 0.6, 70)
	if reward_text != "":
		_quest_banner_label.text = Loc.t("Quête accomplie : %s\nRécompense obtenue : %s") % [Loc.t(title), reward_text]
	else:
		_quest_banner_label.text = Loc.t("Quête accomplie : %s") % Loc.t(title)
	_quest_banner.visible = true
	# Apparition en "pop" de la plaque (1er enfant, voir _build_quest_complete_banner) :
	# l'annonce claque à l'écran au lieu de surgir d'un coup. Pas d'anneau qui
	# s'élargit (retiré, demandé) : mal perçu, ici comme ailleurs (voir Fx.ring).
	Fx.pop_in(_quest_banner.get_child(0) as Control, 0.7, 0.45)
	_quest_banner_timer.start()


## Voir _notif_stack ci-dessus : conteneur commun des 3 notifications
## empilables en haut à droite (toast, prompts d'assaut, progression).
func _build_notif_stack() -> void:
	_notif_stack = VBoxContainer.new()
	_notif_stack.anchor_left = 1.0
	_notif_stack.anchor_right = 1.0
	_notif_stack.anchor_top = 0.0
	_notif_stack.anchor_bottom = 0.0
	_notif_stack.offset_left = -340.0
	_notif_stack.offset_right = -14.0
	# Même valeur que world_map_controller._build_notif_stack (bug corrigé,
	# signalé : les deux écrans n'étaient pas exactement au même endroit) —
	# TOP_BAR_HEIGHT + SIDE_PANEL_TOP_GAP y est déjà le gabarit standard de
	# TOUS les autres panneaux sous la barre du haut, ce 14.0 isolé n'avait
	# aucune raison d'être différent.
	_notif_stack.offset_top = TOP_BAR_HEIGHT + SIDE_PANEL_TOP_GAP
	_notif_stack.add_theme_constant_override("separation", 10)
	_notif_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notif_stack)


## Voir _toast_panel/_toast_content ci-dessus : même carte que la Carte du
## monde (Hud.build_battle_toast_card), même comportement anti-recouvrement
## (_toast_request_id) qu'world_map_controller._show_battle_toast.
func _build_toast_ui() -> void:
	_toast_panel = GothicPanel.new()
	_toast_panel.visible = false
	_notif_stack.add_child(_toast_panel)

	_toast_content = MarginContainer.new()
	_toast_content.add_theme_constant_override("margin_left", 4)
	_toast_content.add_theme_constant_override("margin_right", 4)
	_toast_content.add_theme_constant_override("margin_top", 4)
	_toast_content.add_theme_constant_override("margin_bottom", 4)
	_toast_panel.add_child(_toast_content)


## Affiche le résultat d'une bataille résolue par le Commandant pendant que
## le joueur était dans l'Empire (voir empire_view._on_battle_report) — `d` :
## même forme que world_map_controller._show_battle_toast (voir Hud.
## build_battle_toast_card).
func show_battle_toast(d: Dictionary, duration: float = 6.0) -> void:
	Sfx.play("ui_notify")
	_toast_request_id += 1
	var this_request: int = _toast_request_id
	for c in _toast_content.get_children():
		c.queue_free()
	_toast_content.add_child(Hud.build_battle_toast_card(d))
	_toast_panel.visible = true
	Fx.pop_in(_toast_panel, 0.82, 0.32)
	await get_tree().create_timer(duration).timeout
	if is_instance_valid(_toast_panel) and this_request == _toast_request_id:
		_toast_panel.visible = false


## Voir _assault_prompt_panel/_assault_prompt_rows ci-dessus. Sous le toast de
## résultat, jamais un mini-jeu qui s'ouvre tout de suite (contrairement à un
## raid, voir CombatFlow.run_raid) : une troupe envoyée par le joueur
## lui-même vers un campement distant est moins urgente qu'une attaque sur
## son Dominion — une simple liste d'encarts cliquables, un par arrivée,
## chacun avec son propre compte à rebours purement cosmétique (l'autorité
## sur le délai réel reste WorldMapTicker.command_deadline_unix, voir son
## commentaire : cette liste peut disparaître — scène fermée — sans que la
## résolution automatique de secours en dépende).
func _build_assault_prompt_ui() -> void:
	_assault_prompt_panel = GothicPanel.new()
	_assault_prompt_panel.visible = false
	_notif_stack.add_child(_assault_prompt_panel)

	_assault_prompt_list = VBoxContainer.new()
	_assault_prompt_list.add_theme_constant_override("separation", 8)
	_assault_prompt_panel.add_padded_child(_assault_prompt_list, 12)

	_assault_prompt_timer = Timer.new()
	_assault_prompt_timer.wait_time = 0.5
	_assault_prompt_timer.autostart = false
	_assault_prompt_timer.timeout.connect(_refresh_assault_prompt_countdowns)
	_assault_prompt_panel.add_child(_assault_prompt_timer)


## Ajoute une rangée à la liste et démarre son compte à rebours COSMÉTIQUE
## (voir _build_assault_prompt_ui) — `cell` identifie le campement (une seule
## troupe à la fois par campement, donc une seule rangée par cell) ;
## `on_command`, appelé au clic sur son bouton, referme aussitôt CETTE
## rangée (le joueur a décidé pour ELLE, les autres restent) sans jamais la
## rouvrir elle-même.
func show_assault_prompt(cell: Vector2i, village_name: String, level: int, window_seconds: float, on_command: Callable) -> void:
	Sfx.play("ui_notify")
	if _assault_prompt_rows.has(cell):
		_dismiss_assault_prompt(cell) # ne devrait pas arriver (voir plus haut) : sécurité plutôt que doublon
	var row := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.12, 0.04, 0.65)
	sb.border_color = UiTheme.COL_GOLD
	sb.border_width_left = 3
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 6
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	row.add_theme_stylebox_override("panel", sb)
	_assault_prompt_list.add_child(row)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	row.add_child(box)

	var label := Label.new()
	label.text = Loc.t("Votre troupe atteint %s (Nv.%d). Prendre le commandement ?") % [village_name, level]
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	label.add_theme_font_size_override("font_size", 14)
	box.add_child(label)

	var timer_label := Label.new()
	timer_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	timer_label.add_theme_font_size_override("font_size", 12)
	box.add_child(timer_label)

	var button := Button.new()
	button.text = Loc.t("Prendre le commandement")
	button.custom_minimum_size = Vector2(0, 36)
	box.add_child(button)

	_assault_prompt_rows[cell] = {"row": row, "timer_label": timer_label, "deadline": Time.get_unix_time_from_system() + window_seconds}
	button.pressed.connect(func() -> void:
		_dismiss_assault_prompt(cell)
		on_command.call()
	)
	_assault_prompt_panel.visible = true
	Fx.reveal(row, 0.0, 0.26)
	_assault_prompt_timer.start()
	_refresh_assault_prompt_countdowns()


## Retire la rangée d'un campement (résolue — clic, ou fenêtre de
## commandement retombée) ; masque tout le panneau une fois la liste vide.
func _dismiss_assault_prompt(cell: Vector2i) -> void:
	var data: Dictionary = _assault_prompt_rows.get(cell, {})
	if data.has("row") and is_instance_valid(data["row"]):
		(data["row"] as Control).queue_free()
	_assault_prompt_rows.erase(cell)
	if _assault_prompt_rows.is_empty():
		_assault_prompt_panel.visible = false
		_assault_prompt_timer.stop()


func _refresh_assault_prompt_countdowns() -> void:
	var now: float = Time.get_unix_time_from_system()
	for cell in _assault_prompt_rows.keys().duplicate():
		var data: Dictionary = _assault_prompt_rows[cell]
		var lbl: Label = data["timer_label"]
		if not is_instance_valid(lbl):
			_assault_prompt_rows.erase(cell)
			continue
		var remaining: float = float(data["deadline"]) - now
		if remaining <= 0.0:
			lbl.text = Loc.t("Le Commandant prend les choses en main...")
			# Purement cosmétique (voir commentaire d'en-tête) : la résolution
			# réelle vient de WorldMapTicker à son prochain passage, pas
			# d'ici — ne fermer CETTE rangée qu'une seule fois (deadline
			# repoussée à l'infini pour ne pas reprogrammer la fermeture à
			# chaque passage du minuteur 0.5s tant qu'elle traîne encore).
			if data["deadline"] != INF:
				data["deadline"] = INF
				get_tree().create_timer(1.5).timeout.connect(func() -> void: _dismiss_assault_prompt(cell))
			continue
		lbl.text = Loc.t("Sans réponse dans %ds, le Commandant gère seul.") % int(ceil(remaining))
	if _assault_prompt_rows.is_empty():
		_assault_prompt_timer.stop()


## Voir _assault_progress_panel/_assault_progress_rows ci-dessus.
func _build_assault_progress_ui() -> void:
	_assault_progress_panel = GothicPanel.new()
	_assault_progress_panel.visible = false
	_notif_stack.add_child(_assault_progress_panel)

	_assault_progress_list = VBoxContainer.new()
	_assault_progress_list.add_theme_constant_override("separation", 8)
	_assault_progress_panel.add_padded_child(_assault_progress_list, 12)


## Reflète la liste des troupes actuellement EN ROUTE vers un campement (état
## "traveling_out") — demandé : "suivre la progression de ces assauts",
## plusieurs en même temps, donc une rangée par troupe plutôt qu'un total
## agrégé. `entries` : voir empire_view._init_assault_progress/_push_assault_progress (même
## forme sur les deux écrans, voir aussi world_map_controller qui gère la
## sienne indépendamment via Hud.sync_progress_rows). Une entrée disparaît
## d'elle-même dès que sa troupe n'est plus "traveling_out" (arrivée,
## rappelée) : c'est l'appelant qui ne la fournit simplement plus.
func refresh_assault_progress(entries: Array) -> void:
	Hud.sync_progress_rows(_assault_progress_list, _assault_progress_rows, entries)
	_assault_progress_panel.visible = not _assault_progress_rows.is_empty()


## Ajoute/retire/met à jour des rangées {"row", "bar"} dans `rows`
## (cell -> Dictionary) pour refléter `entries` ({"cell", "village", "level",
## "progress" 0..1}) dans `list` — extrait pour être partagé tel quel entre
## Hud.refresh_assault_progress et world_map_controller, qui possèdent
## chacun leur propre panneau/liste/dictionnaire mais veulent exactement la
## même mécanique de rangées (ajout en douceur, mise à jour de la seule
## barre si la rangée existe déjà, retrait de celles disparues).
static func sync_progress_rows(list: VBoxContainer, rows: Dictionary, entries: Array) -> void:
	var seen: Dictionary = {}
	for raw in entries:
		var e: Dictionary = raw
		var cell: Variant = e["cell"] # Vector2i (Hud) ou VillageMarker (world_map_controller) : simple clé de Dictionary
		seen[cell] = true
		var progress: float = clampf(float(e.get("progress", 0.0)), 0.0, 1.0)
		if rows.has(cell):
			var bar: ProgressBar = rows[cell]["bar"]
			if is_instance_valid(bar):
				bar.value = progress * 100.0
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		list.add_child(row)
		var race: String = String(e.get("race", "human"))
		var portrait_path: String = "res://assets/images/characters/roi_demon_framed.png" if race == "demon_king" else "res://assets/images/villages/%s.png" % race
		if ResourceLoader.exists(portrait_path):
			var frame := PanelContainer.new()
			frame.custom_minimum_size = Vector2(36, 36)
			frame.add_theme_stylebox_override("panel", UiTheme.framed_portrait_stylebox(UiTheme.COL_GOLD, 2))
			row.add_child(frame)
			var portrait := TextureRect.new()
			portrait.texture = BattleMap.tex(portrait_path)
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame.add_child(portrait)
		var content := VBoxContainer.new()
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.add_theme_constant_override("separation", 3)
		row.add_child(content)
		var label := Label.new()
		# Le niveau n'est découvert qu'à l'arrivée de la troupe : la barre
		# de trajet, partagée entre l'Empire et la Carte, n'affiche que le nom.
		label.text = String(e.get("village", ""))
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", UiTheme.COL_TEXT)
		content.add_child(label)
		var new_bar := ProgressBar.new()
		new_bar.min_value = 0.0
		new_bar.max_value = 100.0
		new_bar.value = progress * 100.0
		new_bar.show_percentage = false
		new_bar.custom_minimum_size = Vector2(0, 12)
		content.add_child(new_bar)
		rows[cell] = {"row": row, "bar": new_bar}
		Fx.reveal(row, 0.0, 0.24)
	for cell in rows.keys().duplicate():
		if not seen.has(cell):
			var old_row: Control = rows[cell]["row"]
			if is_instance_valid(old_row):
				old_row.queue_free()
			rows.erase(cell)


func open_tech_panel() -> void:
	close_build_menu()
	close_quest_journal()
	close_building_panel()
	close_population_panel()
	close_blood_panel()
	close_primary_panel()
	close_defense_panel()
	_stop_tech_highlight()
	_refresh_tech_panel()
	_reset_tech_scroll()
	_tech_panel.visible = true


func _refresh_tech_panel() -> void:
	_tech_canvas.rebuild()


## Léger et indépendant de _refresh_tech_panel (qui reconstruit tout le
## graphe, coûteux) : relié directement à ResourceManager.resources_changed
## pour rester à jour même pendant que le panneau reste ouvert.
func _refresh_tech_resource_label() -> void:
	if _tech_resource_label == null:
		return
	_tech_resource_label.text = "%s : %d" % [resource_display_name("tech_point"), int(ResourceManager.get_amount("tech_point"))]


## Toujours rouvrir au tout début de l'arbre (en haut à gauche du TRONC,
## voir TechTreeCanvas.trunk_scroll_y), jamais là où un défilement précédent
## (ou un focus clavier, voir follow_focus plus haut) l'aurait laissé
## (signalé). Bug corrigé : assignée tout de suite (ou même via
## set_deferred, une seule frame), la ScrollContainer écrêtait encore le
## défilement vertical à 0 — sa propre mise à jour de layout après un
## changement de taille du contenu (voir rebuild() juste avant) semble
## prendre plus d'une frame à se stabiliser. Deux process_frame avant
## d'assigner s'est montré fiable.
func _reset_tech_scroll() -> void:
	_tech_scroll.scroll_horizontal = 0
	await get_tree().process_frame
	await get_tree().process_frame
	_tech_scroll.scroll_vertical = _tech_canvas.trunk_scroll_y()


func close_tech_panel() -> void:
	_tech_panel.visible = false
	_hide_tech_tooltip()


func toggle_tech_panel() -> void:
	if _tech_panel.visible:
		close_tech_panel()
	else:
		open_tech_panel()


func refresh_open_tech_panel() -> void:
	if _tech_panel.visible:
		_refresh_tech_panel()


# --------------------------------------------------------------- dialogue --
## Le dialogue est modal : un fond assombri plein écran (mouse_filter STOP)
## intercepte tous les clics tant qu'il est visible, et la boîte elle-même
## est collée en bas de l'écran sur toute sa largeur. Les deux sont
## construits en tout dernier dans _ready() pour rester au-dessus de tous
## les autres panneaux (voir commentaire d'appel).
func _build_dialogue_box() -> void:
	_dialogue_backdrop = ColorRect.new()
	_dialogue_backdrop.color = Color(0, 0, 0, 0.6)
	_dialogue_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialogue_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialogue_backdrop.visible = false
	add_child(_dialogue_backdrop)

	_dialogue_panel = GothicPanel.new()
	_dialogue_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dialogue_panel.offset_top = -300
	_dialogue_panel.offset_bottom = 0
	_dialogue_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialogue_panel.visible = false
	_dialogue_panel.gui_input.connect(_on_dialogue_panel_gui_input)
	add_child(_dialogue_panel)

	# Bouton Historique — SIBLING de _dialogue_panel (pas un enfant direct) :
	# un PanelContainer impose sa propre taille à chacun de ses enfants,
	# ignorant les ancres (même piège déjà rencontré et documenté sur
	# TechTreeCanvas._build_node) — positionné ici avec les MÊMES ancres
	# bottom-wide, juste décalé pour tomber dans le coin haut-droit visuel du
	# panneau. Synchronisé avec _dialogue_panel.visible via visibility_changed
	# (voir plus bas) plutôt que dupliqué à chaque endroit qui l'ouvre/le ferme.
	_dialogue_history_btn = Button.new()
	_dialogue_history_btn.text = Loc.t("Historique")
	_dialogue_history_btn.focus_mode = Control.FOCUS_NONE
	_dialogue_history_btn.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dialogue_history_btn.offset_top = -300 + 8
	_dialogue_history_btn.offset_bottom = -300 + 34
	_dialogue_history_btn.anchor_left = 1.0
	_dialogue_history_btn.anchor_right = 1.0
	_dialogue_history_btn.offset_left = -118.0
	_dialogue_history_btn.offset_right = -14.0
	_dialogue_history_btn.visible = false
	_dialogue_history_btn.pressed.connect(_toggle_dialogue_history)
	add_child(_dialogue_history_btn)
	_dialogue_panel.visibility_changed.connect(func() -> void:
		_dialogue_history_btn.visible = _dialogue_panel.visible
		if not _dialogue_panel.visible and _dialogue_history_panel != null:
			_dialogue_history_panel.visible = false
	)

	# Panneau d'historique — juste AU-DESSUS de la boîte de dialogue (jamais
	# superposé), masqué par défaut, reconstruit à l'ouverture depuis
	# _dialogue_history (voir _toggle_dialogue_history).
	_dialogue_history_panel = GothicPanel.new()
	_dialogue_history_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dialogue_history_panel.offset_top = -300 - 260
	_dialogue_history_panel.offset_bottom = -300 - 10
	_dialogue_history_panel.anchor_left = 0.2
	_dialogue_history_panel.anchor_right = 0.8
	_dialogue_history_panel.visible = false
	add_child(_dialogue_history_panel)
	var history_scroll := ScrollContainer.new()
	history_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_dialogue_history_panel.add_padded_child(history_scroll, 14)
	_dialogue_history_list = VBoxContainer.new()
	_dialogue_history_list.add_theme_constant_override("separation", 10)
	_dialogue_history_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	history_scroll.add_child(_dialogue_history_list)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	_dialogue_panel.add_padded_child(row, 20)

	# Cadre doré "premium" autour du portrait — un PanelContainer stylé plutôt
	# que la simple TextureRect nue d'avant, sa visibilité suit celle du
	# portrait (masqué avec lui quand un noeud n'a pas de portrait).
	_dialogue_portrait_frame = PanelContainer.new()
	_dialogue_portrait_frame.add_theme_stylebox_override("panel", UiTheme.portrait_frame_stylebox())
	_dialogue_portrait_frame.visible = false
	# Bug corrigé : un HBoxContainer étire par défaut chaque enfant sur TOUTE
	# la hauteur de la rangée (axe transversal, voir le même correctif sur
	# Hud.make_close_button) — le cadre n'était donc carré que par accident,
	# selon la hauteur prise par le texte/les choix à côté. SHRINK_CENTER le
	# fige à sa taille minimale (voir custom_minimum_size ci-dessous), un
	# carré 1:1 centré verticalement (demandé) plutôt qu'aligné en haut de
	# la rangée quelle que soit la hauteur prise par le texte/les choix.
	_dialogue_portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Agrandi (180 -> 230, demandé) : encore sous les ~260px de hauteur
	# utile de la boîte (panneau fixe à 300px, moins le padding de 20 en
	# haut/bas), pas besoin d'agrandir le panneau lui-même.
	_dialogue_portrait_frame.custom_minimum_size = Vector2(230, 230)
	row.add_child(_dialogue_portrait_frame)

	_dialogue_portrait = TextureRect.new()
	_dialogue_portrait.custom_minimum_size = Vector2(230, 230)
	_dialogue_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# STRETCH_KEEP_ASPECT_COVERED (et non CENTERED) : le cadre est maintenant
	# un carré strict (voir ci-dessus) alors que les portraits sources ne le
	# sont pas forcément — COVERED remplit tout le carré sans bandes vides
	# (rogne l'excédent plutôt que d'ajouter des marges), là où CENTERED
	# aurait laissé des bandes en haut/bas ou à gauche/droite.
	_dialogue_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	# Filtrage bilinéaire + mipmaps : le portrait source est bien plus grand
	# que sa taille affichée ici, et un filtrage nearest (ou sans mipmaps sur
	# une réduction aussi forte) fait apparaître un crénelage marqué sur les
	# bords obliques du heaume.
	_dialogue_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_dialogue_portrait_frame.add_child(_dialogue_portrait)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(box)
	_dialogue_speaker = Label.new()
	# Les polices SYSTÈME "vampiriques" testées auparavant (Gabriola, Palatino
	# Linotype, avec ou sans italique synthétique) rognaient silencieusement
	# l'accent des majuscules dans ce panneau précis (ex. "Écarlate" ->
	# "Ecarlate") — un souci de rendu Godot/DirectWrite propre aux polices du
	# système. Vampetica est un fichier .ttf embarqué dans le projet (voir
	# UiTheme.speaker_name_font()), pas une police système : le même souci ne
	# s'est pas reproduit avec elle en test.
	var speaker_settings := LabelSettings.new()
	speaker_settings.font = UiTheme.speaker_name_font()
	speaker_settings.font_size = 30
	speaker_settings.font_color = UiTheme.COL_TEXT_GOLD
	speaker_settings.shadow_color = Color(0, 0, 0, 0.8)
	speaker_settings.shadow_size = 3
	speaker_settings.shadow_offset = Vector2(2, 2)
	_dialogue_speaker.label_settings = speaker_settings
	_dialogue_speaker.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_dialogue_speaker)
	var separator := ColorRect.new()
	separator.color = UiTheme.COL_BORDER
	separator.custom_minimum_size = Vector2(0, 2)
	box.add_child(separator)

	# Bug corrigé (texte débordant sans retour à la ligne visible) : le texte
	# seul (pas les choix, voir plus bas) est mis dans un ScrollContainer qui
	# absorbe tout l'espace restant (SIZE_EXPAND_FILL) entre le séparateur et
	# les choix — sans ça, un nœud de dialogue un peu long débordait
	# silencieusement du panneau (hauteur FIXE, voir _dialogue_panel.
	# offset_top ci-dessus). scroll_mode horizontal désactivé : c'est ce qui
	# force le Label à rester à la largeur du panneau plutôt que de s'élargir
	# à sa largeur "naturelle" sur une seule ligne (l'ancien bug d'une phrase
	# entière collée sans retour à la ligne venait de là — un Label seul dans
	# un HBoxContainer/VBoxContainer classique peut réclamer plus de largeur
	# que disponible ; un ScrollContainer, lui, le contraint strictement).
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_dialogue_text = Label.new()
	_dialogue_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dialogue_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD
	scroll.add_child(_dialogue_text)

	# Les choix restent HORS du ScrollContainer, collés en bas du panneau
	# (bug corrigé : ils étaient jusqu'ici DANS la zone défilante avec le
	# texte, qui pouvait donc les faire disparaître du cadre visible selon
	# la longueur du texte au-dessus).
	_dialogue_choices = VBoxContainer.new()
	_dialogue_choices.add_theme_constant_override("separation", 4)
	box.add_child(_dialogue_choices)


## True tant que le dialogue modal est affiché — empire_view.gd s'en sert
## pour bloquer le reste des entrées (Échap, raccourcis de placement) en
## plus du blocage souris déjà assuré par le fond assombri.
func is_dialogue_active() -> bool:
	return _dialogue_panel.visible


## Masque la barre du haut (ressources), la barre du bas (bâtiments/quêtes)
## et le bouton "Carte" — voir empire_view.gd._new_game/_on_flags_changed :
## pendant le cimetière d'ouverture et le dialogue d'introduction qui
## l'enchaîne, le joueur n'a encore ni ressources à consulter ni bâtiment à
## construire ni Carte du monde à visiter ; ces éléments ne reviennent qu'une
## fois le jeu prêt à demander la pose du Trône (drapeau "intro_done").
func set_chrome_visible(v: bool) -> void:
	if _top_bar_panel != null:
		_top_bar_panel.visible = v
	if _bottom_bar_panel != null:
		_bottom_bar_panel.visible = v
	if _corner_nav_button != null:
		_corner_nav_button.visible = v


## Bouton "Carte du monde" (voir _corner_nav_button) masqué jusqu'à l'étape
## du tutoriel qui en a besoin (voir empire_view._on_quest_flags_changed,
## drapeau "research_tech_done") — demandé : autant ne pas exposer la Carte
## avant que le joueur n'ait de raison de s'y rendre. Appelé APRÈS
## set_chrome_visible dans _on_quest_flags_changed (qui rend, lui, ce même
## bouton visible dès "intro_done") pour que ce filtre plus fin ait toujours
## le dernier mot.
func set_map_button_visible(v: bool) -> void:
	if _corner_nav_button != null:
		_corner_nav_button.visible = v


# ------------------------------------------------------- tutoriel guidé --
## Fixe (ou retire, avec null) le contour animé du tutoriel autour d'un
## Control — voir TutorialHighlight, piloté par empire_view._refresh_
## tutorial_highlight à partir de la progression de QuestManager. Accepter
## directement un Control (plutôt qu'un identifiant à résoudre ici) laisse
## l'appelant choisir LEQUEL des accesseurs ci-dessous utiliser.
func set_tutorial_highlight(target: Control) -> void:
	if _tutorial_highlight != null:
		_tutorial_highlight.target = target


func get_build_menu_button() -> Button:
	return _build_menu_button


func get_tech_button() -> Button:
	return _tech_button


func get_quests_button() -> Button:
	return _quests_button


func get_map_nav_button() -> Button:
	return _corner_nav_button


func is_build_menu_open() -> bool:
	return _build_menu != null and _build_menu.visible


func get_current_build_category() -> String:
	return _current_build_category


func get_category_button(category: String) -> Button:
	return _category_buttons.get(category)


## Retrouve la carte d'un bâtiment précis dans le tiroir Bâtiments — null si
## le tiroir est fermé, si un autre onglet de catégorie est actif, ou si ce
## bâtiment n'y figure pour toute autre raison (ex. déjà construit et
## is_unique).
func find_build_card(building_id: String) -> Control:
	if not is_build_menu_open():
		return null
	for c in _build_list.get_children():
		if c is Button and String((c as Button).get_meta("building_id", "")) == building_id:
			return c
	return null


## Ouvre/ferme le panneau d'historique (voir _dialogue_history) — reconstruit
## la liste à chaque ouverture plutôt que de la tenir à jour en continu :
## l'historique ne s'allonge qu'entre deux ouvertures, jamais pendant qu'il
## reste affiché (le joueur doit fermer/choisir pour faire avancer la
## conversation, voir _dialogue_choices masqués pendant la frappe).
func _toggle_dialogue_history() -> void:
	Sfx.play("ui_open")
	if _dialogue_history_panel.visible:
		_dialogue_history_panel.visible = false
		return
	for c in _dialogue_history_list.get_children():
		c.queue_free()
	for entry: Dictionary in _dialogue_history:
		var speaker_lbl := Label.new()
		speaker_lbl.text = String(entry.get("speaker", ""))
		speaker_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
		speaker_lbl.add_theme_font_size_override("font_size", 13)
		_dialogue_history_list.add_child(speaker_lbl)
		var text_lbl := Label.new()
		text_lbl.text = String(entry.get("text", ""))
		text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		_dialogue_history_list.add_child(text_lbl)
	if _dialogue_history.is_empty():
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucune réplique encore lue dans cette conversation.")
		empty_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		_dialogue_history_list.add_child(empty_label)
	_dialogue_history_panel.visible = true


func start_dialogue(dialogue_id: String, quest_id: String, replay: bool = false, start_node: String = "start") -> void:
	Sfx.play("dlg_open")
	close_build_menu()
	close_building_panel()
	close_quest_journal()
	_dialogue_id = dialogue_id
	_dialogue_quest_id = quest_id
	_dialogue_replay = replay
	_dialogue_node_id = start_node
	# Nouvelle conversation : voir _dialogue_history.
	_dialogue_history.clear()
	_dialogue_backdrop.visible = true
	_dialogue_panel.visible = true
	_show_dialogue_node()


## Clic n'importe où sur la boîte de dialogue pendant que le texte s'écrit
## encore à l'écran : termine l'affichage instantanément plutôt que de
## forcer le joueur à attendre. Sans effet une fois le texte déjà complet
## (les choix, alors visibles, absorbent le clic avant d'arriver ici).
func _on_dialogue_panel_gui_input(event: InputEvent) -> void:
	if _typing_active and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_complete_typing()


func _process(delta: float) -> void:
	# Même si un ancien layout ou un état chargé avait déjà étiré les offsets,
	# rétablir la largeur voulue. Le conteneur fixe autour du contenu empêche
	# désormais son minimum de regonfler la sidebar au frame suivant.
	if _building_panel != null and _building_panel.visible and _building_panel.size.x > QUEST_PANEL_WIDTH:
		_building_panel.offset_right = QUEST_PANEL_WIDTH - SIDEBAR_EDGE_BLEED
	if not _typing_active:
		return
	# SettingsManager.text_speed (ajouté suite à l'audit UI, réglable dans les
	# Paramètres) : TYPING_CHARS_PER_SEC reste la vitesse de RÉFÉRENCE (1.0x).
	var shown_before: int = int(_typing_chars_shown)
	_typing_chars_shown += delta * TYPING_CHARS_PER_SEC * SettingsManager.text_speed
	if int(_typing_chars_shown) != shown_before and _typing_chars_shown < _typing_full_text.length():
		var spoken: String = _typing_full_text.substr(int(_typing_chars_shown), 1)
		if spoken != " " and spoken != "\n":
			var speaker: String = _dialogue_speaker.text
			Sfx.play("dlg_blip", 0.6 if speaker.contains("Roi") else (0.8 if speaker.contains("Ashvael") else 1.0))
	if _typing_chars_shown >= _typing_full_text.length():
		_complete_typing()
	else:
		_dialogue_text.visible_characters = int(_typing_chars_shown)


## Affiche le texte du noeud "au fur et à mesure" (effet machine à écrire) :
## les choix restent masqués tant que la frappe n'est pas terminée, pour ne
## pas laisser le joueur cliquer une réponse avant d'avoir lu la réplique.
func _start_typing(full_text: String) -> void:
	_typing_full_text = full_text
	_typing_chars_shown = 0.0
	_typing_active = true
	_dialogue_text.text = full_text
	_dialogue_text.visible_characters = 0
	_dialogue_choices.visible = false


func _complete_typing() -> void:
	_typing_active = false
	_dialogue_text.visible_characters = -1
	_dialogue_choices.visible = true


func _show_dialogue_node() -> void:
	var tree: Dictionary = DialogueDatabase.get_tree(_dialogue_id)
	var node: Dictionary = tree.get(_dialogue_node_id, {})
	if node.is_empty():
		_dialogue_panel.visible = false
		_dialogue_backdrop.visible = false
		return
	_dialogue_speaker.text = Loc.t(String(node.get("speaker", "")))
	var portrait_path: String = String(node.get("portrait", ""))
	if portrait_path != "":
		_dialogue_portrait.texture = load(portrait_path)
		# cadreprofil.png (voir DialogueDatabase.PORTRAIT_ASHVAEL) et
		# roi_demon_framed.png (voir PORTRAIT_DEMON_KING) ont tous deux leur
		# cadre ornementé déjà fusionné dans l'image, pointes comprises
		# débordant du visage : CONTAIN (pas de rognage, contrairement à
		# COVERED pour les portraits ordinaires) et pas de second cadre doré
		# plat par-dessus (signalé pour le Roi Démon : demandé le même
		# affichage que pour un dialogue avec le joueur/Ashvael).
		var pre_framed: bool = portrait_path == DialogueDatabase.PORTRAIT_ASHVAEL or portrait_path == DialogueDatabase.PORTRAIT_DEMON_KING
		_dialogue_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if pre_framed else TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_dialogue_portrait_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new() if pre_framed else UiTheme.portrait_frame_stylebox())
		_dialogue_portrait_frame.visible = true
	else:
		_dialogue_portrait_frame.visible = false
	for c in _dialogue_choices.get_children():
		c.queue_free()
	var choices: Array = node.get("choices", [])
	# Nœud terminal (toute issue vaut "next": "") d'un dialogue REJOUÉ : les
	# choix d'origine (typiquement Accepter/Refuser d'un contrat de Guilde
	# déjà pris en charge) n'ont plus de sens à relire — un simple "Fermer"
	# les remplace, sans appliquer le moindre effet.
	var is_terminal: bool = not choices.is_empty()
	for choice: Dictionary in choices:
		if String(choice.get("next", "")) != "":
			is_terminal = false
			break
	if _dialogue_replay and is_terminal:
		var close_btn := Button.new()
		close_btn.text = Loc.t("Fermer")
		close_btn.pressed.connect(func() -> void:
			_dialogue_panel.visible = false
			_dialogue_backdrop.visible = false
		)
		_dialogue_choices.add_child(close_btn)
	else:
		for choice: Dictionary in choices:
			var btn := Button.new()
			btn.text = Loc.t(String(choice.get("text", "...")))
			# Le libellé du choix "Récupérer..." d'un contrat de Guilde n'est
			# pas figé dans DialogueDatabase (source unique du montant : voir
			# GuildQuestData) — remplacé ici par le détail exact de la
			# récompense au moment de l'affichage.
			for eff: Dictionary in choice.get("effects", []):
				if String(eff.get("type", "")) == "collect_guild_reward":
					var reward_def: GuildQuestData = GameData.get_guild_quest(_dialogue_quest_id)
					if reward_def != null:
						btn.text = _guild_reward_text(reward_def)
			btn.pressed.connect(func() -> void: _on_dialogue_choice(choice))
			# Flèche collée à droite du bouton (voir pour_claude/interface) :
			# indique "cliquer pour continuer", posée en overlay (ancrée au bord
			# droit, mouse_filter ignoré) plutôt que dans le texte lui-même.
			var arrow := TextureRect.new()
			arrow.texture = load("res://assets/images/ui/icon_arrow_right.png")
			arrow.custom_minimum_size = Vector2(20, 20)
			arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			arrow.anchor_left = 1.0
			arrow.anchor_right = 1.0
			arrow.anchor_top = 0.5
			arrow.anchor_bottom = 0.5
			arrow.offset_left = -30.0
			arrow.offset_right = -10.0
			arrow.offset_top = -10.0
			arrow.offset_bottom = 10.0
			btn.add_child(arrow)
			_dialogue_choices.add_child(btn)
	var shown_text: String = Loc.t(String(node.get("text", "")))
	# Ajouté à l'historique de CETTE conversation (voir _dialogue_history) —
	# le texte COMPLET, pas la version encore en cours de frappe.
	_dialogue_history.append({"speaker": _dialogue_speaker.text, "text": shown_text})
	_start_typing(shown_text)


func _on_dialogue_choice(choice: Dictionary) -> void:
	SessionLog.record("_on_dialogue_choice", choice)
	Sfx.play("dlg_choice")
	for effect: Dictionary in choice.get("effects", []):
		_apply_effect(effect)
	var next_id: String = String(choice.get("next", ""))
	if next_id == "":
		Sfx.play("dlg_close")
		_dialogue_panel.visible = false
		_dialogue_backdrop.visible = false
	else:
		_dialogue_node_id = next_id
		_show_dialogue_node()


func _apply_effect(effect: Dictionary) -> void:
	var type: String = String(effect.get("type", ""))
	match type:
		"set_flag":
			QuestManager.set_flag(String(effect.get("flag", "")))
		"grant_resource":
			ResourceManager.grant(String(effect.get("resource", "")), float(effect.get("amount", 0.0)))
		"grant_unit":
			ArmyManager.grant_unit(String(effect.get("unit", "")), int(effect.get("amount", 0)))
		"complete_quest":
			QuestManager.complete(String(effect.get("quest", _dialogue_quest_id)))
		"accept_guild_quest":
			GuildManager.accept_quest(String(effect.get("quest", _dialogue_quest_id)))
		"collect_guild_reward":
			# Voir GuildManager.validate_quest : dépense l'objectif et accorde
			# la récompense d'un seul coup, seulement ici (au clic sur
			# "Récupérer" du dialogue de remerciement, voir le nœud "reward"
			# de chaque contrat). Même bannière "Quête accomplie" que les
			# quêtes de début de jeu (voir show_quest_complete_banner,
			# empire_view._handle_building_placed_quests) — demande
			# explicite, pour le même retour visuel familier au joueur. SANS
			# le détail de la récompense (second argument volontairement
			# omis, signalé) : le dialogue qui vient de se terminer l'a déjà
			# montré via le bouton "Récupérer : ..." — pas besoin de le
			# répéter ici.
			var collected_quest_id: String = String(effect.get("quest", _dialogue_quest_id))
			var collected: GuildQuestData = GuildManager.validate_quest(collected_quest_id)
			if collected != null:
				show_quest_complete_banner(collected.title)
				guild_reward_collected.emit(collected_quest_id)
