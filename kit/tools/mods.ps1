# Mods for Smash Portable (dot-sourced after common.ps1).
#
# The mods folder beside Start.bat: every .zip / .7z / .rar in it is a mod, and so is every folder in it. A zip is
# unpacked once, out of sight, into the hidden folder mods\_unpacked (a folder per zip); the player only ever sees
# the zips. ARCropolis, which is built into the game program, loads the files of the mods listed in
# dump\skyline\mods.txt (the game's runtime/hle_fs.c reads that list, relative to the mods folder); Update-ModList
# writes it at every start from what is in the folder now. So a zip taken out is gone at the next start (its unpacked
# copy too), and a mods folder that was cut out and moved away is made again, empty: no mods.

$ModsDir = Join-Path $Root 'mods'
$ModUnpacked = Join-Path $ModsDir '_unpacked'     # (hidden: the zips' unpacked copies, a folder each)
$ModList = Join-Path $Root 'dump\skyline\mods.txt'
$ModLog = Join-Path $Reports 'mods.log'
$ModArchiveTypes = @('.zip', '.7z', '.rar')
$ModStampName = '.smash-portable-unpacked.txt'   # (in each unpacked copy: which zip, its size and time)
$ModOffName = 'off'                               # (mods\off\: mods kept, but turned off)
$ModFailed = Join-Path $Reports 'mods_unpack_failed.txt'   # (zips that could not be unpacked: not tried again until they change)
function Get-ModFailedStamps { if (Test-Path -LiteralPath $ModFailed) { @(Get-Content -LiteralPath $ModFailed) } else { @() } }
# A mod's data folder holds these at its top: the game's data.arc's top folders, and ARCropolis' names for the
# stream: and prebuilt: ones (the same list as OpenSmash's tools/mods.py, ROOTS)
$ModRootNames = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
foreach ($n in @('fighter', 'ui', 'sound', 'stream;', 'prebuilt;', 'effect', 'stage', 'camera', 'item', 'param', 'assist',
        'boss', 'enemy', 'finding', 'pokemon', 'spirits', 'standard', 'common', 'menu', 'render', 'shader', 'snapshot',
        'fighter_pass', 'miihat', 'replay', 'sp_enemy', 'flags')) { [void]$ModRootNames.Add($n) }

# The mods folder, made with a short help file when it is missing.
function Initialize-ModsFolder {
    if (Test-Path -LiteralPath $ModsDir -PathType Container) { return }
    New-Item -ItemType Directory -Force -Path $ModsDir | Out-Null
    Set-ModsHelp $true
}

# The help file is there only while the folder has no mods: Update-ModList removes it once a mod is in, and puts it
# back when the last one is gone.
$ModHelp = Join-Path $ModsDir 'HOW TO ADD MODS.txt'
function Set-ModsHelp([bool]$wanted) {
    if (-not $wanted) {
        if (Test-Path -LiteralPath $ModHelp) { Remove-Item -LiteralPath $ModHelp -Force -ErrorAction SilentlyContinue }
        return
    }
    if (Test-Path -LiteralPath $ModHelp) { return }
    $help = @(
        'SMASH PORTABLE - MODS',
        '=====================',
        '',
        'Put mods for Super Smash Bros. Ultimate into this folder, just as they come: a .zip file (or .7z / .rar).',
        'Then start the game with Start.bat. Every mod in this folder is on.',
        'A new zip is unpacked once when the game starts (a small window shows it), out of sight: the zip stays',
        'as it is, and its unpacked copy goes into a hidden folder in here (_unpacked).',
        'A folder with a mod that is already unpacked works too.',
        '',
        'Turn a mod off ...... move it into a folder named "off" in here',
        'Remove a mod ........ delete its zip (its unpacked copy goes at the next start)',
        'Two mods change the same file: the one later in the alphabet wins.',
        'No mods at all ...... move or delete this whole folder: the next start makes a new, empty one.',
        '',
        'Works: mods made of files (the ARCropolis kind): skins on the usual 8 costume slots, stages, music,',
        'effects, menus. Skins on extra slots (c08 and up) may not show.',
        'Not loaded: mods with code plugins (.nro files, e.g. new movesets and new characters): those need the full',
        'OpenSmash, which builds them for the PC. reports\mods.log lists what was loaded at the last start.',
        '',
        'This file goes away by itself once a mod is in here, and comes back when the folder has none again.'
    )
    [IO.File]::WriteAllLines($ModHelp, [string[]]$help)
}

