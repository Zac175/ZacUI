-- ============================================================================
-- ZacUF - UI.lua
-- A small, self-contained widget toolkit that mirrors the Readycheck look
-- (dark flat panels, 1px black borders, gold accents, green "active" state,
-- outlined fonts) without depending on any Readycheck media. Flat fills use
-- the always-present "Interface\Buttons\WHITE8X8" texture.
-- ============================================================================
local ADDON, ns = ...

ns.UI = {}
local UI = ns.UI

local WHITE = "Interface\\Buttons\\WHITE8X8"

-- Palette (matches Readycheck defaults)
local C = {
    window     = { 0.06, 0.06, 0.06, 0.97 },
    panel      = { 0.12, 0.12, 0.12, 0.98 },
    card       = { 0.08, 0.08, 0.08, 1 },
    header     = { 0.12, 0.12, 0.12, 1 },
    border     = { 0, 0, 0, 1 },
    accent     = { 0.85, 0.65, 0.25, 1 },
    headerText = { 1, 0.82, 0, 1 },
    btn        = { 0.15, 0.15, 0.15, 1 },
    btnHover   = { 0.22, 0.22, 0.22, 1 },
    btnPress   = { 0.10, 0.10, 0.10, 1 },
    active     = { 0.12, 0.16, 0.12, 1 },
    activeHover= { 0.15, 0.20, 0.15, 1 },
    checkBg    = { 0.10, 0.10, 0.10, 1 },
    checkMark  = { 0.40, 0.70, 0.40, 1 },
    txt        = { 0.85, 0.85, 0.85, 1 },
    txtDim     = { 0.55, 0.55, 0.55, 1 },
    txtSel     = { 1, 0.82, 0, 1 },
    closeX     = { 1, 1, 1, 1 },
    closeHover = { 1, 0.30, 0.30, 1 },
    whiteHint  = { 1, 1, 1, 0.05 },
}
UI.C = C

-- (2026-11-10, Zac: "audit the both addons ... random inconsistant things")
-- THIS TOOLKIT'S WINDOW CHROME FOLLOWS ZACUI'S PALETTE. The table above was
-- a copy of the old near-black one, so the one window built from it (the
-- unit frame positions dialog) stayed dark after every other window
-- lightened. The chrome keys are read from ZacUI's palette each time they
-- are used; the copy above is what they fall back to without ZacUI. The
-- frames on screen (panel, header, border, the text) keep their own.
do
    local LIVE = { window = { "ui", "windowBg" }, card = { "ui", "cardBg" }, btn = { "button", "bg" },
        btnHover = { "button", "hover" }, btnPress = { "button", "pressed" }, active = { "button", "active" },
        activeHover = { "button", "activeHover" }, checkBg = { "checkbox", "bg" } }
    local static = {}
    for k in pairs(LIVE) do static[k] = C[k] C[k] = nil end
    setmetatable(C, { __index = function(_, k)
        local pair = LIVE[k]
        if not pair then return nil end
        local Z = ns.ZUI or _G.ZacUI
        local c = Z and Z.GetColor and Z.GetColor(pair[1], pair[2])
        if type(c) == "table" and c.r then return { c.r, c.g, c.b, static[k][4] or c.a or 1 } end
        return static[k]
    end })
end

local function unpackc(t) return t[1], t[2], t[3], t[4] or 1 end

-- Current UI font (respects config)
local function uiFont()
    return ns.Media:Font(ns.db and ns.db.media.font or "Friz Quadrata TT")
end

-- the frames' font on a text or edit box of this window, kept up when it
-- changes (ZacUI's font, handed over from Fonts & Textures, unless picked)
local function UIFont(obj, size, flags)
    obj:SetFont(uiFont(), size, flags)
    local Z = ns.ZUI or _G.ZacUI
    if Z and Z.TrackHouseFont then
        Z.TrackHouseFont(obj, function(s) pcall(s.SetFont, s, uiFont(), size, flags) end)
    end
end

-- FontString with the configured font + outline
function UI:FS(parent, size, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    -- a face whose file will not load returns false and leaves the string
    -- with no font (its next SetText errors): the game's font then
    local ok, set = pcall(fs.SetFont, fs, uiFont(), size or 12, "OUTLINE")
    if not (ok and set) then fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size or 12, "OUTLINE") end
    fs:SetTextColor(unpackc(C.txt))
    -- the frames' font (ZacUI's unless picked here), kept up when it changes
    local Z = ns.ZUI or _G.ZacUI
    if Z and Z.TrackHouseFont then
        Z.TrackHouseFont(fs, function(s) pcall(s.SetFont, s, uiFont(), size or 12, "OUTLINE") end)
    end
    return fs
end

-- Apply a flat WHITE8X8 backdrop with 1px black border to a frame.
function UI:Backdrop(frame, bg, border)
    frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    frame:SetBackdropColor(unpackc(bg or C.panel))
    frame:SetBackdropBorderColor(unpackc(border or C.border))
end

-- A WORLD frame's backdrop (a unit frame, a group button, a preview
-- sample, a portrait): the flat box above, or under ZacUI's Classic look
-- (Core_Look, part "unitframes") the game's own tooltip border round the
-- frame's fill, untinted - the border colour setting is the ZacUI look's.
-- This toolkit's windows (UI:Button, the Options window) keep UI:Backdrop:
-- settings chrome never changes look. Resolved here, once per restyle.
local function FrameLook()
    local Z = ns.ZUI or _G.ZacUI
    local L = Z and Z.Look
    return L and L.For("unitframes") or nil
