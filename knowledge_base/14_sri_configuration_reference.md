# SRI Configuration Reference

Source: User-provided **SRI - Document Of Understanding**, revision 1.0 dated 2026-09-01.

> The values below are a dated documentation baseline, not guaranteed live settings. Configuration differs by release and environment. Verify current files and metadata with the owner before drawing conclusions or recommending a change. Credential values, wallet details, secret-file paths, hosts, individual users, and notification-channel names are intentionally excluded.

## Configuration groups

| Group / example properties | DOU-described purpose |
|----------------------------|------------------------|
| `repository.*` | Oracle repository connectivity and pooling. Password/credential properties are secret-bearing and are not included here. |
| `logging.*` | StoreRequest, SRI request, and file logging. |
| `snapLive.*` | Limits parallel snapshot processing (for example `snapLive.MaxSnapParallelRequest`). |
| `jdbc.*` | JDBC reconnection behavior (for example `jdbc.jdbcReconnectionRetryCount`). |
| `email.*` | Notification rate/time limits and script configuration. |
| `watchdog.*` | BOQL/GPB timeout and long-running request detection. |
| `broker.*` | Queue subscriptions, message acknowledgement, response routing. |
| `environment.*` | Environment behavior, class initialization, and model-version validation. |
| `monitoring.*` | Health and request-throughput monitoring intervals. |
| `hdfs.*`, `hive.*` | Hadoop/Hive integration and storage/housekeeping configuration. |
| `api.server.*` | Optional API server activation, environment name, and base port. |

## DOU comparison values

The source gives these values for DEV, SIT2, ACC, DR, SIM, and PROD. They are recorded for triage context only; units are not specified for every timeout, and the source has multiple tables with incomplete or inconsistent cells.

| Setting | DEV | SIT2 | ACC | DR | SIM | PROD |
|---------|-----|------|-----|----|-----|------|
| Connection pooling | Off | On | On | On | On | On |
| Maximum parallel Snap requests | 5 | 1 | 1 | 1 | 1 | 1 |
| BOQL watchdog threshold (source value) | 5000 | 1000 | 1000 | 1000 | 5000 | 6000 |
| GPB normal timeout (source value) | 1000 | N/A | 1000 | 1000 | 2000 | 2000 |
| GPB additional timeout (source value) | 40 | N/A | 60 | 60 | 60 | 60 |
| JDBC reconnection retry count | 10 | 2 | 10 | 10 | 10 | 10 |
| API server | On | Off | Off | Off | Not configured | Not configured |
| Environment constant | `DEV_ENV` | `NON_DEV_ENV` | `NON_DEV_ENV` | `NON_DEV_ENV` | `NON_DEV_ENV` | `NON_DEV_ENV` |
| Class initialization allowed | Yes | No | No | No | No | No |
| Model-version check | Yes | Yes | Yes | Yes | Yes | Yes |
| AMQP acknowledgement | Yes | Yes | Yes | Yes | Yes | Yes |
| AMQP protocol version | `amqp10` | `amqp10` | `amqp10` | `amqp10` | `amqp10` | `amqp10` |
| Consumer receive timeout (source value) | 10000 | 60000 | N/A | N/A | 60000 | 60000 |
| Monitoring interval (source value) | 150000 | 2000000 | 150000 | 150000 | 4000000 | 4000000 |
| Request monitoring timeframe (source value) | 200000 | 4000000 | 400000 | 400000 | 8000000 | 8000000 |
| HDFS enabled | No | No | No | No | No | No |
| JDBC DML synchronization | No | N/A | N/A | N/A | N/A | Yes |

The DOU separately describes monitoring profiles as short for DEV, medium for ACC/DR, long for SIT2, and longest for SIM/PROD. Exact profiles and units should be checked in the active configuration.

Other DOU baseline values: email count limit is 3 for DEV and 1 elsewhere; email time limit is 30 for DEV and 60 elsewhere. The DOU's environment behavior table reports ProtoX user category `general` for all six environments; account identities are deliberately omitted.

## Oracle configuration metadata

