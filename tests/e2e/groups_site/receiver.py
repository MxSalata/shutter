#!/usr/bin/env python3
"""usage: receiver.py FOLDER [SECONDS]: made-up receivers, run inside the container. 7911 is a laboratory, 7912 where it takes its
registrations; both answer on the connection. 7913 is another, which takes a message with a CA and has its application answer on a feed
of its own at 7813. What one says of a message is in the control id, up to its first dash:

    OK     AA (on 7913 a CA, then an AA on the feed)      C and a number   AE with that code in ERR-3
    NOPAT  AE, "Patient not found" and more in MSA-3      DIFF             AE, code 204, and "Details differ" with the other
                                                                           record's name and number in ERR-8

FOLDER/receiver.json is read four times a second: {"down": [ports that refuse a connect]}. FOLDER/heard-PORT.txt has the control ids
that port was sent, one a line.
"""
import json
import os
import queue
import socket
import sys
import threading
import time

LAB, REGISTRATIONS, FED, FEED = 7911, 7912, 7913, 7813
PORTS = (LAB, REGISTRATIONS, FED)
folder, end = sys.argv[1], time.time() + float(sys.argv[2] if len(sys.argv) > 2 else 7200)
wanted, answers = {"down": []}, queue.Queue()


def ack(control, code, words="", error=""):
    lines = [f"MSH|^~\\&|LAB|HOSP|ORDERS|HOSP|20261105000000||ACK|A{control}|P|2.5.1", f"MSA|{code}|{control}|{words}"] + ([error] if error else [])
    return ("\x0b" + "\r".join(lines) + "\r\x1c\r").encode("latin-1")


def judged(control):
    kind = control.split("-")[0]
    if kind == "NOPAT":
        return ack(control, "AE", f"Patient not found: SYNTH {control}, ask the front desk")
    if kind == "DIFF":
        return ack(control, "AE", "", "ERR||PID^1^5|204^Unknown key identifier^HL70357|E||||Details differ from SYNTHOTHER, number SECOND77")
    if kind.startswith("C") and kind[1:].isdigit():
        return ack(control, "AE", "", f"ERR||OBR^1^4|{kind[1:]}^Refused^HL70357|E")
    return ack(control, "AA")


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
            with open(os.path.join(folder, f"heard-{port}.txt"), "a") as f:
                f.write(control + "\n")
            conn.sendall(ack(control, "CA") if port == FED else judged(control))
            if port == FED:
                answers.put(judged(control))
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
    """An answer that could not be written is said again on the next connection."""
    conn, text = None, None
    while time.time() < end:
        if text is None:
            try:
                text = answers.get(timeout=0.25)
            except queue.Empty:
                continue
        try:
            if not conn:
                conn = socket.create_connection(("127.0.0.1", FEED), timeout=10)
            conn.sendall(text)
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
        with open(os.path.join(folder, "receiver.json")) as f:
            wanted.update(json.load(f))
    except (OSError, ValueError):
        pass
    time.sleep(0.25)
