-- Show Spell Icon for the Player Cast Bar once it's unlocked from the Player Frame.
--
-- Blizzard's cast bar already has its spell icon: a 16x16 texture anchored just left of the bar, which
-- CastingBarMixin:SetLook and every cast keep up to date. CastingBarMixin:ShouldIconBeShown only allows it with the
-- "UNITFRAME" look, which is the look PlayerFrame_AttachCastBar gives the bar while it's locked under the Player
-- Frame. Unlocked, the bar uses the "CLASSIC" look and the icon stays hidden.
--
-- EditTime hooks the bar's UpdateIconShown, which Blizzard calls after every cast start, interrupt state change and
-- look change, and shows the same icon in the same place, following the same rules Blizzard uses for the locked bar.
-- Showing or hiding a texture is a plain widget call, so this keeps working in combat.
local _, ns = ...

local Systems, Layouts = ns.Systems, ns.Layouts
local L = ns.L

local FIELD = "showSpellIcon"

local SYS = Enum.EditModeSystem or {}

local ipairs = ipairs

local enabled = false

local function IsPlayerCastBar(system)
	return SYS.CastBar ~= nil and system.system == SYS.CastBar and system == PlayerCastingBarFrame
end

local function IsDetached(bar)
	return not bar.attachedToPlayerFrame and bar.look ~= "UNITFRAME"
end

-- Runs after Blizzard's UpdateIconShown. While locked, Blizzard's own result stands.
local function UpdateIcon(bar)
	local icon = bar and bar.Icon
	if not icon or not IsDetached(bar) then return end
	-- Blizzard's rules for the locked bar, minus the look check.
	local show = enabled and bar.showIcon ~= false and not bar.HideIconWhenNotInterruptible
	icon:SetShown(show)
end

local function Refresh()
	local bar = PlayerCastingBarFrame
	if not bar then return end
	local value = false
	for _, system in ipairs(Systems.GetRegistered()) do
		if IsPlayerCastBar(system) then
			value = Layouts.Get(Systems.KeyFor(system), FIELD) == true
			break
		end
	end
	enabled = value
	UpdateIcon(bar)
end

ns.RegisterRefresher(Refresh)

ns.OnReady(function()
	local bar = PlayerCastingBarFrame
	if bar and type(bar.UpdateIconShown) == "function" then
		hooksecurefunc(bar, "UpdateIconShown", UpdateIcon)
	end
end)

-- Options ------------------------------------------------------------------------------------------------------------

ns.RegisterOption({
	kind = "checkbox",
	order = 20,
	appliesTo = IsPlayerCastBar,
	label = function() return L.SHOW_SPELL_ICON end,
	disabledReason = function(system)
		if system.attachedToPlayerFrame then
			return L.SPELL_ICON_LOCKED_TOOLTIP
		end
		return nil
	end,
	get = function(system) return Layouts.Get(Systems.KeyFor(system), FIELD) == true end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD, value or nil)
		ns.RequestRefresh()
	end,
})
