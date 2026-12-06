-- Offline tests for Dan's Cast Bar. Run from the repo root: luajit tests/test_castbar.lua
local checks, failures = 0, 0
local function Eq(a, b, msg)
    checks = checks + 1
    if a ~= b then failures = failures + 1 io.write("FAIL " .. msg .. ": expected [" .. tostring(b) .. "] got [" .. tostring(a) .. "]\n") end
end

-- Fake WoW API ---------------------------------------------------------------------------------
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
date = os.date
SlashCmdList = {}
print = function() end
local now = 100
GetTime = function() return now end
issecretvalue = function() return false end

local Frame = {}
Frame.__index = function(self, k)
    if Frame[k] then return Frame[k] end
    if type(k) == "string" and k:match("^%u") and k ~= "Text" and k ~= "Spark" and k ~= "Icon"
        and k ~= "CastTimeText" and k ~= "TextBorder" then return function() end end
end
local function New(kind) return setmetatable({ kind = kind, scripts = {}, hooks = {}, events = {}, shown = kind ~= "Texture" or nil, alpha = 1 }, Frame) end
function Frame:SetScript(n, fn) self.scripts[n] = fn end
function Frame:HookScript(n, fn) self.hooks[n] = self.hooks[n] or {} table.insert(self.hooks[n], fn) end
function Frame:RegisterEvent(e) self.events[e] = true end
function Frame:RegisterUnitEvent(e) self.events[e] = true end
function Frame:Show() self.shown = true end
function Frame:Hide() self.shown = false if self.hooks.OnHide then for _, f in ipairs(self.hooks.OnHide) do f(self) end end end
function Frame:IsShown() return self.shown and true or false end
function Frame:SetShown(v) if v then self:Show() else self:Hide() end end
function Frame:SetText(t) self.text = t end
function Frame:GetText() return self.text end
function Frame:SetAlpha(a) self.alpha = a end
function Frame:GetAlpha() return self.alpha end
function Frame:SetWidth(w) self.w = w end
function Frame:GetWidth() return self.w or 0 end
function Frame:GetHeight() return self.h or 0 end
function Frame:SetSize(w, h) self.w, self.h = w, h end
function Frame:SetTexCoord(...) self.coords = { ... } end
function Frame:SetTexture(t) self.texture = t end
function Frame:SetPoint(...) self.point = { ... } end
function Frame:SetStatusBarColor(r, g, b) self.color = { r, g, b } end
function Frame:CreateFontString() return New("FontString") end
function Frame:CreateTexture() local t = New("Texture") t.shown = true return t end
function Frame:GetStatusBarTexture() self.fillTex = self.fillTex or New("Texture") return self.fillTex end
function Frame:SetChecked(v) self.checked = v end
function Frame:GetChecked() return self.checked end
CreateFrame = function(kind) local f = New(kind) if kind == "CheckButton" then f.Text = New("FontString") end return f end
hooksecurefunc = function(t, name, fn)
    local orig = t[name]
    t[name] = function(...) local r = { orig(...) } fn(...) return unpack(r) end
end
UIParent = New("Frame")
Enum = { StatusBarTimerDirection = { ElapsedTime = 0 }, StatusBarInterpolation = { Immediate = 0 } }
Settings = { RegisterCanvasLayoutCategory = function() return { GetID = function() return 1 end } end, RegisterAddOnCategory = function() end }
C_Spell = { GetSpellName = function(id) return ({ [689] = "Drain Life" })[id] end,
            IsSpellInRange = function() return state.inRange end,
            GetSpellCooldown = function() return nil end }
C_Texture = { GetAtlasInfo = function() return { file = 123, leftTexCoord = 0.1, rightTexCoord = 0.5, topTexCoord = 0, bottomTexCoord = 1 } end }
state = { inRange = true, recasts = 0 }
C_TradeSkillUI = { CraftRecipe = function() end, GetRemainingRecasts = function() return state.recasts end,
    GetRecipeOutputItemData = function(id) if id == 3915 then return { icon = 1, itemID = 2576 } end end }
C_Item = { GetItemIconByID = function(id) return id == 2576 and 135022 or nil end }
UnitExists = function(u) return u == "target" or u == "player" end
UnitName = function(u) if u == "target" then return "Hogger" end if u == "player" then return "Dan", "Lamachine" end end
local castInfo, channelInfo
UnitCastingInfo = function() if castInfo then return unpack(castInfo) end end
UnitChannelInfo = function() if channelInfo then return unpack(channelInfo) end end

