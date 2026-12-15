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

-- The window is refreshed every tick. Setting the same text or texture again
-- is wasted work, so a value is only pushed to the widget when it changes.
local function Say(fs, text)
    if fs.rhText == text then return end
    fs.rhText = text
    fs:SetText(text)
end

local function SetIcon(tex, path)
    if tex.rhIcon == path then return end
    tex.rhIcon = path
    tex:SetTexture(path)
end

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

local function SectionBar(parent, text)
    local bar = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    bar:SetHeight(22)
    if bar.SetBackdrop then
        pcall(bar.SetBackdrop, bar, FLAT)
        pcall(bar.SetBackdropColor, bar, 0.2, 0.15, 0.09, 1)
        pcall(bar.SetBackdropBorderColor, bar, 0.55, 0.43, 0.22, 1)
    end
    local label = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("CENTER", 0, 0)
    label:SetText(text)
    return bar
end

ns.UISection = SectionBar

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
    local variant, variantName = ns.Variant()
    local specName = ns.SPEC_NAMES[ns.ActiveRotation() or spec] or "?"
    ns.Print(string.format(
        "%s, talents %s, spec %s%s.",
        ns.CLASS_NAMES[class] or "?",
        ns.PointText(),
        specName,
        variantName and (" / " .. variantName) or ""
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
    local missing = ns.Unresolved(class, ns.ActiveRotation(), variant)
    if #missing > 0 then
        ns.Print("Unrecognized spells: " .. table.concat(missing, ", "))
        ns.Print("Hover that spell in the spellbook and type /rhe bind English Name")
    else
        ns.Print("Every spell in this rotation was recognized.")
    end
end

function ns.Tick()
    if not ui.frame or not ns.char then return end
    if ns.InvalidateAuras then ns.InvalidateAuras() end
    if ns.state and ns.state.glowTestUntil then
        if GetTime() < ns.state.glowTestUntil then return end
        ns.state.glowTestUntil = nil
    end
    if not ns.char.enabled or ns.Dead() or (ns.Mounted() and not ns.InCombat()) then
        ns.ClearGlows()
        if ns.OverlayUpdate then ns.OverlayUpdate(nil, nil, nil) end
        if ns.BarsUpdate then ns.BarsUpdate(nil) end
        if ns.Broadcast then ns.Broadcast(nil, nil, nil) end
        if not ns.char.enabled then ui:Idle("Disabled")
        elseif ns.Dead() then ui:Idle("Dead")
        else ui:Idle("Mounted") end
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
    ui:Refresh(first, second, ctx, active)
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
    -- Dual shows the AoE pick as one more icon. Not while a buff is the suggestion.
    local aoePick
    if shownFirst and not (ctx and ctx.buffMode) and ns.Setting("dual") and ns.AoePick then
        aoePick = ns.AoePick()
    end
    if ns.OverlayUpdate then ns.OverlayUpdate(shownFirst, shownSecond, extra, aoePick) end
    if ns.BarsUpdate then
        local relaxTarget = not ns.InCombat() and not (ctx and ctx.enemy) and not (ctx and ctx.role == "healer" and ctx.friend)
        local cdCount = tonumber(ns.Setting("barCount")) or 5
        local barExtras = ns.Setting("showExtras") ~= false and extra or nil
        local grid = ns.GridData and ns.GridData(5, cdCount, ctx, first, second, barExtras, relaxTarget) or { top = {}, bottom = {} }
        ns.BarsUpdate(grid)
    end
    if ns.Broadcast then ns.Broadcast(shownFirst, shownSecond, aoePick) end
    if ui.note then
        local bits = {}
        for i = 1, #extra do
            bits[#bits + 1] = (extra[i].reason or "Now") .. ": " .. extra[i].name
        end
        Say(ui.note, table.concat(bits, "   ·   "))
    end
    if #glows == 0 then
        ns.ClearGlows()
        return
    end
    local count = ns.GlowMany(glows)
    if active and first and count == 0 and ui.next then
        local follow = ui.next:GetText()
        if follow and follow ~= "" then
            Say(ui.next, follow .. "  ·  not on a bar")
        else
            Say(ui.next, "That spell is not on an action bar")
        end
    end
end

function ui:Idle(reason)
    if self.title then Say(self.title, reason or "Out of combat") end
    if self.next then Say(self.next, "Target an enemy or an ally.") end
    if self.icon then SetIcon(self.icon, "Interface\\Icons\\INV_Misc_QuestionMark") end
    if self.note then Say(self.note, "") end
end

function ui:Refresh(first, second, ctx, active)
    local specName = ns.SPEC_NAMES[ctx.rotation or ctx.spec] or "—"
    local _, variantName = ns.Variant()
    local mode = ctx.aoe and "AoE" or "single target"
    Say(self.meta, string.format("%s · %s · %s", specName, variantName or ns.PointText(), mode))
    local aoeLabel = ns.char.aoe == "on" and "AoE: yes" or (ns.char.aoe == "off" and "AoE: no" or "AoE: auto")
    if self.rotationButton then
        local key = ns.ActiveRotation and ns.ActiveRotation()
        local name = (key and ns.SPEC_NAMES and ns.SPEC_NAMES[key]) or key or "—"
        self.rotationButton:SetText(name)
    end
    if self.aoeButton then self.aoeButton:SetText(aoeLabel) end
    local role = ns.char.role or "auto"
    if self.roleButton then self.roleButton:SetText("Role: " .. role) end
    if not active then
        self:Idle("Out of combat")
        Say(self.meta, string.format("%s · %s · %s", specName, variantName or ns.PointText(), mode))
        return
    end
    if ctx.buffReady and not first and not ctx.enemy and ctx.role ~= "healer" then
        Say(self.title, "Buffs are up")
        Say(self.next, "Target an enemy to see the next spell.")
        SetIcon(self.icon, "Interface\\Icons\\INV_Misc_QuestionMark")
        return
    end
    if not first then
        Say(self.title, "Wait")
        Say(self.next, "Waiting on a resource or a cooldown.")
        SetIcon(self.icon, "Interface\\Icons\\INV_Misc_QuestionMark")
        return
    end
    if ctx.buffMode then
        Say(self.title, "Buff: " .. first.name)
        local follow = "for " .. (first.forName or ctx.buffName or "target")
        if second then
            if second.forName and second.forName ~= (first.forName or ctx.buffName) then
                follow = follow .. "   ·   Next: " .. second.name .. " for " .. second.forName
            else
                follow = follow .. "   ·   Next: " .. second.name
            end
        end
        Say(self.next, follow)
    else
        Say(self.title, (first.reason and (first.reason .. ": ") or "") .. first.name)
        Say(self.next, second and ("Next: " .. second.name) or "")
    end
    local icon
    if first.macro and ns.MacroIndex and type(GetMacroInfo) == "function" then
        local index = ns.MacroIndex(first.macro)
        if index > 0 then
            local infoOk, _, texture = ns.Call(GetMacroInfo, index)
            icon = infoOk and ns.V(texture) or nil
        end
    end
    if not icon and ns.SpellIcon then icon = ns.SpellIcon(first.spellId) end
    SetIcon(self.icon, icon or "Interface\\Icons\\INV_Misc_QuestionMark")
end

local function Place(frame, point)
    frame:ClearAllPoints()
    if type(point) == "table" then
        frame:SetPoint(point[1] or "CENTER", UIParent, point[2] or "CENTER", point[3] or 0, point[4] or 0)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 280, -160)
    end
end

function ns.BuildUI()
    if ui.frame then return end
    local frame = CreateFrame("Frame", "RotationHelperEvolveFrame", UIParent, "BackdropTemplate")
    frame:SetSize(420, 118)
    Place(frame, ns.char.point)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if not ns.char.locked then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        ns.char.point = { point, relative, x, y }
    end)
    Backdrop(frame)
    ui.frame = frame
    local heading = TitleBar(frame, "Rotation Helper Evolve")
    local portrait = Portrait(frame, 46)
    local function PaintPortrait()
        if SetPortraitTexture then pcall(SetPortraitTexture, portrait, "player") end
    end
    PaintPortrait()
    frame:HookScript("OnShow", PaintPortrait)
    frame:RegisterEvent("UNIT_PORTRAIT_UPDATE")
    frame:SetScript("OnEvent", function(_, _, unit)
        if unit == "player" then PaintPortrait() end
    end)

    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(32, 32)
    icon:SetPoint("TOPLEFT", 56, -38)
    icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    ui.icon = icon
    if ns.AttachGoldRing then ns.AttachGoldRing(icon, 42) end

    ui.title = Font(frame, "OVERLAY", "GameFontNormalLarge")
    ui.title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 14, -2)
    ui.title:SetPoint("RIGHT", frame, "RIGHT", -28, 0)
    ui.title:SetText("Rotation Helper Evolve")

    ui.meta = Font(frame, "OVERLAY", "GameFontHighlightSmall")
    ui.meta:SetPoint("TOPLEFT", ui.title, "BOTTOMLEFT", 0, -2)
    ui.meta:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
    ui.meta:SetText("Loading...")

    ui.next = Font(frame, "OVERLAY", "GameFontDisableSmall")
    ui.next:SetPoint("TOPLEFT", ui.meta, "BOTTOMLEFT", 0, -1)
    ui.next:SetPoint("RIGHT", frame, "RIGHT", -8, 0)

    ui.note = Font(frame, "OVERLAY", "GameFontHighlightSmall")
    ui.note:SetPoint("BOTTOMLEFT", 12, 30)
    Say(ui.note, "")

    ui.rotationButton = Button(frame, "Rotation", 108, function()
        if ns.CycleRotation then ns.CycleRotation() end
        ns.Tick()
    end)
    ui.rotationButton:SetPoint("BOTTOMLEFT", 10, 8)
    ui.rotationButton:SetScript("OnEnter", function(self)
        PaintFlat(self, self.rhSelected, true)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Rotation", 1, 0.82, 0.2)
        GameTooltip:AddLine("Click to switch to the next spec rotation.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    ui.rotationButton:SetScript("OnLeave", function(self)
        PaintFlat(self, self.rhSelected)
        GameTooltip:Hide()
    end)

    ui.aoeButton = Button(frame, "AoE: auto", 74, function()
        if ns.char.aoe == "auto" then ns.char.aoe = "on"
        elseif ns.char.aoe == "on" then ns.char.aoe = "off"
        else ns.char.aoe = "auto" end
        ns.Tick()
    end)
    ui.aoeButton:SetPoint("LEFT", ui.rotationButton, "RIGHT", 4, 0)

    ui.roleButton = Button(frame, "Role: auto", 82, function()
        local order = { nil, "dps", "tank", "healer" }
        local nextRole = "dps"
        for i = 1, #order do
            if ns.char.role == order[i] then
                nextRole = order[i + 1]
                break
            end
        end
        ns.char.role = nextRole
        ns.Tick()
    end)
    ui.roleButton:SetPoint("LEFT", ui.aoeButton, "RIGHT", 4, 0)

    ui.variantButton = Button(frame, "Variant", 62, function()
        ns.CycleVariant()
        ns.Tick()
    end)
    ui.variantButton:SetPoint("LEFT", ui.roleButton, "RIGHT", 4, 0)

    ui.buildButton = Button(frame, "Builds", 56, function()
        ns.ToggleBuilds()
    end)
    ui.buildButton:SetPoint("LEFT", ui.variantButton, "RIGHT", 4, 0)

    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetText("Rotation Helper Evolve", 1, 0.82, 0.2)
        GameTooltip:AddLine("Drag the window with the left mouse button. /rhe lock locks it.", 1, 1, 1, true)
        GameTooltip:AddLine("The first button switches the spec rotation.", 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine("AoE auto turns on at the enemy count set in Settings.", 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine("/rhe status lists spells the addon could not recognize.", 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine("The minimap button opens this window. Closing it does not stop the glow.", 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("CENTER", frame, "TOPRIGHT", -16, -15)
    close:SetScript("OnClick", function()
        ns.char.frameShown = false
        frame:Hide()
    end)

    local gear = CreateFrame("Button", nil, frame, "BackdropTemplate")
    gear:SetSize(20, 20)
    gear:SetPoint("RIGHT", close, "LEFT", 4, 0)
    gear:SetFrameLevel((close:GetFrameLevel() or frame:GetFrameLevel()) + 2)
    if gear.SetBackdrop then gear:SetBackdrop(FLAT) end
    pcall(gear.SetBackdropColor, gear, 0.09, 0.08, 0.06, 1)
    pcall(gear.SetBackdropBorderColor, gear, GOLD[1], GOLD[2], GOLD[3], 1)
    local gearIcon = gear:CreateTexture(nil, "ARTWORK")
    gearIcon:SetSize(14, 14)
    gearIcon:SetPoint("CENTER")
    gearIcon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
    gearIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local gearGlow = gear:CreateTexture(nil, "HIGHLIGHT")
    gearGlow:SetPoint("TOPLEFT", 1, -1)
    gearGlow:SetPoint("BOTTOMRIGHT", -1, 1)
    gearGlow:SetColorTexture(1, 0.82, 0.2, 0.18)
    gear:SetScript("OnClick", function()
        if ns.ShowOptions then ns.ShowOptions() end
    end)
    gear:SetScript("OnEnter", function(self)
        pcall(self.SetBackdropBorderColor, self, 1, 0.82, 0.2, 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Options", 1, 0.82, 0.2)
        GameTooltip:Show()
    end)
    gear:SetScript("OnLeave", function(self)
        pcall(self.SetBackdropBorderColor, self, GOLD[1], GOLD[2], GOLD[3], 1)
        GameTooltip:Hide()
    end)
    heading:SetPoint("TOPRIGHT", gear, "TOPLEFT", -6, -4)
    local reveal = false
    frame:SetScript("OnHide", function()
        if reveal then ns.char.frameShown = false end
    end)
    if ns.char.frameShown then frame:Show() else frame:Hide() end
    reveal = true

    ns.BuildMinimapButton()
    ns.BuildBuildsWindow()
    ns.Tick()
end

function ns.ToggleMain()
    if not ui.frame then return end
    if ui.frame:IsShown() then
        ns.char.frameShown = false
        ui.frame:Hide()
    else
        ns.char.frameShown = true
        ui.frame:Show()
        ns.Tick()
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
        if which == "RightButton" then ns.ToggleBuilds()
        elseif IsControlKeyDown and IsControlKeyDown() and ns.ShowOptions then ns.ShowOptions()
        else ns.ToggleMain() end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Rotation Helper Evolve", 1, 0.82, 0.2)
        GameTooltip:AddLine("Left click: show or hide the window.", 1, 1, 1, true)
        GameTooltip:AddLine("Ctrl + left click: open settings.", 1, 1, 1, true)
        GameTooltip:AddLine("Right click: talent builds.", 1, 1, 1, true)
        GameTooltip:AddLine("Drag to move around the minimap.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    PlaceMinimap()
    ui.minimap = button
end

function ns.BuildBuildsWindow()
    local frame = CreateFrame("Frame", "RotationHelperEvolveBuilds", UIParent, "BackdropTemplate")
    frame:SetSize(860, 720)
    Place(frame, ns.char.buildPoint)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        ns.char.buildPoint = { point, relative, x, y }
    end)
    Backdrop(frame)
    frame:Hide()
    ui.builds = frame

    ui.buildTitle = TitleBar(frame, "Recommended builds")
    local portrait = Portrait(frame, 52)
    portrait:SetTexture("Interface\\Icons\\INV_Misc_Book_09")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("CENTER", frame, "TOPRIGHT", -16, -15)
    close:SetScript("OnClick", function() frame:Hide() end)
    if UISpecialFrames then
        local listed = false
        for i = 1, #UISpecialFrames do
            if UISpecialFrames[i] == "RotationHelperEvolveBuilds" then
                listed = true
                break
            end
        end
        if not listed then UISpecialFrames[#UISpecialFrames + 1] = "RotationHelperEvolveBuilds" end
    end

    local specs = CreateFrame("Frame", nil, frame)
    specs:SetPoint("TOPLEFT", 52, -36)
    specs:SetPoint("TOPRIGHT", -12, -36)
    specs:SetHeight(22)
    ui.specPicks = specs

    local picks = CreateFrame("Frame", nil, frame)
    picks:SetPoint("TOPLEFT", specs, "BOTTOMLEFT", 0, -4)
    picks:SetPoint("TOPRIGHT", specs, "BOTTOMRIGHT", 0, -4)
    picks:SetHeight(22)
    ui.buildPicks = picks

    local host = CreateFrame("Frame", nil, frame)
    host:SetPoint("TOP", picks, "BOTTOM", 0, -8)
    host:SetPoint("LEFT", frame, "LEFT", 12, 0)
    host:SetPoint("BOTTOMRIGHT", -12, 214)
    ui.treeHost = host

    local orderBox = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    orderBox:SetPoint("BOTTOMLEFT", 10, 32)
    orderBox:SetPoint("BOTTOMRIGHT", -10, 32)
    orderBox:SetHeight(174)
    Inset(orderBox)
    local orderTitle = SectionBar(orderBox, "Talents order")
    orderTitle:SetPoint("TOPLEFT", 6, -6)
    orderTitle:SetPoint("TOPRIGHT", -6, -6)
    local scroll = CreateFrame("ScrollFrame", "RotationHelperEvolveTalentOrderScroll", orderBox, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -34)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(780, 40)
    scroll:SetScrollChild(child)
    local orderText = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    orderText:SetPoint("TOPLEFT", 2, -2)
    orderText:SetWidth(760)
    orderText:SetJustifyH("LEFT")
    orderText:SetJustifyV("TOP")
    if orderText.SetSpacing then orderText:SetSpacing(2) end
    ui.orderScroll = scroll
    ui.orderChild = child
    ui.orderText = orderText

    local link = Button(frame, "Copy link", 110, function()
        local build = ui.selectedBuild
        if build then ns.ShowUrl(build.title, build.url) end
    end)
    link:SetPoint("BOTTOMRIGHT", -12, 6)
    ui.buildLink = link

    local copyTalents = Button(frame, "Copy to talents", 120, function()
        local build = ui.selectedBuild
        if not build or not ns.CopyBuildToTalentPlan then return end
        local plan, reason = ns.CopyBuildToTalentPlan(build)
        if not plan then
            ns.Print(reason or "Could not copy this build.")
            return
        end
        local points = ns.TalentPlanPoints and ns.TalentPlanPoints(plan) or 0
        ns.Print("Copied " .. (plan.name or "the build") .. " into your talent plans (" .. points .. " points).")
        if plan.skipped and plan.skipped > 0 then
            ns.Print(plan.skipped .. " points did not match this client's talents and were left out.")
        end
        frame:Hide()
        if ns.ShowTalentPlan then ns.ShowTalentPlan(plan.id) end
    end)
    copyTalents:SetPoint("RIGHT", link, "LEFT", -6, 0)
    ui.buildCopy = copyTalents

    local foot = Font(frame, "OVERLAY", "GameFontDisableSmall")
    foot:SetPoint("BOTTOMLEFT", 14, 12)
    foot:SetPoint("RIGHT", copyTalents, "LEFT", -8, 0)
    foot:SetText("")
    ui.buildFoot = foot
end

local function BuildIsCurrent(build)
    local shown = ns.ActiveRotation()
    if ns.RH_BASE_SPEC and ns.RH_BASE_SPEC[shown] then
        return build.title == (ns.SPEC_NAMES and ns.SPEC_NAMES[shown])
    end
    if build.title and build.title:find("^RH ") then return false end
    if shown == "feral_tank" then
        return build.spec == "feral" and build.kind == "tank"
    end
    if build.spec ~= shown then return false end
    if ns.SPEC_ROLE[shown] == "tank" then return build.kind == "tank" end
    if build.kind == "tank" then return false end
    local variant = ns.Variant()
    if shown == "retribution" then
        if variant == "shockadin" then return build.title:find("Shockadin") ~= nil end
        return build.title:find("Unsealed") ~= nil
    end
    if shown == "fire" then
        if variant == "frostfire" then return build.title:find("Frostfire") ~= nil end
        return build.title:find("Deep") ~= nil
    end
    if shown == "affliction" then
        if variant == "ruin" then return build.title:find("Ruin") ~= nil end
        return build.title:find("Wrack") ~= nil
    end
    if shown == "demonology" then
        if variant == "fire" then return build.title:find("^Fire") ~= nil end
        if variant == "shadow" then return build.title:find("^Shadow") ~= nil end
    end
    if shown == "survival" then
        if variant == "melee" then return build.title:find("melee") ~= nil end
        return build.title:find("ranged") ~= nil
    end
    return true
end

local function SelectBuild(build)
    ui.selectedBuild = build
    if not build then
        if ui.buildFoot then ui.buildFoot:SetText("No builds for this tree.") end
        if ui.orderText then ui.orderText:SetText("") end
        return
    end
    if ui.buildTitle then
        ui.buildTitle:SetText(build.title .. (build.points and ("  " .. build.points) or ""))
    end
    local note = ns.RenderBuildTrees and ns.RenderBuildTrees(ui.treeHost, build) or ""
    if ui.buildFoot then ui.buildFoot:SetText(note) end
    if ui.orderText then
        local body = ns.TalentOrderText and ns.TalentOrderText(build) or ""
        ui.orderText:SetText(body)
        local lines = 1
        for _ in string.gmatch(body, "\n") do
            lines = lines + 1
        end
        ui.orderChild:SetHeight(math.max(40, lines * 14 + 8))
        ui.orderScroll:SetVerticalScroll(0)
    end
    if ui.buildPicks then
        for i = 1, #(ui.buildPicks.buttons or {}) do
            local button = ui.buildPicks.buttons[i]
            button.rhSelected = button.build == build
            PaintFlat(button, button.rhSelected)
        end
    end
end

local function LayoutRow(frame, buttons, limit)
    local x, y = 0, 0
    for i = 1, #buttons do
        local button = buttons[i]
        if button:IsShown() then
            local width = button:GetWidth()
            if x > 0 and x + width > limit then
                x = 0
                y = y - 26
            end
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", x, y)
            x = x + width + 4
        end
    end
    frame:SetHeight(math.max(22, -y + 22))
end

local function FillBuilds()
    local picks = ui.buildPicks
    local specs = ui.specPicks
    if not picks or not specs then return end
    picks.buttons = picks.buttons or {}
    specs.buttons = specs.buttons or {}
    local class = ns.Class()
    local trees = (class and ns.TREES and ns.TREES[class]) or {}
    local shown = ns.ActiveRotation()
    if ns.RH_BASE_SPEC and ns.RH_BASE_SPEC[shown] then
        shown = ns.RH_BASE_SPEC[shown]
    end
    if shown == "feral_tank" then shown = "feral" end
    local spec = ui.buildSpec
    local specOk = false
    for i = 1, #trees do
        if trees[i] == spec then specOk = true end
    end
    if not specOk then spec = shown end
    specOk = false
    for i = 1, #trees do
        if trees[i] == spec then specOk = true end
    end
    if not specOk then spec = trees[1] end
    ui.buildSpec = spec

    local limit = specs:GetWidth()
    if not limit or limit < 200 then limit = 796 end
    for i = 1, #trees do
        local key = trees[i]
        local button = specs.buttons[i]
        if not button then
            button = Button(specs, "", 96, function(self)
                ui.buildSpec = self.specKey
                FillBuilds()
            end)
            button:SetHeight(22)
            specs.buttons[i] = button
        end
        button:Show()
        button.specKey = key
        button.rhSelected = key == spec
        if not button.icon then
            local icon = button:CreateTexture(nil, "ARTWORK")
            icon:SetSize(16, 16)
            icon:SetPoint("LEFT", 4, 0)
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            button.icon = icon
            button.label:ClearAllPoints()
            button.label:SetPoint("LEFT", 22, 0)
            button.label:SetPoint("RIGHT", -4, 0)
            button.label:SetJustifyH("LEFT")
        end
        local art = ns.OfficialSpecIcon and ns.OfficialSpecIcon(key)
        if art then button.icon:SetTexture(art) end
        local label = (ns.SPEC_NAMES and ns.SPEC_NAMES[key]) or key
        button:SetText(label)
        button:SetWidth(math.max(118, (#label * 7) + 44))
        PaintFlat(button, button.rhSelected)
        button:SetScript("OnClick", function(self)
            ui.buildSpec = self.specKey
            FillBuilds()
        end)
        button:SetScript("OnEnter", function(self) PaintFlat(self, self.rhSelected, true) end)
        button:SetScript("OnLeave", function(self) PaintFlat(self, self.rhSelected) end)
    end
    for i = #trees + 1, #specs.buttons do specs.buttons[i]:Hide() end
    LayoutRow(specs, specs.buttons, limit)

    local list = ns.BuildList()
    local shownBuilds = {}
    for i = 1, #list do
        if list[i].spec == spec then shownBuilds[#shownBuilds + 1] = list[i] end
    end
    local chosen
    for i = 1, #shownBuilds do
        local build = shownBuilds[i]
        local button = picks.buttons[i]
        if not button then
            button = Button(picks, "", 96, function(self) SelectBuild(self.build) end)
            button:SetHeight(22)
            picks.buttons[i] = button
        end
        button:Show()
        button.build = build
        local label = build.title
        if #label > 22 then label = label:sub(1, 20) .. "…" end
        if build.points then label = label .. "  " .. build.points end
        button:SetText(label)
        button:SetWidth(math.max(96, (#label * 7) + 28))
        button:SetScript("OnClick", function() SelectBuild(build) end)
        button:SetScript("OnEnter", function(self)
            PaintFlat(self, self.rhSelected, true)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(build.title, 1, 0.82, 0.2)
            GameTooltip:AddLine(build.text, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function(self)
            PaintFlat(self, self.rhSelected)
            GameTooltip:Hide()
        end)
        if not chosen and BuildIsCurrent(build) then chosen = build end
    end
    for i = #shownBuilds + 1, #picks.buttons do picks.buttons[i]:Hide() end
    LayoutRow(picks, picks.buttons, limit)
    SelectBuild(chosen or shownBuilds[1])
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
    if not ui.builds then return end
    if ui.builds:IsShown() then
        ui.builds:Hide()
        return
    end
    ui.buildSpec = nil
    FillBuilds()
    ui.builds:Show()
end
