local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local P = Games and Games.EmberPool
if not (P and Games.Duel and Games.HeaderTools) then return end
local Base, Kit = Games.Base, Games.Base.Kit
local snd = Games.Sound("pool")
local floor, min, max, abs = math.floor, math.min, math.max, math.abs
local Amber, Ice, Gold, White, Dim = {1,.64,.21}, {.36,.88,1}, {1,.83,.51}, {.98,.98,.96}, {.69,.76,.78}
local tones, nick = { Amber, Ice, Gold }, { "Suns", "Moons", "Crown" }
local film = { n=0 }
local lessons={
    {2700,320,228,320,80},
    {3333,336,152,533,54},
    {300,155,84,310,193},
    {1592,420,99,110,220,372,89,223,205},
    {3180,89,160,604,263,248,172,425,207,530,134},
    {1290,480,50,36,25,377,69,270,73,421,47,135,222},
}
local ui, loop, duel, game, mine, versus, rival, level, notice
local playing, frame, last, delay, overTable, charging, power, angle, replaying
local refresh, build, launch
local function db()
    FojjiCoreDB.emberPool = FojjiCoreDB.emberPool or {}
    return FojjiCoreDB.emberPool
end
local function record()
    local t=FojjiCoreDB and FojjiCoreDB.emberPool or {}
    return Addon.Tr("%d won     %d lost"):format(t.won or 0,t.lost or 0)
end
local function shown() return ui and ui:IsVisible() end
-- The sim decides the winner before the last shot plays. Reveal sharing only
-- when the actual result is on screen. A disconnect isn't a completed rack.
local function shareable()
    return game and not game.drill and game.winner and game.counted and not playing and shown()
        and ui.results:IsShown() and IsInGuild and IsInGuild()
end
local function canShare()
    return shareable() and not game.posted or false
end
local function syncShare()
    local show=shareable() or false
    ui.results:SetHeight(show and 253 or 215)
    ui.share:SetShown(show)
    if show then
        ui.share:SetLabel(game.posted and "Shared" or "Share to guild")
        ui.share:SetEnabled(not game.posted)
    end
    ui.tools:Sync()
end
local function shareResult()
    if not canShare() then return false end
    local g=game
    local name=Base.PlayerName()
    if Base.Secret(name) or type(name)~="string" or name=="" or Base.Secret(rival) or type(rival)~="string" or rival=="" then
        Base.Print("Ember Pool couldn't read the player names.")
        return false
    end
    local self=Base.Short(name)
    local foe=versus and Base.Short(rival) or (rival.." (CPU)")
    local winner,loser=self,foe
    if g.winner~=mine then winner,loser=foe,self end
    local reason=g.reason
    if reason=="You conceded" or reason=="Opponent conceded" then reason="Concession" end
    local line=("Ember Pool · %s beat %s · Balls cleared %d–%d · %s · %d %s"):format(
        winner,loser,4-P.Left(g,g.winner),4-P.Left(g,3-g.winner),reason,g.shots,g.shots==1 and "shot" or "shots")
    if #line>255 or line:find("[|%c]") or not Base.Say(line,"GUILD") then
        Base.Print("Ember Pool couldn't post to guild chat.")
        return false
    end
    g.posted=true
    syncShare()
    return true
end
local function ready() return game and not playing and not game.winner and game.turn==mine end
local function active()
    return playing or (game and not game.winner and game.turn~=mine and not versus) or (ready() and (overTable or charging))
end
local warning={1,.34,.27}
local function image(parent,path,layer,depth)
    local t=parent:CreateTexture(nil,layer or "ARTWORK",nil,depth or 1)
    t:SetTexture(Games.Media.."pool-"..path,nil,nil,"TRILINEAR")
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    return t
end
local function orb(parent,id,size,layer)
    local t=image(parent,"orbs","ARTWORK",layer)
    if id<7 then
        local x,y=id%4/4,floor(id/4)/2
        t:SetTexCoord(x,x+.25,y,y+.5)
    else
        local x,y=.75+(id-7)%2/8,.5+floor((id-7)/2)/4
        t:SetTexCoord(x,x+.125,y,y+.25)
    end
    t:SetSize(size,size)
    return t
end
local function at(t,x,y)
    t:ClearAllPoints()
    t:SetPoint("CENTER",ui.board,"TOPLEFT",x+32,-y-32)
end
-- Inverse-rotate the texture coordinates inside a tight, clipped rectangle.
-- The painted edges stay soft even when the cue is almost horizontal.
local function stroke(t,x,y,dx,dy,length,radius,u,v,sx,sy)
    local a,b=x+dx*length,y+dy*length
    local px,py=radius*abs(dy),radius*abs(dx)
    local l,r=max(-32,min(x,a)-px),min(672,max(x,a)+px)
    local top,base=max(-32,min(y,b)-py),min(320,max(y,b)+py)
    local w,h=r-l,base-top
    if w<.1 or h<.1 then t:Hide(); return end
    u=u+((l-x)*dx+(top-y)*dy)*sx
    v=v+((top-y)*dx-(l-x)*dy)*sy
    local ux,uy,vx,vy=w*dx*sx,h*dy*sx,-w*dy*sy,h*dx*sy
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT",ui.board,"TOPLEFT",l+32,-top-32)
    t:SetSize(w,h)
    t:SetTexCoord(u,v,u+uy,v+vy,u+ux,v+vx,u+ux+uy,v+vx+vy)
    t:Show()
