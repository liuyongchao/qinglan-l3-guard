"""Build twice and stage the unpacked release without access to an upstream checkout."""
import hashlib
import json
from pathlib import Path
import os
import subprocess
import sys
import tarfile
import tempfile

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root))
from build import NAME, build

with tempfile.TemporaryDirectory() as tmp:
    folder = Path(tmp)
    first = build(folder)
    with tarfile.open(first) as tar:
        for m in tar:
            assert m.isfile() and m.name.startswith(NAME + '/') and '..' not in Path(m.name).parts
            dest = folder / m.name
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(tar.extractfile(m).read())
    source = folder / NAME
    for f in source.glob('*.sh'):
        subprocess.run(['sh','-n',f], check=True)
    subprocess.run([sys.executable,'build.py'], cwd=source, check=True)
    assert first.read_bytes() == (source/'dist'/first.name).read_bytes()
    assert (folder/'SHA256SUMS').read_text().split()[0] == hashlib.sha256(first.read_bytes()).hexdigest()
    target = folder / 'new-root'
    env = dict(os.environ, LAN_PREFIX='172.18.36', WG_CIDR='192.0.2.6/30', WAN_DEVICES='wan0 wwan0')
    subprocess.run(['sh','install.sh','--stage', target], cwd=source, env=env, check=True)
    for f in ['etc/init.d/l3-direct-dns','etc/init.d/l3-guard','etc/init.d/l3-tunnel',
              'etc/init.d/l3-events','usr/libexec/luci-theme-qinglan/register',
              'usr/libexec/rpcd/qinglan_l3','usr/local/sbin/l3-members']:
        assert os.access(target / f, os.X_OK), f
    for f in ['www/luci-static/qinglan/qinglan.css','www/luci-static/resources/view/qinglan/l3_tunnel.js',
              'usr/share/ucode/luci/template/themes/qinglan/header.ut','etc/l3-tunnel/wg_us0.conf.example']:
        assert (target / f).stat().st_size > 0, f
    for f in [*target.rglob('*.json'), target/'etc/l3-tunnel/sing-box.json.example']:
        json.loads(f.read_text())
    cfg = target/'etc/l3-tunnel'
    assert '36.18.172.in-addr.arpa' in (cfg/'direct-dnsmasq.conf').read_text()
    assert not (cfg/'wg_us0.conf').exists() and not (cfg/'sing-box.json').exists()
    assert not (cfg/'enabled-clients.txt').read_bytes()
    print('PASS: reproducible archive, offline rebuild, fresh staging, theme, RPC, services and examples')
