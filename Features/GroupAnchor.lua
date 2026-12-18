-- Group Anchor for the Player Cast Bar: keep the bar below, above, left or right of the Party or Raid Frames your
-- group is using right now, so one layout works for parties and raids. Together with Match Width set to "Current
-- Party or Raid Frames" (Features/SizeMatch.lua), it's also as wide as the frames showing.
--
-- Which frames, and the box around them, come from Features/GroupFrames.lua. While you're not in a group, the bar
-- is at its own Edit Mode position. Edit Mode shows that position too, until you click the Party or Raid Frames
-- to preview the bar following them.
--
-- The bar is placed with its original widget methods (SetPointBase / ClearAllPointsBase), never Edit Mode's
-- SetPoint override, which writes Edit Mode state. The bar isn't protected, so it keeps following in combat.
--
-- Moving the bar in Edit Mode:
--   * At its own position: Blizzard's normal move. It sets the position used while you're not in a group.
--   * While it previews following the group: the move (a drag or an arrow key) sets the X and Y offsets.
--     Blizzard saves a move from where the bar shows, which would turn the group spot into the bar's own
--     position. So right after the move, before Blizzard saves, the bar is put back at its own position and
--     the save keeps that. Nothing of Blizzard's is written to, so Edit Mode isn't tainted.
local _, ns = ...

local Systems, Layouts, Combat, GroupFrames = ns.Systems, ns.Layouts, ns.Combat, ns.GroupFrames
local L = ns.L

local GroupAnchor = {}
ns.GroupAnchor = GroupAnchor

local FIELD_SIDE, FIELD_X, FIELD_Y = "groupAnchor", "groupAnchorX", "groupAnchorY"
local OFFSET_MIN, OFFSET_MAX = -500, 500
local DEPENDENCY_DEPTH = 6

local abs, floor, min, max, type, ipairs, pairs = math.abs, math.floor, math.min, math.max, type, ipairs, pairs

-- For each side: the bar's point, and where it goes on the group's box (fractions from the left and the bottom).
local PLACEMENT = {
	BELOW = { point = "TOP", x = 0.5, y = 0 },
	ABOVE = { point = "BOTTOM", x = 0.5, y = 1 },
	LEFT = { point = "RIGHT", x = 0, y = 0.5 },
	RIGHT = { point = "LEFT", x = 1, y = 0.5 },
}
-- Where each of those points is on the bar (fractions from the left and the bottom).
local BAR_POINT = { TOP = { 0.5, 1 }, BOTTOM = { 0.5, 0 }, LEFT = { 0, 0.5 }, RIGHT = { 1, 0.5 } }

local anchoredByUs = false

local function IsPlayerCastBar(system)
	return system == PlayerCastingBarFrame and Systems.GetSizeAdapter(system) ~= nil
end

local function Bar()
	local bar = PlayerCastingBarFrame
	if bar and bar.systemInfo ~= nil and IsPlayerCastBar(bar) then return bar end
	return nil
end

-- Locked to the Player Frame or in its default position: Blizzard places the bar.
local function BlockedReason(bar)
	local adapter = Systems.GetSizeAdapter(bar)
	return adapter and adapter.blockedReason(bar) or nil
end

local function Offset(key, field)
	local value = Layouts.Get(key, field)
	return type(value) == "number" and value or 0
end

local function Settings(bar)
	local key = Systems.KeyFor(bar)
	local side = Layouts.Get(key, FIELD_SIDE)
	if not PLACEMENT[side] then return nil end
	return side, Offset(key, FIELD_X), Offset(key, FIELD_Y)
end

-- True if `frame` is placed relative to the bar, directly or through other frames (snapped to it in Edit Mode).
-- Following such a frame would move the frame it follows.
local function DependsOn(frame, bar, depth)
	for i = 1, frame:GetNumPoints() do
		local _, relativeTo = frame:GetPoint(i)
		if relativeTo == bar then return true end
		if relativeTo and depth > 1 and relativeTo.GetNumPoints and DependsOn(relativeTo, bar, depth - 1) then
			return true
		end
	end
	return false
end

-- The followed group frames and their box, unless they can't be followed.
local function Group(bar)
	local system, left, bottom, width, height = GroupFrames.Get()
	if not system or DependsOn(system, bar, DEPENDENCY_DEPTH) then return nil end
	return system, left, bottom, width, height
end

-- Where the bar's point goes before offsets, in screen pixels.
local function AnchorPixels(side, left, bottom, width, height)
	local placement = PLACEMENT[side]
	return left + width * placement.x, bottom + height * placement.y
end

-- Placing ---------------------------------------------------------------------------------------------------------------

local function ClearPoints(bar)
	local clear = bar.ClearAllPointsBase or bar.ClearAllPoints
	clear(bar)
end

local function SetPointOn(bar, ...)
	local setPoint = bar.SetPointBase or bar.SetPoint
	setPoint(bar, ...)
end