-- Blizzard's player cast bar, reduced to what the addon reads
local function MakeBar(name)
    local b = New("StatusBar")
    b.w, b.h = 208, 11
    b.Text = New("FontString") b.Text.shown = true
    b.Spark = New("Texture")
    b.Icon = New("Texture") b.Icon.shown = false
    b.CastTimeText = New("FontString")
    b.TextBorder = New("Texture") b.TextBorder.shown = true
    b.GetName = function() return name end
    return b
end
PlayerCastingBarFrame = MakeBar("PlayerCastingBarFrame")
OverlayPlayerCastingBarFrame = MakeBar("OverlayPlayerCastingBarFrame")
local bar = PlayerCastingBarFrame

-- load the addon; Core's event frame is the first frame it creates
local ns, coreFrame, logoutFrame = {}, nil, nil
do
    local orig = CreateFrame
    local n = 0
    CreateFrame = function(kind) local f = orig(kind) n = n + 1 if n == 1 then coreFrame = f elseif n == 2 then logoutFrame = f end return f end
    for _, f in ipairs({ "Core.lua", "Craft.lua", "Bar.lua", "Options.lua" }) do assert(loadfile(f))("DansCastBar", ns) end
    CreateFrame = orig
end
coreFrame.scripts.OnEvent(coreFrame, "PLAYER_LOGIN")
local ev = ns.eventFrame
local function Fire(event, ...) ev.scripts.OnEvent(ev, event, ...) end
local function Tick(dt)
    now = now + (dt or 0)
    for _, f in ipairs(bar.hooks.OnUpdate or {}) do f(bar, dt or 0) end
end
local d = ns.decorated[bar]
Eq(d ~= nil, true, "player bar decorated")
Eq(ns.decorated[OverlayPlayerCastingBarFrame] ~= nil, true, "overlay bar decorated")

-- Blizzard bar simulation
local function BlizzStart(dur, text)
    bar.casting, bar.channeling, bar.value, bar.maxValue = true, nil, 0, dur
    bar.Text.text = text
    bar:Show()
end

-- 1. normal cast: time text, icon, latency, target name ------------------------------------------
Fire("CURRENT_SPELL_CAST_CHANGED")
now = now + 0.1
Fire("UNIT_SPELLCAST_SENT", "player", "Hogger", "guid1", 133)
castInfo = { "Fireball", "Fireball", 135812, now * 1000, (now + 2.5) * 1000, false, "guid1", false, 133 }
Fire("UNIT_SPELLCAST_START", "player", "guid1", 133)
BlizzStart(2.5, "Fireball")
bar.value = 1.0
Tick(0)
Eq(d.time:IsShown(), true, "cast time shown")
Eq(d.time.text, "1.5 / 2.5", "cast time text")
Eq(bar.CastTimeText.alpha, 0, "Blizzard cast time hidden under ours")
Eq(d.icon:IsShown(), true, "icon shown")
Eq(d.icon.texture, 135812, "icon texture")
Eq(bar.Text.text, "Fireball -> Hogger", "target name after spell")
Eq(d.lag:IsShown(), true, "latency box shown")
Eq(d.lag.point[1]:match("RIGHT$") ~= nil, true, "latency at the end of a cast")
Eq(math.floor(d.lag.w + 0.5), math.floor(208 * 0.1 / 2.5 + 0.5), "latency width")
-- out of range -> red
state.inRange = false
Tick(0.25)
Eq(bar.color and bar.color[2], 0.3, "out of range tints the bar")
state.inRange = true
Tick(0.25)
Eq(bar.color and bar.color[2], 1, "back in range restores colour")
-- options off
local db = ns.DB()
db.castTime, db.icon, db.targetName, db.latency = false, false, false, false
ns.Refresh()
bar.Text.text = "Fireball"
Tick(0.01)
Eq(d.time:IsShown(), false, "cast time off")
Eq(bar.CastTimeText.alpha, 1, "Blizzard cast time back when ours is off")
Eq(d.icon:IsShown(), false, "icon off")
Eq(d.lag:IsShown(), false, "latency off")
Eq(bar.Text.text, "Fireball", "no target name when off")
db.castTime, db.icon, db.targetName, db.latency = true, true, true, true
-- interrupted text is never overwritten
bar.Text.text = "Interrupted"
Tick(0.01)
Eq(bar.Text.text, "Interrupted", "Interrupted text kept")
bar.casting = nil
bar:Hide()

