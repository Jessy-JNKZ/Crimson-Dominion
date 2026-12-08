class_name CombatScenarios
extends RefCounted

## Scénarios tactiques du mini-jeu de commandement. Une bataille enchaîne des
## PHASES — "approach" (le terrain), "engagement" (la ligne ennemie répond),
## "decisive" (le moment charnière) — chacune tirée dans un lot de scénarios
## adaptés ; le terrain choisi à l'approche reste celui de la carte pour le
## reste de la bataille. "kind" : "assault" (troupe du joueur qui attaque) ou
## "raid" (défense de l'Empire).
##
## Un scénario : id, phase, kind, terrain ("" = garde le terrain courant),
## text ({foe} = l'ennemi, voir CombatTactics.CAMP_PROFILES), requires_weather
## (Array, voir WeatherManager — vide = éligible par n'importe quel temps, sinon
## écarté du tirage SAUF si la météo courante y figure, voir draw()), et 3
## choix :
##   text  : la manœuvre
##   move  : mouvement animé sur la carte (voir BattleMap.MOVES)
##   risk  : 0 prudent / 1 équilibré / 2 audacieux — règle la part de hasard
##           (voir CombatResolver.tactic_momentum)
##   p / e : poids par trait pour le camp du joueur / pour l'ennemi, dans
##           [-1, 1] (voir CombatTactics) ; c'est ce qui rend une manœuvre
##           bonne ou mauvaise selon les unités en présence
##   requires_class : "" (aucune condition) ou "Légère"/"Lourde"/"Distance"
##           (UnitData.unit_class) — cette manœuvre n'est même PROPOSÉE que si
##           le joueur a au moins une unité encore vivante de cette classe dans
##           l'assaut (voir CombatTactics.class_count, CombatMinigame.
##           _show_round_content) ; son score varie aussi avec le NOMBRE
##           d'unités de cette classe (voir CombatTactics.class_scale_bonus).
##   good / bad : phrase de conclusion si la manœuvre a bien / mal tourné.

