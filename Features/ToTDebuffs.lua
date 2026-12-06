-- Hide Debuffs (Target of Target and Focus Target, on their EditTime movers):
-- hides the four small debuff icons Blizzard shows beside the frame (TargetofTargetDebuffFrameTemplate, filled by
-- AuraUtil.RefreshAuras from TargetOfTargetMixin:Update).
--
-- The icons are plain frames, not protected and not part of any managed layout. Blizzard shows each one again on
-- every refresh, so a secure hook on its Show hides it straight away, before anything is drawn. EditTime remembers
-- which icons Blizzard wanted shown, so turning the option off brings them back without calling Blizzard's Lua.
local _, ns = ...

local Movers = ns.Movers
local L = ns.L

local FIELD = "hideDebuffs"
local NUM_DEBUFFS = 4 -- $parentDebuff1..4 in TargetofTargetFrameTemplate

local hooksecurefunc, ipairs, type = hooksecurefunc, ipairs, type

local hide = setmetatable({}, { __mode = "k" })   -- [icon] = true while the option hides it
local wanted = setmetatable({}, { __mode = "k" }) -- [icon] = true while Blizzard has it shown
local hooked = setmetatable({}, { __mode = "k" })
local busy = false

local entries = {} -- { def, parentName }

local function Icons(parentName)
	local parent = _G[parentName]
	local tot = parent and parent.totFrame
	local name = tot and tot:GetName()
	local list = {}
	if not name then return list end
	for i = 1, NUM_DEBUFFS do
		local icon = _G[name .. "Debuff" .. i]
		if type(icon) == "table" and type(icon.Hide) == "function" then list[#list + 1] = icon end
	end
	return list
end

local function OnShow(icon)
	if busy then return end
	wanted[icon] = true
	if hide[icon] then
		busy = true
		icon:Hide()
		busy = false
	end
end

local function OnHide(icon)
	if not busy then wanted[icon] = nil end -- Blizzard hid it: no debuff in that slot
end

local function Refresh()
	for _, entry in ipairs(entries) do
		local on = Movers.Get(entry.def, FIELD) == true
		for _, icon in ipairs(Icons(entry.parentName)) do
			if on and not hooked[icon] then
				hooked[icon] = true
				if icon:IsShown() then wanted[icon] = true end
				-- Method hooks rather than OnShow/OnHide: they also run while the frame itself is hidden.
				hooksecurefunc(icon, "Show", OnShow)
				hooksecurefunc(icon, "Hide", OnHide)
			end
			if on then
				hide[icon] = true
				if icon:IsShown() then
					busy = true
					icon:Hide()
					busy = false
				end
			elseif hide[icon] then
				hide[icon] = nil
				if wanted[icon] and not icon:IsShown() then
					busy = true
					icon:Show()
					busy = false
				end
			end
		end
	end
end

ns.RegisterRefresher(Refresh)

-- A checkbox row for a Target of Target / Focus Target mover (Features/ExtraMovers.lua).
function ns.ToTDebuffsMoverOption(def, parentName)
	entries[#entries + 1] = { def = def, parentName = parentName }
	return {
		kind = "checkbox",
		label = function() return L.HIDE_TOT_DEBUFFS end,
		get = function() return Movers.Get(def, FIELD) == true end,
		set = function(_, value)
			Movers.Set(def, FIELD, value or nil)
			ns.RequestRefresh()
		end,
	}
end
