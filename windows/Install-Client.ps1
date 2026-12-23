#Requires -RunAsAdministrator
#Requires -PSEdition Desktop
<#
.SYNOPSIS
    Installs (or with -Uninstall removes) the Dira update and inventory tasks on this Windows client.
.DESCRIPTION
    Run from a checkout of the signed release repo (client-update-scripts), in an elevated Windows PowerShell 5.1:
        $env:SMTP2GO_ADMIN_KEY = '<from the password manager>'
        powershell -ExecutionPolicy Bypass -File .\windows\Install-Client.ps1 -ExpectedSigners '<main>,<backup>'
    The admin key is used only to create this client's own key (inv-<hostname>, /email/send only). It is never stored.
    Colleagues instead get a key made in advance (New-ColleagueInstructions.ps1) and pass it with -ClientKey.
    -ExpectedSigners: fingerprints of the two signing certificates, from a channel other than the download (the
    instruction file). The download's certificates and scripts are only trusted if they match. On a computer that
    already has the client, the fingerprints pinned there are used. Safe to re-run: an existing client key is kept.
#>
param([switch]$Uninstall, [string]$ClientKey, [string]$ExpectedSigners)
$ErrorActionPreference = 'Stop'
$pinned = 'C:\ProgramData\DiraInventory\trusted-signers.txt'   # = $DiraConfig.InstallDir, not loaded yet
$pin = @($(if ($ExpectedSigners) { $ExpectedSigners -split '[,\s]+' } elseif (Test-Path $pinned) { Get-Content $pinned }) |
    Where-Object { $_ } | ForEach-Object { $_.ToUpper() })
if ($pin.Count -ne 2) { throw 'Pass -ExpectedSigners with the two signer fingerprints from the instruction file.' }
# Before the signing certificates are imported, Windows reports their signatures as UnknownError (untrusted root):
# accept that only together with a pinned signer. A changed file shows HashMismatch. (StatusMessage is localized,
# so it is not checked.)
function Test-PinnedSignature($file) {
    $sig = Get-AuthenticodeSignature $file
    $sig.Status -in 'Valid', 'UnknownError' -and $sig.SignerCertificate.Thumbprint -in $pin
}
# Config.ps1 is code: check it before running it.
if (-not (Test-PinnedSignature "$PSScriptRoot\Config.ps1")) { throw 'Config.ps1 is not signed by a pinned signer. Stop and tell IT.' }
. "$PSScriptRoot\Config.ps1"
$dir = $DiraConfig.InstallDir
$certs = Join-Path $PSScriptRoot '..\certs'
$taskPath = (Split-Path $DiraConfig.MachineTask) + '\'
$protocolKey = 'HKLM:\SOFTWARE\Classes\dira-update'

