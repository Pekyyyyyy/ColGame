from pathlib import Path
import math, random, subprocess, functools
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFont, ImageOps, ImageFilter
from scipy import signal
from scipy.io import wavfile
D=Path(__file__).resolve().parent; ROOT=D.parents[1]; A=ROOT/'assets'; ART=A/'Arts'
W,H=1280,720
FF=r'E:/Videos/Tools/ffmpeg/bin/ffmpeg.exe'
clamp=lambda x: max(0,min(1,x))
def ease(x):
    x=clamp(x); return x*x*(3-2*x)
def bell(x):return math.exp(-x*x)
def interp(k, pts):return float(np.interp(k,[x for x,y in pts],[y for x,y in pts]))
def font(s,k):return ImageFont.truetype('C:/Windows/Fonts/'+k,s)
brush=functools.lru_cache(40)(lambda s:font(s,'FZSTK.TTF'))
sans=functools.lru_cache(40)(lambda s:font(s,'msyhbd.ttc'))
hand=functools.lru_cache(40)(lambda s:font(s,'STXINGKA.TTF'))
impact=functools.lru_cache(40)(lambda s:font(s,'impact.ttf'))
rng=np.random.default_rng(77)
def jpg(path):return Image.open(path).convert('RGB')
cover=jpg(A/'ui/封面图/封面.jpg')
lobby=jpg(A/'ui/备战室背景.jpg')
def field(img,pal):
    gray=ImageOps.grayscale(img)
    arr=np.asarray(gray)
    table=np.zeros((256,3),np.uint8)
    for c in range(3): table[:,c]=np.interp(np.arange(256),[0,85,165,255],[rgb[c] for rgb in pal])
    return Image.fromarray(table[arr])
night=field(lobby,[(5,13,25),(15,35,48),(41,72,72),(99,118,94)])
warm=field(lobby,[(29,17,35),(80,38,47),(154,73,54),(232,153,79)])
mint=field(lobby,[(9,25,34),(21,54,60),(69,100,89),(169,157,104)])
def window(im,cx,cy,width):
    h=width*9/16
    return im.transform((W,H),Image.Transform.EXTENT,(cx-width/2,cy-h/2,cx+width/2,cy+h/2),Image.Resampling.BILINEAR)
def sprite(path,count=1):
    im=Image.open(path).convert('RGBA')
    cols=2050 if count>1 else im.width
    out=[]
    for i in range(count):
        cell=im.crop((i*cols,0,min((i+1)*cols,im.width),im.height))
        # Disregard faint export fringes.
        bbox=cell.getchannel('A').point(lambda a:255 if a>18 else 0).getbbox()
        cell=cell.crop(bbox);cell.thumbnail((1150,1150),Image.Resampling.LANCZOS);out.append(cell)
    return out
pig=sprite(ART/'猪/猪基础图.PNG')[0]
idle=sprite(ART/'猪/猪 待机.PNG',4)
charge=sprite(ART/'猪/猪 蓄力.png',4)
dash=sprite(ART/'猪/猪 冲撞.PNG')[0]
fly=sprite(ART/'猪/猪 弹飞空中.PNG')[0]
rabbit=sprite(ART/'兔子/兔子 基础图.PNG')[0]
can=sprite(ART/'道具/响饵罐/响饵罐 基础图.png')[0]
fallen=sprite(ART/'道具/响饵罐/响饵罐 倒地.png')[0]
from PIL import ImageEnhance
def art(im,obj,x,feet,height,flip=False,rot=0,dark=1):
    if flip:obj=ImageOps.mirror(obj)
    if dark!=1:obj=ImageEnhance.Brightness(obj).enhance(dark)
    h=max(2,int(height));w=max(2,round(h*obj.width/obj.height))
    obj=obj.resize((w,h),Image.Resampling.BILINEAR)
    if rot:obj=obj.rotate(rot,Image.Resampling.BICUBIC,expand=True)
    im.paste(obj,(int(x-obj.width/2),int(feet-obj.height)),obj)
