# Shared by start.ps1, shaders_prepare.ps1 and shaders_remove.ps1 (dot-sourced): the folder's paths, the renderer
# choice per graphics card, and the console display (header with the Smash emblem, status lines, progress bars).

$Root       = Split-Path -Parent $PSScriptRoot
$Modules    = Join-Path $Root 'dump\modules'
$GameExe    = Join-Path $Root 'build\ssbu.exe'
$LocalBase  = Join-Path $env:LOCALAPPDATA 'SmashPortable'
$LocalCache = Join-Path $LocalBase 'shadercache'

# ---- paths -------------------------------------------------------------------------------------------------------
# Points the files that name the game data at where this folder is now (it may have moved to another drive or PC).
function Update-DataPaths {
    $utf8 = New-Object Text.UTF8Encoding $false
    foreach ($name in 'romfs.cfg', 'romfs_base.cfg', 'romfs_vanilla.cfg') {
        $f = Join-Path $Modules $name
        if (-not (Test-Path -LiteralPath $f)) { continue }
        $old = [IO.File]::ReadAllText($f)
        $new = [regex]::Replace($old, '(?m)^[^\r\n]*?[\\/]dump[\\/]modules[\\/]', { param($m) $Modules + '\' })
        if ($new -ne $old) { [IO.File]::WriteAllText($f, $new, $utf8) }
    }
}

function Test-GameRunning {
    return [bool](Get-Process ssbu -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $GameExe })
}

# ---- graphics card -----------------------------------------------------------------------------------------------
# The cards in this PC, with their PCI vendor and device ids.
function Get-GraphicsCards {
    # (only real cards on the PCI bus: screen readers' and remote desktops' virtual display drivers have no ids)
    @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.PNPDeviceID -match 'VEN_([0-9A-F]{4})&DEV_([0-9A-F]{4})') {
            [pscustomobject]@{ Name = $_.Name; Vendor = $Matches[1]; Device = $Matches[2]; Driver = $_.DriverVersion }
        }
    })
}

# The renderer this folder uses on this PC, and why (start.ps1 passes it on as SSBU_RENDERER):
# - NVIDIA RTX 50 series: Direct3D 11 (Vulkan crashed in the NVIDIA driver on an RTX 5070 Ti).
# - Intel only: Vulkan, always (Direct3D 11 on Intel draws menus and stages black or wrong; forced, so that a
#   Vulkan crash does not switch the next start to Direct3D 11).
# - Everything else: auto (Vulkan, Direct3D 11 if Vulkan cannot start).
# Vulkan's warm start makes the listed pipelines ahead at every game start, until the game has grown by a budget
# (SSBU_SHADER_PREWARM_MB; the game's own default is a third of the PC's memory). With every pipeline built ahead
# (Prepare ALL Shaders) they all come out of the cache at once: on a 16 GB laptop with Intel graphics that used up
# the memory and the whole PC froze (2026-11-28). The budget here is what the memory free at the start leaves over:
# the game itself (about 5 GB), the pipeline cache twice (the driver's copy, and its export when it is saved) and
# 1.5 GB to spare. A pipeline left out is made at its first use instead, out of the pipeline cache: a moment, no compile.
function Set-WarmBudget([string]$cacheDir) {
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $totalMB = [long]($os.TotalVisibleMemorySize / 1024)
        $freeMB = [long]($os.FreePhysicalMemory / 1024)
    } catch { return 'default' }
    $cacheMB = 0L
    $capped = $false
    $exeTime = (Get-Item -LiteralPath $GameExe).LastWriteTime
    foreach ($f in Get-ChildItem -LiteralPath $cacheDir -File -ErrorAction SilentlyContinue) {
        if ($f.Name -match '^vulkan_[0-9a-f]{4}_[0-9a-f]{4}\.pipelines$') { $cacheMB = [math]::Max($cacheMB, [long]($f.Length / 1MB)) }
        if ($f.Name -match '^vulkan_[0-9a-f]{4}_[0-9a-f]{4}\.warm\.capped$') {
            # (the game writes it after a graphics driver crash during a warm start, and from then on warms only a little.
            #  One older than this game program came from the crash while saving the cache, which the program fixes: it goes.)
            if ($f.LastWriteTime -lt $exeTime) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue } else { $capped = $true }
        }
    }
    if ($capped) { return 'capped' }   # (the game's own small budget then)
    $budget = $freeMB - 5000 - 2 * $cacheMB - 1500
    $max = [long]($totalMB / 3)
    if ($budget -gt $max) { $budget = $max }
    if ($budget -lt 320) { $budget = 320 }
    $env:SSBU_SHADER_PREWARM_MB = [string]$budget
    return ('{0}MB(free={1}MB,cache={2}MB)' -f $budget, $freeMB, $cacheMB)
}

