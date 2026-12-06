-- Stop Aura Flashing (Buff Frame and Debuff Frame):
-- Blizzard pulses an aura between 30% and full opacity once it has less than 31 seconds left
-- (BUFF_WARNING_TIME, AuraContainerMixin:GetAuraWarningAlphaForDuration). Short buffs and debuffs are under that from
-- the start, so they flash as soon as they appear. With the option on, the frame's aura buttons stay fully opaque.
--
-- Blizzard's code and fields are never changed. Each aura button's OnUpdate sets the pulse alpha; a secure hook on
-- the button's SetAlpha puts it straight back to 1 in the same frame, so the pulse is never drawn.
local _, ns = ...

local Systems, Layouts = ns.Systems, ns.Layouts
local L = ns.L

local FIELD = "stopAuraFlash"
local SYS = Enum.EditModeSystem or {}

local ipairs, type = ipairs, type

local steady = setmetatable({}, { __mode = "k" }) -- [aura button] = true while it should stay opaque
local hooked = setmetatable({}, { __mode = "k" })
local busy = false

local function Plain(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

local function IsAuraFrame(system)
	return SYS.AuraFrame ~= nil and system.system == SYS.AuraFrame
end

local function OnSetAlpha(button, alpha)
	if busy or not steady[button] then return end
	alpha = Plain(alpha)
	if alpha == nil or alpha < 1 then
		busy = true
		button:SetAlpha(1)
		busy = false
	end
end

-- The aura buttons of an aura frame: its own, plus the consolidated buffs tooltip's for the Buff Frame.
local function ForEachButton(frame, fn)
	local function Each(auraFrame)
		if type(auraFrame) ~= "table" or type(auraFrame.auraFrames) ~= "table" then return end
		for _, button in ipairs(auraFrame.auraFrames) do
			if not button.isAuraAnchor and type(button.SetAlpha) == "function" then fn(button) end
		end
	end
	Each(frame)
	local consolidated = frame.ConsolidatedBuffs
	Each(consolidated and consolidated.Tooltip and consolidated.Tooltip.Auras)
end

local function Refresh()
	for _, system in ipairs(Systems.GetRegistered()) do
		if IsAuraFrame(system) then
			local on = Layouts.Get(Systems.KeyFor(system), FIELD) == true
			ForEachButton(system, function(button)
				if on then
					if not hooked[button] then
						hooked[button] = true
						hooksecurefunc(button, "SetAlpha", OnSetAlpha)
					end
					steady[button] = true
					OnSetAlpha(button, button:GetAlpha())
				else
					steady[button] = nil -- Blizzard's next update brings its own alpha back
				end
			end)
		end
	end
end

ns.RegisterRefresher(Refresh)

ns.RegisterOption({
	kind = "checkbox",
	order = 45,
	appliesTo = IsAuraFrame,
	label = function() return L.STOP_AURA_FLASH end,
	get = function(system) return Layouts.Get(Systems.KeyFor(system), FIELD) == true end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD, value or nil)
		ns.RequestRefresh()
	end,
})
