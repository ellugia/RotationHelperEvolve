local _, ns = ...

-- The Settings tab of the options window. It holds the icon overlay switches,
-- one highlight colour for each mode, and the combat toggles with the interrupt
-- timing. The options window shows or hides the host frame; the rest is here.

local host
local toggles = {}
local swatches = {}
local combatButtons = {}
local sizeButton
local barCountButton
local nowSizeButton
local cdSizeButton
local keyPosButton
local barAlphaButton
local bgAlphaButton
local gridStepButton
local timingButton
local aoeButton
local immuneButton
local previewButton

local SIZES = { 32, 40, 48, 56, 64, 72, 80 }
local NOW_SIZES = { 32, 38, 44, 48, 52, 56, 64, 72 }
local CD_SIZES = { 28, 34, 40, 44, 48, 52, 56, 64 }
local BAR_COUNTS = { 3, 4, 5, 6, 7 }
local BAR_ALPHAS = { 0.15, 0.30, 0.45, 0.65, 1.0 }
local BG_ALPHAS = { 0, 0.20, 0.40, 0.60, 0.80 }
local GRID_STEPS = { 0, 16, 24, 32, 48, 64 }
local TIMINGS = { 0.25, 0.5, 1, 2, 3 }
local AOE_AT = { 2, 3, 4, 5, 6 }

local TOGGLES = {
    { "bars", "Evolve 2-row HUD", "Centered 2-row HUD: Now on top, CDs/DoTs below." },
    { "barsCombatOnly", "HUD only in combat", "Hide 2-row HUD outside combat (unlock to place)." },
    { "overlay", "Classic overlay", "Original single-row icon strip." },
    { "combatOnly", "Classic only in combat", "Hide classic icon strip outside combat." },
    { "dual", "AoE next to single", "Also shows the AoE pick as one more icon." },
    { "locked", "Lock position", "Unlock to show grid, placement preview and drag." },
    { "barGlow", "Bar highlights", "Glow on your action buttons." },
    { "keybindText", "Key on icons", "Prominent centered keybind on icons." },
    { "showSecond", "Second spell", "Also show the spell after the next one." },
    { "showExtras", "Situational icons", "Interrupt, shield, dispel, root, buff and stance." },
    { "showText", "Spell name", "Name of the top recommended spell." },
}

local TOGGLE_BY_NAME = {}
for i = 1, #TOGGLES do
    TOGGLE_BY_NAME[TOGGLES[i][1]] = TOGGLES[i]
end

-- Used when the client has no colour picker.
local PRESETS = {
    { 1, 0.78, 0.18 }, { 0.45, 0.85, 1 }, { 0.35, 0.8, 1 }, { 1, 0.5, 0.15 },
    { 0.3, 1, 0.45 }, { 0.72, 0.45, 1 }, { 0.95, 0.95, 0.95 }, { 1, 0.28, 0.18 },
    { 1, 0.45, 0.8 },
}
local presetAt = {}

local function Apply()
    if ns.OverlayRefresh then ns.OverlayRefresh() end
    if ns.BarsRefresh then ns.BarsRefresh() end
    if ns.Tick then ns.Tick(true) end
    ns.RefreshSettingsPanel()
end

local function NearestIndex(list, current)
    local best, gap = 1, math.huge
    for i = 1, #list do
        local diff = math.abs(list[i] - current)
        if diff < gap then best, gap = i, diff end
    end
    return best
end

local function BarCountIndex()
    return NearestIndex(BAR_COUNTS, tonumber(ns.Setting("barCount")) or 5)
end

local function NowSizeIndex()
    return NearestIndex(NOW_SIZES, tonumber(ns.Setting("nowIconSize")) or 52)
end

local function CdSizeIndex()
    return NearestIndex(CD_SIZES, tonumber(ns.Setting("cdIconSize")) or 44)
end

local function BarAlphaIndex()
    return NearestIndex(BAR_ALPHAS, tonumber(ns.Setting("barsMinAlpha")) or 0.30)
