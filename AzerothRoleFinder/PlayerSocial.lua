local _, addon = ...

-- Counts refer to any member of a group. Only a solo listing identifies the
-- player unambiguously, so never decorate a group leader from these counts.
function addon.GetListingSocial(resultID)
    local info = resultID and C_LFGList.GetSearchResultInfo(resultID)
    if not info or info.numMembers ~= 1 or info.hasSelf then return false, false end
    local sample = addon.GetDemoCase and addon.GetDemoCase(resultID)
    if sample then return sample.friend, sample.guild, info.isDelisted == true end
    local function Positive(value) return type(value) == "number" and value > 0 end
    return Positive(info.numCharFriends) or Positive(info.numBNetFriends),
        Positive(info.numGuildMates), info.isDelisted == true
end

function addon.SetupPlayerSocial(browse)
    local tooltip, activeSurface
    local function HideTooltip(surface)
        if not surface or activeSurface == surface then
            if tooltip then tooltip:Hide() end
            activeSurface = nil
        end
    end
    local function ShowTooltip(surface)
        if not surface:IsShown() then return end
        if not tooltip then
            tooltip = CreateFrame("GameTooltip", "AzerothRoleFinderSocialTooltip", UIParent, "GameTooltipTemplate")
        end
        activeSurface = surface
        tooltip:SetOwner(surface, "ANCHOR_RIGHT")
        tooltip:SetText(surface.title .. (surface.isDemo and " [DEMO]" or ""))
        tooltip:AddLine(surface.description, 1, 1, 1, true)
        if surface.isDemo then tooltip:AddLine("Example only. This is not a real player relationship.", 1, 0.65, 0, true) end
        tooltip:Show()
    end
    local function CreateBadge(row, title, description, atlas, fallback, r, g, b)
        local badge = CreateFrame("Frame", nil, row)
        badge:SetSize(16, 16)
        badge:SetMouseClickEnabled(false)
        badge:SetMouseMotionEnabled(true)
        badge.title, badge.description = title, description
        badge.icon = badge:CreateTexture(nil, "ARTWORK")
        badge.icon:SetAllPoints()
        if not C_Texture or not C_Texture.GetAtlasInfo or C_Texture.GetAtlasInfo(atlas) then
            badge.icon:SetAtlas(atlas)
        else
            badge.icon:SetTexture(fallback)
        end
        badge.icon:SetVertexColor(r, g, b)
        badge:SetScript("OnEnter", ShowTooltip)
        badge:SetScript("OnLeave", HideTooltip)
        badge:SetScript("OnHide", HideTooltip)
        badge:Hide()
        return badge
    end
    local function Update(row)
        if not row.Name or not row.Level then return end
        local friend, guild, delisted = addon.GetListingSocial(row.resultID)
        if (friend or guild) and not row.arfFriendBadge then
            row.arfFriendBadge = CreateBadge(row, "Friend", "On your character or Battle.net friends list.",
                "groupfinder-icon-friend", "Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon", 0.4, 0.85, 1)
            row.arfGuildBadge = CreateBadge(row, "Guild member", "Same guild as you.",
                "hud-microbutton-Guild-Banner", "Interface\\Icons\\INV_Shirt_GuildTabard_01", 0.4, 1, 0.4)
        end
        if not row.arfFriendBadge then return end
        row.arfFriendBadge.isDemo = addon.demoMode == true
        row.arfGuildBadge.isDemo = addon.demoMode == true
        row.arfFriendBadge:SetShown(friend)
        row.arfGuildBadge:SetShown(guild)
        local count = (friend and 1 or 0) + (guild and 1 or 0)
        -- Blizzard resets the name width each row update. Reserve badge space
        -- from that same maximum, so long names truncate instead of moving the
        -- level/class/zone cluster off the row. This is safe on repeated updates.
        local maxWidth = row.NameMaxWidth or 200
        if row.DiscordIcon and row.DiscordIcon:IsShown() then
            maxWidth = maxWidth - row.DiscordIcon:GetWidth() - 4
        end
        if row.NewPlayerFriendlyIcon and row.NewPlayerFriendlyIcon:IsShown() then
            maxWidth = maxWidth - row.NewPlayerFriendlyIcon:GetWidth() - 1
        end
        row.Name:SetWidth(0)
        local naturalWidth = row.Name:GetWidth()
        if type(naturalWidth) == "number" then
            row.Name:SetWidth(math.min(naturalWidth, math.max(1, maxWidth - count * 20)))
        end
        local previous = row.Name
        for _, badge in ipairs({row.arfFriendBadge, row.arfGuildBadge}) do
            if badge:IsShown() then
                badge:ClearAllPoints()
                badge:SetPoint("LEFT", previous, "RIGHT", 4, 0)
                badge.icon:SetDesaturated(delisted)
                badge:SetAlpha(delisted and 0.35 or 1)
                previous = badge
            end
        end
        -- Discord sits between the social badges and the native level label.
        -- Restore its normal anchor when a recycled row no longer has badges.
        if row.DiscordIcon then
            row.DiscordIcon:ClearAllPoints()
            row.DiscordIcon:SetPoint("LEFT", previous, "RIGHT", 4, 0)
            if row.DiscordIcon:IsShown() then previous = row.DiscordIcon end
        end
        row.Level:ClearAllPoints()
        row.Level:SetPoint("BOTTOMLEFT", previous, "BOTTOMRIGHT", 4, 0)
        if activeSurface and activeSurface:GetParent() == row then
            if friend or guild then ShowTooltip(activeSurface) else HideTooltip() end
        end
    end
    hooksecurefunc("LFGBrowseSearchEntry_Init", function(row) HideTooltip(); Update(row) end)
    hooksecurefunc("LFGBrowseSearchEntry_Update", Update)
    addon.RefreshSocialRows = function()
        HideTooltip()
        if browse:IsVisible() then browse.ScrollBox:ForEachFrame(Update) end
    end
    browse:HookScript("OnHide", function() HideTooltip() end)
    if browse:IsVisible() then browse.ScrollBox:ForEachFrame(Update) end
    -- Read only Blizzard's existing listing data. No roster scans, polling,
    -- extra server searches, provider replacement, or protected menu hooks.
end