local function Place(bar, side, pixelX, pixelY)
	local scale = bar:GetEffectiveScale()
	if not (scale and scale > 0) then return end
	local point = PLACEMENT[side].point
	local x, y = pixelX / scale, pixelY / scale

	if anchoredByUs and bar:GetNumPoints() == 1 then
		local current, relativeTo, relativePoint, currentX, currentY = bar:GetPoint(1)
		if current == point and relativeTo == UIParent and relativePoint == "BOTTOMLEFT"
			and abs(currentX - x) < 0.01 and abs(currentY - y) < 0.01 then
			return
		end
	end
	ClearPoints(bar)
	SetPointOn(bar, point, UIParent, "BOTTOMLEFT", x, y)
	anchoredByUs = true
end

-- Blizzard's own anchor for the bar, as EditModeSystemMixin:ApplySystemAnchor sets it, shifted by dx, dy (the bar's
-- own units) if given.
local function RestoreBlizzardAnchor(bar, dx, dy)
	anchoredByUs = false
	local info = bar.systemInfo and bar.systemInfo.anchorInfo
	if not (info and info.point) then return end
	local scale = bar:GetScale()
	dx, dy = dx or 0, dy or 0
	ClearPoints(bar)
	SetPointOn(bar, info.point, _G[info.relativeTo] or UIParent, info.relativePoint, info.offsetX / scale + dx,
		info.offsetY / scale + dy)
	local info2 = bar.systemInfo.anchorInfo2
	if info2 and info2.point then
		SetPointOn(bar, info2.point, _G[info2.relativeTo] or UIParent, info2.relativePoint, info2.offsetX / scale + dx,
			info2.offsetY / scale + dy)
	end
end

local function Apply()
	local bar = Bar()
	if not bar then
		GroupFrames.SetWanted(GroupAnchor, false)
		return
	end

	local side, offsetX, offsetY = Settings(bar)
	if BlockedReason(bar) then
		-- Blizzard has re-anchored it already (Lock to Player Frame, Reset to Default Position).
		anchoredByUs = false
		GroupFrames.SetWanted(GroupAnchor, false)
		return
	end
	GroupFrames.SetWanted(GroupAnchor, side ~= nil)
	if bar.isDragging then return end -- being dragged in Edit Mode

	local system, left, bottom, width, height
	if side then
		system, left, bottom, width, height = Group(bar)
	end
	Combat.Run(bar, function()
		if system then
			local uiScale = UIParent:GetEffectiveScale()
			local x, y = AnchorPixels(side, left, bottom, width, height)
			Place(bar, side, x + offsetX * uiScale, y + offsetY * uiScale)
		elseif anchoredByUs then
			RestoreBlizzardAnchor(bar)
		end
	end, bar)
end

ns.RegisterRefresher(Apply)
GroupFrames.OnChanged(Apply)
-- Selecting the bar (to drag it) keeps the group preview.
GroupFrames.KeepPreviewWhenSelected(function(frame)
	return frame == Bar() and Settings(frame) ~= nil
end)

-- Moving the bar in Edit Mode ---------------------------------------------------------------------------------------------

local function Round(value)
	return floor(value + 0.5)
end

local function ClampOffset(value)
	return min(max(Round(value), OFFSET_MIN), OFFSET_MAX)
end

-- After a drag or an arrow key: the offsets that keep the bar where it was dropped.
local function SaveDroppedOffsets(bar)
	local side = Settings(bar)
	if not side or BlockedReason(bar) then return end
	local system, left, bottom, width, height = Group(bar)
	if not system then return end

	local scale = bar:GetEffectiveScale()
	local barLeft, barRight, barTop, barBottom = bar:GetLeft(), bar:GetRight(), bar:GetTop(), bar:GetBottom()
	if not (scale and barLeft and barRight and barTop and barBottom) then return end

	local fraction = BAR_POINT[PLACEMENT[side].point]
	local barX = (barLeft + (barRight - barLeft) * fraction[1]) * scale
	local barY = (barBottom + (barTop - barBottom) * fraction[2]) * scale
	local anchorX, anchorY = AnchorPixels(side, left, bottom, width, height)
	local uiScale = UIParent:GetEffectiveScale()

	local key = Systems.KeyFor(bar)
	local x, y = ClampOffset((barX - anchorX) / uiScale), ClampOffset((barY - anchorY) / uiScale)
	Layouts.Set(key, FIELD_X, x ~= 0 and x or nil)
	Layouts.Set(key, FIELD_Y, y ~= 0 and y or nil)
end

local function AddToOffsets(bar, dx, dy)
	local key = Systems.KeyFor(bar)
	local x, y = ClampOffset(Offset(key, FIELD_X) + dx), ClampOffset(Offset(key, FIELD_Y) + dy)
	Layouts.Set(key, FIELD_X, x ~= 0 and x or nil)
	Layouts.Set(key, FIELD_Y, y ~= 0 and y or nil)
end

