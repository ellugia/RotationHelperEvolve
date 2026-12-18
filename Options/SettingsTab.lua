local _, ns = ...

-- Modern Forever Overview dashboard and unified Settings panel (HUD / Combat / Colors).

local WHITE = "Interface\\Buttons\\WHITE8X8"
local CARD_FLAT = {
    bgFile = WHITE,
    edgeFile = WHITE,
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local overviewHost
local settingsHost
local subTabButtons = {}
local subTabPages = {}
local activeSubTab = "hud"
local refreshers = {}

local PRESETS = {
    { 1, 0.78, 0.18 }, { 0.45, 0.85, 1 }, { 0.35, 0.8, 1 }, { 1, 0.5, 0.15 },
    { 0.3, 1, 0.45 }, { 0.72, 0.45, 1 }, { 0.95, 0.95, 0.95 }, { 1, 0.28, 0.18 },
    { 1, 0.45, 0.8 },
}
local presetAt = {}

local function Apply()
    if ns.BarsRefresh then ns.BarsRefresh() end
    if ns.RefreshOptions then ns.RefreshOptions() end
    if ns.Tick then ns.Tick(true) end
    ns.RefreshSettingsPanel()
end

local function ApplyInset(frame)
    if ns.UINativeInset then return ns.UINativeInset(frame) end
    if ns.UIInset then ns.UIInset(frame) end
    return nil
end

local function MakeButton(parent, label, width, height, click)
    if ns.UINativeButton then
        return ns.UINativeButton(parent, label, width, height, click)
    end
    local b = ns.UIButton(parent, label, width, click)
    if height then b:SetHeight(height) end
    return b
end

local function MakeScrollBody(host, scrollName, height)
    local scroll = CreateFrame("ScrollFrame", scrollName, host, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -4)
    scroll:SetPoint("BOTTOMRIGHT", -28, 4)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetHeight(height)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(_, width)
        content:SetWidth(math.max(600, width))
    end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local bar = _G[self:GetName() .. "ScrollBar"]
        if bar then bar:SetValue(bar:GetValue() - delta * 40) end
    end)
    return content
end

local function ChangeColor(kind, r, g, b)
    ns.SetKindColor(kind, r, g, b)
    Apply()
end

local function OpenPicker(kind)
    local color = ns.KindColor(kind)
    local r, g, b = color[1], color[2], color[3]
    local picker = ColorPickerFrame
    if picker and picker.SetupColorPickerAndShow then
        local ok = pcall(picker.SetupColorPickerAndShow, picker, {
            r = r, g = g, b = b, hasOpacity = false,
            swatchFunc = function()
                local nr, ng, nb = picker:GetColorRGB()
                if nr then ChangeColor(kind, nr, ng, nb) end
            end,
            cancelFunc = function() ChangeColor(kind, r, g, b) end,
        })
        if ok then return end
    elseif picker and picker.SetColorRGB then
        picker.hasOpacity = false
        picker.opacity = nil
        picker.previousValues = { r = r, g = g, b = b }
        picker.func = function()
            local nr, ng, nb = picker:GetColorRGB()
            if nr then ChangeColor(kind, nr, ng, nb) end
        end
        picker.opacityFunc = nil
        picker.cancelFunc = function() ChangeColor(kind, r, g, b) end
        picker:SetColorRGB(r, g, b)
        picker:Hide()
        picker:Show()
        return
    end
    local index = (presetAt[kind] or 0) % #PRESETS + 1
    presetAt[kind] = index
    local preset = PRESETS[index]
    ChangeColor(kind, preset[1], preset[2], preset[3])
end

local function MakeSectionHeader(parent, x, y, width, text)
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", x, y)
    title:SetWidth(width)
    title:SetJustifyH("LEFT")
    title:SetTextColor(1, 0.82, 0.25)
    title:SetText(text)
    local rule = parent:CreateTexture(nil, "BORDER")
    rule:SetPoint("TOPLEFT", x, y - 16)
    rule:SetSize(width, 1)
    rule:SetColorTexture(0.8, 0.63, 0.3, 0.55)
    return y - 24
end

