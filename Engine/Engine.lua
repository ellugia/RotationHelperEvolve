local _, ns = ...

local GOLD = { 1, 0.78, 0.18 }
local BLUE = { 0.35, 0.8, 1 }
local GREEN = { 0.3, 1, 0.45 }
local ORANGE = { 1, 0.5, 0.15 }
local VIOLET = { 0.72, 0.45, 1 }

-- Which toggle a spell belongs to. A step can also name one with `toggle`.
local TOGGLE_OF = {
    ["Death Wish"] = "cooldowns", ["Bestial Wrath"] = "cooldowns", ["Rapid Fire"] = "cooldowns",
    ["Divine Favor"] = "cooldowns", ["Combustion"] = "cooldowns", ["Retaliation"] = "cooldowns",
    ["Recklessness"] = "cooldowns", ["Avenging Wrath"] = "cooldowns", ["Icy Veins"] = "cooldowns",
    ["Power Infusion"] = "cooldowns", ["Inner Focus"] = "cooldowns", ["Arcane Power"] = "cooldowns",
    ["Presence of Mind"] = "cooldowns", ["Lightning Mastery"] = "cooldowns", ["Rage of the Farseer"] = "cooldowns",
    ["Adrenaline Rush"] = "cooldowns", ["Cold Blood"] = "cooldowns", ["Blade Flurry"] = "cooldowns",
    ["Nature's Swiftness"] = "cooldowns", ["Berserk"] = "cooldowns", ["Preparation"] = "cooldowns",
    ["Premeditation"] = "cooldowns", ["Mana Tide Totem"] = "cooldowns",
    ["Blood Fury"] = "cooldowns", ["Berserking"] = "cooldowns",
    ["Shield Block"] = "defensives", ["Shield Wall"] = "defensives", ["Last Stand"] = "defensives",
    ["Holy Shield"] = "defensives", ["Divine Shield"] = "defensives", ["Barkskin"] = "defensives",
    ["Frenzied Regeneration"] = "defensives", ["Ice Block"] = "defensives", ["Stoneform"] = "defensives",
}

local SKIP_DEBUFF = {
    ["weakened soul"] = true,
    ["forbearance"] = true,
    ["hypothermia"] = true,
    ["resurrection sickness"] = true,
    ["ghost"] = true,
}

local function AuraOf(key, unit, filter)
    if not key then return nil end
    return ns.Aura(unit, key, filter)
end

-- Self buffs stay up after one cast. Suggest them again 5 seconds before they
-- end. In combat the aura read is hidden, so the time comes from the last
-- successful read or from the cast plus the known duration.
local function MaintainedBuffUp(step, ctx, spellId)
    local tracked = step.missingBuff or step.buffRefresh or ((step.hold or step.refresh) and not step.debuff)
    if not tracked or step.debuff then return false end
    local unit = (step.buffUnit == "friend" and ctx.friend) or "player"
    if not unit then return false end
    local refresh = step.buffRefresh or 5
    local aura, seen = ns.Aura(unit, step.spell, "HELPFUL")
    local secret = seen == 0 and not (aura and aura.up)
    if step.buffUnit == "friend" then
        if aura and aura.up and (aura.remain <= 0 or aura.remain > refresh) then return true end
        if secret and (step.missingBuff or step.hold) then
            local hold = step.hold or 30
            if (ns.RecentKey and ns.RecentKey(step.spell, hold)) or (spellId and ns.Recent(spellId, hold)) then return true end
        end
        return false
    end
    if not secret and aura and aura.up then
        if aura.remain <= 0 or aura.remain > refresh then return true end
        return false
    end
    if not secret then return false end
    local remain = ns.BuffRemain and ns.BuffRemain(step.spell)
    if remain and remain > refresh then return true end
    if remain ~= nil then return false end
    if not (step.missingBuff or step.hold) then return false end
    local hold = step.hold or 30
    local recent = (ns.RecentKey and ns.RecentKey(step.spell, hold)) or (spellId and ns.Recent(spellId, hold))
    if recent then return true end
    return false
end

-- Why the last checked step was refused. Read by /rh power only.
local why
local function No(reason)
    why = reason
    return false
end

-- Defensive spells are shown only when they would do something.
-- "hit": something is hitting you in melee range (Shield Block, Holy Shield, Demoralizing).
-- "hurt": something is attacking you from any range, or you are already hurt (Ice Barrier).
-- ctx.hit and ctx.hitAny are true, false, or nil when the client hides who a monster targets.
function ns.WorthDefending(kind, ctx)
    if not ctx.inCombat then return false, "not in combat" end
    local hp = ctx.selfHp
    if kind == "hurt" then
        if ctx.hitAny == true then return true end
        if hp and hp < (ctx.hitAny == nil and 90 or 75) then return true end
        return false, "nothing is attacking you"
    end
    if ctx.hit == true then return true end
    if ctx.hit == nil and (ctx.role == "tank" or (hp and hp < 90)) then return true end
    return false, "no monster is hitting you"
end

local function TargetOk(step, ctx)
    if step.friend and not ctx.friend then return No("no friendly target") end
    if step.harm and not ctx.enemy then return No("no enemy target") end
    if not step.friend and not step.harm then
        if ctx.role == "healer" then
            if not ctx.friend and not ctx.enemy then return No("no target") end
        elseif not ctx.enemy then
            return No("no enemy target")
        end
    end
    return true
end

local function RaceMatches(stepRace, race)
    if type(stepRace) == "table" then
        for i = 1, #stepRace do
            if stepRace[i] == race then return true end
        end
        return false
    end
    return race == stepRace
end

local function MatchesTalent(req)
    if not ns.HasTalent then return false end
    if type(req) == "table" then
        return ns.HasTalent(req[1], req[2] or 1)
    end
    return ns.HasTalent(req, 1)
end

