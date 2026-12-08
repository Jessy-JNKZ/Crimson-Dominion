# Console de développement

La console de commandes permet d'ajuster librement l'état de la partie
(ressources, unités, technologies...) sans passer par le jeu normal —
pratique pour tester rapidement un contenu (une invocation ultime, un
gisement de haut niveau, un bâtiment débloqué par une technologie tardive)
sans avoir à jouer des heures pour y accéder normalement.

## Ouverture

Appuyez sur la touche **²** (le pavé physique à gauche du "1", au-dessus de
Tab — même touche que le "~" des consoles de jeu anglophones) pour
ouvrir/fermer la console. Elle reste accessible depuis n'importe quelle
scène (Empire, Carte du monde, Assaut).

Tapez une commande dans le champ de saisie puis Entrée pour l'exécuter. Les
flèches Haut/Bas rappellent les commandes précédentes.

## Commandes

| Commande | Effet |
|---|---|
| `help` | Affiche la liste des commandes directement dans la console. |
| `give <ressource> <montant>` | Ajoute `montant` de la ressource `ressource` au stock actuel (relève au passage son plafond si besoin, pour ne pas afficher un stock au-delà de son propre maximum). Exemple : `give blood 500`. |
| `giveall <montant>` | Ajoute `montant` à **toutes** les ressources du jeu d'un coup (même logique de plafond que `give`). |
| `giveunit <unité> <nombre>` | Ajoute `nombre` unités du type `unité` au stock disponible de l'armée. Exemple : `giveunit thrall 5`, `giveunit silver_reaper 2`. |
| `settech <id_techno>` | Marque une technologie comme immédiatement recherchée, sans dépenser son coût ni vérifier ses prérequis. Exemple : `settech tech_silver_ward`. |
| `researchall` | Marque **toutes** les technologies du jeu comme recherchées d'un coup. |
| `maxcap [ressource]` | Relève très haut (999999) le plafond de stockage d'une ressource précise, ou de toutes les ressources si l'argument est omis. |
| `setmood <0-1>` | Force la valeur d'Humeur de la Population à une valeur entre 0 et 1 (0 = très mauvaise, 1 = excellente). Exemple : `setmood 0.3` pour tester l'effet d'une mauvaise Humeur sur la production. |
| `unlockflag <drapeau>` | Débloque un drapeau de quête/scénario (les mêmes utilisés par `QuestManager.has_flag`, ex. `village_drained` qui débloque l'Ailenoire). |
| `trigger_ending` | Déclenche la cinématique de fin (victoire sur le Roi Démon) — narration, travelling caméra depuis l'Empire du joueur vers celui du Roi Démon, sol vampirique qui s'étend sur toute la Carte, effondrement du Roi Démon, crédits, puis choix entre continuer la partie ou retourner au menu. Fonctionne depuis N'IMPORTE QUELLE scène : si le joueur est dans l'Empire, bascule d'abord sur la Carte du monde (comme le bouton "Attaque") puis lance la cinématique automatiquement une fois chargée. Le Roi Démon est désormais réellement affrontable en jeu normal (voir `unlockflag demon_king_confrontation_ready` une fois l'Âge des Reliques Primordiales atteint) ; cette commande reste utile pour tester la cinématique indépendamment. |
| `clear` | Efface le journal affiché dans la console (n'affecte pas la partie elle-même). |

## Identifiants utiles

- **Ressources** (`give`/`maxcap`) : `blood`, `bone_dust`, `wood`, `stone`,
  `iron`, `coal`, `plank`, `brick`, `steel`, `blood_orc`, `blood_elf`,
  `blood_werewolf`, `blood_witch`, `blood_demon`, `copper_ore`,
  `silver_ore`, `gold_ore`, `mithril`, `obsidian`, `adamantine`, et
  quelques ressources de transformation avancées (voir
  `scripts/autoload/resource_manager.gd`, constante `RESOURCE_IDS`, pour la
  liste exacte et à jour).
- **Unités** (`giveunit`) : `thrall`, `garde_dairain`, `nightwing`,
  `silver_reaper`, `gold_warden`, `loup_garou`, `banshee`,
  `dread_progenitor`, `void_wraith`, `adamant_colossus` (voir le dossier
  `data/units/` pour la liste à jour).
- **Technologies** (`settech`) : l'identifiant correspond au nom du fichier
  dans `data/techs/` (sans l'extension `.tres`), par exemple
  `tech_copper_extraction`, `tech_iron_extraction`, `tech_silver_ward`,
  `tech_gold_ward`, `tech_mithril_working`, `tech_obsidian_working`,
  `tech_adamantine_working`.

## Ajouter une nouvelle commande

Le code de la console vit dans `scripts/autoload/dev_console.gd` (autoload
`DevConsole`, déclaré dans `project.godot`). Chaque commande est une
fonction `_cmd_xxx()` appelée depuis le `match` de `_execute()` — pensez à
mettre à jour à la fois `_cmd_help()` (dans le script) et ce fichier quand
vous en ajoutez une.
