#Requires -Version 5.1
#Requires -RunAsAdministrator

<#
.SYNOPSIS
 Détecte le constructeur et installe les mises à jour pilotes, BIOS
 et firmware sans redémarrer le poste pendant la séquence.

.NOTES
 A executer en tant qu'administrateur (elevation requise).

 VERSION CORRIGEE v2 (2026-12-30) :
  - Pre-flight horloge / services / sante des sources winget avant tout appel.
  - Lenovo Commercial Vantage (source msstore) : best-effort, jamais bloquant
    (erreur winget 0x8A15005E = certificat non epingle, inspection TLS ou
    horloge fausse ; le package n'est pas indispensable aux mises a jour).
  - Lenovo System Update (tvsu.exe) : installeur local hors-ligne en
    priorite, puis winget --source winget (insensible a la panne msstore).
  - Dell Command Update : meme pre-flight et meme retry.
  - Modes Prevalide / Silencieux via Get-CGlobalDecision -Key ManufacturerUpdate.
#>

$ErrorActionPreference = 'Stop'

Import-Module "C:\_CGLOBAL\PS1\CGLOBAL.Common.psm1" -Force
$LogFile = Get-CGlobalLogFile -ScriptPath $MyInvocation.MyCommand.Path
Initialize-CGlobalLog -LogFile $LogFile

$script:RebootRequired = $false

function Invoke-LoggedCommand {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string[]]$Arguments = @()
    )

    Write-Log ("Commande : {0} {1}" -f $FilePath, ($Arguments -join ' '))
    $PreviousEAP = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $Output = & $FilePath @Arguments 2>&1
        $ExitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $PreviousEAP
    }

    foreach ($Line in $Output) {
        if ($null -ne $Line -and $Line.ToString().Trim() -ne '') {
            Write-Log $Line.ToString()
        }
    }

    return [PSCustomObject]@{
        ExitCode    = $ExitCode
        OutputLines = $Output
        OutputText  = ($Output -join "`n")
    }
}

function Get-ComputerManufacturer {
    $ComputerSystem = Get-CimInstance -ClassName Win32_ComputerSystem
    $Manufacturer = ([string]$ComputerSystem.Manufacturer).Trim()
    $Model = ([string]$ComputerSystem.Model).Trim()

    Write-Log "Constructeur détecté : $Manufacturer"
    Write-Log "Modèle détecté       : $Model"

    if ($Manufacturer -match '(?i)lenovo') { return 'LENOVO' }
    if ($Manufacturer -match '(?i)dell') { return 'DELL' }
    if ($Manufacturer -match '(?i)hewlett-packard|\bhp\b') { return 'HP' }
    if ($Manufacturer -match '(?i)asus|asustek') { return 'ASUS' }
    return 'AUTRE'
}

function Test-WingetAvailable {
    if (-not (Get-Command 'winget.exe' -ErrorAction SilentlyContinue)) {
        throw 'winget.exe introuvable'
    }
    Write-Log 'Winget détecté' 'OK'
}

# ============================================================
# PRE-FLIGHT : horloge, services, sources winget
# ============================================================

function Test-CSystemClockHealth {
    # Une horloge fausse fait echouer la validation des certificats TLS
    # des sources winget / Microsoft Store (0x8A15005E).
    try {
        $w32Time = Get-Service -Name 'w32time' -ErrorAction SilentlyContinue
        if ($null -ne $w32Time -and $w32Time.Status -ne 'Running') {
            try {
                Start-Service -Name 'w32time' -ErrorAction Stop
                Write-Log 'Service w32time démarré' 'OK'
            }
            catch {
                Write-Log "Service w32time non démarré : $($_.Exception.Message)" 'WARN'
            }
        }
        $null = & w32tm.exe /resync /force 2>&1
        Write-Log 'Synchronisation horloge tentée (w32tm /resync /force)' 'INFO'
    }
    catch {
        Write-Log "Contrôle horloge impossible : $($_.Exception.Message)" 'WARN'
    }
}

