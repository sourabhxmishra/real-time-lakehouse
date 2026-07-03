# ⚡ Real-Time Lakehouse — streaming analytics on Azure

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml)
![IaC](https://img.shields.io/badge/IaC-Bicep-blue)
![Spark](https://img.shields.io/badge/Spark-Structured%20Streaming-orange)
![Delta](https://img.shields.io/badge/Storage-Delta%20Lake-brightgreen)

> **Streaming ingestion → Delta medallion → a live Power BI Direct Lake dashboard.**
> Azure Event Hubs → Databricks **Structured Streaming** (serverless) → Delta **medallion** (bronze → silver → gold) → **Fabric Direct Lake** → Power BI.
> Exactly-once, watermarked, and schema-evolving — a genuinely production-grade stream, not a toy demo.

📖 **Docs:** [Step-by-step build](docs/WALKTHROUGH.md) · [Case study & lessons learned](docs/CASE-STUDY.md)

---

## 🗺️ Architecture

```mermaid
flowchart LR
    subgraph PROD["📤 Producer"]
        P["synthetic_producer.py<br/>JSON clickstream events"]
    end

    EH["🔌 Azure Event Hubs<br/>Kafka endpoint · 4 partitions"]

    subgraph DBX["⚡ Databricks — Structured Streaming"]
        B["🥉 Bronze<br/>raw append<br/><i>checkpointed → exactly-once</i>"]
        S["🥈 Silver<br/>parse · watermark<br/>dedupe · schema evolution"]
        G["🥇 Gold<br/>1-min windowed metrics"]
    end

    CK[("🧷 Checkpoints<br/>ADLS Gen2")]
    OL["🌊 Fabric OneLake<br/>shortcut → Direct Lake"]
    PBI["📊 Power BI<br/>live dashboard"]

    P --> EH --> B --> S --> G --> OL --> PBI
    CK -. exactly-once .-> B
    CK -. exactly-once .-> S

    classDef lake fill:#dbeafe,stroke:#2563eb,color:#1e3a8a;
    classDef serve fill:#dcfce7,stroke:#16a34a,color:#14532d;
    class B,S,G lake;
    class OL,PBI serve;
```

---

## 🧠 Why it's senior (not a toy)

| Concern | How it's handled |
|---------|------------------|
| **Exactly-once** | Structured Streaming **checkpoints** on every stage — offsets survive restarts |
| **Late & duplicate data** | Event-time **watermark** (10 min) + `dropDuplicates` |
| **Schema drift** | `mergeSchema` on the silver write — new fields evolve instead of breaking |
| **Secrets** | AAD-first auth; keys/connection strings live in **Databricks secrets**, never in code |
| **Reproducibility** | 100% **Bicep** IaC + parameterized notebooks |
| **Serverless + Unity Catalog** | runs on **serverless** (no VM quota); ADLS reached via **UC external locations** — keyless |

---

## ✅ Results — proof it ran

**Live Direct Lake dashboard** — Power BI reading the gold table straight from OneLake (no import, no refresh):

![Live Power BI Direct Lake dashboard](docs/img/dashboard.png)

Validated end-to-end on **Databricks serverless** (batch `availableNow` mode). Row counts **reconcile exactly** across the medallion:

| Stage | Rows | |
|-------|------|--|
| Producer → Event Hubs | 2,100 | synthetic clickstream |
| 🥉 Bronze | 2,100 | Kafka → Delta, exactly-once |
| 🥈 Silver | 2,100 | parsed · deduped · schema-evolved |
| 🥇 Gold | 5 | 1-min × event-type rollup |

**Gold rollup** (Σ events = **2,100** — reconciles to the source):

| event_type | events | revenue | users |
|------------|-------:|--------:|------:|
| page_view | 461 | $59,668.94 | 421 |
| search | 427 | $52,328.07 | 430 |
| add_to_cart | 412 | $52,921.54 | 388 |
| logout | 403 | $52,193.35 | 401 |
| purchase | 397 | $48,010.38 | 388 |

**Serverless run** — bronze → silver → gold, every task green and on serverless compute (no VMs):

![Databricks serverless medallion run](docs/img/databricks-run.png)

### 🛠️ Solved along the way (engineering judgment)

- **Free-tier VM stockout** — classic Databricks clusters couldn't get VMs → ran on **serverless** (no VM quota, no stockout).
- **ADLS on serverless** — account keys are forbidden under Unity Catalog → keyless access via a managed-identity **Access Connector** + UC **storage credential** + **external locations**.
- **Empty gold** — append-mode windowed aggregation never finalizes the last window in a *bounded* batch → switched gold to **complete** output mode (emits every window; ideal for a current-state dashboard).

---

## 🧱 Tech stack

Azure Event Hubs · Azure Databricks (PySpark Structured Streaming, **serverless**) · **Unity Catalog** external locations · Delta Lake on ADLS Gen2 · Microsoft Fabric (Direct Lake) · Power BI · Bicep · GitHub Actions

---

## 📁 Repo structure

```text
real-time-lakehouse/
├── infra/                     # Bicep IaC
│   ├── main.bicep             # foundation: ADLS Gen2 medallion (always-on, ~$0)
│   ├── modules/storage.bicep
│   ├── eventhubs.bicep        # on-demand streaming source
│   ├── databricks.bicep       # on-demand workspace (serverless-capable)
│   └── uc-access.bicep        # Unity Catalog access connector + role (keyless ADLS)
├── producer/
│   ├── synthetic_producer.py  # emits JSON events to Event Hubs (AAD or conn-str)
│   └── requirements.txt
├── src/streaming/             # Databricks notebooks
│   ├── common.py              # shared config, paths, secrets, Event Hubs Kafka options
│   ├── bronze_ingest.py       # Kafka → Delta bronze
│   ├── silver_curate.py       # parse · watermark · dedupe · schema evolution
│   └── gold_aggregate.py      # 1-min windowed metrics
├── jobs/                      # serverless RunSubmit specs (bronze→silver→gold)
│   ├── batch-verify.job.json
│   └── gold-verify.job.json
├── scripts/                   # on-demand cost control + verification
│   ├── eventhubs-up.ps1 / eventhubs-down.ps1
│   ├── databricks-up.ps1 / databricks-down.ps1
│   └── verify_gold.py         # read medallion tables locally via delta-rs
└── .github/workflows/ci.yml   # lint producer + build all Bicep
```

---

## 💸 Cost discipline

Only the **ADLS Gen2 storage** stays deployed (a few cents). Everything metered — **Event Hubs** and **Databricks clusters** — is created **only** for a live run and **torn down immediately** after. The up-scripts refuse to run under a corporate identity.

```powershell
# Deploy the foundation once (near-zero cost)
az group create -n rg-rtlakehouse-dev -l eastus2
az deployment group create -g rg-rtlakehouse-dev -f infra/main.bicep -p env=dev
```

### Go-live run (only when you want the live demo)

> **This repo was validated on Databricks _serverless_** (free-tier VMs were stocked out): submit
> `jobs/batch-verify.job.json` and verify with `scripts/verify_gold.py` — no cluster needed. The
> classic-cluster recipe below is the alternative when you have VM capacity.

```powershell
# 1) turn the metered resources ON
./scripts/eventhubs-up.ps1
./scripts/databricks-up.ps1

# 2) in the Databricks workspace:
#    - create a small single-node cluster with auto-terminate (~15 min)
#    - import src/streaming/*.py
#    - create secret scope 'rtlh' with: adls_account_key, eh_listen_conn
#    - set the notebook widget eh_namespace = <printed FQNS>
#    - run bronze_ingest → silver_curate → gold_aggregate

# 3) push events
python producer/synthetic_producer.py --fqns <ns>.servicebus.windows.net --eps 50 --seconds 180

# 4) capture screenshots / Loom, then turn everything OFF
./scripts/eventhubs-down.ps1
./scripts/databricks-down.ps1
```

---

## 🎓 What I learned

- **Serverless is the free-tier escape hatch** for VM capacity walls — and Unity Catalog external locations are the clean, keyless way to reach your own ADLS from it.
- **Streaming output mode is a correctness decision:** append vs complete decides whether a *bounded* batch emits at all.
- **Direct Lake over a OneLake shortcut** serves a live dashboard on data that never leaves ADLS — no copy, no import refresh.
- **Cost is a design constraint:** keep only storage on, spin metered compute up for a run, tear it down; the repo + screenshots are the lasting proof.

---

## 🗺️ Roadmap

- [x] **Phase A** — ADLS Gen2 medallion foundation
- [x] **Phase B** — Event Hubs + synthetic producer
- [x] **Phase C** — bronze → silver → gold streaming notebooks (serverless)
- [x] **Phase D** — Fabric OneLake shortcut → Direct Lake semantic model → Power BI
- [x] **Go-live** — end-to-end run + reconciled results + screenshots ✅
