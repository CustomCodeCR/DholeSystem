# Dhole 7.19.3 — Origen y Cutoffs
- Referencia: IDTRA13091; no se modifica directamente el expediente.
- Web 7.19.2 → 7.19.3; Operations 1.19.2 → 1.19.3; System 7.19.2 → 7.19.3. Demás componentes sin cambios.
- Una pestaña Origen y permisos existentes; alias USA solo por compatibilidad.
- Cutoffs de recepción y documentación en Origen; los itinerarios propios de Operations admiten instantes explícitos y proyectan valores al expediente mediante el worker existente. Pricing histórico transmite solamente fechas: no se crea una hora ficticia.
- Migración aditiva de columnas nullable; no se eliminan campos. Para rollback, restaurar imágenes anteriores conservando las columnas y registros. Validar salud, actualizar proyección, probar IDTRA13091 con sesión autorizada sin alterar datos reales, permisos, tracking, edición manual, cambio de itinerario y checklist en staging antes de producción.
- CI y validación autenticada pendientes.
