-- Reads the VirtMesh computers: tier, status, GPU and mining rate.
-- Nothing here changes game data.
local config = require("config")
local Game = require("game")
local Access = require("access")

local VirtMesh = {}

-- DOS Coin per minute, used until the game itself shows a computer's rate.
-- Source: neonlightsmedia.com, "Every Website & When It's Available".
local GUIDE_RATES = {
    { WebTyk = 1.84, UserJyx = 1.80, NetVorn = 1.45, CloudFuz = 0.88, SysBlip = 0.87,
      DevQuix = 0.64, IT_Kwez = 0.42, DataRax = 0.32, WorkZap = 0.31, CodePlix = 0.30 },
    { OpsHax = 3.23, SecErux = 2.73, GameDrux = 2.57, PrintYis = 2.43, FileNuz = 1.88,
      ["Prod Glin"] = 1.80, VM_Wekl = 1.74, BackShiv = 1.49, TestXor = 1.36, LabBzop = 0.48 },
    { Phoenix = 4.79, MediaVlu = 3.93, QA_Pivz = 3.58, HR_Treq = 3.42, VPN_Qwer = 3.38,
      SalesMiv = 3.21, ChatEzk = 3.17, EngZolp = 2.63, LogJuk = 0.30 },
}

-- The game's EVMMachineState values.
local STATES = {
    [0] = { label = "locked", color = "dim" },
    [1] = { label = "not hacked", color = "muted" },
    [2] = { label = "hacked", color = "bright" },
    [3] = { label = "mounted", color = "info" },
    [4] = { label = "mining", color = "open" },
    [5] = { label = "dead", color = "closed" },
}
local LOCKED, MOUNTED, MINING = 0, 3, 4

-- The game's EVMGPUs values.
local GPUS = {
    [1] = "integrated", [2] = "GGX 950", [3] = "TZ 460", [4] = "GGX 1080",
    [5] = "TZ 560", [6] = "TZ 6500", [7] = "GGX 1660 Ti", [8] = "RRX 3050",
    [9] = "TZ 7600", [10] = "RRX 3060", [11] = "RRX 3060 Ti", [12] = "TZ 7900 XT",
    [13] = "RRX 4070", [14] = "RRX 4090", [15] = "RRX 5090",
}

local TIER_NAMES = { "TIER I", "TIER II", "TIER III" }

-- Ignores capitals, spaces and underscores, so spelling differences still match.
local function to_key(name)
    return (name:lower():gsub("[^%w]", ""))
end

local guide_by_key, tier_by_key, best_guide_rate = {}, {}, 0
for tier, rates in ipairs(GUIDE_RATES) do
    for name, rate in pairs(rates) do
        guide_by_key[to_key(name)] = rate
        tier_by_key[to_key(name)] = tier
        best_guide_rate = math.max(best_guide_rate, rate)
    end
end

-- Newer objects get lower numbers at the end of their name.
local function object_number(object)
    return tonumber(object:GetFName():ToString():match("_(%d+)$")) or math.huge
end

-- Returns the exact rates of computers that are mining now, by name key.
local function read_active_rates()
    local rates = {}
    local manager = Game.live_instance("WebSiteManager")
    if not manager then return rates end
    local player = manager:GetOuter().PlayerData
    if not player:IsValid() then return rates end
    player.CurrentCryptoMiners:ForEach(function(name, item)
        local miner = item:get()
        if miner:IsValid() then
            rates[to_key(Game.to_text(name:get()) or "")] = miner.MiningRatePerSecond * 60
        end
    end)
    return rates
end