function Test-WingetRequiredServices {
    foreach ($name in @('InstallService', 'DoSvc', 'wuauserv')) {
        $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
        if ($null -eq $svc) {
            Write-Log "Service $name introuvable sur ce poste" 'WARN'
            continue
        }
        Write-Log "Service $name : $($svc.Status) / $($svc.StartType)" 'INFO'
        if ($svc.Status -ne 'Running' -and $svc.StartType -ne 'Disabled') {
            try {
                Start-Service -Name $name -ErrorAction Stop
                Write-Log "Service $name démarré" 'OK'
            }
            catch {
                Write-Log "Service $name non démarré : $($_.Exception.Message)" 'WARN'
            }
        }
    }
}

function Repair-WingetSources {
    param([switch]$AllowPinBypass)

    Test-WingetAvailable

    $null = Invoke-LoggedCommand -FilePath 'winget.exe' -Arguments @('source', 'list')
    $update = Invoke-LoggedCommand -FilePath 'winget.exe' -Arguments @('source', 'update')

    if ($update.ExitCode -ne 0) {
        Write-Log 'Mise à jour des sources échouée ; tentative winget source reset --force' 'WARN'
        $null = Invoke-LoggedCommand -FilePath 'winget.exe' -Arguments @('source', 'reset', '--force')
        $null = Invoke-LoggedCommand -FilePath 'winget.exe' -Arguments @('source', 'update')
    }

    if ($AllowPinBypass) {
        # Contournement PONCTUEL du certificate pinning en réseau avec
        # inspection TLS. A refermer après le déploiement :
        # winget settings --disable BypassCertificatePinningForMicrosoftStore
        $null = Invoke-LoggedCommand -FilePath 'winget.exe' -Arguments @(
            'settings', '--enable', 'BypassCertificatePinningForMicrosoftStore'
        )
        Write-Log 'Contournement temporaire du pinning certificat Microsoft Store activé' 'WARN'
    }
}

function Install-WingetPackageWithRetry {
    param(
        [Parameter(Mandatory = $true)][string]$PackageId,
        [ValidateSet('winget', 'msstore')][string]$Source = 'winget',
        [int]$MaxRetries = 2
    )

    $attempt = 0
    $pinBypassed = $false

    while ($attempt -lt $MaxRetries) {
        $attempt++
        try {
            $result = Invoke-LoggedCommand -FilePath 'winget.exe' -Arguments @(
                'install', '--id', $PackageId, '-e', '--source', $Source, '--silent',
                '--accept-package-agreements', '--accept-source-agreements',
                '--disable-interactivity'
            )
        }
        catch {
            Write-Log "Commande winget indisponible pour $PackageId : $($_.Exception.Message)" 'WARN'
            return $false
        }

        if ($result.ExitCode -eq 0) {
            Write-Log "$PackageId installé (source $Source)" 'OK'
            return $true
        }

        $certIssue = ($result.OutputText -match '0x8a15005e')
        if ($certIssue -and -not $pinBypassed) {
            Write-Log "Source $Source rejetée (0x8a15005e) : contournement pinning puis nouvelle tentative" 'WARN'
            Repair-WingetSources -AllowPinBypass
            $pinBypassed = $true
            Start-Sleep -Seconds 2
            continue
        }

        Write-Log "Échec $PackageId (tentative $attempt/$MaxRetries, code $($result.ExitCode))" 'WARN'
        if ($attempt -lt $MaxRetries) { Start-Sleep -Seconds 5 }
    }

    return $false
}

