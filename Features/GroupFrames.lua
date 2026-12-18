-- The Party or Raid Frames your group is using right now, and the box around the member frames that are showing.
-- Used by Match Width / Match Height ("Current Party or Raid Frames") and the cast bar's Anchor to Group.
--
-- Which frames:
--   * Outside Edit Mode: the Raid Frames in a raid, otherwise the Party Frames. Nothing while you're not in a group.
--   * In Edit Mode: nothing at first, so what follows the group shows where it is while you're not in a group.
--     Click the Party or Raid Frames to preview following them. That preview stays while you then select a frame
--     that follows the group (the Cast Bar with Group Anchor, say, to drag it), and ends when you select anything
--     else or click away.
--   If the preferred frames aren't showing, the other ones are used.
--
-- The box covers the member frames on screen (CompactUnitFrames, or the Blizzard style party member frames), not the
-- group frames' own size, which counts empty slots. It's only read (sizes and positions), so this works in combat,
-- when Blizzard re-lays out the raid as people join or leave.
--
-- Users call GroupFrames.SetWanted(owner, true) while they depend on the box. Then the box is checked after every
-- Blizzard group layout, roster change and Edit Mode selection, and also polled (every frame while Edit Mode is
-- open, so a dragged group drags whatever follows it). Listeners added with GroupFrames.OnChanged run when it moves,
-- resizes or switches between the party and raid frames.
local _, ns = ...

local Systems = ns.Systems

local GroupFrames = {}
ns.GroupFrames = GroupFrames

local ipairs, pairs, next, type, pcall, min, max, abs = ipairs, pairs, next, type, pcall, math.min, math.max, math.abs
local IsInRaid, IsInGroup = IsInRaid, IsInGroup
local issecretvalue = issecretvalue or function() return false end

local POLL_INTERVAL = 0.1 -- outside Edit Mode; hooks catch most changes sooner
local MAX_DEPTH = 3       -- raid container > group > member frame

local editModeActive = false
local selected -- "party" or "raid": the group frames previewed in Edit Mode, nil for none
local keepers = {} -- functions(frame): true if selecting that frame keeps the preview

local function FindSystem(test)
	for _, frame in ipairs(Systems.GetRegistered()) do
		if test(frame) then return frame end
	end
	return nil
end

-- Measuring -------------------------------------------------------------------------------------------------------------

local function Number(value)
	if issecretvalue(value) or type(value) ~= "number" then return nil end
	return value
end

-- Adds a frame's on-screen rectangle, in screen pixels, to the box.
local function AddRect(box, frame)
	if box.seen[frame] then return end
	box.seen[frame] = true

	local scale = Number(frame:GetEffectiveScale())
	local left, right = Number(frame:GetLeft()), Number(frame:GetRight())
	local top, bottom = Number(frame:GetTop()), Number(frame:GetBottom())
	if not (scale and left and right and top and bottom) then return end
	left, right, top, bottom = left * scale, right * scale, top * scale, bottom * scale

	if right - left < 1 or top - bottom < 1 then return end
	if right - left > box.screenWidth or top - bottom > box.screenHeight then return end -- mid-layout (3000x3000)
	-- Off screen: Hide Own Frame parks the player's frame there if Blizzard shows it again in combat.
	if right <= 0 or left >= box.screenWidth or top <= 0 or bottom >= box.screenHeight then return end

	box.left = box.left and min(box.left, left) or left
	box.right = box.right and max(box.right, right) or right
	box.top = box.top and max(box.top, top) or top
	box.bottom = box.bottom and min(box.bottom, bottom) or bottom
end

-- Every visible unit frame below `frame`. A unit frame's own children (its pet frame, auras) aren't looked into.
local function CollectUnitFrames(box, frame, depth)
	for _, child in ipairs({ frame:GetChildren() }) do
		if child:IsVisible() then
			if type(child.unit) == "string" then
				AddRect(box, child)
			elseif depth > 1 then
				CollectUnitFrames(box, child, depth - 1)
			end
		end
	end
end

local function NewBox()
	local scale = UIParent:GetEffectiveScale()
	return {
		seen = {},
		screenWidth = UIParent:GetWidth() * scale,
		screenHeight = UIParent:GetHeight() * scale,
	}
end

-- left, bottom, width, height in screen pixels of what a group system shows, or nil if it shows nothing.
local function Measure(system)
	if not (system and system:IsVisible()) then return nil end

	local box = NewBox()
	CollectUnitFrames(box, system, MAX_DEPTH)
	-- The raid style party frames, in case they aren't parented to the Party Frames system.
	local compactParty = _G.CompactPartyFrame
	if Systems.IsPartyFrames(system) and compactParty and compactParty:IsVisible() then
		CollectUnitFrames(box, compactParty, MAX_DEPTH)
	end
	-- Edit Mode previews that aren't made of unit frames: the system's own box.
	if not box.left and editModeActive then
		AddRect(box, system)
	end

	if not box.left then return nil end
	return box.left, box.bottom, box.right - box.left, box.top - box.bottom
end

