$BgMain    = [System.Drawing.Color]::FromArgb(10, 10, 10)
$BgPanel   = [System.Drawing.Color]::FromArgb(18, 18, 18)
$BgBtn     = [System.Drawing.Color]::FromArgb(30, 30, 30)
$BgHover   = [System.Drawing.Color]::FromArgb(52, 52, 52)
$LineColor = [System.Drawing.Color]::FromArgb(95, 95, 95)
$FgMain    = [System.Drawing.Color]::FromArgb(245, 245, 245)
$FgMuted   = [System.Drawing.Color]::FromArgb(165, 165, 165)

$FontTitle = New-Object System.Drawing.Font("Consolas", 14, [System.Drawing.FontStyle]::Bold)
$FontBody  = New-Object System.Drawing.Font("Segoe UI", 9.5)
$FontMono  = New-Object System.Drawing.Font("Consolas", 9)

function Set-MonoButton {
    param(
        [System.Windows.Forms.Button]$Button,
        [switch]$Primary
    )
    $Button.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $Button.Cursor    = [System.Windows.Forms.Cursors]::Hand
    $Button.Font      = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
    $Button.Padding   = New-Object System.Windows.Forms.Padding(4, 0, 4, 0)
    $Button.FlatAppearance.BorderSize = 1

    # Grow width only when text would clip inside the fixed button box
    $measured = [System.Windows.Forms.TextRenderer]::MeasureText($Button.Text, $Button.Font)
    $minWidth = $measured.Width + 20
    if ($Button.Width -lt $minWidth) {
        $Button.Width = $minWidth
    }

    if ($Primary) {
        $Button.BackColor = $FgMain
        $Button.ForeColor = $BgMain
        $Button.FlatAppearance.BorderColor        = $FgMain
        $Button.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(212, 212, 212)
        $Button.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(175, 175, 175)
    } else {
        $Button.BackColor = $BgBtn
        $Button.ForeColor = $FgMain
        $Button.FlatAppearance.BorderColor        = $LineColor
        $Button.FlatAppearance.MouseOverBackColor = $BgHover
        $Button.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(72, 72, 72)
    }
}

function Apply-MonoTheme {
    param([System.Windows.Forms.Control]$Root)

    $Root.BackColor = $BgMain
    $Root.ForeColor = $FgMain
    $Root.Font      = $FontBody

    foreach ($c in $Root.Controls) {
        if ($c.Tag -eq "MonoChromeBar" -or $c.Tag -eq "MonoHeader") { continue }

        if ($c -is [System.Windows.Forms.Button]) {
            $isPrimary = $c.Text -match 'scan|export|start|run'
            Set-MonoButton -Button $c -Primary:$isPrimary

            if ($c.Text -match 'stop') {
                $btn = $c
                $btn.BackColor = [System.Drawing.Color]::FromArgb(44, 44, 44)
                $btn.ForeColor = $FgMain
                $btn.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(175, 175, 175)

                # Keep Stop visible if gui.ps1 tries to set BackColor back to black
                $btn.Add_BackColorChanged({
                    if ($this.BackColor.R -lt 25 -and $this.BackColor.G -lt 25 -and $this.BackColor.B -lt 25) {
                        $this.BackColor = [System.Drawing.Color]::FromArgb(44, 44, 44)
                        $this.ForeColor = [System.Drawing.Color]::FromArgb(245, 245, 245)
                    }
                })
                # Keep Stop readable when disabled (idle state)
                $btn.Add_Paint({
                    param($sender, $e)
                    if (-not $sender.Enabled) {
                        $rect = $sender.ClientRectangle
                        $bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(32, 32, 32))
                        $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, 120, 120), 1)
                        $e.Graphics.FillRectangle($bg, $rect)
                        $e.Graphics.DrawRectangle($pen, 0, 0, $rect.Width - 1, $rect.Height - 1)
                        [System.Windows.Forms.TextRenderer]::DrawText(
                            $e.Graphics,
                            $sender.Text,
                            $sender.Font,
                            $rect,
                            [System.Drawing.Color]::FromArgb(190, 190, 190),
                            ([System.Windows.Forms.TextFormatFlags]::HorizontalCenter -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter)
                        )
                        $bg.Dispose()
                        $pen.Dispose()
                    }
                })
            }
        }
        elseif ($c -is [System.Windows.Forms.TextBox] -or $c -is [System.Windows.Forms.RichTextBox]) {
            $c.BackColor   = $BgPanel
            $c.ForeColor   = $FgMain
            $c.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
            $c.Font        = $FontMono
        }
        elseif ($c -is [System.Windows.Forms.ListBox] -or $c -is [System.Windows.Forms.CheckedListBox]) {
            $c.BackColor   = $BgPanel
            $c.ForeColor   = $FgMain
            $c.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
            $c.Font        = $FontMono
        }
        elseif ($c -is [System.Windows.Forms.ComboBox]) {
            $c.BackColor = $BgPanel
            $c.ForeColor = $FgMain
            $c.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        }
        elseif ($c -is [System.Windows.Forms.GroupBox]) {
            $c.BackColor = $BgMain
            $c.ForeColor = $FgMuted
            Apply-MonoTheme -Root $c
        }
        elseif ($c -is [System.Windows.Forms.Panel] -or $c -is [System.Windows.Forms.TabPage]) {
            $c.BackColor = $BgMain
            $c.ForeColor = $FgMain
            Apply-MonoTheme -Root $c
        }
        elseif ($c -is [System.Windows.Forms.Label]) {
            $c.ForeColor = $FgMain
        }
    }
}

