-- WTTG3 Site Tracker: shows which sites in your run are open right now.
local config = require("config")
local Settings = require("settings") -- Also fills in missing options in config.
local Game = require("game")
local Access = require("access")
local Panel = require("panel")
local Diagnostics = require("diagnostics")
local EasterEgg = require("easter_egg")
local Intro = require("intro")
local Notify = require("notify")
local Owner = require("owner")
local Rivals = require("rivals")
local UI = require("ui")
local VirtMesh = require("virtmesh")
local Volume = require("volume")
local Voodoo = require("voodoo")

local VERSION = "2.6"
local SITE_REFRESH_SECONDS = 30

-- Played as an example of the tracker's volume if the opening sound is off.
local DEFAULT_SOUND = "/Game/Audio/SFXS/Computer/SFX_Computer_Notification"

-- Opening these sites starts a threat, so never present them as safe.
local DANGEROUS = { ["The Bomb Maker"] = true }

local is_open = false
local page = "sites" -- sites, virtmesh or settings
local page_before_settings = "sites"
local was_open_before_settings = false
local run = nil
local run_id = nil
local run_read_at = 0

local current_wiki = nil -- Number of the last wiki the player opened.
local last_shown = {} -- What each in-game browser showed last time.

local function window_label(window)
    local range = Game.WINDOWS[window]
    return string.format(":%02d - :%02d", range[1], range[2] - 1)
end

-- The numbers of the wikis that list a site, such as "[2]".
local function wiki_tag(site)
    if #site.wikis == 0 then return "[no wiki]" end
    return "[" .. table.concat(site.wikis, ",") .. "]"
end

-- The wiki to show, or nil to show all of them.
local function shown_wiki()
    if config.only_current_wiki == false or #run.wikis == 0 then return nil end
    -- Until the player opens a wiki, show the first one, which is always unlocked.
    return current_wiki or 1
end