end
-- the Classic edge off a frame (it is a child of the frame, UI:FrameBackdrop
-- below): hidden, and border tints go to the frame's own backdrop again
local function EdgeOff(frame)
    frame._zuiEdge = nil
    if frame._zuiEdgeFrame then frame._zuiEdgeFrame:Hide() end
end
-- NO BOX AT ALL: a frame drawn in the game's own art (Kit.lua) has neither
-- ZacUI's fill nor its border, under any look. Both go here, the one place
-- that knows what the box is made of - the kit used to clear the frame's
-- own backdrop itself, which since 2026-12-16 is only the fill: the edge
-- stayed, a rectangle round the art (2026-12-26, Zac: "what are these giant
-- black borders around my classic frame styles?"). A later border tint
-- (dispel, move mode) then has nothing to colour. The next
-- UI:FrameBackdrop - every restyle lays it first - puts the box back.
function UI:FrameBoxOff(frame)
    EdgeOff(frame)
    if frame.SetBackdrop then pcall(frame.SetBackdrop, frame, nil) end
end
function UI:FrameBackdrop(frame, bg, border)
    local look = FrameLook()
    local edge = look and look.border and look.border.style == "edge" and look.border or nil
    if not edge then
        EdgeOff(frame)
        -- HD polish (2026-11-07): under ZacUI's look the edge is exactly one
        -- physical pixel (Core_Pixel), measured on every restyle; one unit
        -- wherever ns.Pixel is off, exactly as before
        local Z = ns.ZUI or _G.ZacUI
        local one = Z and Z.Pixel and Z.Pixel.One(frame) or 1
        if one ~= 1 then
            frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = one })
            frame:SetBackdropColor(unpackc(bg or C.panel))
            frame:SetBackdropBorderColor(unpackc(border or C.border))
            return
        end
        return self:Backdrop(frame, bg, border)
    end
    local h = frame.GetHeight and frame:GetHeight() or 0
    local w = frame.GetWidth and frame:GetWidth() or 0
    local size = edge.edgeSize or 16
    local m = math.min(h > 0 and h or 9999, w > 0 and w or 9999)
    if m < 9999 and m < size * 2 then size = math.max(4, math.floor(m / 2)) end
    -- THE EDGE ON THE FRAME'S EDGE (2026-12-16, Zac on the Classic look:
    -- "some of the borders are still not fully on the edge of things").
    -- The edge used to be the frame's own backdrop: drawn under the health
    -- and power bars (children, a level up), its line - the art's inset in
    -- from the edge file's outer side - ran under the bars, so the frame
    -- showed a dark rim and no border. Now the frame keeps only its fill,
    -- and the edge is a child above the bars and under the texts (health
    -- +1, power +2, texts +5), grown out by the art's inset so its line lies
    -- on the frame's very edge - the measure every Classic border uses
    -- (Core_Look.AddEdge's wrap). Recolours (dispel, target, move mode) go
    -- to it through the frame's own SetBackdropBorderColor.
    frame:SetBackdrop({ bgFile = WHITE })
    frame:SetBackdropColor(unpackc(bg or C.panel))
    local e = frame._zuiEdgeFrame
    if not e then
        e = CreateFrame("Frame", nil, frame, "BackdropTemplate")
        if e.EnableMouse then e:EnableMouse(false) end
        frame._zuiEdgeFrame = e
        local raw = frame.SetBackdropBorderColor
        frame.SetBackdropBorderColor = function(self, r, g, b, a)
            local ef = self._zuiEdge and self._zuiEdgeFrame
            if ef then return ef:SetBackdropBorderColor(r, g, b, a) end
            if raw then return raw(self, r, g, b, a) end
        end
    end
    e:SetFrameLevel((frame.GetFrameLevel and frame:GetFrameLevel() or 0) + 3)
    local o = (edge.inset or 4) * size / (edge.edgeSize or 16)
    e:ClearAllPoints()
    e:SetPoint("TOPLEFT", frame, "TOPLEFT", -o, o)
    e:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", o, -o)
    e:SetBackdrop({ edgeFile = edge.file, edgeSize = size })
    e:Show()
    frame._zuiEdge = true
    frame:SetBackdropBorderColor(1, 1, 1, 1)
end
-- the colour a frame's border goes back to after a highlight (dispel,
-- move mode): its setting, or the art's own white on a Classic edge
function UI:FrameBorderColor(frame, border)
    if frame._zuiEdge then return 1, 1, 1, 1 end
    return unpackc(border or C.border)
end

