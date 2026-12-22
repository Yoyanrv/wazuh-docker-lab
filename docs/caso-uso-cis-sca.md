# Caso de uso 2: auditoría y bastionado CIS con SCA

> Realizado el 22/12/2026 sobre una máquina virtual propia del laboratorio.

## Resumen
El módulo **SCA** (*Security Configuration Assessment*) de Wazuh auditó un Ubuntu Server 24.04 con el benchmark **CIS Ubuntu Linux 24.04 LTS v1.0.0**. Antes de corregir nada se validaron los hallazgos, y se descubrió que el propio escaneo daba **18 falsos positivos** y ocultaba **1 fallo real**.

**Resultado:** del **50 %** (punto de partida con la medición corregida) al **64 %**, con **33 controles corregidos** y sin fallos nuevos. La nota se mantiene tras reiniciar la máquina.

![Resultado final en el dashboard](screenshots/02-cis-sca-despues.png)

## Evolución

| Medición | Nota | Correctos | Fallidos | No aplicables | Qué cambió |
|---|---|---|---|---|---|
| Primer escaneo | 43 % | 103 | 134 | 42 | |
| SSH medido bien | 46 % | 110 | 127 | 42 | Solo medición |
| Bastionado SSH | 51 % | 122 | 115 | 42 | 12 controles corregidos |
| Idioma del agente | 55 % | 132 | 105 | 42 | Solo medición |
| Cron, red y módulos | 62 % | 149 | 88 | 42 | 17 controles corregidos |
| **Final, tras reiniciar** | **64 %** | **153** | **83** | **43** | 4 corregidos y 1 pasa a no aplicable |

La nota es `correctos / (correctos + fallidos)`. De los 50 controles que se ganaron en total, 17 (netos) vienen de medir bien y 33 de bastionar. Por eso la mejora real se cuenta desde el 50 % (120 de 237) y no desde el 43 %.

## Validar antes de corregir

### 1. Controles de SSH que fallaban sin motivo
- **Síntoma:** fallaban casi todos los controles de `sshd`, incluso valores que ya son seguros por defecto.
- **Causa:** SCA ejecuta `sshd -T`, que necesita la carpeta `/run/sshd`. Con la activación por `ssh.socket`, esa carpeta no existía hasta la primera conexión, posterior al escaneo.
- **Prueba:** repetir el escaneo sin cambiar la configuración hizo desaparecer 8 fallos.
- **Fallo oculto:** apareció uno nuevo y real, el de los algoritmos `MACs`, que antes figuraba como correcto.
- **Solución:** arrancar siempre `ssh.service` en lugar de `ssh.socket`.

### 2. Paquetes que no estaban instalados
- **Síntoma:** fallaban controles como «Ensure GDM is removed» en un servidor sin escritorio.
- **Causa:** la regla busca el texto `package 'gdm3' is not installed`, pero con el sistema en español `dpkg-query` responde «el paquete no está instalado».
- **Prueba:** al ejecutar el agente con `LC_ALL=C` desaparecieron 10 fallos.
- **Solución:** definir el idioma solo para el servicio del agente:

```ini
# /etc/systemd/system/wazuh-agent.service.d/idioma.conf
[Service]
Environment=LC_ALL=C
```

## Controles corregidos

| Área | Controles | Qué se hizo |
|---|---|---|
| SSH y avisos | 12 | `AllowUsers`, sin acceso de root, límites de intentos y sesiones, MACs fuertes, sin reenvíos, permisos y aviso legal |
| Cron | 6 | `/etc/crontab` y `/etc/cron.*` accesibles solo para root |
| Red | 7 | Sin redirecciones ICMP ni *source routing*, filtro de ruta inversa y registro de paquetes sospechosos |
| Módulos del kernel | 4 | `dccp`, `tipc`, `rds` y `sctp` bloqueados |
| Paquetes y volcados | 4 + 1 no aplicable | Eliminados `telnet`, `ftp`, `rsync` y `apport`; volcados de memoria restringidos |

Los cambios están en ficheros propios (`10-cis-lab.conf`, `60-cis-lab.conf`...) para poder revisarlos o revertirlos sin tocar los del sistema.

## Excepciones y pendientes

| Control | Decisión | Motivo |
|---|---|---|
| Particiones separadas | Excepción | Obliga a reparticionar o reinstalar; se haría en la instalación |
| Contraseña de GRUB | Excepción | Riesgo de perder el acceso a la VM de laboratorio |
| `ufw` / `nftables` / `iptables` | Pendiente | Son alternativas entre sí, y la *active response* del caso 1 usa `iptables` |
| PAM (bloqueo y calidad de contraseñas) | Pendiente | Requiere probarlo con cuidado para no bloquear la cuenta |
| `auditd` y sus reglas | Pendiente | 25 controles de auditoría figuran como no aplicables sin `auditd`. Al instalarlo pasarían a evaluarse, así que hay que definir también sus reglas |
| Acceso a `crontab` (35600) | Aplicado; falso positivo | `/etc/cron.allow` tiene permisos `640 root:crontab`, que el texto del control admite, pero la regla de Wazuh solo acepta `root:root` |
| Registro de `sudo` (35664) | Aplicado; SCA no lo reconoce | `Defaults logfile` está definido en `/etc/sudoers.d/` y `/var/log/sudo.log` recibe registros. No se ha determinado por qué la regla no lo detecta |

## Cómo repetir la medición
[`scripts/medir-sca.sh`](../scripts/medir-sca.sh) consulta la API de Wazuh, guarda el resultado fuera del repositorio y lista qué controles han cambiado.

## Conclusiones
- **Un escáner también se equivoca**, y en los dos sentidos: marca fallos que no existen y oculta otros que sí.
- **Medir después de cada bloque** permite saber qué aporta cada cambio y detectar los que no se llegaron a aplicar.
- El objetivo no es el 100 %: cada excepción debe tener un motivo.
