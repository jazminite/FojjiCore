-- Icebound: three short sliding puzzles, identical for everyone on a realm.
local Games = FojjiCoreNS and FojjiCoreNS.Games
if not (Games and Games.IceLevel and Games.DailyRanks) then return end
local Kit, media = Games.Base.Kit, Games.Media .. "ice-"
local I = {}
-- Isolate test saves and scores from the new objectives, even on the same realm day.
local BANK = "tide1"
Games.Icebound = I
local sound = Games.Sound("icebound")
local floor, min, max, abs = math.floor, math.min, math.max, math.abs
local gold, ice, white, soft = {1,.81,.43}, {.39,.92,1}, {.97,.99,1}, {.69,.79,.88}
local dirs = {"U","L","R","D"}
local names = {U="up", L="left", R="right", D="down"}
local keys = {UP="U", LEFT="L", RIGHT="R", DOWN="D"}
local ui, s, b, motion, clock, practice, timer
local paint, load, schedule
local function store()
    FojjiCoreDB.icebound = FojjiCoreDB.icebound or {}
    return FojjiCoreDB.icebound
end
local function result()
    return ("Icebound #%d  ·  %d moves (Perfect %d)  ·  %d hints"):format(Games.IceNumber(s.day),s.totals.moves,s.totals.par,s.totals.hints)
end
local submit, refresh, ranks, post, share = Games.DailyRanks("ICE","icebound",function() return ui end,function() return s end,result,Games.IceNumber,BANK)
local function fresh(day,practice)
    return {day=day,bank=BANK,practice=practice,stage=1,completed=0,perfect=0,totals={moves=0,hints=0,par=0}}
end
-- X starts closed, O starts open. Gates only occupy through lanes,
-- so the end of a slide always leaves both kinds clear to switch.
local function slide(pos, mask, dir, tide)
    tide = tide or s.tide
    local step = b.step[dir]
    if not step then return pos,mask end
    -- Stage 2 only counts a landing. In stage 3, visit cells in travel
    -- order so a second key can unlock the chest later in the same slide.
    while true do
        if dir=="L" and pos%b.n==1 or dir=="R" and pos%b.n==0 then break end
        local j=pos+step
        if j<1 or j>b.n*b.n or b.map:sub(j,j)=="#" or b.gates[j]==tide then break end
        pos=j
        if not b.lamps then
            local bit=b.targets[j]
            if bit and (j~=b.chest or mask==3) and floor(mask/bit)%2==0 then mask=mask+bit end
        end
    end
    if b.lamps then
        local bit=b.targets[pos]
        if bit and floor(mask/bit)%2==0 then mask=mask+bit end
    end
    return pos,mask
