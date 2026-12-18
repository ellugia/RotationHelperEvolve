local _, ns = ...

-- Opt-in combat flight recorder, draggable 2-button dock (Mark / Report),
-- and copyable diagnostic report viewer. Zero work when debugMode is off.

local WHITE = "Interface\\Buttons\\WHITE8X8"
local DOCK_BACKDROP = {
    bgFile = WHITE,
    edgeFile = WHITE,
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local MAX_ENTRIES = 1200
local active = false
local sessionStart = 0
local entries = {}
local markCount = 0
local lastPickSig
local lastSnap
local lastCdCheckAt = 0
local lastCdSig
local recentCasts = {}

local traceFrame = CreateFrame("Frame")
local dockFrame
local markFlash
local reportFrame
local reportSummary
local reportBox

local function Now()
    return type(GetTime) == "function" and GetTime() or 0
end

local function IsSecret(value)
    return type(issecretvalue) == "function" and issecretvalue(value)
end

local function SafeVal(value)
    if IsSecret(value) then return "<secret>" end
    if value == nil then return "nil" end
    local kind = type(value)
    if kind == "number" then
        if math.floor(value) == value then return string.format("%d", value) end
        return string.format("%.2f", value)
    end
    if kind == "boolean" then return value and "true" or "false" end
    return tostring(value)
end

local function WindowSeconds()
    local mins = tonumber(ns.Setting and ns.Setting("debugMinutes")) or 3
    if mins < 1 then mins = 1 elseif mins > 10 then mins = 10 end
    return mins * 60
end

local function Prune(now)
    local cutoff = now - WindowSeconds()
    while #entries > 0 and (#entries > MAX_ENTRIES or entries[1].t < cutoff) do
        table.remove(entries, 1)
    end
end

local function Push(tag, msg)
    local now = Now()
    entries[#entries + 1] = { t = now, tag = tag, msg = msg }
    Prune(now)
end

local function SpellLabel(spellId)
    if type(spellId) ~= "number" then return SafeVal(spellId) end
    local key = ns.KeyForSpell and ns.KeyForSpell(spellId)
    if type(key) == "string" and key ~= "" then return key end
    local name = ns.SpellName and ns.SpellName(spellId)
    if type(name) == "string" and name ~= "" then return name end
    return "spell#" .. tostring(spellId)
end

local function TrackRecentCast(spellId, key, now)
    for i = #recentCasts, 1, -1 do
        if recentCasts[i].id == spellId then table.remove(recentCasts, i) end
    end
    recentCasts[#recentCasts + 1] = { id = spellId, key = key, at = now }
    while #recentCasts > 8 do table.remove(recentCasts, 1) end
end

local function WasRecentlyCast(spellId, key, now)
    for i = #recentCasts, 1, -1 do
        local c = recentCasts[i]
        if now - c.at <= 2.5 and ((spellId and c.id == spellId) or (key and c.key == key)) then
            return c
        end
    end
    return nil
end

local function LocalCdLeft(spellId, key, now)
    local untilT = ns.state and ns.state.cdUntil and ns.state.cdUntil[spellId]
    local keyT = key and ns.state and ns.state.cdUntilKey and ns.state.cdUntilKey[key]
    if keyT and (not untilT or keyT > untilT) then untilT = keyT end
    if not untilT then return nil end
    local left = untilT - now
    return left > 0 and left or 0
end

local function DescribeCooldown(spellId, key)
    if type(spellId) ~= "number" then return "none" end
    local now = Now()
    local apiLeft, apiDur = nil, nil
    if ns.CooldownInfo then apiLeft, apiDur = ns.CooldownInfo(spellId) end
    local flag = ns.CooldownFlag and ns.CooldownFlag(spellId) or nil
    local effLeft, _, effOn = 0, 0, false
    if ns.SpellCooldown then effLeft, _, effOn = ns.SpellCooldown(spellId, key) end
    local locLeft = LocalCdLeft(spellId, key, now)
    return string.format("api=%s/%s flag=%s loc=%s eff=%s",
        SafeVal(apiLeft), SafeVal(apiDur), SafeVal(flag), SafeVal(locLeft),
        effOn and SafeVal(effLeft) or "ready")
end

local function TargetDebuffSummary(prefix)
    if not (prefix and ns.state and ns.state.debuffUntil) then return "none" end
    local now = Now()
    local head = prefix .. ":"
    local n = #head
    local out = {}
    for k, row in pairs(ns.state.debuffUntil) do
        if type(k) == "string" and k:sub(1, n) == head then
            local untilAt = type(row) == "number" and row or (type(row) == "table" and row.untilAt or nil)
            if untilAt and untilAt > now then
                out[#out + 1] = string.format("%s=%.1fs", k:sub(n + 1), untilAt - now)
            end
        end
    end
    table.sort(out)
    return #out > 0 and table.concat(out, ", ") or "none"
end

local function ReadUnitTargetInfo()
    local exists = type(UnitExists) == "function" and ns.Plain and ns.Plain(UnitExists, "target") == true
    if not exists then return false, "none", "none", "none" end
    local dead = type(UnitIsDeadOrGhost) == "function" and ns.Plain and ns.Plain(UnitIsDeadOrGhost, "target") == true
    local guid = "nil"
    if type(UnitGUID) == "function" and ns.Call then
        local ok, g = ns.Call(UnitGUID, "target")
        guid = ok and SafeVal(g) or "err"
    end
    local name = "nil"
    if type(UnitName) == "function" and ns.Call then
        local ok, n = ns.Call(UnitName, "target")
        name = ok and SafeVal(n) or "err"
    end
    local mark = ns.UnitMark and ns.UnitMark("target") or "target"
    return true, (dead and "dead " or "") .. name, guid, SafeVal(mark)
end

local function BottomRemain(item, now)
    if type(item.displayEnd) == "number" and item.displayEnd > 0 then
        local left = item.displayEnd - now
        return left > 0 and left or 0
    end
    return tonumber(item.cdLeft) or tonumber(item.remain) or 0
end

local function BuildFullSnapshot()
    local now = Now()
    local lines = {}
    local class = ns.Class and ns.Class() or "?"
    local slot = ns.ActiveSpecSlot and ns.ActiveSpecSlot() or (ns.Spec and ns.Spec() or "?")
    local rot = ns.ActiveRotationLabel and ns.ActiveRotationLabel() or (ns.ActiveRotation and ns.ActiveRotation() or "?")
    local inCombat = ns.InCombat and ns.InCombat() and true or false
    local aoe = (ns.char and ns.char.aoe) or "auto"
    local enemies = ns.EnemyCount and ns.EnemyCount() or 0
    lines[#lines + 1] = string.format("  ctx: class=%s slot=%s rot=%s combat=%s aoe=%s enemies=%s",
        tostring(class), tostring(slot), tostring(rot), tostring(inCombat), tostring(aoe), SafeVal(enemies))

    local exists, tgtName, tgtGuid, tgtMark = ReadUnitTargetInfo()
    if exists then
        lines[#lines + 1] = string.format("  target: %s guid=%s mark=%s", tgtName, tgtGuid, tgtMark)
    else
        lines[#lines + 1] = "  target: none"
    end

    -- Local cooldowns in memory
    local cdParts = {}
    if ns.state and ns.state.cdUntil then
        for id, untilAt in pairs(ns.state.cdUntil) do
            if untilAt > now then
                local lbl = SpellLabel(id)
                cdParts[#cdParts + 1] = string.format("%s(%s)=%.1fs [%s]", lbl, tostring(id), untilAt - now, DescribeCooldown(id, lbl))
            end
        end
    end
    for i = #recentCasts, 1, -1 do
        local c = recentCasts[i]
        if now - c.at <= 30 then
            cdParts[#cdParts + 1] = string.format("recent:%s(%.1fs ago) %s", c.key or SpellLabel(c.id), now - c.at, DescribeCooldown(c.id, c.key))
        end
    end
    table.sort(cdParts)
    lines[#lines + 1] = "  cds: " .. (#cdParts > 0 and table.concat(cdParts, " | ") or "none active")

    -- Debuffs tracked per GUID/mark
    local debParts = {}
    if ns.state and ns.state.debuffUntil then
        for k, row in pairs(ns.state.debuffUntil) do
            local untilAt = type(row) == "number" and row or (type(row) == "table" and row.untilAt or nil)
            if untilAt and untilAt > now then
                local tag = (exists and type(k) == "string" and k:sub(1, #tgtMark + 1) == (tgtMark .. ":")) and "[TGT] " or ""
                debParts[#debParts + 1] = string.format("%s%s=%.1fs", tag, SafeVal(k), untilAt - now)
            end
        end
    end
    table.sort(debParts)
    lines[#lines + 1] = "  debuffs: " .. (#debParts > 0 and table.concat(debParts, ", ") or "none active")

    -- Latest HUD decision
    if lastSnap and lastSnap.grid then
        local topList = {}
        local top = lastSnap.grid.top or {}
        for i = 1, #top do
            local item = top[i]
            topList[#topList + 1] = string.format("%s(%s)", SafeVal(item.name), SafeVal(item.reason or "main"))
        end
        local botList = {}
        local bot = lastSnap.grid.bottom or {}
        for i = 1, #bot do
            local item = bot[i]
            local kindTag = item.isDot and "dot" or "cd"
            botList[#botList + 1] = string.format("%s:%.1fs(%s)", SafeVal(item.name), BottomRemain(item, now), kindTag)
        end
        lines[#lines + 1] = string.format("  hud: top=[%s] bottom=[%s]", table.concat(topList, ", "), table.concat(botList, ", "))
    else
        lines[#lines + 1] = "  hud: no tick captured yet"
    end
    return table.concat(lines, "\n")
end

local function OnTraceEvent(_, event, ...)
    if not active then return end
    if event == "PLAYER_REGEN_DISABLED" then
        Push("COMBAT", "START")
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        Push("COMBAT", "END")
        return
    end
    if event == "PLAYER_TARGET_CHANGED" then
        local exists, name, guid, mark = ReadUnitTargetInfo()
        if not exists then
            Push("TARGET", "cleared")
        else
            Push("TARGET", string.format("%s guid=%s mark=%s debuffs=[%s]",
                name, guid, mark, TargetDebuffSummary(mark)))
        end
        return
    end
    if event == "UNIT_SPELLCAST_SENT" then
        local unit, targetName, castGUID, spellId = ...
        if unit ~= "player" then return end
        local id = ns.V and ns.V(spellId) or spellId
        local resGuid = ns.state and ns.state.lastCastTarget and ns.state.lastCastTarget.guid
        local cid = IsSecret(castGUID) and "<secret>" or tostring(castGUID or "")
        if #cid > 16 then cid = cid:sub(-12) end
        Push("SENT", string.format("%s(%s) rawTgt=%s resolvedGuid=%s cid=%s",
            SpellLabel(id), SafeVal(id), SafeVal(targetName), SafeVal(resGuid), cid))
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit = ...
        if unit ~= "player" then return end
        local rawSpell = select(2, ...)
        local spellId = (ns.CastSpellId and ns.CastSpellId(rawSpell)) or (ns.V and ns.V(select(3, ...)))
        local key = spellId and SpellLabel(spellId) or "?"
        local now = Now()
        if type(spellId) == "number" then TrackRecentCast(spellId, key, now) end
        local tgtGuid = (ns.state and ns.state.lastCastTarget and ns.state.lastCastTarget.guid)
            or (ns.UnitMark and ns.UnitMark("target"))
        local deb
        if key ~= "?" then
            local norm = ns.Norm and ns.Norm(key)
            local row = tgtGuid and norm and ns.state and ns.state.debuffUntil
                and ns.state.debuffUntil[tgtGuid .. ":" .. norm]
            local untilAt = type(row) == "number" and row or (type(row) == "table" and row.untilAt or nil)
            if untilAt then
                local rem = untilAt - now
                deb = rem > 0 and rem or 0
            elseif ns.DebuffRemain then
                deb = ns.DebuffRemain(key, "target")
            end
        end
        Push("CAST", string.format("%s(%s) tgt=%s cd=[%s] debuff=%s",
            key, SafeVal(spellId), SafeVal(tgtGuid), DescribeCooldown(spellId, key), SafeVal(deb)))
        return
    end
    if event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_FAILED_QUIET" then
        local unit, _, spellId = ...
        if unit ~= "player" then return end
        local id = ns.V and ns.V(spellId) or spellId
        Push("FAIL", string.format("%s(%s) %s", SpellLabel(id), SafeVal(id), event))
        return
    end
    if event == "SPELL_UPDATE_COOLDOWN" then
        local now = Now()
        local hasFresh = #recentCasts > 0 and (now - recentCasts[#recentCasts].at) <= 0.4
        if not hasFresh and now - lastCdCheckAt < 0.15 then return end
        lastCdCheckAt = now
        if #recentCasts == 0 then return end
        local parts = {}
        local startIdx = math.max(1, #recentCasts - 3)
        for i = startIdx, #recentCasts do
            local c = recentCasts[i]
            parts[#parts + 1] = string.format("%s{%s}", c.key or SpellLabel(c.id), DescribeCooldown(c.id, c.key))
        end
        local sig = table.concat(parts, "; ")
        if sig ~= lastCdSig then
            lastCdSig = sig
            Push("CD_UPD", sig)
        end
        return
    end
    if event == "UNIT_COMBAT" then
        local unit, action, _, amount = ...
        if unit == "player" or unit == "target" then
            Push("UCOMBAT", string.format("%s %s %s", tostring(unit), SafeVal(action), SafeVal(amount)))
        end
    end
end

traceFrame:SetScript("OnEvent", OnTraceEvent)

local function RegisterTraceEvents()
    traceFrame:UnregisterAllEvents()
    local globalEvents = {
        "PLAYER_REGEN_DISABLED",
        "PLAYER_REGEN_ENABLED",
        "PLAYER_TARGET_CHANGED",
        "SPELL_UPDATE_COOLDOWN",
    }
    for i = 1, #globalEvents do
        pcall(traceFrame.RegisterEvent, traceFrame, globalEvents[i])
    end
    if traceFrame.RegisterUnitEvent then
        pcall(traceFrame.RegisterUnitEvent, traceFrame, "UNIT_COMBAT", "player", "target")
        local playerEvents = {
            "UNIT_SPELLCAST_SENT",
            "UNIT_SPELLCAST_SUCCEEDED",
            "UNIT_SPELLCAST_FAILED",
            "UNIT_SPELLCAST_FAILED_QUIET",
        }
        for i = 1, #playerEvents do
            pcall(traceFrame.RegisterUnitEvent, traceFrame, playerEvents[i], "player")
        end
    else
        local unitFallback = {
            "UNIT_COMBAT",
            "UNIT_SPELLCAST_SENT",
            "UNIT_SPELLCAST_SUCCEEDED",
            "UNIT_SPELLCAST_FAILED",
            "UNIT_SPELLCAST_FAILED_QUIET",
        }
        for i = 1, #unitFallback do
            pcall(traceFrame.RegisterEvent, traceFrame, unitFallback[i])
        end
    end
end

function ns.DebugTick(first, second, ctx, grid)
    if not active then return end
    local now = Now()
    lastSnap = { first = first, second = second, ctx = ctx, grid = grid, at = now }

    local tgtMark = (ctx and ctx.enemy and ns.UnitMark and ns.UnitMark("target")) or "-"
    local topName = first and first.name or "-"
    local topReason = (first and first.reason) or (first and "main") or "-"
    local secName = second and second.name or "-"

    local botKeys = {}
    local botDesc = {}
    local bot = grid and grid.bottom or {}
    for i = 1, #bot do
        local item = bot[i]
        local ktag = item.isDot and "dot" or "cd"
        botKeys[#botKeys + 1] = SafeVal(item.name) .. ":" .. ktag
        botDesc[#botDesc + 1] = string.format("%s:%.1f(%s)", SafeVal(item.name), BottomRemain(item, now), ktag)
    end

    local sig = table.concat({
        SafeVal(topName), SafeVal(topReason), SafeVal(secName), SafeVal(tgtMark), table.concat(botKeys, ",")
    }, "|")
    if sig == lastPickSig then return end
    lastPickSig = sig

    local msg = string.format("top=%s(%s) next2=%s tgt=%s bot=[%s]",
        SafeVal(topName), SafeVal(topReason), SafeVal(secName), SafeVal(tgtMark), table.concat(botDesc, ", "))

    if first then
        local recent = WasRecentlyCast(first.spellId, first.name, now)
        if recent then
            local deb = (first.name and ns.DebuffRemain) and ns.DebuffRemain(first.name, "target") or nil
            msg = msg .. string.format(" [post-cast cd=(%s) debuff=%s]",
                DescribeCooldown(first.spellId or recent.id, first.name or recent.key), SafeVal(deb))
        end
    end
    Push("PICK", msg)
end

function ns.DebugMark(note)
    if not active then
        ns.Print("Debug mode is off. Enable Debug mode in Settings -> HUD or run /rhe debug.")
        return false
    end
    markCount = markCount + 1
    local label = "#" .. tostring(markCount)
    if type(note) == "string" and note ~= "" then label = label .. " (" .. note .. ")" end
    Push("MARK", label .. "\n" .. BuildFullSnapshot())

    if markFlash then
        markFlash:SetColorTexture(0.15, 0.85, 0.35, 0.5)
        markFlash:Show()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.6, function()
                if markFlash then markFlash:Hide() end
            end)
        else
            markFlash:Hide()
        end
    end
    ns.Print("Debug mark #" .. markCount .. " recorded (" .. #entries .. " events).")
    if reportFrame and reportFrame:IsShown() then ns.RefreshDebugReport() end
    return true
end

function ns.FormatDebugReport()
    local now = Now()
    Prune(now)
    local mins = tonumber(ns.Setting and ns.Setting("debugMinutes")) or 3
    local class = ns.Class and ns.Class() or "?"
    local slot = ns.ActiveSpecSlot and ns.ActiveSpecSlot() or "?"
    local rot = ns.ActiveRotationLabel and ns.ActiveRotationLabel() or "?"
    local buildVer = (type(GetBuildInfo) == "function" and select(1, GetBuildInfo())) or "?"
    local lines = {
        "=== RotationHelperEvolve Debug Report ===",
        string.format("Client: %s | Window: %dm | Events: %d | Marks: %d", tostring(buildVer), mins, #entries, markCount),
        string.format("Player: %s | Spec: %s | Rotation: %s",
            tostring(class), tostring(slot), tostring(rot)),
        "",
    }
    for i = 1, #entries do
        local e = entries[i]
        local rel = e.t - sessionStart
        if e.tag == "MARK" then
            local head, body = e.msg:match("^([^\n]+)\n(.*)$")
            lines[#lines + 1] = string.format("--- [+%.2fs] *** MARK %s *** ---", rel, head or e.msg)
            if body and body ~= "" then lines[#lines + 1] = body end
        else
            lines[#lines + 1] = string.format("[+%.2fs] %-7s %s", rel, e.tag, e.msg)
        end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "--- Current State ---"
    lines[#lines + 1] = BuildFullSnapshot()
    return table.concat(lines, "\n")
end

function ns.SaveDebugReport()
    local text = ns.FormatDebugReport()
    if ns.db then
        ns.db.lastDebugReport = {
            savedAt = type(date) == "function" and date("%Y-%m-%d %H:%M:%S") or tostring(Now()),
            events = #entries,
            marks = markCount,
            text = text,
        }
    end
    ns.Print("Debug report saved to SavedVariables (" .. #entries .. " events, " .. markCount .. " marks).")
    return text
end

function ns.ClearDebugTrace()
    entries = {}
    markCount = 0
    lastPickSig = nil
    lastCdSig = nil
    recentCasts = {}
    sessionStart = Now()
    ns.Print("Debug trace cleared.")
    if reportFrame and reportFrame:IsShown() then ns.RefreshDebugReport() end
end

local function RefreshSummaryLine()
    if not reportSummary then return end
    local mins = tonumber(ns.Setting and ns.Setting("debugMinutes")) or 3
    reportSummary:SetText(string.format("Window: %dm  |  Events: %d  |  Marks: %d  |  Select & Ctrl+C to copy",
        mins, #entries, markCount))
end

function ns.RefreshDebugReport()
    if not reportBox then return end
    RefreshSummaryLine()
    reportBox:SetText(ns.FormatDebugReport())
    reportBox:HighlightText()
    reportBox:SetFocus()
end

local function Escape(name)
    if not UISpecialFrames then return end
    for i = 1, #UISpecialFrames do
        if UISpecialFrames[i] == name then return end
    end
    UISpecialFrames[#UISpecialFrames + 1] = name
end

local function MakeActionBtn(parent, label, width, click)
    if ns.UINativeButton then return ns.UINativeButton(parent, label, width, 22, click) end
    local b = ns.UIButton(parent, label, width, click)
    b:SetHeight(22)
    return b
end

local function EnsureReportWindow()
    if reportFrame then return reportFrame end
    local frame = CreateFrame("Frame", "RotationHelperEvolveDebugReport", UIParent, "BackdropTemplate")
    frame:SetSize(680, 460)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(630)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    ns.UIBackdrop(frame)
    frame:Hide()
    Escape("RotationHelperEvolveDebugReport")
    ns.UITitle(frame, "Debug Report")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("CENTER", frame, "TOPRIGHT", -16, -15)
    close:SetScript("OnClick", function() frame:Hide() end)

    reportSummary = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    reportSummary:SetPoint("TOPLEFT", 18, -42)
    reportSummary:SetPoint("TOPRIGHT", -18, -42)
    reportSummary:SetJustifyH("LEFT")

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -62)
    scroll:SetPoint("BOTTOMRIGHT", -32, 44)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    box:SetWidth(614)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(box)
    reportBox = box

    local refreshBtn = MakeActionBtn(frame, "Refresh", 90, function() ns.RefreshDebugReport() end)
    refreshBtn:SetPoint("BOTTOMLEFT", 16, 12)

    local saveBtn = MakeActionBtn(frame, "Save", 90, function() ns.SaveDebugReport() end)
    saveBtn:SetPoint("LEFT", refreshBtn, "RIGHT", 6, 0)

    local clearBtn = MakeActionBtn(frame, "Clear", 90, function() ns.ClearDebugTrace() end)
    clearBtn:SetPoint("LEFT", saveBtn, "RIGHT", 6, 0)

    local closeBtn = MakeActionBtn(frame, "Close", 90, function() frame:Hide() end)
    closeBtn:SetPoint("BOTTOMRIGHT", -16, 12)

    reportFrame = frame
    return frame
end

function ns.ShowDebugReport()
    EnsureReportWindow()
    reportFrame:Show()
    ns.RefreshDebugReport()
end

local function SaveDockPosition(dock)
    local point, _, relativePoint, x, y = dock:GetPoint(1)
    if ns.SetSetting then
        ns.SetSetting("debugPoint", {
            point or "CENTER",
            relativePoint or "CENTER",
            math.floor((x or 0) + 0.5),
            math.floor((y or 0) + 0.5),
        })
    end
end

local function MakeDockButton(dock, label, iconPath, tipTitle, tipBody, onClick)
    local btn = CreateFrame("Button", nil, dock)
    btn:SetSize(46, 46)
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", function() dock:StartMoving() end)
    btn:SetScript("OnDragStop", function()
        dock:StopMovingOrSizing()
        SaveDockPosition(dock)
    end)

    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(btn)
    border:SetColorTexture(0.32, 0.27, 0.16, 0.95)

    local tex = btn:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 1, -1)
    tex:SetPoint("BOTTOMRIGHT", -1, 1)
    tex:SetTexture(iconPath)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local band = btn:CreateTexture(nil, "OVERLAY")
    band:SetPoint("BOTTOMLEFT", 1, 1)
    band:SetPoint("BOTTOMRIGHT", -1, 1)
    band:SetHeight(14)
    band:SetColorTexture(0, 0, 0, 0.72)

    local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER", band, "CENTER", 0, 0)
    local font, size = text:GetFont()
    if font then text:SetFont(font, math.min(size or 10, 10), "OUTLINE") end
    text:SetText(label)

    btn:SetScript("OnClick", onClick)
    btn:SetScript("OnEnter", function(self)
        border:SetColorTexture(1, 0.82, 0.25, 1)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(tipTitle, 1, 0.82, 0.25)
        GameTooltip:AddLine(tipBody, 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine(string.format("Buffer: %d events · %d marks. Drag to move.", #entries, markCount), 0.65, 0.65, 0.65)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        border:SetColorTexture(0.32, 0.27, 0.16, 0.95)
        if GameTooltip then GameTooltip:Hide() end
    end)
    return btn
end

local function EnsureDock()
    if dockFrame then return dockFrame end
    local dock = CreateFrame("Frame", "RotationHelperEvolveDebugDock", UIParent, "BackdropTemplate")
    dock:SetSize(104, 54)
    dock:SetFrameStrata("MEDIUM")
    dock:SetClampedToScreen(true)
    dock:SetMovable(true)
    dock:EnableMouse(true)
    dock:RegisterForDrag("LeftButton")
    dock:SetScript("OnDragStart", function(self) self:StartMoving() end)
    dock:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveDockPosition(self)
    end)
    if dock.SetBackdrop then
        dock:SetBackdrop(DOCK_BACKDROP)
        dock:SetBackdropColor(0.06, 0.06, 0.08, 0.88)
        dock:SetBackdropBorderColor(0.72, 0.56, 0.24, 0.85)
    end

    local pos = ns.Setting and ns.Setting("debugPoint")
    if type(pos) == "table" and pos[1] then
        dock:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 140)
    else
        dock:SetPoint("CENTER", UIParent, "CENTER", 0, 140)
    end

    local markBtn = MakeDockButton(dock, "Mark", "Interface\\Icons\\Ability_Hunter_SniperShot",
        "Debug Mark", "Click to stamp a combat mark and full state snapshot (target, CDs, DoTs, HUD).",
        function() ns.DebugMark() end)
    markBtn:SetPoint("TOPLEFT", dock, "TOPLEFT", 4, -4)

    markFlash = markBtn:CreateTexture(nil, "OVERLAY")
    markFlash:SetAllPoints(markBtn)
    markFlash:Hide()

    local reportBtn = MakeDockButton(dock, "Report", "Interface\\Icons\\INV_Misc_Note_01",
        "Debug Report", "Click to open the copyable combat trace & state report window.",
        function() ns.ShowDebugReport() end)
    reportBtn:SetPoint("LEFT", markBtn, "RIGHT", 4, 0)

    dock:Hide()
    dockFrame = dock
    return dock
end

function ns.ApplyDebugMode()
    local want = ns.Setting and ns.Setting("debugMode") == true
    if want then
        if not active then
            active = true
            sessionStart = Now()
            entries = {}
            markCount = 0
            lastPickSig = nil
            lastCdSig = nil
            recentCasts = {}
            RegisterTraceEvents()
            Push("DEBUG", "recording enabled")
        end
        local dock = EnsureDock()
        dock:Show()
    else
        active = false
        traceFrame:UnregisterAllEvents()
        if dockFrame then dockFrame:Hide() end
    end
end
