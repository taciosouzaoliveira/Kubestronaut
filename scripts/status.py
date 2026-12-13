import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

def run(*args):
    return subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL).strip()

def vm(*args):
    return run('virsh', '-c', 'qemu:///system', *args)

def remote(cmd):
    return run('bash', 'scripts/ssh.sh', 'cp', '-oBatchMode=yes', '-oConnectTimeout=4', cmd)

host = dict(zip(('total', 'used', 'free', 'shared', 'cache', 'available'),
                map(int, run('free', '-m').splitlines()[1].split()[1:])))
profile = Path('state/profile')
data = dict(profile=profile.read_text().strip() if profile.exists() else os.getenv('PROFILE'),
            host_mib=host, vms={}, addons={}, ready=[], pods=[])
for name in ('ks-cp', 'ks-w1', 'ks-w2'):
    active = vm('domstate', name) == 'running'
    stats = dict(line.split() for line in vm('dommemstat', name).splitlines()) if active else {}
    snap = vm('snapshot-current', name, '--name') if vm('snapshot-list', name, '--name') else None
    data['vms'][name] = dict(running=active, rss_mib=int(stats.get('rss',0))//1024, snapshot=snap)
if data['vms']['ks-cp']['running']:
    try:
        nodes = json.loads(remote('kubectl get nodes -o json'))['items']
        data['ready'] = [n['metadata']['name'] for n in nodes if any(
            c['type']=='Ready' and c['status']=='True' for c in n['status']['conditions'])]
        data['pods'] = remote('kubectl -n kube-system get pods --no-headers').splitlines()
        resources = remote('kubectl get deploy -A; kubectl get crd -o name')
        for key, match in [('local-path','local-path-provisioner'),('metrics-server','metrics-server'),
                           ('gateway-api','gatewayclasses.gateway.networking.k8s.io'),('ingress','ks-ingress')]:
            data['addons'][key] = match in resources
    except (subprocess.CalledProcessError, json.JSONDecodeError):
        data["error"] = "API Kubernetes ou SSH indisponível"
if data["profile"] == "cks":
    for name in "falco trivy sbom kube-bench gvisor apparmor seccomp audit encryption image-policy psa wireguard".split():
        data["addons"][name] = Path("state/addons", name).exists()
out = json.dumps(data if sys.argv[1]=='status' else data['addons'], indent=2)
if os.getenv('FORMAT')=='json' and sys.argv[1]=='status':
    with tempfile.NamedTemporaryFile('w', dir='state', prefix='ks-status-', delete=False) as tmp:
        tmp.write(out+'\n')
    Path(tmp.name).replace('state/status.json')
print(out)
