#!/usr/bin/env python3
"""Generates every sound in Audio/ from scratch (no samples). Run: python3 Tools/make_audio.py  (needs numpy, scipy, ffmpeg)"""
import numpy as np, subprocess, os
from scipy.signal import butter, sosfilt, fftconvolve
SR=32000; rng=np.random.default_rng(13); OUT=os.path.join(os.path.dirname(__file__),'..','Audio')
T=lambda d: np.arange(int(SR*d))/SR
def filt(x,lo=None,hi=None,o=2):
    if lo: x=sosfilt(butter(o,lo,'hp',fs=SR,output='sos'),x)
    if hi: x=sosfilt(butter(o,hi,'lp',fs=SR,output='sos'),x)
    return x
noise=lambda d: rng.normal(0,1,int(SR*d))
def env(n,a,r,p=2.0):
    t=np.arange(n)/SR; d=n/SR; return np.minimum(t/max(a,1e-4),1)*np.clip((d-t)/r,0,1)**p
def sweep(f0,f1,d,k=1.0):
    t=T(d); f=f1+(f0-f1)*np.exp(-t*k*6/d); return np.sin(2*np.pi*np.cumsum(f)/SR)
def verb(x,d=1.2,mix=.25,hi=3500):
    t=T(d); ir=filt(rng.normal(0,1,len(t))*np.exp(-t*5/d),200,hi); ir/=np.sqrt((ir**2).sum())
    w=fftconvolve(x,ir); y=np.zeros(len(w)); y[:len(x)]=x*(1-mix); return y+w*mix
def mixin(buf,x,at,g=1.0):
    i=int(at*SR); n=min(len(x),len(buf)-i)
    if n>0: buf[i:i+n]+=x[:n]*g
def save(name,x,peak=.85,sat=1.0):
    x=np.tanh(x/np.max(np.abs(x))*sat); x=x/np.max(np.abs(x))*peak
    p=subprocess.run(['ffmpeg','-y','-loglevel','error','-f','f32le','-ar',str(SR),'-ac','1','-i','-','-c:a','libvorbis','-q:a','4',os.path.join(OUT,name+'.ogg')],input=x.astype('<f4').tobytes(),check=True)
def loopable(x,f=1.0):  # cross-fade the tail into the head so the loop has no seam
    n=int(SR*f); r=np.linspace(0,1,n); y=x[:-n].copy(); y[:n]=x[:n]*np.sqrt(r)+x[-n:]*np.sqrt(1-r); return y
growl=lambda f,d,r=.6: filt((np.sign(np.sin(2*np.pi*f*T(d)+3*np.sin(2*np.pi*f*.37*T(d))))*.5+noise(d)*r)*(1+.6*np.sin(2*np.pi*23*T(d))),60,900)

# --- play ---
d=.10; save('pass',filt(noise(d),900,5000)*env(len(T(d)),.001,.09,3)*.6+sweep(520,240,d)*env(len(T(d)),.001,.1,2)*.7,.6)
d=.28; save('slapshot',filt(noise(d),300,6000)*env(len(T(d)),.0005,.12,4)+sweep(260,55,d,2)*env(len(T(d)),.001,.26,2)*1.1,.9,2)
d=.42; x=filt(noise(d),200,7000)*env(len(T(d)),.0005,.2,4)+sweep(320,42,d,2)*env(len(T(d)),.001,.4,2)*1.4; save('onetimer',verb(x,.5,.15),.95,2.5)
d=.22; save('pad_save',filt(noise(d),80,1300)*env(len(T(d)),.001,.2,4)+sweep(170,70,d,2)*env(len(T(d)),.001,.2,2),.8,1.6)
for i in range(3):
    d=.38; x=filt(noise(d),60,1900+i*350)*env(len(T(d)),.0005,.3,4)+sweep(150-i*15,38,d,2)*env(len(T(d)),.001,.34,2)*1.3
    for _ in range(4): c=filt(noise(.02),1500,7000)*env(len(T(.02)),.0005,.02,2); mixin(x,c,rng.uniform(.01,.12),.5)
    save('hit_%d'%(i+1),x,.95,2.6)
d=.34; x=filt(noise(d),150,2600)*env(len(T(d)),.0005,.26,3)+sweep(210,85,d,2)*env(len(T(d)),.001,.2,2); save('boards',verb(x,.6,.2),.75,1.5)
d=.9; t=T(d); save('post_ping',sum(a*np.sin(2*np.pi*f*t)*np.exp(-t*k) for f,a,k in[(1480,1,6),(2390,.7,8),(3710,.45,11),(5230,.25,16)]),.7)
d=.55; t=T(d); tr=1+.35*np.sin(2*np.pi*38*t); save('whistle',verb((np.sin(2*np.pi*2750*t)+.6*np.sin(2*np.pi*2890*t)+filt(noise(d),2000,6000)*.15)*tr*env(len(t),.01,.1,1),.5,.18),.5)
d=.13; save('skate',filt(noise(d),2200,8000)*env(len(T(d)),.03,.1,2),.35)
d=.34; save('skate_stop',filt(noise(d),1500,7500)*env(len(T(d)),.01,.3,1.6),.55)
# --- goal horn: three detuned brass stacks ---
d=2.1; t=T(d); x=np.zeros(len(t))
for f in(116.5,146.8,174.6,233.1):
    for dt in(-.5,0,.6): x+=np.tanh(3*np.sin(2*np.pi*(f+dt)*t+.02*np.sin(2*np.pi*5*t)))*.3
