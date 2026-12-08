# Crimson Dominion

*Un empire vampirique ne se bâtit pas au grand jour. Levez un Trône, corrompez la terre alentour, et régnez — une nuit après l'autre.*

Crimson Dominion est un **empire-builder isométrique** au thème vampirique, développé avec **Godot 4.7.2** en GDScript.

> **Version 1.0 — édition finale.** Le développement du jeu est terminé. Le code est publié en open source sous licence MIT : servez-vous-en librement pour apprendre, modifier ou bâtir votre propre projet.

## Le jeu

- **Empire** : construisez puits de sang, cryptes et sanctuaires autour d'un Trône à quatre rangs, à travers six Âges et un arbre technologique de 37 savoirs.
- **Cycle jour/nuit** en temps réel : −25 % de production et de dégâts sous le soleil, +50 % sous la lune.
- **Carte du monde** générée par graine : gisements, campements ennemis à piller, et un Roi Démon à abattre.
- **Assauts commandés** : approche, engagement, moment décisif. Les manœuvres proposées dépendent des classes d'unités engagées (Légère, Lourde, Distance).
- **Météo** (ensoleillé, pluie, orage, brouillard) partagée entre la carte et les batailles.
- **Douze unités**, évolution des Thralls, Guilde à contrats, défenses automatiques, quatre emplacements de sauvegarde.

## Jouer

La version Windows prête à jouer est disponible dans l'onglet **Releases** de ce dépôt.

## Ouvrir le projet

1. Téléchargez **Godot 4.7.2 (standard)** sur [godotengine.org](https://godotengine.org/download/archive/). Les exécutables du moteur ne sont pas inclus dans ce dépôt.
2. Clonez ce dépôt, puis ouvrez `project.godot` depuis le gestionnaire de projets de Godot.
3. Le premier import des assets prend quelques minutes (le dossier `.godot/` est régénéré automatiquement).
4. Lancez le jeu avec **F5**.

Pour exporter : **Projet → Exporter**, préréglage « Windows Desktop » (nécessite les modèles d'export 4.7.2).

## Organisation du dépôt

| Dossier | Contenu |
|---|---|
| `scripts/autoload/` | Singletons globaux : ressources, armée, technologies, temps, météo, sauvegarde… |
| `scripts/core/` | Données et logique pure : bâtiments, unités, combat, scénarios tactiques |
| `scripts/empire/`, `scripts/world/` | Vue Empire et carte du monde |
| `scripts/ui/` | Interface construite en code (HUD, mini-jeu d'assaut, fiches d'unité…) |
| `scripts/dev/` | Outils de test, dont le smoke test (`scenes/dev_smoke_test.tscn`) |
| `data/` | Bâtiments, unités, technologies, quêtes (ressources `.tres`) |
| `assets/`, `audio/` | Images, polices, musiques et sons du jeu |
| `docs/` | Notes de conception, d'équilibrage et de débogage |
| `marketing/` | Page itch.io |
| `pour_claude/`, `assetpourclaude/`, `musiques_a_tester/` | Fichiers de travail et références (non utilisés par le jeu) |

## Tests

Le smoke test vérifie la logique de jeu sans interface :

```bash
Godot_v4.7.2-stable_win64_console.exe --headless --path . scenes/dev_smoke_test.tscn
```

Il affiche `SMOKE TEST OK` si tout passe.

## Crédits et licences

- **Code et contenu original** : Jessy-JNKZ, sous licence [MIT](LICENSE).
- **Musiques et ambiances** : CC0 / domaine public (opengameart.org). Auteurs dans [`audio/music/CREDITS_MUSIC.txt`](audio/music/CREDITS_MUSIC.txt).
- **Effets sonores** : packs de [Kenney](https://kenney.nl), CC0. Voir [`audio/sfx/LICENSE_KENNEY.txt`](audio/sfx/LICENSE_KENNEY.txt).
