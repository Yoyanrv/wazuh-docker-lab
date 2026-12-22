#!/usr/bin/env bash
# Guarda el último escaneo SCA del agente 001 y lo compara con el llamado "antes".
# Uso: ./medir-sca.sh antes        (primera medición)
#      ./medir-sca.sh despues      (siguientes mediciones)
# Los resultados se guardan fuera del repositorio, en ~/sca
set -euo pipefail
N=${1:?Falta el nombre de la medición, por ejemplo: antes}
mkdir -p ~/sca && cd ~/sca
API=https://localhost:55000
TOKEN=$(docker exec single-node-wazuh.dashboard-1 bash -c 'curl -k -s -u "$API_USERNAME:$API_PASSWORD" -X POST "https://wazuh.manager:55000/security/user/authenticate?raw=true"')
curl -k -s -H "Authorization: Bearer $TOKEN" "$API/sca/001" -o "$N-resumen.json"
curl -k -s -H "Authorization: Bearer $TOKEN" "$API/sca/001/checks/cis_ubuntu24-04?result=failed&limit=500" -o "$N-fallos.json"
python3 - "$N" <<'PY'
import json, sys
def items(f): return json.load(open(f))['data']['affected_items']
n = sys.argv[1]
for x in ('antes', n):
    r = items(f'{x}-resumen.json')[0]
    print(x, {k: r.get(k) for k in ('score', 'pass', 'fail', 'invalid', 'end_scan')})
a, b = ({c['id']: c['title'] for c in items(f'{x}-fallos.json')} for x in ('antes', n))
print('\nYa no fallan:')
for i in sorted(a.keys() - b.keys()): print(' +', i, a[i])
print('\nFallos nuevos:')
for i in sorted(b.keys() - a.keys()): print(' -', i, b[i])
PY
