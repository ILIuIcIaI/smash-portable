# Prepare Shaders: gets this PC ready so the game builds as little as possible while you play.
#   1. Checks this PC (Windows, processor, memory, graphics card, power, the tools needed).
#   2. Checks the game files and points them at where this folder is now.
#   3. Unpacks the ready-made shaders (shader\shadercache.tgz) to %LOCALAPPDATA%\SmashPortable\shadercache:
#      this PC's internal drive reads them much faster than the stick. Unpacked into a ".partial" folder first and
#      renamed only once complete, so a closed window leaves nothing half-done.
#   4. Verifies them.
#   5. Vulkan only: builds this graphics card's pipelines ahead of time. The game is started without a window
#      (SSBU_VK_WARM_ONLY=1, SSBU_HEADLESS=1) and builds every pipeline it has listed from earlier play on this PC,
#      then ends. The list fills while you play, so running this again after a few matches builds more.
# -All (Prepare ALL Shaders.bat): step 5 builds every pipeline OpenSmash knows, not only the ones played on this PC:
#      also the shipped list, media\vulkan_pipelines.warm (about 18,000 pipelines that the OpenSmash developers
#      recorded by playing every fighter on every stage, Final Smashes included). That can take an hour or more on
#      weak graphics; what is built stays built, and the game then hardly builds anything while playing.
param([switch]$All)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')
Start-RunLog ('prepare' + $(if ($All) { '_all' } else { '' }))   # (a copy of this window's lines in reports\, on the stick)

$pack    = Join-Path $Root 'shader\shadercache.tgz'
$countIn = Join-Path $Root 'shader\shadercache.count'
$partial = Join-Path $LocalBase 'shadercache.partial'
$needGB  = 6
$steps   = 5

if ($All) {
    Show-Header 'Prepare ALL Shaders' @(
        'Builds EVERYTHING ahead of time: all shaders and',
        'every graphics pipeline OpenSmash knows (every',
        'fighter, stage and Final Smash). Takes long on weak',
        'graphics - but afterwards the game runs smoothly.'
    )
} else {
    Show-Header 'Prepare Shaders' @(
        'Quick: gets this PC ready to play in a few minutes.',
        'Unpacks the shaders and builds what the game needs',
        'first (menus, every fight, what you played). The',
        'rest builds while you play.'
    )
}

# ---- 1. this PC ----------------------------------------------------------------------------------------------------
Write-Section 1 $steps 'Checking this PC'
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
    if ($ramGB -lt 7.5) { Write-Status 'warn' ("Memory: {0:N1} GB (8 GB or more recommended)" -f $ramGB) }
    else { Write-Status 'ok' ("Memory: {0:N1} GB" -f $ramGB) }
}
$cards = Get-GraphicsCards
foreach ($c in $cards) { Write-Status 'info' ("Graphics card: {0} ({1}:{2}, driver {3})" -f $c.Name, $c.Vendor, $c.Device, $c.Driver) }
$renderer = Get-RendererChoice $cards
Write-Status 'ok' ("Renderer on this PC: " + $renderer.Why)
if ($renderer.Vulkan) {
    if (Test-Path -LiteralPath (Join-Path $env:SystemRoot 'System32\vulkan-1.dll')) { Write-Status 'ok' 'Vulkan driver: vulkan-1.dll found' }
    else { Write-Status 'warn' 'Vulkan driver: vulkan-1.dll not found (update the graphics driver; the game falls back to Direct3D 11)' }
}
if (Test-Path -LiteralPath (Join-Path $Root 'build\msvcp140.dll')) { Write-Status 'ok' 'Visual C++ runtime: bundled with the game' }
else { Write-Status 'warn' 'Visual C++ runtime: not bundled (Vulkan needs it installed on this PC)' }
$battery = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $battery) { Write-Status 'ok' 'Power: no battery (desktop PC)' }
elseif ($battery.BatteryStatus -eq 2) { Write-Status 'ok' ("Power: charger plugged in (battery {0} %)" -f $battery.EstimatedChargeRemaining) }
else { Write-Status 'warn' ("Power: on battery ({0} %). Plug in the charger: on battery the game can become unplayable." -f $battery.EstimatedChargeRemaining) }
$tar = Join-Path $env:SystemRoot 'System32\tar.exe'
if (-not (Test-Path -LiteralPath $tar)) { Stop-WithFailure 'tar.exe not found' 'It comes with Windows 10 (1803) and later.' }
Write-Status 'ok' 'Unpacker: tar.exe (built into Windows)'

