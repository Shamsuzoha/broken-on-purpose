FROM python:3.12-slim

RUN pip install --no-cache-dir "psycopg[binary]==3.3.11"

COPY app.py weekly_report.py /opt/shop/
CMD ["python", "-u", "/opt/shop/app.py"]
