from pathlib import Path
from functools import lru_cache
import math, subprocess, sys
import cv2
import numpy as np
from PIL import Image, ImageOps, ImageDraw, ImageFont, ImageEnhance
D=Path(__file__).resolve().parent
ROOT=D.parents[1]; AS=ROOT/'assets'; ART=AS/'Arts'; PREV=D.parent/'misheard'
FF=r'E:/Videos/Tools/ffmpeg/bin/ffmpeg.exe'
W,H=1920,1080
FPS=30; LENGTH=69
cream='#fff0cf'; gold='#ffcf71'; ink='#281f29'; coral='#fb8160'
def clamp(x):return max(0,min(1,x))
def ease(x):
    x=clamp(x);return x*x*(3-2*x)
def curve(t,pts):return float(np.interp(t,[p[0] for p in pts],[p[1] for p in pts]))
@lru_cache(75)
def font(size,kind):
    names={'display':'FZSTK.TTF','pen':'STXINGKA.TTF','type':'msyhbd.ttc','latin':'impact.ttf'}
    return ImageFont.truetype('C:/Windows/Fonts/'+names[kind],size)
def win(img,cx=.5,cy=.5,z=1):
    iw,ih=img.size
    width=min(iw,ih*16/9)/max(1,z);height=width*9/16
    cx=np.clip(iw*cx,width/2,iw-width/2);cy=np.clip(ih*cy,height/2,ih-height/2)
    return img.transform((W,H),Image.Transform.EXTENT,(cx-width/2,cy-height/2,cx+width/2,cy+height/2),Image.Resampling.BILINEAR)
def crop_sprite(path,frames=1):
    sheet=Image.open(path).convert('RGBA')
    out=[]
    for i in range(frames):
        width=2050 if frames>1 else sheet.width
        cell=sheet.crop((i*width,0,min(sheet.width,(i+1)*width),sheet.height))
        a=cell.getchannel('A'); bbox=a.point(lambda t:255 if t>16 else 0).getbbox()
        cell=cell.crop(bbox);cell.thumbnail((1330,1400),Image.Resampling.LANCZOS)
        out.append((cell,ImageOps.mirror(cell)))
    return out
pig=crop_sprite(ART/'猪/猪 待机.PNG',4); pigdash=crop_sprite(ART/'猪/猪 冲撞.PNG'); pigfly=crop_sprite(ART/'猪/猪 弹飞空中.PNG')
rab=crop_sprite(ART/'兔子/兔子 待机.PNG',4); rabfly=crop_sprite(ART/'兔子/兔子 弹飞空中.png')
dog=crop_sprite(ART/'狗/狗 待机.PNG',4); monk=crop_sprite(ART/'猴子/猴子 待机 .PNG',4)
can=crop_sprite(ART/'道具/响饵罐/响饵罐 基础图.png'); clang=crop_sprite(ART/'道具/响饵罐/响饵罐 倒地.png')
cover=Image.open(AS/'ui/封面图/封面.jpg').convert('RGB'); valley=Image.open(AS/'ui/备战室背景.jpg').convert('RGB')
def tint(img,colors):
    gray=np.asarray(ImageOps.grayscale(img));table=np.array([np.interp(np.arange(256),[0,82,160,255],[c[i] for c in colors]) for i in range(3)],dtype=np.uint8).T
    return Image.fromarray(table[gray])
night=tint(valley,[(4,15,28),(13,33,47),(37,68,79),(104,124,115)])
petrol=tint(valley,[(12,23,34),(28,56,68),(61,99,99),(149,163,135)])
red=tint(valley,[(28,18,35),(81,37,49),(161,75,57),(230,150,87)])
warm=ImageEnhance.Color(valley).enhance(.89)
def art(im,frames,x,foot,h,flip=False,phase=0,angle=0):
    src=frames[int(phase)%len(frames)][int(flip)]
    h=round(h); w=round(src.width*h/src.height)
    s=src.resize((w,h),Image.Resampling.BILINEAR)
    if angle:s=s.rotate(angle,Image.Resampling.BICUBIC,expand=True)
    im.paste(s,(int(x-s.width/2),int(foot-s.height)),s)
def shade(im,x,y,w):
    ImageDraw.Draw(im,'RGBA').ellipse((x-w/2,y-w*.062,x+w/2,y+w*.062),fill=(15,21,28,88))
