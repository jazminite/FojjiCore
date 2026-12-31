local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local S = Games and Games.Starglass
if not (S and S.Current and Games.HeaderTools and Games.DailyRanks) then return end
local Kit = Games.Base.Kit
local sound = Games.Sound("starglass")
local gold, ice, milk, quiet = {1,.81,.48}, {.49,.9,.99}, {.96,.97,1}, {.65,.74,.85}
local names = {"First light", "Meridian", "Eclipse"}
local dx, dy = {1,0,-1,0}, {0,1,0,-1}
local min, max, floor, abs = math.min, math.max, math.floor, math.abs
local file = Games.Media .. "glass-gems"
local ui, loop, session, rollover
local show, act, schedule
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
local function image(parent, layer, order, path)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, order or 0)
    t:SetTexture(path or file, nil, nil, "TRILINEAR")
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    return t
end
local function glyph(t, id, rotated)
    local u, v = (id%4)/4, floor(id/4)/4
    local l, r, a, b = u+.003, u+.247, v+.003, v+.247
    if rotated then
        t:SetTexCoord(r,a, l,a, r,b, l,b)
    else
        t:SetTexCoord(l,r,a,b)
    end
end
local function stamp(p, id, x, y, size, order, layer)
    local t = image(p, layer, order)
    t:SetSize(size,size)
    glyph(t,id)
    point(t,p,x,y)
    return t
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
local function button(p,x,y,width,label,fn,kind)
    local b = Kit.Button(p,label,width,32,fn,kind)
    b:SetPoint("TOPLEFT",x,-y)
    return b
end
local function pos(board,i)
    local n = board.size
    local stride = 390/n
    return 60+((i-1)%n+.5)*stride, 60+(floor((i-1)/n)+.5)*stride
end
local function outside(board,i,dir,sign)
    local x,y = pos(board,i)
    local shift = sign*(195/board.size+29)
    return x+dx[dir]*shift, y+dy[dir]*shift
end
-- Keep the rotated sample inside the padded atlas tile, even halfway through a turn.
local function blade(t,angle)
    local c,s=math.cos(angle)*.08625,math.sin(angle)*.08625
    local u,v=.375,.125
    t:SetTexCoord(u-c-s,v+s-c, u-c+s,v+s+c, u+c-s,v-s-c, u+c+s,v-s+c)
end
local function clearForecast()
    for _,mark in ipairs(ui.preview) do
        if mark.wink:IsPlaying() then mark.wink:Stop() end
        mark:Hide()
    end
    ui.destination:Hide()
    ui.aim,ui.reach=nil,nil
end
local function clear(keepAim)
    if not keepAim then clearForecast() end
    loop:Stop()
    ui.flare:Hide()
    ui.burst:Hide()
    if ui.spinning then
        blade(ui.spinning,ui.finalAngle)
        ui.spinning = nil
    end
end
local function tick(dt)
    ui.age = ui.age + dt
    local t = ui.age
    if ui.spinning then
        local u = max(0,1-t/.15)
        blade(ui.spinning,ui.finalAngle+ui.spin*u*u)
        if u==0 then ui.spinning=nil end
    end
    local n = ui.rayCount
    local time = min(.8, .17 + ui.length/1980)
    local distance = min(1, t/time)*ui.length
    for _,star in ipairs(ui.flashes) do
        if star.arrival and distance>=star.arrival then
            star.arrival=nil
            Games.Glint(star, "gold", 42, true)
            Games.Pop(star,1.15,.19)
        end
    end
    for i=1,n do
        local ray = ui.rays[i]
        if distance<=ray.length then
            point(ui.flare, ui.field, ray.x + ray.dx*distance, ray.y + ray.dy*distance)
            break
        end
        distance = distance - ray.length
    end
    if t >= time then
        ui.flare:Hide()
        if ui.victory then
            local u = min(1,(t-time)/.46)
            local span = 31+50*u
            ui.burst:SetSize(span,span)
            ui.burst:SetAlpha(1-u)
            ui.burst:Show()
            if u==1 then clear() end
        else clear(true) end
    end
end

