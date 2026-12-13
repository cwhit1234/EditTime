-- Per-layout "show frames" checkboxes for Edit Mode.
--
-- Blizzard keeps the Edit Mode checkboxes that force frames to show while editing (Party Frames, Raid Frames,
-- Boss Frames, Cast Bar...) as account settings, one value for every layout. EditTime remembers them per layout.
--
-- A click on one of those checkboxes reaches EditModeManagerFrame:OnAccountSettingChanged, which EditTime
-- watches to store the value for the active layout. On a layout switch, Blizzard's EDIT_MODE_LAYOUTS_UPDATED
-- handler calls UpdateLayoutInfo and then InitializeAccountSettings, which re-reads C_EditMode.GetAccountSettings
-- and sets every checkbox from it. EditTime's post-hook on UpdateLayoutInfo runs between the two and writes the
-- new layout's values with C_EditMode.SetAccountSetting, so Blizzard's own code picks them up a moment later.
--
-- EditTime never writes the manager's Lua tables and never calls the Set*Shown / Refresh* methods. Blizzard shows
-- or hides the frames from the checkboxes when Edit Mode opens, but a layout switch made inside Edit Mode only
-- ticks the boxes: Blizzard lays the frames out before it reads the new values, and only Refresh* (Edit Mode
-- opening, a real click) updates them. Calling Refresh* from addon code doesn't work: the group frame code compares
-- secret values (health colors) and errors once EditTime's taint is on the call (tried 2026-12-13). So after such a
-- switch EditTime offers a button that closes and reopens Edit Mode through secure code (see below).
local _, ns = ...

local Layouts, Combat = ns.Layouts, ns.Combat
local L = ns.L

local ipairs, pairs, type = ipairs, pairs, type

local STORE = "editModeShown" -- Layouts system key; fields are setting names such as "ShowPartyFrames"

-- Every "Show..." account setting except the grid, by enum value and by name. Stored by name so the saved
-- data survives Blizzard renumbering the enum.
local nameOf = {}
for name, value in pairs(Enum.EditModeAccountSetting or {}) do
	if type(name) == "string" and name:sub(1, 4) == "Show" and name ~= "ShowGrid" then
		nameOf[value] = name
	end
end

local function ToNumber(value)
	if type(value) == "boolean" then return value and 1 or 0 end
	return value
end

local UpdateButtonShown

-- What the frames on screen show while Edit Mode is open: the values when it opened, then any box clicked since.
local framesShown

-- Remember a checkbox the player clicked, for the active layout.
local function OnAccountSettingChanged(_, setting, value)
	local name = nameOf[setting]
	value = ToNumber(value)
	if name and type(value) == "number" then
		if Layouts.GetActiveKey() then Layouts.Set(STORE, name, value) end
		if framesShown then
			framesShown[setting] = value
			UpdateButtonShown()
		end
	end
end

local function CurrentValues()
	local values = {}
	for _, info in ipairs(C_EditMode.GetAccountSettings() or {}) do
		if nameOf[info.setting] then values[info.setting] = info.value end
	end
	return values
end

-- Blizzard's cached copy of the account settings is reloaded only by the EDIT_MODE_LAYOUTS_UPDATED handler.
-- Other paths into UpdateLayoutInfo (a spec change) leave it out of date; a fresh layout update, run by
-- Blizzard's own event handler, brings it up to date without EditTime touching the manager.
local kickPending = false

local function CacheIsCurrent(written)
	local manager = EditModeManagerFrame
	for setting, value in pairs(written) do
		local ok, cached = pcall(manager.GetAccountSettingValue, manager, setting)
		if ok and cached ~= value then return false end
	end
	return true
end

local function Kick()
	if InCombatLockdown() then
		Combat.Run("EditTimeShownFramesKick", Kick)
		return
	end
	local manager = EditModeManagerFrame
	if manager:IsShown() then return end -- the EditMode.Exit callback runs this again
	kickPending = false
	local layouts = C_EditMode.GetLayouts()
	if layouts and layouts.activeLayout then
		C_EditMode.SetActiveLayout(layouts.activeLayout)
	end
end

local function CheckCache(written)
	if kickPending or CacheIsCurrent(written) then return end
	kickPending = true
	Kick()
end

-- The update button ---------------------------------------------------------------------------------------------
--
-- After a switch inside Edit Mode the boxes change but the frames don't. Closing and reopening Edit Mode makes
-- Blizzard show them, and it must be Blizzard's own code doing it. So the button is a secure action button: the
-- player's click runs the macro "/click <closer>" + "/editmode" in secure code. The closer clicks Blizzard's Close
-- button (which asks about unsaved changes, as always), and /editmode opens Edit Mode again. EditTime's code
-- never runs on that path.
local CLOSER_NAME = "EditTimeShownFramesCloser"
local updateButton

