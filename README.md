# Vivo~Dynamic EQ (Q-SYS plugin)

Multi-band dynamic EQ for Q-SYS Designer with a live graph, built-in RTA (Pre/Post) and cross-instance Copy/Paste.

- Version: 0.2.5.0 (`DynamicEQ.qplug`)
- Install: copy `DynamicEQ.qplug` to `Documents\QSC\Q-Sys Designer\Plugins\DynamicEQ\`
- Features: 1-8 bands, 1-8 channels, band-coloured knobs with readouts, Copy/Paste between instances
  (Notifications clipboard, format v2), Flat, RTA 1/3 oct default, log-taper Attack/Release.
- Tests: `py <qsys-kit>\tools\run_test.py tests\DynamicEQ_test.lua` (offline mock); `tests\draw_cost.lua`
  measures graph cost in Lua instructions (kept under 100k per tick).
- Decisions: `docs/adr/`. The original 0.1.0.1 is in `archive/`.

Note: from 0.2.5.0 Attack/Release are knob positions (log taper), so values saved by older versions read differently.
