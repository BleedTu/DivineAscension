"""Makes the ground pictures of 4 x 4 tiles, 512 x 512 pixels, seamless: the drowned streets' paving, the vents' torn crust and the ford.
   ground.py <folder with the 256 x 256 base pictures> <out folder>"""
import sys
import numpy as np
from scipy.ndimage import gaussian_filter
import png
base,out=sys.argv[1:3]; N=512; Z=2
R=np.random.default_rng(5)
def noise(s,seed):
    n=gaussian_filter(np.random.default_rng(seed).normal(size=(N,N)),s*Z,mode='wrap'); n=(n-n.mean())/n.std(); return n
yy,xx=np.mgrid[0:N,0:N].astype(np.float32)
def light(h,k): # lit from the upper left
    gx=(np.roll(h,-1,1)-np.roll(h,1,1))/2; gy=(np.roll(h,-1,0)-np.roll(h,1,0))/2; return (-gx*.6-gy*.8)*-k
up=lambda a:gaussian_filter(np.kron(a,np.ones((Z,Z,1),np.float32)),(1.1,1.1,0),mode='wrap')
# --- streets: big worn slabs in uneven rows, partly under silt
old=png.load(base+'/ruin_streets.png')[...,:3]; old=up(old)*(1+.10*noise(.4,40)[...,None]); xx=xx/Z; yy=yy/Z; HALF=N/Z
wx=(xx+noise(9,1)*1.6+noise(3,2)*.5)%HALF; wy=(yy+noise(9,3)*1.6+noise(3,4)*.5)%HALF
rows=np.array([0,30,66,95,131,160,194,222,256]); edge=np.full((N,N),99.); ident=np.zeros((N,N),int)
for r in range(8):
    top,bot=rows[r],rows[r+1]; cuts=[]; x=R.uniform(0,30)
    start=x
    while x<start+HALF-22: cuts.append(x); x+=R.uniform(28,56)
    cuts=np.array(cuts)%HALF; cuts.sort(); inside=(wy>=top)&(wy<bot); dy=np.minimum(wy-top,bot-wy)
    d=np.min([np.minimum(abs(wx-c),HALF-abs(wx-c)) for c in cuts],0); k=np.searchsorted(cuts,wx,side='right')%len(cuts)
    edge=np.where(inside,np.minimum(dy,d),edge); ident=np.where(inside,r*20+k,ident)
