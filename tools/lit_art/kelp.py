"""Paints the kelp: long ribbons with a midrib, light shining through them. Thin leaves cannot be modelled like stone (lit_art.gdshader).
   kelp.py <out folder> <picture number,...>"""
import math,sys
import numpy as np
import png
from scipy.ndimage import gaussian_filter
out=sys.argv[1]; which=[int(k) for k in sys.argv[2].split(',')]; N=352; F=3; M=N*F
def ribbon(pts):
    """For the pixels around a line: how far along it (0..1), how far beside it (px, signed), and where."""
    pts=np.asarray(pts,np.float32); pad=16*F; x0,y0=np.maximum(np.floor(pts.min(0))-pad,0).astype(int); x1,y1=np.minimum(np.ceil(pts.max(0))+pad,M-1).astype(int)
    if x1<=x0 or y1<=y0: return None
    yy,xx=np.mgrid[y0:y1,x0:x1].astype(np.float32); best=np.full(xx.shape,1e9,np.float32); U=np.zeros_like(best); V=np.zeros_like(best); n=len(pts)-1
    for i in range(n):
        a,b=pts[i],pts[i+1]; d=b-a; L=max(float(d@d),1e-6); t=np.clip(((xx-a[0])*d[0]+(yy-a[1])*d[1])/L,0,1); ex,ey=xx-a[0]-t*d[0],yy-a[1]-t*d[1]; q=ex*ex+ey*ey; m=q<best
        best=np.where(m,q,best); U=np.where(m,(i+t)/n,U); V=np.where(m,np.sqrt(q)*np.sign(d[0]*ey-d[1]*ex),V)
    return (slice(y0,y1),slice(x0,x1)),U,V
def lay(img,where,col,al):
    a=img[where]; al=al[...,None]; a[...,:3]=col*al+a[...,:3]*(1-al); a[...,3:]=al+a[...,3:]*(1-al)
