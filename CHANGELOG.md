# Changelog CGLOBAL

Ce fichier synthétise les évolutions depuis les messages de commits (`git log` conserve l'historique brut). Format inspiré de Keep a Changelog ; les dates sont celles des commits.

## [Unreleased] — Corrections documentaires (audit 2026-12-14)

### Documentation
- `README.md` : point d'entrée corrigé (`Run_Selective.cmd` au lieu de `Run_Install.cmd`), arborescence réelle (fichiers exclus de Git explicités), tableau d'état reconstruit depuis le catalogue réel des scripts, auteur et date de révision à jour.
- `docs/installation.md` : ajout du guide de démarrage et de déploiement (lien précédemment mort depuis le README).
- `docs/reference-projet.md` : clarification de l'arborescence (cache `installers` non versionné, binaire McAfee absent du dépôt), descriptions des scripts 08/10/11 enrichies, convention d'encodage UTF-8 BOM précisée, consigne de sécurité `wifi.secret` ajoutée, section constructeurs HP/ASUS complétée.
- `.copilot-instructions.md` : architecture et décisions alignées sur le projet réel.
- `CHANGELOG.md` : renseigné (fichier vide jusqu'ici).

### À appliquer en code (issus de l'audit, non modifiés dans ce lot documentaire)
- Sécurité P0 : `git rm --cached usb-root/_CGLOBAL/wifi.secret`, purge de l'historique Git, rotation du mot de passe Wi-Fi invité.
- P1 : correction des valeurs de registre des scripts 10 et 11, encodage BOM du script 20, annulation fiable pendant l'exécution de `Run_Selective.ps1`, alignement des codes de sortie, correction de la restauration d'alimentation du script 99.

## 2026-10-20
- Mise à jour des scripts 11 (confidentialité / localisation) et 90 (vérification du mot de passe local).
- Mise à jour de trois scripts (08, 11, 90), nettoyage du dépôt, actualisation de la référence projet.

## 2026-10-15
- Script 20 (McAfee) : passage en mode silencieux et mise à jour.

## 2026-10-14
- Corrections de `Run_Selective` ; mise à jour du script 20 et du module commun ; enregistrement des scripts en UTF-8 BOM ; correction d'encodage de fichiers.

## 2026-10-13
- Poursuite de l'automatisation et des travaux sur le script McAfee.

## 2026-10-11
- Suppression des éléments de test : `scripts/check_syntax.ps1`, `scripts/PS2.zip`.

## 2026-09-24
- Tests du mode Prévalidation ; ajout du script de désinstallation McAfee.

## 2026-09-19
- Introductions des modes **Prévalidé** et **Silencieux** ; nettoyage des tests `scripts/PS2/test`.

## 2026-09-16
- Nouveaux scripts du dossier PS2 ; suppression de l'archive `CGLOBAL_Modes_Execution.zip`.

## 2026-09-15
- Scripts d'automatisation ; correction Windows Update dans le script 99 ; prise en charge des accents en UTF-8 BOM ; précisions d'encodage.

## 2026-09-14
- Mise à jour de la documentation.

## 2026-09-13
- Wi-Fi invité : SSID et mot de passe lus depuis `wifi.secret`, connexion automatique, nettoyage optionnel du profil ; correction de la commande `robocopy` du batch.

## 2026-09-11
- Interface adaptative selon la résolution et l'échelle (DPI Aware, 4K 200 %) ; correction d'un bug d'affichage.

## 2026-09-10
- Correction du script 12 (profil par défaut) ; passage de la connexion Wi-Fi en automatique ; correction du menu contextuel classique.

## 2026-09-09
- Simplification du test Wi-Fi (simple demande de connexion) ; ajustements du test.

## 2026-09-08
- Ajustements successifs du test de connexion Wi-Fi.

## 2026-09-07
- Ajout de `wifi.secret` au `.gitignore` (à compléter par un retrait de l'index et une purge d'historique) ; améliorations de la connexion Wi-Fi invité ; avertissement sur le script 19 ; fermeture explicite de la fenêtre DOS parente.

## 2026-09-06
- Fermeture propre en fin de script ; harmonisation de l'enregistrement des logs ; gestion du Wi-Fi invité.

## 2026-08-28 / 2026-08-29
- Diverses mises à jour ; fenêtre masquée pendant la copie des fichiers ; ajout initial du script 18 (associations PDF/ZIP, depuis abandonné).

## 2026-08-26
- Mise à jour du script 09 (Microsoft Store) et de l'interface de sélection.

## 2026-08-25
- Correction du contrôle de mot de passe ; adaptation graphique de l'interface.