-- ----------------------------------------------------------------------------
-- Button
-- ----------------------------------------------------------------------------
function UI:Button(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w or 100, h or 22)
    self:Backdrop(b, C.btn, C.border)

    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(unpackc(C.whiteHint))
    hl:SetBlendMode("ADD")

    b.text = self:FS(b, 12)
    b.text:SetPoint("CENTER")
    b.text:SetText(text)

    b._active = false
    function b:SetActive(on)
        self._active = on and true or false
        self:SetBackdropColor(unpackc(self._active and C.active or C.btn))
    end

    b:SetScript("OnEnter", function(s) s:SetBackdropColor(unpackc(s._active and C.activeHover or C.btnHover)) end)
    b:SetScript("OnLeave", function(s) s:SetBackdropColor(unpackc(s._active and C.active or C.btn)) end)
    b:SetScript("OnMouseDown", function(s) s:SetBackdropColor(unpackc(C.btnPress)) end)
    b:SetScript("OnMouseUp", function(s) s:SetBackdropColor(unpackc(s._active and C.activeHover or C.btnHover)) end)
    if onClick then b:SetScript("OnClick", onClick) end
    -- (2026-11-10) ZacUI's one button look, when its framework is up: the
    -- raised plate, the accent edge and label while active
    local Z = ns.ZUI or _G.ZacUI
    if Z and Z.UI and Z.UI.PlateLook then
        b:SetBackdropColor(0, 0, 0, 0)
        b:SetBackdropBorderColor(0, 0, 0, 0)
        hl:SetAlpha(0)
        for _, ev in ipairs({ "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp" }) do b:SetScript(ev, nil) end
        function b:SetActive(on)
            self._active = on and true or false
            self._zActive = self._active or nil
            self:_zPaint()
        end
        Z.UI.PlateLook(b, b.text)
    end
    return b
end

-- ----------------------------------------------------------------------------
-- Close (X) button
-- ----------------------------------------------------------------------------
function UI:CloseButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 18)
    -- ZacUI's own close icon (2026-11-07; it was an "x" in the font)
    b.x = b:CreateTexture(nil, "ARTWORK")
    b.x:SetSize(18, 18)
    b.x:SetPoint("CENTER")
    b.x:SetTexture("Interface\\AddOns\\ZacUI\\Media\\Icons\\close128", "CLAMP", "CLAMP", "TRILINEAR")
    b.x:SetVertexColor(unpackc(C.closeX))
    b:SetScript("OnEnter", function(s) s.x:SetVertexColor(unpackc(C.closeHover)) end)
    b:SetScript("OnLeave", function(s) s.x:SetVertexColor(unpackc(C.closeX)) end)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

-- ----------------------------------------------------------------------------
-- Checkbox
-- ----------------------------------------------------------------------------
function UI:Checkbox(parent, label, checked, onToggle)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(20, 20)

    local box = CreateFrame("Button", nil, f)
    box:SetSize(18, 18)
    box:SetPoint("LEFT")

    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpackc(C.checkBg))

    -- 1px border drawn as four lines so the corners always meet. A 1px
    -- SetBackdrop edge leaves tiny corner gaps that read as a cut-off border.
    local eT = box:CreateTexture(nil, "BORDER"); eT:SetPoint("TOPLEFT"); eT:SetPoint("TOPRIGHT"); eT:SetHeight(1) if ZacUI and ZacUI.Pixel then ZacUI.Pixel.Edge(eT, "TOP") end
    local eB = box:CreateTexture(nil, "BORDER"); eB:SetPoint("BOTTOMLEFT"); eB:SetPoint("BOTTOMRIGHT"); eB:SetHeight(1) if ZacUI and ZacUI.Pixel then ZacUI.Pixel.Edge(eB, "TOP") end
    local eL = box:CreateTexture(nil, "BORDER"); eL:SetPoint("TOPLEFT"); eL:SetPoint("BOTTOMLEFT"); eL:SetWidth(1) if ZacUI and ZacUI.Pixel then ZacUI.Pixel.Edge(eL, "LEFT") end
    local eR = box:CreateTexture(nil, "BORDER"); eR:SetPoint("TOPRIGHT"); eR:SetPoint("BOTTOMRIGHT"); eR:SetWidth(1) if ZacUI and ZacUI.Pixel then ZacUI.Pixel.Edge(eR, "LEFT") end
    local function setBorder(col)
        eT:SetColorTexture(unpackc(col)); eB:SetColorTexture(unpackc(col))
        eL:SetColorTexture(unpackc(col)); eR:SetColorTexture(unpackc(col))
    end
    setBorder(C.border)

    local mark = box:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", 3, -3)
    mark:SetPoint("BOTTOMRIGHT", -3, 3)
    mark:SetTexture("Interface\\AddOns\\Zacui_UnitFrames\\Media\\Checkmark")
    mark:SetVertexColor(unpackc(C.checkMark))
    mark:SetShown(checked and true or false)

    local txt = self:FS(f, 12)
    txt:SetPoint("LEFT", box, "RIGHT", 8, 0)
    txt:SetText(label)
    f:SetWidth(18 + 8 + txt:GetStringWidth() + 4)

    f._checked = checked and true or false
    function f:GetChecked() return self._checked end
    function f:SetChecked(v) self._checked = v and true or false; mark:SetShown(self._checked) end

    box:SetScript("OnEnter", function() setBorder(C.accent) end)
    box:SetScript("OnLeave", function() setBorder(C.border) end)
    box:SetScript("OnClick", function()
        f:SetChecked(not f._checked)
        if onToggle then onToggle(f._checked) end
    end)
    f.box = box
    return f
end

