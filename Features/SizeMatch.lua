-- Match Width / Match Height: an Edit Mode system keeps its on-screen width or height equal to another system's.
--
-- "stretch" systems resize each dimension directly. "scale" systems (icon-based: bags, micro menu) scale
-- uniformly to reach the target size, so they can follow either width or height, never both at once.
--
-- Besides a system, the target can be the current group (GROUP): the member frames of the Party or Raid Frames
-- showing right now, so the size follows the group as people join or leave.
local _, ns = ...

local Systems, Layouts, Combat = ns.Systems, ns.Layouts, ns.Combat

local SizeMatch = {}
ns.SizeMatch = SizeMatch

local DIMENSIONS = { "width", "height" }
local FIELD = { width = "widthMatch", height = "heightMatch" }
-- Stored in place of a system key: "Current Party or Raid Frames", the frames your group uses right now.
local GROUP = "group"
SizeMatch.GROUP = GROUP
local CUSTOM_FIELD = { width = "customWidth", height = "customHeight" }
local SIZE_EPSILON, SCALE_EPSILON = 0.05, 0.0005

local hooksecurefunc, ipairs, pairs, type, abs = hooksecurefunc, ipairs, pairs, type, math.abs

local modified = setmetatable({}, { __mode = "k" })     -- [frame] = { width = true, height = true, scale = true }
local sourceHooked = setmetatable({}, { __mode = "k" })
local targetHooked = setmetatable({}, { __mode = "k" })

local function GetSize(frame, dimension)
	if dimension == "width" then
		return frame:GetWidth()
	end
	return frame:GetHeight()
end

-- Party and Raid Frames ---------------------------------------------------------------------------------------------
-- Blizzard sizes the Party and Raid Frames to the members that are showing, so outside a group they collapse to
-- nothing. A match to them uses a full group instead: a full party, or a raid of the layout's View Raid Size,
-- worked out from Edit Mode's settings the way Blizzard lays them out: PartyFrameMixin (a VerticalLayoutFrame of
-- four member frames), CompactRaidGroup_UpdateLayout for raid style groups, and the raid container's flow layout
-- (EditModeManagerFrameMixin:UpdateRaidContainerFlow, FlowContainer_DoLayout). Only sizes, settings and Blizzard's
-- layout fields are read; nothing is changed.

local MEMBERS_PER_GROUP = MEMBERS_PER_RAID_GROUP or 5
local MAX_PARTY = MAX_PARTY_MEMBERS or 4
local MAX_RAID = MAX_RAID_MEMBERS or 40
local GROUP_TITLE_HEIGHT = 14 -- CompactRaidGroupTemplate's title, used when no group frame exists yet

local ceil, max = math.ceil, math.max

local function Num(value)
	if issecretvalue and issecretvalue(value) then return 0 end
	return type(value) == "number" and value or 0
end

-- A child's size in the group frame's coordinates.
local function SizeIn(owner, child, dimension)
	local own, scale = owner:GetEffectiveScale(), child:GetEffectiveScale()
	if not (own and own > 0 and scale) then return 0 end
	return GetSize(child, dimension) * scale / own
end

local function UnitSetting(frame, name)
	local setting = Enum.EditModeUnitFrameSetting and Enum.EditModeUnitFrameSetting[name]
	if setting == nil or not frame:HasSetting(setting) then return nil end
	local value = frame:GetSettingValue(setting)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

-- One raid style group of five (CompactRaidGroup_UpdateLayout): { width, height }.
local function GroupSize(memberWidth, memberHeight, title, horizontal, bordered)
	if horizontal then
		return memberWidth * MEMBERS_PER_GROUP + (bordered and 4 or 0), title + memberHeight
	end
	return memberWidth + (bordered and 8 or 0), title + memberHeight * MEMBERS_PER_GROUP + (bordered and 2 or 0)
end

-- A raid style member frame's size from its Edit Mode settings (DefaultCompactUnitFrameSetup). The member frames
-- themselves aren't sized until a group forms, so they can't be measured while you're on your own.
local function MemberSize(frame)
	return max(Num(UnitSetting(frame, "FrameWidth")), 72), max(Num(UnitSetting(frame, "FrameHeight")), 36)
end

local function SettingOn(frame, name)
	local value = UnitSetting(frame, name)
	return value == true or value == 1
end

