#!/usr/bin/env python3
"""usage: flood.py PORT COUNT PREFIX [TYPE]: COUNT small made-up messages into a service, one connection, each after the last one's reply.
The control ids are PREFIX and the number. Prints how many were taken and in how many seconds. Run inside the container."""
import socket
import sys
import time

port, count, prefix, kind = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3], sys.argv[4] if len(sys.argv) > 4 else "ORM^O01^ORM_O01"
now = time.strftime("%Y%m%d%H%M%S", time.gmtime())
give_up = time.time() + 30
while True:
    try:
        s = socket.create_connection(("127.0.0.1", port), timeout=30)
        break
    except ConnectionRefusedError:
        if time.time() >= give_up:
            raise
        time.sleep(0.25)
s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
s.settimeout(120)
began, held, taken = time.time(), b"", 0
for i in range(1, count + 1):
    control = f"{prefix}{i}"
    s.sendall(("\x0b" + "\r".join((
        f"MSH|^~\\&|ORDERS|HOSP|LAB|HOSP|{now}||{kind}|{control}|P|2.5.1",
        f"PID|1||MRN{control}^^^HOSP^MR||SYNTH^{control}||19751120|F",
        f"PV1|1|I|WARD-A^BAY1^01^HOSP||||||||||||||||ENC-{control}",
        f"ORC|NW|{control}||||||||{now}",
        f"OBR|1|{control}||FBC^Full blood count^L|||{now}")) + "\r\x1c\r").encode("ascii"))
    while b"\x1c\r" not in held:
        data = s.recv(65536)
        if not data:
            sys.exit(f"the service closed the connection after {taken}")
        held += data
    reply, held = held.split(b"\x1c\r", 1)
    if b"MSA|AA|" not in reply and b"MSA|CA|" not in reply:
        sys.exit(f"not taken: {reply!r}")
    taken += 1
s.close()
print(f"taken {taken} in {time.time() - began:.2f} s")