-- ----------------------------------------------------------------------------
-- Color swatch: a bordered square that opens the Blizzard color picker.
-- getColor() -> {r,g,b,a}; setColor(r,g,b,a) writes back. Handles both the
-- modern SetupColorPickerAndShow API and the legacy ColorPickerFrame fields.
-- ----------------------------------------------------------------------------
function UI:ColorSwatch(parent, label, getColor, setColor, hasAlpha)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(20, 20)

    local sw = CreateFrame("Button", nil, f, "BackdropTemplate")
    sw:SetSize(16, 16)
    sw:SetPoint("LEFT")
    self:Backdrop(sw, C.checkBg, C.border)

    local tex = sw:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 2, -2)
    tex:SetPoint("BOTTOMRIGHT", -2, 2)
    local function refresh()
        local c = getColor()
        tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    end
    refresh()

    local txt = self:FS(f, 11)
    txt:SetPoint("LEFT", sw, "RIGHT", 8, 0)
    txt:SetText(label)
    f:SetWidth(16 + 8 + txt:GetStringWidth() + 4)

    sw:SetScript("OnEnter", function() sw:SetBackdropBorderColor(unpackc(C.accent)) end)
    sw:SetScript("OnLeave", function() sw:SetBackdropBorderColor(unpackc(C.border)) end)
    sw:SetScript("OnClick", function()
        local c = getColor()
        local r, g, b, a = c[1], c[2], c[3], c[4] or 1

        local function commit()
            local nr, ng, nb = ColorPickerFrame:GetColorRGB()
            local na = a
            if hasAlpha then
                if ColorPickerFrame.GetColorAlpha then
                    na = ColorPickerFrame:GetColorAlpha()
                elseif OpacitySliderFrame then
                    na = 1 - OpacitySliderFrame:GetValue()
                end
            end
            setColor(nr, ng, nb, na)
            refresh()
            if ns.ApplySettings then ns.ApplySettings() end
        end
        local function cancel()
            setColor(r, g, b, a); refresh()
            if ns.ApplySettings then ns.ApplySettings() end
        end

        if ColorPickerFrame.SetupColorPickerAndShow then
            ColorPickerFrame:SetupColorPickerAndShow({
                r = r, g = g, b = b, opacity = a, hasOpacity = hasAlpha and true or false,
                swatchFunc = commit, opacityFunc = commit, cancelFunc = cancel,
            })
        else
            ColorPickerFrame.func        = commit
            ColorPickerFrame.opacityFunc = commit
            ColorPickerFrame.cancelFunc  = cancel
            ColorPickerFrame.hasOpacity  = hasAlpha and true or false
            ColorPickerFrame.opacity     = 1 - a
            ColorPickerFrame.previousValues = { r = r, g = g, b = b, opacity = a }
            ColorPickerFrame:SetColorRGB(r, g, b)
            ColorPickerFrame:Hide()
            ColorPickerFrame:Show()
        end
    end)

    f.swatch = sw
    f.Refresh = refresh
    return f
end

-- ----------------------------------------------------------------------------
-- Slider
-- ----------------------------------------------------------------------------
function UI:Slider(parent, label, min, max, value, step, w, onChange)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w or 180, 40)

    local title = self:FS(f, 11)
    title:SetPoint("TOPLEFT", 0, 0)
    title:SetText(label)

    -- editable value box (click to type an exact number)
    local val = CreateFrame("EditBox", nil, f)
    val:SetSize(44, 16)
    val:SetPoint("TOPRIGHT", 2, 2)
    val:SetAutoFocus(false)
    UIFont(val, 11, "OUTLINE")
    val:SetJustifyH("RIGHT")
    val:SetTextColor(unpackc(C.txtSel))

    local s = CreateFrame("Slider", nil, f, "BackdropTemplate")
    s:SetPoint("TOPLEFT", 0, -16)
    s:SetSize((w or 180), 14)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step or 1)
    s:SetObeyStepOnDrag(true)
    s:SetValue(value)
    self:Backdrop(s, C.checkBg, C.border)

    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(unpackc(C.accent))
    thumb:SetSize(8, 14)
    s:SetThumbTexture(thumb)

    local function norm(v) if step and step >= 1 then v = math.floor(v + 0.5) end return v end
    local typing = false
    local function refresh(v) if not typing then val:SetText(tostring(norm(v))) end end
    refresh(value)

    s:SetScript("OnValueChanged", function(_, v)
        refresh(norm(v))
        if not f._silent and onChange then onChange(norm(v)) end
    end)
    val:SetScript("OnEditFocusGained", function(self) typing = true; self:HighlightText() end)
    val:SetScript("OnEditFocusLost", function(self) typing = false; self:SetText(tostring(norm(s:GetValue()))) end)
    val:SetScript("OnEscapePressed", function(self) typing = false; self:SetText(tostring(norm(s:GetValue()))); self:ClearFocus() end)
    val:SetScript("OnEnterPressed", function(self)
        local v = tonumber(self:GetText())
        typing = false
        if v then s:SetValue(math.max(min, math.min(max, v))) end
        self:SetText(tostring(norm(s:GetValue())))
        self:ClearFocus()
    end)

    -- Re-seed the slider to a stored value WITHOUT firing onChange (used when one
    -- slider is reused to edit different keys). Out-of-range values clamp the
    -- thumb but the underlying stored value is left untouched.
    function f:SetValueSilent(v)
        self._silent = true
        s:SetValue(math.max(min, math.min(max, v or 0)))
        val:SetText(tostring(norm(v or 0)))
        self._silent = false
    end

    f.slider = s
    return f
end

