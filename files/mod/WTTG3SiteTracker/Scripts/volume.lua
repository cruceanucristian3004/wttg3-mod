-- Changes the volume of hacks, jumpscares and the sounds that warn of a threat. It
-- only changes the sounds in memory, so restarting the game without the mod brings
-- back the original volume.
local config = require("config")
local Game = require("game")

local Volume = {}

local HACKING = "/Game/Audio/SFXS/Hacking/"
local JUMPSCARES = "/Game/Audio/JumpScares/"

-- Sounds in each group, by folder. The game's coin sounds aren't listed: they
-- play KC_KeyInput, so they would be turned down twice.
local GROUPS = {
    hack_volume = {
        [HACKING] = {
            -- The hack arriving, its countdown and its result
            "SFX_Hack_PresentImpact", "LogDumpStart", "SkullPop", "SkullLaugh", "SkullOut",
            "HackBlocked", "HackFail", "HackFadeOut", "SFX_Hacking_NopSled", "TextType",
            "HackingCountDownTick", "HackingCountDownDone", "HackingTimeWarning",
            -- The minigames
            "KC_CodeBlockDismissFail", "KC_CodeBlockDismissPass", "KC_CodeBlockPresent",
            "KC_CodeLineCorrect", "KC_CodeLineWrong", "KC_KeyInput", "KC_MiniBlockPop",
            "MD_Correct", "MD_Incorrect", "MD_InputWarning",
            "SP_DeadClick", "SP_PusherPickUp", "SP_PusherPlace",
            "SP_StackPickUp", "SP_StackPlace", "SP_StackPop",
            "SS_BlockHit", "SS_CaptureNodeHit", "SS_CaptureNodeWasCaptured", "SS_DamageTaken",
            "SS_EnemySpawn", "SS_FailSkillCheck", "SS_NoJuice", "SS_QuickCharge", "SS_SphereMove",
            "T9_Fail", "T9_Glyph_Hover", "T9_Glyph_Select", "T9_Pass", "T9_Process",
        },
    },
    -- Footsteps and bomb timers aren't listed, because they warn the player.
    jumpscare_volume = {
        [JUMPSCARES] = {
            "tinnitus_long", "tinnitus_medium", "tinnitus_short", "tinnitus_very_short",
        },
        [JUMPSCARES .. "Breather/"] = {
            "Breather_Chase_StingerA", "Breather_Chase_StingerB", "Breather_Hi",
            "Breather_LaughA", "Breather_NightNight", "Breather_Stinger",
            "Breather_chase_caught_v2", "Breather_out_of_bounds_v2",
            "Breather_throw_knife_v2", "SFX_Breather_YourDead",
        },
        [JUMPSCARES .. "Cletus/"] = {
            "Cletus_Stinger", "Cletus_Voice_computer_kill", "Cletus_Voice_computer_threaten",
            "Cletus_Voice_outdoor_kill", "Cletus_Voice_outdoor_threaten",
            "Cletus_chair_kill_v2", "Cletus_chair_threaten_v2",
            "Cletus_outdoor_kill_v2", "Cletus_outdoor_threaten_v2",
        },
        [JUMPSCARES .. "Kidnapper/"] = {
            "kidnapper_computer_headbutt_v2", "kidnapper_elbow_v2", "kidnapper_office_door_v2",
            "kidnapper_tackle_v2", "wttg3_sfx_stinger_kidnapper",
        },
        [JUMPSCARES .. "Lucas/"] = {
            "Lucas_AdamSendsRegards", "Lucas_BackDoor_Kill", "Lucas_Door_Kill",
            "Lucas_IWillPrayForYou", "Lucas_Stinger", "Lucas_YouFool",
            "Lucas_behind_kill_a", "Lucas_behind_kill_b", "Lucas_computer_kill",
            "Lucas_laundry_kill", "Lucas_locker_kill",
        },
        [JUMPSCARES .. "Noir/"] = {
            "Noir_ComputerKill", "Noir_FailedLookMechanic", "Noir_Myra_BehindKillA",
            "Noir_Myra_BehindKillB", "Noir_OutSide_TooCloseMyra",
            "Noir_OutSide_TooClosePatrick", "Noir_Stinger", "Noir_TooCloseMyra",
            "Noir_TooClosePatrick", "Noir_Voice_Myra_Backoff", "Noir_Voice_Myra_BadBoy",
            "Noir_Voice_Myra_GoodBoy", "Noir_Voice_Myra_LaughA", "Noir_Voice_Myra_Remember",
            "Noir_Voice_Myra_Whif",
        },
        [JUMPSCARES .. "Tanner/"] = {
            "SFX_Tanner_Voice_EyeSeeYou", "SFX_Tanner_Voice_Tata", "Tanner_Demographic",
            "Tanner_Stinger", "Tanner_TackleKill", "Tanner_desk_kill_v2", "Tanner_eye_stabl_v2",
        },
        [JUMPSCARES .. "Tucker/"] = {
            "Tucker_Stinger", "Tucker_Voice_behind_kill_v2", "Tucker_Voice_computer_kill_v2",
            "Tucker_Voice_router_kill_v2", "Tucker_behind_kill_v2", "Tucker_computer_kill_v2",
            "Tucker_router_kill_v2",
        },
        ["/Game/Audio/SFXS/Threats/Tanner/"] = { "TannerCamJump" },
        ["/Game/Audio/SFXS/Bomb/"] = { "SFX_BombDetonation_v2" },
        ["/Game/Audio/SFXS/Player/"] = { "SFX_heart_attack_death" },
    },
    -- Sounds that warn of a threat. The footsteps are the threats' own versions:
    -- the files inside them are also the player's footsteps, so they're not listed.
    cue_volume = {
        ["/Game/Audio/SFXS/Queues/"] = { "SFX_Lucas_LockPick", "SFX_TuckerBehind", "SFX_TuckerLeft" },
        ["/Game/Audio/SFXS/Threats/Tanner/"] = { "Tanner_DoorBonk" },
        ["/Game/Audio/SFXS/Threats/Kidnapper/"] = { "SFX_Line1" },
        ["/Game/Audio/SFXS/Bomb/"] = { "SFX_BombTick", "SFX_BombTimer", "SFX_BombTimer_Panic" },
        ["/Game/Audio/SFXS/FootSteps/Asphalt/"] = {
            "Lucas_FootSteps_Aslphat", "SFX_FootSteps_Asphalt_Breather_Cue",
        },
        ["/Game/Audio/SFXS/FootSteps/Carpet/"] = {
            "Lucas_FootSteps_Carpet", "SFX_FootSteps_Carpet_Breather_Cue",
        },
        ["/Game/Audio/SFXS/FootSteps/Concrete/"] = {
            "Lucas_FootSteps_Concrete", "SFX_FootSteps_Concrete_Breather_Cue",
        },
        ["/Game/Audio/SFXS/FootSteps/Tiles/"] = {
            "Lucas_FootSteps_Tile", "SFX_FootSteps_Tiles_Breather_Cue",
        },
        ["/Game/Audio/SFXS/FootSteps/Grass/"] = { "SFX_FootSteps_Grass_Breather_Cue" },
        ["/Game/Audio/SFXS/FootSteps/Wood/"] = { "SFX_FootSteps_Wood_Breather_Cue" },
    },
}

