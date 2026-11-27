-- Dan's Cast Bar: tracks a batch of repeated crafts ("Create 5") so the bar can show the whole batch
local _, ns = ...

local Craft = {}
ns.Craft = Craft

local GAP = 1.5      -- seconds without a new craft before a batch counts as over (out of mats, moved...)
local PENDING = 5    -- a Create click is matched to a craft that starts within this many seconds

local batch          -- { spellID, total, done, duration, castGUID, casting, lastEnd }
local pending        -- { count, time } from the last Create click

local function Plain(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v))
end

-- C_TradeSkillUI.CraftRecipe / CraftEnchant / CraftSalvage(recipeID, count, ...): the batch size
function Craft.OnCreate(recipeID, count)
    count = Plain(count) and tonumber(count) or 1
    pending = { count = math.max(1, math.floor(count)), time = GetTime() }
    ns.Log(string.format("create recipe=%s count=%d", tostring(recipeID), pending.count))
end

local function RemainingRecasts()
    local api = C_TradeSkillUI and C_TradeSkillUI.GetRemainingRecasts
    if not api then return nil end
    local ok, n = pcall(api)
    if ok and Plain(n) then return n end
end

function Craft.End(why)
    if batch then
        ns.Log(string.format("batch end (%s) done=%d/%d", why, batch.done, batch.total))
    end
    batch = nil
end

-- /reload in the middle of a batch: the batch is saved at logout and picked up again at login,
-- with the item count corrected from the game's own count of crafts still to go.
local RESTORE_WINDOW = 120 -- seconds a saved batch stays valid (GetTime keeps running across a /reload)

local saver = CreateFrame("Frame")
saver:RegisterEvent("PLAYER_LOGOUT")
saver:SetScript("OnEvent", function()
    local db = ns.DB()
    if batch and batch.done < batch.total then
        db.batch = { spellID = batch.spellID, total = batch.total, done = batch.done,
                     duration = batch.duration, casting = batch.casting, savedAt = GetTime() }
    else
        db.batch = nil
    end
end)

function Craft.Restore()
    local db = ns.DB()
    local saved = db.batch
    db.batch = nil
    if type(saved) ~= "table" or type(saved.savedAt) ~= "number" or type(saved.total) ~= "number" then return end
    local now = GetTime()
    if now < saved.savedAt or now - saved.savedAt > RESTORE_WINDOW then return end
    local _, _, _, _, _, isTradeSkill, _, _, spellID = UnitCastingInfo("player")
    local castingIt = Plain(spellID) and spellID == saved.spellID and isTradeSkill
    local done = saved.done
    local rr = RemainingRecasts()
    if castingIt then
        -- a craft finished during the loading screen still counts
        if rr then done = math.max(done, saved.total - rr - 1) end
        if saved.casting == false then done = math.max(done, saved.done) end
    end
    done = math.max(0, math.min(done, saved.total - 1))
    batch = { spellID = saved.spellID, total = saved.total, done = done, duration = saved.duration,
              casting = false, lastEnd = now }
    -- a batch that isn't being cast any more is dropped by Active() after GAP seconds
    ns.Log(string.format("batch restored after reload %d/%d (recasts=%s, casting=%s)",
        done + 1, saved.total, tostring(rr), tostring(castingIt and true or false)))
end

-- every player cast start (not channels)
function Craft.OnCastStart(spellID, castGUID, isTradeSkill, duration)
    if not isTradeSkill then
        if batch then Craft.End("other spell") end
        return
    end
    local now = GetTime()
    if batch and batch.spellID == spellID and batch.done < batch.total
        and (batch.casting or now - batch.lastEnd <= GAP) then
        batch.duration, batch.castGUID, batch.casting = duration, castGUID, true
        ns.Log(string.format("batch next %d/%d recasts=%s", batch.done + 1, batch.total, tostring(RemainingRecasts())))
        return
    end
    local total, source
    if pending and now - pending.time <= PENDING then
        total, source = pending.count, "create"
    else
        local rr = RemainingRecasts()
        total, source = (rr or 0) + 1, "recasts"
    end
    pending = nil
    batch = { spellID = spellID, total = total, done = 0, duration = duration,
              castGUID = castGUID, casting = true, lastEnd = now }
    ns.Log(string.format("batch start spell=%s total=%d (%s) dur=%.2f recasts=%s",
        tostring(spellID), total, source, duration, tostring(RemainingRecasts())))
end

function Craft.OnSucceeded(spellID, castGUID)
    if not batch or spellID ~= batch.spellID then return end
    batch.done = batch.done + 1
    batch.casting, batch.lastEnd = false, GetTime()
    if batch.done >= batch.total then Craft.End("all done") end
end

function Craft.OnStop(castGUID)
    if batch and castGUID == batch.castGUID then
        batch.casting, batch.lastEnd = false, GetTime()
    end
end

-- INTERRUPTED / FAILED for the craft being cast (other FAILED events are ignored)
function Craft.OnFailed(castGUID, event)
    if batch and castGUID == batch.castGUID then Craft.End(event) end
end

-- The batch being shown, or nil. Only batches of 2+ items are merged.
function Craft.Active()
    if not batch then return nil end
    if not batch.casting and GetTime() - batch.lastEnd > GAP then
        Craft.End("gap")
        return nil
    end
    if batch.total < 2 then return nil end
    return batch
end

-- Numbers for the bar. castLeft = time left on the current item (from the cast bar).
-- Returns timeLeft, totalTime, fraction done (0..1), current item number.
function Craft.Progress(castLeft)
    local b = Craft.Active()
    if not b then return nil end
    local total = b.total * b.duration
    local left
    if b.casting then
        left = math.max(0, castLeft or 0) + (b.total - b.done - 1) * b.duration
    else
        left = (b.total - b.done) * b.duration
    end
    left = math.min(left, total)
    local frac = total > 0 and (total - left) / total or 0
    return left, total, frac, math.min(b.done + 1, b.total), b.total
end

function Craft.State()
    return batch, pending
end
