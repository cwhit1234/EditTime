-- Separate Call Bars (Totem Bar, Shaman): two more totem bars beside Blizzard's, so each Call of the Elements /
-- Spirits / Ancestors set can be on screen at once. Blizzard's bar stays exactly as it is and is bar 1.
--
-- Each EditTime bar works like Blizzard's: a Call button (hover it for the arrow that picks which Call the bar
-- shows), the four totem slots of that Call (hover a slot for the arrow that picks its totem), and Totemic Recall.
-- The bars are movers (UI/Movers.lua), so they snap to the grid and to other frames in Edit Mode.
--
-- Orientation and Flyout Direction, for Blizzard's bar and EditTime's: horizontal (pickers open up or down) or
-- vertical (pickers open left or right). On Blizzard's bar EditTime re-anchors its buttons out of combat, after
-- each MultiCastActionBarFrame_Update, using the same anchor points Blizzard sets so the two never fight. Its
-- pickers aren't protected, so they're turned right after Blizzard opens them, even in combat.
--
-- Safety: nothing of Blizzard's bar is touched. The buttons are EditTime's own secure buttons, built from
-- ActionButtonTemplate + SecureActionButtonTemplate. The secure template goes last: ActionButtonTemplate brings in
-- FlyoutButtonTemplate's OnClick, and of two templates with the same script, the later one wins.
--   * totem slots use the "action" type on the same multi-cast action slots Blizzard's bar uses,
--   * Call and Recall use the "spell" type,
--   * the totem picker uses Blizzard's secure "multispell" type, which calls SetMultiCastSpell securely.
-- Layout, attributes and showing the pickers only happen out of combat. In combat the bars keep working, and a
-- secure state driver hides them in vehicles, like Blizzard's bar.
local _, ns = ...

local Systems, Layouts, Movers, Combat = ns.Systems, ns.Layouts, ns.Movers, ns.Combat
local L = ns.L

local ipairs, type, select, wipe = ipairs, type, select, wipe
local InCombatLockdown = InCombatLockdown

local SYS = Enum.EditModeSystem or {}
local FIELD_ENABLED = "separateCallBars"
local FIELD_ORIENTATION, FIELD_DIRECTION = "orientation", "flyoutDirection"

local BAR_WIDTH, BAR_HEIGHT = 230, 38
local BUTTON_SIZE, BUTTON_GAP, FIRST_X = 30, 8, 3
local FLYOUT_BUTTON_SIZE, FLYOUT_FIRST_OFFSET, FLYOUT_OFFSET = 24, 4, 2
local NUM_SLOTS = 4
local VISIBILITY = "[petbattle][overridebar][vehicleui][possessbar] hide; show"
local TOTEM_TEXTURE = "Interface\\Buttons\\UI-TotemBar"

-- Texture coordinates of Interface\Buttons\UI-TotemBar, as Blizzard's MultiCastActionBarFrame.lua uses them.
local function Coords(left, right, top, bottom)
	return { left / 128, right / 128, top / 256, bottom / 256 }
end

local EARTH, FIRE, WATER, AIR = EARTH_TOTEM_SLOT or 2, FIRE_TOTEM_SLOT or 1, WATER_TOTEM_SLOT or 3, AIR_TOTEM_SLOT or 4

local SLOT_EMPTY = {
	[EARTH] = Coords(66, 96, 3, 33), [FIRE] = Coords(67, 97, 100, 130),
	[WATER] = Coords(39, 69, 209, 239), [AIR] = Coords(66, 96, 36, 66),
}
local SLOT_OVERLAY = {
	[EARTH] = Coords(1, 35, 172, 206), [FIRE] = Coords(36, 70, 172, 206),
	[WATER] = Coords(1, 35, 207, 240), [AIR] = Coords(36, 70, 137, 171),
}
local OPEN_ARROW = {
	summon = Coords(99, 127, 84, 102), [EARTH] = Coords(99, 127, 160, 178), [FIRE] = Coords(99, 127, 122, 140),
	[WATER] = Coords(99, 127, 199, 217), [AIR] = Coords(99, 127, 237, 255),
}
local CLOSE_ARROW = {
	summon = Coords(99, 127, 65, 83), [EARTH] = Coords(99, 127, 141, 159), [FIRE] = Coords(99, 127, 103, 121),
	[WATER] = Coords(99, 127, 180, 198), [AIR] = Coords(99, 127, 218, 236),
}
local FLYOUT_TOP = {
	summon = Coords(33, 65, 1, 23), [EARTH] = Coords(0, 32, 46, 68), [FIRE] = Coords(33, 65, 46, 68),
	[WATER] = Coords(0, 32, 1, 23), [AIR] = Coords(0, 32, 91, 113),
}
local FLYOUT_MIDDLE = {
	summon = Coords(33, 65, 23, 43), [EARTH] = Coords(0, 32, 68, 88), [FIRE] = Coords(33, 65, 68, 88),
	[WATER] = Coords(0, 32, 23, 43), [AIR] = Coords(0, 32, 113, 133),
}
local SPELL_BUTTON_BORDER = { 0.0078125, 0.2734375, 0.53515625, 0.66796875 }
local ARROW_HIGHLIGHT = { 0.5625, 0.71875, 0.34375, 0.3828125 }
local CLOSE_HIGHLIGHT = { 0.5625, 0.71875, 0.26953125, 0.30859375 }