-- Lucas picking the lock is a newer kind of sound that has no volume of its own.
-- It's played by a speaker in each back door, so that speaker's volume is changed.
local DOOR_CLASSES = { "BP_MotelBackDoorFix_C", "BP_MotelBackDoorBFix_C" }
local DOOR_SPEAKER = "MS_LucasLockPick"
local DOOR_SEARCH_SECONDS = 15

-- Played as a preview when the player changes the setting.
Volume.PREVIEWS = {
    hack_volume = HACKING .. "SFX_Hack_PresentImpact",
    jumpscare_volume = JUMPSCARES .. "Lucas/Lucas_Stinger",
    cue_volume = "/Game/Audio/SFXS/Queues/SFX_Lucas_LockPick",
}

-- Every sound, as { name, path, setting, object, original, applied }.
-- The last three are only there once the sound is loaded.
local sounds = {}
for setting, folders in pairs(GROUPS) do
    for folder, names in pairs(folders) do
        for _, name in ipairs(names) do
            sounds[#sounds + 1] = {
                name = name, path = folder .. name .. "." .. name, setting = setting,
            }
        end
    end
end

-- These values outlive a reload of the mod, so a sound that was already turned
-- down isn't mistaken for its original volume.
local SHARED_PREFIX = "WTTG3SiteTracker_volume_"

