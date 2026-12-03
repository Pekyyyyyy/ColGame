from pathlib import Path
import subprocess
import numpy as np
from scipy.signal import butter, sosfilt

rate = 44100
pack = Path("build/asset-downloads/impact/Audio")
out = Path("assets/feedback/audio")

def band(data, low, high):
    return sosfilt(butter(2, [low, high], btype="bandpass", fs=rate, output="sos"), data)

def texture(name, duration, low, high):
    pcm = subprocess.check_output(["ffmpeg","-v","error","-i",str(pack/name),"-ar",str(rate),"-ac","1","-f","f32le","-"])
    pcm = np.frombuffer(pcm, dtype="<f4")
    onset = max(0, np.flatnonzero(np.abs(pcm) > np.max(np.abs(pcm))*.035)[0] - 70)
    n = round(duration*rate)
    data = band(np.pad(pcm[onset:onset+n], (0, max(0, n-len(pcm[onset:onset+n])))), low, high)
    return data / max(.0001,np.max(np.abs(data)))

def save(path, mix, t):
    mix *= np.minimum(1, t/.0015) * np.minimum(1, (t[-1]-t)/.026)
    mix *= .80/np.max(np.abs(mix))
    subprocess.run(["ffmpeg","-v","error","-y","-f","f32le","-ar",str(rate),"-ac","1","-i","-","-map_metadata","-1","-c:a","libvorbis","-q:a","5",str(out/path)],input=mix.astype("<f4").tobytes(),check=True)

for i in range(3):
    suffix = f"{i:03}.ogg"
    dur = .235 + i*.007
    t = np.arange(round(rate*dur))/rate
    wood = texture("impactWood_medium_"+suffix,dur,90,2300)
    grit = texture("footstep_concrete_"+suffix,dur,500,3600)
    phase = 2*np.pi*((92+i*3)*t + 100*.023*(1-np.exp(-t/.023)))
    save(f"wall_{i+1:02}.ogg", (.69*wood*np.exp(-t/.073) + .17*grit*np.exp(-t/.033) +
         .53*np.sin(phase)*np.exp(-t/.060)), t)

    dur = .225 + i*.007
    t = np.arange(round(rate*dur))/rate
    soft = texture("impactSoft_medium_"+suffix,dur,75,1750)
    phase = 2*np.pi*((70+i*3)*t + 174*.038*(1-np.exp(-t/.038)))
    save(f"body_{i+1:02}.ogg", .57*soft*np.exp(-t/.095) +
         (.72*np.sin(phase) + .17*np.sin(2*phase))*np.exp(-t/.064), t)

    if i < 2:
        dur = .14 + i*.012
        t = np.arange(round(rate*dur))/rate
        rub = texture("footstep_concrete_"+suffix,dur,510,2900)
        brush = texture("footstep_carpet_"+suffix,dur,250,3400)
        save(f"graze_{i+1:02}.ogg", (.50*rub+.49*brush)*(1-np.exp(-t/.007))*np.exp(-t/.070), t)
