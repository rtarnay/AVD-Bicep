[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^\\\\[^\\]+\\[^\\]+')]
    [string]$ProfileSharePath,

    [Parameter()]
    [ValidateRange(1, 2000000)]
    [int]$ProfileSizeInMBs = 30000
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$installerDirectory = Join-Path $env:windir 'Temp\FSLogix'
$archivePath = Join-Path $installerDirectory 'FSLogix.zip'
$extractPath = Join-Path $installerDirectory 'Extracted'
$downloadUri = 'https://aka.ms/fslogix_download'
$profilesRegistryPath = 'HKLM:\SOFTWARE\FSLogix\Profiles'
$kerberosParametersRegistryPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa\Kerberos\Parameters'

try {
    New-Item -Path $installerDirectory -ItemType Directory -Force | Out-Null

    $installedProduct = Get-ItemProperty `
        -Path @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        ) `
        -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like 'FSLogix Apps*' } |
        Select-Object -First 1

    if (-not $installedProduct) {
        Invoke-WebRequest -Uri $downloadUri -OutFile $archivePath -UseBasicParsing
        Expand-Archive -Path $archivePath -DestinationPath $extractPath -Force

        $installer = Get-ChildItem -Path $extractPath -Filter 'FSLogixAppsSetup.exe' -File -Recurse |
            Select-Object -First 1
        if (-not $installer) {
            throw 'FSLogixAppsSetup.exe was not found in the downloaded FSLogix package.'
        }

        $signature = Get-AuthenticodeSignature -FilePath $installer.FullName
        if ($signature.Status -ne 'Valid') {
            throw "The FSLogix installer signature is not valid (status: $($signature.Status))."
        }

        $signerName = $signature.SignerCertificate.GetNameInfo(
            [System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName,
            $false
        )
        if ($signerName -ne 'Microsoft Corporation') {
            throw "The FSLogix installer is signed by '$signerName' instead of Microsoft Corporation."
        }

        $install = Start-Process `
            -FilePath $installer.FullName `
            -ArgumentList '/install /quiet /norestart' `
            -Wait `
            -PassThru
        if ($install.ExitCode -notin @(0, 3010)) {
            throw "FSLogix installation failed with exit code $($install.ExitCode)."
        }
    }

    New-Item -Path $profilesRegistryPath -Force | Out-Null
    New-ItemProperty -Path $profilesRegistryPath -Name 'Enabled' -Value 1 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $profilesRegistryPath -Name 'VHDLocations' -Value @($ProfileSharePath) -PropertyType MultiString -Force | Out-Null
    New-ItemProperty -Path $profilesRegistryPath -Name 'SizeInMBs' -Value $ProfileSizeInMBs -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $profilesRegistryPath -Name 'IsDynamic' -Value 1 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $profilesRegistryPath -Name 'VolumeType' -Value 'VHDX' -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $profilesRegistryPath -Name 'DeleteLocalProfileWhenVHDShouldApply' -Value 1 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $profilesRegistryPath -Name 'FlipFlopProfileDirectoryName' -Value 1 -PropertyType DWord -Force | Out-Null

    New-Item -Path $kerberosParametersRegistryPath -Force | Out-Null
    New-ItemProperty -Path $kerberosParametersRegistryPath -Name 'CloudKerberosTicketRetrievalEnabled' -Value 1 -PropertyType DWord -Force | Out-Null

    Write-Output "FSLogix is installed, profile containers are configured to use '$ProfileSharePath', and Microsoft Entra Kerberos ticket retrieval is enabled."
}
finally {
    Remove-Item -Path $installerDirectory -Recurse -Force -ErrorAction SilentlyContinue
}
