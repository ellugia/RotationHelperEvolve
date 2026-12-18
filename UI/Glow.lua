local _, ns = ...

local overlays = {}
local GOLD = { 1, 0.78, 0.18 }

local function Paint(texture, color)
    if texture and texture.SetVertexColor then
        texture:SetVertexColor(color[1], color[2], color[3])
    end
    if texture and texture.SetDesaturated then
        pcall(texture.SetDesaturated, texture, true)
    end
end

local function MakeFallback(button)
    local frame = CreateFrame("Frame", nil, button)
    frame:SetFrameLevel((button:GetFrameLevel() or 1) + 6)
    frame:SetPoint("CENTER", button, "CENTER", 0, 0)
    local size = math.max(button:GetWidth() or 36, 36)
    frame:SetSize(size * 1.7, size * 1.7)
    local texture = frame:CreateTexture(nil, "OVERLAY")
    texture:SetAllPoints(frame)
    texture:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    texture:SetBlendMode("ADD")
    frame.texture = texture
    frame:Hide()
    return frame
end

local function MakeProc(button)
    local ok, frame = ns.Call(CreateFrame, "Frame", nil, button, "ActionButtonSpellAlertTemplate")
    if not ok or type(frame) ~= "table" then return nil end
    if not frame.ProcStartAnim and not frame.ProcLoop then
        frame:Hide()
        return nil
    end
    frame:SetFrameLevel((button:GetFrameLevel() or 1) + 6)
    frame:SetPoint("CENTER", button, "CENTER", 0, 0)
    local size = math.max(button:GetWidth() or 36, 36)
    frame:SetSize(size * 1.55, size * 1.55)
    frame:EnableMouse(false)
    frame:Hide()
    return frame
end

local function Overlay(button)
    local entry = overlays[button]
    if entry then return entry end
    entry = { proc = MakeProc(button), fallback = MakeFallback(button), shown = false }
    overlays[button] = entry
    if not entry.hooked and button.HookScript then
        entry.hooked = true
        button:HookScript("OnHide", function()
            if entry.proc then entry.proc:Hide() end
            if entry.fallback then entry.fallback:Hide() end
        end)
    end
    return entry
end

local function Stop(anim)
    if anim and anim.Stop then pcall(anim.Stop, anim) end
end

local function HideEntry(entry)
    if entry.proc then
        Stop(entry.proc.ProcStartAnim)
        Stop(entry.proc.ProcLoop)
        entry.proc:Hide()
    end
    if entry.fallback then entry.fallback:Hide() end
    entry.shown = false
    entry.color = nil
    if entry.secretMasked then
        entry.secretMasked = false
        if entry.proc then entry.proc:SetAlpha(1) end
        if entry.fallback then entry.fallback:SetAlpha(0.85) end
    end
end

local function ShowOne(entry, color)
    if entry.proc then
        Paint(entry.proc.ProcStartFlipbook, color)
        Paint(entry.proc.ProcLoopFlipbook, color)
        entry.proc:Show()
        if entry.proc.ProcStartAnim and entry.proc.ProcStartAnim.Play then
            pcall(entry.proc.ProcStartAnim.Play, entry.proc.ProcStartAnim)
        elseif entry.proc.ProcLoop and entry.proc.ProcLoop.Play then
            pcall(entry.proc.ProcLoop.Play, entry.proc.ProcLoop)
        end
        if entry.fallback then entry.fallback:Hide() end
        return
    end
    if entry.fallback then
        Paint(entry.fallback.texture, color)
        entry.fallback:Show()
        entry.fallback:SetAlpha(0.85)
    end
end

local function ButtonShown(button)
    if not button.IsShown then return true end
    local ok, isShown = ns.Call(button.IsShown, button)
    if ok and isShown == false then return false end
    return true
end

local function Apply(wanted, wantedSecret)
    for button, color in pairs(wanted) do
        local entry = Overlay(button)
        if not entry.shown or entry.color ~= color then
            ShowOne(entry, color)
            entry.shown = true
            entry.color = color
        end
        local secret = wantedSecret and wantedSecret[button]
        if secret ~= nil then
            entry.secretMasked = true
            if entry.proc and entry.proc.SetAlphaFromBoolean then
                pcall(entry.proc.SetAlphaFromBoolean, entry.proc, secret, 0, 1)
            end
            if entry.fallback and entry.fallback.SetAlphaFromBoolean then
                pcall(entry.fallback.SetAlphaFromBoolean, entry.fallback, secret, 0, 0.85)
            end
        elseif entry.secretMasked then
            entry.secretMasked = false
            if entry.proc then entry.proc:SetAlpha(1) end
            if entry.fallback then entry.fallback:SetAlpha(0.85) end
        end
    end
    for button, entry in pairs(overlays) do
        if entry.shown and not wanted[button] then
            HideEntry(entry)
        end
    end
end

function ns.GlowMany(entries)
    local wanted = {}
    local wantedSecret = {}
    local solid = {}
    local count = 0
    for i = 1, #(entries or {}) do
        local item = entries[i]
        if item and (item.spellId or item.macro) then
            local list = ns.ButtonsFor(item.spellId, item.name, item.macro)
            count = count + #list
            local color = ns.KindColor(item.kind or ns.KindOf(item)) or item.color or GOLD
            for n = 1, #list do
                local button = list[n]
                if ButtonShown(button) then
                    if not (item.secretHide ~= nil and solid[button]) then
                        wanted[button] = color
                    end
                    if item.secretHide ~= nil then
                        if not solid[button] then
                            wantedSecret[button] = item.secretHide
                        end
                    else
                        solid[button] = true
                        wantedSecret[button] = nil
                    end
                end
            end
        end
    end
    -- Bar highlights can be turned off in Settings. The count still says whether the spell is on a bar.
    if ns.Setting("barGlow") == false then
        Apply({})
    else
        Apply(wanted, wantedSecret)
    end
    return count