function Invoke-Smtp2go($path, $body) {
    if (-not $env:SMTP2GO_ADMIN_KEY) { throw 'Set $env:SMTP2GO_ADMIN_KEY (password manager) first.' }
    Invoke-RestMethod "https://api.smtp2go.com/v3/$path" -Method Post -ContentType 'application/json' `
        -Headers @{ 'X-Smtp2go-Api-Key' = $env:SMTP2GO_ADMIN_KEY } -Body ($body | ConvertTo-Json)
}

if ($Uninstall) {
    if (Test-Path "$dir\smtp2go.key") {
        Invoke-Smtp2go 'api_keys/remove' @{ id = (Get-Content "$dir\smtp2go.key" -Raw).Trim() } | Out-Null
        "revoked SMTP2GO key inv-$env:COMPUTERNAME"
    }
    Get-ScheduledTask -TaskPath $taskPath -ErrorAction SilentlyContinue | Unregister-ScheduledTask -Confirm:$false
    Remove-Item $protocolKey -Recurse -ErrorAction SilentlyContinue
    foreach ($t in Get-Content "$dir\trusted-signers.txt" -ErrorAction SilentlyContinue) {
        Remove-Item "Cert:\LocalMachine\Root\$t", "Cert:\LocalMachine\TrustedPublisher\$t" -ErrorAction SilentlyContinue
    }
    Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
    'uninstalled'
    return
}

# Install folder: admins and SYSTEM write, users read. Without this, ProgramData's default ACL lets users create
# files, and the SYSTEM task would run code they planted. SIDs, because group names are localized.
New-Item -ItemType Directory $dir -Force | Out-Null
icacls $dir /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-32-545:(OI)(CI)RX' | Out-Null
if ($LASTEXITCODE -ne 0) { throw "icacls failed ($LASTEXITCODE)" }

# Trust the signing certificates (main and offline backup) and pin their fingerprints. Their only EKU is code
# signing, so the Root entry can't be used for TLS or anything else.
function Get-Thumbprint($file) { (New-Object Security.Cryptography.X509Certificates.X509Certificate2 (Resolve-Path $file).Path).Thumbprint }
$signerFiles = "$certs\signing-main.cer", "$certs\signing-backup.cer"
# The downloaded certificates must be exactly the expected ones, before anything is imported.
if (Compare-Object @($signerFiles | ForEach-Object { Get-Thumbprint $_ }) $pin) {
    throw 'The signing certificates in the download are not the expected ones. Stop and tell IT.'
}
if ((Get-Thumbprint "$certs\inventory.cer") -ne $DiraConfig.InventoryCert) {
    throw 'inventory.cer in the download is not the expected one. Stop and tell IT.'
}
foreach ($file in $signerFiles) {
    foreach ($store in 'Root', 'TrustedPublisher') { Import-Certificate -FilePath (Resolve-Path $file).Path -CertStoreLocation "Cert:\LocalMachine\$store" | Out-Null }
}
$pin | Set-Content "$dir\trusted-signers.txt"

foreach ($f in $DiraConfig.Files) {
    if (-not (Test-PinnedSignature "$PSScriptRoot\$f")) {
        throw "$f is not signed by a pinned signer. Install from the release repo, not from it-ops."
    }
    Copy-Item "$PSScriptRoot\$f" $dir -Force
}
Copy-Item "$certs\inventory.cer" $dir -Force

# The machine task needs PowerShell 7: Microsoft.WinGet.Client refuses to run as SYSTEM in Windows PowerShell.
$pwsh = "$env:ProgramFiles\PowerShell\7\pwsh.exe"
if (-not (Test-Path $pwsh)) {
    winget install --id Microsoft.PowerShell -e --scope machine --silent --disable-interactivity `
        --accept-package-agreements --accept-source-agreements
    if (-not (Test-Path $pwsh)) { throw "PowerShell 7 install failed (winget exit $LASTEXITCODE)" }
}
# Module into Windows PowerShell's AllUsers folder, which both editions read. Save-PSResource (bundled with
# PowerShell 7) needs no NuGet bootstrap from go.microsoft.com, unlike Install-Module in Windows PowerShell.
if (-not (Test-Path "$env:ProgramFiles\WindowsPowerShell\Modules\Microsoft.WinGet.Client")) {
    & $pwsh -NoProfile -Command "Save-PSResource Microsoft.WinGet.Client -Repository PSGallery -TrustRepository -Path '$env:ProgramFiles\WindowsPowerShell\Modules'"
    if ($LASTEXITCODE) { throw 'Save-PSResource Microsoft.WinGet.Client failed' }
}

if (Test-Path "$dir\smtp2go.key") {
    # keep the existing key
} elseif ($ClientKey) {
    if ($ClientKey -notmatch '^api-[0-9A-Fa-f]{32}$') { throw "-ClientKey doesn't look like an SMTP2GO key (api-...)." }
    Set-Content "$dir\smtp2go.key" $ClientKey -NoNewline
    'stored the given client key'
} elseif (-not $env:SMTP2GO_ADMIN_KEY) {
    Write-Warning 'No -ClientKey or $env:SMTP2GO_ADMIN_KEY: installing without a mail key, reports will not be sent. Re-run with a key to add it.'
} else {
    $r = Invoke-Smtp2go 'api_keys/add' @{ description = "inv-$env:COMPUTERNAME"; endpoints = @('/email/send')
        custom_ratelimit = $true; custom_ratelimit_value = 10; custom_ratelimit_period = '1 day' }
    $key = @($r.data)[0].api_key
    if (-not $key) { throw "SMTP2GO did not return a key: $($r | ConvertTo-Json -Depth 4)" }
    Set-Content "$dir\smtp2go.key" $key -NoNewline
    "created SMTP2GO key inv-$env:COMPUTERNAME"
}

