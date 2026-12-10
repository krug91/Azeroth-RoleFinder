local _, addon = ...

-- Only explicit welcome actions persist. Merely closing the browser keeps it unseen.
function addon.SetupOnboarding(browse, panel, modes, settings, collapse, getState, forceExpand)
    local controller = { active = false, welcome = false, step = 0 }
    addon.onboarding = controller
    local popup = CreateFrame("Frame", "AzerothRoleFinderTour", browse, "BackdropTemplate")
    controller.frame = popup
    popup:SetSize(360, 208)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetPoint("TOP", panel, "BOTTOM", 0, -8)
    popup:SetClampedToScreen(true)
    popup:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
        insets = {left = 4, right = 4, top = 4, bottom = 4}})
    popup:SetBackdropColor(0.035, 0.025, 0.015, 0.98)
    popup:SetBackdropBorderColor(1, 0.82, 0, 1)
    popup:EnableMouse(true)
    local title = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -18)
    title:SetPoint("TOPRIGHT", -30, -18)
    title:SetJustifyH("LEFT")
    local body = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    body:SetPoint("TOPLEFT", 16, -50)
    body:SetPoint("TOPRIGHT", -16, -50)
    body:SetJustifyH("LEFT")
    body:SetWordWrap(true)
    local highlight = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    controller.highlight = highlight
    highlight:SetBackdrop({edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12})
    highlight:SetBackdropBorderColor(1, 0.82, 0, 1)
    highlight:EnableMouse(false)
    local function button(text, width, x)
        local control = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
        control:SetSize(width, 24)
        control:SetPoint("BOTTOMLEFT", x, 14)
        control:SetText(text)
        return control
    end
    local back = button("Back", 72, 16)
    local skip = button("Skip", 72, 104)
    local nextButton = button("Next", 100, 244)
    local close = CreateFrame("Button", nil, popup, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    controller.back, controller.skip, controller.nextButton, controller.close = back, skip, nextButton, close
    if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = "AzerothRoleFinderTour" end
    local function Seen()
        if type(AzerothRoleFinderOnboarding) ~= "table" then AzerothRoleFinderOnboarding = {} end
        AzerothRoleFinderOnboarding.seen = true
    end
    function controller:RefreshStep()
        if not self.active then return end
        local groups = getState().mode == "groups"
        local heading, text
        local whisper = addon.quickWhisper
        local editor
        if self.step >= 5 and self.step <= 7 and whisper then
            editor = whisper:OpenEditor({tour=true, mode=self.step == 5 and "players" or "groups", onClose=function()
                if self.active and self.step >= 5 and self.step <= 7 then self:Stop() end
            end})
            if editor then
                editor:ClearAllPoints()
                editor:SetPoint("CENTER", UIParent, "CENTER", -186, 0)
                popup:ClearAllPoints()
                popup:SetPoint("LEFT", editor, "RIGHT", 8, 0)
            end
        else
            if whisper and whisper.tourEditor then whisper.tourEditor:Hide() end
            popup:ClearAllPoints()
            popup:SetPoint("TOP", panel, "BOTTOM", 0, -8)
        end
        highlight:SetParent(editor or panel)
        highlight:SetFrameStrata(editor and "FULLSCREEN_DIALOG" or "DIALOG")
        highlight:ClearAllPoints()
        if self.step == 1 then
            heading = "1 / 8 - Players and Groups"
            text = "Use Players to recruit individual players. Use Groups to find a group to join. Each mode keeps its own filters."
            highlight:SetPoint("TOPLEFT", modes.players, "TOPLEFT", -3, 3)
            highlight:SetPoint("BOTTOMRIGHT", modes.groups, "BOTTOMRIGHT", 3, -3)
        elseif self.step == 2 then
            heading = "2 / 8 - Your filters"
            text = groups and "Needs matches any selected role with an open position. The class icon excludes groups containing your class. Styles filters playstyle."
                or "Choose multiple classes and roles. Any selected class and any selected role can match. Right-click a class to exclude it. Styles filters playstyle."
            highlight:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -59)
            highlight:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 33)
        elseif self.step == 3 then
            heading = "3 / 8 - Collapse and Pause"
            text = "The - button collapses the card while filters stay active. In the gear menu, Pause filters shows every listing in this mode and keeps your choices. Resume reapplies them."
            highlight:SetPoint("TOPLEFT", settings, "TOPLEFT", -4, 4)
            highlight:SetPoint("BOTTOMRIGHT", collapse, "BOTTOMRIGHT", 4, -4)
        elseif self.step == 4 then
            heading = "4 / 8 - Open Quick Whisper"
            text = "To open this editor yourself:\n\n|cffffd100Addon gear > Edit whisper messages...|r\n\nChoose Open preview to try a safe example. Nothing is saved or sent."
            highlight:SetPoint("TOPLEFT", settings, "TOPLEFT", -4, 4)
            highlight:SetPoint("BOTTOMRIGHT", settings, "BOTTOMRIGHT", 4, -4)
            popup:ClearAllPoints()
            popup:SetPoint("TOPLEFT", settings, "BOTTOMLEFT", -12, -8)
        elseif self.step == 5 then
            heading = "5 / 8 - Invite players"
            text = "|cffffd100Open anytime: gear > Edit whisper messages...|r\n\nPlayers has its own plain-text invitation. Try Simple, Friendly or Short and check Live preview. These temporary examples are not saved or sent."
            if editor then
                highlight:SetPoint("TOPLEFT", editor.tabs.players, "TOPLEFT", -3, 3)
                highlight:SetPoint("BOTTOMRIGHT", editor.tabs.players, "BOTTOMRIGHT", 3, -3)
            end
        elseif self.step == 6 then
            heading = "6 / 8 - Join a group"
            text = "The Groups tab keeps a separate message. {activity} inserts the dungeon or area and {role} inserts your selected Needs roles. Try the suggestion buttons and check Live preview. Multiple roles use all your selected roles."
            if editor then
                highlight:SetPoint("TOPLEFT", editor.tabs.groups, "TOPLEFT", -3, 3)
                highlight:SetPoint("BOTTOMRIGHT", editor.tabs.groups, "BOTTOMRIGHT", 3, -3)
            end
        elseif self.step == 7 then
            heading = "7 / 8 - Save and send"
            text = "Normally Save saves BOTH tabs; Cancel discards both drafts. Save is disabled in this demo. In the list, a gold envelope opens your message for review. Green means a confirmed send within 10 minutes. Next closes this preview without saving."
            if editor then
                highlight:SetPoint("TOPLEFT", editor.save, "TOPLEFT", -3, 3)
                highlight:SetPoint("BOTTOMRIGHT", editor.save, "BOTTOMRIGHT", 3, -3)
            end
        end
        if self.step == 8 then
            highlight:SetParent(browse)
            heading = "8 / 8 - Favorite activities"
            text = "Select activities in Blizzard's dropdown and click the star to save them for this character. In Favorites, check or uncheck activities to apply them immediately. Uncheck the last one to show all activities in the category. Dungeons and raids use separate categories. The tour saves nothing automatically."
            local favorites = addon.favoriteActivities
            if favorites then
                highlight:SetPoint("TOPLEFT", favorites.star, "TOPLEFT", -3, 3)
                highlight:SetPoint("BOTTOMRIGHT", favorites.menuButton, "BOTTOMRIGHT", 3, -3)
            else
                text = "Favorite activities shortcuts appear beside Blizzard's activity dropdown on supported LFG layouts. Save activities for this character; check or uncheck your favorites to apply them immediately."
                highlight:SetPoint("TOPLEFT", settings, "TOPLEFT", -4, 4)
                highlight:SetPoint("BOTTOMRIGHT", settings, "BOTTOMRIGHT", 4, -4)
            end
        end
        title:SetText(heading)
        body:SetText(text)
        back:SetEnabled(self.step > 1)
        back:Show()
        skip:Show()
        nextButton:SetText(self.step == 8 and "Done" or self.step == 4 and "Open preview" or "Next")
        highlight:Show()
    end
    function controller:Stop()
        local wasActive = self.active
        self.active, self.welcome, self.step = false, false, 0
        highlight:Hide()
        popup:Hide()
        if addon.quickWhisper and addon.quickWhisper.tourEditor then addon.quickWhisper.tourEditor:Hide() end
        if wasActive then forceExpand(false) end
    end
    function controller:Start()
        if not browse:IsShown() then return end
        Seen()
        self.welcome, self.active, self.step = false, true, 1
        forceExpand(true)
        popup:Show()
        self:RefreshStep()
    end
    function controller:MaybeWelcome()
        if not browse:IsShown() or self.active or self.welcome then return end
        if type(AzerothRoleFinderOnboarding) == "table" and AzerothRoleFinderOnboarding.seen == true then return end
        popup:ClearAllPoints()
        popup:SetPoint("TOP", panel, "BOTTOM", 0, -8)
        self.welcome = true
        title:SetText("Welcome to Azeroth RoleFinder!")
        body:SetText("Take a quick tour of your filters and Quick Whisper. You can replay it anytime from the gear menu.")
        back:Hide()
        skip:Show()
        nextButton:SetText("Start tour")
        highlight:Hide()
        popup:Show()
    end
    back:SetScript("OnClick", function()
        if controller.active and controller.step > 1 then controller.step = controller.step - 1; controller:RefreshStep() end
    end)
    nextButton:SetScript("OnClick", function()
        if controller.welcome then controller:Start()
        elseif controller.active and controller.step < 8 then controller.step = controller.step + 1; controller:RefreshStep()
        else controller:Stop() end
    end)
    local function Dismiss() Seen(); controller:Stop() end
    skip:SetScript("OnClick", Dismiss)
    close:SetScript("OnClick", Dismiss)
    popup:SetScript("OnHide", function()
        -- Escape also dismisses the welcome. Browser hide does not mark it seen.
        if controller.welcome and browse:IsShown() then Seen() end
        if controller.active or controller.welcome then controller:Stop() end
    end)
    popup:Hide()
    highlight:Hide()
    return controller
end
