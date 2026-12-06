-------------------------------------------------------------------------------
--  MacroIconSearch
--  A panel beside the macro icon popup (MacroPopupFrame) with:
--    * an Icon ID / name box: type a file ID (134400) or an icon name
--      (inv_misc_questionmark) and press Enter or Use;
--    * a search box: matches your spells, your bag and equipped items, and
--      every icon name the game offers for macros.
--  Picking an icon only sets the popup's selected icon
--  (BorderBox.SelectedIconArea.SelectedIconButton:SetIconTexture), the same
--  call Blizzard's own grid makes; Blizzard's Okay button saves it as usual.
-------------------------------------------------------------------------------

local ADDON, ns = ...

local COLS, ROWS = 7, 8
local CELL, GAP = 34, 4
local PAD = 12
local MAX_RESULTS = 600
local SEARCH_DELAY = 0.2

local panel, cells, results, scrollRow = nil, {}, {}, 0
local idBox, idPreview, idApply, searchBox, statusText, selectedText, pageText
local searchTimer

-------------------------------------------------------------------------------
--  Data
-------------------------------------------------------------------------------
local iconIDs, iconNames      -- parsed from ns.ICON_NAMES on first search
local nameByID                -- file ID -> icon name
local gameIcons               -- set of file IDs the game offers for macros

