local _, addon = ...

function addon.FormatRefreshAge(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 60 then return string.format("Updated %ds ago", seconds) end
    if seconds < 3600 then return string.format("Updated %dm ago", math.floor(seconds / 60)) end
    return string.format("Updated %dh ago", math.floor(seconds / 3600))
end

function addon.SetupRefreshAge(browse, label)
    local lastSuccess, ticker
    local function Render()
        label:SetText(lastSuccess and addon.FormatRefreshAge(GetTime() - lastSuccess) or "Not refreshed yet")
    end
    local function Stop()
        if ticker then ticker:Cancel(); ticker = nil end
    end
    local function Start()
        Stop()
        Render()
        if browse:IsVisible() then
            ticker = C_Timer.NewTicker(1, function()
                if browse:IsVisible() then Render() else Stop() end
            end)
        end
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    events:SetScript("OnEvent", function(_, event)
        if event ~= "LFG_LIST_SEARCH_RESULTS_RECEIVED" then return end
        -- Only a successful search response resets the clock. Filter toggles,
        -- individual player updates and failed searches never reset it.
        lastSuccess = GetTime()
        if browse:IsVisible() then Render() end
    end)
    browse:HookScript("OnShow", Start)
    browse:HookScript("OnHide", Stop)
    Start()
    return events
end