local function RaidStylePartySize(party, dimension)
	local group = _G.CompactPartyFrame
	local title = group and group.title and group.title:GetHeight() or GROUP_TITLE_HEIGHT
	local memberWidth, memberHeight = MemberSize(party)
	local width, height = GroupSize(memberWidth, memberHeight, title, SettingOn(party, "UseHorizontalGroups"),
		SettingOn(party, "DisplayBorder"))
	if dimension == "width" then
		return width + Num(party.leftPadding) + Num(party.rightPadding)
	end
	return height + Num(party.topPadding) + Num(party.bottomPadding)
end

local PARTY_MEMBER_WIDTH, PARTY_MEMBER_HEIGHT = 120, 53 -- PartyMemberFrameTemplate

local function BlizzardStylePartySize(party, dimension)
	local width, height, count = PARTY_MEMBER_WIDTH, 0, 0
	local pool = party.PartyMemberFramePool
	if type(pool) == "table" and type(pool.EnumerateActive) == "function" then
		for member in pool:EnumerateActive() do
			count = count + 1
			width = max(width, SizeIn(party, member, "width"))
			height = height + max(SizeIn(party, member, "height"), PARTY_MEMBER_HEIGHT)
		end
	end
	if count == 0 then
		count, height = MAX_PARTY, PARTY_MEMBER_HEIGHT * MAX_PARTY
	end
	if dimension == "width" then
		return width + Num(party.leftPadding) + Num(party.rightPadding)
	end
	count = math.min(count, MAX_PARTY)
	return height + Num(party.spacing) * (count - 1) + Num(party.topPadding) + Num(party.bottomPadding)
end

-- Enum.ViewRaidSize values by name, so a size added in a later client (e.g. Twenty) is picked up too.
local VIEW_RAID_COUNTS = { Ten = 10, Twenty = 20, TwentyFive = 25, Thirty = 30, Forty = 40 }
local viewRaidMembers
local function ViewRaidMembers(raid)
	if not viewRaidMembers then
		viewRaidMembers = {}
		for name, count in pairs(VIEW_RAID_COUNTS) do
			local value = Enum.ViewRaidSize and Enum.ViewRaidSize[name]
			if value ~= nil then viewRaidMembers[value] = count end
		end
	end
	-- Edit Mode's View Raid Size (EditModeManagerFrameMixin:GetNumRaidMembersForcedShown), else a full raid.
	local value = UnitSetting(raid, "ViewRaidSize")
	local members = value ~= nil and viewRaidMembers[value] or MAX_RAID
	return math.min(max(members, 1), MAX_RAID)
end

local function RaidSize(raid, dimension)
	local memberWidth, memberHeight = MemberSize(raid)
	local members = ViewRaidMembers(raid)
	local hSpacing, vSpacing = Num(raid.flowHorizontalSpacing), Num(raid.flowVerticalSpacing)
	local displayType = UnitSetting(raid, "RaidGroupDisplayType")
	local types = Enum.RaidGroupDisplayType or {}
	local width, height

	if displayType == types.SeparateGroupsVertical or displayType == types.SeparateGroupsHorizontal then
		-- Every group gets a line of its own: side by side when vertical, stacked when horizontal.
		local horizontal = displayType == types.SeparateGroupsHorizontal
		local sample = _G.CompactRaidGroup1
		local title = sample and sample.title and sample.title:GetHeight() or GROUP_TITLE_HEIGHT
		if horizontal and ns.GroupLayout and ns.GroupLayout.TitlesBeside(raid) then
			title = 0 -- Group Titles Beside Groups: no title row
		end
		local groups = ceil(members / MEMBERS_PER_GROUP)
		local groupWidth, groupHeight = GroupSize(memberWidth, memberHeight, title, horizontal,
			SettingOn(raid, "DisplayBorder"))
		if horizontal then
			width, height = groupWidth, groupHeight * groups + vSpacing * (groups - 1)
		else
			width, height = groupWidth * groups + hSpacing * (groups - 1), groupHeight
		end
	else
		-- Combined groups flow up to Row Size frames per line.
		local perLine = Num(UnitSetting(raid, "RowSize"))
		perLine = perLine >= 1 and math.min(perLine, members) or members
		local lines = ceil(members / perLine)
		local along, across = perLine, lines
		if displayType == types.CombineGroupsVertical then
			width = memberWidth * across + hSpacing * (across - 1)
			height = memberHeight * along + vSpacing * (along - 1)
		else
			width = memberWidth * along + hSpacing * (along - 1)
			height = memberHeight * across + vSpacing * (across - 1)
		end
	end
	return dimension == "width" and width or height
end

