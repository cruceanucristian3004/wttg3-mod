-- Voodoo: a contact in CryptoChat who hacks, delivers drugs and kills rivals. He
-- shows up once the player has found a key. Unlike the tracker itself, he changes
-- the current run.
--
-- He isn't a new entry in the game's list of contacts, because the save file only
-- knows the game's own ones. Instead, he takes over one of the background chatters,
-- who never answer the player. The services are the game's own functions.
local config = require("config")
local Game = require("game")
local Notify = require("notify")
local UI = require("ui")

local Voodoo = {}

local NAME = "Voodoo"
-- The first of these chatters that's in the run becomes Voodoo. Always using the
-- same one keeps his conversation after loading a save.
local CHATTERS = {
    "Agents.Name.Chatter.Ace", "Agents.Name.Chatter.Oaks", "Agents.Name.Chatter.Milan",
}
local AVATAR = "/Game/Images/UI/HUD/Skull64"

-- Loading a save restores the conversation a moment after the run starts.
local SETTLE_SECONDS = 5
local REPLY_MS = 1200
local DELIVERY_MS = 8000
local COMMITTED_WITH_ENTER = 1

-- The hardest hack in the game. It takes up to 14 seconds.
local HACK_TIER = 10
local HACK_SECONDS = 20
-- The game multiplies its own chance by this, so the result is always over 100%.
local CERTAIN = 100000

local OFFLINE = 0 -- ENetworkHubStatus

local ITEMS = "/Game/Blueprints/PlayerItems/"
local DRUGS = {
    { name = "Crankd", item = "BP_CrankdProxy", words = { "crankd", "crank" } },
    { name = "Zannac", item = "BP_ZannacProxy", words = { "zannac", "pills" } },
    { name = "Krystal King", item = "BP_MethProxy", words = { "krystal", "crystal", "meth" } },
}
-- Where the items land, in centimeters: behind the player, next to each other.
local DROP_BEHIND, DROP_SPACING = 90, 25

local MENU = "Tell me what you need:\n"
    .. "HACK and a name: a max tier hack, you get the coins\n"
    .. "DRUGS: Crankd, Zannac and Krystal King, right to your room\n"
    .. "KILL and a name: they're gone for good"

local agent = nil -- The chatter who became Voodoo.
local run_id = nil
local run_started_at = 0
local waiting_for = nil -- "hack" or "kill", while he waits for a name.
local delivering = false
local contracts = {} -- By rival's address: their name, until the hitman is done.
local hacked_at = {} -- By rival's address: when the last hack started.

----------------------------------------------------------------------
-- The player's keys
----------------------------------------------------------------------

-- The game doesn't share this count with mods, so these two hidden numbers of
-- the KeyManager get a name here. Their difference is the number of found keys.
local keys_registered = nil
local KEY_FIELDS = { VoodooKeysA = 0x120, VoodooKeysB = 0x118 }

local function register_key_fields()
    if keys_registered ~= nil then return keys_registered end
    keys_registered = pcall(function()
        for name, offset in pairs(KEY_FIELDS) do
            RegisterCustomProperty({
                Name = name, Type = PropertyTypes.IntProperty,
                BelongsToClass = "/Script/WTTGSD.KeyManager", OffsetInternal = offset,
            })
        end
    end)
    if not keys_registered then Game.log("Voodoo: couldn't read the key count directly.") end
    return keys_registered
end

local function is_small(number)
    return type(number) == "number" and number >= 0 and number <= 64
end

local function has_found_key()
    local manager = Game.live_instance("KeyManager")
    if manager and register_key_fields() then
        local a, b = manager.VoodooKeysA, manager.VoodooKeysB
        -- Other values mean a game update moved the numbers.
        if is_small(a) and is_small(b) and a >= b then return a > b end
    end
    -- Only up to date after the game has saved.
    local player = Game.live_instance("PlayerData")
    local found = false
    if player then
        player.SavedDiscoveredKeys:ForEach(function(_, item)
            if item:get().Discovered then found = true end
        end)
    end
    return found
end

----------------------------------------------------------------------
-- The contact and his messages
----------------------------------------------------------------------

local function tag_of(contact)
    return contact.Name.TagName:ToString()
end

-- The chat needs both of these, so never use a contact without them.
local function is_usable(contact)
    return contact:IsValid() and contact.MetaData:IsValid() and contact.BehaviourTree:IsValid()
end

