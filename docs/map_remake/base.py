import json,sys
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from scipy import ndimage as nd
K=5; N=288
F=lambda s:ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc",s)
def rings(parts):
    out=[];op=[list(p) for p in parts]
    while op:
        r=op.pop()
        while r[0]!=r[-1]:
            k=next((i for i,p in enumerate(op) if r[-1] in(p[0],p[-1])),None)
            if k is None:break
            p=op.pop(k); r+=(p if p[0]==r[-1] else p[::-1])[1:]
        if len(r)>=3: out.append(r)
    return out
def base(name,roads=True,buildings=True):
    d=json.load(open('../../tools/real_map/'+name+'.json',encoding='utf8'));s=d['shapes'];g=d['heights']
    z=np.array(g['z'],float).reshape(g['rows'],g['cols'])
    yy,xx=(np.mgrid[0:N*K,0:N*K]+.5)/K/g['step']
    z=nd.map_coordinates(z,[yy,xx],order=3,mode='nearest')
    t=((z-z.min())/(np.percentile(z,99)-z.min())).clip(0,1)
    stops=np.array([[208,222,180],[214,206,160],[202,176,134],[176,146,112]],float)
    a=np.stack([np.interp(t,[0,.35,.7,1],stops[:,i]) for i in range(3)],-1)
    gy,gx=np.gradient(nd.gaussian_filter(z,4),20/K); sh=(1-1.6*(gx+gy)*.7).clip(.72,1.15)
    im=Image.fromarray((a*sh[...,None]).clip(0,255).astype('uint8')).convert('RGB')
    def fill(l,c):
        m=Image.new('L',im.size,0);dr=ImageDraw.Draw(m)
        for q in s[l]:
            for r in rings(q['outer']):dr.polygon([(x*K,y*K) for x,y in r],fill=150 if c[0]==122 else 255)
            for r in rings(q['inner']):dr.polygon([(x*K,y*K) for x,y in r],fill=0)
        im.paste(c,(0,0),m)
    fill('wood',(122,158,108));fill('forest',(122,158,108));fill('water',(112,162,208))
    dr=ImageDraw.Draw(im)
    for q in s['river']:
        for l in q['outer']: dr.line([(x*K,y*K) for x,y in l],fill=(112,162,208),width=8)
    if buildings: fill('building',(180,108,98)); dr=ImageDraw.Draw(im)
    if roads:
        for q in s['road']:
            w={'motorway':6,'trunk':6,'primary':5,'secondary':4,'tertiary':3}.get(q['tag'],1)
            for l in q['outer']: dr.line([(x*K,y*K) for x,y in l],fill=(80,80,80),width=w)
    return im
def grid(im):
    dr=ImageDraw.Draw(im)
    for v in range(0,N,32):
        dr.line([(v*K,0),(v*K,N*K)],fill=(255,255,255));dr.line([(0,v*K),(N*K,v*K)],fill=(255,255,255))
        dr.text((v*K+2,2),str(v),font=F(18),fill=(0,0,0));dr.text((2,v*K+2),str(v),font=F(18),fill=(0,0,0))
    return im
