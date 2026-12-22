# Eigene, prozedural berechnete Landschaften (kein Fotomaterial)
import numpy as np, cv2
import os; os.makedirs("bilder",exist_ok=True)
W,H=1080,1920
rng=np.random.default_rng(7)
def lerp(a,b,t): return a+(b-a)*t
def grad(stops,h=H):
    ys=np.linspace(0,1,h); p=[s[0] for s in stops]
    c=np.stack([np.interp(ys,p,[int(s[1][i:i+2],16)/255 for s in stops]) for i in (1,3,5)],-1)
    return np.repeat(c[:,None,:],W,1).astype(np.float32)
def fbm(w,h,fx,fy,okt=6,seed=0,pers=.5):
    r=np.random.default_rng(seed); out=np.zeros((h,w),np.float32); a=1;s=0
    for o in range(okt):
        gx,gy=int(fx*2**o)+3,int(fy*2**o)+3
        n=r.random((gy,gx)).astype(np.float32)
        out+=a*cv2.resize(n,(w,h),interpolation=cv2.INTER_CUBIC); s+=a; a*=pers
    return out/s
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def ridge(base,amp,f,seed,okt=8,pers=.5):
    r=np.random.default_rng(seed); y=np.zeros(W); a=1
    for o in range(okt):
        n=int(f*2**o)+3; p=r.random(n); x=np.linspace(0,n-2.001,W); i=x.astype(int); t=x-i
        if o>1: v=p[i]*(1-t)+p[i+1]*t
        else: t=t*t*(3-2*t); v=p[i]*(1-t)+p[i+1]*t
        y+=a*(v-.5); a*=pers
    return base-amp*y
Y,X=np.mgrid[0:H,0:W].astype(np.float32)
def col(h): return np.array([int(h[i:i+2],16)/255 for i in (1,3,5)],np.float32)
def layer(img,top,c1,c2,depth,soft=1.5):
    m=np.clip((Y-top[None,:].astype(np.float32))/soft,0,1)[...,None]
    t=np.clip((Y-top[None,:].astype(np.float32))/depth,0,1)[...,None]
    return img*(1-m)+(col(c1)*(1-t)+col(c2)*t)*m
def clouds(img,seed,y0,y1,c_lit,c_dark,dens=.5,fx=2,fy=7,k=1.):
    n=fbm(W,H,fx+1,fy,8,seed,.52); wx=(fbm(W,H,3,5,4,seed+500)-.5)*420; wy=(fbm(W,H,4,6,4,seed+501)-.5)*150
    n=cv2.remap(n,X+wx,Y+wy,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REFLECT)
    n2=cv2.GaussianBlur(np.roll(n,30,0),(0,0),10)
    m=ss(dens-.05,dens+.2,n)*ss(y0-.12,y0+.05,Y/H)*(1-ss(y1-.14,y1,Y/H))*k
    lit=np.clip(.45+(cv2.GaussianBlur(n,(0,0),4)-n2)*3.2,0,1)[...,None]
    return img*(1-m[...,None])+(col(c_dark)*(1-lit)+col(c_lit)*lit)*m[...,None]
def stars(img,n,ymax,seed):
    r=np.random.default_rng(seed); s=np.zeros((H,W),np.float32)
    for _ in range(n):
        x,y=r.integers(2,W-2),int(r.random()**1.2*ymax*H)+2; b=r.random()**4
        cv2.circle(s,(int(x),y),1 if b<.6 else 2,float(.25+.75*b),-1,cv2.LINE_AA)
    s=s+cv2.GaussianBlur(s,(0,0),3)*.8
    return img+s[...,None]*(1-ss(ymax*.5,ymax,Y/H))[...,None]*np.array([.92,.96,1],np.float32)
def trees(img,base,hmin,hmax,n,c,seed,blur=0,boden=False):
    r=np.random.default_rng(seed); m=np.zeros((H,W),np.uint8)
    for x in r.uniform(-20,W+20,n):
        h=r.uniform(hmin,hmax)*(1 if r.random()>.1 else 1.25); b=base[int(np.clip(x,0,W-1))]+r.uniform(0,20); top=b-h
        ws=h*r.uniform(.15,.21); L=[];R=[]; k=int(max(14,h/9))
        for i in range(k):
            t=i/k; w=ws*(t**.85)*r.uniform(.75,1.1); y=top+h*t
            L+= [(x-w*.35,y),(x-w-1,y+h/k*1.1)]; R+=[(x+w*.35,y),(x+w*r.uniform(.85,1.1)+1,y+h/k*1.1)]
        pts=np.array([(x,top-h*.03)]+R+([(x+h*.018,y),(x+h*.018,y+h*.09),(x-h*.018,y+h*.09),(x-h*.018,y)] if boden else [(x+ws*.2,H),(x-ws*.2,H)])+L[::-1])*8
        cv2.fillPoly(m,[pts.astype(np.int32)],255,cv2.LINE_AA,3)
    m=m.astype(np.float32)/255
    if blur: m=cv2.GaussianBlur(m,(0,0),blur)
    return img*(1-m[...,None])+col(c)*m[...,None]
