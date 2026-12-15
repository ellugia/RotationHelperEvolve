local _, ns = ...

-- A strip of icons on the screen: the next spell, the AoE pick (Dual), the one
-- after it, and the situational glows. Each icon can show its bar key. It only
-- shows icons. It never casts. The frame border of each icon uses the colour of
-- its mode from the Settings tab.
--
-- Icons keep their identity between updates. When the next spell is used, the
-- icon that stays slides and grows into its new place, the icon that is gone
-- swells and fades, and a new icon fades in.

local MAX_EXTRA = 7
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local KEY_REFRESH = 2
local SPEED = 14        -- how fast icons move: higher is quicker
local POP = 1.3         -- an icon that is gone swells by this much while it fades
local ENTER_SHIFT = 16  -- a new icon slides in from this far to the right

local frame
local slots = {}
local caption
local frameW, frameH
local layoutSize
local previewUntil
local shown = false
local snapNext = false
local textureStale = false

local function Place()
    if not frame then return end
    local point = ns.Setting("point")
    frame:ClearAllPoints()
    if type(point) == "table" then
        frame:SetPoint(point[1] or "LEFT", UIParent, point[2] or "CENTER", point[3] or 0, point[4] or 0)
    else
        frame:SetPoint("LEFT", UIParent, "CENTER", -80, -150)
    end
end

local function MakeSlot()
    local slot = CreateFrame("Frame", nil, frame)
    -- Layers from the back: dark shadow, mode colour ring, dark inner edge, icon, light bevel line.
    local shadow = slot:CreateTexture(nil, "BACKGROUND", nil, 0)
    shadow:SetPoint("TOPLEFT", -3, 3)
    shadow:SetPoint("BOTTOMRIGHT", 3, -3)
    shadow:SetColorTexture(0, 0, 0, 0.85)
    local border = slot:CreateTexture(nil, "BACKGROUND", nil, 1)
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(1, 1, 1, 1)
    local inner = slot:CreateTexture(nil, "BACKGROUND", nil, 2)
    inner:SetAllPoints(slot)
    inner:SetColorTexture(0, 0, 0, 1)
    local icon = slot:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local bevel = slot:CreateTexture(nil, "OVERLAY")
    bevel:SetPoint("TOPLEFT", 1, -1)
    bevel:SetPoint("TOPRIGHT", -1, -1)
    bevel:SetHeight(1)
    bevel:SetColorTexture(1, 1, 1, 0.35)
    local key = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    key:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
    key:SetJustifyH("RIGHT")
    key:SetShadowColor(0, 0, 0, 1)
    key:SetShadowOffset(1, -1)
    slot.border = border
    slot.icon = icon
    slot.key = key
    -- Animation state: x and side are where the icon is now, tx and tside where it is going.
    slot.x, slot.side, slot.alpha = 0, 40, 0
    slot.tx, slot.tside, slot.talpha = 0, 40, 0
    slot.live = false
    slot.dying = false
    slot:Hide()
    return slot
end

local function Apply(slot)
    slot:SetSize(slot.side, slot.side)
    slot:ClearAllPoints()
    slot:SetPoint("LEFT", frame, "LEFT", slot.x + 2, 0)
    slot:SetAlpha(slot.alpha)
end

local function Approach(current, target, k, epsilon)
    local d = target - current
    if d < epsilon and d > -epsilon then return target end
    return current + d * k
end

local function Animate(_, elapsed)
    if elapsed > 0.1 then elapsed = 0.1 end
    local k = 1 - math.exp(-SPEED * elapsed)
    local visible = false
    for i = 1, #slots do
        local slot = slots[i]
        if slot:IsShown() then
            local x = Approach(slot.x, slot.tx, k, 0.3)
            local side = Approach(slot.side, slot.tside, k, 0.3)
            local alpha = Approach(slot.alpha, slot.talpha, k, 0.02)
            if x ~= slot.x or side ~= slot.side or alpha ~= slot.alpha then
                slot.x, slot.side, slot.alpha = x, side, alpha
                Apply(slot)
            end
            if slot.dying and alpha <= 0.02 then
                slot.dying = false
                slot:Hide()
            else
                visible = true
            end
        end
    end
    if not visible and frame:IsShown() then
        frame:Hide()
        shown = false
    end
end