-- Conditions only: used by both action blocks and branch blocks.
local function CondMatches(step, ctx)
    if step.belowLevel and ctx.level >= step.belowLevel then return No("level " .. ctx.level .. " >= belowLevel " .. step.belowLevel) end
    if step.aboveLevel and ctx.level < step.aboveLevel then return No("level below aboveLevel") end
    if step.race and not RaceMatches(step.race, ctx.race) then return No("race") end
    if step.talent and not MatchesTalent(step.talent) then return No("missing talent " .. tostring(type(step.talent) == "table" and step.talent[1] or step.talent)) end
    if step.noTalent and MatchesTalent(step.noTalent) then return No("has talent " .. tostring(type(step.noTalent) == "table" and step.noTalent[1] or step.noTalent)) end
    if step.mode == "aoe" and not ctx.aoe then return No("mode aoe, single target now") end
    if step.mode == "st" and ctx.aoe then return No("mode st, aoe now (enemies " .. tostring(ctx.enemies) .. ")") end
    if step.minEnemies and ctx.enemies < step.minEnemies then return No("too few enemies") end
    if step.notRaid and ctx.raid then return No("raid") end
    if step.inGroup and ns.InGroup and not ns.InGroup() then return No("not in a group") end
    if step.elite and not ctx.elite then return No("target is not elite") end
    if step.defensive then
        local worth, reason = ns.WorthDefending(step.defensive, ctx)
        if not worth then return No("defensive not worth it: " .. tostring(reason)) end
    end
    if step.creature then
        local match = false
        if type(step.creature) == "table" then
            for i = 1, #step.creature do
                if step.creature[i] == ctx.creature then
                    match = true
                    break
                end
            end
        else
            match = ctx.creature == step.creature
        end
        if not match then return No("creature type") end
    end
    if step.form and ctx.form ~= step.form then return No("form " .. tostring(ctx.form) .. " ~= " .. tostring(step.form)) end
    if step.notForm and ctx.form == step.notForm then return No("already in form " .. tostring(step.notForm)) end
    if step.missing and ns.Knows(step.missing) then return No("knows " .. tostring(step.missing)) end
    local hp = ctx.hp
    if step.friend and ctx.friend then hp = ns.HealthPct(ctx.friend)
    elseif ctx.enemy then hp = ns.HealthPct(ctx.enemy) end
    -- Unreadable health is not full health. An execute stays hidden. A "target
    -- will live" check does not, so the opener still runs. The exception is a
    -- spell the client only allows below 20%: its own usable answer opens the step.
    local gateOpen = step.hpBelow and not hp and not step.friend and step.hpBelow >= 20
        and ns.HealthGateOpen and ns.HealthGateOpen(step.spell)
    if step.hpBelow and not gateOpen and (not hp or hp > step.hpBelow) then return No("target health unreadable or above " .. step.hpBelow) end
    if step.hpAbove and hp and hp < step.hpAbove then return No("target health " .. math.floor(hp) .. " < " .. step.hpAbove) end
    -- nil means the client hid the number, usually in combat. That is not zero,
    -- so a rage or energy gate must not wipe the whole rotation.
    if step.minRage and ctx.rage ~= nil and ctx.rage < step.minRage then return No("rage " .. math.floor(ctx.rage) .. " < " .. step.minRage) end
    if step.maxRage and ctx.rage ~= nil and ctx.rage > step.maxRage then return No("rage " .. math.floor(ctx.rage) .. " > " .. step.maxRage) end
    if step.minEnergy and ctx.energy ~= nil and ctx.energy < step.minEnergy then return No("energy too low") end
    if step.maxEnergy and ctx.energy ~= nil and ctx.energy > step.maxEnergy then return No("energy too high") end
    if step.minMana and ctx.mana ~= nil and ctx.mana < step.minMana then return No("mana too low") end
    if step.maxMana and ctx.mana ~= nil and ctx.mana > step.maxMana then return No("mana too high") end
    if step.minHealth and (not ctx.selfHp or ctx.selfHp < step.minHealth) then return No("own health too low") end
    if step.minCombo and ctx.combo ~= nil and ctx.combo < step.minCombo then return No("combo points too low") end
    if step.minHeat and ctx.heat < step.minHeat then return No("heat too low") end
    if step.minEclipse and ctx.eclipse < step.minEclipse then return No("eclipse too low") end

    if step.minAuraStacks then
        local aura = AuraOf(step.minAuraStacks[1], "player", "HELPFUL")
        if not aura or not aura.up then
            aura = AuraOf(step.minAuraStacks[1], ctx.enemy, "HARMFUL")
        end
        local okStacks = aura and aura.up and aura.stacks >= step.minAuraStacks[2]
        if not okStacks and step.minAuraStacks[1] == "Maelstrom Weapon" and step.minAuraStacks[2] <= 5 and ns.SpellOverlayed then
            if ns.SpellOverlayed("Lightning Bolt") == true or ns.SpellOverlayed("Chain Lightning") == true then
                okStacks = true
            end
        end
        if not okStacks then return No("aura stacks " .. step.minAuraStacks[1]) end
    end
    if step.auraStacksBelow then
        local name = step.auraStacksBelow[1]
        local aura = AuraOf(name, "player", "HELPFUL")
        local stacks = (aura and aura.up) and aura.stacks or 0
        if ns.BuffStacks then
            local remembered = ns.BuffStacks(name)
            if remembered > stacks then stacks = remembered end
        end
        if stacks >= step.auraStacksBelow[2] then return No("aura stacks full " .. name) end
    end
    if step.needBuff then
        local aura, seen = ns.Aura("player", step.needBuff, "HELPFUL")
        local up = aura and aura.up
        -- Our own seal is known from the cast. A hidden aura list is not "down".
        if not up and (not seen or seen == 0) then
            local remain = ns.BuffRemain and ns.BuffRemain(step.needBuff)
            if remain and remain > 0 then up = true end
        end
        -- Missile Barrage is a proc with no spell id. The glow on Arcane
        -- Missiles is what combat can still read, including mid-channel.
        if not up and step.needBuff == "Missile Barrage" and ns.MissileBarrageUp and ns.MissileBarrageUp() then
            up = true
        end
        if not up and (not seen or seen == 0) and ns.SpellOverlayed then
            if step.needBuff == "Shadow Trance" and ns.SpellOverlayed("Shadow Bolt") == true then
                up = true
            elseif step.needBuff == "Decimation" and ns.SpellOverlayed("Soul Fire") == true then
                up = true
            elseif step.needBuff == "Fingers of Frost" and ns.SpellOverlayed("Ice Lance") == true then
                up = true
            end
        end
        if not up and step.needBuff == "Stormstrike" and ctx.enemy then
            local ssAura, ssSeen = ns.Aura(ctx.enemy, "Stormstrike", "HARMFUL")
            if ssAura and ssAura.up then
                up = true
            elseif (not ssSeen or ssSeen == 0) and ns.DebuffRemain then
                local remain = ns.DebuffRemain("Stormstrike", ctx.enemy)
                if remain and remain > 0 then up = true end
            end
        end
        if not up then return No("needs buff " .. tostring(step.needBuff)) end
    end
    if step.needBuffRemain then
        local key = step.needBuffRemain[1]
        local aura, seen = ns.Aura("player", key, "HELPFUL")
        local remain = (aura and aura.up) and aura.remain or 0
        if (not aura or not aura.up) and (not seen or seen == 0) then
            local remembered = ns.BuffRemain and ns.BuffRemain(key)
            if remembered then remain = remembered end
        end
        if remain < step.needBuffRemain[2] then return No("buff time " .. key) end
    end
    if step.anyBuff then
        local found = false
        for i = 1, #step.anyBuff do
            local aura = AuraOf(step.anyBuff[i], ctx.friend or ctx.unit, "HELPFUL")
            if aura and aura.up then
                found = true
                break
            end
        end
        if not found then return No("none of the needed buffs") end
    end
    if step.unlessAura then
        local aura = AuraOf(step.unlessAura[1], "player", "HELPFUL")
        local seal = AuraOf(step.unlessAura[3], "player", "HELPFUL")
        if aura and aura.up and aura.stacks >= step.unlessAura[2] and seal and seal.up then
            return No("unless aura " .. step.unlessAura[1])
        end
    end
    -- Stay on the opener seal until its judgement has landed. The remembered
    -- cast counts, because the target debuff is hidden in combat.
    if step.afterDebuff and ns.Knows and ns.Knows(step.afterDebuffKnows or "") then
        local dying = ctx.hp and ctx.hp <= 20
        if not dying then
            local aura = ns.Aura(ctx.enemy or "target", step.afterDebuff, "HARMFUL")
            local remain = ns.DebuffRemain and ns.DebuffRemain(step.afterDebuff, ctx.enemy)
            local up = (aura and aura.up) or (remain and remain > 0)
            if not up then return No("waiting for " .. step.afterDebuff) end
        end
    end
    if step.ifReady and not ns.Ready(step.ifReady) then return No(tostring(step.ifReady) .. " not ready") end
    if step.unlessReady and ns.Ready(step.unlessReady) then return No(tostring(step.unlessReady) .. " is ready") end
    if step.spellCooldownAbove then
        local other = ns.Resolve(step.spellCooldownAbove[1])
        if not other or ns.CooldownLeft(other) <= step.spellCooldownAbove[2] then return No("cooldown of " .. step.spellCooldownAbove[1]) end
    end

    if step.knows and not ns.KnowsStep(step) then return No("does not know " .. tostring(step.knows)) end
    return true
