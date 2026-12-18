# 🛡️ Wazuh Docker Lab: SIEM/XDR en contenedores

Laboratorio de ciberseguridad que despliega **Wazuh 4.14.10** (SIEM/XDR open source) en modo **single-node** con **Docker Compose**, endurecido desde el primer arranque y conectado a máquinas virtuales de prueba para simular ataques reales y su detección.

> Proyecto personal de aprendizaje y portfolio. Todas las pruebas de ataque se realizan **exclusivamente contra máquinas propias** dentro de una red aislada.

![Estado](https://img.shields.io/badge/estado-en%20progreso-yellow)
![Wazuh](https://img.shields.io/badge/Wazuh-4.14.10-blue)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)

---

## 📌 Índice
1. [Objetivos](#-objetivos)
2. [Arquitectura](#-arquitectura)
3. [Requisitos](#-requisitos)
4. [Instalación rápida](#-instalación-rápida)
5. [Endurecimiento: credenciales por defecto](#-endurecimiento-credenciales-por-defecto)
6. [Casos de uso](#-casos-de-uso)
7. [Problemas encontrados y cómo los resolví](#-problemas-encontrados-y-cómo-los-resolví)
8. [Aprendizajes](#-aprendizajes)
9. [Hoja de ruta](#-hoja-de-ruta)

---

## 🎯 Objetivos
- Desplegar un SIEM completo (manager, indexer y dashboard) de forma **reproducible** con Docker Compose.
- Aplicar **buenas prácticas de seguridad** desde el inicio: certificados TLS propios, cambio de todas las credenciales por defecto y ningún secreto en el repositorio.
- Conectar agentes en VMs y **demostrar detección y respuesta** ante ataques reales (fuerza bruta SSH con *active response*).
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

# 2. Generar los certificados TLS de los componentes
docker compose -f generate-indexer-certs.yml run --rm generator

# 3. Levantar el stack
docker compose up -d

# 4. Acceder a https://localhost (tras 1-2 minutos)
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
### 1. Detección y bloqueo de fuerza bruta SSH *(en progreso)*
- **Escenario:** Kali (atacante) lanza un ataque de diccionario con `hydra` contra el SSH de una Ubuntu con agente Wazuh.
- **Detección:** reglas de autenticación fallida de sshd y regla de correlación de múltiples fallos.
- **Respuesta:** *active response* `firewall-drop` bloquea la IP atacante durante un tiempo definido.
- **Evidencias:** capturas en [`docs/screenshots/`](docs/screenshots/).

## 🐛 Problemas encontrados y cómo los resolví
1. **`internal_users.yml` corrupto tras editarlo.** Al editar con `nano` se perdió un guion del `---` inicial y `securityadmin.sh` falló con `not in OpenSearch Security 7 format`. Lo diagnostiqué con `git diff` dentro del submódulo y lo corregí con `sed -i '1s/^--$/---/'`.
2. **Editar `internal_users.yml` no aplica los cambios.** La configuración de seguridad de OpenSearch vive en un índice interno; hay que cargarla con `securityadmin.sh` autenticándose con el certificado `admin.pem`.
3. **Cambiar `API_PASSWORD` en el compose no cambia la contraseña de la API.** Solo se usa al crear el volumen por primera vez; después la contraseña vive en la base de datos RBAC del manager. Se cambió mediante la propia API (`PUT /security/users/{id}`). Muchos despliegues quedan con credenciales de API por defecto justamente por esto.
4. **`docker compose restart` no relee el `docker-compose.yml`.** El dashboard seguía usando la contraseña antigua y mostraba *"Wazuh dashboard server is not ready yet"*. La solución fue `docker compose up -d`, que recrea los contenedores cuya definición cambió.

## 📚 Aprendizajes
- Arquitectura de un SIEM moderno: agentes → manager (reglas/decoders) → indexer → dashboard.
- Gestión de PKI interna y TLS entre servicios.
- Diferencia entre configuración declarativa (compose) y estado persistente (volúmenes, índices de seguridad, BD RBAC).
- Diagnóstico a partir de `docker compose ps`, `docker compose logs` y pruebas con `curl`.
- Segmentación de red y reglas de firewall por origen.

## 🗺️ Hoja de ruta
- [x] Stack single-node desplegado con certificados propios
- [x] Credenciales por defecto cambiadas y verificadas
- [ ] Red host-only y reglas de firewall restringidas
- [ ] Agente en Ubuntu y caso de uso de fuerza bruta SSH con *active response*
- [ ] `scripts/setup.sh` idempotente y `scripts/teardown.sh`
- [ ] Reglas y decoders personalizados
- [ ] Integración con VirusTotal o alertas a Telegram
- [ ] GitHub Actions que valide el compose con `docker compose config`

---

**Autor:** Johan · [GitHub](https://github.com/Yoyanrv)
