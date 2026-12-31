----------------------------------------------------------------------
-- UI.lua — the map's building blocks (its frame, the quest list beside it, the quest page, Explore, the retail
-- guide), drawn with the kit (VoidKit: K.Box = the rounded Void panel, the K.* colours) like the rest of the VoidMap
-- window (the user 12-28: the map is part of it, one look, nothing hodgepodged). ns.Kit is looked up when a piece is
-- made (VoidKit.lua loads after this file).
----------------------------------------------------------------------
local _, ns = ...
local U = {}
ns.UI = U

U.A = { 0.56, 0.84, 1 }          -- the Void icy blue (was the old cyan)
U.FONT = "Fonts\\FRIZQT__.TTF"
U.BG = { 0.035, 0.05, 0.09 }     -- navy (the window)
U.BAR = { 0.05, 0.075, 0.13 }    -- a card on it (side panels), a shade lighter

function U.Text(parent, size, flags, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(U.FONT, size or 11, flags or "")
    fs:SetJustifyH("LEFT")
    fs:SetTextColor(0.92, 0.92, 0.95)
    fs:SetWordWrap(false)
    return fs
end

-- A filled rectangle on a frame.
function U.Fill(frame, r, g, b, a, layer, sub)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

-- 1-pixel cyan border made of four textures (works on any frame, no backdrop mixin).
function U.Border(frame, alpha, layer)
    local A = U.A
    local function edge() return U.Fill(frame, A[1], A[2], A[3], alpha or 0.55, layer or "BORDER") end
    local t, b, l, r = edge(), edge(), edge(), edge()
    t:SetPoint("TOPLEFT"); t:SetPoint("TOPRIGHT"); t:SetHeight(1)
    b:SetPoint("BOTTOMLEFT"); b:SetPoint("BOTTOMRIGHT"); b:SetHeight(1)
    l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMLEFT"); l:SetWidth(1)
    r:SetPoint("TOPRIGHT"); r:SetPoint("BOTTOMRIGHT"); r:SetWidth(1)
    return { t, b, l, r }
end

-- a side panel on the map (the quest list, the quest page, Explore, the retail guide): the kit's rounded card
function U.Card(f, r)
    local K = ns.Kit
    if K and K.Box then return K.Box(f, K.PANEL, K.EDGE, r or 10) end
    U.Fill(f, U.BAR[1], U.BAR[2], U.BAR[3], 1):SetAllPoints()
    return f
end

-- A small Void button: a rounded navy pill with an icy rim (brighter on hover, lit when selected), light text.
-- width nil = fit the text.
function U.Button(parent, label, width, height, onClick, tip)
    local A = U.A
    local K = ns.Kit
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(height or 20)
    local edgeAlpha
    if K and K.Box then
        K.Box(b, K.ROW, { A[1], A[2], A[3], 0.45 }, math.max(4, math.floor((height or 20) / 2.5)))
        local function paint(hover)
            K.Recolor(b, b.selected and K.SEL or K.ROW, { A[1], A[2], A[3], (b.selected or hover) and 1 or 0.45 })
        end
        b.vmPaint = paint
        edgeAlpha = function() end
    else
        b.bg = U.Fill(b, 0.10, 0.12, 0.15, 1)
        b.bg:SetAllPoints()
        b.edges = U.Border(b, 0.45)
        edgeAlpha = function(a) for _, e in ipairs(b.edges) do e:SetColorTexture(A[1], A[2], A[3], a) end end
    end
    b.text = U.Text(b, 10)
    b.text:SetPoint("CENTER")
    b.text:SetJustifyH("CENTER")
    function b:SetLabel(s)
        self.text:SetText(s)
        if not width then self:SetWidth(math.max(20, self.text:GetStringWidth() + 16)) end
    end
    b:SetLabel(label or "")
    if width then b:SetWidth(width) end
    b:SetScript("OnEnter", function(self)
        if self.vmPaint then self.vmPaint(true) else self.bg:SetColorTexture(0.18, 0.22, 0.28, 1) end
        edgeAlpha(1)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(self.tip[1], 1, 1, 1)
            if self.tip[2] then GameTooltip:AddLine(self.tip[2], 0.8, 0.8, 0.8, true) end
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        if self.vmPaint then
            self.vmPaint(false)
        elseif not self.selected then
            self.bg:SetColorTexture(0.10, 0.12, 0.15, 1)
            edgeAlpha(0.45)
        end
        GameTooltip:Hide()
    end)
    function b:SetSelected(on)
        self.selected = on
        if self.vmPaint then
            self.vmPaint(false)
        else
            self.bg:SetColorTexture(on and A[1] * 0.3 or 0.10, on and A[2] * 0.3 or 0.12, on and A[3] * 0.3 or 0.15, 1)
            edgeAlpha(on and 1 or 0.45)
        end
        self.text:SetTextColor(on and 1 or 0.85, on and 1 or 0.85, on and 1 or 0.9)
    end
    if tip then b.tip = tip end
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end
