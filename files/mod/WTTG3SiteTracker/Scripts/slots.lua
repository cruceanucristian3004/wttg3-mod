-- Follows the player's spins on the slots. It only reads them.
--
-- Pressing the button makes the game take the bet and work out the whole spin at
-- once. A win is paid when the reels stop, and only then is the spin reported, so
-- nobody spoils the result.
local Game = require("game")

local Slots = {}

local SPIN_BUTTON = "/Script/WTTGSD.SlotsSpinWidget:OnSpinButtonPressed"
local CHECK_MS = 50
-- The game doesn't announce the end of a lost spin, so this is an estimate.
local LOSS_SECONDS = 5
-- In case the payment of a win is missed.
local LONGEST_SPIN_SECONDS = 30

local hooked = false
local listener = nil
local spin = nil -- The spin on screen: { started_at, balance, payout }.

local function read_balance()
    local player = Game.live_instance("PlayerData")
    return player and player.YoloYenBalance
end

-- Returns what the spin pays in Yolo Yen. Anything but a win pays nothing: the
-- skulls even take everything.
local function read_payout()
    local coordinator = Game.live_instance("SlotsUICoordinator")
    if not coordinator then error("the slots weren't found") end
    local result = coordinator.CurrentSpinBeingAnimated
    local outcomes = StaticFindObject("/Script/WTTGSD.ESlotsOutcomeType")
    if not outcomes:IsValid() then error("the outcomes weren't found") end
    local outcome = outcomes:GetNameByValue(result.SpinOutcomeType):ToString():match("([^:]+)$")
    return outcome == "WIN" and result.TotalPayout or 0
end

local function finish()
    local finished = spin
    spin = nil
    if listener then listener(finished) end
end

local function on_button(balance_before)
    local balance = read_balance()
    -- Without a lower balance no bet was taken, so the reels didn't spin.
    if not balance or not balance_before or balance >= balance_before then return end
    -- The game only allows a new spin once the last one is over.
    if spin then finish() end
    spin = { started_at = os.clock(), balance = balance, payout = read_payout() }
end

-- Starts following the spins. callback gets { started_at, payout } after each one.
function Slots.follow(callback)
    listener = callback
    if hooked then return end
    if not StaticFindObject(SPIN_BUTTON):IsValid() then error("the spin button wasn't found") end
    hooked = true
    RegisterHook(SPIN_BUTTON, function()
        -- This runs just before the game handles the button.
        local ok, balance = pcall(read_balance)
        if not ok then return end
        ExecuteInGameThreadWithDelay(CHECK_MS, function()
            local read_ok, err = pcall(on_button, balance)
            if not read_ok then Game.log("Couldn't read the spin: " .. tostring(err)) end
        end)
    end)
end

-- Call about once a second. Reports the spin once its reels have stopped.
function Slots.update()
    if not spin then return end
    local elapsed = os.clock() - spin.started_at
    local balance = read_balance()
    local is_over
    if spin.payout > 0 then
        is_over = (balance and balance > spin.balance) or elapsed >= LONGEST_SPIN_SECONDS
    else
        is_over = elapsed >= LOSS_SECONDS
    end
    if is_over then finish() end
end

-- Forgets the current spin, for when a run ends.
function Slots.reset()
    spin = nil
end

return Slots
