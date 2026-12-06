-- Dan's Cast Bar: extras drawn on Blizzard's own player cast bar (shape untouched)
-- Blizzard's frames only get C++ calls (SetPoint, SetAlpha, SetText, CreateTexture...);
-- nothing is written into their Lua tables and none of their Lua methods is called.
local _, ns = ...

local TICKS = { -- channelled spells on Forever (Classic spell IDs), by name so every rank counts
    [740] = 5,    -- Tranquility
    [16914] = 10, -- Hurricane
    [136] = 5,    -- Mend Pet
    [1510] = 6,   -- Volley
    [10] = 8,     -- Blizzard
    [5143] = 3,   -- Arcane Missiles
    [15407] = 3,  -- Mind Flay
    [10797] = 6,  -- Star Shards
    [1949] = 15,  -- Hellfire
    [5740] = 4,   -- Rain of Fire
    [5138] = 5,   -- Drain Mana
    [689] = 5,    -- Drain Life
    [1120] = 5,   -- Drain Soul
    [755] = 10,   -- Health Funnel
}
local ticksByName = {}

local CRAFT_FILL = "ui-castingbar-filling-applyingcrafting"
local RANGE_COLOR = { 1, 0.3, 0.3 }

local function Plain(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v))
end

local function Fmt(sec)
    if sec >= 60 then
        return string.format("%d:%02d", math.floor(sec / 60), math.floor(sec % 60))
    end
    return string.format("%.1f", sec)
end
ns.Fmt = Fmt

-- current player cast, filled from events --------------------------------------------------------
local cast = { seq = 0 }
ns.cast = cast
local sent, lastCastChange

local function FullName(unit)
    local n, s = UnitName(unit)
    if not Plain(n) then return nil end
    if Plain(s) and s ~= "" then return n, n .. " " .. s end
    return n
end

local function UnitForTarget(target)
    if not Plain(target) or target == "" then return nil end
    for _, unit in ipairs({ "target", "focus", "mouseover", "player" }) do
        if UnitExists(unit) then
            local n, full = FullName(unit)
            if target == n or target == full then return unit end
        end
    end
end

local function SpellTicks(spellID, name)
    if Plain(spellID) and TICKS[spellID] then return TICKS[spellID] end
    if Plain(name) and ticksByName[name] then return ticksByName[name] end
    return 0
end

-- icon of the item a recipe makes (the cast itself only has the profession's icon)
local craftIcons = {}
local function CraftIcon(recipeID)
    if not Plain(recipeID) or not C_TradeSkillUI then return nil end
    if craftIcons[recipeID] then return craftIcons[recipeID] end
    local icon
    if C_TradeSkillUI.GetRecipeOutputItemData then
        local ok, out = pcall(C_TradeSkillUI.GetRecipeOutputItemData, recipeID)
        if ok and type(out) == "table" then
            if out.itemID and C_Item and C_Item.GetItemIconByID then
                local ok2, i = pcall(C_Item.GetItemIconByID, out.itemID)
                if ok2 and Plain(i) then icon = i end
            end
            icon = icon or (Plain(out.icon) and out.icon or nil)
        end
    end
    if not icon and C_TradeSkillUI.GetRecipeInfo then
        local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, recipeID)
        if ok and type(info) == "table" and Plain(info.icon) then icon = info.icon end
    end
    craftIcons[recipeID] = icon
    return icon
end
ns.CraftIcon = CraftIcon

local function ReadCast(isChannel)
    local name, text, texture, startMS, endMS, isTradeSkill, castGUID, spellID
    if isChannel then
        name, text, texture, startMS, endMS, isTradeSkill, _, spellID = UnitChannelInfo("player")
    else
        name, text, texture, startMS, endMS, isTradeSkill, castGUID, _, spellID = UnitCastingInfo("player")
    end
    if not Plain(name) or not Plain(startMS) or not Plain(endMS) then return nil end
    return name, text, texture, startMS / 1000, endMS / 1000, Plain(isTradeSkill) and isTradeSkill, castGUID, spellID
end

