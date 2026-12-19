-- Draws and animates the panel with the game's own UI system (UMG).
--
-- Calls into the game are slow, so this file avoids them where it can:
-- the panel is built ahead of time in small steps, and each UI piece is kept
-- as a "node" that remembers its last values, so only changes are sent.
local config = require("config")
local Game = require("game")

local Panel = {}

local NAME_PREFIX = "WTTG3SiteTracker_"
-- The sites use two sections, the VirtMesh tiers three and the settings four.
local SECTION_ROWS = { 25, 25, 15, 15 }
local NOTE_COUNT = 5
local CLICK_THROUGH, COLLAPSED = 3, 1
local ALIGN_LEFT, ALIGN_CENTER = 1, 2
local PADDING = 16

local FONTS = {
    title = "/Game/Fonts/Orbitron-Bold_Font",
    clock = "/Game/Fonts/digital7_Font",
    body = "/Game/Fonts/ShareTechMono-Regular_Font",
}

-- Seconds
local OPEN_TIME, CLOSE_TIME = 0.22, 0.14
local ROW_FADE_TIME, ROW_DELAY = 0.15, 0.012

local COLORS = {
    bright = { 0.80, 0.80, 0.82 },
    muted = { 0.45, 0.45, 0.48 },
    dim = { 0.22, 0.22, 0.25 },
    info = { 0.06, 0.42, 0.95 },
    open = { 0.04, 0.80, 0.28 },
    soon = { 1.00, 0.38, 0.02 },
    closed = { 0.42, 0.06, 0.06 },
}

local widget = nil
local tree = nil
local ui = {}
local fonts = {}
local phase = "hidden" -- hidden, opening, open or closing
local phase_start = 0
local fit_failed = false
local animations_failed = false
local skip_next_animation = false

----------------------------------------------------------------------
-- Nodes: UI pieces that remember their last values
----------------------------------------------------------------------

local classes = {}

local function to_color(name, alpha)
    local c = name == "accent" and config.accent or COLORS[name]
    return { R = c[1], G = c[2], B = c[3], A = alpha or 1.0 }
end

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

local function create_node(class_name)
    return { object = create(class_name, tree) }
end

local function show(node, visible)
    if node.visible == visible then return end
    node.visible = visible
    node.object:SetVisibility(visible and CLICK_THROUGH or COLLAPSED)
end

local function set_opacity(node, opacity)
    if node.opacity == opacity then return end
    node.opacity = opacity
    node.object:SetRenderOpacity(opacity)
end

local function set_text(node, value, color_name)
    if node.value ~= value then
        node.value = value
        node.object:SetText(FText(value))
    end
    if node.color ~= color_name then
        node.color = color_name
        node.object:SetColorAndOpacity({
            SpecifiedColor = to_color(color_name), ColorUseRule = 0,
        })
    end
end

-- Shows the text, or hides the node if there's nothing to show.
local function set_optional_text(node, value, color_name)
    local has_text = value ~= nil and value ~= ""
    if has_text then set_text(node, value, color_name) end
    show(node, has_text)
end

----------------------------------------------------------------------
-- Building
----------------------------------------------------------------------

-- Finds a game asset, loading it if needed. Returns nil if it's missing.
local function find_asset(path)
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

local function create_text(size, font)
    local node = create_node("TextBlock")
    if font then node.object.Font.FontObject = font end
    node.object.Font.Size = size
    return node
end

local function create_box(color_name, alpha)
    local box = create("Border", tree)
    box:SetBrushColor(to_color(color_name, alpha))
    box:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 })
    return box
end

local function add_to_list(list, child, top, bottom)
    local slot = list:AddChildToVerticalBox(child)
    slot:SetPadding({ Left = 0, Top = top or 0, Right = 0, Bottom = bottom or 0 })
    return slot
end

