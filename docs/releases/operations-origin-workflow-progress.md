# Coordinación de Origen — Registro de ejecución y ADR preliminar

Fecha: 2026-11-28. Contrato: DHOLE_Operations_Coordinacion_Origen_Codex.md (SHA-256 del adjunto: 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3).
Estado: FASE 0 PARCIAL; no es un release ni una certificación de CI.

## Inventario observado

| Repositorio (CustomCodeCR) | develop SHA | master SHA | develop versión | master versión | ahead/behind de develop |
|---|---|---|---|---|---|
| DholeOperationsService | 6caffd6fb094a627c76e6d3180d253001122da36 | 076f8a7b1ef85f8ff0c2687954746d4d62935a2b | 0.39.3 | 0.17.0 | 401/82 |
| DholeWeb | ad5753cf3d01ac4b2466e618fe51bdfab2368ed5 | 53d314e4c52bc9f608731ea0d8df60871766df75 | 1.146.5 | 1.146.5 | 6581/1991 |
| DholePricingService | c6422e79dfdab8a4039349dbf11aa89d065ac17b | a469327d59e836d6fe743aaf5c91184105e33994 | 1.35.3 | 1.35.3 | 2150/518 |
| DholeAuthService | 0609f5fcf60351c85b278825c53c26e612a9040d | 590ba1432a27e27acfb6e666887fe674881cb898 | 1.24.0 | 1.18.0 | 301/95 |
| DholeConfigService | 6c89ee7be07c822feaabd9d0b7eeaf5d1e67d2e8 | 6712473ea49f9a463f149978177d29c5268ba84b | 1.12.0 | 1.12.0 | 152/58 |
| DholeApiGateway | 79978c5d133b5c5db36cdc547e3d752eb4069d40 | 04dc77aa2cf40cf446fd6c7ea1126ed3c471b548 | 1.11.1 | 1.11.1 | 191/32 |
| DholeStorageService | eab36c5fb852616007be78762d1f214aba09d0c2 | 91fad9b20a752d2b882a1558661a7525d04b403a | 1.5.0 | 1.2.3 | 57/4 |
| DholeNotificationsService | d9dd54f917bb685750211d51ab8c058674fba447 | d4a63060334f63c9e530191b9275fcbac8569504 | 1.9.1 | 1.9.1 | 116/26 |
| DholeAuditLogsService | e89cdb723dc55ac4588b5a75d5b697d10a896305 | 4dcfb7608627de8adce12ef4479f8fc45f39a433 | 1.6.0 | 1.2.1 | 42/0 |
| DholeCRMService | efaefa0c0984ab3e237f4b7a6271e9f86ccfabe1 | 1576938fef6b88b98f63887222b127203f266c80 | 1.47.0 | 1.43.1 | 657/326 |
| DholeSystem | e0b9fa3ba589e9c66c7b948e9a9f783be70dbc44 | 10e5d67644ef12d7cfb3bb20bf34b2ec74fd0f9d | 1.146.5 | 1.146.5 | 1973/1009 |

GitHub reporta permisos push para los once repos. Se crearon ramas feature/operations-origin-workflow desde los SHA develop anteriores en Operations, Web, Pricing, Auth, Config y System. Gateway, Storage, Notifications, AuditLogs y CRM quedan bajo evaluación de impacto: no crear cambios artificiales. No se modificaron ramas protegidas.

Manifiesto central: DholeSystem/release-manifest.json; versión global observada 1.146.5, release DH-20261127-PRICING-HOSTED-BUILD, status candidate-ci-staging-pending. No sobrescribir ese release ni el manifiesto realtime histórico docs/realtime/release-manifest.yaml. El manifiesto central lista además DataExtraction 1.9.0, AI 1.9.0, Reports 1.8.1, Content 1.5.0, Agent 1.6.0 y DynamicsConnector 1.5.0 (declaraciones del manifiesto, no verificadas individualmente). Tags y versiones publicadas pendientes de comprobación; MINOR previsto, sin reservar versión.

PRs abiertos que requieren reconciliación: Operations #49/#50, Pricing #355/#356, Web #1050/#1061, System #814/#826/#927. No cerrar, fusionar o sobrescribir trabajo ajeno. Las comparaciones demuestran divergencias: la promoción debe aislar el release sobre master y revalidar; no fusionar develop completo.

## Mapa de código observado

- Operations: src/Dhole.Operations.Domain/Models/OperationsCase.cs contiene case, stage, equipo, miembros, reglas y asignaciones, con versión optimista. Extender identidad de tramo de manera aditiva.
- src/Dhole.Operations.Api/Security/OperationsCaseAccess.cs centraliza filtrado de expedientes por tenant, scope, equipo y asignación; preservar y extender por área/tramo, incluidos accesos históricos explícitos.
- src/Dhole.Operations.Api/Endpoints/OperationsCaseWorkspaceEndpoints.cs expone tabs/workspace, planning y peso real. Actualmente hay tabs separadas PANAMA, COSTA_RICA, FINANZAS y DOCUMENTACION; conservar capacidades anteriores mientras se construye la nueva navegación.
- src/Dhole.Operations.Api/Endpoints/OperationsCommercialReviewEndpoints.cs contiene vinculación QUO manual con transacción, concurrencia, outbox y comparación comercial; src/Dhole.Operations.Domain/Models/OperationsQuoteDiscrepancyReview.cs conserva revisión/alternativa, fingerprint y resultado Pricing. Extender flujo, no duplicarlo. Revisar filtrado de comparison.Rows, historial y payload por responsabilidad; no se ha demostrado fuga.
- src/Dhole.Operations.Domain/Models/OperationsDocument.cs ya conserva StorageFileId y versiones sin binarios; extender propietario/tramo y autorización de descarga.
- Paths localizados por diff (lectura detallada pendiente): OperationsDbContext, OperationsCaseStore, OperationsCommercialSnapshotReader, OperationsQuoteComparison, OperationsOriginRouting, OperationsOriginStatusPolicy, OperationsTeamResponsibility, OperationsOutboxFactory, OperationsRealtimeRelay, OperationsHub, OperationsInboxConsumer, OperationsOutboxPublisher, OperationsPricingAcceptanceInboxWorker, OperationsPricingReviewResolutionInboxWorker, OperationsOriginAssignmentWorker, OperationsOriginTransferPostgresTests y OperationsQuoteComparisonTests.
- Web: src/modules/operations/views/OperationsCasesView.vue y OperationsAperturesView.vue usan DhDataTable/DhTableColumn, DhDrawer, DhModal, DhBadge, DhButton, DhInput, DhSelect, DhTextarea, DhCard. CasesView usa operationsApi, useOperationsCaseRealtime, useOperationsDashboardRealtime y useRealtimeListRefresh. Revisar workspace de detalle y catálogo completo DH antes de editar. No se autoriza componente nuevo.
- AGENTS.md leído en Operations, Web y System: version.json, metadatos nativos, CHANGELOG y manifiesto; gate de versión obligatorio; no producción sin autorización. Falta leer instrucciones de restantes repos.
- DCSA: búsqueda en rama por defecto sin resultados, no demuestra inexistencia en develop. Pendiente inventario de conectores, documentación oficial, credenciales autorizadas y pruebas por capacidad.

## ADR preliminar (pendiente de validación contra código y baseline)

1. Mantener OperationsCase como agregado operativo; extender etapas con identidad de tramo estable, propietario y país. Migraciones expand/contract, opcionales al inicio, sin borrar IDs ni documentos. Backfill determinista y revisión explícita de ambigüedades.
2. Pricing mantiene autoridad sobre QUO; snapshots operativos con revisión/alternativa/linea/tramo y DTO de solo costo autorizado, diferencia decimal misma moneda/base, solicitudes idempotentes. Extender revisión existente; no duplicar circuito.
3. Documentación referencia archivos existentes y conserva historial; autorización de recurso en API y Storage. Mantener acceso de documentos transversal sin otorgar edición cruzada.
4. DCSA por capacidad comprobada, deshabilitada hasta homologación; separar fuente/valor manual confirmado, evento estimado/real, correlación por tramo, sin escrituras externas. No activar nuevas reglas de transición automáticas sin aprobación.
5. Reutilizar Outbox/Inbox y SignalR existentes; publicar invalidaciones mínimas autorizadas, recuperar por REST, mantener concurrencia. Contratos aditivos y activación coordinada. Operations README indica despliegues automáticos para develop/master, por lo que revisar triggers y no merge master.
6. Dependencias propuestas (no orden final de despliegue): Config/Auth -> Operations y contratos Pricing/Storage/Notifications -> Gateway -> Web; System coordina. Validar dependencias reales y migraciones antes de fijar orden.

## Baseline y bloqueos

- git --version: 2.47.3; node --version: v22.16.0; npm --version: 10.9.2.
- git ls-remote https://github.com/CustomCodeCR/DholeOperationsService.git refs/heads/develop refs/heads/master: fatal: unable to access ... Could not resolve host: github.com.
- dotnet --info: command not found. docker --version: command not found. No checkout local disponible.
- Operations README y .github/workflows/ci.yml confirman dotnet restore DholeOperationsService.slnx --configfile NuGet.Config; dotnet build DholeOperationsService.slnx -c Release --no-restore --warnaserror; dotnet test DholeOperationsService.slnx -c Release --no-build --logger trx; CI usa PostgreSQL 16 y .NET 10.0.x. No ejecutados. CI configurado para PR/push develop/master y dispatch; no se ha disparado ninguna ejecución.
- Consulta de workflows por SHA (limitada a PR) y combined status devolvió listas vacías en los seis repos con ramas. No prueba ausencia de runs ni CI verde. No se dispone de shell remoto/dispatch verificable en esta sesión. No crear PR incompleto ni cambiar protecciones para obtener CI.
- Pendiente: clonar todos los repos en entorno autorizado, inspección completa, tags, colisiones, rama protections, baseline compilación/pruebas, pruebas de staging y proveedores. No se determinó versión nueva. No se cambió código funcional.

## Progreso

| Fase | Estado | Evidencia / pendiente |
|---|---|---|
| 0 Auditoría | Parcial | Inventario remoto, ramas, mapa inicial, ADR; baseline bloqueado |
| 1 Modelo/permisos | Parcial | Candidato de navegación v2 y autorización de etapa, 8 commits; falta compilación, pruebas, modelo de tramos y activación UI |
| 2 Costos/Pricing | Parcial | Motor decimal, proyección Origen v2 de solo lectura, idempotencia Pricing, pruebas fuente y contrato TS; persistencia, UI y envío real pendientes |
| 3 Origen | Parcial | Matriz de perfiles, cálculo temporal, GET autorizado y guardado parcial; 6 pruebas Web correctas; formularios completos, persistencia y .NET pendientes |
| 4 Documentación | Parcial | Registro protegido, Storage por etapa, scopes, consulta Web y 3 pruebas Node; migración, seguridad E2E, carga/revisión UI e histórico pendientes |
| 5 Transiciones | Parcial | Motor y catálogo inactivo, transferencia manual deshabilitada, recibo y pool, checklist Web; 6 pruebas Node; .NET/DB/E2E y aprobación pendientes |
| 6 DCSA | Parcial | Núcleo canónico FCL, correlación y retry, consulta de cobertura y UI; 5 pruebas Node; adaptadores, persistencia, homologación y E2E pendientes |
| 7 Tránsito/Destino | Parcial | Modelo relacional, borrador y estimaciones, proyecciones por país y perfiles, Web DH; 6 pruebas Node; migraciones, paridad, transferencias y E2E pendientes |
| 8 Realtime | Parcial | ACL al entregar, recuperación XAUTOCLAIM, cuarentena Inbox, Outbox por evento, reconexión Web; 6 pruebas Node y 36 verificaciones estáticas; E2E y CI pendientes |
| 9 QA y release | Parcial | Versiones candidatas verificadas, matriz E01–E36, gate QA con 8 pruebas unitarias verificadas y evidencia sintética anterior; CI, migraciones, alcance y E2E pendientes |
| 10 Integración | Bloqueada | Inventario SHA de 7 repos, 17 versiones comprobadas en develop/candidato, preflight y 8 pruebas sintéticas; 87 checks pendientes; sin PR, merge ni despliegue |

Decisiones pendientes del contrato: GCF, campos aéreos, reglas de transición y discrepancias bloqueantes, distribución de costos multi-IDTRA, cardinalidad Booking/HBL/MBL, entrada multimodal, capacidades DCSA, avisos cliente y autorización producción. No fijadas en código.

Siguiente fase habilitada para validación e integración: ninguna hasta completar criterios de F0 y F1. Por orden expresa del responsable se inició trabajo independiente de F1 en ramas intermedias, sin declarar F0 validada. Este registro no modifica el manifiesto del release activo ni declara nuevas versiones.


## FASE 1 — ejecución parcial (2026-11-28)

Contrato completo cotejado con adjunto SHA-256 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3. F0 sigue parcial por baseline bloqueado; se avanzó en tareas de F1 aisladas y reversibles por solicitud expresa. No se valida F1.

### Commits funcionales y de pruebas

Todos sobre feature/operations-origin-workflow.

| Repositorio | Commit | Cambio |
|---|---|---|
| DholeOperationsService | a0473879f421d6c73ba7cf59497647ad7de81170 | CanEditAssignedStageAsync: caso visible, estado vigente, membresía activa, equipo/empresa/departamento y asignación no liberada |
| DholeOperationsService | 6f50ef9feee2ca937030ef995c09e48df1eaa415 | Reutiliza política de etapa en workspace; agrega GET /cases/{id}/tabs/v2, preserva /tabs |
| DholeOperationsService | 5b46c586ecac55b7c3f4d4c7880450193f3697b2 | Referencia API en proyecto de pruebas de integración |
| DholeOperationsService | 69034a301b1047f03d81f3fd2dcdb6242f37c9ce | OperationsStageAccessPostgresTests: acceso correcto, tenant/scope incorrectos, etapa inexistente, equipo inactivo, etapa completada, revocación con expediente aún visible por Tránsito |
| DholeOperationsService | 2d9b21ca2918b597ccae50042ca6c654d4d32662 | Scopes de lectura y país combinados con filtro existente en contrato v2 |
| DholeAuthService | 11e4694e50150b14675090d0519be651e655ecea | 5 scopes nuevos de lectura/país, sin cambiar política de grants de membresía |
| DholeAuthService | 5a340c556f6d6b12c90fe8a6340f037525a497ae | Actualiza prueba de catálogo a 41 scopes y verifica nuevos códigos |
| DholeWeb | afb64614a2efb45e368377aee006f279ff63eb16 | Tipo OperationsCaseTabsV2, OperationsTabCodeV2 y cliente caseTabsV2, sin activar vista nueva |

HEADs verificados por compare contra develop: Operations 2d9b21ca2918b597ccae50042ca6c654d4d32662 (5 ahead, 0 behind), Auth 5a340c556f6d6b12c90fe8a6340f037525a497ae (2/0), Web afb64614a2efb45e368377aee006f279ff63eb16 (1/0). Pricing y Config siguen idénticos a develop. Ningún merge.

### Contratos, decisiones y compatibilidad

- GET /api/operations/cases/{id}/tabs/v2: RESUMEN, QUO, DOCUMENTACION, COORDINACION_ORIGEN, TRANSITO, DESTINO. Solo metadatos; autorización de caso previa; QUO bloqueada hasta proyección por responsabilidad; Documentación solo indica consulta potencial, no cambia permisos de archivos; Destino y Tránsito de solo lectura en v2, no se añaden escrituras. Vista legacy sigue usando /tabs. No confundir contrato v2 con UI terminada ni con seguridad de proyecciones legacy.
- Scopes: operations.transit.read, operations.destination.read, operations.destination.cr, operations.destination.pa, operations.destination.all. Compatibilidad con operations.transit.manage, operations.panama.manage, operations.costa-rica.manage. Nuevos grants de destino requieren scope de acción y país (o all explícito), además de acceso y filtro por departamento. No se cambia OperationsTeamScopePolicy ni se crean roles. No se amplían permisos generales de Pricing.
- Se reutiliza filtro de casos y política de claims existente; se mantiene bypass de administrador preexistente, no se inventan nuevos privilegios. Para edición, se exige membresía de equipo vigente y coincidencia de empresa/departamento; la comprobación de scope de acción permanece en cada caller. No se resuelve aún acceso histórico independiente. Pendiente probar traducción SQL y posibles regresiones de aperturas y supervisores.
- OperationsDbContext contiene índice único (CaseId, DepartmentCode) en OperationsCaseStage. Debe migrarse cuidadosamente para permitir tramos repetidos, con revisión de SingleOrDefault por departamento y consumidores. No se hizo migración ni backfill especulativo.
- No hay cambios en documentos, costos, eventos, Outbox/Inbox, Redis Streams o SignalR: cambios de autorización y contrato de lectura usan infraestructura actual; escrituras existentes conservan su publicación. Verificación realtime pendiente.
- No se crean componentes DH ni se modifica UI legacy, navegación definitiva pendiente. Sin nueva librería o estilos.
- Versionamiento: se acumulan commits en un solo candidato no publicado; versiones observadas siguen Operations 0.39.3, Auth 1.24.0, Web 1.146.5 y global 1.146.5. Asignación final de SemVer, manifiesto, metadatos y CHANGELOG pendientes F9, conforme a contrato 9.4; no declarar release válido antes de ello. No sobrescribir manifiesto activo.

