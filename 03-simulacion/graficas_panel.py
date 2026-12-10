
import csv
import re
import struct
import sys
import zlib
from pathlib import Path
from math import isfinite

stage = Path.cwd()
images = Path(sys.argv[1])
palette = [bytes.fromhex(s) for s in re.findall(r'x"([0-9A-F]{6})"', (stage/'text_video.vhd').read_text().split('signal x,y')[0])]
glyph = {int(n):int(b,2) for n,b in re.findall(r'(\d+)=>"([01]{8})"',(stage/'ui_assets_pkg.vhd').read_text())}
assert len(palette)==16
def png(path,w,h,rows):
    def chunk(name,data):
        payload=name+data
        return struct.pack('!I',len(data))+payload+struct.pack('!I',zlib.crc32(payload))
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('!IIBBBBB',w,h,8,2,0,0,0))
                     +chunk(b'IDAT',zlib.compress(b''.join(b'\x00'+r for r in rows),9))+chunk(b'IEND',b''))
for source,target in [('video_monitor','final_vga_monitor'),('video_grafico','final_vga_grafico'),('video_detenido','final_vga_detenido')]:
    directory=[int(s,16) for s in (stage/(source+'.hex')).read_text().split()]
    assert len(directory)==6144
    rows=[]
    for row in range(48):
        words=directory[row*128:(row+1)*128]
        for y in range(16):
            rb=bytearray()
            for word in words:
                char=word&255
                pix=glyph.get(16*char+y,0)
                fg,bg=palette[(word>>8)&15],palette[(word>>12)&15]
                for x in range(8):
                    rb.extend(fg if pix & (128>>x) else bg)
            rows.append(bytes(rb))
    png(images/(target+'.png'),1024,768,rows)

# A dimensioned local illustrative model: h in mm, d in %.
dt=.005
a,b=120.,40.
kp,ki,kd=8.,14.,.85
d0=10.
h,v,integ=0.,0.,0.
data=[]
for i in range(501):
    t=i*dt
    if i==80:
        v-=12.
    e=-h
    candidate=integ+ki*dt*e
    u=d0+kp*e+candidate-kd*v
    if 0<=u<=25 or (u<0 and e>0) or (u>25 and e<0):
        integ=candidate
    d=min(25.,max(0.,d0+kp*e+integ-kd*v))
    adc=round(max(0,min(255,180-20*h)))
    data.append((t,h,e,d,adc,integ))
    v+=dt*(a*h+b*(d-d0))
    h+=dt*v
assert all(isfinite(x) for row in data for x in row)
assert abs(data[-1][1])<0.03
with (stage/'simulacion_pid_modelo.csv').open('w',encoding='utf-8',newline='') as out:
    wr=csv.writer(out)
    wr.writerow(['t_s','h_mm','error_mm','pwm_pct','hall_modelo','integral_pct'])
    wr.writerows(tuple(round(x,6) for x in row) for row in data)
peak=max(abs(r[1]) for r in data)
lo=min(r[3] for r in data)
hi=max(r[3] for r in data)
settle=next(t for i,(t,*_) in enumerate(data) if t>=.4 and all(abs(r[1])<=.05 for r in data[i:]))
print(f'Pico {peak:.3f} mm; PWM {lo:.3f} a {hi:.3f}; entra en banda 0.05 mm en t={settle:.3f}s.')

def txt(x,y,t,size=16,col='#19374a',anchor='start'):
    return f'<text x="{x}" y="{y}" text-anchor="{anchor}" fill="{col}" font-family="Arial,sans-serif" font-size="{size}">{t}</text>'
def ln(x,y,X,Y,c='#9ab0b9',w=1.1,dash=''):
    return f'<path d="M{x:.1f} {y:.1f}L{X:.1f} {Y:.1f}" fill="none" stroke="{c}" stroke-width="{w}" stroke-dasharray="{dash}"/>'
def chart(name,title,subtitle,series):
    w,h=960,104+195*len(series)
    parts=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}"><rect width="{w}" height="{h}" fill="#f4f8fa"/>',
           txt(20,35,title,26),txt(20,62,subtitle,15,'#496979')]
    for i,(label,ticks,k,color,ref) in enumerate(series):
        top=89+195*i
        left,right=83,928
        ymin,ymax=min(ticks),max(ticks)
        xx=lambda t: left+(right-left)*t/2.5
        yy=lambda y: top+123*(ymax-y)/(ymax-ymin)
        parts.append(txt(left,top-5,label,14))
        for t in (0,.5,1,1.5,2,2.5):
            parts.extend([ln(xx(t),top,xx(t),top+123),txt(xx(t),top+145,f'{t:.1f}',13,anchor='middle')])
        for y in ticks:
            parts.extend([ln(left,yy(y),right,yy(y)),txt(left-12,yy(y)+4,y,12,anchor='end')])
        parts.append(ln(left,yy(ref),right,yy(ref),'#aa6025',1.7,'6 5'))
        parts.append(ln(xx(.4),top,xx(.4),top+123,'#7f6072',1.4,'4 5'))
        pts=' '.join(f'{xx(r[0]):.1f},{yy(r[k]):.1f}' for r in data)
        parts.append(f'<polyline points="{pts}" fill="none" stroke="{color}" stroke-width="2.6"/>')
        parts.append(txt(right,top+165,'Tiempo (s)',13,anchor='end'))
    parts.append('</svg>')
    (images/(name+'.svg')).write_text(''.join(parts),encoding='utf-8')

chart('final_modelo_pid','Respuesta del modelo PID ante una perturbación',
      'Simulación numérica · línea roja vertical: perturbación · línea discontinua horizontal: referencia',
      [('Desplazamiento del disco (mm)',[-.5,-.25,0,.25],1,'#137861',0),
       ('PWM calculado (%)',[0,5,10,15,20,25],3,'#255b90',10),
       ('Código Hall estimado (cuentas)',[165,175,185,195],4,'#137861',180)])
samples=[('Más cerca del núcleo',158),('Altura objetivo',180),('Más lejos del núcleo',197)]
p=['<svg xmlns="http://www.w3.org/2000/svg" width="860" height="365"><rect width="860" height="365" fill="#f4f8fa"/>',
   txt(20,34,'Lectura Hall en tres posiciones de banco',25),
   txt(20,61,'PWM al 10 % · disco sujeto · desplazamientos estimados a mano',15,'#486578')]
x=lambda v:247+540*v/255
for n in [0,64,128,192,255]:
    p.extend([ln(x(n),86,x(n),290),txt(x(n),310,n,14,anchor='middle')])
for j,(label,value) in enumerate(samples):
    y=115+j*69
    p.extend([txt(20,y+9,label),ln(x(0),y,x(value),y,'#197c63',6),
              f'<circle cx="{x(value)}" cy="{y}" r="7" fill="#197c63"/>',
              txt(x(value)+12,y+5,value,18)])
p.extend([txt(787,340,'Cuentas ADC',14,anchor='end'),'</svg>'])
(images/'final_hall_medidas.svg').write_text(''.join(p),encoding='utf-8')

