local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
if not Games then return end
local P = {}
Games.EmberPool = P

local abs, min, max, sqrt, floor = math.abs, math.min, math.max, math.sqrt, math.floor
local cos, sin, rad = math.cos, math.sin, math.pi / 1800
local W, H, R, D, DT = 640, 288, 11, 22, 1/180
local pockets = { {0,0}, {320,-4}, {640,0}, {0,288}, {320,292}, {640,288} }
local colours = { 0, 1,2,1,1,3,2,1,2,2 }
P.colours, P.pockets = colours, pockets
local function put(g, i, x, y)
    g[i] = { x=x, y=y, vx=0, vy=0, id=i, side=colours[i] }
end

function P.Rack()
    local g = { turn=1, shots=0, run=0 }
    put(g,1,154,144)
    local i = 1
    for col=0,4 do
        local count = 3-abs(2-col)
        for row=1,count do
            i = i+1
            put(g,i,472+19.3*col,144+(row-(count+1)*0.5)*22.2)
        end
    end
    return g
end

function P.Left(g, side)
    local n=0
    for i=2,10 do if g[i].side==side and not g[i].out then n=n+1 end end
    return n
end
function P.Target(g)
    if P.Left(g,g.turn)==0 then return 3 end
    return g.turn
end
local function free(g,x,y)
    for i=2,10 do
        local b=g[i]
        if not b.out and (b.x-x)^2+(b.y-y)^2 < 23*23 then return false end
    end
    return true
end
local function respot(g)
    local c=g[1]
    c.out=nil
    for j=0,10 do
        local y=144+((j%2==1 and -1 or 1)*floor((j+1)/2)*24)
        for i=0,10 do
            local x=154+((i%2==1 and -1 or 1)*floor((i+1)/2)*24)
            if free(g,x,y) then c.x,c.y=x,y return end
        end
    end
end

local function collide(g,a,b)
    local dx,dy=b.x-a.x,b.y-a.y
    if abs(dx)>=D or abs(dy)>=D then return end
    local d2=dx*dx+dy*dy
    if d2>=484 then return end
    local d=sqrt(d2)
    if d<0.0001 then dx,dy,d=1,0,1 end
    dx,dy=dx/d,dy/d
    local push=(D-d)*0.5
    a.x,a.y=a.x-push*dx,a.y-push*dy
    b.x,b.y=b.x+push*dx,b.y+push*dy
    local j=((a.vx-b.vx)*dx+(a.vy-b.vy)*dy)*0.986
    if j<=0 then return end
    if a.id==1 and not g.first then g.first=b.side end
    a.vx,a.vy=a.vx-dx*j,a.vy-dy*j
    b.vx,b.vy=b.vx+dx*j,b.vy+dy*j
    if j>70 and g.sound==0 then g.sound=1 end
end
local function pocket(x,y)
    local edge=min(y,H-y)
    if edge>=19 then return false end
    return min(x,W-x)^2+edge*edge<=18.5^2 or (x-320)^2+(edge+4)^2<=18.5^2
end
P.Pocket=pocket
local function tick(g)
    local moving=false
    for i=1,10 do
        local b=g[i]
        if not b.out and (b.vx~=0 or b.vy~=0) then
            local x,y=b.x+b.vx*DT,b.y+b.vy*DT
            if pocket(x,y) then
                b.out=true
                if b.side==g.turn then g.potted=g.potted+1 end
                g.sound=2
            end
            if not b.out then
                if x<R then x=R; b.vx=abs(b.vx)*0.82
                elseif x>W-R then x=W-R; b.vx=-abs(b.vx)*0.82 end
                if y<R then y=R; b.vy=abs(b.vy)*0.82
                elseif y>H-R then y=H-R; b.vy=-abs(b.vy)*0.82 end
                local speed=sqrt(b.vx*b.vx+b.vy*b.vy)
                local drag=speed>3 and max(0,1-DT*(0.36+145/speed)) or 0
                b.vx,b.vy=b.vx*drag,b.vy*drag
                if drag>0 then moving=true end
            else b.vx,b.vy=0,0 end
            b.x,b.y=x,y
        end
    end
    for i=1,9 do
        local a=g[i]
        if not a.out then
            for j=i+1,10 do
                local b=g[j]
                if not b.out and (a.vx~=0 or a.vy~=0 or b.vx~=0 or b.vy~=0) then collide(g,a,b) end
            end
        end
    end
    return moving
end

local function capture(g, film)
    local at=film.n*21
    for i=1,10 do
        local b=g[i]
        film[at+2*i-1],film[at+2*i]=b.out and -1 or b.x,b.y
    end
    film[at+21]=g.sound
    film.n=film.n+1
    g.sound=0
end
local function quant(v) return floor(v*10+0.5)/10 end
function P.Shoot(g,angle,power,film)
    if g.winner or not angle or not power or angle<0 or angle>=3600 or angle~=floor(angle)
       or power<1 or power>100 or power~=floor(power) then return false end
    local target=P.Target(g)
    g.first,g.potted,g.sound=nil,0,0
    if film then film.n=0; capture(g,film) end
    local speed=105+8.5*power
    g[1].vx,g[1].vy=quant(cos(angle*rad)*speed),quant(sin(angle*rad)*speed)
    for n=1,780 do
        local moving=tick(g)
        if film and n%3==0 then capture(g,film) end
        if not moving then break end
    end
    for i=1,10 do
        local b=g[i]
        b.x,b.y=quant(max(R,min(W-R,b.x))),quant(max(R,min(H-R,b.y)))
        b.vx,b.vy=0,0
    end
    g.shots=g.shots+1
    g.foul=g[1].out and "Scratch" or not g.first and "No contact" or g.first~=target and "Wrong ball" or nil
    if g[1].out then respot(g) end
    if g[6].out then
        local legal=not g.foul and target==3
        g.winner=legal and g.turn or 3-g.turn
        g.reason=legal and "Crown pocketed" or g.foul=="Scratch" and "Scratch on the crown" or "Crown pocketed early"
    elseif g.potted==0 or g.foul then
        g.turn,g.run=3-g.turn,0
    else g.run=g.run+g.potted end
    if film then capture(g,film) end
    return true
