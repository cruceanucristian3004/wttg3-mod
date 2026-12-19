-- Sends the game's own threat messages through native/threats.dll, for game
-- versions without developer commands. The source of the DLL is threats.c.
local Game = require("game")

local Threats = {}

local CHANNEL = "GamePlayMessage.Channel.ThreatData"
local MESSAGE_TYPE = "/Script/WTTGSD.ThreatDataPayLoad"
local EXPORTS = {
    "reset", "next", "send_threat",
    "digit_0", "digit_1", "digit_2", "digit_3", "digit_4", "digit_5", "digit_6", "digit_7",
    "digit_8", "digit_9", "digit_a", "digit_b", "digit_c", "digit_d", "digit_e", "digit_f",
}

-- The numbers are the same in every version checked so far. The names make sure
-- that an update hasn't given a number another meaning.
Threats.LUCAS_COMPUTER_KILL = {
    threat = 11, threat_name = "LUCAS",
    action = 7, action_name = "STAGE_COMPUTER_KILL", action_enum = "ELucasThreatActions",
}
Threats.CLETUS_SPAWN = {
    threat = 9, threat_name = "CLETUS",
    action = 1, action_name = "TEST_SPAWN", action_enum = "ECletusThreatActions",
}

local functions = nil

local function dll_path()
    local ok, source = pcall(function() return debug.getinfo(1, "S").source end)
    local folder = ok and source and source:gsub("^@", ""):match("^(.*)[/\\]Scripts[/\\]")
    return (folder or "ue4ss/Mods/WTTG3SiteTracker") .. "/native/threats.dll"
end

local function load_functions()
    if functions then return functions end
    local path, loaded = dll_path(), {}
    for _, name in ipairs(EXPORTS) do
        local func, err = package.loadlib(path, name)
        if not func then error("couldn't load threats.dll: " .. tostring(err)) end
        loaded[name] = func
    end
    functions = loaded
    return functions
end

local function has_name(enum, value, expected)
    local object = StaticFindObject("/Script/WTTGSD." .. enum)
    if not object:IsValid() then return false end
    local name = object:GetNameByValue(value):ToString()
    return name:match("([^:]+)$") == expected
end

-- Sends one of the threats above. Must run on the game thread.
function Threats.send(threat)
    if not has_name("EThreatTypes", threat.threat, threat.threat_name)
        or not has_name(threat.action_enum, threat.action, threat.action_name) then
        error("this game version numbers its threats differently")
    end
    local subsystem = Game.live_instance("GameplayMessageSubsystem")
    local message_type = StaticFindObject(MESSAGE_TYPE)
    local channel = FName(CHANNEL):GetComparisonIndex()
    if not subsystem or not message_type:IsValid() or channel == 0 then
        error("the game's message system wasn't found")
    end

    local dll = load_functions()
    local numbers = {
        subsystem:GetAddress(), channel, message_type:GetAddress(), threat.threat, threat.action,
    }
    dll.reset()
    for index, number in ipairs(numbers) do
        if index > 1 then dll.next() end
        for digit in string.format("%x", number):gmatch(".") do dll["digit_" .. digit]() end
    end
    -- The DLL hands back the argument only if it sent the message.
    if dll.send_threat("sent") ~= "sent" then
        error("threats.dll doesn't support this game version")
    end
end

return Threats
