local Games = FojjiCoreNS and FojjiCoreNS.Games
if not (Games and Games.Base and Games.Scores) then return end
local Kit = Games.Base.Kit
local gold, ice, milk, quiet = {1,.81,.48}, {.49,.9,.99}, {.96,.97,1}, {.65,.74,.85}
local floor, max = math.floor, math.max
local function point(obj, parent, x, y)
    obj:ClearAllPoints()
    obj:SetPoint("CENTER", parent, "TOPLEFT", x, -y)
end
local function frame(parent, x, y, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f:SetPoint("TOPLEFT", x, -y)
    return f
end
local function text(p, size, ink, x, y, span, name)
    local t = Kit.Text(p, size, ink, "CENTER")
    t:SetWidth(span)
    point(t,p,x,y)
    if name then t:SetText(name) end
    return t
end
local function rule(p,x,y,w,h)
    local t=p:CreateTexture(nil,"ARTWORK")
    t:SetColorTexture(.51,.69,.78,.24)
    t:SetSize(w,h)
    t:SetPoint("TOPLEFT",x,-y)
end

function Games.DailyRanks(kind,key,window,current,result,number,sub)
    number = number or Games.Number
    -- Rank completed dailies by perfect stages, then fewest hints and moves.
    -- One exact integer fits the existing daily score channel. Each of the
    -- three levels caps moves at a million and allows one more hint than moves.
    local RADIX = 3000004
    local board = Games.Scores.Make(kind, key, {
        daily = true, sub = sub, max = 4 * RADIX * RADIX - 1, better = function(a,b) return a < b end,
    })
    local function submitDaily(s)
        if s.practice or s.day ~= Games.Today() or s.completed ~= 3 then return end
        board:Submit(((3 - s.perfect) * RADIX + s.totals.hints) * RADIX + s.totals.moves)
    end

    local function makeRankRow(parent,i)
        local r=frame(parent,0,(i-1)*30,466,29)
        r.bg=r:CreateTexture(nil,"BACKGROUND")
        r.bg:SetAllPoints()
        r.rank=text(r,12,quiet,19,14,38)
        r.name=text(r,13,milk,133,14,184)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(true)
        r.perfect=text(r,13,gold,264,14,64)
        r.hints=text(r,13,quiet,340,14,80)
        r.moves=text(r,13,milk,425,14,78)
        return r
    end
    local function refreshRanks()
        local ui = window()
        local p=ui and ui.guild
        if not (p and p:IsVisible()) then return end
        p.title:SetText("Guild leaderboard   ·   #" .. number(Games.Today()))
        local n, rank, last, y = 0, 0, nil, 0
        local guild = IsInGuild and IsInGuild()
        local entries=guild and board:Rows() or {}
        for _,e in ipairs(entries) do
            local val=e.value
            if val >= 0 and val <= board.opts.max then
                n=n+1
                if val~=last then rank,last=n,val end
                local row=p.rows[n] or makeRankRow(p.list.content,n)
                p.rows[n]=row
                local moves,hints=val%RADIX, floor(val/RADIX)%RADIX
                local perfect=3-floor(val/(RADIX*RADIX))
                row.rank:SetText(rank)
                row.rank:SetTone(rank==1 and gold or quiet)
                row.name:SetText(Games.Name(e.name) or e.name)
                row.name:SetTone(e.me and ice or milk)
                row.perfect:SetText(perfect.."/3")
                row.hints:SetText(hints)
                row.moves:SetText(moves)
                row.bg:SetColorTexture(.36,.69,.84,e.me and .21 or n%2==1 and .07 or .025)
                local h=max(29,math.ceil(row.name:GetStringHeight() or 13)+6)
                row:SetHeight(h)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT",0,-y)
                row.name:ClearAllPoints()
                row.name:SetPoint("LEFT",41,0)
                row:Show()
                y=y+h+1
            end
        end
        for i=n+1,#p.rows do p.rows[i]:Hide() end
        p.list:SetContentHeight(y)
        p.empty:SetText(not guild and "Join a guild to see its leaderboard." or n==0 and "No one has finished today's puzzles yet." or "")
        p.note:SetText(Games.ShareOn() and "Most perfect stages, then fewest hints and moves." or "Your guild score sharing is off.")
    end
    function board:Refresh()
        local ui = window()
        local p=ui and ui.guild
        if not (p and p:IsVisible()) or p.queued then return end
        p.queued=true
        C_Timer.After(.25,function() p.queued=nil refreshRanks() end)
    end
    local function toggleRanks(on)
        local ui = window()
        if on and not ui.guild then
            local p=frame(ui,1,39,510,510)
            ui.guild=p
            p.rows={}
            Kit.Fill(p,{.043,.068,.126},1)
            p.title=text(p,20,milk,255,32,476)
            rule(p,18,58,474,1)
            for _,col in ipairs({{37,36,"#"},{151,184,"Player"},{282,70,"Perfect"},{358,70,"Hints"},{443,70,"Moves"}}) do
                local t=text(p,12,gold,col[1],77,col[2],col[3])
                if col[3]=="Player" then t:SetJustifyH("LEFT") end
            end
            p.list=Kit.Scroller(p)
            p.list:SetPoint("TOPLEFT",18,-96)
            p.list:SetPoint("BOTTOMRIGHT",-16,48)
            p.empty=text(p,14,quiet,255,256,462)
            rule(p,18,465,474,1)
            p.note=text(p,12,quiet,255,485,474)
        end
        ui.field:SetShown(not on)
        if ui.guild then ui.guild:SetShown(on) end
        ui.side.ranks:SetLabel(on and "Back to puzzle" or "Guild leaderboard")
        if on then refreshRanks() ui.guild.list:To(0) end
    end
    -- Each daily has one public post. Keep it separate from automatic score sync.
    local share = {}
    local function daily()
        local session = current()
        local record = FojjiCoreDB and FojjiCoreDB[key] and FojjiCoreDB[key].daily
        if session and not session.practice and session.completed == 3 and session.day == Games.Today()
            and record and record.day == session.day then return record end
    end
    function share.can()
        local ui = window()
        if not (ui and ui:IsVisible() and ui.side and ui.side.next and ui.side.next:IsVisible()) then return false end
        local record = daily()
        return record and not record.posted and IsInGuild and IsInGuild() or false
    end
    function share.sync()
        local ui, record = window(), daily()
        if record then
            local b = ui.side.next
            b:SetLabel(record.posted and "Shared" or "Share to guild")
            b:SetEnabled(not record.posted and IsInGuild and IsInGuild() or false)
            if record.posted then b.tip, b.tipBody = nil, nil end
        end
        Games.RefreshHeader(ui)
    end
    function share.run()
        if not share.can() then return end
        local ui, session, record = window(), current(), daily()
        if Games.Base.Say(result().."  ·  "..session.perfect.."/3 perfect","GUILD") then
            record.posted = true
            ui.side.note:SetText("Shared to guild")
            share.sync()
        else
            ui.side.note:SetText("Guild chat unavailable")
        end
    end

    return submitDaily, refreshRanks, toggleRanks, share.run, share
end
