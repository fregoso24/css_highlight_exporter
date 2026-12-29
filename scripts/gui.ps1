$script:RunLog = "$PSScriptRoot\..\gui_run.log"; $script:LogPos = 0
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$CssCstrike = "C:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Source\cstrike"
$LogDir     = "$PSScriptRoot\..\logs"
$ClipsRoot  = "$PSScriptRoot\..\css_clips"
$Exporter   = "$PSScriptRoot\..\scripts\export_css_highlights.ps1"

$script:ActiveProc  = $null
$script:JobQueue    = [System.Collections.Generic.Queue[string]]::new()
$script:TotalJobs   = 0
$script:DoneJobs    = 0
$script:CurrentStep = 0

function Expand-ClipSelection {
    param([string]$Spec)
    $nums = [System.Collections.Generic.List[int]]::new()
    foreach ($part in ($Spec -split ',')) {
        $t = $part.Trim()
        if ($t -match '^(\d+)\s*-\s*(\d+)$') {
            $a = [int]$matches[1]
            $b = [int]$matches[2]
            if ($a -le $b) {
                $a..$b | ForEach-Object { if ($_ -gt 0 -and -not $nums.Contains($_)) { $nums.Add($_) } }
            }
        } elseif ($t -match '^\d+$') {
            $n = [int]$t
            if ($n -gt 0 -and -not $nums.Contains($n)) { $nums.Add($n) }
        }
    }
    return @($nums)
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "CSS Highlights Exporter"
$form.Size = New-Object System.Drawing.Size(700, 520)
$form.MinimumSize = New-Object System.Drawing.Size(660, 480)
$form.StartPosition = "CenterScreen"
$form.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)

$lblHeader = New-Object System.Windows.Forms.Label
$lblHeader.Location = New-Object System.Drawing.Point(20, 16)
$lblHeader.Size = New-Object System.Drawing.Size(640, 28)
$lblHeader.Font = New-Object System.Drawing.Font("Segoe UI", 12, [System.Drawing.FontStyle]::Bold)
$lblHeader.Anchor = "Top,Left,Right"
$form.Controls.Add($lblHeader)

$panelBounds = New-Object System.Drawing.Rectangle(20, 52, 644, 368)

$pnlStep1 = New-Object System.Windows.Forms.Panel
$pnlStep1.Bounds = $panelBounds
$pnlStep1.Anchor = "Top,Bottom,Left,Right"
$form.Controls.Add($pnlStep1)

$lblPickDemo = New-Object System.Windows.Forms.Label
$lblPickDemo.Text = "Select a .dem file ([cached] means its event log is already saved):"
$lblPickDemo.Location = New-Object System.Drawing.Point(0, 6)
$lblPickDemo.AutoSize = $true
$pnlStep1.Controls.Add($lblPickDemo)

$lstDemos = New-Object System.Windows.Forms.ListBox
$lstDemos.Location = New-Object System.Drawing.Point(0, 34)
$lstDemos.Size = New-Object System.Drawing.Size(644, 286)
$lstDemos.Anchor = "Top,Bottom,Left,Right"
$pnlStep1.Controls.Add($lstDemos)

$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = "Refresh Demo List"
$btnRefresh.Location = New-Object System.Drawing.Point(0, 330)
$btnRefresh.Size = New-Object System.Drawing.Size(150, 30)
$btnRefresh.Anchor = "Bottom,Left"
$pnlStep1.Controls.Add($btnRefresh)

$pnlStep2 = New-Object System.Windows.Forms.Panel
$pnlStep2.Bounds = $panelBounds
$pnlStep2.Anchor = "Top,Bottom,Left,Right"
$form.Controls.Add($pnlStep2)

$lblSelectedDemo = New-Object System.Windows.Forms.Label
$lblSelectedDemo.Location = New-Object System.Drawing.Point(0, 6)
$lblSelectedDemo.Size = New-Object System.Drawing.Size(640, 24)
$pnlStep2.Controls.Add($lblSelectedDemo)

