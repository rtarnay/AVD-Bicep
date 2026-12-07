using './virtualmachine.bicep'

// The workflow requires and overrides scriptURI before deploying.
param numberOfSessionHost = 1
param scriptURI = 'https://tarnaylabavdscripts.blob.core.windows.net/scripts/InstallAvdSessionHost.ps1'
param fslogixScriptURI = 'https://tarnaylabavdscripts.blob.core.windows.net/scripts/InstallConfigureFsLogix.ps1'
param fslogixProfileSharePath = '\\\\tarnaylabavd2.file.core.windows.net\\tarnaylabavdfileshare'
