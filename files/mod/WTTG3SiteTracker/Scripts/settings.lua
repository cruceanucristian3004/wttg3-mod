-- The in-game settings menu. Every option is defined once, in ITEMS below.
-- Changes go into the shared config table and are saved to config.lua.
local config = require("config")
local Game = require("game")

local Settings = {}

-- F10 opens the game console with UE4SS, and F12 takes Steam screenshots.
local KEYS = { "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F11" }

local SOUNDS = {
    { "none", "" },
    { "menu", "/Game/Audio/SFXS/VirtMesh/SFX_VM_ContextMenuShow" },
    { "message", "/Game/Audio/SFXS/Computer/SFX_Computer_MessagePop" },
    { "notification", "/Game/Audio/SFXS/Computer/SFX_Computer_Notification" },
    { "camera startup", "/Game/Audio/SFXS/Computer/SFX_SecCam_ProgramStartupB" },
    { "select", "/Game/Audio/SFXS/UI/SFX_UI_Select" },
    { "press", "/Game/Audio/SFXS/UI/SFX_UI_Press" },
    { "flashlight", "/Game/Audio/SFXS/Items/SFX_FlashLightOn" },
}

local ACCENTS = {
    { "red", { 0.80, 0.02, 0.04 } },
    { "orange", { 0.90, 0.25, 0.01 } },
    { "yellow", { 0.85, 0.60, 0.02 } },
    { "green", { 0.03, 0.65, 0.15 } },
    { "cyan", { 0.02, 0.60, 0.70 } },
    { "blue", { 0.04, 0.20, 0.90 } },
    { "purple", { 0.35, 0.04, 0.80 } },
    { "pink", { 0.85, 0.08, 0.40 } },
    { "white", { 0.75, 0.75, 0.78 } },
}

-- effect tells main.lua what to do after a change:
--   rebuild: draw the panel again    move: only change its position
--   sound: play the new sound        diagnostics: write the log
--   volume: change the volume and play an example
--   notify_test: show an example notification
local SECTIONS = {
    { title = "KEYS AND BEHAVIOR", items = {
        { key = "toggle_key", label = "Open or close the tracker", kind = "key", default = "F8" },
        { key = "page_key", label = "Switch to VirtMesh", kind = "key", default = "F7" },
        { key = "menu_key", label = "Open this menu", kind = "key", default = "F9" },
        { key = "use_shift_tab", label = "Shift+Tab opens it too (Steam uses it)",
          kind = "toggle", default = false },
        { key = "only_at_computer", label = "Only at the computer", kind = "toggle", default = true },
        { key = "only_current_wiki", label = "Only the wiki you opened last",
          kind = "toggle", default = true },
        { key = "easter_egg", label = "Hidden surprises (can end your run)",
          kind = "toggle", default = true },
        { key = "voodoo", label = "Voodoo, after your first key", kind = "toggle", default = true },
    } },
    { title = "WHAT TO SHOW", items = {
        { key = "show_intro", label = "Intro in the main menu", kind = "toggle", default = true },
        { key = "show_closed", label = "Closed sites", kind = "toggle", default = true },
        { key = "show_always_open", label = "Always open sites", kind = "toggle", default = true },
        { key = "show_danger", label = "Danger warning", kind = "toggle", default = true },
        { key = "show_dead", label = "Dead sites", kind = "toggle", default = true },
        { key = "show_bars", label = "Bars under each line", kind = "toggle", default = true },
        { key = "closing_soon_minutes", label = "Closing soon warning",
          kind = "number", min = 1, max = 14, step = 1, unit = " min", default = 5 },
        { key = "virtmesh_page", label = "VirtMesh page", kind = "toggle", default = true },
        { key = "show_access_time", label = "Time left on mounted computers",
          kind = "toggle", default = true },
        { key = "show_gpu", label = "VirtMesh graphics cards", kind = "toggle", default = true },
        { key = "show_locked", label = "VirtMesh locked computers", kind = "toggle", default = true },
    } },
    { title = "RIVAL NOTIFICATIONS", items = {
        { key = "notify_keys", label = "Found a key", kind = "toggle", default = true },
        { key = "notify_hacker", label = "Got a hacker", kind = "toggle", default = true },
        { key = "notify_backdoor", label = "Got a backdoor hack", kind = "toggle", default = true },
        { key = "notify_hitman", label = "Can send a hitman", kind = "toggle", default = true },
        { key = "notify_sound", label = "Sound", kind = "choice",
          options = SOUNDS, default = SOUNDS[4][2], effect = "sound" },
        { label = "Show an example", kind = "action", effect = "notify_test" },
    } },
    { title = "LOOK AND SOUND", items = {
        { key = "x", label = "Distance from the left", kind = "number",
          min = 0, max = 3800, step = 20, default = 24, effect = "move" },
        { key = "y", label = "Distance from the top", kind = "number",
          min = 0, max = 2000, step = 20, default = 24, effect = "move" },
        { key = "width", label = "Width", kind = "number",
          min = 340, max = 800, step = 20, default = 420, effect = "rebuild" },
        { key = "font_size", label = "Text size", kind = "number",
          min = 8, max = 20, step = 1, default = 12, effect = "rebuild" },
        { key = "accent", label = "Color", kind = "choice", options = ACCENTS,
          default = ACCENTS[1][2], effect = "rebuild" },
        { key = "opacity", label = "Background", kind = "number",
          min = 20, max = 100, step = 5, unit = "%", default = 95, effect = "rebuild" },
        { key = "animations", label = "Animations", kind = "toggle", default = true },
        { key = "tracker_volume", label = "Tracker volume", kind = "number",
          min = 0, max = 200, step = 10, unit = "%", default = 100, effect = "volume" },
        { key = "open_sound", label = "Opening sound", kind = "choice",
          options = SOUNDS, default = SOUNDS[2][2], effect = "sound" },
        { key = "close_sound", label = "Closing sound", kind = "choice",
          options = SOUNDS, default = "", effect = "sound" },
        { key = "intro_sound", label = "Intro sound", kind = "choice",
          options = SOUNDS, default = SOUNDS[5][2], effect = "sound" },
        { key = "hack_volume", label = "Hack volume", kind = "number",
          min = 0, max = 100, step = 10, unit = "%", default = 100, effect = "volume" },
        { key = "jumpscare_volume", label = "Jumpscare volume", kind = "number",
          min = 0, max = 100, step = 10, unit = "%", default = 100, effect = "volume" },
        { key = "cue_volume", label = "Threat warning volume", kind = "number",
          min = 0, max = 200, step = 10, unit = "%", default = 100, effect = "volume" },
        { label = "Write troubleshooting log", kind = "action", effect = "diagnostics" },
        { label = "Reset everything", kind = "action", effect = "reset" },
    } },
}

