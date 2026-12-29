# Technical & Troubleshooting Notes

## Defaults & Encoding
- **Post-kill padding:** `PostPadSec = 4.0` seconds after the final kill in each clip.
- **Tick alignment:** Automatic `TickShift` uses `-350` on 100-tick demos (scaled by `$DemoTickRate / 100.0` on lower tick rates). Outlier server ticks outside the demo median window are discarded before computing `BaseServerTick`.
- **De-duplication:** Clips whose `StartTick` falls within 2 seconds (`$DemoTickRate * 2`) of an existing clip are merged so identical streaks are not exported twice.
- **Fast-forward & HUD state:** Exports fast-forward with `host_timescale 6` and `demo_timescale 600`, restore `1x` at `$PreRollTick`, and re-apply `sv_cheats 1`, `cl_drawhud 1`, `hidehud 0`, `crosshair 1`, `hud_deathnotice_time 6`, and `hud_saytext_time 12`.
- **Encoding:** `ffmpeg` encodes H.264 (`libx264`, `yuv420p`, `-crf 17`, `-preset veryfast`, `-movflags +faststart`) with AAC audio (`192k`, `-af "aresample=first_pts=0"`).

## Common Fixes
- **Unplayable `.mp4` (`moov atom not found`):** Happens if the process is stopped or closed before `ffmpeg` finishes writing the container header. Wait until Step 4 prints `Finished.` before closing, delete the broken `.mp4`, and re-export that clip with **Use cached log (`-SkipScan`)** checked.
- **HUD, crosshair, chat, or killfeed missing in CS:S:**
  - Confirm `cl_drawhud "1"` in `cstrike\cfg\config.cfg` and avoid pressing a `toggle cl_drawhud 0 1` bind while recording POV demos.
  - Check `cstrike\custom\` for custom `HudLayout.res` overrides if elements disappear only with custom HUD mods installed.
- **Clips cutting slightly early or late on long demos:** Enter a manual value in **Manual TickShift** on Step 3 (more negative shifts earlier in the demo; closer to `0` shifts later).
- **Disk space growth after interrupted exports:** Delete any leftover `_tmp_*` staging folders under `css_clips\` and empty the Windows Recycle Bin.
- **No personal data in public files:** Keep `css_clips/`, `logs/`, `*.log`, `*.bak`, `*.dem`, `gui_job.ps1`, and `gui_run.log` excluded via `.gitignore`.
