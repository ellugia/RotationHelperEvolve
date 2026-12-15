local _, ns = ...

-- Poza walką, na przyjaznego gracza (siebie albo kogoś innego).
-- Osobne buffy idą po kolei: brakujący o najwyższym priorytecie, potem następny.
-- Grupa wykluczająca (aura, zbroja, aspekt, tarcza) dostaje jeden, najlepszy.
-- Blessing to osobny slot każdego paladyna: cudzy albo własny blessing celu
-- nie zamyka naszego slotu. Podpowiadamy inny rodzaj, którego na celu jeszcze nie ma.

local BUFF = { 0.45, 0.85, 1 }

local GREATER = {
    ["Blessing of Might"] = "Greater Blessing of Might",
    ["Blessing of Kings"] = "Greater Blessing of Kings",
    ["Blessing of Wisdom"] = "Greater Blessing of Wisdom",
}

local AURAS = {
    "Devotion Aura", "Retribution Aura", "Concentration Aura", "Sanctity Aura",
    "Fire Resistance Aura", "Frost Resistance Aura", "Shadow Resistance Aura",
}

local ASPECTS = {
    "Aspect of the Hawk", "Aspect of the Monkey", "Aspect of the Wild",
    "Aspect of the Cheetah", "Aspect of the Pack", "Aspect of the Beast",
}

local MAGE_ARMORS = { "Mage Armor", "Ice Armor", "Frost Armor" }
local SHIELDS = { "Lightning Shield", "Water Shield" }
local LOCK_ARMORS = { "Demon Armor", "Demon Skin" }

local nameCache = {}

