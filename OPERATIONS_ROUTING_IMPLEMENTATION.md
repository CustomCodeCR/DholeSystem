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

## FASE 2 — Rutas dinámicas, múltiples HUB y equipos · 2026-12-24

Estado: **candidato implementado y CI funcional aprobado; sin integración ni despliegue**. Fases 3–5 excluidas. Se conserva la rama intermedia acumulativa `feature/operations-routing-scope-phase-1` y los PR draft de Fase 1. Versiones de candidato: Operations 1.34.0 → 1.35.0; System/Web 7.35.0 → 7.36.0; Pricing permanece 4.5.0 sin cambios.

### Contrato y funcionamiento

- `OperationsDynamicRoutingPlan.Build` consume el contrato de alcance v1 aceptado de Fase 1; no vuelve a calcular Incoterms ni modifica Pricing. Ordena tramos por secuencia y verifica identidad, continuidad por ubicación canónica, entrada, final, compatibilidad transporte/terminal y servicio aprobado para cada HUB. No crea HUB por escala ni por cruzar un país.
- El resultado contiene tramos físicos verificados por separado, con identidad, puntos canónicos de salida/llegada, países, transporte, embarque y marca provisional. Cada etapa planificada tiene GUID determinista por expediente, clase, tramo y ubicación; orden, país, ubicación, transporte, modalidad (cuando está acreditada), departamento, equipo de catálogo, estado de planificación, fechas y predecesor. Repetir país/departamento no colisiona. Los equipos participantes son distintos; una transición de mismo equipo no requiere traslado de equipo. No se inventan usuarios ni equipos.
- FCL, LCL/AIR y cobertura internacional se resuelven con las reglas existentes; marítimo usa Tránsito; terrestre CA sin PA usa Centroamérica, corredor PA↔CR usa equipos locales. HUB explícito de Panamá/Costa Rica mantiene su responsabilidad local. Si falta HUB CR en corredor terrestre PA al resto de CA, queda pendiente de revisión; no se inserta una ubicación ficticia. Equipo inactivo, ajeno a empresa, retirado o ambiguo no se asigna. Puede resolverse cobertura no estándar mediante regla exacta configurada.
- GET `/api/operations/cases/{id}/routing-plan` y POST `/api/operations/cases/{id}/routing-plan/preview` (expectedCaseVersion, legs con identificadores, ubicaciones, transporte, destinationKind, serviceLineId y shipment opcional; entryHubServiceLineId opcional para ruta que comienza en POE). Ambas rutas de solo lectura exigen permiso de itinerario, planificación y ACL de expediente; resuelven snapshot primario aceptado, ubicaciones Config y catálogo empresarial. No exponen montos. Se filtran fechas de etapas no autorizadas y se devuelven asignaciones vigentes solo de instancias legadas visibles.
- Diferencia entre alcance y ruta física: EXW/FOB con flete contratado incluye origen y tránsito; CIF/CFR con flete externo comienza en destino o en HUB de entrada acreditado. No se completa una ruta incierta; un tramo directo derivado se marca provisional. Las modalidades de tramo no acreditadas quedan en revisión. No se activa ningún propietario, checklist, traslado, estado ni evento por consultar.
- Fase 3: persistencia de etapas dinámicas e integración del ciclo de vida/transferencias, checklist/documentos/historial por nueva instancia, asignación efectiva de responsables, realtime y migración compatible. El índice legado de etapa única por departamento se conserva en Fase 2. La vista previa no sustituye el flujo persistido. La cobertura de equipos efectiva depende del catálogo de la empresa. No se modifica Web salvo versionamiento; no se modifica Gateway, Auth, Dynamics, F10, Pricing ni base de datos.

### Evidencia candidata

