# DHOLE — OPERATIONS ROUTING IMPLEMENTATION

## FASE 1 — Candidato aislado · 2026-12-24

Estado: **implementación candidata con CI funcional de Pricing, Operations y Web aprobado; no integrado**. Fases 2–5 no autorizadas. No despliegues.
Rama intermedia en los repositorios involucrados: `feature/operations-routing-scope-phase-1`.
Versión global candidata 7.35.0; Pricing 4.4.13 → 4.5.0; Operations 1.32.1 → 1.34.0; System y Web 7.33.1 → 7.35.0.
Se reserva una versión posterior a la candidata concurrente 7.34.0 / Operations 1.33.0 sin integrar esa rama ni sobrescribir cambios. Se incorporó el nuevo baseline concurrente 7.33.1 solo dentro de las ramas candidatas para conservar sus correcciones.

## Contrato v1

- Pricing: `RateCommercialRoutingScope.Create` proyecta datos persistidos en `AcceptedQuoteSnapshot.Build`, propiedad aditiva camelCase `commercialRoutingScope` en `pricing.quote.accepted.v1`. Se mantiene íntegro el contrato anterior, las reglas de aceptación y el mecanismo existente de eventos. No revaloriza costos ni cotizaciones.
- Reutiliza `RateQuotedFreightPolicy.ExcludesQuotedFreight` como responsabilidad predeterminada informativa. Los handlers de Pricing permiten un servicio explícitamente cotizado bajo cualquier Incoterm; una línea Freight positiva en cantidad prevalece sobre esa responsabilidad. No deducir flete solo de INT_TRANSPORT, seleccionado por defecto. Se conserva el tipo AIR/AirConsol normalizado por AcceptedQuoteSnapshot.
- Códigos existentes del catálogo Pricing en Config: INT_TRANSPORT, CUSTOMS_CR, CUSTOMS_FOREIGN, STORAGE, CARGO_INSURANCE, INVENTORY_CONTROL, PICKING, RECEPTION, PACKING, EXONERATION, DELIVERY, PICKUP. Se conservan códigos no reconocidos como revisión; no inventar una clasificación. Cobros genéricos sin ubicación requieren revisión. Customs CR/Foreign se interpreta por dirección, conforme a metadata directionAware.
- Contrato incluye versión, Incoterm canónico/descripción original, dirección, embarque, transporte, POL/POE/POD con identidad y país cuando existe, ruta comercial del carrier, direcciones de pickup/inland, servicios, tipos de líneas, evidencia de origen/recolecta/flete/destino/entrega/inland, motivos de revisión. No añade importes financieros.
- Operations: `OperationsCommercialRoutingScope.ReadAcceptedSnapshot` y `Resolve` consumen únicamente la proyección de Pricing; no replican la matriz de Incoterms. Devuelven puntos inicial/final del alcance, etapas aplicables y sugerencias de equipo existentes, no aplicables cuando hay evidencia suficiente, y motivos de revisión. Reutiliza OperationsOriginRouting para normalización, cobertura, origen y regional terrestre.
- Una ruta internacional contratada incluye coordinación en su salida y seguimiento; el pool Tránsito se usa solo para marítimo. FOB no crea recolecta por sí solo. CIF/CFR sin flete ni origen contratado empiezan en destino directo, o en entrada/HUB si hay evidencia de servicio posterior. Exportación CPT desde CR usa cobertura CR o regional según modalidad.
- No se confunden POL, POE, POD con inicio/fin del alcance. Un POD distinto no crea automáticamente un HUB; se requiere evidencia de onward (entrega + inland). No se crean IDTRAs, etapas reales ni asignaciones; las sugerencias no sustituyen IDs reales ni ACL.

## Límites y continuación

- Pricing persiste Incoterm/descripción y puntos comerciales, no un campo estructurado independiente de lugar convenido ni una lista física completa de múltiples HUB. Se conservan evidencias existentes; no se inventa lugar convenido ni trayecto físico. La resolución de localización/segmentos inciertos, incluida identidad de equipo configurado, requiere confirmación en fases siguientes. No inferir países de ciudades o códigos comerciales; se usa país explícito o etiqueta verificable por OperationsOriginRouting.
- Snapshots históricos sin el campo aditivo quedan pendientes de revisión; no se reescriben ni se altera la aceptación histórica.
- Sin cambios al ciclo de vida, checklist, permisos, flujos de transferencias, UI (DholeWeb solo sincroniza SemVer porque el gate exige Web=System), backfill, esquema PostgreSQL, Dynamics, F10 ni piloto relacional. No hay necesidad de publicar eventos nuevos o añadir SignalR en el motor puro; se reutiliza el snapshot/evento ya existente.
- Fase 2 consumirá este contrato y resolverá los itinerarios físicos detallados y las instancias de etapas/HUB con cobertura real. Fase 3 conectará el ciclo de vida. Fase 5 integra y despliega.

## Pruebas y trazabilidad

- Pricing: `RateCommercialRoutingScopeTests.cs`: once Incoterms × tres direcciones × seis embarques, selección explícita, flete externo, EXW/FOB, conflicto modal, servicios no localizados.
- Operations: `OperationsCommercialRoutingScopeTests.cs`: CIF/CFR directo y onward, EXW/FOB, CPT CR marítimo/aéreo/terrestre, cobertura de Panamá/Regional, snapshot histórico, JSON y versión desconocida.
- Pricing PR [#573](https://github.com/CustomCodeCR/DholePricingService/pull/573), commit `a0b3f8c152dd31b1a02dedf0b5de90ec49c35c95`.
- Operations PR [#452](https://github.com/CustomCodeCR/DholeOperationsService/pull/452), commit `5ddb57adf4f40dd1d47a052005394d3f811f26f1`.
- CI verificado en GitHub Actions:
  - Pricing: 7/7 checks, compilación y suites completas (509 + 385 tests); [build/test](https://github.com/CustomCodeCR/DholePricingService/actions/runs/51655483473).
  - Operations: 2/2 checks, build correcto, 539 unitarias y 200 integración PostgreSQL/Redis, cero fallos; [build/test](https://github.com/CustomCodeCR/DholeOperationsService/actions/runs/51656043556). MSTEST0037 inicial corregido.
  - Web: 5/5 checks, regresiones, TypeScript, build y smoke de bundle; solo metadata SemVer.
  - System: 10 checks exitosos y 4 jobs de despliegue omitidos en el commit `cdad6cd7c34212bc807782da6dc0c51d505b7317`; [gate](https://github.com/CustomCodeCR/DholeSystem/actions/runs/51656119943). La actualización exclusivamente documental de evidencia genera un nuevo CI del sistema.
  - El entorno local no disponía de SDK .NET; validación ejecutada en CI, no simulada localmente.
- Web PR [#1956](https://github.com/CustomCodeCR/DholeWeb/pull/1956), commit `795b8b9f910c7605cde3bc35ed3f1d7ad578880a`: únicamente cuatro archivos de versionamiento, sin cambios de código ni UI.
- develop/master sin modificaciones de esta fase. Staging y producción no ejecutados; integración definitiva en fase 5. Rollback antes de integrar: cerrar PRs y descartar ramas candidatas.
