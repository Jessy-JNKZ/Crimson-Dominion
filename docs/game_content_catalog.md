# Catalogue du contenu — Crimson Dominion

Ce catalogue est un ancien état des lieux du contenu data-driven. Plusieurs
entrées, notamment l'arbre des technologies, ne correspondent plus aux fichiers
`.tres` actuels. Pour les valeurs effectivement utilisées par le jeu, consulter
`res://data/**/*.tres` ; le premier palier rééquilibré est décrit dans
`docs/equilibrage_debut_de_partie.md`.

**Comment l'utiliser** : c'est un document de référence ET un support de
travail. Modifiez-le directement pour décrire ce que vous voulez ajouter ou
changer (un nouveau bâtiment, un nouveau niveau, une nouvelle techno, un
ajustement de coût...), avec autant ou aussi peu de détail que vous voulez —
puis demandez que ces changements soient reportés dans les fichiers `.tres`
réels. Ce fichier lui-même n'est jamais lu par le jeu : c'est un simple
plan/état des lieux, à régénérer après coup pour qu'il retrouve le nouvel
état réel.

## Sommaire
- [Bâtiments](#bâtiments)
- [Unités](#unités)
- [Technologies](#technologies)
- [Gisements de la Carte du monde](#gisements-de-la-carte-du-monde)

---

## Bâtiments

### Aciérie (`acierie`)

- Catégorie : Production
- Taille : 3x2
- Débloqué par : Trône Nv.1, technologie « Sidérurgie »
- Particularités : produit : steel, consomme : 1.5 Fer, 1.0 Charbon, 4 serviteurs assignables
- Description : Fond le fer au charbon ardent pour en tirer de l'acier. Consomme du Fer et du Charbon pour produire de l'Acier.

| Niveau | Coût | Construction | PV | Production/min |
|---|---|---|---|---|
| 1 | 1800 Sang, 700 Poussière d'Ossements, 150 Fer | 70s | 300 | 15.0 |
| 2 | 3200 Sang, 1400 Poussière d'Ossements, 320 Fer | 130s | 420 | 30.0 |

### Arène des Thralls (`thrall_arena`)

- Catégorie : Militaire
- Taille : 3x4
- Débloqué par : Trône Nv.1, technologie « Discipline Martiale »
- Particularités : entraîne des unités, 4 serviteurs assignables
- Description : Un second lieu d'entraînement, plus rude, où vos thralls s'endurcissent au combat en plus grand nombre.

| Niveau | Coût | Construction | PV |
|---|---|---|---|
| 1 | 180 Sang, 80 Poussière d'Ossements | 40s | 260 |
| 2 | 1700 Sang, 700 Poussière d'Ossements | 140s | 380 |

### Autel du Sang (`blood_altar`)

- Catégorie : Production
- Taille : 2x2
- Débloqué par : Trône Nv.1, technologie « Rites de Sang »
- Particularités : produit : blood, 4 serviteurs assignables
- Description : Un autel maculé où le sang d'orc et le vôtre se mêlent en un rituel interdit, faisant jaillir le Sang bien plus vite qu'un simple puits.

| Niveau | Coût | Construction | PV | Production/min |
|---|---|---|---|---|
| 1 | 600 Sang, 200 Poussière d'Ossements | 60s | 220 | 90.0 |
| 2 | 1200 Sang, 450 Poussière d'Ossements | 120s | 320 | 160.0 |

### Bastion de Fer (`bastion_de_fer`)

- Catégorie : Militaire
- Taille : 2x2
- Débloqué par : Trône Nv.1, technologie « Fortification de Fer »
- Particularités : défense
- Description : La plus redoutable de vos défenses, hérissée de fer noirci. Fruit de l'Âge du Fer. Contribue à la défense du Dominion contre les raids.

| Niveau | Coût | Construction | PV | Dégâts | Portée | Cadence |
|---|---|---|---|---|---|---|
| 1 | 900 Sang, 500 Poussière d'Ossements, 150 Fer | 110s | 450 | 45 | 150 | 0.7s |

### Briqueterie (`briqueterie`)

- Catégorie : Production
- Taille : 2x2
- Débloqué par : Trône Nv.1, technologie « Taille de Pierre »
- Particularités : produit : brick, consomme : 2.0 Pierre, 4 serviteurs assignables
- Description : Cuit la pierre brute en briques solides. Consomme de la Pierre pour produire de la Brique.

| Niveau | Coût | Construction | PV | Production/min |
|---|---|---|---|---|
| 1 | 700 Sang, 250 Poussière d'Ossements, 100 Pierre | 45s | 220 | 18.0 |
| 2 | 1300 Sang, 500 Poussière d'Ossements, 220 Pierre | 90s | 320 | 36.0 |

### Carrière Bénie (`blessed_quarry`)

- Catégorie : Production
- Taille : 2x2
- Débloqué par : Trône Nv.1, technologie « Jardin Éternel »
- Particularités : produit : stone, 4 serviteurs assignables
- Description : Une carrière où la pierre se détache d'elle-même sous une bénédiction sylvestre — plus besoin d'expédition pour obtenir de la pierre.

| Niveau | Coût | Construction | PV | Production/min |
|---|---|---|---|---|
| 1 | 200 Sang, 80 Pierre | 45s | 190 | 35.0 |
| 2 | 1600 Sang, 600 Poussière d'Ossements | 120s | 270 | 65.0 |

### Coffre-Fort Osseux (`bone_vault`)

- Catégorie : Production
- Taille : 4x4
- Débloqué par : Trône Nv.1, technologie « Trésorerie Souterraine »
- Particularités : bâtiment unique, stockage (blood, bone_dust), 4 serviteurs assignables
- Description : Un caveau blindé d'ossements pétrifiés, capable d'engloutir bien plus de Sang et de Poussière d'Ossements qu'un simple Ossuaire.

| Niveau | Coût | Construction | PV | Bonus stockage |
|---|---|---|---|---|
| 1 | 180 Sang, 80 Poussière d'Ossements | 40s | 280 | +900 |
| 2 | 475 Sang, 230 Poussière d'Ossements | 65s | 400 | +1600 |

### Crypte des Thralls (`crypt_of_thralls`)

- Catégorie : Militaire
- Taille : 3x2
- Débloqué par : Trône Nv.1
- Particularités : entraîne des unités, 4 serviteurs assignables
- Description : Vos serviteurs y sont enrôlés et dressés pour le combat.

| Niveau | Coût | Construction | PV |
|---|---|---|---|
| 1 | 100 Sang, 80 Poussière d'Ossements | 25s | 180 |
| 2 | 350 Sang, 200 Poussière d'Ossements | 60s | 260 |
| 3 | 800 Sang, 450 Poussière d'Ossements | 120s | 380 |

### Entrepôt (`warehouse`)

- Catégorie : Production
- Taille : 4x4
- Débloqué par : Trône Nv.1
- Particularités : stockage (wood, stone, iron), 4 serviteurs assignables
- Description : Silos et hangars fortifiés où vous stockez bois, pierre et fer ramenés par vos convois.

| Niveau | Coût | Construction | PV | Bonus stockage |
|---|---|---|---|---|
| 1 | 150 Sang, 50 Poussière d'Ossements | 20s | 130 | +250 |
| 2 | 450 Sang, 180 Poussière d'Ossements | 50s | 190 | +500 |
| 3 | 950 Sang, 420 Poussière d'Ossements | 90s | 270 | +900 |

### Flèche d'Ossements (`bone_spire`)

- Catégorie : Militaire
- Taille : 1x1
- Débloqué par : Trône Nv.1
- Particularités : défense
- Description : Tour hérissée d'os capable de cribler les assaillants. Contribue à la défense du Dominion contre les raids.

| Niveau | Coût | Construction | PV | Dégâts | Portée | Cadence |
|---|---|---|---|---|---|---|
| 1 | 200 Sang, 150 Poussière d'Ossements | 30s | 200 | 15 | 110 | 0.9s |
| 2 | 500 Sang, 350 Poussière d'Ossements | 70s | 300 | 28 | 130 | 0.8s |

### Fonderie de Fer (`fonderie_de_fer`)

- Catégorie : Production
- Taille : 2x2
- Débloqué par : Trône Nv.1, technologie « Métallurgie Précoce »
- Particularités : produit : iron, 4 serviteurs assignables
- Description : Fond le minerai directement dans l'Empire, sans dépendre des gisements de la Carte du monde. Fruit de l'Âge de l'Outil.

| Niveau | Coût | Construction | PV | Production/min |
|---|---|---|---|---|
| 1 | 1000 Sang, 300 Poussière d'Ossements | 70s | 200 | 25.0 |
| 2 | 1800 Sang, 600 Poussière d'Ossements | 140s | 290 | 45.0 |

### Mur d'Os (`wall`)

- Catégorie : Militaire
- Taille : 1x1
- Débloqué par : Trône Nv.1
- Description : Ralentit les assaillants les plus téméraires.

| Niveau | Coût | Construction | PV |
|---|---|---|---|
| 1 | 20 Sang, 20 Poussière d'Ossements | 5s | 100 |
| 2 | 90 Sang, 90 Poussière d'Ossements | 15s | 180 |

### Ossuaire (`ossuary`)

- Catégorie : Production
- Taille : 4x3
- Débloqué par : Trône Nv.1
- Particularités : stockage (blood, bone_dust), 4 serviteurs assignables
- Description : Catacombes fortifiées où vous mettez sang et poussière d'ossements à l'abri des pillards.

| Niveau | Coût | Construction | PV | Bonus stockage |
|---|---|---|---|---|
| 1 | 120 Sang, 0 Poussière d'Ossements | 15s | 120 | +300 |
| 2 | 350 Sang, 130 Poussière d'Ossements | 25s | 180 | +800 |
| 3 | 650 Sang, 280 Poussière d'Ossements | 40s | 260 | +1500 |

### Puits de Sang (`blood_well`)

- Catégorie : Production
- Taille : 3x3
- Débloqué par : Trône Nv.1
- Particularités : produit : blood, 4 serviteurs assignables
- Description : Extrait le sang résiduel imprégnant la terre de vos conquêtes.

| Niveau | Coût | Construction | PV | Production/min |
|---|---|---|---|---|
| 1 | 0 Sang, 60 Poussière d'Ossements | 15s | 150 | 14.0 |
| 2 | 300 Sang, 120 Poussière d'Ossements | 25s | 220 | 26.0 |
| 3 | 700 Sang, 260 Poussière d'Ossements | 40s | 320 | 44.0 |

### Sanctuaire d'Airain (`sanctuaire_de_bronze`)

- Catégorie : Militaire
- Taille : 3x3
- Débloqué par : Trône Nv.1, technologie « Forge d'Airain »
- Particularités : entraîne des unités, 4 serviteurs assignables
- Description : Un troisième lieu d'entraînement, où le bronze sacré forge des Gardes d'Airain. Fruit de l'Âge du Bronze.

| Niveau | Coût | Construction | PV |
|---|---|---|---|
| 1 | 1800 Sang, 900 Poussière d'Ossements | 90s | 300 |
| 2 | 3000 Sang, 1600 Poussière d'Ossements | 160s | 420 |

### Charnier Ancestral (`sanctuary`)

- Catégorie : Production
- Taille : 3x3
- Débloqué par : Trône Nv.1
- Particularités : produit : bone_dust, 4 serviteurs assignables
- Description : D'anciens ossements, enfouis sous le domaine, y sont exhumés et réduits en poussière.

| Niveau | Coût | Construction | PV | Production/min |
|---|---|---|---|---|
| 1 | 120 Sang, 0 Poussière d'Ossements | 20s | 150 | 12.0 |
| 2 | 500 Sang, 150 Poussière d'Ossements | 30s | 220 | 23.0 |

### Scierie (`scierie`)

- Catégorie : Production
- Taille : 2x2
- Débloqué par : Trône Nv.1, technologie « Menuiserie »
- Particularités : produit : plank, consomme : 2.0 Bois, 4 serviteurs assignables
- Description : Débite le bois brut en planches solides, prêtes à bâtir. Consomme du Bois pour produire de la Planche.

| Niveau | Coût | Construction | PV | Production/min |
|---|---|---|---|---|
| 1 | 300 Sang, 100 Poussière d'Ossements, 60 Bois | 30s | 180 | 20.0 |
| 2 | 700 Sang, 250 Poussière d'Ossements, 150 Bois | 60s | 260 | 40.0 |

### Tour de Sang (`blood_tower`)

- Catégorie : Militaire
- Taille : 2x2
- Débloqué par : Trône Nv.1, technologie « Charognards de Guerre »
- Particularités : défense
- Description : Une tour où le sang lui-même semble suinter des pierres, prête à s'abattre sur les assaillants avec une force redoutable.

| Niveau | Coût | Construction | PV | Dégâts | Portée | Cadence |
|---|---|---|---|---|---|---|
| 1 | 1400 Sang, 700 Poussière d'Ossements | 110s | 420 | 45 | 150 | 0.7s |

### Trône Écarlate (`throne`)

- Catégorie : Production
- Taille : 3x3
- Débloqué par : Trône Nv.1
- Particularités : Hôtel de Ville (Trône)
- Description : Le cœur battant de votre domaine. Son niveau débloque de nouveaux bâtiments, unités, quêtes — et agrandit le territoire que vous pouvez bâtir.

| Niveau | Coût | Construction | PV | Taille de grille |
|---|---|---|---|---|
| 1 | 0 Sang, 0 Poussière d'Ossements | 0s | 1000 | 24x24 |
| 2 | 800 Sang, 400 Poussière d'Ossements | 60s | 1600 | 32x32 |
| 3 | 2000 Sang, 1000 Poussière d'Ossements | 150s | 2400 | 40x40 |
| 4 | 4500 Sang, 2200 Poussière d'Ossements | 300s | 3400 | 48x48 |
| 5 | 9000 Sang, 4500 Poussière d'Ossements | 600s | 4600 | 60x60 |

### Verger Nocturne (`night_orchard`)

- Catégorie : Production
- Taille : 2x2
- Débloqué par : Trône Nv.1, technologie « Sylve Bénie »
- Particularités : produit : wood, 4 serviteurs assignables
- Description : Des arbres tordus, nourris à la sève sombre, poussent ici jour et nuit — plus besoin d'expédition pour obtenir du bois.

| Niveau | Coût | Construction | PV | Production/min |
|---|---|---|---|---|
| 1 | 200 Sang, 80 Bois | 45s | 170 | 40.0 |
| 2 | 1300 Sang, 450 Poussière d'Ossements | 100s | 250 | 75.0 |

---

## Unités

| ID | Nom | Coût | Entraînement | Logement | PV | Dégâts | Cadence | Vitesse | Portée | Volant | Débloqué |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `nightwing` | Ailenoire | 60 Sang, 20 Poussière d'Ossements | 15s | 2 | 45 | 18 | 1.2s | 90 | 70 | Oui | Trône Nv.1, flag « village_drained » |
| `garde_dairain` | Garde d'Airain | 70 Sang, 40 Poussière d'Ossements | 16s | 2 | 130 | 22 | 0.9s | 48 | 16 | Non | Trône Nv.1, tech « Rites d'Airain » |
| `thrall` | Thrall | 25 Sang | 8s | 1 | 60 | 12 | 1.0s | 50 | 14 | Non | Trône Nv.1 |

---

## Technologies

L'arbre est organisé en 4 Âges (progression pilotée par les 3 technologies
« Avènement de l'Âge... », chacune exigeant certains prérequis de l'Âge
précédent). `Tier` = colonne (profondeur), `Branche` = rangée dans l'arbre
(voir l'écran Technologies en jeu).

### Âge de la Pierre

| ID | Nom | Coût | Prérequis | Débloque | Effet passif | Tier | Branche |
|---|---|---|---|---|---|---|---|
| `sang_ancestral` | Sang Ancestral | 400 Sang | — | — | production_mult +10% | 0 | 0 |
| `sang_de_guerre` | Sang de Guerre | 500 Sang, 3 Sang d'Orc | — | — | evolution_war +20% | 0 | 2 |
| `grace_ancienne` | Grâce Ancienne | 500 Sang, 3 Sang d'Elfe | — | — | evolution_growth +20% | 0 | 4 |
| `catacombes_renforcees` | Catacombes Renforcées | 600 Sang | sang_ancestral | — | storage_mult +15% | 1 | 0 |
| `rites_de_sang` | Rites de Sang | 800 Sang, 5 Sang d'Orc | sang_ancestral | Autel du Sang | — | 1 | 1 |
| `discipline_martiale` | Discipline Martiale | 700 Sang, 4 Sang d'Orc | sang_de_guerre | Arène des Thralls | — | 1 | 2 |
| `fureur_orc` | Fureur Orc | 600 Sang, 4 Sang d'Orc | sang_de_guerre | — | troop_damage_mult +20% | 1 | 3 |
| `sylve_benie` | Sylve Bénie | 700 Sang, 4 Sang d'Elfe | grace_ancienne | Verger Nocturne | — | 1 | 4 |
| `benediction_des_recoltes` | Bénédiction des Récoltes | 600 Sang, 4 Sang d'Elfe | grace_ancienne | — | gather_mult +20% | 1 | 5 |
| `sang_eternel` | Sang Éternel | 1500 Sang | catacombes_renforcees | — | production_mult +15% | 2 | 0 |
| `tresorerie_souterraine` | Trésorerie Souterraine | 1800 Sang | rites_de_sang | Coffre-Fort Osseux | — | 2 | 1 |
| `legion_immortelle` | Légion Immortelle | 1600 Sang, 6 Sang d'Orc | discipline_martiale | — | housing_mult +20% | 2 | 2 |
| `charognards_de_guerre` | Charognards de Guerre | 2000 Sang, 8 Sang d'Orc | fureur_orc | Tour de Sang | — | 2 | 3 |
| `communion_sylvestre` | Communion Sylvestre | 1600 Sang, 6 Sang d'Elfe | sylve_benie | — | evolution_growth +15% | 2 | 4 |
| `jardin_eternel` | Jardin Éternel | 2000 Sang, 8 Sang d'Elfe | benediction_des_recoltes | Carrière Bénie | — | 2 | 5 |

### Âge de l'Outil

| ID | Nom | Coût | Prérequis | Débloque | Effet passif | Tier | Branche |
|---|---|---|---|---|---|---|---|
| `avancee_age_outil` | Avènement de l'Âge de l'Outil | 1200 Sang, 600 Poussière d'Ossements | catacombes_renforcees, rites_de_sang | — | — | 3 | 2 |
| `travail_de_loutil` | Travail de l'Outil | 800 Sang | avancee_age_outil | — | gather_mult +15% | 4 | 1 |
| `metallurgie_precoce` | Métallurgie Précoce | 900 Sang, 100 Fer | avancee_age_outil | Fonderie de Fer | — | 4 | 2 |
| `charrue_osseuse` | Charrue Osseuse | 800 Sang, 400 Poussière d'Ossements | avancee_age_outil | — | production_mult +12% | 4 | 3 |
| `menuiserie` | Menuiserie | 700 Sang | avancee_age_outil | Scierie | — | 4 | 6 |

### Âge du Bronze

| ID | Nom | Coût | Prérequis | Débloque | Effet passif | Tier | Branche |
|---|---|---|---|---|---|---|---|
| `avancee_age_bronze` | Avènement de l'Âge du Bronze | 2500 Sang, 1200 Poussière d'Ossements, 200 Fer | travail_de_loutil, metallurgie_precoce, charrue_osseuse | — | — | 5 | 2 |
| `armure_de_bronze` | Armure de Bronze | 1600 Sang, 150 Fer | avancee_age_bronze | — | troop_damage_mult +18% | 6 | 1 |
| `forge_dairain` | Forge d'Airain | 1800 Sang, 250 Fer | avancee_age_bronze | Sanctuaire d'Airain | — | 6 | 2 |
| `rites_dairain` | Rites d'Airain | 1500 Sang, 800 Poussière d'Ossements | forge_dairain | — | — | 6 | 3 |
| `negoce_ancien` | Négoce Ancien | 2000 Sang | avancee_age_bronze | — | storage_mult +20% | 6 | 4 |
| `tailledepierre` | Taille de Pierre | 1400 Sang, 200 Pierre | avancee_age_bronze | Briqueterie | — | 6 | 6 |

### Âge du Fer

| ID | Nom | Coût | Prérequis | Débloque | Effet passif | Tier | Branche |
|---|---|---|---|---|---|---|---|
| `avancee_age_fer` | Avènement de l'Âge du Fer | 4000 Sang, 2000 Poussière d'Ossements, 400 Fer | armure_de_bronze, rites_dairain, negoce_ancien | — | — | 7 | 2 |
| `metallurgie_noire` | Métallurgie Noire | 3000 Sang, 300 Fer | avancee_age_fer | — | troop_damage_mult +25% | 8 | 1 |
| `fortification_de_fer` | Fortification de Fer | 3500 Sang, 500 Fer | avancee_age_fer | Bastion de Fer | — | 8 | 2 |
| `legs_de_fer` | Legs de Fer | 3000 Sang, 1500 Poussière d'Ossements | avancee_age_fer | — | housing_mult +30% | 8 | 3 |
| `siderurgie` | Sidérurgie | 3200 Sang, 300 Fer, 150 Charbon | avancee_age_fer | Aciérie | — | 8 | 6 |

---

## Gisements de la Carte du monde

| ID | Nom | Ressource | Taille | Réserve de base | Récolte/min/serviteur |
|---|---|---|---|---|---|
| `quarry` | Carrière | stone | 2x2 | 500 | 8.0 |
| `forest` | Forêt | wood | 2x2 | 600 | 10.0 |
| `coal_deposit` | Gisement de Charbon | coal | 2x2 | 450 | 5.0 |
| `iron_deposit` | Gisement de Fer | iron | 2x2 | 400 | 4.0 |
