# DHOLE 7.31.0 — Matriz de aceptación del candidato (24/12/2026)

**Regla primordial:** Si Origen tiene un componente operativo, Tránsito y Destino y demás etapas aplicables deben compartir su interfaz y distribución; las acciones y datos privados siguen restringidos al propietario y a los permisos efectivos. No crear etapas ficticias ni duplicar la fuente de verdad.

## Candidatos exactos
- DholeWeb #1943: `e3d2658ec8ba7bf08b3b4cecb9ca9404244103c0` (7.31.0). CI [51603468982](https://github.com/CustomCodeCR/DholeWeb/actions/runs/51603468982): compilación, type-check, pruebas y smoke Pricing en navegador aprobados; 5/5 workflows.
- DholeOperationsService #440: `f73b2331b556c68ce7fe15bdab0971121d674269` (1.30.0). CI [51602487186](https://github.com/CustomCodeCR/DholeOperationsService/actions/runs/51602487186): 524 unitarias y 192 integración aprobadas, 0 omitidas. Política de versión [51602487219](https://github.com/CustomCodeCR/DholeOperationsService/actions/runs/51602487219).
- DholeAuthService #189: `c97da8e830047fbfbdf133fe2dc50703da60e535` (3.60.0). CI [51599438574](https://github.com/CustomCodeCR/DholeAuthService/actions/runs/51599438574): 112 unitarias, 49 integración; realtime [51599438579](https://github.com/CustomCodeCR/DholeAuthService/actions/runs/51599438579).
- DholeSystem #1707: 7.31.0. Este commit actualiza el manifiesto y exige CI propio.

## Los 15 criterios recuperados de la conversación
Los estados describen evidencia del candidato, no aceptación E2E. Se mantienen 0/15 formalmente aceptados hasta comprobar la versión exacta en staging.

| # | Criterio | Evidencia disponible / comprobación restante |
|---|---|---|
| 1 | Bitácora privada por equipo/etapa | ACL de instancia y permisos Auth; pruebas PostgreSQL de notas cruzadas. Falta sesión con equipos distintos. |
| 2 | Componentes compartidos | Una tarjeta de identidad, ruta, carga y equipo, timeline y registro documental. CI Web final aprobado. |
| 3 | Distribución uniforme | Mismos órdenes CSS y tarjetas DH en la sección compartida. Falta revisión visual de todas las modalidades/resoluciones. |
| 4 | Eliminar bloqueos | LTL sin requisitos retirados de bodega/consolidación; prueba unitaria y CI. Falta transferencia real E2E. |
| 5 | Retirar los veinte requisitos | Códigos retirados registrados en manifiesto; se conservan los históricos y se excluyen de reglas activas. Falta revisión en expedientes históricos y nuevos. |
| 6 | Visibilidad por equipo | Pestañas por nivel autorizado; destino por caso y etapa; comprobación de accesos cruzados. Falta probar sesiones reales. |
| 7 | Protección backend | Nueva prueba PostgreSQL para usuario sin read-all y responsable de otra etapa; Auth no sustituye ACL del recurso. CI aprobado. |
| 8 | Resumen por etapas | Componente compartido con estado, equipo y fechas; proyección de resumen de workspace. Falta validar datos reales. |
| 9 | Múltiples HUBs | Proyección de todos los tramos, ETD/ETA y movimientos reales; planificación compartida y ejecución por propietario. Falta flujo real de más de un HUB. |
| 10 | Históricos | No se añade migración ni se borra información; se conservan datos y registros previos. Falta comprobación en staging. |
| 11 | Guardado progresivo | Los editores mantienen comandos versionados, control de borradores y separación del cierre. Falta prueba extremo a extremo. |
| 12 | Realtime | CI Auth realtime y contratos existentes; se conserva refreshKey/versión en tarjetas. Falta dos sesiones concurrentes. |
| 13 | Modalidades | Perfiles FCL/LCL/FTL/LTL/AIR, tramos directos y multimodales existentes; tarjetas reutilizadas. Falta matriz visual y recorridos E2E. |
| 14 | No regresiones Pricing | Solo cambios en Operations, Auth, Web módulo Operations y System. Diff comprobado y smoke Pricing aprobado. |
| 15 | CI/staging | Operations y Auth aprobados; Web completo aprobado; último commit System debe pasar su CI; todavía no se ha integrado develop/publicado staging. |

## Restricciones
No modificar Pricing, Dynamics, F10, protecciones ni migración relacional fallida. Mantener master/producción sin autorización. No pedir tokens ni afirmar validación autenticada sin evidencia. Integrar develop únicamente cuando el CI de las revisiones exactas esté aprobado, y validar staging antes de solicitar producción.
