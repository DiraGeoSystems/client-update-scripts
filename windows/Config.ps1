# Settings shared by the client scripts. Signed and self-updated with them, so changing a value here reaches all clients
# with the next release. Pinned signer fingerprints are NOT here on purpose: they are written once by Install-Client.ps1.
$DiraConfig = @{
    Version       = '0.2.1'
    Recipient     = 'it-inventory@dirageosystems.ch'
    Sender        = 'Dira Inventory <inventory@dirageo.com>'
    UpdateBaseUrl = 'https://raw.githubusercontent.com/DiraGeoSystems/client-update-scripts/main/windows'
    Files         = @('Config.ps1', 'Inventory.ps1', 'Update-Machine.ps1', 'Update-User.ps1')
    InstallDir    = 'C:\ProgramData\DiraInventory'
    MachineTask   = '\Dira\DiraUpdate-Machine'
}

# SIG # Begin signature block
# MIIHSAYJKoZIhvcNAQcCoIIHOTCCBzUCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBUcQQQXQlR67YP
# fxbF9y24HnruEF3NlzwnUARGCVIEsKCCBCwwggQoMIICkKADAgECAhBUC+4nkdMq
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
# AQQBgjcCAQsxDjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCAUL8vBjbxP
# G5v+8pOm3KxmIIceJhkdBEw6k0mp4W9LATANBgkqhkiG9w0BAQEFAASCAYAaTDhH
# YPpKWsJ0st4MpdCWYy8XLW9QAa5yOjI7JzED5pxPUaCEFAhA8URWXIKYuKUl66AH
# BgRj55nmQBL3Vtvo03GDTeZ/l3t2ysi6/cCLrKPf/NE8kWl9adm2QY3Ab3PE6PMR
# iSCuktf4lHzfQErh0WZLLNfRDjRnosR6K7U0lpLU41jo4J6CN762SrHuxiycJ6B5
# wyczUNlBZpKU3bW75nQDhCeyQzXBhnH1Vjau6bTldAOMeHtkWjKWgv/gyDxhYv6k
# GJkncIqgh1WjA7sr77eRqU+aTlHeJOUcvfqKtUsTzY21EVot6NltUIILQtqnJa47
# dDQceCXu6orfde+fVc4P8l50lt0IMfxvWFhENSCOZLtDLxGS3KEehTUVm7ADqALz
# wWFOql3M+19cXX3G10SiD+566ku6eERybcFOZ4HJjLQAftroZFCWAkjR1tYTqjQk
# MDjEgM4jPBRmcigTcC0IzxBdpWuLUpg0CeFRHASNO4wbDxUwxsE17/I9G5w=
# SIG # End signature block
