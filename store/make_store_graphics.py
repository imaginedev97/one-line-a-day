import math, sys, os, glob
import cairocffi as cairo
from PIL import Image
BG=(0x12/255,0x14/255,0x1C/255); AMBER=(0xF2/255,0xB6/255,0x6D/255); TEXT=(0xEC/255,0xEA/255,0xF2/255); SOFT=(0xC9/255,0xCB/255,0xD8/255)
OUT='/home/claude/one-line-a-day/store'

def background(c,w,h):
    c.set_source_rgb(*BG); c.paint()
    g=cairo.RadialGradient(w*.5,h*.28,0,w*.5,h*.28,max(w,h)*.75)
    g.add_color_stop_rgba(0,0x2C/255,0x26/255,0x18/255,1); g.add_color_stop_rgba(1,*BG,1)
    c.set_source(g); c.paint()

def moon(c,cx,cy,u):
    r=u*0.22
    c.push_group()
    c.set_source_rgb(*AMBER); c.arc(cx,cy,r,0,2*math.pi); c.fill()
    c.set_operator(cairo.OPERATOR_CLEAR); c.arc(cx+u*0.11,cy-u*0.075,r*0.86,0,2*math.pi); c.fill()
    c.set_operator(cairo.OPERATOR_OVER)
    c.set_source_rgb(*AMBER); c.set_line_cap(cairo.LINE_CAP_ROUND); c.set_line_width(u*0.035)
    c.move_to(cx-u*0.17,cy+u*0.31); c.line_to(cx+u*0.17,cy+u*0.31); c.stroke()
    c.pop_group_to_source(); c.paint()

def text(c,s,x,y,size,font='DM Sans',bold=True,italic=False,rgb=TEXT,center=False):
    c.select_font_face(font, cairo.FONT_SLANT_ITALIC if italic else cairo.FONT_SLANT_NORMAL,
                       cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(size); c.set_source_rgb(*rgb)
    xb,yb,tw,th,_,_=c.text_extents(s)
    c.move_to(x-tw/2-xb if center else x, y); c.show_text(s)
    return tw

def feature():
    w,h=1024,500
    s=cairo.ImageSurface(cairo.FORMAT_RGB24,w,h); c=cairo.Context(s); background(c,w,h)
    moon(c,250,225,470)
    text(c,'One Line a Day',470,215,64)
    text(c,'Personal media. Not social media.',472,275,30,font='Crimson Text',bold=False,italic=True,rgb=AMBER)
    text(c,'One line today. A memory next year.',472,325,24,bold=False,rgb=SOFT)
    s.write_to_png(f'{OUT}/feature-graphic-1024x500.png')

def icon512():
    Image.open('/home/claude/one-line-a-day/assets/icon/icon.png').convert('RGB').resize((512,512),Image.LANCZOS).save(f'{OUT}/icon-512.png')

CAPTIONS={
 '2-write':  ('One line a day.', 'Thirty seconds, then seal it.'),
 '3-sealed': ('Sealed for a year.', 'It opens on the same day next year.'),
 '5-reveal': ('A message from your past self.', 'Plus every other year on that date.'),
 '6-vault':  ('Watch your year fill up.', 'Every sealed day, one calendar.'),
 '4-game':   ('A tiny daily game.', 'Your score is sealed too. Beat it next year.'),
 '1-onboarding': ('Personal media.', 'Not social media.'),
 '7-settings': ('Private by design.', 'Fingerprint lock. Your own Google Drive backup.'),
}
ORDER=['2-write','3-sealed','5-reveal','6-vault','4-game','1-onboarding']

def screenshot(name, src, n):
    W,H=1080,1920
    shot=Image.open(src).convert('RGB')
    sh=1440; sw=int(shot.width*sh/shot.height)
    shot=shot.resize((sw,sh),Image.LANCZOS)
    tmp=f'/tmp/_s_{name}.png'; shot.save(tmp)
    s=cairo.ImageSurface(cairo.FORMAT_RGB24,W,H); c=cairo.Context(s); background(c,W,H)
    t1,t2=CAPTIONS[name]
    text(c,t1,W/2,165,64,center=True)
    text(c,t2,W/2,235,34,bold=False,rgb=SOFT,center=True)
    x=(W-sw)/2; y=330; r=48
    # shadow + frame
    c.set_source_rgba(0,0,0,0.45)
    rounded(c,x-10+6,y-10+14,sw+20,sh+20,r+10); c.fill()
    c.set_source_rgb(0x2A/255,0x2E/255,0x3E/255); rounded(c,x-10,y-10,sw+20,sh+20,r+10); c.fill()
    img=cairo.ImageSurface.create_from_png(tmp)
    c.save(); rounded(c,x,y,sw,sh,r); c.clip(); c.set_source_surface(img,x,y); c.paint(); c.restore()
    s.write_to_png(f'{OUT}/screenshot-{n}-{name[2:]}.png')

def rounded(c,x,y,w,h,r):
    c.new_path(); c.arc(x+w-r,y+r,r,-math.pi/2,0); c.arc(x+w-r,y+h-r,r,0,math.pi/2)
    c.arc(x+r,y+h-r,r,math.pi/2,math.pi); c.arc(x+r,y+r,r,math.pi,3*math.pi/2); c.close_path()

if __name__=='__main__':
    os.makedirs(OUT,exist_ok=True)
    feature(); icon512()
    src=sys.argv[1] if len(sys.argv)>1 else None
    if src:
        n=1
        for name in ORDER:
            p=f'{src}/{name}.png'
            if os.path.exists(p) and os.path.getsize(p)>10000:
                screenshot(name,p,n); n+=1
            else: print('missing',name)
    print(sorted(os.listdir(OUT)))