end

-- Live aura when the client shows it. In combat the scan is empty, so the
-- stacks remembered from casts fill in. Same number for the step check and
-- for a glow that stays up until the stack cap.
local function DebuffView(auraKey, unit)
    unit = unit or "target"
    local aura, seen = ns.Aura(unit, auraKey, "HARMFUL|HELPFUL")
    if aura == nil then aura, seen = { up = false, remain = 0, stacks = 0 }, 0 end
    local stacks = (aura and aura.up) and aura.stacks or 0
    -- A visible aura often reports one stack when the real count is hidden.
    -- The casts we remember are then the higher number, so "up to N" can finish.
    if ns.DebuffStacks then
        local remembered = ns.DebuffStacks(auraKey, unit)
        if remembered and remembered > stacks then stacks = remembered end
    end
    return aura, seen, stacks
end

-- Live stacks when the client shows them. In combat the scan is empty, so a
-- debuff uses the casts we remember and a self-buff uses its own cast count.
local function StackCount(key, step, ctx)
    if not key then return 0 end
    local unit = (step.friend and ctx.friend) or ctx.enemy or "target"
    local _, _, stacks = DebuffView(key, unit)
    local aura = AuraOf(key, "player", "HELPFUL")
    if aura and aura.up and aura.stacks > stacks then stacks = aura.stacks end
    if ns.BuffStacks then
        local remembered = ns.BuffStacks(key)
        if remembered > stacks then stacks = remembered end
    end
    return stacks
end

local function StepMatches(step, ctx, opts)
    why = nil
    local queue = opts and opts.queue
    local relaxTarget = opts and opts.relaxTarget
    if step.disabled then return No("disabled") end
    local gate = step.toggle or (step.spell and TOGGLE_OF[step.spell])
    if gate and not ns.ToggleOn(gate) then return No(gate .. " toggle is off") end
    if step.spell and (type(step.macro) ~= "string" or step.macro == "") then
        if ns.SpellLearned and not ns.SpellLearned(step.spell, step.spellId) then return No("not learned or level too low") end
    end
    if not relaxTarget and not TargetOk(step, ctx) then return false end
    if not CondMatches(step, ctx) then return false end
    -- A monster that ignores this spell: do not suggest it. Allies and macros are left alone.
    if step.spell and not step.friend and (type(step.macro) ~= "string" or step.macro == "")
        and ns.SpellImmune(step.spell, ctx) then
        return No("target is immune: " .. tostring(ctx.mobName))
    end

    -- A user macro is highlighted on its own button. When the macro casts one
    -- spell, that spell still has to be ready. A script macro has no spell,
    -- so the button is highlighted whenever the step's conditions match.
    if type(step.macro) == "string" and step.macro ~= "" then
        local spellId = ns.MacroSpell and ns.MacroSpell(step.macro)
        if queue then
            local cdLeft, cdDur, onCd = 0, 0, false
            if spellId and ns.SpellCooldown then cdLeft, cdDur, onCd = ns.SpellCooldown(spellId) end
            return true, spellId, step.macro, cdLeft, cdDur, onCd, true
        end
        -- A macro is ready when its one spell is not on a real cooldown.
        -- IsUsableSpell rejects many user macros (mouseover, conditionals),
        -- so the macro button is still highlighted.
        if spellId and ns.OnRealCooldown(spellId) then return No("macro spell on cooldown") end
        return true, spellId, step.macro, 0, 0, false, true, false
    end

    local spellId, label
    if ns.ResolveStep then
        spellId, label = ns.ResolveStep(step)
    else
        spellId, label = ns.Resolve(step.spell)
    end
    if not spellId then return No("spell not found in the spellbook") end
    if MaintainedBuffUp(step, ctx, spellId) then return No("buff is still up") end
    if step.suppress and ns.Recent(spellId, step.suppress) then return No("cast a moment ago (suppress)") end
    local cdLeft, cdDur, onCd = 0, 0, false
    local usable, lowPower = true, false
    if queue then
        if ns.SpellCooldown then cdLeft, cdDur, onCd = ns.SpellCooldown(spellId, step.spell) end
        if ns.SpellUsability then
            local okUse, missingPower, blocked = ns.SpellUsability(spellId)
            if blocked then return No("not usable (proc or form not met)") end
            usable = okUse
            lowPower = missingPower and true or false
        else
            usable = ns.Usable(spellId)
        end
    elseif opts and opts.allowLowPower then
        if ns.OnRealCooldown(spellId) then return No("on cooldown") end
        if ns.SpellUsability then
            local okUse, missingPower, blocked = ns.SpellUsability(spellId)
            if blocked then return No("not usable (proc or form not met)") end
            usable = okUse
            lowPower = missingPower and true or false
        else
            usable = ns.Usable(spellId)
        end
    else
        if ns.OnRealCooldown(spellId) then return No("on cooldown") end
        if not ns.Usable(spellId) then return No("not usable (resource, form or client refusal)") end
    end

    local unit = step.friend and ctx.friend or ctx.enemy
    if step.upTo then
        local key = step.debuff or (ns.SPELL_APPLIES and ns.SPELL_APPLIES[step.spell]) or step.spell
        local stacks = StackCount(key, step, ctx)
        if stacks >= step.upTo then return No(tostring(key) .. " stacks " .. stacks .. " of " .. step.upTo) end
    end
    if step.debuff or step.missingDebuff or step.stacksBelow then
        local auraKey = step.debuff or step.missingDebuff or step.spell
        local aura, seen, stacks = DebuffView(auraKey, unit or ctx.enemy or "target")
        -- A missing scan is not a refusal. The remembered cast decides, for a
        -- debuff we keep up and for one that must be absent.
        if step.missingDebuff then
            local remain = ns.DebuffRemain and ns.DebuffRemain(auraKey, unit)
            if (aura and aura.up) or (remain and remain > 0) then
                return No(tostring(auraKey) .. " already on the target")
            end
        end
        -- stacksBelow cares about the count, not the remaining time. A partial
        -- Sunder, Scorch or Lacerate is still this step's job.
        -- A listed aura with no readable clock is still up. The cast timer
        -- opens the refresh window when the client hides that clock.
        if (step.debuff or step.refresh) and not step.stacksBelow then
            local limit = step.refresh or 0
            if aura and aura.up then
                local remain = aura.remain or 0
                if remain <= 0 then
                    local remembered = ns.DebuffRemain and ns.DebuffRemain(auraKey, unit)
                    if remembered and remembered > 0 then remain = remembered end
                end
                if remain <= 0 or remain > limit then
                    return No(tostring(auraKey) .. " still up")
                end
            end
        end
        -- Combat cannot see the aura. A cast is assumed to have landed, and
        -- the timer (and stacks, for Sunder, Lacerate and Scorch) decide when
        -- the step is due again. This is the same for every class.
        if step.debuff and not step.stacksBelow and not (aura and aura.up) then
            local hidden = (not seen or seen == 0) or (ns.AurasHidden and ns.AurasHidden())
            if hidden then
                local remain = ns.DebuffRemain and ns.DebuffRemain(auraKey, unit)
                local limit = step.refresh or 0
                if remain and remain > limit then return No(tostring(auraKey) .. " assumed up, " .. math.floor(remain) .. "s left") end
            end
        end
        if step.stacksBelow then
            if stacks >= step.stacksBelow then return No(tostring(auraKey) .. " stacks " .. stacks .. " of " .. step.stacksBelow) end
        end
    end

    if step.pool and ctx.energy ~= nil and ctx.energy < 55 then
        for i = 1, #step.pool do
            local key = step.pool[i]
            local aura, seen = ns.Aura(ctx.enemy, key, "HARMFUL")
            local remain = (aura and aura.up) and aura.remain or 0
            if (not aura or not aura.up or remain <= 0) and ((not seen or seen == 0) or (ns.AurasHidden and ns.AurasHidden())) then
                if ns.DebuffRemain then remain = ns.DebuffRemain(key, ctx.enemy) or 0 end
            end
            if remain > 0 and remain < 3 then
                return No("pooling energy for " .. tostring(key))
            end
        end
    end
    return true, spellId, label, cdLeft, cdDur, onCd, usable, lowPower
