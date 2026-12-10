local _, addon = ...
local LIMIT = 100
local function ValidID(value)
    return type(value) == "number" and value > 0 and value == math.floor(value) and value < 2147483648
end
local function Display(text) return tostring(text or ""):gsub("|", "||") end

function addon.RestoreFavoriteActivities(saved)
    local clean = {version=1, activities={}}
    if type(saved) ~= "table" or type(saved.activities) ~= "table" then return clean end
    local ids = {}
    for id, entry in pairs(saved.activities) do
        if ValidID(id) and type(entry) == "table" and ValidID(entry.categoryID)
            and type(entry.name) == "string" and #entry.name > 0 and #entry.name <= 256 then
            ids[#ids+1] = id
        end
    end
    table.sort(ids)
    for index=1, math.min(#ids, LIMIT) do
        local id = ids[index]
        local entry = saved.activities[id]
        clean.activities[id] = {categoryID=entry.categoryID, name=entry.name}
    end
    return clean
end

function addon.SetupFavoriteActivities(browse)
    local activity, category, refresh = browse.ActivityDropdown, browse.CategoryDropdown, browse.RefreshButton
    if not activity or not category or not refresh or type(activity.UpdateHeader) ~= "function"
        or type(browse.SetSelectedSearchActivities) ~= "function" then return end
    AzerothRoleFinderFavorites = addon.RestoreFavoriteActivities(AzerothRoleFinderFavorites)
    local controller = {}
    addon.favoriteActivities = controller
    local function Entries() return AzerothRoleFinderFavorites.activities end
    local function Info(id)
        local info = C_LFGList.GetActivityInfoTable(id)
        if type(info) ~= "table" or not ValidID(info.categoryID) then return end
        local name = info.shortName
        if type(name) ~= "string" or name == "" then name = info.fullName end
        if type(name) ~= "string" or name == "" then return end
        return info, name
    end
    local function Current()
        local selected, selectedCategory = activity.selectedValues, category:GetValue()
        if type(selected) ~= "table" or not ValidID(selectedCategory) then return {} end
        local list, seen = {}, {}
        for _, id in ipairs(selected) do
            if not ValidID(id) then return {} end
            local info, name = Info(id)
            if not info or info.categoryID ~= selectedCategory then return {} end
            if not seen[id] then
                seen[id] = true
                list[#list+1] = {id=id, categoryID=selectedCategory, name=name}
            end
        end
        table.sort(list, function(a,b) return a.id < b.id end)
        return list
    end
    local function SaveSummary()
        local current, saved, count = Current(), 0, 0
        for _ in pairs(Entries()) do count=count+1 end
        for _, entry in ipairs(current) do if Entries()[entry.id] then saved=saved+1 end end
        return current, #current > 0 and saved == #current, saved, count
    end
    local function Available(id, categoryID, cache)
        local info = Info(id)
        if not info or info.categoryID ~= categoryID then return false end
        if not cache[categoryID] then
            cache[categoryID] = {}
            for _, value in ipairs(LFGUtil_GetFilteredActivities(categoryID) or {}) do cache[categoryID][value] = true end
        end
        return cache[categoryID][id] == true
    end
    local function Sorted()
        local list = {}
        for id, entry in pairs(Entries()) do
            local info, name = Info(id)
            list[#list+1] = {id=id, categoryID=info and info.categoryID or entry.categoryID, name=name or entry.name}
        end
        table.sort(list, function(a,b)
            if a.categoryID ~= b.categoryID then return a.categoryID < b.categoryID end
            if a.name ~= b.name then return a.name < b.name end
            return a.id < b.id
        end)
        return list
    end
    local star = CreateFrame("Button", nil, browse, "UIPanelButtonTemplate")
    controller.star = star
    star.isFavoriteToggle = true
    star:SetSize(24, 24)
    star:SetMotionScriptsWhileDisabled(true)
    star:SetPoint("LEFT", activity, "RIGHT", 4, 0)
    -- A small solid star using client-native white textures, independent of atlas versions.
    star.pieces = {}
    local rows = {"0000000110000000", "0000001111000000", "0000001111000000", "0000011111100000",
        "1111111111111111", "0111111111111110", "0011111111111100", "0001111111111000",
        "0000111111110000", "0001111111111000", "0001111001111000", "0011110000111100",
        "0011100000011100", "0110000000000110"}
    for row, pixels in ipairs(rows) do
        local from=1
        while true do
            local first, last = pixels:find("1+", from)
            if not first then break end
            local texture = star:CreateTexture(nil, "ARTWORK")
            texture:SetTexture("Interface\\Buttons\\WHITE8X8")
            texture:SetSize(last-first+1, 1)
            texture:SetPoint("TOPLEFT", star, "TOPLEFT", 3+first, -4-row)
            star.pieces[#star.pieces+1] = texture
            from=last+1
        end
    end
    local menuButton = CreateFrame("DropdownButton", nil, browse, "UIPanelButtonTemplate")
    controller.menuButton = menuButton
    menuButton.isFavoritesMenu = true
    menuButton:SetSize(24, 24)
    menuButton:SetText("")
    -- Match the star's button chrome exactly; draw only a centered gold triangle.
    for row=0,5 do
        local line = menuButton:CreateTexture(nil, "ARTWORK")
        line:SetTexture("Interface\\Buttons\\WHITE8X8")
        line:SetSize(12-row*2, 1)
        line:SetPoint("TOP", menuButton, "TOP", 0, -9-row)
        line:SetVertexColor(1, 0.82, 0)
    end
    menuButton:SetPoint("LEFT", star, "RIGHT", 4, 0)
    -- Fit both shortcuts into the original header row without adding card height.
    category:SetWidth(100)
    activity:ClearAllPoints()
    activity:SetPoint("LEFT", category, "RIGHT", 10, 0)
    refresh:ClearAllPoints()
    refresh:SetPoint("LEFT", menuButton, "RIGHT", 4, 0)
    function controller:Refresh()
        local current, allSaved, saved, count = SaveSummary()
        star:SetEnabled(#current > 0 and (allSaved or count + #current - saved <= LIMIT))
        star.arfFavorite, star.arfPartial = allSaved, saved > 0 and not allSaved
        for _, piece in ipairs(star.pieces) do
            piece:SetVertexColor(saved > 0 and 1 or 0.55, allSaved and 0.82 or saved > 0 and 0.6 or 0.55, saved > 0 and 0 or 0.55)
        end
    end
    function controller:ToggleCurrent()
        local current, allSaved, saved, count = SaveSummary()
        if #current == 0 or not allSaved and count + #current - saved > LIMIT then return false end
        for _, entry in ipairs(current) do
            if allSaved then Entries()[entry.id] = nil
            else Entries()[entry.id] = {categoryID=entry.categoryID, name=entry.name} end
        end
        self:Refresh()
        return true
    end
    function controller:Remove(id)
        Entries()[id] = nil
        -- Removing a saved shortcut does not change the active Blizzard filter.
        self:Refresh()
    end
    function controller:IsSelected(id)
        local entry = Entries()[id]
        if not entry or category:GetValue() ~= entry.categoryID then return false end
        for _, value in ipairs(activity.selectedValues or {}) do if value == id then return true end end
        return false
    end
    function controller:ApplySelection(ids, categoryID)
        if browse.searching or type(ids) ~= "table" or not ValidID(categoryID) then return false end
        local selected, seen, cache = {}, {}, {}
        for _, id in ipairs(ids) do
            if not ValidID(id) or not Available(id, categoryID, cache) then return false end
            if not seen[id] then selected[#selected+1] = id; seen[id] = true end
        end
        if #selected == 0 and categoryID ~= category:GetValue() then return false end
        table.sort(selected)
        -- The native method applies all IDs and searches once. With an empty
        -- list it retains the current category and searches all its activities.
        browse:SetSelectedSearchActivities(selected)
        self:Refresh()
        return true
    end
    function controller:ToggleSelection(id)
        if browse.searching or not Entries()[id] then return false end
        local selected, targetCategory, ids = self:IsSelected(id), category:GetValue(), {}
        if not selected then
            local info = Info(id)
            if not info or not Available(id, info.categoryID, {}) then return false end
            targetCategory = info.categoryID
        end
        if targetCategory == category:GetValue() then
            for _, current in ipairs(activity.selectedValues or {}) do
                if current ~= id then ids[#ids+1] = current end
            end
        end
        if not selected then ids[#ids+1] = id end
        return self:ApplySelection(ids, targetCategory)
    end
    function controller:ClearSelection()
        if not next(activity.selectedValues or {}) then return false end
        return self:ApplySelection({}, category:GetValue())
    end
    function controller:BuildMenu(menu)
        menu:SetScrollMode(360)
        menu:CreateTitle("Favorite activities")
        local list, cache = Sorted(), {}
        if #list == 0 then
            menu:CreateTitle("No favorites yet")
            menu:CreateTitle("Select activities, then click the star.")
        else
            local lastCategory
            for _, entry in ipairs(list) do
                if entry.categoryID ~= lastCategory then
                    local info = C_LFGList.GetLfgCategoryInfo(entry.categoryID)
                    menu:CreateTitle(Display(info and info.name or "Activities"))
                    lastCategory = entry.categoryID
                end
                local id, name = entry.id, entry.name
                local available = Available(id, entry.categoryID, cache)
                local option = menu:CreateCheckbox(Display(name) .. (not available and " (unavailable)" or ""),
                    function() return self:IsSelected(id) end, function() self:ToggleSelection(id) end)
                option:SetSelectionIgnored()
                option:SetEnabled(not browse.searching and (available or self:IsSelected(id)))
                option:SetTooltip(function(tooltip)
                    tooltip:SetText(Display(name))
                    tooltip:AddLine(available and "Checking or unchecking applies immediately. Selecting another category replaces the previous category. Unchecking the last activity searches all activities in that category."
                        or "Unavailable with Blizzard's current availability or level settings. Your favorite is kept; uncheck it to remove it from this search.", 1, 0.82, 0, true)
                end)
            end
            menu:CreateDivider()
            local count, other = 0, 0
            for _, id in ipairs(activity.selectedValues or {}) do
                count=count+1
                if not Entries()[id] then other=other+1 end
            end
            menu:CreateTitle(count > 0 and (tostring(count) .. " activities selected") or "All activities in this category")
            if other > 0 then menu:CreateTitle(tostring(other) .. " other Blizzard selections kept") end
            local clear = menu:CreateButton("Clear selection", function() self:ClearSelection() end)
            clear:SetEnabled(not browse.searching and count > 0)
            if MenuResponse then clear:SetResponse(MenuResponse.Refresh) end
            local manage = menu:CreateButton("Remove a favorite")
            manage:SetScrollMode(360)
            for _, entry in ipairs(list) do
                local id=entry.id
                manage:CreateButton(Display(entry.name), function() self:Remove(id) end)
            end
            menu:CreateTitle("One category per search")
        end
        menu:CreateDivider()
        menu:CreateTitle("Saved for this character")
    end
    menuButton:EnableRegenerateOnResponse()
    menuButton:SetupMenu(function(_, menu) controller:BuildMenu(menu) end)
    star:SetScript("OnClick", function() controller:ToggleCurrent() end)
    star:SetScript("OnEnter", function(self)
        local current, allSaved, saved, count = SaveSummary()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(#current == 0 and "Favorite activities" or allSaved and "Remove selected favorites" or "Save selected activities")
        if #current == 0 then
            GameTooltip:AddLine("Select one or more activities in Blizzard's dropdown first.", 1, 0.82, 0, true)
        else
            for index=1, math.min(8, #current) do GameTooltip:AddLine(Display(current[index].name), 1, 0.82, 0, true) end
            if #current > 8 then GameTooltip:AddLine("And " .. (#current-8) .. " more.", 1, 0.82, 0, true) end
            if allSaved then GameTooltip:AddLine("Click to remove these activities from favorites.", 0.8, 0.8, 0.8, true)
            elseif count + #current - saved > LIMIT then GameTooltip:AddLine("Not enough room: maximum 100 favorites. Remove some first.", 1, 0.4, 0.3, true)
            else GameTooltip:AddLine("Click to save all selected activities. Existing favorites are kept.", 0.8, 0.8, 0.8, true) end
        end
        GameTooltip:AddLine("Saved for this character across logins. Use the arrow to select or clear activities immediately.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    star:SetScript("OnLeave", function() GameTooltip:Hide() end)
    menuButton:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Favorite activities")
        GameTooltip:AddLine("Checkboxes apply immediately. Uncheck the last activity to search all activities in the category. Addon filters still apply.", 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    menuButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
    hooksecurefunc(activity, "UpdateHeader", function() controller:Refresh() end)
    browse:HookScript("OnShow", function() controller:Refresh() end)
    browse:HookScript("OnHide", function() menuButton:CloseMenu(); GameTooltip:Hide() end)
    -- Refresh open menu controls after native search completion/failure. This
    -- repaints only; never queue or launch searches from an event/timer.
    hooksecurefunc(browse, "UpdateResultList", function()
        if menuButton:IsMenuOpen() == true then menuButton:GenerateMenu() end
    end)
    controller:Refresh()
    return controller
end
