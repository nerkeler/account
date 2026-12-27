#!/usr/bin/env python3
"""Run against a LOCKED demo app started with --data-dir. Uses synthetic requests."""
import argparse,json,subprocess,struct,time,uuid,socket,pathlib
p=argparse.ArgumentParser();p.add_argument('--app',required=True);p.add_argument('--data-dir',required=True);a=p.parse_args()
host=str(pathlib.Path(a.app)/'Contents/MacOS/AccountBridge')
def call(message):
 raw=json.dumps(message).encode();r=subprocess.run([host,'--data-dir',a.data_dir],input=struct.pack('<I',len(raw))+raw,capture_output=True,timeout=15)
 assert len(r.stdout)>=4, r.stderr
 n=struct.unpack('<I',r.stdout[:4])[0];assert n==len(r.stdout)-4
 return json.loads(r.stdout[4:])
request={'url':'https://github.com','nonce':str(uuid.uuid4()),'time':time.time()}
r=call(request);assert '请打开并解锁' in r.get('error',''),r
print('PASS signed native helper -> real Unix socket -> locked app denies credentials')
r=call(request);assert '重复请求' in r.get('error',''),r
print('PASS replayed nonce rejected by real application')
r=call({'url':'https://github.com','nonce':'invalid','time':time.time()});assert '无效' in r.get('error',''),r
print('PASS invalid native request rejected')
s=socket.socket(socket.AF_UNIX);s.settimeout(3);s.connect(str(pathlib.Path(a.data_dir)/'bridge.sock'))
try:s.sendall(json.dumps(request).encode()+b'\n');response=s.recv(4096)
except (BrokenPipeError,ConnectionResetError):response=b''
assert not response;s.close()
print('PASS unrelated same-user process cannot read credentials from socket')
