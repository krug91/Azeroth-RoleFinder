local root = arg[1] or "AzerothRoleFinder"
local addon = {}
assert(loadfile(root .. "/Filter.lua"))("AzerothRoleFinder", addon)
local checks = 0
local function check(value, message)
    checks = checks + 1
    assert(value, message)
end
local function player(class, tank, healer, dps)
    return { classFilename = class, lfgRoles = { tank = tank, healer = healer, dps = dps } }
end
local shaman = player("SHAMAN", false, true, true)
local priest = player("PRIEST", false, true, false)
local warrior = player("WARRIOR", true, false, true)
local state = addon.NewState()
check(addon.Matches(warrior, state), "No filters includes everyone")
state.roles.HEALER = true
check(addon.Matches(shaman, state) and addon.Matches(priest, state), "Role-only spans classes")
check(not addon.Matches(warrior, state), "Healer excludes tank/DPS")
state.classes.SHAMAN = true
check(addon.Matches(shaman, state) and not addon.Matches(priest, state), "Class AND role")
state.classes.PRIEST = true
check(addon.Matches(priest, state), "Class choices use OR")
state.classes = {}
state.roles.TANK = true
check(addon.Matches(warrior, state), "Role choices use OR")
check(addon.Matches(shaman, state), "Multi-role listing matches any selected role")
state.roles = {}
state.classes.WARRIOR = true
check(addon.Matches(warrior, state), "Class-only ignores roles")
check(not addon.Matches(nil, state), "Incomplete player data does not crash")
check(not addon.IsActive(addon.RestoreState(state, false)), "Fresh login clears saved filters")
check(addon.RestoreState(state, true).classes.WARRIOR, "Reload restores choices")
check(not addon.IsActive(addon.RestoreState({ classes = 42, roles = false }, true)), "Malformed saved data is safe")

