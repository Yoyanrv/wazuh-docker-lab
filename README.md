# 🛡️ Mini SOC con Wazuh: SIEM/XDR en Docker

**Mini SOC** de laboratorio construido sobre **Wazuh 4.14.10** (SIEM/XDR open source) en modo **single-node** con **Docker Compose**: endurecido desde el primer arranque, conectado a máquinas virtuales de prueba y capaz de **detectar, correlacionar y responder automáticamente** a ataques lanzados en el laboratorio.

| Resultado demostrado | Dato | Evidencia |
|---|---|---|
| Bloqueo automático de fuerza bruta SSH | Unos 4 segundos desde el primer intento fallido | [Caso de uso 1](docs/caso-uso-ssh-bruteforce.md) |
| Bastionado CIS de Ubuntu 24.04 | Del 50 % al 64 %, con 33 controles corregidos | [Caso de uso 2](docs/caso-uso-cis-sca.md) |
| Validación del escáner | 18 falsos positivos y 1 fallo real oculto detectados | [Validar antes de corregir](docs/caso-uso-cis-sca.md#validar-antes-de-corregir) |

📓 **Bitácora semanal del proyecto:** [`progreso/`](progreso/README.md)

> Proyecto personal de aprendizaje y portfolio. Todas las pruebas de ataque se realizan **exclusivamente contra máquinas propias** dentro de una red aislada.

![Estado](https://img.shields.io/badge/estado-en%20progreso-yellow)
![Wazuh](https://img.shields.io/badge/Wazuh-4.14.10-blue)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)

---

## 📌 Índice
1. [Objetivos](#-objetivos)
2. [Arquitectura](#%EF%B8%8F-arquitectura)
3. [Requisitos](#-requisitos)
4. [Instalación rápida](#-instalación-rápida)
5. [Endurecimiento: credenciales por defecto](#-endurecimiento-credenciales-por-defecto)
6. [Casos de uso](#-casos-de-uso)
7. [Problemas encontrados y cómo los resolví](#-problemas-encontrados-y-cómo-los-resolví)
8. [Aprendizajes](#-aprendizajes)
9. [Hoja de ruta](#%EF%B8%8F-hoja-de-ruta)
10. [Bitácora semanal](progreso/README.md)

---

## 🎯 Objetivos
- Desplegar un SIEM completo (manager, indexer y dashboard) de forma **reproducible** con Docker Compose.
- Aplicar **buenas prácticas de seguridad** desde el inicio: certificados TLS propios, cambio de todas las credenciales por defecto y ningún secreto en el repositorio.
- Conectar agentes en VMs y **demostrar detección y respuesta** ante ataques de laboratorio (fuerza bruta SSH con *active response*).
- Documentar el proceso, los errores y las soluciones como lo haría en un entorno profesional.

## 🏗️ Arquitectura

```
                 Portátil Windows (host)
   ┌──────────────────────────────────────────────┐
   │  Docker Desktop (WSL 2, Ubuntu 24.04)         │
   │  ┌────────────┐ ┌────────────┐ ┌───────────┐  │
   │  │ wazuh.     │ │ wazuh.     │ │ wazuh.    │  │
   │  │ manager    │→│ indexer    │←│ dashboard │  │
   │  │ 1514/1515  │ │ 9200       │ │ 443       │  │
   │  │ 55000 API  │ │            │ │           │  │
   │  └────────────┘ └────────────┘ └───────────┘  │
   │                                               │
   │  VMnet1 (host-only) ── 192.168.124.1          │
   └──────────────────┬────────────────────────────┘
                      │ red aislada 192.168.124.0/24
          ┌───────────┴───────────┐
   ┌──────┴───────┐        ┌──────┴───────┐
   │ Ubuntu       │        │ Kali Linux   │
   │ VÍCTIMA      │◄───────│ ATACANTE     │
   │ agente Wazuh │  SSH   │ hydra        │
   └──────────────┘ brute  └──────────────┘
```

| Componente | Función | Puertos |
|---|---|---|
| **wazuh.manager** | Recibe eventos de los agentes, aplica reglas y decoders, genera alertas y ejecuta *active response*. Filebeat envía las alertas al indexer. | 1514 (eventos), 1515 (registro de agentes), 514/udp (syslog), 55000 (API REST) |
| **wazuh.indexer** | Almacena e indexa alertas y eventos (basado en OpenSearch). | 9200 |
| **wazuh.dashboard** | Interfaz web para visualizar, buscar y gestionar. | 443 |

Toda la comunicación entre componentes va cifrada con **TLS** usando certificados generados localmente. El firewall de Windows solo abre los puertos de agentes y dashboard a la red del laboratorio (`-RemoteAddress 192.168.124.0/24`), aplicando el principio de **mínimo privilegio** a nivel de red.

Más detalle en [`docs/arquitectura.md`](docs/arquitectura.md).

## ✅ Requisitos
| Requisito | Valor | Motivo |
|---|---|---|
| RAM | 8 GB asignados a Docker/WSL | El indexer (OpenSearch) es el componente más exigente |
| `vm.max_map_count` | `262144` o más | Requisito de OpenSearch para mapear memoria |
| Puertos libres | 443, 1514, 1515, 514/udp, 55000, 9200 | Servicios del stack |
| Software | Docker Engine + plugin `docker compose`, Git | |

## 🚀 Instalación rápida

```bash
# 1. Clonar el proyecto con el submódulo oficial (fijado a v4.14.10)
git clone --recurse-submodules https://github.com/Yoyanrv/wazuh-docker-lab.git
cd wazuh-docker-lab/wazuh-docker/single-node

# 2. Comprobar el requisito de OpenSearch (debe ser 262144 o más)
sysctl vm.max_map_count
# Si es menor: sudo sysctl -w vm.max_map_count=262144

# 3. Generar los certificados TLS de los componentes
docker compose -f generate-indexer-certs.yml run --rm generator

# 4. Levantar el stack
docker compose up -d

# 5. Acceder a https://localhost (tras 1-2 minutos)
```

> ⚠️ **Cambia las credenciales por defecto antes de exponer nada.** Ver la sección siguiente.

*(Próximamente: `scripts/setup.sh` automatizará todo el proceso de forma idempotente y `scripts/teardown.sh` lo parará y limpiará.)*

## 🔐 Endurecimiento: credenciales por defecto
El despliegue oficial arranca con credenciales públicas. Las cuatro se cambiaron y se verificó con peticiones `curl` que las antiguas devuelven `401`:

| Usuario | Componente | Uso | Cómo se cambió |
|---|---|---|---|
| `admin` | Indexer | Acceso al dashboard y al indexer | Hash nuevo en `internal_users.yml` + `securityadmin.sh` |
| `kibanaserver` | Indexer | Conexión dashboard → indexer | Hash nuevo + `securityadmin.sh` + `DASHBOARD_PASSWORD` |
| `wazuh-wui` | API del manager | Conexión dashboard → API | `PUT /security/users/{id}` de la API + `wazuh.yml` |
| `wazuh` | API del manager | Administración de la API | `PUT /security/users/{id}` de la API |

Ningún certificado, contraseña ni fichero `.env` se sube al repositorio (ver [`.gitignore`](.gitignore) y [`.env.example`](.env.example)).

## 🧪 Casos de uso
### 1. Detección y bloqueo de fuerza bruta SSH ✅
Kali (atacante) lanza un ataque de diccionario con `hydra` contra el SSH de una Ubuntu con agente Wazuh. Wazuh correlaciona los fallos (regla **5760** ×8 → regla **5763**, nivel 10, **MITRE T1110**) y la *active response* `firewall-drop` bloquea la IP atacante en `iptables` durante 3 minutos.

**Del primer intento fallido al bloqueo: ~4 segundos, sin intervención humana.** El desbloqueo automático también queda registrado (regla 652).

![Línea temporal del ataque en el dashboard](docs/screenshots/01-ssh-bruteforce-timeline.png)

| Fase | Regla | Evento |
|---|---|---|
| Ataque | 5760 | `sshd: authentication failed` |
| Detección | 5763 | `sshd: brute force trying to get access to the system` (nivel 10, T1110) |
| Respuesta | 651 | `Host Blocked by firewall-drop Active Response` |
| Recuperación | 652 | `Host Unblocked by firewall-drop Active Response` (+180 s) |

> La víctima tenía SSH **solo con clave** y el ataque fallaba antes de empezar: es la primera línea de defensa. Para la demostración se habilitaron las contraseñas temporalmente. Wazuh es la segunda capa (**defensa en profundidad**).

📄 Documentación completa: [`docs/caso-uso-ssh-bruteforce.md`](docs/caso-uso-ssh-bruteforce.md)

### 2. Auditoría y bastionado CIS con SCA ✅
Wazuh auditó la víctima con el benchmark **CIS Ubuntu 24.04**. Al validar los hallazgos aparecieron **18 falsos positivos y 1 fallo real oculto**, causados por cómo medía el escáner. Con la medición corregida, el servidor pasó del **50 % al 64 %** con **33 controles corregidos** (SSH, cron, red, kernel y paquetes).

![Resultado de SCA tras el bastionado](docs/screenshots/02-cis-sca-despues.png)

📄 Documentación completa: [`docs/caso-uso-cis-sca.md`](docs/caso-uso-cis-sca.md)

### 3. Malware en una carpeta web: FIM + VirusTotal ✅
Un fichero malicioso aparece en la carpeta web de la víctima. **FIM** lo detecta en tiempo real, el manager consulta su hash en **VirusTotal** y una *active response* propia lo borra. Con el fichero de prueba EICAR: **66 motores lo detectaron y se borró en 1,97 segundos**.

![Alertas de VirusTotal y del borrado](docs/screenshots/03-fim-virustotal-eicar.png)

El script de borrado solo actúa dentro de la carpeta web y si el fichero no ha cambiado desde el análisis.

📄 Documentación completa: [`docs/caso-uso-fim-virustotal.md`](docs/caso-uso-fim-virustotal.md)

## 🐛 Problemas encontrados y cómo los resolví
1. **`internal_users.yml` corrupto tras editarlo.** Al editar con `nano` se perdió un guion del `---` inicial y `securityadmin.sh` falló con `not in OpenSearch Security 7 format`. Lo diagnostiqué con `git diff` dentro del submódulo y lo corregí con `sed -i '1s/^--$/---/'`.
2. **Editar `internal_users.yml` no aplica los cambios.** La configuración de seguridad de OpenSearch vive en un índice interno; hay que cargarla con `securityadmin.sh` autenticándose con el certificado `admin.pem`.
3. **Cambiar `API_PASSWORD` en el compose no cambia la contraseña de la API.** Solo se usa al crear el volumen por primera vez; después la contraseña vive en la base de datos RBAC del manager. Se cambió mediante la propia API (`PUT /security/users/{id}`). Muchos despliegues quedan con credenciales de API por defecto justamente por esto.
4. **`docker compose restart` no relee el `docker-compose.yml`.** El dashboard seguía usando la contraseña antigua y mostraba *"Wazuh dashboard server is not ready yet"*. La solución fue `docker compose up -d`, que recrea los contenedores cuya definición cambió.
5. **Los cambios en `wazuh_manager.conf` no llegaban al manager.** El fichero montado solo se copia a `/var/ossec/etc/ossec.conf` al inicializar el volumen. Lo apliqué copiándolo dentro del contenedor y reiniciando con `wazuh-control restart`. Es el mismo patrón que el punto 3: configuración declarativa frente a estado persistente.
6. **`Invalid command 'firewall-drop'` al activar la active response.** Wazuh lee `ossec.conf` de arriba abajo, y el bloque `<active-response>` estaba antes de la definición del `<command>`. `wazuh-analysisd` no arrancaba hasta moverlo debajo.

## 📚 Aprendizajes
- Arquitectura de un SIEM moderno: agentes → manager (reglas/decoders) → indexer → dashboard.
- Gestión de PKI interna y TLS entre servicios.
- Diferencia entre configuración declarativa (compose) y estado persistente (volúmenes, índices de seguridad, BD RBAC).
- Diagnóstico a partir de `docker compose ps`, `docker compose logs` y pruebas con `curl`.
- Segmentación de red y reglas de firewall por origen.
- Reglas de correlación por frecuencia, mapeo a MITRE ATT&CK y respuesta automática con *timeout* para limitar falsos positivos.
- Validación de hallazgos: distinguir fallos reales de falsos positivos antes de corregir.
- Defensa en profundidad: bastionado del servicio (SSH solo con clave) + detección y respuesta.

## 🗺️ Hoja de ruta
**Hecho**
- [x] Stack single-node desplegado con certificados propios
- [x] Credenciales por defecto cambiadas y verificadas
- [x] Red host-only y reglas de firewall restringidas
- [x] Agente en Ubuntu y caso de uso de fuerza bruta SSH con *active response*
- [x] Auditoría y bastionado CIS con SCA: del 50 % al 64 %

**Detección y bastionado**
- [ ] Completar CIS: `auditd` con reglas, PAM y cortafuegos
- [x] File Integrity Monitoring (FIM) en tiempo real sobre `/etc` y una carpeta web
- [ ] Detección de vulnerabilidades (CVE) del agente, priorización y parcheo

**Integraciones**
- [x] VirusTotal + FIM + active response: detección y borrado automático del fichero de prueba EICAR
- [ ] Alertas de nivel alto a Telegram
- [ ] Agente Windows con Sysmon: detección de PowerShell sospechoso (MITRE T1059)

**Ingeniería y madurez**
- [ ] Reglas y decoders personalizados
- [ ] `scripts/setup.sh` idempotente y `scripts/teardown.sh`
- [ ] Sacar las contraseñas del `docker-compose.yml` a un `.env` excluido de Git o a *Docker secrets*
- [ ] GitHub Actions que valide el compose con `docker compose config` y los scripts con `shellcheck`
- [ ] Emulación de adversario con Atomic Red Team y análisis de cobertura MITRE
- [ ] Actualizar el stack a la última versión (4.14.12 o la rama 5.x) con un plan de actualización documentado

---

**Autor:** Johan · [GitHub](https://github.com/Yoyanrv)
