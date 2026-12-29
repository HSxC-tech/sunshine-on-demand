#Requires -Version 5.1
#Requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'
$library = Join-Path $env:ProgramFiles 'SunshineOnDemand\Common.ps1'
if (!(Test-Path -LiteralPath $library -PathType Leaf)) { throw 'Sunshine On Demand is not installed.' }
. $library

$state = Get-Content -LiteralPath (Join-Path $InstallPath 'installation.json') -Raw | ConvertFrom-Json
$task = Get-ScheduledTask -TaskPath '\' -TaskName $TaskName -ErrorAction SilentlyContinue
$service = Assert-SunshineService
if ($service.State -ne 'Stopped' -or ($task -and $task.State -eq 'Running')) {
    throw 'Quit Sunshine from the tray and wait for the virtual monitor to disappear before uninstalling.'
}

if ($task) {
    Disable-ScheduledTask -InputObject $task | Out-Null
    if ((Get-Service SunshineService).Status -ne 'Stopped' -or (Get-ScheduledTask -TaskPath '\' -TaskName $TaskName).State -eq 'Running') {
        throw 'Sunshine started during uninstall. Quit it and run Uninstall.ps1 again.'
    }
}

$current = [IO.File]::ReadAllText($ConfigPath)
$restored = $current
foreach ($entry in $state.AppliedSettings.PSObject.Properties) {
    $original = $state.OriginalSettings.($entry.Name)
    if ($original -cne $entry.Value -and (Get-ConfigValue $current $entry.Name) -ceq $entry.Value) {
        $restored = Set-ConfigValue $restored $entry.Name $original
    }
}
if ($restored -cne $current) { Write-Config $restored }
Set-VirtualAdapter $state.AdapterId $state.AdapterWasEnabled
if ($service.StartMode -eq 'Manual') { Set-SunshineStartup $state.OriginalStartup }
if ($task) { Unregister-ScheduledTask -InputObject $task -Confirm:$false }

if (Test-Path -LiteralPath $state.ShortcutPath -PathType Leaf) {
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut($state.ShortcutPath)
    if ($link.TargetPath -eq $TaskRunner -and $link.Arguments -eq $ShortcutArguments) {
        Remove-Item -LiteralPath $state.ShortcutPath
    }
}
foreach ($name in @('Start-Sunshine.ps1','last-error.txt','Uninstall.ps1','installation.json','Common.ps1')) {
    $file = Join-Path $InstallPath $name
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
}
if (!(Get-ChildItem -LiteralPath $InstallPath -Force)) { [IO.Directory]::Delete($InstallPath) }
Write-Output 'Sunshine On Demand uninstalled.'