local function OnCastStart(event, castGUID, spellID)
    local isChannel = event == "UNIT_SPELLCAST_CHANNEL_START"
    local name, text, texture, startT, endT, isTradeSkill, _, infoSpell = ReadCast(isChannel)
    cast.seq = cast.seq + 1
    cast.active = name ~= nil
    if not name then return end
    spellID = Plain(spellID) and spellID or infoSpell
    cast.spellID, cast.castGUID, cast.isChannel = spellID, castGUID, isChannel
    cast.name = name
    cast.text = Plain(text) and text or name
    cast.texture = Plain(texture) and texture or nil
    cast.isTradeSkill = isTradeSkill and true or false
    if cast.isTradeSkill then cast.texture = CraftIcon(spellID) or cast.texture end
    cast.duration = endT - startT
    cast.ticks = isChannel and SpellTicks(spellID, name) or 0
    cast.lag, cast.target, cast.rangeUnit = nil, nil, nil
    if sent and Plain(sent.spellID) and sent.spellID == spellID and GetTime() - sent.time < 5 then
        cast.lag = math.max(0, math.min(GetTime() - sent.time, cast.duration))
        if Plain(sent.target) and sent.target ~= "" then
            cast.target = sent.target
            cast.rangeUnit = UnitForTarget(sent.target)
        end
    end
    sent = nil
    if not isChannel then
        ns.Craft.OnCastStart(spellID, castGUID, cast.isTradeSkill, cast.duration)
    end
end

-- GCD spark ---------------------------------------------------------------------------------------
local gcd, gcdSpell, gcdDuration

local function CheckGCD(spellID)
    if not gcd or not ns.DB().gcd or not Plain(spellID) or not C_Spell or not C_Spell.GetSpellCooldown then return end
    local cd = C_Spell.GetSpellCooldown(spellID)
    if cd and cd.isOnGCD and C_Spell.GetSpellCooldownDuration then
        local duration = C_Spell.GetSpellCooldownDuration(spellID)
        if duration then
            gcdDuration, gcdSpell = duration, spellID
            gcd:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.ElapsedTime)
            gcd:Show()
            return
        end
    end
    local start, dur = cd and cd.startTime, cd and cd.duration
    if Plain(start) and Plain(dur) and dur > 0 and dur <= 1.5 and C_DurationUtil then
        local duration = C_DurationUtil.CreateDuration()
        duration:SetTimeFromStart(start, dur)
        gcdDuration, gcdSpell = duration, nil
        gcd:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.ElapsedTime)
        gcd:Show()
    end
end

local function GCDOnUpdate(self)
    if not ns.DB().gcd or not gcdDuration then return self:Hide() end
    if gcdSpell then
        local cd = C_Spell.GetSpellCooldown(gcdSpell)
        if not cd or not cd.isOnGCD then return self:Hide() end
    elseif gcdDuration:HasExpired() then
        return self:Hide()
    end
end

local function CreateGCD(bar)
    gcd = CreateFrame("StatusBar", nil, UIParent)
    if not gcd.SetTimerDuration or not Enum or not Enum.StatusBarTimerDirection or not Enum.StatusBarInterpolation then
        gcd:Hide()
        gcd = nil
        return
    end
    gcd:SetFrameStrata("HIGH")
    gcd:SetPoint("LEFT", bar, "TOPLEFT", 0, 1)
    gcd:SetPoint("RIGHT", bar, "TOPRIGHT", 0, 1)
    gcd:SetHeight(6)
    gcd:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    gcd:SetStatusBarColor(1, 1, 1, 0)
    gcd:SetMinMaxValues(0, 1)
    local spark = gcd:CreateTexture(nil, "OVERLAY")
    spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:SetSize(16, 16)
    spark:SetPoint("CENTER", gcd:GetStatusBarTexture(), "RIGHT", 0, 0)
    gcd.spark = spark
    gcd:SetScript("OnUpdate", GCDOnUpdate)
    gcd:Hide()
    ns.gcd = gcd
end

-- per-bar decoration ------------------------------------------------------------------------------
local decorated = {}
ns.decorated = decorated

local function Hide(region) if region and region:IsShown() then region:Hide() end end

local function SetBlizzardFillHidden(d, hidden)
    local fill = d.bar:GetStatusBarTexture()
    if fill and d.fillHidden ~= hidden then
        fill:SetAlpha(hidden and 0 or 1)
        d.fillHidden = hidden
    end
end

local function SetBlizzardTimeHidden(d, hidden)
    local t = d.bar.CastTimeText
    if t and d.timeHidden ~= hidden then
        t:SetAlpha(hidden and 0 or 1)
        d.timeHidden = hidden
    end
end