# Before a start: the last start's log (build\play.log) moves into the hidden folder build\_previous_logs, named after
# when that start ended, so a crash or freeze log is not overwritten by the next start. The newest 5 are kept there.
function Move-OldPlayLog([string]$buildDir, [int]$keep = 5) {
    $playLog = Join-Path $buildDir 'play.log'
    if (-not (Test-Path -LiteralPath $playLog)) { return 0 }
    $oldDir = Join-Path $buildDir '_previous_logs'
    $dir = New-Item -ItemType Directory -Force -Path $oldDir
    $dir.Attributes = $dir.Attributes -bor [IO.FileAttributes]::Hidden
    $ended = (Get-Item -LiteralPath $playLog).LastWriteTime
    Move-Item -LiteralPath $playLog -Destination (Join-Path $oldDir ('play_{0:yyyy-MM-dd_HH-mm-ss}.log' -f $ended)) -Force
    $old = @(Get-ChildItem -LiteralPath $oldDir -Filter 'play_*.log' -File -Force | Sort-Object Name -Descending)
    $old | Select-Object -Skip $keep | Remove-Item -Force
    return [Math]::Min($old.Count, $keep)
}

function Get-RendererChoice($cards) {
    $names = @($cards | ForEach-Object { $_.Name })
    # (SMASH_PORTABLE_RENDERER=vulkan or direct3d11: a test override of the choice below)
    if ($env:SMASH_PORTABLE_RENDERER -eq 'vulkan') { return [pscustomobject]@{ Env = 'vulkan'; Vulkan = $true; Why = 'Vulkan (SMASH_PORTABLE_RENDERER)' } }
    if ($env:SMASH_PORTABLE_RENDERER -eq 'direct3d11') { return [pscustomobject]@{ Env = 'direct3d11'; Vulkan = $false; Why = 'Direct3D 11 (SMASH_PORTABLE_RENDERER)' } }
    if ($names -match 'RTX\s*50\d\d') { return [pscustomobject]@{ Env = 'direct3d11'; Vulkan = $false; Why = 'NVIDIA RTX 50 series: Direct3D 11' } }
    $dedicated = [bool]($names -match 'NVIDIA|Radeon')
    if (($names -match 'Intel') -and -not $dedicated) { return [pscustomobject]@{ Env = 'vulkan'; Vulkan = $true; Why = 'Intel graphics: Vulkan (draws right on Intel)' } }
    return [pscustomobject]@{ Env = ''; Vulkan = $true; Why = 'auto: Vulkan (Direct3D 11 if Vulkan cannot start)' }
}

# ---- pipeline lists (see shaders_prepare.ps1, step 5) ------------------------------------------------------------
# While Prepare Shaders builds pipelines in chunks, this PC's own lists (shadercache\vulkan_<vendor>_<device>.warm) are
# kept aside in SmashPortable\list_backup. A run that was closed half-way leaves them there: put them back.
$ListBackup = Join-Path $LocalBase 'list_backup'
function Restore-WarmLists {
    if (-not (Test-Path -LiteralPath $ListBackup)) { return $false }
    # (a list in the cache now is the chunk the interrupted run was building, not this PC's own: it goes)
    Get-ChildItem -LiteralPath $LocalCache -Filter 'vulkan_*_*.warm' -File -ErrorAction SilentlyContinue | Remove-Item -Force
    foreach ($f in Get-ChildItem -LiteralPath $ListBackup -File) {
        Move-Item -LiteralPath $f.FullName -Destination (Join-Path $LocalCache $f.Name) -Force
    }
    Remove-Item -LiteralPath $ListBackup -Recurse -Force
    return $true
}

