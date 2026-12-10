local _, addon = ...
local function Now() return GetTime and GetTime() or 0 end
local function Display(text) return tostring(text or ""):gsub("|", "||") end

local function Label(parent, text, x, y, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(text)
    return label
end
local function Button(parent, text, width, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 24)
    button:SetText(text)
    button:SetScript("OnClick", callback)
    return button
end
local function Shell(name, title, width, height)
    local frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    frame:SetSize(width, height)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 24, insets = { left = 5, right = 5, top = 5, bottom = 5 } })
    frame:SetBackdropColor(0.025, 0.02, 0.015, 0.98)
    local heading = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOP", 0, -16)
    heading:SetText(title)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)
    close:SetScript("OnClick", function() frame:Hide() end)
    if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = name end
    frame:Hide()
    return frame
end
local function Box(parent, y, height, editable)
    local bg = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    bg:SetPoint("TOPLEFT", 16, y)
    bg:SetPoint("TOPRIGHT", -16, y)
    bg:SetHeight(height)
    bg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
    bg:SetBackdropColor(0.02, 0.02, 0.02, 0.9)
    bg:SetBackdropBorderColor(0.55, 0.43, 0.22, 1)
    local text
    if editable then
        text = CreateFrame("EditBox", nil, bg)
        text:SetAutoFocus(false)
        text:SetMultiLine(true)
        text:SetMaxLetters(255)
        text:SetFontObject("GameFontHighlightSmall")
    else text = bg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); text:SetWordWrap(true) end
    text:SetPoint("TOPLEFT", 8, -8)
    text:SetPoint("BOTTOMRIGHT", -8, 8)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    return text
end

function addon.AddQuickWhisperMenu(menu, getState)
    menu:CreateDivider()
    menu:CreateTitle("Quick Whisper")
    local option = menu:CreateCheckbox("Send whisper immediately", function() return getState().whisperImmediately == true end, function()
        getState().whisperImmediately = not getState().whisperImmediately
    end)
    option:SetTooltip(function(tooltip)
        tooltip:SetText("Send whisper immediately")
        tooltip:AddLine("On envelope click, send the prepared message immediately. Off by default. Groups with unclear activity or role always open a review.", 1, 0.82, 0, true)
    end)
    menu:CreateButton("Edit whisper messages...", function()
        if addon.quickWhisper then addon.quickWhisper:OpenEditor() end
    end)
end

