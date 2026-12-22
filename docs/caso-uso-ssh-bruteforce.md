# Caso de uso 1: detección y bloqueo de fuerza bruta SSH

> Prueba realizada el 18/12/2026 en una red de laboratorio aislada, contra una máquina virtual propia.

## Resumen
Un atacante lanza un ataque de diccionario contra el SSH de un servidor Ubuntu monitorizado por Wazuh. Wazuh correlaciona los intentos fallidos, genera una alerta de nivel 10 mapeada a **MITRE ATT&CK T1110 (Brute Force)** y ejecuta automáticamente una **active response** que bloquea la IP atacante en el firewall del servidor durante 3 minutos.

**Resultado:** del primer intento fallido (17:52:04) al bloqueo (17:52:08), unos **4 segundos** según los logs de la víctima, sin intervención humana.

## Escenario

| Rol | Máquina | IP | Red |
|---|---|---|---|
| SIEM | Wazuh 4.14.10 en Docker (manager, indexer, dashboard) | 192.168.124.1 | Host-only VMnet1 |
| Víctima | Ubuntu Server 24.04.4 + agente Wazuh 4.14.10 (`ubuntu-victima`) | 192.168.124.10 | NAT + host-only |
| Atacante | Kali Linux + Hydra 9.7 | 192.168.124.129 | Solo host-only |

La Kali está **solo** en la red host-only: el ataque no puede salir del laboratorio aunque se cometa un error de IP.

## Configuración

### Active response en el manager
Añadido en `ossec.conf` del manager, **después** de la definición del `<command>` `firewall-drop`:

```xml
<active-response>
  <command>firewall-drop</command>
  <location>local</location>
  <rules_id>5763</rules_id>
  <timeout>180</timeout>
</active-response>
```

| Opción | Valor | Motivo |
|---|---|---|
| `command` | `firewall-drop` | Script incluido en el agente que añade una regla `DROP` en `iptables` |
| `location` | `local` | Se ejecuta en el agente que generó la alerta (la víctima) |
| `rules_id` | `5763` | Solo ante fuerza bruta, no ante un fallo aislado de contraseña |
| `timeout` | `180` | Desbloqueo automático: limita el impacto de un falso positivo |

### Víctima
- La instalación de Ubuntu Server dejó `PasswordAuthentication no` en `/etc/ssh/sshd_config.d/50-cloud-init.conf`. **Con autenticación solo por clave el ataque falla antes de empezar** (`hydra: does not support password authentication`).
- Para demostrar la detección se habilitó temporalmente `PasswordAuthentication yes`. Al terminar se comprobó con `sshd -T` que volvía a estar en `no`.

## Ejecución del ataque

```bash
# Kali: diccionario de 15 contraseñas comunes (sin la contraseña real)
hydra -l johan -P ~/lista.txt -t 4 -V ssh://192.168.124.10
```

## Detección y respuesta

![Línea temporal en el dashboard](screenshots/01-ssh-bruteforce-timeline.png)

Consulta usada en **Threat Hunting → Events**:
```
rule.id:(5760 or 5763 or 651 or 652)
```

| Hora (dashboard) | Regla | Nivel | Evento |
|---|---|---|---|
| 17:52:08 – 17:52:10 | 5760 | 5 | `sshd: authentication failed` (×7) |
| 17:52:10 | **5763** | **10** | `sshd: brute force trying to get access to the system` (la dispara el 8.º fallo) |
| 17:52:12 | **651** | 3 | `Host Blocked by firewall-drop Active Response` |
| 17:52:12 | 5760 | 5 | 4 intentos más que ya estaban en curso en los hilos de Hydra |
| 17:55:11 | **652** | 3 | `Host Unblocked by firewall-drop Active Response` (180 s después) |

Las horas del dashboard van unos 4 segundos por detrás de los logs de la víctima. El intervalo entre el primer fallo y el bloqueo es el mismo en ambos.

### Cómo funciona la correlación
La regla **5763** es una regla de **frecuencia**: se dispara cuando la regla 5760 se cumple **8 veces desde la misma IP en 120 segundos**. El campo `previous_output` de la alerta contiene los eventos correlacionados.

### Contexto que añade Wazuh a la alerta
- **MITRE ATT&CK:** T1110 *Brute Force*, táctica *Credential Access*.
- **Cumplimiento:** PCI DSS 10.2.4, 10.2.5 y 11.4; NIST 800-53 SI.4, AU.14 y AC.7; GDPR IV_35.7.d e IV_32.2; HIPAA 164.312.b.
- **Datos extraídos por el decoder:** `srcip`, `srcport` y `dstuser`.

### Evidencia en la víctima
```text
$ sudo iptables -L INPUT -n --line-numbers
Chain INPUT (policy ACCEPT)
num  target  prot opt source            destination
1    DROP    0    --  192.168.124.129   0.0.0.0/0
```
`/var/ossec/logs/active-responses.log` registra la ejecución de `firewall-drop` con la alerta completa que la provocó.

## Problemas encontrados
1. **Los cambios en `wazuh_manager.conf` no llegaban al manager.** El fichero se monta en `/wazuh-config-mount/etc/ossec.conf`, pero solo se copia a `/var/ossec/etc/ossec.conf` al inicializar el volumen. Se aplicó copiándolo dentro del contenedor y reiniciando con `wazuh-control restart`.
2. **`Invalid command 'firewall-drop' in the active response`.** Wazuh lee `ossec.conf` de arriba abajo, y el bloque `<active-response>` estaba antes de la definición del `<command>`. Al moverlo debajo, `wazuh-analysisd` arrancó correctamente.
3. **Hydra no podía atacar** porque el SSH solo admitía claves. Es la configuración segura, y se documenta como primera línea de defensa.

## Conclusiones
- **Defensa en profundidad:** la autenticación por clave impide el ataque; Wazuh detecta y responde si esa capa falla o está mal configurada.
- El **timeout** del bloqueo equilibra protección y disponibilidad: un bloqueo permanente ante un falso positivo podría dejar a un administrador sin acceso.
- **Mejoras posibles:** bloquear también con la regla 5712 (fuerza bruta contra usuarios inexistentes), usar `<repeated_offenders>` para aumentar el tiempo de bloqueo a reincidentes, y notificar la alerta por Telegram.
