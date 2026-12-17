local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.Codex) then return end

local FOREVER = {
    raid_onyxia = { "r_fony" },
    raid_barrow = { "r_barrow", "10 players" },
    raid_hyjal = { "r_hyjal", "Hyjal" },
}
Addon.Codex.ForeverRaids = {}
for _, d in ipairs(Addon.DJ and Addon.DJ.Raids or {}) do
    local meta = FOREVER[d.key]
    if meta then
        local sections, known = {}, false
        for i, boss in ipairs(d.bosses) do
            local items, odds = {}, {}
            for j, id in ipairs(boss.loot) do
                items[j] = id
                odds[id] = boss.odds and boss.odds[j] or nil
            end
            if #items > 0 then known = true end
            sections[i] = { title = boss.n, items = items, odds = odds, face = boss.face }
        end
        if d.unknownBoss then
            sections[#sections + 1] = { title = d.unknownBoss.n, items = d.uncertain, odds = {} }
        end
        if d.pendingLoot then
            sections[#sections + 1] = { title = d.pendingLoot.n, items = d.unverified, odds = {} }
        end
        if d.trash and #d.trash > 0 then
            local items = {}
            for j, id in ipairs(d.trash) do items[j] = id end
            table.insert(sections, 1, { title = "Trash", items = items, odds = {}, trash = true })
        end
        for _, r in ipairs(d.rewards or {}) do
            local items = {}
            for j, id in ipairs(r.items) do items[j] = id end
            sections[#sections + 1] = { title = r.title, items = items, odds = {} }
        end
        Addon.Codex.ForeverRaids[#Addon.Codex.ForeverRaids + 1] = { key = meta[1], name = d.name, zone = meta[2], raid = true, template = not known, icon = d.icon, sections = sections }
    end
end
