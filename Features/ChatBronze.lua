-- Bronze Borders (Chat Frame): gives the chat tabs, the chat edit box and the chat buttons the same bronze borders as
-- the unit frames, minimap and bag bar.
--
-- Blizzard draws each of these as a single texture with the grey border, the dark fill and sometimes the icon baked
-- in together, so tinting can't turn the grey into bronze: multiplying a 25% grey only gets darker. EditTime ships
-- bronze copies of Blizzard's own textures instead (Media/ChatBronze, built by tools/build_chat_bronze.py from the
-- client's art export) and swaps them in. Every border pixel stays where Blizzard put it.
--
--  * Tabs, edit box, chat menu button, minimize and maximize buttons: plain texture files that Blizzard sets once in
--    XML and never changes, so they're swapped file for file and put back the same way.
--  * Channel, voice and text to speech buttons, and the quick join (friends) button: their frames are atlases. EditTime
--    puts its bronze copy of the atlas's file on the texture, with the atlas's own coordinates from
--    C_Texture.GetAtlasInfo, after checking the atlas really lives on the file that was recolored. If it doesn't,
--    the button is left as Blizzard drew it. The friends button changes atlas as it's pressed, so it's followed.
--
-- The edit box's focus border is left alone: Blizzard colors it to match the channel you're typing in. These are
-- plain widget calls on unprotected frames, so they're safe at any time, in combat included.
local _, ns = ...

local Systems, Layouts = ns.Systems, ns.Layouts
local L = ns.L

local FIELD = "bronzeBorders"
local SYS = Enum.EditModeSystem or {}

local MEDIA = "Interface\\AddOns\\EditTime\\Media\\ChatBronze\\"
local BLIZZARD = "Interface\\ChatFrame\\"

-- Atlases EditTime has bronze copies of: the Blizzard file each one lives on, its size in pixels, and the copy.
local BUTTON_SHEET = { path = "Interface\\ChatFrame\\ChatFrame", w = 256, h = 128, bronze = "ButtonSheet" }
local ATLASES = {
	["chatframe-button-up"] = BUTTON_SHEET,
	["chatframe-button-down"] = BUTTON_SHEET,
}
local SOCIAL_SHEET = { path = "Interface\\FriendsFrame\\SocialQueuingToast", w = 512, h = 64, bronze = "SocialSheet" }
for _, state in ipairs({ "friendslist", "group", "quickjoin" }) do
	ATLASES["quickjoin-button-" .. state .. "-up"] = SOCIAL_SHEET
	ATLASES["quickjoin-button-" .. state .. "-down"] = SOCIAL_SHEET
end

local ipairs, pairs, type, abs = ipairs, pairs, type, math.abs

local enabled = false
local swappedFiles = setmetatable({}, { __mode = "k" })  -- [texture] = { file, tile } Blizzard's original
local swappedAtlas = setmetatable({}, { __mode = "k" })  -- [texture] = { atlas, file, left, right, top, bottom }
local knownAtlas = setmetatable({}, { __mode = "k" })    -- [texture] = the atlas Blizzard last gave it

local function IsChatSystem(system)
	return SYS.ChatFrame ~= nil and system.system == SYS.ChatFrame
end

-- File textures -------------------------------------------------------------------------------------------------------

local function SwapFile(texture, bronze, original, tile)
	if not texture or type(texture.SetTexture) ~= "function" then return end
	if enabled then
		if tile then
			texture:SetTexture(MEDIA .. bronze, "REPEAT", "CLAMP")
		else
			texture:SetTexture(MEDIA .. bronze)
		end
		swappedFiles[texture] = swappedFiles[texture] or { BLIZZARD .. original, tile }
	elseif swappedFiles[texture] then
		local saved = swappedFiles[texture]
		if saved[2] then
			texture:SetTexture(saved[1], "REPEAT", "CLAMP")
		else
			texture:SetTexture(saved[1])
		end
		swappedFiles[texture] = nil
	end
end