# The hidden folder for the unpacked copies.
function Initialize-UnpackedFolder {
    if (-not (Test-Path -LiteralPath $ModUnpacked -PathType Container)) { New-Item -ItemType Directory -Force -Path $ModUnpacked | Out-Null }
    $d = Get-Item -LiteralPath $ModUnpacked -Force
    if (-not ($d.Attributes -band [IO.FileAttributes]::Hidden)) { $d.Attributes = $d.Attributes -bor [IO.FileAttributes]::Hidden }
}

function Get-ModStamp([IO.FileInfo]$archive) { '{0}|{1}|{2}' -f $archive.Name, $archive.Length, $archive.LastWriteTimeUtc.Ticks }
# An archive's unpacked copy: "<name> (zip)", "<name> (7z)"... - so "X.zip" and "X.7z" never share one
function Get-ModCopyName([IO.FileInfo]$archive) {
    '{0} ({1})' -f $archive.Name.Substring(0, $archive.Name.Length - $archive.Extension.Length).TrimEnd('. '), $archive.Extension.TrimStart('.').ToLowerInvariant()
}
function Get-ModArchives {
    Get-ChildItem -LiteralPath $ModsDir -File -ErrorAction SilentlyContinue |
        Where-Object { $ModArchiveTypes -contains $_.Extension.ToLowerInvariant() -and -not $_.Name.StartsWith('.') }
}

# The archives in the mods folder that are not unpacked yet (or changed since).
function Get-ModArchivesToUnpack {
    Initialize-ModsFolder
    $failed = Get-ModFailedStamps
    foreach ($a in Get-ModArchives) {
        if ($failed -contains (Get-ModStamp $a)) { continue }
        $stamp = Join-Path (Join-Path $ModUnpacked (Get-ModCopyName $a)) $ModStampName
        if ((Test-Path -LiteralPath $stamp) -and (Get-Content -LiteralPath $stamp -TotalCount 1) -eq (Get-ModStamp $a)) { continue }
        $a
    }
}

# Unpacks archives into mods\_unpacked: into a temporary folder first, which is renamed when it is complete.
# Windows' own tar.exe reads .zip (and often .7z and .rar); 7-Zip is used when it is installed and tar could not.
function Invoke-ModUnpack([IO.FileInfo[]]$archives, [switch]$Show) {
    Initialize-UnpackedFolder
    $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
    $seven = @("$env:ProgramFiles\7-Zip\7z.exe", "${env:ProgramFiles(x86)}\7-Zip\7z.exe") | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
    $ok = 0; $failed = 0
    foreach ($a in $archives) {
        $name = Get-ModCopyName $a
        $target = Join-Path $ModUnpacked $name
        $temp = Join-Path $ModUnpacked ('.unpacking ' + $name)
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
        New-Item -ItemType Directory -Force -Path $temp | Out-Null
        if ($Show) { Write-Status 'run' ('{0} ({1:N1} MB)' -f $a.Name, ($a.Length / 1MB)) }
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $done = $false; $why = ''
        if (Test-Path -LiteralPath $tar) {
            # (the number of files first, for the bar: a zip lists them at once)
            $total = 0L
            if ($Show) { $total = [long]@(& $tar -tf $a.FullName 2>$null).Count }
            $psi = New-Object Diagnostics.ProcessStartInfo
            $psi.FileName = $tar
            # (-m: the files get today's date, not the zip's: on an exFAT stick tar could not set some zips' dates,
            #  "Can't restore time: Invalid argument", and counted the whole zip as failed although every file was out)
            $psi.Arguments = ('-xmvf "{0}" -C "{1}"' -f $a.FullName, $temp)
            $psi.UseShellExecute = $false
            $psi.RedirectStandardError = $true
            $psi.CreateNoWindow = $true
            $proc = [Diagnostics.Process]::Start($psi)
            $count = 0L; $lastDraw = -1000; $first = ''
            while ($null -ne ($line = $proc.StandardError.ReadLine())) {
                # (a file tar could not write: "x <path>: <why>" - the first one is the reason given, not tar's summary line)
                if ($line.StartsWith('x ')) { $count++; if (-not $first -and $line -match '^x (.+?): (.+)$') { $first = $Matches[1] + ': ' + $Matches[2] } }
                elseif ($line.Trim()) { $why = $line.Trim() }
                if ($first) { $why = $first }
                if ($Show -and $total -gt 0 -and $watch.ElapsedMilliseconds - $lastDraw -ge 150) { Write-Bar $count $total $watch.Elapsed.TotalSeconds 'files'; $lastDraw = $watch.ElapsedMilliseconds }
            }
            $proc.WaitForExit()
            if ($Show -and $total -gt 0) { Write-Bar $count $total $watch.Elapsed.TotalSeconds 'files'; Write-Host '' }
            $done = $proc.ExitCode -eq 0
        }
        if (-not $done -and $seven) {
            Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
            New-Item -ItemType Directory -Force -Path $temp | Out-Null
            & $seven x -y ('-o' + $temp) $a.FullName 2>&1 | Out-Null
            $done = $LASTEXITCODE -eq 0
            if (-not $done -and -not $why) { $why = "7-Zip stopped with error $LASTEXITCODE" }
        }
        if ($done) {
            # (a zip made on a Mac carries __MACOSX: its "._" files are Finder data, not game files, but ARCropolis took
            #  the folder for one more mod and read them)
            Get-ChildItem -LiteralPath $temp -Recurse -Directory -Force -Filter '__MACOSX' -ErrorAction SilentlyContinue |
                Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }   # (the copy of an older version of the zip)
            Rename-Item -LiteralPath $temp -NewName $name
            $stamp = Join-Path $target $ModStampName
            [IO.File]::WriteAllText($stamp, (Get-ModStamp $a) + "`r`nUnpacked by Smash Portable from the zip of this name in the mods folder. Deleting the zip removes this folder.`r`n")
            $ok++
            if ($Show) { Write-Status 'ok' ('{0}: unpacked in {1}' -f $a.Name, (Format-Time $watch.Elapsed.TotalSeconds)) }
        } else {
            Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
            $failed++
            if (-not $why) { $why = 'the unpacker stopped' }
            if ($Show) { Write-Status 'fail' ('{0}: not unpacked ({1})' -f $a.Name, $why) }
            try { New-Item -ItemType Directory -Force -Path $Reports | Out-Null; [IO.File]::AppendAllText($ModFailed, (Get-ModStamp $a) + "`r`n") } catch { }
        }
    }
    return [pscustomobject]@{ Ok = $ok; Failed = $failed }
}

