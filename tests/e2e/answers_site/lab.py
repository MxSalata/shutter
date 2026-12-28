#!/usr/bin/env python3
"""usage: lab.py FOLDER [SECONDS]: a made-up laboratory, run inside the container. It takes messages on four ports and its application
answers later, on the feed of its own at 7803. What it does with a message is in the control id, up to its first dash:

    OK  a CA on the connection, then an AA on the feed        NO  a CA, then an AE on the feed
    TW  a CA, then the same AA twice                          MU  a CA, and its application never answers
    RE  an AE on the connection the first time it is seen; after that a CA, and an AE on the feed
    AA, AE  that code on the connection and nothing else      C2  a CA and then an AE, both on the connection

FOLDER/lab.json is read four times a second: {"down": [ports that refuse a connect], "hold": true while the feed is stopped}. Each
line put into FOLDER/say-*.txt ("AE|CONTROL ID") is said on the feed once. FOLDER/lab-state.json has what it heard and said so far.
"""
import glob
import json
import os
import queue
import socket
import sys
import threading
import time

FEED, PORTS = 7803, (7901, 7902, 7904, 7905)
folder, end = sys.argv[1], time.time() + float(sys.argv[2] if len(sys.argv) > 2 else 7200)
said, heard, wanted = [0], {p: 0 for p in PORTS}, {"down": [], "hold": False}
answers, seen, lock = queue.Queue(), set(), threading.Lock()


def ack(control, code):
    return (f"\x0bMSH|^~\\&|LAB|HOSP|ORDERS|HOSP|20261105000000||ACK|A{control}|P|2.5.1\rMSA|{code}|{control}|\r\x1c\r").encode("latin-1")


def on_the_connection(control):
    kind = control.split("-")[0]
    if kind in ("AA", "AE"):
        return [kind], []
    if kind == "C2":
        return ["CA", "AE"], []
    if kind == "RE":
        with lock:
            first = control not in seen
            seen.add(control)
        return (["AE"], []) if first else (["CA"], ["AE"])
    return ["CA"], {"OK": ["AA"], "NO": ["AE"], "TW": ["AA", "AA"]}.get(kind, [])


def serve(port, conn):
    conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
    conn.settimeout(0.25)
    held = b""
    while time.time() < end and port not in wanted["down"]:
        try:
            data = conn.recv(65536)
        except socket.timeout:
            continue
        except OSError:
            break
        if not data:
            break
        held += data
        while b"\x1c\r" in held:
            frame, held = held.split(b"\x1c\r", 1)
            control = frame.lstrip(b"\x0b").split(b"\r", 1)[0].decode("latin-1").split("|")[9]
            now, later = on_the_connection(control)
            heard[port] += 1
            conn.sendall(b"".join(ack(control, code) for code in now))
            for code in later:
                answers.put(ack(control, code))
    conn.close()


def listen(port):
    while time.time() < end:
        if port in wanted["down"]:
            time.sleep(0.1)
            continue
        s = socket.socket()
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind(("127.0.0.1", port))
        s.listen(5)
        s.settimeout(0.25)
        while time.time() < end and port not in wanted["down"]:
            try:
                conn, _ = s.accept()
            except socket.timeout:
                continue
            threading.Thread(target=serve, args=(port, conn), daemon=True).start()
        s.close()


def feed():
    """One connection, kept while there is something to say. An answer that could not be written is said again on the next one."""
    conn, text = None, None
    while time.time() < end:
        if wanted["hold"]:
            if conn:
                conn.close()
                conn = None
            time.sleep(0.1)
            continue
        if text is None:
            try:
                text = answers.get(timeout=0.25)
            except queue.Empty:
                continue
        try:
            if not conn:
                conn = socket.create_connection(("127.0.0.1", FEED), timeout=10)
                conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            conn.sendall(text)
            said[0] += 1
            text = None
        except OSError:
            if conn:
                conn.close()
            conn = None
            time.sleep(0.25)


for one in PORTS:
    threading.Thread(target=listen, args=(one,), daemon=True).start()
threading.Thread(target=feed, daemon=True).start()
while time.time() < end:
    try:
        with open(os.path.join(folder, "lab.json")) as f:
            wanted.update(json.load(f))
    except (OSError, ValueError):
        pass
    for path in sorted(glob.glob(os.path.join(folder, "say-*.txt"))):
        with open(path) as f:
            for line in f.read().split():
                answers.put(ack(line.split("|", 1)[1], line.split("|", 1)[0]))
        os.remove(path)
    with open(os.path.join(folder, "lab-state.tmp"), "w") as f:
        json.dump({"heard": heard, "said": said[0], "to_say": answers.qsize()}, f)
    os.replace(os.path.join(folder, "lab-state.tmp"), os.path.join(folder, "lab-state.json"))
    time.sleep(0.25)
