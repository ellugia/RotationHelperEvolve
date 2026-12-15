local _, ns = ...

local opt = { cards = {}, labels = {}, adds = {}, rails = {}, knots = {}, counts = {} }
local KIND = "rotation"
local CARD_H, CARD_OPEN_H, CARD_GAP, INDENT = 74, 148, 14, 26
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

local function Panel(frame)
    if ns.UIInset then
        ns.UIInset(frame)
        return
    end
    if not frame.SetBackdrop then return end
    frame:SetBackdrop(FLAT)
    frame:SetBackdropColor(0.03, 0.025, 0.02, 1)
    frame:SetBackdropBorderColor(0.32, 0.25, 0.14, 1)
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
    { key = "variant", label = "Variant", kind = "variant" },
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

local function VariantKeys()
    local class = ns.Class()
    local specs = ns.BuiltinSpecs and ns.BuiltinSpecs(class) or {}
    local keys, seen = {}, {}
    for i = 1, #specs do
        local kinds = ns.VariantsFor and ns.VariantsFor(class, specs[i])
        if kinds then
            for j = 1, #kinds do
                if not seen[kinds[j]] then
                    seen[kinds[j]] = true
                    keys[#keys + 1] = kinds[j]
                end
            end
        end
    end
    return keys
end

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
    if rule.kind == "variant" then
        local label = value and ns.VariantLabel and ns.VariantLabel(value) or value
        return rule.label .. ": " .. (label or "off")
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
    elseif rule.kind == "variant" then
        node.variant = Cycle(WithOff(VariantKeys()), node.variant)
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
            local hide = rule.kind == "variant" and #VariantKeys() == 0
            if hide then
                button:Hide()
            else
                button:Show()
                button.rule = rule
                button:SetText(RuleText(node, rule))
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", 0, y)
                y = y - 24
            end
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
    card:SetSize(530, CARD_H)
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
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(32, 32)
    card.icon:SetPoint("TOPLEFT", 12, -10)
    card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.title = Font(card, "OVERLAY", "GameFontHighlight")
    card.title:SetPoint("TOPLEFT", 52, -8)
    card.title:SetPoint("RIGHT", -186, 0)
    local band = card:CreateTexture(nil, "BORDER")
    band:SetPoint("TOPLEFT", 52, -32)
    band:SetPoint("RIGHT", -8, 0)
    band:SetHeight(22)
    band:SetColorTexture(0.02, 0.018, 0.015, 1)
    card.cond = Font(card, "OVERLAY", "GameFontDisableSmall")
    card.cond:SetPoint("LEFT", band, "LEFT", 6, 0)
    card.cond:SetPoint("RIGHT", band, "RIGHT", -6, 0)
    card.cond:SetJustifyH("LEFT")
    card.up = Button(card, "Up", 36, function(self) MoveBlock(-1, self:GetParent().node) end)
    card.up:SetPoint("TOPRIGHT", -78, -8)
    card.down = Button(card, "Down", 44, function(self) MoveBlock(1, self:GetParent().node) end)
    card.down:SetPoint("TOPRIGHT", -30, -8)
    card.remove = Button(card, "X", 22, function(self) RemoveBlock(self:GetParent().node) end)
    card.remove:SetPoint("TOPRIGHT", -4, -8)
    card.toggle = Button(card, "On", 46, function(self) ToggleBlock(self:GetParent().node) end)
    card.toggle:SetPoint("TOPRIGHT", -128, -8)
    return card
end

local function PaintCard(card, selected, accent, disabled)
    if card.SetBackdropColor then
        if disabled then
            card:SetBackdropColor(0.05, 0.05, 0.045, 0.75)
        elseif selected then
            card:SetBackdropColor(0.16, 0.12, 0.05, 1)
        else
            card:SetBackdropColor(0.07, 0.06, 0.05, 1)
        end
        card:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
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
    width = width or (530 - depth * INDENT)
    local open = editable and opt.selected == node
    local h = open and CARD_OPEN_H or CARD_H
    local card = Take("cards", MakeCard)
    card.node = node
    card:SetSize(width, h)
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", opt.stepChild, "TOPLEFT", originX, cur.y)
    local knot = Take("knots", MakeKnot)
    knot:ClearAllPoints()
    knot:SetPoint("CENTER", opt.stepChild, "TOPLEFT", originX - 12, cur.y - 18)
    if node.branch then knot:SetColorTexture(BRANCH_ACCENT[1], BRANCH_ACCENT[2], BRANCH_ACCENT[3], 1)
    else knot:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) end

    local accent = GOLD
    if node.branch then
        node.yes = node.yes or {}
        node.no = node.no or {}
        accent = BRANCH_ACCENT
        card.icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
        card.title:ClearAllPoints()
        card.title:SetPoint("TOPLEFT", 52, -8)
        card.title:SetPoint("RIGHT", -(editable and 186 or 8), 0)
        card.title:SetText("If")
        card.title:SetTextColor(0.92, 0.84, 1)
        card.cond:SetText(ns.StepSummary(node))
        card.cond:SetTextColor(0.72, 0.68, 0.58)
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
        card.title:SetPoint("TOPLEFT", 52, -8)
        card.title:SetPoint("RIGHT", -(editable and 186 or 8), 0)
        card.title:SetText(node.macro or node.spell or "?")
        if node.disabled then card.title:SetTextColor(0.45, 0.42, 0.38)
        else card.title:SetTextColor(1, 0.9, 0.7) end
        local sentence = ns.StepSummary(node)
        if node.macro then
            if macroMissing then sentence = sentence .. "  ·  missing macro"
            elseif not onBar then sentence = sentence .. "  ·  not on a bar" end
        elseif not spellId then sentence = sentence .. "  ·  not learned"
        elseif not onBar then sentence = sentence .. "  ·  not on a bar" end
        card.cond:SetText(sentence)
        if not spellId or not onBar then card.cond:SetTextColor(1, 0.62, 0.28)
        else card.cond:SetTextColor(0.72, 0.68, 0.58) end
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
    width = width or (530 - depth * INDENT)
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
    if KIND == "talents" then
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
        local limit = ns.TalentPointLimit and ns.TalentPointLimit()
        if limit and ns.TalentPlanPoints and ns.TalentPlanPoints(plan) >= limit then return end
        plan.ranks[button.talentKey] = now + 1
        plan.order[#plan.order + 1] = button.talentKey
    end
    if ns.ClampTalentPlan then ns.ClampTalentPlan(plan) end
    if ns.SyncTalentOrder then ns.SyncTalentOrder(plan) end
    ns.RefreshOptions()
end

local function RefreshTalents()
    opt.counts = {}
    opt.openCard = nil
    opt.entry = nil
    HideUnused("cards")
    HideUnused("labels")
    HideUnused("adds")
    HideUnused("rails")
    RefreshStepControls(false)
    opt.rotationTab.rhSelected = false
    opt.situationTab.rhSelected = false
    opt.talentTab.rhSelected = true
    ns.UIPaint(opt.rotationTab, false)
    ns.UIPaint(opt.situationTab, false)
    ns.UIPaint(opt.talentTab, true)
    opt.newButton:SetText("New")
    opt.copyButton:SetText("From me")
    opt.useButton:SetText("Apply")
    Shown(opt.exportButton, true)
    Shown(opt.importButton, true)
    Shown(opt.deleteButton, true)
    Shown(opt.defaultButton, true)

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

    local y = 0
    for i = 1, #visible do
        local item = visible[i]
        local button = opt.listButtons[i]
        if not button then
            button = Button(opt.listChild, "", 240, SelectListed)
            button:SetHeight(36)
            button.sub = button:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            button.sub:SetPoint("BOTTOMLEFT", 8, 3)
            button.sub:SetPoint("BOTTOMRIGHT", -6, 3)
            button.sub:SetJustifyH("LEFT")
            opt.listButtons[i] = button
        end
        button:SetScript("OnClick", SelectListed)
        button:Show()
        button.planId = item.id
        button.entryId = nil
        button.rhSelected = item.id == opt.talentId
        button:SetText("")
        button.label:ClearAllPoints()
        button.label:SetPoint("TOPLEFT", 8, -4)
        button.label:SetPoint("TOPRIGHT", -6, -4)
        button.label:SetJustifyH("LEFT")
        button.label:SetText(item.name or "My talents")
        local points = ns.TalentPlanPoints and ns.TalentPlanPoints(item) or 0
        local limit = ns.TalentPointLimit and ns.TalentPointLimit()
        local pointsText = limit and (points .. " / " .. limit) or (points .. " points")
        if defaultId and item.id == defaultId then pointsText = "Default · " .. pointsText end
        button.sub:SetText(pointsText)
        ns.UIPaint(button, button.rhSelected)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 0, y)
        button:SetWidth(240)
        y = y - 40
    end
    for i = #visible + 1, #opt.listButtons do opt.listButtons[i]:Hide() end
    opt.listChild:SetSize(240, math.max(40, -y))

    local plan = opt.talentId and ns.FindTalentPlan(opt.talentId) or nil
    opt.name:SetText(plan and plan.name or "")
    if plan then opt.name:Enable() else opt.name:Disable() end
    opt.tag:SetText("Talent plan")
    if opt.defaultButton then
        local chosen = defaultId and opt.talentId == defaultId
        opt.defaultButton.rhSelected = chosen and true or false
        ns.UIPaint(opt.defaultButton, opt.defaultButton.rhSelected)
    end
    if opt.frame then opt.frame:SetWidth(1180) end
    if opt.stepScroll then opt.stepScroll:Hide() end
    local trees = ns.ReadTalentTrees and ns.ReadTalentTrees() or nil
    if plan and trees and opt.treeHost and ns.RenderBuildTrees then
        if ns.TrimTalentPlan then ns.TrimTalentPlan(plan)
        elseif ns.ClampTalentPlan then ns.ClampTalentPlan(plan) end
        opt.treeHost:Show()
        local note = ns.RenderBuildTrees(opt.treeHost, {
            title = plan.name or "My talents",
            ranks = plan.ranks or {},
            pointLimit = ns.TalentPointLimit and ns.TalentPointLimit() or nil,
        }, EditPlanTalent)
        opt.hint:SetText(note or "")
    else
        if opt.treeHost then opt.treeHost:Hide() end
        if not trees then
            opt.hint:SetText("Open the talent window once so the trees can be read, then build the plan here.")
        else
            opt.hint:SetText("New starts a plan. Left click adds a point, right click removes one. Default is the plan on the talent window. One plan is the default on its own.")
        end
    end
