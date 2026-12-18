local _, ns = ...

local ui = {}
ns.ui = ui

local function Font(parent, layer, template)
    local text = parent:CreateFontString(nil, layer or "OVERLAY", template or "GameFontHighlight")
    text:SetJustifyH("LEFT")
    text:SetJustifyV("MIDDLE")
    return text
end

local GOLD = { 0.8, 0.63, 0.3 }

local FLAT = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false, edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local PANEL = "Interface\\AddOns\\RotationHelperEvolve\\Textures\\panel"
local MARK = "Interface\\AddOns\\RotationHelperEvolve\\Textures\\mark"

local WINDOW = {
    bgFile = PANEL,
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, tileSize = 384, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local INSET = {
    bgFile = PANEL,
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false, tileSize = 384, edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function PaintFlat(button, selected, hover)
    if not button.SetBackdropBorderColor then return end
    if selected then
        button:SetBackdropColor(0.25, 0.18, 0.05, 1)
        button:SetBackdropBorderColor(1, 0.82, 0.2, 1)
        if button.label then button.label:SetTextColor(1, 0.82, 0.2) end
    elseif hover then
        button:SetBackdropColor(0.15, 0.12, 0.08, 1)
        button:SetBackdropBorderColor(0.95, 0.78, 0.35, 1)
        if button.label then button.label:SetTextColor(1, 0.92, 0.7) end
    else
        button:SetBackdropColor(0.09, 0.08, 0.06, 1)
        button:SetBackdropBorderColor(0.45, 0.37, 0.2, 1)
        if button.label then button.label:SetTextColor(0.85, 0.82, 0.74) end
    end
    if button.icon then button.icon:SetVertexColor(1, 1, 1) end
end

local function Button(parent, label, width, click)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width, 20)
    if button.SetBackdrop then button:SetBackdrop(FLAT) end
    local shine = button:CreateTexture(nil, "ARTWORK")
    shine:SetPoint("TOPLEFT", 1, -1)
    shine:SetPoint("TOPRIGHT", -1, -1)
    shine:SetHeight(1)
    shine:SetColorTexture(1, 0.9, 0.6, 0.12)
    local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER", 0, 0)
    text:SetText(label)
    button.label = text
    button.SetText = function(self, value) self.label:SetText(value) end
    button.GetText = function(self) return self.label:GetText() end
    PaintFlat(button, false)
    button:SetScript("OnClick", click)
    button:SetScript("OnEnter", function(self) PaintFlat(self, self.rhSelected, true) end)
    button:SetScript("OnLeave", function(self) PaintFlat(self, self.rhSelected) end)
    return button
end

local function Backdrop(frame)
    if not frame.SetBackdrop then return end
    pcall(frame.SetBackdrop, frame, WINDOW)
    pcall(frame.SetBackdropColor, frame, 1, 1, 1, 1)
    pcall(frame.SetBackdropBorderColor, frame, GOLD[1], GOLD[2], GOLD[3], 1)
    if frame.rhMark or not frame.CreateTexture then return end
    local mark = frame:CreateTexture(nil, "ARTWORK")
    if not mark then return end
    mark:SetTexture(MARK)
    mark:SetAlpha(0.4)
    local side = 220
    local w, h = frame:GetWidth(), frame:GetHeight()
    if w and h and w > 40 and h > 40 then side = math.min(w, h) * 0.42 end
    mark:SetSize(side, side)
    mark:SetPoint("BOTTOMRIGHT", -18, 16)
    frame.rhMark = mark
end

local function Inset(frame)
    if not frame.SetBackdrop then return end
    pcall(frame.SetBackdrop, frame, INSET)
    pcall(frame.SetBackdropColor, frame, 0.82, 0.78, 0.72, 1)
    pcall(frame.SetBackdropBorderColor, frame, 0.32, 0.25, 0.14, 1)
end

local function TitleBar(frame, text)
    local bar = frame:CreateTexture(nil, "BORDER")
    bar:SetPoint("TOPLEFT", 4, -4)
    bar:SetPoint("TOPRIGHT", -4, -4)
    bar:SetHeight(22)
    bar:SetColorTexture(0.12, 0.095, 0.065, 1)
    local rule = frame:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
    rule:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, 0)
    rule:SetHeight(1)
    rule:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOPLEFT", 56, -9)
    title:SetPoint("TOPRIGHT", -32, -9)
    title:SetJustifyH("CENTER")
    title:SetText(text or "")
    return title
end

local function Portrait(frame, size)
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetSize(size, size)
    holder:SetPoint("TOPLEFT", -10, 10)
    holder:SetFrameLevel(frame:GetFrameLevel() + 6)
    local back = holder:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("CENTER")
    back:SetSize(size, size)
    back:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    back:SetVertexColor(0, 0, 0, 1)
    local tex = holder:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("CENTER")
    tex:SetSize(size - 6, size - 6)
    if ns.AttachGoldRing then ns.AttachGoldRing(tex, size + 12) end
    return tex
