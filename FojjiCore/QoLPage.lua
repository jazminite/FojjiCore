local _, Addon = ...

-- The Tweaks page (Quality of Life): a category rail on the left, the chosen category's setting cards on the
-- right, with a search across everything. Built the first time the page opens.
local Page = {}
Addon.QoLPage = Page

local TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
-- the header icon for each page: the game's own icons, so they look at home and stay clean
local GAME_ICON = {
    auto = "Interface\\Icons\\INV_Gizmo_02",
    quests = "Interface\\Icons\\INV_Misc_Book_09",
    tooltips = "Interface\\Icons\\INV_Misc_Note_01",
    interface = "Interface\\Icons\\INV_Misc_Spyglass_03",
    graphics = "Interface\\Icons\\Spell_Nature_Sentinal",
    sound = "Interface\\Icons\\INV_Misc_Drum_01",
    games = "Interface\\Icons\\INV_Misc_Dice_01",
    search = "Interface\\Icons\\INV_Misc_Spyglass_02",
}
-- a missing icon file falls back to the question mark rather than a green box
local function gameIcon(key)
    local path = GAME_ICON[key] or GAME_ICON.search
    if GetFileIDFromPath and not GetFileIDFromPath(path) then return 134400 end
    return path
end
local ROW_H, HEAD_H, GAP = 42, 40, 14
-- a section splits into two columns of settings once each can be this wide
local CELL_W = 320
-- the space either side of a section's contents; its heading keeps to the same edges
local ROW_PAD = 16

local function ease(t) t = 1 - t return 1 - t * t * t end

-- one small driver runs the slides and fades, and stops when nothing is moving
local tweens = {}
local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(self, dt)
    local busy = false
    for key, tw in pairs(tweens) do
        if tw.wait > 0 then
            tw.wait = tw.wait - dt
            busy = true
        else
            tw.t = math.min(1, tw.t + dt / tw.dur)
            tw.step(ease(tw.t))
            if tw.t >= 1 then tweens[key] = nil else busy = true end
        end
    end
    if not busy then self:Hide() end
end)
local function tween(key, dur, step, wait)
    tweens[key] = { t = 0, dur = dur, step = step, wait = wait or 0 }
    if wait and wait > 0 then step(0) end
    driver:Show()
end

------------------------------------------------------------------ the Games page's own rows
-- A game is a tile (its picture, name, one line of state, a favourite star, Play); a category is a
-- heading in its own colour. Nothing here runs by itself: a tile is repainted when the page is shown
-- and when the games addon says that game (or a favourite) changed.
local TILE_H, SECTION_H = 46, 30
local STAR = TEX .. "ui-star-32"
local GOLD = { 1.00, 0.82, 0.24 }
local STATE = {
    turn = { 1.00, 0.72, 0.30, "Your turn" },
    live = { 0.40, 0.70, 1.00, "In progress" },
    new = { 0.30, 0.84, 0.91, "Daily ready" },
    done = { 0.40, 0.86, 0.46, "Done today" },
}
local function hexOf(c)
    return ("|cff%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
local function playersOf(e)
    local p = tostring(e.players or "1")
    if p == "1" then return nil end
    return Addon.Tr("%s players"):format(p)
end
-- the line under a game's name: what's going on in it if anything is, otherwise what it is
local function gameLine(e, st)
    local daily = e.category == "daily"
    local s = st and st.badge and STATE[st.badge]
    local stat = st and type(st.stat) == "string" and st.stat ~= "" and st.stat or nil
    -- a countdown would be out of date as soon as it's drawn
    if stat and stat:find("^Next in ") then stat = nil end
    if s then
        local word = (not daily and st.badgeText) or s[4]
        if not daily and (st.badge == "new" or st.badge == "done") then word = st.badgeText end
        if word then
            local rest = stat or (st.badge == "new" and e.desc) or nil
            return hexOf(s) .. word .. "|r" .. (rest and (" · " .. rest) or "")
        end
    end
    if stat then return stat end
    local who = playersOf(e)
    return (who and (who .. (e.desc and " · " or "")) or "") .. (e.desc or "")
end

local function sectionRow(r, def, env)
    local K, c = env.K, def.cat
    local col = c and c.color or GOLD
    r.h, r.plain = SECTION_H, true
    r.search = ""
    r.tick:Hide()
    r.bar = r:CreateTexture(nil, "ARTWORK")
    r.bar:SetTexture("Interface\\Buttons\\WHITE8X8")
    r.bar:SetVertexColor(col[1], col[2], col[3], 1)
    r.bar:SetSize(3, 13)
    r.bar:SetPoint("LEFT", 12, -2)
    r.label:ClearAllPoints()
    r.label:SetPoint("LEFT", r.bar, "RIGHT", 8, 0)
    K.setFont(r.label, 13)
    -- after the label's own painter, so a theme change keeps the category's colour
    K.paint(function() r.label:SetTextColor(col[1], col[2], col[3]) end)
    r.note = K.T(r, 11, "dim")
    r.note:SetPoint("LEFT", r.label, "RIGHT", 10, 0)
    r.note:SetPoint("RIGHT", -12, -2)
    r.note:SetText(c and c.blurb or "")
    r.rule = r:CreateTexture(nil, "ARTWORK")
    r.rule:SetTexture(TEX .. "grad-h")
    r.rule:SetVertexColor(col[1], col[2], col[3], 0.55)
    r.rule:SetPoint("BOTTOMLEFT", 12, 1)
    r.rule:SetPoint("BOTTOMRIGHT", -12, 1)
    Addon.UIKit.PixelLine(r.rule)
    r:EnableMouse(false)
end

local function gameRow(r, def, env)
    local K, G = env.K, env.G
    local e = def[3]
    local col = def.cat and def.cat.color or GOLD
    r.h, r.plain, r.entry, r.gameKey = TILE_H, true, e, e.key
    local words = e.slash and table.concat(e.slash, " ") or ""
    r.search = ((e.name or "") .. " " .. (e.desc or "") .. " " .. (def.cat and def.cat.name or "") .. " " .. words):lower()
    r.tick:Hide()
    if not Addon.Native then
        -- a quiet plate; its edge takes the category's colour under the mouse
        r.plate = K.solid(r:CreateTexture(nil, "BACKGROUND"), "frame", 0.55)
        r.plate:SetAllPoints()
        r.edge = K.Border(r, "borderDim", 0.9)
    end
    local Hub = G.Hub
    if Hub and Hub.Art then
        local ok, art = pcall(Hub.Art, r, e, 38)
        if ok then r.art = art end
    end
    if r.art then
        -- Hub.Art is scaled, so its offset is in its own units
        r.art:SetPoint("LEFT", r, "LEFT", 5 * 40 / 38, 0)
        r.art:EnableMouse(false)
    else
        r.pic = r:CreateTexture(nil, "ARTWORK")
        r.pic:SetSize(30, 30)
        r.pic:SetPoint("LEFT", 8, 0)
        r.pic:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_Dice_01")
        Addon.UIKit.Crop(r.pic)
    end
    local play = K.Button(r, "", 28, 24, nil, "icon-play")
    play:SetPoint("RIGHT", -8, 0)
    r.play = play
    local star = CreateFrame("Button", nil, r)
    star:SetSize(20, 20)
    star:SetPoint("RIGHT", play, "LEFT", -4, 0)
    star.icon = star:CreateTexture(nil, "ARTWORK")
    star.icon:SetTexture(STAR, nil, nil, "TRILINEAR")
    star.icon:SetSize(14, 14)
    star.icon:SetPoint("CENTER")
    r.star = star
    r.label:ClearAllPoints()
    -- both lines stop short of the star and the Play button (8 + 28 + 4 + 20 + 4 from the right)
    r.label:SetPoint("TOPLEFT", 48, -8)
    r.label:SetPoint("TOPRIGHT", -64, -8)
    r.label:SetColorName("white")
    r.sub = K.T(r, 11, "dim")
    r.label:SetWordWrap(true)
    r.sub:SetWordWrap(true)
    r.sub:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, -4)
    r.sub:SetPoint("RIGHT", -64, 0)

    local function paintStar()
        if r.fav then
            star.icon:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
        elseif star.hot then
            star.icon:SetVertexColor(1, 1, 1, 0.9)
        else
            local dr, dg, db = K.C("dim")
            star.icon:SetVertexColor(dr, dg, db, r.hot and 0.75 or 0.35)
        end
    end
    K.paint(paintStar)
    local function hover(on)
        r.hot = on and true or false
        r.hl:SetVertexColor(1, 1, 1, on and (Addon.Native and Addon.Skin.ROW_HL_ALPHA or 0.05) or 0)
        if r.edge then
            if on then
                for i = 1, 4 do r.edge[i]:SetVertexColor(col[1], col[2], col[3], 0.9) end
            else
                r.edge:Set()
            end
        end
        paintStar()
    end
    local function open()
        local now = r.entry
        if G.Open and now then pcall(G.Open, now.key) end
    end
    local function tip()
        local now = r.entry
        local word = now.slash and now.slash[1]
        env.tip(r, now.name, Addon.Tr(now.desc or "") .. (word and (" " .. Addon.Tr("Type /fc %s."):format(word)) or ""))
    end
    r:SetScript("OnClick", open)
    r:SetScript("OnEnter", function() hover(true) tip() end)
    r:SetScript("OnLeave", function()
        hover(false)
        if GameTooltip then GameTooltip:Hide() end
    end)
    play:SetScript("OnClick", open)
    -- the game's tooltip stays up over its Play button and star
    play:HookScript("OnEnter", function() hover(true) tip() end)
    play:HookScript("OnLeave", function() hover(false) if GameTooltip then GameTooltip:Hide() end end)
    star:SetScript("OnClick", function()
        local now = r.entry
        if not (G.SetFav and now) then return end
        G.SetFav(now.key, not G.IsFav(now.key), "page")
    end)
    star:SetScript("OnEnter", function()
        star.hot = true
        hover(true)
        tip()
    end)
    star:SetScript("OnLeave", function()
        star.hot = false
        hover(false)
        if GameTooltip then GameTooltip:Hide() end
    end)
    if not G.SetFav then star:Hide() end

    -- status() is asked once per showing of the page (env.gen moves on), not on every relayout
    r.refresh = function()
        local now = r.entry
        if r.gen ~= env.gen or r.seen ~= now then
            r.gen, r.seen = env.gen, now
            local st
            if now.status then
                local ok, got = pcall(now.status)
                if ok and type(got) == "table" then st = got end
            end
            r.state = st and st.badge or nil
            r.label:SetText(now.name or now.key)
            r.sub:SetText(gameLine(now, st))
        end
        r.fav = G.IsFav and G.IsFav(now.key) or false
        paintStar()
    end
