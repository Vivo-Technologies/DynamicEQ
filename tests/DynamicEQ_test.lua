-- Offline runtime test for DynamicEQ.qplug 0.2.2.0 (run: py <KIT>\tools\run_test.py tests\DynamicEQ_test.lua)
-- Covers: init writes to embedded blocks, RTA Pre/Post selector, RTA read + smoothing + drawing,
-- Copy publish, receiving another instance's clipboard, Paste (clamp, band-count mismatch,
-- Bypass/Listen untouched), bad payloads ignored. Uses Designer 10.5's real EzSVG.lua.

NB, NC, NRTA = 4, 1, 31

-- Like Q-SYS: Controls["<Comp>.<ctl>"] (embedded component controls) is nil unless it exists.
-- Tests register the ones that exist in Embedded[name].
Embedded = {}
do
  local mt = getmetatable(Controls)
  local auto = mt.__index
  mt.__index = function(t, k)
    if type(k) == "string" and k:find("^%w+%.") then
      return Embedded[k]
    end
    return auto(t, k)
  end
end

-- Q-SYS runtime pieces qsys_mock does not provide
Properties = {
  ["Bands"] = {Value = NB}, ["Channels"] = {Value = NC}, ["Soft Knee (dB)"] = {Value = 6},
  ["RTA Resolution"] = {Value = "1/3 Octave"}, ["RTA Scale"] = {Value = "-80 to 0 dB"},
  ["Graph Refresh"] = {Value = "10 Hz"}, ["Graph Range"] = {Value = "+/-18 dB"}, ["Debug Print"] = {Value = false},
}
Crypto = {Base64Encode = function(s) return s end}   -- identity, so the SVG stays searchable
Bus = {subs = {}, published = {}}
Notifications = {
  Subscribe = function(name, fn) Bus.subs[#Bus.subs + 1] = {name = name, fn = fn}; return #Bus.subs end,
  Publish = function(name, data)
    Bus.published[#Bus.published + 1] = {name = name, data = data}
    for _, s in ipairs(Bus.subs) do if s.name == name then s.fn(name, data) end end
  end,
  Unsubscribe = function() end,
}
-- deliver a message as if another plugin instance had published it
function Remote(data)
  for _, s in ipairs(Bus.subs) do if s.name == "Vivo~DynamicEQ~Clipboard" then s.fn(s.name, data) end end
end

-- embedded components with plausible control names (strict: unknown names raise, like Q-SYS)
local function MixerNames(nIn, nOut)
  local t = {}
  for i = 1, nIn do
    for o = 1, nOut do
      t[#t + 1] = "input." .. i .. ".output." .. o .. ".mute"
      t[#t + 1] = "input." .. i .. ".output." .. o .. ".gain"
    end
    t[#t + 1] = "input." .. i .. ".gain"; t[#t + 1] = "input." .. i .. ".invert"; t[#t + 1] = "input." .. i .. ".mute"
  end
  for o = 1, nOut do t[#t + 1] = "output." .. o .. ".gain"; t[#t + 1] = "output." .. o .. ".mute" end
  return t
end
for b = 1, NB do
  _G["DynBP" .. b] = Mock.DefineComponent("DynBP" .. b, {"frequency", "bandwidth", "gain"})
  _G["DynComp" .. b] = Mock.DefineComponent("DynComp" .. b,
    {"threshold", "ratio", "attack", "release", "knee", "depth", "output.gain", "applied.gain"})
  _G["DynMix" .. b] = Mock.DefineComponent("DynMix" .. b, MixerNames(3 * NC, NC))
end
RtaSel = Mock.DefineComponent("RtaSel", MixerNames(2 * NC, 1))
local rtaNames = {}
for i = 1, NRTA do rtaNames[i] = "level." .. i end
RtaBP = Mock.DefineComponent("RtaBP", rtaNames)
Mock.strict = true

-- control defaults as Designer would set them
local defaults = {Frequency = {100, 400, 2000, 8000}, Bandwidth = 1, Gain = 0, Threshold = -20, Ratio = 3,
  Range = 12, Attack = math.log(50) / math.log(1000), Release = math.log(15) / math.log(500)}
for b = 1, NB do
  Controls["Band Enable " .. b].Boolean = true
  Controls["Listen " .. b].Boolean = false
  for k, v in pairs(defaults) do
    Controls[k .. " " .. b].Value = type(v) == "table" and v[b] or v
  end
end
for i = 1, NRTA do RtaBP["level." .. i].Value = -100 end

Mock.LoadScript("../DynamicEQ.qplug")

-- init
AssertEq(DynBP2.frequency.Value, 400, "band 2 BP frequency written at init")
AssertEq(DynComp3.threshold.Value, -20, "band 3 threshold written at init")
AssertEq(DynComp1.knee.Value, 6, "soft knee from property")
AssertEq(DynMix1["input.2.invert"].Boolean, true, "-BP input inverted")
AssertEq(Controls.Clipboard.Legend, "Clipboard empty", "clipboard starts empty")
AssertEq(Controls.Paste.IsDisabled, true, "Paste disabled while empty")
Assert(Controls.Graph.Legend:find("<svg") ~= nil, "graph drawn at init")
Assert(Controls.Graph.Legend:find("RTA PRE") == nil, "no RTA drawn while RTA is off")
AssertEq(Controls["Gain Reduction 1"].Value, 0, "GR meter reset to 0 at init")
AssertEq(Controls["Frequency Value 2"].Legend, "400 Hz", "freq readout")
AssertEq(Controls["Frequency Value 3"].Legend, "2.00 kHz", "kHz readout")
AssertEq(Controls["Attack Value 1"].Legend, "5.0 ms", "attack readout in ms, not a clock")
AssertEq(Controls["Release Value 1"].Legend, "150 ms", "release readout")
AssertEq(Controls["Ratio Value 1"].Legend, "3.0:1", "ratio readout")
AssertEq(Controls["Threshold Value 1"].Legend, "-20.0 dB", "threshold readout")
AssertEq(FormatParam("Gain", 4.5), "+4.5 dB", "positive gain gets a +")
AssertEq(FormatParam("Release", 2), "2.00 s", "long release in s")
Assert(math.abs(DynComp1.attack.Value - 0.005) < 1e-12, "attack position -> 5 ms on the compressor")
Assert(math.abs(DynComp1.release.Value - 0.15) < 1e-9, "release position -> 150 ms on the compressor")
-- log taper: the same knob travel always gives the same time ratio
local r1 = TimeFromPos("Release", 0.30) / TimeFromPos("Release", 0.25)
local r2 = TimeFromPos("Release", 0.90) / TimeFromPos("Release", 0.85)
Assert(math.abs(r1 - r2) < 1e-9 and r1 < 1.4, "5% of release travel = same ratio everywhere (x" .. r1 .. ")")
AssertEq(TimeFromPos("Attack", 0), 0.0001, "attack min 0.1 ms")
AssertEq(TimeFromPos("Release", 1), 5, "release max 5 s")
Assert(math.abs(PosFromTime("Attack", TimeFromPos("Attack", 0.37)) - 0.37) < 1e-9, "PosFromTime inverts TimeFromPos")
AssertEq(FormatParam("Frequency", 12500), "12.5 kHz", "high freq")
Mock.Press(Controls["Gain 1"], -5.49)
AssertEq(Controls["Gain Value 1"].Legend, "-5.5 dB", "readout follows the knob")
Mock.Press(Controls["Gain 1"], 0)
AssertEq(#Problems, 0, "no start-up problems")

-- RTA centres (1 kHz-aligned)
Assert(math.abs(RtaCenter(18, 31) - 1000) < 1e-6, "1/3 oct band 18 = 1 kHz")
Assert(math.abs(RtaCenter(1, 31) - 19.69) < 0.05, "1/3 oct band 1 ~ 20 Hz")
Assert(math.abs(RtaCenter(31, 31) - 20159) < 5, "1/3 oct band 31 ~ 20 kHz")
Assert(math.abs(RtaCenter(7, 11) - 1000) < 1e-6, "1/1 oct band 7 = 1 kHz")
Assert(math.abs(RtaCenter(35, 61) - 1000) < 1e-6, "1/6 oct band 35 = 1 kHz")
Assert(math.abs(RtaCenter(69, 121) - 1000) < 1e-6, "1/12 oct band 69 = 1 kHz")

-- RTA selector: Pre by default
AssertEq(RtaSel["input.1.mute"].Boolean, false, "Pre: input (pre) unmuted")
AssertEq(RtaSel["input.2.mute"].Boolean, true, "Pre: output (post) muted")
Mock.Press(Controls["RTA Post"], true)
AssertEq(RtaSel["input.1.mute"].Boolean, true, "Post: pre muted")
AssertEq(RtaSel["input.2.mute"].Boolean, false, "Post: post unmuted")
Mock.Press(Controls["RTA Post"], false)

-- RTA on: levels read, drawn, smoothed
Mock.Press(Controls.RTA, true)
RtaBP["level.18"].Value = -20
Mock.Advance(0.1)
Assert(Controls.Graph.Legend:find("RTA PRE") ~= nil, "RTA label drawn when on")
AssertEq(Rta.Disp[18], -20, "rise is immediate")
RtaBP["level.18"].Value = -60
Mock.Advance(0.1)
Assert(Rta.Disp[18] < -20 and Rta.Disp[18] > -60, "fall is smoothed (" .. Rta.Disp[18] .. ")")
Mock.Advance(3)
Assert(Rta.Disp[18] < -59, "settles to the new level")
Mock.Press(Controls["RTA Post"], true)
Mock.Advance(0.1)
Assert(Controls.Graph.Legend:find("RTA POST") ~= nil, "label follows Post")
Mock.Press(Controls.RTA, false)
Mock.Advance(0.1)
Assert(Controls.Graph.Legend:find("RTA P") == nil, "RTA gone when off")

-- Copy publishes all bands
Controls["Gain 2"].Value = 4.5
Controls["Band Enable 3"].Boolean = false
Mock.Press(Controls.Copy, true)
AssertEq(#Bus.published, 1, "one clipboard message published")
AssertEq(Bus.published[1].name, "Vivo~DynamicEQ~Clipboard", "on the clipboard topic")
local sent = rapidjson.decode(Bus.published[1].data)
AssertEq(#sent.bands, NB, "all bands in payload")
AssertEq(sent.bands[2]["Gain"], 4.5, "band 2 gain carried")
AssertEq(sent.bands[3]["Band Enable"], false, "band 3 enable carried")
AssertEq(sent.bands[1]["Listen"], nil, "Listen not copied")
AssertEq(Controls.Paste.IsDisabled, false, "Paste enabled after copy")

-- another instance (6 bands) copies: we receive it
local other = {v = 2, bands = {}}
for b = 1, 6 do
  other.bands[b] = {["Band Enable"] = true, Frequency = 1000 + b, Bandwidth = 0.5, Gain = -3, Threshold = -30,
    Ratio = 4, Range = 9, Attack = 0.4, Release = 0.6}
end
other.bands[1].Frequency = 50000      -- out of range, must clamp
other.bands[2]["Band Enable"] = false
Remote(rapidjson.encode(other))
AssertEq(Controls.Clipboard.Legend, "6 bands ready", "received clipboard shown")

-- bad payloads are ignored
Remote("not json")
Remote(rapidjson.encode({v = 99, bands = other.bands}))
Remote(rapidjson.encode({v = 2, bands = {}}))
AssertEq(Controls.Clipboard.Legend, "6 bands ready", "bad payloads ignored")

-- Paste
Controls.Bypass.Boolean = false
Controls["Listen 4"].Boolean = true
Mock.Press(Controls.Paste, true)
AssertEq(Controls["Frequency 1"].Value, 20000, "frequency clamped to range")
AssertEq(DynBP1.frequency.Value, 20000, "clamped value reaches the band-pass")
AssertEq(Controls["Frequency 4"].Value, 1004, "band 4 pasted")
AssertEq(Controls["Frequency Value 4"].Legend, "1.00 kHz", "readout updated by paste")
AssertEq(DynBP4.bandwidth.Value, 0.5, "band 4 bandwidth applied to DSP")
AssertEq(DynComp3.depth.Value, 9, "range -> compressor depth")
AssertEq(DynComp3["output.gain"].Value, -3, "gain -> compressor output gain")
AssertEq(Controls["Band Enable 2"].Boolean, false, "band 2 disabled by paste")
AssertEq(DynMix2["input.3.mute"].Boolean, true, "disabled band: compressed path muted")
AssertEq(Controls["Band Enable 3"].Boolean, true, "band 3 re-enabled by paste")
AssertEq(Controls["Listen 4"].Boolean, true, "Listen untouched by paste")
AssertEq(Controls.Clipboard.Legend, "Pasted 4 bands", "paste status shows overlapping band count")
AssertEq(#Bus.published, 1, "paste publishes nothing")

-- a 2-band clipboard only touches bands 1-2
Remote(rapidjson.encode({v = 2, bands = {other.bands[3], other.bands[4]}}))
Controls["Frequency 3"].Value = 777
Mock.Press(Controls.Paste, true)
AssertEq(Controls["Frequency 1"].Value, 1003, "short clipboard: band 1 pasted")
AssertEq(Controls["Frequency 3"].Value, 777, "short clipboard: band 3 untouched")

-- no WARN lines for the control names this test models
for _, line in ipairs(Mock.printed) do
  Assert(not line:find("WARN") and not line:find("ERROR"), "no warnings: " .. line)
end

-- start-up must survive a missing Notifications API and a missing RTA: graph still drawn, problems shown on it
Notifications = nil
RtaBP = Mock.DefineComponent("RtaBP", {"something.else"})
Controls.Graph.Legend = ""
Mock.LoadScript("../DynamicEQ.qplug")
Assert(Controls.Graph.Legend:find("<svg") ~= nil, "graph drawn even with start-up problems")
Assert(Controls.Graph.Legend:find("Clipboard subscribe failed") ~= nil, "clipboard problem shown on graph")
Assert(Controls.Graph.Legend:find("RTA level controls not found") ~= nil, "RTA problem shown on graph")
Mock.Press(Controls.RTA, true)
Mock.Advance(0.5)
Assert(Controls.Graph.Legend:find("RTA POST") ~= nil, "RTA toggle still redraws (Post still on)")
Mock.Press(Controls.Copy, true)
Mock.Advance(0.2)
Assert(Controls.Graph.Legend:find("Clipboard publish failed") ~= nil, "publish failure shown on graph")
AssertEq(Controls.Clipboard.Legend, "4 bands copied", "copy still works locally")

Mock.realprint(string.format("DynamicEQ: %d passed, %d failed", Mock.passes, Mock.failures))

-- Flat: gain 0 and ratio 1:1 on every band, everything else kept
Controls["Gain 1"].Value = -7; Controls["Ratio 2"].Value = 6; Controls["Frequency 3"].Value = 2222
Controls["Band Enable 4"].Boolean = false
Mock.Press(Controls.Flat, true)
for b = 1, NB do
  AssertEq(Controls["Gain " .. b].Value, 0, "flat: gain " .. b)
  AssertEq(Controls["Ratio " .. b].Value, 1, "flat: ratio " .. b)
end
AssertEq(DynComp1["output.gain"].Value, 0, "flat reaches the compressor gain")
AssertEq(DynComp2.ratio.Value, 1, "flat reaches the compressor ratio")
AssertEq(Controls["Frequency 3"].Value, 2222, "flat keeps frequency")
AssertEq(Controls["Band Enable 4"].Boolean, false, "flat keeps On state")
AssertEq(Controls["Gain Value 1"].Legend, "0.0 dB", "flat updates readouts")
AssertEq(Controls.Clipboard.Legend, "EQ set flat", "flat status")

-- Designer 10.5 shape (from the 2026-11-23 dump): no RtaBP global, levels in Controls["RtaBP.rms"].Values,
-- centres in Controls["RtaBP.frequency"].Values
Notifications = {Subscribe = function() return 1 end, Publish = function() end}
RtaBP = nil
local rms = Mock.NewControl("RtaBP.rms")
local freq = Mock.NewControl("RtaBP.frequency")
rms.Values, freq.Values = {}, {}
for i = 1, NRTA do
  rms.Values[i] = -90
  freq.Values[i] = 25 * 2 ^ ((i - 1) / 3)     -- deliberately not the formula, to prove they are used
end
Embedded["RtaBP.rms"] = rms
Embedded["RtaBP.frequency"] = freq
Mock.Press(Controls["RTA Post"], false)
Mock.LoadScript("../DynamicEQ.qplug")
AssertEq(Rta.ArrName, "rms", "RTA levels found as RtaBP.rms")
AssertEq(Rta.Freqs[2], freq.Values[2], "band centres taken from RtaBP.frequency")
for _, m in ipairs(Problems) do
  Assert(not m:find("RTA"), "no RTA problem with the 10.5 shape: " .. m)
end
Mock.Press(Controls.RTA, true)
rms.Values[10] = -30
Mock.Advance(0.2)
AssertEq(Rta.Disp[10], -30, "RTA band 10 read from rms.Values")
Assert(Controls.Graph.Legend:find("RTA PRE") ~= nil, "RTA drawn from rms")

-- embedded controls reachable only as Controls["DynComp1.threshold"] (no global) are still driven
_G.DynComp1 = nil
local thr = Mock.NewControl("DynComp1.threshold")
Embedded["DynComp1.threshold"] = thr
Mock.LoadScript("../DynamicEQ.qplug")
Mock.Press(Controls["Threshold 1"], -33)
AssertEq(thr.Value, -33, "threshold written via Controls[\"DynComp1.threshold\"]")
local shown = false
for _, m in ipairs(Problems) do
  if m:find("EQ block controls not found") then shown = true end
end
Assert(shown, "missing DynComp1 controls reported on the graph")

Mock.realprint(string.format("DynamicEQ total: %d passed, %d failed", Mock.passes, Mock.failures))
