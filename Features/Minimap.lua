-- Minimap options.
--
-- Addon Compartment Beside Calendar moves the addon compartment button from under (or over) the calendar button to
-- its right, in the strip at the end of the zone header. Blizzard places it in MinimapCluster:SetHeaderUnderneath,
-- so EditTime moves it again after that, and turning the option off puts back Blizzard's own anchor.
--
-- Square Minimap turns the round minimap into a square with rounded corners that fills the space Edit Mode gives it.
--
-- Blizzard's minimap is a 198x198 map, masked to a circle, inside a ring (MinimapCompassTexture) that's 253x253 in
-- WoW Forever. The ring's container is that size too, and it's what the Edit Mode selection box is built around.
-- EditTime fades out the ring, grows the map to fill the container, masks it to a rounded square, and draws the
-- ring's bronze band around it as a square: corner and edge pieces from Media/SquareMinimap (built by
-- tools/build_square_minimap.py), so it stays sharp at every Size setting. Turning it off puts back Blizzard's map
-- size, ring and mask exactly.
--
-- Blizzard rebuilds the ring and mask in MinimapCluster:UpdateMinimapConfig (when rotation is toggled), so EditTime
-- reapplies after it. The minimap isn't protected, so all of this works in combat too. The hybrid map Blizzard shows
-- in some caves and buildings has its own round mask, which gets the square one as well.
--
-- The addon compartment button hangs below the clock into the top of that space, so the square starts below it and
-- stays centered. The day and night indicator moves into the square's top right corner.
--
-- GetMinimapShape is the convention addons with minimap buttons use to place them around the edge; EditTime answers
-- "SQUARE" while this is on, and asks LibDBIcon to put its buttons back on the new edge.
local _, ns = ...

local Systems, Layouts = ns.Systems, ns.Layouts
local L = ns.L

local FIELD = "squareMinimap"
local COMPARTMENT_FIELD = "compartmentBesideCalendar"
local SYS = Enum.EditModeSystem or {}

local MEDIA = "Interface\\AddOns\\EditTime\\Media\\SquareMinimap\\"
local HYBRID_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- Matches tools/build_square_minimap.py, in UI units.
local BAND = 7      -- thickness of the bronze band; the map runs under its middle
local PAD = 2       -- soft shadow outside the band
local PIECE = 16    -- size of a corner piece, shadow included

local DIEL_X, DIEL_Y = 55, 86   -- Blizzard's own offsets for the day and night indicator (Camelot/Diel.lua)
local GAP = 2                    -- space left between the addon compartment and the square

local ipairs, type, min, max, pcall = ipairs, type, math.min, math.max, pcall

local enabled = false
local compartmentBeside = false
local compartmentMoved = false
local applied = false
local original           -- Blizzard's map size and anchors, saved the first time EditTime changes them
local border             -- EditTime's frame with the square band
local previousShape      -- whatever GetMinimapShape was before EditTime set it
local lastSide           -- the map size EditTime last set, so addon buttons are only moved when it changes

local function IsMinimapSystem(system)
	return SYS.Minimap ~= nil and system.system == SYS.Minimap
end

-- Border ---------------------------------------------------------------------------------------------------------------

-- Texture coordinates for each piece: the corner and edge art are drawn for the top left and the top edge.
local CORNERS = {
	{ "TOPLEFT", -PAD, PAD, 0, 1, 0, 1 },
	{ "TOPRIGHT", PAD, PAD, 1, 0, 0, 1 },
	{ "BOTTOMLEFT", -PAD, -PAD, 0, 1, 1, 0 },
	{ "BOTTOMRIGHT", PAD, -PAD, 1, 0, 1, 0 },
}

local function CreateBorder(minimap)
	local frame = CreateFrame("Frame", nil, minimap)
	local inset = BAND / 2
	frame:SetPoint("TOPLEFT", minimap, "TOPLEFT", -inset, inset)
	frame:SetPoint("BOTTOMRIGHT", minimap, "BOTTOMRIGHT", inset, -inset)
	-- Above the map and the ring's backdrop, but below the day and night indicator that sits on the corner.
	local backdrop = MinimapBackdrop
	local level = (backdrop and backdrop:GetFrameLevel() or minimap:GetFrameLevel()) + 1
	local diel = MinimapCluster and MinimapCluster.DielFrame
	if diel then
		level = math.max(minimap:GetFrameLevel() + 1, math.min(level, diel:GetFrameLevel() - 1))
	end
	frame:SetFrameLevel(level)

	for _, c in ipairs(CORNERS) do
		local texture = frame:CreateTexture(nil, "ARTWORK")
		texture:SetTexture(MEDIA .. "Corner")
		texture:SetSize(PIECE, PIECE)
		texture:SetPoint(c[1], frame, c[1], c[2], c[3])
		texture:SetTexCoord(c[4], c[5], c[6], c[7])
	end

	local reach = PIECE - PAD -- how far each corner piece reaches along its sides
	local function Edge(point1, x1, y1, point2, x2, y2, ...)
		local texture = frame:CreateTexture(nil, "ARTWORK")
		texture:SetTexture(MEDIA .. "Edge")
		texture:SetPoint(point1, frame, point1, x1, y1)
		texture:SetPoint(point2, frame, point2, x2, y2)
		texture:SetTexCoord(...)
		return texture
	end
	Edge("TOPLEFT", reach, PAD, "TOPRIGHT", -reach, PAD, 0, 1, 0, 1):SetHeight(PIECE)
	Edge("BOTTOMLEFT", reach, -PAD, "BOTTOMRIGHT", -reach, -PAD, 0, 1, 1, 0):SetHeight(PIECE)
	-- The side pieces turn the strip a quarter turn: the outside of the band faces out on each side.
	Edge("TOPLEFT", -PAD, -reach, "BOTTOMLEFT", -PAD, reach, 0, 0, 1, 0, 0, 1, 1, 1):SetWidth(PIECE)
	Edge("TOPRIGHT", PAD, -reach, "BOTTOMRIGHT", PAD, reach, 0, 1, 1, 1, 0, 0, 1, 0):SetWidth(PIECE)

	return frame