# A child process that ends together with this script (also when its window is closed): a Windows job object
# with "kill on close". Without it, the hidden game would go on running after the window was closed.
function Add-ToKillJob([Diagnostics.Process]$proc) {
    try {
        if (-not ('SmashPortableJob' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class SmashPortableJob {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr attributes, string name);
    [DllImport("kernel32.dll")] static extern bool SetInformationJobObject(IntPtr job, int infoClass, IntPtr info, uint length);
    [DllImport("kernel32.dll")] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [StructLayout(LayoutKind.Sequential)] struct Basic { public long UserTime, JobUserTime; public uint LimitFlags; public UIntPtr MinWs, MaxWs; public uint ActiveLimit; public UIntPtr Affinity; public uint Priority, Scheduling; }
    [StructLayout(LayoutKind.Sequential)] struct Io { public ulong R, W, O, RB, WB, OB; }
    [StructLayout(LayoutKind.Sequential)] struct Extended { public Basic BasicInfo; public Io IoInfo; public UIntPtr ProcessMemory, JobMemory, PeakProcess, PeakJob; }
    static IntPtr job = IntPtr.Zero;
    public static bool Add(IntPtr process) {
        if (job == IntPtr.Zero) {
            job = CreateJobObject(IntPtr.Zero, null);
            Extended info = new Extended();
            info.BasicInfo.LimitFlags = 0x2000;   // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
            int length = Marshal.SizeOf(typeof(Extended));
            IntPtr p = Marshal.AllocHGlobal(length);
            Marshal.StructureToPtr(info, p, false);
            SetInformationJobObject(job, 9, p, (uint)length);   // JobObjectExtendedLimitInformation
            Marshal.FreeHGlobal(p);
        }
        return AssignProcessToJobObject(job, process);
    }
}
'@
        }
        return [SmashPortableJob]::Add($proc.Handle)
    } catch { return $false }
}

# ---- controllers -------------------------------------------------------------------------------------------------
# The game controllers plugged in or paired now: HID game controllers (Bluetooth Xbox, PlayStation, Switch Pro, most
# others) and wired Xbox pads (their own driver classes). A GameCube adapter counts once, however many pads it has.
function Get-ControllerCount {
    $hid = @(Get-PnpDevice -PresentOnly -Class HIDClass -ErrorAction SilentlyContinue |
             Where-Object { $_.Status -eq 'OK' -and $_.FriendlyName -match 'game ?controller|gamecontroller|Gamecontroller' })
    $xbox = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
              Where-Object { $_.Status -eq 'OK' -and $_.Class -match '^(XnaComposite|XboxComposite)$' })
    return $hid.Count + $xbox.Count
}

# Sets controllers.ini's keyboard_player. portable.ini's keyboard_player = auto (the default): the keyboard is the
# player after the controllers plugged in at the start (1 with none), so it never shares a player with a controller.
function Set-KeyboardPlayer {
    $want = Get-PortableSetting 'keyboard_player' 'auto'
    if ($want -match '^[0-8]$') { $kp = [int]$want }
    else { $n = Get-ControllerCount; $kp = if ($n -ge 1) { [math]::Min(8, $n + 1) } else { 1 } }
    $ini = Join-Path $Root 'config\controllers.ini'
    if (-not (Test-Path -LiteralPath $ini)) { return $kp }
    $lines = [IO.File]::ReadAllLines($ini)
    $changed = $false
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*keyboard_player\s*=' -and $lines[$i] -ne "keyboard_player = $kp") { $lines[$i] = "keyboard_player = $kp"; $changed = $true }
    }
    if ($changed) { [IO.File]::WriteAllLines($ini, $lines, (New-Object Text.UTF8Encoding $false)) }
    return $kp
}

