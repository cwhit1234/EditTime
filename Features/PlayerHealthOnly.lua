-- Only Show Health Bar (Player Frame): one health bar in a bronze frame with a single opening, no power bar and no
-- line between the bars.
--
-- Blizzard's frame art has two openings with a bronze line between them, so it can't just be stretched over. EditTime
-- draws its own copy of the frame instead (Media/PlayerHealthOnly/Frame.tga, built by
-- tools/build_player_health_only.py from the client's art export): the round ring frame, bronze, with the line
-- painted out so the two openings are one. Blizzard's own frame art is faded underneath.
--
-- What Blizzard draws to fit its frame is refitted to this one, from textures built with it, while Blizzard keeps
-- showing, hiding, tinting and pulsing them as usual: the combat and threat glow around the frame (FrameFlash), the
-- resting and in-combat pulse on the portrait and name plate (StatusTexture), and the health bar trim
-- (HealthBarMask), which also trims incoming heals, absorbs and the health loss animation to the opening.
--
-- Everything is placed from the portrait, so it lines up whatever offsets this client uses: the copy's ring is
-- centered on the portrait, and the health bar (with its container and mask) is anchored into the copy's opening.
-- The power bar is faded, not hidden, because Blizzard shows it again on its own updates, and it stops answering the
-- mouse so hovering where it was shows the health text.
--
-- Blizzard's code keeps running as usual. Right after it lays out the bars (PlayerFrame_Update*Visuals, and the art
-- changes that call them) EditTime places the health bar again. Turning the option off hands the layout back to
-- Blizzard's own functions. Left alone: vehicles (their own art) and an alternate power bar (Blizzard's class
-- resource art).
--
-- The bars are children of the secure Player Frame, so their anchors change through Combat.Run.
local _, ns = ...

local Systems, Layouts, Combat = ns.Systems, ns.Layouts, ns.Combat
local L = ns.L

local hooksecurefunc, ipairs, type, pcall = hooksecurefunc, ipairs, type, pcall

local FIELD = "playerHealthOnly"
local SYS = Enum.EditModeSystem or {}
local UNIT_INDICES = Enum.EditModeUnitFrameSystemIndices or {}
local MEDIA = "Interface\\AddOns\\EditTime\\Media\\PlayerHealthOnly\\"
local ART, GLOW, STATUS, MASK = MEDIA .. "Frame", MEDIA .. "Glow", MEDIA .. "Status", MEDIA .. "Mask"
-- Layout of the copy, in UI units from its top left corner (printed by tools/build_player_health_only.py).
local ART_WIDTH, ART_HEIGHT = 196, 81
local ART_U, ART_V = 392 / 512, 162 / 256 -- the art's corner in the texture file
local RING_X, RING_Y = 39.5, 41           -- the ring's center
local OPENING_LEFT, OPENING_TOP, OPENING_RIGHT, OPENING_BOTTOM = 77, 31.5, 192, 62.5
-- The health bar, against that. Across, it spans exactly the opening (77.5 to 193.5; the art's opening has a straight
-- edge at the ring all the way down), so the fill shows the true percentage: 50% health fills half of it. The bar
-- keeps Blizzard's own art, with its shaded ends showing as they do on Blizzard's frame. Its top and bottom edges are
-- shaded too, and Blizzard hides part of that by making its bar taller than its opening; here the bar reaches 10 past
-- the opening above and below, so the opening shows the bar's even middle. Incoming heals, absorbs and the health loss
-- flash are drawn over the bar's full height, so they match. The mask cuts it all to the opening's shape.
local BAR_LEFT, BAR_RIGHT, BAR_Y = -0.5, 1.5, 10
-- The copy's opening is clear, so the bar shows at full brightness up to the bronze (the frame art is drawn over the
-- bar). What the art's opening held instead goes under the bar, for the empty part: black at 40%.
local EMPTY_ALPHA = 102 / 255
-- The bronze name plate above the opening: 77.5 to 194 across (ring to right end), 17.5 to 31.5 down. The player's
-- name centers on it.
local NAME_X, NAME_Y = 135.75, 24.5
-- Glow, Status and Mask: whole 512x256 textures, with the frame's top left corner PAD in from theirs.
local EXTRA_WIDTH, EXTRA_HEIGHT, PAD = 256, 128, 8

