"""Original open satchel elevations. Origin of the cavity is (72, 110)."""
from pathlib import Path
import random, json
root=Path(__file__).resolve().parents[2]
out=root/'.dsh-tmp/prop_atelier/bags'
out.mkdir(exist_ok=True,parents=True)
items=json.loads((root/'data/items_v12.json').read_text(encoding='utf-8-sig'))
for i,(key,spec) in enumerate(items['bags'].items()):
    random.seed(189+i)
    w=int(spec['inner_x_cm']*10); h=int(spec['inner_y_cm']*10)
    x=w//2
    a,b,c=[('#985634','#da9456','#593529'),('#285352','#519080','#1b3a39'),('#374f70','#7194ab','#1d314b')][i]
    svg=f"""<svg xmlns="http://www.w3.org/2000/svg" width="{w+144}" height="{h+200}" viewBox="-72 -110 {w+144} {h+200}">
<defs>
<linearGradient id="hide" x1="0" y1="0" x2=".9" y2=".5"><stop stop-color="#5b2e25"/><stop offset=".13" stop-color="#bc7042"/><stop offset=".57" stop-color="#a4522b"/><stop offset="1" stop-color="#693521"/></linearGradient>
<linearGradient id="canvas" x1=".35" y1="0" x2=".6" y2="1"><stop stop-color="{b}"/><stop offset=".35" stop-color="{a}"/><stop offset="1" stop-color="{c}"/></linearGradient>
<linearGradient id="brass" x1=".4" x2=".6" y1="0" y2="1"><stop stop-color="#ffdf89"/><stop offset=".42" stop-color="#edb664"/><stop offset="1" stop-color="#a85829"/></linearGradient>
<radialGradient id="inside" cx=".5" cy=".4" r=".72"><stop stop-color="#714836"/><stop offset=".73" stop-color="#553529"/><stop offset="1" stop-color="#2d1b1d"/></radialGradient></defs>
<g stroke="#42241f" stroke-width="4" stroke-linejoin="round" stroke-linecap="round">
<path d="M{x-56} -46 q9 -98 112 0" stroke="#4b261a" stroke-width="24" fill="none"/>
<path d="M{x-56} -46 q9 -98 112 0" stroke="#9e582f" stroke-width="16" fill="none"/>
<path d="M{x-56} -50 q9 -98 112 0" stroke="#efbb75" stroke-dasharray="4 6" stroke-width="2" fill="none"/>
<path fill="url(#canvas)" d="M-28 14 Q-30 -61 13 -54 Q{x} -73 {w-13} -54 Q{w+29} -55 {w+29} 15 V{h-2} Q{w+28} {h+58} {w-31} {h+58} H28 Q-30 {h+60} -28 {h-2} Z"/>
<path d="M-15 -5 Q-22 -47 18 -43 Q{x} -58 {w-18} -43 Q{w+20} -47 {w+16} -4" fill="none" stroke="#ffdfa4" stroke-dasharray="5 6" stroke-width="1.8"/>
<rect x="-11" y="-7" width="{w+22}" height="{h+18}" rx="10" fill="url(#inside)" stroke="#49271c"/>
<path d="M0 0 H{w}" stroke="#ffdb81" stroke-width="3" stroke-dasharray="10 9" opacity=".78"/>
<path d="M8 10 V{h-9} H{w-9} V10" fill="none" stroke="#dfa978" stroke-dasharray="3 7" stroke-width="1.6" opacity=".52"/>"""
    for j in range(720):
        u=random.randint(9,w-15); v=random.randint(6,h-8)
        col=random.choice(['#ffd293','#ffdbb3','#211517','#402329'])
        svg+=f'<path d="M{u} {v}l{random.randint(2,7)} -2" opacity=".07" stroke="{col}" stroke-width="1.6"/>'
    for side in [1,-1]:
        svg+=f"""<g transform="translate({0 if side==1 else w} 0) scale({side} 1)">
<path fill="url(#canvas)" d="M-23 {h*.44} q-32 -8 -34 22 l-5 {h*.30} q1 26 37 23 Z"/>
<path fill="url(#hide)" d="M-29 {h*.43} q-43 -8 -32 24 q16 13 32 5 Z"/>
<circle cx="-47" cy="{h*.43+18}" r="5" fill="url(#brass)" stroke-width="2"/>
<path fill="url(#hide)" d="M-28 -15 q17 -14 28 0 V{h} l-18 19 l-14 -17 Q-22 {x} -28 -15 Z"/>
<path d="M-8 -4 V{h+4} M-21 12 V{h-9}" stroke="#f1bd84" stroke-width="1.6" stroke-dasharray="5 6" fill="none"/>
<path d="M-33 -12 h36 v30 h-36 z" fill="url(#brass)" stroke-width="2"/>
<ellipse cx="-15" cy="3" rx="6" ry="5" fill="#67402a" stroke-width="2"/>
<path d="M25 -61 h28 v53 l-14 8 l-14 -8 z" fill="url(#hide)" stroke-width="3"/>
<rect x="20" y="-44" width="39" height="21" fill="none" rx="4" stroke="#ffcf72" stroke-width="5"/>
<path d="M39 -26 v-13" stroke="#ffcf72" stroke-width="3"/></g>"""
    svg+=f"""<path fill="url(#hide)" d="M-28 {h-6} Q{x} {h+6} {w+28} {h-6} Q{w+39} {h+43} {w-15} {h+53} Q{x} {h+75} 15 {h+53} Q-35 {h+48} -28 {h-6} Z"/>
<path d="M-20 {h+3} Q{x} {h+15} {w+20} {h+3} M-15 {h+35} Q{x} {h+67} {w+15} {h+35}" fill="none" stroke="#ffcd86" stroke-width="2" stroke-dasharray="4 6"/>
<path d="M{x-38} {h+3} h76 l-5 43 l-33 17 l-33 -17 z" fill="url(#canvas)" stroke-width="3"/>
<circle cx="{x}" cy="{h+31}" r="18" fill="url(#brass)" stroke-width="3"/>
<path d="M{x} {h+20} l7 12 l-7 9 l-7 -9 Z" fill="#684127" stroke="none"/>"""
    for j in range(i+1):
        u=x+(j-i*.5)*18
        svg+=f'<path d="M{u} -42 l5 10 l-5 10 l-5 -10 Z" fill="url(#brass)" stroke-width="1"/>'
    (out/(key+'.svg')).write_text(svg+'</g></svg>')