save('goal_horn',verb(filt(x,80,2600)*env(len(t),.05,.35,1),1.4,.25),.85,1.3)
# --- crowd of the dead: many wandering moans over filtered noise ---
def moans(d,n,lo=70,hi=210,bright=900):
    x=np.zeros(int(SR*d)); t_all=len(x)
    for _ in range(n):
        L=rng.uniform(1.0,2.6); t=T(L); f=rng.uniform(lo,hi)*(1+.10*np.sin(2*np.pi*rng.uniform(.3,1.1)*t+rng.uniform(0,6))+.1*(t/L-.5)*rng.choice([-1,1]))
        ph=2*np.pi*np.cumsum(f)/SR; v=sum(np.sin(ph*k)/k**1.1 for k in range(1,9)); v=filt(v,120,bright*rng.uniform(.6,1.4))*env(len(t),.35,.7,1)
        i=rng.integers(0,t_all); idx=(i+np.arange(len(v)))%t_all; x[idx]+=v*rng.uniform(.3,1)
    return x
d=9; bed=filt(noise(d),90,700)*.5; bed*=1+.25*np.sin(2*np.pi*T(d)/9*2); save('amb_crowd',loopable(bed/np.std(bed)*.5+(lambda m:m/np.std(m))(moans(d,46))*.55,1.2),.6)
d=2.8; r=filt(noise(d),200,1900); m=moans(d,70,110,330,1700); e=env(int(SR*d),.25,1.9,1.3); save('crowd_roar',verb((r/np.std(r)*.7+m/np.std(m))*e,1.2,.2),.85,1.3)
d=1.7; r=filt(noise(d),150,1100); m=moans(d,34,80,190,900); e=env(int(SR*d),.2,1.2,1.3); save('crowd_groan',(r/np.std(r)*.4+m/np.std(m))*e,.65)
d=11; w=noise(d); t=T(d); lo=filt(w,120,420); hi=filt(w,420,900); save('amb_wind',loopable(lo*(1+.6*np.sin(2*np.pi*t/5.0))+hi*.5*np.clip(np.sin(2*np.pi*t/3.67),0,1)**2,1),.55)
# --- power-ups ---
d=1.05; x=growl(62,d)*env(int(SR*d),.02,.8,1)+sweep(60,420,d,-.35)[:int(SR*d)]*env(int(SR*d),.3,.3,1)*.0+np.sin(2*np.pi*np.cumsum(np.linspace(70,330,int(SR*d)))/SR)*env(int(SR*d),.1,.3,1)*.6; mixin(x,sweep(190,34,.6,2)*env(int(SR*.6),.001,.55,2),0,1.6); save('unstoppable_start',verb(x,.9,.2),.95,2)
d=1.2; x=growl(49,d,.8)*env(int(SR*d),.05,.9,1)+np.sin(2*np.pi*np.cumsum(np.linspace(260,62,int(SR*d)))/SR)*env(int(SR*d),.02,.7,1)*.7; save('rival_start',verb(x,1.2,.3),.9,2)
d=.16; save('unstoppable_warn',(np.sin(2*np.pi*523*T(d))+.5*np.sin(2*np.pi*784*T(d)))*env(int(SR*d),.005,.13,2),.5)
d=.7; save('unstoppable_end',np.sin(2*np.pi*np.cumsum(np.linspace(260,70,int(SR*d)))/SR)*env(int(SR*d),.01,.6,1.5)+filt(noise(d),200,1200)*env(int(SR*d),.01,.5,2)*.4,.6)
bell=lambda f,d:sum(a*np.sin(2*np.pi*f*r*T(d))*np.exp(-T(d)*k) for r,a,k in[(.5,.6,1.1),(1,1,1.6),(1.19,.55,2.1),(1.5,.35,2.6),(2,.5,3),(2.74,.25,4.5),(3.76,.12,7)])
save('ready',verb(bell(392,1.1),.8,.25),.55)
save('bell',verb(bell(146.8,3.2),1.8,.3),.7)
def organ(f,d,a=.02,r=.12):
    t=T(d); return sum(g*np.sin(2*np.pi*f*h*t+.6*np.sin(2*np.pi*5.6*t)*.05*h) for h,g in[(1,1),(2,.7),(3,.35),(4,.4),(6,.15),(8,.12)])*env(len(t),a,r,1)