-- Merge whole straight runs into one soft beam. Only the moving reflection animates.
local function beam(x,y,u,v)
    local length = abs(u-x)+abs(v-y)
    if length==0 then return end
    ui.rayCount = ui.rayCount+1
    local r = ui.rays[ui.rayCount]
    if not r then
        r = image(ui.field,"ARTWORK",-2)
        ui.rays[ui.rayCount] = r
    end
    local vertical = x==u
    glyph(r,10,vertical)
    r:SetSize(vertical and 20 or length+.4,vertical and length+.4 or 20)
    point(r,ui.field,(x+u)/2,(y+v)/2)
    r:Show()
    r.x,r.y,r.dx,r.dy,r.length=x,y,(u-x)/length,(v-y)/length,length
    ui.length = ui.length + length
end
local function path(s)
    local b, t = s.board, s.trace
    local x,y = outside(b,b.start,b.dir,-1)
    local gx,gy = outside(b,b.exit,b.goal,1)
    point(ui.sun,ui.field,x,y)
    point(ui.moon,ui.field,gx,gy)
    point(ui.burst,ui.field,gx,gy)
    glyph(ui.moon,t.solved and 6 or 5)
    local last = ui.rayCount
    ui.rayCount,ui.length=0,0
    wipe(ui.litMirrors)
    wipe(ui.rayOrder)
    wipe(ui.travel)
    wipe(ui.flashes)
    for _,i in ipairs(t.path) do
        if b.mirrors[i] then
            if not ui.litMirrors[i] then
                ui.rayOrder[#ui.rayOrder+1]=i
                ui.litMirrors[i]=#ui.rayOrder
            end
            local u,v=pos(b,i)
            beam(x,y,u,v)
            x,y=u,v
        elseif t.lit[i] and not ui.travel[i] then
            local u,v=pos(b,i)
            ui.travel[i]=ui.length+abs(x-u)+abs(y-v)
        end
    end
    local ex,ey = outside(b,t.path[#t.path],t.finish,1)
    if not t.gate then
        ex,ey=ex+dx[t.finish]*14,ey+dy[t.finish]*14
    end
    beam(x,y,ex,ey)
    for i=ui.rayCount+1,last do ui.rays[i]:Hide() end
    ui.spark:SetShown(not t.gate)
    point(ui.spark,ui.field,ex,ey)
end
local function previewMark(i)
    local mark=ui.preview[i]
    if mark then return mark end
    mark=stamp(ui.field,11,0,0,11,2,"OVERLAY")
    mark:SetVertexColor(.37,1,1)
    mark.wink=mark:CreateAnimationGroup()
    mark.fade=mark.wink:CreateAnimation("Alpha")
    mark.fade:SetFromAlpha(.12)
    mark.fade:SetToAlpha(1)
    mark.fade:SetDuration(.14)
    ui.preview[i]=mark
    return mark
end
local function forecast(button)
    clearForecast()
    if not session or session.trace.solved or (ui.guild and ui.guild:IsShown()) then return end
    local board,trace=session.board,session.trace
    for k,i in ipairs(trace.path) do
        if i==button.index then
            local x,y=pos(board,i)
            local stride=390/board.size
            local a,b=dx[trace.finish],dy[trace.finish]
            if trace.path[k+1] then
                local u,v=pos(board,trace.path[k+1])
                a,b=(u-x)/stride,(v-y)/stride
            end
            ui.aim=i
            a,b=floor(a+.5),floor(b+.5)
            local target=i
            local reach=.62
            for n=1,board.size do
                local nextCell=target-a-b*board.size
                if nextCell<1 or nextCell>board.size^2 or (a~=0 and floor((target-1)/board.size)~=floor((nextCell-1)/board.size)) then break end
                target=nextCell
                if board.mirrors[target] or board.cells:sub(target,target)=="*" then
                    reach=n-.38
                    break
                end
                reach=n+.52
            end
            ui.reach=target
            if target~=i and (board.mirrors[target] or board.cells:sub(target,target)=="*") then
                local size=stride*(board.mirrors[target] and 1.04 or .85)
                ui.destination:SetSize(size,size)
                point(ui.destination,ui.field,pos(board,target))
                ui.destination:Show()
            end
            local distance=(reach-.37)*stride
            local count=min(32,max(3,math.ceil(distance/11)))
            for n=1,count do
                local mark=previewMark(n)
                local dist=.37*stride+distance*n/count
                point(mark,ui.field,x-a*dist,y-b*dist)
                local size=n==count and 21 or 14
                mark:SetSize(size,size)
                mark:Show()
                if Games.Motion() then
                    mark.fade:SetStartDelay(.19*(n-1)/count)
                    mark.wink:Play()
                end
            end
            return
        end
    end
end
local function clearSelection()
    if ui.selected then
        ui.selected.halo:Hide()
        ui.selected=nil
        clearForecast()
    end
end
local function turn(cell,button)
    clearSelection()
    if button=="RightButton" then act(S.Undo) else act(S.Turn,cell.index) end
end
local function enter(button)
    clearSelection()
    if session and not session.trace.solved then
        button.halo:Show()
        forecast(button)
    end
end
local function leave(button)
    if ui.selected==button then return end
    button.halo:Hide()
    if ui.aim==button.index then clearForecast() end
end
local function transpose(i,n)
    return (i-1)%n*n+floor((i-1)/n)+1
end
local function keyPress(key)
    if key=="BACKSPACE" then act(S.Undo) return end
    if key=="SPACE" then act(S.Turn,ui.selected.index) return end
    local board=session.board
    local n=board.size
    local step=(key=="LEFT" or key=="UP") and -1 or 1
    local vertical=key=="UP" or key=="DOWN"
    local start
    for _,button in ipairs(ui.mirrors) do
        if button.halo:IsShown() then
            start=button.index
            button.halo:Hide()
        end
    end
    if key=="TAB" then
        local path=ui.rayOrder
        local dir=IsShiftKeyDown and IsShiftKeyDown() and -1 or 1
        local at=ui.litMirrors[start] or (dir==1 and 0 or 1)
        local cell=path[(at+dir-1)%#path+1]
        ui.selected=ui.mirrors[board.mirrors[cell]]
        ui.selected.halo:Show()
        forecast(ui.selected)
        return
    end
    if start and vertical then start=transpose(start,n) end
    local i=start or (step==1 and 0 or 1)
    for k=1,n*n do
        i=(i-1+step)%(n*n)+1
        local cell=vertical and transpose(i,n) or i
        local index=board.mirrors[cell]
        if index then
            ui.selected=ui.mirrors[index]
            ui.selected.halo:Show()
            forecast(ui.selected)
            return
        end
    end
end
local function wantsKey(key)
    if not session or session.trace.solved or not ui.field:IsMouseOver() or (ui.guild and ui.guild:IsShown()) then return false end
    if key=="TAB" then
        return #ui.rayOrder>0 and not (IsAltKeyDown and IsAltKeyDown()) and not (IsControlKeyDown and IsControlKeyDown())
    end
    return key=="LEFT" or key=="RIGHT" or key=="UP" or key=="DOWN"
        or (key=="SPACE" and ui.selected~=nil) or (key=="BACKSPACE" and #session.history>0)
end
local function mirror(k)
    local b=ui.mirrors[k]
    if b then return b end
    local f=ui.field
    b=CreateFrame("Button",nil,f)
    b.base=image(f,"ARTWORK",-4)
    b.lens=image(f,"ARTWORK",1)
    glyph(b.base,0)
    b.halo=image(f,"OVERLAY",1)
    glyph(b.halo,7)
    b:RegisterForClicks("LeftButtonUp","RightButtonUp")
    b:SetScript("OnClick",turn)
    b:SetScript("OnEnter",enter)
    b:SetScript("OnLeave",leave)
    ui.mirrors[k]=b
    return b
end
local function populate(s,shifted,old)
    local board=s.board
    if ui.board~=board or s.trace.solved then clearSelection() end
    local step=390/board.size
    local count=0
    for i=1,board.size^2 do
        local x,y=pos(board,i)
        local index=board.mirrors[i]
        if index then
            local b=mirror(index)
            local size=step*.95
            local back=floor(s.mask/2^(index-1))%2==1
            if b.index~=i or ui.board~=board then
                b.index=i
                point(b,ui.field,x,y)
                b:SetSize(size,size)
                point(b.base,ui.field,x,y)
                b.base:SetSize(size,size)
                point(b.halo,ui.field,x,y)
                b.halo:SetSize(size*1.08,size*1.08)
                point(b.lens,ui.field,x,y)
                b.lens:SetSize(size*.92,size*.92)
            end
            b:Show()
            b.base:Show()
            b.lens:Show()
            if ui.litMirrors[i] then
                b.lens:SetVertexColor(1,.85,.46)
                b.base:SetAlpha(1)
            else
                b.lens:SetVertexColor(.82,.93,1)
                b.base:SetAlpha(.69)
            end
            b:EnableMouse(not s.trace.solved)
            b.halo:SetShown(not s.trace.solved and (ui.selected==b or (not ui.selected and b:IsMouseOver())) or false)
            if b.halo:IsShown() then forecast(b) end
            local flipped = i==shifted and b.back~=back
            b.back=back
            local angle=back and math.pi/2 or 0
            if flipped then
                ui.spinning,ui.finalAngle=b.lens,angle
                ui.spin=back and -math.pi/2 or math.pi/2
                blade(b.lens,angle+ui.spin)
            else blade(b.lens,angle) end
        else
            count=count+1
            local t=ui.nodes[count]
            if not t then
                t=image(ui.field,"ARTWORK",2)
                ui.nodes[count]=t
            end
            local star = board.cells:sub(i,i)=="*"
            if star and old and not old.lit[i] and ui.travel[i] then
                t.arrival=ui.travel[i]
                ui.flashes[#ui.flashes+1]=t
            end
            glyph(t,star and (s.trace.lit[i] and 3 or 2) or 9)
            local size = star and step*.98 or 14
            t:SetSize(size,size)
            point(t,ui.field,x,y)
            t:Show()
        end
    end
    for i=count+1,#ui.nodes do ui.nodes[i]:Hide() end
    for i=board.nMirrors+1,#ui.mirrors do
        local b=ui.mirrors[i]
        b:Hide()
        b.base:Hide()
        b.lens:Hide()
        b.halo:Hide()
    end
    ui.board=board
    ui.ring:SetShown(s.hint~=nil)
    if s.hint then
        ui.ring:SetSize(step,step)
        point(ui.ring,ui.field,pos(board,s.hint))
    end
end
local function resultLine(s)
    local t=s.totals
    if s.perfect==3 then return "Perfect run" end
    if t.hints==0 then return "Solved without hints" end
    return t.hints==1 and "Solved with 1 hint" or Addon.Tr("Solved with %d hints"):format(t.hints)
end
local submitDaily, refreshRanks, toggleRanks, postResult, share = Games.DailyRanks("GLS","starglass",
    function() return ui end, function() return session end, S.Result)
local function panel(s)
    local p=ui.side
    local t=s.trace
    local done=s.completed==3
    p.mode:SetText(s.practice and Addon.Tr("PRACTICE").."  #"..s.number or Addon.Tr("Daily #%d"):format(s.number))
    p.title:SetText(done and (s.practice and "Practice complete" or "Daily complete") or names[s.stage])
    for i,b in ipairs(p.steps) do
        local complete=i<=s.completed
        glyph(b,complete and 13 or 12)
        b:SetAlpha(i>s.stage and .55 or 1)
        b.pip:SetShown(not complete and i==s.stage)
    end
    local status
    if done then status=resultLine(s)
    elseif t.solved then status=s.moves==s.board.par and s.hints==0 and "Perfect alignment" or "Stage complete"
    elseif s.hint then status="Turn the highlighted mirror"
    elseif t.gate then status="The beam missed a star"
    elseif t.count==t.total then status="Now reach the moon"
    else status="Light every star and reach the moon" end
    p.status:SetText(status)
    p.status:SetTone((t.solved or s.hint) and gold or t.count==t.total and ice or milk)
    for i=1,max(#p.targets,t.total+1) do
        local token=p.targets[i]
        if done or i>t.total+1 then
            if token then token:Hide() end
        else
            local moon=i>t.total
            if not token then
                token=stamp(p,2,0,0,29,1)
                p.targets[i]=token
            end
            glyph(token,moon and (t.gate and 6 or 5) or (i<=t.count and 3 or 2))
            token:SetAlpha((moon and t.gate or i<=t.count) and 1 or .74)
            point(token,p,141+(i-(t.total+2)/2)*33,296)
            token:Show()
        end
    end
    p.note:SetText(done and (s.practice and "Practice" or ("Best streak   "..s.best)) or t.solved and (s.hints==0 and "No hints used" or s.hints==1 and "1 hint used" or s.hints.." hints used") or #s.history>0 and "Right-click a mirror to undo" or "Click a mirror to turn it")
    p.stats[1]:SetText(done and s.perfect.."/3" or t.count.."/"..t.total)
    p.stats[2]:SetText(done and s.totals.moves or s.moves)
    p.stats[3]:SetText(done and s.totals.par or s.board.par)
    p.stats[1].label:SetText(done and "Perfect" or "Stars")
    p.undo:SetShown(not t.solved)
    p.reset:SetShown(not t.solved)
    p.hint:SetShown(not t.solved)
    local visible=not (ui.guild and ui.guild:IsShown())
    p.undo:SetEnabled(visible and #s.history>0)
    p.reset:SetEnabled(visible and s.mask~=s.board.initial)
    p.hint:SetEnabled(visible and not s.hint)
    p.next:SetShown(t.solved)
    if t.solved then
        p.next:SetLabel(done and (s.practice and "New practice" or "Share to guild") or "Next stage")
    end
    p.next:SetEnabled((visible or done) and (not done or s.practice or (IsInGuild and IsInGuild())) or false)
    p.next.tip = done and not s.practice and "Share to guild" or nil
    p.next.tipBody = p.next.tip and ((IsInGuild and IsInGuild()) and S.Result() or "Requires a guild.") or nil
    share.sync()
    p.switch:SetLabel(s.practice and "Back to daily" or "Practice")
    p.streak:SetText((s.practice or s.streak==0) and ("Stage "..s.stage.." of 3") or ("Streak   "..s.streak..(s.streak==1 and " day" or " days")))
end
local function movement(s)
    ui.age,ui.victory=0,s.trace.solved
    point(ui.flare,ui.field,ui.rays[1].x,ui.rays[1].y)
    ui.flare:Show()
    loop:Start()
end
show=function(animate,cell,old)
    clear()
    animate=animate and Games.Motion()
    session=S.Current()
    path(session)
    populate(session,animate and cell,animate and old)
    toggleRanks(false)
    panel(session)
    submitDaily(session)
    if animate then movement(session) end
end
act=function(fn,cell)
    if ui.guild and ui.guild:IsShown() and fn~=S.Practice and fn~=S.Daily then
        show(false)
        return
    end
    local s=S.Current()
    if s~=session then show(true);return end
    local old=s.trace
    if not fn(cell) then return end
    local updated=S.Current()
    local t=updated.trace
    local hint=fn==S.GetHint
    show(not hint,cell,updated==s and old or nil)
    if t.solved and not old.solved then
        Games.Glint(ui.side.steps[updated.completed], "gold", 39, true)
        sound.Play(updated.completed==3 and "glass-dawn" or "glass-chord")
    elseif t.count>old.count and updated==s then
        Games.Glint(ui.side.stats[1], "mint", 35)
        sound.Play(t.count==t.total and "arc-glass" or "glass-light")
    elseif not hint then sound.Play("glass-turn") end
end
local function stopTimer()
    if rollover then rollover:Cancel();rollover=nil end
end
schedule=function()
    stopTimer()
    if not ui:IsVisible() or not C_Timer.NewTimer then return end
    local _,left=Games.NextIn()
    rollover=C_Timer.NewTimer(max(1,left+.2),function()
        rollover=nil
        if ui:IsVisible() then show(false);schedule() end
    end)
end
local function buildPanel()
    local p=frame(ui,511,39,282,510)
    ui.side=p
    local art=image(p,"BACKGROUND",0,Games.Media.."glass-sky")
    art:SetAllPoints()
    p.mode=text(p,11,gold,141,20,252)
    p.title=text(p,22,milk,141,44,260)
    p.steps,p.targets={},{}
    rule(p,77,203,128,1)
    for i=1,3 do
        local x=141+(i-2)*64
        local t=stamp(p,12,x,204,31,1)
        t.pip=stamp(p,11,x,204,22,2)
        p.steps[i]=t
    end
    p.status=text(p,14,milk,141,237,270)
    p.note=text(p,13,quiet,141,262,266)
    local tray=p:CreateTexture(nil,"BACKGROUND",nil,1)
    tray:SetColorTexture(.23,.38,.64,.18)
    tray:SetPoint("TOPLEFT",20,-312)
    tray:SetSize(242,54)
    rule(p,20,312,242,1)
    p.stats={}
    for i,label in ipairs({"Stars","Moves","Par"}) do
        local x=141+(i-2)*82
        local num=text(p,20,i==1 and gold or milk,x,330,81)
        num.label=text(p,12,quiet,x,351,81,label)
        p.stats[i]=num
        if i<3 then rule(p,x+41,321,1,36) end
    end
    p.undo=button(p,20,375,76,"Undo",function()act(S.Undo)end)
    p.reset=button(p,103,375,76,"Reset",function()act(S.Reset)end)
    p.hint=button(p,186,375,76,"Hint",function()act(S.GetHint)end)
    p.next=button(p,20,375,242,"Next stage",function()
        if S.Current()~=session then show(true);return end
        if not session.practice and session.completed==3 then
            postResult()
        else act(S.Next) end
    end,"primary")
    p.next:RegisterForClicks("LeftButtonUp")
    p.ranks=button(p,20,415,242,"Guild leaderboard",function()
        if S.Current()~=session then show(false) end
        clear()
        toggleRanks(not (ui.guild and ui.guild:IsShown()))
        if ui.selected then forecast(ui.selected) end
        panel(session)
    end)
    p.streak=text(p,13,ice,77,471,126)
    p.switch=button(p,142,455,120,"Practice",function()
        act(session.practice and S.Daily or S.Practice)
    end)
end
local function build()
    ui=Kit.Window("FojjiCoreStarglass","Starglass",794,550)
    sound.frame=ui
    Games.Window(ui,"starglass")
    Games.HeaderTools(ui,{sound=sound,share=share,help={
        "Light every star with one beam from the sun to the moon.",
        "Click a mirror to turn it. Right-click a mirror to undo.",
        "Over the board, use arrows to select, Space to turn and Backspace to undo.",
        "Tab follows the beam from mirror to mirror and Shift-Tab goes back.",
        "Hover over a lit mirror to see which way the next turn will send the light.",
        "Par is the fewest turns. Undo and Reset count each mirror turned.",
        "Finish at par without hints for a perfect stage.",
        "Solve all three stages for a streak. A new set arrives at realm midnight.",
        "Practice has separate puzzles and saves your daily progress."
    }})
    local f=frame(ui,1,39,510,510)
    ui.field=f
    local art=image(f,"BACKGROUND",0,Games.Media.."glass-field")
    art:SetAllPoints()
    ui.sun=stamp(f,4,0,0,51,3)
    ui.moon=stamp(f,5,0,0,51,3)
    ui.destination=image(f,"ARTWORK",4,Games.Media.."arc-pulse")
    ui.destination:SetVertexColor(.22,.95,1,.91)
    ui.destination:SetBlendMode("ADD")
    ui.destination:Hide()
    ui.ring=stamp(f,8,0,0,56,2,"OVERLAY")
    ui.burst=stamp(f,15,0,0,54,3,"OVERLAY")
    ui.spark=stamp(f,11,0,0,24,3)
    ui.flare=stamp(f,11,0,0,36,4,"OVERLAY")
    ui.nodes,ui.mirrors,ui.rays,ui.rayCount={},{},{},0
    ui.travel,ui.flashes,ui.preview,ui.litMirrors={},{},{},{}
    ui.rayOrder={}
    buildPanel()
    loop=Games.Loop(ui,tick)
    Games.Keys(ui,keyPress,nil,wantsKey)
    ui:HookScript("OnShow",function() show(true);schedule() end)
    ui:RegisterEvent("PLAYER_GUILD_UPDATE")
    ui:HookScript("OnEvent",function(_,event)
        if event=="PLAYER_GUILD_UPDATE" and ui:IsVisible() then
            panel(S.Current())
            refreshRanks()
        end
    end)
    ui:HookScript("OnHide",function() stopTimer();clearSelection();clear() end)
end
function S.Open(arg)
    if not ui then build() end
    if arg=="practice" then S.Practice()
    elseif arg=="daily" then S.Daily()
    elseif ui:IsShown() then ui:Hide();return
    else S.Daily() end
    if ui:IsShown() then show(true) else ui:Show() end
    if ui.Raise then ui:Raise() end
end
Games.Register({
    key="starglass",name="Starglass",category="daily",order=15,players="1",
    slash={"starglass","glass"},desc="Turn mirrors to light the stars. Three new puzzles each day.",
    open=S.Open,isOpen=function()return ui and ui:IsVisible() end,status=S.Status,
})
