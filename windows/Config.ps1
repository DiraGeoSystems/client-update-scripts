# Settings shared by the client scripts. Signed and self-updated with them, so changing a value here reaches all clients
# with the next release. Pinned signer fingerprints are NOT here on purpose: they are written once by Install-Client.ps1.
$DiraConfig = @{
    Version       = '0.2.3'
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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAXHLnE+XOO0uxQ
# rrlBBp9j7Lnhfgjo1znYLbIT+6nYPqCCBCwwggQoMIICkKADAgECAhBUC+4nkdMq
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
# AQQBgjcCAQsxDjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCDNwG9sqQ9w
# kjDovGHoIHI0kLDIIo36SZ/RoVQVvzpXGzANBgkqhkiG9w0BAQEFAASCAYC9QEy4
# 9hnK1hjkdqyW5PuWWNclbuWOCpFW9EiCjRq4OxLkyRfGoSmZJaUrCLSmtbyxVkZ3
# EiIqH7vOF3alrH2dS4TVgM32cBlk1x4VX/ZJXd2RrGFNQXaOsp8tSNuzCvTb/EfZ
# kGX65rC2T7Pqtju55JPYX6kl1oeiU2fsYd0ybYPQ0n6bX0oNWMs0Jfrv9oktPbuP
# R0na2Gsup+ZE3L8Wi70uApZJ/m9S9kKyDMpvSWUbdm3nhNBcgxtdHcMjryTl+dwh
# TPq9597ShX3MBTbhWrcz6TnBBG345Gou03DpSURveRdVVlJJ6wWTwJbDpyenC4e4
# UQc0LATdZRnouvWLiwzdIoc35VdLDUJ0KOiKCBt89kj7lMa4Nt4xKIpQutGmJAIt
# bNLHDI/+n75hVvLTJwYJc8gPZqITki1uxzcvZcVRo6h1E505Fe2aQ12189Gp3WRL
# +EvfeapLgd/p29VPLlhKoEmHxg7KJ87ZfvdL2d+Efm701YyezMyJk/wk34w=
# SIG # End signature block