### Verificación ejecutada

Lectura de nueve archivos reales desde ramas y doce comprobaciones automatizadas estáticas mediante JavaScript: 12/12 correctas. Comprobaciones: orden exacto seis pestañas, coincidencia tipos Web/servidor, rutas antigua/nueva, autorización caso, QUO bloqueada, condición acción+país, membresía/equipo/asignación, seis llamadas al nuevo método (cinco existentes y una v2), scopes declarados y cubiertos por prueba, ausencia de nuevos grants automáticos de equipo, archivo de prueba PostgreSQL y referencia API, vista legacy sin activación. Son verificaciones de texto fuente, no compilación ni ejecución de C# ni prueba de comportamiento.

Entorno local revalidado: dotnet --info -> command not found; git ls-remote https://github.com/CustomCodeCR/DholeOperationsService.git refs/heads/develop -> Could not resolve host: github.com; docker --version -> command not found; node v22.16.0/npm 10.9.2 disponibles pero sin checkout. Pruebas MSTest añadidas, no ejecutadas. TypeScript/lint/build, migraciones, CI, E01–E36, seguridad de endpoints/SignalR y staging no ejecutados.

### Criterios pendientes

F1: modelo persistente por tramos/país, perfil de coordinación y referencias aditivas; política completa de acciones y lectura histórica; permisos restantes; DTO y endpoints de costos filtrados (incluido legacy), documentación y descargas seguras; UI definitiva con seis pestañas y conservación de Finanzas, Panamá y Costa Rica; migraciones, regresiones y CI. No se declara F1 validada. F2–F10 permanecen pendientes según dependencias. No se abrió PR, no se integró develop/master ni se desplegó staging/producción. Ninguna producción autorizada.



## FASE 2 — ejecución parcial (2026-11-28)

Contrato maestro íntegro de 738 líneas (739 según indexación del adjunto) verificado por SHA-256 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3. Se avanza por orden expresa en tareas independientes, sin declarar F0/F1 validadas ni habilitar el release.

### Commits de F2

Todos en feature/operations-origin-workflow.

| Repositorio | SHA | Cambio |
|---|---|---|
| Operations | cc39717116a0ce0c9b58b1dc3c65f3e83c5780e7 | Motor puro OperationsCostReconciliation, decimal, estados separados y validación de moneda/base/cantidad |
| Operations | b8a199079a934712ad1a2aa03c11546523eb50da | MSTest de diferencias, adicional, pendiente, coincidencia y entradas inválidas |
| Operations | 93c96e0b8368afd7afc6709f31ad6946ab25a42c | DTO OperationalCost, proyección de IDs explícitos únicos sin venta/IVA/margen, guarda de IDTRA histórico |
| Operations | a459a8b66bbfd9a7987fe8f0b1159dda3cbcbfcd | GET /api/operations/cases/{id}/commercial/costs/v2 de Origen, autorización, snapshot y asignación explícita |
| Operations | c1c24a6e2682f359a2adccf17ac4194b4c9bdd60 | Pruebas de proyección, exclusión de costos ajenos, duplicados y cardinalidad histórica |
| Web | 1cda52d23e355313457b33b572adc93332e1b978 | OperationsOriginCostV2, OperationsOriginCostsV2 y caseOriginCostsV2 |
| Pricing | 5cafb46499ae3574e713caf38b246204cc81d983 | MatchesRequest sobre identidad inmutable de solicitud existente |
| Pricing | 46dd3174351208eee68614afee3118525ef198b0 | Consumidor v1 distingue replay idéntico de conflicto de UUID y carrera |
| Pricing | bc2d3adecba6d2ea4dfe7d59b8cf6bb4f3fc46cf | MSTest de identidad antes/después de decisión y conflictos de contenido |

HEADs comparados contra develop: Operations c1c24a6e2682f359a2adccf17ac4194b4c9bdd60 (10 commits acumulados, 0 behind); Pricing bc2d3adecba6d2ea4dfe7d59b8cf6bb4f3fc46cf (3/0); Web 1cda52d23e355313457b33b572adc93332e1b978 (2/0); Auth 5a340c556f6d6b12c90fe8a6340f037525a497ae (2/0). Config idéntico a develop. Ningún merge.

### Alcance y decisiones

- CostDetailType verificado en Pricing Domain/Costs/Enums: Freight, OriginCharge, DestinationCharge, PortCharge, CustomsCharge, InlandTransport, AgentCharge, Documentation, Insurance, Other. Los cuatro candidatos de Origen en la proyección son OriginCharge, Freight, AgentCharge e InlandTransport, únicamente con titularidad explícita de ID de línea. No se clasifica por descripción; no se presume que toda tarifa de agente o inland pertenezca a Origen.
- Configuración provisional exclusivamente de servidor: Operations:CostOwnership:Origin:{snapshotId} (lista de GUID de rateDetailId por snapshot inmutable). Sin configuración, cero líneas autorizadas. No se configuró ningún valor en entornos, no se añadió endpoint de administración y no equivale al mapeo de negocio completo por categoría/tramo de Config. Queda pendiente administración segura, histórico, país y distribución. Snapshot actual carece de asignación explícita por etapa/tramo y de proveedor por línea en el productor observado; no se fabrica proveedor.
- Nuevo GET v2 exige operations.cost.read, operations.origin.read, lectura del IDTRA y filtro de departamento COORDINACION_ORIGEN existente. Comprueba coincidencia de QUO/alternativa; bloquea modalidad MULTIMODAL, referencias históricas ambiguas y QUO/alternativa compartida con otro caso o enlace. Rechaza filas sin GUID estable, duplicadas, sin importe/cantidad/moneda/base válidos o fuera de tipos candidatos. Respuestas NO_SNAPSHOT, ALLOCATION_REVIEW_REQUIRED, OWNERSHIP_REVIEW_REQUIRED, READ_ONLY. Este candidato no sustituye una política completa de asignación y no permite escrituras ni envío a Pricing.
- El motor puro compara totales completos de línea con misma moneda, base y cantidad; delta firmado. PENDING conserva valor real/diferencia desconocidos. MATCH sin solicitud; CHANGED con motivo y tipo TariffChanged; ADDITIONAL separado con motivo y monto positivo. Es código de dominio con pruebas, todavía no conectado a persistencia ni comandos HTTP. No se aplican conversiones monetarias ni ajustes de QUO.
- El consumidor Pricing existente conserva el contrato operations.pricing-review.requested.v1 y no reescribe tarifas; verifica identidad inmutable antes de ignorar un replay o una colisión concurrente. Conserva proceso de resolución Outbox/Inbox existente. La validación nueva no envía eventos; no se implementaron todavía nuevas alertas de correo/sistema ni integración de resolución por línea.
- El endpoint legacy /commercial/costs y su DTO siguen vigentes para compatibilidad; el riesgo de exposición de costos de otros departamentos en esa ruta y proyecciones relacionadas NO está resuelto. La vista legacy sigue usando ese contrato; v2 de solo lectura no se activa. No se puede certificar seguridad global hasta reemplazar/filtrar proyecciones antiguas y probar REST, store, export y SignalR. No se introdujeron componentes DH ni estilos nuevos; pendiente adaptar DhDataTable existente.
- No se modifica Auth, Config ni Notifications en F2 todavía. Se mantienen los scopes de consulta ya existentes; pendientes acciones diferenciadas de validar/agregar/discrepancia y concesiones explícitas por equipo.
- Sin migraciones ni cambios de esquema ejecutados. Versiones base observadas Operations 0.39.3, Pricing 1.35.3, Web 1.146.5 y global 1.146.5. Bumps finales, manifiesto y CHANGELOG pendientes F9 del único release; no se publica una versión por commit.

### Pruebas ejecutadas y evidencia

1. Lectura de diez archivos de las ramas y 20 comprobaciones automatizadas de texto fuente: 20/20 correctas. Verificaron fórmula firmada, adicional separado, desconocido no cero, moneda/base/cantidad, casos 1800/1950, 150/120 y 85, GUID únicos autorizados, DTO sin columnas comerciales, tipos canónicos, scope/departamento, QUO/alternativa, múltiples IDTRA, configuración de servidor, ausencia de escritura en GET, UI no activada, ruta cliente, presencia de pruebas, identidad inmutable, validación de replay/carrera, nombre de evento v1 y pruebas Pricing. Son comprobaciones estáticas, no pruebas de comportamiento C#.
2. Copia local aislada de las declaraciones TypeScript obtenidas de operationsApi.ts y arnés con cuatro casos negativos @ts-expect-error (saleAmount, DestinationCharge, revisión no disponible, alternativa faltante). tsc 5.8.3 --strict --noEmit: exit 0. No equivale a typecheck de DholeWeb ni build de Vue.
3. Entorno local verificado: git 2.47.3; node y tsc disponibles; git ls-remote a GitHub falla Could not resolve host: github.com; dotnet y docker no disponibles. MSTest de OperationsCostReconciliationTests, OperationsCommercialSnapshotReaderTests y OperationsReviewRequestIdentityTests agregadas/ampliadas, no ejecutadas. CI, compilación .NET, lint/build Web, pruebas PostgreSQL/Redis/SignalR y E2E no ejecutadas. Ningún PR ni despliegue.

### Criterios pendientes y dependencia de salida

Persistencia de estado por línea/IDTRA/tramo y revisión; asignación configurada por catálogo y reparto multi-IDTRA; permisos de escritura y lectura histórica; revalidación y control de concurrencia de cada costo; interfaz DhDataTable; envío estructurado e idempotente de diferencias/cargos por el circuito existente con alertas diferenciadas y correo; resolución Pricing de línea y actualización realtime; regresiones del wizard, autorización negativa y retiro seguro de proyecciones legacy; QA, versionamiento y staging. F2 no validada. F3–F10 pendientes. No se autorizó ni ejecutó producción.


## FASE 3 — ejecución parcial (2026-11-28)

Contrato maestro reabierto desde archivo adjunto, 738 líneas, SHA-256 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3. Se continúa el trabajo independiente de F3 por instrucción expresa, sin dar por validadas F0–F2.

### Commits F3

Todos en feature/operations-origin-workflow.

| Repositorio | SHA | Cambio |
|---|---|---|
| Operations | 86594fdb1a2e175f07dafd5d31fbe4f938e839b0 | Matriz común de perfiles FCL/LCL, extensión US, preview AIR |
| Operations | 8351fdf524d8544e0470e5d9043b2c6c2d9a1763 | Cálculo temporal con precisión calendario/instante |
| Operations | 6a824af787232b89f2f4d61faab83924cf5211e3 | Merge parcial de fechas de planificación |
| Operations | 4e355450665d64acdc814332590bb421766a28d1 | GET origin/profile autorizado, preservación de fechas/consolidado omitidos, conserva versión y Outbox |
| Operations | a0b100a11e2b45a302ab922ec15fc9ba74ce2ce4 | MSTest matriz exacta, US, Caldera por ID y AIR no marítimo |
| Operations | 8f4f2db42c8e7b09f4aafaf29dfefaea7a3ea0b1 | MSTest precisión temporal, offsets, fechas inválidas y merge parcial |
| Web | 8c615798de927fa4fd1ad18f6449ce581b8c5555 | Cliente y tipo de perfil, planificación con campos opcionales |
| Web | 55170cb4d3739b36f08547f575514df6338bc1cb | Consulta perfil, muestra duración guardada y restringe referencias LCL; envío parcial |
| Web | a5ddead40022c9331f80008821fd12225ddad8df | Extrae generador de payload en originPlanningPatch.ts |
| Web | b81719f2a41bcadd9b6fb3f3c447856dd7e3116d | Vista reutiliza generador |
| Web | 3f7e854e6bb5de80238b6ddb30d89283ee1cac35 | Seis pruebas de comportamiento Node |
| Web | 3fd49fea734d25eadd70430ed227d73f13dfad77 | Integra pruebas en test:operations:ux ya invocada por prebuild |

HEADs comparados: Operations 8f4f2db42c8e7b09f4aafaf29dfefaea7a3ea0b1 (16 ahead, 0 behind de develop); Web 3fd49fea734d25eadd70430ed227d73f13dfad77 (8/0); Pricing bc2d3adecba6d2ea4dfe7d59b8cf6bb4f3fc46cf (3/0); Auth 5a340c556f6d6b12c90fe8a6340f037525a497ae (2/0); Config idéntico a develop. No integración ni despliegue.

### Contratos y decisiones técnicas

- OperationsOriginProfile usa códigos persistidos de modalidad y transporte; 27 campos FCL base, 28 LCL incluyendo GCF, dos adicionales US. Aéreo es provisional: 24 campos de propuesta solo cuando preview habilitado, no crea requisitos bloqueantes, no incluye marítimos ni extiende Tracking/Carrier a AIR. MULTIMODAL y combinaciones incompatibles quedan UNRESOLVED hasta modelo de tramos. La matriz describe aplicabilidad y tipo, no valores, persistencia, permiso de escritura ni obligatoriedad de transferencia. Marcador ExternalCandidate es capacidad potencial, no prueba de integración DCSA ni procedencia de dato.
- Configuración provisional de servidor, sin valores activados: Operations:OriginProfiles:CalderaCatalogIds (IDs reales de catálogo de puerto, contraste con polCatalogId/poeCatalogId/podCatalogId; nunca texto de ciudad); Operations:OriginProfiles:UnitedStatesTeamIds (IDs de equipo), con compatibilidad explícita con nombre canónico persistido OperationsOriginRouting.UnitedStatesTeam, no etiqueta UI; Operations:OriginProfiles:AirPreviewEnabled (false salvo configuración explícita). No se crea catálogo nuevo ni se sustituye DholeConfig. Pendiente verificar IDs de Caldera en catálogo real y migrar/centralizar parámetros.
- GET /api/operations/cases/{id}/origin/profile exige operations.origin.read, visibilidad de caso y filtro de departamento de F1; obtiene equipo real de etapa/empresa, devuelve metadata y duración estimada guardada con versión. Sin nuevos datos de documentos, proveedores, partes ni efectos de escritura. No se modifica contrato legacy. Acceso histórico y modelado de tramos pendientes.
- ETD/ETA con fecha calendario usan diferencia de DayNumber; dos timestamps con offset explícito usan diferencia de instantes en días decimales, sin asumir zona ni redondeo de negocio. Faltantes PENDING; incoherencia, fecha inválida, timestamp sin offset o mezcla de precisión INVALID. No se infiere salida real ni se calcula duración real sin llegada. UI muestra duración guardada con hasta cuatro decimales, no convierte el dato persistido.
- POST legacy origin/planning mantiene versión esperada, autorización de etapa, auditoría y operations.case.updated.v1 Outbox; campos null/omitidos preservan el dato, cadena vacía explícita conserva convención de borrado anterior. Sigue aceptando fechas calendario en escritura legacy; no implementa edición nueva de timestamp con offset, pero no pierde timestamps omitidos. Si cambia un extremo, valida ambos. Conserva consolidado omitido y mantiene compatibilidad de referencias LTL. No se añade mutación automática de QUO.
- DholeWeb reutiliza DhCard, DhBadge, DhInput, DhSelect existentes, consulta perfil con guardas de IDTRA, versión y secuencia, muestra duración y perfil, oculta PO/factura en LCL cuando el perfil está disponible; preserva valores ocultos por payload parcial. La vista anterior sigue disponible si GET no está disponible; el fallback conserva comportamiento legacy. No se modifica componente compartido ni se introduce sistema de diseño. Se conserva el mecanismo existente de SignalR y recarga, con manejo de borrador obsoleto. No se añade autoguardado nuevo, UI de matriz completa ni i18n definitivo; textos siguen convención actual de vista en español.
- No se implementó aún persistencia estructurada de múltiples contenedores/marchamos, partes/shippers, documentos, fuentes por campo, ni se consultaron sistemas externos. No se modificó Config, CRM, Storage, Auth o Pricing en F3. No hay migraciones.

### Verificaciones