- Operations PR [#452](https://github.com/CustomCodeCR/DholeOperationsService/pull/452): `3ac13ca57eb99f665e3436d3d7416567fd6e0a74`, pruebas unitarias de los HUB múltiples/repetidos, identidad estable, cobertura regional, rutas discontinuas, alcance externo y equipo ajeno a empresa.
- Web PR [#1956](https://github.com/CustomCodeCR/DholeWeb/pull/1956): `370588c9644b60f8352d1b5437f08422591a115a`, exclusivamente SemVer.
- System PR [#1720](https://github.com/CustomCodeCR/DholeSystem/pull/1720): manifiesto y CHANGELOG. Pricing conserva commit y CI de Fase 1.
- CI validado en GitHub Actions para los commits funcionales. Sin cambios en develop/master ni despliegue de staging/producción; no se valida catálogo real ni pantalla autenticada en esta fase.

### Cierre de validación Fase 2

- Operations commit definitivo `83c2ed0edf4cb599f69f750c9f4ea44be53e5d7d` ([CI build/test](https://github.com/CustomCodeCR/DholeOperationsService/actions/runs/51658538884)): 2/2 checks, compilación .NET exitosa, 554 pruebas unitarias y 200 de integración completas (incl. PostgreSQL/Redis), 0 fallos/0 omitidas. La primera revisión `3ac13ca57eb99f665e3436d3d7416567fd6e0a74` también pasó 550 + 200. El último commit incorpora salida de tramos físicos, HUB inicial con servicio de entrada acreditado, ambos sentidos PA/CR y detección de HUB CR ausente. Se agregaron 15 casos unitarios respecto de Fase 1.
- Web `370588c9644b60f8352d1b5437f08422591a115a`: 5/5 checks, TypeScript, regresión, compilación y aceptación; gate Web/System reejecutado con éxito tras sincronizar la versión central.
- System `a3d8ea77b00b42e843fcda1b616eb145bb246fca`: 10/10 checks exitosos; 4 jobs de despliegue omitidos. El commit exclusivamente documental de cierre tiene su propio CI.
- Pricing sin cambios en Fase 2, conserva CI de Fase 1. No hubo merge en develop/master, modificación de protecciones, cambio de datos, staging ni producción. Las comprobaciones de catálogo real/flujo autenticado y la activación de etapas/transferencias se reservan para las fases autorizadas siguientes.

## FASE 3 — Ejecución operativa dinámica · 2026-12-24

Estado: candidato implementado con CI funcional aprobado. Sin integración ni despliegue. Se reutiliza la rama acumulativa `feature/operations-routing-scope-phase-1`. Operations 1.35.0 → 1.36.0; Web/System 7.36.0 → 7.37.0; Pricing 4.5.0 sin cambios.

### Integración y contrato

- Persistencia aditiva: `operations_routing_executions` y `operations_routing_execution_stages` (migración nueva, sin cambiar el índice legado por departamento ni datos históricos). Instancias ordenadas, equipo real, usuario cuando se asigna, checklist con evidencia, timestamps, versión y bitácora. Plan comercial de Fase 1 y motor físico de Fase 2 sin duplicar Incoterms.
- `POST /api/operations/cases/{id}/routing-plan/prepare` prepara exclusivamente un plan resuelto por el motor y sin motivos de revisión; permisos de itinerario, workflow.prepare y ACL de planificación. Feature flag `OperationsRoutingExecution:Enabled` falso por defecto; requiere habilitación explícita en ambiente autorizado. La aprobación normal de Aperturas verifica el plan preparado, consistencia del alcance comercial y catálogo vigente; activa su primer responsable en lugar de crear Origen legado. Sin plan preparado, la apertura existente sigue intacta. Si ya existe ejecución legada, no se migra ni duplica.
- `GET /api/operations/cases/{id}/routing-execution` devuelve solamente las instancias autorizadas, checklist y estado. `POST /api/operations/cases/{id}/routing-execution/stages/{stageId}/command` recibe expectedCaseVersion, expectedStageVersion, requestId y action CHECK / ASSIGN / ADVANCE; CHECK requiere ruleCode/evidence y actualAt para hechos de salida/arribo; ASSIGN exige userId elegible del equipo y permiso de gestión; ADVANCE exige permiso de transferencia, checklist bloqueante completo, revisión comercial y siguiente equipo activo; conserva assignee del mismo equipo cuando sigue vigente. Completa la actividad de transferencia como consecuencia; aviso de arribo opcional. Una repetición de ADVANCE con el mismo requestId no duplica el traspaso.
- Edición de Aperturas y cambios de snapshot primario: huella de campos de ruta/servicios relevantes que invalida el plan sin alterar responsables ni histórico; la revisión requiere replanificación explícita. Replanifica sufijo pendiente; preserva prefijo ejecutado/activado por identidad y equipo; cambio de checklist activo exige revisión, no se sobrescriben sus evidencias. Los segmentos no verificados de Fase 2 siguen bloqueados.
- ACL: filtros de casos incorporan equipo actual y asignado/supervisor de la empresa; la lectura de instancias usa permisos vigentes de departamento y propietario; usuarios de otros equipos o empresas no ganan privilegios. No se amplían scopes de Auth. Se utiliza el lock de checklist y transacciones de caso, concurrencia optimista, audit writer y evento existente operations.case.updated.v1 mediante Outbox. La UI y consumo realtime final se reservan para Fase 4.
- La preparación legacy de itinerario/workflow se bloquea para casos con plan dinámico, evitando dos rutas. Checklist gate legado protege traspasos incompatibles. Documentación/Finanzas permanecen con su flujo legado y cola financiera solo tras finalizar ruta/documentación. No se modifica Pricing, Dynamics, F10 ni el piloto relacional.

### Límites

Este candidato es opt-in y no migra casos operativos existentes ni reconstruye snapshots históricos sin contrato. La selección automática solo asigna cuando hay un miembro disponible inequívoco; si hay varios, se mantiene el pool real para asignación autorizada, sin inventar usuario. Los nuevos checklists registran evidencia explícita de cada instancia; no se simula integración visual, carga de documentos ni automatización completa de cada hecho especializado legado. UI dinámica y validación autenticada pertenecen a fases posteriores. No hay producción, staging ni merge.

### Evidencias candidatas

- Operations PR [#452](https://github.com/CustomCodeCR/DholeOperationsService/pull/452), `7e6a32b1c9fc2cc3a520778d9b5d77691e5a963e`. Pruebas unitarias de huella, prefijo inmutable y gates; prueba PostgreSQL del HUB repetido, activación, ACL empresarial, checklist y avance/replay.
- Web PR [#1956](https://github.com/CustomCodeCR/DholeWeb/pull/1956), `b60b0e4d6744eea10f129c1d50791595d60114cc`, solo metadatos SemVer.
- System PR [#1720](https://github.com/CustomCodeCR/DholeSystem/pull/1720), manifiesto y registro. CI de los commits reconciliados se documenta a continuación.

### Reconciliación concurrente de develop

Los nuevos baselines 7.34.1 (Web/System) y Operations 1.33.0, incluyendo estados normalizados/Validación de gerencia y hotfixes de recuperación, se incorporaron a las ramas intermedias sin modificar develop ni master. Los cambios propios de Web siguen limitados a SemVer. Commits de candidato reconciliado: Operations `906f2dc9d3bc876115af84219ba5eecba68e6fd2`; Web `6f8a88b3d44dfd60caa344a89f7155418c4ce1a3`. La verificación CI debe hacerse sobre esos heads.

### Validación de cierre Fase 3

- Operations commit definitivo `a6711d733290b64b884b80ba7796be5a54642e36`: [build/test](https://github.com/CustomCodeCR/DholeOperationsService/actions/runs/51673045955), 2/2 checks, compilación .NET exitosa, **576 unitarias + 206 integración PostgreSQL/Redis**, cero fallos y cero omitidas. El commit reconciliado previo `906f2dc9d3bc876115af84219ba5eecba68e6fd2` aprobó 575 + 206. El último caso unitario y la validación adicional impiden preparar una nueva ruta con modalidad/transportes, países o anclas CATÁLOGO incompatibles con la QUO aceptada; se exige conciliación/revisión antes de activar.
- Web `6f8a88b3d44dfd60caa344a89f7155418c4ce1a3`: 5/5 checks aprobados, incluyendo TypeScript, compilación, regresión, versiones y aceptación. Cambios funcionales de estados/Validación de gerencia provienen de develop concurrente, no de Fase 3.
- System `0ebf180809baa5d061310a09c50eb770ebc3b6c4`: 10/10 checks de validación exitosos; cuatro trabajos de despliegue omitidos. El cierre documental de evidencia ejecuta su propio CI.
- Pricing intacto con CI de Fase 1. PR continúan draft con base develop; no se integró ni desplegó nada en staging/producción. No se modificaron protecciones.
- La prueba PostgreSQL nueva verifica migración aditiva, activación del primer HUB, dos instancias del mismo departamento, ACL de empresa, bloqueo por checklist, avance mismo equipo y replay. No equivale a una prueba autenticada end-to-end con catálogo Config real, ni a cobertura de todas las automatizaciones y comprobantes de las pantallas legadas. La ruta dinámica es opt-in; los casos históricos/manuales sin snapshot v1 y los casos con ejecución legada requieren revisión y conservan flujo existente. Fase 4 no iniciada.

### Segundo baseline concurrente 7.34.2

Se incorporó únicamente a los candidatos Web/System la corrección concurrente de selector directo de Validación de gerencia ya integrada en develop (`7.34.2`), sin alterar Operations ni su CI definitivo (576 + 206). Web candidate `14d8d95218078c6b9705dfad88ad726f85fa7b1c`. Los CI de Web/System sobre este segundo baseline se deben verificar antes de considerar cerrada la evidencia coordinada. No se modifica develop/master ni se despliega.

Validación sobre baseline 7.34.2: Web `14d8d95218078c6b9705dfad88ad726f85fa7b1c`, [build/test](https://github.com/CustomCodeCR/DholeWeb/actions/runs/51673709957), **5/5 checks aprobados**. System `9aad8a78da6e4401f8a251af0a0c63dd04bfeea0`, [gate](https://github.com/CustomCodeCR/DholeSystem/actions/runs/51673755339), **10/10 checks aprobados y 4 trabajos de despliegue omitidos**. Operations permanece `a6711d733290b64b884b80ba7796be5a54642e36`, 576 + 206 aprobados. El commit de cierre exclusivamente documental tiene su propio CI. Se detiene la ejecución al finalizar Fase 3.


## FASE 4 — Interfaz de rutas dinámicas · 2026-12-24

Estado: candidato de DholeWeb 7.38.0 (MINOR, desde candidato 7.37.0), registro/manifiesto DholeSystem 7.38.0. Ramas intermedias acumulativas `feature/operations-routing-scope-phase-1`; [Web #1956](https://github.com/CustomCodeCR/DholeWeb/pull/1956), [System #1720](https://github.com/CustomCodeCR/DholeSystem/pull/1720). Commit Web funcional y pruebas `47ff32ea643a0577ea319139b04e870cdcc3bbda`. Operations 1.36.0 y Pricing 4.5.0 intactos.

- Sección «Ruta operativa» en el expediente existente; DhCard, DhBadge, DhButton, DhSelect, DhInput y DhTextarea reutilizados, con tokens DH, distribución responsive y sin componentes visuales nuevos. El encabezado identifica la instancia activa y equipo devueltos cuando existe ruta dinámica.
- Consume estrictamente GET plan, POST preview/prepare, GET execution y POST stage command. Propuestas explícitas ordenadas con terminales de Config, servicios operativos reales, transporte y embarque indicados por el usuario. El servidor decide alcance, revisión, continuidad y cobertura: motivos, segmentos provisionales y equipos se muestran sin reglas de Incoterm/país/modalidad duplicadas.
- La preparación requiere preview de la misma propuesta/versión sin revisión y confirmación real routeVersion/state. El motor conserva el control de activación de Aperturas. Se muestran instancias por ID y secuencia, inclusive HUB repetidos y equipos iguales; los casos sin ejecución mantienen su flujo legado. Para casos con ruta dinámica, las pantallas de ejecución legadas Origen/Tránsito/Destino remiten a la ruta autorizada para no presentar checklist/transferencias incompatibles. Aperturas, QUO, documentación y finanzas conservan sus pantallas.
- CHECK con evidencia y fecha real cuando lo exige la regla devuelta; actividades de transferencia automáticas no editables manualmente. ASSIGN solo ofrece miembros disponibles del equipo real consultado; ADVANCE delega checklist, autorización y transferencia al backend. Versiones de caso/instancia y requestId de reintento; sin inventar equipos ni usuarios. 401/403/404/409 diferenciados; conflictos recargan, vistas de sesión o ACL revocadas se limpian. Los scopes de interfaz son precondiciones, no sustituyen autorización del servicio.
- Reutiliza invalidación SignalR existente; refresca ejecución a partir de caso/versión y eventos, sin descartar propuesta en una actualización normal, invalida preview stale. Solicitudes tardías se descartan por identidad de caso/sesión y generación.
- Prueba local de contrato/presentación: 5/5 aprobadas (HUB repetido, preview/versionado, recibo, orden y conexiones UI). Prueba de navegador con el panel real extraído, DH y API simulada para escritorio/móvil, oscuro/claro, checklist, transferencias y preview obsoleto incorporada al CI; resultado pendiente. La aceptación autenticada con Config y Operations reales, comprobación integral de especialidades legadas y despliegue se reservan para Fase 5. No se cambia Auth, backend, Dynamics, F10 ni migración relacional fallida. Flag dinámico sigue falso por defecto.


### Reconciliación de baseline concurrente

Durante la validación, develop recibió 7.34.3 (reconciliación de Validación de gerencia). Se fusionó **hacia las ramas candidatas únicamente**, preservando las utilidades y pruebas exactas de ese baseline; se resolvió el único conflicto de imports de OperationsCaseDetailView conservando ambos cambios. Web baseline `a5614ec27e127b592a8ab1dbde8f7a1fa0983e2e`, System baseline `a9d101a81b4b36370d4bd3613b69cae4bf1412a7`; candidato Web definitivo `9f5f62d488ec4a4c090c9146efc5bc55a4968827`. El primer CI de Web aprobó TypeScript y gate semántico pero falló una regresión de workspace; se corrigió el contrato de DhTabs, el resumen de instancias dinámicas y el cierre seguro ante errores de lectura. CI inicial System 10/10 exitosos, 4 jobs de despliegue omitidos. Ejecutar CI del nuevo head. Reversión: no promover PR draft o revertir selectivamente candidato Web/System, conservando 7.34.3; sin alteración de datos. No se integra develop/master, no se altera ninguna protección y no se despliega.


### Validación de interfaz y conservación de identidad

- Web `9f5f62d488ec4a4c090c9146efc5bc55a4968827`: [CI build/test](https://github.com/CustomCodeCR/DholeWeb/actions/runs/51676161972), **5/5 checks aprobados**. Pasaron regresiones de Operations (incluye navegador sobre el panel real extraído y DH con API simulada, escritorio/móvil, claro/oscuro), auditoría DH, TypeScript, compilación y smoke del bundle. No es una prueba autenticada del ambiente ni una captura del expediente real.
- System `b46c74e4d7e7037d4f40f83c607172fef0836840`: [gate semántico](https://github.com/CustomCodeCR/DholeSystem/actions/runs/51676157833), **10/10 checks aprobados, cuatro trabajos de despliegue omitidos**.
- Ajuste final de Web `cec3be66efd6b77f484fdcf6273edfb237f82e71`: selección explícita de la identidad de tramo previamente devuelta en las instancias autorizadas de ejecución (legId); permite conservar el prefijo en una revisión sin reconstruir relaciones ni generar IDs sustitutos. El servidor continúa decidiendo si el prefijo y los servicios son válidos. Prueba local repetida **5/5**; se amplió el escenario de navegador para elegir la identidad real. [CI final](https://github.com/CustomCodeCR/DholeWeb/actions/runs/51676688461) pendiente al registrar este commit. El cambio no necesita modificar ningún contrato de Operations.
- Alcance restante: los campos especializados de pantallas históricas de Origen/Tránsito/Destino que no están expuestos en el contrato dinámico no se reconstruyen mediante frontend. Se mantienen Aperturas/QUO/Documentación/Finanzas. Backend conserva flag falso por defecto, permisos y revisión; los casos legacy sin ruta no cambian. La aceptación autenticada y el despliegue solo podrán hacerse en Fase 5 autorizada.


### Cierre de validación Fase 4

- Commit definitivo DholeWeb `75c522ad230d7c32d5a4ee35282567395626fafb` (la última modificación ajusta solamente el fixture JS de navegador). [CI completo](https://github.com/CustomCodeCR/DholeWeb/actions/runs/51676849765): **5/5 checks exitosos** (regression-and-typecheck, build-and-test, política SemVer, gate Dhole, Maersk Operations). En build-and-test: regresiones Operations con fixture del panel real, selección de identidad previa y HUB repetidos, controles y revisión obsoleta; comprobación de navegador móvil/escritorio claro/oscuro con API simulada; auditoría de DH, TypeScript/build, compilación y smoke de bundle Pricing sin regresión detectada. Pruebas focalizadas locales **5/5**; no se simula una prueba autenticada contra Config/Operations reales.
- DholeSystem `624a67bcf4ab3c97e81435c720a55c8475e1dbe8` [gate](https://github.com/CustomCodeCR/DholeSystem/actions/runs/51676787592): **10/10 checks de validación exitosos, 4 trabajos de despliegue omitidos**. Este cierre únicamente documental/manifiesto tiene su propio CI. PR Web #1956 y System #1720 permanecen abiertos draft; baselines 7.34.3 preservados. Operations #452 y Pricing #573 sin cambios de Fase 4. No se modificó develop, master, protecciones, servicios backend ni datos.
- **Fase 4 implementada y validada como candidata, no desplegada.** Fase 5 fuera del alcance: requiere autorización explícita para integrar, staging, validación de flujo autenticado real, activación controlada del flag y eventual promoción de producción. Se detiene la ejecución aquí.


## FASE 5 — Validación y promoción condicionada · 2026-12-24

- Autorización expresa: integrar y desplegar staging y producción únicamente tras las validaciones. Baselines verificados; PR originales tienen CI verde y son fusionables hacia develop. No se autoriza arrastrar expansiones ajenas ni el intento relacional fallido a master. La comparación con master muestra divergencias de los cuatro repositorios, incluido el piloto excluido en Operations; no se promoverá develop wholesale.
- Candidato PATCH 7.38.1 (Web/System), Operations 1.36.1 y Pricing 4.5.0. Se detectó que el preflight de staging bloquearía la nueva migración aditiva 202612249901_OperationsRoutingExecution; se permite solamente esta migración adicional. Flag de preparación de rutas en staging explícito en Compose/workflow, deshabilitado por defecto y sin activación productiva. Verificación PostgreSQL read-only de migración, tablas, índices, flag, conteos de snapshots v1/legados y consistencia de responsables, sin reconstruir datos ni alterar expedientes históricos. Prueba PostgreSQL de rechazo explícito de ruta nueva sobre etapas históricas, conservando asignación y versión. Validaciones CI en curso.
- Candidatos: Operations `0730520c4b78026330998ba219d92e8f6ae9a2ff`, Web `1a870b2e4dbe49cec4c76e53514fe3cf54ddfd74`, Pricing `a0b3f8c152dd31b1a02dedf0b5de90ec49c35c95`. La comprobación autenticada de flujo real es obligatoria antes de promover producción; sin evidencia no se declarará reparación ni activación productiva.

### Hotfix 7.38.3 — Alcance de Aperturas

- Base de integración: FASE 5 en develop, con DholeWeb y DholeSystem 7.38.2. Candidato PATCH: DholeOperationsService 1.36.2, DholeWeb y DholeSystem 7.38.3.
- El formulario consulta el plan de Operations. La apertura sin QUO proyecta los datos de ruta y los servicios registrados al contrato común. La automática incorpora los servicios y el alcance comercial de la QUO aceptada.
- CIF/CFR separa seguimiento de tránsito de contratación de flete. El itinerario estándar verificado por Panamá permite planificar el HUB y el destino aplicable. Con información insuficiente queda pendiente de definición.
- La creación manual y la aprobación materializan el plan y el checklist en la transacción de Aperturas bajo el flag de FASE 5. Una asignación anterior con actividad conserva su flujo.
- CI, staging y validación autenticada pendientes. Promoción a master condicionada a FASE 5. El hotfix no añade migraciones.

### Hotfix 7.38.4 — Autoridad de asignación operativa

- Operations 1.36.3, Web y System 7.38.4. Pricing 4.5.0 conserva el contrato de alcance v1 y la evidencia de flete aceptado.
- El motor de fases 1–5 vincula equipos por cada tramo verificado, distingue seguimiento de contratación y concentra la cobertura regional. El operador se elige entre miembros elegibles por carga relativa, considerando asignaciones legadas y dinámicas. El equipo queda persistido si el pool no tiene un operador elegible y el worker reintenta bajo el mismo control de concurrencia.
- La aprobación recalcula un plan preparado obsoleto. Los comandos de asignación y traspaso legados respetan la propiedad de una ruta dinámica. Una revisión activa conserva el prefijo ejecutado y su checklist.
- La recuperación usa POST /api/operations/cases/{id}/routing-plan/recover, con expectedCaseVersion y permisos de planificación, asignación y liderazgo de expediente. Usa los datos registrados y catálogo verificado. Una etapa con actividad, documentos, tareas manuales, avance o asignación válida queda para revisión. Una asignación incompatible requiere evidencia de asignación automática; se libera y audita sin borrar historial. El diagnóstico de staging cuenta expedientes activos sin ejecución dinámica, etapas pendientes de operador y recuperaciones auditadas.
- Candidato a develop y staging. La validación autenticada y la promoción a master permanecen condicionadas a la FASE 5. No hay migración relacional nueva.

### Hotfix 7.38.5 — Ciclo de vida de Aperturas

- Candidato parcial en ramas fix/operations-routing-lifecycle-7385. Operations 1.36.4. Web y System 7.38.5. La creación, los cambios en Aperturas y la aprobación usan el motor operativo existente. Los planes incompletos conservan el motivo de revisión. La navegación muestra las instancias autorizadas y mantiene separadas las selecciones de HUB.
- La prueba de integración usa una apertura CIF FCL de Shanghai a Balboa y San José. Comprueba Tránsito, HUB Panamá y Destino Costa Rica en PostgreSQL, el operador de Tránsito y la ausencia de Origen. Es un caso de prueba. La evidencia del despliegue 7.38.4 indicó 25 expedientes activos sin ejecución dinámica y cero rutas dinámicas activas.
- Pendientes de aceptación: vincular los espacios operativos completos de cada instancia con sus recursos autorizados y reproducir el expediente real en staging. Quedan pendientes la verificación del equipo y operativo reales, la recarga, las transferencias y realtime en ese expediente. Las ramas candidatas quedan sin integrar ni desplegar.

### Verificación adicional 2026-12-25 — contrato de espacios operativos por instancia

- Se comprobó en código que `OperationsRoutingExecutionStage.Id` y `OperationsCaseStage.Id` son recursos distintos, aunque el departamento coincida. `OperationsCaseDetailView.vue` utiliza formularios legacy de origen/tránsito/destino cuyo backend selecciona `CaseStageId` por departamento; el contrato de ejecución dinámica expone `routingStageId` con CHECK/ASSIGN/ADVANCE, pero no un contrato de lectura/escritura especializado por instancia. No se debe asociar un HUB repetido con un `CaseStageId` arbitrario ni permitir que mutaciones legacy alteren otra instancia.
- DholeWeb rama `fix/operations-routing-lifecycle-7385`: protección visual de límite `data-routing-workspace-boundary` para etapas dinámicas, conserva botones CHECK/ASSIGN/ADVANCE del recurso real y evita presentar editores legacy como si fueran autorizados para la instancia. Commit `e72d4940b23bb046422127797fd60944d91a2223`; CI de 5/5 checks aprobado. Este cambio **no implementa** los formularios especializados, ni corrige IDTRA12982 en staging.
- Pendiente obligatorio para completar el alcance: diseñar y validar endpoints de datos operativos, bitácora, documentos e itinerarios por `routingStageId` con empresa, equipo, país, estado, scopes y concurrencia; reutilizar las pantallas/componentes DH sin duplicar reglas ni datos; validar HUB repetidos, permisos e idempotencia PostgreSQL y flujo autenticado real. No promover cambios mientras este enlace funcional esté incompleto.
- PR Operations #464 y System #1738 sin merge ni despliegue. No se ha alterado ningún expediente real ni configurado acceso SSH. `develop` y `master` permanecen intactos respecto de este cambio.

### Hotfix 7.38.6 — Espacios operativos por instancia

- Operations 1.36.5, Web y System 7.38.6 en `fix/operations-routing-lifecycle-7385`. PR existentes #464, #1974 y #1738.
- La migración `202612250100_OperationsRoutingStageIdentity` mueve las instancias a `operations_case_stages`. Conserva UUID, orden, equipo, operador, checklist, fechas y versión. El índice histórico por expediente y departamento se aplica a las etapas históricas. La ruta dinámica comparte la identidad y concurrencia de los recursos operativos.
- Las pestañas se resuelven con las instancias autorizadas del servidor. El expediente reutiliza Origen, Tránsito y Destino, con documentos, seguimiento, checklist, gestión local, bitácora y asignación vinculados al UUID de etapa. El responsable local puede registrar el arribo y la ETA del tramo cuando no vienen de una etapa anterior del mismo tramo. La transferencia completa el paso y activa su sucesor en una transacción. Finanzas conserva el control documental.
- La recuperación admite lotes de expedientes activos con la sesión autorizada y registra el bloqueo de los expedientes con actividad o asignación que ameritan revisión. El flujo existente de staging incluye una consulta PostgreSQL de solo lectura para IDTRA12982 que registra las etapas, los equipos y la presencia de asignación.
- Validación local aprobada: 613 pruebas unitarias y 211 de integración de Operations, con PostgreSQL y Redis aislados. Web pasó TypeScript, las regresiones, la compilación y el navegador en dos tamaños.
- La prueba PostgreSQL del itinerario Shanghai–Balboa–San José es sintética. La recuperación de expedientes reales, el resultado de IDTRA12982 con los operativos de staging y la aceptación autenticada siguen pendientes. La promoción a master requiere autorización expresa.

### Hotfix 7.38.7 — Conciliación de asignaciones activas

- Operations 1.36.6 y System/Web 7.38.7. Web sincroniza sus metadatos para cumplir el gate de la versión global.
- La conciliación toma en cuenta los expedientes activos con y sin responsable, compara la ruta, el departamento, el equipo y la elegibilidad del operativo contra el motor y conserva el progreso. Reutiliza los bloqueos, el reparto de carga, la auditoría y el outbox de Operations. Una segunda ejecución verifica la persistencia y la idempotencia.
- El despliegue en staging ejecuta la conciliación con la identidad existente del worker. Registra totales públicos y conserva la matriz de detalle en el runner. La exportación autorizada del informe se cifra con el certificado del destinatario.
- IDTRA12982 pasa por un diagnóstico de solo lectura, con los campos y revisiones de Aperturas pendientes y el plan que calcule el motor. La conciliación excluye los borradores.
- Validación local aprobada con PostgreSQL y Redis, 613 pruebas unitarias y 216 de integración. La promoción a master requiere autorización expresa.

### Hotfix 7.38.8 — Recuperación histórica

- Operations 1.36.7 y System/Web 7.38.8 en `fix/operations-routing-historical-7388`. La conciliación admite evidencia histórica de QUO o Aperturas verificadas y valida ubicaciones y equipos con los catálogos existentes.
- La recuperación conserva el UUID operativo y los registros dependientes al adoptar una etapa histórica con identidad física inequívoca. Conserva las etapas completadas y los responsables vigentes que siguen siendo elegibles. Reporta incompatibilidades de etapa, servicio o tramo por expediente.
- El workflow existente aplica el lote en PostgreSQL de staging, lo repite y verifica auditoría y outbox por versión. Para IDTRA12982 prepara la ruta sin activar operaciones. La aprobación requiere el flujo autenticado de Aperturas.
- El rollback de código consiste en revertir el candidato. Para cualquier reversión de datos, usar el historial de conciliación por expediente y verificar versiones y actividad posterior antes de tocar la asignación.

- Staging 7.38.8 recuperó cinco expedientes con la misma asignación válida y publicó cinco eventos con su auditoría. La segunda pasada efectuó cero cambios. IDTRA12982 quedó en DRAFT, con recepción en destino y las tres etapas persistidas en PREPARED. CI, despliegue y conciliación en [Operations](https://github.com/CustomCodeCR/DholeOperationsService/actions/runs/51808358026) y [Web](https://github.com/CustomCodeCR/DholeWeb/actions/runs/51808122522). PRs [#466](https://github.com/CustomCodeCR/DholeOperationsService/pull/466), [#1976](https://github.com/CustomCodeCR/DholeWeb/pull/1976) y [#1740](https://github.com/CustomCodeCR/DholeSystem/pull/1740).

### Hotfix 7.38.9 — Identidad de ubicaciones y etapas futuras

- Operations 1.36.8 y System/Web 7.38.9. Recupera ubicaciones por identidad inequívoca de Config, respeta el destino local persistido cuando coincide con el POD contratado y conserva las referencias de etapas futuras verificadas. La prueba autenticada de IDTRA12982 requiere su aprobación legítima desde Aperturas.
- La segunda pasada comprueba las asignaciones después de publicar los eventos del primer lote. La evidencia protegida identifica referencias y etapas pendientes por expediente.

- Staging 7.38.9 recuperó un expediente adicional, conservó su asignación y publicó un evento con auditoría. Verificó seis de 25 casos como correctos y efectuó cero cambios en la segunda pasada. IDTRA12982 conservó sus tres etapas preparadas y su DRAFT. Despliegues [Operations](https://github.com/CustomCodeCR/DholeOperationsService/actions/runs/51809842232) y [Web](https://github.com/CustomCodeCR/DholeWeb/actions/runs/51809877404).

### Hotfix 7.38.10 — Relevos físicos e Incoterms históricos

- Operations 1.36.9 y System/Web 7.38.10. Usa el propietario efectivo del itinerario existente para validar el relevo, preserva las referencias del tramo y consulta el catálogo de términos comerciales por identidad exacta. Mantiene el rollback por expediente y la aprobación auténtica de Aperturas.
