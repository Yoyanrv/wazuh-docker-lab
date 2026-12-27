# 📓 Bitácora del Mini SOC

Registro semanal de la construcción de un **Mini SOC** (Security Operations Center) de laboratorio con Wazuh: qué se hizo cada semana, qué problemas aparecieron, cómo se resolvieron y qué viene después.

**Objetivo de esta etapa:** llegar al **12 de enero de 2027** con un SOC funcional que detecte, responda y audite, documentado y listo para presentarlo.

## Semanas

| Semana | Fechas | Objetivo principal | Estado |
|---|---|---|---|
| [Semana 0](semana-00.md) | nov 2026 – 20 dic 2026 | Despliegue, endurecimiento y primer caso de uso (fuerza bruta SSH) | ✅ Hecha |
| [Semana 1](semana-01.md) | 21 – 27 dic | Auditoría y bastionado CIS con SCA: del 50 % al 64 % | ✅ Hecha |
| [Semana 2](semana-02.md) | 28 dic – 3 ene | Integridad de ficheros (FIM) + VirusTotal con borrado automático (EICAR) | ✅ Hecha |
| Semana 3 | 4 – 10 ene | Gestión de secretos (`.env`), `setup.sh` / `teardown.sh` y CI con GitHub Actions | ⏳ Pendiente |
| 🚀 Lanzamiento | 11 – 12 ene | Revisión final del README, capturas y publicación en LinkedIn | ⏳ Pendiente |

Las semanas 1–3 tienen una **ampliación opcional** si sobra tiempo: alertas a Telegram (semana 2) y detección de vulnerabilidades (semana 3).

## Cómo se usa
1. Al empezar la semana, copia [`plantilla-semana.md`](plantilla-semana.md) como `semana-NN.md` y rellena los objetivos.
2. Durante la semana, apunta lo que haces, los errores y las soluciones (con los comandos y las salidas relevantes, **sin contraseñas, tokens ni IPs públicas**).
3. Al cerrar la semana, actualiza la tabla de arriba y haz un commit:
   ```bash
   git add progreso/
   git commit -m "docs: bitácora semana NN"
   ```

## Componentes del Mini SOC

| Función SOC | Componente | Estado |
|---|---|---|
| Recogida de eventos | Agente Wazuh en Ubuntu Server | ✅ |
| Almacenamiento y búsqueda | Wazuh indexer (OpenSearch) | ✅ |
| Detección y correlación | Wazuh manager (reglas, decoders, MITRE ATT&CK) | ✅ |
| Respuesta automática | Active response `firewall-drop` y `remove-threat` | ✅ |
| Visualización | Wazuh dashboard | ✅ |
| Auditoría de configuración | SCA / CIS benchmark | ✅ |
| Integridad de ficheros | FIM | ✅ |
| Inteligencia de amenazas | VirusTotal | ✅ |
| Automatización y CI | Scripts + GitHub Actions | ⏳ Semana 3 |
