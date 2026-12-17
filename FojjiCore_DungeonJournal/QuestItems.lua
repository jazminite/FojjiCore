local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ
local Kit = FDJ.Kit
local C = FDJ.Colors

-- Credit: idea from a WeakAura shared by the community (quest item looted, click to start it).
local QI = {}
FDJ.QuestItems = QI

local ICON = 38
local card, wanted, pendingQuest, pendingUntil = nil, nil, nil, 0
local function skipped()
    if not FDJ.char then return {} end
    FDJ.char.questItemSkip = FDJ.char.questItemSkip or {}
    return FDJ.char.questItemSkip
end

function QI.ResetIgnored()
    if FDJ.char then FDJ.char.questItemSkip = nil end
    if QI.Update then QI.Update() end
    FDJ.Print("Ignored quest items will show again.")
end

local function on() return FDJ:Option("questItemCard") and not FDJ.off end

local function questDone(qid)
    return C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(qid)
end

local function scan()
    local out = {}
    if not (C_Container and C_Container.GetContainerItemQuestInfo and C_Container.GetContainerNumSlots) then return out end
    local seen, skip = {}, skipped()
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local q = C_Container.GetContainerItemQuestInfo(bag, slot)
            local qid = q and q.questID
            if type(qid) == "number" and qid > 0 and not q.isActive and not questDone(qid) then
                local info = C_Container.GetContainerItemInfo(bag, slot)
                local id = info and info.itemID
                if id and not seen[id] and not skip[id] then
                    seen[id] = true
                    out[#out + 1] = { id = id, quest = qid, icon = info.iconFileID, link = info.hyperlink, bag = bag, slot = slot }
                end
            end
        end
    end
    return out
end

-- the card holds a secure button, so it only moves out of combat
local placeLater
local function place(f)
    if InCombatLockdown and InCombatLockdown() then
        if not placeLater then
            placeLater = CreateFrame("Frame")
            placeLater:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                if self.card then place(self.card) end
            end)
        end
        placeLater.card = f
        placeLater:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    f:ClearAllPoints()
    local spot = FDJ.db and FDJ.db.window.questItemCard
    if spot then
        f:SetPoint(spot[1], UIParent, spot[2], spot[3], spot[4])
    else
        f:SetPoint("CENTER", UIParent, "CENTER", -200, -110)
    end
end

local function build()
    local f = CreateFrame("Frame", "FojjiCoreQuestItemCard", UIParent)
    f:SetSize(176, 92)
    f:SetFrameStrata("MEDIUM")
    Addon.FreeWindow(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    FDJ.SyncTheme()
    Kit.Fill(f, C.frame, 0.94)
    Kit.Edge(f, C.border)
    local shine = Kit.Gradient(f, "VERTICAL", C.accent, 0, 0.14, "BORDER")
    shine:SetPoint("TOPLEFT", 1, -1)
    shine:SetPoint("BOTTOMRIGHT", -1, 1)
    local stripe = f:CreateTexture(nil, "ARTWORK")
    stripe:SetPoint("TOPLEFT", 1, -1)
    stripe:SetPoint("TOPRIGHT", -1, -1)
    stripe:SetHeight(2)
    Kit.Paint(stripe, C.accent)
    f.title = Kit.Text(f, "small", C.white, "CENTER")
    f.title:SetPoint("TOP", 0, -8)
    f.title:SetPoint("LEFT", 22, 0)
    f.title:SetPoint("RIGHT", -22, 0)
    f.title:SetWordWrap(false)
    f.sub = Kit.Text(f, "tiny", C.muted, "CENTER")
    f.sub:SetPoint("BOTTOMLEFT", 6, 7)
    f.sub:SetPoint("BOTTOMRIGHT", -6, 7)
    f.sub:SetText("Click the icon to start the quest")

    local b = CreateFrame("Button", "FojjiCoreQuestItemButton", f, "SecureActionButtonTemplate")
    b:SetSize(ICON, ICON)
    b:SetPoint("TOP", 0, -26)
    -- the game uses the item on the down or up press, as its own buttons do
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type1", "item")
    f.use = b
    b.glow = b:CreateTexture(nil, "BACKGROUND")
    b.glow:SetPoint("CENTER")
    b.glow:SetSize(ICON * 1.9, ICON * 1.9)
    b.glow:SetTexture(FDJ.Glyph("fc:badge-glow"))
    b.glow:SetBlendMode("ADD")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    if b.CreateMaskTexture then
        local mask = b:CreateMaskTexture()
        mask:SetAllPoints(b.icon)
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        b.icon:AddMaskTexture(mask)
    else
        Addon.UIKit.Crop(b.icon)
    end
    b.ring = b:CreateTexture(nil, "OVERLAY")
    b.ring:SetAllPoints()
    b.ring:SetTexture(FDJ.Glyph("fc:badge-ring"))
    b.mark = b:CreateTexture(nil, "OVERLAY", nil, 2)
    b.mark:SetSize(18, 18)
    b.mark:SetPoint("BOTTOMRIGHT", 6, -4)
    b.mark:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
    f.badge = b

    local close = CreateFrame("Button", nil, f)
    close:SetSize(16, 16)
    close:SetPoint("TOPRIGHT", -4, -5)
    close:SetFrameLevel(f:GetFrameLevel() + 10)
    close:SetNormalTexture("Interface\\Buttons\\UI-StopButton")
    close:SetHighlightTexture("Interface\\Buttons\\UI-StopButton", "ADD")
    close:GetNormalTexture():SetVertexColor(1, 0.25, 0.25)
    local function ignore()
        if f.item then
            skipped()[f.item.id] = true
            FDJ.Print("Quest item hidden. |cffffffff/fc questitems|r brings hidden ones back.")
        end
        QI.Update()
    end
    close:SetScript("OnClick", ignore)

    b:HookScript("OnClick", function(_, button, down)
        local keyDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
        if (down and true or false) ~= keyDown then return end
        if button == "RightButton" then ignore() return end
        if f.item then pendingQuest, pendingUntil = f.item.quest, GetTime() + 6 end
    end)
    f:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then ignore() end end)
    local function stop(self)
        if not self.moving then return end
        self.moving = nil
        self:SetScript("OnUpdate", nil)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint(1)
        if FDJ.db then FDJ.db.window.questItemCard = { point, rel, x, y } end
    end
    f:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        self.moving = true
        self:StartMoving()
        self:SetScript("OnUpdate", function(me) if not IsMouseButtonDown("LeftButton") then stop(me) end end)
    end)
    f:SetScript("OnDragStop", stop)
    f:HookScript("OnHide", stop)
    local function tip(self)
        local card = self == f and f or f
        if not card.item then return end
        GameTooltip:SetOwner(card, "ANCHOR_TOP")
        if card.item.bag then GameTooltip:SetBagItem(card.item.bag, card.item.slot) end
        GameTooltip:AddLine("Click the coin to start the quest. Drag the card to move it. Right-click to ignore this item.", C.muted[1], C.muted[2], C.muted[3], true)
        GameTooltip:Show()
    end
    f:SetScript("OnEnter", tip)
    f:SetScript("OnLeave", Kit.HideTip)
    b:SetScript("OnEnter", tip)
    b:SetScript("OnLeave", Kit.HideTip)
    f.pop = b:CreateAnimationGroup()
    local fade = f.pop:CreateAnimation("Alpha")
    fade:SetFromAlpha(0)
    fade:SetToAlpha(1)
    fade:SetDuration(0.25)
    f:Hide()
    place(f)
    return f
