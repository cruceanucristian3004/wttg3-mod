-- Drawing tools shared by the panel, the notifications and the intro. Everything
-- is drawn with the game's own UI system (UMG) and fonts.
--
-- Calls into the game are slow, so each UI piece is a "node" that remembers its
-- last values, and only changes are sent.
local config = require("config")
local Game = require("game")

local UI = {}

-- Widgets with this name prefix belong to the mod, so a reload can remove them.
UI.NAME_PREFIX = "WTTG3SiteTracker_"

UI.CLICK_THROUGH, UI.COLLAPSED = 3, 1

-- Horizontal: FILL, LEFT, CENTER, RIGHT. Vertical: FILL, TOP, CENTER, BOTTOM.
UI.FILL, UI.LEFT, UI.CENTER, UI.RIGHT = 0, 1, 2, 3
UI.TOP, UI.BOTTOM = 1, 3

local FONTS = {
    title = "/Game/Fonts/Orbitron-Bold_Font",
    heavy = "/Game/Fonts/Orbitron-Black_Font",
    digits = "/Game/Fonts/digital7_Font",
    body = "/Game/Fonts/ShareTechMono-Regular_Font",
}

-- In linear color, like the game uses, so they look brighter on screen.
local COLORS = {
    bright = { 0.80, 0.80, 0.82 },
    muted = { 0.42, 0.42, 0.46 },
    dim = { 0.20, 0.20, 0.23 },
    track = { 0.030, 0.030, 0.040 },
    ink = { 0.002, 0.002, 0.004 },
    info = { 0.06, 0.42, 0.95 },
    open = { 0.04, 0.80, 0.28 },
    soon = { 1.00, 0.38, 0.02 },
    closed = { 0.50, 0.05, 0.06 },
    danger = { 0.95, 0.04, 0.04 },
}

-- name is a color above, or "accent" for the color picked in the settings.
function UI.color(name, alpha)
    local c = name == "accent" and config.accent or COLORS[name]
    return { R = c[1], G = c[2], B = c[3], A = alpha or 1.0 }
end

-- Finds a game asset, loading it if needed. Returns nil if it's missing.
function UI.find_asset(path)
    local full_path = path .. "." .. path:match("([^/]+)$")
    local ok, asset = pcall(function()
        local found = StaticFindObject(full_path)
        for _, form in ipairs({ path, full_path }) do
            if found:IsValid() then break end
            LoadAsset(form)
            found = StaticFindObject(full_path)
        end
        return found
    end)
    if ok and asset:IsValid() then return asset end
    return nil
end

----------------------------------------------------------------------
-- Sound
----------------------------------------------------------------------

local volume_failed = false

-- Plays a sound at the volume picked in the settings, or at the given one.
-- volume is a percentage. A missing sound must never stop the mod from working.
function UI.play_sound(widget, path, volume)
    volume = volume or config.tracker_volume
    if not path or path == "" or volume <= 0 then return end
    local sound = UI.find_asset(path)
    if not sound then
        Game.log("Sound not found: " .. path)
        return
    end
    if not volume_failed then
        local ok, err = pcall(function()
            local statics = StaticFindObject("/Script/Engine.Default__GameplayStatics")
            -- After the volume: pitch, start time, concurrency, owner, is it a UI sound
            statics:PlaySound2D(Game.local_controller(), sound, volume / 100, 1, 0, nil, nil, true)
        end)
        if ok then return end
        volume_failed = true
        Game.log("Couldn't set the tracker's volume: " .. tostring(err))
    end
    local ok, err = pcall(function() widget:PlaySound(sound) end)
    if not ok then Game.log("Couldn't play the sound: " .. tostring(err)) end
end

----------------------------------------------------------------------
-- Creating
----------------------------------------------------------------------

local classes, fonts = {}, {}

local function create(class_name, outer)
    local class = classes[class_name]
    if not class or not class:IsValid() then
        class = StaticFindObject("/Script/UMG." .. class_name)
        classes[class_name] = class
    end
    local object = StaticConstructObject(class, outer)
    if not object:IsValid() then error("couldn't create " .. class_name) end
    return object
end

local function find_font(name)
    if not fonts[name] or not fonts[name]:IsValid() then
        fonts[name] = UI.find_asset(FONTS[name])
    end
    return fonts[name]
end

-- Creates an empty screen. Returns the widget, its tree and its canvas.
function UI.create_screen(label)
    local game_instance = FindFirstOf("GameInstance")
    if not game_instance:IsValid() then error("no game instance") end
    -- The name must be unique: reusing one would replace a live widget.
    local name = UI.NAME_PREFIX .. label .. "_" .. os.time() .. "_" .. math.random(100000)
    local widget = StaticConstructObject(
        StaticFindObject("/Script/UMG.UserWidget"), game_instance, FName(name))
    if not widget:IsValid() then error("couldn't create " .. label) end

    local tree = create("WidgetTree", widget)
    widget.WidgetTree = tree
    local canvas = create("CanvasPanel", tree)
    tree.RootWidget = canvas
    return widget, tree, canvas
end

-- Containers. Fill them with UI.add.
function UI.column(tree)
    return { object = create("VerticalBox", tree), add = "AddChildToVerticalBox" }
end

function UI.row(tree)
    return { object = create("HorizontalBox", tree), add = "AddChildToHorizontalBox" }
end

function UI.layers(tree)
    return { object = create("Overlay", tree), add = "AddChildToOverlay" }
end