def shadow(im,x,y,w):
    ImageDraw.Draw(im,'RGBA').ellipse((x-w/2,y-w*.058,x+w/2,y+w*.058),fill=(6,13,19,97))
def word(im,x,y,txt,sz=82,col='#fff0cd',angle=0,face=brush,outline=4):
    f=face(sz); box=f.getbbox(txt,stroke_width=outline)
    tile=Image.new('RGBA',(box[2]-box[0]+20,box[3]-box[1]+22))
    dr=ImageDraw.Draw(tile)
    dr.text((10-box[0]+3,14-box[1]+3),txt,font=f,fill='#272333',stroke_width=outline+1,stroke_fill='#272333')
    dr.text((10-box[0],10-box[1]),txt,font=f,fill=col,stroke_width=outline,stroke_fill='#31232a')
    if angle:tile=tile.rotate(angle,Image.Resampling.BICUBIC,expand=True)
    im.paste(tile,(int(x),int(y)),tile)
def tickmarks(im,x,y,r,t,side=1):
    d=ImageDraw.Draw(im,'RGBA')
    for i in range(3):
        u=(t-.13*i)
        if u<0 or u>1:continue
        z=r*(.30+.68*u);alpha=int(220*math.sin(math.pi*u))
        a,b=(135,215) if side>0 else (-35,45)
        d.arc((x-z,y-z*.68,x+z,y+z*.68),a,b,fill=(255,216,136,alpha),width=3+i)
def rays(im,ox,oy,power,t,color):
    d=ImageDraw.Draw(im,'RGBA')
    for i in range(38):
        ang=i*2.39996; r=670+150*math.sin(i*42);inner=r-(40+190*((i*17%21)/21))*power
        sh=30*math.sin(t*13+i)
        co,si=math.cos(ang),math.sin(ang)*.75
        d.polygon([(ox+(r+sh)*co,oy+(r+sh)*si),(ox+(inner+sh)*co,oy+(inner+sh)*si),(ox+(r+sh+15)*co+si*6,oy+(r+sh+15)*si-co*6)],fill=color)
def dialogue(im,x,y,text,sz=55,tail='left'):
    f=sans(sz);d=ImageDraw.Draw(im)
    ww=round(d.textlength(text,font=f))+54;hh=sz+35
    pts=[(x+15,y+2),(x+ww-10,y-4),(x+ww+4,y+hh-7),(x+ww-10,y+hh),(x+45,y+hh+1),(x+8,y+hh+22),(x+15,y+hh),(x-4,y+hh-7)]
    if tail=='right':pts=[(2*x+ww-a,b) for a,b in pts]
    d.polygon([(a+5,b+7) for a,b in pts],fill='#201d29')
    d.polygon(pts,fill='#fff0cf',outline='#2e252c',width=3)
    d.text((x+ww/2,y+hh/2-1),text,font=f,anchor='mm',fill='#302731')
def keycap(im,x,y):
    d=ImageDraw.Draw(im);d.rounded_rectangle((x,y,x+69,y+37),6,fill='#f6e4b6',outline='#473d39',width=2)
    d.text((x+35,y+18),'空格',font=sans(18),fill='#332e2b',anchor='mm')
    d.text((x+83,y+17),'蓄力冲撞',font=sans(24),anchor='lm',fill='#fff2d5',stroke_width=2,stroke_fill='#162026')
class Film:
    def __init__(self,path):
        self.cap=cv2.VideoCapture(str(path));self.idx=-1;self.im=None;self.rate=self.cap.get(cv2.CAP_PROP_FPS)
    def frame(self,t):
        want=round(t*self.rate)
        if want<self.idx or want>self.idx+8:
            self.cap.set(cv2.CAP_PROP_POS_FRAMES,want);self.idx=want-1
        while self.idx<want:
            ok,fr=self.cap.read()
            if not ok: raise RuntimeError(('end',want,self.idx))
            self.im=Image.fromarray(cv2.cvtColor(fr,cv2.COLOR_BGR2RGB));self.idx+=1
        return self.im