-- Adds a left text that fills the line, and a right text.
local function create_split_line(left, right)
    local line = create("HorizontalBox", tree)
    local left_slot = line:AddChildToHorizontalBox(left.object)
    left_slot:SetSize({ Value = 1.0, SizeRule = 1 })
    left_slot:SetVerticalAlignment(ALIGN_CENTER)
    line:AddChildToHorizontalBox(right.object):SetVerticalAlignment(ALIGN_CENTER)
    return line
end

local function create_divider(list)
    local height = create("SizeBox", tree)
    height:SetHeightOverride(1)
    height:SetContent(create_box("accent", 0.55))
    add_to_list(list, height, 8, 2)
end

-- One site: name and time, with a bar showing how much of its window is left.
local function add_row(section)
    local row = {
        box = create_node("VerticalBox"),
        left = create_text(config.font_size, fonts.body),
        right = create_text(config.font_size, fonts.body),
        bar = create_box("open", 0.9),
        bar_size = create_node("SizeBox"),
    }
    add_to_list(row.box.object, create_split_line(row.left, row.right))
    row.bar_size.object:SetHeightOverride(2)
    row.bar_size.object:SetContent(row.bar)
    add_to_list(row.box.object, row.bar_size.object, 1):SetHorizontalAlignment(ALIGN_LEFT)

    show(row.box, false)
    add_to_list(section.list, row.box.object, 1, 1)
    section.rows[#section.rows + 1] = row
end

local function create_section(list)
    local section = {
        rows = {},
        heading = create_text(config.font_size, fonts.title),
        list = create("VerticalBox", tree),
    }
    add_to_list(list, section.heading.object, 8, 3)
    add_to_list(list, section.list)
    return section
end

local function create_note(list)
    local note = create_text(math.max(config.font_size - 2, 8), fonts.body)
    note.object:SetAutoWrapText(true)
    add_to_list(list, note.object, 7)
    return note
end

-- Builds everything except the site rows, which are added later.
local function build_frame()
    local game_instance = FindFirstOf("GameInstance")
    if not game_instance:IsValid() then error("no game instance") end
    for name, path in pairs(FONTS) do fonts[name] = find_asset(path) end

    -- The name must be unique: reusing one would replace a live widget.
    local name = NAME_PREFIX .. os.time() .. "_" .. math.random(100000)
    widget = StaticConstructObject(
        StaticFindObject("/Script/UMG.UserWidget"), game_instance, FName(name))
    if not widget:IsValid() then error("couldn't create the panel") end

    tree = create("WidgetTree", widget)
    widget.WidgetTree = tree
    local canvas = create("CanvasPanel", tree)
    tree.RootWidget = canvas

    -- The accent box shows around the dark background as a border.
    ui = {}
    ui.frame = { object = create_box("accent", 0.9) }
    ui.frame.object:SetPadding({ Left = 3, Top = 1, Right = 1, Bottom = 1 })
    ui.frame.object:SetRenderTransformPivot({ X = 0, Y = 0 })
    local slot = canvas:AddChildToCanvas(ui.frame.object)
    slot:SetPosition({ X = config.x, Y = config.y })
    ui.slot = slot
    slot:SetAutoSize(true)

    local background = create("Border", tree)
    background:SetBrushColor({ R = 0.004, G = 0.004, B = 0.007, A = config.opacity / 100 })
    background:SetPadding({ Left = PADDING, Top = 10, Right = PADDING, Bottom = 14 })
    ui.frame.object:SetContent(background)

    local size_box = create("SizeBox", tree)
    size_box:SetWidthOverride(config.width)
    background:SetContent(size_box)
    local list = create("VerticalBox", tree)
    size_box:SetContent(list)

    ui.title = create_text(config.font_size + 6, fonts.title)
    ui.clock = create_text(config.font_size + 16, fonts.clock)
    add_to_list(list, create_split_line(ui.title, ui.clock))
    ui.subtitle = create_text(math.max(config.font_size - 2, 8), fonts.body)
    add_to_list(list, ui.subtitle.object)
    ui.alert = create_text(config.font_size, fonts.body)
    add_to_list(list, ui.alert.object, 4)
    create_divider(list)

    ui.sections = {}
    for index = 1, #SECTION_ROWS do ui.sections[index] = create_section(list) end
    ui.notes = {}
    for index = 1, NOTE_COUNT do ui.notes[index] = create_note(list) end

    widget:AddToViewport(1000)
    widget:SetVisibility(COLLAPSED)
    phase = "hidden"
end

local function exists()
    return widget ~= nil and widget:IsValid() and widget:IsInViewport()
end

-- Does one small piece of the building work, so the game doesn't stutter.
-- Returns true once the panel is ready.
function Panel.prepare_step()
    if not exists() then
        build_frame()
        return false
    end
    for index, section in ipairs(ui.sections) do
        if #section.rows < SECTION_ROWS[index] then
            add_row(section)
            return false
        end
    end
    if config.open_sound ~= "" then find_asset(config.open_sound) end
    return true
end

-- Shared with the intro and the notifications.
Panel.NAME_PREFIX = NAME_PREFIX
Panel.create = create
Panel.find_asset = find_asset

function Panel.exists()
    return exists()
end

-- Removes panels left behind when the mod is reloaded.
function Panel.remove_old()
    for _, object in ipairs(FindAllOf("UserWidget") or {}) do
        if object:IsValid()
            and object:GetFName():ToString():find(NAME_PREFIX, 1, true) == 1 then
            object:RemoveFromParent()
        end
    end
end

----------------------------------------------------------------------
-- Content
----------------------------------------------------------------------

local function update_row(row, site)
    row.shown = site ~= nil
    row.pulses = site ~= nil and site.color == "soon"
    if site then
        local name_color = site.name_color or (site.is_open and "bright" or "dim")
        set_text(row.left, site.name, name_color)
        set_text(row.right, site.label, site.color)
        local has_bar = site.remaining ~= nil and config.show_bars
        if has_bar then
            if row.bar_color ~= site.color then
                row.bar_color = site.color
                row.bar:SetBrushColor(to_color(site.color, 0.9))
            end
            local width = math.max(config.width * site.remaining, 2)
            if row.bar_width ~= width then
                row.bar_width = width
                row.bar_size.object:SetWidthOverride(width)
            end
        end
        show(row.bar_size, has_bar)
        local is_animated = row.pulses and config.animations
        if phase == "open" and not is_animated then set_opacity(row.box, 1) end
    end
    show(row.box, site ~= nil)
end

-- Shrinks the panel if it would run off the bottom of the screen.
local function fit_to_screen()
    if fit_failed then return end
    local ok, err = pcall(function()
        local layout = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
        local screen_height = layout:GetViewportSize(widget).Y / layout:GetViewportScale(widget)
        local panel_height = ui.frame.object:GetDesiredSize().Y
        if panel_height <= 0 or screen_height <= 0 then return end

        local available = screen_height - config.y - 24
        local scale = math.max(0.5, math.min(1, available / panel_height))
        if ui.scale ~= scale then
            ui.scale = scale
            ui.frame.object:SetRenderScale({ X = scale, Y = scale })
        end
    end)
    if not ok then
        fit_failed = true
        Game.log("Couldn't fit the panel to the screen: " .. tostring(err))
    end
end

-- Checks the size again for a moment, for when the page has just changed.
local fit_until = 0
function Panel.page_changed()
    fit_until = os.clock() + 0.3
end

-- view = { title, clock, subtitle, alert = { text, color },
--          sections = { { title, color, sites } },
--          notes = { { text, color } } }
function Panel.update(view)
    if not exists() then build_frame() end
    set_text(ui.title, view.title or "SITE TRACKER", "accent")
    set_text(ui.clock, view.clock or "", "bright")
    set_optional_text(ui.subtitle, view.subtitle, "dim")
    local alert = view.alert
    set_optional_text(ui.alert, alert and alert.text, alert and alert.color)

    for index, section in ipairs(ui.sections) do
        local content = view.sections and view.sections[index]
        local sites = content and content.sites or {}
        set_optional_text(section.heading, content and content.title, content and content.color)
        while #section.rows < math.min(#sites, SECTION_ROWS[index]) do add_row(section) end
        for row_index, row in ipairs(section.rows) do
            update_row(row, sites[row_index])
        end
    end
    for index, node in ipairs(ui.notes) do
        local note = view.notes and view.notes[index]
        set_optional_text(node, note and note.text, note and note.color)
    end

    if phase == "open" then fit_to_screen() end
    -- Also covers a panel that was rebuilt while it was open.
    if phase == "hidden" then Panel.open() end
end

----------------------------------------------------------------------
-- Animation and sound
----------------------------------------------------------------------

local function set_phase(name)
    phase = name
    phase_start = os.clock()
end

-- amount: 0 is hidden to the left, 1 is fully shown.
local function place(amount)
    set_opacity(ui.frame, amount)
    ui.frame.object:SetRenderTranslation({ X = (amount - 1) * 48, Y = 0 })
end

local function for_each_shown_row(action)
    local position = 0
    for _, section in ipairs(ui.sections) do
        for _, row in ipairs(section.rows) do
            if row.shown then
                position = position + 1
                action(row, position)
            end
        end
    end
end

local function animations_on()
    return config.animations and not animations_failed
end

-- Stops animating for good, so the panel can't get stuck halfway.
function Panel.disable_animations()
    animations_failed = true
end

-- Changes the position without drawing the panel again.
function Panel.move()
    if exists() then ui.slot:SetPosition({ X = config.x, Y = config.y }) end
end

-- Removes the panel, so the next update draws it with the new settings.
function Panel.rebuild()
    if widget and widget:IsValid() then widget:RemoveFromParent() end
    widget = nil
    phase = "hidden"
    skip_next_animation = true
end

function Panel.open()
    local animate = animations_on() and not skip_next_animation
    skip_next_animation = false
    local start = animate and 0 or 1
    place(start)
    for_each_shown_row(function(row) set_opacity(row.box, start) end)
    set_phase(animate and "opening" or "open")
    widget:SetVisibility(CLICK_THROUGH)
end

function Panel.close()
    if not exists() then
        phase = "hidden"
    elseif animations_on() and phase ~= "hidden" then
        set_phase("closing")
    else
        widget:SetVisibility(COLLAPSED)
        phase = "hidden"
    end
end

-- Called every frame on the game thread.
function Panel.animate()
    if phase == "hidden" or not exists() then return end
    local elapsed = os.clock() - phase_start
    if phase == "open" and os.clock() < fit_until then fit_to_screen() end

    if phase == "opening" then
        -- The panel's size is only known once it's on screen.
        fit_to_screen()
        local t = math.min(elapsed / OPEN_TIME, 1)
        place(1 - (1 - t) ^ 3)
        local finished = t >= 1
        for_each_shown_row(function(row, position)
            local fade = (elapsed - position * ROW_DELAY) / ROW_FADE_TIME
            fade = math.max(0, math.min(fade, 1))
            set_opacity(row.box, fade)
            if fade < 1 then finished = false end
        end)
        if finished then set_phase("open") end
    elseif phase == "closing" then
        local t = math.min(elapsed / CLOSE_TIME, 1)
        place(1 - t)
        if t >= 1 then
            widget:SetVisibility(COLLAPSED)
            phase = "hidden"
        end
    elseif animations_on() then
        local pulse = 0.70 + 0.30 * math.sin(elapsed * 5)
        for_each_shown_row(function(row)
            if row.pulses then set_opacity(row.box, pulse) end
        end)
    end
end

-- A missing sound must never stop the panel from working.
function Panel.play_sound(path)
    if not path or path == "" or not exists() then return end
    local sound = find_asset(path)
    if not sound then
        Game.log("Sound not found: " .. path)
        return
    end
    local ok, err = pcall(function() widget:PlaySound(sound) end)
    if not ok then Game.log("Couldn't play the sound: " .. tostring(err)) end
end

return Panel