$ps = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
$psArgs = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File'
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -RunOnlyIfNetworkAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 2)

Register-ScheduledTask -TaskPath $taskPath -TaskName (Split-Path $DiraConfig.MachineTask -Leaf) -Force -Settings $settings `
    -Action (New-ScheduledTaskAction $pwsh "$psArgs `"$dir\Update-Machine.ps1`"") `
    -Trigger (New-ScheduledTaskTrigger -Weekly -DaysOfWeek Thursday -At '12:15') `
    -Principal (New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest) | Out-Null

# Principal = the Users group: runs in every logged-on user's session, also for users who sign in later.
# conhost --headless keeps a console window from flashing up.
$logon = New-ScheduledTaskTrigger -AtLogOn
$logon.Delay = 'PT5M'
Register-ScheduledTask -TaskPath $taskPath -TaskName 'DiraUpdate-User' -Force -Settings $settings `
    -Action (New-ScheduledTaskAction "$env:WINDIR\System32\conhost.exe" "--headless $ps $psArgs `"$dir\Update-User.ps1`"") `
    -Trigger @((New-ScheduledTaskTrigger -Weekly -DaysOfWeek Thursday -At '12:45'), $logon) `
    -Principal (New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-545' -RunLevel Limited) | Out-Null

# Let users start the machine task (the "Update now" button in the window): read + execute for BUILTIN\Users on that task only.
$svc = New-Object -ComObject Schedule.Service
$svc.Connect()
$task = $svc.GetFolder($taskPath.TrimEnd('\')).GetTask((Split-Path $DiraConfig.MachineTask -Leaf))
$sd = $task.GetSecurityDescriptor(4)   # DACL only
if ($sd -notmatch '\(A;;GRGX;;;BU\)') { $task.SetSecurityDescriptor($sd + '(A;;GRGX;;;BU)', 0) }

# Remove the dira-update: link of versions up to 0.1.6 (the toast button). The window starts the task directly.
Remove-Item $protocolKey -Recurse -ErrorAction SilentlyContinue

Start-ScheduledTask -TaskPath $taskPath -TaskName (Split-Path $DiraConfig.MachineTask -Leaf)
"installed $($DiraConfig.Version), first machine run started (log: $dir\machine.log)"

# SIG # Begin signature block
# MIIHSAYJKoZIhvcNAQcCoIIHOTCCBzUCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCQH31iozAtYOVa
# w1YoE4506kXV+FEH9eSqkzLx99pyz6CCBCwwggQoMIICkKADAgECAhBUC+4nkdMq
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
# AQQBgjcCAQsxDjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCA6Esq/h+4X
# 6ZN9pOlORIDXrzlNySDZT1FKBTegjuXwvTANBgkqhkiG9w0BAQEFAASCAYC1wFDo
# W+sD+YR7aYABSxjJoIB2LjyWOCc5eDxXUXuo1GNKx1ca2bnXVzeaItnlFCwkrCdy
# jTD0YdGOfXrh4ELA5AcCUWMHRy6vYD0gdVh/wkMjzeJ9PIaclF/Han/vCn6ytUKr
# Qhbzr+n2+RNBYXjZkYbUUHYZxDLmqrc/cCQLsH5C309N2/9r9KiRg+bxxs3co6Qu
# id3IRxT1MvK0dSybcD2wkUx2UB9p9TMxlq9p6Cd32HhTxl0kR58/BEkQj77eRTb/
# aDbLtgFpZM6qjrx5i190SWr/oBFDwuhF5NX8q7rG2Dzt4M6W4gF24vVsR0f6E33z
# 6ZRj0VEHl348vIjOkITvKFvsWrF+r2kehlKyS3mVWrzfvd/BvWLJ6qSC4jPnIOy8
# IgVrdDtDCcdecrLbuAMXqQXl3B6d3v9E5cK2KbJVEOLxXljWnFnI+pFhUBtfFxW2
# Tn2tRdRgHz5uxz4yB75H0WQj8+YXy7P7AG/tAijN+zAs8zSbariRPzeBwE0=
# SIG # End signature block