mix=lambda a,b,t:np.asarray(a)*(1-np.asarray(t)[...,None])+np.asarray(b)*np.asarray(t)[...,None]
for k in which:
    R=np.random.default_rng(300+k); noise=gaussian_filter(R.normal(size=(M,M)),7); noise/=noise.std(); fine=gaussian_filter(R.normal(size=(M,M)),2.2); fine/=fine.std()
    img=np.zeros((M,M,4),np.float32); yy,xx=np.mgrid[0:M,0:M]/F
    sh=np.zeros((M,M),np.float32); n=[9,8,10,9,8,10][k-1]; stalks=[]
    for j in range(n):
        z=R.uniform(0,1); x=176+(j-(n-1)/2)*(182/n)+R.uniform(-7,7); y=262+z*42; h=R.uniform(150,248)*(1-.0016*abs(x-176)); stalks.append((y,x,h,z))
        sh+=np.exp(-(((xx-x-10)/34)**2+((yy-y-2)/9)**2))*.42
    sh=np.clip(sh,0,.62); img[...,:3]=np.array([.01,.04,.05])*sh[...,None]; img[...,3]=sh
    for y,x,h,z in sorted(stalks):
        ph,am,lean=R.uniform(0,6.3),R.uniform(5,11),R.uniform(-.10,.10); stem=lambda t:(x+lean*h*t+math.sin(ph+t*4.4)*am*t,y-h*t)
        depth=.62+.38*z; tint=np.array([.80,.95,1.05])*(1-z)+np.array([1.05,1.0,.90])*z
        # holdfast
        for q in range(5):
            a=math.pi*(q+.5)/5; pts=[(x*F,(y-3)*F),((x-math.cos(a)*5)*F,(y+1)*F),((x-math.cos(a)*10)*F,(y+3+math.sin(a)*3)*F)]; r=ribbon(pts)
            if r: w,U,V=r; lay(img,w,np.array([.20,.19,.09])*depth*(1.1-.5*(V/(2.2*F)+.5))[...,None],np.clip((2.1*(1-.6*U))*F-abs(V)+.5,0,1))
        blades=[]; t=R.uniform(.05,.12); side=R.choice([-1,1])
        while t<.985: blades.append((t,side)); side=-side; t+=R.uniform(15,23)/h
        order=sorted(blades,key=lambda b:(R.random()<.5,b[0]))
        def stipe():
            pts=[(stem(i/26)[0]*F,stem(i/26)[1]*F) for i in range(27)]; w,U,V=ribbon(pts); half=(2.5-1.5*U)*F; al=np.clip(half-abs(V)+.5,0,1); s=np.clip(V/half,-1,1); c=mix([.22,.23,.09],[.58,.46,.17],U)*(1.12-.42*s)[...,None]*depth*tint*(.45+.6*U)[...,None]; lay(img,w,c,al)
        for number,(t,sd) in enumerate(order):
            if number==len(order)//2: stipe()
            bx,by=stem(t); L=R.uniform(44,74)*(1-.30*t)*(.75+.5*min(t*4,1)); up=R.uniform(.05,.75)+.45*t; droop=R.uniform(-.55,.35); wob=R.uniform(0,6.3); pts=[]
            for i in range(17):
                u=i/16; px=bx+sd*(L*u*(1-.18*u)+3); py=by-L*(up*u*(1-.35*u)+droop*u*u*.5)+math.sin(wob+u*4.6)*3.2*u; pts.append((px*F,py*F))
            r=ribbon(pts)
            if r is None: continue
            w,U,V=r; wide=R.uniform(4.6,6.6)*(1-.2*t); prof=np.power(np.clip(U,1e-3,1),.42)*np.power(np.clip(1-U,0,1),.62)*1.55; half=np.maximum((prof*wide+np.sin(U*23+wob*2+np.sign(V)*1.3)*.55*np.sin(U*3.14))*F,.01)
            al=np.clip(half-abs(V)+.5,0,1)*(U<.999); v=np.clip(V/half,-1,1); tw=math.sin(wob*1.7)*.8+np.sin(U*3.6+wob)*.9
            lit=.5+.5*np.sin(v*1.25*(-sd)+tw); hgt=min(1,.15+t*.95); base=mix(mix(np.array([.12,.27,.13]),np.array([.42,.44,.13]),np.full_like(U,min(hgt*1.5,1))),np.array([.86,.62,.20]),np.clip(hgt*1.25-.45+.18*noise[w]+.22*U,0,1))
            c=base*(.50+.72*lit)[...,None]; c*=(1+.10*fine[w]+.07*np.sin(U*60+abs(v)*5))[...,None]; rib=np.exp(-(V/(.75*F))**2)*(1-U)**.5; c*=(1-.42*rib)[...,None]; edge=np.clip((abs(v)-.72)/.28,0,1); c=c*(1-.18*edge[...,None])+np.array([.95,.90,.45])*(edge*lit*.26)[...,None]; c+=base*np.array([.8,1.,.35])*(np.clip(lit-.55,0,1)*.55)[...,None]
            # the dark line that sets it off from what lies behind
            halo=np.clip(half+1.5*F-abs(V),0,1.5*F)/(1.5*F)*np.clip((1-U)*8,0,1); lay(img,w,np.zeros(3)+np.array([.02,.06,.05]),halo*.42*(U>.02))
            lay(img,w,np.clip(c*depth*tint*(.34+.80*min(1,t*1.05)**1.5),0,1),al)
            gx,gy=(bx+sd*3.2)*F,(by-.8)*F; rr=2.7*F; ys,xs=np.mgrid[int(gy-9):int(gy+10),int(gx-9):int(gx+10)]
            if ys.min()>=0 and xs.min()>=0 and ys.max()<M and xs.max()<M:
                d=np.hypot((xs-gx)*.85,ys-gy); hi=np.exp(-(((xs-gx)+2.2)**2+((ys-gy)+2.6)**2)/9); lay(img,(slice(ys.min(),ys.max()+1),slice(xs.min(),xs.max()+1)),(np.array([.66,.55,.22])*depth*tint)*(1.05-.35*d/rr)[...,None]+hi[...,None]*.45,np.clip(rr-d+.5,0,1))
    pm=img.copy(); pm=pm.reshape(N,F,N,F,4).mean((1,3)); al=pm[...,3:]; rgb=np.where(al>1e-3,pm[...,:3]/np.maximum(al,1e-3),0); png.save(f'{out}/kelp_forest_{k}.png',np.concatenate([rgb,al],2)); print('kelp',k)
