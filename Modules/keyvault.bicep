
@description('Resource ID of the VNet to link to the Key Vault private DNS zone.')
param virtualNetworkId string = '/subscriptions/add28662-fd96-4fb4-9a1f-2c47e0005245/resourceGroups/rg-avd-networking/providers/Microsoft.Network/virtualNetworks/tarnaylab-vnet-avd2'
@description('Resource ID of the dedicated private endpoint subnet.')
param privateEndpointSubnetId string = '/subscriptions/add28662-fd96-4fb4-9a1f-2c47e0005245/resourceGroups/rg-avd-networking/providers/Microsoft.Network/virtualNetworks/tarnaylab-vnet-avd2/subnets/tarnaylab-vnet-private-endpoints-avd'
/*
@description('Value for the vmadminusername Key Vault secret.')
@secure()
param vmAdminUsername string
@description('Value for the vmadminpassword Key Vault secret.')
@secure()
param vmAdminPassword string
@description('Value for the scriptSasToken Key Vault secret.')
@secure()
param scriptSasToken string
*/

resource kv 'Microsoft.KeyVault/vaults@2026-05-15' = {
  name: 'kv-avd2-tarnaylab'
  location: 'australiaeast'
  properties: {
    tenantId: tenant().tenantId
    sku: {
      family: 'A'
      name: 'standard'
    }
    enableRbacAuthorization: true
    enabledForTemplateDeployment: true
    publicNetworkAccess: 'Enabled'
  }
}

resource privateDnsZone 'Microsoft.Network/privateDnsZones@2024-06-01' = {
  name: 'privatelink.vaultcore.azure.net'
  location: 'global'
}

resource privateDnsZoneVnetLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01' = {
  parent: privateDnsZone
  name: 'link_to_${toLower(last(split(virtualNetworkId, '/')))}'
  location: 'australiaeast'
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: virtualNetworkId
    }
  }
}

resource privateEndpoint 'Microsoft.Network/privateEndpoints@2026-01-01' = {
  name: '${kv.name}-pe'
  location: 'australiaeast'
  properties: {
    privateLinkServiceConnections: [
      {
        name: '${kv.name}-connection'
        properties: {
          privateLinkServiceId: kv.id
          groupIds: [
            'vault'
          ]
        }
      }
    ]
    subnet: {
      id: privateEndpointSubnetId
    }
  }
}

resource privateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2026-01-01' = {
  parent: privateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'keyVault'
        properties: {
          privateDnsZoneId: privateDnsZone.id
        }
      }
    ]
  }
}

/*
// Create a secret outside of key vault definition
resource secret1 'Microsoft.KeyVault/vaults/secrets@2026-05-15' = {
  name: 'vmadminusername'
  parent: kv  // Pass key vault symbolic name as parent
  properties: {
    value: vmAdminUsername
  }
  
}


// Create a secret outside of key vault definition
resource secret2 'Microsoft.KeyVault/vaults/secrets@2026-05-15' = {
  name: 'vmadminpassword'
  parent: kv  // Pass key vault symbolic name as parent
  properties: {
    value: vmAdminPassword
  }
  
}

// Create a secret outside of key vault definition
resource secret3 'Microsoft.KeyVault/vaults/secrets@2026-05-15' = {
  name: 'scriptSasToken'
  parent: kv  // Pass key vault symbolic name as parent
  properties: {
    value: scriptSasToken
  }
  
}
*/
