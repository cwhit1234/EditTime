-- Totem timer options for the Player Frame (the round totem timers Blizzard shows under it, TotemFrame):
--   * Hide Totem Timer Swipe: removes the dark sweep that drains across each timer's icon.
--   * Totem Range Warning: puts an animated red glow around a timer's ring while you're too far from that totem to
--     get its effect.
--
-- The timers are pooled plain buttons (TotemButtonTemplate), so the swipe is a widget call on their Cooldown and the
-- glow is EditTime's own frame on each button, tracked in a weak table. Blizzard's spell alert glow is drawn for
-- square buttons, so the glow is round art from Media/TotemGlow (built by tools/build_totem_glow.py) in the same
-- spirit: a flash when it starts, then a pulsing ring with two sparks circling it. It animates through Blizzard's
-- animation system, with no Lua running per frame. Both are reapplied after TotemFrame:Update, which is when Blizzard hands the buttons out to
-- totem slots.
--
-- Range: out of combat, a totem's effect is an ordinary buff on you, named after the totem ("Strength of Earth" for
-- Strength of Earth Totem), so having that buff from your own totem means you're in range. Once it's been seen,
-- losing it marks the timer. Only the totems you have a timer for are looked up, and the same buff from another
-- shaman's totem doesn't count.
--
-- In combat the game hides those buffs and the totem details from addons, but not your position. Totems are dropped
-- where you stand and never move (Totemic Call brings them back to you), so EditTime notes where you were and takes
-- the totem's range from its spell description ("party members within 30 yards"), read ahead of time out of combat.
-- A totem dropped in combat is named from the spell you cast: a totem spell for that slot, or a Call, whose totem
-- for that slot is the one on its page of the totem bar.
--
-- Totems that have neither a buff nor such a range (Searing, Magma, Earthbind and the like) are never marked.
-- Checks are event driven out of combat (when your auras change, at most once per frame). In combat a single timer
-- checks your position four times a second, only while a totem with a range is down: one UnitPosition call and a
-- comparison per totem. The glow only changes when the answer does, and nothing runs while the option is off.
local _, ns = ...

local Systems, Layouts = ns.Systems, ns.Layouts
local L = ns.L

local FIELD_SWIPE, FIELD_RANGE = "hideTotemSwipe", "totemRangeWarning"
local SYS = Enum.EditModeSystem or {}
local UNIT_INDICES = Enum.EditModeUnitFrameSystemIndices or {}

local MEDIA = "Interface\\AddOns\\EditTime\\Media\\TotemGlow\\"
-- Matches tools/build_totem_glow.py: the textures cover 44 units around Blizzard's 30 unit totem ring.
local GLOW_SCALE = 44 / 30
local RED_R, RED_G, RED_B = 1, 0.15, 0.1
local SPARK_R, SPARK_G, SPARK_B = 1, 0.45, 0.35
local SPIN_TIME = 1.6    -- seconds for the sparks to go round once
local PULSE_TIME = 0.8   -- seconds from dim to bright
local FLASH_TIME = 0.4

local pairs, ipairs, type, pcall, tonumber, next = pairs, ipairs, type, pcall, tonumber, next
local GetTotemInfo, GetTime, UnitPosition = GetTotemInfo, GetTime, UnitPosition

local hideSwipe, rangeWarning = false, false

local totems = {}        -- [slot] = { names = buff names to look for, seen = buff seen since it was dropped }
local outOfRange = {}    -- [slot] = true while that totem is out of range
local glows = setmetatable({}, { __mode = "k" }) -- [button] = EditTime's glow frame