# ---- portable.ini ------------------------------------------------------------------------------------------------
function Get-PortableSetting([string]$key, [string]$default) {
    $ini = Join-Path $Root 'config\portable.ini'
    if (Test-Path -LiteralPath $ini) {
        foreach ($line in Get-Content -LiteralPath $ini) {
            if ($line -match ('^\s*' + [regex]::Escape($key) + '\s*=\s*(.*?)\s*$')) { return $Matches[1] }
        }
    }
    return $default
}

# ---- logs on the stick (reports\) --------------------------------------------------------------------------------
# What Prepare Shaders and Remove Shaders print is copied to reports\<name>_<date>.log, and every start adds a line to
# reports\starts.log: the state of this PC's prepared shaders, so a problem on another PC can be read afterwards.
$Reports = Join-Path $Root 'reports'
function Start-RunLog([string]$name) {
    try {
        New-Item -ItemType Directory -Force -Path $Reports | Out-Null
        # (keep the newest 20 of each kind)
        Get-ChildItem -LiteralPath $Reports -Filter ($name + '_*.log') -File | Sort-Object LastWriteTime -Descending | Select-Object -Skip 20 | Remove-Item -Force
        $Script:RunLog = Join-Path $Reports ('{0}_{1}.log' -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss'))
        [IO.File]::WriteAllText($Script:RunLog, ('{0}  {1}  (folder {2})' -f $name, (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Root) + "`r`n")
    } catch { $Script:RunLog = $null }
}
function Write-LogLine([string]$text) {
    if ($Script:RunLog) { try { [IO.File]::AppendAllText($Script:RunLog, $text + "`r`n") } catch { } }
}
function Stop-RunLog { if ($Script:RunLog) { Write-LogLine ('end  ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')); $Script:RunLog = $null } }

# The state of this PC's prepared shaders and pipelines, in one line (starts.log, and the prepare logs).
function Get-CacheState {
    $parts = @()
    $parts += 'shaders=' + $(if (Test-Path -LiteralPath (Join-Path $LocalCache 'vulkan_ready.txt')) { 'ready' } else { 'none' })
    foreach ($f in Get-ChildItem -LiteralPath $LocalCache -Filter 'vulkan_*_*.pipelines' -File -ErrorAction SilentlyContinue) {
        $parts += ('{0}={1:N0}MB' -f $f.BaseName, ($f.Length / 1MB))
    }
    $doneFile = Join-Path $LocalBase 'pipelines_done.txt'
    if (Test-Path -LiteralPath $doneFile) { $parts += ('built={0}' -f ((Get-Content -LiteralPath $doneFile).Count - 1)) }
    if (Test-Path -LiteralPath $ListBackup) { $parts += 'lists=aside' }
    return ($parts -join ' ')
}

# ---- display -----------------------------------------------------------------------------------------------------
$Script:BarWidth = 40

# The header: the title on the left, the Smash emblem on the right in rainbow colours (left out in a narrow window).
function Show-Header([string]$title, [string[]]$about) {
    $text = @(
        ' ============================================================',
        ('   SMASH PORTABLE  -  ' + $title),
        ' ============================================================',
        ''
    )
    foreach ($a in $about) { $text += ('   ' + $a) }
    while ($text.Count -lt 13) { $text += '' }
    $text[11] = '   Super Smash Bros. Ultimate 13.0.5 - offline build'
    # The emblem: a circle cut by a thick vertical bar left of the middle and a thin horizontal bar below it.
    # (round in a console: rows are about 2.2 times as tall as a character is wide)
    $emblem = @(
        '             ++++++++++          ',
        '       ++    ##########+++       ',
        '     ++##    #############++     ',
        '   ++####    ###############++   ',
        '  ++#####    ################++  ',
        '  ++#####    ################++  ',
        '  ++#####    ################++  ',
        '  ++#####    ################++  ',
        '                                 ',
        '   ++####    ###############++   ',
        '     ++##    #############++     ',
        '       ++    ##########+++       ',
        '             ++++++++++          '
    )
    $emblemColor = @('Red', 'Red', 'DarkYellow', 'DarkYellow', 'Yellow', 'Yellow', 'Green', 'Green', 'Green', 'Cyan', 'Blue', 'Magenta', 'Magenta')
    $width = 120
    try { $width = [Console]::WindowWidth } catch { }
    Write-Host ''
    for ($i = 0; $i -lt 13; $i++) {
        $color = if ($i -lt 3) { 'Cyan' } elseif ($i -eq 11) { 'DarkGray' } else { 'Gray' }
        if ($width -ge 102) {
            Write-Host ($text[$i].PadRight(64)) -ForegroundColor $color -NoNewline
            Write-Host $emblem[$i] -ForegroundColor $emblemColor[$i]
        } elseif ($text[$i]) {
            Write-Host $text[$i] -ForegroundColor $color
        }
    }
}

# A section heading: "--- [2/5] Unpacking the shaders ----------".
function Write-Section([int]$n, [int]$total, [string]$title) {
    Write-Host ''
    $head = (' --- [{0}/{1}] {2} ' -f $n, $total, $title)
    Write-Host ($head.PadRight(78, '-')) -ForegroundColor Cyan
    Write-LogLine ''
    Write-LogLine $head.TrimEnd()
}

# A status line in the style of a Linux boot: "[ OK ] text", "[ INFO ] ...", "[ WARN ] ...", "[ SKIP ] ...",
# "[ FAILED ] ...". One space inside each bracket; the text after the tag starts in the same column on every line.
function Write-Status([string]$kind, [string]$text) {
    $tag = switch ($kind) {
        'ok'   { @('OK', 'Green') }
        'info' { @('INFO', 'Cyan') }
        'warn' { @('WARN', 'Yellow') }
        'skip' { @('SKIP', 'DarkYellow') }
        'fail' { @('FAILED', 'Red') }
        default { @('....', 'Gray') }
    }
    $pad = ' ' * (7 - $tag[0].Length)   # ("[ FAILED ]" is the widest: the text starts after it and one space)
    Write-Host ' [ ' -NoNewline
    Write-Host $tag[0] -ForegroundColor $tag[1] -NoNewline
    Write-Host (' ]' + $pad + $text)
    Write-LogLine (' [ ' + $tag[0] + ' ]' + $pad + $text)
}

# Stops with a red FAILED line and the reason.
function Stop-WithFailure([string]$text, [string]$hint) {
    Write-Status 'fail' $text
    if ($hint) { Write-Host ('          ' + $hint) -ForegroundColor Yellow; Write-LogLine ('          ' + $hint) }
    Write-Host ''
    Write-Host ' Stopped. Nothing on this PC was left half-done.' -ForegroundColor Red
    Write-Host ''
    Stop-RunLog
    exit 1
}

function Format-Time([double]$s) {
    if ($s -lt 0 -or [double]::IsInfinity($s) -or [double]::IsNaN($s)) { return '--:--' }
    $t = [TimeSpan]::FromSeconds([math]::Round($s))
    if ($t.TotalHours -ge 1) { return $t.ToString('h\:mm\:ss') }
    return $t.ToString('m\:ss')
}

# One progress line, redrawn in place: "         [#####-----]  45.2 %   60,071 / 132,905 files   1:09 left".
# $base: how much of $done was there before this run (left out of the speed, so the time left stays right).
function Write-Bar([long]$done, [long]$total, [double]$elapsed, [string]$unit, [long]$base = 0) {
    $frac = if ($total -gt 0) { [math]::Min(1.0, $done / $total) } else { 0 }
    $fill = [int][math]::Floor($frac * $Script:BarWidth)
    $bar  = ('#' * $fill) + ('-' * ($Script:BarWidth - $fill))
    $left = if ($done - $base -gt 0) { $elapsed / ($done - $base) * ($total - $done) } else { -1 }
    $line = ("          [{0}] {1,5:N1} %  {2,7:N0} / {3:N0} {4}  {5} left " -f $bar, ($frac * 100), $done, $total, $unit, (Format-Time $left))
    [Console]::Write("`r" + $line)
}

function Show-Done([string[]]$lines) {
    Write-Host ''
    Write-Host ' ============================================================' -ForegroundColor Green
    foreach ($l in $lines) { Write-Host ('   ' + $l) -ForegroundColor Green; Write-LogLine ('   ' + $l) }
    Write-Host ' ============================================================' -ForegroundColor Green
    Write-Host ''
}