$rbScan = New-Object System.Windows.Forms.RadioButton
$rbScan.Text = "Scan only (preview numbered highlight table)"
$rbScan.Location = New-Object System.Drawing.Point(12, 48)
$rbScan.AutoSize = $true
$rbScan.Checked = $true
$pnlStep2.Controls.Add($rbScan)

$rbAll = New-Object System.Windows.Forms.RadioButton
$rbAll.Text = "Export all matching clips"
$rbAll.Location = New-Object System.Drawing.Point(12, 88)
$rbAll.AutoSize = $true
$pnlStep2.Controls.Add($rbAll)

$rbOne = New-Object System.Windows.Forms.RadioButton
$rbOne.Text = "Export one clip"
$rbOne.Location = New-Object System.Drawing.Point(12, 128)
$rbOne.AutoSize = $true
$pnlStep2.Controls.Add($rbOne)

$rbRange = New-Object System.Windows.Forms.RadioButton
$rbRange.Text = "Export multiple clips / range (e.g. 5-8 or 5,7,9)"
$rbRange.Location = New-Object System.Drawing.Point(12, 168)
$rbRange.AutoSize = $true
$pnlStep2.Controls.Add($rbRange)

$rbClear = New-Object System.Windows.Forms.RadioButton
$rbClear.Text = "Clear saved clips for this demo"
$rbClear.Location = New-Object System.Drawing.Point(12, 208)
$rbClear.AutoSize = $true
$pnlStep2.Controls.Add($rbClear)

$pnlStep3 = New-Object System.Windows.Forms.Panel
$pnlStep3.Bounds = $panelBounds
$pnlStep3.Anchor = "Top,Bottom,Left,Right"
$form.Controls.Add($pnlStep3)

$chkCache = New-Object System.Windows.Forms.CheckBox
$chkCache.Text = "Use cached log (-SkipScan)"
$chkCache.Location = New-Object System.Drawing.Point(6, 12)
$chkCache.AutoSize = $true
$pnlStep3.Controls.Add($chkCache)

$lblKills = New-Object System.Windows.Forms.Label
$lblKills.Text = "Kill count filter (2 = only 2ks, 3+ = 3k and up, 2-3 = range; blank = 2+):"
$lblKills.Location = New-Object System.Drawing.Point(6, 52)
$lblKills.AutoSize = $true
$pnlStep3.Controls.Add($lblKills)

$txtKills = New-Object System.Windows.Forms.TextBox
$txtKills.Location = New-Object System.Drawing.Point(6, 76)
$txtKills.Size = New-Object System.Drawing.Size(180, 25)
$pnlStep3.Controls.Add($txtKills)

$lblWin = New-Object System.Windows.Forms.Label
$lblWin.Text = "Kill window in seconds (blank = 4.0):"
$lblWin.Location = New-Object System.Drawing.Point(6, 114)
$lblWin.AutoSize = $true
$pnlStep3.Controls.Add($lblWin)

$txtWin = New-Object System.Windows.Forms.TextBox
$txtWin.Location = New-Object System.Drawing.Point(6, 138)
$txtWin.Size = New-Object System.Drawing.Size(180, 25)
$pnlStep3.Controls.Add($txtWin)

$lblShift = New-Object System.Windows.Forms.Label
$lblShift.Text = "Manual TickShift (blank = auto 66/100-tick):"
$lblShift.Location = New-Object System.Drawing.Point(290, 114)
$lblShift.AutoSize = $true
$pnlStep3.Controls.Add($lblShift)

$txtShift = New-Object System.Windows.Forms.TextBox
$txtShift.Location = New-Object System.Drawing.Point(290, 138)
$txtShift.Size = New-Object System.Drawing.Size(180, 25)
$pnlStep3.Controls.Add($txtShift)

$chkOneTaps = New-Object System.Windows.Forms.CheckBox
$chkOneTaps.Text = "Include 1-tap headshots"
$chkOneTaps.Location = New-Object System.Drawing.Point(6, 182)
$chkOneTaps.AutoSize = $true
$pnlStep3.Controls.Add($chkOneTaps)