end

function Page.Build(page, ctx)
    local K = Addon.UIKit
    local Q, V = Addon.QoL, Addon.Vendor
    local QT = Addon.DJ and Addon.DJ.QuestTrack
    local DJq = Addon.DJ
    local G = Addon.Games
    local CH = G and G.Chess
    -- what the Games page's own rows share: env.gen moves on each time the page is shown
    local env = { K = K, G = G, gen = 0 }
    local TTs = Addon.Tooltips

    local function tint(tex, name, alpha)
        K.paint(function() local r, g, b = K.C(name) tex:SetVertexColor(r, g, b, alpha or 1) end)
    end
    local function image(parent, file, layer, sub)
        local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
        t:SetTexture(TEX .. file, nil, nil, "TRILINEAR")
        return t
    end

    ------------------------------------------------------------------ the settings

    local function qt(label, key, tip) return { "toggle", label, function() return Q.On(key) end, function(on) Q.Set(key, on) end, tip } end
    local cats = {}
    local function cat(key, title, icon, groups) cats[#cats + 1] = { key = key, title = title, icon = icon, groups = groups } end

    local LEVELS = {}
    for _, lv in ipairs({ 1, 5, 10, 15, 20, 25, 30, 40, 50, 60 }) do LEVELS[#LEVELS + 1] = { lv, lv <= 1 and "Any level" or ("Level " .. lv) } end

    if Q and V then
        cat("auto", "Automation", "qol-bolt", {
            { "Quests", col = 1, {
                qt("Accept quests automatically", "questAccept", "Skips grey quests. Hold Shift to choose manually."),
                qt("Turn in quests automatically", "questTurnIn", "Hold Shift to turn quests in manually. You still choose your rewards."),
                qt("Skip gossip at flight masters, vendors and trainers", "gossipSkip", "Skips dialogue when there's one option and no quests. Hold Shift to see it."),
            } },
            { "Vendors", col = 1, {
                { "toggle", "Auto-sell grey items", V.SellOn, function(on) FojjiCoreDB.autoSell = on and true or nil end },
                { "toggle", "Auto-repair", V.RepairOn, function(on) if on then FojjiCoreDB.autoRepair = nil else FojjiCoreDB.autoRepair = false end end },
                { "choice", "Auto-repair from", LEVELS, V.RepairLevel, function(lv) FojjiCoreDB.autoRepairLevel = lv ~= 10 and lv or nil end, nil, 130 },
                { "toggle", "Repair items in bags", V.BagsOn, function(on) V.SetBags(on) end },
                { "toggle", "Use guild bank for repairs", V.GuildOn, function(on) FojjiCoreDB.autoRepairGuild = on and true or nil end },
            } },
            { "Summons and resurrections", col = 2, {
                qt("Auto-accept summons", "acceptSummon", "Not while you're in combat."),
                qt("Auto-accept resurrections", "acceptRes"),
                qt("Confirm if the caster is in combat", "resNoCombat"),
            } },
            { "Looting", col = 2, {
                qt("Fast auto-loot", "fastLoot", "Loots everything at once. Uses the game's auto loot setting."),
                qt("Skip solo loot confirmation", "noLootWarn", "Automatically accepts Bind on Pickup items while solo."),
                qt("Auto-fill DELETE when destroying items", "easyDelete", "You still click to confirm."),
                qt("Alt+click to disenchant", "quickDE", "Alt+click an item in your bags to disenchant it. Enchanters only, not in combat."),
                qt("Show loot worth selling", "lootValue", "A short notice when you loot a green or better item worth more than the amount below on the Auction House. Not in raids."),
                { "choice", "Minimum value", { { 0, "By level" }, { 1, "1 gold" }, { 2, "2 gold" }, { 5, "5 gold" }, { 10, "10 gold" }, { 20, "20 gold" }, { 50, "50 gold" }, { 100, "100 gold" } },
                    function() return tonumber(Q.Get("lootValueMin")) or 0 end,
                    function(v) Q.SetValue("lootValueMin", (v and v > 0) and v or nil) end,
                    "By level: 1 gold up to level 10, rising to 10 gold at 60.", 130 },
            } },
            { "Fishing", col = 1, {
                qt("One-key fishing", "fishKey", "Equip a fishing pole. Press once to cast and again when the bobber splashes. Only works out of combat."),
                { "choice", "Fishing key", { { "BUTTON4", "Mouse button 4" }, { "BUTTON5", "Mouse button 5" }, { "BUTTON3", "Middle mouse button" },
                    { "MOUSEWHEELDOWN", "Mouse wheel down" }, { "MOUSEWHEELUP", "Mouse wheel up" }, { "DOUBLERIGHT", "Double right-click" },
                    { "`", "` (backtick)" }, { "F", "F" }, { "G", "G" } },
                    function() return Q.Get("fishBind") or "BUTTON4" end, function(v) Q.SetValue("fishBind", v ~= "BUTTON4" and v or nil) end,
                    "Only used while a fishing pole is equipped.", 170 },
                qt("Auto-apply lures", "fishLure", "Uses the best lure in your bags if your pole has none."),
                { "choice", "Reel-in delay", { { 0.5, "0.5 seconds" }, { 1, "1 second" }, { 2, "2 seconds" }, { 3, "3 seconds" } },
                    function() return tonumber(Q.Get("fishReelAfter")) or 1 end, function(v) Q.SetValue("fishReelAfter", v ~= 1 and v or nil) end,
                    "How long after casting before the fishing key can reel in.", 130 },
                qt("Out-of-range warning", "fishWarn", "Warns if the bobber is out of reach. Press the fishing key again to recast."),
                qt("Play sound on missed catch", "fishEscSound"),
                qt("Recast reminder", "fishRemind", "Plays a sound after 10 seconds without a cast."),
                qt("Fishing log", "fishLog", "Tracks catches and fishing skill gains."),
            } },
            { "Social", col = 2, {
                qt("Block duel requests", "blockDuels", "Friends and guildmates can still ask."),
                qt("Block party invites", "blockInvites", "From anyone who isn't a friend or guildmate."),
                qt("Block Battle.net friend requests", "blockFriendReqs", "Declines them and tells you who it was."),
                qt("Block shared quests", "blockShared", "From group members who aren't friends or guildmates."),
            } },
            { "Battlegrounds", col = 1, {
                qt("Auto-release in battlegrounds", "pvpRelease", "Hold Shift as you die to stay where you are."),
            } },
            { "Transforms", col = 2, {
                qt("Remove holiday costumes", "noCostumes", "Hallowed Wand, Jack-o'-Lantern, Noblegarden bunny and Turkey Shooter. Out of combat only."),
                qt("Remove Noggenfogger effects", "noNoggen", "The slow fall and shrinking. Out of combat only."),
            } },
        })
    end

    do
        local quests, track = {}, {}
        if DJq and DJq.QuestItems then
            quests[#quests + 1] = { "toggle", "Popup for quest-starting items", function() return DJq:Option("questItemCard") end,
                function(on) DJq:SetOption("questItemCard", on and true or false) end, "Click the popup to start the quest. Right-click hides that item for good." }
        end
        if V then
            quests[#quests + 1] = { "choice", "Quest loot sparkles",
                { { "default", "Game default" }, { "respect", "If outlines are off" }, { "replace", "Disable outlines" } },
                V.SparkleMode, function(mode)
                    FojjiCoreDB.lootSparkles = mode == "replace" and "replace" or mode == "respect"
                    V.ApplySparkle()
                end, "Sparkles need outline mode off. Disabling outlines also affects characters and raids.", 164,
                changed = V.SparkleOn }
        end
        if QT then track[#track + 1] = { "toggle", "Only track the current dungeon's quests", QT.On, QT.Set } end
        local groups = {}
        if #quests > 0 then groups[#groups + 1] = { "Quest items", quests } end
        if #track > 0 then groups[#groups + 1] = { "Tracking", track } end
        if #groups > 0 then cat("quests", "Questing", "qol-list", groups) end
    end

    if TTs then
        local LABEL = {
            ahPrice = "Auction price (last scan)", ahHistory = "7-day average auction price",
            djSources = "Drop location", transmog = "Transmog collected",
            bisPlan = "In my BiS plan", bisGearScore = "Gear score and item level",
            profTrack = "Shopping list count", guildCrafters = "Guild crafters",
            itemID = "Item ID", npcID = "NPC ID", spellID = "Spell ID", iconID = "Icon ID",
        }
        local ORDER = { ahPrice = 1, ahHistory = 2, djSources = 3, transmog = 4, bisPlan = 5, profTrack = 6, itemID = 9, bisGearScore = 1, npcID = 9, spellID = 1, iconID = 2 }
        local GROUPS = { { "Items", "Items" }, { "Creatures & players", "Players and creatures" }, { "Spells", "Spells" } }
        local byGroup = {}
        for _, e in ipairs(TTs.Entries()) do
            local gname = e.group or "Items"
            byGroup[gname] = byGroup[gname] or {}
            table.insert(byGroup[gname], e)
        end
        local groups = {}
        for _, gdef in ipairs(GROUPS) do
            local list = byGroup[gdef[1]]
            if list then
                table.sort(list, function(a, b) return (ORDER[a.key] or 5 + (a.order or 50) / 100) < (ORDER[b.key] or 5 + (b.order or 50) / 100) end)
                local rows = {}
                for _, e in ipairs(list) do
                    local key = e.key
                    local row = { "toggle", LABEL[key] or e.label, function() return TTs.IsOn(key) end, function(on) TTs.Set(key, on) end, e.tip }
                    if TTs.Blocked then row.blocked = function() return TTs.Blocked(key) end end
                    rows[#rows + 1] = row
                end
                groups[#groups + 1] = { gdef[2], rows }
            end
        end
        if Q and Q.CompareMode then
            table.insert(groups, 1, { "Item Comparison", {
                { "choice", "Item Comparison", { { "SHIFT", "Hold Shift" }, { "CTRL", "Hold Ctrl" }, { "ALT", "Hold Alt" }, { "game", "Game setting" } },
                    function() return Q.CompareMode() end,
                    function(v) Q.SetValue("compareMode", v ~= "game" and v or nil) Q.ApplyCompare() end,
                    "The Equipped tooltips beside an item.", 140 },
            } })
        end
        if #groups > 0 then cat("tooltips", "Tooltips", "icon-info", groups) end
    end

    if Q then
        local function fonts()
            local list = { { "", "Game default" } }
            for _, name in ipairs(ctx.fonts()) do list[#list + 1] = { name, name } end
            return list
        end
        local DB = ctx.db
        cat("interface", "Interface", "qol-window", {
            { "Screen", {
                { "choice", "Hide error spam", { { "off", "Off" }, { "always", "Always" }, { "combat", "In combat" } },
                    function() return Q.On("hideErrors") and (Q.Get("errorsWhen") or "always") or "off" end,
                    function(v)
                        if v == "off" then Q.Set("hideErrors", false) else Q.SetValue("errorsWhen", v ~= "always" and v or nil) Q.Set("hideErrors", true) end
                    end, "Not enough rage, out of range, not ready yet and the like. Other errors still show.", 140,
                    changed = function() return Q.On("hideErrors") end },
                qt("Naked button in the dressing room", "dressNaked", "Takes everything off the model, so you see one piece on its own."),
                qt("Hide zone name text", "hideZoneText", "The big zone and subzone names when you arrive somewhere. Takes effect after a reload."),
                qt("Hide the numbers on your portrait", "noPortraitNumbers", "The damage and healing numbers on your and your pet's portraits. Takes effect after a reload."),
                qt("Hide the stance bar", "hideStanceBar", "Takes effect after a reload."),
                qt("Hide the resting zzz", "noRestedZzz", "The sleep animation on your portrait while resting. Takes effect after a reload."),
                { "choice", "Quest text size", { { "off", "Game default" }, { "13", "13" }, { "14", "14" }, { "16", "16" }, { "18", "18" }, { "20", "20" } },
                    function() return Q.On("questFont") and tostring(tonumber(Q.Get("questFontSize")) or 14) or "off" end,
                    function(v)
                        if v == "off" then Q.Set("questFont", false) return end
                        Q.SetValue("questFontSize", tonumber(v))
                        Q.Set("questFont", true)
                    end, "The size of quest text in the quest log and when talking to quest givers.", 140,
                    changed = function() return Q.On("questFont") end },
                { "choice", "Combat text font", fonts, function() return DB.combatFont or "" end, function(n)
                    if n == "" then
                        DB.combatFont, DB.combatFontPath = nil, nil
                        Addon.Print("Combat text font: back to the game's font after you log out and back in.")
                        return
                    end
                    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
                    local path = LSM and LSM:Fetch("font", n, true)
                    if not path then return end
                    DB.combatFont, DB.combatFontPath = n, path
                    Addon.Print(Addon.Tr("Combat text font set to %s. Log out and back in to see it."):format(n))
                end, "Takes effect after you log out and back in.", 180 },
            } },
            { "Windows", {
                qt("Show durability on the character window", "durability"),
                qt("Train all button at trainers", "trainAll", "Learns everything you can afford in one click."),
            } },
            { "Action bars", {
                qt("Hide keybind text", "hideKeybinds", "Takes effect after a reload."),
                qt("Hide macro names", "hideMacroText", "Takes effect after a reload."),
            } },
            { "Minimap", {
                qt("Hide addon buttons until you hover the minimap", "miniButtons", "Buttons from addons that use the standard minimap button library."),
                qt("Hide the addon menu", "miniAddonMenu", "The small addon list in the corner of the minimap. Turning it back on may need a reload."),
            } },
            { "World map", {
                qt("Wowhead link for quests", "wowheadLinks", "A copyable Wowhead link at the top of the map for the quest you're looking at. Takes effect after a reload."),
            } },
            { "Chat", {
                qt("Keep chat from fading", "chatNoFade"),
                qt("Arrow keys in chat without Alt", "chatArrows"),
                qt("Hide chat buttons", "chatNoButtons", "Turning it off again may need a reload."),
                qt("Unclamp chat from the screen edges", "chatUnclamp"),
                qt("Copy chat button", "chatCopy", "A small button on each chat window that opens its text to copy."),
                qt("Show levels in guild chat", "chatGuildLevels", "Adds the sender's level to the start of guild and officer messages. Max-level players are left out."),
                qt("Hide the combat log tab", "noCombatLog", "Only while the combat log is docked. Takes effect after a reload."),
                qt("Chat box at the top", "chatEditTop", "Puts the box you type in at the top of the chat window. Takes effect after a reload."),
                qt("Don't stick to whispers or channels", "chatNoSticky", "After a whisper or channel message, the chat box goes back to Say. Takes effect after a reload."),
                qt("More chat font sizes", "chatFontSizes", "Adds bigger sizes, up to 40, to the chat tab's font size menu. Takes effect after a reload."),
                qt("Keep chat after a reload", "chatRestore", "Your chat windows keep their messages through a /reload."),
            } },
        })

        do
            local GFX = Addon.Graphics
            local function rows(group, first)
                local list = first or {}
                if GFX then for _, def in ipairs(GFX.Rows(group)) do list[#list + 1] = def end end
                return list
            end
            local groups = {}
            local function group(title, list) if #list > 0 then groups[#groups + 1] = { title, list } end end
            group("Scenery", rows("scenery"))
            group("Light and shadow", rows("light"))
            group("Water, sky and weather", rows("water", {
                { "choice", "Weather", { { "off", "Game default" }, { "0", "Very low" }, { "1", "Low" }, { "2", "Medium" } },
                    function() return Q.On("weather") and tostring(tonumber(Q.Get("weatherLevel")) or 0) or "off" end,
                    function(v)
                        if v == "off" then Q.Set("weather", false) return end
                        Q.SetValue("weatherLevel", tonumber(v))
                        Q.Set("weather", true)
                    end, "Thins out rain, snow and sandstorms. Even Very low leaves a little. Game default puts your old setting back.", 140,
                    changed = function() return Q.On("weather") end },
            }))
            group("Effects", rows("effects", {
                qt("Hide the drunken haze", "noHaze", "Also turns off the game's soft screen glow, which uses the same setting."),
                qt("Disable death and nether screen effects", "noScreenFx", "The grey screen while you're dead, and the netherworld tint."),
            }))
            group("Image", rows("image"))
            group("Camera", rows("camera", {
                qt("Max camera distance", "maxZoom"),
            }))
            cat("graphics", "Graphics", "icon-eye", groups)
        end

        cat("sound", "Sound", "icon-speaker", {
            { "Combat", {
                qt("Mute spell fizzles", "mute_fizzle"),
                qt("Mute battle shouts", "mute_shouts", "Your character's grunts and shouts in combat."),
                qt("Mute spoken errors", "errorSpeech", "Lines like \"Not enough mana\". The red text still shows."),
            } },
            { "Towns", {
                qt("Quiet emotes while resting", "restedEmotes", "In inns and cities."),
                qt("Mute bell chimes", "mute_chimes", "The hourly bells in cities."),
                qt("Mute /train emotes", "mute_trains"),
                qt("Mute the guild vault hum", "mute_vaults", "The goblin vaults in Booty Bay and Everlook."),
                qt("Mute the Headless Horseman", "mute_horseman", "During Hallow's End."),
            } },
            { "Mounts and pets", {
                qt("Mute mechanostriders", "mute_striders"),
                qt("Mute mechanical footsteps", "mute_mechsteps", "Mechanostrider and shredder footsteps."),
                qt("Mute zeppelins", "mute_zeppelins", "Engines and propellers, on mounts and transports."),
            } },
            { "Interface", {
                qt("Mute button clicks", "mute_clicks", "Buttons, chat tabs and the game menu."),
                qt("Mute the ready check sound", "mute_ready"),
            } },
            { "Sound IDs", {
                { "input", "Muted sound IDs", function() return Q.Get("muteList") end, function(v)
                    v = strtrim(v or "")
                    Q.SetValue("muteList", v ~= "" and v or nil)
                end, "Sound file IDs, separated by commas or spaces.", 220 },
                { "test", "Test a sound ID", "Plays it even if it's muted." },
            } },
        })
    end

    if G then
        local Hub, Remind = G.Hub, G.Remind
        -- every list here is read from the games addon when the page is shown, so a game that
        -- registers later still gets its tile and its reminder
        local function listPlay(g, make, c)
            local all = G.Each()
            if g.from == all and g.rows then return g.rows end
            g.from, g.made = all, g.made or {}
            local out = {}
            if Hub and Hub.Show then
                if not g.made[1] then
                    g.made[1] = make({ "play", "Games menu", function() Hub.ShowCard() end, "The small games bar you see on flights. Type /fc games.", "Open", cell = true }, c)
                    g.made[2] = make({ "play", "All games", function() Hub.Show() end, "Every game in one place. Type /fc games all.", "Open", cell = true }, c)
                end
                out[1], out[2] = g.made[1], g.made[2]
            end
            for _, cdef in ipairs(G.Categories) do
                local list = G.Each(cdef.key)
                if #list > 0 then
                    local head = g.made["#" .. cdef.key]
                    if not head then
                        head = make({ "section", cdef.name, cat = cdef }, c)
                        g.made["#" .. cdef.key] = head
                    end
                    out[#out + 1] = head
                    for _, e in ipairs(list) do
                        local r = g.made[e.key]
                        if not r then
                            r = make({ "game", e.name, e, cat = cdef, cell = true }, c)
                            g.made[e.key] = r
                        end
                        r.entry = e
                        if r.art then r.art.entry = e end
                        out[#out + 1] = r
                    end
                end
            end
            return out
        end
        local function listRemind(g, make, c)
            local daily = G.Each("daily")
            if g.from == daily and g.rows then return g.rows end
            g.from, g.made = daily, g.made or {}
            local out = {}
            if #daily > 1 then
                g.made[1] = g.made[1] or make({ "toggle", "All daily reminders", Remind.AllOn, function(on)
                    Remind.SetAll(on)
                    env.repaint()
                end, "A chat line when you log in, for the dailies you haven't played yet." }, c)
                out[1] = g.made[1]
            end
            for _, e in ipairs(daily) do
                local key = e.key
                local r = g.made[key]
                if not r then
                    r = make({ "toggle", e.name, function() return Remind.On(key) end, function(on)
                        Remind.Set(key, on)
                        env.repaint()
                    end, find = "reminder daily" }, c)
                    g.made[key] = r
                end
                out[#out + 1] = r
            end
            return out
        end

        local groupsG = {}
        if G.Each and G.Categories then
            groupsG[1] = { "Play", {}, list = listPlay, grid = true, pin = 1, split = 0.6 }
        end
        local general = {}
        local flightOn, combatOn = CH and CH.FlightButtonOn or G.FlightOn, CH and CH.CombatHideOn or G.CombatHideOn
        if flightOn then
            general[#general + 1] = { "toggle", "Show games on flights", flightOn, function(on)
                FojjiCoreDB.chessFlight = on and true or false
                if CH and CH.ApplyFlight then CH.ApplyFlight() elseif Hub and Hub.ApplyFlight then Hub.ApplyFlight() end
            end }
        end
        if combatOn then
            general[#general + 1] = { "toggle", "Hide games in combat", combatOn, function(on)
                FojjiCoreDB.chessCombatHide = on and true or false
                if CH and CH.Rewatch then CH.Rewatch() elseif G.Rewatch then G.Rewatch() end
            end }
        end
        general[#general + 1] = { "toggle", "Pause games when combat starts", function() return FojjiCoreDB.gamesCombatPause ~= false end, function(on)
            FojjiCoreDB.gamesCombatPause = on and true or false
        end, "A running game pauses when a fight starts." }
        if G.SoundsOn and G.SetSounds then
            general[#general + 1] = { "toggle", "Game sounds", function() return G.SoundsOn() end, function(on) G.SetSounds(on) end }
        end
        if G.ReduceMotion then
            general[#general + 1] = { "toggle", "Reduce game motion", function() return not G.Motion() end, G.ReduceMotion,
                "Reduces screen shake, background particles and score effects. Moving targets stay visible." }
        end
        if G.ShareOn then
            general[#general + 1] = { "toggle", "Share scores on guild leaderboards", function() return G.ShareOn() end, function(on) FojjiCoreDB.gamesShare = on and true or false end }
        end
        groupsG[#groupsG + 1] = { "General", general, pin = 2 }
        if Remind and G.Each then
            groupsG[#groupsG + 1] = { "Reminders", {}, list = listRemind, pin = 2, sub = "Daily games, when you log in" }
        end
        local popups = {}
        if CH and CH.PopupsOn then
            popups[#popups + 1] = { "toggle", "Chess challenge popups", CH.PopupsOn, function(on) FojjiCoreDB.chessPopups = on and true or false end }
        end
        if G.Deathroll and G.Deathroll.PopupsOn then
            popups[#popups + 1] = { "toggle", "Deathroll challenge popups", G.Deathroll.PopupsOn, function(on) FojjiCoreDB.drPopups = on and true or false end }
            if G.Deathroll.SpectateOn then
                popups[#popups + 1] = { "toggle", "Deathroll spectator invites", G.Deathroll.SpectateOn, G.Deathroll.SetSpectate }
            end
        end
        if #popups > 0 then groupsG[#groupsG + 1] = { "Challenges", popups, pin = 2 } end
        cat("games", "Games", "qol-dice", groupsG)
    end

    -- the Games settings have their own page: ctx.only shows one category, ctx.skip leaves one out
    if ctx and (ctx.only or ctx.skip) then
        local keep = {}
        for _, c in ipairs(cats) do
            if (not ctx.only or c.key == ctx.only) and c.key ~= ctx.skip then keep[#keep + 1] = c end
        end
        cats = keep
    end
    if #cats == 0 then return nil end
    -- the settings search only wants the list of settings, not the page
    if ctx and ctx.index then return cats end
    local single = #cats == 1
    local tweaks = not Addon.Native and not (single and cats[1].key == "games")
    local railW, itemH = tweaks and 166 or 210, tweaks and 40 or 44

    ------------------------------------------------------------------ rail

    local rail = CreateFrame("Frame", nil, page)
    rail:SetPoint("TOPLEFT", 0, -54)
    rail:SetPoint("BOTTOMLEFT", 0, 0)
    rail:SetWidth(railW)
    local railLine = K.solid(rail:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
    railLine:SetPoint("TOPRIGHT")
    railLine:SetPoint("BOTTOMRIGHT")
    Addon.UIKit.PixelLine(railLine, true)

    -- the highlight that slides between categories
    local mark = CreateFrame("Frame", nil, rail)
    mark:SetSize(railW - 1, itemH)
    mark.glow = image(mark, "grad-h", "BACKGROUND", 1)
    mark.glow:SetAllPoints()
    tint(mark.glow, "accent", 0.20)
    mark.bar = K.solid(mark:CreateTexture(nil, "ARTWORK"), "accent", 1)
    mark.bar:SetPoint("TOPLEFT")
    mark.bar:SetPoint("BOTTOMLEFT")
    K.PixelLine(mark.bar, true, 2)
    mark.y = 0

    local items = {}
    for i, c in ipairs(cats) do
        local b = CreateFrame("Button", nil, rail)
        b:SetSize(railW - 1, itemH)
        b:SetPoint("TOPLEFT", 0, -(i - 1) * itemH)
        b:SetFrameLevel(mark:GetFrameLevel() + 2)
        b.hover = b:CreateTexture(nil, "BACKGROUND")
        b.hover:SetTexture(TEX .. "grad-h")
        b.hover:SetAllPoints()
        b.hover:SetVertexColor(1, 1, 1, 0)
        b.icon = K.Glyph(b, c.icon, 18)
        b.icon:SetPoint("LEFT", tweaks and 12 or 18, 0)
        b.label = K.T(b, 13, "text")
        b.label:SetPoint("LEFT", b.icon, "RIGHT", tweaks and 9 or 12, 0)
        b.label:SetText(c.title)
        c.button = b
        items[i] = b
    end

    ------------------------------------------------------------------ banner

    local pane = CreateFrame("Frame", nil, page)
    if single then
        -- one category: no list on the left, the cards use the full width
        rail:Hide()
        pane:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -54)
    else
        pane:SetPoint("TOPLEFT", rail, "TOPRIGHT", tweaks and 18 or 24, 0)
    end
    pane:SetPoint("BOTTOMRIGHT", 0, 0)

    local banner = CreateFrame("Frame", nil, pane)
    banner:SetPoint("TOPLEFT")
    banner:SetPoint("TOPRIGHT", -18, 0)
    banner:SetHeight(tweaks and 64 or 76)
    K.Surface(banner, "panel", 0.97, "borderDim", tweaks and 0.7 or 1)
    banner:SetClipsChildren(true)
    banner.wash = image(banner, "grad-h", "BACKGROUND", 1)
    banner.wash:SetPoint("TOPLEFT")
    banner.wash:SetPoint("BOTTOMLEFT")
    banner.wash:SetWidth(420)
    tint(banner.wash, "accent", tweaks and 0.045 or 0.10)
    if Addon.Native and banner.nativeGroup then
        -- the Classic look: the page heading sits on the stone, no box
        banner.nativeGroup:Hide()
        banner.wash:Hide()
    end
    if not tweaks then
        banner.glow = image(banner, "glow-soft", "BACKGROUND", 2)
        banner.glow:SetSize(150, 150)
        banner.glow:SetPoint("CENTER", banner, "LEFT", 42, 0)
        banner.glow:SetBlendMode("ADD")
        tint(banner.glow, "accent", 0.12)
    end
    -- the page's icon: one of the game's own icons in a slim frame, like an item slot
    banner.disc = CreateFrame("Frame", nil, banner)
    local iconSize = tweaks and 36 or 42
    banner.disc:SetSize(iconSize, iconSize)
    banner.disc:SetPoint("LEFT", tweaks and ROW_PAD or 20, 0)
    local edge = K.solid(banner.disc:CreateTexture(nil, "ARTWORK", nil, 1), "accent", 0.65)
    edge:SetAllPoints()
    local inner = K.solid(banner.disc:CreateTexture(nil, "ARTWORK", nil, 2), "frame", 1)
    inner:SetPoint("TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", -1, 1)
    banner.icon = banner.disc:CreateTexture(nil, "ARTWORK", nil, 3)
    banner.icon:SetPoint("TOPLEFT", 2, -2)
    banner.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    Addon.UIKit.Crop(banner.icon)
    local shine = banner.disc:CreateTexture(nil, "OVERLAY")
    shine:SetTexture(TEX .. "grad-v")
    shine:SetPoint("TOPLEFT", 2, -2)
    shine:SetPoint("TOPRIGHT", -2, -2)
    shine:SetHeight(16)
    shine:SetVertexColor(1, 1, 1, 0.08)
    banner.title = K.T(banner, tweaks and 18 or 20, "white")
    banner.title:SetPoint("LEFT", banner.disc, "RIGHT", tweaks and 12 or 16, tweaks and 8 or 9)
    banner.sub = K.T(banner, tweaks and 12 or 11, "dim")
    banner.sub:SetPoint("TOPLEFT", banner.title, "BOTTOMLEFT", 0, tweaks and -3 or -5)
    if not tweaks then
        banner.line = image(banner, "grad-h", "ARTWORK", 5)
        banner.line:SetPoint("BOTTOMLEFT", 1, 1)
        banner.line:SetPoint("BOTTOMRIGHT", -1, 1)
        K.PixelLine(banner.line)
        tint(banner.line, "accent", 0.9)
    end

    -- search
    local search = K.Input(banner, function() end)
    search:SetSize(230, 30)
    search:SetPoint("RIGHT", tweaks and -ROW_PAD or -18, 0)
    search.box:SetMaxLetters(40)
    search.box:SetTextInsets(22, 22, 0, 0)
    local sIcon = K.Glyph(search, "icon-search", 14, "dim")
    sIcon:SetPoint("LEFT", 9, 0)
    local hint = K.T(search, 12, "dim")
    hint:SetPoint("LEFT", 32, 0)
    hint:SetText(tweaks and "Search tweaks" or "Search settings")
    local clear = CreateFrame("Button", nil, search)
    clear:SetSize(18, 18)
    clear:SetPoint("RIGHT", -6, 0)
    clear.x = K.Glyph(clear, "close-cross", 10, "dim")
    clear.x:SetPoint("CENTER")
    clear:Hide()

    ------------------------------------------------------------------ cards and rows

    local scroll = ctx.Scroll(pane)
    scroll:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, tweaks and -10 or -16)
    scroll:SetPoint("BOTTOMRIGHT", -18, 0)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(600, 10)
    scroll:SetScrollChild(body)

    local cards, rows = {}, {}
    local tally
    local function showTip(owner, title, text)
        if not (text and text ~= "" and GameTooltip) then return end
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Addon.TrText(title), 1, 1, 1)
        GameTooltip:AddLine(Addon.TrText(text), 0.75, 0.78, 0.82, true)
        GameTooltip:Show()
    end

    local function newRow(def, catT)
        local kind, label = def[1], def[2]
        local r = CreateFrame("Button", nil, body)
        r:SetHeight(ROW_H)
        r.def, r.cat = def, catT
        -- the tip is positional: def[6] for choice rows, def[5] otherwise
        local tipText = ((kind == "choice" or kind == "slider") and def[6]) or def[5]
        r.search = (label .. " " .. (type(tipText) == "string" and tipText or "") .. " " .. (def.find or "")):lower()
        r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.hl:SetTexture(TEX .. "grad-h")
        r.hl:SetAllPoints()
        r.hl:SetVertexColor(1, 1, 1, 0)
        -- the hover marker keeps its own strength, so a theme change repaints it without showing it
        r.tick = r:CreateTexture(nil, "ARTWORK")
        r.tick:SetTexture("Interface\\Buttons\\WHITE8X8")
        r.tick:SetPoint("TOPLEFT", 0, -9)
        r.tick:SetPoint("BOTTOMLEFT", 0, 9)
        r.tick:SetWidth(2)
        r.tick.a = 0
        local function paintTick() local cr, cg, cb = K.C("accent") r.tick:SetVertexColor(cr, cg, cb, r.tick.a) end
        r.tick.paint = paintTick
        K.paint(paintTick)
        r.div = K.solid(r:CreateTexture(nil, "ARTWORK"), "borderDim", 0.55)
        r.div:SetPoint("TOPLEFT", 16, 0)
        r.div:SetPoint("TOPRIGHT", -16, 0)
        Addon.UIKit.PixelLine(r.div)
        r.label = K.T(r, tweaks and K.Style.type.body or 13, "text")
        r.label:SetPoint("LEFT", ROW_PAD, 0)
        r.label:SetText(label)
        if Addon.Native then
            r.div:SetAlpha(0)
            r.tick:SetAlpha(0)
            Addon.Skin.RowHighlight(r.hl)
        end
        local tip
        local function place(w, width)
            w:ClearAllPoints()
            w:SetPoint("RIGHT", -16, 0)
            if width then w:SetWidth(width) end
            r.label:SetPoint("RIGHT", w, "LEFT", -12, 0)
            r.ctl, r.ctlW = w, width
        end
        -- the section heading and the banner count what's switched on
        local function changedNow()
            if def.changed then r.refresh() end
            if tally then tally() end
        end
        if kind == "toggle" then
            local get, set = def[3], def[4]
            tip = def[5]
            local sw = K.Switch(r, function(v)
                set(v)
                r.label:SetColorName(v and "white" or "text")
                changedNow()
            end)
            place(sw)
            r.counts = true
            r.isOn = def.changed or get
            if Addon.Native then
                -- the game puts the box in front of its label
                sw:ClearAllPoints()
                sw:SetPoint("LEFT", 14, 0)
                r.label:ClearAllPoints()
                r.label:SetPoint("LEFT", sw, "RIGHT", 6, 0)
                r.label:SetPoint("RIGHT", -16, 0)
                r.ctlLeft = true
            end
            r:SetScript("OnClick", function() if not r.lockedBy then sw:Click() end end)
            r.refresh = function()
                local on = get() and true or false
                sw:SetValue(on)
                -- a setting another addon looks after is shown faded and can't be changed here
                r.lockedBy = def.blocked and def.blocked() or nil
                sw:EnableMouse(not r.lockedBy)
                sw:SetAlpha(r.lockedBy and 0.35 or 1)
                r.label:SetAlpha(r.lockedBy and 0.45 or 1)
                r.label:SetColorName(on and "white" or "text")
            end
        elseif kind == "choice" then
            local list, get, set = def[3], def[4], def[5]
            tip = def[6]
            local function entries() return type(list) == "function" and list() or list end
            local d
            d = K.Dropdown(r, def[7] or 160, function(self)
                local menu = {}
                for _, it in ipairs(entries()) do
                    menu[#menu + 1] = { text = it[2], checked = get() == it[1], onClick = function()
                        set(it[1])
                        self:SetText(it[2])
                        -- a choice the game turned down shows what's really set
                        if r.refresh then r.refresh() end
                        if tally then tally() end
                            end }
                end
                K.openMenu(self, menu)
            end)
            d:SetHeight(tweaks and 28 or 24)
            if not Addon.Native then K.setFont(d.label, 12) end
            place(d, def[7] or 160)
            r.counts, r.isOn = true, def.changed
            r.refresh = function()
                for _, it in ipairs(entries()) do if it[1] == get() then d:SetText(it[2]) end end
            end
        elseif kind == "input" then
            local get, set = def[3], def[4]
            tip = def[5]
            local box = K.Input(r, function(v) set(v) end)
            box:SetHeight(26)
            box.box:SetMaxLetters(0)
            place(box, def[6] or 200)
            r.refresh = function() box:SetValue(get() or "") end
        elseif kind == "slider" then
            -- an ordered setting: def[3] lists its steps, get() is nil while the game's own value stands
            local steps, get, set = def[3], def[4], def[5]
            tip = def[6]
            local function at(v)
                for i, it in ipairs(steps) do
                    if it[1] == v or (type(v) == "number" and math.abs(it[1] - v) < 0.0001) then return i end
                end
            end
            local sl
            sl = K.StepSlider(r, 200, function(i)
                set(steps[i][1])
                changedNow()
            end)
            sl.textFor = function(i) return steps[i] and (Addon.Tr and Addon.Tr(steps[i][2]) or steps[i][2]) end
            local names = {}
            for _, it in ipairs(steps) do names[#names + 1] = it[2] end
            r.boxW = sl:FitBox(names, "Game setting", def.reset and 16 or 0)
            r.slider = sl
            place(sl, 200)
            r.counts, r.isOn = true, def.changed
            r.refresh = function()
                local v = get()
                local i = v ~= nil and at(v)
                if i then
                    sl:Set(#steps, i, steps[i][2], true)
                else
                    sl:Set(#steps, def.current and at(def.current()) or 1, "Game setting", false)
                end
            end
        elseif kind == "play" then
            -- a game: the row (or its button) opens it
            local open = def[3]
            tip = def[4]
            local b = K.Button(r, def[5] or "Play", 82, 26, nil, def[5] and "icon-popout" or "icon-play")
            b:SetScript("OnClick", function() pcall(open) end)
            place(b, 82)
            r:SetScript("OnClick", function() pcall(open) end)
        elseif kind == "section" then
            sectionRow(r, def, env)
        elseif kind == "game" then
            gameRow(r, def, env)
        elseif kind == "note" then
            r.label:SetColorName("dim")
            r.label:SetPoint("RIGHT", -16, 0)
            r.label:SetWordWrap(true)
            r:EnableMouse(false)
        elseif kind == "test" then
            tip = def[3]
            local holder = CreateFrame("Frame", nil, r)
            holder:SetSize(196, 26)
            local box = K.Input(holder, function() end)
            box:SetPoint("LEFT", 0, 0)
            box:SetSize(108, 26)
            local play = K.Button(holder, Addon.TrAs("Play", "sound"), 82, 26, nil, "icon-play")
            play:SetPoint("LEFT", box, "RIGHT", 6, 0)
            play:SetScript("OnClick", function() Q.TestSound(box.box:GetText()) end)
            place(holder, 196)
            r.fixed = true
        end
        -- a setting the player has taken over can be handed back to the game
        if def.reset and r.ctl then
            local back = CreateFrame("Button", nil, r)
            back:SetSize(18, 18)
            back.t = K.Glyph(back, "icon-reset", 12, "dim")
            back.t:SetPoint("CENTER")
            back:SetScript("OnEnter", function(self) self.t:SetColorName("accent") end)
            back:SetScript("OnLeave", function(self) self.t:SetColorName("dim") end)
            back:SetScript("OnClick", function()
                def.reset()
                r.refresh()
                if tally then tally() end
            end)
            r.back = back
            if r.slider then
                -- a slider's reset sits in its value box, beside the name
                back:SetParent(r.slider.box)
                back:SetSize(16, 16)
                back:ClearAllPoints()
                back:SetPoint("RIGHT", -3, 0)
                r.backInBox = true
            end
            local inner = r.refresh
            r.refresh = function()
                inner()
                local on = def.changed and def.changed() and true or false
                back:SetShown(on)
                if r.slider then r.slider:SetSpare(on and 16 or 0) end
            end
        end
        -- settings rows: the name wraps to the room beside the control, and the row grows to hold it
        if (kind == "toggle" or kind == "choice" or kind == "input" or kind == "slider" or kind == "test") and not def.cell then
            r.label:SetWordWrap(true)
            -- sliders, dropdowns and boxes share one width in a section, so they stand in a column
            r.sized = (kind == "slider" or kind == "choice" or kind == "input") and not r.ctlLeft
            -- how wide the name is on one line, and the least its control can be
            function r.needs()
                r.label:ClearAllPoints()
                r.label:SetPoint("LEFT", ROW_PAD, 0)
                r.label:SetWidth(2000)
                local least = kind == "slider" and 0 or math.max(160, r.ctlW or 0)
                local name = r.label.GetUnboundedStringWidth and r.label:GetUnboundedStringWidth() or r.label:GetStringWidth()
                return math.ceil(name or 0), least
            end
            -- w: the cell's width; cw: the section's control width; box: its value box width
            function r.fit(w, cw, box)
                local ctl, left, reserve = r.ctl, ROW_PAD, ROW_PAD
                if ctl and r.ctlLeft then
                    left = 14 + ctl:GetWidth() + 6
                elseif ctl then
                    local width = ctl:GetWidth()
                    if r.sized and cw then
                        width = cw
                        if r.slider and box then r.slider.box:SetWidth(box) end
                        ctl:SetWidth(width)
                    end
                    ctl:ClearAllPoints()
                    ctl:SetPoint("RIGHT", -ROW_PAD, 0)
                    reserve = ROW_PAD + width + 10
                end
                if r.back and not r.backInBox then
                    reserve = reserve + 24
                    r.back:ClearAllPoints()
                    if r.ctlLeft then r.back:SetPoint("RIGHT", -ROW_PAD, 0) else r.back:SetPoint("RIGHT", ctl, "LEFT", -8, 0) end
                end
                r.label:ClearAllPoints()
                r.label:SetPoint("LEFT", left, 0)
                r.label:SetWidth(math.max(60, w - left - reserve))
                r.h = math.max(ROW_H, math.ceil(r.label:GetStringHeight() or 13) + 18)
            end
        end
        -- the Games page's tiles and headings look after their own hover
        if not r.plain then
            r:SetScript("OnEnter", function(self)
                self.hl:SetVertexColor(1, 1, 1, Addon.Native and Addon.Skin.ROW_HL_ALPHA or 0.045)
                tween(self.tick, 0.15, function(p) self.tick.a = p self.tick.paint() end)
                showTip(self, label, self.lockedBy or tip)
            end)
            r:SetScript("OnLeave", function(self)
                self.hl:SetVertexColor(1, 1, 1, 0)
                local from = self.tick.a
                tween(self.tick, 0.2, function(p) self.tick.a = from * (1 - p) self.tick.paint() end)
                if GameTooltip then GameTooltip:Hide() end
            end)
        end
        r.refresh = r.refresh or function() end
        r:Hide()
        rows[#rows + 1] = r
        return r
    end

    env.tip = showTip
    function env.repaint()
        for _, r in ipairs(rows) do if r:IsShown() then r.refresh() end end
    end

    local cardPool, cardsUsed = {}, 0
    local relayout
    local function summary(total, on)
        if total == 0 then return "" end
        local tr = Addon.Tr or function(t) return t end
        local count = total == 1 and tr("1 setting") or tr("%d settings"):format(total)
        if on == 0 then return count end
        local active = tr("%d active"):format(on)
        return tweaks and (active .. "  ·  " .. count) or (count .. "  |cffffffff" .. active .. "|r")
    end
    -- a section: its heading, then one panel holding its settings
    local headH = Addon.Native and HEAD_H or (tweaks and 38 or 32)
    local function card()
        cardsUsed = cardsUsed + 1
        local f = cardPool[cardsUsed]
        if not f then
            f = CreateFrame("Frame", nil, body)
            f.title = K.T(f, tweaks and 14 or 13, "accent")
            f.sub = K.T(f, 11, "dim")
            f.sub:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
            -- what the section holds, read without opening it
            f.sum = K.T(f, tweaks and 12 or 11, "dim", "RIGHT")
            f.sum:SetPoint("RIGHT", f, "TOPRIGHT", tweaks and -ROW_PAD or -(ROW_PAD + 20), -headH / 2)
            if Addon.Native then
                -- the Classic look: a section on the stone (gold heading, divider), not a box
                K.Surface(f, "panel", 0.97, "borderDim")
                if f.nativeGroup then f.nativeGroup:Hide() end
                f.sheen = K.Sheen(f, 44, 0.07)
                K.setFont(f.title, 16)
                f.title:SetColorName("title")
                f.title:SetPoint("TOPLEFT", 18, -14)
                if Addon.Skin and Addon.Skin.Divider then
                    local div = Addon.Skin.Divider(f)
                    div:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
                    div:SetPoint("RIGHT", -16, 0)
                end
                f.host = f
            else
                f.title:SetPoint("LEFT", f, "TOPLEFT", ROW_PAD, -headH / 2)
                f.host = CreateFrame("Frame", nil, f)
                f.host:SetPoint("TOPLEFT", 0, -headH)
                f.host:SetPoint("BOTTOMRIGHT")
                if tweaks then
                    K.Surface(f, "panel", 0.97, false)
                    local divider = K.solid(f.host:CreateTexture(nil, "BORDER"), "borderDim")
                    divider:SetPoint("TOPLEFT")
                    divider:SetPoint("TOPRIGHT")
                    K.PixelLine(divider)
                    f.bar = K.solid(f:CreateTexture(nil, "ARTWORK"), "accent")
                    f.bar:SetPoint("TOPLEFT")
                    f.bar:SetHeight(headH)
                    K.PixelLine(f.bar, true, 2)
                else
                    K.Surface(f.host, "panel", 0.97, "borderDim")
                    f.rule = K.solid(f:CreateTexture(nil, "ARTWORK"), "borderDim")
                    K.PixelLine(f.rule)
                    f.rule:SetPoint("BOTTOMLEFT")
                    f.rule:SetPoint("BOTTOMRIGHT")
                end
            end
            -- the lines between settings, made as they're needed and used again on each layout
            f.lines, f.linesUsed = {}, 0
            function f.rowLine(vertical)
                f.linesUsed = f.linesUsed + 1
                local t = f.lines[f.linesUsed]
                if not t then
                    t = f.host:CreateTexture(nil, "ARTWORK")
                    t:SetTexture("Interface\\Buttons\\WHITE8X8")
                    tint(t, "borderDim", tweaks and 0.58 or 0.7)
                    f.lines[f.linesUsed] = t
                end
                t:ClearAllPoints()
                K.PixelLine(t, vertical)
                t:Show()
                return t
            end
            function f.paintSum()
                local total, on = 0, 0
                for _, r in ipairs(f.rowsFor or {}) do
                    if r.counts then
                        total = total + 1
                        if r.isOn and r.isOn() then on = on + 1 end
                    end
                end
                local tr = Addon.Tr or function(t) return t end
                if tweaks then
                    f.sum:SetText(summary(total, on))
                    -- Give translated headings and search context priority on a narrow page.
                    local room = f.cardW - (f.foldKey and 38 or ROW_PAD) - ROW_PAD - 16
                    room = room - f.title:GetStringWidth() - f.sub:GetStringWidth()
                    if f.sum:GetStringWidth() > room then f.sum:SetText(summary(total, 0)) end
                    if f.sum:GetStringWidth() > room then f.sum:SetText("") end
                elseif on > 0 then
                    f.sum:SetColorName("accent")
                    f.sum:SetText(tr("%d active"):format(on))
                elseif f.folded and total > 0 then
                    f.sum:SetColorName("dim")
                    f.sum:SetText(total == 1 and "1 setting" or tr("%d settings"):format(total))
                else
                    f.sum:SetText("")
                end
            end
            -- click a section's heading to fold it away (remembered)
            f.head = CreateFrame("Button", nil, f)
            f.head:SetPoint("TOPLEFT")
            f.head:SetPoint("TOPRIGHT")
            f.head:SetHeight(headH)
            f.head:SetFrameLevel(f:GetFrameLevel() + 5)
            f.chev = K.Glyph(f.head, "icon-chevron-down", tweaks and 14 or 12, "dim")
            if tweaks then
                f.chev:SetPoint("LEFT", 14, 0)
                function f.paintHead(hot)
                    f.bar:SetShown(not f.folded)
                    f.chev:SetColorName((hot or not f.folded) and "accent" or "dim")
                    f.title:SetColorName((hot or not f.folded) and "white" or "text")
                end
            else
                f.chev:SetPoint("RIGHT", -ROW_PAD, 0)
            end
            f.head:SetScript("OnEnter", function()
                if tweaks then f.paintHead(true) return end
                f.chev:SetColorName("white")
                if not Addon.Native then f.title:SetColorName("white") end
            end)
            f.head:SetScript("OnLeave", function()
                if tweaks then f.paintHead(false) return end
                f.chev:SetColorName("dim")
                if not Addon.Native then f.title:SetColorName("accent") end
            end)
            f.head:SetScript("OnClick", function()
                if not f.foldKey then return end
                -- sections start folded until you open them; false remembers an open one
                FojjiCoreDB.qolFold = FojjiCoreDB.qolFold or {}
                FojjiCoreDB.qolFold[f.foldKey] = not f.folded
                if relayout then relayout() end
            end)
            cardPool[cardsUsed] = f
        end
        f:Show()
        return f
    end

    for _, c in ipairs(cats) do
        for _, g in ipairs(c.groups) do
            g.rows = {}
            for _, def in ipairs(g[2]) do g.rows[#g.rows + 1] = newRow(def, c) end
        end
    end

    -- a group whose rows come from somewhere that can change (the games list) is listed again here
    local function fill()
        for _, c in ipairs(cats) do
            for _, g in ipairs(c.groups) do
                if g.list then g.rows = g.list(g, newRow, c) end
            end
        end
    end

    -- Sections run down the page at full width, and inside one the settings sit two across where
    -- there's room. The Games page asks for more: a side for each section (pin), a wider left column
    -- (split), and its tiles side by side (grid).
    local CELL_MIN, CELL_GAP, CELL_PAD = 214, 6, 10
    local function layout(groups)
        for _, r in ipairs(rows) do r:Hide() end
        for i = 1, #cardPool do
            tweens[cardPool[i]] = nil
            cardPool[i]:Hide()
        end
        cardsUsed = 0
        local w = math.max(300, scroll:GetWidth() or 700)
        body:SetWidth(w)
        if tweaks then
            search:SetWidth(math.max(140, math.min(220, w - 230)))
            banner.disc:SetShown(w >= 380)
            banner.title:ClearAllPoints()
            banner.title:SetPoint("LEFT", w >= 380 and ROW_PAD + iconSize + 12 or ROW_PAD, 8)
        end
        local split, sided = nil, false
        for _, g in ipairs(groups) do
            if g.split then split = g.split end
            if g.pin then sided = true end
        end
        local cols = (sided and w >= 840) and 2 or 1
        local colW = cols == 2 and math.floor((w - GAP) / 2) or w
        local widths = { colW, colW }
        if cols == 2 and split then
            widths[1] = math.floor((w - GAP) * split)
            widths[2] = w - GAP - widths[1]
        end
        local heights = { 0, 0 }
        for _, g in ipairs(groups) do
            local col = (cols == 2 and g.pin) or 1
            local cardW = widths[col]
            local f = card()
            f.cardW = cardW
            local tr = Addon.Tr or function(t) return t end
            f.title:SetText(Addon.Native and g.title or tr(g.title))
            f.sub:SetText(g.sub or "")
            f.foldKey = g.key
            -- on a page of several sections they start folded until opened; a lone one starts open
            local saved = g.key and FojjiCoreDB.qolFold and FojjiCoreDB.qolFold[g.key]
            local folded = g.key and (saved == true or (saved == nil and not g.startOpen and #groups >= 3))
            f.head:SetShown(g.key ~= nil)
            f.folded = folded and true or false
            f.rowsFor = g.rows
            f.paintSum()
            f.chev:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\" .. (folded and "icon-chevron-right" or "icon-chevron-down"))
            if tweaks then
                f.title:ClearAllPoints()
                f.title:SetPoint("LEFT", f, "TOPLEFT", g.key and 38 or ROW_PAD, -headH / 2)
                f.paintHead(false)
                f.host:SetShown(not folded)
            elseif f.rule then
                f.rule:SetShown(folded and true or false)
                f.host:SetShown(not folded)
            end
            for i = 1, #f.lines do f.lines[i]:Hide() end
            f.linesUsed = 0
            local host = f.host
            local top = host == f and headH or 0
            local h = top
            local shown = folded and {} or g.rows
            if g.grid then
                -- cells: as many across as fit, never narrower than a tile can be read at
                local inner = cardW - CELL_PAD * 2
                local across = math.max(1, math.min(3, math.floor((inner + CELL_GAP) / (CELL_MIN + CELL_GAP))))
                local cellW = math.floor((inner - (across - 1) * CELL_GAP) / across)
                local used, lineH, plainBefore = 0, 0, true
                local cells = {}
                if #shown > 0 then h = h + 4 end
                for _, r in ipairs(shown) do
                    local rh = r.h or ROW_H
                    r:SetParent(host)
                    r:ClearAllPoints()
                    if r.def.cell then
                        if used >= across then
                            h = h + lineH + CELL_GAP
                            used, lineH = 0, 0
                        end
                        r:SetPoint("TOPLEFT", CELL_PAD + used * (cellW + CELL_GAP), -h)
                        r:SetSize(cellW, rh)
                        r.refresh()
                        if r.gameKey then
                            rh = math.max(rh, math.ceil(20 + r.label:GetStringHeight() + r.sub:GetStringHeight()))
                        end
                        used, cells[used + 1] = used + 1, r
                        lineH = math.max(used == 1 and 0 or lineH, rh)
                        for i = 1, used do cells[i]:SetHeight(lineH) end
                        r.div:Hide()
                        plainBefore = true
                    else
                        if used > 0 then
                            h = h + lineH + CELL_GAP
                            used = 0
                        end
                        r:SetPoint("TOPLEFT", 0, -h)
                        r:SetPoint("RIGHT", 0, 0)
                        r:SetHeight(rh)
                        r.div:SetShown(not plainBefore and not r.plain and not Addon.Native)
                        plainBefore = r.plain or false
                        h = h + rh
                    end
                    if not r.def.cell then r.refresh() end
                    r:Show()
                end
                if used > 0 then h = h + lineH end
                if #shown > 0 then h = h + 8 end
            else
                local across = cardW >= CELL_W * 2 and 2 or 1
                local cellW = math.floor(cardW / across)
                -- one control width for the section: all the room its longest name leaves, within
                -- limits, with every value box as wide as the widest
                local longest, least, box = 0, 160, 0
                for _, r in ipairs(shown) do
                    if r.fit and r.sized then
                        local name, min = r.needs()
                        longest, least = math.max(longest, name), math.max(least, min)
                        if r.boxW then box = math.max(box, r.boxW) end
                    end
                end
                if box > 0 then least = math.max(least, 64 + 10 + box) end
                local preferred = tweaks and box == 0 and 200 or 340
                local ctlW = math.max(least, math.min(preferred, cellW - ROW_PAD * 2 - 14 - longest))
                -- a line of settings: each takes the height of the tallest beside it
                local i, first = 1, true
                while i <= #shown do
                    local line = { shown[i] }
                    if across == 2 and shown[i].fit and shown[i + 1] and shown[i + 1].fit then line[2] = shown[i + 1] end
                    local wide = not shown[i].fit
                    local lineH = 0
                    for _, r in ipairs(line) do
                        if r.fit then r.fit(wide and cardW or cellW, ctlW, box > 0 and box or nil) end
                        lineH = math.max(lineH, r.h or ROW_H)
                    end
                    for n, r in ipairs(line) do
                        r:SetParent(host)
                        r:ClearAllPoints()
                        r:SetPoint("TOPLEFT", (n - 1) * cellW, -h)
                        r:SetSize(wide and cardW or cellW, lineH)
                        r.div:Hide()
                        r.refresh()
                        r:Show()
                    end
                    if not Addon.Native then
                        if not first then
                            local across1 = f.rowLine(false)
                            across1:SetPoint("TOPLEFT", host, "TOPLEFT", 1, -h)
                            across1:SetPoint("TOPRIGHT", host, "TOPRIGHT", -1, -h)
                        end
                        if across == 2 and not wide and (#line == 2 or not tweaks) then
                            local down = f.rowLine(true)
                            down:SetPoint("TOPLEFT", host, "TOPLEFT", cellW, -h)
                            down:SetHeight(lineH)
                        end
                    end
                    first = false
                    h = h + lineH
                    i = i + #line
                end
            end
            -- the panel starts under the heading, so the section is that much taller
            if host ~= f then h = h + headH end
            if host == f and not folded then h = h + 8 end
            f.tx, f.ty = col == 2 and (widths[1] + GAP) or 0, -heights[col]
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", body, "TOPLEFT", f.tx, f.ty)
            f:SetAlpha(1)
            f:SetSize(cardW, h)
            heights[col] = heights[col] + h + (tweaks and 5 or (folded and 4 or GAP))
        end
        body:SetHeight(math.max(10, math.max(heights[1], heights[2])))
        return #groups
    end

    ------------------------------------------------------------------ switching

    local current, query
    local bannerRows = {}
    -- the counts under the page's name and on each section's heading
    tally = function()
        for i = 1, cardsUsed do cardPool[i].paintSum() end
        local total, on = 0, 0
        for _, r in ipairs(bannerRows) do
            if r.counts then
                total = total + 1
                if r.isOn and r.isOn() then on = on + 1 end
            end
        end
        banner.sub:SetText(summary(total, on))
    end
    local empty = K.T(body, 13, "dim", "CENTER")
    empty:SetPoint("TOP", 0, -40)
    empty:SetText("No settings match.")
    empty:Hide()

    -- cards drift up and fade in one after another
    local function reveal()
        for i = 1, cardsUsed do
            local f = cardPool[i]
            tween(f, 0.28, function(p)
                f:SetAlpha(p)
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", body, "TOPLEFT", f.tx, f.ty - 10 * (1 - p))
            end, (i - 1) * 0.05)
        end
    end

    local function paintRail()
        for _, c in ipairs(cats) do
            local on = c.key == current and not query
            c.button.label:SetColorName(on and "white" or "text")
            c.button.icon:SetColorName(on and "accent" or "dim")
        end
        mark:SetShown(query == nil)
    end

    local function moveMark(i)
        local from = mark.y
        local to = (i - 1) * itemH
        tween(mark, 0.24, function(p)
            mark.y = from + (to - from) * p
            mark:ClearAllPoints()
            mark:SetPoint("TOPLEFT", 0, -mark.y)
        end)
    end

    local function show(key, instant)
        local idx = 1
        for i, c in ipairs(cats) do if c.key == key then idx = i end end
        local c = cats[idx]
        current = c.key
        FojjiCoreDB.qolTab = current
        banner.title:SetText(c.title)
        banner.icon:SetTexture(gameIcon(c.key))
        fill()
        local groups = {}
        for _, g in ipairs(c.groups) do
            -- a listed group with nothing in it (no daily games, say) is left out
            if #g.rows > 0 or not g.list then
                groups[#groups + 1] = { title = g[1], rows = g.rows, col = g.col, key = c.key .. ":" .. g[1],
                    sub = g.sub, grid = g.grid, pin = g.pin, split = g.split, startOpen = c.key == "games" }
            end
        end
        -- nothing remembered for this page yet: its first section starts open
        if #groups >= 3 then
            FojjiCoreDB.qolFold = FojjiCoreDB.qolFold or {}
            local remembered = false
            for _, g in ipairs(groups) do
                if FojjiCoreDB.qolFold[g.key] ~= nil then remembered = true end
            end
            if not remembered then FojjiCoreDB.qolFold[groups[1].key] = false end
        end
        empty:Hide()
        layout(groups)
        relayout = function() layout(groups) end
        bannerRows = {}
        for _, g in ipairs(groups) do
            for _, r in ipairs(g.rows) do bannerRows[#bannerRows + 1] = r end
        end
        tally()
        scroll:SetVerticalScroll(0)
        paintRail()
        if instant then
            -- a slide still running from an earlier show would move and fade these cards again
            tweens[mark] = nil
            mark.y = (idx - 1) * itemH
            mark:ClearAllPoints()
            mark:SetPoint("TOPLEFT", 0, -mark.y)
        else
            moveMark(idx)
            reveal()
        end
    end

    local function runSearch(text)
        text = strtrim((text or ""):lower())
        hint:SetShown(text == "")
        clear:SetShown(text ~= "")
        if text == "" then
            query = nil
            show(current or cats[1].key, true)
            return
        end
        query = text
        banner.title:SetText("Search")
        banner.icon:SetTexture(gameIcon("search"))
        fill()
        local groups = {}
        for _, c in ipairs(cats) do
            for _, g in ipairs(c.groups) do
                local hits = {}
                for _, r in ipairs(g.rows) do
                    if r.search:find(text, 1, true) or g[1]:lower():find(text, 1, true) then hits[#hits + 1] = r end
                end
                if #hits > 0 then groups[#groups + 1] = { title = g[1], sub = c.title, rows = hits, grid = g.grid } end
            end
        end
        layout(groups)
        relayout = nil
        bannerRows = {}
        for _, g in ipairs(groups) do
            for _, r in ipairs(g.rows) do bannerRows[#bannerRows + 1] = r end
        end
        tally()
        empty:SetShown(#groups == 0)
        scroll:SetVerticalScroll(0)
        paintRail()
    end

    search.box:SetScript("OnTextChanged", function(self, user) if user then runSearch(self:GetText()) end end)
    search.box:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() runSearch("") end)
    clear:SetScript("OnClick", function() search.box:SetText("") search.box:ClearFocus() runSearch("") end)

    for i, c in ipairs(cats) do
        local b = c.button
        b:SetScript("OnClick", function()
            if c.key == current and not query then return end
            if query then search.box:SetText("") search.box:ClearFocus() query = nil hint:Show() clear:Hide() end
            show(c.key)
        end)
        b:SetScript("OnEnter", function(self)
            if c.key ~= current or query then
                self.hover:SetVertexColor(1, 1, 1, 0.05)
                self.label:SetColorName("white")
            end
        end)
        b:SetScript("OnLeave", function(self)
            self.hover:SetVertexColor(1, 1, 1, 0)
            paintRail()
        end)
    end

    scroll:HookScript("OnSizeChanged", function()
        if query then runSearch(query) elseif current then show(current, true) end
    end)

    -- the games addon says when a game's state or a favourite changed; nothing happens unless the
    -- page is on screen, and then only that game's tile is asked again
    if G and cats[1] then
        local function changed(key, fresh)
            if not page:IsVisible() then return end
            for _, r in ipairs(rows) do
                if r.gameKey and (key == nil or r.gameKey == key) and r:IsShown() then
                    if fresh then r.gen = nil end
                    r.refresh()
                end
            end
        end
        local wanted
        for _, c in ipairs(cats) do if c.key == "games" then wanted = true end end
        if wanted and G.onNotify then table.insert(G.onNotify, function(key) changed(key, true) end) end
        if wanted and G.onFav then table.insert(G.onFav, function(key) changed(key, false) end) end
    end

    local api = { _rows = rows, _cards = cardPool } -- the two lists are for tests
    -- opens a category with one of its groups unfolded; returns that setting's row (or the group's card)
    function api.Reveal(key, group, label)
        local c
        for _, each in ipairs(cats) do if each.key == key then c = each end end
        if not c then return nil end
        if query then search.box:SetText("") search.box:ClearFocus() query = nil hint:Show() clear:Hide() end
        local foldKey = group and (c.key .. ":" .. group)
        if foldKey then
            FojjiCoreDB.qolFold = FojjiCoreDB.qolFold or {}
            FojjiCoreDB.qolFold[foldKey] = false
        end
        show(c.key, true)
        if not group then return nil end
        for _, g in ipairs(c.groups) do
            if g[1] == group then
                for _, r in ipairs(label and g.rows or {}) do
                    if r.def and r.def[2] == label and r:IsShown() then return r end
                end
            end
        end
        for i = 1, cardsUsed do
            if cardPool[i].foldKey == foldKey then return cardPool[i] end
        end
    end
    Page.built = Page.built or {}
    Page.built[page] = api
    function api.Refresh()
        env.gen = env.gen + 1
        if query then runSearch(query) return end
        local want = current or FojjiCoreDB.qolTab
        local found
        for _, c in ipairs(cats) do if c.key == want then found = true end end
        show(found and want or cats[1].key, current == nil)
    end
    return api
end
