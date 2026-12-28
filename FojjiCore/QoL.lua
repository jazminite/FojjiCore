local _, Addon = ...

-- Quality of life extras: sound muting, levelling automation and interface tidy-ups.
-- Every option is off until the player turns it on, and each only listens to the events it needs.
local Q = {}
Addon.QoL = Q

local function db()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.qol = FojjiCoreDB.qol or {}
    return FojjiCoreDB.qol
end
-- the few options that start on; turning one off is saved as false
local DEFAULT_ON = { chatGuildLevels = true, fishWarn = true, dressNaked = true, lootValue = true }
function Q.On(key)
    local v = db()[key]
    if v == nil then return DEFAULT_ON[key] == true end
    return v == true
end
local apply = {}
function Q.Set(key, on)
    if DEFAULT_ON[key] then db()[key] = on and true or false else db()[key] = on and true or nil end
    if apply[key] then apply[key](on and true or false) end
end
function Q.Get(key) return db()[key] end
function Q.SetValue(key, v)
    db()[key] = v
    if apply[key] then apply[key](v) end
end

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) or false end
local function paused() return IsShiftKeyDown and IsShiftKeyDown() end
local function frame(events, fn)
    local f = CreateFrame("Frame")
    f:SetScript("OnEvent", fn)
    f.events = events
    function f:Watch(on)
        for _, e in ipairs(self.events) do
            if on then pcall(self.RegisterEvent, self, e) else self:UnregisterEvent(e) end
        end
    end
    return f
end

---------------------------------------------------------------- sound

