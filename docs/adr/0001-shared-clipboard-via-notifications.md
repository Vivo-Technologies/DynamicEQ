# 0001: Copy/Paste between instances uses a Notifications clipboard

- Date: 2026-11-23   Status: accepted

## Context
16 mics, each with its own Dynamic EQ instance. The programmer wants to dial one in, then start the
others from that baseline. Separate plugin instances share no Lua memory and have no wiring between them.

## Decision
Copy encodes every band's settings (Enable, Freq, BW, Gain, Thresh, Ratio, Range, Attack, Release) as
JSON and publishes it on the Core-wide Notifications topic `Vivo~DynamicEQ~Clipboard`. Every instance
subscribes and keeps the latest copy. Paste applies it to the bands both instances have. Bypass and
Listen are not copied. The clipboard lives in RAM and is empty after a Core or Emulate restart.

## Rejected options
- Snapshots: they recall a whole state, they don't copy one EQ to another.
- One 16-channel plugin with independent settings per channel: a large rewrite, and one huge panel.
- Control pins wired between instances: 160+ wires, and paste would become a live link.
- Single-band copy and Paste to All: not needed for v1 (the programmer chose all bands only).

## Consequences
No wiring, and it works across any number of instances. The clipboard only works inside one Core. Two
different plugin versions share the topic, so the payload carries a format number `v`.
