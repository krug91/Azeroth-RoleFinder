local root = arg[1] or "AzerothRoleFinder"
local addon = {}
assert(loadfile(root .. "/Filter.lua"))("AzerothRoleFinder", addon)
assert(loadfile(root .. "/QuickWhisper.lua"))("AzerothRoleFinder", addon)
assert(loadfile(root .. "/WhisperUI.lua"))("AzerothRoleFinder", addon)
assert(loadfile(root .. "/LocalMenu.lua"))("AzerothRoleFinder", addon)
assert(loadfile(root .. "/Onboarding.lua"))("AzerothRoleFinder", addon)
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
check(#allRows == 3 and allRows[3].resultID == 3, "Players mode without filters includes only solo listings")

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
function methods:SetSize(w,h) self.width,self.height=w,h end
function methods:SetAtlas(atlas) self.atlas=atlas end
function methods:RegisterCallback(event, callback, owner)
    self.callbacks=rawget(self,"callbacks") or {}
    self.callbacks[event]=function(...) callback(owner,...) end
end
function methods:SetupMenu(callback)
    local menu={entries={}}
    function menu:SetScrollMode(height) self.scrollHeight=height end
    function menu:CreateTitle(text) self.entries[#self.entries+1]={title=text} end
    function menu:CreateDivider() self.entries[#self.entries+1]={divider=true} end
    function menu:CreateButton(text,callback)
        local option={text=text,callback=callback}
        self.entries[#self.entries+1]=option
        return option
    end
    function menu:CreateCheckbox(text,isSelected,toggle)
        local option={text=text,isSelected=isSelected,toggle=toggle}
        function option:SetTooltip(tooltip) self.tooltip=tooltip end
        self.entries[#self.entries+1]=option
        return option
    end
    callback(self,menu)
    self.menu=menu
end
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:RegisterEvent(event)
    self.registered=rawget(self,"registered") or {}
    self.registered[event]=true
end
function methods:UnregisterEvent(event)
    if rawget(self,"registered") then self.registered[event]=nil end
end
function methods:SetEnabled(value) self.enabled=value end
function methods:Insert(text) self:SetText((self:GetText() or "")..text) end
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
function methods:GetParent() return self.parent end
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
CreateFrame = function(_, name, parent, template)
    local f = frame(); f.parent = parent; f.frameName=name
    return f
end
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
LFGBrowseFrame.CategoryDropdown=frame()
LFGBrowseFrame.CategoryDropdown.selectedCategoryID=0
function LFGBrowseFrame.CategoryDropdown:GetValue() return self.selectedCategoryID end
function LFGBrowseFrame.CategoryDropdown:SetValue(value) self.selectedCategoryID=value end
LFGBrowseFrame.ActivityDropdown=frame()
LFGBrowseFrame.ActivityDropdown.selectedValues={}
function LFGBrowseFrame.ActivityDropdown:UpdateHeader() end
function LFGBrowseFrame.ActivityDropdown:ValueReset() self.selectedValues={}; self:UpdateHeader() end
function LFGBrowseFrame.ActivityDropdown:ValueSetSelected(id, selected)
    if selected then self.selectedValues[#self.selectedValues+1]=id end
    self:UpdateHeader()
end
LFGBrowseFrame.RefreshButton=frame()
C_LFGList.GetActivityInfoTable=function() return nil end
C_LFGList.GetLfgCategoryInfo=function() return nil end
LFGUtil_GetFilteredActivities=function() return {} end
LFGBrowse_DoSearch=function() LFGBrowseFrame.arfSearchCalls=(LFGBrowseFrame.arfSearchCalls or 0)+1 end
function LFGBrowseFrame:SetSelectedSearchActivities(ids)
    self.ActivityDropdown:ValueReset()
    local info=C_LFGList.GetActivityInfoTable(ids[1])
    if info then self.CategoryDropdown:SetValue(info.categoryID) end
    for _,id in ipairs(ids) do self.ActivityDropdown:ValueSetSelected(id,true) end
    LFGBrowse_DoSearch()
end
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
LFGBrowseUtil_SortSearchResults = noop
LFGBrowseFrame.UpdateResultList = function(self) LFGBrowseUtil_SortSearchResults(self.results); self:UpdateResults() end
if arg[2] then
    local sourceFile = assert(io.open(arg[2], "r"))
    local source = sourceFile:read("*a")
    sourceFile:close()
    local body = assert(source:match("(function LFGBrowseMixin:UpdateResults%(%)%s.-)\nfunction LFGBrowseMixin:SearchActiveEntry"), "Blizzard function not found")
    LFGBrowseMixin = {}
    assert(loadstring(body))()
    LFGBrowseFrame.UpdateResults = LFGBrowseMixin.UpdateResults
    local selectionBody=assert(source:match("(function LFGBrowseMixin:SetSelectedSearchActivities%(activityIDs%)%s.-)\nfunction LFGBrowseMixin:ValidateSelection"), "Blizzard activity selection function not found")
    assert(loadstring(selectionBody))()
    LFGBrowseFrame.SetSelectedSearchActivities=LFGBrowseMixin.SetSelectedSearchActivities
    local refreshBody=assert(source:match("(function LFGBrowseMixin:UpdateResultList%(%)%s.-)\nfunction LFGBrowseMixin:UpdateResults"), "Blizzard refresh function not found")
    assert(loadstring(refreshBody))()
    C_LFGList.GetFilteredSearchResults=function() return #LFGBrowseFrame.results,LFGBrowseFrame.results end
    LFGBrowseFrame.UpdateResultList=LFGBrowseMixin.UpdateResultList
end
local profileTicks=0
debugprofilestop=function() profileTicks=profileTicks+0.5; return profileTicks end
local eventsIndex = #frames + 1
issecurevariable=function(object,key)
    local tainted=rawget(object,"testTaint")
    return not (tainted and tainted[key]), tainted and tainted[key]
end
local function nativeHeaderMutation() error("Addon must leave Blizzard's search header geometry untouched") end
LFGBrowseFrame.CategoryDropdown.SetWidth=nativeHeaderMutation
LFGBrowseFrame.ActivityDropdown.ClearAllPoints=nativeHeaderMutation
LFGBrowseFrame.ActivityDropdown.SetPoint=nativeHeaderMutation
LFGBrowseFrame.RefreshButton.ClearAllPoints=nativeHeaderMutation
LFGBrowseFrame.RefreshButton.SetPoint=nativeHeaderMutation
assert(loadfile(root .. "/Main.lua"))("AzerothRoleFinder", addon)
local events = frames[eventsIndex]
local emptyHelp
for _,f in ipairs(frames) do
    if rawget(f,"isFilterEmptyState") then emptyHelp=f end
end

events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD", true, false)
check(LFGParentFrame.height == 733, "Browse grows by filter panel height")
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
check(LFGParentFrame.height == 733, "Reopening does not accumulate height")
click("classes", "MAGE")
check(#LFGBrowseFrame.ScrollBox.provider.nodes == 0, "No matching Players does not display unrelated Groups")
LFGBrowseFrame.results = {1, 2, 3}
LFGBrowseFrame:UpdateResultList()
check(emptyHelp.shown and not LFGBrowseFrame.NoResultsFound.shown, "Empty filtered result shows helpful guidance instead of the native empty label")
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
check(#box.provider.nodes == 1 and #box.provider.nodes[1].nodes == 3, "Runtime Reset restores all players in Players mode")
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
local styleButton, compactOption, newOption, settingsControl
for _, f in ipairs(frames) do
    if rawget(f, "styleID") == 2 then styleButton=f end
    if rawget(f,"isSettingsButton") then
        settingsControl=f
        for _,option in ipairs(f.menu.entries) do
            if option.text=="Compact" then compactOption=option end
            if option.text=="New matches" then newOption=option end
        end
    end
end
styleButton.scripts.OnClick(styleButton)
check(ForeverLFGFiltersSession.styles[2] and #box.provider.nodes[1].nodes == 1, "Style button filters live provider")
local disclosure
for _, f in ipairs(frames) do if rawget(f, "isStyleDisclosure") then disclosure=f end end
check(not styleButton.shown and disclosure.text:find("(1)", 1, true), "Collapsed Styles display active count")
disclosure.scripts.OnClick(disclosure)
check(styleButton.shown and LFGParentFrame.height == 759, "Expanding Styles reveals choices and grows window")
disclosure.scripts.OnClick(disclosure)
check(not styleButton.shown and ForeverLFGFiltersSession.styles[2] and LFGParentFrame.height == 733, "Collapsing keeps style filter active and reclaims height")
compactOption.toggle()
check(ForeverLFGFiltersSession.compact and math.abs(LFGParentFrame.height - (535 + 198*0.85)) < .01, "Compact checkbox shrinks filter area and window")
newOption.toggle()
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
LFGBrowseFrame.ActivityDropdown.selectedValues={1}
LFGBrowseFrame.CategoryDropdown:SetValue(2)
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
check(box.assignments==beforeSuccess+2, "Search success filters native mixed results to Players exactly once")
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
-- Social indicators must identify solo players only and remain safe when rows
-- are recycled, names are long, Discord is visible, or relationship data changes.
assert(loadfile(root .. "/PlayerSocial.lua"))("AzerothRoleFinder", addon)
infos[2001]={numMembers=1,numCharFriends=1,numBNetFriends=0,numGuildMates=0}
local isFriend,isGuild=addon.GetListingSocial(2001)
check(isFriend and not isGuild, "Character friend is recognized from solo listing")
infos[2001].numCharFriends,infos[2001].numBNetFriends=0,1
check(addon.GetListingSocial(2001), "Battle.net friend is recognized without scanning friend roster")
infos[2001].numGuildMates=1
isFriend,isGuild=addon.GetListingSocial(2001)
check(isFriend and isGuild, "Friend and guild indicators can both apply")
infos[2002]={numMembers=5,numCharFriends=1,numGuildMates=1}
isFriend,isGuild=addon.GetListingSocial(2002)
check(not isFriend and not isGuild, "Group relationships never imply the leader is a friend or guildmate")
infos[2003]={numMembers=1,hasSelf=true,numCharFriends=1,numGuildMates=1}
isFriend,isGuild=addon.GetListingSocial(2003)
check(not isFriend and not isGuild, "Own listing is not socially marked")
infos[2004]={numMembers=1}
isFriend,isGuild=addon.GetListingSocial(2004)
check(not isFriend and not isGuild, "Missing optional relationship counts are safe")
check(not addon.GetListingSocial(99999), "Deleted social result is safe")
local socialRow=frame()
socialRow.resultID,socialRow.NameMaxWidth=2001,200
socialRow.Name,socialRow.Level,socialRow.ClassIcon=frame(),frame(),frame()
socialRow.DiscordIcon,socialRow.NewPlayerFriendlyIcon=frame(),frame()
socialRow.DiscordIcon.GetWidth=function() return 16 end
socialRow.NewPlayerFriendlyIcon.GetWidth=function() return 20 end
socialRow.DiscordIcon:Hide()
socialRow.NewPlayerFriendlyIcon:Hide()
socialRow.Name.naturalWidth=250
socialRow.Name.SetWidth=function(self,width) self.explicitWidth=width end
socialRow.Name.GetWidth=function(self) return self.explicitWidth and self.explicitWidth>0 and self.explicitWidth or self.naturalWidth end
local socialBrowse=frame()
socialBrowse.ScrollBox=frame()
socialBrowse.ScrollBox.ForEachFrame=function(_,callback) callback(socialRow) end
local assignmentsBeforeSocial=box.assignments
local timersBeforeSocial=#timers
addon.SetupPlayerSocial(socialBrowse)
check(socialRow.arfFriendBadge.shown and socialRow.arfGuildBadge.shown, "Both badges decorate an already visible player")
check(socialRow.Name.explicitWidth==160, "Long name reserves room for two badges within native name width")
check(socialRow.arfFriendBadge.lastPoint[2]==socialRow.Name and socialRow.arfGuildBadge.lastPoint[2]==socialRow.arfFriendBadge, "Social badges appear after name in friend/guild order")
check(socialRow.Level.lastPoint[2]==socialRow.arfGuildBadge, "Level follows the social badges")
check(socialRow.arfFriendBadge.mouseClicks==false and socialRow.arfGuildBadge.mouseClicks==false, "Social tooltip surfaces do not intercept row clicks")
LFGBrowseSearchEntry_Update(socialRow)
check(socialRow.Name.explicitWidth==160, "Repeated social updates do not progressively shrink long names")
socialRow.DiscordIcon:Show()
socialRow.NewPlayerFriendlyIcon:Show()
LFGBrowseSearchEntry_Update(socialRow)
check(socialRow.Name.explicitWidth==119 and socialRow.Level.lastPoint[2]==socialRow.DiscordIcon, "Discord and newcomer icons retain space alongside social badges")
check(socialRow.DiscordIcon.lastPoint[2]==socialRow.arfGuildBadge, "Discord stays between badges and level")
socialRow.arfGuildBadge.scripts.OnEnter(socialRow.arfGuildBadge)
local socialTooltip
for _,f in ipairs(frames) do if rawget(f,"frameName")=="AzerothRoleFinderSocialTooltip" then socialTooltip=f end end
check(socialTooltip and socialTooltip.shown and socialTooltip.text=="Guild member", "Guild badge tooltip explains its meaning")
socialRow.resultID=2002
LFGBrowseSearchEntry_Init(socialRow)
check(not socialRow.arfFriendBadge.shown and not socialRow.arfGuildBadge.shown and not socialTooltip.shown, "Recycled group row clears badges and tooltip")
check(socialRow.DiscordIcon.lastPoint[2]==socialRow.Name and socialRow.Name.explicitWidth==159, "Recycled row restores native name width and Discord anchor")
socialRow.resultID=2001
socialRow.DiscordIcon:Hide()
socialRow.NewPlayerFriendlyIcon:Hide()
infos[2001].numBNetFriends=0
LFGBrowseSearchEntry_Update(socialRow)
check(not socialRow.arfFriendBadge.shown and socialRow.arfGuildBadge.shown and socialRow.Name.explicitWidth==180, "Relationship update removes friend badge while retaining guild badge")
socialRow.arfGuildBadge.scripts.OnEnter(socialRow.arfGuildBadge)
socialBrowse:Hide()
check(not socialTooltip.shown, "Closing browser hides the social tooltip")
socialRow.resultID=nil
LFGBrowseSearchEntry_Update(socialRow)
check(not socialRow.arfGuildBadge.shown and socialRow.Level.lastPoint[2]==socialRow.Name, "Empty recycled row restores level anchor")
check(box.assignments==assignmentsBeforeSocial and #timers==timersBeforeSocial, "Social decorations never rebuild list or schedule polling")
assert(loadfile(root .. "/DungeonHistory.lua"))("AzerothRoleFinder", addon)
local historyNow=2000000000
local history=addon.CreateDungeonHistory(nil,historyNow)
check(history:Record("Elara Bright",289,"Scholomance",historyNow-100), "First shared dungeon is recorded")
history:Record("Elara Bright",329,"Stratholme",historyNow-200)
history:Record("  Elara   Bright  ",289,"Scholomance",historyNow)
local recent=history:GetEntries("elara bright",historyNow)
check(#recent==2 and recent[1].name=="Scholomance" and recent[1].lastSeen==historyNow, "Multiple dungeons sort newest first and repeat visits replace the previous time")
check(not history:Record("Elara Bright",289,"Scholomance",historyNow-50), "Older observations cannot move last-seen time backwards")
history:Record("Elara Other",289,"Scholomance",historyNow)
check(#history:GetEntries("Elara Other",historyNow)==1, "Forever surnames distinguish players with the same first name")
check(#addon.CreateDungeonHistory(history.data,historyNow):GetEntries("Elara Bright",historyNow)==2, "History survives restoration from saved variables")
check(#history:GetEntries("Elara Bright",historyNow+7*86400)==0, "Seven-day retention excludes expired encounters")
history:Prune(historyNow+7*86400)
check(next(history.data.players)==nil, "Expired player records are removed from saved data")
local corrupt={version=1,players={[false]=false,bad=123,other={name="Other",dungeons={bad={name="Dungeon",lastSeen=historyNow+1}}}}}
check(next(addon.CreateDungeonHistory(corrupt,historyNow).data.players)==nil, "Malformed and future-dated saved records are discarded safely")
local bounded=addon.CreateDungeonHistory(nil,historyNow)
for i=1,505 do bounded:Record("Player "..i,1,"Dungeon",historyNow-i) end
bounded:Prune(historyNow)
local boundedCount=0
for _ in pairs(bounded.data.players) do boundedCount=boundedCount+1 end
check(boundedCount==500 and #bounded:GetEntries("Player 505",historyNow)==0, "History bounds keep the 500 most recent players")
for i=1,70 do bounded:Record("Many Dungeons",i,"Dungeon "..i,historyNow-i) end
bounded:Prune(historyNow)
check(#bounded:GetEntries("Many Dungeons",historyNow)==64, "Per-player dungeon data has a finite bound")
local historyCollector
for _,f in ipairs(frames) do
    local registered=rawget(f,"registered")
    if registered and registered.PLAYER_LEAVING_WORLD then historyCollector=f end
end
check(historyCollector~=nil, "Dungeon collector exists independently of opening the LFG browser")
local grouped,inside,instanceType=false,false,"none"
local instanceName,instanceID="Scholomance",289
local peers={
    party1={name="Elara Bright",visible=true,shard=true,online=true},
    party2={name="Mira Dawn",visible=true,shard=false,online=true},
    party3={name="Borin Stone",visible=false,shard=true,online=true},
    party4={name="Tharn Ash",visible=true,shard=true,online=false},
}
GetServerTime=function() return historyNow end
IsInGroup=function() return grouped end
IsInRaid=function() return false end
GetNumGroupMembers=function() return 5 end
IsInInstance=function() return inside,instanceType end
GetInstanceInfo=function() return instanceName,instanceType,1,"Normal",5,false,false,instanceID end
GetUnitName=function(unit) return unit=="player" and "Krug Silentgrave" or peers[unit] and peers[unit].name end
UnitExists=function(unit) return peers[unit]~=nil end
UnitIsConnected=function(unit) return peers[unit] and peers[unit].online end
UnitIsVisible=function(unit) return peers[unit] and peers[unit].visible end
UnitInPartyShard=function(unit) return peers[unit] and peers[unit].shard end
AzerothRoleFinderHistory=nil
local historyAssignments=box.assignments
local function Collect(event,unit) historyCollector.scripts.OnEvent(historyCollector,event,unit) end
local idleTimers=#timers
Collect("ADDON_LOADED","AzerothRoleFinder")
Collect("PLAYER_ENTERING_WORLD")
check(next(AzerothRoleFinderHistory.players)==nil and #timers==idleTimers, "Solo open world does not record history or poll")
grouped=true
Collect("GROUP_ROSTER_UPDATE")
check(next(AzerothRoleFinderHistory.players)==nil and #timers==idleTimers, "Quest group in an outdoor zone is not recorded")
inside,instanceType=true,"raid"
Collect("PLAYER_ENTERING_WORLD")
check(#timers==idleTimers, "Raid instances do not start dungeon collection")
instanceType="party"
Collect("PLAYER_ENTERING_WORLD")
check(#addon.GetDungeonHistory("Elara Bright")==1, "Visible connected party member in the same shard is recorded inside a dungeon")
check(#addon.GetDungeonHistory("Mira Dawn")==0 and #addon.GetDungeonHistory("Borin Stone")==0 and #addon.GetDungeonHistory("Tharn Ash")==0, "Other shards, invisible units and disconnected members are excluded")
local firstPoll=table.remove(timers)
check(firstPoll.delay==30, "Collector uses a low-frequency check only while grouped inside a dungeon")
peers.party2.shard=true
historyNow=historyNow+30
firstPoll.callback()
check(#addon.GetDungeonHistory("Mira Dawn")==1, "A member entering later is detected without a roster change")
local cancelledPoll=table.remove(timers)
Collect("PLAYER_LEAVING_WORLD")
local beforeLoading=#timers
cancelledPoll.callback()
check(#timers==beforeLoading, "Loading invalidates an already scheduled dungeon check")
instanceName,instanceID="Stratholme",329
historyNow=historyNow+100
Collect("PLAYER_ENTERING_WORLD")
recent=addon.GetDungeonHistory("Elara Bright")
check(#recent==2 and recent[1].name=="Stratholme", "Same group in another dungeon produces a separate history entry")
local exitPoll=table.remove(timers)
grouped=false
Collect("GROUP_ROSTER_UPDATE")
exitPoll.callback()
check(#timers==beforeLoading, "Leaving the group stops checks immediately")
grouped=true
local secret={}
issecretvalue=function(value) return value==secret end
peers.party1.name=secret
UnitInPartyShard=function() return secret end
local oldSeen=addon.GetDungeonHistory("Elara Bright")[1].lastSeen
historyNow=historyNow+100
Collect("GROUP_ROSTER_UPDATE")
check(addon.GetDungeonHistory("Elara Bright")[1].lastSeen==oldSeen, "Restricted identity or shard values are skipped without comparisons or persistence")
issecretvalue=nil
peers.party1.name="Elara Bright"
UnitInPartyShard=function(unit) return peers[unit] and peers[unit].shard end
grouped=false
Collect("GROUP_ROSTER_UPDATE")
local historyRow=frame()
historyRow.resultID=3001
infos[3001]={numMembers=1,leaderName="Elara Bright"}
historyRow.ActivityName,historyRow.Level=frame(),frame()
historyRow.ActivityName.GetLeft=function() return 10 end
historyRow.ActivityName.SetWidth=function(self,width) self.explicitWidth=width end
historyRow.ActivityName.GetWidth=function(self) return self.explicitWidth and self.explicitWidth>0 and self.explicitWidth or 240 end
historyRow.GetRight=function() return 430 end
historyRow.DataDisplay={Solo={RolesText=frame()}}
historyRow.DataDisplay.Solo.RolesText.GetLeft=function() return 210 end
historyRow.Level:SetPoint("BOTTOMLEFT",socialRow.Name,"BOTTOMRIGHT",4,0)
local nativeLevelAnchor=historyRow.Level.lastPoint
local historyBrowse=frame()
historyBrowse.ScrollBox=frame()
historyBrowse.ScrollBox.ForEachFrame=function(_,callback) callback(historyRow) end
addon.SetupDungeonHistory(historyBrowse)
check(historyRow.arfHistoryBadge.shown and historyRow.arfHistoryBadge.lastPoint[2]==historyRow.ActivityName, "History clock is placed after activity text on the second line")
check(historyRow.ActivityName.explicitWidth==174 and historyRow.Level.lastPoint==nativeLevelAnchor, "Long dungeon text reserves clock space before roles without touching the level")
check(historyRow.arfHistoryBadge.mouseClicks==false, "History hover never intercepts player selection or invites")
function methods:AddDoubleLine(left,right)
    self.doubleLines=rawget(self,"doubleLines") or {}
    self.doubleLines[#self.doubleLines+1]={left,right}
end
historyRow.arfHistoryBadge.scripts.OnEnter(historyRow.arfHistoryBadge)
local historyTooltip
for _,f in ipairs(frames) do if rawget(f,"frameName")=="AzerothRoleFinderHistoryTooltip" then historyTooltip=f end end
check(historyTooltip and historyTooltip.shown and historyTooltip.text=="Recently grouped", "Clock hover explains recently grouped history")
check(#historyTooltip.doubleLines==2 and historyTooltip.doubleLines[1][1]=="Stratholme", "Tooltip lists several shared dungeons with newest first")
infos[3002]={numMembers=5,leaderName="Elara Bright"}
historyRow.resultID=3002
LFGBrowseSearchEntry_Init(historyRow)
check(not historyRow.arfHistoryBadge.shown and not historyTooltip.shown and historyRow.ActivityName.explicitWidth==0, "Recycled group row clears history and restores activity width")
historyRow.resultID=3001
infos[3001].hasSelf=true
LFGBrowseSearchEntry_Update(historyRow)
check(not historyRow.arfHistoryBadge.shown, "Own listing never displays a shared history badge")
infos[3001].hasSelf=false
LFGBrowseSearchEntry_Update(historyRow)
historyRow.arfHistoryBadge.scripts.OnEnter(historyRow.arfHistoryBadge)
historyBrowse:Hide()
check(not historyTooltip.shown, "Closing LFG hides the history tooltip")
historyBrowse:Show()
historyNow=historyNow+7*86400
LFGBrowseSearchEntry_Update(historyRow)
check(not historyRow.arfHistoryBadge.shown, "Expired seven-day history removes the clock")
check(box.assignments==historyAssignments, "History collection and decoration never replace the LFG data provider")
date,time=os.date,os.time
local noon=time({year=2026,month=12,day=8,hour=12})
check(addon.DungeonHistoryAge(noon,noon)=="Today" and addon.DungeonHistoryAge(noon-86400,noon)=="Yesterday" and addon.DungeonHistoryAge(noon-3*86400,noon)=="3 days ago", "History labels use readable calendar days")
-- Demo data is a display overlay, never a fake LFG result or saved visit.
local function HistoryFingerprint()
    local entries={}
    for name,p in pairs(AzerothRoleFinderHistory.players) do
        for id,entry in pairs(p.dungeons) do
            entries[#entries+1]=name.."|"..id.."|"..entry.name.."|"..entry.lastSeen
        end
    end
    table.sort(entries)
    return table.concat(entries,"\n")
end
local beforeDemoHistory=HistoryFingerprint()
local beforeDemoFilters=ForeverLFGFiltersSession
local beforeDemoAssignments,beforeDemoScroll,beforeDemoTimers=box.assignments,box.percentage,#timers
infos[4001]={numMembers=1,leaderName="Demo Player",numCharFriends=0,numGuildMates=0}
infos[4002]={numMembers=1,leaderName="Another Player"}
infos[4003]={numMembers=1,leaderName="Real Friend",numCharFriends=1,numGuildMates=0}
infos[4004]={numMembers=1,leaderName="Fourth Player"}
infos[4005]={numMembers=5,leaderName="Demo Group",numCharFriends=2}
infos[4006]={numMembers=1,leaderName="Own Listing",hasSelf=true}
socialRow.resultID,historyRow.resultID=4001,4001
socialBrowse:Show()
historyBrowse:Show()
SlashCmdList.FOREVERLFGFILTERS("demo")
check(addon.demoMode and socialRow.arfFriendBadge.shown and socialRow.arfGuildBadge.shown, "Demo command shows both social icons on the first visible player")
local demoTitle
for _,f in ipairs(frames) do
    if type(rawget(f,"text"))=="string" and f.text:match("Azeroth RoleFinder.*%[DEMO%]") then demoTitle=f end
end
check(demoTitle~=nil, "Filter header visibly identifies demo mode")
check(historyRow.arfHistoryBadge.shown and #addon.GetDemoDungeonHistory(4001,historyNow)==3, "Demo history clock works without a real dungeon visit")
check(#addon.GetDungeonHistory("Demo Player")==0, "Real history API remains free of demo records")
socialRow.arfGuildBadge.scripts.OnEnter(socialRow.arfGuildBadge)
check(socialTooltip.text=="Guild member [DEMO]", "Social tooltip identifies example relationship data")
historyTooltip.doubleLines={}
historyRow.arfHistoryBadge.scripts.OnEnter(historyRow.arfHistoryBadge)
check(historyTooltip.text=="Recently grouped [DEMO]" and #historyTooltip.doubleLines==3, "History tooltip identifies demo and shows the example dungeons")
local case2,case3,case4=addon.GetDemoCase(4002),addon.GetDemoCase(4003),addon.GetDemoCase(4004)
check(case2.friend and not case2.guild and not case3.friend and case3.guild and not case4.friend and not case4.guild, "Demo includes friend-only, guild-only and unmarked players")
check(addon.GetDemoCase(4001)==addon.GetDemoCase(4001), "Demo pattern is stable across repeated row updates")
check(addon.GetDemoCase(4005)==nil and addon.GetDemoCase(4006)==nil, "Demo never labels groups or own listings")
function methods:AddLine(text)
    self.notes=rawget(self,"notes") or {}
    self.notes[#self.notes+1]=text
end
historyRow.resultID=4002
addon.RefreshDungeonHistoryRows()
historyTooltip.doubleLines,historyTooltip.notes={},{}
historyRow.arfHistoryBadge.scripts.OnEnter(historyRow.arfHistoryBadge)
check(#historyTooltip.doubleLines==8, "Demo overflow renders only the eight most recent dungeons")
local overflowNote=false
for _,note in ipairs(historyTooltip.notes) do if note=="2 more dungeons in the last 7 days" then overflowNote=true end end
check(overflowNote, "Demo exercises the additional-dungeon count")
check(HistoryFingerprint()==beforeDemoHistory and ForeverLFGFiltersSession==beforeDemoFilters and ForeverLFGFiltersSession.demoMode==nil, "Demo does not change saved history or persist into filter settings")
check(infos[4001].numCharFriends==0 and infos[4001].numGuildMates==0 and infos[4001].leaderName=="Demo Player", "Demo does not modify native player result data")
check(box.assignments==beforeDemoAssignments and box.percentage==beforeDemoScroll and #timers==beforeDemoTimers, "Demo never rebuilds results, scrolls the list or schedules background work")
SlashCmdList.FOREVERLFGFILTERS("demo off")
check(not addon.demoMode and not socialRow.arfFriendBadge.shown and not socialRow.arfGuildBadge.shown and not historyRow.arfHistoryBadge.shown, "Demo off immediately restores real empty indicators")
check(not socialTooltip.shown and not historyTooltip.shown and demoTitle.text=="Azeroth RoleFinder", "Leaving demo hides its tooltips and restores the title")
check(socialRow.Name.explicitWidth==200 and socialRow.Level.lastPoint[2]==socialRow.Name and historyRow.ActivityName.explicitWidth==0, "Leaving demo restores original name, level and activity spacing")
socialRow.resultID=4003
addon.RefreshSocialRows()
check(socialRow.arfFriendBadge.shown and not socialRow.arfGuildBadge.shown and not socialRow.arfFriendBadge.isDemo, "Real friendship remains visible after exiting demo")
SlashCmdList.FOREVERLFGFILTERS("demo on")
SlashCmdList.FOREVERLFGFILTERS("demo invalid")
check(addon.demoMode, "Explicit demo on works and invalid arguments do not change mode")
SlashCmdList.FOREVERLFGFILTERS("demo")
check(not addon.demoMode and addon.GetDemoDungeonHistory(4001,historyNow)==nil, "Repeating demo command exits and restores real history lookup")
check(HistoryFingerprint()==beforeDemoHistory, "Exiting and re-entering demo never leaves saved sample data")
-- Groups use authoritative open-slot data, not guesses from group composition.
local groupState=addon.NewState()
groupState.mode="groups"
groupState.classes.PRIEST,groupState.roles.TANK,groupState.excluded.WARRIOR=true,true,true
local groupInfos={
    [7001]={numMembers=4,generalPlaystyle=2},
    [7002]={numMembers=3,generalPlaystyle=2},
    [7003]={numMembers=2,generalPlaystyle=3},
    [7004]={numMembers=3,generalPlaystyle=2},
    [7005]={numMembers=1,generalPlaystyle=2},
}
local openSlots={
    [7001]={TANK_REMAINING=0,HEALER_REMAINING=1,DAMAGER_REMAINING=0},
    [7002]={TANK_REMAINING=1,HEALER_REMAINING=0,DAMAGER_REMAINING=1},
    [7003]={TANK_REMAINING=0,HEALER_REMAINING=0,DAMAGER_REMAINING=1},
}
local function groupInfo(id) return groupInfos[id] end
local slotReads=0
local function memberInfo(id) slotReads=slotReads+1; return openSlots[id] end
local function noPlayerRead() error("Groups must not query individual player roles") end
local groupResults={7001,7002,7003,7004,7005,7999}
local groupRows,groupShown,groupTotal,groupSnapshot,groupCounts=addon.FilterResults(groupResults,groupState,groupInfo,noPlayerRead,memberInfo)
check(#groupRows==4 and groupShown==4 and groupTotal==4, "Groups mode includes only group listings and counts groups")
check(groupCounts.TANK==1 and groupCounts.HEALER==1 and groupCounts.DAMAGER==2, "Group role counters count listings with open slots")
groupState.groupFilters.roles.HEALER=true
groupRows=addon.FilterResults(groupResults,groupState,groupInfo,noPlayerRead,memberInfo)
check(#groupRows==1 and groupRows[1].resultID==7001, "Healer group filter uses HEALER_REMAINING")
groupState.groupFilters.roles.TANK=true
groupRows=addon.FilterResults(groupResults,groupState,groupInfo,noPlayerRead,memberInfo)
check(#groupRows==2 and groupRows[2].resultID==7002 and groupRows[2].index==2, "Selected group roles use OR and preserve native order and IDs")
groupState.groupFilters.styles[3]=true
groupRows=addon.FilterResults(groupResults,groupState,groupInfo,noPlayerRead,memberInfo)
check(#groupRows==0, "Group styles combine with needed roles using AND")
groupState.groupFilters.roles={DAMAGER=true}
groupRows,groupShown,groupTotal,groupSnapshot,groupCounts=addon.FilterResults(groupResults,groupState,groupInfo,noPlayerRead,memberInfo)
check(#groupRows==1 and groupRows[1].resultID==7003 and groupCounts.DAMAGER==1, "Group styles restrict role counts independently of player filters")
check(not addon.MatchesGroup(groupInfos[7004],groupState,nil), "Missing slot counts never imply a group needs a role")
check(addon.GroupRoleMask({TANK_REMAINING=-1,HEALER_REMAINING="1",DAMAGER_REMAINING=0})==0, "Invalid or nonpositive remaining counts are not open positions")
local groupRestored=addon.RestoreState(groupState,true)
check(groupRestored.mode=="groups" and groupRestored.groupFilters.roles.DAMAGER and groupRestored.classes.PRIEST and groupRestored.roles.TANK, "Reload preserves mode and separate player/group filters")
local freshModes=addon.RestoreState(groupState,false)
check(freshModes.mode=="players" and next(freshModes.groupFilters.roles)==nil and next(freshModes.classes)==nil, "Fresh login resets both modes to Players defaults")
local resetGroup=addon.ResetView(groupRestored)
check(resetGroup.mode=="groups" and not addon.IsActive(resetGroup) and resetGroup.classes.PRIEST and resetGroup.roles.TANK, "Reset in Groups leaves player selections intact")
resetGroup.groupFilters.roles.HEALER=true
resetGroup.mode="players"
local resetPlayer=addon.ResetView(resetGroup)
check(not addon.IsActive(resetPlayer) and resetPlayer.groupFilters.roles.HEALER, "Reset in Players leaves group selections intact")

for id,info in pairs(groupInfos) do infos[id]=info end
C_LFGList.GetSearchResultMemberCounts=memberInfo
LFGBrowseFrame.results={1,2,7001,7002,7003,7004}
SlashCmdList.FOREVERLFGFILTERS("reset")
click("classes","PRIEST")
click("roles","HEALER")
local tabs={}
for _,f in ipairs(frames) do
    local mode=rawget(f,"mode")
    if mode=="players" or mode=="groups" then tabs[mode]=f end
end
check(tabs.players and tabs.groups, "Both mode selectors exist in the filter card")
local function Switch(mode) tabs[mode].scripts.OnClick(tabs[mode]) end
box:SetScrollPercentage(0)
Switch("groups")
check(ForeverLFGFiltersSession.mode=="groups" and #box.provider.nodes==1 and #box.provider.nodes[1].nodes==4, "Groups selector immediately filters cached results to Groups")
check(not hunterButton.shown and settingsControl.shown and roleButtons.HEALER.shown, "Groups hides class choices while retaining role icons and shared settings gear")
check(LFGParentFrame.height==698 and box.percentage==0, "Groups reclaims class-row height without scrolling down")
check(ForeverLFGFiltersSession.classes.PRIEST and ForeverLFGFiltersSession.roles.HEALER and not next(ForeverLFGFiltersSession.groupFilters.roles), "Switching modes preserves player choices without applying them to groups")
click("roles","HEALER")
check(ForeverLFGFiltersSession.groupFilters.roles.HEALER and #box.provider.nodes[1].nodes==1 and box.provider.nodes[1].nodes[1].data.resultID==7001, "Existing role icons edit the selected group's needed-role filter")
check(roleButtons.TANK.countLabel.text=="1" and roleButtons.HEALER.countLabel.text=="1" and roleButtons.DAMAGER.countLabel.text=="2", "Role counters show groups with space independently of selected role")
styleButton.scripts.OnClick(styleButton)
check(ForeverLFGFiltersSession.groupFilters.styles[2] and not ForeverLFGFiltersSession.styles[2] and roleButtons.DAMAGER.countLabel.text=="1", "Style controls store separate group selections")
roleButtons.HEALER.scripts.OnEnter(roleButtons.HEALER)
check(GameTooltip.text=="Groups with room for Healer", "Groups role tooltip explains open-position semantics")
disclosure.scripts.OnClick(disclosure)
check(ForeverLFGFiltersSession.groupFilters.stylesExpanded and styleButton.shown and LFGParentFrame.height==724, "Group Styles expands within its own layout")
Switch("players")
check(hunterButton.shown and settingsControl.shown and LFGParentFrame.height==733 and not styleButton.shown, "Players restores class icons and previous collapsed layout with settings in the gear")
check(#box.provider.nodes[1].nodes==1 and box.provider.nodes[1].nodes[1].data.resultID==2, "Returning to Players restores the Priest/Healer result")
Switch("groups")
check(styleButton.shown and ForeverLFGFiltersSession.groupFilters.roles.HEALER, "Returning to Groups restores its role/style selections and expansion")
openSlots[7001].HEALER_REMAINING=0
events.scripts.OnEvent(events,"LFG_LIST_SEARCH_RESULT_UPDATED",7001)
flushTimers()
check(#box.provider.nodes==0 and emptyHelp.shown and emptyHelp.title.text=="No groups match your filters.", "A group filling its healer slot disappears and shows filter guidance on the native update event")
openSlots[7001].HEALER_REMAINING=1
events.scripts.OnEvent(events,"LFG_LIST_SEARCH_RESULT_UPDATED",7001)
flushTimers()
check(#box.provider.nodes[1].nodes==1 and not LFGBrowseFrame.NoResultsFound.shown, "A newly available healer slot returns without a server search")
local beforeGroupBurst,readsBeforeGroupBurst=box.assignments,slotReads
for _=1,20 do events.scripts.OnEvent(events,"LFG_LIST_SEARCH_RESULT_UPDATED",7002) end
flushTimers()
check(box.assignments==beforeGroupBurst and slotReads==readsBeforeGroupBurst+1, "Unchanged group event bursts query once without rebuilding the list")
SlashCmdList.FOREVERLFGFILTERS("reset")
check(ForeverLFGFiltersSession.mode=="groups" and #box.provider.nodes[1].nodes==4 and not styleButton.shown, "Reset clears only the current Groups filters and expansion")
Switch("players")
check(ForeverLFGFiltersSession.classes.PRIEST and ForeverLFGFiltersSession.roles.HEALER, "Group reset does not erase the player's saved filter choices")
-- Optional group class exclusion uses every listed member, including non-leaders.
local classState=addon.NewState()
classState.mode="groups"
classState.groupFilters.excludeMyClass=true
local groupPlayers={
    [7001]={player("WARRIOR"),player("PRIEST"),player("MAGE"),player("PALADIN")},
    [7002]={player("WARRIOR"),player("ROGUE"),player("SHAMAN")},
    [7003]={player("MAGE"),player("DRUID")},
    [7004]={player("MAGE"),player("PRIEST")}, -- Third member is not yet available.
}
local classReads=0
local function listingPlayer(id,index)
    classReads=classReads+1
    return groupPlayers[id] and groupPlayers[id][index]
end
local classRows,_,classTotal,_,classCounts=addon.FilterResults(groupResults,classState,groupInfo,listingPlayer,memberInfo,"ROGUE")
check(#classRows==2 and classRows[1].resultID==7001 and classRows[2].resultID==7003 and classTotal==4,
    "Without my class checks non-leader members, excludes unknown rosters and preserves source order")
check(classCounts.TANK==0 and classCounts.HEALER==1 and classCounts.DAMAGER==1,
    "Group role counters respect the class exclusion independently of needed-role selection")
classState.groupFilters.roles.HEALER=true
classRows=addon.FilterResults(groupResults,classState,groupInfo,listingPlayer,memberInfo,"ROGUE")
check(#classRows==1 and classRows[1].resultID==7001, "Class exclusion combines with open-role filtering")
classState.groupFilters.styles[3]=true
classRows=addon.FilterResults(groupResults,classState,groupInfo,listingPlayer,memberInfo,"ROGUE")
check(#classRows==0, "Class exclusion, playstyle and needed role combine with AND")
classState.groupFilters.roles={}
classRows=addon.FilterResults(groupResults,classState,groupInfo,listingPlayer,memberInfo,"ROGUE")
check(#classRows==1 and classRows[1].resultID==7003, "Class exclusion works with no role selected")
check(not addon.GroupClassMatches(groupInfos[7001],classState,7001,listingPlayer,nil),
    "An unknown local player class does not silently bypass the class filter")
check(not addon.GroupClassMatches(groupInfos[7001],classState,7001,nil,"ROGUE"),
    "Unavailable member API does not claim that a group has no matching class")
groupPlayers[7003][2].classFilename="UNKNOWN"
check(not addon.GroupClassMatches(groupInfos[7003],classState,7003,listingPlayer,"ROGUE"),
    "Unrecognized member class data remains unknown")
groupPlayers[7003][2].classFilename="DRUID"
check(not addon.GroupClassMatches(groupInfos[7001],classState,7001,listingPlayer,"WARRIOR"),
    "The group leader is included in class checks")
local restoredClass=addon.RestoreState(classState,true)
check(restoredClass.groupFilters.excludeMyClass and addon.IsActive(restoredClass), "Reload preserves the group class icon")
check(not addon.RestoreState(classState,false).groupFilters.excludeMyClass, "Fresh login clears the group class icon")
check(not addon.RestoreState({groupFilters={excludeMyClass="true"}},true).groupFilters.excludeMyClass,
    "Malformed saved class setting is not enabled")
check(not addon.ResetView(restoredClass).groupFilters.excludeMyClass, "Groups Reset also clears class exclusion")
classState.groupFilters.excludeMyClass=false
classState.groupFilters.styles={}
local readsBeforeOff=classReads
classRows=addon.FilterResults(groupResults,classState,groupInfo,listingPlayer,memberInfo,"ROGUE")
check(#classRows==4 and classReads==readsBeforeOff, "Disabling class exclusion restores unknown groups without any member reads")
classState.mode="players"
classState.groupFilters.excludeMyClass=true
classRows=addon.FilterResults({1,2,3},classState,getInfo,getPlayer,memberInfo,"ROGUE")
check(#classRows==3, "Group class exclusion never changes Players results")

-- Exercise the real controls and native member-update path with a stable size/scroll.
UnitClass=function() return "Rogue","ROGUE",4 end
C_LFGList.GetSearchResultPlayerInfo=function(id,index)
    if groupInfos[id] then return listingPlayer(id,index) end
    return getPlayer(id,index)
end
Switch("groups")
local noClassCheck
for _,f in ipairs(frames) do
    if rawget(f,"settingKey")=="excludeMyClass" then noClassCheck=f end
end
check(noClassCheck and noClassCheck.shown and not noClassCheck.excluded.shown, "Class icon is visible only in Groups and defaults off")
local classHeight=LFGParentFrame.height
box:SetScrollPercentage(0)
noClassCheck.scripts.OnClick(noClassCheck)
check(ForeverLFGFiltersSession.groupFilters.excludeMyClass and #box.provider.nodes[1].nodes==2,
    "Class icon immediately filters existing group results")
check(LFGParentFrame.height==classHeight and box.percentage==0,
    "Class icon adds no window height and does not scroll the list")
noClassCheck.scripts.OnEnter(noClassCheck)
check(GameTooltip.text=="Exclude my class — ROGUE", "Class icon provides an explanatory hover tooltip")
click("roles","HEALER")
check(#box.provider.nodes[1].nodes==1 and box.provider.nodes[1].nodes[1].data.resultID==7001,
    "Class icon combines with the existing Needs controls")
groupPlayers[7001][4].classFilename="ROGUE"
for _=1,20 do events.scripts.OnEvent(events,"LFG_LIST_SEARCH_RESULT_UPDATED",7001) end
flushTimers()
check(#box.provider.nodes==0, "A non-leader changing to the local class removes a group even when member count is unchanged")
groupPlayers[7001][4].classFilename="PALADIN"
events.scripts.OnEvent(events,"LFG_LIST_SEARCH_RESULT_UPDATED",7001)
flushTimers()
check(#box.provider.nodes[1].nodes==1, "The group returns on its native update when the matching class leaves")
local assignmentsBeforeClassBurst=box.assignments
local readsBeforeClassBurst=classReads
for _=1,20 do events.scripts.OnEvent(events,"LFG_LIST_SEARCH_RESULT_UPDATED",7001) end
flushTimers()
check(box.assignments==assignmentsBeforeClassBurst and classReads==readsBeforeClassBurst+4,
    "Unchanged class-update bursts inspect one roster once without rebuilding the list")
Switch("players")
check(not noClassCheck.shown and ForeverLFGFiltersSession.groupFilters.excludeMyClass,
    "Players hides the class icon and retains its separate group setting")
SlashCmdList.FOREVERLFGFILTERS("reset")
check(ForeverLFGFiltersSession.groupFilters.excludeMyClass, "Reset in Players preserves the group class setting")
Switch("groups")
check(noClassCheck.excluded.shown, "Returning to Groups restores the active class icon")
SlashCmdList.FOREVERLFGFILTERS("reset")
check(not noClassCheck.excluded.shown and not ForeverLFGFiltersSession.groupFilters.excludeMyClass and #box.provider.nodes[1].nodes==4,
    "Reset in Groups clears the class icon and restores all groups")

-- Compact class control and native shared settings menu.
check(noClassCheck.width==30 and noClassCheck.height==30 and noClassCheck.lastPoint[4]==285
    and noClassCheck.lastPoint[5]==roleButtons.HEALER.lastPoint[5],
    "Class control is a 30px square after the role counters on the Needs row")
check(noClassCheck.icon.atlas=="groupfinder-icon-class-rogue", "Class control uses the local character's class atlas")
check(settingsControl and settingsControl.menu.entries[1].title=="Current mode" and newOption and compactOption,
    "Native gear menu contains shared New matches and Compact choices")
check(newOption.tooltip and compactOption.tooltip, "Both display settings explain their effect on hover")
local displayAssignments=box.assignments
local priorNew=ForeverLFGFiltersSession.newMatches
newOption.toggle()
check(newOption.isSelected()==not priorNew and box.assignments==displayAssignments,
    "Shared NEW setting toggles through the menu without rebuilding results")
Switch("players")
check(newOption.isSelected()==not priorNew, "The same NEW menu choice applies when switching back to Players")
newOption.toggle()
Switch("groups")
noClassCheck.scripts.OnClick(noClassCheck)
check(noClassCheck.excluded.shown and ForeverLFGFiltersSession.groupFilters.excludeMyClass,
    "Clicking the compact icon enables the exclusion and red X")
noClassCheck.scripts.OnClick(noClassCheck)
check(not noClassCheck.excluded.shown and not ForeverLFGFiltersSession.groupFilters.excludeMyClass,
    "Clicking the icon again removes the exclusion and red X")
local compactHeight=LFGParentFrame.height
compactOption.toggle()
check(math.abs(LFGParentFrame.height-(535+(compactHeight-535)*0.85))<0.01,
    "Shared Compact menu option shrinks the Groups layout")
compactOption.toggle()

-- NEW in Groups uses the same expiry/click/hover tracker and honors group filters.
local groupMarkerState=addon.NewState()
groupMarkerState.mode="groups"
groupMarkerState.groupFilters.roles.HEALER=true
groupMarkerState.groupFilters.excludeMyClass=true
local groupBrowse,groupBox,groupRow=frame(),frame(),frame()
groupRow.arfNewBadge=false
groupRow.resultID=7001
groupBrowse.searching,groupBrowse.searchFailed=false,false
groupBrowse.ScrollBox=groupBox
groupBox.ForEachFrame=function(_,callback) callback(groupRow) end
groupBrowse.UpdateResultList=function(self) LFGBrowseUtil_SortSearchResults(self.results) end
groupBrowse.CategoryDropdown={GetValue=function() return 2 end}
groupBrowse.ActivityDropdown={selectedValues={777}}
groupBrowse.results={1,7001,7002,7003,7004}
clock=1000
addon.SetupNewMatches(groupBrowse,function() return groupMarkerState end)
check(not groupRow.arfNewBadge.shown, "Initial group list is a baseline without NEW")
local function newGroup(id,name,classes,slots)
    local info={numMembers=#classes,leaderName=name,generalPlaystyle=2}
    groupInfos[id],infos[id]=info,info
    groupPlayers[id]={}
    for i,class in ipairs(classes) do groupPlayers[id][i]=player(class) end
    openSlots[id]=slots or {HEALER_REMAINING=1,DAMAGER_REMAINING=1}
    groupBrowse.results[#groupBrowse.results+1]=id
    groupRow.resultID=id
    groupBrowse:UpdateResultList()
end
newGroup(7101,"New group",{"WARRIOR","MAGE","PRIEST"})
check(groupRow.arfNewBadge.shown and groupRow.arfNewGlow.shown, "A new group matching Needs and class exclusion receives NEW")
local observedAt=clock
-- Known groups changing roster or opening a needed role are never new.
groupPlayers[7002][2].classFilename="MAGE"
openSlots[7002].HEALER_REMAINING=1
groupRow.resultID=7002
groupBrowse:UpdateResultList()
check(not groupRow.arfNewBadge.shown, "An existing group gaining a matching roster and role does not receive NEW")
groupPlayers[7004][3]=player("PALADIN")
openSlots[7004]={HEALER_REMAINING=1}
groupRow.resultID=7004
groupBrowse:UpdateResultList()
check(not groupRow.arfNewBadge.shown, "An incomplete known group becoming fully known does not receive NEW")
groupInfos[7001].leaderName="Replacement leader"
groupRow.resultID=7001
groupBrowse:UpdateResultList()
check(not groupRow.arfNewBadge.shown, "A leadership transfer in an existing group does not create NEW")
local rosterReadsBeforeKnownRefresh=classReads
groupBrowse:UpdateResultList()
check(classReads==rosterReadsBeforeKnownRefresh, "NEW tracking does not rescan member classes for already observed groups")
newGroup(7102,"Same class",{"ROGUE","PRIEST"})
check(not groupRow.arfNewBadge.shown, "New groups containing the excluded class do not receive NEW")
groupMarkerState.groupFilters.excludeMyClass=false
addon.RefreshNewMatches()
groupBrowse:UpdateResultList()
check(not groupRow.arfNewBadge.shown, "Relaxing a class filter does not relabel an already observed group as NEW")
newGroup(7103,"No healer slot",{"WARRIOR","MAGE"},{HEALER_REMAINING=0,DAMAGER_REMAINING=1})
check(not groupRow.arfNewBadge.shown, "New groups without the selected role stay unmarked")
groupMarkerState.groupFilters.roles={}
groupBrowse:UpdateResultList()
check(not groupRow.arfNewBadge.shown, "Removing a Needs filter does not manufacture NEW on known groups")
groupMarkerState.groupFilters.styles[3]=true
newGroup(7104,"Wrong style",{"WARRIOR","MAGE"})
check(not groupRow.arfNewBadge.shown, "New group highlights honor playstyle filtering")
groupMarkerState.groupFilters.styles={}
-- A fresh ID for the same leader does not invent a second group.
newGroup(7105,"New group",{"WARRIOR","PRIEST"})
check(groupRow.arfNewBadge.shown, "A replacement result ID retains the original group highlight while it is unexpired")
groupRow.resultID=7101
clock=observedAt+14.9
addon.RefreshNewMatches()
check(groupRow.arfNewBadge.shown, "Group NEW remains visible before its 15-second expiry")
clock=observedAt+15
addon.RefreshNewMatches()
check(not groupRow.arfNewBadge.shown, "Group NEW expires at 15 seconds without being extended by roster updates")
groupRow.resultID=7105
addon.RefreshNewMatches()
check(not groupRow.arfNewBadge.shown, "A replacement group ID shares the original expiry instead of restarting NEW")
clock=1016
newGroup(7106,"Hover group",{"WARRIOR","PRIEST"})
local pendingBefore=#timers
groupRow.scripts.OnEnter(groupRow)
check(#timers==pendingBefore+1 and timers[#timers].delay==1, "Hovering a NEW group schedules one second of acknowledgement")
timers[#timers].callback()
check(not groupRow.arfNewBadge.shown, "One second of hover acknowledges a NEW group")
newGroup(7107,"Click group",{"WARRIOR","PRIEST"})
LFGBrowseSearchEntry_OnClick(groupRow)
check(not groupRow.arfNewBadge.shown, "Native group click acknowledges NEW")
newGroup(7108,"Shared setting group",{"WARRIOR","PRIEST"})
groupMarkerState.newMatches=false
addon.RefreshNewMatches()
check(not groupRow.arfNewBadge.shown, "Shared New matches off hides group badges immediately")
groupMarkerState.newMatches=true
addon.RefreshNewMatches()
check(groupRow.arfNewBadge.shown, "Shared New matches on restores unexpired group badges")
groupMarkerState.mode="players"
addon.RefreshNewMatches()
check(not groupRow.arfNewBadge.shown, "Switching to Players hides group decorations")
-- A solo entry already seen in the mixed baseline is not new after a mode switch.
groupRow.resultID=1
groupBrowse:UpdateResultList()
check(not groupRow.arfNewBadge.shown, "Switching modes does not mark baseline players as new")
groupMarkerState.mode="groups"
groupRow.resultID=7108
addon.RefreshNewMatches()
check(groupRow.arfNewBadge.shown, "Returning to Groups retains the existing highlight without restarting its lifetime")
local selfInfo={numMembers=2,leaderName="Own group",hasSelf=true}
infos[7109],groupInfos[7109]=selfInfo,selfInfo
groupPlayers[7109]={player("WARRIOR"),player("PRIEST")}
openSlots[7109]={HEALER_REMAINING=1}
groupBrowse.results[#groupBrowse.results+1]=7109
groupRow.resultID=7109
groupBrowse:UpdateResultList()
check(not groupRow.arfNewBadge.shown, "The player's own group is never marked NEW")

-- Empty results explain only active filters, in the existing result area.
local emptyGroupInfo={numMembers=2,generalPlaystyle=3,leaderName="Empty hint group"}
infos[8201],groupInfos[8201]=emptyGroupInfo,emptyGroupInfo
groupPlayers[8201]={player("ROGUE"),player("MAGE")}
openSlots[8201]={TANK_REMAINING=0,HEALER_REMAINING=0,DAMAGER_REMAINING=1}
LFGBrowseFrame.results={8201}
LFGBrowseFrame.totalResults=1
Switch("groups")
SlashCmdList.FOREVERLFGFILTERS("reset")
check(not emptyHelp.shown and not LFGBrowseFrame.NoResultsFound.shown, "Matching results show neither empty guidance nor the native empty label")
local beforeEmptyHeight=LFGParentFrame.height
box:SetScrollPercentage(0)
click("roles","HEALER")
check(emptyHelp.shown and emptyHelp.title.text=="No groups match your filters." and not LFGBrowseFrame.NoResultsFound.shown,
    "Zero matching groups with existing listings shows a dedicated help block")
check(emptyHelp.hint.text=="Try changing Needs.", "Role-only group hint mentions only Needs")
check(LFGParentFrame.height==beforeEmptyHeight and box.percentage==0,
    "Empty help leaves the card height and top scroll position unchanged")
noClassCheck.scripts.OnClick(noClassCheck)
check(emptyHelp.hint.text=="Try changing Needs or turning off Exclude ROGUE.",
    "Group hint includes the actual excluded local class")
styleButton.scripts.OnClick(styleButton)
check(emptyHelp.hint.text=="Try changing Needs, turning off Exclude ROGUE or changing Styles.",
    "Combined group hint includes the active playstyle filter")
local beforeEmptyToggle=box.assignments
noClassCheck.scripts.OnClick(noClassCheck)
check(emptyHelp.hint.text=="Try changing Needs or changing Styles." and box.assignments==beforeEmptyToggle,
    "Changing active filters updates guidance even when the empty provider does not change")
ForeverLFGFiltersSession.classes.PRIEST=true
ForeverLFGFiltersSession.roles.DAMAGER=true
emptyHelp.reset.scripts.OnClick(emptyHelp.reset)
check(not emptyHelp.shown and #box.provider.nodes[1].nodes==1 and not addon.IsActive(ForeverLFGFiltersSession),
    "Empty-state Reset filters immediately restores group results")
check(ForeverLFGFiltersSession.classes.PRIEST and ForeverLFGFiltersSession.roles.DAMAGER,
    "Empty-state Reset in Groups preserves the other mode's choices")
check(emptyHelp.reset.text=="Reset filters" and rawget(emptyHelp,"parent")==box.parent,
    "Help and reset button live in the result viewport rather than the filter card")
-- A known group that becomes matching removes the help through the normal update event.
click("roles","HEALER")
openSlots[8201].HEALER_REMAINING=1
events.scripts.OnEvent(events,"LFG_LIST_SEARCH_RESULT_UPDATED",8201)
flushTimers()
check(not emptyHelp.shown and #box.provider.nodes[1].nodes==1,
    "A native listing update removes guidance when a matching group becomes available")
openSlots[8201].HEALER_REMAINING=0
events.scripts.OnEvent(events,"LFG_LIST_SEARCH_RESULT_UPDATED",8201)
flushTimers()
check(emptyHelp.shown, "A listing update restores guidance when the last matching group disappears")
LFGBrowseFrame.searching=true
LFGBrowseFrame:UpdateResults()
check(not emptyHelp.shown and statusLabel.text=="Searching...", "Filter guidance hides while Blizzard is searching")
LFGBrowseFrame.searching=false
LFGBrowseFrame:UpdateResults()
check(emptyHelp.shown, "Successful results restore relevant filter guidance")
LFGBrowseFrame.searchFailed=true
LFGBrowseFrame:UpdateResults()
check(not emptyHelp.shown and statusLabel.text=="Search failed", "A failed search hides filter guidance and keeps failure semantics")
LFGBrowseFrame.searchFailed=false
LFG_LIST_NO_RESULTS_FOUND="Blizzard no results"
LFGBrowseFrame.results={}
LFGBrowseFrame.totalResults=0
LFGBrowseFrame:UpdateResults()
check(not emptyHelp.shown and LFGBrowseFrame.NoResultsFound.shown and LFGBrowseFrame.NoResultsFound.text==LFG_LIST_NO_RESULTS_FOUND,
    "True zero results retain Blizzard's no-results message without a misleading reset hint")
LFGBrowseFrame.results={1}
LFGBrowseFrame.totalResults=1
LFGBrowseFrame:UpdateResults()
check(not emptyHelp.shown and LFGBrowseFrame.NoResultsFound.shown,
    "Zero listings of the selected type do not blame active filters")
LFGBrowseFrame.results={8201}
LFGBrowseFrame:UpdateResults()
check(emptyHelp.shown, "Returning to filtered group results restores guidance")
LFGBrowseFrame:Hide()
check(not emptyHelp.shown, "Closing Browse hides filter guidance")
LFGBrowseFrame:Show()
LFGBrowseFrame.scripts.OnShow(LFGBrowseFrame)
check(emptyHelp.shown, "Reopening Browse recomputes guidance from the current filters")
-- The same help also explains individual-player class and role filters.
Switch("players")
SlashCmdList.FOREVERLFGFILTERS("reset")
infos[8202]={numMembers=1,generalPlaystyle=3}
players[8202]=player("ROGUE",true,false,false)
LFGBrowseFrame.results={8202}
LFGBrowseFrame.totalResults=1
LFGBrowseFrame:UpdateResults()
click("roles","HEALER")
check(emptyHelp.shown and emptyHelp.title.text=="No players match your filters." and emptyHelp.hint.text=="Try changing Role.",
    "Players gets its own title and role wording")
click("classes","PRIEST")
check(emptyHelp.hint.text=="Try changing Class or changing Role.", "Player hint reflects combined class and role selections")
styleButton.scripts.OnClick(styleButton)
check(emptyHelp.hint.text=="Try changing Class, changing Role or changing Styles.", "Player hint includes active playstyle filtering")
ForeverLFGFiltersSession.groupFilters.roles.DAMAGER=true
emptyHelp.reset.scripts.OnClick(emptyHelp.reset)
check(not emptyHelp.shown and #box.provider.nodes[1].nodes==1,
    "Empty-state Reset filters immediately restores individual-player results")
check(ForeverLFGFiltersSession.groupFilters.roles.DAMAGER,
    "Empty-state Reset in Players preserves the other mode's group filters")

-- Stable ordering never edits source entries, category boundaries or self anchors.
local function entry(id,index,members,selfListing)
    return {resultID=id,index=index,info={numMembers=members or 1,hasSelf=selfListing}}
end
local partitionSource={entry(1,1,1,true),entry(2,2),entry(3,3),entry(4,4),entry(5,5,3),entry(6,6,3),entry(7,7,3,true),entry(8,8,3),entry(9,9,3)}
local function entryIDs(entries)
    local ids={}
    for _,v in ipairs(entries) do ids[#ids+1]=v.resultID end
    return table.concat(ids,",")
end
local partitioned=addon.PrioritizeNewEntries(partitionSource,{[1]=true,[3]=true,[4]=true,[6]=true,[7]=true,[9]=true})
check(entryIDs(partitioned)=="1,3,4,2,6,5,7,9,8", "Stable promotion stays within native categories and preserves self-listing anchors")
check(entryIDs(partitionSource)=="1,2,3,4,5,6,7,8,9" and partitioned[2]==partitionSource[3] and partitioned[2].index==3,
    "Promotion retains original entry objects, source indexes and IDs without mutating Blizzard's order")
check(entryIDs(addon.PrioritizeNewEntries(partitionSource,{}))==entryIDs(partitionSource), "No priority snapshot keeps natural order")

-- Exercise the full native refresh path: observe before UpdateResults, then build once.
Switch("players")
SlashCmdList.FOREVERLFGFILTERS("reset")
local sortRow=frame()
sortRow.arfNewBadge=false
sortRow.resultID=9001
box.ForEachFrame=function(_,callback) callback(sortRow) end
for id=9000,9005 do
    infos[id]={numMembers=1,leaderName="SortPlayer"..id,hasSelf=id==9000 or nil}
    players[id]=player("PRIEST",false,true,false)
end
LFGBrowseFrame.results={9000,9001,9002}
LFGBrowseFrame.totalResults=3
LFGBrowseFrame:UpdateResultList()
clock=2000
addon.SetupNewMatches(LFGBrowseFrame,function() return ForeverLFGFiltersSession end)
local function visibleIDs()
    local ids={}
    local function collect(node)
        if node.data and node.data.resultID then ids[#ids+1]=node.data.resultID end
        for _,child in ipairs(node.nodes) do collect(child) end
    end
    collect(box.provider)
    return table.concat(ids,",")
end
local function providerEntry(id)
    local function find(node)
        if node.data and node.data.resultID==id then return node.data end
        for _,child in ipairs(node.nodes) do local found=find(child); if found then return found end end
    end
    return find(box.provider)
end
check(visibleIDs()=="9000,9001,9002", "First refresh preserves the natural baseline order")
box:SetScrollPercentage(100/box:GetDerivedScrollRange(),true)
local beforeSortAssignments=box.assignments
LFGBrowseFrame.results={9000,9001,9003,9002,9004}
LFGBrowseFrame.totalResults=5
sortRow.resultID=9003
LFGBrowseFrame:UpdateResultList()
check(visibleIDs()=="9000,9003,9004,9001,9002" and sortRow.arfNewBadge.shown,
    "New Players are promoted in the same refresh while the player's own listing stays first")
check(box.assignments==beforeSortAssignments+2, "Refresh builds the addon provider once after Blizzard's native provider")
check(providerEntry(9003).index==3 and providerEntry(9004).index==5,
    "Reordered rows retain their native result IDs and source indexes for actions")
check(table.concat(LFGBrowseFrame.results,",")=="9000,9001,9003,9002,9004", "The native results array is never reordered by the addon")
check(math.abs(box:GetDerivedScrollOffset()-100)<0.001, "Refresh retains the pre-refresh pixel offset even when the native provider changes length")
local promotedProvider=box.provider
local assignmentsBeforeAck=box.assignments
LFGBrowseSearchEntry_OnClick(sortRow)
check(not sortRow.arfNewBadge.shown and box.provider==promotedProvider and box.assignments==assignmentsBeforeAck,
    "Click clears NEW without changing provider, selection order or row position")
sortRow.resultID=9004
addon.RefreshNewMatches()
check(sortRow.arfNewBadge.shown, "Other promoted entries keep their independent NEW state")
clock=2015
flushTimers()
addon.RefreshNewMatches()
check(not sortRow.arfNewBadge.shown and box.assignments==assignmentsBeforeAck and visibleIDs()=="9000,9003,9004,9001,9002",
    "Badge expiry does not move promoted rows or rebuild the list")
LFGBrowseFrame:UpdateResults()
check(visibleIDs()=="9000,9003,9004,9001,9002", "Native row updates retain the frozen priority until a list refresh")
clock=2016
box:SetScrollPercentage(0)
LFGBrowseFrame:UpdateResultList()
check(visibleIDs()=="9000,9001,9003,9002,9004" and box.percentage==0,
    "The next refresh restores natural order for expired/acknowledged matches without scrolling down")
LFGBrowseFrame.results={9000,9001,9003,9002,9004,9005}
LFGBrowseFrame.totalResults=6
sortRow.resultID=9005
LFGBrowseFrame:UpdateResultList()
check(visibleIDs()=="9000,9005,9001,9003,9002,9004", "A later refresh promotes only the newly observed match")
newOption.toggle()
check(visibleIDs()=="9000,9001,9003,9002,9004,9005" and not sortRow.arfNewBadge.shown,
    "Disabling the existing New matches setting restores Blizzard order and hides badges")
newOption.toggle()
check(visibleIDs()=="9000,9005,9001,9003,9002,9004", "Re-enabling NEW uses the current frozen priority snapshot")
-- Clearing a hover acknowledgement keeps that same order.
sortRow.scripts.OnEnter(sortRow)
check(timers[#timers].delay==1, "A promoted row retains its native hover acknowledgement")
timers[#timers].callback()
check(not sortRow.arfNewBadge.shown and visibleIDs()=="9000,9005,9001,9003,9002,9004",
    "Hover dismissal does not drop the row back into the list")

-- Groups use the same path and still honor needed-role and class filters.
Switch("groups")
SlashCmdList.FOREVERLFGFILTERS("reset")
for id=9100,9103 do
    local info={numMembers=2,leaderName="SortGroup"..id,hasSelf=id==9100 or nil,generalPlaystyle=2}
    infos[id],groupInfos[id]=info,info
    groupPlayers[id]={player("WARRIOR"),player("PRIEST")}
    openSlots[id]={HEALER_REMAINING=1,DAMAGER_REMAINING=1}
end
LFGBrowseFrame.results={9100,9101}
LFGBrowseFrame.totalResults=2
sortRow.resultID=9101
LFGBrowseFrame:UpdateResultList()
check(visibleIDs()=="9100,9101", "First observed groups keep their native baseline order")
clock=2032
LFGBrowseFrame.results={9100,9101,9102,9103}
LFGBrowseFrame.totalResults=4
sortRow.resultID=9102
LFGBrowseFrame:UpdateResultList()
check(visibleIDs()=="9100,9102,9103,9101" and sortRow.arfNewBadge.shown, "New Groups are promoted in the same refresh and self listings stay anchored")
openSlots[9102].HEALER_REMAINING=0
click("roles","HEALER")
check(visibleIDs()=="9100,9103,9101", "Changing Needs filters the promoted snapshot without relabeling older groups as new")
local beforeStableUpdate=box.assignments
events.scripts.OnEvent(events,"LFG_LIST_SEARCH_RESULT_UPDATED",9101)
flushTimers()
check(box.assignments==beforeStableUpdate, "An unchanged group update does not rebuild or reorder the priority list")
LFGBrowseFrame.ActivityDropdown.selectedValues={999}
LFGBrowseFrame:UpdateResultList()
check(visibleIDs()=="9100,9101,9103" and not sortRow.arfNewBadge.shown, "Changing dungeon/search context clears priority and starts a fresh baseline")

-- Summary hover exposes full filter choices without touching list state.
local summarySurface,filtersTooltip
for _,f in ipairs(frames) do
    if rawget(f,"isFilterSummaryHit") then summarySurface=f end
end
local function readSummary()
    if filtersTooltip then filtersTooltip.notes={} end
    summarySurface.scripts.OnEnter(summarySurface)
    if not filtersTooltip then
        for _,f in ipairs(frames) do
            if rawget(f,"frameName")=="AzerothRoleFinderFiltersTooltip" then filtersTooltip=f end
        end
    end
    return table.concat(filtersTooltip.notes or {},"\n")
end
Switch("players")
SlashCmdList.FOREVERLFGFILTERS("reset")
click("classes","PRIEST")
click("classes","SHAMAN")
local excludedWarrior=click("classes","WARRIOR")
excludedWarrior.scripts.OnClick(excludedWarrior,"RightButton")
click("roles","HEALER")
disclosure.scripts.OnClick(disclosure)
styleButton.scripts.OnClick(styleButton)
local competitiveStyle
for _,f in ipairs(frames) do if rawget(f,"styleID")==3 then competitiveStyle=f end end
competitiveStyle.scripts.OnClick(competitiveStyle)
disclosure.scripts.OnClick(disclosure)
local summaryProvider,summaryHeight,summaryReads,summaryTimers=box.provider,LFGParentFrame.height,infoReads,#timers
local summaryBody=readSummary()
check(filtersTooltip.shown and filtersTooltip.text=="Active filters" and summaryBody:find("Classes: PRIEST, SHAMAN",1,true)
    and summaryBody:find("Roles: Healer",1,true) and summaryBody:find("Excluded classes: WARRIOR",1,true),
    "Summary hover explains selected classes, roles and class exclusions")
check(not styleButton.shown and summaryBody:find("Styles: Relaxed, Competitive",1,true),
    "Summary tooltip lists all selected playstyles even when Styles is collapsed")
check(box.provider==summaryProvider and LFGParentFrame.height==summaryHeight and infoReads==summaryReads and #timers==summaryTimers,
    "Summary hover adds no scans, timers, provider builds or card height")
check(summarySurface.mouseClicks==false, "Summary hover does not intercept clicks")
GameTooltip:Show()
summarySurface.scripts.OnLeave(summarySurface)
check(not filtersTooltip.shown and GameTooltip.shown, "Leaving summary hides only its own tooltip")
readSummary()
Switch("groups")
check(not filtersTooltip.shown, "Switching modes closes stale summary details")
SlashCmdList.FOREVERLFGFILTERS("reset")
click("roles","TANK")
click("roles","HEALER")
noClassCheck.scripts.OnClick(noClassCheck)
styleButton.scripts.OnClick(styleButton)
summaryBody=readSummary()
check(summaryBody:find("Needs: Tank, Healer",1,true) and summaryBody:find("Excluded class: ROGUE",1,true)
    and summaryBody:find("Styles: Relaxed",1,true), "Groups summary explains needed roles, the local class exclusion and group playstyle")
check(not summaryBody:find("PRIEST",1,true) and not summaryBody:find("SHAMAN",1,true) and not summaryBody:find("Competitive",1,true),
    "Groups summary never leaks the separate player selections")
noClassCheck.scripts.OnClick(noClassCheck)
summaryBody=readSummary()
check(not summaryBody:find("Excluded class:",1,true), "Disabled class exclusion is absent from the Groups summary")
SlashCmdList.FOREVERLFGFILTERS("reset")
check(not filtersTooltip.shown, "Reset closes stale summary details")
summaryBody=readSummary()
check(summaryBody:find("Needs: Any role",1,true) and summaryBody:find("Styles: All styles",1,true)
    and summaryBody:find("No filters selected.",1,true), "An unfiltered mode explains that all options are included")
summarySurface.scripts.OnHide(summarySurface)
check(not filtersTooltip.shown, "Hiding the summary also closes its tooltip")
Switch("players")
for _,class in ipairs(addon.classOrder) do
    if not ForeverLFGFiltersSession.classes[class] and not ForeverLFGFiltersSession.excluded[class] then click("classes",class) end
end
summaryBody=readSummary()
check(summaryBody:find("Classes: PALADIN, HUNTER, ROGUE, PRIEST, SHAMAN, MAGE, WARLOCK, DRUID",1,true),
    "Long class selections remain complete in the tooltip even when the summary text cannot fit")

assert(loadfile("tests/quick_whisper.lua"))()(check,addon,{
    frame=frame, frames=frames, infos=infos, players=players, groupInfos=groupInfos,
    groupPlayers=groupPlayers, openSlots=openSlots, Switch=Switch, click=click, box=box,
    settingsControl=settingsControl, setClock=function(value) clock=value end, flushTimers=flushTimers,
})
assert(loadfile("tests/player_whisper.lua"))()(check,addon,{
    frame=frame, infos=infos, players=players, Switch=Switch, box=box,
    setClock=function(value)clock=value end,
})
assert(loadfile("tests/onboarding.lua"))()(check, addon, {
    frames=frames, Switch=Switch, click=click, box=box, settingsControl=settingsControl,
})
local legacyState=addon.RestoreState({activityIDs={[797]=true}},true)
check(not addon.HasSelections(legacyState) and addon.Matches({classFilename="WARRIOR",lfgRoles={tank=true}},legacyState,{activityIDs={999}}),
    "Retired local favorite selections cannot silently hide listings after an upgrade")
check(not addon.favoriteActivities and not addon.SetupFavoriteActivities,
    "The release does not install experimental favorite controls or native selection callbacks")
assert(loadfile("tests/diagnostics.lua"))()(check, addon, {events=events})
assert(loadfile("tests/search_block.lua"))()(check, addon, {
    events=events, frames=frames, box=box, flushTimers=flushTimers, nativeSource=arg[2],
})
assert(loadfile("tests/local_menu.lua"))()(check,addon)
print(string.format("PASS: %d checks (filter, session, Blizzard integration harness)", checks))
