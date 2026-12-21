# Task DiraUpdate-User, runs in every logged-on user's session in Windows PowerShell 5.1 (needed for toasts with buttons).
# 1. winget upgrade of this user's own apps (the ones the SYSTEM task can't see), scoop update if scoop is installed.
# 2. Report = machine-state.json + this user's apps, CMS-encrypted, sent through SMTP2GO.
# 3. Toast listing only what the user can act on: failed upgrades and apps whose version winget can't read.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\Config.ps1"
$dir = $DiraConfig.InstallDir
$local = "$env:LOCALAPPDATA\DiraInventory"
New-Item -ItemType Directory $local -Force | Out-Null
$stamp = "$local\last-run.txt"
$machineFile = "$dir\machine-state.json"

# Runs weekly and at logon. Skip unless the last run is 6+ days old or the SYSTEM task ran since, so every machine run
# is followed by one report.
if ((Test-Path $stamp) -and ((Get-Date) - (Get-Item $stamp).LastWriteTime).TotalDays -lt 6 -and
    -not ((Test-Path $machineFile) -and (Get-Item $machineFile).LastWriteTime -gt (Get-Item $stamp).LastWriteTime)) { return }

Start-Transcript "$local\user.log" -Force | Out-Null
Import-Module Microsoft.WinGet.Client

# -Encoding UTF8: PowerShell 7 writes it without BOM, which 5.1 would otherwise read as ANSI.
$machine = if (Test-Path $machineFile) { Get-Content $machineFile -Raw -Encoding UTF8 | ConvertFrom-Json }
$machineIds = @($machine.packages | ForEach-Object { $_.id })
$machineNames = @($machine.packages | ForEach-Object { $_.name })
$failures = @()

# Machine apps are matched by ID and by name: SYSTEM sometimes lists a machine-wide app only by its raw uninstall ID
# (ARP\Machine\...) where the user's winget links it to a package (seen with Duplicati). Upgrading it here would ask
# for admin rights.
$all = @(Get-WinGetPackage -Source winget)
function Get-MyPackages { $all | Where-Object { $_.Id -notin $machineIds -and $_.Name -notin $machineNames } }

# Without machine-state.json we can't tell machine apps from user apps, and upgrading a machine app here would ask
# for admin rights. So only report until the SYSTEM task has run once.
if ($machine) {
    # Machine-wide apps SYSTEM didn't recognize: nobody upgrades them, so report them instead of dropping them.
    foreach ($p in $all | Where-Object { $_.IsUpdateAvailable -and $_.Source -eq 'winget' -and $_.Id -notin $machineIds -and $_.Name -in $machineNames }) {
        $failures += [ordered]@{ name = $p.Name; id = $p.Id; version = $p.InstalledVersion
                                 error = 'machine-wide app the SYSTEM task did not recognize: update by hand' }
    }
    foreach ($p in Get-MyPackages | Where-Object { $_.IsUpdateAvailable -and $_.Source -eq 'winget' }) {
        try {
            # -Scope User: per-user installers only. An app whose installer needs admin rights is not attempted
            # (that would pop up UAC prompts in the background) and ends up in the toast instead.
            $r = Update-WinGetPackage -Id $p.Id -Source winget -MatchOption Equals -Mode Silent -Scope User
            if ($r.Status -ne 'Ok') { throw "$($r.Status) (installer exit $($r.InstallerErrorCode))" }
            "upgraded $($p.Name) $($p.InstalledVersion)"
        } catch {
            $failures += [ordered]@{ name = $p.Name; id = $p.Id; version = $p.InstalledVersion; error = "$_" }
        }
    }
}

$scoop = $null
if (Get-Command scoop -ErrorAction SilentlyContinue) {
    try {
        scoop update *>&1 | Out-Host
        scoop update * *>&1 | Out-Host
        $scoop = @((scoop export | Out-String | ConvertFrom-Json).apps | ForEach-Object {
            [ordered]@{ name = $_.Name; version = $_.Version; source = $_.Source } })
    } catch { $failures += [ordered]@{ name = 'Scoop apps'; id = 'scoop'; error = "$_" } }
}

$all = @(Get-WinGetPackage -Source winget)   # again, so the report shows versions after the upgrades
$mine = @(Get-MyPackages)
$report = [ordered]@{
    schema        = 1
    host          = $env:COMPUTERNAME
    userName      = $env:USERNAME
    scriptVersion = $DiraConfig.Version
    sent          = (Get-Date).ToString('o')
    machine       = $machine
    userPart      = [ordered]@{
        packages = @($mine | ForEach-Object {
            [ordered]@{ name = $_.Name; id = $_.Id; version = $_.InstalledVersion; source = $_.Source
                        available = $(if ($_.IsUpdateAvailable) { $_.AvailableVersions[0] }) } })
        failures = $failures
        scoop    = $scoop
    }
}

