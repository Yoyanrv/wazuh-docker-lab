# Semana 1 · 21 – 27 dic 2026

## 🎯 Objetivos
- [x] Auditar la víctima con SCA y el benchmark CIS Ubuntu 24.04
- [x] Corregir al menos 8-10 controles y comparar el antes y el después

## 🛠️ Qué hice
- Medí el punto de partida y saqué la lista de fallos con la API de Wazuh.
- Validé los hallazgos dudosos antes de corregir nada.
- Bastioné SSH, cron, red, módulos del kernel, paquetes y volcados de memoria, midiendo después de cada bloque.
- Reinicié la víctima para comprobar que los cambios se mantienen.

**Resultado: del 50 % al 64 %, con 33 controles corregidos.** El primer escaneo daba un 43 % por errores de medición. Detalle en [`docs/caso-uso-cis-sca.md`](../docs/caso-uso-cis-sca.md).

## 🐛 Problemas y soluciones
| Problema | Causa | Solución |
|---|---|---|
| 8 controles de SSH fallaban sin motivo y uno real quedaba oculto | `sshd -T` no funcionaba hasta la primera conexión, por `ssh.socket` | `ssh.service` siempre arrancado |
| 10 paquetes no instalados figuraban como fallo | `dpkg-query` respondía en español y la regla espera inglés | `LC_ALL=C` solo para el agente |
| Un bloque de cambios no mejoraba la nota | No se había llegado a aplicar | Comprobar los ficheros en la máquina y repetirlo |

## 📸 Evidencias
![Resultado final de SCA](../docs/screenshots/02-cis-sca-despues.png)

## 📚 Qué aprendí
- Validar los hallazgos de un escáner antes de corregirlos: hay falsos positivos y también falsos negativos.
- Medir después de cada bloque para atribuir bien cada mejora.
- Documentar las excepciones con su motivo es parte del bastionado.

## ⏭️ Siguiente semana
- Integridad de ficheros (FIM) y VirusTotal con borrado automático del fichero de prueba EICAR.
- Pendientes de CIS: `auditd`, PAM, cortafuegos, acceso a `crontab` y registro de `sudo`.

## 🔐 Antes del push
- [ ] `git status` y `git diff --cached` revisados
- [ ] Sin `.pem`, `.key`, `.env`, contraseñas ni logs reales
