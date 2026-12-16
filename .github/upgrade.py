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
    target('^Results$',True)


def start():
    shell('am','force-stop','app.ag5.life')
    shell('am','start','-W','-n','app.ag5.life/.MainActivity')
    time.sleep(4)


if sys.argv[1]=='seed':
    result_page()
    date=target(r'\d{4}-\d\d-\d\d.*Nothing yet',True)
    Path('sample.txt').write_text(re.search(r'\d{4}-\d\d-\d\d',date).group())
    target('^Uni
    target(Path('sample.txt').read_text()+'.*Uni')
    shell('am','force-stop','app.ag5.life')
elif sys.argv[1]=='verify':
    target('^Open Profile$')
    result_page()
    target(Path('sample.txt').read_text()+'.*Uni')
    target(r'\d{4}-\d\d-\d\d.*Nothing yet',True)
    target('^Uni
    start()
    result_page()
    target(Path('sample.txt').read_text()+'.*Uni')
    target(r'\d{4}-\d\d-\d\d.*Uni')
    print('Migration and post-upgrade write verified')
    start()
elif sys.argv[1]=='profile':
    target('^Profile$',True)
    target('Connect Gmail')
,True)
    target(Path('sample.txt').read_text()+'.*Uni')
    shell('am','force-stop','app.ag5.life')
elif sys.argv[1]=='verify':
    target('^Open Profile$')
    result_page()
    target(Path('sample.txt').read_text()+'.*Uni')
    target(r'\d{4}-\d\d-\d\d.*Nothing yet',True)
    target('^Possible$',True)
    start()
    result_page()
    target(Path('sample.txt').read_text()+'.*Uni')
    target(r'\d{4}-\d\d-\d\d.*Possible')
    print('Migration and post-upgrade write verified')
    start()
elif sys.argv[1]=='profile':
    target('^Profile$',True)
    target('Connect Gmail')
,True)
    start()
    result_page()
    target(Path('sample.txt').read_text()+'.*Uni')
    target(r'\d{4}-\d\d-\d\d.*Possible')
    print('Migration and post-upgrade write verified')
    start()
elif sys.argv[1]=='profile':
    target('^Profile$',True)
    target('Connect Gmail')
,True)
    target(Path('sample.txt').read_text()+'.*Uni')
    shell('am','force-stop','app.ag5.life')
elif sys.argv[1]=='verify':
    target('^Open Profile$')
    result_page()
    target(Path('sample.txt').read_text()+'.*Uni')
    target(r'\d{4}-\d\d-\d\d.*Nothing yet',True)
    target('^Possible$',True)
    start()
    result_page()
    target(Path('sample.txt').read_text()+'.*Uni')
    target(r'\d{4}-\d\d-\d\d.*Possible')
    print('Migration and post-upgrade write verified')
    start()
elif sys.argv[1]=='profile':
    target('^Profile$',True)
    target('Connect Gmail')
