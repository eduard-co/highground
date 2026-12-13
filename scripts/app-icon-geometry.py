# Computes the app icon glyph geometry (rotation, shard gaps, centering) and
# writes SVG transform matrices. Usage: python3 scripts/app-icon-geometry.py 3 out.json
# then put each matrix on the matching <path> in Highground/AppIcon*.icon/Assets.

import math, json
blade=[(225,307),(296,273),(322,284),(390,334),(402,355),(432,365),(975,735),(907,925),(810,925)]
top=[(675,347),(815,275),(900,320),(872,475)]
bot=[(307,675),(500,883),(320,925),(225,842)]
def ang(a,b): return math.degrees(math.atan2(b[1]-a[1],b[0]-a[0]))
left=ang((225,307),(810,925)); right=ang((432,365),(975,735)); axis=(left+right)/2
def centroid(P):
    A=cx=cy=0
    for i in range(len(P)):
        x0,y0=P[i];x1,y1=P[(i+1)%len(P)];c=x0*y1-x1*y0;A+=c;cx+=(x0+x1)*c;cy+=(y0+y1)*c
    A/=2;return abs(A),cx/(6*A),cy/(6*A)
def rot(P,th,c):
    t=math.radians(th);co,si=math.cos(t),math.sin(t)
    return [(c[0]+(x-c[0])*co-(y-c[1])*si, c[1]+(x-c[0])*si+(y-c[1])*co) for x,y in P]
def mv(P,dx,dy): return [(x+dx,y+dy) for x,y in P]
def segdist(p,a,b):
    ax,ay=a;bx,by=b;px,py=p;dx,dy=bx-ax,by-ay;t=max(0,min(1,((px-ax)*dx+(py-ay)*dy)/(dx*dx+dy*dy)));return math.hypot(px-ax-t*dx,py-ay-t*dy)
def gap(A,B):
    return min(min(segdist(p,Q[i],Q[(i+1)%len(Q)]) for p in P for i in range(len(Q))) for P,Q in((A,B),(B,A)))
print(f"blade edges {left:.1f} / {right:.1f}, axis {axis:.1f} deg")
_,bcx,bcy=centroid(blade)
import sys; th=float(sys.argv[1])
B=rot(blade,th,(bcx,bcy)); Tp=rot(top,th,(bcx,bcy)); Bt=rot(bot,th,(bcx,bcy)); T0,B0=Tp[0],Bt[0]
u=(1/math.sqrt(2),1/math.sqrt(2)); n=(1/math.sqrt(2),-1/math.sqrt(2))
# blade reference point along axis: midpoint of blade extent along u
proj=lambda p,v:p[0]*v[0]+p[1]*v[1]
bu=[proj(p,u) for p in B]; amid=(min(bu)+max(bu))/2
for it in range(20):
    gt,gb=gap(B,Tp),gap(B,Bt); g=(gt+gb)/2
    Tp=mv(Tp,*(c*(g-gt) for c in n)); Bt=mv(Bt,*(-c*(g-gb) for c in n))
    _,tx,ty=centroid(Tp); _,bx,by=centroid(Bt)
    at,ab=proj((tx,ty),u),proj((bx,by),u)
    err=(at-amid)+(ab-amid)   # point symmetry along axis
    Tp=mv(Tp,*(-c*err/2 for c in u)); Bt=mv(Bt,*(-c*err/2 for c in u))
print(f"gaps {gap(B,Tp):.1f} {gap(B,Bt):.1f}, along-axis offsets {at-amid:.1f} {ab-amid:.1f}")
# fit & center: target glyph size 726 (current), center on 512 with optical nudge
allp=B+Tp+Bt; xs=[p[0] for p in allp]; ys=[p[1] for p in allp]
w,h=max(xs)-min(xs),max(ys)-min(ys); s=726/max(w,h); cx,cy=(max(xs)+min(xs))/2,(max(ys)+min(ys))/2
tot=mx=my=0
for P in (B,Tp,Bt):
    a,x,y=centroid(P);tot+=a;mx+=a*x;my+=a*y
mx/=tot;my/=tot
# optical center: halfway between box center and mass center
ox,oy=cx+(mx-cx)/3,cy+(my-cy)/3
dT=(Tp[0][0]-T0[0],Tp[0][1]-T0[1]); dB=(Bt[0][0]-B0[0],Bt[0][1]-B0[1])
f=lambda P:[(512+(x-ox)*s,512+(y-oy)*s) for x,y in P]
B,Tp,Bt=f(B),f(Tp),f(Bt)
allp=B+Tp+Bt; xs=[p[0] for p in allp]; ys=[p[1] for p in allp]
print(f"scale {s:.3f}, margins L{min(xs):.0f} T{min(ys):.0f} R{1024-max(xs):.0f} B{1024-max(ys):.0f}, gaps {gap(B,Tp):.1f} {gap(B,Bt):.1f}")
t=math.radians(th);co,si=math.cos(t),math.sin(t)
def M(dx,dy):
    # x' = 512 + s*(R(x-c)+c + d - o)
    e=512+s*(bcx-co*bcx+si*bcy+dx-ox); f_=512+s*(bcy-si*bcx-co*bcy+dy-oy)
    return f"matrix({s*co:.5f} {s*si:.5f} {-s*si:.5f} {s*co:.5f} {e:.2f} {f_:.2f})"
json.dump({"rot":th,"blade":M(0,0),"shard-top":M(*dT),"shard-bottom":M(*dB)},open(sys.argv[2],"w"))