-- place = { left, top, right, bottom, h, v, fill }, all optional.
-- h and v are alignments, and fill makes it take the space that's left.
function UI.add(container, child, place)
    place = place or {}
    local object = container.object
    local slot = object[container.add](object, child.object)
    slot:SetPadding({
        Left = place.left or 0, Top = place.top or 0,
        Right = place.right or 0, Bottom = place.bottom or 0,
    })
    if place.fill then slot:SetSize({ Value = 1.0, SizeRule = 1 }) end
    if place.h then slot:SetHorizontalAlignment(place.h) end
    if place.v then slot:SetVerticalAlignment(place.v) end
    return child
end

function UI.text(tree, font_name, size, color_name, value)
    local node = { object = create("TextBlock", tree) }
    local font = find_font(font_name)
    if font then node.object.Font.FontObject = font end
    node.object.Font.Size = math.max(size, 7)
    if value then UI.set_text(node, value, color_name) end
    return node
end

-- A colored box. padding is { left, top, right, bottom }.
function UI.box(tree, color_name, alpha, child, padding)
    local node = { object = create("Border", tree) }
    padding = padding or { 0, 0, 0, 0 }
    node.object:SetPadding({
        Left = padding[1], Top = padding[2], Right = padding[3], Bottom = padding[4],
    })
    UI.paint(node, color_name, alpha)
    if child then node.object:SetContent(child.object) end
    return node
end

-- Gives something a fixed size. width or height can be nil.
function UI.sized(tree, width, height, child)
    local node = { object = create("SizeBox", tree) }
    if width then UI.set_width(node, width) end
    if height then node.object:SetHeightOverride(height) end
    if child then node.object:SetContent(child.object) end
    return node
end

-- Big digits with the unlit segments faintly visible behind them, like a real
-- LED display. Change it with UI.set_led.
function UI.led(tree, size)
    local led = UI.layers(tree)
    led.unlit = UI.add(led, UI.text(tree, "digits", size))
    led.lit = UI.add(led, UI.text(tree, "digits", size))
    return led
end

-- A text in a small frame that looks like a key on a keyboard.
function UI.key_cap(tree, size)
    local text = UI.text(tree, "body", size)
    local face = UI.box(tree, "ink", 1, text, { 5, 0, 5, 1 })
    return text, UI.box(tree, "muted", 0.8, face, { 1, 1, 1, 2 })
end

-- Puts content on a dark background with bright corners.
function UI.framed(tree, content, padding, opacity)
    local layers = UI.layers(tree)
    local background = UI.box(tree, "ink", opacity, content, padding)
    UI.add(layers, UI.box(tree, "accent", 0.30, background, { 1, 1, 1, 1 }),
        { h = UI.FILL, v = UI.FILL })
    for _, h in ipairs({ UI.LEFT, UI.RIGHT }) do
        for _, v in ipairs({ UI.TOP, UI.BOTTOM }) do
            UI.add(layers, UI.sized(tree, 18, 2, UI.box(tree, "accent")), { h = h, v = v })
            UI.add(layers, UI.sized(tree, 2, 18, UI.box(tree, "accent")), { h = h, v = v })
        end
    end
    return layers
end

----------------------------------------------------------------------
-- Changing
----------------------------------------------------------------------

function UI.show(node, visible)
    if node.visible == visible then return end
    node.visible = visible
    node.object:SetVisibility(visible and UI.CLICK_THROUGH or UI.COLLAPSED)
end

function UI.set_opacity(node, opacity)
    if node.opacity == opacity then return end
    node.opacity = opacity
    node.object:SetRenderOpacity(opacity)
end

function UI.set_width(node, width)
    if node.width == width then return end
    node.width = width
    node.object:SetWidthOverride(width)
end

-- Changes a box's color.
function UI.paint(node, color_name, alpha)
    alpha = alpha or 1
    if node.color == color_name and node.alpha == alpha then return end
    node.color, node.alpha = color_name, alpha
    node.object:SetBrushColor(UI.color(color_name, alpha))
end

function UI.set_text(node, value, color_name)
    if node.value ~= value then
        node.value = value
        node.object:SetText(FText(value))
    end
    if color_name and node.color ~= color_name then
        node.color = color_name
        node.object:SetColorAndOpacity({
            SpecifiedColor = UI.color(color_name), ColorUseRule = 0,
        })
    end
end

function UI.set_led(led, value, color_name)
    local all_segments = value:gsub("%d", "8")
    UI.set_text(led.unlit, all_segments, "track")
    UI.set_text(led.lit, value, color_name)
end

-- Shows the text, or hides the node if there's nothing to show.
function UI.set_optional_text(node, value, color_name)
    local has_text = value ~= nil and value ~= ""
    if has_text then UI.set_text(node, value, color_name) end
    UI.show(node, has_text)
end

----------------------------------------------------------------------
-- Text that decodes itself
----------------------------------------------------------------------

local DECODE_CHARACTERS = "01#$%&/<>*+=?"

-- The first part of the text, followed by random characters for the rest.
-- amount goes from 0 to 1.
function UI.decode(text, amount)
    local done = math.floor(#text * math.max(0, math.min(amount, 1)) + 0.5)
    local letters = { text:sub(1, done) }
    for index = done + 1, #text do
        local letter = text:sub(index, index)
        if letter ~= " " then
            local pick = math.random(#DECODE_CHARACTERS)
            letter = DECODE_CHARACTERS:sub(pick, pick)
        end
        letters[#letters + 1] = letter
    end
    return table.concat(letters)
end

return UI
