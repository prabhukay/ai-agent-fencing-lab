# Two agents, one database change: a PostgreSQL experiment

Companion implementation for **Two AI Agents Try to Fix the Same Incident: Who Owns the Change?**

This is a reproducible engineering experiment using synthetic configuration data. It implements ownership grants, a guarded executor and durable operation receipts, then injects failures against an actual PostgreSQL server. It demonstrates established distributed-systems patterns; it does not introduce a new fencing algorithm.

## Run locally

The captured environment uses Python 3.13, PostgreSQL 18.6, psycopg 3.3.10 and macOS ARM64. The harness needs a POSIX system for `SIGSTOP`/`SIGCONT`. PostgreSQL 17 or newer is required for `transaction_timeout`.

```sh
python3 -m venv .venv
.venv/bin/python -m pip install --only-binary=:all: -r requirements.txt
.venv/bin/python experiments.py --repetitions 3 --output results/local-reproduction.json
```

The pinned `embedded-postgres` package supplies actual PostgreSQL executables. It is a third-party distribution, not a PostgreSQL project package. To use your own PostgreSQL installation, install psycopg and psutil, and set `LAB_PG_BIN` to its `bin` directory; the runtime still creates a new private cluster. The runner does not accept a database connection string and does not connect to an existing database.

The runtime creates a private temporary directory, initializes a new cluster, disables database TCP listening and uses a Unix socket. Database durability settings remain enabled. The one response-loss test opens a short-lived loopback TCP executor endpoint. All data is synthetic. On completion, the owned PostgreSQL server is stopped and its temporary cluster is removed. If stopping cannot be confirmed, cleanup preserves the data directory and raises an error.

## Files

| File | Purpose |
|---|---|
| `schema.sql` | Guard, desired configuration, receipts and recovery admission gate |
| `executor.py` | Ownership grants, transactionally guarded changes, receipt reads |
| `experiments.py` | Seven article scenarios, two timestamp variants and an idle-timeout check |
| `runtime.py` | Starts and stops only the disposable PostgreSQL cluster |
| `requirements.txt` | Exact dependency versions used for the captured run |
| `results/experiment-results.json` | Raw observations from the reviewed source revision |
| `RESULTS.md` | Human-readable findings derived from the captured run |
| `build_report.py` | Regenerates the report from the reviewed evidence and verifies source digests |
| `DESIGN.md` | Protocol assumptions and implementation decisions |

Each run records source SHA-256 digests, database version, isolation and timeout settings, actual outcomes, database timestamps, SQLSTATE values and elapsed times. It exits unsuccessfully on an assertion failure and preserves partial evidence. `results/experiment-results.json` is the reviewed run; use a different output path for your own reproduction.

## What the tests do

1. Pause an actual worker process with `SIGSTOP` while its lease is valid, wait for expiry, grant B a newer epoch, then resume A with `SIGCONT`. A must be rejected before B changes configuration.
2. Retry the same operation and verify identical historical receipts, one version increment and one receipt.
3. Reuse an identifier with different intent; verify rejection without mutation.
4. Submit a different operation with an outdated expected version; verify rejection.
5. Commit through a local TCP executor, then close its socket without sending a response. Verify client EOF, reconcile through the receipt and retry without another mutation.
6. Pause an admitted transaction under the guard. Let its lease expire, then attempt takeover with a 200 ms lock timeout. Verify timeout, release the admitted transaction and verify subsequent takeover.
7. Take a real three-table logical backup using `pg_dump`, commit a later operation, close admission, and restore with `psql`. Verify blocked grants/writes, missing receipt, externally retained issuance bound, invalidation of restored ownership, safe new epochs and rejection of an old request.
8. Force a guard-lock wait across lease expiry. The negative control uses `CURRENT_TIMESTAMP`; it is expected to admit the expired lease. A passing **test** here means the deliberately unsafe variant demonstrated the fault, not that the variant is safe.
9. Repeat the same timing scenario using `clock_timestamp()` and verify rejection. Both variants must show an actual PostgreSQL lock wait and transaction-start < deadline <= admission-time.
10. Leave an admitted transaction idle past a 200 ms database timeout. Verify SQLSTATE `25P03`, rollback and subsequent takeover. The recorded client observation occurs after a deliberate 500 ms pause; it is not a measurement of when the server terminated the session.

## Scope and limits

- Worker identities A/B/C are test inputs, **not authenticated principals**. The loopback endpoint is a fault fixture, not a deployable service.
- No LLM is called. These are the deterministic execution controls that an agent would call. No production connection pool is reconfigured.
- Every participating writer must use the same guard. Direct administrative SQL can bypass this Python-level protocol. Production database roles and API authorization are outside this prototype.
- Lease expiry controls admission, not cancellation of a transaction already admitted. New grants serialize behind that transaction.
- The negative clock mode is intentionally unsafe and exists only for the paired experiment.
- Recovery uses a logical dump of three tables, not physical recovery or PITR. The admission gate is deliberately excluded from the snapshot, all workers are stopped and no old operation is in flight during restore.
- The external issuance bound is a controlled fixture that records every grant in this experiment. It is not a crash-safe production epoch service. A restored receipt's absence cannot prove no earlier side effect occurred.
- The receipt and desired configuration are in one database transaction. Unfenced external APIs, multiple resources, authentication revocation, multi-node failures, disaster recovery of the issuance service and receipt retention are not tested.
- Local timings are observations of injected conditions, not throughput benchmarks, fleet-scale measurements or production guarantees.

The accompanying article is not included in this code-and-results repository.

## Primary references

- Martin Kleppmann, [How to do distributed locking](https://martin.kleppmann.com/2016/02/08/how-to-do-distributed-locking.html).
- PostgreSQL, [Explicit Locking](https://www.postgresql.org/docs/18/explicit-locking.html).
- PostgreSQL, [Date/Time Functions and Operators](https://www.postgresql.org/docs/18/functions-datetime.html).
- PostgreSQL, [Client Connection Defaults](https://www.postgresql.org/docs/18/runtime-config-client.html).
- Amazon Builders' Library, [Making retries safe with idempotent APIs](https://aws.amazon.com/builders-library/making-retries-safe-with-idempotent-APIs/).
- Psycopg, [Transactions management](https://www.psycopg.org/psycopg3/docs/basic/transactions.html).
- Runtime package: [embedded-postgres](https://github.com/kainpl/embedded-postgres).
