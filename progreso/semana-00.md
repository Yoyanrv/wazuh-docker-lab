# Semana 0 · noviembre 2026 – 20 dic 2026

Etapa de arranque: del portátil vacío a un SIEM desplegado, endurecido, conectado a una víctima y respondiendo a un ataque real.

## 🎯 Objetivos
- [x] Preparar el host (WSL 2 + Docker Desktop) con los requisitos de Wazuh
- [x] Desplegar Wazuh 4.14.10 single-node con certificados propios
- [x] Cambiar todas las credenciales por defecto
- [x] Publicar el proyecto en GitHub sin secretos
- [x] Montar la red de laboratorio (víctima + atacante) y conectar el primer agente
- [x] Demostrar detección y bloqueo automático de fuerza bruta SSH

## 🛠️ Qué hice

### Host y despliegue
- Portátil Windows con **Docker Desktop sobre WSL 2** (Ubuntu 24.04). El repo vive en el disco de Linux (`~/wazuh-docker-lab`), no en `/mnt/c`, por rendimiento.
- `.wslconfig` con **8 GB de RAM** para WSL y `vm.max_map_count=262144`, requisito de OpenSearch.
- Repositorio oficial `wazuh/wazuh-docker` como **submódulo fijado al tag v4.14.10**.
- Certificados TLS generados con `generate-indexer-certs.yml` y stack levantado con `docker compose up -d`.

### Endurecimiento
- Cambiadas las 4 credenciales por defecto: `admin` y `kibanaserver` (indexer), `wazuh-wui` y `wazuh` (API). Verificado con `curl`: las antiguas devuelven `401`.
- Contraseñas guardadas en un gestor de contraseñas (KeePass), nunca en el repo.

### Publicación en GitHub
- Revisión de secretos antes del primer push (`git ls-files`, estado del submódulo).
- Commits firmados con el **email noreply** de GitHub para no exponer el correo personal.
- Repo creado privado con `gh repo create --source=. --push` y publicado tras revisarlo.

### Laboratorio
- Red **host-only** de VMware (`192.168.124.0/24`) y reglas del firewall de Windows **limitadas a esa red** (puertos 1514, 1515 y 443).
- **Víctima:** Ubuntu Server 24.04.4 con dos adaptadores (NAT para Internet y host-only con IP fija `192.168.124.10` vía netplan).
- **Atacante:** Kali Linux **solo en host-only**, para que el ataque no pueda salir del laboratorio.
- Agente **4.14.10** instalado desde el repositorio oficial (clave GPG), con la versión congelada (`apt-mark hold`) para que nunca sea más nuevo que el manager.

### Caso de uso 1: fuerza bruta SSH
- Active response `firewall-drop` asociada a la regla **5763** con `timeout` de 180 s.
- Ataque con Hydra (15 contraseñas). **Bloqueo ~4 segundos después del primer intento fallido**; desbloqueo automático a los 3 minutos.
- Documentado en [`docs/caso-uso-ssh-bruteforce.md`](../docs/caso-uso-ssh-bruteforce.md).

## 🐛 Problemas y soluciones

| Problema | Causa | Solución |
|---|---|---|
| `securityadmin.sh` fallaba con `not in OpenSearch Security 7 format` | Al editar con nano se perdió un guion del `---` inicial de `internal_users.yml` | Diagnóstico con `git diff` en el submódulo y `sed -i '1s/^--$/---/'` |
| Editar `internal_users.yml` no cambiaba nada | La seguridad de OpenSearch vive en un índice interno | Aplicar con `securityadmin.sh` usando el certificado `admin.pem` |
| La API seguía aceptando la contraseña por defecto | `API_PASSWORD` solo se usa al crear el volumen; luego vive en la BD RBAC | `PUT /security/users/{id}` de la propia API |
| *"Wazuh dashboard server is not ready yet"* | `docker compose restart` no relee el compose | `docker compose up -d` recrea los contenedores modificados |
| La Kali no llegaba a la víctima | La víctima solo tenía el adaptador NAT | Segundo adaptador host-only + IP fija con netplan |
| El bloque de active response no llegaba al manager | `wazuh_manager.conf` solo se copia al inicializar el volumen | Copiarlo dentro del contenedor y `wazuh-control restart` |
| `Invalid command 'firewall-drop'` y `analysisd` caído | `<active-response>` estaba antes de la definición del `<command>` | Mover el bloque debajo del `<command>` |
| Hydra: `does not support password authentication` | La víctima solo aceptaba claves SSH (bien configurada) | Habilitar contraseñas temporalmente para la demo y revertirlo después |

## 📸 Evidencias
![Línea temporal del ataque SSH](../docs/screenshots/01-ssh-bruteforce-timeline.png)

## 📚 Qué aprendí
- Arquitectura de un SIEM: agentes → manager (decoders y reglas) → indexer → dashboard.
- **Configuración declarativa frente a estado persistente:** varios problemas venían de lo mismo (volúmenes que conservan lo antiguo).
- Reglas de correlación por frecuencia, mapeo a MITRE ATT&CK (T1110) y respuesta automática con *timeout*.
- Segmentación de red y contención del atacante en el laboratorio.
- **Defensa en profundidad:** SSH solo con clave como primera capa y Wazuh como segunda.

## ⏭️ Siguiente semana
- Auditoría de bastionado con **SCA** (CIS Ubuntu 24.04): punto de partida **46 %**. Corregir controles y documentar el antes y el después.

## 🔐 Antes del push
- [x] `git status` y `git diff --cached` revisados
- [x] Sin `.pem`, `.key`, `.env`, contraseñas ni logs reales