-- Compact one-row slider: just a bar + a small editable value box, ~18px tall
-- (the caller supplies any label to its left). getf seeds it and Refresh re-reads
-- it; SetValueSilent re-seeds without firing setf. Used by the element mover so a
-- single row of X / Y (and castbar W / H) sliders stays tidy instead of bloating.
function UI:MiniSlider(parent, w, min, max, step, getf, setf)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w or 150, 18)

    local val = CreateFrame("EditBox", nil, f)
    val:SetSize(38, 16); val:SetPoint("RIGHT", 0, 0); val:SetAutoFocus(false)
    UIFont(val, 11, "OUTLINE"); val:SetJustifyH("RIGHT"); val:SetTextColor(unpackc(C.txtSel))

    local s = CreateFrame("Slider", nil, f, "BackdropTemplate")
    s:SetPoint("LEFT", 0, 0); s:SetPoint("RIGHT", val, "LEFT", -6, 0); s:SetHeight(12)
    s:SetOrientation("HORIZONTAL"); s:SetMinMaxValues(min, max)
    s:SetValueStep(step or 1); s:SetObeyStepOnDrag(true)
    self:Backdrop(s, C.checkBg, C.border)
    local thumb = s:CreateTexture(nil, "OVERLAY"); thumb:SetColorTexture(unpackc(C.accent)); thumb:SetSize(8, 12)
    s:SetThumbTexture(thumb)

    local function norm(v) if step and step >= 1 then v = math.floor(v + 0.5) end return v end
    local typing = false
    s:SetValue(getf() or 0); val:SetText(tostring(norm(getf() or 0)))

    s:SetScript("OnValueChanged", function(_, v)
        if not typing then val:SetText(tostring(norm(v))) end
        if not f._silent then setf(norm(v)) end
    end)
    val:SetScript("OnEditFocusGained", function(self) typing = true; self:HighlightText() end)
    val:SetScript("OnEditFocusLost", function(self) typing = false; self:SetText(tostring(norm(s:GetValue()))) end)
    val:SetScript("OnEscapePressed", function(self) typing = false; self:SetText(tostring(norm(s:GetValue()))); self:ClearFocus() end)
    val:SetScript("OnEnterPressed", function(self)
        local v = tonumber(self:GetText()); typing = false
        if v then s:SetValue(math.max(min, math.min(max, v))) end
        self:SetText(tostring(norm(s:GetValue()))); self:ClearFocus()
    end)

    function f:SetValueSilent(v)
        self._silent = true
        s:SetValue(math.max(min, math.min(max, v or 0)))
        val:SetText(tostring(norm(v or 0)))
        self._silent = false
    end
    function f:Refresh() self:SetValueSilent(getf() or 0) end
    f.slider = s
    return f
end
-- items: array of strings (values == labels). onSelect(value).
-- ----------------------------------------------------------------------------
local openDrop
function UI:Dropdown(parent, w, items, current, onSelect)
    w = w or 160
    local d = CreateFrame("Button", nil, parent, "BackdropTemplate")
    d:SetSize(w, 22)
    self:Backdrop(d, C.btn, C.border)

    d.text = self:FS(d, 12)
    d.text:SetPoint("LEFT", 6, 0)
    d.text:SetPoint("RIGHT", -18, 0)
    d.text:SetJustifyH("LEFT")
    d.text:SetText(current or "")

    local arrow = d:CreateTexture(nil, "ARTWORK")
    arrow:SetSize(10, 10)
    arrow:SetPoint("RIGHT", -6, 0)
    arrow:SetTexture("Interface\\AddOns\\Zacui_UnitFrames\\Media\\arrow")
    arrow:SetVertexColor(unpackc(C.accent))

    d.items = items or {}
    d.value = current

    -- list panel
    local list = CreateFrame("Frame", nil, d, "BackdropTemplate")
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -2)
    list:SetWidth(w)
    self:Backdrop(list, C.panel, C.border)
    list:EnableMouseWheel(true)
    list:Hide()

    local ROW, MAXVIS, SEARCH_H = 20, 10, 22
    local rows, offset = {}, 0
    d.filter = ""

    -- Search box, shown only for long lists that need scrolling
    local sc = CreateFrame("Frame", nil, list, "BackdropTemplate")
    sc:SetPoint("TOPLEFT", 3, -3); sc:SetPoint("TOPRIGHT", -3, -3); sc:SetHeight(18)
    UI:Backdrop(sc, C.checkBg, C.border)
    local sb = CreateFrame("EditBox", nil, sc)
    sb:SetPoint("TOPLEFT", 5, 0); sb:SetPoint("BOTTOMRIGHT", -5, 0)
    sb:SetAutoFocus(false)
    UIFont(sb, 12, "OUTLINE")
    sb:SetTextColor(unpackc(C.txt))
    sb:SetJustifyH("LEFT")
    local sbHint = UI:FS(sc, 11)
    sbHint:SetPoint("LEFT", 6, 0)
    sbHint:SetText("search...")
    sbHint:SetTextColor(unpackc(C.txtDim))

    local function source()
        if d.filter == "" then return d.items end
        local out, q = {}, d.filter:lower()
        for _, it in ipairs(d.items) do
            if tostring(it):lower():find(q, 1, true) then out[#out + 1] = it end
        end
        return out
    end
    local function hasSearch() return #d.items > MAXVIS end
    local function topPad() return hasSearch() and SEARCH_H or 0 end

    local function layout()
        local vis = math.min(#source(), MAXVIS)
        sc:SetShown(hasSearch())
        list:SetHeight(topPad() + vis * ROW + 6)
        for i = 1, vis do
            local r = rows[i]
            if not r then
                r = CreateFrame("Button", nil, list)
                r.hl = r:CreateTexture(nil, "BACKGROUND")
                r.hl:SetAllPoints()
                r.hl:SetColorTexture(unpackc(C.activeHover))
                r.hl:Hide()
                r.label = UI:FS(r, 12)
                r.label:SetPoint("LEFT", 5, 0)
                r.label:SetPoint("RIGHT", -5, 0)
                r.label:SetJustifyH("LEFT")
                r.label:SetWordWrap(false)
                r:SetScript("OnEnter", function(self) self.hl:Show() end)
                r:SetScript("OnLeave", function(self) self.hl:Hide() end)
                r:SetScript("OnClick", function(self)
                    d.value = self.value
                    d.text:SetText(self.value)
                    list:Hide(); openDrop = nil
                    if onSelect then onSelect(self.value) end
                end)
                rows[i] = r
            end
            r:SetSize(w - 6, ROW)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 3, -3 - topPad() - (i - 1) * ROW)
            r:Show()
        end
        for i = vis + 1, #rows do rows[i]:Hide() end
    end

    local function paint()
        local items = source()
        local n = #items
        local vis = math.min(n, MAXVIS)
        offset = math.max(0, math.min(offset, n - vis))
        for i = 1, vis do
            local item = items[i + offset]
            local r = rows[i]
            r.value = item
            r.label:SetText(item)
            if item == d.value then r.label:SetTextColor(unpackc(C.txtSel))
            else r.label:SetTextColor(unpackc(C.txt)) end
        end
    end

    sb:SetScript("OnTextChanged", function(self)
        d.filter = self:GetText() or ""
        sbHint:SetShown(d.filter == "")
        offset = 0; layout(); paint()
    end)
    sb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    sb:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)

    list:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta
        paint()
    end)

    local function toggle()
        if list:IsShown() then list:Hide(); openDrop = nil; return end
        if openDrop and openDrop ~= list then openDrop:Hide() end
        d.filter = ""; sb:SetText(""); sbHint:Show()
        offset = 0; layout(); paint()
        list:ClearAllPoints()
        local below = d:GetBottom()
        if below and below - list:GetHeight() < 40 then
            list:SetPoint("BOTTOMLEFT", d, "TOPLEFT", 0, 2)    -- not enough room below -> open upward
        else
            list:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -2)
        end
        list:Show(); openDrop = list
    end

    d:SetScript("OnClick", toggle)
    d:SetScript("OnEnter", function(s) s:SetBackdropBorderColor(unpackc(C.accent)) end)
    d:SetScript("OnLeave", function(s) s:SetBackdropBorderColor(unpackc(C.border)) end)

    function d:SetItems(t) self.items = t or {} end
    function d:SetValue(v) self.value = v; self.text:SetText(v or "") end
    function d:GetValue() return self.value end
    return d
