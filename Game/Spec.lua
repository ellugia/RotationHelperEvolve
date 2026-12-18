local _, ns = ...

local points = { 0, 0, 0 }
local spec = nil
local specGroup = 1
local classFile = nil
local raceFile = nil
local talentRanks = nil

local function ReadRace()
    if type(UnitRace) ~= "function" then return end
    local ok, _, token = ns.Call(UnitRace, "player")
    token = ok and ns.V(token) or nil
    if type(token) == "string" and token ~= "" then raceFile = token:upper() end
end

local function ReadSpecGroup()
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        local ok, g = ns.Call(C_SpecializationInfo.GetActiveSpecGroup)
        g = ok and tonumber(ns.V(g)) or nil
        if g and g > 0 then return g end
    end
    if type(GetActiveTalentGroup) == "function" then
        local ok, g = ns.Call(GetActiveTalentGroup)
        g = ok and tonumber(ns.V(g)) or nil
        if g and g > 0 then return g end
    end
    return 1
end

local function ReadClass()
    local ok, _, token = ns.Call(UnitClass, "player")
    token = ok and ns.V(token) or nil
    if type(token) ~= "string" and type(UnitClassBase) == "function" then
        local baseOk, base = ns.Call(UnitClassBase, "player")
        token = baseOk and ns.V(base) or token
    end
    if type(token) == "string" then classFile = token:upper() end
    ReadRace()
end