$lblSurv = New-Object System.Windows.Forms.Label
$lblSurv.Text = "Survival filter:"
$lblSurv.Location = New-Object System.Drawing.Point(290, 184)
$lblSurv.AutoSize = $true
$pnlStep3.Controls.Add($lblSurv)

$cmbSurv = New-Object System.Windows.Forms.ComboBox
$cmbSurv.DropDownStyle = "DropDownList"
$cmbSurv.Items.AddRange(@("all", "survived", "died"))
$cmbSurv.SelectedIndex = 0
$cmbSurv.Location = New-Object System.Drawing.Point(385, 180)
$cmbSurv.Size = New-Object System.Drawing.Size(110, 25)
$pnlStep3.Controls.Add($cmbSurv)

$lblClips = New-Object System.Windows.Forms.Label
$lblClips.Text = "Original clip number(s) (e.g. 6, 5-8, or 5,7,9):"
$lblClips.Location = New-Object System.Drawing.Point(6, 228)
$lblClips.AutoSize = $true
$pnlStep3.Controls.Add($lblClips)

$txtClips = New-Object System.Windows.Forms.TextBox
$txtClips.Location = New-Object System.Drawing.Point(6, 252)
$txtClips.Size = New-Object System.Drawing.Size(260, 25)
$pnlStep3.Controls.Add($txtClips)

$pnlStep4 = New-Object System.Windows.Forms.Panel
$pnlStep4.Bounds = $panelBounds
$pnlStep4.Anchor = "Top,Bottom,Left,Right"
$form.Controls.Add($pnlStep4)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = "Idle"
$lblStatus.Location = New-Object System.Drawing.Point(0, 4)
$lblStatus.Size = New-Object System.Drawing.Size(644, 20)
$lblStatus.Anchor = "Top,Left,Right"
$pnlStep4.Controls.Add($lblStatus)

$progress = New-Object System.Windows.Forms.ProgressBar
$progress.Location = New-Object System.Drawing.Point(0, 28)
$progress.Size = New-Object System.Drawing.Size(644, 20)
$progress.Anchor = "Top,Left,Right"
$pnlStep4.Controls.Add($progress)

$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = "Both"
$txtLog.WordWrap = $false
$txtLog.Font = New-Object System.Drawing.Font("Consolas", 9)
$txtLog.Location = New-Object System.Drawing.Point(0, 56)
$txtLog.Size = New-Object System.Drawing.Size(644, 308)
$txtLog.Anchor = "Top,Bottom,Left,Right"
$pnlStep4.Controls.Add($txtLog)

$btnBack = New-Object System.Windows.Forms.Button
$btnBack.Text = "< Back"
$btnBack.Location = New-Object System.Drawing.Point(20, 434)
$btnBack.Size = New-Object System.Drawing.Size(100, 32)
$btnBack.Anchor = "Bottom,Left"
$form.Controls.Add($btnBack)

$btnOpen = New-Object System.Windows.Forms.Button
$btnOpen.Text = "Open Clips Folder"
$btnOpen.Location = New-Object System.Drawing.Point(130, 434)
$btnOpen.Size = New-Object System.Drawing.Size(136, 32)
$btnOpen.Anchor = "Bottom,Left"
$form.Controls.Add($btnOpen)

$btnStop = New-Object System.Windows.Forms.Button
$btnStop.Text = "Stop"
$btnStop.Enabled = $false
$btnStop.Location = New-Object System.Drawing.Point(444, 434)
$btnStop.Size = New-Object System.Drawing.Size(96, 32)
$btnStop.Anchor = "Bottom,Right"
$form.Controls.Add($btnStop)

$btnNext = New-Object System.Windows.Forms.Button
$btnNext.Text = "Next >"
$btnNext.Location = New-Object System.Drawing.Point(550, 434)
$btnNext.Size = New-Object System.Drawing.Size(114, 32)
$btnNext.Anchor = "Bottom,Right"
$form.Controls.Add($btnNext)