x=np.zeros(int(SR*1.9))
for i,(f,l) in enumerate([(220,.14),(261.6,.14),(311.1,.14),(440,.26),(311.1,.14),(440,.75)]): mixin(x,organ(f,l),[0,.15,.30,.45,.74,.90][i])
save('organ_charge',verb(x,1,.25),.6)
# --- interface: bone clicks ---
def bone(f,d=.07): return (np.sin(2*np.pi*f*T(d))*np.exp(-T(d)*70)+.5*np.sin(2*np.pi*f*2.71*T(d))*np.exp(-T(d)*110)+filt(noise(d),2500)*np.exp(-T(d)*220)*.25)
save('ui_move',bone(880,.06),.35)
x=np.zeros(int(SR*.22)); mixin(x,bone(620),0); mixin(x,bone(930),.06); save('ui_ok',x,.5)
x=np.zeros(int(SR*.22)); mixin(x,bone(700),0); mixin(x,bone(430),.06); save('ui_back',x,.45)
# --- music ---
N=lambda m:440*2**((m-69)/12)
def kick(): return sweep(130,42,.26,2.4)*env(int(SR*.26),.001,.24,2)
def snare(): return filt(noise(.2),900,6500)*env(int(SR*.2),.001,.18,3)
def hat(): return filt(noise(.05),6500)*env(int(SR*.05),.001,.045,3)
def bass(m,d): t=T(d); f=N(m); return filt(np.tanh(2.2*(np.sin(2*np.pi*f*t)+.5*np.sign(np.sin(2*np.pi*f*t)))),35,520)*env(len(t),.004,.06,1)
def pluck(m,d=.5): t=T(d); f=N(m); return (np.sin(2*np.pi*f*t)+.4*np.sin(2*np.pi*2*f*t)+.25*np.sin(2*np.pi*3.01*f*t))*np.exp(-t*7)
def wrap(x,n):  # fold reverb tails back to the start: seamless loop
    y=x[:n].copy(); tail=x[n:]
    while len(tail): k=min(len(tail),n); y[:k]+=tail[:k]; tail=tail[k:]
    return y
# menu: slow 3/4 graveyard waltz in D minor
bpm=92; b=60/bpm; bars=16; L=bars*3*b; x=np.zeros(int(SR*(L+4)))
roots=[38,38,34,33, 38,43,45,38, 41,36,34,33, 43,38,45,38]; thirds={38:3,34:4,33:4,43:3,45:4,41:4,36:4}
mel=[(74,2),(77,1),(76,2),(74,1),(70,2),(74,1),(69,3),(74,2),(77,1),(79,2),(77,1),(76,2),(73,1),(74,3),(77,2),(81,1),(79,2),(76,1),(77,2),(74,1),(73,3),(79,2),(77,1),(74,2),(77,1),(76,1),(73,1),(69,1),(74,3)]
for i,r in enumerate(roots):
    t0=i*3*b; mixin(x,organ(N(r),b*1.0),t0,.34); th=thirds[r]
    for q in(1,2):
        for s in(12,12+th,19): mixin(x,organ(N(r+s),b*.55,.01,.1),t0+q*b,.085)
at=0
for m,l in mel: mixin(x,pluck(m,1.1)+.5*pluck(m+12,1.1),at*b,.34); at+=l
save('music_menu',wrap(verb(x,1.6,.28),int(SR*L)),.7)
# match: driving 132 bpm, A minor, leaves room for effects
bpm=132; b=60/bpm; bars=16; L=bars*4*b; x=np.zeros(int(SR*(L+3)))
prog=[33,33,33,33,29,29,31,31,33,33,33,33,29,31,28,28]
for i,r in enumerate(prog):
    t0=i*4*b
    for q in range(4): mixin(x,kick(),t0+q*b,.9); mixin(x,hat(),t0+(q+.5)*b,.28)
    for q in(1,3): mixin(x,snare(),t0+q*b,.42)
    if i%4==3: [mixin(x,snare(),t0+(3+k*.25)*b,.2+.07*k) for k in range(4)]
    for k,s in enumerate([0,0,12,0,0,10,12,7]): mixin(x,bass(r+s,b*.46),t0+k*.5*b,.42)
    if i>=4:
        for k,s in enumerate([0,3 if r in(33,28) else 4,7,12,7,3 if r in(33,28) else 4]): mixin(x,pluck(r+36+s,.3),t0+[0,.75,1.5,2,2.75,3.5][k]*b,.13)
    if i>=8 and i%2==0:
        for s in(24,31,36): mixin(x,organ(N(r+s),b*3.2,.3,.8),t0,.055)
save('music_match',wrap(verb(x,.8,.10),int(SR*L)),.75,1.3)
print('done')
