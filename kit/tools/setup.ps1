# Setup: makes Smash Portable playable from YOUR copy of the game, once per folder. Start.bat runs it while the game
# program (build\ssbu.exe) is not there yet.
#   1. Checks this PC and the kit (setup\opensmash: OpenSmash's source with Python, LLVM and SDL3 in it).
#   2. Asks for the folder with your game files (the game, its 13.0.5 update, DLC) and finds your keys.
#   3. The compiler's Microsoft part (C runtime and Windows SDK, about 300 MB): its license does not allow passing it
#      on, so it comes from Microsoft, once (OpenSmash's tools\msvc_deps.py, which shows the license and asks first).
#   4. Builds the game in setup\opensmash (OpenSmash's tools\build_game.py): 30 minutes to a few hours.
#   5. Compiles the game's shaders ahead of time (OpenSmash's tools\shader_aot.py).
#   6. Puts it all into this folder, as Smash Portable lays it out, and packs the shaders for Prepare Shaders.bat.
# Stopped half-way, the next Start.bat carries on where it stopped.
param([string]$Game, [string]$Keys, [switch]$NoPause)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')
try { $Host.UI.RawUI.WindowTitle = 'Smash Portable - Setup' } catch { }
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch { }
Start-RunLog 'setup'

$Setup = Join-Path $Root 'setup\opensmash'
$Py    = Join-Path $Setup 'deps\python\python.exe'
$steps = 6
$needGB = 45   # (the game data about 24 GB, the build's files about 10 GB, the shaders and some room)

# (this window was opened by Start.bat: it stays open until the player has read why it stopped)
function Stop-WithFailure([string]$text, [string]$hint) {
    Write-Status 'fail' $text
    if ($hint) { Write-Host ('          ' + $hint) -ForegroundColor Yellow; Write-LogLine ('          ' + $hint) }
    Write-Host ''
    Write-Host ' The setup stopped. Start Start.bat again to carry on from here.' -ForegroundColor Red
    Write-Host ''
    Stop-RunLog
    if (-not $NoPause) { [void](Read-Host ' Press Enter to close this window') }
    exit 1
}

# A folder chosen in Windows' folder dialog (typed in, when the dialog cannot open).
function Select-Folder([string]$what) {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
        $dialog.Description = $what
        $dialog.ShowNewFolderButton = $false
        $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true; ShowInTaskbar = $false }
        $answer = $dialog.ShowDialog($owner)
        $owner.Dispose()
        if ($answer -eq [System.Windows.Forms.DialogResult]::OK) { return $dialog.SelectedPath }
        return $null
    } catch {
        $typed = Read-Host ('   ' + $what + ' (type the folder)')
        if ($typed) { return $typed.Trim('"', ' ') }
        return $null
    }
}