The DOU describes configuration as coming from both server-side configuration files and Oracle metadata. It lists these configuration object groups:
- Connection-related settings and server/broker connection state.
- Engine settings and Prisma engine tuning.
- Engine monitoring intervals and error tracking.
- Engine-instance assignments and AMQP connection associations.
- Per-instance HDFS/Hive settings.

The object inventory is in [13_sri_metadata_model_reference.md](13_sri_metadata_model_reference.md). Some connection objects may hold credentials or authentication settings; do not inspect or expose those values through ReStat.

## CIF Tranche 2 reply routing (ACC)

Source: Jira STXAD-63368, comment 2026-08-10 (change applied 2026-08-07). `broker.forbiddenResponseQueues.N` lists queues on which the engine must **not** send replies; it does not stop consumption. Context and open questions: [03_environments.md](03_environments.md#cif-purpose-and-tranche-model-acc).

**CIF — `engine.cfg_cif_acc`** (no replies on DG.01/.02):
```
broker.forbiddenResponseQueues.1=broadcast.StoreRequestDataGroup.01
broker.forbiddenResponseQueues.2=broadcast.StoreRequestDataGroup.02
broker.forbiddenResponseQueues.3=request_be.STATISTIX_CIF.PRISMA_AE.DataGroup.01
broker.forbiddenResponseQueues.4=request_be.STATISTIX_CIF.PRISMA_AE.DataGroup.02
broker.forbiddenResponseQueues.5=request_be.STATISTIX_CIF.PRISMA_CE.DataGroup.01
broker.forbiddenResponseQueues.6=request_be.STATISTIX_CIF.PRISMA_CE.DataGroup.02
broker.forbiddenResponseQueues.7=DataGroup.
broker.forbiddenResponseQueues.8=request.
broker.forbiddenResponseQueues.9=broadcast.STATISTIX_CIF.StoreRequestDataGroup.01
broker.forbiddenResponseQueues.10=broadcast.STATISTIX_CIF.StoreRequestDataGroup.02
```

**Standard — `engine.cfg_sri_acc`** (no replies on DG.03):
```
broker.forbiddenResponseQueues.1=broadcast.STSTX_PRISMA.StoreRequestDataGroup.03
broker.forbiddenResponseQueues.2=broadcast.StoreRequestDataGroup.03
broker.forbiddenResponseQueues.3=request_be.STSTX_PRISMA.PRISMA_AE.DataGroup.03
broker.forbiddenResponseQueues.4=request_be.STSTX_PRISMA.PRISMA_CE.DataGroup.03
```
**Matching (code-confirmed 2026-11-17, `PrismaEngineMessageHandlerThread`):** each entry is compared case-insensitively as a **prefix** (`startsWith`) of the message's `JMSDestination`. On a match only the reply is skipped; the message is still fully processed. `STSTX_PRISMA` is the real standard exchange (observed in `PRISMA_ACC.log` 2026-11-12: `broadcast.STSTX_PRISMA.StoreRequestDataGroup.01`, `request_be.STSTX_PRISMA.PRISMA_AE.DataGroup.01`).

**Git vs the lists above (seen in PR STX.SRI #731, 2026-11):** the repo ACC files differ from the Jira-sourced lists. `engine.cfg_cif_acc` uses narrower entries (`DataGroup.01`/`.02`, `request.PRISMA_`, `request.HEDGEHOG`, plus `broadcast.STATISTIX_CIF.HEDGEHOG.DataGroup.`), keeps DG.03 entries 14–18 commented, and has `amqp.consumer.rateLimiter.persecond=05` **active**. `engine.cfg_sri_acc` adds entry 5 `DataGroup.03` and `amqp.consumer.receiveTimeout=60000`. These ACC files were not in the #731 package; live ACC content is unverified against git.

Changing these lists is state-changing (engine restart, DevOps/AccOps-owned).

## CIF Tranche 2 reply routing (SIMU)

Source: PR STX.SRI #731, Jira STXAD-66065 (deployed, closed 2026-11-14 06:46 CET), package `/dwh/SRI/16.0.66065RC0`. User-confirmed 2026-11-17 that the deployed SIMU config is correct. Same matching rule as ACC.

> **Status 2026-11-17: rolled back in SIMU** by the lead after SIMU CIF Main failed to reply on DG.03 (STXAD-65668; see [03_environments.md](03_environments.md#cif-purpose-and-tranche-model-acc)). The lists below describe the activated state; confirm the live SIMU config before relying on them. SIMU CIF runs on `dwhsas31`; its metadata connection is wallet alias `CIF_SRI_CIF_SIM`, user `CIF_SRI`.

**CIF — `engine.cfg_cif_sim`** (no replies on DG.01/.02; replies on DG.03). Entries 1, 2, 12, 13 seen in the diff; 3–11 taken from the identical block in the git `engine.cfg_cif_acc`:
```
#handled exclusively by standard engine:
broker.forbiddenResponseQueues.1=request_be.STATISTIX_CIF.PRISMA_AE.DataGroup.01
broker.forbiddenResponseQueues.2=request_be.STATISTIX_CIF.PRISMA_AE.DataGroup.02
broker.forbiddenResponseQueues.3=request_be.STATISTIX_CIF.PRISMA_CE.DataGroup.01
broker.forbiddenResponseQueues.4=request_be.STATISTIX_CIF.PRISMA_CE.DataGroup.02
broker.forbiddenResponseQueues.5=DataGroup.01
broker.forbiddenResponseQueues.6=DataGroup.02
broker.forbiddenResponseQueues.7=request.PRISMA_
broker.forbiddenResponseQueues.8=request.HEDGEHOG
broker.forbiddenResponseQueues.9=broadcast.StoreRequestDataGroup.01
broker.forbiddenResponseQueues.10=broadcast.StoreRequestDataGroup.02
broker.forbiddenResponseQueues.11=broadcast.STATISTIX_CIF.StoreRequestDataGroup.01
broker.forbiddenResponseQueues.12=broadcast.STATISTIX_CIF.StoreRequestDataGroup.02
broker.forbiddenResponseQueues.13=broadcast.STATISTIX_CIF.HEDGEHOG.DataGroup.
# mastering TTSaves (commented out = CIF replies on DG.03):
#broker.forbiddenResponseQueues.14=request_be.STATISTIX_CIF.PRISMA_AE.DataGroup.03
#broker.forbiddenResponseQueues.15=request_be.STATISTIX_CIF.PRISMA_CE.DataGroup.03
#broker.forbiddenResponseQueues.16=DataGroup.03
#broker.forbiddenResponseQueues.17=broadcast.StoreRequestDataGroup.03
#broker.forbiddenResponseQueues.18=broadcast.STATISTIX_CIF.StoreRequestDataGroup.03
```

**Standard — `engine_Wallet.cfg_sri_sim`** (no replies on DG.03; list newly added by #731):
```
broker.forbiddenResponseQueues.1=broadcast.STSTX_PRISMA.StoreRequestDataGroup.03
broker.forbiddenResponseQueues.2=broadcast.StoreRequestDataGroup.03
broker.forbiddenResponseQueues.3=request_be.STSTX_PRISMA.PRISMA_AE.DataGroup.03
broker.forbiddenResponseQueues.4=request_be.STSTX_PRISMA.PRISMA_CE.DataGroup.03
broker.forbiddenResponseQueues.5=DataGroup.03
```

Other changes in the same package:
- Standard SIMU gained `broker.queuesForWhatifEngine= 2` and `api.server.activate=false`; the consumer rate limiter stays commented in both SIMU files.
- One-time metadata scripts 372/373 ran on `SRI_SIM` and `CIF_SRI`: `F_SRI_BUSINESS_OBJ_ATTR.is_partition` 1 → 0 for `BT_START_DATE`/`BT_END_DATE` of BenchmarkPortfolioEcc (`SRI_BUSINESS_OBJECT_ID` 327019) and SyntheticPortfolioHbtEcc (327013). Unrelated to reply routing.

## JVM runtime and JDK (confirmed facts)

Confirmed from the ACC MAIN engine on `dwhdas26`, 2026-10-12. Reconfirm per host/engine; JDK selection can differ by engine and release.

- **ACC MAIN (`PRISMA_ACC`) runs Azul Zulu `11.0.28+6-LTS`** (from the ZGC log `gc,init` "Version:" line). ZGC is active, so any claim of Java 8 for this engine is wrong — **`-XX:+UseZGC` cannot start on Zulu 8** (ZGC is JDK 11+). Zulu 8 is also installed on the host **for HDFS compatibility only**, which is a common source of "we use Java 1.8" confusion.
- **JDK selection is PATH-based:** `sri_env.sh` / `sri_env.sh_sri_<env>` set `JAVA_LOCATION=java` (not an absolute path), so the engine uses whatever `java` resolves to on the launching user's (`infa64`) PATH. A different login (e.g. a personal CyberArk account) may have **no `java` on PATH** — that is why `java -version` fails in an interactive shell even though the engine runs fine. Prefer verifying via the running process or the gc log, not the interactive shell.
- **How to confirm the real JDK (non-privileged):** the engine enables `-Xlog:gc*:file=./log/PRISMA_ACC_gc.log` (in `/infa_files/Scripts/SRI/logs`, with `.0`–`.4` rotations). `grep -m1 "Version:" PRISMA_<ENGINE>_gc.log` gives the exact release. `/proc/<pid>/exe` is usually **permission-denied** to other users (engine runs as `infa64`/group `STX_ACC`).
- **ZGC memory behavior:** ZGC colored-pointer multi-mapping makes RSS appear ~3× `Xmx`. `-XX:+AlwaysPreTouch` commits that upfront at startup; removing it makes RSS grow on demand with the working set. ACC MAIN actual heap peak is ~2.6 GB against `Xmx32G`, so the heap is heavily over-provisioned relative to use.
- **Observed ACC MAIN JVM flags:** `-XX:+UseZGC -XX:ConcGCThreads=8 -XX:ZCollectionInterval=15 -XX:ZAllocationSpikeTolerance=5 -XX:ReservedCodeCacheSize=512m -XX:+HeapDumpOnOutOfMemoryError`; `-XX:+AlwaysPreTouch` was **removed 2026-10-09**. `-XX:SoftMaxHeapSize` is **not valid on JDK 11** (needs 13+); Generational ZGC needs 21+.
- Config files: `sri_env.sh_sri_<env>` holds `JAVA_VM_OPTIONS_<ROLE>` and `MAX_MEMORY_<ROLE>` (e.g. `MAX_MEMORY_MAIN`). ACC `sri_env.sh_sri_acc` / CIF `sri_env.sh_cif_acc`. Edits here are **state-changing** (require engine restart) and ACC/PROD are **DevOps/AccOps-owned** — propose via deployment request with rollback, never apply ad hoc.

## ACC engine tuning baseline (`dwhdas26`, confirmed 2026-10-12)

> **Host moved:** ACC standard engines moved to `dwhaas01` on 2026-10-22 (memory issue). This baseline was captured on the former host `dwhdas26`; reconfirm all values on `dwhaas01`, as a memory-driven move may coincide with changed heap/GC settings.

Non-secret values read from `sri_env.sh_sri_acc`, `engine.cfg_sri_acc`, `connectionPooler.cfg`, and the MAIN gc log. Credentials, wallet alias, `secretPath`, emails, and proxy values were present but are intentionally excluded. These are a dated baseline; reconfirm before acting.

**Per-engine memory / GC (`sri_env.sh_sri_acc`):**
| Engine | Xms | Xmx | GC | AlwaysPreTouch | Map class |
|--------|-----|-----|----|----------------|-----------|
| MAIN (`PRISMA_ACC`) | 16G | 32G | ZGC | removed 2026-10-09 | `PrismaEngine` |
| SNAP (`PRISMA_ACC_SNAP`) | 4G | 8G | **Shenandoah since 2026-11-05** (was ZGC) | **removed 2026-11-05** | `PrismaEngine_Step1` |
| LIVE (`PRISMA_ACC_LIVE`) | 4G | 8G | default (G1 on JDK11) — `JAVA_VM_OPTIONS_LIVE` commented out | n/a | `PrismaEngine_Step1` |
| WHATIF (`PRISMA_ACC_WHATIF`) | 4G | 8G | default (G1) — VM options commented out | n/a | `PrismaEngine` |

MAIN ZGC flags: `-XX:+UseZGC -XX:ConcGCThreads=8 -XX:ZCollectionInterval=15 -XX:ZAllocationSpikeTolerance=5 -XX:ReservedCodeCacheSize=512m -XX:+HeapDumpOnOutOfMemoryError`, gc logging `-Xlog:gc*:file=./log/PRISMA_ACC_gc.log:...:filecount=5,filesize=100m`. SNAP never had the extra ZGC tuning flags (confirmed on `dwhaas01` 2026-11-04); its current line is in [ACC SNAP: ZGC to Shenandoah](#acc-snap-zgc-to-shenandoah-2026-11-05). All four engines share `CFG_FILE=./cfg/engine.cfg_sri_acc`.

**`engine.cfg_sri_acc` tuning knobs (non-secret):**
- `snapLive.MaxSnapParallelRequest=1` (snapshots serialized; DEV uses 5).
- Logging: `logging.storeRequest=true`, `logging.sriRequest=true`, `logging.printMessageReplyContent=false`, `repository.jdbcLogging=false`, **`debugMessageContent=true`** (verbose; logs message content).
- `repository.connectionPooling=true`, pool cfg `./cfg/connectionPooler.cfg`.
- Watchdog: `watchdog.boql.timeOverLimit=1000` (ms), `watchdog.gpb.timeoutNormal=1000` (ms), `watchdog.gpb.timeoutAdditional=60` (s).
- Monitoring: `monitoring.intervalMs=150000`, `monitoring.requests.timeframeMs=400000` (hence "last 400 seconds" stats).
- `broker.acknowledgeMessages=true`, `broker.amqpVersion=amqp10`, `environment.constant=NON_DEV_ENV`, `environment.checkModelVersion=true`, `hdfs.isUsed=false`, `api.server.activate=false`.

**`connectionPooler.cfg` (two pools):**
- `repository`: `maxActive=350, initialSize=10, maxWait=10000, minEvictableIdleTimeMillis=120000, removeAbandoned=false`.
- `bo` (business object): `maxActive=340, initialSize=20, maxWait=50000, removeAbandoned=false`.

**GC performance observation:** the MAIN gc log's "Allocation Stall" lines are ZGC's **periodic statistics-table rows** (printed ~every 10 s), not stall events — the values are `0.000 / 0.000 ms` and `0 / 0 ops/s`, i.e. **zero actual allocation stalls** (confirmed 2026-10-12, ~22,451 s uptime). A `grep -c "Allocation Stall"` counts the stat label, not occurrences, and will mislead — to find real stalls, look for `Allocation Stall (<thread>) <n>ms` with a non-zero value. GC is therefore **not** the latency driver here. Request latency from MONITORING is bimodal (~25–50 ms vs ~400–530 ms, bursts to ~736 ms) with zero errors; since GC is clean, the slow windows point to **Oracle (query/fetch durations) or request-type mix**, not the JVM.

> **Caveat (found 2026-11-04):** until 2026-11-05 CIF MAIN also wrote into `PRISMA_ACC_gc.log` (see [shared GC log files](#shared-gc-log-files-acc-and-cif-fixed-2026-11-05)). The 2026-10-12 GC observation above may include CIF MAIN data; treat it as unverified for ACC MAIN.

## ACC SNAP: ZGC to Shenandoah (2026-11-05)

Status: **test, pending observation** (tracker row 15). Times CET (server time; IST = CET + 4:30).

**Why:** on Zulu 11 ZGC never uncommits heap (needs JDK 13+), `AlwaysPreTouch` touched the heap at start, and ZGC multi-mapping inflated RSS to ~25 GB for `Xmx8G`. SNAP live data is only ~0.7–1.5 GB.

**Active line (`sri_env.sh_sri_acc`, deployed 2026-11-05 14:29 via git/descriptor; rollback copy `sri_env.sh_sri_acc.ja_20261105_142929`):**
```sh
JAVA_VM_OPTIONS_SNAP="-XX:+HeapDumpOnOutOfMemoryError  -XX:+UnlockExperimentalVMOptions -XX:+UseShenandoahGC -XX:ShenandoahGCHeuristics=adaptive -XX:ShenandoahUncommitDelay=120000 -Xlog:gc*:file=./log/PRISMA_ACC_SNAP_gc.log:time,uptime:filecount=5,filesize=100m"
```
Unchanged: `Xms4G/Xmx8G`, `JAVA_LOCATION=java`, GC log path. Shenandoah does not uncommit below `Xms`.

| Evidence | ZGC (PID 2590810, before) | Shenandoah (PID 575978, from 2026-11-05 15:07:58) |
|----------|---------------------------|------------------------------------------------------|
| RSS | ~25.3 GB (26,570,400 KB) | ~1.6 GB at start, ~4.8 GB after 15 h (VmHWM ~7.7 GB) |
| Heap behaviour | peak 7,884M before GC, max live 1,494M, never returned | peak committed 7,276M (16:29:57), uncommitted to 6,996M (16:31), 5,252M (17:58), 4,096M floor by 18:40 |
| Pauses / stalls | 0 real allocation stalls | max 18.6 ms; 0 Degenerated/Full |
| Max request average | 5.9 s / 4.0 s / 6.2 s (Nov 2/3/4) | 6.4 s (Nov 5 19:48, 128 requests) |

Useful Shenandoah log strings: `Using Shenandoah`, `Trigger:`, `Concurrent cleanup A->B(committed)`, `Concurrent uncommit`, `Pause Init Mark`, and warning signs `Degenerated GC` / `Pause Full`. All `Trigger: Time since last GC ... guaranteed interval` = idle 5-minute cycle, not memory pressure.

**DEV note:** DEV engines default to **Zulu 17 + ParallelGC** (`sri_env.sh_sri_dev`), unlike ACC (Zulu 11). The DEV engine-5 Shenandoah override (Zulu 11) was reverted on 2026-11-05.

## Shared GC log files: ACC and CIF (fixed 2026-11-05)

- **Confirmed 2026-11-04:** `sri_env.sh_cif_acc` lines 33/40 reused `./log/PRISMA_ACC_gc.log` and `./log/PRISMA_ACC_SNAP_gc.log`. Logs on `dwhaas01` and `dwhaas03` are the same NFS share (`dwhafs01:/STXDATA/ACC/OB`), so CIF MAIN/SNAP and ACC MAIN/SNAP interleaved and rotated the same files.
- **Fix:** CIF now writes `PRISMA_CIF_MAIN_gc.log` / `PRISMA_CIF_SNAP_gc.log` (CIF SNAP from 2026-11-05 15:09:20, CIF MAIN from 15:09:28; ZGC unchanged). Older `PRISMA_ACC*_gc.log.N` rotations may still contain CIF lines.
- **How to separate writers in any GC log:** JVM start = line timestamp minus uptime; match it to `ps -o lstart` on each host:
  ```sh
  for f in <GC_LOG> <GC_LOG>.[0-4]; do
    for l in "$(head -n 1 "$f")" "$(tail -n 1 "$f")"; do
      echo "$l" | awk -v f="$f" -F'[][]' '{t=$2; u=$4; sub(/s$/,"",u); gsub(/[-T:]/," ",t); s=mktime(substr(t,1,19))-int(u); print f, "JVM start ~", strftime("%Y-%m-%d %H:%M:%S",s)}'
    done
  done
  ```

## How to use this reference in log analysis

- Compare a reported timeout with the environment-specific baseline only as a hypothesis; first establish the active property, units, and deployed configuration version.
- For startup/connection errors, distinguish repository/JDBC connectivity from AMQP broker/queue connectivity.
- For slow or hanging requests, correlate watchdog/monitoring settings with timestamps and request logs; a threshold is not proof of root cause.
- For queue redelivery or backlog, verify acknowledgement behavior and consumer timeout in the active environment. Do not advise changing acknowledgement settings without an approved test plan.
- Do not use this file to infer a current configuration or reveal how to authenticate to an environment.
