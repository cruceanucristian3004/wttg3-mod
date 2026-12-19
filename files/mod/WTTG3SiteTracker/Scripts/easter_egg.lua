-- Easter eggs: secret phrases sent in CryptoChat. One starts a very hard hack,
-- one sends Lucas to kill the player, and one spawns Cletus.
-- Unlike the rest of the mod, these change the current run, or end it.
local config = require("config")
local Game = require("game")
local Threats = require("threats")

local EasterEgg = {}

local HACK_PHRASE = "cristi nu da bigu"
local HACK_DELAY_MS = 100 -- Lets the chat finish sending the message.

local LUCAS_PHRASE = "nu respect kendama"
local LUCAS_DELAY_MS = 500
local LUCAS_CHECK_MS = 8000

local CLETUS_PHRASE = "where is my shit"
local CLETUS_DELAY_MS = 500

local COOLDOWN_SECONDS = 30

-- How long the hardest tier stays in place for the game's own hack. This must
-- be shorter than the cooldown, so it's always undone before the next hack.
local HARD_TIER_MS = 25000

-- EHackGames: 1 MemDeallocater, 2 StackPusher, 3 KernalCompiler, 4 Tokenine.
local HACK_GAMES = { 1, 2, 3, 4 }
local HIGHEST_TIER = 10
-- Used if the game's tier list can't be read.
local FALLBACK_TIER = 9

local COMMITTED_WITH_ENTER = 1
local CHEAT_CLASS = "/Script/WTTGSD.WTTGSDCheatManager"
-- The chat box function belongs to one of these classes.
local CHAT_FUNCTIONS = {
    "/Script/WTTGSD.CryptChat:OnPlayerChatInputCommitted",
    "/Script/WTTGSD.CryptChatMessageBox:OnPlayerChatInputCommitted",
}

local hooked = false
local last_triggered = nil

-- Ignores capital letters, punctuation and extra spaces.
local function normalize(text)
    text = text:lower():gsub("%p", " "):gsub("%s+", " ")
    return text:match("^%s*(.-)%s*$")
end

-- Reads the highest tier from the hack minigames themselves.
local function hardest_tier()
    local highest = 0
    for _, minigame in ipairs(FindAllOf("HackMiniGame") or {}) do
        pcall(function()
            minigame.HackingTierByLevel:ForEach(function(key)
                local tier = key:get()
                if type(tier) == "number" and tier > highest then highest = tier end
            end)
        end)
    end
    Game.log("Easter egg: highest hack tier found is " .. highest)
    if highest >= 1 and highest <= HIGHEST_TIER then return highest end
    return FALLBACK_TIER
end

-- The developer commands differ between game versions, so each one is checked
-- before it's used. Calling one with the wrong inputs could crash the game.

-- Returns a function's inputs, such as "IntProperty,BoolProperty", or nil if
-- the function doesn't exist.
local function inputs_of(path)
    local func = StaticFindObject(path)
    if not func:IsValid() then return nil end
    local kinds = {}
    for index, field in ipairs(Game.fields_of(func)) do kinds[index] = field.kind end
    return table.concat(kinds, ",")
end

local function has_command(name, inputs)
    return inputs_of(CHEAT_CLASS .. ":" .. name) == inputs
end

-- A separate object, so the player's own cheat manager isn't replaced.
local function create_commands()
    local cheats = StaticConstructObject(
        StaticFindObject(CHEAT_CLASS), Game.local_controller())
    if not cheats:IsValid() then error("couldn't create the cheat manager") end
    return cheats
end