-- The size to match: a full party, or a raid of the View Raid Size, for the Party or Raid Frames; otherwise the
-- frame's own.
local function MatchSize(target, dimension)
	local size
	if Systems.IsRaidFrames(target) then
		size = RaidSize(target, dimension)
	elseif Systems.IsPartyFrames(target) then
		if Systems.UsesRaidStylePartyFrames(target) then
			size = RaidStylePartySize(target, dimension)
		else
			size = BlizzardStylePartySize(target, dimension)
		end
	end
	if size and size > 0 then return size end
	return GetSize(target, dimension)
end

-- Rules ---------------------------------------------------------------------------------------------------------------

function SizeMatch.GetTarget(sourceKey, dimension)
	return Layouts.Get(sourceKey, FIELD[dimension])
end

-- True if sourceKey would end up depending on its own size through targetKey. Width and height count as one
-- graph, because a scaled system's width and height change together.
function SizeMatch.WouldCycle(sourceKey, targetKey)
	local visited = {}
	local function Reaches(key)
		if key == sourceKey then return true end
		if visited[key] then return false end
		visited[key] = true
		for _, dimension in ipairs(DIMENSIONS) do
			local nextKey = Layouts.Get(key, FIELD[dimension])
			if nextKey and Reaches(nextKey) then return true end
		end
		return false
	end
	return Reaches(targetKey)
end

function SizeMatch.SetTarget(sourceKey, dimension, targetKey, adapter)
	if targetKey and SizeMatch.WouldCycle(sourceKey, targetKey) then
		return
	end
	Layouts.Set(sourceKey, FIELD[dimension], targetKey)

	-- One scale can't satisfy two targets: picking one dimension clears the other.
	if targetKey and adapter and adapter.mode == "scale" then
		local other = dimension == "width" and "height" or "width"
		Layouts.Set(sourceKey, FIELD[other], nil)
	end
	ns.RequestRefresh()
end

-- Hooks ---------------------------------------------------------------------------------------------------------------

local function HookScale(frame)
	-- Edit Mode systems replace SetScale with their own field. Hooking it catches every scale setting change.
	if type(frame.SetScale) == "function" then
		hooksecurefunc(frame, "SetScale", ns.RequestRefresh)
	end
end

local function HookTarget(frame)
	if targetHooked[frame] then return end
	targetHooked[frame] = true
	frame:HookScript("OnSizeChanged", ns.RequestRefresh)
	-- Settings the match is worked out from (View Raid Size, Frame Width, Row Size) may not resize the frame,
	-- for example while it isn't shown in Edit Mode.
	if type(frame.UpdateSystemSetting) == "function" then
		hooksecurefunc(frame, "UpdateSystemSetting", ns.RequestRefresh)
	end
	HookScale(frame)
end

local function HookSource(frame, adapter)
	if sourceHooked[frame] then return end
	sourceHooked[frame] = true
	for _, method in ipairs(adapter.hooks) do
		if type(frame[method]) == "function" then
			hooksecurefunc(frame, method, ns.RequestRefresh)
		end
	end
	HookScale(frame)
	if adapter.mode == "scale" then
		-- A scaled system's own size (button count, orientation) decides the scale it needs.
		frame:HookScript("OnSizeChanged", ns.RequestRefresh)
	end
end

-- Scale ---------------------------------------------------------------------------------------------------------------

-- Sets a system frame's scale without running EditModeSystemMixin:SetScaleOverride. That override is Lua that
-- writes Edit Mode state, which would be tainted if run from here. SetScaleBase and SetPointBase are the
-- original widget methods. The frame's position is kept the same way the override keeps it.
local function SetScaleKeepingPosition(frame, newScale)
	local setScale = frame.SetScaleBase or frame.SetScale
	local setPoint = frame.SetPointBase or frame.SetPoint
	local oldScale = frame:GetScale()
	if abs(oldScale - newScale) < SCALE_EPSILON then return end

	local points = {}
	for i = 1, frame:GetNumPoints() do
		points[i] = { frame:GetPoint(i) }
	end

	setScale(frame, newScale)

	for _, p in ipairs(points) do
		setPoint(frame, p[1], p[2], p[3], (p[4] or 0) * oldScale / newScale, (p[5] or 0) * oldScale / newScale)
	end
end

-- Apply ---------------------------------------------------------------------------------------------------------------

local function Mark(frame, what, value)
	local m = modified[frame]
	if not m then
		if not value then return end
		m = {}
		modified[frame] = m
	end
	m[what] = value or nil
end

local function IsModified(frame, what)
	local m = modified[frame]
	return m ~= nil and m[what] == true
