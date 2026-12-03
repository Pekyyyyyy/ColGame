from pathlib import Path
from PIL import Image,ImageDraw
base=Path(__file__).resolve().parent
rows={'first':[2,120,236,251,266,320,361,381], 'revenge':[11,78,123,177,230,277,295,333],'listen':[20,75,120,180,238,278,296,332],'lookout':[5,35,70,104,128,165,230,260], 'axe':[2,20,43,64,83,100,118,140]}
out=Image.new('RGB',(8*196,len(rows)*127))
for j,(k,seq) in enumerate(rows.items()):
 for i,n in enumerate(seq):
  f=base/k/('%04d.jpg'%n)
  if f.exists():out.paste(Image.open(f).resize((196,110)),(i*196,j*127))
  ImageDraw.Draw(out).text((i*196+4,j*127+111),f'{k} {n}')
out.save(base/'takes.jpg')