# ============================================================
# CORRIGE : Get-UpdateMode supporte le mode Prevalidé/Silencieux
# ============================================================
function Get-UpdateMode {
    param([Parameter(Mandatory = $true)][string]$ManufacturerName)

    $ExecutionMode = Get-CGlobalExecutionMode

    if ($ExecutionMode -ne 'Interactif') {
        # Mode Prévalidé ou Silencieux : utiliser la décision centralisée
        $Prevalidated = [string](Get-CGlobalDecision -Key 'ManufacturerUpdate' -Default 'Cancel')
        Write-Log "Mode $ExecutionMode : décision prévalidée constructeur = $Prevalidated" "INFO"

        switch ($Prevalidated) {
            'Yes' {
                Write-Log 'Mode prévalidé : toutes les mises à jour, redémarrage autorisé' 'WARN'
                return 'ALL'
            }
            'No' {
                Write-Log 'Mode prévalidé : mises à jour sans redémarrage forcé' 'OK'
                return 'NO_FORCED_REBOOT'
            }
            default {
                Write-Log 'Script 19 ignoré (décision prévalidée = Cancel)' 'WARN'
                return 'CANCEL'
            }
        }
    }

    # Mode Interactif : popup classique
    $Message = @"
Choisissez le mode d'installation pour $ManufacturerName :

Oui = TOUTES les mises à jour (BIOS / Firmware inclus)
      Le poste peut redémarrer avant la fin des scripts CGLOBAL.

Non = Mises à jour sans redémarrage forcé
      Les mises à jour peuvent demander un redémarrage, mais celui-ci
      ne sera pas déclenché automatiquement pendant la séquence CGLOBAL.

Annuler = Ignorer CE script et continuer les scripts suivants.
"@

    $Choice = Show-CGlobalPopup -Message $Message -Title 'Mises à jour constructeur' `
        -Buttons 'YesNoCancel' -Icon 'Question'

    if ($Choice -eq [System.Windows.Forms.DialogResult]::Yes) {
        Write-Log 'Mode choisi : toutes les mises à jour, redémarrage constructeur autorisé' 'WARN'
        return 'ALL'
    }
    if ($Choice -eq [System.Windows.Forms.DialogResult]::No) {
        Write-Log 'Mode choisi : mises à jour sans redémarrage forcé' 'OK'
        return 'NO_FORCED_REBOOT'
    }

    Write-Log 'Script 19 ignoré par l utilisateur : poursuite des scripts suivants' 'WARN'
    return 'CANCEL'
}

function Test-AppxPackageInstalled {
    param([Parameter(Mandatory = $true)][string[]]$NamePatterns)

    $Packages = @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue)
    foreach ($Package in $Packages) {
        foreach ($Pattern in $NamePatterns) {
            if ($Package.Name -like $Pattern -or $Package.PackageFamilyName -like $Pattern) {
                return $true
            }
        }
    }
    return $false
}

# ============================================================
# LENOVO
# Commercial Vantage = OPTIONNEL (best-effort, jamais bloquant)
# ============================================================
function Install-LenovoCommercialVantageBestEffort {
    $Patterns = @(
        'E046963F.LenovoSettingsforEnterprise*',
        'E046963F.LenovoCompanion*',
        '*LenovoCommercialVantage*',
        '*LenovoVantage*'
    )

    if (Test-AppxPackageInstalled -NamePatterns $Patterns) {
        Write-Log 'Lenovo Vantage ou Commercial Vantage est déjà installé' 'OK'
        return
    }

    Write-Log 'Commercial Vantage absent : tentative best-effort depuis Microsoft Store (non bloquant)' 'WARN'

    try {
        Test-CSystemClockHealth
        Test-WingetRequiredServices
        Repair-WingetSources

        $ok = Install-WingetPackageWithRetry -PackageId '9NR5B8GVVM13' -Source 'msstore' -MaxRetries 2
        if (-not $ok) {
            Write-Log 'Commercial Vantage non installé (source msstore indisponible) : poursuite avec System Update' 'WARN'
            return
        }

        if (Test-AppxPackageInstalled -NamePatterns $Patterns) {
            Write-Log 'Lenovo Commercial Vantage vérifié après installation' 'OK'
        }
        else {
            Write-Log 'Package signalé installé mais AppX introuvable : poursuite avec System Update' 'WARN'
        }
    }
    catch {
        # Composant optionnel : ne jamais faire échouer le script sur Vantage
        Write-Log "Tentative Vantage interrompue (non bloquante) : $($_.Exception.Message)" 'WARN'
    }
}

function Get-LenovoSystemUpdatePath {
    $Paths = @(
        'C:\Program Files (x86)\Lenovo\System Update\tvsu.exe',
        'C:\Program Files\Lenovo\System Update\tvsu.exe'
    )
    foreach ($Path in $Paths) {
        if (Test-Path -LiteralPath $Path) { return $Path }
    }
    return $null
}

function Copy-LenovoInstallerFromSource {
    # Copie paresseuse : uniquement sur un poste Lenovo qui en a besoin.
    # Retourne le chemin local de l'installeur, ou $null.
    param([Parameter(Mandatory = $true)][string]$CGlobalPath)

    $sourceDir = Join-Path $CGlobalPath 'tools\lenovo'
    if (-not (Test-Path -LiteralPath $sourceDir)) { return $null }

    $installer = Get-ChildItem -Path $sourceDir -Filter 'system_update_*.exe' `
        -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    if ($null -eq $installer) { return $null }

    $cacheDir = 'C:\_CGLOBAL\Installers\lenovo'
    New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null
    $target = Join-Path $cacheDir $installer.Name
    Copy-Item -LiteralPath $installer.FullName -Destination $target -Force
    Write-Log "Installeur tvsu copié depuis le support source : $($installer.Name)" 'INFO'
    return $target
}

