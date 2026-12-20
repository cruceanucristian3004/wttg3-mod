-- Reads the current run from the game. Nothing here changes game data.
local Game = {}

-- The game's EWebSiteOpenWindow values, as minutes of each in-game hour.
-- 0 means always open.
Game.WINDOWS = {
    [1] = { 0, 30 }, [2] = { 30, 60 },
    [3] = { 0, 15 }, [4] = { 15, 30 }, [5] = { 30, 45 }, [6] = { 45, 60 },
}

-- EWebSiteOpenWindow value of each quarter, as a quarter number from 0 to 3.
local QUARTER_INDEX = { [3] = 0, [4] = 1, [5] = 2, [6] = 3 }

Game.READABLE = {
    BoolProperty = true, ByteProperty = true, EnumProperty = true,
    IntProperty = true, Int64Property = true, UInt32Property = true,
    FloatProperty = true, DoubleProperty = true,
    StrProperty = true, NameProperty = true, TextProperty = true,
    ObjectProperty = true, ArrayProperty = true, MapProperty = true,
    StructProperty = true,
}

function Game.log(text)
    print("[SiteTracker] " .. text .. "\n")
end

-- The mod's own folder, so it works wherever the game is installed.
function Game.mod_folder()
    local ok, source = pcall(function() return debug.getinfo(1, "S").source end)
    local folder = ok and source and source:gsub("^@", ""):match("^(.*[/\\])[Ss]cripts[/\\]")
    return folder or "ue4ss/Mods/WTTG3SiteTracker/"
end

-- Returns a field's value, or nil if it can't be read.
function Game.read(container, name)
    local ok, value = pcall(function() return container[name] end)
    if ok then return value end
    return nil
end

-- Converts the game's text types to a Lua string, or returns nil.
function Game.to_text(value)
    if type(value) == "string" then return value end
    if type(value) ~= "userdata" then return nil end
    local ok, text = pcall(function()
        local kind = value:type()
        if kind == "FString" or kind == "FName" or kind == "FText" then
            return value:ToString()
        end
        return nil
    end)
    if ok then return text end
    return nil
end

