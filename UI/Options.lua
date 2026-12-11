-- The options window (approved mockup, _dev/mockup.html): sidebar with brand and nav, ruled header, page body,
-- footer. Pages: Characters (pick a character, Apply, and what its setup holds), String (Export, the box, Import)
-- and About. M.OpenOptions(); /mimeo and the Options > AddOns entry open it.
local _, M = ...
local T, W = M.Theme, M.W
local C = T.C

local WIN_W, WIN_H, SIDE_W, HEAD_H, FOOT_H = 1000, 640, 210, 96, 52
local PAD_L, PAD_R, CTRL_PAD = 32, 34, 18
local BODY_W = WIN_W - SIDE_W - 2
local CARD_W = BODY_W - PAD_L - PAD_R
-- ROW_H is the least a settings row gets: rows grow to fit their description.
local ROW_H, ROW_TOP, ROW_BOTTOM = 64, 14, 12

local O -- the window

local PAGES = {
    { key = "chars", name = "Characters", icon = "Characters" },
    { key = "string", name = "String", icon = "String" },
    { key = "about", name = "About", icon = "About" },
}
local HEADS = {
    chars = { "Characters", "Copy another character's chat windows onto this one." },
    string = { "String", "Carry a chat setup as text: to another account, a friend, a forum post." },
    about = { "About", "Copies chat window setups between characters." },
}
local RELOADS = "Apply and Import reload your UI."

--------------------------------------------------------------------------------
-- Building blocks
--------------------------------------------------------------------------------
-- Numbered section heading: "01  COPY FROM ----------". Returns the number, which anchors the rest (moving it moves
-- the heading).
local function Heading(parent, n, text)
    local num = T.Text(parent, "mono", 11, C.dim)
    num:SetText(("%02d"):format(n))
    local fs = T.Text(parent, "caps", 11, C.quiet)
    fs:SetPoint("LEFT", num, "RIGHT", 10, 0)
    fs:SetText(text:upper())
    local rule = parent:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(T.RGBA(C.line))
    rule:SetHeight(T.Px(parent))
    rule:SetPoint("LEFT", fs, "RIGHT", 10, 0)
    rule:SetPoint("RIGHT", parent, "RIGHT", -PAD_R, 0)
    return num
end

local function Card(parent)
    local card = CreateFrame("Frame", nil, parent)
    card:SetSize(CARD_W, ROW_H)
    T.Box(card, 8, C.card, C.cardBorder)
    return card
end

local function RowLine(frame, y)
    local t = frame:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(T.RGBA(C.rowLine))
    t:SetHeight(T.Px(frame))
    t:SetPoint("TOPLEFT", 1, y or 0)
    t:SetPoint("TOPRIGHT", -1, y or 0)
    return t
end

-- A settings row: label and description on the left, the control on the right.
local function Row(card, first, label, desc, control, controlW)
    local row = CreateFrame("Frame", nil, card)
    row:SetSize(CARD_W, ROW_H)
    if not first then RowLine(row) end
    row.label = T.Text(row, "semibold", 13, C.label)
    row.label:SetPoint("TOPLEFT", CTRL_PAD, -ROW_TOP)
    row.label:SetText(label)
    row.desc = T.Text(row, "medium", 11.5, C.dim)
    row.desc:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -4)
    row.desc:SetWidth(CARD_W - CTRL_PAD * 2 - controlW - 20)
    row.desc:SetWordWrap(true)
    row.desc:SetSpacing(2)
    row.desc:SetText(desc)
    control:SetParent(row)
    control:ClearAllPoints()
    control:SetPoint("RIGHT", row, "RIGHT", -CTRL_PAD, 0)
    function row:Measure()
        local h = ROW_TOP + self.label:GetStringHeight() + 4 + self.desc:GetStringHeight() + ROW_BOTTOM
        return math.max(ROW_H, math.ceil(h))
    end
    return row
end

-- Stacks a card's rows from their measured heights; returns the card's height.
local function Stack(card, rows)
    local top = 0
    for _, row in ipairs(rows) do
        local h = row:Measure()
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -top)
        row:SetHeight(h)
        top = top + h
    end
    card:SetHeight(top)
    return top
end