function Enable-DarkTitleBar {
    param([System.Windows.Forms.Form]$Form)

    if (-not ("Win32.Dwm" -as [type])) {
        Add-Type -Namespace Win32 -Name Dwm -MemberDefinition @"
[System.Runtime.InteropServices.DllImport("dwmapi.dll")]
public static extern int DwmSetWindowAttribute(System.IntPtr hwnd, int attr, ref int attrValue, int attrSize);
"@
    }
    $Form.Add_Shown({
        $dark = 1
        [Win32.Dwm]::DwmSetWindowAttribute($this.Handle, 20, [ref]$dark, 4) | Out-Null
    })
}

function Add-FirstScreenTitle {
    param(
        [System.Windows.Forms.Form]$Form,
        [string]$Title = "CSS HIGHLIGHTS",
        [string]$Subtitle = "DEMO CLIP EXPORTER"
    )

    $headerHeight = 68

    foreach ($ctrl in $Form.Controls) {
        if ($ctrl.Tag -eq "MonoChromeBar" -or $ctrl.Tag -eq "MonoHeader") { continue }
        $isBottomAnchored = ($ctrl.Anchor -band [System.Windows.Forms.AnchorStyles]::Bottom) -ne 0
        if (-not $isBottomAnchored) {
            $ctrl.Top += $headerHeight
        }
    }
    $Form.Height += $headerHeight

    $topOffset = if ($Form.FormBorderStyle -eq [System.Windows.Forms.FormBorderStyle]::None) { 35 } else { 0 }

    $header = New-Object System.Windows.Forms.Panel
    $header.Tag       = "MonoHeader"
    $header.Location  = New-Object System.Drawing.Point(1, $topOffset)
    $header.Size      = New-Object System.Drawing.Size(($Form.ClientSize.Width - 2), $headerHeight)
    $header.Anchor    = "Top,Left,Right"
    $header.BackColor = [System.Drawing.Color]::FromArgb(10, 10, 10)

    $lblTitle = New-Object System.Windows.Forms.Label
    $lblTitle.Text      = $Title
    $lblTitle.Font      = New-Object System.Drawing.Font("Consolas", 16, [System.Drawing.FontStyle]::Bold)
    $lblTitle.ForeColor = [System.Drawing.Color]::FromArgb(245, 245, 245)
    $lblTitle.AutoSize  = $false
    $lblTitle.Size      = New-Object System.Drawing.Size($header.Width, 32)
    $lblTitle.Location  = New-Object System.Drawing.Point(0, 10)
    $lblTitle.Anchor    = "Top,Left,Right"
    $lblTitle.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter

    $lblSub = New-Object System.Windows.Forms.Label
    $lblSub.Text      = $Subtitle
    $lblSub.Font      = New-Object System.Drawing.Font("Consolas", 8.5, [System.Drawing.FontStyle]::Regular)
    $lblSub.ForeColor = [System.Drawing.Color]::FromArgb(155, 155, 155)
    $lblSub.AutoSize  = $false
    $lblSub.Size      = New-Object System.Drawing.Size($header.Width, 18)
    $lblSub.Location  = New-Object System.Drawing.Point(0, 42)
    $lblSub.Anchor    = "Top,Left,Right"
    $lblSub.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter

    $divider = New-Object System.Windows.Forms.Panel
    $divider.Size      = New-Object System.Drawing.Size(($header.Width - 32), 1)
    $divider.Location  = New-Object System.Drawing.Point(16, ($headerHeight - 1))
    $divider.Anchor    = "Bottom,Left,Right"
    $divider.BackColor = [System.Drawing.Color]::FromArgb(58, 58, 58)

    $header.Controls.Add($lblTitle)
    $header.Controls.Add($lblSub)
    $header.Controls.Add($divider)
    $Form.Controls.Add($header)
}