- 21/21 comprobaciones estáticas iniciales de los archivos de GitHub (matrices, unicidad, perfiles, fechas, permisos, config, GET sin escritura, merge parcial, compatibilidad, DTO, controles UI y pruebas fuente). Tras extraer el generador, 5/5 comprobaciones estáticas adicionales: coincidencia de blobs, import/uso del helper, suite prebuild y payload/version.
- Ejecución real aislada de Node v22.16.0: node --experimental-strip-types --test tests/operationsOriginPlanningPatch.test.mjs -> 6 passed, 0 failed, 0 skipped. Copias de los archivos exactos de GitHub, comprobadas con git hash-object y fetch_file: helper daedd35e979ae619d4571ef9de8720b19f3c998e, test 968f6fbc37974cd61b589e17ca8948bc472a42bc. Casos: no reenviar valores sin modificar, cambio de una fecha, borrado explícito, consolidado LCL y referencias ocultas, LTL/FCL, factura independiente. No equivale a build de Vue ni integración API.
- Nuevo test integrado en test:operations:ux, invocado desde prebuild. No se ejecutó prebuild completo ni CI. Entorno: Node 22.16.0, tsc 5.8.3, git 2.47.3; dotnet/docker ausentes; git ls-remote falla DNS (Could not resolve host: github.com, exit 128). MSTest añadido pero no ejecutado; .NET, TypeScript completo, lint, PostgreSQL, SignalR, pruebas de componente y E01–E36 pendientes. No se afirma que compile.
- Versiones base observadas Operations 0.39.3, Web 1.146.5, global 1.146.5. Candidato acumulado no publicado; bumps definitivos, CHANGELOG, manifiesto y metadata F9. No se cambian ramas protegidas.

### Criterios pendientes / salida

F3 parcial: matriz completa de campos interactivos en UI y persistencia, herencia segura de QUO/apertura con procedencia, selector WHS, validación de identidad real de consolidado, múltiples shippers con DhMultipleSelect y CRM limitado, consignatario/notify, contenedores/marchamos y fechas por equipo, adjuntos sin duplicación, autoguardado con debounce, protección de campos nuevos en actualización comercial, i18n/responsive/temas y pruebas de comportamiento backend. GCF sin semántica aprobada; Aéreo pendiente de aprobación de negocio. F0–F3 no validadas, F4–F10 pendientes. Siguiente fase no habilitada para integración hasta criterios dependientes; trabajo independiente permitido por orden del responsable. No PR, merge ni despliegue.


## FASE 4 — ejecución parcial (2026-11-28)

Se reabrió el adjunto completo DHOLE_Operations_Coordinacion_Origen_Codex(1).md (738 líneas; SHA-256 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3) y se cotejó la sección F4. F0–F3 siguen parciales; se avanzó en trabajo independiente por instrucción expresa, sin habilitar integración del release.

### Commits F4 (todos sobre feature/operations-origin-workflow)

| Repo | SHA | Cambio |
|---|---|---|
| Operations | ef5669e5cfd95528b00c4f04c6ab931475200739 | OwnerStageId, AccessClass y Version aditivos |
| Operations | 2c04f25a8227ec452893fbff60cf888991cd295a | Mapeo FK, índice y concurrencia EF |
| Operations | 8baac40f6060c27790eaa785b55eddc488067747 | Migración aditiva 202611280004_OperationsDocumentOwnership sin backfill especulativo |
| Operations | 095b3ab82b4ed0001f8db7a25ca8731972f294bc | Política inicial de tipos y propietarios |
| Operations | ccb18fdfeb46f29594e9c533019419abe20d3419 | Registro v2, autorización delegada y verificación de metadatos Storage |
| Operations | 00258e25cb358cf013c25ed248fc6cac3576c368 | Mapeo endpoints y cliente HTTP |
| Operations | 789cacfa68b99a08203d821da548aee264474a69 | Revisión por etapa con versión, auditoría y Outbox |
| Operations | 29de49b051fca60aa5f4e0538da4e759e7c32a8c | Pestaña transversal legacy cuando feature habilitada |
| Operations | 037f1794a4f661d7d68cc13788064c71c41480e6 | Niega extracción legacy de registros con propietario protegido |
| Operations | 350fa333c119422d128f85d12018bad18620bf11 | MSTest de clasificación y límites de etapa |
| Storage | 2391e7da56d02d2597159b227e7ba5bb0fa3b403 | Política de namespace reservado y referencia exacta |
| Storage | 31b95c0e1fc7e950c16f0f34146897ff6ac4993a | Aislamiento de endpoints genéricos |
| Storage | 0a408d467622630ce059958fdbf84a70f1f75196 | Endpoints de carga PDF, metadatos y descarga protegida |
| Storage | 43b1f9609627859d9f2c9069a2d550bc492ea9a4 | Mapeo y cliente HTTP sin redirección |
| Storage | 89c66a5e68960944edee527215f8d6bc3bb55543 | MSTest de namespace y pertenencia |
| Auth | 31bea4cbf744231f06b5350ef6165b5f8a0b027d | Scopes de carga/edición/validación/eliminación separados |
| Auth | 9d3e59e892e3cd05913961797d8db92d4c778bf6 | Prueba catálogo (45 scopes Operations) |
| Web | a9e15fe779c64eb72da43df09d8bbea3bf15ce70 | DTO de registro v2 |
| Web | 6737a0f31dae26e4d1d7f06d1e3bed497e44ba83 | Utilidad única de filas por versión/departamento |
| Web | 6daa11a39e0d72ab8b3fa9c9a7471e58e6e72f2b | Tres pruebas de comportamiento Node |
| Web | 854202af0fc11a384265dd9120f2df5c28c7f784 | Descarga autenticada por referencia de etapa, reutiliza blob |
| Web | 143d3a99e14a84af67cd4410bb85bb1b01906b4b | Vista compartida en Documentación y Origen con componentes DH |
| Web | 352cf5ba7281334a5c16fb9737d2a4a33dadca28 | Incluye pruebas en suite test:operations:ux del prebuild |

Storage: nueva rama intermedia creada desde develop eab36c5fb852616007be78762d1f214aba09d0c2, previa lectura de AGENTS.md. HEADs verificados por compare contra develop: Operations 350fa333c119422d128f85d12018bad18620bf11 (26 ahead, 0 behind), Storage 89c66a5e68960944edee527215f8d6bc3bb55543 (5/0), Auth 9d3e59e892e3cd05913961797d8db92d4c778bf6 (4/0), Web 352cf5ba7281334a5c16fb9737d2a4a33dadca28 (14/0), Pricing bc2d3adecba6d2ea4dfe7d59b8cf6bb4f3fc46cf (3/0), Config idéntico a develop. System antes de este registro 6b4ae1c2e6838e55708f0a9088e53d9cb2cf4dc1 (4/0). Total 23 commits de código/pruebas F4 más registro actual. No merges ni despliegues.

### Diseño y decisiones

- Extensión aditiva del registro OperationsDocument existente. OwnerStageId nullable y AccessClass nullable sin backfill de históricos; Version token de concurrencia. No se elimina tabla ni evidencia. La etapa actual sirve como identidad provisional del tramo; el modelo multitramos/país de F1/F7 aún no está resuelto. Se debe ensayar migración y relación cruzada caso/etapa, incluidos registros históricos; rollback destructivo bloqueado por diseño.
- Allowlist inicial HBL, MBL, BOOKING, SHIPPING_ORDER; clasificación OPERATIONAL explícita y propietario de etapa del mismo caso. No se clasifican automáticamente documentos comerciales/financieros, facturas, documentos desconocidos ni Aéreos pendientes. La clasificación por tipo no es un análisis del contenido: falta política aprobada para documentos con información comercial embebida y tratamiento de facturas/PO.
- Nuevo GET y POST /api/operations/cases/{id}/documents/v2; POST /api/operations/cases/{id}/documents/v2/{documentId}/review. Read-access y upload-access bajo /api/operations/document-stages/{stageId}. Lectura del registro se limita al caso visible con owner válido y clase operativa; carga y review requieren scopes y acceso efectivo a etapa activa, no permiso solo por departamento remitido. Review usa versión esperada, registra decisión/motivo mediante auditoría y evento. No se implementan todavía reemplazo, borrado ni edición documental general.
- Storage usa nuevo namespace exacto DholeOperationsService / OperationsCaseStageDocument / stageId; rutas /api/v1/storage/operations-documents/{stageId}/files (POST), /files/{fileId}/registration y /files/{fileId}/content (GET). Cliente delegado con JWT actual, URL de backend configurada, sin redirecciones y decisión 204 de Operations; ante error deniega. Verifica referencia exacta de archivo, versión inicial y etapa. Protege ese namespace contra carga genérica y acceso genérico de metadata/inventario/descarga/versión/delete, incluyendo usuarios con scope genérico. Protegido por feature flag OperationsDocuments:Enabled en ambos servicios (false si ausente); OperationsDocuments:StorageBaseUrl en Operations y OperationsDocuments:OperationsBaseUrl en Storage. No se configuraron/activaron flags ni URLs en entornos. Gateway revisado en develop: prefijos Storage y Operations existentes; routing y auth reales pendientes de prueba, sin cambio de Gateway.
- Carga inicial limitada a PDF, firma y MIME/extensión, límites de tamaño de Storage. No equivale a sanitización/antimalware ni validación de contenido. Registro Operations obtiene nombre, MIME y checksum desde Storage, no desde el usuario; verifica coincidencia ID, checksum hexadecimal de 64 caracteres y tamaño. Registra actor/fecha de registro en UploadedBy/UploadedAtUtc actuales (aún falta obtener actor y fecha de carga reales desde metadata Storage si difieren). Advisory lock por archivo, índice único existente StorageFileId, versionado de expediente y Outbox para registro. Se reutiliza almacenamiento/dedup existente por referencia de etapa; ambas pestañas usan ID idéntico y no crean archivos nuevos. No se certifica dedup físico entre cargas independientes de distintas etapas. Pendientes compensación de archivo huérfano, ciclo de reemplazo/retención e integración de carga/registro.
- Auditoría OperationsAuditWriter y eventos operations.document.registered.v1, operations.document.reviewed.v1 y operations.case.updated.v1; payloads realtime con IDs/versiones, no bytes ni nombres o motivo. Reutiliza Outbox/Inbox/Redis/SignalR actuales; no se verificó entrega, recuperación ni revocación en vivo. El review no modifica el archivo físico. Se niega extracción legacy de documentos con OwnerStageId; nuevo circuito de extracción pendiente.
- Auth: operations.document.upload/edit/validate/delete registrados con nombres españoles y prueba catálogo. No se crean roles ni se conceden grants automáticos. Edición y eliminación solo catálogo, no comandos nuevos; lectura transversal usa acceso existente al caso. Política de scopes por equipo y retención pendiente.
- Web: mismo registro v2 en Documentación y Origen, utilidad operacional de filas por versión, validación caseId/sequence para descartar respuestas tardías, DhCard/DhDataTable/DhBadge/DhButton existentes, fetchBlobClient con JWT y ruta protegida; se conserva UI anterior si feature deshabilitada. No se introducen nuevos componentes DH ni librerías. Uploader, visor, revisión, organización visual por área/país/tramo, i18n, responsive y ambos temas pendientes. No se afirma que el usuario pueda cargar y revisar desde la nueva UI.
- Riesgo preexistente observado: StorageEndpoints legacy /files/{id}/content y POST /files usan AllowAnonymous, comprobación de scope condicional para usuarios autenticados; metadata genérica no verifica pertenencia de IDTRA. Registro legacy Operations acepta StorageFileId y metadata del cliente sin verificar vínculo. El namespace nuevo está aislado, pero rutas legacy y documentos comerciales/históricos requieren remediación específica, incluyendo evitar apropiación de ID nuevo no registrado a través de POST legacy y acceso por referencias heredadas, verificar rutas auxiliares y permisos directos. No activar hasta resolver estos riesgos, completar migración/autorización y validación. No se bloquean globalmente rutas existentes sin inventario de consumidores.
- Versiones base: Operations 0.39.3, Storage 1.5.0, Auth 1.24.0, Web 1.146.5, System/global 1.146.5. Sin publicación de versiones; SemVer final, metadata, manifiesto y CHANGELOG F9 para único release acumulado. Pricing/Config/Gateway/AuditLogs sin cambios en F4.

### Evidencia de validación

- Relectura de catorce archivos reales desde ramas y 21 comprobaciones estáticas: 21/21 correctas. Cubrieron migración aditiva, concurrencia, misma pertenencia/clase, allowlist, scopes y etapa, metadatos Storage, idempotencia, exclusión namespace de rutas genéricas, referencia inmutable, carga protegida, firma PDF, autorización delegada, flags, ausencia de redirects, auditoría/outbox, descarga no-store, scopes en catálogo, vista compartida, ruta cliente y suite prebuild. Son inspecciones de fuente, no ejecución de backend.
- Ejecución local aislada sobre copias byte-idénticas de archivos GitHub, verificados por git hash-object: src/modules/operations/utils/operationalDocumentRows.ts = 3de2c956144856ecd2cb5c45c90628e9abe317a9; tests/operationsOperationalDocumentRows.test.mjs = dfc1b5c71b8c3ce73d16ede993f2006e3a260bfe. Comando: node --experimental-strip-types --test tests/operationsOperationalDocumentRows.test.mjs. Resultado TAP 3 pass, 0 fail, 0 skipped (Node v22.16.0). Casos: mismas referencias en ambas vistas, respuesta de otro caso/deshabilitada no muestra filas, historial sin versiones repetidas. Esto no es prueba de componente Vue, autorización backend, Storage, ni descarga.
- MSTest de política Operations, Storage y Auth añadido/actualizado, no ejecutado. Entorno revalidado: dotnet y docker no disponibles; git ls-remote falla DNS a github.com (exit 128); Node y tsc disponibles sin checkout completo. No se ejecutó restore/build/test .NET, migración, CI completo, typecheck/lint/build Web, ni pruebas E17/E18/E32/E33/E34/E35. No hay staging ni producción.

### Criterios pendientes y salida

F4 parcial: pruebas de seguridad end-to-end con dos departamentos/otro IDTRA, permisos directos Storage, gateway y todos los caminos legacy; clasificación/migración histórica verificada, modelo tramos/país y autor/fecha de carga reales, carga/revisión UI con componentes DH, edición/reemplazo y retención, protección de contenido/antimalware, recuperación de fallos y huérfanos, autorización de extracción, realtime y regresiones. No activar flags. F5–F10 pendientes por dependencia; ningún PR, merge, staging ni despliegue. No se declara fase validada.


## FASE 5 — ejecución parcial (2026-11-28)

Contrato maestro reabierto: DHOLE_Operations_Coordinacion_Origen_Codex(1).md, 738 líneas, 73853 bytes, SHA-256 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3. Se cotejaron explícitamente F5, decisiones pendientes y E19–E21/E23/E35. Se avanzó por orden expresa en trabajo independiente, sin considerar validadas F0–F4.

### Commits F5

Rama feature/operations-origin-workflow en todos los repositorios.

| Repo | SHA | Cambio |
|---|---|---|
| Operations | bc28a5e7ce63a5010b405fec0cd14316d0d44477 | Motor puro de resolución de reglas y checklist |
| Config | 28cc6377fcb49849d90e385880cec399c38522af | Migración catálogo y plantilla inactiva |
| Config | da93739bd8e43310b17482561920ba033a1b0dbc | GET fresco y acotado del catálogo |
| Config | 38e10f49f4b7db22a92115d8a865e22f2009f044 | Mapea endpoint Config |
| Operations | 96fce008b2b6130e99c3edfa5ac9acb60fa2f7d2 | Evaluación de fuentes persistidas y consulta Config |
| Operations | e5e1dbaa9163a1e6accd3278f7355820efefaec8 | Huella y snapshot inmutable de regla |
| Operations | f2a14c05d4d41b8119206e83cff32339870866d2 | Modelo de recibo de transferencia |
| Operations | 458218a2e235da4a9488c7f2c62fee36d9ba463b | Mapeo EF y unicidad de etapa/solicitud |
| Operations | 5cb4abb7af2140086a93d12f30e812afd58811ce | Migración de recibos |
| Operations | 7723c658ae7bec95c07dfc125481d859f52ef7ab | GET checklist y POST manual transaccional |
| Operations | d2768b0d7dbbfd566d4b36d593ef18db65b2ce95 | Evidencia persistida únicamente y multimodal no resuelto |
| Operations | 920a5639a179f2aec383ae02d1df19b772bac422 | Separa confirmación de salida de transferencia bajo flag; conserva default legacy |
| Operations | e7dd78fda79ac10909460154f5487ca68d81e905 | DI y rutas |
| Auth | d2283c11b663782c5dd89991a9d291c0a87e9de4 | Scope explícito operations.workflow.transfer sin grants |
| Auth | cd6ed7bd0f305f58ea302317c12e993af7756925 | Test catálogo 46 scopes |
| Operations | 89694d794ecc7eea1892bc8670ae693aa3f5923b | Outbox notificaciones Tránsito dirigidas/idempotentes |
| Operations | 03de3c3da5397f45f3fa24efce6fb20a0ae1b20f | Reutiliza asignador equitativo, Auth y tareas |
| Operations | 5f6225f9b2f93a33944c65fbc1111e806ba9f16b | Recuperación de pendientes de Tránsito en worker existente |
| Web | e816912030a4cba8003d6ca88109fbb869f13d20 | DTO y cliente checklist/transfer |
| Web | 025a7cf1489475b0fe3e1d77e78af560705ba592 | Helper de checklist/versiones/semaforización |
| Web | 72c1d84108430c8c00eee046a96d23a3c07bacf1 | UI DH en vista existente, confirmación en dos pasos |
| Operations | 433004c80c0c42278a174052ba8f645bd1a21a24 | MSTest reglas, revisión comercial y replay |
| Web | 1a2ad82618b1395a62366ff81c5d8594e9991726 | Seis pruebas Node de helper real |
| Web | 35fa5c659c6a7ac3bd7174c4921864cbb25a5134 | Pruebas en suite UX del prebuild |
| Operations | 1812eb4cc3dde67b5e0685741fd09355e804fe47 | Feature flag false explícito |

