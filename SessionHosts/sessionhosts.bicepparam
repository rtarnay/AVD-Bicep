using './virtualmachine.bicep'

// The workflow requires and overrides scriptURI before deploying.
param scriptURI = 'https://example.invalid/InstallAvdSessionHost.ps1'
param numberOfSessionHost = 1