local function SetCoords(texture, coords)
	texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
end

-- Orientation and picker direction -------------------------------------------------------------------------------

local HORIZONTAL, VERTICAL = "HORIZONTAL", "VERTICAL"
local UP, DOWN, LEFT, RIGHT = "UP", "DOWN", "LEFT", "RIGHT"
local DIRECTIONS = { [HORIZONTAL] = { UP, DOWN }, [VERTICAL] = { RIGHT, LEFT } } -- first is the default

local function ValidDirection(orientation, direction)
	local list = DIRECTIONS[orientation] or DIRECTIONS[HORIZONTAL]
	if direction == list[1] or direction == list[2] then return direction end
	return list[1]
end

-- near: the picker's side against its button; far: its open end; ux, uy: the way it grows.
local GROWTH = {
	[UP] = { near = "BOTTOM", far = "TOP", ux = 0, uy = 1 },
	[DOWN] = { near = "TOP", far = "BOTTOM", ux = 0, uy = -1 },
	[RIGHT] = { near = "LEFT", far = "RIGHT", ux = 1, uy = 0 },
	[LEFT] = { near = "RIGHT", far = "LEFT", ux = -1, uy = 0 },
}

-- Sizes along the way the picker grows, and across it.
local function SetAxisSize(region, along, across, direction)
	if direction == UP or direction == DOWN then
		region:SetSize(across, along)
	else
		region:SetSize(along, across)
	end
end

-- The totem bar art points up. This turns it to point toward `direction`.
local function SetTurnedCoords(texture, coords, direction)
	local l, r, t, b = coords[1], coords[2], coords[3], coords[4]
	if direction == DOWN then
		texture:SetTexCoord(l, b, l, t, r, b, r, t)
	elseif direction == RIGHT then
		texture:SetTexCoord(l, b, r, b, l, t, r, t)
	elseif direction == LEFT then
		texture:SetTexCoord(r, t, l, t, r, b, l, b)
	else
		texture:SetTexCoord(l, r, t, b)
	end
end

-- Lays out a picker, Blizzard's (MultiCastFlyoutFrame) or EditTime's, growing from `target` toward `direction`.
-- Up is exactly Blizzard's own layout (MultiCastActionBarFrame.xml and MultiCastFlyoutFrame_LoadSlotSpells).
local function LayoutFlyout(frame, target, top, middle, close, buttons, count, key, direction)
	local g = GROWTH[direction]
	local length = 0
	for index = 1, count do
		local button = buttons[index]
		local gap = index == 1 and FLYOUT_FIRST_OFFSET or FLYOUT_OFFSET
		button:ClearAllPoints()
		if index == 1 then
			button:SetPoint(g.near, frame, g.near, g.ux * gap, g.uy * gap)
		else
			button:SetPoint(g.near, buttons[index - 1], g.far, g.ux * gap, g.uy * gap)
		end
		length = length + gap + FLYOUT_BUTTON_SIZE
	end
	SetAxisSize(frame, length + 2 + 18, 32, direction)
	frame:ClearAllPoints()
	frame:SetPoint(g.near, target, g.far)

	SetAxisSize(top, 20, 32, direction)
	top:ClearAllPoints()
	top:SetPoint(g.far, frame, g.far, -g.ux * 10, -g.uy * 10)
	SetTurnedCoords(top, FLYOUT_TOP[key], direction)

	SetAxisSize(middle, 20, 32, direction)
	middle:ClearAllPoints()
	middle:SetPoint(g.far, top, g.near)
	middle:SetPoint(g.near, frame, g.near)
	SetTurnedCoords(middle, FLYOUT_MIDDLE[key], direction)

	SetAxisSize(close, 18, 28, direction)
	close:ClearAllPoints()
	close:SetPoint(g.far, frame, g.far)
	SetTurnedCoords(close:GetNormalTexture(), CLOSE_ARROW[key], direction)
	local highlight = close:GetHighlightTexture()
	if highlight then
		SetAxisSize(highlight, 11, 20, direction)
		SetTurnedCoords(highlight, CLOSE_HIGHLIGHT, direction)
	end
end

-- The arrow that opens a picker, on the side the picker opens to.
local function LayoutArrow(arrow, target, coords, direction)
	local g = GROWTH[direction]
	SetAxisSize(arrow, 18, 28, direction)
	arrow:ClearAllPoints()
	arrow:SetPoint(g.near, target, g.far)
	SetTurnedCoords(arrow:GetNormalTexture(), coords, direction)
	local highlight = arrow:GetHighlightTexture()
	if highlight then
		SetAxisSize(highlight, 11, 20, direction)
		SetTurnedCoords(highlight, ARROW_HIGHLIGHT, direction)
	end
end

