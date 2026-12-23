# Inventory functions shared by Update-Machine.ps1 (SYSTEM, PowerShell 7) and Update-User.ps1 (user, Windows
# PowerShell 5.1). Keep ASCII-only and 5.1-compatible. Nothing here changes the machine: it only reads files,
# the registry and CIM.
$inventoryErrors = @()

# Runs one inventory part. A failing part is noted in inventoryErrors and gives an empty list, so it never stops the
# upgrades or the report.
function Get-Safely([string]$Name, [scriptblock]$Block) {
    try { , @(& $Block) } catch { $script:inventoryErrors += "$Name`: $_"; , @() }
}

function Read-Json([string]$Path) {
    # 5.1's ConvertFrom-Json fails on keys that differ only in case and on some very large files: treat as unreadable.
    if (-not (Test-Path -LiteralPath $Path)) { return $null }   # checked first: caught errors still fill the transcript
    try { Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { $null }
}

# Raw uninstall entries, as Settings > Apps shows them. winget merges some (all .NET runtimes become one package).
function Get-ArpEntries([string[]]$Roots) {
    foreach ($root in $Roots) {
        foreach ($k in Get-ChildItem $root -ErrorAction SilentlyContinue) {
            $p = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
            if ($p.DisplayName -and -not $p.SystemComponent -and -not $p.ParentKeyName) {
                [ordered]@{ name = $p.DisplayName; version = $p.DisplayVersion; publisher = $p.Publisher }
            }
        }
    }
}

# Python packages of one environment, read from the *.dist-info / *.egg-info folder names (no Python is run).
function Get-PythonPackages([string]$EnvPath) {
    foreach ($d in Get-ChildItem (Join-Path $EnvPath 'Lib\site-packages') -Directory -ErrorAction SilentlyContinue) {
        if ($d.Name -match '^(.+)-([^-]+)\.(dist|egg)-info$') { [ordered]@{ name = $Matches[1]; version = $Matches[2] } }
    }
}

function Get-PythonEnvs([string]$Kind, [string[]]$Paths) {
    foreach ($p in $Paths | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') } | Sort-Object -Unique) {
        if (Test-Path (Join-Path $p 'Lib\site-packages')) { [ordered]@{ kind = $Kind; path = $p; packages = @(Get-PythonPackages $p) } }
    }
}

# PEP 514: python.org, conda and other installers register their install folder here.
function Get-RegisteredPythons([string[]]$Roots) {
    foreach ($k in Get-Item ($Roots | ForEach-Object { "$_\*\*\InstallPath" }) -ErrorAction SilentlyContinue) { $k.GetValue('') }
}

function Get-SubFolders([string[]]$Paths) {
    foreach ($p in $Paths) { Get-ChildItem $p -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName } }
}

# Global npm packages from node_modules folders (scoped packages are one level deeper).
function Get-NpmPackages([string[]]$NodeModules) {
    foreach ($nm in $NodeModules | Where-Object { $_ } | Sort-Object -Unique) {
        foreach ($d in Get-ChildItem $nm -Directory -ErrorAction SilentlyContinue) {
            $dirs = if ($d.Name -like '@*') { Get-ChildItem $d.FullName -Directory -ErrorAction SilentlyContinue } else { $d }
            foreach ($x in $dirs) {
                $m = Read-Json (Join-Path $x.FullName 'package.json')
                if ($m.name) { [ordered]@{ name = $m.name; version = $m.version; path = $nm } }
            }
        }
    }
}

# What the collector flags: may read and change all websites, read cookies, start programs (native messaging).
function Get-PermissionFlags($Perms) {
    $p = @($Perms | Where-Object { $_ -is [string] })
    [ordered]@{
        allSites        = [bool]($p | Where-Object { $_ -match '^(<all_urls>|\*://\*/.*|https?://\*/.*)$' })
        cookies         = 'cookies' -in $p
        nativeMessaging = 'nativeMessaging' -in $p
    }
}

function Resolve-ManifestName($Manifest, [string]$Dir) {
    if ($Manifest.name -match '^__MSG_(.+)__$') {
        $key = $Matches[1]
        foreach ($loc in @($Manifest.default_locale, 'en', 'en_US') | Where-Object { $_ }) {
            $v = (Read-Json (Join-Path $Dir "_locales\$loc\messages.json")).$key.message
            if ($v) { return $v }
        }
    }
    $Manifest.name
}

function New-Extension($App, $ProfileName, $Id, $Name, $Version, $Enabled, $Flags) {
    $e = [ordered]@{ app = $App; profile = $ProfileName; id = $Id; name = $Name; version = $Version; enabled = $Enabled }
    if ($Flags) { foreach ($k in $Flags.Keys) { $e[$k] = $Flags[$k] } }
    $e
}

