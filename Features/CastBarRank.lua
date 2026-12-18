-- Show Spell Rank for the Player Cast Bar: "Healing Wave (Rank 2)" in place of Blizzard's "Healing Wave".
--
-- Blizzard writes the bar's text once, when a cast or channel starts (CastingBarMixin:OnEvent sets Text to the
-- spell name from UnitCastingInfo / UnitChannelInfo). EditTime's OnEvent script hook runs right after, reads the
-- spell's rank from its subtext and adds it to the text. Later texts (Interrupted, Failed) are left alone.
-- Setting a font string's text is a plain widget call, and your own casts aren't hidden in combat, so this keeps
-- working in combat. Works whether the bar is locked to the Player Frame or not.
local _, ns = ...

local Systems, Layouts = ns.Systems, ns.Layouts
local L = ns.L

local FIELD = "showSpellRank"

local SYS = Enum.EditModeSystem or {}

local ipairs, type = ipairs, type
local UnitCastingInfo, UnitChannelInfo = UnitCastingInfo, UnitChannelInfo
local issecretvalue = issecretvalue or function() return false end

local enabled = false

-- Events where Blizzard sets the text, and where the spell ID comes from.
local START_EVENTS = {
	UNIT_SPELLCAST_START = UnitCastingInfo,
	UNIT_SPELLCAST_CHANNEL_START = UnitChannelInfo,
	UNIT_SPELLCAST_EMPOWER_START = UnitChannelInfo,
}

local function IsPlayerCastBar(system)
	return SYS.CastBar ~= nil and system.system == SYS.CastBar and system == PlayerCastingBarFrame
end

local function Plain(value)
	if value == nil or issecretvalue(value) then return nil end
	return value
end

-- The spell's rank as the game words it ("Rank 2"), or nil for a spell without ranks. Subtexts like "Racial" or
-- "Passive" have no number in them and aren't ranks.
local function RankText(spellID)
	local subtext
	if C_Spell and C_Spell.GetSpellSubtext then
		subtext = C_Spell.GetSpellSubtext(spellID)
	elseif GetSpellSubtext then
		subtext = GetSpellSubtext(spellID)
	end
	subtext = Plain(subtext)
	if type(subtext) ~= "string" or not subtext:find("%d") then return nil end
	return subtext
end

-- UnitCastingInfo and UnitChannelInfo: name, text (what Blizzard shows), ..., spellID (8th for channels, 9th for
-- casts).
local function CurrentSpell(info, unit)
	local name, text, spellID, _
	if info == UnitChannelInfo then
		name, text, _, _, _, _, _, spellID = info(unit)
	else
		name, text, _, _, _, _, _, _, spellID = info(unit)
	end
	return Plain(text) or Plain(name), Plain(spellID)
end

local function OnEvent(bar, event, unit)
	if not enabled then return end
	local info = START_EVENTS[event]
	if not info or unit ~= bar.unit or not bar.Text then return end

	local name, spellID = CurrentSpell(info, unit)
	if type(name) ~= "string" or type(spellID) ~= "number" then return end
	local rank = RankText(spellID)
	if not rank then return end

	-- Only when Blizzard's text is the plain spell name, so nothing else it wrote is replaced.
	local text = Plain(bar.Text:GetText())
	if text ~= name then return end
	bar.Text:SetText(L.SPELL_WITH_RANK:format(name, rank))
end

local function Refresh()
	local value = false
	for _, system in ipairs(Systems.GetRegistered()) do
		if IsPlayerCastBar(system) then
			value = Layouts.Get(Systems.KeyFor(system), FIELD) == true
			break
		end
	end
	enabled = value
end

ns.RegisterRefresher(Refresh)

ns.OnReady(function()
	local bar = PlayerCastingBarFrame
	if bar and bar:GetScript("OnEvent") then
		bar:HookScript("OnEvent", OnEvent)
	end
end)

-- Options ------------------------------------------------------------------------------------------------------------

ns.RegisterOption({
	kind = "checkbox",
	order = 21,
	appliesTo = IsPlayerCastBar,
	label = function() return L.SHOW_SPELL_RANK end,
	get = function(system) return Layouts.Get(Systems.KeyFor(system), FIELD) == true end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD, value or nil)
		ns.RequestRefresh()
	end,
})
