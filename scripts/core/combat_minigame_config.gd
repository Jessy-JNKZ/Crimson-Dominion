class_name CombatMinigameConfig
extends Resource

## Paramètres réglables du mini-jeu de commandement (voir CombatResolver et
## CombatMinigame) — stockés dans data/combat/combat_minigame_default.tres
## pour pouvoir être recalibrés après playtest depuis l'inspecteur, sans
## toucher au code.

@export_group("Rapport de force de base")
## Rapport de base = P^n / (P^n + C^n) (P = puissance de la troupe/de la
## défense, C = celle de l'adversaire). n=2 : deux fois plus puissant donne
## ~80 % de chances, trois fois ~90 % (n=1 donnerait 67 % et 75 %).
@export var power_exponent: float = 2.0
## Bornes du rapport EFFECTIF (base + bascule du mini-jeu) : jamais de
## victoire ou de défaite certaine.
@export var ratio_min: float = 0.02
@export var ratio_max: float = 0.98

@export_group("Momentum")
## bascule = max_swing * tanh(momentum / k) : max_swing borne l'effet total du
## mini-jeu sur le rapport de force, k règle la vitesse à laquelle on s'en
## approche (plus k est grand, plus il faut de momentum cumulé).
@export var max_swing: float = 0.22
@export var k: float = 8.0
## Momentum d'une manche = score tactique (entre -1 et 1, voir CombatTactics :
## adéquation de la manœuvre aux unités en présence) x tactic_scale, plus un
## léger bruit dont l'amplitude dépend du risque de la manœuvre (prudent /
## équilibré / audacieux) — le hasard ne fait plus que nuancer, il ne décide plus.
@export var tactic_scale: float = 6.0
@export var noise_cautious: float = 0.5
@export var noise_balanced: float = 1.0
@export var noise_bold: float = 2.0

@export_group("Manches")
## Nombre de manches par défaut, surchargé par race de campement
## (clé = race, ex. "demon_king").
@export var default_rounds: int = 3
@export var rounds_by_race: Dictionary = {"demon": 4, "demon_king": 5}
## Manches d'une défense de l'Empire (raid ennemi).
@export var raid_rounds: int = 3
## Temps laissé (secondes réelles) pour prendre le commandement quand un
## raid arrive ; passé ce délai, le Commandant gère seul.
@export var raid_command_window_seconds: float = 20.0

@export_group("Pertes")
## Part de la troupe perdue en cas de victoire : min si le rapport effectif
## était écrasant, max s'il était serré (interpolé entre les deux).
@export var victory_loss_min: float = 0.05
@export var victory_loss_max: float = 0.45
## Plafond des pertes qu'une SEULE manche peut infliger à l'ensemble de la
## force ADVERSE (voir CombatResolver.round_enemy_loss_fraction, réparti entre
## ses groupes au prorata de leur exposition — voir CombatTactics.
## apply_enemy_losses) : nettement plus haut que victory_loss_max, l'ennemi
## n'a pas la même marge de manœuvre pour se replier.
@export var enemy_round_loss_max: float = 0.65
## Part de la troupe perdue en cas de défaite : plus lourde quand le rapport
## effectif était mauvais (jusqu'à max), plus légère si la défaite survient
## malgré l'avantage (min).
@export var defeat_loss_min: float = 0.6
@export var defeat_loss_max: float = 1.0
## Défense de l'Empire : un raid repoussé ne coûte rien ; un raid réussi
## coûte le butin habituel (WorldMapController.compute_raid_loss) multiplié
## par une valeur entre ce minimum (rapport effectif proche de 1) et 1.0
## (rapport effectif proche de 0).
@export var raid_loss_mult_min: float = 0.4