end

-- /rh power: the step result plus the reason it was refused.
function ns.ExplainStep(step, ctx)
    why = nil
    local ok = StepMatches(step, ctx)
    return ok, why
end

function ns.Ready(key)
    if type(key) == "string" and ns.SpellLearned and not ns.SpellLearned(key) then return false end
    local spellId = ns.Resolve(key)
    if not spellId then return false end
    if ns.OnRealCooldown(spellId) then return false end
    return ns.Usable(spellId)
end

function ns.Context()
    local class = ns.Class()
    local spec = ns.Spec()
    local rotation = ns.ActiveRotation()
    local aoeMode = ns.char and ns.char.aoe or "auto"
    local enemies = ns.EnemyCount()
    local need = math.floor(tonumber(ns.Setting("aoeAt")) or 3)
    if need < 2 then need = 2 elseif need > 6 then need = 6 end
    local aoe = aoeMode == "on" or (aoeMode == "auto" and enemies >= need)
    local enemy = ns.EnemyUnit()
    local friend = ns.FriendUnit()
    local unit = enemy or friend
    local mobName, mob
    if enemy then mobName, mob = ns.ContextMob() end
    return {
        mobName = mobName,
        mob = mob,
        inCombat = ns.InCombat(),
        hit = ns.state.hitNear,
        hitAny = ns.state.hitAny,
        class = class,
        race = ns.Race and ns.Race() or nil,
        spec = spec,
        rotation = rotation,
        aoe = aoe,
        enemies = enemies,
        enemy = enemy,
        friend = friend,
        unit = unit,
        role = ns.Role(),
        form = ns.Form(),
        elite = enemy and ns.IsElite(enemy) or false,
        creature = enemy and ns.CreatureKind(enemy) or nil,
        raid = ns.InRaid(),
        hp = unit and ns.HealthPct(unit) or nil,
        selfHp = ns.HealthPct("player"),
        rage = ns.Power("RAGE"),
        energy = ns.Power("ENERGY"),
        mana = ns.PowerPct("MANA"),
        combo = ns.Combo(),
        heat = ns.Heat(),
        eclipse = ns.Eclipse(),
        level = ns.Level(),
    }
end

local function ReadySpell(key, friendly)
    local spellId, label = ns.Resolve(key)
    if not spellId then return nil end
    local ready = ns.Usable(spellId)
    if friendly and ns.HasResource then ready = ns.HasResource(spellId) end
    if ns.OnRealCooldown(spellId) or not ready then return nil end
    return spellId, label or key
end

local function ShieldAlreadyUp(key)
    local aura = ns.Aura("player", key, "HELPFUL")
    return aura and aura.up and (aura.remain <= 0 or aura.remain > 1.5)
end

local function AimedAtPlayer(unit)
    if not unit then return false end
    local other = unit .. "target"
    return UnitExists(other) and ns.SameUnit(other, "player")
end

local function AddSituation(list, spellId, name, key, color, reason, secretHide)
    for i = 1, #list do
        if list[i].spellId == spellId then return end
    end
    list[#list + 1] = {
        spellId = spellId,
        name = name,
        key = key,
        color = color,
        reason = reason,
        secretHide = secretHide,
    }
end

