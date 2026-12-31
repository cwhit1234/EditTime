-- Extra Damage Meter windows in Edit Mode.
--
-- Blizzard's Damage Meter (Blizzard_DamageMeter) can show up to three session windows. Only the first is an Edit
-- Mode system: it fills the DamageMeter frame, which Edit Mode moves and sizes. The others (made with the meter's
-- "Create New Window" setting, to show Healing Done, Dispels, Interrupts and so on) are plain movable frames,
-- DamageMeterSessionWindow2 and 3, that you drag by hand outside Edit Mode. Edit Mode shows no box for them.
--
-- EditTime gives each extra window its own selection box through its movers (UI/Movers.lua), so it can be moved in
-- Edit Mode with Blizzard's snapping and grid like any system. The position (and size) is saved per Edit Mode
-- layout. Moving or resizing the window by hand outside Edit Mode updates that saved spot.
--
-- A new window starts the same size as the first one. Blizzard would make it 400x200 and, until you move it, never
-- save its size. EditTime saves it with the window's position.
--
-- Each window can also be set to show only out of combat, which Blizzard's Visibility setting (on the Damage Meter
-- system, for the whole meter) doesn't offer. Blizzard's setting still comes first: an Out of Combat window shows
-- only while Blizzard's setting shows the meter. The windows are faded (alpha 0, mouse
-- off), not hidden: Blizzard saves a window as closed when it isn't shown.
--
-- Only widget calls are made on the windows (SetPoint, SetSize, SetAlpha, EnableMouse). Hooks are hooksecurefunc / HookScript. The
-- windows aren't protected frames.
local _, ns = ...

local Movers, Visibility, Layouts, Systems = ns.Movers, ns.Visibility, ns.Layouts, ns.Systems
local L = ns.L

local hooksecurefunc, type, ipairs, min, max = hooksecurefunc, type, ipairs, math.min, math.max

local PRIMARY_INDEX = 1
local FIRST_EXTRA, LAST_EXTRA = 2, 3 -- MAX_DAMAGE_METER_SESSION_WINDOWS is 3 (DamageMeter.lua)
local DEFAULT_STEP = 40              -- DamageMeterMixin:SetupSessionWindow's starting offset per window

local function Meter()
	local meter = _G.DamageMeter
	if meter and type(meter.GetSessionWindow) == "function" then return meter end
	return nil
end

local function Window(index)
	local meter = Meter()
	return meter and meter:GetSessionWindow(index) or nil
end

-- Scale from a frame's coordinates to UIParent's.
local function ToUIParent(frame)
	return frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

-- A size within the window's resize bounds (200x120 to 600x400 in Blizzard's template).
local function ClampSize(window, width, height)
	if window.GetResizeBounds then
		local minW, minH, maxW, maxH = window:GetResizeBounds()
		if minW and minW > 0 then width = max(width, minW) end
		if minH and minH > 0 then height = max(height, minH) end
		if maxW and maxW > 0 then width = min(width, maxW) end
		if maxH and maxH > 0 then height = min(height, maxH) end
	end
	return width, height
end

-- The window's spot: its top-left corner in UIParent coordinates, and its size in its own.
local function CurrentPosition(window)
	local left, top = window:GetLeft(), window:GetTop()
	if not (left and top) then return nil end
	local s = ToUIParent(window)
	local width, height = window:GetSize()
	return { x = left * s, y = top * s, w = width, h = height }
end

local function Place(window, pos)
	local s = ToUIParent(window)
	window:ClearAllPoints()
	window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x / s, pos.y / s)
	if pos.w and pos.h then
		window:SetSize(ClampSize(window, pos.w, pos.h))
	end
end

local defs = {}

-- Out of Combat -------------------------------------------------------------------------------------------------------
-- Blizzard's Visibility setting (Always, In Combat, Hidden, In Group) covers the whole meter. EditTime adds the one it
-- lacks, Out of Combat, as a checkbox on each window.

local FIELD = "outOfCombat"

local function PrimaryKey()
	local meter = Meter()
	return meter and meter.system ~= nil and Systems.KeyFor(meter) or nil
end

local function IsOutOfCombatOnly(index)
	if index == PRIMARY_INDEX then
		local key = PrimaryKey()
		return key ~= nil and Layouts.Get(key, FIELD) == true
	end
	local def = defs[index]
	return def ~= nil and Movers.Get(def, FIELD) == true
end

local function SetOutOfCombatOnly(index, value)
	value = value and true or nil -- off is the default, so nothing is stored
	if index == PRIMARY_INDEX then
		local key = PrimaryKey()
		if key then Layouts.Set(key, FIELD, value) end
	else
		local def = defs[index]
		if def then Movers.Set(def, FIELD, value) end
	end
	ns.RequestRefresh()
end

local function OutOfCombatOption(index)
	return {
		kind = "checkbox",
		label = function() return L.SHOW_OUT_OF_COMBAT_ONLY end,
		get = function() return IsOutOfCombatOnly(index) end,
		set = function(_, value) SetOutOfCombatOnly(index, value) end,
	}
end

for index = PRIMARY_INDEX, LAST_EXTRA do
	Visibility.RegisterTarget({
		frame = function() return Window(index) end,
		mode = function()
			return IsOutOfCombatOnly(index) and Visibility.OUT_OF_COMBAT or Visibility.ALWAYS
		end,
	})
end