-- 2. channel ticks --------------------------------------------------------------------------------
channelInfo = { "Drain Life", "Drain Life", 136169, now * 1000, (now + 5) * 1000, false, false, 689 }
Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "guid2", 689)
bar.casting, bar.channeling, bar.value, bar.maxValue = nil, true, 5, 5
bar.Text.text = "Drain Life"
bar:Show()
Tick(0)
local shownTicks = 0
for _, t in ipairs(d.ticks) do if t:IsShown() then shownTicks = shownTicks + 1 end end
Eq(shownTicks, 4, "5-tick channel draws 4 marks")
Eq(d.time.text, "5.0 / 5.0", "channel time counts down")
bar.channeling = nil
Tick(0)
shownTicks = 0
for _, t in ipairs(d.ticks) do if t:IsShown() then shownTicks = shownTicks + 1 end end
Eq(shownTicks, 0, "ticks hidden after channel")
bar:Hide()
channelInfo = nil

-- 3. crafting a batch of 3 -----------------------------------------------------------------------
C_TradeSkillUI.CraftRecipe(3915, 3)
local function CraftItem(i)
    castInfo = { "Linen Shirt", "Linen Shirt", 132882, now * 1000, (now + 2) * 1000, true, "craft" .. i, false, 3915 }
    Fire("UNIT_SPELLCAST_START", "player", "craft" .. i, 3915)
    BlizzStart(2, "Linen Shirt")
end
CraftItem(1)
bar.value = 0.5
Tick(0)
Eq(d.time.text, "5.5 / 6.0", "batch time left on item 1")
Eq(bar.Text.text, "Linen Shirt (3)", "batch counter in the name")
Eq(d.icon.texture, 135022, "crafting shows the made item's icon")
Eq(d.time.point[1], "BOTTOM", "timer above the bar")
Eq(bar.fillTex.alpha, 0, "Blizzard fill hidden while merging")
Eq(d.fill:IsShown(), true, "batch fill shown")
Eq(math.floor(d.fill.w + 0.5), math.floor(208 * 0.5 / 6 + 0.5), "batch fill width")
Eq(d.fill.coords[1], 0.1, "fill uses the atlas coords")
-- item 1 done
bar.value = 2
bar.casting = nil
Fire("UNIT_SPELLCAST_STOP", "player", "craft1", 3915)
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "craft1", 3915)
Tick(0.3)
Eq(d.time.text, "4.0 / 6.0", "between items the time waits at 4.0")
Eq(d.icon:IsShown(), true, "icon stays up between batch items")
Eq(bar.fillTex.alpha, 0, "Blizzard fill stays hidden between items")
CraftItem(2)
bar.value = 1
Tick(0)
Eq(d.time.text, "3.0 / 6.0", "item 2 halfway")
Eq(bar.Text.text, "Linen Shirt (2)", "counter item 2")
Eq(bar.Spark.point and math.floor(bar.Spark.point[4] + 0.5), math.floor(208 * 3 / 6 + 0.5), "spark follows the batch")
bar.casting = nil
Fire("UNIT_SPELLCAST_STOP", "player", "craft2", 3915)
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "craft2", 3915)
CraftItem(3)
bar.value = 1.5
Tick(0)
Eq(d.time.text, "0.5 / 6.0", "item 3")
Eq(bar.Text.text, "Linen Shirt (1)", "last craft shows (1)")
Fire("UNIT_SPELLCAST_STOP", "player", "craft3", 3915)
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "craft3", 3915)
bar.casting = nil
Tick(0)
Eq(ns.Craft.Active(), nil, "batch over after 3")
Eq(bar.fillTex.alpha, 1, "Blizzard fill restored after the batch")
Eq(d.fill:IsShown(), false, "batch fill hidden after the batch")
bar:Hide()

-- 4. batch that runs out of mats: ends after the gap ------------------------------------------------
C_TradeSkillUI.CraftRecipe(3915, 5)
CraftItem(1)
bar.value = 1
Tick(0)
Eq(d.time.text, "9.0 / 10.0", "5-item batch")
bar.casting = nil
Fire("UNIT_SPELLCAST_STOP", "player", "craft1", 3915)
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "craft1", 3915)
Tick(2)
Eq(ns.Craft.Active(), nil, "batch dropped after 2 s without a new craft")
Eq(bar.fillTex.alpha, 1, "fill restored after gap")

