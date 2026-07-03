# Databricks notebook source
# MAGIC %md
# MAGIC # 🥇 Gold — windowed aggregates for the live dashboard
# MAGIC Per-minute, per-event-type metrics (events, revenue, distinct users) written to a
# MAGIC gold Delta table that Power BI / Fabric Direct Lake reads live.

# COMMAND ----------

# MAGIC %run ./common

# COMMAND ----------

from pyspark.sql import functions as F

# No watermark here: complete mode emits every window each batch (retains all state),
# which is what a live "current state" dashboard wants and also works in bounded runs.
silver = spark.readStream.format("delta").load(SILVER)

# COMMAND ----------

gold = (
    silver.groupBy(
        F.window("ts", "1 minute").alias("w"),
        "event_type",
    )
    .agg(
        F.count("*").alias("events"),
        F.sum("amount").alias("revenue"),
        F.approx_count_distinct("user_id").alias("users"),
    )
    .select(
        F.col("w.start").alias("window_start"),
        F.col("w.end").alias("window_end"),
        "event_type",
        "events",
        "revenue",
        "users",
    )
)

# COMMAND ----------

writer = (
    gold.writeStream
    .format("delta")
    .option("checkpointLocation", ckpt("gold"))
    # complete mode rewrites all windows each batch: emits every window immediately
    # (works in bounded availableNow runs; ideal for a "current state" dashboard)
    .outputMode("complete")
)
run_stream(writer, GOLD)