$panels = @($pnlStep1, $pnlStep2, $pnlStep3, $pnlStep4)
$titles = @(
    "Step 1 of 4: Pick a Demo",
    "Step 2 of 4: Choose What to Do",
    "Step 3 of 4: Set Filters & Options",
    "Step 4 of 4: Progress & Output"
)

function Show-Step {
    param([int]$StepIndex)
    $script:CurrentStep = $StepIndex
    for ($i = 0; $i -lt $panels.Count; $i++) {
        $panels[$i].Visible = ($i -eq $StepIndex)
    }
    $lblHeader.Text = $titles[$StepIndex]
    $busy = ($null -ne $script:ActiveProc)
    if ($StepIndex -eq 1 -and $lstDemos.SelectedItem) {
        $lblSelectedDemo.Text = "Selected demo: $($lstDemos.SelectedItem.Display)"
    }
    if ($StepIndex -eq 2) {
        $needClips = ($rbOne.Checked -or $rbRange.Checked)
        $lblClips.Visible = $needClips
        $txtClips.Visible = $needClips
        $btnNext.Text = "Start"
        $btnNext.Enabled = -not $busy
    } elseif ($StepIndex -eq 3) {
        $btnNext.Text = "New Run"
        $btnNext.Enabled = -not $busy
    } else {
        $btnNext.Text = "Next >"
        $btnNext.Enabled = -not $busy
    }
}

