import numpy as np, wave, sys
SR=22050
rng=np.random.default_rng(3)
def band(x, lo, hi):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR)
    m=((f>=lo)&(f<=hi)).astype(float)
    # soft edges
    m=np.convolve(m,np.hanning(41)/np.hanning(41).sum(),'same')
    return np.fft.irfft(X*m,len(x))
def save(name,x):
    x=x/np.max(np.abs(x))*0.8
    w=wave.open(name,'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((x*32767).astype(np.int16).tobytes()); w.close()
def loopify(x, fade=SR):
    # crossfade end into start for a seamless loop
    a=x[:fade].copy(); b=x[-fade:]
    t=np.linspace(0,1,fade)
    x=x[:-fade].copy(); x[:fade]=a*t+b*(1-t); return x

# ---------- MUSIC: tango-ish, original ----------
BPM=96; beat=60/BPM; bar=4*beat
def note(n): return 440*2**((n-69)/12)
def env(n, a=0.02, r=0.1, sus=1.0):
    e=np.ones(n)*sus; ka=max(1,int(a*SR)); kr=max(1,int(r*SR))
    e[:ka]=np.linspace(0,sus,ka); e[-kr:]*=np.linspace(1,0,kr); return e
def bandoneon(freq, dur, vel=1.0):
    n=int(dur*SR); t=np.arange(n)/SR
    vib=1+0.004*np.sin(2*np.pi*5.2*t)
    ph=np.cumsum(freq*vib)/SR
    y=np.zeros(n)
    for k,a in [(1,1),(2,0.55),(3,0.42),(4,0.25),(5,0.2),(6,0.12),(7,0.08),(8,0.05)]:
        y+=a*np.sin(2*np.pi*k*ph)
    # reed beating (two reeds slightly detuned)
    ph2=np.cumsum(freq*1.003*vib)/SR
    y+=0.5*np.sin(2*np.pi*ph2)+0.25*np.sin(4*np.pi*ph2)
    return y*env(n,0.04,0.08)*vel
def piano(freq, dur, vel=1.0):
    n=int(dur*SR); t=np.arange(n)/SR
    y=sum(a*np.sin(2*np.pi*freq*k*t)*np.exp(-t*(2.5+k*1.5)) for k,a in [(1,1),(2,0.5),(3,0.25),(4,0.12)])
    return y*env(n,0.004,0.05)*vel
def mix(buf,sig,t0):
    i=int(t0*SR); j=min(len(buf),i+len(sig)); buf[i:j]+=sig[:j-i]
# progression (A minor): Am Am Dm E7 | Am F E7 Am  x2 with variation
prog=[('Am',[57,60,64]),('Am',[57,60,64]),('Dm',[50,57,62,65]),('E7',[52,56,59,62]),
      ('Am',[57,60,64]),('F',[53,57,60]),('E7',[52,56,59,62]),('Am',[57,60,64])]
roots={'Am':45,'Dm':50,'E7':40,'F':41}
bars=len(prog)*2
L=bars*bar+1.0
mus=np.zeros(int(L*SR)+SR)
# melody: original phrase over each chord (scale degrees of A harmonic minor)
mel=[[76,74,72,71],[72,None,69,None],[74,77,76,74],[71,None,68,71],
     [72,71,69,72],[77,76,74,72],[71,72,74,71],[69,None,None,None],
     [81,79,77,76],[77,None,74,None],[74,76,77,79],[80,None,76,None],
     [77,76,74,72],[72,74,77,76],[74,72,71,68],[69,None,None,None]]
for b in range(bars):
    name,ch=prog[b%8]; t0=b*bar
    r=roots[name]
    # habanera bass: dotted-8th, 16th, 8th, 8th
    for off,dn,n in [(0,0.75,r),(0.75,0.25,r+7),(1.0,0.5,r+12),(2.0,0.75,r),(2.75,0.25,r+7),(3.0,0.5,r+12)]:
        mix(mus,piano(note(n),dn*beat*1.6,0.9),t0+off*beat)
    # marcato chords on 1-2-3-4 (piano)
    for q in range(4):
        for n in ch: mix(mus,piano(note(n+12),0.18,0.28 if q%2 else 0.4),t0+q*beat)
    # bandoneon melody
    ph=mel[b%16]
    for q,n in enumerate(ph):
        if n is None: continue
        dur=beat
        k=q+1
        while k<4 and ph[k] is None: dur+=beat; k+=1
        mix(mus,bandoneon(note(n-12),dur*0.95,0.55),t0+q*beat)
mus=mus[:int(bars*bar*SR)]
# old radio color: bandpass + slight saturation + crackle
mus=band(mus,180,4500)
mus=np.tanh(mus/np.max(np.abs(mus))*1.6)
crack=(rng.random(len(mus))<0.0006)*rng.normal(0,0.25,len(mus))
mus=mus+band(crack,800,6000)*0.6+band(rng.normal(0,1,len(mus)),2000,6000)*0.004
save('/tmp/audio/tango.wav',mus)

# ---------- AMBIENCE: murmur, clinks, fridge hum, distant street ----------
D=70; n=D*SR; t=np.arange(n)/SR
amb=np.zeros(n)
# murmur: several "voices" = noise through formant bands with syllabic AM
for v in range(9):
    f1=rng.uniform(300,700); f2=rng.uniform(900,2000)
    src=rng.normal(0,1,n)
    voz=band(src,f1*0.8,f1*1.2)+0.6*band(src,f2*0.85,f2*1.15)
    sil=np.clip(np.sin(2*np.pi*rng.uniform(3,5)*t+rng.uniform(0,6))*0.5+0.5,0,1)
    talk=(band(rng.normal(0,1,n),0.05,0.35)>0).astype(float)
    talk=np.convolve(talk,np.ones(SR//4)/(SR//4),'same')
    amb+=voz*sil*talk*rng.uniform(0.5,1.0)
amb=band(amb,150,3000)
amb=amb/np.max(np.abs(amb))*0.5
# occasional laughter-ish bursts = louder voice segment
# clinks of cutlery/glass
for k in range(int(D*0.7)):
    t0=rng.uniform(0,D-1); f=rng.uniform(2200,5200)
    m=int(0.25*SR); tt=np.arange(m)/SR
    c=(np.sin(2*np.pi*f*tt)+0.5*np.sin(2*np.pi*f*2.71*tt))*np.exp(-tt*rng.uniform(18,35))*rng.uniform(0.05,0.18)
    mix(amb,c,t0)
# fridge hum + street
amb+=0.02*np.sin(2*np.pi*100*t)+0.012*np.sin(2*np.pi*50*t)
street=band(rng.normal(0,1,n),60,400)
street*=0.5+0.5*np.clip(np.sin(2*np.pi*t/13.0),-0.2,1)
amb+=street/np.max(np.abs(street))*0.12
amb=loopify(amb)
save('/tmp/audio/ambiente.wav',amb)
print("ok", len(mus)/SR, len(amb)/SR)