@lru_cache(200)
def paint(s,sz,color,kind,tilt):
    f=font(sz,kind);sw=max(2,sz//38);box=f.getbbox(s,stroke_width=sw)
    w,h=box[2]-box[0]+30,box[3]-box[1]+30
    im=Image.new('RGBA',(w,h));d=ImageDraw.Draw(im);x,y=12-box[0],10-box[1]
    d.text((x+4,y+6),s,font=f,fill=ink,stroke_width=sw+2,stroke_fill=ink)
    d.text((x,y),s,font=f,fill=color,stroke_width=sw,stroke_fill=ink)
    return im.rotate(tilt,Image.Resampling.BICUBIC,expand=True) if tilt else im
def lettering(im,x,y,s,sz=88,color=cream,kind='display',tilt=0):
    tile=paint(s,sz,color,kind,tilt);im.paste(tile,(round(x),round(y)),tile)
def bubble(im,x,y,s,sz=54,left=True):
    f=font(sz,'type');d=ImageDraw.Draw(im)
    w=round(d.textlength(s,font=f))+86;h=sz+47
    pts=[(13,1),(w-16,-3),(w+4,10),(w,h-8),(w-18,h+1),(81,h),(23,h+29),(36,h),(1,h-3),(-3,13)]
    p=[(x+(u if left else w-u),y+v) for u,v in pts]
    d.polygon([(a+6,b+7) for a,b in p],fill=ink)
    d.polygon(p,fill=cream,outline=ink,width=4)
    d.text((x+w/2,y+h*.48),s,font=f,anchor='mm',fill=ink)
def tag(im,x,y,key,desc):
    d=ImageDraw.Draw(im);f=font(39,'type');kw=int(d.textlength(key,font=f))+46
    d.rounded_rectangle((x,y,x+kw,y+67),10,fill=cream,outline=ink,width=3)
    d.text((x+kw/2,y+32),key,font=f,anchor='mm',fill=ink)
    d.text((x+kw+17,y+33),desc,font=font(35,'type'),fill=cream,stroke_width=3,stroke_fill=ink,anchor='lm')
def sound(im,x,y,t,side=1):
    d=ImageDraw.Draw(im,'RGBA')
    for i in range(3):
        u=t-i*.1
        if 0<u<.86:
            r=25+u*152
            d.arc((x-r,y-r*.64,x+r,y+r*.64),155 if side==1 else -25,211 if side==1 else 35,fill=(255,215,142,int(233*math.sin(u/.86*math.pi))),width=3+i)
def streak(im,ox,oy,q,p=.8):
    d=ImageDraw.Draw(im,'RGBA')
    for i in range(47):
        a=i*2.39996;c,s=math.cos(a),math.sin(a)*.7
        radius=1110+190*math.sin(i*37); shift=39*math.sin(q*12+i)
        m=radius-(60+(i*97%333))*p
        d.polygon([(ox+(radius+shift)*c,oy+(radius+shift)*s),(ox+(m+shift)*c,oy+(m+shift)*s),(ox+(radius+shift)*c+s*12,oy+(radius+shift)*s-c*12)],fill=(255,219,150,100))
def cast(im,q,split=False):
    for i,(animal,x,y,h) in enumerate([(dog,384,832,258),(rab,1240,805,292),(monk,1540,862,266),(pig,765,903,340)]):
        phase=q*4+i*3
        xx=x+(i-1.6)*42*ease(q/2) if split else x
        shade(im,xx,y,h*.82);art(im,animal,xx,y+3*math.sin(phase),h,i<2,phase)
@lru_cache(32)
def frame(name,n):
    with Image.open(D/name/(f'{n:04d}.jpg')) as a:return a.convert('RGB')
def shot(name,n,cx=.5,cy=.5,z=1):
    return win(frame(name,max(0,round(n))),cx,cy,z)
def lower(im,s):
    d=ImageDraw.Draw(im);d.text((960,964),s,font=font(44,'type'),fill=cream,stroke_width=4,stroke_fill=ink,anchor='mm')
def draw(t):
    if t<3.8:
        q=t
        im=win(warm,.51+.007*q,.53,1.08+.015*q)
        cast(im,q)
        if q>.19:lower(im,'四个进场。最后站着的赢。')
        if q>3.07:
            # Iris closes on the four contestants just before the steps start.
            mask=Image.new('L',(W,H));d=ImageDraw.Draw(mask);r=1500*(1-ease((q-3.07)/.73))
            d.ellipse((780-r,690-r,780+r,690+r),fill=255)
            im=Image.composite(im,Image.new('RGB',(W,H),(8,19,29)),mask)
    elif t<7.4:
        q=t-3.8; im=win(night,.48+.017*q,.47,1.17+.04*q)
        art(im,pig,404+11*q,1080,758+q*11,True,q*3.8)
        for at,x,y in [(.41,1490,361),(1.18,1580,318),(2.63,1490,354)]:
            u=q-at
            if 0<u<.85:
                sound(im,x+150,y+45,u);lettering(im,x+u*18,y-22*u,'嗒',78,gold,'pen',-8)
        if q>1.57:bubble(im,695,286,'嘘。')
    elif t<10.15:
        q=t-7.4;im=shot('listen',83+30*q,.49,.5,1.88+.19*ease(q/2.7))
        if q>.26:lettering(im,179,737,'右边。',94,cream,'pen',2)
        for k in [.32,1.16,2.05]:sound(im,1645,418,q-k)
    elif t<12.3:
        q=t-10.15;im=win(red,.5,.49,1.16+.04*q);streak(im,668,574,q,.6)
        art(im,pig,515,1370,1160+50*ease(q/.6),True,q*3,4)
        lettering(im,1005,263,'兔子。',196,gold,'display',4)
        if q>.83:lettering(im,1115,559,'错不了。',91,cream,'pen',3)
    elif t<15.85:
        q=t-12.3
        n=curve(q,[(0,211),(1.31,241),(1.68,250),(1.89,254),(2.29,260),(3.55,296)])
        im=shot('first',n,.51,.51,1.10+.11*math.sin(q*.9))
        if q<1.68:tag(im,110,877,'空格','蓄力冲撞')
        if 1.7<q<2.35:lettering(im,1185+70*q,175,'哐！',145,gold,'display',-11)
    elif t<19.05:
        q=t-15.85;im=win(petrol,.55-.011*q,.5,1.21+.021*q)
        y=892-85*abs(math.sin(9*q))*math.exp(-2*q)
        shade(im,631,902,498);art(im,clang,631,y,386,False,0,15*math.sin(11*q)*math.exp(-2*q))
        if q>.33:lettering(im,1014,240,'响饵罐',151,gold,'display',3)
        if q>.56:lettering(im,1080,477,'会模仿脚步的诱饵。',49,cream,'type',0)
        if q>1.45:bubble(im,1060,690,'铁皮兔子？',53)
    elif t<21.65:
        q=t-19.05;g=ease(q/1.25)
        im=win(petrol,.68-.23*g,.52,1.42-.33*g)
        px=630+295*g;shade(im,px,908,320);art(im,pig,px,905,435-51*g,True,q*3.4)
        art(im,clang,1450,904,110)
        rx=-272+628*g;shade(im,rx,908,210);art(im,rab,rx,904,298,True,q*4)
        if q>1.20:bubble(im,235,363,'找我？')
    elif t<24.55:
        q=t-21.65;n=curve(q,[(0,308),(.85,347),(1.19,359),(1.46,364),(2.16,381),(2.9,414)])
        im=shot('first',n,.45+.15*ease((q-.96)/1.05),.49,1.16-.15*ease(q/1.9))
        if 1.17<q<1.7:lettering(im,1135+q*51,123,'咚！',143,gold,'display',-8)
    elif t<26.8:
        q=t-24.55;im=win(red,.54-.04*q,.54,1.16)
        art(im,pigfly,752+56*q,1185,935,True,0,-13-5*q)
        if q>.16:bubble(im,1179,240,'行。再来一局。',51)
    elif t<30.1:
        q=t-26.8;im=win(warm,.46+.017*q,.47,1.18+.025*q)
        # The lettering sits behind the crossing silhouettes like a hand-painted fight poster.
        lettering(im,130,110,'第二回合',193,gold,'display',3)
        dashout=ease((q-.75)/2.45)
        for i,(animal,x,y,h) in enumerate([(monk,1450,795,268),(rab,1180,812,307),(pig,698,916,389),(dog,337,855,312)]):
            direction=1 if i<2 else -1
            xx=x+direction*(640+115*i)*dashout
            shade(im,xx,y,h*.82)
            art(im,animal,xx,y-42*abs(math.sin(q*7+i))*dashout,h,direction==1,q*5)
    elif t<34.8:
        q=t-30.1;n=curve(q,[(0,8),(.92,49),(1.79,93),(2.39,122),(4.7,277)])
        im=shot('lookout',n,.50,.51,1.82-.74*ease((q-1.37)/1.38))
        if q<2.5:tag(im,116,898,'E','攀登高台')
        if q>.36 and q<2.24:bubble(im,985,288,'我上去望风！',45)
    elif t<38.4:
        q=t-34.8;n=curve(q,[(0,2),(1.04,48),(2.03,88),(2.67,109),(3.6,152)])
        im=shot('axe',n,.43+.03*ease(q/3),.52,1.08+.18*ease(q/3.6))
        if .13<q<1.96:lower(im,'谁一直跟着我啊？')
        if q>2.15:lettering(im,111,735,'怪物也听得见。',74,gold,'pen',3)
    elif t<41.8:
        q=t-38.4;im=win(night,.52,.50,1.2+.03*q)
        art(im,pig,470,1110,850,True,q*3.3);art(im,can,1020,916,272,False,0,4*math.sin(q*3))
        if q>.18:bubble(im,924,248,'这回，让它替我走。',53)
    elif t<46.4:
        q=t-41.8;n=curve(q,[(0,46),(.86,73),(1.58,95),(2.58,128),(4.6,175)])
        im=shot('revenge',n,.44+.135*ease(q/3.5),.57,1.27-.20*ease(q/4))
        if q<2:tag(im,115,892,'E','投出响饵罐')
        for k in [1.08,2.5,4.04]:
            if 0<q-k<.68:sound(im,1430,580,q-k)
    elif t<49.55:
        q=t-46.4;im=win(petrol,.51-.017*q,.53,1.15+.025*q)
        art(im,rab,1360,1217,970,False,q*4,-2)
        lettering(im,142,274,'右边。',170,gold,'display',4)
        if q>.81:lettering(im,229,554,'有脚步。',89,cream,'pen',2)
        for at in [.2,1.05,2.5]:sound(im,625,724,q-at)
    elif t<52.75:
        q=t-49.55
        # Two simultaneous angles of the same simulation tick, one spatial reveal.
        n=166+q*20
        l=shot('listen',n,.63,.5,2.43)
        r=shot('revenge',n,.46,.52,1.12)
        r=r.transform((W,H),Image.Transform.AFFINE,(1,0,-395,0,1,0),Image.Resampling.BILINEAR)
        edge=round(1870-812*ease(q/.48));taper=90
        mask=Image.new('L',(W,H));d=ImageDraw.Draw(mask);d.polygon([(edge+taper,0),(W,0),(W,H),(edge-taper,H)],fill=255)
        im=Image.composite(r,l,mask)
        ImageDraw.Draw(im).line((edge+taper,0,edge-taper,H),fill='#e8c17e',width=7)
        if q>.87:lettering(im,94,787,'再近一点。',80,cream,'pen',2)
    elif t<55.55:
        q=t-52.75;n=curve(q,[(0,225),(.76,250),(1.37,257),(2.8,285)])
        im=shot('revenge',n,.495,.49,1.17+.19*ease(q/2.8))
    elif t<59.15:
        q=t-55.55;n=curve(q,[(0,285),(.47,294),(.57,295),(.76,296),(1.52,311),(2.55,339),(3.6,368)])
        im=shot('revenge',n,.52+.084*ease((q-.5)/1.22),.49,1.17-.14*ease((q-.48)/1.7))
        if .52<q<1.1:lettering(im,1138,143,'砰！',167,gold,'display',-12)
    elif t<62.45:
        q=t-59.15;im=win(red,.52,.49,1.21+.023*q);streak(im,670,528,q,.61)
        art(im,rabfly,655+75*q,1182,897,False,0,-10-6*q)
        if q>.3:bubble(im,1072,251,'这次，是铁皮猪？',50)
    elif t<65.2:
        q=t-62.45;im=win(petrol,.49,.51,1.15+.042*q)
        for ch,x,ht,flip in [(monk,526,478,True),(dog,1060,593,False)]:
            shade(im,x,953,ht*.83);art(im,ch,x,951,ht,flip,q*4)
        art(im,can,1374,945,168)
        if q>.27:bubble(im,928,170,'你俩，聊完了吗？',52)
    else:
        q=t-65.2;im=win(cover,.50,.50,1.006+.015*ease(q/3.8))
        d=ImageDraw.Draw(im);poly=[(1048,884),(1799,873),(1780,990),(1025,997)]
        d.polygon([(x+7,y+8) for x,y in poly],fill='#291821');d.polygon(poly,fill='#392021',outline='#eab46f',width=3)
        d.text((1413,937),'听声辨位  ·  四人冲撞派对',font=font(44,'type'),anchor='mm',fill=cream)
    return im
if __name__=='__main__':
    if 'review' in sys.argv:
        times=[1.3,5.7,8.48,11.34,14.17,17.9,20.75,23.14,25.26,28.4,31.19,33.06,35.91,37.51,40.24,43.24,45.85,47.92,51.40,54.63,56.31,57.12,60.73,63.73,67.41]
        sheet=Image.new('RGB',(1500,5*169))
        for i,t in enumerate(times):sheet.paste(draw(t).resize((300,169)),((i%5)*300,(i//5)*169))
        sheet.save(D/'contact.jpg',quality=93)
    else:
        proc=subprocess.Popen([FF,'-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1920x1080','-r','30','-i','-','-an','-c:v','libx264','-preset','fast','-crf','17','-pix_fmt','yuv420p','-movflags','+faststart',str(D/'picture.mp4')],stdin=subprocess.PIPE)
        for i in range(LENGTH*FPS):
            proc.stdin.write(draw(i/FPS).tobytes())
        proc.stdin.close()
        assert proc.wait()==0
