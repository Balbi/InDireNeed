local _, ns = ...
local W, H = 906, 578
local canvas = { .100, .108, .125 }
local ink = { .124, .135, .155 }
local panel = { .147, .159, .180 }
local stripe = { .136, .147, .168 }
local raised = { .181, .195, .220 }
local selected = { .211, .247, .302 }
local border = { .251, .273, .307 }
local primary = { .854, .863, .879 }
local muted = { .671, .695, .735 }
local accent = { .684, .760, .854 }
local tracked = { .152, .211, .229 }
local seaGlass = { .674, .828, .807 }
local hover = { .72, .77, .84, .09 }
local priorityColors = { Want = accent, Need = seaGlass, Upgrade = accent, BiS = seaGlass }
local paper = "Interface\\Buttons\\WHITE8X8"
local iconKey = "Interface\\Icons\\INV_Misc_Key_14"
local emblem = "Interface\\AddOns\\InDireNeed\\Media\\Standard"
local workspace, guide
local frame, sidebar, detail, dungeonSearch, lootSearch, title, subtitle, interest, crest, empty, action, footer
local tabs, selectedDungeon, guildCounts, lists = {}, {}, {}, {}
local filters = { ["My wishlist"] = {}, ["Guild needs"] = {} }
local rail, body, needsToolbar, needsSearch, dungeonCount
local filterBar, filterButtons, editor = nil, {}, nil
local lootBar, typeChecks, selectedTypes = nil, {}, {}
local results, resultCounts = {}, {}
local mode, current, ready = "Dungeon loot", nil, false
local sources = {}
for _, d in ipairs(ns.dungeons) do
    local low, high = d.levels:match("^(%d+)%D+(%d+)")
    d.minLevel = tonumber(low or d.levels:match("%d+")) or 0
    d.maxLevel = tonumber(high) or d.minLevel
    d.ids, d.count = {}, 0
    for _, boss in ipairs(d.bosses) do
        for i = 2, #boss do
            local id = boss[i]
            if not d.ids[id] then
                d.ids[id], d.count = {}, d.count + 1
                sources[id] = sources[id] or {}
                table.insert(sources[id], d)
            end
            table.insert(d.ids[id], boss[1])
        end
    end
end

table.sort(ns.dungeons, function(a, b)
    if a.minLevel ~= b.minLevel then return a.minLevel > b.minLevel end
    if a.maxLevel ~= b.maxLevel then return a.maxLevel > b.maxLevel end
    return a.name < b.name
end)

local function solid(parent, color, layer)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND")
    tex:SetColorTexture(unpack(color))
    tex:SetAllPoints()
    return tex
end

local function box(parent, x, y, w, h, color)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetSize(w, h)
    solid(f, color)
    return f
end

local function label(parent, font, x, y, width, color)
    local t = parent:CreateFontString(nil, "OVERLAY", font)
    t:SetPoint("TOPLEFT", x, -y)
    t:SetWidth(width)
    t:SetJustifyH("LEFT")
    t:SetWordWrap(false)
    t:SetTextColor(unpack(color or primary))
    return t
end

local function icon(parent, size, x, y)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    t:SetPoint("TOPLEFT", x, -y)
    t:SetTexCoord(.075, .925, .075, .925)
    return t
end

