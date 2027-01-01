#!/bin/sh
# Starts cron next to nginx. It runs the jobs in /etc/periodic, among them
# the nightly certificate renewal at 02:00.
crond -b -L /var/log/crond.log
