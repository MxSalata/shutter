#!/usr/bin/env python3
"""A recovery write the production is stopped under: IRIS restarts while the receiver still holds the call, or once it has answered.

    python3 tests/e2e/restart_write_check.py --ctr CONTAINER [--url http://localhost:52773] [--seconds 14] [--mode rules]

Two plays. Each plays S2 until its plan waits for approval, makes the demo receiver hold that one operation for --seconds,
approves, and stops the production by force under the write and starts it again, as a server restart does. The engine then
hands the message to the connector a second time. Nothing may be sent twice, and Shutter must say what is true.

Cut off: the stop comes while the receiver holds the call, and the receiver applies the write meanwhile. The outcome isn't
known, not "refused, so nothing changed". So the check asks for a write attempt recorded as uncertain and none as refused,
no words anywhere on the case that say nothing changed, the case resolved from the receiver's own record, that record
holding the transfer exactly once, and recovery stopped until a person has seen the cut-off call. The stop is cleared at
the end.

Answered: the receiver's answer is on record, and the stop comes before the case has it. The engine needs the lock on the
case's queue to hand an answer over, so the check holds that lock from before the answer until the stop. From then on the
receiver would refuse the same write, so that a second one shows on the case. The check asks for the same as above, for one
call on record, and for recovery that goes on: how the call ended is known.

Signs in as the demo users `operator` and `approver` (password from SHUTTER_PASSWORD, default "shutter"); the
receiver is read and faulted through its API; the production is stopped through `docker exec` in --ctr. It plays a
scenario and stops the production, so don't run it on an instance someone else is using. Exit status 1 when a check fails.
Standard library only.
"""
import argparse
import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

from scenario_check import Session, downstream_encounter, wait, wait_until_idle

CLOSED = {"resolved", "blocked", "escalated", "failed"}
FAILURES = []


def check(what, ok, detail=""):
    print(f"{'ok' if ok else 'NOT OK'}  {what}{f': {detail}' if detail and not ok else ''}", flush=True)
    if not ok:
        FAILURES.append(what)


def set_fault(args, body):
    """Sets a fault on the demo receiver; only a user holding its admin resource may."""
    request = urllib.request.Request(args.url.rstrip("/") + "/downstream/api/faults", data=json.dumps(body).encode(),
                                     method="POST")
    token = base64.b64encode(f"{args.downstream_user}:{args.downstream_password}".encode()).decode()
    request.add_header("Authorization", "Basic " + token)
    request.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return response.status
    except urllib.error.HTTPError as error:
        return error.code