-- 5. interrupted batch ----------------------------------------------------------------------------
C_TradeSkillUI.CraftRecipe(3915, 4)
CraftItem(1)
Tick(0)
Eq(ns.Craft.Active() ~= nil, true, "batch running")
Fire("UNIT_SPELLCAST_FAILED", "player", "otherGUID", 133)
Eq(ns.Craft.Active() ~= nil, true, "FAILED of another spell ignored")
Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "craft1", 3915)
Eq(ns.Craft.Active(), nil, "interrupt ends the batch")
bar.casting = nil
bar:Hide()

-- 6. no Create click seen: batch size from GetRemainingRecasts -------------------------------------
now = now + 10
state.recasts = 2
CraftItem(1)
bar.value = 0
Tick(0)
Eq(d.time.text, "6.0 / 6.0", "batch of 3 from GetRemainingRecasts")
bar.casting = nil
Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "craft1", 3915)
state.recasts = 0
bar:Hide()

-- 7. single craft = same crafting bar (no counter), merge off = normal cast -------------------------
now = now + 10
C_TradeSkillUI.CraftRecipe(3915, 1)
CraftItem(1)
bar.value = 0.5
Tick(0)
Eq(d.time.text, "1.5 / 2.0", "single craft shows the normal time")
Eq(bar.fillTex.alpha, 0, "single craft uses the crafting fill like a batch")
Eq(d.fill.shown, true, "single craft draws our fill")
Eq(bar.Text.text, "Linen Shirt", "single craft: no (1) counter")
bar.casting = nil
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "craft1", 3915)
db.merge = false
C_TradeSkillUI.CraftRecipe(3915, 3)
CraftItem(1)
bar.value = 0.5
Tick(0)
Eq(d.time.text, "1.5 / 2.0", "merge off: per-item time")
Eq(bar.Text.text, "Linen Shirt", "merge off: no counter")
db.merge = true

-- 7b. bar locked to the player frame: name above, timer below
bar.look = "UNITFRAME"
CraftItem(2)
Tick(0)
Eq(d.time.point[1], "TOP", "timer below the bar when the name is above")
bar.look = nil
bar.casting = nil

-- 7c. /reload in the middle of a batch of 6 (item 2 casting)
db.merge = true
Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "craft2", 3915)
now = now + 10
C_TradeSkillUI.CraftRecipe(3915, 6)
CraftItem(1)
bar.casting = nil
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "craft1", 3915)
CraftItem(2)
Tick(0)
Eq(bar.Text.text, "Linen Shirt (5)", "before reload 2/6")
-- logout writes the batch; a new copy of the addon loads with the same SavedVariables
logoutFrame.scripts.OnEvent(logoutFrame, "PLAYER_LOGOUT")
local saved = DansCastBarDB
now = now + 3            -- loading screen; item 2 finished, item 3 is being cast
state.recasts = 3        -- items 4, 5, 6 still to go
castInfo = { "Linen Shirt", "Linen Shirt", 132882, now * 1000, (now + 2) * 1000, true, "craft3", false, 3915 }
local ns2, core2 = {}, nil
do
    local orig = CreateFrame
    local n = 0
    CreateFrame = function(kind) local f = orig(kind) n = n + 1 if n == 1 then core2 = f end return f end
    for _, f in ipairs({ "Core.lua", "Craft.lua", "Bar.lua", "Options.lua" }) do assert(loadfile(f))("DansCastBar", ns2) end
    CreateFrame = orig
end
bar.hooks.OnUpdate = nil
bar.hooks.OnHide = nil
DansCastBarDB = saved
core2.scripts.OnEvent(core2, "PLAYER_LOGIN")
BlizzStart(2, "Linen Shirt")
bar.value = 1
for _, f in ipairs(bar.hooks.OnUpdate or {}) do f(bar, 0) end
local d2 = ns2.decorated[bar]
Eq(bar.Text.text, "Linen Shirt (4)", "after reload the batch continues at 3/6")
Eq(d2.time.text, "7.0 / 12.0", "after reload the whole-batch time is back")
Eq(DansCastBarDB.batch, nil, "saved batch used once")
state.recasts = 0
bar.casting = nil
d = d2

-- 8. edit mode hides everything -----------------------------------------------------------------------
bar.isInEditMode = true
Tick(0)
Eq(d.time:IsShown(), false, "nothing in edit mode")
bar.isInEditMode = nil

-- 9. minutes format
Eq(ns.Fmt(75), "1:15", "minutes format")
Eq(ns.Fmt(5.04), "5.0", "seconds format")

io.write(string.format("%d checks, %d failures\n", checks, failures))
os.exit(failures == 0 and 0 or 1)
