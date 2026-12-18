local _, ns = ...

local BLUE = { 0.35, 0.8, 1 }
local GREEN = { 0.3, 1, 0.45 }
local ORANGE = { 1, 0.5, 0.15 }
local VIOLET = { 0.72, 0.45, 1 }
local AUTO_ID = "auto:talents"
ns.AUTO_ROTATION_ID = AUTO_ID
local autoCache = { sig = nil, steps = nil }

local FORM_OF = {
    ["Cat Form"] = "cat",
    ["Dire Bear Form"] = "bear",
    ["Bear Form"] = "bear",
    ["Moonkin Form"] = "moonkin",
}

local function Library()
    if not ns.db then return {} end
    if type(ns.db.library) ~= "table" then ns.db.library = {} end
    return ns.db.library
end

local function ChoiceRow(class)
    if not ns.char then return nil end
    if type(ns.char.choice) ~= "table" then ns.char.choice = {} end
    if class and type(ns.char.choice[class]) ~= "table" then ns.char.choice[class] = {} end
    return class and ns.char.choice[class] or nil
end

function ns.FindLibrary(id)
    local library = Library()
    for i = 1, #library do
        if library[i].id == id then return library[i], i end
    end
end

function ns.BuiltinSpecs(class)
    local list, seen = {}, {}
    local trees = class and ns.TREES and ns.TREES[class] or {}
    local rotations = class and ns.ROTATIONS and ns.ROTATIONS[class] or {}
    for i = 1, #trees do
        local spec = trees[i]
        if rotations[spec] then
            list[#list + 1] = spec
            seen[spec] = true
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
    for spec in pairs(rotations) do
        if not seen[spec] then list[#list + 1] = spec end
    end
    return list
end

local function CurrentGroup()
    return (ns.ActiveSpecGroup and ns.ActiveSpecGroup()) or 1
end

local function ParseSlot(specOrSlot)
    if type(specOrSlot) == "string" and specOrSlot:find(":", 1, true) then
        local g, s = specOrSlot:match("^(%d+):(.+)$")
        if g and s and s ~= "" then
            return specOrSlot, s, tonumber(g)
        end
    end
    local s = (type(specOrSlot) == "string" and specOrSlot ~= "" and specOrSlot)
        or (ns.ActiveSpec and ns.ActiveSpec()) or (ns.Spec and ns.Spec()) or ""
    local g = CurrentGroup()
    if s == "" then return "", "", g end
    return g .. ":" .. s, s, g
end

local function MigrateChoice(row, activeSpec, activeGroup)
    if not row then return end
    local group = tonumber(activeGroup) or CurrentGroup()
    if type(row.bySpec) ~= "table" then
        row.bySpec = {}
        if type(row.rotation) == "string" and row.rotation ~= "" and not row.rotation:find("^builtin:") then
            if activeSpec and activeSpec ~= "" then
                row.bySpec[group .. ":" .. activeSpec] = row.rotation
            end
        end
    end
    if type(row.groupSpec) ~= "table" then
        row.groupSpec = {}
    end
    local legacyKeys = {}
    for k, v in pairs(row.bySpec) do
        if type(k) == "string" and not k:find(":", 1, true) then
            legacyKeys[#legacyKeys + 1] = { key = k, val = v }
        end
    end
    for i = 1, #legacyKeys do
        local entry = legacyKeys[i]
        local targetGroup = (entry.key == activeSpec) and group or 1
        local dest = targetGroup .. ":" .. entry.key
        if row.bySpec[dest] == nil then
            row.bySpec[dest] = entry.val
        end
        row.bySpec[entry.key] = nil
    end
    if activeSpec and activeSpec ~= "" and group then
        row.groupSpec[group] = activeSpec
    end
    row.rotation = nil
end

local function ValidRotationId(class, id)
    if type(id) ~= "string" or id == "" then return false end
    if id == AUTO_ID then
        return class ~= nil and ns.GenerateAutoAPL ~= nil
    end
    if id:find("^builtin:") then
        local key = id:sub(9)
        return class and ns.ROTATIONS and ns.ROTATIONS[class] and ns.ROTATIONS[class][key] ~= nil or false
    end
    local item = ns.FindLibrary(id)
    return item ~= nil and item.class == class and item.kind == "rotation"
end

function ns.AutoAPLSteps(class, specHint)
    local cls = class or (ns.Class and ns.Class())
    if not cls or not ns.GenerateAutoAPL then return {} end
    local specKey = specHint or (ns.ActiveSpec and ns.ActiveSpec()) or (ns.Spec and ns.Spec()) or ""
    local ranks = ns.PlayerTalentRanks and ns.PlayerTalentRanks() or {}
    local p1, p2, p3 = 0, 0, 0
    if ns.TalentPoints then
        p1, p2, p3 = ns.TalentPoints()
        p1, p2, p3 = p1 or 0, p2 or 0, p3 or 0
    end
    local keys = {}
    for k, v in pairs(ranks) do
        if (v or 0) > 0 then keys[#keys + 1] = tostring(k) .. "=" .. tostring(v) end
    end
    table.sort(keys)
    local sig = cls .. "|" .. tostring(specKey) .. "|" .. p1 .. "/" .. p2 .. "/" .. p3 .. "|" .. table.concat(keys, ",")
    if autoCache.sig == sig and type(autoCache.steps) == "table" then
        return autoCache.steps
    end
    local steps = ns.GenerateAutoAPL(cls, ranks, { p1, p2, p3 }, specKey) or {}
    autoCache.sig = sig
    autoCache.steps = steps
    return steps
end

function ns.SelectedId(kind, specOrSlot)
    local class = ns.Class()
    local row = ChoiceRow(class)
    if kind == "situation" then
        local id = row and row.situation
        if not id or id == "" then return "builtin" end
        if not id:find("^builtin") and not ns.FindLibrary(id) then return "builtin" end
        return id
    end
    local slotKey, baseSpec = ParseSlot(specOrSlot)
    local liveSpec = (ns.ActiveSpec and ns.ActiveSpec()) or (ns.Spec and ns.Spec()) or baseSpec
    MigrateChoice(row, liveSpec, CurrentGroup())
    local id = row and row.bySpec and row.bySpec[slotKey]
    if not ValidRotationId(class, id) then
        return "builtin:" .. baseSpec
    end
    return id
end

function ns.SetSelected(kind, id, specOrSlot)
    local class = ns.Class()
    local row = ChoiceRow(class)
    if not row then return end
    if kind == "situation" then
        row.situation = id
        return
    end
    local slotKey, baseSpec, targetGroup = ParseSlot(specOrSlot)
    local liveSpec = (ns.ActiveSpec and ns.ActiveSpec()) or (ns.Spec and ns.Spec()) or baseSpec
    MigrateChoice(row, liveSpec, CurrentGroup())
    if slotKey ~= "" then
        row.bySpec[slotKey] = id
        if targetGroup and baseSpec ~= "" then
            row.groupSpec[targetGroup] = baseSpec
        end
    end
end

function ns.AssignedSpecsFor(rotationId)
    local class = ns.Class()
    local row = ChoiceRow(class)
    if not row then return {} end
    local liveSpec = (ns.ActiveSpec and ns.ActiveSpec()) or (ns.Spec and ns.Spec()) or ""
    local liveGroup = CurrentGroup()
    MigrateChoice(row, liveSpec, liveGroup)
    local seen = {}
    local out = {}
    local function add(slotKey)
        if not seen[slotKey] then
            seen[slotKey] = true
            out[#out + 1] = slotKey
        end
    end
    for slotKey, assignedId in pairs(row.bySpec) do
        if assignedId == rotationId and ValidRotationId(class, assignedId) then
            add(slotKey)
        end
    end
    local groupSpecs = {}
    for g, s in pairs(row.groupSpec) do
        groupSpecs[g] = s
    end
    if liveSpec ~= "" then groupSpecs[liveGroup] = liveSpec end
    for g, s in pairs(groupSpecs) do
        if type(s) == "string" and s ~= "" then
            local sk = tostring(g) .. ":" .. s
            if ns.SelectedId("rotation", sk) == rotationId then
                add(sk)
            end
        end
    end
    table.sort(out, function(a, b)
        local ga, sa = a:match("^(%d+):(.+)$")
        local gb, sb = b:match("^(%d+):(.+)$")
        local na, nb = tonumber(ga) or 99, tonumber(gb) or 99
        if na ~= nb then return na < nb end
        return (sa or a) < (sb or b)
    end)
    return out
end

function ns.ActiveRotationLabel()
    local class = ns.Class()
    local specKey = (ns.ActiveSpec and ns.ActiveSpec()) or (ns.Spec and ns.Spec())
    local id = ns.SelectedId("rotation", specKey)
    if type(id) == "string" then
        if id == AUTO_ID then
            return "Auto Rotation"
        end
        if id:find("^builtin:") then
            local key = id:sub(9)
            return (ns.SPEC_NAMES and ns.SPEC_NAMES[key]) or key
        end
        local item = ns.FindLibrary(id)
        if item and item.class == class and item.name and item.name ~= "" then
            return item.name
        end
    end
    return (ns.SPEC_NAMES and specKey and ns.SPEC_NAMES[specKey]) or specKey or "None"
end

function ns.SelectedLibrary(kind)
    local id = ns.SelectedId(kind)
    if not id or id == AUTO_ID or id:find("^builtin") then return nil end
    local item = ns.FindLibrary(id)
    if item and item.class == ns.Class() and item.kind == kind then return item end
end

function ns.StepsFor(class, spec)
    local specKey = spec or (ns.ActiveSpec and ns.ActiveSpec()) or (ns.Spec and ns.Spec())
    local item = ns.SelectedLibrary("rotation")
    if item and item.class == class and type(item.steps) == "table" then return item.steps end
    local id = ns.SelectedId("rotation", spec)
    if id == AUTO_ID then
        return ns.AutoAPLSteps(class, specKey)
    end
    if type(id) == "string" and id:find("^builtin:") then
        local key = id:sub(9)
        if ns.ROTATIONS[class] and ns.ROTATIONS[class][key] then return ns.ROTATIONS[class][key] end
    end
    return ns.ROTATIONS[class] and ns.ROTATIONS[class][specKey]
end

function ns.CustomSituationActive()
    return ns.SelectedLibrary("situation") ~= nil
end

local function RootHits(kind, step)
    if not kind then return false end
    if step and step.magic then return kind == "magic" end
    return true
end

local function HasRoot(step, ctx)
    if not ns.Rooted then return false end
    if RootHits(ns.Rooted("player"), step) then return true end
    if step and step.friend and ctx and ctx.friend and ctx.friend ~= "player" then
        return RootHits(ns.Rooted(ctx.friend), step)
    end
    return false
end

local function HasDispel(kind, ctx)
    if not ns.DebuffList then return false end
    local units = { "player" }
    if ctx and ctx.friend and ctx.friend ~= "player" then units[#units + 1] = ctx.friend end
    for u = 1, #units do
        local debuffs = ns.DebuffList(units[u])
        for i = 1, #debuffs do
            if debuffs[i].dispel == kind then return true end
        end
    end
    return false
end

local function HeavyNow(ctx, cast)
    local incoming = cast and cast.remaining and cast.remaining > 0.2
        and ((not cast.interruptible) or (cast.total and cast.total >= 2) or cast.remaining >= 1.2)
    local aimed = false
    if incoming and ctx.enemy and UnitExists and UnitIsUnit then
        local other = ctx.enemy .. "target"
        aimed = UnitExists(other) and ns.SameUnit(other, "player")
    end
    local live = incoming and (aimed or ctx.role == "tank")
    local now = GetTime()
    ns.state = ns.state or {}
    if live then ns.state.shieldUntil = now + 0.6 end
    return live or (ns.state.shieldUntil and now < ns.state.shieldUntil)
end

-- One situational test. Used by action blocks (with a spell) and by branch
-- blocks (condition only, no spell).
local function SituationTest(step, ctx, cast)
    local when = step.when or "always"
    local ok
    if when == "interrupt" then
        ok = cast and cast.interruptible
    elseif when == "heavy" then
        ok = HeavyNow(ctx, cast)
    elseif when == "dispel" then
        ok = HasDispel(step.dispel or "magic", ctx)
    elseif when == "root" then
        ok = HasRoot(step, ctx)
    elseif when == "lowhp" then
        ok = (ctx.selfHp or 100) < (tonumber(step.hpBelow) or 40)
    else
        ok = ctx.enemy ~= nil
    end
    if ok and when == "heavy" and step.spell and ns.Aura then
        local aura = ns.Aura("player", step.spell, "HELPFUL")
        if aura and aura.up and (not aura.remain or aura.remain <= 0 or aura.remain > 1.5) then ok = false end
    end
    return ok and true or false
end

-- "now" is a different form or a real root break. "hold" is the form the
-- druid is already in: clicking it cancels the form and that also breaks a root,
-- so it is only used when nothing else is ready.
local function RootRow(ctx, step)
    if not HasRoot(step, ctx) then return nil end
    local spellId, label = ns.ResolveStep(step)
    local ready = ns.Usable(spellId)
    if step.friend and ns.HasResource then ready = ns.HasResource(spellId) end
    if not spellId or ns.OnRealCooldown(spellId) or not ready then return nil end
    local row = {
        spellId = spellId, name = label or step.spell, key = step.spell,
        color = VIOLET, reason = "Root",
    }
    local form = FORM_OF[step.spell]
    if form and ctx.form == form then return "hold", row end
    return "now", row
end

local function WalkSituations(list, ctx, cast, out, state)
    if type(list) ~= "table" then return end
    if not state then state = { root = false } end
    for i = 1, #list do
        local step = list[i]
        if type(step) == "table" and not step.disabled then
            if step.branch then
                local side
                if SituationTest(step, ctx, cast) then side = step.yes else side = step.no end
                WalkSituations(side, ctx, cast, out, state)
            elseif type(step.macro) == "string" and step.macro ~= "" then
                if SituationTest(step, ctx, cast) then
                    local spellId = ns.MacroSpell and ns.MacroSpell(step.macro)
                    if not spellId or not ns.OnRealCooldown(spellId) then
                        local when = step.when or "always"
                        local color, reason = ORANGE, "Macro"
                        if when == "interrupt" then color, reason = BLUE, "Interrupt"
                        elseif when == "dispel" then color, reason = GREEN, "Dispel"
                        elseif when == "root" then color, reason = VIOLET, "Root" end
                        out[#out + 1] = {
                            spellId = spellId, name = step.macro, macro = step.macro, key = step.macro,
                            color = color, reason = reason,
                            secretHide = (when == "interrupt" and cast) and cast.notInterruptibleSecret or nil,
                        }
                    end
                end
            elseif (step.when or "always") == "root" then
                if not state.root then
                    local how, row = RootRow(ctx, step)
                    if how == "now" then
                        out[#out + 1] = row
                        state.root = true
                    elseif how == "hold" and not state.hold then
                        state.hold = row
                    end
                end
            elseif SituationTest(step, ctx, cast) and (step.when ~= "interrupt" or ns.ToggleOn("interrupts")) then
                local when = step.when or "always"
                local spellId, label = ns.ResolveStep(step)
                if spellId and not ns.OnRealCooldown(spellId) and ns.Usable(spellId)
                    and not ns.SpellImmune(step.spell, ctx, when == "interrupt") then
                    local color = ORANGE
                    local reason = "Shield"
                    if when == "interrupt" then color, reason = BLUE, "Interrupt"
                    elseif when == "dispel" then color, reason = GREEN, "Dispel" end
                    out[#out + 1] = {
                        spellId = spellId, name = label or step.spell, key = step.spell,
                        color = color, reason = reason,
                        secretHide = (when == "interrupt" and cast) and cast.notInterruptibleSecret or nil,
                    }
                end
            end
        end
    end
end

function ns.EvaluateCustomSituations(ctx, cast)
    local item = ns.SelectedLibrary("situation")
    local list = {}
    if not item or type(item.steps) ~= "table" then return list end
    local state = { root = false }
    WalkSituations(item.steps, ctx, cast, list, state)
    if not state.root and state.hold then list[#list + 1] = state.hold end
    return list
end

function ns.CollectRoot(ctx, steps, out)
    if type(steps) ~= "table" then return end
    local state = { root = false }
    for i = 1, #steps do
        local step = steps[i]
        if type(step) == "table" and not step.disabled and not step.branch and step.when == "root" and not state.root then
            local how, row = RootRow(ctx, step)
            if how == "now" then
                out[#out + 1] = row
                state.root = true
            elseif how == "hold" and not state.hold then
                state.hold = row
            end
        end
    end
    if not state.root and state.hold then out[#out + 1] = state.hold end
end

function ns.RotationEntries(class, kind)
    local list = {}
    if kind == "rotation" then
        if ns.GenerateAutoAPL then
            list[#list + 1] = {
                id = AUTO_ID,
                builtin = true,
                auto = true,
                kind = "rotation",
                class = class,
                name = "Auto Rotation",
                steps = ns.AutoAPLSteps(class),
            }
        end
        local specs = ns.BuiltinSpecs(class)
        for i = 1, #specs do
            local spec = specs[i]
            local title = (ns.SPEC_NAMES and ns.SPEC_NAMES[spec]) or spec
            list[#list + 1] = {
                id = "builtin:" .. spec,
                builtin = true,
                spec = spec,
                kind = "rotation",
                class = class,
                name = title,
                steps = ns.ROTATIONS[class] and ns.ROTATIONS[class][spec] or {},
            }
        end
    else
        list[#list + 1] = {
            id = "builtin",
            builtin = true,
            kind = "situation",
            class = class,
            name = "Built in",
            steps = ns.BuiltinSituationSteps and ns.BuiltinSituationSteps(class) or {},
        }
    end
    local library = Library()
    for i = 1, #library do
        local item = library[i]
        if item.class == class and item.kind == kind then
            list[#list + 1] = item
        end
    end
    return list
end

local function NewId()
    return "u" .. tostring(time() or 0) .. tostring(math.random(1000, 9999))
end

local function Clone(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, child in pairs(value) do
        if type(child) ~= "function" then copy[key] = Clone(child) end
    end
    return copy
end

function ns.NewRotation(kind)
    local class = ns.Class()
    if not class then return nil end
    local item = {
        id = NewId(),
        class = class,
        kind = kind or "rotation",
        name = kind == "situation" and "Custom situations" or "Custom rotation",
        steps = {},
    }
    local library = Library()
    library[#library + 1] = item
    return item
end

local function DispelKind(types)
    if types.magic then return "magic" end
    if types.disease then return "disease" end
    if types.poison then return "poison" end
    if types.curse then return "curse" end
    return "magic"
end

local function KnowsSpell(spell)
    return not ns.Knows or ns.Knows(spell)
end

local function SituationSeed(class)
    local steps = {}
    local interrupts = ns.INTERRUPTS and ns.INTERRUPTS[class] or {}
    for i = 1, #interrupts do
        steps[#steps + 1] = { spell = interrupts[i], when = "interrupt" }
    end
    local rInt = ns.INTERRUPT_RACIALS or {}
    for i = 1, #rInt do
        if KnowsSpell(rInt[i]) then steps[#steps + 1] = { spell = rInt[i], when = "interrupt" } end
    end
    local defs = ns.DEFENSIVES and ns.DEFENSIVES[class] or {}
    for i = 1, #defs do
        steps[#steps + 1] = { spell = defs[i].spell, when = "heavy" }
    end
    local rDef = ns.DEFENSIVE_RACIALS or {}
    for i = 1, #rDef do
        if KnowsSpell(rDef[i].spell) then steps[#steps + 1] = { spell = rDef[i].spell, when = "heavy" } end
    end
    local dispels = ns.DISPELS and ns.DISPELS[class] or {}
    for i = 1, #dispels do
        steps[#steps + 1] = { spell = dispels[i].spell, when = "dispel", dispel = DispelKind(dispels[i].types or {}) }
    end
    local rDisp = ns.DISPEL_RACIALS or {}
    for i = 1, #rDisp do
        if KnowsSpell(rDisp[i].spell) then
            steps[#steps + 1] = { spell = rDisp[i].spell, when = "dispel", dispel = DispelKind(rDisp[i].types or {}) }
        end
    end
    local roots = ns.ROOTS and ns.ROOTS[class] or {}
    for i = 1, #roots do
        local entry = roots[i]
        steps[#steps + 1] = { spell = entry.spell, when = "root", friend = entry.friend, magic = entry.magic }
    end
    local racials = ns.ROOT_RACIALS or {}
    for i = 1, #racials do
        if KnowsSpell(racials[i].spell) then
            steps[#steps + 1] = { spell = racials[i].spell, when = "root" }
        end
    end
    local rFear = ns.FEAR_RACIALS or {}
    for i = 1, #rFear do
        if KnowsSpell(rFear[i].spell) then
            steps[#steps + 1] = { spell = rFear[i].spell, when = "root" }
        end
    end
    return steps
end

function ns.BuiltinSituationSteps(class)
    return SituationSeed(class)
end

function ns.DuplicateRotation(entry)
    if not entry then return nil end
    local copy = ns.NewRotation(entry.kind)
    if not copy then return nil end
    copy.name = (entry.name or "Rotation") .. " copy"
    if entry.builtin and entry.kind == "situation" then
        copy.steps = SituationSeed(entry.class)
    else
        copy.steps = Clone(entry.steps or {})
    end
    return copy
end

function ns.DeleteRotation(id)
    local item, index = ns.FindLibrary(id)
    if not item or not index then return end
    table.remove(Library(), index)
    if item.kind == "situation" then
        if ns.SelectedId("situation") == id then
            ns.SetSelected("situation", nil)
        end
    else
        local row = ChoiceRow(item.class or ns.Class())
        if row and type(row.bySpec) == "table" then
            for specKey, assignedId in pairs(row.bySpec) do
                if assignedId == id then row.bySpec[specKey] = nil end
            end
        end
    end
end

function ns.StepSummary(step)
    if type(step) ~= "table" then return "" end
    local bits = {}
    if step.mode == "aoe" then bits[#bits + 1] = "AoE" end
    if step.mode == "st" then bits[#bits + 1] = "single target" end
    if step.hpBelow then bits[#bits + 1] = "target < " .. step.hpBelow .. "%" end
    if step.hpAbove then bits[#bits + 1] = "target > " .. step.hpAbove .. "%" end
    if step.minHealth then bits[#bits + 1] = "me < " .. step.minHealth .. "%" end
    if step.minCombo then bits[#bits + 1] = step.minCombo .. " combo" end
    if step.minRage then bits[#bits + 1] = step.minRage .. " rage" end
    if step.missingBuff then bits[#bits + 1] = "buff missing" end
    if step.missingDebuff then bits[#bits + 1] = "until " .. step.missingDebuff end
    if step.needBuff then bits[#bits + 1] = "while " .. step.needBuff .. " is up" end
    if step.afterDebuff then bits[#bits + 1] = "after " .. step.afterDebuff end
    if step.minAuraStacks then
        bits[#bits + 1] = step.minAuraStacks[1] .. " x" .. tostring(step.minAuraStacks[2])
    end
    if step.unlessAura then
        bits[#bits + 1] = "unless " .. step.unlessAura[1] .. " x" .. tostring(step.unlessAura[2])
    end
    if step.creature then
        if type(step.creature) == "table" then
            bits[#bits + 1] = table.concat(step.creature, " or ")
        else
            bits[#bits + 1] = step.creature
        end
    end
    if step.harm then bits[#bits + 1] = "enemy" end
    if step.friend then bits[#bits + 1] = "ally" end
    if step.notForm then bits[#bits + 1] = "not in " .. step.notForm end
    if step.ifReady then bits[#bits + 1] = "when " .. step.ifReady .. " is ready" end
    if step.unlessReady then bits[#bits + 1] = "unless " .. step.unlessReady .. " is ready" end
    if step.missing then bits[#bits + 1] = "before " .. step.missing end
    if step.talent then
        bits[#bits + 1] = "talent: " .. tostring(type(step.talent) == "table" and step.talent[1] or step.talent)
    end
    if step.noTalent then
        bits[#bits + 1] = "no talent: " .. tostring(type(step.noTalent) == "table" and step.noTalent[1] or step.noTalent)
    end
    if step.upTo then bits[#bits + 1] = "up to " .. step.upTo .. " stacks" end
    if step.stacksBelow then bits[#bits + 1] = "below " .. step.stacksBelow .. " stacks, from its turn" end
    if step.notRaid then bits[#bits + 1] = "not in a raid" end
    if step.inGroup then bits[#bits + 1] = "in a group" end
    if step.offGcd then bits[#bits + 1] = "off the GCD, also" end
    if step.defensive == "hit" then bits[#bits + 1] = "when something hits you" end
    if step.defensive == "hurt" then bits[#bits + 1] = "when attacked or hurt" end
    if step.elite then bits[#bits + 1] = "elite" end
    if step.maxRage then bits[#bits + 1] = "rage <= " .. step.maxRage end
    if step.minEnergy then bits[#bits + 1] = "energy >= " .. step.minEnergy end
    if step.maxEnergy then bits[#bits + 1] = "energy <= " .. step.maxEnergy end
    if step.maxMana then bits[#bits + 1] = "mana <= " .. step.maxMana .. "%" end
    if step.minHeat then bits[#bits + 1] = "heat >= " .. step.minHeat end
    if step.minEclipse then bits[#bits + 1] = "eclipse" end
    if step.minEnemies then bits[#bits + 1] = step.minEnemies .. "+ enemies" end
    if step.buffUnit == "friend" then bits[#bits + 1] = "buff on the ally" end
    if step.needBuffRemain then
        bits[#bits + 1] = step.needBuffRemain[1] .. " > " .. tostring(step.needBuffRemain[2]) .. "s"
    end
    if step.auraStacksBelow then
        bits[#bits + 1] = step.auraStacksBelow[1] .. " below " .. tostring(step.auraStacksBelow[2])
    end
    if step.spellCooldownAbove then
        bits[#bits + 1] = step.spellCooldownAbove[1] .. " cooldown > " .. tostring(step.spellCooldownAbove[2]) .. "s"
    end
    if step.anyBuff then bits[#bits + 1] = "while " .. table.concat(step.anyBuff, " or ") end
    if step.pool then bits[#bits + 1] = "pool for " .. table.concat(step.pool, " or ") end
    if step.suppress then bits[#bits + 1] = "not again for " .. step.suppress .. "s" end
    if step.hold then bits[#bits + 1] = "hold " .. step.hold .. "s" end
    if step.debuff then bits[#bits + 1] = "keep debuff" end
    if step.when == "interrupt" then bits[#bits + 1] = "interruptible cast" end
    if step.when == "heavy" then bits[#bits + 1] = "heavy cast" end
    if step.when == "dispel" then bits[#bits + 1] = "dispel " .. (step.dispel or "magic") end
    if step.when == "root" then bits[#bits + 1] = "rooted" end
    if step.when == "lowhp" then bits[#bits + 1] = "my health low" end
    if step.when == "always" then bits[#bits + 1] = "in combat" end
    if step.knows then bits[#bits + 1] = "know " .. step.knows end
    if step.belowLevel then bits[#bits + 1] = "level < " .. step.belowLevel end
    if step.aboveLevel then bits[#bits + 1] = "level >= " .. step.aboveLevel end
    if step.macro then bits[#bits + 1] = "macro" end
    if step.disabled then bits[#bits + 1] = "off" end
    if #bits == 0 then
        if step.branch then return "Always" end
        return "Next matching step"
    end
    return table.concat(bits, " · ")
end

-- Fields a block can carry. Tables are stored as a|b|c so a copied built-in
-- rotation keeps its combat conditions.
local FIELDS = {
    "mode", "hpBelow", "hpAbove", "minHealth", "minCombo", "minRage", "maxRage",
    "minEnergy", "maxEnergy", "maxMana", "minHeat", "minEclipse", "minEnemies",
    "when", "dispel", "magic", "friend", "harm", "missingBuff", "missingDebuff", "needBuff",
    "needBuffRemain", "afterDebuff", "afterDebuffKnows", "minAuraStacks", "auraStacksBelow",
    "unlessAura", "anyBuff", "creature", "notForm", "ifReady", "unlessReady", "missing",
    "stacksBelow", "upTo", "notRaid", "inGroup", "elite", "offGcd", "defensive", "buffUnit", "spellCooldownAbove", "pool",
    "debuff", "refresh", "buffRefresh", "hold", "suppress", "knows", "knowsId", "belowLevel", "aboveLevel", "disabled",
}

local NUMBER_AT = {
    minAuraStacks = { [2] = true },
    unlessAura = { [2] = true },
    needBuffRemain = { [2] = true },
    auraStacksBelow = { [2] = true },
    spellCooldownAbove = { [2] = true },
}

local function ValueText(value)
    if type(value) ~= "table" then return tostring(value) end
    local parts = {}
    for i = 1, #value do parts[#parts + 1] = tostring(value[i]) end
    return table.concat(parts, "|")
end

local function ListValue(key, value)
    local numeric = NUMBER_AT[key]
    local list = {}
    local index = 0
    for piece in tostring(value):gmatch("[^|]+") do
        index = index + 1
        if numeric and numeric[index] then list[index] = tonumber(piece) or piece
        else list[index] = piece end
    end
    if key == "creature" and #list == 1 then return list[1] end
    return list
end

-- Creates a new branch. Its True and False lists start empty.
function ns.NewBranch(kind)
    if kind == "situation" then
        return { branch = true, when = "always", yes = {}, no = {} }
    end
    return { branch = true, hpBelow = 35, yes = {}, no = {} }
end

-- Finds the list that holds a block and its position in that list.
function ns.LocateBlock(list, target)
    if type(list) ~= "table" then return nil end
    for i = 1, #list do
        local node = list[i]
        if node == target then return list, i end
        if type(node) == "table" and node.branch then
            local found, index = ns.LocateBlock(node.yes, target)
            if found then return found, index end
            found, index = ns.LocateBlock(node.no, target)
            if found then return found, index end
        end
    end
    return nil
end

local function FieldText(step)
    local parts = {}
    for i = 1, #FIELDS do
        local key = FIELDS[i]
        local value = step[key]
        if value ~= nil and value ~= false and value ~= "" then
            parts[#parts + 1] = key .. "=" .. ValueText(value)
        end
    end
    return table.concat(parts, ";")
end

function ns.ExportRotation(entry)
    if not entry then return "" end
    local lines = {
        "RH1",
        "class=" .. tostring(entry.class or ""),
        "kind=" .. tostring(entry.kind or "rotation"),
        "name=" .. tostring(entry.name or "Rotation"),
    }
    local function Write(list, indent)
        if type(list) ~= "table" then return end
        for i = 1, #list do
            local node = list[i]
            if type(node) == "table" and node.branch then
                local extra = FieldText(node)
                lines[#lines + 1] = indent .. "if" .. (extra ~= "" and (";" .. extra) or "")
                Write(node.yes, indent .. "  ")
                lines[#lines + 1] = indent .. "else"
                Write(node.no, indent .. "  ")
                lines[#lines + 1] = indent .. "end"
            elseif type(node) == "table" then
                local body
                if type(node.macro) == "string" and node.macro ~= "" then
                    body = indent .. "macro=" .. node.macro
                else
                    body = indent .. "spell=" .. tostring(node.spell or "")
                    if node.spellId then body = body .. ";id=" .. tostring(node.spellId) end
                end
                local extra = FieldText(node)
                if extra ~= "" then body = body .. ";" .. extra end
                lines[#lines + 1] = body
            end
        end
    end
    Write(entry.steps, "")
    return table.concat(lines, "\n")
end

local function ApplyField(step, key, value)
    if key == "id" then step.spellId = tonumber(value) return end
    if key == "hpBelow" or key == "hpAbove" or key == "minHealth" or key == "minCombo" or key == "minRage"
        or key == "maxRage" or key == "minEnergy" or key == "maxEnergy" or key == "maxMana"
        or key == "minHeat" or key == "minEclipse" or key == "minEnemies" or key == "stacksBelow"
        or key == "upTo"
        or key == "refresh" or key == "buffRefresh" or key == "hold" or key == "suppress"
        or key == "belowLevel" or key == "aboveLevel" or key == "knowsId" then
        step[key] = tonumber(value)
        return
    end
    if key == "missingBuff" then step.missingBuff = value == "true" return end
    if key == "disabled" then step.disabled = value == "true" return end
    if key == "magic" or key == "friend" or key == "harm" or key == "notRaid" or key == "inGroup" or key == "elite" or key == "offGcd" then
        step[key] = value == "true"
        return
    end
    if key == "minAuraStacks" or key == "unlessAura" or key == "creature"
        or key == "needBuffRemain" or key == "auraStacksBelow" or key == "spellCooldownAbove"
        or key == "anyBuff" or key == "pool" then
        step[key] = ListValue(key, value)
        return
    end
    if key == "variant" then return end
    if key == "debuff" or key == "knows" or key == "missingDebuff"
        or key == "needBuff" or key == "afterDebuff" or key == "afterDebuffKnows"
        or key == "notForm" or key == "ifReady" or key == "unlessReady" or key == "missing"
        or key == "buffUnit" then
        step[key] = value
        return
    end
    if key == "defensive" then
        if value == "hit" or value == "hurt" then step.defensive = value end
        return
    end
    if key == "macro" then step.macro = value return end
    if key == "mode" or key == "when" or key == "dispel" then step[key] = value end
end

-- Parses the block lines. "if" opens a branch, "else" switches to its False
-- list, "end" closes it. Indentation is only for reading and is ignored.
local function ParseBlocks(lines)
    local root = {}
    local current = root
    local stack = {}
    for i = 1, #lines do
        local line = lines[i]
        if line == "if" or line:find("^if;") then
            local node = { branch = true, yes = {}, no = {} }
            for piece in line:gmatch("[^;]+") do
                local key, value = piece:match("^([^=]+)=(.*)$")
                if key then ApplyField(node, key, value) end
            end
            current[#current + 1] = node
            stack[#stack + 1] = { node = node, outer = current, inElse = false }
            current = node.yes
        elseif line == "else" then
            local top = stack[#stack]
            if not top or top.inElse then return nil, "Unexpected else in line " .. i end
            top.inElse = true
            current = top.node.no
        elseif line == "end" then
            local top = table.remove(stack)
            if not top then return nil, "Unexpected end in line " .. i end
            current = top.outer
        elseif line:find("^spell=") or line:find("^macro=") then
            local step = {}
            for piece in line:gmatch("[^;]+") do
                local key, value = piece:match("^([^=]+)=(.*)$")
                if key == "spell" then step.spell = value
                elseif key then ApplyField(step, key, value) end
            end
            if step.macro and step.macro ~= "" and (not step.spell or step.spell == "") then
                step.spell = step.macro
            end
            if (step.spell and step.spell ~= "") or (step.macro and step.macro ~= "") then
                current[#current + 1] = step
            end
        end
    end
    if #stack > 0 then return nil, "An if block is missing its end." end
    return root
end

function ns.ImportRotation(text)
    if type(text) ~= "string" then return nil, "Paste an export first." end
    text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    local class, kind, name
    local lines = {}
    for line in text:gmatch("[^\n]+") do
        local trimmed = line:match("^%s*(.-)%s*$")
        if trimmed:find("^class=") then class = trimmed:sub(7)
        elseif trimmed:find("^kind=") then kind = trimmed:sub(6)
        elseif trimmed:find("^name=") then name = trimmed:sub(6)
        elseif trimmed ~= "" and trimmed ~= "RH1" then lines[#lines + 1] = trimmed end
    end
    if not class or not ns.CLASS_NAMES or not ns.CLASS_NAMES[class] then
        return nil, "This text is not a Rotation Helper export."
    end
    local steps, err = ParseBlocks(lines)
    if not steps then return nil, err end
    if kind ~= "situation" then kind = "rotation" end
    local item = {
        id = NewId(),
        class = class,
        kind = kind,
        name = (name and name ~= "" and name or "Imported") .. " imported",
        steps = steps,
    }
    local library = Library()
    library[#library + 1] = item
    return item
end

function ns.ActivateMetaPreset(build)
    local class = ns.Class and ns.Class()
    if type(build) ~= "table" or not class then
        return nil, nil, "No preset selected."
    end
    local title = build.title or "Preset"
    local metaId = build.id or (class .. ":" .. (build.spec or "") .. ":" .. title)
    local plan, err
    if ns.CopyBuildToTalentPlan then
        local plans = ns.TalentPlans and ns.TalentPlans() or {}
        local existing
        for i = 1, #plans do
            if plans[i].metaId == metaId and (not plans[i].class or plans[i].class == class) then
                existing = plans[i]
                break
            end
        end
        plan, err = ns.CopyBuildToTalentPlan(build, existing)
        if not plan then return nil, nil, err end
        plan.metaId = metaId
        plan.name = "Meta: " .. title
        if ns.SetDefaultTalentPlan then ns.SetDefaultTalentPlan(plan.id) end
    end
    local steps = ns.PresetSteps and ns.PresetSteps(build, class) or {}
    local library = Library()
    local rot
    for i = 1, #library do
        local item = library[i]
        if item.kind == "rotation" and item.class == class and item.metaId == metaId then
            rot = item
            break
        end
    end
    if not rot then
        rot = ns.NewRotation("rotation")
    end
    if rot then
        rot.metaId = metaId
        rot.name = "Meta: " .. title
        rot.steps = Clone(steps)
        local slot = ns.ActiveSpecSlot and ns.ActiveSpecSlot()
        ns.SetSelected("rotation", rot.id, slot)
    end
    if ns.Tick then ns.Tick(true) end
    return plan, rot
end