local function Plain(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

local function IsPlayerFrame(system)
	return system.system == SYS.UnitFrame and UNIT_INDICES.Player ~= nil and system.systemIndex == UNIT_INDICES.Player
end

local function ActiveButtons()
	local frame = TotemFrame
	local pool = frame and frame.totemPool
	if pool and type(pool.EnumerateActive) == "function" then
		return pool:EnumerateActive()
	end
	return pairs({})
end

-- Buttons --------------------------------------------------------------------------------------------------------------

local function Glow(button)
	local glow = glows[button]
	if glow == nil then
		local anchor = button.Border or button
		local size = anchor:GetWidth()
		if not size or size <= 0 then size = 30 end
		size = size * GLOW_SCALE

		glow = CreateFrame("Frame", nil, button)
		glow:SetSize(size, size)
		glow:SetPoint("CENTER", anchor, "CENTER")
		glow:SetFrameLevel(button:GetFrameLevel() + 2)
		glow:Hide()

		local function Layer(file, blend, r, g, b)
			local texture = glow:CreateTexture(nil, "OVERLAY")
			texture:SetTexture(MEDIA .. file)
			texture:SetAllPoints()
			texture:SetBlendMode(blend)
			texture:SetVertexColor(r, g, b)
			return texture
		end
		local ring = Layer("Ring", "BLEND", RED_R, RED_G, RED_B)
		local spark = Layer("Spark", "ADD", SPARK_R, SPARK_G, SPARK_B)
		local flash = Layer("Ring", "ADD", SPARK_R, SPARK_G, SPARK_B)
		flash:SetAlpha(0)

		-- The sparks circle the ring.
		local spin = glow:CreateAnimationGroup()
		spin:SetLooping("REPEAT")
		local turn = spin:CreateAnimation("Rotation")
		turn:SetTarget(spark)
		turn:SetDegrees(360)
		turn:SetDuration(SPIN_TIME)

		-- The ring breathes between dim and bright.
		local pulse = glow:CreateAnimationGroup()
		pulse:SetLooping("BOUNCE")
		local breathe = pulse:CreateAnimation("Alpha")
		breathe:SetTarget(ring)
		breathe:SetFromAlpha(0.55)
		breathe:SetToAlpha(1)
		breathe:SetDuration(PULSE_TIME)
		breathe:SetSmoothing("IN_OUT")

		-- A bright ring that shrinks onto the totem as the glow starts.
		local start = glow:CreateAnimationGroup()
		start:SetToFinalAlpha(true)
		local shrink = start:CreateAnimation("Scale")
		shrink:SetTarget(flash)
		shrink:SetScaleFrom(1.6, 1.6)
		shrink:SetScaleTo(1, 1)
		shrink:SetDuration(FLASH_TIME)
		shrink:SetSmoothing("OUT")
		local fade = start:CreateAnimation("Alpha")
		fade:SetTarget(flash)
		fade:SetFromAlpha(1)
		fade:SetToAlpha(0)
		fade:SetDuration(FLASH_TIME)

		glow.spin, glow.pulse, glow.start = spin, pulse, start
		glows[button] = glow
	end
	return glow
end

local function SetGlowing(glow, red)
	if red then
		if not glow:IsShown() then
			glow:Show()
			glow.start:Play()
			glow.spin:Play()
			glow.pulse:Play()
		elseif not glow.spin:IsPlaying() then
			-- Blizzard reuses the buttons, and hiding one stops its animations; pick them up again.
			glow.spin:Play()
			glow.pulse:Play()
		end
	elseif glow:IsShown() then
		glow.start:Stop()
		glow.spin:Stop()
		glow.pulse:Stop()
		glow:Hide()
	end
end

local function UpdateButton(button)
	local cooldown = button.Icon and button.Icon.Cooldown
	if cooldown then
		cooldown:SetDrawSwipe(not hideSwipe)
	end
	local slot = button.slot
	local red = rangeWarning and slot ~= nil and outOfRange[slot] == true
	local glow = red and Glow(button) or glows[button]
	if glow then SetGlowing(glow, red) end
end

local function UpdateButtons()
	for button in ActiveButtons() do
		UpdateButton(button)
	end
end

-- Range ----------------------------------------------------------------------------------------------------------------

local CAST_WINDOW = 0.5  -- seconds between a totem spell's cast and the totem appearing, either way round
local INTERVAL = 0.25    -- position checks in combat

local rangeBySpell = {}  -- [spellID] = range in yards from the spell description, or false when it has none
local isCallSpell = {}   -- [spellID] = whether it's Totemic Call
local lastCast, lastCastTime -- your last spell, for naming totems while the game hides them
local pending = {}       -- [slot] = time a totem appeared that couldn't be named yet
local ticker
-- Set from PLAYER_REGEN_DISABLED/ENABLED, which arrive as combat starts and ends; InCombatLockdown can lag them.
local inCombat = InCombatLockdown()

local function SpellRange(spellID)
	local range = rangeBySpell[spellID]
	if range ~= nil then return range end
	local description = C_Spell and C_Spell.GetSpellDescription and Plain(C_Spell.GetSpellDescription(spellID))
	if type(description) ~= "string" or description == "" then
		if C_Spell and C_Spell.RequestLoadSpellData then C_Spell.RequestLoadSpellData(spellID) end
		return nil
	end
	range = tonumber(description:match(L.TOTEM_RANGE_PATTERN)) or false
	rangeBySpell[spellID] = range
	return range
end

-- Reads every totem spell's range ahead of time, out of combat, so it's ready when a totem goes down in combat.
local function LoadRanges()
	if not GetMultiCastTotemSpells then return end
	for slot = 1, MAX_TOTEMS or 4 do
		for _, spellID in ipairs({ GetMultiCastTotemSpells(slot) }) do
			if type(spellID) == "number" then SpellRange(spellID) end
		end
	end
end

-- The buff names a totem can give: its own name, without a rank, and without the word "Totem".
local function BuffNames(totemName)
	local names = { totemName }
	local base = totemName:gsub(" [IVXL]+$", "")
	if base ~= totemName then names[#names + 1] = base end
	local suffix = L.TOTEM_SUFFIX
	if suffix and suffix ~= "" and #base > #suffix and base:sub(-#suffix) == suffix then
		names[#names + 1] = base:sub(1, -#suffix - 1)
	end
	return names
end

-- Whether a buff came from you: your own totems count as yours, another shaman's don't.
local function IsOwn(aura)
	local own = Plain(aura.isFromPlayerOrPlayerPet)
	if own ~= nil then return own == true end
	local source = Plain(aura.sourceUnit)
	return source == "player" or source == "pet"
end

-- Whether you have this totem's buff from your own totem. Only asked out of combat: in combat the game hides these
-- buffs from addons entirely.
local function HasBuff(names)
	local lookup = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
	if not lookup then return nil end
	for _, name in ipairs(names) do
		local ok, aura = pcall(lookup, "player", name, "HELPFUL")
		if not ok or (issecretvalue and issecretvalue(aura)) then return nil end
		if aura and IsOwn(aura) then return true end
	end
	return false
end

local function Position()
	local x, y, _, instance = UnitPosition("player")
	return Plain(x), Plain(y), Plain(instance)
end

-- true or false, or nil when the position can't tell.
local function OutByPosition(totem, x, y, instance)
	if not totem.range or not totem.x or not x then return nil end
	if instance ~= totem.instance then return true end
	local dx, dy = x - totem.x, y - totem.y
	return dx * dx + dy * dy > totem.range * totem.range
end

local function Check()
	local x, y, instance = Position()
	local changed = false
	for slot, totem in pairs(totems) do
		local out
		local has
		if not inCombat and totem.names then has = HasBuff(totem.names) end
		if has then
			totem.seen = true
			out = false
		elseif has == false and totem.seen then
			out = true
		else
			-- In combat, or a buff that hasn't shown up yet: go by distance.
			out = OutByPosition(totem, x, y, instance)
			if out == nil then out = outOfRange[slot] == true end
		end
		if out ~= (outOfRange[slot] == true) then
			outOfRange[slot] = out or nil
			changed = true
		end
	end
	if changed then UpdateButtons() end
end

-- UNIT_AURA can come in bursts; check once at the end of the frame.
local checkPending = false

local function RunPendingCheck()
	checkPending = false
	Check()
end

local function QueueCheck()
	if not checkPending then
		checkPending = true
		C_Timer.After(0, RunPendingCheck)
	end
end

local auraEvents = CreateFrame("Frame")
auraEvents:SetScript("OnEvent", QueueCheck)

-- Out of combat: buff changes. In combat: a position check four times a second, only while a totem with a range is
-- down.
local function UpdateListeners()
	local active = rangeWarning and next(totems) ~= nil
	if active and not inCombat then
		if not auraEvents:IsEventRegistered("UNIT_AURA") then
			auraEvents:RegisterUnitEvent("UNIT_AURA", "player")
		end
	elseif auraEvents:IsEventRegistered("UNIT_AURA") then
		auraEvents:UnregisterEvent("UNIT_AURA")
	end
	local needTicker = false
	if active and inCombat then
		for _, totem in pairs(totems) do
			if totem.range then needTicker = true break end
		end
	end
	if needTicker and not ticker then
		ticker = C_Timer.NewTicker(INTERVAL, Check)
	elseif not needTicker and ticker then
		ticker:Cancel()
		ticker = nil
	end
end

local function Track(slot, spellID, name)
	local totem = { seen = false }
	if type(name) ~= "string" or name == "" then
		name = spellID and C_Spell and C_Spell.GetSpellName and Plain(C_Spell.GetSpellName(spellID))
	end
	if type(name) == "string" and name ~= "" then totem.names = BuffNames(name) end
	totem.range = spellID and SpellRange(spellID) or nil
	totem.x, totem.y, totem.instance = Position()
	if totem.names or totem.range then totems[slot] = totem end
end

-- While the game hides totem details, the totem is named from the spell you cast: a totem spell for that slot, or
-- a Call, whose totem for that slot is the one on its page of the totem bar.
local function SpellFromCast(slot)
	if not lastCast or GetTime() - lastCastTime > CAST_WINDOW then return nil end
	if GetMultiCastTotemSpells then
		for _, spellID in ipairs({ GetMultiCastTotemSpells(slot) }) do
			if spellID == lastCast then return lastCast end
		end
	end
	local calls = TOTEM_MULTI_CAST_SUMMON_SPELLS
	local barIndex = C_ActionBar and C_ActionBar.GetMultiCastBarIndex and C_ActionBar.GetMultiCastBarIndex()
	if calls and type(barIndex) == "number" then
		for page, callID in ipairs(calls) do
			if callID == lastCast then
				local action = (barIndex - 1) * (NUM_ACTIONBAR_BUTTONS or 12)
					+ (page - 1) * (NUM_MULTI_CAST_BUTTONS_PER_PAGE or 4) + slot
				local kind, id = GetActionInfo(action)
				kind, id = Plain(kind), Plain(id)
				return kind == "spell" and type(id) == "number" and id or nil
			end
		end
	end
	return nil
end

local function IsSecretSlot(slot)
	return C_Secrets and C_Secrets.ShouldTotemSlotBeSecret and C_Secrets.ShouldTotemSlotBeSecret(slot) or false
end

-- A totem appeared in, changed in or left this slot.
local function TrackSlot(slot)
	totems[slot] = nil
	outOfRange[slot] = nil
	pending[slot] = nil
	if not rangeWarning then return end
	if not IsSecretSlot(slot) then
		local haveTotem, name, _, duration, _, _, spellID = GetTotemInfo(slot)
		haveTotem, name, duration, spellID = Plain(haveTotem), Plain(name), Plain(duration), Plain(spellID)
		if haveTotem and duration and duration > 0 then
			Track(slot, spellID, name)
		end
		return
	end
	-- Hidden: a totem went down if you just cast one for this slot; otherwise it may have ended, or the cast is
	-- still to come.
	local spellID = SpellFromCast(slot)
	if spellID then
		Track(slot, spellID)
	else
		pending[slot] = GetTime()
	end
end

local function TrackAll()
	for slot = 1, MAX_TOTEMS or 4 do
		TrackSlot(slot)
	end
	UpdateListeners()
	Check()
	UpdateButtons()
end

local function IsTotemicCall(spellID)
	local known = isCallSpell[spellID]
	if known == nil then
		local name = C_Spell and C_Spell.GetSpellName and Plain(C_Spell.GetSpellName(spellID))
		if name == nil then return false end
		known = name == L.TOTEMIC_CALL
		isCallSpell[spellID] = known
	end
	return known
end

local function OnSpellCast(spellID)
	lastCast, lastCastTime = spellID, GetTime()
	local changed = false
	-- Totems that appeared just before their cast was reported.
	for slot, time in pairs(pending) do
		pending[slot] = nil
		if lastCastTime - time <= CAST_WINDOW then
			local totemSpell = SpellFromCast(slot)
			if totemSpell then
				Track(slot, totemSpell)
				changed = true
			end
		end
	end
	-- Totemic Call brings your totems back to you without the game reporting a totem change.
	if IsTotemicCall(spellID) then
		local x, y, instance = Position()
		for _, totem in pairs(totems) do
			totem.x, totem.y, totem.instance = x, y, instance
		end
		changed = true
	end
	if changed then
		UpdateListeners()
		Check()
	end
end

-- Refreshing -----------------------------------------------------------------------------------------------------------

local function Refresh()
	local swipe, range = false, false
	for _, system in ipairs(Systems.GetRegistered()) do
		if IsPlayerFrame(system) then
			local key = Systems.KeyFor(system)
			swipe = Layouts.Get(key, FIELD_SWIPE) == true
			range = Layouts.Get(key, FIELD_RANGE) == true
			break
		end
	end
	hideSwipe = swipe
	if range ~= rangeWarning then
		rangeWarning = range
		if range and not inCombat then LoadRanges() end
		TrackAll()
	else
		UpdateButtons()
	end
end

ns.RegisterRefresher(Refresh)

ns.OnReady(function()
	local frame = TotemFrame
	if frame and type(frame.Update) == "function" then
		hooksecurefunc(frame, "Update", UpdateButtons)
	end

	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_TOTEM_UPDATE")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	events:SetScript("OnEvent", function(_, event, arg1, _, arg3)
		if not rangeWarning then return end
		if event == "PLAYER_TOTEM_UPDATE" then
			local slot = Plain(arg1)
			if type(slot) == "number" then
				TrackSlot(slot)
				UpdateListeners()
				Check()
			else
				TrackAll()
			end
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			local spellID = Plain(arg3)
			if type(spellID) == "number" then OnSpellCast(spellID) end
		elseif event == "PLAYER_REGEN_DISABLED" then
			inCombat = true
			UpdateListeners()
		elseif event == "PLAYER_REGEN_ENABLED" then
			inCombat = false
			-- Totem details are readable again: drop totems that ended, pick up ones that couldn't be named, and the
			-- buff check takes over from the distance check.
			for slot = 1, MAX_TOTEMS or 4 do
				pending[slot] = nil
				if not IsSecretSlot(slot) then
					local haveTotem, name, _, duration, _, _, spellID = GetTotemInfo(slot)
					haveTotem, name, duration, spellID = Plain(haveTotem), Plain(name), Plain(duration), Plain(spellID)
					local totem = totems[slot]
					if not haveTotem or not duration or duration <= 0 then
						totems[slot], outOfRange[slot] = nil, nil
					elseif not totem then
						Track(slot, spellID, name)
					elseif not totem.names and type(name) == "string" and name ~= "" then
						totem.names = BuffNames(name)
					end
				end
			end
			LoadRanges()
			UpdateListeners()
			Check()
			UpdateButtons()
		else
			inCombat = InCombatLockdown()
			if not inCombat then LoadRanges() end
			TrackAll()
		end
	end)
end)

-- Options ------------------------------------------------------------------------------------------------------------

local function Option(order, field, label)
	ns.RegisterOption({
		kind = "checkbox",
		order = order,
		appliesTo = IsPlayerFrame,
		label = function() return L[label] end,
		get = function(system) return Layouts.Get(Systems.KeyFor(system), field) == true end,
		set = function(system, value)
			Layouts.Set(Systems.KeyFor(system), field, value or nil)
			ns.RequestRefresh()
		end,
	})
end

Option(77, FIELD_SWIPE, "HIDE_TOTEM_SWIPE")
Option(78, FIELD_RANGE, "TOTEM_RANGE_WARNING")
