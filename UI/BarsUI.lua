local _, ns = ...

-- Evolve 2-row centered icon HUD:
--   Row 1 ("Now"):    Situational alerts (Interrupt, Shield, Dispel, Root) far-left
--                     with aggressive pulse/glow, then #1 rotation pick, #2, Stance, Also.
--   Row 2 ("CD/DoT"): Active Cooldowns & DoTs sorted left-to-right by shortest time,
--                     with dark curtain + rising horizontal line from bottom to top
--                     and progressive opacity toward 100% ready.
-- Both rows share the exact same vertical center axis, slide smoothly into place,
-- and fade in/out crisply.

local PAD = 6
local GAP = 10
local CAPTION_H = 22
local KEY_REFRESH = 2
local MOVE_SPEED = 15
local FADE_SPEED = 16
local HUD_FADE_IN = 4.5
local HUD_FADE_OUT = 1.5
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local DEFAULT_COLOR = { 1, 0.78, 0.18 }
local activeKeys = {}

local function SortDemoBottom(a, b)
    return a.cdLeft < b.cdLeft
end

local frame
local hudBg
local dragBorders = {}
local caption
local dragHint
local gridOverlay
local gridCenterV
local gridCenterH
local snapVLine
local snapHLine
local gridPoolV = {}
local gridPoolH = {}
local gridKey
local dragging = false
local tiles = {}
local previewUntil
local shown = false
local fadingOut = false
local frameAlpha = 0
local lastLayoutKey
local textureStale = false

local function HudConfig()
    local nowSize = math.floor(tonumber(ns.Setting("nowIconSize")) or 52)
    if nowSize < 32 then nowSize = 32 elseif nowSize > 72 then nowSize = 72 end
    local cdSize = math.floor(tonumber(ns.Setting("cdIconSize")) or 44)
    if cdSize < 28 then cdSize = 28 elseif cdSize > 64 then cdSize = 64 end
    local cdCount = math.floor(tonumber(ns.Setting("barCount")) or 5)
    if cdCount < 3 then cdCount = 3 elseif cdCount > 7 then cdCount = 7 end
    local keyCenter = ns.Setting("barsKeyPos") == "center"
    local minAlpha = tonumber(ns.Setting("barsMinAlpha"))
    if not minAlpha then minAlpha = 0.30 end
    if minAlpha < 0.1 then minAlpha = 0.1 elseif minAlpha > 1 then minAlpha = 1 end
    local bgAlpha = tonumber(ns.Setting("barsBgAlpha"))
    if bgAlpha == nil then bgAlpha = 0 end
    if bgAlpha < 0 then bgAlpha = 0 elseif bgAlpha > 0.9 then bgAlpha = 0.9 end
    local gridStep = math.floor(tonumber(ns.Setting("barsGridStep")) or 32)
    if gridStep < 0 then gridStep = 0 elseif gridStep > 64 then gridStep = 64 end
    return nowSize, cdSize, cdCount, keyCenter, minAlpha, bgAlpha, gridStep
end

local function SnapCoord(raw, step)
    if not raw then return 0 end
    if not step or step <= 0 or (IsShiftKeyDown and IsShiftKeyDown()) then
        return math.floor(raw + 0.5)
    end
    local centerThresh = math.max(10, step * 0.45)
    if math.abs(raw) <= centerThresh then return 0 end
    return math.floor(raw / step + 0.5) * step
end

local function HideGrid()
    if snapVLine then snapVLine:Hide() end
    if snapHLine then snapHLine:Hide() end
    if gridOverlay then gridOverlay:Hide() end
end

local function EnsureGrid(step)
    if not step or step <= 0 then
        HideGrid()
        return
    end
    if not gridOverlay then
        gridOverlay = CreateFrame("Frame", nil, UIParent)
        gridOverlay:SetAllPoints(UIParent)
        gridOverlay:SetFrameStrata("LOW")
        gridOverlay:EnableMouse(false)

        gridCenterV = gridOverlay:CreateTexture(nil, "ARTWORK", nil, 1)
        gridCenterV:SetWidth(2)
        gridCenterV:SetPoint("TOP", gridOverlay, "TOP", 0, 0)
        gridCenterV:SetPoint("BOTTOM", gridOverlay, "BOTTOM", 0, 0)
        gridCenterV:SetColorTexture(1, 0.82, 0.25, 0.45)

        gridCenterH = gridOverlay:CreateTexture(nil, "ARTWORK", nil, 1)
        gridCenterH:SetHeight(2)
        gridCenterH:SetPoint("LEFT", gridOverlay, "LEFT", 0, 0)
        gridCenterH:SetPoint("RIGHT", gridOverlay, "RIGHT", 0, 0)
        gridCenterH:SetColorTexture(1, 0.82, 0.25, 0.45)

        snapVLine = gridOverlay:CreateTexture(nil, "OVERLAY", nil, 2)
        snapVLine:SetWidth(2)
        snapVLine:SetColorTexture(0.4, 0.92, 1, 0.85)
        snapVLine:Hide()

        snapHLine = gridOverlay:CreateTexture(nil, "OVERLAY", nil, 2)
        snapHLine:SetHeight(2)
        snapHLine:SetColorTexture(0.4, 0.92, 1, 0.85)
        snapHLine:Hide()
    end

    local uw = math.floor((UIParent:GetWidth() or 1280) + 0.5)
    local uh = math.floor((UIParent:GetHeight() or 720) + 0.5)
    local key = step .. ":" .. uw .. ":" .. uh
    if gridKey == key then return end
    gridKey = key

    local halfW = uw * 0.5
    local countV = math.floor(halfW / step)
    local idxV = 0
    for k = 1, countV do
        local offset = k * step
        for sign = -1, 1, 2 do
            idxV = idxV + 1
            local tex = gridPoolV[idxV]
            if not tex then
                tex = gridOverlay:CreateTexture(nil, "BACKGROUND")
                tex:SetWidth(1)
                tex:SetColorTexture(0.75, 0.85, 1, 0.12)
                gridPoolV[idxV] = tex
            end
            tex:ClearAllPoints()
            tex:SetPoint("TOP", gridOverlay, "TOP", sign * offset, 0)
            tex:SetPoint("BOTTOM", gridOverlay, "BOTTOM", sign * offset, 0)
            tex:Show()
        end
    end
    for i = idxV + 1, #gridPoolV do gridPoolV[i]:Hide() end

    local halfH = uh * 0.5
    local countH = math.floor(halfH / step)
    local idxH = 0
    for k = 1, countH do
        local offset = k * step
        for sign = -1, 1, 2 do
            idxH = idxH + 1
            local tex = gridPoolH[idxH]
            if not tex then
                tex = gridOverlay:CreateTexture(nil, "BACKGROUND")
                tex:SetHeight(1)
                tex:SetColorTexture(0.75, 0.85, 1, 0.12)
                gridPoolH[idxH] = tex
            end
            tex:ClearAllPoints()
            tex:SetPoint("LEFT", gridOverlay, "LEFT", 0, sign * offset)
            tex:SetPoint("RIGHT", gridOverlay, "RIGHT", 0, sign * offset)
            tex:Show()
        end
    end
    for i = idxH + 1, #gridPoolH do gridPoolH[i]:Hide() end
