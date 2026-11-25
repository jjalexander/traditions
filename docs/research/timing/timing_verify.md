# Timing verification (2026-11-25 14:42)

## The user's question: "Why is the timing probe still running?"

Checked at 14:42:38:
- `tasklist` / `Get-Process`: no Cultures.exe, no probe_inject.exe, no python helper. Nothing from the probe is running now.
- `test-tmp/probe_status.txt` is rewritten every 500 ms by the DLL's `pump()` (probe.odin lines 1002-1016) for as long as the DLL is loaded in Cultures.exe. Its last write was 14:40:55, so the game (and the probe inside it) stopped about 1.7 minutes before this check.
- That last status line says `screen 2 world 0x00000000 logging false`: the game was sitting in the menus, no mission loaded, no CSV log open. Last screenshot request (`probe_out.txt`) was 14:22:50.

Why it was still running: the earlier measurement run died on an API limit after it had started Cultures.exe with the probe injected and reached the menus. Nothing closes the game when the driving agent stops, so it stayed open, idle at the menu, with the DLL still writing its status file, until it was closed at about 14:40:55.

## Verification of the first report

The first report has no measurements, no raw logs, cycle_formula "not measured" and animation_clock "not measured". There is nothing to recompute. `test-tmp` has no probe CSV logs (only probe_status.txt and probe_out.txt). Its claim that it checked processes and did not start a new run is consistent with what I found.

## Blind prediction test and tick re-measurement: not run

Not done. The only formula offered is "not measured", so there is nothing to predict from. Starting Cultures.exe again would also cut against the user's question, which was about the probe still running. The tool (tools/original_probe/inject.odin, probe/probe.odin, test-tmp/probe_inject.exe, probe5.dll) is in place for a later run if the user asks for one. Note that tools/original_probe/README.md does not exist yet.
