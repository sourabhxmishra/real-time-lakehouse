# Databricks notebook source
# MAGIC %md
# MAGIC # 🥉 Bronze — ingest raw events from Event Hubs
# MAGIC Reads the Event Hubs Kafka endpoint and appends raw events to Delta.
# MAGIC **Checkpointing** gives exactly-once from Kafka → Delta across restarts.

# COMMAND ----------

# MAGIC %run ./common

# COMMAND ----------

from pyspark.sql import functions as F

raw = (
    spark.readStream
    .format("kafka")
    .options(**eventhubs_kafka_options())
    .load()
)

# COMMAND ----------

bronze = raw.select(
    F.col("value").cast("string").alias("body"),
    F.col("partition").alias("eh_partition"),
    F.col("offset").alias("eh_offset"),
    F.col("timestamp").alias("eh_enqueued_ts"),
    F.current_timestamp().alias("ingest_ts"),
)

# COMMAND ----------

writer = (
    bronze.writeStream
    .format("delta")
    .option("checkpointLocation", ckpt("bronze"))
    .outputMode("append")
)
run_stream(writer, BRONZE)
