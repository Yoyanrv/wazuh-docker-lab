# Caso de uso 3: malware en una carpeta web, detectado y borrado (FIM + VirusTotal)

> Prueba realizada el 27/12/2026 en una red de laboratorio, contra una máquina virtual propia.

## Resumen
Un fichero malicioso aparece en la carpeta web de un servidor Ubuntu. El módulo **FIM** (*File Integrity Monitoring*) de Wazuh lo detecta en tiempo real, el manager consulta su hash en **VirusTotal** y, si algún motor lo reconoce, una **active response** propia lo borra.

La prueba usa **EICAR**, un fichero inofensivo que los antivirus detectan a propósito para poder hacer pruebas.

**Resultado:** el fichero se borró en **1,97 segundos**, sin intervención humana. **66 motores** de VirusTotal lo detectaron.

## Flujo

```
 ubuntu-victima                         wazuh.manager                    VirusTotal
 /var/www/html/eicar.com
   │ FIM en tiempo real (inotify)
   ├──────────────────────────────────► regla 100201 (fichero nuevo)
   │                                      │ integratord ── hash MD5 ──► ¿conocido?
   │                                    regla 87105 (nivel 12) ◄────── n motores
   │ ◄── active response remove-threat ───┘
   │ comprueba ruta, tipo y SHA-1, y borra
   └──────────────────────────────────► reglas 553 (borrado) y 100092 (amenaza eliminada)
```

A VirusTotal solo se envía el **hash**, nunca el contenido del fichero.

## Configuración

| Fichero | Dónde se aplica | Qué hace |
|---|---|---|
| [`fim_virustotal_rules.xml`](../config/fim-virustotal/fim_virustotal_rules.xml) | Manager | Reglas propias de FIM y del resultado del borrado |
| [`manager-virustotal.xml`](../config/fim-virustotal/manager-virustotal.xml) | Manager | Integración, `command` y `active-response` (plantilla sin clave) |
| [`remove-threat.sh`](../config/fim-virustotal/remove-threat.sh) | Agente | Borra el fichero tras comprobarlo |
| [`activar-virustotal.sh`](../scripts/activar-virustotal.sh) | Host | Aplica la parte del manager y pide la clave sin mostrarla |

## Paso a paso

### 1. Manager
Desde la raíz del repositorio, en el host:

```bash
./scripts/activar-virustotal.sh
```

El script pide la API key sin mostrarla, comprueba que funciona, instala las reglas y la integración, valida la configuración y reinicia el manager.

### 2. Agente
Se copia `remove-threat.sh` a la víctima y se instala con los mismos permisos que las demás active responses. Solo `root` puede modificarlo:

```bash
sudo apt install -y jq
sudo mkdir -p /var/www/html
sudo install -o root -g wazuh -m 750 /tmp/remove-threat.sh /var/ossec/active-response/bin/remove-threat.sh
```

En `/var/ossec/etc/ossec.conf`, dentro de `<syscheck>`, `/etc` pasa a vigilarse en tiempo real y se añade la carpeta web:

```xml
<directories realtime="yes">/etc</directories>
<directories realtime="yes" report_changes="yes">/var/www/html</directories>
<directories>/usr/bin,/usr/sbin</directories>
```

![Carpetas vigiladas en el agente](screenshots/03a-fim-config-agente.png)

Después se reinicia el agente y se comprueba que ha recibido del manager la nueva respuesta:

```bash
sudo systemctl restart wazuh-agent
sudo grep remove-threat /var/ossec/etc/shared/ar.conf
```

### 3. Prueba de FIM
Se crea y modifica un fichero en la carpeta web, y se crea y borra un usuario:

```bash
echo 'hola' | sudo tee /var/www/html/index.html
echo 'cambio' | sudo tee -a /var/www/html/index.html
sudo useradd -M -s /usr/sbin/nologin prueba-fim
sudo userdel prueba-fim
```

![Eventos de FIM en el dashboard](screenshots/03b-fim-eventos.png)

| Regla | Nivel | Alertas | Qué detectó |
|---|---|---|---|
| 100201 | 7 | 1 | `index.html` creado |
| 100200 | 7 | 1 | `index.html` modificado |
| 100202 | 10 | 6 | `passwd`, `shadow` y `group`: tres cambios al crear el usuario y tres al borrarlo |
| 87103 | 3 | 1 | VirusTotal no tiene registros del fichero consultado, así que no se borra nada |

