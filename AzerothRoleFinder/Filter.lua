local _, addon = ...

addon.classOrder = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
addon.roleOrder = { "TANK", "HEALER", "DAMAGER" }
local roleKeys = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }

function addon.NewState()
    return { classes = {}, roles = {}, excluded = {}, styles = {}, newMatches = true, compact = false, stylesExpanded = false }
end

function addon.IsActive(state)
    return next(state.classes) ~= nil or next(state.roles) ~= nil or next(state.excluded or {}) ~= nil or next(state.styles or {}) ~= nil
end

function addon.Matches(player, state, info, ignoreRole)
    if not addon.IsActive(state) then return true end
    if not player then return false end
    if (state.excluded or {})[player.classFilename] then return false end
    if next(state.styles or {}) and not state.styles[info and info.generalPlaystyle or 0] then return false end
    if next(state.classes) and not state.classes[player.classFilename] then return false end
    if ignoreRole then return true end
    if not next(state.roles) then return true end
    local roles = player.lfgRoles or {}
    for role, key in pairs(roleKeys) do
        if state.roles[role] and roles[key] then return true end
    end
    return false
end

function addon.RoleMask(player)
    local roles = player and player.lfgRoles or {}
    return (roles.tank and 1 or 0) + (roles.healer and 2 or 0) + (roles.dps and 4 or 0)
end

-- Saved variables only bridge a UI reload. A fresh login always starts clean.
function addon.RestoreState(saved, isReload)
    local state = addon.NewState()
    if isReload and type(saved) == "table" then
        for _, class in ipairs(addon.classOrder) do
            if type(saved.classes) == "table" and saved.classes[class] == true then state.classes[class] = true end
            if type(saved.excluded) == "table" and saved.excluded[class] == true then state.excluded[class] = true; state.classes[class] = nil end
        end
        for id = 1, 4 do
            if type(saved.styles) == "table" and saved.styles[id] == true then state.styles[id] = true end
        end
        state.newMatches = saved.newMatches ~= false
        state.compact = saved.compact == true
        state.stylesExpanded = saved.stylesExpanded == true
        for _, role in ipairs(addon.roleOrder) do
            if type(saved.roles) == "table" and saved.roles[role] == true then state.roles[role] = true end
        end
    end
    return state
end

-- Active filters target individual Players. Reset restores group listings too.
function addon.FilterResults(results, state, getInfo, getPlayer)
    local entries, shown, total, snapshot = {}, 0, 0, {}
    local active = addon.IsActive(state)
    local counts = { TANK = 0, HEALER = 0, DAMAGER = 0 }
    for index, resultID in ipairs(results or {}) do
        local info = getInfo(resultID)
        if info then
            local solo = info.numMembers == 1
            if solo then total = total + 1 end
            local player = solo and getPlayer(resultID, 1) or nil
            local baseMatch = solo and addon.Matches(player, state, info, true)
            if baseMatch and player then
                for role, key in pairs(roleKeys) do
                    if player.lfgRoles and player.lfgRoles[key] then counts[role] = counts[role] + 1 end
                end
            end
            local matches = not active or (solo and addon.Matches(player, state, info))
            snapshot[resultID] = { matches = matches, solo = solo, roleMask = baseMatch and addon.RoleMask(player) or 0 }
            if matches then
                if solo then shown = shown + 1 end
                entries[#entries + 1] = { index = index, resultID = resultID, info = info }
            end
        end
    end
    return entries, shown, total, snapshot, counts
end
