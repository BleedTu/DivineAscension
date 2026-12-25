shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform int kind = 0;
uniform int count = 0;
uniform vec4 item_a[14]; // x, z, type, turn
uniform vec4 item_b[14]; // height, breadth, lean, own number
uniform float seed = 1.0;
uniform float wide = 4.4;
uniform bool smoke = false;
varying flat vec4 eye_at[14];
const float PITCH = 0.60;
float h11(float p){return fract(sin(p*127.1+seed*3.7)*43758.5453);}
float h31(vec3 p){p=fract(p*0.3183099+vec3(.1,.17,.13)); p*=17.0; return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float vn(vec3 x){vec3 i=floor(x),f=fract(x); f=f*f*(3.-2.*f);
 return mix(mix(mix(h31(i),h31(i+vec3(1,0,0)),f.x),mix(h31(i+vec3(0,1,0)),h31(i+vec3(1,1,0)),f.x),f.y),mix(mix(h31(i+vec3(0,0,1)),h31(i+vec3(1,0,1)),f.x),mix(h31(i+vec3(0,1,1)),h31(i+vec3(1,1,1)),f.x),f.y),f.z);}
float fbm(vec3 p){return vn(p)*.53+vn(p*2.03+7.1)*.27+vn(p*4.1+3.3)*.13+vn(p*8.3+1.7)*.07;}
mat2 rot(float a){float c=cos(a),s=sin(a);return mat2(vec2(c,s),vec2(-s,c));}
float box(vec3 p,vec3 b,float r){vec3 q=abs(p)-b+r;return length(max(q,0.))+min(max(q.x,max(q.y,q.z)),0.)-r;}
float cyl(vec3 p,float h,float r){vec2 d=abs(vec2(length(p.xz),p.y))-vec2(r,h);return min(max(d.x,d.y),0.)+length(max(d,0.));}
float smin(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*k*.25;}
float smax(float a,float b,float k){return -smin(-a,-b,k);}
// distance, material (0 stone, 1 dark groove, 2 eye, 3 ember, 4 moss light)
vec2 pick(vec2 a,vec2 b){return a.x<b.x?a:b;}
float shaft(vec3 p,float h,float r){ // fluted column standing on y=0, broken on top
 float a=atan(p.z,p.x); float l=length(p.xz); float R=r*(1.-.10*p.y/max(h,.5));
 float fl=abs(sin(a*7.0)); return l-R+.036*r/.22*(1.-fl);}

float courses(vec3 p,float n){float cy=p.y/.19; float row=floor(cy); float u=(p.x+p.z)/.36+mod(row,2.)*.5+n; float a=min(fract(cy),1.-fract(cy)),b=min(fract(u),1.-fract(u)); return max(1.-smoothstep(0.,.075,a),1.-smoothstep(0.,.05,b));}
float arch2(vec2 p,float w,float h){return min(max(abs(p.x)-w,max(p.y-h,-p.y)),length(p-vec2(0.,h))-w);}
vec2 building(vec3 p,int t,vec4 a,vec4 b){
 float H=b.x,W=b.y,n=b.w; p.xz=rot(a.w)*p.xz; float rough=(fbm(p*3.1+n*5.)-.5); vec2 res=vec2(1e3,0.); float s=1e3;
 vec2 dir=vec2(cos(n*17.),sin(n*17.));
 if(t==30){ // a hall without its roof
  vec3 e=vec3(W,H,W*.74); float o=box(p-vec3(0,H*.5,0),vec3(e.x,H*.5,e.z),.02),i=box(p-vec3(0,H*.5+.06,0),vec3(e.x-.14,H,e.z-.14),.01); s=max(o,-i);
  s=smax(s,p.y-H*(.72+.75*(vn(vec3(p.xz*1.7+n*7.,n))-.5))-dot(p.xz,dir)*.42,.03);
  s=max(s,-max(arch2(p.xy-vec2(W*.30*sign(sin(n*31.)),.04),.17,.42),-p.z)); vec2 w=vec2(p.x+W*.42*sign(sin(n*31.)),p.y-H*.40); s=max(s,-max(arch2(w,.10,.20),-p.z));
  vec2 w2=vec2(mod(p.z+.28,.56)-.28,p.y-H*.40); s=max(s,-max(arch2(w2,.09,.18),abs(p.z)-W*.5)); s+=.013*courses(p,n); s=min(s,box(p-vec3(0,.03,0),vec3(e.x+.09,.05,e.z+.09),.02)); 
 } else if(t==31){ // a temple front, its gable broken
  float D=W*.62,Hc=H*.60; s=box(p-vec3(0,.05,0),vec3(W*1.16,.055,D*1.2),.015); s=min(s,box(p-vec3(0,.14,0),vec3(W*1.06,.05,D*1.08),.015)); vec3 q=p-vec3(0,.19,0); float sp=W*.60; float ix=clamp(floor(q.x/sp)+.5,-1.5,1.5); float iz=q.z>0.?1.:-1.;
  vec3 c=q-vec3(ix*sp,0.,iz*D*.80); float hs=fract(sin(ix*37.1+iz*11.7+n*91.)*4375.5); float hh=(hs>.45&&ix*dir.x>0.&&iz>0.)?Hc*(.35+.4*fract(hs*7.)):Hc; float R=W*.115; float col=shaft(c,Hc,R); col=smax(col,c.y-hh-(vn(c*9.)-.5)*.16*step(hh,Hc-.01),.02); col=min(col,box(c-vec3(0,.03,0),vec3(R*1.45,.04,R*1.45),.015)); if(hh>Hc-.01) col=min(col,box(c-vec3(0,Hc,0),vec3(R*1.5,.05,R*1.5),.015)); s=min(s,col*.8);
  float cut=dot(p-vec3(sign(dir.x)*W*.12,Hc+.42,0.),normalize(vec3(sign(dir.x)*.97,.32,.0)))+(vn(p*4.+n)-.5)*.30; vec3 g=p-vec3(0,.19+Hc+.12,0); float beam=max(box(g,vec3(W*1.06,.085,D*.98),.015),-box(g,vec3(W*.8,.3,D*.62),.01)); float gab=max(max(abs(p.z-D*.80)-.10,(g.y-.08)-(W*1.08-abs(p.x))*.46),-(g.y-.07)); float inset=max(max(-(p.z-D*.80-.055),(g.y-.02)-(W*.92-abs(p.x))*.46),-(g.y-.12)); gab=max(gab,-inset); float up=smax(min(beam,gab),cut,.03); s=min(s,up);
  float cella=box(p-vec3(0,.19+Hc*.42,-D*.10),vec3(W*.52,Hc*.42,.08),.01); cella=max(cella,-arch2(p.xy-vec2(0,.19),.15,.36)); cella=max(cella,p.y-Hc*.9-dot(p.xz,dir)*.5-(vn(p*5.)-.5)*.3); s=min(s,cella+.010*courses(p,n));
 } else if(t==32){ // a round tower, torn open
  float l=length(p.xz),an=atan(p.z,p.x); float taper=W*(1.-.10*p.y/H); s=max(abs(l-taper)-.085,-p.y); s=smax(s,p.y-H*(.66+.34*sin(an+n*9.))-(vn(vec3(cos(an)*2.,sin(an)*2.,n)*1.6)-.5)*.75,.03);
  vec2 w=vec2(mod(an+n,1.257)-.628,mod(p.y,.78)-.40); s=max(s,-max(max(abs(w.x)*l-.075,abs(w.y)-.14),-(p.y-.6))); s=max(s,-max(arch2(vec2(p.x,p.y),.16,.40),-p.z)); vec3 q=vec3(an*W,p.y,0.); s+=.013*courses(q,n); s=min(s,cyl(p-vec3(0,.05,0),.05,W*1.18)-.02); float band=max(abs(l-taper)-.13,abs(p.y-.70)-.035); s=min(s,smax(band,p.y-H*(.6+.34*sin(an+n*9.)),.02));
 } else if(t==33){ // a dome on arches, broken in
  float l=length(p.xz),an=atan(p.z,p.x),h=H*.42; float dr=max(abs(l-W)-.085,max(p.y-h,-p.y)); vec2 w=vec2((mod(an+n,.785)-.3925)*W,p.y); dr=max(dr,-arch2(w,W*.20,h*.52)); vec3 q=p-vec3(0,h,0); float dm=max(abs(length(q*vec3(1.,.92,1.))-W)-.055,-q.y); float rib=abs(mod(an+n,.785)-.3925)*l; dm-=.028*(1.-smoothstep(.0,.045,rib)); s=min(dr+.010*courses(vec3(an*W,p.y,0.),n),dm); s=min(s,max(abs(l-W)-.13,abs(p.y-h)-.04)); 
  vec3 hole=p-vec3(dir.x*W*.62,h+W*.72,abs(dir.y)*W*.55+W*.1); s=smax(s,-(length(hole)-W*.66-(vn(p*4.5+n)-.5)*.42),.03); s=min(s,cyl(p-vec3(0,.04,0),.045,W*1.16)-.02);
 } else if(t==35){ // an arcade, breaking off
  float sp=W*.66; float ix=clamp(round(p.x/sp),-1.,1.); vec2 q=vec2(p.x-ix*sp,p.y); s=box(p-vec3(0,H*.5,0),vec3(W*1.12,H*.5,.15),.02); s=max(s,-max(arch2(q,sp*.33,H*.46),-q.y)); s+=.012*courses(p,n); s=min(s,box(p-vec3(0,H*.74,0),vec3(W*1.15,.035,.19),.01)); s=smax(s,(p.x*sign(dir.x)-W*.42)*.75+(p.y-H*.55)*.55+(vn(p*3.4+n)-.5)*.62,.03); s=smax(s,p.y-H*(.97+.25*(vn(p*3.+n*3.)-.5)),.02);
  vec3 c=p-vec3(sign(dir.x)*W*.94,0,0); s=min(s,smax(box(c-vec3(0,H*.2,0),vec3(sp*.17,H*.2,.15),.02),c.y-H*.32-(vn(c*6.)-.5)*.2,.02));
 } else if(t==36){ // a stepped temple with a light inside
  for(int k=0;k<4;k++){float f=float(k),h=H*.23; s=min(s,box(p-vec3(0,h*(f+.5),0),vec3(W*(1.-.20*f),h*.5,W*(.86-.18*f)),.02));} float st=box(p-vec3(0,H*.40-(p.z-W*.40)*.0,W*.52),vec3(W*.18,H*.46,W*.42),.01); float slope=(p.y-H*.92)+(p.z-W*.26)*(H*.92/(W*.72)); st=max(st,slope*.62-.03+.05*abs(fract(p.y/.12)-.5)); s=min(s,st);
  float top=box(p-vec3(0,H*1.06,-W*.04),vec3(W*.26,H*.15,W*.22),.02); top=max(top,-max(arch2(p.xy-vec2(0,H*.92),.10,.13),-p.z)); s=min(s,top); s=smax(s,-(length(p-vec3(dir.x*W*1.02,H*.85,W*.35*dir.y))-W*.50-(vn(p*4.+n)-.5)*.45),.04); s+=.012*courses(p,n);
 }
 s+=rough*.055; return vec2(s*.72,0.);}
float helix(vec3 p,float R,float pitch,float turn){float an=atan(p.z,p.x); float y=p.y-(an/6.28318+turn)*pitch; y=mod(y+pitch*.5,pitch)-pitch*.5; return length(vec2(length(p.xz)-R,y*.86));}
vec2 naga(vec3 p,int t,vec4 a,vec4 b){
 float H=b.x,W=b.y,n=b.w; p.xz=rot(a.w)*p.xz; vec2 res=vec2(1e3,0.);
 if(t==40||t==44){ // a pillar a golden serpent winds around, a pearl on its top
  float an=atan(p.z,p.x),l=length(p.xz); float s=max(l-W*(1.-.08*p.y/H)+.018*abs(sin(an*5.)),max(p.y-H,-p.y)); s=min(s,box(p-vec3(0,.05,0),vec3(W*1.75,.06,W*1.75),.02)); s=min(s,box(p-vec3(0,.15,0),vec3(W*1.45,.05,W*1.45),.02)); s=min(s,cyl(p-vec3(0,H,0),.045,W*1.35)-.02); res=vec2(s*.8,0.);
  float ring=min(length(vec2(l-W*1.08,p.y-.26)),length(vec2(l-W*1.02,p.y-H+.12)))-.028; res=pick(res,vec2(ring,5.)); float pitch=H*.31; float thick=W*.40*smoothstep(.16,H*.45,p.y); float sn=helix(p,W*1.16,pitch,n)-max(thick,.012); sn=max(sn,max(p.y-H*.92,.26-p.y)); sn-=.0035*sin(an*30.+p.y*70.)*sin(an*30.-p.y*70.); res=pick(res,vec2(sn*.7,5.));
  float ha=(H*.92/pitch-n)*6.28318; vec3 h=p-vec3(cos(ha)*W*1.45,H*.93,sin(ha)*W*1.45); h.xz=rot(ha)*h.xz; float hd=min(length(h*vec3(.58,1.15,.95))-W*.44,length((h+vec3(W*.25,0,0))*vec3(1.,.9,.62))-W*.42); res=pick(res,vec2(hd*.8,5.)); vec3 e=h-vec3(W*.22,W*.16,0.); e.z=abs(e.z)-W*.26; res=pick(res,vec2(length(e)-W*.09,7.));
  res=pick(res,vec2(length(p-vec3(0,H+.06+W*.85,0))-W*.86,6.));
 } else if(t==41){ // a gate: jade posts, a swung lintel, doors inlaid with gold
  vec3 q=vec3(abs(p.x),p.yz); float s=box(q-vec3(W,H*.5,0),vec3(.13,H*.5,.14),.025); s=min(s,box(q-vec3(W,.07,0),vec3(.21,.08,.22),.02)); float bend=.16*pow(q.x/W,2.4); s=min(s,box(vec3(p.x,p.y-H-.05-bend,p.z),vec3(W*1.42,.075,.19),.03)); s=min(s,box(vec3(p.x,p.y-H+.20-bend*.3,p.z),vec3(W*1.1,.045,.13),.02)); s=min(s,box(p-vec3(0,.03,.12),vec3(W*1.45,.045,.46),.02)); res=vec2(s*.85,0.);
  vec3 d=p-vec3(0,(H-.2)*.5,-.03); float door=box(d,vec3(W-.12,(H-.24)*.5,.05),.01); res=pick(res,vec2(door,7.)); vec2 g=vec2(abs(d.x)-(W-.12)*.5,d.y); float r0=length(g); float orn=min(abs(r0-W*.27)-.020,abs(length(g-vec2(0,W*.0))-W*.13)-.018); orn=min(orn,abs(abs(g.y)-(H-.24)*.40)-.018); orn=min(orn,abs(d.x)-.018); orn=min(orn,abs(abs(g.x)-(W-.12)*.44)-.014); res=pick(res,vec2(max(orn,box(d,vec3(W-.13,(H-.26)*.5,.068),.01))*.9,5.));
  float crown=length(p-vec3(0,H+.27,0))-.135; res=pick(res,vec2(crown,6.)); float cr=length(vec2(length(p.xy-vec2(0,H+.27))-.19,p.z))-.026; res=pick(res,vec2(max(cr,-(p.y-H-.16)),5.)); vec3 c=vec3(q.x-W*1.40,p.y-H-.05-.36,p.z); res=pick(res,vec2(length(c*vec3(.8,1.,1.))-.07,5.));
 } else if(t==42){ // a small palace on steps
  float s=1e3; for(int k=0;k<3;k++){float f=float(k); s=min(s,box(p-vec3(0,.09+f*.17,0),vec3(W*(1.22-.17*f),.085,W*(1.0-.15*f)),.02));} float y0=.52; vec3 q=p-vec3(0,y0+H*.22,0); s=min(s,max(box(q,vec3(W*.62,H*.22,W*.48),.02),-max(arch2(p.xy-vec2(0,y0),.13,H*.20),-p.z))); vec3 c=vec3(abs(p.x)-W*.70,p.y-y0,abs(p.z)-W*.56); s=min(s,max(length(c.xz)-.062,max(c.y-H*.45,-c.y))); s=min(s,box(p-vec3(0,y0+H*.47,0),vec3(W*.84,.04,W*.70),.02)); float zs=p.z-W*.70; float hs2=.52-floor(max(zs,0.)/.085+.5)*.075; s=min(s,max(box(p-vec3(0,.26,W*.92),vec3(.19,.30,W*.34),.005),p.y-hs2)*.6); s=min(s,box(vec3(abs(p.x)-.23,p.y-.27,p.z-W*.92),vec3(.035,.05+.28*step(p.z,W*.72),W*.33),.01)+max(0.,(p.y-(.60-zs*.88)))*.8); s=min(s,box(p-vec3(0,y0+H*.415,0),vec3(W*.66,.022,W*.53),.01)); res=vec2(s*.8,0.);
  vec3 o=p-vec3(0,y0+H*.50,0); float y=clamp(o.y/(H*.52),0.,1.); float prof=W*.60*(pow(1.-y,.55)*(1.-.35*sin(y*3.1416)))+.012; float l=length(o.xz); float roof=max((l-prof)*.6,max(-o.y,o.y-H*.52)); roof-=.012*abs(sin(atan(o.z,o.x)*7.)); res=pick(res,vec2(roof,5.)); res=pick(res,vec2(length(o-vec3(0,H*.56,0))-.085,6.)); vec3 pl=vec3(abs(p.x)-W*1.02,p.y-.36,p.z-W*.82); res=pick(res,vec2(length(pl)-.095,6.)); res=pick(res,vec2(cyl(pl+vec3(0,.12,0),.05,.07),5.));
 } else if(t==43){ // a great serpent of jade, coiled around a pearl
  float s=1e3; for(int k=0;k<3;k++){float f=float(k); vec3 q=p-vec3(0.,.17+f*.25,0.); q.xy=rot(.07*sin(f*2.+n*6.))*q.xy; float R=W*(1.-.20*f); s=min(s,length(vec2(length(q.xz)-R,q.y))-.175*(1.-.07*f));}
  vec3 u=p-vec3(W*.52,.70,W*.10); float t0=clamp(u.y/(H-.70),0.,1.); vec2 c=vec2(-sin(t0*3.6)*.34*W-.10*t0,sin(t0*2.6)*.30*W); float nk=length(u.xz-c)-.165*(1.-.22*t0); nk=max(nk,max(u.y-(H-.70),-u.y-.12)); s=smin(s,nk*.75,.10); vec2 e=vec2(-sin(3.6)*.34*W-.10,sin(2.6)*.30*W); vec3 h=p-vec3(W*.52+e.x,H,W*.10+e.y+.10); float hood=(length((h+vec3(0,.10,.10))*vec3(.62,.72,2.2))-.20)*.5; s=smin(s,hood,.06); float hd=(length(h*vec3(1.05,1.25,.62))-.165)*.75; s=smin(s,hd,.05);
  s-=.010*max(0.,sin(atan(p.z,p.x)*22.)*sin(p.y*30.)); res=vec2(s*.72,8.); vec3 ey=vec3(abs(h.x)-.10,h.y-.055,h.z-.115); res=pick(res,vec2(length(ey)-.032,5.)); float crest=max((length(h*vec3(1.6,1.,1.)-vec3(0,.17,-.04))-.09)*.6,abs(h.x)-.02); res=pick(res,vec2(crest,5.)); res=pick(res,vec2(length(p-vec3(0,.86,0))-W*.36,6.)); res=pick(res,vec2(cyl(p-vec3(0,.03,0),.035,W*1.32)-.02,0.));
 }
 return res;}
vec2 kelp(vec3 p,vec4 b){ // a stalk with long blades, each lifted by a small bladder
 float H=b.x,L0=b.y,n=b.w,y=p.y; float up=smoothstep(0.,1.3,y); p.x-=(sin(y*1.25+n*6.3)*.13+b.z*y)*up; p.z-=cos(y*1.05+n*4.1)*.10*up; float st=max(length(p.xz)-mix(.034,.014,clamp(y/H,0.,1.)),max(y-H,-y)); vec2 res=vec2(st*.8,0.);
 float sp=.235; float i0=floor(y/sp); for(int k=-2;k<=1;k++){ float i=i0+float(k); float y0=(i+.5)*sp; if(y0<.16||y0>H-.02) continue; float h=fract(sin(i*12.99+n*78.2)*43758.5),h2=fract(h*57.3); float an=i*3.14159+(h-.5)*1.7+n*.6; vec3 l=p-vec3(0,y0,0); l.xz=rot(an)*l.xz; float L=L0*(.75+.5*h2)*(1.-.42*y0/H); 
  float bl=length(l-vec3(.045,.02,0.))-.026; float u=l.x/L; l.y-=l.x*(.55+.5*h)+l.x*l.x/L*(.35*h2-.10); l.z-=sin(u*5.2+h*6.3)*.075*u; l.yz=rot(.95+.45*sin(h*9.)+.5*sin(u*3.+h*5.))*l.yz; float w=.092*pow(max(u,.001),.30)*pow(max(1.-u,0.),.75)+.003; float d=max(max(abs(l.y)-.010,abs(l.z)-w),max(l.x-L,.03-l.x)); res=pick(res,vec2(min(d*.42,bl),d*.42<bl?1.+clamp(abs(l.z)/max(w,.01),0.,.95):3.)); }
 return res;}
vec2 coral(vec3 p,int t,vec4 a,vec4 b){ // the material: which colour of the palette (whole part) and how near a tip or rim (the rest)
 float H=b.x,W=b.y,n=b.w,hue=floor(b.z+.5); p.xz=rot(a.w)*p.xz; float d=1e3,tip=0.;
 if(t==60){ // branching like antlers
  float len=H*.30,r=W; vec3 q=p; for(int i=0;i<6;i++){float f=float(i); float c=length(q-vec3(0,clamp(q.y,0.,len),0))-r*(1.-.18*clamp(q.y/len,0.,1.)); if(c<d) tip=(f+clamp(q.y/len,0.,1.))/6.; d=smin(d,c,r*.7); q.y-=len; q.xz=rot(1.9+n*3.+f*1.3)*q.xz; q.x=abs(q.x)-r*.15; q.xy=rot(.50+.16*sin(n*9.+f*2.))*q.xy; len*=.80; r*=.80;} d-=(vn(p*24.)-.5)*.016;
 } else if(t==61){ // a brain coral
  vec3 q=p/vec3(1.,.80,1.); float v=fbm(p*2.1/W*.55+n*7.); float ridge=abs(fract(v*8.)-.5)*2.; d=(length(q)-W)*.85-.030*smoothstep(.15,.75,ridge)-(fbm(p*2.+n)-.5)*.10*W; tip=ridge*.55; d=max(d,-p.y-.02);
 } else if(t==62){ // tubes, open at the top
  for(int i=0;i<6;i++){float f=float(i),h1=fract(sin(f*17.3+n*91.)*437.5),h2=fract(h1*37.7); float an=f*1.047+h1*.7; float R=W*(i==0?0.:1.45); vec3 q=p-vec3(cos(an)*R,0.,sin(an)*R); float h=H*(i==0?1.:.45+.5*h2); q.x-=cos(an)*q.y*.20*(i==0?0.:1.); q.z-=sin(an)*q.y*.20*(i==0?0.:1.); float l=length(q.xz); float rr=W*(.52+.24*smoothstep(0.,h,q.y)+.035*sin(q.y*26.)); float o=max(l-rr,max(q.y-h,-q.y)); float hole=max(l-rr*.66,h*.45-q.y); float c=max(o,-hole); if(c<d) tip=hole<.03?.93:.75*smoothstep(h*.55,h,q.y); d=min(d,c-.012);} 
 } else if(t==63){ // a sea fan
  p.z+=.16*sin(p.x*2.1+n*6.)-.10*p.y; vec2 q=vec2(p.x,p.y-.06); float l=length(q),an=atan(q.x,q.y); float rim=H*(.86+.14*sin(an*5.+n*6.)+.10*(vn(vec3(an*4.,n*9.,0.))-.5)); float body=max(max(abs(p.z)-.030,l-rim),abs(an)*l-1.25*l); float rib=abs(sin(an*(7.+floor(l*3.5)*3.)+sin(l*5.+n*3.)*.6))*l*.16; float net=vn(vec3(q*13.,n*3.)); float hole=min(rib-.030,(net-.40)*.10); d=max(body,min(hole,.05)); d=min(d,length(p.xz)-.055+max(p.y-.35,0.)); d=min(d,max(abs(length(vec2(l-rim+.02,p.z)))-.036,abs(an)-1.25)); tip=smoothstep(rim*.55,rim,l)*.9; d*=.6;
 } else if(t==64){ // tables, one above the other
  for(int i=0;i<3;i++){float f=float(i),h1=fract(sin(f*7.7+n*53.)*917.3); vec3 q=p-vec3((h1-.5)*W*.5,H*(.34+.32*f),(fract(h1*9.)-.5)*W*.4); float l=length(q.xz),an=atan(q.z,q.x); float R=W*(1.-.20*f)*(1.+.10*sin(an*3.+n*9.+f)); q.y-=.09*W*sin(an*6.+f*2.+n*5.)*pow(l/R,2.)+.16*l*l/R; float c=max(abs(q.y)-.030-.012*vn(p*17.),l-R); if(c<d) tip=smoothstep(.72,1.,l/R)*.9; d=min(d,c*.75);} float st=length(p.xz)-W*.16*(1.+.8*smoothstep(H*.3,0.,p.y)); d=smin(d,max(st,p.y-H*.98),.05); d=max(d,-p.y);
 } else if(t==65){ // an anemone
  float col=max(length(p.xz)-W*(.50+.12*smoothstep(0.,H*.4,p.y)),max(p.y-H*.34,-p.y))-.03; d=col; tip=.1; for(int k=0;k<3;k++){float f=float(k),m=9.+4.*f; float an=atan(p.z,p.x)+f*.35+n; float ia=floor(an/6.28318*m+.5); float a0=ia/m*6.28318; float h1=fract(sin(ia*13.7+f*5.1+n*31.)*571.3); vec2 e=vec2(cos(a0-f*.35-n),sin(a0-f*.35-n)); vec3 q=vec3(dot(p.xz,e),p.y-H*.30,dot(p.xz,vec2(-e.y,e.x))); float hh=H*(.42+.30*h1)*(1.12-.18*f); float y=clamp(q.y,0.,hh),u=y/hh; float x=W*(.14+.20*f)+W*(.30+.32*f)*u*u+.05*sin(u*5.+h1*9.); float c=length(vec3(q.x-x,q.y-y,q.z-.05*sin(u*4.+h1*6.)))-mix(.052,.036,u)-.020*smoothstep(.86,1.,u); if(c<d) tip=u*.95; d=min(d,c*.62);}
 } else { // reef rock
  vec3 q=p/vec3(1.,.50,.85); d=(length(q)-W)*.5-(fbm(p*2.6+n)-.45)*.34; d=max(d,-p.y); tip=.2;
 }
 return vec2(d*.8,hue+clamp(tip,0.,.95));}
vec2 thing(vec3 p,vec4 a,vec4 b){
 p.xz-=a.xy; int t=int(a.z+.5); if(t>=60) return coral(p,t,a,b); if(t>=50) return kelp(p,b); if(t>=40) return naga(p,t,a,b); if(t>=30) return building(p,t,a,b); float H=b.x,W=b.y,n=b.w;
 float rough=(fbm(p*3.1+n*5.)-.5);
 vec2 res=vec2(1e3,0.);
 if(t==0){ // column, broken or whole
  p.xz=rot(a.w)*p.xz; p.xy=rot(b.z)*p.xy; float s=shaft(p,H,W);
  float cut=p.y-H-(vn(vec3(p.xz*5.,n))-.5)*.5*step(H,2.35)-dot(p.xz,vec2(cos(n*9.),sin(n*9.)))*1.0*step(H,2.35);
  s=smax(s,cut,.03); s=max(s,-p.y); s+=rough*.05; 
  for(int k=1;k<4;k++){float y=float(k)*.62; s=max(s,min(.014-abs(p.y-y),length(p.xz)-W*.80));} 
  float base=min(box(p-vec3(0,.07,0),vec3(W*1.55,.09,W*1.55),.03),cyl(p-vec3(0,.2,0),.035,W*1.28)-.03);
  s=min(s,base+rough*.05);
  if(H>2.35){float cap=min(cyl(p-vec3(0,H+.02,0),.05,W*1.2)-.03,box(p-vec3(0,H+.17,0),vec3(W*1.6,.09,W*1.6),.03)); s=min(s,cap+rough*.07);}
  res=vec2(s*.72,0.);
 } else if(t==1){ // fallen shaft
  p.y-=W*.86; p.xz=rot(a.w)*p.xz; p.xy=rot(b.z)*p.xy; vec3 q=vec3(p.y,p.x+H*.5,p.z); 
  float s=shaft(q,H,W); s=smax(s,abs(p.x)-H*.5-(vn(vec3(p.yz*6.,n+floor(p.x)))-.5)*.34,.03); s+=rough*.06;
  s=max(s,min(.016-abs(p.x+.1),length(p.yz)-W*.80)); res=vec2(s*.72,0.);
 } else if(t==2){ // block or slab
  p.xz=rot(a.w)*p.xz; p.y-=H*.5; p.xy=rot(b.z)*p.xy; vec3 e=vec3(W,H*.5,W*(.45+.4*fract(n*3.3)));
  float s=box(p,e,.035)+rough*.11; s=max(s,-(length(p-e*vec3(sign(sin(n*7.)),1.,1.))-.17-.1*fract(n*9.)-rough*.3)); 
  if(H>.3){vec3 g=abs(p)-e+vec3(.09); float band=max(abs(abs(p.y)-e.y+.11)-.018,-(min(e.x-abs(p.x),e.z-abs(p.z))+.0)+ -.02); s=max(s,-max(band,-.0-.0+0.)-.0*g.x);} res=vec2(s*.8,0.);
 } else if(t==3){ // broken arch
  p.xz=rot(a.w)*p.xz; float R=W*1.0,T=.2; vec3 q=p; float s=1e3;
  s=box(q-vec3(-R,H*.5,0),vec3(T,H*.5,T*1.05),.03);
  s=min(s,box(q-vec3(R,H*.34,0),vec3(T,H*.34,T*1.05),.03)+max(0.,(q.y-H*.62)*0.)); 
  s=min(s,box(q-vec3(-R,.08,0),vec3(T*1.45,.09,T*1.45),.03)); s=min(s,box(q-vec3(R,.08,0),vec3(T*1.45,.09,T*1.45),.03));
  s=min(s,box(q-vec3(-R,H,0),vec3(T*1.35,.07,T*1.35),.03));
  vec3 c=q-vec3(0,H+.05,0); float l=length(c.xy); float an=atan(c.y,c.x); // from pi (left) to a broken end
  float ring=max(max(abs(l-R)-T,abs(c.z)-T),-c.y); ring=max(ring,(1.02+.25*fract(n*5.)-an)*l*.9+(vn(c*7.)-.5)*.2);
  float seg=an*5.2; ring=max(ring,-(abs(fract(seg)-.5)*l*.19-.010)-max(0.,T*.9-abs(l-R))*0.-step(abs(c.z),T*.93)*.02);
  s=min(s,ring); s+=rough*.07; res=vec2(s*.75,0.);
 } else if(t==4){ // stairs to nowhere
  p.xz=rot(a.w)*p.xz; float s=1e3; for(int k=0;k<6;k++){float f=float(k); float w=.17; float top=H*(f+1.)/6.; 
   float o=sin(n*7.+f*2.)*.03; s=min(s,box(p-vec3(-W+f*w*2.*W/1.+o,top*.5,o),vec3(w*W+.02,top*.5,.36),.02));}
  s=max(s,-(length(p.xy-vec2(W*.55,H*.12))-H*.32)); s+=rough*.07; res=vec2(s*.8,0.);
 } else if(t==5){ // a great fallen head with too many eyes
  p.xz=rot(a.w)*p.xz; p.y-=W*.72; p.xy=rot(b.z)*p.xy; vec3 q=p/vec3(.88,1.22,.95); float s=(length(q)-W)*.85; s=smin(s,(length((p-vec3(0,-W*.78,W*.42))/vec3(1.,.8,.9))-W*.42)*.8,.16);
  s=smin(s,box(p-vec3(0,-W*.10,W*.93),vec3(W*.10,W*.36,W*.22),.05),.10); // nose
  s=smin(s,box(p-vec3(0,W*.34,W*.82),vec3(W*.58,W*.07,W*.16),.05),.10); // brow
  s=smax(s,-(box(p-vec3(0,-W*.68,W*.95),vec3(W*.34,W*.07,W*.5),.03)),.05); // mouth
  s=max(s,p.y-W*1.02+(vn(p*5.)-.5)*.3); s+=rough*.07; res=vec2(s*.75,0.);
  for(int k=0;k<5;k++){vec2 e=k==0?vec2(-.40,.06):k==1?vec2(.40,.06):k==2?vec2(-.44,.70):k==3?vec2(.44,.70):vec2(0.,.86); vec3 d=normalize(vec3(e.x,e.y*.82,.9)); vec3 c=d*vec3(.88,1.22,.95)*W*.92;
   vec3 o=p-c; res.x=smin(res.x,(length(o*vec3(.72,1.2,1.))-W*.25)*.8,.05); float eye=length(o-d*W*.10)-W*.185; res=pick(res,vec2(eye,2.));}
 } else if(t==10){ // twisted monolith, broader above than below
  p.xy=rot(b.z)*p.xy; float tw=(fract(n*3.7)-.5)*1.5; p.xz=rot(a.w+p.y*tw)*p.xz; float g=W*(.62+.42*p.y/H); 
  float s=max(max(abs(p.x)-g,abs(p.z)-g*.72),-p.y); float cap=dot(p-vec3(0,H,0),normalize(vec3(.75*sign(fract(n*5.)-.5),1.,.35))); s=smax(s,cap,.02);
  s=smax(s,(abs(p.x)+abs(p.z)*1.15)-g*1.42,.02); s+=(fbm(p*2.6+n)-.5)*.055; 
  float lines=abs(fract(p.y*3.2+n)-.5)/3.2-.014; float inset=max(lines,-(g*.8-abs(p.x))); float f=step(.35,fract(floor(p.y*3.2+n)*.37+n)); 
  float gro=max(abs(fract(p.y*3.2+n)-.5)/3.2-.016,abs(p.x)-g*.72); s=max(s,-max(gro,-s-.05)*1.-(1.-f)*.2); res=vec2(s*.62,0.);
  if(-s>-.03&&gro<.01&&f>.5) res.y=1.;
 } else if(t==11){ // a square ring, twisted into itself
  p.y-=H*.52; p.xy=rot(b.z)*p.xy; p.xz=rot(a.w)*p.xz; float R=H*.40; float an=atan(p.y,p.x); float cr=max(abs(p.x),abs(p.y)); float sq=mix(length(p.xy),cr,.55);
  vec2 q=vec2(sq-R,p.z); q=rot(an*.75+n)*q; float s=max(abs(q.x),abs(q.y))-W*.62; s+=(fbm(p*2.6+n)-.5)*.05; float gr=max(abs(abs(q.x)-W*.3)-.018,-(W*.56-abs(q.y))); 
  s=max(s,-max(gr,-s-.045)); res=vec2(s*.55,gr<.004&&s>-.03?1.:0.);
 } else if(t==12){ // eye bulging out of the stone: x,z where, height H, size W, facing us
  vec3 c=p-vec3(0,H,0); vec3 d=normalize(vec3(b.z,.32,1.)); float lid=(length(c*vec3(.72,1.1,.9))-W*1.18)*.8; vec3 e=c-d*W*.5; 
  float slit=max(abs(c.y-d.y*W*.9)-W*.62*(1.-pow(abs(c.x-d.x*W)/(W*1.5),2.)),0.); lid=smax(lid,-(max(slit*0.+abs(e.y)-W*.58*max(0.,1.-pow(e.x/(W*1.12),2.)),-(dot(c,d)-W*.42))),.03);
  lid+=(fbm(p*5.+n)-.5)*.03; res=vec2(lid*.75,0.); res=pick(res,vec2(length(e*vec3(.92,1.,1.))-W*.72,2.));
 } else if(t==20){ // black smoker
  p.xz+=vec2(sin(p.y*2.1+n*6.),cos(p.y*1.7+n*4.))*.07*p.y; p.xy=rot(b.z)*p.xy; float y=p.y/H; float l=length(p.xz);
  float r=W*(1.0*pow(max(1.-y,0.),2.6)+.40-.10*y)+W*.12*sin(p.y*6.+n*5.+vn(p*2.)*5.); r+=W*.16*smoothstep(.80,.97,y);
  float a2=atan(p.z,p.x); float s=l-r-(fbm(vec3(cos(a2)*1.5,p.y*1.6,sin(a2)*1.5)*1.9+n)-.5)*W*.80; 
  s-=(vn(vec3(cos(a2)*3.,p.y*1.1,sin(a2)*3.)*1.6+n*2.)-.5)*.10; s=smax(s,p.y-H-(vn(p*6.)-.5)*.09,.05); s=max(s,-p.y); float hole=max(l-r*.62,H*.80-p.y); s=smax(s,-hole,.04); res=vec2(s*.5,0.);
  if(hole<.03) res.y=3.;
 } else if(t==21){ // crusty mound
  vec3 q=p/vec3(1.,.42,.8); float s=(length(q)-W)*.4-(fbm(p*3.5+n)-.45)*.22; s=max(s,-p.y); res=vec2(s*.7,0.);
 }
 return res;}
vec2 lids(vec3 p,int i){ // an eye in the stone: at eye_at, w its size, looking at us
 float W=eye_at[i].w,n=item_b[i].w; vec3 c=p-eye_at[i].xyz; float dl=item_b[i].z; c.xy=rot(dl)*c.xy; vec3 d=normalize(vec3(0.,.42,1.)); c.yz=rot(.52)*c.yz;
 float ball=length(c)-W*.80; float lid=length(c*vec3(.66,.98,.95))-W*1.02; float open=W*.60*max(0.,1.-pow(abs(c.x)/(W*1.02),2.)); lid=smax(lid,-max(abs(c.y)-open,-c.z+W*.1),.035);
 float ridge=length(vec2(length(c*vec3(.70,1.05,1.))-W*1.0,abs(c.y)-open-W*.10))-W*.07; lid+=(fbm(p*6.+n)-.5)*.035; return pick(vec2(lid*.75,0.),vec2(ball,2.));}
vec2 mapped(vec3 p,bool eyes_now){vec2 r=vec2(1e3,0.); for(int i=0;i<count;i++){if(item_a[i].z>11.5&&item_a[i].z<12.5) continue; vec2 o=item_a[i].xy; float reach=max(item_b[i].x,item_b[i].y)*1.35+.55; float far=length(p-vec3(o.x,min(item_b[i].x*.5,1.),o.y))-reach; if(far>.6){r=pick(r,vec2(far,0.));continue;} r=pick(r,thing(p,item_a[i],item_b[i]));} if(eyes_now) for(int i=0;i<count;i++){if(item_a[i].z<11.5||item_a[i].z>12.5) continue; float far=length(p-eye_at[i].xyz)-eye_at[i].w*1.7; if(far>.35) continue; vec2 e=lids(p,i); if(e.y<.5) {float s=smin(r.x,e.x,.10); r=vec2(s,r.x<e.x?r.y:0.);} else r=pick(r,e);} return r;}
vec2 map(vec3 p){return mapped(p,true);}
vec3 normal(vec3 p){vec2 e=vec2(.004,0);return normalize(vec3(map(p+e.xyy).x-map(p-e.xyy).x,map(p+e.yxy).x-map(p-e.yxy).x,map(p+e.yyx).x-map(p-e.yyx).x));}
float shade(vec3 p,vec3 l){float s=1.,t=.05;for(int i=0;i<44;i++){float d=map(p+l*t).x;s=min(s,9.*d/t);t+=clamp(d,.02,.18);if(s<.01||t>4.)break;}return clamp(s,0.,1.);}
float occ(vec3 p,vec3 n){float o=0.,w=1.;for(int i=1;i<6;i++){float h=.05*float(i)*float(i)*.45+.02;o+=(h-map(p+n*h).x)*w;w*=.72;}return clamp(1.-1.6*o,0.,1.);}
void vertex(){ // where each eye sits: on the stone's face, as seen from here
 vec3 d=normalize(vec3(0,-sin(PITCH),-cos(PITCH)));
 for(int i=0;i<14;i++){ eye_at[i]=vec4(0.); if(i>=count||item_a[i].z<11.5||item_a[i].z>12.5) continue; vec3 o=vec3(item_a[i].x,item_b[i].x,0.)-d*5.; float t=0.; bool on=false; for(int k=0;k<160;k++){float h=mapped(o+d*t,false).x; if(h<.003){on=true;break;} t+=h; if(t>9.) break;} vec3 at=on?o+d*(t+item_b[i].y*.42):vec3(item_a[i].x,item_b[i].x,item_a[i].y); eye_at[i]=vec4(at,item_b[i].y);}
}
void fragment(){
 vec2 uv=(UV-vec2(.5,.826))*vec2(wide,-wide); vec3 d=normalize(vec3(0,-sin(PITCH),-cos(PITCH))); vec3 up=vec3(0,cos(PITCH),-sin(PITCH));
 vec3 o=vec3(uv.x,0,0)+up*uv.y-d*6.; float t=0.; vec2 hit=vec2(1e3,0.); bool on=false; float ground=-o.y/d.y;
 for(int i=0;i<190;i++){hit=map(o+d*t);if(hit.x<.0022){on=true;break;}t+=hit.x;if(t>ground+.4||t>12.)break;}
 vec3 L=normalize(vec3(-.62,.95,.55)); vec4 outc=vec4(0.);
 if(on&&t<ground+.02){
  vec3 p=o+d*t; vec3 n=normal(p); float m=hit.y;
  float sh=shade(p+n*.012,L),ao=occ(p,n); if(kind==4){sh=mix(sh,1.,.35);ao=mix(ao,1.,.45);} float dif=(kind==4?mix(max(dot(n,L),0.),abs(dot(n,L)),.85):max(dot(n,L),0.))*sh; float sky=.5+.5*n.y; float back=max(dot(n,normalize(vec3(.8,.25,-.35))),0.);
  float g1=fbm(p*2.2+4.),g2=fbm(p*9.),pit=smoothstep(.60,.75,vn(p*21.))*.5+smoothstep(.62,.8,vn(p*11.+3.))*.5;
  vec3 c; vec3 glow=vec3(0.);
  if(kind==0){ c=mix(vec3(.40,.50,.46),vec3(.74,.80,.72),g1); c=mix(c,vec3(.55,.52,.42),smoothstep(.5,.75,fbm(p*1.3+9.))*.45); c*=.78+.44*g2; c*=1.-.38*pit;
   float moss=smoothstep(.45,.95,n.y*.75+g1*.55)*smoothstep(.30,.6,fbm(p*3.7+2.)); c=mix(c,vec3(.17,.33,.22)*(.7+.8*g2),moss*.78);
   float streak=smoothstep(.55,.8,vn(vec3(p.x*9.,p.y*1.2,p.z*9.)))*(1.-abs(n.y)); c*=1.-.34*streak;
   float crack=1.-smoothstep(.0,.035,abs(fbm(p*2.7+11.)-.5)); c*=1.-.55*crack*step(.42,g1); float ember=crack*smoothstep(.56,.70,vn(p*1.1+5.)); glow+=vec3(.35,1.,.5)*ember*.55; for(int i=0;i<count;i++){int ty=int(item_a[i].z+.5); if(ty<30||ty>36||ty==31||ty==35) continue; float H=item_b[i].x,W=item_b[i].y; vec3 q=vec3(item_a[i].x,ty==36?H*1.02:H*.16,item_a[i].y); glow+=vec3(.22,1.,.42)*exp(-length((p-q)*(ty==36?vec3(1.):vec3(1.,.8,1.)))*(ty==36?9.:4.6/max(W,.4)))*.55;} c=mix(c,vec3(.25,.34,.28),smoothstep(.35,.0,p.y)*.35);
  } else if(kind==1){ c=mix(vec3(.15,.25,.23),vec3(.40,.55,.48),g1); c*=.68+.64*g2; c*=1.-.3*pit; c=mix(c,vec3(.48,.62,.52),smoothstep(.55,.95,n.y)*.45); 
   float vein=1.-smoothstep(.0,.022,abs(fbm(p*1.7+3.)-.5)); glow+=vec3(.3,1.,.5)*vein*smoothstep(.5,.72,vn(p*1.3+2.))*.45; if(m>.5&&m<1.5){c*=.25; glow+=vec3(.28,1.,.48)*.62;}
  } else if(kind==3){ vec3 jade=mix(vec3(.13,.36,.31),vec3(.42,.68,.54),g1); jade=mix(jade,vec3(.74,.86,.72),smoothstep(.58,.70,fbm(p*vec3(2.2,4.4,2.2)+2.))*.60); float vein2=1.-smoothstep(.0,.028,abs(fbm(p*2.4+13.)-.5)); jade*=1.-.45*vein2; jade*=.66+.68*g2; jade*=1.-.35*pit; jade=mix(jade,vec3(.10,.20,.17),(1.-ao)*.7+smoothstep(.30,.0,p.y)*.30); float moss2=smoothstep(.72,1.,n.y)*smoothstep(.42,.62,fbm(p*3.1)); c=mix(jade,vec3(.16,.40,.36),moss2*.5);
   vec3 rf=reflect(d,n); if(m>4.5&&m<5.5){c=mix(vec3(.52,.34,.10),vec3(.92,.70,.28),smoothstep(.3,.7,g2)); c=mix(c,vec3(.20,.36,.26),smoothstep(.52,.70,fbm(p*5.+3.))*.45+(1.-ao)*.5); glow+=vec3(1.,.80,.38)*(pow(max(dot(rf,L),0.),14.)*sh*1.1+.16*max(rf.y,0.));} else if(m>5.5&&m<6.5){c=mix(vec3(.80,.72,.66),vec3(.72,.80,.78),.5+.5*sin(n.y*5.+n.x*3.)); glow+=vec3(1.,.92,.74)*(.16+.26*max(dot(n,-d),0.))+vec3(1.)*pow(max(dot(rf,L),0.),30.)*.7;} else if(m>6.5&&m<7.5){c=vec3(.05,.13,.15);} else {glow+=vec3(.7,1.,.86)*pow(max(dot(rf,L),0.),20.)*sh*.32; if(m>7.5) c*=vec3(.78,1.0,.92);} 
   for(int i=0;i<count;i++){int ty=int(item_a[i].z+.5); float H=item_b[i].x,W=item_b[i].y; vec3 q=vec3(item_a[i].x,0.,item_a[i].y); if(ty==40||ty==44) q.y=H+W*.9; else if(ty==41) q.y=H+.27; else if(ty==43) q.y=.86; else continue; if(m<5.5||m>6.5) glow+=c*vec3(1.,.92,.72)*exp(-length(p-q)*3.4)*1.3;}
  } else if(kind==5){ int ci=int(floor(m)); float e=fract(m)/.95; vec3 k=ci==0?vec3(.93,.38,.42):ci==1?vec3(.96,.56,.22):ci==2?vec3(.58,.36,.80):ci==3?vec3(.95,.78,.30):ci==4?vec3(.88,.26,.52):ci==5?vec3(.30,.74,.62):ci==6?vec3(.93,.84,.70):vec3(.52,.46,.42);
   c=k*(.62+.50*g1)*(.80+.40*g2); c=mix(c,c*vec3(.55,.42,.52),smoothstep(.55,.0,p.y)*.45); c*=1.-.25*pit; c=mix(c,mix(k,vec3(1.,.97,.88),.72),smoothstep(.62,.95,e)*(ci==7?0.:.75)); if(ci<7) glow+=k*k*.10; else {float al=smoothstep(.50,.66,fbm(p*3.4+5.)); c=mix(c,vec3(.74,.34,.42),al*.55); c=mix(c,vec3(.46,.52,.30),smoothstep(.55,.70,fbm(p*4.1+15.))*.6);} 
  } else if(kind==4){ float hgt=clamp(p.y/3.,0.,1.); vec3 low=vec3(.10,.24,.13),high=vec3(.72,.55,.17); c=mix(low,vec3(.30,.42,.13),smoothstep(0.,.40,hgt)); c=mix(c,high,smoothstep(.25,.95,hgt+(g1-.5)*.6)*.9); c*=.72+.56*g2; if(m<.5) c=mix(vec3(.16,.22,.09),vec3(.46,.38,.13),hgt); else if(m<2.){ float e=m-1.; c*=.90+.16*e; c+=vec3(.16,.14,.04)*(1.-smoothstep(.0,.10,e))-vec3(.05)*smoothstep(.10,.16,e)*(1.-smoothstep(.16,.30,e)); glow+=c*vec3(.75,.95,.35)*max(dot(-n,L),0.)*sh*.55+c*.16; } else c=vec3(.66,.58,.24);
  } else { c=mix(vec3(.15,.12,.15),vec3(.40,.31,.33),g1); c*=.7+.6*g2; c*=1.-.35*pit; float y=p.y; c=mix(c,vec3(.72,.52,.30),smoothstep(.52,.72,fbm(p*2.9+6.))*.62); c=mix(c,vec3(.86,.80,.70),smoothstep(.60,.74,fbm(vec3(p.x*3.,p.y*1.4,p.z*3.)+1.))*.7);
   float crack=1.-smoothstep(.0,.03,abs(fbm(vec3(p.x*2.6,p.y*1.5,p.z*2.6)+8.)-.5)); glow+=vec3(1.,.36,.08)*crack*smoothstep(.50,.68,vn(p*1.5+1.))*1.1;
   for(int i=0;i<count;i++){ if(item_a[i].z>19.5&&item_a[i].z<20.5){float q=length(p-vec3(item_a[i].x,item_b[i].x,item_a[i].y)); glow+=vec3(1.,.42,.12)*exp(-q*5.5)*.55;}} if(m>2.5) glow+=vec3(1.,.55,.18)*1.25;}
  vec3 light=vec3(1.0,.97,.88)*dif*1.45+vec3(.30,.44,.47)*sky*ao*.95+vec3(.20,.42,.46)*back*ao*.35;
  vec3 col=c*light*(.45+.55*ao)+glow*(.55+.45*ao); float rim=pow(1.-max(dot(n,-d),0.),3.); col+=vec3(.35,.55,.52)*rim*.18*sky;
  if(kind<2&&m>1.5&&m<2.5){ // the eye itself: n is its own direction from the ball's middle
   vec3 e=normalize(-d+vec3(.0,-.12,0)); vec3 r=normalize(cross(vec3(0,1,0),e)); vec3 u=cross(e,r); vec2 q=vec2(dot(n,r),dot(n,u)); float l=length(q);
   vec3 iris=mix(vec3(.75,1.,.62),vec3(.10,.62,.30),smoothstep(.05,.55,l)); iris*=.8+.35*sin(atan(q.y,q.x)*19.); vec3 white=vec3(.62,.78,.60)*(.35+.75*dif+.4*sky); col=mix(iris*1.25,white,smoothstep(.55,.60,l)); col*=1.-.75*smoothstep(.50,.555,l)*(1.-smoothstep(.565,.62,l));
   col=mix(vec3(.01,.03,.02),col,smoothstep(.10,.15,abs(q.x)+q.y*q.y*.32)); col+=vec3(1.)*smoothstep(.13,.06,length(q-vec2(-.2,.22)))*.9; col*=.55+.45*ao;}
  col=pow(clamp(col,0.,1.),vec3(.80)); outc=vec4(col,1.);
 } else { vec3 p=o+d*ground; float near=map(p).x; if(near<1.6){float sh=shade(p+vec3(0,.01,0),L); float a=occ(p,vec3(0,1,0)); float edge=smoothstep(1.9,1.2,length(p.xz*vec2(1.,1.25))); outc=vec4(vec3(.01,.04,.05),clamp((1.-sh)*.42+(1.-a)*.55,0.,.72)*edge);
  }
  if(kind==2){ vec3 q=vec3(p.x,0.,p.z); float far=length(q.xz*vec2(.90,1.36)); float ragged=fbm(q*1.5+seed); float cover=smoothstep(1.92,1.22,far+(ragged-.5)*1.5); if(cover>.003){ float sh=shade(p+vec3(0,.01,0),L); float ao=occ(p,vec3(0,1,0)); float v=fbm(q*1.35+seed*.7); float line=abs(v-.5); float crack=1.-smoothstep(.0,.020,line); float rise=(fbm(q*1.35+seed*.7+vec3(-.03,0.,-.03))-v)*5.+(fbm(q*7.+vec3(-.02,0.,-.02))-fbm(q*7.))*3.2; vec3 c=vec3(.175,.135,.165)*(.70+.65*fbm(q*4.6))*(1.+rise); c=mix(c,vec3(.36,.29,.20),smoothstep(.56,.74,fbm(q*2.6+9.))*.55); c*=mix(.45,1.,smoothstep(.0,.05,line)); float hot=smoothstep(.50,.66,vn(q*1.15+seed+4.))*smoothstep(1.7,.6,far); vec3 col=c*(.42+.95*sh)*(.45+.55*ao)+vec3(1.,.40,.10)*crack*hot*.95+vec3(.50,.13,.03)*smoothstep(.085,.0,line)*hot*.35; col=pow(clamp(col,0.,1.),vec3(.80)); outc=vec4(col,cover*.97);} } }
 if(kind==2&&smoke){ // the smoke above each mouth
  for(int i=0;i<count;i++){ if(item_a[i].z<19.5||item_a[i].z>20.5) continue; float H=item_b[i].x; vec3 m=vec3(item_a[i].x,H,item_a[i].y); m.x+=-sin(H*2.1+item_b[i].w*6.)*.07*H+sin(item_b[i].z)*H; vec2 s=vec2(m.x,dot(m,up)); vec2 q=uv-s; if(q.y<-.05) continue;
   float up2=q.y; float drift=sin(up2*2.3+item_b[i].w*5.)*.13*up2+up2*.12; float w=item_b[i].y*.42+up2*.30; float x=(q.x-drift)/w; vec3 np=vec3(q.x*2.6,q.y*1.9,item_b[i].w*9.+seed); float f=fbm(np+vec3(fbm(np*1.4)*1.3)); float dens=smoothstep(1.05,.25,abs(x)+(f-.5)*1.5)*smoothstep(1.35,.25,up2+(f-.5)*.7)*smoothstep(-.05,.08,q.y);
   float lit=clamp(.55+(fbm(np+vec3(-.28,.30,0.))-f)*-2.6-x*.16,0.,1.); vec3 sm=mix(vec3(.20,.18,.25),vec3(.66,.62,.72),lit); sm+=vec3(1.,.40,.12)*exp(-up2*7.)*.55; float al=dens*.80; outc=vec4(mix(outc.rgb*outc.a,sm,al)+0.*sm,outc.a+al*(1.-outc.a)); outc.rgb=outc.a>0.001?outc.rgb/ (al+(1.-al)*1.):vec3(0.); }}
 COLOR=outc;}