local function BuildFrame()
    if frame then return end
    frame = CreateFrame("Frame", "RotationHelperEvolveOverlay", UIParent)
    frame:SetSize(60, 52)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if not ns.Setting("locked") then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        ns.SetSetting("point", { point, relative, x, y })
    end)
    frame:SetScript("OnEnter", function(self)
        if ns.Setting("locked") then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Rotation Helper Evolve", 1, 0.82, 0.2)
        GameTooltip:AddLine("Drag to move. Lock it in Settings.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame:SetScript("OnUpdate", Animate)
    caption = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    caption:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -4)
    caption:SetJustifyH("LEFT")
    frame:EnableMouse(false)
    frame:Hide()
    Place()
end

local function IconFor(item)
    if item.icon then return item.icon end
    if item.macro and ns.MacroIndex and type(GetMacroInfo) == "function" then
        local index = ns.MacroIndex(item.macro)
        if index > 0 then
            local ok, _, texture = ns.Call(GetMacroInfo, index)
            texture = ok and ns.V(texture) or nil
            if texture then return texture end
        end
    end
    if item.spellId and ns.SpellIcon then
        local icon = ns.SpellIcon(item.spellId)
        if icon then return icon end
    end
    return QUESTION
end

local function DemoItems()
    local first = { name = "Next spell", icon = "Interface\\Icons\\Spell_Holy_HolyBolt" }
    local second = { name = "Then this", icon = "Interface\\Icons\\Spell_Holy_SealOfMight" }
    local aoe = { name = "AoE pick", reason = "AoE", icon = "Interface\\Icons\\Ability_Warrior_Cleave" }
    local extras = {
        { name = "Buff", reason = "Buff", icon = "Interface\\Icons\\Spell_Holy_SealOfMight" },
        { name = "Interrupt", reason = "Interrupt", icon = "Interface\\Icons\\Ability_Kick" },
        { name = "Shield", reason = "Shield", icon = "Interface\\Icons\\Ability_Warrior_ShieldWall" },
        { name = "Dispel", reason = "Dispel", icon = "Interface\\Icons\\Spell_Holy_DispelMagic" },
        { name = "Root", reason = "Root", icon = "Interface\\Icons\\Spell_Nature_EarthBind" },
        { name = "Stance", reason = "Stance", icon = "Interface\\Icons\\Spell_Holy_DevotionAura" },
        { name = "Also", reason = "Also", icon = "Interface\\Icons\\Ability_Warrior_Cleave" },
    }
    return first, second, extras, aoe
end

-- The icon is gone: it swells a little and fades where it stands.
local function Retire(slot)
    slot.live = false
    slot.dying = true
    local side = slot.side * POP
    slot.tx = slot.x - (side - slot.side) / 2
    slot.tside = side
    slot.talpha = 0
end

-- Nothing to show: every icon fades out, then the frame hides itself.
local function FadeOut()
    if not frame or not shown then return end
    for i = 1, #slots do
        if slots[i].live then Retire(slots[i]) end
    end
    if caption.rhText ~= "" then
        caption.rhText = ""
        caption:SetText("")
    end
    if frame.rhMouse then
        frame.rhMouse = false
        frame:EnableMouse(false)
    end
end

local function SameSpell(a, b)
    if not a or not b then return false end
    if a.macro or b.macro then return a.macro == b.macro end
    return a.spellId ~= nil and a.spellId == b.spellId
end

local function CaptionText(first)
    if not first or not ns.Setting("showText") then return "" end
    local text = first.name or ""
    if first.reason then text = first.reason .. ": " .. text end
    if first.forName then text = text .. " for " .. first.forName end
    return text
end

local function IconKey(item)
    return item.macro or item.spellId or item.icon
end

-- first, second: the two recommendations. extras: situational glows. aoe: the AoE pick (Dual only).
function ns.OverlayUpdate(first, second, extras, aoe)
    local preview = previewUntil and GetTime() < previewUntil
    if previewUntil and not preview then previewUntil = nil end
    if preview then first, second, extras, aoe = DemoItems() end

    local on = preview or ns.Setting("overlay") ~= false
    if on and not preview and ns.Setting("combatOnly") and not ns.InCombat() then on = false end
    if not on then
        FadeOut()
        return
    end

    local list = {}
    if first then list[#list + 1] = { item = first, big = true } end
    if second and ns.Setting("showSecond") and not SameSpell(first, second) then
        list[#list + 1] = { item = second }
    end
    if aoe and not SameSpell(first, aoe) and not SameSpell(second, aoe) then
        list[#list + 1] = { item = { spellId = aoe.spellId, name = aoe.name, macro = aoe.macro, key = aoe.key, icon = aoe.icon, reason = "AoE" } }
    end
    if ns.Setting("showExtras") and type(extras) == "table" then
        local added = 0
        for i = 1, #extras do
            local item = extras[i]
            if added >= MAX_EXTRA then
                break
            end
            local duplicate = false
            for n = 1, #list do
                if SameSpell(list[n].item, item) then duplicate = true end
            end
            if not duplicate then
                list[#list + 1] = { item = item }
                added = added + 1
            end
        end
    end
    if #list == 0 then
        FadeOut()
        return
    end

    BuildFrame()
    if not frame then return end
    local size = tonumber(ns.Setting("size")) or 48
    local small = math.floor(size * 0.7)
    local wasShown = shown
    local snap = snapNext or layoutSize ~= size or not wasShown
    layoutSize = size
    snapNext = false

    -- Pair each icon with the slot that already shows it, so it moves instead of being redrawn.
    local used = {}
    local assigned = {}
    for i = 1, #list do
        local key = IconKey(list[i].item)
        for n = 1, #slots do
            local slot = slots[n]
            if slot.live and not used[slot] and slot.rhKey == key then
                assigned[i] = slot
                used[slot] = true
                break
            end
        end
    end
    for n = 1, #slots do
        if slots[n].live and not used[slots[n]] then Retire(slots[n]) end
    end
    local newSlots = {}
    for i = 1, #list do
        if not assigned[i] then
            local slot
            for n = 1, #slots do
                if not slots[n].live and not slots[n]:IsShown() then
                    slot = slots[n]
                    break
                end
            end
            if not slot then
                slot = MakeSlot()
                slots[#slots + 1] = slot
            end
            slot.live = true
            slot.dying = false
            slot.rhKey = nil
            assigned[i] = slot
            newSlots[slot] = true
        end
    end

    local now = GetTime()
    local showKeys = ns.Setting("keybindText") ~= false
    local x = 0
    for i = 1, #list do
        local slot = assigned[i]
        local item = list[i].item
        local side = list[i].big and size or small
        slot.tx, slot.tside, slot.talpha = x, side, 1
        x = x + side + (list[i].big and 12 or 8)
        if newSlots[slot] then
            if snap then
                slot.x, slot.side = slot.tx, slot.tside
            else
                slot.x, slot.side = slot.tx + ENTER_SHIFT, slot.tside * 0.8
            end
            slot.alpha = 0
            Apply(slot)
        elseif snap then
            slot.x, slot.side, slot.alpha = slot.tx, slot.tside, 1
            Apply(slot)
        end

        local iconKey = IconKey(item)
        if slot.rhKey ~= iconKey or slot.rhMacro ~= item.macro or textureStale then
            slot.rhKey = iconKey
            slot.rhMacro = item.macro
            slot.icon:SetTexture(IconFor(item))
        end
        local color = ns.KindColor(ns.KindOf(item))
        if slot.rhColor ~= color then
            slot.rhColor = color
            slot.border:SetColorTexture(color[1], color[2], color[3], 1)
        end
        -- The bar key is read from the bar button, at most every few seconds.
        local keyText = ""
        if showKeys then
            if slot.rhKeyFor ~= iconKey or now - (slot.rhKeyAt or 0) > KEY_REFRESH then
                slot.rhKeyFor = iconKey
                slot.rhKeyAt = now
                slot.rhKeyText = (ns.KeyText and ns.KeyText(item.spellId, item.name, item.macro)) or ""
            end
            keyText = slot.rhKeyText or ""
        end
        if slot.key.rhText ~= keyText then
            slot.key.rhText = keyText
            slot.key:SetText(keyText)
        end
        if not slot:IsShown() then slot:Show() end
    end
    textureStale = false

    local width = math.max(x - 8 + 4, 8)
    local height = size + 4
    if width ~= frameW or height ~= frameH then
        frameW, frameH = width, height
        frame:SetSize(width, height)
    end

    local text = CaptionText(list[1].big and first or nil)
    if caption.rhText ~= text then
        caption.rhText = text
        caption:SetText(text)
    end

    local movable = not ns.Setting("locked")
    if frame.rhMouse ~= movable then
        frame.rhMouse = movable
        frame:EnableMouse(movable)
    end
    if not shown then
        shown = true
        frame:Show()
    end
end

-- Shows every mode for a few seconds, so the colours and the position can be set
-- without waiting for a fight.
function ns.OverlayPreview()
    if previewUntil and GetTime() < previewUntil then
        previewUntil = nil
    else
        previewUntil = GetTime() + 12
    end
    ns.OverlayUpdate(nil, nil, nil)
    return previewUntil ~= nil
end

function ns.OverlayResetPosition()
    ns.SetSetting("point", ns.SettingDefault("point"))
    Place()
end

-- Settings changed. Lay the strip out again and redraw with the new colours.
function ns.OverlayRefresh()
    snapNext = true
    textureStale = true
    for i = 1, #slots do
        slots[i].rhColor = nil
        slots[i].rhKeyFor = nil
    end
    if frame then Place() end
end