-- Logs which commands this game version has, so a log shows what to fix.
local function log_commands()
    local class = StaticFindObject(CHEAT_CLASS)
    if not class:IsValid() then
        Game.log("COMMANDS this game version has no developer commands")
        return
    end
    local found, total = {}, 0
    class:ForEachFunction(function(func)
        total = total + 1
        local name = func:GetFName():ToString()
        if name:find("Hack") or name:find("Lucas") or name:find("Cletus") then
            found[#found + 1] = name .. "(" .. inputs_of(CHEAT_CLASS .. ":" .. name) .. ")"
        end
    end)
    Game.log("COMMANDS " .. total .. " in total: " .. table.concat(found, ", "))
end

local function player_can_be_targeted()
    if Game.is_at_computer() then return true end
    Game.log("Easter egg: skipped, the player left the computer.")
    return false
end

-- Makes every hack use the hardest tier. Returns a function that undoes it.
-- The game picks the tier by the player's level from a list in each minigame.
local function use_hardest_tier()
    local saved = {}
    for _, minigame in ipairs(FindAllOf("HackMiniGame") or {}) do
        if minigame:IsValid() and not minigame:GetFullName():find("Default__", 1, true) then
            local tiers, highest = {}, 0
            minigame.HackingTierByLevel:ForEach(function(level, tier)
                tiers[level:get()] = tier:get()
                highest = math.max(highest, level:get())
            end)
            if highest > 0 and tiers[highest]:IsValid() then
                minigame.HackingTierByLevel:ForEach(function(_, tier) tier:set(tiers[highest]) end)
                saved[#saved + 1] = { minigame = minigame, tiers = tiers }
            end
        end
    end
    Game.log("Easter egg: " .. #saved .. " minigames set to the hardest tier")

    return function()
        for _, entry in ipairs(saved) do
            if entry.minigame:IsValid() then
                entry.minigame.HackingTierByLevel:ForEach(function(level, tier)
                    local original = entry.tiers[level:get()]
                    if original and original:IsValid() then tier:set(original) end
                end)
            end
        end
    end
end

-- Starts the game's own random hack. Normally it only happens by chance, and a
-- firewall can block it, so both are changed for just this one call.
local function start_game_hack(manager)
    local tiers_ok, undo_tiers = pcall(use_hardest_tier)
    if tiers_ok then
        ExecuteInGameThreadWithDelay(HARD_TIER_MS, function() pcall(undo_tiers) end)
    else
        Game.log("Easter egg: the hack uses its normal tier: " .. tostring(undo_tiers))
    end

    local mode, player = manager.CurrentMode, manager.PlayerData
    local chance, firewall = mode.Hacking_ChanceToFire, player.FireWallOn
    mode.Hacking_ChanceToFire = 100
    player.FireWallOn = false
    local ok, err = pcall(function() manager:InternalFireHack() end)
    mode.Hacking_ChanceToFire = chance
    player.FireWallOn = firewall
    if not ok then error(err) end
end

-- Uses the hardest hack this game version allows.
local function trigger_hack()
    if not player_can_be_targeted() then return end
    local hack = HACK_GAMES[math.random(#HACK_GAMES)]

    if has_command("TriggerTieredHack", "IntProperty,IntProperty") then
        local tier = hardest_tier()
        Game.log("Easter egg: starting hack " .. hack .. " at tier " .. tier)
        create_commands():TriggerTieredHack(hack, tier)
        return
    end

    -- Newer versions only have the game's own random hack.
    local manager = Game.live_instance("HackerManager")
    if manager and inputs_of("/Script/WTTGSD.HackerManager:InternalFireHack") == "" then
        Game.log("Easter egg: starting one of the game's own hacks")
        start_game_hack(manager)
        return
    end
    Game.log("Easter egg: this game version has no hack command.")
end

local function trigger_lucas()
    if not player_can_be_targeted() then return end
    if has_command("StageLucasComputerKill", "") then
        create_commands():StageLucasComputerKill()
    else
        Threats.send(Threats.LUCAS_COMPUTER_KILL)
    end
    Game.log("Easter egg: Lucas was sent.")
end

local function trigger_cletus()
    if not player_can_be_targeted() then return end
    if has_command("TestSpawnCletus", "") then
        create_commands():TestSpawnCletus()
    else
        Threats.send(Threats.CLETUS_SPAWN)
    end
    Game.log("Easter egg: Cletus was spawned.")
end

-- Runs an action later, and logs it if it fails.
local function run_later(delay_ms, action)
    ExecuteInGameThreadWithDelay(delay_ms, function()
        local ok, err = pcall(action)
        if not ok then Game.log("Easter egg failed: " .. tostring(err)) end
    end)
end

local function start_hack_egg(on_trigger)
    run_later(HACK_DELAY_MS, function()
        on_trigger()
        trigger_hack()
    end)
end

local function start_lucas_egg(on_trigger)
    run_later(LUCAS_DELAY_MS, function()
        on_trigger()
        trigger_lucas()
    end)
    -- Shows in the log whether the attack interrupted the player.
    run_later(LUCAS_CHECK_MS, function()
        Game.log("Easter egg: after Lucas, the player is " .. Game.player_pawn_name())
    end)
end

local function start_cletus_egg(on_trigger)
    run_later(CLETUS_DELAY_MS, function()
        on_trigger()
        trigger_cletus()
    end)
end

local EGGS = {
    { phrase = HACK_PHRASE, start = start_hack_egg },
    { phrase = LUCAS_PHRASE, start = start_lucas_egg },
    { phrase = CLETUS_PHRASE, start = start_cletus_egg },
}

local function on_chat_message(text, commit_method, on_trigger)
    if not config.easter_egg or commit_method ~= COMMITTED_WITH_ENTER then return end
    if last_triggered and os.clock() - last_triggered < COOLDOWN_SECONDS then return end
    local message = normalize(text)
    for number, egg in ipairs(EGGS) do
        if message:find(egg.phrase, 1, true) then
            last_triggered = os.clock()
            Game.log("Easter egg: secret phrase " .. number .. " received.")
            egg.start(on_trigger)
            return
        end
    end
end

-- Starts listening to the chat box. Returns true once it's connected.
-- on_trigger runs just before the hack or the attack starts.
function EasterEgg.connect(on_trigger)
    if hooked then return true end
    for _, path in ipairs(CHAT_FUNCTIONS) do
        if StaticFindObject(path):IsValid() then
            local ok, err = pcall(RegisterHook, path, function(_, text, commit_method)
                local read_ok, read_err = pcall(function()
                    on_chat_message(text:get():ToString(), commit_method:get(), on_trigger)
                end)
                if not read_ok then
                    Game.log("Easter egg couldn't read the chat: " .. tostring(read_err))
                end
            end)
            if ok then
                hooked = true
                Game.log("Easter egg ready.")
                local listed, list_err = pcall(log_commands)
                if not listed then
                    Game.log("Couldn't list the commands: " .. tostring(list_err))
                end
                return true
            end
            Game.log("Easter egg couldn't connect: " .. tostring(err))
        end
    end
    return false
end

return EasterEgg
