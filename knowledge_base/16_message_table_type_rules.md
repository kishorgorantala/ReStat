# `message_table_type.xml` Rules (all PRISMA models)

> **Purpose:** build the next model's `message_table_type.xml` from the previous model's file, the new Protofile, and PRISMA's AMQP queue SQL. Version-independent. Where it fits in the release: [17_new_model_release_runbook.md](17_new_model_release_runbook.md). Generator background: [06_model_development_deployment.md](06_model_development_deployment.md).
>
> **Evidence:** derived from models 16.001.x–16.101.001, the issue tracker, and user/lead decisions (2026-11-25). The PRISMA-flavour ProtoX stylesheets were not available, so generator effects are marked *inferred*.

## 1. What the file controls
ProtoX reads the Protofile together with this file. Per message, `type` decides what is generated (tables, insert/select mappers, business objects, Oracle types); the flags decide date/partition handling, staging, update SQL, and Snap/Live mappers. If the `version` attribute does not equal the Protofile package version, generation stops.

## 2. File conventions
- Always start from the previous model's file; never from scratch.
- Header: `<messages version="vXXX_YYY_ZZZ" version_main="<prisma_main jar>" version_sri="<sri jar>" >` — `version` = suffix of the Protofile `package ... .vXXX_YYY_ZZZ`; main/sri = the jar versions of this release.
- Add new entries at the end, under `<!-- added for <model> -->`.
- Removed entity: do not delete the line; comment it out (`<!-- message name="..." ... / -->`) with `<!-- removed with model <model> -->` above it.
- Changed flags on an existing entry: add a comment, e.g. `<!-- <model> changed SNAP to YES -->`.
- Every entry has all seven attributes: `name type partitionedBy stg update snap live`.
- Do not clean up legacy anomalies in the same release (section 8).

## 3. Attribute rules
Decide every flag from the Protofile and the queue SQL. **Never copy flags from a neighbouring or previous block.**