HEADs comparados contra develop: Operations 1812eb4cc3dde67b5e0685741fd09355e804fe47 (41 ahead, 0 behind); Config 38e10f49f4b7db22a92115d8a865e22f2009f044 (3/0); Auth cd6ed7bd0f305f58ea302317c12e993af7756925 (6/0); Web 35fa5c659c6a7ac3bd7174c4921864cbb25a5134 (19/0); Storage 89c66a5e68960944edee527215f8d6bc3bb55543 (5/0); Pricing bc2d3adecba6d2ea4dfe7d59b8cf6bb4f3fc46cf (3/0); System antes de este registro f9cd0e2ecfc601c11cc022d7e6075fe581bbfbbb (5/0). 25 commits funcionales/pruebas F5 más registro actual, 83 acumulados tras este registro. Ningún merge, PR ni despliegue.

### Contratos y decisiones técnicas

- Config reutiliza CatalogGroups/CatalogItems, su CRUD y circuito de eventos existentes. Migración 202611280005_OperationsTransitionRules crea el grupo operations-transition-rules y un borrador inactivo, approved=false, cuatro criterios PENDING_ALLOWED (ETD, ETA, ACTUAL_DEPARTURE, PRICING_RESOLVED); no constituye política aprobada. GET /api/config/operations/transition-rules consulta filas activas directamente, sin caché, con límite 200 y scopes operations.case.read + operations.origin.read. No contiene datos de clientes o importes. Reglas de catálogo son configuración compartida y no deben contener información privada; aún falta ACL específica de administración workflow.configure, aislamiento de metadata por empresa, formulario/validador dedicado y flujo de aprobación formal. El CRUD genérico de Config conserva sus permisos y puede editar metadata; no habilitar ejecución hasta gobernanza aprobada.
- Motor resuelve regla completa de mayor número de dimensiones coincidentes; empates entre reglas vigentes aprobadas de igual especificidad devuelven RULE_CONFLICT (no se elige arbitrariamente por ID/versión). Criterios REQUIRED/BLOCKING impiden si no confirmado, PENDING_ALLOWED mantiene pendiente, NOT_APPLICABLE no bloquea. Dimensiones incluyen etapas, empresa, equipo, transporte, embarque, país, IDs de puerto, incoterm, servicio (un código por regla) y legType preparado. No se inventa legType; MULTIMODAL y transporte multimodal quedan LEG_UNRESOLVED. No hay executor automático; modo AUTOMATIC se puede representar/evaluar pero comando manual lo rechaza. Config inválida o no disponible falla cerrado en el candidato. No se activa ninguna regla nueva.
- GET /api/operations/cases/{id}/origin/transition-checklist exige acceso al expediente, origin.read y filtro de etapa. Carga reglas desde Config:ApiBaseUrl mediante cliente existente config-operations-opening, JWT y sin redirecciones. Evalúa ETD/ETA como estimaciones coherentes; salida real únicamente persistida con evidencia documental aprobada del mismo IDTRA/etapa; HBL/MBL/BOOKING/SHIPPING_ORDER mediante registro protegido y revisión de versión. PRICING_RESOLVED representa solo inexistencia de revisiones/alertas registradas pendientes (no certifica costos conciliados ni discrepancias aún no registradas; rechazos/estados desconocidos conservadoramente pendientes). Campos F2/F3 no consolidados se muestran UNVERIFIED. No se confunde ETD vencido con zarpe. No se modifica QUO.
- POST /api/operations/cases/{id}/origin/transfers requiere flag OperationsTransitions:Enabled (false explícito), operations.workflow.transfer, origin.read, acceso al IDTRA y edición efectiva de etapa activa. Versión esperada caso/etapa, ID/revisión/huella de regla, reevaluación antes de confirmar. Transacción Serializable, lock por request y lock de caso compartido con legacy departure. Recibo único por RequestId, OriginStageId, TransitStageId, validación de identidad inmutable y respuesta 409 para conflictos/concurrencia; replay autorizado no duplica. Un actor que pierda acceso al IDTRA después de transferir puede recibir 403 en replay; acceso histórico autorizado aún pendiente. Migración aditiva 202611280006_OperationsOriginTransfers con FK restrict y sin borrar historia; persistencia de regla completa/checklist/versiones, SHA-256, fecha/actor. Auditoría y outbox operations.origin.transferred.v1 en misma transacción. No se ejecutó migración. Cierre de Origen libera asignaciones activas conservando filas; crea Tránsito PENDING y tarea pendiente. No cambia estado de revisiones comerciales ni fabrica salida real.
- Legacy POST departure-confirmations: flag apagado conserva cierre/creación de Tránsito anteriores, con replay más estricto (mismo evento, fecha, evidencia); flag encendido exige etapa activa y evidencia aprobada del registro protegido, persiste salida real separada sin cerrar etapa; nuevo POST es el único cierre del candidato. La ruta anterior con flag apagado conserva riesgos y reglas legacy, no afirmar remediación integral. Falta confirmar política de evidencia real y procedimiento para registrar salida posterior a una transferencia manual sin zarpe (F6/F7). No se reabre automáticamente.
- Reutiliza AssignStageHandler/OperationsCaseStore, mismo bloqueo de pool y criterio de carga relativa; selección Tránsito con recibo usa reglas específicas por ruta/modalidad/empresa/departamento, prioridad y verificación de elegibilidad Auth. Si falta candidato, tarea PENDING no se pierde. Notifica a supervisores disponibles del pool coincidente o responsable OperationsHead/LogisticsManager de empresa si no hay supervisor de pool; verifica elegibilidad Auth, sin difusión masiva, clave estable y marcador auditado para evitar reenvíos. No avisa si no existe destinatario elegible; requiere configurar responsables y probar permisos efectivos de receptores. Si asigna, completa tarea, notificación de sistema y correo solo si existe email válido; reutiliza formato Outbox NotificationRequested. Worker existente busca recibos durables con etapa TRANSITO PENDING y caso ACTIVE, llama mismo handler cada ciclo, no consume eventos de transferencia duplicando efecto. Las nuevas notificaciones, dedup, capacidad, reintentos y recuperación no se probaron en runtime. Auditoría de worker conserva actor causal original conforme a patrón previo. Revisión de carga, backoff y límite de lotes pendiente.
- Web usa misma vista y DhCard/DhBadge/DhButton y funciones openingStatusLabel/openingStatusVariant; helper chequea caseId/version de caso y etapa, modo MANUAL, flag, canExecute, ruleId/revisión/huella y bloqueantes. Confirmación explícita en dos pasos sin componente nuevo; tras respuesta OK navega al listado existente (actor puede perder visibilidad tras traspaso). Invalida preview al recibir señal del caso; cambios Config sin evento de caso se detectan con reevaluación server y recarga. No se añade un nuevo diseño ni se altera semáforo de Aperturas. i18n, actualización localizada de Config, responsive y pruebas reales de Vue pendientes. No se usan datos de otros IDTRA.
- No se modifica Storage, Pricing, Notifications, AuditLogs ni Gateway en F5; se reutilizan contratos existentes. Versiones base Operations 0.39.3, Config 1.12.0, Auth 1.24.0, Web y System/global 1.146.5. Versiones definitivas, CHANGELOG, manifiesto y validación SemVer se consolidan F9 del release acumulado, no publicados.

### Evidencia de pruebas y estado CI

- Node v22.16.0: node --experimental-strip-types --test tests/operationsOriginTransitionChecklist.test.mjs, 6 pass, 0 fail, 0 skipped. Se ejecutó sobre copias verificadas con git hash-object contra blobs reales de GitHub: helper src/modules/operations/utils/originTransitionChecklist.ts = 0a269aa288c0ac2bb79dbfe2ef8bc240b9377861; test = d4ed10c4f817dc598f6b16d8e27d2123ebe5e2c8. Casos: IDTRA/revisiones obsoletos, Pricing pendiente permitido, bloqueante contradictorio, feature flag/permiso/modo manual, huella/identidad/conflicto, payload repetido. Son pruebas del helper, no tests de transferencia backend, pool, documento, notificación, Vue o E2E.
- 31/31 comprobaciones estáticas en 18 archivos remotos: vigencia/aprobación, especificidad/empate, cuatro categorías, fuente desconocida, borrador inactivo, lectura Config fresca/acotada, correlación, evidencia persistida, Pricing sin mutación, snapshot, permisos, reevaluación, versión/huella, transacción, locks, unicidad, etapa pendiente, ausencia de zarpe ficticio, compatibilidad legacy, audit/outbox, reutilización pool, elegibilidad, aviso dirigido, flag, scope, rutas/DTO Web, semáforo, invalidación, blobs y suite prebuild. No equivalen a compilación ni pruebas de comportamiento del backend.
- MSTest OperationsTransitionRulesTests y prueba catálogo Auth añadidas/actualizadas, no ejecutadas. Migraciones Config/Operations no aplicadas. No .NET/Docker en entorno, git ls-remote a GitHub falla DNS (Could not resolve host: github.com, exit 128). Se consultó estado combinado y workflows PR por HEAD de Operations/Config/Auth/Web: listas vacías; no hay evidencia de CI satisfactorio (la herramienta solo devuelve runs de PR). No existe acción de despacho de workflow accesible en conector; no se abrió PR incompleto. Build completo, lint, typecheck completo, PostgreSQL, Redis/SignalR, seguridad y E19–E21/E23/E35 pendientes. No se certifica compilación.

### Criterios pendientes y salida

F5 parcial: aprobación real de plantillas por equipo/modo, permisos de administración Config/validación de metadata e aislamiento por empresa; modelo de tramo F1/F7, fuentes confirmadas F2/F3/F4, historial de acceso, alcance de pendientes comerciales, definición de responsable por requisito, salida posterior a transferencia, política de excepciones y reapertura, automatización solo tras autorización, pruebas transaccionales simultáneas/duplicados, pool elegible y vacío, fallos Auth/Redis, notificaciones y revocación, migraciones y UI. No activar OperationsTransitions:Enabled. No se inició F6 por dependencias F0/F1/F3 aún parciales; preparar homologación documental y credenciales autorizadas en su fase, sin afirmar integración. F0–F5 parciales, F6–F10 pendientes; ningún merge ni despliegue. Producción no autorizada.


## FASE 6 — ejecución parcial (2026-11-28)

Contrato maestro reabierto: DHOLE_Operations_Coordinacion_Origen_Codex(1).md, 738 líneas, 73853 bytes, SHA-256 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3. Se cotejó la sección 6.1–6.5, criterios de salida y E22–E26. F0–F5 permanecen parciales. Se implementan tareas independientes; no se considera una homologación ni se habilita un proveedor.

### Commits F6

Todos en feature/operations-origin-workflow.

| Repo | SHA | Cambio |
|---|---|---|
| Operations | 0741a81fb77fc72c1a17b17b5cccb76d060273ab | Observación canónica, correlación y conciliación de datos |
| Operations | 522778a029fcbe67fa9a2018da44533757402fbf | HMM y catálogo explícito de candidatos |
| Operations | f47135b269d496f3173bb1ca2338ce504064ac7e | Separación del mapeo FCL de producto LCL no verificado |
| Operations | ed2b8ff359c750ce0ee8f934346da1fd58a1d5f7 | Decisión acotada de reintento |
| Operations | 2e1a2b484041d990a51e66065f6f0355b50e63b8 | Gate de conexión, capacidad y cuenta |
| Operations | 5b727e5c7c6c4a523fdecdbb567df51caed60516 | MSTest de observaciones y retry |
| Operations | b0c0da1304f58ccbd2f136b690adac253db1e9e9 | GET de cobertura y estado por expediente |
| Operations | b7c2788d6dad180d541653c964a9889b677d2c72 | Distingue transporte desconocido y no aplicable, conserva permisos |
| Operations | 1875d89e1fdd851030657870d8b87ee09bc45f62 | Correlación por sentido de escala, metadatos de fuente y recepción |
| Operations | e7916ce5745e7d3ccc1ebeff490931ccda63ed6b | Pruebas de sentido y trazabilidad |
| Web | 5a7a65dfe45d22abbbf45a2602a41afa9e102da9 | DTO y cliente REST de estado |
| Web | c8a0c6cff0588034bfd342952ee3b0e25c769af4 | Helper de presentación fail-closed |
| Web | d7f2fc43e7d604219320edcae0a5049898f95992 | Indicador en vista existente con componentes DH |
| Web | add4c4e71069dc08b403f563124a6e5bf68d1380 | Cinco pruebas de comportamiento Node |
| Web | fcdfb3cff4b2bf0fd30e771f01c608410fba1e31 | Inclusión en suite UX prebuild |

HEADs verificados mediante compare contra develop: Operations e7916ce5745e7d3ccc1ebeff490931ccda63ed6b (51 ahead/0 behind), Web fcdfb3cff4b2bf0fd30e771f01c608410fba1e31 (24/0), Auth cd6ed7bd0f305f58ea302317c12e993af7756925 (6/0), Config 38e10f49f4b7db22a92115d8a865e22f2009f044 (3/0), Storage 89c66a5e68960944edee527215f8d6bc3bb55543 (5/0), Pricing bc2d3adecba6d2ea4dfe7d59b8cf6bb4f3fc46cf (3/0), System e6091d15d7257878927e965845a542f1b1e5fcc9 antes de este registro (6/0). 15 commits funcionales y pruebas más este registro; 99 acumulados tras guardarlo. Sin PR/merges/despliegue.

### Inventario documental de candidatos (consulta pública 2026-11-28)

Fuentes oficiales base:
- DCSA, adopción declarada por miembros: https://dcsa.org/about-us/members
- DCSA, alcance de conformidad y distinción de versiones: https://dcsa.org/standard-conformance
- DCSA, Track & Trace: https://dcsa.org/standards/track-and-trace ; guía 2.2 https://reference.dcsa.org/content/standards/guidelines/implementation-guides/implementing-track-and-trace (resultado indexado, apertura directa devolvió 403); DCSA distingue también 3.0.0 publicada recientemente. No tratar 2.2 y 3.0 como mismo contrato.
- Catálogos oficiales de códigos de evento: https://models.dcsa.org/2024Q4/EARoot/EA5/EA2/EA6/EA7/EA1/EA1/EA2575.htm y https://models.dcsa.org/2024Q4/EARoot/EA5/EA2/EA6/EA7/EA1/EA1/EA2640.htm . ACT/EST/PLN y DEPA/ARRI informan el modelo canónico, no certifican una API de naviera.

TNT = Track & Trace; CS = Commercial Schedules; OVS = Operational Vessel Schedules; BL = Bill of Lading. La columna de adopción resume la publicación DCSA, no acceso concedido a DHOLE ni cobertura de campos efectiva. Beta no equivale a producción. Todo candidato está DESHABILITADO en esta entrega. Para todos: acceso solicitado/concedido no acreditado; cuenta, scopes y credenciales no verificados; sandbox/producción no autorizados; no llamadas, contratos por proveedor ni pruebas reales. Salvo los datos de documentación pública explícitos debajo, endpoint/base URL, auth específica, cuotas, callbacks, filtros y OpenAPI completo quedan pendientes de obtener/verificar. No se registran secretos.