# Runs one of OpenSmash's Python tools in setup\opensmash; its lines are shown and go into the setup's log.
# -Direct: straight into this window instead (a tool that asks something: its question has no line end yet).
function Invoke-OpenSmash([string[]]$arguments, [switch]$Direct) {
    $env:SMASH_PORTABLE = '1'        # (OpenSmash's build_game.py: no Discord files; tools\std_plugins.py: ARCropolis from the kit)
    $env:PYTHONUNBUFFERED = '1'
    $env:PYTHONIOENCODING = 'utf-8'
    $quoted = ($arguments | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' '
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $env:ComSpec
    $psi.Arguments = '/c ""{0}" {1} 2>&1"' -f $Py, $quoted   # (through cmd: Python's error lines arrive in order with the rest)
    $psi.WorkingDirectory = $Setup
    $psi.UseShellExecute = $false
    if (-not $Direct) {
        $psi.RedirectStandardOutput = $true
        $psi.StandardOutputEncoding = New-Object Text.UTF8Encoding $false
    }
    Write-LogLine ('   > python ' + $quoted)
    $proc = [Diagnostics.Process]::Start($psi)
    if (-not $Direct) {
        while ($null -ne ($line = $proc.StandardOutput.ReadLine())) {
            Write-Host ('   ' + $line)
            Write-LogLine ('   ' + $line)
        }
    }
    $proc.WaitForExit()
    return $proc.ExitCode
}

function Get-SavedFolder([string]$key) {
    $saved = Join-Path $Setup 'dump\build_folders.txt'
    if (-not (Test-Path -LiteralPath $saved)) { return $null }
    $line = Get-Content -LiteralPath $saved | Where-Object { $_ -like ($key + '=*') } | Select-Object -First 1
    if ($line) { return $line.Substring($key.Length + 1) }
    return $null
}

Show-Header 'Setup' @(
    'Makes the game from YOUR copy of it, once.',
    'Needs: the game, its 13.0.5 update and your keys',
    '(prod.keys and title.keys). DLC is optional.',
    'Takes 30 minutes to a few hours; the PC stays usable.'
)

# ---- 1. this PC and the kit ----------------------------------------------------------------------------------------
Write-Section 1 $steps 'Checking this PC and the kit'
$os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
if ($os) {
    if ($os.OSArchitecture -notmatch '64') { Stop-WithFailure ("Windows: {0} is not 64-bit" -f $os.Caption) 'The game needs 64-bit Windows 10 or 11.' }
    Write-Status 'ok' ("Windows: {0} ({1}, build {2})" -f $os.Caption.Trim(), $os.OSArchitecture, $os.BuildNumber)
}
$cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
if ($cpu) { Write-Status 'ok' ("Processor: {0} ({1} threads)" -f $cpu.Name.Trim(), $cpu.NumberOfLogicalProcessors) }
$cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
if ($cs) {
    $ramGB = $cs.TotalPhysicalMemory / 1GB
    if ($ramGB -lt 7.5) { Write-Status 'warn' ("Memory: {0:N1} GB (the build is slow with less than 8 GB)" -f $ramGB) }
    else { Write-Status 'ok' ("Memory: {0:N1} GB" -f $ramGB) }
}
foreach ($need in @($Py, (Join-Path $Setup 'deps\llvm\bin\clang-cl.exe'), (Join-Path $Setup 'tools\build_game.py'), (Join-Path $Setup 'runtime'))) {
    if (-not (Test-Path -LiteralPath $need)) { Stop-WithFailure ('The kit is incomplete: ' + $need.Substring($Root.Length + 1) + ' is missing') 'Download Smash Portable again and unzip all of it.' }
}
Write-Status 'ok' ("Kit: OpenSmash's source with Python, LLVM and SDL3 ({0})" -f (Get-Content -LiteralPath (Join-Path $Root 'tools\source_version.txt') -TotalCount 2 | Select-Object -Last 1))
$tar = Join-Path $env:SystemRoot 'System32\tar.exe'
if (-not (Test-Path -LiteralPath $tar)) { Stop-WithFailure 'tar.exe not found' 'It comes with Windows 10 (1803) and later.' }
$drive = Get-PSDrive -Name $Root.Substring(0, 1) -ErrorAction SilentlyContinue
$builtGB = 0
foreach ($d in (Join-Path $Setup 'dump'), (Join-Path $Setup 'build')) {
    if (Test-Path -LiteralPath $d) { $builtGB += (Get-ChildItem -LiteralPath $d -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum / 1GB }
}
if ($drive) {
    $freeGB = $drive.Free / 1GB
    $stillGB = [math]::Max(5, $needGB - $builtGB)
    if ($freeGB -lt $stillGB) { Stop-WithFailure ("Free space on {0}: {1:N0} GB, about {2:N0} GB needed" -f $drive.Name, $freeGB, $stillGB) 'Make room on that drive, or unzip Smash Portable onto a drive with more room (and copy the finished folder to a stick afterwards).' }
    Write-Status 'ok' ("Free space on {0}: {1:N0} GB (about {2:N0} GB needed; the finished folder is about 22 GB)" -f $drive.Name, $freeGB, $stillGB)
}

# ---- 2. your game files --------------------------------------------------------------------------------------------
Write-Section 2 $steps 'Your game files'
if (-not $Game) { $Game = Get-SavedFolder 'game' }
if (-not $Game -or -not (Test-Path -LiteralPath $Game)) {
    Write-Status 'info' 'Choose the folder with your Smash Ultimate files (a window opens).'
    Write-Host '          In it: the game (.nsp or .xci), its 13.0.5 update (.nsp) and your DLC (.nsp), loose or in' -ForegroundColor Gray
    Write-Host '          folders of their own (for example Game, Update, DLC), and best also a "keys" folder.' -ForegroundColor Gray
    $Game = Select-Folder 'The folder with your Super Smash Bros. Ultimate files (game, 13.0.5 update, DLC)'
    if (-not $Game) { Stop-WithFailure 'No folder chosen' }
}
$packages = @(Get-ChildItem -LiteralPath $Game -Recurse -File -Include '*.nsp', '*.xci', '*.nsz', '*.xcz', '*.nca' -ErrorAction SilentlyContinue)
if (-not $packages.Count) { Stop-WithFailure ('No game files (.nsp, .xci, .nca) in ' + $Game) 'Choose the folder that holds the game and its 13.0.5 update.' }
Write-Status 'ok' ("Game files: {0} ({1} packages, {2:N1} GB)" -f $Game, $packages.Count, (($packages | Measure-Object Length -Sum).Sum / 1GB))
if (-not $Keys) { $Keys = Get-SavedFolder 'keys' }
if (-not $Keys -or -not (Test-Path -LiteralPath (Join-Path $Keys 'prod.keys'))) {
    $Keys = $null
    foreach ($c in @((Join-Path $Game 'keys'), $Game, (Split-Path -Parent $Game), (Join-Path $env:APPDATA 'yuzu\keys'),
                     (Join-Path $env:APPDATA 'suyu\keys'), (Join-Path $env:APPDATA 'eden\keys'), (Join-Path $env:APPDATA 'Ryujinx\system'))) {
        if ($c -and (Test-Path -LiteralPath (Join-Path $c 'prod.keys'))) { $Keys = $c; break }
    }
}
if (-not $Keys) {
    Write-Status 'info' 'Your keys were not found next to the game files: choose the folder with prod.keys and title.keys.'
    $Keys = Select-Folder 'The folder with your keys (prod.keys and title.keys)'
    if (-not $Keys -or -not (Test-Path -LiteralPath (Join-Path $Keys 'prod.keys'))) { Stop-WithFailure 'No prod.keys in the folder chosen' 'The keys come from your own Switch (dumped with Lockpick_RCM).' }
}
Write-Status 'ok' ('Keys: ' + $Keys)
if (-not (Test-Path -LiteralPath (Join-Path $Keys 'title.keys'))) { Write-Status 'warn' 'title.keys is not there: a game or DLC bought digitally may not open without it' }
Write-Status 'info' 'Your game files and keys stay where they are; nothing of them leaves this PC.'

# ---- 3. the compiler's Microsoft part ------------------------------------------------------------------------------
Write-Section 3 $steps "The compiler's Microsoft part"
if (Test-Path -LiteralPath (Join-Path $Setup 'deps\msvc\windowsmash.json')) {
    Write-Status 'skip' 'Already there: setup\opensmash\deps\msvc'
} else {
    Write-Status 'info' "The compiler needs Microsoft's C runtime and Windows SDK (about 300 MB download)."
    Write-Status 'info' 'Their license does not allow passing them on, so they come straight from Microsoft, once.'
    Write-Status 'info' 'Below, read the license (the address shown) and answer y to accept it.'
    Write-Host ''
    $code = Invoke-OpenSmash @('tools\msvc_deps.py', 'install') -Direct
    if ($code -eq 2) { Stop-WithFailure "Microsoft's license was not accepted: nothing was downloaded" 'Without these files the game cannot be built.' }
    if ($code) { Stop-WithFailure "The Microsoft part could not be downloaded (see above)" 'Check the internet connection, then start Start.bat again.' }
    Write-Status 'ok' "Microsoft's C runtime and Windows SDK: setup\opensmash\deps\msvc"
}

# ---- 4. the build --------------------------------------------------------------------------------------------------
Write-Section 4 $steps 'Building the game (30 minutes to a few hours)'
Write-Status 'info' 'OpenSmash builds the game from your files now. You can keep using the PC; closing this window stops it,'
Write-Status 'info' 'and the next Start.bat carries on where it stopped.'
Write-Host ''
$watch = [Diagnostics.Stopwatch]::StartNew()
$code = Invoke-OpenSmash @('tools\build_game.py', '--game', $Game, '--keys', $Keys, '--no-firmware', '--std-plugins', '--no-input')
if ($code -or -not (Test-Path -LiteralPath (Join-Path $Setup 'build\ssbu.exe'))) { Stop-WithFailure 'The build stopped (see above)' 'The lines above say why. Start Start.bat again to carry on.' }
Write-Status 'ok' ("Game program built: {0}" -f (Format-Time $watch.Elapsed.TotalSeconds))

# ---- 5. the shaders ------------------------------------------------------------------------------------------------
Write-Section 5 $steps "Compiling the game's shaders ahead of time"
$aotDone = Join-Path $Setup 'dump\shadercache\.smash-portable-aot-done'
if (Test-Path -LiteralPath $aotDone) {
    Write-Status 'skip' 'Already done'
} else {
    Write-Status 'info' 'So that effects do not stutter the first time they appear: half an hour to two hours.'
    Write-Host ''
    # (not its pass that builds the graphics driver's pipelines: the driver keeps them by the program's path, which
    # changes in step 6, and Prepare Shaders.bat builds them on each PC; on NVIDIA that pass even crashed the driver's
    # compiler once in a test, 2026-11-28)
    $env:SSBU_SHADER_WARM = '0'
    $code = Invoke-OpenSmash @('tools\shader_aot.py')
    if ($code) { Write-Status 'warn' 'Not every shader was compiled (see above): the game compiles the rest while you play' }
    else {
        [IO.File]::WriteAllText($aotDone, 'shader_aot.py finished ' + (Get-Date -Format 'yyyy-MM-dd HH:mm') + "`r`n")
        Write-Status 'ok' 'Shaders compiled'
    }
}

# ---- 6. into this folder -------------------------------------------------------------------------------------------
Write-Section 6 $steps 'Putting it into this folder'
function Move-Into([string]$from, [string]$to) {
    if (-not (Test-Path -LiteralPath $from)) { return }
    if (-not (Test-Path -LiteralPath $to)) {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
        Move-Item -LiteralPath $from -Destination $to   # (the same drive: a rename, however big)
        return
    }
    if ((Get-Item -LiteralPath $from).PSIsContainer) {
        foreach ($c in Get-ChildItem -LiteralPath $from -Force) { Move-Into $c.FullName (Join-Path $to $c.Name) }
        Remove-Item -LiteralPath $from -Recurse -Force -ErrorAction SilentlyContinue
    } else {
        Move-Item -LiteralPath $from -Destination $to -Force
    }
}
function Copy-Into([string]$from, [string]$to) {
    if (-not (Test-Path -LiteralPath $from)) { return }
    & robocopy $from $to /E /NFL /NDL /NJH /NJS /NP /R:1 /W:1 | Out-Null
}

# the shaders packed for Prepare Shaders.bat (this PC's own pipeline caches left out)
$cache = Join-Path $Setup 'dump\shadercache'
$pack = Join-Path $Root 'shader\shadercache.tgz'
if (-not (Test-Path -LiteralPath $pack) -and (Test-Path -LiteralPath $cache)) {
    New-Item -ItemType Directory -Force -Path (Join-Path $Root 'shader') | Out-Null
    Write-Status 'run' 'Packing the shaders (shader\shadercache.tgz)'
    $partPack = $pack + '.partial'
    & $tar -czf $partPack -C $cache --exclude 'nvidia' --exclude 'nvidia/*' --exclude 'vulkan_*_*' --exclude 'vulkan_auto_trial.txt' `
        --exclude 'prepare_tries.txt' --exclude '*.lock' --exclude '.smash-portable-aot-done' .
    if ($LASTEXITCODE) { Stop-WithFailure 'The shaders could not be packed' }
    $entries = @(& $tar -tzf $partPack).Count
    Move-Item -LiteralPath $partPack -Destination $pack -Force
    [IO.File]::WriteAllText((Join-Path $Root 'shader\shadercache.count'), "$entries`r`n")
    Write-Status 'ok' ("Shaders packed: {0:N0} files, {1:N0} MB" -f ($entries - 1), ((Get-Item -LiteralPath $pack).Length / 1MB))
}

# the game data; the ARCropolis files the kit brought stay in the kit as well (for a setup again)
$arcKit = Join-Path $Setup 'dump\skyline\sd\ultimate\arcropolis\resources'
$arcKeep = Join-Path $env:TEMP ('smash-portable-arcropolis-' + [guid]::NewGuid().ToString('N'))
Copy-Into $arcKit $arcKeep
Move-Into (Join-Path $Setup 'dump') (Join-Path $Root 'dump')
Copy-Into $arcKeep $arcKit
Remove-Item -LiteralPath $arcKeep -Recurse -Force -ErrorAction SilentlyContinue
Write-Status 'ok' ("Game data: dump ({0:N1} GB)" -f ((Get-ChildItem -LiteralPath (Join-Path $Root 'dump') -Recurse -File -Force | Measure-Object Length -Sum).Sum / 1GB))

# what the game reads beside its data, as OpenSmash has it
foreach ($d in 'media', 'locales', 'skyline', 'third_party\fonts_open') { Copy-Into (Join-Path $Setup $d) (Join-Path $Root $d) }
Copy-Item -LiteralPath (Join-Path $Setup 'version.txt') -Destination (Join-Path $Root 'version.txt') -Force -ErrorAction SilentlyContinue

# the game program and what it loads; ssbu.exe last, since its being there means "set up"
$sb = Join-Path $Setup 'build'
$rb = Join-Path $Root 'build'
New-Item -ItemType Directory -Force -Path $rb | Out-Null
foreach ($d in 'plugins', 'codecs', 'cache', 'checks') { Move-Into (Join-Path $sb $d) (Join-Path $rb $d) }
foreach ($f in Get-ChildItem -LiteralPath $sb -File -Filter 'image-*.img') { Move-Item -LiteralPath $f.FullName -Destination (Join-Path $rb $f.Name) -Force }
foreach ($n in 'SDL3.dll', 'shaderaot.exe', 'isa.txt', 'imports.unresolved.txt') { Move-Into (Join-Path $sb $n) (Join-Path $rb $n) }
foreach ($n in 'ssbu_glslang.dll', 'ssbu_glslang.key') { Copy-Item -LiteralPath (Join-Path $sb $n) -Destination $rb -Force -ErrorAction SilentlyContinue }
foreach ($n in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {   # (Vulkan's shader translator needs them; most PCs have them)
    $sys = Join-Path $env:SystemRoot "System32\$n"
    if (Test-Path -LiteralPath $sys) { Copy-Item -LiteralPath $sys -Destination $rb -Force }
}
Move-Item -LiteralPath (Join-Path $sb 'ssbu.exe') -Destination $GameExe -Force
Write-Status 'ok' ("Game program: build\ssbu.exe ({0:N0} MB)" -f ((Get-Item -LiteralPath $GameExe).Length / 1MB))

# what the build no longer needs (the kit and the Microsoft part stay, for a setup again)
foreach ($c in Get-ChildItem -LiteralPath $sb -Force) {
    if ($c.Name -notin 'ssbu_glslang.dll', 'ssbu_glslang.key') { Remove-Item -LiteralPath $c.FullName -Recurse -Force -ErrorAction SilentlyContinue }
}
Remove-Item -LiteralPath (Join-Path $Setup 'deps\downloads') -Recurse -Force -ErrorAction SilentlyContinue
foreach ($d in 'config', 'mods', 'reports', 'save', 'screenshots', 'cache') {   # (made by a game started in the kit)
    Remove-Item -LiteralPath (Join-Path $Setup $d) -Recurse -Force -ErrorAction SilentlyContinue
}
Remove-Item -LiteralPath (Join-Path $Setup 'version.txt') -Force -ErrorAction SilentlyContinue
$setupDir = Get-Item -LiteralPath (Join-Path $Root 'setup') -Force
$setupDir.Attributes = $setupDir.Attributes -bor [IO.FileAttributes]::Hidden
Update-DataPaths
Write-Status 'ok' 'Build files removed; the setup folder is hidden now'

Show-Done @('Smash Portable is set up. The game starts now.',
            'Tip: run Prepare Shaders.bat once on each PC you play on.',
            'The folder can be copied to a stick or another PC as it is.')
Stop-RunLog
if (-not $NoPause) { Start-Sleep -Seconds 5 }