-- Places headings and cards down a page: items are { anchor, height() }. Text sizes are only right once the fonts
-- have loaded, so pages run this on every refresh and again a frame later. Returns the content height.
local function Flow(body, items)
    local y = -22
    for _, it in ipairs(items) do
        it[1]:ClearAllPoints()
        it[1]:SetPoint("TOPLEFT", body, "TOPLEFT", PAD_L, y)
        local heading = it[2] == nil
        y = y - (heading and 26 or (it[2]() + 26))
    end
    return -y
end

--------------------------------------------------------------------------------
-- What a setup holds, for the Characters page and the String page's note. Lists the windows that are shown, docked
-- or named: the rest are the client's unused spares.
--------------------------------------------------------------------------------
local function Describe(windows)
    local list = {}
    if type(windows) ~= "table" then return list end
    for i = 1, M.WINDOWS do
        local w = windows[i]
        if type(w) == "table" and (w.shown or w.docked or (w.name and w.name ~= "")) then
            local groups = type(w.groups) == "table" and #w.groups or 0
            local channels = type(w.channels) == "table" and w.channels or {}
            local shows
            if groups > 0 then
                shows = ("%d message type%s"):format(groups, groups == 1 and "" or "s")
            elseif i == 2 then
                shows = "combat log"
            elseif #channels > 0 then
                shows = "channels only"
            else
                shows = "nothing"
            end
            local state
            if not w.shown then
                state = "hidden"
            elseif w.docked then
                state = ("docked · tab %d"):format(tonumber(w.docked) or 0)
            else
                state = "floating"
            end
            list[#list + 1] = {
                i = i, name = (w.name and w.name ~= "") and w.name or M.NAME_PATTERN:format(i),
                size = tonumber(w.size) or 0, colour = type(w.colour) == "table" and w.colour or {},
                shown = w.shown and true or false, shows = shows, channels = table.concat(channels, ", "), state = state,
            }
        end
    end
    return list
end

--------------------------------------------------------------------------------
-- Characters page
--------------------------------------------------------------------------------
local Chars = {}

