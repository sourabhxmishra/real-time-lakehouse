# Databricks notebook source
# MAGIC %md
# MAGIC # 🥈 Silver — parse, dedupe, evolve
# MAGIC Parses JSON, applies a **watermark**, **drops duplicates** (idempotent within the
# MAGIC watermark) and allows **schema evolution** into the silver Delta table.

# COMMAND ----------

# MAGIC %run ./common

# COMMAND ----------

from pyspark.sql import functions as F, types as T

schema = T.StructType([
    T.StructField("event_id", T.StringType()),
    T.StructField("event_type", T.StringType()),
    T.StructField("user_id", T.LongType()),
    T.StructField("device", T.StringType()),
    T.StructField("amount", T.DoubleType()),
    T.StructField("ts", T.TimestampType()),
])

# COMMAND ----------

bronze = spark.readStream.format("delta").load(BRONZE)

parsed = (
    bronze
    .select(F.from_json("body", schema).alias("e"), "eh_enqueued_ts", "ingest_ts")
    .select("e.*", "eh_enqueued_ts", "ingest_ts")
    .withWatermark("ts", "10 minutes")       # bound state for late data
    .dropDuplicates(["event_id"])            # idempotent within the watermark window
)

# COMMAND ----------

writer = (
    parsed.writeStream
    .format("delta")
    .option("checkpointLocation", ckpt("silver"))
    .option("mergeSchema", "true")           # schema evolution
    .outputMode("append")
)
run_stream(writer, SILVER)
