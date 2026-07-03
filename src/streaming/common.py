# Databricks notebook source
# MAGIC %md
# MAGIC # Common config & helpers — Real-Time Lakehouse
# MAGIC Shared by the bronze / silver / gold streaming notebooks via `%run ./common`.
# MAGIC
# MAGIC > Runs on Databricks: `spark` and `dbutils` are provided by the runtime.
# MAGIC > Secrets (`adls_account_key`, `eh_listen_conn`) are read from a Databricks secret scope — never hard-coded.

# COMMAND ----------

dbutils.widgets.text("storage_account", "rtlhdevtt4rjpu5adick")
dbutils.widgets.text("eh_namespace", "")  # e.g. ehns-rtlh-dev-xxxx.servicebus.windows.net (from eventhubs-up.ps1)
dbutils.widgets.text("eh_topic", "events")
dbutils.widgets.text("secret_scope", "rtlh")
dbutils.widgets.text("starting_offsets", "latest")  # 'earliest' backfills all retained events
dbutils.widgets.dropdown("trigger_mode", "processing", ["processing", "availableNow"])

STORAGE = dbutils.widgets.get("storage_account")
EH_NAMESPACE = dbutils.widgets.get("eh_namespace")
EH_TOPIC = dbutils.widgets.get("eh_topic")
SCOPE = dbutils.widgets.get("secret_scope")
STARTING_OFFSETS = dbutils.widgets.get("starting_offsets")
TRIGGER_MODE = dbutils.widgets.get("trigger_mode")

# COMMAND ----------


def abfss(container, path=""):
    return f"abfss://{container}@{STORAGE}.dfs.core.windows.net/{path}"


BRONZE = abfss("bronze", "events")
SILVER = abfss("silver", "events")
GOLD = abfss("gold", "events_by_minute")


def ckpt(name):
    return abfss("checkpoints", name)


# COMMAND ----------

# ADLS Gen2 access is brokered by Unity Catalog external locations (serverless-friendly,
# no account keys). See infra/uc-access.bicep + the `rtlh-cred` storage credential.
# On classic (non-UC) compute you could instead set:
#   spark.conf.set(f"fs.azure.account.key.{STORAGE}.dfs.core.windows.net",
#                  dbutils.secrets.get(SCOPE, "adls_account_key"))

# COMMAND ----------


def eventhubs_kafka_options():
    """Options for spark.readStream.format('kafka') against the Event Hubs Kafka endpoint."""
    conn = dbutils.secrets.get(SCOPE, "eh_listen_conn")
    jaas = (
        "kafkashaded.org.apache.kafka.common.security.plain.PlainLoginModule required "
        f'username="$ConnectionString" password="{conn}";'
    )
    return {
        "kafka.bootstrap.servers": f"{EH_NAMESPACE}:9093",
        "kafka.security.protocol": "SASL_SSL",
        "kafka.sasl.mechanism": "PLAIN",
        "kafka.sasl.jaas.config": jaas,
        "subscribe": EH_TOPIC,
        "startingOffsets": STARTING_OFFSETS,
    }


def run_stream(writer, path):
    """Start a stream. Continuous 5s micro-batches by default; a one-shot backfill that
    blocks until complete when trigger_mode=availableNow (handy for batch/job runs)."""
    if TRIGGER_MODE == "availableNow":
        query = writer.trigger(availableNow=True).start(path)
        query.awaitTermination()
        return query
    return writer.trigger(processingTime="5 seconds").start(path)
