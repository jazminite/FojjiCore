local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local ENTRANCES = {
    hallofthanes = { f = 1, at = { 50.9, 94.5 } },
    lordaeron = { f = 1, at = { 61.2, 21.4 }, side = "left" },
    ragefire = { f = 1, at = { 61.0, 7.5 }, side = "left" },
    wailing = { f = 1, at = { 46.1, 58.8 }, side = "left" },
    deadmines = {
        f = 1, at = { 29.5, 13.5 },
        links = { { f = 1, to = 2, at = { 61.5, 61.0 } } },
    },
    shadowfang = {
        f = 1, at = { 70.5, 60.5 },
        links = {
            { f = 1, to = 7, at = { 14.5, 86.4 } },
            { f = 7, to = 6, at = { 51.5, 91.5 } },
        },
    },
    blackfathom = {
        f = 1, at = { 45.5, 8.5 },
        links = {
            { f = 1, to = 2, at = { 61.5, 70.0 } },
            { f = 2, to = 3, at = { 47.0, 70.0 }, kind = "swim" },
        },
    },
    stockade = { f = 1, at = { 50.0, 81.5 } },
    gnomeregan = {
        f = 1, at = { 64.2, 27.8 },
        links = {
            { f = 1, to = 2, at = { 54.5, 40.9 }, kind = "jump" },
            { f = 1, to = 2, at = { 48.7, 87.7 } },
            { f = 2, to = 3, at = { 24.5, 50.0 } },
            { f = 3, to = 4, at = { 37.0, 72.0 } },
        },
    },
    kraul = { f = 1, at = { 71.4, 84.0 }, side = "left" },
    sm_graveyard = { f = 1, at = { 84.1, 83.1 }, side = "left" },
    sm_library = { f = 1, at = { 13.3, 24.0 } },
    sm_armory = { f = 1, at = { 61.0, 95.1 } },
    sm_cathedral = { f = 1, at = { 62.4, 91.9 } },
    excavation = { f = 1, at = { 7.8, 62.0 } },
    brd = { f = 1, at = { 33.0, 78.7 } },
    zulfarrak = { f = 1, at = { 56.5, 90.3 } },
    uldaman = {
        f = 1, at = { 68.4, 72.4 },
        more = { { f = 1, at = { 28.9, 69.4 } } },
        links = {
            { f = 1, to = 2, at = { 37.4, 9.9 } },
            { f = 2, to = 1, at = { 64.1, 40.5 } },
        },
    },
    downs = { f = 1, at = { 23.5, 18.7 } },
    maraudon = {
        f = 1, at = { 62.5, 28.8 },
        more = { { f = 1, at = { 77.1, 65.6 } } },
        links = {
            { f = 1, to = 2, at = { 13.9, 58.7 } },
            { f = 2, to = 1, at = { 29.8, 3.4 } },
        },
    },
    strat_live = { f = 1, at = { 66.3, 88.8 } },
    strat_undead = { f = 1, at = { 65.7, 90.3 }, more = { { f = 1, at = { 58.0, 76.0 } } } },
    scholomance = {
        f = 1, at = { 38.8, 65.4 },
        links = {
            { f = 1, to = 2, at = { 66.3, 32.6 } },
            { f = 2, to = 3, at = { 29.2, 85.6 } },
            { f = 2, to = 4, at = { 40.0, 88.8 } },
            { f = 3, to = 4, at = { 66.4, 47.6 } },
            { f = 4, to = 3, at = { 62.5, 31.0 } },
        },
    },
    blackmaw = {
        f = 1, at = { 18, 74 },
        links = {
            { f = 1, to = 3, at = { 77, 54 } },
            { f = 1, to = 2, at = { 51, 33 } },
            { f = 1, to = 2, at = { 70, 33 } },
            { f = 2, to = 1, at = { 57, 76 } },
            { f = 2, to = 1, at = { 78, 68 } },
            { f = 3, to = 4, at = { 32, 30 } },
            { f = 3, to = 4, at = { 38, 19 } },
            { f = 3, to = 1, at = { 32, 92 } },
            { f = 4, to = 3, at = { 73, 40 } },
            { f = 4, to = 3, at = { 84, 34 } },
            { f = 4, to = 5, at = { 57, 88 } },
        },
    },
    drowned = {
        f = 1, at = { 85, 52 },
        links = {
            { f = 1, to = 2, at = { 59, 80 } },
            { f = 2, to = 1, at = { 29, 74 } },
            { f = 2, to = 1, at = { 67, 13 } },
        },
    },
    kroldok = { f = 1, at = { 21, 81 }, side = "left" },
    alcaz = {
        f = 1, at = { 35, 16 }, side = "top",
        links = {
            { f = 1, to = 2, at = { 25, 52 } },
            { f = 2, to = 1, at = { 25, 51 } },
        },
    },
    dalaran = {
        f = 2, at = { 19.0, 83.8 },
        links = {
            { f = 1, to = 2, at = { 61.0, 56.0 } },
            { f = 2, to = 1, at = { 64.2, 59.3 } },
        },
    },
}