local function ReadTabs()
    specGroup = ReadSpecGroup()
    points[1], points[2], points[3] = 0, 0, 0
    if C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo then
        for index = 1, 4 do
            local ok, specId, _, _, _, _, _, spent = ns.Call(C_SpecializationInfo.GetSpecializationInfo, index)
            if not ok or ns.V(specId) == nil or ns.V(specId) == 0 then break end
            points[index] = tonumber(ns.V(spent)) or 0
        end
        if (points[1] + points[2] + points[3]) > 0 then return end
    end
    if type(GetTalentTabInfo) == "function" then
        for index = 1, 3 do
            local ok, _, _, spent = ns.Call(GetTalentTabInfo, index)
            if ok then points[index] = tonumber(ns.V(spent)) or 0 end
        end
        if (points[1] + points[2] + points[3]) > 0 then return end
    end
    if not (C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo) then return end
    local configId
    if C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
        local okCfg, cid = ns.Call(C_SpecializationInfo.GetCombatConfigIDForSpecGroup, specGroup)
        cid = okCfg and tonumber(ns.V(cid)) or nil
        if cid and cid > 0 then configId = cid end
    end
    if not configId and C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok, cid = ns.Call(C_ClassTalents.GetActiveConfigID)
        cid = ok and tonumber(ns.V(cid)) or nil
        if cid and cid > 0 then configId = cid end
    end
    if not configId then return end
    local infoOk, info = ns.Call(C_Traits.GetConfigInfo, configId)
    local treeId = infoOk and info and info.treeIDs and info.treeIDs[1]
    if not treeId then return end
    local nodesOk, nodes = ns.Call(C_Traits.GetTreeNodes, treeId)
    if not nodesOk or type(nodes) ~= "table" then return end
    local left, right = math.huge, -math.huge
    local rows = {}
    for i = 1, #nodes do
        local nodeOk, node = ns.Call(C_Traits.GetNodeInfo, configId, nodes[i])
        if nodeOk and type(node) == "table" and node.isVisible ~= false then
            local x = tonumber(ns.V(node.posX))
            local curRank = tonumber(ns.V(node.currentRank)) or 0
            local boughtRank = tonumber(ns.V(node.ranksPurchased)) or 0
            local rank = math.max(curRank, boughtRank)
            if x then
                if x < left then left = x end
                if x > right then right = x end
                rows[#rows + 1] = { x = x, rank = rank }
            end
        end
    end
    local width = (right - left) / 3
    for i = 1, #rows do
        local tree = 1
        if width > 0 then
            tree = math.min(3, math.floor((rows[i].x - left) / width) + 1)
        end
        points[tree] = points[tree] + rows[i].rank
    end
end

function ns.RefreshSpec()
    talentRanks = nil
    ReadClass()
    ReadTabs()
    local trees = classFile and ns.TREES[classFile]
    if not trees then
        spec = nil
        return
    end
    local best, bestIndex = 0, 1
    for i = 1, 3 do
        if points[i] > best then
            best = points[i]
            bestIndex = i
        end
    end
    if best == 0 then
        spec = ns.DEFAULT_SPEC[classFile]
        if classFile == "DRUID" then
            local form = ns.Form and ns.Form() or nil
            if form == "cat" or form == "bear" then spec = "feral" end
        end
    else
        spec = trees[bestIndex]
    end
end

function ns.Class()
    return classFile
end

function ns.Race()
    if not raceFile then ReadRace() end
    return raceFile
end

function ns.Spec()
    return spec
end

function ns.TalentPoints()
    return points[1], points[2], points[3]
end

function ns.PlayerTalentRanks()
    if talentRanks then return talentRanks end
    if type(ns.ReadTalentTrees) ~= "function" then return {} end
    local trees = ns.ReadTalentTrees()
    if type(trees) ~= "table" or #trees == 0 then return {} end
    local map = {}
    for t = 1, #trees do
        local list = trees[t] and trees[t].talents
        if type(list) == "table" then
            for i = 1, #list do
                local tl = list[i]
                if tl and type(tl.name) == "string" and (tl.rank or 0) > 0 then
                    map[tl.name] = tl.rank
                end
            end
        end
    end
    talentRanks = map
    return talentRanks
end

function ns.HasTalent(name, minRank)
    if type(name) ~= "string" or name == "" then return false end
    local ranks = ns.PlayerTalentRanks()
    return (ranks[name] or 0) >= (tonumber(minRank) or 1)
end

function ns.Form()
    local ok, index = ns.Call(GetShapeshiftForm)
    index = ok and tonumber(ns.V(index)) or 0
    if not index or index == 0 then return nil end
    if type(GetShapeshiftFormInfo) ~= "function" then return nil end
    local infoOk, a, b, c, d, e = ns.Call(GetShapeshiftFormInfo, index)
    if not infoOk then return nil end
    local values = { a, b, c, d, e }
    for i = 1, #values do
        local value = ns.V(values[i])
        if type(value) == "number" then
            for form, ids in pairs(ns.FORM_SPELLS) do
                for n = 1, #ids do
                    if ids[n] == value then return form end
                end
            end
        elseif type(value) == "string" and C_Spell and C_Spell.GetSpellInfo then
            local norm = ns.Norm(value)
            for form, ids in pairs(ns.FORM_SPELLS) do
                for n = 1, #ids do
                    local spellOk, info = ns.Call(C_Spell.GetSpellInfo, ids[n])
                    local name = spellOk and type(info) == "table" and ns.V(info.name) or nil
                    if norm and name and ns.Norm(name) == norm then return form end
                end
            end
        end
    end
    if ns.Aura then
        local keys = {
            cat = "Cat Form", bear = "Dire Bear Form", moonkin = "Moonkin Form",
            battle = "Battle Stance", defensive = "Defensive Stance", berserker = "Berserker Stance",
        }
        for form, key in pairs(keys) do
            local aura = ns.Aura("player", key, "HELPFUL")
            if aura and aura.up then return form end
        end
        local bear = ns.Aura("player", "Bear Form", "HELPFUL")
        if bear and bear.up then return "bear" end
    end
    return nil
end

function ns.Role()
    if ns.char and ns.char.role then return ns.char.role end
    if spec == "feral" and ns.Form() == "bear" then return "tank" end
    return (spec and ns.SPEC_ROLE[spec]) or "dps"
end

function ns.ActiveSpec()
    if not classFile then return nil end
    local current = spec or (ns.DEFAULT_SPEC and ns.DEFAULT_SPEC[classFile])
    if not current then return nil end
    if current == "feral" and ((ns.char and ns.char.role == "tank") or ns.Form() == "bear") then
        return "feral_tank"
    end
    return current
end

function ns.ActiveRotation()
    return ns.ActiveSpec()
end

function ns.PointText()
    return string.format("%d/%d/%d", points[1], points[2], points[3])
end

function ns.ActiveSpecGroup()
    specGroup = ReadSpecGroup()
    return specGroup or 1
end

function ns.NumSpecGroups()
    if C_SpecializationInfo and C_SpecializationInfo.GetNumSpecGroups then
        local ok, n = ns.Call(C_SpecializationInfo.GetNumSpecGroups)
        n = ok and tonumber(ns.V(n)) or nil
        if n and n > 0 then return n end
    end
    if type(GetNumTalentGroups) == "function" then
        local ok, n = ns.Call(GetNumTalentGroups)
        n = ok and tonumber(ns.V(n)) or nil
        if n and n > 0 then return n end
    end
    return 1
end

function ns.SpecGroupLabel(group)
    local g = tonumber(group) or ns.ActiveSpecGroup()
    if g == 1 then return "Primary" end
    if g == 2 then return "Secondary" end
    return "Spec " .. tostring(g)
end

function ns.ActiveSpecSlot()
    local active = ns.ActiveSpec()
    if not active then return nil end
    return tostring(ns.ActiveSpecGroup()) .. ":" .. active
end

function ns.SpecSlotLabel(slotKey)
    if type(slotKey) == "string" then
        local g, s = slotKey:match("^(%d+):(.+)$")
        if g and s then
            local sName = (ns.SPEC_NAMES and ns.SPEC_NAMES[s]) or s
            return ns.SpecGroupLabel(g) .. " (" .. sName .. ")"
        end
    end
    return (ns.SPEC_NAMES and ns.SPEC_NAMES[slotKey]) or tostring(slotKey or "Spec")
end
