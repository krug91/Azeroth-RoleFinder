return function(check,addon,env)
    local controller=addon.quickWhisper
    local migrated=addon.LoadWhisperSettings({version=1,template="Old custom {activity}"})
    check(migrated.version==2 and migrated.groups.template=="Old custom {activity}" and migrated.players.suggestion=="simple",
        "Old custom Groups templates migrate unchanged alongside new Players defaults")
    local migratedChoice=addon.LoadWhisperSettings({version=1,suggestion="friendly"})
    check(migratedChoice.groups.suggestion=="friendly" and migratedChoice.players.suggestion=="simple",
        "Old suggestion preferences remain assigned to Groups")
    for _,id in ipairs(addon.whisperSuggestionOrder)do
        check(not addon.WhisperSuggestion(id,{mode="players"}):find("[{}]"),"Players suggestion is plain text: "..id)
    end
    check(not addon.ValidateWhisperTemplate("Hi {role}","players") and addon.ValidateWhisperTemplate("Hi {role}","groups"),
        "Only Groups supports the existing role/activity placeholders")
    check(not addon.ValidateWhisperTemplate("{class}","groups") and not addon.ValidateWhisperTemplate("{party_size}","groups"),
        "No additional placeholder types were introduced")

    controller.settings=migrated
    AzerothRoleFinderWhisperSettings=migrated
    env.Switch("players");SlashCmdList.FOREVERLFGFILTERS("reset")
    LFGBrowseFrame.selectionBehavior.HasSelection=function()return false end
    controller:OpenEditor()
    local editor=controller.editor
    check(editor.mode=="players" and editor.tabs.players.activeBorder.shown and editor.description.text=="Invite individual players to your group.",
        "Editor opens the current LFG mode and explains the Players invitation")
    check(not editor.tokens[1].shown and not editor.tokens[2].shown and editor.plainTextNote.shown,
        "Players editor hides placeholder buttons and explains plain text")
    check(editor.dirty.text=="" and not editor.save.enabled,"An unchanged editor opens without an unsaved-changes warning")
    editor.edit:SetText("Hello! Want to group up?");editor.UpdatePreview()
    check(editor.dirty.text=="Unsaved changes" and editor.save.enabled,"Editing Players marks the shared form dirty")
    editor.tabs.groups.scripts.OnClick(editor.tabs.groups)
    check(editor.mode=="groups" and editor.edit:GetText()=="Old custom {activity}" and editor.tokens[1].shown,
        "Groups tab retains the migrated message and existing placeholder controls")
    editor.edit:SetText("Joining {activity} as {role}");editor.UpdatePreview()
    editor.tabs.players.scripts.OnClick(editor.tabs.players)
    check(editor.edit:GetText()=="Hello! Want to group up?" and editor.preview.text=="Hello! Want to group up?",
        "Switching tabs preserves unsaved text and the Players preview")
    check(AzerothRoleFinderWhisperSettings==migrated and not migrated.players.template and migrated.groups.template=="Old custom {activity}",
        "Switching tabs never saves either draft prematurely")
    editor.save.scripts.OnClick(editor.save)
    check(not editor.shown and controller.settings.players.template=="Hello! Want to group up?" and controller.settings.groups.template=="Joining {activity} as {role}",
        "The common Save atomically saves both message templates")

    controller:OpenEditor()
    editor.edit:SetText("Bad {activity}");editor.UpdatePreview()
    editor.tabs.groups.scripts.OnClick(editor.tabs.groups)
    editor.edit:SetText("Unsaved Groups");editor.UpdatePreview()
    local beforeInvalid=controller.settings
    check(not editor.save.enabled and editor.error.text:find("Players",1,true),"An invalid hidden tab disables common Save and identifies the tab")
    editor.save.scripts.OnClick(editor.save)
    check(controller.settings==beforeInvalid and editor.shown,"An invalid draft cannot partially save the other mode")
    editor.tabs.players.scripts.OnClick(editor.tabs.players)
    editor.edit:SetText("Player draft kept");editor.UpdatePreview()
    editor.tabs.groups.scripts.OnClick(editor.tabs.groups)
    editor.restore.scripts.OnClick(editor.restore)
    check(editor.restore.text=="Restore Groups default" and editor.drafts.players.text=="Player draft kept",
        "Restore default affects only the clearly named current tab")
    editor.save.scripts.OnClick(editor.save)
    check(controller.settings.players.template=="Player draft kept" and controller.settings.groups.suggestion=="simple",
        "Common Save persists a restored Groups default and the separate edited Players message")
    controller:OpenEditor()
    editor.edit:SetText("Cancelled Players");editor.UpdatePreview()
    editor.tabs.groups.scripts.OnClick(editor.tabs.groups)
    editor.edit:SetText("Cancelled Groups");editor.UpdatePreview()
    editor:Hide()
    controller:OpenEditor()
    check(editor.edit:GetText()=="Player draft kept" and editor.drafts.groups.selected=="simple",
        "Cancel discards all unsaved changes in both tabs")
    editor:Hide()
    env.Switch("groups")
    controller:OpenEditor()
    check(editor.mode=="groups" and editor.description.text=="Ask to join an existing group.","Editor follows Groups mode when opened from its gear")
    editor:Hide()

    -- Actual Players envelope: include the native name/level/class/social chain.
    env.Switch("players");SlashCmdList.FOREVERLFGFILTERS("reset")
    env.setClock(5000)
    env.infos[10000]={numMembers=1,leaderName="Old Recruit"}
    env.infos[10001]={numMembers=1,leaderName="Recruit Fullname",numCharFriends=1,numGuildMates=1}
    env.players[10000]={classFilename="PRIEST",lfgRoles={healer=true}}
    env.players[10001]={classFilename="PRIEST",lfgRoles={healer=true}}
    local row=env.frame();row.resultID=10001;row.NameMaxWidth=200
    row.Name,row.Level,row.ClassIcon=env.frame(),env.frame(),env.frame()
    row.Name.SetWidth=function(self,value)self.fixedWidth=value end
    row.Name.GetWidth=function(self)return self.fixedWidth and self.fixedWidth>0 and self.fixedWidth or 240 end
    row.DiscordIcon,row.NewPlayerFriendlyIcon=env.frame(),env.frame()
    row.DiscordIcon.GetWidth=function()return 12 end
    row.NewPlayerFriendlyIcon.GetWidth=function()return 10 end
    row.NewPlayerFriendlyIcon:SetPoint("LEFT",row.ClassIcon,"RIGHT",2,0)
    local friendlyAnchor=row.NewPlayerFriendlyIcon.lastPoint
    env.box.ForEachFrame=function(_,callback)callback(row)end
    LFGBrowseSearchEntry_Update(row)
    controller:Refresh()
    check(row.arfWhisperButton.shown and row.Name.fixedWidth==106,
        "Players envelope reserves space for both social badges and native indicators")
    check(row.arfFriendBadge.lastPoint[2]==row.arfWhisperButton and row.arfGuildBadge.lastPoint[2]==row.arfFriendBadge
        and row.DiscordIcon.lastPoint[2]==row.arfGuildBadge and row.Level.lastPoint[2]==row.DiscordIcon,
        "Players envelope, friend/guild icons, Discord and level retain a coherent native chain")
    check(row.NewPlayerFriendlyIcon.lastPoint==friendlyAnchor,"Players newcomer icon stays attached to the native class icon")
    controller:Refresh()
    check(row.Name.fixedWidth==106,"Repeated Players refreshes do not progressively shrink the name")
    LFGBrowseFrame.results={10000};LFGBrowseFrame.totalResults=1
    LFGBrowseFrame:UpdateResultList()
    LFGBrowseFrame.results={10000,10001};LFGBrowseFrame.totalResults=2
    LFGBrowseFrame:UpdateResultList()
    check(row.arfNewBadge.shown,"Players whisper regression starts with a NEW recruit")
    local calls={}
    C_ChatInfo.SendChatMessage=function(text,kind,language,target)
        calls[#calls+1]={text=text,target=target,kind=kind}
        controller.events.scripts.OnEvent(controller.events,"CHAT_MSG_WHISPER_INFORM",text,target)
    end
    local provider=env.box.provider
    controller:Click(10001)
    check(controller.review.shown and #calls==0 and controller.review.edit:GetText()=="Player draft kept",
        "Players click reviews the Players message rather than the Groups template")
    controller.review.send.scripts.OnClick(controller.review.send)
    check(#calls==1 and calls[1].target=="Recruit Fullname" and calls[1].text=="Player draft kept" and calls[1].kind=="WHISPER",
        "Players send uses only the selected recipient and plain invitation")
    check(row.arfWhisperButton.check.shown and not row.arfNewBadge.shown and env.box.provider==provider,
        "Confirmed Players send turns green and clears NEW without moving the row")
    env.infos[10002]={numMembers=1,leaderName="Recruit Fullname",numCharFriends=1,numGuildMates=1}
    env.players[10002]=env.players[10001]
    row.resultID=10002
    LFGBrowseFrame.results={10000,10002}
    LFGBrowseFrame:UpdateResultList();controller:Refresh()
    check(row.arfWhisperButton.check.shown and not row.arfNewBadge.shown,
        "Players sent state and NEW acknowledgement survive a replacement result ID")
    env.setClock(5003)
    ForeverLFGFiltersSession.whisperImmediately=true
    controller:Click(10002)
    check(#calls==2 and calls[2].text=="Player draft kept" and not controller.review.shown,
        "Optional immediate sending works for plain Players messages without activity data")
    ForeverLFGFiltersSession.whisperImmediately=false
    controller:Click(10002)
    env.infos[10002].numMembers=2
    controller.review.send.scripts.OnClick(controller.review.send)
    check(#calls==2 and controller.review.error.text~="","A player becoming a group invalidates a stale Players review")
    controller.review:Hide()
    controller:Refresh()
    check(not row.arfWhisperButton.shown,"Players envelopes hide when a listing changes to the other type")
    env.infos[10002].numMembers=1;env.infos[10002].hasSelf=true
    controller:Refresh()
    check(not row.arfWhisperButton.shown and not controller:Click(10002),"Own player listings cannot be whispered")
    check(AzerothRoleFinderWhisperSettings.version==2 and not AzerothRoleFinderWhisperSettings.sent,
        "Both saved profiles remain free of sent-message history")
end
