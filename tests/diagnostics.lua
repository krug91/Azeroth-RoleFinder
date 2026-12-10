return function(check, addon, env)
    local events=env.events
    check(events.registered.ADDON_ACTION_BLOCKED and events.registered.ADDON_ACTION_FORBIDDEN,
        "Diagnostics listens for native blocked and forbidden action events")
    local original=print
    local lines={}
    print=function(text) lines[#lines+1]=tostring(text) end
    events.scripts.OnEvent(events,"ADDON_ACTION_BLOCKED","AzerothRoleFinder","C_LFGList.Search")
    events.scripts.OnEvent(events,"ADDON_ACTION_BLOCKED","AzerothRoleFinder","C_LFGList.Search")
    local snapshot=addon.GetActionDiagnostics()
    check(#snapshot==1 and snapshot[1].count==2 and snapshot[1].func=="C_LFGList.Search", "Repeated blocked events are grouped instead of growing the log")
    check(#lines==1, "Repeated interface errors do not spam addon chat messages")
    snapshot[1].count=500
    check(addon.GetActionDiagnostics()[1].count==2, "Diagnostic snapshots cannot change the internal log")
    events.scripts.OnEvent(events,"ADDON_ACTION_FORBIDDEN","AtlasLootClassic","TestFunction")
    check(#lines==1 and #addon.GetActionDiagnostics()==2, "Other addon attribution is recorded without printing a new error notification")
    SlashCmdList.FOREVERLFGFILTERS("status")
    local report=table.concat(lines,"\n")
    check(report:find("ADDON_ACTION_BLOCKED",1,true) and report:find("C_LFGList.Search",1,true)
        and report:find("count=2",1,true), "Status names the exact blocked function and repeated count")
    check(report:find("ADDON_ACTION_FORBIDDEN",1,true) and report:find("AtlasLootClassic",1,true), "Status retains native attribution for another addon")
    check(report:find("Filter time (ms)",1,true) and report:find("layoutBusy=",1,true), "Status includes filter timing and layout state without periodic polling")
    for i=1,20 do events.scripts.OnEvent(events,"ADDON_ACTION_BLOCKED","OtherAddon","Function"..i) end
    snapshot=addon.GetActionDiagnostics()
    check(#snapshot==10 and snapshot[1].func=="Function11" and snapshot[10].func=="Function20", "Blocked-action history is bounded to the ten most recent distinct actions")
    events.scripts.OnEvent(events,"ADDON_ACTION_BLOCKED",nil,nil)
    check(addon.GetActionDiagnostics()[10].addon=="unknown", "Malformed event fields cannot trigger another Lua error")
    print=original
end