function Install-LenovoSystemUpdateRobust {
    $TvsuPath = Get-LenovoSystemUpdatePath
    if ($null -ne $TvsuPath) {
        Write-Log "Lenovo System Update déjà installé : $TvsuPath" 'OK'
        return $TvsuPath
    }

    # Voie 1 : installeur déjà présent dans le miroir local
    # C:\_CGLOBAL\Installers\lenovo\system_update_*.exe (Inno Setup, silence officiel Lenovo)
    $installerRoot = 'C:\_CGLOBAL\Installers\lenovo'
    $installerPath = $null

    $mirrorInstaller = Get-ChildItem -Path $installerRoot -Filter 'system_update_*.exe' `
        -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    if ($null -ne $mirrorInstaller) {
        $installerPath = $mirrorInstaller.FullName
    }

    # Voie 1bis : copie paresseuse depuis le support source (USB / partage).
    # Ce bloc n'est atteint que sur poste Lenovo ; aucun fichier copié sur Dell.

	if ($null -eq $installerPath) {
		$mediaRoot = Get-CGlobalMediaRoot
		if ($null -ne $mediaRoot) {
        $installerPath = Copy-LenovoInstallerFromSource -CGlobalPath $mediaRoot
		}
	}

    if ($null -ne $installerPath) {
        Write-Log "Installeur tvsu utilisé : $installerPath" 'INFO'
        $proc = Start-Process -FilePath $installerPath `
            -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' `
            -Wait -PassThru -NoNewWindow
        Write-Log "Installeur tvsu code de sortie : $($proc.ExitCode)" 'INFO'

        $TvsuPath = Get-LenovoSystemUpdatePath
        if ($null -ne $TvsuPath) {
            Write-Log "Lenovo System Update installé hors-ligne : $TvsuPath" 'OK'
            return $TvsuPath
        }
        Write-Log 'Installeur tvsu n a pas produit tvsu.exe ; bascule sur winget' 'WARN'
    }

    # Voie 2 : winget source winget (insensible à la panne msstore 0x8A15005E)
    try {
        Test-WingetAvailable
        Test-CSystemClockHealth
        Test-WingetRequiredServices
        Repair-WingetSources

        $ok = Install-WingetPackageWithRetry -PackageId 'Lenovo.SystemUpdate' -Source 'winget' -MaxRetries 2
        if ($ok) {
            Start-Sleep -Seconds 5
            $TvsuPath = Get-LenovoSystemUpdatePath
            if ($null -ne $TvsuPath) {
                Write-Log "Lenovo System Update installé via winget : $TvsuPath" 'OK'
                return $TvsuPath
            }
        }
    }
    catch {
        Write-Log "Voie winget indisponible : $($_.Exception.Message)" 'WARN'
    }

    throw 'tvsu.exe introuvable après installeur local/source et winget Lenovo.SystemUpdate'
}