$cms = Protect-CmsMessage -To "$dir\inventory.cer" -Content ($report | ConvertTo-Json -Depth 8 -Compress)
# Subject and file name carry no host or user name: SMTP2GO only sees ciphertext and the sender.
$mail = @{
    sender      = $DiraConfig.Sender
    to          = @($DiraConfig.Recipient)
    subject     = 'Dira inventory report'
    text_body   = 'Encrypted inventory report attached.'
    attachments = @(@{ filename = 'report.cms'; mimetype = 'application/octet-stream'
                       fileblob = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($cms)) })
}
$r = Invoke-RestMethod 'https://api.smtp2go.com/v3/email/send' -Method Post -ContentType 'application/json' `
    -Headers @{ 'X-Smtp2go-Api-Key' = (Get-Content "$dir\smtp2go.key" -Raw).Trim() } -Body ($mail | ConvertTo-Json -Depth 4)
if ($r.data.failed -ne 0) { throw "SMTP2GO send failed: $($r.data.failures -join '; ')" }
Set-Content $stamp (Get-Date).ToString('o')

# Toast: failed upgrades (machine and user) and winget apps with unknown version. Everything else stays in the report.
$failed = @(@($machine.failures) + $failures | Where-Object { $_ } | ForEach-Object { $_.name })
$unknown = @(@($machine.packages) + @($report.userPart.packages) |
    Where-Object { $_ -and $_.source -eq 'winget' -and $_.version -eq 'Unknown' } | ForEach-Object { $_.name })

function Format-Names($names) {
    $shown = ($names | Select-Object -First 5) -join ', '
    if ($names.Count -gt 5) { "$shown and $($names.Count - 5) more" } else { $shown }
}

$lines = @()
if ($failed) { $lines += "Could not be updated automatically: $(Format-Names $failed). Close them and click Update now." }
if ($unknown) { $lines += "Please check for updates by hand: $(Format-Names $unknown)." }
if ($lines) {
    [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
    [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
    $texts = ($lines | ForEach-Object { "<text>$([Security.SecurityElement]::Escape($_))</text>" }) -join ''
    $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
    $xml.LoadXml("<toast duration=`"long`"><visual><binding template=`"ToastGeneric`"><text>Some apps need attention</text>$texts</binding></visual>" +
        "<actions><action content=`"Update now`" activationType=`"protocol`" arguments=`"dira-update:`"/></actions></toast>")
    $appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show([Windows.UI.Notifications.ToastNotification]::new($xml))
}
Stop-Transcript | Out-Null

# SIG # Begin signature block
# MIIHSAYJKoZIhvcNAQcCoIIHOTCCBzUCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAnwl3uaxtXVzk/
# 5K9K4BcXDxa0wS+llut13Y+rGfS19qCCBCwwggQoMIICkKADAgECAhBUC+4nkdMq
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
# AQQBgjcCAQsxDjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCAF0WKakgEx
# 1Ad0MayFVSOESdgivs0+xGWU1S6L16VRUTANBgkqhkiG9w0BAQEFAASCAYAjD1/7
# dGSoWYx5YyiYZ6oFFLF5MleEUUR0Et2I8E/GjlYXMN6fXAmkJyXMtfVpSjQ+SDuH
# bXYl70j5SIZFRm09zxQAgYmsQ+FRUk7f/UeZ8bKPshg00EDNgxxkJPCX0T6NG/5H
# dzJSQLahxfL6J9l29w4Y+Q9kTyII18+lFBxrNtuMOYIBMWIoTPAaQ11k9lFWBNT8
# VypMZeRS4SICJ4qFL7Eu+wHHmDJsCU1Q294g7VcD5GBkfMtkkTMnaOCs4sBQFjOV
# DSPoMEpPITSm+ku99HHJvg4+dxhxEhKSrzzMbChMgDA1zmna2Gpf5+1S1qvggWR5
# 5RNjgTXAqeMH/0wxg6zdjlTMmMST5DjBAsmeRXMZ7rGNzq0quiiG+MDk0T4v9V+5
# vX2zIZLKrnwYlfsVCzAC9s9ChUkTH8J10t6hoFQzryscPj5UdoSlijp+Fz2Obp9P
# hYnNrfjatzW/JAPlv15LnUqtWu9AX0CrSxmGus/udYmGUxAFHlWVRGlM+KU=
# SIG # End signature block