function Center-LabelsOutsideList {
    param([System.Windows.Forms.Control]$Root)

    foreach ($c in $Root.Controls) {
        if ($c.Tag -eq "MonoChromeBar" -or $c.Tag -eq "MonoHeader") { continue }

        if ($c -is [System.Windows.Forms.ListBox] -or $c -is [System.Windows.Forms.CheckedListBox]) {
            continue
        }
        elseif ($c -is [System.Windows.Forms.Label]) {
            $sharesRow = $false
            foreach ($other in $Root.Controls) {
                if ($other -eq $c -or $other -is [System.Windows.Forms.Label]) { continue }
                if ([Math]::Abs($other.Top - $c.Top) -lt 20) {
                    $sharesRow = $true
                    break
                }
            }
            $c.BackColor = [System.Drawing.Color]::Transparent
            $c.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
            if (-not $sharesRow) {
                $measured = [System.Windows.Forms.TextRenderer]::MeasureText($c.Text, $c.Font)
                $c.AutoSize = $false
                $c.Left     = 16
                $c.Height   = [Math]::Max(18, $measured.Height + 4)
                $c.Width    = [Math]::Max(40, $Root.ClientSize.Width - 32)
            }
            $c.BringToFront()
        }
        elseif ($c -is [System.Windows.Forms.Panel] -or $c -is [System.Windows.Forms.GroupBox] -or $c -is [System.Windows.Forms.TabPage]) {
            Center-LabelsOutsideList -Root $c
        }
    }
}

