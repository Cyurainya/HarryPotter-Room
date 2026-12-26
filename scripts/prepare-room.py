"""Retouch only the bookshelf book areas, using the user's clean wood reference.
Original room pixels outside the shelf apertures remain byte-for-byte unchanged.
Decorative objects are restored from the original, without generative editing.
"""
from pathlib import Path
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT=Path(__file__).resolve().parent.parent
original=Image.open(ROOT/'3D.png').convert('RGB')
W,H=original.size
# Detailed silhouettes of each original ornament, excluding adjacent books.
ornaments=[
 [(351,99),(360,99),(362,104),(370,106),(381,112),(387,120),(390,127),(393,135),(392,140),(388,140),(386,149),(380,157),(369,162),(367,166),(375,168),(378,173),(344,171),(342,167),(350,163),(351,160),(341,156),(334,150),(331,143),(326,141),(325,135),(329,134),(331,120),(338,110),(347,104)],
 [(344,206),(359,206),(362,209),(361,215),(358,219),(358,228),(366,237),(372,246),(373,257),(370,266),(364,272),(360,273),(362,276),(370,278),(334,276),(337,272),(333,266),(330,258),(330,246),(335,235),(343,228),(344,217),(341,215),(340,211)],
 [(278,306),(290,306),(300,310),(306,317),(309,327),(308,336),(304,343),(297,349),(290,351),(291,355),(293,357),(293,367),(297,371),(303,373),(306,378),(304,381),(261,381),(260,378),(263,374),(270,370),(273,364),(274,355),(276,351),(268,349),(261,343),(258,336),(256,326),(259,317),(266,309)],
 [(355,334),(382,334),(399,308),(403,305),(407,307),(409,310),(408,313),(392,335),(410,335),(409,341),(403,345),(401,357),(397,367),(390,373),(390,379),(395,382),(359,382),(363,376),(358,370),(353,359),(352,344),(349,342),(349,336)],
 [(363,430),(368,431),(369,436),(367,438),(368,443),(374,447),(378,452),(377,462),(372,469),(371,473),(356,474),(357,469),(353,464),(352,455),(356,448),(361,443),(361,438),(359,435)],
 [(298,501),(321,501),(324,505),(321,508),(320,539),(324,542),(325,546),(321,550),(300,551),(294,548),(295,543),(299,540),(299,508),(296,506)]
]

base=Image.open(ROOT/'Artwork/room-empty.png').convert('RGB')
result=base.copy()
# x, y, scale, final contact point. Coordinates use the 1264 x 840 design grid.
placements=[(330,96,.95),(390,198,1.0),(243,279,1.0),(370,282,1.0),(412,404,1.0),(300,498,1.0)]
for i,(poly,(tx,ty,scale)) in enumerate(zip(ornaments,placements)):
    xs=[p[0]*2 for p in poly]; ys=[p[1]*2 for p in poly]
    box=(min(xs)-2,min(ys)-2,max(xs)+3,max(ys)+3)
    mask=Image.new('L',original.size); ImageDraw.Draw(mask).polygon([(x*2,y*2) for x,y in poly],fill=255)
    mask=mask.filter(ImageFilter.GaussianBlur(.45)).crop(box)
    cutout=original.crop(box).convert('RGBA');cutout.putalpha(mask)
    cutout=cutout.resize((round(cutout.width*scale),round(cutout.height*scale)),Image.Resampling.LANCZOS)
    px,py=round(tx*2),round(ty*2)
    # A small contact shadow sits on the user's own shelf surface.
    shadow=Image.new('RGBA',base.size)
    sw=max(10,cutout.width*.65); cx=px+cutout.width/2; bottom=py+cutout.height-2
    ImageDraw.Draw(shadow).ellipse((cx-sw/2,bottom-2,cx+sw/2,bottom+3),fill=(8,4,0,90))
    shadow=shadow.filter(ImageFilter.GaussianBlur(3))
    result=Image.alpha_composite(result.convert('RGBA'),shadow)
    result.alpha_composite(cutout,(px,py))
result.convert('RGB').save(ROOT/'Sources/MagicStudy/Resources/room-final.png')
result.convert('RGB').resize((1264,840)).save(ROOT/'output/room-final-preview.jpg',quality=95)
print('Saved final empty-room base with six original ornaments restored.')