# ---- 2. the game files ---------------------------------------------------------------------------------------------
Write-Section 2 $steps 'Checking the game files'
Write-Status 'ok' ("Game folder: " + $Root)
if (-not (Test-Path -LiteralPath $GameExe)) { Stop-WithFailure 'Game program build\ssbu.exe is missing' }
Write-Status 'ok' ("Game program: build\ssbu.exe ({0:N0} MB)" -f ((Get-Item -LiteralPath $GameExe).Length / 1MB))
$base = Join-Path $Modules 'base-01006a800016e000.nca'
$patch = Join-Path $Modules 'romfs_patch.bin'
if (-not (Test-Path -LiteralPath $base) -or -not (Test-Path -LiteralPath $patch)) { Stop-WithFailure 'Game data in dump\modules is incomplete' }
Write-Status 'ok' ("Game data: {0:N1} GB base game + {1:N1} GB update 13.0.5" -f ((Get-Item -LiteralPath $base).Length / 1GB), ((Get-Item -LiteralPath $patch).Length / 1GB))
$dlc = 0
if (Test-Path -LiteralPath (Join-Path $Modules 'aoc.cfg')) { $dlc = @(Get-Content -LiteralPath (Join-Path $Modules 'aoc.cfg') | Where-Object { $_.Trim() -and -not $_.StartsWith('#') }).Count }
Write-Status 'ok' ("DLC: {0} add-on contents" -f $dlc)
Update-DataPaths
Write-Status 'ok' ("Data paths: pointed at drive {0}" -f $Root.Substring(0, 2))
if (Test-GameRunning) { Stop-WithFailure 'The game is running' 'Close it, then start Prepare Shaders.bat again.' }
Write-Status 'ok' 'The game is closed'
if (-not (Test-Path -LiteralPath $pack)) { Stop-WithFailure ("Shader pack missing: " + $pack) }
$total = 0L
if (Test-Path -LiteralPath $countIn) { [void][long]::TryParse((Get-Content -LiteralPath $countIn -TotalCount 1), [ref]$total) }
if ($total -le 0) { $total = 132905 }
Write-Status 'ok' ("Shader pack: shader\shadercache.tgz ({0:N0} MB, {1:N0} files)" -f ((Get-Item -LiteralPath $pack).Length / 1MB), ($total - 1))

