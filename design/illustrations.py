"""Flat tool illustrations in Workshop Kraft colours (no gradients, no glow).
Writes SVGs to design/illustrations/*.svg. Rasterised to PNG by design/render.mjs.
Each drawing sits on a 200x200 canvas with a soft flat floor shadow; the app puts it on the `tile` colour.
"""
import os

R, RS, RH = "#C2410C", "#B43C0A", "#E8773F"     # rust body, rust shade, rust highlight
D, DD = "#3A3127", "#1B1712"                     # grips
M1, M2, M3 = "#E1D4BC", "#9A8E7A", "#746A5A"      # warm metal light / mid / dark
LED = "#6FCF97"
SH = '<ellipse cx="100" cy="172" rx="64" ry="7" fill="#1B1712" opacity=".10"/>'


def svg(body, shadow=True):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200">{SH if shadow else ""}{body}</svg>'


def vents(x, y, n=3, h=14, gap=6, c=DD):
    return "".join(f'<rect x="{x + i * gap}" y="{y}" width="2.6" height="{h}" rx="1.3" fill="{c}"/>' for i in range(n))


ART = {}

ART["drill"] = svg(f'''
<rect x="58" y="108" width="34" height="50" rx="7" fill="{D}"/>
<rect x="54" y="150" width="46" height="14" rx="5" fill="{RS}"/>
<rect x="56" y="150" width="42" height="5" rx="2.5" fill="{R}"/>
<path d="M40 70 h82 a12 12 0 0 1 12 12 v22 a12 12 0 0 1 -12 12 h-82 a14 14 0 0 1 -14 -14 v-18 a14 14 0 0 1 14 -14z" fill="{R}"/>
<rect x="34" y="76" width="70" height="6" rx="3" fill="{RH}"/>
{vents(46, 90, 3, 14)}
<circle cx="112" cy="93" r="3.4" fill="{LED}"/>
<rect x="134" y="80" width="18" height="26" rx="4" fill="{M2}"/>
<rect x="152" y="86" width="12" height="14" rx="2" fill="{M1}"/>
<rect x="164" y="91" width="24" height="4" rx="2" fill="{M2}"/>
<rect x="72" y="116" width="8" height="12" rx="3" fill="{DD}"/>''')

ART["grinder"] = svg(f'''
<path d="M22 92 a14 14 0 0 1 14 -14 h66 a10 10 0 0 1 10 10 v20 a10 10 0 0 1 -10 10 h-66 a14 14 0 0 1 -14 -14z" fill="{R}"/>
<rect x="16" y="86" width="18" height="24" rx="8" fill="{D}"/>
<rect x="36" y="82" width="60" height="6" rx="3" fill="{RH}"/>
{vents(52, 94, 3, 12)}
<circle cx="88" cy="99" r="3.2" fill="{LED}"/>
<rect x="104" y="80" width="22" height="38" rx="6" fill="{D}"/>
<path d="M120 58 h8 v40 h-8 z" fill="{M3}"/>
<path d="M122 52 a10 10 0 0 1 10 -10 h14 v8 h-14 a2 2 0 0 0 -2 2 v10 h-8z" fill="{DD}"/>
<ellipse cx="148" cy="99" rx="12" ry="44" fill="{M1}"/>
<ellipse cx="148" cy="99" rx="7" ry="30" fill="{M2}"/>
<ellipse cx="148" cy="99" rx="3" ry="8" fill="{M3}"/>
<path d="M140 54 a46 46 0 0 1 26 22 l-8 4 a38 38 0 0 0 -22 -18z" fill="{D}"/>''')

ART["marble"] = svg(f'''
<rect x="34" y="128" width="124" height="10" rx="3" fill="{M2}"/>
<circle cx="112" cy="112" r="40" fill="{M1}"/>
<circle cx="112" cy="112" r="30" fill="none" stroke="{M2}" stroke-width="2" stroke-dasharray="4 5"/>
<circle cx="112" cy="112" r="8" fill="{M3}"/>
<path d="M66 112 a46 46 0 0 1 92 0 v4 h-92z" fill="{R}"/>
<path d="M74 104 a38 38 0 0 1 22 -26" stroke="{RH}" stroke-width="6" fill="none" stroke-linecap="round"/>
<rect x="40" y="96" width="44" height="22" rx="9" fill="{D}"/>
<rect x="22" y="100" width="24" height="14" rx="6" fill="{DD}"/>
<circle cx="132" cy="94" r="3.2" fill="{LED}"/>''')