function Load-Demos {
    $prev = if ($lstDemos.SelectedItem) { $lstDemos.SelectedItem.FileName } else { $null }
    $lstDemos.Items.Clear()
    $demos = @(Get-ChildItem $CssCstrike -Filter "*.dem" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
    foreach ($d in $demos) {
        $cached = Test-Path (Join-Path $LogDir "$($d.BaseName).log")
        $tag = if ($cached) { "[cached]" } else { "[new]" }
        $item = [PSCustomObject]@{ FileName = $d.Name; BaseName = $d.BaseName; Cached = $cached; Display = "$($d.Name) $tag" }
        $item | Add-Member -MemberType ScriptMethod -Name ToString -Value { $this.Display } -Force
        [void]$lstDemos.Items.Add($item)
    }
    if ($lstDemos.Items.Count -gt 0) {
        $selIdx = 0
        if ($prev) {
            for ($i = 0; $i -lt $lstDemos.Items.Count; $i++) {
                if ($lstDemos.Items[$i].FileName -eq $prev) { $selIdx = $i; break }
            }
        }
        $lstDemos.SelectedIndex = $selIdx
        $chkCache.Checked = $lstDemos.SelectedItem.Cached
    }
}

$lstDemos.Add_SelectedIndexChanged({
    if ($lstDemos.SelectedItem) { $chkCache.Checked = $lstDemos.SelectedItem.Cached }
})
$btnRefresh.Add_Click({ Load-Demos })

function Append-Log {
    param([string]$Line)
    if ($null -eq $Line) { return }
    $txtLog.AppendText($Line + "`r`n")
    if ($Line -match '^\[3/3\]\s+Clip\s+(\d+)/(\d+)\s+\(([^)]+)\)') {
        $cur = [int]$matches[1]; $tot = [int]$matches[2]; $nm = $matches[3]
        $lblStatus.Text = "Recording $nm ($cur/$tot)..."
        if ($script:TotalJobs -eq 1 -and $tot -gt 0) {
            $progress.Style = "Continuous"
            $progress.Maximum = $tot
            $progress.Value = [Math]::Min($tot, [Math]::Max(0, $cur - 1))
        }
    } elseif ($Line -match '^Encoding\s+(.+?\.mp4)') {
        $lblStatus.Text = "Encoding $($matches[1])..."
    } elseif ($Line -match '^Saved\s+(.+)') {
        $lblStatus.Text = "Saved $($matches[1])"
        if ($script:TotalJobs -eq 1 -and $progress.Style -eq "Continuous" -and $progress.Value -lt $progress.Maximum) {
            $progress.Value++
        }
    }
}

function Build-BaseArgs {
    param($DemoObj, [bool]$SkipScanFlag)
    $a = [System.Collections.Generic.List[string]]::new()
    $a.Add("-NoProfile"); $a.Add("-ExecutionPolicy"); $a.Add("Bypass")
    $a.Add("-Command"); $a.Add("& '" + $Exporter + "'")
    $a.Add("-DemoName"); $a.Add("'" + $DemoObj.FileName + "'")
    if ($SkipScanFlag) { $a.Add("-SkipScan") }
    $ks = $txtKills.Text.Trim()
    if ($ks -match '^(\d+)\+$') {
        $a.Add("-MinMultiKill"); $a.Add($matches[1])
    } elseif ($ks -match '^(\d+)\s*-\s*(\d+)$') {
        $a.Add("-MinMultiKill"); $a.Add($matches[1])
        $a.Add("-MaxMultiKill"); $a.Add($matches[2])
    } elseif ($ks -match '^\d+$') {
        $a.Add("-MinMultiKill"); $a.Add($ks)
        $a.Add("-MaxMultiKill"); $a.Add($ks)
    }
    $w = $txtWin.Text.Trim()
    if ($w -match '^\d+(\.\d+)?$') { $a.Add("-MultiKillWindowSec"); $a.Add($w) }
    $sh = $txtShift.Text.Trim()
    if ($sh -match '^-?\d+$') { $a.Add("-TickShift"); $a.Add($sh) }
    if ($chkOneTaps.Checked) { $a.Add("-IncludeOneTaps") }
    $sv = "$($cmbSurv.SelectedItem)"
    if ($sv -in @("survived", "died")) { $a.Add("-SurvivalFilter"); $a.Add($sv) }
    return ,$a
}

function Start-NextQueuedJob {
    if ($script:JobQueue.Count -eq 0) {
        $script:ActiveProc = $null
        $btnStop.Enabled = $false; $btnBack.Enabled = $true; $btnNext.Enabled = $true
        $progress.Style = "Continuous"; $progress.Value = $progress.Maximum
        $lblStatus.Text = "Finished."
        Load-Demos
        return
    }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $script:LogPos = 0; Set-Content -Path $script:RunLog -Value "" -Encoding UTF8; $psi = New-Object System.Diagnostics.ProcessStartInfo; $rawCmd = $script:JobQueue.Dequeue() -replace "^-NoProfile\s+-ExecutionPolicy\s+Bypass\s+-Command\s+", ""; Set-Content -Path "$PSScriptRoot\..\scripts\gui_job.ps1" -Value ($rawCmd + " *>&1 | Out-File -FilePath `"" + $script:RunLog + "`" -Encoding UTF8") -Encoding UTF8; $psi.FileName = "powershell.exe"; $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\..\scripts\gui_job.ps1`""; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $proc = New-Object System.Diagnostics.Process; $proc.StartInfo = $psi; [void]$proc.Start(); $script:ActiveProc = $proc; $btnStop.Enabled = $true; $btnBack.Enabled = $false; $btnNext.Enabled = $false
}

function Enqueue-And-Run {
    param([string[]]$ArgLines, [string]$ModeLabel)
    Show-Step 3
    $txtLog.Clear()
    Append-Log "=== $ModeLabel ==="
    $script:JobQueue.Clear()
    foreach ($l in $ArgLines) { $script:JobQueue.Enqueue($l) }
    $script:TotalJobs = $ArgLines.Count; $script:DoneJobs = 0
    if ($script:TotalJobs -gt 1) {
        $progress.Style = "Continuous"; $progress.Maximum = $script:TotalJobs; $progress.Value = 0
    } else {
        $progress.Style = "Marquee"
    }
    $lblStatus.Text = "Starting $ModeLabel..."
    Start-NextQueuedJob
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 120
$timer.Add_Tick({
    $p = $script:ActiveProc
    if ($null -eq $p) { return }
    if (Test-Path $script:RunLog) { $all = @(Get-Content $script:RunLog -ErrorAction SilentlyContinue); while ($script:LogPos -lt $all.Count) { Append-Log $all[$script:LogPos]; $script:LogPos++ } }; if ($p.HasExited) { $p.Dispose()
        $script:DoneJobs++
        if ($script:TotalJobs -gt 1) {
            $progress.Style = "Continuous"; $progress.Maximum = $script:TotalJobs
            $progress.Value = [Math]::Min($script:TotalJobs, $script:DoneJobs)
        }
        Start-NextQueuedJob
    }
})
$timer.Start()

$btnBack.Add_Click({
    if ($script:CurrentStep -gt 0) { Show-Step ($script:CurrentStep - 1) }
})

$btnNext.Add_Click({
    if ($script:CurrentStep -eq 0) {
        if ($lstDemos.SelectedItem) { Show-Step 1 }
    } elseif ($script:CurrentStep -eq 1) {
        $demo = $lstDemos.SelectedItem
        if (-not $demo) { return }
        if ($rbClear.Checked) {
            $ans = [System.Windows.Forms.MessageBox]::Show("Delete all saved clips for '$($demo.BaseName)'?", "Confirm Clear", "YesNo", "Warning")
            if ($ans -eq "Yes") {
                Remove-Item (Join-Path $ClipsRoot "$($demo.BaseName)\*") -Recurse -Force -ErrorAction SilentlyContinue
                [void][System.Windows.Forms.MessageBox]::Show("Cleared saved clips for $($demo.BaseName).", "Cleared")
            }
            return
        }
        Show-Step 2
    } elseif ($script:CurrentStep -eq 2) {
        $demo = $lstDemos.SelectedItem
        if (-not $demo) { return }
        if ($rbScan.Checked) { $a = Build-BaseArgs $demo $chkCache.Checked; $a.Add("-ScanOnly"); Enqueue-And-Run @($a -join " ") "Scan Only ($($demo.FileName))" } elseif ($rbAll.Checked) {
            $a = Build-BaseArgs $demo $chkCache.Checked
            Enqueue-And-Run @($a -join " ") "Export All ($($demo.FileName))"
        } elseif ($rbOne.Checked) {
            $n = $txtClips.Text.Trim()
            if ($n -notmatch '^\d+$') { [void][System.Windows.Forms.MessageBox]::Show("Enter a single clip number (for example 6).", "Clip Number Needed"); return }
            $a = Build-BaseArgs $demo $chkCache.Checked; $a.Add("-OnlyClip"); $a.Add($n)
            Enqueue-And-Run @($a -join " ") "Export Clip $n ($($demo.FileName))"
        } elseif ($rbRange.Checked) {
            $list = Expand-ClipSelection $txtClips.Text.Trim()
            if ($list.Count -eq 0) { [void][System.Windows.Forms.MessageBox]::Show("Enter clip numbers like 5-8 or 5,7,9.", "Clip Range Needed"); return }
            $jobs = @()
            for ($i = 0; $i -lt $list.Count; $i++) {
                $skip = $chkCache.Checked -or ($i -gt 0)
                $a = Build-BaseArgs $demo $skip; $a.Add("-OnlyClip"); $a.Add("$($list[$i])")
                $jobs += ($a -join " ")
            }
            Enqueue-And-Run $jobs "Export Clips ($($list -join ', '))"
        }
    } elseif ($script:CurrentStep -eq 3) {
        Show-Step 0
    }
})

$btnOpen.Add_Click({
    $dir = $ClipsRoot
    if ($lstDemos.SelectedItem) {
        $c = Join-Path $ClipsRoot $lstDemos.SelectedItem.BaseName
        if (Test-Path $c) { $dir = $c }
    }
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Start-Process "explorer.exe" $dir
})

$btnStop.Add_Click({
    $script:JobQueue.Clear()
    if ($script:ActiveProc -and -not $script:ActiveProc.HasExited) { try { & taskkill.exe /PID $script:ActiveProc.Id /T /F | Out-Null } catch {} }
    Stop-Process -Name cstrike, HLAE, ffmpeg -Force -ErrorAction SilentlyContinue
    Get-ChildItem $ClipsRoot -Recurse -Directory -Filter "_tmp_*" -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    $script:ActiveProc = $null
    $btnStop.Enabled = $false; $btnBack.Enabled = $true; $btnNext.Enabled = $true
    $progress.Style = "Continuous"; $progress.Value = 0
    $lblStatus.Text = "Stopped and cleaned temporary folders."
    Append-Log "=== Stopped by user ==="
})

$form.Add_FormClosing({
    $timer.Stop()
    if ($script:ActiveProc -and -not $script:ActiveProc.HasExited) { try { & taskkill.exe /PID $script:ActiveProc.Id /T /F | Out-Null } catch {} }
})


Load-Demos
Show-Step 0
. "$PSScriptRoot\..\scripts\mono-theme.ps1"
Apply-MonoTheme -Root $form
Center-LabelsOutsideList -Root $form
Add-FirstScreenTitle -Form $form
Shrink-DemoList -Root $form -MaxHeight 160
Enable-DarkTitleBar -Form $form

# --- POST-THEME RESPONSIVE LAYOUT ---
$layoutAll = {
    $cw = $form.ClientSize.Width
    $ch = $form.ClientSize.Height

    $header = $form.Controls | Where-Object { $_.Tag -eq "MonoHeader" } | Select-Object -First 1
    $bannerBottom = if ($header) { $header.Bottom } else { 74 }

    if ($lblHeader.Parent -ne $form) {
        $lblHeader.Parent.Controls.Remove($lblHeader)
        $form.Controls.Add($lblHeader)
    }
    $lblHeader.AutoSize  = $false
    $lblHeader.Dock      = 'None'
    $lblHeader.Anchor    = 'None'
    $lblHeader.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $lblHeader.SetBounds(16, ($bannerBottom + 8), [Math]::Max(200, $cw - 32), 28)
    $lblHeader.Visible   = $true
    $lblHeader.BringToFront()

    $btnY = $ch - 48
    foreach ($b in @($btnBack, $btnOpen, $btnStop, $btnNext)) {
        $b.Dock   = 'None'
        $b.Anchor = 'None'
    }
    $btnBack.Location = New-Object System.Drawing.Point(20, $btnY)
    $btnOpen.Location = New-Object System.Drawing.Point(($btnBack.Right + 12), $btnY)
    $btnNext.Location = New-Object System.Drawing.Point(($cw - $btnNext.Width - 20), $btnY)
    $btnStop.Location = New-Object System.Drawing.Point(($btnNext.Left - $btnStop.Width - 12), $btnY)

    # Keep Refresh Demo List centered directly beneath the demo list box on Step 1
    $demoFrame = $pnlStep1.Controls | Where-Object { $_.Tag -eq "MonoListFrame" } | Select-Object -First 1
    $demoRef   = if ($demoFrame) { $demoFrame } else { $lstDemos }
    if ($btnRefresh -and $demoRef) {
        $btnRefresh.Dock   = 'None'
        $btnRefresh.Anchor = 'None'
        $rx = [Math]::Max(16, [int][Math]::Floor(($pnlStep1.ClientSize.Width - $btnRefresh.Width) / 2))
        $ry = $demoRef.Bottom + 14
        $btnRefresh.Location = New-Object System.Drawing.Point($rx, $ry)
        $btnRefresh.BringToFront()
    }
    # Center every Step 3 label directly above its matching box
    $pw3 = 644
    $centerX = { param($w) [int][Math]::Floor(($pw3 - $w) / 2) }

    $chkCache.Location = New-Object System.Drawing.Point((& $centerX $chkCache.Width), 6)

    # Row 1: Kill count filter
    $lblKills.AutoSize  = $false
    $lblKills.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $lblKills.SetBounds(16, 40, ($pw3 - 32), 20)
    $lblKills.Visible   = $true
    $lblKills.BringToFront()
    $txtKills.Width    = 220
    $txtKills.Location = New-Object System.Drawing.Point((& $centerX $txtKills.Width), 64)

    # Row 2: Two side-by-side columns ($lblWin/$txtWin on left, $lblShift/$txtShift on right)
    $colW   = 290
    $gap    = 24
    $leftX  = [int][Math]::Floor(($pw3 - ($colW * 2 + $gap)) / 2)
    $rightX = $leftX + $colW + $gap

    $lblWin.AutoSize  = $false
    $lblWin.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $lblWin.SetBounds($leftX, 104, $colW, 20)
    $lblWin.Visible   = $true
    $lblWin.BringToFront()
    $txtWin.Width    = 200
    $txtWin.Location = New-Object System.Drawing.Point(($leftX + [int][Math]::Floor(($colW - $txtWin.Width) / 2)), 128)

    $lblShift.AutoSize  = $false
    $lblShift.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $lblShift.SetBounds($rightX, 104, $colW, 20)
    $lblShift.Visible   = $true
    $lblShift.BringToFront()
    $txtShift.Width    = 200
    $txtShift.Location = New-Object System.Drawing.Point(($rightX + [int][Math]::Floor(($colW - $txtShift.Width) / 2)), 128)

    # Row 3: One-taps checkbox + Survival filter centered together
    $survW     = 86 + $cmbSurv.Width
    $row3Total = $chkOneTaps.Width + 44 + $survW
    $row3X     = & $centerX $row3Total
    $chkOneTaps.Location = New-Object System.Drawing.Point($row3X, 174)
    $lblSurv.AutoSize    = $false
    $lblSurv.TextAlign   = [System.Drawing.ContentAlignment]::MiddleRight
    $lblSurv.SetBounds(($chkOneTaps.Right + 36), 174, 86, 22)
    $lblSurv.Visible     = $true
    $lblSurv.BringToFront()
    $cmbSurv.Location    = New-Object System.Drawing.Point(($lblSurv.Right + 8), 172)

    # Row 4: Clips folder label + centered box
    $lblClips.AutoSize  = $false
    $lblClips.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $lblClips.SetBounds(16, 218, ($pw3 - 32), 20)
    $lblClips.Visible   = $true
    $lblClips.BringToFront()
    $txtClips.Width    = 420
    $txtClips.Location = New-Object System.Drawing.Point((& $centerX $txtClips.Width), 242)

    $topSafe = $lblHeader.Bottom + 12
    $availH  = [Math]::Max(300, ($btnY - 12) - $topSafe)

    foreach ($pnl in @($pnlStep1, $pnlStep2, $pnlStep3, $pnlStep4)) {
        $pnl.Dock   = 'None'
        $pnl.Anchor = 'None'

        $needW = 644
        $needH = 368
        foreach ($child in $pnl.Controls) {
            if (($child.Right + 16) -gt $needW)  { $needW = $child.Right + 16 }
            if (($child.Bottom + 16) -gt $needH) { $needH = $child.Bottom + 16 }
        }
        $pnl.Size = New-Object System.Drawing.Size($needW, $needH)

        $px = [Math]::Max(16, [int][Math]::Floor(($cw - $needW) / 2))
        $py = [Math]::Max($topSafe, [int][Math]::Floor($topSafe + (($availH - $needH) / 2)))
        $pnl.Location = New-Object System.Drawing.Point($px, $py)
    }

    foreach ($b in @($btnBack, $btnOpen, $btnStop, $btnNext)) {
        $b.BringToFront()
    }
    if ($header) { $header.BringToFront() }
}

& $layoutAll
$form.Add_Shown($layoutAll)
$form.Add_SizeChanged($layoutAll)
$form.Add_FormClosing({
    if ($timer) {
        $timer.Stop()
        $timer.Dispose()
    }
})

[void]$form.ShowDialog()
$form.Dispose()


