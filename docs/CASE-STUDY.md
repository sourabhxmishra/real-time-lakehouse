# 📝 Case Study — Building an exactly-once real-time lakehouse

**TL;DR** — An end-to-end streaming platform: Azure Event Hubs → Databricks Structured
Streaming → Delta medallion → Microsoft Fabric **Direct Lake** → Power BI. The hard part wasn't
moving data — it was making it **exactly-once**, **late-data-tolerant**, and
**schema-resilient**, then serving it **live** — all on a free-tier budget.

## 🎯 The problem
Real-time demos usually cheat: at-least-once delivery, dropped late events, and a "live"
dashboard that's actually on a 15-minute import refresh. I wanted the real thing — correct,
live, and resilient to messy input — and reproducible from Infrastructure as Code.

## 🧭 The design
- **Event Hubs** as the durable log (4 partitions for parallelism).
- **Bronze** — append raw events with a checkpoint so offsets survive restarts (the basis for
  exactly-once).
- **Silver** — apply a watermark with allowed lateness, dedupe on an event key, and let the
  schema evolve as new fields appear.
- **Gold** — a 1-minute × event-type rollup, served live via Fabric **Direct Lake** so Power BI
  reads the Delta files directly — no import refresh.

## ⚖️ The tradeoffs
- **Config vs. bespoke:** widgets + one reusable helper keep the notebooks generic and testable.
- **Watermark window:** longer allowed-lateness catches stragglers but delays finalization —
  sized from the data's real lateness.
- **Exactly-once sink:** idempotent writes + checkpoints cost a little throughput but eliminate
  the duplicate-row class of bugs.

## 🛠️ The real problems I hit (and fixed)
The part that actually shows seniority — four genuine problems, four fixes:

1. **Free-tier VM stockout** — classic Databricks clusters couldn't get VMs in-region.
   **Fix:** ran on **serverless** compute (no VM quota, no stockout).
2. **ADLS on serverless** — account keys are forbidden under Unity Catalog.
   **Fix:** keyless access via a managed-identity **Access Connector** + UC **storage
   credential** + **external locations**.
3. **Empty gold** — append-mode windowed aggregation never finalizes the last window in a
   *bounded* batch, so gold came out empty. **Fix:** switched gold to **complete** output mode.
4. **Fabric trial "invisible"** — the REST `/capacities` endpoint doesn't list trial capacities
   (false negative). **Fix:** found the `FTL4` trial capacity via the Power BI **admin** API and
   drove workspace / lakehouse / shortcut creation from there.

## 📈 The outcome
Validated end-to-end on Databricks serverless: **2,100** synthetic events flowed
Producer → Event Hubs → 🥉 bronze (2,100) → 🥈 silver (2,100, deduped) → 🥇 gold — a
1-minute × event-type rollup that **reconciles to exactly 2,100** events (page_view 461,
search 427, add_to_cart 412, logout 403, purchase 397). Exactly-once held across the run, and
the gold table serves a **live Direct Lake** Power BI dashboard.

## 🎓 What I learned
- **Serverless is the free-tier escape hatch** for compute-capacity walls — and Unity Catalog
  external locations are the clean, keyless way to reach your own lake from it.
- **Streaming output modes are a correctness decision**, not a detail: append vs complete
  changes whether a bounded batch emits at all.
- **Fabric Direct Lake over a OneLake shortcut** gives a live dashboard on data that never
  leaves your ADLS — no copy, no refresh.
- **Cost discipline is a design constraint**: keep only storage on, spin up metered compute for
  a run, tear it down, and let the repo + screenshots be the lasting artifact.

## 🔭 What I'd add next
The continuous (sub-second) live run, streaming-to-batch reconciliation, and a backpressure
alert when input rate outpaces the trigger.

---

*Repo: <https://github.com/sourabhxmishra/real-time-lakehouse>*
