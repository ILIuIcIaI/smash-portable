param(
    [string]$SavePath,
    [string]$Root,
    [switch]$DryRun,
    # SMASH PORTABLE: World of Light (Spirits > Adventure) too? Ask (the default) asks Y/N at the end.
    [ValidateSet('Ask', 'Yes', 'No')]
    [string]$WorldOfLight = 'Ask'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

try {
    # The OpenSmash folder (-Root: tests). The save layout is 13.0.5's, known by the main
    # module's build id (the same table as tools/unlock_all.py).
    $Folder = if ($Root) { $Root } else { Split-Path -Parent $PSScriptRoot }
    # build id = game version, save size, FLAGS, RECORDS
    $knownLayouts = @{
        '21450C647B8C5940ED5B68218EA128FD3C5D597D' = @('13.0.5', 0x5B4AF8, 0x53FF40, 0x54FEA8)
    }
    # SMASH PORTABLE: World of Light's 3 save files (build id = first file's rescued fighters, size of one file).
    # Each file keeps the fighters rescued in it as 16 bytes, one bit per fighter (the fighter numbers below); Kirby,
    # who starts the adventure, has no bit, and Mii Fighters cannot be used there. 4 bytes before them are always
    # ff ff ff ff; 0xAC8 bytes before them is the file's last save (Unix time, 0 while the file is empty).
    # Found on 13.0.5 saves by comparing them with the adventure's fighter choice in the game (2026-11-29).
    $adventureLayouts = @{
        '21450C647B8C5940ED5B68218EA128FD3C5D597D' = @(0x4C4110, 0x3D700)
    }
    $knownVersions = ($knownLayouts.Values | ForEach-Object { $_[0] } | Sort-Object) -join ', '
    $mainPath = Join-Path $Folder 'dump\exefs\main'
    if (-not (Test-Path -LiteralPath $mainPath -PathType Leaf)) { throw "No game in $Folder (dump\exefs\main is missing)." }
    $stream = [System.IO.File]::OpenRead($mainPath)
    try { $head = New-Object byte[] 0x60; [void]$stream.Read($head, 0, 0x60) } finally { $stream.Close() }
    $buildId = (($head[0x40..0x5F] | ForEach-Object { $_.ToString('X2') }) -join '').TrimEnd('0')
    if (-not $knownLayouts.ContainsKey($buildId)) {
        $versionFile = Join-Path $Folder 'version.txt'
        $version = if (Test-Path -LiteralPath $versionFile) { (Get-Content -LiteralPath $versionFile -TotalCount 1) } else { 'unknown' }
        throw "That is game version $version; this tool knows the save layout of $knownVersions only, so it changes nothing."
    }
    $version, $saveSize, $flagsOffset, $recordsOffset = $knownLayouts[$buildId]
    Write-Host ('Game version ' + $version + ': ' + $Folder)
    if (-not $SavePath) {
        $SavePath = Join-Path $Folder 'save\0123456789abcdeffedcba9876543210\save_data\system_data.bin'
    }
    if (@(Get-Process -Name ssbu,ssbu_new -ErrorAction SilentlyContinue).Count -gt 0) {
        throw 'Close every SSBU game window before unlocking fighters, then run this again.'
    }
    if (-not (Test-Path -LiteralPath $SavePath -PathType Leaf)) {
        throw 'No save found. Start the game once, reach the main menu, close it, then run Unlock All Fighters.bat again.'
    }
    $SavePath = (Resolve-Path -LiteralPath $SavePath).Path
    # save\<user>.commit: the game stopped while it saved; its next start finishes that save, which
    # could write over what this tool changes
    $commitMarker = (Split-Path -Parent (Split-Path -Parent $SavePath)) + '.commit'
    if (Test-Path -LiteralPath $commitMarker) {
        throw 'The game was stopped while it saved. Start the game once, reach the main menu (it finishes that save), close it, then run Unlock All Fighters.bat again.'
    }
    $originalInfo = Get-Item -LiteralPath $SavePath
    $originalWriteTime = $originalInfo.LastWriteTimeUtc
    [byte[]]$data = [System.IO.File]::ReadAllBytes($SavePath)
    $starters = @(0, 1, 2, 3, 5, 6, 7, 8)
    $fighterNames = @(
        'Mario', 'Donkey Kong', 'Link', 'Samus', 'Dark Samus', 'Yoshi', 'Kirby', 'Fox', 'Pikachu', 'Luigi',
        'Ness', 'Captain Falcon', 'Jigglypuff', 'Peach', 'Daisy', 'Bowser', 'Ice Climbers', 'Sheik', 'Zelda',
        'Dr. Mario', 'Pichu', 'Falco', 'Marth', 'Lucina', 'Young Link', 'Ganondorf', 'Mewtwo', 'Roy', 'Chrom',
        'Mr. Game & Watch', 'Meta Knight', 'Pit', 'Dark Pit', 'Zero Suit Samus', 'Wario', 'Snake', 'Ike',
        'Pokemon Trainer', 'Diddy Kong', 'Lucas', 'Sonic', 'King Dedede', 'Olimar', 'Lucario', 'R.O.B.',
        'Toon Link', 'Wolf', 'Villager', 'Mega Man', 'Wii Fit Trainer', 'Rosalina & Luma', 'Little Mac',
        'Greninja', 'Palutena', 'Pac-Man', 'Robin', 'Shulk', 'Bowser Jr.', 'Duck Hunt', 'Ryu', 'Ken', 'Cloud',
        'Corrin', 'Bayonetta', 'Richter', 'Inkling', 'Ridley', 'King K. Rool', 'Simon', 'Isabelle',
        'Incineroar', 'Mii Brawler', 'Mii Swordfighter', 'Mii Gunner'
    )
    [uint64]$highBit = [uint64]::Parse('8000000000000000', [Globalization.NumberStyles]::HexNumber)
    if ($data.Length -ne $saveSize -or [BitConverter]::ToUInt32($data, 0) -ne $saveSize) {
        throw "Unsupported save size/header for game version $version. The save has not been changed."
    }
    $order = 0
    for ($n = 0; $n -lt $fighterNames.Count; $n++) {
        $offset = $flagsOffset + 8 * $n
        if ($data[$offset] -gt 1 -or $data[$offset + 5] -ne 0 -or $data[$offset + 6] -ne 0 -or $data[$offset + 7] -ne 0) {
            throw 'Unsupported fighter table. The save has not been changed.'
        }
        if ($starters -contains $n -and $data[$offset] -ne 1) {
            throw 'Starter fighter flags are invalid. The save has not been changed.'
        }
        [uint64]$oldRecord = [BitConverter]::ToUInt64($data, $recordsOffset + 8 * $n)
        if ($oldRecord -ne 0 -and ($oldRecord -band $highBit) -eq 0) {
            throw 'Unsupported milestone table. The save has not been changed.'
        }
        $order = [Math]::Max($order, [int]$data[$offset + 4])
    }
    $now = Get-Date
    # (bits 48+: the weekday, Sunday 0, as the game writes it; SMASH PORTABLE: it was always 3, a Wednesday)
    [uint64]$record = $highBit -bor ([uint64][int]$now.DayOfWeek -shl 48) -bor ([uint64]$now.Year) -bor ([uint64]$now.Month -shl 12) -bor ([uint64]$now.Day -shl 16) -bor ([uint64]$now.Hour -shl 21) -bor ([uint64]$now.Minute -shl 26) -bor ([uint64]$now.Second -shl 32)
    $added = [System.Collections.Generic.List[string]]::new()
    for ($n = 0; $n -lt $fighterNames.Count; $n++) {
        $offset = $flagsOffset + 8 * $n
        if ($data[$offset] -eq 1) { continue }
        if ($data[$offset + 4] -eq 0) {
            $order++
            if ($order -gt 255) { throw 'Fighter encounter order exceeds the supported range.' }
            $data[$offset + 4] = [byte]$order
        }
        $data[$offset] = 1
        $data[$offset + 1] = 0
        $data[$offset + 2] = 0
        $data[$offset + 3] = 0
        $recordOffset = $recordsOffset + 8 * $n
        if ([BitConverter]::ToUInt64($data, $recordOffset) -eq 0) {
            [BitConverter]::GetBytes($record).CopyTo($data, $recordOffset)
        }
        $added.Add($fighterNames[$n])
    }
    if ($added.Count -eq 0) {
        Write-Host 'Every base-game fighter is already unlocked. DLC fighters are enabled by the update.'
    } else {
        Write-Host ('Fighters to unlock: ' + $added.Count)
        Write-Host ($added -join ', ')
    }

    # ---- SMASH PORTABLE: World of Light (Spirits > Adventure) -------------------------------------------------------
    # Every fighter but Kirby (who has no bit) and the Mii Fighters (71-73), in each adventure file that is in use.
    $rescued = 0
    $adventureFiles = [System.Collections.Generic.List[object]]::new()
    if ($adventureLayouts.ContainsKey($buildId)) {
        $firstFile, $fileSize = $adventureLayouts[$buildId]
        for ($file = 0; $file -lt 3; $file++) {
            $bits = $firstFile + $file * $fileSize
            # the layout check: ff ff ff ff before the bits, and no bit past the last fighter (85) set
            if ([BitConverter]::ToUInt32($data, $bits - 4) -ne [uint32]::MaxValue -or ($data[$bits + 10] -band 0xC0) -ne 0 -or
                @($data[($bits + 11)..($bits + 15)] | Where-Object { $_ -ne 0 }).Count -gt 0) {
                throw 'Unsupported World of Light layout. The save has not been changed.'
            }
            if ([BitConverter]::ToUInt64($data, $bits - 0xAC8) -eq 0) { continue }   # (an empty file: "New Game")
            $missing = @(for ($n = 0; $n -le 70; $n++) {
                if ($n -ne 6 -and ($data[$bits + ($n -shr 3)] -band (1 -shl ($n -band 7))) -eq 0) { $n }
            })
            $adventureFiles.Add([pscustomobject]@{ Number = $file + 1; Bits = $bits; Missing = $missing })
        }
    }
    $toRescue = @($adventureFiles | Where-Object { $_.Missing.Count -gt 0 })
    Write-Host ''
    if (-not $adventureLayouts.ContainsKey($buildId)) {
        Write-Host 'World of Light: this tool does not know where this game version keeps it, so it is left as it is.'
    } elseif ($adventureFiles.Count -eq 0) {
        Write-Host 'World of Light: no adventure started yet. Start one (Spirits > Adventure), then run this again'
        Write-Host 'to unlock its fighters too.'
    } elseif ($toRescue.Count -eq 0) {
        Write-Host 'World of Light: every fighter is already rescued.'
    } else {
        foreach ($f in $toRescue) {
            Write-Host ('World of Light, save file ' + $f.Number + ': ' + $f.Missing.Count + ' fighters still to rescue.')
        }
        $answer = $WorldOfLight
        if ($answer -eq 'Ask' -and $DryRun) { $answer = 'No'; Write-Host 'Dry run: not asking about World of Light.' }
        while ($answer -eq 'Ask') {
            $line = Read-Host 'Would you like to unlock the story fighters (World of Light) as well? [Y/N]'
            if ($null -eq $line) { $answer = 'No'; break }   # (no one to ask)
            $key = $line.Trim().ToUpperInvariant()
            if ($key -in 'Y', 'YES', 'J', 'JA') { $answer = 'Yes' } elseif ($key -in 'N', 'NO', 'NEIN') { $answer = 'No' }
        }
        if ($answer -eq 'Yes') {
            foreach ($f in $toRescue) {
                foreach ($n in $f.Missing) { $data[$f.Bits + ($n -shr 3)] = [byte]($data[$f.Bits + ($n -shr 3)] -bor (1 -shl ($n -band 7))) }
                $rescued += $f.Missing.Count
            }
        } else {
            Write-Host 'World of Light is left as it is.'
        }
    }

    if ($added.Count -eq 0 -and $rescued -eq 0) {
        Write-Host ''
        Write-Host 'Nothing to change: the save has not been changed.'
        exit 0
    }
    if ($DryRun) {
        Write-Host 'Dry run: no save or backup files were written.'
        exit 0
    }
    $currentInfo = Get-Item -LiteralPath $SavePath
    if ($currentInfo.Length -ne $data.Length -or $currentInfo.LastWriteTimeUtc -ne $originalWriteTime) {
        throw 'The save changed while the tool was running. Close the game and retry.'
    }
    $saveRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $SavePath)))
    $backupFolder = Join-Path $saveRoot 'save_backups'
    [void][System.IO.Directory]::CreateDirectory($backupFolder)
    $token = [guid]::NewGuid().ToString('N')
    $backup = Join-Path $backupFolder ('system_data.bin.before-unlock-' + $now.ToString('yyyyMMdd_HHmmss_fff') + '-' + $token)
    $temporary = $SavePath + '.unlock-' + $token + '.tmp'
    [System.IO.File]::WriteAllBytes($temporary, $data)
    [System.IO.File]::Replace($temporary, $SavePath, $backup)
    Write-Host ''
    Write-Host 'Unlocked. Your previous save is backed up at:'
    Write-Host $backup
    if ($rescued -gt 0) {
        Write-Host ('World of Light: ' + $rescued + ' fighters rescued. Your progress on its map stays as it was.')
    }
    if ($added.Count -gt 0) {
        Write-Host 'Start the game. On the milestone notices, press the in-game X button to skip them.'
        Write-Host 'Keyboard: Space is the in-game X button. Create Mii Fighters under Games and More if needed.'
    }
} catch {
    Write-Host ('ERROR: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
