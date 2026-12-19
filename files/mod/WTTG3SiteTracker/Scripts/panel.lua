-- Draws and animates the panel. It's built ahead of time in small steps, so
-- opening it doesn't make the game stutter.
local config = require("config")
local Game = require("game")
local UI = require("ui")

local Panel = {}

-- The sites use two sections, the VirtMesh tiers three and the settings four.
local SECTION_ROWS = { 25, 25, 15, 15 }
local NOTE_COUNT = 5
local FOOTER_KEYS = 3
local QUARTERS = 4
local QUARTER_GAP = 3
local STRIPE_WIDTH = 3
local TIP_WIDTH = 3

-- Seconds
local OPEN_TIME, CLOSE_TIME = 0.22, 0.14
local ROW_FADE_TIME, ROW_DELAY = 0.15, 0.012
local DECODE_TIME, DECODE_STEP = 0.45, 0.04

local widget = nil
local tree = nil
local ui = {}
local title_text = ""
local decoded_title = nil -- The last title that was animated.
local decode_start = nil
local last_decode_step = -1
local phase = "hidden" -- hidden, opening, open or closing
local phase_start = 0
local fit_failed = false
local animations_failed = false
local skip_next_animation = false

----------------------------------------------------------------------
-- Building
----------------------------------------------------------------------

-- A thin bar that fills from the left, with a bright end.
local function create_bar(height)
    local line = UI.row(tree)
    local bar = { fill = UI.box(tree, "open", 0.55), tip = UI.box(tree, "open") }
    bar.fill_size = UI.sized(tree, 0, height, bar.fill)
    bar.tip_size = UI.sized(tree, TIP_WIDTH, height, bar.tip)
    UI.add(line, bar.fill_size)
    UI.add(line, bar.tip_size)
    bar.track = UI.box(tree, "track", 1, line)
    return bar
end

-- amount goes from 0 to 1, and width is the bar's full width.
local function set_bar(bar, amount, width, color)
    UI.paint(bar.fill, color, 0.55)
    UI.paint(bar.tip, color)
    UI.set_width(bar.fill_size, math.max(math.floor((width - TIP_WIDTH) * amount + 0.5), 0))
end

