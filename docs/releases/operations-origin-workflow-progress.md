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
| 3 Origen | Pendiente | Depende de F1 y contratos |
| 4 Documentación | Pendiente | Depende de F1/F3 |
| 5 Transiciones | Pendiente | Depende de F1–4 |
| 6 DCSA | Pendiente | Depende de F0/F1/F3 y homologación |
| 7 Tránsito/Destino | Pendiente | Depende de fases anteriores |
| 8 Realtime | Pendiente | Validación transversal |
| 9 QA/release | Pendiente | E01–E36: 0 ejecutadas |
| 10 Integración | Pendiente | Sin PR/merge/staging/master/producción |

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
