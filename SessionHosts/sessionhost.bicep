
param location string = resourceGroup().location
param numberOfSessionHost int 
@description('HTTPS URI to the InstallAvdSessionHost.ps1 blob, without a SAS query string.')
param scriptURI string //Example:https://storageaccount.blob.core.windows.net/Scripts/Register-AVDHost.ps1
@description('SAS query string for the script blob, without a leading question mark.')
@secure()
param scriptSasToken string?
@secure()
param adminUsername string
@secure()
param adminPassword string


param baseTime string = utcNow()
var tokenExpiration = dateTimeAdd(baseTime, 'PT2H')
var environment = 'test'
var scriptSasTokenQuery = empty(scriptSasToken ?? '') ? '' : '?${scriptSasToken}'
var scriptURIWithSasToken = '${scriptURI}${scriptSasTokenQuery}'
var registrationToken = hostPool.listRegistrationTokens(tokenExpiration).value[0].token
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
  name: 'azurevm'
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

resource entraIdJoinwithIntune 'Microsoft.Compute/virtualMachines/extensions@2026-04-01' = [for i in range(0, numberOfSessionHost) :  {
  parent: vms[i]
  name: 'AADLoginForWindowswithIntune'
  location: location
  properties: {
    publisher: 'Microsoft.Azure.ActiveDirectory'
    type: 'AADLoginForWindows'
    typeHandlerVersion: '1.0'
    autoUpgradeMinorVersion: true
    settings: {
      mdmId: '0000000a-0000-0000-c000-000000000000'
    }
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
        scriptURIWithSasToken
      ]
    }
    protectedSettings: {
      commandToExecute: 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File InstallAvdSessionHost.ps1 -HostPoolName "${hostpoolName}" -RegistrationToken "${registrationToken}"'
    }
  }
  dependsOn: [
    entraIdJoinwithIntune
  ]
}]