-- One line of a section: a colored stripe, a name with a small detail, and on
-- the right a label and a big number with its unit. A bar can go underneath.
local function add_row(section)
    local size = config.font_size
    local row = {
        stripe = UI.box(tree, "dim"),
        name = UI.text(tree, "body", size),
        detail = UI.text(tree, "body", size - 3),
        label = UI.text(tree, "body", size - 2),
        number = UI.text(tree, "digits", size + 6),
        unit = UI.text(tree, "body", size - 3),
        bar = create_bar(2),
    }
    local names = UI.row(tree)
    UI.add(names, row.name, { v = UI.CENTER })
    UI.add(names, row.detail, { left = 8, v = UI.CENTER })

    local line = UI.row(tree)
    UI.add(line, UI.sized(tree, STRIPE_WIDTH, nil, row.stripe), { v = UI.FILL })
    UI.add(line, names, { left = 9, fill = true, v = UI.CENTER })
    UI.add(line, row.label, { left = 6, right = 7, v = UI.CENTER })
    UI.add(line, row.number, { v = UI.CENTER })
    UI.add(line, row.unit, { left = 3, right = 7, v = UI.CENTER })

    local column = UI.column(tree)
    UI.add(column, UI.sized(tree, nil, math.floor(size * 1.5 + 4), line))
    UI.add(column, row.bar.track)
    row.box = UI.box(tree, "ink", 0, column)
    UI.show(row.box, false)
    UI.add(section.list, row.box, { top = 1, bottom = 1 })
    section.rows[#section.rows + 1] = row
end

-- A heading: a solid label, the number of lines, and a line to the right edge.
local function create_section(list)
    local section = {
        rows = {},
        title = UI.text(tree, "title", config.font_size - 3),
        count = UI.text(tree, "digits", config.font_size + 4),
        rule = UI.box(tree, "dim", 0.35),
        list = UI.column(tree),
        heading = UI.row(tree),
    }
    section.tag = UI.box(tree, "accent", 1, section.title, { 8, 2, 8, 3 })
    UI.add(section.heading, section.tag, { v = UI.CENTER })
    UI.add(section.heading, section.count, { left = 8, v = UI.CENTER })
    UI.add(section.heading, UI.sized(tree, nil, 1, section.rule),
        { left = 8, fill = true, v = UI.CENTER })
    UI.add(list, section.heading, { top = 11, bottom = 3 })
    UI.add(list, section.list)
    return section
end

-- A block of text with a title and a colored stripe.
local function create_note(list)
    local note = {
        stripe = UI.box(tree, "dim"),
        title = UI.text(tree, "title", config.font_size - 4),
        text = UI.text(tree, "body", config.font_size - 2),
    }
    note.text.object:SetAutoWrapText(true)
    local lines = UI.column(tree)
    UI.add(lines, note.title, { bottom = 2 })
    UI.add(lines, note.text)
    local line = UI.row(tree)
    UI.add(line, UI.sized(tree, STRIPE_WIDTH, nil, note.stripe), { v = UI.FILL })
    UI.add(line, lines, { left = 9, top = 5, right = 8, bottom = 6, fill = true })
    note.box = UI.box(tree, "ink", 0, line)
    UI.show(note.box, false)
    UI.add(list, note.box, { top = 7 })
    return note
end

-- The in-game hour as four quarters, because sites open and close with them.
local function create_hour(list)
    local hour = { quarters = {}, box = UI.row(tree) }
    hour.width = (config.width - QUARTER_GAP * (QUARTERS - 1)) / QUARTERS
    for index = 1, QUARTERS do
        local quarter = {
            bar = create_bar(5),
            name = string.format(":%02d", (index - 1) * 15),
            label = UI.text(tree, "body", config.font_size - 4),
        }
        local column = UI.column(tree)
        UI.add(column, quarter.bar.track)
        UI.add(column, quarter.label, { top = 2 })
        UI.add(hour.box, UI.sized(tree, hour.width, nil, column),
            { left = index > 1 and QUARTER_GAP or 0 })
        hour.quarters[index] = quarter
    end
    UI.add(list, hour.box, { top = 8 })
    return hour
end

-- The countdown for a mounted computer.
local function create_alert(list)
    local alert = {
        title = UI.text(tree, "title", config.font_size - 4),
        name = UI.text(tree, "body", config.font_size),
        note = UI.text(tree, "body", config.font_size - 3),
        time = UI.led(tree, config.font_size + 14),
        bar = create_bar(3),
    }
    local names = UI.column(tree)
    UI.add(names, alert.title)
    UI.add(names, alert.name, { top = 1 })
    local line = UI.row(tree)
    UI.add(line, names, { left = 12, fill = true, v = UI.CENTER })
    UI.add(line, alert.note, { right = 7, v = UI.CENTER })
    UI.add(line, alert.time, { right = 10, v = UI.CENTER })
    local column = UI.column(tree)
    UI.add(column, line, { top = 4, bottom = 4 })
    UI.add(column, alert.bar.track)
    alert.box = UI.box(tree, "info", 0.12, column)
    UI.show(alert.box, false)
    UI.add(list, alert.box, { top = 8 })
    return alert
end

local function create_header(list)
    local size = config.font_size
    ui.light = UI.box(tree, "accent")
    ui.title = UI.text(tree, "heavy", size + 5)
    ui.subtitle = UI.text(tree, "body", size - 2)
    ui.clock = UI.led(tree, size + 20)
    ui.clock_note = UI.text(tree, "body", size - 4)

    local title = UI.row(tree)
    UI.add(title, UI.sized(tree, 8, 8, ui.light), { right = 8, v = UI.CENTER })
    UI.add(title, ui.title, { v = UI.CENTER })
    local left = UI.column(tree)
    UI.add(left, title)
    UI.add(left, ui.subtitle, { top = 3 })
    local right = UI.column(tree)
    UI.add(right, ui.clock, { h = UI.RIGHT })
    UI.add(right, ui.clock_note, { h = UI.RIGHT })

    local line = UI.row(tree)
    UI.add(line, left, { fill = true, v = UI.CENTER })
    UI.add(line, right, { left = 10, v = UI.CENTER })
    UI.add(list, line)
end

-- The keys that work right now, and the version.
local function create_footer(list)
    local footer = { keys = {}, box = UI.row(tree) }
    for index = 1, FOOTER_KEYS do
        local key = { box = UI.row(tree), label = UI.text(tree, "body", config.font_size - 3) }
        local cap
        key.cap, cap = UI.key_cap(tree, config.font_size - 3)
        UI.add(key.box, cap, { v = UI.CENTER })
        UI.add(key.box, key.label, { left = 5, right = 14, v = UI.CENTER })
        UI.show(key.box, false)
        UI.add(footer.box, key.box, { v = UI.CENTER })
        footer.keys[index] = key
    end
    footer.version = UI.text(tree, "body", config.font_size - 3)
    UI.add(footer.box, footer.version, { fill = true, h = UI.RIGHT, v = UI.CENTER })
    UI.add(list, UI.sized(tree, nil, 1, UI.box(tree, "dim", 0.35)), { top = 11 })
    UI.add(list, footer.box, { top = 8 })
    return footer
end

-- Builds the top of the panel, and lists the steps that build the rest.
-- The rows are added after that.
local function build_frame()
    local canvas
    widget, tree, canvas = UI.create_screen("Panel")
    ui = {}
    local list = UI.column(tree)
    ui.frame = UI.framed(tree, UI.sized(tree, config.width, nil, list),
        { 15, 12, 15, 13 }, config.opacity / 100)
    ui.frame.object:SetRenderTransformPivot({ X = 0, Y = 0 })
    ui.slot = canvas:AddChildToCanvas(ui.frame.object)
    ui.slot:SetPosition({ X = config.x, Y = config.y })
    ui.slot:SetAutoSize(true)

    create_header(list)
    ui.sections, ui.notes = {}, {}
    ui.steps = {
        function() ui.hour = create_hour(list) end,
        function() ui.alert = create_alert(list) end,
    }
    local function add_step(step) ui.steps[#ui.steps + 1] = step end
    for index = 1, #SECTION_ROWS do
        add_step(function() ui.sections[index] = create_section(list) end)
    end
    for index = 1, NOTE_COUNT do
        add_step(function() ui.notes[index] = create_note(list) end)
    end
    add_step(function() ui.footer = create_footer(list) end)

    widget:AddToViewport(1000)
    widget:SetVisibility(UI.COLLAPSED)
    phase = "hidden"
end

local function exists()
    return widget ~= nil and widget:IsValid() and widget:IsInViewport()
end

-- Runs the next step from build_frame. Returns false once they're all done.
local function build_next()
    local step = table.remove(ui.steps, 1)
    if step then step() end
    return step ~= nil
end

-- Does one small piece of the building work, so the game doesn't stutter.
-- Returns true once the panel is ready.
function Panel.prepare_step()
    if not exists() then
        build_frame()
        return false
    end
    if build_next() then return false end
    for index, section in ipairs(ui.sections) do
        if #section.rows < SECTION_ROWS[index] then
            add_row(section)
            return false
        end
    end
    if config.open_sound ~= "" then UI.find_asset(config.open_sound) end
    return true
end

function Panel.exists()
    return exists()
end

-- Removes widgets left behind when the mod is reloaded.
function Panel.remove_old()
    for _, object in ipairs(FindAllOf("UserWidget") or {}) do
        if object:IsValid()
            and object:GetFName():ToString():find(UI.NAME_PREFIX, 1, true) == 1 then
            object:RemoveFromParent()
        end
    end
end

----------------------------------------------------------------------
-- Content
----------------------------------------------------------------------

local function animations_on()
    return config.animations and not animations_failed
end

-- See Panel.update for what a line holds.
local function update_row(row, line)
    row.shown = line ~= nil
    row.pulses = line ~= nil and line.color == "soon" and not line.is_selected
    if line then
        local name_color = line.name_color or (line.is_open and "bright" or "muted")
        UI.set_text(row.name, line.name, name_color)
        UI.set_optional_text(row.detail, line.detail, "dim")
        UI.set_optional_text(row.label, line.label, line.label_color or "dim")
        UI.set_optional_text(row.number, line.number, line.color)
        UI.set_optional_text(row.unit, line.unit, "dim")
        UI.paint(row.stripe, line.color, line.is_open and 1 or 0.6)
        if line.is_selected then
            UI.paint(row.box, "accent", 0.22)
        else
            UI.paint(row.box, line.color, line.is_open and 0.07 or 0)
        end

        local has_bar = line.remaining ~= nil and (config.show_bars or line.always_show_bar == true)
        if has_bar then set_bar(row.bar, line.remaining, config.width, line.color) end
        UI.show(row.bar.track, has_bar)
        if phase == "open" and not (row.pulses and animations_on()) then
            UI.set_opacity(row.box, 1)
        end
    end
    UI.show(row.box, line ~= nil)
end

local function update_section(section, content, max_rows)
    local lines = content and content.lines or {}
    UI.show(section.heading, content ~= nil)
    if content then
        UI.set_text(section.title, content.title, "ink")
        UI.paint(section.tag, content.color)
        UI.paint(section.rule, content.color, 0.35)
        UI.set_optional_text(section.count, content.count, content.color)
    end
    while #section.rows < math.min(#lines, max_rows) do add_row(section) end
    for index, row in ipairs(section.rows) do update_row(row, lines[index]) end
end

local function update_note(note, content)
    note.pulses = content ~= nil and content.is_warning == true
    if content then
        UI.set_optional_text(note.title, content.title, content.color)
        UI.set_text(note.text, content.text, content.text_color or "muted")
        UI.paint(note.stripe, content.color)
        UI.paint(note.box, content.color, content.is_warning and 0.14 or 0.05)
    end
    if not (note.pulses and animations_on()) then UI.set_opacity(note.title, 1) end
    UI.show(note.box, content ~= nil)
end

-- minute is nil when the time is unknown. Without an exact minute, the whole
-- quarter is lit.
local function update_hour(minute, is_exact)
    UI.show(ui.hour.box, minute ~= nil)
    if not minute then return end
    local current = minute // 15 + 1
    for index, quarter in ipairs(ui.hour.quarters) do
        local is_now = index == current
        local amount = index < current and 1 or 0
        if is_now then amount = is_exact and (minute % 15) / 15 or 1 end
        set_bar(quarter.bar, amount, ui.hour.width, is_now and "accent" or "dim")
        UI.show(quarter.bar.tip_size, is_now)
        UI.set_text(quarter.label, quarter.name, is_now and "bright" or "dim")
    end
end

local function update_alert(alert)
    UI.show(ui.alert.box, alert ~= nil)
    if not alert then return end
    UI.set_text(ui.alert.title, alert.title, alert.color)
    UI.set_text(ui.alert.name, alert.name, "bright")
    UI.set_optional_text(ui.alert.note, alert.note, "muted")
    UI.set_led(ui.alert.time, alert.time, alert.color)
    UI.paint(ui.alert.box, alert.color, 0.12)
    set_bar(ui.alert.bar, alert.remaining, config.width, alert.color)
end

local function update_footer(footer)
    for index, key in ipairs(ui.footer.keys) do
        local content = footer.keys[index]
        if content then
            UI.set_text(key.cap, content.key, "bright")
            UI.set_text(key.label, content.label, "muted")
        end
        UI.show(key.box, content ~= nil)
    end
    UI.set_text(ui.footer.version, footer.version, "dim")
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

-- Makes the title decode itself.
local function start_decoding()
    decoded_title = title_text
    decode_start = animations_on() and os.clock() or nil
    last_decode_step = -1
end

-- Call after showing another page. The size is checked again for a moment.
local fit_until = 0
function Panel.page_changed()
    fit_until = os.clock() + 0.3
    if title_text ~= decoded_title then start_decoding() end
end

-- view = { title, subtitle, clock, clock_note, minute, is_minute_exact,
--          alert = { title, name, note, time, remaining, color },
--          sections = { { title, count, color, lines } },
--          notes = { { title, text, color, text_color, is_warning } },
--          footer = { keys = { { key, label } }, version } }
-- Each section line = { name, detail, label, number, unit, color, name_color,
--          label_color, is_open, is_selected, remaining, always_show_bar }
function Panel.update(view)
    if not exists() then build_frame() end
    while build_next() do end
    title_text = view.title
    if not decode_start then UI.set_text(ui.title, title_text, "accent") end
    UI.set_optional_text(ui.subtitle, view.subtitle, "muted")
    if view.clock then UI.set_led(ui.clock, view.clock, "bright") end
    UI.show(ui.clock, view.clock ~= nil)
    UI.set_optional_text(ui.clock_note, view.clock_note, "dim")
    update_hour(view.minute, view.is_minute_exact)
    update_alert(view.alert)

    for index, section in ipairs(ui.sections) do
        update_section(section, view.sections and view.sections[index], SECTION_ROWS[index])
    end
    for index, note in ipairs(ui.notes) do
        update_note(note, view.notes and view.notes[index])
    end
    update_footer(view.footer)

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
    UI.set_opacity(ui.frame, amount)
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

-- Stops animating for good, so the panel can't get stuck halfway.
function Panel.disable_animations()
    animations_failed = true
    decode_start = nil
    if exists() and title_text ~= "" then UI.set_text(ui.title, title_text, "accent") end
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
    for_each_shown_row(function(row) UI.set_opacity(row.box, start) end)
    if animate then start_decoding() end
    set_phase(animate and "opening" or "open")
    widget:SetVisibility(UI.CLICK_THROUGH)
end

function Panel.close()
    if not exists() then
        phase = "hidden"
    elseif animations_on() and phase ~= "hidden" then
        set_phase("closing")
    else
        widget:SetVisibility(UI.COLLAPSED)
        phase = "hidden"
    end
end

local function animate_title()
    if not decode_start then return end
    local elapsed = os.clock() - decode_start
    if elapsed >= DECODE_TIME then
        decode_start = nil
        UI.set_text(ui.title, title_text, "accent")
        return
    end
    local step = math.floor(elapsed / DECODE_STEP)
    if step ~= last_decode_step then
        last_decode_step = step
        UI.set_text(ui.title, UI.decode(title_text, elapsed / DECODE_TIME), "accent")
    end
end

local function animate_opening(elapsed)
    -- The panel's size is only known once it's on screen.
    fit_to_screen()
    local t = math.min(elapsed / OPEN_TIME, 1)
    place(1 - (1 - t) ^ 3)
    local finished = t >= 1
    for_each_shown_row(function(row, position)
        local fade = (elapsed - position * ROW_DELAY) / ROW_FADE_TIME
        fade = math.max(0, math.min(fade, 1))
        UI.set_opacity(row.box, fade)
        if fade < 1 then finished = false end
    end)
    if finished then set_phase("open") end
end

local function animate_open(elapsed)
    local pulse = 0.82 + 0.18 * math.sin(elapsed * 5)
    for_each_shown_row(function(row)
        if row.pulses then UI.set_opacity(row.box, pulse) end
    end)
    for _, note in ipairs(ui.notes) do
        if note.pulses then UI.set_opacity(note.title, pulse) end
    end
    for _, quarter in ipairs(ui.hour.quarters) do
        if quarter.bar.tip_size.visible then UI.set_opacity(quarter.bar.tip_size, pulse) end
    end
    UI.set_opacity(ui.light, elapsed % 1 < 0.6 and 1 or 0.15)
end

-- Called every frame on the game thread.
function Panel.animate()
    if phase == "hidden" or not exists() then return end
    local elapsed = os.clock() - phase_start
    if phase == "open" and os.clock() < fit_until then fit_to_screen() end
    animate_title()

    if phase == "opening" then
        animate_opening(elapsed)
    elseif phase == "closing" then
        local t = math.min(elapsed / CLOSE_TIME, 1)
        place(1 - t)
        if t >= 1 then
            widget:SetVisibility(UI.COLLAPSED)
            phase = "hidden"
        end
    elseif animations_on() then
        animate_open(elapsed)
    end
end

-- A missing sound must never stop the panel from working.
function Panel.play_sound(path)
    if not path or path == "" or not exists() then return end
    local sound = UI.find_asset(path)
    if not sound then
        Game.log("Sound not found: " .. path)
        return
    end
    local ok, err = pcall(function() widget:PlaySound(sound) end)
    if not ok then Game.log("Couldn't play the sound: " .. tostring(err)) end
end

return Panel
