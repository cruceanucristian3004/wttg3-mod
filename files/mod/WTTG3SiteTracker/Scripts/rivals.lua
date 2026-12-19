-- Watches the other players in your run, and reports when one of them finds a
-- key or unlocks something. It only reads them.
local config = require("config")
local Game = require("game")

local Rivals = {}

-- Loading a save restores what the rivals already had, so nothing counts as new
-- until the run has been going for a moment.
local SETTLE_SECONDS = 5

-- What to report when one of the game's own yes/no values turns on.
local UNLOCKS = {
    { field = "bHasUnlockedHackAbility", setting = "notify_hacker",
      tag = "HACKER", text = "got a hacker", color = "soon" },
    { field = "bHasBackdoorHacks", setting = "notify_backdoor",
      tag = "BACKDOOR", text = "got a backdoor hack", color = "info" },
    { field = "bHasUnlockedHitmanAbility", setting = "notify_hitman",
      tag = "HITMAN", text = "can now send a hitman", color = "danger" },
}

local director_id = nil
local settled_at = nil
local known = {} -- By player: what they had last time.

local function read_player(player)
    local data = player.PlayerData
    if not data:IsValid() then return nil end
    local state = {
        name = Game.to_text(data.SimulatedPlayerUsername) or "",
        keys = #data.Keys,
        is_dead = data.bIsDead,
    }
    if state.name == "" then state.name = "A rival" end
    for _, unlock in ipairs(UNLOCKS) do state[unlock.field] = data[unlock.field] end
    return state
end

local function describe(state)
    local parts = { state.name, state.keys .. " keys" }
    for _, unlock in ipairs(UNLOCKS) do
        if state[unlock.field] then parts[#parts + 1] = unlock.text end
    end
    if state.is_dead then parts[#parts + 1] = "dead" end
    return table.concat(parts, ", ")
end

-- Adds everything a player gained since last time to the list of events.
local function compare(before, now, events)
    local function add(setting, tag, text, color)
        Game.log("RIVAL " .. now.name .. " " .. text)
        if config[setting] then
            events[#events + 1] = { title = now.name, text = text, tag = tag, color = color }
        end
    end
    if now.keys > before.keys then
        local total = now.keys == 1 and "1 key" or now.keys .. " keys"
        add("notify_keys", "KEY", "found a key and has " .. total .. " now", "open")
    end
    for _, unlock in ipairs(UNLOCKS) do
        if now[unlock.field] and not before[unlock.field] then
            add(unlock.setting, unlock.tag, unlock.text, unlock.color)
        end
    end
end

-- Returns what happened since the last call, as a list of
-- { title, text, tag, color }.
function Rivals.update()
    local events = {}
    local director = Game.run_id() and Game.live_instance("SimulationDirector")
    if not director then
        director_id = nil
        return events
    end
    if director:GetAddress() ~= director_id then
        director_id = director:GetAddress()
        settled_at = nil
        known = {}
    end

    local players = {}
    director.SimulatedPlayers:ForEach(function(_, item)
        local player = item:get()
        local state = player:IsValid() and read_player(player)
        if state then players[player:GetAddress()] = state end
    end)

    if not settled_at and next(players) and director.bIsSimulationRunning then
        settled_at = os.clock() + SETTLE_SECONDS
    end
    local is_settled = settled_at ~= nil and os.clock() >= settled_at
    for id, state in pairs(players) do
        if not is_settled then
            known[id] = nil
        elseif not known[id] then
            Game.log("RIVAL at the start: " .. describe(state))
        elseif not state.is_dead then
            compare(known[id], state, events)
        end
        if is_settled then known[id] = state end
    end
    return events
end

return Rivals
