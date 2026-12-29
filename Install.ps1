#Requires -Version 5.1
#Requires -RunAsAdministrator

[CmdletBinding()]
param([Guid]$DisplayId = [Guid]::Empty)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')

function Find-SunshineDisplay {
    $logPath = Join-Path $SunshinePath 'config\sunshine.log'
    $startedAt = [DateTime]::UtcNow
    Start-Service SunshineService
    try {
        $deadline = $startedAt.AddSeconds(45)
        do {
            if ((Test-Path -LiteralPath $logPath) -and (Get-Item -LiteralPath $logPath).LastWriteTimeUtc -ge $startedAt) {
                $log = Get-Content -LiteralPath $logPath -Raw -ErrorAction SilentlyContinue
                $list = [regex]::Match([string]$log, '(?ms)Currently available display devices:\s*(\[.*?^\])')
                if ($list.Success) {
                    $reportedDevices = ConvertFrom-Json $list.Groups[1].Value
                    $devices = @($reportedDevices | Where-Object {
                        $_.edid.manufacturer_id -eq 'MTT' -and $_.edid.product_code -eq '1337'
                    })
                    if ($devices.Count -eq 1 -and $devices[0].device_id) { return [guid]($devices[0].device_id) }
                    throw 'Sunshine did not list a unique MTT1337 virtual monitor.'
                }
            }
            Start-Sleep -Milliseconds 500
        } while ([DateTime]::UtcNow -lt $deadline)
        throw 'Display discovery timed out. Use the default Sunshine log settings or pass -DisplayId.'
    } finally {
        Stop-Service SunshineService
    }
}

$service = Assert-SunshineService
if ($service.State -ne 'Stopped') { throw 'Quit Sunshine from the system tray before installing.' }
if (!(Test-Path -LiteralPath $ConfigPath -PathType Leaf)) { throw 'Run Sunshine once to create sunshine.conf, then quit it.' }
if (!(Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorID | Where-Object {
    $_.Active -and $_.InstanceName -notlike 'DISPLAY\MTT1337\*'
})) { throw 'Connect and activate your physical monitor before installing.' }

$adapter = Get-VirtualAdapter
$adapterCode = [int]$adapter.ConfigManagerErrorCode
$originalStartup = switch ($service.StartMode) {
    'Auto' {
        $registry = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\SunshineService'
        if ($registry.DelayedAutoStart -eq 1) { 'delayed-auto' } else { 'auto' }
    }
    'Manual' { 'demand' }
    'Disabled' { 'disabled' }
    default { throw "Unsupported Sunshine startup mode: $($service.StartMode)." }
}
if ($adapterCode -notin 0,22) { throw "Virtual adapter has Windows device error $adapterCode." }
$shortcutPath = Join-Path ([Environment]::GetFolderPath('Programs')) 'Sunshine On Demand.lnk'
if ((Test-Path -LiteralPath $InstallPath) -or (Test-Path -LiteralPath $shortcutPath) -or
    (Get-ScheduledTask -TaskPath '\' -TaskName $TaskName -ErrorAction SilentlyContinue)) {
    throw 'An installation path, shortcut or task already exists. Uninstall the previous copy first.'
}

$originalConfig = [IO.File]::ReadAllText($ConfigPath)
$payload = @('Common.ps1','Start-Sunshine.ps1','Uninstall.ps1','installation.json')
New-Item -ItemType Directory -Path $InstallPath | Out-Null
$taskCreated = $false
$shortcutCreated = $false
$configChanged = $false
try {
    Set-SunshineStartup demand
    if ($DisplayId -eq [Guid]::Empty) {
        Set-VirtualAdapter $adapter.PNPDeviceID $true
        Wait-VirtualMonitor
        $DisplayId = Find-SunshineDisplay
    }
    Set-VirtualAdapter $adapter.PNPDeviceID $false

    $settings = @{ output_name = $DisplayId.ToString('B'); dd_configuration_option = 'ensure_active' }
    $originalSettings = @{}
    $newConfig = $originalConfig
    foreach ($key in $settings.Keys) {
        $originalSettings[$key] = Get-ConfigValue $originalConfig $key
        if ($originalSettings[$key] -cne $settings[$key]) { $newConfig = Set-ConfigValue $newConfig $key $settings[$key] }
    }
    if ($newConfig -cne $originalConfig) {
        Write-Config $newConfig
        $configChanged = $true
    }

    foreach ($name in ($payload | Where-Object { $_ -like '*.ps1' })) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination (Join-Path $InstallPath $name)
    }
    $state = @{
        AdapterId = $adapter.PNPDeviceID
        AdapterWasEnabled = ($adapterCode -eq 0)
        OriginalStartup = $originalStartup
        OriginalSettings = $originalSettings
        AppliedSettings = $settings
        ShortcutPath = $shortcutPath
    }
    $state | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $InstallPath 'installation.json') -Encoding UTF8

    $engine = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $worker = Join-Path $InstallPath 'Start-Sunshine.ps1'
    $action = New-ScheduledTaskAction -Execute $engine -WorkingDirectory $InstallPath -Argument (
        '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "{0}"' -f $worker)
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
    $options = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) `
        -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskPath '\' -TaskName $TaskName -Action $action -Principal $principal -Settings $options `
        -Description 'Manually starts Sunshine with a virtual monitor and disables it when Sunshine stops.' | Out-Null
    $taskCreated = $true

    $link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcutPath)
    $link.TargetPath = $TaskRunner
    $link.Arguments = $ShortcutArguments
    $link.IconLocation = (Join-Path $SunshinePath 'sunshine.exe') + ',0'
    $link.WindowStyle = 7
    $shortcutCreated = $true
    $link.Save()
} catch {
    $installError = $_
    if ($shortcutCreated) { Remove-Item -LiteralPath $shortcutPath -ErrorAction Continue }
    if ($taskCreated) { Unregister-ScheduledTask -TaskPath '\' -TaskName $TaskName -Confirm:$false -ErrorAction Continue }
    try { if ($configChanged) { Write-Config $originalConfig } } catch { Write-Warning $_ }
    try { Set-VirtualAdapter $adapter.PNPDeviceID ($adapterCode -eq 0) } catch { Write-Warning $_ }
    try { Set-SunshineStartup $originalStartup } catch { Write-Warning $_ }
    foreach ($name in $payload) {
        $file = Join-Path $InstallPath $name
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -ErrorAction Continue }
    }
    if (!(Get-ChildItem -LiteralPath $InstallPath -Force)) { [IO.Directory]::Delete($InstallPath) }
    throw $installError
}

Write-Output 'Installed. Open Sunshine On Demand from the Start menu.'