local function Plain(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

local function IsPlayerFrame(system)
	return system.system == SYS.UnitFrame and UNIT_INDICES.Player ~= nil and system.systemIndex == UNIT_INDICES.Player
end

local function IsWanted()
	local frame = PlayerFrame
	return frame ~= nil and frame.systemInfo ~= nil and Layouts.Get(Systems.KeyFor(frame), FIELD) == true
end

local function Parts()
	local frame = PlayerFrame
	local content = frame and frame.PlayerFrameContent
	local main = content and content.PlayerFrameContentMain
	if not main then return nil end
	local health = main.HealthBarsContainer
	local manaArea = main.ManaBarArea
	local parts = {
		health = health,
		healthBar = health and health.HealthBar,
		mask = health and health.HealthBarMask,
		manaArea = manaArea,
		manaBar = manaArea and manaArea.ManaBar,
	}
	if not (parts.health and parts.healthBar and parts.manaArea and parts.manaBar) then return nil end
	return parts
end

-- Vehicles and alternate power bars have their own art; this is for the plain frame.
local function CanApply()
	local frame = PlayerFrame
	if frame.unit == "vehicle" or frame.state == "vehicle" then return false end
	if type(PlayerFrame_GetAlternatePowerBar) == "function" then
		local ok, alternate = pcall(PlayerFrame_GetAlternatePowerBar)
		if ok and alternate then return false end
	end
	return true
end

local applied = false

-- Art ---------------------------------------------------------------------------------------------------------------

local art -- EditTime's frame art

local function FrameTexture()
	local container = PlayerFrame and PlayerFrame.PlayerFrameContainer
	return container and container.FrameTexture
end

local function Portrait()
	local container = PlayerFrame and PlayerFrame.PlayerFrameContainer
	return container and container.PlayerPortrait
end

local function StatusTexture()
	local content = PlayerFrame and PlayerFrame.PlayerFrameContent
	local main = content and content.PlayerFrameContentMain
	return main and main.StatusTexture
end

local function FrameFlash()
	local container = PlayerFrame and PlayerFrame.PlayerFrameContainer
	return container and container.FrameFlash
end

-- One of the padded textures over the copy.
local function Fit(region, file, wrap)
	if wrap then region:SetTexture(file, wrap, wrap) else region:SetTexture(file) end
	if region.SetTexCoord then region:SetTexCoord(0, 1, 0, 1) end
	region:SetSize(EXTRA_WIDTH, EXTRA_HEIGHT)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", art, "TOPLEFT", -PAD, PAD)
end

-- Blizzard's glows, refitted. Blizzard sets their art again with its own functions (hooked below), so they're
-- refitted after every one; each goes back by clearing EditTime's anchors and running Blizzard's function.
local glowsFitted = false

local function FitGlows()
	local flash, status = FrameFlash(), StatusTexture()
	if flash then Fit(flash, GLOW) end
	if status then Fit(status, STATUS) end
	glowsFitted = true
end

local function UnfitGlows()
	if not glowsFitted then return end
	glowsFitted = false
	local flash, status = FrameFlash(), StatusTexture()
	if flash then
		flash:ClearAllPoints()
		if type(PlayerFrame_UpdateFlashTextureVisuals) == "function" then
			PlayerFrame_UpdateFlashTextureVisuals()
		else
			flash:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-InCombat", true)
			flash:SetPoint("CENTER")
		end
	end
	if status then
		status:ClearAllPoints()
		if type(PlayerFrame_UpdateStatusTextureVisuals) == "function" then
			PlayerFrame_UpdateStatusTextureVisuals()
		else
			status:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-Status", true)
			status:SetPoint("TOPLEFT", 17, -14)
		end
	end
end

-- The name, centered on the copy's name plate. Blizzard places it again with PlayerFrame_UpdatePlayerNameTextAnchor
-- (hooked below), and that function puts it back afterwards.
local nameMoved = false

local function PlaceName(shown)
	local name = PlayerName
	if not name then return end
	if shown then
		name:ClearAllPoints()
		name:SetPoint("CENTER", art, "TOPLEFT", NAME_X, -NAME_Y)
		nameMoved = true
	elseif nameMoved then
		nameMoved = false
		if type(PlayerFrame_UpdatePlayerNameTextAnchor) == "function" then
			name:ClearAllPoints()
			PlayerFrame_UpdatePlayerNameTextAnchor()
		end
	end
end

-- Drawn where Blizzard's frame art is drawn (same frame and layer), ring centered on the portrait.
local function ShowArt(shown)
	local blizzard, portrait = FrameTexture(), Portrait()
	if shown and not (blizzard and portrait) then shown = false end
	if shown and not art then
		art = PlayerFrame.PlayerFrameContainer:CreateTexture(nil, "BACKGROUND", nil, 2)
		art:SetTexture(ART)
		art:SetTexCoord(0, ART_U, 0, ART_V)
		art:SetSize(ART_WIDTH, ART_HEIGHT)
	end
	if art then
		if shown then
			art:ClearAllPoints()
			art:SetPoint("TOPLEFT", portrait, "CENTER", -RING_X, RING_Y)
		end
		art:SetShown(shown)
	end
	if blizzard then blizzard:SetAlpha(shown and 0 or 1) end
	return shown
end

local function SetManaMouse(parts, enabled)
	local bar = parts.manaBar
	if bar.SetMouseMotionEnabled then
		Combat.Run(bar, function() bar:SetMouseMotionEnabled(enabled) end, bar)
	end
end

local empty -- under the health bar, where it's empty

local function PlaceEmpty(parts)
	if not empty then
		empty = parts.healthBar:CreateTexture(nil, "BACKGROUND", nil, -8)
		empty:SetColorTexture(0, 0, 0, EMPTY_ALPHA)
		if parts.mask then empty:AddMaskTexture(parts.mask) end
	end
	empty:SetAllPoints(parts.healthBar)
	empty:Show()
end

local maskWidth -- Blizzard's, put back afterwards (its layout sets the mask's height and art but not its width)