local function MakeCardBox(parent, x, y, width, height, title)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetPoint("TOPLEFT", x, y)
    box:SetSize(width, height)
    if box.SetBackdrop then
        box:SetBackdrop(CARD_FLAT)
        box:SetBackdropColor(0.06, 0.06, 0.07, 0.72)
        box:SetBackdropBorderColor(0.45, 0.37, 0.2, 0.55)
    end
    MakeSectionHeader(box, 14, -10, width - 28, title)
    return box
end

local function MakeRowShell(parent, x, y, width, height, title, desc, clickable, rightReserve)
    local row = CreateFrame(clickable and "Button" or "Frame", nil, parent)
    row:SetPoint("TOPLEFT", x, y)
    row:SetSize(width, height)
    if clickable then
        local hover = row:CreateTexture(nil, "BACKGROUND")
        hover:SetAllPoints(row)
        hover:SetColorTexture(1, 1, 1, 0.04)
        hover:Hide()
        row:SetScript("OnEnter", function() hover:Show() end)
        row:SetScript("OnLeave", function() hover:Hide() end)
    end
    local line = row:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    line:SetHeight(1)
    line:SetColorTexture(1, 1, 1, 0.06)

    local textW = math.max(120, width - (rightReserve or 170))
    local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    lbl:SetJustifyH("LEFT")
    lbl:SetText(title)
    if desc and desc ~= "" then
        lbl:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -5)
        lbl:SetWidth(textW)
        local sub = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        sub:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -20)
        sub:SetWidth(textW)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(true) end
        sub:SetText(desc)
    else
        lbl:SetPoint("LEFT", row, "LEFT", 2, 0)
        lbl:SetWidth(textW)
    end
    return row
end