### 4. Prueba con EICAR
Se descarga fuera de la carpeta vigilada, se comprueba su hash y se copia a la carpeta web:

```bash
curl -fsSLo /tmp/eicar.com https://secure.eicar.org/eicar.com
sha256sum /tmp/eicar.com
sudo cp /tmp/eicar.com /var/www/html/eicar.com
```

Un bucle comprueba cada 0,1 segundos si el fichero sigue ahí:

![EICAR borrado en 1965 ms](screenshots/03c-eicar-borrado.png)

Al terminar solo queda `index.html`: la respuesta borró la amenaza y no tocó el fichero legítimo.

## Detección y respuesta

![Alertas de VirusTotal y del borrado](screenshots/03-fim-virustotal-eicar.png)

| Hora | Regla | Nivel | Evento |
|---|---|---|---|
| 15:14:19.926 | 100201 | 7 | FIM: fichero nuevo, `/var/www/html/eicar.com` |
| 15:14:21.614 | **87105** | **12** | VirusTotal: 66 motores detectan el fichero (MITRE ATT&CK T1203) |
| 15:14:21.951 | 553 | 7 | FIM: fichero borrado |
| 15:14:23.218 | **100092** | **12** | Amenaza eliminada: `/var/www/html/eicar.com` |

Las horas son las de las alertas. Entre la detección (100201) y el borrado (553) pasan unos 2 segundos, lo mismo que se midió en la víctima. La mayor parte, 1,7 segundos, transcurre hasta recibir la respuesta de VirusTotal. La 100092 llega después porque el agente la lee del log de active response.

Las demás alertas 553 de la captura coinciden en hora con la creación y el borrado del usuario de prueba. Lo más probable es que sean ficheros temporales de `/etc` que usan `useradd` y `userdel`.

Consulta usada en **Threat Hunting → Events**:
```
rule.id:(100201 or 87105 or 553 or 100092)
```

## Decisiones

| Decisión | Motivo |
|---|---|
| Solo la carpeta web consulta VirusTotal | La API gratuita admite 4 consultas por minuto y 500 al día. Una actualización del sistema toca muchos ficheros de `/etc` y agotaría la cuota |
| `report_changes` solo en la carpeta web | Guarda el texto que cambia dentro de la alerta. En `/etc` podría copiar datos sensibles al SIEM |
| Regla 100202 de nivel 10 | Un cambio en `passwd`, `shadow`, `sudoers` o la configuración de SSH importa más que uno cualquiera en `/etc` |
| La clave no está en el repositorio | El repositorio solo contiene una plantilla con `TU_API_KEY` |

## Un script de borrado más prudente
El script se basa en el ejemplo oficial de Wazuh, que borra la ruta recibida sin más comprobaciones. Como la active response se ejecuta como `root`, se añadieron tres:

1. **Ruta permitida:** solo borra dentro de `/var/www/html`, también si la ruta lleva `..` o carpetas enlazadas.
2. **Tipo de fichero:** no actúa sobre enlaces ni directorios.
3. **Mismo contenido:** compara el SHA-1 con el del fichero que se analizó. Si ha cambiado entretanto, no lo borra.

Cuando no borra, genera la alerta **100094** para que lo revise una persona.

## Problemas encontrados
**`scp` fallaba con `Permission denied (publickey)`.** La víctima solo admite claves SSH (ver el [caso 1](caso-uso-ssh-bruteforce.md)), y el terminal usado no presentaba una clave autorizada. Hay que copiar el fichero desde un terminal que sí la tenga; no hace falta volver a activar las contraseñas.

## Limitaciones
- VirusTotal solo reconoce ficheros **ya conocidos**. Uno nuevo o modificado da «sin registros» (regla 87103) y no se borra.
- Basta con **un motor** para borrar. En producción convendría exigir más o mover el fichero a cuarentena, por los falsos positivos.
- Entre la detección y el borrado pasan unos segundos en los que el fichero podría ejecutarse.
- FIM en tiempo real dice **qué** cambió, pero no **quién**. Para eso está el modo `whodata`.
