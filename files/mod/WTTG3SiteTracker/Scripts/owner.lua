-- A password prompt for the owner's testing tools. It only exists on a PC that has
-- the file owner.txt in the mod's folder, with the password in it. That file is
-- never published, so for everyone else this does nothing.
local Game = require("game")
local UI = require("ui")

local Owner = {}

local PASSWORD_FILE = "owner.txt"
local LONGEST = 32

local password = nil
local typed = ""
local widget = nil
local dots = nil

-- The prompt reads single keys, so only letters and numbers count.
local function simplify(text)
    return (text:lower():gsub("[^%l%d]", ""))
end

do
    local opened, file = pcall(io.open, Game.mod_folder() .. PASSWORD_FILE, "r")
    if opened and file then
        local content = simplify(file:read("*a") or "")
        file:close()
        if content ~= "" then password = content end
    end
end

-- Whether this PC has the owner's file.
function Owner.is_here()
    return password ~= nil
end

function Owner.is_open()
    return widget ~= nil
end

local function show_typed()
    UI.set_text(dots, typed == "" and "_" or string.rep("*", #typed), "bright")
end

function Owner.close()
    if widget and widget:IsValid() then widget:RemoveFromParent() end
    widget, dots, typed = nil, nil, ""
end

function Owner.open()
    Owner.close()
    local tree, canvas
    widget, tree, canvas = UI.create_screen("Owner")
    local list = UI.column(tree)
    UI.add(list, UI.text(tree, "title", 11, "accent", "PASSWORD"), { h = UI.CENTER })
    dots = UI.add(list, UI.text(tree, "body", 18), { top = 8, bottom = 8, h = UI.CENTER })
    UI.add(list, UI.text(tree, "body", 10, "dim", "Enter: confirm   F10: cancel"), { h = UI.CENTER })
    show_typed()

    local box = UI.framed(tree, UI.sized(tree, 300, nil, list), { 18, 14, 18, 14 }, 0.97)
    local slot = canvas:AddChildToCanvas(box.object)
    slot:SetAnchors({ Minimum = { X = 0.5, Y = 0.5 }, Maximum = { X = 0.5, Y = 0.5 } })
    slot:SetAlignment({ X = 0.5, Y = 0.5 })
    slot:SetPosition({ X = 0, Y = 0 })
    slot:SetAutoSize(true)
    widget:SetVisibility(UI.CLICK_THROUGH)
    widget:AddToViewport(1200)
end

function Owner.type(character)
    if #typed < LONGEST then typed = typed .. character end
    show_typed()
end

function Owner.erase()
    typed = typed:sub(1, -2)
    show_typed()
end

-- Closes the prompt. Returns whether the password was right.
function Owner.submit()
    local is_right = password ~= nil and typed == password
    Owner.close()
    return is_right
end

return Owner