end
local function pull(c,dx,dy)
    local gap=16+power*.36
    if abs(dx)>.0001 then gap=min(gap,.56*(dx>0 and c.x+32 or 672-c.x)/abs(dx)) end
    if abs(dy)>.0001 then gap=min(gap,.56*(dy>0 and c.y+32 or 320-c.y)/abs(dy)) end
    return gap
end
local function cue(c,q,dx,dy,gap)
    local t=ui.cue
    stroke(t,c.x-dx*(gap-3),c.y-dy*(gap-3),-dx,-dy,219,10,241/256,.5,-1/256,-1/256)
    q.dx,q.dy,q.lastGap=dx,dy,gap
end
local function ball(i,x,y)
    local b=ui.balls[i]
    if x==b.px and y==b.py then return end
    b.px,b.py=x,y
    local show=x and x>=0
    if show~=b.visible then b.visible=show; b:SetShown(show); b.shadow:SetShown(show) end
    if show then at(b,x,y); at(b.shadow,x+1,y+2.6) end
end
local function still(g)
    for i=1,10 do
        local x=g[i].x
        if g==ui.rack then x=x+(i==1 and -72 or 64) end
        ball(i,g[i].out and -1 or x,g[i].y)
    end
end
local function title(text,tone)
    ui.status:SetText(text)
    ui.status:SetTextColor(unpack(tone or Gold))
end
local function resetAim()
    charging,power,angle=nil,0,nil
    if ui then
        ui.stroke=nil
        ui.cue:Hide()
        ui.guide:Hide()
        ui.power:Hide()
        ui.fill:SetWidth(1)
    end
end
local function clearWake()
    if not ui or not ui.tracing then return end
    for i=1,#ui.wake do ui.wake[i]:Hide() end
    ui.spark:Hide()
    ui.spark.born=nil
    ui.tracing=nil
end
local function clearRings()
    clearWake()
    if not (ui and ui.ringing) then return end
    for i=1,6 do ui.rings[i]:Hide() end
    ui.ringing=nil
end
local function stopMotion()
    clearRings()
    playing,replaying,last,frame,delay=nil,nil,0,0,0
    resetAim()
    if loop then loop:Stop() end
end
local function start(g,side,opponent,online)
    stopMotion()
    game,mine,rival,versus=g,side,opponent,online
    film.n,notice=0,nil
    if shown() then
        ui.opponent:ClearFocus()
        if not g.drill or g.tries==0 then snd.Play("arc-pool") end
        refresh()
    end
    Games.Notify("pool")
end
local function finish()
    if not game or game.drill or game.counted then return end
    game.counted=true
    local t=db()
    local win=game.winner==mine
    local key=win and "won" or "lost"
    t[key]=(t[key] or 0)+1
    if versus then duel:Finish(win and "win" or "loss") end
end
local function lobby()
    if duel:Active() then duel:Resign() end
    duel:Leave()
    game,versus,notice=nil,nil,nil
    stopMotion()
    refresh()
    Games.Notify("pool")
end
local function bot(n)
    if duel:Active() or duel.invite then return end
    if duel:Session() then duel:Leave() end
    level=n
    start(P.Rack(),1,n==1 and "Apprentice" or "Hustler",false)
end
local function lesson(n,tries,flip,hint)
    if duel:Active() or duel.invite then return end
    if duel:Session() then duel:Leave() end
    local g=P.Rack()
    local s=lessons[n]
    g.drill,g.tries,g.flip=n,tries,flip
    if hint then g.hint=flip and (1800-s[1])%3600 or s[1] end
    local slot=6
    for i=1,10 do
        local b=g[i]
        if i==1 then b.x,b.y=s[2],s[3]
        elseif i==6 then b.x,b.y=s[4],s[5]
        elseif b.side==2 and s[slot] then
            b.x,b.y=s[slot],s[slot+1]
            slot=slot+2
        else b.out=true end
        if flip then b.x=640-b.x end
    end
    start(g,1,"Practice",false)
end
local function advance(hint)
    local g=game
    if not g or not g.drill or not g.winner or playing then return end
    if g.winner~=1 then lesson(g.drill,g.tries,g.flip,hint)
    elseif g.drill==#lessons then lesson(1,0,not g.flip)
    else lesson(g.drill+1,g.tries,g.flip) end
end
local function invite()
    if duel.invite then duel:Cancel(); return end
    local name=ui.opponent:GetText()
    if not name or name:match("^%s*$") then ui.opponent:SetFocus();return end
    ui.opponent:ClearFocus()
    duel:Challenge(name)
end
local function open()
    if not ui then build() end
    if ui:IsShown() then refresh() else ui:Show() end
    if ui.Raise then ui:Raise() end
end
local function openDuel()
    if not versus or not game then return end
    if Games.Fighting() then Games.AfterCombat(openDuel) else open() end
end
local function animate(replay)
    if not shown() or film.n<2 then return end
    playing,replaying,frame,last=true,replay,0,0
    -- The simulation already knows the result. Rebuild both racks from
    -- frame zero so a replay never reveals the last ball too early.
    for side=1,2 do
        local h=ui.sides[side]
        if replay then h.rail:Hide() end
        local left=0
        for i=2,10 do if P.colours[i]==side and film[i*2-1]>=0 then left=left+1 end end
        h.left=left
        for i=1,4 do h.pips[i]:SetAlpha(i<=left and 1 or .16) end
        h.crown:SetAlpha(left==0 and 1 or .28)
    end
    local strike=Games.Motion() and not replay and charging and angle~=nil
    local distance=strike and ui.guide.lastGap or 16
    ui.clack=0
    ui.touched=nil
    ui.sunk=0
    resetAim()
    ui.results:Hide()
    ui.drill:Hide()
    ui.pin:Hide()
    ui.tools:Sync()
    title(replay and "Replay" or "In play")
    ui.context:SetText(Addon.Tr("Shot %d"):format(game.tries or game.shots))
    ui.hint:SetTextColor(unpack(Dim))
    ui.hint:SetText("")
    loop:Start()
    if strike then
        local q=ui.guide
        ui.stroke=0
        q.pull=distance
        q.start.x,q.start.y=film[1],film[2]
        cue(q.start,q,q.dx,q.dy,q.pull)
    else snd.Play("pool-strike") end
