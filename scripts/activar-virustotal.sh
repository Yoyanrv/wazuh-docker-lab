#!/usr/bin/env bash
# Activa FIM + VirusTotal + borrado automático en el manager de Wazuh.
# Pide la API key sin mostrarla. La clave queda solo en wazuh_manager.conf (dentro del
# submódulo, que no se sube a tu repositorio) y en el volumen del manager.
# Se puede repetir: sustituye el bloque anterior en lugar de duplicarlo.
set -euo pipefail
umask 077

RAIZ=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
ORIGEN="$RAIZ/config/fim-virustotal"
CONF="$RAIZ/wazuh-docker/single-node/config/wazuh_cluster/wazuh_manager.conf"
MANAGER=${MANAGER:-single-node-wazuh.manager-1}
REGLAS=/var/ossec/etc/rules/fim_virustotal_rules.xml
OSSEC=/var/ossec/etc/ossec.conf
# SHA-256 del fichero de prueba EICAR, para comprobar la clave
EICAR=275a021bbfb6489e54d471899f7db9d1663fc695ec2fe2a2c4538aabf651fd0f

[[ -f "$CONF" ]] || { echo "No encuentro $CONF" >&2; exit 1; }
docker exec "$MANAGER" true || { echo "El manager no está en marcha" >&2; exit 1; }

read -rsp "API key de VirusTotal (no se verá al pegarla): " CLAVE; echo
[[ $CLAVE =~ ^[0-9a-fA-F]{64}$ ]] || { echo "La clave debe tener 64 caracteres hexadecimales" >&2; exit 1; }

# La clave va por la entrada estándar para que no aparezca en la lista de procesos
CODIGO=$(printf 'header = "x-apikey: %s"\n' "$CLAVE" |
  curl -sS -K - -o /dev/null -w '%{http_code}' "https://www.virustotal.com/api/v3/files/$EICAR") || true
[[ "$CODIGO" == 200 ]] || { echo "VirusTotal ha respondido $CODIGO. 401: clave incorrecta; 429: cuota agotada" >&2; exit 1; }
echo "Clave correcta"

# Copias para volver atrás si la configuración no es válida
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cp "$CONF" "$TMP/conf"
docker exec "$MANAGER" cat "$OSSEC" > "$TMP/ossec"
# Si el manager tiene cambios que no están en el host, copiar encima los borraría
if ! diff -q "$TMP/conf" "$TMP/ossec" > /dev/null; then
  echo "La configuración del manager no coincide con $CONF." >&2
  echo "Compara las dos antes de seguir (no la compartas si ya contiene la clave)" >&2
  exit 1
fi
docker exec "$MANAGER" sh -c "cat $REGLAS 2>/dev/null || true" > "$TMP/reglas"

VT_CLAVE=$CLAVE python3 - "$CONF" "$ORIGEN/manager-virustotal.xml" <<'PY'
import os, re, sys
conf, bloque = sys.argv[1:]
INI, FIN = '<!-- INICIO fim-virustotal -->', '<!-- FIN fim-virustotal -->'
texto = open(conf, encoding='utf-8').read()
texto = re.sub(r'\n*' + re.escape(INI) + r'.*?' + re.escape(FIN) + r'\n*', '\n', texto, flags=re.S)
nuevo = open(bloque, encoding='utf-8').read().replace('TU_API_KEY', os.environ['VT_CLAVE'])
open(conf, 'w', encoding='utf-8').write(f'{texto.rstrip()}\n\n{INI}\n{nuevo.strip()}\n{FIN}\n')
PY
chmod 600 "$CONF"

docker exec -i "$MANAGER" sh -c "cat > $OSSEC" < "$CONF"
docker exec -i "$MANAGER" sh -c "cat > $REGLAS && chown wazuh:wazuh $REGLAS && chmod 660 $REGLAS" \
  < "$ORIGEN/fim_virustotal_rules.xml"

# Comprueba reglas y configuración antes de reiniciar. Una regla mal escrita solo da un
# aviso ("will be ignored") y Wazuh arranca sin ella, así que también se busca ese texto
VALIDA=si
PRUEBA=$(docker exec "$MANAGER" /var/ossec/bin/wazuh-analysisd -t 2>&1) || VALIDA=no
if [[ "$VALIDA" == no ]] || grep -q 'will be ignored' <<< "$PRUEBA"; then
  echo "$PRUEBA" >&2
  echo "Configuración no válida: restauro la anterior" >&2
  cat "$TMP/conf" > "$CONF"
  docker exec -i "$MANAGER" sh -c "cat > $OSSEC" < "$TMP/ossec"
  if [[ -s "$TMP/reglas" ]]; then
    docker exec -i "$MANAGER" sh -c "cat > $REGLAS" < "$TMP/reglas"
  else
    docker exec "$MANAGER" rm -f "$REGLAS"
  fi
  exit 1
fi

echo "Configuración válida. Reiniciando el manager..."
docker exec "$MANAGER" /var/ossec/bin/wazuh-control restart > /dev/null 2>&1 || true
# "status" devuelve error si hay algún servicio opcional parado, por eso se mira la salida
ESTADO=$(docker exec "$MANAGER" /var/ossec/bin/wazuh-control status || true)
for SERVICIO in wazuh-analysisd wazuh-remoted wazuh-integratord; do
  grep -q "$SERVICIO is running" <<< "$ESTADO" || { echo "$SERVICIO no ha arrancado" >&2; exit 1; }
done
echo "Listo: manager reiniciado y VirusTotal activado"