end

local function BgAlphaIndex()
    local cur = tonumber(ns.Setting("barsBgAlpha"))
    if cur == nil then cur = 0 end
    return NearestIndex(BG_ALPHAS, cur)
end

local function GridStepIndex()
    local cur = tonumber(ns.Setting("barsGridStep"))
    if cur == nil then cur = 32 end
    return NearestIndex(GRID_STEPS, cur)
end

local function SizeIndex()
    local current = tonumber(ns.Setting("size")) or 48
    local best, gap = 1, math.huge
    for i = 1, #SIZES do
        local diff = math.abs(SIZES[i] - current)
        if diff < gap then
            best, gap = i, diff
        end
    end
    return best
end

local function AoeIndex()
    local current = tonumber(ns.Setting("aoeAt")) or 3
    local best, gap = 1, math.huge
    for i = 1, #AOE_AT do
        local diff = math.abs(AOE_AT[i] - current)
        if diff < gap then best, gap = i, diff end
    end
    return best
end

local function TimingIndex()
    local current = tonumber(ns.Setting("interruptTiming")) or 3
    local best, gap = 1, math.huge
    for i = 1, #TIMINGS do
        local diff = math.abs(TIMINGS[i] - current)
        if diff < gap then
            best, gap = i, diff
        end
    end
    return best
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

function ns.RefreshSettingsPanel()
    if not host then return end
    for i = 1, #TOGGLES do
        local name, label = TOGGLES[i][1], TOGGLES[i][2]
        local button = toggles[name]
        if button then
            local on = ns.Setting(name) and true or false
            button:SetText(label .. ": " .. (on and "On" or "Off"))
            button.rhSelected = on
            ns.UIPaint(button, on)
        end
    end
    if sizeButton then
        sizeButton:SetText("Icon size: " .. SIZES[SizeIndex()])
    end
    if barCountButton then
        barCountButton:SetText("CD row icons: " .. BAR_COUNTS[BarCountIndex()])
    end
    if nowSizeButton then
        nowSizeButton:SetText("Top icon size: " .. NOW_SIZES[NowSizeIndex()])
    end
    if cdSizeButton then
        cdSizeButton:SetText("CD icon size: " .. CD_SIZES[CdSizeIndex()])
    end
    if keyPosButton then
        local centered = ns.Setting("barsKeyPos") == "center"
        keyPosButton:SetText("Keybind pos: " .. (centered and "Center (top)" or "Bottom-center"))
    end
    if barAlphaButton then
        local pct = math.floor((BAR_ALPHAS[BarAlphaIndex()] or 0.30) * 100 + 0.5)
        barAlphaButton:SetText("CD start opacity: " .. pct .. "%")
    end
    if bgAlphaButton then
        local val = BG_ALPHAS[BgAlphaIndex()] or 0
        if val <= 0 then
            bgAlphaButton:SetText("HUD background: Off (0%)")
        else
            bgAlphaButton:SetText("HUD background: " .. math.floor(val * 100 + 0.5) .. "%")
        end
    end
    if gridStepButton then
        local step = GRID_STEPS[GridStepIndex()] or 0
        if step <= 0 then
            gridStepButton:SetText("Grid snap: Off")
        else
            gridStepButton:SetText("Grid snap: " .. step .. " px")
        end
    end
    for i = 1, #ns.TOGGLE_NAMES do
        local name = ns.TOGGLE_NAMES[i]
        local button = combatButtons[name]
        if button then
            local on = ns.char and ns.char.toggles and ns.char.toggles[name] ~= false
            button:SetText(ns.TOGGLE_LABEL[name] .. ": " .. (on and "On" or "Off"))
            button.rhSelected = on and true or false
            ns.UIPaint(button, button.rhSelected)
        end
    end
    if timingButton then
        timingButton:SetText(string.format("Interrupt timing: %g s", TIMINGS[TimingIndex()]))
    end
    if aoeButton then
        aoeButton:SetText("AoE at: " .. AOE_AT[AoeIndex()] .. " enemies")
    end
    if immuneButton then
        local on = ns.SkipImmune()
        immuneButton:SetText("Skip immune spells: " .. (on and "On" or "Off"))
        immuneButton.rhSelected = on
        ns.UIPaint(immuneButton, on)
    end
    for i = 1, #ns.COLOR_KINDS do
        local kind = ns.COLOR_KINDS[i][1]
        local swatch = swatches[kind]
        if swatch then
            local color = ns.KindColor(kind)
            swatch.tex:SetColorTexture(color[1], color[2], color[3], 1)
        end
    end