# Extensions of this user in Edge, Chrome, Brave (every profile) and Firefox.
function Get-BrowserExtensions {
    $chromium = [ordered]@{ Edge = 'Microsoft\Edge'; Chrome = 'Google\Chrome'; Brave = 'BraveSoftware\Brave-Browser' }
    foreach ($b in $chromium.Keys) {
        foreach ($prof in Get-ChildItem "$env:LOCALAPPDATA\$($chromium[$b])\User Data" -Directory -ErrorAction SilentlyContinue) {
            if (-not (Test-Path "$($prof.FullName)\Extensions")) { continue }
            $settings = @('Secure Preferences', 'Preferences' | ForEach-Object { (Read-Json "$($prof.FullName)\$_").extensions.settings } | Where-Object { $_ })
            foreach ($ext in Get-ChildItem "$($prof.FullName)\Extensions" -Directory) {
                $verDir = Get-ChildItem $ext.FullName -Directory | Sort-Object LastWriteTime | Select-Object -Last 1
                if (-not $verDir) { continue }
                $m = Read-Json "$($verDir.FullName)\manifest.json"
                if (-not $m) { continue }
                $state = $settings | ForEach-Object { $_.($ext.Name) } | Where-Object { $_ } | Select-Object -First 1
                # Unknown when the profile's settings could not be read.
                $enabled = if ($state) { $state.state -ne 0 -and -not $state.disable_reasons } else { $null }
                $perms = @($m.permissions) + @($m.host_permissions) + @($m.content_scripts | ForEach-Object { $_.matches })
                New-Extension $b $prof.Name $ext.Name (Resolve-ManifestName $m $verDir.FullName) $m.version $enabled (Get-PermissionFlags $perms)
            }
        }
    }
    foreach ($prof in Get-ChildItem "$env:APPDATA\Mozilla\Firefox\Profiles" -Directory -ErrorAction SilentlyContinue) {
        $j = Read-Json "$($prof.FullName)\extensions.json"
        # Skip add-ons whose file is gone: Firefox only cleans extensions.json when that profile starts again.
        foreach ($a in @($j.addons) | Where-Object { $_.type -eq 'extension' -and $_.location -eq 'app-profile' -and
                                                     (-not $_.path -or (Test-Path -LiteralPath $_.path)) }) {
            $perms = @($a.userPermissions.permissions) + @($a.userPermissions.origins)
            New-Extension 'Firefox' $prof.Name $a.id $a.defaultLocale.name $a.version ([bool]$a.active) (Get-PermissionFlags $perms)
        }
    }
}

# VS Code, Cursor and VSCodium extensions of this user. Enabled state lives in a SQLite file: not read.
function Get-EditorExtensions {
    foreach ($e in ([ordered]@{ 'VS Code' = '.vscode'; Cursor = '.cursor'; VSCodium = '.vscode-oss' }).GetEnumerator()) {
        $root = "$env:USERPROFILE\$($e.Value)\extensions"
        if (-not (Test-Path $root)) { continue }
        $obsolete = @((Read-Json "$root\.obsolete").PSObject.Properties | ForEach-Object { $_.Name })
        foreach ($d in Get-ChildItem $root -Directory | Where-Object { $_.Name -notin $obsolete }) {
            $m = Read-Json "$($d.FullName)\package.json"
            if (-not $m.name) { continue }
            $name = if ($m.displayName -and $m.displayName -notlike '%*') { $m.displayName } else { $m.name }
            New-Extension $e.Key $null "$($m.publisher).$($m.name)" $name $m.version $null $null
        }
    }
}

