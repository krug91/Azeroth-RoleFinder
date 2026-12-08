local _, addon = ...
local RETENTION = 7 * 24 * 60 * 60
local MAX_PLAYERS, MAX_DUNGEONS = 500, 64

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function Read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if not ok then return nil end
    return Public(a), Public(b), Public(c), Public(d), Public(e), Public(f), Public(g), Public(h)
end

local function NameKey(name)
    name = Public(name)
    if type(name) ~= "string" then return nil end
    name = name:match("^%s*(.-)%s*$"):gsub("%s+", " ")
    if name == "" or #name > 200 then return nil end
    return name:lower(), name
end

local function ValidTime(value, now)
    return type(value) == "number" and value == value and value <= now and value > now - RETENTION
end

function addon.CreateDungeonHistory(data, now)
    if type(data) ~= "table" or data.version ~= 1 or type(data.players) ~= "table" then
        data = { version = 1, players = {} }
    end
    local history = { data = data }
    function history:Prune(at)
        local players = {}
        for key, player in pairs(data.players) do
            local canonical = type(player) == "table" and NameKey(player.name)
            if type(player) ~= "table" or canonical ~= key or type(player.dungeons) ~= "table" then
                data.players[key] = nil
            else
                local dungeons, latest = {}, 0
                for id, entry in pairs(player.dungeons) do
                    if type(id) ~= "string" or type(entry) ~= "table" or type(entry.name) ~= "string"
                        or entry.name == "" or #entry.name > 200 or not ValidTime(entry.lastSeen, at) then
                        player.dungeons[id] = nil
                    else
                        dungeons[#dungeons + 1] = { id = id, lastSeen = entry.lastSeen }
                        latest = math.max(latest, entry.lastSeen)
                    end
                end
                table.sort(dungeons, function(a, b) return a.lastSeen > b.lastSeen end)
                for index = MAX_DUNGEONS + 1, #dungeons do player.dungeons[dungeons[index].id] = nil end
                if #dungeons == 0 then data.players[key] = nil
                else players[#players + 1] = { key = key, lastSeen = latest } end
            end
        end
        table.sort(players, function(a, b) return a.lastSeen > b.lastSeen end)
        for index = MAX_PLAYERS + 1, #players do data.players[players[index].key] = nil end
    end
    function history:Record(name, instanceID, instanceName, at)
        local key, fullName = NameKey(name)
        if not key or type(instanceID) ~= "number" or instanceID <= 0 or instanceID ~= instanceID
            or type(instanceName) ~= "string" or instanceName == "" or #instanceName > 200
            or type(at) ~= "number" or at ~= at then return false end
        local player = data.players[key]
        if not player then
            player = { name = fullName, dungeons = {} }
            data.players[key] = player
        end
        local id = tostring(instanceID)
        local previous = player.dungeons[id]
        if previous and previous.lastSeen >= at then return false end
        player.dungeons[id] = { name = instanceName, lastSeen = at }
        return true
    end
    function history:GetEntries(name, at)
        local key = NameKey(name)
        local player = key and data.players[key]
        local entries = {}
        if player then
            for _, entry in pairs(player.dungeons) do
                if ValidTime(entry.lastSeen, at) then
                    entries[#entries + 1] = { name = entry.name, lastSeen = entry.lastSeen }
                end
            end
        end
        table.sort(entries, function(a, b)
            if a.lastSeen == b.lastSeen then return a.name < b.name end
            return a.lastSeen > b.lastSeen
        end)
        return entries
    end
    history:Prune(now)
    return history
end

local function Now() return Read(GetServerTime) or Read(time) end
local store
function addon.GetDungeonHistory(name)
    local now = Now()
    if not store or type(now) ~= "number" then return {} end
    return store:GetEntries(name, now)
end

function addon.DungeonHistoryAge(seen, now)
    -- Calendar days, rather than elapsed 24-hour blocks, match Today/Yesterday.
    if date and time then
        local today, thenDay = date("*t", now), date("*t", seen)
        today.hour, today.min, today.sec, today.isdst = 12, 0, 0, nil
        thenDay.hour, thenDay.min, thenDay.sec, thenDay.isdst = 12, 0, 0, nil
        local days = math.floor((time(today) - time(thenDay)) / 86400 + 0.5)
        if days <= 0 then return "Today" end
        if days == 1 then return "Yesterday" end
        return string.format("%d days ago", days)
    end
    local days = math.max(0, math.floor((now - seen) / 86400))
    if days == 0 then return "Today" end
    if days == 1 then return "Yesterday" end
    return string.format("%d days ago", days)
end

-- Collect independently of the LFG window: persistent history must work even
-- when the browser has never been opened. Party shard + client visibility are
-- required; membership alone never proves someone entered the dungeon.
local collector = CreateFrame("Frame")
local ready, inWorld, pollToken, lastPrune = false, false, nil, 0
local function UnitFullName(unit)
    -- Forever's second UnitName return is a surname, not a realm.
    local name = Read(GetUnitName, unit, true)
    if NameKey(name) then return name end
    local first, surname = Read(_G.UnitFullName, unit)
    if type(first) == "string" and type(surname) == "string" and surname ~= "" then
        return first .. " " .. surname
    end
end
local function DungeonContext()
    if not ready or not inWorld or not Read(IsInGroup) then return end
    local inside, kind = Read(IsInInstance)
    if not inside or kind ~= "party" then return end
    local name, instanceKind, _, _, _, _, _, id = Read(GetInstanceInfo)
    if instanceKind ~= "party" or type(name) ~= "string" or name == ""
        or type(id) ~= "number" or id <= 0 then return end
    return name, id
end
local Sample
Sample = function()
    local dungeon, id = DungeonContext()
    local now = Now()
    if not dungeon or type(now) ~= "number" then pollToken = nil; return end
    local ownKey = NameKey(UnitFullName("player"))
    local raid = Read(IsInRaid)
    local count = Read(GetNumGroupMembers)
    local changed = false
    if type(count) == "number" then
        local limit = raid and math.min(count, 40) or math.min(count - 1, 4)
        for index = 1, limit do
            local unit = (raid and "raid" or "party") .. index
            if Read(UnitExists, unit) and Read(UnitIsConnected, unit)
                and Read(UnitIsVisible, unit) and Read(UnitInPartyShard, unit) then
                local name = UnitFullName(unit)
                local key = NameKey(name)
                if key and ownKey and key ~= ownKey then
                    changed = store:Record(name, id, dungeon, now) or changed
                end
            end
        end
    end
    if now - lastPrune >= 60 then store:Prune(now); lastPrune = now end
    if changed and addon.RefreshDungeonHistoryRows then addon.RefreshDungeonHistoryRows() end
    -- A small party-only check catches members zoning in without changing the
    -- roster. The token invalidates pending checks on zoning out or group leave.
    if not pollToken then
        local token = {}
        pollToken = token
        C_Timer.After(30, function()
            if pollToken ~= token then return end
            pollToken = nil
            Sample()
        end)
    end
end
for _, event in ipairs({"ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "GROUP_ROSTER_UPDATE", "UNIT_CONNECTION"}) do
    collector:RegisterEvent(event)
end
collector:SetScript("OnEvent", function(_, event, unit)
    if event == "ADDON_LOADED" then
        if unit ~= "AzerothRoleFinder" or ready then return end
        local now = Now()
        if type(now) ~= "number" then return end
        store = addon.CreateDungeonHistory(AzerothRoleFinderHistory, now)
        AzerothRoleFinderHistory = store.data
        ready = true
    elseif event == "PLAYER_LEAVING_WORLD" then
        inWorld, pollToken = false, nil
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        inWorld = true
    elseif event == "UNIT_CONNECTION" then
        if type(unit) ~= "string" or not unit:match("^party%d+$") and not unit:match("^raid%d+$") then return end
    end
    Sample()
end)

function addon.SetupDungeonHistory(browse)
    local tooltip, activeSurface
    local function DisplayEntries(name, resultID)
        local sample = addon.GetDemoDungeonHistory and addon.GetDemoDungeonHistory(resultID, Now())
        if sample then return sample end
        return addon.GetDungeonHistory(name)
    end
    local function HideTooltip(surface)
        if not surface or surface == activeSurface then
            if tooltip then tooltip:Hide() end
            activeSurface = nil
        end
    end
    local function ShowTooltip(surface)
        local entries = DisplayEntries(surface.playerName, surface.resultID)
        if #entries == 0 then HideTooltip(); return end
        if not tooltip then
            tooltip = CreateFrame("GameTooltip", "AzerothRoleFinderHistoryTooltip", UIParent, "GameTooltipTemplate")
        end
        activeSurface = surface
        tooltip:SetOwner(surface, "ANCHOR_RIGHT")
        tooltip:SetText("Recently grouped" .. (addon.demoMode and " [DEMO]" or ""))
        if addon.demoMode then tooltip:AddLine("Example data. Nothing is added to saved history.", 1, 0.65, 0, true) end
        tooltip:AddLine("Dungeons shared in the last 7 days", 0.7, 0.7, 0.7)
        local now = Now()
        for index = 1, math.min(#entries, 8) do
            local entry = entries[index]
            tooltip:AddDoubleLine(entry.name, addon.DungeonHistoryAge(entry.lastSeen, now), 1, 1, 1, 0.7, 0.7, 0.7)
        end
        if #entries > 8 then tooltip:AddLine(string.format("%d more dungeons in the last 7 days", #entries - 8), 0.7, 0.7, 0.7) end
        tooltip:AddLine("Latest shared visit per dungeon. Completion is not tracked.", 0.7, 0.7, 0.7, true)
        tooltip:Show()
    end
    local function Clear(row)
        if row.arfHistoryBadge then
            row.arfHistoryBadge.playerName = nil
            row.arfHistoryBadge.resultID = nil
            row.arfHistoryBadge:Hide()
        end
        if row.arfHistoryWidthApplied and row.ActivityName then
            row.ActivityName:SetWidth(0)
            row.arfHistoryWidthApplied = nil
        end
    end
    local function Update(row)
        local info = row.resultID and C_LFGList.GetSearchResultInfo(row.resultID)
        local name = info and Public(info.leaderName)
        if not row.ActivityName or not info or info.numMembers ~= 1 or info.hasSelf
            or #DisplayEntries(name, row.resultID) == 0 then Clear(row); return end
        if not row.arfHistoryBadge then
            local badge = CreateFrame("Frame", nil, row)
            badge:SetSize(14, 14)
            badge:SetMouseClickEnabled(false)
            badge:SetMouseMotionEnabled(true)
            badge:SetPoint("LEFT", row.ActivityName, "RIGHT", 4, 0)
            badge.icon = badge:CreateTexture(nil, "ARTWORK")
            badge.icon:SetAllPoints()
            if not C_Texture or not C_Texture.GetAtlasInfo or C_Texture.GetAtlasInfo("worldquest-icon-clock") then
                badge.icon:SetAtlas("worldquest-icon-clock")
            else
                badge.icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
            end
            badge.icon:SetVertexColor(1, 0.82, 0)
            badge:SetScript("OnEnter", ShowTooltip)
            badge:SetScript("OnLeave", HideTooltip)
            badge:SetScript("OnHide", HideTooltip)
            row.arfHistoryBadge = badge
        end
        row.ActivityName:SetWidth(0)
        local natural = row.ActivityName:GetWidth()
        local left, right = row.ActivityName:GetLeft(), row:GetRight()
        local solo = row.DataDisplay and row.DataDisplay.Solo
        local rolesLeft = solo and solo.RolesText and solo.RolesText:GetLeft()
        if type(rolesLeft) == "number" then right = rolesLeft end
        if type(natural) == "number" and type(left) == "number" and type(right) == "number" then
            local available = right - left - 26
            if available < 40 then Clear(row); return end
            row.ActivityName:SetWidth(math.min(natural, available))
            row.arfHistoryWidthApplied = true
        end
        row.arfHistoryBadge.playerName = name
        row.arfHistoryBadge.resultID = row.resultID
        row.arfHistoryBadge.icon:SetDesaturated(info.isDelisted == true)
        row.arfHistoryBadge:SetAlpha(info.isDelisted and 0.35 or 1)
        row.arfHistoryBadge:Show()
        if activeSurface == row.arfHistoryBadge then ShowTooltip(activeSurface) end
    end
    hooksecurefunc("LFGBrowseSearchEntry_Init", function(row) HideTooltip(); Update(row) end)
    hooksecurefunc("LFGBrowseSearchEntry_Update", Update)
    addon.RefreshDungeonHistoryRows = function()
        HideTooltip()
        if browse:IsVisible() then browse.ScrollBox:ForEachFrame(Update) end
    end
    browse:HookScript("OnHide", function() HideTooltip() end)
    addon.RefreshDungeonHistoryRows()
end