def fog(img,y,th,c,seed,k=.8):
    n=fbm(W,H,2,10,5,seed); m=np.exp(-((Y/H-y)/th)**2)*(.45+.9*n)*k
    return img*(1-np.clip(m,0,1)[...,None])+col(c)*np.clip(m,0,1)[...,None]
def save(name,img):
    v=1-.22*(((X/W-.5)*1.5)**2+((Y/H-.5)*1.1)**2)[...,None]
    img=img*v+rng.normal(0,.010,(H,W,1)).astype(np.float32)
    o=(np.clip(img,0,1)*255).astype(np.uint8)[...,::-1]
    cv2.imwrite(f"bilder/{name}.jpg",o,[cv2.IMWRITE_JPEG_QUALITY,84])

# 1 Nebelberge, blaue Stunde
im=grad([(0,"#16283c"),(.3,"#3d5a70"),(.5,"#a99a94"),(.6,"#d9b59a"),(1,"#8b8f96")])
im=clouds(im,3,.02,.45,"#a9a5a8","#2f4659",.5,2,8,.65)
for i,(b,a,f,c1,c2) in enumerate([(.56,330,1.6,"#8d929e","#c3aea4"),(.63,330,1.8,"#66788a","#a79f9f"),(.71,300,2.,"#42586b","#7d868f"),(.80,260,2.3,"#263c4d","#4c5f6d")]):
    im=layer(im,ridge(b*H,a,f,20+i),c1,c2,330); im=fog(im,b+.1,.045,"#c9b6ab" if i<2 else "#8c98a2",i+40,.6)
r=ridge(.9*H,150,2,31); im=layer(im,r,"#12222d","#0a151d",200); im=trees(im,r,60,150,110,"#0e1c26",5)
save("nebelberge",im)

# 2 Kueste am Abend
hz=int(.56*H)
im=grad([(0,"#1d2f45"),(.25,"#40506a"),(.42,"#a0747a"),(.52,"#e2a070"),(.56,"#f3c48c"),(1,"#f3c48c")])
im=clouds(im,12,0,.55,"#e6a583","#34405a",.47,2,9,.85)
sun=np.exp(-(((X-.68*W)/210)**2+((Y-hz+8)/120)**2)); im+=sun[...,None]*np.array([.42,.26,.10],np.float32)
sky=im[:hz].copy(); refl=cv2.resize(sky[::-1],(W,H-hz)); 
wn=np.zeros((H-hz,W),np.float32); yy=(np.arange(H-hz)/(H-hz))[:,None]
n=fbm(W,H-hz,3,90,5,77,.6); p=(1/(yy*3+.12)); 
rows=np.clip(((1-1/(1+yy*4))*1.25*(H-hz)).astype(int),0,H-hz-1)[:,0]
wn=fbm(W,H-hz,5,60,5,78,.62)[rows[::-1]][::-1] if False else fbm(W,H-hz,4,70,5,78,.62)
refl=cv2.GaussianBlur(refl,(0,0),12)*(.62-.38*yy[...,None])
w=(wn-.5)*(.5+yy); sea=refl*(1+w[...,None]*1.9)+np.array([.01,.03,.05],np.float32)
gl=np.exp(-((X[:H-hz]-.68*W)/(60+300*yy))**2)*ss(.52,.66,wn)*(1-yy*.75); sea+=gl[...,None]*np.array([.75,.5,.28],np.float32)
im[hz:]=sea
c=np.concatenate([ridge(.535*H,120,2,9)[:int(W*.42)]+np.linspace(0,75,int(W*.42))**1.02,np.full(W-int(W*.42),H*2)])
m=((Y>=c[None,:])&(Y<hz+3)).astype(np.float32); m=cv2.GaussianBlur(m,(0,0),1)[...,None]; im=im*(1-m)+col("#2a3346")*m
save("kueste",im)