function Set-LenovoSystemUpdatePolicy {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('ALL', 'NO_FORCED_REBOOT')][string]$UpdateMode
    )

    $PolicyPaths = @(
        'HKLM:\SOFTWARE\Policies\Lenovo\System Update\UserSettings\General',
        'HKLM:\SOFTWARE\WOW6432Node\Policies\Lenovo\System Update\UserSettings\General'
    )

    if ($UpdateMode -eq 'ALL') {
        $AdminCommandLine = '/CM -search A -action INSTALL -includerebootpackages 1,3,4,5 -nolicense -noicon -exporttowmi'
    }
    else {
        # Types 1 et 3 autorises ; redemarrage du type 3 neutralise.
        # Types 4 (arret) et 5 (redemarrage obligatoire) exclus.
        $AdminCommandLine = '/CM -search A -action INSTALL -includerebootpackages 1,3 -noreboot -nolicense -noicon -exporttowmi'
    }

    foreach ($PolicyPath in $PolicyPaths) {
        if (-not (Test-Path -LiteralPath $PolicyPath)) {
            New-Item -Path $PolicyPath -Force | Out-Null
        }
        New-ItemProperty -Path $PolicyPath -Name 'AdminCommandLine' `
            -PropertyType String -Value $AdminCommandLine -Force | Out-Null
    }
    Write-Log "Politique Lenovo configurée : $AdminCommandLine" 'OK'
}

function Disable-LenovoAutomaticScheduler {
    $SchedulerPaths = @(
        'HKLM:\SOFTWARE\Lenovo\System Update\Preferences\UserSettings\Scheduler',
        'HKLM:\SOFTWARE\WOW6432Node\Lenovo\System Update\Preferences\UserSettings\Scheduler'
    )

    foreach ($SchedulerPath in $SchedulerPaths) {
        if (-not (Test-Path -LiteralPath $SchedulerPath)) {
            New-Item -Path $SchedulerPath -Force | Out-Null
        }
        New-ItemProperty -Path $SchedulerPath -Name 'SchedulerAbility' `
            -PropertyType String -Value 'NO' -Force | Out-Null
    }
    Write-Log 'Planification automatique Lenovo System Update désactivée (32 et 64 bits)' 'OK'
}

function Invoke-LenovoUpdates {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('ALL', 'NO_FORCED_REBOOT')][string]$UpdateMode
    )

    Install-LenovoCommercialVantageBestEffort
    $TvsuPath = Install-LenovoSystemUpdateRobust
    Set-LenovoSystemUpdatePolicy -UpdateMode $UpdateMode
    Disable-LenovoAutomaticScheduler

    $Result = Invoke-LoggedCommand -FilePath $TvsuPath -Arguments @('/CM')
    if ($Result.ExitCode -eq 3010) {
        $script:RebootRequired = $true
        Write-Log 'Traitement Lenovo terminé : redémarrage requis' 'WARN'
    }
    elseif ($Result.ExitCode -ne 0) {
        throw "Lenovo System Update a retourné le code $($Result.ExitCode)"
    }
    else {
        Write-Log 'Traitement Lenovo System Update terminé' 'OK'
    }
}

# ============================================================
# DELL
# ============================================================
function Get-DellCommandUpdatePath {
    $Paths = @(
        'C:\Program Files\Dell\CommandUpdate\dcu-cli.exe',
        'C:\Program Files (x86)\Dell\CommandUpdate\dcu-cli.exe'
    )
    foreach ($Path in $Paths) {
        if (Test-Path -LiteralPath $Path) { return $Path }
    }
    return $null
}

function Install-DellCommandUpdate {
    $DcuPath = Get-DellCommandUpdatePath
    if ($null -ne $DcuPath) {
        Write-Log "Dell Command Update déjà installé : $DcuPath" 'OK'
        return $DcuPath
    }

    Write-Log 'Dell Command Update absent : installation via Winget (source winget)' 'WARN'

    try {
        Test-CSystemClockHealth
        Test-WingetRequiredServices
        Repair-WingetSources
    }
    catch {
        Write-Log "Pré-flight winget indisponible : $($_.Exception.Message)" 'WARN'
    }

    $ok = Install-WingetPackageWithRetry -PackageId 'Dell.CommandUpdate' -Source 'winget' -MaxRetries 2
    if (-not $ok) {
        throw 'Échec de l installation de Dell Command Update (winget Dell.CommandUpdate)'
    }

    $DcuPath = Get-DellCommandUpdatePath
    if ($null -eq $DcuPath) {
        throw 'dcu-cli.exe introuvable après installation de Dell Command Update'
    }
    Write-Log "Dell Command Update installé : $DcuPath" 'OK'
    return $DcuPath
}

