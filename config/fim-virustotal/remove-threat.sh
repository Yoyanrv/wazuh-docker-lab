#!/bin/bash
# Active response de Wazuh: borra un fichero que VirusTotal ha marcado como malicioso.
# Se instala en el agente, en /var/ossec/active-response/bin/remove-threat.sh
#
# Basado en el ejemplo oficial de Wazuh 4.14, con tres comprobaciones añadidas:
#   1. El fichero tiene que estar dentro de DIR_PERMITIDO.
#   2. Tiene que ser un fichero normal, no un enlace ni un directorio.
#   3. Su SHA-1 tiene que ser el mismo que analizó VirusTotal.

DIR_PERMITIDO="/var/www/html"
LOG="/var/ossec/logs/active-responses.log"
# El decoder ar_log_json de Wazuh espera exactamente este prefijo en el log
NOMBRE="active-response/bin/remove-threat.sh"

# wazuh-execd envía la alerta por la entrada estándar, en una sola línea JSON
read -r ENTRADA

registrar() {
  local mensaje="$1"
  local codigo="$2"
  printf '%s %s: %s %s\n' "$(date '+%Y/%m/%d %H:%M:%S')" "$NOMBRE" "$ENTRADA" "$mensaje" >> "$LOG"
  exit "$codigo"
}

ACCION=$(jq -r '.command // empty' <<< "$ENTRADA")
FICHERO=$(jq -r '.parameters.alert.data.virustotal.source.file // empty' <<< "$ENTRADA")
SHA1_VT=$(jq -r '.parameters.alert.data.virustotal.source.sha1 // empty' <<< "$ENTRADA")

[[ "$ACCION" == "add" ]] || exit 0
[[ -n "$FICHERO" && -n "$SHA1_VT" ]] || registrar "Error removing threat" 1

# realpath resuelve los ".." y los enlaces de las carpetas intermedias
CARPETA=$(realpath -e -- "$(dirname -- "$FICHERO")" 2>/dev/null)
case "$CARPETA/" in
  "$DIR_PERMITIDO"/*) ;;
  *) registrar "Skipped threat removal: path not allowed" 0 ;;
esac
RUTA="$CARPETA/$(basename -- "$FICHERO")"

if [[ -L "$RUTA" || ! -f "$RUTA" ]]; then
  registrar "Skipped threat removal: not a regular file" 0
fi

# La alerta trae los hashes MD5 y SHA-1; el SHA-256 solo aparece dentro de un enlace.
# SHA-1 basta aquí: confirma que el fichero no ha cambiado desde el análisis, no que sea seguro
SHA1_ACTUAL=$(sha1sum < "$RUTA" | cut -d ' ' -f 1)
if [[ "$SHA1_ACTUAL" != "$SHA1_VT" ]]; then
  registrar "Skipped threat removal: file changed since scan" 0
fi

if rm -f -- "$RUTA" && [[ ! -e "$RUTA" ]]; then
  registrar "Successfully removed threat" 0
else
  registrar "Error removing threat" 1
fi