end

-- ----------------------------------------------------------------------------
-- Tab bar.  tabs = array of strings.  onSelect(index, text).
-- ----------------------------------------------------------------------------
function UI:TabBar(parent, tabs, onSelect, fill)
    local bar = CreateFrame("Frame", nil, parent)
    bar.buttons = {}
    local GAP = 4
    local x = 0
    for i, label in ipairs(tabs) do
        local b = CreateFrame("Button", nil, bar, "BackdropTemplate")
        b.text = self:FS(b, 12)
        b.text:SetText(label)
        local tw = b.text:GetStringWidth() + 24
        b:SetSize(tw, 26)
        b:SetPoint("LEFT", x, 0)
        b.text:SetPoint("CENTER")
        self:Backdrop(b, C.btn, C.border)
        x = x + tw + GAP

        b._i = i
        function b:Select(on)
            self._sel = on
            self:SetBackdropColor(unpackc(on and C.active or C.btn))
            self.text:SetTextColor(unpackc(on and C.txtSel or C.txt))
        end
        b:SetScript("OnEnter", function(s) if not s._sel then s:SetBackdropColor(unpackc(C.btnHover)) end end)
        b:SetScript("OnLeave", function(s) if not s._sel then s:SetBackdropColor(unpackc(C.btn)) end end)
        b:SetScript("OnClick", function(s)
            for _, other in ipairs(bar.buttons) do other:Select(false) end
            s:Select(true)
            if onSelect then onSelect(s._i, label) end
        end)
        bar.buttons[i] = b
    end
    bar:SetSize(x, 26)
    function bar:SelectTab(i)
        local b = self.buttons[i]; if b then b:GetScript("OnClick")(b) end
    end

    -- Fill mode: the caller anchors the bar to BOTH sides of its parent and the
    -- tabs share the width equally, so the row spans the window at any size
    -- instead of stopping short on a wide one. Re-laid out on every size
    -- change (cheap: n SetWidth calls).
    if fill then
        local n = #bar.buttons
        local function relayout()
            local w = bar:GetWidth()
            if not w or w <= 0 or n == 0 then return end
            local bw = math.max(40, (w - GAP * (n - 1)) / n)
            local xx = 0
            for _, b in ipairs(bar.buttons) do
                b:SetWidth(bw)
                b:ClearAllPoints()
                b:SetPoint("LEFT", xx, 0)
                xx = xx + bw + GAP
            end
        end
        bar:SetScript("OnSizeChanged", relayout)
        bar.Relayout = relayout
    end
    return bar
end

