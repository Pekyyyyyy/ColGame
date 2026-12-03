import subprocess as sp
from pathlib import Path
import cv2, numpy as np
from PIL import Image,ImageDraw,ImageFont
here=Path(__file__).resolve().parent
build=here.parent
root=build.parent
ff=r'E:/Users/xxx/tools/anaconda3/envs/MLPython/Library/bin/ffmpeg.exe'
font=lambda size,b=True:ImageFont.truetype('C:/Windows/Fonts/'+('msyhbd.ttc' if b else 'msyh.ttc'),size)
# source, start, playback speed, screen duration, crop, headline, control or narrative cue
cuts=[
(build/'launch-comparison.avi',2.22,0.76,2.4,(120,110,1144,622),'这一撞，能飞多远？',''),
(here/'live.avi',1.87,0.85,3.5,(0,65,1280,705),'四只动物，最后谁留下？','单人可与 AI 同局，也可与朋友联机'),
(here/'match.avi',31,2.3,4.1,(240,155,1040,555),'黑暗里，先听脚步','WASD 移动　·　鼠标瞄准'),
(here/'match.avi',43,1.7,3.1,(354,215,930,503),'找到方向，准备冲撞','按空格蓄力，随后沿瞄准方向冲出'),
(build/'launch-comparison.avi',2.07,0.66,3.1,(85,102,1197,658),'撞上了！','近景回放'),
(build/'terrain-preview.avi',0,0.71,3.3,(0,72,1280,712),'矮障碍？直接飞过去','观察被击飞的小狗'),
(build/'terrain-preview.avi',2.43,0.72,3.3,(0,72,1280,712),'换成高障碍，这次撞停','同样的冲撞，不同的落点'),
(build/'monster-animation.mp4',0,0.76,3.5,(100,90,1180,630),'身后还有一把斧头','怪物举斧时，避开脚下的红区'),
(here/'match.avi',52,2.1,3.1,(80,70,1200,630),'圈也开始收了','留在安全区，活到最后'),
(here/'live.avi',0,0.42,2.8,(0,0,1280,640),'HEY，BUMP','听声辨位  /  蓄力冲撞  /  四人混战')]
fps=30
total=sum(round(c[3]*fps) for c in cuts)/fps
out=root/'docs/media/HEY-BUMP-gameplay.mp4'
args=[ff,'-loglevel','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s','1280x720','-r','30','-i','-','-stream_loop','-1','-i',str(root/'assets/audio/menu.ogg'),'-i',str(root/'assets/feedback/audio/body_01.ogg'),'-i',str(root/'assets/feedback/audio/wall_02.ogg'),'-i',str(here/'match.avi')]
graph=f'[1:a]volume=1.05,afade=t=out:st={total-0.7}:d=0.7[m];[2:a]asplit=3[a][b][c];[a]adelay=1050:all=1[a1];[b]adelay=14600:all=1[b1];[c]adelay=17600:all=1[c1];[3:a]adelay=21330:all=1[d];[4:a]atrim=start=32:end=39,asetpts=PTS-STARTPTS,adelay=5900:all=1[s];[m][a1][b1][c1][d][s]amix=inputs=6:normalize=0,alimiter=limit=0.92[sum]'
args+=['-filter_complex',graph,'-map','0:v','-map','[sum]','-t',str(total),'-c:v','libopenh264','-b:v','5M','-pix_fmt','yuv420p','-c:a','aac','-b:a','192k','-movflags','+faststart',str(out)]
p=sp.Popen(args,stdin=sp.PIPE)
for i,(path,start,speed,dur,box,title,sub) in enumerate(cuts):
    cap=cv2.VideoCapture(str(path))
    rate=cap.get(cv2.CAP_PROP_FPS)
    idx=int(start*rate);cap.set(cv2.CAP_PROP_POS_FRAMES,idx)
    im=None
    bar=Image.new('RGB',(1280,100),'#211a17');draw=ImageDraw.Draw(bar)
    draw.rectangle((0,0,1279,3),fill='#d68844')
    draw.rounded_rectangle((40,26,48,73),4,fill='#ffba53')
    draw.text((68,48),title,font=font(38),fill='#fff2df',anchor='lm')
    draw.text((1237,50),sub,font=font(22,False),fill='#ffd18c',anchor='rm')
    strip=cv2.cvtColor(np.asarray(bar),cv2.COLOR_RGB2BGR)
    for j in range(round(dur*fps)):
        target=int((start+j/fps*speed)*rate)
        while idx<=target or im is None:
            ok,fr=cap.read()
            if not ok:break
            im=fr;idx+=1
        x,y,r,b=box
        pic=cv2.resize(im[y:b,x:r],(1280,640),interpolation=cv2.INTER_LINEAR)[10:630]
        frame=np.vstack((pic,strip))
        if i==len(cuts)-1 and j>round(dur*fps)-12:frame=(frame*min(1,(round(dur*fps)-j)/12)).astype('uint8')
        p.stdin.write(frame.tobytes())
    cap.release()
p.stdin.close()
assert p.wait()==0
