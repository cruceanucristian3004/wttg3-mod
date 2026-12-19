-- Tracks how long the player can stay connected to a mounted VirtMesh computer.
-- The game gives each computer a limit, but doesn't share the time already used
-- while playing, so this file times each connection itself. Read-only.
local Game = require("game")

local Access = {}

local WARNING_SECONDS = 60
local MOUNTED = 3

local timers = {} -- By computer: { name, limit, reset, used, left_at, is_partial }
local active_name = nil
local last_time = nil
local run_id = nil
local is_first_check = true

-- Seconds of play time. It stands still while the game is paused.
local function game_seconds()
    local statics = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    return statics:GetTimeSeconds(Game.local_controller())
end

-- Returns the connected computer's object and its details, or nil.
local function read_active()
    local computer = Game.live_instance("ComputerSubsystem")
    if not computer then return nil end
    local machine = computer.ActiveVirtualMachine
    if not machine:IsValid() then return nil end
    local meta = machine.Meta
    if not meta:IsValid() then return nil end
    return machine, meta
end

local function log_end(timer, reason)
    Game.log(string.format("ACCESS %s %s after %.0f s of %.0f s, reset takes %.0f s%s",
        timer.name, reason, timer.used, timer.limit, timer.reset,
        timer.is_partial and " (the start wasn't seen)" or ""))
end

-- Call about twice a second while a run is loaded.
function Access.update()
    local id = Game.run_id()
    if id ~= run_id then
        if active_name then log_end(timers[active_name], "was still connected when the run ended") end
        timers, active_name, last_time = {}, nil, nil
        is_first_check = true
        run_id = id
    end
    -- The player can be missing for a moment while a run loads.
    if not id or not Game.local_controller() then return end

    local now = game_seconds()
    local passed = last_time and math.max(now - last_time, 0) or 0
    last_time = now

    local machine, meta = read_active()
    local name = meta and Game.to_text(meta.Name) or nil

    if active_name and active_name ~= name then
        local timer = timers[active_name]
        timer.left_at = now
        log_end(timer, "was left")
    end

    if name then
        local timer = timers[name]
        local is_new_visit = active_name ~= name
        -- The used time is forgotten once the reset time has passed.
        if not timer or (is_new_visit and timer.left_at and now - timer.left_at >= timer.reset) then
            timer = { name = name, used = 0 }
            timers[name] = timer
        end
        timer.limit, timer.reset = meta.TotalAccessTime, meta.ResetCoolDown
        timer.left_at = nil
        if is_new_visit then
            -- A connection that was already there has an unknown start.
            timer.is_partial = is_first_check
            Game.log(string.format("ACCESS %s entered, limit %.0f s", name, timer.limit))
        else
            timer.used = timer.used + passed
        end
        if machine.State ~= MOUNTED and not timer.was_lost then
            timer.was_lost = true
            log_end(timer, "was lost")
        end
    end

    active_name = name
    is_first_check = false
end

-- Returns the seconds left on a computer and its limit, or nil if unknown.
-- is_partial means the real time left may be shorter.
function Access.time_left(name, limit)
    local timer = timers[name]
    if not timer then return limit, limit, false end
    local used = timer.used
    if timer.left_at and last_time and last_time - timer.left_at >= timer.reset then used = 0 end
    return math.max(timer.limit - used, 0), timer.limit, timer.is_partial
end

function Access.format(seconds)
    local whole = math.floor(seconds)
    return string.format("%d:%02d", whole // 60, whole % 60)
end

function Access.is_low(seconds)
    return seconds <= WARNING_SECONDS
end

-- Returns the countdown for the current connection, or nil.
function Access.build_alert()
    if not active_name then return nil end
    local left, limit, is_partial = Access.time_left(active_name)
    if not left then return nil end
    return {
        title = "CONNECTED TO",
        name = active_name,
        note = is_partial and "up to" or "time left",
        time = Access.format(left),
        remaining = limit > 0 and math.min(left / limit, 1) or 0,
        color = Access.is_low(left) and "soon" or "info",
    }
end

return Access
