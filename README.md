# Projet CGLOBAL — Post-installation Windows 11

Automatisation de la personnalisation de postes Windows 11 (24H2 / 25H2) en contexte MSP.

## 📖 Documentation

- **Référence complète** : [docs/reference-projet.md](docs/reference-projet.md)
- **Guide de démarrage / déploiement** : [docs/installation.md](docs/installation.md)
- **Historique des versions** : [CHANGELOG.md](CHANGELOG.md)
- **Audit statique (2026-12-14)** : `../audit-cglobal.md` (hors dépôt, fourni avec la correction documentaire)

## 🚀 Démarrage rapide

1. Copiez le contenu de `usb-root/` à la racine d'une clé USB.
2. Depuis la clé USB, lancez `usb-root\Run_Selective.cmd` en tant qu'administrateur (un relèvement UAC est proposé automatiquement si nécessaire).
3. Cochez les scripts souhaités, choisissez le mode d'exécution, puis validez.

> Le point d'entrée unique est `Run_Selective.cmd`. L'ancien `Run_Install.cmd` n'existe plus dans le projet.

## 📁 Arborescence du dépôt

```text
CGLOBAL/
├── usb-root/
│   ├── Run_Selective.cmd              # Point d'entrée (batch, élévation UAC, copie vers C:\_CGLOBAL)
│   └── _CGLOBAL/
│       ├── PS1/
│       │   ├── CGLOBAL.Common.psm1    # Module commun (logs, popups, modes, session)
│       │   ├── Run_Selective.ps1      # Interface de sélection (Interactif / Prévalidé / Silencieux)
│       │   ├── 00_ModeDeploiement.ps1 … 99_FinDeploiement.ps1
│       ├── tools/mccleaner/           # Script 20 (non validé ; binaire exclu de Git)
│       └── wifi.secret                # Interdit au suivi Git (identifiants Wi-Fi invité)
├── docs/
│   ├── reference-projet.md
│   └── installation.md
├── .copilot-instructions.md
└── CHANGELOG.md
```

Éléments **non versionnés** (voir `.gitignore`) :

- `usb-root/_CGLOBAL/installers/` : cache des installeurs WinGet (script 15) et de TeamViewer QS (script 16) ; régénérés sur le poste puis recopiés sur la clé.
- Binaires `*.exe`, `*.msi`, `*.msix` (dont `TeamViewerQS.exe` et `mccleanup.exe`) : à fournir hors Git.
- `wifi.secret` : secret Wi-Fi, jamais commité.

## 🛠️ Développement

1. Ouvrez le projet dans VS Code.
2. Modifiez les fichiers dans `usb-root/_CGLOBAL/PS1/` (encodage **UTF-8 avec BOM** pour les `.ps1` PowerShell 5.1).
3. Testez sur un poste pilote Windows 11 24H2 / 25H2.
4. Vérifiez les codes de sortie (`0` succès, `1` erreur bloquante) et les journaux `C:\_CGLOBAL\Logs`.
5. Commitez avec un message descriptif.

## 📊 État des scripts

Statut indicatif issu du catalogue réel (`Run_Selective.ps1`) et de l'audit statique 2026-12-14 ; à confirmer par les tests poste.

| Script | Rôle | Statut indicatif |
|---|---|---|
| 00 | Mode déploiement (alimentation, gel Windows Update) | ✅ Validé en conception |
| 01–07 | Bureau, menu classique, Explorateur, barre des tâches, recherche, Vue des tâches | ✅ Validés en conception |
| 08 | Désinstallation du package Widgets (Web Experience Pack) | ⚠️ À reprendre |
| 09 | Retrait de l'épinglage Microsoft Store + blocage | 🟡 À valider en campagne |
| 10 | Désactivation de la reprise d'applications au redémarrage | 🔧 À vérifier (registre, voir audit P1-1) |
| 11 | Confidentialité / localisation | 🔧 À vérifier (registre, voir audit P1-2) |
| 12 | Profil utilisateur par défaut (NTUSER.DAT) | 🟡 À revalider après 10/11 |
| 13 | NumLock au démarrage | ✅ Validé en conception |
| 14 | Désinstallation Office / OneNote (C2R, MSI) | 🟡 À valider (codes de sortie) |
| 15 | Applications WinGet : 7-Zip, Acrobat Reader, Chrome, Firefox | 🟡 Prérequis WinGet à contrôler |
| 16 | TeamViewer QuickSupport | ⏳ À valider |
| 17 | Désinstallation OneDrive + blocage profils futurs | ⏳ À valider (sauvegarde des données) |
| 18 | Associations de fichiers (abandonné, non exposé) | ⛔ Abandonné |
| 19 | Mises à jour constructeur Lenovo / Dell | 🟡 À valider (codes constructeurs) |
| 20 | Désinstallation McAfee | ⛔ Non fonctionnel — ne pas cocher en production |
| 85 | Renommage du poste (15 caractères, NetBIOS) | ✅ Validé en conception |
| 90 | Vérification du mot de passe du compte local | ⏳ À valider |
| 99 | Fin de déploiement : restauration alimentation / Windows Update | ⏳ À valider (corrections P1-6) |

## 📝 Changelog

Voir [CHANGELOG.md](CHANGELOG.md) pour l'historique des versions.

---

**Auteur** : David Carlot
**Dernière révision documentaire** : 2026-12-14 (alignement sur l'audit statique ; dernier commit de référence : `ff4d234`, 2026-10-20)
