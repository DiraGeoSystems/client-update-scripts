# Task DiraUpdate-Machine, runs as SYSTEM in PowerShell 7 (Microsoft.WinGet.Client does not support SYSTEM in 5.1).
# 1. Self-update from the public release repo, only with a valid signature from a pinned signer.
# 2. winget upgrade of everything machine-wide (winget source only, never --include-unknown).
# 3. choco upgrade all, if choco is installed.
# 4. Write machine-state.json, which the user task puts into its report: apps, raw uninstall list, Python and npm
#    packages, drivers, hardware and security state (see Inventory.ps1).
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\Config.ps1"
$dir = $DiraConfig.InstallDir
Start-Transcript "$dir\machine.log" -Force | Out-Null   # last run only

function Update-Self {
    $trusted = @(Get-Content "$dir\trusted-signers.txt" | Where-Object { $_ })
    $tmp = Join-Path $env:TEMP "dira-update-$(Get-Random)"
    New-Item -ItemType Directory $tmp | Out-Null
    function Get-Verified($f) {
        Invoke-WebRequest "$($DiraConfig.UpdateBaseUrl)/$f" -OutFile "$tmp\$f" -UseBasicParsing
        $sig = Get-AuthenticodeSignature "$tmp\$f"
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Thumbprint -notin $trusted) {
            throw "refused $f`: signature $($sig.Status), signer $($sig.SignerCertificate.Thumbprint)"
        }
    }
    try {
        # The new Config.ps1 first (verified before it runs): its file list says what else to fetch, so a file added
        # in a release arrives in the same run.
        Get-Verified 'Config.ps1'
        $files = & { . "$tmp\Config.ps1"; $DiraConfig.Files }
        foreach ($f in $files | Where-Object { $_ -ne 'Config.ps1' }) { Get-Verified $f }
        # Every file is verified before any is replaced, so a half-updated set can't happen.
        foreach ($f in $files) {
            if ((Get-FileHash "$tmp\$f").Hash -ne (Get-FileHash "$dir\$f" -ErrorAction SilentlyContinue).Hash) {
                Copy-Item "$tmp\$f" "$dir\$f" -Force
                "updated $f"
            }
        }
    } finally { Remove-Item $tmp -Recurse -Force }
}
function Get-OsInfo {
    $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $patch = Get-HotFix | Where-Object InstalledOn | Sort-Object InstalledOn -Descending | Select-Object -First 1
    [ordered]@{
        caption        = (Get-CimInstance Win32_OperatingSystem).Caption
        featureVersion = $cv.DisplayVersion
        build          = "$($cv.CurrentBuild).$($cv.UBR)"
        lastPatch      = $(if ($patch) { $patch.InstalledOn.ToString('yyyy-MM-dd') })
        lastPatchKb    = $(if ($patch) { $patch.HotFixID })
        rebootPending  = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
                         (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
    }
}

function Get-Hardware {
    $cs = Get-CimInstance Win32_ComputerSystem
    $bios = Get-CimInstance Win32_BIOS
    [ordered]@{ manufacturer = $cs.Manufacturer; model = $cs.Model; bios = $bios.SMBIOSBIOSVersion
                biosDate = $(if ($bios.ReleaseDate) { $bios.ReleaseDate.ToString('yyyy-MM-dd') }) }
}

# Third-party drivers only: Microsoft's own come with Windows Update.
function Get-Drivers {
    Get-CimInstance Win32_PnPSignedDriver | Where-Object { $_.DriverProviderName -and $_.DriverProviderName -ne 'Microsoft' } |
        Sort-Object DeviceName, DriverVersion -Unique | ForEach-Object {
            [ordered]@{ device = $_.DeviceName; provider = $_.DriverProviderName; version = $_.DriverVersion
                        date = $(if ($_.DriverDate) { $_.DriverDate.ToString('yyyy-MM-dd') }) } }
}

function Get-SecurityState {
    $dg = Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard -ErrorAction SilentlyContinue
    $ci = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Config' -ErrorAction SilentlyContinue
    [ordered]@{
        secureBoot                = $(try { Confirm-SecureBootUEFI } catch { $null })   # null: legacy BIOS
        memoryIntegrity           = $(if ($dg) { 2 -in $dg.SecurityServicesRunning })
        # Not set = Windows default (on since Windows 11 22H2).
        vulnerableDriverBlocklist = $(if ($null -ne $ci.VulnerableDriverBlocklistEnable) { $ci.VulnerableDriverBlocklistEnable -eq 1 } else { 'default' })
        bitlocker                 = @(Get-CimInstance -Namespace root\CIMV2\Security\MicrosoftVolumeEncryption -ClassName Win32_EncryptableVolume -ErrorAction SilentlyContinue |
            Where-Object DriveLetter | ForEach-Object { [ordered]@{ drive = $_.DriveLetter; protection = @('off', 'on', 'unknown')[$_.ProtectionStatus] } })
    }
}

function Update-WinGetModule {
    # Kept in Windows PowerShell's folder, where the user task (5.1) finds it too.
    # ponytail: old versions stay in the folder, Import-Module takes the newest. Prune if disk space ever matters.
    $mods = "$env:ProgramFiles\WindowsPowerShell\Modules"
    $latest = (Find-PSResource Microsoft.WinGet.Client -Repository PSGallery).Version
    if (-not (Test-Path "$mods\Microsoft.WinGet.Client\$latest")) {
        Save-PSResource Microsoft.WinGet.Client -Repository PSGallery -TrustRepository -Path $mods
        "installed Microsoft.WinGet.Client $latest"
    }
}

$selfUpdate = try { Update-Self | Out-Host; 'ok' } catch { "failed: $_" }
. "$PSScriptRoot\Inventory.ps1"
try { Update-WinGetModule | Out-Host } catch { Write-Warning "module update: $_" }
Import-Module Microsoft.WinGet.Client
# -Source winget everywhere: still lists every installed app, but only contacts the winget catalog. Without it the
# msstore source fails as SYSTEM, or where DNS filters block the Store ("An error occurred while connecting to the catalog").

$failures = @()
foreach ($p in Get-WinGetPackage -Source winget | Where-Object { $_.IsUpdateAvailable -and $_.Source -eq 'winget' -and $_.Id -notin $DiraConfig.SelfUpdating }) {
    try {
        $r = Update-WinGetPackage -Id $p.Id -Source winget -MatchOption Equals -Mode Silent
        if ($r.Status -ne 'Ok') { throw "$($r.Status) (installer exit $($r.InstallerErrorCode))" }
        "upgraded $($p.Name) $($p.InstalledVersion)"
    } catch {
        $failures += [ordered]@{ name = $p.Name; id = $p.Id; version = $p.InstalledVersion; error = "$_" }
    }
}

$choco = $null
if (Get-Command choco -ErrorAction SilentlyContinue) {
    choco upgrade all -y --no-progress | Out-Host
    if ($LASTEXITCODE -ne 0) { $failures += [ordered]@{ name = 'Chocolatey packages'; id = 'choco'; error = "choco exit $LASTEXITCODE, see $dir\machine.log" } }
    $choco = @(choco list --limit-output | ForEach-Object { $n, $v = $_ -split '\|'; [ordered]@{ name = $n; version = $v } })
}

$state = [ordered]@{
    time          = (Get-Date).ToString('o')
    scriptVersion = $DiraConfig.Version
    selfUpdate    = $selfUpdate
    os            = Get-OsInfo
    packages      = @(Get-WinGetPackage -Source winget | ForEach-Object {
        [ordered]@{ name = $_.Name; id = $_.Id; version = $_.InstalledVersion; source = $_.Source
                    available = $(if ($_.IsUpdateAvailable -and $_.Id -notin $DiraConfig.SelfUpdating) { $_.AvailableVersions[0] }) }
    })
    failures      = $failures
    choco         = $choco
    arp           = Get-Safely 'arp' { Get-ArpEntries 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall' }
    python        = Get-Safely 'python' {
        Get-PythonEnvs 'arcgis' (Get-SubFolders "$env:ProgramFiles\ArcGIS\Pro\bin\Python\envs")
        Get-PythonEnvs 'registered' (Get-RegisteredPythons 'HKLM:\SOFTWARE\Python', 'HKLM:\SOFTWARE\WOW6432Node\Python') }
    npm           = Get-Safely 'npm' { Get-NpmPackages "$env:ProgramFiles\nodejs\node_modules" }
    hardware      = (Get-Safely 'hardware' { Get-Hardware })[0]
    drivers       = Get-Safely 'drivers' { Get-Drivers }
    security      = (Get-Safely 'security' { Get-SecurityState })[0]
    inventoryErrors = $inventoryErrors
}
$state | ConvertTo-Json -Depth 8 | Set-Content "$dir\machine-state.json" -Encoding UTF8
Stop-Transcript | Out-Null

# SIG # Begin signature block
# MIIHSAYJKoZIhvcNAQcCoIIHOTCCBzUCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDEBlzZ7BYqA6TY
# YX+vh1kucAXAUpzuSAK5oCJWrhR606CCBCwwggQoMIICkKADAgECAhBUC+4nkdMq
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
# AQQBgjcCAQsxDjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCCdhJcozsTh
# P5AdpZTqEi/tGON5u5EpCt4QJ6A8YvKqvDANBgkqhkiG9w0BAQEFAASCAYCalpTq
# 1p34QorE3VLysxWxv2dlsRKvsMVIQXeqvSpDK7dIuuFZSB90nOwwKu9PjVhk8fmr
# XKD27hLs/aPMrc/Sj7xMw4bGjRy7Rvt4XLRyoB/hXGIm16zE9BL3ncQtxRmaES2x
# n742yUiHg4GoT37DaFlJJbxYUF5xs03ilcH5aipq3pbox4or/ZPowyMs7Ff0UqRi
# RYB2mTo5Kpi126FwIpZdXJUpoTjUbBNDL5evrg4ST7RHBodKjz6zqWmVbnQwHQXS
# iLscT5sEZr40gesW3BaLIEWiXbHm1IqY1obvzGvPpsJ8Ygk3MimpUUEjQ/yGJHWZ
# F3y0E4hLPbn7S7XwOHPBbFhHuNEpmVvrzwVoWMBf3cAts/MCvgPGqtAtMljJwkqd
# b8PUI4d5CMxRXnhj22vfkEIu2vnIu2NX+6yJ/sv1HFQmkSKINyn+pYFmdEdxbizv
# /n1JSCO0s8m65xdQoijBC3/Xsjzm7d66qDqvgGHNnKS7pCajvz3UJwEgUrg=
# SIG # End signature block
