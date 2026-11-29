
param numberOfSessionHost int = 1
param subscriptionId string = 'add28662-fd96-4fb4-9a1f-2c47e0005245'
param kvResourceGroup string = 'rg-avd-security'
param kvName string = 'kv-avd2-tarnaylab'
param scriptURI string = 'https://tarnaylabavdscripts.blob.${environment().suffixes.storage}/scripts/InstallAvdSessionHost.ps1'



resource kv 'Microsoft.KeyVault/vaults@2025-05-01' existing = {
  name: kvName
  scope: resourceGroup(subscriptionId, kvResourceGroup )
}


module sessionhost './sessionhost.bicep' = {
  name: 'deploysessionhost'
  params: {
   scriptURI: scriptURI
    numberOfSessionHost: numberOfSessionHost
    adminUsername: kv.getSecret('vmadminusername')
    adminPassword: kv.getSecret('vmadminpassword')
  
  }
}
