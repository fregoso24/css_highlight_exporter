param(
    [Parameter(Mandatory = $true)]
    [string]$DemoName,
    [string]$PlayerName = "YOUR_STEAM_NAME",
    [string]$NetworkId = "[U:1:YOUR_ACCOUNT_ID]",
    [int]$MinMultiKill = 2,
    [int]$MaxMultiKill = 0,
    [double]$MultiKillWindowSec = 4.0,
    [switch]$IncludeOneTaps,
    [double]$PrePadSec = -1,
    [double]$PostPadSec = 4.0,
    [int]$DemoTickRate = 0,
    [int]$TickShift = -999999,
    [int]$Fps = 120,
    [int]$Width = 1680,
    [int]$Height = 1050,
    [switch]$ScanOnly,
    [int]$OnlyClip = 0,
    [ValidateSet("all","survived","died")]
    [string]$SurvivalFilter = "all",
    [switch]$SkipScan
)

$HlaeExe   = "C:\HLAE\HLAE.exe"
$FfmpegExe = Join-Path (Split-Path $HlaeExe -Parent) "ffmpeg\bin\ffmpeg.exe"
$CssDir    = "C:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Source"
$OutDir    = "$(Split-Path $PSScriptRoot -Parent)\css_clips"
$LogDir    = "$(Split-Path $PSScriptRoot -Parent)\logs"

$HookDll     = Join-Path (Split-Path $HlaeExe -Parent) "AfxHookSource.dll"
$CssExe      = Join-Path $CssDir "cstrike.exe"
$CstrikeDir  = Join-Path $CssDir "cstrike"
$ScanCfg     = Join-Path $CstrikeDir "cfg\afx_scan_kills.cfg"
$ExportCfg   = Join-Path $CstrikeDir "cfg\afx_clip_export.cfg"
$ConsoleLog  = Join-Path $CstrikeDir "console.log"
$CleanDemo   = [System.IO.Path]::GetFileNameWithoutExtension($DemoName)
$DemoPath    = Join-Path $CstrikeDir "$CleanDemo.dem"
$DemoLogPath = Join-Path $LogDir "$CleanDemo.log"

New-Item -ItemType Directory -Force -Path $OutDir, $LogDir | Out-Null

$PlaybackTicks = 0
$DetectedTickRate = 66
if (Test-Path $DemoPath) {
    $hdr = New-Object byte[] 1068
    $fs = [System.IO.File]::OpenRead($DemoPath)
    try { [void]$fs.Read($hdr, 0, 1068) } finally { $fs.Dispose() }
    $MapName = "unknown"; $rawMap = [System.Text.Encoding]::ASCII.GetString($hdr, 536, 260).Split([char]0)[0].Trim(); if ($rawMap) { $MapName = ($rawMap -replace "[^a-zA-Z0-9_\-]", "") }
    $pbTime = [BitConverter]::ToSingle($hdr, 1056)
    $PlaybackTicks = [BitConverter]::ToInt32($hdr, 1060)
    if ($pbTime -gt 0 -and $PlaybackTicks -gt 0) {
        $DetectedTickRate = [int][Math]::Round($PlaybackTicks / $pbTime)
    }
}
if ($DemoTickRate -le 0) {
    $DemoTickRate = $DetectedTickRate
}
if ($PrePadSec -lt 0) {
    $PrePadSec = 6.0
}
if ($TickShift -eq -999999) {
    if ($DemoTickRate -ge 85) {
        $TickShift = -350
    } else {
        $TickShift = [int][Math]::Round(-350 * ($DemoTickRate / 100.0))
    }
}
Write-Host "Tick profile: ${DemoTickRate} tick -> PrePadSec=$PrePadSec, TickShift=$TickShift"

