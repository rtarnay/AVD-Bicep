using './virtualmachine.bicep'

// The workflow requires and overrides scriptURI before deploying.
param numberOfSessionHost = 1
param scriptURI = 'https://tarnaylabavdscripts.blob.core.windows.net/scripts/InstallAvdSessionHost.ps1'