local function SetTint(d, tinted)
    if d.tinted == tinted then return end
    d.tinted = tinted
    if tinted then
        d.bar:SetStatusBarColor(RANGE_COLOR[1], RANGE_COLOR[2], RANGE_COLOR[3])
    else
        d.bar:SetStatusBarColor(1, 1, 1)
    end
end

local function HideAll(d)
    Hide(d.time) Hide(d.icon) Hide(d.lag) Hide(d.fill)
    for _, t in ipairs(d.ticks) do Hide(t) end
    SetBlizzardTimeHidden(d, false)
    SetBlizzardFillHidden(d, false)
    SetTint(d, false)
end

local function LayoutTicks(d, n)
    local w = d.bar:GetWidth()
    for i = 1, math.max(n - 1, #d.ticks) do
        local t = d.ticks[i]
        if i < n then
            if not t then
                t = d.bar:CreateTexture(nil, "ARTWORK", nil, 3)
                t:SetColorTexture(1, 1, 1, 0.6)
                d.ticks[i] = t
            end
            t:ClearAllPoints()
            t:SetSize(1, d.bar:GetHeight())
            t:SetPoint("CENTER", d.bar, "LEFT", w * i / n, 0)
            t:Show()
        elseif t then
            t:Hide()
        end
    end
end

local function OnNewCast(d)
    local bar = d.bar
    d.seq = cast.seq
    SetTint(d, false)
    d.rangeWait = 0
    -- icon next to the bar; on the big bar it spans the bar and its name box below
    local box = d.bar.TextBorder and d.bar.TextBorder:IsShown()
    local h = d.bar:GetHeight()
    local size = box and (h + 12) or math.max(h + 6, 16)
    d.icon:ClearAllPoints()
    d.icon:SetSize(size, size)
    d.icon:SetPoint("TOPRIGHT", d.bar, "TOPLEFT", -5, box and 0 or 3)
    if d.iconTexture ~= cast.texture then
        d.icon:SetTexture(cast.texture)
        d.iconTexture = cast.texture
    end
    d.lastName = nil
    -- timer: above the bar, unless the spell name is up there (bar locked to the player frame)
    d.time:ClearAllPoints()
    if bar.look == "UNITFRAME" and bar.Text and bar.Text:IsShown() then
        d.time:SetPoint("TOP", bar, "BOTTOM", 0, -4)
    else
        d.time:SetPoint("BOTTOM", bar, "TOP", 0, 5)
    end
end

local function NameText(d, craftItem, craftTotal)
    if not cast.text then return nil end
    local s = cast.text
    -- crafts left, this one included (Quartz style): 4, 3, 2, 1
    if craftItem then s = string.format("%s (%d)", s, craftTotal - craftItem + 1) end
    if ns.DB().targetName and cast.target and not cast.isTradeSkill then
        local me = FullName("player")
        if cast.target ~= me and cast.target ~= select(2, FullName("player")) then
            s = s .. " -> " .. cast.target
        end
    end
    return s
end

local function Update(d, elapsed)
    local bar, db = d.bar, ns.DB()
    if bar.isInEditMode then return HideAll(d) end
    local casting, channeling = bar.casting, bar.channeling
    local value, maxValue = bar.value, bar.maxValue
    if not Plain(value) or not Plain(maxValue) or not cast.active then return HideAll(d) end
    if d.seq ~= cast.seq then OnNewCast(d) end
    local live = (casting or channeling) and maxValue > 0
    local width = bar:GetWidth()

    -- crafting batch
    local left, total, frac, item, items
    if db.merge and cast.isTradeSkill then
        left, total, frac, item, items = ns.Craft.Progress(casting and (maxValue - value) or nil)
    end
    if left then
        SetBlizzardFillHidden(d, true)
        local a = d.atlas
        d.fill:ClearAllPoints()
        d.fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
        d.fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
        d.fill:SetWidth(math.max(0.01, width * frac))
        if a then
            d.fill:SetTexCoord(a.l, a.l + (a.r - a.l) * math.max(0.001, frac), a.t, a.b)
        end
        d.fill:Show()
        if live and bar.Spark then
            bar.Spark:SetPoint("CENTER", bar, "LEFT", width * frac, bar.Spark.offsetY or 0)
        end
    else
        SetBlizzardFillHidden(d, false)
        Hide(d.fill)
    end

    -- name text (batch counter, target name); only on bars that show their name
    if bar.Text and bar.Text:IsShown() and live then
        -- no "(1)" counter on a single craft
        local want = NameText(d, left and items and items > 1 and item, items)
        if want then
            local cur = bar.Text:GetText()
            -- only replace Blizzard's spell name (or our own earlier text), never "Interrupted" etc.
            if Plain(cur) and cur ~= want and (cur == cast.text or cur == d.lastName) then
                bar.Text:SetText(want)
            end
            d.lastName = want
        end
    end

    -- time text
    local timeText
    if left then
        timeText = Fmt(left) .. " / " .. Fmt(total)
    elseif db.castTime and live then
        local remaining = casting and (maxValue - value) or value
        timeText = Fmt(math.max(0, remaining)) .. " / " .. Fmt(maxValue)
    end
    if timeText then
        d.time:SetText(timeText)
        d.time:Show()
        SetBlizzardTimeHidden(d, true)
    else
        Hide(d.time)
        SetBlizzardTimeHidden(d, false)
    end

    -- icon (skip when Blizzard shows its own, e.g. bar locked to the player frame)
    -- during a batch the icon stays up between items (same item every time)
    if db.icon and (live or left) and cast.texture and not (bar.Icon and bar.Icon:IsShown()) then
        d.icon:Show()
    else
        Hide(d.icon)
    end

    -- latency box at the end of the bar
    if db.latency and live and not left and cast.lag and cast.lag > 0 and maxValue > 0 then
        local w = width * math.min(1, cast.lag / maxValue)
        d.lag:ClearAllPoints()
        local side = channeling and "LEFT" or "RIGHT"
        d.lag:SetPoint("TOP" .. side, bar, "TOP" .. side, 0, 0)
        d.lag:SetPoint("BOTTOM" .. side, bar, "BOTTOM" .. side, 0, 0)
        d.lag:SetWidth(math.max(1, w))
        d.lag:Show()
    else
        Hide(d.lag)
    end

    -- channel ticks
    if db.ticks and channeling and live and cast.ticks > 1 then
        if d.tickCount ~= cast.ticks or d.tickSeq ~= cast.seq then
            LayoutTicks(d, cast.ticks)
            d.tickCount, d.tickSeq = cast.ticks, cast.seq
        end
    elseif d.tickCount then
        LayoutTicks(d, 0)
        d.tickCount = nil
    end

    -- range colour, checked 5 times a second
    if db.range and live and cast.rangeUnit and not cast.isTradeSkill and C_Spell and C_Spell.IsSpellInRange then
        d.rangeWait = (d.rangeWait or 0) - (elapsed or 0)
        if d.rangeWait <= 0 then
            d.rangeWait = 0.2
            local ok, inRange = pcall(C_Spell.IsSpellInRange, cast.spellID, cast.rangeUnit)
            if ok and Plain(inRange) then SetTint(d, inRange == false) end
        end
        if d.tinted then bar:SetStatusBarColor(RANGE_COLOR[1], RANGE_COLOR[2], RANGE_COLOR[3]) end
    else
        SetTint(d, false)
    end
end

local function Decorate(bar)
    if not bar or decorated[bar] or not bar.HookScript then return end
    local d = { bar = bar, ticks = {} }
    decorated[bar] = d
    d.frame = CreateFrame("Frame", nil, bar)
    d.frame:SetAllPoints(bar)
    d.time = d.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d.time:SetPoint("BOTTOM", bar, "TOP", 0, 5)
    d.time:Hide()
    d.icon = d.frame:CreateTexture(nil, "ARTWORK")
    d.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    d.icon:Hide()
    d.fill = bar:CreateTexture(nil, "ARTWORK", nil, 1)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(CRAFT_FILL)
    if info and info.file then
        d.fill:SetTexture(info.file)
        d.atlas = { l = info.leftTexCoord, r = info.rightTexCoord, t = info.topTexCoord, b = info.bottomTexCoord }
    else
        d.fill:SetColorTexture(1, 0.7, 0, 1) -- crafting yellow if the atlas is missing
    end
    d.fill:Hide()
    d.lag = bar:CreateTexture(nil, "ARTWORK", nil, 2)
    d.lag:SetColorTexture(1, 0, 0, 0.55)
    d.lag:Hide()
    bar:HookScript("OnUpdate", function(_, elapsed) Update(d, elapsed) end)
    bar:HookScript("OnHide", function() HideAll(d) end)
end

-- refresh after an option changes
function ns.Refresh()
    for _, d in pairs(decorated) do HideAll(d) end
    if gcd and not ns.DB().gcd then gcd:Hide() end
end

-- events --------------------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ns.eventFrame = ev
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    if event == "CURRENT_SPELL_CAST_CHANGED" then
        lastCastChange = GetTime()
    elseif event == "UNIT_SPELLCAST_SENT" then
        -- unit, target name, castGUID, spellID
        sent = { time = lastCastChange or GetTime(), target = a2, castGUID = a3, spellID = a4 }
        lastCastChange = nil
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        OnCastStart(event, a2, a3)
        CheckGCD(a3)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        ns.Craft.OnSucceeded(a3, a2)
        CheckGCD(a3)
    elseif event == "UNIT_SPELLCAST_STOP" then
        ns.Craft.OnStop(a2)
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
        ns.Craft.OnFailed(a2, event)
    elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        local _, _, _, startT, endT = ReadCast(true)
        if startT then cast.duration = endT - startT end
    end
end)