local function add(found, item)
    if item then found[#found + 1] = item end
end

local function addSelf(found, item)
    if item then
        item.selfPrep = true
        found[#found + 1] = item
    end
end

local function IsSelf(unit)
    if type(UnitIsUnit) ~= "function" then return unit == "player" end
    local ok, same = ns.Call(UnitIsUnit, unit, "player")
    return ok and ns.V(same) and true or false
end

local function GroupCount()
    if type(GetNumGroupMembers) == "function" then
        local ok, count = ns.Call(GetNumGroupMembers)
        if ok then
            local number = tonumber(ns.V(count))
            if number then return number end
        end
    end
    local total = 0
    local saw = false
    if type(GetNumPartyMembers) == "function" then
        local ok, count = ns.Call(GetNumPartyMembers)
        if ok then
            saw = true
            total = total + (tonumber(ns.V(count)) or 0)
        end
    end
    if type(GetNumRaidMembers) == "function" then
        local ok, count = ns.Call(GetNumRaidMembers)
        if ok then
            saw = true
            total = total + (tonumber(ns.V(count)) or 0)
        end
    end
    if saw then return total end
    return nil
end

local function InGroup()
    local count = GroupCount()
    if count ~= nil then return count > 0 end
    if type(IsInGroup) == "function" then
        local ok, grouped = ns.Call(IsInGroup)
        if ok then
            local plain = ns.V(grouped)
            if plain == true or plain == 1 then return true end
            if plain == false or plain == 0 then return false end
        end
    end
    return false
end

ns.InGroup = InGroup

local function UsesMana(unit)
    if type(UnitPowerType) ~= "function" then return true end
    local ok, power = ns.Call(UnitPowerType, unit)
    if not ok then return true end
    power = ns.V(power)
    if power == nil then return true end
    return power == 0 or power == "MANA"
end

local CLASS_BY_ID = {
    [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE",
    [5] = "PRIEST", [7] = "SHAMAN", [8] = "MAGE", [9] = "WARLOCK", [11] = "DRUID",
}

local CLASS_BY_NAME = {
    warrior = "WARRIOR", wojownik = "WARRIOR",
    paladin = "PALADIN", paladyn = "PALADIN",
    hunter = "HUNTER", lowca = "HUNTER",
    rogue = "ROGUE", lotrzyk = "ROGUE", lotr = "ROGUE",
    priest = "PRIEST", kaplan = "PRIEST",
    shaman = "SHAMAN", szaman = "SHAMAN",
    mage = "MAGE", mag = "MAGE", magier = "MAGE",
    warlock = "WARLOCK", czarnoksieznik = "WARLOCK",
    druid = "DRUID", druide = "DRUID",
}

local function FoldClassName(value)
    value = ns.V(value)
    if type(value) ~= "string" or value == "" then return nil end
    value = value:lower()
    value = value:gsub("ą", "a"):gsub("ć", "c"):gsub("ę", "e"):gsub("ł", "l"):gsub("ń", "n"):gsub("ó", "o"):gsub("ś", "s"):gsub("ź", "z"):gsub("ż", "z")
    value = value:gsub("ä", "a"):gsub("ö", "o"):gsub("ü", "u"):gsub("é", "e"):gsub("è", "e")
    value = value:gsub("[^%a]", "")
    if value == "" then return nil end
    return value
end

local function ClassFromId(value)
    if value == nil then return nil end
    local plain = ns.V(value)
    local ok, text = pcall(string.format, "%d", plain ~= nil and plain or value)
    if not ok or type(text) ~= "string" then return nil end
    return CLASS_BY_ID[tonumber(text)]
end

local CLASS_TOKEN = {
    WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true,
    SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true,
}

local function ClassFromString(value)
    local folded = FoldClassName(value)
    if not folded then return nil end
    local upper = folded:upper()
    if CLASS_TOKEN[upper] then return upper end
    return CLASS_BY_NAME[folded]
end

local function ClassToken(unit)
    local function pick(a, b, c)
        return ClassFromString(b) or ClassFromString(a) or ClassFromId(c) or ClassFromId(b) or ClassFromId(a)
    end
    if type(UnitClass) == "function" then
        local ok, a, b, c = ns.Call(UnitClass, unit)
        if ok then
            local token = pick(a, b, c)
            if token then return token end
        end
    end
    if type(UnitClassBase) == "function" then
        local ok, a, b = ns.Call(UnitClassBase, unit)
        if ok then
            local token = pick(a, b, nil)
            if token then return token end
        end
    end
    return nil
end

local function Swimming()
    if type(IsSwimming) ~= "function" then return false end
    local ok, value = ns.Call(IsSwimming)
    return ok and ns.V(value) and true or false
end

local function Spec()
    local rot = (ns.ActiveRotation and ns.ActiveRotation()) or ns.Spec() or ""
    if ns.RH_BASE_SPEC and ns.RH_BASE_SPEC[rot] then rot = ns.RH_BASE_SPEC[rot] end
    return rot
end

local function SpellName(spellId)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = ns.Call(C_Spell.GetSpellInfo, spellId)
        if ok and type(info) == "table" then
            local name = ns.V(info.name)
            if type(name) == "string" then return name end
        end
    end
    if type(GetSpellInfo) == "function" then
        local ok, name = ns.Call(GetSpellInfo, spellId)
        name = ok and ns.V(name) or nil
        if type(name) == "string" then return name end
    end
end

local function NamesFor(key)
    local cached = nameCache[key]
    if cached then return cached.names, cached.id end
    local data = ns.SPELLS[key]
    local names = {}
    local seen = {}
    local function push(name)
        local norm = ns.Norm(name)
        if norm and not seen[norm] then
            seen[norm] = true
            names[#names + 1] = norm
        end
    end
    if data and data.names then
        for i = 1, #data.names do push(data.names[i]) end
    end
    if data and data.id then push(SpellName(data.id)) end
    if ns.LocaleEn() then push(key) end
    local id = data and data.id or nil
    if #names > 0 or not id then
        nameCache[key] = { names = names, id = id }
    end
    return names, id
end

-- Classic UnitAura puts the rank in the second return and the caster in the
-- eighth. The newer layout has no rank, so the caster is the seventh return.
-- Some clients leave that slot empty or put a player name there instead of a
-- unit token, so a number is never treated as the caster.
local function ReadLegacyAura(unit, index)
    local reader = UnitAura
    if type(reader) ~= "function" then reader = UnitBuff end
    if type(reader) ~= "function" then return nil end
    local filter = reader == UnitAura and "HELPFUL" or nil
    local ok, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12
    if filter then
        ok, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12 = ns.Call(reader, unit, index, filter)
    else
        ok, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12 = ns.Call(reader, unit, index)
    end
    if (not ok or type(ns.V(r1)) ~= "string") and type(UnitBuff) == "function" and reader ~= UnitBuff then
        ok, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12 = ns.Call(UnitBuff, unit, index)
    end
    local name = ok and ns.V(r1) or nil
    if type(name) ~= "string" then return nil end
    r2, r7, r8 = ns.V(r2), ns.V(r7), ns.V(r8)
    r10, r11, r12 = ns.V(r10), ns.V(r11), ns.V(r12)
    local source, spellId
    if type(r2) == "number" then
        source, spellId = r7, r10
    else
        source, spellId = r8, r11
    end
    local values = { r2, ns.V(r3), ns.V(r4), ns.V(r5), ns.V(r6), r7, r8, ns.V(r9), r10, r11, r12 }
    if type(source) ~= "string" or source == "" then
        for i = 1, #values do
            local value = values[i]
            if type(value) == "string" and value ~= "" and value ~= name
                and not value:find("Interface\\", 1, true)
                and not value:find("^[Rr]ank") and not value:find("^[Rr]anga") then
                source = value
                break
            end
        end
    end
    if type(spellId) ~= "number" or spellId < 1 then
        spellId = nil
        for i = #values, 1, -1 do
            local value = values[i]
            if type(value) == "number" and value > 1000 then
                spellId = value
                break
            end
        end
    end
    return name, spellId, source
end

local function ReadAura(unit, index)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, aura = ns.Call(C_UnitAuras.GetAuraDataByIndex, unit, index, "HELPFUL")
        if not ok or type(aura) ~= "table" then return nil, nil, nil, nil, "end" end
        local name = ns.V(aura.name)
        if type(name) ~= "string" then return nil, nil, nil, nil, "skip" end
        local source = ns.V(aura.sourceUnit)
        if type(source) ~= "string" or source == "" then source = ns.V(aura.unitCaster) end
        local fromPlayer = ns.V(aura.isFromPlayerOrPlayerPet)
        local spellId = ns.V(aura.spellId)
        if source == nil and fromPlayer == nil then
            local _, legacyId, legacySource = ReadLegacyAura(unit, index)
            source = legacySource
            if spellId == nil then spellId = legacyId end
        end
        return name, spellId, source, fromPlayer, "ok"
    end
    local name, spellId, source = ReadLegacyAura(unit, index)
    if not name then return nil, nil, nil, nil, "end" end
    return name, spellId, source, nil, "ok"
end

local function UnitKey(unit)
    if type(UnitGUID) == "function" then
        local ok, guid = ns.Call(UnitGUID, unit)
        guid = ok and ns.V(guid) or nil
        if type(guid) == "string" and guid ~= "" then return guid end
    end
    if type(UnitName) == "function" then
        local ok, name = ns.Call(UnitName, unit)
        name = ok and ns.V(name) or nil
        if type(name) == "string" and name ~= "" then return name end
    end
end

-- fromPlayer only says "cast by some player" (isFromPlayerOrPlayerPet), so it
-- is never proof that we cast it. The caster unit decides whether it is ours.
local function Owner(source, fromPlayer, unit)
    if type(source) == "string" and source ~= "" then
        if source:find("Interface\\", 1, true) or source:find("^[Rr]ank") or source:find("^[Rr]anga") then
            return "unknown"
        end
        if source == "player" then return "mine" end
        if type(UnitIsUnit) == "function" then
            local ok, same = ns.Call(UnitIsUnit, source, "player")
            if ok and ns.V(same) then return "mine" end
        end
        if type(UnitName) == "function" then
            local ok, playerName = ns.Call(UnitName, "player")
            playerName = ok and ns.V(playerName) or nil
            if playerName and source == playerName then return "mine" end
        end
        return "other"
    end
    if fromPlayer == false or fromPlayer == 0 then return "other" end
    return "unknown"
end

-- nil means the client hid the boolean. A hidden value is not a "no".
local function PlainFlag(value)
    local plain = ns.V(value)
    if plain == true or plain == 1 then return true end
    if plain == false or plain == 0 then return false end
    return nil
end

local function SourceGone(source)
    if type(source) ~= "string" then return false end
    if not (source:match("^party%d+$") or source:match("^raid%d+$")
        or source:match("^partypet%d+$") or source:match("^raidpet%d+$")) then
        return false
    end
    if type(UnitExists) ~= "function" then return false end
    local ok, exists = ns.Call(UnitExists, source)
    return ok and ns.V(exists) == false
end

local function AurasHidden()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, secret = ns.Call(C_Secrets.ShouldAurasBeSecret)
        if ok and ns.V(secret) == true then return true end
    end
    return false
end

local function PlainSpellId(value)
    if type(value) ~= "number" then return nil end
    local ok, text = pcall(string.format, "%d", value)
    if not ok or type(text) ~= "string" then return nil end
    local id = tonumber(text)
    if not id or id < 1 then return nil end
    return id
end

local function AuraToken(row)
    return tostring(PlainSpellId(row.spellId) or 0) .. "\0" .. (ns.Norm(row.name) or "")
end

local function SameAura(a, b)
    local nameA, nameB = ns.Norm(a.name), ns.Norm(b.name)
    if nameA and nameA ~= "" and nameA == nameB then return true end
    local idA, idB = PlainSpellId(a.spellId), PlainSpellId(b.spellId)
    return idA ~= nil and idA == idB
end

-- Party frames often answer one aura API and not the other. A buff counts
-- when either list names it. On yourself the older list is only allowed to
-- cancel a buff the new list still shows: after a party ends that older list
-- can keep a blessing that has already fallen off.
local function HelpfulRows(unit)
    local modern, legacy = {}, {}
    local canModern = not AurasHidden() and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if canModern then
        for index = 1, 40 do
            local name, spellId, source, fromPlayer, status = ReadAura(unit, index)
            if status == "end" then break end
            if status == "ok" then
                modern[#modern + 1] = { name = name, spellId = spellId, source = source, fromPlayer = fromPlayer }
            end
        end
    end
    if type(UnitAura) == "function" or type(UnitBuff) == "function" then
        for index = 1, 40 do
            local name, spellId, source = ReadLegacyAura(unit, index)
            if not name then break end
            legacy[#legacy + 1] = { name = name, spellId = spellId, source = source }
        end
    end
    local rows, seen = {}, {}
    local function push(row)
        local token = AuraToken(row)
        if seen[token] then return end
        seen[token] = true
        rows[#rows + 1] = row
    end
    if not canModern then
        for i = 1, #legacy do push(legacy[i]) end
        return rows
    end
    if IsSelf(unit) then
        if #legacy == 0 then
            for i = 1, #modern do push(modern[i]) end
            return rows
        end
        for i = 1, #modern do
            local row = modern[i]
            local keep = false
            for j = 1, #legacy do
                if SameAura(row, legacy[j]) then
                    keep = true
                    break
                end
            end
            if keep then push(row) end
        end
        return rows
    end
    for i = 1, #modern do push(modern[i]) end
    for i = 1, #legacy do push(legacy[i]) end
    return rows
end

local function SlotState(unit, keys, onlyMine)
    local wantedName, wantedId = {}, {}
    local identifiable = false
    for i = 1, #keys do
        local names, id = NamesFor(keys[i])
        if id then
            wantedId[id] = true
            identifiable = true
        end
        for j = 1, #names do
            wantedName[names[j]] = true
            identifiable = true
        end
    end
    if not identifiable then return "down" end
    local rows = HelpfulRows(unit)
    for i = 1, #rows do
        local row = rows[i]
        local norm = ns.Norm(row.name)
        if ((row.spellId and wantedId[row.spellId]) or (norm and wantedName[norm])) and not SourceGone(row.source) then
            if not onlyMine or Owner(row.source, row.fromPlayer, unit) == "mine" then return "up" end
        end
    end
    return "down"
end

local function Make(key, allowUnusable)
    if not ns.Knows(key) then return nil end
    local id, name = ns.Resolve(key)
    if not id or ns.OnRealCooldown(id) then return nil end
    if ns.CanPay and not ns.CanPay(id) then return nil end
    if not allowUnusable and not ns.Usable(id) then return nil end
    return {
        spellId = id,
        name = name or key,
        key = key,
        color = BUFF,
        reason = "Buff",
    }
end

local function UnitInMyGroup(unit)
    if not unit or not InGroup() then return false end
    if IsSelf(unit) then return true end
    if type(UnitInParty) == "function" then
        local ok, inside = ns.Call(UnitInParty, unit)
        if ok and (ns.V(inside) == true or ns.V(inside) == 1) then return true end
    end
    if type(UnitInRaid) == "function" then
        local ok, inside = ns.Call(UnitInRaid, unit)
        if ok and (ns.V(inside) == true or ns.V(inside) == 1) then return true end
    end
    if type(UnitIsUnit) ~= "function" then return false end
    for i = 1, 4 do
        local ok, same = ns.Call(UnitIsUnit, unit, "party" .. i)
        if ok and ns.V(same) then return true end
    end
    if ns.InRaid and ns.InRaid() then
        for i = 1, 40 do
            local ok, same = ns.Call(UnitIsUnit, unit, "raid" .. i)
            if ok and ns.V(same) then return true end
        end
    end
    return false
end

local function CastChoice(unit, single, group)
    if group and UnitInMyGroup(unit) and ns.Knows(group) then
        local item = Make(group, false)
        if item then return item end
    end
    if ns.Knows(single) then return Make(single, true) end
    if group and ns.Knows(group) and UnitInMyGroup(unit) then return Make(group, true) end
end

local function ConsiderCovered(unit, single, group)
    local keys = { single }
    if group then keys[#keys + 1] = group end
    if SlotState(unit, keys, false) == "up" then return nil end
    return CastChoice(unit, single, group)
end

local function ConsiderExclusive(unit, members, order, onlyMine)
    if SlotState(unit, members, onlyMine) == "up" then return nil end
    for i = 1, #order do
        local item = Make(order[i], true)
        if item then return item end
    end
end

-- Melee: Might, Kings, Wisdom. Tanks: Kings, Might, Wisdom.
-- Casters, including a player who is not in the party: Wisdom, Kings, Might.
local MIGHT_ORDER = { "Blessing of Might", "Blessing of Kings", "Blessing of Wisdom" }
local KINGS_ORDER = { "Blessing of Kings", "Blessing of Might", "Blessing of Wisdom" }
local WISDOM_ORDER = { "Blessing of Wisdom", "Blessing of Kings", "Blessing of Might" }
local CASTER_CLASS = { MAGE = true, PRIEST = true, WARLOCK = true }

local function IsHealerTarget(unit)
    if type(UnitGroupRolesAssigned) ~= "function" then return false end
    local ok, role = ns.Call(UnitGroupRolesAssigned, unit)
    role = ok and ns.V(role) or nil
    return role == "HEALER"
end

local function IsTankRole(unit)
    if type(UnitGroupRolesAssigned) ~= "function" then return false end
    local ok, role = ns.Call(UnitGroupRolesAssigned, unit)
    role = ok and ns.V(role) or nil
    return role == "TANK"
end

local function RowsHave(unit, spells)
    local wantedName, wantedId = {}, {}
    for i = 1, #spells do
        local names, id = NamesFor(spells[i])
        if id then wantedId[id] = true end
        for j = 1, #names do wantedName[names[j]] = true end
        local norm = ns.Norm(spells[i])
        if norm then wantedName[norm] = true end
    end
    local rows = HelpfulRows(unit)
    for i = 1, #rows do
        local row = rows[i]
        local norm = ns.Norm(row.name)
        if (row.spellId and wantedId[row.spellId]) or (norm and wantedName[norm]) then return true end
    end
    return false
end

local function BlessingOrder(unit)
    if IsSelf(unit) then
        local spec = Spec()
        if spec == "holy" then return WISDOM_ORDER end
        if spec == "protection" then return KINGS_ORDER end
        return MIGHT_ORDER
    end
    if IsTankRole(unit) or RowsHave(unit, { "Righteous Fury", "Defensive Stance", "Bear Form", "Dire Bear Form" }) then
        return KINGS_ORDER
    end
    local class = ClassToken(unit)
    if CASTER_CLASS[class] or IsHealerTarget(unit) or (class == "DRUID" and RowsHave(unit, { "Moonkin Form" })) then
        return WISDOM_ORDER
    end
    return MIGHT_ORDER
end

-- Which of these keys the unit has, and whether we cast them (one entry per key).
local function ScanKeys(unit, keys)
    local byId, byName = {}, {}
    for i = 1, #keys do
        local names, id = NamesFor(keys[i])
        if id then byId[id] = keys[i] end
        for j = 1, #names do byName[names[j]] = keys[i] end
    end
    local present = {}
    local rows = HelpfulRows(unit)
    for i = 1, #rows do
        local row = rows[i]
        local norm = ns.Norm(row.name)
        local key = (row.spellId and byId[row.spellId]) or (norm and byName[norm]) or nil
        if key and not SourceGone(row.source) then
            local who = Owner(row.source, row.fromPlayer, unit)
            if not present[key] or who == "mine" then present[key] = who end
        end
    end
    return present
end

-- The aura you turned on is the active shapeshift form. In combat the buff on
-- you often has no caster, so the buff scan alone keeps suggesting it.
local function OwnStanceUp()
    if type(GetShapeshiftForm) ~= "function" then return false end
    local ok, index = ns.Call(GetShapeshiftForm)
    index = ok and tonumber(ns.V(index)) or 0
    return index ~= nil and index > 0
end

-- Aura is a slot per paladin, like blessings. Our own aura closes it. Another
-- paladin's aura does not, and we skip that same aura name when suggesting.
local function PaladinAura(unit)
    if not IsSelf(unit) then return nil end
    if OwnStanceUp() then return nil end
    local spec = Spec()
    local order
    if spec == "holy" then
        order = { "Concentration Aura", "Devotion Aura", "Retribution Aura" }
    elseif spec == "protection" then
        order = { "Devotion Aura", "Concentration Aura", "Retribution Aura" }
    else
        order = { "Sanctity Aura", "Retribution Aura", "Devotion Aura", "Concentration Aura" }
    end
    local present = ScanKeys(unit, AURAS)
    for _, who in pairs(present) do
        if who == "mine" then return nil end
    end
    for i = 1, #order do
        if not present[order[i]] then
            local item = Make(order[i], true)
            if item then return item end
        end
    end
end

local FAMILY_KEY = {
    ["Blessing of Might"] = "Might",
    ["Greater Blessing of Might"] = "Might",
    ["Blessing of Kings"] = "Kings",
    ["Greater Blessing of Kings"] = "Kings",
    ["Blessing of Wisdom"] = "Wisdom",
    ["Greater Blessing of Wisdom"] = "Wisdom",
    ["Blessing of Salvation"] = "Salvation",
    ["Greater Blessing of Salvation"] = "Salvation",
    ["Blessing of Light"] = "Light",
    ["Greater Blessing of Light"] = "Light",
}

local BLESSING_ID = {
    [19740] = "Might", [25782] = "Might",
    [20217] = "Kings", [25898] = "Kings",
    [19742] = "Wisdom", [25894] = "Wisdom",
    [1038] = "Salvation", [25895] = "Salvation",
    [19977] = "Light", [25890] = "Light",
}

local familyByName, familyById

local function BlessingIndex()
    if familyByName then return end
    familyByName, familyById = {}, {}
    for key, family in pairs(FAMILY_KEY) do
        local names, id = NamesFor(key)
        if id then familyById[id] = family end
        for i = 1, #names do familyByName[names[i]] = family end
        local norm = ns.Norm(key)
        if norm then familyByName[norm] = family end
    end
    for id, family in pairs(BLESSING_ID) do familyById[id] = family end
end

local function FamilyOfSpell(spellId)
    if type(spellId) ~= "number" then return nil end
    BlessingIndex()
    if familyById[spellId] then return familyById[spellId] end
    local key = ns.KeyForSpell and ns.KeyForSpell(spellId)
    if key and FAMILY_KEY[key] then return FAMILY_KEY[key] end
    local norm = ns.Norm(SpellName(spellId))
    return norm and familyByName[norm] or nil
end

local function RememberedMine(unit, family)
    local book = ns.state.blessingByUnit
    if not book then return false end
    local key = UnitKey(unit)
    local row = key and book[key]
    if not row or row.family ~= family then return false end
    if row.untilT and GetTime() > row.untilT then
        book[key] = nil
        return false
    end
    return true
end

local function ScanBlessings(unit)
    BlessingIndex()
    local present = {}
    local rows = HelpfulRows(unit)
    for i = 1, #rows do
        local row = rows[i]
        local norm = ns.Norm(row.name)
        local family = (row.spellId and familyById[row.spellId]) or (norm and familyByName[norm])
        if family and not SourceGone(row.source) then
            local who = Owner(row.source, row.fromPlayer, unit)
            if RememberedMine(unit, family) then who = "mine" end
            if not present[family] or who == "mine" then present[family] = who end
        end
    end
    if #rows == 0 and AurasHidden() then
        local book = ns.state.blessingByUnit
        local key = UnitKey(unit)
        local row = book and key and book[key]
        if row and row.family and not (row.untilT and GetTime() > row.untilT) then
            present[row.family] = "mine"
        end
    end
    return present
end

local function PaladinBlessing(unit)
    local present = ScanBlessings(unit)
    for family in pairs(present) do
        if present[family] == "mine" then return nil end
    end
    local order = BlessingOrder(unit)
    for i = 1, #order do
        local single = order[i]
        local family = FAMILY_KEY[single]
        if not present[family] then
            local group = GREATER[single]
            if ns.Knows(single) or (group and ns.Knows(group)) then
                local item = CastChoice(unit, single, group)
                if item then return item end
            end
        end
    end
end

local function Paladin(unit, found)
    local applicable = false
    if IsSelf(unit) and (ns.Knows("Devotion Aura") or ns.Knows("Retribution Aura") or ns.Knows("Concentration Aura") or ns.Knows("Sanctity Aura")) then
        applicable = true
        add(found, PaladinAura(unit))
    end
    if ns.Knows("Blessing of Might") or ns.Knows("Blessing of Kings") or ns.Knows("Blessing of Wisdom")
        or ns.Knows("Greater Blessing of Might") or ns.Knows("Greater Blessing of Kings") or ns.Knows("Greater Blessing of Wisdom") then
        applicable = true
        add(found, PaladinBlessing(unit))
    end
    if IsSelf(unit) and Spec() == "protection" and ns.Knows("Righteous Fury") then
        applicable = true
        addSelf(found, ConsiderCovered(unit, "Righteous Fury", nil))
    end
    return applicable
end

local function Priest(unit, found)
    local applicable = false
    local selfUnit = IsSelf(unit)
    if ns.Knows("Power Word: Fortitude") or ns.Knows("Prayer of Fortitude") then
        applicable = true
        add(found, ConsiderCovered(unit, "Power Word: Fortitude", "Prayer of Fortitude"))
    end
    if ns.Knows("Divine Spirit") or ns.Knows("Prayer of Spirit") then
        applicable = true
        add(found, ConsiderCovered(unit, "Divine Spirit", "Prayer of Spirit"))
    end
    if ns.Knows("Shadow Protection") or ns.Knows("Prayer of Shadow Protection") then
        applicable = true
        add(found, ConsiderCovered(unit, "Shadow Protection", "Prayer of Shadow Protection"))
    end
    if selfUnit and ns.Knows("Inner Fire") then
        applicable = true
        addSelf(found, ConsiderCovered(unit, "Inner Fire", nil))
    end
    if selfUnit and Spec() == "shadow" and ns.Knows("Shadowform") then
        applicable = true
        addSelf(found, ConsiderCovered(unit, "Shadowform", nil))
    end
    return applicable
end

local function Druid(unit, found)
    local applicable = false
    if ns.Knows("Mark of the Wild") or ns.Knows("Gift of the Wild") then
        applicable = true
        add(found, ConsiderCovered(unit, "Mark of the Wild", "Gift of the Wild"))
    end
    if ns.Knows("Thorns") then
        applicable = true
        add(found, ConsiderCovered(unit, "Thorns", nil))
    end
    return applicable
end

local function Mage(unit, found)
    local applicable = false
    if UsesMana(unit) and (ns.Knows("Arcane Intellect") or ns.Knows("Arcane Brilliance")) then
        applicable = true
        add(found, ConsiderCovered(unit, "Arcane Intellect", "Arcane Brilliance"))
    end
    if IsSelf(unit) and (ns.Knows("Mage Armor") or ns.Knows("Ice Armor") or ns.Knows("Frost Armor")) then
        applicable = true
        local order
        if Spec() == "frost" then
            order = { "Ice Armor", "Frost Armor", "Mage Armor" }
        else
            order = { "Mage Armor", "Frost Armor", "Ice Armor" }
        end
        addSelf(found, ConsiderExclusive(unit, MAGE_ARMORS, order, false))
    end
    return applicable
end

local function Shaman(unit, found)
    if not IsSelf(unit) then return false end
    if not (ns.Knows("Lightning Shield") or ns.Knows("Water Shield")) then return false end
    local order
    if Spec() == "restoration" then
        order = { "Water Shield", "Lightning Shield" }
    else
        order = { "Lightning Shield", "Water Shield" }
    end
    addSelf(found, ConsiderExclusive(unit, SHIELDS, order, false))
    return true
end

local function Hunter(unit, found)
    if not IsSelf(unit) then return false end
    local applicable = false
    if ns.Knows("Aspect of the Hawk") or ns.Knows("Aspect of the Monkey") then
        applicable = true
        addSelf(found, ConsiderExclusive(unit, ASPECTS, { "Aspect of the Hawk", "Aspect of the Monkey" }, false))
    end
    if Spec() == "marksmanship" and ns.Knows("Trueshot Aura") then
        applicable = true
        addSelf(found, ConsiderCovered(unit, "Trueshot Aura", nil))
    end
    return applicable
end

local function Warlock(unit, found)
    local applicable = false
    if IsSelf(unit) and (ns.Knows("Demon Armor") or ns.Knows("Demon Skin")) then
        applicable = true
        addSelf(found, ConsiderExclusive(unit, LOCK_ARMORS, { "Demon Armor", "Demon Skin" }, false))
    end
    if Swimming() and ns.Knows("Unending Breath") then
        applicable = true
        add(found, ConsiderCovered(unit, "Unending Breath", nil))
    end
    return applicable
end

local function Warrior(unit, found)
    if not IsSelf(unit) or not ns.Knows("Battle Shout") then return false end
    add(found, ConsiderCovered(unit, "Battle Shout", nil))
    return true
end

local HANDLERS = {
    PALADIN = Paladin,
    PRIEST = Priest,
    DRUID = Druid,
    MAGE = Mage,
    SHAMAN = Shaman,
    HUNTER = Hunter,
    WARLOCK = Warlock,
    WARRIOR = Warrior,
}

-- Out of combat the buff check goes to a friendly target when there is one.
-- With no target, or with an enemy or dead target, it falls back to yourself,
-- so self buffs (auras, seals, armor, Battle Shout) are still suggested.
local function TargetName()
    if type(UnitName) ~= "function" then return nil end
    local ok, name = ns.Call(UnitName, "target")
    name = ok and ns.V(name) or nil
    if type(name) == "string" and name ~= "" then return name end
end

-- A friendly unit we can buff. A hidden true/false is not treated as "no",
-- because this client often refuses to show those flags. An enemy, a dead
-- unit, or a missing target still does not qualify.
local function FriendlyTarget()
    if not TargetName() then return false end
    if type(UnitIsEnemy) == "function" then
        local ok, enemy = ns.Call(UnitIsEnemy, "player", "target")
        if ok and PlainFlag(enemy) == true then return false end
    end
    if type(UnitIsFriend) == "function" then
        local ok, friend = ns.Call(UnitIsFriend, "player", "target")
        if ok and PlainFlag(friend) == false then return false end
    end
    if type(UnitIsDeadOrGhost) == "function" then
        local ok, dead = ns.Call(UnitIsDeadOrGhost, "target")
        if ok and PlainFlag(dead) == true then return false end
    end
    if type(UnitCanAttack) == "function" then
        local ok, attack = ns.Call(UnitCanAttack, "player", "target")
        if ok and PlainFlag(attack) == true then return false end
    end
    if type(UnitReaction) == "function" then
        local ok, reaction = ns.Call(UnitReaction, "player", "target")
        if ok then
            local number
            local readOk, text = pcall(string.format, "%d", reaction)
            if readOk and type(text) == "string" then number = tonumber(text) end
            if number and number < 4 then return false end
        end
    end
    return true
end

function ns.FriendlyBuffUnit()
    if FriendlyTarget() then return "target" end
    return "player"
end

-- Out of combat, buff yourself and a friendly player you are targeting.
-- The two are separate: a buff on one of them does not cover the other.
local function AddBuffUnit(units, seen, unit)
    if seen[unit] then return end
    if type(UnitExists) == "function" then
        local ok, exists = ns.Call(UnitExists, unit)
        if not ok or ns.V(exists) == false then return end
    end
    if type(UnitIsUnit) == "function" then
        local ok, same = ns.Call(UnitIsUnit, unit, "player")
        if ok and ns.V(same) then return end
    end
    if type(UnitIsPlayer) == "function" then
        local ok, player = ns.Call(UnitIsPlayer, unit)
        if ok and ns.V(player) == false then return end
    end
    if type(UnitIsConnected) == "function" then
        local ok, connected = ns.Call(UnitIsConnected, unit)
        if ok and ns.V(connected) == false then return end
    end
    if type(UnitIsDeadOrGhost) == "function" then
        local ok, dead = ns.Call(UnitIsDeadOrGhost, unit)
        if ok and ns.V(dead) then return end
    end
    seen[unit] = true
    units[#units + 1] = unit
end

function ns.BuffUnits()
    local units = { "player" }
    local seen = { player = true }
    if FriendlyTarget() then AddBuffUnit(units, seen, "target") end
    if InGroup() then
        for i = 1, 4 do AddBuffUnit(units, seen, "party" .. i) end
    end
    return units
end

function ns.NextBuff(unit)
    local class = ns.Class()
    local handler = class and HANDLERS[class]
    if not handler or not unit then return nil, nil, false end
    local found = {}
    local applicable = handler(unit, found)
    return found[1], found[2], applicable and true or false
end

local function CastDestination()
    if type(UnitExists) == "function" and type(UnitIsFriend) == "function" then
        local ok, exists = ns.Call(UnitExists, "target")
        if ok and ns.V(exists) then
            local friendOk, friend = ns.Call(UnitIsFriend, "player", "target")
            local dead = false
            if type(UnitIsDeadOrGhost) == "function" then
                local deadOk, value = ns.Call(UnitIsDeadOrGhost, "target")
                dead = deadOk and ns.V(value) and true or false
            end
            if friendOk and ns.V(friend) and not dead then return "target" end
        end
    end
    return "player"
end

local blessingCast = CreateFrame("Frame")
blessingCast:SetScript("OnEvent", function(_, _, unit, ...)
    if unit ~= "player" then return end
    local spellId = ns.CastSpellId(...)
    local family = FamilyOfSpell(spellId)
    if not family then return end
    local key = UnitKey(CastDestination())
    if not key then return end
    ns.state.blessingByUnit = ns.state.blessingByUnit or {}
    ns.state.blessingByUnit[key] = { family = family, untilT = GetTime() + 30 * 60 }
end)
if blessingCast.RegisterEvent then blessingCast:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED") end

-- Stance bar glow. Paladin auras, warrior stances and druid forms. Shown in
-- combat and out of combat. Nil when the character is already in the right one.
function ns.StanceSuggest()
    local class = ns.Class()
    local rotation = (ns.ActiveRotation and ns.ActiveRotation()) or Spec()
    if ns.RH_BASE_SPEC and ns.RH_BASE_SPEC[rotation] then
        rotation = ns.RH_BASE_SPEC[rotation]
    end
    local form = ns.Form and ns.Form() or nil
    local item
    local reason = "Stance"
    if class == "PALADIN" then
        item = PaladinAura("player")
        reason = "Aura"
    elseif class == "WARRIOR" then
        local wanted, spell = "battle", "Battle Stance"
        if rotation == "protection" then
            wanted, spell = "defensive", "Defensive Stance"
        elseif rotation == "fury" then
            wanted, spell = "berserker", "Berserker Stance"
        end
        if form ~= wanted then item = Make(spell, true) end
    elseif class == "DRUID" then
        if rotation == "balance" then
            if form ~= "moonkin" then item = Make("Moonkin Form", true) end
        elseif rotation == "feral_tank" then
            if form ~= "bear" then item = Make("Dire Bear Form", true) or Make("Bear Form", true) end
        elseif rotation == "feral" then
            if form ~= "cat" then item = Make("Cat Form", true) end
        end
    end
    if not item then return nil end
    item.reason = reason
    item.color = { 0.95, 0.95, 0.95 }
    return item
end
