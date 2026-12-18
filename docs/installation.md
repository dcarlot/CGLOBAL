# CGLOBAL — Guide de démarrage et de déploiement

Guide pratique de mise en œuvre du kit sur un poste Windows 11 24H2 / 25H2. Pour l'architecture et les conventions, voir [reference-projet.md](reference-projet.md).

## 1. Prérequis

- Poste Windows 11 24H2 ou 25H2 (français comme cible par défaut).
- Droits administrateur locaux sur le poste.
- Clé USB ou support équivalent contenant le dossier `usb-root/` complet.
- Selon les scripts cochés :
  - **Scripts 15, 16, 19, 20** : accès Internet (15 : WinGet, 16 : API TeamViewer, 19 : pilotes constructeur, 20 : secours MCPR.exe).
  - **Script 15** : présence de l'application **Application Installer (WinGet)** ; sur une image épurée, installer d'abord ce composant (et les bibliothèques VCLibs) avant la séquence.
  - **Script 20** : ne pas cocher en production tant qu'il n'est pas validé (voir référence §10.4).

## 2. Préparation de la clé USB

1. Copier l'intégralité du contenu de `usb-root/` **à la racine** de la clé (la structure attendue est `X:\Run_Selective.cmd` puis `X:\_CGLOBAL\...`).
2. Vérifier la présence de `X:\_CGLOBAL\PS1\Run_Selective.ps1` et de `X:\_CGLOBAL\PS1\CGLOBAL.Common.psm1`.
3. Déposer si besoin les fichiers exclus de Git hors du dépôt :
   - installeurs WinGet dans `_CGLOBAL\installers\<PackageId>\` (cache du script 15) ;
   - `TeamViewerQS.exe` pour une installation hors ligne (script 16) ;
   - `tools\mccleaner\mccleanup.exe` pour le script 20 (non validé).
4. Renseigner `_CGLOBAL\wifi.secret` (lignes SSID puis MotDePasse) uniquement sur la clé. **Ne jamais commiter ce fichier.**

## 3. Lancement

1. Insérer la clé sur le poste cible.
2. Clic droit sur `Run_Selective.cmd` → **Exécuter en tant qu'administrateur** (le script relève automatiquement les droits si nécessaire).
3. Le batch :
   - recopie `_CGLOBAL\PS1` et `_CGLOBAL\installers` vers `C:\_CGLOBAL` (miroir `/MIR`) ;
   - recopie les fichiers complémentaires sans `/MIR`, en excluant `wifi.secret` ;
   - purge le dossier de logs avant la session ;
   - lance `Run_Selective.ps1` avec le chemin de la clé en paramètre.
4. Dans l'interface :
   - choisir le mode **Interactif**, **Prévalidé** ou **Silencieux** ;
   - cocher les scripts voulus (légende Internet = accès réseau requis) ;
   - lancer l'exécution et suivre le journal en direct.

## 4. Modes d'exécution

| Mode | Comportement | État |
|---|---|---|
| Interactif | Popups et confirmations pendant la séquence | Fonctionnel |
| Prévalidé | Décisions recueillies avant le lancement, fichées dans `CGLOBAL.Session.json` | Quasi opérationnel, test de bout en bout à finaliser |
| Silencieux | Choix prudents par défaut, aucune interaction | Implémenté, non testé |

## 5. Journaux et résultats

- Journaux dans `C:\_CGLOBAL\Logs\` : un fichier par script (`Log<NomScript>.txt`) plus `LogRun_Selective.txt`.
- Code de sortie attendu : `0` succès, `1` erreur bloquante. Les `WARN` ne bloquent pas la séquence mais doivent être relus.
- Le résultat coloré dans l'interface reflète le code de sortie : vert = `0`, jaune = code différent de `0`, rouge = erreur de lancement ou script introuvable.

## 6. Ordre de passage conseillé (séquence type)

1. `00` Mode déploiement.
2. Réglages d'interface `01` → `13` selon le standard MSP.
3. `14` Office préinstallé si non souhaité ; `15` applications ; `16` TeamViewer ; `17` OneDrive.
4. `19` mises à jour constructeur (puis redémarrage si demandé).
5. `85` renommage du poste ; `90` mot de passe du compte local.
6. `99` fin de déploiement (restauration alimentation et Windows Update).

Les scripts sont indépendants et relançables ; une sélection partielle est possible depuis l'interface.

## 7. Sécurité et bonnes pratiques

- `wifi.secret` et le blob de mot de passe de session restent hors du disque persistant : la clé USB ne doit pas être versionnée, et le fichier de session est supprimé en fin de traitement.
- Ne pas propager le script 20 tant que la validation n'est pas faite.
- Après toute manipulation sensible (suppression OneDrive, désinstallation McAfee), vérifier les données avant le premier usage.
- Tout changement de registre du kit doit être recopié dans le profil par défaut via le script 12 lorsqu'il concerne les futurs comptes utilisateurs.

## 8. Dépannage rapide

| Symptôme | Vérification |
|---|---|
| Interface « script introuvable » (MISSING) | Le batch n'a pas copié `PS1` vers `C:\_CGLOBAL\PS1` ; contrôler le contenu de la clé et relancer le `.cmd` en admin. |
| Script 15 échoue sans rien installer | WinGet / Application Installer absent ou hors réseau ; contrôler `winget --version` et la connectivité. |
| Accents illisibles dans un `.ps1` | Fichier enregistré sans BOM : l'ouvrir dans VS Code puis l'enregistrer en « UTF-8 with BOM ». |
| Réglage d'interface absent sur la session utilisateur | Script exécuté élevé sur un autre compte que le compte d'usage ; voir référence §3 et audit P2-1. |
| Rien après `99` pour les mises à jour | `UsoClient` n'est pas une interface garantie sur 24H2/25H2 ; ouvrir manuellement Paramètres > Windows Update (audit P1-6). |
