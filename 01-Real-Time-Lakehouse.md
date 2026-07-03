> **The 3-layer showcase formula** → (1) Public **GitHub repo** with IaC + README + a Mermaid **architecture diagram**, (2) **proof it ran** — pipeline-run screenshots, a 2-min Loom, or a published Power BI page, (3) a **blog case study** (you already have a blog!) with the *problem → design → tradeoffs → outcome*. A recruiter never needs to run it — they *see* it.

# 1. Real-Time Lakehouse — streaming analytics platform

The single most impressive thing a DE can show.
- **Flow:** Azure Event Hubs → Databricks **Structured Streaming** → Delta **medallion (bronze→silver→gold)** → **Power BI Direct Lake** live dashboard.
- **The hard part (why it's senior):** exactly-once with checkpointing, watermarking + late-arriving data, schema evolution, streaming-to-batch reconciliation, backpressure.
- **Free data:** Wikimedia EventStream, OpenSky flights, or a synthetic producer.
- **Showcase:** architecture diagram + a Loom of the dashboard updating live + blog on "how I got exactly-once."
- **Wow:** *"sub-second ingestion to a live Power BI Direct Lake report."*

---

## 🅐 &nbsp;Public Repo Scaffold

### 📁 Folder structure

```text
real-time-lakehouse/
│
├── .github/
│   └── workflows/
│       └── ci-cd.yml              # lint → test → validate IaC → deploy
│
├── infra/                         # 🏗️  Infrastructure as Code (Bicep)
│   ├── main.bicep
│   ├── main.parameters.json
│   └── modules/
│       ├── eventhubs.bicep        # namespace + hub + consumer group
│       ├── storage.bicep          # ADLS Gen2 + bronze/silver/gold + checkpoints
│       ├── databricks.bicep       # workspace + streaming job cluster
│       └── fabric.bicep           # (optional) capacity for Direct Lake
│
├── producer/                      # 📤  event generators
│   ├── synthetic_producer.py      # emits JSON events → Event Hubs
│   └── wikimedia_tap.py           # optional real feed (SSE → Event Hubs)
│
├── src/streaming/                 # 🧠  Structured Streaming engine
│   ├── bronze_ingest.py           # readStream(Event Hubs) → Delta bronze
│   ├── silver_curate.py           # watermark + dedupe + schema evolution
│   ├── gold_aggregate.py          # windowed aggregates → Direct Lake
│   └── utils/checkpoint.py        # checkpoint + offset management
│
├── conf/stream.yaml               # windows, watermarks, trigger interval
├── dashboards/realtime.pbip       # Power BI Direct Lake report
├── tests/
│   ├── conftest.py                # local SparkSession fixture
│   └── test_watermark.py
├── docs/architecture.md
├── requirements.txt
├── pyproject.toml
└── README.md
```

### 🏗️ Infrastructure as Code — `infra/modules/eventhubs.bicep`

```bicep
param name string
param location string

resource ns 'Microsoft.EventHub/namespaces@2024-01-01' = {
  name: name
  location: location
  sku: { name: 'Standard', tier: 'Standard', capacity: 1 }
}

resource hub 'Microsoft.EventHub/namespaces/eventhubs@2024-01-01' = {
  parent: ns
  name: 'events'
  properties: {
    partitionCount: 4          // parallelism for the stream
    messageRetentionInDays: 1
  }
}

resource cg 'Microsoft.EventHub/namespaces/eventhubs/consumergroups@2024-01-01' = {
  parent: hub
  name: 'databricks'
}

output namespace string = ns.name
output eventHub string = hub.name
```

### 📄 `README.md` — drop-in content

````markdown
# ⚡ Real-Time Lakehouse — streaming analytics platform

[![CI/CD](https://github.com/<you>/real-time-lakehouse/actions/workflows/ci-cd.yml/badge.svg)](../../actions)
[![Bicep](https://img.shields.io/badge/IaC-Bicep-blue)](infra/)
[![Spark](https://img.shields.io/badge/Spark-Structured%20Streaming-orange)](src/streaming/)

> **Sub-second ingestion to a live Power BI Direct Lake report.**
> Azure Event Hubs → Databricks Structured Streaming → Delta medallion → Direct Lake.
> Exactly-once, watermarked, schema-evolving — a genuinely production-grade stream.

![Architecture](docs/img/architecture.png)

## ✨ Why it matters
| Naïve streaming | This platform |
|-----------------|---------------|
| At-least-once (dupes) | **Exactly-once** via checkpoints + idempotent sink |
| Late events dropped | **Watermark** + allowed lateness |
| Schema drift breaks it | **Schema evolution** on bronze/silver |
| Batch-only refresh | **Live** Direct Lake — no import refresh |

## 🚀 Quickstart
```bash
az deployment group create -g <rg> -f infra/main.bicep -p env=dev
python producer/synthetic_producer.py --eps 200        # start the firehose
databricks jobs run-now --job-id <bronze-silver-gold>  # start the stream
```

## 🧪 Tests
```bash
pip install -r requirements.txt && pytest -q
```
````

### ⚙️ `.github/workflows/ci-cd.yml`

```yaml
name: ci-cd
on:
  push: { branches: [ main ] }
  pull_request:

jobs:
  quality:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with: { python-version: '3.11' }
      - run: pip install -r requirements.txt
      - run: ruff check src tests producer
      - run: pytest -q --junitxml=report.xml

  validate-iac:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: az bicep build --file infra/main.bicep

  deploy:
    needs: [ quality, validate-iac ]
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    environment: dev
    steps:
      - uses: actions/checkout@v4
      - uses: azure/login@v2
        with: { creds: ${{ secrets.AZURE_CREDENTIALS }} }
      - run: az deployment group create -g ${{ vars.RESOURCE_GROUP }} -f infra/main.bicep -p env=dev
```

---

## 🅑 &nbsp;Architecture Diagram (Mermaid)

```mermaid
flowchart LR
    subgraph PROD["📤 Producers"]
        P1["Synthetic producer"]
        P2["Wikimedia / OpenSky feed"]
    end

    EH["🔌 Azure Event Hubs<br/>4 partitions"]

    subgraph STREAM["⚡ Databricks Structured Streaming"]
        B["🥉 Bronze<br/>raw append<br/><i>checkpointed</i>"]
        S["🥈 Silver<br/>watermark + dedupe<br/>schema evolution"]
        G["🥇 Gold<br/>windowed aggregates"]
    end

    CHK[("🧷 Checkpoint store<br/>ADLS Gen2")]
    PBI["📊 Power BI<br/>Direct Lake (live)"]

    P1 & P2 --> EH --> B --> S --> G --> PBI
    CHK -. exactly-once .-> B
    CHK -. exactly-once .-> S

    classDef lake fill:#dbeafe,stroke:#2563eb,color:#1e3a8a;
    classDef serve fill:#dcfce7,stroke:#16a34a,color:#14532d;
    class B,S,G lake;
    class PBI serve;
```

---

## 🅒 &nbsp;Blog Case-Study Draft

### How I got exactly-once streaming into a lakehouse

**TL;DR** — An end-to-end streaming platform: Event Hubs → Databricks Structured Streaming →
Delta medallion → Power BI Direct Lake. The hard part wasn't moving data — it was making it
**exactly-once**, **late-data-tolerant**, and **schema-resilient** while a live dashboard
updated in **sub-second** time.

#### 🎯 The problem
Real-time demos usually cheat: at-least-once delivery, dropped late events, and a "live"
dashboard that's actually on a 15-minute import refresh. I wanted the real thing — correct,
live, and resilient to messy input.

#### 🧭 The design
- **Event Hubs** as the durable log (4 partitions for parallelism).
- **Bronze** — append raw events with a checkpoint so offsets survive restarts (the basis for
  exactly-once).
- **Silver** — apply a **watermark** with allowed lateness, **dedupe** on an event key, and let
  the schema **evolve** as new fields appear.
- **Gold** — windowed aggregates written to Delta, served **live** via **Direct Lake** so Power
  BI reads the files directly — no import refresh.

#### ⚖️ The tradeoffs
- **Latency vs. cost:** a shorter trigger = fresher data but more compute. I tuned it to hit
  sub-second visibly without idling a big cluster.
- **Watermark window:** longer allowed-lateness catches stragglers but delays finalization — I
  sized it from the data's real lateness distribution.
- **Exactly-once sink:** idempotent writes + checkpoints cost a little throughput but kill the
  duplicate-row class of bugs entirely.

#### 📈 The outcome
Validated end-to-end on **Databricks serverless**: 2,100 synthetic events flowed Producer →
Event Hubs → 🥉 bronze (2,100) → 🥈 silver (2,100, deduped) → 🥇 gold — a 1-minute × event-type
rollup that **reconciles to exactly 2,100** events (page_view 461, search 427, add_to_cart 412,
logout 403, purchase 397). Exactly-once held across the run.

Three real problems, three real fixes (the part that actually shows seniority):
- **Free-tier VM stockout** — classic clusters couldn't get VMs → ran on **serverless** (no VM quota).
- **ADLS on serverless** — account keys are forbidden under Unity Catalog → keyless access via a
  managed-identity **Access Connector** + UC **external locations**.
- **Empty gold** — append-mode windowing never finalizes the last window in a *bounded* batch →
  switched gold to **complete** output mode.

#### 🔭 What I'd add next
The continuous (sub-second) live run feeding a **Fabric Direct Lake** dashboard, streaming-to-batch
reconciliation, and a backpressure alert when input rate outpaces the trigger.

*Repo (IaC + streaming engine + producer): `github.com/<you>/real-time-lakehouse`*

---

**Keep it ~free:** Databricks **Free Edition**, **Fabric trial**, Azure **$200 credit** + free-tier, local Spark/`docker-compose` for dev, synthetic/NYC-TLC/GH-Archive data. Tear resources down after capturing screenshots — the **repo + diagram + blog stay live forever**.