# SIG # Begin signature block
# MIIHSAYJKoZIhvcNAQcCoIIHOTCCBzUCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDfjBN0d/1yVEBh
# AJFvFIKNHFT46P1JJ2MPA9xsYlCZHaCCBCwwggQoMIICkKADAgECAhBUC+4nkdMq
# k0XlckUFzDmHMA0GCSqGSIb3DQEBCwUAMCwxKjAoBgNVBAMMIURpcmEgQ2xpZW50
# IFVwZGF0ZSBTaWduaW5nIChtYWluKTAeFw0yNjEyMjExMzM5MDdaFw0zNjEyMjEx
# MzQ5MDVaMCwxKjAoBgNVBAMMIURpcmEgQ2xpZW50IFVwZGF0ZSBTaWduaW5nICht
# YWluKTCCAaIwDQYJKoZIhvcNAQEBBQADggGPADCCAYoCggGBAMI7C2jQfWaUKryC
# Q9gKsolfn/fcFJOBZRmSMwZsJqRVfJXtH3/6kiIaQdECOcmHciWfepaPO6+mBrL6
# 3gCXdqNZnDV9TGHk6dWpd6FtYX0mbBGLUn3wmT5HkHoK/2E4kEHvTR1SXh2kDfFl
# h/RIWFqCjFYZ2TCTBrx2ztvE4Qg2KdAyWViPXkPi4UnV40gZncLuHLGV4tD26crU
# wVk2uGQAOLFUSubrI8b+QJyiEPj+Y+ihpXHzWuKoV0WRDKEBu9a5QCC98p+Mrpn8
# jVUUqaVua9QSJoR7FwjoJf4dmO7M5ncljoUbgFS7xZlYk9Gd6Bw6Vk0hq03CExD4
# +Yg4Jlrd24atVGXKRrH4ntLtTqmnzbT5e2PTxLgFgCpGItHWBfJHw1yBJu+QypVd
# u6utodrPXV5tA/mj8o95KKT78BAt2Pl92ZF98yJFUnZ9nWi6BYA8clK7Ci9l/bkW
# JS99PK8EVia2vTRydEJuWh2kouP1KJiYKY40Ko3WpUe0b/MEZQIDAQABo0YwRDAO
# BgNVHQ8BAf8EBAMCB4AwEwYDVR0lBAwwCgYIKwYBBQUHAwMwHQYDVR0OBBYEFEze
# 8is/LNkT10dLptl2vZ5lzHVDMA0GCSqGSIb3DQEBCwUAA4IBgQCrx9NSz7bV+mWf
# EOP5KvJ61hUSKFK1jYrtuXX+ROIk9+GhOEhx/VdUsiyRFoqMapeTUINs61BIcSBk
# Ak6I8XR34mjsnyFrRSVNTC5e8/WzoUh3dXqtx/2JdWONtkbjUXNkIJ5jEkJ0izkT
# G5MHwvzub5sQ01XJ1MD3OFUP1AsPVP2zufyAoq4pfbOgDJhKHU0Ri36ieaePQfci
# SmKL03/r+LS5z4o6q+TCjPJ3glvLT4KJIA1MGn2rV7kjxcUHWlDdexXDKr6NtnKL
# YqxMHm0u/5TacRsvJkNH92OxuRz7DP9xmL/MAEWaWPBiV8pNGpiS9U2uEzk2Oacw
# pDy2HvRielbe9oTOb67VR7fhJ8aeCPUKeZ2y4ZV8euiRcnUqU93QaVPD6FTx28uY
# n1QQjHvfq7+rADmCtK1dcxJWajbiFTi0/U0jW2cFI662BR4wFvbqOBB47FusoyhY
# /93IKt4SVDqNGi1MI6TPjnpY9hOZ6teuLkm2GJ05jNJCZ2C+pbwxggJyMIICbgIB
# ATBAMCwxKjAoBgNVBAMMIURpcmEgQ2xpZW50IFVwZGF0ZSBTaWduaW5nIChtYWlu
# KQIQVAvuJ5HTKpNF5XJFBcw5hzANBglghkgBZQMEAgEFAKCBhDAYBgorBgEEAYI3
# AgEMMQowCKACgAChAoAAMBkGCSqGSIb3DQEJAzEMBgorBgEEAYI3AgEEMBwGCisG
# AQQBgjcCAQsxDjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCAUcPfaSo8A
# mjvSl/uHK902UbwbzQ7ZE1lO1qirD6rbRTANBgkqhkiG9w0BAQEFAASCAYBGbz+E
# S4hWdq9SR5aee7Bz4Vf2SwYPtUiewz6xqM6uGUgcpUP61jg/LBNSp3X1Gv4XDoGD
# bJA5quLRKGew5cPRQLPNTM1rCX0RgqO1kc/xTn5kmY8Ijubeywutwsnj3GSRiNqR
# XTWu13gREdrD5XfEWVsNFsX0RkEouy9zXt7Tp/4QCD+u7CSZYFAxLu+LdT9a836a
# PWIbYBnxbDEzOB1/ipEOen5IFBrnEROQrQxwchY+l6qeitQI9QWttnpkGgsG3UAJ
# bjCKcyXgoz35UY+1HwKE+EiyWuQIUZW61J4TQDCvX+W9zyaUGFPSc28CE2bejYrO
# uaY6t/yOH8LojWBmzfv+n2Vj0xxpXxwvwZZ+P/wsqMQjPUTgR2POkiWy5dN3o/9M
# XVzJRGgiKVNbKnB6Csb89hdrlvPDuYmHhslGbjC86i3aSZypZa6CF0l2q3lwwMe4
# 0jHlHBGhbU+t4DXvWGd4pDzdbWcwNV/3beh+M5rJYhkz4IKYSxccYSkihSE=
# SIG # End signature block
