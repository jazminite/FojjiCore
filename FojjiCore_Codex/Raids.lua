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
        -- The Journal owns the order of raid loot, including non-boss sources.
        local sections, known = {}, false
        for _, row in ipairs(d.lootRows or d.bosses) do
            local items, odds = {}, {}
            for j, id in ipairs(row.loot) do
                items[j] = id
                odds[id] = row.odds and row.odds[j] or nil
            end
            local trash = row == d.trashBoss
            if not row.trash and #items > 0 then known = true end
            sections[#sections + 1] = {
                title = trash and "Trash" or row.n, items = items, odds = odds,
                face = row.face, icon = row.icon, trash = trash, given = row.given,
            }
        end
        Addon.Codex.ForeverRaids[#Addon.Codex.ForeverRaids + 1] = { key = meta[1], name = d.name, zone = meta[2], raid = true, encounter = d, template = not known, icon = d.icon, sections = sections }
    end
end
