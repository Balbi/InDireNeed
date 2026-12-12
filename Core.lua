local addon, ns = ...
local PREFIX = "BalbiDireNeed1"
local pending, outgoing = {}, {}
local receipts, lastReceipt = {}, {}
local members, rosterKnown = {}, false
local db, realm, scheduled, lastReply, missedMessages
-- Catalog slots are available even before the client caches an item's tooltip.
-- Ammunition is spent on use and follows the other consumable drops.
local categoryBySlot = {
    ["Main Hand"] = "Weapons", ["One-Hand"] = "Weapons", ["Two-Hand"] = "Weapons",
    Ranged = "Weapons", Thrown = "Weapons", ["Quest Item"] = "Quest items",
    Reagent = "Materials", ["Crafting Reagent"] = "Materials",
    Recipe = "Plans & recipes", Blueprint = "Plans & recipes", ["Leatherworking Recipe"] = "Plans & recipes",
}
for _, slot in ipairs({ "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Wrist",
    "Hands", "Waist", "Legs", "Feet", "Finger", "Trinket", "Relic", "Off Hand",
    "Held In Off-hand", "Held In Off-Hand", "Bag", "Quiver", "Ammo Pouch" }) do
    categoryBySlot[slot] = "Equipment"
end
for _, item in pairs(ns.items) do
    local slot = item[2]:match("^[^,]+")
    local category = categoryBySlot[slot] or "Other"
    if slot == "Off Hand" and item[2] ~= "Off Hand" and item[2] ~= "Off Hand, Shield" then
        category = "Weapons"
    elseif item[1]:match("^Blueprint:") then
        category = "Plans & recipes"
    end
    item.category = category
    item.gear = category == "Equipment" or category == "Weapons"
end

-- Codes 1–3 retain the original gear priorities. Both former high priorities
-- on a quest or material mean Need. The spec belongs to each individual item.
local gearChoices, dropChoices = {}, {}
local function choice(code, priority, use, weight, legacy)
    return { code = code, priority = priority, use = use, weight = weight, legacy = legacy }
end
for i, priority in ipairs({ "Want", "Upgrade", "BiS" }) do
    gearChoices[i] = choice(i, priority, "Main Spec", i, i)
    gearChoices[i + 3] = choice(i + 3, priority, "Off Spec", i, i)
    gearChoices[i].main = i
    gearChoices[i + 3].off = i + 3
end
-- Single-spec codes stay unchanged. The nine pairs occupy codes 8–16.
function ns.GearCode(main, off)
    if main and off then return 8 + (main - 1) * 3 + (off - 4) end
    return main or off
end
for main = 1, 3 do
    for off = 4, 6 do
        local code = ns.GearCode(main, off)
        local weight = math.max(main, off - 3)
        local pair = choice(code, gearChoices[weight].priority, nil, weight, main)
        pair.main, pair.off = main, off
        gearChoices[code] = pair
    end
end
gearChoices[7] = choice(7, "Want", "Vanity", 1, 1)
dropChoices[1] = choice(1, "Want", nil, 1, 1)
dropChoices[2] = choice(2, "Need", nil, 3, 2)
dropChoices[3] = dropChoices[2]

function ns.Intent(id, code)
    local item = ns.items[id]
    if item then return (item.gear and gearChoices or dropChoices)[code] end
end

local function refresh()
    if ns.Refresh then ns.Refresh() end
end

local announceVersion, releaseVersion
local function versionParts(version)
    if type(version) ~= "string" or #version > 24 then return end
    local major, minor, patch = version:match("^(%d+)%.(%d+)%.(%d+)$")
    if major then return { tonumber(major), tonumber(minor), tonumber(patch) } end
end

local function isNewer(version, baseline)
    local candidate, installed = versionParts(version), versionParts(baseline)
    if not candidate or not installed then return false end
    for i = 1, 3 do
        if candidate[i] ~= installed[i] then return candidate[i] > installed[i] end
    end
    return false
end

local function checkPeerVersion(version)
    if not isNewer(version, ns.newerVersion or ns.version) then return end
    ns.newerVersion, db.latestSeenRelease = version, version
    ChatFrameUtil.DisplaySystemMessageInPrimary(("In Dire Need: A guildmate is running v%s. You have v%s. Downloads: github.com/Balbi/InDireNeed/releases"):format(version, ns.version))
    refresh()
