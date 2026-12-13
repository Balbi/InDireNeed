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
local pages, makePage, activePage = {}, {}, nil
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
local groups = {}
for _, d in ipairs(ns.dungeons) do groups[#groups + 1] = d end
for _, d in ipairs(ns.tiers) do groups[#groups + 1] = d end
-- Keep tokens with unconfirmed bosses accessible in personal and guild wishlists.
groups[#groups + 1] = {
    name = "Raid tokens", tier = "Tier 1", order = #ns.tiers + 1, levels = "60",
    icon = "Interface\\Icons\\INV_Misc_QuestionMark",
    bosses = { { "Drop location unconfirmed", 279034, 279035, 279036, 279037, 279038, 279039 } },
}
for _, d in ipairs(groups) do
    local low, high = d.levels:match("^(%d+)%D+(%d+)")
    d.minLevel = tonumber(low or d.levels:match("%d+")) or 0
    d.maxLevel = tonumber(high) or d.minLevel
    d.ids, d.count = {}, 0
    for _, boss in ipairs(d.bosses) do
        for i = 2, #boss do
            local id = boss[i]
            if not d.ids[id] then
                d.ids[id], d.count = {}, d.count + 1
                -- Keep known dungeon drops under their actual encounters in wishlists.
                if not d.tier or not sources[id] then
                    sources[id] = sources[id] or {}
                    table.insert(sources[id], d)
                end
            end
            table.insert(d.ids[id], boss[1])
        end
    end
end

local classPicker, acquisition
local tierClass = "Druid"
local classes = { "Druid", "Hunter", "Mage", "Paladin", "Priest", "Rogue", "Shaman", "Warlock", "Warrior" }
local tokenFamily = { Druid = "Warden", Hunter = "Warden", Mage = "Warden", Paladin = "Sentinel", Priest = "Sentinel", Rogue = "Sentinel", Shaman = "Harbinger", Warlock = "Harbinger", Warrior = "Harbinger" }
local tokensByFamily = {
    Warden = { Head = 279031, Shoulder = 279028, Chest = 279024, Hands = 279034, Legs = 279037, Feet = 279040 },
    Sentinel = { Head = 279032, Shoulder = 279029, Chest = 279025, Hands = 279035, Legs = 279038, Feet = 279041 },
    Harbinger = { Head = 279033, Shoulder = 279030, Chest = 279026, Hands = 279036, Legs = 279039, Feet = 279042 },
}
local tokenForReward = {}
for _, set in ipairs(ns.tiers) do
    if set.tier == "Tier 1" then
        for id in pairs(set.ids) do
            local slot = ns.items[id][2]:match("^[^,]+")
            tokenForReward[id] = tokensByFamily[tokenFamily[set.class]][slot]
        end
    end
end
local upgradeQuest = {
    Wrist = "An Earnest Proposition", Hands = "Just Compensation", Waist = "Just Compensation",
    Shoulder = "Anthion's Parting Words", Feet = "Anthion's Parting Words", Legs = "Anthion's Parting Words",
    Head = "Saving the Best for Last", Chest = "Saving the Best for Last",
}
local raidTokenSource = {
    Head = "Onyxia (Onyxia's Lair)", Shoulder = "Kathris the Haunted (Hyjal Summit)",
    Chest = "The Wild King (Hyjal Summit)", Feet = "Tracker Stillwind (Hyjal Summit)",
}
local function tierGuide(d)
    if d.tier == "Tier 0" then return "Collect dungeon drops. The belt, bracers and gloves can also be traded or bought at auction." end
    if d.tier == "Tier 0.5" then return "At level 58, bring your Tier 0 bracers to Deliana in Ironforge or Mokvar in Orgrimmar. Upgrade the remaining slots as their quests unlock." end
    return "Take a corrupted " .. tokenFamily[d.class] .. " token to Loren Ravenlock near the summit of Mount Hyjal. Complete the quest for that slot."
end

local function pieceSource(d, id)
    local slot = ns.items[id][2]:match("^[^,]+")
    if d.tier == "Tier 0.5" then return upgradeQuest[slot] end
    if d.tier == "Tier 1" then return raidTokenSource[slot] or "Token drop location unconfirmed" end
    local locations = {}
    for _, instance in ipairs(sources[id] or {}) do
        if not instance.tier then
            locations[#locations + 1] = table.concat(instance.ids[id], ", ") .. " (" .. instance.name .. ")"
        end
    end
    return #locations > 0 and table.concat(locations, "\n") or "Dungeon drop"
end
local tierOrder = { ["Tier 0"] = 1, ["Tier 0.5"] = 2, ["Tier 1"] = 3 }
local function groupOrder(a, b)
    local ta, tb = tierOrder[a.tier] or 0, tierOrder[b.tier] or 0
    if ta ~= tb then return ta < tb end
    if a.tier and b.tier then return a.order < b.order end
    if a.minLevel ~= b.minLevel then return a.minLevel > b.minLevel end
    if a.maxLevel ~= b.maxLevel then return a.maxLevel > b.maxLevel end
    return a.name < b.name
end
table.sort(groups, groupOrder)
table.sort(ns.dungeons, groupOrder)

-- Each palette supplies the window, panel, navigation accent and wishlist accent.
local function rgb(hex)
    return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
end

local function mix(a, b, amount)
    local result = {}
    for i = 1, 3 do result[i] = a[i] + (b[i] - a[i]) * amount end
    return result
end

local function palette(name, baseHex, panelHex, accentHex, needHex)
    local base, surface, highlight, need = rgb(baseHex), rgb(panelHex), rgb(accentHex), rgb(needHex)
    return { name = name, [canvas] = base, [panel] = surface, [accent] = highlight, [seaGlass] = need,
        [ink] = mix(base, surface, .5), [stripe] = mix(base, surface, .78),
        [border] = mix(surface, highlight, .24), [raised] = mix(surface, highlight, .10),
        [selected] = mix(surface, highlight, .22), [tracked] = mix(surface, need, .13) }
end

local themes = {
    palette("Graphite", "191B20", "272B32", "AEC2DA", "ACD3CE"),
    palette("Midnight", "101621", "1B2738", "91B9EB", "8ED0CB"),
    palette("Storm Peaks", "182027", "283641", "B3D2E6", "A8DAD0"),
    palette("Nordrassil", "121C19", "21342A", "A4CAA2", "D0D7A5"),
    palette("Dreamgrove", "1C2017", "303725", "BCCE95", "A6D1B6"),
    palette("Moonwell", "111F23", "1D343B", "88CCD1", "B5D5AD"),
    palette("Dalaran", "201925", "322739", "C4ADE4", "DCB2C9"),
    palette("Nightborne", "17182B", "282940", "A4A9EE", "B5CDE1"),
    palette("Duskwood", "1E1B23", "302B36", "B9B0C9", "A3C5B9"),
    palette("Blackforge", "211A18", "382B27", "D8AC92", "D2BD94"),
    palette("Sandstone", "211F1A", "363229", "D3C39F", "B2C6A5"),
    palette("Briar Rose", "241A20", "382931", "D6A6B8", "C7B9D9"),
}
local function currentTheme()
    for _, theme in ipairs(themes) do
        if theme.name == ns.options.theme then return theme end
    end
    return themes[1]
end

local surfaces, themedWidgets = {}, {}
for role in pairs(themes[1]) do
    if type(role) == "table" then surfaces[role] = {} end
end

local function bindColor(widget, method, role)
    widget[method](widget, unpack(role))
    if surfaces[role] then
        themedWidgets[#themedWidgets + 1] = { widget, method, role }
    end
end

local function applyTheme()
    local theme = currentTheme()
    for role, textures in pairs(surfaces) do
        role[1], role[2], role[3] = unpack(theme[role])
        for _, tex in ipairs(textures) do tex:SetColorTexture(unpack(role)) end
    end
    for _, binding in ipairs(themedWidgets) do
        local widget, method, role = unpack(binding)
        widget[method](widget, unpack(role))
    end
end

local function solid(parent, color, layer)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND")
    tex:SetColorTexture(unpack(color))
    tex:SetAllPoints()
    if surfaces[color] then table.insert(surfaces[color], tex) end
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
    bindColor(t, "SetTextColor", color or primary)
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
    local glass = e:CreateTexture(nil, "ARTWORK")
    glass:SetSize(14, 14)
    glass:SetPoint("LEFT", 7, 0)
    glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    glass:SetDesaturated(true)
    glass:SetVertexColor(unpack(muted))
    e:SetTextInsets(26, 8, 0, 0)
    e.hint = label(e, "GameFontHighlightSmall", 26, 8, w - 34, muted)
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
    bindColor(thumb, "SetVertexColor", border)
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
    local allTypes = d.tier or not next(selectedTypes)
    local ownedTotal = 0
    local getCount = C_Item.GetItemCount or GetItemCount
    for _, boss in ipairs(d.bosses) do
        local header, ownedCount = nil, 0
        local bossMatch = matches(boss[1], query)
        if d.raidSize and #boss == 1 and bossMatch and allTypes then
            rows[#rows + 1] = { header = boss[1], pendingLoot = true }
        end
        for i = 2, #boss do
            local id = boss[i]
            local item = ns.items[id]
            local owned = d.tier and getCount and (getCount(id, true) or 0) > 0
            if owned then ownedCount = ownedCount + 1 end
            if (allTypes or selectedTypes[item.category]) and (bossMatch or matches(item[1], query) or matches(item[2], query)) then
                if not seen[id] then seen[id], count = true, count + 1 end
                if not d.tier and not header then
                    header = { header = boss[1] }
                    rows[#rows + 1] = header
                end
                rows[#rows + 1] = { id = id, rank = ns.mine[id], owned = owned, acquisition = d.tier and pieceSource(d, id) }
            end
        end
        if d.tier then
            ownedTotal = ownedTotal + ownedCount
        end
    end
    return rows, count, ownedTotal
end

local function browsingLoot()
    return mode == "Dungeon loot" or mode == "Raid loot" or mode == "Tier Gear"
end

local function hasFilters()
    if mode == "Tier Gear" then return false end
    if browsingLoot() then return next(selectedTypes) ~= nil end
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
        if browsingLoot() then
            local count, owned
            rows, count, owned = lootRows(current, query)
            local drops = plural(current.count, "drop", "drops")
            if count ~= current.count then drops = count .. " of " .. drops end
            if current.tier then
                local tracked = 0
                for id in pairs(current.ids) do
                    if ns.mine[id] then tracked = tracked + 1 end
                end
                acquisition:SetText(tierGuide(current))
                subtitle:SetText(owned .. " of " .. current.count .. " owned")
                interest:SetText(plural(tracked, "piece tracked", "pieces tracked"))
            else
                subtitle:SetText(current.raidSize and (current.raidSize .. "-player raid, " .. drops .. " reported") or ("Level " .. current.levels .. ", " .. drops))
                interest:SetText(plural(guildCounts[current] or 0, "member interested", "members interested"))
            end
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
    local browsing = browsingLoot()
    lootBar:SetShown(browsing and mode ~= "Tier Gear")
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
    local activeTab = activePage or mode
    for name, tab in pairs(tabs) do
        tab.fill:SetColorTexture(unpack(name == activeTab and selected or canvas))
        tab.caption:SetTextColor(unpack(name == activeTab and primary or muted))
        tab.line:SetShown(name == activeTab)
    end
    if activePage then
        local page = pages[activePage]
        if page and page.Refresh then page:Refresh(reset) end
        return
    end
    if reset then rosterView = nil end
    local rows, preferred, previous, selectedIndex = {}, nil, current, 1
    indexNeeds(searchField():GetText():lower())
    local query = dungeonSearch:GetText():lower()
    for _, d in ipairs(groups) do
        local eligible = (mode == "Dungeon loot" and not d.raidSize and not d.tier) or (mode == "Tier Gear" and d.class == tierClass) or (mode == "Raid loot" and d.raidSize) or (mode == "Guild needs" and ns.guildKey and results[d])
            or (mode == "My wishlist" and results[d])
        if eligible and matches(d.name, query) then
            rows[#rows + 1] = d
            if d.name == selectedDungeon[mode] then preferred, selectedIndex = d, #rows end
        end
    end
    local hasRaid, hasTier = false, false
    for _, d in ipairs(rows) do
        hasRaid = hasRaid or d.raidSize
        hasTier = hasTier or d.tier
    end
    dungeonCount:SetText(hasTier and plural(#rows, "group", "groups") or hasRaid and plural(#rows, "instance", "instances") or plural(#rows, "dungeon", "dungeons"))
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
    footer:SetText(ns.guildName and ("Shared with In Dire Need users in " .. ns.guildName) or "Join a guild to share your wishlist.")
end

local function clearFilters()
    if filters[mode] then filters[mode] = {} elseif mode ~= "Tier Gear" then selectedTypes = {} end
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
    dungeonSearch.holder:SetShown(not needs and mode ~= "Tier Gear")
    classPicker:SetShown(mode == "Tier Gear")
    classPicker.caption:SetText(tierClass)
    acquisition:SetShown(mode == "Tier Gear")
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
    if activePage then pages[activePage]:Hide() end
    activePage = nil
    if name == "Help" or makePage[name] then
        activePage = name
        if not pages[name] then pages[name] = name == "Help" and guide or makePage[name]() end
        workspace:Hide()
        searchField():ClearFocus()
        dungeonSearch:ClearFocus()
        pages[name]:Show()
        render(false)
        return
    end
    workspace:Show()
    if name == mode then render(false) return end
    local sameKind = current and ((name == "Raid loot" and current.raidSize) or (name == "Dungeon loot" and not current.raidSize and not current.tier))
    if current and (sameKind or name == "My wishlist" or (name == "Guild needs" and not selectedDungeon[name])) then
        selectedDungeon[name] = current.name
    end
    searchField():ClearFocus()
    dungeonSearch:ClearFocus()
    if filters[mode] then savedQueries[mode] = needsSearch:GetText() end
    mode = name
    lootSearch.hint:SetText(mode == "Tier Gear" and "Find an item or equipment slot" or "Find a boss, item or equipment slot")
    dungeonSearch.hint:SetText(mode == "Raid loot" and "Find a raid" or "Find a dungeon or wing")
    ready = false
    dungeonSearch:SetText("")
    searchField():SetText(savedQueries[mode] or "")
    ready = true
    layoutTab()
    needsSearch.hint:SetText(mode == "My wishlist" and "Search instances, items or bosses" or "Search instances, members, items or bosses")
    render(true)
end

local function makeDungeon(parent, w, h)
    local function selectDungeon(d, showMembers)
        selectedDungeon[mode] = d.name
        current = d
        rosterView = showMembers and { dungeon = d } or nil
        if not d.raidSize and not d.tier then ns.character.lastDungeon = d.name end
        sidebar:Paint()
        renderDetail(true)
    end
    local b = button(parent, "", 0, 0, w, h - 1, function(self) selectDungeon(self.entry) end)
    b.members = button(b, "", w - 93, 18, 87, 19, function() selectDungeon(b.entry, true) end)
    b:ClearAllPoints()
    b.art = icon(b, 29, 7, 5)
    b.name = label(b, "GameFontHighlight", 43, 4, w - 47)
    b.tierBadge = box(b, 42, 20, 58, 16, raised)
    b.tierText = label(b.tierBadge, "GameFontHighlightSmall", 0, 1, 58, accent)
    b.tierText:SetJustifyH("CENTER")
    b.meta = label(b, "GameFontHighlightSmall", 43, 22, 75, muted)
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
    row.tierBadge:SetShown(d.tier ~= nil)
    row.tierText:SetText(d.tier or "")
    row.meta:SetShown(not d.tier)
    row.meta:SetText(d.raidSize and (d.raidSize .. "-player raid") or ("Lv. " .. d.levels))
    row.count:SetText(mode == "Tier Gear" and plural(d.count, "piece", "pieces") or n > 0 and note or "")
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

local dressingRoomHooked = false
local function modifiedItemClick(id, mouseButton)
    if not id or mouseButton ~= "LeftButton" then return end
    local chatLink = IsModifiedClick("CHATLINK")
    if not chatLink and not IsModifiedClick("DRESSUP") then return end
    id = ns.LinkID(id)
    local _, link = C_Item.GetItemInfo(id)
    if not link then
        local r, g, b = itemColor(id)
        link = ("|cff%02x%02x%02x|Hitem:%d|h[%s]|h|r"):format(
            math.floor(r * 255 + .5), math.floor(g * 255 + .5), math.floor(b * 255 + .5), id, ns.items[id][1])
    end
    if chatLink then
        ChatFrameUtil.InsertLink(link)
    else
        DressUpItemLink(link)
        if DressUpFrame and DressUpFrame:IsShown() then
            -- Keep the native preview visible above our centered board.
            frame:SetFrameStrata("LOW")
            if not dressingRoomHooked then
                DressUpFrame:HookScript("OnHide", function() frame:SetFrameStrata("DIALOG") end)
                dressingRoomHooked = true
            end
        end
    end
end

local function itemTip(row)
    local e = row.entry
    if not e or not e.id then return end
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetHyperlink("item:" .. ns.LinkID(e.id))
    if not GameTooltip:GetItem() then GameTooltip:SetText(ns.items[e.id][1], itemColor(e.id)) end
    if e.acquisition then GameTooltip:AddLine(e.acquisition, muted[1], muted[2], muted[3], true) end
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
        bindColor(tick, "SetVertexColor", accent)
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

local function offerToken(reward)
    local token = tokenForReward[reward]
    if not token or ns.mine[token] then return end
    local key = "INDIRENEED_TRACK_TOKEN"
    if not StaticPopupDialogs[key] then
        StaticPopupDialogs[key] = {
            text = "Also track %s as Need for %s?",
            button1 = YES, button2 = NO, timeout = 0, whileDead = true, hideOnEscape = true,
            OnAccept = function(_, item)
                local required = tokenForReward[item]
                if ns.mine[item] and not ns.mine[required] then ns.SetNeed(required, 2) end
            end,
        }
    end
    StaticPopup_Show(key, ns.items[token][1], ns.items[reward][1], reward)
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
        bindColor(card, "SetBackdropColor", panel)
        bindColor(card, "SetBackdropBorderColor", border)
        local itemHeader = CreateFrame("Button", nil, card)
        itemHeader:SetPoint("TOPLEFT", 16, -12)
        itemHeader:SetSize(332, 48)
        itemHeader:SetScript("OnClick", function(_, mouseButton) modifiedItemClick(editor.id, mouseButton) end)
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
            if not intent and ns.mine[editor.id] then offerToken(editor.id) end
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
    row:SetScript("OnClick", function(self, mouseButton) modifiedItemClick(self.entry and self.entry.id, mouseButton) end)
    row:SetSize(w, h - 1)
    row:EnableMouse(true)
    row.fill = solid(row, ink)
    row:SetHighlightTexture(paper)
    row:GetHighlightTexture():SetVertexColor(unpack(hover))
    row.sectionLine = box(row, 0, 8, 2, h - 17, accent)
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
    row.sectionLine:SetShown(not isItem and not e.who)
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
    row.memberCount:SetText(e.pendingLoot and "No drops reported yet" or e.count or "")
    if isItem then
        row.fill:SetColorTexture(unpack(intent and tracked or (index % 2 == 0 and ink or stripe)))
        row.art:SetTexture(itemIcon(e.id))
        row.name:SetText(item[1])
        row.name:SetTextColor(itemColor(e.id))
        row.meta:SetWidth((e.source or e.acquisition) and 235 or 375)
        row.meta:SetText(e.acquisition and e.acquisition:match("[^\n]+") or e.source or item[2])
        row.slot:SetText(e.owned and (item[2] .. " (owned)") or (e.source or e.acquisition) and item[2] or "")
    else
        row.fill:SetColorTexture(unpack(raised))
        row.heading:SetWidth(row:GetWidth() - (e.who and 365 or 24))
        row.heading:SetText(e.header)
    end
end

local function fit()
    frame:SetScale(math.min(1, (UIParent:GetWidth() - 16) / W, (UIParent:GetHeight() - 16) / H))
end

makePage.Members = function()
    local page = box(frame, 14, 102, 878, 447, canvas)
    local rail = box(page, 0, 0, 237, 447, panel)
    local pane = box(page, 246, 0, 632, 447, panel)
    local chosen, previous
    local search = field(rail, "Find a guild member", 6, 7, 225, function() page:Refresh(true) end)
    page:SetScript("OnHide", function() search:ClearFocus() end)
    local heading = label(pane, "GameFontNormalLarge", 14, 12, 600)
    local meta = label(pane, "GameFontHighlightSmall", 15, 37, 590, muted)
    local emptyText = label(pane, "GameFontHighlight", 15, 90, 600, muted)
    local function makeMember(parent, width, height)
        local row = button(parent, "", 0, 0, width, height - 1, function(self)
            chosen = self.entry
            page:Refresh(false)
        end)
        row:ClearAllPoints()
        row.name = label(row, "GameFontHighlight", 10, 4, width - 18)
        row.status = label(row, "GameFontHighlightSmall", 10, 21, width - 18, muted)
        return row
    end
    local directory = list(rail, 0, 45, 237, 39, 10, makeMember, function(row, who)
        row.fill:SetColorTexture(unpack(who == chosen and selected or ink))
        row.name:SetText(who)
        row.status:SetText(ns.Presence(who))
    end)
    local function makeDrop(parent, width, height)
        local row = CreateFrame("Button", nil, parent)
        row:SetSize(width, height - 1)
        row.fill = solid(row, ink)
        row.art = icon(row, 28, 7, 4)
        row.name = label(row, "GameFontHighlight", 44, 3, width - 242)
        row.source = label(row, "GameFontHighlightSmall", 44, 20, width - 233, muted)
        row.priority = label(row, "GameFontHighlightSmall", width - 206, 12, 196, seaGlass)
        row.priority:SetJustifyH("RIGHT")
        row.section = label(row, "GameFontNormal", 10, 10, width - 20)
        row:SetScript("OnEnter", itemTip)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:SetScript("OnClick", function(self, mouse) modifiedItemClick(self.entry and self.entry.id, mouse) end)
        return row
    end
    local drops = list(pane, 4, 66, 624, 37, 10, makeDrop, function(row, e, index)
        row.fill:SetColorTexture(unpack(e.id and (index % 2 == 0 and ink or stripe) or raised))
        row.art:SetShown(e.id ~= nil)
        row.section:SetText(e.header or "")
        row.name:SetText(e.id and ns.items[e.id][1] or "")
        row.source:SetText(e.source or "")
        row.priority:SetText(e.id and summary(e.intent, e.id) or "")
        if e.id then
            row.art:SetTexture(itemIcon(e.id))
            row.name:SetTextColor(itemColor(e.id))
        end
    end)
    function page:Refresh(reset)
        local names, keep = {}, false
        local query = search:GetText():lower()
        for _, who in ipairs(ns.MemberNames(lists)) do
            if matches(who, query) then
                names[#names + 1] = who
                if who == chosen then keep = true end
            end
        end
        if not keep then chosen = names[1] end
        directory:SetRows(names, reset)
        local needs = chosen and lists[chosen]
        local byDungeon, rows, count, groupCount = {}, {}, 0, 0
        local hasRaid, hasTier = false, false
        for id, code in pairs(needs or {}) do
            local intent = ns.Intent(id, code)
            if intent and sources[id] then
                count = count + 1
                for _, d in ipairs(sources[id]) do
                    byDungeon[d] = byDungeon[d] or {}
                    table.insert(byDungeon[d], { id = id, intent = intent, source = table.concat(d.ids[id], ", ") })
                end
            end
        end
        for _, d in ipairs(groups) do
            local items = byDungeon[d]
            if items then
                groupCount = groupCount + 1
                hasTier = hasTier or d.tier
                if d.raidSize then hasRaid = true end
                rows[#rows + 1] = { header = d.name }
                table.sort(items, function(a, b)
                    if a.intent.weight ~= b.intent.weight then return a.intent.weight > b.intent.weight end
                    return ns.items[a.id][1] < ns.items[b.id][1]
                end)
                for _, e in ipairs(items) do rows[#rows + 1] = e end
            end
        end
        heading:SetText(chosen or "Members")
        meta:SetText(chosen and (ns.Presence(chosen) .. "   " .. plural(count, "item", "items") .. " in " .. (hasTier and plural(groupCount, "group", "groups") or hasRaid and plural(groupCount, "instance", "instances") or plural(groupCount, "dungeon", "dungeons"))) or "")
        drops:SetRows(rows, reset or chosen ~= previous)
        previous = chosen
        emptyText:SetShown(count == 0)
        if not ns.guildKey then emptyText:SetText("Join a guild to browse member wishlists.")
        elseif not chosen then emptyText:SetText("No guild members match your search.")
        elseif not needs then emptyText:SetText("This member has not shared a wishlist yet.")
        else emptyText:SetText("This wishlist is empty.") end
    end
    page.drops = drops
    return page
end

-- Keep the canvas, panels and strokes on distinct draw sublevels.
local function drawThemePreview(tile, theme)
    local function rect(depth, left, top, width, height, color)
        local texture = tile:CreateTexture(nil, "ARTWORK", nil, depth)
        texture:SetPoint("TOPLEFT", left, -top)
        texture:SetSize(width, height)
        texture:SetColorTexture(unpack(color))
    end
    rect(0, 2, 2, 154, 44, theme[canvas])
    rect(1, 8, 8, 37, 32, theme[panel])
    rect(2, 8, 11, 2, 10, theme[accent])
    rect(2, 15, 15, 23, 3, theme[accent])
    rect(2, 15, 32, 18, 3, mix(theme[panel], theme[accent], .55))

    local function row(top, background, stroke)
        rect(1, 49, top, 101, 14, background)
        rect(2, 55, top + 5, 60, 3, stroke)
    end
    row(8, theme[raised], theme[accent])
    row(26, theme[tracked], theme[seaGlass])
end

makePage.Settings = function()
    local page = box(frame, 14, 102, 878, 447, canvas)
    local appearance = box(page, 0, 0, 526, 447, panel)
    local preferences = box(page, 536, 0, 342, 447, panel)
    label(appearance, "GameFontNormalLarge", 18, 19, 488):SetText("Appearance")
    label(appearance, "GameFontHighlightSmall", 18, 48, 488, muted):SetText("Choose a palette for all your characters.")
    local tiles, controls = {}, {}
    for i, theme in ipairs(themes) do
        local x = 18 + ((i - 1) % 3) * 166
        local y = 81 + math.floor((i - 1) / 3) * 85
        local tile = button(appearance, theme.name, x, y, 158, 75, function()
            ns.options.theme = theme.name
            applyTheme()
            render(false)
        end)
        tile.caption:ClearAllPoints()
        tile.caption:SetPoint("BOTTOMLEFT", 10, 8)
        drawThemePreview(tile, theme)
        tile.mark = icon(tile, 17, 133, 53)
        tile.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        tile.mark:SetDesaturated(true)
        tiles[i] = tile
    end
    label(preferences, "GameFontNormalLarge", 17, 19, 305):SetText("Preferences")
    label(preferences, "GameFontHighlightSmall", 17, 48, 305, muted):SetText("Chat and minimap")
    local function option(y, key, title, description)
        box(preferences, 17, y - 14, 308, 1, border)
        label(preferences, "GameFontHighlight", 17, y + 5, 235):SetText(title)
        local copy = label(preferences, "GameFontHighlightSmall", 17, y + 34, 292, muted)
        copy:SetWordWrap(true)
        copy:SetText(description)
        controls[key] = button(preferences, "", 267, y, 58, 26, function()
            ns.options[key] = ns.options[key] == false
            if key == "minimap" and InDireNeedMinimapButton then
                InDireNeedMinimapButton:SetShown(ns.options[key])
            end
            render(false)
        end)
    end
    option(99, "guildLoot", "Guild loot notifications", "Show a chat message when a guildmate receives a tracked item.")
    option(199, "personalLoot", "Personal loot confirmations", "Show a chat message when a drop comes off your wishlist.")
    option(299, "minimap", "Minimap button", "Show the pennant on your minimap. /dn opens the board.")
    box(preferences, 17, 377, 308, 1, border)
    local version = label(preferences, "GameFontHighlight", 17, 390, 308)
    local update = label(preferences, "GameFontHighlightSmall", 17, 413, 308, muted)
    function page:Refresh()
        version:SetText("Installed version  " .. (ns.version or "Unknown"))
        update:SetText(ns.newerVersion and ("Newer guild version: " .. ns.newerVersion) or "Checks versions shared by guildmates.")
        local chosen = currentTheme()
        for i, tile in ipairs(tiles) do
            local active = themes[i] == chosen
            tile.fill:SetColorTexture(unpack(active and selected or ink))
            tile.mark:SetShown(active)
            tile.caption:SetTextColor(unpack(active and primary or muted))
        end
        for key, control in pairs(controls) do
            local on = ns.options[key] ~= false
            control.caption:SetText(on and "On" or "Off")
            control.fill:SetColorTexture(unpack(on and selected or ink))
        end
    end
    return page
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
    section(70, "Find a drop", "Browse Dungeon loot or Raid loot by encounter. In Tier Gear, choose a class and tier to see owned pieces and track rewards by slot. Ctrl-click gear to try it on. Shift-click an item to link it in open chat.")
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
    box(frame, 14, 93, W - 28, 1, border)
    for i, name in ipairs({ "Dungeon loot", "Raid loot", "Tier Gear", "My wishlist", "Guild needs", "Members", "Settings" }) do
        local left = name == "Settings" and W - 176 or 14 + (i - 1) * 118
        local width = name == "Settings" and 92 or 113
        local tab = button(frame, name, left, 60, width, 33, function() switch(name) end)
        tab.line = box(tab, 10, 31, width - 20, 2, accent)
        tabs[name] = tab
    end
    local helpTab = button(frame, "Help", W - 78, 60, 64, 33, function() switch("Help") end)
    helpTab.line = box(helpTab, 10, 31, 44, 2, accent)
    tabs.Help = helpTab
end

local function makeDetailHeader()
    box(body, 10, 58, 612, 1, border)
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

local function makeClassPicker()
    if UnitClass then
        local _, token = UnitClass("player")
        if token then tierClass = token:sub(1, 1) .. token:sub(2):lower() end
    end
    classPicker = button(rail, tierClass, 6, 7, 225, 28, function(anchor)
        MenuUtil.CreateContextMenu(anchor, function(_, menu)
            menu:CreateTitle("Class")
            for _, class in ipairs(classes) do
                menu:CreateRadio(class, function() return tierClass == class end, function()
                    tierClass = class
                    classPicker.caption:SetText(class)
                    lootSearch:SetText("")
                    render(true)
                end)
            end
        end)
    end)
    addCaret(classPicker)
end

local function registerBoardEvents()
    frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    frame:RegisterEvent("BAG_UPDATE_DELAYED")
    frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    frame:SetScript("OnEvent", function(self, event, id, success)
        if event ~= "ITEM_DATA_LOAD_RESULT" then
            if ready and self:IsShown() and not activePage and mode == "Tier Gear" then renderDetail(false) end
            return
        end
        if not requestedQuality[id] or not success then return end
        if not self:IsShown() then return end
        for _, row in ipairs(detail.rows) do
            if row.entry and row.entry.id == id then
                row.name:SetTextColor(itemColor(id))
                if GameTooltip:IsOwned(row) then itemTip(row) end
            end
        end
        if activePage == "Members" then
            for _, row in ipairs(pages.Members.drops.rows) do
                if row.entry and row.entry.id == id then row.name:SetTextColor(itemColor(id)) end
            end
        end
        if editor and editor:IsShown() and editor.id == id then editor.name:SetTextColor(itemColor(id)) end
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
    bindColor(frame, "SetBackdropColor", canvas)
    bindColor(frame, "SetBackdropBorderColor", border)
    table.insert(UISpecialFrames, "InDireNeedBoard")
    applyTheme()
    makeNavigation()
    guide = makeGuide()
    workspace = CreateFrame("Frame", nil, frame)
    workspace:SetAllPoints(frame)
    needsToolbar = box(workspace, 14, 102, 878, 38, panel)
    needsSearch = field(needsToolbar, "Search instances, members, items or bosses", 7, 5, 273, function() render(true) end)
    rail = box(workspace, 14, 102, 237, 447, panel)
    dungeonSearch = field(rail, "Find a dungeon or wing", 6, 7, 225, function() render(true) end)
    makeClassPicker()
    dungeonCount = label(rail, "GameFontHighlight", 10, 12, 217, primary)
    sidebar = list(rail, 0, 45, 237, 40, 10, makeDungeon, paintDungeon)
    body = box(workspace, 260, 102, 632, 447, panel)
    makeDetailHeader()
    lootSearch = field(body, "Find a boss, item or equipment slot", 9, 63, 614, function()
        if filters[mode] then render(true) else renderDetail(true) end
    end)
    acquisition = label(body, "GameFontHighlightSmall", 12, 99, 604, muted)
    acquisition:SetWordWrap(true)
    makeFilters()
    makeLootFilters(body)
    detail = list(body, 4, 139, 624, 38, 8, makeLoot, paintLoot, 9)
    registerBoardEvents()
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
            if not d.raidSize and d.minLevel <= level then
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
    launcher:SetShown(ns.options.minimap ~= false)
end