-- Returns the computers in this run, or an empty list if VirtMesh hasn't
-- created them yet. Each is { name, key, tier, state, gpu, memory, cpu }.
function VirtMesh.read_machines()
    local newest = {}
    for _, object in ipairs(FindAllOf("VMMachineData") or {}) do
        pcall(function()
            if not object:IsValid()
                or object:GetFullName():find("Default__", 1, true) then return end
            local meta = object.Meta
            if not meta:IsValid() then return end
            local name = Game.to_text(meta.Name)
            if not name or name == "" then return end

            -- Copies from an earlier grid can linger, so keep the newest one.
            local key, number = to_key(name), object_number(object)
            if newest[key] and newest[key].number <= number then return end
            newest[key] = {
                name = name, key = key, number = number,
                tier = meta.Tier, state = object.State,
                gpu = meta.GPU, memory = meta.Memory, cpu = meta.CPUSpeed,
                limit = meta.TotalAccessTime, reset = meta.ResetCoolDown,
            }
        end)
    end

    local machines = {}
    for _, machine in pairs(newest) do machines[#machines + 1] = machine end
    return machines
end

-- Every computer in the guide, without a status.
local function guide_machines()
    local machines = {}
    for tier, rates in ipairs(GUIDE_RATES) do
        for name in pairs(rates) do
            machines[#machines + 1] = { name = name, key = to_key(name), tier = tier }
        end
    end
    return machines
end

local function to_row(machine)
    local state = STATES[machine.state] or { color = "muted" }
    local row = {
        name = machine.name,
        detail = config.show_gpu and GPUS[machine.gpu] or nil,
        label = state.label,
        label_color = state.color,
        color = state.color,
        is_open = machine.state ~= 0 and machine.state ~= 5,
    }

    -- For a mounted computer, the time left matters more than its mining rate.
    if machine.state == MOUNTED and config.show_access_time and machine.limit then
        local left, limit = Access.time_left(machine.name, machine.limit)
        row.color = Access.is_low(left) and "soon" or state.color
        row.label_color = row.color
        row.number, row.unit = Access.format(left), "left"
        row.remaining = limit > 0 and math.min(left / limit, 1) or nil
        return row
    end

    if machine.rate then
        row.number, row.unit = string.format("%.2f", machine.rate), "/min"
        row.remaining = math.min(machine.rate / best_guide_rate, 1)
    else
        row.unit = "rate unknown"
    end
    return row
end

-- Returns the panel's content for the VirtMesh page.
function VirtMesh.build_view()
    local machines = VirtMesh.read_machines()
    local is_live = #machines > 0
    if not is_live then machines = guide_machines() end

    local ok, active = pcall(read_active_rates)
    if not ok then active = {} end

    local tiers, mining, total = { {}, {}, {} }, 0, 0
    for _, machine in ipairs(machines) do
        machine.rate = active[machine.key] or guide_by_key[machine.key]
        if machine.state == MINING then
            mining = mining + 1
            total = total + (machine.rate or 0)
        end
        -- The game may count tiers from 0, so prefer the tier known by name.
        local tier = tiers[tier_by_key[machine.key] or machine.tier]
        local is_hidden = machine.state == LOCKED and not config.show_locked
        if tier and not is_hidden then tier[#tier + 1] = machine end
    end

    local view = { title = "VIRTMESH", sections = {}, notes = {} }
    for index, tier in ipairs(tiers) do
        table.sort(tier, function(a, b)
            if a.rate ~= b.rate then return (a.rate or 0) > (b.rate or 0) end
            return a.name < b.name
        end)
        local lines = {}
        for position, machine in ipairs(tier) do lines[position] = to_row(machine) end
        if #lines > 0 then
            view.sections[index] = {
                title = TIER_NAMES[index], count = tostring(#lines),
                color = "accent", lines = lines,
            }
        end
    end

    if is_live then
        view.subtitle = string.format("%d mining, %.2f DOS Coin/min", mining, total)
    else
        view.subtitle = "Open VirtMesh to see their status."
    end
    view.notes[1] = {
        text = "Rates are from an online guide. Once a computer is mining, "
            .. "its rate comes from the game.",
        color = "dim",
    }
    return view
end

-- Logs the raw values, to check the rates and statuses against the game.
function VirtMesh.log_details()
    local machines = VirtMesh.read_machines()
    Game.log("VIRTMESH computers found: " .. #machines)
    for _, machine in ipairs(machines) do
        Game.log(string.format("VM %s | tier %s | state %s | gpu %s | memory %s | cpu %s | guide %s"
            .. " | limit %s | reset %s",
            machine.name, tostring(machine.tier), tostring(machine.state),
            tostring(machine.gpu), tostring(machine.memory), tostring(machine.cpu),
            tostring(guide_by_key[machine.key]), tostring(machine.limit), tostring(machine.reset)))
    end
    for key, rate in pairs(read_active_rates()) do
        Game.log(string.format("VM MINING %s | %.4f per minute", key, rate))
    end
    for _, menu in ipairs(FindAllOf("VMMachineContextMenu") or {}) do
        pcall(function()
            Game.log("VM MENU " .. menu.TB_VMName:GetText():ToString()
                .. " | " .. menu.TB_MineRate:GetText():ToString())
        end)
    end
end

return VirtMesh