end

-- The target's size in screen pixels, or nil if it has no size yet. For GROUP: the box around the member frames
-- of the Party or Raid Frames your group uses now (Features/GroupFrames.lua), nil while you're not in a group.
local function TargetPixels(target, dimension)
	local size, scale
	if target == GROUP then
		local system, _, _, width, height = ns.GroupFrames.Get()
		if not system then return nil end
		size, scale = dimension == "width" and width or height, 1
	else
		size, scale = MatchSize(target, dimension), target:GetEffectiveScale()
	end
	if not (size and size > 0 and scale and scale > 0) then return nil end
	return size * scale
end

-- The target's size in the source frame's coordinate space, or nil if the target has no size yet.
local function TargetSizeFor(source, target, dimension)
	local pixels, sourceScale = TargetPixels(target, dimension), source:GetEffectiveScale()
	if not (pixels and sourceScale and sourceScale > 0) then
		return nil
	end
	return pixels / sourceScale
end

-- Size comes from the matched frame if there is one, otherwise from the custom size slider. Matched to the
-- current group while you're not in one, the custom size (or Blizzard's) is used.
local function ApplyStretch(frame, adapter, dimension, target, custom)
	local handler = adapter[dimension]
	if not handler then return end

	local size = custom
	if target == GROUP then
		size = TargetSizeFor(frame, target, dimension) or custom
	elseif target then
		size = TargetSizeFor(frame, target, dimension)
		if not size then return end -- keep the last good size
	end

	if size then
		if IsModified(frame, dimension) and abs(GetSize(frame, dimension) - size) < SIZE_EPSILON then
			return
		end
		Combat.Run(frame, function()
			Mark(frame, dimension, true)
			handler.apply(frame, size)
		end, frame)
	elseif IsModified(frame, dimension) then
		Combat.Run(frame, function()
			Mark(frame, dimension, false)
			handler.restore(frame)
		end, frame)
	end
end

local function ApplyScale(frame, adapter, dimension, target)
	local targetPixels = target and TargetPixels(target, dimension)
	if target == GROUP and not targetPixels then
		target = nil -- not in a group: Blizzard's scale
	end
	if target then
		local ownSize = GetSize(frame, dimension)
		local parent = frame:GetParent()
		local parentScale = parent and parent:GetEffectiveScale() or 1
		if not (ownSize and ownSize > 0 and targetPixels and parentScale > 0) then
			return -- keep the last good scale
		end
		local scale = targetPixels / (ownSize * parentScale)
		Combat.Run(frame, function()
			Mark(frame, "scale", true)
			SetScaleKeepingPosition(frame, scale)
		end, frame)
	elseif IsModified(frame, "scale") then
		Combat.Run(frame, function()
			Mark(frame, "scale", false)
			SetScaleKeepingPosition(frame, adapter.naturalScale(frame))
		end, frame)
	end
end

local function Refresh()
	local wantsGroup = false
	for _, frame in ipairs(Systems.GetRegistered()) do
		local adapter = Systems.GetSizeAdapter(frame)
		if adapter and frame.systemInfo ~= nil then
			HookSource(frame, adapter)

			local sourceKey = Systems.KeyFor(frame)
			local blocked = {}
			local targets = {}
			for _, dimension in ipairs(DIMENSIONS) do
				blocked[dimension] = Systems.SizeBlockedReason(frame, adapter, dimension) ~= nil
				local targetKey = not blocked[dimension] and SizeMatch.GetTarget(sourceKey, dimension)
				if targetKey == GROUP then
					wantsGroup = true
					targets[dimension] = GROUP
				else
					local target = targetKey and Systems.FrameFor(targetKey)
					if target and target ~= frame then
						HookTarget(target)
						targets[dimension] = target
					end
				end
			end

			if adapter.mode == "scale" then
				if targets.width then
					ApplyScale(frame, adapter, "width", targets.width)
				else
					ApplyScale(frame, adapter, "height", targets.height)
				end
			else
				for _, dimension in ipairs(DIMENSIONS) do
					local custom = not blocked[dimension] and adapter[dimension] and adapter[dimension].custom
						and Layouts.Get(sourceKey, CUSTOM_FIELD[dimension])
					ApplyStretch(frame, adapter, dimension, targets[dimension], type(custom) == "number" and custom or nil)
				end
			end
		end
	end
	ns.GroupFrames.SetWanted(SizeMatch, wantsGroup)
end