local PRESETS = {
    fizzle = "569773,569775,569772,569774,569776",
    chimes = "566564,565853,566558,566027,566254,566064",
    horseman = "551670,551706,551705,551686,551695,551684,551700,551673,551703,551682,551680,551687,551698,551676,551696",
    clicks = "567481,567407,567464,567490",
    ready = "567478",
    trains = "539219,539203,1313588,1306531,539516,539730,539802,539881,540271,540275,541769,542017,540535,540734,540870,540947,1316209,1304872,541157,541239,636621,630296,630298,542818,542896,543085,543093,542526,542600,542035,542206,541463,541601,1902030,1902543,1730534,1730908,2531204,2491898,1731282,1731656,1951457,1951458,3107651,3107182,1732030,1732405,1732785,1733163,3106252,3106717,1903049,1903522",
    vaults = "566289",
    striders = "555127,555125,555123,555132,555124,555128,555129,555130,555131",
    mechsteps = "893935,893937,893939,893941,893943,893945,893947,893949,550507,550514,550501,550500,550511,550504,550498",
    zeppelins = "1659491,1659492,1659493,1659494,1659495,1659496,1685499,1659497,1659498,1659499,1659500,1659501,1659502,1659503,567190,652796,604805,566604,565623,566258,567042,603224",
    shouts = "1385146,1385115,1385116,1385117,1385118,1385119,1385120,1385121,1385122,1385123,1385124,1385125,1385126,1385127,1385128,1385129,1385139,1385140,1385141,1385142,1385143,1385144,1385145,1385130,1385131,1385132,1385133,1385134,1385135,1385136,1385137,1385138,1385108,1385109,1385081,1385082,1385083,1385084,1385085,1385086,1385087,1385088,1385089,1385090,1385091,1385092,1385101,1385102,1385103,1385104,1385105,1385106,1385107,1385093,1385094,1385095,1385096,1385097,1385098,1385099,1385100,1389830,1389831,1389832,1389833,1389834,1389835,1389836,1389837,1389838,1389839,1389813,1389814,1389815,1389816,1389817,1389818,1284728,1284729,1284730,1284731,1284732,1316241,1316242,1389819,1389820,1389821,1389822,1389823,1389824,1389825,1389826,1389827,1389828,1389829,1389780,1389781,1389782,1389783,1389784,1389785,1389786,1389787,1389788,1389747,1389748,1389749,1389750,1389751,1389752,1389753,1389754,1389765,1389766,1389767,1389768,1389769,1389770,1389771,1389772,1389773,1389774,1389755,1389756,1389757,1389758,1389759,1389760,1389761,1389762,1389763,1389764,1502212,1502213,1502214,1502215,1502216,1502217,1502218,1502219,1502220,1502221,1502222,1502201,1502202,1502203,1502204,1502205,1502206,1502207,1502208,1502209,1502210,1502211,1317059,1317060,5919781,5919783,5919785,5919787,5919789,5919528,5919530,5919550,5919552,5919554,1385046,1385047,1385048,1385049,1385050,1385051,1385052,1385053,1385054,1385055,1385056,1385057,1385058,1385059,1385060,1385068,1385069,1385070,1385071,1385072,1385073,1385074,1385075,1385045,1385061,1385062,1385063,1385064,1385065,1385066,1385067,1385342,1385343,1385344,1385345,1385346,1385347,1385348,1385349,1385350,1385351,1385352,1385353,1385354,1385355,1385356,1385335,1385336,1385337,1385338,1385339,1385340,1385341,1385357,1385358,1385359,1385360,1385361,1385362,1385363,1385364,1835401,1835402,1835403,1835404,1835405,1835406,1835407,1835373,1835374,1835375,1835376,1835377,1835378,1835386,1835387,1835388,1835389,1835390,1835379,1835380,1835381,1835382,1835383,1835384,1835385,1835477,1835478,1835479,1835480,1835481,1835482,1835438,1835439,1835440,1835441,1835442,1835453,1835454,1835455,1835456,1835457,1835443,1835444,1835445,1835446,1835447,1835448,1835449,1835450,1835451,1835452,2026062,2026063,2026064,2026065,2026032,2026033,2026034,2026035,2026036,2026046,2026047,2026038,2026039,2026040,2026041,2026042,2026043,2026044,2026045,2025910,2025911,2025912,2025913,2025879,2025880,2025881,2025882,2025883,2025893,2025894,2025885,2025886,2025887,2025888,2025889,2025890,2025891,2025892,1835757,1835758,1835759,1835760,1835761,1835762,1835763,1835708,1835709,1835711,1835712,1835713,1835714,1835725,1835726,1835728,1835729,1835730,1835715,1835716,1835717,1835718,1835720,1835721,1835722,1835723,1835724,1835861,1835862,1835864,1835865,1835866,1835867,1835868,1835806,1835807,1835808,1835810,1835811,1835812,1835813,1835828,1835829,1835830,1835831,1835832,1835833,1835814,1835815,1835816,1835818,1835819,1835820,1835821,1835822,1835823,1835824,1835825,1835827,1385039,1385005,1385006,1385007,1385008,1385009,1385010,1385011,1385012,1385013,1385014,1385015,1385016,1385017,1385018,1385019,1385020,1385030,1385031,1385032,1385033,1385034,1385035,1385036,1385037,1385038,1385021,1385022,1385023,1385024,1385025,1385026,1385027,1385028,1385029,1384083,1384084,1384085,1384086,1384087,1384088,1384089,1384090,1384091,1384092,1384093,1384076,1384077,1384078,1384079,1384080,1384081,1384082,1384094,1384095,1384096,1384097,1384098,1384075,1384935,1384936,1384937,1384938,1384939,1384940,1384941,1384942,1384943,1384944,1384945,1384946,1384947,1384948,1384957,1384958,1384959,1384960,1384961,1384962,1384963,1384964,1384933,1384934,1384949,1384950,1384951,1384952,1384953,1384954,1384955,1384956,1502100,1502101,1502102,1502103,1502104,1502105,1502087,1502088,1502089,1502090,1502091,1502092,1502093,1502094,1502095,1502096,1502097,1502098,1502099,1502171,1502172,1502173,1502174,1502175,1502176,1502160,1502161,1502162,1502163,1502164,1502165,1502166,1502167,1502168,1502169,1502170,1512822,1512823,1512824,1512825,1512826,1512813,1512814,1512815,1512816,1512817,1512818,1512819,1512820,1512821,1385509,1385510,1385511,1385512,1385513,1385514,1385515,1385516,1385517,1385518,1385487,1385488,1385489,1385490,1385491,1385492,1385493,1385499,1385500,1385501,1385502,1385503,1385504,1385505,1385506,1385507,1385508,1385494,1385495,1385496,1385497,1385498,1383713,1383714,1383684,1383685,1383686,1383687,1383688,1383689,1383690,1383691,1383692,1383693,1383694,1383695,1383696,1383697,1383698,1383699,1383706,1383707,1383708,1383709,1383710,1383711,1383712,1383700,1383701,1383702,1383703,1383704,1383705,3188476,3188477,3188478,3188479,3188480,3188440,3188441,3188442,3188443,3188447,3188448,3188449,3188450,3188451,3188444,3188445,3188446,3188707,3188708,3188709,3188710,3188711,3188670,3188671,3188672,3188673,3188674,3188678,3188679,3188680,3188681,3188682,3188675,3188676,3188677,2735221,2735222,2735223,2735187,2735188,2735189,2735190,2735191,2735199,2735200,2735201,2735202,2735193,2735194,2735195,2735196,2735197,2735198,2699315,2699316,2699317,2699318,2699280,2699281,2699282,2699283,2699284,2699292,2699293,2699294,2699295,2699286,2699287,2699288,2699289,2699290,2699291,1906558,1906559,1906560,1906561,1906562,1906563,1906526,1906527,1906528,1906529,1906530,1906539,1906540,1906541,1906534,1906535,1906536,1906537,1906538,1906635,1906636,1906637,1906638,1906639,1906599,1906600,1906601,1906602,1906609,1906610,1906611,1906612,1906603,1906604,1906605,1906606,1906607,1906608,1385393,1385394,1385395,1385396,1385397,1385398,1385399,1385400,1385401,1385370,1385371,1385372,1385373,1385374,1385375,1385384,1385385,1385386,1385387,1385388,1385389,1385390,1385391,1385392,1385376,1385377,1385378,1385379,1385380,1385381,1385382,1385383,1385411,1385412,1385413,1385414,1385415,1385416,1385417,1385418,1385419,1385420,1385421,1385422,1385423,1385424,1385425,1385435,1385436,1385437,1385407,1385408,1385409,1385410,1385426,1385427,1385428,1385429,1385430,1385431,1385432,1385433,1385434,1512959,1512960,1512961,1512962,1512963,1512949,1512950,1512951,1512952,1512953,1512954,1512955,1512956,1512957,1512958,1512844,1512845,1512846,1512847,1512848,1512849,1512850,1512851,1512852,1512838,1512839,1512840,1512841,1512842,1512843,1385451,1385452,1385453,1385454,1385455,1385456,1385457,1385458,1385459,1385460,1385461,1385462,1385463,1385464,1385444,1385445,1385446,1385447,1385448,1385449,1385450,1385465,1385466,1385467,1385468,1385469,1385470,1385471,1512986,1512987,1512988,1512989,1512990,1512976,1512977,1512978,1512979,1512980,1512981,1512982,1512983,1512984,1512985,1343369,1343370,1343371,1343372,1343373,1343374,1343375,1343376,1343377,1343353,1343354,1343355,1343356,1343357,1343358,1343359,1343360,1343361,1343362,1343363,1343364,1343365,1343366,1343367,1343368,1343336,1343337,1343338,1343339,1343340,1343341,1343322,1343323,1343324,1343325,1343326,1343327,1343328,1343329,1343330,1343331,1343332,1343333,1343334,1343335,2735405,2735406,2735407,2735388,2735389,2735390,2735391,2735372,2735373,2735374,2735375,2735376,2735384,2735385,2735386,2735401,2735402,2735403,2735404,2735474,2735475,2735476,2735477,2735478,2735479,2735458,2735459,2735460,2735449,2735450,2735451,2735452,2735443,2735440,2735441,2735442,2735444,2735445,2735446,2735447,2735448,1835563,1835564,1835565,1835567,1835568,1835569,1835517,1835518,1835519,1835520,1835521,1835533,1835535,1835536,1835537,1835538,1835522,1835523,1835524,1835525,1835526,1835527,1835528,1835529,1835530,1835531,1835532,1835661,1835662,1835663,1835664,1835665,1835609,1835610,1835611,1835612,1835613,1835614,1835628,1835629,1835630,1835631,1835632,1835634,1835615,1835617,1835618,1835619,1835620,1835621,1835622,1835623,1835625,1835626,1835627,3189409,3189410,3189411,3189412,3189413,3189373,3189374,3189375,3189379,3189380,3189381,3189382,3189383,3187638,3187639,3187640,3187641,3187642,3187599,3187600,3187601,3187602,3187603,3187604,3187605,3187606,3187607,3187608,1383664,1383665,1383666,1383667,1383668,1383669,1383670,1383671,1383672,1383638,1383639,1383640,1383641,1383642,1383643,1383644,1383645,1383646,1383656,1383657,1383658,1383659,1383660,1383661,1383662,1383663,1383647,1383648,1383649,1383650,1383651,1383652,1383653,1383654,1383655,1512793,1512794,1512795,1512796,1512797,1512787,1512788,1512789,1512790,1512791,1512792,1502195,1502196,1502197,1502198,1502199,1502200,1502181,1502182,1502183,1502184,1502185,1502186,1502187,1313669,1313670,1313671,1313672,1313673,1502188,1502189,1502190,1502191,1502192,1502193,1502194,1316207,1316208,1389722,1389723,1389724,1389725,1389726,1389727,1389728,1389729,1512783,1512784,1512785,1512786,1389700,1389701,1389702,1389703,1389704,1389714,1389715,1389716,1389717,1389718,1389719,1389720,1389721,1389705,1389706,1389707,1389708,1389709,1389710,1389711,1389712,1389713,1835965,1835966,1835968,1835969,1835970,1835914,1835915,1835916,1835918,1835919,1835920,1835932,1835933,1835935,1835936,1835937,1835938,1835939,1835921,1835922,1835923,1835924,1835925,1835927,1835928,1835929,1835930,1835931,1836072,1836073,1836074,1836075,1836076,1836078,1836016,1836017,1836019,1836020,1836021,1836037,1836038,1836039,1836040,1836041,1836042,1836022,1836023,1836024,1836025,1836027,1836028,1836029,1836030,1836031,1836032,1836033,1836034,1836036,1612783,1612784,1612785,1612777,1612778,1612779,1612780,1612781,1612782,1612758,1612759,1612760,1612761,1612762,1612763,1612764,1612771,1612772,1612773,1612774,1612775,1612776,1612754,1612755,1612756,1612757,1612765,1612766,1612767,1612768,1612769,1612770,1612842,1612843,1612844,1612845,1612846,1612847,1612817,1612818,1612819,1612820,1612821,1612822,1612823,1612824,1612825,1612831,1612832,1612833,1612834,1612835,1612836,1612826,1612827,1612828,1612829,1612830,1502124,1502125,1502126,1502127,1502128,1502129,1502130,1502131,1502132,1502133,1502111,1502112,1502113,1502114,1502115,1502116,1502117,1502118,1502119,1502120,1502121,1502122,1502123,1502149,1502150,1502151,1502152,1502153,1502154,1502155,1502156,1502157,1502158,1502135,1502136,1502137,1502138,1502139,1502140,1502141,1502142,1502143,1502144,1502145,1502146,1502147,1502148,1384036,1384037,1384038,1384039,1384040,1384041,1384042,1384043,1384044,1384045,1384046,1384047,1384048,1384049,1384050,1384059,1384060,1384061,1384062,1384063,1384064,1384065,1384066,1384067,1384051,1384052,1384053,1384054,1384055,1384056,1384057,1384058,1384972,1384973,1384974,1384975,1384976,1384977,1384978,1384979,1384980,1384981,1384982,1384983,1384984,1384985,1384993,1384994,1384995,1384996,1384997,1384998,1384999,1384970,1384971,1384986,1384987,1384988,1384989,1384990,1384991,1384992,4740921,4740923,4740925,4740927,4740947,4740949,4740951,4740953,4737455,4737457,4737459,4737461,4737477,4737479,4737481,4737483,4737485",
}
local function ids(text)
    local out = {}
    for n in tostring(text or ""):gmatch("%d+") do out[#out + 1] = tonumber(n) end
    return out
end
local muted = {}
local function remute()
    if not (MuteSoundFile and UnmuteSoundFile) then return end
    local want = {}
    for _, id in ipairs(ids(Q.Get("muteList"))) do want[id] = true end
    for key, list in pairs(PRESETS) do
        if Q.On("mute_" .. key) then for _, id in ipairs(ids(list)) do want[id] = true end end
    end
    for id in pairs(muted) do if not want[id] then UnmuteSoundFile(id) muted[id] = nil end end
    for id in pairs(want) do if not muted[id] then MuteSoundFile(id) muted[id] = true end end
end
Q.Remute = remute
apply.muteList = remute
for key in pairs(PRESETS) do apply["mute_" .. key] = remute end
function Q.TestSound(id)
    id = tonumber(id)
    if not (id and PlaySoundFile) then return end
    local was = muted[id]
    if was then UnmuteSoundFile(id) end
    PlaySoundFile(id, "Master")
    if was then C_Timer.After(3, function() if muted[id] then MuteSoundFile(id) end end) end
end
function Q.MutedCount() local n = 0 for _ in pairs(muted) do n = n + 1 end return n end

-- emote sounds go quiet while resting. The setting the player had is saved, because the game
-- keeps the muted value across logouts and it must never be mistaken for their own choice.
local function emoteRestore()
    local was = Q.Get("emoteWas")
    if was ~= nil then SetCVar("Sound_EnableEmoteSounds", was) Q.SetValue("emoteWas", nil) end
end
local rested = frame({ "PLAYER_UPDATE_RESTING", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT" }, function(_, event)
    if event == "PLAYER_LOGOUT" then return emoteRestore() end
    local resting = IsResting and IsResting()
    if resting then
        if Q.Get("emoteWas") == nil then Q.SetValue("emoteWas", GetCVar("Sound_EnableEmoteSounds") or "1") end
        SetCVar("Sound_EnableEmoteSounds", "0")
    else
        emoteRestore()
    end
end)
-- the game's spoken errors ("Not enough mana", "I can't do that yet")
apply.errorSpeech = function(on)
    if not (GetCVar and SetCVar) then return end
    if on then
        if Q.Get("errorSpeechWas") == nil then Q.SetValue("errorSpeechWas", GetCVar("Sound_EnableErrorSpeech") or "1") end
        SetCVar("Sound_EnableErrorSpeech", "0")
    else
        local was = Q.Get("errorSpeechWas")
        if was ~= nil then SetCVar("Sound_EnableErrorSpeech", was) Q.SetValue("errorSpeechWas", nil) end
    end
end

apply.restedEmotes = function(on)
    rested:Watch(on)
    if on then rested:GetScript("OnEvent")(rested, "PLAYER_UPDATE_RESTING") else emoteRestore() end
end

---------------------------------------------------------------- looting

local lastLoot = 0
local loot = frame({ "LOOT_READY" }, function()
    if GetTime() - lastLoot < 0.3 then return end
    local auto = GetCVarBool and GetCVarBool("autoLootDefault")
    if IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") then auto = not auto end
    if not auto then return end
    lastLoot = GetTime()
    for i = GetNumLootItems(), 1, -1 do LootSlot(i) end
end)
apply.fastLoot = function(on) loot:Watch(on) end

local bind = frame({ "LOOT_BIND_CONFIRM" }, function(_, _, slot)
    if IsInGroup and IsInGroup() then return end
    if ConfirmLootSlot then ConfirmLootSlot(slot) end
    if StaticPopup_Hide then StaticPopup_Hide("LOOT_BIND") end
end)
apply.noLootWarn = function(on) bind:Watch(on) end

---------------------------------------------------------------- summons and resurrections

local summon = frame({ "CONFIRM_SUMMON" }, function()
    if UnitAffectingCombat("player") then return end
    C_Timer.After(0.5, function()
        if UnitAffectingCombat("player") then return end
        if C_SummonInfo and C_SummonInfo.ConfirmSummon then C_SummonInfo.ConfirmSummon() elseif ConfirmSummon then ConfirmSummon() end
        if StaticPopup_Hide then StaticPopup_Hide("CONFIRM_SUMMON") end
    end)
end)
apply.acceptSummon = function(on) summon:Watch(on) end

local function unitByName(name)
    if type(name) ~= "string" or secret(name) then return nil end
    local list = IsInRaid() and "raid" or "party"
    for i = 1, (IsInRaid() and 40 or 4) do
        local u = list .. i
        local n = UnitName(u)
        if not secret(n) and n and n == name then return u end
    end
end
local res = frame({ "RESURRECT_REQUEST" }, function(_, _, name)
    if Q.On("resNoCombat") then
        local u = unitByName(name)
        if u and UnitAffectingCombat(u) then return end
    end
    if AcceptResurrect then AcceptResurrect() end
    if StaticPopup_Hide then StaticPopup_Hide("RESURRECT") StaticPopup_Hide("RESURRECT_NO_SICKNESS") StaticPopup_Hide("RESURRECT_NO_TIMER") end
end)
apply.acceptRes = function(on) res:Watch(on) end

---------------------------------------------------------------- gossip and quests

-- service NPCs only: flight masters, vendors, trainers, bankers
local SERVICE_ICON = { [132057] = true, [132060] = true, [132058] = true, [132050] = true }
local function questCount()
    local G = C_GossipInfo
    if not G then return 0, 0 end
    local a = G.GetAvailableQuests and G.GetAvailableQuests() or {}
    local c = G.GetActiveQuests and G.GetActiveQuests() or {}
    return #a, #c
end
local function gossipSkip()
    local G = C_GossipInfo
    if not (G and G.GetOptions and G.SelectOption) then return end
    local opts = G.GetOptions() or {}
    if #opts ~= 1 then return end
    local avail, active = questCount()
    if avail > 0 or active > 0 then return end
    local o = opts[1]
    if o and SERVICE_ICON[o.icon] and o.gossipOptionID then G.SelectOption(o.gossipOptionID) end
end

local function questGossip()
    local G = C_GossipInfo
    if not G then return false end
    if Q.On("questTurnIn") and G.GetActiveQuests and G.SelectActiveQuest then
        for _, q in ipairs(G.GetActiveQuests() or {}) do
            if q.isComplete and q.questID then G.SelectActiveQuest(q.questID) return true end
        end
    end
    if Q.On("questAccept") and G.GetAvailableQuests and G.SelectAvailableQuest then
        for _, q in ipairs(G.GetAvailableQuests() or {}) do
            if q.questID and not q.isTrivial then G.SelectAvailableQuest(q.questID) return true end
        end
    end
    return false
end

local gossip = frame({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_ACCEPT_CONFIRM" }, function(_, event)
    if paused() then return end
    local auto = Q.On("questAccept") or Q.On("questTurnIn")
    if event == "GOSSIP_SHOW" then
        if auto and questGossip() then return end
        if Q.On("gossipSkip") then gossipSkip() end
    elseif not auto then
        return
    elseif event == "QUEST_GREETING" then
        if Q.On("questTurnIn") and GetNumActiveQuests then
            for i = 1, GetNumActiveQuests() do
                local _, done = GetActiveTitle(i)
                if done then SelectActiveQuest(i) return end
            end
        end
        if Q.On("questAccept") and GetNumAvailableQuests then
            if GetNumAvailableQuests() > 0 then SelectAvailableQuest(1) end
        end
    elseif event == "QUEST_DETAIL" then
        if Q.On("questAccept") then
            if QuestGetAutoAccept and QuestGetAutoAccept() then
                if AcknowledgeAutoAcceptQuest then AcknowledgeAutoAcceptQuest() end
            else
                AcceptQuest()
            end
        end
    elseif event == "QUEST_ACCEPT_CONFIRM" then
        if Q.On("questAccept") and ConfirmAcceptQuest then ConfirmAcceptQuest() if StaticPopup_Hide then StaticPopup_Hide("QUEST_ACCEPT") end end
    elseif event == "QUEST_PROGRESS" then
        if Q.On("questTurnIn") and IsQuestCompletable and IsQuestCompletable() then CompleteQuest() end
    elseif event == "QUEST_COMPLETE" then
        -- only when there's no reward to choose
        if Q.On("questTurnIn") and (GetNumQuestChoices() or 0) <= 1 then GetQuestReward(GetNumQuestChoices() or 0) end
    end
end)
local function rewatchGossip() gossip:Watch(Q.On("gossipSkip") or Q.On("questAccept") or Q.On("questTurnIn")) end
apply.gossipSkip, apply.questAccept, apply.questTurnIn = rewatchGossip, rewatchGossip, rewatchGossip

---------------------------------------------------------------- trainers

local trainAll
local function buildTrainAll()
    if trainAll or not ClassTrainerFrame then return end
    local anchor = ClassTrainerTrainButton
    if not anchor then return end
    trainAll = CreateFrame("Button", nil, ClassTrainerFrame, "UIPanelButtonTemplate")
    trainAll:SetSize(80, anchor:GetHeight() or 22)
    trainAll:SetText("Train all")
    trainAll:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
    trainAll:SetScript("OnClick", function()
        local money = GetMoney()
        for i = GetNumTrainerServices(), 1, -1 do
            local _, _, kind = GetTrainerServiceInfo(i)
            local cost = GetTrainerServiceCost(i) or 0
            if kind == "available" and cost <= money then
                money = money - cost
                BuyTrainerService(i)
            end
        end
    end)
    trainAll:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Addon.TrText("Train all"))
        GameTooltip:AddLine(Addon.TrText("Learns everything you can afford here."), 0.75, 0.78, 0.82, true)
        GameTooltip:Show()
    end)
    trainAll:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local function paintTrainAll()
    buildTrainAll()
    if not trainAll then return end
    local any = false
    for i = 1, GetNumTrainerServices() or 0 do
        local _, _, kind = GetTrainerServiceInfo(i)
        if kind == "available" then any = true break end
    end
    trainAll:SetShown(Q.On("trainAll"))
    trainAll:SetEnabled(any)
end
-- the trainer window is loaded on demand, so wait a frame for it
local trainer = frame({ "TRAINER_SHOW", "TRAINER_UPDATE" }, function() C_Timer.After(0, paintTrainAll) end)
apply.trainAll = function(on)
    trainer:Watch(on)
    if trainAll then trainAll:SetShown(on) end
end

---------------------------------------------------------------- loot worth selling

-- The least an item has to fetch for the notice, in gold: set by hand, or by level (1 gold to level 10,
-- rising to 10 gold at 60)
local LEVEL_STEPS = { { 10, 1 }, { 20, 2 }, { 30, 3 }, { 40, 5 }, { 50, 7 }, { 59, 8 }, { 999, 10 } }
function Q.LootValueGold()
    local set = tonumber(Q.Get("lootValueMin"))
    if set and set > 0 then return set end
    local lv = UnitLevel and UnitLevel("player") or 60
    if type(lv) ~= "number" or secret(lv) then lv = 60 end
    for _, st in ipairs(LEVEL_STEPS) do if lv <= st[1] then return st[2] end end
    return 10
end

local notice
local function noticeFrame()
    if notice then return notice end
    local K = Addon.UIKit
    if not (K and K.Surface and K.T) then return nil end
    notice = CreateFrame("Frame", "FojjiCoreLootNotice", UIParent)
    notice:SetFrameStrata("HIGH")
    notice:SetSize(260, 40)
    notice:SetPoint("TOP", UIParent, "TOP", 0, -150)
    notice:EnableMouse(false)
    K.Surface(notice, "frame", 0.94, "border", 1)
    notice.edge = K.solid(notice:CreateTexture(nil, "ARTWORK"), "accent", 1)
    notice.edge:SetPoint("TOPLEFT", 1, -1)
    notice.edge:SetPoint("BOTTOMLEFT", 1, 1)
    notice.edge:SetWidth(2)
    notice.icon = notice:CreateTexture(nil, "ARTWORK")
    notice.icon:SetSize(26, 26)
    notice.icon:SetPoint("LEFT", 11, 0)
    notice.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    notice.name = K.T(notice, 12, "white")
    notice.name:SetPoint("TOPLEFT", notice.icon, "TOPRIGHT", 9, 0)
    notice.name:SetWordWrap(false)
    notice.worth = K.T(notice, 11, "dim")
    notice.worth:SetPoint("BOTTOMLEFT", notice.icon, "BOTTOMRIGHT", 9, 0)
    notice.worth:SetWordWrap(false)
    notice:Hide()
    local fade = notice:CreateAnimationGroup()
    local a = fade:CreateAnimation("Alpha")
    a:SetFromAlpha(1) a:SetToAlpha(0) a:SetDuration(0.6) a:SetStartDelay(3.4)
    fade:SetScript("OnFinished", function() notice:Hide() end)
    notice.fade = fade
    return notice
end

-- one notice at a time; a newer find replaces the one showing
local function showNotice(link, icon, price, qty)
    local f = noticeFrame()
    if not f then return end
    local money = Addon.Money and Addon.Money(price) or (GetCoinTextureString and GetCoinTextureString(price)) or tostring(price)
    f.icon:SetTexture(icon or 134400)
    f.name:SetText(link .. ((qty and qty > 1) and ("|cffffffff x" .. qty .. "|r") or ""))
    f.worth:SetText(Addon.Tr("Worth %s on the Auction House"):format(money))
    local w = math.max(f.name:GetUnboundedStringWidth(), f.worth:GetUnboundedStringWidth())
    f:SetWidth(math.ceil(w) + 11 + 26 + 9 + 14)
    f.fade:Stop()
    f:SetAlpha(1)
    f:Show()
    f.fade:Play()
end

local SELF_LOOT = LOOT_ITEM_SELF and (LOOT_ITEM_SELF:gsub("%%s.*$", ""))
local SELF_LOOT_MANY = LOOT_ITEM_SELF_MULTIPLE and (LOOT_ITEM_SELF_MULTIPLE:gsub("%%s.*$", ""))
local lootWatch = frame({ "CHAT_MSG_LOOT" }, function(_, _, msg)
    if type(msg) ~= "string" or secret(msg) then return end
    local _, kind = IsInInstance()
    if kind == "raid" then return end
    local one = SELF_LOOT and msg:find(SELF_LOOT, 1, true) == 1
    local many = SELF_LOOT_MANY and msg:find(SELF_LOOT_MANY, 1, true) == 1
    if not (one or many) then return end
    local link = msg:match("(|c[^|]*|Hitem:.-|h|r)") or msg:match("(|Hitem:.-|h%[.-%]|h)")
    local id = tonumber(msg:match("item:(%d+)"))
    if not (id and link) then return end
    -- green or better, from the link's own colour so nothing needs loading
    local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    if type(quality) ~= "number" then
        local hex = link:match("^|c(%x+)")
        local q
        for n = 0, 7 do
            local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[n]
            if c and c.hex and hex and c.hex:lower():find(hex:lower(), 1, true) then q = n end
        end
        quality = q
    end
    if not (quality and quality >= 2) then return end
    local AH = Addon.Auctions
    local price = AH and AH.Price and AH.Price(id)
    if type(price) ~= "number" or price <= 0 then return end
    local qty = many and tonumber(msg:match("x(%d+)%.?%s*$")) or 1
    if price < Q.LootValueGold() * 10000 then return end
    local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    showNotice(link, icon, price, qty)
end)
apply.lootValue = function(on) lootWatch:Watch(on) end

---------------------------------------------------------------- dressing room: Naked

-- takes everything off the model, so a single piece can be seen on its own
local function undress()
    local f = _G.DressUpFrame
    if not f then return end
    local scene = f.ModelScene
    local actor = scene and scene.GetPlayerActor and scene:GetPlayerActor()
    if actor and actor.Undress then pcall(actor.Undress, actor) return end
    local model = f.DressUpModel or _G.DressUpModelFrame or _G.DressUpModel
    if model and model.Undress then pcall(model.Undress, model) end
end
local nakedBtn
local function placeNaked()
    local f = _G.DressUpFrame
    if not f then return end
    local reset = f.ResetButton or _G.DressUpFrameResetButton
    if not reset then return end
    if not nakedBtn then
        nakedBtn = CreateFrame("Button", "FojjiCoreDressNaked", f, "UIPanelButtonTemplate")
        nakedBtn:SetText("Naked")
        nakedBtn:SetScript("OnClick", undress)
    end
    local fs = nakedBtn:GetFontString()
    local textW = fs and math.ceil(fs:GetUnboundedStringWidth()) or 40
    nakedBtn:SetSize(math.max(reset:GetWidth() or 80, textW + 24), reset:GetHeight() or 22)
    nakedBtn:SetFrameLevel(reset:GetFrameLevel())
    nakedBtn:ClearAllPoints()
    nakedBtn:SetPoint("RIGHT", reset, "LEFT", 0, 0)
    nakedBtn:SetShown(Q.On("dressNaked"))
end
local dressHooked
local function hookDress()
    local f = _G.DressUpFrame
    if dressHooked or not f then return end
    dressHooked = true
    f:HookScript("OnShow", placeNaked)
    if f:IsShown() then placeNaked() end
end
apply.dressNaked = function(on)
    hookDress()
    if nakedBtn then nakedBtn:SetShown(on and true or false) elseif on then placeNaked() end
end
do
    local w = CreateFrame("Frame")
    w:RegisterEvent("PLAYER_LOGIN")
    w:SetScript("OnEvent", function()
        hookDress()
        -- the dressing room can load on demand
        if not dressHooked and EventUtil and EventUtil.ContinueOnAddOnLoaded then
            pcall(EventUtil.ContinueOnAddOnLoaded, "Blizzard_DressUpFrame", hookDress)
        end
    end)
end

---------------------------------------------------------------- error spam

local SPAM = {}
for _, key in ipairs({ "ERR_ABILITY_COOLDOWN", "ERR_SPELL_COOLDOWN", "ERR_ITEM_COOLDOWN", "ERR_OUT_OF_RAGE", "ERR_OUT_OF_ENERGY",
    "ERR_OUT_OF_MANA", "ERR_OUT_OF_FOCUS", "ERR_OUT_OF_RUNIC_POWER", "ERR_OUT_OF_RANGE", "ERR_NO_ATTACK_TARGET", "ERR_GENERIC_NO_TARGET",
    "ERR_INVALID_ATTACK_TARGET", "ERR_BADATTACKFACING", "ERR_BADATTACKPOS", "ERR_NOT_IN_COMBAT", "SPELL_FAILED_NO_COMBO_POINTS",
    "SPELL_FAILED_TARGETS_DEAD", "SPELL_FAILED_SPELL_IN_PROGRESS", "SPELL_FAILED_NOT_READY", "SPELL_FAILED_UNIT_NOT_INFRONT",
    "SPELL_FAILED_BAD_TARGETS", "SPELL_FAILED_OUT_OF_RANGE", "SPELL_FAILED_MOVING", "SPELL_FAILED_NOT_BEHIND", "SPELL_FAILED_CASTER_AURASTATE",
    "SPELL_FAILED_TARGET_AURASTATE", "OUT_OF_ENERGY", "OUT_OF_RAGE", "OUT_OF_MANA" }) do
    local text = _G[key]
    if type(text) == "string" then SPAM[text] = true end
end
local errorsHooked
local errorFilter = frame({ "UI_ERROR_MESSAGE" }, function(_, event, kind, msg)
    local hide = type(msg) == "string" and not secret(msg) and SPAM[msg]
    if hide and (Q.Get("errorsWhen") ~= "combat" or UnitAffectingCombat("player")) then return end
    local handler = UIErrorsFrame and UIErrorsFrame:GetScript("OnEvent")
    if handler then handler(UIErrorsFrame, event, kind, msg) end
end)
apply.hideErrors = function(on)
    if not UIErrorsFrame then return end
    if on then
        UIErrorsFrame:UnregisterEvent("UI_ERROR_MESSAGE")
        errorsHooked = true
    elseif errorsHooked then
        UIErrorsFrame:RegisterEvent("UI_ERROR_MESSAGE")
        errorsHooked = nil
    end
    errorFilter:Watch(on)
end

---------------------------------------------------------------- item comparison

-- the "Equipped" tooltips next to an item: only while a key is held, unless left to the game.
-- The game's own setting is remembered and put back when this is set to Game setting.
local COMPARE_KEYS = { SHIFT = true, CTRL = true, ALT = true }
local compareWaiting
local function compareMode()
    local m = Q.Get("compareMode")
    if m == "game" or COMPARE_KEYS[m] then return m end
    return "game"
end
Q.CompareMode = compareMode
local function applyCompare()
    if not (GetCVar and SetCVar) then return end
    if InCombatLockdown and InCombatLockdown() then compareWaiting = true return end
    compareWaiting = nil
    local m = compareMode()
    if m == "game" then
        local was = Q.Get("compareWas")
        if was ~= nil then pcall(SetCVar, "alwaysCompareItems", was) Q.SetValue("compareWas", nil) end
        if SetModifiedClick then pcall(SetModifiedClick, "COMPAREITEMS", "SHIFT") end
        return
    end
    if Q.Get("compareWas") == nil then Q.SetValue("compareWas", GetCVar("alwaysCompareItems") or "1") end
    pcall(SetCVar, "alwaysCompareItems", "0")
    if SetModifiedClick then pcall(SetModifiedClick, "COMPAREITEMS", m) end
end
Q.ApplyCompare = applyCompare
local compareFrame = CreateFrame("Frame")
compareFrame:RegisterEvent("PLAYER_LOGIN")
compareFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
compareFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" or compareWaiting then applyCompare() end
    -- 4.0.82 stopped hiding the Equipped tooltips unless asked: said once, to anyone who had it the old way
    if event == "PLAYER_LOGIN" and Q.Get("compareMode") == nil and not Q.Get("compareTold") and next(db()) ~= nil then
        Q.SetValue("compareTold", true)
        C_Timer.After(8, function()
            if Addon.Print then
                Addon.Print("Item comparison is back to the game's own setting, so the Equipped tooltips show again. To show them only while you hold Shift, choose Hold Shift under Tweaks > Tooltips > Item Comparison.")
            end
        end)
    end
end)