ART["saw"] = svg(f'''
<circle cx="104" cy="116" r="46" fill="{M1}"/>
<g fill="{M2}">{''.join(f'<rect x="102" y="66" width="4" height="8" transform="rotate({a} 104 116)"/>' for a in range(0, 360, 20))}</g>
<circle cx="104" cy="116" r="12" fill="{M3}"/>
<circle cx="104" cy="116" r="4" fill="{M1}"/>
<path d="M46 116 a58 58 0 0 1 116 0z" fill="{R}"/>
<path d="M58 104 a46 46 0 0 1 36 -32" stroke="{RH}" stroke-width="6" fill="none" stroke-linecap="round"/>
<path d="M120 58 q22 -8 40 8 l-8 10 q-14 -10 -28 -6z" fill="{D}"/>
<rect x="40" y="114" width="128" height="8" rx="3" fill="{DD}"/>
<circle cx="122" cy="96" r="3.2" fill="{LED}"/>''')

ART["hammer"] = svg(f'''
<rect x="64" y="104" width="30" height="52" rx="7" fill="{DD}"/>
<rect x="60" y="148" width="38" height="12" rx="5" fill="{D}"/>
<path d="M30 74 h96 a10 10 0 0 1 10 10 v22 a10 10 0 0 1 -10 10 h-96 a10 10 0 0 1 -10 -10 v-22 a10 10 0 0 1 10 -10z" fill="{R}"/>
<rect x="28" y="80" width="80" height="6" rx="3" fill="{RH}"/>
<rect x="66" y="58" width="26" height="18" rx="5" fill="{D}"/>
{vents(36, 92, 4, 12)}
<circle cx="116" cy="95" r="3.2" fill="{LED}"/>
<rect x="136" y="84" width="16" height="22" rx="4" fill="{D}"/>
<rect x="152" y="91" width="36" height="7" rx="2" fill="{M2}"/>''')

ART["heatgun"] = svg(f'''
<path d="M52 108 h26 l-6 52 h-18z" fill="{D}"/>
<rect x="30" y="70" width="98" height="44" rx="12" fill="{R}"/>
<rect x="40" y="76" width="64" height="6" rx="3" fill="{RH}"/>
<circle cx="116" cy="92" r="3.2" fill="{LED}"/>
<rect x="126" y="78" width="22" height="28" rx="6" fill="{D}"/>
<rect x="146" y="82" width="12" height="20" rx="3" fill="{M2}"/>
<path d="M166 80 q8 12 0 24 M176 74 q12 18 0 36 M186 70 q14 22 0 44" stroke="{RH}" stroke-width="4" fill="none" stroke-linecap="round"/>''')

ART["blower"] = svg(f'''
<circle cx="76" cy="96" r="34" fill="{R}"/>
<circle cx="76" cy="96" r="20" fill="{D}"/>
<g stroke="{M2}" stroke-width="3" stroke-linecap="round">{''.join(f'<line x1="76" y1="96" x2="76" y2="80" transform="rotate({a} 76 96)"/>' for a in range(0, 360, 45))}</g>
<rect x="100" y="86" width="74" height="20" rx="6" fill="{R}"/>
<rect x="104" y="89" width="50" height="5" rx="2.5" fill="{RH}"/>
<path d="M56 126 h30 l-4 34 h-22z" fill="{D}"/>
<circle cx="98" cy="72" r="3.2" fill="{LED}"/>''')

ART["accessories"] = svg(f'''
<rect x="34" y="52" width="132" height="108" rx="12" fill="{D}"/>
<rect x="44" y="62" width="112" height="88" rx="6" fill="{DD}"/>
{''.join(f'<rect x="{54 + i * 13}" y="{72 + i * 3}" width="7" height="{66 - i * 4}" rx="2" fill="{M1}"/><rect x="{54 + i * 13}" y="{72 + i * 3}" width="7" height="9" rx="2" fill="{R}"/>' for i in range(8))}''')

