"""Background worker: sends order confirmation emails.

In this lab there are no orders, so it only waits.
"""
import time

print("worker: started, waiting for jobs", flush=True)
while True:
    time.sleep(60)
    print("worker: no jobs", flush=True)