---------------------------------------------------------------- camera

-- the distance the player had is kept and put back when the option is turned off. Anyone who turned
-- it on before that was kept goes back to the game's default.
local zoomDefault
local booting = false
apply.maxZoom = function(on)
    if not (GetCVar and SetCVar) then return end
    if on then
        if zoomDefault == nil then zoomDefault = (GetCVarDefault and GetCVarDefault("cameraDistanceMaxZoomFactor")) or "1.9" end
        local cur = GetCVar("cameraDistanceMaxZoomFactor")
        if not booting and Q.Get("zoomWas") == nil and cur ~= nil then db().zoomWas = cur end
        SetCVar("cameraDistanceMaxZoomFactor", "4")
        -- the client caps it; keep whatever it allowed
    else
        local was = Q.Get("zoomWas")
        db().zoomWas = nil
        if was == nil then was = zoomDefault or (GetCVarDefault and GetCVarDefault("cameraDistanceMaxZoomFactor")) end
        if was ~= nil then SetCVar("cameraDistanceMaxZoomFactor", was) end
    end
end

---------------------------------------------------------------- weather

-- the game's weather density (rain, snow, sandstorms): 0 is the thinnest it goes, 3 is full.
-- The raid setting is kept in step, and the old values come back when the option is turned off.
local WEATHER = { "WeatherDensity", "RAIDweatherDensity" }
local weatherHooked = false
local function weatherLevel() return tostring(tonumber(Q.Get("weatherLevel")) or 0) end
local function setWeather()
    for _, cv in ipairs(WEATHER) do
        if GetCVar(cv) ~= nil and GetCVar(cv) ~= weatherLevel() then pcall(SetCVar, cv, weatherLevel()) end
    end