local function SwapButtonFiles(button, normal, pushed, normalOriginal, pushedOriginal)
	if not button or type(button.GetNormalTexture) ~= "function" then return end
	SwapFile(button:GetNormalTexture(), normal, normalOriginal)
	SwapFile(button:GetPushedTexture(), pushed, pushedOriginal)
end

-- Atlas textures ------------------------------------------------------------------------------------------------------

local fileIDs = {}
local function FileID(path)
	if fileIDs[path] == nil then
		fileIDs[path] = false
		if type(GetFileIDFromPath) == "function" then
			fileIDs[path] = GetFileIDFromPath(path) or GetFileIDFromPath(path .. ".blp") or false
		end
	end
	return fileIDs[path]
end

-- Where the atlas sits, if it really is on the file EditTime recolored. Checked by file ID where the client can say,
-- and otherwise by the atlas's pixel size matching its coordinates on a file that size.
local function AtlasCoords(atlas, source)
	local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
	if not info or not info.leftTexCoord or not info.rightTexCoord then return nil end
	local expected = FileID(source.path)
	if expected and info.file then
		if expected ~= info.file then return nil end
	elseif info.width and info.height then
		local w = (info.rightTexCoord - info.leftTexCoord) * source.w
		local h = (info.bottomTexCoord - info.topTexCoord) * source.h
		if abs(w - info.width) > 0.5 or abs(h - info.height) > 0.5 then return nil end
	else
		return nil
	end
	return info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord, info.file
end

local function SwapAtlas(texture)
	if not texture or type(texture.GetAtlas) ~= "function" then return end
	if enabled then
		if swappedAtlas[texture] then return end
		-- Once swapped the texture no longer reports its atlas, so the name is remembered for turning it back on.
		local atlas = texture:GetAtlas() or knownAtlas[texture]
		local source = atlas and ATLASES[atlas]
		if not source then return end
		local left, right, top, bottom, file = AtlasCoords(atlas, source)
		if not left then return end
		knownAtlas[texture] = atlas
		texture:SetTexture(MEDIA .. source.bronze)
		texture:SetTexCoord(left, right, top, bottom)
		swappedAtlas[texture] = { atlas, file, left, right, top, bottom }
	elseif swappedAtlas[texture] then
		-- Put back exactly what the atlas draws: Blizzard's file and the atlas's coordinates. SetAtlas alone doesn't
		-- undo a texture whose file and coordinates were changed by hand.
		local saved = swappedAtlas[texture]
		swappedAtlas[texture] = nil
		if saved[2] then
			texture:SetTexture(saved[2])
			texture:SetTexCoord(saved[3], saved[4], saved[5], saved[6])
		else
			texture:SetTexCoord(0, 1, 0, 1)
			texture:SetAtlas(saved[1])
		end
	end
end

local function SwapButtonAtlas(button)
	if not button or type(button.GetNormalTexture) ~= "function" then return end
	SwapAtlas(button:GetNormalTexture())
	SwapAtlas(button:GetPushedTexture())
end

-- Chat windows --------------------------------------------------------------------------------------------------------

local function ApplyTabArt(owner, minimized)
	if not owner then return end
	local suffix = minimized and "Min" or ""
	local original = minimized and "-min" or ""
	SwapFile(owner.Left, "TabLeft" .. suffix, "ChatFrameTab-BGLeft" .. original)
	SwapFile(owner.Middle, "TabMid" .. suffix, "ChatFrameTab-BGMid" .. original, true)
	SwapFile(owner.Right, "TabRight" .. suffix, "ChatFrameTab-BGRight" .. original)
end

