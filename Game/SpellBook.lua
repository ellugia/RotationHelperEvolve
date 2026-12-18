local _, ns = ...

local bookByName = {}
local bookById = {}
local keyById = {}
local noticeTried = {}

local function SpellInfoRaw(idOrName)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = ns.Call(C_Spell.GetSpellInfo, idOrName)
        if ok and type(info) == "table" then
            return ns.V(info.name), ns.V(info.spellID), ns.V(info.iconID)
        end
    end
    if type(GetSpellInfo) == "function" and type(idOrName) == "number" then
        local ok, name, _, icon = ns.Call(GetSpellInfo, idOrName)
        if ok then return ns.V(name), idOrName, ns.V(icon) end
    end
    return nil
end

-- Spell names and icons do not change during a session, so a found answer is
-- kept. A miss is asked again after 10 seconds, in case the client was still loading.
local infoCache = {}
local MISS_RETRY = 10

local function SpellInfo(idOrName)
    if idOrName == nil then return SpellInfoRaw(idOrName) end
    local hit = infoCache[idOrName]
    if hit and (hit.name or GetTime() - hit.at < MISS_RETRY) then
        return hit.name, hit.id, hit.icon
    end
    local name, id, icon = SpellInfoRaw(idOrName)
    infoCache[idOrName] = { name = name, id = id, icon = icon, at = GetTime() }
    return name, id, icon
end

local function Remember(name, spellId)
    local norm = ns.Norm(name)
    if not norm or type(spellId) ~= "number" then return end
    bookByName[norm] = spellId
    bookById[spellId] = name
end

local function ReadModern()
    if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo) then
        return false
    end
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    if not bank then return false end
    local ok, lines = ns.Call(C_SpellBook.GetNumSpellBookSkillLines)
    if not ok or type(lines) ~= "number" then return false end
    local found = false
    for line = 1, lines do
        local infoOk, info = ns.Call(C_SpellBook.GetSpellBookSkillLineInfo, line)
        if infoOk and type(info) == "table" then
            local offset = ns.V(info.itemIndexOffset) or 0
            local count = ns.V(info.numSpellBookItems) or 0
            for j = 1, count do
                local slot = offset + j
                local itemOk, item = ns.Call(C_SpellBook.GetSpellBookItemInfo, slot, bank)
                if not itemOk or not item then
                    itemOk, item = ns.Call(C_SpellBook.GetSpellBookItemInfo, slot - 1, bank)
                end
                if itemOk and type(item) == "table" then
                    local future = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
                    if future == nil or ns.V(item.itemType) ~= future then
                        Remember(ns.V(item.name), ns.V(item.spellID))
                        found = true
                    end
                end
            end
        end
    end
    return found
end

local function ReadLegacy()
    if type(GetSpellBookItemName) ~= "function" then return false end
    local book = BOOKTYPE_SPELL or "spell"
    local found = false
    for slot = 1, 400 do
        local ok, name, _, spellId = ns.Call(GetSpellBookItemName, slot, book)
        if not ok or not name then break end
        name = ns.V(name)
        spellId = ns.V(spellId)
        if type(spellId) ~= "number" and type(GetSpellBookItemInfo) == "function" then
            local infoOk, _, id = ns.Call(GetSpellBookItemInfo, slot, book)
            if infoOk then spellId = ns.V(id) end
        end
        local future = false
        if type(GetSpellBookItemInfo) == "function" then
            local infoOk, spellType = ns.Call(GetSpellBookItemInfo, slot, book)
            spellType = infoOk and ns.V(spellType) or nil
            if type(spellType) == "string" and spellType:find("FUTURE") then future = true end
        end
        if not future then
            Remember(name, spellId)
            found = true
        end
    end
    return found
end

local durDescCache = {}

function ns.InvalidateSpellCaches()
    for id in pairs(durDescCache) do durDescCache[id] = nil end
    local pool = ns.state and ns.state.pool
    if pool then pool.talentsCachedAt = nil end
end

function ns.RebuildSpellBook()
    local oldName, oldId, oldKey = bookByName, bookById, keyById
    local had = next(oldName) ~= nil
    bookByName = {}
    bookById = {}
    keyById = {}
    for id in pairs(noticeTried) do noticeTried[id] = nil end
    for id in pairs(durDescCache) do durDescCache[id] = nil end
    local found = ReadModern()
    if not found then found = ReadLegacy() end
    -- Login and a loading screen often hand back an empty book for a moment.
    -- Replacing a good book with that empty read is what stops buff suggestions.
    if not found and had then
        bookByName = oldName
        bookById = oldId
        keyById = oldKey
        return
    end
    local binds = ns.char and ns.char.spellBinds
    if binds then
        for key, spellId in pairs(binds) do
            if ns.SPELLS[key] and type(spellId) == "number" then
                local name = SpellInfo(spellId)
                if name then Remember(name, spellId) end
                keyById[spellId] = key
            end
        end
    end
    for key, data in pairs(ns.SPELLS) do
        if data.id then
            local name = SpellInfo(data.id)
            if name then
                local known = bookByName[ns.Norm(name)]
                if known then keyById[known] = key end
                keyById[data.id] = keyById[data.id] or key
            end
        end
        if data.names then
            for i = 1, #data.names do
                local norm = ns.Norm(data.names[i])
                if norm and bookByName[norm] then
                    keyById[bookByName[norm]] = key
                end
            end
        end
        if ns.LocaleEn() then
            local norm = ns.Norm(key)
            if norm and bookByName[norm] then
                keyById[bookByName[norm]] = key
            end
        end
    end
end

function ns.KeyForSpell(spellId)
    return keyById[spellId]
end

