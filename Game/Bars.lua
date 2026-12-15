local _, ns = ...

local buttons = {}
local bySpell = {}
local byName = {}
local byMacro = {}
local buttonSpell = {}

local PREFIXES = {
    { "ActionButton", 12 },
    { "MultiBarBottomLeftButton", 12 },
    { "MultiBarBottomRightButton", 12 },
    { "MultiBarRightButton", 12 },
    { "MultiBarLeftButton", 12 },
    { "MultiBar5Button", 12 },
    { "MultiBar6Button", 12 },
    { "MultiBar7Button", 12 },
    { "BT4Button", 180 },
    { "DominosActionButton", 168 },
    { "ElvUI_Bar1Button", 12 },
    { "ElvUI_Bar2Button", 12 },
    { "ElvUI_Bar3Button", 12 },
    { "ElvUI_Bar4Button", 12 },
    { "ElvUI_Bar5Button", 12 },
    { "ElvUI_Bar6Button", 12 },
}

local function SlotOf(button)
    local action = ns.V(button.action)
    if type(action) == "number" then return action end
    if type(button.GetAction) == "function" then
        local ok, slot = ns.Call(button.GetAction, button)
        slot = ok and ns.V(slot) or nil
        if type(slot) == "number" then return slot end
    end
    if type(ActionButton_CalculateAction) == "function" then
        local ok, slot = ns.Call(ActionButton_CalculateAction, button)
        slot = ok and ns.V(slot) or nil
        if type(slot) == "number" then return slot end
    end
    return nil
end

local function SpellOfSlot(slot)
    if type(slot) ~= "number" or type(GetActionInfo) ~= "function" then return nil end
    local ok, kind, id, _, spellId = ns.Call(GetActionInfo, slot)
    if not ok then return nil end
    kind = ns.V(kind)
    id = ns.V(id)
    spellId = ns.V(spellId)
    if kind == "spell" then
        return type(spellId) == "number" and spellId or id
    end
    local macroName, macroSpell
    local macroIndex = type(id) == "number" and id or nil
    if type(id) == "string" and id ~= "" then macroName = id end
    if kind == "macro" and macroIndex and type(GetMacroInfo) == "function" then
        local nameOk, name = ns.Call(GetMacroInfo, macroIndex)
        name = nameOk and ns.V(name) or nil
        if type(name) == "string" and name ~= "" then macroName = name end
    end
    if kind == "macro" and macroIndex and type(GetMacroSpell) == "function" then
        local macroOk, spell = ns.Call(GetMacroSpell, macroIndex)
        spell = macroOk and ns.V(spell) or nil
        if type(spell) == "number" and spell > 0 then macroSpell = spell end
    end
    -- Classic bars label a macro slot with its name. That still works when the
    -- slot id cannot be turned into a single spell.
    if not macroName and type(GetActionText) == "function" then
        local textOk, text = ns.Call(GetActionText, slot)
        text = textOk and ns.V(text) or nil
        if type(text) == "string" and text ~= "" then macroName = text end
    end
    if macroName and not macroSpell and ns.MacroSpell then
        macroSpell = ns.MacroSpell(macroName)
    end
    if macroName or kind == "macro" then return macroSpell, macroName end
    return nil
end

