-- A short animated intro for the main menu. It never blocks the menu: clicks
-- pass through it, and it removes itself when it's done.
local config = require("config")
local Game = require("game")
local Panel = require("panel")

local Intro = {}

local TITLE = "WTTG3 SITE TRACKER"
local TITLE_FONT = "/Game/Fonts/Orbitron-Bold_Font"
local BODY_FONT = "/Game/Fonts/ShareTechMono-Regular_Font"
local DECODE_CHARACTERS = "01#$%&/<>*+=?"
local BAND_HEIGHT = 190
local CLICK_THROUGH = 3
local ALIGN_CENTER = 2

-- When each part starts and ends, in seconds.
local LINE_OPENS = { 0.0, 0.45 }
local BAND_OPENS = { 0.40, 0.75 }
local TITLE_DECODES = { 0.70, 1.80 }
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

local function color(values, alpha)
    return { R = values[1], G = values[2], B = values[3], A = alpha }
end

local function add_text(tree, list, value, size, font_path, values)
    local text = Panel.create("TextBlock", tree)
    local font = Panel.find_asset(font_path)
    if font then text.Font.FontObject = font end
    text.Font.Size = size
    text:SetText(FText(value))
    text:SetColorAndOpacity({ SpecifiedColor = color(values, 1), ColorUseRule = 0 })
    local slot = list:AddChildToVerticalBox(text)
    slot:SetHorizontalAlignment(ALIGN_CENTER)
    slot:SetPadding({ Left = 0, Top = 5, Right = 0, Bottom = 5 })
    return text
end

local function build(version)
    local game_instance = FindFirstOf("GameInstance")
    if not game_instance:IsValid() then error("no game instance") end

    -- The name starts like the panel's, so reloading the mod removes both.
    local name = Panel.NAME_PREFIX .. "Intro_" .. os.time() .. "_" .. math.random(100000)
    widget = StaticConstructObject(
        StaticFindObject("/Script/UMG.UserWidget"), game_instance, FName(name))
    if not widget:IsValid() then error("couldn't create the intro") end

    local tree = Panel.create("WidgetTree", widget)
    widget.WidgetTree = tree
    local canvas = Panel.create("CanvasPanel", tree)
    tree.RootWidget = canvas

    -- The accent color shows above and below the dark band as two lines.
    parts = {}
    parts.band = Panel.create("Border", tree)
    parts.band:SetBrushColor(color(config.accent, 0.95))
    parts.band:SetPadding({ Left = 0, Top = 2, Right = 0, Bottom = 2 })
    local slot = canvas:AddChildToCanvas(parts.band)
    slot:SetAnchors({ Minimum = { X = 0, Y = 0.5 }, Maximum = { X = 1, Y = 0.5 } })
    slot:SetAlignment({ X = 0, Y = 0.5 })
    slot:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = BAND_HEIGHT })

    local background = Panel.create("Border", tree)
    background:SetBrushColor({ R = 0.003, G = 0.003, B = 0.006, A = 0.97 })
    background:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 })
    background:SetHorizontalAlignment(ALIGN_CENTER)
    background:SetVerticalAlignment(ALIGN_CENTER)
    parts.band:SetContent(background)

    local list = Panel.create("VerticalBox", tree)
    background:SetContent(list)
    parts.title = add_text(tree, list, " ", 44, TITLE_FONT, config.accent)
    parts.version = add_text(tree, list, "VERSION " .. version, 16, BODY_FONT,
        { 0.80, 0.80, 0.82 })
    parts.keys = add_text(tree, list,
        config.toggle_key .. "  open the tracker      " .. config.menu_key .. "  settings",
        14, BODY_FONT, { 0.40, 0.40, 0.43 })

    parts.band:SetRenderScale({ X = 0, Y = 0.02 })
    parts.version:SetRenderOpacity(0)
    parts.keys:SetRenderOpacity(0)
    widget:SetVisibility(CLICK_THROUGH)
    widget:AddToViewport(1100)
end

-- The letters that are done, followed by random characters for the rest.
local function decoded_title(amount)
    local done = math.floor(#TITLE * amount + 0.5)
    local letters = { TITLE:sub(1, done) }
    for index = done + 1, #TITLE do
        local letter = TITLE:sub(index, index)
        if letter ~= " " then
            local pick = math.random(#DECODE_CHARACTERS)
            letter = DECODE_CHARACTERS:sub(pick, pick)
        end
        letters[#letters + 1] = letter
    end
    return table.concat(letters)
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

    local sound = config.intro_sound ~= "" and Panel.find_asset(config.intro_sound)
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
    parts.band:SetRenderScale({ X = progress(elapsed, LINE_OPENS), Y = height })
    parts.band:SetRenderOpacity(1 - closing)

    local step = math.floor(elapsed / DECODE_STEP)
    if step ~= last_decode_step and elapsed <= TITLE_DECODES[2] + DECODE_STEP * 2 then
        last_decode_step = step
        local t = (elapsed - TITLE_DECODES[1]) / (TITLE_DECODES[2] - TITLE_DECODES[1])
        parts.title:SetText(FText(decoded_title(math.max(0, math.min(t, 1)))))
    end

    local details = progress(elapsed, DETAILS_FADE_IN)
    parts.version:SetRenderOpacity(details)
    parts.keys:SetRenderOpacity(details)
end

return Intro
