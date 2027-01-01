"""Weekly report: sends last week's orders to the accounting system.

Cron starts it every Monday morning. Reading the orders, uploading them and
noting the run all happen in one transaction, so that a week is never
recorded as sent when the upload failed.
"""
import json
import os
import urllib.request
from pathlib import Path

import psycopg

DATABASE_URL = os.environ["DATABASE_URL"]
ACCOUNTING_URL = os.environ["ACCOUNTING_URL"]

with psycopg.connect(DATABASE_URL, application_name="weekly-report") as conn:
    orders = conn.execute(
        "SELECT id, customer, total_cents FROM orders WHERE created_at > now() - interval '7 days'"
    ).fetchall()
    print(f"weekly-report: read {len(orders)} orders, uploading them to accounting", flush=True)
    Path("/tmp/report-started").touch()  # LAB STAGING: the lab starts the deploy at this moment

    payload = json.dumps([{"id": i, "customer": c, "total_cents": t} for i, c, t in orders]).encode()
    request = urllib.request.Request(ACCOUNTING_URL, data=payload, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(request) as response:
        print(f"weekly-report: accounting answered {response.status}", flush=True)

    conn.execute("INSERT INTO report_runs (sent_orders) VALUES (%s)", (len(orders),))

print("weekly-report: done", flush=True)