end

local function Place()
    if not frame then return end
    local point = ns.Setting("barsPoint")
    local x, y = 0, -160
    if type(point) == "table" and point[1] == "CENTER" and point[2] == "CENTER" then
        x = tonumber(point[3]) or 0
        y = tonumber(point[4]) or -160
    end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

local function CenteredX(index, count, size, gap)
    local total = count * size + math.max(0, count - 1) * gap
    return -(total / 2) + (index - 1) * (size + gap) + (size / 2)
end

local function FormatTime(remain)
    if not remain or remain <= 0.05 then return "" end
    if remain >= 10 then return string.format("%ds", math.floor(remain + 0.5)) end
    return string.format("%.1fs", remain)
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

local function ItemKey(item)
    if item.macro and item.macro ~= "" then return "m:" .. item.macro end
    if item.spellId then return "s:" .. tostring(item.spellId) end
    return "n:" .. tostring(item.name or item.key or item.icon or "")
end

local function ApplyOutline(fs, size)
    if not fs or not fs.GetFont then return end
    local font, cur = fs:GetFont()
    if font then
        pcall(fs.SetFont, fs, font, size or cur or 12, "OUTLINE")
    end
end

local function PaintTex(texture, color)
    if texture and texture.SetVertexColor then
        texture:SetVertexColor(color[1], color[2], color[3])
    end
    if texture and texture.SetDesaturated then
        pcall(texture.SetDesaturated, texture, true)
    end
end

local function StopAnim(anim)
    if anim and anim.Stop then pcall(anim.Stop, anim) end
end

local function MakeTileGlow(parent)
    local proc
    local ok, pframe = ns.Call(CreateFrame, "Frame", nil, parent, "ActionButtonSpellAlertTemplate")
    if ok and type(pframe) == "table" and (pframe.ProcStartAnim or pframe.ProcLoop) then
        pframe:SetFrameLevel((parent:GetFrameLevel() or 1) + 4)
        pframe:SetPoint("CENTER", parent, "CENTER", 0, 0)
        pframe:EnableMouse(false)
        pframe:Hide()
        proc = pframe
    elseif ok and type(pframe) == "table" then
        pframe:Hide()
    end

    local fb = CreateFrame("Frame", nil, parent)
    fb:SetFrameLevel((parent:GetFrameLevel() or 1) + 4)
    fb:SetPoint("CENTER", parent, "CENTER", 0, 0)
    fb:EnableMouse(false)
    local fbTex = fb:CreateTexture(nil, "OVERLAY")
    fbTex:SetAllPoints(fb)
    fbTex:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    fbTex:SetBlendMode("ADD")
    fb.texture = fbTex
    fb:Hide()

    local urgentRing = CreateFrame("Frame", nil, parent)
    urgentRing:SetFrameLevel((parent:GetFrameLevel() or 1) + 5)
    urgentRing:SetPoint("CENTER", parent, "CENTER", 0, 0)
    urgentRing:EnableMouse(false)
    local uTex = urgentRing:CreateTexture(nil, "OVERLAY")
    uTex:SetAllPoints(urgentRing)
    uTex:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    uTex:SetBlendMode("ADD")
    urgentRing.texture = uTex
    urgentRing:Hide()

    return proc, fb, urgentRing
end

local function SetTileGlow(tile, mode, color, side)
    if mode ~= "urgent" and tile.urgentRing then
        tile.urgentRing:Hide()
    end
    if mode == "none" or not mode then
        if tile.glowMode ~= "none" then
            if tile.glowProc then
                StopAnim(tile.glowProc.ProcStartAnim)
                StopAnim(tile.glowProc.ProcLoop)
                tile.glowProc:Hide()
            end
            if tile.glowFallback then tile.glowFallback:Hide() end
            tile.glowMode = "none"
            tile.glowColor = nil
        end
        return
    end

    local sizeMult = mode == "urgent" and 1.78 or 1.52
    if tile.lastGlowSide ~= side or tile.lastGlowSizeMode ~= mode then
        tile.lastGlowSide = side
        tile.lastGlowSizeMode = mode
        if tile.glowProc then tile.glowProc:SetSize(side * sizeMult, side * sizeMult) end
        if tile.glowFallback then tile.glowFallback:SetSize(side * (sizeMult + 0.12), side * (sizeMult + 0.12)) end
        if tile.urgentRing then tile.urgentRing:SetSize(side * 1.9, side * 1.9) end
    end

    if mode == "urgent" and tile.urgentRing then
        PaintTex(tile.urgentRing.texture, color)
        tile.urgentRing:Show()
    end

    if tile.glowMode == mode and tile.glowColor == color and tile.glowSide == side then return end
    tile.glowMode = mode
    tile.glowColor = color
    tile.glowSide = side

    if tile.glowProc then
        PaintTex(tile.glowProc.ProcStartFlipbook, color)
        PaintTex(tile.glowProc.ProcLoopFlipbook, color)
        tile.glowProc:Show()
        if tile.glowProc.ProcStartAnim and tile.glowProc.ProcStartAnim.Play then
            pcall(tile.glowProc.ProcStartAnim.Play, tile.glowProc.ProcStartAnim)
        elseif tile.glowProc.ProcLoop and tile.glowProc.ProcLoop.Play then
            pcall(tile.glowProc.ProcLoop.Play, tile.glowProc.ProcLoop)
        end
        if tile.glowFallback then tile.glowFallback:Hide() end
        return
    end
    if tile.glowFallback then
        PaintTex(tile.glowFallback.texture, color)
        tile.glowFallback:Show()
        tile.glowFallback:SetAlpha(0.92)
    end
end

