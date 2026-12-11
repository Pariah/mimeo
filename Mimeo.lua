-- Mimeo: copies chat window setups from one of your characters to another, or carries one as a text string.
-- A setup is every chat window's name, font size, colour, alpha, shown/locked/docked/click-through state, saved
-- size and position, message groups and channels. Each character's setup is saved when it logs out.
-- This file is the core (saving, writing, strings); UI/ holds the options window.
local ADDON, M = ...
local LibDeflate = LibStub("LibDeflate")
local LibSerialize = LibStub("LibSerialize")

local WINDOWS = Constants.ChatFrameConstants.MaxChatWindows -- NUM_CHAT_WINDOWS is only a deprecated shim on Forever
local FORMAT = 1                                           -- version of the table inside a Mimeo string
local PREFIX = "!MIMEO:"
local OLD_PREFIX = "!COPYBARA:"                            -- Copybara 1.x strings import too
-- Forever's FontString:SetText refuses nil, so every Blizzard string gets a plain fallback.
local NAME_PATTERN = CHAT_NAME_TEMPLATE or "Chat %d"

M.WINDOWS, M.PREFIX, M.OLD_PREFIX, M.NAME_PATTERN = WINDOWS, PREFIX, OLD_PREFIX, NAME_PATTERN
M.version = C_AddOns.GetAddOnMetadata(ADDON, "Version") or "?"

local db -- MimeoDB: { toons = { [character] = { windows = { [1..WINDOWS] = window } } }, pick = { [character] = source } }

function M.Say(text) DEFAULT_CHAT_FRAME:AddMessage("|cffa991f7Mimeo|r " .. text) end
local Say = M.Say

-- This character's key. With Forever's regional unique names the second return of UnitName is a surname.
function M.Me()
    local first, second = UnitName("player")
    if second and second ~= "" then return first .. " " .. second end
    return first .. " - " .. (GetRealmName() or "?")
end
local Me = M.Me

