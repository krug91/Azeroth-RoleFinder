return function(check, addon, env)
    local function has(text, part) return text and text:find(part, 1, true) end
    local dungeon = { kind = "dungeon", activity = "Scholomance", role = "Tank / Healer" }
    local area = { kind = "area", activity = "The Barrens" }
    check(addon.RenderWhisper(addon.WhisperSuggestion("simple",dungeon),dungeon)=="Hi! Interested in Scholomance as Tank / Healer.","Whisper placeholders support multiple selected roles")
    check(addon.RenderWhisper(addon.WhisperSuggestion("simple",area),area)=="Hi! Interested in joining your group in The Barrens.","Area suggestions name the area without inserting dungeon roles")
    check(addon.RenderWhisper("100% ready for {activity}",area)=="100% ready for The Barrens","Literal percent signs are preserved by placeholder rendering")
    check(addon.RenderWhisper("{dungeon}",area)=="The Barrens","Legacy dungeon placeholder aliases the selected activity")
    check(not addon.ValidateWhisperTemplate("Hi\nthere") and not addon.ValidateWhisperTemplate(" ") and not addon.ValidateWhisperTemplate("{unknown}"),"Invalid, blank and multiline templates cannot be saved")
    check(not addon.ValidateWhisperTemplate(string.rep("x",256)) and not addon.RenderWhisper(string.rep("x",250).."{role}",dungeon),"Template and expanded-message byte limits are enforced")
    check(not addon.RenderWhisper("Hi as {role}",area),"A role placeholder in an outdoor template requires review")
    check(addon.LoadWhisperSettings({template="{bad}",sent={secret=true}}).groups.suggestion=="simple","Malformed preferences fall back to a safe suggestion")
    local settings=addon.LoadWhisperSettings({template="Custom {activity}",sent={secret=true}})
    check(settings.groups.template=="Custom {activity}" and not settings.sent,"Only template preferences are restored, never message history")
    local log=addon.CreateWhisperLog()
    check(not log:Confirm("personal","Mira Dawn",0) and not next(log.sent),"Manual personal whispers without a Quick Whisper attempt are never recorded")
    check(log:Begin("Mira Dawn","Prepared",1) and not log:Begin("Mira Dawn","Prepared",1.1),"Pending attempts block accidental double clicks")
    check(not log:Confirm("Private personal text","Mira Dawn",1.2) and not log:Confirm("Prepared","Someone Else",1.2),"Wrong text and recipient cannot be attributed to Quick Whisper")
    check(log:Confirm("Prepared","Mira Dawn",1.3) and log:Get("mira dawn",1.3).message=="Prepared","Only matching outgoing confirmation creates a sent record")
    check(not log:Begin("Mira Dawn","Again",2),"The per-recipient cooldown also applies after confirmation")
    check(log:Get("Mira Dawn",601.2) and not log:Get("Mira Dawn",601.3),"Sent records expire exactly ten minutes after confirmation")
    log:Begin("Mira Dawn","First",700);log:Confirm("First","Mira Dawn",700)
    log:Begin("Mira Dawn","Second",703);log:Confirm("Second","Mira Dawn",703)
    check(log:Get("Mira Dawn",1302).message=="Second" and not log:Get("Mira Dawn",1303),"A later Quick Whisper replaces the text and restarts the ten-minute lifetime")
    log:Begin("Mira Dawn","No confirmation",1400)
    check(not log:Confirm("No confirmation","Mira Dawn",1405) and not log:Get("Mira Dawn",1405),"An unconfirmed send never becomes a green sent marker")
    local oldRealm=GetNormalizedRealmName
    GetNormalizedRealmName=function()return "TestRealm"end
    check(addon.WhisperNameKey("Mira Dawn-TestRealm")==addon.WhisperNameKey("Mira Dawn") and addon.WhisperNameKey("Mira Dawn-OtherRealm")~=addon.WhisperNameKey("Mira Dawn"),"Recipient normalization preserves Forever surnames and distinguishes other realms")
    GetNormalizedRealmName=oldRealm

    local controller=addon.quickWhisper
    env.Switch("groups");SlashCmdList.FOREVERLFGFILTERS("reset")
    env.click("roles","HEALER")
    env.setClock(3000)
    local activities={
        [101]={fullName="Scholomance",useDungeonRoleExpectations=true},
        [102]={fullName="The Barrens",useDungeonRoleExpectations=false},
    }
    C_LFGList.GetActivityInfoTable=function(id)return activities[id]end
    LFGBrowseFrame.ActivityDropdown.selectedValues={101}
    env.infos[9901]={numMembers=2,leaderName="Mira Dawn",activityIDs={101}}
    env.groupInfos[9901]=env.infos[9901]
    env.openSlots[9901]={HEALER_REMAINING=1,DAMAGER_REMAINING=1}
    local row=env.frame();row.resultID=9901;row.Name=env.frame();row.NameMaxWidth=200
    row.Name.SetWidth=function(self,width)self.fixedWidth=width end
    row.Name.GetWidth=function(self)return self.fixedWidth and self.fixedWidth>0 and self.fixedWidth or 240 end
    row.DiscordIcon=env.frame();row.DiscordIcon.GetWidth=function()return 12 end
    row.NewPlayerFriendlyIcon=env.frame();row.NewPlayerFriendlyIcon.GetWidth=function()return 10 end
    row.Level=env.frame();row.Level:SetPoint("BOTTOMLEFT",row.Name,"BOTTOMRIGHT",4,0)
    local levelAnchor=row.Level.lastPoint
    env.box.ForEachFrame=function(_,callback)callback(row)end
    controller.settings=addon.LoadWhisperSettings(nil)
    AzerothRoleFinderWhisperSettings=controller.settings
    controller:Refresh()
    check(row.arfWhisperButton and row.arfWhisperButton.shown and row.Name.fixedWidth==146,"Group envelope reserves space within the native name width")
    check(row.Level.lastPoint==levelAnchor and row.DiscordIcon.lastPoint[2]==row.arfWhisperButton,"Envelope preserves the level and precedes native name badges")
    local native=env.frame();local nativeClicks=0
    native.scripts.OnClick=function()nativeClicks=nativeClicks+1 end
    LFGBrowseFrame.SendMessageButton=native
    local calls={}
    C_ChatInfo={SendChatMessage=function(message,kind,language,target)
        calls[#calls+1]={message=message,kind=kind,target=target}
    end}
    env.infos[9900]={numMembers=2,leaderName="Existing Group",activityIDs={101}}
    env.openSlots[9900]={HEALER_REMAINING=1}
    LFGBrowseFrame.results={9900};LFGBrowseFrame.totalResults=1
    LFGBrowseFrame:UpdateResultList()
    LFGBrowseFrame.results={9900,9901};LFGBrowseFrame.totalResults=2
    LFGBrowseFrame:UpdateResultList()
    check(row.arfNewBadge.shown,"Quick Whisper regression starts with a genuinely NEW matching group")
    local beforeProvider=env.box.provider
    check(not ForeverLFGFiltersSession.whisperImmediately,"Immediate whisper sending defaults off")
    row.arfWhisperButton.scripts.OnClick(row.arfWhisperButton)
    check(row.arfNewBadge.shown,"Opening review does not acknowledge NEW before sending")
    check(controller.review.shown and #calls==0 and has(controller.review.edit:GetText(),"Scholomance as Healer"),"Envelope click opens review without sending by default")
    controller.review.edit:SetText("Reviewed Quick Whisper")
    controller.review.send.scripts.OnClick(controller.review.send)
    check(controller.review.edit:GetText()=="", "Closing the sent review clears its temporary message field")
    check(#calls==1 and calls[1].kind=="WHISPER" and calls[1].target=="Mira Dawn" and not row.arfWhisperButton.check.shown,"Review sends only to its group leader; sent marker waits for confirmation")
    check(controller.events.registered.CHAT_MSG_WHISPER_INFORM,"Outgoing confirmation events are subscribed only during an explicit send attempt")
    controller.events.scripts.OnEvent(controller.events,"CHAT_MSG_WHISPER_INFORM","Personal text","Mira Dawn")
    check(not row.arfWhisperButton.check.shown and not next(controller.log.sent),"Personal whispers during an attempt still are not logged")
    local secretValue={}
    local oldSecret=issecretvalue
    issecretvalue=function(value)return value==secretValue end
    controller.events.scripts.OnEvent(controller.events,"CHAT_MSG_WHISPER_INFORM",secretValue,"Mira Dawn")
    check(not next(controller.log.sent),"Protected/private chat values are ignored without being inspected or stored")
    issecretvalue=oldSecret
    controller.events.scripts.OnEvent(controller.events,"CHAT_MSG_WHISPER_INFORM","Reviewed Quick Whisper","Mira Dawn")
    check(not row.arfNewBadge.shown and env.box.provider==beforeProvider,"Confirmed Quick Whisper dismisses NEW without moving the group row")
    LFGBrowseFrame:UpdateResultList()
    beforeProvider=env.box.provider
    check(not row.arfNewBadge.shown,"Refreshing after a confirmed Quick Whisper does not restore NEW")
    check(row.arfWhisperButton.check.shown and not controller.events.registered.CHAT_MSG_WHISPER_INFORM,"Matching confirmation turns the envelope green and ends the chat subscription")
    check(env.box.provider==beforeProvider and LFGBrowseFrame.SendMessageButton==native and nativeClicks==0,"Quick Whisper never replaces the list provider or Blizzard Send Message behavior")
    row.arfWhisperButton.scripts.OnEnter(row.arfWhisperButton)
    local tooltip
    for _,frame in ipairs(env.frames)do if rawget(frame,"frameName")=="AzerothRoleFinderWhisperTooltip"then tooltip=frame end end
    check(tooltip and has(tooltip.text,"Whisper sent") and has(table.concat(tooltip.notes or {},"\n"),"Reviewed Quick Whisper"),"Sent tooltip shows only the confirmed Quick Whisper text")
    env.infos[9902]={numMembers=3,leaderName="Mira Dawn",activityIDs={101}}
    row.resultID=9902
    LFGBrowseSearchEntry_Init(row)
    check(row.arfWhisperButton.check.shown,"The sent indicator follows the recipient across result-ID changes")
    env.openSlots[9902]={HEALER_REMAINING=1}
    LFGBrowseFrame.ActivityDropdown.selectedValues={102}
    LFGBrowseFrame.results={9900};LFGBrowseFrame.totalResults=1
    LFGBrowseFrame:UpdateResultList()
    LFGBrowseFrame.results={9900,9902};LFGBrowseFrame.totalResults=2
    LFGBrowseFrame:UpdateResultList()
    check(not row.arfNewBadge.shown and row.arfWhisperButton.check.shown,"Recently contacted leaders are not NEW after a context reset and replacement result ID")
    LFGBrowseFrame.ActivityDropdown.selectedValues={101}
    row.resultID=9901
    local context=addon.GetWhisperContext(9901,LFGBrowseFrame,ForeverLFGFiltersSession)
    check(not controller:Send(context,"Duplicate") and #calls==1,"Double clicks cannot generate a second API send")
    env.setClock(3003)
    local immediate
    for _,option in ipairs(env.settingsControl.menu.entries)do if option.text=="Send whisper immediately"then immediate=option end end
    immediate.toggle()
    check(immediate.isSelected() and addon.RestoreState(ForeverLFGFiltersSession,true).whisperImmediately and not addon.RestoreState(ForeverLFGFiltersSession,false).whisperImmediately,"Immediate-send option survives reload but resets on a fresh login")
    controller:Click(9901)
    check(#calls==2 and has(calls[2].message,"Scholomance as Healer"),"Opt-in immediate mode sends on envelope click")
    controller.events.scripts.OnEvent(controller.events,"CHAT_MSG_WHISPER_INFORM",calls[2].message,calls[2].target)
    env.setClock(3010)
    env.infos[9901].activityIDs={102}
    LFGBrowseFrame.ActivityDropdown.selectedValues={102}
    controller:Click(9901)
    check(#calls==3 and calls[3].message=="Hi! Interested in joining your group in The Barrens.","Area listings use the area suggestion even if dungeon-role filters were previously selected")
    controller.events.scripts.OnEvent(controller.events,"CHAT_MSG_WHISPER_INFORM",calls[3].message,calls[3].target)
    env.infos[9901].activityIDs={101,102}
    LFGBrowseFrame.ActivityDropdown.selectedValues={}
    controller:Click(9901)
    check(#calls==3 and controller.review.shown and has(controller.review.reason.text,"Multiple"),"Ambiguous multi-activity listings always open review")
    LFGBrowseFrame.ActivityDropdown.selectedValues={102}
    check(addon.GetWhisperContext(9901,LFGBrowseFrame,ForeverLFGFiltersSession).activity=="The Barrens","A single selected matching activity disambiguates a multi-activity group")
    env.infos[9901].leaderName="Different Leader"
    controller.review.send.scripts.OnClick(controller.review.send)
    check(#calls==3 and has(controller.review.error.text,"changed"),"A leader change invalidates a prepared review rather than sending to a stale recipient")
    env.infos[9901].leaderName="Mira Dawn"
    env.infos[9901].isDelisted=true
    check(not controller:Click(9901) and not addon.GetWhisperContext(nil,LFGBrowseFrame,ForeverLFGFiltersSession),"Delisted or recycled listings cannot be whispered")
    controller:Refresh()
    check(not row.arfWhisperButton.shown and row.Name.fixedWidth==170,"Delisted groups hide the action and restore native name space")
    env.infos[9901].isDelisted=false
    env.infos[9901].activityIDs={101}
    LFGBrowseFrame.ActivityDropdown.selectedValues={101}
    env.click("roles","DAMAGER")
    check(addon.GetWhisperContext(9901,LFGBrowseFrame,ForeverLFGFiltersSession).role=="Healer / DPS","Multiple selected roles render in a stable order")
    controller.settings=addon.LoadWhisperSettings({template="{activity} as {role}"})
    env.infos[9901].activityIDs={102}
    LFGBrowseFrame.ActivityDropdown.selectedValues={102}
    controller:Click(9901)
    check(#calls==3 and controller.review.shown and not has(controller.review.edit:GetText(),"{role}"),"A role-dependent custom template falls back to safe review for an area")
    controller.review:Hide()

    -- Editor suggestions, validation, preview, Save and Restore default do not send.
    controller.settings=addon.LoadWhisperSettings(nil)
    LFGBrowseFrame.selectionBehavior.HasSelection=function()return false end
    controller:OpenEditor()
    local editor=controller.editor
    check(editor.shown and editor.preview.text=="Hi! Interested in Scholomance as DPS.","Editor opens with a resolved sample live preview")
    editor.suggestions.friendly.scripts.OnClick(editor.suggestions.friendly)
    check(has(editor.edit:GetText(),"Do you have room") and has(editor.preview.text,"DPS"),"Suggested messages populate the editable template and preview")
    editor.edit:SetText("Hello {activity} - {role}");editor.UpdatePreview()
    check(editor.preview.text=="Hello Scholomance - DPS" and editor.save.enabled,"Editing a valid template updates its preview")
    editor.save.scripts.OnClick(editor.save)
    check(AzerothRoleFinderWhisperSettings.groups.template=="Hello {activity} - {role}" and not editor.shown and #calls==3,"Save persists only a custom template and sends no whisper")
    check(not AzerothRoleFinderWhisperSettings.sent and not AzerothRoleFinderWhisperSettings.pending,"No sent or pending messages enter saved preferences")
    controller:OpenEditor()
    editor.edit:SetText("Bad {other}");editor.UpdatePreview()
    check(not editor.save.enabled and editor.error.text~="","Unknown placeholders disable Save and explain the error")
    editor.restore.scripts.OnClick(editor.restore)
    editor.save.scripts.OnClick(editor.save)
    check(AzerothRoleFinderWhisperSettings.groups.suggestion=="simple" and not AzerothRoleFinderWhisperSettings.groups.template,"Restore default saves the activity-aware Simple suggestion")
    controller:OpenEditor()
    editor.edit:SetText("Unsaved");editor:Hide()
    check(AzerothRoleFinderWhisperSettings.groups.suggestion=="simple","Closing the editor discards unsaved edits")
    env.setClock(3610)
    env.flushTimers()
    controller:Refresh()
    check(not row.arfWhisperButton.check.shown and not controller.log:Get("Mira Dawn",3610),"The expiry timer clears sent indicators after ten minutes")
    -- A failed API call never produces a record; logout clears all transient text.
    C_ChatInfo.SendChatMessage=function()error("blocked")end
    context=addon.GetWhisperContext(9901,LFGBrowseFrame,ForeverLFGFiltersSession)
    check(not controller:Send(context,"Attempt") and not next(controller.log.pending),"API errors clear the pending message without a sent marker")
    controller.log:Begin("Mira Dawn","Temporary",3700)
    controller.log:Confirm("Temporary","Mira Dawn",3700)
    controller.events.scripts.OnEvent(controller.events,"PLAYER_LOGOUT")
    check(not next(controller.log.sent) and not next(controller.log.pending),"Logout clears all temporary Quick Whisper text")
    native.scripts.OnClick()
    check(nativeClicks==1,"Blizzard Send Message remains independently usable")
end