-- Game data ------------------------------------------------------------------------------------------------------

local function IsShaman()
	local _, class = UnitClass("player")
	return class == "SHAMAN"
end

local function IsKnown(spellID)
	return spellID ~= nil and C_SpellBook and C_SpellBook.IsSpellInSpellBook
		and C_SpellBook.IsSpellInSpellBook(spellID, Enum.SpellBookSpellBank.Player, false) or false
end

local function CallSpell(page)
	local spells = TOTEM_MULTI_CAST_SUMMON_SPELLS
	local spellID = spells and spells[page]
	return IsKnown(spellID) and spellID or nil
end

local function RecallSpell()
	local spells = TOTEM_MULTI_CAST_RECALL_SPELLS
	local spellID = spells and spells[1]
	return IsKnown(spellID) and spellID or nil
end

local function NumPages()
	return NUM_MULTI_CAST_PAGES or 3
end

local function HasAnyCall()
	for page = 1, NumPages() do
		if CallSpell(page) then return true end
	end
	return false
end

-- The action slot Blizzard's bar uses for this Call (page) and totem slot (SecureActionButtonMixin:CalculateAction).
local function ActionSlot(page, slot)
	local barIndex = C_ActionBar and C_ActionBar.GetMultiCastBarIndex and C_ActionBar.GetMultiCastBarIndex()
	if type(barIndex) ~= "number" then return nil end
	local perBar = NUM_ACTIONBAR_BUTTONS or 12
	local perPage = NUM_MULTI_CAST_BUTTONS_PER_PAGE or 4
	return (barIndex - 1) * perBar + (page - 1) * perPage + slot
end

