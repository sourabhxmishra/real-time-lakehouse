# 🛠️ Build Walkthrough — Real-Time Lakehouse

An end-to-end, reproducible build of a streaming lakehouse on Azure + Databricks +
Microsoft Fabric, with a live **Direct Lake** dashboard. Every step below was actually run;
the numbers reconcile and the screenshots are from the real deployment.

> **Cost discipline:** only ADLS storage stays deployed (pennies). Event Hubs + Databricks +
> Fabric are spun up for a run and torn down after. Total for the whole build: **a few dollars.**

---

## 🗺️ Architecture

```mermaid
flowchart LR
    P["synthetic_producer.py"] --> EH["Azure Event Hubs<br/>Kafka endpoint"]
    EH --> B["🥉 Bronze<br/>exactly-once"]
    B --> S["🥈 Silver<br/>watermark · dedupe · schema evolution"]
    S --> G["🥇 Gold<br/>1-min windowed metrics"]
    G -->|OneLake shortcut| OL["Fabric Lakehouse"]
    OL --> DL["Direct Lake<br/>semantic model"]
    DL --> RPT["📊 Power BI report"]

    classDef lake fill:#dbeafe,stroke:#2563eb,color:#1e3a8a;
    classDef serve fill:#dcfce7,stroke:#16a34a,color:#14532d;
    class B,S,G lake;
    class OL,DL,RPT serve;
```

---

## 0 · Prerequisites

| Tool | Purpose |
|------|---------|
| Azure CLI (`az`) | provision resources, auth |
| Python 3.11+ | run the producer + local verification |
| Databricks CLI | deploy notebooks + serverless jobs |
| A **personal** Azure subscription | never a corporate one |
| A Fabric trial (via a `*.onmicrosoft.com` work account) | Direct Lake serving |

```powershell
az login            # sign in with your personal account
az account show     # confirm it is NOT a corporate identity
```

---

## Phase A · Foundation (ADLS Gen2 medallion)

Deploy the resource group and a hierarchical-namespace storage account with the medallion
containers. **This is the only thing that stays on (≈ $0).**

```powershell
az group create -n rg-rtlakehouse-dev -l eastus2
az deployment group create -g rg-rtlakehouse-dev `
  -f infra/main.bicep -p env=dev
```

Creates `bronze`, `silver`, `gold`, `checkpoints` containers.

**Resource group** — Access Connector, Databricks, and Storage (Event Hubs is torn down after each run):

![Azure resource group](img/azure-rg.png)

**Medallion containers** in ADLS Gen2:

![ADLS Gen2 medallion containers](img/azure-containers.png)

---

## Phase B · Streaming source (Event Hubs + producer)

```powershell
./scripts/eventhubs-up.ps1        # Event Hubs Standard, 4 partitions
python producer/synthetic_producer.py --seconds 30 --eps 100   # ~2,100 events
```

The producer emits JSON clickstream events (`event_id`, `event_type`, `user_id`, `device`,
`amount`, `ts`) to the `events` hub.

---

## Phase C · The medallion on Databricks **serverless**

> Free-tier subscriptions hit VM capacity **stockouts** for classic clusters. The fix:
> **serverless** compute — no VMs to request. ADLS is reached through **Unity Catalog
> external locations** (no account keys on serverless).

```powershell
./scripts/databricks-up.ps1                       # workspace (Premium)
# UC access: Access Connector + storage credential + external locations
az deployment group create -g rg-rtlakehouse-dev -f infra/uc-access.bicep `
  -p storageAccountName=<storage>
# import notebooks + create secret scope, then run the serverless job:
databricks jobs submit --json @jobs/batch-verify.job.json
```

The job runs **bronze → silver → gold** as a bounded `availableNow` batch. Bronze reads the
Event Hubs Kafka endpoint (exactly-once via checkpoints); silver parses, watermarks and
dedupes with schema evolution; gold writes a per-minute × event-type rollup.

![Databricks serverless run — bronze → silver → gold all succeeded](img/databricks-run.png)

### Verify locally (no cluster needed)

```powershell
python scripts/verify_gold.py
```

```text
bronze: 2100 rows
silver: 2100 rows
gold:   5 rows        # 1-minute window × 5 event types
```

**Reconciliation** (Σ events = 2,100):

| event_type | events | revenue | users |
|------------|-------:|--------:|------:|
| page_view | 461 | $59,668.94 | 421 |
| search | 427 | $52,328.07 | 430 |
| add_to_cart | 412 | $52,921.54 | 388 |
| logout | 403 | $52,193.35 | 401 |
| purchase | 397 | $48,010.38 | 388 |

> **Gotcha solved:** append-mode windowed aggregation never finalizes the last window in a
> bounded batch → gold was empty. Switching gold to **complete** output mode fixed it.

---

## Phase D · Serving with Fabric **Direct Lake**

The gold Delta table lives in ADLS. Fabric reads it **live** via a **OneLake shortcut** — no
copy, no import refresh. Built entirely through the Fabric REST API:

1. **Workspace** on the trial capacity — `POST /v1/workspaces` + `assignToCapacity`.
2. **Lakehouse** — `POST /v1/workspaces/{id}/lakehouses`.
3. **ADLS connection** (account key) — `POST /v1/connections`.
4. **OneLake shortcut** `Tables/gold` → `abfss://gold@…/events_by_minute` —
   `POST /v1/workspaces/{id}/items/{lakehouseId}/shortcuts`.

The Fabric workspace with the Lakehouse, SQL endpoint, Direct Lake model and report:

![Fabric workspace items](img/fabric-workspace.png)

`gold` now appears as a table in the Lakehouse:

![Fabric Lakehouse with the gold OneLake shortcut](img/lakehouse-shortcut.png)

5. In the portal: **New semantic model** (Direct Lake) over `gold`, then **New report**.

![Live Power BI Direct Lake dashboard — events & revenue by event type](img/dashboard.png)

---

## Teardown (back to $0)

```powershell
./scripts/eventhubs-down.ps1
./scripts/databricks-down.ps1
# delete the Fabric workspace + the resource group
az group delete -n rg-rtlakehouse-dev --yes --no-wait
```

The Fabric trial capacity is free and can stay. The repo, diagrams, blog and screenshots are
what remain live — a recruiter never needs to run anything.
