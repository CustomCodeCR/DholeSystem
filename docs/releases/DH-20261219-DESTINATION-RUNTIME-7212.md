# DHOLE 7.21.2 — Destino

- Web 7.21.2: timeline DH numerada incluso sin sección común; checklist usa reglas del servidor, sin IDs ni acciones ficticias. Tracking permanece visible una vez.
- Operations 1.21.1: recuperación idempotente por defecto; puede deshabilitarse con `OPERATIONS_DESTINATION_RECOVERY_APPLY=false`. La configuración explícita del host prevalece; comprobar que el filtro de caso no impide la reparación. El preview se limita al país autorizado y no concede escritura.
- System 7.21.2: registro de versiones y evidencia de CI.
- QA: validar apertura, expediente histórico sin equipo, asignación posterior, llegada y cierre, destinos múltiples y permisos cruzados. Comprobar eventos Outbox y actualización SignalR. No activar etapas en espera desde el preview.
- Rollback: deshabilitar recuperación, revertir las versiones coordinadas. No borrar filas planificadas ni datos operativos.