| Attribute | Rule |
|-----------|------|
| `type` | `[Fact]` → `F`; `[Dimension]` → `D`; message used as `repeated <Message>` field in another message → `R`; description says `view` and contains SQL → `V`; `VT` = view-table convention (see [07](07_sri_development_guide.md#view-transformation-pattern)); `SEQ` = sequence. |
| `partitionedBy` | Comma-separated list of the integer `YYYYMMDD` fields stored as Oracle `DATE` (`IS_PARTITION=1`); only listed fields get the `YYYYMMDD` ↔ `DATE` conversion in the generated metadata. Not only the table partition key: multi-field lists exist, including non-PK fields (`ReportCashTheoValCoupon` = `business_date,coupon_date,payment_date,record_date`; `ReportCC780` = `business_date,settlement_date`). **List `business_date` and every integer field commented `Business date`** (e.g. `bt_start_date,bt_end_date`, user-confirmed). Also list a key field that acts as the record's business date even if named differently (e.g. `snapshot_business_date` on the CPME entities, lead-confirmed 2026-11-25). **Views:** list a date field when the view returns it from a base column that is in the base entity's `partitionedBy` (stored as `DATE`), e.g. `FilteredContractPosition` = `business_date`, `MarketSimulationCatalog` = `snapshot_business_date`; leave it out when the source column is a plain `NUMBER`. All branches of a `UNION` must return the same type. Other date fields: decide `DATE` (list) or `NUMBER` (don't list) with the lead. Every listed field must exist in the message. Empty if the message has no such field. |
| `stg` | Normally `""`. `Y` only with a confirmed reason — existing pattern: insert-only reports (`update="N"`) and high-volume pricing such as `PricerResults` (`update=""`) that go through staging and the non-DEV scripts `42`/`43`. |
| `update` | New `F` and `D`: **`Y`**. New `V`: **`N`** (team decision 2026-11-25). `R`: `""`. A Fact must never have both `update` and `stg` empty. |
| `snap` | `Y` only if the Protofile has `Snapshots:` (not `no`) **and** the queue SQL has a `StoreRequest_Snap` row for the entity's extension id. Otherwise `""`. |
| `live` | `Y` only if the Protofile has `Live: yes` **and** the queue SQL has a `StoreRequest_Live` row for the extension id. Otherwise `""`. |

`R`, `V`, `VT`, `SEQ` entries never carry `snap`/`live`.

## 4. Steps for each new Protofile message
1. Read its DESCRIPTION block: tag (`[Fact]`/`[Dimension]`), `view` + SQL, `Snapshots:`, `Live:`, `#GRP#`, writer (AE/CE).
2. Check whether another message uses it as `repeated <Message>` → `R`.
3. Find its extension id in the `extend gts.prisma.protobuf.prisma2stx_basic.Entity` block; look for `StoreRequest_Live__QUE_NUM_',<id>,` and `StoreRequest_Snap__QUE_NUM_',<id>,` in the queue SQL.
4. Collect integer date fields: `business_date` and fields commented `Business date` → `partitionedBy`; decide on other `YYYYMMDD` fields.
5. Write the entry from section 5 and run the comparison script (section 7); the new entry must produce no `!` line.

## 5. Templates
```xml
<!-- Fact, stored via DataGroup only (no Snapshots:, no Live:) -->
<message name="X" type="F" partitionedBy="business_date" stg="" update="Y" snap="" live=""/>
<!-- Fact with Snapshots: and Live: yes (Snap and Live queues present) -->
<message name="X" type="F" partitionedBy="business_date" stg="" update="Y" snap="Y" live="Y"/>
<!-- Fact without business_date but with "Business date" fields -->
<message name="X" type="F" partitionedBy="bt_start_date,bt_end_date" stg="" update="Y" snap="" live=""/>
<!-- Fact without any date to convert -->
<message name="X" type="F" partitionedBy="" stg="" update="Y" snap="" live=""/>
<!-- Dimension (snap/live per Protofile and queues) -->
<message name="X" type="D" partitionedBy="" stg="" update="Y" snap="Y" live=""/>
<!-- View (SQL in the Protofile description) -->
<message name="X" type="V" partitionedBy="" stg="" update="N" snap="" live=""/>
<!-- Varray element type -->
<message name="X" type="R" partitionedBy="" stg="" update="" snap="" live=""/>
```
The header comment of the file still shows an older Dimension template with `stg="Y" ... snap="Y" live="Y"`; recent Dimensions use `stg=""` and take `snap`/`live` from the Protofile.

## 6. Protofile change → actions
| Change | XML | Other actions |
|--------|-----|---------------|
| New Fact/Dimension | Entry per sections 3–5 | If Live/Snap: the queue SQL must contain the queue(s) |
| New view | `V` entry | SRI view SQL in `STX.PRISMA_DISTRIBUTION/Resources/STX/next_model/proto_views/` (and `proto_views_NonDev` if needed); non-DEV `02__SRI_metadata_update_views-<ver>.sql`; after generation run the "to be defined" query in [11](11_sri_qa_runbook.md#find-metadata-views-that-still-need-definitions) |
| New repeated message type | `R` entry | `create_types.sql` |
| Repeated primitive of a type never used before (e.g. first `varray(9999) of varchar(30)`) | none | Confirm generator support with ProtoX maintainers; Oracle collection type in `create_types.sql`; inspect generated mapper/DDL in DEV first |
| Entity removed | Comment out (section 2) | Check views, downstream ETL |
| Field added | none (generated) | If the entity has `stg="Y"`: check non-DEV `42__STG_TO_O_FCT_Insert_mappers.sql` / `43__SRI_selectMappers.sql` |
| Field removed | none | Same as above, plus views/ETL referencing the column; decide handling of the existing column |
| New integer date field | `partitionedBy` if `Business date` (section 3) | Confirm column type and metadata agree after generation |
| New enum | none | `61__SRI_insert_d_dom_prisma_enum_<ver>.sql` (conversion descriptor, application-data schema) |
| `Snapshots:`/`Live:` changed | `snap`/`live` + change comment | Queue SQL must match |

## 7. Validation
Read-only script, run before generation (and again after every XML edit):
```powershell
.\scripts\Compare-PrismaModel.ps1 -OldDir output\.tmp\<old_model> -NewDir output\.tmp\<new_model> [-NewXmlPath <xml>] |
    Out-File -Encoding utf8 output\.tmp\compare_<old>_vs_<new>.txt
```
Each folder holds one `prisma2stx_business_*.proto`, one `model_v*_insert_amqp_queues.sql` and (new model optional) one `message_table_type*.xml`; use `-NewXmlPath` if there are several. Without a new XML it checks the old XML as carried forward and prints a suggested entry for every new message. It reports Protofile/XML/queue differences and flags: missing/stale/duplicate entries, wrong `type`, `R` for repeated types, `snap`/`live` vs Protofile and queues, non-existent `partitionedBy` fields, new F/D without `update="Y"`, and `Business date` fields missing from `partitionedBy`.

## 8. Legacy anomalies — leave unless explicitly decided
The script lists these every run; they predate the rules above and are harmless to generation:
- Older views carry `update="Y"` (new views use `N`).
- Duplicate entries (`StRiskFactorParam`, `CashBacktestMCException`); entries no longer in the Protofile (`PETCRiskFactor`, `LiquidationGroupSplits`, `WhatIfIVGridData`, `BusinessDaysFromCurrent`).
- `partitionedBy="business_date"` on messages without that field (`CashStresstestDefaultVol`, `CashStresstestScenario`, `STOTCCurveValueDirect`).
- F/D without `update="Y"`: `R7FXSamples`, `UnderlyingPriceOff`, `MarginExemptCondition` (kept as is).

## 9. Lessons learned (incident → rule)
| Rule | Incident |
|------|----------|
| Derive flags per message; never copy a neighbouring block | 16.001.003 entries were copied from the 16.001.001 block: `snap="Y"` on `BenchmarkPortfolioEcc`, `BenchmarkPortEccContract` (R), `SyntheticPortfolioHbtEcc` without `Snapshots:` or Snap queues → snap processing failures in ACC (tracker) |
| List `Business date` integer fields in `partitionedBy` | `bt_start_date`/`bt_end_date` missing → Oracle `DATE` columns vs plain-integer metadata → `ORA-00932` on BOQL load and insert mismatch (STXAD-65387/65386, [05](05_known_issues.md)); worked around with one-time scripts `372`/`373`; fixed in the XML in 16.101.001 |
| New F/D always `update="Y"` | Missing on all F entries added 16.001.001–16.020.001; `Notification` (entity 1104) showed endless store-retry loops on ACC/SIT2 Live (link unconfirmed); corrected in 16.101.001 |
| Do not re-apply metadata workarounds blindly | `372`/`373` set `IS_PARTITION` to 0 and hand-code conversion; after the XML fix, verify the generated metadata in DEV instead |