end

local function PaintTabs()
    local tabs = {
        rotation = opt.rotationTab, situation = opt.situationTab,
        talents = opt.talentTab, settings = opt.settingsTab,
    }
    for kind, tab in pairs(tabs) do
        if tab then
            tab.rhSelected = KIND == kind
            ns.UIPaint(tab, tab.rhSelected)
        end
    end
end

function ns.RefreshOptions()
    if not opt.frame then return end
    PaintTabs()
    -- The Settings tab has its own panel. The list, the editor and their buttons are not used there.
    local settings = KIND == "settings"
    Shown(opt.left, not settings)
    Shown(opt.right, not settings)
    Shown(opt.useButton, not settings)
    Shown(opt.newButton, not settings)
    Shown(opt.copyButton, not settings)
    Shown(opt.settingsHost, settings)
    if settings then
        Shown(opt.deleteButton, false)
        Shown(opt.exportButton, false)
        Shown(opt.importButton, false)
        Shown(opt.defaultButton, false)
        if opt.treeHost then opt.treeHost:Hide() end
        opt.frame:SetWidth(920)
        if ns.RefreshSettingsPanel then ns.RefreshSettingsPanel() end
        return
    end
    if KIND == "talents" then
        RefreshTalents()
        return
    end
    if opt.treeHost then opt.treeHost:Hide() end
    if opt.stepScroll then opt.stepScroll:Show() end
    if opt.frame then opt.frame:SetWidth(920) end
    opt.counts = {}
    opt.openCard = nil
    local class = ns.Class()
    local className = (ns.CLASS_NAMES and ns.CLASS_NAMES[class]) or "this character"
    opt.rotationTab.rhSelected = KIND == "rotation"
    opt.situationTab.rhSelected = KIND == "situation"
    if opt.talentTab then opt.talentTab.rhSelected = false end
    ns.UIPaint(opt.rotationTab, opt.rotationTab.rhSelected)
    ns.UIPaint(opt.situationTab, opt.situationTab.rhSelected)
    if opt.talentTab then ns.UIPaint(opt.talentTab, false) end
    opt.newButton:SetText("New")
    opt.copyButton:SetText("Duplicate")
    opt.useButton:SetText("Use this")
    Shown(opt.exportButton, true)
    Shown(opt.importButton, true)
    Shown(opt.defaultButton, false)
    local entries, entry = CurrentEntry()
    opt.entry = entry
    if entry then opt.pickedId = entry.id end
    local active = ns.SelectedId(KIND)
    local y = 0
    for i = 1, #entries do
        local item = entries[i]
        local button = opt.listButtons[i]
        if not button then
            button = Button(opt.listChild, "", 240, SelectListed)
            button:SetHeight(36)
            button.sub = button:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            button.sub:SetPoint("BOTTOMLEFT", 8, 3)
            button.sub:SetPoint("BOTTOMRIGHT", -6, 3)
            button.sub:SetJustifyH("LEFT")
            opt.listButtons[i] = button
        end
        button:SetScript("OnClick", SelectListed)
        button:Show()
        button.planId = nil
        button.entryId = item.id
        button.rhSelected = item.id == opt.pickedId
        local label = item.name or "Rotation"
        if item.builtin and KIND == "rotation" then label = label .. "   Built in" end
        button:SetText("")
        button.label:ClearAllPoints()
        button.label:SetPoint("TOPLEFT", 8, -4)
        button.label:SetPoint("TOPRIGHT", -6, -4)
        button.label:SetJustifyH("LEFT")
        button.label:SetText(label)
        button.sub:SetText(item.id == active and "In use" or (item.builtin and "Built in" or "Custom"))
        ns.UIPaint(button, button.rhSelected)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 0, y)
        button:SetWidth(240)
        y = y - 40
    end
    for i = #entries + 1, #opt.listButtons do opt.listButtons[i]:Hide() end
    opt.listChild:SetSize(240, math.max(40, -y))

    local editable = entry and not entry.builtin
    opt.name:SetText(entry and entry.name or "")
    if editable then opt.name:Enable() else opt.name:Disable() end
    opt.tag:SetText(entry and entry.builtin and "Built in" or "Custom")
    Shown(opt.deleteButton, editable)
    if entry and entry.builtin and KIND == "situation" then
        opt.hint:SetText("Built-in blocks: blue interrupt, orange shield, green dispel, violet root. Duplicate to edit. " .. className .. ".")
    elseif entry and not entry.builtin and KIND == "rotation" then
        opt.hint:SetText("Open a block, then Rules, for the same conditions as a built-in list. Right click clears a rule. Shift click sets its spell. " .. className .. ".")
    else
        opt.hint:SetText("Start is the top. Each node is the next cast. A condition splits into True and False. Up to N stacks casts that spell until the count. " .. className .. ".")
    end

    cur.y = -4
    local steps = entry and entry.steps or {}
    RenderColumn(steps, 0, "Start", editable, 28, 512)
    HideUnused("cards")
    HideUnused("labels")
    HideUnused("adds")
    HideUnused("rails")
    HideUnused("knots")
    opt.stepChild:SetSize(548, math.max(40, -cur.y + 8))
    RefreshStepControls(editable)
    if ns.RefreshRules then ns.RefreshRules() end