end

-- Forever identifies a player by "First Surname". Chat and the roster can
-- append a realm separator even when the realm itself is empty.
local function fullName(raw)
    if (issecretvalue and issecretvalue(raw)) or type(raw) ~= "string" then return end
    local bare = raw:match("^[^%-]+")
    if not bare then return end
    local first, last = bare:match("^%s*(%S+)%s+(%S+)%s*$")
    if first then return first .. " " .. last end
end

local function playerName()
    local joined = GetUnitName and fullName(GetUnitName("player", true))
    if joined then return joined end
    local first, last = UnitName("player")
    if issecretvalue and (issecretvalue(first) or issecretvalue(last)) then return end
    joined = fullName(first)
    if joined then return joined end
    if type(first) == "string" and type(last) == "string" then return fullName(first .. " " .. last) end
end

local function newer(current, candidate)
    if candidate and (not current or candidate.rev > current.rev or (candidate.rev == current.rev and
        ((candidate.paired and not current.paired) or (candidate.detailed and not current.detailed and not current.paired)))) then return candidate end
    return current
end

-- Migrate full-name variants without combining snapshots. An item missing
-- from a newer snapshot may have been deliberately removed.
local function normalizeSavedKeys(records)
    local moves = {}
    for key in pairs(records) do
        local name = fullName(key)
        if name and name ~= key then moves[key] = name end
    end
    for key, name in pairs(moves) do
        records[name] = newer(records[name], records[key])
        records[key] = nil
    end
end

local function sameSnapshot(a, b)
    if a.rev ~= b.rev then return false end
    for id, rank in pairs(a.items) do
        if b.items[id] ~= rank then return false end
    end
    for id in pairs(b.items) do
        if not a.items[id] then return false end
    end
    return true
end

local function restoreCharacter(name)
    normalizeSavedKeys(db.characters)
    local profile = db.characters[name]
    local latest = profile
    local first = name:match("^%S+")
    local oldKey = first .. "-" .. realm
    if not db.characters[oldKey] then oldKey = first .. "-" end
    local old = db.characters[oldKey]
    local anotherOwner = false
    for _, cache in pairs(db.guilds) do
        normalizeSavedKeys(cache)
        latest = newer(latest, cache[name])
        -- v1.0 stored all local alts with the same first name in one slot.
        -- A full-name echo identifies which alt last published those needs at that revision.
        if old then
            for who, record in pairs(cache) do
                if who ~= name and who:match("^(%S+) ") == first and sameSnapshot(record, old) then
                    anotherOwner = true
                end
            end
        end
    end
    if old and not anotherOwner then
        latest = newer(latest, old)
        db.characters[oldKey] = nil
        for _, cache in pairs(db.guilds) do cache[oldKey] = nil end
    end
    profile = profile or {}
    profile.rev = latest and latest.rev or GetServerTime()
    profile.items = latest and latest.items or {}
    profile.paired = true
    if old and not anotherOwner then profile.lastDungeon = profile.lastDungeon or old.lastDungeon end
    db.characters[name] = profile
    return profile
end

-- The two quest starters share one wishlist entry and use faction-specific links.
local function wishlistID(id)
    return id == 18423 and 18422 or id
end

function ns.LinkID(id)
    if id == 18422 and UnitFactionGroup and UnitFactionGroup("player") == "Alliance" then return 18423 end
    return id
end

local function mergeHeads(items)
    if not items[18423] then return end
    items[18422] = math.min(2, math.max(items[18422] or 0, items[18423]))
    items[18423] = nil
    return true
end

function ns.Lists()
    local result = { [ns.me] = ns.mine }
    for who, record in pairs(ns.guildCache or {}) do
        if who ~= ns.me and fullName(who) and (not rosterKnown or members[who] ~= nil) then
            mergeHeads(record.items)
            result[who] = record.items
        end
    end
    return result
end