const SCENARIOS := [
	# ---------------------------------------------------------------- approche --
	{"id": "hill", "phase": "approach", "kind": "assault", "terrain": "hill",
	"text": "Votre armée atteint le sommet d'une colline. {foe} campent en contrebas, leurs feux dessinant leurs lignes.",
	"choices": [
		{"text": "Tenir la crête et accabler leurs lignes de tirs", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.4, "melee": -0.2}, "e": {"tank": -0.4, "fast": 0.3},
		"good": "Depuis la hauteur, chaque volée porte : leurs lignes se disloquent avant même le contact.",
		"bad": "Vos tirs peinent à les entamer, et ils ont tout le temps de se réorganiser."},
		{"text": "Contourner la colline et les prendre à revers", "move": "flank", "risk": 2,
		"p": {"fast": 1.0, "flying": 0.5, "tank": -0.6}, "e": {"ranged": 0.6, "tank": 0.2, "fast": -0.6},
		"good": "Vous surgissez dans leur dos : leurs rangs, pris de panique, ne savent plus où faire face.",
		"bad": "Le détour vous épuise et leurs éclaireurs vous repèrent : la surprise est perdue."},
		{"text": "Charger en descendant la colline", "move": "charge", "risk": 1,
		"p": {"melee": 0.7, "tank": 0.6, "ranged": -0.5, "fast": 0.3}, "e": {"ranged": 0.5, "tank": -0.5},
		"good": "Votre charge dévale la pente avec un élan irrésistible et enfonce leur première ligne.",
		"bad": "Leur ligne serrée absorbe le choc : votre élan se brise contre les boucliers."},
	]},
	{"id": "forest", "phase": "approach", "kind": "assault", "terrain": "forest",
	"text": "Une forêt dense sépare votre armée du camp {de_foe}. Les sentiers sont étroits et les arbres, épais.",
	"choices": [
		{"text": "S'y enfoncer en ordre serré par le sentier principal", "move": "advance", "risk": 0,
		"p": {"tank": 0.6, "melee": 0.4, "flying": -0.2}, "e": {"ranged": -0.3, "tank": 0.2},
		"good": "Votre colonne compacte traverse sans encombre et débouche en force devant leur camp.",
		"bad": "Le sentier étire votre colonne et vous êtes attaqués avant d'avoir pu vous déployer."},
		{"text": "Envoyer vos plus agiles harceler leurs éclaireurs dans les bois", "move": "flank", "risk": 2, "requires_class": "Légère",
		"p": {"fast": 1.0, "flying": 0.3, "tank": -0.5}, "e": {"melee": 0.3, "fast": -0.4, "ranged": 0.3},
		"good": "Vos éclaireurs sèment le chaos dans leurs avant-postes et ouvrent la voie au reste de l'armée.",
		"bad": "Vos éclaireurs isolés tombent dans une embuscade, et l'ennemi est prévenu de votre approche."},
		{"text": "Incendier la lisière pour les forcer à sortir à découvert", "move": "hold", "risk": 1, "requires_class": "Distance",
		"p": {"ranged": 0.6, "flying": 0.4, "melee": 0.1}, "e": {"melee": 0.3, "ranged": 0.4, "flying": -0.6},
		"good": "Chassés par les flammes, ils surgissent en désordre, exactement là où vous les attendiez.",
		"bad": "Le feu vire de bord : la fumée vous gêne autant qu'eux, et leurs plus mobiles s'échappent."},
	]},
	{"id": "river", "phase": "approach", "kind": "assault", "terrain": "river",
	"text": "Une rivière vous sépare {de_foe}. Un gué étroit est gardé, un pont brisé enjambe encore les eaux plus loin.",
	"choices": [
		{"text": "Forcer le gué en colonne serrée derrière vos plus solides", "move": "charge", "risk": 1, "requires_class": "Lourde",
		"p": {"tank": 1.0, "melee": 0.3, "ranged": -0.2}, "e": {"ranged": -0.6, "tank": 0.3},
		"good": "Vos boucliers encaissent les tirs et la colonne prend pied sur l'autre rive.",
		"bad": "Le gué devient un piège : leurs tireurs vous fauchent pendant la traversée."},
		{"text": "Franchir les eaux plus loin, par les airs et les gués rapides", "move": "flank", "risk": 2,
		"p": {"flying": 1.0, "fast": 0.6, "tank": -0.8}, "e": {"melee": 0.3, "flying": -0.5},
		"good": "Vous êtes de l'autre côté avant qu'ils ne comprennent : leur garde du gué est prise à revers.",
		"bad": "Vos unités les plus lourdes restent bloquées, et les plus légères arrivent seules et épuisées."},
		{"text": "Pilonner l'autre rive depuis votre berge avant de traverser", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.3}, "e": {"tank": -0.3, "ranged": -0.4},
		"good": "Sous vos tirs, la rive adverse se vide : la traversée se fait presque sans résistance.",
		"bad": "Ils ripostent aussi bien que vous, et l'échange ne fait que retarder l'inévitable."},
	]},
	{"id": "palisade", "phase": "approach", "kind": "assault", "terrain": "fort",
	"text": "{foe} se sont retranchés derrière une palissade hâtivement dressée, leurs archers postés sur le parapet.",
	"choices": [
		{"text": "Siège méthodique : abattre la palissade avec vos plus lourds", "move": "charge", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 0.8, "melee": 0.5}, "e": {"ranged": -0.5, "tank": 0.1},
		"good": "La palissade cède sous vos coups : vous entrez dans le camp sur un front solide.",
		"bad": "Sous la pluie de traits, votre assaut s'enlise devant les pieux."},
		{"text": "Escalader de nuit et semer le trouble derrière les défenses", "move": "flank", "risk": 2,
		"p": {"fast": 0.8, "flying": 0.6}, "e": {"melee": 0.3, "tank": -0.3, "fast": -0.5},
		"good": "Vos infiltrés ouvrent la porte de l'intérieur : la palissade ne sert plus à rien.",
		"bad": "Repérés dès l'escalade, vos hommes se retrouvent isolés derrière les pieux."},
		{"text": "Bombarder les remparts avec vos tireurs et vos volants", "move": "hold", "risk": 1, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.6, "melee": -0.3}, "e": {"ranged": -0.5, "melee": 0.3},
		"good": "Le parapet est balayé : leurs défenseurs se terrent, la palissade est à votre merci.",
		"bad": "Abrités derrière le bois, ils vous répondent coup pour coup, et vous perdez la bataille des tirs."},
	]},
	{"id": "fog", "phase": "approach", "kind": "assault", "terrain": "fog", "requires_weather": ["fog"],
	"text": "Une brume épaisse couvre la plaine : vous distinguez à peine les lignes {de_foe}.",
	"choices": [
		{"text": "Avancer en formation serrée, torches allumées", "move": "advance", "risk": 0,
		"p": {"tank": 0.5, "melee": 0.4}, "e": {"fast": 0.2},
		"good": "Votre formation compacte traverse la brume sans se disperser et surprend leur avant-garde.",
		"bad": "Vos torches vous signalent de loin : ils vous attendent de pied ferme."},
		{"text": "Profiter de la brume pour frapper vite et loin de leurs lignes", "move": "flank", "risk": 2, "requires_class": "Légère",
		"p": {"fast": 1.0, "flying": 0.3}, "e": {"ranged": 0.8, "melee": -0.2},
		"good": "Aveuglés, leurs tireurs ne voient rien venir : vous frappez avant d'avoir été vus.",
		"bad": "Dans la brume, vos unités rapides perdent le contact avec le reste de l'armée."},
		{"text": "Attendre que la brume se lève, tireurs en avant", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 0.7, "tank": 0.2}, "e": {"melee": 0.2, "fast": -0.2},
		"good": "La brume se déchire : ils sont exactement à portée de vos tirs.",
		"bad": "Ils profitent du répit pour se retrancher et renforcer leur ligne."},
	]},
	{"id": "rain", "phase": "approach", "kind": "assault", "terrain": "rain", "requires_weather": ["rain"],
	"text": "Une pluie froide s'abat sur la plaine et change le sol en boue collante. {foe} attendent, à l'abri sous leurs toiles.",
	"choices": [
		{"text": "Avancer prudemment sur la chaussée la plus sûre", "move": "advance", "risk": 0,
		"p": {"tank": 0.5, "melee": 0.3, "fast": -0.2}, "e": {"ranged": -0.3},
		"good": "Vos troupes progressent lentement mais sûrement sur la terre la plus ferme, et atteignent leurs lignes sans encombre malgré la pluie.",
		"bad": "La pluie redouble : même la chaussée la plus sûre devient un bourbier, et votre avance s'englue avant le contact."},
		{"text": "Contourner par les hauteurs boueuses pour les prendre à revers", "move": "flank", "risk": 2, "requires_class": "Légère",
		"p": {"fast": 1.0, "tank": -0.8}, "e": {"ranged": 0.5, "fast": -0.4},
		"good": "Vos troupes les plus légères se faufilent sans peine dans la boue : vous les prenez à revers avant qu'ils ne réagissent.",
		"bad": "Vous avez tenté de contourner par les hauteurs, mais la pluie a rendu le sol boueux : vos troupes en ont été ralenties, laissant à l'ennemi le temps de se retourner et de vous prendre à revers."},
		{"text": "Tirer depuis vos positions, couverts par le bruit de l'averse", "move": "hold", "risk": 1, "requires_class": "Distance",
		"p": {"ranged": 0.8, "flying": -0.4}, "e": {"melee": 0.2},
		"good": "Le martèlement de la pluie couvre le sifflement de vos traits : ils ne comprennent d'où viennent les coups avant qu'il ne soit trop tard.",
		"bad": "L'averse brouille la visée de vos tireurs autant que le bruit couvre leurs coups : trop de traits se perdent dans la boue."},
	]},
	{"id": "sunny_march", "phase": "approach", "kind": "assault", "terrain": "plains", "requires_weather": ["sunny"],
	"text": "Le ciel est clair et la plaine s'étend à perte de vue jusqu'au camp {de_foe} : rien pour dissimuler une approche.",
	"choices": [
		{"text": "Avancer à découvert en formation compacte", "move": "advance", "risk": 0,
		"p": {"tank": 0.6, "melee": 0.3}, "e": {"ranged": 0.3},
		"good": "À découvert, votre formation compacte impressionne autant qu'elle protège : vous atteignez leurs lignes sans dommage notable.",
		"bad": "En terrain découvert, chaque faille de votre formation est visible de loin : ils ajustent leurs tirs bien avant le contact."},
		{"text": "Profiter des longues lignes de vue pour tirer de loin", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.3}, "e": {"tank": -0.3},
		"good": "Sous ce ciel dégagé, vos tireurs voient chaque mouvement adverse : leurs volées sont d'une précision redoutable.",
		"bad": "La lumière crue les avantage tout autant : ils voient venir chacun de vos tirs et s'abritent à temps."},
		{"text": "Foncer avant que la chaleur n'épuise vos troupes", "move": "charge", "risk": 2, "requires_class": "Légère",
		"p": {"fast": 1.0, "tank": -0.3}, "e": {"ranged": 0.4},
		"good": "Vos plus rapides couvrent la distance avant que le soleil ne pèse sur eux : la charge frappe encore fraîche.",
		"bad": "Le soleil tape fort et la plaine est longue : vos coureurs arrivent essoufflés, bien après que l'ennemi se soit mis en garde."},
	]},
	# -------------------------------------------------------------- engagement --
	{"id": "shield_wall", "phase": "engagement", "kind": "assault", "terrain": "",
	"text": "{foe} resserrent leurs rangs en un mur compact de boucliers et de lances.",
	"choices": [
		{"text": "Briser le mur par un assaut frontal de vos plus solides", "move": "charge", "risk": 1, "requires_class": "Lourde",
		"p": {"tank": 1.0, "melee": 0.6, "ranged": -0.3}, "e": {"tank": -0.7, "melee": -0.3, "fast": 0.2},
		"good": "Votre poussée fait céder le mur en plein centre.",
		"bad": "Le mur tient et vos assaillants s'y écrasent."},
		{"text": "Le contourner et frapper ses flancs", "move": "flank", "risk": 2,
		"p": {"fast": 1.0, "flying": 0.4, "tank": -0.4}, "e": {"tank": 0.5, "fast": -0.5, "ranged": 0.3},
		"good": "Un mur ne pivote pas : vos flanqueurs le disloquent de côté.",
		"bad": "Leurs réserves couvrent les flancs à temps : votre manœuvre échoue."},
		{"text": "L'user à distance avant d'engager", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.6, "melee": -0.4}, "e": {"tank": -0.6, "ranged": -0.3},
		"good": "Sous vos volées répétées, le mur s'effrite pièce par pièce.",
		"bad": "Leurs boucliers arrêtent l'essentiel de vos tirs."},
	]},
	{"id": "volley", "phase": "engagement", "kind": "assault", "terrain": "",
	"text": "Une nuée de traits s'abat sur vos lignes : les tireurs {de_foe} se sont déployés sur un point haut.",
	"choices": [
		{"text": "Se couvrir et avancer sous les boucliers de vos plus lourds", "move": "advance", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 1.0, "melee": 0.3}, "e": {"ranged": -0.5},
		"good": "Les traits ricochent sur vos boucliers : vous arrivez au contact presque intacts.",
		"bad": "Trop lents et trop exposés, vous perdez beaucoup de monde sous les traits."},
		{"text": "Charger à travers la volée avant qu'ils ne rechargent", "move": "charge", "risk": 2,
		"p": {"fast": 1.0, "melee": 0.5, "ranged": -0.2}, "e": {"ranged": 0.5, "tank": -0.3},
		"good": "Vous êtes sur eux avant la volée suivante : ils rompent la formation.",
		"bad": "La charge se fait faucher à mi-chemin, avant même d'atteindre leurs lignes."},
		{"text": "Riposter avec vos propres tireurs et vos volants", "move": "hold", "risk": 1, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.8}, "e": {"ranged": -0.7, "tank": 0.3},
		"good": "Vos tirs réduisent leurs archers au silence.",
		"bad": "Armés de leur position haute, ils gagnent le duel de tirs."},
	]},
	{"id": "cavalry", "phase": "engagement", "kind": "assault", "terrain": "",
	"text": "Leurs éléments les plus rapides se rassemblent pour charger votre flanc : {foe} tentent de vous prendre de vitesse.",
	"choices": [
		{"text": "Former une haie serrée face à la charge", "move": "hold", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 0.9, "melee": 0.6}, "e": {"fast": -0.8},
		"good": "Leur charge s'empale sur votre ligne compacte et se disperse.",
		"bad": "Sans assez de solidité dans vos rangs, leur charge ouvre une brèche."},
		{"text": "Les devancer : charger les premiers pour briser leur élan", "move": "charge", "risk": 2,
		"p": {"fast": 0.9, "melee": 0.6, "tank": -0.2}, "e": {"fast": -0.3, "ranged": 0.4},
		"good": "Vous les cueillez avant qu'ils ne prennent de la vitesse : leur charge avorte.",
		"bad": "Trop lents à réagir, vous heurtez leur charge de plein fouet."},
		{"text": "Les faire cribler par vos tireurs pendant qu'ils s'élancent", "move": "hold", "risk": 1, "requires_class": "Distance",
		"p": {"ranged": 0.9, "flying": 0.5, "tank": -0.2}, "e": {"fast": -0.5},
		"good": "Frappés en plein galop, leurs cavaliers s'effondrent avant le contact.",
		"bad": "Trop rapides pour vos tireurs, ils passent à travers."},
	]},
	{"id": "war_beasts", "phase": "engagement", "kind": "assault", "terrain": "",
	"text": "{foe} lâchent leurs bêtes de guerre contre vos lignes dans un fracas de cris et de chaînes.",
	"choices": [
		{"text": "Tenir fermement et les recevoir sur vos piques", "move": "hold", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 0.9, "melee": 0.5}, "e": {"fast": -0.3, "tank": -0.4},
		"good": "Les bêtes s'empalent sur votre ligne et la charge se disloque.",
		"bad": "Trop peu de solidité dans vos rangs : les bêtes percent votre première ligne."},
		{"text": "Les abattre à distance avant l'impact", "move": "hold", "risk": 1, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.5}, "e": {"fast": -0.5, "tank": -0.2},
		"good": "Criblées de traits, les bêtes s'effondrent avant d'atteindre vos lignes.",
		"bad": "Leur cuir épais arrête l'essentiel de vos tirs."},
		{"text": "S'ouvrir pour les laisser passer et refermer les rangs derrière elles", "move": "retreat", "risk": 2,
		"p": {"fast": 0.6, "melee": 0.5, "tank": -0.2}, "e": {"fast": -0.3, "tank": 0.3},
		"good": "Les bêtes traversent vos lignes sans les briser et se retrouvent isolées de leurs maîtres.",
		"bad": "Le mouvement crée un désordre dans lequel les bêtes causent des ravages."},
	]},
	{"id": "sorcery", "phase": "engagement", "kind": "assault", "terrain": "",
	"text": "Des incantations montent des rangs ennemis : {foe} préparent un sortilège dévastateur.",
	"choices": [
		{"text": "Charger avant qu'ils n'achèvent leur rituel", "move": "charge", "risk": 2,
		"p": {"fast": 0.8, "melee": 0.6}, "e": {"ranged": 0.7, "tank": -0.3},
		"good": "Leurs incantateurs, sans défense en mêlée, brisent leur rituel sous vos coups.",
		"bad": "Leur garde protège les incantateurs et vous arrivez trop tard."},
		{"text": "Les cibler avec vos tireurs et vos volants", "move": "hold", "risk": 1, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.7}, "e": {"ranged": -0.2, "flying": -0.4},
		"good": "Un tir bien placé interrompt l'incantation.",
		"bad": "Le sortilège s'achève : vos tireurs sont fauchés en pleine ligne de tir."},
		{"text": "Disperser vos rangs pour limiter les dégâts du sortilège", "move": "retreat", "risk": 0,
		"p": {"fast": 0.6, "flying": 0.3, "tank": -0.2}, "e": {"ranged": -0.4},
		"good": "Le sortilège s'abat sur un terrain vide : vous n'en subissez presque rien.",
		"bad": "Trop dispersés, vous ne parvenez plus à contre-attaquer efficacement."},
	]},
	{"id": "siege_engines", "phase": "engagement", "kind": "assault", "terrain": "",
	"text": "{foe} déploient des machines de guerre : balistes et catapultes se mettent en batterie.",
	"choices": [
		{"text": "Se ruer sur les machines avant qu'elles ne tirent", "move": "charge", "risk": 2, "requires_class": "Légère",
		"p": {"fast": 0.9, "melee": 0.5, "tank": -0.2}, "e": {"ranged": 0.5, "tank": -0.3},
		"good": "Vous submergez les servants avant la première salve.",
		"bad": "Les machines tirent à bout portant sur votre charge."},
		{"text": "Disperser vos formations pour réduire leur efficacité", "move": "hold", "risk": 0,
		"p": {"fast": 0.4, "flying": 0.3, "ranged": 0.2, "tank": -0.3}, "e": {"ranged": -0.3, "tank": 0.1},
		"good": "Les projectiles tombent dans le vide : vos rangs éclatés sont un mauvais tir.",
		"bad": "Éparpillés, vous ne présentez plus de front cohérent à leur assaut."},
		{"text": "Les détruire par une frappe aérienne", "move": "flank", "risk": 1, "requires_class": "Distance",
		"p": {"flying": 1.0, "fast": 0.4}, "e": {"flying": -0.6, "ranged": -0.3},
		"good": "Vos volants incendient les machines avant qu'elles ne puissent pivoter.",
		"bad": "Leurs tireurs abattent vos volants avant qu'ils n'atteignent les machines."},
	]},
	{"id": "skirmish", "phase": "engagement", "kind": "assault", "terrain": "",
	"text": "Les escarmoucheurs {de_foe} harcèlent vos flancs, mordant puis se repliant avant que vous ne ripostiez.",
	"choices": [
		{"text": "Ignorer les piqûres et garder la formation", "move": "hold", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 0.8, "melee": 0.3}, "e": {"fast": -0.5},
		"good": "Votre formation compacte encaisse sans broncher : leurs raids s'épuisent.",
		"bad": "Sans réponse, les piqûres s'accumulent et entament votre moral."},
		{"text": "Lancer vos plus rapides à leurs trousses", "move": "advance", "risk": 2, "requires_class": "Légère",
		"p": {"fast": 1.0, "flying": 0.5, "tank": -0.4}, "e": {"fast": -0.4, "ranged": 0.3},
		"good": "Vos poursuivants rattrapent les harceleurs et les taillent en pièces.",
		"bad": "Ils vous entraînent loin de vos lignes, dans un piège."},
		{"text": "Faire semblant de céder pour les attirer dans une embuscade", "move": "retreat", "risk": 1,
		"p": {"ranged": 0.6, "melee": 0.4, "fast": 0.3}, "e": {"fast": -0.1, "melee": 0.3},
		"good": "Ils s'engouffrent dans votre piège et y laissent la moitié de leurs escarmoucheurs.",
		"bad": "Ils flairent la ruse et vous laissent vous affaiblir seuls."},
	]},
	{"id": "mud_engagement", "phase": "engagement", "kind": "assault", "terrain": "", "requires_weather": ["rain", "storm"],
	"text": "Le combat s'engage dans la boue : chaque pas coûte cher, et {foe} en profitent autant que vous.",
	"choices": [
		{"text": "Enfoncer leur ligne avec vos plus lourds, peu gênés par la boue", "move": "charge", "risk": 1, "requires_class": "Lourde",
		"p": {"tank": 1.0, "melee": 0.3, "fast": -0.3}, "e": {"tank": -0.4},
		"good": "Le poids de vos unités les plus lourdes compte double dans la boue : elles s'enfoncent dans leurs lignes sans ralentir.",
		"bad": "Même vos plus solides peinent à avancer dans cette boue : la charge s'essouffle avant l'impact."},
		{"text": "Les cribler à distance pendant qu'ils patinent dans la boue", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0}, "e": {"fast": -0.5, "tank": 0.2},
		"good": "Englués dans la boue, ils sont des cibles faciles : vos tireurs les abattent avant qu'ils ne puissent charger.",
		"bad": "La pluie continue trouble la visée de vos tireurs : trop de traits se perdent avant d'atteindre leurs cibles embourbées."},
		{"text": "Tenir vos positions et laisser la pluie user leur moral", "move": "hold", "risk": 0,
		"p": {"tank": 0.4, "melee": 0.3}, "e": {"fast": -0.2},
		"good": "Trempés et gelés, leurs rangs commencent à douter pendant que les vôtres tiennent bon.",
		"bad": "L'attente sous la pluie mine autant votre moral que le leur : rien ne se décide, et ils reprennent l'initiative."},
	]},
	{"id": "fog_ambush", "phase": "engagement", "kind": "assault", "terrain": "", "requires_weather": ["fog"],
	"text": "Le brouillard ne s'est pas levé : dans cette purée de pois, {foe} pourraient être partout, ou nulle part.",
	"choices": [
		{"text": "Resserrer les rangs pour ne pas se perdre de vue", "move": "hold", "risk": 0,
		"p": {"tank": 0.5, "melee": 0.3}, "e": {"fast": 0.2},
		"good": "Votre formation serrée traverse le brouillard sans se disperser et absorbe leur assaut surprise sans céder.",
		"bad": "Même serrés, vous n'entendez l'ennemi que trop tard : le choc initial vous prend de court."},
		{"text": "Envoyer vos plus légers en éclaireurs silencieux", "move": "advance", "risk": 2, "requires_class": "Légère",
		"p": {"fast": 0.9, "tank": -0.4}, "e": {"ranged": 0.3},
		"good": "Vos éclaireurs les plus légers se glissent dans la brume et reviennent avec un plan d'attaque exact : la surprise est totale.",
		"bad": "Vos éclaireurs se perdent dans le brouillard et reviennent bredouilles, quand ils reviennent : vous avancez à l'aveugle."},
		{"text": "Tirer au son plutôt qu'à vue", "move": "hold", "risk": 1, "requires_class": "Distance",
		"p": {"ranged": 0.8}, "e": {"melee": 0.3},
		"good": "Vos tireurs, habitués à viser au son, touchent bien plus qu'ils ne devraient dans cette purée de pois.",
		"bad": "Sans rien voir, vos tireurs gaspillent leurs traits sur des ombres : la brume protège mieux l'ennemi que vous ne le pensiez."},
	]},
	{"id": "beast_charge_light", "phase": "engagement", "kind": "assault", "terrain": "",
	"text": "{foe} lancent leurs éclaireurs les plus rapides en tenailles sur vos deux flancs à la fois.",
	"choices": [
		{"text": "Opposer vos propres unités légères, flanc pour flanc", "move": "advance", "risk": 1, "requires_class": "Légère",
		"p": {"fast": 1.0, "melee": 0.2}, "e": {"fast": -0.4},
		"good": "Vos éclaireurs rendent coup pour coup : la tenaille adverse se referme sur du vide des deux côtés.",
		"bad": "Trop peu nombreux face à leur double manœuvre, vos éclaireurs sont débordés sur les deux flancs à la fois."},
		{"text": "Former un carré et absorber les deux charges", "move": "hold", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 1.0}, "e": {"fast": -0.6},
		"good": "Votre carré de troupes lourdes encaisse les deux charges sans fléchir : ils s'y brisent des deux côtés.",
		"bad": "Le carré tient d'un côté mais cède de l'autre, faute d'assez de solidité pour couvrir les deux flancs."},
		{"text": "Laisser les tenailles se refermer sur une poche vide", "move": "retreat", "risk": 2,
		"p": {"fast": 0.5, "tank": 0.3}, "e": {"melee": 0.2},
		"good": "Vous ouvrez le centre au bon moment : leurs deux flancs se rejoignent en ne trouvant personne, et se gênent eux-mêmes.",
		"bad": "La manœuvre est trop risquée : vos propres troupes se marchent dessus en se retirant, et l'ennemi en profite."},
	]},
	# --------------------------------------------------------------- décisive --
	{"id": "chief", "phase": "decisive", "kind": "assault", "terrain": "",
	"text": "Leur chef s'expose un instant au cœur de la mêlée, entouré d'une garde réduite. {foe} se battent avec plus d'acharnement encore autour de lui.",
	"choices": [
		{"text": "Frappe chirurgicale : vos plus rapides le visent", "move": "flank", "risk": 2,
		"p": {"fast": 1.0, "flying": 0.6, "tank": -0.3}, "e": {"tank": -0.4, "ranged": 0.2},
		"good": "Leur chef tombe : la résistance se fissure d'un coup.",
		"bad": "Sa garde referme les rangs et vos assassins se retrouvent isolés."},
		{"text": "Percée frontale menée par vos plus solides", "move": "charge", "risk": 1, "requires_class": "Lourde",
		"p": {"tank": 1.0, "melee": 0.5}, "e": {"tank": -0.5, "melee": -0.2},
		"good": "Vous enfoncez leur centre et atteignez leur chef.",
		"bad": "Leur garde rapprochée arrête net votre poussée."},
		{"text": "Le cibler à distance pour décapiter leur commandement", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.5}, "e": {"ranged": -0.4, "tank": -0.3},
		"good": "Un tir bien ajusté le fait chuter : leur ligne perd sa cohésion.",
		"bad": "Sa garde le couvre : vos tirs se perdent dans la mêlée."},
	]},
	{"id": "reserves", "phase": "decisive", "kind": "assault", "terrain": "",
	"text": "Vos lignes fléchissent sous la pression {de_foe}. Il vous reste des forces fraîches à engager.",
	"choices": [
		{"text": "Engager toutes les réserves d'un coup", "move": "charge", "risk": 2,
		"p": {"melee": 0.8, "tank": 0.6, "ranged": -0.2}, "e": {"melee": -0.2, "tank": -0.3},
		"good": "Le poids de vos réserves fait basculer la bataille.",
		"bad": "Engagées trop tôt, vos réserves s'épuisent sans emporter la décision."},
		{"text": "Faire tourner vos unités pour soulager les plus éprouvées", "move": "hold", "risk": 0,
		"p": {"tank": 0.5, "melee": 0.3, "ranged": 0.3}, "e": {"fast": -0.2},
		"good": "Votre ligne se stabilise : ils butent sur des troupes fraîches.",
		"bad": "Le mouvement de rotation crée un vide dans lequel ils s'engouffrent."},
		{"text": "Abriter vos tireurs derrière la ligne et tenir la position", "move": "hold", "risk": 1, "requires_class": "Distance",
		"p": {"ranged": 0.7, "tank": 0.5, "flying": 0.2}, "e": {"melee": -0.3, "fast": -0.3},
		"good": "Votre ligne tient et vos tireurs éclaircissent leurs rangs.",
		"bad": "Sans réserves engagées, la pression ne se relâche pas et vous cédez du terrain."},
	]},
	{"id": "rout", "phase": "decisive", "kind": "assault", "terrain": "",
	"text": "La ligne {de_foe} vacille : c'est le moment d'exploiter cet avantage.",
	"choices": [
		{"text": "Consolider vos gains sans rompre la formation", "move": "hold", "risk": 0,
		"p": {"tank": 0.6, "ranged": 0.3}, "e": {"melee": -0.2},
		"good": "Vous tenez le terrain conquis et laissez leur moral s'effondrer.",
		"bad": "Vous leur laissez le temps de se ressaisir."},
		{"text": "Poursuivre les fuyards avec vos plus rapides", "move": "flank", "risk": 1, "requires_class": "Légère",
		"p": {"fast": 1.0, "flying": 0.6, "tank": -0.5}, "e": {"fast": -0.4, "ranged": 0.5},
		"good": "Vos poursuivants fauchent les fuyards avant qu'ils ne se regroupent.",
		"bad": "Les fuyards se regroupent hors d'atteinte de vos plus lents."},
		{"text": "Percée totale au centre avec tout ce que vous avez", "move": "charge", "risk": 2,
		"p": {"melee": 0.9, "tank": 0.4}, "e": {"tank": -0.6, "melee": -0.2},
		"good": "Rien n'arrête votre percée : leur commandement est submergé.",
		"bad": "Leur cœur de résistance tient et votre percée s'enlise."},
	]},
	{"id": "trap", "phase": "decisive", "kind": "assault", "terrain": "",
	"text": "Le repli apparent {de_foe} n'était qu'un piège : une seconde ligne, jusque-là cachée, vous attend.",
	"choices": [
		{"text": "Rompre le contact et vous replier en bon ordre", "move": "retreat", "risk": 0,
		"p": {"fast": 0.5, "tank": 0.5, "flying": 0.3}, "e": {"melee": -0.2},
		"good": "Votre repli méthodique sauve l'essentiel de la troupe et reprend l'initiative.",
		"bad": "Le repli tourne à la déroute : ils vous poursuivent l'épée dans les reins."},
		{"text": "Foncer au cœur du piège avant qu'il ne se referme", "move": "charge", "risk": 2,
		"p": {"tank": 0.7, "melee": 0.6}, "e": {"ranged": 0.3, "tank": -0.4},
		"good": "Votre audace les prend de court : leur piège se referme sur du vide.",
		"bad": "Le piège se referme sur vous, et il n'y a plus d'issue."},
		{"text": "Percer par le flanc le plus faible", "move": "flank", "risk": 1,
		"p": {"fast": 0.8, "flying": 0.5, "tank": -0.3}, "e": {"tank": 0.2, "ranged": 0.3, "fast": -0.5},
		"good": "Vous trouvez la faille dans leur dispositif et vous vous en échappez en force.",
		"bad": "Le flanc que vous croyiez faible était le mieux gardé."},
	]},
	{"id": "standard", "phase": "decisive", "kind": "assault", "terrain": "",
	"text": "Le porte-étendard {de_foe} se dresse au centre de leur ligne, rassemblant les fuyards.",
	"choices": [
		{"text": "Abattre le porte-étendard à distance", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.5}, "e": {"ranged": -0.2, "tank": -0.3},
		"good": "L'étendard tombe et leur moral s'effondre avec lui.",
		"bad": "Sa garde le couvre de ses boucliers : vos tirs se perdent."},
		{"text": "Le charger avec vos plus rapides", "move": "charge", "risk": 2, "requires_class": "Légère",
		"p": {"fast": 1.0, "melee": 0.5}, "e": {"fast": -0.4, "ranged": 0.3},
		"good": "Vos cavaliers le renversent avant que la garde ne réagisse.",
		"bad": "Votre charge se brise sur un mur de piques."},
		{"text": "Ignorer l'étendard et écraser leur centre", "move": "advance", "risk": 1,
		"p": {"tank": 0.8, "melee": 0.6}, "e": {"melee": -0.4, "tank": -0.4},
		"good": "Leur centre cède : l'étendard n'est plus qu'un morceau de tissu.",
		"bad": "Tant que l'étendard flotte, ils se rallient et tiennent."},
	]},
	{"id": "reinforcements", "phase": "decisive", "kind": "assault", "terrain": "",
	"text": "Des renforts {de_foe} apparaissent à l'horizon : il faut conclure vite.",
	"choices": [
		{"text": "Tout jouer sur un dernier assaut", "move": "charge", "risk": 2,
		"p": {"melee": 0.8, "tank": 0.5, "fast": 0.3}, "e": {"tank": -0.4, "melee": -0.3},
		"good": "Votre assaut désespéré emporte leur ligne avant l'arrivée des renforts.",
		"bad": "Épuisés, vous êtes pris entre leurs lignes et les renforts."},
		{"text": "Frapper leurs renforts avant leur jonction", "move": "flank", "risk": 1, "requires_class": "Légère",
		"p": {"fast": 0.9, "flying": 0.5}, "e": {"ranged": 0.3, "fast": -0.4},
		"good": "Vous taillez leurs renforts en pièces avant qu'ils ne rejoignent la bataille.",
		"bad": "Leurs renforts sont plus nombreux que prévu et vous repoussent."},
		{"text": "Se retrancher pour les recevoir", "move": "hold", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 0.8, "ranged": 0.4}, "e": {"fast": -0.3, "melee": -0.2},
		"good": "Retranchés, vous brisez leurs vagues successives.",
		"bad": "Vous laissez le temps aux deux forces de se joindre : vous êtes submergés."},
	]},
	{"id": "clear_shot", "phase": "decisive", "kind": "assault", "terrain": "", "requires_weather": ["sunny"],
	"text": "Le soleil est haut et sans complaisance : dans cette lumière crue, pas un mouvement {de_foe} n'échappe à vos observateurs.",
	"choices": [
		{"text": "Frapper leur point faible, repéré à la longue-vue", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.3}, "e": {"tank": -0.4},
		"good": "Vos tireurs, guidés par une vue parfaite, frappent exactement là où ça fait mal : leur ligne se fissure net.",
		"bad": "Ils ont vu venir vos tireurs aussi clairement que vous les avez vus : l'échange de tirs ne décide de rien."},
		{"text": "Charger sans attendre, pendant qu'ils sont encore éblouis", "move": "charge", "risk": 2, "requires_class": "Légère",
		"p": {"fast": 0.9, "melee": 0.4}, "e": {"ranged": 0.3},
		"good": "Le soleil dans leur dos, vos plus rapides fondent sur eux avant qu'ils n'aient pu s'accoutumer à la lumière.",
		"bad": "Vous comptiez sur leur éblouissement, mais ils s'étaient déjà mis à l'ombre : votre charge les trouve prêts."},
		{"text": "Avancer en masse, bannières au vent, pour briser leur moral", "move": "advance", "risk": 1, "requires_class": "Lourde",
		"p": {"tank": 0.8, "melee": 0.4}, "e": {"melee": -0.3},
		"good": "Vue de loin sous ce ciel clair, votre masse compacte suffit à elle seule à briser leur volonté de se battre.",
		"bad": "Ils voient venir votre masse d'aussi loin que vous la leur montrez : le temps de réagir ne leur a jamais manqué."},
	]},
	{"id": "elite_guard", "phase": "decisive", "kind": "assault", "terrain": "",
	"text": "Leur garde d'élite forme un dernier rempart autour de leur commandement : {foe} n'ont plus rien derrière eux.",
	"choices": [
		{"text": "Briser ce rempart de front, masse contre masse", "move": "charge", "risk": 1, "requires_class": "Lourde",
		"p": {"tank": 1.0, "melee": 0.4}, "e": {"tank": -0.5},
		"good": "Vos unités les plus lourdes l'emportent dans ce duel de masse : le dernier rempart cède d'un bloc.",
		"bad": "Leur garde d'élite tient bon : votre poussée s'y use sans percer."},
		{"text": "Frapper vite avant qu'ils ne se referment", "move": "flank", "risk": 2, "requires_class": "Légère",
		"p": {"fast": 1.0}, "e": {"tank": -0.3},
		"good": "Trop rapides pour leur garde, vos éclaireurs se glissent entre les boucliers avant qu'ils ne se referment.",
		"bad": "Leur garde d'élite referme les rangs plus vite que vous ne l'aviez prévu : vos plus rapides s'y retrouvent piégés."},
		{"text": "Les cribler jusqu'à ce que le rempart s'effrite", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0}, "e": {"tank": -0.3},
		"good": "Volée après volée, le rempart s'effrite : leur garde d'élite finit par céder sans même être chargée.",
		"bad": "Leur garde d'élite, bien équipée, absorbe l'essentiel de vos tirs sans faiblir."},
	]},
	# --------------------------------------------------------------- raid (Empire) --
	{"id": "raid_approach", "phase": "approach", "kind": "raid", "terrain": "walls",
	"text": "{foe} apparaissent à l'horizon, marchant droit sur les murs de votre Dominion.",
	"choices": [
		{"text": "Tenir les murs et attendre l'assaut", "move": "hold", "risk": 0,
		"p": {"tank": 0.8, "ranged": 0.6}, "e": {"fast": 0.2},
		"good": "Derrière vos murs, vous recevez leur assaut en position de force.",
		"bad": "Ils prennent leur temps et choisissent le point faible de votre enceinte."},
		{"text": "Sortie de la garnison pour briser leur élan avant les murs", "move": "charge", "risk": 2,
		"p": {"melee": 0.8, "fast": 0.6, "tank": -0.2}, "e": {"ranged": 0.6, "tank": -0.4},
		"good": "Votre sortie les surprend en formation de marche et casse leur élan.",
		"bad": "Hors de vos murs, vous perdez l'avantage du terrain."},
		{"text": "Les cribler depuis les tours dès qu'ils approchent", "move": "hold", "risk": 1, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.5}, "e": {"tank": -0.4, "ranged": -0.3},
		"good": "Vos tours les harcèlent sans relâche : ils arrivent affaiblis au pied des murs.",
		"bad": "Trop couverts, ils avancent presque sans dommage."},
	]},
	{"id": "raid_engagement", "phase": "engagement", "kind": "raid", "terrain": "",
	"text": "{foe} dressent des échelles et amènent un bélier contre votre porte principale.",
	"choices": [
		{"text": "Concentrer vos défenseurs derrière la porte", "move": "hold", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 1.0, "melee": 0.5}, "e": {"melee": -0.4, "tank": -0.5},
		"good": "La porte tient bon sous les coups et les assaillants s'y épuisent.",
		"bad": "Vos défenseurs, trop peu nombreux ou trop légers, cèdent sous la pression du bélier."},
		{"text": "Faire pleuvoir huile et traits depuis les remparts", "move": "hold", "risk": 1, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.3}, "e": {"ranged": -0.3, "tank": -0.3},
		"good": "Les échelles brûlent et le bélier est abandonné dans la panique.",
		"bad": "Sous leurs boucliers, les assaillants ignorent en grande partie vos projectiles."},
		{"text": "Frapper leurs sapeurs par une porte dérobée", "move": "flank", "risk": 2,
		"p": {"fast": 1.0, "melee": 0.3}, "e": {"tank": 0.3, "fast": -0.4},
		"good": "Leurs sapeurs sont taillés en pièces et le bélier brûle.",
		"bad": "Leur escorte vous attendait : la sortie tourne au désastre."},
	]},
	{"id": "raid_decisive", "phase": "decisive", "kind": "raid", "terrain": "",
	"text": "Une brèche s'ouvre dans vos défenses : {foe} s'y engouffrent.",
	"choices": [
		{"text": "Colmater la brèche avec vos plus lourds", "move": "hold", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 1.0, "melee": 0.4}, "e": {"melee": -0.3, "tank": -0.3},
		"good": "La brèche est rebouchée par un mur vivant : l'assaut reflue.",
		"bad": "Vous n'avez pas assez de solidité pour tenir l'ouverture."},
		{"text": "Contre-attaquer par la brèche pour les rejeter dehors", "move": "charge", "risk": 2,
		"p": {"melee": 0.8, "fast": 0.5}, "e": {"ranged": 0.4, "tank": -0.4},
		"good": "Vous les repoussez d'un seul élan, jusqu'au-delà des murs.",
		"bad": "Votre contre-attaque se perd dans la mêlée et laisse la brèche béante."},
		{"text": "Se replier sur le cœur du Dominion et y tenir", "move": "retreat", "risk": 0,
		"p": {"tank": 0.5, "ranged": 0.4}, "e": {"fast": -0.3},
		"good": "Regroupés sur un front réduit, vous tenez sans céder plus de terrain.",
		"bad": "Le repli leur abandonne trop de terrain et de temps."},
	]},
	# ------------------------------------------------- approche (variantes) --
	{"id": "canyon", "phase": "approach", "kind": "assault", "terrain": "canyon",
	"text": "Le chemin s'enfonce dans un canyon étroit. {foe} pourraient vous y guetter du haut des parois.",
	"choices": [
		{"text": "Traverser au pas de charge avant qu'ils ne réagissent", "move": "charge", "risk": 1,
		"p": {"fast": 0.8, "melee": 0.4, "tank": 0.2, "ranged": -0.3}, "e": {"ranged": 0.4, "tank": -0.2},
		"good": "Vous franchissez le défilé avant toute embuscade et débouchez en force.",
		"bad": "L'embuscade se déclenche à mi-parcours : vous êtes pris sous les tirs des parois."},
		{"text": "Envoyer vos volants reconnaître les crêtes, puis avancer", "move": "advance", "risk": 0, "requires_class": "Distance",
		"p": {"flying": 1.0, "ranged": 0.4, "tank": 0.2}, "e": {"ranged": -0.3, "flying": -0.5},
		"good": "Vos éclaireurs ailés repèrent l'embuscade : vous la contournez sans perte.",
		"bad": "Vos volants sont abattus dès qu'ils dépassent la crête."},
		{"text": "Avancer sous les boucliers de vos plus lourds", "move": "advance", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 1.0, "melee": 0.3}, "e": {"ranged": -0.6, "fast": 0.2},
		"good": "Les traits ricochent sur vos boucliers : le canyon est franchi au prix de quelques blessés.",
		"bad": "Trop lents dans ce défilé, vous êtes harcelés sans relâche."},
	]},
	{"id": "ruins", "phase": "approach", "kind": "assault", "terrain": "ruins",
	"text": "Les ruines d'un ancien village s'étendent entre vous et {foe} : murs éboulés, ruelles étroites, caves béantes.",
	"choices": [
		{"text": "Nettoyer les ruines maison par maison avec vos combattants de mêlée", "move": "advance", "risk": 1,
		"p": {"melee": 0.9, "tank": 0.5, "ranged": -0.2}, "e": {"melee": -0.2, "fast": 0.3, "ranged": 0.2},
		"good": "Vous les délogez un à un : les ruelles étroites annulent leur nombre.",
		"bad": "Chaque ruelle est un piège où vos hommes se font harceler."},
		{"text": "Prendre les hauteurs des murs éboulés avec vos tireurs", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.3}, "e": {"melee": 0.4, "ranged": -0.4},
		"good": "Postés sur les murs, vos tireurs balaient les ruelles.",
		"bad": "Leurs tireurs occupent déjà les meilleurs postes."},
		{"text": "Contourner les ruines par l'extérieur pour frapper leur camp", "move": "flank", "risk": 2,
		"p": {"fast": 0.9, "flying": 0.4, "tank": -0.5}, "e": {"ranged": 0.5, "melee": 0.2, "tank": 0.2},
		"good": "Vous tombez sur leurs arrières pendant qu'ils gardent les ruines.",
		"bad": "Le détour vous expose en terrain découvert, et ils vous voient venir."},
	]},
	{"id": "marsh", "phase": "approach", "kind": "assault", "terrain": "marsh",
	"text": "Un marais fétide s'étend devant le camp {de_foe}. Le sol y est traître et l'eau, stagnante.",
	"choices": [
		{"text": "Suivre la chaussée en colonne, boucliers levés", "move": "advance", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 0.7, "melee": 0.4, "fast": -0.2}, "e": {"ranged": -0.7, "fast": 0.2},
		"good": "La colonne suit la chaussée sans s'enliser et atteint leur camp en bon ordre.",
		"bad": "Sur cette chaussée étroite, vous n'êtes qu'une cible facile pour leurs tireurs."},
		{"text": "Traverser par les airs avec vos plus légers", "move": "flank", "risk": 2, "requires_class": "Distance",
		"p": {"flying": 1.0, "fast": 0.6, "tank": -0.9}, "e": {"melee": 0.5, "tank": 0.4, "flying": -0.5},
		"good": "Vous êtes de l'autre côté avant que leurs lourds ne puissent vous atteindre à travers la vase.",
		"bad": "Vos volants passent, mais le gros de votre troupe reste embourbé loin derrière."},
		{"text": "Feindre la retraite pour les attirer dans la vase", "move": "retreat", "risk": 1,
		"p": {"fast": 0.6, "ranged": 0.5, "melee": 0.2}, "e": {"tank": 0.8, "melee": 0.3, "fast": -0.4, "flying": -0.2},
		"good": "Aveuglés par la poursuite, leurs plus lourds s'enlisent dans la vase.",
		"bad": "Ils ne mordent pas à l'hameçon : votre repli n'est qu'un recul."},
	]},
	{"id": "storm", "phase": "approach", "kind": "assault", "terrain": "storm", "requires_weather": ["storm"],
	"text": "Un orage éclate : la pluie fouette la plaine et la visibilité tombe à quelques dizaines de pas. {foe} n'ont pas bougé.",
	"choices": [
		{"text": "Profiter du vacarme pour avancer et frapper au corps à corps", "move": "charge", "risk": 1,
		"p": {"melee": 0.8, "fast": 0.4, "tank": 0.3, "ranged": -0.7, "flying": -0.3}, "e": {"ranged": 0.7, "tank": -0.2},
		"good": "Leurs arcs sont inutiles sous la pluie : le combat rapproché tourne à votre avantage.",
		"bad": "Dans la boue et la pluie, votre charge perd tout son élan."},
		{"text": "Attendre l'éclaircie en position défensive", "move": "hold", "risk": 0,
		"p": {"tank": 0.6, "melee": 0.3, "ranged": 0.2}, "e": {"fast": 0.1, "melee": -0.1},
		"good": "L'orage passe et vous retrouvez la maîtrise du terrain sans avoir perdu un homme.",
		"bad": "Ils profitent de l'orage pour se réorganiser et se renforcer."},
		{"text": "Envoyer vos volants harceler leurs lignes sous l'orage", "move": "advance", "risk": 2, "requires_class": "Distance",
		"p": {"flying": 0.9, "fast": 0.3, "ranged": -0.2, "tank": -0.4}, "e": {"ranged": -0.3, "flying": -0.6},
		"good": "Invisibles dans la tourmente, vos volants sèment le désordre dans leurs rangs.",
		"bad": "Les vents rabattent vos volants et les jettent contre leurs lances."},
	]},
	{"id": "bridge", "phase": "approach", "kind": "assault", "terrain": "bridge",
	"text": "Un pont de pierre enjambe la rivière. {foe} l'ont barricadé et gardent l'autre rive.",
	"choices": [
		{"text": "Charger le pont pour l'emporter d'un seul élan", "move": "charge", "risk": 2,
		"p": {"tank": 0.7, "melee": 0.6, "fast": 0.3}, "e": {"tank": -0.6, "ranged": -0.5},
		"good": "La barricade vole en éclats sous votre charge et vous prenez pied sur l'autre rive.",
		"bad": "Sur ce pont étroit, votre charge se fait faucher par leurs tirs."},
		{"text": "Cribler le pont de traits pour dégager les défenseurs", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.4}, "e": {"tank": -0.5, "ranged": -0.3, "melee": 0.2},
		"good": "Sous vos volées, la barricade se vide de ses défenseurs.",
		"bad": "Derrière la barricade, ils encaissent vos tirs presque sans dommage."},
		{"text": "Chercher un autre passage et prendre la barricade à revers", "move": "flank", "risk": 1,
		"p": {"fast": 0.9, "flying": 0.6, "tank": -0.7}, "e": {"fast": -0.4, "ranged": 0.4},
		"good": "Vous traversez plus loin et surgissez derrière leur barricade.",
		"bad": "Le détour prend trop de temps : ils ont eu le loisir de renforcer les deux rives."},
	]},
	# ------------------------------------------------ raid (Empire), variantes --
	{"id": "raid_approach_scouts", "phase": "approach", "kind": "raid", "terrain": "walls",
	"text": "Les éclaireurs {de_foe} pillent vos avant-postes pendant que le gros de leur troupe approche.",
	"choices": [
		{"text": "Rappeler les avant-postes derrière les murs", "move": "retreat", "risk": 0,
		"p": {"tank": 0.6, "ranged": 0.4}, "e": {"fast": -0.3},
		"good": "Vos avant-postes se replient sans perte : ils font face groupés aux murs.",
		"bad": "Le repli laisse leurs éclaireurs piller librement vos réserves extérieures."},
		{"text": "Envoyer vos plus rapides briser les pillards", "move": "charge", "risk": 1, "requires_class": "Légère",
		"p": {"fast": 0.9, "melee": 0.5}, "e": {"fast": -0.3, "ranged": 0.3},
		"good": "Les pillards sont taillés en pièces : leur avant-garde n'est plus qu'un souvenir.",
		"bad": "Vos rapides tombent sur le gros de la troupe et se font massacrer."},
		{"text": "Couvrir le repli depuis les remparts", "move": "hold", "risk": 0, "requires_class": "Distance",
		"p": {"ranged": 1.0, "flying": 0.3}, "e": {"melee": -0.2},
		"good": "Vos tireurs couvrent le repli : les pillards ne rentrent pas dans le fort.",
		"bad": "Trop peu de tireurs pour dissuader leurs éclaireurs."},
	]},
	{"id": "raid_engagement_sappers", "phase": "engagement", "kind": "raid", "terrain": "",
	"text": "{foe} sapent la muraille : un pan de mur menace de s'écrouler.",
	"choices": [
		{"text": "Contre-miner pour briser les sapeurs par en dessous", "move": "flank", "risk": 2,
		"p": {"melee": 0.6, "fast": 0.4}, "e": {"tank": 0.2, "melee": -0.3},
		"good": "Vos contre-mineurs les surprennent dans leur tunnel : la mine s'effondre sur eux.",
		"bad": "Le tunnel s'effondre sur vos propres hommes."},
		{"text": "Verser de l'huile bouillante sur les sapeurs", "move": "hold", "risk": 1,
		"p": {"ranged": 0.7, "tank": 0.3}, "e": {"tank": -0.5, "melee": -0.3},
		"good": "L'huile fait fuir les sapeurs et le mur tient.",
		"bad": "Leurs boucliers de sape encaissent l'huile sans dommage."},
		{"text": "Étayer le mur avec vos plus solides", "move": "hold", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 1.0}, "e": {"melee": -0.2},
		"good": "Vos plus solides tiennent le pan de mur à bout de bras jusqu'à la fin de l'assaut.",
		"bad": "Sans assez de solidité dans vos rangs, le mur cède."},
	]},
	{"id": "raid_decisive_gate", "phase": "decisive", "kind": "raid", "terrain": "",
	"text": "Les portes cèdent sous le bélier : {foe} s'engouffrent dans la cour de votre Dominion.",
	"choices": [
		{"text": "Tenir la cour, boucliers levés", "move": "hold", "risk": 0, "requires_class": "Lourde",
		"p": {"tank": 1.0, "melee": 0.5}, "e": {"melee": -0.3, "tank": -0.3},
		"good": "Votre mur de boucliers stoppe net leur élan dans la cour.",
		"bad": "Vos rangs sont trop clairsemés : ils débordent votre ligne."},
		{"text": "Faire tomber la herse sur leur avant-garde", "move": "hold", "risk": 1,
		"p": {"ranged": 0.5, "tank": 0.5}, "e": {"melee": -0.4, "fast": 0.2},
		"good": "La herse tombe : leur avant-garde est coupée du reste de la troupe.",
		"bad": "La herse se bloque : elle ne fait que retarder l'inévitable."},
		{"text": "Sortir par la poterne et les prendre à revers", "move": "flank", "risk": 2, "requires_class": "Légère",
		"p": {"fast": 0.9, "flying": 0.4, "tank": -0.4}, "e": {"ranged": 0.4, "tank": 0.2},
		"good": "Vous les prenez en tenaille dans la cour : leur assaut se disloque.",
		"bad": "La poterne était surveillée : vous tombez dans une contre-embuscade."},
	]},
]


