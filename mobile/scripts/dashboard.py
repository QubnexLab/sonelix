import json, os, subprocess, sys, threading, time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / 'mobile' / 'app'
STATE = {'logs': [], 'status': 'idle', 'device': None, 'last_reload': None, 'last_error': None, 'devtools_url': None, 'auto_reload': True, 'last_change': None}
LOCK = threading.Lock()
FLUTTER = None
DESIGN_FILE = ROOT / 'mobile' / 'app' / 'lib' / 'src' / 'theme' / 'dev_design_overrides.dart'
DESIGN_HISTORY = []
WATCH_EXTS = {'.dart'}

def log(msg):
    line = f"[{time.strftime('%H:%M:%S')}] {msg}"
    with LOCK:
        STATE['logs'].append(line)
        STATE['logs'] = STATE['logs'][-400:]
    print(line, flush=True)

def adb(*args):
    adb_path = os.environ.get('ADB', r'C:\Users\love\android-sdk\platform-tools\adb.exe')
    try:
        r = subprocess.run([adb_path, *args], capture_output=True, text=True, timeout=15)
        return (r.stdout + (r.stderr or '')).strip()
    except Exception as e:
        return str(e)

def device_info():
    out = adb('devices')
    serial = None
    for line in out.splitlines():
        if line.endswith('\tdevice'):
            serial = line.split('\t')[0]
            break
    if not serial:
        STATE['device'] = None
        return None
    info = {
        'serial': serial,
        'model': adb('-s', serial, 'shell', 'getprop', 'ro.product.model'),
        'android': adb('-s', serial, 'shell', 'getprop', 'ro.build.version.release'),
        'abi': adb('-s', serial, 'shell', 'getprop', 'ro.product.cpu.abi'),
        'sdk': adb('-s', serial, 'shell', 'getprop', 'ro.build.version.sdk'),
        'size': adb('-s', serial, 'shell', 'wm', 'size'),
        'density': adb('-s', serial, 'shell', 'wm', 'density'),
    }
    STATE['device'] = info
    return info

def run_cmd(cmd, cwd=None):
    log('$ ' + ' '.join(cmd))
    p = subprocess.run(cmd, cwd=cwd or str(APP), capture_output=True, text=True)
    out = (p.stdout or '') + (p.stderr or '')
    for line in out.splitlines()[-120:]:
        log(line)
    return p.returncode, out

def read_design():
    text = DESIGN_FILE.read_text(encoding='utf-8') if DESIGN_FILE.exists() else ''
    import re
    def get(pattern, cast=str, default=None):
        m=re.search(pattern, text)
        return cast(m.group(1)) if m else default
    return {
        'seedColor': get(r'seedColor = 0x([0-9A-Fa-f]+);', lambda x: '#'+x[-6:], '#6A5AE0'),
        'themeMode': get(r"themeMode = '([^']+)'", str, 'system'),
        'fontScale': get(r'fontScale = ([0-9.]+);', float, 1.0),
        'cornerRadius': get(r'cornerRadius = ([0-9.]+);', float, 20.0),
        'spacingScale': get(r'spacingScale = ([0-9.]+);', float, 1.0),
        'animationScale': get(r'animationScale = ([0-9.]+);', float, 1.0),
        'amoled': get(r'amoled = (true|false);', lambda x: x=='true', False),
    }

def write_design(d):
    DESIGN_HISTORY.append(DESIGN_FILE.read_text(encoding='utf-8') if DESIGN_FILE.exists() else '')
    seed = str(d.get('seedColor','#6A5AE0')).lstrip('#')
    if len(seed)==6: seed='FF'+seed.upper()
    themeMode = d.get('themeMode','system')
    if themeMode not in ('system','light','dark'): themeMode='system'
    fontScale = max(0.8, min(1.6, float(d.get('fontScale',1.0))))
    cornerRadius = max(0.0, min(40.0, float(d.get('cornerRadius',20.0))))
    spacingScale = max(0.8, min(1.4, float(d.get('spacingScale',1.0))))
    animationScale = max(0.0, min(2.0, float(d.get('animationScale',1.0))))
    amoled = bool(d.get('amoled', False))
    content = f'''/// Dev/live-editor design overrides.
///
/// This file is edited by Sonelix Live Studio dashboard (Apply action).
/// Keep values valid Dart constants.
library;

import 'package:flutter/material.dart';

class DevDesignOverrides {{
  static const bool enabled = true;
  static const int seedColor = 0x{seed};
  static const String themeMode = '{themeMode}'; // system|light|dark
  static const double fontScale = {fontScale:.2f};
  static const double cornerRadius = {cornerRadius:.1f};
  static const double spacingScale = {spacingScale:.2f};
  static const double animationScale = {animationScale:.2f};
  static const bool amoled = {str(amoled).lower()};
}}
'''
    DESIGN_FILE.write_text(content, encoding='utf-8')
    return read_design()