local function find_chatter()
    local manager = Game.live_instance("AgentManager")
    if not manager then return nil end
    local found = {}
    manager.Agents:ForEach(function(key, item)
        found[key:get().TagName:ToString()] = item:get()
    end)
    for _, tag in ipairs(CHATTERS) do
        if found[tag] and is_usable(found[tag]) then return found[tag] end
    end
    return nil
end

local function become_voodoo(contact)
    contact.DisplayName = NAME
    contact.IsOffline = false
    contact.BlockedPlayer = false
    local avatar = UI.find_asset(AVATAR)
    if avatar then
        contact.T_PopUp = avatar
        contact.T_Message = avatar
    end
end

local function has_conversation(tag)
    local messaging = Game.live_instance("MessagingSubsystem")
    local found = false
    if messaging then
        messaging.MessageHistory:ForEach(function(key, item)
            if key:get().TagName:ToString() == tag and #item:get().Messages > 0 then found = true end
        end)
    end
    return found
end

-- Sends a message the way the game does. The game adds the time and the contact,
-- and saves it in the conversation.
local function say(text)
    local messaging = Game.live_instance("MessagingSubsystem")
    local class = StaticFindObject("/Script/WTTGSD.MessageObject")
    if not messaging or not class:IsValid() or not agent or not is_usable(agent) then
        error("the chat isn't available")
    end
    local message = StaticConstructObject(class, messaging)
    if not message:IsValid() then error("couldn't create the message") end
    message.Agent.TagName = agent.Name.TagName
    message.FullMessage = text
    message.FromPlayer = false
    message.AcceptingResponse = true -- Lets the player write back.
    if message.Agent.TagName:ToString() ~= tag_of(agent) then error("the message has no sender") end
    messaging:ProcessMessage(message)
end

-- Runs an action later, and logs it if it fails. Skipped if the run has ended.
local function run_later(delay_ms, action)
    local started_in = run_id
    ExecuteInGameThreadWithDelay(delay_ms, function()
        if not started_in or Game.run_id() ~= started_in then return end
        local ok, err = pcall(action)
        if not ok then Game.log("Voodoo: " .. tostring(err)) end
    end)
end

----------------------------------------------------------------------
-- Hacks and hitmen
----------------------------------------------------------------------