local function is_near(a, b)
    return math.abs(a - b) <= 0.001
end

local function recall(sound, current)
    local original = ModRef:GetSharedVariable(SHARED_PREFIX .. sound.name .. "_original")
    local applied = ModRef:GetSharedVariable(SHARED_PREFIX .. sound.name .. "_applied")
    if type(original) ~= "number" or type(applied) ~= "number" then return end
    if is_near(current, applied) then
        sound.original, sound.applied = original, applied
    end
end

local function remember(sound)
    ModRef:SetSharedVariable(SHARED_PREFIX .. sound.name .. "_original", sound.original)
    ModRef:SetSharedVariable(SHARED_PREFIX .. sound.name .. "_applied", sound.applied)
end

-- Sound files and sound cues keep their volume in different fields.
local function volume_field(object)
    local class = object:GetClass():GetFName():ToString()
    if class == "SoundCue" then return "VolumeMultiplier" end
    if class == "SoundWave" then return "Volume" end
    return nil
end

local function is_loaded(sound)
    return sound.object ~= nil and sound.object:IsValid()
end

local function apply_to(sound)
    if not is_loaded(sound) then
        sound.object = nil
        local object = StaticFindObject(sound.path)
        if not object:IsValid() then return end
        sound.object = object
        sound.field = volume_field(object)
    end
    if not sound.field then return end

    local current = sound.object[sound.field]
    if not sound.applied then recall(sound, current) end
    -- A different value means the game loaded the sound again.
    if not sound.applied or not is_near(current, sound.applied) then
        sound.original, sound.applied = current, current
    end

    local wanted = sound.original * config[sound.setting] / 100
    if not is_near(current, wanted) then
        sound.object[sound.field] = wanted
        sound.applied = wanted
        remember(sound)
    end
end

-- The doors of the current run, found once because searching is slow.
local doors = {}
local doors_run, doors_searched_at = nil, nil
local speakers = {} -- By address: { original, applied }.

local function find_doors()
    local run = Game.run_id()
    if run ~= doors_run then
        doors, doors_run, doors_searched_at, speakers = {}, run, nil, {}
    end
    if #doors > 0 or not run then return doors end
    if doors_searched_at and os.clock() - doors_searched_at < DOOR_SEARCH_SECONDS then return doors end
    doors_searched_at = os.clock()
    for _, class in ipairs(DOOR_CLASSES) do
        for _, door in ipairs(FindAllOf(class) or {}) do
            if door:IsValid() and not door:GetFullName():find("Default__", 1, true) then
                doors[#doors + 1] = door
            end
        end
    end
    return doors
end

local function apply_to_doors()
    -- Nothing to do, or to undo, at the normal volume.
    if config.cue_volume == 100 and next(speakers) == nil then return end
    for _, door in ipairs(find_doors()) do
        local speaker = door:IsValid() and door[DOOR_SPEAKER]
        if speaker and speaker:IsValid() then
            local id = speaker:GetAddress()
            local known = speakers[id]
            if not known then
                known = { original = speaker.VolumeMultiplier }
                known.applied = known.original
                speakers[id] = known
            end
            local wanted = known.original * config.cue_volume / 100
            if not is_near(known.applied, wanted) then
                speaker:SetVolumeMultiplier(wanted)
                known.applied = wanted
            end
        end
    end
end

-- Sets the volume of every sound that's loaded.
function Volume.apply()
    for _, sound in ipairs(sounds) do apply_to(sound) end
    apply_to_doors()
end

-- Only looks for sounds that were just loaded, so it's fast enough to call often.
-- Jumpscares are loudest at the start, so they have to be caught early.
function Volume.apply_to_new()
    for _, sound in ipairs(sounds) do
        if config[sound.setting] < 100 and not is_loaded(sound) then apply_to(sound) end
    end
end

return Volume
