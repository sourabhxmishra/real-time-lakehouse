"""Verify the gold Delta table locally (no Databricks compute needed).

Reads the gold table straight from ADLS via delta-rs using a storage account key.
    ADLS_ACCOUNT / ADLS_KEY come from the environment.
"""
import os

import pandas as pd
from deltalake import DeltaTable

acct = os.environ["ADLS_ACCOUNT"]
key = os.environ["ADLS_KEY"]
opts = {"account_name": acct, "account_key": key}

layers = {
    "bronze": "az://bronze/events",
    "silver": "az://silver/events",
    "gold": "az://gold/events_by_minute",
}

for name, path in layers.items():
    try:
        df = DeltaTable(path, storage_options=opts).to_pandas()
        print(f"{name}: {len(df)} rows")
        if name == "gold" and not df.empty:
            with pd.option_context("display.width", 160, "display.max_columns", 20):
                print(df.sort_values("window_start").head(15).to_string(index=False))
                print("\nTotals by event_type:")
                print(df.groupby("event_type")[["events", "revenue", "users"]].sum().to_string())
    except Exception as e:  # noqa: BLE001
        print(f"{name}: ERROR {type(e).__name__}: {e}")