## Enchaînement de phases pour `rounds` manches : approche -> engagements ->
## moments décisifs (ex. 3 : approche/engagement/décisif ; 5 : approche, 2
## engagements, 2 décisifs).
static func plan(rounds: int) -> Array[String]:
	var phases: Array[String] = []
	if rounds <= 1:
		phases.append("engagement")
		return phases
	phases.append("approach")
	var middle: int = rounds - 1
	var decisive_count: int = maxi(1, middle / 2)
	var engagement_count: int = middle - decisive_count
	for i in range(engagement_count):
		phases.append("engagement")
	for i in range(decisive_count):
		phases.append("decisive")
	return phases


## Tire les scénarios d'une bataille (sans répétition tant que le lot d'une
## phase le permet), dans l'ordre des phases de plan(). `weather` (voir
## WeatherManager.current, "" = inconnu/aucun effet) écarte du tirage tout
## scénario dont `requires_weather` ne le contient pas (un scénario sans cette
## clé, ou avec un tableau vide, reste éligible par n'importe quel temps) — et,
## à la phase d'approche seulement, privilégie carrément un scénario DÉDIÉ à
## la météo courante s'il y en a un dans le lot, plutôt que de le laisser
## simplement possible parmi des scénarios de terrain neutres : demandé, "la
## météo du mini jeu d'assaut sera directement liée à la météo sur la map".
static func draw(kind: String, rounds: int, rng: RandomNumberGenerator = null, weather: String = "") -> Array:
	var result: Array = []
	var used: Dictionary = {}
	for phase in plan(rounds):
		var pool: Array = []
		for s: Dictionary in SCENARIOS:
			if String(s["kind"]) == kind and String(s["phase"]) == phase:
				pool.append(s)
		var weather_ok: Array = pool.filter(func(s: Dictionary) -> bool:
			var req: Array = s.get("requires_weather", [])
			return req.is_empty() or req.has(weather))
		if not weather_ok.is_empty():
			pool = weather_ok
		if phase == "approach" and weather != "":
			var weather_specific: Array = pool.filter(func(s: Dictionary) -> bool: return (s.get("requires_weather", []) as Array).has(weather))
			if not weather_specific.is_empty():
				pool = weather_specific
		var fresh: Array = pool.filter(func(s: Dictionary) -> bool: return not used.has(s["id"]))
		if not fresh.is_empty():
			pool = fresh
		var idx: int = rng.randi_range(0, pool.size() - 1) if rng != null else randi_range(0, pool.size() - 1)
		used[pool[idx]["id"]] = true
		result.append(pool[idx])
	return result


## Remplace {foe} (sujet, avec majuscule initiale en début de phrase) et
## {de_foe} ("des orcs", "de la meute", "de l'armée...") dans le texte d'un
## scénario.
static func format_text(text: String, foe: String) -> String:
	var out: String = Loc.t(text)
	var capitalized: String = foe.substr(0, 1).to_upper() + foe.substr(1)
	var de_foe: String = ("des " + foe.substr(4)) if foe.begins_with("les ") else ("de " + foe)
	var result := ""
	var rest: String = out
	while true:
		var idx: int = rest.find("{foe}")
		if idx < 0:
			break
		var before: String = result + rest.substr(0, idx)
		var starts_sentence: bool = before.strip_edges().is_empty() or before.rstrip(" ").ends_with(".") or before.rstrip(" ").ends_with("!") or before.rstrip(" ").ends_with("?")
		result = before + (capitalized if starts_sentence else foe)
		rest = rest.substr(idx + 5)
	return (result + rest).replace("{de_foe}", de_foe)
