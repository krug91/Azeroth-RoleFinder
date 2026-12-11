return function(check, addon, env)
    local browse, events = LFGBrowseFrame, env.events
    local savedPrint, savedSecure, savedStack = print, issecurevariable, debugstack
    local savedSearch, savedDoSearch = C_LFGList.Search, LFGBrowse_DoSearch
    local lines, probeReads = {}, 0
    print=function(text) lines[#lines+1]=tostring(text) end
    issecurevariable=function(object, key)
        probeReads=probeReads+1
        if object == browse.CategoryDropdown and key == "selectedCategoryID" then return false, "TestTaintSource" end
        if object == browse.CategoryDropdown and key == "menuGenerator" then return false, "TestMenuSource" end
        return true
    end
    debugstack=function() return "Blizzard_LFGVanilla_Browse.lua:345: Search\nBlizzard_LFGVanilla_Listing.lua:110: OnEvent" end
    browse.CategoryDropdown:SetupDropdown()
    browse.shown, browse.visible = true, true
    browse.CategoryDropdown:SetValue(2)
    browse.ActivityDropdown.selectedValues={801}
    browse.searching, browse.searchFailed=false,false
    local calls=0
    C_LFGList.Search=function()
        calls=calls+1
        events.scripts.OnEvent(events, "ADDON_ACTION_BLOCKED", "AzerothRoleFinder", "Search()")
    end
    -- In the native-source run, reproduce the bug with Blizzard's exact function:
    -- the blocked API returns, then its caller still starts the spinner.
    if env.nativeSource then
        local file=assert(io.open(env.nativeSource)); local source=file:read("*a"); file:close()
        local body=assert(source:match("(function LFGBrowse_DoSearch%(%)%s.-)\n%-%-+\n%-%-%-%-%-%-%-%-%-%-Search Entry"))
        assert(loadstring(body))()
        LFGBrowse_DoSearch()
    else
        C_LFGList.Search()
        browse.searching=true
        browse.searchFailed=false
        browse:UpdateResults()
    end
    local failure=addon.GetSearchFailure()
    check(failure and failure.security:find("Category selection=TestTaintSource",1,true), "Blocked Search captures the taint owner at failure time")
    check(failure.trace:find("Blizzard_LFGVanilla_Listing.lua",1,true), "Blocked Search keeps the native caller stack, including hidden listing events")
    check(AzerothRoleFinderDiagnostics.lastSearch.trace==failure.trace
        and AzerothRoleFinderDiagnostics.lastSearch.security==failure.security,
        "The last Search failure is written to a bounded persistent diagnostic record")
    check(AzerothRoleFinderDiagnostics.lastSearch.menuRebuilds:find("Category menu rebuilt with taint owner=TestMenuSource",1,true),
        "A failed search saves the tainted native menu rebuild's owner and caller stack")
    check(browse.searching and calls==1, "Native caller enters searching even though Search was refused")
    env.flushTimers()
    local help
    for _,f in ipairs(env.frames) do if rawget(f,"isFilterEmptyState") then help=f end end
    check(help.shown and help.title.text=="The game blocked this search." and not help.reset.shown,
        "Blocked Search shows an explicit failure instead of offering an unrelated Reset filters action")
    check(not browse.SearchingSpinner.shown and browse.searching and not browse.searchFailed,
        "Failure notice hides the spinner without writing native search flags")
    check(calls==1, "The failure handler never retries or starts a background search")
    local reads=probeReads
    browse:UpdateResults(); env.flushTimers()
    check(not browse.SearchingSpinner.shown and probeReads==reads, "Further renders retain the failure notice without polling security probes")
    SlashCmdList.FOREVERLFGFILTERS("trace")
    local report=table.concat(lines,"\n")
    check(report:find("TestTaintSource",1,true) and report:find("Blizzard_LFGVanilla_Listing.lua",1,true),
        "The trace command exposes both taint ownership and the actual Search call chain")
    -- A real completion wins over an already-queued failed-search paint.
    C_LFGList.Search()
    browse.searching=false
    browse.searchFailed=false
    events.scripts.OnEvent(events,"LFG_LIST_SEARCH_RESULTS_RECEIVED")
    browse:UpdateResults(); env.flushTimers()
    check(not addon.GetSearchFailure() and help.reset.shown, "A real result response clears the blocked notice and restores normal controls")
    check(help.title.text~="The game blocked this search." or not help.shown,
        "Queued stale failure painting cannot overwrite a successful response")
    -- Hidden failures must be explained on next open, without touching hidden UI.
    browse.shown=false
    C_LFGList.Search(); browse.searching=true
    env.flushTimers()
    browse.shown=true
    browse:UpdateResults()
    check(help.shown and not browse.SearchingSpinner.shown, "A hidden blocked search displays the failure notice when LFG next opens")
    events.scripts.OnEvent(events,"LFG_LIST_SEARCH_FAILED")
    browse.searching=false; browse.searchFailed=true
    env.flushTimers()
    check(not addon.GetSearchFailure() and not help.shown, "Native failure events restore Blizzard's ordinary failed-search UI")
    check(AzerothRoleFinderDiagnostics.lastSearch.trace:find("Blizzard_LFGVanilla_Listing.lua",1,true),
        "Successful recovery does not erase the saved diagnostic evidence")
    for index=1,20 do events.scripts.OnEvent(events,"ADDON_ACTION_BLOCKED","OtherAddon","Other"..index) end
    lines={}
    SlashCmdList.FOREVERLFGFILTERS("trace")
    check(table.concat(lines,"\n"):find("Most recent saved Search failure",1,true),
        "Trace can display persisted evidence even after the bounded in-memory history is replaced")
    browse.searchFailed=false
    C_LFGList.Search, LFGBrowse_DoSearch=savedSearch,savedDoSearch
    print, issecurevariable, debugstack=savedPrint,savedSecure,savedStack
end