-------------------------------------------------------------------------------
--  Reading and writing the client's chat windows
-------------------------------------------------------------------------------
-- GetChatWindowChannels returns name, zone flag, name, zone flag...: only the names are channels.
local function ChannelNames(...)
    local names = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if type(v) == "string" then names[#names + 1] = v end
    end
    return names
end

function M.ReadWindows()
    local windows = {}
    for i = 1, WINDOWS do
        local frame = _G["ChatFrame" .. i]
        local id = frame and frame:GetID() or i
        local name, size, r, g, b, alpha, shown, locked, docked, clickThrough = GetChatWindowInfo(i)
        local width, height = GetChatWindowSavedDimensions(i)
        local point, x, y = GetChatWindowSavedPosition(i)
        windows[i] = {
            name = name, size = size, colour = { r, g, b }, alpha = alpha,
            shown = shown and true or false, locked = locked and true or false, docked = docked,
            clickThrough = clickThrough and true or false,
            width = width, height = height, anchor = point and { point, x or 0, y or 0 } or nil,
            groups = { GetChatWindowMessages(id) }, channels = ChannelNames(GetChatWindowChannels(id)),
        }
    end
    return windows
end

function M.Complete(windows)
    if type(windows) ~= "table" then return false end
    for i = 1, WINDOWS do
        if type(windows[i]) ~= "table" then return false end
    end
    return true
end
local Complete = M.Complete

-- Writes a setup into the client, then reloads: the client rebuilds every chat frame from what was written.
function M.WriteWindows(windows)
    if not Complete(windows) then
        Say("Those chat settings are incomplete or damaged. Nothing changed.")
        return
    end
    for i = 1, WINDOWS do
        local frame, w = _G["ChatFrame" .. i], windows[i]
        if frame then
            SetChatWindowName(i, (w.name and w.name ~= "") and w.name or NAME_PATTERN:format(i))
            local c = w.colour
            if c and c[1] and c[2] and c[3] then SetChatWindowColor(i, c[1], c[2], c[3]) end
            if w.alpha then SetChatWindowAlpha(i, w.alpha) end
            if w.size then SetChatWindowSize(i, w.size) end
            SetChatWindowShown(i, w.shown == true)
            SetChatWindowLocked(i, w.locked == true)
            SetChatWindowDocked(i, w.docked)
            SetChatWindowUninteractable(i, w.clickThrough == true)
            if (w.width or 0) > 0 and (w.height or 0) > 0 then SetChatWindowSavedDimensions(i, w.width, w.height) end
            if w.anchor then SetChatWindowSavedPosition(i, w.anchor[1], w.anchor[2] or 0, w.anchor[3] or 0) end
            -- Message groups and channels live on the frame (ChatFrameMixin; the ChatFrame_* globals are shims).
            frame:RemoveAllMessageGroups()
            frame:RemoveAllChannels()
            frame:ReceiveAllPrivateMessages()
            for _, group in ipairs(w.groups or {}) do frame:AddMessageGroup(group) end
            for _, channel in ipairs(w.channels or {}) do frame:AddChannel(channel) end
        end
    end
    ReloadUI()
end

-------------------------------------------------------------------------------
--  Strings
-------------------------------------------------------------------------------
function M.Encode(windows)
    local packed = LibSerialize:SerializeEx({ errorOnUnserializableType = false }, { format = FORMAT, windows = windows })
    return PREFIX .. LibDeflate:EncodeForPrint(LibDeflate:CompressDeflate(packed, { level = 9 }))
end

-- A Copybara 1.x string holds an array of windows under Copybara's field names.
local function FromCopybara(old)
    local windows = {}
    for i = 1, WINDOWS do
        local o = old[i]
        if type(o) ~= "table" then return nil end
        windows[i] = {
            name = o.name, size = o.fontSize, colour = { o.r, o.g, o.b }, alpha = o.alpha,
            shown = o.shown and true or false, locked = o.locked and true or false, docked = o.docked,
            clickThrough = o.uninteractable and true or false, width = o.width, height = o.height,
            anchor = o.point and { o.point, o.xOfs or 0, o.yOfs or 0 } or nil,
            groups = o.DefaultMessages or {}, channels = ChannelNames(unpack(o.DefaultChannels or {})),
        }
    end
    return windows
end

-- Returns the windows in a pasted string and whether it was a Copybara string, or nil and why not.
function M.Decode(text)
    if type(text) ~= "string" or not text:find("%S") then
        return nil, "Paste a Mimeo string into the box first."
    end
    text = text:match("^%s*(.-)%s*$") -- pasting drags in spaces and line breaks
    local fromCopybara = false
    local body = text:sub(1, #PREFIX) == PREFIX and text:sub(#PREFIX + 1)
    if not body and text:sub(1, #OLD_PREFIX) == OLD_PREFIX then
        body, fromCopybara = text:sub(#OLD_PREFIX + 1), true
    end
    if not body or body == "" then return nil, "That isn't a Mimeo (or Copybara) string." end
    local raw = LibDeflate:DecodeForPrint(body)
    raw = raw and LibDeflate:DecompressDeflate(raw)
    if not raw then return nil, "That string is damaged: it doesn't unpack." end
    local ok, t = LibSerialize:Deserialize(raw)
    if not ok or type(t) ~= "table" then return nil, "That string is damaged: it doesn't read back." end
    if fromCopybara then
        local windows = FromCopybara(t)
        if not windows then return nil, "That Copybara string is incomplete." end
        return windows, true
    end
    if type(t.format) ~= "number" or t.format > FORMAT then
        return nil, "That string comes from a newer Mimeo. Update Mimeo and try again."
    end
    return t.windows, false
end

-------------------------------------------------------------------------------
--  What the options window calls
-------------------------------------------------------------------------------
-- Characters with a complete saved setup, sorted.
function M.Sources()
    local keys = {}
    for key, toon in pairs(db.toons) do
        if type(toon) == "table" and Complete(toon.windows) then keys[#keys + 1] = key end
    end
    table.sort(keys)
    return keys
end

function M.Picked() return db.pick[Me()] end
function M.SetPick(key) db.pick[Me()] = key end

-- The picked character's saved windows, or nil.
function M.PickedWindows()
    local from = db.pick[Me()]
    local toon = from and db.toons[from]
    return toon and toon.windows
end

function M.CopyPicked()
    local from = db.pick[Me()]
    if not from then return Say("Pick a character to copy from first.") end
    local toon = db.toons[from]
    if not (toon and toon.windows) then
        return Say(("Nothing saved for %s yet. Log in and out on that character once with Mimeo on."):format(from))
    end
    M.WriteWindows(toon.windows)
end

function M.Import(text)
    local windows, why = M.Decode(text)
    if not windows then return Say(why) end
    M.WriteWindows(windows)
end

-- The string for the picked character's setup, or this character's live one when none is picked.
function M.Export()
    local from = db.pick[Me()]
    local windows, whose = M.PickedWindows(), from
    if not windows then windows, whose = M.ReadWindows(), Me() end
    Say(("Put %s's chat settings in the box."):format(whose))
    return M.Encode(windows)
end

-------------------------------------------------------------------------------
--  Start-up and saving
-------------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
        MimeoDB = type(MimeoDB) == "table" and MimeoDB or {}
        MimeoDB.toons = MimeoDB.toons or {}
        MimeoDB.pick = MimeoDB.pick or {}
        db = MimeoDB
    elseif event == "PLAYER_LOGIN" then
        M.AddSettingsEntry()
    elseif event == "PLAYER_LOGOUT" and db then
        db.toons[Me()] = { windows = M.ReadWindows() }
    end
end)

SLASH_MIMEO1 = "/mimeo"
SlashCmdList.MIMEO = function() M.OpenOptions() end
