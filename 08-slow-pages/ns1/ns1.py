"""LAB STAGING. A spoiler: read this file after you have solved the lab.

ns1 plays a machine that you cannot log into: what is left of the old DNS
server. The machine still has its address, but the DNS service on it is gone
and its firewall silently drops whatever arrives on port 53. A question sent
there gets no answer at all, not even an error.

In the lab that is a socket which reads every packet and never replies.
"""
import socket

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind(("0.0.0.0", 53))
print("ns1: up", flush=True)
while True:
    sock.recvfrom(4096)
