-- Mimeo's small widget kit, Ledger style (same family as Scrubline's and Tallymark's). Violet only marks focus and
-- the picked option.
--   W.Button(parent, text, o)          o: width, height, style ("default" | "ghost"), onClick, tip
--   W.Dropdown(parent, o)              o: width, list() -> keys, get() -> key, set(key), placeholder, empty
--   W.TextArea(parent, o)              multiline mono edit box that scrolls; o: placeholder, onChange(text)
--   W.Scroll(parent)                   scroll frame; .content is the child to fill, :SetContentHeight(h)
--   W.Brand(frame, w, h, logoX, size, ver) ruled-paper brand block: double margin, hairlines, ghost logo, logo, word
local _, M = ...
local T = M.Theme
local C = T.C

local W = {}
M.W = W

function W.Tip(owner, text, anchor)
    if not text then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_TOP")
    GameTooltip:SetText(text, 1, 1, 1, 1, true)
    GameTooltip:Show()
end

local function HideTip() GameTooltip:Hide() end

--------------------------------------------------------------------------------
-- Buttons
--------------------------------------------------------------------------------
function W.Button(parent, text, o)
    o = o or {}
    local ghost = o.style == "ghost"
    local rest = ghost and C.quiet or C.text
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(o.height or 30)
    b.label = T.Text(b, ghost and "semibold" or "bold", 12.5, rest)
    b.label:SetText(text or "")
    b.label:SetPoint("CENTER")
    -- Manrope measures ~0 wide until it has loaded: measure again on show and a frame later.
    local function Fit()
        if not o.width then b:SetWidth(math.max(math.ceil(b.label:GetStringWidth() + 26), o.minWidth or 0)) end
    end
    if o.width then b:SetWidth(o.width) end
    Fit()
    b:HookScript("OnShow", function() Fit(); C_Timer.After(0, Fit) end)
    local box, wash
    if ghost then
        box = T.Box(b, 6, C.window, C.border)
        wash = T.Round(b, 5, C.hover, "BORDER")
        wash:SetShown(false)
    else
        box = T.Box(b, 6, C.control, C.border)
    end
    function b:SetText(t) self.label:SetText(t or ""); Fit() end
    b:SetScript("OnEnter", function(self)
        if wash then wash:SetShown(true) else box:SetFill(C.controlHover) end
        box:SetBorder(C.borderHover)
        self.label:SetTextColor(T.RGBA(C.text))
        W.Tip(self, o.tip)
    end)
    b:SetScript("OnLeave", function(self)
        if wash then wash:SetShown(false) else box:SetFill(C.control) end
        box:SetBorder(C.border)
        self.label:SetTextColor(T.RGBA(rest))
        HideTip()
    end)
    b:SetScript("OnClick", function(self, button) if o.onClick then o.onClick(self, button) end end)
    return b
end