-- The first window's checkbox, in EditTime's panel under the Damage Meter's settings.
do
	local option = OutOfCombatOption(PRIMARY_INDEX)
	option.order = 91
	option.appliesTo = function(system)
		return Enum.EditModeSystem.DamageMeter ~= nil and system.system == Enum.EditModeSystem.DamageMeter
	end
	ns.RegisterOption(option)
end

local function Label(index)
	local meter = Meter()
	local name = meter and meter.GetSystemName and meter:GetSystemName() or L.DAMAGE_METER
	local window = Window(index)
	local typeName = window and window.GetDamageMeterTypeName and window:GetDamageMeterTypeName()
	if type(typeName) == "string" and typeName ~= "" then
		return L.DAMAGE_METER_WINDOW_TYPE:format(name, index, typeName)
	end
	return L.DAMAGE_METER_WINDOW:format(name, index)
end

local function RegisterWindow(index)
	local placedByUs = false

	local def = {
		key = "damagemeter" .. index,
		label = L.DAMAGE_METER_WINDOW:format(L.DAMAGE_METER, index),
	}
	defs[index] = def
	def.options = { OutOfCombatOption(index) }

	def.isAvailable = function()
		local window = Window(index)
		if not (window and window:IsShown()) then return false end
		def.label = Label(index)
		return true
	end

	def.anchorBox = function(box)
		local window = Window(index)
		box:ClearAllPoints()
		box:SetAllPoints(window)
	end

	def.onDrag = function(box)
		local window = Window(index)
		local left, top = box:GetLeft(), box:GetTop()
		if not (window and left and top) then return nil end
		local s = ToUIParent(box)
		local width, height = window:GetSize()
		local pos = { x = left * s, y = top * s, w = width, h = height }
		Place(window, pos)
		placedByUs = true
		return pos
	end

	def.apply = function(pos)
		local window = Window(index)
		if not window then return end
		if pos then
			Place(window, pos)
			placedByUs = true
		elseif placedByUs then
			-- Back to where Blizzard puts a new window. Its size stays.
			local offset = (index - PRIMARY_INDEX) * DEFAULT_STEP
			window:ClearAllPoints()
			window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", offset, -offset)
			placedByUs = false
		end
	end

	Movers.Register(def)
end

for index = FIRST_EXTRA, LAST_EXTRA do
	RegisterWindow(index)
end

-- Hooks ---------------------------------------------------------------------------------------------------------------

local hookedWindows = {}

-- Moved or resized by hand (Blizzard's drag and resize grip): that's the spot to keep, once EditTime keeps one.
local function SaveHandPlaced(index)
	local def, window = defs[index], Window(index)
	if not (def and window and Movers.GetPosition(def)) then return end
	local pos = CurrentPosition(window)
	if pos then Movers.Set(def, "pos", pos) end
end

-- New rows made while a window is faded: their mouse goes off too. Once per frame, however often Blizzard refreshes.
local pendingMouse = {}
local function DisableNewMouseSoon(window)
	if pendingMouse[window] then return end
	pendingMouse[window] = true
	C_Timer.After(0, function()
		pendingMouse[window] = nil
		Visibility.DisableNewMouse(window)
	end)
end

local function HookWindow(index)
	local window = Window(index)
	if not window or hookedWindows[window] then return end
	hookedWindows[window] = true

	for _, method in ipairs({ "Refresh", "ShowLocalPlayerEntry", "ShowSourceWindow" }) do
		if type(window[method]) == "function" then
			hooksecurefunc(window, method, function() DisableNewMouseSoon(window) end)
		end
	end
	if index == PRIMARY_INDEX then return end -- Edit Mode moves and sizes the first window

	window:HookScript("OnDragStop", function() SaveHandPlaced(index) end)
	local grip = window.GetResizeButton and window:GetResizeButton()
	if grip then
		grip:HookScript("OnMouseUp", function() SaveHandPlaced(index) end)
	end
end

local lastSetup -- the window index DamageMeterMixin:SetupSessionWindow set up last

-- A window made with "Create New Window" (or shown again after being closed): the first window's size.
local function OnNewWindow()
	local index = lastSetup
	lastSetup = nil
	local def, window, primary = defs[index], Window(index), Window(PRIMARY_INDEX)
	if not (def and window and primary) then return end

	local width, height = primary:GetSize()
	if not (width and height and width > 0 and height > 0) then return end
	window:SetSize(ClampSize(window, width, height))

	local pos = CurrentPosition(window)
	if pos then
		Movers.Set(def, "pos", pos)
		Movers.Apply(def)
	end
	ns.RequestRefresh()
end

ns.OnReady(function()
	local meter = Meter()
	if not meter then return end

	if type(meter.SetupSessionWindow) == "function" then
		hooksecurefunc(meter, "SetupSessionWindow", function(_, index)
			lastSetup = index
			if type(index) == "number" then
				HookWindow(index)
			end
			ns.RequestRefresh() -- a box for the new window
		end)
	end
	if type(meter.ShowNewSecondarySessionWindow) == "function" then
		hooksecurefunc(meter, "ShowNewSecondarySessionWindow", OnNewWindow)
	end
	-- Closed, or switched to another meter type (the box's label).
	for _, method in ipairs({ "HideSessionWindow", "SetSessionWindowDamageMeterType" }) do
		if type(meter[method]) == "function" then
			hooksecurefunc(meter, method, ns.RequestRefresh)
		end
	end

	-- Windows restored from last session were set up before EditTime loaded.
	for index = PRIMARY_INDEX, LAST_EXTRA do
		HookWindow(index)
	end
	lastSetup = nil
end)
