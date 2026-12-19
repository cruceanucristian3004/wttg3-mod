-- Short messages in the top right corner. They never block the game: clicks pass
-- through them, and each one fades out by itself.
local config = require("config")
local UI = require("ui")

local Notify = {}

local MARGIN = 24
local WIDTH = 310

-- Seconds
local FADE_IN, STAY, FADE_OUT = 0.25, 7.0, 0.5

local MAX_SHOWN = 4
local MAX_WAITING = 20

local widget = nil
local cards = {} -- Each also has a shown_at while it's on screen.
local waiting = {}

-- A colored tag and the rival's name, the message, and a bar that runs out.
local function add_card(tree, list)
    local size = config.font_size
    local card = {
        stripe = UI.box(tree, "open"),
        tag_text = UI.text(tree, "title", size - 4),
        title = UI.text(tree, "title", size + 1),
        text = UI.text(tree, "body", size),
        life = UI.box(tree, "open", 0.8),
    }
    card.tag = UI.box(tree, "open", 1, card.tag_text, { 6, 1, 6, 2 })
    card.life.object:SetRenderTransformPivot({ X = 0, Y = 0 })

    local heading = UI.row(tree)
    UI.add(heading, card.title, { fill = true, v = UI.CENTER })
    UI.add(heading, card.tag, { left = 10, v = UI.CENTER })
    local lines = UI.column(tree)
    UI.add(lines, heading)
    UI.add(lines, card.text, { top = 4 })
    local line = UI.row(tree)
    UI.add(line, UI.sized(tree, 4, nil, card.stripe), { v = UI.FILL })
    UI.add(line, lines, { left = 12, top = 9, right = 12, bottom = 10, fill = true })
    local column = UI.column(tree)
    UI.add(column, line)
    UI.add(column, UI.sized(tree, nil, 2, card.life))

    card.box = UI.box(tree, "ink", 0.95, UI.sized(tree, WIDTH, nil, column))
    UI.show(card.box, false)
    UI.add(list, card.box, { bottom = 8, h = UI.RIGHT })
    return card
end

local function build()
    local tree, canvas
    widget, tree, canvas = UI.create_screen("Notify")
    local list = UI.column(tree)
    local slot = canvas:AddChildToCanvas(list.object)
    slot:SetAnchors({ Minimum = { X = 1, Y = 0 }, Maximum = { X = 1, Y = 0 } })
    slot:SetAlignment({ X = 1, Y = 0 })
    slot:SetPosition({ X = -MARGIN, Y = MARGIN })
    slot:SetAutoSize(true)

    cards = {}
    for index = 1, MAX_SHOWN do cards[index] = add_card(tree, list) end
    widget:SetVisibility(UI.CLICK_THROUGH)
    widget:AddToViewport(1050)
end

local function exists()
    return widget ~= nil and widget:IsValid() and widget:IsInViewport()
end

local function play_sound()
    if config.notify_sound == "" then return end
    local sound = UI.find_asset(config.notify_sound)
    if sound then widget:PlaySound(sound) end
end

-- Shows a message, or keeps it until there's room.
-- message = { title, text, tag, color }, with color as a name from ui.lua.
function Notify.show(message)
    if #waiting < MAX_WAITING then waiting[#waiting + 1] = message end
end

-- Forgets every message, for when the look changes.
function Notify.clear()
    waiting = {}
    cards = {}
    if widget and widget:IsValid() then widget:RemoveFromParent() end
    widget = nil
end

local function present(card, message)
    UI.paint(card.stripe, message.color)
    UI.paint(card.tag, message.color)
    UI.paint(card.life, message.color, 0.8)
    UI.set_text(card.tag_text, message.tag, "ink")
    UI.set_text(card.title, message.title, "bright")
    UI.set_text(card.text, message.text, "muted")
    UI.set_opacity(card.box, 0)
    UI.show(card.box, true)
    card.shown_at = os.clock()
end

-- amount: 0 is hidden to the right, 1 is fully shown.
local function place(card, amount)
    if card.opacity_shown == amount then return end
    card.opacity_shown = amount
    UI.set_opacity(card.box, amount)
    card.box.object:SetRenderTranslation({ X = (1 - amount) * 40, Y = 0 })
end

local function animate(card)
    local age = os.clock() - card.shown_at
    local fading = age - FADE_IN - STAY
    if fading >= FADE_OUT then
        UI.show(card.box, false)
        card.shown_at = nil
        card.opacity_shown = nil
        return
    end
    local left = math.max(0, math.min(1 - (age - FADE_IN) / STAY, 1))
    card.life.object:SetRenderScale({ X = left, Y = 1 })
    if fading > 0 then
        place(card, 1 - fading / FADE_OUT)
    else
        place(card, 1 - (1 - math.min(age / FADE_IN, 1)) ^ 3)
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
