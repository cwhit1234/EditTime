-- Cooldown Manager options (Essential Cooldowns, Utility Cooldowns and Tracked Buffs):
--   * Hide Cooldown Swipe: no dark sweep across the icons while a spell is on cooldown or a buff runs down. The
--     countdown still shows.
--   * Center Icons: the icons that are showing always sit centered in the element, horizontal or vertical, with
--     each row (or column) centered on its own, so a short last row sits in the middle too.
--
-- Blizzard lays the icons out (GridLayoutFrameMixin) only when the whole viewer refreshes. An icon that hides
-- afterwards keeps its slot, and an icon without a texture is laid out like any other, which leaves holes between
-- icons. Tracked Buffs keeps a slot for every buff on purpose, even while it's hidden because it isn't active.
-- With Center Icons, EditTime places the showing icons itself, right after Blizzard's layout and whenever an
-- icon shows, hides or changes its texture. Icons without a texture are faded out and get no slot.
--
-- Only the icon frames are touched (SetPoint, SetAlpha, SetDrawSwipe on their Cooldown). They aren't protected and
-- aren't part of the managed layout: the viewer itself keeps Blizzard's size and position, so Width Match and the
-- bottom managed frames see exactly what Blizzard laid out. All work is event driven; nothing runs per frame.
local _, ns = ...

local Systems, Layouts = ns.Systems, ns.Layouts
local L = ns.L

local FIELD_SWIPE, FIELD_CENTER = "cdmHideSwipe", "cdmCenterIcons"
local SYS = Enum.EditModeSystem or {}
local INDICES = Enum.EditModeCooldownViewerSystemIndices or {}

local ipairs, type, floor, min, sort = ipairs, type, math.floor, math.min, table.sort
local hooksecurefunc = hooksecurefunc

local hideSwipe = setmetatable({}, { __mode = "k" }) -- [viewer] = true
local center = setmetatable({}, { __mode = "k" })    -- [viewer] = true
local faded = setmetatable({}, { __mode = "k" })     -- [item] = true while EditTime has it at alpha 0
local viewerHooked = setmetatable({}, { __mode = "k" })
local itemHooked = setmetatable({}, { __mode = "k" })
local placing = setmetatable({}, { __mode = "k" })   -- [viewer] = true while EditTime is placing its icons
local hadIcon = setmetatable({}, { __mode = "k" })   -- [item] = whether it had a texture when last checked