end

function ns.BuildOptions()
    if opt.frame then return end
    local frame = CreateFrame("Frame", "RotationHelperEvolveOptions", UIParent, "BackdropTemplate")
    frame:SetSize(920, 640)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    ns.UIBackdrop(frame)
    frame:Hide()
    Escape("RotationHelperEvolveOptions")
    opt.frame = frame
    ns.UITitle(frame, "Rotation Helper Evolve")
    local portrait = ns.UIPortrait(frame, 52)
    portrait:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("CENTER", frame, "TOPRIGHT", -16, -15)
    close:SetScript("OnClick", function() frame:Hide() end)

    opt.rotationTab = Button(frame, "Rotations", 120, function()
        KIND = "rotation"
        opt.pickedId = nil
        opt.selected = nil
        ns.RefreshOptions()
    end)
    opt.rotationTab:SetPoint("TOPLEFT", 56, -40)
    opt.situationTab = Button(frame, "Situational", 120, function()
        KIND = "situation"
        opt.pickedId = nil
        opt.selected = nil
        ns.RefreshOptions()
    end)
    opt.situationTab:SetPoint("LEFT", opt.rotationTab, "RIGHT", 6, 0)
    opt.talentTab = Button(frame, "Talents", 90, function()
        KIND = "talents"
        opt.selected = nil
        ns.RefreshOptions()
    end)
    opt.talentTab:SetPoint("LEFT", opt.situationTab, "RIGHT", 6, 0)
    opt.settingsTab = Button(frame, "Settings", 90, function()
        KIND = "settings"
        opt.selected = nil
        ns.RefreshOptions()
    end)
    opt.settingsTab:SetPoint("LEFT", opt.talentTab, "RIGHT", 6, 0)
    opt.useButton = Button(frame, "Use this", 110, function()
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
        ns.RefreshOptions()
    end)
    opt.useButton:SetPoint("TOPRIGHT", -16, -40)

    local left = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    left:SetPoint("TOPLEFT", 16, -72)
    left:SetSize(280, 500)
    opt.left = left
    Panel(left)
    local listScroll, listChild = Scroll(left)
    listScroll:SetPoint("TOPLEFT", 6, -6)
    listScroll:SetPoint("BOTTOMRIGHT", -28, 6)
    opt.listChild = listChild
    opt.listButtons = {}

    local right = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
    right:SetPoint("BOTTOMRIGHT", -16, 68)
    opt.right = right
    Panel(right)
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

    local stepScroll, stepChild = Scroll(right)
    stepScroll:SetPoint("TOPLEFT", 8, -46)
    stepScroll:SetPoint("BOTTOMRIGHT", -28, 36)
    opt.stepScroll = stepScroll
    opt.stepChild = stepChild
    opt.treeHost = CreateFrame("Frame", nil, right)
    opt.treeHost:SetPoint("TOPLEFT", 8, -46)
    opt.treeHost:SetPoint("BOTTOMRIGHT", -8, 36)
    opt.treeHost:Hide()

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

    opt.newButton = Button(frame, "New", 70, function()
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
    opt.newButton:SetPoint("BOTTOMLEFT", 16, 14)
    opt.copyButton = Button(frame, "Duplicate", 90, function()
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
    opt.copyButton:SetPoint("LEFT", opt.newButton, "RIGHT", 4, 0)
    opt.deleteButton = Button(frame, "Delete", 70, function()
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
    opt.deleteButton:SetPoint("LEFT", opt.copyButton, "RIGHT", 4, 0)
    opt.exportButton = Button(frame, "Export", 70, function() ns.ShowTransfer(false) end)
    opt.exportButton:SetPoint("LEFT", opt.deleteButton, "RIGHT", 4, 0)
    opt.importButton = Button(frame, "Import", 70, function() ns.ShowTransfer(true) end)
    opt.importButton:SetPoint("LEFT", opt.exportButton, "RIGHT", 4, 0)
    opt.defaultButton = Button(frame, "Default", 80, function()
        if KIND ~= "talents" then return end
        local plan = ns.FindTalentPlan(opt.talentId)
        if not plan then
            ns.Print("Create a talent plan first.")
            return
        end
        if ns.SetDefaultTalentPlan then ns.SetDefaultTalentPlan(plan.id) end
        ns.RefreshOptions()
    end)
    opt.defaultButton:SetPoint("LEFT", opt.importButton, "RIGHT", 4, 0)
    opt.defaultButton:Hide()

    ns.BuildSpellPicker(frame)
    ns.BuildTransfer(frame)
    ns.BuildRules(frame)
    if ns.BuildSettingsPanel then opt.settingsHost = ns.BuildSettingsPanel(frame) end
end

function ns.BuildSpellPicker(parent)
    local frame = CreateFrame("Frame", "RotationHelperEvolveSpellPicker", parent, "BackdropTemplate")
    frame:SetSize(420, 500)
    frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
    frame:SetFrameLevel(parent:GetFrameLevel() + 20)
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
    frame:SetFrameLevel(parent:GetFrameLevel() + 20)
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
    opt.transferApply = Button(frame, "Import", 90, function()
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
    frame:SetFrameLevel(parent:GetFrameLevel() + 18)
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
    if id then opt.talentId = id end
    ns.ShowOptions()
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
