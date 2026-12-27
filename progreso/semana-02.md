# Semana 2 · 28 dic 2026 – 3 ene 2027

## 🎯 Objetivos
- [x] FIM en tiempo real sobre `/etc` y una carpeta web
- [x] VirusTotal + active response: borrar automáticamente el fichero de prueba EICAR

## 🛠️ Qué hice
- Activé la integración con VirusTotal en el manager, con reglas propias y la API key fuera del repositorio.
- Configuré el agente para vigilar en tiempo real `/etc` y `/var/www/html`.
- Instalé una active response que borra el fichero solo si está en la carpeta web y no ha cambiado desde el análisis.
- Probé FIM modificando un fichero web y creando y borrando un usuario.
- Probé la cadena completa con EICAR.

**Resultado (27 dic): EICAR detectado por 66 motores y borrado en 1,97 segundos.** Detalle en [`docs/caso-uso-fim-virustotal.md`](../docs/caso-uso-fim-virustotal.md).

## 🐛 Problemas y soluciones
| Problema | Causa | Solución |
|---|---|---|
| `scp` a la víctima: `Permission denied (publickey)` | El SSH solo admite claves y ese terminal no presentaba una autorizada | Copiarlo desde un terminal con la clave autorizada, sin activar contraseñas |

## 📸 Evidencias
![Detección y borrado de EICAR](../docs/screenshots/03-fim-virustotal-eicar.png)

![Eventos de FIM](../docs/screenshots/03b-fim-eventos.png)

![Configuración del agente](../docs/screenshots/03a-fim-config-agente.png)

![EICAR borrado en 1965 ms](../docs/screenshots/03c-eicar-borrado.png)

## 📚 Qué aprendí
- FIM detecta que un fichero ha cambiado; VirusTotal aporta si es malicioso. Juntos permiten responder de forma automática.
- A VirusTotal solo se envía el hash, y por eso no reconoce ficheros nuevos.
- Una respuesta que se ejecuta como `root` debe comprobar qué va a borrar.

## ⏭️ Siguiente semana
- Gestión de secretos (`.env`), `setup.sh` / `teardown.sh` y CI con GitHub Actions.

## 🔐 Antes del push
- [ ] `git status` y `git diff --cached` revisados
- [ ] Sin `.pem`, `.key`, `.env`, contraseñas, API key ni logs reales
