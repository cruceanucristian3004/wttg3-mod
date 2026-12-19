-- Turns down the sounds of incoming hacks. It only changes the sounds in
-- memory, so restarting the game without the mod brings back the original volume.
local config = require("config")
local Game = require("game")

local HackVolume = {}

local FOLDER = "/Game/Audio/SFXS/Hacking/"
local SOUNDS = {
    "SFX_Hack_PresentImpact", "LogDumpStart", "SkullPop", "SkullLaugh", "SkullOut",
    "HackBlocked", "HackFail", "HackFadeOut", "SFX_Hacking_NopSled",
    "HackingCountDownTick", "HackingCountDownDone", "HackingTimeWarning",
}

-- Played as a preview when the player changes the setting.
HackVolume.PREVIEW = FOLDER .. "SFX_Hack_PresentImpact"

-- By sound: { original, applied }
local known = {}

-- These values outlive a reload of the mod, so a sound that was already turned
-- down isn't mistaken for its original volume.
local SHARED_PREFIX = "WTTG3SiteTracker_volume_"

local function recall(name, current)
    local original = ModRef:GetSharedVariable(SHARED_PREFIX .. name .. "_original")
    local applied = ModRef:GetSharedVariable(SHARED_PREFIX .. name .. "_applied")
    if type(original) ~= "number" or type(applied) ~= "number" then return nil end
    if math.abs(current - applied) > 0.001 then return nil end
    return { original = original, applied = applied }
end

local function remember(name, entry)
    ModRef:SetSharedVariable(SHARED_PREFIX .. name .. "_original", entry.original)
    ModRef:SetSharedVariable(SHARED_PREFIX .. name .. "_applied", entry.applied)
end

-- Sound files and sound cues keep their volume in different fields.
local function volume_field(sound)
    local class = sound:GetClass():GetFName():ToString()
    if class == "SoundCue" then return "VolumeMultiplier" end
    if class == "SoundWave" then return "Volume" end
    return nil
end

local function apply_to(name)
    local sound = StaticFindObject(FOLDER .. name .. "." .. name)
    if not sound:IsValid() then return end
    local field = volume_field(sound)
    if not field then return end

    local current = sound[field]
    local entry = known[name] or recall(name, current)
    -- A different value means the game loaded the sound again.
    if not entry or math.abs(current - entry.applied) > 0.001 then
        entry = { original = current, applied = current }
    end
    known[name] = entry

    local wanted = entry.original * config.hack_volume / 100
    if math.abs(current - wanted) > 0.001 then
        sound[field] = wanted
        entry.applied = wanted
        remember(name, entry)
    end
end

-- Call regularly: the game only loads these sounds when it needs them.
function HackVolume.apply()
    for _, name in ipairs(SOUNDS) do apply_to(name) end
end

return HackVolume