# 3 Sternennacht ueber See
im=grad([(0,"#070d1c"),(.35,"#142440"),(.56,"#38506a"),(.62,"#6b7d88"),(1,"#6b7d88")])
band=np.exp(-(((X-W*.5)*.75+(Y-H*.28)*.55)/210)**2)*fbm(W,H,4,7,6,91,.6); im+=band[...,None]*np.array([.30,.30,.42],np.float32)*(1-ss(.35,.58,Y/H))[...,None]
im=stars(im,1500,.6,4)
hz=int(.64*H)
for i,(b,a,c1) in enumerate([(.59,170,"#3a4f63"),(.62,130,"#1c2e40")]): im=layer(im,ridge(b*H,a,1.8,60+i),c1,c1,200)
im=trees(im,np.full(W,hz-2.),25,70,150,"#0c1825",8)
up=im[:hz][::-1]; ref=cv2.resize(up,(W,int(hz*1.0)))[:H-hz]; ref=cv2.GaussianBlur(ref,(0,0),sigmaX=2,sigmaY=9)
n=fbm(W,H-hz,3,60,4,33); im[hz:]=ref*(.62+.35*(n-.5))[...,None]
im=fog(im,.64,.012,"#6f828f",9,.5); save("sternennacht",im)

# 4 Nebelwald
im=grad([(0,"#5d7470"),(.4,"#8fa39c"),(.7,"#a9b5ab"),(1,"#6f7f78")]); im=fog(im,.2,.2,"#b5c0b8",2,.5)
for i,(b,h0,h1,n,c) in enumerate([(.55,120,230,90,"#8a9d97"),(.64,170,320,70,"#667d77"),(.75,230,430,52,"#435b56"),(.88,320,620,34,"#253b38"),(1.03,420,800,17,"#101f1e")]):
    r=ridge(b*H,140,1.4,80+i,4); im=layer(im,r,c,c,200); im=trees(im,r,h0,h1,n,c,90+i,max(0,2-i*.7)); 
    if i<4: im=fog(im,b+.05,.06,"#aebbb3",70+i,.75-.1*i)
save("nebelwald",im)

# 5 Duenen
im=grad([(0,"#2a3a52"),(.3,"#76707e"),(.48,"#d59f7e"),(.55,"#eebd8d"),(1,"#eebd8d")]); im=clouds(im,55,.02,.42,"#c99c8e","#4e566a",.55,2,12,.5)
for i,(b,a,c1,c2) in enumerate([(.55,90,"#c18d72","#a87763"),(.61,170,"#a56f58","#81564b"),(.70,240,"#7e4f44","#573a38"),(.82,300,"#50343a","#2c2029")]):
    r=ridge(b*H,a,1.1+i*.15,130+i,3,.35); im=layer(im,r,c1,c2,330)
    rr=ridge(b*H+60,a*1.3,1.3,150+i,3,.35); d=np.maximum(r,rr)
    m=np.clip((Y-d[None,:])/40,0,1)*np.exp(-np.maximum(Y-d[None,:],0)/420)*(Y>=r[None,:]); im=im*(1-.42*m[...,None])
    rip=np.sin((Y-r[None,:]*.8+fbm(W,H,3,4,3,170+i)*160)*(.42-.07*i)); im*=1+(rip*.025*(Y>r[None,:]))[...,None]
save("duenen",im)

# 6 Polarlicht im Winter
im=grad([(0,"#07111f"),(.4,"#10283a"),(.62,"#2a4a5a"),(1,"#2a4a5a")]); im=stars(im,900,.6,14)
for j,(cy,amp,k,c) in enumerate([(.36,170,.75,(.16,.72,.52)),(.27,130,.42,(.18,.45,.62))]):
    x=np.arange(W); cv=cy*H+amp*np.sin(x/W*5.2+j*2)+60*np.sin(x/W*11+j)
    st=cv2.GaussianBlur(np.random.default_rng(j+5).random((1,W)).astype(np.float32),(0,0),7)[0]; st=(st-st.min())/(np.ptp(st))
    d=cv[None,:]-Y; a=np.where(d>0,np.exp(-d/(170+260*st[None,:])),np.exp(d/22))*(.35+.65*st[None,:])*k
    a=cv2.GaussianBlur(a.astype(np.float32),(0,0),3); im+=a[...,None]*np.array(c,np.float32)
for i,(b,a,c1,c2) in enumerate([(.64,260,"#4e6e80","#35505f"),(.72,190,"#7892a0","#4d6877")]): im=layer(im,ridge(b*H,a,1.9,200+i),c1,c2,240)
r=ridge(.80*H,90,1.2,210,4); im=layer(im,r,"#9db4c0","#54707f",420); im=trees(im,r+8,60,150,40,"#1c3541",43,0,True); im=trees(im,r+130,120,300,16,"#0e2029",47,0,True)
save("polarlicht",im)