ART["gear"] = svg(f'''
<g transform="translate(100 104)">
<g fill="{M2}">{''.join(f'<rect x="-9" y="-64" width="18" height="24" rx="3" transform="rotate({a})"/>' for a in range(0, 360, 40))}</g>
<circle r="48" fill="{M2}"/><circle r="40" fill="{M1}"/><circle r="17" fill="{M3}"/><circle r="8" fill="{DD}"/>
</g>''')

ART["cdrill"] = svg(f'''
<rect x="60" y="106" width="30" height="40" rx="7" fill="{DD}"/>
<rect x="50" y="140" width="52" height="24" rx="6" fill="{D}"/>
<rect x="56" y="146" width="40" height="5" rx="2.5" fill="{R}"/>
<path d="M44 70 h74 a12 12 0 0 1 12 12 v18 a12 12 0 0 1 -12 12 h-74 a14 14 0 0 1 -14 -14 v-14 a14 14 0 0 1 14 -14z" fill="{R}"/>
<rect x="40" y="76" width="62" height="6" rx="3" fill="{RH}"/>
<circle cx="110" cy="91" r="3.2" fill="{LED}"/>
<rect x="130" y="78" width="16" height="26" rx="4" fill="{D}"/>
<rect x="146" y="84" width="12" height="14" rx="2" fill="{M2}"/>
<path d="M158 88 h24 l-4 6 h-20z" fill="{M1}"/>''')

ART["impact"] = svg(f'''
<rect x="64" y="106" width="28" height="38" rx="7" fill="{DD}"/>
<rect x="54" y="138" width="48" height="24" rx="6" fill="{D}"/>
<rect x="60" y="144" width="36" height="5" rx="2.5" fill="{R}"/>
<path d="M48 70 h66 a14 14 0 0 1 14 14 v14 a14 14 0 0 1 -14 14 h-66 a14 14 0 0 1 -14 -14 v-14 a14 14 0 0 1 14 -14z" fill="{R}"/>
<rect x="44" y="76" width="56" height="6" rx="3" fill="{RH}"/>
<circle cx="108" cy="91" r="3.2" fill="{LED}"/>
<rect x="128" y="76" width="26" height="30" rx="8" fill="{D}"/>
<rect x="154" y="84" width="14" height="14" rx="2" fill="{M2}"/>
<rect x="168" y="86" width="12" height="10" fill="{M1}"/>''')

ART["battery"] = svg(f'''
<rect x="40" y="92" width="120" height="64" rx="10" fill="{D}"/>
<rect x="40" y="92" width="120" height="16" rx="8" fill="{DD}"/>
<rect x="52" y="66" width="96" height="30" rx="8" fill="{R}"/>
<rect x="60" y="72" width="60" height="5" rx="2.5" fill="{RH}"/>
{''.join(f'<rect x="{106 + i * 10}" y="124" width="7" height="14" rx="2" fill="{LED if i < 3 else M3}"/>' for i in range(4))}
<rect x="56" y="120" width="34" height="22" rx="3" fill="{R}"/>''')

ART["charger"] = svg(f'''
<rect x="34" y="100" width="132" height="56" rx="12" fill="{D}"/>
<rect x="46" y="88" width="108" height="24" rx="8" fill="{DD}"/>
<rect x="70" y="80" width="60" height="16" rx="4" fill="{M3}"/>
<circle cx="64" cy="128" r="5" fill="{LED}"/><circle cx="82" cy="128" r="5" fill="{RH}"/>
<rect x="108" y="122" width="44" height="12" rx="3" fill="{R}"/>
<path d="M166 128 q20 0 20 -24 v-30" stroke="{DD}" stroke-width="5" fill="none" stroke-linecap="round"/>''')