tone=R.normal(size=200)[ident]; tilt=R.normal(size=(200,2))
h=np.clip(edge/4.2,0,1)**.6*1.0+noise(2,6)*.05+noise(1,7)*.035
crack=abs(noise(7,8)+.35*noise(2,9)); crackline=np.clip(1-crack/.07,0,1)*(noise(16,10)>.35); h-=crackline*.45
lit=light(gaussian_filter(h,.6*Z,mode='wrap'),Z)
slab=np.stack([np.full((N,N),c) for c in (.50,.60,.545)],2)*(1+.10*tone[...,None])*(1+.06*noise(5,11)[...,None])*(1+.05*noise(1,12)[...,None])
slab*=(1+lit*1.35)[...,None]; joint=np.clip(1-edge/2.0,0,1)[...,None]; slab=slab*(1-joint*.62)+np.array([.10,.17,.14])*joint*.45; slab*=1-crackline[...,None]*.35
moss=np.clip(noise(6,13)*.5+np.clip(1-edge/7,0,1)*.9-.55,0,1)[...,None]; slab=slab*(1-moss*.55)+np.array([.20,.34,.24])*moss*.55
silt=np.clip((noise(20,14)*.8+noise(7,15)*.35-.05)*1.2,0,.9)[...,None]; o=old/old.mean((0,1))*np.array([.44,.55,.49])
png.save(out+'/ruin_streets.png',slab*(1-silt)+o*silt)
# --- vents: cooled crust in plates, glowing where it is torn, sulphur and ash
old=png.load(base+'/vent_field.png')[...,:3]; old=up(old)*(1+.10*noise(.4,41)[...,None])
P=R.uniform(0,HALF,(46,2)); px=(xx+noise(6,21)*3.4+noise(2,22)*.9); py=(yy+noise(6,23)*3.4+noise(2,24)*.9)
D=np.sort(np.stack([np.hypot((px-a+HALF/2)%HALF-HALF/2,(py-b+HALF/2)%HALF-HALF/2) for a,b in P]),0); e=(D[1]-D[0])
hot=np.clip(noise(17,25)*.75+.12,0,1); h=np.clip(e/7,0,1)**.7*1.1+noise(3,26)*.12+noise(1.2,27)*.07; lit=light(gaussian_filter(h,.7*Z,mode='wrap'),Z)
rock=old/old.mean((0,1))*np.array([.215,.165,.205]); rock=rock*(1+.16*noise(5,28)[...,None])*(1+lit*1.7)[...,None]
ash=np.clip(noise(11,29)*.7+noise(3,30)*.3-.75,0,1)[...,None]; rock=rock*(1-ash*.6)+np.array([.44,.36,.24])*ash*.6
gap=np.clip(1-e/3.0,0,1)[...,None]; rock*=1-gap*.72; core=np.clip(1-e/2.4,0,1)[...,None]*hot[...,None]; halo=np.clip(1-e/11,0,1)[...,None]**2*hot[...,None]
png.save(out+'/vent_field.png',rock+halo*np.array([.42,.11,.03])*.9+core*np.array([1.05,.50,.14]))
# --- the ford: sand and stones a hand deep under clear water
sand=np.stack([np.full((N,N),c) for c in(.60,.56,.42)],2)*(1+.07*noise(9,1)[...,None]+.05*noise(1,2)[...,None]+.05*noise(.5,3)[...,None])
ripple=np.sin((yy*.55+noise(10,4)*2.6+xx*.10*0)*2*np.pi/ (HALF/round(HALF/9)) )  # sand ribs across the stream
sand*=(1+.06*ripple)[...,None]
# stones
R=np.random.default_rng(8); h=np.zeros((N,N)); tone=np.zeros((N,N)); m=np.zeros((N,N))
for _ in range(95):
    a,b=R.uniform(0,HALF,2); r=R.uniform(1.6,5.2)*(1 if R.random()<.75 else 1.5); sq=R.uniform(.62,.95); an=R.uniform(0,3.1); dx=(xx-a+HALF/2)%HALF-HALF/2; dy=(yy-b+HALF/2)%HALF-HALF/2; u=dx*np.cos(an)+dy*np.sin(an); v=(-dx*np.sin(an)+dy*np.cos(an))/sq; d=np.sqrt(u*u+v*v)/r*(1+.09*noise(2,30))
    k=np.clip(1-d**2.4,0,1)**.5*r*.42; t=R.uniform(.8,1.2); tone=np.where(k>h,t,tone); m=np.maximum(m,np.clip((1-d)*r*1.2,0,1)); h=np.maximum(h,k)
lit=light(gaussian_filter(h,.8,mode='wrap'),Z*.9); stone=np.array([.43,.45,.43])*tone[...,None]*(1+lit*1.5)[...,None]*(1+.08*noise(.8,5))[...,None]
shade=np.clip(np.roll(np.roll(m,int(2*Z),0),int(1.4*Z),1)-m,0,1)[...,None]; g=sand*(1-.45*shade); g=g*(1-m[...,None])+stone*m[...,None]
# the water over it: a hand deep, bluer in the hollows, with bright nets of light; the tallest stones stand out dry
deep=np.clip(.52+.20*noise(16,6)-.13*h/2,0.10,.80)[...,None]; dry=np.clip((h-2.05)*1.6,0,1)[...,None]
w=g*np.array([.72,.98,1.02])*(1-deep)+np.array([.20,.44,.56])*deep; net=np.clip(1-abs(noise(5,7)+.4*noise(2.2,8))/.16,0,1)[...,None]*.13; w+=net*np.array([.9,1.,1.]); g=w*(1-dry)+g*1.12*dry
foam=np.clip(1-abs(h-2.0)/.35,0,1)*np.clip(h,0,1); g=g*(1-.40*foam[...,None])+np.array([.86,.94,.95])*.40*foam[...,None]
png.save(out+'/ford.png',g)
