
param location string = resourceGroup().location
param numberOfSessionHost int 
@description('HTTPS URI to the InstallAvdSessionHost.ps1 blob, without a SAS query string.')
param scriptURI string //Example:https://storageaccount.blob.core.windows.net/Scripts/Register-AVDHost.ps1
@description('HTTPS URI to the InstallConfigureFsLogix.ps1 blob, without a SAS query string.')
param fslogixScriptURI string
@description('Azure Files UNC path used for FSLogix profile containers. This must be provided per environment, e.g., \\\\storageaccount.file.core.windows.net\\fileshare')
param fslogixProfileSharePath string
@secure()
param scriptSASToken string 
@secure()
param adminUsername string
@secure()
param adminPassword string

var fullScriptURI = '${scriptURI}?${scriptSASToken}'
var fullFslogixScriptURI = '${fslogixScriptURI}?${scriptSASToken}'
var environment = 'test'
var registrationTokens = hostPool.listRegistrationTokens().value
var registrationToken = !empty(registrationTokens) ? registrationTokens[0].token : ('No registration tokens found for the host pool.')
var hostpoolName = hostPool.name

//Existing Resources 
resource hostPool 'Microsoft.DesktopVirtualization/hostPools@2025-10-10' existing = {
  name: 'avd-${environment}-personal-hostPool'
  scope: resourceGroup('rg-avd-controlplane')
 
}

resource subnet 'Microsoft.Network/virtualNetworks/subnets@2026-01-01' existing = {  
  name: 'tarnaylab-vnet-avd2/tarnaylab-vnet-subnet1-avd'
  scope: resourceGroup('rg-avd-networking')
}


@description('Virtual machine resource object')
var virtualMachine = {
  name: 'avdvm'
  licenseType: 'Windows_Client'
  vmSize: 'Standard_D2ls_v5'
  osDisk: {
    createOption: 'FromImage'
    storageAccountType: 'Premium_LRS'
    deleteOption: 'Delete'
  }
  imageReference: {
    publisher: 'microsoftwindowsdesktop'
    offer: 'windows-11'
    sku: 'win11-26h2-ent'
    version: 'latest'
  }
}



resource networkInterface 'Microsoft.Network/networkInterfaces@2026-01-01' = [for i in range(0, numberOfSessionHost) : {
  location: location
  name: '${virtualMachine.name}-nic${i + 1}'
  properties: {
    enableAcceleratedNetworking: true
    ipConfigurations: [
      {
        name: 'ipConfig'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: subnet.id
          }
         
        }
      }
    ]
  }
}]

resource vms 'Microsoft.Compute/virtualMachines@2026-04-01' = [for i in range(0, numberOfSessionHost) : {
  location: location
  name: '${virtualMachine.name}${i + 1}'
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    licenseType: virtualMachine.licenseType
    hardwareProfile: {
      vmSize: virtualMachine.vmSize
    }
    storageProfile: {
      osDisk: {
        createOption: virtualMachine.osDisk.createOption
        managedDisk: {
          storageAccountType: virtualMachine.osDisk.storageAccountType
        }
        deleteOption: virtualMachine.osDisk.deleteOption
      }
      imageReference: {
        publisher: virtualMachine.imageReference.publisher
        offer: virtualMachine.imageReference.offer
        sku: virtualMachine.imageReference.sku
        version: virtualMachine.imageReference.version
      }
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: networkInterface[i].id
          properties: {
            deleteOption: 'Delete'
          }
        }
      ]
    }
    securityProfile: {
      securityType: 'TrustedLaunch'
      uefiSettings: {
        secureBootEnabled: true
        vTpmEnabled: true
      }
    }
    additionalCapabilities: {
      hibernationEnabled: false
    }
    osProfile: {
      computerName: '${virtualMachine.name}${i + 1}'
      adminUsername: adminUsername
      adminPassword: adminPassword
    }
    diagnosticsProfile: {
      bootDiagnostics: {
        enabled: true
      }
    }
  }
}]

resource entraIdJoin 'Microsoft.Compute/virtualMachines/extensions@2026-04-01' = [for i in range(0, numberOfSessionHost) :  {
  parent: vms[i]
  name: 'AADLoginForWindows'
  location: location
  properties: {
    publisher: 'Microsoft.Azure.ActiveDirectory'
    type: 'AADLoginForWindows'
    typeHandlerVersion: '1.0'
    autoUpgradeMinorVersion: true
  }
}]

resource sessionHostSetup 'Microsoft.Compute/virtualMachines/extensions@2024-07-01' = [for i in range(0, numberOfSessionHost) : {
  parent: vms[i]
  name: 'CustomScriptExtension'
  location: location
  properties: {
    publisher: 'Microsoft.Compute'
    type: 'CustomScriptExtension'
    typeHandlerVersion: '1.10'
    autoUpgradeMinorVersion: true
    settings: {
       fileUris: [
        fullScriptURI
      ]
    }
    protectedSettings:{
      commandToExecute: 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File InstallAvdSessionHost.ps1 -HostPoolName "${hostpoolName}" -RegistrationToken "${registrationToken}"'
      }
  }
  dependsOn: [
    entraIdJoin
  ]
}]

resource fslogixSetup 'Microsoft.Compute/virtualMachines/extensions@2024-07-01' = [for i in range(0, numberOfSessionHost) : {
  parent: vms[i]
  name: 'FSLogixSetup'
  location: location
  properties: {
    publisher: 'Microsoft.Compute'
    type: 'CustomScriptExtension'
    typeHandlerVersion: '1.10'
    autoUpgradeMinorVersion: true
    settings: {
      fileUris: [
        fullFslogixScriptURI
      ]
    }
    protectedSettings: {
      commandToExecute: 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File InstallConfigureFsLogix.ps1 -ProfileSharePath "${fslogixProfileSharePath}"'
    }
  }
  dependsOn: [
    sessionHostSetup[i]
  ]
}]