end

ns.UIFont = Font
ns.UIButton = Button
ns.UIBackdrop = Backdrop
ns.UIInset = Inset
ns.UITitle = TitleBar
ns.UIPortrait = Portrait
ns.UIPaint = PaintFlat

function ns.UINativeInset(frame)
    local ok, inset = pcall(CreateFrame, "Frame", nil, frame, "InsetFrameTemplate")
    if ok and type(inset) == "table" then
        inset:SetAllPoints(frame)
        inset:SetFrameLevel(math.max((frame:GetFrameLevel() or 1) - 1, 0))
        if inset.EnableMouse then pcall(inset.EnableMouse, inset, false) end
        return inset
    end
    Inset(frame)
    return nil
end

function ns.UINativeButton(parent, label, width, height, click)
    local ok, btn = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
    if ok and type(btn) == "table" and type(btn.SetText) == "function" then
        btn:SetSize(width or 96, height or 22)
        btn:SetText(label or "")
        if click then btn:SetScript("OnClick", click) end
        btn.rhNative = true
        return btn
    end
    if ok and type(btn) == "table" and btn.Hide then btn:Hide() end
    local fallback = Button(parent, label or "", width or 96, click)
    if height then fallback:SetHeight(height) end
    return fallback
end

function ns.UINativeWindow(host, titleText, portraitTex)
    local ok, chrome = pcall(CreateFrame, "Frame", nil, host, "PortraitFrameTemplateNoCloseButton")
    if ok and type(chrome) == "table" then
        local level = host:GetFrameLevel() or 1
        chrome:SetAllPoints(host)
        chrome:SetFrameLevel(math.max(level - 1, 0))
        if chrome.EnableMouse then pcall(chrome.EnableMouse, chrome, false) end
        local function setTitle(_, text)
            if type(chrome.SetTitle) == "function" then
                pcall(chrome.SetTitle, chrome, text or "")
            else
                local title = (chrome.TitleContainer and chrome.TitleContainer.TitleText) or chrome.TitleText
                if title and title.SetText then title:SetText(text or "") end
            end
        end
        local function setPortrait(_, tex)
            if not tex then return end
            if type(chrome.SetPortraitToAsset) == "function" then
                pcall(chrome.SetPortraitToAsset, chrome, tex)
            else
                local p = (chrome.PortraitContainer and chrome.PortraitContainer.portrait) or chrome.portrait
                if p and p.SetTexture then p:SetTexture(tex) end
            end
        end
        setTitle(nil, titleText)
        setPortrait(nil, portraitTex)
        local close
        for _, tpl in ipairs({ "UIPanelCloseButtonNoScripts", "UIPanelCloseButton" }) do
            local cOk, btn = pcall(CreateFrame, "Button", nil, host, tpl)
            if cOk and type(btn) == "table" then
                btn:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
                btn:SetFrameLevel(math.max(level + 10, 600))
                btn:SetScript("OnClick", function() host:Hide() end)
                close = btn
                break
            end
        end
        return {
            frame = chrome,
            close = close,
            SetTitle = setTitle,
            SetPortrait = setPortrait,
        }
    end
    if ok and type(chrome) == "table" and chrome.Hide then chrome:Hide() end
    Backdrop(host)
    local titleFs = TitleBar(host, titleText or "")
    local portrait = Portrait(host, 52)
    if portrait and portraitTex then portrait:SetTexture(portraitTex) end
    local close = CreateFrame("Button", nil, host, "UIPanelCloseButton")
    close:SetPoint("CENTER", host, "TOPRIGHT", -16, -15)
    close:SetScript("OnClick", function() host:Hide() end)
    return {
        frame = host,
        close = close,
        SetTitle = function(_, text)
            if titleFs and titleFs.SetText then titleFs:SetText(text or "") end
        end,
        SetPortrait = function(_, tex)
            if portrait and portrait.SetTexture and tex then portrait:SetTexture(tex) end
        end,
    }
end

