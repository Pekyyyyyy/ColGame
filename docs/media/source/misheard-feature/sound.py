from pathlib import Path
from functools import lru_cache
import numpy as np
from scipy import signal
from scipy.io import wavfile
import subprocess, math
D=Path(__file__).resolve().parent; ROOT=D.parents[1]; OLD=D.parent/'misheard'; A=ROOT/'assets'
FF=r'E:/Videos/Tools/ffmpeg/bin/ffmpeg.exe'
sr=48000; length=69
t=np.arange(sr*length)/sr
master=np.zeros((len(t),2),dtype=np.float32)
musicbus=np.zeros_like(master)
rng=np.random.default_rng(108)
pack=ROOT/'build/asset-downloads/impact/Audio'
@lru_cache(64)
def decode(path,ch=1):
    return np.frombuffer(subprocess.check_output([FF,'-v','error','-i',str(path),'-ar',str(sr),'-ac',str(ch),'-f','f32le','-']),'<f4').reshape(-1,ch)
def mix(a,start,amp=1,pan=0,bus=master):
    a=np.asarray(a).reshape(-1,1);i=round(start*sr);n=min(len(a),len(bus)-i)
    bus[i:i+n]+=a[:n]*amp*np.array([math.cos((pan+1)*math.pi/4),math.sin((pan+1)*math.pi/4)])
def normalized(a):return a/max(.0001,np.abs(a).max())
def trimmed(a):
    a=a.ravel();on=np.flatnonzero(np.abs(a)>.012*np.abs(a).max())
    return a[max(0,on[0]-530):min(len(a),on[-1]+1400)]
