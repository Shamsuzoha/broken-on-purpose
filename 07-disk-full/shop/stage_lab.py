"""LAB STAGING. A spoiler: read this file after you have solved the lab.

Runs once, on the first boot of the shop container, and puts the server into
the state the ticket describes. None of this exists on a real server;
SOLUTION.md says what it stands for.
"""
import os
import subprocess
import time
from pathlib import Path

STAMP = "%d/%b/%Y:%H:%M:%S +0000"


def run(log_fd):
    """Write the access log that three busy weeks would have produced, ending
    a few hours ago when the disk ran full. Then run the nightly cleanup job
    once, as cron ran it."""
    pages = ["/", "/products/14", "/products/3", "/cart", "/checkout", "/static/shop.css", "/search?q=oolong"]

    def block(start, step):
        """2000 log lines, the first one at time start, one every step seconds."""
        lines = []
        for i in range(2000):
            stamp = time.strftime(STAMP, time.gmtime(start + i * step))
            lines.append(
                f'203.0.113.{i % 250 + 1} - - [{stamp}] "GET {pages[i % len(pages)]} HTTP/1.1" 200 {1200 + i % 900}\n'
            )
        return "".join(lines).encode()

    # Spread the lines that fit on the disk over the time from three weeks ago
    # to three hours ago. Every block has the same length.
    disk = os.statvfs("/srv")
    fitting_blocks = disk.f_bavail * disk.f_frsize / len(block(0, 0))
    step = (21 * 86400 - 3 * 3600) / (fitting_blocks * 2000)
    clock = time.time() - 21 * 86400
    try:
        while True:
            os.write(log_fd, block(clock, step))
            clock += 2000 * step
    except OSError:
        pass  # the disk is full: that is how the three weeks ended
    subprocess.run(["/etc/cron.daily/shop-clean-logs"], check=False)
    Path("/run/lab-staged").touch()
