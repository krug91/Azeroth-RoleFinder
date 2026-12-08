local _, addon = ...

function addon.SameArea(area, ownArea)
    local function Normalize(text)
        return type(text) == "string" and text:match("^%s*(.-)%s*$"):lower() or ""
    end
    local first, second = Normalize(area), Normalize(ownArea)
    return first ~= "" and first == second
end

function addon.GetListingArea(resultID)
    local info = C_LFGList.GetSearchResultInfo(resultID)
    if not info or info.numMembers ~= 1 then return nil end
    local player = C_LFGList.GetSearchResultPlayerInfo(resultID, 1)
    local area = player and player.areaName
    if type(area) ~= "string" or area == "" then return nil end
    return area, info.isDelisted
end

function addon.SetupPlayerArea(browse)
    local tooltip, activeSurface
    local function OwnArea()
        return (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText())
    end
    local function HideTooltip(surface)
        if not surface or activeSurface == surface then
            if tooltip then tooltip:Hide() end
            activeSurface = nil
        end
    end
    local function ShowTooltip(surface)
        if not surface.areaName then return end
        if not tooltip then
            tooltip = CreateFrame("GameTooltip", "AzerothRoleFinderAreaTooltip", UIParent, "GameTooltipTemplate")
        end
        activeSurface = surface
        tooltip:SetOwner(surface, "ANCHOR_RIGHT")
        tooltip:SetText(surface.areaName)
        if addon.SameArea(surface.areaName, OwnArea()) then
            tooltip:AddLine("Same zone as you", 0.4, 1, 0.4)
        else
            tooltip:AddLine("Different zone", 0.4, 0.8, 1)
        end
        tooltip:AddLine("Last area reported by LFG. This does not indicate distance to the dungeon.", 0.8, 0.8, 0.8, true)
        tooltip:Show()
    end
    local function Clear(row)
        if row.arfZoneText then row.arfZoneText:Hide() end
        if row.arfZoneHit then
            row.arfZoneHit.areaName = nil
            row.arfZoneHit:Hide()
            HideTooltip(row.arfZoneHit)
        end
    end
    local function Update(row)
        if not row.resultID then
            Clear(row)
            return
        end
        local area, delisted = addon.GetListingArea(row.resultID)
        if not area then
            Clear(row)
            return
        end
        if not row.arfZoneText then
            row.arfZoneText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.arfZoneText:SetPoint("TOPRIGHT", -12, -12)
            row.arfZoneText:SetJustifyH("RIGHT")
            row.arfZoneText:SetWordWrap(false)
            row.arfZoneText:SetMaxLines(1)
            row.arfZoneHit = CreateFrame("Frame", nil, row)
            row.arfZoneHit:SetAllPoints(row.arfZoneText)
            row.arfZoneHit:SetMouseClickEnabled(false)
            row.arfZoneHit:SetMouseMotionEnabled(true)
            row.arfZoneHit:SetScript("OnEnter", ShowTooltip)
            row.arfZoneHit:SetScript("OnLeave", HideTooltip)
            row.arfZoneHit:SetScript("OnHide", HideTooltip)
        end
        -- Reserve space after the complete name / level / class cluster instead
        -- of painting a long zone over it. Only measure on ordinary row updates.
        local width = 170
        local right = row:GetRight()
        if type(right) == "number" then
            for _, key in ipairs({"Name", "arfFriendBadge", "arfGuildBadge", "Level", "ClassIcon", "NewPlayerFriendlyIcon", "DiscordIcon"}) do
                local item = row[key]
                if (type(item) == "table" or type(item) == "userdata") and item.GetRight and item:IsShown() then
                    local edge = item:GetRight()
                    if type(edge) == "number" then width = math.min(width, right - 12 - edge - 10) end
                end
            end
        end
        if width < 40 then Clear(row); return end
        row.arfZoneText:SetWidth(width)
        if delisted then row.arfZoneText:SetTextColor(0.35, 0.35, 0.35)
        elseif addon.SameArea(area, OwnArea()) then row.arfZoneText:SetTextColor(0.4, 1, 0.4)
        else row.arfZoneText:SetTextColor(0.4, 0.8, 1) end
        row.arfZoneText:SetText(area)
        row.arfZoneText:Show()
        row.arfZoneHit.areaName = area
        row.arfZoneHit:Show()
        if activeSurface == row.arfZoneHit then ShowTooltip(row.arfZoneHit) end
    end
    hooksecurefunc("LFGBrowseSearchEntry_Init", Update)
    hooksecurefunc("LFGBrowseSearchEntry_Update", Update)
    local zoneEvents = CreateFrame("Frame")
    zoneEvents:RegisterEvent("ZONE_CHANGED")
    zoneEvents:RegisterEvent("ZONE_CHANGED_INDOORS")
    zoneEvents:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    zoneEvents:SetScript("OnEvent", function()
        if browse:IsVisible() then browse.ScrollBox:ForEachFrame(Update) end
    end)
    browse:HookScript("OnHide", function() HideTooltip() end)
    addon.RefreshPlayerAreaRows = function()
        if browse:IsVisible() then browse.ScrollBox:ForEachFrame(Update) end
    end
    if browse:IsVisible() then browse.ScrollBox:ForEachFrame(Update) end
end
