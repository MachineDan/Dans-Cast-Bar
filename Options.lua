-- Dan's Cast Bar: options page (Esc > Options > AddOns)
local _, ns = ...

local panel, category
local checks = {}

local function Refresh()
    if not panel then return end
    local db = ns.DB()
    for key, check in pairs(checks) do check:SetChecked(db[key]) end
end
ns.RefreshOptions = Refresh

local function AddCheck(y, feature)
    local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, y)
    local text = check.Text or check.text
    text:SetFontObject("GameFontNormal")
    text:SetText(feature.label)
    local d = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    d:SetPoint("TOPLEFT", check, "BOTTOMLEFT", 28, 2)
    d:SetPoint("RIGHT", panel, "RIGHT", -20, 0)
    d:SetJustifyH("LEFT")
    d:SetTextColor(0.72, 0.72, 0.72)
    d:SetText(feature.desc)
    check:SetScript("OnClick", function(self)
        ns.DB()[feature.key] = self:GetChecked() and true or false
        ns.Refresh()
    end)
    checks[feature.key] = check
end

function ns.OpenOptions()
    if category and Settings and Settings.OpenToCategory then Settings.OpenToCategory(category:GetID()) end
end

ns.OnLogin(function()
    panel = CreateFrame("Frame", "DansCastBarOptionsPanel", UIParent)
    panel.name = ns.TITLE

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(ns.TITLE)
    local intro = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    intro:SetPoint("RIGHT", panel, "RIGHT", -130, 0)
    intro:SetJustifyH("LEFT")
    intro:SetText("Extras on the default cast bar. Its shape, size and place stay as set in Edit Mode."
        .. " Changes apply from your next cast.")

    local y = -64
    for _, feature in ipairs(ns.FEATURES) do
        AddCheck(y, feature)
        y = y - 46
    end

    local help = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    help:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, y - 6)
    help:SetPoint("RIGHT", panel, "RIGHT", -20, 0)
    help:SetJustifyH("LEFT")
    help:SetTextColor(0.72, 0.72, 0.72)
    help:SetText("In chat: /dcb opens this page, /dcb log shows the last crafting events, /dcb debug saves what the addon sees.")

    local defaults = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    defaults:SetSize(96, 22)
    defaults:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -14)
    defaults:SetText(DEFAULTS or "Defaults")
    defaults:SetScript("OnClick", function()
        ns.ResetSettings()
        Refresh()
        ns.Print("settings reset to defaults.")
    end)

    panel:SetScript("OnShow", Refresh)
    category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
end)
