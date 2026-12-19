# Depuis la racine, avec Godot 4.7.2 standard (executable _console).
param([Parameter(Mandatory)][string]$Godot)
$ErrorActionPreference = 'Stop'
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$racine = Split-Path -Parent $PSScriptRoot

function Recevoir-Fichier([string]$Url, [string]$Nom, [string]$Hash) {
    $chemin = Join-Path 'build' $Nom
    if (!(Test-Path -LiteralPath $chemin) -or (Get-FileHash $chemin).Hash -ne $Hash) {
        curl.exe -fsSL --retry 3 $Url -o $chemin
        if ($LASTEXITCODE -or (Get-FileHash $chemin).Hash -ne $Hash) {
            throw "Echec du telechargement ou empreinte incorrecte pour $Nom"
        }
    }
}

function Executer-Godot([string]$Nom, [string[]]$Arguments) {
    $journal = "build/$Nom.log"
    & $Godot --headless --path . @Arguments *> $journal
    if ($LASTEXITCODE -or (Select-String -Path $journal -Pattern 'ERROR:|ERREUR:|SCRIPT ERROR|instances were leaked')) {
        Get-Content $journal -Tail 30
        throw "Echec de $Nom (voir $journal)"
    }
    Write-Output "$Nom OK"
}

$profil = $env:APPDATA
Push-Location $racine
try {
    $version = (Select-String '^config/version="(\d+\.\d+\.\d+)"' project.godot).Matches.Groups[1].Value
    if (!$version) { throw 'Version absente de project.godot' }
    $env:APPDATA = Join-Path $racine 'build\profil-export'
    New-Item -ItemType Directory -Force $env:APPDATA,'build/windows/licences' | Out-Null
    New-Item -ItemType File -Force build/.gdignore | Out-Null
    if ((& $Godot --version) -notmatch '^4\.7\.2\.stable') { throw 'Godot 4.7.2 requis' }

    $base = 'https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable'
    Recevoir-Fichier "$base/Godot_v4.7.2-stable_export_templates.tpz" templates.zip f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011
    tar.exe -xf build/templates.zip -C build templates/windows_release_x86_64.exe
    if ($LASTEXITCODE) { throw 'Modele Windows introuvable' }
    Recevoir-Fichier 'https://downloads.sourceforge.net/project/nsis/NSIS%203/3.11/nsis-3.11.zip' nsis.zip c7d27f780ddb6cffb4730138cd1591e841f4b7edb155856901cdf5f214394fa1
    tar.exe -xf build/nsis.zip -C build
    if ($LASTEXITCODE) { throw 'Erreur extraction NSIS' }

    Executer-Godot import @('--import')
    foreach ($test in 'test_arene','test_bots') {
        Executer-Godot $test @('--script',"res://tests/$test.gd",'--quit-after','6000')
        if (!(Select-String "Fin des tests .*erreurs = 0" "build/$test.log")) { throw "$test incomplet" }
    }
    Executer-Godot export @('--export-release','Windows x64')
    if ((Get-FileHash build/windows/turbo.dll).Hash -ne (Get-FileHash turbo/bin/turbo.dll).Hash) {
        throw 'Extension native incorrecte'
    }
    $jeu = Start-Process -FilePath "$racine\build\windows\Arene-Turbo.exe" -WorkingDirectory "$racine\build\windows" -WindowStyle Hidden -PassThru -ArgumentList '--headless --log-file verification.log -- --test-export'
    if (!$jeu.WaitForExit(60000)) {
        $jeu.Kill()
        throw 'Verification de la version exportee trop longue'
    }
    if ($jeu.ExitCode -or !(Select-String 'Export OK' build/windows/verification.log) -or
            (Select-String 'ERROR:|ERREUR:|SCRIPT ERROR' build/windows/verification.log)) {
        throw 'Echec du test du jeu exporte, voir build/windows/verification.log'
    }
    Write-Output 'Jeu exporte OK'

    $source = 'https://raw.githubusercontent.com/godotengine/godot/4.7.2-stable'
    Recevoir-Fichier "$source/LICENSE.txt" Godot-LICENSE.txt b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80
    Recevoir-Fichier "$source/COPYRIGHT.txt" Godot-COPYRIGHT.txt cb1980c88089573bcacd7221d777c689bb8bbd778799f24c27fca0fe5f774d6d
    $licences = 'build/windows/licences'
    $sources = Get-Item -Path 'licences/*.txt','LICENSE','LICENCES-TIERS.md','build/Godot-LICENSE.txt','build/Godot-COPYRIGHT.txt'
    $sources | Copy-Item -Destination $licences
    Copy-Item build/nsis-3.11/COPYING "$licences/NSIS.txt"
    $noms = @($sources.Name) + 'NSIS.txt'
    foreach ($nom in $noms) {
        if ($nom -notmatch '^[A-Za-z0-9._-]+$') { throw "Nom de licence incorrect : $nom" }
    }
    $noms | ForEach-Object {
        'File "..\build\windows\licences\' + $_ + '"'
    } | Set-Content build/ajout-licences.nsh -Encoding ascii
    $noms | ForEach-Object {
        'Delete "$INSTDIR\licences\' + $_ + '"'
    } | Set-Content build/retrait-licences.nsh -Encoding ascii

    & build/nsis-3.11/makensis.exe /V2 /INPUTCHARSET UTF8 "/DVERSION=$version" outils/installation.nsi
    if ($LASTEXITCODE) { throw 'Echec NSIS' }
    $zip = 'build/Arene-Turbo-Portable-x64.zip'
    $notices = $noms | ForEach-Object { "licences/$_" }
    tar.exe -a -cf $zip -C build/windows Arene-Turbo.exe turbo.dll @notices
    if ($LASTEXITCODE) { throw 'Echec ZIP' }
    Get-FileHash 'build/Arene-Turbo-Setup-x64.exe',$zip | ForEach-Object {
        $_.Hash.ToLowerInvariant() + '  ' + (Split-Path -Leaf $_.Path)
    } | Set-Content build/SHA256SUMS.txt -Encoding ascii
    Get-Content build/SHA256SUMS.txt
} finally {
    $env:APPDATA = $profil
    Pop-Location
}