-- Lists a class, struct or function's own fields as { name, kind, struct }.
function Game.fields_of(struct)
    local fields = {}
    struct:ForEachProperty(function(property)
        local field = {
            name = property:GetFName():ToString(),
            kind = property:GetClass():GetFName():ToString(),
        }
        if field.kind == "StructProperty" then
            local ok, inner = pcall(function() return property:GetStruct() end)
            if ok then field.struct = inner end
        end
        fields[#fields + 1] = field
    end)
    return fields
end

-- Finds the object used by the current run, skipping class defaults.
-- A search goes through every object in the game, which is slow. So the result is
-- reused while the object exists, and a failed search isn't repeated right away.
local SEARCH_AGAIN_SECONDS = 1
local live_instances = {}
local missing_since = {}

function Game.live_instance(class_name)
    local known = live_instances[class_name]
    if known and known:IsValid() then return known end
    live_instances[class_name] = nil

    local missed_at = missing_since[class_name]
    if missed_at and os.clock() - missed_at < SEARCH_AGAIN_SECONDS then return nil end
    -- The main menu has none of these objects, so never search there.
    if Game.is_in_main_menu() then return nil end

    for _, object in ipairs(FindAllOf(class_name) or {}) do
        if object:IsValid()
            and not object:GetFullName():find("Default__", 1, true) then
            live_instances[class_name] = object
            missing_since[class_name] = nil
            return object
        end
    end
    missing_since[class_name] = os.clock()
    return nil
end

-- Identifies the current run, or returns nil outside a run.
function Game.run_id()
    local manager = Game.live_instance("WebSiteManager")
    return manager and manager:GetAddress() or nil
end

----------------------------------------------------------------------
-- Internet
----------------------------------------------------------------------

-- The game's ENetworkHubStatus values.
local HUB_STATUS = { [0] = "offline", [1] = "bad", [2] = "not great", [3] = "good" }

-- Describes every network hub in the motel, or returns nil outside a run.
function Game.describe_network_hubs()
    local manager = Game.live_instance("InternetManager")
    if not manager then return nil end
    local hubs = {}
    manager.MotelNetworkHubs:ForEach(function(_, item)
        local hub = item:get()
        if hub:IsValid() then
            hubs[#hubs + 1] = hub.NetworkSwitch.TagName:ToString() .. ": "
                .. (HUB_STATUS[hub.Status] or tostring(hub.Status))
        end
    end)
    if #hubs == 0 then return nil end
    table.sort(hubs)
    return table.concat(hubs, ", ")
end

----------------------------------------------------------------------
-- Player
----------------------------------------------------------------------

-- The game gives the player a different pawn while they use the computer.
-- Sitting at the desk without using it is BP_DeskPawn_C instead.
local COMPUTER_PAWN = "BP_MainMonitorPawn_C"

local player_controller = nil

local function local_controller()
    if player_controller and player_controller:IsValid() then
        return player_controller
    end
    player_controller = nil
    for _, controller in ipairs(FindAllOf("PlayerController") or {}) do
        if controller:IsValid() and controller:IsLocalPlayerController() then
            player_controller = controller
            break
        end
    end
    return player_controller
end

Game.local_controller = local_controller

-- Returns the class name of what the player controls, or "none".
function Game.player_pawn_name()
    local ok, name = pcall(function()
        local controller = local_controller()
        local pawn = controller and controller.Pawn
        if not pawn or not pawn:IsValid() then return "none" end
        return pawn:GetClass():GetFName():ToString()
    end)
    return ok and name or "none"
end

-- The main menu is its own map.
function Game.is_in_main_menu()
    local ok, name = pcall(function()
        local controller = local_controller()
        return controller and controller:GetWorld():GetFName():ToString()
    end)
    return ok and name == "Title"
end

function Game.is_at_computer()
    return Game.player_pawn_name() == COMPUTER_PAWN
end

----------------------------------------------------------------------
-- Sites
----------------------------------------------------------------------

local function clean_name(value)
    local name = Game.to_text(value) or "Unknown"
    return name:match("^%s*(.-)%s*$")
end

-- Returns every wiki in the game's own order, as { name, entries }.
-- entries are the sites listed on that wiki in this run.
local function read_wikis(manager)
    local wikis, by_name = {}, {}
    local function find_or_add(name)
        if not by_name[name] then
            by_name[name] = { name = name, entries = {} }
            wikis[#wikis + 1] = by_name[name]
        end
        return by_name[name]
    end

    manager.WikiSites:ForEach(function(_, item)
        find_or_add(clean_name(item:get().WebSiteName))
    end)
    manager.WikiLists:ForEach(function(key, item)
        local wiki = find_or_add(clean_name(key:get().Name))
        wiki.url = Game.to_text(key:get().URL)
        item:get().Sites:ForEach(function(_, site)
            wiki.entries[#wiki.entries + 1] = site:get()
        end)
    end)
    return wikis
end

-- Returns { sites, dead, wikis }, or nil outside a run.
-- sites and dead hold { name, window, wikis = { wiki numbers } }.
-- wikis holds { name, count, url }.
function Game.read_sites()
    local manager = Game.live_instance("WebSiteManager")
    if not manager then return nil end

    local run = { sites = {}, dead = {}, wikis = {} }
    local known = {}

    -- Adds a site once, even if several lists include it.
    local function add(entry)
        local id = entry:GetFName():ToString()
        if not known[id] then
            known[id] = { name = clean_name(entry.Name), window = entry.OpenWindow, wikis = {} }
            local group = (entry.Fake or entry.Seized) and run.dead or run.sites
            group[#group + 1] = known[id]
        end
        return known[id]
    end

    manager.ActiveWebSites:ForEach(function(_, item) add(item:get()) end)

    -- Sites should still show if the wikis can't be read.
    local ok, err = pcall(function()
        for number, wiki in ipairs(read_wikis(manager)) do
            run.wikis[number] = { name = wiki.name, count = #wiki.entries, url = wiki.url }
            for _, entry in ipairs(wiki.entries) do
                local site = add(entry)
                site.wikis[#site.wikis + 1] = number
            end
        end
    end)
    if not ok then Game.log("Couldn't read the wikis: " .. tostring(err)) end

    if #run.sites + #run.dead == 0 then return nil end
    local function by_site_name(a, b) return a.name < b.name end
    table.sort(run.sites, by_site_name)
    table.sort(run.dead, by_site_name)
    return run
end

-- The browsers found by the last search, which is slow.
local browser_apps = {}
local browsers_searched_at = nil
local BROWSER_SEARCH_SECONDS = 2

local function find_browser_apps()
    local now = os.clock()
    if not browsers_searched_at or now - browsers_searched_at >= BROWSER_SEARCH_SECONDS then
        browsers_searched_at = now
        browser_apps = {}
        for _, app in ipairs(FindAllOf("ANNApp") or {}) do
            if app:IsValid() and not app:GetFullName():find("Default__", 1, true) then
                browser_apps[#browser_apps + 1] = app
            end
        end
    end
    return browser_apps
end

-- Returns what each in-game browser shows, as { id, name, url }.
-- The main computer and every VirtMesh computer have their own browser.
function Game.read_browsers()
    local browsers = {}
    for _, app in ipairs(find_browser_apps()) do
        if app:IsValid() then
            local browser = { id = app:GetAddress(), name = "", url = "" }
            pcall(function()
                local site = app.CurrentWebsSiteDataObject
                if site:IsValid() then browser.name = clean_name(site.Name) end
            end)
            pcall(function()
                browser.url = app.ET_URLInput:GetText():ToString()
            end)
            browsers[#browsers + 1] = browser
        end
    end
    return browsers
end

----------------------------------------------------------------------
-- Clock
----------------------------------------------------------------------

-- nil until we know whether the function can be called safely.
local window_function_usable = nil
-- Turned off if our minute ever disagrees with the game's own quarter.
local minute_trusted = true
-- A failed read can look like minute 0, so 0 only counts after another minute.
local seen_real_minute = false
local time_struct = nil

-- Only call the function if it looks exactly as we expect.
local function can_call_window_function()
    if window_function_usable ~= nil then return window_function_usable end
    window_function_usable = false
    local func = StaticFindObject(
        "/Script/WTTGSD.TimeKeeperComponent:GetCurrentTimeWindowValues")
    if func:IsValid() then
        local fields = Game.fields_of(func)
        window_function_usable = #fields == 2
        for _, field in ipairs(fields) do
            local is_enum = field.kind == "EnumProperty" or field.kind == "ByteProperty"
            local is_expected = field.name == "CurrentHalf" or field.name == "CurrentQuarter"
            if not (is_enum and is_expected) then window_function_usable = false end
        end
    end
    return window_function_usable
end

-- The game's own answer for which quarter of the hour it is, from 0 to 3.
local function read_quarter(clock)
    if not can_call_window_function() then return nil end
    local ok, quarter = pcall(function()
        local first, second = {}, {}
        clock:GetCurrentTimeWindowValues(first, second)
        return first.CurrentQuarter or second.CurrentQuarter
    end)
    if not ok then
        Game.log("Couldn't read the quarter: " .. tostring(quarter))
        window_function_usable = false
        return nil
    end
    return QUARTER_INDEX[quarter]
end

-- Returns the type name of the clock's CurrentTime field.
function Game.time_struct_name()
    if not time_struct then
        local class = StaticFindObject("/Script/WTTGSD.TimeKeeperComponent")
        for _, field in ipairs(Game.fields_of(class)) do
            if field.name == "CurrentTime" and field.struct then
                time_struct = field.struct:GetFName():ToString()
            end
        end
    end
    return time_struct or "unknown"
end

-- Returns the in-game hour and minute, or nil if the type isn't one we know.
function Game.read_hour_minute(clock)
    local kind = Game.time_struct_name()
    local ok, hour, minute = pcall(function()
        local math_library = StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
        local now = clock.CurrentTime
        if kind == "DateTime" then
            return math_library:GetHour(now), math_library:GetMinute(now)
        elseif kind == "Timespan" then
            return math_library:GetHours(now), math_library:GetMinutes(now)
        end
        return nil, nil
    end)
    if ok and type(hour) == "number" and type(minute) == "number" then
        return hour, minute
    end
    return nil, nil, (not ok) and tostring(hour) or nil
end

-- Returns { minute, hour, exact, hours_left }, or nil if the time can't be read.
-- When exact is false, minute is only the start of the current quarter.
function Game.read_clock()
    local clock = Game.live_instance("TimeKeeperComponent")
    if not clock then return nil end

    local quarter = read_quarter(clock)
    if not quarter then return nil end
    local hours_left = Game.read(clock, "HoursLeft")
    if type(hours_left) ~= "number" then hours_left = nil end

    if minute_trusted then
        local hour, minute = Game.read_hour_minute(clock)
        if minute and minute // 15 ~= quarter then
            -- Reading 0 in another quarter means the read failed, too.
            minute_trusted = false
            Game.log("The clock doesn't match the game's quarter. Countdown turned off.")
        elseif minute then
            if minute ~= 0 then seen_real_minute = true end
            if seen_real_minute then
                return { minute = minute, hour = hour, exact = true, hours_left = hours_left }
            end
        end
    end
    return { minute = quarter * 15, exact = false, hours_left = hours_left }
end

-- Returns whether a site is open, and the minutes until that changes.
function Game.window_state(window, minute)
    local range = Game.WINDOWS[window]
    if not range then return nil end
    if minute >= range[1] and minute < range[2] then
        return true, range[2] - minute
    end
    return false, (range[1] - minute) % 60
end

return Game