end

function QI.Update()
    if InCombatLockdown() then wanted = true return end
    wanted = nil
    local list = on() and scan() or {}
    local item = list[1]
    if not item then
        if card then card.item = nil card:Hide() end
        return
    end
    card = card or build()
    FDJ.SyncTheme()
    local fresh = not card:IsShown() or not card.item or card.item.id ~= item.id
    card.item = item
    card.use:SetAttribute("item", "item:" .. item.id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(item.id)
    card.title:SetText(#list > 1 and ("Quest items (%d)"):format(#list) or (name or "Quest item looted"))
    -- the card grows to the longer of its two lines, so a long item name is never cut short
    local need = math.max(176, math.ceil(card.title:GetStringWidth() or 0) + 52, math.ceil(card.sub:GetStringWidth() or 0) + 20)
    if math.abs(card:GetWidth() - need) > 0.5 then card:SetWidth(need) end
    card.badge.icon:SetTexture(item.icon or 134400)
    if fresh then
        card:Show()
        card.badge:SetAlpha(0)
        card.pop:Play()
        card.pop:SetScript("OnFinished", function() card.badge:SetAlpha(1) end)
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_OPEN then PlaySound(SOUNDKIT.IG_QUEST_LIST_OPEN) end
    end
end

local ev = CreateFrame("Frame")
local function watch()
    if on() then
        ev:RegisterEvent("BAG_UPDATE_DELAYED")
        ev:RegisterEvent("QUEST_ACCEPTED")
        ev:RegisterEvent("QUEST_TURNED_IN")
        ev:RegisterEvent("QUEST_DETAIL")
        ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        ev:UnregisterAllEvents()
        ev:RegisterEvent("PLAYER_LOGIN")
    end
end
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        watch()
        C_Timer.After(3, QI.Update)
    elseif event == "QUEST_DETAIL" then
        if pendingQuest and GetTime() < pendingUntil and GetQuestID and GetQuestID() == pendingQuest and AcceptQuest then
            pendingQuest = nil
            AcceptQuest()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- a moment after the fight, so the bag check doesn't land on the same frame as combat ending
        if wanted then C_Timer.After(1.5, function() if wanted and not InCombatLockdown() then QI.Update() end end) end
    else
        -- bag events come in bursts when looting: check once they settle
        FDJ.Debounce("questitems", 0.4, QI.Update)
    end
end)

FDJ:On("FDJ_OPTION", function(key)
    if key == "questItemCard" then watch() QI.Update() end
end)

if Addon.Movers then
    Addon.Movers.Register({
        id = "questItemCard", label = "Quest item popup", w = 176, h = 92, order = 30,
        icon = "Interface\\Icons\\INV_Scroll_03",
        default = { "CENTER", "CENTER", -200, -110 },
        hidden = function() return not on() end,
        off = function() FDJ:SetOption("questItemCard", false) end, where = "Tweaks > Questing",
        get = function() return FDJ.db and FDJ.db.window.questItemCard end,
        set = function(v) if FDJ.db then FDJ.db.window.questItemCard = v end end,
        apply = function() if card then place(card) end end,
    })
end