local function CreateUpdateButton()
	local manager = EditModeManagerFrame

	local closer = CreateFrame("Button", CLOSER_NAME, UIParent, "SecureActionButtonTemplate")
	closer:SetAttribute("type", "click")
	closer:SetAttribute("clickbutton", manager.CloseButton)
	closer:SetAttribute("useOnKeyDown", false) -- /click sends an up click
	closer:Hide()

	local button = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate, SecureActionButtonTemplate")
	button:SetAttribute("type", "macro")
	button:SetAttribute("macrotext", "/click " .. CLOSER_NAME .. "\n/editmode")
	button:SetAttribute("useOnKeyDown", false)
	button:RegisterForClicks("LeftButtonUp")
	button:SetText(L.SHOWN_FRAMES_UPDATE)
	button:SetWidth(button:GetFontString():GetStringWidth() + 40)
	button:SetHeight(26)
	button:SetFrameStrata(manager:GetFrameStrata())
	button:SetFrameLevel(manager:GetFrameLevel() + 10)
	button:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.SHOWN_FRAMES_UPDATE)
		GameTooltip:AddLine(L.SHOWN_FRAMES_UPDATE_TOOLTIP, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	button:HookScript("OnLeave", GameTooltip_Hide)
	button:Hide()
	return button
end

local function HideUpdateButton()
	if updateButton and updateButton:IsShown() then
		Combat.Run(updateButton, function() updateButton:Hide() end)
	end
end

-- Above the Edit Mode window, or beside it on the left when there's no room above.
local function ShowUpdateButton()
	local manager = EditModeManagerFrame
	if InCombatLockdown() or not manager:IsEditModeActive() then return end
	updateButton = updateButton or CreateUpdateButton()
	updateButton:ClearAllPoints()
	local top = manager:GetTop()
	if top and (top + updateButton:GetHeight() + 4) * manager:GetEffectiveScale() > UIParent:GetTop() * UIParent:GetEffectiveScale() then
		updateButton:SetPoint("TOPRIGHT", manager, "TOPLEFT", -4, 0)
	else
		updateButton:SetPoint("BOTTOM", manager, "TOP", 0, 4)
	end
	updateButton:Show()
end

-- Offer the button while the frames on screen differ from the boxes.
function UpdateButtonShown()
	if not framesShown then return end
	for setting, value in pairs(CurrentValues()) do
		if framesShown[setting] ~= nil and framesShown[setting] ~= value then
			ShowUpdateButton()
			return
		end
	end
	HideUpdateButton()
end

-- Bring the newly active layout's checkboxes back. A layout with nothing stored starts from what's set now.
local function Apply()
	if not ns.db or not Layouts.GetActiveKey() then return end
	local current = C_EditMode.GetAccountSettings()
	if type(current) ~= "table" then return end

	local stored = Layouts.GetAll()[STORE]
	local written
	for _, info in ipairs(current) do
		local name = nameOf[info.setting]
		if name then
			local want = stored and stored[name]
			if want == nil then
				Layouts.Set(STORE, name, info.value)
			elseif want ~= info.value then
				C_EditMode.SetAccountSetting(info.setting, want)
				written = written or {}
				written[info.setting] = want
			end
		end
	end

	if written then
		C_Timer.After(0, function()
			UpdateButtonShown()
			CheckCache(written)
		end)
	end
end

ns.OnReady(function()
	local manager = EditModeManagerFrame
	if not (manager and C_EditMode.GetAccountSettings and C_EditMode.SetAccountSetting) then return end

	hooksecurefunc(manager, "OnAccountSettingChanged", OnAccountSettingChanged)
	hooksecurefunc(manager, "UpdateLayoutInfo", Apply)

	-- Blizzard refreshes the frames from the boxes whenever the window shows (opening Edit Mode, or coming back
	-- after a panel such as the Cooldown Manager settings hid it).
	-- These run in the middle of the button's close and reopen, so the button is hidden a frame later.
	manager:HookScript("OnShow", function()
		framesShown = CurrentValues()
		C_Timer.After(0, HideUpdateButton)
	end)
	manager:HookScript("OnHide", function()
		framesShown = nil
		C_Timer.After(0, HideUpdateButton)
	end)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		if kickPending then C_Timer.After(0, Kick) end
	end, STORE)
	manager:HookScript("OnDragStop", function()
		if updateButton and updateButton:IsShown() then ShowUpdateButton() end
	end)
end)