function ns.SetTooltip(widget, title, body)
    if not widget then return end
    local function onEnter(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(title or "", 1, 0.82, 0.2)
        if body and body ~= "" then
            GameTooltip:AddLine(body, 0.9, 0.9, 0.9, true)
        end
        GameTooltip:Show()
    end
    local function onLeave()
        if GameTooltip then GameTooltip:Hide() end
    end
    if widget.HookScript then
        pcall(widget.HookScript, widget, "OnEnter", onEnter)
        pcall(widget.HookScript, widget, "OnLeave", onLeave)
    else
        widget:SetScript("OnEnter", onEnter)
        widget:SetScript("OnLeave", onLeave)
    end
end

-- /rh power: what the client gives us right now, and why each early step passes or fails.
function ns.PrintPowerCheck()
    ns.Print("Power check. In combat: " .. tostring(ns.InCombat()))
    local tokens = { "RAGE", "ENERGY", "MANA", "COMBO_POINTS" }
    for i = 1, #tokens do
        local token = tokens[i]
        local okRaw, raw = ns.Call(function() return ns.RawPower and ns.RawPower(token) end)
        local shown = ns.V(raw)
        ns.Print(string.format("  %s: client=%s (%s), used=%s",
            token,
            tostring(okRaw and shown),
            type(raw),
            tostring(ns.Power and ns.Power(token))))
    end
    local class = ns.Class()
    local rotation = ns.ActiveRotation()
    local list = ns.StepsFor and ns.StepsFor(class, rotation)
    if not list then
        ns.Print("No rotation steps for " .. tostring(class) .. " / " .. tostring(rotation))
        return
    end
    local first, _, ctx = ns.Suggest()
    local rendLeft = ns.DebuffRemain and ns.DebuffRemain("Rend")
    local clapLeft = ns.DebuffRemain and ns.DebuffRemain("Thunder Clap")
    ns.Print(string.format("Now: suggestion=%s, enemy=%s, friend=%s, buffMode=%s, rendLeft=%s, thunderLeft=%s",
        tostring(first and first.name or "none"),
        tostring(ctx and ctx.enemy or "none"),
        tostring(ctx and ctx.friend or "none"),
        tostring(ctx and ctx.buffMode or false),
        tostring(rendLeft),
        tostring(clapLeft)))
    local steps = ns.FlatSteps(list)
    ns.Print(string.format("Rotation %s, level %s, aoe=%s, rage=%s, steps in order:",
        tostring(rotation), tostring(ctx and ctx.level), tostring(ctx and ctx.aoe), tostring(ctx and ctx.rage)))
    for i = 1, #steps do
        local step = steps[i]
        if step.spell and not step.macro and ns.ExplainStep then
            local ok, reason = ns.ExplainStep(step, ctx)
            ns.Print(string.format("  %d. %s%s -> %s", i, step.spell,
                step.mode and (" [" .. step.mode .. "]") or "",
                ok and "MATCH" or ("no: " .. tostring(reason))))
        end
    end
end

function ns.PrintStatus()
    local class = ns.Class()
    local spec = ns.Spec()
    local specName = ns.SPEC_NAMES[ns.ActiveRotation() or spec] or "?"
    local rotName = ns.ActiveRotationLabel and ns.ActiveRotationLabel() or specName
    ns.Print(string.format(
        "%s, talents %s, spec %s (%s).",
        ns.CLASS_NAMES[class] or "?",
        ns.PointText(),
        specName,
        rotName
    ))
    if not ns.NameplatesOn() then
        ns.Print("Enemy nameplates are off, so AoE counts only your target. Turn on Show Enemy Nameplates and Show All Nameplates.")
    end
    ns.Print("Nearby enemies: " .. ns.EnemyCount() .. ".")
    local first, _, ctx = ns.Suggest()
    if first and first.reason == "Buff" then
        ns.Print("Buff: " .. first.name .. " for " .. ((ctx and ctx.buffName) or "target"))
    else
        ns.Print(first and ("Next spell: " .. first.name) or "No suggestion. Target an enemy or enter combat.")
    end
    local missing = ns.Unresolved(class, ns.ActiveRotation())
    if #missing > 0 then
        ns.Print("Unrecognized spells: " .. table.concat(missing, ", "))
        ns.Print("Hover that spell in the spellbook and type /rhe bind English Name")
    else
        ns.Print("Every spell in this rotation was recognized.")
    end
end

function ns.Tick()
    if not ui.ready or not ns.char then return end
    if ns.InvalidateAuras then ns.InvalidateAuras() end
    if ns.state and ns.state.glowTestUntil then
        if GetTime() < ns.state.glowTestUntil then return end
        ns.state.glowTestUntil = nil
    end
    if not ns.char.enabled or ns.Dead() or (ns.Mounted() and not ns.InCombat()) then
        ns.ClearGlows()
        if ns.BarsUpdate then ns.BarsUpdate(nil) end
        if ns.Broadcast then ns.Broadcast(nil, nil, nil) end
        return
    end
    local first, second, ctx = ns.Suggest()
    if ctx and ns.Situations then ctx.situations = ns.Situations(ctx) end
    if ctx and ns.StanceSuggest then
        local aura = ns.StanceSuggest()
        -- Skip duplicating it when the main suggestion is the same aura, so the glow does not flicker,
        -- but still tag first as a stance/aura reminder for the out-of-combat HUD filter.
        if aura then
            if first and first.spellId == aura.spellId then
                first.isStance = true
            else
                ctx.situations = ctx.situations or {}
                table.insert(ctx.situations, 1, aura)
            end
        end
    end
    if ctx and ctx.side then
        ctx.situations = ctx.situations or {}
        for i = 1, #ctx.side do
            local side = ctx.side[i]
            if not (first and first.spellId == side.spellId) then
                ctx.situations[#ctx.situations + 1] = side
            end
        end
    end
    local active = (ctx and (ctx.buffMode or ctx.buffReady)) or ns.InCombat() or (ctx and ctx.enemy) or (ctx and ctx.role == "healer" and ctx.friend)
    local glows = {}
    if active and first then
        glows[#glows + 1] = {
            spellId = first.spellId,
            name = first.name,
            macro = first.macro,
            color = first.color,
            reason = first.reason,
        }
    end
    local extra = ctx and ctx.situations or {}
    for i = 1, #extra do glows[#glows + 1] = extra[i] end
    local shownFirst = active and first or nil
    local shownSecond = active and second or nil
    if ns.BarsUpdate then
        local relaxTarget = not ns.InCombat() and not (ctx and ctx.enemy) and not (ctx and ctx.role == "healer" and ctx.friend)
        local cdCount = tonumber(ns.Setting("barCount")) or 5
        local barExtras = ns.Setting("showExtras") ~= false and extra or nil
        local grid = ns.GridData and ns.GridData(5, cdCount, ctx, first, second, barExtras, relaxTarget) or { top = {}, bottom = {} }
        ns.BarsUpdate(grid)
        if ns.DebugTick then ns.DebugTick(first, second, ctx, grid) end
    end
    if ns.Broadcast then ns.Broadcast(shownFirst, shownSecond, nil) end
    if #glows == 0 then
        ns.ClearGlows()
        return
    end
    ns.GlowMany(glows)
end

function ns.BuildUI()
    if ui.ready then return end
    ui.ready = true
    ns.BuildMinimapButton()
    ns.Tick()
end

function ns.ToggleMain()
    if ns.ToggleOptions then
        ns.ToggleOptions()
    elseif ns.ShowOptions then
        ns.ShowOptions()
    end
end

function ns.BuildMinimapButton()
    if ui.minimap or not Minimap then return end
    local button = CreateFrame("Button", "RotationHelperEvolveMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("TOPLEFT", 7, -5)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    icon:SetTexture("Interface\\Icons\\Spell_Holy_SealOfMight")
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    local function PlaceMinimap()
        local angle = math.rad(ns.char.minimapAngle or 220)
        local radius = (Minimap:GetWidth() / 2) + 8
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
    end
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            cx, cy = cx / scale, cy / scale
            ns.char.minimapAngle = math.deg(math.atan2(cy - my, cx - mx))
            PlaceMinimap()
        end)
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnClick", function(_, which)
        if which == "RightButton" then
            local locked = not ns.Setting("locked")
            ns.SetSetting("locked", locked)
            if ns.BarsRefresh then ns.BarsRefresh() end
            if ns.RefreshSettingsPanel then ns.RefreshSettingsPanel() end
            if ns.Tick then ns.Tick(true) end
            ns.Print(locked and "HUD locked." or "HUD unlocked — drag to move (grid snap active, Shift = free).")
        else
            ns.ToggleMain()
        end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Rotation Helper Evolve", 1, 0.82, 0.2)
        GameTooltip:AddLine("Left click: open Rotation Helper Evolve.", 1, 1, 1, true)
        GameTooltip:AddLine("Right click: lock or unlock HUD position.", 1, 1, 1, true)
        GameTooltip:AddLine("Drag to move around the minimap.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    PlaceMinimap()
    ui.minimap = button
end

function ns.ShowUrl(title, url)
    StaticPopupDialogs.ROTATIONHELPEREVOLVE_URL = StaticPopupDialogs.ROTATIONHELPEREVOLVE_URL or {
        text = "Copy the guide URL: %s",
        button1 = "Close",
        hasEditBox = true,
        editBoxWidth = 320,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
        OnShow = function(self, data)
            self.EditBox:SetText(data or "")
            self.EditBox:HighlightText()
            self.EditBox:SetFocus()
        end,
    }
    StaticPopup_Show("ROTATIONHELPEREVOLVE_URL", title, nil, url)
end

function ns.ToggleBuilds()
    if ns.ToggleMetaBuilds then
        ns.ToggleMetaBuilds()
    elseif ns.ShowMetaBuilds then
        ns.ShowMetaBuilds()
    end
end