end

-- Applying -------------------------------------------------------------------------------------------------------------

local function SetRingShown(shown)
	local alpha = shown and 1 or 0
	if MinimapCompassTexture then MinimapCompassTexture:SetAlpha(alpha) end
	if MinimapCompassTextureUnderlay then MinimapCompassTextureUnderlay:SetAlpha(alpha) end
end

local function SetHybridMask(square)
	local hybrid = HybridMinimap
	local mask = hybrid and hybrid.CircleMask
	if mask and type(mask.SetTexture) == "function" then
		mask:SetTexture(square and (MEDIA .. "Mask") or HYBRID_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	end
end

local function SquareShape()
	return "SQUARE"
end

-- How far the addon compartment reaches down into the container, in the container's units.
local function CompartmentOverlap(container)
	local compartment = AddonCompartmentFrame
	if not compartment or not compartment:IsShown() then return 0 end
	local top, bottom = container:GetTop(), compartment:GetBottom()
	local left, right = container:GetLeft(), container:GetRight()
	local cLeft, cRight = compartment:GetLeft(), compartment:GetRight()
	if not (top and bottom and left and right and cLeft and cRight) then return 0 end
	local scale, cScale = container:GetEffectiveScale(), compartment:GetEffectiveScale()
	if cRight * cScale <= left * scale or cLeft * cScale >= right * scale then return 0 end
	local overlap = (top * scale - bottom * cScale) / scale
	if overlap <= 0 then return 0 end
	return overlap + GAP
end

local function PlaceDiel(container, square)
	local diel = MinimapCluster.DielFrame
	if not diel then return end
	local scale = container:GetScale()
	if not scale or scale <= 0 then scale = 1 end
	diel:ClearAllPoints()
	if square then
		-- The indicator keeps its own size at every Size setting; tuck it into the corner so its edge meets the
		-- outside of the band.
		local inset = diel:GetWidth() / 2 - (BAND / 2) * scale
		diel:SetPoint("CENTER", Minimap, "TOPRIGHT", -inset, -inset)
	else
		diel:SetPoint("CENTER", DIEL_X * scale, DIEL_Y * scale)
	end
end

-- LibDBIcon only reads GetMinimapShape when it places a button, so ask it to place them again.
local function RefreshAddonButtons()
	local lib = LibStub and LibStub("LibDBIcon-1.0", true)
	if not lib or type(lib.GetButtonList) ~= "function" or type(lib.Refresh) ~= "function" then return end
	for _, name in ipairs(lib:GetButtonList()) do
		pcall(lib.Refresh, lib, name)
	end
end

local function Apply()
	local cluster = MinimapCluster
	local container = cluster and cluster.MinimapContainer
	local minimap = Minimap
	if not container or not minimap then return end

	if enabled then
		if not original then
			original = { size = { minimap:GetSize() }, points = {} }
			for i = 1, minimap:GetNumPoints() do
				original.points[i] = { minimap:GetPoint(i) }
			end
		end
		local width, height = container:GetSize()
		local side = max(min(width, height - CompartmentOverlap(container)) - BAND, 1)
		minimap:SetSize(side, side)
		minimap:ClearAllPoints()
		minimap:SetPoint("BOTTOM", container, "BOTTOM", 0, BAND / 2)
		minimap:SetMaskTexture(MEDIA .. "Mask")
		SetRingShown(false)
		border = border or CreateBorder(minimap)
		border:Show()
		SetHybridMask(true)
		PlaceDiel(container, true)
		if not applied then
			previousShape = GetMinimapShape
			GetMinimapShape = SquareShape
			applied = true
		end
		if side ~= lastSide then
			lastSide = side
			RefreshAddonButtons()
		end
	elseif applied then
		applied = false
		lastSide = nil
		if border then border:Hide() end
		SetRingShown(true)
		SetHybridMask(false)
		if original then
			minimap:SetSize(original.size[1], original.size[2])
			minimap:ClearAllPoints()
			for _, point in ipairs(original.points) do
				minimap:SetPoint(point[1], point[2], point[3], point[4], point[5])
			end
		end
		PlaceDiel(container, false)
		-- Blizzard's own setup puts back the round mask for the current rotation setting.
		if type(cluster.UpdateMinimapConfig) == "function" then
			cluster:UpdateMinimapConfig()
		end
		if GetMinimapShape == SquareShape then
			GetMinimapShape = previousShape
		end
		RefreshAddonButtons()
	end
end

-- Addon compartment ----------------------------------------------------------------------------------------------------

local function IsHeaderUnderneath()
	local cluster, setting = MinimapCluster, Enum.EditModeMinimapSetting
	if not cluster or not setting or type(cluster.GetSettingValueBool) ~= "function" then return false end
	local ok, value = pcall(cluster.GetSettingValueBool, cluster, setting.HeaderUnderneath)
	return ok and value == true
end

local function PlaceCompartment()
	local compartment, calendar = AddonCompartmentFrame, GameTimeFrame
	if not compartment or not calendar then return end
	if compartmentBeside then
		compartment:ClearAllPoints()
		compartment:SetPoint("LEFT", calendar, "RIGHT", -1, 0)
		compartmentMoved = true
	elseif compartmentMoved then
		compartmentMoved = false
		-- Blizzard's anchors from MinimapCluster:SetHeaderUnderneath (Camelot/Minimap.lua).
		compartment:ClearAllPoints()
		if IsHeaderUnderneath() then
			compartment:SetPoint("BOTTOM", calendar, "TOP", 0, -1)
		else
			compartment:SetPoint("TOP", calendar, "BOTTOM", 0, 1)
		end
	end
end

-- Refreshing -----------------------------------------------------------------------------------------------------------

local function Update()
	-- The compartment goes first, since the square makes room for it.
	PlaceCompartment()
	if enabled or applied then Apply() end
end

local function Refresh()
	local square, beside = false, false
	for _, system in ipairs(Systems.GetRegistered()) do
		if IsMinimapSystem(system) then
			local key = Systems.KeyFor(system)
			square = Layouts.Get(key, FIELD) == true
			beside = Layouts.Get(key, COMPARTMENT_FIELD) == true
			break
		end
	end
	enabled, compartmentBeside = square, beside
	Update()
end

ns.RegisterRefresher(Refresh)

ns.OnReady(function()
	local function Reapply()
		if enabled then Apply() end
	end

	-- Blizzard rebuilds the ring when rotation is toggled, re-anchors the container when the header moves below the
	-- map, and moves the day and night indicator when the Size setting changes.
	local cluster = MinimapCluster
	if cluster then
		for _, method in ipairs({ "UpdateMinimapConfig", "SetEditModeScale" }) do
			if type(cluster[method]) == "function" then
				hooksecurefunc(cluster, method, Reapply)
			end
		end
		-- This one also puts the addon compartment back under or over the calendar.
		if type(cluster.SetHeaderUnderneath) == "function" then
			hooksecurefunc(cluster, "SetHeaderUnderneath", function()
				if compartmentBeside then PlaceCompartment() end
				Reapply()
			end)
		end
	end

	-- The addon compartment only shows when an addon uses it.
	local compartment = AddonCompartmentFrame
	if compartment then
		compartment:HookScript("OnShow", Reapply)
		compartment:HookScript("OnHide", Reapply)
	end

	-- Positions aren't known until the first frame is drawn.
	C_Timer.After(0, Reapply)

	-- The hybrid map loads on demand.
	if HybridMinimap then
		SetHybridMask(enabled)
	else
		local watcher = CreateFrame("Frame")
		watcher:RegisterEvent("ADDON_LOADED")
		watcher:SetScript("OnEvent", function(self, _, name)
			if name ~= "Blizzard_HybridMinimap" then return end
			self:UnregisterEvent("ADDON_LOADED")
			if enabled then SetHybridMask(true) end
		end)
	end
end)

-- Options ------------------------------------------------------------------------------------------------------------

ns.RegisterOption({
	kind = "checkbox",
	order = 31,
	appliesTo = IsMinimapSystem,
	label = function() return L.COMPARTMENT_BESIDE_CALENDAR end,
	get = function(system) return Layouts.Get(Systems.KeyFor(system), COMPARTMENT_FIELD) == true end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), COMPARTMENT_FIELD, value or nil)
		ns.RequestRefresh()
	end,
})

ns.RegisterOption({
	kind = "checkbox",
	order = 30,
	appliesTo = IsMinimapSystem,
	label = function() return L.SQUARE_MINIMAP end,
	get = function(system) return Layouts.Get(Systems.KeyFor(system), FIELD) == true end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD, value or nil)
		ns.RequestRefresh()
	end,
})
