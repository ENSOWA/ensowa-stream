-- Read only a named Game Capture. Only a public preset ID leaves OBS.
local obs = obslua
local path = script_path() .. "detected.txt"
local presets = { ["pathofexile.exe"] = "poe2" }
local source_name = "GAME"

local function detect()
    local source = obs.obs_get_source_by_name(source_name)
    if not source then return "" end
    local id = ""
    if obs.obs_source_get_id(source) == "game_capture" and obs.obs_source_showing(source) then
        local settings = obs.obs_source_get_settings(source)
        local mode = obs.obs_data_get_string(settings, "capture_mode")
        local window = obs.obs_data_get_string(settings, "window") or ""
        obs.obs_data_release(settings)
        local exe = window:match("^[^:]*:[^:]*:([^:]+)$")
        if mode == "window" and exe then id = presets[exe:lower()] or "" end
    end
    obs.obs_source_release(source)
    return id
end

local function refresh()
    local out = io.open(path, "w")
    if out then
        out:write(detect())
        out:close()
    end
end

function script_description()
    return "Stream Composer - map a visible Game Capture to an approved game preset."
end
function script_properties()
    local props = obs.obs_properties_create()
    obs.obs_properties_add_text(props, "source", "Game Capture source", obs.OBS_TEXT_DEFAULT)
    return props
end
function script_defaults(settings)
    obs.obs_data_set_default_string(settings, "source", "GAME")
end
function script_update(settings)
    source_name = obs.obs_data_get_string(settings, "source")
    refresh()
end
function script_load()
    obs.timer_add(refresh, 3000)
end
function script_unload()
    obs.timer_remove(refresh)
    os.remove(path)
end
