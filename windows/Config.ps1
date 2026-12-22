# Settings shared by the client scripts. Signed and self-updated with them, so changing a value here reaches all clients
# with the next release. Pinned signer fingerprints are NOT here on purpose: they are written once by Install-Client.ps1.
$DiraConfig = @{
    Version       = '0.2.2'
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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBX1mD30WpUkP0u
# 7a3avQLD4EE1lAzYECNY7AHz6S962KCCBCwwggQoMIICkKADAgECAhBUC+4nkdMq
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
# AQQBgjcCAQsxDjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCDC6HBIwDQ7
# rm6vIkZ02w+Gydr4At+v9J2zIHXA4vJ8ojANBgkqhkiG9w0BAQEFAASCAYBw8n+G
# anbJhsyDby3PQ3rdYXhFbU85JD6++rZJbHjCvOLPIOFHxmpfd0t0N5Sxx82flyOE
# /6Rly0irw6AEMByurBy8oNXpI9HuZ+MMPqRodfh66bw9nQlkm66OhXnx0tDbYWhD
# /HESzYJx0AOdfMEmNi2S72mul6ekjTcqOgvKs6BAJ7zxyC7dWk/zjb1yQEjYju3+
# FUOHwcMYYxKtoBFdE/8A+0ho7TDJylDRqm96U5BzWuq56yJ3t6fTSYcifihY8wR6
# v7o1zNlqkqtvTWreKMe6py/VRZ+do8kyI9Y0dcToj+e5RbFu7BYqYmuCQUzTe7gW
# H7E9n4OFHzOQ3MoWtLNBYgW7D66KglIcfolSOPcKbZI0sXKZI6ByM30V6K4Hv04c
# spZzoXI/8Yl24CFj62T337DbVsoBOpOwyWcJjmu+/1u1Gf3eY/owzHGh7aMzfz2B
# akeUlwwYk/sSmxX+GxoOMykIdO7MT7zyGVtaCh/RfNFcOz1LTjcarvk3TVA=
# SIG # End signature block
