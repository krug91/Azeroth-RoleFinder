local _, addon = ...
local MAX_BYTES, RETENTION, ACK_TIMEOUT, COOLDOWN = 255, 600, 5, 2
local suggestions = {
    simple = { dungeon = "Hi! Interested in {activity} as {role}.", area = "Hi! Interested in joining your group in {activity}.", activity = "Hi! Interested in joining your group for {activity}." },
    friendly = { dungeon = "Hi! Do you have room for {role} for {activity}?", area = "Hi! Are you still looking for people in {activity}?", activity = "Hi! Are you still looking for people for {activity}?" },
    short = { dungeon = "{activity} - {role}, any room?", area = "{activity} group - any room?", activity = "{activity} - any room?" },
}
local playerSuggestions = {
    simple = "Hi! Want to join our group?",
    friendly = "Hi! Would you like to join our group?",
    short = "Hi! Interested in joining our group?",
}
addon.whisperSuggestionOrder = { "simple", "friendly", "short" }

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end
local function Text(value)
    value = Public(value)
    return type(value) == "string" and value ~= "" and not value:find("[%c]") and value or nil
end
local function Now() return GetTime and GetTime() or 0 end
local function NameKey(name)
    name = Text(name)
    if not name or #name > 200 then return nil end
    name = name:match("^%s*(.-)%s*$"):gsub("%s+", " "):lower()
    local realm = GetNormalizedRealmName and Public(GetNormalizedRealmName())
    if not realm and GetRealmName then realm = Public(GetRealmName()) end
    if type(realm) == "string" then
        local base, suffix = name:match("^(.-)%-([^%-]+)$")
        if suffix and suffix:gsub("%s", "") == realm:lower():gsub("%s", "") then name = base end
    end
    return name ~= "" and name or nil
end
addon.WhisperNameKey = NameKey

function addon.ValidateWhisperTemplate(value, mode)
    value = Text(value)
    if not value or not value:find("%S") then return nil, "Enter a single-line message." end
    if #value > MAX_BYTES then return nil, "Message must fit within 255 bytes." end
    if mode == "players" and value:find("[{}]") then return nil, "Players messages use plain text without placeholders." end
    local remainder = value:gsub("{activity}", ""):gsub("{dungeon}", ""):gsub("{role}", "")
    if remainder:find("[{}]") then return nil, "Use only {activity} and {role} placeholders." end
    return value
end

function addon.WhisperSuggestion(id, context)
    if context and context.mode == "players" then return playerSuggestions[id] or playerSuggestions.simple end
    return (suggestions[id] or suggestions.simple)[context and context.kind or "activity"] or suggestions.simple.activity
end

function addon.LoadWhisperSettings(saved)
    local function Profile(value, mode)
        if type(value) == "table" then
            local template = addon.ValidateWhisperTemplate(value.template, mode)
            if template then return { template = template } end
            if suggestions[value.suggestion] then return { suggestion = value.suggestion } end
        end
        return { suggestion = "simple" }
    end
    local current = type(saved) == "table" and saved.version == 2
    return { version = 2, players = Profile(current and saved.players or nil, "players"),
        groups = Profile(current and saved.groups or saved, "groups") }
end

function addon.RenderWhisper(template, context)
    local valid, err = addon.ValidateWhisperTemplate(template, context and context.mode)
    if not valid then return nil, err end
    context = context or {}
    local missing
    local message = valid:gsub("{([%a]+)}", function(token)
        local value = Text(context[token == "dungeon" and "activity" or token])
        if not value then missing = true; return "" end
        return value
    end)
    if missing then return nil, "Activity or role is unclear. Review your message before sending." end
    if #message > MAX_BYTES then return nil, "Completed message exceeds 255 bytes." end
    if message:find("[%c{}]") or not message:find("%S") then return nil, "Enter a single-line message without unresolved placeholders." end
    return message
end

