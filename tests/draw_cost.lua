-- Measures the Lua VM instruction count of one Draw() with the RTA on (8 bands, 1/12-oct RTA),
-- the work the Core's execution-limit watchdog counts. Run: py <KIT>\tools\run_test.py tests\draw_cost.lua
NB, NRTA = 8, 121
Properties = {
  ["Bands"] = {Value = NB}, ["Channels"] = {Value = 1}, ["Soft Knee (dB)"] = {Value = 6},
  ["RTA Resolution"] = {Value = "1/12 Octave"}, ["RTA Scale"] = {Value = "-80 to 0 dB"},
  ["Graph Refresh"] = {Value = "10 Hz"}, ["Graph Range"] = {Value = "+/-18 dB"}, ["Debug Print"] = {Value = false},
}
Crypto = {Base64Encode = function(s) return s end}
Notifications = {Subscribe = function() return 1 end, Publish = function() end}
local rms = Mock.NewControl("RtaBP.rms")
rms.Values = {}
for i = 1, NRTA do rms.Values[i] = -40 - (i % 7) end
do
  local mt = getmetatable(Controls)
  local auto = mt.__index
  mt.__index = function(t, k)
    if k == "RtaBP.rms" then return rms end
    if type(k) == "string" and k:find("^%w+%.") then return nil end
    return auto(t, k)
  end
end
for b = 1, NB do
  Controls["Band Enable " .. b].Boolean = true
  Controls["Frequency " .. b].Value = 100 * 2 ^ b
  Controls["Bandwidth " .. b].Value = 1
  Controls["Gain " .. b].Value = (b % 3) - 1.5
end
Mock.LoadScript("../DynamicEQ.qplug")
Mock.Press(Controls.RTA, true)
UpdateRta()

local count = 0
debug.sethook(function() count = count + 1 end, "", 1)
Draw()
debug.sethook()
Mock.realprint(string.format("Draw() with RTA, %d bands, %d RTA bands: %d Lua instructions, legend %d bytes",
  NB, NRTA, count, #Controls.Graph.Legend))
Assert(#Problems == 0, "no problems: " .. table.concat(Problems, " | "))

-- steady state with the RTA on: EQ unchanged, only the RTA moved
for i = 1, NRTA do rms.Values[i] = -45 + (i % 5) end
UpdateRta()
count = 0
debug.sethook(function() count = count + 1 end, "", 1)
Draw()
debug.sethook()
Mock.realprint(string.format("RTA-only frame (EQ layer cached): %d Lua instructions", count))

-- compressing: band 3 gain reduction moving, everything else static
Bands[3].Applied = -4.2
Dirty = true
count = 0
debug.sethook(function() count = count + 1 end, "", 1)
Draw()
debug.sethook()
Mock.realprint(string.format("Compressing frame (1 band moving, RTA on): %d Lua instructions", count))