local function Plain(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

-- The totem slots Blizzard's bar shows, in its order (MultiCastActionBarFrame_Update).
local function ActiveSlots(list)
	wipe(list)
	for _, slot in ipairs(SHAMAN_TOTEM_PRIORITIES or { EARTH, FIRE, WATER, AIR }) do
		local haveTotem = Plain(GetTotemInfo(slot))
		if haveTotem ~= false and GetMultiCastTotemSpells and select("#", GetMultiCastTotemSpells(slot)) > 0 then
			list[#list + 1] = slot
		end
	end
	return list
end

local function SetCooldownForAction(cooldown, action)
	if C_ActionBar.GetActionCooldownDuration and cooldown.SetCooldownFromDurationObject then
		local duration = C_ActionBar.GetActionCooldownDuration(action)
		if duration then cooldown:SetCooldownFromDurationObject(duration) else cooldown:Clear() end
		return
	end
	local info = C_ActionBar.GetActionCooldown(action)
	if info and info.isActive and not (issecretvalue and issecretvalue(info.startTime)) then
		cooldown:SetCooldown(info.startTime, info.duration, info.modRate)
	else
		cooldown:Clear()
	end
end

local function SetCooldownForSpell(cooldown, spellID)
	if C_Spell.GetSpellCooldownDuration and cooldown.SetCooldownFromDurationObject then
		local duration = C_Spell.GetSpellCooldownDuration(spellID)
		if duration then cooldown:SetCooldownFromDurationObject(duration) else cooldown:Clear() end
		return
	end
	local info = C_Spell.GetSpellCooldown(spellID)
	if info and info.isActive and not (issecretvalue and issecretvalue(info.startTime)) then
		cooldown:SetCooldown(info.startTime, info.duration, info.modRate)
	else
		cooldown:Clear()
	end
end

-- Settings -------------------------------------------------------------------------------------------------------

local function TotemBarSystem()
	for _, system in ipairs(Systems.GetRegistered()) do
		if SYS.TotemActionBar ~= nil and system.system == SYS.TotemActionBar then return system end
	end
	return nil
end

local function IsEnabled()
	local system = TotemBarSystem()
	return system ~= nil and Layouts.Get(Systems.KeyFor(system), FIELD_ENABLED) == true
end

-- Picker (flyout) and its open arrow, shared by EditTime's bars ----------------------------------------------------

local flyout, openArrow
local flyoutButtons = {}

local function HideFlyout()
	if flyout and flyout:IsShown() and not InCombatLockdown() then
		flyout:Hide()
	end
	if openArrow then openArrow:Hide() end
end

local function CreateFlyoutButton(index)
	local button = CreateFrame("CheckButton", nil, flyout, "SecureActionButtonTemplate")
	button:SetSize(FLYOUT_BUTTON_SIZE, FLYOUT_BUTTON_SIZE)
	button:RegisterForClicks("AnyUp")
	button:SetAttribute("useOnKeyDown", false)
	button.icon = button:CreateTexture(nil, "BACKGROUND")
	button.icon:SetAllPoints()
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	button:SetScript("OnEnter", function(self)
		GameTooltip_SetDefaultAnchor(GameTooltip, self)
		if self.spellID and self.spellID > 0 then
			GameTooltip:SetSpellByID(self.spellID, false, true)
		else
			GameTooltip:SetText(MULTI_CAST_TOOLTIP_NO_TOTEM or NONE, HIGHLIGHT_FONT_COLOR:GetRGB())
		end
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- After the secure click (the totem change itself, for slots): pick the Call, then close.
	button:SetScript("PostClick", function(self)
		self:SetChecked(false)
		if flyout.kind == "summon" and flyout.bar and self.page then
			flyout.bar:SetPage(self.page)
		end
		HideFlyout()
	end)
	flyoutButtons[index] = button
	return button
end

local function CreateFlyout()
	flyout = CreateFrame("Frame", nil, UIParent)
	flyout:SetSize(32, 30)
	flyout:SetFrameStrata("DIALOG")
	flyout:Hide()

	flyout.top = flyout:CreateTexture(nil, "BACKGROUND")
	flyout.top:SetTexture(TOTEM_TEXTURE)
	flyout.top:SetSize(32, 20)
	flyout.top:SetPoint("TOP", 0, -10)
	flyout.middle = flyout:CreateTexture(nil, "BACKGROUND")
	flyout.middle:SetTexture(TOTEM_TEXTURE)
	flyout.middle:SetSize(32, 20)
	flyout.middle:SetPoint("TOP", flyout.top, "BOTTOM")
	flyout.middle:SetPoint("BOTTOM")

	local function ArrowHighlight(button)
		button:SetHighlightTexture(TOTEM_TEXTURE, "ADD")
		local highlight = button:GetHighlightTexture()
		highlight:ClearAllPoints()
		highlight:SetPoint("CENTER")
	end

	local close = CreateFrame("Button", nil, flyout)
	close:SetSize(28, 18)
	close:SetPoint("TOP")
	close:SetNormalTexture(TOTEM_TEXTURE)
	ArrowHighlight(close)
	close:SetScript("OnClick", HideFlyout)
	flyout.close = close

	openArrow = CreateFrame("Button", nil, UIParent)
	openArrow:SetSize(28, 18)
	openArrow:SetFrameStrata("DIALOG")
	openArrow:SetNormalTexture(TOTEM_TEXTURE)
	ArrowHighlight(openArrow)
	openArrow:Hide()
	openArrow:SetScript("OnLeave", function(self)
		if not (self.target and self.target:IsMouseOver()) then self:Hide() end
	end)
end

-- Opens the picker above `target`: kind "summon" lists the known Calls, otherwise `kind` is a totem slot.
local function OpenFlyout(bar, kind, target)
	if InCombatLockdown() then return end
	local entries = {}
	local slotAction
	if kind == "summon" then
		for page = 1, NumPages() do
			local spellID = CallSpell(page)
			if spellID then entries[#entries + 1] = { spellID = spellID, page = page } end
		end
	else
		slotAction = ActionSlot(bar.page, kind)
		if not slotAction then return end
		entries[1] = { spellID = 0 }
		for i = 1, select("#", GetMultiCastTotemSpells(kind)) do
			entries[#entries + 1] = { spellID = (select(i, GetMultiCastTotemSpells(kind))) }
		end
	end
	if #entries == 0 then return end

	for index, entry in ipairs(entries) do
		local button = flyoutButtons[index] or CreateFlyoutButton(index)
		button.spellID, button.page = entry.spellID, entry.page
		if kind == "summon" then
			button:SetAttribute("type", nil)
			button.icon:SetTexture(C_Spell.GetSpellTexture(entry.spellID))
			button.icon:SetTexCoord(0, 1, 0, 1)
		else
			button:SetAttribute("type", "multispell")
			button:SetAttribute("action", slotAction)
			button:SetAttribute("spell", entry.spellID)
			if entry.spellID == 0 then
				button.icon:SetTexture(TOTEM_TEXTURE)
				SetCoords(button.icon, SLOT_EMPTY[kind])
			else
				button.icon:SetTexture(C_Spell.GetSpellTexture(entry.spellID))
				button.icon:SetTexCoord(0, 1, 0, 1)
			end
		end
		button:Show()
	end
	for index = #entries + 1, #flyoutButtons do
		flyoutButtons[index]:Hide()
	end

	local key = kind == "summon" and "summon" or kind
	flyout.kind, flyout.bar, flyout.target = kind, bar, target
	LayoutFlyout(flyout, target, flyout.top, flyout.middle, flyout.close, flyoutButtons, #entries, key, bar.direction)
	flyout:Show()
	openArrow:Hide()
end

local function ShowOpenArrow(bar, kind, target)
	if InCombatLockdown() or (flyout:IsShown() and flyout.target == target) then return end
	LayoutArrow(openArrow, target, OPEN_ARROW[kind == "summon" and "summon" or kind], bar.direction)
	openArrow.target = target
	openArrow:SetScript("OnClick", function()
		if flyout:IsShown() and flyout.target == target then
			HideFlyout()
		else
			OpenFlyout(bar, kind, target)
		end
	end)
	openArrow:Show()
end

local function HideOpenArrow(target)
	if openArrow:IsShown() and openArrow.target == target and not openArrow:IsMouseOver() then
		openArrow:Hide()
	end
end

-- Bars -----------------------------------------------------------------------------------------------------------

local function StyleButton(button)
	button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
	for _, key in ipairs({ "NormalTexture", "PushedTexture", "HighlightTexture", "CheckedTexture",
		"NewActionTexture", "SpellHighlightTexture", "Border", "Flash" }) do
		local texture = button[key]
		if texture and texture.SetSize then texture:SetSize(BUTTON_SIZE, BUTTON_SIZE) end
	end
	if button.Arrow then button.Arrow:Hide() end
	button:RegisterForClicks("AnyUp")
	button:SetAttribute("useOnKeyDown", false)
	-- A CheckButton checks itself when clicked; Blizzard's action buttons undo that in UpdateState.
	button:HookScript("PostClick", function(b) b:SetChecked(false) end)
end

local function AddOverlay(button, coords)
	local overlay = button:CreateTexture(nil, "OVERLAY")
	overlay:SetTexture(TOTEM_TEXTURE)
	overlay:SetSize(34, 34)
	overlay:SetPoint("CENTER")
	SetCoords(overlay, coords)
	return overlay
end

local Bar = {}

function Bar:CreateSpellButton(isSummon)
	local button = CreateFrame("CheckButton", nil, self.frame, "ActionButtonTemplate, SecureActionButtonTemplate")
	StyleButton(button)
	AddOverlay(button, SPELL_BUTTON_BORDER)
	button:SetAttribute("type", "spell")
	button:HookScript("OnEnter", function(b)
		if b.spellID then
			GameTooltip_SetDefaultAnchor(GameTooltip, b)
			GameTooltip:SetSpellByID(b.spellID, false, true)
			GameTooltip:Show()
		end
		if isSummon then ShowOpenArrow(self, "summon", b) end
	end)
	button:HookScript("OnLeave", function(b)
		GameTooltip:Hide()
		if isSummon then HideOpenArrow(b) end
	end)
	return button
end

function Bar:CreateSlot(index)
	local holder = CreateFrame("Frame", nil, self.frame)
	holder:SetSize(BUTTON_SIZE, BUTTON_SIZE)
	holder.background = holder:CreateTexture(nil, "BACKGROUND")
	holder.background:SetTexture(TOTEM_TEXTURE)
	holder.background:SetAllPoints()

	local button = CreateFrame("CheckButton", nil, self.frame, "ActionButtonTemplate, SecureActionButtonTemplate")
	StyleButton(button)
	button:SetAllPoints(holder)
	button:SetAttribute("type", "action")
	button.overlay = AddOverlay(button, SLOT_OVERLAY[EARTH])
	button:HookScript("OnEnter", function(b)
		if b.action then
			GameTooltip_SetDefaultAnchor(GameTooltip, b)
			GameTooltip:SetAction(b.action)
			GameTooltip:Show()
		end
		if b.slot then ShowOpenArrow(self, b.slot, b) end
	end)
	button:HookScript("OnLeave", function(b)
		GameTooltip:Hide()
		HideOpenArrow(b)
	end)
	holder.button = button
	self.slots[index] = holder
	return holder
end

local function NewBar(index)
	local bar = setmetatable({ index = index, slots = {}, activeSlots = {} }, { __index = Bar })
	local frame = CreateFrame("Frame", "EditTimeTotemBar" .. index, UIParent)
	frame:SetSize(BAR_WIDTH, BAR_HEIGHT)
	frame:Hide()
	bar.frame = frame

	bar.summon = bar:CreateSpellButton(true)
	bar.recall = bar:CreateSpellButton(false)
	for slotIndex = 1, NUM_SLOTS do bar:CreateSlot(slotIndex) end
	return bar
end

-- The Call this bar shows (saved per layout). Bar 2 starts on the second Call, bar 3 on the third.
function Bar:GetPage()
	local page = Movers.Get(self.def, "page")
	return type(page) == "number" and page or self.index
end

function Bar:SetPage(page)
	Movers.Set(self.def, "page", page ~= self.index and page or nil)
	ns.RequestRefresh()
end

function Bar:GetOrientation()
	return Movers.Get(self.def, FIELD_ORIENTATION) == VERTICAL and VERTICAL or HORIZONTAL
end

function Bar:GetDirection()
	return ValidDirection(self:GetOrientation(), Movers.Get(self.def, FIELD_DIRECTION))
end

-- Out of combat: buttons, attributes and whether the bar is shown.
function Bar:Layout()
	local frame = self.frame
	self.page = self:GetPage()
	self.direction = self:GetDirection()
	local vertical = self:GetOrientation() == VERTICAL
	local callSpell = CallSpell(self.page)
	local slots = ActiveSlots(self.activeSlots)
	local show = IsEnabled() and callSpell ~= nil and #slots > 0

	if not show then
		UnregisterStateDriver(frame, "visibility")
		frame:Hide()
		return
	end

	-- Call, the totem slots, then Recall: left to right, or top to bottom.
	local offset = FIRST_X
	local function Place(region)
		region:ClearAllPoints()
		if vertical then
			region:SetPoint("TOPLEFT", frame, "TOPLEFT", (BAR_HEIGHT - BUTTON_SIZE) / 2, -offset)
		else
			region:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", offset, 3)
		end
		offset = offset + BUTTON_SIZE + BUTTON_GAP
	end

	if vertical then frame:SetSize(BAR_HEIGHT, BAR_WIDTH) else frame:SetSize(BAR_WIDTH, BAR_HEIGHT) end

	self.summon.spellID = callSpell
	self.summon:SetAttribute("spell", callSpell)
	self.summon.icon:SetTexture(C_Spell.GetSpellTexture(callSpell))
	Place(self.summon)
	self.summon:Show()

	local last
	for index, holder in ipairs(self.slots) do
		local slot = slots[index]
		local button = holder.button
		if slot then
			local action = ActionSlot(self.page, slot)
			button.slot, button.action = slot, action
			button:SetAttribute("action", action)
			SetCoords(holder.background, SLOT_EMPTY[slot])
			SetCoords(button.overlay, SLOT_OVERLAY[slot])
			Place(holder)
			holder:Show()
			button:Show()
			last = holder
		else
			button.slot, button.action = nil, nil
			holder:Hide()
			button:Hide()
		end
	end

	local recallSpell = RecallSpell()
	self.recall.spellID = recallSpell
	if recallSpell and last then
		self.recall:SetAttribute("spell", recallSpell)
		self.recall.icon:SetTexture(C_Spell.GetSpellTexture(recallSpell))
		Place(self.recall)
		self.recall:Show()
	else
		self.recall:Hide()
	end

	RegisterStateDriver(frame, "visibility", VISIBILITY)
	self:UpdateVisuals()
end

-- Icons and cooldowns: plain widget calls, fine in combat.
function Bar:UpdateVisuals()
	for _, holder in ipairs(self.slots) do
		local button = holder.button
		if button.action then
			local texture = C_ActionBar.GetActionTexture(button.action)
			button.icon:SetTexture(texture)
			button.icon:SetShown(texture ~= nil)
			SetCooldownForAction(button.cooldown, button.action)
		end
	end
	if self.summon.spellID then SetCooldownForSpell(self.summon.cooldown, self.summon.spellID) end
	if self.recall.spellID then SetCooldownForSpell(self.recall.cooldown, self.recall.spellID) end
end

-- Layout options -------------------------------------------------------------------------------------------------
-- Orientation and Flyout Direction rows, for Blizzard's bar (system settings) and EditTime's (mover dialog).
-- get(context, field) / set(context, field, value) read and store the setting.

function ns.TotemLayoutOptions(get, set, order, appliesTo)
	local function Orientation(context)
		return get(context, FIELD_ORIENTATION) == VERTICAL and VERTICAL or HORIZONTAL
	end
	local function DirectionText(direction)
		return _G["HUD_EDIT_MODE_SETTING_BAGS_DIRECTION_" .. direction] or L["DIRECTION_" .. direction]
	end
	return {
		{
			kind = "dropdown",
			order = order,
			appliesTo = appliesTo,
			label = function() return _G.HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION or L.ORIENTATION end,
			get = Orientation,
			set = function(context, value)
				set(context, FIELD_ORIENTATION, value == VERTICAL and VERTICAL or nil)
				ns.RequestRefresh()
			end,
			choices = function()
				return {
					{ value = HORIZONTAL, text = _G.HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_HORIZONTAL or L.HORIZONTAL },
					{ value = VERTICAL, text = _G.HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_VERTICAL or L.VERTICAL },
				}
			end,
		},
		{
			kind = "dropdown",
			order = order and order + 1,
			appliesTo = appliesTo,
			label = function() return L.FLYOUT_DIRECTION end,
			get = function(context)
				return ValidDirection(Orientation(context), get(context, FIELD_DIRECTION))
			end,
			set = function(context, value)
				local default = DIRECTIONS[Orientation(context)][1]
				set(context, FIELD_DIRECTION, value ~= default and value or nil)
				ns.RequestRefresh()
			end,
			choices = function(context)
				local list = DIRECTIONS[Orientation(context)]
				return {
					{ value = list[1], text = DirectionText(list[1]) },
					{ value = list[2], text = DirectionText(list[2]) },
				}
			end,
		},
	}
end

-- Placement ------------------------------------------------------------------------------------------------------

local bars = {}

local function ToUIParent(region)
	return region:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

-- Blizzard's bar is bar 1; by default bar 2 sits right above it and bar 3 above that.
local function PlaceDefault(bar)
	local frame = bar.frame
	frame:ClearAllPoints()
	if MultiCastActionBarFrame then
		frame:SetPoint("BOTTOMLEFT", MultiCastActionBarFrame, "TOPLEFT", 0, (bar.index - 2) * (BAR_HEIGHT + 2) + 2)
	else
		frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 200 + (bar.index - 2) * (BAR_HEIGHT + 2))
	end
end

local function PlaceAt(bar, x, y)
	bar.frame:ClearAllPoints()
	bar.frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
end

local function Refresh()
	for _, bar in ipairs(bars) do
		Combat.Run(bar, function() bar:Layout() end)
	end
end

local function UpdateAllVisuals()
	for _, bar in ipairs(bars) do
		if bar.frame:IsShown() then bar:UpdateVisuals() end
	end
end

local function RegisterBar(index, label)
	local bar = NewBar(index)
	bars[#bars + 1] = bar

	bar.def = {
		key = "totembar" .. index,
		label = label,
		isAvailable = function()
			return IsShaman() and IsEnabled() and HasAnyCall()
		end,
		anchorBox = function(box)
			box:ClearAllPoints()
			box:SetAllPoints(bar.frame)
		end,
		onDrag = function(box)
			local s = ToUIParent(box)
			local left, bottom = box:GetLeft(), box:GetBottom()
			if not (left and bottom) then return nil end
			local x, y = left * s, bottom * s
			if not InCombatLockdown() then PlaceAt(bar, x, y) end
			return { x = x, y = y }
		end,
		apply = function(pos)
			if pos then PlaceAt(bar, pos.x, pos.y) else PlaceDefault(bar) end
		end,
	}
	bar.def.options = ns.TotemLayoutOptions(
		function(_, field) return Movers.Get(bar.def, field) end,
		function(_, field, value) Movers.Set(bar.def, field, value) end)
	Movers.Register(bar.def)
end

-- Blizzard's bar ---------------------------------------------------------------------------------------------------

local function BlizzardSetting(field)
	local system = TotemBarSystem()
	return system and Layouts.Get(Systems.KeyFor(system), field)
end

local function BlizzardOrientation()
	return BlizzardSetting(FIELD_ORIENTATION) == VERTICAL and VERTICAL or HORIZONTAL
end

local function BlizzardDirection()
	return ValidDirection(BlizzardOrientation(), BlizzardSetting(FIELD_DIRECTION))
end

local blizzardVertical = false -- the layout EditTime last gave Blizzard's bar
local flyoutTurned, arrowTurned = false, false

-- Re-anchors Blizzard's bar (out of combat). The first slot and the pages keep Blizzard's BOTTOMLEFT point and
-- Recall its LEFT point, the ones MultiCastSummonSpellButton_Update and MultiCastRecallSpellButton_Update set
-- again, so Blizzard's update moves them rather than stretching them. Horizontal is exactly Blizzard's layout.
local function LayoutBlizzardBar(vertical)
	local bar, summon, recall = MultiCastActionBarFrame, MultiCastSummonSpellButton, MultiCastRecallSpellButton
	if not (bar and summon and recall and MultiCastSlotButton1) then return end
	local perPage = NUM_MULTI_CAST_BUTTONS_PER_PAGE or 4
	local pageLength = perPage * BUTTON_SIZE + (perPage - 1) * BUTTON_GAP
	local first = summon:IsShown() and (summon:GetWidth() + BUTTON_GAP + FIRST_X) or FIRST_X
	local inset = (BAR_HEIGHT - BUTTON_SIZE) / 2

	if vertical then
		bar:SetSize(BAR_HEIGHT, BAR_WIDTH)
	else
		bar:SetSize(BAR_WIDTH, BAR_HEIGHT)
	end

	summon:ClearAllPoints()
	if vertical then
		summon:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", inset, BAR_WIDTH - FIRST_X - BUTTON_SIZE)
	else
		summon:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", FIRST_X, 3)
	end

	local function PlaceFirst(region, length)
		region:ClearAllPoints()
		if vertical then
			region:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", inset, BAR_WIDTH - first - length)
		else
			region:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", first, 3)
		end
	end
	local function PlaceAfter(region, previous)
		region:ClearAllPoints()
		if vertical then
			region:SetPoint("TOP", previous, "BOTTOM", 0, -BUTTON_GAP)
		else
			region:SetPoint("LEFT", previous, "RIGHT", BUTTON_GAP, 0)
		end
	end

	for i = 1, perPage do
		local slotButton = _G["MultiCastSlotButton" .. i]
		if slotButton then
			if i == 1 then
				PlaceFirst(slotButton, BUTTON_SIZE)
			else
				PlaceAfter(slotButton, _G["MultiCastSlotButton" .. (i - 1)])
			end
		end
	end

	for page = 1, NumPages() do
		local pageFrame = _G["MultiCastActionPage" .. page]
		if pageFrame then
			if vertical then
				pageFrame:SetSize(BUTTON_SIZE, pageLength)
			else
				pageFrame:SetSize(pageLength, BUTTON_SIZE)
			end
			PlaceFirst(pageFrame, pageLength)
			for i = 1, perPage do
				local button = _G["MultiCastActionButton" .. ((page - 1) * perPage + i)]
				if button then
					if i == 1 then
						local point = vertical and "TOP" or "LEFT"
						button:ClearAllPoints()
						button:SetPoint(point, pageFrame, point, 0, 0)
					else
						PlaceAfter(button, _G["MultiCastActionButton" .. ((page - 1) * perPage + i - 1)])
					end
				end
			end
		end
	end

	-- Recall follows the last shown slot, on its LEFT point like Blizzard's.
	local active = bar.numActiveSlots or 0
	local last = active > 0 and _G["MultiCastSlotButton" .. active]
	recall:ClearAllPoints()
	if last and vertical then
		recall:SetPoint("LEFT", last, "LEFT", 0, -(BUTTON_SIZE + BUTTON_GAP))
	elseif last then
		recall:SetPoint("LEFT", last, "RIGHT", BUTTON_GAP, 0)
	elseif _G["MultiCastActionButton" .. perPage] then
		recall:SetPoint("LEFT", _G["MultiCastActionButton" .. perPage], "RIGHT", BUTTON_GAP, 0)
	end

	blizzardVertical = vertical
end

local function ApplyBlizzardBar()
	if not MultiCastActionBarFrame then return end
	if BlizzardOrientation() ~= VERTICAL and not blizzardVertical then return end
	Combat.Run(MultiCastActionBarFrame, function()
		LayoutBlizzardBar(BlizzardOrientation() == VERTICAL)
	end)
end

local function BlizzardKey(kind, parent)
	if kind == "page" then return "summon" end
	return (parent:GetID() - 1) % NUM_SLOTS + 1
end

-- Blizzard opened a picker: turn it when its direction isn't up, or put it back after it was turned.
local function OnBlizzardFlyoutToggled(frame, kind, parent)
	if not (frame and parent and frame:IsShown() and frame.parent == parent) then return end
	local direction = BlizzardDirection()
	if direction == UP and not flyoutTurned then return end
	local key = BlizzardKey(kind, parent)
	if not (FLYOUT_TOP[key] and frame.top and frame.middle and MultiCastFlyoutFrameCloseButton) then return end
	local buttons, count = frame.buttons or {}, 0
	while buttons[count + 1] and buttons[count + 1]:IsShown() do count = count + 1 end
	LayoutFlyout(frame, parent, frame.top, frame.middle, MultiCastFlyoutFrameCloseButton, buttons, count, key, direction)
	flyoutTurned = direction ~= UP
end

local function OnBlizzardArrowShown(arrow, kind, parent)
	if not (arrow and parent and arrow:IsShown()) then return end
	local direction = BlizzardDirection()
	if direction == UP and not arrowTurned then return end
	local key = BlizzardKey(kind, parent)
	if not OPEN_ARROW[key] then return end
	LayoutArrow(arrow, parent, OPEN_ARROW[key], direction)
	arrowTurned = direction ~= UP
end

local function IsBlizzardTotemBar(system)
	return SYS.TotemActionBar ~= nil and system.system == SYS.TotemActionBar and IsShaman()
		and MultiCastActionBarFrame ~= nil
end

for _, option in ipairs(ns.TotemLayoutOptions(
	function(system, field) return Layouts.Get(Systems.KeyFor(system), field) end,
	function(system, field, value) Layouts.Set(Systems.KeyFor(system), field, value) end,
	10, IsBlizzardTotemBar)) do
	ns.RegisterOption(option)
end

if IsShaman() then
	ns.RegisterRefresher(ApplyBlizzardBar)
	ns.OnReady(function()
		if type(MultiCastActionBarFrame_Update) == "function" then
			hooksecurefunc("MultiCastActionBarFrame_Update", ApplyBlizzardBar)
		end
		if type(MultiCastFlyoutFrame_ToggleFlyout) == "function" then
			hooksecurefunc("MultiCastFlyoutFrame_ToggleFlyout", OnBlizzardFlyoutToggled)
		end
		if type(MultiCastFlyoutFrameOpenButton_Show) == "function" then
			hooksecurefunc("MultiCastFlyoutFrameOpenButton_Show", OnBlizzardArrowShown)
		end
	end)
end

-- EditTime's bars ----------------------------------------------------------------------------------------------------

if IsShaman() then
	RegisterBar(2, L.TOTEM_BAR_2)
	RegisterBar(3, L.TOTEM_BAR_3)

	CreateFlyout()
	ns.RegisterRefresher(Refresh)

	local events = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_MULTI_CAST_ACTIONBAR", "SPELLS_CHANGED",
		"ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN", "PLAYER_REGEN_DISABLED" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			-- Fires just before combat lockdown starts: the pickers (secure buttons) can still be hidden.
			HideFlyout()
		elseif event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN"
			or event == "ACTIONBAR_SLOT_CHANGED" then
			UpdateAllVisuals()
		else
			Refresh()
		end
	end)
end

-- Option ---------------------------------------------------------------------------------------------------------

ns.RegisterOption({
	kind = "checkbox",
	order = 12,
	appliesTo = function(system)
		return SYS.TotemActionBar ~= nil and system.system == SYS.TotemActionBar and IsShaman() and HasAnyCall()
	end,
	label = function() return L.SEPARATE_CALL_BARS end,
	get = function(system)
		return Layouts.Get(Systems.KeyFor(system), FIELD_ENABLED) == true
	end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD_ENABLED, value or nil)
		ns.RequestRefresh()
	end,
})
