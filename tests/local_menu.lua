return function(check,addon)
    local create=CreateFrame
    local oldMenu,oldUtil=Menu,MenuUtil
    local forbidden=setmetatable({},{__index=function() error("Private menus must not use Blizzard_Menu") end})
    Menu,MenuUtil=forbidden,forbidden
    CreateFrame=function(kind,name,parent,template)
        assert(kind~="DropdownButton" and template~="LFGOptionsButton", "Private menu cannot create a native dropdown intrinsic")
        return create(kind,name,parent,template)
    end
    local checked,toggles,actions=false,0,0
    local button=addon.CreateLocalMenuButton(UIParent,"UIPanelButtonTemplate")
    button:SetupMenu(function(_,root)
        root:SetScrollMode(120)
        root:CreateTitle("Private settings")
        root:CreateDivider()
        root:CreateCheckbox("Option",function() return checked end,function() checked=not checked;toggles=toggles+1 end)
        local disabled=root:CreateButton("Disabled",function() error("Disabled action cannot execute") end)
        disabled:SetEnabled(false)
        local child=root:CreateButton("Manage")
        child:CreateButton("Action",function()
            check(not button:IsMenuOpen(), "A normal action closes its menu before opening another window")
            actions=actions+1
        end)
        for i=1,20 do root:CreateTitle("Extra row "..i) end
    end)
    button:OpenMenu()
    local menu=button.localMenu
    check(button:IsMenuOpen() and menu.frame.shown, "Private menu opens independently from Blizzard_Menu")
    check(menu.frame.height==156 and menu.content.height>menu.frame.height, "Long private menus use a bounded scroll viewport")
    check(not menu.rows[3].check.shown and not menu.rows[4].enabled, "Checkbox and disabled item render their actual state")
    menu.rows[1].scripts.OnClick()
    menu.rows[4].scripts.OnClick()
    check(actions==0 and button:IsMenuOpen(), "Inert title and disabled item cannot execute actions or dismiss the menu")
    local scroll=55
    menu.scroll.GetVerticalScroll=function() return scroll end
    menu.scroll.SetVerticalScroll=function(_,value) scroll=value end
    menu.rows[3].scripts.OnClick()
    check(checked and toggles==1 and menu.rows[3].check.shown and button:IsMenuOpen(), "Checkbox changes once and remains open with updated checkmark")
    check(scroll==55, "Checkbox refresh preserves scroll instead of jumping to the top")
    menu.rows[5].scripts.OnClick()
    check(menu.rows[1].label.text=="< Back" and menu.rows[2].label.text=="Action", "Manage submenu opens on private rows")
    menu.rows[1].scripts.OnClick()
    check(menu.rows[1].label.text=="Private settings", "Back returns to the previous private menu")
    menu.rows[5].scripts.OnClick()
    menu.rows[2].scripts.OnClick()
    check(actions==1 and not menu.frame.shown, "Submenu action executes once after closing")
    button:OpenMenu()
    menu.frame.IsMouseOver=function() return true end
    menu.frame.scripts.OnEvent()
    check(button:IsMenuOpen(), "Clicks inside the private menu do not close it prematurely")
    menu.frame.IsMouseOver=function() return false end
    button.IsMouseOver=function() return false end
    menu.frame.scripts.OnEvent()
    check(not button:IsMenuOpen(), "Outside click dismisses the private menu")
    button:OpenMenu()
    button.scripts.OnHide(button)
    check(not button:IsMenuOpen(), "Hiding the owner closes its private menu")
    button:OpenMenu()
    local second=addon.CreateLocalMenuButton(UIParent)
    second:SetupMenu(function(_,root) root:CreateTitle("Second") end)
    second:OpenMenu()
    check(second:IsMenuOpen() and not button:IsMenuOpen() and not menu.frame.shown, "Only one addon menu is open at a time")
    second:CloseMenu()
    CreateFrame,Menu,MenuUtil=create,oldMenu,oldUtil
end
