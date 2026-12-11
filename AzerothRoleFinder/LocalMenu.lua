local _, addon = ...

-- Standalone addon menus: no Blizzard_Menu descriptions, pooled menu frames,
-- native dropdown mixins, or changes to Blizzard's own menu controls.
local active
local panelCount=0
local function Description()
    local node = {entries={}, enabled=true}
    function node:SetScrollMode(height) self.scrollHeight=height end
    function node:SetEnabled(enabled) self.enabled=enabled end
    function node:SetTooltip(callback) self.tooltip=callback end
    function node:SetSelectionIgnored() end
    function node:SetResponse(response) self.response=response end
    function node:CreateTitle(text)
        self.entries[#self.entries+1]={kind="title", text=text, title=text}
    end
    function node:CreateDivider() self.entries[#self.entries+1]={kind="divider",divider=true} end
    function node:CreateButton(text, callback)
        local child=Description()
        child.kind,child.text,child.callback="button",text,callback
        self.entries[#self.entries+1]=child
        return child
    end
    function node:CreateCheckbox(text, selected, callback)
        local child=self:CreateButton(text,callback)
        child.kind,child.selected="checkbox",selected
        child.isSelected,child.toggle=selected,callback
        return child
    end
    return node
end

local function Close()
    if not active then return end
    local menu=active
    active=nil
    menu.frame:Hide()
    GameTooltip:Hide()
end

local function NewPanel(owner)
    local menu={owner=owner, rows={}}
    panelCount=panelCount+1
    local name="AzerothRoleFinderLocalMenu" .. panelCount
    local frame=CreateFrame("Frame",name,UIParent,"BackdropTemplate")
    if type(UISpecialFrames)=="table" then UISpecialFrames[#UISpecialFrames+1]=name end
    menu.frame=frame
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=16,
        insets={left=4,right=4,top=4,bottom=4}})
    frame:SetBackdropBorderColor(0.7,0.55,0.25,1)
    frame:SetWidth(330)
    local close=CreateFrame("Button",nil,frame,"UIPanelCloseButton")
    close:SetPoint("TOPRIGHT",2,2)
    close:SetScript("OnClick",Close)
    local scroll=CreateFrame("ScrollFrame",nil,frame,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",12,-24)
    scroll:SetPoint("BOTTOMRIGHT",-30,12)
    local content=CreateFrame("Frame",nil,scroll)
    content:SetWidth(280)
    scroll:SetScrollChild(content)
    menu.scroll,menu.content=scroll,content
    frame:RegisterEvent("GLOBAL_MOUSE_DOWN")
    frame:SetScript("OnEvent",function()
        if active==menu and not frame:IsMouseOver() and not owner:IsMouseOver() then Close() end
    end)
    frame:SetScript("OnHide",function()
        if active==menu then active=nil end
        GameTooltip:Hide()
    end)
    frame:Hide()
    return menu
end

local function Render(menu, resetScroll)
    local node=menu.current
    local data={}
    if node~=menu.root then
        data[#data+1]={kind="back",text="< Back",enabled=true}
    end
    for _, entry in ipairs(node.entries) do data[#data+1]=entry end
    local offset=not resetScroll and menu.scroll:GetVerticalScroll() or 0
    offset=type(offset)=="number" and offset or 0
    local y=0
    for index,entry in ipairs(data) do
        local row=menu.rows[index]
        if not row then
            row=CreateFrame("Button",nil,menu.content)
            row:SetWidth(280)
            row.label=row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
            row.label:SetJustifyH("LEFT")
            row.label:SetWordWrap(false)
            row.label:SetPoint("RIGHT",-12,0)
            row.box=row:CreateTexture(nil,"BACKGROUND")
            row.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
            row.box:SetSize(20,20)
            row.box:SetPoint("LEFT",0,0)
            row.check=row:CreateTexture(nil,"ARTWORK")
            row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            row.check:SetSize(20,20)
            row.check:SetPoint("LEFT",0,0)
            row.line=row:CreateTexture(nil,"ARTWORK")
            row.line:SetTexture("Interface\\Buttons\\WHITE8X8")
            row.line:SetVertexColor(0.5,0.4,0.2,0.7)
            row.line:SetHeight(1)
            row.line:SetPoint("LEFT",0,0)
            row.line:SetPoint("RIGHT",0,0)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
            menu.rows[index]=row
        end
        local height=entry.kind=="divider" and 10 or 24
        row:SetPoint("TOPLEFT",0,-y)
        row:SetHeight(height)
        y=y+height
        local interactive=entry.kind~="title" and entry.kind~="divider"
        local enabled=interactive and entry.enabled~=false
        row:SetEnabled(enabled)
        row:SetMotionScriptsWhileDisabled(true)
        local text=entry.text or ""
        if entry.kind=="button" and #entry.entries>0 then text=text .. "  >" end
        row.label:SetText(text)
        row.label:SetPoint("LEFT",entry.kind=="checkbox" and 22 or 2,0)
        if entry.kind=="title" then row.label:SetTextColor(1,0.82,0)
        elseif enabled then row.label:SetTextColor(1,1,1)
        else row.label:SetTextColor(0.5,0.5,0.5) end
        row.label:SetShown(entry.kind~="divider")
        row.line:SetShown(entry.kind=="divider")
        row.box:SetShown(entry.kind=="checkbox")
        row.box:SetAlpha(enabled and 1 or 0.5)
        row.check:SetShown(entry.kind=="checkbox" and entry.selected and entry.selected()==true or false)
        row:SetScript("OnClick",function()
            if not interactive or entry.enabled==false then return end
            if entry.kind=="back" then
                table.remove(menu.path)
                menu.current=menu.path[#menu.path]
                Render(menu,true)
            elseif #entry.entries>0 then
                menu.path[#menu.path+1]=entry
                menu.current=entry
                Render(menu,true)
            elseif entry.kind=="checkbox" then
                if entry.callback then entry.callback() end
                if active==menu then menu.owner:GenerateMenu() end
            elseif entry.response==2 then
                if entry.callback then entry.callback() end
                if active==menu then menu.owner:GenerateMenu() end
            else
                Close()
                if entry.callback then entry.callback() end
            end
        end)
        row:SetScript("OnEnter",function()
            if entry.tooltip then
                GameTooltip:SetOwner(row,"ANCHOR_RIGHT")
                entry.tooltip(GameTooltip)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave",function() GameTooltip:Hide() end)
        row:Show()
    end
    for index=#data+1,#menu.rows do menu.rows[index]:Hide() end
    menu.content:SetHeight(math.max(y,1))
    local height=math.min(y,node.scrollHeight or menu.root.scrollHeight or 360)+36
    menu.frame:SetHeight(math.max(height,70))
    menu.scroll:SetVerticalScroll(math.min(offset,math.max(0,y-(height-36))))
end

function addon.CreateLocalMenuButton(parent, template)
    local button=CreateFrame("Button",nil,parent,template)
    function button:SetupMenu(generator)
        self.menuGenerator=generator
        self.menu=Description()
        generator(self,self.menu)
    end
    function button:EnableRegenerateOnResponse() end
    function button:IsMenuOpen() return active~=nil and active.owner==self end
    function button:CloseMenu() if self:IsMenuOpen() then Close() end end
    function button:GenerateMenu()
        if not self.menuGenerator then return end
        local root=Description()
        self.menuGenerator(self,root)
        self.menu=root
        if type(self.localMenu)~="table" then self.localMenu=NewPanel(self) end
        local menu=self.localMenu
        menu.root,menu.current,menu.path=root,root,{root}
        Render(menu,false)
    end
    function button:OpenMenu()
        Close()
        self:GenerateMenu()
        if not self.localMenu then return end
        local menu=self.localMenu
        active=menu
        menu.frame:ClearAllPoints()
        menu.frame:SetPoint("TOPLEFT",self,"BOTTOMLEFT",0,-3)
        menu.scroll:SetVerticalScroll(0)
        menu.frame:Show()
    end
    button:SetScript("OnClick",function()
        if button:IsMenuOpen() then Close() else button:OpenMenu() end
    end)
    button:HookScript("OnHide",function() button:CloseMenu() end)
    return button
end
