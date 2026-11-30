# Unpacks the new zips (.7z, .rar) in the mods folder into its hidden _unpacked folder, in a window of its own.
# Start.bat's start script runs it before the game when there is something to unpack; the game starts when it closes.
. (Join-Path $PSScriptRoot 'common.ps1')
. (Join-Path $PSScriptRoot 'mods.ps1')
try { $Host.UI.RawUI.WindowTitle = 'Smash Portable - Unpacking mods' } catch { }
Start-RunLog 'mods_unpack'
Show-Header 'Unpacking mods' @('New mods are in the mods folder.', 'Each zip is unpacked once, out of sight', '(mods\_unpacked). Then the game starts.')

$todo = @(Get-ModArchivesToUnpack)
Write-Section 1 1 ('Unpacking {0} mod(s)' -f $todo.Count)
$result = Invoke-ModUnpack $todo -Show
if ($result.Failed) {
    Show-Done @(('{0} unpacked, {1} not (see above). The game starts without those.' -f $result.Ok, $result.Failed))
    Stop-RunLog
    Start-Sleep -Seconds 8
} else {
    Show-Done @(('{0} mod(s) unpacked. The game starts now.' -f $result.Ok))
    Stop-RunLog
    Start-Sleep -Seconds 2
}