pov=Film(ROOT/'build/bump-trailer/match.avi'); stunt=Film(D/'tracking.avi')
def textured(bg,cx,cy,width):return window(bg,cx,cy,width)
def pin(im,xy,txt):
    d=ImageDraw.Draw(im);x,y=xy
    d.line([(x-78,y+81),(x-29,y+8),(x-6,y+8)],fill='#fff0bb',width=3)
    d.ellipse((x-81,y+77,x-74,y+84),fill='#fff0bb')
    d.text((x,y),txt,font=sans(23),fill='#fff4d3',stroke_width=2,stroke_fill='#33292b')
def scene(t):
    # Ears in the dark. Two isolated steps point to an unseen runner.
    if t<3.4:
        q=t/3.4; im=textured(night,825+20*q,500,1510-90*q)
        shadow(im,320,697,386);art(im,idle[int(t*4)%4],308+15*q,727,475+23*q,True,rot=-2+2*math.sin(t*2),dark=.86)
        for at,x,y in [(.53,1020,280),(1.35,1090,209),(2.55,1030,284)]:
            z=t-at
            if 0<z<.87:
                tickmarks(im,x+65,y+45,115,z/.82)
                word(im,x+z*9,y-10*z,'嗒',int(61+10*bell((z-.13)*8)),'#e3c68d',-8,hand,2)
        if t>1.82:dialogue(im,450,220,'嘘。',43)
    elif t<6.7:
        q=t-3.4
        im=window(pov.frame(31.7+q*2.1),659+75*ease(q/3.3),355,800-125*ease(q/3.3))
        # Stereo sound is also made legible on muted playback.
        for at,x,y in [(0.32,1070,259),(1.12,1000,287),(2.15,940,320)]:
            z=q-at
            if 0<z<.95:tickmarks(im,x,y,140,z/.9)
        if q>.9:word(im,96,515,'右边。',61,'#e1d0a4',3,hand,2)
    elif t<9.35:
        q=t-6.7;p=ease(q/.6)
        im=textured(warm,800-12*q,485,1410-45*q)
        rays(im,430,390,.5,q,(255,204,124,47))
        art(im,idle[int(q*3)%4],332-12*p,936+10*p,790+48*p,True,rot=3)
        word(im,682-20*p,199,'兔子。',130,'#ffe09c',4)
        if q>1.02:word(im,726,394,'错不了。',64,'#fff3d1',3,hand,2)
    elif t<11.65:
        q=t-9.35
        im=window(pov.frame(45.0+1.6*q),650+30*q,350,680-140*ease(q/2.3))
        keycap(im,116,570)
    elif t<12.65:
        q=t-11.65;im=textured(warm,800+70*q,480,1280)
        rays(im,920,385,2.2,q,(255,220,142,180))
        art(im,dash,145+820*ease(q),590,350-55*q,True,rot=4)
    elif t<15.55:
        q=t-12.65
        st=interp(q,[(0,3.52),(.75,3.98),(1.1,4.19),(1.36,4.27),(2.89,4.94)])
        im=window(stunt.frame(st),650+25*ease(q/2.9),371,1040+130*ease(q/2.9))
        if 1.05<q<1.72:
            word(im,780+int((q-1.05)*170),98,'哐！',int(85+22*bell((q-1.15)*10)),'#ffca69',-12)
    elif t<18.7:
        q=t-15.55;p=ease(q/.7)
        im=textured(mint,864-24*q,470,1300-32*q);xx=465-45*p;yy=600-58*abs(math.sin(q*9))*math.exp(-q*2)
        shadow(im,xx,610,325);art(im,fallen,xx,yy,270,rot=14*math.sin(10*q)*math.exp(-q*2))
        if q>.52:
            word(im,699,203,'响饵罐',98,'#f9d180',2)
            ImageDraw.Draw(im).text((718,375),'专长：模仿脚步。',font=sans(34),fill='#fff0cf',stroke_width=2,stroke_fill='#253334')
        if 1.4<q<2.3:tickmarks(im,xx-145,500,98,(q-1.4)/.9,-1)
    elif t<22.55:
        q=t-18.7
        # A deliberate lateral camera move uncovers the real rabbit behind the boar.
        wide=ease((q-1.12)/1.1)
        im=textured(mint,920-188*wide,481,1180+260*wide)
        px=443+155*wide;ph=370-115*wide
        shadow(im,px,610,ph*.71)
        art(im,idle[int(q*3)%4],px,608,ph,True)
        cx=899+78*wide;shadow(im,cx,606,100);art(im,fallen,cx,604,62-10*wide,rot=-7)
        rx=-240+484*wide;shadow(im,rx,610,125);art(im,rabbit,rx,603,185,True,rot=-3)
        if q<1.86:dialogue(im,540,184,'铁皮兔子？',46)
        if q>2.20:dialogue(im,125,241,'找我？',49)
    elif t<25.75:
        q=t-22.55
        st=interp(q,[(0,5.17),(.85,5.73),(1.27,5.99),(1.57,6.08),(2.48,6.47),(3.19,6.95)])
        x=591+118*ease((q-1.12)/1.75);ww=1120+145*ease((q-1.12)/1.1)
        im=window(stunt.frame(st),max(ww/2,min(1280-ww/2,x)),357,ww)
        if 1.27<q<1.72:
            word(im,730+int(100*(q-1.27)),82,'咚！',92,'#ffd072',-9)
    elif t<27.45:
        q=t-25.75;im=textured(warm,900-90*q,510,1380)
        rays(im,310,395,1.35,q,(255,206,128,117))
        art(im,fly,460+105*q,817-60*math.sin(1.7*q),620,True,rot=-16-6*q)
        if q>.18:dialogue(im,780,172,'……在左边。',41)
    else:
        q=t-27.45
        im=window(cover,1280-10*q,717,2520-32*q)
        d=ImageDraw.Draw(im);d.rounded_rectangle((762,604,1220,665),radius=8,fill='#321e1b',outline='#ce9359',width=2)
        d.text((991,634),'听声辨位  ·  四人冲撞派对',font=sans(28),anchor='mm',fill='#ffdfaa')
    return im

