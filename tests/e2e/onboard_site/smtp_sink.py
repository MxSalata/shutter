"""A mail server for the rig: it keeps every email as a line of JSON, and refuses any address that begins with "nobody".
usage: smtp_sink.py PORT FILE. Run inside the container."""
import email
import email.policy
import json
import socketserver
import sys


class Sink(socketserver.StreamRequestHandler):
    def say(self, line):
        self.wfile.write(line.encode() + b"\r\n")

    def handle(self):
        self.say("220 rig")
        to = []
        while True:
            line = self.rfile.readline()
            if not line:
                return
            word = line.strip().upper()
            if word.startswith(b"RCPT"):
                one = line.decode(errors="replace").split(":", 1)[1].strip().strip("<>")
                if one.startswith("nobody"):
                    self.say("550 no such mailbox here")
                else:
                    to.append(one)
                    self.say("250 ok")
            elif word == b"DATA":
                self.say("354 go on")
                data = b""
                while not data.endswith(b"\r\n.\r\n"):
                    more = self.rfile.readline()
                    if not more:
                        return
                    data += more
                m = email.message_from_bytes(data[:-5], policy=email.policy.default)
                part = m.get_body(preferencelist=("plain",))
                with open(sys.argv[2], "a") as f:
                    f.write(json.dumps({"rcpt": to, "to": str(m["To"]), "subject": str(m["Subject"]), "body": part.get_content() if part else ""}) + "\n")
                to = []
                self.say("250 kept")
            elif word == b"QUIT":
                self.say("221 bye")
                return
            else:
                self.say("250 ok")


socketserver.ThreadingTCPServer.allow_reuse_address = True
socketserver.ThreadingTCPServer(("127.0.0.1", int(sys.argv[1])), Sink).serve_forever()
