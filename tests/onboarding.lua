return function(check, addon, env)
    local function press(button) button.scripts.OnClick(button) end
    local collapse, resume, pause, replay, indicator
    for _, f in ipairs(env.frames) do
        if rawget(f, "isFilterStatus") then indicator = f end
        if rawget(f, "isCollapseButton") then collapse = f end
        if rawget(f, "isResumeButton") then resume = f end
    end
    for _, option in ipairs(env.settingsControl.menu.entries) do
        if option.text == "Pause filters" then pause = option end
        if option.text == "Start tour" then replay = option end
    end
    check(collapse and resume and pause and replay, "Collapse, Resume, Pause and replay controls exist")
    env.Switch("players")
    SlashCmdList.FOREVERLFGFILTERS("reset")
    env.click("classes", "SHAMAN")
    env.click("roles", "HEALER")
    local state = ForeverLFGFiltersSession
    local provider = env.box.provider
    press(collapse)
    check(state.collapsed and state.classes.SHAMAN and state.roles.HEALER and env.box.provider == provider,
        "Collapsing keeps selections and filtered provider")
    check(LFGParentFrame.height == 621 and collapse.text == "+", "Collapsed card reclaims result space")
    check(indicator.shown and addon.HasSelections(state), "Collapsed card shows funnel when filters are selected")
    indicator.scripts.OnEnter(indicator)
    local tooltip
    for _, f in ipairs(env.frames) do if rawget(f,"frameName")=="AzerothRoleFinderFiltersTooltip" then tooltip=f end end
    check(tooltip and tooltip.text=="Filters active", "Funnel hover identifies active filters")
    local body=table.concat(tooltip.notes or {}, " ")
    check(body:find("SHAMAN",1,true) and body:find("Healer",1,true), "Funnel tooltip explains retained class and role selections")
    indicator.scripts.OnLeave(indicator)
    check(not tooltip.shown and env.box.provider==provider, "Funnel hover closes cleanly without filtering again")
    pause.toggle()
    indicator.scripts.OnEnter(indicator)
    check(indicator.shown and tooltip.text=="Filters paused", "Paused selected filters keep an explicit paused funnel tooltip")
    check(addon.IsPaused(state) and not addon.IsActive(state) and resume.shown,
        "Pause bypasses active filters and shows Resume")
    check(addon.Matches({classFilename="WARRIOR", lfgRoles={tank=true}}, state), "Paused Players includes nonmatching classes and roles")
    env.Switch("groups")
    check(not addon.IsPaused(state), "Players pause is independent of Groups")
    SlashCmdList.FOREVERLFGFILTERS("reset")
    check(not indicator.shown, "Collapsed Groups does not inherit the Players indicator")
    state.groupFilters.roles.HEALER = true
    state.groupFilters.excludeMyClass = true
    pause.toggle()
    check(addon.MatchesGroup({numMembers=3}, state, {}, false, false), "Paused Groups bypasses needs and class exclusion")
    check(not addon.MatchesGroup({numMembers=1}, state), "Paused Groups never includes solo players")
    check(addon.GroupClassMatches({numMembers=3},state,1,function() error("unexpected roster scan") end,"ROGUE"),
        "Paused class exclusion performs no roster reads")
    local restored = addon.RestoreState(state, true)
    check(restored.collapsed and restored.paused and restored.groupFilters.paused, "Reload restores collapse and independent pauses")
    local fresh = addon.RestoreState(state, false)
    check(not fresh.collapsed and not fresh.paused and not fresh.groupFilters.paused, "Fresh login resets session display and pauses")
    press(resume)
    check(not state.groupFilters.paused and state.paused and state.groupFilters.roles.HEALER and state.groupFilters.excludeMyClass,
        "Resume retains all selections and the other mode's pause")
    env.Switch("players")
    SlashCmdList.FOREVERLFGFILTERS("reset")
    state = ForeverLFGFiltersSession
    check(state.collapsed and not state.paused, "Reset clears current pause while keeping collapsed display")
    check(not indicator.shown, "Reset hides the funnel when no selections remain")
    press(collapse)
    check(not indicator.shown, "Expanded card hides the collapsed filter indicator")
    check(not state.collapsed and LFGParentFrame.height==733, "Expand restores normal Players geometry")

    local tour = addon.onboarding
    tour:Stop()
    AzerothRoleFinderOnboarding = nil
    tour:MaybeWelcome()
    check(tour.welcome and not tour.active and tour.frame.shown, "Unseen first-use welcome appears")
    press(tour.skip)
    check(AzerothRoleFinderOnboarding.seen and not tour.frame.shown, "Skip persists account-wide dismissal")
    tour:MaybeWelcome()
    check(not tour.welcome, "Seen welcome does not return on subsequent opens")
    press(collapse)
    local chosenState = ForeverLFGFiltersSession
    local savedHeight = LFGParentFrame.height
    replay.callback()
    check(tour.active and tour.step==1 and chosenState.collapsed and LFGParentFrame.height==733,
        "Replay temporarily expands without changing saved collapse")
    local assignments = env.box.assignments
    press(tour.nextButton)
    check(tour.step==2 and tour.highlight.shown, "Tour advances and highlights actual controls")
    check(env.box.assignments==assignments, "Tour navigation does not rebuild the results provider")
    env.Switch("groups")
    check(tour.active and tour.step==2, "Current-mode tour stays synchronized after a mode change")
    press(tour.back)
    check(tour.step==1, "Tour Back returns to the previous step")
    local whisper = addon.quickWhisper
    local normal = whisper:OpenEditor()
    normal.edit:SetText("Unfinished personal draft")
    normal.UpdatePreview()
    local settingsBefore = whisper.settings
    local playersBefore, groupsBefore = settingsBefore.players, settingsBefore.groups
    press(tour.nextButton); press(tour.nextButton); press(tour.nextButton)
    check(tour.step==4 and tour.nextButton.text=="Open preview"
        and (not whisper.tourEditor or not whisper.tourEditor.shown),
        "Tour explains the editor entry point before opening its preview")
    check(tour.highlight.lastPoint[2]==env.settingsControl,
        "The entry-point step highlights the actual addon gear")
    press(tour.nextButton)
    local demo = whisper.tourEditor
    check(tour.step==5 and tour.nextButton.text=="Next" and demo.shown and demo.mode=="players",
        "Tour opens the real Players editor without requiring results")
    check(demo ~= normal and normal.shown and normal.edit:GetText()=="Unfinished personal draft",
        "Tour uses an isolated editor and preserves the user's open unsaved draft")
    check(not demo.save.enabled and demo.arfTour and demo.plainTextNote.shown and not demo.tokens[1].shown,
        "Player demo uses plain text with saving disabled")
    demo.edit:SetText("Temporary player example"); demo.UpdatePreview()
    demo.save.scripts.OnClick(demo.save)
    check(whisper.settings==settingsBefore and whisper.settings.players==playersBefore and demo.shown,
        "Even a direct demo Save invocation cannot persist settings")
    press(tour.nextButton)
    check(tour.step==6 and demo.mode=="groups" and demo.tokens[1].shown and demo.tokens[2].shown,
        "Next shows Groups with the existing activity and role tokens")
    check(demo.context.activity=="Scholomance" and demo.context.role=="DPS" and demo.context.example,
        "Tour uses example context instead of real selected player details")
    check(demo.drafts.players.text=="Temporary player example", "Switching demonstration tabs retains the temporary draft")
    press(tour.back)
    check(demo.mode=="players" and demo.edit:GetText()=="Temporary player example", "Back restores the previous demonstration tab")
    press(tour.nextButton); press(tour.nextButton)
    check(tour.step==7 and tour.nextButton.text=="Next" and not demo.save.enabled,
        "Final step explains the shared Save without enabling it")
    press(tour.nextButton)
    check(tour.active and tour.step==8 and tour.nextButton.text=="Done" and not demo.shown,
        "Favorites step highlights header shortcuts after closing the editor demo")
    check(not next(AzerothRoleFinderFavorites.activities), "Tour does not save example favorites or change native activity selection")
    press(tour.back)
    check(tour.active and tour.step==7 and demo.shown, "Back from favorites reopens the editor demonstration")
    press(tour.nextButton); press(tour.nextButton)
    check(not tour.active and not tour.highlight.shown and chosenState.collapsed and LFGParentFrame.height==savedHeight,
        "Done clears highlight and restores the chosen collapse")
    check(not demo.shown and rawget(demo,"drafts")==nil and demo.edit:GetText()=="" and demo.preview.text=="",
        "Done closes the demo and clears temporary message text")
    check(normal.shown and normal.edit:GetText()=="Unfinished personal draft"
        and whisper.settings==settingsBefore and whisper.settings.groups==groupsBefore,
        "Tour completion preserves custom settings and the normal editor's unsaved draft")
    normal:Hide()
    tour:Start()
    for _=1,4 do press(tour.nextButton) end
    check(demo.shown and demo.mode=="players" and demo.edit:GetText()~="Temporary player example",
        "Replay starts with clean example drafts")
    demo:Hide()
    check(not tour.active and not tour.frame.shown and not tour.highlight.shown and chosenState.collapsed,
        "Closing the demonstration editor ends the tour and restores collapsed layout")
    tour:Start()
    for _=1,4 do press(tour.nextButton) end
    press(tour.back)
    check(tour.active and tour.step==4 and not demo.shown,
        "Back from the editor returns to the gear entry-point step without ending the tour")
    press(tour.nextButton)
    press(tour.skip)
    check(not tour.active and not demo.shown and chosenState.collapsed, "Skip closes the demo and restores layout")
    tour:Start()
    press(tour.close)
    check(not tour.active and not tour.frame.shown and chosenState.collapsed, "Close cancels replay and restores layout")
    AzerothRoleFinderOnboarding = nil
    tour:MaybeWelcome()
    LFGBrowseFrame.shown=false
    LFGBrowseFrame.scripts.OnHide(LFGBrowseFrame)
    check(not tour.welcome and AzerothRoleFinderOnboarding==nil, "Browser hide stops unseen welcome without marking it seen")
    LFGBrowseFrame.shown=true
    LFGBrowseFrame.scripts.OnShow(LFGBrowseFrame)
    check(tour.welcome, "Welcome returns when browser reopens before a choice")
    tour.frame:Hide()
    check(AzerothRoleFinderOnboarding.seen and not tour.welcome, "Escape-style hide dismisses the welcome")
    tour:Start()
    for _=1,4 do press(tour.nextButton) end
    LFGBrowseFrame.shown=false
    LFGBrowseFrame.scripts.OnHide(LFGBrowseFrame)
    check(not tour.active and not tour.highlight.shown and not demo.shown and chosenState.collapsed,
        "Browser hide ends active tour and preserves chosen collapse")
    LFGBrowseFrame.shown=true
    LFGBrowseFrame.scripts.OnShow(LFGBrowseFrame)
end