class Terminal:
    """One IRIS session kept open for the whole check. It is opened before the approval, waiting for a licence if the web
    sessions of earlier checks still hold them all: once the write is on its way there are only seconds to stop it."""

    def __init__(self, args):
        end = time.time() + args.timeout
        while True:
            self.process = subprocess.Popen(["docker", "exec", "-i", args.ctr, "iris", "session", "IRIS", "-U", args.namespace],
                                            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
            said = self.run("")
            if said is not None:
                return
            self.process.wait()
            if time.time() > end:
                raise SystemExit(f"no IRIS session in {args.ctr}: {self.said[-300:]}")
            time.sleep(10)

    def run(self, code):
        """Runs one line of ObjectScript; what it wrote, or None when the session has ended."""
        self.said = ""
        try:
            self.process.stdin.write(f'{code}\nWrite !,"DO","NE",!\n')
            self.process.stdin.flush()
        except BrokenPipeError:
            pass
        for line in self.process.stdout:
            self.said += line
            if line.strip() == "DONE":
                return self.said
        return None


class Play:
    """One run of S2 up to a write the receiver holds, and what is asked of its case once it has closed."""

    def __init__(self, args, operator, approver, terminal):
        self.args, self.operator, self.approver, self.terminal = args, operator, approver, terminal

    def send(self):
        """Plays S2 until its plan waits, has the receiver hold that one operation, approves, and returns with the write on its way."""
        args, operator = self.args, self.operator
        wait_until_idle(operator, args.timeout)
        status, started = operator.call("POST", "/scenarios/S2/run", {"mode": args.mode}, idempotent=True)
        if status not in (200, 202):
            raise SystemExit(f"the run was refused: HTTP {status} {started}")
        floor = max(started.get("startedAt") or "", started.get("queuedAt") or "")

        def waiting_case():
            _, body = operator.call("GET", "/scenarios")
            if ((body or {}).get("run") or {}).get("state") == "running":
                return None
            _, listing = operator.call("GET", "/cases?scenario=S2&limit=5")
            for c in (listing or {}).get("items", []):
                if c.get("openedAt", "") >= floor and c.get("state") == "awaiting_approval":
                    return c
            return None

        self.case = case = wait("S2's plan waiting for approval", waiting_case, args.timeout)
        self.path = path = "/cases/" + urllib.parse.quote(case["caseId"])
        print(f"case {case['caseId']}, {case['encounterId']}, operation {case['operationKey']}", flush=True)
        self.before = downstream_encounter(args.url, args.downstream_user, args.downstream_password, case["encounterId"])

        status = set_fault(args, {"mode": "delay_response", "seconds": args.seconds, "operation_key": case["operationKey"]})
        check("the receiver takes the fault", status == 200, f"HTTP {status}")

        _, current = operator.call("GET", path)
        _, view = operator.call("GET", path + "/plan")
        decision = {"decision": "approve", "planDigest": view["plan"]["digest"], "expectedVersion": current["version"],
                    "comment": "restart write check"}
        status, body = self.approver.call("POST", path + "/approvals", decision, idempotent=True)
        if status != 202:
            raise SystemExit(f"the approval was refused: HTTP {status} {body}")
        wait("the write on its way", lambda: self.calls() == ["admitted"], 60)

    def calls(self):
        """The case's recovery calls on record: the state of each, and what the receiver answered."""
        text = self.terminal.run('Set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT State, Outcome FROM Shutter_Store.DispatchPermit '
                                 "WHERE CaseId = ? AND ActionKind = 'recovery' ORDER BY ID\"" + f',"{self.case["caseId"]}") '
                                 'While rs.%Next() { Write !,"CALL=",$ZSTRIP(rs.%Get("State")_" "_rs.%Get("Outcome"),">W"),! }')
        return [line[5:].strip() for line in (text or "").splitlines() if line.startswith("CALL=")]

    def stop(self):
        out = self.terminal.run('Set sc=##class(Ens.Director).StopProduction(1,1) Write !,"STOPPED=",sc,!')
        check("the production is stopped under the write", "STOPPED=1" in (out or ""), (out or "")[-300:])

    def start(self):
        out = self.terminal.run('Set sc=##class(Ens.Director).StartProduction() Write !,"STARTED=",sc,!')
        check("and started again", "STARTED=1" in (out or ""), (out or "")[-300:])

    def ends_with_the_truth(self):
        """Waits until the case has closed, and asks what both plays ask."""
        args, operator, case, path, before = self.args, self.operator, self.case, self.path, self.before

        def closed():
            _, c = operator.call("GET", path)
            return c if c["state"] in CLOSED else None

        final = wait(f"{case['caseId']}: closed", closed, args.timeout)
        set_fault(args, {"mode": "off"})

        _, attempts = operator.call("GET", path + "/attempts")
        attempts = attempts or []
        outcomes = [(x.get("attempt") or {}).get("outcome") for x in attempts]
        check("the write attempt is recorded as uncertain, never as refused", outcomes == ["uncertain"], str(outcomes))
        check("the case resolved", final["state"] == "resolved", f"{final['state']}: {final.get('headline')}")
        check("its outcome is the receiver's committed write", "Committed" in (final.get("outcome") or ""),
              str(final.get("outcome")))

        _, reason = operator.call("GET", path + "/blocked-reason")
        text = json.dumps(reason or {}).lower()
        check("no reason says the write was refused or nothing changed",
              "refused" not in text and "nothing changed" not in text, text[:300])

        _, events = operator.call("GET", path + "/events?limit=200")
        rows = events if isinstance(events, list) else (events or {}).get("items", [])
        words = [str(e.get("text") or e.get("detail") or "") for e in rows]
        said = [w for w in words if "write was refused" in w or "Dispatch refused" in w or w.startswith("Dispatch: error")]
        check("no event calls the write a refusal", not said, "; ".join(said)[:300])
        check("an event says the outcome is uncertain", any(w.startswith("Dispatch: uncertain") for w in words), str(words)[-600:])

        held, entries = self.held()
        check("the receiver holds the write exactly once", len(entries) == 1, str(entries)[:300])
        check("the receiver moved one version", held.get("version") == (before.get("version") or 0) + 1,
              f"{before.get('version')} to {held.get('version')}")

    def held(self):
        """The encounter as the receiver holds it, and the entries of its history that are this operation's."""
        args, case = self.args, self.case
        encounter = downstream_encounter(args.url, args.downstream_user, args.downstream_password, case["encounterId"])
        return encounter, [h for h in encounter.get("history", []) if h.get("operation_key") == case["operationKey"]]

    def control(self):
        _, control = self.approver.call("GET", "/recovery-control")
        return control or {}


def cut_off(play):
    """The stop comes while the receiver holds the call, and the receiver applies the write before the start."""
    play.send()
    play.stop()
    wait("the receiver applying the write", lambda: play.held()[1], 60)
    play.start()
    play.ends_with_the_truth()
    control = play.control()
    check("recovery is stopped until a person has seen the cut-off call", control.get("stopped") is True, str(control)[:300])
    if control.get("stopped"):
        status, body = play.approver.call("POST", "/recovery-control/clear", {"reason": "restart write check", "expectedGeneration": control.get("generation")}, idempotent=True)
        check("and a person clears it", status == 200, f"HTTP {status} {body}")


def answered(play):
    """The stop comes once the answer is on record, and before the case has it."""
    queue = '^Ens.Queue("Case Workflow")'
    play.send()
    out = play.terminal.run(f'Lock +{queue}:30 Write !,"HELD=",$TEST,!')
    if "HELD=1" not in (out or "") or play.calls() != ["admitted"]:
        raise SystemExit(f"the answer came before it could be held back; give the receiver more --seconds: {play.calls()} {(out or '')[-300:]}")
    wait("the answer on record", lambda: play.calls() == ["answered applied"], 60)
    _, attempts = play.operator.call("GET", play.path + "/attempts")
    check("the case does not have it yet", not attempts, str(attempts)[:300])
    status = set_fault(play.args, {"mode": "misleading_duplicate_error", "operation_key": play.case["operationKey"]})
    check("the receiver would refuse a second one", status == 200, f"HTTP {status}")
    play.stop()
    play.terminal.run(f"Lock -{queue}")
    play.start()
    play.ends_with_the_truth()
    check("one call on record, answered", play.calls() == ["answered applied"], str(play.calls()))
    check("recovery is not stopped", play.control().get("stopped") is False, str(play.control())[:300])


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--url", default="http://localhost:52773")
    p.add_argument("--ctr", required=True, help="the IRIS container, for stopping and starting the production")
    p.add_argument("--namespace", default="SHUTTER")
    p.add_argument("--seconds", type=int, default=14, help="how long the receiver holds the write, 8 to 14")
    p.add_argument("--mode", default="rules", help="the mode S2 is played in; rules needs no recordings")
    p.add_argument("--timeout", type=int, default=300, help="seconds to wait for each step")
    p.add_argument("--downstream-user", default="_SYSTEM")
    p.add_argument("--downstream-password", default="SYS")
    args = p.parse_args()
    if not 8 <= args.seconds < 15:
        p.error("--seconds must be from 8 to 14: at 15 the connector gives up by itself, which lost_answer_check.py plays")

    password = os.environ.get("SHUTTER_PASSWORD", "shutter")
    operator = Session(args.url).sign_in("operator", password)
    approver = Session(args.url).sign_in("approver", password)

    terminal = Terminal(args)
    for name, run in (("cut off", cut_off), ("answered", answered)):
        print(f"== {name}", flush=True)
        run(Play(args, operator, approver, terminal))

    print(f"{len(FAILURES)} failed" if FAILURES else "all as expected", flush=True)
    return 1 if FAILURES else 0


if __name__ == "__main__":
    sys.exit(main())
