-- Personal Resource Display: Orientation (Horizontal / Vertical).
--
-- Vertical stands the bars up side by side, health on the left, then power, then the alternate power bar, each
-- filling from the bottom. Blizzard's own settings keep their meaning turned on their side: Health Bar Height and
-- Power Bar Height set how thick each bar is, Bar Padding the gap between them, and Bar Width how tall they are.
-- Match Height (Features/SizeMatch.lua) can set the height instead, for example to stand beside raid style party
-- frames. The class resource (combo points and the like) sits centered under the bars.
--
-- Blizzard's code keeps running unchanged and keeps laying the display out horizontally. EditTime re-lays it out
-- right after Blizzard's layout methods, and turns the pieces Blizzard draws for a horizontal bar on their side:
-- incoming heals and absorbs on the health bar (see UpdatePredictions), the spell cost and the power spent and
-- gained flashes on the power bar, and each bar's fill and frame art (see Skin). The full power pulse and the health
-- bar's edge glows have no vertical form and are hidden.
-- The display isn't protected; only widget methods are used, so nothing is tainted and it works in combat.
local _, ns = ...

local Systems, Layouts = ns.Systems, ns.Layouts
local L = ns.L

local PRDVertical = {}
ns.PRDVertical = PRDVertical

local FIELD = "prdOrientation"
local HORIZONTAL, VERTICAL = "HORIZONTAL", "VERTICAL"
local SYS = Enum.EditModeSystem or {}
local SETTING = Enum.EditModePersonalResourceDisplaySetting or {}
local BG_ATLAS = "UI-HUD-CoolDownManager-Bar-BG"
local FILL_ATLAS = "UI-HUD-CoolDownManager-Bar"
local MIN_LENGTH = 10

local ipairs, pairs, type, max = ipairs, pairs, type, math.max
local hooksecurefunc = hooksecurefunc

local vertical = setmetatable({}, { __mode = "k" }) -- [frame] = true while vertical
local length = setmetatable({}, { __mode = "k" })   -- [frame] = matched height, or nil for Blizzard's Bar Width
local hooked = setmetatable({}, { __mode = "k" })
local applied = setmetatable({}, { __mode = "k" })  -- [frame] = true while EditTime's vertical layout is on it