end
apply.weather = function(on)
    if not (GetCVar and SetCVar) then return end
    if on then
        local was = Q.Get("weatherWas")
        if type(was) ~= "table" then
            was = {}
            for _, cv in ipairs(WEATHER) do was[cv] = GetCVar(cv) end
            db().weatherWas = was
        end
        setWeather()
        -- the game's particle density setting drags weather along with it, so put ours back after it
        if not weatherHooked and hooksecurefunc then
            weatherHooked = true
            hooksecurefunc("SetCVar", function(cv)
                if Q.On("weather") and (cv == "graphicsParticleDensity" or cv == "raidGraphicsParticleDensity") then
                    C_Timer.After(0.1, setWeather)
                end
            end)
        end
    else
        local was = Q.Get("weatherWas")
        if type(was) == "table" then
            for cv, v in pairs(was) do if v ~= nil then pcall(SetCVar, cv, v) end end
        end
        db().weatherWas = nil
    end
end

---------------------------------------------------------------- screen effects

-- options that switch a few of the game's screen-effect settings off, and put back
-- whatever they were before when turned off again
local function cvarToggle(key, cvars)
    apply[key] = function(on)
        if not (GetCVar and SetCVar) then return end
        local wasKey = key .. "Was"
        if on then
            local was = Q.Get(wasKey)
            if type(was) ~= "table" then
                was = {}
                for _, cv in ipairs(cvars) do was[cv] = GetCVar(cv) end
                db()[wasKey] = was
            end
            for _, cv in ipairs(cvars) do if GetCVar(cv) ~= nil then pcall(SetCVar, cv, "0") end end
        else
            local was = Q.Get(wasKey)
            if type(was) == "table" then
                for cv, v in pairs(was) do if v ~= nil then pcall(SetCVar, cv, v) end end
            end
            db()[wasKey] = nil
        end
    end