local function HookCraftAPI()
    if not C_TradeSkillUI then return end
    for _, fn in ipairs({ "CraftRecipe", "CraftEnchant", "CraftSalvage" }) do
        if C_TradeSkillUI[fn] then
            hooksecurefunc(C_TradeSkillUI, fn, function(recipeID, count) ns.Craft.OnCreate(recipeID, count) end)
        end
    end
end

ns.OnLogin(function()
    for id, n in pairs(TICKS) do
        local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
        if name then ticksByName[name] = n end
    end
    ev:RegisterEvent("CURRENT_SPELL_CAST_CHANGED")
    for _, e in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START",
        "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_STOP",
        "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
        ev:RegisterUnitEvent(e, "player")
    end
    HookCraftAPI()
    Decorate(PlayerCastingBarFrame)
    Decorate(OverlayPlayerCastingBarFrame) -- used over the professions window when the bar is locked to the player frame
    if PlayerCastingBarFrame then CreateGCD(PlayerCastingBarFrame) end
    -- a cast already running at /reload (and the batch it belongs to)
    ns.Craft.Restore()
    if UnitCastingInfo("player") then
        local _, _, _, _, _, _, castGUID, _, spellID = UnitCastingInfo("player")
        OnCastStart("UNIT_SPELLCAST_START", Plain(castGUID) and castGUID or nil, Plain(spellID) and spellID or nil)
    end
end)

