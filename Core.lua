-- Dan's Cast Bar: settings, login hook, log, slash command
local _, ns = ...

ns.TITLE = "Dan's Cast Bar"

-- Every feature has its own checkbox. Order = order on the options page.
ns.FEATURES = {
    { key = "merge", label = "Crafting: one bar for the whole batch",
      desc = "When you create several items, the bar fills once over all of them and shows the time left for the whole batch and how many crafts are left, the current one included: (5), (4)... (1). A single craft gets the same bar, without the counter." },
    { key = "castTime", label = "Cast time",
      desc = "Time left / total time above the bar (replaces Blizzard's own cast time text while it's on)." },
    { key = "icon", label = "Spell icon",
      desc = "The spell's icon on the left of the bar; when crafting, the icon of the item you make." },
    { key = "targetName", label = "Target name",
      desc = "Who you're casting at, after the spell name (Spell -> Target)." },
    { key = "latency", label = "Latency",
      desc = "A red part at the end of the bar for your lag: once the fill reaches it you can already start the next cast." },
    { key = "range", label = "Range colour",
      desc = "The bar turns red while your target is out of range of the spell you're casting." },
    { key = "ticks", label = "Channel ticks",
      desc = "Marks on the bar for each tick of channelled spells (Drain Life, Mind Flay, Blizzard, Arcane Missiles...)." },
    { key = "gcd", label = "Global cooldown spark",
      desc = "A small spark runs along the top of the cast bar during the global cooldown, also for instant spells." },
}

ns.DEFAULTS = { log = {} }
for _, f in ipairs(ns.FEATURES) do ns.DEFAULTS[f.key] = true end

function ns.Print(msg)
    print("|cff69ccf0Dan's Cast Bar:|r " .. msg)
end

function ns.LoadSettings()
    local db = type(DansCastBarDB) == "table" and DansCastBarDB or {}
    DansCastBarDB = db
    for k, v in pairs(ns.DEFAULTS) do
        if type(db[k]) ~= type(v) then
            db[k] = type(v) == "table" and {} or v
        end
    end
    ns.db = db
end

function ns.DB()
    if not ns.db then ns.LoadSettings() end
    return ns.db
end

function ns.ResetSettings()
    local log = ns.DB().log
    wipe(DansCastBarDB)
    ns.LoadSettings()
    ns.db.log = log
    if ns.Refresh then ns.Refresh() end
end

-- small event log in SavedVariables, so crafting behaviour can be checked after a /reload
function ns.Log(msg)
    local log = ns.DB().log
    log[#log + 1] = string.format("%s %.2f %s", date("%H:%M:%S"), GetTime(), msg)
    while #log > 60 do table.remove(log, 1) end
end

local loginHandlers = {}
function ns.OnLogin(fn) loginHandlers[#loginHandlers + 1] = fn end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        ns.LoadSettings()
        for _, fn in ipairs(loginHandlers) do fn() end
    end
end)

-- /dcb          options
-- /dcb log      last crafting / cast events
-- /dcb debug    print and save what the addon sees
SLASH_DANSCASTBAR1 = "/dcb"
SlashCmdList.DANSCASTBAR = function(msg)
    msg = strtrim((msg or ""):lower())
    if msg == "log" then
        local log = ns.DB().log
        if #log == 0 then ns.Print("log is empty.") return end
        for i = math.max(1, #log - 14), #log do print(log[i]) end
    elseif msg == "debug" then
        if ns.Debug then ns.Debug() end
    else
        if ns.OpenOptions then ns.OpenOptions() end
    end
end
