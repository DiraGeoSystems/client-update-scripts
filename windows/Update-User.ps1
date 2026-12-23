# Task DiraUpdate-User, runs in every logged-on user's session in Windows PowerShell 5.1.
# 1. winget upgrade of this user's own apps (the ones the SYSTEM task can't see), scoop update if scoop is installed,
#    uv tools, pipx apps and the user's conda base.
# 2. Report = machine-state.json + this user's apps, Python/npm packages and browser/editor extensions (Inventory.ps1),
#    CMS-encrypted, sent through SMTP2GO.
# 3. Window (on top until closed) listing only what the user can act on: failed upgrades and apps whose version winget
#    can't read.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\Config.ps1"
. "$PSScriptRoot\Inventory.ps1"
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
function Test-Upgradable($p) { $p.IsUpdateAvailable -and $p.Source -eq 'winget' -and $p.Id -notin $DiraConfig.SelfUpdating }

# Without machine-state.json we can't tell machine apps from user apps, and upgrading a machine app here would ask
# for admin rights. So only report until the SYSTEM task has run once.
if ($machine) {
    # Machine-wide apps SYSTEM didn't recognize: nobody upgrades them, so report them instead of dropping them.
    foreach ($p in $all | Where-Object { (Test-Upgradable $_) -and $_.Id -notin $machineIds -and $_.Name -in $machineNames }) {
        $failures += [ordered]@{ name = $p.Name; id = $p.Id; version = $p.InstalledVersion
                                 error = 'machine-wide app the SYSTEM task did not recognize: update by hand' }
    }
    foreach ($p in Get-MyPackages | Where-Object { Test-Upgradable $_ }) {
        try {
            # -Scope User: per-user installers only. An app whose installer needs admin rights is not attempted
            # (that would pop up UAC prompts in the background) and ends up in the window instead.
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

# Python tools of this user: uv tools, pipx apps and the conda base of a Miniforge/Miniconda/Anaconda in the profile.
# Named conda envs and ArcGIS Pro's envs are never touched: projects and ArcGIS pin their versions.
function Invoke-Upgrade($Name, $Exe, [string[]]$Arguments) {
    # Continue: in 5.1 a native tool's stderr (progress output) would otherwise throw under Stop.
    $ErrorActionPreference = 'Continue'
    $out = @(& $Exe @Arguments 2>&1 | ForEach-Object {
        if ($_ -is [Management.Automation.ErrorRecord]) { $_.Exception.Message } else { "$_" } } | Where-Object { $_ })
    $out | Out-Host
    if ($LASTEXITCODE -ne 0) {
        $script:failures += [ordered]@{ name = $Name; id = $Name; error = "exit $LASTEXITCODE`: $($out | Select-Object -Last 1)" }
    }
}
if (Get-Command uv -ErrorAction SilentlyContinue) { Invoke-Upgrade 'uv tools' uv 'tool', 'upgrade', '--all' }
if (Get-Command pipx -ErrorAction SilentlyContinue) { Invoke-Upgrade 'pipx apps' pipx 'upgrade-all' }
foreach ($c in 'miniforge3', 'miniconda3', 'anaconda3' | ForEach-Object { "$env:USERPROFILE\$_\Scripts\conda.exe" } | Where-Object { Test-Path $_ }) {
    Invoke-Upgrade "conda base ($(Split-Path (Split-Path $c) -Leaf))" $c 'update', '-n', 'base', '--all', '-y', '-q'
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
                        available = $(if (Test-Upgradable $_) { $_.AvailableVersions[0] }) } })
        failures = $failures
        scoop    = $scoop
        arp      = Get-Safely 'arp' { Get-ArpEntries 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall' }
        python   = Get-Safely 'python' {
            $arcgis = "$env:LOCALAPPDATA\ESRI\conda\envs", "$env:LOCALAPPDATA\Programs\ArcGIS\Pro\bin\Python\envs"
            Get-PythonEnvs 'arcgis' (Get-SubFolders $arcgis)
            Get-PythonEnvs 'registered' (@(Get-RegisteredPythons 'HKCU:\SOFTWARE\Python') +
                @('miniforge3', 'miniconda3', 'anaconda3' | ForEach-Object { "$env:USERPROFILE\$_" }))
            $pipx = @("$env:PIPX_HOME\venvs", "$env:USERPROFILE\pipx\venvs", "$env:LOCALAPPDATA\pipx\pipx\venvs")
            if (Get-Command pipx -ErrorAction SilentlyContinue) { $pipx += pipx environment --value PIPX_LOCAL_VENVS 2>$null }
            Get-PythonEnvs 'pipx' (Get-SubFolders ($pipx | Where-Object { $_ -and $_ -ne '\venvs' }))
            $uv = @("$env:APPDATA\uv\tools")
            if (Get-Command uv -ErrorAction SilentlyContinue) { $uv += uv tool dir 2>$null }
            Get-PythonEnvs 'uv' (Get-SubFolders $uv) }
        npm      = Get-Safely 'npm' {
            $nm = @("$env:APPDATA\npm\node_modules")
            if (Get-Command npm -ErrorAction SilentlyContinue) { $nm += Join-Path (npm prefix -g 2>$null | Select-Object -First 1) 'node_modules' }
            Get-NpmPackages $nm }
        extensions = Get-Safely 'extensions' { Get-BrowserExtensions; Get-EditorExtensions }
        inventoryErrors = $inventoryErrors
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

# Window: failed upgrades (machine and user) and winget apps with unknown version. Everything else stays in the report.
$failed = @(@($machine.failures) + $failures | Where-Object { $_ } | ForEach-Object { $_.name })
$unknown = @(@($machine.packages) + @($report.userPart.packages) |
    Where-Object { $_ -and $_.source -eq 'winget' -and $_.version -eq 'Unknown' } | ForEach-Object { $_.name })

function Format-Names($names) {
    $shown = ($names | Select-Object -First 10) -join ', '
    if ($names.Count -gt 10) { "$shown and $($names.Count - 10) more" } else { $shown }
}

$lines = @()
if ($failed) { $lines += "These programs could not be updated automatically: $(Format-Names $failed).`r`nClose them and click Update now." }
if ($unknown) { $lines += "Please check these programs for updates by hand (Help > Check for updates), or ask IT: $(Format-Names $unknown)." }
if ($lines) {
    # A window that stays on top until closed: toasts end up unseen in the notification center.
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    [Windows.Forms.Application]::EnableVisualStyles()
    $form = New-Object Windows.Forms.Form -Property @{
        Text = 'Dira updates: some programs need attention'; TopMost = $true; StartPosition = 'CenterScreen'
        FormBorderStyle = 'FixedDialog'; MaximizeBox = $false; MinimizeBox = $false; ShowInTaskbar = $true
        AutoSize = $true; AutoSizeMode = 'GrowAndShrink'; Font = New-Object Drawing.Font('Segoe UI', 10) }
    $panel = New-Object Windows.Forms.FlowLayoutPanel -Property @{
        FlowDirection = 'TopDown'; AutoSize = $true; Padding = New-Object Windows.Forms.Padding(16) }
    $panel.Controls.Add((New-Object Windows.Forms.Label -Property @{
        AutoSize = $true; MaximumSize = New-Object Drawing.Size(520, 0); Text = $lines -join "`r`n`r`n" }))
    $buttons = New-Object Windows.Forms.FlowLayoutPanel -Property @{
        FlowDirection = 'RightToLeft'; AutoSize = $true; Margin = New-Object Windows.Forms.Padding(0, 16, 0, 0) }
    $ok = New-Object Windows.Forms.Button -Property @{ Text = 'Understood'; AutoSize = $true; DialogResult = 'OK' }
    $now = New-Object Windows.Forms.Button -Property @{ Text = 'Update now'; AutoSize = $true; DialogResult = 'Yes' }
    $buttons.Controls.AddRange(@($ok, $now))
    $panel.Controls.Add($buttons)
    $form.Controls.Add($panel)
    $form.AcceptButton = $ok
    # Users may start the machine task (Install-Client.ps1 grants it). It retries the machine-wide upgrades.
    if ($form.ShowDialog() -eq 'Yes') { schtasks.exe /run /tn $DiraConfig.MachineTask | Out-Host }
}
Stop-Transcript | Out-Null

# SIG # Begin signature block
# MIIHSAYJKoZIhvcNAQcCoIIHOTCCBzUCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBEo3fXzL6R7wbz
# LfPIWhIG5ovfB5ip/57m7mhzxWp5wqCCBCwwggQoMIICkKADAgECAhBUC+4nkdMq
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
# AQQBgjcCAQsxDjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCCltQ+iCXLF
# AGmEpB/mhcUWeoeW6aftAw1MEkTZ47AjBjANBgkqhkiG9w0BAQEFAASCAYAgJv0O
# UxRv3bNq7xDjWJAysbpb1zYm8IXk2NFIDJ6qMklFAnbdLFAaFLl/97/qgNEGNXrA
# YWp8Cm5DLLq1SlhnKJbaJuinF4+JfUQpQ7Q++zTFCsUktyvJNsxH18FHArzKb8vn
# xWC1yLvSTUE7sznKqdyW4qW+Db88hS0SUAqMM4V7N31wZcEko8w0HXzPM18hBnrp
# 97I/FAHOjPWduQcdycrFgWItI+ZQn9wGo8q9PtXkstWVfrPwFA6LpiaR+icpkjLV
# 3sXdC9bkktgWiYtwETvqiAPntwzefND/SBfhP+yNF+/AR6cDktnP3gwDadc6DE0x
# uUuxWHuLiG+5zmUetpXut0CW3sxOF7OHXv51kvZ7RwDQe4pNKzO1ecMsXL5eAKBh
# kIrjA532KxxUOxpcDvRK3NaFWEYbHjBhdHm944vBnQIk6ipUDTBCbJBtSNcmujf2
# G1/O0r5uBbF18wwi9hfsnfE1AFzHjRM4+tZRx4HgHZxFZBaAm2fQ8frNA0Y=
# SIG # End signature block