# The data folders of one mod (folders laid out as data.arc is), as OpenSmash's tools/mods.py find_roots finds them:
# a pack can hold mods in subfolders, and a mod's own data folders are not searched for more.
function Find-ModRoots([string]$folder) {
    $roots = New-Object System.Collections.Generic.List[string]
    $stack = New-Object System.Collections.Generic.Stack[string]
    $stack.Push($folder)
    while ($stack.Count) {
        $dir = $stack.Pop()
        $subs = @()
        try { $subs = [IO.Directory]::GetDirectories($dir) } catch { }
        $isRoot = $false
        foreach ($s in $subs) {
            if ($ModRootNames.Contains([IO.Path]::GetFileName($s))) { $isRoot = $true } else { $stack.Push($s) }
        }
        if ($isRoot) { $roots.Add($dir) }
    }
    return @($roots | Sort-Object)
}

# A mod's Skyline code plugins (.nro outside its prebuilt; data): Switch code that only the full OpenSmash can build.
function Get-ModPlugins([string]$folder) {
    $found = @()
    try {
        foreach ($f in [IO.Directory]::EnumerateFiles($folder, '*.nro', [IO.SearchOption]::AllDirectories)) {
            $rel = $f.Substring($folder.Length).TrimStart('\')
            if ($rel -notmatch '(^|\\)prebuilt;\\') { $found += $rel }
        }
    } catch { }
    return $found
}

# Writes dump\skyline\mods.txt from the mods folder (and removes the unpacked copies of zips that are gone).
# Returns a short state for reports\starts.log; reports\mods.log lists the details.
function Update-ModList {
    Initialize-ModsFolder
    $log = New-Object System.Collections.Generic.List[string]
    $log.Add(('mods  {0}  (folder {1})' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $ModsDir))
    $log.Add('')
    $archives = @(Get-ModArchives)

    # the unpacked copies: those of zips that are gone (or were never finished) go
    $copies = @{}
    if (Test-Path -LiteralPath $ModUnpacked -PathType Container) {
        Initialize-UnpackedFolder
        foreach ($d in Get-ChildItem -LiteralPath $ModUnpacked -Directory -Force -ErrorAction SilentlyContinue) {
            $stamp = Join-Path $d.FullName $ModStampName
            $line = if (Test-Path -LiteralPath $stamp) { Get-Content -LiteralPath $stamp -TotalCount 1 } else { '' }
            $from = ($line -split '\|')[0]
            $zip = $archives | Where-Object { $_.Name -eq $from -and (Get-ModCopyName $_) -eq $d.Name } | Select-Object -First 1
            if ($zip -and $line -eq (Get-ModStamp $zip)) { $copies[$zip.Name] = $d; continue }
            Remove-Item -LiteralPath $d.FullName -Recurse -Force -ErrorAction SilentlyContinue
            if ($from -and -not $zip) { $log.Add(('removed    {0}  (its zip is gone)' -f $from)) }
        }
    }
    # (older Smash Portable versions unpacked a zip into a folder beside it: such a folder goes, its zip is unpacked again)
    foreach ($d in Get-ChildItem -LiteralPath $ModsDir -Directory -ErrorAction SilentlyContinue) {
        if (Test-Path -LiteralPath (Join-Path $d.FullName $ModStampName)) { Remove-Item -LiteralPath $d.FullName -Recurse -Force -ErrorAction SilentlyContinue }
    }

    # the mods: each zip's unpacked copy and each folder of the player's, in the order of their names (later wins)
    $mods = @()
    foreach ($a in $archives) { if ($copies.ContainsKey($a.Name)) { $mods += [pscustomobject]@{ Name = $a.Name; Folder = $copies[$a.Name].FullName } } }
    foreach ($d in Get-ChildItem -LiteralPath $ModsDir -Directory -ErrorAction SilentlyContinue) {
        if ($d.Name.StartsWith('.') -or $d.Name -eq $ModOffName -or $d.FullName -eq $ModUnpacked) { continue }
        $mods += [pscustomobject]@{ Name = $d.Name; Folder = $d.FullName }
    }
    $mods = @($mods | Sort-Object -Property @{ Expression = { $_.Name.ToLowerInvariant() } })
    $lines = New-Object System.Collections.Generic.List[string]
    $on = 0; $skipped = 0
    foreach ($m in $mods) {
        $plugins = @(Get-ModPlugins $m.Folder)
        if ($plugins.Count) {
            $skipped++
            $log.Add(('NOT LOADED {0}  (code plugins: {1}; they need the full OpenSmash)' -f $m.Name, (($plugins | Select-Object -First 3) -join ', ')))
            continue
        }
        $roots = @(Find-ModRoots $m.Folder)
        if (-not $roots.Count) { $roots = @($m.Folder) }
        $on++
        foreach ($r in $roots) {
            $rel = $r.Substring($ModsDir.Length).TrimStart('\').Replace('\', '/')
            if (-not $lines.Contains($rel)) { $lines.Add($rel) }
        }
        $log.Add(('loaded     {0}' -f $m.Name))
        foreach ($r in $roots) { if ($r -ne $m.Folder) { $log.Add(('             {0}' -f $r.Substring($m.Folder.Length).TrimStart('\'))) } }
    }
    $failed = Get-ModFailedStamps
    foreach ($a in $archives) {
        if ($failed -contains (Get-ModStamp $a)) { $log.Add(('FAILED     {0}  (could not be unpacked: unpack it into a folder here yourself)' -f $a.Name)) }
    }
    $off = Join-Path $ModsDir $ModOffName
    if (Test-Path -LiteralPath $off -PathType Container) {
        $n = @(Get-ChildItem -LiteralPath $off -ErrorAction SilentlyContinue).Count
        if ($n) { $log.Add(('off        {0} in mods\off' -f $n)) }
    }
    if (-not $mods.Count) { $log.Add('(no mods in the folder: the game as it is)') }
    # the help file only in a folder without mods (a zip that could not be unpacked counts as one: it is in there)
    Set-ModsHelp (-not ($mods.Count -or $archives.Count))
    # (written only when it changed; UTF-8 without a byte order mark, one folder a line, as OpenSmash writes it)
    $text = ($lines | ForEach-Object { $_ + "`n" }) -join ''
    $old = if (Test-Path -LiteralPath $ModList) { [IO.File]::ReadAllText($ModList) } else { $null }
    if ($old -ne $text) {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ModList) | Out-Null
        [IO.File]::WriteAllText($ModList, $text, (New-Object Text.UTF8Encoding $false))
    }
    try {
        New-Item -ItemType Directory -Force -Path $Reports | Out-Null
        [IO.File]::WriteAllLines($ModLog, [string[]]$log)
    } catch { }
    return ('mods={0}{1}' -f $on, $(if ($skipped) { "(+$skipped not loaded)" } else { '' }))
}