def ramp(pts):return np.interp(t,[a for a,b in pts],[b for a,b in pts]).astype(np.float32)
def score(path,pts,offset=0):
    a=decode(path,2);i0=round(offset*sr);music=np.tile(a,(int((len(t)+i0)//len(a))+2,1))[i0:i0+len(t)]
    musicbus[:]+=music*ramp(pts)[:,None]
score(A/'audio/battle.ogg',[(0,.56),(2.8,.5),(3.8,.14),(6.7,.17),(9.95,.38),(10.25,0),(26.68,0),(26.84,.76),(33,.9),(36,.7),(37.95,.22),(40,.46),(45,.7),(47,.36),(48.5,.18),(51,.16),(54.6,.6),(55.55,.66),(56,0),(69,0)],7.5)
score(A/'audio/menu.ogg',[(0,.47),(2.87,.52),(3.65,0),(9.98,0),(10.23,.62),(12,.53),(13.88,.8),(14.03,0),(15.86,0),(16.01,.49),(18.85,.47),(19.14,.07),(21.55,.12),(22.74,.66),(22.83,0),(24.54,0),(24.65,.29),(26.74,.09),(26.85,.63),(29.85,.49),(30.2,0),(56.87,0),(57.35,.4),(59,.32),(61.9,.35),(62.4,.04),(64.87,.11),(65.17,1.25),(68.55,1.15),(68.98,0)],.72)
def sfx(name,start,amp,pan=0,rate=1,folder=pack):
    raw=trimmed(decode(folder/name))
    if rate!=1:raw=signal.resample_poly(raw,100,round(100*rate))
    mix(normalized(raw),start,amp,pan)
def noise_sweep(start,dur,gain,pan,down=False):
    sec=np.arange(round(dur*sr))/sr;q=sec/dur
    n=signal.sosfilt(signal.butter(2,[530,5300],fs=sr,btype='bandpass',output='sos'),rng.normal(0,1,len(q)))
    env=np.sin(q*np.pi)**1.65
    a=(n*.55+np.sin(2*np.pi*(72*sec+250*sec*sec/dur))*.16)*env*(1-.57*q if down else (.31+.7*q))
    mix(normalized(a),start,gain,pan)
def pluck(at,f,duration,gain,pan):
    z=np.arange(round(duration*sr))/sr
    env=(1-np.exp(-z/.007))*np.exp(-z/(duration*.23))
    a=(np.sin(2*np.pi*f*z)+.22*np.sin(4*np.pi*f*z)+.17*np.sin(6*np.pi*f*z))*env
    mix(normalized(a),at,gain,pan,bus=musicbus)
voices=[('rule',.31,-.08,.69,1.03),('shh',5.46,-.41,.48,.98),('right',7.86,-.08,.64,.99),('rabbit',10.29,-.29,.68,.94),('sure',11.13,-.29,.67,.96),('tin',17.48,-.25,.62,.94),('me',20.43,-.71,.68,1.07),('again',24.82,-.33,.67,1.04),('climb',30.58,.19,.65,1.10),('tail',35.03,.29,.68,1.12),('plan',38.76,-.32,.65,.99),('ears',46.66,.36,.65,1.06),('wait',50.53,-.25,.63,.96),('piggy',59.53,.28,.65,1.02),('last',62.84,-.20,.69,1.03)]
duck=np.ones(len(t),np.float32)
for name,start,p,g,rate in voices:
    folder=D if (D/(name+'.wav')).exists() else OLD
    a=trimmed(decode(folder/(name+'.wav')))
    a=signal.resample_poly(a,100,round(rate*100))
    a=signal.sosfilt(signal.butter(2,[110,7850],fs=sr,btype='bandpass',output='sos'),a)
    a=normalized(a)
    mix(a,start,g,p)
    end=start+len(a)/sr
    duck=np.minimum(duck,ramp([(0,1),(max(0,start-.09),1),(start,.43),(end,.43),(end+.27,1),(69,1)]))
for i,(at,p,g) in enumerate([(4.22,.74,.62),(4.98,.82,.59),(6.44,.72,.56),(7.75,.65,.62),(8.57,.68,.50),(9.43,.69,.49),(17.02,.25,.34),(19.67,-.72,.45),(20.13,-.81,.52),(30.24,-.09,.38),(30.69,-.04,.34),(34.92,-.51,.36),(35.38,-.43,.42),(35.92,-.32,.45),(36.46,-.2,.43),(43.00,.40,.51),(44.32,.65,.54),(45.79,.78,.55),(46.60,.70,.51),(47.50,.78,.53),(48.91,.71,.57),(49.91,.71,.51),(50.71,.75,.47),(51.55,.79,.47),(52.39,.84,.5),(53.21,.77,.52),(54.02,.73,.4),(63.23,-.8,.25)]):
    sfx('footstep_grass_%03d.ogg'%(i%5),at,g,p,1+.035*((i%3)-1))
for at,p,g,rate in [(14.02,.40,.83,.88),(14.27,.55,.52,1.08),(14.78,.70,.34,1.29),(15.85,.21,.60,.90),(16.11,.19,.35,1.12),(16.35,.2,.18,1.30),(42.77,.05,.45,1.18),(43.12,.3,.33,1.32),(43.57,.48,.22,1.19),(45.9,.76,.19,1.18),(64.63,.64,.48,1.09)]:
    sfx('impactTin_medium_003.ogg',at,g,p,rate)
for at,pan in [(22.83,-.13),(56.08,.03)]:
    sfx('impactPunch_heavy_001.ogg',at,.84,pan)
    sfx('body_02.ogg',at+.025,.47,pan,folder=A/'feedback/audio')
for at,p,g in [(23.94,.73,.43),(32.23,.02,.29),(36.98,-.03,.55),(57.52,.77,.56),(65.22,.03,.58)]:
    sfx('impactWood_medium_000.ogg',at,g,p,.87)
for at,dur,gain,pan in [(3.1,.68,.16,0),(12.84,1.12,.40,.17),(21.92,.85,.42,-.5),(26.45,.42,.32,0),(31.79,.64,.25,-.1),(36.48,.47,.36,-.22),(42.40,.47,.23,.3),(49.54,.5,.16,0),(54.87,1.15,.46,.22),(56.39,.67,.28,.67),(65.01,.27,.24,0)]:
    noise_sweep(at,dur,gain,pan)
for at,f,g in [(16.17,294,.21),(16.49,392,.14),(16.81,330,.13),(19.31,196,.14),(19.85,233,.17),(20.34,349,.16),(24.80,147,.14),(26.79,147,.23),(27.12,220,.21),(27.44,294,.17),(37.42,117,.21),(39.03,165,.13),(40.52,196,.14),(46.42,294,.20),(47.18,349,.12),(49.72,147,.15),(50.50,147,.15),(51.30,147,.17),(52.10,147,.19),(53.00,147,.20),(53.79,175,.23),(54.58,196,.22),(55.37,220,.22),(58.97,311,.16),(61.18,294,.14),(62.58,196,.15),(65.21,196,.21),(65.51,247,.18),(65.8,294,.19)]:
    pluck(at,f,.48,g,.12*math.sin(at))
master+=musicbus*duck[:,None]
master=np.tanh(master*1.3)
master*=.91/max(.001,np.abs(master).max())
wavfile.write(D/'soundtrack.wav',sr,(mat:=np.round(master*32767).astype('int16')))