local function button(parent, text, x, y, w, h, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetPoint("TOPLEFT", x, -y)
    b:SetSize(w, h)
    b.fill = solid(b, raised)
    b:SetHighlightTexture(paper)
    b:GetHighlightTexture():SetVertexColor(unpack(hover))
    b.caption = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.caption:SetPoint("CENTER")
    b.caption:SetTextColor(unpack(primary))
    b.caption:SetText(text)
    b:SetScript("OnClick", fn)
    return b
end

local function addCaret(b)
    local arrow = b:CreateTexture(nil, "ARTWORK")
    arrow:SetAtlas("friendslist-categorybutton-arrow-down")
    arrow:SetDesaturated(true)
    arrow:SetVertexColor(unpack(muted))
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", -7, 0)
    b.caption:ClearAllPoints()
    b.caption:SetPoint("LEFT", 5, 0)
    b.caption:SetPoint("RIGHT", arrow, "LEFT", -3, 0)
    b.caption:SetJustifyH("CENTER")
    return arrow
end

local function field(parent, hint, x, y, w, callback)
    local holder = box(parent, x, y, w, 28, ink)
    local e = CreateFrame("EditBox", nil, holder)
    e:SetAllPoints()
    e:SetFontObject("GameFontHighlightSmall")
    e:SetTextColor(unpack(primary))
    e:SetAutoFocus(false)
    e:SetMaxLetters(70)
    e:SetTextInsets(9, 9, 0, 0)
    e.hint = label(e, "GameFontHighlightSmall", 9, 8, w - 18, muted)
    e.hint:SetText(hint)
    local focusLine = box(holder, 0, 26, w, 2, accent)
    focusLine:Hide()
    e:SetScript("OnEditFocusGained", function() focusLine:Show() end)
    e:SetScript("OnEditFocusLost", function() focusLine:Hide() end)
    e:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    e:SetScript("OnEnterPressed", e.ClearFocus)
    e:SetScript("OnTextChanged", function(self)
        self.hint:SetShown(self:GetText() == "")
        if ready then callback() end
    end)
    e.holder = holder
    return e
end

-- Rebind visible rows as the list scrolls.
local function list(parent, x, y, w, step, visible, makeRow, paintRow, capacity)
    local f = box(parent, x, y, w, step * visible, panel)
    f.rows, f.data, f.offset = {}, {}, 0
    local scroll = CreateFrame("Slider", nil, f)
    scroll:SetOrientation("VERTICAL")
    scroll:SetPoint("TOPRIGHT", -1, -1)
    scroll:SetPoint("BOTTOMRIGHT", -1, 1)
    scroll:SetWidth(9)
    scroll:SetMinMaxValues(0, 1)
    scroll:SetValueStep(1)
    scroll:SetObeyStepOnDrag(true)
    solid(scroll, ink)
    scroll:SetThumbTexture(paper)
    local thumb = scroll:GetThumbTexture()
    thumb:SetSize(7, 29)
    thumb:SetVertexColor(.37, .40, .45)
    function f:Paint()
        for i, row in ipairs(self.rows) do
            local datum = i <= visible and self.data[self.offset + i] or nil
            row.entry = datum
            row:SetShown(datum ~= nil)
            if datum then paintRow(row, datum, self.offset + i) end
        end
    end
    function f:SetVisibleRows(count)
        visible = count
        self:SetHeight(step * count)
    end
    function f:Reveal(index)
        if index <= self.offset or index > self.offset + visible then scroll:SetValue(index - 1) end
    end
    function f:SetRows(data, reset)
        self.data = data
        local limit = math.max(0, #data - visible)
        self.offset = reset and 0 or math.min(self.offset, limit)
        scroll:SetMinMaxValues(0, math.max(1, limit))
        scroll:SetValue(self.offset)
        scroll:SetShown(limit > 0)
        self:Paint()
    end
    scroll:SetScript("OnValueChanged", function(_, value)
        f.offset = math.min(math.max(0, #f.data - visible), math.floor(value + .5))
        f:Paint()
    end)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        if #f.data > visible then scroll:SetValue(f.offset - delta * 3) end
    end)
    for i = 1, capacity or visible do
        local row = makeRow(f, w - 13, step)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * step)
        f.rows[i] = row
    end
    return f
end

local function recount()
    lists = ns.Lists()
    guildCounts = {}
    for _, needs in pairs(lists) do
        local seen = {}
        for id in pairs(needs) do
            for _, d in ipairs(sources[id] or {}) do
                seen[d] = true
            end
        end
        for d in pairs(seen) do guildCounts[d] = (guildCounts[d] or 0) + 1 end
    end
end

local function matches(value, query)
    return query == "" or value:lower():find(query, 1, true) ~= nil
end

local function plural(n, one, many)
    return n .. " " .. (n == 1 and one or many)
end

local function lootRows(d, query)
    local rows, seen, count = {}, {}, 0
    local allTypes = not next(selectedTypes)
    for _, boss in ipairs(d.bosses) do
        local found, bossMatch = false, matches(boss[1], query)
        for i = 2, #boss do
            local id = boss[i]
            local item = ns.items[id]
            if (allTypes or selectedTypes[item.category]) and (bossMatch or matches(item[1], query) or matches(item[2], query)) then
                if not seen[id] then seen[id], count = true, count + 1 end
                if not found then
                    rows[#rows + 1] = { header = boss[1] }
                    found = true
                end
                rows[#rows + 1] = { id = id, rank = ns.mine[id] }
            end
        end
    end
    return rows, count
end

local function hasFilters()
    if mode == "Dungeon loot" then return next(selectedTypes) ~= nil end
    return filters[mode] and next(filters[mode]) ~= nil
end

local function matchingIntent(intent, f)
    if intent and (not f.use or intent.use == f.use) and (not f.priority or intent.priority == f.priority) then
        return intent
    end
end

local rosterView, rosterButton

local function indexNeeds(query)
    results, resultCounts = {}, {}
    local f = filters[mode]
    if not f then return end
    for who, needs in pairs(lists) do
        local presence = ns.Presence(who)
        if (mode == "Guild needs" or who == ns.me) and (not f.online or presence == "Online" or presence == "You") then
            local nameMatch = mode == "Guild needs" and matches(who, query)
            for id, code in pairs(needs) do
                local item, intent = ns.items[id], ns.Intent(id, code)
                local first, second
                if intent and intent.main and intent.off then
                    first = matchingIntent(ns.Intent(id, intent.main), f)
                    second = matchingIntent(ns.Intent(id, intent.off), f)
                else
                    first = matchingIntent(intent, f)
                end
                if (first or second) and (not f.kind or item.gear == (f.kind == "Equipment")) then
                    local match = nameMatch or matches(item[1], query) or matches(item[2], query)
                        or (first and (matches(first.priority, query) or matches(first.use or "", query)))
                        or (second and (matches(second.priority, query) or matches(second.use, query)))
                    for _, d in ipairs(sources[id] or {}) do
                        local bosses = d.ids[id]
                        local dungeonMatch = matches(d.name, query)
                        local source = (match or dungeonMatch) and bosses[1]
                        if not source then
                            for _, boss in ipairs(bosses) do
                                if matches(boss, query) then source = boss break end
                            end
                        end
                        if source then
                            if not results[d] then results[d], resultCounts[d] = {}, { people = 0, items = 0 } end
                            local group, counts = results[d], resultCounts[d]
                            if not group[who] then
                                group[who] = {}
                                counts.people = counts.people + 1
                            end
                            table.insert(group[who], { id = id, rank = code, source = source, allSources = match or dungeonMatch, intent = first and second and intent or first or second })
                            counts.items = counts.items + 1
                        end
                    end
                end
            end
        end
    end
end

local function wishlistRows(d)
    local rows = results[d][ns.me]
    table.sort(rows, function(a, b)
        if a.intent.weight ~= b.intent.weight then return a.intent.weight > b.intent.weight end
        return ns.items[a.id][1] < ns.items[b.id][1]
    end)
    return rows
end

local function guildRows(d, query)
    local rows, items = {}, {}
    for who, needs in pairs(results[d]) do
        if rosterView then
            rows[#rows + 1] = { header = who, who = who, count = plural(#needs, "item", "items") }
        else
            for _, e in ipairs(needs) do
                if not items[e.id] then items[e.id] = {} end
                items[e.id][who] = e
            end
        end
    end
    if rosterView then
        for _, row in ipairs(rows) do row.presence = ns.Presence(row.who) end
        table.sort(rows, function(a, b)
            local aOnline = a.presence == "Online" or a.presence == "You"
            local bOnline = b.presence == "Online" or b.presence == "You"
            if aOnline ~= bOnline then return aOnline end
            return a.who < b.who
        end)
        return rows
    end
    local seen, total = {}, 0
    for _, boss in ipairs(d.bosses) do
        local listed = false
        for i = 2, #boss do
            local id, members = boss[i], {}
            for who, e in pairs(items[id] or {}) do
                if e.allSources or matches(boss[1], query) then
                    members[#members + 1] = { name = who, intent = e.intent }
                end
            end
            if #members > 0 then
                table.sort(members, function(a, b) return a.name < b.name end)
                if not listed then rows[#rows + 1] = { header = boss[1] } listed = true end
                rows[#rows + 1] = { id = id, members = members }
                if not seen[id] then seen[id], total = true, total + 1 end
            end
        end
    end
    return rows, total
end

local function searchField()
    return filters[mode] and needsSearch or lootSearch
end

local function renderDetail(reset)
    local rows = {}
    local query = searchField():GetText():lower()
    title:SetTextColor(unpack(primary))
    interest:SetText("")
    rosterButton:SetShown(mode == "Guild needs" and current ~= nil)
    if current then
        title:SetText(current.name)
        crest:SetTexture(current.icon)
        if mode == "Dungeon loot" then
            local count
            rows, count = lootRows(current, query)
            local drops = plural(current.count, "drop", "drops")
            if count ~= current.count then drops = count .. " of " .. drops end
            subtitle:SetText("Level " .. current.levels .. ", " .. drops)
            interest:SetText(plural(guildCounts[current] or 0, "member interested", "members interested"))
        elseif mode == "Guild needs" then
            if rosterView and rosterView.dungeon ~= current then rosterView = nil end
            local total
            rows, total = guildRows(current, query)
            if rosterView and #rows == 0 then
                rosterView = nil
                rows, total = guildRows(current, query)
            end
            if rosterView then
                subtitle:SetText(plural(#rows, "member", "members"))
                rosterButton.caption:SetText("Back to loot")
            else
                subtitle:SetText(plural(total, "needed drop", "needed drops"))
                rosterButton.caption:SetText(plural(resultCounts[current].people, "member", "members"))
            end
        else
            rows = wishlistRows(current)
            local counts = resultCounts[current]
            subtitle:SetText(plural(counts.items, "wishlist entry", "wishlist entries"))

        end
    else
        rosterView = nil
        title:SetText(mode)
        crest:SetTexture(iconKey)
        subtitle:SetText("")
    end
    local browsing = mode == "Dungeon loot"
    lootBar:SetShown(browsing)
    if browsing then
        for name, check in pairs(typeChecks) do
            check:SetChecked(selectedTypes[name] or (name == "All" and not next(selectedTypes)))
        end
    end
    detail:SetRows(rows, reset)
    empty:SetShown(#rows == 0)
    local filtered = hasFilters() or query ~= "" or dungeonSearch:GetText() ~= ""
    action:SetShown(#rows == 0 and (filtered or not browsing))
    action.caption:SetText(filtered and "Clear filters and search" or "Browse dungeon loot")
    if #rows == 0 then
        if filtered then empty:SetText("No items match your filters and search.")
        elseif mode == "My wishlist" then empty:SetText("Your wishlist is empty. Choose a dungeon drop to get started.")
        elseif not ns.guildKey then empty:SetText("Join a guild to see your guildmates' wishlists.")
        else empty:SetText("No guild wishlists yet. Add an item in Dungeon loot to share yours.") end
    end
end

local function render(reset)
    if not ready or not frame:IsShown() then return end
    if reset then rosterView = nil end
    local rows, preferred, previous, selectedIndex = {}, nil, current, 1
    indexNeeds(searchField():GetText():lower())
    local query = dungeonSearch:GetText():lower()
    for _, d in ipairs(ns.dungeons) do
        local eligible = mode == "Dungeon loot" or (mode == "Guild needs" and ns.guildKey and results[d])
            or (mode == "My wishlist" and results[d])
        if eligible and matches(d.name, query) then
            rows[#rows + 1] = d
            if d.name == selectedDungeon[mode] then preferred, selectedIndex = d, #rows end
        end
    end
    dungeonCount:SetText(plural(#rows, "dungeon", "dungeons"))
    current = preferred or rows[1]
    if mode == "Guild needs" and current then selectedDungeon[mode] = current.name end
    sidebar:SetRows(rows, reset)
    if reset then sidebar:Reveal(selectedIndex) end
    renderDetail(reset or current ~= previous)
    local f = filters[mode]
    filterBar:SetShown(f ~= nil)
    if f then
        for key, b in pairs(filterButtons) do
            local active = f[key]
            if key == "reset" then b:SetShown(hasFilters() or searchField():GetText() ~= "" or dungeonSearch:GetText() ~= "")
            else
                b.caption:SetText(active or b.default)
                b.fill:SetColorTexture(unpack(active and selected or ink))
                b.caption:SetTextColor(unpack(active and accent or primary))
                if key == "use" then b:SetShown(f.kind ~= "Other drops") end
                if key == "online" then
                    b:SetShown(mode == "Guild needs")
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", f.kind == "Other drops" and 244 or 367, 0)
                end
            end
        end
    end
    local activeTab = guide:IsShown() and "Help" or mode
    for name, tab in pairs(tabs) do
        tab.fill:SetColorTexture(unpack(name == activeTab and selected or ink))
        tab.caption:SetTextColor(unpack(name == activeTab and primary or muted))
        tab.line:SetShown(name == activeTab)
    end
    footer:SetText(ns.guildName and ("Shared with In Dire Need users in " .. ns.guildName) or "Join a guild to share your wishlist.")
end

local function clearFilters()
    if filters[mode] then filters[mode] = {} else selectedTypes = {} end
    ready = false
    searchField():SetText("")
    dungeonSearch:SetText("")
    ready = true
    render(true)
end

local function setFilter(key, value)
    local f = filters[mode]
    f[key] = value
    if key == "kind" then
        if value ~= "Equipment" then f.use = nil end
        if (value == "Equipment" and f.priority == "Need")
            or (value == "Other drops" and (f.priority == "BiS" or f.priority == "Upgrade")) then f.priority = nil end
    elseif key == "use" and value then
        f.kind = "Equipment"
        if f.priority == "Need" or (value == "Vanity" and f.priority ~= "Want") then f.priority = nil end
    end
    render(true)
end

local function makeFilters()
    filterBar = box(needsToolbar, 288, 5, 582, 28, panel)
    local function selector(key, title, default, values, x, w)
        local b = button(filterBar, default, x, 0, w, 27, function(anchor)
            MenuUtil.CreateContextMenu(anchor, function(_, menu)
                local f = filters[mode]
                menu:CreateTitle("|cffadb8c6" .. title .. "|r")
                local function add(text, value)
                    menu:CreateRadio(text, function() return f[key] == value end, function() setFilter(key, value) end)
                end
                add(default, nil)
                for _, value in ipairs(values) do
                    local allowed = true
                    if key == "priority" then
                        if f.use == "Vanity" then allowed = value == "Want"
                        elseif f.kind == "Equipment" then allowed = value ~= "Need"
                        elseif f.kind == "Other drops" then allowed = value == "Need" or value == "Want" end
                    end
                    if allowed then add(value, value) end
                end
            end)
        end)
        addCaret(b)
        b.default, filterButtons[key] = default, b
    end
    selector("kind", "Item type", "All items", { "Equipment", "Other drops" }, 0, 109)
    selector("priority", "Priority", "All priorities", { "Need", "BiS", "Upgrade", "Want" }, 114, 125)
    selector("use", "Equipment use", "All uses", { "Main Spec", "Off Spec", "Vanity" }, 244, 118)
    selector("online", "Member availability", "All members", { "Online only" }, 367, 108)
    filterButtons.reset = button(filterBar, "Clear filters", 486, 0, 84, 27, clearFilters)
end


local function place(widget, parent, x, y)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
end

local function layoutTab()
    local needs = filters[mode] ~= nil
    needsToolbar:SetShown(needs)
    dungeonCount:SetShown(needs)
    dungeonSearch.holder:SetShown(not needs)
    lootSearch.holder:SetShown(not needs)
    local top = needs and 146 or 102
    place(rail, frame, 14, top)
    place(body, frame, 260, top)
    rail:SetHeight(549 - top)
    body:SetHeight(549 - top)
    sidebar:SetVisibleRows(needs and 9 or 10)
    place(sidebar, rail, 0, needs and 37 or 45)
    detail:SetVisibleRows(needs and 9 or 8)
    place(detail, body, 4, needs and 60 or 139)
end

local savedQueries = {}
local function switch(name)
    local showHelp = name == "Help"
    guide:SetShown(showHelp)
    workspace:SetShown(not showHelp)
    if showHelp then
        searchField():ClearFocus()
        dungeonSearch:ClearFocus()
        render(false)
        return
    end
    if name == mode then render(false) return end
    if current and (name ~= "Guild needs" or not selectedDungeon[name]) then selectedDungeon[name] = current.name end
    searchField():ClearFocus()
    dungeonSearch:ClearFocus()
    if filters[mode] then savedQueries[mode] = needsSearch:GetText() end
    mode = name
    ready = false
    dungeonSearch:SetText("")
    searchField():SetText(savedQueries[mode] or "")
    ready = true
    layoutTab()
    needsSearch.hint:SetText(mode == "My wishlist" and "Search dungeons, items or bosses" or "Search dungeons, members, items or bosses")
    render(true)
end

local function makeDungeon(parent, w, h)
    local function selectDungeon(d, showMembers)
        selectedDungeon[mode] = d.name
        current = d
        rosterView = showMembers and { dungeon = d } or nil
        ns.character.lastDungeon = d.name
        sidebar:Paint()
        renderDetail(true)
    end
    local b = button(parent, "", 0, 0, w, h - 1, function(self) selectDungeon(self.entry) end)
    b.members = button(b, "", w - 93, 18, 87, 19, function() selectDungeon(b.entry, true) end)
    b:ClearAllPoints()
    b.art = icon(b, 27, 7, 6)
    b.name = label(b, "GameFontHighlightSmall", 41, 5, w - 44)
    b.meta = label(b, "GameFontHighlightSmall", 41, 22, 75, muted)
    b.count = label(b, "GameFontHighlightSmall", 117, 22, w - 124, muted)
    b.count:SetJustifyH("RIGHT")
    b.marker = box(b, 0, 4, 2, h - 9, accent)
    return b
end

local function paintDungeon(row, d)
    row.fill:SetColorTexture(unpack(d == current and selected or panel))
    row.marker:SetShown(d == current)
    row.art:SetTexture(d.icon)
    row.name:SetText((d.name:gsub("Scarlet Monastery: ", "SM ")))
    local counts = resultCounts[d]
    local n = counts and counts.people or guildCounts[d] or 0
    local note = mode == "My wishlist" and plural(counts.items, "item", "items") or plural(n, "member", "members")
    row.meta:SetText("Lv. " .. d.levels)
    row.count:SetText(n > 0 and note or "")
    row.count:SetShown(mode ~= "Guild needs")
    row.members:SetShown(mode == "Guild needs")
    row.members.caption:SetText(note)
end

local requestedQuality = {}
local function itemColor(id)
    local quality = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    if quality == nil then
        if C_Item.RequestLoadItemDataByID and not requestedQuality[id] then
            requestedQuality[id] = true
            C_Item.RequestLoadItemDataByID(id)
            quality = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
        end
        quality = quality or ns.items[id][3]
    end
    if C_Item.GetItemQualityColor then
        local r, g, b = C_Item.GetItemQualityColor(quality)
        return r, g, b
    end
    local c = ITEM_QUALITY_COLORS[quality] or ITEM_QUALITY_COLORS[1]
    return c.r, c.g, c.b
end

local function linkItemToChat(id, mouseButton)
    if not id or mouseButton ~= "LeftButton" or not IsModifiedClick("CHATLINK") then return end
    local _, link = C_Item.GetItemInfo(id)
    if not link then
        local r, g, b = itemColor(id)
        link = ("|cff%02x%02x%02x|Hitem:%d|h[%s]|h|r"):format(
            math.floor(r * 255 + .5), math.floor(g * 255 + .5), math.floor(b * 255 + .5), id, ns.items[id][1])
    end
    ChatFrameUtil.InsertLink(link)
end

local function itemTip(row)
    local e = row.entry
    if not e or not e.id then return end
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetHyperlink("item:" .. e.id)
    if not GameTooltip:GetItem() then GameTooltip:SetText(ns.items[e.id][1], itemColor(e.id)) end
    GameTooltip:Show()
end

local function summary(intent, id)
    if intent.main and intent.off then
        return "Main " .. ns.Intent(id, intent.main).priority .. ", Off " .. ns.Intent(id, intent.off).priority
    end
    if intent.use == "Vanity" then return "Vanity" end
    if not intent.use then return intent.priority end
    if intent.priority == "Want" then return "Want for " .. intent.use:lower() end
    return intent.use .. " " .. (intent.priority == "BiS" and "BiS" or intent.priority:lower())
end

local function help(b, heading, text)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(heading, unpack(primary))
        GameTooltip:AddLine(text, muted[1], muted[2], muted[3], true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
end

local function makeLootFilters(body)
    lootBar = box(body, 9, 101, 614, 28, panel)
    local x = 0
    for _, spec in ipairs({
        { "All", 46, "Show every item type." },
        { "Equipment", 100, "Armor, jewelry, shields, held items, and bags." },
        { "Weapons", 86, "Melee, ranged, and thrown weapons." },
        { "Quest items", 99, "Items used for quests." },
        { "Materials", 86, "Crafting materials and reagents." },
        { "Plans & recipes", 130, "Plans, patterns, schematics, formulas, blueprints, and other recipes." },
        { "Other", 67, "Consumables, ammunition, mounts, keys, and miscellaneous drops." },
    }) do
        local name, width = spec[1], spec[2]
        local check = CreateFrame("CheckButton", nil, lootBar)
        check:SetSize(width, 28)
        check:SetPoint("TOPLEFT", x, 0)
        check:SetHighlightTexture(paper)
        check:GetHighlightTexture():SetVertexColor(unpack(hover))
        local base = check:CreateTexture(nil, "ARTWORK")
        base:SetSize(23, 23)
        base:SetPoint("LEFT", 0, 0)
        base:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
        local tick = check:CreateTexture(nil, "OVERLAY")
        tick:SetAllPoints(base)
        tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        tick:SetDesaturated(true)
        tick:SetVertexColor(unpack(accent))
        check:SetCheckedTexture(tick)
        label(check, "GameFontHighlightSmall", 24, 8, width - 24):SetText(name)
        check:SetScript("OnClick", function(self)
            if name == "All" then selectedTypes = {}
            else selectedTypes[name] = self:GetChecked() or nil end
            renderDetail(true)
        end)
        help(check, name, spec[3])
        typeChecks[name] = check
        x = x + width
    end
end

local function selectionMark(b)
    local check = b:CreateTexture(nil, "OVERLAY")
    check:SetSize(14, 14)
    check:SetPoint("LEFT", 3, 0)
    check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetDesaturated(true)
    check:SetVertexColor(unpack(primary))
    check:Hide()
    b.check = check
end

local function itemIcon(id)
    local get = C_Item and C_Item.GetItemIconByID or GetItemIcon
    return get and get(id) or 134400
end

local function refreshGearChoices()
    local intent = ns.Intent(editor.id, ns.mine[editor.id])
    for code, b in pairs(editor.choices) do
        local active = intent and (intent.code == code or intent.main == code or intent.off == code)
        b.check:SetShown(active == true)
        b.fill:SetColorTexture(unpack(active and selected or raised))
        b.caption:SetTextColor(unpack(active and primary or muted))
    end
    editor.remove:SetShown(intent ~= nil)
end

function ns.Refresh()
    if ready and frame:IsShown() then
        recount()
        render(false)
        if editor and editor:IsShown() then refreshGearChoices() end
    end
end

local function openGear(id)
    dungeonSearch:ClearFocus()
    lootSearch:ClearFocus()
    if not editor then
        editor = CreateFrame("Button", nil, frame)
        editor:SetAllPoints(frame)
        editor:SetFrameLevel(frame:GetFrameLevel() + 20)
        solid(editor, { .065, .070, .082, .64 })
        editor:SetScript("OnClick", function(self) self:Hide() end)
        local card = CreateFrame("Frame", nil, editor, "BackdropTemplate")
        card:SetSize(426, 220)
        card:SetPoint("CENTER")
        card:EnableMouse(true)
        card:SetBackdrop({ bgFile = paper, edgeFile = paper, edgeSize = 1 })
        card:SetBackdropColor(unpack(panel))
        card:SetBackdropBorderColor(unpack(border))
        local itemHeader = CreateFrame("Button", nil, card)
        itemHeader:SetPoint("TOPLEFT", 16, -12)
        itemHeader:SetSize(332, 48)
        itemHeader:SetScript("OnClick", function(_, mouseButton) linkItemToChat(editor.id, mouseButton) end)
        editor.art = icon(card, 36, 16, 14)
        editor.name = label(card, "GameFontNormalLarge", 64, 14, 284)
        editor.slot = label(card, "GameFontHighlightSmall", 65, 39, 318, muted)
        button(card, "Done", 358, 13, 54, 25, function() editor:Hide() end)
        label(card, "GameFontHighlightSmall", 16, 65, 394, muted):SetText("Choose a priority for either or both specs. Click it again to clear.")
        editor.choices = {}
        local function commit(code)
            local intent = ns.Intent(editor.id, ns.mine[editor.id])
            local main, off = intent and intent.main, intent and intent.off
            if code and code <= 3 then
                if main == code then main = nil else main = code end
                ns.SetNeed(editor.id, ns.GearCode(main, off))
            elseif code and code <= 6 then
                if off == code then off = nil else off = code end
                ns.SetNeed(editor.id, ns.GearCode(main, off))
            else
                ns.SetNeed(editor.id, code)
                editor:Hide()
            end
            refreshGearChoices()
        end
        for group, use in ipairs({ "Main Spec", "Off Spec" }) do
            local top = 92 + (group - 1) * 35
            label(card, "GameFontHighlight", 16, top + 7, 90):SetText(use)
            for col, priority in ipairs({ "BiS", "Upgrade", "Want" }) do
                local code = (group - 1) * 3 + 4 - col
                local b = button(card, priority, 110 + (col - 1) * 100, top, 94, 28, function() commit(code) end)
                selectionMark(b)
                editor.choices[code] = b
                help(b, priority == "BiS" and "Best in Slot" or priority, "Set your " .. use:lower() .. " priority. Click again to clear it.")
            end
        end
        local vanity = button(card, "Vanity", 16, 176, 93, 28, function() commit(7) end)
        help(vanity, "Vanity", "Track for appearance or collection only. This clears both spec priorities.")
        selectionMark(vanity)
        editor.choices[7] = vanity
        editor.remove = button(card, "Remove from wishlist", 255, 176, 155, 28, function() commit(nil) end)
        editor.remove.caption:SetTextColor(.82, .70, .69)
        editor:SetScript("OnKeyDown", function(self, key)
            if InCombatLockdown() then return end
            self:SetPropagateKeyboardInput(key ~= "ESCAPE")
            if key == "ESCAPE" then self:Hide() end
        end)
    end
    editor.id = id
    editor.art:SetTexture(itemIcon(id))
    editor.name:SetText(ns.items[id][1])
    editor.name:SetTextColor(itemColor(id))
    editor.slot:SetText(ns.items[id][2])
    refreshGearChoices()
    editor:EnableKeyboard(not InCombatLockdown())
    if not InCombatLockdown() then editor:SetPropagateKeyboardInput(true) end
    editor:Show()
end

local function showMembersTip(area)
    local entry = area:GetParent().entry
    if not entry or not entry.members then return end
    GameTooltip:SetOwner(area, "ANCHOR_LEFT")
    GameTooltip:SetText(ns.items[entry.id][1], itemColor(entry.id))
    for _, member in ipairs(entry.members) do
        GameTooltip:AddDoubleLine(member.name, summary(member.intent, entry.id),
            primary[1], primary[2], primary[3], muted[1], muted[2], muted[3])
    end
    GameTooltip:Show()
end

local function makeLoot(parent, w, h)
    local row = CreateFrame("Button", nil, parent)
    row:SetScript("OnClick", function(self, mouseButton) linkItemToChat(self.entry and self.entry.id, mouseButton) end)
    row:SetSize(w, h - 1)
    row:EnableMouse(true)
    row.fill = solid(row, ink)
    row.trackedMark = box(row, 0, 3, 3, h - 7, seaGlass)
    row.art = icon(row, 29, 8, 4)
    row.name = label(row, "GameFontHighlight", 45, 4, w - 238)
    row.meta = label(row, "GameFontHighlightSmall", 45, 21, w - 237, muted)
    row.slot = label(row, "GameFontHighlightSmall", w - 338, 21, 153, muted)
    row.slot:SetJustifyH("RIGHT")
    row.heading = label(row, "GameFontNormal", 11, 12, w - 180, primary)
    row.note = label(row, "GameFontHighlightSmall", w - 163, 13, 83, muted)
    row.note:SetJustifyH("RIGHT")
    row.memberCount = label(row, "GameFontHighlightSmall", w - 351, 13, 180, muted)
    row.memberCount:SetJustifyH("RIGHT")
    row.gear = button(row, "Track gear", w - 171, 5, 165, 27, function()
        openGear(row.entry.id)
    end)
    row.gear.caret = addCaret(row.gear)
    help(row.gear, "Equipment wishlist", "Set priorities for Main Spec and Off Spec, or track this item for Vanity.")
    row.drops = {}
    for i, text in ipairs({ "Want", "Need" }) do
        local b = button(row, text, w - (i == 2 and 171 or 86), 5, 80, 27, function()
            local id = row.entry.id
            local currentIntent = ns.Intent(id, ns.mine[id])
            if currentIntent and currentIntent.code == i then ns.SetNeed(id, nil)
            else ns.SetNeed(id, i) end
        end)
        help(b, text, (i == 2 and "Required for a quest, unlock, craft, or other goal." or "Something you would like to pick up.") ..
            " Click the selected priority again to remove it.")
        selectionMark(b)
        row.drops[i] = b
    end
    row.members = CreateFrame("Frame", nil, row)
    row.members:SetSize(196, h - 1)
    row.members:SetPoint("TOPRIGHT", -8, 0)
    row.members:EnableMouse(true)
    row.members.caption = row.members:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.members.caption:SetJustifyH("RIGHT")
    row.members.caption:SetWidth(196)
    row.members.caption:SetWordWrap(false)
    row.members.hint = label(row.members, "GameFontHighlightSmall", 0, 20, 196, muted)
    row.members.hint:SetJustifyH("RIGHT")
    row.members.hint:SetText("Hover for names")
    row.members:SetScript("OnEnter", showMembersTip)
    row.members:SetScript("OnLeave", GameTooltip_Hide)
    row.members:SetScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    row.whisper = button(row, "Whisper", w - 68, 6, 62, 25, function()
        if row.entry and row.entry.who then ChatFrameUtil.SendTell(row.entry.who) end
    end)
    row:SetScript("OnEnter", itemTip)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

local function paintLoot(row, e, index)
    local isItem = e.id ~= nil
    row.members:SetShown(e.members ~= nil)
    if e.members then
        local count = #e.members
        local caption = row.members.caption
        caption:ClearAllPoints()
        caption:SetPoint("RIGHT", 0, count > 1 and 7 or 0)
        caption:SetText(count == 1 and e.members[1].name or plural(count, "player", "players"))
        caption:SetTextColor(unpack(count > 1 and accent or primary))
        row.members.hint:SetShown(count > 1)
        if GameTooltip:IsOwned(row.members) then showMembersTip(row.members) end
    end
    row.art:SetShown(isItem)
    row.name:SetShown(isItem)
    row.meta:SetShown(isItem)
    row.heading:SetShown(not isItem)
    row.whisper:SetShown(e.who ~= nil and e.who ~= ns.me and ns.Presence(e.who) == "Online")
    local editable = isItem and mode ~= "Guild needs"
    local item = isItem and ns.items[e.id]
    local intent = isItem and ns.Intent(e.id, e.rank)
    row.trackedMark:SetShown(intent ~= nil and isItem)
    row.gear:SetShown(editable and item.gear)
    if editable and item.gear then
        row.gear.caption:SetText(intent and summary(intent, e.id) or "Track gear")
        row.gear.caret:SetShown(intent ~= nil)
        row.gear.fill:SetColorTexture(unpack(intent and selected or raised))
        row.gear.caption:SetTextColor(unpack(intent and priorityColors[intent.priority] or primary))
    end
    for code, b in ipairs(row.drops) do
        b:SetShown(editable and not item.gear)
        if editable and not item.gear then
            local active = intent ~= nil and intent.code == code
            b.check:SetShown(active)
            local color = code == 2 and seaGlass or accent
            b.fill:SetColorTexture(unpack(active and selected or raised))
            b.caption:SetTextColor(unpack(active and color or muted))
        end
    end
    row.note:SetText(e.presence or "")
    row.slot:SetShown(isItem)
    row.memberCount:SetText(e.count or "")
    if isItem then
        row.fill:SetColorTexture(unpack(intent and tracked or (index % 2 == 0 and ink or stripe)))
        row.art:SetTexture(itemIcon(e.id))
        row.name:SetText(item[1])
        row.name:SetTextColor(itemColor(e.id))
        row.meta:SetWidth(e.source and 224 or 375)
        row.meta:SetText(e.source or item[2])
        row.slot:SetText(e.source and item[2] or "")
    else
        row.fill:SetColorTexture(unpack(raised))
        row.heading:SetWidth(row:GetWidth() - (e.who and 365 or 24))
        row.heading:SetText(e.header)
    end
end

local function fit()
    frame:SetScale(math.min(1, (UIParent:GetWidth() - 16) / W, (UIParent:GetHeight() - 16) / H))
end

local function makeGuide()
    local page = box(frame, 14, 102, 878, 447, panel)
    label(page, "GameFontNormalLarge", 24, 22, 830):SetText("Using In Dire Need")
    local function section(y, heading, copy)
        label(page, "GameFontNormal", 25, y, 175, seaGlass):SetText(heading)
        local description = label(page, "GameFontHighlight", 208, y, 640, primary)
        description:SetWordWrap(true)
        description:SetText(copy)
    end
    section(70, "Find a drop", "Choose a dungeon in Dungeon loot. Drops are grouped by boss. Search by name or slot, or check an item type. With chat open, Shift-click an item name or icon to link it.")
    section(134, "Track equipment", "Click Track gear. Choose BiS (Best in Slot), Upgrade or Want for Main Spec, Off Spec or both. Click a selected priority again to clear it. Vanity tracks appearance and clears both spec choices.")
    section(213, "Track other drops", "Need a drop for a quest or recipe? Mark it Need. Use Want for an optional pickup. Click the same choice again to take it off your list.")
    section(277, "Edit your wishlist", "In My wishlist, search or filter to find a drop across dungeons. Click its priority to edit it. When you receive a tracked item, it leaves your list and a message appears in chat.")
    section(341, "Plan a guild run", "Guild needs groups drops by boss. Hover over a name or player count beside a drop to see who needs it and their priorities. Click a dungeon member count for the whole group. Use Whisper to ask an online guildmate along.")
    label(page, "GameFontHighlightSmall", 25, 416, 828, muted):SetText("Open the board with /dn or the minimap button. Drag the button to move it around the map.")
    page:Hide()
    return page
end

local function makeNavigation()
    local mast = box(frame, 1, 1, W - 2, 53, panel)
    mast:EnableMouse(true)
    mast:RegisterForDrag("LeftButton")
    mast:SetScript("OnDragStart", function() frame:StartMoving() end)
    mast:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    local mark = icon(mast, 33, 15, 10)
    mark:SetTexCoord(0, 1, 0, 1)
    mark:SetTexture(emblem)
    label(mast, "GameFontNormalLarge", 60, 17, 420, primary):SetText("In Dire Need")
    button(mast, "Close", W - 72, 14, 54, 25, function() frame:Hide() end)
    for i, name in ipairs({ "Dungeon loot", "My wishlist", "Guild needs" }) do
        local tab = button(frame, name, 14 + (i - 1) * 125, 62, 120, 29, function() switch(name) end)
        tab.line = box(tab, 0, 27, 120, 2, accent)
        tabs[name] = tab
    end
    local helpTab = button(frame, "Help", W - 78, 62, 64, 29, function() switch("Help") end)
    helpTab.line = box(helpTab, 0, 27, 64, 2, accent)
    tabs.Help = helpTab
end

local function makeDetailHeader()
    crest = icon(body, 44, 12, 10)
    title = label(body, "GameFontNormalLarge", 68, 11, 550, primary)
    subtitle = label(body, "GameFontHighlightSmall", 69, 37, 333, muted)
    interest = label(body, "GameFontHighlightSmall", 405, 37, 213, muted)
    interest:SetJustifyH("RIGHT")
    rosterButton = button(body, "", 471, 31, 147, 24, function()
        if rosterView then rosterView = nil else rosterView = { dungeon = current } end
        renderDetail(true)
    end)
end

local function build()
    frame = CreateFrame("Frame", "InDireNeedBoard", UIParent, "BackdropTemplate")
    frame:Hide()
    frame:SetSize(W, H)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:SetBackdrop({ bgFile = paper, edgeFile = paper, edgeSize = 1 })
    frame:SetBackdropColor(unpack(canvas))
    frame:SetBackdropBorderColor(unpack(border))
    table.insert(UISpecialFrames, "InDireNeedBoard")
    makeNavigation()
    guide = makeGuide()
    workspace = CreateFrame("Frame", nil, frame)
    workspace:SetAllPoints(frame)
    needsToolbar = box(workspace, 14, 102, 878, 38, panel)
    needsSearch = field(needsToolbar, "Search dungeons, members, items or bosses", 7, 5, 273, function() render(true) end)
    rail = box(workspace, 14, 102, 237, 447, panel)
    dungeonSearch = field(rail, "Find a dungeon or wing", 6, 7, 225, function() render(true) end)
    dungeonCount = label(rail, "GameFontHighlight", 10, 12, 217, primary)
    sidebar = list(rail, 0, 45, 237, 40, 10, makeDungeon, paintDungeon)
    body = box(workspace, 260, 102, 632, 447, panel)
    makeDetailHeader()
    lootSearch = field(body, "Find a boss, item or equipment slot", 9, 63, 614, function()
        if filters[mode] then render(true) else renderDetail(true) end
    end)
    makeFilters()
    makeLootFilters(body)
    detail = list(body, 4, 139, 624, 38, 8, makeLoot, paintLoot, 9)
    frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    frame:SetScript("OnEvent", function(self, _, id, success)
        if not requestedQuality[id] or not success then return end
        if not self:IsShown() then return end
        for _, row in ipairs(detail.rows) do
            if row.entry and row.entry.id == id then
                row.name:SetTextColor(itemColor(id))
                if GameTooltip:IsOwned(row) then itemTip(row) end
            end
        end
        if editor and editor:IsShown() and editor.id == id then editor.name:SetTextColor(itemColor(id)) end
    end)
    empty = label(detail, "GameFontHighlight", 24, 101, 562, muted)
    empty:SetJustifyH("CENTER")
    empty:SetWordWrap(true)
    action = button(detail, "Browse dungeon loot", 227, 140, 158, 29, function()
        if hasFilters() or dungeonSearch:GetText() ~= "" or searchField():GetText() ~= "" then clearFilters()
        else switch("Dungeon loot") end
    end)
    footer = label(workspace, "GameFontHighlightSmall", 17, 559, W - 34, muted)
    selectedDungeon[mode] = ns.character.lastDungeon
    if not selectedDungeon[mode] then
        local level = UnitLevel("player")
        for _, d in ipairs(ns.dungeons) do
            if d.minLevel <= level then
                selectedDungeon[mode] = d.name
                break
            end
        end
    end
    frame:SetScript("OnShow", function() fit() recount() render(true) end)
    frame:SetScript("OnHide", function()
        if editor then editor:Hide() end
        needsSearch:ClearFocus()
        dungeonSearch:ClearFocus()
        lootSearch:ClearFocus()
    end)
    layoutTab()
    ready = true
end

function InDireNeed_Toggle()
    if not ns.me then return end
    if not frame then build() end
    frame:SetShown(not frame:IsShown())
end

SLASH_INDIRENEED1 = "/direneed"
SLASH_INDIRENEED2 = "/idn"
SLASH_INDIRENEED3 = "/dn"
SlashCmdList.INDIRENEED = InDireNeed_Toggle

function ns.InitMinimap()
    if not Minimap or InDireNeedMinimapButton then return end
    local launcher = CreateFrame("Button", "InDireNeedMinimapButton", Minimap)
    launcher:SetSize(31, 31)
    launcher:SetFrameStrata("MEDIUM")
    launcher:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    launcher:RegisterForDrag("LeftButton")
    local mark = launcher:CreateTexture(nil, "ARTWORK")
    mark:SetAllPoints()
    mark:SetTexture(emblem)
    launcher:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local function placeLauncher()
        local angle = tonumber(ns.character.minimapAngle) or math.rad(145)
        local x, y = math.cos(angle), math.sin(angle)
        if GetMinimapShape and GetMinimapShape() == "SQUARE" then
            local edge = math.max(math.abs(x), math.abs(y))
            x, y = x / edge, y / edge
        end
        launcher:ClearAllPoints()
        launcher:SetPoint("CENTER", Minimap, "CENTER", x * (Minimap:GetWidth() / 2 + 4), y * (Minimap:GetHeight() / 2 + 4))
    end
    launcher:SetScript("OnClick", InDireNeed_Toggle)
    launcher:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            if not mx then return end
            local x, y = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            ns.character.minimapAngle = math.atan2(y / scale - my, x / scale - mx)
            placeLauncher()
        end)
    end)
    launcher:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    help(launcher, "In Dire Need", "Click to open or close. Drag to move around the minimap.")
    Minimap:HookScript("OnSizeChanged", placeLauncher)
    placeLauncher()
end
