local _, ns = ...

local opt = { cards = {}, labels = {}, adds = {}, rails = {}, knots = {}, counts = {} }
local KIND = "overview"
local TALENT_VIEW = "plans"
local CARD_H, CARD_OPEN_H, CARD_GAP, INDENT = 48, 114, 6, 26
local GOLD = { 0.8, 0.63, 0.3 }
local OPEN_ACCENT = { 1, 0.82, 0.2 }
local BRANCH_ACCENT = { 0.72, 0.55, 0.95 }
local cur = { y = 0 }

local FLAT = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false, edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function Button(parent, label, width, click)
    return ns.UIButton(parent, label, width, click)
end

local function NativeButton(parent, label, width, height, click)
    if ns.UINativeButton then
        return ns.UINativeButton(parent, label, width, height, click)
    end
    local b = ns.UIButton(parent, label, width, click)
    if height then b:SetHeight(height) end
    return b
end

local function SetButtonEnabled(btn, enabled)
    if not btn then return end
    if enabled then
        if btn.Enable then btn:Enable() end
    else
        if btn.Disable then btn:Disable() end
    end
end

local function Font(parent, layer, template)
    return ns.UIFont(parent, layer, template)
end

local function Escape(name)
    if not UISpecialFrames then return end
    for i = 1, #UISpecialFrames do
        if UISpecialFrames[i] == name then return end
    end
    UISpecialFrames[#UISpecialFrames + 1] = name
end

local function Scroll(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(200, 40)
    scroll:SetScrollChild(child)
    return scroll, child
end

local function Shown(widget, on)
    if not widget then return end
    if on then widget:Show() else widget:Hide() end
end

local function Cycle(values, current)
    local index = #values
    for i = 1, #values do
        local value = values[i]
        if value == current or (value == false and current == nil) then index = i end
    end
    local nxt = values[index + 1] or values[1]
    if nxt == false then return nil end
    return nxt
end

local function Edit(parent, width)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    return box
end

local function AttachIcon(button, size)
    if button.icon then return end
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon:SetPoint("LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.icon = icon
end

local function PaintIcon(button, spellId, spellName)
    AttachIcon(button, button.iconSize or 24)
    local icon = ns.SpellIcon and (ns.SpellIcon(spellId) or ns.SpellIcon(spellName))
    button.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    button.icon:Show()
end

local function CurrentEntry()
    local class = ns.Class()
    local entries = ns.RotationEntries(class, KIND)
    local selected = ns.SelectedId(KIND)
    local fallback = entries[1]
    local picked
    for i = 1, #entries do
        if entries[i].id == selected then fallback = entries[i] end
        if opt.pickedId and entries[i].id == opt.pickedId then picked = entries[i] end
    end
    return entries, picked or fallback
end

-- Block actions. Each one finds the block by reference, so it still works
-- after the block moves inside the tree.
local function MoveBlock(delta, node)
    local entry = opt.entry
    if not entry or entry.builtin or not node then return end
    local list, index = ns.LocateBlock(entry.steps, node)
    if not list then return end
    local other = index + delta
    if other < 1 or other > #list then return end
    list[index], list[other] = list[other], list[index]
    ns.RefreshOptions()
end

local function RemoveBlock(node)
    local entry = opt.entry
    if not entry or entry.builtin or not node then return end
    local list, index = ns.LocateBlock(entry.steps, node)
    if not list then return end
    table.remove(list, index)
    if opt.selected == node then opt.selected = nil end
    ns.RefreshOptions()
end

local function ToggleBlock(node)
    local entry = opt.entry
    if not entry or entry.builtin or not node then return end
    if node.disabled then node.disabled = nil else node.disabled = true end
    ns.RefreshOptions()
end

local function CycleBlock(field)
    local entry = opt.entry
    local node = opt.selected
    if not entry or entry.builtin or not node then return end
    if not ns.LocateBlock(entry.steps, node) then return end
    if field == "mode" then
        node.mode = Cycle({ false, "st", "aoe" }, node.mode)
    elseif field == "hpBelow" then
        node.hpBelow = Cycle({ false, 20, 35, 50, 80 }, node.hpBelow)
    elseif field == "minHealth" then
        node.minHealth = Cycle({ false, 35, 45, 50, 70 }, node.minHealth)
    elseif field == "minCombo" then
        node.minCombo = Cycle({ false, 1, 3, 5 }, node.minCombo)
    elseif field == "extra" and KIND == "rotation" and node.branch then
        local current = "none"
        if node.belowLevel then current = "below" .. node.belowLevel
        elseif node.aboveLevel then current = "above" .. node.aboveLevel end
        local nxt = Cycle({ "none", "below20", "below50", "above20", "above50" }, current)
        node.belowLevel, node.aboveLevel = nil, nil
        if nxt == "below20" then node.belowLevel = 20
        elseif nxt == "below50" then node.belowLevel = 50
        elseif nxt == "above20" then node.aboveLevel = 20
        elseif nxt == "above50" then node.aboveLevel = 50 end
    elseif field == "extra" and KIND == "rotation" then
        if node.debuff and node.debuff ~= node.spell then
            if node.missingBuff then node.missingBuff = nil else node.missingBuff = true end
        elseif not node.missingBuff and not node.debuff then
            node.missingBuff = true
        elseif node.missingBuff then
            node.missingBuff = nil
            node.debuff = node.spell
            if node.refresh == nil then node.refresh = 0 end
        else
            node.missingBuff = nil
            node.debuff = nil
            if node.refresh == 0 then node.refresh = nil end
        end
    elseif field == "extra" then
        local order = { "always", "interrupt", "heavy", "dispel", "root", "lowhp" }
        if node.when == "dispel" then
            local types = { "magic", "disease", "poison", "curse" }
            if node.dispel == "curse" then
                node.when = "root"
                node.dispel = nil
            else
                node.dispel = Cycle(types, node.dispel or "magic")
            end
        else
            node.when = Cycle(order, node.when or "always")
            if node.when == "dispel" then node.dispel = "magic" end
        end
    end
    ns.RefreshOptions()
end

local function KnowsClick(self, mouseButton)
    local node = opt.selected
    if not node or not node.branch then return end
    if mouseButton == "RightButton" then
        node.knows, node.knowsId = nil, nil
        ns.RefreshOptions()
        return
    end
    ns.ShowSpellPicker(function(key, id)
        node.knows = key
        node.knowsId = id
        ns.RefreshOptions()
    end)
end

-- Every condition a built-in step can carry. The card row keeps the short
-- cycles. This list is what Rules edits, including aura names that are not spells.
local RULES = {
    { head = "Target" },
    { key = "mode", label = "Target", kind = "mode" },
    { key = "hpBelow", label = "Target below", kind = "number", values = { 20, 35, 50, 80 }, suffix = "%" },
    { key = "hpAbove", label = "Target above", kind = "number", values = { 20, 35, 50, 80 }, suffix = "%" },
    { key = "minHealth", label = "My health at least", kind = "number", values = { 35, 45, 50, 70 }, suffix = "%" },
    { key = "harm", label = "Enemy target", kind = "bool" },
    { key = "friend", label = "Ally target", kind = "bool" },
    { key = "creature", label = "Creature", kind = "creature" },
    { key = "minEnemies", label = "Enemies at least", kind = "number", values = { 3, 5 } },
    { key = "notRaid", label = "Not in a raid", kind = "bool" },
    { key = "inGroup", label = "In a group", kind = "bool" },
    { key = "elite", label = "Elite", kind = "bool" },
    { head = "Resources" },
    { key = "minCombo", label = "Combo at least", kind = "number", values = { 1, 3, 5 } },
    { key = "minRage", label = "Rage at least", kind = "number", values = { 10, 20, 30, 40, 60 } },
    { key = "maxRage", label = "Rage at most", kind = "number", values = { 30, 40, 50, 70 } },
    { key = "minEnergy", label = "Energy at least", kind = "number", values = { 35, 40, 50, 60 } },
    { key = "maxEnergy", label = "Energy at most", kind = "number", values = { 40, 60, 80 } },
    { key = "maxMana", label = "Mana at most", kind = "number", values = { 25, 30, 35, 50 }, suffix = "%" },
    { key = "minHeat", label = "Heat at least", kind = "number", values = { 1, 3, 5 } },
    { key = "minEclipse", label = "Eclipse", kind = "number", values = { 1 } },
    { head = "Buffs and debuffs" },
    { key = "missingBuff", label = "Buff missing", kind = "bool" },
    { key = "buffUnit", label = "Buff checked on", kind = "buffUnit" },
    { key = "needBuff", label = "While buff", kind = "spell" },
    { key = "needBuffRemain", label = "Buff remains", kind = "spellNumber", values = { 3, 5, 8, 10 }, suffix = "s" },
    { key = "debuff", label = "Keep debuff", kind = "spell" },
    { key = "missingDebuff", label = "Until debuff", kind = "spell" },
    { key = "afterDebuff", label = "After debuff", kind = "spell" },
    { key = "afterDebuffKnows", label = "After, if you know", kind = "spell" },
    { key = "stacksBelow", label = "Debuff stacks below", kind = "number", values = { 1, 3, 5 } },
    { key = "upTo", label = "Up to stacks", kind = "number", values = { 1, 2, 3, 4, 5 } },
    { key = "refresh", label = "Refresh within", kind = "number", values = { 0, 1.5, 3 }, suffix = "s" },
    { key = "hold", label = "Hold for", kind = "number", values = { 27, 30 }, suffix = "s" },
    { key = "minAuraStacks", label = "Aura stacks", kind = "spellNumber", values = { 1, 2, 3, 4, 5 } },
    { key = "auraStacksBelow", label = "Aura below", kind = "spellNumber", values = { 2, 3, 4 } },
    { key = "unlessAura", label = "Unless aura and buff", kind = "unless", values = { 1, 2, 3, 4, 5 } },
    { key = "anyBuff", label = "While any buff", kind = "spellList" },
    { head = "When it is allowed" },
    { key = "notForm", label = "Not in form", kind = "form" },
    { key = "ifReady", label = "When ready", kind = "spell" },
    { key = "unlessReady", label = "Unless ready", kind = "spell" },
    { key = "missing", label = "Before you learn", kind = "spell" },
    { key = "knows", label = "Only if you know", kind = "spell" },
    { key = "spellCooldownAbove", label = "Other cooldown above", kind = "spellNumber", values = { 5, 7, 10 }, suffix = "s" },
    { key = "pool", label = "Pool for", kind = "spellList" },
    { key = "suppress", label = "Not again for", kind = "number", values = { 20, 50, 110 }, suffix = "s" },
    { key = "belowLevel", label = "Level below", kind = "number", values = { 20, 50 } },
    { key = "aboveLevel", label = "Level at least", kind = "number", values = { 20, 50 } },
}

local FORMS = { "battle", "berserker", "defensive", "cat", "bear", "moonkin" }

local function Down(name)
    if name == "shift" then return type(IsShiftKeyDown) == "function" and IsShiftKeyDown() end
    if name == "ctrl" then return type(IsControlKeyDown) == "function" and IsControlKeyDown() end
    return false
end

local function WithOff(values)
    local list = { false }
    for i = 1, #values do list[#list + 1] = values[i] end
    return list
end

local function Amount(value, suffix)
    local text = tostring(value)
    if suffix then text = text .. suffix end
    return text
end

local function RuleText(node, rule)
    local value = node[rule.key]
    if rule.kind == "bool" then
        return rule.label .. ": " .. (value and "on" or "off")
    end
    if rule.kind == "mode" then
        local text = "any"
        if value == "st" then text = "single" elseif value == "aoe" then text = "AoE" end
        return rule.label .. ": " .. text
    end
    if rule.kind == "buffUnit" then
        return rule.label .. ": " .. (value == "friend" and "ally" or "me")
    end
    if rule.kind == "form" then
        return rule.label .. ": " .. (value or "off")
    end
    if rule.kind == "creature" then
        local text = "off"
        if value == "undead" or value == "demon" then text = value
        elseif type(value) == "table" then text = "undead or demon" end
        return rule.label .. ": " .. text
    end
    if rule.kind == "number" then
        if value == nil then return rule.label .. ": off" end
        return rule.label .. ": " .. Amount(value, rule.suffix)
    end
    if rule.kind == "spell" then
        return rule.label .. ": " .. (value or "off")
    end
    if rule.kind == "spellNumber" then
        if type(value) ~= "table" or not value[1] then return rule.label .. ": off" end
        if rule.suffix == "s" then
            return rule.label .. ": " .. value[1] .. " > " .. Amount(value[2], "s")
        end
        return rule.label .. ": " .. value[1] .. " x" .. tostring(value[2])
    end
    if rule.kind == "spellList" then
        if type(value) ~= "table" or not value[1] then return rule.label .. ": off" end
        return rule.label .. ": " .. table.concat(value, ", ")
    end
    if rule.kind == "unless" then
        if type(value) ~= "table" or not value[1] then return rule.label .. ": off" end
        local text = value[1] .. " x" .. tostring(value[2] or 2)
        if value[3] then text = text .. " + " .. value[3] end
        return rule.label .. ": " .. text
    end
    return rule.label
end

local function PickAura(callback)
    ns.ShowSpellPicker(function(key)
        if key and key ~= "" then callback(key) end
    end, true)
end

local function ApplyRule(rule, mouseButton)
    local node = opt.selected
    if not node or not opt.entry or opt.entry.builtin then return end
    if mouseButton == "RightButton" then
        node[rule.key] = nil
        if rule.key == "knows" then node.knowsId = nil end
        ns.RefreshOptions()
        return
    end
    if rule.kind == "bool" then
        if node[rule.key] then node[rule.key] = nil else node[rule.key] = true end
    elseif rule.kind == "mode" then
        node.mode = Cycle({ false, "st", "aoe" }, node.mode)
    elseif rule.kind == "number" then
        node[rule.key] = Cycle(WithOff(rule.values), node[rule.key])
    elseif rule.kind == "form" then
        node.notForm = Cycle(WithOff(FORMS), node.notForm)
    elseif rule.kind == "buffUnit" then
        node.buffUnit = Cycle({ false, "friend" }, node.buffUnit)
    elseif rule.kind == "creature" then
        local current = "off"
        if node.creature == "undead" then current = "undead"
        elseif node.creature == "demon" then current = "demon"
        elseif type(node.creature) == "table" then current = "both" end
        local nxt = Cycle({ "off", "undead", "demon", "both" }, current)
        if nxt == "both" then node.creature = { "undead", "demon" }
        elseif nxt == "off" then node.creature = nil
        else node.creature = nxt end
    elseif rule.kind == "spell" then
        PickAura(function(key)
            node[rule.key] = key
            if rule.key == "knows" then node.knowsId = nil end
            ns.RefreshOptions()
        end)
        return
    elseif rule.kind == "spellNumber" then
        local pair = node[rule.key]
        if type(pair) ~= "table" or not pair[1] or Down("shift") then
            PickAura(function(key)
                local amount = (type(pair) == "table" and pair[2]) or rule.values[1]
                node[rule.key] = { key, amount }
                ns.RefreshOptions()
            end)
            return
        end
        node[rule.key] = { pair[1], Cycle(rule.values, pair[2]) }
    elseif rule.kind == "spellList" then
        PickAura(function(key)
            local list = node[rule.key]
            if type(list) ~= "table" then list = {} end
            if #list >= 4 then return end
            list[#list + 1] = key
            node[rule.key] = list
            ns.RefreshOptions()
        end)
        return
    elseif rule.kind == "unless" then
        local row = node.unlessAura
        if type(row) ~= "table" or not row[1] or Down("shift") then
            PickAura(function(key)
                local stacks = (type(row) == "table" and row[2]) or 2
                local other = type(row) == "table" and row[3] or nil
                node.unlessAura = { key, stacks, other }
                ns.RefreshOptions()
            end)
            return
        end
        if Down("ctrl") then
            PickAura(function(key)
                node.unlessAura = { row[1], row[2] or 2, key }
                ns.RefreshOptions()
            end)
            return
        end
        node.unlessAura = { row[1], Cycle(rule.values, row[2]), row[3] }
    end
    ns.RefreshOptions()
end

function ns.RefreshRules()
    if not opt.rulesFrame or not opt.rulesFrame:IsShown() then return end
    local node = opt.selected
    if not node or not opt.entry or opt.entry.builtin or KIND ~= "rotation" then
        opt.rulesFrame:Hide()
        return
    end
    local y = -4
    local buttonIndex = 0
    local headIndex = 0
    for i = 1, #RULES do
        local rule = RULES[i]
        if rule.head then
            headIndex = headIndex + 1
            local head = opt.ruleHeads[headIndex]
            head:Show()
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", 4, y)
            head:SetText(rule.head)
            y = y - 18
        else
            buttonIndex = buttonIndex + 1
            local button = opt.ruleButtons[buttonIndex]
            button:Show()
            button.rule = rule
            button:SetText(RuleText(node, rule))
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", 0, y)
            y = y - 24
        end
    end
    for i = headIndex + 1, #opt.ruleHeads do opt.ruleHeads[i]:Hide() end
    opt.ruleChild:SetSize(430, math.max(40, -y + 8))
end

function ns.ShowRules()
    if KIND ~= "rotation" or not opt.entry or opt.entry.builtin or not opt.selected then return end
    if not opt.rulesFrame then return end
    opt.rulesFrame:Show()
    ns.RefreshRules()
end

-- Pooled frames. Each refresh takes what it needs and hides the rest.
local function Take(kind, make)
    opt.counts[kind] = (opt.counts[kind] or 0) + 1
    local index = opt.counts[kind]
    local item = opt[kind][index]
    if not item then
        item = make()
        opt[kind][index] = item
    end
    item:Show()
    return item
end

local function HideUnused(kind)
    local pool = opt[kind]
    for i = (opt.counts[kind] or 0) + 1, #pool do
        pool[i]:Hide()
    end
end

local function MakeCard()
    local card = CreateFrame("Button", nil, opt.stepChild, "BackdropTemplate")
    card:SetSize(562, CARD_H)
    if card.SetBackdrop then card:SetBackdrop(FLAT) end
    card:SetScript("OnClick", function(self)
        if self.node then
            opt.selected = self.node
            ns.RefreshOptions()
        end
    end)
    card.rail = card:CreateTexture(nil, "ARTWORK")
    card.rail:SetPoint("TOPLEFT", 1, -1)
    card.rail:SetPoint("BOTTOMLEFT", 1, 1)
    card.rail:SetWidth(3)
    card.iconBorder = card:CreateTexture(nil, "BORDER")
    card.iconBorder:SetSize(34, 34)
    card.iconBorder:SetPoint("TOPLEFT", 10, -7)
    card.iconBorder:SetColorTexture(0.28, 0.24, 0.16, 0.9)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(32, 32)
    card.icon:SetPoint("CENTER", card.iconBorder, "CENTER", 0, 0)
    card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.title = Font(card, "OVERLAY", "GameFontHighlight")
    card.title:SetPoint("TOPLEFT", 52, -9)
    card.title:SetPoint("RIGHT", -192, 0)
    card.cond = Font(card, "OVERLAY", "GameFontDisableSmall")
    card.cond:SetPoint("TOPLEFT", 52, -26)
    card.cond:SetPoint("RIGHT", -192, 0)
    card.cond:SetJustifyH("LEFT")
    card.up = Button(card, "Up", 36, function(self) MoveBlock(-1, self:GetParent().node) end)
    card.up:SetPoint("TOPRIGHT", -84, -14)
    card.down = Button(card, "Down", 44, function(self) MoveBlock(1, self:GetParent().node) end)
    card.down:SetPoint("TOPRIGHT", -36, -14)
    card.remove = Button(card, "X", 22, function(self) RemoveBlock(self:GetParent().node) end)
    card.remove:SetPoint("TOPRIGHT", -10, -14)
    card.toggle = Button(card, "On", 46, function(self) ToggleBlock(self:GetParent().node) end)
    card.toggle:SetPoint("TOPRIGHT", -134, -14)
    return card
end

local function PaintCard(card, selected, accent, disabled)
    if card.SetBackdropColor then
        if disabled then
            card:SetBackdropColor(0.05, 0.05, 0.06, 0.45)
        elseif selected then
            card:SetBackdropColor(0.18, 0.14, 0.06, 0.88)
        else
            card:SetBackdropColor(0.08, 0.08, 0.09, 0.72)
        end
        card:SetBackdropBorderColor(accent[1], accent[2], accent[3], selected and 0.9 or 0.35)
    end
    card.rail:SetColorTexture(accent[1], accent[2], accent[3], 1)
end

local function MakeLabel()
    return Font(opt.stepChild, "OVERLAY", "GameFontDisableSmall")
end

local function MakeRail()
    local rail = opt.stepChild:CreateTexture(nil, "BACKGROUND")
    rail:SetWidth(2)
    rail:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.7)
    return rail
end

local function MakeAdd()
    return Button(opt.stepChild, "", 100, function(self)
        local list = self.targetList
        if not list then return end
        if self.addKind == "spell" then
            ns.ShowSpellPicker(function(key, id, macroName)
                local step
                if type(macroName) == "string" and macroName ~= "" then
                    step = { spell = macroName, macro = macroName }
                else
                    step = { spell = key, spellId = id }
                end
                if KIND == "situation" then step.when = "always" end
                list[#list + 1] = step
                opt.selected = step
                ns.RefreshOptions()
            end)
        else
            local branch = ns.NewBranch(KIND)
            list[#list + 1] = branch
            opt.selected = branch
            ns.RefreshOptions()
        end
    end)
end

local RenderBlocks, RenderColumn

local function MakeKnot()
    local knot = opt.stepChild:CreateTexture(nil, "ARTWORK")
    knot:SetSize(8, 8)
    knot:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    return knot
end

local function AddButtons(list, depth, originX)
    originX = originX or (8 + depth * INDENT)
    local add = Take("adds", MakeAdd)
    add.addKind = "spell"
    add.targetList = list
    add:SetText("+ Spell")
    add:SetWidth(90)
    add:ClearAllPoints()
    add:SetPoint("TOPLEFT", opt.stepChild, "TOPLEFT", originX, cur.y)
    local cond = Take("adds", MakeAdd)
    cond.addKind = "branch"
    cond.targetList = list
    cond:SetText("+ Condition")
    cond:SetWidth(110)
    cond:ClearAllPoints()
    cond:SetPoint("LEFT", add, "RIGHT", 6, 0)
    cur.y = cur.y - 28
end

local function RenderBlock(node, depth, editable, originX, width)
    originX = originX or (8 + depth * INDENT)
    width = width or (562 - depth * INDENT)
    local open = editable and opt.selected == node
    local h = open and CARD_OPEN_H or CARD_H
    local card = Take("cards", MakeCard)
    card.node = node
    card:SetSize(width, h)
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", opt.stepChild, "TOPLEFT", originX, cur.y)
    local knot = Take("knots", MakeKnot)
    knot:ClearAllPoints()
    knot:SetPoint("CENTER", opt.stepChild, "TOPLEFT", originX - 12, cur.y - 24)
    if node.branch then knot:SetColorTexture(BRANCH_ACCENT[1], BRANCH_ACCENT[2], BRANCH_ACCENT[3], 1)
    else knot:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) end

    local accent = GOLD
    local rightMargin = -(editable and 192 or 10)
    if node.branch then
        node.yes = node.yes or {}
        node.no = node.no or {}
        accent = BRANCH_ACCENT
        card.icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
        card.title:ClearAllPoints()
        card.title:SetPoint("TOPLEFT", 52, -9)
        card.title:SetPoint("RIGHT", rightMargin, 0)
        card.cond:ClearAllPoints()
        card.cond:SetPoint("TOPLEFT", 52, -26)
        card.cond:SetPoint("RIGHT", rightMargin, 0)
        card.title:SetText("If")
        card.title:SetTextColor(0.92, 0.84, 1)
        card.cond:SetText(ns.StepSummary(node))
        card.cond:SetTextColor(0.75, 0.73, 0.68)
    else
        local spellId = ns.ResolveStep and ns.ResolveStep(node)
        local onBar = false
        local macroMissing = false
        if type(node.macro) == "string" and node.macro ~= "" then
            local index = ns.MacroIndex and ns.MacroIndex(node.macro) or 0
            macroMissing = index < 1
            if ns.ButtonsFor then
                local buttons = ns.ButtonsFor(nil, nil, node.macro)
                onBar = buttons and #buttons > 0
            end
        elseif spellId and ns.ButtonsFor then
            local buttons = ns.ButtonsFor(spellId, node.spell)
            onBar = buttons and #buttons > 0
        end
        if node.when == "interrupt" then accent = { 0.35, 0.75, 1 }
        elseif node.when == "dispel" then accent = { 0.3, 0.9, 0.45 }
        elseif node.when == "root" then accent = { 0.72, 0.45, 1 }
        elseif node.when == "heavy" or node.when == "lowhp" then accent = { 1, 0.55, 0.15 }
        elseif macroMissing or (not node.macro and not spellId) or not onBar then accent = { 0.9, 0.45, 0.15 } end

        local icon
        if type(node.macro) == "string" and node.macro ~= "" and ns.MacroIndex and type(GetMacroInfo) == "function" then
            local index = ns.MacroIndex(node.macro)
            if index > 0 then
                local infoOk, _, texture = ns.Call(GetMacroInfo, index)
                icon = infoOk and ns.V(texture) or nil
            end
        end
        if not icon and ns.SpellIcon then
            icon = ns.SpellIcon(node.spellId) or ns.SpellIcon(node.spell)
        end
        card.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        card.title:ClearAllPoints()
        card.title:SetPoint("TOPLEFT", 52, -9)
        card.title:SetPoint("RIGHT", rightMargin, 0)
        card.cond:ClearAllPoints()
        card.cond:SetPoint("TOPLEFT", 52, -26)
        card.cond:SetPoint("RIGHT", rightMargin, 0)
        card.title:SetText(node.macro or node.spell or "?")
        if node.disabled then card.title:SetTextColor(0.48, 0.46, 0.42)
        else card.title:SetTextColor(1, 0.92, 0.74) end
        local sentence = ns.StepSummary(node)
        if node.macro then
            if macroMissing then sentence = sentence .. "  ·  missing macro"
            elseif not onBar then sentence = sentence .. "  ·  not on a bar" end
        elseif not spellId then sentence = sentence .. "  ·  not learned"
        elseif not onBar then sentence = sentence .. "  ·  not on a bar" end
        card.cond:SetText(sentence)
        if not spellId or not onBar then card.cond:SetTextColor(1, 0.62, 0.28)
        else card.cond:SetTextColor(0.74, 0.72, 0.66) end
    end
    if open then accent = OPEN_ACCENT end
    PaintCard(card, open, accent, node.disabled)

    Shown(card.up, editable)
    Shown(card.down, editable)
    Shown(card.remove, editable)
    Shown(card.toggle, editable)
    card.toggle:SetText(node.disabled and "Off" or "On")
    card.toggle.rhSelected = not node.disabled
    ns.UIPaint(card.toggle, card.toggle.rhSelected)

    if open then opt.openCard = card end
    cur.y = cur.y - h - CARD_GAP

    if node.branch then
        local fork = width >= 460
        if fork then
            local gap = 12
            local colW = math.floor((width - gap) / 2)
            local y0 = cur.y
            RenderColumn(node.yes, depth + 1, "True", editable, originX, colW)
            local yLeft = cur.y
            cur.y = y0
            RenderColumn(node.no, depth + 1, "False", editable, originX + colW + gap, colW)
            if yLeft < cur.y then cur.y = yLeft end
        else
            RenderColumn(node.yes, depth + 1, "True", editable, originX + INDENT, width - INDENT)
            RenderColumn(node.no, depth + 1, "False", editable, originX + INDENT, width - INDENT)
        end
    end
end

function RenderBlocks(list, depth, editable, originX, width)
    if type(list) ~= "table" then return end
    for i = 1, #list do
        if type(list[i]) == "table" then
            RenderBlock(list[i], depth, editable, originX, width)
        end
    end
end

function RenderColumn(list, depth, label, editable, originX, width)
    if type(list) ~= "table" then list = {} end
    originX = originX or (8 + depth * INDENT)
    width = width or (562 - depth * INDENT)
    local lab = Take("labels", MakeLabel)
    lab:ClearAllPoints()
    lab:SetPoint("TOPLEFT", opt.stepChild, "TOPLEFT", originX, cur.y)
    lab:SetText(label)
    cur.y = cur.y - 16
    local startY = cur.y
    RenderBlocks(list, depth, editable, originX, width)
    if editable then AddButtons(list, depth, originX) end
    local rail = Take("rails", MakeRail)
    rail:ClearAllPoints()
    rail:SetPoint("TOPLEFT", opt.stepChild, "TOPLEFT", originX - 12, startY + 4)
    rail:SetHeight(math.max(4, startY - cur.y))
    cur.y = cur.y - 8
end

local function RefreshStepControls(editable)
    local node = opt.selected
    local card = opt.openCard
    local hosts = { opt.mode, opt.hp, opt.self, opt.combo, opt.extra, opt.knows, opt.rulesButton }
    if not (editable and node and card and card.node == node) then
        for i = 1, #hosts do Shown(hosts[i], false) end
        return
    end
    for i = 1, #hosts do
        hosts[i]:SetParent(card)
        hosts[i]:SetFrameLevel(card:GetFrameLevel() + 5)
    end
    opt.mode:ClearAllPoints()
    opt.mode:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 8, 8)
    opt.rulesButton:ClearAllPoints()
    opt.rulesButton:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 8, 34)
    opt.knows:ClearAllPoints()
    opt.knows:SetPoint("LEFT", opt.rulesButton, "RIGHT", 4, 0)

    local rotation = KIND == "rotation"
    Shown(opt.mode, rotation)
    Shown(opt.hp, rotation)
    Shown(opt.self, rotation)
    Shown(opt.combo, rotation)
    Shown(opt.extra, true)
    Shown(opt.rulesButton, rotation)
    Shown(opt.knows, rotation and node.branch and true or false)

    if rotation then
        opt.mode:SetText(node.mode == "aoe" and "AoE" or (node.mode == "st" and "Single" or "Any target"))
        opt.hp:SetText(node.hpBelow and ("Target < " .. node.hpBelow) or "Target HP")
        opt.self:SetText(node.minHealth and ("Me < " .. node.minHealth) or "My HP")
        opt.combo:SetText(node.minCombo and (node.minCombo .. " combo") or "Combo")
    end
    if rotation and node.branch then
        if node.belowLevel then opt.extra:SetText("Level < " .. node.belowLevel)
        elseif node.aboveLevel then opt.extra:SetText("Level >= " .. node.aboveLevel)
        else opt.extra:SetText("Any level") end
        opt.knows:SetText(node.knows and ("Knows: " .. node.knows) or "Needs a spell")
    elseif rotation then
        if node.missingBuff then opt.extra:SetText("Buff missing")
        elseif node.debuff then opt.extra:SetText("Keep debuff")
        else opt.extra:SetText("No extra") end
    else
        local when = node.when or "always"
        if when == "dispel" then opt.extra:SetText("Dispel " .. (node.dispel or "magic"))
        elseif when == "interrupt" then opt.extra:SetText("Interrupt cast")
        elseif when == "root" then opt.extra:SetText("Rooted")
        elseif when == "heavy" then opt.extra:SetText("Heavy cast")
        elseif when == "lowhp" then opt.extra:SetText("Low health")
        else opt.extra:SetText("In combat") end
    end
end

local function SelectListed(self)
    if KIND == "talents" and TALENT_VIEW == "meta" then
        opt.metaBuild = self.build
    elseif KIND == "talents" then
        opt.talentId = self.planId
    else
        opt.pickedId = self.entryId
        opt.selected = nil
    end
    ns.RefreshOptions()
end

local function EditPlanTalent(button, mouseButton)
    local plan = ns.FindTalentPlan(opt.talentId)
    if not plan or not button.talentKey then return end
    plan.ranks = plan.ranks or {}
    plan.order = plan.order or {}
    local now = tonumber(plan.ranks[button.talentKey]) or 0
    local maxRank = button.maxRank or 1
    if mouseButton == "RightButton" then
        if now < 1 then return end
        for i = #plan.order, 1, -1 do
            if plan.order[i] == button.talentKey then
                table.remove(plan.order, i)
                break
            end
        end
        if now <= 1 then plan.ranks[button.talentKey] = nil
        else plan.ranks[button.talentKey] = now - 1 end
    else
        if now >= maxRank or not button.talentOpen then return end
        local limit = (ns.TalentPointLimit and ns.TalentPointLimit()) or 51
        if ns.TalentPlanPoints and ns.TalentPlanPoints(plan) >= limit then return end
        plan.ranks[button.talentKey] = now + 1
        plan.order[#plan.order + 1] = button.talentKey
    end
    if ns.ClampTalentPlan then ns.ClampTalentPlan(plan) end
    if ns.SyncTalentOrder then ns.SyncTalentOrder(plan) end
    ns.RefreshOptions()
end

local SIDE_TABS = {
    { kind = "overview", title = "Overview", icon = "Interface\\Icons\\INV_Misc_Spyglass_03" },
    { kind = "talents", title = "Talents & Builds", icon = "Interface\\Icons\\Ability_Marksmanship" },
    { kind = "rotation", title = "Rotations", icon = "Interface\\Icons\\INV_Misc_Book_09" },
    { kind = "situation", title = "Situational", icon = "Interface\\Icons\\INV_Shield_06" },
    { kind = "settings", title = "Settings", icon = "Interface\\Icons\\Trade_Engineering", gapBefore = 18 },
}

local function ApplyInset(frame)
    if ns.UINativeInset then return ns.UINativeInset(frame) end
    if ns.UIInset then ns.UIInset(frame) end
    return nil
end

local function PaintListRow(row, selected, hover)
    if not row or not row.bg then return end
    if selected then
        row.bg:SetColorTexture(0.22, 0.17, 0.06, 0.85)
        row.accent:Show()
    elseif hover then
        row.bg:SetColorTexture(1, 1, 1, 0.07)
        row.accent:Hide()
    else
        row.bg:SetColorTexture(0.06, 0.06, 0.07, 0.55)
        row.accent:Hide()
    end
end

local function MakeListRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(236, 38)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.accent = row:CreateTexture(nil, "BORDER")
    row.accent:SetPoint("TOPLEFT", 0, -2)
    row.accent:SetPoint("BOTTOMLEFT", 0, 2)
    row.accent:SetWidth(3)
    row.accent:SetColorTexture(1, 0.82, 0.25, 1)
    row.line = row:CreateTexture(nil, "BORDER")
    row.line:SetPoint("BOTTOMLEFT", 0, 0)
    row.line:SetPoint("BOTTOMRIGHT", 0, 0)
    row.line:SetHeight(1)
    row.line:SetColorTexture(1, 1, 1, 0.06)
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.label:SetPoint("TOPLEFT", 10, -5)
    row.label:SetPoint("TOPRIGHT", -6, -5)
    row.label:SetJustifyH("LEFT")
    row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.sub:SetPoint("BOTTOMLEFT", 10, 4)
    row.sub:SetPoint("BOTTOMRIGHT", -6, 4)
    row.sub:SetJustifyH("LEFT")
    row:SetScript("OnEnter", function(self)
        PaintListRow(self, self.rhSelected, true)
        if self.tipTitle and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tipTitle, 1, 0.82, 0.2)
            if self.tipMeta then
                for i = 1, #self.tipMeta do
                    local m = self.tipMeta[i]
                    if GameTooltip.AddDoubleLine then
                        GameTooltip:AddDoubleLine(m.label, m.value, 0.68, 0.72, 0.78, m.r or 1, m.g or 1, m.b or 1)
                    else
                        GameTooltip:AddLine(m.label .. " " .. m.value, m.r or 1, m.g or 1, m.b or 1)
                    end
                end
            end
            if self.tipAlert and self.tipAlert.text and self.tipAlert.text ~= "" then
                GameTooltip:AddLine(" ", 1, 1, 1)
                GameTooltip:AddLine(self.tipAlert.text, self.tipAlert.r or 1, self.tipAlert.g or 0.82, self.tipAlert.b or 0.25, true)
            end
            if self.tipBody and self.tipBody ~= "" then
                if self.tipMeta and #self.tipMeta > 0 then
                    GameTooltip:AddLine(" ", 1, 1, 1)
                end
                GameTooltip:AddLine(self.tipBody, 0.92, 0.92, 0.92, true)
            end
            if self.tipFooter and self.tipFooter ~= "" then
                GameTooltip:AddLine(" ", 1, 1, 1)
                GameTooltip:AddLine(self.tipFooter, 0.45, 0.9, 0.55)
            end
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        PaintListRow(self, self.rhSelected, false)
        if self.tipTitle and GameTooltip then GameTooltip:Hide() end
    end)
    row:SetScript("OnClick", SelectListed)
    return row
end

local function AnchorFooterButtons()
    local anchor = (opt.deleteButton and opt.deleteButton:IsShown()) and opt.deleteButton or opt.copyButton
    if not anchor or not opt.exportButton then return end
    opt.exportButton:ClearAllPoints()
    opt.exportButton:SetPoint("LEFT", anchor, "RIGHT", 6, 0)
    if opt.importButton then
        opt.importButton:ClearAllPoints()
        opt.importButton:SetPoint("LEFT", opt.exportButton, "RIGHT", 6, 0)
    end
    if opt.defaultButton and opt.importButton then
        opt.defaultButton:ClearAllPoints()
        opt.defaultButton:SetPoint("LEFT", opt.importButton, "RIGHT", 6, 0)
    end
    if opt.autoRotButton then
        local leftRef = (opt.defaultButton and opt.defaultButton:IsShown()) and opt.defaultButton or opt.importButton
        if leftRef then
            opt.autoRotButton:ClearAllPoints()
            opt.autoRotButton:SetPoint("LEFT", leftRef, "RIGHT", 6, 0)
        end
    end
end

local function CreateSideTab(parent, entry, onSelect)
    local ok, tab = pcall(CreateFrame, "Frame", nil, parent, "LargeSideTabButtonTemplate")
    if ok and type(tab) == "table" and tab.Icon
        and type(tab.SetChecked) == "function" and type(tab.SetCustomOnMouseUpHandler) == "function" then
        pcall(tab.SetFillToInterior, tab, true)
        tab.Icon:SetSize(30, 30)
        tab.Icon:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875)
        tab.Icon:SetTexture(entry.icon)
        tab.Icon:Show()
        tab.tooltipText = entry.title
        tab.rhKind = entry.kind
        tab.rhChecked = false
        tab.rhGame = true
        tab:SetChecked(false)
        pcall(tab.HookScript, tab, "OnMouseUp", function(self)
            self:SetChecked(self.rhChecked and true or false)
        end)
        tab:SetCustomOnMouseUpHandler(function(_, btn, upInside)
            if btn == "LeftButton" and upInside then onSelect(entry.kind) end
        end)
        return tab
    end
    if ok and type(tab) == "table" and tab.Hide then tab:Hide() end
    local btn = Button(parent, "", 44, function() onSelect(entry.kind) end)
    btn:SetSize(44, 44)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(entry.icon)
    btn.rhKind = entry.kind
    btn:SetScript("OnEnter", function(self)
        ns.UIPaint(self, self.rhSelected, true)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(entry.title, 1, 0.82, 0.2)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function(self)
        ns.UIPaint(self, self.rhSelected)
        GameTooltip:Hide()
    end)
    return btn
end

local function HideMetaWidgets()
    Shown(opt.metaSpecBar, false)
    Shown(opt.metaCatBar, false)
    Shown(opt.metaTitle, false)
    Shown(opt.metaCopyLink, false)
    Shown(opt.metaRotBox, false)
    Shown(opt.metaOrderBox, false)
    if opt.treeHost and ns.HighlightBuildTalent then
        ns.HighlightBuildTalent(opt.treeHost, nil)
    end
    if opt.listScroll then
        opt.listScroll:ClearAllPoints()
        opt.listScroll:SetPoint("TOPLEFT", 6, -6)
        opt.listScroll:SetPoint("BOTTOMRIGHT", -28, 6)
    end
    if opt.treeHost then
        opt.treeHost:ClearAllPoints()
        opt.treeHost:SetPoint("TOPLEFT", 8, -46)
        opt.treeHost:SetPoint("BOTTOMRIGHT", -8, 36)
    end
end

local function ScrollOrderStrip(delta)
    local viewW = opt.metaOrderScroll and opt.metaOrderScroll:GetWidth() or 740
    if viewW < 60 then viewW = 740 end
    local maxScroll = math.max(0, (opt.metaOrderTotalW or 0) - viewW)
    local offset = math.max(0, math.min(maxScroll, (opt.metaOrderOffset or 0) + (delta or 0)))
    opt.metaOrderOffset = offset
    if opt.metaOrderScroll and opt.metaOrderScroll.SetHorizontalScroll then
        opt.metaOrderScroll:SetHorizontalScroll(offset)
    end
    SetButtonEnabled(opt.metaOrderPrev, offset > 0)
    SetButtonEnabled(opt.metaOrderNext, offset < maxScroll)
end

local function OrderItemEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self.stepName or "", 1, 0.82, 0.2)
    local pts = self.stepPoints or 1
    GameTooltip:AddLine(string.format("Step #%d  -  %d %s", self.stepNum or 1, pts, pts == 1 and "pt" or "pts"), 1, 1, 1)
    if self.stepTree and self.stepTier then
        local loc = self.stepCol and string.format("%s  -  Row %d, Col %d", self.stepTree, self.stepTier, self.stepCol)
            or string.format("%s  -  Row %d", self.stepTree, self.stepTier)
        GameTooltip:AddLine(loc, 0.45, 0.88, 1)
    elseif self.stepTree then
        GameTooltip:AddLine(self.stepTree, 0.45, 0.88, 1)
    end
    GameTooltip:Show()
    if opt.treeHost and ns.HighlightBuildTalent then
        ns.HighlightBuildTalent(opt.treeHost, self.stepKey)
    end