local ITEMS = {}
for _, section in ipairs(SECTIONS) do
    for _, item in ipairs(section.items) do ITEMS[#ITEMS + 1] = item end
end

local selected = 1
local confirming_reset = false
local message = nil

----------------------------------------------------------------------
-- Values
----------------------------------------------------------------------

local function copy(value)
    if type(value) ~= "table" then return value end
    return { value[1], value[2], value[3] }
end

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
end

-- Fills in options that are missing, or that have the wrong type of value.
local function apply_defaults(replace_all)
    for _, item in ipairs(ITEMS) do
        if item.key and (replace_all or type(config[item.key]) ~= type(item.default)) then
            config[item.key] = copy(item.default)
        end
    end
end
apply_defaults(false)

local function choice_index(item)
    for index, option in ipairs(item.options) do
        if same(option[2], config[item.key]) then return index end
    end
    return nil
end

local function value_text(item)
    local value = config[item.key]
    if item.kind == "toggle" then return value and "on" or "off" end
    if item.kind == "number" then return string.format("%g", value) .. (item.unit or "") end
    if item.kind == "key" then return value end
    if item.kind == "choice" then
        local index = choice_index(item)
        return index and item.options[index][1] or "custom"
    end
    if item.effect == "reset" and confirming_reset then return "press again to confirm" end
    return "press Enter"
end

-- Moves through a list in a circle.
local function step_index(index, direction, count)
    return (index - 1 + direction) % count + 1
end

-- Picks the next function key that no other option uses.
local function next_key(item, direction)
    local used = {}
    for _, other in ipairs(ITEMS) do
        if other.kind == "key" and other ~= item then used[config[other.key]] = true end
    end
    local index = direction > 0 and 0 or #KEYS + 1
    for position, name in ipairs(KEYS) do
        if name == config[item.key] then index = position end
    end
    for _ = 1, #KEYS do
        index = step_index(index, direction, #KEYS)
        if not used[KEYS[index]] then return KEYS[index] end
    end
    return config[item.key]
end

----------------------------------------------------------------------
-- Saving
----------------------------------------------------------------------

-- The folder this script is in, so it works wherever the game is installed.
local function script_folder()
    local ok, source = pcall(function() return debug.getinfo(1, "S").source end)
    local folder = ok and source and source:gsub("^@", ""):match("^(.*[/\\])")
    return folder or "ue4ss/Mods/WTTG3SiteTracker/Scripts/"
end

local function to_lua(value)
    if type(value) == "string" then return string.format("%q", value) end
    if type(value) == "table" then
        return string.format("{ %g, %g, %g }", value[1], value[2], value[3])
    end
    if type(value) == "number" then return string.format("%g", value) end
    return tostring(value)
end

local function save()
    local lines = {
        "-- WTTG3 Site Tracker settings.",
        "-- The in-game settings menu writes this file. You can also edit it here",
        "-- while the game is closed.",
        "return {",
    }
    for _, item in ipairs(ITEMS) do
        if item.key then
            lines[#lines + 1] = "    -- " .. item.label
            lines[#lines + 1] = "    " .. item.key .. " = " .. to_lua(config[item.key]) .. ","
        end
    end
    lines[#lines + 1] = "}"

    local file, err = io.open(script_folder() .. "config.lua", "w")
    if not file then
        message = "Couldn't save. Your changes last until you close the game."
        Game.log("Couldn't save the settings: " .. tostring(err))
        return
    end
    file:write(table.concat(lines, "\n"), "\n")
    file:close()
    message = "Saved."
end

----------------------------------------------------------------------
-- Menu
----------------------------------------------------------------------

-- Every key that can be picked, plus any custom ones from config.lua.
function Settings.all_keys()
    local keys, known = {}, {}
    local function add(name)
        if not known[name] then
            known[name] = true
            keys[#keys + 1] = name
        end
    end
    for _, name in ipairs(KEYS) do add(name) end
    for _, item in ipairs(ITEMS) do
        if item.kind == "key" then add(config[item.key]) end
    end
    return keys
end

-- Call when the menu opens.
function Settings.start()
    confirming_reset = false
    message = nil
end

function Settings.select(direction)
    selected = step_index(selected, direction, #ITEMS)
    confirming_reset = false
    message = nil
end

-- Changes the selected option. Returns its effect, the new value and its key.
function Settings.change(direction)
    local item = ITEMS[selected]
    if item.kind == "action" then
        if item.effect ~= "reset" then
            if item.effect == "diagnostics" then
                message = "Writing the log takes about 5 seconds."
            end
            return item.effect
        end
        if not confirming_reset then
            confirming_reset = true
            return nil
        end
        confirming_reset = false
        apply_defaults(true)
        save()
        return "rebuild"
    end

    local value = config[item.key]
    if item.kind == "toggle" then
        value = not value
    elseif item.kind == "number" then
        value = math.max(item.min, math.min(item.max, value + item.step * direction))
    elseif item.kind == "key" then
        value = next_key(item, direction)
    elseif item.kind == "choice" then
        local index = choice_index(item) or 0
        value = copy(item.options[step_index(index, direction, #item.options)][2])
    end
    if same(value, config[item.key]) then return nil end
    config[item.key] = value
    save()
    return item.effect, value, item.key
end

function Settings.footer_keys()
    return {
        { key = "UP/DOWN", label = "choose" },
        { key = "LEFT/RIGHT", label = "change" },
        { key = config.menu_key, label = "done" },
    }
end

local function build_line(item, is_selected)
    local line = {
        name = item.label,
        label = value_text(item),
        label_color = "bright",
        name_color = is_selected and "bright" or "muted",
        color = is_selected and "accent" or "dim",
        is_selected = is_selected,
    }
    if item.kind == "toggle" then
        line.label_color = config[item.key] and "open" or "dim"
    elseif item.kind == "number" then
        local amount = (config[item.key] - item.min) / (item.max - item.min)
        line.remaining = math.max(0, math.min(amount, 1))
        line.always_show_bar = true
    elseif item.kind == "action" then
        line.label_color = "dim"
    end
    if is_selected and item.kind ~= "action" then line.label = "<  " .. line.label .. "  >" end
    return line
end

-- Returns the panel's content for the settings page.
function Settings.build_view()
    local view = {
        title = "SETTINGS",
        subtitle = "Changes work right away and are saved.",
        sections = {},
        notes = {},
    }
    local number = 0
    for index, section in ipairs(SECTIONS) do
        local lines = {}
        for position, item in ipairs(section.items) do
            number = number + 1
            lines[position] = build_line(item, number == selected)
        end
        view.sections[index] = { title = section.title, color = "accent", lines = lines }
    end
    if message then view.notes[1] = { text = message, color = "open", text_color = "open" } end
    return view
end

return Settings