-- Returns every rival as { name, player, data }.
local function read_rivals()
    local rivals = {}
    local director = Game.live_instance("SimulationDirector")
    if not director then return rivals end
    director.SimulatedPlayers:ForEach(function(_, item)
        local player = item:get()
        local data = player:IsValid() and player.PlayerData
        if data and data:IsValid() then
            local name = Game.to_text(data.SimulatedPlayerUsername) or ""
            if name ~= "" then
                rivals[#rivals + 1] = { name = name, player = player, data = data }
            end
        end
    end)
    return rivals
end

local commands = nil
local holder = nil

-- The game's own simulation commands. A hack keeps using this object until it's
-- done, so a hidden widget holds on to it: otherwise the game could delete it
-- too early and crash.
local function get_commands()
    if commands and commands:IsValid() and holder and holder:IsValid()
        and holder:IsInViewport() then
        return commands
    end
    commands, holder = nil, nil

    local manager = StaticConstructObject(
        StaticFindObject("/Script/Engine.CheatManager"), Game.local_controller())
    if not manager:IsValid() then error("couldn't create the command manager") end
    local created = StaticConstructObject(
        StaticFindObject("/Script/WTTGSD.SimulationCheatManagerExtension"), manager)
    if not created:IsValid() then error("couldn't create the commands") end

    local widget, tree, canvas = UI.create_screen("Voodoo")
    local box = UI.box(tree, "ink", 0)
    canvas:AddChildToCanvas(box.object)
    box.object.Background.ResourceObject = created
    if box.object.Background.ResourceObject:GetAddress() ~= created:GetAddress() then
        error("couldn't keep the commands")
    end
    widget:SetVisibility(UI.COLLAPSED)
    widget:AddToViewport(0)
    commands, holder = created, widget
    return commands
end

-- Runs a command that rolls the dice right away, with a certain result. modifier
-- is the field in the rival's settings that the game multiplies its chance by.
local function run_certain(rival, modifier, command)
    local brain = rival.player.Brain
    if not brain:IsValid() then error("the rival has no settings") end
    local original = brain[modifier]
    if type(original) ~= "number" then error("the game has no " .. modifier) end
    local simulation = get_commands()
    brain[modifier] = CERTAIN
    local ok, err = pcall(command, simulation)
    brain[modifier] = original
    if not ok then error(err) end
end

local function hack(rival)
    if rival.data.CurrentNetworkStatus == OFFLINE then
        return rival.name .. " is offline. Nobody can get in until they're back."
    end
    local id = rival.player:GetAddress()
    local is_running = hacked_at[id] and os.clock() - hacked_at[id] < HACK_SECONDS
    if rival.data.bIsStalled or is_running then
        return rival.name .. " is busy getting hacked already. Give it a minute."
    end
    run_certain(rival, "HackLossChanceModifier", function(simulation)
        simulation:SIM_HackPlayer(rival.name, HACK_TIER)
    end)
    hacked_at[id] = os.clock()
    Game.log("Voodoo: hack on " .. rival.name)
    return "Max tier, aimed at " .. rival.name .. ". Their coins land in your wallet in about 15 seconds."
end

local function kill(rival)
    local id = rival.player:GetAddress()
    if contracts[id] then return "Patience. " .. rival.name .. " is already being taken care of." end
    run_certain(rival, "DeathChanceModifier", function(simulation)
        simulation:SIM_AttemptKill(rival.name)
    end)
    contracts[id] = rival.name
    Game.log("Voodoo: hitman sent to " .. rival.name)
    return "Consider it done. " .. rival.name .. " has a visitor on the way."
end

-- Tells the player once a hitman is done.
local function report_kills()
    if not next(contracts) then return end
    for _, rival in ipairs(read_rivals()) do
        local id = rival.player:GetAddress()
        if contracts[id] and rival.data.bIsDead then
            contracts[id] = nil
            Game.log("Voodoo: " .. rival.name .. " is dead")
            say(rival.name .. " won't be a problem anymore.")
        end
    end
end

----------------------------------------------------------------------
-- Drugs
----------------------------------------------------------------------

local function item_class(name)
    local path = ITEMS .. name
    local class_path = path .. "." .. name .. "_C"
    local class = StaticFindObject(class_path)
    for _, form in ipairs({ path, class_path }) do
        if class:IsValid() then break end
        LoadAsset(form)
        class = StaticFindObject(class_path)
    end
    if not class:IsValid() then error("item not found: " .. name) end
    return class
end

-- Puts the items on the floor behind the player's chair.
local function drop(drugs)
    local controller = Game.local_controller()
    local character = Game.live_instance("MainCharacter")
    if not controller or not character then error("the player wasn't found") end
    local at = character:K2_GetActorLocation()
    local yaw = math.rad(controller.PlayerCameraManager:GetCameraRotation().Yaw)
    local forward_x, forward_y = math.cos(yaw), math.sin(yaw)

    local world = controller:GetWorld()
    local dropped = 0
    for index, drug in ipairs(drugs) do
        local side = (index - (#drugs + 1) / 2) * DROP_SPACING
        local item = world:SpawnActor(item_class(drug.item), {
            X = at.X - forward_x * DROP_BEHIND - forward_y * side,
            Y = at.Y - forward_y * DROP_BEHIND + forward_x * side,
            Z = at.Z,
        }, { Pitch = 0, Yaw = 0, Roll = 0 })
        if item and item:IsValid() then dropped = dropped + 1 end
    end
    Game.log("Voodoo: delivered " .. dropped .. " of " .. #drugs .. " items")
    if dropped == 0 then error("no item could be delivered") end
end

local function deliver(drugs)
    if delivering then return "One package at a time. It's coming." end
    delivering = true
    run_later(DELIVERY_MS, function()
        delivering = false
        local ok, err = pcall(drop, drugs)
        say(ok and "Package is on the floor behind your chair. I was never there."
            or "Something went wrong with the delivery. Ask me again.")
        if not ok then error(err) end
    end)
    local names = {}
    for index, drug in ipairs(drugs) do names[index] = drug.name end
    return table.concat(names, ", ") .. ". Give me a few seconds."
end

----------------------------------------------------------------------
-- Understanding the player
----------------------------------------------------------------------

-- Ignores capital letters, punctuation and spaces at the ends.
local function normalize(text)
    text = text:lower():gsub("%p", " "):gsub("%s+", " ")
    return text:match("^%s*(.-)%s*$")
end

local function has_word(text, words)
    for _, word in ipairs(words) do
        if (" " .. text .. " "):find(" " .. word .. " ", 1, true) then return true end
    end
    return false
end

local HACK_WORDS = { "hack", "hacks", "hacking", "hacker" }
local KILL_WORDS = { "kill", "hitman", "hit", "murder", "eliminate", "take out", "get rid of" }
local DRUG_WORDS = { "drugs", "drug", "package" }

local function rival_in(text, rivals)
    for _, rival in ipairs(rivals) do
        if text:find(normalize(rival.name), 1, true) then return rival end
    end
    return nil
end

local function alive(rivals)
    local names = {}
    for _, rival in ipairs(rivals) do
        if not rival.data.bIsDead then names[#names + 1] = rival.name end
    end
    return names
end

local function handle_target(service, text)
    local rivals = read_rivals()
    local rival = rival_in(text, rivals)
    if not rival then
        local names = alive(rivals)
        if #names == 0 then
            waiting_for = nil
            return "There's nobody left to go after."
        end
        waiting_for = service
        return "Give me a name: " .. table.concat(names, ", ")
    end
    waiting_for = nil
    if rival.data.bIsDead then return rival.name .. " is already dead." end
    return service == "hack" and hack(rival) or kill(rival)
end

local function wanted_drugs(text)
    local drugs = {}
    for _, drug in ipairs(DRUGS) do
        if has_word(text, drug.words) then drugs[#drugs + 1] = drug end
    end
    if #drugs == 0 and has_word(text, DRUG_WORDS) then return DRUGS end
    return #drugs > 0 and drugs or nil
end

-- Does what the player asked for, and returns the answer.
local function answer(message)
    local text = normalize(message)
    local service = has_word(text, KILL_WORDS) and "kill" or has_word(text, HACK_WORDS) and "hack"
    if service then return handle_target(service, text) end
    local drugs = wanted_drugs(text)
    if drugs then
        waiting_for = nil
        return deliver(drugs)
    end
    if waiting_for then return handle_target(waiting_for, text) end
    return MENU
end

local function on_message(message)
    run_later(REPLY_MS, function()
        local ok, reply = pcall(answer, message)
        if not ok then
            Game.log("Voodoo: " .. tostring(reply))
            reply = "Can't do that right now. Try again later."
        end
        say(reply)
    end)
end

local hooked = false
local function connect_chat()
    local path = "/Script/WTTGSD.CryptChat:OnPlayerChatInputCommitted"
    if hooked or not StaticFindObject(path):IsValid() then return end
    hooked = true
    RegisterHook(path, function(chat, text, commit_method)
        local ok, err = pcall(function()
            if not agent or not config.voodoo then return end
            if commit_method:get() ~= COMMITTED_WITH_ENTER then return end
            local contact = chat:get().CurrentAgentObject
            if not contact:IsValid() or contact:GetAddress() ~= agent:GetAddress() then return end
            local message = text:get():ToString()
            if message:find("%S") then on_message(message) end
        end)
        if not ok then Game.log("Voodoo couldn't read the chat: " .. tostring(err)) end
    end)
end

----------------------------------------------------------------------
-- Showing up
----------------------------------------------------------------------

local no_chatter_logged = false

local function reset()
    agent, waiting_for, delivering = nil, nil, false
    contracts, hacked_at = {}, {}
    commands, holder = nil, nil
    no_chatter_logged = false
end

-- Call about once a second. Brings Voodoo in once the player has found a key.
function Voodoo.update()
    local id = Game.run_id()
    if id ~= run_id then
        reset()
        run_id = id
        run_started_at = os.clock()
    end
    if not id or not config.voodoo then return end
    if agent then
        report_kills()
        return
    end
    if os.clock() - run_started_at < SETTLE_SECONDS or not has_found_key() then return end

    local contact = find_chatter()
    if not contact then
        -- The contacts may still be loading, so try again next time.
        if not no_chatter_logged then Game.log("Voodoo: no chatter to take over yet.") end
        no_chatter_logged = true
        return
    end
    local is_known = has_conversation(tag_of(contact))
    become_voodoo(contact)
    agent = contact
    connect_chat()
    Game.log("Voodoo is here, as " .. tag_of(contact) .. (is_known and ", again" or ""))
    if is_known then return end

    say("You found a key. That got my attention. I'm Voodoo, and I do a bit of everything.\n" .. MENU)
    Notify.show({ title = NAME, text = "wrote to you in CryptoChat", tag = "CONTACT", color = "info" })
end

return Voodoo