function Invoke-DellUpdates {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('ALL', 'NO_FORCED_REBOOT')][string]$UpdateMode
    )

    $DcuPath = Install-DellCommandUpdate
    $DellLog = 'C:\_CGLOBAL\Logs\DellCommandUpdate.log'

    if ($UpdateMode -eq 'ALL') {
        $RebootArgument = '-reboot=enable'
        Write-Log 'Dell : toutes les mises à jour sont autorisées avec redémarrage automatique' 'WARN'
    }
    else {
        $RebootArgument = '-reboot=disable'
        Write-Log 'Dell : redémarrage automatique désactivé pour poursuivre CGLOBAL' 'OK'
    }

    $Result = Invoke-LoggedCommand -FilePath $DcuPath -Arguments @(
        '/applyUpdates',
        '-updateType=bios,firmware,driver,application,others',
        '-silent',
        $RebootArgument,
        "-outputLog=$DellLog"
    )

    if ($Result.ExitCode -eq 0) {
        Write-Log 'Traitement Dell Command Update terminé' 'OK'
    }
    elseif ($Result.ExitCode -eq 1 -or $Result.ExitCode -eq 3010) {
        $script:RebootRequired = $true
        Write-Log "Traitement Dell terminé avec le code $($Result.ExitCode) : redémarrage requis" 'WARN'
    }
    elseif ($Result.ExitCode -eq 500) {
        Write-Log 'Dell Command Update : aucune mise à jour disponible (code 500)' 'WARN'
        # CORRIGE : popup uniquement en mode interactif
        if ((Get-CGlobalExecutionMode) -eq 'Interactif') {
            Show-CGlobalPopup -Title 'Mises à jour Dell' -Buttons 'OK' -Icon 'Information' `
                -Message "Dell Command Update n'a trouvé aucune mise à jour disponible pour ce poste." | Out-Null
        }
    }
    else {
        throw "Dell Command Update a retourné le code $($Result.ExitCode)"
    }
}

function Test-PendingReboot {
    if (
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
    ) {
        $script:RebootRequired = $true
    }

    if ($script:RebootRequired) {
        Write-Log 'Un redémarrage est requis' 'WARN'
    }
    else {
        Write-Log 'Aucun redémarrage en attente détecté' 'OK'
    }
}

try {
    Write-Log '=== MISES À JOURS CONSTRUCTEUR ==='
    $Manufacturer = Get-ComputerManufacturer

    switch ($Manufacturer) {
        'LENOVO' {
            $UpdateMode = Get-UpdateMode -ManufacturerName 'Lenovo'
            if ($UpdateMode -eq 'CANCEL') { exit 0 }
            Invoke-LenovoUpdates -UpdateMode $UpdateMode
            Test-PendingReboot
        }
        'DELL' {
            $UpdateMode = Get-UpdateMode -ManufacturerName 'Dell'
            if ($UpdateMode -eq 'CANCEL') { exit 0 }
            Invoke-DellUpdates -UpdateMode $UpdateMode
            Test-PendingReboot
        }
        'HP' {
            Write-Log 'Poste HP détecté : HP Image Assistant non encore activé dans cette version' 'WARN'
        }
        'ASUS' {
            Write-Log 'Poste ASUS détecté : automatisation MyASUS non implémentée' 'WARN'
        }
        default {
            Write-Log 'Constructeur non pris en charge : aucune action effectuée' 'WARN'
        }
    }

    # CORRIGE : popup reboot uniquement en mode interactif
    if ($script:RebootRequired) {
        if ((Get-CGlobalExecutionMode) -eq 'Interactif') {
            Show-CGlobalPopup -Message "Les mises à jour constructeur nécessitent un redémarrage du poste.`n`nPensez à redémarrer avant de considérer le déploiement terminé." `
                -Title 'Redémarrage requis' -Buttons 'OK' -Icon 'Exclamation' | Out-Null
            Write-Log 'Popup de redémarrage requis affiché à l opérateur' 'WARN'
        }
        else {
            Write-Log 'Redémarrage requis (mode non-interactif, pas de popup)' 'WARN'
        }
    }

    Write-Log 'Mises à jour constructeur terminées' 'OK'
    exit 0
}
catch {
    Write-Log $_.Exception.Message 'ERROR'
    exit 1
}
