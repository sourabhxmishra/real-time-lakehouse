"""Synthetic event producer for the Real-Time Lakehouse.

Emits JSON events to Azure Event Hubs. Auth options:
  * AAD (preferred, no secrets): pass --fqns <ns>.servicebus.windows.net and rely on
    DefaultAzureCredential (uses your `az login`).
  * Connection string: set EVENTHUB_CONNECTION_STRING env var, or pass --conn-str.

Run only while Event Hubs is deployed (scripts/eventhubs-up.ps1); tear it down after.
"""
from __future__ import annotations

import argparse
import json
import os
import random
import time
import uuid
from datetime import datetime, timezone

from azure.eventhub import EventData, EventHubProducerClient

EVENT_TYPES = ("page_view", "add_to_cart", "purchase", "search", "logout")
DEVICES = ("ios", "android", "web")


def make_event() -> dict:
    """Build one synthetic clickstream event."""
    return {
        "event_id": str(uuid.uuid4()),
        "event_type": random.choice(EVENT_TYPES),
        "user_id": random.randint(1, 5000),
        "device": random.choice(DEVICES),
        "amount": round(random.uniform(0, 250), 2),
        "ts": datetime.now(timezone.utc).isoformat(),
    }


def build_producer(args: argparse.Namespace) -> EventHubProducerClient:
    conn = os.environ.get("EVENTHUB_CONNECTION_STRING") or args.conn_str
    if conn:
        # A hub-level connection string already encodes EntityPath; passing eventhub_name
        # too would raise. Only specify it for a namespace-level connection string.
        if "EntityPath=" in conn:
            return EventHubProducerClient.from_connection_string(conn)
        return EventHubProducerClient.from_connection_string(conn, eventhub_name=args.hub)
    if not args.fqns:
        raise SystemExit(
            "Provide --fqns <namespace>.servicebus.windows.net (AAD) "
            "or set EVENTHUB_CONNECTION_STRING / --conn-str."
        )
    from azure.identity import DefaultAzureCredential

    return EventHubProducerClient(
        fully_qualified_namespace=args.fqns,
        eventhub_name=args.hub,
        credential=DefaultAzureCredential(),
    )


def main() -> None:
    p = argparse.ArgumentParser(description="Emit synthetic events to Azure Event Hubs.")
    p.add_argument("--fqns", help="<namespace>.servicebus.windows.net (for AAD auth)")
    p.add_argument("--hub", default="events", help="Event hub name (default: events)")
    p.add_argument("--conn-str", help="Connection string (else env EVENTHUB_CONNECTION_STRING or AAD)")
    p.add_argument("--eps", type=int, default=50, help="Events per second (default: 50)")
    p.add_argument("--seconds", type=int, default=60, help="Duration; 0 = run until Ctrl+C")
    args = p.parse_args()

    producer = build_producer(args)
    print(f"Producing ~{args.eps} events/sec to '{args.hub}'  (Ctrl+C to stop)")
    sent = 0
    start = time.time()
    try:
        with producer:
            while args.seconds == 0 or time.time() - start < args.seconds:
                batch = producer.create_batch()
                for _ in range(args.eps):
                    try:
                        batch.add(EventData(json.dumps(make_event())))
                    except ValueError:
                        break  # batch full
                producer.send_batch(batch)
                sent += len(batch)
                print(f"  sent {sent} events", end="\r")
                time.sleep(1)
    except KeyboardInterrupt:
        print("\nStopped by user.")
    finally:
        print(f"\nTotal events sent: {sent}")


if __name__ == "__main__":
    main()
