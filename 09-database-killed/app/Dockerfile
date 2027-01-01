FROM python:3.12-slim

RUN pip install --no-cache-dir "psycopg[binary]==3.3.11"

COPY app.py /opt/shop/app.py
CMD ["python", "-u", "/opt/shop/app.py"]
