local _, addon = ...

addon.classOrder = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
addon.roleOrder = { "TANK", "HEALER", "DAMAGER" }
local roleKeys = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }
local knownClasses = {}
for _, class in ipairs(addon.classOrder) do knownClasses[class] = true end

function addon.NewState()
    return { mode = "players", classes = {}, roles = {}, excluded = {}, styles = {},
        groupFilters = { roles = {}, styles = {}, stylesExpanded = false, excludeMyClass = false, paused = false },
        newMatches = true, compact = false, collapsed = false, paused = false, stylesExpanded = false, whisperImmediately = false }
end

function addon.ViewState(state)
    if state.mode == "groups" then return state.groupFilters end
    return state
end

local function PlayerActive(state)
    return next(state.classes) ~= nil or next(state.roles) ~= nil or next(state.excluded or {}) ~= nil or next(state.styles or {}) ~= nil
end

function addon.IsPaused(state)
    return addon.ViewState(state).paused == true
end

function addon.HasSelections(state)
    if state.mode == "groups" then
        local view = addon.ViewState(state)
        return next(view.roles) ~= nil or next(view.styles) ~= nil or view.excludeMyClass == true
    end
    return PlayerActive(state)
end

function addon.IsActive(state)
    return not addon.IsPaused(state) and addon.HasSelections(state)
end

function addon.ResetView(state)
    if state.mode == "groups" then
        state.groupFilters = { roles = {}, styles = {}, stylesExpanded = false, excludeMyClass = false, paused = false }
        return state
    end
    local reset = addon.NewState()
    reset.groupFilters = state.groupFilters
    reset.collapsed = state.collapsed
    return reset
end

function addon.Matches(player, state, info, ignoreRole)
    if state.paused == true or not PlayerActive(state) then return true end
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

local function HasSlot(members, role)
    local value = members and members[role .. "_REMAINING"]
    return type(value) == "number" and value > 0
end

function addon.GroupRoleMask(members)
    return (HasSlot(members, "TANK") and 1 or 0) + (HasSlot(members, "HEALER") and 2 or 0)
        + (HasSlot(members, "DAMAGER") and 4 or 0)
end

-- Read cached listing members only when this option is enabled. Unknown member
-- classes cannot establish that the group is free of the player's class.
function addon.GroupClassMatches(info, state, resultID, getPlayer, playerClass)
    if addon.IsPaused(state) or not addon.ViewState(state).excludeMyClass then return true end
    if not info or type(info.numMembers) ~= "number" or info.numMembers <= 1
        or type(getPlayer) ~= "function" or not knownClasses[playerClass] then return false end
    local complete = true
    for index = 1, info.numMembers do
        local member = getPlayer(resultID, index)
        local class = member and member.classFilename
        if class == playerClass then return false end
        if not knownClasses[class] then complete = false end
    end
    return complete
end

function addon.MatchesGroup(info, state, members, ignoreRole, classMatches)
    if not info or info.numMembers <= 1 then return false end
    local view = addon.ViewState(state)
    if addon.IsPaused(state) then return true end
    if view.excludeMyClass and classMatches ~= true then return false end
    if next(view.styles) and not view.styles[info.generalPlaystyle or 0] then return false end
    if ignoreRole or not next(view.roles) then return true end
    for _, role in ipairs(addon.roleOrder) do
        if view.roles[role] and HasSlot(members, role) then return true end
    end
    -- Missing slot data is unknown, never a guess from current composition.
    return false
end

function addon.ResultMatch(info, player, state, members, classMatches)
    if not info then return false, 0 end
    local solo = info.numMembers == 1
    if state.mode == "groups" then
        local base = not solo and addon.MatchesGroup(info, state, members, true, classMatches)
        return not solo and addon.MatchesGroup(info, state, members, false, classMatches), base and addon.GroupRoleMask(members) or 0
    end
    local base = solo and addon.Matches(player, state, info, true)
    return solo and addon.Matches(player, state, info), base and addon.RoleMask(player) or 0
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
        state.collapsed = saved.collapsed == true
        state.paused = saved.paused == true
        state.whisperImmediately = saved.whisperImmediately == true
        state.stylesExpanded = saved.stylesExpanded == true
        for _, role in ipairs(addon.roleOrder) do
            if type(saved.roles) == "table" and saved.roles[role] == true then state.roles[role] = true end
        end
        state.mode = saved.mode == "groups" and "groups" or "players"
        if type(saved.groupFilters) == "table" then
            local source = saved.groupFilters
            for _, role in ipairs(addon.roleOrder) do
                if type(source.roles) == "table" and source.roles[role] == true then state.groupFilters.roles[role] = true end
            end
            for id = 1, 4 do
                if type(source.styles) == "table" and source.styles[id] == true then state.groupFilters.styles[id] = true end
            end
            state.groupFilters.paused = source.paused == true
            state.groupFilters.stylesExpanded = source.stylesExpanded == true
            state.groupFilters.excludeMyClass = source.excludeMyClass == true
        end
    end
    return state
end

-- Filter the selected listing type, retaining native result IDs and order.
function addon.FilterResults(results, state, getInfo, getPlayer, getMembers, playerClass)
    local entries, shown, total, snapshot = {}, 0, 0, {}
    local groups = state.mode == "groups"
    local counts = { TANK = 0, HEALER = 0, DAMAGER = 0 }
    for index, resultID in ipairs(results or {}) do
        local info = getInfo(resultID)
        if info then
            local solo = info.numMembers == 1
            local target = groups and info.numMembers > 1 or not groups and solo
            if target then total = total + 1 end
            local player = not groups and solo and getPlayer(resultID, 1) or nil
            local members = groups and not solo and getMembers and getMembers(resultID) or nil
            local classMatches = groups and target and addon.GroupClassMatches(info, state, resultID, getPlayer, playerClass)
            local matches, mask = addon.ResultMatch(info, player, state, members, classMatches)
            for index, role in ipairs(addon.roleOrder) do
                if math.floor(mask / 2 ^ (index - 1)) % 2 == 1 then counts[role] = counts[role] + 1 end
            end
            snapshot[resultID] = { matches = matches, solo = solo, roleMask = mask }
            if matches then
                shown = shown + 1
                entries[#entries + 1] = { index = index, resultID = resultID, info = info }
            end
        end
    end
    return entries, shown, total, snapshot, counts
end