ns.RegisterRefresher(Refresh)
-- Selecting a frame matched to the current group in Edit Mode keeps the group preview.
ns.GroupFrames.KeepPreviewWhenSelected(function(frame)
	if not (Systems.GetSizeAdapter(frame) and frame.systemInfo ~= nil) then return false end
	local key = Systems.KeyFor(frame)
	for _, dimension in ipairs(DIMENSIONS) do
		if SizeMatch.GetTarget(key, dimension) == GROUP then return true end
	end
	return false
end)
-- The group's frames moved, resized or switched between party and raid.
ns.GroupFrames.OnChanged(Refresh)

-- Panel rows ----------------------------------------------------------------------------------------------------------

local LABELS = { width = "MATCH_WIDTH", height = "MATCH_HEIGHT" }

for order, dimension in ipairs(DIMENSIONS) do
	ns.RegisterOption({
		kind = "dropdown",
		order = 10 + order,
		appliesTo = function(system)
			return Systems.SupportsDimension(Systems.GetSizeAdapter(system), dimension)
		end,
		label = function()
			return ns.L[LABELS[dimension]]
		end,
		disabledReason = function(system)
			return Systems.SizeBlockedReason(system, Systems.GetSizeAdapter(system), dimension)
		end,
		get = function(system)
			return SizeMatch.GetTarget(Systems.KeyFor(system), dimension) or false
		end,
		set = function(system, value)
			SizeMatch.SetTarget(Systems.KeyFor(system), dimension, value or nil, Systems.GetSizeAdapter(system))
		end,
		choices = function(system)
			local sourceKey = Systems.KeyFor(system)
			local current = SizeMatch.GetTarget(sourceKey, dimension)
			local list = { { value = false, text = NONE }, { value = GROUP, text = ns.L.MATCH_CURRENT_GROUP } }
			for _, entry in ipairs(Systems.List()) do
				local eligible = entry.key ~= sourceKey
					and (entry.frame:IsShown() or entry.key == current)
					and not SizeMatch.WouldCycle(sourceKey, entry.key)
				if eligible then
					list[#list + 1] = { value = entry.key, text = entry.name }
				end
			end
			return list
		end,
	})
end

-- Custom size sliders (e.g. Bar Width on the cast bar) ---------------------------------------------------------------

local CUSTOM_LABELS = { width = "BAR_WIDTH" }

for order, dimension in ipairs(DIMENSIONS) do
	-- The custom size of a stretch system's dimension, or nil (never false: appliesTo checks for nil).
	local function Custom(system)
		local adapter = Systems.GetSizeAdapter(system)
		local handler = adapter and adapter.mode == "stretch" and adapter[dimension]
		return handler and handler.custom or nil
	end

	if CUSTOM_LABELS[dimension] then
		ns.RegisterOption({
			kind = "slider",
			order = 8 + order,
			appliesTo = function(system)
				return Custom(system) ~= nil
			end,
			label = function()
				return ns.L[CUSTOM_LABELS[dimension]]
			end,
			disabledReason = function(system)
				local reason = Systems.SizeBlockedReason(system, Systems.GetSizeAdapter(system), dimension)
				if reason then return reason end
				-- Matched to the current group, the slider sets the size used while you're not in one.
				local target = SizeMatch.GetTarget(Systems.KeyFor(system), dimension)
				if target and target ~= GROUP then
					return ns.L.BAR_WIDTH_MATCHED_TOOLTIP
				end
				return nil
			end,
			range = function(system)
				local custom = Custom(system)
				return custom.min, custom.max, custom.step
			end,
			minText = NARROW,
			maxText = WIDE,
			get = function(system)
				local value = Layouts.Get(Systems.KeyFor(system), CUSTOM_FIELD[dimension])
				if type(value) == "number" then return value end
				return Custom(system).natural(system)
			end,
			set = function(system, value)
				-- Back at Blizzard's own size: store nothing, so the bar follows Blizzard's look again.
				if abs(value - Custom(system).natural(system)) < 0.5 then value = nil end
				Layouts.Set(Systems.KeyFor(system), CUSTOM_FIELD[dimension], value)
				ns.RequestRefresh()
			end,
		})
	end
end

-- Hook every target that any stored rule references, even for systems not loaded yet when a rule was saved.
ns.OnReady(function()
	for _, entries in pairs(ns.db.layouts) do
		for _, entry in pairs(entries) do
			for _, field in pairs(FIELD) do
				local target = entry[field] and Systems.FrameFor(entry[field])
				if target then HookTarget(target) end
			end
		end
	end
end)
