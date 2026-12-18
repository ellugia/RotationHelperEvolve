local _, ns = ...

-- Immunity: which spells a monster ignores, so they are not suggested.
-- The monster list is in Data\Mobs.lua. The name comes from the nameplate.
-- This file says what each spell needs: its damage school, and the effects
-- (bleed, stun, poison, fear, interrupt ...) that stop it when the monster is immune.

local function Words(text)
    local list = {}
    if type(text) == "string" then
        for word in text:gmatch("%S+") do list[#list + 1] = word end
    end
    return list
end

local SPELL = {}

-- school: damage schools. The spell is immune only when the monster is immune to all of them.
-- block:  effects that cancel the spell whenever the monster is immune to one of them.
-- kick:   extra effects that count only when the spell is used as an interrupt.
-- area:   hits more than the target. It is skipped only when every nearby monster is immune.
local function Def(names, school, block, kick, area)
    local entry = { school = Words(school), block = Words(block), kick = Words(kick), area = area and true or false }
    for i = 1, #names do SPELL[names[i]] = entry end
end

-- Melee and ranged attacks. Only a monster immune to physical damage ignores them.
Def({ "Heroic Strike", "Overpower", "Mortal Strike", "Slam", "Execute", "Bloodthirst", "Shield Slam", "Revenge",
    "Sunder Armor", "Hamstring", "Spearing Strike", "Sinister Strike", "Backstab", "Eviscerate", "Mutilate",
    "Hemorrhage", "Shank", "Ghostly Strike", "Death Mark", "Aimed Shot", "Sniper Shot", "Summon Hawk",
    "Raptor Strike", "Mongoose Bite", "Strider Kick", "Shred", "Claw", "Ferocious Bite", "Maul", "Mangle",
    "Primal Bite", "Stormstrike" }, "physical")
Def({ "Cleave", "Whirlwind", "Thunder Clap", "Swipe", "Multi-Shot" }, "physical", nil, nil, true)

-- Bleeds also stop on a bleed-immune monster (mechanical, many undead and elementals).
Def({ "Rend", "Garrote", "Rupture", "Rake", "Rip", "Lacerate" }, "physical", "bleed")

Def({ "Fireball", "Pyroblast", "Scorch", "Fire Blast", "Immolate", "Conflagrate", "Incinerate", "Soul Fire",
    "Searing Pain", "Flame Shock", "Searing Totem" }, "fire")
Def({ "Flamestrike", "Blast Wave", "Hellfire", "Rain of Fire", "Fire Nova", "Magma Totem", "Explosive Trap",
    "Immolation Trap" }, "fire", nil, nil, true)
Def({ "Frostfire Bolt" }, "fire frost")

Def({ "Frostbolt", "Ice Lance" }, "frost")
Def({ "Cone of Cold", "Blizzard" }, "frost", nil, nil, true)

Def({ "Arcane Missiles", "Arcane Blast", "Arcane Shot", "Moonfire", "Starfire" }, "arcane")
Def({ "Arcane Explosion", "Volley" }, "arcane", nil, nil, true)

Def({ "Lightning Bolt", "Chain Lightning", "Wrath", "Insect Swarm", "Faerie Fire", "Faerie Fire (Feral)" }, "nature")
Def({ "Hurricane" }, "nature", nil, nil, true)
Def({ "Serpent Sting" }, "nature", "poison")

Def({ "Shadow Word: Pain", "Mind Blast", "Shadow Word: Death", "Vampiric Embrace", "Mind Flay", "Shadow Bolt",
    "Corruption", "Bane of Agony", "Bane of Doom", "Curse of the Elements", "Curse of Recklessness", "Siphon Life",
    "Wrack", "Bane of Havoc", "Shadowburn", "Death Coil" }, "shadow")
Def({ "Devouring Plague" }, "shadow", "disease")

Def({ "Judgement", "Swift Judgement", "Holy Strike", "Exorcism", "Hammer of Wrath", "Holy Shock", "Smite",
    "Holy Fire", "Penance" }, "holy")
Def({ "Consecration", "Holy Wrath", "Holy Nova" }, "holy", nil, nil, true)

-- Interrupts and stuns, shown from the situation list.
Def({ "Pummel", "Shield Bash", "Kick" }, "physical", nil, "interrupt")
Def({ "Counterspell" }, "arcane", nil, "interrupt")
Def({ "Earth Shock" }, "nature", nil, "interrupt")
Def({ "Spell Lock" }, nil, nil, "interrupt silence")
Def({ "Silence" }, "shadow", "silence")
Def({ "Hammer of Justice" }, "holy", "stun")
Def({ "Bash" }, "physical", "stun")
Def({ "Intimidation" }, nil, "stun")
Def({ "War Stomp" }, "physical", "stun")
Def({ "Scatter Shot" }, "physical", "disorient")

-- Fears. An area fear is skipped only when every nearby monster is immune.
Def({ "Fear" }, "shadow", "fear")
Def({ "Scare Beast" }, "nature", "fear")
Def({ "Psychic Scream", "Howl of Terror" }, "shadow", "fear", nil, true)
Def({ "Intimidating Shout" }, nil, "fear", nil, true)

ns.IMMUNITY_SPELLS = SPELL

-- The tags of a monster as a set, or nil when the name is not in the list.
local parsed = {}
function ns.MobInfo(name)
    if type(name) ~= "string" or not ns.MOBS then return nil end
    local hit = parsed[name]
    if hit == nil then
        local text = ns.MOBS[name]
        if text then
            hit = {}
            for word in text:gmatch("%S+") do hit[word] = true end
        else
            hit = false
        end
        parsed[name] = hit
    end
    return hit or nil
end

-- Would this monster ignore the spell. A monster without data ignores nothing.
local function Blocked(def, info, kick)
    if not info then return false end
    local schools = def.school
    if #schools > 0 then
        local all = true
        for i = 1, #schools do
            if not info[schools[i]] then
                all = false
                break
            end
        end
        if all then return true end
    end
    for i = 1, #def.block do
        if info[def.block[i]] then return true end
    end
    if kick then
        for i = 1, #def.kick do
            if info[def.kick[i]] then return true end
        end
    end
    return false
end

function ns.SkipImmune()
    return ns.Setting("skipImmune") ~= false
end

-- The monster the spell would hit, from the nameplate of the target.
function ns.ContextMob()
    local name = ns.TargetName and ns.TargetName()
    return name, ns.MobInfo(name)
end

-- Which tags of this monster matter for the spell, as text. Used by /rh immune.
local function Reason(def, info, kick)
    local out = {}
    local schools = def.school
    if #schools > 0 then
        local all = true
        for i = 1, #schools do
            if not info[schools[i]] then all = false end
        end
        if all then out[#out + 1] = table.concat(schools, "+") end
    end
    for i = 1, #def.block do
        if info[def.block[i]] then out[#out + 1] = def.block[i] end
    end
    if kick then
        for i = 1, #def.kick do
            if info[def.kick[i]] then out[#out + 1] = def.kick[i] end
        end
    end
    return table.concat(out, ", ")
end

-- True when the target (and, for an area spell, every monster near you) ignores the spell.
-- asKick: the spell is shown as an interrupt, so interrupt immunity counts too.
function ns.SpellImmune(key, ctx, asKick)
    if not ns.SkipImmune() then return false end
    local def = key and SPELL[key]
    if not def or not ctx or not ctx.enemy or not ctx.mob then return false end
    if not Blocked(def, ctx.mob, asKick) then return false end
    if not def.area then return true end
    local plates = ns.EnemyPlates()
    for i = 1, #plates do
        local plate = plates[i]
        if plate.counted and not plate.target then
            -- A monster without data, or with a name the list does not know, takes the spell.
            if not Blocked(def, ns.MobInfo(plate.name), asKick) then return false end
        end
    end
    return true
end

-- /rh immune: what the list knows about the target and the monsters near you,
-- and which spells of the active rotation are being skipped because of it.
-- /rh immune on and /rh immune off switch the skipping.
function ns.PrintImmuneCheck(arg)
    arg = (arg or ""):lower()
    if arg == "on" or arg == "off" then
        ns.SetSetting("skipImmune", arg == "on")
        ns.Print(arg == "on" and "Immune spells are skipped." or "Immune spells are no longer skipped.")
        if ns.Tick then ns.Tick(true) end
        if ns.RefreshSettingsPanel then ns.RefreshSettingsPanel() end
        return
    end
    local listed = 0
    for _ in pairs(ns.MOBS or {}) do listed = listed + 1 end
    ns.Print("Immune spells are " .. (ns.SkipImmune() and "skipped" or "not skipped (off)") .. ". Monsters in the list: " .. listed .. ".")
    local name, info = ns.ContextMob()
    if not name then
        ns.Print("Target: no name read. Target a monster. Names come from its nameplate, so nameplates must be on.")
    elseif info then
        local tags = {}
        for tag in pairs(info) do tags[#tags + 1] = tag end
        table.sort(tags)
        ns.Print("Target: " .. name .. " is immune to: " .. table.concat(tags, ", ") .. ".")
    else
        ns.Print("Target: " .. name .. " is not in the list, so no spell is hidden for it.")
    end
    local plates = ns.EnemyPlates()
    local shown = 0
    for i = 1, #plates do
        local plate = plates[i]
        if plate.counted and not plate.target and plate.name then
            local other = ns.MobInfo(plate.name)
            if other then
                shown = shown + 1
                if shown <= 6 then
                    local tags = {}
                    for tag in pairs(other) do tags[#tags + 1] = tag end
                    table.sort(tags)
                    ns.Print("Nearby: " .. plate.name .. " is immune to: " .. table.concat(tags, ", ") .. ".")
                end
            end
        end
    end
    local class = ns.Class()
    local list = ns.StepsFor and ns.StepsFor(class, ns.ActiveRotation())
    if not list then return end
    local ctx = ns.Context()
    local skipped, seen = {}, {}
    local steps = ns.FlatSteps(list)
    for i = 1, #steps do
        local key = steps[i].spell
        if key and not seen[key] and not steps[i].macro then
            seen[key] = true
            if ns.SpellImmune(key, ctx) then
                local def = SPELL[key]
                skipped[#skipped + 1] = key .. " (" .. Reason(def, ctx.mob, false) .. ")"
            end
        end
    end
    if #skipped > 0 then
        ns.Print("Skipped for this target: " .. table.concat(skipped, ", ") .. ".")
    elseif ctx.mob then
        ns.Print("No spell of this rotation is skipped for this target.")
    end
end
