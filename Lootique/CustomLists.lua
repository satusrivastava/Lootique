local _, addon = ...

local MAX_NAME_LENGTH = 48
local SCHEMA_VERSION = 6
local nameDialog

local function GetDatabase()
    if type(LootiqueCustomListsDB) ~= "table" then LootiqueCustomListsDB = {} end
    local database = LootiqueCustomListsDB
    if type(database.lists) ~= "table" then database.lists = {} end
    return database
end

local function IsListID(id)
    return type(id) == "number" and id > 0 and id % 1 == 0 and id + 1 > id
end

local function FindList(lists, id)
    if not IsListID(id) then return end
    local list = lists[id]
    if type(list) == "table" and list.id == id and type(list.name) == "string" and list.name ~= "" then
        if type(list.items) ~= "table" then list.items = {} end
        return list
    end
end

local function CompareNames(a, b)
    if strcmputf8i then return strcmputf8i(a, b) end
    a, b = a:lower(), b:lower()
    if a == b then return 0 end
    return a < b and -1 or 1
end

function addon.GetCustomList(id)
    return FindList(GetDatabase().lists, id)
end

function addon.GetCustomLists()
    local stored, lists = GetDatabase().lists, {}
    for id in pairs(stored) do
        local list = FindList(stored, id)
        if list then lists[#lists + 1] = list end
    end
    table.sort(lists, function(a, b)
        local comparison = CompareNames(a.name, b.name)
        if comparison == 0 then return a.id < b.id end
        return comparison < 0
    end)
    return lists
end

local function ValidateName(lists, name, currentID)
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
    if name == "" then return nil, "Enter a list name." end
    if name:find("[%c|]") then return nil, "Use plain text in the list name." end

    local length = strlenutf8 and strlenutf8(name) or select(2, name:gsub("[^\128-\191]", ""))
    if length > MAX_NAME_LENGTH then return nil, "List names can use up to 48 characters." end

    for id in pairs(lists) do
        local list = FindList(lists, id)
        if list and id ~= currentID and CompareNames(list.name, name) == 0 then
            return nil, "A custom list already uses that name."
        end
    end
    return name
end

function addon.CreateCustomList(name, context)
    local database = GetDatabase()
    local normalized, reason = ValidateName(database.lists, name)
    if not normalized then return nil, reason end

    local id = IsListID(database.nextID) and database.nextID or 1
    while database.lists[id] ~= nil do
        local nextID = id + 1
        id = IsListID(nextID) and nextID or 1
    end
    local list = { id = id, name = normalized, items = {} }
    if type(context) == "table" then
        list.classToken = type(context.classToken) == "string" and context.classToken or nil
        list.specKey = type(context.specKey) == "string" and context.specKey or nil
        list.pveRole = type(context.pveRole) == "string" and context.pveRole or nil
    end
    database.lists[id] = list
    database.nextID = id + 1
    return id
end

-- Runs at login with the other saved data checks. Stamps the version so later changes migrate once, in order.
function addon.MigrateCustomLists()
    local database = GetDatabase()
    local version = tonumber(database.version) or 0
    for _, list in pairs(database.lists) do
        if type(list) == "table" then
            -- 0.10.28: catalogs with new plain names (see SavedData.lua).
            if version < 2 and addon.RenameSavedCatalogs then addon.RenameSavedCatalogs(list.items) end
            -- 0.10.29: lists follow PvE guides only; PvP is an item note now.
            if version < 3 then list.bisFocus = nil end
            -- 0.10.30 and 1.1.0: merged and renamed specs (see SavedData.lua).
            if version < 5 and addon.MigrateSpecChoice then addon.MigrateSpecChoice(list, "specKey", "pveRole") end
            -- 1.4.3: Collections catalogs and sections with consistent names (see SavedData.lua).
            if version < 6 and addon.RenameSavedCollections then addon.RenameSavedCollections(list.items) end
        end
    end
    database.version = SCHEMA_VERSION
end

-- Deletes a custom list and everything on it. The window asks first.
function addon.DeleteCustomList(id)
    local lists = GetDatabase().lists
    if not FindList(lists, id) then return false end
    lists[id] = nil
    return true
end

function addon.RenameCustomList(id, name)
    local lists = GetDatabase().lists
    local list = FindList(lists, id)
    if not list then return nil, "This custom list is unavailable." end
    local normalized, reason = ValidateName(lists, name, id)
    if not normalized then return nil, reason end
    list.name = normalized
    return id
end

local function CreateNameDialog(parent)
    local theme = addon.theme
    local colors = theme.colors
    local dialog = theme.CreateDialog(parent, "New custom list", 428, 150)

    local label = theme.Label(dialog, "Body", colors.secondary)
    label:SetPoint("TOPLEFT", 16, -44)
    label:SetText("List name")

    local input = theme.CreateInput(dialog, 396, MAX_NAME_LENGTH)
    input:SetPoint("TOPLEFT", 16, -62)
    dialog.input = input

    local notice = theme.Label(dialog, "Small")
    notice:SetPoint("TOPLEFT", 16, -94)
    notice:SetTextColor(1, 0.45, 0.35)
    dialog.notice = notice

    local function SaveName()
        local id, reason
        if dialog.listID then
            id, reason = addon.RenameCustomList(dialog.listID, input:GetText())
        else
            id, reason = addon.CreateCustomList(input:GetText(), dialog.context)
        end
        if not id then
            notice:SetText(reason)
            input:SetFocus()
            return
        end
        local onSaved = dialog.onSaved
        dialog:Hide()
        if onSaved then onSaved(id) end
    end

    local save = theme.CreateButton(dialog, "Create", 86, 24)
    save:SetPoint("BOTTOMRIGHT", -16, 14)
    save:SetScript("OnClick", SaveName)
    dialog.save = save

    local cancel = theme.CreateButton(dialog, "Cancel", 78, 24)
    cancel:SetPoint("RIGHT", save, "LEFT", -8, 0)
    cancel:SetScript("OnClick", function() dialog:Hide() end)

    input:SetScript("OnEnterPressed", SaveName)
    input:SetScript("OnEscapePressed", function() dialog:Hide() end)
    input:SetScript("OnTextChanged", function() notice:SetText("") end)
    dialog:SetScript("OnHide", function()
        input:ClearFocus()
        dialog.listID, dialog.context, dialog.onSaved = nil, nil, nil
    end)
    return dialog
end

function addon.CloseCustomListNameDialog()
    if nameDialog then nameDialog:Hide() end
end

function addon.OpenCustomListNameDialog(parent, id, onSaved, context)
    local list = id and addon.GetCustomList(id)
    if id and not list then return end

    nameDialog = nameDialog or CreateNameDialog(parent)
    nameDialog.listID, nameDialog.context, nameDialog.onSaved = id, context, onSaved
    nameDialog.title:SetText(list and "Rename custom list" or "New custom list")
    nameDialog.save:SetText(list and "Rename" or "Create")
    nameDialog.notice:SetText("")
    nameDialog.input:SetText(list and list.name or "")
    nameDialog:Show()
    nameDialog.input:SetFocus()
    nameDialog.input:HighlightText()
end
