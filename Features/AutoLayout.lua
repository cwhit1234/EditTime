-- Automatic Layouts: switch Edit Mode layouts by the content the player is in.
--
-- Each character picks a layout (or none) for the open world, dungeons, raids and battlegrounds. Entering one of
-- them switches to its layout with C_EditMode.SetActiveLayout, the call Blizzard's own layout dropdown makes; the
-- manager's EDIT_MODE_LAYOUTS_UPDATED handler then applies it as if the player had picked it. The dropdown's
-- SelectLayout isn't called because it writes the manager's state.
--
-- A switch happens only when the content changes (or the setting for the current content does), so a layout the
-- player picks by hand stays until they go somewhere else. Switches wait while in combat (protected frames move)
-- and while Edit Mode is open (they would drop unsaved changes), and happen when Edit Mode closes instead.
--
-- The settings sit in a panel docked to the main Edit Mode window, in the look of Blizzard's own dialogs.
local _, ns = ...

local Layouts, Combat = ns.Layouts, ns.Combat
local L = ns.L

local ipairs, pairs, type = ipairs, pairs, type

local PRESET = Enum.EditModeLayoutType and Enum.EditModeLayoutType.Preset or 0
local CHARACTER = Enum.EditModeLayoutType and Enum.EditModeLayoutType.Character or 2

-- Content types, by GetInstanceInfo's instanceType.
local CONTENT = {
	{ key = "none", label = function() return L.AUTO_LAYOUT_OPEN_WORLD end },
	{ key = "party", label = function() return _G.DUNGEONS or L.AUTO_LAYOUT_DUNGEONS end },
	{ key = "raid", label = function() return _G.RAIDS or L.AUTO_LAYOUT_RAIDS end },
	{ key = "pvp", label = function() return _G.BATTLEGROUNDS or L.AUTO_LAYOUT_BATTLEGROUNDS end },
}
local KNOWN = {}
for _, content in ipairs(CONTENT) do KNOWN[content.key] = true end

local NONE = false -- the "Don't Change" choice; nil can't be a menu value

-- ns.db.autoLayouts["Name-Realm"] = { [contentKey] = layoutKey, last = contentKey }
local function Settings()
	local all = ns.db.autoLayouts
	if type(all) ~= "table" then
		all = {}
		ns.db.autoLayouts = all
	end
	local id = Layouts.GetCharacterID()
	local settings = all[id]
	if type(settings) ~= "table" then
		settings = {}
		all[id] = settings
	end
	return settings
end

-- The content the player is in, or nil for content without a setting (e.g. arenas or scenarios). A dungeon run
-- with a raid group counts as a raid: some instances, like Blackrock Spire (Lower and Upper), are dungeons by
-- instance type but are run as raids.
local function CurrentContent()
	local inInstance, instanceType = IsInInstance()
	if not inInstance then return "none" end
	if instanceType == "party" and IsInRaid() then return "raid" end
	return KNOWN[instanceType] and instanceType or nil
end

local function Announce(info)
	local chat = ChatTypeInfo and ChatTypeInfo.SYSTEM
	if HUD_EDIT_MODE_LAYOUT_APPLIED and info and info.layoutName and chat then
		DEFAULT_CHAT_FRAME:AddMessage(HUD_EDIT_MODE_LAYOUT_APPLIED:format(info.layoutName), chat.r, chat.g, chat.b, chat.id)
	end
end

local Evaluate

-- Switches to the current content's layout if the content changed since the last switch.
function Evaluate()
	if not ns.db then return end
	local manager = EditModeManagerFrame
	if not (manager and manager.IsInitialized and manager:IsInitialized()) then return end -- runs again once it is
	if manager:IsShown() then return end -- runs again when Edit Mode closes
	if InCombatLockdown() then
		Combat.Run("EditTimeAutoLayout", Evaluate)
		return
	end

	local content = CurrentContent()
	local settings = Settings()
	if not content or content == settings.last then return end
	settings.last = content

	local index, info = Layouts.IndexForKey(settings[content])
	if not index then return end -- no layout chosen, or it was deleted
	local layouts = C_EditMode.GetLayouts()
	if layouts and layouts.activeLayout ~= index then
		C_EditMode.SetActiveLayout(index)
		Announce(info)
	end
end