end

local function OrderItemLeave()
    GameTooltip:Hide()
    if opt.treeHost and ns.HighlightBuildTalent then
        ns.HighlightBuildTalent(opt.treeHost, nil)
    end
end

local function RenderMetaOrderStrip(build)
    local items = opt.metaOrderItems or {}
    local arrows = opt.metaOrderArrows or {}
    for i = 1, #items do items[i]:Hide() end
    for i = 1, #arrows do arrows[i]:Hide() end
    if opt.treeHost and ns.HighlightBuildTalent then
        ns.HighlightBuildTalent(opt.treeHost, nil)
    end
    local steps = ns.TalentOrderSteps and ns.TalentOrderSteps(build) or {}
    if #steps == 0 then
        Shown(opt.metaOrderEmpty, true)
        opt.metaOrderTotalW = 0
        opt.metaOrderOffset = 0
        ScrollOrderStrip(0)
        return
    end
    Shown(opt.metaOrderEmpty, false)
    local STRIDE, ICON_SZ = 52, 36
    local hasNativeAtlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("talents-node-square-yellow") ~= nil
    for i = 1, #steps do
        local step = steps[i]
        local item = items[i]
        if not item then
            item = CreateFrame("Button", nil, opt.metaOrderChild, "BackdropTemplate")
            item:SetSize(ICON_SZ, ICON_SZ)
            if hasNativeAtlas then
                item.icon = item:CreateTexture(nil, "ARTWORK", nil, 1)
                item.icon:SetPoint("TOPLEFT", 2, -2)
                item.icon:SetPoint("BOTTOMRIGHT", -2, 2)
                item.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                item.frameTex = item:CreateTexture(nil, "OVERLAY", nil, 1)
                item.frameTex:SetSize(ICON_SZ + 2, ICON_SZ + 2)
                item.frameTex:SetPoint("CENTER", 0, 0)
                pcall(item.frameTex.SetAtlas, item.frameTex, "talents-node-square-yellow")
                local badgeLayer = CreateFrame("Frame", nil, item)
                badgeLayer:SetAllPoints(item)
                badgeLayer:SetFrameLevel(item:GetFrameLevel() + 2)
                item.stepText = badgeLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                item.stepText:SetPoint("TOPLEFT", 3, -3)
                item.ptsText = badgeLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                item.ptsText:SetPoint("BOTTOMRIGHT", -3, 3)
            else
                if item.SetBackdrop then
                    item:SetBackdrop(FLAT)
                    item:SetBackdropColor(0.04, 0.04, 0.05, 1)
                    item:SetBackdropBorderColor(0.8, 0.63, 0.3, 0.9)
                end
                item.icon = item:CreateTexture(nil, "ARTWORK", nil, 1)
                item.icon:SetPoint("TOPLEFT", 2, -2)
                item.icon:SetPoint("BOTTOMRIGHT", -2, 2)
                item.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                item.stepBg = item:CreateTexture(nil, "ARTWORK", nil, 2)
                item.stepBg:SetSize(16, 12)
                item.stepBg:SetPoint("TOPLEFT", 1, -1)
                item.stepBg:SetColorTexture(0.06, 0.1, 0.18, 0.92)
                item.stepText = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                item.stepText:SetPoint("CENTER", item.stepBg, "CENTER", 0, 0)
                item.ptsBg = item:CreateTexture(nil, "ARTWORK", nil, 2)
                item.ptsBg:SetSize(18, 12)
                item.ptsBg:SetPoint("BOTTOMRIGHT", -1, 1)
                item.ptsBg:SetColorTexture(0, 0, 0, 0.92)
                item.ptsText = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                item.ptsText:SetPoint("CENTER", item.ptsBg, "CENTER", 0, 0)
            end
            if item.stepText.GetFont and item.stepText.SetFont then
                local f = item.stepText:GetFont()
                if f then item.stepText:SetFont(f, 9, "OUTLINE") end
            end
            item.stepText:SetTextColor(0.95, 0.9, 0.65)
            if item.ptsText.GetFont and item.ptsText.SetFont then
                local f = item.ptsText:GetFont()
                if f then item.ptsText:SetFont(f, 9, "OUTLINE") end
            end
            item.ptsText:SetTextColor(1, 0.82, 0.25)
            item:SetScript("OnEnter", OrderItemEnter)
            item:SetScript("OnLeave", OrderItemLeave)
            items[i] = item
        end
        item:ClearAllPoints()
        item:SetPoint("LEFT", (i - 1) * STRIDE + 4, 0)
        item.icon:SetTexture(step.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        item.stepText:SetText(tostring(step.step))
        item.ptsText:SetText("x" .. tostring(step.points))
        item.stepName = step.name
        item.stepNum = step.step
        item.stepPoints = step.points
        item.stepTree = step.tree
        item.stepTier = step.tier
        item.stepCol = step.column
        item.stepKey = step.key
        item:Show()
        if i < #steps then
            local arrow = arrows[i]
            if not arrow then
                arrow = opt.metaOrderChild:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                arrow:SetText(">")
                arrow:SetTextColor(0.85, 0.68, 0.28)
                arrows[i] = arrow
            end
            arrow:ClearAllPoints()
            arrow:SetPoint("LEFT", (i - 1) * STRIDE + 4 + ICON_SZ + 5, 0)
            arrow:Show()
        end
    end
    opt.metaOrderTotalW = #steps * STRIDE + 4
    opt.metaOrderChild:SetSize(math.max(100, opt.metaOrderTotalW), 44)
    opt.metaOrderOffset = 0
    ScrollOrderStrip(0)
end

local function FormatRotStep(index, step)
    local name = step.label or step.spell or "Action"
    local tags = {}
    if step.mode == "aoe" then tags[#tags + 1] = "AoE"
    elseif step.mode == "st" or step.mode == "single" then tags[#tags + 1] = "ST" end
    if step.friend then tags[#tags + 1] = "heal" end
    if step.offGcd then tags[#tags + 1] = "off-GCD" end
    if step.hpBelow then tags[#tags + 1] = "HP < " .. tostring(step.hpBelow) .. "%" end
    if step.hpAbove then tags[#tags + 1] = "HP > " .. tostring(step.hpAbove) .. "%" end
    if step.aoeMin then tags[#tags + 1] = tostring(step.aoeMin) .. "+ targets" end
    if step.debuff then tags[#tags + 1] = "debuff " .. tostring(step.debuff) end
    if step.missingDebuff then tags[#tags + 1] = "no " .. tostring(step.missingDebuff) end
    if step.missingBuff then tags[#tags + 1] = "missing buff" end
    if step.buff then tags[#tags + 1] = "buff " .. tostring(step.buff) end
    if step.needBuff then tags[#tags + 1] = tostring(step.needBuff) end
    if type(step.minAuraStacks) == "table" and step.minAuraStacks[1] then
        tags[#tags + 1] = tostring(step.minAuraStacks[1]) .. " x" .. tostring(step.minAuraStacks[2] or 1)
    end
    if step.minCombo then tags[#tags + 1] = tostring(step.minCombo) .. "+ CP" end
    if step.minHeat then tags[#tags + 1] = "Hot Streak" end
    if step.minEclipse then tags[#tags + 1] = "Eclipse" end
    if step.form then tags[#tags + 1] = "form: " .. tostring(step.form) end
    if step.notForm then tags[#tags + 1] = "not " .. tostring(step.notForm) end
    if step.aura then tags[#tags + 1] = "stance/aura: " .. tostring(step.aura) end
    if step.pet then tags[#tags + 1] = "pet " .. tostring(step.pet) end
    if step.race then tags[#tags + 1] = "race: " .. tostring(step.race) end
    if step.knows then tags[#tags + 1] = "if " .. tostring(step.knows) end
    if step.missing then tags[#tags + 1] = "no " .. tostring(step.missing) end
    if step.talent then
        tags[#tags + 1] = "talent: " .. tostring(type(step.talent) == "table" and step.talent[1] or step.talent)
    end
    if step.noTalent then
        tags[#tags + 1] = "no talent: " .. tostring(type(step.noTalent) == "table" and step.noTalent[1] or step.noTalent)
    end
    if step.belowLevel then tags[#tags + 1] = "lvl < " .. tostring(step.belowLevel) end
    if step.note and step.note ~= "" then tags[#tags + 1] = step.note end
    local line = "|cffffd140" .. tostring(index) .. ".|r |cffffffff" .. tostring(name) .. "|r"
    if #tags > 0 then
        line = line .. "  |cff9aa8b8(" .. table.concat(tags, ", ") .. ")|r"
    end
    return line
end

local function RenderMetaRotBox(build)
    if not opt.metaRotText or not opt.metaRotChild then return end
    if not build then
        opt.metaRotText:SetText("|cff999999Select a preset to view its rotation.|r")
        opt.metaRotText:SetWidth(204)
        opt.metaRotChild:SetSize(208, 80)
        if opt.metaRotScroll and opt.metaRotScroll.SetVerticalScroll then opt.metaRotScroll:SetVerticalScroll(0) end
        return
    end
    local lines = {}
    local compat = ns.CheckBuildCompatibility and ns.CheckBuildCompatibility(build) or nil
    if compat and compat.status == "broken" and compat.reason then
        lines[#lines + 1] = "|cffff4c4c" .. compat.reason .. "|r"
    elseif compat and compat.status == "warn" and compat.reason then
        lines[#lines + 1] = "|cffffd140" .. compat.reason .. "|r"
    end
    local steps = ns.PresetSteps and ns.PresetSteps(build, ns.Class()) or {}
    if #steps == 0 then
        lines[#lines + 1] = "|cff999999No rotation steps defined for this preset.|r"
    else
        for i = 1, #steps do
            lines[#lines + 1] = FormatRotStep(i, steps[i])
        end
    end
    local body = table.concat(lines, "\n")
    opt.metaRotText:SetWidth(204)
    opt.metaRotText:SetText(body)
    local strH = (opt.metaRotText.GetStringHeight and opt.metaRotText:GetStringHeight()) or 0
    local h = math.max(120, math.max(#lines * 18, strH) + 16)
    opt.metaRotChild:SetSize(208, h)
    if opt.metaRotScroll and opt.metaRotScroll.SetVerticalScroll then
        opt.metaRotScroll:SetVerticalScroll(0)
    end
end

local function RefreshMetaBuilds()
    opt.counts = {}
    opt.openCard = nil
    opt.entry = nil
    HideUnused("cards")
    HideUnused("labels")
    HideUnused("adds")
    HideUnused("rails")
    HideUnused("knots")
    RefreshStepControls(false)
    Shown(opt.name, false)
    Shown(opt.tag, false)
    Shown(opt.talentEmpty, false)
    Shown(opt.stepScroll, false)
    Shown(opt.newButton, false)
    Shown(opt.copyButton, false)
    Shown(opt.deleteButton, false)
    Shown(opt.exportButton, false)
    Shown(opt.importButton, false)
    Shown(opt.defaultButton, false)
    Shown(opt.autoRotButton, false)
    Shown(opt.planResetButton, false)
    Shown(opt.planPointsLabel, false)

    Shown(opt.metaSpecBar, true)
    Shown(opt.metaCatBar, true)
    Shown(opt.metaTitle, true)
    Shown(opt.metaCopyLink, true)
    Shown(opt.metaRotBox, true)
    if opt.listScroll then
        opt.listScroll:ClearAllPoints()
        opt.listScroll:SetPoint("TOPLEFT", 6, -64)
        opt.listScroll:SetPoint("BOTTOMRIGHT", -28, 214)
    end
    if opt.treeHost then
        opt.treeHost:ClearAllPoints()
        opt.treeHost:SetPoint("TOPLEFT", 8, -40)
        opt.treeHost:SetPoint("BOTTOMRIGHT", -8, 92)
    end
    if opt.frame then opt.frame:SetWidth(1180) end
    if opt.buildsButton then
        opt.buildsButton:SetWidth(118)
        opt.buildsButton:SetText("Manual (Plans)")
    end

    local class = ns.Class()
    local trees = (class and ns.TREES and ns.TREES[class]) or {}
    local activeSpec = (ns.ActiveSpec and ns.ActiveSpec()) or (ns.Spec and ns.Spec())
    if activeSpec == "feral_tank" then activeSpec = "feral" end
    local specOk = false
    for i = 1, #trees do
        if trees[i] == opt.metaSpec then specOk = true end
    end
    if not specOk then opt.metaSpec = activeSpec end
    specOk = false
    for i = 1, #trees do
        if trees[i] == opt.metaSpec then specOk = true end
    end
    if not specOk then opt.metaSpec = trees[1] end
    local spec = opt.metaSpec

    opt.metaSpecButtons = opt.metaSpecButtons or {}
    local btnW = math.floor((248 - math.max(0, #trees - 1) * 4) / math.max(1, #trees))
    for i = 1, #trees do
        local key = trees[i]
        local b = opt.metaSpecButtons[i]
        if not b then
            b = Button(opt.metaSpecBar, "", btnW, function(self)
                opt.metaSpec = self.specKey
                opt.metaBuild = nil
                ns.RefreshOptions()
            end)
            b:SetHeight(22)
            opt.metaSpecButtons[i] = b
        end
        b:Show()
        b.specKey = key
        b.rhSelected = key == spec
        local sName = (ns.SPEC_NAMES and ns.SPEC_NAMES[key]) or key
        if #sName > 11 and btnW < 84 then sName = sName:sub(1, 10) .. "." end
        b:SetText(sName)
        b:SetWidth(btnW)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", (i - 1) * (btnW + 4), 0)
        ns.UIPaint(b, b.rhSelected)
    end
    for i = #trees + 1, #opt.metaSpecButtons do opt.metaSpecButtons[i]:Hide() end

    local cats = ns.META_CATEGORIES or {
        { key = "leveling", label = "Leveling" },
        { key = "pve", label = "PvE" },
        { key = "pvp", label = "PvP" },
    }
    local catOk = false
    for i = 1, #cats do
        if cats[i].key == opt.metaCat then catOk = true end
    end
    if not catOk then opt.metaCat = "pve" end
    local cat = opt.metaCat

    opt.metaCatButtons = opt.metaCatButtons or {}
    local catW = math.floor((248 - math.max(0, #cats - 1) * 4) / math.max(1, #cats))
    for i = 1, #cats do
        local entry = cats[i]
        local b = opt.metaCatButtons[i]
        if not b then
            b = Button(opt.metaCatBar, "", catW, function(self)
                opt.metaCat = self.catKey
                opt.metaBuild = nil
                opt.metaShowRot = false
                ns.RefreshOptions()
            end)
            b:SetHeight(22)
            opt.metaCatButtons[i] = b
        end
        b:Show()
        b.catKey = entry.key
        b.rhSelected = entry.key == cat
        b:SetText(entry.label)
        b:SetWidth(catW)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", (i - 1) * (catW + 4), 0)
        ns.UIPaint(b, b.rhSelected)
    end
    for i = #cats + 1, #opt.metaCatButtons do opt.metaCatButtons[i]:Hide() end

    local catNames = { leveling = "Leveling", pve = "PvE", pvp = "PvP" }
    local allBuilds = ns.PresetList and ns.PresetList(class, spec, cat) or {}
    local shownBuilds = {}
    local pickedValid = false
    for i = 1, #allBuilds do
        local b = allBuilds[i]
        shownBuilds[#shownBuilds + 1] = b
        if b == opt.metaBuild then pickedValid = true end
    end
    if not pickedValid then
        opt.metaBuild = nil
        local wantTank = (ns.ActiveSpec and ns.ActiveSpec() == "feral_tank") or (spec and ns.SPEC_ROLE and ns.SPEC_ROLE[spec] == "tank")
        for i = 1, #shownBuilds do
            local isTank = shownBuilds[i].kind == "tank"
            if (wantTank and isTank) or (not wantTank and not isTank) then
                opt.metaBuild = shownBuilds[i]
                break
            end
        end
        if not opt.metaBuild then opt.metaBuild = shownBuilds[1] end
    end

    local y = 0
    for i = 1, #shownBuilds do
        local item = shownBuilds[i]
        local button = opt.listButtons[i]
        if not button then
            button = MakeListRow(opt.listChild)
            opt.listButtons[i] = button
        end
        button:Show()
        button.build = item
        button.planId = nil
        button.entryId = nil
        button.rhSelected = item == opt.metaBuild
        local catKey = (ns.PresetCategory and ns.PresetCategory(item)) or item.category or "pve"
        local compat = ns.CheckBuildCompatibility and ns.CheckBuildCompatibility(item) or nil
        button.tipTitle = (item.title or "Build") .. (item.points and ("  (" .. item.points .. ")") or "")
        local tipMeta = {
            { label = "Category:", value = catNames[catKey] or catKey, r = 0.85, g = 0.9, b = 1 },
            { label = "Source:", value = item.source or "Unknown", r = 1, g = 0.88, b = 0.45 },
        }
        if item.author and item.author ~= "" then
            tipMeta[#tipMeta + 1] = { label = "Author:", value = item.author, r = 1, g = 1, b = 1 }
        end
        local pubDate = item.published or item.verified
        if pubDate and pubDate ~= "" then
            tipMeta[#tipMeta + 1] = { label = "Published:", value = pubDate, r = 0.85, g = 0.9, b = 1 }
        end
        if item.gameVersion and item.gameVersion ~= "" then
            local vr, vg, vb = 0.55, 0.95, 0.65
            if compat and compat.status == "broken" then
                vr, vg, vb = 1, 0.35, 0.35
            elseif compat and compat.status == "warn" then
                vr, vg, vb = 1, 0.82, 0.25
            end
            tipMeta[#tipMeta + 1] = { label = "Game Version:", value = "WoW " .. item.gameVersion, r = vr, g = vg, b = vb }
        end
        if item.consensus and item.consensus ~= "" then
            tipMeta[#tipMeta + 1] = { label = "Consensus:", value = item.consensus, r = 0.52, g = 0.95, b = 0.65 }
        end
        if compat and compat.status == "broken" and compat.reason then
            button.tipAlert = { text = compat.reason, r = 1, g = 0.35, b = 0.35 }
        elseif compat and compat.status == "warn" and compat.reason then
            button.tipAlert = { text = compat.reason, r = 1, g = 0.82, b = 0.25 }
        else
            button.tipAlert = nil
        end
        button.tipMeta = tipMeta
        button.tipBody = item.text or ""
        button.tipFooter = "Click to preview · Copy link for source URL"
        button.label:SetText(item.title or "Build")
        local subLabel = (item.variation and item.variation ~= item.points)
            and (item.variation .. " (" .. (item.points or "") .. ")")
            or (item.points or (item.kind == "tank" and "Tank" or "Meta"))
        if compat and compat.status == "broken" then
            subLabel = "[!] " .. subLabel
            button.sub:SetText(subLabel)
            button.sub:SetTextColor(1, 0.38, 0.38)
        elseif compat and compat.status == "warn" then
            subLabel = "[v] " .. subLabel
            button.sub:SetText(subLabel)
            button.sub:SetTextColor(1, 0.82, 0.25)
        else
            button.sub:SetText(subLabel)
            button.sub:SetTextColor(item == opt.metaBuild and 1 or 0.62, item == opt.metaBuild and 0.82 or 0.62, item == opt.metaBuild and 0.25 or 0.66)
        end
        PaintListRow(button, button.rhSelected, false)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 0, y)
        button:SetWidth(236)
        y = y - 40
    end
    for i = #shownBuilds + 1, #opt.listButtons do opt.listButtons[i]:Hide() end
    opt.listChild:SetSize(236, math.max(40, -y))

    local build = opt.metaBuild
    opt.useButton:SetWidth(124)
    opt.useButton:SetText("Activate Preset")
    SetButtonEnabled(opt.useButton, build ~= nil)
    SetButtonEnabled(opt.metaCopyLink, build ~= nil and build.url ~= nil)
    RenderMetaRotBox(build)
    if build then
        local titleText = (build.title or "Build") .. (build.points and ("  (" .. build.points .. ")") or "")
        if build.source and build.source ~= "" then
            titleText = titleText .. "  |cff9aa8b8[" .. build.source .. "]|r"
        end
        opt.metaTitle:SetText(titleText)
        local creditNote = ""
        if build.author and build.author ~= "" then
            creditNote = "Author: " .. build.author
        end
        if build.consensus and build.consensus ~= "" then
            creditNote = (creditNote ~= "" and (creditNote .. " | ") or "") .. build.consensus
        end
        local buildCompat = ns.CheckBuildCompatibility and ns.CheckBuildCompatibility(build) or nil
        local warnPrefix = ""
        if buildCompat and buildCompat.status == "broken" and buildCompat.reason then
            warnPrefix = "|cffff4c4c" .. buildCompat.reason .. "|r  "
        elseif buildCompat and buildCompat.status == "warn" and buildCompat.reason then
            warnPrefix = "|cffffd140" .. buildCompat.reason .. "|r  "
        end
        Shown(opt.metaRotBox, true)
        Shown(opt.metaOrderBox, true)
        if opt.treeHost and ns.RenderBuildTrees then
            opt.treeHost:Show()
            local note = ns.RenderBuildTrees(opt.treeHost, build) or ""
            if creditNote ~= "" then
                note = (note ~= "" and (note .. "  |  ") or "") .. creditNote
            end
            opt.hint:SetText(warnPrefix .. note)
        elseif opt.treeHost then
            opt.treeHost:Hide()
            opt.hint:SetText(warnPrefix .. creditNote)
        end
        RenderMetaOrderStrip(build)
    else
        Shown(opt.metaRotBox, true)
        Shown(opt.metaOrderBox, true)
        opt.metaTitle:SetText("No verified guide for this category")
        if opt.treeHost then opt.treeHost:Hide() end
        RenderMetaOrderStrip(nil)
        opt.hint:SetText("No verified official guide exists yet for this specialization and category.")
    end
end

local function RefreshTalents()
    if TALENT_VIEW == "meta" then
        RefreshMetaBuilds()
        return
    end
    HideMetaWidgets()
    Shown(opt.newButton, true)
    Shown(opt.copyButton, true)
    if opt.buildsButton then
        opt.buildsButton:SetWidth(118)
        opt.buildsButton:SetText("Assisted (Meta)")
    end
    opt.counts = {}
    opt.openCard = nil
    opt.entry = nil
    HideUnused("cards")
    HideUnused("labels")
    HideUnused("adds")
    HideUnused("rails")
    HideUnused("knots")
    RefreshStepControls(false)
    opt.newButton:SetText("New")
    opt.copyButton:SetText("From me")
    opt.useButton:SetWidth(104)
    opt.useButton:SetText("Apply")
    Shown(opt.exportButton, true)
    Shown(opt.importButton, true)

    local class = ns.Class()
    local plans = ns.TalentPlans and ns.TalentPlans() or {}
    local defaultPlan = ns.EnsureDefaultTalentPlan and ns.EnsureDefaultTalentPlan() or nil
    local defaultId = defaultPlan and defaultPlan.id or nil
    local visible = {}
    for i = 1, #plans do
        if not plans[i].class or plans[i].class == class then
            visible[#visible + 1] = plans[i]
        end
    end
    local found = false
    for i = 1, #visible do
        if visible[i].id == opt.talentId then found = true end
    end
    if not found then opt.talentId = visible[1] and visible[1].id or nil end

    local cap = (ns.TalentPointLimit and ns.TalentPointLimit()) or 51
    local plan = opt.talentId and ns.FindTalentPlan(opt.talentId) or nil
    if plan then
        if ns.TrimTalentPlan then ns.TrimTalentPlan(plan)
        elseif ns.ClampTalentPlan then ns.ClampTalentPlan(plan) end
    end

    local y = 0
    for i = 1, #visible do
        local item = visible[i]
        local button = opt.listButtons[i]
        if not button then
            button = MakeListRow(opt.listChild)
            opt.listButtons[i] = button
        end
        button:Show()
        button.build = nil
        button.tipTitle = nil
        button.tipMeta = nil
        button.tipAlert = nil
        button.tipBody = nil
        button.tipFooter = nil
        button.planId = item.id
        button.entryId = nil
        button.rhSelected = item.id == opt.talentId
        button.label:SetText(item.name or "My talents")
        local points = ns.TalentPlanPoints and ns.TalentPlanPoints(item) or 0
        local pointsText = points .. " / " .. cap
        local isDef = defaultId and item.id == defaultId
        if isDef then
            pointsText = "Default · " .. pointsText
            button.sub:SetTextColor(1, 0.82, 0.25)
        else
            button.sub:SetTextColor(0.62, 0.62, 0.66)
        end
        button.sub:SetText(pointsText)
        PaintListRow(button, button.rhSelected, false)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 0, y)
        button:SetWidth(236)
        y = y - 40
    end
    for i = #visible + 1, #opt.listButtons do opt.listButtons[i]:Hide() end
    opt.listChild:SetSize(236, math.max(40, -y))

    local used = plan and ns.TalentPlanPoints and ns.TalentPlanPoints(plan) or 0
    Shown(opt.name, plan ~= nil)
    Shown(opt.tag, plan ~= nil)
    Shown(opt.deleteButton, plan ~= nil)
    Shown(opt.defaultButton, plan ~= nil)
    Shown(opt.autoRotButton, true)
    Shown(opt.planResetButton, plan ~= nil)
    Shown(opt.planPointsLabel, plan ~= nil)
    SetButtonEnabled(opt.useButton, plan ~= nil)
    SetButtonEnabled(opt.exportButton, plan ~= nil)
    SetButtonEnabled(opt.planResetButton, plan ~= nil and used > 0)
    if opt.planPointsLabel and plan then
        opt.planPointsLabel:SetText(string.format("%d / %d", used, cap))
        if used >= cap then
            opt.planPointsLabel:SetTextColor(0.45, 0.95, 0.55)
        else
            opt.planPointsLabel:SetTextColor(1, 0.82, 0.25)
        end
    end
    opt.name:SetText(plan and plan.name or "")
    if plan then opt.name:Enable() else opt.name:Disable() end
    opt.tag:SetText("Talent plan")
    if opt.defaultButton then
        local chosen = plan and defaultId and opt.talentId == defaultId
        opt.defaultButton:SetText(chosen and "Is Default" or "Set Default")
        SetButtonEnabled(opt.defaultButton, plan ~= nil and not chosen)
    end
    if opt.autoRotButton then
        local autoId = ns.AUTO_ROTATION_ID or "auto:talents"
        local isAutoSel = ns.SelectedId and ns.SelectedId("rotation") == autoId
        opt.autoRotButton:SetText(isAutoSel and "Auto Rotation active" or "Use Auto Rotation")
        SetButtonEnabled(opt.autoRotButton, not isAutoSel)
    end
    AnchorFooterButtons()
    if opt.frame then opt.frame:SetWidth(1180) end
    if opt.stepScroll then opt.stepScroll:Hide() end
    local trees = ns.ReadTalentTrees and ns.ReadTalentTrees() or nil
    Shown(opt.talentEmpty, not plan)
    if plan and trees and opt.treeHost and ns.RenderBuildTrees then
        opt.treeHost:Show()
        local note = ns.RenderBuildTrees(opt.treeHost, {
            title = plan.name or "My talents",
            ranks = plan.ranks or {},
            pointLimit = cap,
        }, EditPlanTalent)
        opt.hint:SetText(note or "")
    else
        if opt.treeHost then opt.treeHost:Hide() end
        if not plan then
            opt.hint:SetText("Create a talent plan or browse Meta Builds to copy a recommended build.")
        elseif not trees then
            opt.hint:SetText("Open the talent window once (N) so the trees can be read, then edit the plan here.")
        else
            opt.hint:SetText("Left click adds a point, right click removes one. Default applies on WoW's talent pane.")
        end
    end
end

local function PaintTabs()
    if not opt.sideTabs then return end
    for i = 1, #opt.sideTabs do
        local tab = opt.sideTabs[i]
        local active = KIND == tab.rhKind
        if tab.rhGame then
            tab.rhChecked = active
            tab:SetChecked(active)
        else
            tab.rhSelected = active
            ns.UIPaint(tab, active)
        end
    end
end

local function RefreshQuickHeader()
    if not opt.specBadge then return end
    local specKey = (ns.ActiveSpec and ns.ActiveSpec()) or (ns.Spec and ns.Spec()) or ""
    local specName = (ns.SPEC_NAMES and ns.SPEC_NAMES[specKey]) or (specKey ~= "" and specKey) or "Spec"
    local slotKey = (ns.ActiveSpecSlot and ns.ActiveSpecSlot()) or specKey
    local slotLabel = (ns.SpecSlotLabel and ns.SpecSlotLabel(slotKey)) or specName
    local rotName = ns.ActiveRotationLabel and ns.ActiveRotationLabel() or specName
    opt.specBadge:SetText("|cffffd140" .. slotLabel .. ":|r " .. rotName)

    if opt.chromeWin and opt.chromeWin.SetPortrait then
        local portrait = (ns.OfficialSpecIcon and specKey ~= "" and ns.OfficialSpecIcon(specKey))
            or "Interface\\Icons\\Spell_Holy_SealOfMight"
        opt.chromeWin:SetPortrait(portrait)
    end

    local aoeMode = ns.char and ns.char.aoe or "auto"
    local aoeLabel = aoeMode == "on" and "AoE: yes" or (aoeMode == "off" and "AoE: no" or "AoE: auto")
    opt.quickAoe:SetText(aoeLabel)

    if opt.buildsButton then
        Shown(opt.buildsButton, KIND == "talents")
    end
end

function ns.RefreshOptions()
    if not opt.frame then return end
    PaintTabs()
    RefreshQuickHeader()
    local isPanelTab = KIND == "overview" or KIND == "settings"
    Shown(opt.left, not isPanelTab)
    Shown(opt.right, not isPanelTab)
    Shown(opt.useButton, not isPanelTab)
    Shown(opt.newButton, not isPanelTab)
    Shown(opt.copyButton, not isPanelTab)
    Shown(opt.overviewHost, KIND == "overview")
    Shown(opt.settingsHost, KIND == "settings")
    if KIND ~= "talents" then
        HideMetaWidgets()
        if opt.talentEmpty then opt.talentEmpty:Hide() end
    end
    if isPanelTab then
        Shown(opt.autoBanner, false)
        Shown(opt.deleteButton, false)
        Shown(opt.exportButton, false)
        Shown(opt.importButton, false)
        Shown(opt.defaultButton, false)
        Shown(opt.autoRotButton, false)
        Shown(opt.planResetButton, false)
        Shown(opt.planPointsLabel, false)
        if opt.treeHost then opt.treeHost:Hide() end
        opt.frame:SetWidth(920)
        if ns.RefreshSettingsPanel then ns.RefreshSettingsPanel() end
        return
    end
    if KIND == "talents" then
        Shown(opt.autoBanner, false)
        RefreshTalents()
        return
    end
    Shown(opt.autoRotButton, false)
    Shown(opt.planResetButton, false)
    Shown(opt.planPointsLabel, false)
    if opt.treeHost then opt.treeHost:Hide() end
    if opt.stepScroll then opt.stepScroll:Show() end
    Shown(opt.name, true)
    Shown(opt.tag, true)
    if opt.frame then opt.frame:SetWidth(920) end
    opt.counts = {}
    opt.openCard = nil
    local class = ns.Class()
    local className = (ns.CLASS_NAMES and ns.CLASS_NAMES[class]) or "this character"
    opt.newButton:SetText("New")
    opt.copyButton:SetText("Duplicate")
    Shown(opt.exportButton, true)
    Shown(opt.importButton, true)
    Shown(opt.defaultButton, false)
    SetButtonEnabled(opt.exportButton, true)
    local entries, entry = CurrentEntry()
    opt.entry = entry
    if entry then opt.pickedId = entry.id end
    local curSpec = (ns.ActiveSpec and ns.ActiveSpec()) or (ns.Spec and ns.Spec()) or ""
    local curSpecName = (ns.SPEC_NAMES and ns.SPEC_NAMES[curSpec]) or (curSpec ~= "" and curSpec) or "Spec"
    local groupLabel = (ns.SpecGroupLabel and ns.SpecGroupLabel()) or "Primary"
    local slotKey = (ns.ActiveSpecSlot and ns.ActiveSpecSlot()) or curSpec
    local slotLabel = (ns.SpecSlotLabel and ns.SpecSlotLabel(slotKey)) or curSpecName
    local active = ns.SelectedId(KIND)
    local isActiveEntry = entry and entry.id == active
    if KIND == "rotation" then
        opt.useButton:SetWidth(156)
        opt.useButton:SetText(isActiveEntry and ("Active (" .. groupLabel .. ")") or ("Use for " .. groupLabel))
    else
        opt.useButton:SetWidth(104)
        opt.useButton:SetText(isActiveEntry and "In use" or "Use this")
    end
    SetButtonEnabled(opt.useButton, entry ~= nil and not isActiveEntry)
    local y = 0
    for i = 1, #entries do
        local item = entries[i]
        local button = opt.listButtons[i]
        if not button then
            button = MakeListRow(opt.listChild)
            opt.listButtons[i] = button
        end
        button:Show()
        button.build = nil
        button.tipTitle = nil
        button.tipMeta = nil
        button.tipAlert = nil
        button.tipBody = nil
        button.tipFooter = nil
        button.planId = nil
        button.entryId = item.id
        button.rhSelected = item.id == opt.pickedId
        button.label:SetText(item.name or "Rotation")
        local inUse = item.id == active
        if inUse then
            button.sub:SetText(KIND == "rotation" and ("Active · " .. slotLabel) or "In use")
            button.sub:SetTextColor(1, 0.82, 0.25)
        else
            local assigned = KIND == "rotation" and ns.AssignedSpecsFor and ns.AssignedSpecsFor(item.id)
            if assigned and #assigned > 0 then
                local names = {}
                for n = 1, #assigned do
                    names[n] = (ns.SpecSlotLabel and ns.SpecSlotLabel(assigned[n])) or assigned[n]
                end
                button.sub:SetText("Assigned · " .. table.concat(names, ", "))
                button.sub:SetTextColor(0.95, 0.72, 0.35)
            elseif item.auto then
                button.sub:SetText("From your talents · PvE (Beta)")
                button.sub:SetTextColor(0.95, 0.8, 0.35)
            elseif item.builtin then
                button.sub:SetText("Built in")
                button.sub:SetTextColor(0.62, 0.62, 0.66)
            else
                button.sub:SetText("Custom")
                button.sub:SetTextColor(0.45, 0.85, 1)
            end
        end
        PaintListRow(button, button.rhSelected, false)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 0, y)
        button:SetWidth(236)
        y = y - 40
    end
    for i = #entries + 1, #opt.listButtons do opt.listButtons[i]:Hide() end
    opt.listChild:SetSize(236, math.max(40, -y))

    local editable = entry and not entry.builtin
    local isAuto = KIND == "rotation" and entry and entry.auto
    opt.name:SetText(entry and entry.name or "")
    if editable then opt.name:Enable() else opt.name:Disable() end
    opt.tag:SetText(isAuto and "Auto · Beta" or (entry and entry.builtin and "Built in" or "Custom"))
    Shown(opt.deleteButton, editable)
    Shown(opt.autoBanner, isAuto)
    if opt.stepScroll then
        opt.stepScroll:ClearAllPoints()
        opt.stepScroll:SetPoint("TOPLEFT", 8, isAuto and -88 or -46)
        opt.stepScroll:SetPoint("BOTTOMRIGHT", -28, 36)
    end
    AnchorFooterButtons()
    if isAuto then
        opt.hint:SetText("Updates automatically when your talents change. Click Duplicate to customize your own copy.")
    elseif entry and entry.builtin and KIND == "situation" then
        opt.hint:SetText("Built-in blocks: blue interrupt, orange shield, green dispel, violet root. Duplicate to edit. " .. className .. ".")
    elseif entry and not entry.builtin and KIND == "rotation" then
        opt.hint:SetText("Open a block, then Rules, for the same conditions as a built-in list. Right click clears a rule. Shift click sets its spell. " .. className .. ".")
    else
        opt.hint:SetText("Start is the top. Each node is the next cast. A condition splits into True and False. Up to N stacks casts that spell until the count. " .. className .. ".")
    end

    cur.y = -4
    local steps = entry and entry.steps or {}
    RenderColumn(steps, 0, "Start", editable, 22, 562)
    HideUnused("cards")
    HideUnused("labels")
    HideUnused("adds")
    HideUnused("rails")
    HideUnused("knots")
    opt.stepChild:SetSize(590, math.max(40, -cur.y + 8))
    RefreshStepControls(editable)
    if ns.RefreshRules then ns.RefreshRules() end
end

function ns.BuildOptions()
    if opt.frame then return end
    local frame = CreateFrame("Frame", "RotationHelperEvolveOptions", UIParent, "BackdropTemplate")
    frame:SetSize(920, 640)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, -10)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    Escape("RotationHelperEvolveOptions")
    opt.frame = frame
    opt.chromeWin = ns.UINativeWindow(frame, "", "Interface\\Icons\\Spell_Holy_SealOfMight")

    local function SelectTab(kind)
        if KIND == kind and frame:IsShown() then return end
        KIND = kind
        if kind == "rotation" or kind == "situation" then opt.pickedId = nil end
        opt.selected = nil
        ns.RefreshOptions()
    end

    opt.sideTabs = {}
    local prevTab
    for i = 1, #SIDE_TABS do
        local entry = SIDE_TABS[i]
        local tab = CreateSideTab(frame, entry, SelectTab)
        if not prevTab then
            tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", -2, -52)
        else
            tab:SetPoint("TOPLEFT", prevTab, "BOTTOMLEFT", 0, -(2 + (entry.gapBefore or 0)))
        end
        opt.sideTabs[i] = tab
        prevTab = tab
    end

    local headerLevel = math.max((frame:GetFrameLevel() or 1) + 4, 20)
    opt.specBadge = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    opt.specBadge:SetPoint("TOPLEFT", 64, -35)
    opt.specBadge:SetJustifyH("LEFT")
    opt.specBadge:SetText("Spec")

    opt.quickAoe = NativeButton(frame, "AoE: auto", 86, 22, function()
        if ns.char.aoe == "auto" then ns.char.aoe = "on"
        elseif ns.char.aoe == "on" then ns.char.aoe = "off"
        else ns.char.aoe = "auto" end
        if ns.Tick then ns.Tick(true) end
        ns.RefreshOptions()
    end)
    opt.quickAoe:SetPoint("LEFT", opt.specBadge, "RIGHT", 12, 0)
    opt.quickAoe:SetFrameLevel(headerLevel)
    if ns.SetTooltip then
        ns.SetTooltip(opt.quickAoe, "AoE Mode", "Click to cycle: Auto (nameplates), Yes (always AoE), No (single target).")
    end

    opt.useButton = NativeButton(frame, "Use this", 104, 22, function()
        if KIND == "talents" and TALENT_VIEW == "meta" then
            local build = opt.metaBuild
            if not build then return end
            if ns.ActivateMetaPreset then
                local plan, rot, reason = ns.ActivateMetaPreset(build)
                if not plan then
                    ns.Print(reason or "Could not activate this preset.")
                    return
                end
                local points = ns.TalentPlanPoints and ns.TalentPlanPoints(plan) or 0
                local rotSteps = rot and rot.steps and #rot.steps or 0
                ns.Print("Activated preset " .. (build.title or "Build") .. " (" .. points .. " talent points, " .. rotSteps .. " rotation steps).")
                opt.talentId = plan.id
                ns.RefreshOptions()
                return
            end
            if not ns.CopyBuildToTalentPlan then return end
            local plan, reason = ns.CopyBuildToTalentPlan(build)
            if not plan then
                ns.Print(reason or "Could not copy this build.")
                return
            end
            local points = ns.TalentPlanPoints and ns.TalentPlanPoints(plan) or 0
            ns.Print("Copied " .. (plan.name or "the build") .. " into your talent plans (" .. points .. " points).")
            TALENT_VIEW = "plans"
            opt.talentId = plan.id
            ns.RefreshOptions()
            return
        end
        if KIND == "talents" then
            local plan = ns.FindTalentPlan(opt.talentId)
            if not plan then
                ns.Print("Create a talent plan first.")
                return
            end
            ns.ApplyTalentPlan(plan)
            ns.RefreshOptions()
            return
        end
        local entry = opt.entry
        if entry then ns.SetSelected(KIND, entry.id) end
        if ns.Tick then ns.Tick(true) end
        ns.RefreshOptions()
    end)
    opt.useButton:SetPoint("TOPRIGHT", -14, -31)
    opt.useButton:SetFrameLevel(headerLevel)

    opt.buildsButton = NativeButton(frame, "Assisted (Meta)", 118, 22, function()
        TALENT_VIEW = (TALENT_VIEW == "meta") and "plans" or "meta"
        ns.RefreshOptions()
    end)
    opt.buildsButton:SetPoint("RIGHT", opt.useButton, "LEFT", -6, 0)
    opt.buildsButton:SetFrameLevel(headerLevel)
    opt.buildsButton:Hide()

    local left = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    left:SetPoint("TOPLEFT", 12, -60)
    left:SetPoint("BOTTOMLEFT", 12, 46)
    left:SetWidth(260)
    opt.left = left
    ApplyInset(left)
    local metaSpecBar = CreateFrame("Frame", nil, left)
    metaSpecBar:SetPoint("TOPLEFT", 6, -6)
    metaSpecBar:SetPoint("TOPRIGHT", -6, -6)
    metaSpecBar:SetHeight(24)
    metaSpecBar:Hide()
    opt.metaSpecBar = metaSpecBar
    local metaCatBar = CreateFrame("Frame", nil, left)
    metaCatBar:SetPoint("TOPLEFT", 6, -34)
    metaCatBar:SetPoint("TOPRIGHT", -6, -34)
    metaCatBar:SetHeight(24)
    metaCatBar:Hide()
    opt.metaCatBar = metaCatBar
    local listScroll, listChild = Scroll(left)
    listScroll:SetPoint("TOPLEFT", 6, -6)
    listScroll:SetPoint("BOTTOMRIGHT", -28, 6)
    opt.listScroll = listScroll
    opt.listChild = listChild
    opt.listButtons = {}

    local right = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
    right:SetPoint("BOTTOMRIGHT", -12, 46)
    opt.right = right
    ApplyInset(right)
    opt.name = Edit(right, 360)
    opt.name:SetPoint("TOPLEFT", 16, -16)
    opt.name:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if KIND == "talents" then
            local plan = ns.FindTalentPlan(opt.talentId)
            if plan then plan.name = self:GetText() end
            ns.RefreshOptions()
            return
        end
        if opt.entry and not opt.entry.builtin then
            opt.entry.name = self:GetText()
            ns.RefreshOptions()
        end
    end)
    opt.name:SetScript("OnEditFocusLost", function(self)
        if KIND == "talents" then
            local plan = ns.FindTalentPlan(opt.talentId)
            if plan then plan.name = self:GetText() end
            return
        end
        if opt.entry and not opt.entry.builtin then opt.entry.name = self:GetText() end
    end)
    opt.tag = Font(right, "OVERLAY", "GameFontDisableSmall")
    opt.tag:SetPoint("LEFT", opt.name, "RIGHT", 10, 0)
    opt.tag:SetText("Built in")

    opt.planResetButton = NativeButton(right, "Reset", 68, 22, function()
        local plan = opt.talentId and ns.FindTalentPlan and ns.FindTalentPlan(opt.talentId)
        if not plan then return end
        plan.ranks = {}
        plan.order = {}
        ns.RefreshOptions()
        if ns.RefreshTalentWindow then ns.RefreshTalentWindow() end
    end)
    opt.planResetButton:SetPoint("TOPRIGHT", right, "TOPRIGHT", -14, -14)
    opt.planResetButton:Hide()

    opt.planPointsLabel = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    opt.planPointsLabel:SetPoint("RIGHT", opt.planResetButton, "LEFT", -12, 0)
    opt.planPointsLabel:SetJustifyH("RIGHT")
    opt.planPointsLabel:Hide()

    local autoBanner = CreateFrame("Frame", nil, right, "BackdropTemplate")
    autoBanner:SetPoint("TOPLEFT", 8, -46)
    autoBanner:SetPoint("TOPRIGHT", -8, -46)
    autoBanner:SetHeight(38)
    autoBanner:SetBackdrop(FLAT)
    autoBanner:SetBackdropColor(0.16, 0.12, 0.04, 0.9)
    autoBanner:SetBackdropBorderColor(0.85, 0.65, 0.2, 0.8)
    local autoBannerText = autoBanner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    autoBannerText:SetPoint("TOPLEFT", 8, -5)
    autoBannerText:SetPoint("BOTTOMRIGHT", -8, 5)
    autoBannerText:SetJustifyH("LEFT")
    autoBannerText:SetJustifyV("MIDDLE")
    if autoBannerText.SetWordWrap then autoBannerText:SetWordWrap(true) end
    autoBannerText:SetText(ns.AUTO_APL_DISCLAIMER or "Experimental PvE rotation built automatically from your current talents. PvP is not supported.")
    autoBannerText:SetTextColor(1, 0.86, 0.45)
    autoBanner:Hide()
    opt.autoBanner = autoBanner

    local stepScroll, stepChild = Scroll(right)
    stepScroll:SetPoint("TOPLEFT", 8, -46)
    stepScroll:SetPoint("BOTTOMRIGHT", -28, 36)
    opt.stepScroll = stepScroll
    opt.stepChild = stepChild
    opt.treeHost = CreateFrame("Frame", nil, right)
    opt.treeHost:SetPoint("TOPLEFT", 8, -46)
    opt.treeHost:SetPoint("BOTTOMRIGHT", -8, 36)
    opt.treeHost:Hide()

    local metaTitle = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    metaTitle:SetPoint("TOPLEFT", 14, -12)
    metaTitle:SetPoint("RIGHT", right, "RIGHT", -118, 0)
    metaTitle:SetJustifyH("LEFT")
    metaTitle:SetTextColor(1, 0.82, 0.25)
    metaTitle:Hide()
    opt.metaTitle = metaTitle

    local metaCopyLink = NativeButton(right, "Copy link", 96, 22, function()
        local b = opt.metaBuild
        if b and ns.ShowUrl then ns.ShowUrl(b.title, b.url) end
    end)
    metaCopyLink:SetPoint("TOPRIGHT", -14, -10)
    metaCopyLink:Hide()
    opt.metaCopyLink = metaCopyLink

    local metaRotBox = CreateFrame("Frame", nil, left, "BackdropTemplate")
    metaRotBox:SetPoint("BOTTOMLEFT", 6, 6)
    metaRotBox:SetPoint("BOTTOMRIGHT", -6, 6)
    metaRotBox:SetHeight(204)
    ApplyInset(metaRotBox)
    local metaRotHeader = metaRotBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    metaRotHeader:SetPoint("TOPLEFT", 8, -6)
    metaRotHeader:SetText("Rotation priority")
    metaRotHeader:SetTextColor(1, 0.82, 0.25)
    local metaRotScroll, metaRotChild = Scroll(metaRotBox)
    metaRotScroll:SetPoint("TOPLEFT", 4, -22)
    metaRotScroll:SetPoint("BOTTOMRIGHT", -24, 4)
    local metaRotText = metaRotChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    metaRotText:SetPoint("TOPLEFT", 4, -4)
    metaRotText:SetWidth(204)
    metaRotText:SetJustifyH("LEFT")
    metaRotText:SetJustifyV("TOP")
    if metaRotText.SetWordWrap then metaRotText:SetWordWrap(true) end
    metaRotBox:Hide()
    opt.metaRotBox = metaRotBox
    opt.metaRotScroll = metaRotScroll
    opt.metaRotChild = metaRotChild
    opt.metaRotText = metaRotText

    local orderBox = CreateFrame("Frame", nil, right, "BackdropTemplate")
    orderBox:SetPoint("BOTTOMLEFT", 8, 30)
    orderBox:SetPoint("BOTTOMRIGHT", -8, 30)
    orderBox:SetHeight(56)
    ApplyInset(orderBox)
    local orderLabel = orderBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    orderLabel:SetPoint("LEFT", 10, 0)
    orderLabel:SetTextColor(1, 0.82, 0.25)
    orderLabel:SetText("Order:")
    local orderPrev = NativeButton(orderBox, "<", 22, 32, function() ScrollOrderStrip(-162) end)
    orderPrev:SetPoint("LEFT", 58, 0)
    local orderNext = NativeButton(orderBox, ">", 22, 32, function() ScrollOrderStrip(162) end)
    orderNext:SetPoint("RIGHT", -8, 0)
    local orderScroll = CreateFrame("ScrollFrame", nil, orderBox)
    orderScroll:SetPoint("TOPLEFT", 84, -6)
    orderScroll:SetPoint("BOTTOMRIGHT", -34, 6)
    local orderChild = CreateFrame("Frame", nil, orderScroll)
    orderChild:SetSize(200, 44)
    orderScroll:SetScrollChild(orderChild)
    orderScroll:EnableMouseWheel(true)
    orderScroll:SetScript("OnMouseWheel", function(_, delta)
        ScrollOrderStrip(delta > 0 and -108 or 108)
    end)
    local orderEmpty = orderBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    orderEmpty:SetPoint("CENTER", orderScroll, "CENTER", 0, 0)
    orderEmpty:SetText("This guide does not publish a point-by-point order.")
    orderEmpty:Hide()
    orderBox:Hide()
    opt.metaOrderBox = orderBox
    opt.metaOrderScroll = orderScroll
    opt.metaOrderChild = orderChild
    opt.metaOrderPrev = orderPrev
    opt.metaOrderNext = orderNext
    opt.metaOrderEmpty = orderEmpty
    opt.metaOrderItems = {}
    opt.metaOrderArrows = {}
    opt.metaOrderOffset = 0
    opt.metaOrderTotalW = 0

    local empty = CreateFrame("Frame", nil, right, "BackdropTemplate")
    empty:SetSize(440, 152)
    empty:SetPoint("CENTER", right, "CENTER", 0, 12)
    if empty.SetBackdrop then
        empty:SetBackdrop(FLAT)
        empty:SetBackdropColor(0.06, 0.06, 0.07, 0.8)
        empty:SetBackdropBorderColor(0.8, 0.63, 0.3, 0.45)
    end
    local emptyTitle = empty:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    emptyTitle:SetPoint("TOP", empty, "TOP", 0, -24)
    emptyTitle:SetTextColor(1, 0.82, 0.25)
    emptyTitle:SetText("No talent plans yet")
    local emptyDesc = empty:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyDesc:SetPoint("TOP", emptyTitle, "BOTTOM", 0, -10)
    emptyDesc:SetWidth(380)
    emptyDesc:SetJustifyH("CENTER")
    if emptyDesc.SetWordWrap then emptyDesc:SetWordWrap(true) end
    emptyDesc:SetText("Create a custom talent plan or import a recommended WoW Forever build from Meta Builds.")
    local emptyNew = NativeButton(empty, "Create new plan", 145, 24, function()
        local plan = ns.NewTalentPlan()
        if plan then opt.talentId = plan.id end
        ns.RefreshOptions()
    end)
    emptyNew:SetPoint("BOTTOMRIGHT", empty, "BOTTOM", -6, 22)
    local emptyMeta = NativeButton(empty, "Browse Meta Builds", 155, 24, function()
        TALENT_VIEW = "meta"
        ns.RefreshOptions()
    end)
    emptyMeta:SetPoint("BOTTOMLEFT", empty, "BOTTOM", 6, 22)
    empty:Hide()
    opt.talentEmpty = empty

    opt.hint = Font(right, "OVERLAY", "GameFontDisableSmall")
    opt.hint:SetPoint("BOTTOMLEFT", 12, 12)
    opt.hint:SetPoint("BOTTOMRIGHT", -12, 12)

    -- Editor controls. They are moved onto the open block card when one is selected.
    opt.mode = Button(right, "Any target", 100, function() CycleBlock("mode") end)
    opt.hp = Button(right, "Target HP", 100, function() CycleBlock("hpBelow") end)
    opt.self = Button(right, "My HP", 80, function() CycleBlock("minHealth") end)
    opt.combo = Button(right, "Combo", 70, function() CycleBlock("minCombo") end)
    opt.extra = Button(right, "Always", 130, function() CycleBlock("extra") end)
    opt.knows = Button(right, "Needs a spell", 220, KnowsClick)
    opt.knows:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    opt.hp:SetPoint("LEFT", opt.mode, "RIGHT", 4, 0)
    opt.self:SetPoint("LEFT", opt.hp, "RIGHT", 4, 0)
    opt.combo:SetPoint("LEFT", opt.self, "RIGHT", 4, 0)
    opt.extra:SetPoint("LEFT", opt.combo, "RIGHT", 4, 0)
    opt.rulesButton = Button(right, "Rules", 70, function() ns.ShowRules() end)
    for _, host in ipairs({ opt.mode, opt.hp, opt.self, opt.combo, opt.extra, opt.knows, opt.rulesButton }) do
        host:Hide()
    end

    opt.newButton = NativeButton(frame, "New", 76, 22, function()
        if KIND == "talents" then
            local plan = ns.NewTalentPlan()
            if plan then opt.talentId = plan.id end
            ns.RefreshOptions()
            return
        end
        local item = ns.NewRotation(KIND)
        opt.selected = nil
        if item then opt.pickedId = item.id end
        ns.RefreshOptions()
    end)
    opt.newButton:SetPoint("BOTTOMLEFT", 14, 14)
    opt.copyButton = NativeButton(frame, "Duplicate", 92, 22, function()
        if KIND == "talents" then
            local plan = ns.FindTalentPlan(opt.talentId)
            if not plan then
                plan = ns.NewTalentPlan()
                if plan then opt.talentId = plan.id end
            end
            if plan and ns.CaptureTalentPlan(plan) then
                ns.Print("Copied your current talents into this plan.")
            else
                ns.Print("Open the talent window once, then copy again.")
            end
            ns.RefreshOptions()
            return
        end
        local item = opt.entry and ns.DuplicateRotation(opt.entry)
        opt.selected = nil
        if item then opt.pickedId = item.id end
        ns.RefreshOptions()
    end)
    opt.copyButton:SetPoint("LEFT", opt.newButton, "RIGHT", 6, 0)
    opt.deleteButton = NativeButton(frame, "Delete", 76, 22, function()
        if KIND == "talents" then
            ns.DeleteTalentPlan(opt.talentId)
            opt.talentId = nil
            ns.RefreshOptions()
            return
        end
        if opt.entry and not opt.entry.builtin then ns.DeleteRotation(opt.entry.id) end
        opt.selected = nil
        ns.RefreshOptions()
    end)
    opt.deleteButton:SetPoint("LEFT", opt.copyButton, "RIGHT", 6, 0)
    opt.exportButton = NativeButton(frame, "Export", 76, 22, function() ns.ShowTransfer(false) end)
    opt.exportButton:SetPoint("LEFT", opt.deleteButton, "RIGHT", 6, 0)
    opt.importButton = NativeButton(frame, "Import", 76, 22, function() ns.ShowTransfer(true) end)
    opt.importButton:SetPoint("LEFT", opt.exportButton, "RIGHT", 6, 0)
    opt.defaultButton = NativeButton(frame, "Set Default", 94, 22, function()
        if KIND ~= "talents" then return end
        local plan = ns.FindTalentPlan(opt.talentId)
        if not plan then
            ns.Print("Create a talent plan first.")
            return
        end
        if ns.SetDefaultTalentPlan then ns.SetDefaultTalentPlan(plan.id) end
        ns.RefreshOptions()
    end)
    opt.defaultButton:SetPoint("LEFT", opt.importButton, "RIGHT", 6, 0)
    opt.defaultButton:Hide()
    opt.autoRotButton = NativeButton(frame, "Use Auto Rotation", 136, 22, function()
        if KIND ~= "talents" or not ns.SetSelected then return end
        local autoId = ns.AUTO_ROTATION_ID or "auto:talents"
        ns.SetSelected("rotation", autoId)
        local slotKey = (ns.ActiveSpecSlot and ns.ActiveSpecSlot()) or ""
        local slotLabel = (ns.SpecSlotLabel and slotKey ~= "" and ns.SpecSlotLabel(slotKey)) or "current spec"
        ns.Print("Auto Rotation active for " .. slotLabel .. ".")
        ns.RefreshOptions()
    end)
    opt.autoRotButton:SetPoint("LEFT", opt.defaultButton, "RIGHT", 6, 0)
    opt.autoRotButton:Hide()

    ns.BuildSpellPicker(frame)
    ns.BuildTransfer(frame)
    ns.BuildRules(frame)
    if ns.BuildOverviewPanel then opt.overviewHost = ns.BuildOverviewPanel(frame) end
    if ns.BuildSettingsPanel then opt.settingsHost = ns.BuildSettingsPanel(frame) end
end

function ns.SelectOptionsTab(kind, talentView, settingsSub)
    ns.BuildOptions()
    if kind then KIND = kind end
    if kind == "talents" and talentView then
        TALENT_VIEW = talentView
        if talentView == "meta" then
            opt.metaSpec = nil
            opt.metaBuild = nil
        end
    end
    if kind == "settings" and settingsSub and ns.ShowSettingsSubTab then
        ns.ShowSettingsSubTab(settingsSub)
    end
    if kind == "rotation" or kind == "situation" then opt.pickedId = nil end
    opt.selected = nil
    if not (opt.frame and opt.frame:IsShown()) then
        ns.ShowOptions()
    else
        ns.RefreshOptions()
    end
end

function ns.BuildSpellPicker(parent)
    local frame = CreateFrame("Frame", "RotationHelperEvolveSpellPicker", parent, "BackdropTemplate")
    frame:SetSize(420, 500)
    frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(math.max((parent:GetFrameLevel() or 1) + 20, 620))
    ns.UIBackdrop(frame)
    frame:Hide()
    Escape("RotationHelperEvolveSpellPicker")
    ns.UITitle(frame, "Choose a spell or macro")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("CENTER", frame, "TOPRIGHT", -16, -15)
    close:SetScript("OnClick", function() frame:Hide() end)
    opt.search = Edit(frame, 280)
    opt.search:SetPoint("TOPLEFT", 24, -40)
    opt.search:SetScript("OnTextChanged", function() ns.RefreshSpellPicker() end)
    local scroll, child = Scroll(frame)
    scroll:SetPoint("TOPLEFT", 12, -70)
    scroll:SetPoint("BOTTOMRIGHT", -28, 12)
    opt.spellChild = child
    opt.spellButtons = {}
    opt.picker = frame
end

function ns.BuildTransfer(parent)
    local frame = CreateFrame("Frame", "RotationHelperEvolveTransfer", parent, "BackdropTemplate")
    frame:SetSize(520, 360)
    frame:SetPoint("CENTER", parent, "CENTER", 40, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(math.max((parent:GetFrameLevel() or 1) + 20, 620))
    ns.UIBackdrop(frame)
    frame:Hide()
    Escape("RotationHelperEvolveTransfer")
    opt.transferTitle = ns.UITitle(frame, "Export")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("CENTER", frame, "TOPRIGHT", -16, -15)
    close:SetScript("OnClick", function() frame:Hide() end)
    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -48)
    scroll:SetPoint("BOTTOMRIGHT", -32, 44)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    box:SetWidth(450)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(box)
    opt.transferBox = box
    opt.transferApply = NativeButton(frame, "Import", 90, 22, function()
        local text = opt.transferBox:GetText()
        if opt.transferKind == "talents" then
            local plan, err = ns.ImportTalentPlan(text)
            if not plan then
                ns.Print(err or "Import failed.")
                return
            end
            KIND = "talents"
            opt.talentId = plan.id
            frame:Hide()
            local note = "Imported " .. plan.name .. "."
            if (plan.dropped or 0) > 0 then
                note = note .. " " .. plan.dropped .. " points were over the current limit and were left out."
            end
            plan.dropped = nil
            ns.Print(note)
            ns.RefreshOptions()
            return
        end
        local item, err = ns.ImportRotation(text)
        if not item then
            ns.Print(err or "Import failed.")
            return
        end
        KIND = item.kind
        opt.pickedId = item.id
        frame:Hide()
        ns.Print("Imported " .. item.name .. " for " .. (ns.CLASS_NAMES[item.class] or item.class) .. ".")
        ns.RefreshOptions()
    end)
    opt.transferApply:SetPoint("BOTTOMRIGHT", -16, 12)
    opt.transfer = frame
end

function ns.BuildRules(parent)
    local frame = CreateFrame("Frame", "RotationHelperEvolveRules", parent, "BackdropTemplate")
    frame:SetSize(480, 560)
    frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(math.max((parent:GetFrameLevel() or 1) + 18, 618))
    ns.UIBackdrop(frame)
    frame:Hide()
    Escape("RotationHelperEvolveRules")
    ns.UITitle(frame, "Rules")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("CENTER", frame, "TOPRIGHT", -16, -15)
    close:SetScript("OnClick", function() frame:Hide() end)
    local note = Font(frame, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 16, 10)
    note:SetPoint("BOTTOMRIGHT", -16, 10)
    note:SetJustifyH("LEFT")
    note:SetText("Right click clears. Shift click sets the spell. Control click sets the second spell on Unless.")
    local scroll, child = Scroll(frame)
    scroll:SetPoint("TOPLEFT", 12, -40)
    scroll:SetPoint("BOTTOMRIGHT", -28, 32)
    opt.ruleChild = child
    opt.ruleButtons = {}
    opt.ruleHeads = {}
    for i = 1, #RULES do
        local rule = RULES[i]
        if rule.head then
            local head = Font(child, "OVERLAY", "GameFontNormalSmall")
            head:SetText(rule.head)
            opt.ruleHeads[#opt.ruleHeads + 1] = head
        else
            local button = Button(child, "", 430, function(self, mouseButton)
                ApplyRule(self.rule, mouseButton)
            end)
            button:SetHeight(22)
            button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            button.label:ClearAllPoints()
            button.label:SetPoint("LEFT", 8, 0)
            button.label:SetPoint("RIGHT", -8, 0)
            button.label:SetJustifyH("LEFT")
            button.rule = rule
            opt.ruleButtons[#opt.ruleButtons + 1] = button
        end
    end
    opt.rulesFrame = frame
end

function ns.ShowSpellPicker(callback, includeAuras)
    if not opt.entry or opt.entry.builtin then return end
    if ns.RebuildSpellBook then ns.RebuildSpellBook() end
    opt.pickCallback = callback
    opt.pickAuras = includeAuras and true or false
    opt.search:SetText("")
    opt.picker:Show()
    ns.RefreshSpellPicker()
end

function ns.RefreshSpellPicker()
    local query = opt.search:GetText()
    query = query and query:lower() or ""
    local catalog = ns.SpellCatalog and ns.SpellCatalog(opt.pickAuras) or {}
    local shown = {}
    local macros = ns.MacroList and ns.MacroList() or {}
    if not opt.pickAuras then
        for i = 1, #macros do
        local item = macros[i]
        local name = (item.name or ""):lower()
        if query == "" or name:find(query, 1, true) then
            shown[#shown + 1] = {
                key = item.name,
                name = "Macro: " .. item.name,
                icon = item.icon,
                macro = item.name,
                known = true,
            }
        end
        end
    end
    for i = 1, #catalog do
        local item = catalog[i]
        local name = (item.name or item.key or ""):lower()
        if query == "" or name:find(query, 1, true) then shown[#shown + 1] = item end
    end
    local y = 0
    for i = 1, #shown do
        local item = shown[i]
        local button = opt.spellButtons[i]
        if not button then
            button = Button(opt.spellChild, "", 360, function(self)
                local callback = opt.pickCallback
                opt.picker:Hide()
                if callback then callback(self.spellKey, self.spellId, self.macroName) end
            end)
            button:SetHeight(30)
            button.iconSize = 22
            opt.spellButtons[i] = button
        end
        button:Show()
        button.spellKey = item.key
        button.spellId = item.spellId
        button.macroName = item.macro
        local label = item.name or item.key
        if not item.known then label = label .. "    not learned" end
        button:SetText("")
        if item.macro then
            AttachIcon(button, button.iconSize or 24)
            button.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            button.icon:Show()
        else
            PaintIcon(button, item.spellId, item.key)
        end
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", 34, 0)
        button.label:SetPoint("RIGHT", -6, 0)
        button.label:SetJustifyH("LEFT")
        button.label:SetText(label)
        button:SetWidth(360)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 0, y)
        y = y - 32
    end
    for i = #shown + 1, #opt.spellButtons do opt.spellButtons[i]:Hide() end
    opt.spellChild:SetSize(360, math.max(40, -y))
end

function ns.ShowTransfer(importing)
    ns.BuildOptions()
    if not importing and KIND == "talents" and not ns.FindTalentPlan(opt.talentId) then
        ns.Print("Create a talent plan first.")
        return
    end
    opt.transferKind = KIND
    opt.transfer:Show()
    Shown(opt.transferApply, importing)
    opt.transferTitle:SetText(importing and "Import" or "Export")
    if importing then
        opt.transferBox:SetText("")
    else
        local text
        if KIND == "talents" then
            text = ns.ExportTalentPlan(ns.FindTalentPlan(opt.talentId))
        else
            text = ns.ExportRotation(opt.entry)
        end
        opt.transferBox:SetText(text)
        local lines = 1
        for _ in tostring(text):gmatch("\n") do lines = lines + 1 end
        opt.transferBox:SetHeight(math.max(240, lines * 16))
        opt.transferBox:HighlightText()
    end
    opt.transferBox:SetFocus()
end

local function CloseBlizzardOptions()
    local panels = { SettingsPanel, InterfaceOptionsFrame, GameMenuFrame }
    for i = 1, #panels do
        local panel = panels[i]
        if panel and panel.IsShown and panel:IsShown() then
            if type(HideUIPanel) == "function" then
                HideUIPanel(panel)
            end
            if panel.IsShown and panel:IsShown() then
                panel:Hide()
            end
        end
    end
end

function ns.ShowTalentPlan(id)
    ns.BuildOptions()
    KIND = "talents"
    TALENT_VIEW = "plans"
    if id then opt.talentId = id end
    ns.ShowOptions()
end

function ns.ShowMetaBuilds()
    ns.BuildOptions()
    KIND = "talents"
    TALENT_VIEW = "meta"
    opt.metaSpec = nil
    opt.metaBuild = nil
    ns.ShowOptions()
end

function ns.ToggleMetaBuilds()
    if opt.frame and opt.frame:IsShown() and KIND == "talents" and TALENT_VIEW == "meta" then
        opt.frame:Hide()
    else
        ns.ShowMetaBuilds()
    end
end

function ns.ShowOptions()
    ns.BuildOptions()
    if ns.RebuildSpellBook then ns.RebuildSpellBook() end
    if ns.ScanBars then ns.ScanBars() end
    CloseBlizzardOptions()
    opt.frame:Show()
    ns.RefreshOptions()
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            CloseBlizzardOptions()
            if opt.frame and not opt.frame:IsShown() then opt.frame:Show() end
        end)
    end
end

function ns.ToggleOptions()
    if opt.frame and opt.frame:IsShown() then
        opt.frame:Hide()
    else
        ns.ShowOptions()
    end
end

local panel = CreateFrame("Frame")
panel.name = "Rotation Helper Evolve"
panel:Hide()
local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("Rotation Helper Evolve")
local note = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
note:SetWidth(500)
note:SetJustifyH("LEFT")
note:SetText("Rotations, situational highlights, and talent plans for this character. A custom step can be one of your macros. Built-in lists stay available.")
local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
open:SetSize(180, 24)
open:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -16)
open:SetText("Open settings")
open:SetScript("OnClick", function()
    if ns.ShowOptions then ns.ShowOptions() end
end)

if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
end
