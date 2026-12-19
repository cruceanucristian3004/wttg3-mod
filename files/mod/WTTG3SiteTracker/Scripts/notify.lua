-- Short messages in the top right corner. They never block the game: clicks pass
-- through them, and each one fades out by itself.
local config = require("config")
local Panel = require("panel")

local Notify = {}

local TITLE_FONT = "/Game/Fonts/Orbitron-Bold_Font"
local BODY_FONT = "/Game/Fonts/ShareTechMono-Regular_Font"
local MARGIN = 24
local CLICK_THROUGH, COLLAPSED = 3, 1
local ALIGN_RIGHT = 3

-- Seconds
local FADE_IN, STAY, FADE_OUT = 0.25, 7.0, 0.5

local MAX_SHOWN = 4
local MAX_WAITING = 20

local COLORS = {
    open = { 0.04, 0.80, 0.28 },
    soon = { 1.00, 0.38, 0.02 },
    info = { 0.06, 0.42, 0.95 },
    danger = { 0.90, 0.03, 0.03 },
}

local widget = nil
local cards = {} -- Each is { frame, title, text, shown_at }.
local waiting = {}

local function color(values, alpha)
    return { R = values[1], G = values[2], B = values[3], A = alpha or 1 }
end

local function add_text(tree, list, size, font_path, values)
    local text = Panel.create("TextBlock", tree)
    local font = Panel.find_asset(font_path)
    if font then text.Font.FontObject = font end
    text.Font.Size = size
    text:SetColorAndOpacity({ SpecifiedColor = color(values), ColorUseRule = 0 })
    list:AddChildToVerticalBox(text)
    return text
end

-- A dark box with a colored line on its left side.
local function add_card(tree, list)
    local card = { frame = Panel.create("Border", tree) }
    card.frame:SetPadding({ Left = 4, Top = 0, Right = 0, Bottom = 0 })
    local slot = list:AddChildToVerticalBox(card.frame)
    slot:SetHorizontalAlignment(ALIGN_RIGHT)
    slot:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 8 })

    local background = Panel.create("Border", tree)
    background:SetBrushColor({ R = 0.004, G = 0.004, B = 0.007, A = 0.95 })
    background:SetPadding({ Left = 14, Top = 8, Right = 16, Bottom = 10 })
    card.frame:SetContent(background)

    local lines = Panel.create("VerticalBox", tree)
    background:SetContent(lines)
    card.title = add_text(tree, lines, config.font_size + 1, TITLE_FONT, { 0.80, 0.80, 0.82 })
    card.text = add_text(tree, lines, config.font_size, BODY_FONT, { 0.60, 0.60, 0.63 })
    card.frame:SetVisibility(COLLAPSED)
    return card
end

local function build()
    local game_instance = FindFirstOf("GameInstance")
    if not game_instance:IsValid() then error("no game instance") end

    -- The name starts like the panel's, so reloading the mod removes both.
    local name = Panel.NAME_PREFIX .. "Notify_" .. os.time() .. "_" .. math.random(100000)
    widget = StaticConstructObject(
        StaticFindObject("/Script/UMG.UserWidget"), game_instance, FName(name))
    if not widget:IsValid() then error("couldn't create the notifications") end

    local tree = Panel.create("WidgetTree", widget)
    widget.WidgetTree = tree
    local canvas = Panel.create("CanvasPanel", tree)
    tree.RootWidget = canvas

    local list = Panel.create("VerticalBox", tree)
    local slot = canvas:AddChildToCanvas(list)
    slot:SetAnchors({ Minimum = { X = 1, Y = 0 }, Maximum = { X = 1, Y = 0 } })
    slot:SetAlignment({ X = 1, Y = 0 })
    slot:SetPosition({ X = -MARGIN, Y = MARGIN })
    slot:SetAutoSize(true)

    cards = {}
    for index = 1, MAX_SHOWN do cards[index] = add_card(tree, list) end
    widget:SetVisibility(CLICK_THROUGH)
    widget:AddToViewport(1050)
end

local function exists()
    return widget ~= nil and widget:IsValid() and widget:IsInViewport()
end

local function play_sound()
    if config.notify_sound == "" then return end
    local sound = Panel.find_asset(config.notify_sound)
    if sound then widget:PlaySound(sound) end
end

-- Shows a message, or keeps it until there's room.
-- message = { title, text, color }, with color as a name from COLORS.
function Notify.show(message)
    if #waiting < MAX_WAITING then waiting[#waiting + 1] = message end
end

-- Forgets every message, for when a run ends.
function Notify.clear()
    waiting = {}
    cards = {}
    if widget and widget:IsValid() then widget:RemoveFromParent() end
    widget = nil
end

local function present(card, message)
    card.frame:SetBrushColor(color(COLORS[message.color], 0.95))
    card.title:SetText(FText(message.title))
    card.text:SetText(FText(message.text))
    card.frame:SetRenderOpacity(0)
    card.frame:SetVisibility(CLICK_THROUGH)
    card.shown_at = os.clock()
end

local function animate(card)
    local age = os.clock() - card.shown_at
    local fading = age - FADE_IN - STAY
    if fading >= FADE_OUT then
        card.frame:SetVisibility(COLLAPSED)
        card.shown_at = nil
        card.is_steady = nil
    elseif fading > 0 then
        card.frame:SetRenderOpacity(1 - fading / FADE_OUT)
    elseif age < FADE_IN then
        card.frame:SetRenderOpacity(age / FADE_IN)
    elseif not card.is_steady then
        card.is_steady = true
        card.frame:SetRenderOpacity(1)
    end
end

-- Called every frame on the game thread.
function Notify.animate()
    if #waiting > 0 and not exists() then build() end
    if not widget then return end
    if not exists() then
        -- The game removes the messages itself when another map loads.
        widget, cards = nil, {}
        return
    end

    local has_new = false
    for _, card in ipairs(cards) do
        if card.shown_at then
            animate(card)
        elseif #waiting > 0 then
            present(card, table.remove(waiting, 1))
            has_new = true
        end
    end
    if has_new then play_sound() end
end

return Notify