function addon.AttachWhisperUI(controller)
    local browse, getState = controller.browse, controller.getState
    local tooltip, activeSurface
    local function HideTooltip(surface)
        if surface and surface ~= activeSurface then return end
        if tooltip then tooltip:Hide(); tooltip:ClearLines() end
        activeSurface = nil
    end
    local function ShowTooltip(surface)
        if not surface:IsVisible() or not surface.target then return end
        if not tooltip then tooltip = CreateFrame("GameTooltip", "AzerothRoleFinderWhisperTooltip", UIParent, "GameTooltipTemplate") end
        activeSurface = surface
        tooltip:SetOwner(surface, "ANCHOR_RIGHT")
        local record = controller.log:Get(surface.target, Now())
        if record then
            local age = math.max(0, math.floor(Now() - record.sentAt))
            tooltip:SetText("Whisper sent · " .. (age < 60 and age .. "s ago" or math.floor(age / 60) .. " min ago"))
            tooltip:AddLine(Display(record.message), 1, 1, 1, true)
            tooltip:AddLine("Clears 10 min after your last Quick Whisper.", 0.7, 0.7, 0.7, true)
        else
            tooltip:SetText("Quick Whisper")
            tooltip:AddLine(getState().whisperImmediately and "Click to send your prepared whisper immediately." or "Click to review a prepared whisper to this player.", 1, 0.82, 0, true)
        end
        tooltip:AddLine("Only messages sent through Quick Whisper are remembered.", 0.7, 0.7, 0.7, true)
        tooltip:Show()
    end
    local function NameBudget(row)
        local budget = type(row.NameMaxWidth) == "number" and row.NameMaxWidth or 200
        for _, key in ipairs({"DiscordIcon", "NewPlayerFriendlyIcon"}) do
            local icon = row[key]
            if (type(icon) == "table" or type(icon) == "userdata") and icon:IsShown() then
                local width = icon:GetWidth()
                if type(width) == "number" then budget = budget - width - 4 end
            end
        end
        for _, key in ipairs({"arfFriendBadge", "arfGuildBadge"}) do
            local badge = row[key]
            if badge and badge:IsShown() then budget = budget - 20 end
        end
        return budget
    end
    local function Chain(row, previous, solo)
        if solo then
            for _, key in ipairs({"arfFriendBadge", "arfGuildBadge"}) do
                local badge = row[key]
                if badge and badge:IsShown() then
                    badge:ClearAllPoints(); badge:SetPoint("LEFT", previous, "RIGHT", 4, 0); previous = badge
                end
            end
        end
        for _, key in ipairs(solo and {"DiscordIcon"} or {"DiscordIcon", "NewPlayerFriendlyIcon"}) do
            local icon = row[key]
            if type(icon) == "table" or type(icon) == "userdata" then
                icon:ClearAllPoints()
                icon:SetPoint("LEFT", previous, "RIGHT", 4, 0)
                if icon:IsShown() then previous = icon end
            end
        end
        if solo and (type(row.Level) == "table" or type(row.Level) == "userdata") then
            row.Level:ClearAllPoints()
            row.Level:SetPoint("BOTTOMLEFT", previous, "BOTTOMRIGHT", 4, 0)
        end
    end
    local function Update(row)
        local info = row.resultID and C_LFGList.GetSearchResultInfo(row.resultID)
        local name = row.Name
        local solo = info and info.numMembers == 1
        local eligible = info and type(info.numMembers) == "number" and info.numMembers >= 1 and not info.hasSelf
            and ((getState().mode == "groups" and not solo) or (getState().mode ~= "groups" and solo))
            and not info.isDelisted and addon.WhisperNameKey(info.leaderName)
            and (type(name) == "table" or type(name) == "userdata")
        if not eligible then
            if row.arfWhisperButton then
                HideTooltip(row.arfWhisperButton)
                row.arfWhisperButton.target, row.arfWhisperButton.resultID = nil, nil
                row.arfWhisperButton:Hide()
            end
            if row.arfWhisperResultID == row.resultID and info and type(info.numMembers) == "number" and info.numMembers >= 1
                and (type(name) == "table" or type(name) == "userdata") then
                name:SetWidth(0)
                local natural = name:GetWidth()
                if type(natural) == "number" then name:SetWidth(math.min(natural, math.max(1, NameBudget(row)))) end
                Chain(row, name, solo)
            end
            row.arfWhisperResultID = nil
            return
        end
        if not row.arfWhisperButton then
            local badge = CreateFrame("Button", nil, row, "BackdropTemplate")
            badge:SetSize(20, 18)
            badge:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8 })
            badge:SetBackdropColor(0.04, 0.03, 0.01, 1)
            badge:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
            badge.icon = badge:CreateTexture(nil, "ARTWORK")
            badge.icon:SetPoint("TOPLEFT", 2, -2)
            badge.icon:SetPoint("BOTTOMRIGHT", -2, 2)
            if not C_Texture or not C_Texture.GetAtlasInfo or C_Texture.GetAtlasInfo("communities-icon-invitemail") then badge.icon:SetAtlas("communities-icon-invitemail")
            else badge.icon:SetTexture("Interface\\Minimap\\Tracking\\Mailbox") end
            badge.check = badge:CreateTexture(nil, "OVERLAY")
            badge.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            badge.check:SetVertexColor(0.35, 1, 0.35)
            badge.check:SetSize(12, 12)
            badge.check:SetPoint("BOTTOMRIGHT", 4, -3)
            badge:SetScript("OnClick", function(self)
                HideTooltip()
                local ok, err = controller:Click(self.resultID)
                if not ok then print("Azeroth RoleFinder: " .. tostring(err)) end
            end)
            badge:SetScript("OnEnter", ShowTooltip)
            badge:SetScript("OnLeave", HideTooltip)
            badge:SetScript("OnHide", HideTooltip)
            row.arfWhisperButton = badge
        end
        local badge = row.arfWhisperButton
        if badge.resultID ~= row.resultID or badge.target ~= info.leaderName then HideTooltip(badge) end
        badge.target, badge.resultID = info.leaderName, row.resultID
        name:SetWidth(0)
        local natural = name:GetWidth()
        if type(natural) == "number" then name:SetWidth(math.min(natural, math.max(1, NameBudget(row) - 24))) end
        badge:ClearAllPoints()
        badge:SetPoint("LEFT", name, "RIGHT", 4, 0)
        row.arfWhisperResultID = row.resultID
        Chain(row, badge, solo)
        local record = controller.log:Get(badge.target, Now())
        local pending = controller.log.pending[addon.WhisperNameKey(badge.target)] ~= nil
        badge:SetEnabled(not pending)
        badge.check:SetShown(record ~= nil)
        badge.icon:SetVertexColor(record and 0.35 or 1, record and 1 or 0.82, record and 0.35 or 0.2)
        badge:SetBackdropBorderColor(record and 0.2 or 0.55, record and 0.8 or 0.43, 0.2, 1)
        badge:Show()
        if activeSurface == badge then ShowTooltip(badge) end
    end
    controller.UpdateRows = function()
        if browse:IsVisible() then browse.ScrollBox:ForEachFrame(Update) end
    end
    hooksecurefunc("LFGBrowseSearchEntry_Init", function(row) HideTooltip(); Update(row) end)
    hooksecurefunc("LFGBrowseSearchEntry_Update", Update)
    browse:HookScript("OnHide", function()
        HideTooltip()
        if controller.CloseWhisperUI then controller.CloseWhisperUI() end
    end)
    browse:HookScript("OnShow", controller.UpdateRows)

    function controller:OpenReview(context, message, reason)
        if not self.review then
            local review = Shell("AzerothRoleFinderWhisperReview", "Quick Whisper", 410, 280)
            review.recipient = Label(review, "", 16, -46)
            review.reason = Label(review, "", 16, -68, "GameFontHighlightSmall")
            review.reason:SetWidth(378)
            review.reason:SetWordWrap(true)
            review.edit = Box(review, -106, 64, true)
            review.edit:SetScript("OnEscapePressed", function() review:Hide() end)
            local privacy = Label(review, "Only Quick Whisper messages are remembered, for 10 minutes.", 16, -180, "GameFontDisableSmall")
            privacy:SetWidth(378); privacy:SetWordWrap(true)
            review.error = Label(review, "", 16, -210, "GameFontHighlightSmall")
            review.error:SetTextColor(1, 0.3, 0.3); review.error:SetWidth(378); review.error:SetWordWrap(true)
            review.send = Button(review, "Send", 80, function()
                local ok, err = self:Send(review.context, review.edit:GetText())
                if ok then review:Hide() else review.error:SetText(err) end
            end)
            review.send:SetPoint("BOTTOMRIGHT", -16, 16)
            local cancel = Button(review, "Cancel", 80, function() review:Hide() end)
            cancel:SetPoint("RIGHT", review.send, "LEFT", -8, 0)
            review:SetScript("OnHide", function()
                review.edit:ClearFocus(); review.edit:SetText(""); review.recipient:SetText(""); review.context = nil
            end)
            self.review = review
        end
        local review = self.review
        review.context = context
        review.recipient:SetText("To: " .. Display(context.target))
        review.reason:SetText(reason or "Review your message, then press Send.")
        review.error:SetText("")
        review.edit:SetText(message)
        review:Show()
    end

    function controller:OpenEditor(options)
        local touring = type(options) == "table" and options.tour == true
        local key = touring and "tourEditor" or "editor"
        local current = self[key]
        if current and current:IsShown() then
            if touring then current.ShowMode(options.mode); current.arfTourClose = options.onClose end
            current:Raise()
            return current
        end
        local selectedID
        if browse.selectionBehavior and browse.selectionBehavior.HasSelection and browse.selectionBehavior:HasSelection() then
            local selected = browse.selectionBehavior:GetSelectedElementData()[1]
            selectedID = selected and selected.data and selected.data.resultID
        end
        local contexts = {
            players = { mode = "players", kind = "player", example = true },
            groups = { mode = "groups", kind = "dungeon", activity = "Scholomance", role = "DPS", example = true },
        }
        if selectedID and not touring then
            for _, mode in ipairs({"players", "groups"}) do
                contexts[mode] = addon.GetWhisperContext(selectedID, browse, getState(), mode) or contexts[mode]
            end
        end
        if not self[key] then
            local editor = Shell(touring and "AzerothRoleFinderWhisperTour" or "AzerothRoleFinderWhisperEditor",
                touring and "Quick Whisper - Tour preview" or "Quick Whisper", 440, 440)
            editor.arfTour = touring
            editor.tabs = {}
            for index, mode in ipairs({"players", "groups"}) do
                local tabMode = mode
                local tab = Button(editor, mode == "players" and "Players — Invite players" or "Groups — Join a group", 200, function() editor.ShowMode(tabMode) end)
                tab:SetPoint("TOPLEFT", 16 + (index - 1) * 208, -40)
                tab.activeBorder = CreateFrame("Frame", nil, tab, "BackdropTemplate")
                tab.activeBorder:SetPoint("TOPLEFT", -1, 1); tab.activeBorder:SetPoint("BOTTOMRIGHT", 1, -1)
                tab.activeBorder:SetBackdrop({edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=8})
                tab.activeBorder:SetBackdropBorderColor(1,0.82,0,1)
                tab.activeBorder:EnableMouse(false)
                editor.tabs[mode] = tab
            end
            editor.description = Label(editor, "", 16, -72, "GameFontDisableSmall")
            Label(editor, "Suggested messages", 16, -94)
            editor.suggestions = {}
            for index, id in ipairs(addon.whisperSuggestionOrder) do
                local suggestionID = id
                local button = Button(editor, id:sub(1, 1):upper() .. id:sub(2), 126, function()
                    editor.selected = suggestionID
                    editor.edit:SetText(addon.WhisperSuggestion(suggestionID, editor.context))
                    editor.UpdatePreview()
                end)
                button:SetPoint("TOPLEFT", 16 + (index - 1) * 136, -112)
                editor.suggestions[id] = button
            end
            Label(editor, "Message template", 16, -146)
            editor.dirty = editor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            editor.dirty:SetPoint("TOPRIGHT", -16, -146)
            editor.dirty:SetTextColor(1,0.65,0)
            editor.edit = Box(editor, -166, 56, true)
            editor.edit:SetScript("OnEscapePressed", function() editor:Hide() end)
            editor.tokens = {}
            for index, token in ipairs({"{activity}", "{role}"}) do
                local placeholder = token
                local button = Button(editor, "+ " .. token, 126, function()
                    editor.edit:SetFocus(); editor.edit:Insert(placeholder); editor.UpdatePreview()
                end)
                button:SetPoint("TOPLEFT", 16 + (index - 1) * 136, -230)
                editor.tokens[index] = button
            end
            editor.plainTextNote = Label(editor, "Players messages use plain text without placeholders.", 16, -236, "GameFontDisableSmall")
            Label(editor, "Live preview", 16, -264)
            editor.preview = Box(editor, -285, 44, false)
            editor.contextLabel = Label(editor, "", 16, -336, "GameFontDisableSmall")
            Label(editor, "Save applies to both Players and Groups messages.", 16, -353, "GameFontDisableSmall")
            editor.error = Label(editor, "", 16, -371, "GameFontHighlightSmall")
            editor.error:SetTextColor(1, 0.3, 0.3); editor.error:SetWidth(408); editor.error:SetWordWrap(true)
            editor.CaptureDraft = function()
                if editor.loading or type(editor.drafts) ~= "table" or (editor.mode ~= "players" and editor.mode ~= "groups") then return end
                local draft = editor.drafts[editor.mode]
                draft.text, draft.selected = editor.edit:GetText(), editor.selected
            end
            editor.save = Button(editor, "Save", 76, function()
                if editor.arfTour then return end
                editor.CaptureDraft()
                local ok, err = self:SaveTemplates(editor.drafts)
                if ok then editor:Hide() else editor.error:SetText(err) end
            end)
            editor.save:SetPoint("BOTTOMRIGHT", -16, 16)
            local cancel = Button(editor, "Cancel", 80, function() editor:Hide() end)
            editor.cancel = cancel
            cancel:SetPoint("RIGHT", editor.save, "LEFT", -8, 0)
            editor.restore = Button(editor, "Restore default", 154, function()
                editor.selected = "simple"
                editor.edit:SetText(addon.WhisperSuggestion("simple", editor.context))
                editor.UpdatePreview()
            end)
            editor.restore:SetPoint("BOTTOMLEFT", 16, 16)
            editor.UpdatePreview = function()
                if editor.loading or type(editor.context) ~= "table" then return end
                editor.CaptureDraft()
                local text = editor.edit:GetText()
                local preview, reason = addon.RenderWhisper(text, editor.context)
                editor.preview:SetText(Display(preview or "Preview unavailable: " .. (reason or "Check the template.")))
                local problem, dirty
                for _, mode in ipairs({"players", "groups"}) do
                    local draft = editor.drafts[mode]
                    local valid, err = addon.ValidateWhisperTemplate(draft.text, mode)
                    if not valid then problem = problem or (mode == "players" and "Players: " or "Groups: ") .. err end
                    if draft.text ~= draft.originalText or draft.selected ~= draft.originalSelection then dirty = true end
                end
                editor.error:SetText(problem or "")
                editor.dirty:SetText(editor.arfTour and "Demo only - nothing is saved" or dirty and "Unsaved changes" or "")
                editor.save:SetEnabled(not editor.arfTour and not problem and dirty == true)
                for id, button in pairs(editor.suggestions) do
                    local selected = editor.selected == id and text == addon.WhisperSuggestion(id, editor.context)
                    button:SetText((selected and "|cffffd100" or "|cffffffff") .. id:sub(1, 1):upper() .. id:sub(2) .. "|r")
                end
            end
            editor.ShowMode = function(mode)
                if editor.context then editor.CaptureDraft() end
                local draft = editor.drafts[mode]
                editor.loading = true
                editor.mode, editor.context, editor.selected = mode, draft.context, draft.selected
                editor.edit:SetText(draft.text)
                editor.loading = false
                editor.description:SetText(mode == "players" and "Invite individual players to your group." or "Ask to join an existing group.")
                editor.restore:SetText(mode == "players" and "Restore Players default" or "Restore Groups default")
                editor.plainTextNote:SetShown(mode == "players")
                for _, button in ipairs(editor.tokens) do button:SetShown(mode == "groups") end
                editor.contextLabel:SetText(mode == "players" and "Preview: plain-text player invitation." or draft.context.example and "Example: Scholomance · DPS" or "Preview uses the selected dungeon or area.")
                for tabMode, tab in pairs(editor.tabs) do
                    local selected = tabMode == mode
                    tab:SetText((selected and "|cffffd100" or "|cffffffff") .. (tabMode == "players" and "Players — Invite players" or "Groups — Join a group") .. "|r")
                    tab.activeBorder:SetShown(selected)
                end
                editor.UpdatePreview()
            end
            editor.edit:SetScript("OnTextChanged", function() editor.UpdatePreview() end)
            editor:SetScript("OnHide", function()
                editor.edit:ClearFocus(); editor.context, editor.mode, editor.drafts = nil, nil, nil
                editor.edit:SetText(""); editor.preview:SetText("")
                if editor.arfTour and type(editor.arfTourClose) == "function" then editor.arfTourClose() end
            end)
            self[key] = editor
        end
        local editor = self[key]
        editor.arfTourClose = touring and options.onClose or nil
        editor.drafts = {}
        for _, mode in ipairs({"players", "groups"}) do
            local profile, context = touring and {suggestion="simple"} or self.settings[mode], contexts[mode]
            local text = touring and addon.WhisperSuggestion("simple", context) or self:Template(context)
            editor.drafts[mode] = { text = text, selected = profile.suggestion or false, context = context,
                originalText = text, originalSelection = profile.suggestion or false }
        end
        editor.ShowMode(touring and options.mode or getState().mode == "groups" and "groups" or "players")
        editor:Show()
        return editor
    end
    controller.CloseWhisperUI = function()
        HideTooltip()
        if controller.review then controller.review:Hide() end
        if controller.editor then controller.editor:Hide() end
        if controller.tourEditor then controller.tourEditor:Hide() end
    end
    controller:Refresh()
end
