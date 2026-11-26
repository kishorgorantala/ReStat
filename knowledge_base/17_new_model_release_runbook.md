# New PRISMA Model Release Runbook (from PRISMA mail to PROD)

> **Operational caution:** End-to-end guide that ties the reference files together. Generation, distribution, model switch, SQL, and engine restarts are **state-changing**: verify environment, versions, schemas, paths, and get explicit operator approval before each one. ReStat does not execute them. Commands in chat follow [15_putty_command_rules.md](15_putty_command_rules.md) (🔴 marker on state-changing blocks).
>
> Details live in: [06](06_model_development_deployment.md) (principles, descriptors, schemas), [07](07_sri_development_guide.md) (source guide steps), [16](16_message_table_type_rules.md) (XML rules), [03](03_environments.md) (hosts, schemas, ownership), [11](11_sri_qa_runbook.md) / [13](13_sri_metadata_model_reference.md) (metadata checks).

## Phase 0 — PRISMA mail intake
Collect before starting; ask for anything missing:
| Item | Notes |
|------|-------|
| Model version (e.g. `16.101.001`) | Package suffix `v016_101_001` |
| Protofile `prisma2stx_business_<ver>.proto` | From PRISMA |
| Queue SQL `model_v<ver>_insert_amqp_queues.sql` | From PRISMA |
| PRISMA change list | `Entity X was ADDED with extension N [LIVE SNAP]`, `Field ... ADDED/REMOVED` |
| Branch to use | PRISMA usually names it in the mail ([07](07_sri_development_guide.md#1-prepare-a-local-working-copy)) |
| Jira / request ticket | For tracking and descriptors |
| `prisma_main` and `sri` jar versions | From the release lead; drive XML header, descriptors, classpath |
| Target environments and dates | From the release plan; do not assume an order |
| First DEV engine and its host | Guide: `PRISMA_DEV_05`; DEV instances are spread over `dwhdsri01`/`02`/`03` ([03](03_environments.md#user-confirmed-dev-topology-host-dwhdsri01-2026-10-09)) |

## Phase 1 — Analyse the change (read-only)
1. Put the new files in `output/.tmp/<new_model>/` next to the previous model's folder (Protofile, queue SQL, XML).
2. Run `scripts/Compare-PrismaModel.ps1` without a new XML ([16 §7](16_message_table_type_rules.md#7-validation)); it shows all Protofile, enum, extension-id and queue changes and suggests XML entries for new messages.
3. Run the raw line diff of the two Protofiles to catch comment-only or view-SQL changes.
4. Tick PRISMA's change list off 1:1; explain every extra diff line; ask PRISMA about anything unexplained.
5. Classify each change with [16 §6](16_message_table_type_rules.md#6-protofile-change--actions) and list the risks (new types, removed fields, `stg="Y"` entities, views, enums, date fields).

## Phase 2 — Prepare the model changes
1. Working copy of `STX.SRI` / `STX.PRISMA_DISTRIBUTION` on the PRISMA branch.
2. `message_table_type.xml`: carry forward, set the header (model + jar versions), add/comment entries per [16](16_message_table_type_rules.md). Re-run the comparison with the new XML — no `!` line for new or changed entries.
3. New views: SRI view SQL under `Resources/STX/next_model/proto_views/` (`proto_views_NonDev` if needed); transformation rules in [07](07_sri_development_guide.md#view-transformation-pattern).
4. New Oracle types (new `R` type or new Varray primitive): `create_types.sql`; confirm generator support with ProtoX maintainers.
5. Use PRISMA's queue SQL unchanged.
6. Get the decisions from the lead for anything not covered by the rules (e.g. date fields that are not `Business date`).

## Phase 3 — Generate (DEV metadata)
Jenkins `STX.PRISMA_PROTOX` → **Build with Parameters** → Protofile + XML + queue SQL → `install_metadata`. Endpoint conflict: `dwhdas12:8080` (guide) vs `dwhdas22:8443` (DOU) — confirm. ProtoX writes the deployment scripts to `STX.PRISMA_DISTRIBUTION` for the higher environments.

## Phase 4 — Verify generated metadata in DEV (read-only, `SRI_TST`)
Columns are catalog-confirmed for DEV ([database_catalog](database_catalog/index.md)). Replace `<model>` with e.g. `v016_101_001` (model codes look like `PRISMA_v016_020_001`). The queries return nothing until Phase 3 has installed the model.
```sql
-- 1. model registered
SELECT SRI_MODEL_ID, MODEL_CODE, VALID_FROM, VALID_TO
FROM   SRI_TST.D_SRI_MODEL_OBJ WHERE MODEL_CODE LIKE '%<model>' ORDER BY SRI_MODEL_ID DESC;

-- 2. date attributes: IS_PARTITION=1 exactly on the partitionedBy fields
SELECT b.BUSINESS_OBJECT_CODE, b.ENGINE_TYPE_ID, a.COLUMN_NAME, a.OBJ_ATTRIBUTE_TYPE, a.IS_PARTITION
FROM   SRI_TST.D_SRI_MODEL_OBJ m
JOIN   SRI_TST.F_SRI_MODEL_BIZ_OBJ_ASN  x ON x.SRI_MODEL_ID = m.SRI_MODEL_ID
JOIN   SRI_TST.D_SRI_BUSINESS_OBJECT_OBJ b ON b.SRI_BUSINESS_OBJECT_ID = x.SRI_BUSINESS_OBJECT_ID
JOIN   SRI_TST.F_SRI_BUSINESS_OBJ_ATTR   a ON a.SRI_BUSINESS_OBJECT_ID = b.SRI_BUSINESS_OBJECT_ID
WHERE  m.MODEL_CODE LIKE '%<model>' AND b.BUSINESS_OBJECT_CODE IN (<new/changed entities>)
AND    a.COLUMN_NAME LIKE '%DATE%'
ORDER  BY b.BUSINESS_OBJECT_CODE, a.ORDER_NO;

-- 3. business objects / actions / SQL of a changed entity vs a known-good reference entity
SELECT b.BUSINESS_OBJECT_CODE, b.ENGINE_TYPE_ID, t.BIZ_OBJ_ACTION_TYPE_CODE, a.ORDER_NO,
       a.SRI_SQL_ID, s.SRI_SQL_TYPE_ID, DBMS_LOB.SUBSTR(s.SQL, 300, 1) AS SQL_START
FROM   SRI_TST.D_SRI_MODEL_OBJ m
JOIN   SRI_TST.F_SRI_MODEL_BIZ_OBJ_ASN  x ON x.SRI_MODEL_ID = m.SRI_MODEL_ID
JOIN   SRI_TST.D_SRI_BUSINESS_OBJECT_OBJ b ON b.SRI_BUSINESS_OBJECT_ID = x.SRI_BUSINESS_OBJECT_ID
LEFT JOIN SRI_TST.F_SRI_BIZ_OBJ_ACTION a ON a.SRI_BUSINESS_OBJECT_ID = b.SRI_BUSINESS_OBJECT_ID AND a.VALID_TO > SYSDATE
LEFT JOIN SRI_TST.D_SRI_BIZ_OBJ_ACTION_TYPE t ON t.SRI_BIZ_OBJ_ACTION_TYPE_ID = a.SRI_BIZ_OBJ_ACTION_TYPE_ID
LEFT JOIN SRI_TST.F_SRI_SQL_STATE s ON s.SRI_SQL_ID = a.SRI_SQL_ID AND s.VALID_TO > SYSDATE
WHERE  m.MODEL_CODE LIKE '%<model>' AND b.BUSINESS_OBJECT_CODE IN (<entity>, <entity>Live, <reference>, <reference>Live)
ORDER  BY b.BUSINESS_OBJECT_CODE, b.ENGINE_TYPE_ID, a.ORDER_NO;
```
4. Views still `to be defined`: query in [11](11_sri_qa_runbook.md#find-metadata-views-that-still-need-definitions) with the model version.
5. Generated DDL/types: column types of new date fields, new Oracle types, mappers for new Varray types.

## Phase 5 — First DEV install (one engine)
1. `STX.PRISMA_DISTRIBUTION` Jenkins job with the model-conversion and engine-assignment files ([07](07_sri_development_guide.md#4-install-first-on-dev-engine-05)).
2. `F_SRI_MODEL_STATE` `VERSION_MAIN`/`VERSION_SRI` for the new model: the guide copies them from the previous model — if the jars changed, use the **new** versions; new jars must be in the DEV library path.
3. DEV static metadata date fix ([06](06_model_development_deployment.md#deployment-to-development-environment)).
4. Restart the target engine (approval), then check its start log for the new `prisma_model-<ver>` jar, errors, queue binding, and `|MONITORING|` lines ([15](15_putty_command_rules.md)).
5. Send PRISMA a test-ready note; wait for their confirmation.

## Phase 6 — Remaining DEV engines
After PRISMA confirmation, distribute to the other DEV instances and restart **one at a time**, monitoring CPU/memory ([08](08_sri_general_operations.md#starting-stopping-and-restarting-engines)). Check all three DEV hosts.

## Phase 7 — Build non-DEV descriptors (per environment)
Two descriptors per environment ([06](06_model_development_deployment.md#two-descriptor-deployment-model-user-confirmed-2026-10-19), [07](07_sri_development_guide.md#deploy-a-new-model-in-nondev)); start from the previous release's descriptor of the **same** environment, never from another environment's file.

| Descriptor | Content to update |
|------------|-------------------|
| Metadata (metadata schema, e.g. `SRI_ACC`) | `#branch=`; `create_dir.csv`; jars `prisma_model-<ver>`, `prisma_main-<ver>`, `sri-<ver>` (dest folder `prisma_model-<ver>`, correct `perm`); `01__SRI_metadata_<ver>.sql`; `03`/`04`/`05`/`42`/`43` non-DEV fixes; `02__SRI_metadata_update_views-<ver>.sql`; `51`; `25__model_v<ver>_insert_amqp_queues.sql`; `26` (Hedgehog), `27` (DR flush engine) as applicable; `101_update_model_state_versions.sql`; dp_amqp_client jars + `protobuf_extensions_classes-<ver>.properties` where used; one-off hotfixes still required |
| Conversion (application-data + metadata schema) | `61__SRI_insert_d_dom_prisma_enum_<ver>.sql` and `65__` on the application-data schema; `<ENV>/44__update_f_sri_instance_state_switch_model.sql` on the metadata schema |

Checks before handing over:
- Schemas per environment ([06](06_model_development_deployment.md#per-environment-schema-values-for-descriptors), [03](03_environments.md#metadata-schema-examples)); `44__` from the environment's own folder.
- No personal proxy logins (e.g. `schema=<user>[EUREX_PRISMA]`) copied into a descriptor for someone else.
- Standard + CIF together where CIF exists; DR has no CIF.
- Jar version change → `classpath_names.sh`/`101_`; new SRI version → `88_fill_model_versions.sql` ([07](07_sri_development_guide.md#deployment-preparation-pipeline)).
- Previous one-off workarounds and hotfixes in the last descriptor of the same environment (e.g. 16.020.001: `62__SRI_metadata_view_MarketDataVola.sql`, `one_time/372`/`373`): decide per item whether the new model still needs it; carry `372`/`373` forward only if the new generated metadata still needs them ([16 §9](16_message_table_type_rules.md#9-lessons-learned-incident--rule)).

## Phase 8 — Deploy per environment
- **Ownership** ([03](03_environments.md#access-method-and-deployment-ownership)): SIT1/SIT2/DR by the SRI team (`infa64`); ACC/SIMU/PROD by DevOps/Operations via deployment request.
- Metadata descriptor can go ahead of conversion day; conversion descriptor switches the model, then engines restart on the new model. PROD/SIMU Main and What-If restarts are scheduled by OPS between TTSave cycles ([08](08_sri_general_operations.md#starting-stopping-and-restarting-engines)).
- Order and dates: follow the release plan.

## Phase 9 — Post-deployment checks (each environment)
1. All engines UP with the new model jar and current `|MONITORING|` ([15](15_putty_command_rules.md) health-check set).
2. New Live/Snap queue numbers are bound — an engine attaches its queue list only at start, so a queue added while it runs stays unconsumed until restart (SIT2 `StoreRequestLive.1079` incident).
3. No StoreRequest/BOQL errors for new or changed entities ([11](11_sri_qa_runbook.md#metadata-queries-for-todays-failures)).
4. Views defined; date attributes and `IS_PARTITION` as expected (Phase 4 queries with the environment's metadata schema; verify column names there).
5. Known retry loops or errors from the previous model gone.

## Phase 10 — Close-out
- New rule or pitfall → [16](16_message_table_type_rules.md); new descriptor pattern → [06](06_model_development_deployment.md); incidents → issue tracker.
- Do not store per-release status in the knowledge base.
