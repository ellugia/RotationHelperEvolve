local _, ns = ...

local points = { 0, 0, 0 }
local spec = nil
local classFile = nil

local function ReadClass()
    local ok, _, token = ns.Call(UnitClass, "player")
    token = ok and ns.V(token) or nil
    if type(token) ~= "string" and type(UnitClassBase) == "function" then
        local baseOk, base = ns.Call(UnitClassBase, "player")
        token = baseOk and ns.V(base) or token
    end
    if type(token) == "string" then classFile = token:upper() end
end

local function ReadTabs()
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
    if not (C_ClassTalents and C_Traits) then return end
    local ok, configId = ns.Call(C_ClassTalents.GetActiveConfigID)
    configId = ok and configId or nil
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
        if nodeOk and node then
            local x = tonumber(ns.V(node.posX))
            local rank = tonumber(ns.V(node.currentRank)) or 0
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

function ns.Spec()
    return spec
end

function ns.TalentPoints()
    return points[1], points[2], points[3]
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

local function ChosenRotation()
    if not classFile or not ns.char or type(ns.char.choice) ~= "table" then return nil end
    local row = ns.char.choice[classFile]
    local id = row and row.rotation
    if type(id) ~= "string" then return nil end
    local key = id:match("^builtin:(.+)$")
    if not key or key == "" then return nil end
    if ns.ROTATIONS and ns.ROTATIONS[classFile] and ns.ROTATIONS[classFile][key] then
        return key
    end
    return nil
end

function ns.Role()
    if ns.char and ns.char.role then return ns.char.role end
    local chosen = ChosenRotation()
    if chosen == "feral_tank" then return "tank" end
    if chosen and ns.SPEC_ROLE[chosen] then return ns.SPEC_ROLE[chosen] end
    if spec == "feral" and ns.Form() == "bear" then return "tank" end
    return (spec and ns.SPEC_ROLE[spec]) or "dps"
end

function ns.ActiveRotation()
    local chosen = ChosenRotation()
    if chosen then return chosen end
    if not classFile or not spec then return nil end
    local forced = ns.char and ns.char.role
    local trees = ns.TREES[classFile]
    local function SpecForRole(role)
        if not trees then return nil end
        local spent = { points[1], points[2], points[3] }
        local best, bestPts
        for i = 1, #trees do
            if ns.SPEC_ROLE[trees[i]] == role and (not best or spent[i] > bestPts) then
                best = trees[i]
                bestPts = spent[i]
            end
        end
        return best
    end
    if forced == "tank" then
        if classFile == "DRUID" then return "feral_tank" end
        return SpecForRole("tank") or spec
    elseif forced == "healer" then
        return SpecForRole("healer") or spec
    elseif forced == "dps" and ns.SPEC_ROLE[spec] ~= "dps" then
        if classFile == "DRUID" then return "feral" end
        return ns.DEFAULT_SPEC[classFile]
    end
    if spec == "feral" and ns.Role() == "tank" then return "feral_tank" end
    return spec
end

function ns.Variant()
    local rotation = ns.ActiveRotation()
    local key = rotation == "feral_tank" and "feral" or rotation
    local kinds, labels = ns.VariantsFor(classFile, key)
    if not kinds then return nil, nil end
    local saved = ns.char and ns.char.variant and ns.char.variant[key]
    local picked = saved or ns.AutoVariant(classFile, key) or kinds[1]
    return picked, labels and labels[picked] or picked
end

function ns.RotationList(class)
    class = class or ns.Class()
    local list, seen = {}, {}
    local trees = class and ns.TREES and ns.TREES[class] or {}
    local rotations = class and ns.ROTATIONS and ns.ROTATIONS[class] or {}
    for i = 1, #trees do
        local specKey = trees[i]
        if rotations[specKey] then
            list[#list + 1] = specKey
            seen[specKey] = true
        end
    end
    if rotations.feral_tank and not seen.feral_tank then
        local at = #list + 1
        for i = 1, #list do
            if list[i] == "feral" then
                at = i + 1
                break
            end
        end
        table.insert(list, at, "feral_tank")
        seen.feral_tank = true
    end
    local rhList = class and ns.RH_CLASS_ROTATIONS and ns.RH_CLASS_ROTATIONS[class] or {}
    for i = 1, #rhList do
        local rhKey = rhList[i]
        if rotations[rhKey] and not seen[rhKey] then
            list[#list + 1] = rhKey
            seen[rhKey] = true
        end
    end
    local extras = {}
    for specKey in pairs(rotations) do
        if type(specKey) == "string" and not seen[specKey] then extras[#extras + 1] = specKey end
    end
    table.sort(extras)
    for i = 1, #extras do list[#list + 1] = extras[i] end
    return list
end

function ns.CycleRotation()
    local list = ns.RotationList()
    if #list == 0 then
        ns.Print("This class has no rotation to switch.")
        return
    end
    local current = ns.ActiveRotation()
    local nextKey = list[1]
    for i = 1, #list do
        if list[i] == current then
            nextKey = list[i + 1] or list[1]
            break
        end
    end
    if ns.SetSelected then ns.SetSelected("rotation", "builtin:" .. nextKey) end
    local name = (ns.SPEC_NAMES and ns.SPEC_NAMES[nextKey]) or nextKey
    ns.Print("Rotation: " .. name)
end

function ns.CycleVariant()
    local rotation = ns.ActiveRotation()
    local key = rotation == "feral_tank" and "feral" or rotation
    local kinds, labels = ns.VariantsFor(classFile, key)
    if not kinds then
        ns.Print("This spec has one rotation variant.")
        return
    end
    local current = ns.Variant()
    local nextKind = kinds[1]
    for i = 1, #kinds do
        if kinds[i] == current then
            nextKind = kinds[i + 1] or kinds[1]
            break
        end
    end
        ns.char.variant[key] = nextKind
    ns.Print("Variant: " .. ((labels and labels[nextKind]) or nextKind))
end

function ns.PointText()
    return string.format("%d/%d/%d", points[1], points[2], points[3])
end
