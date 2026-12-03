from pathlib import Path
from PIL import Image,ImageDraw
from itertools import chain
p=Path("ColGame/assets")
files=list(chain((p/"Arts/猪").glob("*.png"),(p/"Arts/兔子").glob("*基础图*PNG"),(p/"Arts/道具/响饵罐").glob("*.png"),(p/"Arts/场景").glob("*.png"),(p/"ui/封面图").glob("封面.jpg"),(p/"ui").glob("备战室背景.jpg")))
out=Image.new("RGB",(900, ((len(files)+3)//4)*167),"#637276")
for i,f in enumerate(files):
 im=Image.open(f).convert("RGBA");print(i,f.name,im.size)
 im=im.crop((0,0,min(im.width,im.height),im.height)) if im.width>im.height*2.1 else im
 im=im.crop(im.getbbox());im.thumbnail((210,140))
 x=i%4*225;y=i//4*167;out.paste(im,(x,y),im);ImageDraw.Draw(out).text((x+8,y+140),str(i),fill="white")
out.save("ColGame/build/misheard/assets.jpg")
