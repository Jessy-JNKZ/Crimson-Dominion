# Contrats de la Guilde

La Guilde dispose de 84 contrats : 42 contrats initiaux et 42 contrats avancés, un second pour chacun des PNJ existants. Le tableau propose jusqu'à trois contrats. Après le tutoriel, un nouveau contrat arrive toutes les 10 minutes réelles à l'Âge de la Pierre, puis toutes les 9, 8, 7, 6 et 5 minutes aux âges suivants. Le délai diminue donc de 10 % du délai initial par âge, jusqu'à 50 % à l'Âge des Reliques Primordiales. Le temps déjà écoulé est conservé quand le joueur change d'âge et dans la sauvegarde.

Les contrats avancés combinent au moins deux conditions. Une ressource ou une unité demandée doit être disponible au moment de la validation et est remise à ce moment-là. Une recherche doit être terminée ; elle n'est pas consommée. Un délai commence à l'acceptation. Une victoire de campement ne compte que si elle survient après l'acceptation et satisfait les critères du contrat : race, niveau minimal et, le cas échéant, limite de pertes ou commandement par le joueur. La progression est enregistrée dans la sauvegarde, y compris pour les assauts résolus hors de la carte.

`min_age` sur chaque contrat détermine à partir de quel âge le tirage périodique peut le proposer. Les contrats qui demandent des matériaux ou des unités des âges avancés sont donc absents du tableau avant cet âge. Accepter un contrat ne rapporte rien immédiatement ; la récompense arrive après validation depuis le journal.

Les données résident dans `data/guild_quests/`. Les contrats avancés utilisent `requirements` dans `GuildQuestData` et des dialogues propres à chaque contrat (accroche, proposition et remerciement). Le type `victory` est suivi par `GuildManager` depuis les deux chemins de résolution de combat, en carte et hors carte.
