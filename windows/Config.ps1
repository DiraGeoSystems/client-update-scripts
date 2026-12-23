# Settings shared by the client scripts. Signed and self-updated with them, so changing a value here reaches all clients
# with the next release. Pinned signer fingerprints are NOT here on purpose: they are written once by Install-Client.ps1.
$DiraConfig = @{
    Version       = '0.2.5'
    Recipient     = 'it-inventory@dirageosystems.ch'
    Sender        = 'Dira Inventory <inventory@dirageo.com>'
    UpdateBaseUrl = 'https://raw.githubusercontent.com/DiraGeoSystems/client-update-scripts/main/windows'
    Files         = @('Config.ps1', 'Inventory.ps1', 'Update-Machine.ps1', 'Update-User.ps1')
    InstallDir    = 'C:\ProgramData\DiraInventory'
    MachineTask   = '\Dira\DiraUpdate-Machine'
    # Fingerprint of certs\inventory.cer: Install-Client.ps1 refuses a different one (this file is signed, the .cer not).
    InventoryCert = '2B260BE84055214852B1721EEB44DC51856649BC'
    # Apps that update themselves. winget's "update available" is wrong for them (the uninstall entry keeps the install
    # version, or winget mixes up the MSIX with its exe package), so they are not upgraded and not reported as outdated.
    SelfUpdating  = @('Anthropic.Claude', 'CondaForge.Miniforge3', 'Anaconda.Miniconda3', 'Anaconda.Anaconda3')
}

# SIG # Begin signature block
# MIIHSAYJKoZIhvcNAQcCoIIHOTCCBzUCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCbe6oTreqGuGE7
# GKUUq27+NUZ1wwhjIxT1P/fufgtA96CCBCwwggQoMIICkKADAgECAhBUC+4nkdMq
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
# AQQBgjcCAQsxDjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCD4IXUzQq0m
# oDSzmIXIAcLjzlcZA8ek1IMadWVm2zgzQTANBgkqhkiG9w0BAQEFAASCAYAo5FiT
# seQcrB8efqygvGfIB2dqWUsPPGD6nEdi2mXGNSwwDoEUNHUE95nYLv4uI5UP37wW
# w7JzTM6A0FHDjQe6CdtP2Cxauq8TCs5nJ7z6uKpEzFVj8UDvEFwJdkAlIAstCObZ
# mQw/FcORVYlePI+G0t9gnpGxdlxJhjntFsW8SYoYI++u1UxgNlfUU5emg2sV8Nyf
# KGAkae0BIIsNeERZxD9ftqzuXfewwQZ2gaBNSqKcDOHywVYsMf+erp4zzNZvA0up
# eSjsp9G3q7u9MbU2L1sMmpR/eJN6E0ezRLHAPdinwIkLbNffC0UvQ1HwA+97B+UA
# 48jrJIuXDc1Nkh2A16xZoX1PqBwmQa690dkZNyqpuRRzP1uUTxstTcN84Ga3ZNtu
# GodqQ7XSNdXBy+nztxV9Xxt3eB5Z0LfjD1PH8a6DCbU3AmFRNm+L74HBjYEiTZpB
# r0Y1W96xVunmnpb9boMFlE/apwhhYcYMMTM2SaoAc0XlBOW9N5JdQ5Kvjvs=
# SIG # End signature block