end

function ns.BuildSettingsPanel(parent)
    if host then return host end
    host = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    host:SetPoint("TOPLEFT", 16, -72)
    host:SetPoint("BOTTOMRIGHT", -16, 16)
    ns.UIInset(host)
    host:Hide()

    -- The controls sit in a scroll child, so the tab scrolls when the window is short.
    -- The note at the bottom stays fixed below the scroll area.
    local scroll = CreateFrame("ScrollFrame", "RotationHelperEvolveSettingsScroll", host, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -26, 44)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetHeight(940)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(_, width) content:SetWidth(width) end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local bar = _G[self:GetName() .. "ScrollBar"]
        if bar then bar:SetValue(bar:GetValue() - delta * 40) end
    end)

    local y = -46
    local function AddToggle(name)
        local info = TOGGLE_BY_NAME[name]
        if not info then return end
        local button = ns.UIButton(content, "", 190, function()
            ns.SetSetting(name, not ns.Setting(name))
            Apply()
        end)
        button:SetPoint("TOPLEFT", 14, y)
        local text = ns.UIFont(content, "OVERLAY", "GameFontDisableSmall")
        text:SetPoint("LEFT", button, "RIGHT", 10, 0)
        text:SetWidth(200)
        text:SetText(info[3])
        toggles[name] = button
        y = y - 32
    end

    local function AddCycle(hint, onClick)
        local button = ns.UIButton(content, "", 190, onClick)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetPoint("TOPLEFT", 14, y)
        local text = ns.UIFont(content, "OVERLAY", "GameFontDisableSmall")
        text:SetPoint("LEFT", button, "RIGHT", 10, 0)
        text:SetWidth(200)
        text:SetText(hint)
        y = y - 32
        return button
    end

    local function AddSection(titleText)
        local head = ns.UISection(content, titleText)
        head:SetPoint("TOPLEFT", 12, y - 6)
        head:SetWidth(410)
        y = y - 40
    end

    local evolveHead = ns.UISection(content, "Evolve 2-row HUD")
    evolveHead:SetPoint("TOPLEFT", 12, -12)
    evolveHead:SetWidth(410)

    AddToggle("bars")
    AddToggle("barsCombatOnly")
    nowSizeButton = AddCycle("Top row (Now) size. Right click smaller.", function(_, mouseButton)
        local index = NowSizeIndex()
        if mouseButton == "RightButton" then index = index - 1 else index = index + 1 end
        if index < 1 then index = #NOW_SIZES end
        if index > #NOW_SIZES then index = 1 end
        ns.SetSetting("nowIconSize", NOW_SIZES[index])
        Apply()
    end)
    cdSizeButton = AddCycle("Bottom row (CD/DoT) size. Set equal for uniform.", function(_, mouseButton)
        local index = CdSizeIndex()
        if mouseButton == "RightButton" then index = index - 1 else index = index + 1 end
        if index < 1 then index = #CD_SIZES end
        if index > #CD_SIZES then index = 1 end
        ns.SetSetting("cdIconSize", CD_SIZES[index])
        Apply()
    end)
    barCountButton = AddCycle("Max CD/DoT icons on the bottom row (3 to 7).", function(_, mouseButton)
        local index = BarCountIndex()
        if mouseButton == "RightButton" then index = index - 1 else index = index + 1 end
        if index < 1 then index = #BAR_COUNTS end
        if index > #BAR_COUNTS then index = 1 end
        ns.SetSetting("barCount", BAR_COUNTS[index])
        Apply()
    end)
    keyPosButton = AddCycle("Prominent centered keybind position on icons.", function()
        local cur = ns.Setting("barsKeyPos")
        ns.SetSetting("barsKeyPos", cur == "center" and "bottom" or "center")
        Apply()
    end)
    barAlphaButton = AddCycle("Opacity at 0% CD; fades up to 100% as ready.", function(_, mouseButton)
        local index = BarAlphaIndex()
        if mouseButton == "RightButton" then index = index - 1 else index = index + 1 end
        if index < 1 then index = #BAR_ALPHAS end
        if index > #BAR_ALPHAS then index = 1 end
        ns.SetSetting("barsMinAlpha", BAR_ALPHAS[index])
        Apply()
    end)
    bgAlphaButton = AddCycle("Dark backdrop behind the 2-row HUD (Off = transparent).", function(_, mouseButton)
        local index = BgAlphaIndex()
        if mouseButton == "RightButton" then index = index - 1 else index = index + 1 end
        if index < 1 then index = #BG_ALPHAS end
        if index > #BG_ALPHAS then index = 1 end
        ns.SetSetting("barsBgAlpha", BG_ALPHAS[index])
        Apply()
    end)
    gridStepButton = AddCycle("Unlock screen grid and snap spacing (Shift = free).", function(_, mouseButton)
        local index = GridStepIndex()
        if mouseButton == "RightButton" then index = index - 1 else index = index + 1 end
        if index < 1 then index = #GRID_STEPS end
        if index > #GRID_STEPS then index = 1 end
        ns.SetSetting("barsGridStep", GRID_STEPS[index])
        Apply()
    end)

    AddSection("Classic Rotation Helper")
    AddToggle("overlay")
    AddToggle("combatOnly")
    sizeButton = AddCycle("Classic overlay icon size. Right click smaller.", function(_, mouseButton)
        local index = SizeIndex()
        if mouseButton == "RightButton" then index = index - 1 else index = index + 1 end
        if index < 1 then index = #SIZES end
        if index > #SIZES then index = 1 end
        ns.SetSetting("size", SIZES[index])
        Apply()
    end)
    AddToggle("dual")

    AddSection("Shared display & position")
    AddToggle("locked")
    AddToggle("barGlow")
    AddToggle("keybindText")
    AddToggle("showSecond")
    AddToggle("showExtras")
    AddToggle("showText")

    previewButton = ns.UIButton(content, "Preview", 110, function()
        local wantOverlay = ns.Setting("overlay") ~= false
        local wantBars = ns.Setting("bars") ~= false
        if not wantOverlay and not wantBars then wantOverlay, wantBars = true, true end
        local on = false
        if wantOverlay and ns.OverlayPreview then on = ns.OverlayPreview() end
        if wantBars and ns.BarsPreview then
            if wantOverlay then ns.BarsPreview(on) else on = ns.BarsPreview() end
        elseif ns.BarsPreview then
            ns.BarsPreview(false)
        end
        ns.Print(on and "Preview for 12 seconds. Click Preview again to stop." or "Preview off.")
    end)
    previewButton:SetPoint("TOPLEFT", 14, y - 10)
    local reset = ns.UIButton(content, "Reset position", 110, function()
        if ns.OverlayResetPosition then ns.OverlayResetPosition() end
        if ns.BarsResetPosition then ns.BarsResetPosition() end
    end)
    reset:SetPoint("LEFT", previewButton, "RIGHT", 6, 0)
    local importOrig = ns.UIButton(content, "Import from RH", 130, function()
        if ns.ImportFromOriginal then ns.ImportFromOriginal() end
    end)
    importOrig:SetPoint("LEFT", reset, "RIGHT", 6, 0)

    local rightHead = ns.UISection(content, "Highlight colors")
    rightHead:SetPoint("TOPLEFT", 446, -12)
    rightHead:SetPoint("TOPRIGHT", -12, -12)

    local colorY = -46
    for i = 1, #ns.COLOR_KINDS do
        local kind, label = ns.COLOR_KINDS[i][1], ns.COLOR_KINDS[i][2]
        local text = ns.UIFont(content, "OVERLAY", "GameFontHighlight")
        text:SetPoint("TOPLEFT", 460, colorY - 3)
        text:SetText(label)
        local swatch = ns.UIButton(content, "", 90, function() OpenPicker(kind) end)
        swatch:SetPoint("TOPLEFT", 660, colorY)
        swatch.tex = swatch:CreateTexture(nil, "ARTWORK")
        swatch.tex:SetPoint("TOPLEFT", 3, -3)
        swatch.tex:SetPoint("BOTTOMRIGHT", -3, 3)
        swatch.tex:SetColorTexture(1, 1, 1, 1)
        swatches[kind] = swatch
        colorY = colorY - 32
    end
    local resetColors = ns.UIButton(content, "Reset colors", 110, function()
        ns.ResetKindColors()
        Apply()
    end)
    resetColors:SetPoint("TOPLEFT", 460, colorY - 10)

    local combatHeadY = colorY - 48
    local combatHead = ns.UISection(content, "Combat toggles")
    combatHead:SetPoint("TOPLEFT", 446, combatHeadY)
    combatHead:SetPoint("TOPRIGHT", -12, combatHeadY)

    local cy = combatHeadY - 40
    for i = 1, #ns.TOGGLE_NAMES do
        local name = ns.TOGGLE_NAMES[i]
        local button = ns.UIButton(content, "", 230, function() ns.FlipToggle(name) end)
        button:SetPoint("TOPLEFT", 460, cy)
        combatButtons[name] = button
        cy = cy - 32
    end
    timingButton = ns.UIButton(content, "", 230, function()
        local index = TimingIndex() + 1
        if index > #TIMINGS then index = 1 end
        ns.SetSetting("interruptTiming", TIMINGS[index])
        Apply()
    end)
    timingButton:SetPoint("TOPLEFT", 460, cy)
    cy = cy - 32
    aoeButton = ns.UIButton(content, "", 230, function(_, mouseButton)
        local index = AoeIndex()
        if mouseButton == "RightButton" then index = index - 1 else index = index + 1 end
        if index < 1 then index = #AOE_AT end
        if index > #AOE_AT then index = 1 end
        ns.SetSetting("aoeAt", AOE_AT[index])
        Apply()
    end)
    aoeButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    aoeButton:SetPoint("TOPLEFT", 460, cy)
    cy = cy - 32
    immuneButton = ns.UIButton(content, "", 230, function()
        ns.SetSetting("skipImmune", not ns.SkipImmune())
        Apply()
    end)
    immuneButton:SetPoint("TOPLEFT", 460, cy)
    local timingHint = ns.UIFont(content, "OVERLAY", "GameFontDisableSmall")
    timingHint:SetPoint("TOPLEFT", 460, cy - 30)
    timingHint:SetWidth(400)
    timingHint:SetJustifyV("TOP")
    timingHint:SetText("An interrupt is shown once the enemy cast has this much time or less left. AoE auto starts at the enemy count on the button above (click for more, right click for fewer). /rhe aoe still forces AoE on or off. Skip immune hides the spells a monster ignores, found by the name on its nameplate (/rhe immune shows what is known). Cooldowns come back on by themselves during Bloodlust-type effects you cast. Each toggle also has a key under Key Bindings, Rotation Helper Evolve.")

    content:SetHeight(math.max(860, math.abs(y) + 60, math.abs(cy - 160)))

    local note = ns.UIFont(host, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 14, 12)
    note:SetPoint("BOTTOMRIGHT", -14, 12)
    note:SetText("Each colour is used for Evolve HUD, Classic overlay and action bar glow. /rhe test shows bar glow, /rhe bars switches Evolve HUD, /rhe icons switches Classic overlay.")
    host.note = note

    ns.RefreshSettingsPanel()
    return host
end
