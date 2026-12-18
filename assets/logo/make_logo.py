import os, sys
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
import cairosvg
OUT=sys.argv[1]; os.makedirs(OUT,exist_ok=True)
D='/usr/share/fonts/truetype/google-fonts/ofl/'
bold=instantiateVariableFont(TTFont(D+'dmsans/DMSans[opsz,wght].ttf'),{'wght':700,'opsz':14})
ital=TTFont(D+'crimsontext/CrimsonText-Italic.ttf')
def text_path(font,s,size,x,y,track=0.0):
    gs=font.getGlyphSet(); cmap=font.getBestCmap(); upm=font['head'].unitsPerEm
    sc=size/upm; pen=SVGPathPen(gs); cx=x
    for ch in s:
        g=cmap[ord(ch)]
        tp=TransformPen(pen,(sc,0,0,-sc,cx,y)); gs[g].draw(tp)
        cx+=gs[g].width*sc+track*size
    return pen.getCommands(), cx-x-track*size
CRES='M70.01 55.13 A22 22 0 1 1 48.81 24.03 A18.92 18.92 0 0 0 70.01 55.13 Z'
def mark(col,tx=0,ty=0,s=1.0):
    return (f'<g transform="translate({tx} {ty}) scale({s})"><path d="{CRES}" fill="{col}"/>'
            f'<rect x="33" y="75.25" width="34" height="3.5" rx="1.75" fill="{col}"/></g>')
def svg(w,h,body,bg=None):
    b=f'<rect width="{w}" height="{h}" fill="{bg}"/>' if bg else ''
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">{b}{body}</svg>\n'
AMBER='#F2B66D'; NIGHT='#12141C'; TEXT='#ECEAF2'; DARK_AMBER='#B7792F'; INK='#1E1B16'; CREAM='#FBF6EC'
files={}
# icon (dark rounded square, with glow)
files['logo-icon']=svg(512,512,f'<defs><radialGradient id="g" cx="50%" cy="42%" r="60%"><stop offset="0" stop-color="#2C2618"/><stop offset="1" stop-color="{NIGHT}"/></radialGradient></defs><rect width="512" height="512" rx="116" fill="url(#g)"/>'+mark(AMBER,-0.0,0,5.12))
files['logo-mark-amber']=svg(100,100,mark(AMBER))
files['logo-mark-dark']=svg(100,100,mark(INK))
files['logo-mark-white']=svg(100,100,mark('#FFFFFF'))
# horizontal: mark 120 tall (scale 1.2), word size 64
def horizontal(mcol,tcol,bg=None):
    p,w=text_path(bold,'One Line a Day',64,108,83,-0.02)
    W=int(108+w+24)
    return svg(W,120,mark(mcol,0,0,1.2)+f'<path d="{p}" fill="{tcol}"/>',bg)
files['logo-horizontal-dark-bg']=horizontal(AMBER,TEXT,NIGHT)
files['logo-horizontal-on-dark']=horizontal(AMBER,TEXT)
files['logo-horizontal-on-light']=horizontal(DARK_AMBER,INK)
files['logo-horizontal-white']=horizontal('#FFFFFF','#FFFFFF')
files['logo-horizontal-ink']=horizontal(INK,INK)
# stacked with tagline
def stacked(mcol,tcol,tag,bg):
    W=760
    p1,w1=text_path(bold,'One Line a Day',72,0,0,-0.02)
    p2,w2=text_path(ital,'Personal media. Not social media.',40,0,0)
    a,_=text_path(bold,'One Line a Day',72,(W-w1)/2,285,-0.02)
    b,_=text_path(ital,'Personal media. Not social media.',40,(W-w2)/2,342)
    return svg(W,390,mark(mcol,(W-220)/2,20,2.2)+f'<path d="{a}" fill="{tcol}"/><path d="{b}" fill="{tag}"/>',bg)
files['logo-stacked-dark']=stacked(AMBER,TEXT,AMBER,NIGHT)
files['logo-stacked-light']=stacked(DARK_AMBER,INK,DARK_AMBER,CREAM)
for n,s in files.items():
    open(f'{OUT}/{n}.svg','w').write(s)
    sc=2 if n!='logo-icon' else 2
    if n.startswith('logo-mark'): sc=10
    cairosvg.svg2png(bytestring=s.encode(),write_to=f'{OUT}/{n}.png',scale=sc)
print(sorted(os.listdir(OUT)))