local function ApplyChatFrame(frame)
	if not frame then return end
	local name = frame:GetName()
	if not name then return end

	ApplyTabArt(_G[name .. "Tab"], false)

	local editBox = frame.editBox or _G[name .. "EditBox"]
	local editName = editBox and editBox:GetName()
	if editName then
		SwapFile(_G[editName .. "Left"], "EditLeft", "UI-ChatInputBorder-Left2")
		SwapFile(_G[editName .. "Mid"], "EditMid", "UI-ChatInputBorder-Mid2", true)
		SwapFile(_G[editName .. "Right"], "EditRight", "UI-ChatInputBorder-Right2")
	end

	local buttonFrame = frame.buttonFrame
	SwapButtonFiles(buttonFrame and buttonFrame.minimizeButton, "MinimizeUp", "MinimizeDown",
		"UI-ChatIcon-Minimize-Up", "UI-ChatIcon-Minimize-Down")

	local minFrame = frame.minFrame
	if minFrame then
		ApplyTabArt(minFrame, true)
		local minName = minFrame:GetName()
		SwapButtonFiles(minName and _G[minName .. "MaximizeButton"], "MaximizeUp", "MaximizeDown",
			"UI-ChatIcon-Maximize-Up", "UI-ChatIcon-Maximize-Down")
	end
end

local function ApplyButtons()
	SwapButtonFiles(ChatFrameMenuButton, "MenuUp", "MenuDown", "UI-ChatIcon-Chat-Up", "UI-ChatIcon-Chat-Down")
	SwapButtonAtlas(ChatFrameChannelButton)
	SwapButtonAtlas(ChatFrameToggleVoiceDeafenButton)
	SwapButtonAtlas(ChatFrameToggleVoiceMuteButton)
	SwapButtonAtlas(TextToSpeechButton)

	local social = QuickJoinToastButton
	if social then
		SwapAtlas(social.FriendsButton)
		SwapAtlas(social.QueueButton)
	end
end

local function ApplyAll()
	for _, name in ipairs(CHAT_FRAMES or {}) do
		ApplyChatFrame(_G[name])
	end
	ApplyButtons()
	if not enabled then
		-- Anything swapped on a window that has since left CHAT_FRAMES.
		for texture, saved in pairs(swappedFiles) do
			if saved[2] then
				texture:SetTexture(saved[1], "REPEAT", "CLAMP")
			else
				texture:SetTexture(saved[1])
			end
			swappedFiles[texture] = nil
		end
	end
end

local function Refresh()
	local value = false
	for _, system in ipairs(Systems.GetRegistered()) do
		if IsChatSystem(system) then
			value = Layouts.Get(Systems.KeyFor(system), FIELD) == true
			break
		end
	end
	if value == enabled and not value then return end
	enabled = value
	ApplyAll()
end

ns.RegisterRefresher(Refresh)

ns.OnReady(function()
	-- New whisper and chat windows, and minimized windows, get their art when Blizzard creates them.
	local function OnWindowsChanged()
		if enabled then ApplyAll() end
	end
	for _, fn in ipairs({ "FCF_OpenTemporaryWindow", "FCF_OpenNewWindow", "FCF_MinimizeFrame" }) do
		if type(_G[fn]) == "function" then
			hooksecurefunc(fn, OnWindowsChanged)
		end
	end

	-- The social button switches atlases as it's pressed and as group invites come and go. Each switch puts
	-- Blizzard's grey art back, so the bronze copy follows it.
	local social = QuickJoinToastButton
	if social then
		for _, texture in ipairs({ social.FriendsButton, social.QueueButton }) do
			if type(texture.SetAtlas) == "function" then
				hooksecurefunc(texture, "SetAtlas", function(self, atlas)
					if not knownAtlas[self] then return end -- never touched by EditTime
					swappedAtlas[self] = nil
					knownAtlas[self] = atlas
					if enabled then
						SwapAtlas(self)
					else
						-- Coordinates EditTime set earlier can outlive SetAtlas, so draw the atlas explicitly.
						local info = atlas and C_Texture.GetAtlasInfo(atlas)
						if info and info.file and info.leftTexCoord then
							self:SetTexture(info.file)
							self:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
						end
					end
				end)
			end
		end
	end
end)

-- Options ------------------------------------------------------------------------------------------------------------

ns.RegisterOption({
	kind = "checkbox",
	order = 40,
	appliesTo = IsChatSystem,
	label = function() return L.BRONZE_BORDERS end,
	get = function(system) return Layouts.Get(Systems.KeyFor(system), FIELD) == true end,
	set = function(system, value)
		Layouts.Set(Systems.KeyFor(system), FIELD, value or nil)
		ns.RequestRefresh()
	end,
})
