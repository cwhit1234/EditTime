-- Five Second Rule: a spark that travels along the mana bar for the five seconds after you spend mana, while your
-- spirit based mana regeneration is paused. Shown on the Player Frame's power bar, and optionally on the Personal
-- Resource Display's (left to right, or bottom to top while the display is vertical).
--
-- Spending mana is seen two ways. Where your mana can be read, a successful cast of yours together with a drop in
-- mana (so a free cast, such as one with Clearcasting, doesn't count, and neither do mana drains without a cast).
-- Where it's hidden (a secret value in combat), the spell's mana cost instead.
--
-- While Edit Mode is open the spark loops on every bar it's turned on for, as a preview.
--
-- The spark is EditTime's own texture on a child frame of each bar. Nothing of Blizzard's is changed.
local _, ns = ...

local Systems, Layouts = ns.Systems, ns.Layouts
local L = ns.L

local GetTime, UnitPower, UnitPowerMax, UnitPowerType = GetTime, UnitPower, UnitPowerMax, UnitPowerType
local ipairs, pairs, type, pcall, min, max = ipairs, pairs, type, pcall, math.min, math.max

local FIELD = "fiveSecondRule"
local DURATION = 5
local CAST_WINDOW = 0.5 -- seconds between a cast and the mana drop it caused
local SPARK_ATLAS = "UI-CastingBar-Pip"
local SPARK_FILE = "Interface\\CastingBar\\UI-CastingBar-Spark"
local SYS = Enum.EditModeSystem or {}
local UNIT_INDICES = Enum.EditModeUnitFrameSystemIndices or {}
local MANA = Enum.PowerType and Enum.PowerType.Mana or 0

local function Plain(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

local function IsPlayerFrame(system)
	return system.system == SYS.UnitFrame and UNIT_INDICES.Player ~= nil and system.systemIndex == UNIT_INDICES.Player
end

local function IsPRD(system)
	return SYS.PersonalResourceDisplay ~= nil and system.system == SYS.PersonalResourceDisplay
end

local function IsOn(system)
	return Layouts.Get(Systems.KeyFor(system), FIELD) == true
end

-- The bars ------------------------------------------------------------------------------------------------------------

local function PlayerManaBar()
	if type(PlayerFrame_GetManaBar) == "function" then
		local ok, bar = pcall(PlayerFrame_GetManaBar)
		if ok and bar then return bar end
	end
	local content = PlayerFrame and PlayerFrame.PlayerFrameContent
	local main = content and content.PlayerFrameContentMain
	local area = main and main.ManaBarArea
	return area and area.ManaBar or PlayerFrameManaBar
end

local function ShowsMana(bar)
	local powerType = Plain(bar and bar.powerType)
	if type(powerType) ~= "number" then
		powerType = Plain(UnitPowerType("player"))
	end
	return powerType == MANA
end

-- Sparks --------------------------------------------------------------------------------------------------------------

local sparks = {} -- [bar] = { frame, texture, vertical }

local function Spark(bar)
	local spark = sparks[bar]
	if spark then return spark end

	local frame = CreateFrame("Frame", nil, bar)
	frame:SetAllPoints(bar)
	frame:SetFrameLevel(bar:GetFrameLevel() + 5)
	local texture = frame:CreateTexture(nil, "OVERLAY")
	texture:SetBlendMode("ADD")
	texture:Hide()

	spark = { frame = frame, texture = texture }
	sparks[bar] = spark
	return spark
end

-- Blizzard's cast bar spark art, turned a quarter for a vertical bar (the same turn Features/PRDVertical.lua uses).
local function SetArt(spark, vertical)
	if spark.vertical == vertical then return end
	spark.vertical = vertical
	local texture = spark.texture
	local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(SPARK_ATLAS)
	local file = info and (info.file or info.filename)
	local L_, R, T, B = 0, 1, 0, 1
	if file then
		texture:SetTexture(file)
		L_, R, T, B = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
		spark.aspect = (info.width and info.height and info.height > 0) and info.width / info.height or 0.5
	else
		texture:SetTexture(SPARK_FILE)
		spark.aspect = 1
	end
	if vertical then
		texture:SetTexCoord(R, T, L_, T, R, B, L_, B)
	else
		texture:SetTexCoord(L_, R, T, B)
	end
end

local startTime -- when the current five seconds began, or nil
local editModeActive = false

local function Place(spark, bar, vertical, progress)
	SetArt(spark, vertical)
	local width, height = Plain(bar:GetWidth()), Plain(bar:GetHeight())
	if not (width and height and width > 0 and height > 0) then
		spark.texture:Hide()
		return
	end
	local texture = spark.texture
	local thickness = vertical and width or height
	local across = thickness * 2              -- the spark stands out past the bar's edges
	local along = max(across * spark.aspect, 4)
	texture:ClearAllPoints()
	if vertical then
		texture:SetSize(across, along)
		texture:SetPoint("CENTER", bar, "BOTTOM", 0, progress * height)
	else
		texture:SetSize(along, across)
		texture:SetPoint("CENTER", bar, "LEFT", progress * width, 0)
	end
	texture:Show()
end

local function HideSparks()
	for _, spark in pairs(sparks) do
		spark.texture:Hide()
	end
end

-- The bars that show a spark right now: { bar, vertical } pairs.
local function ActiveBars()
	local list = {}
	for _, system in ipairs(Systems.GetRegistered()) do
		if system.systemInfo ~= nil and IsOn(system) then
			if IsPlayerFrame(system) then
				local bar = PlayerManaBar()
				if bar and ShowsMana(bar) then list[#list + 1] = { bar, false } end
			elseif IsPRD(system) then
				local bar = system.PowerBar
				local prdVertical = ns.PRDVertical
				if bar and ShowsMana(bar) then
					list[#list + 1] = { bar, prdVertical ~= nil and prdVertical.IsVertical(system) or false }
				end
			end
		end
	end
	return list
end

local driver = CreateFrame("Frame")
driver:Hide()

local bars = {} -- the bars being drawn on

local Refresh

local function Update()
	local now = GetTime()
	local progress
	if startTime and now - startTime < DURATION then
		progress = (now - startTime) / DURATION
	elseif editModeActive then
		startTime = nil
		progress = (now % DURATION) / DURATION
	else
		startTime = nil
		Refresh()
		return
	end
	for _, entry in ipairs(bars) do
		Place(Spark(entry[1]), entry[1], entry[2], min(max(progress, 0), 1))
	end
end

driver:SetScript("OnUpdate", Update)

function Refresh()
	HideSparks()
	local running = startTime ~= nil or editModeActive
	bars = running and ActiveBars() or {}
	if running and bars[1] then
		driver:Show()
		Update()
	else
		driver:Hide()
	end
end

ns.RegisterRefresher(Refresh)

local function Start(time)
	startTime = time
	Refresh()
end

-- Spending mana --------------------------------------------------------------------------------------------------------

local lastMana   -- your mana when last read, nil while it's hidden
local lastCast   -- when your last cast succeeded
local lastDrop   -- when your mana last went down

-- true or false from the spell's costs, nil when they can't be read.
local function CostsMana(spellID)
	local getCost = C_Spell and C_Spell.GetSpellPowerCost or GetSpellPowerCost
	if type(getCost) ~= "function" or type(spellID) ~= "number" then return nil end
	local ok, costs = pcall(getCost, spellID)
	if not ok or type(costs) ~= "table" then return nil end
	local known = true
	for _, cost in ipairs(costs) do
		local powerType = Plain(cost.type)
		local amount, percent = Plain(cost.cost), Plain(cost.costPercent)
		if powerType == nil then
			known = false
		elseif powerType == MANA then
			if (amount and amount > 0) or (percent and percent > 0) then return true end
			if amount == nil and percent == nil then known = false end
		end
	end
	return known and false or nil
end

local function ReadMana()
	return Plain(UnitPower("player", MANA))
end

local function UsesMana()
	local maxMana = Plain(UnitPowerMax("player", MANA))
	return maxMana == nil or maxMana > 0
end

local function OnCast(spellID)
	local now = GetTime()
	if ReadMana() ~= nil then
		lastCast = now
		if lastDrop and now - lastDrop <= CAST_WINDOW then Start(lastDrop) end
	elseif CostsMana(spellID) then
		Start(now)
	end
end

local function OnPower()
	local mana = ReadMana()
	if mana ~= nil and lastMana ~= nil and mana < lastMana then
		local now = GetTime()
		lastDrop = now
		if lastCast and now - lastCast <= CAST_WINDOW then Start(lastCast) end
	end
	lastMana = mana
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, unit, _, spellID)
	if not ns.db or unit ~= "player" then return end
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		if UsesMana() then OnCast(spellID) end
	elseif event == "UNIT_POWER_FREQUENT" then
		OnPower()
	else -- UNIT_DISPLAYPOWER: shapeshifted, so the bars may no longer show mana
		Refresh()
	end
end)

ns.OnReady(function()
	local manager = EditModeManagerFrame
	editModeActive = manager and manager.IsEditModeActive and manager:IsEditModeActive() or false
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		editModeActive = true
		Refresh()
	end, events)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		editModeActive = false
		Refresh()
	end, events)

	lastMana = ReadMana()
	events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
	events:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
end)

-- Options ------------------------------------------------------------------------------------------------------------

ns.RegisterOption({
	kind = "checkbox",
	order = 74,
	appliesTo = function(system) return IsPlayerFrame(system) or IsPRD(system) end,
	label = function() return L.FIVE_SECOND_RULE end,
	get = function(system) return IsOn(system) end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD, value or nil)
		ns.RequestRefresh()
	end,
})
