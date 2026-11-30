# Remove Shaders: takes everything Prepare Shaders put on this PC away again (%LOCALAPPDATA%\SmashPortable):
# the unpacked shaders, the graphics card's pipeline cache and list, and the log of the pipeline step.
# The game still runs afterwards; it then builds shaders while playing again.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')
Start-RunLog 'remove'
$steps = 3

Show-Header 'Remove Shaders' @(
    'Removes the prepared shaders and pipelines from',
    'this PC again (for example on someone else''s PC).',
    'The game still runs afterwards; it then builds',
    'its shaders while you play.'
)

# ---- 1. check ------------------------------------------------------------------------------------------------------
Write-Section 1 $steps 'Checking'
if (-not (Test-Path -LiteralPath $LocalBase)) {
    Write-Status 'info' ("Nothing to remove: " + $LocalBase + " does not exist")
    Show-Done @('Nothing to do - there are no prepared shaders on this PC.')
    Stop-RunLog
    exit 0
}
Write-Status 'ok' ("Found: " + $LocalBase)
if (Test-GameRunning) { Stop-WithFailure 'The game is running' 'Close it, then start Remove Shaders.bat again.' }
Write-Status 'ok' 'The game is closed'
Write-Status 'run' 'Counting the files'
$list = New-Object 'System.Collections.Generic.List[string]'
$bytes = 0L
foreach ($f in [IO.Directory]::EnumerateFiles($LocalBase, '*', [IO.SearchOption]::AllDirectories)) {
    $list.Add($f)
    try { $bytes += (New-Object IO.FileInfo $f).Length } catch { }
}
$pipes = @($list | Where-Object { $_ -match '\\vulkan_[0-9a-f]{4}_[0-9a-f]{4}\.' }).Count
Write-Status 'ok' ("{0:N0} files, {1:N2} GB" -f $list.Count, ($bytes / 1GB))
Write-Status 'info' ('State on this PC: ' + (Get-CacheState))
# Built pipelines can be hours of Prepare ALL Shaders: only with a clear yes.
$built = @($list | Where-Object { $_ -match '\\vulkan_[0-9a-f]{4}_[0-9a-f]{4}\.pipelines$' })
if ($built.Count) {
    $mb = ($built | ForEach-Object { (New-Object IO.FileInfo $_).Length } | Measure-Object -Sum).Sum / 1MB
    Write-Status 'warn' ("This also deletes the graphics pipelines this PC has built ({0:N0} MB)." -f $mb)
    Write-Host '          Prepare ALL Shaders.bat would have to build them all again (an hour or more).' -ForegroundColor Yellow
    Write-Host '          Type YES and press Enter to delete everything, or just press Enter to stop: ' -ForegroundColor Yellow -NoNewline
    $answer = Read-Host
    if ($answer -cne 'YES') {
        Write-Status 'skip' 'Nothing deleted'
        Show-Done @('Stopped - nothing was deleted.')
        Stop-RunLog
        exit 0
    }
    Write-Status 'ok' 'Confirmed'
}

# ---- 2. delete -----------------------------------------------------------------------------------------------------
Write-Section 2 $steps 'Deleting'
$watch = [Diagnostics.Stopwatch]::StartNew()
$done = 0L; $failed = 0L; $lastDraw = -1000
Write-Bar 0 $list.Count 0 'files'
foreach ($f in $list) {
    try { [IO.File]::SetAttributes($f, 'Normal'); [IO.File]::Delete($f) } catch { $failed++ }
    $done++
    if ($watch.ElapsedMilliseconds - $lastDraw -ge 150) { Write-Bar $done $list.Count $watch.Elapsed.TotalSeconds 'files'; $lastDraw = $watch.ElapsedMilliseconds }
}
Write-Bar $done $list.Count $watch.Elapsed.TotalSeconds 'files'
Write-Host ''
Write-Status 'ok' ("Deleted {0:N0} files in {1}" -f ($done - $failed), (Format-Time $watch.Elapsed.TotalSeconds))
if ($failed) { Write-Status 'warn' ("{0:N0} files could not be deleted (in use?)" -f $failed) }
Write-Status 'run' 'Removing the empty folders'
try { Remove-Item -LiteralPath $LocalBase -Recurse -Force } catch { }

# ---- 3. verify -----------------------------------------------------------------------------------------------------
Write-Section 3 $steps 'Verifying'
if (Test-Path -LiteralPath $LocalBase) {
    Stop-WithFailure ("Still there: " + $LocalBase) 'Close the game and any window showing that folder, then run this again.'
}
Write-Status 'ok' ("Gone: " + $LocalBase)
Write-Status 'ok' ("Space freed: {0:N2} GB" -f ($bytes / 1GB))

Show-Done @('DONE - the prepared shaders are removed from this PC.', 'Run Prepare Shaders.bat to get them back.')
Stop-RunLog
