class_name DialogueDatabase
extends RefCounted

## Base de données statique des arbres de dialogue. Chaque arbre est un
## Dictionary id_noeud -> {speaker, text, portrait, choices: [{text, next, effects}]}.
## "next" vide ("") termine le dialogue. "portrait" (optionnel) est un chemin
## res:// affiché à côté du texte tant que le noeud courant le renseigne.
## "effects" est une liste de Dictionary appliqués par DialogueRunner (voir
## scripts/ui/hud.gd).
##
## Types d'effets supportés :
##   {"type": "set_flag", "flag": String}
##   {"type": "grant_resource", "resource": "blood"|"bone_dust", "amount": float}
##   {"type": "grant_unit", "unit": String (id d'UnitData), "amount": int} — voir
##     ArmyManager.grant_unit ; ajoute directement à l'armée, sans file
##     d'entraînement ni logement à vérifier (comme la fouille du cimetière
##     d'ouverture — voir empire_view._on_grave_clicked).
##   {"type": "complete_quest", "quest": String}
##   {"type": "accept_guild_quest"} — voir GuildManager.accept_quest ; accepte
##     TOUJOURS le contrat de Guilde identifié par le quest_id passé à
##     Hud.start_dialogue (comme complete_quest, "quest" optionnel en
##     override). Idempotent (voir GuildManager.accept_quest) : rejouer ce
##     même dialogue depuis le Journal des Quêtes ne raccorde pas deux fois
##     la récompense. Le choix "Refuser" correspondant n'a volontairement
##     AUCUN effet : rester sur le tableau jusqu'au renouvellement est déjà
##     le comportement par défaut d'un contrat qu'on n'accepte pas.
##   {"type": "collect_guild_reward"} — voir GuildManager.validate_quest ;
##     dépense l'objectif et accorde la récompense d'un contrat de Guilde
##     déjà pris en charge. Placé UNIQUEMENT sur le choix terminal du nœud
##     "reward" de chaque contrat (voir Hud._rebuild_quest_journal, bouton
##     "Donner..." qui ouvre le dialogue directement sur ce nœud via
##     start_dialogue(..., start_node="reward")) — jamais accordée en
##     silence, toujours remise en main propre par le PNG dans une réplique
##     de remerciement. Le libellé du choix ("Récupérer : ...") est réécrit
##     dynamiquement par Hud._show_dialogue_node d'après GuildQuestData,
##     inutile de détailler le montant dans le texte "choices" ci-dessous.

## Image + cadre ornés déjà fusionnés en un seul asset fourni (voir
## pour_claude/fenetres/cadreprofil.png) — Hud._show_dialogue_node en tient
## compte pour ne PAS lui superposer le cadre doré plat habituel (voir
## UiTheme.portrait_frame_stylebox) ni le recadrer en COVERED comme les
## portraits ordinaires (les pointes du cadre débordent du visage, un
## COVERED les rognerait).
const PORTRAIT_ASHVAEL := "res://assets/images/characters/ashvael_framed.png"

## Toujours le nom complet, sur toutes les fenêtres de dialogue de ce
## personnage — pas seulement la première réplique.
const SPEAKER_ASHVAEL := "Ashvael, Seigneur du Dominion Écarlate"

## Portrait fourni (pour_claude/zones "roi_demon_framed") pour dlg_demon_king_war
## — voir empire_view.gd._on_tech_age_advanced, déclenché à l'Âge de
## l'Argent et de l'Or (TechManager.AGE_NAMES[4]).
const PORTRAIT_DEMON_KING := "res://assets/images/characters/roi_demon_framed.png"
const SPEAKER_DEMON_KING := "Le Roi Démon"

## Portrait fourni (pour_claude/profils) pour dlg_emissary — pas de suffixe
## "_framed" comme PORTRAIT_ASHVAEL/PORTRAIT_DEMON_KING ci-dessus : cette
## image n'a pas de cadre ornemental fusionné dedans, elle reçoit donc le
## cadre doré standard + le recadrage COVERED comme tout portrait ordinaire
## (voir Hud.start_dialogue, "pre_framed").
const PORTRAIT_EMISSARY := "res://assets/images/characters/emissaire_valombre.png"