end
launch=function(a,p,fromPeer)
    if not game or game.winner or (not fromPeer and versus and not duel:Active()) then return end
    if not P.Shoot(game,a,p,shown() and film or nil) then return end
    if game.drill then
        game.tries=game.tries+1
        game.winner=game.winner or 2
        game.strength=p
        ui.strength:SetText(p.."%")
    end
    if versus and not fromPeer then duel:Move(a..","..p) end
    if game.winner then finish() end
    if shown() then animate(false)
    else
        film.n=0
        if fromPeer and (game.winner or game.turn==mine) then
            Base.Print("Ember Pool  ·  "..(game.winner and (game.winner==mine and "You win" or "You lose") or "Your shot").."  ·  /fc pool")
        end
    end
    Games.Notify("pool")
end

duel=Games.Duel.Make("EP","Ember Pool",{
    store="emberPool",
    options=function() return "1" end,
    describe=function() return "Four balls each. Sink the crown last." end,
    onStart=function(s,resumed)
        if resumed and s.data.table then
            if game~=s.data.table then start(s.data.table,s.first and 1 or 2,s.foe,true) end
        elseif not resumed then
            s.data.table=P.Rack()
            duel:Save()
            start(s.data.table,s.first and 1 or 2,s.foe,true)
        else return end
        openDuel()
    end,
    onMove=function(s,n,data)
        local a,p=data:match("^(%d%d?%d?%d?),(%d%d?%d?)$")
        a,p=tonumber(a),tonumber(p)
        if not a or a>=3600 or not p or p==0 or p>100 or not game or game~=s.data.table or game.turn==mine or game.winner then
            s.n=n-1
            return
        end
        if playing then stopMotion();still(game) end
        launch(a,p,true)
    end,
    onInvite=function(_,state,name)
        notice=state=="sent" and ("Waiting for "..name) or state=="declined" and (name.." declined")
            or state=="expired" and "Invite expired" or nil
        if shown() and not playing then refresh() end
    end,
    onGone=function() if shown() then refresh() end end,
    onEnd=function(s,why,localEnd)
        if game~=s.data.table or not game or game.winner then return end
        stopMotion()
        game.winner=localEnd and 3-mine or mine
        game.reason=why=="resign" and (localEnd and "You conceded" or "Opponent conceded") or "Opponent left"
        if why=="resign" then finish() end
        if shown() then refresh() end
        Games.Notify("pool")
    end,
    snapshot=function(s)return P.Pack(s.data.table) end,
    restore=function(s,text)
        local g=P.Unpack(text,s.n)
        if not g then duel:Leave(); return end
        s.data.table=g
        start(g,s.first and 1 or 2,s.foe,true)
    end,
})

local function lane(q,x,y,dx,dy,length)
    local count=length>7 and math.ceil(length/48) or 0
    if count>0 then
        local step=length/count
        for i=1,count do
            local s=(i-1)*step
            stroke(q.trail[i],x+s*dx,y+s*dy,dx,dy,step,4,40/128,.25,48/(128*step),1/128)
        end
    end
    for i=count+1,q.count do q.trail[i]:Hide() end
    q.count=count
end
local function path(t,x,y,u,v,skip,length,colour)
    if abs(u)>.0001 then length=min(length,((u>0 and 629 or 11)-x)/u) end
    if abs(v)>.0001 then length=min(length,((v>0 and 277 or 11)-y)/v) end
    -- The guide ends at the next object, including a touching ball in a tight rack.
    for i=2,10 do
        local b=game[i]
        if b~=skip and not b.out then
            local ax,ay=b.x-x,b.y-y
            local dot,cross=ax*u+ay*v,ax*v-ay*u
            if dot>0 and abs(cross)<22 then
                length=min(length,dot-math.sqrt(484-cross*cross))
            end
        end
    end
    length=min(50,length-13)
    if length<11 then t:Hide();return end
    t:SetVertexColor(unpack(colour))
    stroke(t,x+u*13,y+v*13,u,v,length,6,38/128,.75,52/(length*128),1/128)