-- Which group frames -----------------------------------------------------------------------------------------------------

local function Preferred()
	local party, raid = FindSystem(Systems.IsPartyFrames), FindSystem(Systems.IsRaidFrames)
	if editModeActive then
		if selected == "raid" then return raid, party end
		if selected == "party" then return party, raid end
		return nil, nil
	end
	if not IsInGroup() then return nil, nil end
	if IsInRaid() then return raid, party end
	return party, raid
end

-- The group system frame followed now, and its box (left, bottom, width, height in screen pixels); nil if none.
function GroupFrames.Get()
	local first, second = Preferred()
	for _, system in ipairs({ first or false, second or false }) do
		if system then
			local left, bottom, width, height = Measure(system)
			if left then return system, left, bottom, width, height end
		end
	end
	return nil
end

-- fn(frame) returns true for a frame that follows the group: selecting it in Edit Mode keeps the preview.
function GroupFrames.KeepPreviewWhenSelected(fn)
	keepers[#keepers + 1] = fn
end

local function KeepsPreview(frame)
	for _, fn in ipairs(keepers) do
		if fn(frame) then return true end
	end
	return false
end

-- Change tracking ---------------------------------------------------------------------------------------------------------

local listeners = {}
local wanted = {}
local last = {}
local poller

function GroupFrames.OnChanged(fn)
	listeners[#listeners + 1] = fn
end

local function Differs(a, b)
	if a == nil or b == nil then return a ~= b end
	return abs(a - b) > 0.01
end

local function Check()
	local system, left, bottom, width, height = GroupFrames.Get()
	if system == last.system and not (Differs(left, last.left) or Differs(bottom, last.bottom)
		or Differs(width, last.width) or Differs(height, last.height)) then
		return
	end
	last.system, last.left, last.bottom, last.width, last.height = system, left, bottom, width, height
	for _, fn in ipairs(listeners) do
		local ok, err = pcall(fn)
		if not ok then geterrorhandler()(err) end
	end
end

-- After a Blizzard layout, once it has finished placing every frame.
local checkQueued = false
local function CheckSoon()
	if checkQueued or next(wanted) == nil then return end
	checkQueued = true
	C_Timer.After(0, function()
		checkQueued = false
		Check()
	end)
end

local elapsed = 0
local function OnUpdate(_, delta)
	elapsed = elapsed + delta
	if not editModeActive and elapsed < POLL_INTERVAL then return end
	elapsed = 0
	Check()
end

local function UpdatePoller()
	if not poller then return end
	local active = next(wanted) ~= nil
	if active and not poller:IsShown() then
		last = {} -- start fresh: listeners run on the first check
		elapsed = 0
		poller:Show()
	elseif not active and poller:IsShown() then
		poller:Hide()
	end
end

-- owner: any key. While at least one owner wants the box, it's watched.
function GroupFrames.SetWanted(owner, isWanted)
	wanted[owner] = isWanted or nil
	UpdatePoller()
end

-- Hooks -------------------------------------------------------------------------------------------------------------------

ns.OnReady(function()
	local manager = EditModeManagerFrame
	editModeActive = manager and manager.IsEditModeActive and manager:IsEditModeActive() or false

	poller = CreateFrame("Frame")
	poller:Hide()
	poller:SetScript("OnUpdate", OnUpdate)
	poller:RegisterEvent("GROUP_ROSTER_UPDATE")
	poller:RegisterEvent("PLAYER_ENTERING_WORLD")
	poller:SetScript("OnEvent", CheckSoon) -- CheckSoon does nothing while the box isn't wanted
	UpdatePoller()

	if type(CompactRaidGroup_UpdateLayout) == "function" then
		hooksecurefunc("CompactRaidGroup_UpdateLayout", CheckSoon)
	end
	local container = _G.CompactRaidFrameContainer
	if container then
		if type(container.LayoutFrames) == "function" then
			hooksecurefunc(container, "LayoutFrames", CheckSoon)
		end
		container:HookScript("OnSizeChanged", CheckSoon)
	end
	if _G.PartyFrame then
		_G.PartyFrame:HookScript("OnSizeChanged", CheckSoon)
	end

	if manager then
		hooksecurefunc(manager, "SelectSystem", function(_, frame)
			if not frame then return end
			local previous = selected
			if Systems.IsRaidFrames(frame) then
				selected = "raid"
			elseif Systems.IsPartyFrames(frame) then
				selected = "party"
			elseif not KeepsPreview(frame) then
				selected = nil
			end
			if selected ~= previous then CheckSoon() end
		end)
		if type(manager.ClearSelectedSystem) == "function" then
			hooksecurefunc(manager, "ClearSelectedSystem", function()
				if selected ~= nil then
					selected = nil
					CheckSoon()
				end
			end)
		end
	end

	EventRegistry:RegisterCallback("EditMode.Enter", function()
		editModeActive = true
		selected = nil -- start where things sit while you're not in a group
		CheckSoon()
	end, GroupFrames)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		editModeActive = false
		selected = nil
		CheckSoon()
	end, GroupFrames)
end)