-- ----------------------------------------------------------------------------
-- Resize grip: ZacUI's solid corner in the bottom-right corner - the same
-- handle every ZacUI window has, drawn, coloured and eased by ZacUI's own
-- UI.GripArt (the triangle turns the accent and grows under the mouse and
-- while it is pulled; a corner nobody discovers is a window nobody
-- resizes). It was six dots until 2026-11-11. opts: minW/minH/maxW/maxH,
-- onResizeStopped(frame) - fired AFTER the drag, never per-frame (relaying
-- out a page that often is a freeze).
-- ----------------------------------------------------------------------------
function UI:AttachResizeGrip(frame, opts)
    opts = opts or {}
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(opts.minW or 200, opts.minH or 120, opts.maxW or 1400, opts.maxH or 1000)
    elseif frame.SetMinResize then
        frame:SetMinResize(opts.minW or 200, opts.minH or 120)
        if frame.SetMaxResize then frame:SetMaxResize(opts.maxW or 1400, opts.maxH or 1000) end
    end

    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", 0, 0)
    grip:SetFrameLevel(frame:GetFrameLevel() + 10)

    local Z = ns.ZUI or _G.ZacUI
    local ZUI_UI = Z and Z.UI
    if ZUI_UI and ZUI_UI.GripArt then
        ZUI_UI.GripArt(grip, {
            rest = function() return C.txtDim[1] * 0.7, C.txtDim[2] * 0.7, C.txtDim[3] * 0.7, 0.85 end,
            hot = function() return C.accent[1], C.accent[2], C.accent[3], 1 end,
        })
    end
    local function Lit(self, on) if ZUI_UI and ZUI_UI.GripLit then ZUI_UI.GripLit(self, on) end end
    grip:SetScript("OnEnter", function(self) Lit(self, true) end)
    grip:SetScript("OnLeave", function(self) Lit(self, false) end)
    grip:SetScript("OnMouseDown", function(self, btn)
        if btn == "LeftButton" then
            if ZUI_UI and ZUI_UI.GripHold then ZUI_UI.GripHold(self) end
            frame:StartSizing("BOTTOMRIGHT")
        end
    end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        if opts.onResizeStopped then opts.onResizeStopped(frame) end
    end)
    frame.grip = grip
    return grip
end

-- ----------------------------------------------------------------------------
-- Section label
-- ----------------------------------------------------------------------------
function UI:Section(parent, text)
    local fs = self:FS(parent, 13)
    fs:SetText(text)
    fs:SetTextColor(unpackc(C.headerText))
    return fs
end

-- ----------------------------------------------------------------------------
-- EditBox: small bordered numeric input. getf() seeds it; setf(number) fires on
-- Enter / focus-loss with the parsed value (non-numeric input is reverted).
-- ----------------------------------------------------------------------------
function UI:EditBox(parent, w, getf, setf)
    local eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    eb:SetSize(w or 56, 20)
    eb:SetAutoFocus(false)
    UIFont(eb, 12, "OUTLINE")
    eb:SetTextColor(unpackc(C.txt))
    eb:SetTextInsets(6, 6, 0, 0)
    eb:SetJustifyH("LEFT")
    self:Backdrop(eb, C.checkBg, C.border)
    eb:SetText(tostring(getf()))

    local function commit()
        local val = tonumber(eb:GetText())
        if val then setf(val) end
        eb:SetText(tostring(getf()))
    end
    eb:SetScript("OnEnterPressed", function(self) commit(); self:ClearFocus() end)
    eb:SetScript("OnEscapePressed", function(self) self:SetText(tostring(getf())); self:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpackc(C.accent)); self:HighlightText() end)
    eb:SetScript("OnEditFocusLost", function(self) commit(); self:SetBackdropBorderColor(unpackc(C.border)) end)
    eb.Refresh = function() eb:SetText(tostring(getf())) end
    return eb
end

-- Free-text single-line input (aura names or spell IDs). Caller wires OnEnterPressed.
function UI:TextBox(parent, w)
    local eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    eb:SetSize(w or 160, 20)
    eb:SetAutoFocus(false)
    UIFont(eb, 12, "OUTLINE")
    eb:SetTextColor(unpackc(C.txt))
    eb:SetTextInsets(6, 6, 0, 0)
    eb:SetJustifyH("LEFT")
    self:Backdrop(eb, C.checkBg, C.border)
    eb:SetScript("OnEditFocusGained", function(s) s:SetBackdropBorderColor(unpackc(C.accent)); s:HighlightText() end)
    eb:SetScript("OnEditFocusLost", function(s) s:SetBackdropBorderColor(unpackc(C.border)) end)
    eb:SetScript("OnEscapePressed", function(s) s:SetText(""); s:ClearFocus() end)
    return eb
end

-- Multi-line, scrollable text box (for the long import/export profile string).
-- Returns the scroll frame; the editbox is frame.editBox. SelectAll() highlights
-- everything for an easy Ctrl+C.
function UI:MultiLineBox(parent, w, h)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    frame:SetSize(w, h)
    self:Backdrop(frame, C.checkBg, C.border)

    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", 5, -5)
    scroll:SetPoint("BOTTOMRIGHT", -5, 5)

    local eb = CreateFrame("EditBox", nil, scroll)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    UIFont(eb, 11, "")
    eb:SetTextColor(unpackc(C.txt))
    eb:SetWidth(w - 12)
    eb:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function(s) frame:SetBackdropBorderColor(unpackc(C.accent)) end)
    eb:SetScript("OnEditFocusLost", function(s) frame:SetBackdropBorderColor(unpackc(C.border)) end)
    -- keep the caret/typed line in view as it grows
    eb:SetScript("OnCursorChanged", function(_, _, y, _, hgt)
        local top = scroll:GetVerticalScroll()
        local view = scroll:GetHeight()
        if -y < top then scroll:SetVerticalScroll(-y)
        elseif -y + hgt > top + view then scroll:SetVerticalScroll(-y + hgt - view) end
    end)
    scroll:SetScrollChild(eb)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, d)
        self:SetVerticalScroll(math.max(0, self:GetVerticalScroll() - d * 24))
    end)

    frame.editBox = eb
    function frame:GetText() return eb:GetText() end
    function frame:SetText(t) eb:SetText(t or "") end
    function frame:SelectAll() eb:SetFocus(); eb:HighlightText() end
    return frame