local function LoadNames()
    if iconIDs then return end
    iconIDs, iconNames, nameByID = {}, {}, {}
    for idText, name in (ns.ICON_NAMES or ""):gmatch("(%d+):([^\n]+)") do
        local id = tonumber(idText)
        iconIDs[#iconIDs + 1] = id
        iconNames[#iconNames + 1] = name
        nameByID[id] = name
    end
    ns.ICON_NAMES = nil -- the parsed tables replace the string

    gameIcons = {}
    local list = {}
    for _, fn in ipairs({ GetLooseMacroIcons, GetLooseMacroItemIcons, GetMacroIcons, GetMacroItemIcons }) do
        if fn then pcall(fn, list) end
    end
    for _, v in ipairs(list) do
        if type(v) == "number" then
            gameIcons[v] = true
        elseif type(v) == "string" then
            local fid = GetFileIDFromPath("Interface\\Icons\\" .. v)
            if fid then gameIcons[fid] = true end
        end
    end
    if not next(gameIcons) then gameIcons = nil end -- unknown: don't filter
end

-- A typed value as a file ID: digits are an ID, anything else an icon name.
local function ParseIcon(text)
    text = strtrim(text or "")
    if text == "" then return nil end
    if text:match("^%d+$") then
        local id = tonumber(text)
        return id and id > 0 and id or nil
    end
    if not text:find("[\\/]") then text = "Interface\\Icons\\" .. text end
    return GetFileIDFromPath(text)
end

local function IconLabel(id)
    LoadNames()
    return nameByID[id] or ("icon " .. tostring(id))
end

-------------------------------------------------------------------------------
--  Picking
-------------------------------------------------------------------------------
local function SelectedArea()
    local bb = MacroPopupFrame and MacroPopupFrame.BorderBox
    return bb and bb.SelectedIconArea
end

local function Pick(id, label)
    local area = SelectedArea()
    local btn = area and area.SelectedIconButton
    if not (btn and btn.SetIconTexture) then return end
    btn:SetIconTexture(id)
    local desc = area.SelectedIconText and area.SelectedIconText.SelectedIconDescription
    if desc and desc.SetText then
        desc:SetText((label or IconLabel(id)) .. " (" .. id .. ")")
    end
end

local function UpdateSelectedText(tex)
    if not selectedText then return end
    if tex == nil then
        local area = SelectedArea()
        local btn = area and area.SelectedIconButton
        tex = btn and btn.GetIconTexture and btn:GetIconTexture()
    end
    if type(tex) == "string" then tex = GetFileIDFromPath(tex) or tex end
    if tex then
        selectedText:SetText("Selected icon ID: |cffffffff" .. tostring(tex) .. "|r")
    else
        selectedText:SetText("")
    end
end

-------------------------------------------------------------------------------
--  Search
-------------------------------------------------------------------------------
local function Matches(name, words)
    for i = 1, #words do
        if not name:find(words[i], 1, true) then return false end
    end
    return true
end

local function Search(query)
    wipe(results)
    scrollRow = 0
    query = strlower(strtrim(query or ""))
    local words = {}
    for w in query:gmatch("%S+") do words[#words + 1] = w end
    if #query < 2 then return end
    LoadNames()

    local seen = {}
    local function Add(id, label, kind)
        if not id or seen[id] or #results >= MAX_RESULTS then return end
        seen[id] = true
        results[#results + 1] = { id = id, label = label, kind = kind }
    end

    -- Spells you know.
    local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and bank then
        for line = 1, (C_SpellBook.GetNumSpellBookSkillLines() or 0) do
            local li = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if li and not li.offSpecID then
                for slot = li.itemIndexOffset + 1, li.itemIndexOffset + li.numSpellBookItems do
                    local info = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                    if info and info.name and info.iconID and Matches(strlower(info.name), words) then
                        Add(info.iconID, info.name, "Spell")
                    end
                end
            end
        end
    end

    -- Items in your bags and equipped.
    if C_Container and C_Container.GetContainerNumSlots then
        for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
            for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.iconFileID then
                    local name = (info.itemID and C_Item.GetItemNameByID(info.itemID))
                        or (info.hyperlink and info.hyperlink:match("%[(.-)%]"))
                    if name and Matches(strlower(name), words) then Add(info.iconFileID, name, "Item") end
                end
            end
        end
    end
    for slot = 1, 19 do
        local itemID = GetInventoryItemID("player", slot)
        if itemID then
            local name = C_Item.GetItemNameByID(itemID)
            if name and Matches(strlower(name), words) then
                Add(GetInventoryItemTexture("player", slot), name, "Item")
            end
        end
    end

    -- Icon file names the game offers.
    for i = 1, #iconIDs do
        if #results >= MAX_RESULTS then break end
        local id = iconIDs[i]
        if (not gameIcons or gameIcons[id]) and Matches(iconNames[i], words) then
            Add(id, iconNames[i], "Icon")
        end
    end
end

-------------------------------------------------------------------------------
--  Grid
-------------------------------------------------------------------------------
local function MaxScroll()
    return math.max(0, math.ceil(#results / COLS) - ROWS)
end

local function Refresh()
    if not panel then return end
    for i, cell in ipairs(cells) do
        local r = results[scrollRow * COLS + i]
        cell.result = r
        if r then
            cell.icon:SetTexture(r.id)
            cell:Show()
        else
            cell:Hide()
        end
    end
    local q = strtrim(searchBox:GetText() or "")
    if #q < 2 then
        statusText:SetText("Type at least 2 letters to search.")
        pageText:SetText("")
    elseif #results == 0 then
        statusText:SetText("No matches.")
        pageText:SetText("")
    else
        statusText:SetText(#results >= MAX_RESULTS and ("First " .. MAX_RESULTS .. " matches") or (#results .. " matches"))
        local rows = math.ceil(#results / COLS)
        pageText:SetText(rows > ROWS and ("Rows " .. (scrollRow + 1) .. "-" .. math.min(rows, scrollRow + ROWS) .. " of " .. rows .. " (scroll)") or "")
    end
end

local function RunSearch()
    Search(searchBox:GetText())
    Refresh()
end

local function QueueSearch()
    if searchTimer then searchTimer:Cancel() end
    searchTimer = C_Timer.NewTimer(SEARCH_DELAY, RunSearch)
end

-------------------------------------------------------------------------------
--  Building the panel
-------------------------------------------------------------------------------
local function MakeEditBox(parent, width)
    local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    eb:SetSize(width, 20)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    return eb
end

local function UpdateIDPreview()
    local id = ParseIcon(idBox:GetText())
    if id then
        idPreview:SetTexture(id)
        idPreview:Show()
        idApply:Enable()
    else
        idPreview:Hide()
        idApply:Disable()
    end
end

local function ApplyID()
    local id = ParseIcon(idBox:GetText())
    if not id then return end
    Pick(id)
    idBox:ClearFocus()
end

local function Build()
    local popup = MacroPopupFrame
    local width = PAD * 2 + COLS * CELL + (COLS - 1) * GAP
    panel = CreateFrame("Frame", "MacroIconSearchPanel", popup, "BackdropTemplate")
    panel:SetSize(width, 490)
    panel:SetPoint("TOPLEFT", popup, "TOPRIGHT", 4, 0)
    panel:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    panel:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
    panel:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
    panel:EnableMouse(true)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", PAD, -PAD)
    title:SetText("Icon Search")

    -- Icon ID / name row.
    local idLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    idLabel:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
    idLabel:SetText("Icon ID or icon name:")

    idBox = MakeEditBox(panel, width - PAD * 2 - 96)
    idBox:SetPoint("TOPLEFT", idLabel, "BOTTOMLEFT", 6, -4)
    idBox:SetScript("OnTextChanged", UpdateIDPreview)
    idBox:SetScript("OnEnterPressed", ApplyID)

    idPreview = panel:CreateTexture(nil, "ARTWORK")
    idPreview:SetSize(22, 22)
    idPreview:SetPoint("LEFT", idBox, "RIGHT", 6, 0)
    idPreview:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    idApply = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    idApply:SetSize(52, 22)
    idApply:SetPoint("LEFT", idPreview, "RIGHT", 6, 0)
    idApply:SetText("Use")
    idApply:SetScript("OnClick", ApplyID)

    selectedText = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    selectedText:SetPoint("TOPLEFT", idBox, "BOTTOMLEFT", -6, -6)

    -- Search row.
    local sLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sLabel:SetPoint("TOPLEFT", selectedText, "BOTTOMLEFT", 0, -12)
    sLabel:SetText("Search icons, spells and items:")

    searchBox = MakeEditBox(panel, width - PAD * 2 - 6)
    searchBox:SetPoint("TOPLEFT", sLabel, "BOTTOMLEFT", 6, -4)
    searchBox:SetScript("OnTextChanged", function(_, userInput) if userInput then QueueSearch() end end)
    searchBox:SetScript("OnEnterPressed", function(self)
        if searchTimer then searchTimer:Cancel() end
        RunSearch()
        self:ClearFocus()
    end)

    statusText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    statusText:SetPoint("TOPLEFT", searchBox, "BOTTOMLEFT", -6, -6)

    -- Result grid.
    local gridTop = -PAD - 146
    for i = 1, COLS * ROWS do
        local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
        local cell = CreateFrame("Button", nil, panel)
        cell:SetSize(CELL, CELL)
        cell:SetPoint("TOPLEFT", PAD + col * (CELL + GAP), gridTop - row * (CELL + GAP))
        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetAllPoints()
        cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        cell:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        cell:SetScript("OnClick", function(self)
            local r = self.result
            if r then Pick(r.id, r.label) end
        end)
        cell:SetScript("OnEnter", function(self)
            local r = self.result
            if not r then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(r.label)
            GameTooltip:AddLine(r.kind .. " icon", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Icon ID: " .. tostring(r.id), 1, 1, 1)
            if r.kind ~= "Icon" and nameByID and nameByID[r.id] then
                GameTooltip:AddLine(nameByID[r.id], 0.7, 0.7, 0.7)
            end
            GameTooltip:Show()
        end)
        cell:SetScript("OnLeave", GameTooltip_Hide)
        cell:Hide()
        cells[i] = cell
    end

    pageText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    pageText:SetPoint("BOTTOMLEFT", PAD, PAD - 2)

    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta)
        local new = math.min(MaxScroll(), math.max(0, scrollRow - delta))
        if new ~= scrollRow then
            scrollRow = new
            Refresh()
        end
    end)

    -- Keep the "Selected icon ID" line in step with the popup, whoever sets it.
    local area = SelectedArea()
    if area and area.SelectedIconButton and area.SelectedIconButton.SetIconTexture then
        hooksecurefunc(area.SelectedIconButton, "SetIconTexture", function(_, tex) UpdateSelectedText(tex) end)
    end
end

local function OnPopupShow()
    if not panel then Build() end
    idBox:SetText("")
    UpdateIDPreview()
    if #strtrim(searchBox:GetText() or "") >= 2 then RunSearch() else Refresh() end
    C_Timer.After(0, function() UpdateSelectedText() end)
end

-------------------------------------------------------------------------------
--  Hook the popup once Blizzard_MacroUI is loaded
-------------------------------------------------------------------------------
local hooked = false
local function TryHook()
    if hooked or not MacroPopupFrame then return end
    hooked = true
    MacroPopupFrame:HookScript("OnShow", OnPopupShow)
    if MacroPopupFrame:IsShown() then OnPopupShow() end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name == "Blizzard_MacroUI" or (C_AddOns and C_AddOns.IsAddOnLoaded("Blizzard_MacroUI")) then
        TryHook()
        if hooked then self:UnregisterEvent("ADDON_LOADED") end
    end
end)
