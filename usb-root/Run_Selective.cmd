@echo off
setlocal EnableDelayedExpansion

:: ============================================================
:: Run_Selective.cmd - v3 robuste
::  - Detection du support via %~dp0 ; variable CGLOBAL_USB pour
::    les modules PowerShell (script 19, option C)
::  - Exclusion de tools\lenovo : aucun installeur tvsu sur les Dell
::  - Controle robocopy (code >=8) apres chaque copie
::  - Traces + pause en cas d'echec pour eviter la fermeture instantanee
::  - Fichier en ASCII pour eliminer tout probleme de page de codes
:: ============================================================

:: --- Etape 1 : verification des droits administrateur ---
net session >nul 2>&1
if not errorlevel 1 goto :admin_ok

echo [INFO] Relance en tant qu'administrateur...
powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
if errorlevel 1 (
    echo [ERREUR] Elevation refusee ou impossible.
    echo           Clic droit sur le .cmd puis "Executer en tant qu'administrateur".
    pause
)
exit /b
:admin_ok

:: --- Etape 2 : detection du support source ---
set "USBPath=%~dp0"
set "USBPath=%USBPath:~0,-1%"
set "CGLOBAL_USB=%USBPath%"

chcp 65001 >nul
title CGLOBAL - Preparation en cours
cls

echo ============================================================
echo   CGLOBAL - Post-Installation Windows 11
echo ============================================================
echo.
echo   Preparation du poste, veuillez patienter...
echo   Source : %USBPath%
echo.

if not exist "C:\_CGLOBAL" mkdir "C:\_CGLOBAL"

:: --- Etape 3 : copie du dossier Installers (/MIR) ---
echo [1/3] Copie des installateurs...
if exist "%USBPath%\_CGLOBAL\Installers" (
    robocopy "%USBPath%\_CGLOBAL\Installers" "C:\_CGLOBAL\Installers" /E /MIR /NP /NDL /NFL
) else (
    echo       Dossier Installers absent sur la source : etape ignoree.
)
if errorlevel 8 goto :copy_error
echo.

:: --- Etape 4 : copie des scripts PowerShell (/MIR) ---
echo [2/3] Copie des scripts PowerShell...
if exist "%USBPath%\_CGLOBAL\PS1" (
    robocopy "%USBPath%\_CGLOBAL\PS1" "C:\_CGLOBAL\PS1" /E /MIR /NP /NDL /NFL
) else (
    echo [ERREUR] Dossier PS1 absent sur la source.
    goto :copy_error
)
if errorlevel 8 goto :copy_error
echo.

:: --- Etape 5 : reste des fichiers, SANS /MIR ---
:: tools\lenovo exclu : l'installeur tvsu est copie a la demande
:: par le script 19 uniquement sur un poste Lenovo.
echo [3/3] Copie des fichiers complementaires...
robocopy "%USBPath%\_CGLOBAL" "C:\_CGLOBAL" /E /XD Installers PS1 "%USBPath%\_CGLOBAL\tools\lenovo" /XF wifi.secret /NP /NDL /NFL
if errorlevel 8 goto :copy_error
echo.

goto :copy_ok

:copy_error
echo.
echo [ERREUR] La copie des fichiers a echoue. Code : %errorlevel%
echo           Verifiez la cle USB, puis relancez en administrateur.
echo.
pause
exit /b 1

:copy_ok
echo ============================================================
echo   Copie terminee avec succes.
echo   Lancement de l'interface de selection...
echo ============================================================
echo.

:: --- Nettoyage des anciens logs ---
if exist "C:\_CGLOBAL\Logs" rd /s /q "C:\_CGLOBAL\Logs"
mkdir "C:\_CGLOBAL\Logs" 2>nul

:: --- Controle de presence de l'interface avant lancement ---
if not exist "C:\_CGLOBAL\PS1\Run_Selective.ps1" goto :no_ps1

:: --- Lancement de l'interface PowerShell ---
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\_CGLOBAL\PS1\Run_Selective.ps1" -USBPath "%USBPath%"
goto :end

:no_ps1
echo [ERREUR] C:\_CGLOBAL\PS1\Run_Selective.ps1 introuvable apres la copie.
echo           Verifiez le dossier _CGLOBAL\PS1 de la cle USB.
pause
exit /b 1

:end
exit /b