def undo_design():
    if not DESIGN_HISTORY: return {'error':'nothing to undo'}
    DESIGN_FILE.write_text(DESIGN_HISTORY.pop(), encoding='utf-8')
    return read_design()

def flutter_run():
    global FLUTTER
    if FLUTTER and FLUTTER.poll() is None:
        return 'already running'
    dev = device_info()
    serial = dev.get('serial','') if dev else ''
    flutter = os.environ.get('FLUTTER', r'C:\Users\love\devtools\flutter-sdk\flutter\bin\flutter.bat')
    cmd = [flutter, 'run', '--debug', '--dart-define-from-file=spotify.json']
    if serial: cmd += ['-d', serial]
    debug_apk = APP / 'build' / 'app' / 'outputs' / 'flutter-apk' / 'app-debug.apk'
    if debug_apk.exists():
        cmd += ['--use-application-binary', str(debug_apk)]
    FLUTTER = subprocess.Popen(cmd, cwd=str(APP), stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
    STATE['status'] = 'running'
    STATE['devtools_url'] = None
    def reader():
        for line in FLUTTER.stdout:
            l = line.rstrip()
            log(l)
            if 'Flutter DevTools debugger and profiler' in l or 'devtools' in l.lower() and l.startswith('http'):
                for token in l.split():
                    if token.startswith('http') and 'devtools' in token.lower():
                        STATE['devtools_url'] = token.strip()
            if 'A Dart VM Service on' in l and not STATE.get('devtools_url'):
                # keep as hint
                pass
            if 'Exception' in l or 'Error:' in l:
                STATE['last_error'] = l
        STATE['status'] = 'exited'
    threading.Thread(target=reader, daemon=True).start()
    return 'started'

def send_flutter(key):
    global FLUTTER
    if not FLUTTER or FLUTTER.poll() is not None:
        return 'flutter not running'
    try:
        FLUTTER.stdin.write(key)
        FLUTTER.stdin.flush()
        STATE['last_reload'] = time.strftime('%H:%M:%S')
        return 'sent ' + key.strip()
    except Exception as e:
        return str(e)

def watch_sources():
    roots = [APP/'lib']
    mtimes = {}
    def scan():
        for root in roots:
            if not root.exists(): continue
            for p in root.rglob('*.dart'):
                try: mtimes[str(p)] = p.stat().st_mtime
                except Exception: pass
    scan()
    while True:
        time.sleep(1.5)
        if not STATE.get('auto_reload'):
            scan(); continue
        changed = []
        for root in roots:
            if not root.exists(): continue
            for p in root.rglob('*.dart'):
                try: m = p.stat().st_mtime
                except Exception: continue
                k=str(p)
                old = mtimes.get(k)
                mtimes[k]=m
                if old is not None and m > old:
                    changed.append(p.name)
        if changed and FLUTTER and FLUTTER.poll() is None:
            STATE['last_change'] = ', '.join(changed[:3])
            log('auto-reload: detected change in ' + STATE['last_change'])
            send_flutter('r')

class H(BaseHTTPRequestHandler):
    def _json(self, obj, code=200):
        b = json.dumps(obj).encode()
        self.send_response(code); self.send_header('Content-Type','application/json'); self.send_header('Content-Length',str(len(b))); self.end_headers(); self.wfile.write(b)
    def _html(self):
        html = (ROOT/'mobile'/'scripts'/'dashboard.html').read_bytes()
        self.send_response(200); self.send_header('Content-Type','text/html; charset=utf-8'); self.send_header('Content-Length',str(len(html))); self.end_headers(); self.wfile.write(html)
    def do_GET(self):
        if self.path == '/' or self.path.startswith('/index'):
            return self._html()
        if self.path == '/api/status':
            device_info()
            with LOCK:
                return self._json({'status':STATE['status'],'device':STATE['device'],'last_reload':STATE['last_reload'],'last_error':STATE['last_error'],'logs':STATE['logs'][-120:], 'design': read_design(), 'devtools_url': STATE.get('devtools_url'), 'auto_reload': STATE.get('auto_reload', True), 'last_change': STATE.get('last_change')})
        if self.path == '/api/design':
            return self._json(read_design())
        if self.path == '/api/screenshot':
            dev = STATE.get('device') or device_info()
            serial = (dev or {}).get('serial')
            if not serial: return self._json({'error':'no device'}, 400)
            out = ROOT/'mobile'/'screenshots'/'dashboard-shot.png'
            out.parent.mkdir(parents=True, exist_ok=True)
            adb_path = os.environ.get('ADB', r'C:\Users\love\android-sdk\platform-tools\adb.exe')
            subprocess.run([adb_path,'-s',serial,'shell','screencap','-p','/sdcard/sonelix_shot.png'], capture_output=True)
            subprocess.run([adb_path,'-s',serial,'pull','/sdcard/sonelix_shot.png',str(out)], capture_output=True)
            b = out.read_bytes() if out.exists() else b''
            self.send_response(200); self.send_header('Content-Type','image/png'); self.send_header('Cache-Control','no-store'); self.send_header('Content-Length',str(len(b))); self.end_headers(); self.wfile.write(b); return
        self.send_response(404); self.end_headers()
    def do_POST(self):
        length = int(self.headers.get('Content-Length',0)); body = self.rfile.read(length)
        if self.path == '/api/hot-reload': return self._json({'result': send_flutter('r')})
        if self.path == '/api/hot-restart': return self._json({'result': send_flutter('R')})
        if self.path == '/api/flutter-run': return self._json({'result': flutter_run()})
        if self.path == '/api/stop':
            global FLUTTER
            if FLUTTER and FLUTTER.poll() is None:
                FLUTTER.terminate(); STATE['status']='stopped'; return self._json({'result':'stopped'})
            return self._json({'result':'not running'})
        if self.path == '/api/analyze':
            code,out = run_cmd([os.environ.get('FLUTTER', r'C:\Users\love\devtools\flutter-sdk\flutter\bin\flutter.bat'),'analyze','--no-pub'])
            return self._json({'code':code})
        if self.path == '/api/test':
            code,out = run_cmd([os.environ.get('FLUTTER', r'C:\Users\love\devtools\flutter-sdk\flutter\bin\flutter.bat'),'test','--no-pub'])
            return self._json({'code':code})
        if self.path == '/api/design':
            try:
                d=json.loads(body.decode('utf-8') or '{}')
                res = write_design(d)
                hot = send_flutter('r')
                return self._json({'ok':True,'design':res,'hot_reload':hot})
            except Exception as e:
                return self._json({'error':str(e)},400)
        if self.path == '/api/design-undo':
            res = undo_design(); hot = send_flutter('r'); return self._json({'ok':True,'design':res,'hot_reload':hot})
        if self.path == '/api/git-diff':
            code,out = run_cmd(['git','diff','--','mobile/app/lib/src/theme/dev_design_overrides.dart'], cwd=str(ROOT))
            return self._json({'diff':out})
        if self.path == '/api/auto-reload':
            try:
                d=json.loads(body.decode('utf-8') or '{}')
                STATE['auto_reload'] = bool(d.get('enabled', True))
                return self._json({'auto_reload': STATE['auto_reload']})
            except Exception:
                STATE['auto_reload'] = not STATE.get('auto_reload', True)
                return self._json({'auto_reload': STATE['auto_reload']})
        if self.path == '/api/open-devtools':
            url = STATE.get('devtools_url')
            if url:
                subprocess.Popen(['cmd','/c','start','',url])
                return self._json({'ok':True,'url':url})
            return self._json({'error':'DevTools URL not captured yet. Start flutter run first.'}, 400)
        self.send_response(404); self.end_headers()
    def log_message(self, *a): pass

if __name__ == '__main__':
    os.environ.setdefault('ADB', r'C:\Users\love\android-sdk\platform-tools\adb.exe')
    os.environ.setdefault('ANDROID_HOME', r'C:\Users\love\android-sdk')
    os.environ.setdefault('ANDROID_SDK_ROOT', r'C:\Users\love\android-sdk')
    os.environ.setdefault('FLUTTER', r'C:\Users\love\devtools\flutter-sdk\flutter\bin\flutter.bat')
    port = int(os.environ.get('SONELIX_DASHBOARD_PORT','8765'))
    server = HTTPServer(('127.0.0.1', port), H)
    log(f'Sonelix dashboard: http://127.0.0.1:{port}')
    device_info()
    threading.Thread(target=watch_sources, daemon=True).start()
    server.serve_forever()