-- Layout choices in the order of Blizzard's layout dropdown: character, account, then preset layouts.
local function LayoutChoices()
	local choices = { { value = NONE, text = L.AUTO_LAYOUT_DONT_CHANGE } }
	local manager = EditModeManagerFrame
	if not (manager and manager:IsInitialized()) then return choices end

	local style = InputUtil and InputUtil.GetCurrentInterfaceStyle and InputUtil.GetCurrentInterfaceStyle()
	local sorted = {}
	for index, info in ipairs(manager:GetLayouts() or {}) do
		if info.layoutType ~= PRESET or style == nil or info.interfaceStyle == nil or info.interfaceStyle == style then
			sorted[#sorted + 1] = { index = index, info = info }
		end
	end
	table.sort(sorted, function(a, b)
		if a.info.layoutType ~= b.info.layoutType then
			return a.info.layoutType > b.info.layoutType
		end
		return a.index < b.index
	end)

	local lastType
	for _, entry in ipairs(sorted) do
		local info, layoutType = entry.info, entry.info.layoutType
		if layoutType ~= lastType then
			choices[#choices + 1] = { divider = true }
			if layoutType == CHARACTER and HUD_EDIT_MODE_CHARACTER_LAYOUTS_HEADER then
				local header = HUD_EDIT_MODE_CHARACTER_LAYOUTS_HEADER:format(UnitNameUnmodified("player"))
				choices[#choices + 1] = { title = GetClassColoredTextForUnit("player", header) }
			end
			lastType = layoutType
		end
		local text = info.layoutName
		if layoutType == PRESET and HUD_EDIT_MODE_PRESET_LAYOUT then
			text = HUD_EDIT_MODE_PRESET_LAYOUT:format(info.layoutName)
		end
		choices[#choices + 1] = { value = Layouts.KeyForIndex(entry.index), text = text }
	end
	return choices
end

local options = {}
for _, content in ipairs(CONTENT) do
	options[#options + 1] = {
		kind = "dropdown",
		label = content.label,
		choices = LayoutChoices,
		get = function()
			local key = Settings()[content.key]
			return Layouts.IndexForKey(key) and key or NONE
		end,
		set = function(_, value)
			local settings = Settings()
			settings[content.key] = value or nil
			-- A new choice for where the player is applies when Edit Mode closes.
			if content.key == CurrentContent() then settings.last = nil end
		end,
	}
end

-- Renamed layouts keep their place; deleted ones are dropped from every character's settings.
Layouts.OnKeyChanged(function(oldKey, newKey)
	if type(ns.db.autoLayouts) ~= "table" then return end
	for _, settings in pairs(ns.db.autoLayouts) do
		if type(settings) == "table" then
			for _, content in ipairs(CONTENT) do
				if settings[content.key] == oldKey then settings[content.key] = newKey end
			end
		end
	end
end)

-- The panel -------------------------------------------------------------------------------------------------------

local panel, rows

local function Place()
	local manager = EditModeManagerFrame
	if not (panel and panel:IsShown()) then return end
	panel.fixedWidth = manager:GetWidth()
	panel:Layout()

	-- Below the Edit Mode window, as if part of it. Beside it when there's no room below.
	panel:ClearAllPoints()
	local bottom, height = manager:GetBottom(), panel:GetHeight()
	if bottom and height and bottom * manager:GetEffectiveScale() < height * panel:GetEffectiveScale() then
		panel:SetPoint("TOPLEFT", manager, "TOPRIGHT", 0, 0)
	else
		panel:SetPoint("TOP", manager, "BOTTOM", 0, 0)
	end
end

local function Update()
	if not (panel and EditModeManagerFrame:IsShown()) then return end
	panel:Show()
	rows:Show(options)
	panel.Settings:Layout()
	Place()
end

local function CreatePanel()
	local manager = EditModeManagerFrame

	panel = CreateFrame("Frame", nil, UIParent, "ResizeLayoutFrame")
	panel:SetFrameStrata(manager:GetFrameStrata())
	panel:SetFrameLevel(manager:GetFrameLevel())
	panel:SetClampedToScreen(true)
	panel:EnableMouse(true) -- clicks on the panel's background must not reach the world
	panel.widthPadding = 40
	panel.heightPadding = 40
	panel:Hide()

	panel.Border = CreateFrame("Frame", nil, panel, "DialogBorderTranslucentTemplate")
	panel.Border.ignoreInLayout = true

	panel.Title = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
	panel.Title:SetPoint("TOP", 0, -20)
	panel.Title:SetText(L.AUTO_LAYOUTS)

	panel.Settings = CreateFrame("Frame", nil, panel, "VerticalLayoutFrame")
	panel.Settings.spacing = 2
	panel.Settings:SetPoint("TOP", panel.Title, "BOTTOM", 0, -10)
	rows = ns.Rows.CreateSet(panel.Settings)
end

ns.OnReady(function()
	local manager = EditModeManagerFrame
	if not manager then return end

	CreatePanel()
	manager:HookScript("OnShow", Update)
	manager:HookScript("OnHide", function() panel:Hide() end)
	manager:HookScript("OnSizeChanged", Place)
	manager:HookScript("OnDragStop", Place)

	-- After Blizzard has finished closing Edit Mode (it reverts unsaved changes first).
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		C_Timer.After(0, Evaluate)
	end, panel)

	local events = CreateFrame("Frame")
	events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	events:RegisterEvent("GROUP_ROSTER_UPDATE") -- a party converted to a raid inside a dungeon
	events:SetScript("OnEvent", Evaluate)
end)

-- Login, loading screens and layout updates (which is also when the manager first has its layouts).
ns.RegisterRefresher(function()
	Evaluate()
	if panel and panel:IsShown() and not rows:IsMenuOpen() then
		Update()
	end
end)