-- Keeps only the sites listed on the wiki being shown.
local function on_shown_wiki(sites)
    local number = shown_wiki()
    if not number then return sites end
    local result = {}
    for _, site in ipairs(sites) do
        for _, wiki in ipairs(site.wikis) do
            if wiki == number then
                result[#result + 1] = site
                break
            end
        end
    end
    return result
end

-- Lists site names with one line per wiki, such as "[1] Doughy, Encrave".
-- With a single wiki shown, it's one line without the number.
local function names_by_wiki(sites)
    if #sites == 0 then return {} end
    if shown_wiki() then
        local names = {}
        for index, site in ipairs(sites) do names[index] = site.name end
        return { table.concat(names, ", ") }
    end

    local groups, tags = {}, {}
    for _, site in ipairs(sites) do
        local tag = wiki_tag(site)
        if not groups[tag] then
            groups[tag] = {}
            tags[#tags + 1] = tag
        end
        table.insert(groups[tag], site.name)
    end
    table.sort(tags)
    local lines = {}
    for index, tag in ipairs(tags) do
        lines[index] = tag .. " " .. table.concat(groups[tag], ", ")
    end
    return lines
end

-- Describes one timed site for the panel.
local function describe_site(site, time)
    local entry = {
        name = site.name,
        detail = not shown_wiki() and wiki_tag(site) or nil,
        label = window_label(site.window),
        is_open = false, color = "dim", minutes = 0,
    }
    if not time then return entry end

    entry.is_open, entry.minutes = Game.window_state(site.window, time.minute)
    entry.color = entry.is_open and "open" or "closed"
    if not time.exact then return entry end

    if entry.is_open then
        local range = Game.WINDOWS[site.window]
        entry.label = "closes in"
        entry.remaining = entry.minutes / (range[2] - range[1])
        if entry.minutes <= config.closing_soon_minutes then entry.color = "soon" end
    else
        entry.label = "opens in"
    end
    entry.number, entry.unit = tostring(entry.minutes), "min"
    return entry
end

local function soonest_first(a, b)
    if a.minutes ~= b.minutes then return a.minutes < b.minutes end
    return a.name < b.name
end

local function clock_text(time)
    if not time then return "--:--" end
    if time.exact then return string.format("%02d:%02d", time.hour, time.minute) end
    return string.format(":%02d-:%02d", time.minute, time.minute + 14)
end

-- Adds the clock and the timeline of the hour to a page.
local function add_time(view, time)
    view.clock = clock_text(time)
    if not time then return end
    view.minute, view.is_minute_exact = time.minute, time.exact
    if time.hours_left then view.clock_note = time.hours_left .. "h left" end
end

local function build_view()
    local view = { title = "SITE TRACKER", notes = {} }
    if not run then
        view.clock = "--:--"
        view.subtitle = "No run found. Load into a run first."
        return view
    end

    local time = Game.read_clock()
    local sites, dead = on_shown_wiki(run.sites), on_shown_wiki(run.dead)
    local open, closed, always, dangerous = {}, {}, {}, {}
    for _, site in ipairs(sites) do
        if DANGEROUS[site.name] then
            dangerous[#dangerous + 1] = site
        elseif site.window == 0 then
            always[#always + 1] = site
        elseif Game.WINDOWS[site.window] then
            local entry = describe_site(site, time)
            local group = entry.is_open and open or closed
            group[#group + 1] = entry
        end
    end
    table.sort(open, soonest_first)
    table.sort(closed, soonest_first)

    view.subtitle = #sites .. " working sites, " .. #dead .. " dead"
    local wiki = run.wikis[shown_wiki()]
    if wiki then view.subtitle = wiki.name .. ": " .. view.subtitle end
    add_time(view, time)

    local function section(title, color, lines)
        return { title = title, count = tostring(#lines), color = color, lines = lines }
    end
    if time then
        view.sections = { section("OPEN NOW", "open", open) }
        if config.show_closed then view.sections[2] = section("CLOSED", "closed", closed) end
    else
        view.sections = { section("OPENING TIMES", "bright", closed) }
    end

    local function add_note(title, lines, color, is_warning)
        if #lines > 0 then
            view.notes[#view.notes + 1] = {
                title = title, text = table.concat(lines, "\n"),
                color = color, is_warning = is_warning,
                text_color = is_warning and "bright" or nil,
            }
        end
    end
    if not wiki then
        local wikis = {}
        for number, listed in ipairs(run.wikis) do
            wikis[number] = string.format("[%d] %s, %d sites", number, listed.name, listed.count)
        end
        add_note("WIKIS", wikis, "bright")
    end
    if config.show_danger then
        add_note("DANGER, DON'T OPEN", names_by_wiki(dangerous), "danger", true)
    end
    if config.show_always_open then
        add_note("ALWAYS OPEN", names_by_wiki(always), "open")
    end
    if config.show_dead then add_note("DEAD", names_by_wiki(dead), "dim") end
    return view
end

-- Reads the sites if this is a new run, or if the last read is old.
local function update_run(allow_old)
    local id = Game.run_id()
    local is_old = os.clock() - run_read_at > SITE_REFRESH_SECONDS
    if id ~= run_id then
        current_wiki = nil
        last_shown = {}
    end
    if id ~= run_id or not run or (is_old and not allow_old) then
        run = id and Game.read_sites() or nil
        run_id = id
        run_read_at = os.clock()
    end
end

-- Runs on the game thread. Closes the panel if something goes wrong.
-- allow_old skips rereading the sites, to keep opening the panel fast.
local function refresh(allow_old)
    local ok, err = pcall(function()
        local view
        local keys = {}
        if page == "settings" then
            view, keys = Settings.build_view(), Settings.footer_keys()
        else
            if page == "virtmesh" then
                view = VirtMesh.build_view()
                add_time(view, Game.read_clock())
                keys[1] = { key = config.page_key, label = "sites" }
            else
                update_run(allow_old)
                view = build_view()
                if config.virtmesh_page then
                    keys[1] = { key = config.page_key, label = "VirtMesh" }
                end
            end
            keys[#keys + 1] = { key = config.menu_key, label = "settings" }
            keys[#keys + 1] = { key = config.toggle_key, label = "close" }
            if config.show_access_time then view.alert = Access.build_alert() end
        end
        view.footer = { keys = keys, version = "v" .. VERSION }
        Panel.update(view)
    end)
    if not ok then
        is_open = false
        if page == "settings" then page = page_before_settings end
        pcall(Panel.close)
        Game.log("ERROR: " .. tostring(err))
    end
end

-- The settings can be changed anywhere.
local function may_be_open()
    return page == "settings" or not config.only_at_computer or Game.is_at_computer()
end

local function open_panel()
    if not may_be_open() then
        Game.log("Not at the computer (" .. Game.player_pawn_name() .. "), so the panel stays closed.")
        return
    end
    local started = os.clock()
    is_open = true
    refresh(true)
    -- refresh() clears is_open if it fails.
    if is_open then
        pcall(Panel.open)
        Panel.play_sound(config.open_sound)
        Game.log(string.format("Panel opened in %d ms.",
            math.floor((os.clock() - started) * 1000 + 0.5)))
    end
end

local function close_panel()
    is_open = false
    if page == "settings" then page = page_before_settings end
    Panel.play_sound(config.close_sound)
    pcall(Panel.close)
end

local function show_page(name)
    page = name
    refresh(true)
    Panel.page_changed()
end

local function open_settings()
    page_before_settings = page
    was_open_before_settings = is_open
    Settings.start()
    if is_open then
        show_page("settings")
    else
        page = "settings"
        open_panel()
    end
end

-- Goes back to what was on screen before the settings.
local function leave_settings()
    page = page_before_settings
    if page == "virtmesh" and not config.virtmesh_page then page = "sites" end
    if was_open_before_settings and may_be_open() then
        show_page(page)
    else
        close_panel()
    end
end

local function toggle()
    if not is_open then
        open_panel()
    elseif page == "settings" then
        leave_settings()
    else
        close_panel()
    end
end

local function toggle_settings()
    if is_open and page == "settings" then leave_settings() else open_settings() end
end

local function switch_page()
    if not is_open or page == "settings" then return end
    if page == "virtmesh" then
        show_page("sites")
    elseif config.virtmesh_page then
        show_page("virtmesh")
    end
end

-- Plays an example at the new volume. It waits until the player stops changing
-- the setting, so the examples don't pile up.
local preview_number = 0
local function preview_volume(setting)
    preview_number = preview_number + 1
    local number = preview_number
    ExecuteInGameThreadWithDelay(600, function()
        if number ~= preview_number then return end
        local ok, err = pcall(function()
            if setting == "tracker_volume" then
                Panel.play_sound(config.open_sound ~= "" and config.open_sound or DEFAULT_SOUND)
                return
            end
            -- Loading the sound first makes sure the new volume applies to it.
            UI.find_asset(Volume.PREVIEWS[setting])
            Volume.apply()
            -- 100%, so it's as loud as in the game.
            Panel.play_sound(Volume.PREVIEWS[setting], 100)
        end)
        if not ok then Game.log("Couldn't play the example: " .. tostring(err)) end
    end)
end

-- Changes the selected option and applies it right away.
local function change_setting(direction)
    local effect, value, key = Settings.change(direction)
    if effect == "rebuild" then
        Panel.rebuild()
        Notify.clear()
    elseif effect == "move" then
        Panel.move()
    elseif effect == "diagnostics" then
        Diagnostics.run()
    end
    show_page("settings")
    if effect == "sound" then
        Panel.play_sound(value)
    elseif effect == "volume" then
        preview_volume(key)
    elseif effect == "notify_test" then
        Notify.show({
            title = "Example", text = "found a key and has 3 keys now",
            tag = "KEY", color = "open",
        })
    end
end

-- All possible keys are registered once. What each one does is looked up when
-- it's pressed, so changes in the settings work right away.
for _, name in ipairs(Settings.all_keys()) do
    if Key[name] then
        RegisterKeyBind(Key[name], function()
            ExecuteInGameThread(function()
                if name == config.menu_key then
                    toggle_settings()
                elseif name == config.toggle_key then
                    toggle()
                elseif name == config.page_key then
                    switch_page()
                end
            end)
        end)
    else
        Game.log("Unknown key in config.lua: " .. name)
    end
end

RegisterKeyBind(Key.TAB, { ModifierKey.SHIFT }, function()
    ExecuteInGameThread(function()
        if config.use_shift_tab then toggle() end
    end)
end)

-- These keys only do something while the settings are open.
local function register_menu_key(name, action)
    RegisterKeyBind(Key[name], function()
        ExecuteInGameThread(function()
            if not is_open or page ~= "settings" or Owner.is_open() then return end
            local ok, err = pcall(action)
            if not ok then Game.log("Settings error: " .. tostring(err)) end
        end)
    end)
end

register_menu_key("UP_ARROW", function()
    Settings.select(-1)
    refresh(true)
end)
register_menu_key("DOWN_ARROW", function()
    Settings.select(1)
    refresh(true)
end)
register_menu_key("LEFT_ARROW", function() change_setting(-1) end)
register_menu_key("RIGHT_ARROW", function() change_setting(1) end)
register_menu_key("RETURN", function() change_setting(1) end)

-- The owner's testing tool: F10 asks for the password, then brings Voodoo in.
-- Without the owner's file, none of these keys are registered.
local voodoo_failed = false
local function summon_voodoo()
    voodoo_failed = false -- Gives him another chance after an error.
    local problem = Voodoo.summon()
    if problem then
        Notify.show({ title = "Voodoo", text = problem, tag = "CONTACT", color = "soon" })
    end
end

if Owner.is_here() then
    local function register_owner_key(name, action)
        if not Key[name] then return end
        RegisterKeyBind(Key[name], function()
            ExecuteInGameThread(function()
                local ok, err = pcall(action)
                if ok then return end
                pcall(Owner.close)
                Game.log("Owner prompt error: " .. tostring(err))
            end)
        end)
    end
    local function while_open(action)
        return function() if Owner.is_open() then action() end end
    end

    register_owner_key("F10", function()
        if Owner.is_open() then Owner.close() else Owner.open() end
    end)
    register_owner_key("BACKSPACE", while_open(Owner.erase))
    register_owner_key("RETURN", while_open(function()
        if Owner.submit() then
            summon_voodoo()
        else
            Notify.show({ title = "Wrong password", text = "Press F10 to try again",
                tag = "LOCKED", color = "danger" })
        end
    end))
    for letter in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ"):gmatch(".") do
        register_owner_key(letter, while_open(function() Owner.type(letter:lower()) end))
    end
    for digit, name in ipairs({ "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN",
        "EIGHT", "NINE", "ZERO" }) do
        register_owner_key(name, while_open(function() Owner.type(tostring(digit % 10)) end))
    end
end

ExecuteInGameThread(function() pcall(Panel.remove_old) end)
LoopInGameThreadWithDelay(1000, function()
    if is_open then refresh() end
end)

-- Closes the panel soon after the player leaves the computer.
LoopInGameThreadWithDelay(150, function()
    if is_open and not may_be_open() then close_panel() end
end)

do
    local attempts, handle = 0, nil
    -- The chat may not be loaded yet, so keep trying for a while.
    handle = LoopInGameThreadWithDelay(2000, function()
        if not config.easter_egg then return end
        attempts = attempts + 1
        local connected = EasterEgg.connect(function()
            -- Keep the panel from covering the hack.
            if is_open then close_panel() end
        end)
        if connected or attempts >= 60 then
            CancelDelayedAction(handle)
            if not connected then Game.log("Easter egg: chat function not found.") end
        end
    end)
end

-- Returns the number of the wiki a browser shows, or nil for other pages.
local function wiki_in_browser(browser)
    for number, wiki in ipairs(run.wikis) do
        local address = wiki.url and wiki.url:match("//([^/]+)")
        if browser.name == wiki.name
            or (address and browser.url:find(address, 1, true)) then
            return number
        end
    end
    return nil
end

-- Follows the player to another wiki. Only a page change counts, so the list
-- stays the same while they visit sites from that wiki.
local function follow_wiki()
    update_run(true)
    if not run then return end
    local opened = nil
    for _, browser in ipairs(Game.read_browsers()) do
        local shown = browser.name .. "|" .. browser.url
        if last_shown[browser.id] ~= shown then
            last_shown[browser.id] = shown
            opened = wiki_in_browser(browser) or opened
            -- Never log the address: it includes whatever the player types.
            if browser.name ~= "" then Game.log("Browser shows: " .. browser.name) end
        end
    end
    if opened and opened ~= current_wiki then
        current_wiki = opened
        Game.log("Now on wiki " .. opened .. ": " .. run.wikis[opened].name)
        if is_open and page == "sites" then
            refresh(true)
            Panel.page_changed()
        end
    end
end

do
    local follow_failed = false
    LoopInGameThreadWithDelay(300, function()
        if follow_failed or not config.only_current_wiki then return end
        if not Game.is_at_computer() then return end
        local ok, err = pcall(follow_wiki)
        if not ok then
            follow_failed = true
            Game.log("Couldn't follow the current wiki: " .. tostring(err))
        end
    end)
end

-- Times the connection to a mounted computer, even while the panel is closed.
do
    local access_failed = false
    LoopInGameThreadWithDelay(500, function()
        if access_failed then return end
        local ok, err = pcall(Access.update)
        if not ok then
            access_failed = true
            Game.log("Couldn't time the connection: " .. tostring(err))
        end
    end)
end

-- The game loads some sounds only when it needs them, so this keeps checking.
do
    local volume_failed = false
    local function run(action)
        -- These sounds are only played during a run.
        if volume_failed or Game.is_in_main_menu() then return end
        local ok, err = pcall(action)
        if not ok then
            volume_failed = true
            Game.log("Couldn't change the volume: " .. tostring(err))
        end
    end
    LoopInGameThreadWithDelay(1000, function() run(Volume.apply) end)
    LoopInGameThreadWithDelay(100, function() run(Volume.apply_to_new) end)
end

-- Tells the player what the other players in the run just got.
do
    local rivals_failed = false
    LoopInGameThreadWithDelay(1000, function()
        if rivals_failed then return end
        local ok, events = pcall(Rivals.update)
        if not ok then
            rivals_failed = true
            Game.log("Couldn't follow the rivals: " .. tostring(events))
            return
        end
        for _, event in ipairs(events) do Notify.show(event) end
    end)
end

-- Brings in Voodoo, the mod's own contact.
LoopInGameThreadWithDelay(1000, function()
    if voodoo_failed then return end
    local ok, err = pcall(Voodoo.update)
    if not ok then
        voodoo_failed = true
        Game.log("Voodoo isn't available: " .. tostring(err))
    end
end)

-- Logs the network hubs when a run starts and whenever one changes.
-- This only reads them, to help find out why the internet is down.
local last_hubs = nil
local hub_log_failed = false
LoopInGameThreadWithDelay(1000, function()
    if hub_log_failed then return end
    local ok, hubs = pcall(Game.describe_network_hubs)
    if not ok then
        hub_log_failed = true
        Game.log("Couldn't read the network hubs: " .. tostring(hubs))
    elseif hubs ~= last_hubs then
        last_hubs = hubs
        local time_ok, time = pcall(Game.read_clock)
        Game.log("HUBS at " .. clock_text(time_ok and time or nil) .. " | "
            .. (hubs or "no run loaded"))
    end
end)

-- Builds the panel in the background once a run is loaded, so it's ready
-- before the player opens it.
local is_preparing = false
local prepare_failed = false
local panel_is_ready = false

LoopInGameThreadWithDelay(2000, function()
    if is_open or is_preparing or prepare_failed then return end
    if panel_is_ready and Panel.exists() then return end
    panel_is_ready = false
    is_preparing = Game.player_pawn_name() ~= "none" and Game.run_id() ~= nil
end)

local function prepare()
    local ok, result = pcall(Panel.prepare_step)
    if not ok then
        -- Opening the panel still builds whatever is missing.
        is_preparing = false
        prepare_failed = true
        Game.log("Couldn't prepare the panel early: " .. tostring(result))
    elseif result then
        is_preparing = false
        panel_is_ready = true
        pcall(update_run, true)
        Game.log("Panel ready.")
    end
end

-- Plays the intro once each time the game is started, when the menu appears.
-- It never plays during a run, even if the mod is reloaded there.
do
    local is_done = false
    local checks_in_menu = 0
    LoopInGameThreadWithDelay(250, function()
        if Intro.is_playing() and not Game.is_in_main_menu() then
            pcall(Intro.stop)
            return
        end
        if is_done or not config.show_intro then return end
        -- Being in a run means the menu was already seen this time.
        if Game.run_id() then
            is_done = true
            return
        end
        -- Wait until the menu has been up for a moment, so it isn't still loading.
        checks_in_menu = Game.is_in_main_menu() and checks_in_menu + 1 or 0
        if checks_in_menu < 5 then return end
        is_done = true
        local ok, err = pcall(Intro.play, VERSION)
        if ok then
            Game.log("Intro started.")
        else
            pcall(Intro.stop)
            Game.log("Couldn't play the intro: " .. tostring(err))
        end
    end)
end

local function animate_intro()
    if not Intro.is_playing() then return end
    local ok, err = pcall(Intro.animate)
    if not ok then
        pcall(Intro.stop)
        Game.log("Intro stopped: " .. tostring(err))
    end
end

local notify_failed = false
local function animate_notifications()
    if notify_failed then return end
    local ok, err = pcall(Notify.animate)
    if not ok then
        notify_failed = true
        pcall(Notify.clear)
        Game.log("Notifications turned off: " .. tostring(err))
    end
end

local animation_failed = false
local function on_frame()
    if is_preparing and not is_open then prepare() end
    animate_intro()
    animate_notifications()
    if animation_failed then return end
    local ok, err = pcall(Panel.animate)
    if not ok then
        animation_failed = true
        Panel.disable_animations()
        Game.log("Animations turned off: " .. tostring(err))
        -- Show or hide the panel fully, so it can't get stuck halfway.
        pcall(is_open and Panel.open or Panel.close)
    end
end

if EngineTickAvailable then
    LoopInGameThreadAfterFrames(1, on_frame)
else
    LoopInGameThreadWithDelay(16, on_frame)
end

Game.log("Version " .. VERSION .. " loaded. Press " .. config.toggle_key
    .. " for the panel, " .. config.menu_key .. " for settings.")
