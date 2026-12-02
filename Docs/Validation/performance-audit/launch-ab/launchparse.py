import sys, re, xml.etree.ElementTree as ET
sp, tp, label = sys.argv[1:4]
# First sample of the app's process approximates process start (dyld).
first = None
for m in re.finditer(r'<sample-time id="\d+" fmt="[^"]*">(\d+)</sample-time>', open(tp).read()):
    first = int(m.group(1)); break
r = ET.parse(sp).getroot()
ids = {e.attrib['id']: e for e in r.iter() if 'id' in e.attrib}
R = lambda e: ids[e.attrib['ref']] if e is not None and 'ref' in e.attrib else e
ev = {}
for row in r.iter('row'):
    c = {x.tag: R(x) for x in row}
    n = c.get('signpost-name'); t = c.get('event-time'); k = c.get('event-type')
    if n is None or t is None: continue
    key = (k.attrib.get('fmt') if k is not None else '') + ' ' + n.attrib.get('fmt', '')
    ev.setdefault(key, int(t.text))
fs = ev.get('Event First Scripture laid out'); rl = ev.get('Begin Reader load')
if fs and first:
    print(f"{label}: start->first Scripture {(fs-first)/1e6:7.1f} ms | reader load->Scripture {(fs-rl)/1e6:6.1f} ms")
else:
    print(label, 'missing', list(ev)[:5], first)