local function MakeSwitchRow(parent, x, y, width, title, desc, getFn, setFn)
    local h = (desc and desc ~= "") and 38 or 32
    local row = MakeRowShell(parent, x, y, width, h, title, desc, true, 60)
    local pill = CreateFrame("Frame", nil, row)
    pill:SetSize(42, 20)
    pill:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    local edge = pill:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints(pill)
    edge:SetColorTexture(0.35, 0.32, 0.25, 0.9)
    local track = pill:CreateTexture(nil, "BORDER")
    track:SetPoint("TOPLEFT", 1, -1)
    track:SetPoint("BOTTOMRIGHT", -1, 1)
    local knob = pill:CreateTexture(nil, "ARTWORK")
    knob:SetSize(14, 14)

    local function paint(on)
        if on then
            track:SetColorTexture(0.78, 0.58, 0.14, 1)
            edge:SetColorTexture(1, 0.82, 0.28, 1)
            knob:ClearAllPoints()
            knob:SetPoint("RIGHT", pill, "RIGHT", -3, 0)
            knob:SetColorTexture(1, 0.98, 0.92, 1)
        else
            track:SetColorTexture(0.12, 0.12, 0.15, 1)
            edge:SetColorTexture(0.35, 0.35, 0.38, 0.9)
            knob:ClearAllPoints()
            knob:SetPoint("LEFT", pill, "LEFT", 3, 0)
            knob:SetColorTexture(0.62, 0.62, 0.66, 1)
        end
    end

    row:SetScript("OnClick", function()
        setFn(not getFn())
        Apply()
    end)
    refreshers[#refreshers + 1] = function() paint(getFn() and true or false) end
    return y - h - 2
end

local function MakeSliderRow(parent, x, y, width, title, desc, minV, maxV, step, formatFn, getFn, setFn)
    local h = (desc and desc ~= "") and 44 or 34
    local row = MakeRowShell(parent, x, y, width, h, title, desc, false, 204)

    local valText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valText:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    valText:SetWidth(56)
    valText:SetJustifyH("RIGHT")

    local slider = CreateFrame("Slider", nil, row)
    slider:SetSize(124, 18)
    slider:SetPoint("RIGHT", valText, "LEFT", -8, 0)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minV, maxV)
    if slider.SetValueStep then slider:SetValueStep(step) end
    if slider.SetObeyStepOnDrag then pcall(slider.SetObeyStepOnDrag, slider, true) end
    slider:SetThumbTexture(WHITE)
    local thumb = slider:GetThumbTexture()
    thumb:SetSize(12, 12)
    thumb:SetVertexColor(1, 0.88, 0.45, 1)

    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT", slider, "LEFT", 0, 0)
    track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
    track:SetHeight(4)
    track:SetColorTexture(0.14, 0.14, 0.17, 1)

    local fill = slider:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("LEFT", slider, "LEFT", 0, 0)
    fill:SetHeight(4)
    fill:SetColorTexture(0.85, 0.66, 0.2, 1)

    local updating = false
    local function showVal(v)
        local span = maxV - minV
        local frac = span > 0 and math.max(0, math.min(1, (v - minV) / span)) or 0
        fill:SetWidth(math.max(1, 124 * frac))
        valText:SetText(formatFn(v))
    end

    slider:SetScript("OnValueChanged", function(_, raw)
        if updating then return end
        local v = math.floor(raw / step + 0.5) * step
        v = math.max(minV, math.min(maxV, v))
        showVal(v)
        setFn(v)
        if ns.BarsRefresh then ns.BarsRefresh() end
        if ns.Tick then ns.Tick(true) end
    end)

    refreshers[#refreshers + 1] = function()
        updating = true
        local v = tonumber(getFn()) or minV
        v = math.max(minV, math.min(maxV, v))
        slider:SetValue(v)
        showVal(v)
        updating = false
    end
    return y - h - 2
end

local function MakeSegmentRow(parent, x, y, width, title, desc, opts, getFn, setFn, btnWidth)
    local bw = btnWidth or 66
    local step = bw + 4
    local h = (desc and desc ~= "") and 38 or 32
    local rightReserve = (#opts * step) + 12
    local row = MakeRowShell(parent, x, y, width, h, title, desc, false, rightReserve)
    local buttons = {}
    local rightAnchor = -4
    for i = #opts, 1, -1 do
        local optItem = opts[i]
        local btn = ns.UIButton(row, optItem[2], bw, function()
            setFn(optItem[1])
            Apply()
        end)
        btn:SetHeight(20)
        btn:SetPoint("RIGHT", row, "RIGHT", rightAnchor, 0)
        btn.segVal = optItem[1]
        buttons[i] = btn
        rightAnchor = rightAnchor - step
    end
    refreshers[#refreshers + 1] = function()
        local cur = getFn()
        for i = 1, #buttons do
            local sel = cur == buttons[i].segVal
            buttons[i].rhSelected = sel
            ns.UIPaint(buttons[i], sel)
        end
    end
    return y - h - 2, row
end

local function MakeColorCell(parent, x, y, width, kind, label, height)
    local rowH = height or 28
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", x, y)
    row:SetSize(width, rowH)
    local line = row:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", 0, 0)
    line:SetHeight(1)
    line:SetColorTexture(1, 1, 1, 0.05)

    local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", row, "LEFT", 2, 0)
    lbl:SetWidth(math.max(60, width - 52))
    lbl:SetJustifyH("LEFT")
    lbl:SetText(label)

    local swatch = ns.UIButton(row, "", 42, function() OpenPicker(kind) end)
    swatch:SetHeight(20)
    swatch:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    local tex = swatch:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 2, -2)
    tex:SetPoint("BOTTOMRIGHT", -2, 2)
    tex:SetColorTexture(1, 1, 1, 1)
    refreshers[#refreshers + 1] = function()
        local c = ns.KindColor(kind)
        tex:SetColorTexture(c[1], c[2], c[3], 1)
    end
    return y - rowH - 2
end

local function SettingBool(name)
    return ns.Setting(name) and true or false
end

local function MakeSummaryRow(parent, x, y, width, keyText, btnLabel, onClick)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", x, y)
    row:SetSize(width, 32)
    local line = row:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", 0, 0)
    line:SetHeight(1)
    line:SetColorTexture(1, 1, 1, 0.06)

    local keyLbl = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    keyLbl:SetPoint("LEFT", row, "LEFT", 2, 0)
    keyLbl:SetWidth(76)
    keyLbl:SetJustifyH("LEFT")
    keyLbl:SetText(keyText)

    local btnRight = 0
    if btnLabel and onClick then
        local btn = MakeButton(row, btnLabel, 74, 22, onClick)
        btn:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        btnRight = -82
    end

    local valLbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valLbl:SetPoint("LEFT", keyLbl, "RIGHT", 6, 0)
    valLbl:SetPoint("RIGHT", row, "RIGHT", btnRight, 0)
    valLbl:SetJustifyH("LEFT")
    return valLbl, y - 34
end

function ns.RefreshSettingsPanel()
    for i = 1, #refreshers do
        refreshers[i]()
    end
end

function ns.ShowSettingsSubTab(key)
    if key and subTabPages[key] then activeSubTab = key end
    for k, page in pairs(subTabPages) do
        if k == activeSubTab then page:Show() else page:Hide() end
    end
    for k, btn in pairs(subTabButtons) do
        local sel = k == activeSubTab
        btn.rhSelected = sel
        ns.UIPaint(btn, sel)
    end
    ns.RefreshSettingsPanel()
end

function ns.BuildOverviewPanel(parent)
    if overviewHost then return overviewHost end
    overviewHost = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    overviewHost:SetPoint("TOPLEFT", 12, -60)
    overviewHost:SetPoint("BOTTOMRIGHT", -12, 12)
    ApplyInset(overviewHost)
    overviewHost:Hide()

    -- Hero Logo Banner centered inside Overview
    local logo = overviewHost:CreateTexture(nil, "ARTWORK")
    logo:SetTexture("Interface\\AddOns\\RotationHelperEvolve\\Textures\\logo")
    logo:SetTexCoord(0, 1, 0, 171 / 256)
    logo:SetSize(258, 86)
    logo:SetPoint("TOP", overviewHost, "TOP", 0, -14)

    local tagline = overviewHost:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tagline:SetPoint("TOP", overviewHost, "TOP", 0, -102)
    tagline:SetWidth(760)
    tagline:SetJustifyH("CENTER")

    local heroRule = overviewHost:CreateTexture(nil, "BORDER")
    heroRule:SetPoint("TOPLEFT", overviewHost, "TOPLEFT", 24, -122)
    heroRule:SetPoint("TOPRIGHT", overviewHost, "TOPRIGHT", -24, -122)
    heroRule:SetHeight(1)
    heroRule:SetColorTexture(0.8, 0.63, 0.3, 0.45)

    -- Middle Row: Active Setup (left) + Combat Controls (right)
    local setupCard = MakeCardBox(overviewHost, 24, -138, 416, 180, "Active Setup")
    local sy = -36
    local specVal
    specVal, sy = MakeSummaryRow(setupCard, 14, sy, 388, "Spec")
    local rotVal
    rotVal, sy = MakeSummaryRow(setupCard, 14, sy, 388, "Rotation", "Change", function()
        if ns.SelectOptionsTab then ns.SelectOptionsTab("rotation") end
    end)
    local planVal
    planVal = MakeSummaryRow(setupCard, 14, sy, 388, "Talent Plan", "Talents", function()
        local plan = ns.DefaultTalentPlan and ns.DefaultTalentPlan() or nil
        if ns.SelectOptionsTab then ns.SelectOptionsTab("talents", plan and "plans" or "meta") end
    end)

    local metaShortcut = MakeButton(setupCard, "Browse Meta Builds", 148, 22, function()
        if ns.SelectOptionsTab then ns.SelectOptionsTab("talents", "meta") end
    end)
    metaShortcut:SetPoint("BOTTOMLEFT", setupCard, "BOTTOMLEFT", 77, 11)
    local sitShortcut = MakeButton(setupCard, "Situational", 104, 22, function()
        if ns.SelectOptionsTab then ns.SelectOptionsTab("situation") end
    end)
    sitShortcut:SetPoint("LEFT", metaShortcut, "RIGHT", 10, 0)

    local combatCard = MakeCardBox(overviewHost, 456, -138, 416, 180, "Combat Controls")
    local cy = -36
    cy = MakeSegmentRow(combatCard, 14, cy, 388, "AoE Mode", nil,
        { { "auto", "Auto" }, { "on", "On" }, { "off", "Off" } },
        function() return (ns.char and ns.char.aoe) or "auto" end,
        function(v)
            if ns.char then ns.char.aoe = v end
        end,
        52)
    for i = 1, #ns.TOGGLE_NAMES do
        local name = ns.TOGGLE_NAMES[i]
        cy = MakeSwitchRow(combatCard, 14, cy, 388, ns.TOGGLE_LABEL[name] or name, nil,
            function() return ns.char and ns.char.toggles and ns.char.toggles[name] ~= false end,
            function() ns.FlipToggle(name) end)
    end

    -- Bottom Row: HUD Quick Actions (full width)
    local hudCard = MakeCardBox(overviewHost, 24, -334, 848, 124, "HUD Quick Actions")
    local hy = -36
    hy = MakeSwitchRow(hudCard, 14, hy, 410, "Evolve 2-row HUD", "Centered 2-row HUD: Now on top, CDs/DoTs below.",
        function() return ns.Setting("bars") ~= false end,
        function(v) ns.SetSetting("bars", v) end)
    MakeSwitchRow(hudCard, 14, hy, 410, "Only in combat or with target", "Hide out of combat unless buff missing or enemy targeted.",
        function() return ns.Setting("barsCombatOnly") ~= false end,
        function(v) ns.SetSetting("barsCombatOnly", v) end)

    local actionsCap = hudCard:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    actionsCap:SetPoint("TOPLEFT", hudCard, "TOPLEFT", 452, -52)
    actionsCap:SetText("Quick layout actions")

    local previewBtn = MakeButton(hudCard, "Preview 12s", 118, 24, function()
        local on = ns.BarsPreview and ns.BarsPreview() or false
        ns.Print(on and "Preview for 12 seconds. Click Preview again to stop." or "Preview off.")
    end)
    previewBtn:SetPoint("TOPLEFT", hudCard, "TOPLEFT", 452, -72)

    local moveHudBtn = MakeButton(hudCard, "Unlock HUD", 118, 24, function()
        ns.SetSetting("locked", not ns.Setting("locked"))
        Apply()
    end)
    moveHudBtn:SetPoint("LEFT", previewBtn, "RIGHT", 8, 0)

    local hudSettingsBtn = MakeButton(hudCard, "HUD Settings", 124, 24, function()
        if ns.SelectOptionsTab then ns.SelectOptionsTab("settings", nil, "hud") end
    end)
    hudSettingsBtn:SetPoint("LEFT", moveHudBtn, "RIGHT", 8, 0)

    refreshers[#refreshers + 1] = function()
        local class = ns.Class and ns.Class() or ""
        local className = (ns.CLASS_NAMES and ns.CLASS_NAMES[class]) or class
        local slot = ns.ActiveSpecSlot and ns.ActiveSpecSlot() or ""
        local specLabel = (ns.SpecSlotLabel and slot ~= "" and ns.SpecSlotLabel(slot))
            or (ns.SPEC_NAMES and ns.Spec and ns.SPEC_NAMES[ns.Spec()])
            or "Spec"
        local pts = ns.PointText and ns.PointText() or "0/0/0"
        tagline:SetText(string.format("%s · %s (%s)", className, specLabel, pts))
        specVal:SetText(string.format("%s · %s", specLabel, pts))

        local rotLabel = (ns.ActiveRotationLabel and ns.ActiveRotationLabel())
            or (ns.ActiveRotation and ns.ActiveRotation())
            or "None"
        rotVal:SetText(rotLabel)

        local plan = ns.DefaultTalentPlan and ns.DefaultTalentPlan() or nil
        if plan then
            local used = ns.TalentPlanPoints and ns.TalentPlanPoints(plan) or 0
            local cap = (ns.TalentPointLimit and ns.TalentPointLimit()) or 51
            planVal:SetText(string.format("%s (%d / %d)", plan.name or "My talents", used, cap))
            planVal:SetTextColor(1, 0.92, 0.72)
        else
            planVal:SetText("None selected")
            planVal:SetTextColor(0.62, 0.62, 0.66)
        end

        moveHudBtn:SetText(SettingBool("locked") and "Unlock HUD" or "Lock HUD")
    end

    local note = overviewHost:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 24, 14)
    note:SetPoint("BOTTOMRIGHT", -24, 14)
    note:SetJustifyH("CENTER")
    note:SetText("Right-click the minimap button anytime to unlock/lock and drag the HUD. Hold Shift while dragging for free placement.")

    ns.RefreshSettingsPanel()
    return overviewHost
end

function ns.BuildSettingsPanel(parent)
    if settingsHost then return settingsHost end
    settingsHost = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    settingsHost:SetPoint("TOPLEFT", 12, -60)
    settingsHost:SetPoint("BOTTOMRIGHT", -12, 12)
    ApplyInset(settingsHost)
    settingsHost:Hide()

    local subDefs = {
        { key = "hud", label = "HUD" },
        { key = "combat", label = "Combat" },
        { key = "colors", label = "Colors" },
    }
    local prevBtn
    for i = 1, #subDefs do
        local def = subDefs[i]
        local btn = ns.UIButton(settingsHost, def.label, 116, function()
            ns.ShowSettingsSubTab(def.key)
        end)
        btn:SetHeight(24)
        if not prevBtn then
            btn:SetPoint("TOPLEFT", settingsHost, "TOPLEFT", 14, -10)
        else
            btn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
        end
        subTabButtons[def.key] = btn
        prevBtn = btn
    end

    local subRule = settingsHost:CreateTexture(nil, "BORDER")
    subRule:SetPoint("TOPLEFT", settingsHost, "TOPLEFT", 14, -40)
    subRule:SetPoint("TOPRIGHT", settingsHost, "TOPRIGHT", -14, -40)
    subRule:SetHeight(1)
    subRule:SetColorTexture(0.8, 0.63, 0.3, 0.55)

    local function MakeSubPage(key)
        local page = CreateFrame("Frame", nil, settingsHost)
        page:SetPoint("TOPLEFT", settingsHost, "TOPLEFT", 0, -44)
        page:SetPoint("BOTTOMRIGHT", settingsHost, "BOTTOMRIGHT", 0, 28)
        page:Hide()
        subTabPages[key] = page
        return page
    end

    -- Sub-tab 1: HUD
    local hudPage = MakeSubPage("hud")
    local hudContent = MakeScrollBody(hudPage, "RotationHelperEvolveHudScroll", 480)
    local lx, lw, ly = 14, 424, -8
    ly = MakeSectionHeader(hudContent, lx, ly, lw, "HUD Display & Sizing")
    ly = MakeSwitchRow(hudContent, lx, ly, lw, "Evolve 2-row HUD", "Centered 2-row HUD: Now on top, CDs/DoTs below.",
        function() return ns.Setting("bars") ~= false end,
        function(v) ns.SetSetting("bars", v) end)
    ly = MakeSwitchRow(hudContent, lx, ly, lw, "Only in combat or with target", "Hide out of combat unless buff missing or enemy targeted.",
        function() return ns.Setting("barsCombatOnly") ~= false end,
        function(v) ns.SetSetting("barsCombatOnly", v) end)
    ly = MakeSliderRow(hudContent, lx, ly, lw, "Top row icon size", "Top row icons (urgent alerts + primary picks).",
        32, 72, 2, function(v) return string.format("%d px", v) end,
        function() return tonumber(ns.Setting("nowIconSize")) or 52 end,
        function(v) ns.SetSetting("nowIconSize", v) end)
    ly = MakeSliderRow(hudContent, lx, ly, lw, "Bottom row icon size", "Cooldowns & DoTs row icon size.",
        28, 64, 2, function(v) return string.format("%d px", v) end,
        function() return tonumber(ns.Setting("cdIconSize")) or 44 end,
        function(v) ns.SetSetting("cdIconSize", v) end)
    ly = MakeSliderRow(hudContent, lx, ly, lw, "Bottom row max icons", "Maximum Cooldowns / DoTs shown below.",
        3, 7, 1, function(v) return string.format("%d", v) end,
        function() return tonumber(ns.Setting("barCount")) or 5 end,
        function(v) ns.SetSetting("barCount", v) end)
    ly = MakeSliderRow(hudContent, lx, ly, lw, "CD start opacity", "Bottom icon opacity at 0% (timers stay 100%).",
        15, 100, 5, function(v) return string.format("%d%%", v) end,
        function() return math.floor(((tonumber(ns.Setting("barsMinAlpha")) or 0.30) * 100) + 0.5) end,
        function(v) ns.SetSetting("barsMinAlpha", v / 100) end)
    ly = MakeSliderRow(hudContent, lx, ly, lw, "HUD background", "Dark backdrop behind the 2-row HUD.",
        0, 80, 5, function(v) return v <= 0 and "Off" or string.format("%d%%", v) end,
        function()
            local cur = tonumber(ns.Setting("barsBgAlpha"))
            return cur and math.floor(cur * 100 + 0.5) or 0
        end,
        function(v) ns.SetSetting("barsBgAlpha", v / 100) end)
    ly = MakeSliderRow(hudContent, lx, ly, lw, "Unlock grid snap", "Magnetic grid spacing (hold Shift for free).",
        0, 64, 8, function(v) return v <= 0 and "Off" or string.format("%d px", v) end,
        function()
            local cur = tonumber(ns.Setting("barsGridStep"))
            return cur ~= nil and cur or 32
        end,
        function(v) ns.SetSetting("barsGridStep", v) end)

    local rx, rw, ry = 454, 396, -8
    ry = MakeSectionHeader(hudContent, rx, ry, rw, "Icons & Keybinds")
    ry = MakeSwitchRow(hudContent, rx, ry, rw, "Key on icons", "Show action bar keybind pill on tiles.",
        function() return ns.Setting("keybindText") ~= false end,
        function(v) ns.SetSetting("keybindText", v) end)
    ry = MakeSegmentRow(hudContent, rx, ry, rw, "Keybind position", "Placement on the top row icons.",
        { { "bottom", "Bottom" }, { "center", "Center" } },
        function() return ns.Setting("barsKeyPos") == "center" and "center" or "bottom" end,
        function(v) ns.SetSetting("barsKeyPos", v) end)
    ry = MakeSwitchRow(hudContent, rx, ry, rw, "Second spell", "Show the spell after the primary pick.",
        function() return ns.Setting("showSecond") ~= false end,
        function(v) ns.SetSetting("showSecond", v) end)
    ry = MakeSwitchRow(hudContent, rx, ry, rw, "Situational icons", "Interrupt, shield, dispel, root, buff, stance.",
        function() return ns.Setting("showExtras") ~= false end,
        function(v) ns.SetSetting("showExtras", v) end)
    ry = MakeSwitchRow(hudContent, rx, ry, rw, "Spell name", "Caption under the top recommendation.",
        function() return ns.Setting("showText") ~= false end,
        function(v) ns.SetSetting("showText", v) end)

    ry = ry - 10
    ry = MakeSectionHeader(hudContent, rx, ry, rw, "Position & Preview")
    local previewBtn = MakeButton(hudContent, "Preview 12s", 126, 24, function()
        local on = ns.BarsPreview and ns.BarsPreview() or false
        ns.Print(on and "Preview for 12 seconds. Click Preview again to stop." or "Preview off.")
    end)
    previewBtn:SetPoint("TOPLEFT", rx, ry)
    local unlockBtn = MakeButton(hudContent, "Unlock / Lock", 126, 24, function()
        ns.SetSetting("locked", not ns.Setting("locked"))
        Apply()
    end)
    unlockBtn:SetPoint("LEFT", previewBtn, "RIGHT", 6, 0)
    local resetPosBtn = MakeButton(hudContent, "Reset HUD pos", 126, 24, function()
        if ns.BarsResetPosition then ns.BarsResetPosition() end
    end)
    resetPosBtn:SetPoint("LEFT", unlockBtn, "RIGHT", 6, 0)

    ry = ry - 36
    ry = MakeSectionHeader(hudContent, rx, ry, rw, "Debug")
    ry = MakeSwitchRow(hudContent, rx, ry, rw, "Debug mode", "Record combat trace & show floating Mark / Report buttons.",
        function() return SettingBool("debugMode") end,
        function(v)
            ns.SetSetting("debugMode", v)
            if ns.ApplyDebugMode then ns.ApplyDebugMode() end
        end)
    local debugBufRow
    ry, debugBufRow = MakeSegmentRow(hudContent, rx, ry, rw, "Buffer window", "Minutes of combat events kept in memory.",
        { { 1, "1m" }, { 3, "3m" }, { 5, "5m" } },
        function() return tonumber(ns.Setting("debugMinutes")) or 3 end,
        function(v) ns.SetSetting("debugMinutes", v) end,
        52)
    refreshers[#refreshers + 1] = function()
        if debugBufRow then
            if SettingBool("debugMode") then debugBufRow:Show() else debugBufRow:Hide() end
        end
    end
    hudContent:SetHeight(math.max(460, math.abs(ly) + 16, math.abs(ry) + 20))

    -- Sub-tab 2: Combat
    local combatPage = MakeSubPage("combat")
    local clx, clw, cly = 14, 424, -8
    cly = MakeSectionHeader(combatPage, clx, cly, clw, "Combat Engine")
    for i = 1, #ns.TOGGLE_NAMES do
        local name = ns.TOGGLE_NAMES[i]
        cly = MakeSwitchRow(combatPage, clx, cly, clw, ns.TOGGLE_LABEL[name] or name, nil,
            function() return ns.char and ns.char.toggles and ns.char.toggles[name] ~= false end,
            function() ns.FlipToggle(name) end)
    end
    cly = MakeSliderRow(combatPage, clx, cly, clw, "AoE enemy threshold", "Switch to AoE at this enemy count.",
        2, 6, 1, function(v) return string.format("%d mobs", v) end,
        function() return tonumber(ns.Setting("aoeAt")) or 3 end,
        function(v) ns.SetSetting("aoeAt", v) end)
    cly = MakeSliderRow(combatPage, clx, cly, clw, "Interrupt timing window", "Alert when cast remaining is at or below this.",
        0.25, 3.0, 0.25, function(v) return string.format("%g s", v) end,
        function() return tonumber(ns.Setting("interruptTiming")) or 3 end,
        function(v) ns.SetSetting("interruptTiming", v) end)
    MakeSwitchRow(combatPage, clx, cly, clw, "Skip immune spells", "Skip spells the target is immune to.",
        function() return ns.SkipImmune() end,
        function(v) ns.SetSetting("skipImmune", v) end)

    local crx, crw, cry = 454, 396, -8
    cry = MakeSectionHeader(combatPage, crx, cry, crw, "Action Bars & Integration")
    cry = MakeSwitchRow(combatPage, crx, cry, crw, "Action bar button glows", "Highlight recommended spells on your action bars.",
        function() return ns.Setting("barGlow") ~= false end,
        function(v) ns.SetSetting("barGlow", v) end)
    cry = MakeSwitchRow(combatPage, crx, cry, crw, "Talent window leveling helper (N)", "Shows next planned talent & glow on N while points are unspent.",
        function() return ns.Setting("talentHelper") ~= false end,
        function(v)
            ns.SetSetting("talentHelper", v)
            if ns.RefreshTalentWindow then ns.RefreshTalentWindow() end
        end)

    cry = cry - 12
    cry = MakeSectionHeader(combatPage, crx, cry, crw, "Tools")
    local testGlow = MakeButton(combatPage, "Test bar glow", 132, 24, function()
        if ns.TestGlows then ns.TestGlows() end
    end)
    testGlow:SetPoint("TOPLEFT", crx, cry)

    -- Sub-tab 3: Colors
    local colorsPage = MakeSubPage("colors")
    local klx, klw, kly = 14, 836, -8
    kly = MakeSectionHeader(colorsPage, klx, kly, klw, "Highlight Colors")
    local colorDesc = colorsPage:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    colorDesc:SetPoint("TOPLEFT", klx, kly)
    colorDesc:SetText("Click any swatch to customize HUD and action bar highlight colors.")
    kly = kly - 22

    local colW, colGap = 396, 44
    local leftY, rightY = kly, kly
    for i = 1, #ns.COLOR_KINDS do
        local entry = ns.COLOR_KINDS[i]
        if i % 2 == 1 then
            leftY = MakeColorCell(colorsPage, klx, leftY, colW, entry[1], entry[2], 30)
        else
            rightY = MakeColorCell(colorsPage, klx + colW + colGap, rightY, colW, entry[1], entry[2], 30)
        end
    end
    local resetY = math.min(leftY, rightY) - 10
    local resetColors = MakeButton(colorsPage, "Reset colors", 128, 24, function()
        ns.ResetKindColors()
        Apply()
    end)
    resetColors:SetPoint("TOPLEFT", klx, resetY)

    local note = settingsHost:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 14, 10)
    note:SetPoint("BOTTOMRIGHT", -14, 10)
    note:SetJustifyH("LEFT")
    note:SetText("Slash commands: /rhe, /rhe options, /rhe hud, /rhe lock, /rhe aoe, /rhe status, /rhe power.")

    ns.ShowSettingsSubTab(activeSubTab)
    return settingsHost
end
