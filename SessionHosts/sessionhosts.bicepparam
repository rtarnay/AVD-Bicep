using './virtualmachine.bicep'

// The workflow requires and overrides scriptURI before deploying.
param scriptURI = 'https://tarnaylabavdscripts.blob.core.windows.net/scripts/InstallAvdSessionHost.ps1?'
param numberOfSessionHost = 1
