$InstallPath = Join-Path $env:ProgramFiles 'SunshineOnDemand'
$SunshinePath = Join-Path $env:ProgramFiles 'Sunshine'
$ConfigPath = Join-Path $SunshinePath 'config\sunshine.conf'
$TaskName = 'SunshineOnDemand'
$ShortcutArguments = '/Run /TN "SunshineOnDemand"'
$TaskRunner = Join-Path $env:WINDIR 'System32\schtasks.exe'

function Get-VirtualAdapter {
    param([string]$InstanceId)

    $devices = @(Get-CimInstance -ClassName Win32_PnPEntity -Filter "PNPClass='Display'" |
        Where-Object { $_.PNPDeviceID -like 'ROOT\DISPLAY\*' -and
            $_.Name -eq 'Virtual Display Driver' -and $_.Manufacturer -eq 'MikeTheTech' -and
            (!$InstanceId -or $_.PNPDeviceID -eq $InstanceId) })
    if ($devices.Count -ne 1) {
        throw 'Expected one MikeTheTech Virtual Display Driver adapter. Check Device Manager.'
    }
    $devices[0]
}

function Set-VirtualAdapter {
    param([string]$InstanceId, [bool]$Enabled)

    $device = Get-VirtualAdapter -InstanceId $InstanceId
    switch ([int]$device.ConfigManagerErrorCode) {
        0 { if (!$Enabled) { Disable-PnpDevice -InstanceId $InstanceId -Confirm:$false } }
        22 { if ($Enabled) { Enable-PnpDevice -InstanceId $InstanceId -Confirm:$false } }
        default { throw "Virtual adapter has Windows device error $($device.ConfigManagerErrorCode)." }
    }
}

function Wait-VirtualMonitor {
    $deadline = [DateTime]::UtcNow.AddSeconds(20)
    do {
        $monitors = @(Get-PnpDevice -Class Monitor -PresentOnly |
            Where-Object { $_.InstanceId -like 'DISPLAY\MTT1337\*' -and $_.Status -eq 'OK' })
        if ($monitors.Count -eq 1) { return }
        if ($monitors.Count -gt 1) { throw 'Configure a single virtual monitor in Virtual Display Driver.' }
        Start-Sleep -Milliseconds 400
    } while ([DateTime]::UtcNow -lt $deadline)
    throw 'The MTT1337 virtual monitor did not appear.'
}

function Assert-SunshineService {
    $service = Get-CimInstance -ClassName Win32_Service -Filter "Name='SunshineService'"
    $expectedPath = Join-Path $SunshinePath 'tools\sunshinesvc.exe'
    if (!$service -or $service.PathName.Trim('"') -ne $expectedPath -or
        !(Test-Path -LiteralPath $expectedPath -PathType Leaf)) {
        throw 'Install Sunshine for Windows in its default Program Files location first.'
    }
    $service
}

function Set-SunshineStartup {
    param([ValidateSet('auto','delayed-auto','demand','disabled')][string]$Mode)

    & (Join-Path $env:WINDIR 'System32\sc.exe') config SunshineService 'start=' $Mode | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Could not set SunshineService startup to $Mode." }
}

function Get-ConfigValue {
    param([string]$Content, [string]$Key)

    $matches = [regex]::Matches($Content, '(?m)^[\t ]*' + [regex]::Escape($Key) + '[\t ]*=[\t ]*([^\r\n]*)')
    if ($matches.Count -gt 1) { throw "Duplicate Sunshine setting: $Key." }
    if ($matches.Count -eq 1) { $matches[0].Groups[1].Value.Trim() }
}

function Set-ConfigValue {
    param([string]$Content, [string]$Key, $Value)

    $null = Get-ConfigValue $Content $Key
    $pattern = '(?m)^[\t ]*' + [regex]::Escape($Key) + '[\t ]*=.*(?:\n|\z)'
    $newline = if ($Content.Contains("`r`n")) { "`r`n" } else { "`n" }
    $replacement = if ($null -eq $Value) { '' } else { "$Key = $Value$newline" }
    if ($Content -match $pattern) {
        return [regex]::Replace($Content, $pattern, [Text.RegularExpressions.MatchEvaluator]{ param($m) $replacement })
    }
    if (!$replacement) { return $Content }
    if ($Content -and !$Content.EndsWith("`n")) { $Content += $newline }
    $Content + $replacement
}

function Write-Config {
    param([string]$Content)

    # Replace a complete file so Sunshine never reads a partially written configuration.
    $temporaryPath = Join-Path (Split-Path -Parent $ConfigPath) ('.sunshine-on-demand-' + [guid]::NewGuid() + '.tmp')
    $backupPath = $temporaryPath + '.bak'
    try {
        [IO.File]::WriteAllText($temporaryPath, $Content, [Text.UTF8Encoding]::new($false))
        [IO.File]::Replace($temporaryPath, $ConfigPath, $backupPath)
    } finally {
        foreach ($path in @($temporaryPath, $backupPath)) {
            if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -ErrorAction Continue }
        }
    }
}