| Naviera | Producto/versión públicamente descritos | Portal / evidencia pública y limitaciones | Estado DHOLE |
|---|---|---|---|
| MAERSK FCL | TNT 2.2; Booking 2 beta; OVS 3 beta; BL 2 según DCSA | https://developer.maersk.com/api-catalogue/Track%20and%20Trace%20Plus/Learn-more ; https://developer.maersk.com/support/faqs ; https://developer.maersk.com/api-catalogue/ocean-commercial-schedules/Learn-more . Portal describe REST/EDI/webhook, productos OAuth2 client credentials según FAQ; falta producto exacto, OpenAPI, sandbox, cuota y permiso de cuenta. | Pendiente |
| MAERSK LCL | Producto LCL Booking separado | https://developer.maersk.com/api-catalogue/lcl-booking/Learn-more ; no inferir TNT FCL, acceso a HBL, lectura de consolidado o permiso de escritura a partir de ficha comercial. | Pendiente |
| MSC | TNT 1.2/2.2, OVS 3, CS 1 según DCSA | https://www.msc.com/en/newsroom/stories/customer-testimonial-how-mscs-track-and-trace-api-improve-shipment-visibility ; documentación específica de suscripción/alta pendiente de validación contractual. | Pendiente |
| CMA_CGM | TNT 2.1/2.2, OVS 3, CS 1, BL 2 según DCSA | https://api-portal.cma-cgm.com/products/visibility describe GET /events; API key pública y OAuth2 privado según relación comercial; indica limitaciones en eventos shipment y suscripciones. No inferir acceso privado. | Pendiente |
| HAPAG_LLOYD | TNT 2.2, OVS 3; CS 1 beta, BL 3 beta según DCSA | https://api-portal.hlag.com/ (enlazado por DCSA); contrato detallado y credenciales pendientes. | Pendiente |
| ONE | TNT 2.2, OVS 3, CS 1, Booking 2 beta, BL 3 (ISS) según DCSA | https://www.one-line.com/all-digital-solutions/one-developer-portal/api-and-edi-catalog/track-trace ; documentación indexada indica GET /v2/events, filtros booking/BL/equipo y recomendación 60 llamadas/min, no cuota contratada; apertura directa 403. | Pendiente |
| EVERGREEN | TNT 2.2, OVS 3, CS 1, BL 3 beta según DCSA | https://www.evergreen-line.com/ (portal enlazado por DCSA); especificación/autenticación y alcance contractual pendientes. | Pendiente |
| HMM | TNT 2.2, Booking 2, BL 3 según DCSA | https://apiportal.hmm21.com/ (enlazado por DCSA); falta acceso y contrato específico. Se incorpora código candidato HMM al registro existente. | Pendiente |
| YANG_MING | TNT 2.2, OVS 3, BL 3 beta según DCSA | https://e-solution.yangming.com/e-service/EDI/EDI_Request.aspx?FormType=API ofrece solicitud de API TNT 2.2. No se realizó solicitud externa. | Pendiente |
| ZIM | TNT 2.2, OVS 3 según DCSA | https://api.zim.com/ (enlazado por DCSA); contrato específico pendiente. | Pendiente |
| PIL | TNT 2.2 según DCSA | https://api.pilship.com/?productId=91 muestra Swagger y ruta GET /tnt/v2/events. No se llamó endpoint ni se verificó el contrato completo. | Pendiente |
| COSCO | Plataforma propia de cargo tracking; versión DCSA no acreditada | https://elines.coscoshipping.com/ ; no se supone equivalencia DCSA. | Pendiente |
| OOCL | Candidato existente; versión DCSA y producto de API no acreditados | No se obtuvo contrato oficial de API suficiente para adaptador. | Pendiente |

Total: 12 códigos candidatos FCL y un alcance LCL exclusivamente MAERSK. No se ha acreditado homologación DHOLE de ninguno. El catálogo de candidatos no es un catálogo de navieras SRM ni prueba de cobertura. No se implementó adaptador específico por proveedor: falta la revisión completa de OpenAPI, auth, sandbox y autorización, conforme a 6.1. El núcleo común usa conceptos DCSA, no URLs ni credenciales inventadas.

### Implementación y límites

- Reutiliza OperationsCarrierConnection, OperationsCarrierCapability, registro de candidatos y scopes existentes; no crea otro microservicio ni nueva librería. No modifica Config, Gateway, Pricing, Storage, Auth, AuditLogs ni Notifications en F6. No registra/activa conexiones de terceros ni invoca APIs externas.
- OperationsCarrierObservation: contrato canónico interno de observación y vínculo por empresa, conexión, SRM provider, carrier, producto/versión, booking, transport call, ubicación, sentido DEPARTURE/ARRIVAL, equipo si está disponible, CaseId y LegId. Exige estado ACTIVE/VERIFIED con evidencia y fechas del registro, además de coincidencia exacta del producto/versión y cuenta. La autenticación real del adaptador debe comprobarse externamente; esos flags no constituyen una prueba de autenticidad. Rechaza cero/múltiples coincidencias, incluyendo booking común o equipo histórico; no realiza fan-out automático. Requiere identificador estable de tramo aún no persistido por F1/F7. Maersk LCL permanece producto separado y no pasa por mapeo FCL. No integra Aéreo ni transportistas terrestres de Estados Unidos.
- Mapeo inicial de seis campos canónicos de fecha/instante: salida y llegada, cada una planificada, estimada y real, mediante TRANSPORT/VESSEL, DEPA/ARRI y PLN/EST/ACT. Rechaza ACT futuro más allá de una tolerancia técnica provisional de cinco minutos y eventos creados en futuro. No transforma LOAD/STUF en salida ni un ETD vencido en ACT. Conserva IDs, producto, versión, timestamp del evento/creación/recepción y huella SHA-256, con fechas UTC en candidato. No analiza payload bruto ni sustituye reglas de clasificación por proveedor. El método devuelve propuesta; no modifica OpeningDataJson, OriginProgress, Pricing o transiciones.
- Reconcile separa DUPLICATE, EVENT_ID_CONFLICT, IGNORE_EMPTY, UNCHANGED, REVIEW_REQUIRED, HISTORICAL_ONLY, PROPOSE_UPDATE. No borra datos válidos ni reemplaza manual confirmado. La clave combina empresa/conexión/producto/versión/event ID; huella normalizada para detectar conflicto. Persistencia/índices de Inbox y política de dedup interversión, correcciones/withdrawals, historial y reconciliación humana siguen pendientes; esta lógica sola no garantiza idempotencia durable.
- OperationsCarrierRetryPolicy: decisión pura de retry para lecturas fallidas, 401/403 requieren revisión y no reintento, 404/422 revisión, fallos transitorios/408/429/5xx con backoff exponencial y jitter, máximo cinco intentos y respeta Retry-After posterior. Cifras 30 s base / cinco intentos son defaults técnicos provisionales, no cuotas de proveedor. Todavía no existe ejecutor, almacenamiento de intentos, rate limiter por cuenta, scheduler ni webhook autenticado. No altera el último dato exitoso.
- GET /api/operations/carrier-integration-coverage con scope carrier.connection.read y empresa concreta: lista candidatos y marca registro existente REVIEW_REQUIRED, o NOT_CONFIGURED. No expone detalles de conexión ajena ni secretos. enabled=false y lastSuccessfulSyncAt=null explícitos. GET /api/operations/cases/{id}/origin/carrier-sync-status con origin.read, acceso al IDTRA y filtro departamental; clasificación FCL/LCL marítima sin configurar, multimodal/desconocida en revisión, transporte fuera de alcance cuando identificado. No inferir carrier desde nombre o convertir catálogo ID a SRM ID; vínculo pendiente. manualWorkflowUnchanged=true no concede permiso de editar. Ambas rutas solo lectura, no-store, no llaman a naviera ni cambian contratos legacy. No se emite un evento de negocio inexistente.
- Web reutiliza DhCard y DhBadge en OperationsCaseDetailView.vue, cliente REST y helper de presentación, guardas caseId/version/sequence, error explícito sin indicador verde ni timestamp ficticio. Conserva flujo manual y hook realtime existente de expediente. No crea componentes DH ni cambia sistema visual. No hay sync manual, alertas de ETA/buque, resolución de conflictos o estado real de sincronización. Falta i18n/temas/responsive y pruebas de Vue.
- No hay migraciones F6; persistencia de eventos/observaciones y Outbox/Inbox debe coordinarse con modelo de tramos F7 y F8. No se simula entrega SignalR/Redis ni notificación a cliente. No se añaden grants. Versiones base Operations 0.39.3, Web 1.146.5, System/global 1.146.5; cambios MINOR previstos, versiones definitivas/CHANGELOG/manifiesto F9, no publicados.

### Validación

- Node v22.16.0: node --experimental-strip-types --test tests/operationsCarrierStatusPresentation.test.mjs -> 5 passed, 0 failed, 0 skipped. Copias locales verificadas byte por byte con git hash-object contra blobs GitHub: helper 18dc88be7422a0722e6b88f576151801e4e5dd63, test 30ec5b495faebb8e735c42f68f6f2de9304e4942. Casos: no éxito ficticio, caso/versión incorrectos, error de consulta, clasificación ambigua/no aplicable, estado inesperado. Se integra a test:operations:ux del prebuild.
- 27/27 comprobaciones estáticas en diez archivos remotos, más 3/3 comprobaciones posteriores de sentido de escala, metadatos de fuente y test correspondiente: 30/30. No equivalen a compilación ni ejecución de backend.
- Seis métodos MSTest escritos para registro no autorizado, alcance FCL/LCL, correlación negativa, fechas/sentido, duplicados/conciliación y reintentos. No ejecutados. No se efectuó homologación ni prueba contractual por proveedor, servidor simulado, ni prueba E22–E26 completa.
- Entorno: Node 22.16.0, tsc 5.8.3, git disponibles; dotnet/docker/psql no disponibles. git ls-remote falla DNS github.com (exit 128). Consulta CI por HEAD de Operations/Web: cero workflows PR y cero estados combinados devueltos; no evidencia CI aprobada; wrapper limitado a runs de PR. Build .NET/Web, tests de integración, TypeScript completo/lint, PostgreSQL, Redis/SignalR y staging siguen pendientes.

### Criterios pendientes / salida

F6 parcial: OpenAPI y adaptadores específicos homologados, piloto Maersk FCL y Maersk LCL independiente, autenticación segura/cuenta, vínculos persistidos por tramo/equipo, evidencias con timestamp explícito y parser versionado, durable Inbox/Outbox y deduplicación interversión, programación y límites por proveedor, webhooks verificados, resolución de conflictos y UI de fuentes, documentos y demás campos, eventos/notificaciones reales, pruebas contractuales simuladas y reales autorizadas, E22–E26. Ningún proveedor activo, ninguna escritura ni consulta a producción. F7–F10 continúan pendientes, no están habilitadas para integración por dependencias; continuar trabajo independiente según orden del responsable. No PR, merge, despliegue ni afirmación de compilación.


## FASE 7 — ejecución parcial (2026-11-28)

Contrato maestro reabierto desde el adjunto DHOLE_Operations_Coordinacion_Origen_Codex(1).md, 738 líneas, 73853 bytes, SHA-256 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3. Se cotejó 7.1–7.4 y E27–E29/E31–E35. F0–F6 siguen parciales; trabajo independiente conforme a orden expresa, sin habilitar integración.

### Commits F7

Rama feature/operations-origin-workflow.

| Repo | SHA | Cambio |
|---|---|---|
| Config | 01e6501b2b147cafd1d4c9cd47c543bec4ecae26 | Resolver de ubicaciones por IDs activos de catálogo |
| Config | b3d68c78c9546bdb53ccf3c8c8d2084f204c6ba2 | Mapeo de ruta Config |
| Operations | 8e99229958e22a52fe1418c4d46f498ffb683bb2 | Modelo de tramo estable |
| Operations | 9d134e8bc4350856c0dfbc3280765a3ac80ab6cb | Política de continuidad, países y responsabilidades |
| Operations | 8681f45e10d2537c8b21017777f8c13c2a07988c | EF y FK compuestas por mismo IDTRA |
| Operations | eee3057be90fef43069f3ceb4ffef2242aaa6cb0 | Migración de tramos aditiva |
| Auth | 48f04777e61dcafdea176ccb311316894714962d | Scopes itinerary.configure, transit.update y destination.us |
| Auth | bcfb5925c33e33690c4ce0cc125cb410bf57b4e9 | Prueba de catálogo 49 scopes |
| Operations | 8baa480929ff553702bfceb171c50ed212a34dcb | Cliente Config de ubicaciones |
| Operations | 24c84f9601881ba1998b7fb78794f7fb5bc1f354 | API borrador y proyección autorizada |
| Operations | ae3d56ddf68b18c59a0cacf17fc48c815d117985 | Actualización parcial de estimaciones |
| Operations | 55ec60db3f556c65d501c5faa4937fbe1bba8cdc | Registro DI y rutas |
| Operations | da062fcf5084a3e65fef5d251e1b990cc9ff7a6d | Flag explícitamente false |
| Operations | 3f2235cd18bd7c1720341851eacaf459bc2f52b3 | Fuente y offset de fechas por campo |
| Operations | 03fe9ae70c316b848f12a4526b6df8febcf51338 | Amplía migración aún no aplicada para offsets y fuentes |
| Operations | ec5cde7caeed70b7fe2aba917118ee4fdb7eb997 | Mapeo EF de fuentes |
| Operations | bb3fe3157d1cf69fd15c70d54b5835060b77b727 | Autorización de edición y preservación de offsets |
| Web | 1c237e46225322b3b3d4542758dd52d1d53849d4 | DTO y cliente de itinerario/estimaciones |
| Web | 318cb403e97c8da6cf90b12d6b8d3ec7e7d5ab6f | Helper de presentación y patch parcial |
| Web | 43c10f5dc4ac9d8b8934acc715114504aa217a84 | Vista de Tránsito y preview Destino con DH |
| Web | 6da5c27fc8fc318e57cebc300c9b1133ea5b58e1 | Corrige firma de countryLabel y no convierte duración desconocida a cero |
| Operations | 3349bd1cb36be5937b2fec3c952daa25e1ad66aa | MSTest de topología, alcance país y estado por tramo |
| Config | eb94ef57d948607173edf8bb15162bf900887525 | MSTest de metadata de ubicación |
| Web | 70127c0d0445647ecfcd5a1807340817f7b7dccb | Seis pruebas Node de comportamiento |
| Web | 69319e31c4a49558a7fb806d2aaf5a03bf32ab56 | Integra pruebas en suite UX prebuild |
| Config | 16a2770932d049d9d6437758b758494702dfa2a3 | Catálogo y perfiles inactivos PA entrada, PA final, CR final |
| Config | e6e3b2874eb476224a671d743618e0b8208c6dfc | Resolver perfiles por país/acción/tipo y aprobación |
| Config | 9ceea88a20001634179d166ecd9738bc94ffd523 | Mapea resolver de perfiles |
| Operations | 3dfe2c09ca3f9c887ee3f7c49f8b0ae79865f7bd | Cliente de perfiles de destino autorizados |
| Operations | 3240701d1c16039aac5a959d9a6d85cc0ef02516 | Adjunta metadata de Config tras autorización del recurso |
| Web | 686712c2219a3be0d867b66a21e60208139b5b39 | DTO de perfiles y estados de configuración |
| Web | 0e3d8c329403a004b2c651da1f640be400e29fd6 | Presentación de metadata de perfil sin inventar formulario |
| Config | 36c9215bdfe8ec1b8022c1e4af67275a03bdfa19 | MSTest de aprobación, conflictos, país desconocido |

HEADs comprobados vs develop: Operations 3240701d1c16039aac5a959d9a6d85cc0ef02516 (67 ahead/0 behind), Config 36c9215bdfe8ec1b8022c1e4af67275a03bdfa19 (10/0), Auth bcfb5925c33e33690c4ce0cc125cb410bf57b4e9 (8/0), Web 0e3d8c329403a004b2c651da1f640be400e29fd6 (32/0), Storage 89c66a5e68960944edee527215f8d6bc3bb55543 (5/0), Pricing bc2d3adecba6d2ea4dfe7d59b8cf6bb4f3fc46cf (3/0), System 4b13d7e17fbed5d8217d366bb66f1e8fdb7d44b2 (7/0 antes de este registro). 33 commits funcionales/pruebas más registro; 133 acumulados tras guardar. Se verificaron develop/master de cuatro repos modificados contra bases conocidas; no merges ni cambios protegidos.

### Diseño, contratos y decisiones