local function AddButton(button, spellId, macroName)
    if not button then return end
    if type(macroName) == "string" and macroName ~= "" then
        local norm = ns.Norm(macroName)
        if norm then
            byMacro[norm] = byMacro[norm] or {}
            byMacro[norm][#byMacro[norm] + 1] = button
        end
    end
    if type(spellId) ~= "number" then
        if type(macroName) == "string" and macroName ~= "" then
            buttons[#buttons + 1] = button
        end
        return
    end
    buttons[#buttons + 1] = button
    buttonSpell[button] = spellId
    bySpell[spellId] = bySpell[spellId] or {}
    bySpell[spellId][#bySpell[spellId] + 1] = button
    local name
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = ns.Call(C_Spell.GetSpellInfo, spellId)
        if ok and type(info) == "table" then name = ns.V(info.name) end
    end
    if ns.NoticeSpell then ns.NoticeSpell(spellId) end
    local norm = ns.Norm(name)
    if norm then
        byName[norm] = byName[norm] or {}
        byName[norm][#byName[norm] + 1] = button
    end
end

local function Consider(button)
    if type(button) ~= "table" then return end
    if button.IsForbidden then
        local ok, forbidden = ns.Call(button.IsForbidden, button)
        if ok and forbidden then return end
    end
    local spellId, macroName = SpellOfSlot(SlotOf(button))
    if spellId or macroName then AddButton(button, spellId, macroName) end
end

-- Stance bar (paladin auras, warrior stances, druid forms). Its buttons have no
-- action slot, so the spell comes from the form info: the fourth value is the spell id.
local function StanceSpell(index)
    if type(GetShapeshiftFormInfo) ~= "function" then return nil end
    local ok, _, _, _, spellId = ns.Call(GetShapeshiftFormInfo, index)
    spellId = ok and ns.V(spellId) or nil
    if type(spellId) == "number" and spellId > 0 then return spellId end
    return nil
end

function ns.ScanBars(deep)
    buttons = {}
    bySpell = {}
    byName = {}
    byMacro = {}
    buttonSpell = {}
    for i = 1, #PREFIXES do
        local prefix, count = PREFIXES[i][1], PREFIXES[i][2]
        for n = 1, count do
            Consider(_G[prefix .. n])
        end
    end
    for n = 1, 10 do
        local button = _G["StanceButton" .. n]
        if type(button) == "table" then
            local spellId = StanceSpell(n)
            if spellId then AddButton(button, spellId) end
        end
    end
    if deep then
        local frame = EnumerateFrames()
        local budget = 2500
        while frame and budget > 0 do
            local nameOk, name = ns.Call(frame.GetName, frame)
            name = nameOk and ns.V(name) or nil
            if type(name) == "string" and not name:find("^ActionButton") and not name:find("^MultiBar") then
                local typeOk, isButton = ns.Call(frame.IsObjectType, frame, "Button")
                if typeOk and isButton and (frame.action or frame.GetAction) then
                    Consider(frame)
                end
            end
            frame = EnumerateFrames(frame)
            budget = budget - 1
        end
    end
end

function ns.BarSlots()
    local list = {}
    for button, spellId in pairs(buttonSpell) do
        list[#list + 1] = { button = button, spellId = spellId }
    end
    return list
end

function ns.ButtonsFor(spellId, label, macroName)
    local list = {}
    local seen = {}
    local function take(src)
        if not src then return end
        for i = 1, #src do
            local button = src[i]
            if not seen[button] then
                seen[button] = true
                list[#list + 1] = button
            end
        end
    end
    if type(macroName) == "string" and macroName ~= "" then
        local macroNorm = ns.Norm(macroName)
        if macroNorm then take(byMacro[macroNorm]) end
        if #list > 0 then return list end
    end
    if type(spellId) == "number" then take(bySpell[spellId]) end
    local norm = ns.Norm(label)
    if norm then take(byName[norm]) end
    return list
end

-- The action button writes the whole mouse-button name. The queue panel
-- only has room for the short form: "Mouse Button 5" becomes "Mb5".
local function ShortKey(text)
    local short = text:gsub("[Mm][Oo][Uu][Ss][Ee]%s+[Bb][Uu][Tt][Tt][Oo][Nn]%s+(%d+)", "Mb%1")
    return short
end

-- The bar key of the first button that holds this ability, as the client writes it on the button.
-- Nil when the button has no key text or the client hides it.
function ns.KeyText(spellId, label, macroName)
    local button = ns.ButtonsFor(spellId, label, macroName)[1]
    local hot = button and button.HotKey
    if not hot or type(hot.GetText) ~= "function" then return nil end
    local ok, text = pcall(hot.GetText, hot)
    text = ok and ns.V(text) or nil
    if type(text) == "string" and text ~= "" then return ShortKey(text) end
    return nil
end
