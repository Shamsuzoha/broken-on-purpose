#!/bin/sh
# Starts the quote API.
# GREETING is the welcome text the API puts in every answer.
GREETING="Welcome to the quote API"
export GREETING

exec python -u /app/app.py