# ---- 3. unpack -----------------------------------------------------------------------------------------------------
Write-Section 3 $steps 'Unpacking the shaders'
$already = Test-Path -LiteralPath (Join-Path $LocalCache 'vulkan_ready.txt')
if ($already) {
    Write-Status 'skip' ("Already on this PC: " + $LocalCache)
} else {
    $drive = (Get-Item -LiteralPath $env:LOCALAPPDATA).PSDrive
    $freeGB = $drive.Free / 1GB
    if ($freeGB -lt $needGB) { Stop-WithFailure ("Free space on {0}: {1:N1} GB, about {2} GB needed" -f $drive.Name, $freeGB, $needGB) 'Make some room, then run this again.' }
    Write-Status 'ok' ("Free space on {0}: {1:N1} GB (about {2} GB needed)" -f $drive.Name, $freeGB, $needGB)
    if (Test-Path -LiteralPath $partial) {
        Write-Status 'info' 'An unfinished earlier run left files: removing them first'
        Remove-Item -LiteralPath $partial -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $partial | Out-Null
    Write-Status 'run' ("Unpacking to " + $LocalCache)
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $tar
    $psi.Arguments = ('-xvzf "{0}" -C "{1}"' -f $pack, $partial)
    $psi.UseShellExecute = $false
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $proc = [Diagnostics.Process]::Start($psi)
    $done = 0L; $dxbc = 0L; $spv = 0L; $lastDraw = -1000; $lastError = ''
    Write-Bar 0 $total 0 'files'
    while ($null -ne ($line = $proc.StandardError.ReadLine())) {
        if ($line.StartsWith('x ')) {
            $done++
            if ($line.EndsWith('.dxbc')) { $dxbc++ } elseif ($line.EndsWith('.spv')) { $spv++ }
        } elseif ($line.Trim()) { $lastError = $line }
        if ($watch.ElapsedMilliseconds - $lastDraw -ge 150) { Write-Bar $done $total $watch.Elapsed.TotalSeconds 'files'; $lastDraw = $watch.ElapsedMilliseconds }
    }
    $proc.WaitForExit()
    Write-Bar $done $total $watch.Elapsed.TotalSeconds 'files'
    Write-Host ''
    if ($proc.ExitCode -ne 0) {
        Remove-Item -LiteralPath $partial -Recurse -Force -ErrorAction SilentlyContinue
        Stop-WithFailure ("tar stopped with error {0}" -f $proc.ExitCode) $lastError
    }
    Write-Status 'ok' ("Unpacked in " + (Format-Time $watch.Elapsed.TotalSeconds))
    Write-Status 'ok' ("Direct3D 11 shaders (DXBC): {0:N0}" -f $dxbc)
    Write-Status 'ok' ("Vulkan shaders (SPIR-V):    {0:N0}" -f $spv)
}

# ---- 4. verify -----------------------------------------------------------------------------------------------------
Write-Section 4 $steps 'Verifying the shaders'
$check = if ($already) { $LocalCache } else { $partial }
Write-Status 'run' 'Counting the files'
$files = 0L
foreach ($f in [IO.Directory]::EnumerateFiles($check, '*', [IO.SearchOption]::AllDirectories)) { $files++ }
if ($files -lt ($total - 1)) {
    if (-not $already) { Remove-Item -LiteralPath $partial -Recurse -Force -ErrorAction SilentlyContinue }
    Stop-WithFailure ("Only {0:N0} of {1:N0} files are there" -f $files, ($total - 1)) 'Run Remove Shaders.bat, then Prepare Shaders.bat again.'
}
Write-Status 'ok' ("All files there: {0:N0}" -f $files)
$ready = Join-Path $check 'vulkan_ready.txt'
if (-not (Test-Path -LiteralPath $ready)) { Stop-WithFailure 'The Vulkan marker vulkan_ready.txt is missing' }
Write-Status 'ok' ("Vulkan shaders marked complete (" + (Get-Content -LiteralPath $ready -TotalCount 1).Trim() + ")")
if (-not $already) {
    if (Test-Path -LiteralPath $LocalCache) {
        # (an old, incomplete shader folder: the graphics card's built pipelines in it are kept, only the shaders replaced)
        $kept = 0
        foreach ($f in Get-ChildItem -LiteralPath $LocalCache -File | Where-Object { $_.Name -match '^vulkan_[0-9a-f]{4}_[0-9a-f]{4}\.(pipelines|warm)$' }) {
            Move-Item -LiteralPath $f.FullName -Destination (Join-Path $partial $f.Name) -Force; $kept++
        }
        $nv = Join-Path $LocalCache 'nvidia'
        if (Test-Path -LiteralPath $nv) { Move-Item -LiteralPath $nv -Destination (Join-Path $partial 'nvidia') -Force; $kept++ }
        if ($kept) { Write-Status 'ok' 'Kept the pipelines this PC had built already' }
        Remove-Item -LiteralPath $LocalCache -Recurse -Force
    }
    Rename-Item -LiteralPath $partial -NewName (Split-Path -Leaf $LocalCache)
    Write-Status 'ok' 'Put in place for the game'
}

# ---- 5. pipelines --------------------------------------------------------------------------------------------------
# Built in chunks of $chunkSize records, each by one windowless start of the game (SSBU_VK_WARM_ONLY=1). The game
# saves its pipeline cache when such a start ends, so every finished chunk is kept, even if the window is closed
# later. The checksums of the finished records go to SmashPortable\pipelines_done.txt, so the next run skips them.
# Another graphics driver (or card) starts that file again: a new driver no longer uses what the old one built.
# Each chunk reaches the game as its "shipped list" (media\vulkan_pipelines.warm in an empty working folder), with this
# PC's own lists kept aside meanwhile (common.ps1, Restore-WarmLists), so the game builds exactly that chunk.
Write-Section 5 $steps 'Building the graphics card''s pipelines'
$built = $false; $allBuilt = $false; $left = 0L
$chunkSize = 1000
if ($env:SMASH_PORTABLE_CHUNK -match '^\d+$' -and [int]$env:SMASH_PORTABLE_CHUNK -gt 0) { $chunkSize = [int]$env:SMASH_PORTABLE_CHUNK }   # (test override)
$budget = [double]::MaxValue   # (no time limit: Prepare Shaders builds a smaller set instead, see 5b)
if (Restore-WarmLists) { Write-Status 'info' 'Put back this PC''s pipeline lists from a run that was closed half-way' }
if (-not $renderer.Vulkan) {
    Write-Status 'skip' 'This PC draws with Direct3D 11: the shaders are all it needs'
} else {
    # 5a. every known record, once: this PC's own lists first (what was played here), then the shipped list
    $shipped = Join-Path $Root 'media\vulkan_pipelines.warm'
    $header = $null; $recSize = 0; $ownCount = 0
    $records = New-Object 'System.Collections.Generic.List[byte[]]'
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    $sources = @(Get-ChildItem -LiteralPath $LocalCache -Filter 'vulkan_*_*.warm' -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    if (Test-Path -LiteralPath $shipped) { $sources += $shipped }
    Write-Status 'run' 'Reading the pipeline lists'
    foreach ($src in $sources) {
        $bytes = [IO.File]::ReadAllBytes($src)
        if ($bytes.Length -lt 32 -or [Text.Encoding]::ASCII.GetString($bytes, 0, 7) -ne 'OSVKWRM') { continue }
        $size = [int][BitConverter]::ToUInt32($bytes, 8)
        if ($size -le 8) { continue }
        if (-not $header) { $header = [byte[]]$bytes[0..31]; $recSize = $size } elseif ($size -ne $recSize) { continue }
        $isOwn = $src -ne $shipped
        for ($o = 32; $o + $recSize -le $bytes.Length; $o += $recSize) {
            $r = New-Object byte[] $recSize
            [Array]::Copy($bytes, $o, $r, 0, $recSize)
            if ($seen.Add([Convert]::ToBase64String($r))) { $records.Add($r); if ($isOwn) { $ownCount++ } }
        }
    }
    if ($records.Count -eq 0) {
        Write-Status 'info' 'No pipeline list found: media\vulkan_pipelines.warm is missing and nothing was played here yet'
    } else {
        Write-Status 'ok' ("Known pipelines: {0:N0} ({1:N0} played on this PC, {2:N0} from the shipped list)" -f $records.Count, $ownCount, ($records.Count - $ownCount))

        # 5b. what earlier runs built already, for these cards and drivers
        $doneFile = Join-Path $LocalBase 'pipelines_done.txt'
        $fp = 'cards=' + (($cards | ForEach-Object { '{0}:{1}:{2}' -f $_.Vendor, $_.Device, $_.Driver }) -join ';')
        $done = New-Object 'System.Collections.Generic.HashSet[string]'
        if (Test-Path -LiteralPath $doneFile) {
            $lines = @(Get-Content -LiteralPath $doneFile)
            # (entries without a vendor id, virtual display drivers that older runs listed, do not count)
            $old = if ($lines.Count -gt 0) { 'cards=' + ((($lines[0] -replace '^cards=', '') -split ';' | Where-Object { $_ -and $_ -notmatch '^:' }) -join ';') } else { '' }
            if ($old -eq $fp) {
                foreach ($l in ($lines | Select-Object -Skip 1)) { if ($l) { [void]$done.Add($l) } }
                if ($lines[0] -ne $fp) { $lines[0] = $fp; [IO.File]::WriteAllLines($doneFile, [string[]]$lines) }
            }
            else {
                Write-Status 'info' 'The graphics driver changed since the last run: everything is built again for the new one'
                Remove-Item -LiteralPath $doneFile -Force
            }
        }
        if (-not (Test-Path -LiteralPath $doneFile)) { [IO.File]::WriteAllText($doneFile, $fp + "`r`n") }
        # (a record's key: its checksum, WarmRecord.sum, bytes 4-7, as hex)
        $doneAll = 0L
        foreach ($r in $records) { if ($done.Contains([BitConverter]::ToUInt32($r, 4).ToString('x8'))) { $doneAll++ } }

        # 5c. Prepare Shaders (quick): only what the game needs first. From media\vulkan_pipelines.groups: the menus'
        # pipelines (boot) and any fight's (common); then what was played on this PC; then the groups of the fighters
        # and stages played most here (shadercache\warm_picks.txt). The game builds the rest behind the menus while
        # you play, and Prepare ALL Shaders.bat builds all of them.
        $scope = $records
        if (-not $All) {
            $rank = @{}   # (record checksum -> priority, lower first)
            $picks = @{}
            $picksFile = Join-Path $LocalCache 'warm_picks.txt'
            if (Test-Path -LiteralPath $picksFile) {
                $n = 0
                foreach ($l in Get-Content -LiteralPath $picksFile) { if ($l -match '([0-9a-fA-F]{10})\s+\d+') { if ($n -lt 6) { $picks[$Matches[1].ToLower()] = $true }; $n++ } }
            }
            $groupsFile = Join-Path $Root 'media\vulkan_pipelines.groups'
            if (Test-Path -LiteralPath $groupsFile) {
                foreach ($l in [IO.File]::ReadLines($groupsFile)) {
                    $t = $l.Split(' ', [StringSplitOptions]::RemoveEmptyEntries)
                    if ($t.Count -lt 2) { continue }
                    $r0 = -1; $first = 1
                    if ($t[0] -eq 'boot') { $r0 = 0 }
                    elseif ($t[0] -eq 'common') { $r0 = 1 }
                    elseif (($t[0] -eq 'fighter' -or $t[0] -eq 'stage') -and $picks.ContainsKey($t[1].ToLower())) { $r0 = 3; $first = 2 }
                    if ($r0 -lt 0) { continue }
                    for ($i = $first; $i -lt $t.Count; $i++) {
                        $key = [Convert]::ToUInt32($t[$i], 16)
                        if (-not $rank.ContainsKey($key) -or $rank[$key] -gt $r0) { $rank[$key] = $r0 }
                    }
                }
            }
            $byRank = @(1..4 | ForEach-Object { New-Object 'System.Collections.Generic.List[byte[]]' })
            for ($i = 0; $i -lt $records.Count; $i++) {
                $key = [BitConverter]::ToUInt32($records[$i], 4)
                $r0 = if ($rank.ContainsKey($key)) { $rank[$key] } elseif ($i -lt $ownCount) { 2 } else { -1 }
                if ($i -lt $ownCount -and $r0 -gt 2) { $r0 = 2 }
                if ($r0 -ge 0) { $byRank[$r0].Add($records[$i]) }
            }
            $scope = New-Object 'System.Collections.Generic.List[byte[]]'
            foreach ($list in $byRank) { $scope.AddRange($list) }
            Write-Status 'ok' ("Quick pass: {0:N0} pipelines the game needs first (menus {1:N0}, any fight {2:N0}, played here {3:N0}, favourite fighters and stages {4:N0})" -f $scope.Count, $byRank[0].Count, $byRank[1].Count, $byRank[2].Count, $byRank[3].Count)
            Write-Status 'info' ("The other {0:N0} are built by the game while you play, or all at once by Prepare ALL Shaders.bat" -f ($records.Count - $scope.Count))
        }

        $todo = New-Object 'System.Collections.Generic.List[byte[]]'
        foreach ($r in $scope) { if (-not $done.Contains([BitConverter]::ToUInt32($r, 4).ToString('x8'))) { $todo.Add($r) } }
        $before = [long]($scope.Count - $todo.Count)
        if ($before -gt 0) { Write-Status 'skip' ("Already built in earlier runs: {0:N0} of {1:N0}" -f $before, $scope.Count) }
        if ($todo.Count -eq 0) {
            Write-Status 'ok' $(if ($All) { 'Every known pipeline is built on this PC' } else { 'Everything the quick pass covers is built already' })
            $allBuilt = $All -or ($doneAll -ge $records.Count)
        } else {
            $chunks = [int][math]::Ceiling($todo.Count / $chunkSize)
            Write-Status 'info' ("To build now: {0:N0}, in {1} chunk(s) of up to {2:N0}. Each finished chunk is saved:" -f $todo.Count, $chunks, $chunkSize)
            Write-Status 'info' 'closing the window loses only the chunk in progress, and the next run goes on from there.'

            # the game's working folder for the chunks: an empty folder whose media\vulkan_pipelines.warm is the chunk
            $cwd = Join-Path $LocalBase 'warm_cwd'
            New-Item -ItemType Directory -Force -Path (Join-Path $cwd 'media') | Out-Null
            $chunkFile = Join-Path $cwd 'media\vulkan_pipelines.warm'
            $warmData = Join-Path $LocalBase 'warm_data'   # (a save of its own: the player's save is not opened)
            New-Item -ItemType Directory -Force -Path $warmData | Out-Null
            $logPath = Join-Path $LocalBase 'pipelines.log'
            if (Test-Path -LiteralPath $logPath) { Remove-Item -LiteralPath $logPath -Force }
            # this PC's own lists aside while the chunks run; an unfinished-start marker would make a start skip its chunk
            New-Item -ItemType Directory -Force -Path $ListBackup | Out-Null
            foreach ($f in Get-ChildItem -LiteralPath $LocalCache -Filter 'vulkan_*_*.warm' -File) { Move-Item -LiteralPath $f.FullName -Destination (Join-Path $ListBackup $f.Name) -Force }
            Get-ChildItem -LiteralPath $LocalCache -Filter 'vulkan_*_*.warm.warming' -File | Remove-Item -Force

            $runWatch = [Diagnostics.Stopwatch]::StartNew()
            $builtNow = 0L; $failedNow = 0L; $stopReason = ''; $drawing = ''; $crashDll = ''
            $grand = [long]$scope.Count
            try {
                for ($c = 0; $c -lt $chunks; $c++) {
                    if ($runWatch.Elapsed.TotalSeconds -ge $budget) { $stopReason = 'budget'; break }
                    $from = $c * $chunkSize
                    $count = [math]::Min($chunkSize, $todo.Count - $from)
                    $fs = [IO.File]::Create($chunkFile)
                    $fs.Write($header, 0, 32)
                    for ($i = 0; $i -lt $count; $i++) { $fs.Write($todo[$from + $i], 0, $recSize) }
                    $fs.Close()

                    $psi = New-Object Diagnostics.ProcessStartInfo
                    $psi.FileName = $GameExe
                    $psi.Arguments = ('"{0}"' -f $Modules)
                    $psi.WorkingDirectory = $cwd
                    $psi.UseShellExecute = $false
                    $psi.CreateNoWindow = $true
                    $psi.RedirectStandardError = $true
                    $psi.RedirectStandardOutput = $true
                    foreach ($kv in @{ SSBU_VK_WARM_ONLY = '1'; SSBU_HEADLESS = '1'; SSBU_ERROR_DIALOG = '0'; SDL_AUDIO_DRIVER = 'dummy';
                                       SSBU_VOLUME = '0'; SSBU_SKIP_MOVIES = '1'; SSBU_DATA_ROOT = $warmData; SSBU_CWD = $cwd;
                                       SSBU_SHADER_CACHE = $LocalCache; SSBU_RENDERER = 'vulkan' }.GetEnumerator()) {
                        $psi.EnvironmentVariables[$kv.Key] = $kv.Value
                    }
                    $proc = [Diagnostics.Process]::Start($psi)
                    [void](Add-ToKillJob $proc)   # (closing the window ends it too)
                    try { $proc.PriorityClass = 'BelowNormal' } catch { }
                    $proc.BeginOutputReadLine()   # (stdout is drained and dropped; the log lines come on stderr)
                    $log = New-Object IO.StreamWriter($logPath, $true)
                    $log.WriteLine(('==== chunk {0} of {1}: {2} records' -f ($c + 1), $chunks, $count))
                    $unit = ('pipelines  (chunk {0}/{1})' -f ($c + 1), $chunks)
                    $n = 0L; $final = ''
                    Write-Bar ($before + $builtNow) $grand $runWatch.Elapsed.TotalSeconds $unit $before
                    while ($null -ne ($line = $proc.StandardError.ReadLine())) {
                        $log.WriteLine($line)
                        if (-not $drawing -and $line -match '^\[vulkan\] drawing with (.+?) \(Vulkan') {
                            $drawing = $Matches[1]
                            [Console]::Write("`r" + (' ' * 110) + "`r")
                            Write-Status 'ok' ("Vulkan started on " + $drawing)
                        } elseif ($line -match '^\[vulkan\] warm only: (\d+) of (\d+)$') {
                            $n = [math]::Min([long]$Matches[1], [long]$count)
                            Write-Bar ($before + $builtNow + $n) $grand $runWatch.Elapsed.TotalSeconds $unit $before
                        } elseif ($line.StartsWith('[vulkan] warm only:')) {
                            $final = $line.Substring(20).Trim()
                        } elseif (-not $crashDll -and $line -match '^host pc 0x[0-9a-f]+: ([A-Za-z0-9_]+\.dll)') {
                            $crashDll = $Matches[1]
                        }
                    }
                    $proc.WaitForExit()
                    $log.Close()
                    if ($proc.ExitCode -eq 0 -and $final -match '^(\d+) pipelines made and (\d+) programs loaded of (\d+) listed in ([\d.]+) s \((\d+) the driver' -and ([long]$Matches[1] + [long]$Matches[2]) -gt 0) {
                        $failedNow += [long]$Matches[5]
                        $sb = New-Object Text.StringBuilder
                        for ($i = 0; $i -lt $count; $i++) { [void]$sb.AppendLine([BitConverter]::ToUInt32($todo[$from + $i], 4).ToString('x8')) }
                        [IO.File]::AppendAllText($doneFile, $sb.ToString())
                        $builtNow += $count
                        Write-LogLine ('          chunk {0}/{1} done: {2}' -f ($c + 1), $chunks, $final)
                        Write-Bar ($before + $builtNow) $grand $runWatch.Elapsed.TotalSeconds $unit $before
                        # (the game wrote this chunk as this PC's list: not this PC's own list, so it goes)
                        Get-ChildItem -LiteralPath $LocalCache -Filter 'vulkan_*_*.warm*' -File | Where-Object { $_.Name -match '\.warm(\.warming)?$' } | Remove-Item -Force
                    } elseif ($proc.ExitCode -eq 3) { $stopReason = 'game'; break }
                    else { $stopReason = if ($crashDll) { 'crash' } else { 'other' }; break }
                }
            } finally {
                Get-ChildItem -LiteralPath $LocalCache -Filter 'vulkan_*_*.warm' -File -ErrorAction SilentlyContinue | Remove-Item -Force
                [void](Restore-WarmLists)
            }
            Write-Host ''
            $left = [long]($todo.Count - $builtNow)
            $took = Format-Time $runWatch.Elapsed.TotalSeconds
            switch ($stopReason) {
                ''       { Write-Status 'ok' ("Built {0:N0} pipelines in {1}" -f $builtNow, $took); $allBuilt = $All -or (($doneAll + $builtNow) -ge $records.Count) }
                'budget' { Write-Status 'ok' ("Built {0:N0} pipelines in {1}" -f $builtNow, $took)
                           Write-Status 'info' ("{0:N0} still to build: run Prepare Shaders.bat again, or Prepare ALL Shaders.bat for all of them" -f $left) }
                'game'   { Write-Status 'warn' ("Stopped: the game was started. {0:N0} built and saved, {1:N0} to go next time" -f $builtNow, $left) }
                'crash'  { Write-Status 'fail' ("The graphics driver crashed while building ({0}). {1:N0} built and saved before that" -f $crashDll, $builtNow)
                           Write-Status 'info' 'Updating the graphics driver usually helps. Running this again tries the rest; the game itself still runs.' }
                default  { Write-Status 'warn' ("The pipeline step ended early. {0:N0} built and saved; details: {1}" -f $builtNow, $logPath) }
            }
            if ($failedNow -gt 0) { Write-Status 'warn' ("The driver could not build {0:N0} of them (the game builds those while playing)" -f $failedNow) }
            $built = $builtNow -gt 0
        }
        $builtTotal = $doneAll; if ($builtNow) { $builtTotal += $builtNow }
        Write-Status 'ok' ("Progress on this PC: {0:N0} of all {1:N0} known pipelines built" -f [math]::Min($builtTotal, $records.Count), $records.Count)
    }
}

Show-Done @(
    'DONE - this PC is ready. Start the game with Start.bat.',
    $(if (-not $renderer.Vulkan -or $allBuilt) { 'Every known pipeline is built. Have fun!' }
      elseif ($All) { 'Run Prepare ALL Shaders.bat again to build the rest.' }
      else { 'Quick pass done: the rest builds while you play (or all at once: Prepare ALL Shaders.bat).' })
)
Write-Status 'info' ('State on this PC: ' + (Get-CacheState))
# (the hidden game's own log of the pipeline step goes beside this run's log on the stick)
$gameLog = Join-Path $LocalBase 'pipelines.log'
if ($Script:RunLog -and (Test-Path -LiteralPath $gameLog) -and (Get-Item -LiteralPath $gameLog).LastWriteTime -gt (Get-Item -LiteralPath $Script:RunLog).CreationTime) {
    Copy-Item -LiteralPath $gameLog -Destination ($Script:RunLog -replace '\.log$', '_game.log') -Force
}
Stop-RunLog
