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

function addon.SetupNewMatches(browse, getState)
    local tracker = addon.CreateNewTracker()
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
        local show = getState().mode ~= "groups" and getState().newMatches ~= false and browse:IsVisible() and tracker:IsNew(row.resultID, GetTime())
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
    local function Observe()
        if not browse:IsVisible() or browse.searching or browse.searchFailed then return end
        local activities = {}
        if browse.ActivityDropdown then
            for _, id in ipairs(browse.ActivityDropdown.selectedValues or {}) do activities[#activities + 1] = id end
        end
        table.sort(activities)
        local category = browse.CategoryDropdown and browse.CategoryDropdown:GetValue() or 0
        local context = tostring(category) .. ":" .. table.concat(activities, ",")
        local entries = {}
        for _, id in ipairs(browse.results or {}) do
            local info = C_LFGList.GetSearchResultInfo(id)
            if info and info.numMembers == 1 and not info.hasSelf then
                entries[#entries + 1] = {
                    id = id, key = info.leaderName or tostring(id),
                    matches = getState().mode ~= "groups" and addon.Matches(C_LFGList.GetSearchResultPlayerInfo(id, 1), getState(), info),
                }
            end
        end
        tracker:Observe(context, entries, GetTime())
        UpdateRows()
        ScheduleExpiry()
    end
    hooksecurefunc(browse, "UpdateResultList", Observe)
    hooksecurefunc("LFGBrowseSearchEntry_Init", function(row) CancelHover(row); Decorate(row) end)
    hooksecurefunc("LFGBrowseSearchEntry_Update", function(row) Decorate(row) end)
    hooksecurefunc("LFGBrowseSearchEntry_OnClick", function(row)
        CancelHover(row)
        tracker:Dismiss(row.resultID)
        Decorate(row)
    end)
    -- Decorations only: no provider replacement, server search or OnUpdate loop.
    Observe()
end
