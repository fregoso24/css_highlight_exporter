# CSS Highlights Exporter

Windows PowerShell WinForms GUI and HLAE script for scanning Counter-Strike: Source `.dem` files and exporting multi-kill highlight clips to `.mp4`.

## Requirements
- Windows 10 or 11
- Counter-Strike: Source installed via Steam
- [HLAE](https://github.com) at `C:\HLAE\HLAE.exe` (including `AfxHookSource.dll` and `ffmpeg\bin\ffmpeg.exe`) the HLAE installer comes with FFmpeg, make sure the HLAE folder is directly in the C Drive space.

## Folder Layout
- `scripts\launch_hidden.vbs` — Launches the GUI without a flashing PowerShell console window (resolves its own folder automatically).
- `scripts\gui.ps1` — 4-step responsive monochrome WinForms wizard (demo picker, scan/export mode, filter options, and scrollable live log).
- `scripts\mono-theme.ps1` — Dark monochrome styling, custom list scrollbar chrome, and Windows dark title bar helper.
- `scripts\export_css_highlights.ps1` — Demo scanner, tick resolver, HLAE recorder, and `ffmpeg` encoder.
- `css_clips\` and `logs\` — Created automatically on first run (excluded from Git via `.gitignore`).

## Setup
1. Download or clone this repository to any folder.
2. Open `scripts\export_css_highlights.ps1` and set:
   - `-PlayerName` (default placeholder: `YOUR_STEAM_NAME`)
   - `-NetworkId` (default placeholder: `[U:1:YOUR_ACCOUNT_ID]`)
   - `$CssDir` if Counter-Strike: Source is installed outside `C:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Source`
   - `$HlaeExe` if HLAE is installed outside `C:\HLAE\HLAE.exe`
3. Double-click `scripts\launch_hidden.vbs` (or run `scripts\gui.ps1` in PowerShell).

## Usage
1. **Step 1:** Pick a `.dem` file from your `cstrike` folder (click **Refresh Demo List** after adding new demos).
2. **Step 2:** Choose scan-only, all clips, a single clip number, a clip range, or clearing cached data.
3. **Step 3:** Configure filters:
   - **Use cached log (`-SkipScan`)** to reuse `logs\<demo>.log` without re-scanning in CS:S.
   - **Kill count filter** (`2`, `3+`, `2-3`, or blank for `2+`).
   - **Multi-kill window** and **Manual TickShift** (blank uses automatic tick rate scaling: `-350` at 100-tick, scaled proportionally for 66-tick).
   - **Include 1-tap headshots** and **Survival filter** (`all`, `survived`, `died`).
4. **Step 4:** Monitor the scrollable scan table (`Clip`, `Type`, `StartTick`, `EndTick`, `Kills`, `KillTicks`) and recording/encoding progress. `Clip` shows the original clip position (`OrigClip`) from the full demo even when filtered.

## Important Behavior Note (`.dem` Patching)
Before recording, `export_css_highlights.ps1` scans the target `.dem` file for the exact 21-byte embedded string `toggle cl_drawhud 0 1` (recorded into POV demos if a toggle bind was pressed live) and replaces it in place with the same-length string `toggle cl_drawhud 1 1`. Packet offsets and file size do not change, and clean demos are not rewritten. Keep a backup of any irreplaceable `.dem` file before exporting.
