FROM python:3.12-slim

WORKDIR /app
COPY app.py start.sh ./
RUN chmod +x start.sh

ENTRYPOINT ["/app/start.sh"]