end
-- At most 2 * 8 * 64 states. Search only when a hint is requested.
-- Keep gate timing separate from the move count, which includes undos.
local function route()
    local q, first, seen = {s.pos*16+s.tide*8+s.mask},{},{}
    seen[q[1]]=true
    local i=1
    while i<=#q do
        local node=q[i]
        local pos,tide=floor(node/16),floor(node/8)%2
        local nextTide=b.tidal and 1-tide or 0
        for j=1,4 do
            local p,m=slide(pos,node%8,dirs[j],tide)
            local k=p*16+nextTide*8+m
            if p~=pos and not seen[k] then
                local d=first[i] or dirs[j]
                if p==b.home and m==7 then return d end
                seen[k]=true
                q[#q+1]=k
                first[#q]=d
            end
        end
        i=i+1
    end
end
local sin, cos, pi = math.sin, math.cos, math.pi
local function xy(p)
    return 255+(((p-1)%b.n)-(b.n-1)/2)*b.stepSize,255+(floor((p-1)/b.n)-(b.n-1)/2)*b.stepSize
end
local function place(t,x,y)
    t:ClearAllPoints()
    t:SetPoint("CENTER",ui.field,"TOPLEFT",x,-y)
end
local function texture(p,layer,z,file)
    local t=p:CreateTexture(nil,layer,nil,z or 0)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) t:SetTexelSnappingBias(0) end
    if file then t:SetTexture(media..file,nil,nil,"TRILINEAR") end
    return t
end
local function sprite(p,layer,z,file)
    local t=texture(p,layer,z,file)
    t:Hide()
    return t
end
local function draw(t,x,y,size,h,alpha)
    t:SetSize(size,h or size)
    place(t,x,y)
    t:SetAlpha(alpha or 1)
    t:Show()
end
local function art(t,asset)
    if t.iceArt~=asset then
        t:SetTexture(media..asset,nil,nil,"TRILINEAR")
        t.iceArt=asset
    end
end
local function direction(i)
    if not i or i==s.pos then return end
    if (i-s.pos)%b.n==0 then return i>s.pos and "D" or "U" end
    if floor((i-1)/b.n)==floor((s.pos-1)/b.n) then return i>s.pos and "R" or "L" end
end
local function caught(mask)
    return mask%2+floor(mask/2)%2+floor(mask/4)%2
end
local function has(mask,bit) return floor(mask/bit)%2==1 end
local function solved() return s.completed==s.stage end
local function viewing() return ui.guild and ui.guild:IsShown() end
local function flash(t,x,y,sz,r,g,b1,a)
    t:SetVertexColor(r,g,b1)
    draw(t,x,y,sz,nil,a)
end
local angle={U=pi*.5,D=-pi*.5,R=0,L=pi}
local poses={U="up",D="down",R="dash",L="dash"}
local function hero(x,y,pose,flip,scale,tilt,lift)
    local f=ui.field
    local size=b.stepSize
    local artSize=(size-5)*scale
    art(f.hero,pose)
    if f.flip~=flip then
        f.flip=flip
        f.hero:SetTexCoord(flip and 1 or 0,flip and 0 or 1,0,1)
    end
    f.hero:SetRotation(tilt)
    draw(f.hero,x,y-3-lift,artSize)
    draw(f.shadow,x,y+size*.32,size*.88,size*.22,.95-lift*.017)
end
local function rest()
    local x,y=xy(s.pos)
    hero(x,y,solved() and "cheer" or "idle",b.left,1,0,0)
end
local function setFish(j,on)
    local t=ui.side.fish[j]
    t:SetVertexColor(1,1,1)
    t:SetDesaturated(not on)
    t:SetAlpha(on and 1 or .34)
    ui.side.glows[j]:SetShown(on)
end
local function beacon(lit)
    local f=ui.field
    local x,y=xy(b.home)
    local size=b.stepSize
    if s.pos==b.home then
        f.light:Hide()
        f.lantern:Hide()
        f.port:Hide()
        return
    end
    f.port:SetShown(lit)
    if lit then draw(f.port,x,y-1,size*.99) end
    local ly=y-3-size*.211
    flash(f.light,x,ly,size*(lit and .97 or .45),1,.72,.08,lit and 1 or .54)
    draw(f.lantern,x,ly,size*(lit and .56 or .23))
end
local function message(str,col)
    local t=ui.side.message
    t:SetTone(col or (b.combo and not solved() and gold or soft))
    t:SetText(str or ui.side.instructions or "")
end
-- Keep the destination visible even when crossing an objective en route.
local function exits(visible)
    local f=ui.field
    local x,y=xy(s.pos)
    for i,dir in ipairs(dirs) do
        local arrow=f.exits[i]
        if visible and not solved() and not viewing() and slide(s.pos,s.mask,dir)~=s.pos then
            local u,v=xy(s.pos+b.step[dir])
            draw(arrow,(x+u)*.5,(y+v)*.5,b.stepSize*.31,nil,.93)
        else arrow:Hide() end
    end
end
local function clearGuide()
    local f=ui.field
    if not f.guide then return end
    for i=1,f.count do f.arrows[i]:Hide() end
    if f.guide.first then
        for j=f.guide.first,f.guide.last do
            setFish(j,false)
            ui.side.rings[j]:Hide()
        end
    end
    f.count=0
    f.guide=nil
    f.mark:Hide()
    f.runner:Hide()
    f.ribbon:Hide()
    f.pool:Hide()
    f.spark:Hide()
    message()
end
local function guideStep(g,t)
    local f=ui.field
    local progress=min(1,t/g.life)
    if progress<1 then
        local d=g.start+g.length*progress
        draw(f.runner,g.x+g.dx*d,g.y+g.dy*d,28,nil,sin(pi*progress))
    else f.runner:Hide() end
    for i=1,f.count do
        local a=f.arrows[i]
        local k=max(0,min(1,(t-(a.mid/g.distance)*g.life+.08)/.17))
        local pulse=sin(k*pi)
        local d=a.mid-4*pulse
        draw(a,g.x+g.dx*d,g.y+g.dy*d,b.stepSize*(.34+pulse*.086),nil,.97+.03*pulse)
    end
    local q=sin(min(1,max(0,(t-g.life+.095)/.25))*pi)
    local z=g.width*(1+q*.135)
    draw(f.mark,g.tx,g.ty-1,z)
    if q>.01 then
        draw(f.spark,g.tx+z*.32,g.ty-z*.34,8+q*21,nil,q)
    else f.spark:Hide() end
end
local function preview(dir)
    local f=ui.field
    if f.guide and f.guide.dir==dir then return end
    clearGuide()
    if motion or solved() or viewing() or not ui:IsVisible() then return end
    if not dir then exits(true) message() return end
    message()
    local dest,mask=slide(s.pos,s.mask,dir)
    if dest==s.pos then
        exits(true)
        if b.gates[s.pos+b.step[dir]]==s.tide then
            message("Closed gate. Slide another way to open it.",gold)
        end
        return
    end
    local x,y=xy(s.pos)
    local tx,ty=xy(dest)
    local n=abs((dest-s.pos)/b.step[dir])
    local dist=n*b.stepSize
    local warm=s.tip==dir or (mask==7 and dest==b.home)
    local occupied=dest==b.home or (b.targets[dest] and not has(s.mask,b.targets[dest]))
    local g={dir=dir,x=x,y=y,tx=tx,ty=ty,dx=(tx-x)/dist,dy=(ty-y)/dist,
        width=b.stepSize*(occupied and .98 or .59),age=0}
    exits(false)
    f.guide=g
    -- Project only objectives earned by this move. The glow and chime wait for the pickup.
    if mask~=s.mask then
        g.first,g.last=caught(s.mask)+1,caught(mask)
        for j=g.first,g.last do
            local fish=ui.side.fish[j]
            fish:SetVertexColor(.43,.95,1)
            fish:SetAlpha(.87)
            ui.side.rings[j]:Show()
        end
    end
    local sz=b.stepSize
    g.start=sz*.3
    g.distance=dist
    g.length=dist-g.start-sz*(occupied and .18 or .14)
    g.life=.15+n*.04
    local middle=g.start+g.length*.5
    art(f.ribbon,warm and "sunpath" or "path")
    draw(f.ribbon,x+g.dx*middle,y+g.dy*middle,g.length,sz*.68)
    f.ribbon:SetRotation(angle[dir])
    f.count=0
    for i=1,max(1,n-1) do
        local pos=s.pos+i*b.step[dir]
        if n==1 or (pos~=b.home and (not b.targets[pos] or (not b.lamps and has(s.mask,b.targets[pos])))) then
            f.count=f.count+1
            local a=f.arrows[f.count] or sprite(f,"ARTWORK",2)
            f.arrows[f.count]=a
            a.mid=sz*(n==1 and .52 or i)
            art(a,warm and "clue" or "chevron")
            a:SetRotation(angle[dir])
        end
    end
    art(f.mark,occupied and "brackets" or warm and "goal" or "stop")
    flash(f.pool,tx,ty,b.stepSize*1.4,warm and 1 or .1,warm and .72 or .98,warm and .16 or 1,.95)
    local crosses=(b.home-s.pos)/b.step[dir]
    if dest==b.home then
        if mask==7 then message("Land here to finish.",gold)
        else message(b.lamps and "Light all three lanterns first." or b.chest and "Open the chest first." or "Catch all three fish first.",gold) end
    elseif g.first then
        local n=g.last-g.first+1
        if b.lamps then message("Light this lantern",gold)
        elseif b.chest then
            if mask==7 then message(n==3 and "Both keys and the treasure" or n==2 and "Key and treasure in one slide" or "Open the chest",gold)
            else message(n>1 and "Both keys in one slide" or "Pick up a key",ice) end
        else message(n.." fish on this slide",ice) end
    elseif crosses>0 and crosses<n and crosses==floor(crosses) then
        message("You'll slide past the lighthouse.",gold)
    elseif b.lamps then
        for i=1,n-1 do
            local bit=b.targets[s.pos+i*b.step[dir]]
            if bit and not has(s.mask,bit) then message("You'll slide past this lantern.",gold) break end
        end
    elseif b.chest and s.mask<3 then
        local d=(b.chest-s.pos)/b.step[dir]
        if d>0 and d<=n and d==floor(d) then message("The chest needs both keys.",gold) end
    end
    if Games.Motion() then
        guideStep(g,0)
        clock:Start()
    else
        g.age=1
        guideStep(g,1)
    end
end

-- All moving effects share one short-lived clock. Textures are reused even
-- during a multi-fish slide or when the next arrow arrives before landing.
local function burst(x,y,warm,count,speed)
    local f=ui.field
    for i=1,count do
        local id=f.cursor%32+1
        f.cursor=id
        local v=f.bits[id]
        if not v then
            v={t=sprite(f,"OVERLAY",5)}
            f.bits[id]=v
        end
        local a=2*pi*i/count+id*1.73
        local r=speed*(.6+(id%5)*.115)
        v.x,v.y,v.vx,v.vy=x,y,cos(a)*r,sin(a)*r*.8-r*.45
        v.age,v.life,v.size=0,(warm and .42 or .22)+.027*(id%6),speed*(.05+.016*(id%5))
        art(v.t,warm and "shine" or "flake")
    end
end
local function particles(dt)
    local any=false
    for _,v in ipairs(ui.field.bits) do
        if v.age<v.life then
            v.age=v.age+dt
            local t=v.age/v.life
            if t>=1 then v.t:Hide()
            else
                any=true
                local k=1-t*t
                local l=v.age
                local x,y=v.x+v.vx*l,v.y+v.vy*l+145*l*l
                if x>=6 and x<=504 and y>=7 and y<=503 then
                    draw(v.t,x,y,v.size*k,nil,k)
                    v.t:SetRotation(t*3)
                else v.t:Hide() end
            end
        end
    end
    return any
end
local function launch(i,j)
    local f=ui.field
    local x,y=xy(i)
    local v=f.flights[j]
    v.x,v.y,v.age=x,y,0
    v.tx,v.ty=510+155+(solved() and 0 or (j-2)*58),160
    v.duration=.27+(v.tx-x)*.00016
    if b.lamps then
        art(f.cells[i].object,"lit")
    else
        f.cells[i].object:Hide()
    end
    sound.Play(b.lamps and "ice-light" or b.chest and (j==3 and "ice-loot" or "ice-unlock") or "ice-catch"..j)
    burst(x,y-5,true,9,115)
    if j==3 and not solved() then beacon(true) end
end
local function flights(dt)
    local live=false
    for j,v in ipairs(ui.field.flights) do
        if v.age then
            local t=min(1,(v.age+dt)/v.duration)
            v.age=v.age+dt
            if t>=1 then
                v.age=nil
                v.fish:Hide() v.light:Hide()
                if not solved() then setFish(j,true) end
                if solved() and j==3 then
                    Games.Glint(ui.side.prize,"gold",68,true)
                    Games.Pop(ui.side.prize,1.22,.25)
                elseif not solved() then
                    Games.Glint(ui.side.fish[j],"gold",40,true)
                    Games.Pop(ui.side.fish[j],1.35,.19)
                end
            else
                live=true
                local u=t*t*(3-2*t)
                local rise=sin(t*pi)
                local x=v.x+(v.tx-v.x)*u
                local y=max(29,v.y+(v.ty-v.y)*u-rise*min(76,v.y*.66))
                local z=35+(1-u)*10+rise*10
                flash(v.light,x,y,z*1.8,1,.84,.28,1)
                draw(v.fish,x,y,z)
                v.fish:SetRotation(.46*sin(2*t*pi))
            end
        end
    end
    return live
end
local function clearEffects()
    local f=ui.field
    clearGuide()
    for _,v in ipairs(f.bits) do v.age=v.life v.t:Hide() end
    for _,v in ipairs(f.flights) do v.age=nil v.fish:Hide() v.light:Hide() end
    f.wake:Hide() f.wave:Hide() f.rays:Hide() f.twinkle:Hide()
    f.landing=nil
    f.blink=nil
    f.bump=nil
    f.hover=nil
end
local function stop()
    clock:Stop()
    motion=nil
    clearEffects()
end
local function idle()
    local f=ui.field
    if not ui:IsVisible() or not f:IsVisible() or solved() or not Games.Motion() then return end
    if not motion and not f.landing and not f.bump and not solved() then
        f.blink=0
        clock:Start()
    end
    f.alarm=C_Timer.NewTimer(3.8,idle)
end
local function snooze()
    local f=ui.field
    if f.alarm then f.alarm:Cancel() f.alarm=nil end
end
local function wake()
    snooze()
    if Games.Motion() and ui:IsVisible() and not viewing() and not solved() then
        ui.field.alarm=C_Timer.NewTimer(3.2,idle)
    end
end

local function setup()
    stop()
    local n,map,par=Games.IceLevel(s.day,s.stage,s.set)
    b={n=n,map=map,par=par,step={U=-n,D=n,L=-1,R=1},targets={},gates={},tidal=s.stage>1,stepSize=floor(470/n),lamps=s.stage==2}
    local weight=1
    for i=1,n*n do
        local k=map:sub(i,i)
        if k=="F" then b.targets[i]=weight weight=weight*2
        elseif k=="C" then b.chest=i b.targets[i]=4
        elseif k=="X" then b.gates[i]=0
        elseif k=="O" then b.gates[i]=1
        elseif k=="P" then b.start=i
        elseif k=="H" then b.home=i end
    end
    if not s.pos then
        s.pos,s.mask,s.tide,s.moves,s.hints,s.history,s.tip=b.start,0,0,0,0,{},nil
    end
    ranks(false)
    paint()
    wake()
end
local function current()
    if s.practice or s.day==Games.Today() then return true end
    load(false)
    return false
end
local function land(dir,win,fish)
    local f=ui.field
    f.landing={age=0,win=win,fish=fish,dir=dir}
    local x,y=xy(s.pos)
    burst(x,y+b.stepSize*.2,win,win and 24 or 9,win and 178 or 98)
    if win then
        snooze()
        if not f.flights[3].age then
            Games.Glint(ui.side.prize,"gold",68,true)
            Games.Pop(ui.side.prize,1.22,.25)
        end
    end
    clock:Start()
end
local function settle(a)
    local f=ui.field
    motion=nil
    f.wake:Hide()
    if not current() then return end
    paint()
    local win=solved()
    if win then
        sound.Play(s.completed==3 and "ice-clear" or "ice-home")
        Games.Notify("icebound")
    elseif not Games.Motion() and s.lastCatch then
        sound.Play(b.lamps and "ice-light" or b.chest and (s.mask==7 and "ice-loot" or "ice-unlock") or "ice-catch"..caught(s.mask))
    elseif not s.lastCatch then sound.Play("ice-land") end
    if Games.Motion() and a then
        land(a.dir,win,s.lastCatch)
        if a.queue and not win then I.Move(a.queue) end
    end
end
local function landing(v,dt)
    local f=ui.field
    v.age=v.age+dt
    local t=v.age
    local x,y=xy(s.pos)
    if b.tidal and t-dt<.18 then
        local pulse=sin(pi*min(1,t/.18))
        local size=b.stepSize*.95
        for i,phase in pairs(b.gates) do
            local height=size*(1+(phase==s.tide and .075 or -.09)*pulse)
            f.cells[i].object:SetSize(size,height)
        end
    end
    if t<.28 then
        local r=t/.28
        draw(f.wave,x,y+b.stepSize*.18,b.stepSize*(.53+r),b.stepSize*(.31+r*.68),1-r*r)
    else f.wave:Hide() end
    if v.win then
        if t<1.05 then
            local z=min(1,t/.32)
            draw(f.rays,x,y,b.stepSize*(1+z*1.25),nil,min(1,(1.05-t)*2))
            f.rays:SetRotation(t*.85)
        else f.rays:Hide() end
        if t<.5 then
            local q=sin(t*2*pi)
            hero(x,y,"cheer",false,1+.12*q,cos(t*4*pi)*.11*q,q*14)
        else rest() end
    elseif t<.225 then
        local q=sin(pi*t/.225)
        local side=v.dir=="R" and 1 or v.dir=="L" and -1 or 0
        hero(x,y,v.fish and "cheer" or t<.05 and "blink" or "idle",b.left,
            1+.06*q,q*side*.14,q*(v.fish and 8 or 3))
    elseif t<.3 then rest() end
    if t>=(v.win and 1.05 or .3) then
        f.landing=nil
        rest()
    end
end
local function travel(a,dt)
    local f=ui.field
    a.age=a.age+dt
    local r=min(1,a.age/a.duration)
    if r<.13 then
        local k=sin(r/.13*pi)
        hero(a.x-a.dx*3*k,a.y-a.dy*3*k,"blink",b.left,1-k*.085,.09*a.dx*k,0)
        return
    end
    -- A short push-off, a constant-speed glide, and a cushioned stop.
    local t=(r-.13)/.87
    local u=t-sin(2*pi*t)*.088
    local x,y=a.x+u*(a.tx-a.x),a.y+u*(a.ty-a.y)
    local lift=sin(t*pi)
    local z=b.stepSize
    local length=min(u*a.distance,z*1.72)
    if length>2 then
        local half=length*.5
        draw(f.wake,x-a.dx*half,y-a.dy*half+4,length,z*.56,min(1,lift*2))
    end
    hero(x,y,poses[a.dir],a.dir=="L",1+.055*lift,.09*sin(t*pi*2),4*lift)
    if u*a.distance>=a.spray then
        burst(x-a.dx*z*.27,y-a.dy*z*.27+8,false,3,76)
        a.spray=u*a.distance+z*.48
    end
    while a.next<=a.steps and u*a.steps+.15>=a.next do
        local p=a.origin+a.next*b.step[a.dir]
        local bit=b.targets[p]
        if bit and has(s.mask,bit) and not has(a.before,bit) then
            a.total=a.total+1
            launch(p,a.total)
        end
        a.next=a.next+1
    end
    if r>=1 then settle(a) end
end
local function tick(dt)
    local f=ui.field
    if not Games.Motion() then
        snooze()
        stop()
        paint()
        return
    end
    if motion then travel(motion,dt)
    elseif f.landing then landing(f.landing,dt)
    elseif f.bump then
        local a=f.bump
        a.t=a.t+dt
        local x,y=xy(s.pos)
        if a.t<.14 then
            local v=sin(pi*a.t/.14)
            hero(x+a.dx*v*4,y+a.dy*v*4,"blink",b.left,1-.06*v,0,0)
        else f.bump=nil rest() end
    elseif f.blink then
        f.blink=f.blink+dt
        local x,y=xy(s.pos)
        if f.blink<.11 then hero(x,y,"blink",b.left,1,0,0) else rest() end
        if f.blink<.58 then
            local q=sin(f.blink/.58*pi)
            local i=s.mask==7 and b.home
            if not i then
                for j,bit in pairs(b.targets) do
                    if not has(s.mask,bit) and (j~=b.chest or s.mask==3) and (not i or j<i) then i=j end
                end
            end
            if i and i~=s.pos then
                x,y=xy(i)
                draw(f.twinkle,x+(i==b.home and 0 or .21*b.stepSize),y-.22*b.stepSize,24*q+.1,nil,q)
                f.twinkle:SetRotation(f.blink*2)
            end
        else f.blink=nil f.twinkle:Hide() end
    end
    local g=f.guide
    local anim=g and g.age<.62
    if anim then g.age=g.age+dt guideStep(g,g.age) end
    local pending=flights(dt)
    local sparks=particles(dt)
    if not (pending or anim or sparks or motion or f.landing or f.bump or f.blink) then clock:Stop() end
end
function I.Move(dir,keyboard)
    if not dir or not b.step[dir] or not ui:IsVisible() or not current() or solved() or viewing() then return end
    if motion then
        if keyboard and motion.duration-motion.age<.11 then motion.queue=dir end
        return
    end
    local p,m=slide(s.pos,s.mask,dir)
    local f=ui.field
    if p==s.pos then
        if keyboard and not s.tip then preview(dir) end
        if Games.Motion() and not f.landing and not f.bump then
            f.twinkle:Hide()
            f.blink=nil
            f.bump={t=0,dx=dir=="R" and 1 or dir=="L" and -1 or 0,dy=dir=="U" and -1 or dir=="D" and 1 or 0}
            clock:Start()
        end
        return
    end
    clearGuide()
    exits(false)
    f.hover=nil
    if f.landing and b.tidal then
        local size=b.stepSize*.95
        for i in pairs(b.gates) do f.cells[i].object:SetSize(size,size) end
    end
    f.landing=nil f.bump=nil f.blink=nil
    f.wave:Hide() f.twinkle:Hide()
    local x,y=xy(s.pos)
    local tx,ty=xy(p)
    local dist=abs(x-tx)+abs(y-ty)
    local h=s.history
    local origin,before=s.pos,s.mask
    if #h>=48 then table.remove(h,1) end
    h[#h+1]=origin*16+s.tide*8+before
    if b.tidal then s.tide=1-s.tide end
    local gained=caught(m)-caught(before)
    b.combo=nil
    if gained>=2 then
        if not b.chest then b.combo=gained==3 and "All three fish in one slide!" or "Double catch!"
        elseif m==7 then b.combo=gained==3 and "Both keys and the treasure!" or "Key and treasure in one slide!"
        else b.combo="Both keys in one slide!" end
    end
    s.lastCatch=m~=before
    s.pos,s.mask,s.moves,s.tip=p,m,min(1000000,s.moves+1),nil
    if m==7 and p==b.home then
        s.completed=s.stage
        s.splits=s.splits or {}
        s.splits[s.stage]=s.moves.." / "..b.par
        local t=s.totals
        t.moves,t.hints,t.par=t.moves+s.moves,t.hints+s.hints,t.par+b.par
        if s.moves==b.par and s.hints==0 then s.perfect=s.perfect+1 end
        if s.stage==3 and not s.practice then
            local d=store()
            if d.last~=s.day then
                d.streak=(d.last==s.day-1 and d.streak or 0)+1
                d.last=s.day
            end
            d.best=max(d.best or 0,d.streak)
            submit(s)
        end
    end
    if dir=="L" or dir=="R" then b.left=dir=="L" end
    if not Games.Motion() then stop() settle() return end
    ui.side.undo:SetEnabled(not solved())
    motion={age=0,x=x,y=y,tx=tx,ty=ty,dx=(tx-x)/dist,dy=(ty-y)/dist,
        duration=.175+dist*.00054,distance=dist,steps=dist/b.stepSize,
        dir=dir,origin=origin,before=before,total=caught(before),next=1,spray=1}
    f.wake:SetRotation(angle[dir])
    sound.Play("ice-slide")
    clock:Start()
end

local function action(cmd)
    if (motion and cmd~="undo") or not current() then return end
    if ui.guild and ui.guild:IsShown() and (cmd~="next" or s.completed~=3) then
        ranks(false)
        return
    end
    if cmd=="next" then
        if s.completed~=s.stage then return end
        if s.completed==3 then
            if s.practice then practice=nil load(true) else post() end
        else
            s.stage=s.stage+1
            s.pos=nil
            setup()
        end
        return
    end
    if s.completed==s.stage then return end
    if cmd=="undo" and #s.history==0 then return end
    stop()
    b.combo=nil
    if cmd=="undo" then
        local k=table.remove(s.history)
        s.pos,s.mask,s.tide,s.tip=floor(k/16),k%8,floor(k/8)%2,nil
        sound.Play("ice-undo")
    elseif cmd=="reset" then
        s.pos,s.mask,s.tide,s.tip,s.history=b.start,0,0,nil,{}
        sound.Play("ice-undo")
    elseif cmd=="hint" and not s.tip then
        s.tip=route()
        if s.tip then s.hints=min(1000000,s.hints+1) end
    end
    paint()
end
local function cell(i)
    local f=ui.field
    local t=CreateFrame("Button",nil,f)
    t.tile=texture(f,"BACKGROUND",1)
    t.object=texture(f,"ARTWORK",0)
    t:RegisterForClicks("LeftButtonUp","RightButtonUp")
    t:SetScript("OnClick",function(_,button)
        if button=="RightButton" then
            if not viewing() then action("undo") end
        else I.Move(direction(i)) end
    end)
    t:SetScript("OnEnter",function()
        f.hover=i
        if not motion then preview(direction(i) or s.tip) end
    end)
    t:SetScript("OnLeave",function()
        if f.hover==i then
            f.hover=nil
            if not motion then preview(s.tip) end
        end
    end)
    f.cells[i]=t
    return t
end
local stages={"Seal Bay","Lantern Sound","Treasure Strait"}
local tasks={"Catch all three fish","Stop on each lantern","Collect both keys"}
local advice={
    "Click in a straight line or use arrow keys.\nRocks and edges stop your slide.",
    "Land on a lantern to light it.\nGates switch after each slide.",
    "Pick up both keys, then cross the chest.\nGates switch after each slide."
}
local tints={{1,1,1},{.81,.73,1},{.63,1,.90}}
local skies={{1,1,1},{.83,.72,1},{.69,1,.89}}
-- Lay out terrain once per board. Only the fish, port and skater change
-- during play. In particular, never hide the button under the pointer.
local function terrain()
    local f=ui.field
    local step=b.stepSize
    local rand=Games.Rng((s.set or s.day)*37+s.stage*139)
    ui.sky:SetVertexColor(unpack(skies[s.stage]))
    for j=1,3 do
        local icon=b.lamps and "lit" or b.chest and (j==3 and "chest" or "key") or "fish"
        art(ui.side.fish[j],icon)
        local flying=f.flights[j].fish
        art(flying,icon)
        if icon=="fish" then flying:SetTexCoord(1,0,0,1) else flying:SetTexCoord(0,1,0,1) end
    end
    for i=1,max(#f.cells,b.n*b.n) do
        local t=f.cells[i] or cell(i)
        if i>b.n*b.n then
            t:Hide() t.tile:Hide() t.object:Hide()
        else
            local x,y=xy(i)
            t:SetSize(step,step) place(t,x,y) t:Show()
            art(t.tile,"floe"..rand(1,4))
            t.tile:SetVertexColor(unpack(tints[s.stage]))
            draw(t.tile,x,y,step)
            t.object:SetVertexColor(1,1,1)
            local kind=b.map:sub(i,i)
            if kind=="#" then
                art(t.object,"crag"..rand(1,2))
                draw(t.object,x,y-3,step-1)
            elseif kind=="F" or kind=="C" then
                art(t.object,b.lamps and "lamp" or kind=="C" and "chest" or b.chest and "key" or "fish")
                draw(t.object,x,y-3,floor(step*(kind=="C" and .92 or .77)))
            elseif kind=="H" then
                art(t.object,"port")
            else t.object:Hide() end
        end
    end
    b.ready=true
end
paint=function()
    local f,p=ui.field,ui.side
    clearGuide()
    if not b.ready then terrain() end
    for i,phase in pairs(b.gates) do
        local t=f.cells[i].object
        local x,y=xy(i)
        art(t,phase==s.tide and "shut" or "open")
        draw(t,x,y-1,b.stepSize*.95)
    end
    local done,won=s.completed==3,solved()
    local best=s.moves==b.par and s.hints==0
    for i,bit in pairs(b.targets) do
        local t=f.cells[i].object
        local on=has(s.mask,bit)
        if b.lamps or (i==b.chest and not on) then
            local x,y=xy(i)
            local step=b.stepSize
            if b.lamps then art(t,on and "lit" or "lamp") end
            if i==s.pos then draw(t,x-step*.34,y-step*.3,step*.46)
            else draw(t,x,y-3,step*(b.lamps and .84 or .92)) end
        else
            t:SetShown(not on)
        end
    end
    if b.chest then
        local ready=s.mask==3
        local tx,ty=xy(b.chest)
        if ready then draw(f.treasure,tx,ty,b.stepSize*1.5) else f.treasure:Hide() end
    else f.treasure:Hide() end
    local x,y=xy(b.home)
    local port=f.cells[b.home].object
    if s.pos==b.home then
        if won then port:Hide()
        else draw(port,x-b.stepSize*.35,y-b.stepSize*.31,b.stepSize*.48) end
    else draw(port,x,y-3,b.stepSize-1) end
    beacon(s.mask==7)
    rest()
    p.mode:SetText(s.practice and "PRACTICE" or "DAILY   #"..Games.IceNumber(s.day))
    p.title:SetText(done and (s.practice and "Practice complete" or "Daily complete") or stages[s.stage])
    for j=1,3 do
        local a=p.steps[j]
        if j<=s.completed then a:SetColorTexture(unpack(gold))
        elseif j==s.stage then a:SetColorTexture(unpack(ice))
        else a:SetColorTexture(.18,.31,.41) end
        p.sockets[j]:SetShown(not won)
        p.fish[j]:SetShown(not won)
        setFish(j,not won and j<=caught(s.mask) and not f.flights[j].age)
    end
    p.stage:SetText(done and s.perfect.." / 3 perfect" or "Stage  "..s.stage.." / 3")
    p.values[1]:SetText(done and s.totals.moves or s.moves)
    p.values[2]:SetText(done and s.totals.par or b.par)
    p.values[3]:SetText(done and s.totals.hints or s.hints)
    p.prize:SetShown(won)
    p.prizeLight:SetShown(won)
    p.note:SetTone((won or s.tip or s.mask==7) and gold or white)
    p.note:SetText(done and (s.perfect==3 and "Perfect run" or "All harbours reached")
        or won and (best and "Perfect crossing" or "Safe in the harbour")
        or s.tip and FojjiCoreNS.Tr("Slide "..names[s.tip]) or s.mask==7 and "Stop at the lighthouse" or b.chest and s.mask==3 and "Slide over the chest" or tasks[s.stage])
    p.instructions=done and ("Moves / Perfect by stage\n"..table.concat(s.splits,"      "))
        or won and ("Next stop  ·  "..(stages[s.stage+1] or ""))
        or b.combo
        or s.mask==7 and (b.tidal and "Gates switch after each slide." or "Sliding past the lighthouse won't count.")
        or b.chest and s.mask==3 and "Both keys collected. The chest is unlocked."
        or advice[s.stage]
    message()
    local visible=not viewing()
    p.undo:SetEnabled(visible and #s.history>0)
    p.reset:SetEnabled(visible and #s.history>0)
    p.hint:SetEnabled(visible and not s.tip)
    p.undo:SetShown(not won) p.hint:SetShown(not won) p.reset:SetShown(not won)
    p.next:SetShown(won)
    p.next:SetEnabled((visible or done) and (not done or s.practice or (IsInGuild and IsInGuild())) or false)
    p.next:SetLabel(done and (s.practice and "New practice set" or "Share to guild") or "Next stage")
    share.sync()
    p.switch:SetLabel(s.practice and "Back to daily" or "Practice")
    local d=store()
    p.streak:SetText("Streak   "..((d.last or -2)>=Games.Today()-1 and d.streak or 0))
    if won or not visible then exits(false) else preview(s.tip or direction(f.hover)) end
end

load=function(isPractice)
    local d,day=store(),Games.Today()
    if not d.daily or d.daily.day~=day or d.daily.bank~=BANK then d.daily=fresh(day,false) end
    if isPractice and not practice then
        d.round=(d.round or 0)%Games.IcePracticeCount+1
        practice=fresh(day,true)
        practice.set=d.round
    end
    s=isPractice and practice or d.daily
    setup()
    submit(s)
end
schedule=function()
    if timer then timer:Cancel() end
    local _,left=Games.NextIn()
    timer=C_Timer.NewTimer(max(1,left+.3),function()
        if ui:IsVisible() then load(s.practice) schedule() end
    end)
end
local function build()
    ui=Kit.Window("FojjiCoreIcebound","Icebound",832,550)
    Games.Window(ui,"icebound")
    sound.frame=ui
    Games.HeaderTools(ui,{sound=sound,share=share,help={
        "Use the arrow keys or click a square in the same row or column.",
        "Catch three fish, then stop at the lighthouse.",
        "In Lantern Sound, stop on each lantern to light it.",
        "Closed gates stop you. Open gates let you through. They swap after each slide.",
        "In Treasure Strait, collect two keys before crossing the chest.",
        "Finish each stage at the lighthouse. Blue rings preview pickups.",
        "Right-click the ice or press Backspace to undo. Undo and Reset keep your move count.",
        "Hints show the shortest route from here.",
        "Perfect is the fewest moves possible. Match it without hints to earn a perfect stage.",
        "Finish all three for a streak. New stages at realm midnight."
    }})
    local bg=texture(ui,"ARTWORK")
    ui.sky=bg
    bg:SetPoint("TOPLEFT",1,-39) bg:SetSize(830,510) bg:SetTexture(media.."world",nil,nil,"TRILINEAR")
    local f=CreateFrame("Frame",nil,ui)
    f:SetPoint("TOPLEFT",1,-39) f:SetSize(510,510)
    ui.field=f
    if f.SetClipsChildren then f:SetClipsChildren(true) end
    f.cells,f.arrows,f.flights,f.bits={},{},{},{}
    f.count,f.cursor=0,0
    f.exits={}
    for i,dir in ipairs(dirs) do
        local arrow=sprite(f,"ARTWORK",3,"chevron")
        arrow:SetRotation(angle[dir])
        f.exits[i]=arrow
    end
    f.ribbon=sprite(f,"BORDER",0)
    f.runner=sprite(f,"ARTWORK",4,"shine")
    f.pool=sprite(f,"BORDER",0,"halo")
    f.mark=sprite(f,"ARTWORK",1)
    f.spark=sprite(f,"ARTWORK",3,"shine")
    f.shadow=sprite(f,"ARTWORK",4,"shadow")
    f.treasure=sprite(f,"BORDER",1,"halo")
    f.treasure:SetVertexColor(1,.78,.13,.92)
    f.port=sprite(f,"BORDER",1,"brackets")
    f.light=sprite(f,"ARTWORK",1,"halo")
    f.lantern=sprite(f,"ARTWORK",2,"shine")
    f.twinkle=sprite(f,"ARTWORK",3,"shine")
    f.wave=sprite(f,"ARTWORK",5,"wave")
    f.rays=sprite(f,"ARTWORK",5,"rays")
    f.wake=sprite(f,"ARTWORK",6,"wake")
    f.hero=sprite(f,"OVERLAY",3,"idle")

    local p=CreateFrame("Frame",nil,ui)
    ui.side=p
    p:SetPoint("TOPLEFT",511,-39) p:SetSize(320,510)
    local shade=texture(p,"BACKGROUND")
    shade:SetPoint("TOPLEFT",4,-13) shade:SetSize(303,109)
    shade:SetColorTexture(.011,.042,.09,.46)
    local bg2=texture(p,"BACKGROUND")
    bg2:SetPoint("TOPLEFT",4,-122) bg2:SetPoint("BOTTOMRIGHT",-13,14)
    bg2:SetColorTexture(.025,.076,.135,.91)
    local function label(sz,col,x,y,txt,w)
        local t=Kit.Text(p,sz,col,"CENTER") t:SetWidth(w or 282)
        t:SetPoint("CENTER",p,"TOPLEFT",x,-y) t:SetText(txt or "") return t
    end
    local function button(x,y,width,txt,func,kind)
        local bt=Kit.Button(p,txt,width,32,func,kind)
        bt:SetPoint("TOPLEFT",x,-y)
        return bt
    end
    p.mode=label(12,gold,155,32)
    p.title=label(25,white,155,59)
    p.stage=label(13,white,155,94)
    p.steps,p.values,p.fish,p.glows,p.sockets={},{},{},{},{}
    local function ornament(file,level,x,y,size)
        local t=texture(p,"ARTWORK",level,file)
        t:SetSize(size,size)
        t:SetPoint("CENTER",p,"TOPLEFT",x,-y)
        return t
    end
    p.rings={}
    p.prizeLight=ornament("halo",0,155,160,108)
    p.prizeLight:SetVertexColor(1,.62,.12,.72)
    p.prize=ornament("prize",1,155,160,54)
    local tray=texture(p,"BACKGROUND",2)
    tray:SetSize(260,56)
    tray:SetPoint("CENTER",p,"TOPLEFT",155,-248)
    tray:SetColorTexture(.23,.49,.65,.125)
    for j,word in ipairs({"Moves","Perfect","Hints"}) do
        local x=155+(j-2)*88
        local bar=texture(p,"BORDER")
        bar:SetSize(83,3) bar:SetPoint("CENTER",p,"TOPLEFT",x,-123) p.steps[j]=bar
        local slot=155+(j-2)*58
        p.sockets[j]=ornament("socket",0,slot,160,54)
        p.glows[j]=ornament("halo",1,slot,160,62)
        p.glows[j]:SetVertexColor(1,.66,.18,.8)
        p.fish[j]=ornament("fish",2,slot,160,42)
        local rim=texture(p,"ARTWORK",3)
        rim:SetTexture(Games.Media.."arc-pulse",nil,nil,"TRILINEAR")
        rim:SetSize(56,56)
        rim:SetPoint("CENTER",p,"TOPLEFT",slot,-160)
        rim:SetVertexColor(.3,.96,1,.97)
        rim:SetBlendMode("ADD")
        rim:Hide()
        p.rings[j]=rim
        p.values[j]=label(21,j==2 and ice or white,x,239,nil,82)
        label(12,soft,x,261,word,82)
        if j<3 then
            local div=texture(p,"BORDER")
            div:SetColorTexture(.36,.72,.87,.17)
            div:SetPoint("CENTER",p,"TOPLEFT",x+44,-248)
            div:SetSize(1,34)
        end
    end
    p.note=label(16,white,155,201)
    p.message=label(12,soft,155,306)
    p.message:SetHeight(42)
    p.message:SetWordWrap(true)
    local air=CreateFrame("Frame",nil,ui)
    air:SetAllPoints(f)
    air:SetFrameLevel(p:GetFrameLevel()+4)
    for i=1,3 do
        local fish=sprite(air,"ARTWORK",1,"fish")
        fish:SetTexCoord(1,0,0,1)
        f.flights[i]={fish=fish,light=sprite(air,"ARTWORK",0,"halo")}
    end

    p.undo=button(25,340,82,"Undo",function() action("undo") end)
    p.reset=button(114,340,82,"Reset",function() action("reset") end)
    p.hint=button(203,340,82,"Hint",function() action("hint") end)
    p.reset.tip,p.reset.tipBody="Start over","Your move and hint counts stay the same."
    p.undo.tip,p.undo.tipBody="Go back one slide","Right-click the ice or press Backspace. Your move count stays the same."
    p.hint.tip,p.hint.tipBody="Show the next move","A hint rules out a perfect score for this stage."
    p.next=button(25,340,260,"Next stage",function() action("next") end,"primary")
    p.next:RegisterForClicks("LeftButtonUp")
    p.ranks=button(25,381,260,"Guild leaderboard",function()
        if not motion and current() then
            local on=not (ui.guild and ui.guild:IsShown())
            stop()
            ranks(on)
            paint()
            wake()
        end
    end)
    p.streak=label(13,ice,85,453,nil,118)
    p.switch=button(155,437,130,"Practice",function() load(not s.practice) end)
    clock=Games.Loop(ui,tick)
    f._stop=function()
        snooze()
        stop()
        if ui:IsVisible() and s then paint() end
    end
    f._start=wake
    Games.WatchMotion(f)
    Games.Keys(ui,function(key)
        if key=="BACKSPACE" then action("undo") else I.Move(keys[key],true) end
    end,nil,function(key)
        return s and s.completed~=s.stage and not viewing()
            and (keys[key] or (key=="BACKSPACE" and #s.history>0))
    end)
    ui:HookScript("OnShow",function() load(false) schedule() end)
    ui:HookScript("OnHide",function() snooze() stop() if timer then timer:Cancel() timer=nil end end)
    ui:RegisterEvent("PLAYER_GUILD_UPDATE")
    ui:HookScript("OnEvent",function(_,event)
        if event=="PLAYER_GUILD_UPDATE" and ui:IsVisible() and current() and not motion then paint() refresh() end
    end)
end
function I.Open(arg)
    if not ui then build() end
    if ui:IsShown() and arg~="daily" and arg~="practice" then ui:Hide() return end
    ui:Show()
    if arg=="practice" or arg=="daily" then load(arg=="practice") end
    if ui.Raise then ui:Raise() end
end
Games.Register({key="icebound",name="Icebound",category="daily",order=16,players="1",
    slash={"icebound"},desc="Catch fish, light lanterns and unlock the treasure chest.",
    open=I.Open,isOpen=function() return ui and ui:IsVisible() end,icon=media.."penguin",
    status=function()
        local d=FojjiCoreDB and FojjiCoreDB.icebound
        local a=d and d.daily
        if a and a.bank==BANK and a.day==Games.Today() then
            if a.completed==3 then return {badge="done",stat=a.perfect.."/3 perfect"} end
            if a.moves>0 or a.stage>1 then return {badge="live",stat="Stage "..a.stage.." / 3"} end
        end
        return {badge="new"}
    end})