end

function P.Pack(g)
    if not g or g.winner then return "" end
    local t={tostring(g.turn),tostring(g.run)}
    for i=1,10 do
        local b=g[i]
        t[i+2]=b.out and "00000000" or ("%04d%04d"):format(floor(b.x*10+0.5),floor(b.y*10+0.5))
    end
    return table.concat(t)
end
function P.Unpack(s,n)
    if type(s)~="string" or #s~=82 or not s:match("^[12][0-4]%d+$") then return end
    local g={turn=tonumber(s:sub(1,1)),run=tonumber(s:sub(2,2)),shots=n or 0}
    for i=1,10 do
        local k=(i-1)*8+3
        local x,y=tonumber(s:sub(k,k+3))/10,tonumber(s:sub(k+4,k+7))/10
        put(g,i,x,y)
        if x==0 and y==0 and i~=1 and i~=6 then g[i].out=true
        elseif x<R or x>W-R or y<R or y>H-R then return
        else
            for j=1,i-1 do
                if not g[j].out and (g[j].x-x)^2+(g[j].y-y)^2<21^2 then return end
            end
        end
    end
    return g
end

function P.Angle(dx,dy)
    local a=dx==0 and (dy>=0 and 900 or -900) or math.atan(dy/dx)/rad+(dx<0 and 1800 or 0)
    return floor(a+0.5)%3600
end
local function ray(g,x,y,dx,dy)
    local l=min(abs(dx)<0.00001 and 10000 or ((dx>0 and W-R or R)-x)/dx,
                abs(dy)<0.00001 and 10000 or ((dy>0 and H-R or R)-y)/dy)
    local hit
    for i=2,10 do
        local b=g[i]
        if not b.out then
            local u,v=b.x-x,b.y-y
            local q,t=u*dx+v*dy,u*dy-v*dx
            if q>0 and abs(t)<D then
                local near=max(0,q-sqrt(D*D-t*t))
                if near<l then hit,l=b,near end
            end
        end
    end
    return x+dx*l,y+dy*l,hit,dx,dy,l
end
function P.Trace(g,angle)
    return ray(g,g[1].x,g[1].y,cos(angle*rad),sin(angle*rad))
end
function P.Bank(g,x,y,dx,dy)
    if dx<0 and x<=R+.001 or dx>0 and x>=W-R-.001 then dx=-dx*.82
    else dy=-dy*.82 end
    local loss=sqrt(dx*dx+dy*dy)
    local a,b,hit,u,v,d=ray(g,x,y,dx/loss,dy/loss)
    return a,b,hit,u,v,d,loss
end
local function travel(speed)
    local offset=145/.36
    return (speed-offset*math.log(1+speed/offset))/.36
end
local function required(d)
    local lo,hi=0,1200
    for i=1,12 do
        local v=(lo+hi)/2
        if travel(v)<d then lo=v else hi=v end
    end
    return hi
end
function P.ContactPower(d,second,loss)
    if second then d=d+travel(required(second)/loss) end
    return max(1,math.ceil((required(d)-105)/8.5))
end
local function clear(g,a,x,y,omit)
    local u,v=x-a.x,y-a.y
    local len=u*u+v*v
    if len<1 then return false end
    for i=2,10 do
        local b=g[i]
        if not b.out and b~=omit then
            local dx,dy=b.x-a.x,b.y-a.y
            local dot=dx*u+dy*v
            if dot>0 and dot<len and (dx*v-dy*u)^2<484*len then return false end
        end
    end
    return true
end
function P.Bot(g,level)
    local target,c=P.Target(g),g[1]
    local aim,score,power,backup,best
    for i=2,10 do
        local a=g[i]
        if a.side==target and not a.out then
            local dx,dy=a.x-c.x,a.y-c.y
            local dist=sqrt(dx*dx+dy*dy)
            local weight=dist+(clear(g,c,a.x,a.y,a) and 0 or 1000)
            if not best or weight<best then best,backup=weight,P.Angle(dx,dy) end
            for j=1,6 do
                local p=pockets[j]
                local u,v=p[1]-a.x,p[2]-a.y
                local d=sqrt(u*u+v*v)
                u,v=u/d,v/d
                local x,y=a.x-D*u,a.y-D*v
                local gap=sqrt((x-c.x)^2+(y-c.y)^2)
                local cut=((x-c.x)*u+(y-c.y)*v)/max(1,gap)
                if cut>0.38 and x>=R and x<=W-R and y>=R and y<=H-R and clear(g,c,x,y,a) and clear(g,a,p[1],p[2],a) then
                    local cost=gap+d*1.3+750*(1-cut)
                    if not score or cost<score then
                        aim,score=P.Angle(x-c.x,y-c.y),cost
                        power=min(100,floor(20+sqrt(350*(gap+d/(cut*cut)))/8.5))
                    end
                end
            end
        end
    end
    local jitter=level==2 and 3 or 14
    if aim then return (aim+math.random(-jitter,jitter))%3600,power end
    return (backup+math.random(-45,45))%3600,math.random(77,99)
end