if (-not $SkipScan) {
    if (Test-Path $ConsoleLog) { Remove-Item $ConsoleLog -Force }

    $ScanLines = @(
        "sv_cheats 1",
        "net_showevents 2",
        "host_timescale 16",
        "volume 1",
        "playdemo `"$CleanDemo`""
    )
    Set-Content -Path $ScanCfg -Value ($ScanLines -join "`r`n") -Encoding ASCII

    Write-Host "[1/3] Scanning $CleanDemo and resolving userid for '$PlayerName'..."
    $ScanArgs = "-steam -insecure +sv_lan 1 -force32bit -window -w 640 -h 480 -condebug -console +exec afx_scan_kills.cfg"
    Start-Process -FilePath $CssExe -ArgumentList $ScanArgs -Wait

    if (-not (Test-Path $ConsoleLog)) {
        throw "console.log was not created at $ConsoleLog. Make sure -condebug is enabled and $CleanDemo.dem sits in $CstrikeDir."
    }

    Copy-Item -Path $ConsoleLog -Destination $DemoLogPath -Force
    Write-Host "Saved cached log to $DemoLogPath"
}

if (-not (Test-Path $DemoLogPath)) {
    throw "No cached log found at $DemoLogPath. Run once without -SkipScan for '$CleanDemo' first."
}

$RawLines = Get-Content $DemoLogPath
$Events = [System.Collections.Generic.List[object]]::new()
$TargetUserIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$TargetUserIds.Add($PlayerName) | Out-Null
$OneHitVictims = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

$MinServerTick = $null
$MaxServerTick = $null
$CurrentTick = 0
$CurrentEvent = $null
$EventFields = @{}
$InMyDamageBlock = $false

function Flush-Event {
    param($Name, $Tick, $Fields, $List, $TargetName, $TargetNetId, $IdSet)
    if (-not $Name -or $Tick -le 0) { return }

    $uid = "$($Fields["userid"])"
    $net = "$($Fields["networkid"])"
    $candidateNames = @("$($Fields["name"])", "$($Fields["newname"])")
    $nameHit = [bool]($candidateNames | Where-Object { $_ -like "*$TargetName*" })
    $netHit  = ($TargetNetId -and $net -eq $TargetNetId)

    if ($uid -and ($nameHit -or $netHit)) {
        $IdSet.Add($uid) | Out-Null
    }

    $List.Add([PSCustomObject]@{
        Name   = $Name
        Tick   = $Tick
        Fields = $Fields.Clone()
    })
}

foreach ($line in $RawLines) {
    if ($line -match "Player:\s+.*$PlayerName.*-\s+Damage Given") {
        $InMyDamageBlock = $true
        continue
    }
    if ($InMyDamageBlock) {
        if ($line -match 'Damage Given to "([^"]+)"\s*-\s*(\d+)\s+in\s+(\d+)\s+hit') {
            if ([int]$matches[3] -eq 1 -and [int]$matches[2] -ge 100) {
                $OneHitVictims.Add("$CurrentTick|$($matches[1])") | Out-Null
            }
            continue
        }
        if ($line -match '^(Player:|Game event|Server event|Achievements disabled)') {
            $InMyDamageBlock = $false
        }
    }

    if ($line -match '(?:Server|Game) event "([^"]+)", Tick (\d+):') {
        $parsedTick = [int]$matches[2]
        if ($parsedTick -gt 100) {
            if ($null -eq $MinServerTick -or $parsedTick -lt $MinServerTick) { $MinServerTick = $parsedTick }
            if ($null -eq $MaxServerTick -or $parsedTick -gt $MaxServerTick) { $MaxServerTick = $parsedTick }
        }
        Flush-Event $CurrentEvent $CurrentTick $EventFields $Events $PlayerName $NetworkId $TargetUserIds
        $CurrentEvent = $matches[1]
        $CurrentTick  = $parsedTick
        $EventFields  = @{}
        continue
    }
    if ($CurrentEvent -and $line -match '^\s*-\s*"([^"]+)"\s*=\s*"([^"]*)"') {
        $EventFields[$matches[1]] = $matches[2]
    }
}
Flush-Event $CurrentEvent $CurrentTick $EventFields $Events $PlayerName $NetworkId $TargetUserIds

$AllEventTicks = @($Events | ForEach-Object { $_.Tick } | Where-Object { $_ -gt 100 } | Sort-Object)
if ($AllEventTicks.Count -ge 10) {
    $MedianTick = $AllEventTicks[[int][Math]::Floor($AllEventTicks.Count / 2)]
    $HalfBand   = if ($PlaybackTicks -gt 0) { [int][Math]::Max(($PlaybackTicks * 1.25), ($DemoTickRate * 600)) } else { $DemoTickRate * 7200 }
    $CleanTicks = @($AllEventTicks | Where-Object { [Math]::Abs($_ - $MedianTick) -le $HalfBand })
    if ($CleanTicks.Count -gt 0) {
        $MinServerTick = $CleanTicks[0]
        $MaxServerTick = $CleanTicks[$CleanTicks.Count - 1]
    }
}
$BaseServerTick = if ($null -ne $MinServerTick) { $MinServerTick } else { 0 }
$ServerSpan = if ($null -ne $MinServerTick -and $null -ne $MaxServerTick -and $MaxServerTick -gt $MinServerTick) {
    $MaxServerTick - $MinServerTick
} else {
    0
}
$TickScale = if ($PlaybackTicks -gt 0 -and $ServerSpan -gt 0) {
    $(if ([Math]::Abs($ServerSpan - $PlaybackTicks) / [double]$PlaybackTicks -le 0.15) { $PlaybackTicks / [double]$ServerSpan } else { 1.0 })
} else {
    1.0
}
Write-Host ("Resolved '{0}': {1} | tickrate={2} | base={3} | scale={4:N6}" -f $PlayerName, ($TargetUserIds -join ", "), $DemoTickRate, $BaseServerTick, $TickScale)

$Kills = @($Events | Where-Object {
    $_.Name -eq "player_death" -and
    $_.Tick -ge $BaseServerTick -and
    $TargetUserIds.Contains("$($_.Fields["attacker"])") -and
    ("$($_.Fields["attacker"])" -ne "$($_.Fields["userid"])")
} | ForEach-Object {
    $hs = "$($_.Fields["headshot"])"
    $demoTick = [int][Math]::Round([Math]::Max(0, (($_.Tick - $BaseServerTick) * $TickScale) + $TickShift))
    [PSCustomObject]@{
        ServerTick = $_.Tick
        Tick       = $demoTick
        Headshot   = ($hs -eq "1" -or $hs -eq "true")
        Weapon     = "$($_.Fields["weapon"])"
    }
})

$MyDeathTicks = @($Events | Where-Object {
    $_.Name -eq "player_death" -and
    $_.Tick -ge $BaseServerTick -and
    $TargetUserIds.Contains("$($_.Fields["userid"])")
} | ForEach-Object {
    [int][Math]::Round([Math]::Max(0, (($_.Tick - $BaseServerTick) * $TickScale) + $TickShift))
})
if ($Kills.Count -eq 0) {
    Write-Warning "No player_death kills matched '$PlayerName' ($($TargetUserIds -join ', '))."
    exit 0
}

$MultiTicks = [int][Math]::Round($MultiKillWindowSec * $DemoTickRate)
$PreTicks   = [int][Math]::Round($PrePadSec * $DemoTickRate)
$PostTicks  = [int][Math]::Round($PostPadSec * $DemoTickRate)

$Highlights = [System.Collections.Generic.List[object]]::new()

if ($IncludeOneTaps) {
    foreach ($k in $Kills) {
        $hasOneHit = [bool]($OneHitVictims | Where-Object { $_ -like "$($k.ServerTick)|*" })
        if ($k.Headshot -and $hasOneHit) {
            $Highlights.Add([PSCustomObject]@{
                Type      = "onetap"
                StartTick = [Math]::Max(0, $k.Tick - $PreTicks)
                EndTick   = $k.Tick + $PostTicks
                KillTicks = @($k.Tick)
            })
        }
    }
}

$Streak = [System.Collections.Generic.List[object]]::new()
foreach ($k in ($Kills | Sort-Object Tick)) {
    if ($Streak.Count -eq 0 -or ($k.Tick - $Streak[$Streak.Count - 1].Tick) -le $MultiTicks) {
        $Streak.Add($k)
    } else {
        if ($Streak.Count -ge 2) {
            $Highlights.Add([PSCustomObject]@{
                Type      = "$($Streak.Count)k"
                StartTick = [Math]::Max(0, $Streak[0].Tick - $PreTicks)
                EndTick   = $Streak[$Streak.Count - 1].Tick + $PostTicks
                KillTicks = @($Streak | ForEach-Object { $_.Tick })
            })
        }
        $Streak.Clear()
        $Streak.Add($k)
    }
}
if ($Streak.Count -ge 2) {
    $Highlights.Add([PSCustomObject]@{
        Type      = "$($Streak.Count)k"
        StartTick = [Math]::Max(0, $Streak[0].Tick - $PreTicks)
        EndTick   = $Streak[$Streak.Count - 1].Tick + $PostTicks
        KillTicks = @($Streak | ForEach-Object { $_.Tick })
    })
}

$Sorted = $Highlights | Sort-Object StartTick
$Merged = [System.Collections.Generic.List[object]]::new()
foreach ($h in $Sorted) {
    if ($Merged.Count -gt 0 -and $h.StartTick -le $Merged[$Merged.Count - 1].EndTick) {
        $prev = $Merged[$Merged.Count - 1]
        $prev.EndTick = [Math]::Max($prev.EndTick, $h.EndTick)
        $prev.Type = "$($prev.Type)+$($h.Type)"
        $prev.KillTicks = @($prev.KillTicks + $h.KillTicks | Sort-Object -Unique)
    } else {
        $Merged.Add($h)
    }
}

$origIdx = 0
foreach ($h in $Merged) {
    $origIdx++
    $h | Add-Member -NotePropertyName "OrigClip" -NotePropertyValue $origIdx -Force
    $firstKill = ($h.KillTicks | Measure-Object -Minimum).Minimum
    $died = [bool]($MyDeathTicks | Where-Object { $_ -ge $firstKill -and $_ -le $h.EndTick })
    $h | Add-Member -NotePropertyName "Status" -NotePropertyValue $(if ($died) { "died" } else { "survived" }) -Force
}
$Merged = [System.Collections.Generic.List[object]]@($Merged | Where-Object { $_.KillTicks.Count -ge $MinMultiKill -and ($MaxMultiKill -le 0 -or $_.KillTicks.Count -le $MaxMultiKill) })
if ($SurvivalFilter -ne "all") {
    $Merged = [System.Collections.Generic.List[object]]@($Merged | Where-Object { $_.Status -eq $SurvivalFilter })
}
Write-Host "[2/3] Found $($Merged.Count) highlight clip(s) for '$PlayerName' (demo ticks):"
$UniqueMerged = New-Object System.Collections.Generic.List[object]
foreach ($item in ($Merged | Sort-Object StartTick)) {
    $isDup = $false
    foreach ($existing in $UniqueMerged) {
        if ([Math]::Abs($item.StartTick - $existing.StartTick) -le ($DemoTickRate * 2)) {
            if ($item.KillTicks.Count -gt $existing.KillTicks.Count) {
                $existing.EndTick   = [Math]::Max($existing.EndTick, $item.EndTick)
                $existing.KillTicks = @($existing.KillTicks + $item.KillTicks | Sort-Object -Unique)
                $existing.Type      = "$($existing.KillTicks.Count)k"
            }
            $isDup = $true
            break
        }
    }
    if (-not $isDup) { $UniqueMerged.Add($item) }
}
$Merged = $UniqueMerged
$Merged | ForEach-Object {
    [PSCustomObject]@{
        Clip      = $_.OrigClip
        Type      = $_.Type
        StartTick = $_.StartTick
        EndTick   = $_.EndTick
        Kills     = $_.KillTicks.Count
        KillTicks = ($_.KillTicks -join ", ")
    }
} | Format-Table Clip, Type, StartTick, EndTick, Kills, KillTicks -AutoSize

if ($ScanOnly -or $Merged.Count -eq 0) { exit 0 }

# Neutralize embedded toggle cl_drawhud 0 1 commands in the .dem without changing file length
if (Test-Path $DemoPath) {
    $demEnc  = [System.Text.Encoding]::GetEncoding(28591)
    $demRaw  = $demEnc.GetString([System.IO.File]::ReadAllBytes($DemoPath))
    $demFind = "toggle cl_drawhud 0 1"
    $demRepl = "toggle cl_drawhud 1 1"
    $demHits = 0
    $demPos  = 0
    $demSb   = $null
    while (($demIdx = $demRaw.IndexOf($demFind, $demPos, [System.StringComparison]::Ordinal)) -ge 0) {
        if ($null -eq $demSb) { $demSb = New-Object System.Text.StringBuilder($demRaw) }
        for ($j = 0; $j -lt $demRepl.Length; $j++) {
            $demSb[$demIdx + $j] = $demRepl[$j]
        }
        $demHits++
        $demPos = $demIdx + $demFind.Length
    }
    if ($demHits -gt 0) {
        [System.IO.File]::WriteAllBytes($DemoPath, $demEnc.GetBytes($demSb.ToString()))
        Write-Host "Patched $demHits embedded 'toggle cl_drawhud 0 1' hit(s) in $CleanDemo.dem"
    }
}

$DemoOutDir = Join-Path $OutDir $CleanDemo
New-Item -ItemType Directory -Force -Path $DemoOutDir | Out-Null

$idx = 0
foreach ($clip in $Merged) {
    $idx++
    if ($OnlyClip -gt 0 -and $clip.OrigClip -ne $OnlyClip) { continue }
    $label = "Clip $($clip.OrigClip) $($clip.Type) $MapName"
    $StageDir = Join-Path $DemoOutDir "_tmp_$label"
    if (Test-Path $StageDir) { Remove-Item $StageDir -Recurse -Force -ErrorAction SilentlyContinue }
    New-Item -ItemType Directory -Force -Path $StageDir | Out-Null

    $PreRollTick = [Math]::Max(0, $clip.StartTick - ($DemoTickRate * 8))
    $QuitTick = $clip.EndTick + [int][Math]::Round($DemoTickRate * 0.5)

    $ExportLines = @(
        "sv_cheats 1",
        "mirv_fix suppressClPreserveExistingEntityHostError 1",
        "cl_drawhud 1",
        "hidehud 0",
        "crosshair 1",
        "hud_deathnotice_time 6",
        "hud_saytext_time 12",
        "volume 1",
        "host_framerate 0",
        "host_timescale 6",
        "demo_timescale 600",
        "mirv_snd_timescale 1",
        "mirv_streams record startMovieWav 1",
        "mirv_streams record startMovieWavPath `"$StageDir\audio.wav`"",
        "mirv_streams record name `"$StageDir`"",
        "mirv_streams record fps $Fps",
        "mirv_streams record screen name screen",
        "mirv_streams record screen enabled 1",
        "mirv_streams record screen settings afxClassic",
        "mirv_cmd clear",
        "mirv_cmd addAtTick $PreRollTick `"host_timescale 1; demo_timescale 1; sv_cheats 1; cl_drawhud 1; hidehud 0; crosshair 1; hud_deathnotice_time 6; hud_saytext_time 12; volume 1; host_framerate $Fps`"",
        "mirv_cmd addAtTick $($clip.StartTick) `"sv_cheats 1; cl_drawhud 1; mirv_streams record start`"",
        "mirv_cmd addAtTick $($clip.EndTick) `"mirv_streams record end`"",
        "mirv_cmd addAtTick $QuitTick `"host_framerate 0; sv_cheats 1; cl_drawhud 1; quit`"",
        "playdemo `"$CleanDemo`""
    )
    Set-Content -Path $ExportCfg -Value ($ExportLines -join "`r`n") -Encoding ASCII

    Write-Host "[3/3] Clip $idx/$($Merged.Count) ($label): recording at ${Width}x${Height} (${Fps} FPS)..."
    $GameArgs = "-steam -insecure +sv_lan 1 -force32bit -window -noborder -w $Width -h $Height -condebug -console +exec afx_clip_export.cfg"
    $HlaeArgs = "-customLoader -noGui -autoStart -hookDllPath `"$HookDll`" -programPath `"$CssExe`" -cmdLine `"$GameArgs`""
    Start-Process -FilePath $HlaeExe -ArgumentList $HlaeArgs -Wait

    $TakeDir = Get-ChildItem -Path $StageDir -Directory -Filter "take*" | Sort-Object Name | Select-Object -First 1
    if ($TakeDir) {
        $ImgDir = Join-Path $TakeDir.FullName "screen"
        if (-not (Test-Path $ImgDir)) { $ImgDir = $TakeDir.FullName }
        $Frames = Get-ChildItem -Path $ImgDir -File | Where-Object { $_.Extension -in @(".tga", ".bmp", ".png") -and $_.Length -ge 5000000 } | Sort-Object Name
        if ($Frames.Count -gt 0) {
            $ListFile = Join-Path $StageDir "frames.txt"
            $Frames | ForEach-Object { "file '$($_.FullName.Replace("'", "''"))'" } | Set-Content -Path $ListFile -Encoding ASCII
            $WavFile = if (Test-Path "$StageDir\audio.wav") { "$StageDir\audio.wav" } else { Join-Path $TakeDir.FullName "audio.wav" }
                if (-not (Test-Path $WavFile) -or (Get-Item $WavFile).Length -le 44) { Write-Warning "Missing or empty audio.wav for $label ($WavFile)" }
            $ClipFolder = Join-Path $DemoOutDir $label
            New-Item -ItemType Directory -Force -Path $ClipFolder | Out-Null
            $OutMp4  = Join-Path $ClipFolder "$label.mp4"

            Write-Host "Encoding $label.mp4 ($($Frames.Count) frames) and cleaning raw files..."
            if (Test-Path $WavFile) {
                & $FfmpegExe -y -loglevel fatal -err_detect ignore_err -max_error_rate 1.0 -f concat -safe 0 -r $Fps -i $ListFile -i $WavFile -c:v libx264 -pix_fmt yuv420p -crf 17 -preset fast -af "aresample=first_pts=0" -c:a aac -b:a 192k -movflags +faststart $OutMp4
            } else {
                & $FfmpegExe -y -loglevel fatal -err_detect ignore_err -max_error_rate 1.0 -f concat -safe 0 -r $Fps -i $ListFile -c:v libx264 -pix_fmt yuv420p -crf 17 -preset fast -movflags +faststart $OutMp4
            }

            if ((Test-Path $OutMp4) -and (Get-Item $OutMp4).Length -gt 0) {
                Remove-Item $StageDir -Recurse -Force -ErrorAction SilentlyContinue
                Write-Host "Saved $OutMp4 and deleted temporary frames."
            } else {
                Write-Warning "Encoding failed for $label; keeping $StageDir for inspection."
            }
        } else {
            Write-Warning "No valid image frames found in $($TakeDir.FullName); removing temp folder."
            Remove-Item $StageDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    } else {
        Write-Warning "No take folder created for $label; removing temp folder."
        Remove-Item $StageDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}






























