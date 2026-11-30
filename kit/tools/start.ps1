# Starts Smash Ultimate from this folder: offline, no launcher, no updates.
# The folder may be moved (another drive, another PC): the data paths are rewritten at every start.
. (Join-Path $PSScriptRoot 'common.ps1')
Set-Location -LiteralPath $Root

# Already running from this folder? Then do not start a second one.
if (Test-GameRunning) { exit }

# A new download, not set up yet: the setup makes the game from the player's own files first, in a window of its own
# (tools\setup.ps1; the game starts once it is done).
if (-not (Test-Path -LiteralPath $GameExe)) {
    $setup = Join-Path $PSScriptRoot 'setup.ps1'
    if (-not (Test-Path -LiteralPath $setup)) { exit }
    Start-Process -FilePath 'powershell.exe' -Wait -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $setup + '"'))
    if (-not (Test-Path -LiteralPath $GameExe)) { exit }
}

Update-DataPaths
[void](Restore-WarmLists)   # (this PC's pipeline lists, if a Prepare Shaders run was closed half-way)

# Playing together: every controller is a player of its own (the first one plugged in player 1, the next player 2,
# ...); the keyboard becomes the player after them (portable.ini, keyboard_player). F2 in the game shows who is who.
[void](Set-KeyboardPlayer)

# Save data lives in save\ inside this folder. Delete that folder for a fresh game.
New-Item -ItemType Directory -Force -Path (Join-Path $Root 'save') | Out-Null

# The renderer for this PC's graphics card (common.ps1, Get-RendererChoice).
$renderer = Get-RendererChoice (Get-GraphicsCards)
if ($renderer.Env) { $env:SSBU_RENDERER = $renderer.Env }

# config\portable.ini, wait_for_pipelines: 1 = a draw whose Vulkan pipeline is not built yet waits for it
# (always drawn right, but the first time can freeze for seconds on weak graphics); 0 = it is left out for a moment.
if ((Get-PortableSetting 'wait_for_pipelines' '0') -eq '1') { $env:SSBU_VK_WAIT = '1' }

# config\portable.ini, gpu_thread: 1 = the drawing runs on a thread of its own, behind the game (faster); 0 = in the
# game's own thread, in the console's order (OpenSmash's SSBU_GPU_THREAD=0: for effects that flicker in wrong colours).
if ((Get-PortableSetting 'gpu_thread' '1') -eq '0') { $env:SSBU_GPU_THREAD = '0' }

# Shaders prepared on this PC by "Prepare Shaders.bat": faster than reading them from the stick.
$cacheDir = Join-Path $Root 'dump\shadercache'
if (Test-Path -LiteralPath (Join-Path $LocalCache 'vulkan_ready.txt')) { $env:SSBU_SHADER_CACHE = $LocalCache; $cacheDir = $LocalCache }

# Vulkan: how much the game may grow by making pipelines ahead at the start, from the memory free now (common.ps1).
$warm = 'off'
if ($renderer.Vulkan) { $warm = Set-WarmBudget $cacheDir }

# Mods: the mods folder (made again when it is missing), its zips unpacked, the turned-on list written (mods.ps1).
. (Join-Path $PSScriptRoot 'mods.ps1')
$modState = 'mods=?'
try {
    if (@(Get-ModArchivesToUnpack).Count) {
        # (the start is otherwise hidden: a window of its own while zips are unpacked)
        Start-Process -FilePath 'powershell.exe' -Wait -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
            ('"' + (Join-Path $PSScriptRoot 'mods_unpack.ps1') + '"'))
    }
    $modState = Update-ModList
} catch { $modState = 'mods=error' }

# One line per start in reports\starts.log (the newest 200 kept): which PC, renderer and prepared shaders.
try {
    New-Item -ItemType Directory -Force -Path $Reports | Out-Null
    $startsLog = Join-Path $Reports 'starts.log'
    $cardNames = (Get-GraphicsCards | ForEach-Object { $_.Name }) -join ' + '
    $line = '{0}  {1}  renderer={2}  {3}  warm={4}  {5}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $cardNames, $(if ($env:SSBU_RENDERER) { $env:SSBU_RENDERER } else { 'auto' }), (Get-CacheState), $warm, $modState
    $old = @(); if (Test-Path -LiteralPath $startsLog) { $old = @(Get-Content -LiteralPath $startsLog | Select-Object -Last 199) }
    [IO.File]::WriteAllLines($startsLog, [string[]]($old + $line))
} catch { }

# Start the game without a console window; its log goes to build\play.log (the 5 before it: build\_previous_logs).
try { [void](Move-OldPlayLog (Join-Path $Root 'build')) } catch { }
$psi = New-Object Diagnostics.ProcessStartInfo
$psi.FileName = $env:ComSpec
$psi.Arguments = '/c ""build\ssbu.exe" "dump\modules" > "build\play.log" 2>&1"'
$psi.WorkingDirectory = $Root
$psi.UseShellExecute = $false
$psi.CreateNoWindow = $true
[Diagnostics.Process]::Start($psi) | Out-Null