ART["welder"] = svg(f'''
<rect x="34" y="62" width="132" height="96" rx="10" fill="{R}"/>
<rect x="44" y="72" width="70" height="44" rx="5" fill="{DD}"/>
<rect x="52" y="82" width="34" height="14" rx="2" fill="{LED}"/>
<rect x="52" y="102" width="54" height="5" rx="2.5" fill="{M3}"/>
<circle cx="140" cy="88" r="12" fill="{D}"/><rect x="138" y="77" width="4" height="10" rx="2" fill="{M1}"/>
<circle cx="132" cy="136" r="6" fill="{DD}"/><circle cx="152" cy="136" r="6" fill="{DD}"/>
<rect x="52" y="44" width="96" height="12" rx="6" fill="{D}"/>
<rect x="64" y="50" width="8" height="14" fill="{D}"/><rect x="128" y="50" width="8" height="14" fill="{D}"/>
{vents(48, 128, 6, 18, 7, RS)}''')

ART["mig"] = svg(f'''
<rect x="30" y="58" width="108" height="100" rx="10" fill="{R}"/>
<rect x="40" y="68" width="58" height="40" rx="5" fill="{DD}"/>
<rect x="48" y="78" width="30" height="12" rx="2" fill="{LED}"/>
<circle cx="118" cy="84" r="10" fill="{D}"/><circle cx="118" cy="114" r="10" fill="{D}"/>
<circle cx="52" cy="140" r="6" fill="{DD}"/><circle cx="72" cy="140" r="6" fill="{DD}"/>
<path d="M138 122 q30 0 34 26 l6 18" stroke="{DD}" stroke-width="6" fill="none" stroke-linecap="round"/>
<rect x="168" y="152" width="20" height="10" rx="4" fill="{M2}" transform="rotate(20 178 157)"/>''')

ART["cable"] = svg(f'''
<circle cx="100" cy="104" r="56" fill="none" stroke="{DD}" stroke-width="14"/>
<circle cx="100" cy="104" r="36" fill="none" stroke="{D}" stroke-width="14"/>
<circle cx="100" cy="104" r="18" fill="{M2}"/>
<path d="M150 132 q18 14 22 34" stroke="{DD}" stroke-width="12" fill="none" stroke-linecap="round"/>
<rect x="160" y="156" width="20" height="16" rx="3" fill="{R}"/>''')

ART["helmet"] = svg(f'''
<path d="M48 80 a52 52 0 0 1 104 0 v40 q0 34 -52 42 q-52 -8 -52 -42z" fill="{D}"/>
<path d="M58 84 a42 42 0 0 1 84 0 v6 h-84z" fill="{DD}"/>
<rect x="66" y="94" width="68" height="34" rx="6" fill="{DD}"/>
<rect x="72" y="100" width="56" height="22" rx="3" fill="{LED}" opacity=".85"/>
<rect x="78" y="104" width="22" height="4" rx="2" fill="#E1D4BC" opacity=".8"/>
<rect x="88" y="138" width="24" height="10" rx="3" fill="{R}"/>''')

ART["brushcutter"] = svg(f'''
<line x1="40" y1="62" x2="160" y2="150" stroke="{M3}" stroke-width="7" stroke-linecap="round"/>
<rect x="22" y="40" width="54" height="40" rx="10" fill="{R}"/>
<rect x="28" y="46" width="36" height="6" rx="3" fill="{RH}"/>
<circle cx="40" cy="70" r="6" fill="{DD}"/>
<path d="M74 72 q14 -20 34 -10 M86 90 q-6 -24 14 -30" stroke="{DD}" stroke-width="6" fill="none" stroke-linecap="round"/>
<rect x="70" y="58" width="64" height="7" rx="3.5" fill="{DD}" transform="rotate(36 102 62)"/>
<ellipse cx="160" cy="152" rx="26" ry="8" fill="{M1}"/>
<ellipse cx="160" cy="150" rx="10" ry="6" fill="{R}"/>''')

ART["chainsaw"] = svg(f'''
<rect x="96" y="96" width="92" height="22" rx="11" fill="{M1}"/>
<rect x="96" y="96" width="92" height="22" rx="11" fill="none" stroke="{M3}" stroke-width="3" stroke-dasharray="5 4"/>
<rect x="30" y="78" width="78" height="60" rx="12" fill="{R}"/>
<rect x="36" y="84" width="50" height="6" rx="3" fill="{RH}"/>
<path d="M44 78 q-2 -26 24 -26 h20 q14 0 14 14 v12" stroke="{DD}" stroke-width="8" fill="none" stroke-linecap="round"/>
<rect x="22" y="112" width="30" height="16" rx="6" fill="{D}"/>
{vents(58, 100, 4, 16)}
<circle cx="96" cy="128" r="3.2" fill="{LED}"/>''')

