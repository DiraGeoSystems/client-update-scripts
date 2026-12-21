# Task DiraUpdate-Machine, runs as SYSTEM in Windows PowerShell 5.1.
# 1. Self-update from the public release repo, only with a valid signature from a pinned signer.
# 2. winget upgrade of everything machine-wide (winget source only, never --include-unknown).
# 3. choco upgrade all, if choco is installed.
# 4. Write machine-state.json, which the user task puts into its report.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\Config.ps1"
$dir = $DiraConfig.InstallDir
Start-Transcript "$dir\machine.log" -Force | Out-Null   # last run only

function Update-Self {
    $trusted = @(Get-Content "$dir\trusted-signers.txt" | Where-Object { $_ })
    $tmp = Join-Path $env:TEMP "dira-update-$(Get-Random)"
    New-Item -ItemType Directory $tmp | Out-Null
    try {
        # ponytail: the file list comes from the running Config.ps1, so a file added in a release arrives one run later.
        foreach ($f in $DiraConfig.Files) {
            Invoke-WebRequest "$($DiraConfig.UpdateBaseUrl)/$f" -OutFile "$tmp\$f" -UseBasicParsing
            $sig = Get-AuthenticodeSignature "$tmp\$f"
            if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Thumbprint -notin $trusted) {
                throw "refused $f`: signature $($sig.Status), signer $($sig.SignerCertificate.Thumbprint)"
            }
        }
        # Every file is verified before any is replaced, so a half-updated set can't happen.
        foreach ($f in $DiraConfig.Files) {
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

$selfUpdate = try { Update-Self | Out-Host; 'ok' } catch { "failed: $_" }
try { Update-Module Microsoft.WinGet.Client -Force } catch { Write-Warning "Update-Module: $_" }
Import-Module Microsoft.WinGet.Client

$failures = @()
foreach ($p in Get-WinGetPackage | Where-Object { $_.IsUpdateAvailable -and $_.Source -eq 'winget' }) {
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
    packages      = @(Get-WinGetPackage | ForEach-Object {
        [ordered]@{ name = $_.Name; id = $_.Id; version = $_.InstalledVersion; source = $_.Source
                    available = $(if ($_.IsUpdateAvailable) { $_.AvailableVersions[0] }) }
    })
    failures      = $failures
    choco         = $choco
}
$state | ConvertTo-Json -Depth 5 | Set-Content "$dir\machine-state.json" -Encoding UTF8
Stop-Transcript | Out-Null

# SIG # Begin signature block
# MIIHSAYJKoZIhvcNAQcCoIIHOTCCBzUCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBmA2/Mcv592V7f
# i7Zb9Bqj+gz6jEeR88CixBnTLfF9WaCCBCwwggQoMIICkKADAgECAhBUC+4nkdMq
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
# AQQBgjcCAQsxDjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBH70XrPJh/
# Bxdmx2O5M+nWq3AwHKVcCBZ9sObSU4FMIzANBgkqhkiG9w0BAQEFAASCAYAuPOKT
# JSCe+Fwcl+mlvHjgueQt3Q8y57Xdzd2v4fsL+b8X4w5ccv+q+u+tA9Clf0LgHUy9
# 7UbFLJnC7TFhvjUJtkh6O53AsPGmISX/ddlFozJKoADq1ljUy+GKu6Gn+qmXC63o
# yVxpQz9mbWU3WSXXdGrd8chbpmvW9Vh8ZncjT6fxuphllf9sbYPiNjIcfQDqY09F
# XVasti4D5tBRc4ZG8rrAvisIJCIWR4rUwnyblCX20xFOee4t3RLbUDIdxi0gEGmW
# LCDA9+65N1eYIoUL3N+5fZqx/ykIN8G8ixhMQyTnCBJ/gN4L8yy1XvtSEdnQd+Lu
# CwsmDgWAmYnFS7hqQX7NanTj1KJVq76gBzlNM244ZuMGVoVsqKGIUvymygC/IiNC
# aa8lnA0+jT11ax4se8X+xLMOULHL35Nqf5RL5nzYp+2f/a6LH7Bq57Sxk8ixg3mr
# oC9zLmlnGElr1ggciIohE12pYtH19wvqnbCyES+qY0azjRRsBScC8ln0Oyo=
# SIG # End signature block