function Enable-DarkScrollbar {
    param([System.Windows.Forms.Control]$Control)

    if (-not ("Win32.UxTheme" -as [type])) {
        Add-Type -Namespace Win32 -Name UxTheme -MemberDefinition @"
[System.Runtime.InteropServices.DllImport("uxtheme.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern int SetWindowTheme(System.IntPtr hWnd, string pszSubAppName, string pszSubIdList);
"@
    }

    if ($Control.IsHandleCreated) {
        [Win32.UxTheme]::SetWindowTheme($Control.Handle, "DarkMode_Explorer", $null) | Out-Null
    }
    $Control.Add_HandleCreated({
        [Win32.UxTheme]::SetWindowTheme($this.Handle, "DarkMode_Explorer", $null) | Out-Null
    })
}

function Find-ControlsRecursive {
    param([System.Windows.Forms.Control]$Root)
    $list = New-Object System.Collections.Generic.List[System.Windows.Forms.Control]
    foreach ($c in $Root.Controls) {
        $list.Add($c)
        if ($c.HasChildren) {
            foreach ($sub in (Find-ControlsRecursive -Root $c)) {
                $list.Add($sub)
            }
        }
    }
    return $list
}

function Add-DarkListChrome {
    param(
        [System.Windows.Forms.ListBox]$ListBox,
        [System.Drawing.Color]$BorderColor = ([System.Drawing.Color]::FromArgb(72, 72, 72)),
        [System.Drawing.Color]$TrackColor  = ([System.Drawing.Color]::FromArgb(20, 20, 20)),
        [System.Drawing.Color]$ThumbColor  = ([System.Drawing.Color]::FromArgb(72, 72, 72))
    )

    $parent = $ListBox.Parent
    if (-not $parent -or $parent.Tag -eq "MonoListFrame") { return }

    # Outer 1px dark-gray frame that clips the native light scrollbar edges
    $frame = New-Object System.Windows.Forms.Panel
    $frame.Tag       = "MonoListFrame"
    $frame.Location  = $ListBox.Location
    $frame.Size      = $ListBox.Size
    $frame.BackColor = $BorderColor
    $frame.Padding   = New-Object System.Windows.Forms.Padding(1)
    $parent.Controls.Add($frame)

    $sbWidth = 10
    $innerW  = [Math]::Max(40, $frame.ClientSize.Width - 2)
    $innerH  = [Math]::Max(40, $frame.ClientSize.Height - 2)

    # Clip viewport hides the native scrollbar while keeping wheel & drag scrolling working
    $clip = New-Object System.Windows.Forms.Panel
    $clip.Location  = New-Object System.Drawing.Point(1, 1)
    $clip.Size      = New-Object System.Drawing.Size(($innerW - $sbWidth), $innerH)
    $clip.BackColor = $ListBox.BackColor
    $frame.Controls.Add($clip)

    $nativeV = [System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth
    $nativeH = [System.Windows.Forms.SystemInformation]::HorizontalScrollBarHeight

    $ListBox.BorderStyle         = [System.Windows.Forms.BorderStyle]::None
    $ListBox.IntegralHeight      = $false
    $ListBox.HorizontalScrollbar = $false
    $ListBox.ScrollAlwaysVisible = $true
    $ListBox.Location            = New-Object System.Drawing.Point(0, 0)
    $ListBox.Size                = New-Object System.Drawing.Size(($clip.Width + $nativeV), ($clip.Height + $nativeH))

    $parent.Controls.Remove($ListBox)
    $clip.Controls.Add($ListBox)

    # Matching dark-gray vertical scrollbar track + thumb
    $track = New-Object System.Windows.Forms.Panel
    $track.Location  = New-Object System.Drawing.Point(($innerW - $sbWidth + 1), 1)
    $track.Size      = New-Object System.Drawing.Size($sbWidth, $innerH)
    $track.BackColor = $TrackColor
    $frame.Controls.Add($track)

    $thumb = New-Object System.Windows.Forms.Panel
    $thumb.Width     = $sbWidth - 2
    $thumb.Left      = 1
    $thumb.Top       = 1
    $thumb.Height    = [Math]::Max(24, [int]($innerH * 0.45))
    $thumb.BackColor = $ThumbColor
    $track.Controls.Add($thumb)

    $syncThumb = {
        $visible = [Math]::Max(1, [int][Math]::Floor($ListBox.ClientSize.Height / [Math]::Max(1, $ListBox.ItemHeight)))
        $total   = [Math]::Max($visible, $ListBox.Items.Count)
        $maxTop  = [Math]::Max(0, $total - $visible)
        $trackH  = [Math]::Max(10, $track.ClientSize.Height - 2)

        if ($maxTop -le 0) {
            $thumb.Top    = 1
            $thumb.Height = $trackH
        } else {
            $thumbH       = [Math]::Max(22, [int]($trackH * ($visible / $total)))
            $ratio        = [Math]::Min(1.0, [Math]::Max(0.0, $ListBox.TopIndex / $maxTop))
            $thumb.Height = $thumbH
            $thumb.Top    = 1 + [int](($trackH - $thumbH) * $ratio)
        }
    }.GetNewClosure()

    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 50
    $timer.Add_Tick($syncThumb)
    $timer.Start()

    $dragState = @{ Active = $false; OffsetY = 0 }
    $thumb.Add_MouseDown({
        param($s, $e)
        if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
            $dragState.Active  = $true
            $dragState.OffsetY = $e.Y
        }
    }.GetNewClosure())
    $thumb.Add_MouseUp({ $dragState.Active = $false }.GetNewClosure())
    $thumb.Add_MouseMove({
        param($s, $e)
        if (-not $dragState.Active) { return }
        $visible = [Math]::Max(1, [int][Math]::Floor($ListBox.ClientSize.Height / [Math]::Max(1, $ListBox.ItemHeight)))
        $maxTop  = [Math]::Max(0, $ListBox.Items.Count - $visible)
        $usable  = [Math]::Max(1, $track.ClientSize.Height - 2 - $thumb.Height)
        $newY    = [Math]::Min($usable, [Math]::Max(0, $thumb.Top + $e.Y - $dragState.OffsetY - 1))
        $ListBox.TopIndex = [int][Math]::Round(($newY / $usable) * $maxTop)
    }.GetNewClosure())
}

function Shrink-DemoList {
    param(
        [System.Windows.Forms.Control]$Root,
        [int]$MaxHeight = 160
    )

    $all = Find-ControlsRecursive -Root $Root

    $header = $all | Where-Object { $_.Tag -eq "MonoHeader" } | Select-Object -First 1
    if ($header) {
        if ($header.Height -lt 74) {
            $header.Height = 74
        }
        $header.BringToFront()
    }

    $list = $all | Where-Object {
        $_ -is [System.Windows.Forms.ListBox] -or $_ -is [System.Windows.Forms.CheckedListBox]
    } | Select-Object -First 1
    if (-not $list) { return }

    $list.IntegralHeight = $false
    if ($list.Height -gt $MaxHeight) {
        $list.Height = $MaxHeight
    }

    # Wrap the ListBox in the dark-gray frame and scrollbar first so we position the outer frame
    Add-DarkListChrome -ListBox $list
    $box = if ($list.Parent -and $list.Parent.Parent -and $list.Parent.Parent.Tag -eq "MonoListFrame") {
        $list.Parent.Parent
    } else {
        $list
    }

    $stepLabel   = $all | Where-Object { $_ -is [System.Windows.Forms.Label] -and $_.Text -match 'step\s*\d+\s*of\s*\d+' } | Select-Object -First 1
    $selectLabel = $all | Where-Object { $_ -is [System.Windows.Forms.Label] -and $_.Text -match 'select\s+a\s+\.?dem' } | Select-Object -First 1

    # Put both labels into the same container as the demo box so coordinates always match
    $container = $box.Parent
    foreach ($lbl in @($stepLabel, $selectLabel)) {
        if ($lbl -and $lbl.Parent -ne $container) {
            $lbl.Parent.Controls.Remove($lbl)
            $container.Controls.Add($lbl)
        }
    }

    $form = $Root.FindForm()
    $baseWidth = $box.Width

    $layoutBlock = {
        $cw = $container.ClientSize.Width
        $ch = $container.ClientSize.Height

        # Measure top clearance below MonoHeader inside container coordinates
        $topLimit = 14
        if ($header) {
            $hdrBottomInRoot = $header.Bottom
            $containerTopInRoot = 0
            $walk = $container
            while ($walk -and $walk -ne $form) {
                $containerTopInRoot += $walk.Top
                $walk = $walk.Parent
            }
            $topLimit = [Math]::Max(14, ($hdrBottomInRoot - $containerTopInRoot) + 12)
        }

        # Measure bottom clearance above the lowest action buttons (Refresh / Back / Next)
        $bottomLimit = $ch - 14
        foreach ($other in $container.Controls) {
            if ($other -eq $box -or $other -eq $header -or $other -eq $stepLabel -or $other -eq $selectLabel) { continue }
            if ($other.Tag -eq "MonoHeader" -or $other.Tag -eq "MonoChromeBar") { continue }
            if ($other -is [System.Windows.Forms.Button] -and $other.Top -gt ($ch * 0.55)) {
                $bottomLimit = [Math]::Min($bottomLimit, $other.Top - 12)
            }
        }

        # Size and measure both labels cleanly
        $labelGap = 4
        $blockLabelH = 0
        foreach ($lbl in @($stepLabel, $selectLabel)) {
            if (-not $lbl) { continue }
            $measured = [System.Windows.Forms.TextRenderer]::MeasureText($lbl.Text, $lbl.Font)
            $lbl.AutoSize  = $false
            $lbl.Height    = [Math]::Max(20, $measured.Height + 4)
            $lbl.Left      = 16
            $lbl.Width     = [Math]::Max(40, $cw - 32)
            $lbl.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
            $lbl.Visible   = $true
            $blockLabelH  += $lbl.Height + $labelGap
        }
        if ($blockLabelH -gt 0) {
            $blockLabelH += 4
        }

        # Center the combined [Step 1 + Select .dem + Demo Box] stack vertically and horizontally
        $totalGroupH = $blockLabelH + $box.Height
        $availableH  = [Math]::Max($totalGroupH, $bottomLimit - $topLimit)
        $groupTop    = $topLimit + [int][Math]::Floor(($availableH - $totalGroupH) / 2)
        if ($groupTop -lt $topLimit) { $groupTop = $topLimit }

        $y = $groupTop
        if ($stepLabel) {
            $stepLabel.Top = $y
            $stepLabel.BringToFront()
            $y += $stepLabel.Height + $labelGap
        }
        if ($selectLabel) {
            $selectLabel.Top = $y
            $selectLabel.BringToFront()
            $y += $selectLabel.Height + $labelGap + 4
        }

        $box.Width = [Math]::Min([Math]::Max($baseWidth, [int]($cw * 0.72)), $cw - 32)
        $box.Left  = [Math]::Max(16, [int][Math]::Floor(($cw - $box.Width) / 2))
        $box.Top   = $y
        $box.BringToFront()

        # Keep inner viewport and custom dark-gray scrollbar aligned when resizing/maximizing
        if ($box.Tag -eq "MonoListFrame" -and $box.Controls.Count -ge 2) {
            $sbWidth = 10
            $innerW  = [Math]::Max(40, $box.ClientSize.Width - 2)
            $innerH  = [Math]::Max(40, $box.ClientSize.Height - 2)
            $clip    = $box.Controls[0]
            $track   = $box.Controls[1]
            $clip.Size      = New-Object System.Drawing.Size(($innerW - $sbWidth), $innerH)
            $track.Location = New-Object System.Drawing.Point(($innerW - $sbWidth + 1), 1)
            $track.Size     = New-Object System.Drawing.Size($sbWidth, $innerH)
            $nativeV = [System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth
            $nativeH = [System.Windows.Forms.SystemInformation]::HorizontalScrollBarHeight
            $list.Size = New-Object System.Drawing.Size(($clip.Width + $nativeV), ($clip.Height + $nativeH))
        }

        if ($header) {
            $header.BringToFront()
        }
    }.GetNewClosure()

    & $layoutBlock
    if ($form) {
        $form.Add_Shown($layoutBlock)
        $form.Add_Resize($layoutBlock)
    }
}