local players = { [1] = shaman, [2] = priest, [3] = warrior }
local infos = { [1] = { numMembers = 1 }, [2] = { numMembers = 1 }, [3] = { numMembers = 1 }, [4] = { numMembers = 5 } }
local infoReads, playerReads = 0, 0
local function getInfo(id) infoReads = infoReads + 1; return infos[id] end
local function getPlayer(id) playerReads = playerReads + 1; return players[id] end
state = addon.NewState()
state.roles.HEALER = true
local rows, shown, total = addon.FilterResults({1, 2, 3, 4, 99}, state, getInfo, getPlayer)
check(#rows == 2 and shown == 2 and total == 3, "Active role filter excludes groups; deleted IDs skipped")
check(rows[2].resultID == 2 and rows[2].index == 2, "Result identity and source index retained")
local allRows = addon.FilterResults({1, 2, 3, 4}, addon.NewState(), getInfo, getPlayer)
check(#allRows == 4 and allRows[4].resultID == 4, "Reset restores group listings")

-- Run the real addon entrypoint against a small WoW frame/API harness.
local frames = {}
local methods = {}
local function noop() end
local frameMeta = { __index = function(_, key)
    if type(key)=="string" and key:match("^arf") then return nil end
    return methods[key] or noop
end }
local function frame()
    local f = setmetatable({ scripts = {}, shown = true, height = 535, range = 0, percentage = 0, assignments = 0 }, frameMeta)
    frames[#frames + 1] = f
    return f
end
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:RegisterEvent(event)
    self.registered=rawget(self,"registered") or {}
    self.registered[event]=true
end
function methods:SetMouseClickEnabled(value) self.mouseClicks=value end
function methods:HookScript(event, callback)
    local original = self.scripts[event]
    self.scripts[event] = function(...) if original then original(...) end; callback(...) end
end
function methods:SetHeight(h) self.height = h end
function methods:GetHeight() return self.height end
function methods:IsShown() return self.shown end
function methods:IsVisible()
    local parent = rawget(self, "parent")
    return self.shown and rawget(self, "visible") ~= false and (not parent or parent:IsVisible())
end
function methods:SetParent(parent) self.parent = parent end
function methods:SetShown(v) self.shown = v end
function methods:SetPoint(point, relativeTo, relativePoint, x, y)
    if type(relativeTo) == "number" then
        x, y, relativeTo, relativePoint = relativeTo, relativePoint, rawget(self, "parent"), point
    end
    self.lastPoint = { point, relativeTo, relativePoint, x, y }
end
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text end
function methods:SetTextColor(...) self.color = {...} end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
function methods:SetChecked(value) self.checked = value end
function methods:GetChecked() return self.checked end
function methods:CreateTexture() return frame() end
function methods:CreateFontString() return frame() end
function methods:GetDataProvider() return self.provider end
function methods:GetDerivedScrollRange() return self.range end
function methods:GetDerivedScrollOffset() return self.range * self.percentage end
function methods:SetScrollPercentage(value, immediate) self.percentage = value; self.immediate = immediate end
function methods:SetDataProvider(provider)
    self.provider = provider
    self.assignments = self.assignments + 1
    local extent = 0
    for _, node in ipairs(provider.nodes) do
        extent = extent + (node.data.dividerType and 26 or 82) + #node.nodes * 82
    end
    self.range = math.max(0, extent - 160)
    -- Simulate the view's retained-scroll/animation adjustment on reassignment.
    self.percentage = 0.8
end
CreateFrame = function(_, name, parent) local f = frame(); f.parent = parent; f.frameName=name; return f end
local hooks = {}
hooksecurefunc = function(object, method, callback)
    if type(object) == "string" then callback, method, object = method, object, _G end
    hooks[#hooks + 1] = { object = object, method = method }
    local original = object[method]
    object[method] = function(...) original(...); callback(...) end
end
LOCALIZED_CLASS_NAMES_MALE = setmetatable({}, { __index = function(_, k) return k end })
SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 1 }
PlaySound, InCombatLockdown = noop, function() return false end
GameTooltip = frame()
SlashCmdList = {}
local timers = {}
C_Timer = { After = function(delay, callback) timers[#timers + 1] = { delay = delay, callback = callback } end }
local function flushTimers()
    local pending = timers
    timers = {}
    for _, timer in ipairs(pending) do timer.callback() end
end
C_LFGList = { GetSearchResultInfo = getInfo, GetSearchResultPlayerInfo = getPlayer }
ScrollBoxConstants = { RetainScrollPosition = true, NoScrollInterpolation = true }
LFGVanillaBrowseDividerType = { CategorySolo = 1, CategoryGroup = 2 }
LFGVANILLA_SETTING_BROWSE_SHOW_COLLAPSIBLE_CATEGORIES = true
local function provider()
    local p = { nodes = {} }
    function p:Insert(data)
        local child = provider()
        child.data = data
        self.nodes[#self.nodes + 1] = child
        return child
    end
    return p
end
CreateTreeDataProvider = provider
LFGParentFrame = frame()
LFGBrowseFrame = frame()
LFGBrowseFrame.parent = LFGParentFrame
LFGBrowseFrame.ScrollBox = frame()
LFGBrowseFrame.ScrollBox.AnchorOffsetTop = -112
LFGBrowseFrame.ScrollBox.AnchorOffsetLeft = 7
LFGBrowseFrame.ScrollBox.AnchorOffsetRight = -6
LFGBrowseFrame.ScrollBox.AnchorOffsetBottom = 40
LFGBrowseFrame.ScrollBox.ScrollBarWidth = 16
LFGBrowseFrame.ScrollBar = frame()
LFGBrowseFrame.BackgroundArt = frame()
LFGBrowseFrame.NoResultsFound = frame()
LFGBrowseFrame.SearchingSpinner = frame()
LFGBrowseFrame.selectionBehavior = { ClearSelections = noop }
LFGBrowseFrame.UpdateButtonState = noop
LFGBrowseFrame.results = { 1, 2, 3, 4 }
LFGBrowseFrame.searching = false
LFGBrowseFrame.searchFailed = false
LFGBrowseFrame.totalResults = 4
LFGBrowseFrame.UpdateResults = function(self)
    self.ScrollBox:SetDataProvider(provider())
    self.NoResultsFound:SetShown(false)
end
if arg[2] then
    local sourceFile = assert(io.open(arg[2], "r"))
    local source = sourceFile:read("*a")
    sourceFile:close()
    local body = assert(source:match("(function LFGBrowseMixin:UpdateResults%(%)%s.-)\nfunction LFGBrowseMixin:SearchActiveEntry"), "Blizzard function not found")
    LFGBrowseMixin = {}
    assert(loadstring(body))()
    LFGBrowseFrame.UpdateResults = LFGBrowseMixin.UpdateResults
end
LFGBrowseFrame.UpdateResultList = function(self) self:UpdateResults() end
local eventsIndex = #frames + 1
assert(loadfile(root .. "/Main.lua"))("AzerothRoleFinder", addon)
local events = frames[eventsIndex]
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD", true, false)
check(LFGParentFrame.height == 705, "Browse grows by filter panel height")
local function click(kind, key)
    for _, f in ipairs(frames) do
        if rawget(f, "kind") == kind and rawget(f, "key") == key then
            f.scripts.OnClick(f)
            return f
        end
    end
    error("Button not found: " .. key)
end
LFGBrowseFrame.ScrollBox:SetScrollPercentage(0)
local beforeAssignments = LFGBrowseFrame.ScrollBox.assignments
click("roles", "HEALER")
local p = LFGBrowseFrame.ScrollBox.provider
check(#p.nodes == 1 and #p.nodes[1].nodes == 2, "Healer filter only builds matching Players")
check(LFGBrowseFrame.ScrollBox.assignments == beforeAssignments + 1, "Icon click assigns one filtered provider")
check(LFGBrowseFrame.ScrollBox.percentage == 0 and LFGBrowseFrame.ScrollBox.immediate, "Top stays at top without animated scroll")
check(p.nodes[1].nodes[2].data.resultID == 2, "Real row receives original Priest result ID")
click("classes", "SHAMAN")
check(#LFGBrowseFrame.ScrollBox.provider.nodes[1].nodes == 1, "Icon combination updates provider immediately")
check(ForeverLFGFiltersSession.classes.SHAMAN, "Icon edits are saved for reload")
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD", false, true)
check(ForeverLFGFiltersSession.classes.SHAMAN, "Entrypoint restores on reload")
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD", true, false)
check(not addon.IsActive(ForeverLFGFiltersSession), "Entrypoint clears on new login")
-- Blizzard's CreateAnchor("TOPLEFT", 7, -112) uses SetPoint's offset overload.
LFGBrowseFrame.ScrollBox:SetPoint("TOPLEFT", 7, -112)
check(LFGBrowseFrame.ScrollBox.lastPoint[5] == -112, "Addon does not rewrite Blizzard SetPoint calls")
check(LFGBrowseFrame.ScrollBox.lastPoint[2] == LFGBrowseFrame.ScrollBox.parent, "Blizzard's overloaded anchor resolves to the stable viewport")
check(LFGBrowseFrame.ScrollBox.parent.parent == LFGBrowseFrame, "Stable viewport separates layout without anchor hooks")
for _, hook in ipairs(hooks) do check(hook.method ~= "SetPoint", "No SetPoint hook can trigger a layout feedback loop") end
LFGBrowseFrame.shown = false
LFGBrowseFrame.scripts.OnHide()
check(LFGParentFrame.height == 535, "Other Blizzard tabs keep original height")
LFGBrowseFrame.shown = true
LFGBrowseFrame.scripts.OnShow()
check(LFGParentFrame.height == 705, "Reopening does not accumulate height")
click("classes", "MAGE")
check(#LFGBrowseFrame.ScrollBox.provider.nodes == 0, "No matching Players does not display unrelated Groups")
LFGBrowseFrame.results = {1, 2, 3}
LFGBrowseFrame:UpdateResultList()
check(LFGBrowseFrame.NoResultsFound.shown, "Empty filtered result has message")
SlashCmdList.FOREVERLFGFILTERS("reset")
check(not addon.IsActive(ForeverLFGFiltersSession), "Reset clears class and role filters")
for id = 10, 49 do
    infos[id] = { numMembers = 1 }
    players[id] = id % 2 == 0 and priest or warrior
end
LFGBrowseFrame.results = {}
for id = 10, 49 do table.insert(LFGBrowseFrame.results, id) end
SlashCmdList.FOREVERLFGFILTERS("reset")
local box = LFGBrowseFrame.ScrollBox
box:SetScrollPercentage(100 / box:GetDerivedScrollRange(), true)
click("roles", "HEALER")
check(math.abs(box:GetDerivedScrollOffset() - 100) < 0.001, "Filter preserves pixel position when result list shrinks")
local before = box.assignments
events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULT_UPDATED", 10)
flushTimers()
check(box.assignments == before, "Unchanged membership does not rebuild or move the list")
check(math.abs(box:GetDerivedScrollOffset() - 100) < 0.001, "Listing update preserves scroll")
local beforeReads, beforeBuilds = infoReads, box.assignments
for i = 1, 10000 do
    events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULT_UPDATED", 10 + i % 40)
end
check(#timers == 1 and timers[1].delay == 0.25, "10000 listing events queue one throttled batch")
check(infoReads == beforeReads, "Event storm does no immediate list scans")
flushTimers()
check(infoReads - beforeReads == 40, "Burst inspects only 40 unique changed listings")
check(box.assignments == beforeBuilds, "Unchanged event storm rebuilds no providers")
players[10] = warrior
events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULT_UPDATED", 10)
flushTimers()
check(box.assignments == beforeBuilds + 1, "Changed role membership triggers exactly one rebuild")
local hiddenReads = infoReads
LFGParentFrame.shown = false
for i = 1, 10000 do events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULT_UPDATED", 10) end
check(#timers == 0 and infoReads == hiddenReads, "Hidden parent blocks all event work even if Browse IsShown is true")
LFGBrowseFrame:UpdateResults()
check(infoReads == hiddenReads + (arg[2] and #LFGBrowseFrame.results or 0), "Hidden browser hook adds no filter reads to Blizzard refresh")
LFGParentFrame.shown = true
SlashCmdList.FOREVERLFGFILTERS("reset")
LFGBrowseFrame.results = {1, 2, 3, 4}
SlashCmdList.FOREVERLFGFILTERS("reset")
check(#box.provider.nodes == 2, "Runtime Reset restores Players and Groups")
local assignProvider = box.SetDataProvider
local failOnce = true
box.SetDataProvider = function(self, ...)
    if failOnce then failOnce = false; error("simulated client rendering failure") end
    return assignProvider(self, ...)
end
local captured, realPrint = {}, print
print = function(message) captured[#captured + 1] = tostring(message) end
click("roles", "HEALER")
SlashCmdList.FOREVERLFGFILTERS("status")
check(table.concat(captured, "\n"):find("assigning filtered list", 1, true), "Runtime failure reports exact failing stage")
check(table.concat(captured, "\n"):find("applying=false", 1, true), "Failure always releases reentrancy guard")
click("classes", "SHAMAN")
check(#box.provider.nodes == 1 and #box.provider.nodes[1].nodes == 1, "Next click filters successfully after client exception")
print = realPrint
local options = addon.NewState()
options.excluded.SHAMAN = true
check(not addon.Matches(shaman, options) and addon.Matches(priest, options), "Excluded class is removed while other classes remain")
options.classes.SHAMAN = true
check(not addon.Matches(shaman, options), "Exclusion wins over inclusion in conflicting data")
options = addon.NewState()
options.styles[2] = true
check(addon.Matches(priest, options, {generalPlaystyle=2}), "Selected playstyle matches API enum")
check(not addon.Matches(priest, options, {generalPlaystyle=3}), "Other playstyle is excluded")
check(not addon.Matches(priest, options, {}), "Unknown playstyle cannot satisfy an active style filter")
options.styles[3] = true
check(addon.Matches(priest, options, {generalPlaystyle=3}), "Multiple styles use OR")
options.excluded.SHAMAN, options.compact, options.newMatches = true, true, false
local restored = addon.RestoreState(options, true)
check(restored.styles[2] and restored.excluded.SHAMAN and restored.compact and not restored.newMatches, "Reload preserves new filter and display options")
check(not addon.IsActive(addon.RestoreState(options, false)), "New login resets new filters")
SlashCmdList.FOREVERLFGFILTERS("reset")
local hunterButton
for _, f in ipairs(frames) do
    if rawget(f, "kind") == "classes" and rawget(f, "key") == "HUNTER" then hunterButton=f end
end
hunterButton.scripts.OnClick(hunterButton, "RightButton")
check(ForeverLFGFiltersSession.excluded.HUNTER and hunterButton.excluded.shown, "Right click excludes class with red X")
hunterButton.scripts.OnClick(hunterButton, "LeftButton")
check(ForeverLFGFiltersSession.classes.HUNTER and not ForeverLFGFiltersSession.excluded.HUNTER, "Left click switches exclusion to inclusion")
SlashCmdList.FOREVERLFGFILTERS("reset")
infos[1].generalPlaystyle, infos[2].generalPlaystyle = 2, 3
local styleButton, compactCheck, newCheck
for _, f in ipairs(frames) do
    if rawget(f, "styleID") == 2 then styleButton=f end
    if rawget(f, "settingKey") == "compact" then compactCheck=f end
    if rawget(f, "settingKey") == "newMatches" then newCheck=f end
end
styleButton.scripts.OnClick(styleButton)
check(ForeverLFGFiltersSession.styles[2] and #box.provider.nodes[1].nodes == 1, "Style button filters live provider")
local disclosure
for _, f in ipairs(frames) do if rawget(f, "isStyleDisclosure") then disclosure=f end end
check(not styleButton.shown and disclosure.text:find("(1)", 1, true), "Collapsed Styles display active count")
disclosure.scripts.OnClick(disclosure)
check(styleButton.shown and LFGParentFrame.height == 755, "Expanding Styles reveals choices and grows window")
disclosure.scripts.OnClick(disclosure)
check(not styleButton.shown and ForeverLFGFiltersSession.styles[2] and LFGParentFrame.height == 705, "Collapsing keeps style filter active and reclaims height")
compactCheck:SetChecked(true)
compactCheck.scripts.OnClick(compactCheck)
check(ForeverLFGFiltersSession.compact and math.abs(LFGParentFrame.height - (535 + 170*0.85)) < .01, "Compact checkbox shrinks filter area and window")
newCheck:SetChecked(false)
newCheck.scripts.OnClick(newCheck)
check(not ForeverLFGFiltersSession.newMatches, "New matches checkbox stores disabled state")
SlashCmdList.FOREVERLFGFILTERS("reset")
assert(loadfile(root .. "/NewMatches.lua"))("AzerothRoleFinder", addon)
local tracker = addon.CreateNewTracker()
tracker:Observe("dungeon1", {{id=1, key="Priest", matches=true}}, 0)
check(not tracker:IsNew(1, 0), "First loaded player is baseline, not NEW")
tracker:Observe("dungeon1", {{id=1, key="Priest", matches=true}, {id=2, key="Shaman", matches=true}}, 5)
check(tracker:IsNew(2, 19.9) and not tracker:IsNew(2, 20), "NEW expires after exactly 15 seconds")
tracker:Observe("dungeon1", {{id=20, key="Shaman", matches=true}}, 25)
check(not tracker:IsNew(20, 25), "Same player with a different result ID does not become NEW again")
tracker:Observe("dungeon1", {{id=3, key="Tank", matches=false}}, 26)
tracker:Observe("dungeon1", {{id=3, key="Tank", matches=true}}, 27)
check(not tracker:IsNew(3, 27), "Changing filters does not mark a known player NEW")
tracker:Observe("dungeon1", {{id=4, key="Mage", matches=true}}, 28)
check(tracker:IsNew(4, 28), "New matching player gets badge")
tracker:Dismiss(4)
check(not tracker:IsNew(4, 28), "Click dismisses NEW immediately")
tracker:Observe("dungeon2", {{id=5, key="Rogue", matches=true}}, 29)
check(not tracker:IsNew(5, 29), "Changing dungeon starts a fresh baseline")
local clock = 100
GetTime = function() return clock end
LFGBrowseSearchEntry_Init, LFGBrowseSearchEntry_Update, LFGBrowseSearchEntry_OnClick = noop, noop, noop
local row = frame()
row.arfNewBadge = false
row.resultID = 1
box.ForEachFrame = function(_, callback) callback(row) end
LFGBrowseFrame.results = {1}
LFGBrowseFrame.ActivityDropdown = {selectedValues={1}}
LFGBrowseFrame.CategoryDropdown = {GetValue=function() return 2 end}
local markerState = addon.NewState()
addon.SetupNewMatches(LFGBrowseFrame, function() return markerState end)
check(not row.arfNewBadge.shown, "Baseline row rendered without badge")
infos[55], players[55] = {numMembers=1, leaderName="NewShaman"}, shaman
LFGBrowseFrame.results = {1,55}
row.resultID = 55
LFGBrowseFrame:UpdateResultList()
check(row.arfNewBadge.shown and row.arfNewGlow.shown, "Refresh decorates a newly matching visible row")
markerState.newMatches = false
addon.RefreshNewMatches()
check(not row.arfNewBadge.shown, "Disabling New matches immediately hides existing badge")
markerState.newMatches = true
addon.RefreshNewMatches()
LFGBrowseSearchEntry_OnClick(row)
check(not row.arfNewBadge.shown, "Blizzard row click clears decoration")
infos[56], players[56] = {numMembers=1, leaderName="NewPriest"}, priest
row.resultID = 56
LFGBrowseFrame.results = {1,55,56}
LFGBrowseFrame:UpdateResultList()
check(row.arfNewBadge.shown, "Another new player is highlighted")
clock = 115
flushTimers()
check(not row.arfNewBadge.shown and not row.arfNewGlow.shown, "Expiry timer clears decorations without rebuilding the list")
assert(loadfile(root .. "/RefreshAge.lua"))("AzerothRoleFinder", addon)
check(addon.FormatRefreshAge(0)=="Updated 0s ago", "Fresh response shows zero seconds")
check(addon.FormatRefreshAge(59)=="Updated 59s ago" and addon.FormatRefreshAge(60)=="Updated 1m ago", "Refresh age switches to minutes")
check(addon.FormatRefreshAge(3600)=="Updated 1h ago", "Refresh age switches to hours")
local tickers = {}
C_Timer.NewTicker = function(interval, callback)
    local ticker={interval=interval, callback=callback, cancelled=false}
    function ticker:Cancel() self.cancelled=true end
    tickers[#tickers+1]=ticker
    return ticker
end
local ageBrowse, ageLabel = frame(), frame()
local ageEvents=addon.SetupRefreshAge(ageBrowse, ageLabel)
check(ageLabel.text=="Not refreshed yet", "No invented timestamp before first response")
clock=200
ageEvents.scripts.OnEvent(ageEvents, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
check(ageLabel.text=="Updated 0s ago", "Successful response resets displayed age")
clock=230
tickers[#tickers].callback()
check(ageLabel.text=="Updated 30s ago", "Visible label advances with time")
ageEvents.scripts.OnEvent(ageEvents, "LFG_LIST_SEARCH_FAILED")
tickers[#tickers].callback()
check(ageLabel.text=="Updated 30s ago", "Failed refresh does not reset success clock")
ageBrowse:Hide()
check(tickers[#tickers].cancelled, "Hiding LFG cancels age ticker")
clock=270
ageBrowse:Show()
ageBrowse.scripts.OnShow(ageBrowse)
check(ageLabel.text=="Updated 1m ago" and not tickers[#tickers].cancelled, "Reopening preserves timestamp and resumes display ticker")
local buildsBeforeAge=box.assignments
clock=271
tickers[#tickers].callback()
check(box.assignments==buildsBeforeAge, "Age ticker never rebuilds player list")
SlashCmdList.FOREVERLFGFILTERS("reset")
LFGBrowseFrame.results={1,2,3,4}
LFGBrowseFrame.searching=true
LFGBrowseFrame:UpdateResults()
local statusLabel
for _, f in ipairs(frames) do if rawget(f,"text")=="Searching..." then statusLabel=f end end
check(statusLabel~=nil, "Search start displays Searching status")
LFGBrowseFrame.searching=false
local beforeSuccess=box.assignments
LFGBrowseFrame:UpdateResults()
check(statusLabel.text=="Players: 3 / 3", "Unfiltered success replaces stale Searching with player counts")
check(box.assignments==beforeSuccess+1, "Unfiltered success retains Blizzard provider without addon rebuild")
LFGBrowseFrame.searchFailed=true
LFGBrowseFrame:UpdateResults()
check(statusLabel.text=="Search failed", "Failure displays failed status")
LFGBrowseFrame.searchFailed=false
LFGBrowseFrame:UpdateResults()
check(statusLabel.text=="Players: 3 / 3", "Next successful response clears stale failure status")
local function countsFor(options)
    local _,_,_,_,counts = addon.FilterResults({1,2,3,4,999}, options, getInfo, getPlayer)
    return counts
end
local counterState = addon.NewState()
local counts = countsFor(counterState)
check(counts.TANK==1 and counts.HEALER==2 and counts.DAMAGER==2, "Counters include solo players and every declared role, not groups")
counterState.roles.HEALER=true
counts=countsFor(counterState)
check(counts.TANK==1 and counts.DAMAGER==2, "Role selection does not narrow role counters")
counterState.classes.SHAMAN=true
counts=countsFor(counterState)
check(counts.TANK==0 and counts.HEALER==1 and counts.DAMAGER==1, "Class selection narrows counters")
counterState.excluded.SHAMAN=true
counts=countsFor(counterState)
check(counts.HEALER==0 and counts.DAMAGER==0, "Class exclusion affects counters")
counterState=addon.NewState()
counterState.styles[3]=true
counts=countsFor(counterState)
check(counts.TANK==0 and counts.HEALER==1 and counts.DAMAGER==0, "Styles affect counters independently of role")
local roleButtons={}
for _, f in ipairs(frames) do if rawget(f,"kind")=="roles" then roleButtons[f.key]=f end end
SlashCmdList.FOREVERLFGFILTERS("reset")
check(roleButtons.HEALER.countLabel.text=="2" and roleButtons.DAMAGER.countLabel.text=="2", "Counts rendered on role icons")
click("roles","HEALER")
check(roleButtons.TANK.countLabel.text=="1", "Other role counts remain visible when Healer selected")
click("classes","SHAMAN")
check(roleButtons.HEALER.countLabel.text=="1" and roleButtons.TANK.countLabel.text=="0", "Class click immediately updates icon counts")
local buildsBeforeRoleUpdate=box.assignments
players[1]=player("SHAMAN",false,true,false)
events.scripts.OnEvent(events,"LFG_LIST_SEARCH_RESULT_UPDATED",1)
flushTimers()
check(roleButtons.DAMAGER.countLabel.text=="0", "Declared role change updates counters even when visible membership is unchanged")
check(box.assignments==buildsBeforeRoleUpdate, "Counter-only update does not rebuild or move player list")
players[1]=shaman
assert(loadfile(root .. "/PlayerArea.lua"))("AzerothRoleFinder", addon)
C_LFGList.GetSearchResultLeaderInfo=function(id)
    if id==4 then return {areaName="Stormwind City"} end
end
players[1].areaName="Western Plaguelands"
check(addon.GetListingArea(1)=="Western Plaguelands", "Solo area comes from player payload")
check(addon.GetListingArea(4)==nil, "Group listings do not display an area")
check(addon.GetListingArea(999)==nil, "Missing listing has no area")
check(addon.GetListingArea(2)==nil, "Missing optional area stays empty")
row.resultID, row.arfZoneText, row.arfZoneHit=1,false,false
local assignmentsBeforeArea=box.assignments
addon.SetupPlayerArea(LFGBrowseFrame)
check(row.arfZoneText.shown and row.arfZoneText.text=="Western Plaguelands", "Area rendered on existing visible row")
check(row.arfZoneText.lastPoint[1]=="TOPRIGHT", "Area is anchored at top right")
row.resultID=4
LFGBrowseSearchEntry_Init(row)
check(not row.arfZoneText.shown, "Recycled group row hides previous player area")
row.resultID=2
LFGBrowseSearchEntry_Update(row)
check(not row.arfZoneText.shown, "Recycled row clears previous area when unavailable")
row.resultID=1
players[1].areaName="Eastern Plaguelands"
LFGBrowseSearchEntry_Update(row)
check(row.arfZoneText.text=="Eastern Plaguelands" and row.arfZoneText.shown, "Normal listing update refreshes area")
check(row.arfZoneText.lastPoint[4]==-12 and row.arfZoneText.lastPoint[5]==-12, "Area has an inset away from row borders")
check(row.arfZoneText.color[2]==0.8 and row.arfZoneText.color[3]==1, "Active player area uses readable light blue")
infos[1].isDelisted=true
LFGBrowseSearchEntry_Update(row)
check(row.arfZoneText.color[1]==0.35, "Delisted area follows dimmed row styling")
infos[1].isDelisted=false
row.GetRight=function() return 430 end
row.Name=frame()
row.Name.GetRight=function() return 330 end
row.arfZoneText.SetWidth=function(self, width) self.areaWidth=width end
LFGBrowseSearchEntry_Update(row)
check(row.arfZoneText.areaWidth==78 and row.arfZoneText.shown, "Zone reserves space after long player name")
row.Name.GetRight=function() return 400 end
LFGBrowseSearchEntry_Update(row)
check(not row.arfZoneText.shown, "Zone never draws over name when no usable space remains")
check(addon.SameArea(" Western Plaguelands ","western plaguelands"), "Zone comparison ignores casing and outer whitespace")
check(not addon.SameArea(nil,nil) and not addon.SameArea("",""), "Unknown zones never match")
row.Name.GetRight=function() return 250 end
local ownZone="Eastern Plaguelands"
GetRealZoneText=function() return ownZone end
LFGBrowseSearchEntry_Update(row)
check(row.arfZoneText.color[2]==1 and row.arfZoneText.color[3]==0.4, "Same zone colors location green without extra label")
check(row.arfZoneText.text=="Eastern Plaguelands", "Same-zone label contains only full area name")
check(row.arfZoneHit.mouseClicks==false, "Zone hover surface cannot swallow row clicks")
row.arfZoneHit.scripts.OnEnter(row.arfZoneHit)
local areaTooltip
for _, f in ipairs(frames) do if rawget(f,"frameName")=="AzerothRoleFinderAreaTooltip" then areaTooltip=f end end
check(areaTooltip and areaTooltip.shown and areaTooltip.text=="Eastern Plaguelands", "Zone hover shows full untruncated area in tooltip")
row.arfZoneHit.scripts.OnLeave(row.arfZoneHit)
check(not areaTooltip.shown, "Zone tooltip hides on mouse leave")
ownZone="Orgrimmar"
local zoneEvents
for _, f in ipairs(frames) do
    local registered=rawget(f,"registered")
    if registered and registered.ZONE_CHANGED_NEW_AREA then zoneEvents=f end
end
zoneEvents.scripts.OnEvent(zoneEvents,"ZONE_CHANGED_NEW_AREA")
check(row.arfZoneText.color[3]==1 and row.arfZoneText.color[2]==0.8, "Moving to a different zone restores blue without search")
row.arfZoneHit.scripts.OnEnter(row.arfZoneHit)
row.resultID=4
LFGBrowseSearchEntry_Update(row)
check(not row.arfZoneHit.shown and not areaTooltip.shown, "Recycled group row clears hover tooltip and hit area")
check(box.assignments==assignmentsBeforeArea, "Area display never rebuilds player list")
local function NewHoverPlayer(id)
    infos[id],players[id]={numMembers=1,leaderName="HoverPlayer"..id},shaman
    table.insert(LFGBrowseFrame.results,id)
    row.resultID=id
    row:Show()
    LFGBrowseFrame:UpdateResultList()
    check(row.arfNewBadge.shown, "New hover test player starts highlighted")
end
local function BeginHover()
    row.scripts.OnEnter(row)
    local timer=table.remove(timers)
    check(timer.delay==1, "Hover queues a one-second timer")
    return timer.callback
end
NewHoverPlayer(1001)
local hover=BeginHover()
check(row.arfNewBadge.shown, "Hover does not clear NEW immediately")
clock=clock+1
hover()
check(not row.arfNewBadge.shown and not row.arfNewGlow.shown, "One second of hover dismisses NEW and glow")
NewHoverPlayer(1002)
hover=BeginHover()
row.scripts.OnLeave(row)
clock=clock+1
hover()
check(row.arfNewBadge.shown, "Quick mouse pass does not dismiss NEW")
hover=BeginHover()
LFGBrowseSearchEntry_Init(row)
clock=clock+1
hover()
check(row.arfNewBadge.shown, "Row recycling cancels pending hover acknowledgement")
hover=BeginHover()
row:Hide()
clock=clock+1
hover()
row:Show()
check(row.arfNewBadge.shown, "Hidden row cancels pending hover acknowledgement")
hover=BeginHover()
markerState.newMatches=false
addon.RefreshNewMatches()
markerState.newMatches=true
addon.RefreshNewMatches()
clock=clock+1
hover()
check(row.arfNewBadge.shown, "Disabling markers cancels old hover timer")
hover=BeginHover()
clock=clock+1
hover()
check(not row.arfNewBadge.shown, "A fresh complete hover still dismisses the marker")
print(string.format("PASS: %d checks (filter, session, Blizzard integration harness)", checks))