def audio():
    sr=48000
    mix=np.zeros((sr*30,2),np.float32)
    def decode(path,ch=1):
        return np.frombuffer(subprocess.check_output([FF,'-v','error','-i',str(path),'-ar',str(sr),'-ac',str(ch),'-f','f32le','-']),np.float32).reshape(-1,ch)
    def place(a,t,gain=.5,pan=0):
        a=np.asarray(a).reshape(-1,1);j=int(t*sr);n=min(len(a),len(mix)-j)
        mix[j:j+n]+=a[:n]*gain*np.asarray([math.cos((pan+1)*math.pi/4),math.sin((pan+1)*math.pi/4)])
    def norm(a):return a/max(.001,np.abs(a).max())
    pack=ROOT/'build/asset-downloads/impact/Audio'
    def effect(file,t,gain,pan=0,speed=1):
        a=decode(pack/file);a=signal.resample_poly(a,100,int(speed*100),axis=0)
        place(norm(a),t,gain,pan)
    # Dialogue-gated music leaves the opening steps and the second reveal exposed.
    sec=np.arange(len(mix))/sr
    music=decode(A/'audio/menu.ogg',2)
    bed=decode(A/'audio/battle.ogg',2)[:len(mix)]
    e=np.interp(sec,[0,.35,3,6.6,6.7,29.95],[0,.2,.26,.14,0,0])
    mix+=bed*e[:,None]
    e=np.interp(sec,[0,6.64,6.75,9.1,9.4,12.3,13.71,13.75,15.5,15.58,18.5,18.7,22.55,23,23.80,23.86,25.7,25.75,27.42,27.65,29.62,29.99],[0,0,.6,.5,.24,.9,1,0,0,.45,.42,.08,.12,.66,.55,0,0,.14,.1,1,1,0])
    mix+=np.tile(music,(3,1))[:len(mix)]*e[:,None]
    ambience=signal.sosfilt(signal.butter(2,[120,650],fs=sr,btype='band',output='sos'),rng.normal(size=sr*30))
    place(norm(ambience)*np.interp(sec,[0,.2,6.65,6.72,30],[0,.027,.025,0,0]),0)
    for i,(t,p,g) in enumerate([(.53,.72,.54),(1.35,.76,.59),(2.55,.62,.48),(3.72,.76,.6),(4.52,.64,.61),(5.55,.52,.64),(9.62,.57,.36),(10.42,.64,.43),(17.0,.05,.47),(19.97,-.84,.42),(20.76,-.73,.58)]):
        effect('footstep_grass_%03d.ogg'%(i%4),t,g,p)
    for at,sp,g in [(13.75,.85,.75),(14.06,1.18,.46),(14.67,1.35,.27),(15.55,.95,.43),(15.81,1.18,.24),(16.105,1.33,.15)]:
        effect('impactTin_medium_003.ogg',at,g,.45,sp)
    def sweep(t,dur,g,reverse=False):
        a=np.arange(round(dur*sr))/sr;u=a/dur
        noise=signal.sosfilt(signal.butter(2,[420,4200],btype='bandpass',fs=sr,output='sos'),rng.normal(size=len(a)))
        wave=noise*np.sin(np.pi*u)**2*(1-u if reverse else u)+.18*np.sin(2*np.pi*(105*a+240/dur*a*a))*np.sin(np.pi*u)
        place(norm(wave),t,g,.15)
    sweep(9.85,1.65,.23);sweep(11.7,.9,.53);sweep(23.30,.52,.42)
    effect('impactPunch_heavy_001.ogg',23.82,.85,-.05)
    place(norm(decode(A/'feedback/audio/body_02.ogg')),23.84,.55,.08)
    effect('impactSoft_heavy_002.ogg',25.12,.4,.71)
    effect('impactWood_light_002.ogg',27.46,.53,0,.82)
    for stem,t,p,g,spd in [('shh',1.86,-.35,.42,.96),('right',4.42,-.2,.6,.97),('rabbit',6.88,-.15,.68,.94),('sure',7.93,-.15,.64,.96),('tin',18.94,.12,.62,.91),('me',20.99,-.64,.62,1.09),('left',26.02,.36,.62,.90)]:
        a=decode(D/(stem+'.wav')).ravel()
        hot=np.where(abs(a)>.017*max(abs(a)))[0]
        a=a[max(0,hot[0]-650):min(len(a),hot[-1]+1800)]
        a=signal.resample_poly(a,100,round(spd*100))
        a=signal.sosfilt(signal.butter(2,[115,7600],fs=sr,btype='band',output='sos'),a)
        place(norm(a),t,g,p)
    mix=np.tanh(mix*1.5);mix*=.91/max(abs(mix).max(),.001)
    wavfile.write(D/'mix.wav',sr,(mix*32767).astype('int16'))
if __name__=='__main__':
    import sys
    if 'sample' in sys.argv:
        times=[.72,2.1,4.65,7.97,10.73,12.28,13.82,14.52,16.77,19.55,21.53,23.96,24.84,26.3,28.36]
        sheet=Image.new('RGB',(1200,5*225))
        for i,t in enumerate(times):sheet.paste(scene(t).resize((400,225)),((i%3)*400,(i//3)*225))
        sheet.save(D/'review.jpg',quality=93)
    else:
        audio()
        out=ROOT/'docs/media/HEY-BUMP-misheard-30s.mp4'
        p=subprocess.Popen([FF,'-nostats','-v','error','-y','-f','rawvideo','-pixel_format','rgb24','-video_size','1280x720','-framerate','30','-i','pipe:0','-i',str(D/'mix.wav'),'-map','0:v','-map','1:a','-c:v','libx264','-preset','fast','-crf','16','-pix_fmt','yuv420p','-c:a','aac','-b:a','256k','-t','30','-movflags','+faststart',str(out)],stdin=subprocess.PIPE)
        for i in range(900):p.stdin.write(scene(i/30).tobytes())
        p.stdin.close()
        assert p.wait()==0