-- Into the copy's opening: the container fills it (the health text centers on it), the bar reaches past it, and the
-- mask is the opening's own shape, so the bar, incoming heals and absorbs all stop exactly at its edges.
local function PlaceHealth(parts)
	local health, healthBar, mask = parts.health, parts.healthBar, parts.mask
	-- A protected frame can't be anchored to a texture, so the opening is found on the art and the container is
	-- anchored to Blizzard's frame holding it, at the same spot.
	local holder = art:GetParent()
	local artLeft, artTop = Plain(art:GetLeft()), Plain(art:GetTop())
	local holderLeft, holderTop = Plain(holder:GetLeft()), Plain(holder:GetTop())
	if not (artLeft and artTop and holderLeft and holderTop) then return end
	local x, y = artLeft - holderLeft, artTop - holderTop
	health:ClearAllPoints()
	health:SetPoint("TOPLEFT", holder, "TOPLEFT", x + OPENING_LEFT, y - OPENING_TOP)
	health:SetPoint("BOTTOMRIGHT", holder, "TOPLEFT", x + OPENING_RIGHT, y - OPENING_BOTTOM)
	healthBar:ClearAllPoints()
	healthBar:SetPoint("TOPLEFT", health, "TOPLEFT", -BAR_LEFT, BAR_Y)
	healthBar:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT", BAR_RIGHT, -BAR_Y)
	if mask then
		maskWidth = maskWidth or mask:GetWidth()
		Fit(mask, MASK, "CLAMPTOBLACKADDITIVE")
	end
	PlaceEmpty(parts)
end

-- The extra anchors come off first: Blizzard's layout functions add their own points without clearing all of them.
local function ReleaseHealth(parts)
	for _, region in ipairs({ parts.health, parts.healthBar, parts.mask }) do
		if region then region:ClearAllPoints() end
	end
end

local function Apply(parts)
	if not ShowArt(true) then return end
	applied = true
	FitGlows()
	PlaceName(true)
	parts.manaArea:SetAlpha(0)
	SetManaMouse(parts, false)
	Combat.Run(parts.health, function()
		if applied then PlaceHealth(parts) end
	end, parts.health)
end

-- Back to Blizzard's look: its own layout functions put back exactly what it would have drawn.
local function Restore(parts)
	applied = false
	ShowArt(false)
	UnfitGlows()
	PlaceName(false)
	if empty then empty:Hide() end
	parts.manaArea:SetAlpha(1)
	SetManaMouse(parts, true)
	Combat.Run(parts.health, function()
		if applied then return end -- turned back on meanwhile
		ReleaseHealth(parts)
		if parts.mask and maskWidth then parts.mask:SetWidth(maskWidth) end
		if type(PlayerFrame_UpdateHealthBarVisuals) == "function" then PlayerFrame_UpdateHealthBarVisuals() end
		if type(PlayerFrame_UpdateManaBarVisuals) == "function" then PlayerFrame_UpdateManaBarVisuals() end
	end, parts.health)
end

local function Update()
	if not PlayerFrame then return end
	local parts = Parts()
	if not parts then return end
	if IsWanted() and CanApply() then
		Apply(parts)
	elseif applied then
		Restore(parts)
	end
end

ns.RegisterRefresher(Update)

-- Options ------------------------------------------------------------------------------------------------------------

ns.RegisterOption({
	kind = "checkbox",
	order = 72,
	appliesTo = IsPlayerFrame,
	label = function() return L.ONLY_SHOW_HEALTH_BAR end,
	get = function(system) return Layouts.Get(Systems.KeyFor(system), FIELD) == true end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD, value or nil)
		ns.RequestRefresh()
	end,
})

-- Hooks ---------------------------------------------------------------------------------------------------------------

ns.OnReady(function()
	for _, name in ipairs({ "PlayerFrame_ToPlayerArt", "PlayerFrame_ToVehicleArt", "PlayerFrame_UpdateArt",
		"PlayerFrame_UpdateHealthBarVisuals", "PlayerFrame_UpdateManaBarVisuals",
		"PlayerFrame_UpdateFlashTextureVisuals", "PlayerFrame_UpdateStatusTextureVisuals",
		"PlayerFrame_UpdatePlayerNameTextAnchor" }) do
		if type(_G[name]) == "function" then
			hooksecurefunc(name, function()
				if applied or IsWanted() then Update() end
			end)
		end
	end
end)