end
-- the blurry haze from being drunk (the same setting drives the game's full-screen glow)
cvarToggle("noHaze", { "ffxGlow" })
-- the grey screen while dead and the Netherstorm/netherworld tint
cvarToggle("noScreenFx", { "ffxDeath", "ffxNether" })

---------------------------------------------------------------- durability

local dura
local function paintDura()
    if not dura then return end
    local lowest, have = 1, false
    for slot = 1, 18 do
        local cur, max = GetInventoryItemDurability(slot)
        if cur and max and max > 0 then
            have = true
            lowest = math.min(lowest, cur / max)
        end
    end
    if not have then dura:SetText("") return end
    local pct = math.floor(lowest * 100 + 0.5)
    local col = pct <= 20 and "|cffff5555" or pct <= 50 and "|cffffd27a" or "|cffffffff"
    dura:SetText("Durability " .. col .. pct .. "%|r")
end
local duraEv = frame({ "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED" }, function() if dura and dura:IsVisible() then paintDura() end end)
apply.durability = function(on)
    local host = PaperDollFrame
    if on and host and not dura then
        local model = CharacterModelScene or CharacterModelFrame
        dura = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if model then dura:SetPoint("BOTTOM", model, "BOTTOM", 0, 6) else dura:SetPoint("BOTTOM", host, "BOTTOM", 0, 90) end
        host:HookScript("OnShow", function() if Q.On("durability") then paintDura() end end)
    end
    if dura then dura:SetShown(on) if on then paintDura() end end
    duraEv:Watch(on)
end

---------------------------------------------------------------- item destroy

local destroyHooked
apply.easyDelete = function(on)
    if not on or destroyHooked or not hooksecurefunc or not StaticPopup_Show then return end
    destroyHooked = true
    hooksecurefunc("StaticPopup_Show", function(which)
        if not Q.On("easyDelete") then return end
        if which ~= "DELETE_GOOD_ITEM" and which ~= "DELETE_GOOD_QUEST_ITEM" then return end
        local dialog = StaticPopup_FindVisible and StaticPopup_FindVisible(which)
        local box = dialog and (dialog.editBox or dialog.EditBox or (dialog.GetEditBox and dialog:GetEditBox()))
        if box and DELETE_ITEM_CONFIRM_STRING then box:SetText(DELETE_ITEM_CONFIRM_STRING) end
    end)
end

---------------------------------------------------------------- chat

local function chatFrames(fn)
    for i = 1, tonumber(NUM_CHAT_WINDOWS) or 10 do
        local f = _G["ChatFrame" .. i]
        if f then fn(f, i) end
    end
end
apply.chatNoFade = function(on) chatFrames(function(f) if f.SetFading then f:SetFading(not on) end end) end
apply.chatArrows = function(on)
    chatFrames(function(_, i)
        local eb = _G["ChatFrame" .. i .. "EditBox"]
        if eb and eb.SetAltArrowKeyMode then eb:SetAltArrowKeyMode(not on) end
    end)
end
apply.chatUnclamp = function(on)
    chatFrames(function(f)
        if f.SetClampedToScreen then f:SetClampedToScreen(not on) end
        if on and f.SetClampRectInsets then f:SetClampRectInsets(0, 0, 0, 0) end
    end)
end
local hiddenButtons = {}
local function hideButton(b)
    if not b or hiddenButtons[b] then return end
    hiddenButtons[b] = true
    b:Hide()
    hooksecurefunc(b, "Show", function(self) if Q.On("chatNoButtons") then self:Hide() end end)
end
apply.chatNoButtons = function(on)
    -- built from names: a button this client doesn't have must not end the list early
    local list = {}
    for _, n in ipairs({ "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton", "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton" }) do
        if _G[n] then list[#list + 1] = _G[n] end
    end
    chatFrames(function(f) list[#list + 1] = f.buttonFrame or _G[f:GetName() .. "ButtonFrame"] end)
    for _, b in ipairs(list) do
        if b then
            if on then hideButton(b) b:Hide() elseif hiddenButtons[b] then b:Show() end
        end
    end
end

local function itemInstant(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (f and id) then return nil end
    return f(id)
end

---------------------------------------------------------------- copy chat

-- a small button on each chat window opens what it shows as plain text to copy
local copyButtons = {}
local function chatText(cf)
    local lines = {}
    local n = cf.GetNumMessages and cf:GetNumMessages() or 0
    for i = 1, n do
        local ok, text = pcall(cf.GetMessageInfo, cf, i)
        if ok and type(text) == "string" and not secret(text) then
            text = text:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|H.-|h(.-)|h", "%1")
                :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
            lines[#lines + 1] = text
        end
    end
    return table.concat(lines, "\n")
end
local function copyButton(cf)
    local b = copyButtons[cf]
    if b then return b end
    b = CreateFrame("Button", nil, cf)
    b:SetSize(18, 18)
    b:SetPoint("TOPRIGHT", cf, "TOPRIGHT", -2, -2)
    b:SetFrameLevel(cf:GetFrameLevel() + 6)
    Addon.UIKit.Glyph(b, "icon-copy", 14, "text"):SetPoint("CENTER")
    b:SetAlpha(0.4)
    b:SetScript("OnEnter", function(self)
        self:SetAlpha(1)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(Addon.TrText("Copy chat"))
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) self:SetAlpha(0.4) GameTooltip:Hide() end)
    b:SetScript("OnClick", function()
        local K = Addon.UIKit
        local text = chatText(cf)
        if K and K.CopyBox then K.CopyBox("Chat", text ~= "" and text or "(nothing to copy)", nil, true) end
    end)
    copyButtons[cf] = b
    return b
end
apply.chatCopy = function(on)
    for i = 1, tonumber(NUM_CHAT_WINDOWS) or 10 do
        local cf = _G["ChatFrame" .. i]
        if cf then
            if on then copyButton(cf):Show() elseif copyButtons[cf] then copyButtons[cf]:Hide() end
        end
    end
end

---------------------------------------------------------------- guild chat levels

-- Puts the sender's level at the start of guild and officer messages, read from the guild roster.
-- Uses Blizzard's message filter, so the chat code itself is never touched.
local guildLevels, rosterAsked = {}, 0
local function askRoster()
    if GetTime() - rosterAsked < 30 then return end
    rosterAsked = GetTime()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) elseif GuildRoster then pcall(GuildRoster) end
end
local function readRoster()
    if not (IsInGuild and IsInGuild() and GetGuildRosterInfo) then return end
    wipe(guildLevels)
    for i = 1, (tonumber((GetNumGuildMembers())) or 0) do
        local name, _, _, level = GetGuildRosterInfo(i)
        if type(name) == "string" and not secret(name) and tonumber(level) then
            guildLevels[name] = tonumber(level)
            guildLevels[name:gsub("%-.*$", "")] = tonumber(level)
        end
    end
end
local rosterDirty, rosterReadAt = true, -60
local function guildFilter(_, _, msg, author, ...)
    if secret(msg) or secret(author) or type(msg) ~= "string" or type(author) ~= "string" then return false end
    -- read the guild list only when a guild message arrives, at most every 10 seconds
    if rosterDirty and GetTime() - rosterReadAt > 10 then
        rosterDirty, rosterReadAt = false, GetTime()
        pcall(readRoster)
    end
    local lvl = guildLevels[author] or guildLevels[author:gsub("%-.*$", "")]
    if not lvl then askRoster() return false end
    -- max-level players get no tag; only people still levelling do
    local cap = (GetMaxPlayerLevel and tonumber(GetMaxPlayerLevel())) or 60
    if lvl >= cap then return false end
    return false, "|cffb0b0b0(" .. lvl .. ")|r " .. msg, author, ...
end
local function filterApi(add)
    if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
        return add and ChatFrameUtil.AddMessageEventFilter or ChatFrameUtil.RemoveMessageEventFilter
    end
    return add and ChatFrame_AddMessageEventFilter or ChatFrame_RemoveMessageEventFilter
end
local guildWatch = frame({ "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE" }, function() rosterDirty = true end)
local filtering
apply.chatGuildLevels = function(on)
    guildWatch:Watch(on)
    if on ~= (filtering or false) then
        local fn = filterApi(on)
        if fn then
            for _, e in ipairs({ "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER" }) do pcall(fn, e, guildFilter) end
            filtering = on
        end
    end
    if on then
        pcall(readRoster)
        rosterAsked = 0
        askRoster()
    end
end

---------------------------------------------------------------- quick disenchant

-- Alt+click an item in your bags to disenchant it. A secure button sits over the bag slot only
-- while Alt is held, out of combat, and only for items that can be disenchanted.
local DISENCHANT = 13262
local de, deAt
local function deName()
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(DISENCHANT) or (GetSpellInfo and GetSpellInfo(DISENCHANT))
    if not name then return nil end
    local known = IsPlayerSpell and IsPlayerSpell(DISENCHANT)
    if not known and IsSpellKnown then known = IsSpellKnown(DISENCHANT) end
    return known and name or nil
end
local function canDisenchant(bag, slot)
    if not (C_Container and C_Container.GetContainerItemInfo) then return false end
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if type(info) ~= "table" or secret(info.itemID) or not info.itemID then return false end
    local q = info.quality
    if type(q) ~= "number" or secret(q) or q < 2 or q > 4 then return false end
    local _, _, _, equipLoc, _, classID = itemInstant(info.itemID)
    if secret(equipLoc) or secret(classID) then return false end
    local AH = Addon.Auctions
    if AH and AH.CanDisenchant then return AH.CanDisenchant(info.itemID, classID, equipLoc, info.hyperlink) end
    return (classID == 2 or classID == 4) and equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE"
end
local function deHide()
    if de and de:IsShown() and not InCombatLockdown() then de:Hide() end
end
local function deUpdate()
    if not (Q.On("quickDE") and deAt and IsAltKeyDown() and not InCombatLockdown()) then deHide() return end
    local owner, bag, slot = deAt.owner, deAt.bag, deAt.slot
    if not (owner and owner:IsVisible() and (owner:IsMouseOver() or (de and de:IsMouseOver()))) then deHide() return end
    local name = deName()
    if not (name and canDisenchant(bag, slot)) then deHide() return end
    if not de then
        de = CreateFrame("Button", "FojjiCoreQuickDisenchant", UIParent, "SecureActionButtonTemplate")
        de:RegisterForClicks("AnyUp", "AnyDown")
        de:SetAttribute("type", "macro")
        local glow = de:CreateTexture(nil, "OVERLAY")
        glow:SetAllPoints()
        glow:SetColorTexture(0.6, 0.3, 1, 0.25)
        de:SetScript("OnLeave", function() GameTooltip:Hide() C_Timer.After(0, deUpdate) end)
        de:SetScript("OnEnter", function(self)
            if deAt then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetBagItem(deAt.bag, deAt.slot)
                GameTooltip:Show()
            end
        end)
    end
    de:SetAttribute("macrotext", ("/cast %s\n/use %d %d"):format(name, bag, slot))
    de:ClearAllPoints()
    de:SetAllPoints(owner)
    de:SetFrameStrata("DIALOG")
    de:Show()
end
local deWatch = frame({ "MODIFIER_STATE_CHANGED", "PLAYER_REGEN_DISABLED", "BAG_UPDATE_DELAYED" }, function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then deHide() else deUpdate() end
end)
local deHooked
apply.quickDE = function(on)
    deWatch:Watch(on)
    if on and not deHooked and GameTooltip and GameTooltip.SetBagItem then
        deHooked = true
        hooksecurefunc(GameTooltip, "SetBagItem", function(tt, bag, slot)
            if not Q.On("quickDE") or tt:GetOwner() == de then return end
            if type(bag) ~= "number" or type(slot) ~= "number" then return end
            deAt = { owner = tt:GetOwner(), bag = bag, slot = slot }
            if deName() and canDisenchant(bag, slot) then
                tt:AddLine(Addon.TrText("Alt+click to disenchant"), 0.7, 0.55, 1)
                tt:Show()
            end
            deUpdate()
        end)
    end
    if not on then deAt = nil deHide() end
end

---------------------------------------------------------------- fishing

-- One key: with a fishing pole on, it casts Fishing, and while the line is out it reels the
-- bobber in through the game's interact key. Only the key the player picks is borrowed, and only
-- while a pole is equipped and out of combat. The few game settings it changes while fishing go
-- back as soon as the line is in.
local FISHING = 7620
local fishName
local fishOwner = CreateFrame("Frame")
local fishCast, fishMode
local FISH_CVARS = { SoftTargetInteract = "3", SoftTargetInteractRange = "30", SoftTargetInteractArc = "2" }

local function fishingSpell()
    fishName = fishName or (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(FISHING)) or (GetSpellInfo and GetSpellInfo(FISHING))
    return fishName
end
local function poleOn()
    local id = GetInventoryItemID and GetInventoryItemID("player", 16)
    if not id then return false end
    local _, _, _, _, _, classID, subID = itemInstant(id)
    return classID == 2 and subID == 20
end
local function fishKey() return Q.Get("fishBind") or "BUTTON4" end

-- turns on the soft targeting that highlights the bobber. The settings are applied on every cast:
-- before, a left-over saved copy (a crash, a logout mid-cast) skipped them, so the bobber wasn't
-- highlighted and the key did nothing. The player's own values are saved only once.
local function cvarsOn()
    local saved = Q.Get("fishRestore")
    local fresh = type(saved) ~= "table"
    if fresh then saved = {} end
    for cv, v in pairs(FISH_CVARS) do
        local old = GetCVar and GetCVar(cv)
        if old ~= nil then
            if fresh then saved[cv] = old end
            local o, w = tonumber(old), tonumber(v)
            if o and w and o < w then pcall(SetCVar, cv, v) end
        end
    end
    if fresh then Q.SetValue("fishRestore", saved) end
end
local function cvarsOff()
    local saved = Q.Get("fishRestore")
    if type(saved) ~= "table" then return end
    for cv, old in pairs(saved) do
        local now, ours = tonumber(GetCVar(cv)), tonumber(FISH_CVARS[cv])
        if now and ours and now == ours and tonumber(old) ~= ours then pcall(SetCVar, cv, old) end
    end
    Q.SetValue("fishRestore", nil)
end

-- The key does one thing at a time: cast, wait a moment, then reel in once the bobber is in reach.
-- When the bobber lands too far away, or something nearby takes the interact target, the same key
-- casts again instead.
local fishWait, fishDouble
local line
-- best first, each with the Fishing skill it needs
local LURES = { { 6533, 100 }, { 6532, 100 }, { 7307, 100 }, { 6811, 50 }, { 6530, 50 }, { 6529, 1 } }
if Addon.IsForever then table.insert(LURES, 4, { 291005, 50 }) end -- Camper's Lure, +60
local fishingSkillOf
local function lureToUse()
    if not Q.On("fishLure") then return nil end
    if GetWeaponEnchantInfo and GetWeaponEnchantInfo() then return nil end
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not count then return nil end
    local skill = fishingSkillOf and fishingSkillOf()
    if not skill or skill <= 0 then skill = 999 end
    for _, l in ipairs(LURES) do
        local n = count(l[1])
        if type(n) == "number" and n > 0 and skill >= l[2] then return l[1] end
    end
end
local function castText()
    local cast = "/cast " .. (fishingSpell() or "Fishing")
    local lure = lureToUse()
    -- if the lure can't go on, the line after it still casts
    if lure then return "/use item:" .. lure .. "\n/use 16\n" .. cast end
    return cast
end
local function castButton()
    if not fishCast then
        fishCast = CreateFrame("Button", "FojjiCoreFishCast", UIParent, "SecureActionButtonTemplate")
        fishCast:RegisterForClicks("AnyUp", "AnyDown")
        fishCast:SetAttribute("type", "macro")
    end
    fishCast:SetAttribute("macrotext", castText())
    return fishCast
end
local function waitButton()
    if not fishWait then fishWait = CreateFrame("Button", "FojjiCoreFishWait", UIParent) end
    return fishWait
end
local function doubleClick() return fishKey() == "DOUBLERIGHT" end

local disarmDouble
local function setKey(mode)
    if InCombatLockdown() then return end
    if mode == fishMode and mode ~= "cast" then return end
    if fishMode == "reel" and disarmDouble then disarmDouble() end
    ClearOverrideBindings(fishOwner)
    fishMode = nil
    if not (Q.On("fishKey") and mode) then return end
    fishMode = mode
    if mode == "cast" or mode == "recast" then castButton() end
    if doubleClick() then return end
    local key = fishKey()
    if mode == "cast" or mode == "recast" then
        SetOverrideBindingClick(fishOwner, true, key, "FojjiCoreFishCast")
    elseif mode == "wait" then
        SetOverrideBindingClick(fishOwner, true, key, waitButton():GetName())
    else
        SetOverrideBinding(fishOwner, true, key, "INTERACTTARGET")
    end
end
local function idleKey()
    if poleOn() and fishingSpell() then setKey("cast") else setKey(nil) end
end

local bobberName
local function bobberState()
    if not UnitGUID then return "unknown" end
    local ok, guid = pcall(UnitGUID, "softinteract")
    if not ok or secret(guid) then return "unknown" end
    if type(guid) ~= "string" then return "none" end
    if guid:find("^GameObject") then
        if guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-") == "35591" then
            if not bobberName then
                local name = UnitName("softinteract")
                if type(name) == "string" and not secret(name) then bobberName = name end
            end
            return "bobber"
        end
        local name = UnitName("softinteract")
        if bobberName and type(name) == "string" and not secret(name) and name == bobberName then return "bobber" end
    end
    return "other"
end

local REEL_AFTER = { [0.5] = true, [1] = true, [2] = true, [3] = true }
local function reelAfter()
    local v = tonumber(Q.Get("fishReelAfter"))
    return REEL_AFTER[v] and v or 1
end
local SETTLE, TOO_FAR = 0.4, 1.5
local function warn(text)
    if not Q.On("fishWarn") then return end
    if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(text, 1, 0.82, 0.2) end
    if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING, "Master") end
end
local lineEnded
local function fishingNow()
    if not UnitChannelInfo then return true end
    local name = UnitChannelInfo("player")
    if name == nil then return false end
    if secret(name) then return true end
    return name == fishingSpell()
end
local function watchLine()
    if not line then return end
    local t = GetTime() - line.start
    -- the end of the cast can come without its event (a loading screen, a reload): check for it
    if t > 1 then
        if fishingNow() then line.gone = 0 else line.gone = (line.gone or 0) + 1 end
        if line.gone >= 2 or t > 35 then lineEnded() return end
    end
    local state = bobberState()
    local mode
    local ready = t >= math.max(SETTLE, reelAfter())
    if state ~= "other" then line.otherAt = nil end
    if state == "bobber" then
        line.seen = true
        mode = ready and "reel" or "wait"
    elseif state == "unknown" then
        mode = ready and "reel" or "wait"
    elseif state == "none" and line.seen then
        mode = ready and "reel" or "wait"
    elseif state == "other" and line.seen and GetTime() - (line.otherAt or GetTime()) < 1 then
        -- a moment's flicker to something else: wait, don't throw the line away
        line.otherAt = line.otherAt or GetTime()
        mode = "wait"
    elseif t < TOO_FAR then
        mode = "wait"
    else
        -- never interact with something that isn't the bobber: cast again instead
        mode = "recast"
        if not line.warned then
            line.warned = true
            warn(state == "other" and "Something else is targeted. Press again to cast."
                or "The bobber is out of reach. Press again to cast.")
        end
    end
    setKey(mode)
end
local function stopWatching()
    if line and line.ticker then line.ticker:Cancel() end
    line = nil
end
local remindTimer
local function remindLater()
    if remindTimer then remindTimer:Cancel() remindTimer = nil end
    if not (Q.On("fishKey") and Q.On("fishRemind")) then return end
    remindTimer = C_Timer.NewTimer(10, function()
        remindTimer = nil
        if line or not (Q.On("fishKey") and Q.On("fishRemind")) or not poleOn() or InCombatLockdown() then return end
        if PlaySound and SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_3 then pcall(PlaySound, SOUNDKIT.ALARM_CLOCK_WARNING_3, "Master") end
    end)
end

local dbl = {}
disarmDouble = function()
    dbl.till = nil
    if fishDouble and not InCombatLockdown() then ClearOverrideBindings(fishDouble) end
end
local function overWorld()
    if GetMouseFoci then
        local foci = GetMouseFoci()
        if type(foci) ~= "table" then return false end
        for _, f in ipairs(foci) do if f ~= WorldFrame then return false end end
        return true
    end
    local f = GetMouseFocus and GetMouseFocus()
    return f == nil or f == WorldFrame
end
local function doubleWanted()
    return Q.On("fishKey") and doubleClick() and (fishMode == "cast" or fishMode == "recast" or fishMode == "reel") and not InCombatLockdown()
end
local doubleWatch = CreateFrame("Frame")
doubleWatch:SetScript("OnEvent", function(_, event, button)
    if button ~= "RightButton" then
        if event == "GLOBAL_MOUSE_DOWN" then disarmDouble() end
        return
    end
    if event == "GLOBAL_MOUSE_UP" and dbl.look then
        dbl.look = nil
        if MouselookStop and IsMouselooking and IsMouselooking() then MouselookStop() end
    end
    if not doubleWanted() or IsModifierKeyDown() then disarmDouble() return end
    local x, y = GetCursorPosition()
    local now = GetTime()
    if event == "GLOBAL_MOUSE_DOWN" then
        if dbl.till and now > dbl.till then disarmDouble() end
        dbl.down, dbl.dx, dbl.dy = now, x, y
        if dbl.till then
            -- the second press held down: that's turning the camera, so let it turn
            local press = now
            C_Timer.After(0.2, function()
                if dbl.down == press and IsMouseButtonDown and IsMouseButtonDown("RightButton") and MouselookStart and not (IsMouselooking and IsMouselooking()) then
                    disarmDouble()
                    MouselookStart()
                    dbl.look = true
                end
            end)
        end
        return
    end
    if dbl.till then
        disarmDouble()
        dbl.down = nil
        return
    end
    local quick = dbl.down and now - dbl.down < 0.25 and ((x - (dbl.dx or x)) ^ 2 + (y - (dbl.dy or y)) ^ 2) < 144
    dbl.down = nil
    -- a click on a character or a corpse is the game's own
    if not (quick and overWorld()) or (UnitExists and UnitExists("mouseover")) then return end
    if not fishDouble then
        fishDouble = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
        fishDouble:SetAttribute("_onstate-combat", [[ if newstate == "on" then self:ClearBindings() end ]])
        RegisterStateDriver(fishDouble, "combat", "[combat] on; off")
    end
    if fishMode == "reel" then
        SetOverrideBinding(fishDouble, true, "BUTTON2", "INTERACTTARGET")
    else
        castButton()
        SetOverrideBindingClick(fishDouble, true, "BUTTON2", "FojjiCoreFishCast")
    end
    dbl.till = now + 0.4
    C_Timer.After(0.45, function() if dbl.till and GetTime() >= dbl.till then disarmDouble() end end)
end)
local function doubleApply()
    local on = Q.On("fishKey") and doubleClick()
    for _, e in ipairs({ "GLOBAL_MOUSE_DOWN", "GLOBAL_MOUSE_UP" }) do
        if on then pcall(doubleWatch.RegisterEvent, doubleWatch, e) else doubleWatch:UnregisterEvent(e) end
    end
    if not on then disarmDouble() end
end

-- the fishing log: what this session caught
local log
local function fishingSkill()
    if GetProfessions and GetProfessionInfo then
        local fish = select(4, GetProfessions())
        if fish then
            local _, _, rank, max = GetProfessionInfo(fish)
            return rank, max
        end
    end
    if GetNumSkillLines and GetSkillLineInfo then
        local want = fishingSpell()
        for i = 1, GetNumSkillLines() do
            local name, header, _, rank, _, _, max = GetSkillLineInfo(i)
            if not header and name == want then return rank, max end
        end
    end
end
fishingSkillOf = function() return tonumber((fishingSkill())) end
local function session()
    local s = FojjiCoreDB.fishLog
    local now = time()
    if type(s) ~= "table" or not s.last or now - s.last > 1800 then
        s = { casts = 0, catches = 0, items = {}, active = 0, last = now, skill = fishingSkill() }
        FojjiCoreDB.fishLog = s
    end
    return s
end
local function tick(s)
    local now = time()
    s.active = s.active + math.min(now - (s.last or now), 120)
    s.last = now
end

local logClosed
local function logWindow()
    if log then return log end
    local K = Addon.UIKit
    if not K then return nil end
    local f = CreateFrame("Frame", "FojjiCoreFishingLog", UIParent)
    f:SetSize(240, 200)
    f:SetFrameStrata("MEDIUM")
    Addon.FreeWindow(f)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        Q.SetValue("fishLogPos", { p, rp, x, y })
    end)
    K.Surface(f, "frame", 0.94, "border", 1)
    local pos = Q.Get("fishLogPos")
    if type(pos) == "table" then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("RIGHT", -260, 60) end
    f.title = K.T(f, 13, "accent")
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetText(fishingSpell() or "Fishing")
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetSize(22, 22)
    f.close:SetPoint("TOPRIGHT", -2, -2)
    -- closed: stays closed until the pole next comes out
    f.close:HookScript("OnClick", function() logClosed = true end)
    f.reset = K.Button(f, "Reset", 56, 18)
    f.reset:SetPoint("RIGHT", f.close, "LEFT", -2, 0)
    f.reset:SetScript("OnClick", function() FojjiCoreDB.fishLog = nil session() f:Paint() end)
    f.stats = K.T(f, 12, "text")
    f.stats:SetPoint("TOPLEFT", 12, -32)
    f.stats:SetPoint("RIGHT", -12, 0)
    f.stats:SetJustifyH("LEFT")
    f.rows = {}
    function f:Paint()
        local s = session()
        local hours = math.max(s.active, 60) / 3600
        local rank, max = fishingSkill()
        local lines = {
            Addon.Tr("Catches  |cffffffff%d|r   |cff8a8f98(%d an hour)|r"):format(s.catches, math.floor(s.catches / hours + 0.5)),
            Addon.Tr("Casts  |cffffffff%d|r"):format(s.casts) .. ((s.lost or 0) > 0 and Addon.Tr("   Got away  |cffffffff%d|r"):format(s.lost) or ""),
        }
        if rank then
            local gain = s.skill and rank - s.skill or 0
            lines[#lines + 1] = Addon.Tr("Skill  |cffffffff%d|r / %d%s"):format(rank, max or 0, gain > 0 and ("  |cff66dd77+" .. gain .. "|r") or "")
        end
        local AH, value = Addon.Auctions, 0
        local list = {}
        for id, n in pairs(s.items) do
            list[#list + 1] = { id = id, n = n }
            local p = AH and AH.Price and AH.Price(id)
            if p then value = value + p * n end
        end
        if AH and AH.Money and value > 0 then lines[#lines + 1] = Addon.Tr("Worth about") .. "  " .. AH.Money(value) end
        self.stats:SetText(table.concat(lines, "\n"))
        table.sort(list, function(a, b) return a.n > b.n end)
        local y = -32 - #lines * 15 - 8
        for i = 1, math.min(#list, 8) do
            local r = self.rows[i]
            if not r then
                r = CreateFrame("Frame", nil, self)
                r:SetHeight(18)
                r.icon = r:CreateTexture(nil, "ARTWORK")
                r.icon:SetSize(16, 16)
                r.icon:SetPoint("LEFT")
                r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                r.text = K.T(r, 12, "text")
                r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
                r.text:SetPoint("RIGHT")
                r.text:SetJustifyH("LEFT")
                r.text:SetWordWrap(false)
                self.rows[i] = r
            end
            local e = list[i]
            local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(e.id)) or ("item " .. e.id)
            r.icon:SetTexture((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)) or 134400)
            r.text:SetText(("|cffffffff%d|r  %s"):format(e.n, name))
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 12, y)
            r:SetPoint("RIGHT", -12, 0)
            r:Show()
            y = y - 19
        end
        for i = #list + 1, #self.rows do self.rows[i]:Hide() end
        self:SetHeight(-y + 8)
        -- as wide as its longest line needs, so a long catch or a longer language is never cut
        local need = 0
        for _, line in ipairs(lines) do need = math.max(need, K.TextWidth(line, 12)) end
        for i = 1, math.min(#list, 8) do need = math.max(need, 22 + K.OwnWidth(self.rows[i].text)) end
        self:SetWidth(math.max(240, need + 24))
    end
    log = f
    return f
end
local function paintLog()
    if not Q.On("fishLog") or logClosed then return end
    local f = logWindow()
    if f then f:Show() f:Paint() end
end

local function isFishing(spellID)
    if secret(spellID) or not spellID then return false end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID) or (GetSpellInfo and GetSpellInfo(spellID))
    return name ~= nil and name == fishingSpell()
end

local restoreTimer
local reelAt, reelCounted
-- after a reel the key waits for the loot before it casts again, so a second press can't throw it away
local hold, holdTimer
local function endHold()
    hold = nil
    if holdTimer then holdTimer:Cancel() holdTimer = nil end
    if not line and Q.On("fishKey") and not InCombatLockdown() then idleKey() end
end
lineEnded = function()
    local reeled = fishMode == "reel"
    stopWatching()
    reelAt, reelCounted = GetTime(), false
    if Q.On("fishKey") and not InCombatLockdown() then
        if reeled then
            hold = true
            setKey("wait")
            if holdTimer then holdTimer:Cancel() end
            holdTimer = C_Timer.NewTimer(0.6, function() holdTimer = nil if hold ~= "loot" then endHold() end end)
        else
            idleKey()
        end
        remindLater()
    end
    if restoreTimer then restoreTimer:Cancel() end
    restoreTimer = C_Timer.NewTimer(4, function() restoreTimer = nil cvarsOff() end)
end
local fishWatch = frame({ "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "LOOT_OPENED", "CHAT_MSG_LOOT", "PLAYER_LOGOUT", "SKILL_LINES_CHANGED",
    "UI_ERROR_MESSAGE", "UNIT_INVENTORY_CHANGED", "BAG_UPDATE_DELAYED", "LOOT_CLOSED", "PLAYER_LEAVING_WORLD" }, function(_, event, unit, arg2, spellID)
    if event == "UNIT_SPELLCAST_CHANNEL_START" then
        if unit ~= "player" or not isFishing(spellID) then return end
        if restoreTimer then restoreTimer:Cancel() restoreTimer = nil end
        if Q.On("fishLog") then
            local s = session()
            tick(s)
            s.casts = s.casts + 1
            paintLog()
        end
        if remindTimer then remindTimer:Cancel() remindTimer = nil end
        if Q.On("fishKey") and not InCombatLockdown() then
            cvarsOn()
            stopWatching()
            hold = nil
            line = { start = GetTime(), guid = type(arg2) == "string" and not secret(arg2) and arg2 or nil }
            line.ticker = C_Timer.NewTicker(0.1, watchLine)
            setKey("wait")
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if unit ~= "player" or not isFishing(spellID) then return end
        -- the end of an earlier cast, arriving after the new one started: not this line's
        if line and line.guid and type(arg2) == "string" and not secret(arg2) and arg2 ~= line.guid then return end
        lineEnded()
    elseif event == "LOOT_OPENED" then
        if hold then
            hold = "loot"
            if holdTimer then holdTimer:Cancel() holdTimer = nil end
        end
        if not Q.On("fishLog") then return end
        local recent = reelAt and GetTime() - reelAt < 4
        if recent and reelCounted then return end
        local fishy = (IsFishingLoot and IsFishingLoot()) or recent
        if not fishy then return end
        reelCounted = "loot"
        local s = session()
        tick(s)
        s.catches = s.catches + 1
        for i = 1, (GetNumLootItems and GetNumLootItems() or 0) do
            local link = GetLootSlotLink(i)
            local id = not secret(link) and link and tonumber(link:match("item:(%d+)"))
            if id then
                local _, _, qty = GetLootSlotInfo(i)
                s.items[id] = (s.items[id] or 0) + ((type(qty) == "number" and qty > 0) and qty or 1)
            end
        end
        C_Timer.After(0.5, paintLog)
    elseif event == "CHAT_MSG_LOOT" then
        -- with fast auto loot the loot window may never open: count the catch from the loot message
        if not (Q.On("fishLog") and reelAt and GetTime() - reelAt < 4) then return end
        local msg = unit
        if type(msg) ~= "string" or secret(msg) then return end
        local selfLoot = SELF_LOOT and msg:find(SELF_LOOT, 1, true) == 1
        local selfMulti = SELF_LOOT_MANY and msg:find(SELF_LOOT_MANY, 1, true) == 1
        if not (selfLoot or selfMulti) then return end
        if reelCounted == "loot" then return end
        local id = tonumber(msg:match("item:(%d+)"))
        if not id then return end
        local s = session()
        if not reelCounted then
            tick(s)
            s.catches = s.catches + 1
        end
        reelCounted = "chat"
        local qty = tonumber(msg:match("x(%d+)%.?%s*$")) or 1
        s.items[id] = (s.items[id] or 0) + qty
        C_Timer.After(0.5, paintLog)
    elseif event == "LOOT_CLOSED" then
        if hold then endHold() end
    elseif event == "PLAYER_LEAVING_WORLD" then
        if line then lineEnded() end
    elseif event == "UI_ERROR_MESSAGE" then
        local msg = arg2
        if type(msg) ~= "string" or secret(msg) then return end
        if msg ~= ERR_FISH_ESCAPED then return end
        if Q.On("fishLog") then
            local s = session()
            s.lost = (s.lost or 0) + 1
            C_Timer.After(0.2, paintLog)
        end
        if Q.On("fishEscSound") and PlaySound and SOUNDKIT and SOUNDKIT.IG_QUEST_FAILED then pcall(PlaySound, SOUNDKIT.IG_QUEST_FAILED, "Master") end
    elseif event == "UNIT_INVENTORY_CHANGED" or event == "BAG_UPDATE_DELAYED" then
        if event == "UNIT_INVENTORY_CHANGED" and unit ~= "player" then return end
        if Q.On("fishKey") and Q.On("fishLure") and fishMode == "cast" and not InCombatLockdown() then castButton() end
    elseif event == "SKILL_LINES_CHANGED" then
        if log and log:IsShown() then log:Paint() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        ClearOverrideBindings(fishOwner)
        fishMode = nil
        disarmDouble()
        if dbl.look then dbl.look = nil if MouselookStop and IsMouselooking and IsMouselooking() then MouselookStop() end end
    elseif event == "PLAYER_LOGOUT" then
        cvarsOff()
    elseif Q.On("fishKey") or Q.On("fishLog") then
        if event == "PLAYER_EQUIPMENT_CHANGED" and not poleOn() then
            logClosed = nil
            if log then log:Hide() end
        end
        if not Q.On("fishKey") then return end
        if not poleOn() then stopWatching() hold = nil end
        if line then
            watchLine()
        elseif event == "PLAYER_REGEN_ENABLED" and poleOn() and UnitChannelInfo and fishingNow() and UnitChannelInfo("player") then
            -- cast during the fight: pick the line up now it's over
            cvarsOn()
            line = { start = GetTime() - 2 }
            line.ticker = C_Timer.NewTicker(0.1, watchLine)
            watchLine()
        elseif not hold then
            idleKey()
        end
    end
end)
local function fishApply()
    local on = Q.On("fishKey") or Q.On("fishLog")
    fishWatch:Watch(on)
    -- the channel events only matter for you; in a raid they'd fire for everyone
    if on and fishWatch.RegisterUnitEvent then
        for _, e in ipairs({ "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
            fishWatch:UnregisterEvent(e)
            pcall(fishWatch.RegisterUnitEvent, fishWatch, e, "player")
        end
    end
    if Q.On("fishKey") then idleKey() else
        setKey(nil)
        stopWatching()
        hold = nil
        if holdTimer then holdTimer:Cancel() holdTimer = nil end
    end
    doubleApply()
    if not Q.On("fishKey") then cvarsOff() end
    if not Q.On("fishLog") and log then log:Hide() end
end
apply.fishKey = fishApply
apply.fishLog = fishApply
apply.fishBind = function() fishMode = nil doubleApply() if Q.On("fishKey") then idleKey() end end
apply.fishLure = function() if Q.On("fishKey") and fishMode == "cast" and not InCombatLockdown() then castButton() end end
function Q.FishingLog()
    local f = logWindow()
    if f then f:Show() f:Paint() end
end

---------------------------------------------------------------- startup

-- one time, put every Quality of Life option back to its default
local DEFAULTS_VERSION = 2
local function resetDefaults()
    local D = FojjiCoreDB
    if (tonumber(D.qolDefaults) or 0) >= DEFAULTS_VERSION then return end
    D.qolDefaults = DEFAULTS_VERSION
    D.qol = {}
    for _, k in ipairs({ "lootSparkles", "autoSell", "autoRepair", "autoRepairLevel", "autoRepairGuild", "autoRepairBags", "transmogTip",
        "capScreenshot", "chessFlight", "chessCombatHide", "chessSounds", "drSounds", "jewelSounds", "gamesShare", "chessPopups", "drPopups", "drSpectate", "wordRemind" }) do
        D[k] = nil
    end
    if type(D.tooltips) == "table" then
        for _, k in ipairs({ "itemID", "npcID", "spellID", "iconID", "profTrack", "ahPrice", "ahHistory" }) do D.tooltips[k] = nil end
    end
    -- the journal and BiS settings live in their own saved tables
    local dj = D.dungeonJournal
    if type(dj) == "table" then
        if type(dj.options) == "table" then
            dj.options.questItemCard = true
            dj.options.autoTrack = true
            dj.options.tooltips = true
        end
        if type(dj.bisOptions) == "table" then
            dj.bisOptions.tooltip, dj.bisOptions.gearScore = true, true
        end
    end
end

---------------------------------------------------------------- social blocks
-- Friends, Battle.net friends and guildmates are never blocked.

local function readable(v)
    if secret(v) then return false end
    return v ~= nil
end
local function bare(name) return type(name) == "string" and (name:match("^([^%-]+)") or name) or nil end
local function isFriendly(name)
    if not readable(name) then return true end
    name = bare(name)
    if not name then return true end
    if C_FriendList and C_FriendList.GetNumFriends then
        for i = 1, C_FriendList.GetNumFriends() or 0 do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info and readable(info.name) and bare(info.name) == name then return true end
        end
    end
    if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendNumGameAccounts then
        for i = 1, BNGetNumFriends() or 0 do
            for j = 1, C_BattleNet.GetFriendNumGameAccounts(i) or 0 do
                local acc = C_BattleNet.GetFriendGameAccountInfo(i, j)
                if acc and acc.clientProgram == "WoW" and readable(acc.characterName) and bare(acc.characterName) == name then return true end
            end
        end
    end
    if IsInGuild and IsInGuild() and GetNumGuildMembers then
        for i = 1, GetNumGuildMembers() or 0 do
            local gName = GetGuildRosterInfo(i)
            if readable(gName) and bare(gName) == name then return true end
        end
    end
    return false
end

local duels = frame({ "DUEL_REQUESTED" }, function(_, _, who)
    if isFriendly(who) then return end
    if CancelDuel then CancelDuel() end
    if StaticPopup_Hide then StaticPopup_Hide("DUEL_REQUESTED") end
end)
apply.blockDuels = function(on) duels:Watch(on) end

local invites = frame({ "PARTY_INVITE_REQUEST" }, function(_, _, who)
    if isFriendly(who) then return end
    if DeclineGroup then DeclineGroup() end
    if StaticPopup_Hide then StaticPopup_Hide("PARTY_INVITE") StaticPopup_Hide("PARTY_INVITE_XREALM") end
end)
apply.blockInvites = function(on) invites:Watch(on) end

local function declineFriendRequests()
    if not (BNGetNumFriendInvites and C_BattleNet and C_BattleNet.GetFriendInviteInfo and BNDeclineFriendInvite) then return end
    for i = BNGetNumFriendInvites() or 0, 1, -1 do
        local info = C_BattleNet.GetFriendInviteInfo(i)
        if info and info.inviteID then
            BNDeclineFriendInvite(info.inviteID)
            if readable(info.accountName) then Addon.Print(Addon.Tr("Declined a friend request from %s."):format(info.accountName)) end
        end
    end
end
local friendReqs = frame({ "BN_FRIEND_INVITE_ADDED" }, declineFriendRequests)
apply.blockFriendReqs = function(on) friendReqs:Watch(on) if on then pcall(declineFriendRequests) end end

local shared = frame({ "QUEST_DETAIL" }, function()
    local who = UnitName and UnitName("questnpc")
    if not readable(who) or not (UnitIsPlayer and UnitIsPlayer("questnpc")) then return end
    if not ((UnitInParty and UnitInParty(who)) or (UnitInRaid and UnitInRaid(who))) then return end
    if isFriendly(who) then return end
    if DeclineQuest then DeclineQuest() end
end)
apply.blockShared = function(on) shared:Watch(on) end

---------------------------------------------------------------- battlegrounds

local releaseHooked = false
apply.pvpRelease = function(on)
    if not on or releaseHooked or not hooksecurefunc then return end
    releaseHooked = true
    hooksecurefunc("StaticPopup_Show", function(which)
        if which ~= "DEATH" or not Q.On("pvpRelease") then return end
        local opts = C_DeathInfo and C_DeathInfo.GetSelfResurrectOptions and C_DeathInfo.GetSelfResurrectOptions()
        if opts and #opts > 0 then return end
        local inside, kind = IsInInstance()
        if not (inside and kind == "pvp") then return end
        C_Timer.After(0.5, function()
            local dialog = StaticPopup_Visible and StaticPopup_Visible("DEATH")
            if not dialog then return end
            if IsShiftKeyDown() then Addon.Print("Auto release cancelled.") return end
            StaticPopup_OnClick(_G[dialog], 1)
        end)
    end)
end

---------------------------------------------------------------- transforms

local TRANSFORMS = {
    noCostumes = {
        44212, 61781, 61734, 61716,
        172010, 218132, 191703, 24732, 191210, 172015, 24735, 24736, 191698, 191700, 172008,
        24712, 24713, 191701, 191211, 24710, 24711, 191686, 191688, 24708, 24709, 173958, 173959,
        191682, 191683, 24723, 191702, 172003, 172020, 191208, 24740,
    },
    noNoggen = { 16593, 1223630, 16595, 1223629 },
}
local cancelSet = {}
local function rebuildTransforms()
    wipe(cancelSet)
    for key, list in pairs(TRANSFORMS) do
        if Q.On(key) then for _, id in ipairs(list) do cancelSet[id] = true end end
    end
end
local function cancelTransforms()
    if InCombatLockdown and InCombatLockdown() then return end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return end
    if not (C_UnitAuras and C_UnitAuras.GetBuffDataByIndex) then return end
    for i = 40, 1, -1 do
        local aura = C_UnitAuras.GetBuffDataByIndex("player", i)
        local id = aura and aura.spellId
        if readable(id) and cancelSet[id] then CancelUnitBuff("player", i) end
    end
end
local transformWatch = CreateFrame("Frame")
local transformTimer
local function checkTransforms()
    transformTimer = nil
    if next(cancelSet) and not InCombatLockdown() then pcall(cancelTransforms) end
end
transformWatch:SetScript("OnEvent", function(_, event, _, info)
    -- only look when a buff was added (or the client sent a full refresh)
    if event == "PLAYER_REGEN_ENABLED" then
        -- a few seconds after the fight, so it doesn't land on the frame combat ends
        if transformTimer then transformTimer:Cancel() end
        transformTimer = C_Timer.NewTimer(2.4, checkTransforms)
        return
    end
    if InCombatLockdown() or secret(info) then return end
    if event == "UNIT_AURA" and type(info) == "table" then
        local full, added = info.isFullUpdate, info.addedAuras
        -- where the game hides aura details (dungeons, raids, fights) there's nothing to read anyway
        if secret(full) or secret(added) then return end
        if not full then
            -- a buff that isn't one of ours needs no walk through all forty
            if type(added) ~= "table" then return end
            local ours = false
            for i = 1, #added do
                local id = added[i] and added[i].spellId
                if readable(id) and cancelSet[id] then ours = true break end
            end
            if not ours then return end
        end
    end
    pcall(cancelTransforms)
end)
local function setTransforms()
    rebuildTransforms()
    if next(cancelSet) then
        transformWatch:RegisterUnitEvent("UNIT_AURA", "player")
        transformWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
        pcall(cancelTransforms)
    else
        transformWatch:UnregisterAllEvents()
    end
end
apply.noCostumes = setTransforms
apply.noNoggen = setTransforms

---------------------------------------------------------------- quest text size

local questFontWas
apply.questFont = function(on)
    if not (QuestFont and QuestTitleFont and QuestFontNormalSmall) then return end
    if not questFontWas then
        questFontWas = {}
        for _, f in ipairs({ QuestFont, QuestTitleFont, QuestFontNormalSmall }) do questFontWas[f] = { f:GetFont() } end
    end
    if on then
        local size = tonumber(Q.Get("questFontSize")) or 14
        local a, _, c = QuestFont:GetFont()
        QuestTitleFont:SetFont(a, size + 3, c)
        QuestFont:SetFont(a, size + 1, c)
        local d, _, f = QuestFontNormalSmall:GetFont()
        QuestFontNormalSmall:SetFont(d, size, f)
    else
        for f, v in pairs(questFontWas) do if v[1] then f:SetFont(v[1], v[2], v[3]) end end
    end
end

---------------------------------------------------------------- minimap

local function dbIcon() return LibStub and LibStub("LibDBIcon-1.0", true) end
local iconHooked = false
apply.miniButtons = function(on)
    local LDI = dbIcon()
    if not (LDI and LDI.GetButtonList and LDI.ShowOnEnter) then return end
    for _, name in ipairs(LDI:GetButtonList() or {}) do pcall(LDI.ShowOnEnter, LDI, name, on) end
    if on and not iconHooked and LDI.RegisterCallback then
        iconHooked = true
        LDI.RegisterCallback(Q, "LibDBIcon_IconCreated", function(_, _, name)
            if Q.On("miniButtons") then pcall(LDI.ShowOnEnter, LDI, name, true) end
        end)
    end
end

local menuHooked = false
apply.miniAddonMenu = function(on)
    local f = _G.AddonCompartmentFrame
    if not f then return end
    if on then
        if not menuHooked then
            menuHooked = true
            f:HookScript("OnShow", function(self) if Q.On("miniAddonMenu") then self:Hide() end end)
        end
        f:Hide()
    else
        f:Show()
    end
end

---------------------------------------------------------------- tidy-ups that need a reload
-- these change Blizzard's frames once at login, so switching them off takes a reload

local function each(prefixes, suffix, fn)
    for _, pre in ipairs(prefixes) do
        for i = 1, 12 do
            local r = _G[pre .. i .. suffix]
            if r then fn(r) end
        end
    end
end
local BARS = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
    "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }

apply.hideKeybinds = function(on) if on then each(BARS, "HotKey", function(r) r:SetAlpha(0) end) end end
apply.hideMacroText = function(on) if on then each(BARS, "Name", function(r) r:SetAlpha(0) end) end end

local zoneHidden = false
apply.hideZoneText = function(on)
    if not on or zoneHidden then return end
    zoneHidden = true
    -- hooked, not replaced: Blizzard's own OnShow keeps running
    if ZoneTextFrame then ZoneTextFrame:HookScript("OnShow", function(self) if Q.On("hideZoneText") then self:Hide() end end) end
    if SubZoneTextFrame then SubZoneTextFrame:HookScript("OnShow", function(self) if Q.On("hideZoneText") then self:Hide() end end) end
end

apply.noPortraitNumbers = function(on)
    if not on then return end
    local c = PlayerFrame and PlayerFrame.PlayerFrameContent
    local hit = c and c.PlayerFrameContentMain and c.PlayerFrameContentMain.HitIndicator
    if hit then hit:Hide() hooksecurefunc(hit, "Show", hit.Hide) end
    if PetHitIndicator then hooksecurefunc(PetHitIndicator, "Show", PetHitIndicator.Hide) end
end

local stanceGone = false
apply.hideStanceBar = function(on)
    if not on or stanceGone or not StanceBar then return end
    if InCombatLockdown and InCombatLockdown() then return end
    stanceGone = true
    local hider = CreateFrame("Frame", nil, UIParent)
    hider:Hide()
    StanceBar:UnregisterAllEvents()
    StanceBar:SetParent(hider)
end

apply.noRestedZzz = function(on)
    if not on then return end
    local c = PlayerFrame and PlayerFrame.PlayerFrameContent
    local loop = c and c.PlayerFrameContentContextual and c.PlayerFrameContentContextual.PlayerRestLoop
    if loop and loop.RestTexture then loop.RestTexture:SetTexture("") end
end

local logTabDone = false
apply.noCombatLog = function(on)
    if not on or logTabDone or not (ChatFrame2 and ChatFrame2Tab) then return end
    if not ChatFrame2.isDocked then
        C_Timer.After(1, function() Addon.Print("The combat log can only be hidden while it's docked.") end)
        return
    end
    logTabDone = true
    local function tidy()
        ChatFrame2Tab:EnableMouse(false)
        ChatFrame2Tab:SetText(" ")
        ChatFrame2Tab:SetScale(0.01)
        ChatFrame2Tab:SetWidth(0.01)
        ChatFrame2Tab:SetHeight(0.01)
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("UPDATE_CHAT_WINDOWS")
    f:SetScript("OnEvent", tidy)
    if FCF_SetTabPosition then
        hooksecurefunc("FCF_SetTabPosition", function() ChatFrame2Tab:SetPoint("BOTTOMLEFT", ChatFrame1Tab, "BOTTOMRIGHT", 0, 0) end)
    end
    tidy()
end

local function editTop(name)
    local eb = _G[name .. "EditBox"]
    local cf = _G[name]
    if not (eb and cf) then return end
    eb:ClearAllPoints()
    eb:SetPoint("TOP", cf, "TOP", 0, 0)
    eb:SetPoint("LEFT", cf, "LEFT", 0, 0)
    eb:SetPoint("RIGHT", cf, "RIGHT", 0, 0)
end
local editTopDone = false
apply.chatEditTop = function(on)
    if not on or editTopDone then return end
    editTopDone = true
    for i = 1, 50 do if _G["ChatFrame" .. i] then editTop("ChatFrame" .. i) end end
    if FCF_OpenTemporaryWindow and FCF_GetCurrentChatFrame then
        hooksecurefunc("FCF_OpenTemporaryWindow", function()
            local cf = FCF_GetCurrentChatFrame()
            local name = cf and cf:GetName()
            if name then editTop(name) end
        end)
    end
end

apply.chatNoSticky = function(on)
    if not on or not ChatTypeInfo then return end
    -- these may only be cleared, never set to anything else, or the chat box gets tainted
    for _, k in ipairs({ "WHISPER", "BN_WHISPER", "CHANNEL" }) do
        if ChatTypeInfo[k] then ChatTypeInfo[k].sticky = nil end
    end
end

local fontsDone = false
apply.chatFontSizes = function(on)
    if not on or fontsDone or not (Menu and Menu.ModifyMenu and MenuUtil and MenuUtil.CreateRadio) then return end
    fontsDone = true
    local extra = { 22, 26, 28, 30, 32, 34, 36, 38, 40 }
    Menu.ModifyMenu("MENU_FCF_TAB", function(owner, root)
        local chatFrame = FCF_GetChatFrameByID and FCF_GetChatFrameByID(owner:GetID())
        if not chatFrame or not CHAT_FONT_HEIGHTS then return end
        local fontMenu
        for _, el in root:EnumerateElementDescriptions() do
            for _, child in el:EnumerateElementDescriptions() do
                if child.IsRadio and child:IsRadio() and child:GetData() == CHAT_FONT_HEIGHTS[1] then fontMenu = el break end
            end
            if fontMenu then break end
        end
        if not fontMenu then return end
        local function isOn(size)
            local _, h = chatFrame:GetFont()
            if secret(h) or not h then return false end
            return math.floor(h + 0.5) == size
        end
        local function pick(size) FCF_SetChatWindowFontSize(nil, chatFrame, size) end
        for _, size in ipairs(extra) do
            local at, have = 1, false
            for i, child in fontMenu:EnumerateElementDescriptions() do
                local d = child:GetData()
                if d == size then have = true break end
                if type(d) == "number" and d < size then at = i + 1 end
            end
            if not have then fontMenu:Insert(MenuUtil.CreateRadio(format(FONT_SIZE_TEMPLATE, size), isOn, pick, size), at) end
        end
    end)
end

---------------------------------------------------------------- chat history across a reload

local function chatLines(cf)
    local out = {}
    local n = cf.GetNumMessages and cf:GetNumMessages() or 0
    for i = math.max(1, n - 255), n do
        local msg, r, g, b = cf:GetMessageInfo(i)
        if readable(msg) and type(msg) == "string" then
            if readable(r) and readable(g) and readable(b) and RGBToColorCode then msg = RGBToColorCode(r, g, b) .. msg end
            out[#out + 1] = msg
        end
    end
    return out
end
local history = CreateFrame("Frame")
history:RegisterEvent("PLAYER_LOGOUT")
history:SetScript("OnEvent", function()
    if not Q.On("chatRestore") then db().chatHistory = nil return end
    local saved = { t = GetServerTime and GetServerTime() or time(), who = (Addon.Recipes and Addon.Recipes.CharKey and Addon.Recipes.CharKey()) or UnitName("player"), frames = {} }
    for i = 1, 50 do
        local cf = _G["ChatFrame" .. i]
        if i ~= 2 and cf and FCF_IsChatWindowIndexActive and FCF_IsChatWindowIndexActive(i) then
            local ok, lines = pcall(chatLines, cf)
            if ok then saved.frames[i] = lines end
        end
    end
    db().chatHistory = saved
end)
apply.chatRestore = function(on)
    local saved = db().chatHistory
    db().chatHistory = nil
    if not on or type(saved) ~= "table" or type(saved.frames) ~= "table" then return end
    local now = GetServerTime and GetServerTime() or time()
    local me = (Addon.Recipes and Addon.Recipes.CharKey and Addon.Recipes.CharKey()) or UnitName("player")
    -- only straight after a reload on the same character
    if saved.who ~= me or not saved.t or now - saved.t > 60 then return end
    for i, lines in pairs(saved.frames) do
        local cf = _G["ChatFrame" .. i]
        if cf and type(lines) == "table" and #lines > 0 then
            local fresh = chatLines(cf)
            cf:Clear()
            for _, l in ipairs(lines) do cf:AddMessage(l) end
            cf:AddMessage("|cffffd800" .. Addon.Tr(#lines == 1 and "Restored %d message from before the reload." or "Restored %d messages from before the reload."):format(#lines) .. "|r")
            for _, l in ipairs(fresh) do cf:AddMessage(l) end
        end
    end
end

---------------------------------------------------------------- Wowhead link on the quest map

local linkBox
apply.wowheadLinks = function(on)
    if not on or linkBox or not (WorldMapFrame and WorldMapFrame.BorderFrame and QuestMapFrame) then return end
    local site = "wowhead.com/forever"
    local eb = CreateFrame("EditBox", nil, WorldMapFrame.BorderFrame)
    linkBox = eb
    eb:SetFrameLevel(501)
    eb:SetPoint("TOPLEFT", 100, -4)
    eb:SetHeight(16)
    eb:SetFontObject("GameFontNormal")
    eb:SetBlinkSpeed(0)
    eb:SetAutoFocus(false)
    eb:EnableKeyboard(false)
    eb:SetHitRectInsets(0, 90, 0, 0)
    eb:SetScript("OnKeyDown", function() end)
    eb:SetScript("OnMouseUp", function(self) if self:IsMouseOver() then self:HighlightText() else self:HighlightText(0, 0) end end)
    local measure = eb:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    measure:Hide()
    local function fill()
        local id
        if QuestMapFrame.DetailsFrame and QuestMapFrame.DetailsFrame:IsShown() and QuestMapFrame_GetDetailQuestID then
            id = QuestMapFrame_GetDetailQuestID()
        elseif C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID then
            id = C_SuperTrack.GetSuperTrackedQuestID()
        end
        -- the link takes the map title's place; with no quest picked the title comes back
        if not id or id == 0 then
            eb:Hide()
            if WorldMapFrameTitleText then WorldMapFrameTitleText:Show() end
            return
        end
        if WorldMapFrameTitleText then WorldMapFrameTitleText:Hide() end
        eb:Show()
        eb:SetText("https://" .. site .. "/quest=" .. id)
        measure:SetText(eb:GetText())
        eb:SetWidth(measure:GetStringWidth() + 90)
        local link = GetQuestLink and GetQuestLink(id)
        eb.tip = link and ((link:match("%[(.-)%]") or "") .. "|n" .. Addon.Tr("Press Ctrl+C to copy.")) or nil
    end
    eb:RegisterEvent("SUPER_TRACKING_CHANGED")
    eb:SetScript("OnEvent", fill)
    if QuestMapFrame_ShowQuestDetails then hooksecurefunc("QuestMapFrame_ShowQuestDetails", fill) end
    if QuestMapFrame_CloseQuestDetails then hooksecurefunc("QuestMapFrame_CloseQuestDetails", fill) end
    eb:HookScript("OnEnter", function(self)
        self:HighlightText()
        self:SetFocus()
        if self.tip then GameTooltip:SetOwner(self, "ANCHOR_BOTTOM", 0, -10) GameTooltip:SetText(Addon.TrText(self.tip), nil, nil, nil, nil, true) GameTooltip:Show() end
    end)
    eb:HookScript("OnLeave", function(self) self:HighlightText(0, 0) self:ClearFocus() GameTooltip:Hide() fill() end)
    fill()
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self, event, name)
    -- before the other parts of FojjiCore read their settings
    if event == "ADDON_LOADED" then
        if name == "FojjiCore" then
            self:UnregisterEvent("ADDON_LOADED")
            if type(FojjiCoreDB) == "table" then pcall(resetDefaults) end
        end
        return
    end
    remute()
    if Q.Get("fishRestore") then pcall(cvarsOff) end
    booting = true
    for key, fn in pairs(apply) do
        if key ~= "muteList" and not key:find("^mute_") and Q.On(key) then pcall(fn, true) end
    end
    booting = false
    -- Blizzard's trainer window loads on demand
    if Q.On("trainAll") then buildTrainAll() end
end)
