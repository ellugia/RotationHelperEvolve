local _, ns = ...

-- A plain number, or nil. string.format("%d") is the read that still works when
-- the client hands back a secret value that tostring and tonumber will not accept.
local function PlainNumber(value)
    if value == nil then return nil end
    local ok, text = pcall(string.format, "%d", value)
    if not ok or type(text) ~= "string" then return nil end
    return tonumber(text)
end

local function PlainText(value)
    if value == nil then return nil end
    local ok, text = pcall(tostring, value)
    if ok and type(text) == "string" and text ~= "" then return text end
    return nil
end

local function AddTalent(list, talent)
    if not talent or not talent.name then return end
    list[#list + 1] = talent
end

local function ReadClassic()
    if type(GetNumTalentTabs) ~= "function" or type(GetTalentInfo) ~= "function" then return nil end
    local ok, count = ns.Call(GetNumTalentTabs)
    count = ok and PlainNumber(count) or 0
    if count < 1 then return nil end
    local trees = {}
    for tab = 1, count do
        local tabOk, name, icon, _, fileName = ns.Call(GetTalentTabInfo, tab)
        if not tabOk then break end
        name = PlainText(name)
        local talents = {}
        local numOk, num = ns.Call(GetNumTalents, tab)
        num = numOk and PlainNumber(num) or 0
        for index = 1, num do
            local infoOk, tname, ticon, tier, column, rank, maxRank = ns.Call(GetTalentInfo, tab, index)
            if infoOk then
                tname = PlainText(tname)
                tier = PlainNumber(tier)
                column = PlainNumber(column)
                if tname and tier and column then
                    local preTier, preColumn
                    if type(GetTalentPrereqs) == "function" then
                        local preOk, pt, pc = ns.Call(GetTalentPrereqs, tab, index)
                        if preOk then
                            preTier = PlainNumber(pt)
                            preColumn = PlainNumber(pc)
                            -- 0 or a negative value means "no prerequisite". In Lua 0 is
                            -- truthy, so keeping it would block a talent that has none.
                            if preTier and preTier < 1 then preTier = nil end
                            if preColumn and preColumn < 1 then preColumn = nil end
                            if not preTier or not preColumn then preTier, preColumn = nil, nil end
                        end
                    end
                    AddTalent(talents, {
                        name = tname,
                        icon = ns.V(ticon),
                        tier = tier,
                        column = column,
                        rank = PlainNumber(rank) or 0,
                        maxRank = PlainNumber(maxRank) or 1,
                        preTier = preTier,
                        preColumn = preColumn,
                        tab = tab,
                        index = index,
                    })
                end
            end
        end
        if #talents > 0 then
            trees[#trees + 1] = {
                name = name or ("Tree " .. tab),
                icon = ns.V(icon),
                fileName = ns.V(fileName),
                talents = talents,
            }
        end
    end
    if #trees == 0 then return nil end
    return trees
end

local function SpellOf(spellId)
    if not spellId or not (C_Spell and C_Spell.GetSpellInfo) then return nil, nil end
    local ok, info = ns.Call(C_Spell.GetSpellInfo, spellId)
    if not ok or type(info) ~= "table" then return nil, nil end
    return ns.V(info.name), ns.V(info.iconID)
end

local function GridAxis(values, stepHint)
    local out = {}
    if #values == 0 then return out end
    local sorted = {}
    for i = 1, #values do sorted[i] = values[i] end
    table.sort(sorted)
    local span = sorted[#sorted] - sorted[1]
    if span <= 0 then
        for i = 1, #sorted do out[sorted[i]] = 1 end
        return out
    end
    local step = stepHint
    if not step or step <= 0 then
        local gaps = {}
        for i = 2, #sorted do
            local d = sorted[i] - sorted[i - 1]
            if d > span * 0.06 then gaps[#gaps + 1] = d end
        end
        step = span / 6
        if #gaps > 0 then
            table.sort(gaps)
            step = gaps[math.max(1, math.ceil(#gaps * 0.35))]
        end
    end
    local tol = step * 0.42
    local firstCenter
    local i = 1
    while i <= #sorted do
        local anchor = sorted[i]
        local sum = anchor
        local j = i + 1
        while j <= #sorted and (sorted[j] - anchor) <= tol do
            sum = sum + sorted[j]
            j = j + 1
        end
        local center = sum / (j - i)
        if not firstCenter then firstCenter = center end
        local gridIdx = math.max(1, math.floor((center - firstCenter) / step + 0.5) + 1)
        for k = i, j - 1 do
            out[sorted[k]] = gridIdx
        end
        i = j
    end
    return out
end

local function AxisBounds(values, fallbackLow, fallbackHigh)
    local n = #values
    if n < 4 then return fallbackLow, fallbackHigh end
    table.sort(values)
    local trim = math.floor(n / 4)
    local q1 = values[trim + 1]
    local q3 = values[n - trim]
    local margin = math.max((q3 - q1) * 3, 15000)
    return q1 - margin, q3 + margin
end

local function FilterOffCanvas(raw)
    local xs, ys = {}, {}
    for i = 1, #raw do
        xs[#xs + 1] = raw[i].x
        ys[#ys + 1] = raw[i].y
    end
    local lowX, highX = AxisBounds(xs, -15000, 30000)
    local lowY, highY = AxisBounds(ys, -15000, 25000)
    local kept = {}
    for i = 1, #raw do
        local item = raw[i]
        if item.x >= lowX and item.x <= highX and item.y >= lowY and item.y <= highY then
            kept[#kept + 1] = item
        end
    end
    if #kept == 0 then return raw end
    return kept
end

local function SplitThreeTrees(raw)
    local groups = { {}, {}, {} }
    if #raw == 0 then return groups, nil end
    local xs, seen = {}, {}
    local left, right = math.huge, -math.huge
    for i = 1, #raw do
        local x = raw[i].x
        if x < left then left = x end
        if x > right then right = x end
        if not seen[x] then
            seen[x] = true
            xs[#xs + 1] = x
        end
    end
    table.sort(xs)
    local xSpan = right - left
    if xSpan <= 0 then
        for i = 1, #raw do groups[1][i] = raw[i] end
        return groups, nil
    end
    local centers = {}
    local jitter = xSpan * 0.015
    local i = 1
    while i <= #xs do
        local anchor = xs[i]
        local sum = anchor
        local j = i + 1
        while j <= #xs and (xs[j] - anchor) <= jitter do
            sum = sum + xs[j]
            j = j + 1
        end
        centers[#centers + 1] = sum / (j - i)
        i = j
    end
    if #centers < 3 then
        local span = xSpan / 3
        for k = 1, #raw do
            local tree = math.min(3, math.floor((raw[k].x - left) / span) + 1)
            groups[tree][#groups[tree] + 1] = raw[k]
        end
        return groups, nil
    end
    local gapList = {}
    for c = 2, #centers do
        gapList[#gapList + 1] = {
            idx = c - 1,
            gap = centers[c] - centers[c - 1],
            mid = (centers[c] + centers[c - 1]) / 2,
        }
    end
    table.sort(gapList, function(a, b) return a.gap > b.gap end)
    local cut1 = gapList[1].mid
    local cut2 = gapList[2].mid
    if cut1 > cut2 then cut1, cut2 = cut2, cut1 end
    for k = 1, #raw do
        local x = raw[k].x
        local tree = x < cut1 and 1 or (x < cut2 and 2 or 3)
        groups[tree][#groups[tree] + 1] = raw[k]
    end
    local secondLargestGap = gapList[2].gap
    local colGaps = {}
    for g = 3, #gapList do
        local d = gapList[g].gap
        if d > 0 and (d < secondLargestGap * 0.8 or d < xSpan * 0.15) then
            colGaps[#colGaps + 1] = d
        end
    end
    local colStep
    if #colGaps > 0 then
        table.sort(colGaps)
        colStep = colGaps[math.max(1, math.ceil(#colGaps * 0.5))]
    end
    return groups, colStep
end

local function ActiveConfigId()
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
        local okGroup, group = ns.Call(C_SpecializationInfo.GetActiveSpecGroup)
        local groupId = okGroup and PlainNumber(group) or nil
        if groupId then
            local okCfg, cid = ns.Call(C_SpecializationInfo.GetCombatConfigIDForSpecGroup, groupId)
            local configId = okCfg and PlainNumber(cid) or nil
            if configId and configId > 0 then return configId end
        end
    end
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok, cid = ns.Call(C_ClassTalents.GetActiveConfigID)
        local configId = ok and PlainNumber(cid) or nil
        if configId and configId > 0 then return configId end
    end
    return nil
end

local function ReadTraits()
    if not (C_Traits and C_Traits.GetNodeInfo and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes) then return nil end
    local configId = ActiveConfigId()
    if not configId then return nil end
    local infoOk, info = ns.Call(C_Traits.GetConfigInfo, configId)
    if not infoOk or type(info) ~= "table" or not info.treeIDs then return nil end
    local treeId = info.treeIDs[1]
    if not treeId then return nil end
    local nodesOk, nodes = ns.Call(C_Traits.GetTreeNodes, treeId)
    if not nodesOk or type(nodes) ~= "table" then return nil end
    local raw = {}
    for i = 1, #nodes do
        local nodeOk, node = ns.Call(C_Traits.GetNodeInfo, configId, nodes[i])
        if nodeOk and type(node) == "table" and node.isVisible ~= false then
            local x = PlainNumber(node.posX)
            local y = PlainNumber(node.posY)
            local maxRank = PlainNumber(node.maxRanks) or 1
            local currentRank = PlainNumber(node.currentRank) or 0
            local ranksPurchased = PlainNumber(node.ranksPurchased) or 0
            local rank = math.max(currentRank, ranksPurchased)
            local edges
            if type(node.visibleEdges) == "table" and #node.visibleEdges > 0 then
                edges = {}
                for e = 1, #node.visibleEdges do
                    local edge = node.visibleEdges[e]
                    local targetId = type(edge) == "table" and PlainNumber(edge.targetNode)
                    if targetId then edges[#edges + 1] = targetId end
                end
            end
            local entryId
            if type(node.activeEntry) == "table" then
                entryId = ns.V(node.activeEntry.entryID)
            end
            if not entryId and type(node.entryIDsWithCommittedRanks) == "table" then
                entryId = ns.V(node.entryIDsWithCommittedRanks[1])
            end
            if not entryId and type(node.entryIDs) == "table" then
                entryId = ns.V(node.entryIDs[1])
            end
            local name, icon, spellId, desc
            if entryId and C_Traits.GetEntryInfo then
                local entryOk, entry = ns.Call(C_Traits.GetEntryInfo, configId, entryId)
                if entryOk and type(entry) == "table" then
                    local defId = ns.V(entry.definitionID)
                    if defId and C_Traits.GetDefinitionInfo then
                        local defOk, def = ns.Call(C_Traits.GetDefinitionInfo, defId)
                        if defOk and type(def) == "table" then
                            name = PlainText(def.overrideName)
                            desc = PlainText(def.overrideDescription)
                            spellId = ns.V(def.spellID)
                            local spellName, spellIcon = SpellOf(spellId)
                            name = name or spellName
                            icon = spellIcon
                        end
                    end
                end
            end
            if x and y and name then
                raw[#raw + 1] = {
                    x = x, y = y, name = name, icon = icon, entryId = entryId, spellId = spellId, desc = desc,
                    rank = rank, maxRank = maxRank, nodeId = nodes[i], edges = edges,
                }
            end
        end
    end
    if #raw == 0 then return nil end
    raw = FilterOffCanvas(raw)
    local groups, colStep = SplitThreeTrees(raw)
    local allYs, seenAllY = {}, {}
    for i = 1, #raw do
        local y = raw[i].y
        if not seenAllY[y] then
            seenAllY[y] = true
            allYs[#allYs + 1] = y
        end
    end
    local yIndex = GridAxis(allYs)
    local class = ns.Class()
    local order = class and ns.TREES[class]
    local trees = {}
    for t = 1, 3 do
        local xs, seenX = {}, {}
        for i = 1, #groups[t] do
            local x = groups[t][i].x
            if not seenX[x] then
                seenX[x] = true
                xs[#xs + 1] = x
            end
        end
        local xIndex = GridAxis(xs, colStep)
        local talents = {}
        local byNodeId = {}
        for i = 1, #groups[t] do
            local item = groups[t][i]
            local talent = {
                name = item.name,
                icon = item.icon,
                entryId = item.entryId,
                spellId = item.spellId,
                desc = item.desc,
                tier = yIndex[item.y] or 1,
                column = xIndex[item.x] or 1,
                nodeId = item.nodeId,
                rank = item.rank,
                maxRank = item.maxRank,
            }
            AddTalent(talents, talent)
            if item.nodeId then byNodeId[item.nodeId] = talent end
        end
        for i = 1, #groups[t] do
            local item = groups[t][i]
            local src = item.nodeId and byNodeId[item.nodeId]
            if src and item.edges then
                for e = 1, #item.edges do
                    local dst = byNodeId[item.edges[e]]
                    if dst and src ~= dst and src.tier <= dst.tier then
                        dst.preTier = src.tier
                        dst.preColumn = src.column
                    end
                end
            end
        end
        local specKey = order and order[t]
        trees[t] = {
            name = (specKey and ns.SPEC_NAMES[specKey]) or ("Tree " .. t),
            talents = talents,
        }
    end
    return trees
end

function ns.ReadTalentTrees()
    return ReadClassic() or ReadTraits()
end

function ns.AttachGoldRing(icon, ringSize, skipMask)
    if not icon then return nil end
    if icon.rhRing then
        icon.rhRing:SetSize(ringSize, ringSize)
        return icon.rhRing
    end
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local parent = icon:GetParent()
    if not skipMask and parent and parent.CreateMaskTexture then
        local ok, mask = pcall(parent.CreateMaskTexture, parent)
        if ok and mask then
            mask:SetAllPoints(icon)
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            pcall(icon.AddMaskTexture, icon, mask)
        end
    end
    local ring = parent:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Common\\GoldRing")
    ring:SetPoint("CENTER", icon, "CENTER", 0, 0)
    ring:SetSize(ringSize, ringSize)
    icon.rhRing = ring
    return ring
end

local OFFICIAL_SPEC = {
    WARRIOR = {
        arms = "Interface\\Icons\\Ability_Warrior_SavageBlow",
        fury = "Interface\\Icons\\Ability_Warrior_InnerRage",
        protection = "Interface\\Icons\\Ability_Warrior_DefensiveStance",
    },
    PALADIN = {
        holy = "Interface\\Icons\\Spell_Holy_HolyBolt",
        protection = "Interface\\Icons\\Spell_Holy_DevotionAura",
        retribution = "Interface\\Icons\\Spell_Holy_AuraOfLight",
    },
    HUNTER = {
        beastmastery = "Interface\\Icons\\Ability_Hunter_BeastTaming",
        marksmanship = "Interface\\Icons\\Ability_Marksmanship",
        survival = "Interface\\Icons\\Ability_Hunter_SwiftStrike",
    },
    ROGUE = {
        assassination = "Interface\\Icons\\Ability_Rogue_Eviscerate",
        combat = "Interface\\Icons\\Ability_BackStab",
        subtlety = "Interface\\Icons\\Ability_Stealth",
    },
    PRIEST = {
        discipline = "Interface\\Icons\\Spell_Holy_PowerWordShield",
        holy = "Interface\\Icons\\Spell_Holy_HolyBolt",
        shadow = "Interface\\Icons\\Spell_Shadow_ShadowWordPain",
    },
    SHAMAN = {
        elemental = "Interface\\Icons\\Spell_Nature_Lightning",
        enhancement = "Interface\\Icons\\Spell_Nature_LightningShield",
        restoration = "Interface\\Icons\\Spell_Nature_MagicImmunity",
    },
    MAGE = {
        arcane = "Interface\\Icons\\Spell_Holy_MagicalSentry",
        fire = "Interface\\Icons\\Spell_Fire_FireBolt02",
        frost = "Interface\\Icons\\Spell_Frost_FrostBolt02",
    },
    WARLOCK = {
        affliction = "Interface\\Icons\\Spell_Shadow_DeathCoil",
        demonology = "Interface\\Icons\\Spell_Shadow_Metamorphosis",
        destruction = "Interface\\Icons\\Spell_Shadow_RainOfFire",
    },
    DRUID = {
        balance = "Interface\\Icons\\Spell_Nature_StarFall",
        feral = "Interface\\Icons\\Ability_Racial_BearForm",
        restoration = "Interface\\Icons\\Spell_Nature_HealingTouch",
    },
}

function ns.OfficialSpecIcon(spec, clientIcon)
    if type(clientIcon) == "number" and clientIcon > 0 then return clientIcon end
    if type(clientIcon) == "string" and clientIcon ~= "" then return clientIcon end
    local class = ns.Class()
    local row = class and OFFICIAL_SPEC[class]
    if row and spec and row[spec] then return row[spec] end
    return nil
end

local COLUMN_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false, edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local ICON_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false, edgeSize = 2,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

local function Badge(frame)
    if not frame.SetBackdrop then return end
    pcall(frame.SetBackdrop, frame, COLUMN_BACKDROP)
    pcall(frame.SetBackdropColor, frame, 0, 0, 0, 0.92)
    pcall(frame.SetBackdropBorderColor, frame, 0.45, 0.37, 0.2, 1)
end

local nativeNodeStyle

local function HasAtlas(name)
    return C_Texture ~= nil and C_Texture.GetAtlasInfo ~= nil and C_Texture.GetAtlasInfo(name) ~= nil
end

local function NativeNodeStyle()
    if nativeNodeStyle then return nativeNodeStyle end
    local gray
    if HasAtlas("talents-node-square-gray") then gray = "talents-node-square-gray"
    elseif HasAtlas("talents-node-square-locked") then gray = "talents-node-square-locked"
    elseif HasAtlas("talents-node-square-greymax") then gray = "talents-node-square-greymax" end
    nativeNodeStyle = {
        yellow = HasAtlas("talents-node-square-yellow") and "talents-node-square-yellow" or nil,
        green = HasAtlas("talents-node-square-green") and "talents-node-square-green" or nil,
        gray = gray,
        shadow = HasAtlas("talents-node-square-shadow") and "talents-node-square-shadow" or nil,
    }
    return nativeNodeStyle
end

local function PaintTalent(button, state)
    if button.nativeNode then
        local style = NativeNodeStyle()
        if state == "maxed" then
            button.frameTex:SetDesaturated(false)
            button.frameTex:SetVertexColor(1, 1, 1)
            pcall(button.frameTex.SetAtlas, button.frameTex, style.yellow)
            button.icon:SetDesaturated(false)
            button.icon:SetVertexColor(1, 1, 1)
            button.rank:SetTextColor(1, 0.85, 0.1)
        elseif state == "partial" then
            button.frameTex:SetDesaturated(false)
            button.frameTex:SetVertexColor(1, 1, 1)
            pcall(button.frameTex.SetAtlas, button.frameTex, style.green or style.yellow)
            button.icon:SetDesaturated(false)
            button.icon:SetVertexColor(1, 1, 1)
            button.rank:SetTextColor(0.2, 1, 0.2)
        elseif state == "open" then
            button.frameTex:SetDesaturated(false)
            button.frameTex:SetVertexColor(1, 1, 1)
            pcall(button.frameTex.SetAtlas, button.frameTex, style.green or style.yellow)
            button.icon:SetDesaturated(false)
            button.icon:SetVertexColor(1, 1, 1)
            button.rank:SetTextColor(0.3, 1, 0.3)
        else
            if style.gray then
                button.frameTex:SetDesaturated(false)
                button.frameTex:SetVertexColor(1, 1, 1)
                pcall(button.frameTex.SetAtlas, button.frameTex, style.gray)
            else
                pcall(button.frameTex.SetAtlas, button.frameTex, style.yellow)
                button.frameTex:SetDesaturated(true)
                button.frameTex:SetVertexColor(0.55, 0.55, 0.55)
            end
            button.icon:SetDesaturated(true)
            button.icon:SetVertexColor(0.55, 0.55, 0.55)
            button.rank:SetTextColor(0.6, 0.6, 0.6)
        end
        return
    end
    local border = button.SetBackdropBorderColor
    if state == "maxed" then
        if border then button:SetBackdropBorderColor(1, 0.8, 0.1, 1) end
        button.icon:SetDesaturated(false)
        button.icon:SetVertexColor(1, 1, 1)
        button.rank:SetTextColor(1, 1, 1)
    elseif state == "partial" or state == "open" then
        if border then button:SetBackdropBorderColor(0.15, 0.9, 0.15, 1) end
        button.icon:SetDesaturated(false)
        button.icon:SetVertexColor(1, 1, 1)
        button.rank:SetTextColor(0.3, 1, 0.3)
    else
        if border then button:SetBackdropBorderColor(0.22, 0.22, 0.22, 1) end
        button.icon:SetDesaturated(true)
        button.icon:SetVertexColor(0.55, 0.55, 0.55)
        button.rank:SetTextColor(0.6, 0.6, 0.6)
    end
end

local function RankMap(build)
    local map = {}
    if not build or not build.ranks then return nil end
    for name, points in pairs(build.ranks) do
        local norm = ns.Norm(name)
        if norm then map[norm] = points end
    end
    return map
end

local function ReadTooltipLines()
    local n = GameTooltip.NumLines and GameTooltip:NumLines() or 0
    local out = {}
    for i = 1, n do
        local fs = _G["GameTooltipTextLeft" .. i]
        local txt = fs and fs.GetText and PlainText(fs:GetText())
        if txt and txt ~= "" then
            local r, g, b = 1, 0.82, 0
            if fs.GetTextColor then
                local cr, cg, cb = fs:GetTextColor()
                if type(cr) == "number" then r, g, b = cr, cg, cb end
            end
            out[#out + 1] = { text = txt, r = r, g = g, b = b }
        end
    end
    return out
end

local function ShowTalentTooltip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local nativeShown = false
    if self.tab and self.talentIndex and GameTooltip.SetTalent then
        local tipOk = pcall(GameTooltip.SetTalent, GameTooltip, self.tab, self.talentIndex)
        if tipOk and ((not GameTooltip.NumLines) or GameTooltip:NumLines() > 0) then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Plan: " .. tostring(self.rankText or ""), 1, 0.82, 0.2)
            nativeShown = true
        end
    end
    if not nativeShown and self.entryId and GameTooltip.SetTraitEntry then
        local qRank = math.max(1, self.shownRank or 1)
        GameTooltip:SetText(self.talentName or "", 1, 1, 1)
        GameTooltip:AddLine("Rank " .. tostring(self.rankText or ""), 1, 1, 1)
        local tipOk = pcall(GameTooltip.SetTraitEntry, GameTooltip, self.entryId, qRank)
        if tipOk and ((not GameTooltip.NumLines) or GameTooltip:NumLines() > 0) then
            local l1 = _G.GameTooltipTextLeft1
            local t1 = l1 and l1.GetText and PlainText(l1:GetText())
            if t1 ~= self.talentName then
                local lines = ReadTooltipLines()
                if GameTooltip.ClearLines then GameTooltip:ClearLines() end
                GameTooltip:SetText(self.talentName or "", 1, 1, 1)
                GameTooltip:AddLine("Rank " .. tostring(self.rankText or ""), 1, 1, 1)
                if #lines > 0 then
                    GameTooltip:AddLine(" ")
                    for i = 1, #lines do
                        GameTooltip:AddLine(lines[i].text, lines[i].r, lines[i].g, lines[i].b, true)
                    end
                end
            end
            nativeShown = true
        end
    end
    if not nativeShown and self.spellId and GameTooltip.SetSpellByID then
        local tipOk = pcall(GameTooltip.SetSpellByID, GameTooltip, self.spellId)
        if tipOk and ((not GameTooltip.NumLines) or GameTooltip:NumLines() > 0) then
            local l1 = _G.GameTooltipTextLeft1
            local t1 = l1 and l1.GetText and PlainText(l1:GetText())
            if t1 and t1 ~= "Passive" then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Plan: " .. tostring(self.rankText or ""), 1, 0.82, 0.2)
                nativeShown = true
            end
        end
    end
    if not nativeShown then
        GameTooltip:SetText(self.talentName or "", 1, 1, 1)
        GameTooltip:AddLine("Rank " .. tostring(self.rankText or ""), 1, 1, 1)
        local desc = self.talentDesc
        if (not desc or desc == "") and self.spellId and C_Spell and C_Spell.GetSpellDescription then
            local dOk, dText = ns.Call(C_Spell.GetSpellDescription, self.spellId)
            if dOk then desc = PlainText(dText) end
        end
        if desc and desc ~= "" then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(desc, 1, 0.82, 0, true)
        end
    end
    if self.editable then
        GameTooltip:AddLine("Left click adds a point. Right click removes one.", 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

function ns.RenderBuildTrees(parent, build, onClick)
    if not parent then return "Talent window is not ready." end
    parent.cols = parent.cols or {}
    local trees = ns.ReadTalentTrees()
    if not trees or #trees == 0 then
        for i = 1, #parent.cols do parent.cols[i]:Hide() end
        return "Open the talent window once, then open Builds again."
    end
    local guide = RankMap(build)
    local matched = 0
    if guide then
        for t = 1, #trees do
            for i = 1, #trees[t].talents do
                local norm = ns.Norm(trees[t].talents[i].name)
                if norm and guide[norm] then matched = matched + 1 end
            end
        end
    end
    -- An edited plan uses its saved ranks even when every talent is still zero.
    local useGuide = (onClick and guide) or (guide and matched > 0)
    local planned = 0
    if guide then
        for _, rank in pairs(guide) do planned = planned + (tonumber(rank) or 0) end
    end
    local pointLimit = tonumber(build and build.pointLimit)
    local atCap = pointLimit and planned >= pointLimit
    local width = parent:GetWidth()
    if not width or width < 100 then width = 864 end
    local height = parent:GetHeight()
    if not height or height < 100 then height = 420 end
    local gap = 6
    local colW = math.floor((width - gap * math.max(0, #trees - 1)) / math.max(1, #trees))
    local globalMaxTier, globalMaxCol = 1, 4
    for t = 1, #trees do
        local list = trees[t].talents
        for i = 1, #list do
            local tal = list[i]
            if tal.tier > globalMaxTier then globalMaxTier = tal.tier end
            if tal.column > globalMaxCol then globalMaxCol = tal.column end
        end
    end
    local availW = math.max(80, colW - 24)
    local availH = math.max(120, height - 56)
    local cellW = math.floor(availW / math.max(1, globalMaxCol))
    local cellH = math.floor(availH / math.max(1, globalMaxTier))
    local iconSize = math.max(26, math.min(44, math.floor(math.min(cellW, cellH) * 0.72)))
    local stepX = globalMaxCol > 1 and math.min(math.floor(iconSize * 1.54), math.floor((availW - iconSize) / (globalMaxCol - 1))) or iconSize
    local stepY = globalMaxTier > 1 and math.min(math.floor(iconSize * 1.50), math.floor((availH - iconSize) / (globalMaxTier - 1))) or iconSize
    if stepX < iconSize + 4 then stepX = iconSize + 4 end
    if stepY < iconSize + 4 then stepY = iconSize + 4 end
    local gridH = (globalMaxTier - 1) * stepY + iconSize
    local topY = -(44 + math.max(6, math.floor((height - 46 - gridH) / 2)))
    parent.byTalentKey = {}
    if parent.highlightedBtn and parent.highlightedBtn.orderHi then
        parent.highlightedBtn.orderHi:Hide()
    end
    parent.highlightedBtn = nil
    for t = 1, #trees do
        local col = parent.cols[t]
        if not col then
            col = CreateFrame("Frame", nil, parent, "BackdropTemplate")
            if ns.UIInset then
                ns.UIInset(col)
                if col.SetBackdropColor then col:SetBackdropColor(1, 1, 1, 1) end
            elseif col.SetBackdrop then
                pcall(col.SetBackdrop, col, COLUMN_BACKDROP)
                pcall(col.SetBackdropColor, col, 0.03, 0.025, 0.02, 1)
                pcall(col.SetBackdropBorderColor, col, 0.32, 0.25, 0.14, 1)
            end
            col.shade = col:CreateTexture(nil, "BACKGROUND", nil, 2)
            col.shade:SetPoint("TOPLEFT", 1, -1)
            col.shade:SetPoint("BOTTOMRIGHT", -1, 1)
            col.shade:SetColorTexture(0, 0, 0, 0.22)
            col.icon = col:CreateTexture(nil, "OVERLAY", nil, 1)
            col.icon:SetSize(24, 24)
            col.icon:SetPoint("TOPLEFT", 14, -9)
            ns.AttachGoldRing(col.icon, 34, true)
            if col.icon.rhRing then col.icon.rhRing:SetDrawLayer("OVERLAY", 2) end
            col.badge = CreateFrame("Frame", nil, col, "BackdropTemplate")
            col.badge:SetSize(20, 13)
            col.badge:SetPoint("CENTER", col.icon, "BOTTOMRIGHT", 2, -1)
            col.badge:SetFrameLevel(col:GetFrameLevel() + 3)
            Badge(col.badge)
            col.badgeText = col.badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            col.badgeText:SetPoint("CENTER", 0, 0)
            col.header = col:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            col.header:SetPoint("LEFT", col.icon, "RIGHT", 14, 0)
            col.header:SetPoint("RIGHT", col, "RIGHT", -8, 0)
            col.header:SetJustifyH("LEFT")
            col.headRule = col:CreateTexture(nil, "ARTWORK")
            col.headRule:SetHeight(1)
            col.headRule:SetPoint("TOPLEFT", 10, -42)
            col.headRule:SetPoint("TOPRIGHT", -10, -42)
            col.headRule:SetColorTexture(0.78, 0.6, 0.28, 0.75)
            col.buttons = {}
            col.lines = {}
            parent.cols[t] = col
        end
        col:Show()
        col:ClearAllPoints()
        col:SetPoint("TOPLEFT", (t - 1) * (colW + gap), 0)
        col:SetPoint("BOTTOMLEFT", (t - 1) * (colW + gap), 0)
        col:SetWidth(colW)
        local tree = trees[t]
        local specKey = ns.TREES and ns.Class() and ns.TREES[ns.Class()] and ns.TREES[ns.Class()][t]
        local spent = 0
        local maxTier, maxCol = 1, 1
        local shown = {}
        local byCell = {}
        local tierPoints = {}
        for i = 1, #tree.talents do
            local talent = tree.talents[i]
            local rank = talent.rank
            if useGuide then
                local norm = ns.Norm(talent.name)
                rank = (norm and guide[norm]) or 0
            end
            if rank > talent.maxRank then rank = talent.maxRank end
            talent.shown = rank
            spent = spent + rank
            tierPoints[talent.tier] = (tierPoints[talent.tier] or 0) + rank
            if talent.tier > maxTier then maxTier = talent.tier end
            if talent.column > maxCol then maxCol = talent.column end
            byCell[talent.tier .. ":" .. talent.column] = talent
            shown[#shown + 1] = talent
        end
        col.header:SetText(tree.name)
        col.badgeText:SetText(spent)
        local headerIcon = ns.OfficialSpecIcon(specKey, tree.icon)
        if headerIcon and col.icon then
            col.icon:SetTexture(headerIcon)
            col.icon:SetVertexColor(1, 1, 1)
            col.icon:SetAlpha(1)
        end
        local gridW = (maxCol - 1) * stepX + iconSize
        local left = math.floor((colW - gridW) / 2)
        local bySlot = {}
        for i = 1, #col.buttons do col.buttons[i]:Hide() end
        for i = 1, #col.lines do col.lines[i]:Hide() end
        local style = NativeNodeStyle()
        for i = 1, #shown do
            local talent = shown[i]
            local button = col.buttons[i]
            if not button then
                button = CreateFrame("Button", nil, col, "BackdropTemplate")
                if style.yellow then
                    button.nativeNode = true
                    if style.shadow then
                        button.shadow = button:CreateTexture(nil, "BACKGROUND")
                        button.shadow:SetPoint("CENTER", 0, -2)
                        pcall(button.shadow.SetAtlas, button.shadow, style.shadow)
                        button.shadow:SetAlpha(0.65)
                    end
                    button.icon = button:CreateTexture(nil, "ARTWORK")
                    button.icon:SetPoint("TOPLEFT", 2, -2)
                    button.icon:SetPoint("BOTTOMRIGHT", -2, 2)
                    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    button.frameTex = button:CreateTexture(nil, "OVERLAY", nil, 1)
                    button.frameTex:SetPoint("CENTER", 0, 0)
                    button.badge = CreateFrame("Frame", nil, button)
                    button.badge:SetAllPoints(button)
                    button.badge:SetFrameLevel(button:GetFrameLevel() + 2)
                    button.rank = button.badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    button.rank:SetPoint("BOTTOMRIGHT", -3, 2)
                else
                    if button.SetBackdrop then
                        pcall(button.SetBackdrop, button, ICON_BACKDROP)
                        pcall(button.SetBackdropColor, button, 0, 0, 0, 1)
                    end
                    button.icon = button:CreateTexture(nil, "ARTWORK")
                    button.icon:SetPoint("TOPLEFT", 2, -2)
                    button.icon:SetPoint("BOTTOMRIGHT", -2, 2)
                    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    button.badge = CreateFrame("Frame", nil, button, "BackdropTemplate")
                    button.badge:SetSize(14, 12)
                    button.badge:SetPoint("BOTTOMRIGHT", 5, -4)
                    button.badge:SetFrameLevel(button:GetFrameLevel() + 2)
                    Badge(button.badge)
                    button.rank = button.badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    button.rank:SetPoint("CENTER", 0, 0)
                    local rankFont, rankSize = button.rank:GetFont()
                    if rankFont then button.rank:SetFont(rankFont, math.min(rankSize or 10, 10), "OUTLINE") end
                end
                button:SetScript("OnEnter", ShowTalentTooltip)
                button:SetScript("OnLeave", function() GameTooltip:Hide() end)
                col.buttons[i] = button
            end
            button:Show()
            button:SetSize(iconSize, iconSize)
            if button.orderHi then button.orderHi:Hide() end
            if button.nativeNode then
                local fSz = math.floor(iconSize * 1.05)
                button.frameTex:SetSize(fSz, fSz)
                if button.shadow then
                    local sSz = math.floor(iconSize * 1.15)
                    button.shadow:SetSize(sSz, sSz)
                end
                local rankFont = button.rank:GetFont()
                if rankFont then button.rank:SetFont(rankFont, iconSize >= 36 and 13 or 11, "THICKOUTLINE") end
            else
                button.badge:SetSize(iconSize >= 36 and 16 or 14, iconSize >= 36 and 13 or 12)
            end
            local x = left + (talent.column - 1) * stepX
            local y = topY - (talent.tier - 1) * stepY
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", x, y)
            if talent.icon then button.icon:SetTexture(talent.icon) end
            local below = 0
            for tier, points in pairs(tierPoints) do
                if tier < talent.tier then below = below + points end
            end
            local pre = talent.preTier and talent.preColumn and byCell[talent.preTier .. ":" .. talent.preColumn]
            local gated = below >= (talent.tier - 1) * 5 and (not pre or pre.shown >= pre.maxRank)
            local open = gated and not atCap
            local state
            if talent.shown > 0 then
                state = (talent.shown >= talent.maxRank or atCap) and "maxed" or "partial"
            elseif open then
                state = "open"
            else
                state = "locked"
            end
            PaintTalent(button, state)
            button.rank:SetText(talent.shown > 0 and tostring(talent.shown) or "")
            button.badge:SetShown(talent.shown > 0)
            button.talentName = talent.name
            button.rankText = talent.shown .. " / " .. talent.maxRank
            button.tab = talent.tab
            button.talentIndex = talent.index
            button.entryId = talent.entryId
            button.spellId = talent.spellId
            button.talentDesc = talent.desc
            button.talentKey = ns.Norm(talent.name)
            if button.talentKey then parent.byTalentKey[button.talentKey] = button end
            button.talentOpen = open
            button.maxRank = talent.maxRank
            button.shownRank = talent.shown
            button.editable = onClick and true or false
            if onClick then
                button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                button:SetScript("OnClick", function(self, mouseButton)
                    onClick(self, mouseButton)
                    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then
                        ShowTalentTooltip(self)
                    end
                end)
            else
                button:SetScript("OnClick", nil)
            end
            bySlot[talent.tier .. ":" .. talent.column] = button
        end
        local lineCount = 0
        for i = 1, #shown do
            local talent = shown[i]
            local from = talent.preTier and talent.preColumn and bySlot[talent.preTier .. ":" .. talent.preColumn]
            local to = bySlot[talent.tier .. ":" .. talent.column]
            if from and to and col.CreateLine then
                lineCount = lineCount + 1
                local line = col.lines[lineCount]
                if not line then
                    local created, made = pcall(col.CreateLine, col, nil, "ARTWORK")
                    if created and made then
                        made:SetThickness(2)
                        col.lines[lineCount] = made
                        line = made
                    end
                end
                if line then
                    line:Show()
                    line:SetStartPoint("CENTER", from)
                    line:SetEndPoint("CENTER", to)
                    if talent.shown > 0 then line:SetColorTexture(1, 0.78, 0.15, 0.95)
                    else line:SetColorTexture(0.3, 0.3, 0.3, 0.8) end
                end
            end
        end
    end
    for i = #trees + 1, #parent.cols do parent.cols[i]:Hide() end
    if onClick then
        local line = "Left click adds a point. Right click removes one. Gold is taken, green can be taken."
        if pointLimit then line = planned .. " / " .. pointLimit .. " points. " .. line end
        line = line .. " Apply spends the missing points in the order you added them."
        return line
    end
    if useGuide then
        return build.title .. " — colored talents are the published points. Grey talents are not taken."
    end
    if guide and matched == 0 then
        return "Talent names on this client did not match the guide, so the tree shows your current points."
    end
    return "This guide has no full point list, so the tree shows your current talents. The link has the written build."
end

function ns.HighlightBuildTalent(parent, talentKey)
    if not parent then return end
    if parent.highlightedBtn and parent.highlightedBtn.orderHi then
        parent.highlightedBtn.orderHi:Hide()
    end
    parent.highlightedBtn = nil
    if not talentKey or not parent.byTalentKey then return end
    local btn = parent.byTalentKey[talentKey]
    if not btn then return end
    if not btn.orderHi then
        local hi = btn:CreateTexture(nil, "OVERLAY")
        hi:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        if hi.SetBlendMode then hi:SetBlendMode("ADD") end
        hi:SetVertexColor(1, 0.88, 0.25, 0.95)
        hi:SetPoint("CENTER", btn, "CENTER", 0, 0)
        btn.orderHi = hi
    end
    local sz = math.floor((btn:GetWidth() or 36) * 1.72)
    btn.orderHi:SetSize(sz, sz)
    btn.orderHi:Show()
    parent.highlightedBtn = btn
end

function ns.TalentOrderSteps(build)
    if type(build) ~= "table" or type(build.order) ~= "table" or #build.order == 0 then
        return {}
    end
    local byKey = {}
    local trees = ns.ReadTalentTrees()
    if trees then
        for t = 1, #trees do
            local list = trees[t].talents or {}
            for i = 1, #list do
                local tal = list[i]
                local key = tal.name and ns.Norm(tal.name)
                if key then
                    byKey[key] = {
                        name = tal.name,
                        tree = trees[t].name,
                        tier = tal.tier,
                        column = tal.column,
                        icon = tal.icon,
                        maxRank = tal.maxRank,
                    }
                end
            end
        end
    end
    local out = {}
    for i = 1, #build.order do
        local entry = build.order[i]
        if type(entry) == "table" then
            local key = entry.name and ns.Norm(entry.name)
            local info = key and byKey[key] or nil
            out[#out + 1] = {
                step = #out + 1,
                name = (info and info.name) or entry.name or "?",
                key = key,
                points = tonumber(entry.points) or 1,
                tree = (info and info.tree) or entry.tree,
                tier = info and info.tier or nil,
                column = info and info.column or nil,
                icon = info and info.icon or nil,
                maxRank = info and info.maxRank or nil,
            }
        elseif type(entry) == "string" then
            local key = ns.Norm(entry)
            if key then
                local last = out[#out]
                if last and last.key == key then
                    last.points = last.points + 1
                else
                    local info = byKey[key]
                    out[#out + 1] = {
                        step = #out + 1,
                        name = (info and info.name) or entry,
                        key = key,
                        points = 1,
                        tree = info and info.tree or nil,
                        tier = info and info.tier or nil,
                        column = info and info.column or nil,
                        icon = info and info.icon or nil,
                        maxRank = info and info.maxRank or nil,
                    }
                end
            end
        end
    end
    return out
end

function ns.ClientGameVersion()
    if type(GetBuildInfo) ~= "function" then return nil end
    local ok, ver, _, _, toc = ns.Call(GetBuildInfo)
    if not ok then return nil end
    if type(ver) == "string" and ver ~= "" then return ver end
    local num = tonumber(toc)
    if num and num >= 10000 then
        local major = math.floor(num / 10000)
        local minor = math.floor((num % 10000) / 100)
        local patch = num % 100
        return major .. "." .. minor .. "." .. patch
    end
    return nil
end

function ns.CheckBuildCompatibility(build)
    if type(build) ~= "table" then
        return { status = "ok", issues = {} }
    end
    local liveVersion = ns.ClientGameVersion and ns.ClientGameVersion() or nil
    local buildVersion = build.gameVersion
    local issues = {}
    local trees = ns.ReadTalentTrees and ns.ReadTalentTrees() or nil
    if trees and type(build.ranks) == "table" then
        local byKey = {}
        local rankByCell = {}
        local below = {}
        for t = 1, #trees do
            rankByCell[t] = {}
            below[t] = {}
            local list = trees[t].talents or {}
            for i = 1, #list do
                local tal = list[i]
                local key = tal.name and ns.Norm(tal.name)
                if key then
                    byKey[key] = {
                        name = tal.name,
                        maxRank = tonumber(tal.maxRank) or 1,
                        treeIdx = t,
                        tier = tonumber(tal.tier) or 1,
                        column = tonumber(tal.column) or 1,
                        preTier = tal.preTier and tonumber(tal.preTier) or nil,
                        preColumn = tal.preColumn and tonumber(tal.preColumn) or nil,
                    }
                end
            end
        end
        for rawName, rawPts in pairs(build.ranks) do
            local pts = tonumber(rawPts) or 0
            if pts > 0 then
                local info = byKey[ns.Norm(rawName)]
                if not info then
                    issues[#issues + 1] = tostring(rawName) .. " (removed)"
                else
                    rankByCell[info.treeIdx][info.tier .. ":" .. info.column] = { pts = pts, maxRank = info.maxRank }
                    for r = info.tier + 1, 9 do
                        below[info.treeIdx][r] = (below[info.treeIdx][r] or 0) + pts
                    end
                    if pts > info.maxRank then
                        issues[#issues + 1] = info.name .. " (" .. pts .. "/" .. info.maxRank .. ")"
                    end
                end
            end
        end
        for rawName, rawPts in pairs(build.ranks) do
            local pts = tonumber(rawPts) or 0
            local info = pts > 0 and byKey[ns.Norm(rawName)] or nil
            if info then
                local req = (info.tier - 1) * 5
                local has = below[info.treeIdx][info.tier] or 0
                if has < req then
                    issues[#issues + 1] = info.name .. " (tier " .. has .. "/" .. req .. ")"
                elseif info.preTier and info.preColumn then
                    local pre = rankByCell[info.treeIdx][info.preTier .. ":" .. info.preColumn]
                    if not pre or pre.pts < pre.maxRank then
                        issues[#issues + 1] = info.name .. " (prereq)"
                    end
                end
            end
        end
    end
    if #issues > 0 then
        local shown = {}
        for i = 1, math.min(3, #issues) do shown[i] = issues[i] end
        local tail = (#issues > 3) and ", ..." or ""
        return {
            status = "broken",
            reason = "OUTDATED: Talent tree changed (" .. #issues .. " incompatible: " .. table.concat(shown, ", ") .. tail .. "). Build needs update!",
            liveVersion = liveVersion,
            buildVersion = buildVersion,
            issues = issues,
        }
    end
    if liveVersion and buildVersion and liveVersion ~= buildVersion then
        return {
            status = "warn",
            reason = "Version mismatch: built for WoW " .. buildVersion .. " (current: " .. liveVersion .. "). Talents still match.",
            liveVersion = liveVersion,
            buildVersion = buildVersion,
            issues = issues,
        }
    end
    return {
        status = "ok",
        reason = nil,
        liveVersion = liveVersion,
        buildVersion = buildVersion,
        issues = issues,
    }
end

local function Plans()
    if type(ns.char.talentPlans) ~= "table" then ns.char.talentPlans = {} end
    return ns.char.talentPlans
end

function ns.TalentPlans()
    return Plans()
end

function ns.FindTalentPlan(id)
    local plans = Plans()
    for i = 1, #plans do
        if plans[i].id == id then return plans[i], i end
    end
end

-- A recommended build becomes a talent plan. The guide order is one entry per point.
-- Talents this client does not have are left out. The plan is not cut to the
-- points the character can spend right now.
function ns.CopyBuildToTalentPlan(build, reusePlan)
    if type(build) ~= "table" then return nil, "No build selected." end
    local clicks = {}
    if type(build.order) == "table" then
        for i = 1, #build.order do
            local step = build.order[i]
            local key = step and step.name and ns.Norm(step.name)
            local points = step and tonumber(step.points) or 0
            if key and points > 0 then
                for _ = 1, points do clicks[#clicks + 1] = key end
            end
        end
    end
    local ranks = {}
    if #clicks > 0 then
        for i = 1, #clicks do
            local key = clicks[i]
            ranks[key] = (ranks[key] or 0) + 1
        end
    elseif type(build.ranks) == "table" then
        for name, rank in pairs(build.ranks) do
            local key = ns.Norm(name)
            local points = tonumber(rank) or 0
            if key and points > 0 then ranks[key] = points end
        end
    end
    local any = false
    for _, rank in pairs(ranks) do
        if rank > 0 then any = true break end
    end
    if not any then return nil, "This build has no talent points." end
    local known = {}
    local trees = ns.ReadTalentTrees()
    if trees then
        for t = 1, #trees do
            local talents = trees[t].talents or {}
            for i = 1, #talents do
                local key = talents[i].name and ns.Norm(talents[i].name)
                if key then known[key] = talents[i].maxRank or 1 end
            end
        end
    end
    local skipped = 0
    for key, rank in pairs(ranks) do
        local maxRank = known[key]
        if trees and not maxRank then
            skipped = skipped + rank
            ranks[key] = nil
        elseif maxRank and rank > maxRank then
            skipped = skipped + (rank - maxRank)
            ranks[key] = maxRank
        end
    end
    local plan = reusePlan or ns.NewTalentPlan()
    local title = build.title or "Copied build"
    if build.points and build.points ~= "" then title = title .. " " .. build.points end
    plan.name = title
    plan.class = ns.Class()
    plan.ranks = ranks
    local kept = {}
    local used = {}
    for i = 1, #clicks do
        local key = clicks[i]
        local left = ranks[key]
        local seen = used[key] or 0
        if left and seen < left then
            kept[#kept + 1] = key
            used[key] = seen + 1
        end
    end
    plan.order = kept
    local before = ns.TalentPlanPoints(plan)
    if ns.TrimTalentPlan then ns.TrimTalentPlan(plan)
    elseif ns.ClampTalentPlan then ns.ClampTalentPlan(plan) end
    if ns.SyncTalentOrder then ns.SyncTalentOrder(plan) end
    local removed = before - ns.TalentPlanPoints(plan)
    if removed > 0 then skipped = skipped + removed end
    plan.skipped = skipped
    return plan
end

function ns.NewTalentPlan()
    local plans = Plans()
    local stamp = (type(time) == "function" and time()) or #plans
    local plan = {
        id = "plan:" .. tostring(stamp) .. ":" .. tostring(#plans + 1),
        name = "My talents",
        class = ns.Class(),
        ranks = {},
        order = {},
    }
    plans[#plans + 1] = plan
    if ns.EnsureDefaultTalentPlan then ns.EnsureDefaultTalentPlan() end
    return plan
end

function ns.DeleteTalentPlan(id)
    local plans = Plans()
    local _, index = ns.FindTalentPlan(id)
    if index then table.remove(plans, index) end
    if ns.EnsureDefaultTalentPlan then ns.EnsureDefaultTalentPlan() end
end

-- Plans this character can use. A plan with no class belongs to the current one.
local function PlansForClass()
    local class = ns.Class()
    local plans = Plans()
    local visible = {}
    for i = 1, #plans do
        if not plans[i].class or plans[i].class == class then
            visible[#visible + 1] = plans[i]
        end
    end
    return visible
end

-- One plan is always the default. Several stay as the player left them.
-- A saved id that no longer exists is dropped.
function ns.EnsureDefaultTalentPlan()
    if not ns.char then return nil end
    local visible = PlansForClass()
    if #visible == 1 then
        ns.char.defaultTalentPlan = visible[1].id
        return visible[1]
    end
    local id = ns.char.defaultTalentPlan
    if id then
        for i = 1, #visible do
            if visible[i].id == id then return visible[i] end
        end
    end
    ns.char.defaultTalentPlan = nil
    return nil
end

function ns.SetDefaultTalentPlan(id)
    if not ns.char or not id then return nil end
    local plan = ns.FindTalentPlan(id)
    if not plan then return nil end
    ns.char.defaultTalentPlan = plan.id
    return ns.EnsureDefaultTalentPlan()
end

function ns.DefaultTalentPlan()
    return ns.EnsureDefaultTalentPlan()
end

function ns.TalentPlanPoints(plan)
    local total = 0
    if plan and type(plan.ranks) == "table" then
        for _, rank in pairs(plan.ranks) do total = total + (tonumber(rank) or 0) end
    end
    return total
end

ns.MAX_TALENT_POINTS = 51

function ns.TalentPointLimit()
    return ns.MAX_TALENT_POINTS
end

function ns.CaptureTalentPlan(plan)
    if not plan then return false end
    local trees = ns.ReadTalentTrees()
    if not trees then return false end
    plan.ranks = {}
    plan.class = ns.Class()
    for t = 1, #trees do
        local talents = trees[t].talents or {}
        for i = 1, #talents do
            local talent = talents[i]
            local rank = talent.rank or 0
            if rank > 0 and talent.name then
                plan.ranks[ns.Norm(talent.name)] = rank
            end
        end
    end
    plan.order = {}
    if ns.SyncTalentOrder then ns.SyncTalentOrder(plan) end
    return true
end

local function TreePoints(talents)
    local points = 0
    for i = 1, #talents do
        points = points + (talents[i].rank or 0)
    end
    return points
end

local function PrereqMet(talents, talent)
    if not talent.preTier or not talent.preColumn then return true end
    for i = 1, #talents do
        local other = talents[i]
        if other.tier == talent.preTier and other.column == talent.preColumn then
            return (other.rank or 0) >= (other.maxRank or 1)
        end
    end
    return true
end

-- Drops planned points that the tier or the prerequisite no longer allows.
function ns.ClampTalentPlan(plan)
    local trees = ns.ReadTalentTrees()
    if not trees or not plan or type(plan.ranks) ~= "table" then return end
    for t = 1, #trees do
        local talents = trees[t].talents or {}
        local shown = {}
        local byCell = {}
        local tierPoints = {}
        for i = 1, #talents do
            local talent = talents[i]
            local key = talent.name and ns.Norm(talent.name)
            local rank = key and tonumber(plan.ranks[key]) or 0
            local maxRank = talent.maxRank or 1
            if rank > maxRank then rank = maxRank end
            if rank < 0 then rank = 0 end
            shown[talent] = rank
            byCell[talent.tier .. ":" .. talent.column] = talent
            tierPoints[talent.tier] = (tierPoints[talent.tier] or 0) + rank
        end
        local order = {}
        for i = 1, #talents do order[i] = talents[i] end
        table.sort(order, function(a, b)
            if a.tier == b.tier then return (a.column or 0) < (b.column or 0) end
            return (a.tier or 0) < (b.tier or 0)
        end)
        for i = 1, #order do
            local talent = order[i]
            local key = talent.name and ns.Norm(talent.name)
            local rank = shown[talent] or 0
            local below = 0
            for tier, points in pairs(tierPoints) do
                if tier < talent.tier then below = below + points end
            end
            local pre = talent.preTier and talent.preColumn and byCell[talent.preTier .. ":" .. talent.preColumn]
            local preOk = (not pre) or ((shown[pre] or 0) >= (pre.maxRank or 1))
            local open = below >= (talent.tier - 1) * 5 and preOk
            if key then
                if not open or rank < 1 then
                    if rank > 0 then
                        tierPoints[talent.tier] = (tierPoints[talent.tier] or 0) - rank
                    end
                    shown[talent] = 0
                    plan.ranks[key] = nil
                else
                    plan.ranks[key] = rank
                end
            end
        end
    end
end

local function ForgetUnknownTalents(plan)
    local trees = ns.ReadTalentTrees()
    if not trees or not plan or type(plan.ranks) ~= "table" then return end
    local known = {}
    for t = 1, #trees do
        local talents = trees[t].talents or {}
        for i = 1, #talents do
            local key = talents[i].name and ns.Norm(talents[i].name)
            if key then known[key] = true end
        end
    end
    for key in pairs(plan.ranks) do
        if not known[key] then plan.ranks[key] = nil end
    end
end

-- Keeps a plan inside the current point limit by removing the latest points first.
function ns.TrimTalentPlan(plan)
    if ns.ClampTalentPlan then ns.ClampTalentPlan(plan) end
    ForgetUnknownTalents(plan)
    local limit = ns.TalentPointLimit and ns.TalentPointLimit() or nil
    if not limit or not plan or type(plan.ranks) ~= "table" then return 0 end
    if ns.TalentPlanPoints(plan) <= limit then return 0 end
    local trees = ns.ReadTalentTrees()
    local before = ns.TalentPlanPoints(plan)
    if not trees then
        if type(plan.order) == "table" then
            for i = #plan.order, 1, -1 do
                if ns.TalentPlanPoints(plan) <= limit then break end
                local key = plan.order[i]
                local rank = key and tonumber(plan.ranks[key]) or 0
                if rank > 0 then
                    if rank <= 1 then plan.ranks[key] = nil
                    else plan.ranks[key] = rank - 1 end
                end
            end
        end
        if ns.TalentPlanPoints(plan) > limit then
            local keys = {}
            for key, rank in pairs(plan.ranks) do
                if (tonumber(rank) or 0) > 0 then keys[#keys + 1] = key end
            end
            table.sort(keys)
            for i = #keys, 1, -1 do
                local key = keys[i]
                while ns.TalentPlanPoints(plan) > limit and (tonumber(plan.ranks[key]) or 0) > 0 do
                    local rank = tonumber(plan.ranks[key]) or 0
                    if rank <= 1 then plan.ranks[key] = nil
                    else plan.ranks[key] = rank - 1 end
                end
                if ns.TalentPlanPoints(plan) <= limit then break end
            end
        end
        local dropped = before - ns.TalentPlanPoints(plan)
        if dropped < 0 then dropped = 0 end
        if ns.SyncTalentOrder then ns.SyncTalentOrder(plan) end
        return dropped
    end
    local order = {}
    for t = 1, #trees do
        local talents = trees[t].talents or {}
        for i = 1, #talents do
            local talent = talents[i]
            local key = talent.name and ns.Norm(talent.name)
            if key then
                order[#order + 1] = {
                    key = key,
                    tier = talent.tier or 0,
                    column = talent.column or 0,
                    tab = t,
                }
            end
        end
    end
    table.sort(order, function(a, b)
        if a.tier == b.tier then
            if a.tab == b.tab then return a.column > b.column end
            return a.tab > b.tab
        end
        return a.tier > b.tier
    end)
    local guard = 0
    while ns.TalentPlanPoints(plan) > limit and guard < 80 do
        guard = guard + 1
        local cut = false
        for i = 1, #order do
            local key = order[i].key
            local rank = tonumber(plan.ranks[key]) or 0
            if rank > 0 then
                if rank <= 1 then plan.ranks[key] = nil
                else plan.ranks[key] = rank - 1 end
                cut = true
                break
            end
        end
        if not cut then break end
        if ns.ClampTalentPlan then ns.ClampTalentPlan(plan) end
    end
    local dropped = before - ns.TalentPlanPoints(plan)
    if dropped < 0 then dropped = 0 end
    if ns.SyncTalentOrder then ns.SyncTalentOrder(plan) end
    return dropped
end

-- The click order, trimmed so each talent appears as many times as its rank.
-- Points with no recorded click are appended in tier order.
function ns.SyncTalentOrder(plan)
    if not plan or type(plan.ranks) ~= "table" then return end
    if type(plan.order) ~= "table" then plan.order = {} end
    local need = {}
    for key, rank in pairs(plan.ranks) do
        local count = tonumber(rank) or 0
        if type(key) == "string" and count > 0 then need[key] = count end
    end
    local kept = {}
    for i = 1, #plan.order do
        local key = plan.order[i]
        if type(key) == "string" and need[key] and need[key] > 0 then
            kept[#kept + 1] = key
            need[key] = need[key] - 1
        end
    end
    local trees = ns.ReadTalentTrees()
    if trees then
        local extras = {}
        for t = 1, #trees do
            local talents = trees[t].talents or {}
            for i = 1, #talents do extras[#extras + 1] = talents[i] end
        end
        table.sort(extras, function(a, b)
            if (a.tier or 0) == (b.tier or 0) then
                if (a.tab or 0) == (b.tab or 0) then return (a.column or 0) < (b.column or 0) end
                return (a.tab or 0) < (b.tab or 0)
            end
            return (a.tier or 0) < (b.tier or 0)
        end)
        for i = 1, #extras do
            local key = extras[i].name and ns.Norm(extras[i].name)
            local count = key and need[key] or 0
            for _ = 1, count do kept[#kept + 1] = key end
            if key then need[key] = nil end
        end
    end
    for key, count in pairs(need) do
        for _ = 1, count do kept[#kept + 1] = key end
    end
    plan.order = kept
end

local function LiveRanks(trees)
    local map = {}
    for t = 1, #trees do
        local talents = trees[t].talents or {}
        for i = 1, #talents do
            local key = talents[i].name and ns.Norm(talents[i].name)
            local rank = talents[i].rank or 0
            if key and rank > 0 then map[key] = rank end
        end
    end
    return map
end

-- Same talent? Midnight trait trees have nodeId; classic has tab and index.
local function SameTalent(a, b)
    if a.nodeId and b.nodeId then return a.nodeId == b.nodeId end
    return a.tab ~= nil and a.tab == b.tab and a.index == b.index
end

local function TalentsOf(trees, talent)
    for t = 1, #trees do
        local talents = trees[t].talents or {}
        for i = 1, #talents do
            local other = talents[i]
            if SameTalent(other, talent) then return talents end
        end
    end
end

local function FindByKey(trees, key)
    for t = 1, #trees do
        local talents = trees[t].talents or {}
        for i = 1, #talents do
            local talent = talents[i]
            if ns.Norm(talent.name) == key then return talent, trees[t].name end
        end
    end
end

-- True when this live talent can take one more point: rank, tier and prerequisite.
-- Returns true, or false with the reason, so the chat can say what blocked it.
local function LiveCanTake(trees, talent)
    if not talent or not (talent.nodeId or (talent.tab and talent.index)) then
        return false, "the talent is not in the live tree"
    end
    if (talent.rank or 0) >= (talent.maxRank or 1) then
        return false, "it is already at rank " .. tostring(talent.rank) .. " of " .. tostring(talent.maxRank)
    end
    local talents = TalentsOf(trees, talent)
    if not talents then return false, "its tree was not found" end
    local need = ((talent.tier or 1) - 1) * 5
    local spent = TreePoints(talents)
    if spent < need then
        return false, "its tier needs " .. need .. " points in this tree, you have " .. spent
    end
    if not PrereqMet(talents, talent) then return false, "its prerequisite talent is not at max rank" end
    return true
end

-- Classic curve used by these trees: the first point arrives at level 10, then one per level.
local function PointsAtLevel(level)
    level = PlainNumber(level)
    if not level or level < 10 then return 0 end
    return level - 9
end

local function PlayerLevel()
    if type(UnitLevel) ~= "function" then return nil end
    local ok, level = ns.Call(UnitLevel, "player")
    if not ok then return nil end
    return PlainNumber(level)
end

local function SpentInTrees(trees)
    if not trees then return nil end
    local spent = 0
    for t = 1, #trees do
        local talents = trees[t].talents or {}
        for i = 1, #talents do
            spent = spent + (PlainNumber(talents[i].rank) or 0)
        end
    end
    return spent
end

-- Midnight reports the real pool on the trait tree. quantity is still available.
local function CurrencyBudget()
    if not (C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeCurrencyInfo) then
        return nil
    end
    local configId = ActiveConfigId()
    if not configId then return nil end
    local infoOk, info = ns.Call(C_Traits.GetConfigInfo, configId)
    if not infoOk or type(info) ~= "table" or not info.treeIDs then return nil end
    local treeId = info.treeIDs[1]
    if not treeId then return nil end
    local curOk, rows = ns.Call(C_Traits.GetTreeCurrencyInfo, configId, treeId, true)
    if not curOk or type(rows) ~= "table" then return nil end
    local available, spent, cap, seen = 0, 0, 0, false
    for i = 1, #rows do
        local row = rows[i]
        if type(row) == "table" then
            local quantity = PlainNumber(row.quantity)
            local used = PlainNumber(row.spent)
            local maxQuantity = PlainNumber(row.maxQuantity)
            if quantity then
                available = available + quantity
                seen = true
            end
            if used then spent = spent + used end
            if maxQuantity then cap = cap + maxQuantity end
        end
    end
    if not seen then return nil end
    return available, spent, cap
end

local function UnspentPoints()
    if type(GetUnspentTalentPoints) == "function" then
        local pointsOk, points = ns.Call(GetUnspentTalentPoints)
        local count = pointsOk and PlainNumber(points) or nil
        if count then return count end
    end
    if type(UnitCharacterPoints) == "function" then
        local pointsOk, points = ns.Call(UnitCharacterPoints, "player")
        local count = pointsOk and PlainNumber(points) or nil
        if count then return count end
    end
    local available = CurrencyBudget()
    if available then return available end
    local level = PlayerLevel()
    local spent = SpentInTrees(ns.ReadTalentTrees())
    if not level or not spent then return nil end
    local left = PointsAtLevel(level) - spent
    if left < 0 then left = 0 end
    return left
end

-- Where the saved order still has points the character does not.
-- Nil means the character has a point the plan did not take at that step.
local function NextPlanned(order, current)
    local left = {}
    for key, rank in pairs(current) do left[key] = rank end
    local index = 1
    for i = 1, #order do
        local key = order[i]
        if left[key] and left[key] > 0 then
            left[key] = left[key] - 1
            index = i + 1
        else
            break
        end
    end
    for _, rank in pairs(left) do
        if rank > 0 then return nil end
    end
    return index
end

function ns.ExportTalentPlan(plan)
    if not plan then return "" end
    local labels = {}
    local trees = ns.ReadTalentTrees()
    if trees then
        for t = 1, #trees do
            local talents = trees[t].talents or {}
            for i = 1, #talents do
                local norm = ns.Norm(talents[i].name)
                if norm then labels[norm] = talents[i].name end
            end
        end
    end
    local keys = {}
    if type(plan.ranks) == "table" then
        for key, rank in pairs(plan.ranks) do
            if (tonumber(rank) or 0) > 0 then keys[#keys + 1] = key end
        end
    end
    table.sort(keys)
    local lines = {
        "RHT1",
        "class=" .. tostring(plan.class or ""),
        "name=" .. tostring(plan.name or "My talents"),
    }
    for i = 1, #keys do
        local key = keys[i]
        lines[#lines + 1] = "t=" .. (labels[key] or key) .. "=" .. tostring(tonumber(plan.ranks[key]) or 0)
    end
    if ns.SyncTalentOrder then ns.SyncTalentOrder(plan) end
    local sequence = plan.order or {}
    for i = 1, #sequence do
        local key = sequence[i]
        lines[#lines + 1] = "o=" .. (labels[key] or key)
    end
    return table.concat(lines, "\n")
end

function ns.ImportTalentPlan(text)
    if type(text) ~= "string" then return nil, "Paste an export first." end
    text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    local class, name
    local ranks = {}
    local clicked = {}
    local header = false
    for line in text:gmatch("[^\n]+") do
        local trimmed = line:match("^%s*(.-)%s*$")
        if trimmed == "RHT1" then header = true
        elseif trimmed:find("^class=") then class = trimmed:sub(7)
        elseif trimmed:find("^name=") then name = trimmed:sub(6)
        elseif trimmed:find("^t=") then
            local talent, points = trimmed:sub(3):match("^(.-)=(%d+)$")
            local norm = talent and ns.Norm(talent)
            points = tonumber(points)
            if norm and points and points > 0 then ranks[norm] = points end
        elseif trimmed:find("^o=") then
            local norm = ns.Norm(trimmed:sub(3))
            if norm then clicked[#clicked + 1] = norm end
        end
    end
    if not header then return nil, "This text is not a talent export." end
    if not class or not ns.CLASS_NAMES or not ns.CLASS_NAMES[class] then
        return nil, "This talent export is for an unknown class."
    end
    if class ~= ns.Class() then
        return nil, "This talent export is for " .. (ns.CLASS_NAMES[class] or class) .. "."
    end
    local plan = ns.NewTalentPlan()
    plan.class = class
    plan.name = (name and name ~= "" and name) or "Imported"
    if not plan.name:lower():find("imported", 1, true) then plan.name = plan.name .. " imported" end
    if #clicked > 0 then
        ranks = {}
        for i = 1, #clicked do
            local key = clicked[i]
            ranks[key] = (ranks[key] or 0) + 1
        end
        plan.order = clicked
    else
        plan.order = {}
    end
    plan.ranks = ranks
    local dropped = ns.TrimTalentPlan and ns.TrimTalentPlan(plan) or 0
    plan.dropped = dropped
    return plan
end

-- Midnight trait trees: PurchaseRank stages one rank, CommitConfig applies it.
-- Classic: LearnTalent(tab, index). Returns true, or false with a message.
local function LearnPick(pick)
    if pick.nodeId and C_Traits and C_Traits.PurchaseRank then
        local configId = ActiveConfigId()
        if not configId then return false, "no active talent config" end
        local bought, success = ns.Call(C_Traits.PurchaseRank, configId, pick.nodeId)
        if not bought then return false, "PurchaseRank failed" end
        if ns.V(success) ~= true then return false, "the client refused the rank" end
        local committed, done = false, nil
        if C_ClassTalents.CommitConfig then
            committed, done = ns.Call(C_ClassTalents.CommitConfig, configId)
        end
        if not committed or ns.V(done) ~= true then
            if C_Traits.RollbackConfig then ns.Call(C_Traits.RollbackConfig, configId) end
            return false, "the client did not commit the rank"
        end
        return true
    end
    if type(LearnTalent) == "function" and pick.tab and pick.index then
        return ns.Call(LearnTalent, pick.tab, pick.index)
    end
    return false, "this client has no way to spend a point here"
end

local function CanSpendPoints()
    if type(LearnTalent) == "function" then return true end
    return C_Traits ~= nil and C_Traits.PurchaseRank ~= nil
        and C_ClassTalents ~= nil and C_ClassTalents.CommitConfig ~= nil
end

local function RankOfTalent(trees, talent)
    for t = 1, #trees do
        local talents = trees[t].talents or {}
        for i = 1, #talents do
            if SameTalent(talents[i], talent) then return talents[i].rank or 0 end
        end
    end
    return 0
end

-- A reset character gets the whole plan. A character who already follows the
-- saved order gets only the missing points. Anything else is left untouched
-- and the player is asked to reset first. A point is learned only when its
-- tier and prerequisite are met. Never resets talents.
function ns.UnspentTalentPoints()
    return UnspentPoints() or 0
end

-- Next learnable talent step in `plan`, preferring strict saved order and falling
-- back to the earliest eligible planned rank if the character spent extra points earlier.
function ns.NextPlanTalent(plan)
    if not plan or type(plan.ranks) ~= "table" then return nil end
    if plan.class and ns.Class and plan.class ~= ns.Class() then return nil end
    if ns.SyncTalentOrder then ns.SyncTalentOrder(plan) end
    local trees = ns.ReadTalentTrees()
    if not trees then return nil end
    local current = LiveRanks(trees)
    local order = plan.order or {}

    local function TryPick(key)
        local target = tonumber(plan.ranks[key]) or 0
        if target <= 0 then return nil end
        local pick, treeName = FindByKey(trees, key)
        if not pick then return nil end
        local cur = pick.rank or 0
        if cur >= target then return nil end
        local canTake = LiveCanTake(trees, pick)
        if not canTake then return nil end
        return {
            name = pick.name,
            icon = pick.icon,
            key = key,
            nodeId = pick.nodeId,
            tab = pick.tab,
            index = pick.index,
            tree = treeName,
            rank = cur,
            nextRank = cur + 1,
            target = target,
            maxRank = pick.maxRank or target,
            talent = pick,
        }
    end

    local strictIdx = NextPlanned(order, current)
    if strictIdx and order[strictIdx] then
        local exact = TryPick(order[strictIdx])
        if exact then return exact end
    end

    for i = 1, #order do
        local picked = TryPick(order[i])
        if picked then return picked end
    end

    local sorted = {}
    for k in pairs(plan.ranks) do sorted[#sorted + 1] = k end
    table.sort(sorted)
    for i = 1, #sorted do
        local picked = TryPick(sorted[i])
        if picked then return picked end
    end
    return nil
end

function ns.ApplyTalentPlan(plan)
    if not plan or type(plan.ranks) ~= "table" then return end
    if ns.InCombat and ns.InCombat() then
        ns.Print("Leave combat, then apply the talent plan.")
        return
    end
    if plan.class and plan.class ~= ns.Class() then
        ns.Print("This talent plan belongs to another class.")
        return
    end
    if not CanSpendPoints() then
        ns.Print("This client does not let an addon spend talent points.")
        return
    end
    if ns.SyncTalentOrder then ns.SyncTalentOrder(plan) end
    local trees = ns.ReadTalentTrees()
    if not trees then
        ns.Print("Open the talent window once, then apply the plan again.")
        return
    end
    local current = LiveRanks(trees)
    local spent = 0
    for _, rank in pairs(current) do spent = spent + rank end
    local sequence = plan.order or {}
    local index = (spent == 0) and 1 or NextPlanned(sequence, current)
    local learned = 0

    if index then
        for _ = 1, #sequence do
            local key = sequence[index]
            if not key then break end
            trees = ns.ReadTalentTrees()
            if not trees then break end
            local pick = FindByKey(trees, key)
            if not pick then
                ns.Print("Stopped. " .. key .. " is not in these talent trees.")
                break
            end
            local canTake, reason = LiveCanTake(trees, pick)
            if not canTake then
                ns.Print("Stopped at " .. (pick.name or "a talent") .. ": " .. tostring(reason) .. ".")
                break
            end
            local unspent = UnspentPoints() or 0
            if unspent == 0 then
                if learned == 0 then ns.Print("No unspent talent points left.") end
                break
            end
            local before = pick.rank or 0
            local ok, err = LearnPick(pick)
            if not ok then
                ns.Print("Could not learn " .. (pick.name or "a talent") .. ": " .. tostring(err))
                break
            end
            local again = ns.ReadTalentTrees()
            local now = again and RankOfTalent(again, pick) or before
            if now <= before then
                ns.Print("The client refused to spend a talent point. The plan is saved; spend the points in the talent window if this button stays blocked.")
                break
            end
            learned = learned + 1
            index = index + 1
        end
    else
        local cap = math.max(1, #sequence)
        for _ = 1, cap do
            local unspent = UnspentPoints() or 0
            if unspent == 0 then
                if learned == 0 then ns.Print("No unspent talent points left.") end
                break
            end
            local info = ns.NextPlanTalent(plan)
            if not info or not info.talent then break end
            local before = info.talent.rank or 0
            local ok, err = LearnPick(info.talent)
            if not ok then
                ns.Print("Could not learn " .. (info.name or "a talent") .. ": " .. tostring(err))
                break
            end
            local again = ns.ReadTalentTrees()
            local now = again and RankOfTalent(again, info.talent) or before
            if now <= before then
                ns.Print("The client refused to spend a talent point. The plan is saved; spend the points in the talent window if this button stays blocked.")
                break
            end
            learned = learned + 1
        end
    end

    if ns.RefreshSpec then ns.RefreshSpec() end
    if ns.RefreshTalentWindow then ns.RefreshTalentWindow() end
    if learned > 0 then
        ns.Print("Spent " .. learned .. " talent point(s) in the saved order.")
    elseif not index and not ns.NextPlanTalent(plan) then
        ns.Print("No eligible talents left in this plan for your current tree.")
    end
end

-- /rh talents: whether the client will show unspent points and the talents already taken.
local function ValueHidden(value)
    if type(canaccessvalue) ~= "function" then return false end
    local ok, allowed = pcall(canaccessvalue, value)
    if not ok then return true end
    return not allowed
end

local function TalentNumber(value)
    if value == nil then return nil, "nil" end
    local hidden = ValueHidden(value)
    local number = PlainNumber(value)
    if number then return number, hidden and "secret-number" or "number" end
    return nil, hidden and "secret" or "unreadable"
end

local function TalentText(value)
    if value == nil then return nil, "nil" end
    local hidden = ValueHidden(value)
    local text = PlainText(value)
    if text then return text, hidden and "secret-text" or "string" end
    return nil, hidden and "secret" or "unreadable"
end

local function Show(value)
    return PlainText(value) or "nil"
end

function ns.PrintTalentCheck()
    ns.Print("Talent check.")
    if type(GetUnspentTalentPoints) ~= "function" then
        ns.Print("  GetUnspentTalentPoints: missing")
    else
        local ok, points = ns.Call(GetUnspentTalentPoints)
        if not ok then
            ns.Print("  GetUnspentTalentPoints: error " .. Show(points))
        else
            local number, how = TalentNumber(points)
            ns.Print("  GetUnspentTalentPoints: " .. Show(number) .. " (" .. how .. ")")
        end
    end
    if type(UnitCharacterPoints) ~= "function" then
        ns.Print("  UnitCharacterPoints: missing")
    else
        local ok, points, profession = ns.Call(UnitCharacterPoints, "player")
        if not ok then
            ns.Print("  UnitCharacterPoints: error " .. Show(points))
        else
            local number, how = TalentNumber(points)
            local second, secondHow = TalentNumber(profession)
            ns.Print("  UnitCharacterPoints: " .. Show(number) .. " (" .. how .. "), second=" .. Show(second) .. " (" .. secondHow .. ")")
        end
    end
    ns.Print("  Addon unspent=" .. Show(UnspentPoints()) .. ", limit=" .. Show(ns.TalentPointLimit()))

    local chosen = {}
    local readable, hidden, seen = 0, 0, 0
    if type(GetNumTalentTabs) ~= "function" or type(GetTalentInfo) ~= "function" then
        ns.Print("  Classic talent API: missing")
    else
        local ok, count = ns.Call(GetNumTalentTabs)
        local tabs, tabsHow = TalentNumber(count)
        if not ok then
            ns.Print("  Classic tabs: error " .. Show(count))
        else
            ns.Print("  Classic tabs: " .. Show(tabs) .. " (" .. tabsHow .. ")")
        end
        tabs = tabs or 0
        for tab = 1, tabs do
            local tabOk, name, _, pointsSpent = ns.Call(GetTalentTabInfo, tab)
            local tabName = TalentText(name)
            local spent, spentHow = TalentNumber(pointsSpent)
            if not tabOk then
                ns.Print("  Tree " .. tab .. ": error " .. Show(name))
            else
                ns.Print(string.format("  Tree %d %s: pointsSpent=%s (%s)", tab, Show(tabName), Show(spent), spentHow))
            end
            local numOk, num = ns.Call(GetNumTalents, tab)
            local countTalents = numOk and TalentNumber(num) or 0
            for index = 1, countTalents do
                local infoOk, tname, _, tier, column, rank, maxRank = ns.Call(GetTalentInfo, tab, index)
                if infoOk then
                    seen = seen + 1
                    local talentName, nameHow = TalentText(tname)
                    local rankN, rankHow = TalentNumber(rank)
                    local maxN = TalentNumber(maxRank)
                    local tierN = TalentNumber(tier)
                    local colN = TalentNumber(column)
                    if rankN then readable = readable + 1 else hidden = hidden + 1 end
                    if rankN and rankN > 0 then
                        chosen[#chosen + 1] = string.format("%s %s/%s tier=%s col=%s tab=%d index=%d name=%s rank=%s",
                            Show(talentName), Show(rankN), Show(maxN), Show(tierN), Show(colN),
                            tab, index, nameHow, rankHow)
                    end
                end
            end
        end
    end
    ns.Print(string.format("  Classic read: %d talents, %d ranks as numbers, %d ranks hidden", seen, readable, hidden))
    if #chosen == 0 then
        ns.Print("  Selected talents: none.")
    else
        ns.Print("  Selected talents:")
        for i = 1, #chosen do ns.Print("    " .. chosen[i]) end
    end

    local trees = ns.ReadTalentTrees()
    if not trees then
        ns.Print("  Parsed tree: none. Open the talent window once, then run /rhe talents again.")
        return
    end
    local total, withTab, spent = 0, 0, 0
    local parsed = {}
    for t = 1, #trees do
        local talents = trees[t].talents or {}
        local treeSpent = 0
        for i = 1, #talents do
            local talent = talents[i]
            total = total + 1
            if talent.tab and talent.index then withTab = withTab + 1 end
            local rank = talent.rank or 0
            treeSpent = treeSpent + rank
            if rank > 0 then
                parsed[#parsed + 1] = string.format("%s %d/%d tree=%s tab=%s index=%s",
                    Show(talent.name), rank, talent.maxRank or 1, Show(trees[t].name or t),
                    Show(talent.tab), Show(talent.index))
            end
        end
        spent = spent + treeSpent
        ns.Print(string.format("  Parsed %s: %d talents, %d points", Show(trees[t].name or ("Tree " .. t)), #talents, treeSpent))
    end
    ns.Print(string.format("  Parsed total: %d talents, %d with tab/index, %d points spent", total, withTab, spent))
    local level = PlayerLevel()
    local earned = PointsAtLevel(level)
    local levelLeft = earned - spent
    if levelLeft < 0 then levelLeft = 0 end
    ns.Print("  Level: " .. Show(level) .. ". Earned by level: " .. earned .. " (1 point per level from 10). Spent: " .. spent .. ". Unspent by level: " .. levelLeft)
    local currencyLeft, currencySpent, currencyCap = CurrencyBudget()
    if not currencyLeft then
        ns.Print("  Trait currency: missing")
    else
        ns.Print("  Trait currency: available=" .. currencyLeft .. ", spent=" .. currencySpent .. ", max at level=" .. currencyCap)
    end
    ns.Print("  Addon unspent now=" .. Show(UnspentPoints()))
    if #chosen == 0 and #parsed > 0 then
        ns.Print("  Parsed selected talents:")
        for i = 1, #parsed do ns.Print("    " .. parsed[i]) end
    end

    -- Which talent functions this client has. Names are listed, never called.
    local interesting = { "Point", "Rank", "Purchase", "Learn", "Select", "Spent", "Config", "Commit" }
    local libs = { "C_ClassTalents", "C_Traits" }
    for i = 1, #libs do
        local lib = _G[libs[i]]
        if type(lib) ~= "table" then
            ns.Print("  " .. libs[i] .. ": missing")
        else
            local names = {}
            for key, value in pairs(lib) do
                if type(key) == "string" and type(value) == "function" then
                    for j = 1, #interesting do
                        if key:find(interesting[j], 1, true) then
                            names[#names + 1] = key
                            break
                        end
                    end
                end
            end
            table.sort(names)
            ns.Print("  " .. libs[i] .. " (" .. #names .. " matching): " .. table.concat(names, ", "))
        end
    end
end