local function CreateTile(key)
    local secretMask = CreateFrame("Frame", nil, frame)
    secretMask:SetAllPoints(frame)
    secretMask:SetFrameLevel(frame:GetFrameLevel() + 1)
    secretMask:EnableMouse(false)
    secretMask:SetAlpha(1)

    local tile = CreateFrame("Frame", nil, secretMask)
    tile:SetFrameLevel(frame:GetFrameLevel() + 2)

    local content = CreateFrame("Frame", nil, tile)
    content:SetPoint("CENTER", tile, "CENTER", 0, 0)
    content:SetFrameLevel(tile:GetFrameLevel() + 1)

    local shadow = content:CreateTexture(nil, "BACKGROUND", nil, 0)
    shadow:SetPoint("TOPLEFT", -3, 3)
    shadow:SetPoint("BOTTOMRIGHT", 3, -3)
    shadow:SetColorTexture(0, 0, 0, 0.6)

    local border = content:CreateTexture(nil, "BACKGROUND", nil, 1)
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(0.9, 0.75, 0.3, 1)

    local innerBg = content:CreateTexture(nil, "BACKGROUND", nil, 2)
    innerBg:SetAllPoints(content)
    innerBg:SetColorTexture(0.03, 0.035, 0.05, 1)

    local icon = content:CreateTexture(nil, "ARTWORK", nil, 0)
    icon:SetAllPoints(content)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local bevel = content:CreateTexture(nil, "ARTWORK", nil, 1)
    bevel:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    bevel:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 0)
    bevel:SetHeight(1)
    bevel:SetColorTexture(1, 1, 1, 0.22)

    -- Top-down dark curtain & rising horizontal line for cooldown / DoT progress.
    local curtain = content:CreateTexture(nil, "ARTWORK", nil, 2)
    curtain:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    curtain:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 0)
    curtain:SetColorTexture(0.04, 0.05, 0.08, 0.76)
    curtain:Hide()

    local lineGlow = content:CreateTexture(nil, "OVERLAY", nil, 0)
    lineGlow:SetPoint("LEFT", curtain, "BOTTOMLEFT", 0, 0)
    lineGlow:SetPoint("RIGHT", curtain, "BOTTOMRIGHT", 0, 0)
    lineGlow:SetHeight(6)
    lineGlow:SetBlendMode("ADD")
    lineGlow:Hide()

    local line = content:CreateTexture(nil, "OVERLAY", nil, 1)
    line:SetPoint("LEFT", curtain, "BOTTOMLEFT", 0, 0)
    line:SetPoint("RIGHT", curtain, "BOTTOMRIGHT", 0, 0)
    line:SetHeight(2)
    line:Hide()

    local dotBarBg = content:CreateTexture(nil, "OVERLAY", nil, 0)
    dotBarBg:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    dotBarBg:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 0)
    dotBarBg:SetHeight(3)
    dotBarBg:SetColorTexture(0, 0, 0, 0.70)
    dotBarBg:Hide()

    local dotBarFill = content:CreateTexture(nil, "OVERLAY", nil, 1)
    dotBarFill:SetPoint("TOPLEFT", dotBarBg, "TOPLEFT", 0, 0)
    dotBarFill:SetHeight(3)
    dotBarFill:SetWidth(1)
    dotBarFill:Hide()

    local gcdClock = CreateFrame("Cooldown", nil, content, "CooldownFrameTemplate")
    gcdClock:SetAllPoints(content)
    gcdClock:SetFrameLevel(content:GetFrameLevel() + 1)
    if gcdClock.SetDrawSwipe then gcdClock:SetDrawSwipe(true) end
    if gcdClock.SetDrawEdge then gcdClock:SetDrawEdge(true) end
    if gcdClock.SetDrawBling then gcdClock:SetDrawBling(false) end
    if gcdClock.SetSwipeColor then gcdClock:SetSwipeColor(0, 0, 0, 0.52) end
    if gcdClock.SetHideCountdownNumbers then gcdClock:SetHideCountdownNumbers(true) end
    gcdClock.noCooldownCount = true
    gcdClock:EnableMouse(false)
    gcdClock:Hide()

    local overlayLayer = CreateFrame("Frame", nil, content)
    overlayLayer:SetAllPoints(content)
    overlayLayer:SetFrameLevel(content:GetFrameLevel() + 3)

    local timeLayer = CreateFrame("Frame", nil, tile)
    timeLayer:SetAllPoints(tile)
    timeLayer:SetFrameLevel(overlayLayer:GetFrameLevel() + 1)

    local timeText = timeLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    timeText:SetPoint("TOP", timeLayer, "TOP", 0, -5)
    timeText:SetJustifyH("CENTER")
    ApplyOutline(timeText, 12)

    -- Prominent centered keybind pill.
    local keyPill = CreateFrame("Frame", nil, overlayLayer, "BackdropTemplate")
    keyPill:SetFrameLevel(overlayLayer:GetFrameLevel() + 2)
    keyPill:SetHeight(15)
    if keyPill.SetBackdrop then
        pcall(keyPill.SetBackdrop, keyPill, {
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            tile = false, edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        pcall(keyPill.SetBackdropColor, keyPill, 0.03, 0.04, 0.07, 0.88)
        pcall(keyPill.SetBackdropBorderColor, keyPill, 1, 1, 1, 0.28)
    end
    local keyText = keyPill:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    keyText:SetPoint("CENTER", keyPill, "CENTER", 0, 0)
    keyText:SetJustifyH("CENTER")
    keyText:SetTextColor(1, 1, 1)
    ApplyOutline(keyText, 12)
    keyPill:Hide()

    local proc, fb, urgentRing = MakeTileGlow(content)

    local queuedGlow = CreateFrame("Frame", nil, content)
    queuedGlow:SetFrameLevel(content:GetFrameLevel() + 4)
    queuedGlow:SetPoint("CENTER", content, "CENTER", 0, 0)
    queuedGlow:EnableMouse(false)
    local qTex = queuedGlow:CreateTexture(nil, "OVERLAY")
    qTex:SetAllPoints(queuedGlow)
    qTex:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    qTex:SetBlendMode("ADD")
    PaintTex(qTex, { 0.20, 0.95, 0.65 })
    queuedGlow:Hide()

    local queuedTag = overlayLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    queuedTag:SetPoint("TOP", overlayLayer, "TOP", 0, -3)
    queuedTag:SetJustifyH("CENTER")
    queuedTag:SetText("NEXT")
    queuedTag:SetTextColor(0.30, 1.0, 0.72)
    ApplyOutline(queuedTag, 9)
    queuedTag:Hide()

    tile.key = key
    tile.secretMask = secretMask
    tile.secretMasked = false
    tile.content = content
    tile.border = border
    tile.icon = icon
    tile.curtain = curtain
    tile.lineGlow = lineGlow
    tile.line = line
    tile.dotBarBg = dotBarBg
    tile.dotBarFill = dotBarFill
    tile.gcdClock = gcdClock
    tile.gcdActive = false
    tile.timeText = timeText
    tile.keyPill = keyPill
    tile.keyText = keyText
    tile.glowProc = proc
    tile.glowFallback = fb
    tile.urgentRing = urgentRing
    tile.queuedGlow = queuedGlow
    tile.queuedTag = queuedTag
    tile.glowMode = "none"
    tile.x, tile.tx = 0, 0
    tile.y, tile.ty = PAD, PAD
    tile.side, tile.tside = 48, 48
    tile.vis, tile.tvis = 0, 1
    tile.cdAlpha = 1
    tile.alive = true
    tile.mode = "top"
    tile.lastSide = nil
    tile.lastX = nil
    tile.lastY = nil
    tile.lastVis = nil
    tile.lastCdAlpha = nil
    tile.lastKeyMode = nil
    tile.paintState = nil
    tile.paintR, tile.paintG, tile.paintB = nil, nil, nil
    tile.barMode = "none"
    tile.lastBarLen = nil
    tile.scaledUrgent = false
    tile.cachedQueued = false
    tile.cachedOor = false
    tile.lastApiCheckAt = 0
    tile.lastGlowSide = nil
    tile.lastGlowSizeMode = nil
    tile:Hide()
    tiles[#tiles + 1] = tile
    return tile
end

local function FindTile(key)
    for i = 1, #tiles do
        if tiles[i].key == key then return tiles[i] end
    end
    return nil
end

local function ApplyTileGeometry(tile)
    local side = tile.side
    if tile.lastSide ~= side then
        tile.lastSide = side
        tile:SetSize(side, side)
        tile.content:SetSize(side, side)
    end
    if tile.lastX ~= tile.x or tile.lastY ~= tile.y then
        tile.lastX = tile.x
        tile.lastY = tile.y
        tile:ClearAllPoints()
        tile:SetPoint("TOP", frame, "TOP", tile.x, -tile.y)
    end
    if tile.lastVis ~= tile.vis then
        tile.lastVis = tile.vis
        tile:SetAlpha(tile.vis)
    end
    if tile.lastCdAlpha ~= tile.cdAlpha then
        tile.lastCdAlpha = tile.cdAlpha
        tile.content:SetAlpha(tile.cdAlpha)
    end
end

local function ClearTileGcd(tile)
    if tile.gcdClock and tile.gcdActive then
        pcall(tile.gcdClock.Clear, tile.gcdClock)
        tile.gcdClock:Hide()
    end
    tile.gcdActive = false
    tile.gcdStart = nil
    tile.gcdDur = nil
    tile.gcdSeq = nil
end

local function HideTileQueued(tile)
    if tile.queuedGlow then tile.queuedGlow:Hide() end
    if tile.queuedTag then tile.queuedTag:Hide() end
end

local function UpdateTileGcd(tile, now)
    if not tile.gcdClock or tile.mode ~= "top" or tile.offGcd or tile.isDemo or not ns.GcdInfo then
        ClearTileGcd(tile)
        return
    end
    local start, dur, rawS, rawD, seq = ns.GcdInfo()
    if rawS ~= nil and rawD ~= nil then
        if not tile.gcdActive or tile.gcdSeq ~= seq then
            tile.gcdClock:Show()
            local ok = pcall(tile.gcdClock.SetCooldown, tile.gcdClock, rawS, rawD)
            if ok then
                tile.gcdActive = true
                tile.gcdSeq = seq
                tile.gcdStart = nil
                tile.gcdDur = nil
                return
            end
        else
            return
        end
    end
    if start and dur and start > 0 and dur > 0 and (start + dur) > now then
        if not tile.gcdActive or math.abs(start - (tile.gcdStart or 0)) > 0.04 or math.abs(dur - (tile.gcdDur or 0)) > 0.04 then
            tile.gcdClock:Show()
            pcall(tile.gcdClock.SetCooldown, tile.gcdClock, start, dur)
            tile.gcdActive = true
            tile.gcdStart = start
            tile.gcdDur = dur
            tile.gcdSeq = seq
        end
    else
        ClearTileGcd(tile)
    end
end

local function ApplyKeyPillLayout(tile, keyMode)
    if tile.lastKeyMode == keyMode then return end
    tile.lastKeyMode = keyMode
    tile.keyPill:ClearAllPoints()
    if keyMode == "topCenter" then
        tile.keyPill:SetPoint("CENTER", tile.keyPill:GetParent(), "CENTER", 0, 0)
        tile.keyPill:SetHeight(17)
        ApplyOutline(tile.keyText, 13)
    elseif keyMode == "topBottom" then
        tile.keyPill:SetPoint("BOTTOM", tile.keyPill:GetParent(), "BOTTOM", 0, 2)
        tile.keyPill:SetHeight(15)
        ApplyOutline(tile.keyText, 12)
    else
        tile.keyPill:SetPoint("BOTTOM", tile.keyPill:GetParent(), "BOTTOM", 0, 2)
        tile.keyPill:SetHeight(14)
        ApplyOutline(tile.keyText, 11)
    end
end

local function ClearWaitBars(tile)
    if tile.barMode == "none" then return end
    tile.barMode = "none"
    tile.lastBarLen = nil
    tile.curtain:Hide()
    tile.lineGlow:Hide()
    tile.line:Hide()
    if tile.dotBarBg then tile.dotBarBg:Hide() end
    if tile.dotBarFill then tile.dotBarFill:Hide() end
end

local function PaintTile(tile, now, minAlpha, keyCenter, forceCheck)
    local side = tile.side
    local color = tile.color or DEFAULT_COLOR
    local r, g, b = color[1], color[2], color[3]
    local colorDirty = tile.paintR ~= r or tile.paintG ~= g or tile.paintB ~= b

    UpdateTileGcd(tile, now)
    if tile.mode == "top" then
        ClearWaitBars(tile)
        if tile.timeText.rhText ~= "" then
            tile.timeText.rhText = ""
            tile.timeText:SetText("")
        end
        if forceCheck or (now - (tile.lastApiCheckAt or 0)) >= 0.10 then
            tile.lastApiCheckAt = now
            tile.cachedQueued = tile.isNextSwing and tile.usable and ns.IsQueuedSwingSpell and ns.IsQueuedSwingSpell(tile.spellId, tile.spellKey) or false
            tile.cachedOor = (not tile.isDemo) and (not tile.isStance) and tile.spellId and ns.SpellOutOfRange and ns.SpellOutOfRange(tile.spellId, "target") or false
        end
        local queued = tile.cachedQueued
        local outOfRange = (not queued) and tile.cachedOor or false
        local stateKey = queued and "queued" or (outOfRange and "oor" or (tile.usable and "usable" or "low"))

        if tile.paintState ~= stateKey or colorDirty then
            tile.paintState = stateKey
            tile.paintR, tile.paintG, tile.paintB = r, g, b
            local borderMode = queued and "queued" or "top"
            if tile.lastBorderMode ~= borderMode then
                tile.lastBorderMode = borderMode
                tile.border:ClearAllPoints()
                if queued then
                    tile.border:SetPoint("TOPLEFT", -2.5, 2.5)
                    tile.border:SetPoint("BOTTOMRIGHT", 2.5, -2.5)
                else
                    tile.border:SetPoint("TOPLEFT", -2, 2)
                    tile.border:SetPoint("BOTTOMRIGHT", 2, -2)
                end
            end
            if stateKey == "queued" then
                tile.border:SetColorTexture(0.20, 0.95, 0.65, 1)
                tile.icon:SetDesaturated(false)
                tile.icon:SetVertexColor(0.90, 1, 0.95)
                tile.cdAlpha = 1
                tile.keyPill:SetAlpha(0.75)
                tile.keyText:SetTextColor(1, 1, 1)
                if tile.queuedGlow then tile.queuedGlow:Show() end
                if tile.queuedTag then tile.queuedTag:Show() end
            else
                HideTileQueued(tile)
                if stateKey == "oor" then
                    tile.border:SetColorTexture(0.95, 0.22, 0.22, 0.95)
                    tile.icon:SetDesaturated(false)
                    tile.icon:SetVertexColor(0.85, 0.30, 0.30)
                    tile.cdAlpha = 0.85
                    tile.keyPill:SetAlpha(1)
                    tile.keyText:SetTextColor(1, 0.30, 0.28)
                elseif stateKey == "usable" then
                    tile.border:SetColorTexture(r, g, b, 0.98)
                    tile.icon:SetDesaturated(false)
                    tile.icon:SetVertexColor(1, 1, 1)
                    tile.cdAlpha = 1
                    tile.keyPill:SetAlpha(1)
                    tile.keyText:SetTextColor(1, 1, 1)
                else
                    tile.border:SetColorTexture(0.38, 0.52, 0.78, 0.78)
                    tile.icon:SetDesaturated(true)
                    tile.icon:SetVertexColor(0.45, 0.58, 0.85)
                    tile.cdAlpha = 0.72
                    tile.keyPill:SetAlpha(0.65)
                    tile.keyText:SetTextColor(1, 1, 1)
                end
            end
        end

        if stateKey == "queued" then
            if tile.scaledUrgent then
                tile.scaledUrgent = false
                tile.content:SetScale(1)
            end
            SetTileGlow(tile, "none", color, side)
            if tile.queuedGlow then
                if tile.lastQueuedSide ~= side then
                    tile.lastQueuedSide = side
                    tile.queuedGlow:SetSize(side * 1.56, side * 1.56)
                end
                tile.queuedGlow:SetAlpha(0.45 + 0.25 * math.sin(now * 6))
            end
        elseif stateKey == "usable" and tile.glow == "urgent" then
            tile.scaledUrgent = true
            tile.content:SetScale(1 + 0.045 * math.sin(now * 12))
            if tile.urgentRing then
                tile.urgentRing:SetAlpha(0.5 + 0.5 * math.sin(now * 14))
            end
            SetTileGlow(tile, "urgent", color, side)
        elseif stateKey == "usable" and tile.glow == "normal" then
            if tile.scaledUrgent then
                tile.scaledUrgent = false
                tile.content:SetScale(1)
            end
            SetTileGlow(tile, "normal", color, side)
        else
            if tile.scaledUrgent then
                tile.scaledUrgent = false
                tile.content:SetScale(1)
            end
            SetTileGlow(tile, "none", color, side)
        end

        ApplyKeyPillLayout(tile, keyCenter and "topCenter" or "topBottom")
    else
        HideTileQueued(tile)
        if tile.scaledUrgent then
            tile.scaledUrgent = false
            tile.content:SetScale(1)
        end
        SetTileGlow(tile, "none", color, side)

        local waiting = tile.onCd and tile.cdEnd and tile.cdEnd > now
        local progress = 1
        local displayRemain = 0
        if waiting then
            local left = tile.cdEnd - now
            local dur = tile.cdDur or 0
            if dur > 0 then
                progress = 1 - (left / dur)
                if progress < 0.02 then progress = 0.02 elseif progress > 1 then progress = 1 end
            else
                progress = 0.05
            end
            displayRemain = (tile.displayEnd and tile.displayEnd > now) and (tile.displayEnd - now) or left
        end

        tile.cdAlpha = minAlpha + (1 - minAlpha) * (progress ^ 1.25)

        local isDot = tile.waitKind == "dot"
        local soon = isDot and waiting and displayRemain > 0 and displayRemain <= 3
        local stateKey = isDot and (soon and "dotSoon" or "dot") or "cd"
        if tile.paintState ~= stateKey or colorDirty then
            tile.paintState = stateKey
            tile.paintR, tile.paintG, tile.paintB = r, g, b
            if tile.lastBorderMode ~= "bottom" then
                tile.lastBorderMode = "bottom"
                tile.border:ClearAllPoints()
                tile.border:SetPoint("TOPLEFT", -1.5, 1.5)
                tile.border:SetPoint("BOTTOMRIGHT", 1.5, -1.5)
            end
            tile.icon:SetDesaturated(false)
            tile.icon:SetVertexColor(1, 1, 1)
            tile.keyPill:SetAlpha(1)
            tile.keyText:SetTextColor(1, 1, 1)
            if stateKey == "dotSoon" then
                tile.border:SetColorTexture(1.0, 0.78, 0.20, 0.92)
                tile.dotBarFill:SetColorTexture(1.0, 0.78, 0.20, 1)
                tile.timeText:SetTextColor(1.0, 0.85, 0.25)
            elseif stateKey == "dot" then
                tile.border:SetColorTexture(r, g, b, 0.80)
                tile.dotBarFill:SetColorTexture(r, g, b, 0.98)
                tile.timeText:SetTextColor(1.0, 0.52, 0.46)
            else
                tile.border:SetColorTexture(r, g, b, 0.72)
                tile.timeText:SetTextColor(1, 1, 1)
                tile.line:SetColorTexture(r, g, b, 0.98)
                tile.lineGlow:SetColorTexture(r, g, b, 0.35)
            end
        end

        if isDot then
            if waiting and progress < 0.99 then
                if tile.barMode ~= "dotBar" then
                    tile.barMode = "dotBar"
                    tile.lastBarLen = nil
                    tile.curtain:Hide()
                    tile.line:Hide()
                    tile.lineGlow:Hide()
                    tile.dotBarBg:Show()
                    tile.dotBarFill:Show()
                end
                local len = math.max(1, side * (1 - progress))
                if not tile.lastBarLen or math.abs(len - tile.lastBarLen) >= 0.25 then
                    tile.lastBarLen = len
                    tile.dotBarFill:SetWidth(len)
                end
            else
                ClearWaitBars(tile)
            end
        else
            if waiting and progress < 0.99 then
                if tile.barMode ~= "curtain" then
                    tile.barMode = "curtain"
                    tile.lastBarLen = nil
                    if tile.dotBarBg then tile.dotBarBg:Hide() end
                    if tile.dotBarFill then tile.dotBarFill:Hide() end
                    tile.curtain:Show()
                    tile.line:Show()
                    tile.lineGlow:Show()
                end
                local len = math.max(1, side * (1 - progress))
                if not tile.lastBarLen or math.abs(len - tile.lastBarLen) >= 0.25 then
                    tile.lastBarLen = len
                    tile.curtain:SetHeight(len)
                end
            else
                ClearWaitBars(tile)
            end
        end

        local timeLabel = FormatTime(displayRemain)
        if tile.timeText.rhText ~= timeLabel then
            tile.timeText.rhText = timeLabel
            tile.timeText:SetText(timeLabel)
        end

        ApplyKeyPillLayout(tile, "bottom")
    end
end

local function Approach(cur, target, k, eps)
    local d = target - cur
    if d < eps and d > -eps then return target end
    return cur + d * k
end

local function Animate(_, elapsed)
    if not frame or not shown then return end
    if elapsed > 0.08 then elapsed = 0.08 end
    local now = GetTime()

    if fadingOut then
        frameAlpha = frameAlpha - elapsed * HUD_FADE_OUT
        if frameAlpha <= 0.02 then
            frameAlpha = 0
            fadingOut = false
            shown = false
            for i = 1, #tiles do
                SetTileGlow(tiles[i], "none", DEFAULT_COLOR, tiles[i].side)
                ClearTileGcd(tiles[i])
                HideTileQueued(tiles[i])
                tiles[i]:Hide()
            end
            HideGrid()
            frame:SetAlpha(0)
            frame:Hide()
            return
        end
        frame:SetAlpha(frameAlpha * frameAlpha)
        return
    elseif frameAlpha < 1 then
        frameAlpha = math.min(1, frameAlpha + elapsed * HUD_FADE_IN)
        local eased = 1 - (1 - frameAlpha) * (1 - frameAlpha)
        frame:SetAlpha(eased)
    end

    local _, _, _, keyCenter, minAlpha, _, gridStep = HudConfig()
    if dragging then
        local cx, cy = frame:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if cx and cy and ux and uy then
            local sx = SnapCoord(cx - ux, gridStep)
            local sy = SnapCoord(cy - uy, gridStep)
            local free = IsShiftKeyDown and IsShiftKeyDown()
            if gridOverlay and gridOverlay:IsShown() and gridStep > 0 and not free then
                if snapVLine then
                    snapVLine:ClearAllPoints()
                    snapVLine:SetPoint("TOP", gridOverlay, "TOP", sx, 0)
                    snapVLine:SetPoint("BOTTOM", gridOverlay, "BOTTOM", sx, 0)
                    snapVLine:Show()
                end
                if snapHLine then
                    snapHLine:ClearAllPoints()
                    snapHLine:SetPoint("LEFT", gridOverlay, "LEFT", 0, sy)
                    snapHLine:SetPoint("RIGHT", gridOverlay, "RIGHT", 0, sy)
                    snapHLine:Show()
                end
                if gridCenterV then
                    gridCenterV:SetColorTexture(1, 0.82, 0.25, sx == 0 and 0.9 or 0.45)
                end
                if gridCenterH then
                    gridCenterH:SetColorTexture(1, 0.82, 0.25, sy == 0 and 0.9 or 0.45)
                end
            else
                if snapVLine then snapVLine:Hide() end
                if snapHLine then snapHLine:Hide() end
            end
            if dragHint then
                dragHint:SetText(string.format("X: %d  Y: %d%s  (Shift = free)", sx, sy, sx == 0 and " · Center" or ""))
            end
        end
    end
    local kMove = 1 - math.exp(-MOVE_SPEED * elapsed)
    local kFade = 1 - math.exp(-FADE_SPEED * elapsed)

    for i = 1, #tiles do
        local tile = tiles[i]
        if tile:IsShown() then
            tile.x = Approach(tile.x, tile.tx, kMove, 0.25)
            tile.y = Approach(tile.y, tile.ty, kMove, 0.25)
            tile.side = Approach(tile.side, tile.tside, kMove, 0.25)
            tile.vis = Approach(tile.vis, tile.tvis, kFade, 0.01)

            if not tile.alive and tile.vis <= 0.02 then
                tile.vis = 0
                SetTileGlow(tile, "none", tile.color or DEFAULT_COLOR, tile.side)
                tile:Hide()
            else
                PaintTile(tile, now, minAlpha, keyCenter, false)
                ApplyTileGeometry(tile)
            end
        end
    end
end

local function BuildFrame()
    if frame then return end
    frame = CreateFrame("Frame", "RotationHelperEvolveBars", UIParent)
    frame:SetSize(280, 140)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if not ns.Setting("locked") then
            dragging = true
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        dragging = false
        self:StopMovingOrSizing()
        if snapVLine then snapVLine:Hide() end
        if snapHLine then snapHLine:Hide() end
        if gridCenterV then gridCenterV:SetColorTexture(1, 0.82, 0.25, 0.45) end
        if gridCenterH then gridCenterH:SetColorTexture(1, 0.82, 0.25, 0.45) end
        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if cx and cy and ux and uy then
            local _, _, _, _, _, _, gridStep = HudConfig()
            local sx = SnapCoord(cx - ux, gridStep)
            local sy = SnapCoord(cy - uy, gridStep)
            ns.SetSetting("barsPoint", { "CENTER", "CENTER", sx, sy })
            Place()
        end
        if dragHint then dragHint:SetText("Drag to move · Shift = free · Lock in Settings") end
    end)
    frame:SetScript("OnHide", function()
        dragging = false
        HideGrid()
    end)

    hudBg = frame:CreateTexture(nil, "BACKGROUND")
    hudBg:SetAllPoints(frame)
    hudBg:SetColorTexture(0.04, 0.05, 0.08, 0)
    hudBg:Hide()

    local bTop = frame:CreateTexture(nil, "BORDER")
    bTop:SetHeight(1)
    bTop:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    bTop:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    local bBot = frame:CreateTexture(nil, "BORDER")
    bBot:SetHeight(1)
    bBot:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bBot:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    local bLeft = frame:CreateTexture(nil, "BORDER")
    bLeft:SetWidth(1)
    bLeft:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    bLeft:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    local bRight = frame:CreateTexture(nil, "BORDER")
    bRight:SetWidth(1)
    bRight:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    bRight:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    dragBorders = { bTop, bBot, bLeft, bRight }
    for i = 1, #dragBorders do
        dragBorders[i]:SetColorTexture(1, 0.82, 0.25, 0.45)
        dragBorders[i]:Hide()
    end

    caption = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    caption:SetJustifyH("CENTER")
    ApplyOutline(caption, 11)

    dragHint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    dragHint:SetPoint("BOTTOM", frame, "TOP", 0, 4)
    dragHint:SetText("Drag to move · Shift = free · Lock in Settings")
    dragHint:SetTextColor(1, 0.85, 0.35)
    ApplyOutline(dragHint, 10)
    dragHint:Hide()

    frame:SetScript("OnEnter", function(self)
        if ns.Setting("locked") then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Rotation Helper Evolve HUD", 1, 0.82, 0.2)
        GameTooltip:AddLine("Drag to move (snaps to grid; hold Shift for free). Lock in Settings.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame:SetScript("OnUpdate", Animate)
    frame:EnableMouse(false)
    frame:SetAlpha(0)
    frame:Hide()
    Place()
end

local function LayoutContainer(nowSize, cdSize, cdCount)
    local key = nowSize .. ":" .. cdSize .. ":" .. cdCount
    if lastLayoutKey == key then return end
    lastLayoutKey = key
    local totalW = math.max(math.max(5, cdCount) * cdSize + math.max(4, cdCount - 1) * GAP, 4 * nowSize + 3 * GAP) + PAD * 2
    local totalH = PAD * 2 + nowSize + CAPTION_H + cdSize
    frame:SetSize(totalW, totalH)
    caption:ClearAllPoints()
    caption:SetPoint("TOP", frame, "TOP", 0, -(PAD + nowSize + 4))
    caption:SetWidth(totalW - 8)
    Place()
end

local function DemoGrid(cdCount)
    local now = GetTime()
    local top = {
        {
            spellId = 23922,
            name = "Shield Slam",
            icon = "Interface\\Icons\\INV_Shield_05",
            color = ns.KindColor("next"),
            glow = "normal",
            usable = true,
            demoKey = "1",
        },
        {
            spellId = 6572,
            name = "Revenge",
            icon = "Interface\\Icons\\Ability_Warrior_Revenge",
            color = ns.KindColor("next"),
            glow = "none",
            usable = true,
            demoKey = "2",
        },
    }
    local rawBottom = {
        {
            spellId = 6343,
            name = "Thunder Clap",
            icon = "Interface\\Icons\\Spell_Nature_ThunderClap",
            cdDur = 6, cdLeft = 6 - (now % 6), cdEnd = now + (6 - (now % 6)), displayEnd = now + (6 - (now % 6)),
            onCd = true, waitKind = "cd", color = ns.KindColor("next"), demoKey = "3",
        },
        {
            spellId = 772,
            name = "Rend",
            reason = "DoT",
            icon = "Interface\\Icons\\Ability_Gouge",
            cdDur = 15, cdLeft = 15 - ((now + 4) % 15), cdEnd = now + (15 - ((now + 4) % 15)), displayEnd = now + (15 - ((now + 4) % 15)),
            onCd = true, waitKind = "dot", color = ns.KindColor("dot"), demoKey = "4",
        },
        {
            spellId = 1160,
            name = "Demoralizing Shout",
            reason = "DoT",
            icon = "Interface\\Icons\\Ability_Warrior_WarCry",
            cdDur = 20, cdLeft = 20 - ((now + 8) % 20), cdEnd = now + (20 - ((now + 8) % 20)), displayEnd = now + (20 - ((now + 8) % 20)),
            onCd = true, waitKind = "dot", color = ns.KindColor("dot"), demoKey = "A-2",
        },
        {
            spellId = 2565,
            name = "Shield Block",
            icon = "Interface\\Icons\\Ability_Defend",
            cdDur = 5, cdLeft = 5 - ((now + 1.5) % 5), cdEnd = now + (5 - ((now + 1.5) % 5)), displayEnd = now + (5 - ((now + 1.5) % 5)),
            onCd = true, waitKind = "cd", color = ns.KindColor("next"), demoKey = "Q",
        },
        {
            spellId = 871,
            name = "Shield Wall",
            icon = "Interface\\Icons\\Ability_Warrior_ShieldWall",
            cdDur = 18, cdLeft = 18 - ((now + 3) % 18), cdEnd = now + (18 - ((now + 3) % 18)), displayEnd = now + (18 - ((now + 3) % 18)),
            onCd = true, waitKind = "cd", color = ns.KindColor("shield"), demoKey = "R",
        },
    }
    table.sort(rawBottom, SortDemoBottom)
    local bottom = {}
    for i = 1, math.min(cdCount, #rawBottom) do bottom[i] = rawBottom[i] end
    return { top = top, bottom = bottom }
end

local function BeginFadeOut(immediate)
    if not frame or not shown then return end
    if immediate then
        fadingOut = false
        dragging = false
        frameAlpha = 0
        shown = false
        for i = 1, #tiles do
            SetTileGlow(tiles[i], "none", DEFAULT_COLOR, tiles[i].side)
            ClearTileGcd(tiles[i])
            HideTileQueued(tiles[i])
            tiles[i]:Hide()
        end
        HideGrid()
        frame:SetAlpha(0)
        frame:Hide()
        return
    end
    if not fadingOut then
        for i = 1, #tiles do
            SetTileGlow(tiles[i], "none", DEFAULT_COLOR, tiles[i].side)
            ClearTileGcd(tiles[i])
            HideTileQueued(tiles[i])
        end
    end
    fadingOut = true
end

function ns.BarsUpdate(grid)
    local preview = previewUntil and GetTime() < previewUntil
    if previewUntil and not preview then previewUntil = nil end

    local nowSize, cdSize, cdCount, keyCenter, minAlpha, bgAlpha, gridStep = HudConfig()
    local unlocked = not ns.Setting("locked")
    local enabled = preview or ns.Setting("bars") ~= false
    if not enabled then
        BeginFadeOut(true)
        return
    end
    if grid == nil then
        BeginFadeOut(false)
        return
    end

    local inCombat = ns.InCombat and ns.InCombat() or false
    local hasEnemy = grid.hasEnemy and true or false
    local combatGate = ns.Setting("barsCombatOnly") ~= false
    if not preview and not unlocked and combatGate and not inCombat and not hasEnemy then
        local stanceTop = {}
        local rawTop = grid.top
        if type(rawTop) == "table" then
            for i = 1, #rawTop do
                if rawTop[i] and rawTop[i].isStance then
                    stanceTop[#stanceTop + 1] = rawTop[i]
                end
            end
        end
        if #stanceTop == 0 then
            BeginFadeOut(false)
            return
        end
        grid = { top = stanceTop, bottom = {} }
    end

    -- When unlocked out of combat (or in Preview), show the 2-top / 5-bottom placement mockup.
    if preview or (unlocked and not inCombat) then
        grid = DemoGrid(math.max(5, cdCount))
    end

    local topList = grid.top or {}
    local bottomList = grid.bottom or {}
    if #topList == 0 and #bottomList == 0 then
        BeginFadeOut(false)
        return
    end

    BuildFrame()
    if not frame then return end
    LayoutContainer(nowSize, cdSize, cdCount)

    if bgAlpha > 0.01 then
        hudBg:SetColorTexture(0.04, 0.05, 0.08, bgAlpha)
        hudBg:Show()
    else
        hudBg:Hide()
    end

    local showDragGuides = unlocked and not inCombat
    for i = 1, #dragBorders do
        if showDragGuides then dragBorders[i]:Show() else dragBorders[i]:Hide() end
    end
    if showDragGuides and gridStep > 0 then
        EnsureGrid(gridStep)
        if gridOverlay then gridOverlay:Show() end
    else
        HideGrid()
    end
    if showDragGuides then
        if not dragging then
            dragHint:SetText("Drag to move · Shift = free · Lock in Settings")
        end
        dragHint:Show()
    else
        dragHint:Hide()
    end

    local now = GetTime()
    local showKeys = ns.Setting("keybindText") ~= false
    for k in pairs(activeKeys) do activeKeys[k] = nil end

    local function assignTile(item, mode, index, count, size, yPos, txOverride)
        local key = ItemKey(item)
        activeKeys[key] = true
        local tile = FindTile(key)
        local isNew = false
        if not tile then
            tile = CreateTile(key)
            isNew = true
        elseif not tile:IsShown() or not tile.alive then
            isNew = true
        end

        if item.secretHide ~= nil then
            tile.secretMasked = true
            if tile.secretMask and tile.secretMask.SetAlphaFromBoolean then
                pcall(tile.secretMask.SetAlphaFromBoolean, tile.secretMask, item.secretHide, 0, 1)
            end
        elseif tile.secretMasked then
            tile.secretMasked = false
            if tile.secretMask then tile.secretMask:SetAlpha(1) end
        end

        local tx = txOverride ~= nil and txOverride or CenteredX(index, count, size, GAP)
        tile.tx = tx
        tile.ty = yPos
        tile.tside = size
        tile.tvis = 1
        tile.alive = true
        tile.mode = mode
        tile.spellId = item.spellId
        tile.spellKey = item.key or item.name
        tile.offGcd = item.offGcd and true or false
        tile.isDemo = item.demoKey ~= nil
        tile.isStance = item.isStance and true or false
        tile.isNextSwing = (not tile.isDemo) and (ns.IsNextSwingSpell and ns.IsNextSwingSpell(item.spellId, tile.spellKey)) and true or false
        tile.usable = item.usable ~= false
        tile.missingPower = item.missingPower and true or false
        tile.glow = item.glow or "none"
        tile.onCd = item.onCd and true or false
        tile.waitKind = item.waitKind
        tile.cdDur = item.cdDur or 0
        tile.cdEnd = item.cdEnd or 0
        tile.displayEnd = item.displayEnd or item.cdEnd or 0

        local kind = ns.KindOf(item)
        if mode == "bottom" and item.waitKind == "dot" then kind = "dot" end
        tile.color = ns.KindColor(kind)

        if tile.rhTexKey ~= key or tile.rhMacro ~= item.macro or textureStale then
            tile.rhTexKey = key
            tile.rhMacro = item.macro
            tile.icon:SetTexture(IconFor(item))
        end

        local keyLabel = ""
        if showKeys then
            if item.demoKey then
                keyLabel = item.demoKey
            else
                if tile.rhKeyFor ~= key or now - (tile.rhKeyAt or 0) > KEY_REFRESH then
                    tile.rhKeyFor = key
                    tile.rhKeyAt = now
                    tile.rhKeyText = (ns.KeyText and ns.KeyText(item.spellId, item.name, item.macro)) or ""
                end
                keyLabel = tile.rhKeyText or ""
            end
        end
        if tile.keyText.rhText ~= keyLabel then
            tile.keyText.rhText = keyLabel
            tile.keyText:SetText(keyLabel)
            if keyLabel ~= "" then
                local w = tile.keyText:GetStringWidth() or 10
                tile.keyPill:SetWidth(math.max(18, w + 8))
                tile.keyPill:Show()
            else
                tile.keyPill:Hide()
            end
        elseif keyLabel ~= "" then
            tile.keyPill:Show()
        else
            tile.keyPill:Hide()
        end

        if isNew then
            tile.x = tx
            tile.y = yPos + (mode == "top" and -6 or 6)
            tile.side = size * 0.86
            tile.vis = 0
        end

        tile:SetFrameLevel(frame:GetFrameLevel() + (item.urgent and 25 or (mode == "top" and 15 or 5)) + (count - index))
        PaintTile(tile, now, minAlpha, keyCenter, true)
        ApplyTileGeometry(tile)
        if not tile:IsShown() then tile:Show() end
    end

    local row1Y = PAD
    local row2Y = PAD + nowSize + CAPTION_H
    local secretCount, normalCount = 0, 0
    for i = 1, #topList do
        if topList[i].secretHide ~= nil then secretCount = secretCount + 1
        else normalCount = normalCount + 1 end
    end
    if secretCount > 0 and normalCount > 0 then
        local firstNormalX = CenteredX(1, normalCount, nowSize, GAP)
        local secretIdx, normalIdx = 0, 0
        for i = 1, #topList do
            local item = topList[i]
            local tx
            if item.secretHide ~= nil then
                secretIdx = secretIdx + 1
                tx = firstNormalX - (secretCount - secretIdx + 1) * (nowSize + GAP)
            else
                normalIdx = normalIdx + 1
                tx = CenteredX(normalIdx, normalCount, nowSize, GAP)
            end
            assignTile(item, "top", i, #topList, nowSize, row1Y, tx)
        end
    else
        for i = 1, #topList do
            assignTile(topList[i], "top", i, #topList, nowSize, row1Y)
        end
    end
    for i = 1, #bottomList do
        assignTile(bottomList[i], "bottom", i, #bottomList, cdSize, row2Y)
    end

    for i = 1, #tiles do
        local tile = tiles[i]
        if tile:IsShown() and not activeKeys[tile.key] then
            tile.alive = false
            tile.tvis = 0
            tile.tside = tile.side * 1.12
            SetTileGlow(tile, "none", tile.color or DEFAULT_COLOR, tile.side)
            ClearTileGcd(tile)
            HideTileQueued(tile)
        end
    end
    textureStale = false

    local capText = ""
    local capItem
    for i = 1, #topList do
        if topList[i].secretHide == nil then
            capItem = topList[i]
            break
        end
    end
    if ns.Setting("showText") ~= false and capItem then
        local first = capItem
        capText = (first.reason and (first.reason .. ": ") or "") .. (first.name or first.key or "")
        local firstOor = (not first.demoKey) and (not first.isStance) and first.spellId and ns.SpellOutOfRange and ns.SpellOutOfRange(first.spellId, "target") or false
        if firstOor then
            caption:SetTextColor(1.0, 0.36, 0.32)
        elseif first.usable == false then
            caption:SetTextColor(0.55, 0.70, 0.92)
        else
            local c = ns.KindColor(ns.KindOf(first))
            caption:SetTextColor(c[1], c[2], c[3])
        end
    end
    if caption.rhText ~= capText then
        caption.rhText = capText
        caption:SetText(capText)
    end

    if frame.rhMouse ~= unlocked then
        frame.rhMouse = unlocked
        frame:EnableMouse(unlocked)
    end

    fadingOut = false
    if not shown then
        shown = true
        frameAlpha = 0.05
        frame:SetAlpha(frameAlpha)
        frame:Show()
    end
end

function ns.BarsPreview(on)
    if on == nil then
        if previewUntil and GetTime() < previewUntil then
            previewUntil = nil
        else
            previewUntil = GetTime() + 12
        end
    elseif on then
        previewUntil = GetTime() + 12
    else
        previewUntil = nil
    end
    ns.BarsUpdate({ top = {}, bottom = {} })
    return previewUntil ~= nil
end

function ns.BarsResetPosition()
    ns.SetSetting("barsPoint", ns.SettingDefault("barsPoint"))
    Place()
end

function ns.BarsRefresh()
    textureStale = true
    lastLayoutKey = nil
    for i = 1, #tiles do
        local tile = tiles[i]
        tile.rhKeyFor = nil
        tile.glowColor = nil
        tile.glowMode = "none"
        tile.paintState = nil
        tile.lastKeyMode = nil
        tile.lastSide = nil
        tile.lastX = nil
        tile.lastVis = nil
        tile.lastCdAlpha = nil
    end
    if frame then Place() end
end