end
local function aim(cursor,force)
    local c,q=game[1],ui.guide
    if cursor then
        local a,b=GetCursorPosition()
        local s=ui.board:GetEffectiveScale()
        local x,y=a/s-ui.board:GetLeft()-32,ui.board:GetTop()-b/s-32
        if abs(x-c.x)+abs(y-c.y)>3 then
            angle=P.Angle(x-c.x,y-c.y)
            if game.hint and abs(angle-game.hint)<24 then angle=game.hint end
        else angle=nil end
    end
    if not angle or not overTable then
        if q:IsShown() then ui.hint:SetText(ui.aimHint or "");ui.hint:SetTextColor(unpack(Dim)) end
        q:Hide();ui.cue:Hide();return
    end
    if not force and angle==q.prev and q:IsShown() then return end
    q.prev=angle
    local x,y,hit,dx,dy,d=P.Trace(game,angle)
    local scratch=not hit and P.Pocket(x,y)
    local u,v,second,loss
    lane(q,c.x+dx*12,c.y+dy*12,dx,dy,d-24)
    if not hit and not scratch then
        local a,b=x,y
        x,y,hit,u,v,second,loss=P.Bank(game,x,y,dx,dy)
        scratch=not hit and P.Pocket(x,y)
        at(q.rail,a,b)
        q.rail:Show()
        lane(q.bank,a+u*7,b+v*7,u,v,second-19)
    else
        q.rail:Hide()
        if q.bank.count>0 then lane(q.bank,0,0,0,0,0) end
    end
    q.length,q.second,q.loss=hit and d or nil,second,loss
    if game.hint then
        ui.pin:SetAlpha(angle==game.hint and 1 or .6)
        ui.pin:SetVertexColor(unpack(angle==game.hint and Gold or White))
    end
    local ink=scratch and warning or hit and (hit.side==P.Target(game) and tones[hit.side] or warning) or White
    -- Highlight the actual contact ball as well as the ghost position.
    local danger=ink==warning
    q.contact:SetShown(hit~=nil and hit~=false)
    if hit then at(q.contact,hit.x,hit.y);q.contact:SetVertexColor(unpack(ink)) end
    local hint=scratch and "Scratch risk" or danger and (P.Target(game)==3 and "Hit the crown first" or Addon.Tr(game.turn == 1 and "Hit the suns first" or "Hit the moons first")) or nil
    if q.hint~=hint or not q:IsShown() then
        q.hint=hint
        ui.hint:SetText(hint or ui.aimHint or "")
        ui.hint:SetTextColor(unpack(hint and warning or Dim))
    end
    q:Show()
    q.contact:SetAlpha(.87)
    at(q.ghost,x,y);q.ghost:SetVertexColor(unpack(ink))
    at(q.halo,x,y);q.halo:SetVertexColor(unpack(ink))
    q.drift:Hide()
    q.path:Hide()
    cue(c,q,dx,dy,pull(c,dx,dy))
    if hit then
        dx,dy=u or dx,v or dy
        local u,v=hit.x-x,hit.y-y
        local gap=math.sqrt(u*u+v*v)
        if gap>.1 then
            u,v=u/gap,v/gap
            local normal=dx*u+dy*v
            local tangent=dx*v-dy*u
            path(q.path,hit.x,hit.y,u,v,hit,16+normal*56,ink)
            if abs(tangent)>.33 then
                local sign=tangent>0 and 1 or -1
                path(q.drift,x,y,v*sign,-u*sign,hit,16+abs(tangent)*45,White)
            end
        end
    end
end

local function roster(g)
    for side=1,2 do
        local h=ui.sides[side]
        local left=P.Left(g,side)
        local self=side==mine
        local name=game and (self and "You" or rival) or nick[side]
        if g.drill then name=self and "Practice" or Addon.Tr("Shot %d"):format(max(1,g.tries+(g.winner and 0 or 1))) end
        if h.name~=name then
            h.name=name
            h.label:SetText(name)
            Kit.SetFont(h.label,15)
            if (h.label:GetStringHeight() or 0)>24 or (h.label.GetUnboundedStringWidth and (h.label:GetUnboundedStringWidth() or 0)>179) then
                Kit.SetFont(h.label,12)
            end
        end
        local bright=g.drill or not game or g.winner==side or (not g.winner and g.turn==side)
        h.plate:SetAlpha(bright and 1 or .49)
        h.rail:SetShown(bright and game~=nil and not g.drill)
        h.label:SetTextColor(unpack(bright and White or Dim))
        for i=1,4 do h.pips[i]:SetShown(not g.drill or side==2) end
        h.crown:SetShown(not g.drill)
        for i=1,4 do h.pips[i]:SetAlpha(i<=left and 1 or .16) end
        h.crown:SetAlpha(left==0 and 1 or .28)
    end