- OperationsItineraryLeg representa ID estable UUID, secuencia única por IDTRA, transporte, IDs y etiquetas de origen/destino verificadas, códigos de país de metadata Config, stage de Tránsito, stage opcional de Destino, responsabilidad NONE/ENTRY_TRANSFER/FINAL, servicio local opcional, estado DRAFT, proveedor SRM preparado pero no vinculado, seis fechas, fuentes y offset de estimaciones, actor, timestamp y versión. Migración Operations 202611280007_OperationsItineraryLegs crea tabla e índices, FK compuestas (id, case_id) a etapas y servicios para no aceptar referencias de otro IDTRA; no borra ni backfillea datos antiguos. Se mantiene restricción legacy única (CaseId, DepartmentCode), evitando romper pools/otras rutas; por ello varios tramos pueden compartir una misma etapa TRANSITO; asignación/estado/checklist por tramo definitivo, etapas repetibles e historial de equipo pendientes. Migraciones no aplicadas. Los FKs Restrict afectan eliminación de casos/etapas/servicios con tramos; revisar política y pruebas antes de activar.
- Config resuelve por IDs explícitos activos de pol/poe/pod, metadata countryCode/terminalType, no por nombre de ciudad. País es código de dos letras de metadata activa de ubicación; falta contrastar catálogo completo de países/ISO y equivalencias de IDs que representen el mismo puerto (continuidad inicial exige mismo ID exacto). El cliente Config usa cliente existente sin redirecciones, JWT del actor, límites 41 IDs/20 tramos, comprobación de respuesta completa, falla cerrada. Conserva anchors pol/poe/pod cuando existen IDs GUID; datos históricos sin ID no se reconstruyen automáticamente. No cambia modalidad comercial ni reintroduce opción multimodal de apertura.
- POST /api/operations/cases/{id}/itinerary/draft requiere operations.itinerary.configure, case.update, case.read y edición efectiva de cada etapa remitida, scopes de Tránsito y Destino/país correspondientes. Valida continuidad, primer/último país, modalidad y tipo terminal, responsabilidad local explícita, ENTRY_TRANSFER solo antes del final con servicio existente sin revisión pendiente, mismo caso y sin doble uso del servicio en el borrador. No se prueba que cualquier servicio escogido sea semánticamente el de transferencia; falta mapeo de categorías y aprobación de alcance. No crea etapas ni asignaciones. Falla si no existen etapas correspondientes. Transacción Serializable, lock por IDTRA, versión esperada al crear, replay del mismo requestId/actor/topología devuelve IDs existentes si sigue autorizado, sin reemplazar ni generar más tramos; replay no compara versión original ni es un recibo inmutable independiente, pendiente fortalecer. Las revisiones posteriores de itinerario requieren comando y política aprobados. No se crean IDTRA ni costos ni copias de documentos ni se modifican QUO o estados comerciales. Se conserva autor y auditoría/outbox.
- GET /api/operations/cases/{id}/itinerary exige acceso al caso y filtro departamental efectivo; proyección Tránsito incluye solo legs con etapa TRANSITO visible y scope transit.read o legacy transit.manage; destino exige action destination.read más alcance explícito PA/CR/US o all y etapa de país visible (PA PANAMA; CR COSTA_RICA; resto DESTINO_{ISO}, convención candidata que no crea etapas automáticamente). Los usuarios legacy de país no obtienen nuevo scope automáticamente. La proyección destino no incluye datos de otro país, ruta anterior, importes, proveedor ni tareas ajenas; los metadatos de perfiles se consultan solo después de filtrar las secciones. No se amplía el contrato legacy /workspace ni se certifica remediación de sus fugas preexistentes. Falta probar revocación concurrente y acceso histórico. No se usa un wildcard de permiso implícito; para otros países de momento solo alcance all explícito + etapa visible, se requiere diseño de grants parametrizados para delegación país específica.
- POST /api/operations/cases/{id}/itinerary/{legId}/estimates requiere transit.read/update, case.read y etapa asignada activa; versiones caso/tramo, transacción Serializable. Solo modifica ETD/ETA expresamente enviados, timestamps con offset explícito, conserva UTC y offset original por campo, fuente MANUAL y auditoría antes/después; rechaza vacío, fecha sin offset, ETA anterior a ETD. No confirma ni muta salida/llegada real ni completa tramo/caso. Indicador de estado global puro Summarize no altera OperationsCase.Status ni dashboards; falta conectarlo a proyección de estado aprobado. No hay comando de confirmación ACT por tramo todavía. Reutiliza cálculo de F3.
- Config migración 202611280008_OperationsDestinationProfiles: catálogo operations-destination-profiles; PA_ENTRY_DRAFT (propuesta descarga/documentación tránsito/liberación/transporte terrestre/marchamo/salida), PA_FINAL_DRAFT y CR_FINAL_DRAFT vacíos hasta inventario/paridad. Todos inactivos y approved=false. No se declaran obligaciones aduaneras. Resolver de metadata activa por país/tipo con scopes action+country, versión y aprobación explícita; faltante PENDING_APPROVAL, empate CONFIGURATION_CONFLICT, fallo de Config CONFIG_UNAVAILABLE. Metadatos aprobados son códigos de campos en modo consulta, no formularios, datos de cliente ni política de transferencia. Catálogo permite nuevos países sin página específica, pero no hay etapa/grants/configuración de ejecución creados para ellos. Gobierno de CRUD genérico y aprobación formal de perfiles sigue pendiente. Sin cambios de infraestructura ni activación.
- Web modifica OperationsCaseDetailView.vue, conserva tabs legacy Panamá/Costa Rica y agrega Destino · itinerario solo si existe sección autorizada en respuesta vigente y flag habilitado. Es preview, no consolidación definitiva de seis pestañas. Tránsito muestra fechas separadas y permite estimaciones con DhInput de texto ISO con offset explícito, DhButton, DhCard, DhBadge y DhTabs existentes. Helper de payload parcial, guardas caseId/caseVersion/legVersion, invalidación de borrador local ante realtime. El resto de la vista sigue flujo legacy. No se crean nuevos componentes DH. No se completaron constructor de itinerario Web, asociación de documentos/costos/hitos y tareas por tramo, autoguardado, i18n, responsive y temas, ni formularios país existentes consolidados. Pendiente probar interacción entre edición de tramo y otras ediciones del workspace y recuperación localizada; no afirmar que no existe recarga.
- Evento operations.itinerary.changed.v1 con caseId/version, auditoría y Outbox en mismo SaveChanges/tx. Reutiliza consumidor Redis/Inbox/SignalR y hook actuales; no envía datos de países/fechas por broadcast ni notificaciones de cliente. No se ha verificado procesamiento, entrega ni revocación realtime. LegId sirve como identidad para contratos F6; no se conecta un adaptador ni se persisten vínculos transport call/equipment, eventos DCSA, evidencia documental o costos nuevos en esta fase.
- Feature flag OperationsItinerary:Enabled=false explícito; no activar. No se cambia Pricing, Storage, Notifications, Gateway ni AuditLogs en F7. Auth agrega 3 scopes sin grants/roles automáticos; 49 scopes previstos en catálogo. Versiones base Operations 0.39.3, Config 1.12.0, Auth 1.24.0, Web/System/global 1.146.5. Cambios MINOR previstos; consolidación SemVer, CHANGELOG, manifiesto y metadata F9 del release único, sin publicar. No se altera versión de componentes no modificados.

### Validación

- Node v22.16.0: node --experimental-strip-types --test tests/operationsItineraryPresentation.test.mjs -> 6 pass, 0 fail, 0 skipped. Copias byte-idénticas comprobadas con git hash-object contra GitHub: helper 61bf37559b1c294dda6599fa8f88966aec18697f; test ac646f154333d7ed338e61677ee925c745c6e6e5. Casos: rechazo de IDTRA/revisión/flag obsoletos; orden y separación de secciones autorizadas; offset local en cambios de día; actualización ETA parcial; rechazo de vacío/zona ausente/incoherencia; versión de tramo y autorización de edición. No equivale a pruebas de API, autorización efectiva, Vue o PostgreSQL.
- tsc 5.8.3 --strict --noEmit --target ES2022 --module esnext --moduleResolution bundler src/modules/operations/utils/itineraryPresentation.ts -> exit 0 con copia de declaraciones DTO reales (extracto aislado, no typecheck completo). Pruebas Node agregadas a test:operations:ux del prebuild, no ejecutado prebuild completo.
- 35/35 verificaciones estáticas automatizadas sobre 18 archivos remotos: modelo/orden, FK mismo caso, migración sin backfill, fechas/offset/fuente, continuidad/país, responsabilidad, alcance, catálogo, cliente, flags, permisos/anchors/servicios/replay/transacción/auditoría, no mutación de estado, estimaciones, perfiles inactivos/conflictos/alcance, rutas/scopes, DTO, UI DH/legacy, invalidación, hashes/suite. No equivalen a compilación.
- MSTest Operations (5 métodos), Config (3 métodos entre metadata y perfiles), Auth catálogo actualizada; escritos, sin ejecutar. Entorno verificado Node 22.16.0, tsc 5.8.3, dotnet/docker no disponibles; git ls-remote https://github.com/CustomCodeCR/DholeOperationsService.git HEAD -> fatal: unable to access ... Could not resolve host: github.com. No checkout completo, restore/build/test .NET, build/lint/TypeScript completo, migraciones, integración ni staging. Consulta CI por los cuatro HEADs: 0 workflows PR y 0 estados combinados devueltos, no evidencia de aprobación (wrapper limitado). No se abre PR incompleto.

### Criterios pendientes y salida

F7 parcial: aprobar catálogo y plantillas definitivas, inventario/paridad de pantallas PA/CR, seis tabs finales, grants país parametrizados, etapas y responsabilidad/transferencia por tramo, origen/QUO y datos manuales heredados con procedencia, revisión de itinerario, asociación documental/costos/servicios con F2/F4, integración de observaciones DCSA por legId, tareas/checklists/hitos, ACT, excepciones, estado global y dashboards, reglas de transición a siguientes equipos, migraciones y seguridad E2E. E27–E29 no ejecutadas como escenarios E2E; pruebas aisladas no son aceptación. F0–F7 parciales; F8–F10 no habilitadas para cierre por dependencias. No activar flags, no PR/merge/staging/master/producción. No se publica release reducido sin aprobación explícita.


## FASE 8 — ejecución parcial (2026-11-28)

Contrato maestro reabierto desde DHOLE_Operations_Coordinacion_Origen_Codex(1).md, 738 líneas, 73853 bytes, SHA-256 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3. Se cotejó F8 y escenarios E13/E15/E16/E21/E25/E31/E32/E35/E36. F0–F7 permanecen parciales, por lo que se realizan tareas independientes de endurecimiento sin certificar flujo completo.

### Commits F8

Rama feature/operations-origin-workflow.

| Repo | SHA | Cambio |
|---|---|---|
| Operations | c3e9c154c6e80ce78da7bc03691884a85f27f3eb | Registro local acotado de suscripciones |
| Operations | 8fad93ae9381c9720b603cc9e83e9965e14b9471 | Join autorizado y limpieza de desconexión |
| Operations | 7a18e81a001453789e2f91772a5fd7cfb02e515f | ACL al entregar e invalidación mínima |
| Operations | fd1878161aba9fc3ec7ba43447e2480c5685e304 | Cierre por expiración de autenticación y DI |
| Operations | 3d776cc64d14d76ceb4c985b067492b74571c41b | Proyección mínima y clave de cuarentena |
| Operations | c88fd48b4a5df2410a31531500ac81e4ba5032c5 | Recuperación, dedup durable y cuarentena |
| Operations | e18ca98a53b925daaedc7c339212825bde629e67 | Distingue huella de recibo legacy |
| Operations | cc35fe19ef978530960a5293f16013bb91aa168b | Versión de proyección sanitizada |
| Operations | 2d215a145f2576c68da545ad6dd34e8e80667d8e | Snapshot de suscripciones para revocación por equipo |
| Operations | 844e0a94c00d240e2248b63a2941007e7b964cb4 | Reevalúa ACL tras cambio de equipo y dashboard por empresa persistida |
| Web | abe7e74cee8f6b74007735de4473f32ec268e4e3 | Helper single-flight, coalescencia y dedup |
| Web | 8041db7c996a24095fe62f6fc82e87a2a06d46fe | Watchdog, reconexión, recuperación y evento de revocación |
| Web | 06512d72731bca3d0a305b0e99566b057aa357c9 | Workspace limpia acceso revocado, guarda versión y refresh discreto |
| Web | 0b81343c7c6b71b92660759a66547fca48a7b422 | Preserva notas locales en reconciliación y corrige handlers |
| Web | d1e62d78ee57282c1486d4d9459a4687b9febb8a | Drawer revocado y protección contra respuestas obsoletas |
| Web | 7e3b5003ae10112c6c3b794ccf9c32ba0531dedf | Actualiza comprobación estática existente del hook |
| Operations | f73bbd5f7769bda99e68a31cafd94f25e931c4a2 | Publicación Outbox por evento y métrica/backoff |
| Web | 3aa01b7ef3871ec545172fe93ca1c9210df20970 | Recupera invalidación en microtask de cierre |
| Web | ba4253e9d67f90cf97b2189e910b1b818f95104e | Seis pruebas Node |
| Operations | a3abf8d60a9dcf34e699b32bf65afbbc35a8ba2d | Cinco métodos MSTest proyección/registro |
| Web | 93bf32e96b6780d67af39d39ff25030cfc2387ce | Incorpora tests a suite UX prebuild |
| Operations | f230f0fb600620e088c6152ed2cea180f85ffcbb | Parser replay seguro y no-store |
| Operations | 3d52a82669932b037a94ce9df126d16bbbee99ae | Fallback Redis anterior y métricas tras commit |
| Web | c2a8ab1530f29b63a4a01722eac3bbf8292e7450 | Observa cambios de scopes y conserva acceso REST-only |

HEADs comprobados contra develop: Operations 3d52a82669932b037a94ce9df126d16bbbee99ae (81 ahead/0 behind), Web c2a8ab1530f29b63a4a01722eac3bbf8292e7450 (42/0), Auth bcfb5925c33e33690c4ce0cc125cb410bf57b4e9 (8/0), Config 36c9215bdfe8ec1b8022c1e4af67275a03bdfa19 (10/0), Storage 89c66a5e68960944edee527215f8d6bc3bb55543 (5/0), Pricing bc2d3adecba6d2ea4dfe7d59b8cf6bb4f3fc46cf (3/0), System 2884ce22c1dde9d66c2726e6410ff6fbe8bcb52e antes de este registro (8/0). 24 commits funcionales/pruebas más este registro; 158 acumulados tras guardarlo. Develop/master Operations y Web coinciden con baseline; sin merges ni despliegues.

### Implementación, decisiones y límites