for _, d in ipairs(FDJ.Dungeons or {}) do
    local e = ENTRANCES[d.key]
    if e then
        d.entrance = { f = e.f, at = e.at, side = e.side }
        -- a dungeon with more than one way in lists the others under "more"
        if e.more then
            d.entrances = { d.entrance }
            for _, o in ipairs(e.more) do d.entrances[#d.entrances + 1] = { f = o.f, at = o.at, side = o.side } end
        end
        d.links = e.links
    end
end

-- The entrances you marked yourself for a dungeon (Shift + right-click on its map).
-- make = true starts the list if there isn't one yet.
function FDJ.MyEntrances(d, make)
    local db = FDJ.db
    if not (db and d and d.key) then return nil end
    db.entrances = db.entrances or {}
    local saved = db.entrances[d.key]
    if saved and saved.mine and not saved.list then
        -- kept from when only one could be marked
        saved = { mine = true, list = { { f = saved.f, x = saved.x, y = saved.y } } }
        db.entrances[d.key] = saved
    end
    if saved and saved.mine then return saved.list end
    if not make then return nil end
    saved = { mine = true, list = {} }
    db.entrances[d.key] = saved
    return saved.list
end

-- Every entrance to show. Yours win over ours; a dungeon can have several.
function FDJ.DungeonDoors(d)
    if not d then return {} end
    local mine = FDJ.MyEntrances(d)
    if mine and #mine > 0 then
        local out = {}
        for i, e in ipairs(mine) do out[i] = { f = e.f, at = { e.x, e.y }, mine = i } end
        return out
    end
    if d.entrances then return d.entrances end
    if d.entrance then return { d.entrance } end
    local learned = FDJ.db and FDJ.db.entrances and FDJ.db.entrances[d.key]
    if learned and learned.x then return { { f = learned.f, at = { learned.x, learned.y }, learned = true } } end
    return {}
end

function FDJ.Entrance(d)
    return FDJ.DungeonDoors(d)[1]
end

FDJ:On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
    if isLogin or isReload then return end
    C_Timer.After(1.5, function()
        local d = FDJ.CurrentDungeon and FDJ.CurrentDungeon()
        if not d or d.entrance or not FDJ.db then return end
        FDJ.db.entrances = FDJ.db.entrances or {}
        if FDJ.db.entrances[d.key] then return end
        if d.entrances then return end
        local mapID = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        if not mapID or FDJ.Secret(mapID) then return end
        for i, floor in ipairs(d.floors) do
            if floor[1] == mapID then
                local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
                if not ok then return end
                local x, y = FDJ.XY(pos)
                if x and y and not FDJ.Secret(x) and x > 0 and y > 0 then
                    FDJ.db.entrances[d.key] = { f = i, x = math.floor(x * 1000 + 0.5) / 10, y = math.floor(y * 1000 + 0.5) / 10 }
                    FDJ:Emit("FDJ_ENTRANCE", d)
                end
                return
            end
        end
    end)
end)