const DATA := {
	# ---------------------------------------- cimetière d'ouverture --
	# Voir empire_view.gd._spawn_graveyard/_on_grave_clicked : joué avant
	# même dlg_intro, sur le cimetière planté au tout début d'une nouvelle
	# partie. dlg_tomb_call n'a NI "speaker" NI "portrait" (voir
	# Hud._show_dialogue_node : les deux champs absents désactivent
	# silencieusement le nom et le portrait) — volontairement impersonnel,
	# comme une didascalie plutôt qu'une réplique.
	"dlg_tomb_call": {
		"start": {
			"text": "Le silence des ténèbres enveloppe ce lieu depuis des siècles.\nUn tombeau se dresse, scellé, en tête des rangées de pierres tombales.\nOuvrez-le.",
			"choices": [
				{"text": "Approchons.", "next": ""},
			],
		},
	},
	"dlg_awakening": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Mes paupières se déchirent sur un ciel que je ne reconnais plus.\nDes siècles de sommeil pèsent encore dans chacun de mes os.\nAutour de moi, la terre elle-même se soulève : mes hommes, mes fidèles, dorment encore sous ces pierres, comme je dormais moi-même.",
			"choices": [
				{"text": "Réveille-les.", "next": "fouille"},
			],
		},
		"fouille": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Fouillez chaque tombe : le sang et les ossements qu'elles referment nous nourriront, et certains de mes fidèles s'y trouvent encore, prêts à se relever à mes côtés.",
			"choices": [
				{"text": "Que la fouille commence.", "next": ""},
			],
		},
	},
	"dlg_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Les ténèbres se déchirent... et avec elles, ma mémoire.\nDes siècles ont passé depuis que mon sang a scellé cette terre.\nValombre et les siens ont fini par oublier le nom de leur maître.\nJe suis Ashvael.\nCe sol m'appartient, et je viens en réclamer chaque pierre, chaque goutte de sang.",
			"choices": [
				{"text": "Parle-moi de ce monde.", "next": "lore"},
			],
		},
		"lore": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Ce royaume se nourrit de Sang et d'Os, les essences qui forgent nos thralls et nos rites.\nMais la chair seule ne bâtit rien : il faut aussi le Bois des forêts, la Pierre des carrières et le Fer des gisements, arrachés à la terre par nos serviteurs envoyés au-delà de nos murs.",
			"choices": [
				{"text": "Quels sont les dangers qui nous guettent ?", "next": "enjeux"},
			],
		},
		"enjeux": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "D'autres seigneurs et des villages humains convoitent ces terres.\nChaque camp soumis nourrit notre Dominion d'un sang neuf ; chaque forêt et chaque carrière laissée sans garde profite à nos rivaux.\nNotre survie dépend de notre expansion : plus notre Trône grandira, plus nos thralls et nos rites gagneront en puissance.",
			"choices": [
				{"text": "Comment dois-je asseoir mon pouvoir ?", "next": "tutoriel"},
			],
		},
		"tutoriel": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Avant toute chose, il nous faut un siège digne de ce nom.\nOuvrez l'onglet Bâtiments, cherchez la rubrique Production : vous y trouverez le Trône.\nPlacez-le où bon vous semble dans votre Empire — c'est de lui que naîtra toute notre puissance.",
			"choices": [
				{
					"text": "Le Dominion Écarlate va renaître.",
					"next": "",
					"effects": [
						{"type": "set_flag", "flag": "intro_done"},
					],
				},
			],
		},
	},
	"dlg_throne_reminder": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Le Trône attend toujours d'être dressé.\nOuvrez l'onglet Bâtiments, rubrique Production, et placez-le où bon vous semble dans votre Empire.",
			"choices": [
				{"text": "Compris.", "next": ""},
			],
		},
	},
	"dlg_blood_well_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Le sang qui a coulé sur ces terres persiste encore, prisonnier du sol.\nOuvrez l'onglet Bâtiments, rubrique Production, et faites ériger un Puits de Sang : il en extraira l'essence en continu, jour après jour, sans qu'aucune main n'ait à le presser.",
			"choices": [
				{
					"text": "Un puits sans fond. Qu'il en soit ainsi.",
					"next": "",
					# Voir QuestManager.tutorial_required_building_id : le Puits de
					# Sang ne doit apparaître dans le tiroir Bâtiments qu'UNE FOIS
					# ce dialogue refermé, pas dès la pose du Trône (demandé).
					"effects": [{"type": "set_flag", "flag": "blood_well_intro_seen"}],
				},
			],
		},
	},
	"dlg_sanctuary_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Le sang seul ne suffira pas : nos rites exigent aussi des ossements.\nDe vieux os dorment par milliers sous ce domaine, depuis bien avant mon propre sommeil.\nOuvrez l'onglet Bâtiments, rubrique Production, et faites ériger un Charnier Ancestral : il les exhumera pour nous, sans relâche.",
			"choices": [
				{
					"text": "Que les morts nous nourrissent encore.",
					"next": "",
					"effects": [{"type": "set_flag", "flag": "sanctuary_intro_seen"}],
				},
			],
		},
	},
	"dlg_crypt_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Ce puits nous nourrit, mais le sang seul ne bâtit pas une armée.\nIl nous faut des mains — des thralls, arrachés à la mort et rendus à notre service.\nOuvrez l'onglet Bâtiments, rubrique Militaire, et faites ériger une Crypte des Thralls : c'est là qu'ils s'éveilleront.",
			"choices": [
				{
					"text": "Que les morts se relèvent.",
					"next": "",
					"effects": [{"type": "set_flag", "flag": "crypt_intro_seen"}],
				},
			],
		},
	},
	"dlg_first_thralls_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "La Crypte est prête.\nOrdonnez-y l'exhumation de vos premiers thralls — mais prenez garde : chaque âme arrachée à la terre exige un logement.\nDépassez la capacité de vos catacombes, et le mécontentement du peuple rongera le rendement de tout le Dominion.",
			"choices": [
				{"text": "Qu'ils se lèvent, mais avec mesure.", "next": ""},
			],
		},
	},
	"dlg_guild_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Le sang et l'os ne suffisent pas à tout bâtir : le savoir a lui aussi un prix.\nOuvrez l'onglet Bâtiments, rubrique Production, et faites ériger une Guilde des Aventuriers — les émissaires des peuples voisins y déposeront leurs suppliques, et sauront récompenser vos faveurs de Technologie, cette essence qui nourrit nos recherches.",
			"choices": [
				{
					"text": "Que la Guilde ouvre ses portes.",
					"next": "",
					"effects": [{"type": "set_flag", "flag": "guild_intro_seen"}],
				},
			],
		},
	},
	"dlg_guild_contract_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "La Guilde se dresse, mais une porte ouverte ne sert à rien si nul n'y entre.\nUn premier suppliant attend déjà : une invasion de rats chez un fermier de Valombre. Un contrat aussi modeste ne mérite pas qu'on hésite.\nRendez-vous à la Guilde, acceptez ce contrat.",
			"choices": [
				{"text": "Voyons ce que ces rats nous rapportent.", "next": "validate"},
			],
		},
		"validate": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Un thrall suffira à convaincre ces bêtes de déguerpir — vous en avez déjà bien assez sous la main.\nUne fois le contrat accepté, ouvrez le Journal des Quêtes : vous pourrez y valider le contrat et en réclamer la récompense dès que sa condition sera remplie.",
			"choices": [
				{"text": "Compris.", "next": ""},
			],
		},
	},
	"dlg_research_tech_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Ce contrat honoré nous a valu un point de Technologie — la première pierre d'un savoir bien plus vaste.\nOuvrez l'Arbre des Technologies et faites-en usage : chaque recherche renforce le Dominion tout entier, à sa manière.",
			"choices": [
				{
					"text": "Que le savoir serve notre cause.",
					"next": "",
					# Voir empire_view._refresh_tutorial_highlight : le contour animé
					# du bouton Technologies ne doit apparaître qu'UNE FOIS ce
					# dialogue refermé, pas dès la validation du contrat de Guilde
					# qui le précède (demandé).
					"effects": [{"type": "set_flag", "flag": "research_tech_intro_seen"}],
				},
			],
		},
	},
	"dlg_send_gather_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Nos coffres ne suffiront jamais à eux seuls : bois, pierre et fer attendent au-delà de nos murs.\nOuvrez la Carte du Monde et envoyez une troupe vers une forêt, une carrière ou un gisement — elle y récoltera sans relâche tant qu'elle y restera postée.\nLe veilleur Osric vous attend aussi à la Guilde. Écoutez sa requête : ce qu'il a trouvé au fond de son puits pourrait financer notre prochaine recherche.",
			"choices": [
				{
					"text": "Envoyons nos serviteurs battre la contrée.",
					"next": "",
					# Voir empire_view._refresh_tutorial_highlight : le contour animé
					# du bouton Carte du monde ne doit apparaître qu'UNE FOIS ce
					# dialogue refermé, pas dès la recherche de la première
					# technologie qui le précède (demandé).
					"effects": [{"type": "set_flag", "flag": "send_gather_intro_seen"}],
				},
			],
		},
	},
	"dlg_send_scout_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Certains campements dissimulent encore leur identité et leurs forces à nos yeux.\nUn unique thrall envoyé en éclaireur suffit à percer ce voile : dès son arrivée, le nom, le niveau et les défenses du lieu nous seront révélés — sans qu'il soit besoin d'y risquer une armée entière.",
			"choices": [
				{"text": "Envoyons un éclaireur.", "next": ""},
			],
		},
	},

	# ------------------------------- apartés d'Ashvael (bâtiments, hors chaîne linéaire) --
	# Voir empire_view.BUILDING_TUTORIAL_DIALOGUES : déclenchés à la PREMIÈRE
	# pose de leur(s) bâtiment(s), au-delà de "L'Éclaireur" qui clôt la chaîne
	# ci-dessus — de simples apartés explicatifs, sans quête ni bannière.
	"dlg_storage_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Nos caves débordent déjà, et pourtant nous continuons d'amasser.\nCe bâtiment relève le plafond de certaines réserves — jamais toutes à la fois, chacun les siennes. Sans lui, tout surplus de récolte se perd, aussi vite gagné qu'évaporé.",
			"choices": [
				{"text": "Que nos caves s'élargissent.", "next": ""},
			],
		},
	},
	"dlg_defense_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Ce que nous bâtissons attire des regards moins bienveillants que le mien.\nUn bâtiment de défense frappe seul, sans qu'un ordre ne soit nécessaire, quiconque s'aventure trop près de nos murs — et une garnison qui y est postée lui prête ses propres forces, coups et endurance compris.",
			"choices": [
				{"text": "Que nul n'approche sans en payer le prix.", "next": ""},
			],
		},
	},
	"dlg_transformation_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Le bois brut, la pierre informe : de simples promesses, tant qu'une main ne les a pas façonnées.\nCe bâtiment consomme une ressource pour en produire une autre, plus raffinée — utile à ce qu'aucun puits ni carrière ne saurait fournir tel quel.",
			"choices": [
				{"text": "Que la matière brute devienne œuvre.", "next": ""},
			],
		},
	},
	"dlg_staffed_production_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Un lieu béni ne travaille pas seul : il lui faut des mains pour recueillir ce qu'il offre.\nAssignez-y au moins un serviteur — sans cela, il restera muet, quelle que soit la bénédiction qui pèse sur cette terre.",
			"choices": [
				{"text": "Qu'on lui envoie des mains.", "next": ""},
			],
		},
	},
	"dlg_housing_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Nos catacombes s'entassent déjà de thralls sans toit.\nCe lieu leur offre un repos que la Crypte seule ne peut fournir, et repousse d'autant le seuil au-delà duquel leur mécontentement ronge le rendement de tout le Dominion.",
			"choices": [
				{"text": "Qu'ils reposent enfin.", "next": ""},
			],
		},
	},
	"dlg_blood_altar_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Le sang de nos ennemis n'est pas tous égal : certains en portent une essence que nulle veine commune ne referme.\nCet autel distille, par rituel, l'un des Sangs spéciaux qui donnent forme à nos créatures les plus étranges — plus l'essence convoitée est redoutable, plus le rituel qui l'invoque se paie cher, et prend son temps.",
			"choices": [
				{"text": "Que le rituel commence.", "next": ""},
			],
		},
	},
	"dlg_sacrifice_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Un autel de pierre noire, dressé sans qu'on me l'ait demandé.\nRendre un serviteur au néant m'en restitue la moitié du prix payé — mais la Population, elle, ne s'en relève jamais. Un choix qui ne se prend pas à la légère, et qui ne se reprend pas non plus.",
			"choices": [
				{"text": "Qu'il ne serve qu'en dernier recours.", "next": ""},
			],
		},
	},
	"dlg_summoning_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Voici l'aboutissement de tout ce que nous avons arraché à cette terre : Mithril, Obsidienne, Adamantine — de quoi ouvrir un cercle que nul thrall ne saurait franchir sans y être invoqué.\nCe qui en émergera ne devra rien à la Crypte : ni sang ni os n'y sont pour rien, seule la matière la plus rare compte ici.",
			"choices": [
				{"text": "Que le cercle s'ouvre.", "next": ""},
			],
		},
	},
	"dlg_thrall_arena_intro": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Un thrall n'est qu'une ébauche. Ici, il peut devenir davantage.\nConsommez un Thrall libre de votre armée et le Sang spécial qui lui correspond : il en ressortira Ascendant, plus fort — et, plus tard encore, un Ascendant pourra à son tour s'élever en Seigneur Thrall. Ni l'un ni l'autre n'a besoin d'être assigné ici pour évoluer : il suffit qu'il attende, libre, quelque part dans le Dominion.",
			"choices": [
				{"text": "Que les plus dignes s'élèvent.", "next": ""},
			],
		},
	},

	# --------------------------- premières rencontres (unités, hors chaîne linéaire) --
	# Voir empire_view.UNIT_TUTORIAL_DIALOGUES : déclenchés dès que le joueur
	# POSSÈDE une première unité d'un type donné (pas à la pose du bâtiment
	# qui l'entraîne, voir son commentaire) — l'unité parle ici pour
	# elle-même (demandé : "réutiliser... des unités du joueur"), pas Ashvael.
	"dlg_garde_dairain_first": {
		"start": {
			"speaker": "Garde d'Airain",
			"portrait": "res://assets/images/units/garde_dairain.png",
			"text": "Le bronze sacré a fondu dans mes veines, Seigneurie.\nJe tiendrai la ligne que vous m'assignerez, aussi longtemps qu'il le faudra — un Thrall à mes côtés se bat déjà avec moins de crainte.",
			"choices": [
				{"text": "Tiens-la, alors.", "next": ""},
			],
		},
	},
	"dlg_loup_garou_first": {
		"start": {
			"speaker": "Loup-Garou",
			"portrait": "res://assets/images/units/loup_garou.png",
			"text": "*Un grondement, plus qu'une réponse.*\nLa pleine lune ne me quitte plus. Je chasse mieux en meute nombreuse de Thralls — mais qu'on n'attende pas de moi que je vole aux côtés d'une Ailenoire : mon instinct la terrifie autant qu'il me presse.",
			"choices": [
				{"text": "Chasse, alors — à ta manière.", "next": ""},
			],
		},
	},
	"dlg_banshee_first": {
		"start": {
			"speaker": "Banshee",
			"portrait": "res://assets/images/units/banshee.png",
			"text": "Mon cri porte plus loin que n'importe quelle lame, Seigneurie.\nProtégée par la carrure d'un Garde d'Airain, je frappe sans relâche à distance — mais approchez un Loup-Garou déchaîné, et ma voix se brise dans ma gorge.",
			"choices": [
				{"text": "On veillera à t'épargner sa proximité.", "next": ""},
			],
		},
	},
	"dlg_nightwing_first": {
		"start": {
			"speaker": "Ailenoire",
			"portrait": "res://assets/images/units/nightwing.png",
			"text": "Valombre m'a donné des ailes, que je le doive au sang versé ou épargné.\nJe frappe les défenses ennemies bien avant qu'elles ne me voient venir — le ciel m'appartient, où nul thrall au sol ne peut me suivre.",
			"choices": [
				{"text": "Vole, et guette pour nous.", "next": ""},
			],
		},
	},
	"dlg_silver_reaper_first": {
		"start": {
			"speaker": "Faucheur d'Argent",
			"portrait": "res://assets/images/units/silver_reaper.png",
			"text": "L'Argent ne se laisse pas arracher par n'importe quelle main, Seigneurie.\nSeul mon ordre sait l'extraire sans le corrompre — envoyez-moi sur un gisement d'Argent, et lui seul, pour qu'il rende enfin ce qu'il recèle.",
			"choices": [
				{"text": "Va, et fais-le céder.", "next": ""},
			],
		},
	},
	"dlg_gold_warden_first": {
		"start": {
			"speaker": "Gardien de l'Or",
			"portrait": "res://assets/images/units/gold_warden.png",
			"text": "L'Or dort sous cette terre depuis plus longtemps que votre lignée, Seigneurie.\nMoi seul sais le réveiller sans qu'il ne se dérobe — un gisement d'Or attend, quelque part, ma seule main.",
			"choices": [
				{"text": "Réveille-le, alors.", "next": ""},
			],
		},
	},
	"dlg_thrall_ascendant_first": {
		"start": {
			"speaker": "Thrall Ascendant",
			"portrait": "res://assets/images/units/thrall_ascendant.png",
			"text": "Je me souviens d'avoir été moindre, Seigneurie — un thrall parmi tant d'autres, avant le rituel.\nCe que je suis devenu ne redescendra plus. Et si l'Arène le juge digne, je pourrais m'élever encore, en Seigneur Thrall.",
			"choices": [
				{"text": "Tu n'as fait que commencer.", "next": ""},
			],
		},
	},
	"dlg_summon_first": {
		"start": {
			"speaker": SPEAKER_ASHVAEL,
			"portrait": PORTRAIT_ASHVAEL,
			"text": "Voilà donc ce que le Cercle d'Invocation nous a offert.\nCette créature ne doit rien à la Crypte, rien aux catacombes — seule la matière la plus rare de ce monde l'a fait naître. Elle ne ressemble à rien de ce que nous avons levé jusqu'ici.",
			"choices": [
				{"text": "Que sa puissance serve le Dominion.", "next": ""},
			],
		},
	},

	"dlg_emissary": {
		"start": {
			"speaker": "Émissaire de Valombre",
			"portrait": PORTRAIT_EMISSARY,
			"text": "Ma Seigneurie... Nous venons de Valombre, au pied de vos terres.\nLe village entier attend votre jugement.",
			"choices": [
				{"text": "Drainer le village jusqu'à la dernière goutte.", "next": "drain"},
				{"text": "Épargner le village et en faire des thralls loyaux.", "next": "spare"},
			],
		},
		"drain": {
			"speaker": "Vous",
			"text": "Vos thralls déferlent sur Valombre avant l'aube.\nIl ne reste que le silence, et une réserve de sang à faire déborder vos cuves.",
			"choices": [
				{
					"text": "Ainsi soit-il.",
					"next": "",
					"effects": [
						{"type": "set_flag", "flag": "village_drained"},
						{"type": "grant_resource", "resource": "blood", "amount": 300},
						{"type": "complete_quest", "quest": "quest_emissary"},
					],
				},
			],
		},
		"spare": {
			"speaker": "Vous",
			"text": "Vous épargnez Valombre.\nEn échange de leur vie, ses habitants jurent une fidélité éternelle — plusieurs d'entre eux se livrent d'eux-mêmes à vos crocs, prêts à servir comme thralls.",
			"choices": [
				{
					"text": "Qu'il en soit ainsi.",
					"next": "",
					"effects": [
						{"type": "set_flag", "flag": "village_spared"},
						{"type": "grant_resource", "resource": "bone_dust", "amount": 200},
						{"type": "grant_unit", "unit": "thrall", "amount": 5},
						{"type": "complete_quest", "quest": "quest_emissary"},
					],
				},
			],
		},
	},

	# ---------------------------------- déclaration de guerre (Roi Démon) --
	# Déclenché par empire_view.gd._on_tech_age_advanced dès que le joueur
	# atteint l'Âge de l'Argent et de l'Or (voir TechManager.AGE_NAMES[4]) :
	# son Empire (voir DemonKingMarker) apparaît de son côté sur la Carte du
	# monde, en haut, dès le prochain chargement de celle-ci (voir
	# world_map_controller._maybe_spawn_demon_king). Purement narratif à ce
	# stade — le flag posé au dernier choix n'est consommé nulle part ici,
	# voir dlg_demon_king_confrontation ci-dessous (suite directe de cette
	# histoire, à l'Âge suivant) pour la quête de confrontation finale promise.
	"dlg_demon_king_war": {
		"start": {
			"speaker": SPEAKER_DEMON_KING,
			"portrait": PORTRAIT_DEMON_KING,
			"text": "Vampire.\nTon nom a fini par franchir les Cendres qui bordent mon royaume.\nL'Argent et l'Or que tu arraches désormais à cette terre m'appartenaient avant même que ton sang ne la souille.\nJe ne viens pas négocier : je viens t'annoncer ta fin.",
			"choices": [
				{"text": "Qu'il vienne, alors. J'attendrai.", "next": "warning"},
			],
		},
		"warning": {
			"speaker": SPEAKER_DEMON_KING,
			"portrait": PORTRAIT_DEMON_KING,
			"text": "Mes légions s'agitent déjà aux confins de ce monde — regarde vers le nord, et tu les verras remuer.\nProfite de ce répit : il ne durera pas.",
			"choices": [
				{
					"text": "Le Dominion Écarlate ne pliera devant personne.",
					"next": "",
					"effects": [
						{"type": "set_flag", "flag": "demon_king_war_declared"},
					],
				},
			],
		},
	},

	# ------------------------------- confrontation finale (Roi Démon) --
	# Déclenché par empire_view.gd._on_tech_age_advanced dès que le joueur
	# atteint l'Âge des Reliques Primordiales (voir TechManager.AGE_NAMES[5],
	# la dernière Ère) — suite directe de dlg_demon_king_war ci-dessus. Le
	# flag posé au dernier choix (voir DemonKingMarker.can_configure_assault)
	# est ce qui rend le Roi Démon RÉELLEMENT attaquable : sa seule présence
	# sur la Carte depuis l'Âge précédent ne suffit pas (demandé, suite à
	# l'audit : une petite série narrative dédiée doit conclure avant le
	# combat, pas seulement la progression technologique).
	"dlg_demon_king_confrontation": {
		"start": {
			"speaker": SPEAKER_DEMON_KING,
			"portrait": PORTRAIT_DEMON_KING,
			"text": "Ainsi, tu as fini par tout apprendre de ce monde qu'il te restait à apprendre.\nLes Reliques Primordiales elles-mêmes n'ont plus de secret pour ta soif.\nQu'espères-tu, vampire ? Que le savoir suffise là où le sang doit couler ?",
			"choices": [
				{"text": "Le savoir n'était qu'un chemin. Le sang en sera la fin.", "next": "resolve"},
			],
		},
		"resolve": {
			"speaker": "Vous",
			"text": "Vos légions sont prêtes. Vos catacombes débordent d'un sang qui n'attend qu'à être versé une dernière fois.\nIl est temps de marcher sur le Royaume du Roi Démon lui-même.",
			"choices": [
				{
					"text": "Rassembler l'armée et marcher sur son trône.",
					"next": "",
					"effects": [
						{"type": "set_flag", "flag": "demon_king_confrontation_ready"},
						# Explicite (voir dlg_emissary pour le même principe)
						# plutôt que de compter sur le repli _dialogue_quest_id
						# de Hud._on_dialogue_choice : ce dialogue peut être
						# ouvert soit automatiquement (voir empire_view.
						# _on_tech_age_advanced, quest_id déjà renseigné),
						# soit depuis le Journal des Quêtes ("Parler",
						# quest_demon_king_confrontation.tres) — l'effet
						# explicite garantit que la quête se termine dans les
						# deux cas, sans dépendre de LEQUEL des deux chemins a
						# été emprunté.
						{"type": "complete_quest", "quest": "quest_demon_king_confrontation"},
					],
				},
			],
		},
	},

		# ------------------------------------------- contrats de la Guilde --
		# Un arbre par GuildQuestData (voir data/guild_quests/*.tres) : se
		# termine toujours par un choix "Accepter" (effet accept_guild_quest)
		# et un choix "Refuser" (aucun effet, voir le commentaire sur les
		# types d'effets en tête de fichier).
		"dlg_guild_q_rats": {
			"start": {
				"speaker": "Aldric, fermier de Valombre",
				"portrait": "res://assets/images/guild_npcs/rat_infestation.png",
				"text": "Ma Seigneurie... pardonnez le dérangement.\nDes rats gros comme des chiens rôdent dans ma cave depuis la nouvelle lune.\nJe jure qu'ils chuchotent mon nom entre deux grattements.",
				"choices": [
					{"text": "Des rats qui parlent ? Voyons cela.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Aldric, fermier de Valombre",
				"portrait": "res://assets/images/guild_npcs/rat_infestation.png",
				"text": "Débarrassez-moi d'eux, ou dites-moi au moins ce qu'ils veulent.\nJe n'ai que peu à offrir, mais un peu de sang de rat contient parfois plus de secrets qu'on ne croit.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Aldric, fermier de Valombre",
				"portrait": "res://assets/images/guild_npcs/rat_infestation.png",
				"text": "Silence total, Seigneur ! Plus un couinement dans ma cave.\nJe ne sais pas ce que vos services leur ont fait, et honnêtement... je préfère ne pas savoir.\nTenez, comme convenu.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_goat": {
			"start": {
				"speaker": "Une veuve du hameau",
				"portrait": "res://assets/images/guild_npcs/missing_goat.png",
				"text": "Grenouille a disparu.\nMa chèvre, Seigneur, pas une bête d'élevage — ma seule compagnie depuis que mon mari repose sous votre terre.\nElle a filé vers la forêt hantée hier soir.",
				"choices": [
					{"text": "Une chèvre. Bien.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Une veuve du hameau",
				"portrait": "res://assets/images/guild_npcs/missing_goat.png",
				"text": "Ramenez-la-moi, ou ramenez-moi la certitude de sa fin — je prierai pour l'une ou l'autre.\nJ'ai peu de biens, mais je connais des chants qu'on ne trouve plus dans aucun livre.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Une veuve du hameau",
				"portrait": "res://assets/images/guild_npcs/missing_goat.png",
				"text": "Vous l'avez retrouvée... ou peut-être pas, allez savoir avec ce regard que vous avez.\nQuoi qu'il en soit, une promesse reste une promesse.\nRecevez ceci avec ma gratitude.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_orc": {
			"start": {
				"speaker": "Chef de guerre Gorrath",
				"portrait": "res://assets/images/guild_npcs/orc_tribute.png",
				"text": "Vampire.\nJe ne suis pas venu ramper.\nMes ennemis sont aussi les tiens — je le sens à l'odeur de tes terres.\nJe propose une trêve armée, le temps d'un raid.",
				"choices": [
					{"text": "Une trêve. Parle.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Chef de guerre Gorrath",
				"portrait": "res://assets/images/guild_npcs/orc_tribute.png",
				"text": "Bénis mon prochain assaut de ton silence — ne lève pas un seul thrall contre moi tant qu'il dure — et je partagerai le sang versé.\nUn guerrier orc ne mendie pas deux fois.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Chef de guerre Gorrath",
				"portrait": "res://assets/images/guild_npcs/orc_tribute.png",
				"text": "Le raid s'est déroulé sans que ton ombre ne s'y mêle.\nGorrath tient parole, vampire.\nPrends ta part, et que nos routes ne se croisent plus que par nécessité.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_elf": {
			"start": {
				"speaker": "Archiviste Sylwen",
				"portrait": "res://assets/images/guild_npcs/elf_archive.png",
				"text": "Seigneur Ashvael.\nJe sais ce que vous êtes, et je viens quand même : des tomes plus vieux que votre sommeil dorment sous les racines d'un chêne millénaire.\nL'humidité les efface, lentement.",
				"choices": [
					{"text": "Des tomes anciens t'inquiètent plus que moi ?", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Archiviste Sylwen",
				"portrait": "res://assets/images/guild_npcs/elf_archive.png",
				"text": "Le savoir survit à toute peur, Seigneur.\nFaites-les extraire et mettre à l'abri, et mon peuple vous ouvrira une part de ce qu'ils contiennent.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Archiviste Sylwen",
				"portrait": "res://assets/images/guild_npcs/elf_archive.png",
				"text": "Les tomes reposent maintenant à l'abri de l'humidité, grâce à vous.\nMême un seigneur des ténèbres peut servir la mémoire du monde, semble-t-il.\nVoici la part que je vous avais promise.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_dwarf": {
			"start": {
				"speaker": "Maître-forgeron Bordrek",
				"portrait": "res://assets/images/guild_npcs/dwarf_forge.png",
				"text": "J'ai promis une lame à un client qui n'attend pas — et qui n'attend certainement pas un vampire non plus, remarquez.\nIl me manque du fer, et le temps presse plus que d'habitude.",
				"choices": [
					{"text": "Un forgeron pressé. Continue.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Maître-forgeron Bordrek",
				"portrait": "res://assets/images/guild_npcs/dwarf_forge.png",
				"text": "Fournissez-moi de quoi tenir mes forges allumées, et je vous garantis que la prochaine lame sortie de mon enclume portera votre marque, que ça plaise ou non à mon client.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Maître-forgeron Bordrek",
				"portrait": "res://assets/images/guild_npcs/dwarf_forge.png",
				"text": "Mes forges rugissent de nouveau, le client aura sa lame à temps.\nUn nain n'oublie jamais une dette, vampire ou pas.\nVoici votre dû.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_witch": {
			"start": {
				"speaker": "La sorcière Morgweth",
				"portrait": "res://assets/images/guild_npcs/witch_ingredients.png",
				"text": "Oh, ne prenez pas cet air méfiant, Seigneur — venant de VOUS, c'est presque insultant.\nJ'ai simplement besoin d'une chose.\nUne petite chose.\nQue je préfère ne pas nommer à voix haute.",
				"choices": [
					{"text": "Tu m'intrigues. Vas-y.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "La sorcière Morgweth",
				"portrait": "res://assets/images/guild_npcs/witch_ingredients.png",
				"text": "Disons que ce n'est « presque » pas illégal, même sur vos terres.\nAidez-moi, et je vous devrai une faveur qu'un vampire trouvera, je pense, du meilleur goût.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "La sorcière Morgweth",
				"portrait": "res://assets/images/guild_npcs/witch_ingredients.png",
				"text": "Oh, parfait, absolument parfait.\nNe me demandez pas ce que j'en fais, ce serait... indélicat.\nUne faveur en vaut une autre, tenez.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_undead": {
			"start": {
				"speaker": "Un mort-vivant égaré",
				"portrait": "res://assets/images/guild_npcs/undead_confused.png",
				"text": "...Seigneur ? On m'a dit que vous saviez peut-être.\nJe me suis relevé il y a trois jours, sans souvenir, sans instructions.\nJe... que suis-je censé faire, exactement ?",
				"choices": [
					{"text": "Une question légitime, pour une fois.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Un mort-vivant égaré",
				"portrait": "res://assets/images/guild_npcs/undead_confused.png",
				"text": "Donnez-moi une tâche, n'importe laquelle, et je la ferai avec un dévouement que même un vivant vous envierait.\nJ'ai... beaucoup de temps devant moi, semble-t-il.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Un mort-vivant égaré",
				"portrait": "res://assets/images/guild_npcs/undead_confused.png",
				"text": "J'ai... fait la tâche. Je crois.\nC'était étrangement satisfaisant, pour quelqu'un qui ne respire plus.\nMerci, Seigneur. Voici ce que j'ai trouvé en échange.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_saurien": {
			"start": {
				"speaker": "Chasseresse Sszaia",
				"portrait": "res://assets/images/guild_npcs/lizard_eggs.png",
				"text": "Sssseigneur des ombres.\nUn nid, le mien, menacé par des pillards des marais avant la prochaine lune.\nJe ne demande pas votre pitié — seulement votre force, pour une nuit.",
				"choices": [
					{"text": "Une nuit de garde. Continue.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Chasseresse Sszaia",
				"portrait": "res://assets/images/guild_npcs/lizard_eggs.png",
				"text": "Protégez le nid jusqu'à l'aube, et mon clan se souviendra que le Dominion Écarlate honore ses trêves.\nCe n'est pas rien, chez les miens.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Chasseresse Sszaia",
				"portrait": "res://assets/images/guild_npcs/lizard_eggs.png",
				"text": "Le nid a survécu à la nuit. Les œufs écloront.\nMon clan n'oubliera pas ce geste, vampire.\nAcceptez ceci, en signe de respect.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_werewolf": {
			"start": {
				"speaker": "Le solitaire Kael",
				"portrait": "res://assets/images/guild_npcs/werewolf_moon.png",
				"text": "Je ne viens pas souvent parmi les vôtres, Seigneur.\nMais certaines nuits, sous la pleine lune, je perds tout contrôle — et je préfère le perdre enchaîné qu'au milieu d'un village.",
				"choices": [
					{"text": "Tu demandes qu'on t'enferme toi-même ?", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le solitaire Kael",
				"portrait": "res://assets/images/guild_npcs/werewolf_moon.png",
				"text": "Enchaînez-moi avant le coucher du soleil, libérez-moi au matin.\nEn échange, prenez ce que la bête laisse derrière elle — elle n'en a plus l'usage.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le solitaire Kael",
				"portrait": "res://assets/images/guild_npcs/werewolf_moon.png",
				"text": "Je me souviens de peu de choses de cette nuit. C'est déjà ça.\nPersonne n'a été blessé, et c'est tout ce qui compte.\nPrenez ce que la bête a laissé derrière elle.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_demon": {
			"start": {
				"speaker": "L'émissaire Vorrhak",
				"portrait": "res://assets/images/guild_npcs/demon_contract.png",
				"text": "Ashvael.\nNous nous connaissons de réputation, vous et moi.\nJ'apporte un contrat — les termes sont écrits dans une langue qui saigne légèrement quand on la lit.\nPurement esthétique, je vous assure.",
				"choices": [
					{"text": "Un contrat de démon. Voyons les clauses.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "L'émissaire Vorrhak",
				"portrait": "res://assets/images/guild_npcs/demon_contract.png",
				"text": "Rendez-moi un service — la nature exacte importe peu, disons — et je vous enseignerai une part de ce que mes maîtres savent des rouages du monde.\nSignez, ou ne signez pas.\nJe ne suis pas pressé.\nJ'ai l'éternité.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "L'émissaire Vorrhak",
				"portrait": "res://assets/images/guild_npcs/demon_contract.png",
				"text": "Le service a été rendu. Je le sens, quelque part dans les rouages.\nVous ne saurez jamais exactement ce que vous avez fait, et c'est très bien ainsi.\nVoici ma part du marché.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_thrall": {
			"start": {
				"speaker": "L'un de vos propres thralls",
				"portrait": "res://assets/images/guild_npcs/thrall_complaint.png",
				"text": "Maître... je sais que je vous appartiens corps et non-âme, mais je dois dire quelque chose.\nLes horaires.\nIls sont... déraisonnables, même pour un mort.",
				"choices": [
					{"text": "Un thrall qui se plaint. Une première.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "L'un de vos propres thralls",
				"portrait": "res://assets/images/guild_npcs/thrall_complaint.png",
				"text": "Accordez-moi ne serait-ce qu'une nuit de repos par lune, et je vous jure une loyauté encore plus... enthousiaste qu'elle ne l'est déjà.\nCe qui, techniquement, n'était pas une option refusée jusqu'ici.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "L'un de vos propres thralls",
				"portrait": "res://assets/images/guild_npcs/thrall_complaint.png",
				"text": "Cette nuit de repos... c'était la meilleure décision que vous ayez prise depuis mon exhumation.\nJe retourne au travail avec un enthousiasme presque suspect.\nTenez, un petit quelque chose trouvé en chemin.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_caravan": {
			"start": {
				"speaker": "Le marchand Bertaux",
				"portrait": "res://assets/images/guild_npcs/human_caravan.png",
				"text": "Seigneur du Dominion... je traverse vos terres avec une cargaison de pierre, direction le sud.\nJe crains les bandits bien plus que votre réputation, ce qui, je le reconnais, en dit long sur les bandits.",
				"choices": [
					{"text": "Une escorte, donc.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le marchand Bertaux",
				"portrait": "res://assets/images/guild_npcs/human_caravan.png",
				"text": "Accompagnez ma caravane jusqu'à la lisière de vos terres, et je partagerai volontiers une part de mon chargement.\nMieux vaut perdre un peu de pierre que toute la cargaison.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le marchand Bertaux",
				"portrait": "res://assets/images/guild_npcs/human_caravan.png",
				"text": "Pas un bandit à l'horizon. Votre réputation a fait tout le travail, en fin de compte.\nUne caravane intacte, c'est plus rare que vous ne le pensez.\nVoici votre part de la cargaison.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_gravedigger": {
			"start": {
				"speaker": "Le fossoyeur Renfrow",
				"portrait": "res://assets/images/guild_npcs/gravedigger_bones.png",
				"text": "Seigneur... je creuse depuis l'aube et je n'ai plus une planche à clouer.\nLes familles n'aiment pas qu'on jette leurs morts à même la terre. Moi non plus, remarquez.",
				"choices": [
					{"text": "Un fossoyeur à court de bois. Continue.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le fossoyeur Renfrow",
				"portrait": "res://assets/images/guild_npcs/gravedigger_bones.png",
				"text": "Donnez-moi de quoi finir mes caisses, et je vous revaudrai ça en os — j'en déterre plus que je n'en sais faire.\nCe cimetière ne manque de rien, sauf de patience.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le fossoyeur Renfrow",
				"portrait": "res://assets/images/guild_npcs/gravedigger_bones.png",
				"text": "Chaque défunt a sa boîte, cette nuit. Vous ne devinerez jamais combien de familles dorment mieux pour ça.\nTenez. Ramassé en creusant — mieux dans vos mains que sous mes ongles.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_banshee": {
			"start": {
				"speaker": "Une banshee sans nom",
				"portrait": "res://assets/images/guild_npcs/banshee_wail.png",
				"text": "Vous m'entendez, n'est-ce pas ? Tout le monde m'entend, mais personne ne reste.\nJe hurle un nom que j'ai oublié. Je hurlerai jusqu'à me le rappeler.",
				"choices": [
					{"text": "Continuez. Je vous écoute.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Une banshee sans nom",
				"portrait": "res://assets/images/guild_npcs/banshee_wail.png",
				"text": "Restez. C'est tout ce que je demande — que quelqu'un reste assez longtemps pour que ça compte.\nLe silence, après, vous appartiendra.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Une banshee sans nom",
				"portrait": "res://assets/images/guild_npcs/banshee_wail.png",
				"text": "...Voilà. C'est fait. Le nom m'est revenu, et avec lui, un peu de paix.\nPrenez ceci — les marais rendent toujours ce qu'on leur laisse, tôt ou tard.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_witchhunter": {
			"start": {
				"speaker": "L'inquisiteur Aldous",
				"portrait": "res://assets/images/guild_npcs/witch_hunter.png",
				"text": "Ne vous méprenez pas, vampire : je ne suis pas venu chercher votre bénédiction.\nJ'ai perdu la trace d'une sorcière quelque part dans vos terres, et je n'ai pas le temps de fouiller seul.",
				"choices": [
					{"text": "Une chasse aux sorcières. Comme c'est... familier.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "L'inquisiteur Aldous",
				"portrait": "res://assets/images/guild_npcs/witch_hunter.png",
				"text": "Prêtez-moi deux paires d'yeux — vos thralls suffiront — et je retrouve sa trace avant l'aube.\nJe n'aime pas devoir ça à un mort-vivant. Je le ferai quand même.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "L'inquisiteur Aldous",
				"portrait": "res://assets/images/guild_npcs/witch_hunter.png",
				"text": "Retrouvée. Jugée. Le reste ne vous regarde pas.\nVotre aide reste... notée, vampire. Ne vous y habituez pas. Voici votre dû.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_lich": {
			"start": {
				"speaker": "L'apprenti Yorin",
				"portrait": "res://assets/images/guild_npcs/lich_apprentice.png",
				"text": "Seigneur ! J'ai... j'ai étudié vos méthodes. De loin. Beaucoup.\nMon maître dit que je ne suis pas prêt. Je compte lui prouver le contraire, cette nuit même.",
				"choices": [
					{"text": "Un apprenti nécromant. Voyons ce qu'il lui manque.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "L'apprenti Yorin",
				"portrait": "res://assets/images/guild_npcs/lich_apprentice.png",
				"text": "Il ne me manque que du sang pour le rituel — le mien tourne déjà à l'eau à force d'en verser dans les livres.\nDonnez-m'en, et regardez un mort se relever pour la première fois grâce à moi.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "L'apprenti Yorin",
				"portrait": "res://assets/images/guild_npcs/lich_apprentice.png",
				"text": "IL S'EST RELEVÉ. Seigneur, il s'est réellement relevé !\nEnfin... il erre un peu sans but, mais c'est un début. Prenez ceci en remerciement — mon maître n'a pas besoin de savoir d'où vient le sang.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_relic": {
			"start": {
				"speaker": "La collectionneuse Yseult",
				"portrait": "res://assets/images/guild_npcs/relic_collector.png",
				"text": "Seigneur du Dominion. Je vous cherche depuis des mois — ou plutôt, je cherche ce que vous êtes devenu capable de forger.\nLe mithril. Vous savez enfin le travailler, n'est-ce pas ?",
				"choices": [
					{"text": "Et que cherchez-vous exactement ?", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "La collectionneuse Yseult",
				"portrait": "res://assets/images/guild_npcs/relic_collector.png",
				"text": "Une preuve, rien de plus. Maîtrisez cet artisanat, et je saurai que ma théorie sur l'origine de votre sang n'était pas qu'une divagation d'érudite.\nJe partagerai volontiers mes recherches en échange.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "La collectionneuse Yseult",
				"portrait": "res://assets/images/guild_npcs/relic_collector.png",
				"text": "Alors c'est vrai. Le mithril vous obéit.\nMes recherches sont à vous, Seigneur — elles vous seront peut-être plus utiles qu'à moi. Voici ce que j'avais promis.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_courier": {
			"start": {
				"speaker": "Un courrier masqué",
				"portrait": "res://assets/images/guild_npcs/masked_courier.png",
				"text": "Je ne donnerai ni mon nom, ni celui de mon commanditaire, ni ce que transporte cette caisse.\nJe vous demande seulement une escorte jusqu'à la frontière. Rien de plus.",
				"choices": [
					{"text": "Un secret qui voyage. Intéressant.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Un courrier masqué",
				"portrait": "res://assets/images/guild_npcs/masked_courier.png",
				"text": "Un seul de vos serviteurs suffira. Qu'il ne pose pas de questions, et qu'il ne regarde pas à l'intérieur — pour son propre bien, autant que le mien.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Un courrier masqué",
				"portrait": "res://assets/images/guild_npcs/masked_courier.png",
				"text": "La caisse est arrivée. Ce qu'elle contenait ne vous regarde plus, et c'est mieux ainsi.\nVoici votre paiement. Nous ne nous sommes jamais rencontrés.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_orphan": {
			"start": {
				"speaker": "Une orpheline de Cendrelune",
				"portrait": "res://assets/images/guild_npcs/orphan_letters.png",
				"text": "Seigneur... on dit que vous n'effrayez pas les morts. Peut-être écouterez-vous une vivante, alors.\nJ'écris des lettres à mes parents, chaque soir. Je sais qu'ils ne les liront jamais.",
				"choices": [
					{"text": "Des lettres sans destinataire. Continue.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Une orpheline de Cendrelune",
				"portrait": "res://assets/images/guild_npcs/orphan_letters.png",
				"text": "Je ne demande pas grand-chose — juste que vous restiez, le temps que j'en termine une. Personne ne reste jamais assez longtemps pour ça.\nJe garde toujours quelque chose pour ceux qui écoutent.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Une orpheline de Cendrelune",
				"portrait": "res://assets/images/guild_npcs/orphan_letters.png",
				"text": "Voilà. Celle-ci est terminée. Je la brûlerai avec les autres, comme toujours.\nMerci d'être resté. Tenez, un peu de ce qu'on trouve en fouillant les tombes voisines — ne me demandez pas comment je le sais.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_orcchampion": {
			"start": {
				"speaker": "Le champion Hurgash",
				"portrait": "res://assets/images/guild_npcs/orc_champion_challenge.png",
				"text": "Vampire ! On raconte que tes créatures valent celles des orcs. Moi, Hurgash, je dis : prouvons-le.\nUn duel. Ta bête contre mon honneur.",
				"choices": [
					{"text": "Un duel. Voyons ce qu'il propose.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le champion Hurgash",
				"portrait": "res://assets/images/guild_npcs/orc_champion_challenge.png",
				"text": "Envoie-moi ton loup-garou le plus féroce. Que je gagne ou que je perde, un tribut de guerre t'attend — un champion orc ne triche jamais sur ce point.\nRefuse, et je le dirai à toute la tribu.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le champion Hurgash",
				"portrait": "res://assets/images/guild_npcs/orc_champion_challenge.png",
				"text": "Par les crocs ! Ce combat restera dans les chants pendant des lunes.\nGagné ou perdu, peu importe désormais — voici ton tribut, comme promis. Hurgash tient parole.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_elfseedling": {
			"start": {
				"speaker": "Le gardien Elowen",
				"portrait": "res://assets/images/guild_npcs/elf_seedling.png",
				"text": "Seigneur du Dominion. Un arbre-mère se meurt dans la forêt qui borde vos terres.\nSa pousse doit lui survivre, mais rien ne la protège encore des créatures qui rôdent la nuit — les vôtres y compris, si je puis me permettre.",
				"choices": [
					{"text": "Une palissade, donc. Je t'écoute.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le gardien Elowen",
				"portrait": "res://assets/images/guild_npcs/elf_seedling.png",
				"text": "Du bois. Assez pour ériger une palissade avant la prochaine pleine lune.\nEn échange, je partagerai un peu de ce que la forêt m'a enseigné sur votre nature — plus que vous ne l'imaginez.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le gardien Elowen",
				"portrait": "res://assets/images/guild_npcs/elf_seedling.png",
				"text": "La pousse est protégée. L'arbre-mère peut s'éteindre en paix, maintenant.\nCe que je vous dois est plus précieux que du bois : un peu de savoir ancien, à vous d'en faire bon usage.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_dwarfdebt": {
			"start": {
				"speaker": "Le comptable Hodrig",
				"portrait": "res://assets/images/guild_npcs/dwarf_debt.png",
				"text": "Seigneur ! Mon grand-père devait du fer à un vampire — pas vous, un autre, mort depuis un siècle je présume.\nUne dette de famille reste une dette de famille. Je tiens à la régler.",
				"choices": [
					{"text": "Une dette d'un autre âge. Amusant. Continue.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le comptable Hodrig",
				"portrait": "res://assets/images/guild_npcs/dwarf_debt.png",
				"text": "Donnez-moi du fer, la somme exacte que devait mon aïeul selon nos registres, et l'honneur des Hodrig sera lavé.\nJe vous paierai en pierre — nous en avons plus qu'il n'en faut, désormais.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le comptable Hodrig",
				"portrait": "res://assets/images/guild_npcs/dwarf_debt.png",
				"text": "Dette payée ! Trois générations de comptables nains peuvent enfin dormir tranquilles.\nVoici votre part, comme convenu. Un Hodrig ne doit jamais rien à personne — pas même à un vampire.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_saurienvenom": {
			"start": {
				"speaker": "Le chasseur Krissk",
				"portrait": "res://assets/images/guild_npcs/saurien_venom.png",
				"text": "Vampire. La saison des crues approche. Mes cousins produisent leur venin — précieux, mais ils sont vulnérables pendant la distillation.",
				"choices": [
					{"text": "Une garde pendant la distillation. Bien.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le chasseur Krissk",
				"portrait": "res://assets/images/guild_npcs/saurien_venom.png",
				"text": "Restez près du nid le temps que le venin mûrisse. Ne les dérangez pas — et surtout, ne les mordez pas, vampire.\nLe venin de saurien et le sang de vampire ne font pas bon ménage, à ce qu'on raconte.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le chasseur Krissk",
				"portrait": "res://assets/images/guild_npcs/saurien_venom.png",
				"text": "Le venin a mûri sans incident. Mes cousins vous doivent une faveur, ce qui, chez les sauriens, ne s'oublie jamais.\nPrenez ceci en remerciement — nous ne gardons jamais nos dettes longtemps.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_werewolfpack": {
			"start": {
				"speaker": "La louve Mareva",
				"portrait": "res://assets/images/guild_npcs/werewolf_pack_debt.png",
				"text": "Vampire. Ma meute a perdu son territoire de chasse face à des chasseurs bien équipés.\nLa faim rend mes frères... imprévisibles. Je préfère négocier avant qu'ils ne décident seuls.",
				"choices": [
					{"text": "Une meute affamée. Parlons vite, alors.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "La louve Mareva",
				"portrait": "res://assets/images/guild_npcs/werewolf_pack_debt.png",
				"text": "Donnez-nous du sang — pas le vôtre, celui de votre garde-manger — et ma meute restera sur son territoire actuel, loin de vos thralls.\nUne louve qui négocie vaut mieux qu'une meute qui chasse au hasard.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "La louve Mareva",
				"portrait": "res://assets/images/guild_npcs/werewolf_pack_debt.png",
				"text": "La faim recule. Ma meute vous doit une trêve, et une louve n'oublie jamais qui l'a nourrie.\nVoici un peu de notre sang, en gage — gardez-le précieusement, on ne l'obtient pas facilement.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_witchfamiliar": {
			"start": {
				"speaker": "La sorcière Ilvana",
				"portrait": "res://assets/images/guild_npcs/witch_familiar.png",
				"text": "Mon familier — un corbeau, agaçant mais fidèle — s'est perdu dans vos catacombes cette nuit.\nIl porte un message que je suis seule à pouvoir lire. Et il mord quiconque n'est pas moi.",
				"choices": [
					{"text": "Un corbeau mordeur dans mes catacombes. Charmant.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "La sorcière Ilvana",
				"portrait": "res://assets/images/guild_npcs/witch_familiar.png",
				"text": "Laissez-moi le temps de le retrouver sans que vos thralls ne l'écrasent par réflexe.\nIl ne mord pas fort. Enfin... pas très fort.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "La sorcière Ilvana",
				"portrait": "res://assets/images/guild_npcs/witch_familiar.png",
				"text": "Retrouvé ! Le message était sans importance, en fin de compte — mais le principe comptait.\nVoici un peu de dédommagement pour la patience. Mon corbeau vous remercie à sa façon : en ne vous mordant pas.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_demondebtor": {
			"start": {
				"speaker": "Le collecteur Nazrith",
				"portrait": "res://assets/images/guild_npcs/demon_debtor.png",
				"text": "Un pacte signé par votre prédécesseur arrive à échéance, vampire. Je ne suis pas venu réclamer une âme — les termes étaient clairs.\nJuste la part convenue. Rien de plus, rien de moins.",
				"choices": [
					{"text": "Un pacte hérité. Voyons les termes.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le collecteur Nazrith",
				"portrait": "res://assets/images/guild_npcs/demon_debtor.png",
				"text": "Du sang de démon. La quantité exacte inscrite au contrat, ni plus ni moins — nous sommes pointilleux sur ces choses.\nHonorez-le, et cette affaire ne vous concernera plus jamais.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le collecteur Nazrith",
				"portrait": "res://assets/images/guild_npcs/demon_debtor.png",
				"text": "Le pacte est honoré. Votre prédécesseur avait bon goût en négociation, au moins sur ce point.\nVoici ce que les termes vous accordent en retour — lisez les clauses, pour une fois.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_undeadmemory": {
			"start": {
				"speaker": "Une ombre sans visage",
				"portrait": "res://assets/images/guild_npcs/undead_memory.png",
				"text": "Vous... vous voyez encore les ombres ? Peu le peuvent.\nJ'erre depuis des décennies sans nom, sans visage, sans souvenir de qui je fus avant ceci.",
				"choices": [
					{"text": "Une ombre en quête d'elle-même. Que veux-tu ?", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Une ombre sans visage",
				"portrait": "res://assets/images/guild_npcs/undead_memory.png",
				"text": "Vos archives. Laissez-moi les fouiller une nuit durant, sans qu'on me chasse comme une simple hantise.\nPeut-être qu'un nom s'y cache encore. Peut-être pas. Je dois savoir.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Une ombre sans visage",
				"portrait": "res://assets/images/guild_npcs/undead_memory.png",
				"text": "Un nom. J'ai trouvé un nom. Ce n'est peut-être pas le mien, mais il me suffira pour cette nuit.\nVoici ce que j'ai trouvé en fouillant — un peu de gratitude, à défaut d'identité.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_debtcollector": {
			"start": {
				"speaker": "L'usurier Ferrand",
				"portrait": "res://assets/images/guild_npcs/human_debt_collector.png",
				"text": "Seigneur du Dominion. La moitié du village vous doit de l'argent — enfin, me doit de l'argent, ce qui revient presque au même vu comment je gère mes affaires.\nJe propose un arrangement mutuellement profitable.",
				"choices": [
					{"text": "Un usurier qui négocie avec un vampire. Voyons.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "L'usurier Ferrand",
				"portrait": "res://assets/images/guild_npcs/human_debt_collector.png",
				"text": "De la pierre, pour financer mes... investissements futurs. En échange, je vous laisse le charbon que j'ai accumulé en gageant les biens des débiteurs.\nTout le monde y gagne. Surtout moi, mais vous aussi.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "L'usurier Ferrand",
				"portrait": "res://assets/images/guild_npcs/human_debt_collector.png",
				"text": "Excellente affaire, Seigneur ! Mes créanciers dorment mieux, et moi aussi.\nVoici votre part du charbon, comme convenu. Revenez quand vous voulez — j'ai toujours une affaire en cours.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_thrallpromotion": {
			"start": {
				"speaker": "Un thrall ambitieux",
				"portrait": "res://assets/images/guild_npcs/thrall_promotion.png",
				"text": "Maître... j'ai encore une requête, si vous permettez.\nJ'estime avoir fait mes preuves. Je souhaite qu'on me « forme » à quelque chose de plus noble que le fossoyage.",
				"choices": [
					{"text": "Une promotion. Voyons ce que ça implique.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Un thrall ambitieux",
				"portrait": "res://assets/images/guild_npcs/thrall_promotion.png",
				"text": "Donnez-moi un compagnon thrall à instruire — je lui enseignerai tout ce que j'ai appris depuis mon exhumation.\nUn contremaître mort-vivant, ça ne s'improvise pas, maître.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Un thrall ambitieux",
				"portrait": "res://assets/images/guild_npcs/thrall_promotion.png",
				"text": "Mon élève progresse déjà mieux que moi à ses débuts, maître ! Une fierté étrange, pour un mort.\nVoici ce que nous avons trouvé ensemble en creusant. Le mérite lui revient presque autant qu'à moi.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_nightwingscout": {
			"start": {
				"speaker": "L'éclaireuse ailée Skara",
				"portrait": "res://assets/images/guild_npcs/nightwing_scout.png",
				"text": "Seigneur. J'ai repéré une caravane ennemie depuis les hauteurs — armée, nombreuse, et beaucoup trop proche de vos frontières.\nJe ne survolerai pas leurs archers seule.",
				"choices": [
					{"text": "Une caravane ennemie. J'écoute la suite.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "L'éclaireuse ailée Skara",
				"portrait": "res://assets/images/guild_npcs/nightwing_scout.png",
				"text": "Envoyez-moi une autre Nightwing en renfort. À deux, nous pourrons les observer sans risquer nos ailes.\nSeule, je ne fais que deviner leurs intentions. À deux, nous les connaîtrons.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "L'éclaireuse ailée Skara",
				"portrait": "res://assets/images/guild_npcs/nightwing_scout.png",
				"text": "Caravane repérée, itinéraire cartographié, aucune aile perdue. Une mission parfaite, Seigneur.\nVoici ce que nous avons rapporté au passage — un détour qui valait la peine.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_bansheegouffre": {
			"start": {
				"speaker": "La pleureuse du gouffre",
				"portrait": "res://assets/images/guild_npcs/banshee_gouffre.png",
				"text": "Vous m'entendez descendre jusqu'ici ? Peu de vivants — et moins de morts encore — s'aventurent près de mon gouffre.\nIl avale les voyageurs égarés depuis des générations. J'en connais chaque écho. Chaque os.",
				"choices": [
					{"text": "Un gouffre plein d'ossements. Continue.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "La pleureuse du gouffre",
				"portrait": "res://assets/images/guild_npcs/banshee_gouffre.png",
				"text": "Apportez-m'en une part — j'en use pour maintenir les échos silencieux, la nuit. Sans ça, mes cris réveillent tout le voisinage.\nUn gouffre affamé chante plus fort qu'un gouffre nourri, croyez-en mon expérience.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "La pleureuse du gouffre",
				"portrait": "res://assets/images/guild_npcs/banshee_gouffre.png",
				"text": "Le silence est revenu, pour cette nuit au moins. Mes échos vous remercient à leur façon — en se taisant.\nVoici ce que le gouffre a bien voulu rendre. Il ne rend jamais rien facilement.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_goldwarden": {
			"start": {
				"speaker": "Le gardien doré Ossian",
				"portrait": "res://assets/images/guild_npcs/gold_warden_relic.png",
				"text": "Seigneur. Je garde une relique depuis des siècles, mais mon armure a fini par ternir.\nOn me dit que votre Dominion maîtrise enfin l'art des sanctuaires dorés. Prouvez-le, et j'y croirai.",
				"choices": [
					{"text": "Une preuve de maîtrise. Voyons.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le gardien doré Ossian",
				"portrait": "res://assets/images/guild_npcs/gold_warden_relic.png",
				"text": "Érigez votre Sanctuaire d'Or, et je saurai que votre règne mérite qu'on le protège aussi bien que ce que je garde.\nMa garde ne faiblira jamais — mais elle peut choisir ses alliés.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le gardien doré Ossian",
				"portrait": "res://assets/images/guild_npcs/gold_warden_relic.png",
				"text": "L'or vous obéit. Ma garde reconnaît enfin un Dominion digne de ce nom.\nVoici ce que je peux offrir en retour — peu de choses valent plus qu'une garde éternelle satisfaite.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_silverreaper": {
			"start": {
				"speaker": "La faucheuse d'argent Nyx",
				"portrait": "res://assets/images/guild_npcs/silver_reaper_contract.png",
				"text": "Vampire. Je traque des proies depuis plus longtemps que votre lignée n'existe.\nOn murmure que votre Dominion sait désormais ériger un Sanctuaire d'Argent. Intéressant, pour un si jeune règne.",
				"choices": [
					{"text": "Intéressée par mes sanctuaires. Continue.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "La faucheuse d'argent Nyx",
				"portrait": "res://assets/images/guild_npcs/silver_reaper_contract.png",
				"text": "Prouvez-le, et je considérerai votre territoire comme... acceptable. Peut-être même digne d'un accord de chasse entre nous.\nJe ne traque jamais deux fois sur un territoire que je respecte.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "La faucheuse d'argent Nyx",
				"portrait": "res://assets/images/guild_npcs/silver_reaper_contract.png",
				"text": "Votre Sanctuaire d'Argent tient debout. Digne, en effet.\nConsidérez ceci comme un geste de bonne volonté — la faucheuse n'en fait pas souvent.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_gardedairain": {
			"start": {
				"speaker": "Le garde d'airain Kelmor",
				"portrait": "res://assets/images/guild_npcs/garde_dairain_forge.png",
				"text": "Seigneur. Je porte cette armure d'airain depuis ma première garde, mais elle a besoin d'une jumelle pour la Guilde.\nJ'ai le plan. Il vous manque la forge pour le réaliser.",
				"choices": [
					{"text": "Une réplique de ton armure. Continue.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le garde d'airain Kelmor",
				"portrait": "res://assets/images/guild_npcs/garde_dairain_forge.png",
				"text": "Faites ériger votre Forge d'Airain, et le plan sera à vous — une armure de garde pour quiconque protège vos terres à ma manière.\nUne forge digne de ce nom ne se refuse pas, Seigneur.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le garde d'airain Kelmor",
				"portrait": "res://assets/images/guild_npcs/garde_dairain_forge.png",
				"text": "La forge chauffe déjà. Voici le plan complet, comme promis — que vos gardes portent l'airain avec la même fierté que moi.\nUn Dominion qui forge ses propres gardiens n'a plus besoin des miens éternellement.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_dreadprogenitor": {
			"start": {
				"speaker": "Le Progéniteur Redouté",
				"portrait": "res://assets/images/guild_npcs/dread_progenitor_offering.png",
				"text": "Il ne dit presque rien. Ce qu'il dit suffit amplement.\n« De l'obsidienne. Pour un rituel. Ne demandez pas lequel. »",
				"choices": [
					{"text": "Ne pas demander. Sage décision.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le Progéniteur Redouté",
				"portrait": "res://assets/images/guild_npcs/dread_progenitor_offering.png",
				"text": "« Apportez-la avant la nouvelle lune. Ce qui viendra après ne vous concernera pas. »\nIl ne cligne jamais des yeux en parlant. C'est... déstabilisant, même pour vous.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le Progéniteur Redouté",
				"portrait": "res://assets/images/guild_npcs/dread_progenitor_offering.png",
				"text": "« C'est fait. Le rituel a eu lieu. Vous ne saurez jamais lequel. »\n« Voici votre part — prenez-la, et ne posez pas de questions. » Vous obéissez, cette fois.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_voidwraith": {
			"start": {
				"speaker": "Un murmure sans corps",
				"portrait": "res://assets/images/guild_npcs/void_wraith_whisper.png",
				"text": "...vous... m'entendez ?\nJe n'ai plus de corps depuis si longtemps que ma propre voix me surprend encore, quand elle porte.",
				"choices": [
					{"text": "Je t'entends. Continue.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Un murmure sans corps",
				"portrait": "res://assets/images/guild_npcs/void_wraith_whisper.png",
				"text": "Votre maîtrise de l'obsidienne... elle ancre les choses, parfois. Les voix comme la mienne, peut-être.\nPerfectionnez cet artisanat, et voyez si le vide se referme un peu autour de moi.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Un murmure sans corps",
				"portrait": "res://assets/images/guild_npcs/void_wraith_whisper.png",
				"text": "...c'est plus clair. Votre obsidienne a fait quelque chose — je ne saurais dire quoi, mais c'est plus clair.\nPrenez ceci. Le vide donne rarement, mais il donne, cette fois.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_adamantcolossus": {
			"start": {
				"speaker": "Le colosse d'adamant Tor",
				"portrait": "res://assets/images/guild_npcs/adamant_colossus_repair.png",
				"text": "Seigneur. Une fissure a traversé mon flanc lors du dernier raid. Je ne demande pas de pitié — un colosse n'en a pas besoin.\nJe demande de l'adamantine, travaillée avec assez de maîtrise pour sceller la faille.",
				"choices": [
					{"text": "Une fissure dans le roc. Voyons ce qu'il faut.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le colosse d'adamant Tor",
				"portrait": "res://assets/images/guild_npcs/adamant_colossus_repair.png",
				"text": "Maîtrisez le travail de l'adamantine, et la faille sera scellée avant qu'elle ne s'aggrave.\nUn colosse fissuré reste dangereux. Un colosse réparé l'est bien davantage — à votre service, cette fois.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le colosse d'adamant Tor",
				"portrait": "res://assets/images/guild_npcs/adamant_colossus_repair.png",
				"text": "La faille est scellée. Je tiendrai encore un siècle, au moins.\nVoici ce qu'un colosse reconnaissant peut offrir — ce n'est pas grand-chose face à ce que vous m'avez donné.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_orcrecruit": {
			"start": {
				"speaker": "L'éclaireur Ghrun",
				"portrait": "res://assets/images/guild_npcs/orc_recruit_test.png",
				"text": "Vampire. On dit que vos thralls dressés suivent le rythme d'un guerrier orc. Moi, Ghrun, j'en doute.\nUn essai s'impose, avant que je ne répète ça devant toute la tribu.",
				"choices": [
					{"text": "Un essai de terrain. D'accord.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "L'éclaireur Ghrun",
				"portrait": "res://assets/images/guild_npcs/orc_recruit_test.png",
				"text": "Envoyez-moi un thrall pour une patrouille. S'il suit le rythme, je le dirai. S'il tombe... eh bien, il tombera.\nJe le renverrai entier. Probablement.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "L'éclaireur Ghrun",
				"portrait": "res://assets/images/guild_npcs/orc_recruit_test.png",
				"text": "Il a suivi. Pas brillamment, mais il a suivi — ce qui, pour un mort, n'est pas rien.\nVoici votre tribut. Ghrun reconnaît quand il se trompe. Rarement, mais il le fait.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_elfcourier": {
			"start": {
				"speaker": "La messagère Fenwyn",
				"portrait": "res://assets/images/guild_npcs/elf_courier.png",
				"text": "Seigneur. Je dois faire parvenir un pli à une autre clairière avant l'aube, mais la route traverse vos terres.\nJe n'ose pas la prendre seule — pas avec ce qu'on raconte sur vos nuits.",
				"choices": [
					{"text": "Une escorte de nuit. Simple.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "La messagère Fenwyn",
				"portrait": "res://assets/images/guild_npcs/elf_courier.png",
				"text": "Un seul de vos serviteurs suffira pour m'accompagner jusqu'à la lisière. Qu'il marche, rien de plus — je cours plus vite que n'importe quel mort-vivant.\nMa clairière vous revaudra ça en bois, comme toujours entre voisins.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "La messagère Fenwyn",
				"portrait": "res://assets/images/guild_npcs/elf_courier.png",
				"text": "Le pli est arrivé à temps. Ma clairière tient parole — voici le bois promis.\nMerci, Seigneur. Peut-être que ce qu'on raconte sur vos nuits n'est pas tout à fait vrai.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_naintoll": {
			"start": {
				"speaker": "Le péager Bromgar",
				"portrait": "res://assets/images/guild_npcs/nain_toll.png",
				"text": "Halte-là, vampire ! Je garde le seul pont sûr vers les mines, et je ne laisse passer que ceux qui prouvent leur discipline.\nLa vôtre, en l'occurrence, reste à démontrer.",
				"choices": [
					{"text": "Un péage un peu particulier. Continue.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le péager Bromgar",
				"portrait": "res://assets/images/guild_npcs/nain_toll.png",
				"text": "Montrez-moi que votre Dominion sait organiser ses rangs — une vraie discipline martiale, pas du chaos avec des crocs.\nProuvez-le, et le pont vous sera ouvert à jamais.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le péager Bromgar",
				"portrait": "res://assets/images/guild_npcs/nain_toll.png",
				"text": "Discipline prouvée ! Le pont est à vous, désormais, et pour toujours.\nVoici un peu de pierre en prime — les nains ne laissent jamais un compte inégal.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_veilleur": {
			"start": {
				"speaker": "Le veilleur Osric",
				"portrait": "res://assets/images/guild_npcs/human_veilleur.png",
				"text": "Seigneur... je garde un puits maudit depuis trois générations. Mon père le gardait avant moi, et son père avant lui.\nJe commence à me demander si quelqu'un se souvient seulement pourquoi.",
				"choices": [
					{"text": "Une veille sans raison connue. Reste avec lui.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "Le veilleur Osric",
				"portrait": "res://assets/images/guild_npcs/human_veilleur.png",
				"text": "Restez près du puits, cette nuit. Pas pour le garder — juste pour que je ne sois pas seul à me poser la question, pour une fois.\nÇa fait trois générations que personne ne reste.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "Le veilleur Osric",
				"portrait": "res://assets/images/guild_npcs/human_veilleur.png",
				"text": "Merci d'être resté. Je n'ai toujours pas de réponse, mais la question pèse moins à deux.\nTenez. Trouvé au fond du puits, il y a longtemps. Personne n'en a jamais rien fait.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
		"dlg_guild_q_demonmarket": {
			"start": {
				"speaker": "La marchande Zhevra",
				"portrait": "res://assets/images/guild_npcs/demon_market.png",
				"text": "Vampire. J'organise une vente aux enchères où l'on ne paie ni en or ni en argent.\nLe charbon, en revanche, y a une valeur qui vous surprendrait — demandez-moi pourquoi, et je ne répondrai pas.",
				"choices": [
					{"text": "Une enchère au charbon. Original. Continue.", "next": "offer"},
				],
			},
			"offer": {
				"speaker": "La marchande Zhevra",
				"portrait": "res://assets/images/guild_npcs/demon_market.png",
				"text": "Apportez-m'en une quantité correcte, et je vous laisserai enchérir sur mes prochains lots.\nCertains objets qui passent par mon marché ne se trouvent nulle part ailleurs, Seigneur.",
				"choices": [
					{
						"text": "Accepter le contrat.",
						"next": "",
						"effects": [{"type": "accept_guild_quest"}],
					},
					{"text": "Refuser.", "next": ""},
				],
			},
			"reward": {
				"speaker": "La marchande Zhevra",
				"portrait": "res://assets/images/guild_npcs/demon_market.png",
				"text": "Vendu ! Voici votre lot — du fer d'une qualité qu'on ne trouve pas dans les mines ordinaires.\nRevenez à ma prochaine vente. Le charbon a toujours de la valeur, chez moi.",
				"choices": [
					{"text": "Récupérer.", "next": "", "effects": [{"type": "collect_guild_reward"}]},
				],
			},
		},
}


static func get_tree(dialogue_id: String) -> Dictionary:
	if dialogue_id.begins_with("dlg_guild_advanced_"):
		var quest_id: String = dialogue_id.trim_prefix("dlg_guild_advanced_")
		var quest: GuildQuestData = GameData.get_guild_quest(quest_id)
		if quest == null:
			return {}
		var speaker := quest.npc_name
		var portrait := quest.npc_portrait
		return {
			"start": {"speaker": speaker, "portrait": portrait, "text": quest.dialogue_intro,
				"choices": [{"text": "Je vous écoute.", "next": "offer"}]},
			"offer": {"speaker": speaker, "portrait": portrait, "text": quest.dialogue_offer,
				"choices": [
					{"text": "Accepter le contrat.", "next": "", "effects": [{"type": "accept_guild_quest"}]},
					{"text": "Refuser pour le moment.", "next": ""}]},
			"reward": {"speaker": speaker, "portrait": portrait, "text": quest.dialogue_reward,
				"choices": [{"text": "Récupérer la récompense.", "next": "", "effects": [{"type": "collect_guild_reward"}]}]},
		}
	return DATA.get(dialogue_id, {})
