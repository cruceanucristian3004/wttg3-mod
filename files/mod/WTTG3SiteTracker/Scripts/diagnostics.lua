-- Logs how the game stores its clock, sites and wikis. Read-only.
local Game = require("game")
local VirtMesh = require("virtmesh")

local Diagnostics = {}
local MAX_TEXT = 200

local function step(name, action)
    local ok, err = pcall(action)
    if not ok then Game.log("ERROR in " .. name .. ": " .. tostring(err)) end
end

local function describe(value, depth)
    depth = depth or 0
    if type(value) ~= "userdata" then return tostring(value):sub(1, MAX_TEXT) end
    if depth > 4 then return "..." end

    local ok, result = pcall(function()
        local text = Game.to_text(value)
        if text then return text:sub(1, MAX_TEXT) end

        local kind = value:type()
        if kind == "RemoteUnrealParam" or kind == "LocalUnrealParam" then
            return describe(value:get(), depth + 1)
        elseif kind == "TArray" then
            local items = {}
            value:ForEach(function(_, item)
                items[#items + 1] = describe(item, depth + 1)
            end)
            return "[" .. table.concat(items, ", ") .. "]"
        elseif kind == "TMap" then
            local items = {}
            value:ForEach(function(key, item)
                items[#items + 1] = describe(key, depth + 1)
                    .. " = " .. describe(item, depth + 1)
            end)
            return "{" .. table.concat(items, ", ") .. "}"
        elseif kind == "UScriptStruct" then
            return "<struct>"
        end
        if not value:IsValid() then return "none" end
        return value:GetFName():ToString()
    end)
    return ok and result or "<unreadable: " .. tostring(result) .. ">"
end

local function log_layout(title, fields)
    local parts = {}
    for _, field in ipairs(fields) do
        parts[#parts + 1] = field.name .. ":" .. field.kind
    end
    Game.log("LAYOUT " .. title .. " = " .. table.concat(parts, ", "))
end

-- Skips fields about hidden keys, so the log doesn't spoil the run.
local function is_spoiler(name)
    return name:find("Key") or name:find("Tap") or name:find("Code")
end

local function describe_fields(container, fields)
    local parts = {}
    for _, field in ipairs(fields) do
        if Game.READABLE[field.kind] and not is_spoiler(field.name) then
            parts[#parts + 1] = field.name .. "="
                .. describe(Game.read(container, field.name))
        end
    end
    return table.concat(parts, " | ")
end

local function log_clock(label)
    local clock = Game.live_instance("TimeKeeperComponent")
    if not clock then
        Game.log(label .. ": no live clock found")
        return
    end
    Game.log(label .. " VALUES " .. describe_fields(clock, Game.fields_of(clock:GetClass())))
    local hour, minute, err = Game.read_hour_minute(clock)
    Game.log(string.format("%s TIME type %s, hour %s, minute %s, error %s", label,
        Game.time_struct_name(), tostring(hour), tostring(minute), tostring(err)))
    step("clock speed", function()
        Game.log(label .. " SPEED " .. tostring(clock:GetRealSecondsToGameMin()))
    end)
    local time = Game.read_clock()
    Game.log(label .. " RESULT " .. (time
        and ("minute " .. time.minute .. ", exact " .. tostring(time.exact))
        or "time not available"))
end

local function log_clock_layout()
    local class = StaticFindObject("/Script/WTTGSD.TimeKeeperComponent")
    log_layout("TimeKeeperComponent", Game.fields_of(class))
    class:ForEachFunction(function(func)
        log_layout("TimeKeeperComponent:" .. func:GetFName():ToString(),
            Game.fields_of(func))
    end)
end

local function log_sites()
    local manager = Game.live_instance("WebSiteManager")
    if not manager then
        Game.log("No run found. Load into a run first.")
        return
    end

    local fields = Game.fields_of(StaticFindObject("/Script/WTTGSD.WebSiteDataObject"))
    log_layout("WebSiteDataObject", fields)
    manager.ActiveWebSites:ForEach(function(_, item)
        local site = item:get()
        Game.log("SITE " .. site:GetFName():ToString() .. " | "
            .. describe_fields(site, fields))
    end)

    local run = Game.read_sites()
    if run then
        Game.log(string.format("RESULT %d working, %d dead", #run.sites, #run.dead))
        for number, wiki in ipairs(run.wikis) do
            Game.log(string.format("RESULT wiki %d: %s, %d sites",
                number, wiki.name, wiki.count))
        end
    end
end

local function log_wikis()
    local manager = Game.live_instance("WebSiteManager")
    if not manager then return end
    local fields = Game.fields_of(StaticFindObject("/Script/WTTGSD.WikiList"))
    log_layout("WikiList", fields)
    manager.WikiLists:ForEach(function(key, item)
        Game.log("WIKI " .. describe(key) .. " | " .. describe_fields(item:get(), fields))
    end)
end

-- Must run on the game thread.
function Diagnostics.run()
    Game.log("--- diagnostics start ---")
    Game.log("PLAYER " .. Game.player_pawn_name()
        .. ", at computer: " .. tostring(Game.is_at_computer()))
    step("clock layout", log_clock_layout)
    step("clock", function() log_clock("CLOCK A") end)
    step("sites", log_sites)
    step("wikis", log_wikis)
    step("VirtMesh", VirtMesh.log_details)
    step("browsers", function()
        for _, browser in ipairs(Game.read_browsers()) do
            -- Never log the address: it includes whatever the player types.
            Game.log("BROWSER " .. browser.name)
        end
    end)
    -- A second reading shows how fast in-game time moves.
    ExecuteInGameThreadWithDelay(5000, function()
        step("second clock", function() log_clock("CLOCK B") end)
        Game.log("--- diagnostics end ---")
    end)
end

return Diagnostics
