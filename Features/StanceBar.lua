-- Current Stance Only (Stance Bar): the bar shows one button, the stance (form, aura, presence) you're in, and
-- clicking it opens a flyout with all of them. Flyout Direction picks which way it opens (up by default).
--
-- Blizzard's stance buttons stay where they are, faded (alpha 0, mouse off), so your stance keybinds keep working
-- through them. EditTime's button is a child of Blizzard's bar, so it shows and hides exactly when the bar does
-- (vehicles, the bar's own visibility setting). Its alpha ignores the bar's.
--
-- The flyout works in combat: opening and closing it happen in secure snippets (SecureHandlerWrapScript), and each
-- stance button inside is a secure "click" button that clicks Blizzard's own stance button for that stance, so the
-- stance changes through StanceBar:Select and CastShapeshiftForm exactly as Blizzard's bar and keybinds do it.
-- Layout and fading only change out of combat. While Edit Mode is
-- open Blizzard's bar is shown as usual so it can be selected and moved.
local _, ns = ...

local Systems, Layouts, Combat = ns.Systems, ns.Layouts, ns.Combat
local L = ns.L

local ipairs, pairs = ipairs, pairs
local InCombatLockdown = InCombatLockdown
local GetNumShapeshiftForms, GetShapeshiftFormInfo = GetNumShapeshiftForms, GetShapeshiftFormInfo

local FIELD_ENABLED, FIELD_DIRECTION = "currentStanceOnly", "flyoutDirection"
local UP, DOWN, LEFT, RIGHT = "UP", "DOWN", "LEFT", "RIGHT"
local FIRST_GAP, GAP = 4, 2 -- from the stance button to the first flyout button, and between flyout buttons

-- near: the side against the previous button; far: the side facing away; ux, uy: the way the flyout grows.
local GROWTH = {
	[UP] = { near = "BOTTOM", far = "TOP", ux = 0, uy = 1 },
	[DOWN] = { near = "TOP", far = "BOTTOM", ux = 0, uy = -1 },
	[RIGHT] = { near = "LEFT", far = "RIGHT", ux = 1, uy = 0 },
	[LEFT] = { near = "RIGHT", far = "LEFT", ux = -1, uy = 0 },
}

local function IsStanceBar(system)
	return StanceBar ~= nil and system == StanceBar
end

local function StanceBarKey()
	return StanceBar and Systems.KeyFor(StanceBar)
end

local function IsEnabled()
	local key = StanceBarKey()
	return key ~= nil and Layouts.Get(key, FIELD_ENABLED) == true
end

local function GetDirection()
	local key = StanceBarKey()
	local direction = key and Layouts.Get(key, FIELD_DIRECTION)
	return GROWTH[direction] and direction or UP
end

local editModeActive = false

-- Cooldowns, as on the totem bars: duration objects when the client has them, plain values otherwise.
local function SetSpellCooldown(cooldown, spellID)
	if not spellID then
		cooldown:Clear()
	elseif C_Spell.GetSpellCooldownDuration and cooldown.SetCooldownFromDurationObject then
		local duration = C_Spell.GetSpellCooldownDuration(spellID)
		if duration then cooldown:SetCooldownFromDurationObject(duration) else cooldown:Clear() end
	else
		local info = C_Spell.GetSpellCooldown(spellID)
		if info and info.isActive and not (issecretvalue and issecretvalue(info.startTime)) then
			cooldown:SetCooldown(info.startTime, info.duration, info.modRate)
		else
			cooldown:Clear()
		end
	end
end

-- Fading Blizzard's buttons ------------------------------------------------------------------------------------------

local fadedMouse = {} -- [frame] = true while EditTime turned its mouse off
local barFaded = false

local function FadeBlizzard()
	if not barFaded then
		StanceBar:SetAlpha(0)
		barFaded = true
	end
	local function MouseOff(frame)
		if not fadedMouse[frame] and frame:IsMouseEnabled() then
			frame:EnableMouse(false)
			fadedMouse[frame] = true
		end
	end
	MouseOff(StanceBar)
	for _, button in ipairs(StanceBar.actionButtons or {}) do
		MouseOff(button)
	end
end

local function RestoreBlizzard()
	if barFaded then
		StanceBar:SetAlpha(1)
		barFaded = false
	end
	for button in pairs(fadedMouse) do
		button:EnableMouse(true)
		fadedMouse[button] = nil
	end
end

-- EditTime's button and flyout ----------------------------------------------------------------------------------------

local main, flyout
local flyoutButtons = {}
local lastForm -- the stance last active, shown (greyed) while none is, e.g. after dying

local function CreateFlyoutButton(index)
	local button = CreateFrame("CheckButton", nil, flyout, "SmallActionButtonTemplate, SecureActionButtonTemplate")
	button:RegisterForClicks("AnyUp")
	button:SetAttribute("useOnKeyDown", false)
	button:SetAttribute("type", "click")
	button:SetScript("OnEnter", function(self)
		GameTooltip_SetDefaultAnchor(GameTooltip, self)
		GameTooltip:SetShapeshift(self.formIndex)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	button:HookScript("PostClick", function(self) self:SetChecked(self.isActive == true) end)
	-- After the stance is cast, close the flyout (a secure snippet, so it also works in combat).
	SecureHandlerWrapScript(button, "OnClick", flyout, "return nil, true", "owner:Hide()")
	flyoutButtons[index] = button
	return button
end

local function UpdateVisuals()
	if not main then return end
	local numForms = GetNumShapeshiftForms() or 0
	-- The active stance as Blizzard's stance bar finds it: the form whose info says it's active.
	local current = 0
	for index = 1, numForms do
		local _, isActive = GetShapeshiftFormInfo(index)
		if isActive == true then
			current = index
			break
		end
	end

	local active = current > 0 and current <= numForms
	if active then
		lastForm = current
	elseif lastForm and lastForm > numForms then
		lastForm = nil
	end
	-- With no stance active, show the last one (or the first) greyed out rather than an empty slot.
	local shown = active and current or lastForm or (numForms > 0 and 1 or nil)

	local texture, _, isCastable, spellID
	if shown then
		texture, _, isCastable, spellID = GetShapeshiftFormInfo(shown)
	end
	main.formIndex = shown
	main.icon:SetTexture(texture)
	main.icon:SetShown(texture ~= nil)
	main.icon:SetDesaturated(not active)
	local shade = (isCastable == false or not active) and 0.4 or 1
	main.icon:SetVertexColor(shade, shade, shade)
	SetSpellCooldown(main.cooldown, spellID)
	main:SetChecked(false)

	for index, button in ipairs(flyoutButtons) do
		if button.formIndex and button.formIndex <= numForms then
			local formTexture, isActive, castable, formSpell = GetShapeshiftFormInfo(button.formIndex)
			button.isActive = isActive
			button.icon:SetTexture(formTexture)
			local shade = castable and 1 or 0.4
			button.icon:SetVertexColor(shade, shade, shade)
			button:SetChecked(isActive == true)
			SetSpellCooldown(button.cooldown, formSpell)
		end
	end
end

local function CreateControls()
	main = CreateFrame("CheckButton", "EditTimeStanceButton", StanceBar, "SecureFrameTemplate, SmallActionButtonTemplate")
	main:SetIgnoreParentAlpha(true)
	main:RegisterForClicks("AnyUp")
	main:Hide()
	main:SetScript("OnEnter", function(self)
		if self.formIndex then
			GameTooltip_SetDefaultAnchor(GameTooltip, self)
			GameTooltip:SetShapeshift(self.formIndex)
			GameTooltip:Show()
		end
	end)
	main:SetScript("OnLeave", function() GameTooltip:Hide() end)
	main:HookScript("PostClick", function(self) self:SetChecked(false) end)

	flyout = CreateFrame("Frame", nil, main, "SecureHandlerBaseTemplate")
	flyout:SetSize(1, 1)
	flyout:SetPoint("CENTER", main, "CENTER")
	flyout:Hide()
	flyout:HookScript("OnShow", UpdateVisuals)

	-- Clicking the stance button opens or closes the flyout. Returning false skips the button's own click.
	SecureHandlerWrapScript(main, "OnClick", flyout, [[
		if owner:IsShown() then owner:Hide() else owner:Show() end
		return false
	]])
end

-- The flyout's arrow on the stance button, pointing the way it opens.
local function UpdateArrow(direction)
	if main.SetPopupDirection and main.Arrow then
		main:SetPopupDirection(direction)
		main.Arrow:Show()
	end
end

-- Out of combat: where the button sits, which stances the flyout holds, and which way it opens.
local function Layout()
	local first = StanceBar.actionButtons and StanceBar.actionButtons[1]
	if not first then return false end

	main:ClearAllPoints()
	main:SetPoint("CENTER", first, "CENTER")
	main:SetScale(first:GetScale())

	local direction = GetDirection()
	local g = GROWTH[direction]
	local numForms = GetNumShapeshiftForms() or 0
	numForms = math.min(numForms, #StanceBar.actionButtons)
	local previous = main
	for index = 1, numForms do
		local button = flyoutButtons[index] or CreateFlyoutButton(index)
		button.formIndex = index
		-- Blizzard's stance button for this stance; clicking it runs StanceBar:Select(index).
		button:SetAttribute("clickbutton", StanceBar.actionButtons[index])
		button:ClearAllPoints()
		local gap = index == 1 and FIRST_GAP or GAP
		button:SetPoint(g.near, previous, g.far, g.ux * gap, g.uy * gap)
		button:Show()
		previous = button
	end
	for index = numForms + 1, #flyoutButtons do
		flyoutButtons[index].formIndex = nil
		flyoutButtons[index]:Hide()
	end

	UpdateArrow(direction)
	return numForms > 0
end

local function Apply()
	if not StanceBar then return end
	if not main then CreateControls() end

	Combat.Run(main, function()
		if IsEnabled() and not editModeActive and Layout() then
			FadeBlizzard()
			main:Show()
			UpdateVisuals()
		else
			flyout:Hide()
			main:Hide()
			RestoreBlizzard()
		end
	end)
end

ns.RegisterRefresher(Apply)

ns.OnReady(function()
	if not StanceBar then return end
	local manager = EditModeManagerFrame
	editModeActive = manager and manager.IsEditModeActive and manager:IsEditModeActive() or false
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		editModeActive = true
		Apply()
	end, "EditTimeStanceBar")
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		editModeActive = false
		Apply()
	end, "EditTimeStanceBar")

	local events = CreateFrame("Frame")
	for _, event in ipairs({ "UPDATE_SHAPESHIFT_FORMS", "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_USABLE",
		"UPDATE_SHAPESHIFT_COOLDOWN", "SPELL_UPDATE_COOLDOWN", "PLAYER_ENTERING_WORLD" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function(_, event)
		if not (main and main:IsShown()) and event ~= "UPDATE_SHAPESHIFT_FORMS" and event ~= "PLAYER_ENTERING_WORLD" then
			return
		end
		if event == "UPDATE_SHAPESHIFT_FORMS" or event == "PLAYER_ENTERING_WORLD" then
			Apply() -- the list of stances changed (learned, spec): out of combat, or right after it
		else
			UpdateVisuals()
		end
	end)
end)

-- Options --------------------------------------------------------------------------------------------------------

ns.RegisterOption({
	kind = "checkbox",
	order = 10,
	appliesTo = IsStanceBar,
	label = function() return L.CURRENT_STANCE_ONLY end,
	get = function(system) return Layouts.Get(Systems.KeyFor(system), FIELD_ENABLED) == true end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD_ENABLED, value or nil)
		ns.RequestRefresh()
	end,
})

local function DirectionText(direction)
	return _G["HUD_EDIT_MODE_SETTING_BAGS_DIRECTION_" .. direction] or L["DIRECTION_" .. direction]
end

ns.RegisterOption({
	kind = "dropdown",
	order = 11,
	appliesTo = function(system)
		return IsStanceBar(system) and Layouts.Get(Systems.KeyFor(system), FIELD_ENABLED) == true
	end,
	label = function() return L.FLYOUT_DIRECTION end,
	get = function() return GetDirection() end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD_DIRECTION, value ~= UP and value or nil)
		ns.RequestRefresh()
	end,
	choices = function()
		local list = {}
		for _, direction in ipairs({ UP, DOWN, LEFT, RIGHT }) do
			list[#list + 1] = { value = direction, text = DirectionText(direction) }
		end
		return list
	end,
})
