"""Exercise a signed Android update using disposable emulator data."""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path


def shell(*args):
    return subprocess.check_output(['adb', 'shell', *map(str,args)])


def nodes():
    shell('uiautomator','dump','/sdcard/ops.xml')
    xml = shell('cat','/sdcard/ops.xml')
    return [(e.get('content-desc','') or e.get('text',''), e.get('bounds',''))
            for e in ET.fromstring(xml).iter('node')]


def target(pattern,tap=False):
    for _ in range(3):
        data=nodes()
        for label,bounds in data:
            if re.search(pattern,label):
                print('Found',label)
                if tap:
                    x,y,r,b=map(int,re.findall(r'\d+',bounds))
                    shell('input','tap',(x+r)//2,(y+b)//2)
                    time.sleep(1)
                return label
        time.sleep(2)
    raise RuntimeError((pattern,data))


def result_page():
    if any(label == 'Overview' for label, _ in nodes()):
        target('^Overview$', True)
    elif any(label == 'Results' for label, _ in nodes()):
        target('^Results$', True)


def start():
    shell('am','force-stop','app.ag5.life')
    shell('am','start','-W','-n','app.ag5.life/.MainActivity')
    time.sleep(4)


def mark_uni():
    date=target(r'\d{4}-\d\d-\d\d.*Nothing yet',True)
    day=re.search(r'\d{4}-\d\d-\d\d',date).group()
    target('^Uni$',True)
    target(day+'.*Uni')
    return day


if sys.argv[1]=='seed':
    result_page()
    Path('sample.txt').write_text(mark_uni())
    shell('am','force-stop','app.ag5.life')
elif sys.argv[1]=='verify':
    target('^Open Profile$')
    result_page()
    target(Path('sample.txt').read_text()+'.*Uni')
    second=mark_uni()
    start()
    result_page()
    target(Path('sample.txt').read_text()+'.*Uni')
    target(second+'.*Uni')
    print('Migration and post-upgrade write verified')
    start()
elif sys.argv[1]=='profile':
    target('^Profile$',True)
    target('Connect Gmail')