- Hallazgos: JoinCase autorizaba solo al ingresar, relay enviaba a grupo que podía quedar obsoleto tras transferencia; hub no cerraba por expiración; mensajes realtime malformados retenidos indefinidamente; Inbox no recuperaba PEL de otra identidad ni serializaba recepción simultánea; Outbox confirmaba lote completo y bloqueaba resto al primer error; Web no detectaba socket silenciosamente muerto y cada invalidación lanzaba otra lectura concurrente.
- OperationsRealtimeSubscriptions registra casos por conexión local, límite 32, remove por identidad de snapshot (evita retirar un registro reemplazado), LeaveCase y OnDisconnected limpian; conserva contrato JoinCase/LeaveCase. El relay de cada réplica reevalúa scope realtime.read y CanReadAsync de la base vigente antes de enviar, usando Clients.Client, nunca el grupo de caso obsoleto. Si denegado elimina la suscripción y emite operationsAccessRevoked sin IDs ni payload. En cambios de equipo reevalúa todas las suscripciones locales y no envía información de casos ajenos; dashboard obtiene empresa de caso/equipo persistido y emite invalidación sin datos. Case live event conserva eventId/caseId y usa eventName genérico operations.changed (decisión de minimización: no exponer naturaleza de costos o documentos; comprobar consumidores externos antes de integrar). Dashboard mantiene grupos por empresa/admin, no autorización por conexión para cada invalidación genérica; REST vuelve a aplicar ACL. CloseOnAuthenticationExpiration=true limita vigencia al JWT. Cambios efectivos de membresía se consultan por DB; revocación inmediata de usuario/roles/scopes en Auth con JWT todavía vigente requiere mecanismo de revocación existente, no implementado. Existe ventana entre verificación y envío; no se certifica ausencia de carrera. El registro local supone que cada réplica recibe Redis Pub/Sub; probar topología real, backplane, despliegue coordinado y carga. Límite por conexión no es límite global; team events pueden consultar muchas suscripciones; falta carga y optimización.
- Envelope de invalidación limita payload a 262144 caracteres, tipo operations.* hasta 150, exige caseId o teamId GUID no vacío, retiene versión cuando numérica positiva, huella SHA-256 del original. Persistencia del Inbox realtime nuevo guarda projectionVersion=1, IDs, versión y fingerprint, no datos comerciales completos; recibos legacy conservados, se reconoce huella de formato nuevo y se calcula hash del legacy. No cambia contratos de negocio Pricing, Notifications, AuditLogs ni aceptación. No se inventa correlationId/causationId de eventos antiguos; falta enriquecer y validar schema/correlación en todos los productores. Pub/Sub interno recibe metadata mínima y Web recibe solo invalidación. REST /api/operations/realtime/events conserva estructura y eventName históricos, añade parser seguro y no-store; sigue filtrando ACL tras límite inicial, no garantiza cursor/paginación completa ni minimización semántica de todos los tipos legacy. Snapshot REST es autoridad, replay cursor mejorado pendiente.
- Inbox realtime: XAUTOCLAIM con idle 60 s, cursor y lote 25, pending/fresh lotes 50, dedup de entrada y por EventId persistido. Redis 6.2+; se cotejó StackExchange.Redis 2.8.37 declarado en Infrastructure y documentación de StreamAutoClaimAsync/NextStartId/ClaimedEntries (https://redis.io/docs/latest/develop/use-cases/streaming/dotnet/ y https://docs.dndocs.com/n/StackExchange.Redis/2.8.37/api/StackExchange.Redis.IDatabaseAsync.html). Fallback explícito ante unknown command conserva recuperación de consumidor estable, no reclamación ajena. Lock advisory por ID en transacción ReadCommitted; ACK después de ProcessAsync y commit. Si EventId+tipo+huella idénticos, evita republicar; conflicto o envelope malformado va a Inbox con consumer operations-realtime-quarantine y GUID derivado de stream/entryId, reason y localizador, sin raw payload. ACK solo después del recibo durable. No borrar entrada del stream ni reconstruir payload; replay de cuarentena requiere procedimiento autorizado y retención del original; no hay consola DLQ ni alertas operativas conectadas. Pricing review result sigue su grupo independiente, no cambia consumidor comercial. Errores de procesamiento retienen entrada y aplican backoff/jitter 2–60 s nominales; reintentos transitorios no se descartan. Pub/Sub antes de commit preserva retry si falla publicar; posible duplicación tras caída entre publicar y commit; tampoco garantiza entrega a cliente conectado si API no estaba suscrita. REST en reconexión recupera snapshot. No afirmar exactly-once.
- Outbox: selecciona máximo 50 IDs pendientes ordenados por fecha/ID, consulta de backlog, transacción y advisory lock por EventId, reconsulta estado pendiente, publica y persiste recibo de forma independiente. Conserva formato de stream para Pricing, AuditLogs y Notifications; añade sourceService al envelope local. Un fallo se registra con RetryCount, tipo de excepción sin mensaje sensible, continúa otras filas, backoff de ciclo 5–60 s + jitter. Posibles eventos fuera de orden (consumidores deben controlar versiones); después de XADD antes de commit sigue posible duplicación. Fallo permanente de fila no se descarta; no hay retry schedule persistido por fila ni DLQ de eventos comerciales; si las primeras 50 fallan reiteradamente puede retrasar posteriores. No modificar retención/infra sin revisión. Transacción durante IO Redis y conteo de backlog necesitan prueba de carga. Métricas Meter: operations.outbox.published, failed, publish.age y pending; operations.realtime.inbox.processed, duplicates, quarantined, failures; contadores de commits después de persistir. No configurado exporter, alertas ni dashboard de observabilidad. No se añade migración.
- Web: helper realtimeReconciler acota 256 IDs por generación, agrupa bursts y ejecuta un refresh a la vez con trailing, prioridad revoked/recovery, espera creciente con jitter. Hook conserva JoinCase/JoinDashboard, recuperación REST en join, watchdog de 45 s sin frames y ping cada 15 s, rejoin al volver online/visible, protege callbacks por generación/socket, observa scopes locales; no intenta conectar a usuarios sin realtime.read para casos (REST sigue disponible). Revocación explícita invalida inmediatamente lecturas previas y limpia estado visible/refs de documentos, notas, costos, revisión e itinerario; drawer cierra y refresca lista. Case detail descarta revision inferior y usa load(true) para no mostrar loader de toda página mientras actualiza datos; conserva guardas de cambios no guardados, incluyendo nota. Drawer usa secuencia de lectura y versión. No sustituye componentes DH ni introduce estilos. Aún se recarga el workspace completo vía REST cuando no hay borrador, no paneles individuales; protección de todas las mutaciones en curso, refresh fallido mientras socket sigue vivo, temporizador de conciliación independiente, pruebas de Vue y browser, rendimiento y revocación real pendientes. Revocar el canal o el permiso real de caso no son equivalentes: el cliente observa scopes locales y hace revalidación REST, pero faltan pruebas reales.
- Versiones base Operations 0.39.3 y Web/System/global 1.146.5; bump final de release acumulado en F9 según 9.4, no publicado. No cambios nuevos en Pricing, Config, Auth, Storage, Notifications, Gateway, AuditLogs o CRM. No habilitar flags anteriores.

### Validación

- Node v22.16.0: node --experimental-strip-types --test tests/operationsRealtimeReconciler.test.mjs => 6 pass, 0 fail, 0 skipped. Archivos copiados al entorno y comprobados con git hash-object: helper 47a810b16b15cae8d0010b0f5dbb82f1b0dba251 y test 52c604702ad1124cfec212476eeda4cb2798754e coinciden exactamente con blobs remotos. Pruebas: dedup/coalescencia, single-flight/trailing, reconexión, prioridad revocación/dispose, recuperación de error, límite de memoria y jitter. tsc 5.8.3 --strict --noEmit --target ES2022 --module esnext src/modules/operations/utils/realtimeReconciler.ts => exit 0. Incluye suite UX prebuild; no se ejecutó suite completa ni prueba de componente.
- 32/32 verificaciones estáticas de 14 archivos remotos más 4/4 posteriores de observación de scopes, total 36/36. No sustituyen compilación ni pruebas reales de permisos, transporte o persistencia. Cinco métodos MSTest añadidos, no ejecutados.
- Entorno: dotnet/docker/psql/redis-server/redis-cli no disponibles; git ls-remote https://github.com/CustomCodeCR/DholeOperationsService.git HEAD => Could not resolve host: github.com, exit 128. No restore/build .NET, migraciones, runtime Redis, PostgreSQL, SignalR, E2E ni staging. Consultas de estado combinado/workflow PR para HEADs Operations/Web: listas vacías, no evidencia CI satisfactoria (conector limitado a runs PR); no se abrió PR incompleto.
- E25/E32/E35 no ejecutadas como escenarios E2E. No probaron entrega entre usuarios de equipos distintos, reinicio/caída Redis, mutaciones Pricing ni recuperación de alerta/transferencia. Las pruebas de helper son aisladas y no equivalen a esos escenarios. E01–E36 siguen pendientes como matriz de aceptación.

### Salida / bloqueos

F8 parcial; falta validar infraestructura y consumidores de negocio reales, correlación/causación de todos los envelopes, retry/DLQ/replay seguro comercial, revocación Auth y dashboard, reconciliación localizada, pruebas multi-sesión/multi-réplica/reinicio, observabilidad/exporters y carga; dependencias funcionales F0–F7 siguen parciales. F9 permite preparar inventario QA y versión candidata cuando se retome, pero no cerrar ni aprobar release sin remediaciones, alcance aceptado y CI real. F10 bloqueada por F9; ningún merge a develop/master ni despliegue de staging/producción, no autorizar producción ni modificar main.


## FASE 9 — ejecución parcial (2026-11-28)

Contrato reabierto: DHOLE_Operations_Coordinacion_Origen_Codex(1).md, 738 líneas, 73853 bytes, SHA-256 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3. F0–F8 parciales; se verificó el trabajo remoto F8 aunque el informe previo no lo reflejaba. Al iniciar F9, compare de las siete ramas contra develop mostró 158 commits acumulados y cero behind.

### Versionamiento candidato, no publicado

Release DH-20261128-OPERATIONS-ORIGIN, global 1.146.5 → 1.147.0. Rama feature/operations-origin-workflow.

| Repositorio | Base develop | Master verificado | Candidato | SHA último de metadatos |
|---|---|---|---|---|
| Operations | 0.39.3 | 0.17.0 | 0.40.0 | b54483784e008fff0a98ecef6368b14440388200 |
| Pricing | 1.35.3 | 1.35.3 | 1.35.4 | ef15749decbfe92ae6b8f6e62293f5863511a2e7 |
| Auth | 1.24.0 | 1.18.0 | 1.25.0 | 092884c8785c7edae23003f354fdf0ad0f51ebac |
| Config | 1.12.0 | 1.12.0 | 1.13.0 | d7df2fbdf3a0b5f321f6f5f7cf9407cd3436e903 |
| Storage | 1.5.0 | 1.2.3 | 1.6.0 | 118e770c918585bb4786f19ba2ea16e072c5202b |
| Web | 1.146.5 | 1.146.5 | 1.147.0 | 16ec18097e9df4a8ef6acc42c2f5565b2b9d4241 |
| System | 1.146.5 | 1.146.5 | 1.147.0 | 8bacc9db99042bbd7033861c7c86801c2b94ac8b (manifiesto) |

Cinco backends: version.json, Directory.Build.targets (Version, AssemblyVersion, FileVersion, InformationalVersion), CHANGELOG. Web: version.json, package.json, package-lock.json, CHANGELOG. System: version.json, CHANGELOG y release-manifest.json con 17 componentes, siete afectados, diez sin bump; conserva snapshot del release anterior. Pricing PATCH por corrección de identidad/replay, resto MINOR provisional por funcionalidad aditiva; revisar incompatibilidades antes de aprobar. No tags ni releases publicados. El registro QA existente afirmaba una consulta de tags/release, pero esta sesión no pudo reproducirla con el conector; se conserva la evidencia previa separada y se marca auditoría independiente pendiente. Revalidar tags, releases, otros candidatos activos y base actual antes de publicar. Versiones no modificadas tomadas del manifiesto previo, no certifican compatibilidad de runtime. El candidato hosted-build anterior tiene CI/staging pendientes y debe reconciliarse.

### QA y CI

- Se localizaron archivos ya existentes en la rama scripts/verify_operations_origin_qa.py y docs/releases/operations-origin-qa-matrix.json; se preservaron. Matriz 36 escenarios NOT_RUN y 12 categorías obligatorias NOT_RUN. F0–F8 parciales, alcance no aceptado, defectos bloqueantes pendientes. No se promovieron pruebas aisladas a E2E.
- Workflow .github/workflows/operations-origin-qa.yml añadido, commit 231545e23f6ea05cd350fda9fbdbe9c10da460ca. PR develop/master o dispatch, permiso contents:read, sin despliegue; ejecuta script si releaseId corresponde. No se verificó ejecución en Actions ni se configuró protección requerida: falta permiso/evidencia de branch protection y check obligatorio. El gate comprueba estructura y declaraciones de evidencia; no verifica por sí mismo autenticidad de enlaces ni runtime. No sustituye gates de build/test/version existentes.
- 11/11 pruebas sintéticas ejecutadas localmente con Python sobre copia exacta del script (git hash-object d073801f0e9611062291d025a7a41d3256483e56 coincide con GitHub): fixture completo, rechazo de E01 ausente, escenario pendiente, SHA distinto, producción autorizada, alcance no aceptado, tag audit pendiente, fase parcial, migración pendiente, componente duplicado, defecto bloqueante. No se ejecutó suite de aplicación ni se certificó evidencia real. Matriz actualizada en 0bed0b14e757f5ac22a22accfa466eb45032f81d con evidencia de estas pruebas y limitación tags.
- Comprobación remota automatizada de version.json vs manifiesto y CHANGELOG para siete componentes; cinco targets coinciden, package.json y ambos campos de package-lock de Web coinciden; roster 17 único, diez sin incremento, releaseId/global consistentes y productionDeploymentAuthorized=false. Es revisión de metadatos, no compilación ni ejecución completa del gate universal con checkout.
- Entorno: node v22.16.0, tsc 5.8.3, git; dotnet/docker/psql no disponibles. git ls-remote https://github.com/CustomCodeCR/DholeOperationsService.git HEAD devuelve fatal: Could not resolve host: github.com. No restore/build/test .NET, npm ci/build/lint/typecheck completo, migraciones PostgreSQL, Redis, E2E ni staging. Sin alteración de infraestructura.
- Decisión: plan de recuperación expand/contract, flags apagados, primero ensayar backups/restores y migraciones en copia segura, verificar conteos/relaciones y compatibilidad de versiones. Preorden provisional Config/Auth/Storage/Pricing → Operations → Web; System coordina manifiesto y evidencia, validar Gateway/Notifications/AuditLogs sin bump si no hay cambios. No rollback destructivo de migraciones ni restore de datos sin autorización; preferir desactivar flags y corrección hacia adelante. Plan no ensayado.
- Bloqueos: F0–F8 no validadas, alcance reducido no aceptado, rutas legacy de costos/documentos requieren remediación, navieras no homologadas, seis pestañas y paridad aún pendientes, pruebas reales, CI y auditoría de tags. F10 bloqueada. No PR coordinado, merge, staging, master ni producción. No autorización implícita para despliegue.


### FASE 9 — verificación complementaria del candidato (2026-11-28)

Se leyó el contrato maestro completo (738 líneas, SHA-256 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3). Durante esta ejecución aparecieron commits de versionamiento y documentación en las ramas; se conservaron, se verificaron por SHA y no se repitió el bump. No atribuir al trabajo de esta sesión commits observados pero no creados en ella.

- Versiones de develop/master de los 17 componentes leídas desde version.json; candidatos 0.40.0 Operations, 1.25.0 Auth, 1.13.0 Config, 1.6.0 Storage, 1.35.4 Pricing, 1.147.0 Web/System/global. Se verificó version.json y los cuatro valores de Directory.Build.targets, CHANGELOG de cinco backend, package.json y dos campos de package-lock de Web, su CHANGELOG, metadata/CHANGELOG/manifiesto System. Manifiesto contiene 17 componentes y siete cambios; diez versiones sin incremento. No se publicaron tags/releases. Las consultas GitHub git/matching-refs/tags y releases?per_page=100 devolvieron listas vacías para los siete afectados; GET /tags?per_page=100 fue rechazado por allowlist del conector y Git directo no resuelve DNS. Se mantiene tagAuditComplete=false conservadoramente hasta confirmar inventario completo. No se certifica gate universal sobre checkout ni artefactos/etiquetas de imagen.
- Commits ejecutados en esta sesión y verificados en rama: 308801dfd90d7b362714fdae9cb34ad4bb986605 (scripts/verify_operations_origin_qa.py); 8d6263fc4a773e80f2b37532e96b128006df36dd (matriz 36 escenarios); 9d2d0a3c79d0a0ebe5a0f38a3d252f7468ef771e (integra control de aceptación a workflow existente Dhole semantic version gate en PR develop); e2bb56eb158ee7e89d5f41c6e8e4de0c23f80b4b (scripts/test_verify_operations_origin_qa.py); a58bb74ccdddd0521cb95a858c7959807d72b780 (ejecuta tests antes del gate, mantiene validaciones existentes); 562e858a9a915a03bad3aab18de0e7ba7cbde5fe (evidencia adicional en matriz). Se conserva workflow independiente de QA observado en rama. El gate estricto es deliberadamente conservador F9; una reducción de alcance requiere aprobación y adaptación explícita del gate, no cambiar estados de pruebas a PASSED ficticios. El control no certifica autenticidad de texto de evidencias ni el SHA autorreferente de System; exigir revisión humana, CI real y congelación de SHAs.
- Ejecución real local: python3 -m unittest discover -s scripts -p 'test_verify_operations_origin_qa.py' -v, 8 tests, 0 fallos; git hash-object del gate d073801f0e9611062291d025a7a41d3256483e56 y test 4dd3ca20a10584b8a0d7e334f9d6881e3c401e4a coincide con los blobs remotos. Casos sintéticos: evidencia completa, duplicado/faltante de escenarios, evidencia pendiente, SHA obsoleto, bump omitido o artificial, fase parcial y aprobación faltante, producción no autorizada, SemVer inválido. Separado de las pruebas sintéticas descritas anteriormente, no sumar como aceptación E2E.
- Se ejecutó el gate real sobre una proyección local de todos los campos consumidos de los JSON remotos (manifiesto blob dd00aa4e5c550ff98cf37ce0f710968b94c428cc y matriz blob 9a6463bc1a7e9f3b79b53c0b731d44641b38384a): 0 errores estructurales, 59 verificaciones bloqueadas; salida estricta 1, inventario-only salida 0 sin autorización. E01–E36 todos NOT_RUN. No se afirma que se probaran los JSON completos byte a byte.
- Consulta GET actions/runs por rama devolvió total_count=0 en los siete repos. Lectura GET branches/{develop,master}/protection: 14 respuestas 403 Resource not accessible by integration. No se certifica que el check esté configurado como requerido ni se cambiaron protecciones. Se requiere un administrador autorizado para verificarlo. No se abrieron PR incompletos.
- Migraciones candidatas conocidas: Operations 202611280004_OperationsDocumentOwnership, 202611280006_OperationsOriginTransfers, 202611280007_OperationsItineraryLegs; Config 202611280005_OperationsTransitionRules, 202611280008_OperationsDestinationProfiles. Ninguna ensayada en esta ejecución. Plan preliminar: revisar backup de copia segura, restaurar en entorno aislado, ensayar secuencia Config/Auth/Storage/Pricing → Operations → Web, validar constraints, conteos, relaciones y contratos, conservar flags apagados, verificar smoke y E01–E36 antes de integrar. Si falla, detener activación y corregir hacia adelante; rollback de imagen no revierte migraciones ni datos; restauración destructiva requiere autorización. Orden definitivo y ensayo pendientes.
- Estado antes de este registro (compare contra develop): Operations b54483784e008fff0a98ecef6368b14440388200 84/0; Auth 092884c8785c7edae23003f354fdf0ad0f51ebac 11/0; Config d7df2fbdf3a0b5f321f6f5f7cf9407cd3436e903 13/0; Storage 118e770c918585bb4786f19ba2ea16e072c5202b 8/0; Pricing ef15749decbfe92ae6b8f6e62293f5863511a2e7 6/0; Web 16ec18097e9df4a8ef6acc42c2f5565b2b9d4241 46/0; System 562e858a9a915a03bad3aab18de0e7ba7cbde5fe 21/0. 189 commits acumulados antes de este registro; develop/master de todos los siete verificados contra baseline sin cambios. No merge, staging ni despliegue; no cambios main en esta ejecución. F0–F9 parciales y F10 bloqueada. No autorización de producción ni aceptación implícita de alcance reducido.


## FASE 10 — preparación de integración; bloqueada (2026-11-28)

Contrato maestro DHOLE_Operations_Coordinacion_Origen_Codex(1).md reabierto, 738 líneas, SHA-256 9f695bcbb7d39441ac07f0e31635d3071f073431a2f5658b298013f98a8182d3. F10 depende de F9 validada y alcance aceptado. El registro remoto contiene implementación parcial de F8 y F9 que no reflejaban los últimos mensajes del chat. Se verifica su existencia, no se acredita compilación ni autoría nueva. Se ejecuta trabajo independiente seguro, no integración incompleta.

### Observación GitHub al inicio F10

Rama feature/operations-origin-workflow en los siete repositorios; compare develop→candidate y candidate→develop, compare master→develop, fetch version.json, listado de paths de diffs, consulta de estados combinados y workflows PR por SHA. Inventario completo (incluyendo SHAs develop/master): docs/releases/operations-origin-integration-inventory.json, commit 4a65e4d2f82d361a006fdc585effb471a1fdb145.

| Componente | Versión anterior develop | Candidata | SHA candidato al inicio | Ahead/behind develop | Develop ahead/behind master |
|---|---|---|---|---|---|
| Operations | 0.39.3 | 0.40.0 | b54483784e008fff0a98ecef6368b14440388200 | 84/0 | 401/82 |
| Config | 1.12.0 | 1.13.0 | d7df2fbdf3a0b5f321f6f5f7cf9407cd3436e903 | 13/0 | 152/58 |
| Auth | 1.24.0 | 1.25.0 | 092884c8785c7edae23003f354fdf0ad0f51ebac | 11/0 | 301/95 |
| Storage | 1.5.0 | 1.6.0 | 118e770c918585bb4786f19ba2ea16e072c5202b | 8/0 | 57/4 |
| Pricing | 1.35.3 | 1.35.4 | ef15749decbfe92ae6b8f6e62293f5863511a2e7 | 6/0 | 2150/518 |
| Web | 1.146.5 | 1.147.0 | 16ec18097e9df4a8ef6acc42c2f5565b2b9d4241 | 46/0 | 6581/1991 |
| System | 1.146.5 | 1.147.0 | 562e858a9a915a03bad3aab18de0e7ba7cbde5fe | 21/0 | 1973/1009 |

Total observado al inicio: 189 commits acumulados. Los HEADs develop y master de estos siete repos coinciden con los de la auditoría previa. Los seis HEADs funcionales coinciden con los SHA fijados en manifiesto; System no se auto-referencia. Todos los version.json candidatos coinciden con releaseId y global 1.147.0. Los paths de diffs corresponden aparentemente a la iniciativa (incluidos metadatos y workflows System); no se realizó revisión semántica línea por línea ni compilación, por tanto diffReviewed=false. No inferir mergeable a master por estar al día con develop.

Versiones de los diez componentes sin cambios contrastadas directamente mediante fetch version.json de develop y coinciden con el manifiesto: Gateway 1.11.1, AuditLogs 1.6.0, DataExtraction 1.9.0, AI 1.9.0, Reports 1.8.1, Notifications 1.9.1, Content 1.5.0, Agent 1.6.0, DynamicsConnector 1.5.0, CRM 1.47.0. No bump artificial. Auditoría de tags/publicación, master de los diez restantes y compatibilidad runtime siguen pendientes; no modificar versionVerified del manifiesto sin evidencia suficiente. No se publicó versión nueva. No se modificaron otros repos en F10.

### Cambios F10 en System

- 80514c68bc2dd2855e8f6a05772547e0ac0db5a2: scripts/verify_operations_origin_integration.py, preflight de solo lectura, combina gate QA F9 con roster, SHA válidos, HEAD vs manifiesto, versión, distancia develop, coincidencia exacta de QA/CI con HEAD, revisión de diff y evidencia de protecciones. No abre PR, no cambia branches, no despliega. Requiere inventario refrescado mediante GitHub autorizado; una declaración de evidencia en JSON no demuestra autenticidad ni sustituye protecciones o revisión.
- 4a65e4d2f82d361a006fdc585effb471a1fdb145: snapshot de inicio F10 con SHA/versiones y evidencia ausente explícita. System HEAD antecede a los commits de preflight; no es un snapshot actual después de este registro. Refrescar todos los HEADs y evidencia en archivo externo/artefacto de CI para evitar autorreferencia de SHA de System.
- b4a0378ac0ad0abc84fe392889ee3a9c633f197b: scripts/test_verify_operations_origin_integration.py, ocho pruebas sintéticas de la lógica adicional; mock de inspect_qa para aislar condiciones.
- 5f75c165fe3934e2ed69edfc487cb53fdb4185c5: agrega ejecución de tests del preflight a workflow QA ya existente, no despliega ni relaja controles. El preflight completo se ejecuta con evidencia externa actualizada, no con snapshot histórico estático en CI. No se configuró ni se verificó protección requerida; no se despachó workflow.
- Este registro documenta F10. Total previsto tras guardar: 194 commits acumulados. Sin incrementos adicionales por estos cambios preparatorios dentro del mismo release no publicado.

### Evidencia ejecutada

- Python: python3 -m unittest -v test_verify_operations_origin_integration (desde copia local de scripts): 8/8 OK. Verificación git hash-object: nuevo script 3513ef8398bf54609aaac8002c36e130b46eb2cf y test 1bbec27596112f8a632b1a53866be4e20c16273a coinciden byte a byte con GitHub. Reejecutados con dependencia QA original exacta d073801f0e9611062291d025a7a41d3256483e56: 8/8 OK. Casos: fixture sintético completo, bloqueo QA conservado, SHA distinto, evidencia System obsoleta, CI ausente/obsoleto, behind develop, protección/revisión ausente, roster duplicado/SHA inválido.
- Preflight real de evidencia: python3 verify_operations_origin_integration.py --manifest manifest-projection.json --matrix matrix-projection.json --inventory inventory.json. Se usaron scripts exactos anteriores, inventario byte idéntico blob 31945a6f52a91c723e627df11bd18a95ed6a331b, proyecciones locales de los campos consumidos del manifiesto remoto dd00aa4e5c550ff98cf37ce0f710968b94c428cc y matriz remota 228507fa97e745b462a3fbe341f0a3f0eeb52579 (no checkout íntegro). Resultado INTEGRATION_BLOCKED: 87 pending checks, exit 1, sin errores estructurales: 36 aceptación + 12 categorías QA + 7 validaciones por componente + 4 bloqueos generales F9 + 28 controles adicionales por repo (SHA QA, CI, revisión de diff, protección). No equivale a 87 defectos de código; son controles sin evidencia. No se fabricó ningún PASSED.
- Consulta de GitHub de siete HEADs iniciales devolvió cero workflows PR y cero estados combinados en cada uno; conector no garantiza visibilidad de todos los check runs. No hay CI satisfactorio acreditado. No se pudo verificar required checks/branch protection ni tags completos con las acciones disponibles. No abrir PR incompletos.
- Entorno: Node, git, tsc presentes; dotnet y Docker ausentes; git ls-remote https://github.com/CustomCodeCR/DholeOperationsService.git HEAD => fatal: unable to access ... Could not resolve host: github.com (128). No restore/build/test .NET, npm ci/build/lint, migraciones, E2E, staging autenticado ni smoke tests de aplicación. No se probó el entorno staging anterior como si fuera release candidato.

### Procedimiento de integración y recuperación (pendiente de ejecución)

1. Corregir dependencias F0–F9, especialmente aislamiento de rutas legacy de costos y documentos, paridad de seis tabs, asignación por tramo, conectores DCSA autorizados y realtime de extremo a extremo. Aceptación explícita si se reduce alcance. Completar QA, ensayo migraciones y backup/restore, SemVer/tags y revisión de contratos. Los flags de documentos, transiciones e itinerario e integraciones externas deben permanecer desactivados hasta validar dependencias; confirmar configuración efectiva en staging, no confiar solo en appsettings.
2. Refrescar inventario de ramas, versiones, CI y diffs; revisar PRs ajenos, actualizar ramas intermedias sin force push, revalidar si cambia cualquier SHA. Ejecutar gate F9 y preflight con evidencia fresca; verificar protecciones obligatorias en GitHub. No aceptar un JSON autoafirmado como prueba.
3. Preparar PR coordinados a develop solo con alcance aprobado y criterios cumplidos. Orden preliminar: Config/Auth/Storage/Pricing compatibles → Operations → Web; System coordina manifiesto y verificación transversal. Orden final depende de contratos reales y workflows, no desplegar una mezcla incompatible. Registrar cada PR, SHA de merge, artefacto y versión efectiva. Gateway/Notifications/AuditLogs/CRM sin bump si no cambian, pero probar compatibilidad. Confirmar CI de PR y CD staging.
4. Staging: confirmar dominios y rutas actuales antes de acceder; verificar versiones/SHAs de Web, Gateway, API, Workers y demás servicios afectados; health checks no destructivos, datos representativos autorizados, E01–E36, dos usuarios/equipos, revocación, reconexión, errores Redis y replay, permisos de descarga, costos sin venta/margen, migraciones y paridad visual. No activar llamadas reales de navieras sin autorización específica. Guardar evidencia sanitizada, y comparar contra los artefactos desplegados.
5. Ante fallo: detener promoción y nuevas activaciones, desactivar flags en el entorno permitido según política existente, conservar outbox/inbox y datos, restaurar imagen compatible solo tras evaluar esquema; preferir corrección hacia adelante cuando existan escrituras. No hacer rollback SQL destructivo ni restore de datos de clientes sin autorización. Probar nuevamente todos los escenarios afectados.
6. Master: divergencia considerable de las siete ramas; prohibido merge global develop→master sin revisar cambios ajenos. Preparar ramas de promoción desde master actualizado, reconciliar únicamente los cambios del release validado (y dependencias expresamente revisadas), comparar contenido/artefactos y repetir validación ante diferencias. No crear PR que dispare producción, no merge a master, no CD hasta autorización expresa y staging validado. El preflight nuevo solo verifica preparación de integración a develop, no autoriza promoción.

### Estado de salida

F0–F9 parciales; F10 bloqueada. Matriz E01–E36: 36 NOT_RUN; 12 categorías NOT_RUN; 7 componentes NOT_RUN; scopeAccepted=false; tagAuditComplete=false; productionDeploymentAuthorized=false. Manifiesto candidato 1.147.0 continúa sin publicar y no se cambia estado a validado. No PR, merge, staging, master, main ni producción. No declarar release completado. El bloqueo de F10 no se resuelve simplemente aprobando producción: primero completar las dependencias técnicas y el alcance aceptado.


## FASE 10 — PR hacia develop y correcciones CI (2026-11-28)

PRs borrador coordinados: Auth #85, Config #47, Storage #22, Pricing #401, Operations #93, Web #1219, System #979. Primera ejecución CI comprobada: Auth, Config, Storage y Pricing todos los workflows observados exitosos. Operations build falló por cuatro MSTEST0037 en OperationsRealtimeHardeningTests.cs (run 46177141917). Web CI falló por aserción antigua de reconexión (run 46177146872); typecheck falló por generic de DhDataTable para OperationalDocumentRow (run 46177146864). System gate de versión/QA devolvió OPERATIONS_ORIGIN_QA_BLOCKED: 59 pending checks (run 46177149168); E01–E36 pendientes. No se deshabilitó ningún gate.

Correcciones en ramas intermedias: Operations 41fa5ad48881d53a0847673877bbb00bfe53573e (aserciones recomendadas MSTest); Web 042168b227618845ecfe4f304c936f60091a5c5a (tipo de fila compatible con DH), 5178508e63e9507f3a3e83d15a3d8b7741552754 (regresión de reconexión comprueba reconciliador); System af901c96b480ee2082c350024e1827a73c8ad8db (SHAs candidatos en manifiesto). Conserva versiones del mismo release no publicado. Nueva CI pendiente de confirmación. No merge parcial, no cambio de develop/master/main, ni despliegue. Aceptación y QA integral siguen bloqueantes; las pruebas de CI individuales no sustituyen los escenarios de aceptación.


## FASE 10 — Corrección de evidencia CI (2026-11-28)

- Revisados los logs de Auth, Config, Storage, Pricing, Operations y Web: compilaciones y suites existentes exitosas; Operations reporta 161 unitarias y 33 integración, cero fallos/omitidas. System valida metadatos de versión y rutas; 8 pruebas del gate QA, 8 del preflight y 2 de rutas aprobadas; el gate de aceptación falla deliberadamente por evidencia insuficiente.
- Commit `41f90c63e000a9a35b510719fa47f6f119251c30`: corregido SHA de DholeWeb en manifiesto, verificado contra HEAD del PR #1219 (`5178508e63e9507f3a3e83d15a3d8b7741552754`).
- Commit `6ff97e77cef941349ec7968d4b5f1c2c6366e118`: matriz registra evidencias CI por SHA y enlaces a jobs; build, unit y semver PASSED, sin acreditar aceptación ni validación transversal. Los bloqueos calculados por la matriz pasan de 59 a 56; el nuevo CI debe confirmarlo. E01–E36, auditoría de tags, F0–F8, alcance, defectos conocidos y demás controles se mantienen pendientes. No se modificó ni deshabilitó ningún gate.
- Candidato no publicado, versión global 1.147.0 y versiones individuales se conservan dentro del mismo release. No se realizaron merges a develop, master ni main; no hay despliegue. Revalidar CI de System tras estos cambios documentales.


## Seguimiento funcional — candidato 1.148.0

Sobre los merges del release 1.147.0 en develop se abrió la rama feature/operations-origin-functional-completion en Operations, Web y System. Se implementó una primera parte funcional de F3: fechas de Shipping Order y carga lista, referencias HBL, Booking, MBL, barco/viaje y número WHS en LCL. El formulario reutiliza DhInput/DhCard/DhButton y el endpoint origin/planning. El perfil autoriza campos; el guardado parcial conserva referencias omitidas, valida fecha ISO y longitud, protege los campos ante edición de Aperturas, conserva control de versión, auditoría y outbox existente. No hay nuevas migraciones ni cambios de envelope realtime. No implica adjuntos cargados, herencia de QUO, conciliación completa ni automatización de naviera.

Versiones candidatas: Operations 0.40.0 → 0.41.0, Web y System/global 1.147.0 → 1.148.0. Se contrastaron las versiones develop/master de los 17 componentes; los otros catorce no cambian. No se confirmó auditoría completa de tags ni compilación. Git directo no resuelve DNS y no hay dotnet local. Pruebas de referencia añadidas; CI y aceptación requieren ejecución real. Se preservan las 36 pruebas E2E y el gate; no se autoriza merge de candidato incompleto. No se habilitan flags de documentación, transferencia, itinerario, DCSA ni perfil aéreo. F0–F9 parciales; F10 pendiente de validación. Master y producción no autorizados.

Siguientes faltantes: completar matriz de formulario, persistencia estructurada de equipos/shippers y adjuntos, autoguardado, QUO por departamento/tramo sin fuga legacy, navegación final, documentación, Config y transferencias, DCSA y destino multimodal. Rollback preliminar: revertir coordinadamente los cambios de aplicación y conservar los datos JSON existentes; no borrar referencias capturadas.