-- /dcb debug: print and keep a snapshot in SavedVariables
function ns.Debug()
    local snap = { time = date("%Y-%m-%d %H:%M:%S"), cast = {}, bars = {} }
    for k, v in pairs(cast) do if Plain(v) and type(v) ~= "table" then snap.cast[k] = v end end
    local batch, pend = ns.Craft.State()
    snap.batch = batch and { spellID = batch.spellID, total = batch.total, done = batch.done, duration = batch.duration } or "none"
    snap.pending = pend and pend.count or "none"
    local api = C_TradeSkillUI and C_TradeSkillUI.GetRemainingRecasts
    snap.remainingRecasts = api and tostring(api()) or "no api"
    for bar, d in pairs(decorated) do
        local info = {
            shown = bar:IsShown(), width = bar:GetWidth(), height = bar:GetHeight(),
            scale = bar:GetScale(), casting = tostring(bar.casting), channeling = tostring(bar.channeling),
            look = tostring(bar.look), attached = tostring(bar.attachedToPlayerFrame),
            textShown = bar.Text and bar.Text:IsShown(), blizzardIcon = bar.Icon and bar.Icon:IsShown(),
            castTimeShown = bar.CastTimeText and bar.CastTimeText:IsShown(),
            textBox = bar.TextBorder and bar.TextBorder:IsShown(),
        }
        snap.bars[bar:GetName() or "?"] = info
        ns.Print(string.format("%s shown=%s %dx%d look=%s attached=%s casting=%s",
            bar:GetName() or "?", tostring(info.shown), info.width, info.height, info.look, info.attached, info.casting))
    end
    ns.Print(string.format("batch=%s remainingRecasts=%s gcd=%s", batch and (batch.done .. "/" .. batch.total) or "none",
        snap.remainingRecasts, gcd and "yes" or "unavailable"))
    ns.DB().debugSnapshot = snap
    ns.Print("saved; /reload to write it to disk.")
end
