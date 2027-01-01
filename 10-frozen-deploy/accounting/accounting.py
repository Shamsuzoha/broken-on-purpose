"""LAB STAGING. A spoiler: read this file after you have solved the lab.

This plays the accounting system of an outside company, a machine you cannot
log into. It is having a bad day: it accepts connections and then never
answers.
"""
import socket

server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
server.bind(("0.0.0.0", 9000))
server.listen(50)
print("accounting: up", flush=True)

waiting = []
while True:
    connection, _ = server.accept()
    waiting.append(connection)  # keep it open and say nothing
