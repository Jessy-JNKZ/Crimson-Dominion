# Journaux, sauvegardes de secours et tests

## Retrouver les journaux d'une partie

Godot conserve aussi son journal technique dans `user://logs/godot.log` et ses
archives. Le jeu écrit un journal d'événements distinct par emplacement dans
`user://diagnostics/slotN.jsonl` : début et fin de sauvegarde, scène, date UTC,
jour et heure en jeu, météo, graine de carte, ouverture des bâtiments,
assignations, constructions, files d'entraînement, production manuelle,
recherche, conversations, expéditions, combats, choix tactiques et erreurs de
sauvegarde. Chaque entrée est écrite et vidée immédiatement afin de conserver
les actions précédant un arrêt brutal.

À la première action journalisée d'une session, le jeu copie la dernière
sauvegarde lisible vers `slotN.session_start.json` et note son empreinte dans
le journal. Il garde également le précédent point de départ. Le journal est
limité à 2 Mio par fichier actif et conserve deux archives tournantes. Ces
traces permettent de rejouer manuellement le scénario et de retrouver la
sauvegarde de départ ; elles ne rejouent pas automatiquement la simulation.
Les tirages aléatoires et les actions internes à chaque image ne constituent
pas un enregistrement vidéo exact.

Sur Windows, `user://` se trouve dans le dossier de données Godot de
l'utilisateur, sous `%APPDATA%\Godot\app_userdata\Crimson Dominion`.
Depuis le jeu, l'emplacement exact peut varier selon l'export. Pour transmettre
un rapport, joindre le journal de l'emplacement concerné, son point de départ
et les lignes du journal Godot autour de l'heure du problème.

## Sauvegardes

Chaque écriture vérifie le JSON temporaire, conserve la dernière version valide
dans `save_slotN.json.bak`, puis installe le nouveau fichier. Au démarrage,
les fichiers de staging laissés par une interruption sont remis en état à
partir du principal ou du secours. Si le fichier
principal est endommagé, le jeu charge la copie de secours et l'indique au
joueur. Une erreur d'écriture est présentée et envoyée au journal ; l'appelant
peut alors interrompre un changement d'écran qui ferait perdre les actions
non enregistrées.

## Vérifier les changements

Dans PowerShell, lancer `./scripts/dev/run_tests.ps1` depuis la racine du
projet. Les deux suites utilisent le moteur Godot fourni avec le dépôt et
retournent un code différent de zéro en cas d'échec. Elles placent leurs
sauvegardes, journaux et rapports sous `.test-results/`, ignoré par Git ; elles
ne lisent ni n'écrivent les quatre emplacements de jeu de l'utilisateur.
Chaque exécution crée un nouveau dossier temporaire de tests, conservé pour
inspecter les traces du scénario qui a échoué.

Les tests comparent les producteurs en jeu à leur rattrapage après changement
de vue, le jour et la nuit, avec plafond de stock, manque d'intrant ou lot
manuel, et comparent entraînement, construction et raids. Les tests de
sauvegarde vérifient le secours, le signal d'échec d'écriture, la récupération
et la suppression des fichiers associés.
