[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$HostPoolName,

    [Parameter(Mandatory = $true)]
    [string]$RegistrationToken
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Assert-MicrosoftMsiSignature {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $signature = Get-AuthenticodeSignature -FilePath $Path
    if ($signature.Status -ne 'Valid') {
        throw "The MSI at '$Path' does not have a valid Authenticode signature (status: $($signature.Status))."
    }

    $signerName = $signature.SignerCertificate.GetNameInfo(
        [System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName,
        $false
    )
    if ($signerName -ne 'Microsoft Corporation') {
        throw "The MSI at '$Path' is signed by '$signerName' instead of Microsoft Corporation."
    }
}

$rdInfraAgentRegistryPath = 'HKLM:\SOFTWARE\Microsoft\RDInfraAgent'
$existingAgent = Get-ItemProperty -Path $rdInfraAgentRegistryPath -ErrorAction SilentlyContinue
if ($existingAgent -and $existingAgent.IsRegistered -eq 1 -and [string]::IsNullOrEmpty($existingAgent.RegistrationToken)) {
    Write-Output "The VM is already registered with Azure Virtual Desktop host pool '$HostPoolName'."
    exit 0
}

$agentMsiUri = 'https://query.prod.cms.rt.microsoft.com/cms/api/am/binary/RWrmXv'
$bootLoaderMsiUri = 'https://query.prod.cms.rt.microsoft.com/cms/api/am/binary/RWrxrH'
$installerDirectory = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
$agentMsiPath = Join-Path $installerDirectory 'RDAgent.msi'
$bootLoaderMsiPath = Join-Path $installerDirectory 'RDAgentBootLoader.msi'

New-Item -Path $installerDirectory -ItemType Directory -Force | Out-Null

try {
    Invoke-WebRequest -Uri $agentMsiUri -OutFile $agentMsiPath -UseBasicParsing
    Invoke-WebRequest -Uri $bootLoaderMsiUri -OutFile $bootLoaderMsiPath -UseBasicParsing

    Assert-MicrosoftMsiSignature -Path $agentMsiPath
    Assert-MicrosoftMsiSignature -Path $bootLoaderMsiPath

    $agentArguments = "/i `"$agentMsiPath`" /quiet /norestart REGISTRATIONTOKEN=`"$RegistrationToken`""
    $agentInstall = Start-Process -FilePath 'msiexec.exe' -ArgumentList $agentArguments -Wait -PassThru
    if ($agentInstall.ExitCode -notin @(0, 3010)) {
        throw "Azure Virtual Desktop agent installation failed with exit code $($agentInstall.ExitCode)."
    }

    $bootLoaderArguments = "/i `"$bootLoaderMsiPath`" /quiet /norestart"
    $bootLoaderInstall = Start-Process -FilePath 'msiexec.exe' -ArgumentList $bootLoaderArguments -Wait -PassThru
    if ($bootLoaderInstall.ExitCode -notin @(0, 3010)) {
        throw "Azure Virtual Desktop boot loader installation failed with exit code $($bootLoaderInstall.ExitCode)."
    }

    $bootLoaderService = Get-Service -Name 'RDAgentBootLoader' -ErrorAction Stop
    if ($bootLoaderService.Status -ne 'Running') {
        Start-Service -Name $bootLoaderService.Name
        $bootLoaderService.WaitForStatus('Running', [TimeSpan]::FromMinutes(2))
    }

    Write-Output "Azure Virtual Desktop agent installed for host pool '$HostPoolName'."
    Start-Sleep -Seconds 360
}
finally {
    Remove-Item -Path $installerDirectory -Recurse -Force -ErrorAction SilentlyContinue
}