end

local KIND_LABEL = {
    { "buff", "Buff" },
    { "interrupt", "Interrupt" },
    { "shield", "Shield" },
    { "dispel", "Dispel" },
    { "root", "Root" },
    { "stance", "Aura / stance" },
    { "other", "Other" },
}

local function AsSet(list, field)
    local set = {}
    if type(list) ~= "table" then return set end
    for i = 1, #list do
        local item = list[i]
        local key = field and type(item) == "table" and item[field] or item
        if type(key) == "string" then set[key] = true end
    end
    return set
end

local nameKey

local function SpellKey(spellId)
    if ns.KeyForSpell then
        local key = ns.KeyForSpell(spellId)
        if key then return key end
    end
    if not nameKey then
        nameKey = {}
        for key, data in pairs(ns.SPELLS or {}) do
            local function remember(name)
                local norm = ns.Norm(name)
                if norm and not nameKey[norm] then nameKey[norm] = key end
            end
            remember(key)
            if type(data) == "table" and data.names then
                for i = 1, #data.names do remember(data.names[i]) end
            end
            if type(data) == "table" and data.id and type(GetSpellInfo) == "function" then
                local ok, name = ns.Call(GetSpellInfo, data.id)
                if ok then remember(ns.V(name)) end
            end
        end
    end
    if type(GetSpellInfo) ~= "function" then return nil end
    local ok, name = ns.Call(GetSpellInfo, spellId)
    name = ok and ns.V(name) or nil
    local norm = ns.Norm(name)
    return norm and nameKey[norm] or nil
end

local function SpellLabel(spellId, key)
    if type(GetSpellInfo) == "function" then
        local ok, name = ns.Call(GetSpellInfo, spellId)
        name = ok and ns.V(name) or nil
        if type(name) == "string" and name ~= "" then return name end
    end
    return key or tostring(spellId)
end

-- Lights the buttons whose spell really is that kind. A form that also breaks
-- roots stays an aura/stance. A dispel that also breaks a magic root stays a dispel.
function ns.TestGlows()
    if ns.state.glowTestUntil and GetTime() < ns.state.glowTestUntil then
        ns.state.glowTestUntil = nil
        ns.ClearGlows()
        ns.Print("Glow test off.")
        return
    end
    if ns.ScanBars then ns.ScanBars(true) end
    local slots = ns.BarSlots and ns.BarSlots() or {}
    local class = ns.Class and ns.Class() or nil
    local interrupts = AsSet(ns.INTERRUPTS and class and ns.INTERRUPTS[class])
    for key in pairs(AsSet(ns.INTERRUPT_RACIALS)) do interrupts[key] = true end
    local dispels = AsSet(ns.DISPELS and class and ns.DISPELS[class], "spell")
    for key in pairs(AsSet(ns.DISPEL_RACIALS, "spell")) do dispels[key] = true end
    local roots = AsSet(ns.ROOTS and class and ns.ROOTS[class], "spell")
    for key in pairs(AsSet(ns.ROOT_RACIALS, "spell")) do roots[key] = true end
    for key in pairs(AsSet(ns.FEAR_RACIALS, "spell")) do roots[key] = true end
    local shields = AsSet(ns.DEFENSIVES and class and ns.DEFENSIVES[class], "spell")
    for key in pairs(AsSet(ns.DEFENSIVE_RACIALS, "spell")) do shields[key] = true end
    local stances = AsSet(ns.STANCE_SPELLS)
    local buffs = AsSet(ns.BUFF_SPELLS)
    local function kindOf(key)
        if not key then return nil end
        if interrupts[key] then return "interrupt" end
        if dispels[key] then return "dispel" end
        if stances[key] then return "stance" end
        if roots[key] then return "root" end
        if shields[key] then return "shield" end
        if buffs[key] then return "buff" end
    end
    local wanted = {}
    local found = {}
    local seen = {}
    local function note(kind, name)
        found[kind] = found[kind] or {}
        seen[kind] = seen[kind] or {}
        if not seen[kind][name] then
            seen[kind][name] = true
            found[kind][#found[kind] + 1] = name
        end
    end
    local otherCount = 0
    for i = 1, #slots do
        local slot = slots[i]
        if ButtonShown(slot.button) then
            local key = SpellKey(slot.spellId)
            local kind = kindOf(key)
            if kind then
                wanted[slot.button] = ns.KindColor(kind)
                note(kind, SpellLabel(slot.spellId, key))
            else
                wanted[slot.button] = ns.KindColor("next")
                otherCount = otherCount + 1
            end
        end
    end
    for i = 1, #KIND_LABEL do
        local kind, label = KIND_LABEL[i][1], KIND_LABEL[i][2]
        local names = found[kind]
        local text
        if kind == "other" then
            text = otherCount > 0 and (otherCount .. " buttons") or "none"
        else
            text = names and table.concat(names, ", ") or "none"
        end
        ns.Print(label .. ": " .. text)
    end
    if not next(wanted) then
        ns.Print("Glow test: none of these types are on your bars.")
        return
    end
    Apply(wanted)
    ns.state.glowTestUntil = GetTime() + 8
    ns.Print("Glow test for 8 seconds. Run /rhe test again to stop.")
end

function ns.GlowSpells(spellId, label, color)
    if not spellId and not label then return ns.GlowMany({}) end
    return ns.GlowMany({ { spellId = spellId, name = label, color = color } })
end

function ns.ClearGlows()
    ns.GlowMany({})
end