local function Plain(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

local function IsCooldownViewer(system)
	return SYS.CooldownViewer ~= nil and system.system == SYS.CooldownViewer
		and (system.systemIndex == INDICES.Essential or system.systemIndex == INDICES.Utility
			or system.systemIndex == INDICES.BuffIcon)
end

local function Items(viewer)
	local list = {}
	local pool = viewer.itemFramePool
	if type(pool) == "table" and type(pool.EnumerateActive) == "function" then
		for item in pool:EnumerateActive() do list[#list + 1] = item end
	end
	return list
end

-- Hide Cooldown Swipe ----------------------------------------------------------------------------------------------

local function ApplySwipe(item)
	local viewer = item:GetParent()
	local cooldown = item.Cooldown
	if not (cooldown and cooldown.SetDrawSwipe) then return end
	if hideSwipe[viewer] then
		cooldown:SetDrawSwipe(false)
	elseif type(item.cooldownShowSwipe) == "boolean" then
		cooldown:SetDrawSwipe(item.cooldownShowSwipe) -- what Blizzard last set (RefreshSpellCooldownInfo)
	else
		cooldown:SetDrawSwipe(true) -- Tracked Buffs never turns it off
	end
end

-- Center Icons -----------------------------------------------------------------------------------------------------

local function HasIcon(item)
	local icon = item.Icon
	if not (icon and icon.GetTexture) then return true end
	local texture = icon:GetTexture()
	if issecretvalue and issecretvalue(texture) then return true end
	return texture ~= nil
end

local function ByLayoutIndex(a, b)
	return (a.layoutIndex or 0) < (b.layoutIndex or 0)
end

local function Unfade(item)
	if faded[item] then
		faded[item] = nil
		item:SetAlpha(1)
	end
end

-- Where the showing icons go: centered (EditTime), or Blizzard's grid from its corner when centering is turned off.
local function Arrange(viewer, centered)
	if placing[viewer] then return end
	placing[viewer] = true

	local editing = viewer.isEditing
	local shown = {}
	for _, item in ipairs(Items(viewer)) do
		local hasIcon = HasIcon(item)
		hadIcon[item] = hasIcon
		if item:IsShown() then
			if editing or hasIcon or not centered then
				Unfade(item)
				shown[#shown + 1] = item
			else
				faded[item] = true
				item:SetAlpha(0)
			end
		end
	end

	local count = #shown
	if count > 0 then
		sort(shown, ByLayoutIndex)
		local stride = Plain(viewer.stride)
		stride = (type(stride) == "number" and stride >= 1) and floor(stride) or count
		local padding = Plain(viewer.childXPadding)
		padding = type(padding) == "number" and padding or 0
		local width, height = shown[1]:GetWidth(), shown[1]:GetHeight()
		local stepX, stepY = width + padding, height + padding
		local horizontal = viewer.isHorizontal ~= false
		local right = viewer.layoutFramesGoingRight ~= false
		local up = viewer.layoutFramesGoingUp == true
		local lines = floor((count - 1) / stride) + 1
		local corner = (up and "BOTTOM" or "TOP") .. (right and "LEFT" or "RIGHT")

		for k, item in ipairs(shown) do
			local line, pos = floor((k - 1) / stride), (k - 1) % stride
			local inLine = min(stride, count - line * stride)
			-- Offset along the line, centered on the line, and across the lines, centered on the block.
			local along = centered and pos - (inLine - 1) / 2 or pos
			local across = centered and line - (lines - 1) / 2 or line
			local x, y
			if horizontal then
				x = along * stepX * (right and 1 or -1)
				y = across * stepY * (up and 1 or -1)
			else
				x = across * stepX * (right and 1 or -1)
				y = along * stepY * (up and 1 or -1)
			end
			-- Offsets are in the icon's own scale, like Blizzard's grid layout.
			item:ClearAllPoints()
			if centered then
				item:SetPoint("CENTER", viewer, "CENTER", x, y)
			else
				item:SetPoint(corner, viewer, corner, x, y)
			end
		end
	end

	placing[viewer] = nil
end

local function Place(viewer)
	if center[viewer] then Arrange(viewer, true) end
end

-- Back to Blizzard's grid without calling its Lua (the viewer is a managed frame): the same rows and columns from
-- the same corner, which is what its next layout gives too.
local function Restore(viewer)
	for _, item in ipairs(Items(viewer)) do Unfade(item) end
	Arrange(viewer, false)
end

-- Hooks --------------------------------------------------------------------------------------------------------------

local function HookItem(item)
	if itemHooked[item] then return end
	itemHooked[item] = true
	local function Changed()
		local viewer = item:GetParent()
		if center[viewer] then Place(viewer) end
	end
	item:HookScript("OnShow", Changed)
	item:HookScript("OnHide", Changed)
	if type(item.RefreshSpellTexture) == "function" then
		-- Runs on every data refresh, so only re-place when the icon gains or loses its texture.
		hooksecurefunc(item, "RefreshSpellTexture", function()
			if HasIcon(item) ~= hadIcon[item] then Changed() end
		end)
	end
	-- Essential and Utility set their cooldowns in RefreshSpellCooldownInfo, Tracked Buffs in RefreshCooldownInfo.
	for _, method in ipairs({ "RefreshSpellCooldownInfo", "RefreshCooldownInfo" }) do
		if type(item[method]) == "function" then
			hooksecurefunc(item, method, function()
				if hideSwipe[item:GetParent()] then ApplySwipe(item) end
			end)
		end
	end
end

local function HookItems(viewer)
	for _, item in ipairs(Items(viewer)) do HookItem(item) end
end

local function HookViewer(viewer)
	if viewerHooked[viewer] then return end
	viewerHooked[viewer] = true
	-- New icons are acquired from the pool when the viewer refreshes; Layout runs right after.
	if type(viewer.OnAcquireItemFrame) == "function" then
		hooksecurefunc(viewer, "OnAcquireItemFrame", function(_, item)
			if hideSwipe[viewer] or center[viewer] then HookItem(item) end
		end)
	end
	if type(viewer.Layout) == "function" then
		hooksecurefunc(viewer, "Layout", function()
			if center[viewer] then Place(viewer) end
		end)
	end
end

-- Refreshing ---------------------------------------------------------------------------------------------------------

local function Refresh()
	for _, viewer in ipairs(Systems.GetRegistered()) do
		if IsCooldownViewer(viewer) then
			local key = Systems.KeyFor(viewer)
			local swipe = Layouts.Get(key, FIELD_SWIPE) == true
			local centered = Layouts.Get(key, FIELD_CENTER) == true
			local wasSwipe, wasCentered = hideSwipe[viewer], center[viewer]
			hideSwipe[viewer] = swipe or nil
			center[viewer] = centered or nil

			if swipe or centered then
				HookViewer(viewer)
				HookItems(viewer)
			end
			if swipe or wasSwipe then
				for _, item in ipairs(Items(viewer)) do ApplySwipe(item) end
			end
			if centered then
				Place(viewer)
			elseif wasCentered then
				Restore(viewer)
			end
		end
	end
end

ns.RegisterRefresher(Refresh)

-- Options ------------------------------------------------------------------------------------------------------------

local function Option(order, field, label)
	ns.RegisterOption({
		kind = "checkbox",
		order = order,
		appliesTo = IsCooldownViewer,
		label = function() return L[label] end,
		get = function(system) return Layouts.Get(Systems.KeyFor(system), field) == true end,
		set = function(system, value)
			Layouts.Set(Systems.KeyFor(system), field, value or nil)
			ns.RequestRefresh()
		end,
	})
end

Option(46, FIELD_SWIPE, "CDM_HIDE_SWIPE")
Option(47, FIELD_CENTER, "CDM_CENTER_ICONS")