function ns.MemberNames(shared)
    local names = {}
    if ns.guildKey then
        for who in pairs(shared) do names[#names + 1] = who end
        for who in pairs(members) do
            if not shared[who] then names[#names + 1] = who end
        end
    end
    table.sort(names, function(a, b)
        local aNeeds, bNeeds = next(shared[a] or {}) ~= nil, next(shared[b] or {}) ~= nil
        if aNeeds ~= bNeeds then return aNeeds end
        return a < b
    end)
    return names
end

function ns.Presence(who)
    if who == ns.me then return "You" end
    if members[who] == true then return "Online" end
    if members[who] == false then return "Offline" end
    return "Last shared"
end

local function chatLocked()
    return C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

local function guildKey()
    local guild, _, _, guildRealm = GetGuildInfo("player")
    if issecretvalue and (issecretvalue(guild) or issecretvalue(guildRealm)) then return end
    if guild then
        local home = guildRealm and guildRealm ~= "" and guildRealm:gsub("%s+", "") or realm
        return home .. "/" .. guild, guild
    end
end

local function queueSnapshot(delay)
    if not ns.guildKey then return end
    if not scheduled then scheduled = GetTime() + delay end
end

local function updateGuild()
    if chatLocked() then return end
    local key, guild = guildKey()
    if key == ns.guildKey then return end
    pending, outgoing, members = {}, {}, {}
    receipts, lastReceipt = {}, {}
    announceVersion = key ~= nil
    rosterKnown, scheduled, lastReply = false, nil, nil
    ns.guildKey, ns.guildName, ns.guildCache = key, guild, nil
    if key then
        db.guilds[key] = db.guilds[key] or {}
        ns.guildCache = db.guilds[key]
        -- Other characters on this installation can see our last shared list.
        ns.guildCache[ns.me] = { rev = ns.character.rev, items = CopyTable(ns.mine), paired = true }
        outgoing[1] = "Q"
        queueSnapshot(1 + math.random())
        if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
        elseif GuildRoster then GuildRoster() end
    end
    refresh()
end

local function readRoster()
    if not ns.guildKey or chatLocked() or not GetGuildRosterInfo then return end
    local n = GetNumGuildMembers()
    if not n or n == 0 then return end
    local view, count = {}, 0
    for i = 1, n do
        local name, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
        if issecretvalue and (issecretvalue(name) or issecretvalue(online)) then return end
        local who = fullName(name)
        if who then
            view[who] = online and true or false
            count = count + 1
        end
    end
    if view[ns.me] ~= nil and count == n then
        members, rosterKnown = view, true
        refresh()
    end
end

function ns.SetNeed(id, level)
    id = wishlistID(id)
    if level ~= nil then
        local intent = ns.Intent(id, level)
        if not intent then return end
        level = intent.code
    end
    if not ns.items[id] or ns.mine[id] == level then return end
    ns.mine[id] = level
    ns.character.rev = math.max(GetServerTime(), ns.character.rev + 1)
    if ns.guildCache then
        ns.guildCache[ns.me] = { rev = ns.character.rev, items = CopyTable(ns.mine), paired = true }
        queueSnapshot(0.35)
    end
    refresh()
end

-- Every snapshot replaces exactly one sender's list, including an empty list.
-- Chunk headers carry the revision so interleaved or incomplete lists never commit.
local function encode()
    local ids, extended = {}, false
    for id, code in pairs(ns.mine) do
        if ns.Intent(id, code) then
            ids[#ids + 1] = id
            if code > 3 then extended = true end
        end
    end
    table.sort(ids)
    local queue = {}
    if outgoing[1] == "Q" then queue[1] = "Q" end
    if announceVersion and releaseVersion then
        queue[#queue + 1] = "R/" .. releaseVersion
        announceVersion = false
    end
    local function appendSnapshot(kind)
        local chunks, part = {}, ""
        for _, id in ipairs(ids) do
            local intent = ns.Intent(id, ns.mine[id])
            local entry
            if kind == "T" and intent.main and intent.off then
                -- Keep both entries in one chunk. Older readers keep the last
                -- entry (main spec), regardless of chunk delivery order.
                entry = id .. ":" .. intent.off .. "," .. id .. ":" .. intent.main .. ","
            else
                local value = kind == "T" and intent.code or intent.legacy
                entry = ns.LinkID(id) .. ":" .. value .. ","
            end
            if #part + #entry > 200 then
                chunks[#chunks + 1], part = part, ""
            end
            part = part .. entry
        end
        chunks[#chunks + 1] = part
        for i, data in ipairs(chunks) do
            queue[#queue + 1] = ("%s/%d/%d/%d/%s"):format(kind, ns.character.rev, i, #chunks, data)
        end
    end
    -- Old clients still receive the items and their original priority scale.
    if extended then appendSnapshot("T") end
    appendSnapshot("S")
    outgoing = queue
    lastReply = GetTime()
end

local function receive(message, sender)
    if not ns.guildCache or sender == ns.me then return end
    if message:sub(1, 2) == "R/" then
        if not rosterKnown or members[sender] ~= nil then checkPeerVersion(message:sub(3)) end
        return
    end
    local serial, item = message:match("^L/(%d+)/(%d+)$")
    if serial then
        local revision, id = tonumber(serial), tonumber(item)
        if #serial > 11 or not ns.items[id] or (rosterKnown and members[sender] == nil)
            or revision <= (lastReceipt[sender] or 0) then return end
        lastReceipt[sender] = revision
        if ns.options.guildLoot ~= false then
            ChatFrameUtil.DisplaySystemMessageInPrimary(("In Dire Need: %s received [%s] from their wishlist."):format(sender, ns.items[id][1]))
        end
        return
    end
    if message == "Q" then
        announceVersion = true
        -- Coalesce login bursts while guaranteeing a response after the latest query.
        local delay = lastReply and math.max(1, lastReply + 8 - GetTime()) or 1
        queueSnapshot(delay + math.random())
        return
    end
    local kind, rev, seq, total, data = message:match("^([ST])/(%d+)/(%d+)/(%d+)/(.*)$")
    local detailed = kind == "T"
    rev, seq, total = tonumber(rev), tonumber(seq), tonumber(total)
    if not rev or rev > 99999999999 or seq < 1 or seq > total or total > 256 or #data > 200 then return end
    local previous = ns.guildCache[sender]
    if previous and (previous.rev > rev or (previous.rev == rev and (previous.paired or not detailed))) then return end
    local key = kind .. sender
    local batch = pending[key]
    if batch and rev < batch.rev then return end
    if not batch or rev > batch.rev then
        batch = { rev = rev, total = total, parts = {}, count = 0, items = {} }
        pending[key] = batch
    end
    if batch.total ~= total or batch.parts[seq] then return end
    local pattern = detailed and "(%d+):([1-7])," or "(%d+):([123]),"
    local pos = 1
    while pos <= #data do
        local start, finish, item, level = data:find(pattern, pos)
        if start ~= pos or #item > 9 then return end
        pos = finish + 1
    end
    for item, level in data:gmatch(pattern) do
        local id = tonumber(item)
        local intent = ns.Intent(id, tonumber(level))
        if intent then
            local prior = detailed and ns.Intent(id, batch.items[id])
            if prior and prior.off and intent.main then
                batch.items[id] = ns.GearCode(intent.main, prior.off)
            else
                batch.items[id] = intent.code
            end
        end
    end
    batch.parts[seq], batch.count = true, batch.count + 1
    if batch.count == total then
        ns.guildCache[sender] = { rev = rev, detailed = detailed, paired = detailed, items = batch.items }
        pending[key] = nil
        local otherKey = (detailed and "S" or "T") .. sender
        local other = pending[otherKey]
        if other and (other.rev < rev or (detailed and other.rev == rev)) then pending[otherKey] = nil end
        refresh()
    end
end

local function pump()
    if chatLocked() then missedMessages = true return end
    if missedMessages then
        missedMessages = nil
        updateGuild()
        if ns.guildKey then
            -- Request any edits made while our client could not receive guild traffic.
            outgoing = { "Q" }
            announceVersion = true
            queueSnapshot(1 + math.random())
            readRoster()
        end
    end
    if not ns.guildKey or (not scheduled and not outgoing[1] and not receipts[1]) then return end
    if guildKey() ~= ns.guildKey then updateGuild() return end
    if scheduled and GetTime() >= scheduled and (not outgoing[1] or outgoing[1] == "Q") then
        scheduled = nil
        encode()
    end
    local queue = receipts[1] and receipts or outgoing
    if not queue[1] then return end
    local result = C_ChatInfo.SendAddonMessage(PREFIX, queue[1], "GUILD")
    local codes = Enum and Enum.SendAddonMessageResult
    if codes and result ~= nil and (result == codes.AddonMessageThrottle or result == codes.ChannelThrottle or result == codes.AddOnMessageLockdown) then return end
    table.remove(queue, 1)
end

local function initializePlayer()
    local name = playerName()
    if not name then return end
    realm = GetNormalizedRealmName() or GetRealmName():gsub("%s+", "")
    ns.me = name
    ns.character = restoreCharacter(name)
    ns.mine = ns.character.items
    if mergeHeads(ns.mine) then ns.character.rev = math.max(GetServerTime(), ns.character.rev + 1) end
    ns.InitMinimap()
    updateGuild()
    readRoster()
end

-- Match the client's localized personal loot receipts, including stacked rewards.
local receiptPatterns = {}
for _, key in ipairs({
    "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF_MULTIPLE",
    "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_CREATED_SELF",
}) do
    local template = _G[key]
    if template then
        local parts, pos = { "^" }, 1
        for start, kind, finish in template:gmatch("()%%[12]?%$?([sd])()") do
            local literal = template:sub(pos, start - 1)
            parts[#parts + 1] = literal:gsub("(%W)", "%%%1")
            parts[#parts + 1] = kind == "s" and "(.+)" or "%d+"
            pos = finish
        end
        parts[#parts + 1] = template:sub(pos):gsub("(%W)", "%%%1")
        receiptPatterns[#receiptPatterns + 1] = table.concat(parts) .. "$"
    end
end

local function receivedLoot(message)
    if (issecretvalue and issecretvalue(message)) or type(message) ~= "string" then return end
    for _, pattern in ipairs(receiptPatterns) do
        local link = message:match(pattern)
        local id = tonumber(link and link:match("|Hitem:(%d+)"))
        if id and ns.mine[wishlistID(id)] then
            ns.SetNeed(id, nil)
            if ns.guildKey then receipts[#receipts + 1] = ("L/%d/%d"):format(ns.character.rev, id) end
            if ns.options.personalLoot ~= false then
                ChatFrameUtil.DisplaySystemMessageInPrimary("In Dire Need: You received " .. link .. ". Removed from your wishlist.")
            end
            return
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_GUILD_UPDATE")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("CHAT_MSG_LOOT")
events:SetScript("OnEvent", function(_, event, arg, msg, channel, sender)
    if event == "ADDON_LOADED" and arg == addon then
        InDireNeedDB = InDireNeedDB or { characters = {}, guilds = {} }
        db = InDireNeedDB
        db.options = db.options or {}
        ns.options = db.options
        local metadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
        ns.version = metadata and metadata(addon, "Version")
        local stamp = metadata and metadata(addon, "X-Published-Version")
        if versionParts(stamp) and stamp == ns.version then releaseVersion = stamp end
        if isNewer(db.latestSeenRelease, ns.version) then ns.newerVersion = db.latestSeenRelease end
    elseif event == "PLAYER_LOGIN" then
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
        initializePlayer()
        C_Timer.NewTicker(0.45, function()
            if ns.me then pump() else initializePlayer() end
        end)
    elseif ns.me then
        if event == "PLAYER_GUILD_UPDATE" or event == "GUILD_ROSTER_UPDATE" then
            updateGuild()
            if event == "GUILD_ROSTER_UPDATE" then readRoster() end
        elseif event == "CHAT_MSG_LOOT" then
            receivedLoot(arg)
        elseif event == "CHAT_MSG_ADDON" then
            if chatLocked() then missedMessages = true return end
            if issecretvalue and (issecretvalue(arg) or issecretvalue(channel) or issecretvalue(sender) or issecretvalue(msg)) then return end
            if arg ~= PREFIX or channel ~= "GUILD" or not sender then return end
            updateGuild()
            local who = fullName(sender)
            if who then receive(msg, who) end
        end
    end
end)