ART["auger"] = svg(f'''
<rect x="96" y="96" width="8" height="70" fill="{M2}"/>
{''.join(f'<path d="M78 {108 + i * 14} q22 8 44 0" stroke="{M1}" stroke-width="6" fill="none" stroke-linecap="round"/>' for i in range(4))}
<rect x="66" y="60" width="68" height="40" rx="10" fill="{R}"/>
<rect x="72" y="66" width="44" height="6" rx="3" fill="{RH}"/>
<rect x="24" y="70" width="152" height="10" rx="5" fill="{DD}"/>
<rect x="18" y="64" width="16" height="22" rx="6" fill="{D}"/><rect x="166" y="64" width="16" height="22" rx="6" fill="{D}"/>''')

ART["sawchain"] = svg(f'''
<rect x="24" y="72" width="152" height="60" rx="30" fill="none" stroke="{M3}" stroke-width="12"/>
<rect x="24" y="72" width="152" height="60" rx="30" fill="none" stroke="{M1}" stroke-width="6" stroke-dasharray="8 6"/>
<circle cx="54" cy="102" r="14" fill="{R}"/><circle cx="54" cy="102" r="5" fill="{DD}"/>''')

ART["guidebar"] = svg(f'''
<path d="M24 86 h126 a18 18 0 0 1 0 36 h-126z" fill="{M1}"/>
<path d="M24 86 h126 a18 18 0 0 1 0 36 h-126z" fill="none" stroke="{M2}" stroke-width="3"/>
<rect x="34" y="98" width="30" height="12" rx="6" fill="{M3}"/>
<circle cx="150" cy="104" r="8" fill="{M2}"/>
<rect x="76" y="100" width="50" height="5" rx="2.5" fill="{R}"/>''')

ART["trimmerline"] = svg(f'''
<circle cx="100" cy="104" r="54" fill="{R}"/>
<circle cx="100" cy="104" r="44" fill="{RH}"/>
{''.join(f'<circle cx="100" cy="104" r="{r}" fill="none" stroke="{R}" stroke-width="2"/>' for r in (38, 32, 26))}
<circle cx="100" cy="104" r="18" fill="{D}"/>
<path d="M150 120 q20 10 26 40" stroke="{RH}" stroke-width="4" fill="none" stroke-linecap="round"/>''')

ART["generator"] = svg(f'''
<rect x="36" y="62" width="128" height="96" rx="8" fill="none" stroke="{D}" stroke-width="7"/>
<rect x="48" y="74" width="104" height="22" rx="8" fill="{R}"/>
<rect x="54" y="78" width="60" height="5" rx="2.5" fill="{RH}"/>
<rect x="52" y="102" width="56" height="44" rx="6" fill="{M2}"/>
{vents(60, 110, 6, 28, 7, M3)}
<rect x="114" y="102" width="34" height="44" rx="6" fill="{DD}"/>
<circle cx="124" cy="114" r="4" fill="{M1}"/><circle cx="138" cy="114" r="4" fill="{M1}"/>
<circle cx="131" cy="132" r="3.2" fill="{LED}"/>
<rect x="30" y="156" width="20" height="8" rx="3" fill="{DD}"/><rect x="150" y="156" width="20" height="8" rx="3" fill="{DD}"/>''')

ART["carwasher"] = svg(f'''
<rect x="62" y="70" width="70" height="78" rx="12" fill="{R}"/>
<rect x="68" y="76" width="44" height="6" rx="3" fill="{RH}"/>
<rect x="74" y="92" width="46" height="26" rx="6" fill="{D}"/>
<circle cx="97" cy="105" r="3.2" fill="{LED}"/>
<path d="M98 50 v20" stroke="{DD}" stroke-width="6" stroke-linecap="round"/>
<path d="M80 50 h36" stroke="{DD}" stroke-width="7" stroke-linecap="round"/>
<circle cx="74" cy="152" r="12" fill="{DD}"/><circle cx="74" cy="152" r="5" fill="{M2}"/>
<circle cx="122" cy="152" r="12" fill="{DD}"/><circle cx="122" cy="152" r="5" fill="{M2}"/>
<path d="M132 120 q30 0 30 -30 t20 -30" stroke="{D}" stroke-width="4" fill="none" stroke-linecap="round"/>
<rect x="170" y="48" width="8" height="26" rx="3" fill="{M3}" transform="rotate(30 174 61)"/>''')

