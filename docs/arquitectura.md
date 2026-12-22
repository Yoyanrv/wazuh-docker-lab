# Arquitectura del laboratorio

El laboratorio tiene tres piezas: un Wazuh completo en contenedores, un servidor Ubuntu vigilado y una Kali que lo ataca. Las tres se comunican por una red *host-only* que no sale del portátil.

## Vista general

```mermaid
flowchart LR
  subgraph host["Portátil Windows · Docker Desktop (WSL 2)"]
    manager["wazuh.manager<br/>reglas, decoders y active response"]
    indexer["wazuh.indexer<br/>almacena y busca alertas"]
    dashboard["wazuh.dashboard<br/>interfaz web"]
  end
  subgraph lab["Red host-only 192.168.124.0/24"]
    victima["Ubuntu Server (víctima)<br/>agente Wazuh · 192.168.124.10"]
    kali["Kali Linux (atacante)<br/>192.168.124.129"]
  end
  kali -->|"SSH, fuerza bruta"| victima
  victima -->|"eventos, 1514"| manager
  manager -->|"orden de bloqueo"| victima
  manager -->|"alertas con Filebeat, 9200"| indexer
  dashboard -->|"consultas, 9200"| indexer
  dashboard -->|"API REST, 55000"| manager
```

## Componentes

| Componente | Qué hace | Puertos en el host |
|---|---|---|
| `wazuh.manager` | Recibe los eventos de los agentes, los compara con las reglas, genera alertas y ordena las respuestas | 1514, 1515, 514/udp, 55000 |
| `wazuh.indexer` | Guarda las alertas y permite buscarlas (basado en OpenSearch) | 9200 |
| `wazuh.dashboard` | Interfaz web de consulta y gestión | 443 |
| Agente Wazuh | Lee los logs de la víctima, ejecuta las auditorías SCA y aplica los bloqueos | Ninguno: es el agente quien inicia la conexión |

## Recorrido de una alerta

Ejemplo con el [caso de uso de fuerza bruta SSH](caso-uso-ssh-bruteforce.md):

1. Kali prueba contraseñas contra el SSH de la víctima.
2. El agente lee cada fallo en `journald` y lo envía al manager por el puerto 1514.
3. El manager clasifica cada fallo con la regla 5760. Al octavo desde la misma IP en 120 segundos se dispara la regla 5763.
4. El manager ordena al agente ejecutar `firewall-drop`, que añade una regla `DROP` en `iptables`.
5. Filebeat, dentro del contenedor del manager, envía las alertas al indexer y el dashboard las muestra.
6. A los 180 segundos el agente retira el bloqueo.

## Red y exposición

| Máquina | Adaptadores | Motivo |
|---|---|---|
| Víctima | NAT y host-only (IP fija) | Necesita Internet para instalar paquetes |
| Kali | Solo host-only | El ataque no puede salir del laboratorio |

El firewall de Windows solo admite los puertos 1514, 1515 y 443 desde `192.168.124.0/24`.

## Cifrado

- **Entre manager, indexer y dashboard:** TLS, con certificados generados en local mediante `generate-indexer-certs.yml`.
- **Entre agente y manager:** el protocolo propio de Wazuh, cifrado con la clave que recibe cada agente al registrarse por el puerto 1515.

## Dónde vive la configuración

Editar un fichero del repositorio no siempre cambia el sistema en marcha. Parte de la configuración se copia a un volumen en el primer arranque y desde entonces manda el volumen.

| Configuración | Dónde vive de verdad | Cómo se aplica un cambio |
|---|---|---|
| Variables de `docker-compose.yml` | Definición del contenedor | `docker compose up -d` (con `restart` no basta) |
| `wazuh_manager.conf` | Volumen `wazuh_etc` | Copiarlo dentro del contenedor y `wazuh-control restart` |
| Usuarios del indexer | Índice interno de seguridad | `securityadmin.sh` |
| Contraseñas de la API | Base de datos RBAC del manager | `PUT /security/users/{id}` |

## Decisiones

| Decisión | Motivo | Contrapartida |
|---|---|---|
| Un solo nodo | Cabe en un portátil con 8 GB asignados a WSL | Sin alta disponibilidad |
| `wazuh-docker` como submódulo fijado a `v4.14.10` | Todo el mundo despliega la misma versión | Hay que actualizar a mano |
| Agente en la misma versión que el manager, congelado con `apt-mark hold` | El agente no debe ser más nuevo que el manager | Se actualizan los dos a la vez |
| Bloqueo de 180 segundos | Limita el daño de un falso positivo | Un atacante puede volver a intentarlo |

## Límites actuales

- Un clon nuevo arranca con las credenciales por defecto y sin la *active response*. Hay que aplicarlas siguiendo el [README](../README.md#-endurecimiento-credenciales-por-defecto) y el [caso de uso 1](caso-uso-ssh-bruteforce.md#configuración).
- Solo hay un agente, en Linux.
- Las contraseñas siguen en el `docker-compose.yml` local. Pasarlas a un `.env` está en la hoja de ruta.