local function Plain(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

local function IsPRD(system)
	return SYS.PersonalResourceDisplay ~= nil and system.system == SYS.PersonalResourceDisplay
end

local function Setting(frame, name)
	local setting = SETTING[name]
	if setting ~= nil and frame:HasSetting(setting) then
		local value = frame:GetSettingValue(setting)
		if type(value) == "number" then return value end
	end
	return nil
end

local function Padding(frame)
	return (Plain(frame.barPadding) or 0) + 4 -- PersonalResourceDisplayMixin:GetBarPadding
end

-- The length Blizzard's Bar Width setting gives (PersonalResourceDisplayMixin:UpdateBarWidth).
local function NaturalLength(frame)
	local base = Plain(frame.defaultBarWidth) or 200
	return base * (Plain(frame.barWidthPercent) or 100) / 100
end

local function Bars(frame)
	local container = frame.HealthBarsContainer
	return {
		container and container.healthBar,
		container and container.TempMaxHealthLoss,
		frame.PowerBar,
		frame.AlternatePowerBar,
	}
end

local backgrounds = setmetatable({}, { __mode = "k" }) -- [bar] = Blizzard's background texture
local skins = setmetatable({}, { __mode = "k" })       -- [bar] = { bg = EditTime's turned frame art, art, on }

local function BackgroundOf(bar)
	if backgrounds[bar] then return backgrounds[bar] end
	for _, region in ipairs({ bar:GetRegions() }) do
		if region.GetAtlas and region:GetObjectType() == "Texture" and region:GetAtlas() == BG_ATLAS then
			backgrounds[bar] = region
			return region
		end
	end
	return nil
end

-- Sliced art, turned -------------------------------------------------------------------------------------------------
-- Blizzard's bar art is sliced (Texture:SetTextureSliceMargins): its ends and edges keep their size and only the
-- middle stretches, which keeps the frame's rim hugging the bar at any thickness. A turned texture can't be sliced
-- by the client, so each piece is drawn as its own turned texture, nine to a set, with the margins read from
-- Blizzard's textures. The margins are in the art's texels, two to a UI unit (the frame art is 132 x 19 units and
-- its margins add up to 262 x 36).
local TEXELS_PER_UNIT = 2
local sliceCache = {} -- [atlas] = { left, top, right, bottom } in UI units

local function SliceMargins(atlas, source)
	local m = sliceCache[atlas]
	if not m then
		local left, top, right, bottom
		if source and source.GetTextureSliceMargins then
			left, top, right, bottom = source:GetTextureSliceMargins()
		end
		local function Unit(v) return (type(v) == "number" and v > 0) and v / TEXELS_PER_UNIT or 0 end
		m = { Unit(left), Unit(top), Unit(right), Unit(bottom) }
		sliceCache[atlas] = m
	end
	return m
end

local function NewSlices(owner, layer, level)
	local set = {}
	for i = 1, 9 do set[i] = owner:CreateTexture(nil, layer, nil, level) end
	return set
end

local function ShowSlices(set, shown)
	for i = 1, 9 do set[i]:SetShown(shown) end
end

local function ColorSlices(set, r, g, b)
	for i = 1, 9 do set[i]:SetVertexColor(r, g, b, 1) end
end

-- Lays the set over region turned a quarter left: the art's left end at the bottom, its right end at the top, its
-- top edge on the left. outer = { left, right, top, bottom } extends the set past the region (the frame art's XML
-- anchors, turned). The art's top and bottom margins become the left and right columns, its right and left margins
-- the top and bottom rows.
local function PlaceSlices(set, atlas, margins, region, outer)
	local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
	local file = info and (info.file or info.filename)
	if not (file and info.width and info.height and info.width > 0 and info.height > 0) then return false end
	local mLeft, mTop, mRight, mBottom = margins[1], margins[2], margins[3], margins[4]
	local eL, eR, eT, eB = outer[1], outer[2], outer[3], outer[4]

	-- Art coordinates of the slice lines: across the art (u) and down it (v).
	local L, R, T, B = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local u = { L, L + (R - L) * mLeft / info.width, R - (R - L) * mRight / info.width, R }
	local v = { T, T + (B - T) * mTop / info.height, B - (B - T) * mBottom / info.height, B }

	-- Display lines: x from the region's left and right edges, y from its top and bottom edges.
	local x = { { "LEFT", -eL }, { "LEFT", -eL + mTop }, { "RIGHT", eR - mBottom }, { "RIGHT", eR } }
	local y = { { "TOP", eT }, { "TOP", eT - mRight }, { "BOTTOM", -eB + mLeft }, { "BOTTOM", -eB } }

	for row = 1, 3 do
		for col = 1, 3 do
			local piece = set[(row - 1) * 3 + col]
			if piece.etFile ~= file then
				piece:SetTexture(file)
				piece.etFile = file
			end
			piece:ClearAllPoints()
			piece:SetPoint("TOPLEFT", region, y[row][1] .. x[col][1], x[col][2], y[row][2])
			piece:SetPoint("BOTTOMRIGHT", region, y[row + 1][1] .. x[col + 1][1], x[col + 1][2], y[row + 1][2])
			-- Display column col shows art band v[col..col+1]; display row row shows art band u, right end first.
			local ua, ub = u[4 - row], u[5 - row]
			local va, vb = v[col], v[col + 1]
			piece:SetTexCoord(ub, va, ua, va, ub, vb, ua, vb)
		end
	end
	return true
end

-- This client won't draw a status bar's atlas turned (SetRotatesTexture), but plain textures showing the atlas
-- with turned coordinates work. So while vertical each bar's own fill texture is faded, and a turned, sliced copy of
-- Blizzard's fill art covers exactly the area it fills. Blizzard's code keeps filling and coloring the bar as usual
-- (anchoring needs no values, so secret ones don't matter). The frame art is turned and sliced the same way and
-- drawn in the same order as Blizzard's. Behind each bar is an underlay of EditTime's own, a vertical status bar
-- that's never seen itself and only sizes the spell cost (see UpdateCost).
local NO_OUTER = { 0, 0, 0, 0 }
local BG_OUTER = { 3, 7, 6, 2 } -- PersonalResourceStatusBar's background anchors (2, 3, 6, 7), turned

local function SyncUnderlay(bar)
	local skin = skins[bar]
	if skin then skin.under:SetShown(skin.on == true and bar:IsShown()) end
end

-- A turned copy of the fill art over a status bar's own fill texture.
local function CoverFill(skin, bar, set)
	local status = bar:GetStatusBarTexture()
	if not status then ShowSlices(set, false) return end
	status:SetAlpha(0)
	if set.etStatus ~= status then
		set.etStatus = status
		set.etPlaced = PlaceSlices(set, FILL_ATLAS, skin.fillMargins, status, NO_OUTER)
	end
	ShowSlices(set, set.etPlaced == true)
end

-- Only the color: a texture's alpha is part of its color, and Blizzard's fill texture is faded out.
local function UpdateFillColor(skin, bar)
	local r, g, b = bar:GetStatusBarColor()
	ColorSlices(skin.fill, r, g, b)
end

local function Skin(bar, up)
	local bg = BackgroundOf(bar)
	if not bg then return end -- not a PersonalResourceStatusBar
	local skin = skins[bar]
	if up and not skin then
		local under = CreateFrame("StatusBar", nil, bar:GetParent())
		under:SetAllPoints(bar)
		under:SetOrientation(VERTICAL)
		under:SetStatusBarTexture(FILL_ATLAS)
		under:GetStatusBarTexture():SetAlpha(0)
		under:SetMinMaxValues(0, 1)
		under:SetValue(0)

		-- Blizzard's draw order (frame art BACKGROUND, fill ARTWORK), with the spell cost just under the fill.
		local status = bar:GetStatusBarTexture()
		local fillLayer, fillLevel = status:GetDrawLayer()
		local bgLayer, bgLevel = bg:GetDrawLayer()
		skin = {
			under = under,
			cost = NewSlices(bar, fillLayer, math.max(fillLevel - 1, -8)),
			fill = NewSlices(bar, fillLayer, fillLevel),
			bg = NewSlices(bar, bgLayer, bgLevel),
			fillMargins = SliceMargins(FILL_ATLAS, status),
		}
		skins[bar] = skin
		skin.bgPlaced = PlaceSlices(skin.bg, BG_ATLAS, SliceMargins(BG_ATLAS, bg), bar, BG_OUTER)
		ShowSlices(skin.cost, false)
		bar:HookScript("OnShow", SyncUnderlay)
		bar:HookScript("OnHide", SyncUnderlay)
		-- Blizzard swaps some bars' art (the alternate power bars' UpdateArt) and colors them as power changes.
		hooksecurefunc(bar, "SetStatusBarTexture", function()
			if skin.on then CoverFill(skin, bar, skin.fill) end
		end)
		hooksecurefunc(bar, "SetStatusBarColor", function()
			if skin.on then UpdateFillColor(skin, bar) end
		end)
	end
	if not skin then return end

	skin.on = up or nil
	if up then
		skin.under:SetFrameLevel(max(bar:GetFrameLevel() - 1, 0))
		if skin.bgPlaced then
			bg:SetAlpha(0)
			ShowSlices(skin.bg, true)
		end
		CoverFill(skin, bar, skin.fill)
		UpdateFillColor(skin, bar)
	else
		bg:SetAlpha(1)
		ShowSlices(skin.bg, false)
		ShowSlices(skin.fill, false)
		ShowSlices(skin.cost, false)
		local status = bar:GetStatusBarTexture()
		if status then status:SetAlpha(1) end
	end
	SyncUnderlay(bar)
end

-- Spell cost: Blizzard's power bar shows your power minus the cost of the spell you're casting, and a separate
-- texture sized from the cost fills the gap (PersonalResourceDisplayMixin:UpdatePower). Those values are secret
-- in this client, so that texture can't be turned. Instead the power bar's underlay shows your current power in
-- Blizzard's prediction color behind it, which leaves exactly the cost showing above the fill. The values go
-- straight from the API into the status bar, so EditTime never reads them.
local function UpdateCost(frame)
	local power = frame.PowerBar
	local skin = power and skins[power]
	local cost = power and power.ManaCostPredictionBar
	if not (skin and cost) then return end
	if not skin.on then
		cost:SetAlpha(1)
		ShowSlices(skin.cost, false)
		return
	end
	cost:SetAlpha(0)
	local ok = false
	if Plain(cost:IsShown()) then
		local powerType = frame.powerType
		ok = pcall(skin.under.SetMinMaxValues, skin.under, 0, UnitPowerMax("player", powerType))
			and pcall(skin.under.SetValue, skin.under, UnitPower("player", powerType))
	end
	if ok then
		CoverFill(skin, skin.under, skin.cost)
		local r, g, b = cost:GetVertexColor() -- its alpha is EditTime's fade
		ColorSlices(skin.cost, r, g, b)
	else
		ShowSlices(skin.cost, false)
	end
end

-- Bars --------------------------------------------------------------------------------------------------------------

-- [text] = { horizontal end, vertical end }
local TEXT_ENDS = {
	LeftText = { "LEFT", "TOP" },        -- the percentage
	RightText = { "RIGHT", "BOTTOM" },   -- the value
	TextString = { "RIGHT", "BOTTOM" },  -- one of them alone, normally the value
}

local function StandBar(bar, up)
	if not (bar and bar.SetOrientation) then return end
	bar:SetOrientation(up and VERTICAL or HORIZONTAL)
	Skin(bar, up)

	-- Bar text (TextStatusBar): LeftText holds the percentage and RightText the value when both show, TextString the
	-- single one (normally the value). Horizontal they sit at the bar's left and right ends, 5 in (the XML anchors);
	-- vertical the percentage goes to the top and the value to the bottom, 5 in.
	for key, ends in pairs(TEXT_ENDS) do
		local text = bar[key]
		if text then
			text:ClearAllPoints()
			if up then
				text:SetPoint(ends[2], 0, ends[2] == "TOP" and -5 or 5)
			else
				text:SetPoint(ends[1], ends[1] == "LEFT" and 5 or -5, 0)
			end
		end
	end
end

local function HealthFills(frame)
	local bar = frame.HealthBarsContainer and frame.HealthBarsContainer.healthBar
	if not bar then return nil end
	return bar, { bar.myHealAbsorb, bar.myHealPrediction, bar.otherHealPrediction, bar.totalAbsorb }
end

local function HealthEdges(bar)
	return { bar.myHealAbsorbLeftShadow, bar.myHealAbsorbRightShadow, bar.overAbsorbGlow, bar.overHealAbsorbGlow }
end

-- Heal prediction and absorbs: Blizzard sizes these textures from incoming heal and absorb values that are secret
-- in this client, so they can't be turned. While vertical they're faded, and two vertical status bars of EditTime's
-- own stand on top of the health fill instead, as tall as the bar and clipped to it: incoming heals over absorbs.
-- They're fed the same API values Blizzard uses, straight into the bars, so EditTime never reads them. Absorbs start
-- at the top of the health fill rather than after the incoming heals (that would take adding secret values), so
-- with both showing the absorb band is shortened by the heals; with either alone it matches Blizzard's.
local HEAL_COLOR = { 0, 0.659, 0.608 } -- PersonalResourceDisplay's HEAL_PREDICTION_COLOR
local predictions = setmetatable({}, { __mode = "k" }) -- [health bar] = { clip, heals, absorb }

local function PredictionBar(parent, texture, level)
	local bar = CreateFrame("StatusBar", nil, parent)
	bar:SetOrientation(VERTICAL)
	bar:SetStatusBarTexture(texture)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	bar:SetFrameLevel(parent:GetFrameLevel() + level)
	return bar
end

local function Predictions(health)
	local set = predictions[health]
	if set then return set end
	local status = health:GetStatusBarTexture()
	if not status then return nil end
	local clip = CreateFrame("Frame", nil, health)
	clip:SetAllPoints(health)
	clip:SetClipsChildren(true)
	set = {
		clip = clip,
		absorb = PredictionBar(clip, "Interface/RaidFrame/Shield-Fill", 1),
		heals = PredictionBar(clip, "Interface/TargetingFrame/UI-TargetingFrame-BarFill", 2),
	}
	set.heals:SetStatusBarColor(HEAL_COLOR[1], HEAL_COLOR[2], HEAL_COLOR[3])
	local overlay = set.absorb:CreateTexture(nil, "ARTWORK", nil, 1)
	overlay:SetTexture("Interface/RaidFrame/Shield-Overlay", "REPEAT", "REPEAT")
	overlay:SetHorizTile(true)
	overlay:SetVertTile(true)
	overlay:SetAllPoints(set.absorb:GetStatusBarTexture())
	for _, bar in ipairs({ set.heals, set.absorb }) do
		bar:SetPoint("BOTTOMLEFT", status, "TOPLEFT")
		bar:SetPoint("BOTTOMRIGHT", status, "TOPRIGHT")
	end
	predictions[health] = set
	return set
end

-- value is an API call's result, passed on unread; nil (no heals) or a failure shows nothing.
local function Feed(bar, maxValue, value)
	if not (pcall(bar.SetMinMaxValues, bar, 0, maxValue) and pcall(bar.SetValue, bar, value)) then
		bar:SetMinMaxValues(0, 1)
		bar:SetValue(0)
	end
end

local function UpdatePredictions(frame)
	local health = frame.HealthBarsContainer and frame.HealthBarsContainer.healthBar
	local set = health and Predictions(health)
	if not set then return end
	local length = Plain(health:GetHeight())
	if length then
		set.heals:SetHeight(length)
		set.absorb:SetHeight(length)
	end
	local maxHealth = UnitHealthMax("player")
	Feed(set.heals, maxHealth, UnitGetIncomingHeals("player"))
	Feed(set.absorb, maxHealth, UnitGetTotalAbsorbs("player"))
end

local function StandHealthFills(frame)
	local bar, list = HealthFills(frame)
	if not bar then return end
	for _, texture in ipairs(list) do texture:SetAlpha(0) end
	if bar.totalAbsorbOverlay then bar.totalAbsorbOverlay:SetAlpha(0) end
	-- The edge shadows and overflow glows are drawn for the right end of a horizontal bar.
	for _, texture in ipairs(HealthEdges(bar)) do texture:Hide() end
	local set = Predictions(bar)
	if set then set.clip:Show() end
	UpdatePredictions(frame)
end

-- Back to Blizzard's own heal prediction.
local function LayHealthFills(frame)
	local bar, list = HealthFills(frame)
	if not bar then return end
	for _, texture in ipairs(list) do texture:SetAlpha(1) end
	if bar.totalAbsorbOverlay then bar.totalAbsorbOverlay:SetAlpha(1) end
	local set = predictions[bar]
	if set then set.clip:Hide() end
end

-- Layout ------------------------------------------------------------------------------------------------------------

local function Fade(frame, hidden)
	local pulse = frame.PowerBar and frame.PowerBar.FullPowerFrame
	if pulse then pulse:SetAlpha(hidden and 0 or 1) end
end

-- Power spent and gained flashes (BuilderSpender): Blizzard places them along the bar's width as shares of the
-- power, once when power is spent (StartFeedbackAnim) and every frame while it's gained (OnUpdateFeedbackGain).
-- The same shares go up the bar, with the art's coordinates turned. Blizzard puts them back when they next start.
local feedbackOwner = setmetatable({}, { __mode = "k" }) -- [FeedbackFrame] = PRD frame

local function StandFeedbackTexture(feedback, texture)
	if not (texture and Plain(texture:IsShown())) then return end
	local point, _, _, x = texture:GetPoint(1)
	if issecretvalue and (issecretvalue(point) or issecretvalue(x)) then
		texture:Hide() -- placed from secret power values: can't be turned, so not shown sideways
		return
	end
	if point ~= "TOPLEFT" then return end -- already turned; Blizzard re-anchors it when it starts again
	local thickness, barLength = Plain(feedback:GetWidth()), Plain(feedback:GetHeight())
	local width = Plain(texture:GetWidth())
	x = Plain(x)
	local left, top, _, bottom, right = texture:GetTexCoord()
	left, top, bottom, right = Plain(left), Plain(top), Plain(bottom), Plain(right)
	if not (thickness and thickness > 0 and barLength and x and width and left and right) then
		texture:Hide()
		return
	end
	texture:ClearAllPoints()
	texture:SetPoint("BOTTOMLEFT", feedback, "BOTTOMLEFT", 0, x / thickness * barLength)
	texture:SetWidth(thickness)
	texture:SetHeight(math.max(width / thickness * barLength, 0.001))
	texture:SetTexCoord(right, top, left, top, right, bottom, left, bottom)
end

local function StandFeedback(feedback)
	local frame = feedbackOwner[feedback]
	if not (frame and vertical[frame]) then return end
	StandFeedbackTexture(feedback, feedback.BarTexture)
	StandFeedbackTexture(feedback, feedback.LossGlowTexture)
	StandFeedbackTexture(feedback, feedback.GainGlowTexture)
end

local function HookFeedback(frame)
	local feedback = frame.PowerBar and frame.PowerBar.FeedbackFrame
	if not feedback or feedbackOwner[feedback] then return end
	feedbackOwner[feedback] = frame
	if type(feedback.StartFeedbackAnim) == "function" then
		hooksecurefunc(feedback, "StartFeedbackAnim", StandFeedback)
	end
	-- Looked up by name every frame from BuilderSpender_OnUpdateFeedback, so a hook on the global follows it.
	if type(_G.BuilderSpender_OnUpdateFeedbackGain) == "function" and not PRDVertical.gainHooked then
		PRDVertical.gainHooked = true
		hooksecurefunc("BuilderSpender_OnUpdateFeedbackGain", function(self)
			if feedbackOwner[self] then StandFeedback(self) end
		end)
	end
end

local function LayOutVertical(frame)
	local container, power, alt, class = frame.HealthBarsContainer, frame.PowerBar, frame.AlternatePowerBar,
		frame.ClassFrameContainer
	local padding = Padding(frame)
	local healthThickness = Setting(frame, "HealthBarHeight") or 20
	local powerThickness = Setting(frame, "PowerBarHeight") or 10

	local columns = {}
	if container and not frame.hideHealth then columns[#columns + 1] = { container, healthThickness } end
	if power and not frame.hidePower then columns[#columns + 1] = { power, powerThickness } end
	if alt and alt:IsShown() then columns[#columns + 1] = { alt, powerThickness } end

	-- Room the class resource takes under the bars (PersonalResourceDisplayMixin:UpdateFrameHeight).
	local classExtra = 0
	local showClass = class and class:IsShown() and frame.HasClassInfo and frame:HasClassInfo()
	if showClass then
		classExtra = class:GetHeight() - (Plain(class.yOffset) or 0) + (#columns > 0 and padding or 0)
	end

	local barLength = length[frame] and max(length[frame] - classExtra, MIN_LENGTH) or NaturalLength(frame)

	local x = 0
	for _, column in ipairs(columns) do
		local bar, thickness = column[1], column[2]
		bar:ClearAllPoints()
		bar:SetPoint("TOPLEFT", frame, "TOPLEFT", x, 0)
		bar:SetWidth(thickness)
		bar:SetHeight(barLength)
		x = x + thickness + padding
	end
	local width = max(x - padding, 1)

	if showClass then
		class:ClearAllPoints()
		class:SetWidth(width)
		local top = #columns > 0 and -(barLength + padding) or 0
		class:SetPoint("TOP", frame, "TOPLEFT", width / 2, top + (Plain(class.yOffset) or 0))
	end

	frame:SetWidth(width)
	frame:SetHeight(max((#columns > 0 and barLength or 0) + classExtra, 15))

	for _, bar in ipairs(Bars(frame)) do StandBar(bar, true) end
	StandHealthFills(frame)
	UpdateCost(frame)
	Fade(frame, true)
	applied[frame] = true
end

-- Blizzard's horizontal layout, reproduced (UpdateBarWidth, SetHealthBarHeight, SetPowerBarHeight,
-- UpdatePowerBarAnchor, UpdateAdditionalBarAnchors, UpdateFrameHeight) so none of its Lua is called.
local function LayOutHorizontal(frame)
	applied[frame] = nil
	for _, bar in ipairs(Bars(frame)) do StandBar(bar, false) end
	Fade(frame, false)

	local container, power, alt, class = frame.HealthBarsContainer, frame.PowerBar, frame.AlternatePowerBar,
		frame.ClassFrameContainer
	local width = NaturalLength(frame)
	local padding = Padding(frame)
	local healthHeight = Setting(frame, "HealthBarHeight")
	local powerHeight = Setting(frame, "PowerBarHeight")

	frame:SetWidth(width)
	for _, part in ipairs({ container, power, alt, class }) do
		if part then part:SetWidth(width) end
	end
	if container and healthHeight then container:SetHeight(healthHeight) end
	if power and powerHeight then power:SetHeight(powerHeight) end
	if alt and powerHeight then alt:SetHeight(powerHeight) end

	if container then
		container:ClearAllPoints()
		container:SetPoint("TOP") -- XML anchor
	end
	if power then
		power:ClearAllPoints()
		if frame.hideHealth then
			power:SetPoint("TOP", frame, "TOP", 0, 0)
		else
			power:SetPoint("TOP", container, "BOTTOM", 0, -padding)
		end
	end

	local altShown = alt and alt:IsShown()
	if altShown then
		alt:ClearAllPoints()
		if not frame.hidePower then
			alt:SetPoint("TOP", power, "BOTTOM", 0, -padding)
		elseif not frame.hideHealth then
			alt:SetPoint("TOP", container, "BOTTOM", 0, -padding)
		else
			alt:SetPoint("TOP", frame, "TOP", 0, 0)
		end
	end
	local yOffset = class and Plain(class.yOffset) or 0
	if class and class:IsShown() then
		class:ClearAllPoints()
		if altShown then
			class:SetPoint("TOP", alt, "BOTTOM", 0, yOffset - padding)
		elseif not frame.hidePower then
			class:SetPoint("TOP", power, "BOTTOM", 0, yOffset - padding)
		elseif not frame.hideHealth then
			class:SetPoint("TOP", container, "BOTTOM", 0, yOffset - padding)
		else
			class:SetPoint("TOP", frame, "TOP", 0, yOffset)
		end
	end

	local total = 0
	if container and not frame.hideHealth then total = total + container:GetHeight() end
	if power and not frame.hidePower then
		if not frame.hideHealth then total = total + padding end
		total = total + power:GetHeight()
	end
	if altShown then
		if not frame.hidePower or not frame.hideHealth then total = total + padding end
		total = total + alt:GetHeight()
	end
	if class and class:IsShown() and frame.HasClassInfo and frame:HasClassInfo() then
		if not frame.hidePower or not frame.hideHealth or altShown then total = total + padding end
		total = total - yOffset + class:GetHeight()
	end
	frame:SetHeight(max(total, 15))

	LayHealthFills(frame)
	UpdateCost(frame)
end

-- Runs a layout so a failure is reported without stopping later layouts. EditTime's layouts only call widget
-- methods, never the Blizzard methods hooked below, so they can't run into each other.
local function Safely(layout, frame)
	local ok, err = pcall(layout, frame)
	if not ok then geterrorhandler()(err) end
end

local function Apply(frame)
	if vertical[frame] then
		Safely(LayOutVertical, frame)
	elseif applied[frame] then
		Safely(LayOutHorizontal, frame)
		-- Width Match puts its own width back right after (Features/SizeMatch.lua runs after this file).
	end
end

local function Hook(frame)
	if hooked[frame] then return end
	hooked[frame] = true
	local function Relayout()
		if vertical[frame] then Safely(LayOutVertical, frame) end
	end
	-- Every Blizzard path that sizes or anchors the bars ends in one of these, and every Edit Mode setting change
	-- (Health Bar Height, Power Bar Height, Bar Padding, Bar Width, the Hide options) in UpdateSystemSetting.
	for _, method in ipairs({ "UpdateFrameHeight", "UpdateBarWidth", "UpdatePowerBarAnchor", "SetHealthBarHeight",
		"SetPowerBarHeight", "SetBarPadding", "UpdateSystemSetting" }) do
		if type(frame[method]) == "function" then hooksecurefunc(frame, method, Relayout) end
	end
	if type(frame.UpdateHealthPrediction) == "function" then
		hooksecurefunc(frame, "UpdateHealthPrediction", function()
			if vertical[frame] then StandHealthFills(frame) end
		end)
	end
	if type(frame.UpdatePower) == "function" then
		hooksecurefunc(frame, "UpdatePower", function()
			UpdateCost(frame)
		end)
	end
	if type(frame.UpdateAlternatePowerBar) == "function" then
		hooksecurefunc(frame, "UpdateAlternatePowerBar", Relayout)
	end
	HookFeedback(frame)
end

-- For Features/SizeMatch.lua ------------------------------------------------------------------------------------------

function PRDVertical.IsVertical(frame)
	return vertical[frame] == true
end

-- The display's height while vertical; nil goes back to Blizzard's Bar Width.
function PRDVertical.SetLength(frame, size)
	length[frame] = size
	if vertical[frame] then Safely(LayOutVertical, frame) end
end

-- Refreshing ---------------------------------------------------------------------------------------------------------

local function Refresh()
	for _, frame in ipairs(Systems.GetRegistered()) do
		if IsPRD(frame) then
			local on = Layouts.Get(Systems.KeyFor(frame), FIELD) == VERTICAL
			vertical[frame] = on or nil
			if on then Hook(frame) end
			if frame.hasBeenSetup or not on then Apply(frame) end
		end
	end
end

ns.RegisterRefresher(Refresh)

ns.RegisterOption({
	kind = "dropdown",
	order = 8,
	appliesTo = IsPRD,
	label = function() return _G.HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION or L.ORIENTATION end,
	get = function(system)
		return Layouts.Get(Systems.KeyFor(system), FIELD) == VERTICAL and VERTICAL or HORIZONTAL
	end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD, value == VERTICAL and VERTICAL or nil)
		ns.RequestRefresh()
	end,
	choices = function()
		return {
			{ value = HORIZONTAL, text = _G.HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_HORIZONTAL or L.HORIZONTAL },
			{ value = VERTICAL, text = _G.HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_VERTICAL or L.VERTICAL },
		}
	end,
})
