#!/usr/bin/env python3
"""Exercise the real native confirmation dialog in an isolated --demo instance.
Requires macOS Accessibility/Automation approval for the invoking terminal.
Never run against a non-demo data directory.
"""
import argparse,subprocess,struct,json,time,uuid,pathlib
p=argparse.ArgumentParser();p.add_argument('--app',required=True);p.add_argument('--data-dir',required=True);a=p.parse_args()
assert a.data_dir.startswith('/tmp/an-'), 'Use an isolated an-* demo directory'
commands=subprocess.check_output(['ps','-axo','pid=,command='],text=True).splitlines()
pids=[int(line.strip().split(None,1)[0]) for line in commands if '/Contents/MacOS/AccountNative --demo --data-dir '+a.data_dir+' ' in line]
assert len(pids)==1,pids
pid=pids[0]
def request(button):
 data=json.dumps({'url':'https://github.com','nonce':str(uuid.uuid4()),'time':time.time()}).encode()
 proc=subprocess.Popen([str(pathlib.Path(a.app)/'Contents/MacOS/AccountBridge'),'--data-dir',a.data_dir],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
 proc.stdin.write(struct.pack('<I',len(data))+data);proc.stdin.flush()
 time.sleep(1)
 script=f'''tell application "System Events"
 tell first application process whose unix id is {pid}
  set frontmost to true
  click button "{button}" of window 1
 end tell
end tell'''
 result=subprocess.run(['osascript','-e',script],capture_output=True,text=True,timeout=10)
 if result.returncode:proc.terminate();raise RuntimeError(result.stderr)
 header=proc.stdout.read(4);assert len(header)==4
 n=struct.unpack('<I',header)[0];response=json.loads(proc.stdout.read(n));proc.wait(timeout=5)
 return response
r=request('允许本次填充');assert r.get('username')=='lin@example.com' and len(r.get('password',''))==20, 'Expected synthetic demo credential';r.clear();print('PASS real native confirmation returns exactly one synthetic credential')
r=request('拒绝');assert r.get('error')=='未授权' and 'password' not in r;print('PASS real native denial returns no credential')