end

-- ----------------------------------------------------------------------------
-- Card: dark panel, 1px black border, 3px gold left accent, gold title.
-- Matches the Readycheck settings-card look. Caller sizes/positions it and
-- places controls inside relative to the card.
-- ----------------------------------------------------------------------------
function UI:Card(parent, title)
    local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    self:Backdrop(c, C.card, C.border)

    local accent = c:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", 0, 0)
    accent:SetPoint("BOTTOMLEFT", 0, 0)
    accent:SetWidth(3)
    accent:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.8)
    c.accent = accent

    if title then
        c.title = self:FS(c, 12)
        c.title:SetPoint("TOPLEFT", 10, -8)
        c.title:SetText(title)
        c.title:SetTextColor(unpackc(C.headerText))
    end
    return c
end

-- ----------------------------------------------------------------------------
-- Window: movable, titled panel with a close button and accent underline.
-- Returns the frame; put content inside frame.content.
-- ----------------------------------------------------------------------------
function UI:Window(name, title, w, h)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    -- Never taller than the screen. A window taller than the usable height gets
    -- pinned to the top by SetClampedToScreen and refuses to drag down (shows up
    -- at higher UI scales, where UIParent is shorter than this window).
    local maxH = (UIParent:GetHeight() or 768) - 40
    if h > maxH then h = maxH end
    f:SetSize(w, h)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)        -- clicking a window raises it above the other one
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    self:Backdrop(f, C.window, C.border)

    local function startDrag() f:StartMoving() end
    local function stopDrag()
        f:StopMovingOrSizing()
        -- Re-anchor to an absolute corner so the next drag starts from a clean
        -- single point (a leftover CENTER anchor can make it jump on re-drag).
        local l, b = f:GetLeft(), f:GetBottom()
        if l and b then
            f:ClearAllPoints()
            f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
        end
    end

    local header = CreateFrame("Frame", nil, f, "BackdropTemplate")
    header:SetPoint("TOPLEFT", 1, -1); header:SetPoint("TOPRIGHT", -1, -1); header:SetHeight(30)
    -- the header art every ZacUI window wears, when ZacUI's framework is up
    local ZUI = ns.ZUI or _G.ZacUI
    -- (2026-11-08) ZacUI's popups' flat bar (UIF_Dialogs UI.FlatBar): the
    -- window's own colour, a white hairline, the title white; the old
    -- header art where the framework has no flat bar
    local flat = ZUI and ZUI.UI and ZUI.UI.FlatBar
    local art = (not flat) and ZUI and ZUI.UI and ZUI.UI.HeaderArt
    if flat then
        flat(header, { fill = function() return C.window[1], C.window[2], C.window[3], 1 end })
    elseif art then
        art(header, { stepX = 150 })
    else
        self:Backdrop(header, C.header, C.border)
    end
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", startDrag)
    header:SetScript("OnDragStop", stopDrag)

    local titleFS = self:FS(header, 14)
    titleFS:SetPoint("LEFT", 10, art and 2 or 0)
    -- (2026-11-10) ZacUI's mark at the left of the title, as on every
    -- other ZacUI window
    if flat and ZUI.TEX_ICON then
        local mark = header:CreateTexture(nil, "ARTWORK")
        mark:SetSize(16, 16)
        mark:SetPoint("LEFT", 10, 0)
        mark:SetTexture(ZUI.TEX_ICON)
        if ZUI.SharpenIcon then ZUI.SharpenIcon(mark) end
        titleFS:ClearAllPoints()
        titleFS:SetPoint("LEFT", mark, "RIGHT", 7, 0)
        f.titleMark = mark
    end
    titleFS:SetText(title)
    if flat then titleFS:SetTextColor(1, 1, 1, 1) else titleFS:SetTextColor(unpackc(C.headerText)) end

    if not (art or flat) then
        local underline = header:CreateTexture(nil, "OVERLAY")
        underline:SetPoint("BOTTOMLEFT", 0, 0); underline:SetPoint("BOTTOMRIGHT", 0, 0)
        underline:SetHeight(1) if ZacUI and ZacUI.Pixel then ZacUI.Pixel.Edge(underline, "TOP") end
        underline:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.6)
    end

    local close = self:CloseButton(header, function() f:Hide() end)
    close:SetPoint("RIGHT", -6, 0)

    f:SetScript("OnDragStart", startDrag)
    f:SetScript("OnDragStop", stopDrag)

    f.content = CreateFrame("Frame", nil, f)
    f.content:SetPoint("TOPLEFT", 10, -38)
    f.content:SetPoint("BOTTOMRIGHT", -10, 10)

    tinsert(UISpecialFrames, name) -- close on Escape
    return f
end