local function CandidateNames(key)
    local data = ns.SPELLS[key]
    local names = {}
    local seen = {}
    local function add(name)
        if type(name) ~= "string" or name == "" or seen[name] then return end
        seen[name] = true
        names[#names + 1] = name
    end
    if data and data.id then
        add(SpellInfo(data.id))
    end
    if data and data.names then
        for i = 1, #data.names do
            local localized = SpellInfo(data.names[i])
            add(localized or (ns.LocaleEn() and data.names[i] or nil))
        end
    end
    local bind = ns.char and ns.char.spellBinds and ns.char.spellBinds[key]
    if type(bind) == "number" then
        add(SpellInfo(bind))
    end
    if ns.LocaleEn() then add(key) end
    return names
end

function ns.Resolve(key)
    local data = ns.SPELLS[key]
    if not data then return nil, nil end
    local bind = ns.char and ns.char.spellBinds and ns.char.spellBinds[key]
    if type(bind) == "number" then
        local name = SpellInfo(bind)
        return bind, name or key
    end
    local names = CandidateNames(key)
    for i = 1, #names do
        local norm = ns.Norm(names[i])
        local id = norm and bookByName[norm]
        if id then return id, bookById[id] or names[i] end
    end
    if data.id and ns.IsKnownId(data.id) then
        local name = SpellInfo(data.id)
        return data.id, name or key
    end
    if ns.LocaleEn() and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = ns.Call(C_Spell.GetSpellInfo, key)
        if ok and type(info) == "table" then
            local id = ns.V(info.spellID)
            if id and ns.IsKnownId(id) then
                return id, ns.V(info.name) or key
            end
        end
    end
    return nil, names[1]
end

function ns.SpellIcon(idOrName)
    if idOrName == nil or idOrName == "" then return nil end
    local _, _, icon = SpellInfo(idOrName)
    if icon then return icon end
    if type(GetSpellTexture) == "function" then
        local ok, tex = ns.Call(GetSpellTexture, idOrName)
        tex = ok and ns.V(tex) or nil
        if tex then return tex end
    end
    if type(idOrName) == "string" then
        local data = ns.SPELLS[idOrName]
        if data and data.id then return ns.SpellIcon(data.id) end
    end
end

function ns.ResolveStep(step)
    if type(step) ~= "table" then return ns.Resolve(step) end
    if type(step.spellId) == "number" and ns.IsKnownId(step.spellId) then
        local name = step.spell
        if C_Spell and C_Spell.GetSpellInfo then
            local ok, info = ns.Call(C_Spell.GetSpellInfo, step.spellId)
            if ok and type(info) == "table" and ns.V(info.name) then name = ns.V(info.name) end
        end
        return step.spellId, name or step.spell
    end
    if step.spell then return ns.Resolve(step.spell) end
    return nil, nil
end

function ns.SpellCatalog(includeAuras)
    local list = {}
    local seen = {}
    for norm, spellId in pairs(bookByName) do
        local name = bookById[spellId] or norm
        local key = ns.KeyForSpell(spellId)
        if not key or key == "" then key = name end
        local mark = ns.Norm(key) or norm
        if mark and not seen[mark] then
            seen[mark] = true
            list[#list + 1] = { key = key, name = name, spellId = spellId, known = true }
        end
    end
    for key, data in pairs(ns.SPELLS) do
        if includeAuras or not (data.aura and not data.id) then
            local mark = ns.Norm(key)
            if mark and not seen[mark] then
                seen[mark] = true
                local id, name = ns.Resolve(key)
                local auraOnly = data.aura and not data.id
                list[#list + 1] = {
                    key = key,
                    name = name or key,
                    spellId = id,
                    known = id ~= nil or auraOnly,
                }
            end
        end
    end
    table.sort(list, function(a, b)
        if a.known ~= b.known then return a.known end
        return (a.name or a.key) < (b.name or b.key)
    end)
    return list
end

local function FlagTrue(value)
    if value == true or value == 1 then return true end
    if value == false or value == 0 or value == nil then return false end
    local ok, yes = pcall(function() return value and true or false end)
    return ok and yes or false
end

function ns.IsKnownId(spellId)
    if type(spellId) ~= "number" then return false end
    if bookById[spellId] then return true end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, known = ns.Call(C_SpellBook.IsSpellKnown, spellId)
        if ok and FlagTrue(known) then return true end
    end
    if C_SpellBook and C_SpellBook.IsSpellInSpellBook then
        local ok, known = ns.Call(C_SpellBook.IsSpellInSpellBook, spellId)
        if ok and FlagTrue(known) then return true end
    end
    if type(IsPlayerSpell) == "function" then
        local ok, known = ns.Call(IsPlayerSpell, spellId)
        if ok and FlagTrue(known) then return true end
    end
    if type(IsSpellKnown) == "function" then
        local ok, known = ns.Call(IsSpellKnown, spellId)
        if ok and FlagTrue(known) then return true end
    end
    return false
end

-- A spell placed on a bar is known, even when the spellbook read has not
-- caught up with the level-up yet. Each id is tried once per spellbook build.
function ns.NoticeSpell(spellId)
    if type(spellId) ~= "number" or spellId <= 0 then return end
    if bookById[spellId] and keyById[spellId] then return end
    if noticeTried[spellId] then return end
    noticeTried[spellId] = true
    local name = SpellInfo(spellId)
    if type(name) ~= "string" or name == "" then return end
    Remember(name, spellId)
    local norm = ns.Norm(name)
    if not norm then return end
    for key, data in pairs(ns.SPELLS) do
        local match = ns.LocaleEn() and ns.Norm(key) == norm
        if not match and data.names then
            for i = 1, #data.names do
                if ns.Norm(data.names[i]) == norm then
                    match = true
                    break
                end
            end
        end
        if not match and data.id then
            local infoName = SpellInfo(data.id)
            if ns.Norm(infoName) == norm then match = true end
        end
        if match then
            keyById[spellId] = key
            return
        end
    end
end

function ns.SpellLearned(key, spellId)
    if type(key) ~= "string" or key == "" then
        if type(spellId) == "number" then return ns.IsKnownId(spellId) end
        return false
    end
    local req = ns.SPELL_LEVEL and ns.SPELL_LEVEL[key]
    if req and ns.Level() < req then return false end
    if ns.SPELLS[key] then return ns.Knows(key) end
    if type(spellId) == "number" and ns.IsKnownId(spellId) then return true end
    local norm = ns.Norm(key)
    if norm and bookByName[norm] then return true end
    return false
end

function ns.Knows(key)
    if not ns.SPELLS[key] then return false end
    local req = ns.SPELL_LEVEL and ns.SPELL_LEVEL[key]
    if req and ns.Level() < req then return false end
    if ns.SPELLS[key].aura and not ns.SPELLS[key].id and not (ns.char and ns.char.spellBinds and ns.char.spellBinds[key]) then
        return ns.LocaleEn()
    end
    local id = ns.Resolve(key)
    return id ~= nil
end

-- Branch condition "you know <spell>". Uses the saved spell id when the
-- picker stored one, so spells outside ns.SPELLS still work.
function ns.KnowsStep(step)
    if type(step) ~= "table" or not step.knows then return false end
    if type(step.knowsId) == "number" and ns.IsKnownId(step.knowsId) then return true end
    return ns.Knows(step.knows)
end

function ns.SpellLabel(key)
    local _, name = ns.Resolve(key)
    return name or key
end

local function ReadNumber(value)
    if value == nil then return nil, false end
    if type(canaccessvalue) == "function" and not canaccessvalue(value) then
        local ok, text = pcall(string.format, "%d", value)
        if ok then
            local number = tonumber(text)
            if number then return number, false end
        end
        return nil, true
    end
    local number = tonumber(value)
    if number == nil then return nil, true end
    return number, false
end

-- left, duration. Both nil when the client hides the numbers.
function ns.CooldownInfo(spellId)
    if type(spellId) ~= "number" then return 0, 0 end
    local start, duration
    local secret = false
    local function take(startValue, durationValue, disabled)
        local s, sSecret = ReadNumber(startValue)
        local d, dSecret = ReadNumber(durationValue)
        if sSecret or dSecret then secret = true end
        if s then start = s end
        if d then duration = d end
        if disabled == false then
            start, duration = 0, 3600
            secret = false
        end
    end
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = ns.Call(C_Spell.GetSpellCooldown, spellId)
        if ok and type(info) == "table" then
            take(info.startTime, info.duration, info.isEnabled)
        elseif ok then
            take(info, nil, nil)
        end
    end
    if start == nil and type(GetSpellCooldown) == "function" then
        local ok, a, b, c = ns.Call(GetSpellCooldown, spellId)
        if ok then take(a, b, c) end
    end
    if secret and start == nil and duration == nil then return nil, nil end
    start = start or 0
    duration = duration or 0
    if start <= 0 or duration <= 0 then return 0, 0 end
    return math.max(0, start + duration - GetTime()), duration
end

function ns.CooldownLeft(spellId)
    local left = ns.CooldownInfo(spellId)
    return left or 0
end

function ns.ChargeAvailable(spellId)
    if type(spellId) ~= "number" then return false end
    if C_Spell and C_Spell.GetSpellCharges then
        local ok, info = ns.Call(C_Spell.GetSpellCharges, spellId)
        if ok and type(info) == "table" then
            local charges = tonumber(ns.V(info.currentCharges))
            local maxCharges = tonumber(ns.V(info.maxCharges))
            if charges and maxCharges and maxCharges > 1 and charges > 0 then return true end
        end
    end
    if type(GetSpellCharges) == "function" then
        local ok, charges, maxCharges = ns.Call(GetSpellCharges, spellId)
        charges = ok and tonumber(ns.V(charges)) or nil
        maxCharges = ok and tonumber(ns.V(maxCharges)) or nil
        if charges and maxCharges and maxCharges > 1 and charges > 0 then return true end
    end
    return false
end

function ns.BaseCooldown(spellId, key)
    if type(spellId) == "number" and type(GetSpellBaseCooldown) == "function" then
        local ok, ms = ns.Call(GetSpellBaseCooldown, spellId)
        ms = ok and tonumber(ns.V(ms)) or nil
        if ms and ms > 1500 then return ms / 1000 end
    end
    key = key or (type(spellId) == "number" and ns.KeyForSpell and ns.KeyForSpell(spellId))
    if key and ns.COOLDOWNS and ns.COOLDOWNS[key] and ns.COOLDOWNS[key] > 1.5 then
        return ns.COOLDOWNS[key]
    end
    return nil
end

function ns.RememberCooldown(spellId)
    if type(spellId) ~= "number" then return end
    local key = ns.KeyForSpell and ns.KeyForSpell(spellId)
    local seconds = ns.BaseCooldown(spellId, key)
    if not seconds or seconds <= 1.5 then return end
    ns.state.cdUntil = ns.state.cdUntil or {}
    ns.state.cdUntilKey = ns.state.cdUntilKey or {}
    ns.state.cdDur = ns.state.cdDur or {}
    ns.state.cdDurKey = ns.state.cdDurKey or {}
    local untilT = GetTime() + seconds - 0.25
    ns.state.cdUntil[spellId] = untilT
    ns.state.cdDur[spellId] = seconds
    if key then
        ns.state.cdUntilKey[key] = untilT
        ns.state.cdDurKey[key] = seconds
    end
    -- Strider Kick, Aimed Shot and Multi-Shot share one cooldown.
    local shared = {
        ["Strider Kick"] = { "Aimed Shot", "Multi-Shot" },
        ["Aimed Shot"] = { "Strider Kick", "Multi-Shot" },
        ["Multi-Shot"] = { "Strider Kick", "Aimed Shot" },
    }
    local others = key and shared[key]
    if others then
        for i = 1, #others do
            local other = others[i]
            local prev = ns.state.cdUntilKey[other]
            if not prev or prev < untilT then
                ns.state.cdUntilKey[other] = untilT
                ns.state.cdDurKey[other] = seconds
            end
        end
    end
end

local function LocalCooldownInfo(spellId, key)
    local now = GetTime()
    local untilT = ns.state.cdUntil and ns.state.cdUntil[spellId]
    local dur = ns.state.cdDur and ns.state.cdDur[spellId]
    key = key or (ns.KeyForSpell and ns.KeyForSpell(spellId))
    local untilKey = key and ns.state.cdUntilKey and ns.state.cdUntilKey[key]
    local durKey = key and ns.state.cdDurKey and ns.state.cdDurKey[key]
    if untilKey and (not untilT or untilKey > untilT) then
        untilT = untilKey
        dur = durKey or dur
    end
    if not untilT or now >= untilT + 0.25 then return nil, nil, false end
    local left = untilT + 0.25 - now
    if not dur or dur < left then dur = ns.BaseCooldown(spellId, key) or left end
    return left, dur, now < untilT
end

local function LocalCooldownActive(spellId)
    local _, _, active = LocalCooldownInfo(spellId)
    return active
end

function ns.ClearLocalCooldown(spellId)
    if ns.state.cdUntil then ns.state.cdUntil[spellId] = nil end
    if ns.state.cdDur then ns.state.cdDur[spellId] = nil end
    local key = ns.KeyForSpell and ns.KeyForSpell(spellId)
    if key and ns.state.cdUntilKey then ns.state.cdUntilKey[key] = nil end
    if key and ns.state.cdDurKey then ns.state.cdDurKey[key] = nil end
end

-- Real cooldown remaining and total duration (seconds), plus whether it counts
-- as on cooldown. Falls back to remembered cast timers when combat hides times.
function ns.SpellCooldown(spellId, key)
    if type(spellId) ~= "number" then return 0, 0, false end
    if ns.ChargeAvailable(spellId) then return 0, 0, false end
    local left, duration = ns.CooldownInfo(spellId)
    if duration and duration > 1.6 then
        if left and left > 0.25 then return left, duration, true end
        ns.ClearLocalCooldown(spellId)
        return 0, 0, false
    end
    if left == nil and duration == nil then
        local flag = ns.CooldownFlag(spellId)
        if flag == true then
            local lLeft, lDur = LocalCooldownInfo(spellId, key)
            if lLeft and lLeft > 0 then return lLeft, lDur, true end
            local base = ns.BaseCooldown(spellId, key) or 10
            return base, base, true
        end
        if flag == false then
            if ns.Recent and ns.Recent(spellId, 0.5) then
                local lLeft, lDur = LocalCooldownInfo(spellId, key)
                if lLeft and lLeft > 0 then return lLeft, lDur, true end
                local base = ns.BaseCooldown(spellId, key) or 1.5
                return base, base, true
            end
            ns.ClearLocalCooldown(spellId)
            return 0, 0, false
        end
    end
    local lLeft, lDur, active = LocalCooldownInfo(spellId, key)
    if active and lLeft and lLeft > 0 then return lLeft, lDur, true end
    return 0, 0, false
end

-- The client keeps two plain flags even when the cooldown times are hidden:
-- isActive and isOnGCD. true = a real cooldown, false = ready or only the
-- global cooldown, nil = the flags are hidden too.
function ns.CooldownFlag(spellId)
    if type(spellId) ~= "number" or not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
    local ok, info = ns.Call(C_Spell.GetSpellCooldown, spellId)
    if not ok or type(info) ~= "table" then return nil end
    local active = ns.V(info.isActive)
    if active == 1 then active = true elseif active == 0 then active = false end
    if active == false then return false end
    if active ~= true then return nil end
    local onGcd = ns.V(info.isOnGCD)
    if onGcd == 1 then onGcd = true elseif onGcd == 0 then onGcd = false end
    if onGcd == true then return false end
    if onGcd == false then return true end
    return nil
end

local OFF_GCD_SPELLS = {
    ["Heroic Strike"] = true, ["Cleave"] = true, ["Maul"] = true,
    ["Shield Block"] = true, ["Bloodrage"] = true,
    ["Pummel"] = true, ["Shield Bash"] = true, ["Kick"] = true,
    ["Counterspell"] = true, ["Spell Lock"] = true,
    ["Battle Stance"] = true, ["Defensive Stance"] = true, ["Berserker Stance"] = true,
    ["Shield Wall"] = true, ["Last Stand"] = true, ["Berserker Rage"] = true,
    ["Death Wish"] = true, ["Recklessness"] = true, ["Retaliation"] = true,
    ["Nature's Swiftness"] = true, ["Presence of Mind"] = true, ["Inner Focus"] = true,
    ["Cold Blood"] = true, ["Preparation"] = true, ["Sprint"] = true,
    ["Evasion"] = true, ["Cloak of Shadows"] = true, ["Deterrence"] = true,
    ["Barkskin"] = true, ["Frenzied Regeneration"] = true,
    ["Ice Block"] = true, ["Divine Shield"] = true, ["Divine Protection"] = true,
    ["Blood Fury"] = true, ["Berserking"] = true, ["Stoneform"] = true, ["Will of the Forsaken"] = true,
}

function ns.IsOffGcdSpell(key)
    return key and OFF_GCD_SPELLS[key] and true or false
end

local NEXT_SWING_SPELLS = {
    ["Heroic Strike"] = true, ["Cleave"] = true, ["Maul"] = true, ["Raptor Strike"] = true,
}

function ns.IsNextSwingSpell(spellId, key)
    key = key or (spellId and ns.KeyForSpell and ns.KeyForSpell(spellId))
    return key and NEXT_SWING_SPELLS[key] and true or false
end

function ns.IsQueuedSwingSpell(spellId, key)
    if not spellId or not ns.IsNextSwingSpell(spellId, key) then return false end
    local cur
    if C_Spell and C_Spell.IsCurrentSpell then
        local ok, val = ns.Call(C_Spell.IsCurrentSpell, spellId)
        cur = ok and ns.V(val) or nil
    elseif type(IsCurrentSpell) == "function" then
        local ok, val = ns.Call(IsCurrentSpell, spellId)
        cur = ok and ns.V(val) or nil
    end
    return cur == true or cur == 1
end

function ns.SpellOutOfRange(spellId, unit)
    if type(spellId) ~= "number" then return false end
    unit = unit or "target"
    if type(UnitExists) == "function" and ns.Plain(UnitExists, unit) ~= true then return false end
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, inRange = ns.Call(C_Spell.IsSpellInRange, spellId, unit)
        if ok then
            local plain = ns.V(inRange)
            if plain == false or plain == 0 then return true end
            if plain == true or plain == 1 then return false end
        end
    end
    return false
end

local function ReadGcdCooldown()
    local rawStart, rawDur, isActive
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = ns.Call(C_Spell.GetSpellCooldown, 61304)
        if ok and type(info) == "table" then
            rawStart, rawDur = info.startTime, info.duration
            isActive = ns.V(info.isActive)
        end
    elseif type(GetSpellCooldown) == "function" then
        local ok, s, d = ns.Call(GetSpellCooldown, 61304)
        if ok then rawStart, rawDur = s, d end
    end
    local plainStart = rawStart ~= nil and ReadNumber(rawStart) or nil
    local plainDur = rawDur ~= nil and ReadNumber(rawDur) or nil
    return plainStart, plainDur, rawStart, rawDur, isActive
end

function ns.RememberGcd(spellId, key)
    if ns.IsOffGcdSpell(key) then return end
    local s, d = ReadGcdCooldown()
    if s and d and s > 0 and d > 0 and d <= 1.65 then
        ns.state.gcdStart = s
        ns.state.gcdDur = d
    else
        local class = ns.Class and ns.Class()
        local dur = 1.5
        if class == "ROGUE" or (class == "DRUID" and ns.Form and ns.Form() == "cat") then
            dur = 1.0
        elseif type(UnitSpellHaste) == "function" then
            local ok, haste = ns.Call(UnitSpellHaste, "player")
            haste = ok and ReadNumber(haste) or nil
            if haste and haste > 0 then
                dur = math.max(1.0, math.min(1.5, 1.5 / (1 + haste / 100)))
            end
        end
        ns.state.gcdStart = GetTime()
        ns.state.gcdDur = dur
    end
    ns.state.gcdSeq = (ns.state.gcdSeq or 0) + 1
end

function ns.GcdInfo()
    local now = GetTime()
    local s, d, rawS, rawD, active = ReadGcdCooldown()
    if s and d then
        if s > 0 and d > 0 and d <= 1.65 and (s + d) > now then
            ns.state.gcdStart = s
            ns.state.gcdDur = d
            return s, d, nil, nil, ns.state.gcdSeq
        end
        ns.state.gcdStart = nil
        return 0, 0, nil, nil, nil
    end
    if active == false or active == 0 then
        ns.state.gcdStart = nil
        return 0, 0, nil, nil, nil
    end
    local localOn = ns.state.gcdStart and ns.state.gcdDur and (ns.state.gcdStart + ns.state.gcdDur) > now
    if rawS ~= nil and rawD ~= nil and (active == true or active == 1 or localOn) then
        return localOn and ns.state.gcdStart or 0, localOn and ns.state.gcdDur or 0, rawS, rawD, ns.state.gcdSeq
    end
    if localOn then
        return ns.state.gcdStart, ns.state.gcdDur, nil, nil, ns.state.gcdSeq
    end
    return 0, 0, nil, nil, nil
end

function ns.OnRealCooldown(spellId)
    if type(spellId) ~= "number" then return false end
    if ns.ChargeAvailable(spellId) then return false end
    local left, duration = ns.CooldownInfo(spellId)
    if duration and duration > 1.6 then
        if left and left > 0.25 then return true end
        ns.ClearLocalCooldown(spellId)
        return false
    end
    -- Hidden times: the plain flags answer. A cast a moment ago still counts,
    -- because the flags can lag a frame behind it.
    if left == nil and duration == nil then
        local flag = ns.CooldownFlag(spellId)
        if flag == true then return true end
        if flag == false then
            if ns.Recent and ns.Recent(spellId, 0.5) then return true end
            ns.ClearLocalCooldown(spellId)
            return false
        end
    end
    if LocalCooldownActive(spellId) then return true end
    return false
end

local function Flag(value)
    value = ns.V(value)
    return value == true or value == 1
end

-- Mana and reagents only. A hostile target makes Blessing of Freedom look
-- unusable, even though it is cast on yourself.
function ns.HasResource(spellId)
    if type(spellId) ~= "number" then return false end
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, _, noPower = ns.Call(C_Spell.IsSpellUsable, spellId)
        if ok then return not Flag(noPower) end
    end
    if type(IsUsableSpell) == "function" then
        local ok, _, noMana = ns.Call(IsUsableSpell, spellId)
        if ok then return not Flag(noMana) end
    end
    return true
end

-- The client's own answer is the first word. A plain "no" (false, 0 or true
-- for "not enough power") is trusted. When the client hides the answer, which
-- happens in combat, the cost ledger decides instead. A hidden answer is not a "no".
local function PlainFlag(value)
    local plain = ns.V(value)
    if plain == true or plain == 1 then return true end
    if plain == false or plain == 0 then return false end
    return nil
end

-- Returns (usable, missingPower, blockedByCondition).
-- blockedByCondition is true when the client says the spell is unusable for a
-- reason other than resources (e.g. Overpower/Revenge proc not active, wrong stance).
function ns.SpellUsability(spellId)
    if type(spellId) ~= "number" then return false, false, true end
    local usable, noPower
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, u, n = ns.Call(C_Spell.IsSpellUsable, spellId)
        if ok then usable, noPower = u, n end
    elseif type(IsUsableSpell) == "function" then
        local ok, u, n = ns.Call(IsUsableSpell, spellId)
        if ok then usable, noPower = u, n end
    end
    local known = PlainFlag(usable)
    local missing = PlainFlag(noPower)
    if missing == true then return false, true, false end
    if known == false then return false, false, true end
    if missing == nil and ns.CanPay and not ns.CanPay(spellId) then return false, true, false end
    return true, false, false
end

function ns.Usable(spellId)
    local ok = ns.SpellUsability(spellId)
    return ok
end

-- Spells the client only allows below 20% of the target's health. The health
-- number can be hidden, so the client's own usable answer is the signal then.
-- Short of rage still means the window is open. A wrong stance reads as closed.
local HEALTH_GATED = { ["Execute"] = true, ["Hammer of Wrath"] = true }

function ns.HealthGateOpen(key)
    if not HEALTH_GATED[key] then return false end
    local spellId = ns.Resolve(key)
    if type(spellId) ~= "number" then return false end
    local usable, noPower
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, u, n = ns.Call(C_Spell.IsSpellUsable, spellId)
        if ok then usable, noPower = u, n end
    elseif type(IsUsableSpell) == "function" then
        local ok, u, n = ns.Call(IsUsableSpell, spellId)
        if ok then usable, noPower = u, n end
    end
    return PlainFlag(usable) == true or PlainFlag(noPower) == true
end

local function ReadText(value)
    local plain = ns.V(value)
    if type(plain) == "string" and plain ~= "" then return plain end
    return nil
end

-- 0 means the aura is listed and the clock cannot be read. A real remaining
-- time is returned only when the client gives a plain expiration.
local function ReadRemain(expires)
    local plain = tonumber(ns.V(expires))
    if not plain and expires ~= nil then
        local ok, text = pcall(string.format, "%.3f", expires)
        plain = ok and tonumber(text) or nil
    end
    if not plain or plain <= 0 then return 0 end
    local remain = plain - GetTime()
    if remain < 0 then return 0 end
    return remain
end

-- nil when the caster is hidden. false when it is some other unit.
local function CastByUs(source)
    source = ReadText(source)
    if not source or type(UnitIsUnit) ~= "function" then return nil end
    local ok, mine = ns.Call(UnitIsUnit, source, "player")
    if ok and mine == true then return true end
    ok, mine = ns.Call(UnitIsUnit, source, "pet")
    if ok and mine == true then return true end
    if ok then return false end
    return nil
end

local function RowFromAura(aura)
    if type(aura) ~= "table" then return nil end
    local name = ReadText(aura.name)
    local spellId = ReadNumber(aura.spellId)
    if not name and not spellId then return nil end
    local stacks = tonumber(ns.V(aura.applications)) or tonumber(ns.V(aura.charges)) or 0
    if stacks == 0 then stacks = ReadNumber(aura.applications) or 0 end
    if stacks == 0 then stacks = 1 end
    return {
        name = name,
        remain = ReadRemain(aura.expirationTime),
        stacks = stacks,
        spellId = spellId,
        source = aura.sourceUnit,
    }
end

local function AuraAt(unit, index, filter)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, aura = ns.Call(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
        if ok and type(aura) == "table" then
            local row = RowFromAura(aura)
            if not row then return nil end
            return row.name, row.remain, row.stacks, row.spellId
        end
        return nil
    end
    if type(UnitAura) ~= "function" then return nil end
    local ok, name, _, count, _, _, expires, caster, _, _, spellId = ns.Call(UnitAura, unit, index, filter)
    if not ok then return nil end
    local row = RowFromAura({
        name = name,
        applications = count,
        expirationTime = expires,
        spellId = spellId,
        sourceUnit = caster,
    })
    if not row then return nil end
    return row.name, row.remain, row.stacks, row.spellId
end

local AurasAreSecret

-- Aura rows are read once per unit and filter for each tick. Every Suggest
-- pass in the same tick reuses them. ns.InvalidateAuras clears them when a
-- cast, a target change, or an aura change happens.
local auraGen = 0
local auraRows = {}

function ns.InvalidateAuras()
    auraGen = auraGen + 1
end

local function TakeAuraList(unit, filter)
    local list = {}
    if not (C_UnitAuras and C_UnitAuras.GetUnitAuras) then return list end
    local pipe = filter and filter:gsub("%s+", "|") or nil
    local ok, auras = ns.Call(C_UnitAuras.GetUnitAuras, unit, pipe or filter)
    if (not ok or type(auras) ~= "table") and pipe and pipe ~= filter then
        ok, auras = ns.Call(C_UnitAuras.GetUnitAuras, unit, filter)
    end
    if ok and type(auras) == "table" then
        for i = 1, #auras do list[#list + 1] = auras[i] end
    end
    return list
end

local function ScanRows(unit, filter, mine)
    local cacheKey = unit .. "|" .. filter
    local entry = auraRows[cacheKey]
    if entry and entry.gen == auraGen then return entry.rows end
    local rows = {}
    local onPlayer = unit == "player" or (ns.SameUnit and ns.SameUnit(unit, "player"))
    local function keep(row)
        if not row then return end
        if not onPlayer and CastByUs(row.source) == false then return end
        rows[#rows + 1] = { name = row.name, remain = row.remain, stacks = row.stacks, spellId = row.spellId }
    end
    local listed = TakeAuraList(unit, filter)
    for i = 1, #listed do
        keep(RowFromAura(listed[i]))
    end
    -- Index reads are refused while auras are secret. An empty list then
    -- means the cast timer has to decide, not that the debuff is absent.
    if #rows == 0 and not AurasAreSecret() and not (ns.InCombat and ns.InCombat()) then
        for index = 1, 40 do
            local name, remain, stacks, spellId = AuraAt(unit, index, filter)
            if not name and not spellId then break end
            keep({ name = name, remain = remain, stacks = stacks, spellId = spellId })
        end
    end
    auraRows[cacheKey] = { gen = auraGen, rows = rows }
    -- An empty list in combat is a hidden read, not "you have no buffs".
    -- Replacing the cast ledger with that empty list is what kept a seal up.
    local hidden = #rows == 0 and ns.InCombat and ns.InCombat()
    if mine and filter == "HELPFUL" and not hidden and not AurasAreSecret() then
        local snapshot = {}
        for i = 1, #rows do
            local norm = ns.Norm(rows[i].name)
            if norm then
                local remain = rows[i].remain
                snapshot[norm] = (remain and remain > 0) and (GetTime() + remain) or (GetTime() + 3600)
            end
        end
        ns.state.buffUntil = snapshot
    end
    return rows
end

function ns.Aura(unit, key, filter)
    if not unit or not UnitExists(unit) then return nil, 0 end
    local wanted = {}
    local function wantName(name)
        local norm = ns.Norm(name)
        if norm then wanted[norm] = true end
    end
    local names = CandidateNames(key)
    for i = 1, #names do wantName(names[i]) end
    local wantedId = {}
    local function wantId(id)
        if type(id) ~= "number" then return end
        wantedId[id] = true
        wantName(SpellInfo(id))
    end
    local data = ns.SPELLS[key]
    if data then wantId(data.id) end
    wantId(ns.Resolve(key))
    if ns.state and ns.state.castByKey then wantId(ns.state.castByKey[key]) end
    if ns.state and ns.state.learnedAura then wantId(ns.state.learnedAura[key]) end
    if ns.KeyForSpell then
        local bound = ns.char and ns.char.spellBinds and ns.char.spellBinds[key]
        wantId(bound)
    end
    if not next(wanted) and not next(wantedId) then return nil, 0 end
    filter = filter or "HELPFUL|HARMFUL"
    local mine = unit == "player" or ns.SameUnit(unit, "player")
    local rows = ScanRows(unit, filter, mine)
    local seen = #rows
    local hit
    for i = 1, seen do
        local row = rows[i]
        local name, remain, stacks, spellId = row.name, row.remain, row.stacks, row.spellId
        local norm = ns.Norm(name)
        local idHit = spellId and wantedId[spellId]
        local nameHit = norm and wanted[norm]
        if not nameHit and spellId and ns.KeyForSpell and ns.KeyForSpell(spellId) == key then
            idHit = true
        end
        if (idHit or nameHit) and not hit then
            hit = { up = true, remain = remain or 0, stacks = stacks or 1, name = name, spellId = spellId }
        end
    end
    if not hit and C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID then
        for id in pairs(wantedId) do
            local ok, aura = ns.Call(C_UnitAuras.GetUnitAuraBySpellID, unit, id, filter)
            if (not ok or type(aura) ~= "table") then
                ok, aura = ns.Call(C_UnitAuras.GetUnitAuraBySpellID, unit, id)
            end
            local present = ok and type(aura) == "table"
                and (aura.name ~= nil or aura.expirationTime ~= nil or aura.applications ~= nil)
            local row = present and RowFromAura(aura) or nil
            if row and (not row.spellId or row.spellId == id) and CastByUs(row.source) ~= false then
                hit = { up = true, remain = row.remain or 0, stacks = row.stacks or 1, name = row.name, spellId = row.spellId or id }
                break
            end
        end
    end
    if hit and type(hit.spellId) == "number" then
        ns.state.learnedAura = ns.state.learnedAura or {}
        ns.state.learnedAura[key] = hit.spellId
    end
    if hit then return hit, seen end
    return { up = false, remain = 0, stacks = 0 }, seen
end

local Pool, CacheClassTalents

function ns.BuffDuration(key)
    if key == "Slice and Dice" then
        local points = ns.Combo and ns.Combo() or 0
        if points < 1 then points = ns.state.lastCombo or 0 end
        if points < 1 then points = 1 end
        if points > 5 then points = 5 end
        local pool = Pool()
        CacheClassTalents(pool, false)
        local bonus = 1 + 0.15 * (pool.impSnd or 0)
        return (6 + 3 * points) * bonus
    end
    local durations = ns.BUFF_DURATION
    return durations and durations[key] or nil
end

function ns.BuffRemain(key)
    local norm = ns.Norm(key)
    local untilAt = norm and ns.state.buffUntil and ns.state.buffUntil[norm]
    if not untilAt then return nil end
    local remain = untilAt - GetTime()
    if remain < 0 then return 0 end
    return remain
end

-- Stacks of a buff we applied ourselves. Used when combat hides the aura.
function ns.BuffStacks(key)
    local norm = ns.Norm(key)
    local row = norm and ns.state.buffStacks and ns.state.buffStacks[norm]
    if type(row) ~= "table" or not row.untilAt or row.untilAt <= GetTime() then return 0 end
    return row.stacks or 1
end

local SEALS = {
    ["seal of the crusader"] = true,
    ["seal of command"] = true,
    ["seal of righteousness"] = true,
    ["seal of fury"] = true,
    ["seal of light"] = true,
    ["seal of wisdom"] = true,
    ["seal of justice"] = true,
    ["seal of blood"] = true,
    ["seal of vengeance"] = true,
    ["seal of the martyr"] = true,
}

-- A new seal replaces the previous one. The cast is the record, because the
-- aura itself is hidden while fighting.
function ns.NoteSeal(key)
    local norm = ns.Norm(key)
    if not norm or not SEALS[norm] then return end
    ns.state.buffUntil = ns.state.buffUntil or {}
    for other in pairs(SEALS) do
        if other ~= norm then ns.state.buffUntil[other] = nil end
    end
end

local function SpellDescriptionDuration(spellId)
    if type(spellId) ~= "number" or spellId <= 0 then return nil end
    local cached = durDescCache[spellId]
    if cached ~= nil then return cached or nil end
    local desc
    if C_Spell and C_Spell.GetSpellDescription then
        local ok, text = ns.Call(C_Spell.GetSpellDescription, spellId)
        desc = ok and ns.V(text) or nil
    elseif type(GetSpellDescription) == "function" then
        local ok, text = ns.Call(GetSpellDescription, spellId)
        desc = ok and ns.V(text) or nil
    end
    if type(desc) ~= "string" or desc == "" then return nil end
    local lower = desc:lower()
    local val = tonumber(lower:match("over%s+(%d+%.?%d*)%s+sec"))
        or tonumber(lower:match("lasts%s+(%d+%.?%d*)%s+sec"))
        or tonumber(lower:match("for%s+(%d+%.?%d*)%s+sec"))
        or tonumber(lower:match("durante%s+(%d+%.?%d*)%s+s"))
        or tonumber(lower:match("przez%s+(%d+%.?%d*)%s+sek"))
    if not val then
        local mins = tonumber(lower:match("for%s+(%d+%.?%d*)%s+min"))
        if mins then val = mins * 60 end
    end
    if val and val >= 4 and val <= 300 then
        durDescCache[spellId] = val
        return val
    end
    durDescCache[spellId] = false
    return nil
end

function ns.DebuffDuration(key, spellId)
    if key == "Rip" or key == "Rupture" then
        local points = ns.state and ns.state.pool and ns.state.pool.COMBO_POINTS or 0
        if points < 1 then points = ns.state and ns.state.lastCombo or 1 end
        if points < 1 then points = 1 end
        if points > 5 then points = 5 end
        return 6 + 2 * points
    end
    local id = spellId or (ns.state and ns.state.castByKey and ns.state.castByKey[key]) or (ns.Resolve and ns.Resolve(key))
    if type(id) == "number" then
        local liveDur = SpellDescriptionDuration(id)
        if liveDur then return liveDur end
    end
    local level = ns.Level and ns.Level() or 1
    if key == "Rend" then
        if level >= 34 then return 21 end
        if level >= 26 then return 18 end
        if level >= 18 then return 15 end
        if level >= 10 then return 12 end
        return 9
    end
    if key == "Corruption" then
        if level >= 24 then return 18 end
        if level >= 14 then return 15 end
        return 12
    end
    if key == "Moonfire" then
        if level >= 10 then return 12 end
        return 9
    end
    local durations = ns.DEBUFF_DURATION
    return durations and durations[key] or nil
end

local function UnitMarks(unit)
    unit = unit or "target"
    if type(UnitGUID) == "function" then
        local ok, guid = ns.Call(UnitGUID, unit)
        guid = ok and ns.V(guid) or nil
        if type(guid) == "string" and guid ~= "" then return { guid } end
    end
    if type(UnitName) == "function" then
        local ok, name = ns.Call(UnitName, unit)
        name = ok and ns.V(name) or nil
        if type(name) == "string" and name ~= "" then return { unit .. ":" .. name } end
    end
    return { unit }
end

local function UnitMark(unit)
    -- Also used by the rotation engine to remember a stacksBelow glow per target.
    local marks = UnitMarks(unit)
    return marks[1] or unit or "target"
end
ns.UnitMark = UnitMark

local function DebuffRow(key, unit)
    local norm = ns.Norm(key)
    if not norm or not (ns.state.debuffUntil) then return nil end
    local marks = UnitMarks(unit)
    for i = 1, #marks do
        local row = ns.state.debuffUntil[marks[i] .. ":" .. norm]
        if row ~= nil then return row end
    end
    return nil
end

local FAIL_SPELL = { RESIST = true, IMMUNE = true, EVADE = true, DEFLECT = true }
local FAIL_MELEE = { MISS = true, DODGE = true, PARRY = true, IMMUNE = true, EVADE = true, DEFLECT = true }
local MELEE_DEBUFFS = {
    ["Rend"] = true, ["Sunder Armor"] = true, ["Hamstring"] = true,
    ["Rake"] = true, ["Rip"] = true, ["Lacerate"] = true, ["Primal Bite"] = true,
    ["Garrote"] = true, ["Rupture"] = true, ["Death Mark"] = true,
    ["Serpent Sting"] = true, ["Stormstrike"] = true,
}
local WARLOCK_BANES = {
    ["Bane of Agony"] = true,
    ["Bane of Doom"] = true,
    ["Bane of Havoc"] = true,
}

local function DebuffKindFor(key)
    if key == "Thunder Clap" then return "hybrid" end
    if MELEE_DEBUFFS[key] then return "melee" end
    return "spell"
end

local function FailMatches(kind, action)
    if kind == "melee" then return FAIL_MELEE[action] == true end
    if kind == "hybrid" then return FAIL_MELEE[action] == true or action == "RESIST" end
    return FAIL_SPELL[action] == true
end

local function TargetGuidNow()
    local marks = UnitMarks("target")
    return marks and marks[1] or nil
end

-- A successful cast is treated as a landed debuff. Combat cannot confirm it.
function ns.RememberDebuff(key, targetGuid, targetNameNorm)
    local applied = (ns.SPELL_APPLIES and ns.SPELL_APPLIES[key]) or key
    if key == "Judgement" then
        local seal = ns.BuffRemain and ns.BuffRemain("Seal of the Crusader")
        if seal and seal > 0 then applied = "Judgement of the Crusader" end
    end
    if key == "Searing Pain" then applied = "Demonic Brand" end
    local castId = applied == key and ns.state and ns.state.castByKey and ns.state.castByKey[key] or nil
    local seconds = ns.DebuffDuration(applied, castId)
    -- Crusader's judgement is applied once per target. Combat end clears it.
    -- A 20 second timer would put the opener seal back up in the same fight.
    if applied == "Judgement of the Crusader" then seconds = 600 end
    local norm = ns.Norm(applied)
    if not seconds or seconds <= 0 or not norm then return end
    local friendlySpell = ns.FRIEND_AURA and ns.FRIEND_AURA[key]
    ns.state.debuffUntil = ns.state.debuffUntil or {}
    if friendlySpell then
        local friendly = UnitExists("target") and UnitIsFriend("player", "target")
        local unit = friendly and "target" or "player"
        local previous = DebuffRow(applied, unit)
        local stacks = 1
        if type(previous) == "table" and previous.untilAt and previous.untilAt > GetTime() then
            stacks = (previous.stacks or 1) + 1
        end
        local cap = ns.DEBUFF_STACKS and ns.DEBUFF_STACKS[applied]
        if cap and stacks > cap then stacks = cap end
        local row = { untilAt = GetTime() + seconds, stacks = stacks }
        local marks = UnitMarks(unit)
        for i = 1, #marks do
            ns.state.debuffUntil[marks[i] .. ":" .. norm] = row
        end
        return
    end
    local now = GetTime()
    local kind = DebuffKindFor(key)
    local marks = (type(targetGuid) == "string" and targetGuid ~= "") and { targetGuid } or UnitMarks("target")
    local markGuid = marks[1]
    local lastFail = ns.state.lastTargetFail
    if lastFail and (now - lastFail.at) <= 0.15 and lastFail.guid == markGuid and FailMatches(kind, lastFail.action) then
        ns.state.lastTargetFail = nil
        return
    end
    local previous = (type(targetGuid) == "string" and targetGuid ~= "")
        and ns.state.debuffUntil[targetGuid .. ":" .. norm]
        or DebuffRow(applied, "target")
    local stacks = 1
    if type(previous) == "table" and previous.untilAt and previous.untilAt > now then
        stacks = (previous.stacks or 1) + 1
    end
    local cap = ns.DEBUFF_STACKS and ns.DEBUFF_STACKS[applied]
    if cap and stacks > cap then stacks = cap end
    local row = { untilAt = now + seconds, stacks = stacks }
    local saved = {}
    for i = 1, #marks do
        local entryKey = marks[i] .. ":" .. norm
        saved[#saved + 1] = { k = entryKey, prev = ns.state.debuffUntil[entryKey] }
        ns.state.debuffUntil[entryKey] = row
    end
    if WARLOCK_BANES[applied] then
        for other in pairs(WARLOCK_BANES) do
            if other ~= applied then
                local otherNorm = ns.Norm(other)
                if otherNorm then
                    for i = 1, #marks do
                        local otherKey = marks[i] .. ":" .. otherNorm
                        if ns.state.debuffUntil[otherKey] ~= nil then
                            saved[#saved + 1] = { k = otherKey, prev = ns.state.debuffUntil[otherKey] }
                            ns.state.debuffUntil[otherKey] = nil
                        end
                    end
                end
            end
        end
    end
    ns.state.pendingDebuff = { guid = markGuid, kind = kind, saved = saved, at = now }
    if markGuid == "target" then
        ns.state.orphanDebuffs = ns.state.orphanDebuffs or {}
        ns.state.orphanDebuffs[norm] = {
            norm = norm,
            applied = applied,
            nameNorm = targetNameNorm,
            at = now,
        }
    end
end

function ns.AdoptOrphanDebuffs()
    local orphans = ns.state and ns.state.orphanDebuffs
    if not orphans or not next(orphans) then return end
    if type(UnitExists) ~= "function" or ns.Plain(UnitExists, "target") ~= true then return end
    local marks = UnitMarks("target")
    local newMark = marks and marks[1]
    if not newMark or newMark == "target" then return end

    local tgtNameNorm
    if type(UnitName) == "function" then
        local okN, rawName = ns.Call(UnitName, "target")
        local name = okN and ns.V(rawName) or nil
        if type(name) == "string" and name ~= "" and ns.Norm then
            tgtNameNorm = ns.Norm(name:gsub("%-.*$", "")) or ns.Norm(name)
        end
    end

    local now = GetTime()
    local pending = ns.state.pendingDebuff
    local migPending = pending and pending.guid == "target" and type(pending.saved) == "table"
    ns.state.debuffUntil = ns.state.debuffUntil or {}

    for norm, info in pairs(orphans) do
        local age = now - (info.at or 0)
        if age > 2.0 then
            orphans[norm] = nil
        else
            local matched = (info.nameNorm and tgtNameNorm and info.nameNorm == tgtNameNorm)
                or (not (info.nameNorm and tgtNameNorm) and age <= 0.4)
            if matched then
                local oldKey = "target:" .. norm
                local newKey = newMark .. ":" .. norm
                local row = ns.state.debuffUntil[oldKey]
                if row ~= nil then
                    if migPending then
                        for s = 1, #pending.saved do
                            if pending.saved[s].k == oldKey then
                                pending.saved[s].k = newKey
                            end
                        end
                    end
                    ns.state.debuffUntil[newKey] = row
                    ns.state.debuffUntil[oldKey] = nil
                    if info.applied and WARLOCK_BANES[info.applied] then
                        for other in pairs(WARLOCK_BANES) do
                            if other ~= info.applied then
                                local otherNorm = ns.Norm(other)
                                if otherNorm then
                                    local otherKey = newMark .. ":" .. otherNorm
                                    if ns.state.debuffUntil[otherKey] ~= nil then
                                        if migPending then
                                            pending.saved[#pending.saved + 1] = { k = otherKey, prev = ns.state.debuffUntil[otherKey] }
                                        end
                                        ns.state.debuffUntil[otherKey] = nil
                                    end
                                end
                            end
                        end
                    end
                end
                if migPending then pending.guid = newMark end
                orphans[norm] = nil
            end
        end
    end

    if not next(orphans) then
        ns.state.orphanDebuffs = nil
    end
end

function ns.NoteTargetCombatFail(action)
    local act = ns.V(action)
    if type(act) ~= "string" or not (FAIL_MELEE[act] or FAIL_SPELL[act]) then return end
    local guid = TargetGuidNow()
    if not guid then return end
    local now = GetTime()
    local pending = ns.state.pendingDebuff
    if pending and (now - pending.at) <= 0.45 and pending.guid == guid and FailMatches(pending.kind, act) then
        if ns.state.debuffUntil and type(pending.saved) == "table" then
            for i = 1, #pending.saved do
                local item = pending.saved[i]
                ns.state.debuffUntil[item.k] = item.prev
            end
        end
        ns.state.pendingDebuff = nil
        ns.state.lastTargetFail = nil
        return
    end
    ns.state.lastTargetFail = { guid = guid, action = act, at = now }
end

function ns.HandleConflagrate(spellId, targetGuid)
    local desc
    if type(spellId) == "number" then
        if C_Spell and C_Spell.GetSpellDescription then
            local ok, text = ns.Call(C_Spell.GetSpellDescription, spellId)
            desc = ok and ns.V(text) or nil
        elseif type(GetSpellDescription) == "function" then
            local ok, text = ns.Call(GetSpellDescription, spellId)
            desc = ok and ns.V(text) or nil
        end
    end
    if type(desc) == "string" then
        local lower = desc:lower()
        if lower:find("does not consume", 1, true)
            or lower:find("without consuming", 1, true)
            or lower:find("no consume", 1, true) then
            return
        end
    end
    local pool = Pool()
    CacheClassTalents(pool, false)
    if (pool.shadowAndFlameRank or 0) > 0 then return end
    if not ns.state.debuffUntil then return end
    local immNorm = ns.Norm("Immolate")
    if not immNorm then return end
    local marks = (type(targetGuid) == "string" and targetGuid ~= "") and { targetGuid } or UnitMarks("target")
    local saved = {}
    for i = 1, #marks do
        local entryKey = marks[i] .. ":" .. immNorm
        if ns.state.debuffUntil[entryKey] ~= nil then
            saved[#saved + 1] = { k = entryKey, prev = ns.state.debuffUntil[entryKey] }
            ns.state.debuffUntil[entryKey] = nil
        end
    end
    if #saved > 0 then
        ns.state.pendingDebuff = { guid = marks[1], kind = "spell", saved = saved, at = GetTime() }
    end
end

function ns.DebuffRemain(key, unit)
    local row = DebuffRow(key, unit)
    local untilAt = type(row) == "number" and row or (type(row) == "table" and row.untilAt or nil)
    if not untilAt then return nil end
    local remain = untilAt - GetTime()
    if remain < 0 then return 0 end
    return remain
end

function ns.DebuffStacks(key, unit)
    local row = DebuffRow(key, unit)
    if type(row) ~= "table" or not row.untilAt or row.untilAt <= GetTime() then return 0 end
    return row.stacks or 1
end

function ns.RecentKey(key, seconds)
    local at = ns.state.recentKey and ns.state.recentKey[key]
    return at and (GetTime() - at) < seconds
end

-- Out of combat the client answers UnitPower. That number is the start.
-- In combat the same read is empty, so the ledger below moves on its own:
-- spell costs, energy and mana regen, white-hit rage, and rage from damage taken.
local RAGE_COST = {
    ["Heroic Strike"] = 15, ["Rend"] = 10, ["Thunder Clap"] = 20, ["Hamstring"] = 10,
    ["Sunder Armor"] = 15, ["Battle Shout"] = 10, ["Demoralizing Shout"] = 10,
    ["Overpower"] = 5, ["Revenge"] = 5, ["Shield Block"] = 10, ["Cleave"] = 20,
    ["Whirlwind"] = 25, ["Bloodthirst"] = 30, ["Mortal Strike"] = 30, ["Slam"] = 15,
    ["Spearing Strike"] = 15, ["Execute"] = 15,
    ["Shield Slam"] = 20, ["Sweeping Strikes"] = 30, ["Death Wish"] = 10,
    ["Pummel"] = 10, ["Shield Bash"] = 10, ["Maul"] = 15, ["Demoralizing Roar"] = 10,
    ["Swipe"] = 20, ["Primal Bite"] = 15, ["Lacerate"] = 15,
}
local ENERGY_COST = {
    ["Sinister Strike"] = 45, ["Backstab"] = 60, ["Eviscerate"] = 35,
    ["Slice and Dice"] = 25, ["Hemorrhage"] = 35, ["Mutilate"] = 60,
    ["Ghostly Strike"] = 40, ["Garrote"] = 50, ["Rupture"] = 25, ["Death Mark"] = 25,
    ["Shank"] = 5, ["Ambush"] = 60, ["Gouge"] = 45, ["Claw"] = 45, ["Shred"] = 60,
    ["Rake"] = 40, ["Rip"] = 30, ["Ferocious Bite"] = 35, ["Mangle"] = 45, ["Primal Bite"] = 35,
}
local COMBO_GAIN = {
    ["Sinister Strike"] = 1, ["Backstab"] = 1, ["Hemorrhage"] = 1, ["Mutilate"] = 2,
    ["Ghostly Strike"] = 1, ["Garrote"] = 1, ["Premeditation"] = 2,
    ["Ambush"] = 1, ["Claw"] = 1, ["Shred"] = 1, ["Rake"] = 1, ["Mangle"] = 1, ["Primal Bite"] = 1,
}
local COMBO_SPEND = {
    ["Eviscerate"] = true, ["Slice and Dice"] = true, ["Rip"] = true,
    ["Ferocious Bite"] = true, ["Kidney Shot"] = true, ["Rupture"] = true, ["Death Mark"] = true,
}

local function PowerTypeId(token)
    if Enum and Enum.PowerType and Enum.PowerType[token] then return Enum.PowerType[token] end
    return ({ RAGE = 1, MANA = 0, ENERGY = 3, COMBO_POINTS = 4 })[token]
end

local function TokenOfType(powerType)
    powerType = tonumber(ns.V(powerType)) or powerType
    if powerType == 0 then return "MANA" end
    if powerType == 1 then return "RAGE" end
    if powerType == 3 then return "ENERGY" end
    if powerType == 4 then return "COMBO_POINTS" end
    return nil
end

function Pool()
    ns.state.pool = ns.state.pool or {}
    return ns.state.pool
end

local function UsesRage()
    local class = ns.Class and ns.Class()
    if class == "WARRIOR" then return true end
    return class == "DRUID" and ns.Form and ns.Form() == "bear"
end

local function UsesEnergy()
    local class = ns.Class and ns.Class()
    if class == "ROGUE" then return true end
    return class == "DRUID" and ns.Form and ns.Form() == "cat"
end

local function ReadRawPower(token)
    local id = PowerTypeId(token)
    local ok, value = ns.Call(UnitPower, "player", id)
    if ok then
        local number = ReadNumber(value)
        if number ~= nil then return number end
    end
    if token == "COMBO_POINTS" and type(GetComboPoints) == "function" then
        local comboOk, combo = ns.Call(GetComboPoints, "player", "target")
        if comboOk then
            local number = ReadNumber(combo)
            if number ~= nil then return number end
        end
    end
    return nil
end

ns.RawPower = ReadRawPower

local function AddPool(token, delta)
    local pool = Pool()
    local cap = 100
    if token == "COMBO_POINTS" then cap = 5
    elseif token == "MANA" then cap = pool.manaMax or 100000 end
    local cur = pool[token] or 0
    cur = cur + delta
    if cur < 0 then cur = 0 end
    if cur > cap then cur = cap end
    pool[token] = cur
end

-- Vanilla rage constant. Displayed rage, not the client's tenth-of-a-point store.
local function RageGain(damage, dealt, speed)
    local level = ns.Level and ns.Level() or 1
    if level < 1 then level = 1 end
    if level > 60 then level = 60 end
    local c = 0.0091107836 * level * level + 3.225598133 * level + 4.2652911
    if c <= 0 or not damage or damage <= 0 then return 0 end
    if dealt then
        local factor = (speed or 0) * 3.5
        return (damage / c * 7.5 + factor) / 2
    end
    return damage / c * 2.5
end

local function CacheWeapon(pool)
    if type(UnitDamage) == "function" then
        local ok, minD, maxD, minOff, maxOff = ns.Call(UnitDamage, "player")
        if ok then
            minD, maxD = ReadNumber(minD), ReadNumber(maxD)
            minOff, maxOff = ReadNumber(minOff), ReadNumber(maxOff)
            if minD and maxD then pool.mainAvg = (minD + maxD) / 2 end
            if minOff and maxOff and maxOff > 0 then pool.offAvg = (minOff + maxOff) / 2 end
        end
    end
    if type(UnitAttackSpeed) == "function" then
        local ok, main, off = ns.Call(UnitAttackSpeed, "player")
        if ok then
            main, off = ReadNumber(main), ReadNumber(off)
            if main and main > 0.2 then pool.mainSpeed = main end
            if off and off > 0.2 then pool.offSpeed = off else pool.offSpeed = nil end
        end
    end
    if type(UnitPowerMax) == "function" then
        local ok, maxMana = ns.Call(UnitPowerMax, "player", PowerTypeId("MANA"))
        maxMana = ok and ReadNumber(maxMana) or nil
        if maxMana and maxMana > 0 then pool.manaMax = maxMana end
    end
    if type(GetManaRegen) == "function" then
        local ok, idle, casting = ns.Call(GetManaRegen)
        if ok then
            idle, casting = ReadNumber(idle), ReadNumber(casting)
            if idle then pool.idleRegen = idle end
            if casting then pool.castRegen = casting end
        end
    end
end

local function ReadSpellCost(spellId)
    local function fromRow(row)
        if type(row) ~= "table" then return nil end
        local cost = ReadNumber(row.cost or row.minCost)
        local token = TokenOfType(row.type or row.powerType)
        if cost and cost > 0 and token then return cost, token end
        return nil
    end
    local function fromList(costs)
        if type(costs) ~= "table" then return nil end
        if costs.cost or costs.minCost then return fromRow(costs) end
        for i = 1, #costs do
            local cost, token = fromRow(costs[i])
            if cost then return cost, token end
        end
        return nil
    end
    if C_Spell and C_Spell.GetSpellPowerCost then
        local ok, costs = ns.Call(C_Spell.GetSpellPowerCost, spellId)
        if ok then
            local cost, token = fromList(costs)
            if cost then return cost, token end
        end
    end
    if type(GetSpellPowerCost) == "function" then
        local ok, costs = ns.Call(GetSpellPowerCost, spellId)
        if ok then
            local cost, token = fromList(costs)
            if cost then return cost, token end
        end
    end
    return nil
end

local function FallbackCost(key)
    if key and RAGE_COST[key] and UsesRage() then return RAGE_COST[key], "RAGE" end
    if key and ENERGY_COST[key] and UsesEnergy() then return ENERGY_COST[key], "ENERGY" end
    if key == "Mangle" and UsesRage() then return 15, "RAGE" end
    return nil
end

local function SpellCostFor(pool, spellId, key)
    local cost, token
    if spellId then cost, token = ReadSpellCost(spellId) end
    if cost and token then
        pool.costById = pool.costById or {}
        pool.costById[spellId] = { cost = cost, token = token }
        return cost, token
    end
    if spellId and pool.costById and pool.costById[spellId] then
        return pool.costById[spellId].cost, pool.costById[spellId].token
    end
    return FallbackCost(key)
end

local function CachePowerCosts(pool)
    local costs
    if UsesRage() then costs = RAGE_COST
    elseif UsesEnergy() then costs = ENERGY_COST
    else return end
    pool.costById = pool.costById or {}
    for key in pairs(costs) do
        if ns.Knows and ns.Knows(key) then
            local id = ns.Resolve(key)
            if id then
                local cost, token = ReadSpellCost(id)
                if cost and token then
                    pool.costById[id] = { cost = cost, token = token }
                end
            end
        end
    end
end

function CacheClassTalents(pool, force)
    local class = ns.Class and ns.Class()
    if not UsesRage() and class ~= "WARLOCK" and class ~= "ROGUE" then return end
    local now = GetTime()
    if not force and pool.talentsCachedAt and now - pool.talentsCachedAt < 5 then return end
    pool.talentsCachedAt = now
    pool.angerMgmt = false
    pool.shieldSpec = 0
    pool.bloodrageRank = 0
    pool.improvedLifeTap = 0
    pool.shadowAndFlameRank = 0
    pool.impSnd = 0
    pool.flashOfSteel = 0
    pool.bootKnife = 0
    if not ns.ReadTalentTrees then return end
    local trees = ns.ReadTalentTrees()
    if type(trees) ~= "table" then return end
    for t = 1, #trees do
        local talents = trees[t] and trees[t].talents
        if type(talents) == "table" then
            for i = 1, #talents do
                local tal = talents[i]
                local name = tal and ns.Norm and ns.Norm(tal.name)
                local rank = tal and tonumber(tal.rank) or 0
                if name == "anger management" and rank >= 1 then
                    pool.angerMgmt = true
                elseif name == "shield specialization" and rank > 0 then
                    pool.shieldSpec = rank
                elseif name == "improved bloodrage" and rank > 0 then
                    pool.bloodrageRank = rank
                elseif name == "improved life tap" and rank > 0 then
                    pool.improvedLifeTap = rank
                elseif name == "shadow and flame" and rank > 0 then
                    pool.shadowAndFlameRank = rank
                elseif name == "improved slice and dice" and rank > 0 then
                    pool.impSnd = rank
                elseif name == "flash of steel" and rank > 0 then
                    pool.flashOfSteel = rank
                elseif name == "boot knife" and rank > 0 then
                    pool.bootKnife = rank
                end
            end
        end
    end
end

local function BloodrageInstant(spellId)
    local pool = Pool()
    CacheClassTalents(pool, false)
    local rank = pool.bloodrageRank or 0
    local instant = rank == 1 and 12 or (rank >= 2 and 15 or 10)
    local desc
    local id = spellId or 2687
    if C_Spell and C_Spell.GetSpellDescription then
        local ok, text = ns.Call(C_Spell.GetSpellDescription, id)
        desc = ok and ns.V(text) or nil
    elseif type(GetSpellDescription) == "function" then
        local ok, text = ns.Call(GetSpellDescription, id)
        desc = ok and ns.V(text) or nil
    end
    if type(desc) == "string" then
        local parsed = tonumber(desc:match("(%d+)"))
        if parsed and parsed >= 10 and parsed <= 30 and parsed > instant then
            instant = parsed
        end
    end
    return instant
end

local LIFE_TAP_RANK = {
    [1454] = 1, [1455] = 2, [1456] = 3, [11687] = 4, [11688] = 5, [11689] = 6,
}
local LIFE_TAP_BASE = { 20, 65, 130, 210, 300, 420 }

local function LifeTapMana(spellId)
    local pool = Pool()
    CacheClassTalents(pool, false)
    local level = ns.Level and ns.Level() or 60
    local rank = (type(spellId) == "number" and LIFE_TAP_RANK[spellId])
        or math.min(6, math.max(1, math.floor((level - 6) / 10) + 1))
    local learned = 6 + 10 * (rank - 1)
    local base = (LIFE_TAP_BASE[rank] or 20) + math.max(0, math.min(level, learned + 10) - learned)
    local spirit = pool.spirit or 0
    if type(UnitStat) == "function" then
        local okS, _, effSpirit = ns.Call(UnitStat, "player", 5)
        local live = okS and ReadNumber(effSpirit) or nil
        if live and live > 0 then
            spirit = live
            pool.spirit = live
        end
    end
    local improved = pool.improvedLifeTap or 0
    local gain = (base + spirit) * (1 + 0.1 * improved)
    local desc
    if type(spellId) == "number" then
        if C_Spell and C_Spell.GetSpellDescription then
            local ok, text = ns.Call(C_Spell.GetSpellDescription, spellId)
            desc = ok and ns.V(text) or nil
        elseif type(GetSpellDescription) == "function" then
            local ok, text = ns.Call(GetSpellDescription, spellId)
            desc = ok and ns.V(text) or nil
        end
    end
    if type(desc) == "string" then
        local lower = desc:lower()
        local parsed = tonumber(lower:match("into%s+(%d+)%s+mana"))
            or tonumber(lower:match("en%s+(%d+)%s+de%s+man"))
        if parsed and parsed >= 20 and parsed <= 5000 and parsed > gain then
            gain = parsed
        end
    end
    return gain
end

local function ShankEnergy(spellId)
    local pool = Pool()
    CacheClassTalents(pool, false)
    local level = ns.Level and ns.Level() or 60
    local gain = (level >= 48) and 25 or 15
    gain = gain + (pool.flashOfSteel or 0) * 5
    local desc
    if type(spellId) == "number" then
        if C_Spell and C_Spell.GetSpellDescription then
            local ok, text = ns.Call(C_Spell.GetSpellDescription, spellId)
            desc = ok and ns.V(text) or nil
        elseif type(GetSpellDescription) == "function" then
            local ok, text = ns.Call(GetSpellDescription, spellId)
            desc = ok and ns.V(text) or nil
        end
    end
    if type(desc) == "string" then
        local lower = desc:lower()
        local parsed = tonumber(lower:match("restor[^%d]*(%d+)%s+energy"))
            or tonumber(lower:match("generat[^%d]*(%d+)%s+energy"))
            or tonumber(lower:match("return[^%d]*(%d+)%s+energy"))
            or tonumber(lower:match("(%d+)%s+energy"))
        if parsed and parsed >= 10 and parsed <= 60 and parsed > gain then
            gain = parsed
        end
    end
    return gain
end

function ns.SnapshotResources()
    local pool = Pool()
    for _, token in ipairs({ "RAGE", "ENERGY", "MANA", "COMBO_POINTS" }) do
        local number = ReadRawPower(token)
        if number ~= nil then pool[token] = number end
    end
    CacheWeapon(pool)
    CachePowerCosts(pool)
    CacheClassTalents(pool, false)
    if type(UnitStat) == "function" then
        local okS, _, effSpirit = ns.Call(UnitStat, "player", 5)
        local sp = okS and ReadNumber(effSpirit) or nil
        if sp and sp > 0 then pool.spirit = sp end
    end
    if UsesRage() and pool.RAGE == nil then pool.RAGE = 0 end
    if UsesEnergy() and pool.ENERGY == nil then pool.ENERGY = 0 end
    if UsesEnergy() and pool.COMBO_POINTS == nil then pool.COMBO_POINTS = 0 end
    pool.at = GetTime()
end

function ns.BeginResourceCombat()
    ns.SnapshotResources()
    local pool = Pool()
    CacheClassTalents(pool, true)
    pool.rageSurplus = 0
    pool.rageSpentSinceCal = 0
    pool.lastSpendAt = 0
    pool.adrenalineUntil = nil
    pool.recklessCharges = nil
    pool.recklessUntil = nil
    pool.freeSpellUntil = nil
    pool.freeJudgementUntil = nil
    local now = GetTime()
    pool.mainAt = now + (pool.mainSpeed or 2) * 0.35
    if pool.offSpeed then pool.offAt = now + pool.offSpeed * 0.55 else pool.offAt = nil end
    pool.at = now
    ns.state.fighting = true
end

function ns.EndResourceCombat()
    ns.state.fighting = false
    local pool = Pool()
    pool.rageSurplus = 0
    pool.rageSpentSinceCal = 0
    pool.lastSpendAt = 0
    pool.adrenalineUntil = nil
    pool.recklessCharges = nil
    pool.recklessUntil = nil
    pool.freeSpellUntil = nil
    pool.freeJudgementUntil = nil
    ns.SnapshotResources()
    -- Debuffs we only assumed (combat hides them) are forgotten when the fight ends.
    ns.state.debuffUntil = {}
    ns.state.buffStacks = {}
    ns.state.stackWatch = nil
    ns.state.pendingDebuff = nil
    ns.state.orphanDebuffs = nil
    ns.state.lastTargetFail = nil
end

local function AddSwing(pool, damage, speed, now)
    if not UsesRage() or not damage or damage <= 0 then return end
    local gain = RageGain(damage, true, speed)
    if pool.recklessCharges and pool.recklessCharges > 0 and pool.recklessUntil and now < pool.recklessUntil then
        gain = gain + 5
        pool.recklessCharges = pool.recklessCharges - 1
        if pool.recklessCharges <= 0 then pool.recklessUntil = nil end
    end
    AddPool("RAGE", gain)
    pool.lastSwingAt = now
    pool.lastSwingRage = gain
end

local ClientPowerAnswer
local Calibrate

function ns.ResourceTick()
    local pool = Pool()
    local now = GetTime()
    if not ns.state.fighting and ns.InCombat and ns.InCombat() then
        ns.BeginResourceCombat()
    end
    if not ns.state.fighting then
        if now - (pool.cachedAt or 0) > 1 then
            pool.cachedAt = now
            ns.SnapshotResources()
        end
        return
    end
    local prevAt = pool.at or now
    local dt = now - prevAt
    if dt < 0 then dt = 0 end
    pool.at = now
    if UsesRage() and pool.bloodrageUntil and pool.bloodrageUntil > prevAt then
        local hotDt = math.min(now, pool.bloodrageUntil) - prevAt
        if hotDt > 0 then AddPool("RAGE", hotDt) end
        if now >= pool.bloodrageUntil then pool.bloodrageUntil = nil end
    end
    if UsesRage() and pool.angerMgmt then
        AddPool("RAGE", dt / 3)
    end
    if UsesEnergy() and pool.ENERGY ~= nil then
        local rate = (pool.adrenalineUntil and now < pool.adrenalineUntil) and 20 or 10
        pool.ENERGY = math.min(100, pool.ENERGY + dt * rate)
    end
    if pool.MANA ~= nil and pool.manaMax and pool.manaMax > 0 then
        local regen = pool.idleRegen or 0
        if pool.fiveUntil and now < pool.fiveUntil then regen = pool.castRegen or 0 end
        pool.MANA = math.min(pool.manaMax, pool.MANA + dt * regen)
    end
    local guard = 0
    while UsesRage() and pool.mainAvg and pool.mainSpeed and pool.mainAt and now >= pool.mainAt and guard < 4 do
        AddSwing(pool, pool.mainAvg, pool.mainSpeed, now)
        pool.mainAt = pool.mainAt + pool.mainSpeed
        guard = guard + 1
    end
    guard = 0
    while UsesRage() and pool.offAvg and pool.offSpeed and pool.offAt and now >= pool.offAt and guard < 4 do
        AddSwing(pool, pool.offAvg, pool.offSpeed * 0.5, now)
        pool.offAt = pool.offAt + pool.offSpeed
        guard = guard + 1
    end
    -- Calibration asks the client about every known spell, so it runs twice a second, not every tick.
    if now - (pool.calibratedAt or 0) >= 0.5 then
        pool.calibratedAt = now
        Calibrate("RAGE", RAGE_COST, UsesRage)
        Calibrate("ENERGY", ENERGY_COST, UsesEnergy)
    end
end

function ClientPowerAnswer(spellId)
    local usable, noPower
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, u, n = ns.Call(C_Spell.IsSpellUsable, spellId)
        if ok then usable, noPower = u, n end
    elseif type(IsUsableSpell) == "function" then
        local ok, u, n = ns.Call(IsUsableSpell, spellId)
        if ok then usable, noPower = u, n end
    end
    local known = PlainFlag(usable)
    local missing = PlainFlag(noPower)
    if missing == true then return "no" end
    if known == true and missing == false then return "yes" end
    return nil
end

-- The swing estimate drifts. A plain "you can cast this" means rage is at
-- least that spell's cost, and "not enough power" means it is below the cost.
function Calibrate(token, costs, uses)
    if not uses() then return end
    local pool = Pool()
    local floorCost, ceilCost
    for key, fallback in pairs(costs) do
        if ns.Knows(key) then
            local id = ns.Resolve(key)
            local cost, costToken
            if id then cost, costToken = SpellCostFor(pool, id, key) end
            if not cost or costToken ~= token then cost = fallback end
            local answer = id and ClientPowerAnswer(id)
            if answer == "yes" and (not floorCost or cost > floorCost) then floorCost = cost end
            if answer == "no" and (not ceilCost or cost < ceilCost) then ceilCost = cost end
        end
    end
    if token == "RAGE" then
        if ceilCost then
            pool.rageSurplus = 0
            pool.rageSpentSinceCal = 0
            if floorCost and floorCost >= ceilCost then
                pool[token] = floorCost
            elseif pool[token] and pool[token] >= ceilCost then
                pool[token] = math.max(0, ceilCost - 1)
            end
        elseif floorCost then
            local spent = pool.rageSpentSinceCal or 0
            if spent >= 10 and (pool[token] or 0) < floorCost then
                pool.rageSurplus = math.min(35, (pool.rageSurplus or 0) + 8)
            elseif pool.rageSurplus and pool.rageSurplus > 0 and (GetTime() - (pool.lastSpendAt or 0)) > 2.5 then
                pool.rageSurplus = math.max(0, pool.rageSurplus - 2)
            end
            local effFloor = floorCost + (pool.rageSurplus or 0)
            if (pool[token] or 0) < effFloor then
                pool[token] = effFloor
            end
        end
        pool.rageSpentSinceCal = 0
        return
    end
    if floorCost and ceilCost and floorCost >= ceilCost then
        pool[token] = floorCost
    elseif floorCost and (pool[token] or 0) < floorCost then
        pool[token] = floorCost
    elseif ceilCost and pool[token] and pool[token] >= ceilCost then
        pool[token] = ceilCost - 1
        if pool[token] < 0 then pool[token] = 0 end
    end
end

function ns.ResourceDamageTaken(amount)
    if not ns.state.fighting or not UsesRage() then return end
    local damage = ReadNumber(amount)
    if damage and damage > 0 then
        AddPool("RAGE", RageGain(damage, false))
    else
        AddPool("RAGE", 3.5)
    end
end

function ns.ResourceBlocked()
    if not ns.state.fighting or not UsesRage() then return end
    local rank = Pool().shieldSpec or 0
    if rank > 0 then
        AddPool("RAGE", rank * 0.25)
    end
end

function ns.SpendCast(spellId, key)
    local pool = Pool()
    if key == "Bloodrage" and UsesRage() then
        pool.bloodrageUntil = GetTime() + 10
        if ns.state.fighting then
            AddPool("RAGE", BloodrageInstant(spellId))
        end
        return
    end
    if not ns.state.fighting then return end
    if key == "Life Tap" then
        local gain = LifeTapMana(spellId)
        if gain and gain > 0 and pool.MANA ~= nil then
            local cap = pool.manaMax
            pool.MANA = (cap and cap > 0) and math.min(cap, pool.MANA + gain) or (pool.MANA + gain)
        end
        return
    end
    if key == "Inner Focus" then
        pool.freeSpellUntil = GetTime() + 30
        return
    end
    if key == "Swift Judgement" then
        pool.freeJudgementUntil = GetTime() + 10
        return
    end
    if key == "Adrenaline Rush" then
        pool.adrenalineUntil = GetTime() + 15
    elseif key == "Reckless Swings" and UsesRage() then
        pool.recklessCharges = 4
        pool.recklessUntil = GetTime() + 12
    end
    local cost, token = SpellCostFor(pool, spellId, key)
    if cost and token and cost > 0 then
        local now = GetTime()
        if token == "MANA" and pool.freeSpellUntil and now < pool.freeSpellUntil then
            pool.freeSpellUntil = nil
        elseif token == "MANA" and key == "Judgement" and pool.freeJudgementUntil and now < pool.freeJudgementUntil then
            pool.freeJudgementUntil = nil
        else
            if key == "Execute" and token == "RAGE" then pool.RAGE = 0
            else AddPool(token, -cost) end
            if token == "RAGE" then
                pool.rageSpentSinceCal = (pool.rageSpentSinceCal or 0) + cost
                pool.lastSpendAt = now
            elseif token == "MANA" then
                pool.fiveUntil = now + 5
            end
        end
    end
    local gain = key and COMBO_GAIN[key]
    if key == "Mangle" and not (ns.Form and ns.Form() == "cat") then gain = nil end
    if key == "Primal Bite" and not (ns.Form and ns.Form() == "cat") then gain = nil end
    if gain and gain > 0 and UsesEnergy() then AddPool("COMBO_POINTS", gain) end
    if key and COMBO_SPEND[key] then pool.COMBO_POINTS = 0 end
    if key == "Shifting Power" and UsesEnergy() then
        AddPool("ENERGY", 40)
    elseif key == "Shank" and UsesEnergy() then
        AddPool("ENERGY", ShankEnergy(spellId))
        CacheClassTalents(pool, false)
        if (pool.bootKnife or 0) > 0 then
            AddPool("COMBO_POINTS", math.min(2, pool.bootKnife))
        end
    end
    if key == "Heroic Strike" or key == "Cleave" or key == "Maul" then
        local now = GetTime()
        if pool.lastSwingAt and now - pool.lastSwingAt < 0.45 then
            pool.RAGE = math.max(0, (pool.RAGE or 0) - (pool.lastSwingRage or 0))
        end
        pool.mainAt = now + (pool.mainSpeed or 2)
    end
end

function ns.CanPay(spellId)
    local pool = Pool()
    local key = ns.KeyForSpell and ns.KeyForSpell(spellId)
    local cost, token = SpellCostFor(pool, spellId, key)
    if not cost or not token or cost <= 0 then return true end
    local have = pool[token]
    if have == nil then return true end
    return have + 0.05 >= cost
end

function ns.Power(token)
    local pool = Pool()
    if ns.state.fighting and pool[token] ~= nil then return pool[token] end
    local live = ReadRawPower(token)
    if live ~= nil then
        pool[token] = live
        return live
    end
    return pool[token]
end

function ns.PowerPct(token)
    local id = PowerTypeId(token)
    if not (ns.state and ns.state.fighting) and UnitPowerPercent and id then
        local ok, pct = ns.Call(UnitPowerPercent, "player", id)
        if ok then
            local number = ReadNumber(pct)
            if number ~= nil then return number end
        end
    end
    local cur = ns.Power(token)
    if cur == nil then return nil end
    local pool = Pool()
    local max = pool.manaMax
    if not max or max <= 0 then
        local ok, maxPower = ns.Call(UnitPowerMax, "player", id)
        max = ok and ReadNumber(maxPower) or nil
        if max and max > 0 and token == "MANA" then pool.manaMax = max end
    end
    if not max or max <= 0 then return 100 end
    return cur / max * 100
end

function ns.Level()
    local ok, level = ns.Call(UnitLevel, "player")
    level = ok and tonumber(ns.V(level)) or nil
    if not level or level < 1 then return 60 end
    return level
end

function ns.HealthPct(unit)
    local okH, hp = ns.Call(UnitHealth, unit)
    local okM, max = ns.Call(UnitHealthMax, unit)
    local cur = okH and ReadNumber(hp) or nil
    local full = okM and ReadNumber(max) or nil
    if not cur or not full or full <= 0 then return nil end
    return cur / full * 100
end

function ns.Combo()
    local points = ns.Power("COMBO_POINTS")
    if points and points > 0 then ns.state.lastCombo = points end
    return points
end

function ns.EnemyUnit()
    if UnitExists("target") and ns.Hostile("target") and not ns.UnitDead("target") then
        return "target"
    end
    return nil
end

function ns.FriendUnit()
    if UnitExists("mouseover") and UnitIsFriend("player", "mouseover") and not ns.SameUnit("mouseover", "player")
        and not UnitIsDeadOrGhost("mouseover") then
        local pct = ns.HealthPct("mouseover")
        if pct and pct < 98 then return "mouseover" end
    end
    if UnitExists("target") and UnitIsFriend("player", "target") and not UnitIsDeadOrGhost("target") then
        return "target"
    end
    local selfHp = ns.HealthPct("player")
    if selfHp and selfHp < 90 then return "player" end
    return nil
end

function ns.CreatureKind(unit)
    if not unit then return nil end
    local ok, kind = ns.Call(UnitCreatureType, unit)
    kind = ok and ns.V(kind) or nil
    if type(kind) ~= "string" or kind == "" then return nil end
    local text = kind:lower()
    text = text:gsub("ą", "a"):gsub("ć", "c"):gsub("ę", "e"):gsub("ł", "l"):gsub("ń", "n"):gsub("ó", "o"):gsub("ś", "s"):gsub("ź", "z"):gsub("ż", "z")
    text = text:gsub("ä", "a"):gsub("ö", "o"):gsub("ü", "u"):gsub("é", "e"):gsub("è", "e")
    text = text:gsub("[^%a]", "")
    if text:find("undead", 1, true) or text:find("nieumar", 1, true) or text:find("untot", 1, true)
        or text:find("mortviv", 1, true) or text:find("nomuert", 1, true) or text:find("mortoviv", 1, true) then
        return "undead"
    end
    if text:find("demon", 1, true) or text:find("damon", 1, true) or text:find("daimon", 1, true) then
        return "demon"
    end
    return "other"
end

function ns.IsElite(unit)
    if not unit then return false end
    local ok, classif = ns.Call(UnitClassification, unit)
    classif = ok and ns.V(classif) or nil
    if classif == "worldboss" or classif == "elite" or classif == "rareelite" or classif == "rare" then
        return true
    end
    local lvlOk, level = ns.Call(UnitLevel, unit)
    return lvlOk and ns.V(level) == -1
end

-- Enemy nameplates must be on to see more than the target.
local function CVarOn(name)
    local ok, value = ns.Call(GetCVar, name)
    value = ok and ns.V(value) or nil
    if value == nil then return true end
    return tostring(value) == "1"
end

function ns.NameplatesOn()
    return CVarOn("nameplateShowEnemies") and CVarOn("nameplateShowAll")
end

-- The client names each shown nameplate nameplate1 to nameplate40. A token exists only while its plate is shown.
-- The plate frames themselves do not give a usable unit token in this client, so the tokens are read directly.
local NAMEPLATE_TOKENS = {}
for i = 1, 40 do NAMEPLATE_TOKENS[i] = "nameplate" .. i end

-- Nameplates are walked at most twice a second. The answer is only used for AoE and step conditions.
local enemyCountAt, enemyCountValue = -1, 0
local enemyWatch, enemyWatchLast = false, nil

-- One entry per living hostile plate, filled by the same walk that counts enemies:
-- { unit, name, counted, target, aim }. name is nil when the client hides it.
-- aim says whether the monster has the player as its target (nil = hidden).
local enemyPlates = {}
local hitUntil, hitAnyUntil = 0, 0

-- A player is not in the monster list, so a player named like a monster is ignored.
local function PlateName(unit)
    if ns.Plain(UnitIsPlayer, unit) == true then return nil end
    local ok, name = ns.Call(UnitName, unit)
    name = ok and ns.V(name) or nil
    if type(name) ~= "string" or name == "" then return nil end
    return name
end

-- Does this unit have the player as its target. false when it has no target
-- at all, nil when the client hides the answer.
local function AimsAtPlayer(unit)
    local other = unit .. "target"
    local exists = ns.Plain(UnitExists, other)
    if exists == false then return false end
    if exists == nil then return nil end
    return ns.Plain(UnitIsUnit, other, "player")
end

function ns.EnemyCount()
    local now = GetTime()
    if enemyCountAt >= 0 and now - enemyCountAt < 0.5 then return enemyCountValue end
    local count = 0
    local notes = enemyWatch and {} or nil
    local plates = {}
    local closeHit, anyHit, closeHidden, anyHidden = false, false, false, false
    local checkedAim = false
    for i = 1, #NAMEPLATE_TOKENS do
        local unit = NAMEPLATE_TOKENS[i]
        if ns.Plain(UnitExists, unit) == true then
            local verdict
            if not ns.Hostile(unit) then
                verdict = "friendly"
            elseif ns.UnitDead(unit) then
                verdict = "dead"
            else
                -- A hidden answer keeps the plate. Only a plain false drops it.
                local close = ns.Plain(CheckInteractDistance, unit, 3)
                local counted = close ~= false
                if counted then
                    count = count + 1
                    verdict = close == nil and "counted, distance hidden" or "counted"
                else
                    verdict = "far"
                end
                local aim = AimsAtPlayer(unit)
                checkedAim = true
                if aim == true then
                    anyHit = true
                    if counted then closeHit = true end
                elseif aim == nil then
                    anyHidden = true
                    if counted then closeHidden = true end
                end
                plates[#plates + 1] = {
                    unit = unit,
                    name = PlateName(unit),
                    counted = counted,
                    target = ns.SameUnit(unit, "target"),
                    aim = aim,
                }
            end
            if notes then
                notes[#notes + 1] = i .. " " .. verdict .. (ns.Plain(UnitAffectingCombat, unit) and " (fighting)" or "")
            end
        end
    end
    if count == 0 and ns.EnemyUnit() then count = 1 end
    -- Without any plate the target alone says whether something is hitting the player.
    if not checkedAim and ns.EnemyUnit() then
        local aim = AimsAtPlayer("target")
        if aim == true then closeHit, anyHit = true, true
        elseif aim == nil then closeHidden, anyHidden = true, true end
    end
    -- A monster that swaps target for a moment must not make a shield flicker.
    if closeHit then hitUntil = now + 2.5 end
    if anyHit then hitAnyUntil = now + 2.5 end
    enemyPlates = plates
    -- true: something targets the player. false: nothing does. nil: the client hides it.
    local near, any = false, false
    if closeHit or now < hitUntil then near = true elseif closeHidden then near = nil end
    if anyHit or now < hitAnyUntil then any = true elseif anyHidden then any = nil end
    ns.state.hitNear, ns.state.hitAny = near, any
    enemyCountAt, enemyCountValue = now, count
    if notes then
        local line = count .. " counted. " .. (#notes > 0 and table.concat(notes, "; ") or "no nameplates")
        if line ~= enemyWatchLast then
            enemyWatchLast = line
            ns.Print(string.format("[%.1f] Enemies: %s", GetTime() % 1000, line))
        end
    end
    return count
end

-- The plates of the last walk. Calling EnemyCount first keeps them fresh.
function ns.EnemyPlates()
    ns.EnemyCount()
    return enemyPlates
end

-- A new target or a plate that came or went: the next call walks the plates again.
function ns.InvalidateEnemies()
    enemyCountAt = -1
end

-- The name of the enemy target, read from its nameplate. The target unit is the
-- fallback when no plate shows it, for example with nameplates switched off.
function ns.TargetName()
    local plates = ns.EnemyPlates()
    for i = 1, #plates do
        if plates[i].target and plates[i].name then return plates[i].name end
    end
    if ns.EnemyUnit() then return PlateName("target") end
    return nil
end

-- /rh enemies watch: prints a line each time the picture of nameplates changes.
function ns.ToggleEnemyWatch()
    enemyWatch = not enemyWatch
    enemyWatchLast = nil
    enemyCountAt = -1
    if enemyWatch then
        ns.Print("Enemy watch on. A line is printed each time the nameplates change. Type /rhe enemies watch again to stop.")
    else
        ns.Print("Enemy watch off.")
    end
end

local function TriText(value)
    if value == nil then return "hidden" end
    return value and "yes" or "no"
end

-- /rh enemies: one line per nameplate, with the checks EnemyCount uses. Run it while the wrong count is on screen.
function ns.PrintEnemyCheck()
    ns.Print("Nameplates on: " .. TriText(ns.NameplatesOn()) .. ". Nearby enemies counted: " .. ns.EnemyCount() .. ".")
    local shown = 0
    for i = 1, #NAMEPLATE_TOKENS do
        local unit = NAMEPLATE_TOKENS[i]
        if ns.Plain(UnitExists, unit) == true then
            shown = shown + 1
            if shown <= 10 then
                local okName, name = ns.Call(UnitName, unit)
                name = okName and ns.V(name) or "?"
                ns.Print(string.format("  %s %s: hostile %s, dead %s, near %s, in combat %s",
                    unit, tostring(name), TriText(ns.Hostile(unit)), TriText(ns.UnitDead(unit)),
                    TriText(ns.Plain(CheckInteractDistance, unit, 3)), TriText(ns.Plain(UnitAffectingCombat, unit))))
            end
        end
    end
    ns.Print("Nameplates shown: " .. shown .. ".")
end

local function ReadCastId(value)
    local plain = tonumber(ns.V(value))
    if plain then return plain end
    if value == nil then return nil end
    local ok, text = pcall(string.format, "%d", value)
    if ok then return tonumber(text) end
    return nil
end

function ns.UnitCast(unit)
    if not unit or not UnitExists(unit) then return nil end
    local function Finish(name, startMS, endMS, notInterruptible, channel)
        local raw = name
        name = ns.V(name)
        -- A hidden name is still a cast. The unit is casting, only the spell is unknown.
        if type(name) ~= "string" or name == "" then
            if raw == nil or name ~= nil then return nil end
            name = "?"
        end
        local startT = tonumber(ns.V(startMS))
        local endT = tonumber(ns.V(endMS))
        if startT and startT > 100000 then startT = startT / 1000 end
        if endT and endT > 100000 then endT = endT / 1000 end
        local flag = ns.V(notInterruptible)
        local interruptible = flag == false
        local secretNI = nil
        if flag == nil and notInterruptible ~= nil and type(canaccessvalue) == "function" and not canaccessvalue(notInterruptible) then
            interruptible = true
            secretNI = notInterruptible
        end
        -- With the flag hidden, the client's own "now interruptible" and
        -- "not interruptible" events for the target decide, else let C++ mask via SetAlphaFromBoolean.
        if flag == nil and unit == "target" and ns.state then
            if ns.state.targetKick == false then
                interruptible = false
                secretNI = nil
            elseif ns.state.targetKick == true then
                interruptible = true
                secretNI = nil
            end
        end
        local now = GetTime()
        return {
            name = name,
            interruptible = interruptible,
            notInterruptibleSecret = secretNI,
            remaining = endT and math.max(0, endT - now) or nil,
            total = (startT and endT) and math.max(0, endT - startT) or nil,
            channel = channel,
        }
    end
    if type(UnitCastingInfo) == "function" then
        local ok, name, _, _, startMS, endMS, _, _, notInterruptible = ns.Call(UnitCastingInfo, unit)
        if ok and name ~= nil then
            local cast = Finish(name, startMS, endMS, notInterruptible, false)
            if cast then return cast end
        end
    end
    if type(UnitChannelInfo) == "function" then
        local ok, name, _, _, startMS, endMS, _, notInterruptible, spellId = ns.Call(UnitChannelInfo, unit)
        if ok and name ~= nil then
            local cast = Finish(name, startMS, endMS, notInterruptible, true)
            if cast then
                cast.spellId = ReadCastId(spellId)
                return cast
            end
        end
    end
    return nil
end

-- True when the client is painting the proc glow on this spell. nil when the
-- answer is hidden. A hidden answer is not "not glowing".
function ns.SpellOverlayed(key)
    if not (C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed) then return nil end
    local spellId = ns.Resolve and ns.Resolve(key)
    if type(spellId) ~= "number" then return nil end
    return ns.Plain(C_SpellActivationOverlay.IsSpellOverlayed, spellId)
end

local function CastIs(cast, key)
    if not cast then return false end
    local spellId = ns.Resolve and ns.Resolve(key)
    if cast.spellId and spellId and cast.spellId == spellId then return true end
    if cast.spellId and ns.KeyForSpell and ns.KeyForSpell(cast.spellId) == key then return true end
    if cast.name and ns.Norm(cast.name) == ns.Norm(key) then return true end
    return false
end

-- Missile Barrage has no spell id. In combat its name is hidden, and the buff
-- drops when Arcane Missiles starts. The proc glow is the readable signal, and
-- the channel that began under that glow stays the suggestion until it ends.
function ns.NoteMissileBarrage()
    if ns.SpellOverlayed("Arcane Missiles") == true then
        ns.state.missileGlowAt = GetTime()
    end
    local cast = ns.UnitCast("player")
    if not (cast and cast.channel and CastIs(cast, "Arcane Missiles")) then
        ns.state.missileChannelUntil = nil
        return
    end
    local now = GetTime()
    local held = ns.state.missileChannelUntil and now < ns.state.missileChannelUntil
    local recent = ns.state.missileGlowAt and (now - ns.state.missileGlowAt) < 1.25
    if held or recent then
        local remain = cast.remaining
        if not remain or remain <= 0 then remain = 2 end
        ns.state.missileChannelUntil = now + remain
    else
        ns.state.missileChannelUntil = nil
    end
end

function ns.MissileBarrageUp()
    ns.NoteMissileBarrage()
    if ns.SpellOverlayed("Arcane Missiles") == true then return true end
    local untilAt = ns.state.missileChannelUntil
    return untilAt ~= nil and GetTime() < untilAt
end

function ns.TargetCastInterruptible()
    local cast = ns.UnitCast("target")
    return cast ~= nil and cast.interruptible
end

local DISPEL_KIND = {
    magic = "magic", magia = "magic", magie = "magic",
    disease = "disease", choroba = "disease", krankheit = "disease",
    poison = "poison", trucizna = "poison", gift = "poison",
    curse = "curse", klatwa = "curse", fluch = "curse",
}

local function DebuffKind(label)
    if type(label) ~= "string" then return nil end
    local key = label:lower()
    key = key:gsub("ą", "a"):gsub("ć", "c"):gsub("ę", "e"):gsub("ł", "l"):gsub("ń", "n"):gsub("ó", "o"):gsub("ś", "s"):gsub("ź", "z"):gsub("ż", "z")
    return DISPEL_KIND[key]
end

local rootById, rootByName

local function RootIndex()
    if rootById then return end
    rootById, rootByName = {}, {}
    local rows = ns.ROOT_AURAS or {}
    for i = 1, #rows do
        local row = rows[i]
        local kind = row.type
        if kind == "none" then kind = nil end
        if not kind and row.magic then kind = "magic" end
        local root = row.root
        if root == nil then root = true end
        local info = { type = kind, root = root and true or false, fear = row.fear and true or false }
        if type(row.id) == "number" then rootById[row.id] = info end
        local function addName(name)
            local norm = ns.Norm(name)
            if norm and rootByName[norm] == nil then rootByName[norm] = info end
        end
        addName(row.name)
        if row.id then addName(SpellInfo(row.id)) end
    end
end

local function KnownInfo(name, spellId)
    RootIndex()
    if type(spellId) == "number" and rootById[spellId] then return rootById[spellId] end
    local norm = ns.Norm(name)
    if norm and rootByName[norm] then return rootByName[norm] end
    if norm and norm:find("frost nova", 1, true) and rootByName["frost nova"] then
        return rootByName["frost nova"]
    end
    return nil
end

local function KnownDebuffType(name, spellId)
    local info = KnownInfo(name, spellId)
    return info and info.type or nil
end

local function RootLabel(value)
    if type(value) ~= "string" then return false end
    local key = value:lower()
    return key == "root" or key == "roots" or key == "unieruchomienie"
end

function AurasAreSecret()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, secret = ns.Call(C_Secrets.ShouldAurasBeSecret)
        if ok then
            local plain = ns.V(secret)
            if plain == true then return true end
            local okBool, asBool = pcall(function() return secret and true or false end)
            if okBool then return asBool == true end
        end
    end
    return false
end
ns.AurasHidden = AurasAreSecret

-- Secret numbers can sometimes be turned into a plain id with format.
local function SafeSpellId(value)
    if value == nil then return nil end
    local plain = ns.V(value)
    if type(plain) == "number" then return plain end
    local ok, id = pcall(function()
        return tonumber(string.format("%d", value))
    end)
    if ok and type(id) == "number" then return id end
    return nil
end

local function SafeString(value)
    local plain = ns.V(value)
    if type(plain) == "string" then return plain end
    if value == nil then return nil end
    local ok, text = pcall(function() return tostring(value) end)
    if ok and type(text) == "string" and text ~= "" and not text:find("^table:") then
        return text
    end
    return nil
end

-- Forever: GetAuraDataByIndex is refused in combat. GetUnitAuras and
-- GetUnitAuraBySpellID are the paths other Forever addons still use.
local function UnitAuraList(unit, filter)
    local list = {}
    if not unit then return list end
    if C_UnitAuras and C_UnitAuras.GetUnitAuras then
        local pipe = filter and filter:gsub("%s+", "|") or nil
        local ok, auras = ns.Call(C_UnitAuras.GetUnitAuras, unit, pipe or filter)
        if (not ok or type(auras) ~= "table") and pipe and pipe ~= filter then
            ok, auras = ns.Call(C_UnitAuras.GetUnitAuras, unit, filter)
        end
        if ok and type(auras) == "table" then
            for i = 1, #auras do list[#list + 1] = auras[i] end
            return list
        end
    end
    if AurasAreSecret() then return list end
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, aura = ns.Call(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
            if not ok or type(aura) ~= "table" then break end
            list[#list + 1] = aura
        end
    end
    return list
end

local function HarmfulRows(unit)
    local rows = {}
    local seen = {}
    local auras = UnitAuraList(unit, "HARMFUL")
    for i = 1, #auras do
        local aura = auras[i]
        local spellId = SafeSpellId(aura.spellId)
        local name = SafeString(aura.name)
        local dispel = SafeString(aura.dispelName)
        local info = KnownInfo(name, spellId)
        if not info and RootLabel(dispel) then info = { root = true } end
        local key = spellId or ns.Norm(name) or ("row" .. i)
        if not seen[key] then
            seen[key] = true
            rows[#rows + 1] = { name = name, spellId = spellId, dispel = dispel, info = info }
        end
    end
    return rows
end

function ns.DebuffList(unit)
    local list = {}
    if not unit or not UnitExists(unit) then return list end
    local rows = HarmfulRows(unit)
    for i = 1, #rows do
        local row = rows[i]
        local kind = DebuffKind(row.dispel) or (row.info and row.info.type) or KnownDebuffType(row.name, row.spellId)
        if kind then
            list[#list + 1] = { name = row.name or ("spell " .. tostring(row.spellId)), dispel = kind }
        end
    end
    return list
end

-- "magic" when a root can be dispelled, "other" for a net or web, nil if free.
function ns.Rooted(unit)
    if not unit or not UnitExists(unit) then return nil end
    local saw, magic = false, false
    local rows = HarmfulRows(unit)
    for i = 1, #rows do
        local row = rows[i]
        local info = row.info
        if info and info.root then
            saw = true
            if info.type == "magic" or DebuffKind(row.dispel) == "magic" then magic = true end
        end
    end
    if not saw then return nil end
    if magic then return "magic" end
    return "other"
end

function ns.Feared(unit)
    if not unit or not UnitExists(unit) then return false end
    local rows = HarmfulRows(unit)
    for i = 1, #rows do
        local info = rows[i].info
        if info and info.fear then return true end
    end
    return false
end

function ns.InRaid()
    local ok, raid = ns.Call(IsInRaid)
    return ok and raid == true
end

function ns.Recent(spellId, seconds)
    local at = ns.state.recent[spellId]
    return at and (GetTime() - at) < seconds
end

function ns.Heat()
    if ns.state.heatAt and (GetTime() - ns.state.heatAt) > 30 then
        ns.state.heat = 0
    end
    local aura = ns.Aura("player", "Heating Up", "HELPFUL")
    if aura and aura.up then return aura.stacks end
    if ns.SpellOverlayed and ns.SpellOverlayed("Pyroblast") == true then return 3 end
    return ns.state.heat or 0
end

function ns.Eclipse()
    local aura = ns.Aura("player", "Wrath", "HELPFUL")
    if aura and aura.up and aura.stacks > 0 then return aura.stacks end
    return ns.state.eclipse or 0
end

function ns.MacroList()
    local list = {}
    if type(GetNumMacros) ~= "function" or type(GetMacroInfo) ~= "function" then return list end
    local ok, globalCount, charCount = ns.Call(GetNumMacros)
    if not ok then return list end
    globalCount = tonumber(ns.V(globalCount)) or 0
    charCount = tonumber(ns.V(charCount)) or 0
    local accountMax = MAX_ACCOUNT_MACROS or 120
    local function add(index)
        local infoOk, name, icon = ns.Call(GetMacroInfo, index)
        name = infoOk and ns.V(name) or nil
        if type(name) == "string" and name ~= "" then
            list[#list + 1] = { name = name, icon = ns.V(icon) }
        end
    end
    for i = 1, globalCount do add(i) end
    for i = 1, charCount do add(accountMax + i) end
    return list
end

function ns.MacroIndex(name)
    if type(name) ~= "string" or name == "" or type(GetMacroIndexByName) ~= "function" then return 0 end
    local ok, index = ns.Call(GetMacroIndexByName, name)
    index = ok and tonumber(ns.V(index)) or 0
    if not index or index < 1 then return 0 end
    return index
end

-- The spell a macro will cast, when it has exactly one. Script macros return nil.
function ns.MacroSpell(name)
    local index = ns.MacroIndex(name)
    if index < 1 or type(GetMacroSpell) ~= "function" then return nil end
    local ok, spellId = ns.Call(GetMacroSpell, index)
    spellId = ok and tonumber(ns.V(spellId)) or nil
    if spellId and spellId > 0 then return spellId end
    return nil
end
