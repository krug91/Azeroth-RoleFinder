local _, addon = ...
local state = addon.NewState()
local buttons = {}
local browse, panel, countText, summaryText
local titleText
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
    if addon.RefreshPlayerAreaRows then addon.RefreshPlayerAreaRows() end
    if addon.RefreshDungeonHistoryRows then addon.RefreshDungeonHistoryRows() end
end
local installed, layoutBusy, queued, applying = false, false, false, false
local extraHeight = 220
local viewport, newToggle, compactToggle
local styleButtons = {}
local UpdateLayout
local appliedCompact, appliedExpanded, appliedMode
local styleDisclosure
local function StyleName(id)
    return GetGeneralPlaystyleString and GetGeneralPlaystyleString(id) or ({"Learning", "Relaxed", "Competitive", "Carry"})[id]
end
local baseHeight
local lastProvider, lastSignature
local lastSnapshot, dirtyResults = {}, {}
local stats = { scans = 0, builds = 0, batches = 0 }
local lastError, stage = nil, "idle"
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

local function UpdateControls()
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
    if newToggle then newToggle:SetChecked(state.newMatches) end
    if compactToggle then compactToggle:SetChecked(state.compact) end
    if not summaryText then return end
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
        summaryText:SetText(#roles > 0 and "Groups with room for " .. table.concat(roles, ", ") or "All groups")
    else
        summaryText:SetText((#classes > 0 and table.concat(classes, ", ") or "All classes") .. " | " ..
            (#roles > 0 and table.concat(roles, ", ") or "All roles"))
    end
end

local function ApplyFiltersInternal(force)
    stats.scans = stats.scans + 1
    stage = "reading listings"
    local entries, shown, total, snapshot, roleCounts = addon.FilterResults(browse.results, state,
        C_LFGList.GetSearchResultInfo, C_LFGList.GetSearchResultPlayerInfo, C_LFGList.GetSearchResultMemberCounts)
    lastSnapshot = snapshot
    countText:SetText(string.format("%s: %d / %d", state.mode == "groups" and "Groups" or "Players", shown, total))
    for _, button in ipairs(buttons) do
        if button.kind == "roles" then
            button.roleCount = roleCounts[button.key]
            button.countLabel:SetText(tostring(button.roleCount))
        end
    end
    browse.NoResultsFound:SetShown(#entries == 0)
    if #entries == 0 then browse.NoResultsFound:SetText(state.mode == "groups" and "No groups match these filters." or "No players match these filters.") end
    -- Listing type is always filtered, even with no selected roles/classes.
    local signatureParts = {}
    for _, entry in ipairs(entries) do
        signatureParts[#signatureParts + 1] = tostring(entry.resultID) .. ":" .. tostring(entry.info.numMembers) .. ":" .. tostring(entry.info.hasSelf)
    end
    local signature = table.concat(signatureParts, ",")
    if not force and lastProvider == browse.ScrollBox:GetDataProvider() and signature == lastSignature then return end
    local previousOffset = browse.ScrollBox:GetDerivedScrollOffset()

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

local function ApplyFilters(force)
    if not installed or not browse:IsVisible() or applying then return end
    if browse.searching or browse.searchFailed then
        countText:SetText(browse.searching and "Searching..." or "Search failed")
        return
    end
    applying = true
    local ok, err = xpcall(function() ApplyFiltersInternal(force) end, function(errorMessage)
        return stage .. ": " .. tostring(errorMessage)
    end)
    -- Always release the guard. An error in the first empty-list render must not
    -- permanently disable every subsequent icon click and search refresh.
    applying = false
    if not ok then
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
    if addon.RefreshNewMatches then addon.RefreshNewMatches() end
    -- Icon clicks filter the cached results once; they do not rebuild Blizzard's
    -- unfiltered list first or launch another server search.
    ApplyFilters(false)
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
                GameTooltip:AddLine(tostring(self.roleCount or 0) .. " groups have an open position for this role and match your style filters.", 1, 0.82, 0, true)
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
    local offset = groups and -7 or 28
    local layoutChanged = appliedCompact ~= state.compact or appliedExpanded ~= expanded or appliedMode ~= state.mode
    extraHeight = ((expanded and 220 or 170) + offset) * scale
    if panel and layoutChanged then
        panel:SetScale(scale)
        panel:SetHeight((expanded and 208 or 158) + offset)
        classLabel:SetShown(not groups)
        classLabel:SetPoint("TOPLEFT", 9, -42 - 28)
        roleLabel:SetText(groups and "Needs" or "Role")
        roleLabel:SetPoint("TOPLEFT", 9, -77 - offset)
        for _, button in ipairs(buttons) do
            if button.kind == "classes" then
                button:SetShown(not groups)
                button:SetPoint("TOPLEFT", button.layoutX, -33 - 28)
            else button:SetPoint("TOPLEFT", button.layoutX, -68 - offset) end
        end
        resetButton:SetPoint("TOPRIGHT", -10, -71 - offset)
        styleDisclosure:SetPoint("TOPLEFT", 9, -103 - offset)
        for id, button in ipairs(styleButtons) do
            button:SetShown(expanded)
            button:SetPoint("TOPLEFT", 99 + ((id - 1) % 2) * 154, -103 - offset - math.floor((id - 1) / 2) * 26)
        end
        if newToggle then
            newToggle:SetShown(not groups)
            newToggle:SetPoint("TOPLEFT", expanded and 10 or 110, (expanded and -161 or -103) - offset)
        end
        if compactToggle then compactToggle:SetPoint("TOPLEFT", (groups or expanded) and 180 or 285, (expanded and -161 or -103) - offset) end
        if summaryText then summaryText:SetPoint("TOPLEFT", 10, (expanded and -190 or -140) - offset) end
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", 16 / scale, -77 / scale)
        panel:SetPoint("TOPRIGHT", -16 / scale, -77 / scale)
    end
    if viewport and layoutChanged then
        viewport:SetPoint("TOPLEFT", browse, "TOPLEFT", 0, -extraHeight)
        browse.BackgroundArt:SetPoint("TOPLEFT", 4, -80 - extraHeight)
    end
    appliedCompact, appliedExpanded, appliedMode = state.compact, expanded, state.mode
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
    reset:SetScript("OnClick", function()
        state = addon.ResetView(state)
        ForeverLFGFiltersSession = state
        Refresh()
    end)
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
    local function Toggle(text, x, key)
        local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        check.settingKey = key
        check:SetSize(24, 24)
        check:SetHitRectInsets(0, key == "newMatches" and -115 or -80, 0, 0)
        check:SetPoint("TOPLEFT", x, -135)
        local textLabel = check:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        textLabel:SetPoint("LEFT", check, "RIGHT", 2, 0)
        textLabel:SetText(text)
        check:SetScript("OnClick", function(self) state[key] = self:GetChecked() == true; Refresh() end)
        check:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(text)
            local description = key == "newMatches"
                and "Highlight newly listed players matching your filters after a refresh. NEW disappears after 1 second of hover, a player click, or 15 seconds. The first list is not marked new."
                or "Shrink the filter controls to 85% to leave more screen space. Player rows keep their normal size."
            GameTooltip:AddLine(description, 1, 0.82, 0, true)
            GameTooltip:Show()
        end)
        check:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return check
    end
    newToggle = Toggle("New matches", 10, "newMatches")
    compactToggle = Toggle("Compact", 180, "compact")
    summaryText = Label("", 10, -174)
    summaryText:SetPoint("RIGHT", panel, "RIGHT", -145, 0)
    summaryText:SetJustifyH("LEFT")
    summaryText:SetWordWrap(false)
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
    browse.BackgroundArt:ClearAllPoints()
    browse.BackgroundArt:SetPoint("TOPLEFT", 4, -80 - extraHeight)
    browse.BackgroundArt:SetPoint("BOTTOMRIGHT", -4, 3)
    hooksecurefunc(browse, "UpdateResults", ApplyFilters)
    if addon.SetupNewMatches then addon.SetupNewMatches(browse, function() return state end) end
    if addon.SetupPlayerSocial then addon.SetupPlayerSocial(browse) end
    if addon.SetupPlayerArea then addon.SetupPlayerArea(browse) end
    if addon.SetupDungeonHistory then addon.SetupDungeonHistory(browse) end
    browse:HookScript("OnShow", function() UpdateLayout(); Refresh() end)
    browse:HookScript("OnHide", function() dirtyResults = {}; UpdateLayout() end)
    UpdateLayout()
    Refresh()
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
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
                    local matches, roleMask = addon.ResultMatch(info, player, state, members)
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
    elseif message:lower():match("^status%s*$") then
        print(string.format("Azeroth RoleFinder 1.0.0: scans=%d, builds=%d, event batches=%d, visible=%s",
            stats.scans, stats.builds, stats.batches, tostring(installed and browse:IsVisible())))
        print("Filter state: applying=" .. tostring(applying) .. ", searching=" .. tostring(installed and browse.searching) .. ", stage=" .. stage)
        if lastError then print("Last filter error: " .. lastError) end
    else
        print("Azeroth RoleFinder 1.0.0 — /arf reset clears filters. /arf status shows diagnostics. /arf demo previews friend, guild and history icons.")
    end
end
Install()
