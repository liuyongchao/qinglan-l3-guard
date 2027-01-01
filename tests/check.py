"""Offline template and enrollment checks. No network or root privileges."""
import os
import re
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as work:
    work = Path(work)
    env = dict(os.environ, WG_CIDR='192.0.2.6/30', WAN_DEVICES='wan0 wwan0')
    for prefix in ['10.8.9', '172.21.135']:
        dest = work / prefix
        env['LAN_PREFIX'] = prefix
        subprocess.run(['sh', 'render.sh', dest], cwd=ROOT, env=env, check=True)
        files = [f for f in dest.rglob('*') if f.is_file()]
        assert len(files) == 11
        for f in files:
            assert not re.search(r'@[A-Z_]+@', f.read_text()), f
        scripts = dest / 'usr/local/sbin'
        assert '"wan0", "wwan0"' in (scripts / 'l3-switch').read_text()
        assert '192.0.2.6/30' in (dest / 'etc/init.d/l3-tunnel').read_text()
        for f in [dest / 'usr/libexec/rpcd/qinglan_l3', next(dest.rglob('*.js'))]:
            assert prefix.replace('.', '[.]') + '[.]' in f.read_text()
        state = work / 'members'
        state.write_text(f'{prefix}.7\n{prefix}.218\n')
        member = (scripts / 'l3-members').read_text().replace('/etc/l3-tunnel/enabled-clients.txt', '"$STATE_FIXTURE"')
        fixture = work / 'dhcp'
        data = ''
        for name, ident in [('sample',7),('@host[1]',218)]:
            data += f"dhcp.{name}=host\ndhcp.{name}.ip='{prefix}.{ident}'\ndhcp.{name}.mac='02:00:00:00:01:{ident:02x}'\n"
        def run():
            return subprocess.run(['sh','-c','uci() { cat "$UCI_FIXTURE"; }\n' + member],
                env=dict(env, STATE_FIXTURE=str(state), UCI_FIXTURE=str(fixture)), text=True, capture_output=True)
        fixture.write_text(data)
        r = run()
        assert r.returncode == 0 and r.stdout.splitlines() == ['7 02:00:00:00:01:07','218 02:00:00:00:01:da'], r
        fixture.write_text(data.replace('01:da', '01:07'))
        assert run().returncode != 0
        fixture.write_text('')
        assert run().returncode != 0
    for invalid in [dict(LAN_PREFIX='10.500.0'), dict(WG_CIDR='malformed'), dict(WAN_DEVICES='wan;bad'), dict(WAN_DEVICES='br-lan')]:
        r = subprocess.run(['sh','render.sh', work / 'invalid'], cwd=ROOT,
            env=dict(env, **invalid), capture_output=True)
        assert r.returncode != 0 and not (work / 'invalid').exists()
print('PASS: rendering, named and anonymous DHCP leases, conflicts, input validation')
