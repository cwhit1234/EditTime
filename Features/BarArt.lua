-- Keeps bar art crisp while EditTime sets a bar's width (Bar Width, Match Width): the Player Cast Bar and the Swing
-- Timer bars.
--
-- Blizzard draws these bars' border, background and fill as single atlases stretched to the bar's width. They're
-- about 210 units wide, so at raid width (1000+) the rounded ends stretch with the rest. EditTime slices them
-- (Texture:SetTextureSliceMargins): the ends keep their shape and only the middle stretches. The margins are in the
-- art's texels, two to a UI unit (see Features/PRDVertical.lua). The swing bars draw their art at twice its size;
-- the client scales the sliced ends with it (checked in game).
--
-- Blizzard changes the fill and flash atlases on every cast or swing type, so the slicing is applied again after each
-- change. Only widget calls on textures of frames that aren't protected, so this works in combat too. Back at
-- Blizzard's width, the slicing is removed.
local _, ns = ...

local BarArt = {}
ns.BarArt = BarArt

local type, ipairs, min, hooksecurefunc = type, ipairs, math.min, hooksecurefunc

local TEXELS_PER_UNIT = 2
local CAP_UNITS = 16       -- each end kept whole: more than the rounded ends of every bar atlas seen
local STRETCHED = Enum.UITextureSliceMode and Enum.UITextureSliceMode.Stretched or 0

-- The textures Blizzard stretches across the whole bar (read in game), and the StatusBar whose fill is stretched too.
local KINDS = {
	castBar = {
		keys = { "Border", "Background", "TextBorder", "DropShadow", "Flash", "ChargeFlash" },
		statusBar = function(frame) return frame end,
	},
	swingTimer = {
		keys = { "Border", "Background" },
		statusBar = function(frame) return frame.StatusBar end,
	},
}

local sliced = setmetatable({}, { __mode = "k" }) -- [frame] = true while sliced
local hooked = setmetatable({}, { __mode = "k" })

local function Fill(statusBar)
	local fill = statusBar and statusBar.GetStatusBarTexture and statusBar:GetStatusBarTexture()
	if fill and fill.SetTextureSliceMargins then return fill end
	return nil
end

local function Textures(frame, kind)
	local list = {}
	for _, key in ipairs(kind.keys) do
		local texture = frame[key]
		if type(texture) == "table" and texture.SetTextureSliceMargins then
			list[#list + 1] = texture
		end
	end
	list[#list + 1] = Fill(kind.statusBar(frame))
	return list
end

local function Slice(texture)
	local atlas = texture.GetAtlas and texture:GetAtlas()
	local info = atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
	if not (info and info.width and info.width > 0) then return end
	-- Never more than a quarter of the art per end, so a narrow atlas still has a middle to stretch.
	local cap = min(CAP_UNITS, info.width / 4) * TEXELS_PER_UNIT
	texture:SetTextureSliceMargins(cap, 0, cap, 0)
	if texture.SetTextureSliceMode then
		texture:SetTextureSliceMode(STRETCHED)
	end
end

local function Unslice(texture)
	if texture.ClearTextureSlice then
		texture:ClearTextureSlice()
	else
		texture:SetTextureSliceMargins(0, 0, 0, 0)
	end
end

-- Blizzard set a new atlas on one of the textures.
local function OnAtlasChanged(texture)
	local frame = texture.etArtOwner
	if frame and sliced[frame] then Slice(texture) end
end

local function HookTexture(frame, texture)
	if hooked[texture] then return end
	hooked[texture] = true
	texture.etArtOwner = frame
	if type(texture.SetAtlas) == "function" then
		hooksecurefunc(texture, "SetAtlas", OnAtlasChanged)
	end
end

local function HookStatusBar(frame, statusBar)
	if not statusBar or hooked[statusBar] then return end
	hooked[statusBar] = true
	if type(statusBar.SetStatusBarTexture) == "function" then
		hooksecurefunc(statusBar, "SetStatusBarTexture", function(self)
			local fill = Fill(self)
			if fill and sliced[frame] then
				HookTexture(frame, fill)
				Slice(fill)
			end
		end)
	end
end

-- kindName: "castBar" or "swingTimer". isSliced: true while EditTime sets the bar's width.
function BarArt.SetSliced(frame, kindName, isSliced)
	local kind = KINDS[kindName]
	if not kind then return end
	isSliced = isSliced and true or nil
	if sliced[frame] == isSliced then return end
	sliced[frame] = isSliced

	HookStatusBar(frame, kind.statusBar(frame))
	for _, texture in ipairs(Textures(frame, kind)) do
		HookTexture(frame, texture)
		if isSliced then Slice(texture) else Unslice(texture) end
	end
end
