-- Swing Timer options (Main Hand, Off Hand and Ranged bars, Blizzard_SwingTimer):
--   * Only While Attacking: on top of Blizzard's own Visibility setting, the bar only shows while you're attacking
--     with that weapon (auto attack for the melee bars; Auto Shot, Shoot or Throw for the ranged bar), and until the
--     swing in progress finishes. Like the cast bar, it's only there while there's something to time.
--   * Show Weapon Speed: while no swing is in progress, the time shows the weapon's current speed instead of 0.0.
--
-- The bars are managed frames (BottomManagedFrameTemplate). Hiding one from addon code would run Blizzard's managed
-- layout tainted, so the bar is faded to alpha 0 instead and brought back to Blizzard's Opacity setting. Blizzard's
-- own code is never replaced: EditTime reacts after it clears or starts a swing, sets the opacity or enters Edit
-- Mode. Everything is event driven; nothing runs per frame.
local _, ns = ...

local Systems, Layouts = ns.Systems, ns.Layouts
local L = ns.L

local FIELD_ATTACKING, FIELD_SPEED = "swingOnlyWhileAttacking", "swingShowSpeed"
local SYS = Enum.EditModeSystem or {}
local SWING = Enum.PlayerSwingType or {}

local ipairs, type, next = ipairs, type, next
local UnitAttackSpeed = UnitAttackSpeed

local meleeAttacking, rangedAttacking = false, false

local attackOnly = setmetatable({}, { __mode = "k" }) -- [bar] = true while Only While Attacking is on
local showSpeed = setmetatable({}, { __mode = "k" })  -- [bar] = true while Show Weapon Speed is on
local faded = setmetatable({}, { __mode = "k" })      -- [bar] = true while EditTime has it at alpha 0
local speedShown = setmetatable({}, { __mode = "k" }) -- [bar] = true while EditTime's speed is in its label
local hooked = setmetatable({}, { __mode = "k" })

local function Plain(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

local function IsSwingTimer(system)
	return SYS.SwingTimer ~= nil and system.system == SYS.SwingTimer
end

local function Opacity(bar)
	local setting = Enum.EditModeSwingTimerSetting and Enum.EditModeSwingTimerSetting.Opacity
	if setting ~= nil and type(bar.HasSetting) == "function" and bar:HasSetting(setting) then
		local value = bar:GetSettingValue(setting)
		if type(value) == "number" then return value / 100 end
	end
	return 1
end

local function Speed(bar)
	local mainHand, offHand, ranged = UnitAttackSpeed("player")
	local speed = mainHand
	if bar.swingType == SWING.OffHand then
		speed = offHand
	elseif bar.swingType == SWING.Ranged then
		speed = ranged
	end
	speed = Plain(speed)
	return type(speed) == "number" and speed > 0 and speed or nil
end

local function IsSwinging(bar)
	return bar.swingDuration ~= nil
end

-- Only While Attacking ---------------------------------------------------------------------------------------------

local function UpdateFade(bar)
	local hide = false
	if attackOnly[bar] and not bar.isInEditMode and not IsSwinging(bar) then
		hide = not (bar.swingType == SWING.Ranged and rangedAttacking or bar.swingType ~= SWING.Ranged and meleeAttacking)
	end
	if hide then
		faded[bar] = true
		bar:SetAlpha(0)
	elseif faded[bar] then
		faded[bar] = nil
		bar:SetAlpha(Opacity(bar))
	end
end

-- Show Weapon Speed ------------------------------------------------------------------------------------------------

local function UpdateSpeed(bar)
	local label = bar.StatusBar and bar.StatusBar.TimeLabel
	if not label or IsSwinging(bar) then
		speedShown[bar] = nil -- Blizzard's countdown owns the label
		return
	end
	local speed = showSpeed[bar] and Speed(bar)
	if speed then
		label:SetFormattedText("%.2f", speed)
		speedShown[bar] = true
	elseif speedShown[bar] then
		speedShown[bar] = nil
		label:SetText("0.0") -- what Blizzard shows between swings (SwingTimerMixin:ClearSwingTimer)
	end
end

local function UpdateBar(bar)
	UpdateFade(bar)
	UpdateSpeed(bar)
end

local function Bars()
	local list = {}
	for _, system in ipairs(Systems.GetRegistered()) do
		if IsSwingTimer(system) then list[#list + 1] = system end
	end
	return list
end

local function UpdateAll()
	for _, bar in ipairs(Bars()) do UpdateBar(bar) end
end

local function Hook(bar)
	if hooked[bar] then return end
	hooked[bar] = true
	local function After() UpdateBar(bar) end
	-- A swing starting or ending, Blizzard setting the bar's opacity, Edit Mode, and weapon or haste changes.
	for _, method in ipairs({ "ClearSwingTimer", "ResetSwingTimer", "UpdateSystemSettingOpacity", "SetIsInEditMode",
		"UpdateFrameState" }) do
		if type(bar[method]) == "function" then
			hooksecurefunc(bar, method, After)
		end
	end
end

-- Refreshing ---------------------------------------------------------------------------------------------------------

local function Refresh()
	for _, bar in ipairs(Bars()) do
		local key = Systems.KeyFor(bar)
		attackOnly[bar] = Layouts.Get(key, FIELD_ATTACKING) == true or nil
		showSpeed[bar] = Layouts.Get(key, FIELD_SPEED) == true or nil
		if attackOnly[bar] or showSpeed[bar] then Hook(bar) end
		UpdateBar(bar)
	end
end

ns.RegisterRefresher(Refresh)

ns.OnReady(function()
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_ENTER_COMBAT")     -- auto attack on
	events:RegisterEvent("PLAYER_LEAVE_COMBAT")     -- auto attack off
	events:RegisterEvent("START_AUTOREPEAT_SPELL")  -- Auto Shot, Shoot, Throw
	events:RegisterEvent("STOP_AUTOREPEAT_SPELL")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_ENTER_COMBAT" then
			meleeAttacking = true
		elseif event == "PLAYER_LEAVE_COMBAT" then
			meleeAttacking = false
		elseif event == "START_AUTOREPEAT_SPELL" then
			rangedAttacking = true
		elseif event == "STOP_AUTOREPEAT_SPELL" then
			rangedAttacking = false
		else
			meleeAttacking = false
			rangedAttacking = false
		end
		if next(attackOnly) ~= nil then UpdateAll() end
	end)
end)

-- Options ------------------------------------------------------------------------------------------------------------

local function Option(order, field, label)
	ns.RegisterOption({
		kind = "checkbox",
		order = order,
		appliesTo = IsSwingTimer,
		label = function() return L[label] end,
		get = function(system) return Layouts.Get(Systems.KeyFor(system), field) == true end,
		set = function(system, value)
			Layouts.Set(Systems.KeyFor(system), field, value or nil)
			ns.RequestRefresh()
		end,
	})
end

Option(40, FIELD_ATTACKING, "SWING_ONLY_WHILE_ATTACKING")
Option(41, FIELD_SPEED, "SWING_SHOW_SPEED")
