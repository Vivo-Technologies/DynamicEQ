# 0002: One embedded RTA, fed through a Pre/Post selector mixer

- Date: 2026-11-23   Status: accepted

## Context
The programmer wants an RTA of the signal drawn behind the EQ curve, switchable between the input
(pre) and the output (post). With 16 instances on one Core, DSP and Lua redraw load count.

## Decision
Embed one `rta_bandpass` (bands set by property, default 31 = 1/3 octave) fed by a `mixer` with 2N
inputs and 1 output. Inputs 1..N are the plugin inputs (pre), inputs N+1..2N the last stage's outputs
(post), summed at -20log10(N) dB. The Pre/Post button mutes one set. The RTA toggle button starts off,
so the graph only redraws every tick while someone is looking.

## Rejected options
- Two RTAs (pre and post): twice the DSP for a view you look at one side of at a time.
- RTA always on: 16 instances each sending an SVG every tick for nothing.

## Consequences
The control names of `rta_bandpass` are not published, so the code tries candidate names and Debug
Print dumps the real ones. Band centre frequencies are assumed to be 1 kHz-aligned fractional octaves.
