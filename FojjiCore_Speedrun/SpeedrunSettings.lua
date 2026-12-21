local Addon = FojjiCoreNS
if not Addon then return end

local DEFAULTS = {

    disabled = false,
    visibility = "instance", hideAfterFinish = 0,

    startMode = "combat",
    finishMode = "final",
    resetOnLeave = true, resetOnZone = true, follow = true,
    compare = "best",

    collapsed = false, locked = false, growUp = false, buttons = true,
    scale = 1, alpha = 1, bgAlpha = 0.97, headerAlpha = 1, border = true, width = 240,
    timerSize = 19, textSize = 12, headerSize = 13, rowHeight = 22, maxRows = 12,
    font = "Expressway", timerFont = "Expressway", accent = "theme", colors = "classic", rowStyle = "clean",
    colorEngaged = true, engagedColor = "theme",
    order = "route", showUnkilled = true, icons = true, deltas = true, attempts = true,
    statusLine = true, footer = true, instanceArt = true, decimals = 0, label = "",
}

-- the version of the saved times; raising it clears them once (see below)
local TIMES_VERSION = 2
Addon.SpeedrunTimesVersion = TIMES_VERSION

local function Initialize(db)
    if not db.dbv then

        if db.autoStart and db.startMode == nil then db.startMode = db.autoStart == "encounter" and "pull" or db.autoStart end
        if db.shown == false and db.visibility == nil then db.visibility = "never" end
        if db.width == 260 then db.width = 210 end
        db.autoStart, db.shown, db.hideOutside = nil, nil, nil
        db.dbv = 2
    end

    if db.startMode == "boss" then db.startMode = "pull" end
    if db.headerSize == nil then db.headerSize = db.textSize or DEFAULTS.headerSize end
    if (db.dbv or 0) < 3 then
        if db.width == 210 then db.width = 240 end
        if db.font == "Numen" then db.font = "Expressway" end
        if db.timerFont == "Numen" then db.timerFont = "Expressway" end
        db.dbv = 3
    end
    if (db.dbv or 0) < 4 then
        for _, key in ipairs({ "collapsed", "statusLine", "buttons", "footer", "border", "locked", "growUp",
            "decimals", "scale", "width", "timerSize", "textSize", "alpha", "bgAlpha" }) do
            db[key] = DEFAULTS[key]
        end
        db.pos = nil
        db.dbv = 4
    end
    if (db.dbv or 0) < 5 then
        if db.width == 280 then db.width = DEFAULTS.width end
        if db.timerSize == 18 then db.timerSize = DEFAULTS.timerSize end
        if db.textSize == 12 then db.textSize = DEFAULTS.textSize end
        if db.headerSize == 12 then db.headerSize = DEFAULTS.headerSize end
        db.dbv = 5
    end
    -- show at least 8 bosses before it scrolls, so a full dungeon fits
    if (db.dbv or 0) < 6 then
        if type(db.maxRows) == "number" and db.maxRows > 0 and db.maxRows < 8 then db.maxRows = 8 end
        db.dbv = 6
    end
    -- twelve bosses before it scrolls now, up from eight (a height you set yourself is kept)
    if (db.dbv or 0) < 7 then
        if db.maxRows == 8 then db.maxRows = DEFAULTS.maxRows end
        db.dbv = 7
    end
    if (db.dbv or 0) < 8 then
        -- Only resize the stock preset. Keep custom layouts and all timing data.
        if db.width == 225 and db.timerSize == 16 and db.textSize == 10 and db.headerSize == 10 and db.rowHeight == 18 then
            db.width, db.timerSize, db.textSize = DEFAULTS.width, DEFAULTS.timerSize, DEFAULTS.textSize
            db.headerSize, db.rowHeight = DEFAULTS.headerSize, DEFAULTS.rowHeight
            db.footer = true
            if db.rowStyle == "tint" then db.rowStyle = "clean" end
        end
        db.dbv = 8
    end
    if (db.dbv or 0) < 9 then
        if db.width == 275 and db.timerSize == 27 and db.textSize == 11 and db.headerSize == 12 and db.rowHeight == 24 then
            db.width, db.timerSize, db.textSize = DEFAULTS.width, DEFAULTS.timerSize, DEFAULTS.textSize
            db.headerSize, db.rowHeight = DEFAULTS.headerSize, DEFAULTS.rowHeight
            if db.bgAlpha == 0.88 then db.bgAlpha = DEFAULTS.bgAlpha end
        end
        db.dbv = 9
    end
    if (db.dbv or 0) < 10 then
        -- Keep the chosen width, colours, and visibility on older layouts.
        if db.timerSize == 19 and db.textSize == 12 and db.headerSize == 13 and db.rowHeight == 20 then
            db.headerSize, db.rowHeight = DEFAULTS.headerSize, DEFAULTS.rowHeight
        elseif db.timerSize == 18 and db.textSize == 11 and db.headerSize == 11 and db.rowHeight == 18
            and db.rowStyle == "tint" and db.footer == false then
            db.headerSize, db.rowHeight = DEFAULTS.headerSize, 21
        end
        db.dbv = 10
    end
    if (db.dbv or 0) < 11 then
        -- Match the pocket Journal on the two previous timer presets.
        local stock = db.timerSize == 19 and db.textSize == 12 and db.rowHeight == 22
        local compact = db.timerSize == 18 and db.textSize == 11 and db.rowHeight == 21
            and db.rowStyle == "tint" and db.footer == false
        if (stock or compact) and (db.headerSize == 14 or db.headerSize == DEFAULTS.headerSize) then
            db.headerSize = DEFAULTS.headerSize
            if not db.bgColor and db.bgAlpha == (compact and 0.88 or 0.95) then db.bgAlpha = DEFAULTS.bgAlpha end
        end
        db.dbv = 11
    end
    for key, value in pairs(DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    for _, name in ipairs({ "bests", "imports", "history", "learned", "seen", "rules", "pinned", "bossOrder" }) do
        db[name] = db[name] or {}
    end
    -- Times from before the run timer stopped starting over after a wipe could be far too short, so
    -- they were cleared once: best times, run history and the pinned and imported runs to compare
    -- against. Settings, boss order, the bosses seen and a run in progress stay.
    if (db.timesVersion or 0) < TIMES_VERSION then
        db.bests, db.history, db.pinned, db.imports = {}, {}, {}, {}
        if db.compare == "pinned" or db.compare == "import" then db.compare = DEFAULTS.compare end
        db.timesVersion = TIMES_VERSION
    end
    db.nextRunId = db.nextRunId or 1
    for _, entry in ipairs(db.history) do
        if not entry.id then entry.id = db.nextRunId; db.nextRunId = db.nextRunId + 1 end
    end
end

local initializedStore

function Addon.GetSpeedrunStore()
    FojjiCoreDB = FojjiCoreDB or {}
    local field = Addon.ForeverClient and "foreverSpeedrun" or "speedrun"
    local db = FojjiCoreDB[field]
    if not db then db = {}; FojjiCoreDB[field] = db end
    if db ~= initializedStore then
        Initialize(db)
        initializedStore = db
    end
    return db
end
