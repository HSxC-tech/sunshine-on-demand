#Requires -Version 5.1
#Requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')
$state = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'installation.json') -Raw | ConvertFrom-Json
$failureLog = Join-Path $PSScriptRoot 'last-error.txt'

try {
    $null = Assert-SunshineService
    if ((Get-Service SunshineService).Status -ne 'Stopped') {
        throw 'Sunshine is already running. Quit it from the tray and use Sunshine On Demand to start it again.'
    }
    if (Test-Path -LiteralPath $failureLog) { Remove-Item -LiteralPath $failureLog }
    try {
        Set-VirtualAdapter $state.AdapterId $true
        Wait-VirtualMonitor
        $service = Get-Service SunshineService
        Start-Service -InputObject $service
        $service.WaitForStatus('Stopped')
    } finally {
        Set-VirtualAdapter $state.AdapterId $false
    }
} catch {
    Set-Content -LiteralPath $failureLog -Value ('{0:o} {1}' -f [DateTime]::Now, $_)
    exit 1
}
