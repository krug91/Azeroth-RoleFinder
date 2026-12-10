return function(check, addon, env)
    local browse, favorites = LFGBrowseFrame, addon.favoriteActivities
    MenuResponse={Refresh=2}
    local function menu()
        local root={entries={}}
        function root:SetScrollMode(height) self.scrollHeight=height end
        function root:CreateTitle(text) self.entries[#self.entries+1]={title=text} end
        function root:CreateDivider() self.entries[#self.entries+1]={divider=true} end
        function root:CreateButton(text, callback)
            local option=menu()
            option.text,option.callback=text,callback
            function option:SetEnabled(enabled) self.enabled=enabled end
            function option:SetTooltip(tooltip) self.tooltip=tooltip end
            function option:SetSelectionIgnored() self.selectionIgnored=true end
            function option:SetResponse(response) self.response=response end
            self.entries[#self.entries+1]=option
            return option
        end
        function root:CreateCheckbox(text, selected, toggle)
            local option=self:CreateButton(text)
            option.isSelected,option.toggle=selected,toggle
            return option
        end
        return root
    end
    local function build() local root=menu(); favorites:BuildMenu(root); return root end
    local function find(root, text)
        for _,entry in ipairs(root.entries) do
            if entry.text and entry.text:find(text,1,true) then return entry end
        end
    end
    local activities={
        [801]={shortName="Scholomance",categoryID=2},
        [802]={shortName="",fullName="Upper Blackrock Spire",categoryID=2},
        [803]={shortName="Stratholme",categoryID=2},
        [901]={shortName="Molten Core",categoryID=3},
        [902]={shortName="Onyxia",categoryID=3},
    }
    local available={ [2]={801,802,803},[3]={901,902} }
    local reads=0
    C_LFGList.GetActivityInfoTable=function(id) return activities[id] end
    C_LFGList.GetLfgCategoryInfo=function(id) return {name=id==2 and "Dungeons" or "Raids"} end
    LFGUtil_GetFilteredActivities=function(id) reads=reads+1; return available[id] or {} end
    browse.searching=false
    AzerothRoleFinderFavorites=addon.RestoreFavoriteActivities(nil)
    local function selectNative(cat, ids)
        browse.CategoryDropdown:SetValue(cat)
        browse.ActivityDropdown:ValueReset()
        for _,id in ipairs(ids) do browse.ActivityDropdown:ValueSetSelected(id,true) end
    end
    selectNative(2,{})
    favorites:Refresh()
    check(not favorites.star.enabled and not favorites:ToggleCurrent(), "No selected activity disables saving; category-wide searches cannot become favorites")
    local searches=browse.arfSearchCalls or 0
    local height, provider=LFGParentFrame.height,env.box.provider
    selectNative(2,{801})
    check(favorites.star.enabled and not favorites.star.arfFavorite, "Native selection updates the unsaved star immediately")
    check(favorites:ToggleCurrent() and favorites.star.arfFavorite, "Star saves a single selected dungeon")
    check(AzerothRoleFinderFavorites.activities[801].categoryID==2
        and AzerothRoleFinderFavorites.activities[801].name=="Scholomance", "Favorite stores an activity ID with category and fallback name")
    local persisted=AzerothRoleFinderFavorites
    SlashCmdList.FOREVERLFGFILTERS("reset")
    check(AzerothRoleFinderFavorites==persisted and persisted.activities[801], "Reset filters preserves persistent favorites")
    check((browse.arfSearchCalls or 0)==searches and LFGParentFrame.height==height and env.box.provider==provider,
        "Saving does not search, rebuild results or grow the card")
    local saved=addon.RestoreFavoriteActivities(persisted)
    check(saved.activities[801] and saved.activities[801]~=persisted.activities[801], "Per-character favorites restore across logins with a validated copy")
    check(not next(addon.RestoreFavoriteActivities(nil).activities), "A character without saved data starts empty")
    check(favorites:ToggleCurrent() and not favorites.star.arfFavorite and not next(persisted.activities), "A saved single activity can be removed with the star")
    favorites:ToggleCurrent()
    selectNative(2,{801,802})
    check(favorites.star.enabled and favorites.star.arfPartial and not favorites.star.arfFavorite, "Mixed saved/unsaved selection has a partial star state")
    check(favorites:ToggleCurrent() and persisted.activities[801] and persisted.activities[802]
        and favorites.star.arfFavorite, "Star saves all selected dungeons individually without removing existing favorites")
    check(persisted.activities[802].name=="Upper Blackrock Spire", "Empty short names use the full name")
    check(favorites:ToggleCurrent() and not persisted.activities[801] and not persisted.activities[802], "When all selections are favorites, star removes only those selected favorites")
    favorites:ToggleCurrent()
    selectNative(3,{901,902})
    check(favorites:ToggleCurrent() and persisted.activities[901] and persisted.activities[902]
        and persisted.activities[801], "Raid multiselect saves separately and preserves dungeon favorites")
    reads=0
    local root=build()
    check(root.scrollHeight==360 and find(root,"Remove a favorite").scrollHeight==360, "Favorites menus fit within a scrollable screen height")
    check(find(root,"Scholomance") and find(root,"Molten Core"), "Menu groups saved dungeon and raid checkboxes")
    check(reads==2, "Availability is read once per category during a menu build")
    check(find(root,"Molten Core").isSelected() and find(root,"Onyxia").isSelected(), "Checkboxes reflect Blizzard's actual multiselect")
    check(find(root,"Molten Core").selectionIgnored and not find(root,"Search"), "Compact menu has no separate Search button or selection caption")
    local state=ForeverLFGFiltersSession
    local roles, styles=addon.ViewState(state).roles,addon.ViewState(state).styles
    find(root,"Scholomance").toggle()
    check(browse.CategoryDropdown:GetValue()==2 and favorites:IsSelected(801)
        and not favorites:IsSelected(901) and not favorites:IsSelected(902), "Checking a dungeon applies its category and replaces raids immediately")
    check(browse.arfSearchCalls==searches+1, "One checkbox click runs one native search")
    find(root,"Upper Blackrock Spire").toggle()
    check(favorites:IsSelected(801) and favorites:IsSelected(802)
        and #browse.ActivityDropdown.selectedValues==2, "A second checkbox immediately adds to native multiselect")
    check(browse.arfSearchCalls==searches+2, "Adding a second activity searches once without an extra confirmation")
    check(ForeverLFGFiltersSession==state and addon.ViewState(state).roles==roles and addon.ViewState(state).styles==styles,
        "Immediate application retains Players/Groups mode and addon filters")
    find(root,"Scholomance").toggle()
    check(not favorites:IsSelected(801) and favorites:IsSelected(802)
        and #browse.ActivityDropdown.selectedValues==1, "Unchecking immediately removes that native activity")
    check(persisted.activities[801] and persisted.activities[802], "Unchecking active filters never deletes saved favorites")
    find(root,"Upper Blackrock Spire").toggle()
    check(#browse.ActivityDropdown.selectedValues==0 and browse.CategoryDropdown:GetValue()==2,
        "Unchecking the last activity clears native selection while retaining the category")
    check(browse.arfSearchCalls==searches+4, "Last uncheck triggers one native all-activities search")
    root=build()
    check(not find(root,"Scholomance").isSelected() and not find(root,"Upper Blackrock Spire").isSelected(),
        "Reopening reflects the cleared selection rather than restoring old checkboxes")
    check(not find(root,"Clear selection").enabled and not favorites:ClearSelection(), "Clearing an already empty selection does not search again")
    find(root,"Molten Core").toggle(); find(root,"Onyxia").toggle()
    check(browse.CategoryDropdown:GetValue()==3 and #browse.ActivityDropdown.selectedValues==2, "Multiple raid favorites apply directly")
    local before=browse.arfSearchCalls
    root=build()
    find(root,"Clear selection").callback()
    check(#browse.ActivityDropdown.selectedValues==0 and browse.CategoryDropdown:GetValue()==3
        and browse.arfSearchCalls==before+1, "Clear selection immediately searches all activities of the current category")
    check(find(root,"Clear selection").response==MenuResponse.Refresh, "Clear keeps the menu available for another choice")
    selectNative(2,{803})
    root=build()
    find(root,"Scholomance").toggle()
    check(#browse.ActivityDropdown.selectedValues==2 and favorites:IsSelected(801)
        and browse.ActivityDropdown.selectedValues[2]==803, "Native non-favorite selections are retained within the same category")
    root=build()
    local kept=false
    for _,entry in ipairs(root.entries) do if entry.title and entry.title:find("other Blizzard",1,true) then kept=true end end
    check(kept, "Menu explains retained non-favorite Blizzard selections")
    find(root,"Scholomance").toggle()
    check(#browse.ActivityDropdown.selectedValues==1 and browse.ActivityDropdown.selectedValues[1]==803,
        "Unchecking a favorite retains the other native activity")
    before=browse.arfSearchCalls
    available[3]={}
    root=build()
    check(not find(root,"Molten Core").enabled and find(root,"Molten Core").text:find("unavailable",1,true), "Unavailable unselected raids stay saved and disabled")
    check(not favorites:ToggleSelection(901) and persisted.activities[901] and browse.arfSearchCalls==before,
        "Unavailable favorites cannot override Blizzard restrictions")
    selectNative(3,{901})
    root=build()
    check(find(root,"Molten Core").enabled and find(root,"Molten Core").isSelected(),
        "An unavailable but selected favorite can still be unchecked")
    find(root,"Molten Core").toggle()
    check(#browse.ActivityDropdown.selectedValues==0 and browse.arfSearchCalls==before+1,
        "Unchecking an unavailable last activity clears its stale native filter")
    available[3]={901,902}
    browse.searching=true
    root=build()
    before=browse.arfSearchCalls
    check(not find(root,"Scholomance").enabled and not favorites:ToggleSelection(801)
        and not favorites:ApplySelection({801},2), "An in-flight native search prevents duplicate requests")
    check(browse.arfSearchCalls==before and #browse.ActivityDropdown.selectedValues==0,
        "Clicks during a search neither change checkboxes nor queue background searches")
    browse.searching=false
    local refreshes=0
    favorites.menuButton.IsMenuOpen=function() return true end
    favorites.menuButton.GenerateMenu=function() refreshes=refreshes+1 end
    browse:UpdateResultList()
    check(refreshes==1 and browse.arfSearchCalls==before, "Native completion repaints open menu controls without launching another search")
    rawset(favorites.menuButton,"IsMenuOpen",nil)
    rawset(favorites.menuButton,"GenerateMenu",nil)
    check(not favorites:ToggleSelection(777), "Unsaved IDs cannot be applied through Favorites")
    check(not favorites:ApplySelection({801,901},2) and browse.arfSearchCalls==before,
        "Invalid mixed-category requests are rejected atomically")
    check(not favorites:ApplySelection(nil,2), "Missing activity lists cannot accidentally search an entire category")
    selectNative(3,{901})
    root=build()
    find(find(root,"Remove a favorite"),"Molten Core").callback()
    check(not persisted.activities[901] and browse.ActivityDropdown.selectedValues[1]==901,
        "Removing a saved shortcut leaves its current native search selection unchanged")
    activities[802]=nil
    root=build()
    check(find(root,"Upper Blackrock Spire") and not find(root,"Upper Blackrock Spire").enabled,
        "Missing metadata retains the saved label and disables adding the activity")
    local other=addon.RestoreFavoriteActivities({activities={
        [1]={categoryID=2,name="Good"},[-1]={categoryID=2,name="Bad"},[2]={categoryID="2",name="Bad"},
        [3]={categoryID=2,name=""},[4]="bad",[5]={categoryID=2,name=string.rep("x",257)},
    }})
    local count=0; for _ in pairs(other.activities) do count=count+1 end
    check(count==1 and other.activities[1].name=="Good", "Saved entries validate IDs, categories, names and shapes")
    local large={activities={}}
    for id=1,130 do large.activities[id]={categoryID=2,name="Activity "..id} end
    large=addon.RestoreFavoriteActivities(large)
    count=0; for _ in pairs(large.activities) do count=count+1 end
    check(count==100, "Persisted storage is bounded to 100 favorites")
    AzerothRoleFinderFavorites=large
    activities[802]={shortName="UBRS",categoryID=2}
    selectNative(2,{801,802})
    check(not favorites.star.enabled and not favorites:ToggleCurrent(), "A batch that exceeds capacity is rejected atomically")
    check(not large.activities[801] and not large.activities[802], "Capacity failure leaves no partial batch saved")
    favorites:Remove(1); favorites:Remove(2)
    check(favorites:ToggleCurrent() and large.activities[801] and large.activities[802], "A batch fits exactly after sufficient room is freed")
    selectNative(2,{801,801,802})
    check(favorites:ToggleCurrent() and not large.activities[801] and not large.activities[802], "Repeated native IDs are deduplicated before batch removal")
    selectNative(2,{801,901})
    check(not favorites.star.enabled and not favorites:ToggleCurrent(), "Inconsistent cross-category native selections cannot be saved")
    selectNative(2,{801,999999})
    check(not favorites:ToggleCurrent(), "Unreadable native selections cannot create partial saved batches")
    local limits=addon.RestoreFavoriteActivities({activities={[math.huge]={categoryID=2,name="Bad"}}})
    check(not next(limits.activities), "Non-finite activity IDs are rejected")
    AzerothRoleFinderFavorites=addon.RestoreFavoriteActivities(nil)
    favorites:Refresh()
    check(not favorites.star.arfFavorite, "Clearing this character's saved list refreshes the star")
end
