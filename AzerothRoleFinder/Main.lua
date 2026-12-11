local _, addon = ...
local state = addon.NewState()
local buttons = {}
local browse, panel, countText, summaryText
local titleText
local emptyState
local summaryTooltip
local classLabel, roleLabel, resetButton
local modeButtons = {}
local demoCases, demoIndex = {}, 0
addon.demoMode = false
local demoPatterns = {
    { friend = true, guild = true, historyCount = 3 },
    { friend = true, guild = false, historyCount = 10 },
    { friend = false, guild = true, historyCount = 3 },
    { friend = false, guild = false, historyCount = 0 },
}
function addon.GetDemoCase(resultID)
    if not addon.demoMode or not resultID then return nil end
    local info = C_LFGList.GetSearchResultInfo(resultID)
    if not info or info.numMembers ~= 1 or info.hasSelf then return nil end
    if not demoCases[resultID] then
        demoIndex = demoIndex + 1
        demoCases[resultID] = demoPatterns[(demoIndex - 1) % #demoPatterns + 1]
    end
    return demoCases[resultID]
end
function addon.GetDemoDungeonHistory(resultID, now)
    if not addon.demoMode then return nil end
    local sample = addon.GetDemoCase(resultID)
    local entries = {}
    if not sample or type(now) ~= "number" then return entries end
    local names = {"Scholomance", "Stratholme", "Lower Blackrock Spire", "Upper Blackrock Spire",
        "Blackrock Depths", "Dire Maul (East)", "Dire Maul (West)", "Sunken Temple", "Zul'Farrak", "Maraudon"}
    for index = 1, sample.historyCount do
        local age = sample.historyCount == 3 and ({0, 86400, 3 * 86400})[index] or (index - 1) * 43200
        entries[index] = { name = names[index], lastSeen = now - age }
    end
    return entries
end
function addon.SetDemoMode(enabled)
    addon.demoMode = enabled == true
    demoCases, demoIndex = {}, 0
    if titleText then titleText:SetText("Azeroth RoleFinder" .. (addon.demoMode and " |cffffa500[DEMO]|r" or "")) end
    if addon.RefreshSocialRows then addon.RefreshSocialRows() end
    if addon.quickWhisper then addon.quickWhisper:Refresh() end
    if addon.RefreshPlayerAreaRows then addon.RefreshPlayerAreaRows() end
    if addon.RefreshDungeonHistoryRows then addon.RefreshDungeonHistoryRows() end
end
local installed, layoutBusy, queued, applying = false, false, false, false
local extraHeight = 220
local viewport, classToggle, classDivider, settingsButton
local styleButtons = {}
local UpdateLayout
local appliedCompact, appliedExpanded, appliedMode, appliedCollapsed
local collapseButton, resumeButton, onboarding, filterIndicator
local tourForcesExpand = false
local styleDisclosure
local function StyleName(id)
    return GetGeneralPlaystyleString and GetGeneralPlaystyleString(id) or ({"Learning", "Relaxed", "Competitive", "Carry"})[id]
end
local baseHeight
local lastProvider, lastSignature
local lastSnapshot, dirtyResults = {}, {}
local stats = { scans = 0, builds = 0, batches = 0 }
local lastError, stage = nil, "idle"
local blockedActions = {}
local blockedSearch, searchFailureSerial = nil, 0
local RenderBlockedSearch
local function IsSearchFunction(name)
    return name == "Search" or name == "Search()" or name == "C_LFGList.Search" or name == "C_LFGList.Search()"
end
-- Read-only probes: never reset Blizzard's variables to try to "clean" taint.
-- Writing searching=false here would itself taint the next native search.
local function SearchSecuritySnapshot()
    if type(issecurevariable) ~= "function" then return "Security probes unavailable" end
    local probes = {}
    local function Probe(object, key, label)
        if not object then return end
        local ok, secure, owner = pcall(issecurevariable, object, key)
        if ok and secure == false then probes[#probes+1] = label .. "=" .. tostring(owner or "unknown") end
    end
    Probe(_G, "LFGBrowse_DoSearch", "DoSearch")
    Probe(_G, "LFGBrowseFrame", "BrowseFrame")
    Probe(C_LFGList, "Search", "Search API")
    if installed then
        for _, key in ipairs({"searching", "searchFailed", "results", "SetSelectedSearchActivities", "UpdateResults"}) do
            Probe(browse, key, key)
        end
        Probe(browse.CategoryDropdown, "selectedCategoryID", "Category selection")
        Probe(browse.CategoryDropdown, "menuGenerator", "Category menu generator")
        Probe(browse.CategoryDropdown, "menuDescription", "Category menu description")
        Probe(browse.ActivityDropdown, "menuGenerator", "Activity menu generator")
        Probe(browse.ActivityDropdown, "selectedValues", "Activity selection")
        local values = browse.ActivityDropdown and browse.ActivityDropdown.selectedValues
        if type(values) == "table" then
            for index=1, math.min(#values, 100) do Probe(values, index, "Activity[" .. index .. "]") end
        end
    end
    return #probes > 0 and table.concat(probes, "; ") or "Watched search variables are secure"
end
local securityCheckpoints = {}
local menuRebuilds = {}
local function WatchNativeMenu(dropdown, name)
    if not dropdown or type(dropdown.SetupDropdown) ~= "function" or type(issecurevariable) ~= "function" then return end
    hooksecurefunc(dropdown, "SetupDropdown", function()
        local ok, secure, owner = pcall(issecurevariable, dropdown, "menuGenerator")
        if not ok or secure ~= false then return end
        local trace = type(debugstack) == "function" and debugstack(2, 20, 0):sub(1, 4000) or "Stack unavailable"
        local report = name .. " menu rebuilt with taint owner=" .. tostring(owner or "unknown") .. "\n" .. trace
        for _, previous in ipairs(menuRebuilds) do if previous == report then return end end
        if #menuRebuilds == 4 then table.remove(menuRebuilds, 1) end
        menuRebuilds[#menuRebuilds+1] = report
    end)
end
local function SecurityCheckpoint(label)
    if #securityCheckpoints == 12 then return end
    securityCheckpoints[#securityCheckpoints+1] = label .. ": " .. SearchSecuritySnapshot()
end
local profile = type(debugprofilestop) == "function" and debugprofilestop or nil
local filterTiming = { samples=0, total=0, last=0, maximum=0 }
local function RecordBlockedAction(event, addonName, functionName)
    addonName = type(addonName) == "string" and addonName or "unknown"
    functionName = type(functionName) == "string" and functionName or "unknown"
    local trace, security
    if IsSearchFunction(functionName) then
        trace = type(debugstack) == "function" and debugstack(3, 14, 0):sub(1, 4000) or "Stack unavailable"
        security = SearchSecuritySnapshot()
        blockedSearch = {addon=addonName, trace=trace, security=security}
        -- Keep the most recent failure through /reload so the diagnostic can be
        -- read from SavedVariables after the user recovers the native window.
        AzerothRoleFinderDiagnostics = {version=1, lastSearch={
            addon=addonName, func=functionName, trace=trace, security=security:sub(1, 4000),
            build="1.1.1", setup=table.concat(securityCheckpoints, "\n"):sub(1, 12000),
            menuRebuilds=table.concat(menuRebuilds, "\n---\n"),
            timestamp=type(time) == "function" and time() or 0,
        }}
        local serial = searchFailureSerial
        -- The event is synchronous: native DoSearch may still set searching=true
        -- after the blocked API returns. Paint once after that stack unwinds.
        C_Timer.After(0, function()
            if serial == searchFailureSerial and RenderBlockedSearch then RenderBlockedSearch() end
        end)
    end
    for _, action in ipairs(blockedActions) do
        if action.event == event and action.addon == addonName and action.func == functionName then
            action.count = action.count + 1
            action.stage, action.mode, action.visible = stage, state.mode, installed and browse:IsVisible() or false
            action.trace, action.security = trace, security
            return
        end
    end
    if #blockedActions == 10 then table.remove(blockedActions, 1) end
    blockedActions[#blockedActions+1] = {event=event, addon=addonName, func=functionName, count=1,
        stage=stage, mode=state.mode, visible=installed and browse:IsVisible() or false, trace=trace, security=security}
    if addonName == "AzerothRoleFinder" then
        print("Azeroth RoleFinder: Blizzard blocked " .. functionName .. ". Use /arf status for details.")
    end
end
function addon.GetSearchFailure()
    if not blockedSearch then return nil end
    return {addon=blockedSearch.addon, trace=blockedSearch.trace, security=blockedSearch.security}
end
function addon.GetActionDiagnostics()
    local copy = {}
    for index, action in ipairs(blockedActions) do
        copy[index] = {}
        for key, value in pairs(action) do copy[index][key] = value end
    end
    return copy
end
local roleLabels = { TANK = TANK or "Tank", HEALER = HEALER or "Healer", DAMAGER = DAMAGER or "DPS" }
local roleAtlases = {
    TANK = "groupfinder-icon-role-large-tank",
    HEALER = "groupfinder-icon-role-large-heal",
    DAMAGER = "groupfinder-icon-role-large-dps",
}
local events = CreateFrame("Frame")

local function ClassName(class)
    return LOCALIZED_CLASS_NAMES_MALE[class] or class
end

local function PlayerClass()
    if UnitClass then return select(2, UnitClass("player")) end
end

local function EmptyFilterHint()
    local view = addon.ViewState(state)
    local actions = {}
    if state.mode == "groups" then
        if next(view.roles) then actions[#actions + 1] = "changing Needs" end
        if view.excludeMyClass then
            local class = PlayerClass()
            actions[#actions + 1] = "turning off Exclude " .. (class and ClassName(class) or "my class")
        end
    else
        if next(state.classes) or next(state.excluded) then actions[#actions + 1] = "changing Class" end
        if next(view.roles) then actions[#actions + 1] = "changing Role" end
    end
    if next(view.styles) then actions[#actions + 1] = "changing Styles" end
    if #actions == 0 then return "Try adjusting your filters." end
    if #actions == 1 then return "Try " .. actions[1] .. "." end
    local last = table.remove(actions)
    return "Try " .. table.concat(actions, ", ") .. " or " .. last .. "."
end

local function HideSummaryTooltip()
    if summaryTooltip then summaryTooltip:Hide() end
end

local function ShowSummaryTooltip(surface)
    if not surface:IsVisible() then return end
    if not summaryTooltip then
        summaryTooltip = CreateFrame("GameTooltip", "AzerothRoleFinderFiltersTooltip", UIParent, "GameTooltipTemplate")
    end
    local view = addon.ViewState(state)
    local groups = state.mode == "groups"
    local classes, excluded, roles, styles = {}, {}, {}, {}
    for _, class in ipairs(addon.classOrder) do
        if state.classes[class] then classes[#classes + 1] = ClassName(class) end
        if state.excluded[class] then excluded[#excluded + 1] = ClassName(class) end
    end
    for _, role in ipairs(addon.roleOrder) do
        if view.roles[role] then roles[#roles + 1] = roleLabels[role] end
    end
    for id = 1, 4 do
        if view.styles[id] then styles[#styles + 1] = StyleName(id) end
    end
    summaryTooltip:SetOwner(surface, "ANCHOR_TOP")
    summaryTooltip:SetText(surface.isFilterStatus == true
        and (addon.IsPaused(state) and "Filters paused" or "Filters active") or "Active filters")
    if groups then
        summaryTooltip:AddLine("Needs: " .. (#roles > 0 and table.concat(roles, ", ") or "Any role"), 1, 1, 1, true)
        if view.excludeMyClass then
            local class = PlayerClass()
            summaryTooltip:AddLine("Excluded class: " .. (class and ClassName(class) or "My class"), 1, 0.4, 0.3, true)
        end
    else
        summaryTooltip:AddLine("Classes: " .. (#classes > 0 and table.concat(classes, ", ") or "All classes"), 1, 1, 1, true)
        if #excluded > 0 then summaryTooltip:AddLine("Excluded classes: " .. table.concat(excluded, ", "), 1, 0.4, 0.3, true) end
        summaryTooltip:AddLine("Roles: " .. (#roles > 0 and table.concat(roles, ", ") or "All roles"), 1, 1, 1, true)
    end
    summaryTooltip:AddLine("Styles: " .. (#styles > 0 and table.concat(styles, ", ") or "All styles"), 1, 1, 1, true)
    if addon.IsPaused(state) then
        summaryTooltip:AddLine("Filters paused. Selections are kept.", 1, 0.6, 0.15, true)
    elseif not addon.IsActive(state) then summaryTooltip:AddLine("No filters selected.", 0.7, 0.7, 0.7, true) end
    summaryTooltip:Show()
end

local function UpdateControls()
    -- Close stale details when a slash command, reset or mode change updates state.
    HideSummaryTooltip()
    local view = addon.ViewState(state)
    local groups = state.mode == "groups"
    for mode, button in pairs(modeButtons) do
        local selected = state.mode == mode
        button:SetText((selected and "|cffffd100" or "|cffffffff") .. (mode == "players" and "Players" or "Groups") .. "|r")
        button.modeIcon:SetVertexColor(selected and 1 or 0.8, selected and 0.82 or 0.8, selected and 0 or 0.8)
        button.activeBorder:SetShown(selected)
        button:SetButtonState("NORMAL")
    end
    for _, button in ipairs(buttons) do
        local values = button.kind == "classes" and state or view
        local selected = values[button.kind][button.key] == true
        button.selected:SetShown(selected)
        local excluded = button.kind == "classes" and state.excluded[button.key]
        button.excluded:SetShown(excluded == true)
        button.selected:SetShown(selected or excluded == true)
        button.selected:SetVertexColor(1, excluded and 0.1 or 0.78, excluded and 0.1 or 0.12)
        button.icon:SetDesaturated(not selected and not excluded)
        button.icon:SetAlpha(selected and 1 or 0.65)
    end
    for id, button in ipairs(styleButtons) do
        button:SetText((view.styles[id] and "|cffffd100" or "|cffffffff") .. StyleName(id) .. "|r")
    end
    if styleDisclosure then
        local count = 0
        for _ in pairs(view.styles) do count = count + 1 end
        styleDisclosure:SetText((view.stylesExpanded and "- Styles" or "+ Styles") .. (count > 0 and " (" .. count .. ")" or ""))
    end
    if classToggle then
        local class = PlayerClass()
        local active = state.groupFilters.excludeMyClass == true
        if class and classToggle.classToken ~= class then
            classToggle.icon:SetAtlas("groupfinder-icon-class-" .. string.lower(class), false)
            classToggle.classToken = class
        end
        classToggle.excluded:SetShown(active)
        classToggle.icon:SetDesaturated(not active)
        classToggle.icon:SetAlpha(active and 1 or 0.65)
        classToggle:SetBackdropBorderColor(active and 1 or 0.55, active and 0.1 or 0.43, active and 0.1 or 0.22, 1)
    end
    local paused = addon.IsPaused(state)
    for _, button in ipairs(buttons) do button:SetAlpha(paused and 0.45 or 1) end
    for _, button in ipairs(styleButtons) do button:SetAlpha(paused and 0.45 or 1) end
    if classToggle then classToggle:SetAlpha(paused and 0.45 or 1) end
    if resumeButton then resumeButton:SetShown(paused) end
    if filterIndicator then
        local visible = state.collapsed and not tourForcesExpand and addon.HasSelections(state)
        filterIndicator:SetShown(visible)
        for _, piece in ipairs(filterIndicator.pieces) do
            piece:SetVertexColor(paused and 0.55 or 1, paused and 0.55 or 0.82, paused and 0.55 or 0)
        end
    end
    if collapseButton then collapseButton:SetText(state.collapsed and not tourForcesExpand and "+" or "-") end
    if not summaryText then return end
    summaryText:SetPoint("RIGHT", panel, "RIGHT", paused and -215 or -145, 0)
    local classes, roles = {}, {}
    for _, class in ipairs(addon.classOrder) do
        if state.classes[class] then classes[#classes + 1] = ClassName(class) end
    end
    for _, role in ipairs(addon.roleOrder) do
        if view.roles[role] then roles[#roles + 1] = roleLabels[role] end
    end
    for _, class in ipairs(addon.classOrder) do
        if state.excluded[class] then classes[#classes + 1] = "No " .. ClassName(class) end
    end
    if groups then
        if view.excludeMyClass then
            local class = PlayerClass()
            summaryText:SetText("No " .. (class and ClassName(class) or "my class") .. " | " ..
                (#roles > 0 and table.concat(roles, ", ") or "All roles"))
        else
            summaryText:SetText(#roles > 0 and "Groups with room for " .. table.concat(roles, ", ") or "All groups")
        end
    else
        summaryText:SetText((#classes > 0 and table.concat(classes, ", ") or "All classes") .. " | " ..
            (#roles > 0 and table.concat(roles, ", ") or "All roles"))
    end
    if paused then
        summaryText:SetText("|cffffa500" .. (groups and "Groups" or "Players") .. " - Filters paused|r")
    elseif state.collapsed and not tourForcesExpand then
        summaryText:SetText((groups and "Groups: " or "Players: ") .. summaryText:GetText())
    end

end

local function ApplyFiltersInternal(force)
    stats.scans = stats.scans + 1
    local refreshOffset = browse.arfNewRefreshOffset
    browse.arfNewRefreshOffset = nil
    stage = "reading listings"
    local entries, shown, total, snapshot, roleCounts = addon.FilterResults(browse.results, state,
        C_LFGList.GetSearchResultInfo, C_LFGList.GetSearchResultPlayerInfo, C_LFGList.GetSearchResultMemberCounts, PlayerClass())
    if state.newMatches ~= false and browse.arfOrderNewMatches then entries = browse.arfOrderNewMatches(entries) end
    lastSnapshot = snapshot
    countText:SetText(string.format("%s: %d / %d", state.mode == "groups" and "Groups" or "Players", shown, total))
    for _, button in ipairs(buttons) do
        if button.kind == "roles" then
            button.roleCount = roleCounts[button.key]
            button.countLabel:SetText(tostring(button.roleCount))
        end
    end
    local filteredEmpty = shown == 0 and total > 0 and addon.IsActive(state)
    emptyState:SetShown(filteredEmpty)
    if filteredEmpty then
        emptyState.title:SetText(state.mode == "groups" and "No groups match your filters." or "No players match your filters.")
        emptyState.hint:SetText(EmptyFilterHint())
    end
    browse.NoResultsFound:SetShown(shown == 0 and not filteredEmpty)
    if shown == 0 and not filteredEmpty then
        browse.NoResultsFound:SetText(LFG_LIST_NO_RESULTS_FOUND or "No results found.")
    end
    -- Listing type is always filtered, even with no selected roles/classes.
    local signatureParts = {}
    for _, entry in ipairs(entries) do
        signatureParts[#signatureParts + 1] = tostring(entry.resultID) .. ":" .. tostring(entry.info.numMembers) .. ":" .. tostring(entry.info.hasSelf)
    end
    local signature = table.concat(signatureParts, ",")
    if not force and lastProvider == browse.ScrollBox:GetDataProvider() and signature == lastSignature then return end
    local previousOffset = refreshOffset or browse.ScrollBox:GetDerivedScrollOffset()

    -- Retain Blizzard's element factory, selection behavior and row click handlers.
    local provider = CreateTreeDataProvider()
    local subtree, category
    for _, entry in ipairs(entries) do
        local info = entry.info
        local nextCategory
        if not info.hasSelf then
            nextCategory = info.numMembers <= 1 and LFGVanillaBrowseDividerType.CategorySolo
                or LFGVanillaBrowseDividerType.CategoryGroup
        end
        if LFGVANILLA_SETTING_BROWSE_SHOW_COLLAPSIBLE_CATEGORIES and nextCategory then
            if category ~= nextCategory then
                category = nextCategory
                subtree = provider:Insert({ dividerType = nextCategory })
            end
        else
            subtree, category = nil, nil
        end
        local data = { index = entry.index, resultID = entry.resultID, category = nextCategory }
        (subtree or provider):Insert(data)
    end
    stats.builds = stats.builds + 1
    stage = "clearing selection"
    browse.selectionBehavior:ClearSelections()
    stage = "assigning filtered list"
    browse.ScrollBox:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
    -- Retaining a percentage moves the list when its length changes. Preserve the
    -- actual pixel offset, clamped to the shorter list, without interpolation.
    stage = "restoring scroll"
    local range = browse.ScrollBox:GetDerivedScrollRange()
    browse.ScrollBox:SetScrollPercentage(range > 0 and math.min(previousOffset / range, 1) or 0,
        ScrollBoxConstants.NoScrollInterpolation)
    lastProvider, lastSignature = provider, signature
    stage = "updating Blizzard buttons"
    browse:UpdateButtonState()
end

RenderBlockedSearch = function()
    if not blockedSearch or not installed or not browse:IsVisible() then return false end
    -- Cosmetic failure state only. Do not retry the protected call, alter native
    -- search flags, or show old cached results as the answer to a failed search.
    browse.SearchingSpinner:Hide()
    browse.NoResultsFound:Hide()
    countText:SetText("Search blocked - /reload")
    emptyState.title:SetText("The game blocked this search.")
    emptyState.hint:SetText("Type /reload, then use Blizzard's Refresh button.\n/arf trace shows the blocked search details.")
    emptyState.reset:Hide()
    emptyState:Show()
    return true
end

local function ApplyFilters(force)
    if not installed or not browse:IsVisible() or applying then return end
    if RenderBlockedSearch() then return end
    emptyState.reset:Show()
    if browse.searching or browse.searchFailed then
        if emptyState then emptyState:Hide() end
        countText:SetText(browse.searching and "Searching..." or "Search failed")
        return
    end
    applying = true
    local started = profile and profile()
    local ok, err = xpcall(function() ApplyFiltersInternal(force) end, function(errorMessage)
        return stage .. ": " .. tostring(errorMessage)
    end)
    -- Always release the guard. An error in the first empty-list render must not
    -- permanently disable every subsequent icon click and search refresh.
    applying = false
    if started then
        local duration = math.max(0, profile() - started)
        filterTiming.samples = filterTiming.samples + 1
        filterTiming.last, filterTiming.total = duration, filterTiming.total + duration
        filterTiming.maximum = math.max(filterTiming.maximum, duration)
    end
    if not ok then
        if emptyState then emptyState:Hide() end
        lastProvider, lastSignature = nil, nil
        countText:SetText("Filter error: /flfg status")
        if lastError ~= err then print("Azeroth RoleFinder: " .. err) end
        lastError = err
    else
        lastError, stage = nil, "idle"
    end
end

local function Refresh()
    UpdateControls()
    if UpdateLayout then UpdateLayout() end
    if onboarding then onboarding:RefreshStep() end
    if addon.RefreshNewMatches then addon.RefreshNewMatches() end
    -- Icon clicks filter the cached results once; they do not rebuild Blizzard's
    -- unfiltered list first or launch another server search.
    ApplyFilters(false)
end

local function ResetFilters()
    state = addon.ResetView(state)
    ForeverLFGFiltersSession = state
    Refresh()
end

local function CreateIcon(kind, key, label, atlas, x, y)
    local button = CreateFrame("Button", nil, panel, "BackdropTemplate")
    button:SetSize(30, 30)
    button:SetPoint("TOPLEFT", x, y)
    button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
    button:SetBackdropColor(0.06, 0.04, 0.02, 1)
    button:SetBackdropBorderColor(0.55, 0.43, 0.22, 1)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", 3, -3)
    button.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    button.icon:SetAtlas(atlas, false)
    button.selected = button:CreateTexture(nil, "OVERLAY")
    button.selected:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    button.selected:SetBlendMode("ADD")
    button.selected:SetVertexColor(1, 0.78, 0.12)
    button.selected:SetSize(53, 53)
    button.selected:SetPoint("CENTER")
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button.kind, button.key, button.layoutX = kind, key, x
    button.excluded = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    button.excluded:SetPoint("BOTTOMRIGHT", 2, -2)
    button.excluded:SetText("|cffff2020X|r")
    if kind == "roles" then
        button.countLabel = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        button.countLabel:SetPoint("LEFT", button, "RIGHT", 5, 0)
        button.countLabel:SetWidth(30)
        button.countLabel:SetJustifyH("LEFT")
        button.countLabel:SetShadowColor(0, 0, 0, 1)
        button.countLabel:SetShadowOffset(1, -1)
        button.countLabel:SetText("-")
    end
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouseButton)
        local values = kind == "classes" and state or addon.ViewState(state)
        if kind == "classes" and mouseButton == "RightButton" then
            state.excluded[key] = not state.excluded[key] or nil
            state.classes[key] = nil
        else
            if kind == "classes" then state.excluded[key] = nil end
            values[kind][key] = not values[kind][key] or nil
        end
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        Refresh()
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local values = kind == "classes" and state or addon.ViewState(state)
        GameTooltip:SetText(state.mode == "groups" and kind == "roles" and "Groups with room for " .. label or label)
        GameTooltip:AddLine(values[kind][key] and "Selected. Click to remove." or "Click to include. Multiple selections allowed.", 1, 0.82, 0, true)
        if kind == "roles" then
            if state.mode == "groups" then
                GameTooltip:AddLine(tostring(self.roleCount or 0) .. " groups have an open position for this role and match your other group filters.", 1, 0.82, 0, true)
                GameTooltip:AddLine("Multiple roles match any selected role. Availability comes from Blizzard's listing data, not a guarantee of acceptance.", 0.8, 0.8, 0.8, true)
            else
                GameTooltip:AddLine(tostring(self.roleCount or 0) .. " players match your class and style filters.", 1, 0.82, 0, true)
                GameTooltip:AddLine("Counts ignore the selected role. Multi-role players count in each declared role.", 0.8, 0.8, 0.8, true)
            end
        end
        if kind == "classes" then GameTooltip:AddLine("Right-click: exclude class (red X).", 1, 0.4, 0.3) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    buttons[#buttons + 1] = button
end

local function Label(text, x, y)
    local label = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(text)
    return label
end

UpdateLayout = function()
    if not installed or layoutBusy or InCombatLockdown() then return end
    layoutBusy = true
    local scale = state.compact and 0.85 or 1
    local expanded = addon.ViewState(state).stylesExpanded
    local groups = state.mode == "groups"
    local collapsed = state.collapsed and not tourForcesExpand
    local offset = groups and -7 or 28
    local layoutChanged = appliedCompact ~= state.compact or appliedExpanded ~= expanded or appliedMode ~= state.mode or appliedCollapsed ~= collapsed
    extraHeight = (collapsed and 86 or ((expanded and 196 or 170) + offset)) * scale
    if panel and layoutChanged then
        panel:SetScale(scale)
        panel:SetHeight(collapsed and 74 or ((expanded and 184 or 158) + offset))
        for _, button in pairs(modeButtons) do button:SetShown(not collapsed) end
        resetButton:SetShown(not collapsed)
        styleDisclosure:SetShown(not collapsed)
        roleLabel:SetShown(not collapsed)
        classLabel:SetShown(not groups and not collapsed)
        classLabel:SetPoint("TOPLEFT", 9, -42 - 28)
        roleLabel:SetText(groups and "Needs" or "Role")
        roleLabel:SetPoint("TOPLEFT", 9, -77 - offset)
        for _, button in ipairs(buttons) do
            if button.kind == "classes" then
                button:SetShown(not groups and not collapsed)
                button:SetPoint("TOPLEFT", button.layoutX, -33 - 28)
            else
                button:SetShown(not collapsed)
                button:SetPoint("TOPLEFT", button.layoutX, -68 - offset)
            end
        end
        resetButton:SetPoint("TOPRIGHT", -10, -71 - offset)
        styleDisclosure:SetPoint("TOPLEFT", 9, -103 - offset)
        for id, button in ipairs(styleButtons) do
            button:SetShown(expanded and not collapsed)
            button:SetPoint("TOPLEFT", 99 + ((id - 1) % 2) * 154, -103 - offset - math.floor((id - 1) / 2) * 26)
        end
        if classToggle then
            classToggle:SetShown(groups and not collapsed)
            classToggle:SetPoint("TOPLEFT", 285, -68 - offset)
            classDivider:SetShown(groups and not collapsed)
            classDivider:SetPoint("TOPLEFT", 274, -72 - offset)
        end
        local summaryY = collapsed and -49 or ((expanded and -166 or -140) - offset)
        if summaryText then summaryText:SetPoint("TOPLEFT", 10, summaryY) end
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", 16 / scale, -77 / scale)
        panel:SetPoint("TOPRIGHT", -16 / scale, -77 / scale)
    end
    if viewport and layoutChanged then
        viewport:SetPoint("TOPLEFT", browse, "TOPLEFT", 0, -extraHeight)
        browse.BackgroundArt:SetPoint("TOPLEFT", 4, -80 - extraHeight)
    end
    appliedCompact, appliedExpanded, appliedMode = state.compact, expanded, state.mode
    appliedCollapsed = collapsed
    local height = baseHeight + (browse:IsShown() and extraHeight or 0)
    if LFGParentFrame:GetHeight() ~= height then LFGParentFrame:SetHeight(height) end
    layoutBusy = false
end

local function Install()
    if installed or not LFGBrowseFrame or not LFGParentFrame then return end
    if not LFGBrowseFrame.ScrollBox or not LFGBrowseFrame.UpdateResults then return end
    if InCombatLockdown() then return end
    browse = LFGBrowseFrame
    -- Fail visibly instead of guessing at a different version's layout.
    if not browse.BackgroundArt or not browse.ScrollBox.AnchorOffsetTop then
        print("|cffffcc00Azeroth RoleFinder:|r Unsupported LFG layout. Please report your client version.")
        return
    end
    installed = true
    SecurityCheckpoint("Before addon UI installation")
    WatchNativeMenu(browse.CategoryDropdown, "Category")
    WatchNativeMenu(browse.ActivityDropdown, "Activity")
    baseHeight = LFGParentFrame:GetHeight()
    panel = CreateFrame("Frame", "ForeverLFGFiltersPanel", browse, "BackdropTemplate")
    panel:SetPoint("TOPLEFT", 16, -77)
    panel:SetPoint("TOPRIGHT", -16, -77)
    panel:SetHeight(208)
    panel:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    panel:SetBackdropBorderColor(0.65, 0.49, 0.23)
    titleText = Label("Azeroth RoleFinder" .. (addon.demoMode and " |cffffa500[DEMO]|r" or ""), 46, -14)
    classLabel = Label("Class", 9, -42)
    roleLabel = Label("Role", 9, -77)
    for _, mode in ipairs({"players", "groups"}) do
        local selectedMode = mode
        local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        button.mode = selectedMode
        button:SetHeight(22)
        -- Center the complete icon/text pair. A separate font string lets the
        -- native button keep its label while the white glyph is tinted per mode.
        local iconWidth = mode == "players" and 14 or 18
        button.modeLabel = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        button.modeLabel:SetPoint("CENTER", button, "CENTER", (iconWidth + 5) / 2, 0)
        button:SetFontString(button.modeLabel)
        button.modeIcon = button:CreateTexture(nil, "ARTWORK")
        button.modeIcon:SetSize(iconWidth, 14)
        button.modeIcon:SetPoint("RIGHT", button.modeLabel, "LEFT", -5, 0)
        button.modeIcon:SetTexture("Interface\\AddOns\\AzerothRoleFinder\\Assets\\Icon-" .. (mode == "players" and "Players" or "Groups") .. ".tga")
        button.activeBorder = CreateFrame("Frame", nil, button, "BackdropTemplate")
        button.activeBorder:SetPoint("TOPLEFT", -1, 1)
        button.activeBorder:SetPoint("BOTTOMRIGHT", 1, -1)
        button.activeBorder:SetBackdrop({edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8})
        button.activeBorder:SetBackdropBorderColor(1, 0.82, 0, 1)
        button.activeBorder:EnableMouse(false)
        if mode == "players" then
            button:SetPoint("TOPLEFT", 10, -35)
            button:SetPoint("TOPRIGHT", panel, "TOP", -2, -35)
        else
            button:SetPoint("TOPLEFT", panel, "TOP", 2, -35)
            button:SetPoint("TOPRIGHT", -10, -35)
        end
        button:SetScript("OnClick", function()
            if state.mode == selectedMode then return end
            state.mode = selectedMode
            ForeverLFGFiltersSession = state
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            Refresh()
        end)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(selectedMode == "players" and "Find players" or "Find a group")
            GameTooltip:AddLine(selectedMode == "players" and "Filter individual players by class, role and playstyle."
                or "Filter groups by available role positions and playstyle. Multiple roles match any selected role.", 1, 0.82, 0, true)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        modeButtons[mode] = button
    end
    for i, class in ipairs(addon.classOrder) do
        CreateIcon("classes", class, ClassName(class), "groupfinder-icon-class-" .. string.lower(class), 57 + (i - 1) * 36, -33)
    end
    for i, role in ipairs(addon.roleOrder) do
        CreateIcon("roles", role, roleLabels[role], roleAtlases[role], 57 + (i - 1) * 72, -68)
    end
    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    resetButton = reset
    reset:SetSize(76, 25)
    reset:SetPoint("TOPRIGHT", -10, -71)
    reset:SetText(RESET or "Reset")
    local badge = CreateFrame("Button", nil, panel)
    badge:SetSize(28, 28)
    badge:SetPoint("TOPLEFT", 12, -7)
    local badgeIcon = badge:CreateTexture(nil, "ARTWORK")
    badgeIcon:SetAllPoints()
    badgeIcon:SetTexture("Interface\\AddOns\\AzerothRoleFinder\\Assets\\Icon-Header.tga")
    badge:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Azeroth RoleFinder")
        GameTooltip:AddLine("Filter players or find groups with room for your role.", 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    reset:SetScript("OnClick", ResetFilters)
    styleDisclosure = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    styleDisclosure.isStyleDisclosure = true
    styleDisclosure:SetSize(85, 24)
    styleDisclosure:SetPoint("TOPLEFT", 9, -103)
    styleDisclosure:SetText("+ Styles")
    styleDisclosure:SetScript("OnClick", function()
        local view = addon.ViewState(state)
        view.stylesExpanded = not view.stylesExpanded
        Refresh()
    end)
    styleDisclosure:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Playstyle filters")
        GameTooltip:AddLine("Click to expand or collapse. Selected styles remain active when collapsed.", 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    styleDisclosure:SetScript("OnLeave", function() GameTooltip:Hide() end)
    for id = 1, 4 do
        local styleID = id
        local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        button:SetSize(150, 24)
        button:SetPoint("TOPLEFT", 99 + ((id - 1) % 2) * 154, -103 - math.floor((id - 1) / 2) * 26)
        button.styleID = id
        button:SetText(StyleName(id))
        button:SetScript("OnClick", function()
            local view = addon.ViewState(state)
            view.styles[styleID] = not view.styles[styleID] or nil
            Refresh()
        end)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(StyleName(styleID))
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        styleButtons[id] = button
    end
    settingsButton = addon.CreateLocalMenuButton(panel)
    settingsButton.Icon = settingsButton:CreateTexture(nil, "ARTWORK")
    settingsButton.Icon:SetAtlas("OptionsIcon-Brown")
    settingsButton.Icon:SetAllPoints(settingsButton)
    settingsButton.Icon:SetAlpha(0.8)
    settingsButton.isSettingsButton = true
    settingsButton:SetSize(18, 18)
    settingsButton:SetPoint("LEFT", titleText, "RIGHT", 6, 0)
    settingsButton:SetupMenu(function(_, menu)
        menu:CreateTitle("Current mode")
        local pauseOption = menu:CreateCheckbox("Pause filters", function() return addon.IsPaused(state) end, function()
            local view = addon.ViewState(state)
            view.paused = not view.paused
            Refresh()
        end)
        pauseOption:SetTooltip(function(tooltip)
            tooltip:SetText("Pause filters")
            tooltip:AddLine("Show all listings in the current Players or Groups mode. Keep your selections and use Resume to apply them again.", 1, 0.82, 0, true)
        end)
        menu:CreateDivider()
        menu:CreateTitle("Display settings")
        local newOption = menu:CreateCheckbox("New matches", function() return state.newMatches end, function()
            state.newMatches = not state.newMatches
            Refresh()
        end)
        newOption:SetTooltip(function(tooltip)
            tooltip:SetText("New matches")
            tooltip:AddLine("Show new matching players and groups first after a refresh. NEW clears after a click, 1 second of hover, or 15 seconds; rows keep their position until the next refresh. The first list is not marked new. Turn off to keep Blizzard's order.", 1, 0.82, 0, true)
        end)
        local compactOption = menu:CreateCheckbox("Compact", function() return state.compact end, function()
            state.compact = not state.compact
            Refresh()
        end)
        compactOption:SetTooltip(function(tooltip)
            tooltip:SetText("Compact")
            tooltip:AddLine("Shrink the filter controls to 85%. Result rows keep their normal size.", 1, 0.82, 0, true)
        end)
        menu:CreateDivider()
        menu:CreateTitle("Applies to Players and Groups")
        if addon.AddQuickWhisperMenu then addon.AddQuickWhisperMenu(menu, function() return state end) end
        menu:CreateDivider()
        menu:CreateButton("Start tour", function() if onboarding then onboarding:Start() end end)
    end)
    settingsButton:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Display settings")
        GameTooltip:AddLine("Display options and separate Players / Groups whisper messages.", 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    settingsButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
    collapseButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    collapseButton.isCollapseButton = true
    collapseButton:SetSize(22, 20)
    collapseButton:SetPoint("LEFT", settingsButton, "RIGHT", 4, 0)
    collapseButton:SetScript("OnClick", function()
        if onboarding then onboarding:Stop() end
        state.collapsed = not state.collapsed
        Refresh()
    end)
    collapseButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Collapse / expand filters")
        GameTooltip:AddLine("Keep your filters active while making more room for results.", 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    collapseButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    filterIndicator = CreateFrame("Frame", nil, panel)
    filterIndicator.isFilterStatus = true
    filterIndicator:SetSize(20, 20)
    filterIndicator:SetPoint("LEFT", collapseButton, "RIGHT", 4, 0)
    filterIndicator:SetMouseClickEnabled(false)
    filterIndicator:SetMouseMotionEnabled(true)
    -- Small solid funnel made from native textures; no client-specific atlas or asset.
    filterIndicator.pieces = {}
    for row = 0, 5 do
        local piece = filterIndicator:CreateTexture(nil, "ARTWORK")
        piece:SetTexture("Interface\\Buttons\\WHITE8X8")
        piece:SetSize(14 - row * 2, 1)
        piece:SetPoint("TOP", filterIndicator, "TOP", 0, -4 - row)
        filterIndicator.pieces[#filterIndicator.pieces + 1] = piece
    end
    local stem = filterIndicator:CreateTexture(nil, "ARTWORK")
    stem:SetTexture("Interface\\Buttons\\WHITE8X8")
    stem:SetSize(4, 6)
    stem:SetPoint("TOP", filterIndicator, "TOP", 0, -10)
    filterIndicator.pieces[#filterIndicator.pieces + 1] = stem
    filterIndicator:SetScript("OnEnter", ShowSummaryTooltip)
    filterIndicator:SetScript("OnLeave", HideSummaryTooltip)
    filterIndicator:SetScript("OnHide", HideSummaryTooltip)
    filterIndicator:Hide()
    resumeButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    resumeButton.isResumeButton = true
    resumeButton:SetSize(60, 20)
    resumeButton:SetPoint("BOTTOMRIGHT", -150, 7)
    resumeButton:SetText("Resume")
    resumeButton:SetScript("OnClick", function() addon.ViewState(state).paused = false; Refresh() end)
    classToggle = CreateFrame("Button", nil, panel, "BackdropTemplate")
    classToggle.settingKey = "excludeMyClass"
    classToggle:SetSize(30, 30)
    classToggle:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
    classToggle:SetBackdropColor(0.06, 0.04, 0.02, 1)
    classToggle:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    classToggle.icon = classToggle:CreateTexture(nil, "ARTWORK")
    classToggle.icon:SetPoint("TOPLEFT", 3, -3)
    classToggle.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    classToggle.excluded = classToggle:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    classToggle.excluded:SetPoint("BOTTOMRIGHT", 2, -2)
    classToggle.excluded:SetText("|cffff2020X|r")
    classDivider = panel:CreateTexture(nil, "ARTWORK")
    classDivider:SetSize(1, 22)
    classDivider:SetColorTexture(0.55, 0.43, 0.22, 0.65)
    classToggle:SetScript("OnClick", function()
        state.groupFilters.excludeMyClass = not state.groupFilters.excludeMyClass
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        Refresh()
    end)
    classToggle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local class = PlayerClass()
        GameTooltip:SetText("Exclude my class" .. (class and " — " .. ClassName(class) or ""))
        GameTooltip:AddLine("Show only groups without a " .. (class and ClassName(class) or "member of your class") ..
            ". Combines with Needs and Styles. Groups with incomplete class data stay hidden until their listing updates.", 1, 0.82, 0, true)
        GameTooltip:AddLine(state.groupFilters.excludeMyClass and "Active. Click to remove." or "Click to exclude your class.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    classToggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    summaryText = Label("", 10, -174)
    summaryText:SetPoint("RIGHT", panel, "RIGHT", -145, 0)
    summaryText:SetJustifyH("LEFT")
    summaryText:SetWordWrap(false)
    local summaryHit = CreateFrame("Frame", nil, panel)
    summaryHit.isFilterSummaryHit = true
    summaryHit:SetPoint("TOPLEFT", summaryText, "TOPLEFT", -2, 4)
    summaryHit:SetPoint("BOTTOMRIGHT", summaryText, "BOTTOMRIGHT", 2, -4)
    summaryHit:SetMouseClickEnabled(false)
    summaryHit:SetMouseMotionEnabled(true)
    summaryHit:SetScript("OnEnter", ShowSummaryTooltip)
    summaryHit:SetScript("OnLeave", HideSummaryTooltip)
    summaryHit:SetScript("OnHide", HideSummaryTooltip)
    countText = Label("Players: 0 / 0", 0, -174)
    countText:ClearAllPoints()
    countText:SetPoint("BOTTOMRIGHT", -10, 11)
    local refreshAge = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    refreshAge:SetPoint("TOPRIGHT", -12, -15)
    refreshAge:SetText("Not refreshed yet")
    if addon.SetupRefreshAge then addon.SetupRefreshAge(browse, refreshAge) end
    countText:SetFontObject("GameFontHighlightSmall")

    -- Give Blizzard's existing anchor manager a stable parent with space for the
    -- filters. Never hook SetPoint or compete with the scrollbar's layout loop.
    viewport = CreateFrame("Frame", nil, browse)
    viewport:SetPoint("TOPLEFT", browse, "TOPLEFT", 0, -extraHeight)
    viewport:SetPoint("BOTTOMRIGHT", browse, "BOTTOMRIGHT", 0, 0)
    browse.ScrollBox:SetParent(viewport)
    browse.ScrollBox:ClearAllPoints()
    browse.ScrollBox:SetPoint("TOPLEFT", viewport, "TOPLEFT", browse.ScrollBox.AnchorOffsetLeft, browse.ScrollBox.AnchorOffsetTop)
    local right = browse.ScrollBox.AnchorOffsetRight
    if browse.ScrollBar:IsShown() then right = right - browse.ScrollBox.ScrollBarWidth end
    browse.ScrollBox:SetPoint("BOTTOMRIGHT", viewport, "BOTTOMRIGHT", right, browse.ScrollBox.AnchorOffsetBottom)
    -- Place guidance in the unused results area, without growing the filter card.
    emptyState = CreateFrame("Frame", nil, viewport)
    emptyState.isFilterEmptyState = true
    emptyState:SetPoint("LEFT", browse.ScrollBox, "LEFT", 20, 0)
    emptyState:SetPoint("RIGHT", browse.ScrollBox, "RIGHT", -20, 0)
    emptyState:SetHeight(116)
    emptyState.title = emptyState:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    emptyState.title:SetPoint("TOPLEFT", 0, 0)
    emptyState.title:SetPoint("TOPRIGHT", 0, 0)
    emptyState.title:SetJustifyH("CENTER")
    emptyState.title:SetWordWrap(true)
    emptyState.hint = emptyState:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyState.hint:SetPoint("TOPLEFT", 0, -28)
    emptyState.hint:SetPoint("TOPRIGHT", 0, -28)
    emptyState.hint:SetHeight(40)
    emptyState.hint:SetJustifyH("CENTER")
    emptyState.hint:SetWordWrap(true)
    emptyState.reset = CreateFrame("Button", nil, emptyState, "UIPanelButtonTemplate")
    emptyState.reset:SetSize(120, 24)
    emptyState.reset:SetPoint("TOP", 0, -80)
    emptyState.reset:SetText("Reset filters")
    emptyState.reset:SetScript("OnClick", ResetFilters)
    emptyState:Hide()
    browse.BackgroundArt:ClearAllPoints()
    browse.BackgroundArt:SetPoint("TOPLEFT", 4, -80 - extraHeight)
    browse.BackgroundArt:SetPoint("BOTTOMRIGHT", -4, 3)
    hooksecurefunc(browse, "UpdateResults", ApplyFilters)
    SecurityCheckpoint("After filter panel and result hook")
    if addon.SetupNewMatches then addon.SetupNewMatches(browse, function() return state end) end
    if addon.SetupPlayerSocial then addon.SetupPlayerSocial(browse) end
    if addon.SetupQuickWhisper then addon.SetupQuickWhisper(browse, function() return state end) end
    if addon.SetupPlayerArea then addon.SetupPlayerArea(browse) end
    if addon.SetupDungeonHistory then addon.SetupDungeonHistory(browse) end
    SecurityCheckpoint("After row features")
    if addon.SetupOnboarding then
        onboarding = addon.SetupOnboarding(browse, panel, modeButtons, settingsButton, collapseButton,
            function() return state end, function(expand)
                tourForcesExpand = expand
                UpdateControls()
                UpdateLayout()
            end)
    end
    browse:HookScript("OnShow", function()
        SecurityCheckpoint("Native browse OnShow")
        UpdateLayout(); Refresh()
        if onboarding then onboarding:MaybeWelcome() end
    end)
    browse:HookScript("OnHide", function() dirtyResults = {}; emptyState:Hide(); if onboarding then onboarding:Stop() end; UpdateLayout() end)
    UpdateLayout()
    Refresh()
    if onboarding then onboarding:MaybeWelcome() end
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
events:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
events:RegisterEvent("LFG_LIST_SEARCH_FAILED")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        local addonName, functionName = ...
        RecordBlockedAction(event, addonName, functionName)
    elseif event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" or event == "LFG_LIST_SEARCH_FAILED" then
        local hadBlockedSearch = blockedSearch ~= nil
        blockedSearch = nil
        searchFailureSerial = searchFailureSerial + 1
        if installed and hadBlockedSearch then
            emptyState:Hide()
            emptyState.reset:Show()
            -- The native frame handles results; this callback only clears our
            -- error notice, regardless of which event handler ran first.
            C_Timer.After(0, function() ApplyFilters(false) end)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        local initialLogin, isReload = ...
        if initialLogin or isReload then
            state = addon.RestoreState(ForeverLFGFiltersSession, isReload)
            ForeverLFGFiltersSession = state
        end
        Install()
        Refresh()
    elseif event == "ADDON_LOADED" then
        local name = ...
        if name == "Blizzard_GroupFinder_VanillaStyle" then Install() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        Install()
        UpdateLayout()
    elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" and installed and browse:IsVisible() then
        local resultID = ...
        dirtyResults[resultID] = true
        if queued then return end
        queued = true
        -- Coalesce bursts. Inspect changed IDs only, not the entire list per event.
        C_Timer.After(0.25, function()
            queued = false
            local changed = dirtyResults
            dirtyResults = {}
            if not browse:IsVisible() then return end
            stats.batches = stats.batches + 1
            for id in pairs(changed) do
                local previous = lastSnapshot[id]
                if previous then
                    local info = C_LFGList.GetSearchResultInfo(id)
                    local solo = info and info.numMembers == 1 or false
                    local player = solo and C_LFGList.GetSearchResultPlayerInfo(id, 1) or nil
                    local members = state.mode == "groups" and info and not solo and C_LFGList.GetSearchResultMemberCounts
                        and C_LFGList.GetSearchResultMemberCounts(id) or nil
                    local classMatches = state.mode == "groups" and info and not solo
                        and addon.GroupClassMatches(info, state, id, C_LFGList.GetSearchResultPlayerInfo, PlayerClass())
                    local matches, roleMask = addon.ResultMatch(info, player, state, members, classMatches)
                    if not info or matches ~= previous.matches or solo ~= previous.solo or roleMask ~= previous.roleMask then
                        ApplyFilters(false)
                        break
                    end
                end
            end
        end)
    end
end)

SLASH_FOREVERLFGFILTERS1 = "/flfg"
SLASH_FOREVERLFGFILTERS2 = "/arf"
SlashCmdList.FOREVERLFGFILTERS = function(message)
    local demoArgument = message:lower():match("^demo%s*(%a*)%s*$")
    if demoArgument then
        if demoArgument ~= "" and demoArgument ~= "on" and demoArgument ~= "off" then
            print("Azeroth RoleFinder: use /arf demo, /arf demo on, or /arf demo off.")
            return
        end
        local enabled = demoArgument == "on" or (demoArgument == "" and not addon.demoMode)
        addon.SetDemoMode(enabled)
        if enabled then
            print("Azeroth RoleFinder: DEMO enabled. Select Players in LFG and hover the icons. Example data only; /arf demo off exits.")
        else
            print("Azeroth RoleFinder: DEMO disabled. Real player indicators restored.")
        end
    elseif message:lower():match("^reset%s*$") then
        state = addon.ResetView(state)
        ForeverLFGFiltersSession = state
        Refresh()
        print("Azeroth RoleFinder: filters reset.")
    elseif message:lower():match("^trace%s*$") then
        print("Azeroth RoleFinder search trace (since reload):")
        local found = false
        for _, line in ipairs(securityCheckpoints) do print(line) end
        for _, report in ipairs(menuRebuilds) do
            for line in report:gmatch("[^\n]+") do print(line) end
        end
        for _, action in ipairs(blockedActions) do
            if action.trace then
                found = true
                print(action.event .. ": " .. action.addon .. " / " .. action.func)
                print(action.security)
                for line in action.trace:gmatch("[^\n]+") do print(line) end
            end
        end
        if not found then
            local previous = type(AzerothRoleFinderDiagnostics) == "table" and AzerothRoleFinderDiagnostics.lastSearch
            if type(previous) == "table" and type(previous.trace) == "string" and type(previous.security) == "string" then
                print("Most recent saved Search failure (may be from before reload):")
                if type(previous.build) == "string" then print("Saved build: " .. previous.build) end
                if type(previous.setup) == "string" then
                    for line in previous.setup:sub(1, 12000):gmatch("[^\n]+") do print(line) end
                end
                if type(previous.menuRebuilds) == "string" then
                    for line in previous.menuRebuilds:sub(1, 17000):gmatch("[^\n]+") do print(line) end
                end
                print(previous.security:sub(1, 4000))
                for line in previous.trace:sub(1, 4000):gmatch("[^\n]+") do print(line) end
            else
                print("No blocked Search recorded. Reproduce the problem, then run /arf trace.")
            end
        end
    elseif message:lower():match("^status%s*$") then
        print(string.format("Azeroth RoleFinder 1.1.1: scans=%d, builds=%d, event batches=%d, visible=%s",
            stats.scans, stats.builds, stats.batches, tostring(installed and browse:IsVisible())))
        print("Filter state: applying=" .. tostring(applying) .. ", searching=" .. tostring(installed and browse.searching) .. ", stage=" .. stage)
        print("UI state: installed=" .. tostring(installed) .. ", layoutBusy=" .. tostring(layoutBusy))
        print("Search security: " .. SearchSecuritySnapshot())
        if blockedSearch then print("Search blocked: /arf trace shows the call stack. /reload resets the native UI.") end
        if profile and filterTiming.samples > 0 then
            print(string.format("Filter time (ms): last=%.2f, average=%.2f, max=%.2f, samples=%d",
                filterTiming.last, filterTiming.total / filterTiming.samples, filterTiming.maximum, filterTiming.samples))
        end
        if #blockedActions == 0 then
            print("Blocked actions: none recorded since reload. This does not rule out an earlier interface error.")
        else
            for _, action in ipairs(blockedActions) do
                print(string.format("%s: addon=%s, function=%s, count=%d, stage=%s, mode=%s, visible=%s",
                    action.event, action.addon, action.func, action.count, action.stage, tostring(action.mode), tostring(action.visible)))
            end
            print("The addon named by Blizzard is an attribution, not proof of the original taint source.")
        end
        if lastError then print("Last filter error: " .. lastError) end
    else
        print("Azeroth RoleFinder 1.1.1 — /arf reset clears filters. /arf status shows diagnostics. /arf trace shows blocked Search details. /arf demo previews indicators.")
    end
end
Install()
