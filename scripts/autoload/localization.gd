extends Node

## Autoload "Loc". Système de traduction léger : le français est la langue
## "source" (les clés SONT le texte français), l'anglais est une table de
## correspondance. t("Texte français") renvoie la clé telle quelle en
## français, ou sa traduction en anglais si elle existe dans STRINGS.
## Changer de langue recharge la scène courante pour rafraîchir tout
## l'affichage d'un coup (plus simple/fiable que reconnecter chaque Label).

signal language_changed

const SAVE_PATH := "user://language.json"

var language: String = "fr" # "fr" | "en"

const STRINGS := {
	# --- Menu principal ---
	"CRIMSON DOMINION": "CRIMSON DOMINION",
	"Bâtissez votre empire vampirique": "Build your vampiric empire",
	"Jouer": "Play",
	"Nouvelle Partie": "New Game",
	"Paramètres": "Settings",
	"Quitter": "Quit",
	"Crimson Dominion — Alpha 0.1": "Crimson Dominion — Alpha 0.1",
	"Une partie est déjà en cours. La nouvelle partie écrasera la sauvegarde existante. Continuer ?": "A game is already in progress. Starting a new game will overwrite the existing save. Continue?",

	# --- Paramètres ---
	"PARAMÈTRES": "SETTINGS",
	"Volume général": "Master volume",
	"Musique": "Music",
	"Effets sonores": "Sound effects",
	"Plein écran": "Fullscreen",
	"Résolution": "Resolution",
	"Langue": "Language",
	"Retour": "Back",

	# --- Pause ---
	"PAUSE": "PAUSE",
	"Reprendre": "Resume",
	"Sauvegarder": "Save",
	"Partie sauvegardée.": "Game saved.",
	"Quitter vers le menu principal": "Quit to main menu",

	# --- HUD : barre du haut ---
	"Menu": "Menu",
	"Trône Nv.%d": "Throne Lv.%d",
	"Population: %d/%d": "Population: %d/%d",
	"Sang: %d/%d": "Blood: %d/%d",
	"Poussière: %d/%d": "Bone Dust: %d/%d",
	"Bois: %d/%d": "Wood: %d/%d",
	"Pierre: %d/%d": "Stone: %d/%d",
	"Fer: %d/%d": "Iron: %d/%d",

	# --- HUD : barre du bas ---
	"Quêtes": "Quests",
	"Quêtes (%d)": "Quests (%d)",
	"Bâtiments": "Buildings",
	"Carte": "Map",

	# --- HUD : plateau bâtiments ---
	"Production": "Production",
	"Militaire": "Military",
	"Décoration": "Decoration",
	"Aucun bâtiment disponible dans cette catégorie pour l'instant.": "No buildings available in this category yet.",
	"%d S · %d P": "%d B · %d D",

	# --- HUD : placement de bâtiment ---
	"R : Pivoter (miroir)": "R: Flip (mirror)",

	# --- HUD : info-bulle de bâtiment ---
	"Rôle : cœur de l'empire, débloque bâtiments/unités/quêtes et agrandit le territoire.": "Role: heart of the empire, unlocks buildings/units/quests and expands your territory.",
	"Rôle : génère du Sang au fil du temps.": "Role: generates Blood over time.",
	"Rôle : génère des Os au fil du temps.": "Role: generates Bone Dust over time.",
	"Rôle : génère des ressources au fil du temps.": "Role: generates resources over time.",
	"Rôle : augmente les réserves maximales de %s.": "Role: increases the maximum reserves of %s.",
	"Rôle : entraîne des unités et augmente la capacité de logement de l'armée.": "Role: trains units and increases the army's housing capacity.",
	"Rôle : défense qui frappera les assaillants lors des raids ennemis (à venir).": "Role: defense that will strike attackers during enemy raids (coming soon).",
	"Rôle : bâtiment de soutien.": "Role: support building.",
	"Sang": "Blood",
	"Os": "Bone Dust",
	"Bois": "Wood",
	"Pierre": "Stone",
	"Fer": "Iron",
	"Production Nv.1 : %.0f/min": "Lv.1 Production: %.0f/min",
	"Stockage Nv.1 : +%d": "Lv.1 Storage: +%d",
	"Logement Nv.1 : +%d": "Lv.1 Housing: +%d",
	"Dégâts Nv.1 : %d — Portée : %.0f": "Lv.1 Damage: %d — Range: %.0f",
	"Serviteurs assignables : jusqu'à %d (+25%% de rendement chacun)": "Assignable servants: up to %d (+25%% output each)",
	"Coût : %d Sang, %d Os — PV : %d — Construction : %ds": "Cost: %d Blood, %d Bone Dust — HP: %d — Build time: %ds",

	# --- HUD : panneau bâtiment ---
	"Entraîner :": "Train:",
	"Fermer": "Close",
	"Améliorer": "Upgrade",
	"Serviteurs (+%d%% vitesse de construction) :": "Servants (+%d%% build speed):",
	"Serviteurs (+%d%% rendement) :": "Servants (+%d%% output):",
	"Assigner une unité": "Assign a unit",
	"Annuler": "Cancel",
	"Supprimer": "Delete",
	"Supprimer une sauvegarde": "Delete a save",
	"Supprimer définitivement": "Delete permanently",
	"Suppression impossible": "Deletion failed",
	"Supprimer la sauvegarde, son secours et son journal": "Delete the save, its backup and log",
	"Supprimer définitivement l'emplacement %d ?": "Permanently delete slot %d?",
	"La partie et sa copie de secours seront effacées.": "The game and its backup will be erased.",
	"Le journal de diagnostic sera aussi supprimé.": "The diagnostic log will also be deleted.",
	"Cette action est irréversible.": "This cannot be undone.",
	"Impossible de supprimer l'emplacement %d. Vérifiez les droits d'accès aux fichiers.": "Could not delete slot %d. Check file permissions.",
	"Aucune unité disponible.": "No unit available.",

	# --- HUD : population ---
	"POPULATION": "POPULATION",
	"Aucune unité pour l'instant.": "No units yet.",
	"Humeur : %d%% — %s": "Mood: %d%% — %s",
	"le peuple est satisfait.": "the people are content.",
	"le logement commence à manquer.": "housing is starting to run short.",
	"surpopulation sévère : la production en souffre.": "severe overcrowding: production is suffering.",
	"Rôle : entraîne des unités et augmente la Population maximale.": "Role: trains units and increases maximum Population.",
	"Rôle : loge vos serviteurs et augmente la Population maximale.": "Role: houses your servants and increases maximum Population.",

	# --- HUD : sangs spéciaux ---
	"SANGS SPÉCIAUX": "SPECIAL BLOODS",

	"Construction en cours... (%d s restantes)": "Under construction... (%ds left)",
	"Production: %.0f/min": "Production: %.0f/min",
	"Stockage: +%d": "Storage: +%d",
	"Logement: +%d": "Housing: +%d",
	"Dégâts: %d, Portée: %.0f": "Damage: %d, Range: %.0f",
	"PV: %d | %s": "HP: %d | %s",
	"Serviteurs : %d/%d (+%d%% rendement)": "Servants: %d/%d (+%d%% output)",
	"Améliorer (Nv.%d) — %d Sang, %d Os": "Upgrade (Lv.%d) — %d Blood, %d Bone Dust",
	"%s (%s) — %d Sang, %d Poussière, %ds": "%s (%s) — %d Blood, %d Bone Dust, %ds",
	"Entraîner": "Train",
	"File d'entraînement vide.": "Training queue empty.",
	"File: ": "Queue: ",

	# --- HUD : journal des quêtes ---
	"JOURNAL DES QUÊTES": "QUEST JOURNAL",
	"Aucune quête disponible pour l'instant. Développez votre Trône.": "No quests available yet. Grow your Throne.",
	"Parler": "Talk",

	# --- Combat ---
	"Retour à l'Empire": "Back to Empire",
	"%s (%s) x%d": "%s (%s) x%d",

	# --- Carte du monde ---
	"CARTE DU MONDE": "WORLD MAP",
	"Lancer l'assaut": "Launch assault",
	"%s: %d/%d": "%s: %d/%d",
	"Réserve : %d/%d — %s": "Reserve: %d/%d — %s",
	"Ressources collectables : %s": "Collectible resources: %s",
	"Envoyer la troupe": "Send troop",
	"Ramener les troupes": "Recall troops",
	"Unités à envoyer :": "Units to send:",
	"Unités en route :": "Units en route:",
	"Unités rappelées :": "Units recalled:",
	"En route vers le gisement...": "En route to the deposit...",
	"Unités présentes :": "Units present:",
	"De retour vers l'Empire...": "Returning to the Empire...",
	"troupe en attente de départ": "troop awaiting departure",
	"troupe en route": "troop en route",
	"troupe présente — récolte en cours": "troop present — gathering underway",
	"troupe en chemin vers l'Empire": "troop heading back to the Empire",
	"aucune troupe assignée": "no troop assigned",
	"Défenses faibles.": "Weak defenses.",
	"Défenses modérées.": "Moderate defenses.",
	"Défenses redoutables.": "Formidable defenses.",
	"Empire du Roi Démon": "Demon King's Empire",
	"Bonus nocturne : production +50%": "Night bonus: +50% production",

	# --- Bâtiments (data/buildings/*.tres) ---
	"Trône Écarlate": "Crimson Throne",
	"Le cœur battant de votre domaine. Son niveau débloque de nouveaux bâtiments, unités, quêtes — et agrandit le territoire que vous pouvez bâtir.": "The beating heart of your domain. Its level unlocks new buildings, units, quests — and expands the territory you can build on.",
	"Puits de Sang": "Blood Well",
	"Extrait le sang résiduel imprégnant la terre de vos conquêtes.": "Draws out the residual blood soaked into the soil of your conquests.",
	"Ossuaire": "Ossuary",
	"Catacombes fortifiées où vous mettez sang et poussière d'ossements à l'abri des pillards.": "Fortified catacombs where you keep blood and bone dust safe from raiders.",
	"Crypte des Thralls": "Crypt of Thralls",
	"Vos serviteurs y sont enrôlés et dressés pour le combat.": "Your servants are enlisted and trained for combat here.",
	"Flèche d'Ossements": "Bone Spire",
	"Tour hérissée d'os capable de cribler les assaillants. (Défendra votre domaine contre les raids dans une future mise à jour.)": "A tower bristling with bone, able to riddle attackers. (Will defend your domain against raids in a future update.)",
	"Mur d'Os": "Bone Wall",
	"Ralentit les assaillants les plus téméraires.": "Slows down the most reckless attackers.",
	"Sanctuaire des Épargnés": "Sanctuary of the Spared",
	"Les descendants du village épargné y prient pour votre gloire, générant une poussière d'ossements bénite. Débloqué en épargnant Valombre.": "Descendants of the spared village pray here for your glory, generating blessed bone dust. Unlocked by sparing Valombre.",
	"Entrepôt": "Warehouse",
	"Silos et hangars fortifiés où vous stockez bois, pierre et fer ramenés par vos convois.": "Fortified silos and sheds where you store wood, stone and iron brought back by your convoys.",

	# --- Unités (data/units/*.tres) ---
	"Thrall": "Thrall",
	"Serviteur mordu, lent mais robuste au corps-à-corps.": "A bitten servant, slow but sturdy in melee.",
	"Ailenoire": "Nightwing",
	"Chauve-souris vampirique agile, frappe les défenses ennemies à distance. Débloquée en drainant Valombre.": "An agile vampiric bat, strikes enemy defenses from range. Unlocked by draining Valombre.",

	# --- Gisements (data/resource_nodes/*.tres) ---
	"Forêt": "Forest",
	"Un bosquet dense de bois noueux, propice à l'abattage par vos serviteurs.": "A dense grove of gnarled wood, ripe for felling by your servants.",
	"Carrière": "Quarry",
	"Un affleurement rocheux qu'il suffit de tailler pour en extraire de la pierre.": "A rocky outcrop that just needs cutting to yield stone.",
	"Gisement de Fer": "Iron Deposit",
	"Une veine de minerai affleurant à la surface, riche mais difficile à épuiser rapidement.": "A vein of ore breaking the surface, rich but hard to exhaust quickly.",

	# --- Quête (data/quests/quest_emissary.tres) ---
	"L'Émissaire de Valombre": "The Emissary of Valombre",
	"Un émissaire du village de Valombre demande audience auprès de votre trône. Son sort vous appartient.": "An emissary from the village of Valombre requests an audience with your throne. Their fate is yours to decide.",

	# --- Dialogue (scripts/core/dialogue_database.gd) ---
	"Émissaire de Valombre": "Emissary of Valombre",
	"Ma Seigneurie... Nous venons de Valombre, au pied de vos terres. Le village entier attend votre jugement.": "My Lordship... We come from Valombre, at the foot of your lands. The whole village awaits your judgment.",
	"Drainer le village jusqu'à la dernière goutte.": "Drain the village to the last drop.",
	"Épargner le village et en faire des thralls loyaux.": "Spare the village and make them loyal thralls.",
	"Vous": "You",
	"Vos thralls déferlent sur Valombre avant l'aube. Il ne reste que le silence, et une réserve de sang à faire déborder vos cuves.": "Your thralls sweep over Valombre before dawn. Nothing remains but silence, and a reserve of blood enough to overflow your vats.",
	"Ainsi soit-il.": "So be it.",
	"Vous épargnez Valombre. En échange de leur vie, ses habitants jurent une fidélité éternelle et vous ouvrent leurs catacombes.": "You spare Valombre. In exchange for their lives, its people swear eternal fealty and open their catacombs to you.",
	"Qu'il en soit ainsi.": "Let it be so.",

	# --- Sangs spéciaux / évolution ---
	"Sang d'Orc: %d": "Orc Blood: %d",
	"Sang d'Elfe: %d": "Elf Blood: %d",
	"Sang d'Orc": "Orc Blood",
	"Sang d'Elfe": "Elf Blood",
	"Évoluer (Sang d'Orc)": "Evolve (Orc Blood)",
	"Évoluer (Sang d'Elfe)": "Evolve (Elf Blood)",

	# --- Arbre technologique ---
	"Technologies": "Tech Tree",
	"ARBRE TECHNOLOGIQUE": "TECH TREE",
	"Bienvenue dans l'%s !": "Welcome to the %s!",
	"Âge de la Pierre": "Stone Age",
	"Âge de l'Outil": "Tool Age",
	"Âge du Bronze": "Bronze Age",
	"Âge du Fer": "Iron Age",
	"Recherché.": "Researched.",
	"Prérequis : %s": "Requires: %s",
	"Coût : %s": "Cost: %s",
	"Rechercher": "Research",
	"Sang Ancestral": "Ancestral Blood",
	"Vous étudiez les propriétés du sang le plus ancien de votre lignée, améliorant le rendement de toute production.": "You study the properties of your bloodline's oldest blood, improving the yield of all production.",
	"Catacombes Renforcées": "Reinforced Catacombs",
	"Des galeries plus profondes et mieux étayées augmentent la capacité de stockage de tous vos entrepôts.": "Deeper, better-shored tunnels increase the storage capacity of all your warehouses.",
	"Rites de Sang": "Blood Rites",
	"En mêlant sang d'orc au vôtre lors d'un rituel interdit, vous apprenez à ériger un Autel du Sang.": "By mixing orc blood with your own in a forbidden rite, you learn to erect a Blood Altar.",
	"Sang de Guerre": "War Blood",
	"La fureur belliqueuse des orcs, une fois maîtrisée, décuple l'efficacité de vos serviteurs évolués par le Sang d'Orc.": "The warlike fury of orcs, once mastered, multiplies the effectiveness of servants evolved with Orc Blood.",
	"Grâce Ancienne": "Ancient Grace",
	"La grâce sylvestre du Sang d'Elfe, correctement invoquée, amplifie la finesse de vos serviteurs évolués.": "The sylvan grace of Elf Blood, properly invoked, amplifies the finesse of your evolved servants.",

	# --- Autel du Sang (débloqué par tech) ---
	"Autel du Sang": "Blood Altar",
	"Un autel maculé où le sang d'orc et le vôtre se mêlent en un rituel interdit, faisant jaillir le Sang bien plus vite qu'un simple puits.": "A stained altar where orc blood and your own mix in a forbidden rite, drawing forth Blood far faster than a simple well.",

	# --- Villages (races) ---
	"Un village orc. Un assaut victorieux rapportera du Sang d'Orc et de la Poussière d'Ossements.": "An orc encampment. A successful assault will yield Orc Blood and Bone Dust.",
	"Une enclave elfique. Un assaut victorieux rapportera du Sang d'Elfe.": "An elven enclave. A successful assault will yield Elf Blood.",

	# --- Nouveaux bâtiments (arbre technologique) ---
	"Coffre-Fort Osseux": "Bone Vault",
	"Un caveau blindé d'ossements pétrifiés, capable d'engloutir bien plus de Sang et d'Os qu'un simple Ossuaire.": "An armored vault of petrified bone, able to swallow far more Blood and Bone Dust than a simple Ossuary.",
	"Arène des Thralls": "Thrall Arena",
	"Un second lieu d'entraînement, plus rude, où vos thralls s'endurcissent au combat en plus grand nombre.": "A second, harsher training ground where your thralls harden for battle in greater numbers.",
	"Tour de Sang": "Blood Tower",
	"Une tour où le sang lui-même semble suinter des pierres, prête à s'abattre sur les assaillants avec une force redoutable.": "A tower where blood itself seems to seep from the stones, ready to strike attackers with fearsome force.",
	"Verger Nocturne": "Night Orchard",
	"Des arbres tordus, nourris à la sève sombre, poussent ici jour et nuit — plus besoin d'expédition pour obtenir du bois.": "Gnarled trees, fed on dark sap, grow here day and night — no more expeditions needed for wood.",
	"Carrière Bénie": "Blessed Quarry",
	"Une carrière où la pierre se détache d'elle-même sous une bénédiction sylvestre — plus besoin d'expédition pour obtenir de la pierre.": "A quarry where stone breaks free on its own under a sylvan blessing — no more expeditions needed for stone.",

	# --- Nouvelles technologies ---
	"Sang Éternel": "Eternal Blood",
	"Votre lignée maîtrise pleinement l'art de la préservation du sang : la production de toutes vos ressources s'en trouve encore accrue.": "Your bloodline fully masters the art of preserving blood: the production of all your resources is boosted further.",
	"Trésorerie Souterraine": "Underground Treasury",
	"D'anciens plans retrouvés dans les fondations de l'Autel vous permettent d'ériger un Coffre-Fort Osseux, bien plus vaste qu'un simple Ossuaire.": "Ancient plans found in the Altar's foundations let you erect a Bone Vault, far larger than a simple Ossuary.",
	"Discipline Martiale": "Martial Discipline",
	"Vos thralls apprennent la discipline des camps de guerre orcs. Vous pouvez ériger une Arène des Thralls pour loger et entraîner plus de troupes.": "Your thralls learn the discipline of orc war camps. You can now erect a Thrall Arena to house and train more troops.",
	"Fureur Orc": "Orc Fury",
	"Une rage de bataille orcs infuse vos troupes déployées, augmentant les dégâts qu'elles infligent lors des assauts.": "An orc battle-rage infuses your deployed troops, increasing the damage they deal during assaults.",
	"Légion Immortelle": "Immortal Legion",
	"Vos casernes s'organisent en légions permanentes, augmentant la capacité de logement de toute votre armée.": "Your barracks organize into standing legions, increasing the housing capacity of your entire army.",
	"Charognards de Guerre": "War Scavengers",
	"En perfectionnant les rites de Fureur Orc, vos artisans érigent la Tour de Sang, une défense bien plus redoutable que la Flèche d'Ossements.": "By perfecting the rites of Orc Fury, your artisans erect the Blood Tower, a far more fearsome defense than the Bone Spire.",
	"Sylve Bénie": "Blessed Sylvan",
	"La grâce des elfes vous enseigne à faire pousser un Verger Nocturne au cœur de votre domaine, produisant du bois sans expédition.": "Elven grace teaches you to grow a Night Orchard at the heart of your domain, producing wood without expeditions.",
	"Bénédiction des Récoltes": "Harvest Blessing",
	"Vos serviteurs postés sur les gisements de la carte du monde récoltent plus vite, bénis par la grâce elfique.": "Your servants stationed at world map deposits harvest faster, blessed by elven grace.",
	"Communion Sylvestre": "Sylvan Communion",
	"Une communion plus profonde avec la grâce elfique amplifie encore l'efficacité de vos serviteurs évolués par le Sang d'Elfe.": "A deeper communion with elven grace further amplifies the effectiveness of your servants evolved with Elf Blood.",
	"Jardin Éternel": "Eternal Garden",
	"En perfectionnant la Bénédiction des Récoltes, vos jardiniers font naître une Carrière Bénie, produisant de la pierre sans expédition.": "By perfecting the Harvest Blessing, your gardeners bring forth a Blessed Quarry, producing stone without expeditions.",

	# --- Âges (arbre technologique, quatre ères façon Age of Empires) ---
	"Avènement de l'Âge de l'Outil": "Dawn of the Tool Age",
	"Vos serviteurs façonnent des outils plus fins que la simple pierre taillée : le domaine entre dans l'Âge de l'Outil.": "Your servants shape finer tools than mere chipped stone: the domain enters the Tool Age.",
	"Travail de l'Outil": "Toolworking",
	"Des outils adaptés à chaque récolte : vos serviteurs postés sur les gisements de la Carte du monde travaillent plus vite.": "Tools suited to every harvest: your servants stationed at World Map deposits work faster.",
	"Métallurgie Précoce": "Early Metallurgy",
	"Les premières techniques de fonte permettent de bâtir une Fonderie de Fer dans l'Empire, sans dépendre uniquement des gisements de la Carte.": "Early smelting techniques allow an Iron Foundry to be built in the Empire, no longer relying solely on Map deposits.",
	"Charrue Osseuse": "Bone Plow",
	"Des socs taillés dans l'os fendent la terre plus profondément : toute votre production augmente.": "Plowshares carved from bone cut deeper into the earth: all your production increases.",
	"Avènement de l'Âge du Bronze": "Dawn of the Bronze Age",
	"Le fer fondu se mêle au cuivre : vos forgerons coulent le bronze. Le domaine entre dans l'Âge du Bronze.": "Molten iron mingles with copper: your smiths cast bronze. The domain enters the Bronze Age.",
	"Armure de Bronze": "Bronze Armor",
	"Vos troupes revêtent des plaques de bronze forgé, renforçant leurs coups au combat.": "Your troops don plates of forged bronze, strengthening their blows in battle.",
	"Forge d'Airain": "Forge of Brass",
	"Coulée du bronze en grand : un Sanctuaire d'Airain peut désormais être bâti pour y enrôler des gardes d'élite.": "Bronze casting on a grand scale: a Sanctuary of Brass can now be built to enlist elite guards.",
	"Rites d'Airain": "Rites of Brass",
	"Un rituel qui lie un serviteur au bronze sacré, faisant de lui un Garde d'Airain — entraînable dans tout bâtiment de troupes.": "A ritual binding a servant to sacred bronze, making him a Brass Guard — trainable in any troop building.",
	"Négoce Ancien": "Ancient Trade",
	"Des routes commerciales avec les enclaves voisines financent l'agrandissement de vos réserves.": "Trade routes with neighboring enclaves fund the expansion of your reserves.",
	"Avènement de l'Âge du Fer": "Dawn of the Iron Age",
	"Le bronze cède la place à un métal plus dur et plus tranchant. Le domaine entre dans l'Âge du Fer.": "Bronze gives way to a harder, sharper metal. The domain enters the Iron Age.",
	"Métallurgie Noire": "Black Metallurgy",
	"Un fer noirci au sang trempe des lames capables de percer n'importe quelle armure.": "Iron blackened with blood tempers blades able to pierce any armor.",
	"Fortification de Fer": "Iron Fortification",
	"Des remparts hérissés de fer : le Bastion de Fer peut désormais être bâti, la plus puissante de vos défenses.": "Ramparts bristling with iron: the Iron Bastion can now be built, the mightiest of your defenses.",
	"Legs de Fer": "Iron Legacy",
	"Votre domaine peut désormais loger bien plus de serviteurs, forgés dans la discipline de l'Âge du Fer.": "Your domain can now house far more servants, forged in the discipline of the Iron Age.",

	# --- Nouveaux bâtiments (Âges de l'Outil/du Bronze/du Fer) ---
	"Fonderie de Fer": "Iron Foundry",
	"Fond le minerai directement dans l'Empire, sans dépendre des gisements de la Carte du monde. Fruit de l'Âge de l'Outil.": "Smelts ore directly within the Empire, no longer relying on World Map deposits. A fruit of the Tool Age.",
	"Sanctuaire d'Airain": "Sanctuary of Brass",
	"Un troisième lieu d'entraînement, où le bronze sacré forge des Gardes d'Airain. Fruit de l'Âge du Bronze.": "A third training ground, where sacred bronze forges Guards of Brass. A fruit of the Bronze Age.",
	"Bastion de Fer": "Iron Bastion",
	"La plus redoutable de vos défenses, hérissée de fer noirci. Fruit de l'Âge du Fer. (Défendra votre domaine contre les raids dans une future mise à jour.)": "The most fearsome of your defenses, bristling with blackened iron. A fruit of the Iron Age. (Will defend your domain against raids in a future update.)",

	# --- Nouvelle unité (Âge du Bronze) ---
	"Garde d'Airain": "Brass Guard",
	"Guerrier lié au bronze sacré par les Rites d'Airain — plus robuste et plus mordant qu'un Thrall.": "A warrior bound to sacred bronze by the Rites of Brass — sturdier and fiercer than a Thrall.",
}


func _ready() -> void:
	_load_language()


func t(key: String) -> String:
	if language == "fr":
		return key
	return String(STRINGS.get(key, key))


func set_language(lang: String) -> void:
	if language == lang:
		return
	language = lang
	_save_language()
	language_changed.emit()


func _save_language() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"language": language}))
		f.close()


func _load_language() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY and parsed.get("language") in ["fr", "en"]:
		language = String(parsed.get("language"))
