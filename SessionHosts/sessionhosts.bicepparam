using './virtualmachine.bicep'

// The workflow requires and overrides scriptURI before deploying.
param scriptURI = 'https://tarnaylabavdscripts.blob.core.windows.net/scripts/InstallAvdSessionHost.ps1'
param scriptSasToken = 'sp=r&st=2026-11-29T04:27:05Z&se=2026-12-01T12:42:05Z&spr=https&sv=2026-02-06&sr=b&sig=nf2T1Q6kIWxwEkAxkTUEZuGhI04hjYLfE4umas2g68A%3D'
param numberOfSessionHost = 1
