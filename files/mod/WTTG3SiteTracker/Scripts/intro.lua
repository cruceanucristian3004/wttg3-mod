-- A short animated intro for the main menu. It never blocks the menu: clicks
-- pass through it, and it removes itself when it's done.
local config = require("config")
local UI = require("ui")

local Intro = {}

local TITLE = "WTTG3 SITE TRACKER"
local BAND_HEIGHT = 200
local RULE_WIDTH = 780

-- When each part starts and ends, in seconds.
local LINE_OPENS = { 0.0, 0.45 }
local BAND_OPENS = { 0.40, 0.75 }
local TITLE_DECODES = { 0.70, 1.80 }
local RULE_OPENS = { 1.30, 1.90 }
local DETAILS_FADE_IN = { 1.80, 2.30 }
local BAND_CLOSES = { 4.80, 5.20 }
local DECODE_STEP = 0.045

local widget = nil
local parts = {}
local started_at = 0
local last_decode_step = -1

-- How far a part is, from 0 to 1, with a smooth finish.
local function progress(elapsed, range)
    local t = (elapsed - range[1]) / (range[2] - range[1])
    t = math.max(0, math.min(t, 1))
    return 1 - (1 - t) ^ 3
end

-- A key cap with what the key does.
local function add_key(tree, row, key, label)
    local text, cap = UI.key_cap(tree, 12)
    UI.set_text(text, key, "bright")
    UI.add(row, cap, { left = 16, v = UI.CENTER })
    UI.add(row, UI.text(tree, "body", 12, "muted", label), { left = 8, right = 16, v = UI.CENTER })
end

local function build(version)
    local tree, canvas
    widget, tree, canvas = UI.create_screen("Intro")
    parts = {}
    parts.title = UI.text(tree, "heavy", 44, "accent", " ")
    parts.rule = UI.box(tree, "accent")
    parts.version = UI.text(tree, "body", 15, "bright", "VERSION " .. version)
    parts.keys = UI.row(tree)
    add_key(tree, parts.keys, config.toggle_key, "open the tracker")
    add_key(tree, parts.keys, config.menu_key, "settings")

    local list = UI.column(tree)
    UI.add(list, parts.title, { h = UI.CENTER })
    UI.add(list, UI.sized(tree, RULE_WIDTH, 2, parts.rule), { top = 8, h = UI.CENTER })
    UI.add(list, parts.version, { top = 12, h = UI.CENTER })
    UI.add(list, parts.keys, { top = 12, h = UI.CENTER })

    -- The accent color shows above and below the dark band as two lines.
    local background = UI.box(tree, "ink", 0.97, list)
    background.object:SetHorizontalAlignment(UI.CENTER)
    background.object:SetVerticalAlignment(UI.CENTER)
    parts.band = UI.box(tree, "accent", 0.95, background, { 0, 2, 0, 2 })
    local slot = canvas:AddChildToCanvas(parts.band.object)
    slot:SetAnchors({ Minimum = { X = 0, Y = 0.5 }, Maximum = { X = 1, Y = 0.5 } })
    slot:SetAlignment({ X = 0, Y = 0.5 })
    slot:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = BAND_HEIGHT })

    parts.band.object:SetRenderScale({ X = 0, Y = 0.02 })
    parts.rule.object:SetRenderScale({ X = 0, Y = 1 })
    UI.set_opacity(parts.version, 0)
    UI.set_opacity(parts.keys, 0)
    widget:SetVisibility(UI.CLICK_THROUGH)
    widget:AddToViewport(1100)
end

function Intro.is_playing()
    return widget ~= nil
end

function Intro.stop()
    if widget and widget:IsValid() then widget:RemoveFromParent() end
    widget = nil
    parts = {}
end

function Intro.play(version)
    Intro.stop()
    build(version)
    started_at = os.clock()
    last_decode_step = -1

    local sound = config.intro_sound ~= "" and UI.find_asset(config.intro_sound)
    if sound then widget:PlaySound(sound) end
end

-- Called every frame on the game thread while the intro plays.
function Intro.animate()
    if not widget then return end
    -- The game removes the intro itself when the player leaves the menu.
    if not widget:IsValid() or not widget:IsInViewport() then
        Intro.stop()
        return
    end

    local elapsed = os.clock() - started_at
    if elapsed >= BAND_CLOSES[2] then
        Intro.stop()
        return
    end

    local closing = progress(elapsed, BAND_CLOSES)
    local height = math.max(progress(elapsed, BAND_OPENS) * (1 - closing), 0.02)
    parts.band.object:SetRenderScale({ X = progress(elapsed, LINE_OPENS), Y = height })
    UI.set_opacity(parts.band, 1 - closing)
    parts.rule.object:SetRenderScale({ X = progress(elapsed, RULE_OPENS), Y = 1 })

    local step = math.floor(elapsed / DECODE_STEP)
    if step ~= last_decode_step and elapsed <= TITLE_DECODES[2] + DECODE_STEP * 2 then
        last_decode_step = step
        local t = (elapsed - TITLE_DECODES[1]) / (TITLE_DECODES[2] - TITLE_DECODES[1])
        UI.set_text(parts.title, UI.decode(TITLE, t))
    end

    local details = progress(elapsed, DETAILS_FADE_IN)
    UI.set_opacity(parts.version, details)
    UI.set_opacity(parts.keys, details)
end

return Intro