end
refresh=function()
    if not shown() or playing then return end
    resetAim()
    ui.lobby:SetShown(not game)
    ui.results:SetShown(game and game.winner~=nil and not game.drill or false)
    ui.board:EnableMouse(ready() and true or false)
    if not ready() then overTable=nil end
    syncShare()
    local g=game or ui.rack
    still(g);roster(g)
    ui.pin:Hide()
    ui.drill:SetShown(g.drill and g.winner~=nil or false)
    ui.strength:SetShown(g.drill~=nil)
    ui.strength:SetText(g.strength and (g.strength.."%") or g.hint and "100%" or "")
    local cleared=g.drill and (g.drill-(g.winner==1 and 0 or 1)) or 0
    for i=1,#lessons do
        local t=ui.crowns[i]
        t:SetShown(g.drill~=nil)
        if g.drill then t:SetAlpha(i<=cleared and 1 or i==g.drill and .55 or .15) end
    end
    ui.hint:SetTextColor(unpack(Dim))
    if not game then
        title("Four each  ·  Crown last")
        ui.context:SetText("Choose an opponent")
        ui.note:SetText(notice or record())
        ui.art:SetShown(not notice)
        ui.note:SetWidth(notice and 328 or 221)
        ui.invite:SetLabel(duel.invite and "Cancel" or "Challenge")
        ui.easy:SetEnabled(not duel.invite)
        ui.hard:SetEnabled(not duel.invite)
        ui.practice:SetEnabled(not duel.invite)
        ui.hint:SetText("Play the computer or invite a guild or group member.")
    elseif g.drill then
        local stage=Addon.Tr("Stage %d of %d"):format(g.drill,#lessons)
        if g.winner then
            local win=g.winner==mine
            local done=win and g.drill==#lessons
            title(win and "Crown pocketed" or g.reason or g.foul or "Try again",win and Gold or warning)
            ui.context:SetText(done and Addon.Tr("%d shots"):format(g.tries) or stage)
            ui.drill.hint:SetShown(not win)
            ui.drill:ClearAllPoints()
            ui.drill:SetPoint("TOP",ui.board,"BOTTOM",0,-7)
            ui.drill:SetWidth(win and 434 or 564)
            ui.drill.go:ClearAllPoints()
            ui.drill.go:SetPoint("TOPRIGHT")
            ui.drill.go:SetLabel(done and "New practice" or win and "Next" or "Retry")
            ui.hint:SetText("")
        else
            title(stage)
            ui.context:SetText("Hit the crown first")
            ui.aimHint="Hold to charge   ·   Release to shoot   ·   Right-click to cancel"
            ui.hint:SetText(ui.aimHint)
            overTable=ui.board:IsMouseOver()
            if g.hint then
                local x,y=P.Trace(g,g.hint)
                at(ui.pin,x,y)
                ui.pin:SetVertexColor(unpack(White))
                ui.pin:SetAlpha(.6)
                ui.pin:Show()
            end
        end
    elseif g.winner then
        local win=g.winner==mine
        title("Rack complete")
        ui.context:SetText(Addon.Tr("%d shots"):format(g.shots))
        ui.verdict:SetText(win and "You win" or "You lose")
        ui.verdict:SetTextColor(unpack(win and Gold or White))
        ui.reason:SetText(notice or g.reason)
        ui.record:SetText(record())
        ui.replay:SetEnabled(film.n>1 and not duel.invite)
        ui.again:SetLabel(duel.invite and "Cancel" or "Rematch")
        ui.again:SetEnabled(not versus or (duel:Session() and not duel:Session().gone) or false)
        ui.hint:SetText("")
    else
        local turn=g.turn==mine
        local target=P.Target(g)
        title(turn and (g.shots==0 and "Your break" or "Your shot") or "Their shot",tones[g.turn])
        ui.context:SetText(target==3 and "Crown" or nick[target])
        local info=g.foul and (g.foul.."   ·   ") or g.run>1 and (g.run.." in a row   ·   ") or ""
        ui.aimHint=info..(turn and "Hold to charge   ·   Release to shoot   ·   Right-click to cancel" or (versus and "Waiting for your opponent" or "Lining up a shot"))
        ui.hint:SetText(ui.aimHint)
        if not turn and not versus then delay=.8 end
        if turn then overTable=ui.board:IsMouseOver() end
    end
    if active() then loop:Start() else loop:Stop() end
end
local function pocket(k)
    for i=1,10 do
        local atFrame=k*21+2*i-1
        local x,y=film[atFrame-21],film[atFrame-20]
        if x>=0 and film[atFrame]<0 then
            local slot=(x<160 and 1 or x<480 and 2 or 3)+(y>144 and 3 or 0)
            local r=ui.rings[slot]
            local side=P.colours[i]
            local colour=tones[side] or warning
            if side==1 or side==2 then
                local h=ui.sides[side]
                h.left=max(0,h.left-1)
                h.pips[h.left+1]:SetAlpha(.16)
                if h.left==0 then h.crown:SetAlpha(1);Games.Glint(h.crown,"gold",27,true) end
            end
            r:SetVertexColor(unpack(colour))
            r.born=k
            r:SetShown(Games.Motion())
            Games.Glint(r, side==0 and "fire" or side==2 and "sky" or "gold", 39, side==3)
            ui.ringing=true
            if not replaying then
                if side==0 then
                    title("Scratch",warning)
                elseif side==3 then
                    title("Crown",Gold)
                else
                    ui.sunk=ui.sunk+1
                    title(ui.sunk>1 and (ui.sunk.." pocketed") or (side==1 and "Sun pocketed" or "Moon pocketed"),colour)
                end
            end
        end
    end
end
local function rings(t)
    ui.ringing=nil
    for i=1,6 do
        local r=ui.rings[i]
        if r:IsShown() then
            local age=(t-r.born)/17
            if age>=1 or not Games.Motion() then r:Hide()
            else
                local size=28+30*age
                r:SetSize(size,size)
                r:SetAlpha(.95*(1-age))
                ui.ringing=true
            end
        end
    end
end
local function impact(k)
    if ui.touched or not Games.Motion() then return end
    ui.touched=true
    local n=(k-1)*21+1
    local x,y=film[n],film[n+1]
    if x<0 then return end
    local near,which=40*40
    for i=2,10 do
        local j=n+(i-1)*2
        if film[j]>=0 and P.colours[i]==game.first then
            local d=(x-film[j])^2+(y-film[j+1])^2
            if d<near then near,which=d,j end
        end
    end
    if not which then return end
    local s=ui.spark
    at(s,(x+film[which])*.5,(y+film[which+1])*.5)
    s:SetVertexColor(unpack(game.foul=="Wrong ball" and warning or tones[game.first]))
    s.born=k
    s:Show()
end
local function wake(k,frac)
    if not Games.Motion() or k==0 then clearWake();return end
    ui.tracing=true
    local spark=ui.spark
    if spark.born then
        local age=(k+frac-spark.born)/12
        if age>=1 then spark:Hide();spark.born=nil
        else
            local size=18+43*age
            spark:SetSize(size,size)
            spark:SetAlpha(.72*(1-age))
        end
    end
    for i=1,#ui.wake do
        local t=ui.wake[i]
        local n=(k-t.lag)*21+t.ball*2-1
        if n>0 and film[n]>=0 and film[n+21]>=0 then
            local x,y=film[n],film[n+1]
            local dx,dy=film[n+21]-x,film[n+22]-y
            local v=dx*dx+dy*dy
            if v>7 then
                at(t,x+dx*frac,y+dy*frac)
                t:SetAlpha(t.light*min(1,v/90))
                t:Show()
            else t:Hide() end
        else t:Hide() end
    end
end
local function tick(dt)
    if not game then loop:Stop();return end
    if playing then
        if ui.stroke then
            local q=ui.guide
            ui.stroke=ui.stroke+dt/.075
            if ui.stroke<1 then
                cue(q.start,q,q.dx,q.dy,q.pull-(q.pull-10)*ui.stroke*ui.stroke)
                return
            end
            dt=(ui.stroke-1)*.075
            ui.stroke=nil
            ui.cue:Hide()
            snd.Play("pool-strike")
        end
        frame=frame+dt*(replaying and 37 or 60)
        local k=min(floor(frame),film.n-1)
        for i=last+1,k do
            local hit=film[i*21+21]
            if hit==2 then pocket(i);snd.Play("pool-pocket")
            elseif hit==1 and i>=(ui.clack or 0) then
                impact(i)
                snd.Play("pool-click")
                ui.clack=i+5
            end
        end
        last=k
        if ui.ringing then rings(frame) end
        if k>=film.n-1 then
            clearWake()
            if ui.ringing then still(game);return end
            if game.winner and not replaying then
                if game.drill then
                    if game.winner==mine then
                        Games.Glint(ui.crowns[game.drill],"gold",31,true)
                        snd.Play(game.drill==#lessons and "arc-victory" or "arc-coin")
                    else snd.Play("arc-click") end
                else snd.Play(game.winner==mine and "arc-victory" or "arc-rest") end
            end
            playing,replaying,ui.clack=nil,nil,0
            refresh()
            return
        end
        local f=frame-k
        wake(k,f)
        for i=1,10 do
            local n=k*21+i*2
            local x,y=film[n-1],film[n]
            if x>=0 and film[n+20]>=0 then x,y=x+(film[n+20]-x)*f,y+(film[n+21]-y)*f end
            ball(i,x,y)
        end
    elseif ready() and overTable then
        if charging then
            charging=charging+dt
            local nextPower=min(100,20+floor(charging*87))
            if power==nextPower then return end
            power=nextPower
            ui.fill:SetWidth(3.36*power)
            ui.pct:SetText(power.."%")
            if ui.required and power>=ui.required then
                ui.guide.contact:SetAlpha(.87)
                ui.fill:SetColorTexture(unpack(Amber))
                ui.required=nil
            end
            local q=ui.guide
            cue(game[1],q,q.dx,q.dy,pull(game[1],q.dx,q.dy))
        else aim(true) end
    elseif not game.winner and not versus and game.turn~=mine then
        delay=delay-dt
        if delay<=0 then local a,p=P.Bot(game,level);launch(a,p) end
    else loop:Stop() end
end
local function frameAt(parent,w,h,x,y)
    local f=CreateFrame("Frame",nil,parent)
    f:SetSize(w,h);f:SetPoint("TOPLEFT",x,-y)
    return f
end
local function text(parent,size,tone,x,y,width,line)
    local t=Kit.Text(parent,size,tone,"CENTER")
    t:SetPoint("TOPLEFT",x,-y)
    t:SetWidth(width)
    t:SetText(line or "")
    return t
end
local function strip(parent,t,x,y,w,h,alpha)
    local a=parent:CreateTexture(nil,"BACKGROUND",nil,1)
    a:SetColorTexture(t[1],t[2],t[3],alpha or 1)
    a:SetSize(w,h);a:SetPoint("TOPLEFT",x,-y)
    return a
end
local function panel(board,w,h)
    local f=frameAt(board,w,h,(704-w)/2,(352-h)/2)
    f:EnableMouse(true)
    Kit.Fill(f,{.026,.055,.065},.98)
    local shade=Kit.Gradient(f,"VERTICAL",{.02,.29,.29},0,.44,"BACKGROUND",2)
    shade:SetPoint("TOPLEFT",1,-1)
    shade:SetPoint("TOPRIGHT",-1,-1)
    shade:SetHeight(100)
    Kit.Edge(f,{.50,.39,.24})
    local seal=image(f,"hud","BORDER")
    seal:SetTexCoord(255/704,449/704,0,1)
    seal:SetSize(194,64)
    seal:SetVertexColor(unpack(Gold))
    seal:SetPoint("TOP",0,-3)
    f.seal=seal
    return f
end
local function button(parent,x,y,width,label,fn,kind)
    local b=Kit.Button(parent,label,width,30,fn,kind)
    b:SetPoint("TOPLEFT",x,-y)
    return b
end
local function input(board)
    board:SetScript("OnEnter",function()
        overTable=true
        if ready() then loop:Start() end
    end)
    board:SetScript("OnLeave",function()
        overTable=nil
        if not playing then resetAim() end
        if ready() then loop:Stop();ui.hint:SetText(ui.aimHint or "");ui.hint:SetTextColor(unpack(Dim)) end
    end)
    board:SetScript("OnMouseDown",function(_,which)
        if not ready() then return end
        if which=="RightButton" then refresh();return end
        if which~="LeftButton" or charging then return end
        overTable=true
        aim(true,true)
        if not angle then return end
        charging,power=0,20
        local q=ui.guide
        local need=q.length and P.ContactPower(q.length,q.second,q.loss)
        ui.required=need and need>power and need or nil
        ui.marker:SetShown(need~=nil)
        ui.markerBack:SetShown(need~=nil)
        ui.fill:SetColorTexture(unpack(ui.required and warning or Amber))
        if need then
            ui.marker:ClearAllPoints()
            ui.marker:SetPoint("TOPLEFT",ui.power,"TOPLEFT",65+3.36*min(100,need),-3)
            q.contact:SetAlpha(ui.required and .32 or .87)
        end
        ui.goal:SetShown(game.hint and angle==game.hint or false)
        ui.power:Show()
        ui.pct:SetText("20%")
        ui.fill:SetWidth(67.2)
        ui.hint:SetText("")
        loop:Start()
    end)
    board:SetScript("OnMouseUp",function(_,which)
        if which~="LeftButton" or not charging or not ready() then return end
        if overTable and angle then launch(angle,power) else refresh() end
    end)
end
build=function()
    local tableW=808
    local tableH,zoom=tableW/2,tableW/704
    local width=tableW+24
    local f=Kit.Window("FojjiCoreEmberPool","Ember Pool",width,tableH+150)
    ui=f
    snd.frame=f
    Games.Window(f,"pool")
    Games.HeaderTools(f,{sound=snd,help={
        "Clear your four balls, then pocket the crown.",
        "Aim with the mouse. Hold left to lock the angle and charge. Release to shoot. Right-click cancels.",
        "The line follows one cushion. The mark on the power bar estimates the strength needed to reach the first ball.",
        "The faint white arrow shows the cue ball after contact.",
        "Hit your colour first. Pot one and you shoot again. A scratch ends your turn.",
        "Sink the crown early or scratch on it and you lose."
    },share={can=canShare,run=shareResult,tip="Share result to guild"},
    endGame={manualSync=true,active=function()return game~=nil and not game.winner end,finish=lobby,
        ask=function()return game and game.drill and "End practice?" or versus and "Concede this rack?" or "Leave this rack?" end}})
    strip(f,{.016,.043,.054},12,39,tableW,64,.96)
    strip(f,{.016,.043,.054},12,tableH+104,tableW,42,.96)
    f.rack=P.Rack()
    f.sides={}
    for side=1,2 do
        local left=side==1
        local x=left and 12 or width-262
        local tone=tones[side]
        local h={pips={}}
        local wash=Kit.Gradient(f,"HORIZONTAL",tone,left and .17 or 0,left and 0 or .17,"BACKGROUND",2)
        wash:SetPoint("TOPLEFT",x,-39)
        wash:SetSize(250,64)
        h.rail=strip(f,tone,x+6,100,238,3,.94)
        h.rail:SetDrawLayer("BORDER",3)
        h.plate=image(f,"hud","BORDER",1)
        h.plate:SetSize(250,64)
        h.plate:SetTexCoord(left and 0 or 454/704,left and 250/704 or 1,0,1)
        h.plate:SetPoint("TOPLEFT",x,-36)
        h.plate:SetVertexColor(unpack(tone))
        h.label=Kit.Text(f,15,White,left and "LEFT" or "RIGHT")
        h.label:SetPoint(left and "BOTTOMLEFT" or "BOTTOMRIGHT",f,"TOPLEFT",left and 81 or width-81,-66)
        h.label:SetWidth(179)
        h.label:SetWordWrap(true)
        for i=1,5 do
            local a=orb(f,i==5 and 9 or 6+side,i==5 and 17 or 16)
            a:SetPoint("CENTER",f,"TOPLEFT",left and 87+(i-1)*18 or width-87-(i-1)*18,-78)
            if i==5 then h.crown=a else h.pips[i]=a end
        end
        f.sides[side]=h
    end
    f.crowns={}
    for i=1,#lessons do
        local t=orb(f,9,17)
        t:SetPoint("CENTER",f,"TOPLEFT",87+(i-1)*18,-78)
        f.crowns[i]=t
    end
    f.strength=Kit.Text(f,12,Gold,"RIGHT")
    f.strength:SetPoint("RIGHT",f,"TOPRIGHT",-178,-78)
    f.status=text(f,19,Gold,262,50,width-524)
    f.context=text(f,13,Dim,262,76,width-524)
    f.hint=text(f,13,Dim,12,tableH+116,tableW)
    f.power=frameAt(f,470,28,(width-470)/2,tableH+108)
    text(f.power,11,Gold,0,6,62,"POWER")
    f.pct=text(f.power,13,White,404,5,66)
    strip(f.power,Dim,65,6,338,15,.22)
    f.fill=strip(f.power,Amber,66,7,1,13)
    local edge=strip(f.power,White,66,7,2,13,.92)
    edge:ClearAllPoints()
    edge:SetPoint("RIGHT",f.fill)
    edge:SetDrawLayer("BORDER",2)
    f.marker=strip(f.power,White,66,3,2,21)
    local mark=strip(f.power,{.04,.025,.01},66,3,5,21,.95)
    mark:ClearAllPoints()
    mark:SetPoint("CENTER",f.marker)
    mark:SetDrawLayer("BORDER",3)
    f.markerBack=mark
    f.marker:SetDrawLayer("ARTWORK",2)
    f.goal=strip(f.power,Gold,399,2,3,23)
    f.goal:SetDrawLayer("ARTWORK",3)
    for i=1,9 do
        local t=strip(f.power,{.06,.07,.09},66+33.6*i,7,i==5 and 2 or 1,13,.68)
        t:SetDrawLayer("ARTWORK",1)
    end
    local b=frameAt(f,704,352,12/zoom,104/zoom)
    b:SetScale(zoom)
    f.board=b
    local bg=image(b,"table","BACKGROUND")
    bg:SetAllPoints()
    f.balls={}
    for i=1,10 do
        local o=orb(b,P.colours[i],24,2)
        o.shadow=orb(b,4,30,1)
        f.balls[i]=o
    end
    f.wake={}
    for i=1,8 do
        local lag=(i-1)%4+1
        local t=orb(b,10,31-lag*4,0)
        t:SetVertexColor(unpack(i<=4 and Ice or Gold))
        t:SetBlendMode("ADD")
        t.ball,t.lag,t.light=i<=4 and 1 or 6,lag,(5-lag)*.16
        t:Hide()
        f.wake[i]=t
    end
    f.spark=orb(b,5,18,4)
    f.spark:SetBlendMode("ADD")
    f.spark:Hide()
    f.pin=orb(b,5,39,4)
    f.pin:Hide()
    f.rings={}
    for i=1,6 do
        local r=orb(b,5,30,3)
        local p=P.pockets[i]
        at(r,p[1],max(0,min(288,p[2])))
        r:Hide()
        f.rings[i]=r
    end
    f.cue=image(b,"cue","OVERLAY",4)
    f.cue:Hide()
    local q=frameAt(b,704,352,0,0)
    f.guide=q
    q.start={}
    q.contact=orb(q,5,32,1)
    q.contact:SetAlpha(.87)
    q.ghost=orb(q,6,35,2)
    q.halo=orb(q,10,38,1)
    q.halo:SetAlpha(.47)
    q.rail=orb(q,5,17,1)
    q.rail:SetAlpha(.8)
    q.bank={}
    for _,line in ipairs({q,q.bank}) do
        line.trail,line.count={},0
        for i=1,15 do
            local t=image(q,"rays")
            line.trail[i]=t
            t:SetAlpha(line==q and .94 or .72)
            t:Hide()
        end
    end
    q.path=image(q,"rays")
    q.drift=image(q,"rays")
    q.drift:SetAlpha(.6)
    input(b)
    local d=frameAt(f,564,30,(width-564)/2,tableH+111)
    f.drill=d
    d.menu=button(d,0,0,122,"Menu",lobby)
    d.replay=button(d,130,0,122,"Replay",function()animate(true)end)
    d.hint=button(d,260,0,122,"Hint",function()advance(true)end)
    d.go=button(d,390,0,174,"Retry",function()advance(false)end,"primary")
    local m=panel(b,370,269)
    f.lobby=m
    m.seal:Hide()
    local scene=m:CreateTexture(nil,"BACKGROUND",nil,3)
    scene:SetTexture(Games.Media.."icon-pool",nil,nil,"TRILINEAR")
    scene:SetSize(98,98)
    scene:SetPoint("TOPRIGHT",-18,-4)
    f.art=scene
    local name=Kit.Text(m,24,Gold,"LEFT")
    name:SetPoint("TOPLEFT",21,-23)
    name:SetText("Ember Pool")
    f.note=Kit.Text(m,13,White,"LEFT")
    f.note:SetPoint("TOPLEFT",21,-58)
    f.note:SetWidth(221)
    f.note:SetWordWrap(true)
    strip(m,Gold,1,105,368,1,.50)
    f.easy=button(m,21,119,159,"Apprentice",function()bot(1)end,"primary")
    f.hard=button(m,190,119,159,"Hustler",function()bot(2)end)
    f.practice=button(m,21,156,328,"Practice",function()lesson(1,0,false)end)
    strip(m,Dim,21,200,328,1,.24)
    f.opponent=Games.NameBox(m,194,30,"Player name",invite,nil,function()return duel:Recent()end)
    f.opponent:SetPoint("TOPLEFT",21,-215)
    f.invite=button(m,223,215,126,"Challenge",invite)
    local r=panel(b,370,215)
    r:ClearAllPoints()
    r:SetPoint("CENTER",b,"CENTER")
    f.results=r
    local crown=orb(r,3,44)
    crown:SetPoint("TOP",0,-14)
    f.verdict=text(r,23,Gold,10,69,350)
    f.reason=text(r,14,White,10,102,350)
    f.record=text(r,12,Dim,10,128,350)
    button(r,18,163,93,"Menu",lobby)
    f.replay=button(r,119,163,103,"Replay",function()animate(true)end)
    f.again=button(r,230,163,122,"Rematch",function()
        if not versus then bot(level)
        elseif duel.invite then duel:Cancel()
        else duel:Rematch() end
    end,"primary")
    f.share=Kit.Button(r,"Share to guild",334,30,shareResult,nil,"fc:icon-export")
    f.share:RegisterForClicks("LeftButtonUp")
    f.share:SetPoint("TOPLEFT",18,-201)
    Base:On("PLAYER_GUILD_UPDATE",function() if shown() and game and game.winner then syncShare() end end)
    loop=Games.Loop(f,tick)
    f:HookScript("OnShow",refresh)
    f:HookScript("OnHide",function()
        overTable=nil
        stopMotion()
        if f.opponent:HasFocus() then f.opponent:ClearFocus() end
    end)
end
function P.Open(arg)
    if shown() and not arg then ui:Hide();return end
    open()
    if arg and not game then ui.opponent:SetText(arg) end
end
Games.Register({
    key="pool",name="Ember Pool",category="party",order=18,players="1-2",slash={"pool","emberpool"},
    desc="Four balls each. Clear your colour and sink the crown.",
    open=P.Open,isOpen=shown,
    status=function()
        local st={stat=record()}
        if game and not game.winner then st.badge=game.turn==mine and "turn" or "live" end
        return st
    end,
})
