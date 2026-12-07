-- Personal Resource Display: Click Casting.
--
-- Blizzard's click casting (C_ClickBindings, set up in the spellbook's Click Casting panel) works on any button made
-- from SecureUnitButtonTemplate: its click handler asks C_ClickBindings what the click is bound to and casts it on
-- the button's unit. The PRD's bars are plain status bars, so clicks on them do nothing. With the option on, a
-- secure player button of EditTime's own sits under the display: click casting, left click to target yourself and
-- right click for your menu work on it like on the Player Frame.
--
-- Blizzard's bars only take mouse movement (TextStatusBar's enableMouseMotion), so clicks pass through them to the
-- button while hovering them still shows their text. The button isn't attached to the display: it's parented to
-- UIParent and placed over it, so nothing protected ever depends on the display's own frames and EditTime and
-- Blizzard can keep laying those out in combat. Protected frames can't be moved or shown in combat, so the button
-- is placed out of combat (changes made in combat wait for it to end) and a secure state driver shows it exactly
-- when Blizzard's Visibility setting shows the display: always, or only in combat.
local _, ns = ...

local Systems, Layouts, Combat = ns.Systems, ns.Layouts, ns.Combat
local L = ns.L

local FIELD = "prdClickCasting"
local SYS = Enum.EditModeSystem or {}
local SETTING = Enum.EditModePersonalResourceDisplaySetting or {}
local VISIBLE = Enum.PersonalResourceDisplayVisibleSetting or {}

local hooksecurefunc, type = hooksecurefunc, type

local button          -- the secure player button, made the first time the option is turned on
local prd             -- the display it covers
local enabled = false
local hooked = false

local function Plain(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

local function IsPRD(system)
	return SYS.PersonalResourceDisplay ~= nil and system.system == SYS.PersonalResourceDisplay
end

local function CreateButton()
	button = CreateFrame("Button", "EditTimePersonalResourceClickFrame", UIParent, "SecureUnitButtonTemplate")
	button:RegisterForClicks("AnyUp")
	button:SetAttribute("unit", "player")
	button:SetAttribute("*type1", "target")
	button:SetAttribute("*type2", "togglemenu")
	button:Hide()
	-- The convention click casting addons (Clique and the like) read to find unit frames.
	ClickCastFrames = ClickCastFrames or {}
	ClickCastFrames[button] = true
end

-- The state driver condition matching PersonalResourceDisplayMixin:UpdateShownState.
local function VisibilityCondition()
	if not enabled or not prd then return "hide" end
	if C_GameRules and C_GameRules.IsPersonalResourceDisplayEnabled
		and not C_GameRules.IsPersonalResourceDisplayEnabled() then
		return "hide"
	end
	local setting = SETTING.VisibleSetting
	local value = setting ~= nil and prd:HasSetting(setting) and prd:GetSettingValue(setting) or VISIBLE.Always
	if value == VISIBLE.InCombat then
		return "[petbattle] hide; [combat] show; hide"
	elseif value == VISIBLE.Always or value == nil then
		return "[petbattle] hide; show"
	end
	return "hide"
end

-- Over the display, in UIParent's coordinates, just under its bars. Out of combat only (Combat.Run).
local function Place()
	if not (button and prd) then return end
	local left, bottom, width, height = prd:GetRect()
	left, bottom, width, height = Plain(left), Plain(bottom), Plain(width), Plain(height)
	if enabled and left and bottom and width and height and width > 0 and height > 0 then
		local scale = prd:GetEffectiveScale() / UIParent:GetEffectiveScale()
		button:ClearAllPoints()
		button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
		button:SetSize(width * scale, height * scale)
		button:SetFrameStrata(prd:GetFrameStrata())
		button:SetFrameLevel(prd:GetFrameLevel())
	end
	RegisterStateDriver(button, "visibility", VisibilityCondition())
end

local function RequestPlace()
	if button then Combat.Run(button, Place, button) end
end

local function Hook()
	if hooked then return end
	hooked = true
	-- Size changes (Bar Width, Match Width, vertical), moves and shows all end up in one of these.
	prd:HookScript("OnSizeChanged", RequestPlace)
	prd:HookScript("OnShow", RequestPlace)
	for _, method in ipairs({ "ApplySystemAnchor", "UpdateSystem", "UpdateSystemSettingVisibleSetting",
		"SetVisibleSetting", "UpdateSystemSettingSize" }) do
		if type(prd[method]) == "function" then hooksecurefunc(prd, method, RequestPlace) end
	end
	EventRegistry:RegisterCallback("EditMode.Exit", RequestPlace, button)
end

local function Refresh()
	for _, frame in ipairs(Systems.GetRegistered()) do
		if IsPRD(frame) then
			prd = frame
			enabled = Layouts.Get(Systems.KeyFor(frame), FIELD) == true
			if enabled and not button then
				if InCombatLockdown() then
					-- Secure buttons can't be made in combat; try again when it ends.
					Combat.Run("EditTimePRDClickCastCreate", ns.RequestRefresh)
					return
				end
				CreateButton()
			end
			if button then
				if enabled then Hook() end
				RequestPlace()
			end
			return
		end
	end
end

ns.RegisterRefresher(Refresh)

ns.RegisterOption({
	kind = "checkbox",
	order = 20,
	appliesTo = IsPRD,
	label = function() return _G.CLICK_CASTING or L.CLICK_CASTING end,
	get = function(system) return Layouts.Get(Systems.KeyFor(system), FIELD) == true end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD, value or nil)
		ns.RequestRefresh()
	end,
})
