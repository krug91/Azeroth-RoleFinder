local _, addon = ...

function addon.CreateNewTracker()
    local tracker = { seen = {}, expires = {}, ids = {}, ready = false }
    function tracker:Observe(context, entries, now)
        if self.context ~= context then
            self.context, self.seen, self.expires, self.ids, self.ready = context, {}, {}, {}, false
        end
        local ids = {}
        for _, entry in ipairs(entries) do
            ids[entry.id] = entry.key
            if self.ready and not self.seen[entry.key] and entry.matches then
                self.expires[entry.key] = now + 15
            end
            self.seen[entry.key] = true
        end
        self.ids = ids
        -- An initial empty window is not a loaded search baseline.
        if #entries > 0 then self.ready = true end
    end
    function tracker:IsNew(id, now)
        local key = self.ids[id]
        return key ~= nil and (self.expires[key] or 0) > now
    end
    function tracker:Dismiss(id)
        local key = self.ids[id]
        if key then self.expires[key] = nil end
    end
    return tracker
end

-- Stable partition within each native category. Self listings are anchors: they
-- stay at their native position and are never moved under a category divider.
function addon.PrioritizeNewEntries(entries, priority)
    local ordered, first = {}, 1
    while first <= #entries do
        local entry = entries[first]
        if entry.info.hasSelf then
            ordered[#ordered + 1] = entry
            first = first + 1
        else
            local solo = entry.info.numMembers <= 1
            local last = first
            while last < #entries and not entries[last + 1].info.hasSelf
                and (entries[last + 1].info.numMembers <= 1) == solo do last = last + 1 end
            for _, promote in ipairs({true, false}) do
                for index = first, last do
                    local item = entries[index]
                    if (priority[item.resultID] == true) == promote then ordered[#ordered + 1] = item end
                end
            end
            first = last + 1
        end
    end
    return ordered
end

function addon.SetupNewMatches(browse, getState)
    local tracker = addon.CreateNewTracker()
    local groupKeys, groupContext = {}, nil
    -- This snapshot belongs to a result refresh, not to the badge lifetime.
    -- Acknowledgement and expiry only repaint rows, never reorder them.
    local priority = {}
    browse.arfOrderNewMatches = function(entries)
        if getState().newMatches == false or not next(priority) then return entries end
        return addon.PrioritizeNewEntries(entries, priority)
    end
    local timerPending = false
    local UpdateRows
    local Decorate
    local function CancelHover(row) row.arfNewHoverToken = nil end
    local function StartHover(row)
        if row.arfNewHoverToken or getState().newMatches == false or not tracker:IsNew(row.resultID, GetTime()) then return end
        local id, key, context = row.resultID, tracker.ids[row.resultID], tracker.context
        local token = {}
        row.arfNewHoverToken = token
        C_Timer.After(1, function()
            if row.arfNewHoverToken ~= token then return end
            row.arfNewHoverToken = nil
            if browse:IsVisible() and row:IsVisible() and getState().newMatches ~= false
                and row.resultID == id and tracker.ids[id] == key and tracker.context == context then
                tracker:Dismiss(id)
                Decorate(row)
            end
        end)
    end
    Decorate = function(row)
        if not row.resultID then return end
        if not row.arfNewBadge then
            row.arfNewBadge = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.arfNewBadge:SetPoint("BOTTOMRIGHT", -12, 8)
            row.arfNewBadge:SetText("NEW")
            row.arfNewBadge:SetTextColor(0.35, 1, 0.35)
            row.arfNewGlow = row:CreateTexture(nil, "OVERLAY")
            row.arfNewGlow:SetAllPoints()
            row.arfNewGlow:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
            row.arfNewGlow:SetVertexColor(1, 0.8, 0.2, 0.22)
            row.arfNewGlow:SetBlendMode("ADD")
            row:HookScript("OnEnter", StartHover)
            row:HookScript("OnLeave", CancelHover)
            row:HookScript("OnHide", CancelHover)
        end
        local state = getState()
        local key = tracker.ids[row.resultID]
        local mode = state.mode == "groups" and "groups" or "players"
        local show = key and key:sub(1, #mode + 1) == mode .. ":" and state.newMatches ~= false
            and browse:IsVisible() and tracker:IsNew(row.resultID, GetTime()) or false
        row.arfNewBadge:SetShown(show)
        row.arfNewGlow:SetShown(show)
        if not show then CancelHover(row) end
    end
    local function ScheduleExpiry()
        if timerPending then return end
        local now, earliest = GetTime(), nil
        for key, expiry in pairs(tracker.expires) do
            if expiry <= now then tracker.expires[key] = nil
            elseif not earliest or expiry < earliest then earliest = expiry end
        end
        if not earliest then return end
        timerPending = true
        C_Timer.After(math.max(0.01, earliest - now), function()
            timerPending = false
            if browse:IsVisible() then UpdateRows() end
            ScheduleExpiry()
        end)
    end
    UpdateRows = function() browse.ScrollBox:ForEachFrame(Decorate) end
    addon.RefreshNewMatches = UpdateRows
    browse.arfAcknowledgeWhisper = function(target)
        local recipient = addon.WhisperNameKey and addon.WhisperNameKey(target)
        if not recipient then return end
        for id in pairs(tracker.ids) do
            local info = C_LFGList.GetSearchResultInfo(id)
            if info and addon.WhisperNameKey(info.leaderName) == recipient then
                tracker:Dismiss(id)
            end
        end
        -- Keep the priority snapshot frozen until the next result refresh.
        UpdateRows()
    end
    local function Observe(updateRows)
        if not browse:IsVisible() or browse.searching or browse.searchFailed then return end
        local activities = {}
        if browse.ActivityDropdown then
            for _, id in ipairs(browse.ActivityDropdown.selectedValues or {}) do activities[#activities + 1] = id end
        end
        table.sort(activities)
        local category = browse.CategoryDropdown and browse.CategoryDropdown:GetValue() or 0
        local context = tostring(category) .. ":" .. table.concat(activities, ",")
        if groupContext ~= context then groupKeys, groupContext = {}, context end
        local entries = {}
        local state = getState()
        for _, id in ipairs(browse.results or {}) do
            local info = C_LFGList.GetSearchResultInfo(id)
            if info and info.numMembers >= 1 and not info.hasSelf then
                local solo = info.numMembers == 1
                local contacted = addon.quickWhisper
                    and addon.quickWhisper.log:Get(info.leaderName, GetTime()) ~= nil
                local mode = solo and "players" or "groups"
                local key = mode .. ":" .. (info.leaderName or tostring(id))
                if not solo then
                    -- A leadership transfer in an existing result is still the
                    -- same group and must not start a fresh highlight.
                    groupKeys[id] = groupKeys[id] or key
                    key = groupKeys[id]
                end
                local matches = false
                -- Matching known entries cannot create NEW. Avoid re-reading
                -- their member rosters just to decorate an updated list.
                if not contacted and tracker.ready and tracker.context == context and not tracker.seen[key]
                    and mode == (state.mode or "players") then
                    if solo then
                        matches = addon.Matches(C_LFGList.GetSearchResultPlayerInfo(id, 1), state, info)
                    else
                        local members = C_LFGList.GetSearchResultMemberCounts and C_LFGList.GetSearchResultMemberCounts(id)
                        local playerClass = UnitClass and select(2, UnitClass("player"))
                        local classMatches = addon.GroupClassMatches(info, state, id, C_LFGList.GetSearchResultPlayerInfo, playerClass)
                        matches = addon.MatchesGroup(info, state, members, false, classMatches)
                    end
                end
                -- Observe both types even in the other mode so switching modes,
                -- changing filters or updating an existing roster never invents NEW.
                entries[#entries + 1] = {
                    id = id, key = key, matches = matches, contacted = contacted,
                }
            end
        end
        tracker:Observe(context, entries, GetTime())
        priority = {}
        for _, entry in ipairs(entries) do
            if entry.contacted then tracker:Dismiss(entry.id) end
            if tracker:IsNew(entry.id, GetTime()) then priority[entry.id] = true end
        end
        if updateRows ~= false then UpdateRows() end
        ScheduleExpiry()
    end
    -- Blizzard sorts its cached results immediately before UpdateResults. Observe
    -- here so Main builds the final order once in the same refresh. Do not mutate
    -- Blizzard's results array or rebuild its provider from a row/timer hook.
    hooksecurefunc("LFGBrowseUtil_SortSearchResults", function(results)
        if results ~= browse.results or not browse:IsVisible() or browse.searching or browse.searchFailed then return end
        browse.arfNewRefreshOffset = browse.ScrollBox:GetDerivedScrollOffset()
        Observe(false)
    end)
    hooksecurefunc(browse, "UpdateResultList", UpdateRows)
    hooksecurefunc("LFGBrowseSearchEntry_Init", function(row) CancelHover(row); Decorate(row) end)
    hooksecurefunc("LFGBrowseSearchEntry_Update", function(row) Decorate(row) end)
    hooksecurefunc("LFGBrowseSearchEntry_OnClick", function(row)
        CancelHover(row)
        tracker:Dismiss(row.resultID)
        Decorate(row)
    end)
    -- Decorations only from row/timer hooks: no searches or OnUpdate loop.
    Observe()
end