-- Column x positions in the "What gets copied" card (the mockup's grid).
local COL = { no = 18, name = 52, font = 267, shows = 337, state = 602 }
local LINE_H, LINE_H2, HEAD_ROW = 38, 52, 32

local function WindowLine(card)
    local l = CreateFrame("Frame", nil, card)
    l:SetSize(CARD_W, LINE_H)
    RowLine(l)
    l.no = T.Text(l, "mono", 11, C.dim)
    l.no:SetPoint("LEFT", COL.no, 0)
    l.swatch = CreateFrame("Frame", nil, l)
    l.swatch:SetSize(9, 9)
    l.swatch:SetPoint("LEFT", COL.name, 0)
    l.swatch.box = T.Box(l.swatch, 2, C.text, C.border, "ARTWORK")
    l.name = T.Text(l, "semibold", 12.5, C.label)
    l.name:SetPoint("LEFT", l.swatch, "RIGHT", 8, 0)
    l.name:SetWidth(COL.font - COL.name - 17 - 14)
    l.font = T.Text(l, "mono", 11.5, C.quiet)
    l.font:SetPoint("LEFT", COL.font, 0)
    l.shows = T.Text(l, "medium", 12.5, C.quiet)
    l.shows:SetWidth(COL.state - COL.shows - 18)
    l.channels = T.Text(l, "medium", 11, C.dim)
    l.channels:SetPoint("TOPLEFT", l.shows, "BOTTOMLEFT", 0, -3)
    l.channels:SetWidth(COL.state - COL.shows - 18)
    l.state = T.Text(l, "medium", 11, C.dim)
    l.state:SetPoint("LEFT", COL.state, 0)
    l.state:SetWidth(CARD_W - COL.state - 12)
    function l:Set(d)
        self.no:SetText(("%02d"):format(d.i))
        local c = d.colour
        self.swatch.box:SetFill({ tonumber(c[1]) or 0, tonumber(c[2]) or 0, tonumber(c[3]) or 0, 1 })
        self.name:SetText(d.name)
        self.font:SetText(d.size > 0 and ("%d pt"):format(d.size) or "-")
        self.shows:SetText(d.shows)
        self.channels:SetText(d.channels)
        self.channels:SetShown(d.channels ~= "")
        self.state:SetText(d.state)
        self.shows:ClearAllPoints()
        if d.channels ~= "" then
            self.shows:SetPoint("TOPLEFT", self, "TOPLEFT", COL.shows, -12)
            self:SetHeight(LINE_H2)
        else
            self.shows:SetPoint("LEFT", self, "LEFT", COL.shows, 0)
            self:SetHeight(LINE_H)
        end
        self:SetAlpha(d.shown and 1 or 0.45)
    end
    return l
end

function Chars.Build(page)
    local scroll = W.Scroll(page)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT")
    local body = scroll.content
    body:SetWidth(BODY_W)
    page.scroll, page.body = scroll, body

    local h1 = Heading(body, 1, "Copy from")
    local card1 = Card(body)
    page.dropdown = W.Dropdown(card1, {
        width = 230, list = M.Sources, get = M.Picked,
        set = function(key) M.SetPick(key); Chars.Refresh(page) end,
        placeholder = "Pick a character", empty = "No characters yet",
    })
    local apply = W.Button(card1, "Apply", { minWidth = 80, onClick = function() M.CopyPicked() end,
        tip = "Copies the picked character's chat settings to this character and reloads the UI." })
    page.rows = {
        Row(card1, true, "Character", "A character shows up here once it has logged out with Mimeo on.", page.dropdown, 230),
        Row(card1, false, "Apply", "Writes the picked character's chat windows onto this character, then reloads your UI.", apply, 80),
    }
    page.apply = apply

    local h2 = Heading(body, 2, "What gets copied")
    local card2 = Card(body)
    local cols = { { "#", COL.no }, { "Window", COL.name }, { "Font", COL.font }, { "Shows", COL.shows }, { "State", COL.state } }
    page.head = {}
    for _, col in ipairs(cols) do
        local fs = T.Text(card2, "caps", 9.5, C.dim)
        fs:SetPoint("TOPLEFT", col[2], -12)
        fs:SetText(col[1]:upper())
        page.head[#page.head + 1] = fs
    end
    page.empty = T.Text(card2, "medium", 12.5, C.dim)
    page.empty:SetPoint("TOPLEFT", CTRL_PAD, -22)
    page.lines = {}
    page.card2 = card2

    page.flow = {
        { h1 }, { card1, function() return Stack(card1, page.rows) end },
        { h2 }, { card2, function() return card2:GetHeight() end },
    }
end

function Chars.Layout(page)
    page.scroll:SetContentHeight(Flow(page.body, page.flow))
end

function Chars.Refresh(page)
    page.dropdown:Refresh()
    local list = Describe(M.PickedWindows())
    local card = page.card2
    local any = #list > 0
    for _, fs in ipairs(page.head) do fs:SetShown(any) end
    page.empty:SetShown(not any)
    page.empty:SetText(M.Picked() and "Nothing saved for that character yet." or "Pick a character to see its chat windows.")
    local y = HEAD_ROW
    for i, d in ipairs(list) do
        local l = page.lines[i] or WindowLine(card)
        page.lines[i] = l
        l:Set(d)
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -y)
        l:Show()
        y = y + l:GetHeight()
    end
    for i = #list + 1, #page.lines do page.lines[i]:Hide() end
    card:SetHeight(any and y or 62)
    Chars.Layout(page)
    C_Timer.After(0, function() Chars.Layout(page) end)
end

--------------------------------------------------------------------------------
-- String page
--------------------------------------------------------------------------------
local Strings = {}

-- The line under the box: what the pasted string holds, or what's wrong with it.
local function Check(page, text)
    local info = page.info
    if not text:find("%S") then
        info:SetText("Empty.")
        info:SetTextColor(T.RGBA(C.dim))
        return
    end
    local windows, why = M.Decode(text)
    if windows and not M.Complete(windows) then
        windows, why = nil, "Those chat settings are incomplete or damaged."
    end
    if not windows then
        info:SetText(why)
        info:SetTextColor(T.RGBA(C.low))
        return
    end
    local names = {}
    for _, d in ipairs(Describe(windows)) do names[#names + 1] = d.name end
    local kind = text:match("^%s*(.-)$"):sub(1, #M.OLD_PREFIX) == M.OLD_PREFIX and "Copybara string" or "Mimeo string"
    info:SetText(("%s%s|r · %d chat window%s: %s"):format(T.Code(C.label), kind, #names, #names == 1 and "" or "s",
        table.concat(names, ", ")))
    info:SetTextColor(T.RGBA(C.dim))
end

function Strings.Build(page)
    local body = page
    local h1 = Heading(body, 1, "Export")
    local card1 = Card(body)
    local export = W.Button(card1, "Export", { minWidth = 80,
        tip = "Puts the picked character's chat settings in the box, or this character's if none is picked." })
    page.rows = { Row(card1, true, "Export",
        "Puts the picked character's setup in the box, or this character's own if none is picked.", export, 80) }
    page.export = export

    local h2 = Heading(body, 2, "Import")
    local card2 = Card(body)
    local AREA_H = 156
    card2:SetHeight(14 + AREA_H + 12 + 30 + 14)
    page.area = W.TextArea(card2, {
        placeholder = "Paste a Mimeo string here. Copybara strings work too.",
        onChange = function(text) Check(page, text) end,
    })
    page.area:SetPoint("TOPLEFT", CTRL_PAD, -14)
    page.area:SetSize(CARD_W - CTRL_PAD * 2, AREA_H)
    page.import = W.Button(card2, "Import", { minWidth = 80,
        tip = "Applies the string in the box to this character and reloads the UI. Copybara strings work too.",
        onClick = function() M.Import(page.area:GetText()) end })
    page.import:SetPoint("BOTTOMRIGHT", -CTRL_PAD, 14)
    page.clear = W.Button(card2, "Clear", { style = "ghost", onClick = function() page.area:SetText("") end })
    page.clear:SetPoint("RIGHT", page.import, "LEFT", -12, 0)
    page.info = T.Text(card2, "medium", 11.5, C.dim)
    page.info:SetPoint("LEFT", card2, "BOTTOMLEFT", CTRL_PAD, 14 + 15)
    page.info:SetPoint("RIGHT", page.clear, "LEFT", -16, 0)
    page.info:SetText("Empty.")
    export:SetScript("OnClick", function() page.area:SetText(M.Export(), true) end)

    page.flow = {
        { h1 }, { card1, function() return Stack(card1, page.rows) end },
        { h2 }, { card2, function() return card2:GetHeight() end },
    }
end

function Strings.Refresh(page)
    Flow(page, page.flow)
    C_Timer.After(0, function() Flow(page, page.flow) end)
end

--------------------------------------------------------------------------------
-- About page
--------------------------------------------------------------------------------
local About = {}

function About.Build(page)
    local L = T.Code(C.label)
    local h1 = Heading(page, 1, "What it does")
    local fs = T.Text(page, "medium", 13, C.quiet)
    fs:SetWidth(math.min(CARD_W, 620))
    fs:SetWordWrap(true)
    fs:SetSpacing(4)
    fs:SetText("Mimeo copies every chat window's name, font size, colour, transparency, size and position, whether it "
        .. "is shown, locked, docked or click-through, and which message types and channels it shows. "
        .. L .. "Each character saves its own setup when it logs out.|r")

    local function Table(entries, mono)
        local card = Card(page)
        card:SetHeight(#entries * 44)
        for i, e in ipairs(entries) do
            local k = T.Text(card, mono and "mono" or "semibold", mono and 12 or 13, C.text)
            k:SetPoint("TOPLEFT", CTRL_PAD, -(i - 1) * 44 - 15)
            k:SetText(e[1])
            local v = T.Text(card, "medium", 13, C.quiet)
            v:SetPoint("TOPLEFT", CTRL_PAD + 150, -(i - 1) * 44 - 15)
            v:SetText(e[2])
            if i > 1 then RowLine(card, -(i - 1) * 44) end
        end
        return card
    end

    local h2 = Heading(page, 2, "Commands")
    local t1 = Table({ { "/mimeo", "Opens this window." } }, true)
    local h3 = Heading(page, 3, "Good to know")
    local t2 = Table({
        { "New characters", "Log out once with Mimeo on, and the character joins the list." },
        { "Reloads", "Apply and Import reload your UI: the game rebuilds chat from what Mimeo wrote." },
        { "Copybara", "Its strings import. Don't run both: they both rewrite chat on Apply." },
    })
    page.flow = {
        { h1 }, { fs, function() return math.max(math.ceil(fs:GetStringHeight()), 40) end },
        { h2 }, { t1, function() return t1:GetHeight() end },
        { h3 }, { t2, function() return t2:GetHeight() end },
    }
end

function About.Refresh(page)
    Flow(page, page.flow)
    C_Timer.After(0, function() Flow(page, page.flow) end)
end

local BUILDERS = { chars = Chars, string = Strings, about = About }

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
local function Build()
    O = CreateFrame("Frame", "MimeoOptions", UIParent)
    O:SetSize(WIN_W, WIN_H)
    O:SetPoint("CENTER")
    O:SetFrameStrata("DIALOG")
    O:SetToplevel(true)
    O:SetClampedToScreen(true)
    O:EnableMouse(true)
    O:SetMovable(true)
    O:RegisterForDrag("LeftButton")
    O:SetScript("OnDragStart", O.StartMoving)
    O:SetScript("OnDragStop", O.StopMovingOrSizing)
    tinsert(UISpecialFrames, "MimeoOptions")
    T.Box(O, 10, C.window, C.border)
    -- Shrink to fit small screens.
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if sw > 0 and sh > 0 then O:SetScale(math.min(1, (sw - 40) / WIN_W, (sh - 40) / WIN_H)) end
    local ver = "v" .. M.version

    -- Sidebar
    local side = CreateFrame("Frame", nil, O)
    side:SetPoint("TOPLEFT", 1, -1)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(SIDE_W)
    T.Fill(side, C.sidebar)
    T.Line(side, "RIGHT", C.line)
    local brand = CreateFrame("Frame", nil, side)
    brand:SetPoint("TOPLEFT")
    brand:SetPoint("TOPRIGHT")
    brand:SetHeight(HEAD_H)
    brand:SetClipsChildren(true)
    T.Line(brand, "BOTTOM", C.line)
    W.Brand(brand, SIDE_W, HEAD_H, 26, 18, ver)
    local group = T.Text(side, "caps", 9.5, C.dim)
    group:SetPoint("TOPLEFT", 24, -(HEAD_H + 22))
    group:SetText("MIMEO")
    O.nav = {}
    for i, pg in ipairs(PAGES) do
        local b = CreateFrame("Button", nil, side)
        b:SetSize(SIDE_W - 24, 34)
        b:SetPoint("TOPLEFT", 12, -(HEAD_H + 40 + (i - 1) * 36))
        b.bg = T.Round(b, 6, C.accentSoft)
        b.hover = T.Round(b, 6, C.hover, "BACKGROUND", 2)
        b.hover:SetShown(false)
        b.icon = T.Icon(b, pg.icon, 16, C.dim)
        b.icon:SetPoint("LEFT", 12, 0)
        b.text = T.Text(b, "semibold", 13, C.quiet)
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 12, 0)
        b.text:SetText(pg.name)
        if pg.key == "chars" then
            b.count = T.Text(b, "mono", 10.5, C.dim)
            b.count:SetPoint("RIGHT", -12, 0)
            b.count:SetJustifyH("RIGHT")
        end
        b.key = pg.key
        b:SetScript("OnClick", function() O:Open(pg.key) end)
        b:SetScript("OnEnter", function(self) if O.page ~= self.key then self.hover:SetShown(true) end end)
        b:SetScript("OnLeave", function(self) self.hover:SetShown(false) end)
        O.nav[i] = b
    end
    local sfoot = CreateFrame("Frame", nil, side)
    sfoot:SetPoint("BOTTOMLEFT")
    sfoot:SetPoint("BOTTOMRIGHT")
    sfoot:SetHeight(FOOT_H)
    T.Line(sfoot, "TOP", C.line)
    local v = T.Text(sfoot, "mono", 11, C.dim)
    v:SetPoint("LEFT", 18, 0)
    v:SetText(ver)
    local slash = T.Text(sfoot, "mono", 11, C.dim)
    slash:SetPoint("RIGHT", -18, 0)
    slash:SetText("/mimeo")

    -- Header: ruled paper with a double violet margin
    local head = CreateFrame("Frame", nil, O)
    head:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, 0)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(HEAD_H)
    head:SetClipsChildren(true)
    T.Fill(head, C.header)
    T.Line(head, "BOTTOM", C.line)
    for _, x in ipairs({ 14, 16 }) do
        local t = head:CreateTexture(nil, "BORDER")
        t:SetColorTexture(T.RGBA(C.accent, 0.30))
        t:SetWidth(T.Px(head))
        t:SetPoint("TOPLEFT", x, 0)
        t:SetPoint("BOTTOMLEFT", x, 0)
    end
    for _, y in ipairs({ 21, 43, 65, 87 }) do
        local t = head:CreateTexture(nil, "BORDER")
        t:SetColorTexture(1, 1, 1, 0.035)
        t:SetHeight(T.Px(head))
        t:SetPoint("TOPLEFT", 30, -y)
        t:SetPoint("TOPRIGHT", 0, -y)
    end
    O.eyebrow = T.Text(head, "mono", 10.5, C.dim)
    O.eyebrow:SetPoint("TOPLEFT", 34, -18)
    O.title = T.Text(head, "heavy", 22, C.text)
    O.title:SetPoint("TOPLEFT", O.eyebrow, "BOTTOMLEFT", 0, -6)
    O.subtitle = T.Text(head, "medium", 12.5, C.quiet)
    O.subtitle:SetPoint("TOPLEFT", O.title, "BOTTOMLEFT", 0, -5)
    local close = CreateFrame("Button", nil, head)
    close:SetSize(26, 26)
    close:SetPoint("TOPRIGHT", -12, -10)
    close.icon = T.Icon(close, "Close", 16, C.quiet)
    close.icon:SetPoint("CENTER")
    close:SetScript("OnClick", function() O:Hide() end)
    close:SetScript("OnEnter", function(self) self.icon:SetVertexColor(T.RGBA(C.accent)) end)
    close:SetScript("OnLeave", function(self) self.icon:SetVertexColor(T.RGBA(C.quiet)) end)

    -- Footer
    local foot = CreateFrame("Frame", nil, O)
    foot:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 0, 0)
    foot:SetPoint("BOTTOMRIGHT", -1, 1)
    foot:SetHeight(FOOT_H)
    T.Fill(foot, C.header)
    T.Line(foot, "TOP", C.line)
    O.hint = T.Text(foot, "medium", 12, C.dim)
    O.hint:SetPoint("LEFT", 28, 0)

    -- Pages
    O.pages = {}
    for _, pg in ipairs(PAGES) do
        local f = CreateFrame("Frame", nil, O)
        f:SetPoint("TOPLEFT", head, "BOTTOMLEFT")
        f:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT")
        f:SetClipsChildren(true)
        f:Hide()
        f:SetSize(BODY_W, WIN_H - HEAD_H - FOOT_H - 2)
        BUILDERS[pg.key].Build(f)
        O.pages[pg.key] = f
    end

    function O:Rebuild()
        if not self:IsShown() then return end
        local key = self.page
        local idx
        for i, pg in ipairs(PAGES) do
            local on = pg.key == key
            if on then idx = i end
            local b = self.nav[i]
            b.bg:SetShown(on)
            b.text:SetTextColor(T.RGBA(on and C.text or C.quiet))
            b.icon:SetVertexColor(T.RGBA(on and C.accent or C.dim))
            if b.count then b.count:SetText(tostring(#M.Sources())) end
            self.pages[pg.key]:SetShown(on)
        end
        local h = HEADS[key]
        self.eyebrow:SetText(("%s%02d|r · Copy"):format(T.Code(C.accent), idx))
        self.title:SetText(h[1])
        self.subtitle:SetText(h[2])
        self.hint:SetText(key == "about" and "Mimeo · MIT" or RELOADS)
        BUILDERS[key].Refresh(self.pages[key])
    end

    function O:Open(key)
        W.CloseMenu()
        self.page = BUILDERS[key] and key or "chars"
        self:Rebuild()
    end

    O:SetScript("OnShow", function(self) self:Rebuild() end)
    O:SetScript("OnHide", function() W.CloseMenu() end)
    O:Hide()
    M.optionsWindow = O
end

function M.OpenOptions(page)
    if not O then Build() end
    O.page = page and BUILDERS[page] and page or O.page or "chars"
    O:Show()
    O:Raise()
    O:Rebuild()
end

--------------------------------------------------------------------------------
-- An entry under Options > AddOns that opens the real window (called on PLAYER_LOGIN).
--------------------------------------------------------------------------------
function M.AddSettingsEntry()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local panel = CreateFrame("Frame")
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Mimeo")
    local note = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    note:SetText("Mimeo has its own window. /mimeo opens it too.")
    local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    button:SetSize(200, 26)
    button:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -14)
    button:SetText("Open Mimeo")
    button:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        M.OpenOptions()
    end)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "Mimeo")
    Settings.RegisterAddOnCategory(category)
end
