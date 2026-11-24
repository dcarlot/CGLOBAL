#Requires -Version 5.1
#Requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'

Import-Module "C:\_CGLOBAL\PS1\CGLOBAL.Common.psm1" -Force
$LogFile = Get-CGlobalLogFile -ScriptPath $MyInvocation.MyCommand.Path
Initialize-CGlobalLog -LogFile $LogFile

try {

    Write-Log "Configuration du menu contextuel classique"

    $RegKeys = @(
        "HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32",
        "HKCU:\Software\Classes\CLSID\{51668040-5e31-4023-bbe3-149163bd80f1}\InprocServer32"
    )

    foreach ($RegKey in $RegKeys) {

        Write-Log "Configuration de la clé : $RegKey"

        New-Item -Path $RegKey -Force | Out-Null

        Set-ItemProperty `
            -Path $RegKey `
            -Name "(Default)" `
            -Value "" `
            -Force

        $Value = (Get-ItemProperty -Path $RegKey)."(default)"

        if ($null -ne $Value -and $Value -ne "") {
            throw "Vérification échouée pour la clé : $RegKey"
        }

        Write-Log "Vérification OK : $RegKey" "OK"
    }

    Write-Log "Configuration du menu contextuel classique terminée" "OK"

}
catch {

    Write-Log $_.Exception.Message "ERROR"
    exit 1
}