-- The arrow key being handled, as EditModeSystemMixin:ProcessMovementKey reads it: dx, dy in the bar's units.
-- nil unless exactly one arrow key is down.
local ARROWS = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
local function ArrowDelta(bar)
	local keys = bar.downKeys
	if type(keys) ~= "table" then return nil end
	local found
	for key, direction in pairs(ARROWS) do
		if keys[key] then
			if found then return nil end
			found = direction
		end
	end
	if not found then return nil end
	local step = (bar.IsShiftKeyDown and bar:IsShiftKeyDown()) and 10 or 1
	return found[1] * step, found[2] * step
end

-- Blizzard calls StopMovingOrSizing at the end of a drag (before it saves the position) and before an arrow key
-- move (which moves the bar from where it shows, then saves). While the bar previews following the group, the move
-- goes to the offsets, and the bar goes back to its own position for Blizzard to save:
--   * Drag: as dropped. Then Blizzard saves the bar's own position unchanged.
--   * Arrow key: shifted back by the step Blizzard is about to add, so its own position comes out unchanged.
local function OnStopMoving(bar)
	local manager = EditModeManagerFrame
	if not (anchoredByUs and bar.isSelected and manager and manager:IsEditModeActive()) then return end
	if BlockedReason(bar) or not Settings(bar) then return end

	if bar.isDragging then
		SaveDroppedOffsets(bar)
		RestoreBlizzardAnchor(bar)
		return
	end
	local dx, dy = ArrowDelta(bar)
	if not dx then return end
	local scale = bar:GetScale()
	AddToOffsets(bar, dx * scale, dy * scale)
	RestoreBlizzardAnchor(bar, -dx, -dy)
end

-- Hooks -------------------------------------------------------------------------------------------------------------------

-- Blizzard placed the bar itself (layout applied, locked or unlocked, moved).
local function OnBlizzardAnchor()
	anchoredByUs = false
	ns.RequestRefresh()
end

ns.OnReady(function()
	local bar = PlayerCastingBarFrame
	if not bar then return end

	for _, method in ipairs({ "ApplySystemAnchor", "UpdateSystem", "UpdateSystemSettingLockToPlayerFrame" }) do
		if type(bar[method]) == "function" then
			hooksecurefunc(bar, method, OnBlizzardAnchor)
		end
	end
	for _, name in ipairs({ "PlayerFrame_AttachCastBar", "PlayerFrame_DetachCastBar" }) do
		if type(_G[name]) == "function" then
			hooksecurefunc(name, OnBlizzardAnchor)
		end
	end

	if type(bar.StopMovingOrSizing) == "function" then
		hooksecurefunc(bar, "StopMovingOrSizing", OnStopMoving)
	end
	-- Every Edit Mode move ends here, after Blizzard has saved it: the bar follows the group again if it should.
	if type(bar.OnSystemPositionChange) == "function" then
		hooksecurefunc(bar, "OnSystemPositionChange", OnBlizzardAnchor)
	end
end)

-- Options -----------------------------------------------------------------------------------------------------------------

local SIDES = { "BELOW", "ABOVE", "LEFT", "RIGHT" }
local SIDE_LABELS = {
	BELOW = "GROUP_ANCHOR_BELOW", ABOVE = "GROUP_ANCHOR_ABOVE", LEFT = "GROUP_ANCHOR_LEFT", RIGHT = "GROUP_ANCHOR_RIGHT",
}

ns.RegisterOption({
	kind = "dropdown",
	order = 15,
	appliesTo = IsPlayerCastBar,
	label = function() return L.GROUP_ANCHOR end,
	disabledReason = BlockedReason,
	get = function(system)
		return (Settings(system)) or false
	end,
	set = function(system, value)
		local key = Systems.KeyFor(system)
		local side = PLACEMENT[value] and value or nil
		if side ~= Layouts.Get(key, FIELD_SIDE) then
			-- Offsets mean something else on another side.
			Layouts.Set(key, FIELD_X, nil)
			Layouts.Set(key, FIELD_Y, nil)
		end
		Layouts.Set(key, FIELD_SIDE, side)
		ns.RequestRefresh()
	end,
	choices = function()
		local list = { { value = false, text = NONE } }
		for _, side in ipairs(SIDES) do
			list[#list + 1] = { value = side, text = L[SIDE_LABELS[side]] }
		end
		return list
	end,
})

local function OffsetOption(order, field, label)
	ns.RegisterOption({
		kind = "slider",
		order = order,
		editable = true,
		appliesTo = function(system)
			return IsPlayerCastBar(system) and Settings(system) ~= nil
		end,
		label = function() return L[label] end,
		disabledReason = BlockedReason,
		range = function() return OFFSET_MIN, OFFSET_MAX, 1 end,
		get = function(system) return Offset(Systems.KeyFor(system), field) end,
		set = function(system, value)
			value = ClampOffset(value)
			Layouts.Set(Systems.KeyFor(system), field, value ~= 0 and value or nil)
			ns.RequestRefresh()
		end,
	})
end

OffsetOption(16, FIELD_X, "GROUP_ANCHOR_X")
OffsetOption(17, FIELD_Y, "GROUP_ANCHOR_Y")