function ns.Situations(ctx)
    local list = {}
    if not ctx or not ctx.class or ctx.buffMode then return list end
    local cast
    if ctx.enemy then cast = ns.UnitCast(ctx.enemy) end
    if cast and cast.remaining and cast.remaining < 0.15 then cast = nil end
    if ns.CustomSituationActive and ns.CustomSituationActive() and ns.EvaluateCustomSituations then
        return ns.EvaluateCustomSituations(ctx, cast)
    end

    -- The timing setting says how early an interrupt may be shown. A cast whose time is hidden is still shown.
    local timely = cast and (not cast.remaining or cast.remaining <= (tonumber(ns.Setting("interruptTiming")) or 3))
    if timely and cast.interruptible and ns.ToggleOn("interrupts") then
        local picked
        local keys = ns.INTERRUPTS[ctx.class]
        if keys then
            for i = 1, #keys do
                local spellId, label = ReadySpell(keys[i])
                -- A monster that ignores this interrupt or stun: try the next one.
                if spellId and not ns.SpellImmune(keys[i], ctx, true) then
                    AddSituation(list, spellId, label, keys[i], BLUE, "Interrupt", cast.notInterruptibleSecret)
                    picked = true
                    break
                end
            end
        end
        if not picked and ns.INTERRUPT_RACIALS then
            for i = 1, #ns.INTERRUPT_RACIALS do
                local rKey = ns.INTERRUPT_RACIALS[i]
                local spellId, label = ReadySpell(rKey)
                if spellId and not ns.SpellImmune(rKey, ctx, true) then
                    AddSituation(list, spellId, label, rKey, BLUE, "Interrupt", cast.notInterruptibleSecret)
                    break
                end
            end
        end
    end

    local incoming = cast and cast.remaining and cast.remaining > 0.2
        and ((not cast.interruptible) or (cast.total and cast.total >= 2) or cast.remaining >= 1.2)
    local aimed = incoming and (AimedAtPlayer(ctx.enemy) or ctx.role == "tank")
    local now = GetTime()
    if aimed then
        ns.state.shieldUntil = now + 0.6
    end
    local shieldNow = aimed or (ns.state.shieldUntil and now < ns.state.shieldUntil)
    local emergency = shieldNow and ((ctx.selfHp or 100) < 35 or (incoming and not cast.interruptible))
    local function TryDefensiveList(defs)
        if not defs then return false end
        for pass = 1, 2 do
            for i = 1, #defs do
                local entry = defs[i]
                local allow = (pass == 1 and not entry.emergency) or (pass == 2 and entry.emergency and emergency)
                -- Healing and absorbs only when hurt. Blows only when something is hitting you.
                if allow and entry.below and ctx.selfHp and ctx.selfHp >= entry.below then allow = false end
                if allow and entry.melee and not ns.WorthDefending("hit", ctx) then allow = false end
                if allow and not ShieldAlreadyUp(entry.spell) then
                    local spellId, label = ReadySpell(entry.spell)
                    if spellId then
                        AddSituation(list, spellId, label, entry.spell, ORANGE, "Shield")
                        return true
                    end
                end
            end
        end
        return false
    end
    if shieldNow and ns.ToggleOn("defensives") then
        if not TryDefensiveList(ns.DEFENSIVES[ctx.class]) then
            TryDefensiveList(ns.DEFENSIVE_RACIALS)
        end
    end

    if ns.CollectRoot and ns.BuiltinSituationSteps then
        ns.CollectRoot(ctx, ns.BuiltinSituationSteps(ctx.class), list)
    end

    if ns.Feared and ns.Feared("player") and ns.FEAR_RACIALS then
        for i = 1, #ns.FEAR_RACIALS do
            local entry = ns.FEAR_RACIALS[i]
            local spellId, label = ReadySpell(entry.spell)
            if spellId then
                AddSituation(list, spellId, label, entry.spell, VIOLET, "Root")
                break
            end
        end
    end

    local dispels = ns.DISPELS[ctx.class]
    local racialDispels = ns.DISPEL_RACIALS
    if (dispels or racialDispels) and ns.DebuffList then
        local units = { "player" }
        if ctx.friend and ctx.friend ~= "player" then units[#units + 1] = ctx.friend end
        local found
        for u = 1, #units do
            if found then break end
            local unit = units[u]
            local debuffs = ns.DebuffList(unit)
            for d = 1, #debuffs do
                if found then break end
                local debuff = debuffs[d]
                local norm = ns.Norm(debuff.name)
                if debuff.dispel and not (norm and SKIP_DEBUFF[norm]) then
                    if dispels then
                        for i = 1, #dispels do
                            local entry = dispels[i]
                            if entry.types[debuff.dispel] then
                                local spellId, label = ReadySpell(entry.spell, true)
                                if spellId then
                                    AddSituation(list, spellId, label, entry.spell, GREEN, "Dispel")
                                    found = true
                                    break
                                end
                            end
                        end
                    end
                    if not found and unit == "player" and racialDispels then
                        for i = 1, #racialDispels do
                            local entry = racialDispels[i]
                            if entry.types[debuff.dispel] then
                                local spellId, label = ReadySpell(entry.spell)
                                if spellId then
                                    AddSituation(list, spellId, label, entry.spell, GREEN, "Dispel")
                                    found = true
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return list
end

-- Once a stacksBelow step is the next spell, remember it. The glow stays until
-- the stacks are there, including later ticks when an earlier spell is ready.
local function ArmStackWatch(node, ctx, spellId, label)
    local unit = node.friend and ctx.friend or ctx.enemy
    if not unit then return end
    local auraKey = node.debuff or node.spell
    if not auraKey then return end
    local mark = (ns.UnitMark and ns.UnitMark(unit)) or unit
    local norm = (ns.Norm and ns.Norm(auraKey)) or auraKey
    ns.state.stackWatch = ns.state.stackWatch or {}
    ns.state.stackWatch[mark .. ":" .. norm] = {
        spellId = spellId,
        name = label or node.spell,
        macro = node.macro,
        need = node.stacksBelow,
        auraKey = auraKey,
        mark = mark,
    }
end

local function HoldStackGlow(ctx)
    local watches = ns.state and ns.state.stackWatch
    local unit = ctx and ctx.enemy
    if not watches or not unit then return end
    local mark = (ns.UnitMark and ns.UnitMark(unit)) or unit
    for id, watch in pairs(watches) do
        if watch.mark == mark then
            local _, _, stacks = DebuffView(watch.auraKey, unit)
            if stacks >= watch.need then
                watches[id] = nil
            else
                ctx.side = ctx.side or {}
                ctx.side[#ctx.side + 1] = {
                    spellId = watch.spellId,
                    name = watch.name,
                    macro = watch.macro,
                    color = GOLD,
                    reason = "Also",
                }
            end
        end
    end
end

-- A step cast off the global cooldown (Shield Block, Heroic Strike, Cleave)
-- glows next to the main spell. It never takes a pick, so it cannot hide the
-- spell that is next on the global cooldown.
local function AddOffGcdGlow(ctx, node, spellId, label)
    ctx.side = ctx.side or {}
    for i = 1, #ctx.side do
        if ctx.side[i].spellId == spellId and ctx.side[i].macro == node.macro then return end
    end
    ctx.side[#ctx.side + 1] = {
        spellId = spellId,
        name = label or node.spell,
        key = node.spell,
        macro = node.macro,
        color = GOLD,
        reason = "Also",
    }
end

-- Walks action and branch blocks top to bottom. A branch picks its True list
-- when its conditions match, otherwise its False list. Stops after two picks.
-- A stacksBelow step takes no pick. It starts glowing only when it is next.
-- An offGcd step takes no pick either. It glows whenever its conditions match.
local function WalkRotation(list, ctx, picks, allowLowPower)
    if type(list) ~= "table" then return end
    for i = 1, #list do
        local node = list[i]
        if type(node) == "table" and not node.disabled then
            if node.branch then
                if #picks < 2 then
                    local side
                    if CondMatches(node, ctx) then side = node.yes else side = node.no end
                    WalkRotation(side, ctx, picks, allowLowPower)
                end
            elseif node.offGcd then
                if not allowLowPower then
                    local ok, spellId, label = StepMatches(node, ctx)
                    if ok then AddOffGcdGlow(ctx, node, spellId, label) end
                end
            elseif node.stacksBelow then
                if not allowLowPower and #picks == 0 then
                    local ok, spellId, label = StepMatches(node, ctx)
                    if ok then ArmStackWatch(node, ctx, spellId, label) end
                end
            elseif #picks < 2 then
                -- A finished "up to N" step returns no match. The steps after it
                -- are still visited. This one does not stop the list.
                local ok, spellId, label, _, _, _, usable, lowPower = StepMatches(node, ctx, allowLowPower and { allowLowPower = true } or nil)
                -- The same spell from a second step must not take the second place.
                if ok then
                    for p = 1, #picks do
                        if picks[p].spellId == spellId and picks[p].macro == node.macro then
                            ok = false
                            break
                        end
                    end
                end
                if ok then
                    picks[#picks + 1] = {
                        spellId = spellId,
                        name = label or node.spell,
                        key = node.spell,
                        macro = node.macro,
                        color = GOLD,
                        reason = nil,
                        usable = usable ~= false,
                        missingPower = lowPower and true or false,
                    }
                end
            end
        end
    end
end

local function AddOffensiveRacials(ctx, picks)
    if not ctx or not ctx.inCombat or not ctx.enemy or ctx.role == "healer" then return end
    if not ns.ToggleOn("cooldowns") or not ns.OFFENSIVE_RACIALS then return end
    for i = 1, #ns.OFFENSIVE_RACIALS do
        local entry = ns.OFFENSIVE_RACIALS[i]
        local spellId, label = ReadySpell(entry.spell)
        if spellId and not ShieldAlreadyUp(entry.spell) then
            local inPicks = false
            for p = 1, #picks do
                if picks[p].spellId == spellId then
                    inPicks = true
                    break
                end
            end
            if not inPicks then
                AddOffGcdGlow(ctx, entry, spellId, label)
            end
        end
    end
end

-- The proc is consumed as the channel starts. Keep Arcane Missiles in front
-- until that channel ends, even when an earlier cooldown would otherwise win.
local function HoldMissileChannel(picks)
    local untilAt = ns.state and ns.state.missileChannelUntil
    if not untilAt or GetTime() >= untilAt then return end
    if picks[1] and picks[1].key == "Arcane Missiles" then return end
    local spellId, label = ns.Resolve("Arcane Missiles")
    if not spellId then return end
    picks[2] = picks[1]
    picks[1] = {
        spellId = spellId,
        name = label or "Arcane Missiles",
        key = "Arcane Missiles",
        color = GOLD,
        reason = nil,
    }
end

function ns.Suggest()
    if ns.NoteMissileBarrage then ns.NoteMissileBarrage() end
    local ctx = ns.Context()
    if not ns.InCombat() and ns.NextBuff then
        local units = ns.BuffUnits and ns.BuffUnits() or { ns.FriendlyBuffUnit and ns.FriendlyBuffUnit() or "player" }
        local picks = {}
        local applicable = false
        for i = 1, #units do
            if #picks >= 2 then break end
            local unit = units[i]
            local okBuff, buff, nxt, applies = pcall(ns.NextBuff, unit)
            if not okBuff then
                buff, nxt, applies = nil, nil, false
            end
            if applies then applicable = true end
            local label
            if type(UnitName) == "function" then
                local ok, unitName = ns.Call(UnitName, unit)
                unitName = ok and ns.V(unitName) or nil
                if type(unitName) == "string" and unitName ~= "" then label = unitName end
            end
            if buff and #picks < 2 then
                buff.forName = label
                picks[#picks + 1] = buff
            end
            if nxt and #picks < 2 then
                nxt.forName = label
                picks[#picks + 1] = nxt
            end
        end
        if picks[1] then
            ctx.buffName = picks[1].forName
            ctx.buffMode = true
            return picks[1], picks[2], ctx
        end
        if applicable then ctx.buffReady = true end
    end
    if not ctx.class or not ctx.rotation then return nil, nil, ctx end
    local list = ns.StepsFor and ns.StepsFor(ctx.class, ctx.rotation)
        or (ns.ROTATIONS[ctx.class] and ns.ROTATIONS[ctx.class][ctx.rotation])
    if not list then return nil, nil, ctx end
    local picks = {}
    WalkRotation(list, ctx, picks)
    AddOffensiveRacials(ctx, picks)
    HoldMissileChannel(picks)
    HoldStackGlow(ctx)
    return picks[1], picks[2], ctx
end

local URGENT_REASON = {
    Interrupt = true, Shield = true, Macro = true, Dispel = true, Root = true,
}

local PROC_ONLY = {
    ["Overpower"] = true, ["Revenge"] = true, ["Mongoose Bite"] = true,
    ["Execute"] = true, ["Hammer of Wrath"] = true,
}

local STANCE_SET
local function IsStanceSpell(key)
    if not STANCE_SET then
        STANCE_SET = {}
        local list = ns.STANCE_SPELLS or {}
        for i = 1, #list do STANCE_SET[list[i]] = true end
    end
    return key and STANCE_SET[key] or false
end

local function QueueIdentity(item)
    if item.macro and item.macro ~= "" then return "m:" .. item.macro end
    if item.spellId then return "s:" .. tostring(item.spellId) end
    return "n:" .. tostring(item.name or item.key or "")
end

-- Structural match for fixed lanes: ignores transient combat timers/resources
-- so lanes stay anchored in the same vertical row throughout the fight.
local function LaneStructuralMatch(step, ctx)
    if step.disabled then return false end
    local gate = step.toggle or (step.spell and TOGGLE_OF[step.spell])
    if gate and not ns.ToggleOn(gate) then return false end
    if step.belowLevel and ctx.level >= step.belowLevel then return false end
    if step.aboveLevel and ctx.level < step.aboveLevel then return false end
    if step.race and not RaceMatches(step.race, ctx.race) then return false end
    if step.mode == "aoe" and not ctx.aoe then return false end
    if step.mode == "st" and ctx.aoe then return false end
    if step.notRaid and ctx.raid then return false end
    if step.inGroup and ns.InGroup and not ns.InGroup() then return false end
    if step.missing and ns.Knows and ns.Knows(step.missing) then return false end
    if step.knows and ns.KnowsStep and not ns.KnowsStep(step) then return false end
    if step.talent and not MatchesTalent(step.talent) then return false end
    if step.noTalent and MatchesTalent(step.noTalent) then return false end
    if step.hpBelow and not step.friend then return false end
    if step.needBuff or step.minAuraStacks then return false end
    if step.creature then
        if not ctx.creature then return false end
        local match = false
        if type(step.creature) == "table" then
            for i = 1, #step.creature do
                if step.creature[i] == ctx.creature then match = true break end
            end
        else
            match = ctx.creature == step.creature
        end
        if not match then return false end
    end
    if type(step.macro) == "string" and step.macro ~= "" then
        local spellId = ns.MacroSpell and ns.MacroSpell(step.macro)
        return true, spellId, step.macro
    end
    if not step.spell or PROC_ONLY[step.spell] or IsStanceSpell(step.spell) then return false end
    if ns.SpellLearned and not ns.SpellLearned(step.spell, step.spellId) then return false end
    if not step.friend and ns.SpellImmune(step.spell, ctx) then return false end
    local spellId, label
    if ns.ResolveStep then
        spellId, label = ns.ResolveStep(step)
    else
        spellId, label = ns.Resolve(step.spell)
    end
    if not spellId then return false end
    return true, spellId, label
end

-- Computes the active wait timer (cooldown, DoT duration, or maintained buff)
-- for a fixed lane so its sliding icon reaches 100% right when it is due again.
local function LaneTiming(step, ctx, spellId, now)
    local cdLeft, cdDur, onCd = 0, 0, false
    if spellId and ns.SpellCooldown then
        cdLeft, cdDur, onCd = ns.SpellCooldown(spellId, step.spell)
    end
    local waitKind = nil
    local waitLeft, waitDur = 0, 0
    local displayLeft = 0

    if onCd and cdLeft and cdLeft > 0 then
        waitKind = "cd"
        waitLeft = cdLeft
        waitDur = (cdDur and cdDur > cdLeft) and cdDur or cdLeft
        displayLeft = cdLeft
    end

    if (step.debuff or step.missingDebuff) and not step.stacksBelow and ctx.enemy then
        local auraKey = step.debuff or step.missingDebuff or step.spell
        local unit = (step.friend and ctx.friend) or ctx.enemy or "target"
        local aura, seen = ns.Aura(unit, auraKey, "HARMFUL|HELPFUL")
        local dotRemain = 0
        if aura and aura.up then
            dotRemain = aura.remain or 0
            if dotRemain <= 0 and ns.DebuffRemain then
                dotRemain = ns.DebuffRemain(auraKey, unit) or 0
            end
        elseif (not seen or seen == 0) or (ns.AurasHidden and ns.AurasHidden()) then
            if ns.DebuffRemain then dotRemain = ns.DebuffRemain(auraKey, unit) or 0 end
        end
        local refresh = step.refresh or 0
        if dotRemain > refresh then
            local effLeft = dotRemain - refresh
            local total = (ns.DebuffDuration and ns.DebuffDuration(auraKey)) or dotRemain
            local effDur = math.max(1, total - refresh)
            if effDur < effLeft then effDur = effLeft end
            if effLeft >= waitLeft then
                waitKind = "dot"
                waitLeft = effLeft
                waitDur = effDur
                displayLeft = dotRemain
            end
        end
    end

    local trackedBuff = (step.missingBuff or step.buffRefresh or ((step.hold or step.refresh) and not step.debuff)) and not step.debuff
    if trackedBuff then
        local unit = (step.buffUnit == "friend" and ctx.friend) or "player"
        if unit then
            local refresh = step.buffRefresh or step.refresh or 5
            local aura, seen = ns.Aura(unit, step.spell, "HELPFUL")
            local buffRemain = 0
            if aura and aura.up then
                buffRemain = aura.remain or 0
                if buffRemain <= 0 and unit == "player" and ns.BuffRemain then
                    buffRemain = ns.BuffRemain(step.spell) or 0
                end
            elseif unit == "player" and (not seen or seen == 0) and ns.BuffRemain then
                buffRemain = ns.BuffRemain(step.spell) or 0
            end
            if buffRemain > refresh then
                local effLeft = buffRemain - refresh
                local total = (ns.BuffDuration and ns.BuffDuration(step.spell)) or step.hold or buffRemain
                local effDur = math.max(1, total - refresh)
                if effDur < effLeft then effDur = effLeft end
                if effLeft >= waitLeft then
                    waitKind = "buff"
                    waitLeft = effLeft
                    waitDur = effDur
                    displayLeft = buffRemain
                end
            end
        end
    end

    local usable = true
    if spellId and not step.macro then
        if ns.SpellUsability then
            local okUse, missingPower = ns.SpellUsability(spellId)
            usable = okUse and not missingPower
        else
            usable = ns.Usable(spellId)
        end
    end

    local waiting = waitKind ~= nil and waitLeft > 0.05
    return {
        waitKind = waitKind,
        onCd = waiting,
        cdLeft = waiting and waitLeft or 0,
        cdDur = waiting and waitDur or 0,
        cdEnd = waiting and (now + waitLeft) or 0,
        displayEnd = waiting and (now + displayLeft) or 0,
        usable = usable,
    }
end

local function WalkFixedLanes(list, ctx, out, seen, orderRef, now)
    if type(list) ~= "table" then return end
    for i = 1, #list do
        local node = list[i]
        if type(node) == "table" and not node.disabled then
            if node.branch then
                local side = CondMatches(node, ctx) and node.yes or node.no
                WalkFixedLanes(side, ctx, out, seen, orderRef, now)
            else
                local ok, spellId, label = LaneStructuralMatch(node, ctx)
                if ok then
                    local baseCd = spellId and ns.BaseCooldown and ns.BaseCooldown(spellId, node.spell) or nil
                    local hasDebuff = (node.debuff ~= nil or node.missingDebuff ~= nil) and not node.stacksBelow
                    local hasBuff = (node.missingBuff or node.buffRefresh or node.hold) and not node.debuff
                    if baseCd or hasDebuff or hasBuff then
                        local id = QueueIdentity({ spellId = spellId, macro = node.macro, name = label or node.spell })
                        if not seen[id] then
                            seen[id] = true
                            orderRef.n = orderRef.n + 1
                            local period
                            if hasDebuff then
                                local auraKey = node.debuff or node.missingDebuff or node.spell
                                period = (ns.DebuffDuration and ns.DebuffDuration(auraKey)) or baseCd or 15
                            elseif hasBuff then
                                period = (ns.BuffDuration and ns.BuffDuration(node.spell)) or node.hold or baseCd or 30
                            else
                                period = baseCd
                            end
                            local timing = LaneTiming(node, ctx, spellId, now)
                            local reason = nil
                            if timing.waitKind == "dot" then reason = "DoT"
                            elseif node.offGcd then reason = "Also" end
                            out[#out + 1] = {
                                spellId = spellId,
                                name = label or node.spell,
                                key = node.spell,
                                macro = node.macro,
                                color = GOLD,
                                reason = reason,
                                isDot = hasDebuff and true or false,
                                waitKind = timing.waitKind,
                                cdLeft = timing.cdLeft,
                                cdDur = timing.cdDur,
                                cdEnd = timing.cdEnd,
                                displayEnd = timing.displayEnd,
                                onCd = timing.onCd,
                                usable = timing.usable,
                                bucket = (period and period <= 45) and 1 or 2,
                                order = orderRef.n,
                            }
                        end
                    end
                end
            end
        end
    end
end

local function SortLanesByBucket(a, b)
    if a.bucket ~= b.bucket then return a.bucket < b.bucket end
    return a.order < b.order
end

local function SortWaitingByCd(a, b)
    if a.cdLeft ~= b.cdLeft then return a.cdLeft < b.cdLeft end
    if a.bucket ~= b.bucket then return a.bucket < b.bucket end
    return a.order < b.order
end

local gridTopSeen = {}
local gridLaneSeen = {}
local gridLanes = {}
local gridWaiting = {}
local gridStrictPicks = {}
local gridOrderRef = { n = 0 }

-- Two-row grid data for the centered Evolve HUD:
--   top:    Now row (urgent situationals far-left with aggressive glow, then
--           #1 recommendation, optional #2, Stance/Aura, and Also/offGcd).
--   bottom: Active Cooldowns & DoTs sorted left-to-right by shortest remaining time.
function ns.GridData(maxTop, maxBottom, ctx, first, second, extras, relaxTarget)
    maxTop = math.max(1, math.min(5, math.floor(tonumber(maxTop) or 5)))
    maxBottom = math.max(3, math.min(7, math.floor(tonumber(maxBottom) or 5)))
    ctx = ctx or ns.Context()
    local now = GetTime()

    local top = {}
    local topSeen = gridTopSeen
    for k in pairs(topSeen) do topSeen[k] = nil end

    local function pushTop(item, glow, urgent, primary)
        if type(item) ~= "table" or #top >= maxTop then return false end
        local id = QueueIdentity(item)
        if topSeen[id] then return false end
        topSeen[id] = true
        top[#top + 1] = {
            spellId = item.spellId,
            name = item.name or item.key,
            key = item.key,
            macro = item.macro,
            color = item.color or GOLD,
            reason = item.reason,
            forName = item.forName,
            urgent = urgent and true or false,
            glow = glow or "none",
            primary = primary and true or false,
            onCd = false,
            usable = item.usable ~= false,
            missingPower = item.missingPower and true or false,
            isStance = (item.isStance or item.selfPrep or item.reason == "Stance" or item.reason == "Aura") and true or false,
            offGcd = (item.offGcd or item.reason == "Also" or (ns.IsOffGcdSpell and ns.IsOffGcdSpell(item.key or item.name))) and true or false,
            secretHide = item.secretHide,
        }
        return true
    end

    local list
    if ctx.class and ctx.rotation then
        list = ns.StepsFor and ns.StepsFor(ctx.class, ctx.rotation)
            or (ns.ROTATIONS[ctx.class] and ns.ROTATIONS[ctx.class][ctx.rotation])
    end

    local gridFirst, gridSecond = first, second
    local wantSelfPrep = ctx.buffMode and first and (first.isStance or first.selfPrep)
    if list and ((not ctx.buffMode) or (ctx.enemy and not wantSelfPrep)) then
        local strictPicks = gridStrictPicks
        for i = #strictPicks, 1, -1 do strictPicks[i] = nil end
        WalkRotation(list, ctx, strictPicks, true)
        HoldMissileChannel(strictPicks)
        if strictPicks[1] then
            gridFirst, gridSecond = strictPicks[1], strictPicks[2]
            if first and first.isStance and gridFirst.spellId == first.spellId then
                gridFirst.isStance = true
            end
        end
    end

    if type(extras) == "table" then
        for i = 1, #extras do
            local item = extras[i]
            if item and URGENT_REASON[item.reason] then
                pushTop(item, "urgent", true, false)
            end
        end
    end

    if gridFirst then
        pushTop(gridFirst, "normal", false, true)
    end

    if gridSecond and (ns.Setting("showSecond") ~= false or gridSecond.selfPrep) then
        local secondGlow = (ctx.buffMode and gridSecond.selfPrep and not (gridFirst and (gridFirst.isStance or gridFirst.selfPrep))) and "normal" or "none"
        pushTop(gridSecond, secondGlow, false, false)
    end

    if type(extras) == "table" then
        for i = 1, #extras do
            local item = extras[i]
            if item and not URGENT_REASON[item.reason] and (item.reason == "Stance" or item.reason == "Aura") then
                pushTop(item, "normal", false, false)
            end
        end
        for i = 1, #extras do
            local item = extras[i]
            if item and not URGENT_REASON[item.reason] and item.reason ~= "Stance" and item.reason ~= "Aura" then
                pushTop(item, "normal", false, false)
            end
        end
    end

    local lanes = gridLanes
    for i = #lanes, 1, -1 do lanes[i] = nil end
    local laneSeen = gridLaneSeen
    for k in pairs(laneSeen) do laneSeen[k] = nil end
    local orderRef = gridOrderRef
    orderRef.n = 0
    if list then
        WalkFixedLanes(list, ctx, lanes, laneSeen, orderRef, now)
    end
    if ctx.role ~= "healer" and ns.ToggleOn("cooldowns") and ns.OFFENSIVE_RACIALS then
        for i = 1, #ns.OFFENSIVE_RACIALS do
            local entry = ns.OFFENSIVE_RACIALS[i]
            if (not ns.SpellLearned or ns.SpellLearned(entry.spell)) and ns.Resolve then
                local spellId, label = ns.Resolve(entry.spell)
                if spellId and ns.SpellCooldown then
                    local cdLeft, cdDur, onCd = ns.SpellCooldown(spellId, entry.spell)
                    if onCd and cdLeft and cdLeft > 0.05 then
                        local id = QueueIdentity({ spellId = spellId, name = label or entry.spell })
                        if not laneSeen[id] then
                            laneSeen[id] = true
                            orderRef.n = orderRef.n + 1
                            lanes[#lanes + 1] = {
                                spellId = spellId,
                                name = label or entry.spell,
                                key = entry.spell,
                                color = GOLD,
                                reason = "Also",
                                isDot = false,
                                waitKind = "cd",
                                cdLeft = cdLeft,
                                cdDur = (cdDur and cdDur > cdLeft) and cdDur or cdLeft,
                                cdEnd = now + cdLeft,
                                displayEnd = now + cdLeft,
                                onCd = true,
                                usable = true,
                                bucket = 2,
                                order = orderRef.n,
                            }
                        end
                    end
                end
            end
        end
    end
    table.sort(lanes, SortLanesByBucket)

    if #top == 0 and relaxTarget then
        for i = 1, #lanes do
            if not lanes[i].onCd then
                pushTop(lanes[i], "normal", false, true)
                break
            end
        end
    end

    local waiting = gridWaiting
    for i = #waiting, 1, -1 do waiting[i] = nil end
    for i = 1, #lanes do
        local lane = lanes[i]
        local id = QueueIdentity(lane)
        if lane.onCd and not topSeen[id] then
            waiting[#waiting + 1] = lane
        end
    end
    table.sort(waiting, SortWaitingByCd)

    local bottom = {}
    for i = 1, math.min(maxBottom, #waiting) do
        bottom[i] = waiting[i]
    end

    return { top = top, bottom = bottom, hasEnemy = ctx.enemy ~= nil }
end

-- Every action block in the tree, including the ones inside branches.
function ns.FlatSteps(list, out)
    out = out or {}
    if type(list) ~= "table" then return out end
    for i = 1, #list do
        local node = list[i]
        if type(node) == "table" then
            if node.branch then
                ns.FlatSteps(node.yes, out)
                ns.FlatSteps(node.no, out)
            else
                out[#out + 1] = node
            end
        end
    end
    return out
end

function ns.Unresolved(class, rotation)
    local list = ns.StepsFor and ns.StepsFor(class, rotation)
        or (ns.ROTATIONS[class] and ns.ROTATIONS[class][rotation])
    local missing = {}
    local seen = {}
    if not list then return missing end
    local steps = ns.FlatSteps(list)
    for i = 1, #steps do
        local key = steps[i].spell
        if key and not seen[key] then
            seen[key] = true
            if ns.SPELLS[key] and not ns.SPELLS[key].aura and not ns.Resolve(key) then
                missing[#missing + 1] = key
            end
        end
    end
    return missing
end

-- /rh range: does the client answer IsSpellInRange for a rotation spell on the
-- target and on the nearest nameplates? Needed before a ranged target count can use it.
function ns.PrintRangeCheck()
    if type(IsSpellInRange) ~= "function" then
        ns.Print("Range: this client has no IsSpellInRange.")
        return
    end
    local class = ns.Class()
    local rotation = ns.ActiveRotation()
    local list = ns.StepsFor and ns.StepsFor(class, rotation)
        or (ns.ROTATIONS[class] and ns.ROTATIONS[class][rotation])
    if not list then
        ns.Print("Range: no rotation for this character.")
        return
    end
    local steps = ns.FlatSteps(list)
    local spellId, label
    for i = 1, #steps do
        if steps[i].spell and not steps[i].macro then
            spellId, label = ns.Resolve(steps[i].spell)
            if spellId then break end
        end
    end
    if not spellId then
        ns.Print("Range: no spell of this rotation is known.")
        return
    end
    ns.Print("Range with " .. tostring(label) .. " (" .. spellId .. "). 1 = in range, 0 = out, hidden = no answer:")
    local units = { "target", "nameplate1", "nameplate2", "nameplate3", "nameplate4", "nameplate5" }
    for i = 1, #units do
        local value = ns.Plain(IsSpellInRange, spellId, units[i])
        local text = value == true and "in range" or (value == false and "out of range" or "hidden or no answer")
        ns.Print("  " .. units[i] .. ": " .. text)
    end
end

-- /rh overlay: which spells of the active rotation the client shows as
-- highlighted right now. Run it while a proc is up, in and out of combat. A
-- spell listed as glowing can be read in combat, where auras are hidden.
function ns.PrintOverlayCheck()
    if not (C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed) then
        ns.Print("Overlay: this client has no IsSpellOverlayed.")
        return
    end
    local class = ns.Class()
    local rotation = ns.ActiveRotation()
    local list = ns.StepsFor and ns.StepsFor(class, rotation)
        or (ns.ROTATIONS[class] and ns.ROTATIONS[class][rotation])
    if not list then
        ns.Print("Overlay: no rotation for this character.")
        return
    end
    local steps = ns.FlatSteps(list)
    local yes, no, hidden, seen = {}, {}, {}, {}
    for i = 1, #steps do
        local key = steps[i].spell
        if key and not seen[key] then
            seen[key] = true
            local spellId = ns.Resolve(key)
            if spellId then
                local answer = ns.Plain(C_SpellActivationOverlay.IsSpellOverlayed, spellId)
                if answer == true then yes[#yes + 1] = key
                elseif answer == false then no[#no + 1] = key
                else hidden[#hidden + 1] = key end
            end
        end
    end
    local where = (ns.InCombat and ns.InCombat()) and "in combat" or "out of combat"
    ns.Print("Overlay, " .. where .. ". Glowing: " .. (#yes > 0 and table.concat(yes, ", ") or "none"))
    ns.Print("Not glowing: " .. (#no > 0 and table.concat(no, ", ") or "none"))
    if #hidden > 0 then ns.Print("Hidden answer: " .. table.concat(hidden, ", ")) end
end
