-- No OBS process, user settings or filesystem writes.
local captured
local data = {source="GAME", capture_mode="window", window="Private:Class:PathOfExile.exe"}
function script_path() return "obs/" end
obslua = {
    obs_get_source_by_name=function(name) if name == "GAME" then return data end end,
    obs_source_get_id=function() return "game_capture" end,
    obs_source_showing=function() return true end,
    obs_source_get_settings=function(s) return s end,
    obs_data_get_string=function(s,k) return s[k] end,
    obs_data_release=function() end, obs_source_release=function() end
}
dofile("obs/metadata.lua")
io.open=function() return {write=function(_, value) captured=value end,close=function() end} end
script_update(data)
assert(captured=="poe2")
data.window="Private:Browser:unknown.exe"
script_update(data)
assert(captured=="")
data.window="Private:Class:PathOfExile.exe"
data.capture_mode="any"
script_update(data)
assert(captured=="")
print("Mapping checks passed")