ART["compressor"] = svg(f'''
<rect x="30" y="108" width="140" height="44" rx="22" fill="{R}"/>
<rect x="42" y="114" width="110" height="7" rx="3.5" fill="{RH}"/>
<rect x="66" y="70" width="58" height="38" rx="6" fill="{D}"/>
{vents(74, 78, 6, 22, 7, M3)}
<circle cx="146" cy="86" r="14" fill="{M1}" stroke="{M3}" stroke-width="3"/>
<path d="M146 86 l6 -7" stroke="{DD}" stroke-width="2.5" stroke-linecap="round"/>
<rect x="138" y="98" width="16" height="10" fill="{M2}"/>
<circle cx="52" cy="158" r="9" fill="{DD}"/><circle cx="148" cy="158" r="9" fill="{DD}"/>''')

ART["vacuum"] = svg(f'''
<path d="M56 74 h76 l-8 80 h-60z" fill="{R}"/>
<rect x="52" y="64" width="84" height="16" rx="6" fill="{D}"/>
<rect x="64" y="90" width="12" height="52" rx="6" fill="{RH}" opacity=".6"/>
<rect x="84" y="50" width="20" height="16" rx="5" fill="{DD}"/>
<circle cx="118" cy="72" r="3.2" fill="{LED}"/>
<path d="M136 100 q28 0 28 30 v20" stroke="{D}" stroke-width="7" fill="none" stroke-linecap="round"/>
<rect x="150" y="148" width="34" height="10" rx="4" fill="{M3}"/>
<circle cx="70" cy="158" r="6" fill="{DD}"/><circle cx="118" cy="158" r="6" fill="{DD}"/>''')

ART["sander"] = svg(f'''
<rect x="34" y="128" width="130" height="16" rx="4" fill="{M2}"/>
<rect x="34" y="140" width="130" height="8" rx="3" fill="{M3}"/>
<path d="M46 128 v-22 a20 20 0 0 1 20 -20 h70 a18 18 0 0 1 18 18 v24z" fill="{R}"/>
<rect x="60" y="92" width="70" height="6" rx="3" fill="{RH}"/>
{vents(110, 104, 4, 14)}
<path d="M64 86 q0 -36 36 -36 h20 q14 0 14 14 v22" stroke="{D}" stroke-width="12" fill="none" stroke-linecap="round"/>
<circle cx="80" cy="110" r="3.2" fill="{LED}"/>''')

ART["mixer"] = svg(f'''
<rect x="70" y="40" width="60" height="48" rx="12" fill="{R}"/>
<rect x="76" y="46" width="40" height="6" rx="3" fill="{RH}"/>
{vents(84, 60, 5, 16, 7)}
<rect x="30" y="56" width="140" height="12" rx="6" fill="{D}"/>
<rect x="94" y="88" width="12" height="10" fill="{M3}"/>
<rect x="97" y="98" width="6" height="46" fill="{M2}"/>
<path d="M100 144 c-24 0 -24 20 0 20 c24 0 24 -20 0 -20" stroke="{M3}" stroke-width="5" fill="none"/>
<path d="M82 154 h36" stroke="{M3}" stroke-width="5" stroke-linecap="round"/>''')

# product category tiles
ART["cat-power"] = ART["grinder"]
ART["cat-cordless"] = ART["cdrill"]
ART["cat-welding"] = ART["welder"]
ART["cat-garden"] = ART["brushcutter"]

if __name__ == "__main__":
    out = os.path.join(os.path.dirname(__file__), "illustrations")
    os.makedirs(out, exist_ok=True)
    for name, s in ART.items():
        with open(os.path.join(out, f"{name}.svg"), "w") as f:
            f.write(s)
    print(len(ART), "illustrations")