-- No chat history is loaded or saved. Only explicit sends create pending entries;
-- unrelated chat events cannot become records, even while one is pending.
function addon.CreateWhisperLog()
    local log = { sent = {}, pending = {}, attempts = {} }
    function log:Clear() self.sent, self.pending, self.attempts = {}, {}, {} end
    function log:Prune(now)
        for key, entry in pairs(self.sent) do if now >= entry.sentAt + RETENTION then self.sent[key] = nil end end
        for key, entry in pairs(self.pending) do if now >= entry.deadline then self.pending[key] = nil end end
        for key, at in pairs(self.attempts) do if now >= at + RETENTION then self.attempts[key] = nil end end
    end
    function log:Get(target, now) self:Prune(now); return self.sent[NameKey(target)] end
    function log:Begin(target, message, now)
        self:Prune(now)
        local key = NameKey(target)
        if not key then return nil, "This listing has no valid recipient." end
        if not Text(message) or #message > MAX_BYTES or message:find("[{}]") or not message:find("%S") then return nil, "Check your message before sending." end
        if self.pending[key] or (self.attempts[key] and now - self.attempts[key] < COOLDOWN) then return nil, "Please wait before sending again." end
        self.attempts[key] = now
        self.pending[key] = { target = target, message = message, deadline = now + ACK_TIMEOUT }
        return key
    end
    function log:Confirm(message, target, now)
        self:Prune(now)
        message = Public(message)
        local key = NameKey(target)
        local entry = key and self.pending[key]
        if not entry or type(message) ~= "string" or message ~= entry.message then return false end
        self.pending[key] = nil
        self.sent[key] = { target = entry.target, message = entry.message, sentAt = now }
        -- Bound memory even if a long session contacts many different players.
        local keys = {}
        for id, sent in pairs(self.sent) do keys[#keys + 1] = { id, sent.sentAt } end
        table.sort(keys, function(a, b) return a[2] > b[2] end)
        for index = 101, #keys do self.sent[keys[index][1]] = nil end
        return true
    end
    function log:NextExpiry()
        local earliest
        for _, entry in pairs(self.sent) do local at = entry.sentAt + RETENTION; if not earliest or at < earliest then earliest = at end end
        for _, entry in pairs(self.pending) do if not earliest or entry.deadline < earliest then earliest = entry.deadline end end
        return earliest
    end
    return log
end

function addon.GetWhisperContext(resultID, browse, state, selectedMode)
    if type(resultID) ~= "number" then return nil, "This listing is no longer available." end
    local info = C_LFGList.GetSearchResultInfo(resultID)
    local mode = (selectedMode or state.mode) == "groups" and "groups" or "players"
    if not info or type(Public(info.numMembers)) ~= "number" or info.numMembers < 1 or info.hasSelf
        or info.isDelisted or not NameKey(info.leaderName)
        or (mode == "players" and info.numMembers ~= 1) or (mode == "groups" and info.numMembers <= 1) then
        return nil, "This listing is no longer available."
    end
    local context = { resultID = resultID, target = info.leaderName, kind = "activity", mode = mode }
    if mode == "players" then context.kind = "player"; return context end
    local ids, selected, matches = {}, {}, {}
    for _, id in ipairs((browse.ActivityDropdown and browse.ActivityDropdown.selectedValues) or {}) do selected[id] = true end
    local activities = Public(info.activityIDs)
    for _, id in ipairs(type(activities) == "table" and activities or {}) do
        ids[#ids + 1] = id
        if selected[id] then matches[#matches + 1] = id end
    end
    local activityID = #matches == 1 and matches[1] or (#ids == 1 and ids[1] or nil)
    local activity = activityID and C_LFGList.GetActivityInfoTable and C_LFGList.GetActivityInfoTable(activityID)
    if activity then
        context.activity = Text(activity.fullName) or Text(activity.shortName)
        context.activityID = activityID
        local usesRoles = Public(activity.useDungeonRoleExpectations)
        context.kind = usesRoles == true and "dungeon" or usesRoles == false and "area" or "activity"
        if usesRoles == true then
            local roles = {}
            local names = { TANK = TANK or "Tank", HEALER = HEALER or "Healer", DAMAGER = DAMAGER or "DPS" }
            for _, role in ipairs(addon.roleOrder) do
                if state.groupFilters.roles[role] then roles[#roles + 1] = names[role] end
            end
            if #roles > 0 then context.role = table.concat(roles, " / ") end
        end
    end
    return context
end

function addon.SetupQuickWhisper(browse, getState)
    local controller = { browse = browse, getState = getState, log = addon.CreateWhisperLog() }
    controller.settings = addon.LoadWhisperSettings(AzerothRoleFinderWhisperSettings)
    AzerothRoleFinderWhisperSettings = controller.settings
    addon.quickWhisper = controller
    local events, timerToken = CreateFrame("Frame"), 0
    controller.events = events
    function controller:Refresh()
        if self.UpdateRows then self.UpdateRows() end
    end
    local function Schedule()
        timerToken = timerToken + 1
        local token, at = timerToken, controller.log:NextExpiry()
        if not next(controller.log.pending) then events:UnregisterEvent("CHAT_MSG_WHISPER_INFORM") end
        if not at then return end
        C_Timer.After(math.max(0.01, at - Now()), function()
            if token ~= timerToken then return end
            controller.log:Prune(Now())
            controller:Refresh()
            Schedule()
        end)
    end
    function controller:Template(context)
        local profile = self.settings[context and context.mode == "players" and "players" or "groups"]
        return profile.template or addon.WhisperSuggestion(profile.suggestion, context)
    end
    function controller:SaveTemplates(drafts)
        local settings = { version = 2 }
        for _, mode in ipairs({"players", "groups"}) do
            local draft = drafts[mode]
            local valid, err = addon.ValidateWhisperTemplate(draft and draft.text, mode)
            if not valid then return nil, (mode == "players" and "Players: " or "Groups: ") .. err end
            settings[mode] = suggestions[draft.selected] and valid == addon.WhisperSuggestion(draft.selected, draft.context)
                and { suggestion = draft.selected } or { template = valid }
        end
        self.settings = settings
        AzerothRoleFinderWhisperSettings = self.settings
        return true
    end
    function controller:Send(context, message)
        if type(context) ~= "table" then return nil, "Select a listing again before sending." end
        local current, err = addon.GetWhisperContext(context.resultID, browse, getState(), context.mode)
        if not current or NameKey(current.target) ~= NameKey(context.target)
            or current.activityID ~= context.activityID then return nil, err or "The listing changed. Select the group again." end
        local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
        if type(send) ~= "function" then return nil, "Whisper sending is unavailable on this client." end
        local key, problem = self.log:Begin(context.target, message, Now())
        if not key then return nil, problem end
        events:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
        local ok = pcall(send, message, "WHISPER", nil, context.target)
        if not ok then
            self.log.pending[key] = nil
            Schedule()
            return nil, "Unable to send. Please use Blizzard chat or try again."
        end
        self:Refresh()
        Schedule()
        return true
    end
    function controller:Click(resultID)
        local context, err = addon.GetWhisperContext(resultID, browse, getState())
        if not context then return nil, err end
        local message, reason = addon.RenderWhisper(self:Template(context), context)
        if getState().whisperImmediately and message and (context.activity or context.mode == "players") then return self:Send(context, message) end
        if not context.activity and context.mode ~= "players" then reason = "Multiple or unknown activities. Review your message before sending." end
        local fallback = context.mode == "players" and playerSuggestions.simple
            or context.activity and ("Hi! Interested in joining your group " .. (context.kind == "area" and "in " or "for ") .. context.activity .. ".")
            or "Hi! Interested in joining your group."
        self:OpenReview(context, message or fallback, reason)
        return true
    end
    events:RegisterEvent("PLAYER_LOGOUT")
    events:SetScript("OnEvent", function(_, event, message, target)
        if event == "PLAYER_LOGOUT" then
            timerToken = timerToken + 1
            controller.log:Clear()
            events:UnregisterEvent("CHAT_MSG_WHISPER_INFORM")
            if controller.CloseWhisperUI then controller.CloseWhisperUI() end
        elseif event == "CHAT_MSG_WHISPER_INFORM" and controller.log:Confirm(message, target, Now()) then
            if browse.arfAcknowledgeWhisper then browse.arfAcknowledgeWhisper(target) end
            controller:Refresh()
            Schedule()
        end
    end)
    addon.AttachWhisperUI(controller)
    return controller
end