--------------------------------------------------------------------------------
-- Dropdown (Tallymark's, cut down): a field with the current value and a chevron; the menu opens under it over a
-- full-screen catcher that closes it on any click outside.
--------------------------------------------------------------------------------
local menu, catcher
local MENU_ROW = 28

local function CloseMenu()
    if menu then
        menu:Hide()
        if menu.owner then menu.owner:Unfocus() end
        menu.owner = nil
    end
    if catcher then catcher:Hide() end
end
W.CloseMenu = CloseMenu

local function OpenMenu(anchor, keys, cur, onPick)
    if not menu then
        catcher = CreateFrame("Button", nil, UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("FULLSCREEN_DIALOG")
        catcher:SetScript("OnClick", CloseMenu)
        menu = CreateFrame("Frame", nil, catcher)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetFrameLevel(catcher:GetFrameLevel() + 5)
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        T.Box(menu, 6, C.field, C.borderMenu)
        menu.items = {}
        W.menu = menu -- the offline test clicks its items
    end
    for i, key in ipairs(keys) do
        local it = menu.items[i]
        if not it then
            it = CreateFrame("Button", nil, menu)
            it:SetHeight(MENU_ROW)
            it.hl = T.Round(it, 4, C.controlHover)
            it.hl:SetShown(false)
            it.text = T.Text(it, "semibold", 12.5, C.text)
            it.text:SetPoint("LEFT", 10, 0)
            it.text:SetPoint("RIGHT", -28, 0)
            it.check = T.Icon(it, "Check", 14, C.accent)
            it.check:SetPoint("RIGHT", -8, 0)
            it:SetScript("OnEnter", function(self) self.hl:SetShown(true) end)
            it:SetScript("OnLeave", function(self) self.hl:SetShown(false) end)
            menu.items[i] = it
        end
        it:ClearAllPoints()
        it:SetPoint("TOPLEFT", 4, -4 - (i - 1) * MENU_ROW)
        it:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * MENU_ROW)
        it.text:SetText(key)
        local on = key == cur
        it.text:SetTextColor(T.RGBA(on and C.accent or C.text))
        it.check:SetShown(on)
        it:SetScript("OnClick", function()
            CloseMenu()
            onPick(key)
        end)
        it:Show()
    end
    for i = #keys + 1, #menu.items do menu.items[i]:Hide() end
    -- At least as wide as the field, wider if a name needs it; grows leftward, away from the window edge.
    local width = anchor:GetWidth()
    for i = 1, #keys do
        local fs = menu.items[i].text
        local tw = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
        width = math.max(width, math.ceil(tw + 10 + 28 + 8))
    end
    menu:SetSize(width, #keys * MENU_ROW + 8)
    menu:ClearAllPoints()
    menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
    menu:SetScale(anchor:GetEffectiveScale() / UIParent:GetEffectiveScale())
    menu.owner = anchor
    catcher:Show()
    menu:Show()
end

function W.Dropdown(parent, o)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(o.width or 230, 30)
    local box = T.Box(b, 5, C.control, C.border)
    b.text = T.Text(b, "semibold", 12.5, C.text)
    b.text:SetPoint("LEFT", 12, 0)
    b.text:SetPoint("RIGHT", -30, 0)
    local chev = T.Icon(b, "ChevronDown", 14, C.dim)
    chev:SetPoint("RIGHT", -10, 0)
    local open = false
    function b:Unfocus()
        open = false
        box:SetBorder(self:IsMouseOver() and C.borderHover or C.border)
    end
    function b:Refresh()
        local cur, any = o.get(), #o.list() > 0
        if cur then
            self.text:SetText(cur)
            self.text:SetTextColor(T.RGBA(C.text))
        else
            self.text:SetText(any and (o.placeholder or "") or (o.empty or ""))
            self.text:SetTextColor(T.RGBA(C.dim))
        end
    end
    b:SetScript("OnEnter", function() if not open then box:SetBorder(C.borderHover) end end)
    b:SetScript("OnLeave", function() if not open then box:SetBorder(C.border) end end)
    b:SetScript("OnClick", function(self)
        local keys = o.list()
        if #keys == 0 then return end
        OpenMenu(self, keys, o.get(), function(key)
            o.set(key)
            self:Refresh()
        end)
        open = true
        box:SetBorder({ C.accent[1], C.accent[2], C.accent[3], 0.9 })
    end)
    b:HookScript("OnHide", function() if open then CloseMenu() end end)
    b:Refresh()
    return b
end

--------------------------------------------------------------------------------
-- Text area: a multiline edit box in a scroll frame inside an inset field. Mimeo strings are one long word, so the
-- box wraps them at the field's width and scrolls to keep the cursor in view.
--------------------------------------------------------------------------------
function W.TextArea(parent, o)
    o = o or {}
    local f = CreateFrame("Button", nil, parent) -- a click anywhere in the field focuses the box
    local frame = T.Box(f, 6, C.inset, C.border)
    local sf = CreateFrame("ScrollFrame", nil, f)
    sf:SetPoint("TOPLEFT", 12, -10)
    sf:SetPoint("BOTTOMRIGHT", -14, 10)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(0)
    eb:SetFont(T.UI.mono, 11.5, "")
    eb:SetTextColor(T.RGBA(C.text))
    eb:SetShadowOffset(0, 0)
    eb:SetSpacing(3)
    eb:SetWidth(1)
    eb:SetHeight(1)
    sf:SetScrollChild(eb)
    f.edit = eb
    local ph = T.Text(f, "medium", 12.5, C.dim)
    ph:SetPoint("TOPLEFT", 12, -11)
    ph:SetText(o.placeholder or "")

    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPRIGHT", -4, -6)
    bar:SetPoint("BOTTOMRIGHT", -4, 6)
    bar:SetWidth(4)
    local thumb = CreateFrame("Frame", nil, bar)
    thumb:SetWidth(4)
    local shape = T.Round(thumb, 2, C.track, "OVERLAY")
    local function Thumb()
        local view, h = sf:GetHeight(), eb:GetHeight()
        local range = math.max(0, h - view)
        local show = range > 0 and view > 0
        shape:SetShown(show)
        thumb:SetShown(show)
        if not show then return end
        if sf:GetVerticalScroll() > range then sf:SetVerticalScroll(range) end
        local th = math.max(20, view * view / h)
        thumb:SetHeight(th)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", bar, "TOP", 0, -(bar:GetHeight() - th) * (sf:GetVerticalScroll() / range))
    end
    local function Scroll(to)
        local range = math.max(0, eb:GetHeight() - sf:GetHeight())
        sf:SetVerticalScroll(math.min(range, math.max(0, to)))
        Thumb()
    end
    sf:SetScript("OnSizeChanged", function(_, w) eb:SetWidth(math.max(w or 1, 1)); Thumb() end)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(_, delta) Scroll(sf:GetVerticalScroll() - delta * 45) end)
    -- Keep the cursor in view while typing or moving through the text.
    eb:SetScript("OnCursorChanged", function(_, _, y, _, h)
        local top, view, cur = -y, sf:GetHeight(), sf:GetVerticalScroll()
        if top < cur then Scroll(top) elseif top + h > cur + view then Scroll(top + h - view) end
    end)
    eb:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        ph:SetShown(text == "")
        Thumb()
        if o.onChange then o.onChange(text) end
    end)
    eb:SetScript("OnEditFocusGained", function() frame:SetBorder({ C.accent[1], C.accent[2], C.accent[3], 0.8 }) end)
    eb:SetScript("OnEditFocusLost", function(self) frame:SetBorder(C.border); self:HighlightText(0, 0) end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f:SetScript("OnClick", function() eb:SetFocus() end)

    function f:GetText() return eb:GetText() or "" end
    -- Fills the box and selects it all, ready to copy; nil empties it.
    function f:SetText(text, select)
        eb:SetText(text or "")
        Scroll(0)
        if select then
            eb:SetFocus()
            eb:HighlightText()
        end
    end
    return f
end

--------------------------------------------------------------------------------
-- Scroll area with a thin thumb. The wheel moves 120 pixels a notch.
--------------------------------------------------------------------------------
function W.Scroll(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(1, 1)
    sf:SetScrollChild(content)
    sf.content = content
    local bar = CreateFrame("Frame", nil, sf)
    bar:SetPoint("TOPRIGHT", -3, -3)
    bar:SetPoint("BOTTOMRIGHT", -3, 3)
    bar:SetWidth(4)
    local thumbFrame = CreateFrame("Frame", nil, bar)
    thumbFrame:SetWidth(4)
    local shape = T.Round(thumbFrame, 2, C.track, "OVERLAY")
    sf.contentHeight = 0
    local function Layout()
        local h, view = sf.contentHeight, sf:GetHeight()
        content:SetWidth(sf:GetWidth())
        local range = math.max(0, h - view)
        if sf:GetVerticalScroll() > range then sf:SetVerticalScroll(range) end
        local show = range > 0 and view > 0
        shape:SetShown(show)
        thumbFrame:SetShown(show)
        if show then
            local th = math.max(24, view * view / h)
            local pos = (view - 6 - th) * (sf:GetVerticalScroll() / range)
            thumbFrame:SetHeight(th)
            thumbFrame:ClearAllPoints()
            thumbFrame:SetPoint("TOP", bar, "TOP", 0, -pos)
        end
    end
    function sf:SetContentHeight(h)
        self.contentHeight = h
        content:SetHeight(math.max(h, 1))
        Layout()
    end
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local range = math.max(0, self.contentHeight - self:GetHeight())
        self:SetVerticalScroll(math.min(range, math.max(0, self:GetVerticalScroll() - delta * 120)))
        Layout()
    end)
    sf:SetScript("OnSizeChanged", Layout)
    return sf
end

--------------------------------------------------------------------------------
-- Brand block: double violet margin, hairlines from 30% across, the ghost logo in the corner, logo + word.
--------------------------------------------------------------------------------
function W.Brand(frame, width, h, logoX, wordSize, version)
    for _, x in ipairs({ 12, 14 }) do
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetColorTexture(T.RGBA(C.accent, 0.30))
        t:SetWidth(T.Px(frame))
        t:SetPoint("TOPLEFT", x, 0)
        t:SetPoint("BOTTOMLEFT", x, 0)
    end
    for _, y in ipairs({ 20, 41, 62, 83 }) do
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetHeight(T.Px(frame))
        t:SetColorTexture(1, 1, 1, 1)
        t:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.035))
        t:SetPoint("TOPLEFT", frame, "TOPLEFT", width * 0.3, -y)
        t:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -y)
    end
    local ghost = frame:CreateTexture(nil, "BORDER")
    ghost:SetTexture(T.LOGO_BIG, nil, nil, "TRILINEAR")
    ghost:SetSize(h * 1.1, h * 1.1)
    ghost:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 18, 14)
    ghost:SetVertexColor(T.RGBA(C.accent, 0.07))
    local logo = frame:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(T.LOGO, nil, nil, "TRILINEAR")
    logo:SetSize(26, 26)
    logo:SetPoint("LEFT", frame, "LEFT", logoX, 0)
    logo:SetVertexColor(T.RGBA(C.accent))
    local word = T.Text(frame, "heavy", wordSize or 18, C.text)
    word:SetPoint("LEFT", logo, "RIGHT", 10, 0)
    word:SetText("Mimeo")
    local ver = T.Text(frame, "mono", 10, C.dim)
    ver:SetPoint("BOTTOMLEFT", word, "BOTTOMRIGHT", 8, 2)
    ver:SetText(version or "")
    return logo, word
end
