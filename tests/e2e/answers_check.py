#!/usr/bin/env python3
"""Waiting for the application's answer (CONTRACTS 21.6), on a real production: a made-up laboratory (answers_site/lab.py) takes
each message with a transport accept, and its application answers on a feed of its own, that Shutter's process reads.

    python3 tests/e2e/answers_check.py --ctr NAME --port PORT --image IMAGE [--module core] [--keep] [--reuse]
    python3 tests/e2e/answers_check.py --ctr NAME --port PORT --image IMAGE [--module core] --backlog 100000
    python3 tests/e2e/answers_check.py --ctr NAME --port PORT --image IMAGE [--module core] --load 100000 [--rounds 2]

A stock instance of its own, with Shutter and no demo; no model and no API key. The first form takes about 35 minutes, nearly all of
it waiting: the shortest limit a profile takes is five minutes, and a refusal is given ten to have its case. --backlog has so many
messages sent and answered while Shutter is stopped, and measures how it catches up. --load measures what the index costs a
feed: so many messages in one go, with the index switched on and off every half minute. It says how sure that is, and ends with
3 when the machine was too busy for an answer. Exit status 0, 1 when a check failed, 3 when the rig broke.
"""
import argparse
import json
import os
import re
import statistics
import subprocess
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "v11_rig"))
from rig import Rig, RigBroken, WORK  # noqa: E402

NS, LIMIT = "RIGANSWERS", 5
ORDERS, TWO, BOTH, DIRECT, TWICE = 7801, 7802, 7806, 7804, 7805
LAB = 7901
# What the load is made of. Not orders: for a message whose type has no reply in its schema, as an order has none, the engine's own
# HL7 operation takes a lock on the schemas that it never gives back. After 32,766 of them in one job each further one fails with
# <MAX LOCKS>, although the receiver has taken it (seen on 2027.1 build 109; 2026.2 leaves the same lock).
LOADED = "ADT^A08^ADT_A01"
passed, failed = 0, []


def check(name, ok, detail=""):
    global passed
    if ok:
        passed += 1
    else:
        failed.append(name)
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else f": {str(detail)[:900]}"), flush=True)


def step(title):
    print(f"\n== {time.strftime('%H:%M:%S')} {title}", flush=True)


class AnswersRig(Rig):
    PRODUCTIONS = {NS: "AnsSite.Production"}
    SITE_CLASSES = {NS: ("V11Rig.AlertLog", "AnsSite.Production")}

    def load_classes(self, ns, names, folder=WORK):
        subprocess.run(["docker", "cp", os.path.join(HERE, "answers_site") + "/.", f"{self.ctr}:{WORK}"], check=True)
        super().load_classes(ns, names, folder)

    # ---- The laboratory ----

    def lab_up(self):
        subprocess.run(["docker", "exec", self.ctr, "pkill", "-f", "lab.py"], capture_output=True)
        self.lab()
        subprocess.run(["docker", "exec", "-d", self.ctr, "python3", f"{WORK}/lab.py", WORK, "20000"], check=True)
        if not self.wait_until(lambda: self.listening(LAB), 20, 0.5):
            raise RigBroken("the laboratory did not start")

    def lab(self, down=(), hold=False):
        self.put_whole(json.dumps({"down": list(down), "hold": hold}), "lab.json")

    def say(self, code, control):
        """The application's answer, given by hand: as late as the check wants it."""
        self.put_whole(f"{code}|{control}\n", f"say-{time.time()}.txt")

    def put_whole(self, text, name):
        """The laboratory reads its files while they are written, so each appears at once and complete."""
        path = self.put_file(text.encode(), name + ".part")
        subprocess.run(["docker", "exec", self.ctr, "mv", path, f"{WORK}/{name}"], check=True)

    def flood(self, port, count, prefix, kind="ORM^O01^ORM_O01", timeout=3000):
        r = subprocess.run(["docker", "exec", self.ctr, "python3", f"{WORK}/flood.py", str(port), str(count), prefix, kind], capture_output=True, text=True, timeout=timeout)
        m = re.search(r"taken (\d+) in ([\d.]+) s", r.stdout)
        if not m or int(m.group(1)) != count:
            raise RigBroken(f"{count} messages to {port}: {r.stdout[-300:]} {r.stderr[-300:]}")
        return float(m.group(2))

    # ---- The site ----

    def add_answers(self):
        """The process on the feed, as onboarding adds it: its class is in the namespace only once Shutter is connected."""
        out = self.session(NS, """Set p=##class(Ens.Config.Production).%OpenId("AnsSite.Production"),i=##class(Ens.Config.Item).%New()
Set i.Name="Lab Answers",i.ClassName="Shutter.Intake.AckProcess",i.PoolSize=1,i.Enabled=1
Set s=##class(Ens.Config.Setting).%New(),s.Target="Host",s.Name="Receiver",s.Value="Lab Out,Lab Two Out" Do i.Settings.Insert(s)
Do p.Items.Insert(i) Set sc=p.%Save() Set:sc sc=p.SaveToClass() Set:sc sc=##class(Ens.Director).UpdateProduction(60,1) Write !,"<<<",$SELECT(sc:"ok",1:$SYSTEM.Status.GetErrorText(sc)),">>>",!""")
        if "<<<ok>>>" not in out:
            raise RigBroken("the process on the feed was not added: " + out[-500:])

    def declare(self, mode):
        """The receivers' entries, as a person saves them; mode "" for none that waits for an answer. Direct Out's application answers on
        the connection, and is not waited for."""
        entries = []
        for name, level, app in (("Lab Out", "commit", mode), ("Lab Two Out", "commit", mode), ("Twice Out", "commit", mode and "measure"), ("Direct Out", "application", "")):
            entry = {"name": name, "system": "A made-up laboratory", "category": "orders_results", "tier": 3, "watch": {"namespace": NS, "item": name}, "ack_level": level, "call": "01632 960123", "runbook": "Ring the laboratory first"}
            if app:
                entry["app_ack"] = {"mode": app, "feed": "Lab Answers"}
                if app == "on":
                    entry["app_ack"].update(types=["ORM^O01"], limit_minutes=LIMIT)
            entries.append(entry)
        path = self.put_file(json.dumps({"receivers": entries}).encode(), "answers-profile.json")
        out = self.session(self.SHUTTER, f'''Set s=##class(%Stream.FileCharacter).%New() Do s.LinkToFile("{path}") Set p=##class(Shutter.Store.SiteProfile).Current(),d={{}}.%FromJSON(s),p.receivers=d.receivers
Set sc=##class(Shutter.Store.SiteProfile).Store(p.%ToJSON(),"the answers check","the check") Write !,"<<<",$SELECT(sc:"ok",1:$SYSTEM.Status.GetErrorText(sc)),">>>",!''')
        if "<<<ok>>>" not in out:
            raise RigBroken("the profile was refused: " + out[-600:])

    def rows_like(self, control):
        """The index's rows of the messages whose control id starts so: {control id: [state, wait, answer header, header]}."""
        code = f"""Set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT ControlId,State,WaitSeconds,AnswerHeaderId,HeaderId,Receiver FROM Shutter_Store.SentMessage WHERE ControlId %STARTSWITH '{control}' ORDER BY ID") If rs.%SQLCODE<0 {{ Write !,"<<<read failed|",rs.%Message,">>>",! }}
While rs.%Next() {{ Write !,"<<<",rs.%GetData(1),"|",rs.%GetData(2),"|",rs.%GetData(3),"|",rs.%GetData(4),"|",rs.%GetData(5),"|",rs.%GetData(6),">>>",! }}"""
        return [dict(zip(("control", "state", "wait", "answer", "header", "receiver"), x.split("|"))) for x in self.read_rows(self.SHUTTER, code)]

    def states(self, control, receiver="Lab Out"):
        """How many rows of a receiver are in each state, by the start of the control id."""
        code = f"""Set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT %EXACT(State),COUNT(*) FROM Shutter_Store.SentMessage WHERE Receiver='{receiver}' AND ControlId %STARTSWITH '{control}' GROUP BY %EXACT(State)")
While rs.%Next() {{ Write !,"<<<",rs.%GetData(1),"|",rs.%GetData(2),">>>",! }}"""
        return {k: int(n) for k, n in (x.split("|") for x in self.read_rows(self.SHUTTER, code))}

    def completed(self, after=None):
        """How many messages to Lab Out the engine has completed since a header, or, without one, the newest header there is."""
        what = "MAX(ID) FROM Ens.MessageHeader" if after is None else f"COUNT(*) FROM Ens.MessageHeader WHERE TargetConfigName='Lab Out' AND Status=9 AND ID>{after}"
        return int(self.rows(NS, f"""Set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT {what}") Do rs.%Next() Write !,"<<<",+rs.%GetData(1),">>>",!""")[0])

    def spent(self):
        """Group Watch's job, and the seconds of a processor it has used. A restart starts both again."""
        job = self.jobs(self.SHUTTER)["Group Watch"]
        return job, int(subprocess.run(["docker", "exec", self.ctr, "ps", "-o", "cputimes=", "-p", job], capture_output=True, text=True, check=True).stdout)

    def used(self):
        """The seconds of a processor the whole instance has used. Unlike the time it took, that says something on a busy machine too."""
        return int(re.search(r"usage_usec (\d+)", subprocess.run(["docker", "exec", self.ctr, "cat", "/sys/fs/cgroup/cpu.stat"], capture_output=True, text=True, check=True).stdout).group(1)) / 1e6

    def a_row(self):
        """Bytes the index's two globals take in the database, for each row of its table."""
        out = self.rows(self.SHUTTER, """For g="Shutter.Store.SentMessageD","Shutter.Store.SentMessageI" { Set sc=##class(%Library.GlobalEdit).GetGlobalSize($PIECE(##class(%SYS.Namespace).GetGlobalDest($NAMESPACE,"^"_g),"^",2),g,.allocated,.used,1) Write !,"<<<",allocated,">>>",! }
Set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT COUNT(*) FROM Shutter_Store.SentMessage") Do rs.%Next() Write !,"<<<",rs.%GetData(1),">>>",!""")
        return round(sum(float(x) for x in out[:2]) * 1048576 / int(out[2]))

    def alerts(self):
        return self.rows(NS, 'Set k="" For { Set k=$ORDER(^V11Rig.Alerts(k),1,x) Quit:k=""  Write !,"<<<",x,">>>",! }')


def finish(rig, keep):
    if not keep:
        rig.remove()
    print(f"\n{passed} passed, {len(failed)} failed" + ("".join("\n  " + x for x in failed)), flush=True)
    sys.exit(1 if failed else 0)


def the_day(rig, a):
    """Every shape and every way it can go wrong, played once."""
    def entry(name="Lab Out"):
        code, r = a.get("/answers")
        if code != 200:
            raise RigBroken(f"GET /answers: {code} {r}")
        return next((x for x in r["receivers"] if x["receiver"] == name), {})

    def of(kind, name="Lab Out", state="open"):
        code, r = a.get("/groups?state=" + state)
        return [g for g in r["items"] if g["kind"] == kind and g["receiver"] == name]

    def group(gid):
        return a.get(f"/groups/{gid}")[1]

    def cases(name="Lab Out"):
        return [c for c in a.get("/cases")[1].get("items", []) if c.get("receiver") == name]

    def line(name="Lab Out"):
        return next((t for t in entry(name).get("types", []) if t["type"] == "ORM^O01"), {})

    until = rig.wait_until

    step("Measure first: what was sent, what was answered and how long it took, and nothing is judged")
    check("before it is on, there is nothing to show", a.get("/answers") == (200, {"receivers": []}), a.get("/answers"))
    rig.declare("measure")
    check("the switch goes on", until(lambda: entry().get("since") and entry("Lab Two Out").get("since"), 60), entry())
    check("the Doctor and the card have the receivers whose answer comes later, and no other", [x["receiver"] for x in a.get("/answers")[1]["receivers"]] == ["Lab Out", "Lab Two Out", "Twice Out"], a.get("/answers")[1])
    for name in ("AA-1", "AE-1"):
        rig.send(DIRECT, rig.order(name), name)
    for name in ("C2-1", "C2-2"):
        rig.send(TWICE, rig.order(name), name)
    rig.flood(ORDERS, 30, "OK-A")
    rig.flood(TWO, 30, "OK-B")
    ok = until(lambda: line().get("answered") == 30 and line("Lab Two Out").get("answered") == 30, 90)
    check("30 messages to each, all answered", ok, (entry(), entry("Lab Two Out")))
    e = entry()
    check("measuring: no answer astray, a longest time, and no suggestion on the first day", e["state"] == "measuring" and e["unmatched"] == 0 and e["ambiguous"] == 0 and line()["maxSeconds"] is not None and e["suggestedLimitMinutes"] is None, e)
    check("no group", of("no_answer", state="all") == [] and of("no_case", state="all") == [])

    step("On, with a limit of five minutes: what a refusal does")
    rig.declare("on")
    check("it judges, on what was measured", until(lambda: entry().get("state") == "judging", 60), entry())
    before = len(cases())
    rig.send(ORDERS, rig.order("NO-1"), "no1")
    check("an AE on the feed opens a case", until(lambda: len(cases()) == before + 1, 60), cases())
    check("and the index says which answer refused it", until(lambda: [(r["state"], bool(r["answer"])) for r in rig.rows_like("NO-1")] == [("refused", True)], 40), rig.rows_like("NO-1"))
    rig.send(ORDERS, rig.order("TW-1"), "tw1")
    check("the same answer twice is one answer", until(lambda: [r["state"] for r in rig.rows_like("TW-1")] == ["confirmed"], 40), rig.rows_like("TW-1"))
    # Refused on the connection, sent again by a person, taken, and then refused by the application.
    before = len(cases())
    rig.send(ORDERS, rig.order("RE-1"), "re1")
    check("an AE on the connection opens a case, as before", until(lambda: len(cases()) == before + 1, 60), cases())
    check("and the index leaves that message to it", rig.rows_like("RE-1") == [], rig.rows_like("RE-1"))
    first = next(h for h in rig.headers(NS, "Lab Out") if h["control"] == "RE-1")
    heard = len(rig.alerts())
    out = rig.session(NS, f'Set sc=##class(Ens.MessageHeader).ResendDuplicatedMessage({first["id"]},.new) Write !,"<<<",$GET(new),">>>",!')
    again = re.findall(r"<<<(\d+)>>>", out)
    check("a person sends it again, and it is taken", bool(again) and until(lambda: any(h["id"] == again[0] and h["status"] == "Completed" for h in rig.headers(NS, "Lab Out")), 40), out[-200:])
    check("the application's refusal of that opens a case of its own", until(lambda: len(cases()) == before + 2, 60), cases())
    time.sleep(6)
    check("one, and with no alert beside it", len(cases()) == before + 2 and [x for x in rig.alerts()[heard:] if x.startswith("Lab Answers")] == [], rig.alerts()[heard:])
    # One order to both receivers, with one control id: each answers it, and either answer could be the other's.
    rig.send(BOTH, rig.order("OK-BOTH"), "both")
    check("two answers that each fit two receivers are guessed for neither", until(lambda: entry()["ambiguous"] == 2 and entry("Lab Two Out")["ambiguous"] == 2, 60), (entry(), entry("Lab Two Out")))
    check("both still wait", [r["state"] for r in rig.rows_like("OK-BOTH")] == ["waiting", "waiting"], rig.rows_like("OK-BOTH"))

    step("The laboratory is down for longer than the limit, with 5,000 messages; the other receiver's application falls silent for three")
    rig.lab(down=[LAB])
    if not until(lambda: not rig.listening(LAB), 20, 0.5):
        raise RigBroken("the laboratory did not go down")
    began = time.time()
    rig.flood(ORDERS, 5000, "OK-Q")
    for i in (1, 2, 3):
        rig.send(TWO, rig.order(f"MU-{i}"), f"mu{i}")
    rig.flood(TWO, 5, "OK-V")
    check("5,000 are queued, and the index has them so", until(lambda: rig.states("OK-Q") == {"queued": 5000}, 240), rig.states("OK-Q"))
    print(f"   queued: {rig.queue(NS, 'Lab Out')} at the engine")
    check("the three join a group after five minutes, with the order both receivers were sent", until(lambda: [g["openCount"] for g in of("no_answer", "Lab Two Out")] == [4], LIMIT * 60 + 120, 5), of("no_answer", "Lab Two Out", "all"))
    until(lambda: time.time() - began > LIMIT * 60 + 30, LIMIT * 60 + 60, 5)
    mine = [g for g in of("no_answer", state="all")]
    check("the queued ones are not in one: only the order both were sent is", [m["controlId"] for g in mine for m in group(g["id"])["members"]["items"]] == ["OK-BOTH"] and rig.states("OK-Q") == {"queued": 5000}, (mine, rig.states("OK-Q")))
    g = (of("no_answer", "Lab Two Out") or [{}])[0]
    words = g.get("words", [])
    print("   " + "\n   ".join(words))
    check("its words: what was taken, what was answered meanwhile, and not to send it again", len(words) == 3 and words[0].startswith("Lab Two Out accepted 4 messages and its application has not answered them within 5 minutes") and "answered 5 others in that time" in words[1] and words[2].startswith("Do not send them again"), words)
    check("who to call and what to check are on it", (g.get("call"), g.get("runbook")) == ("01632 960123", "Ring the laboratory first"), g)
    rig.lab()
    up = time.time()
    check("the laboratory comes back, and all 5,000 are confirmed", until(lambda: rig.states("OK-Q") == {"confirmed": 5000}, 400, 2), rig.states("OK-Q"))
    print(f"   from its return to the last one read: {time.time() - up:.0f} s")
    waits = line()
    check("each within the limit of its own sending", waits["maxSeconds"] < LIMIT * 60, waits)
    check("no false group", [m["controlId"] for g in of("no_answer", state="all") for m in group(g["id"])["members"]["items"]] == ["OK-BOTH"], of("no_answer", state="all"))

    step("Answers that come after the limit, and a person's close")
    before = len(cases("Lab Two Out"))
    rig.say("AA", "MU-1")
    rig.say("AE", "MU-2")
    members = lambda gid: {m["controlId"]: m for m in group(gid)["members"]["items"]}  # noqa: E731
    check("one accepted late, one refused late with its case", until(lambda: {k: m["state"] for k, m in members(g["id"]).items()} == {"MU-1": "answered_late", "MU-2": "refused_later", "MU-3": "open", "OK-BOTH": "open"}, 90), members(g["id"]))
    check("and the case is named", bool(members(g["id"])["MU-2"]["caseId"]) and len(cases("Lab Two Out")) == before + 1, members(g["id"]))
    now = group(g["id"])
    code, r = a.post(f"/groups/{g['id']}/acts", {"act": "close", "version": now["version"], "reason": "The laboratory has them"})
    check("a person closes the rest, with a reason", code == 200 and r["state"] == "closed", (code, r))
    for one in of("no_answer"):
        a.post(f"/groups/{one['id']}/acts", {"act": "close", "version": one["version"], "reason": "The laboratory has it"})

    step("Shutter is stopped between the sending and the answers, for longer than the limit")
    rig.lab(hold=True)
    time.sleep(1)
    rig.flood(ORDERS, 20, "OK-R")
    rig.send(ORDERS, rig.order("NO-R"), "nor")
    check("all are taken", until(lambda: rig.states("OK-R") == {"waiting": 20} and rig.states("NO-R") == {"waiting": 1}, 60), (rig.states("OK-R"), rig.states("NO-R")))
    sent = time.time()
    rig.asked_until_done(rig.SHUTTER, "StopProduction(60,1)", "stop")
    rig.lab()
    heard = rig.alerts()
    # The forwarder tries again for five minutes before it gives a forward up.
    check("the refusal reaches Shutter's door while nobody is behind it, and the site is told", until(lambda: any("Shutter Forwarder" in x for x in rig.alerts()[len(heard):]), 420, 5), rig.alerts()[len(heard):])
    until(lambda: time.time() - sent > LIMIT * 60 + 20, LIMIT * 60 + 60, 5)
    rig.asked_until_done(rig.SHUTTER, 'StartProduction("Shutter.Production")', "start")
    started = time.time()
    check("it reads what was answered before it calls anything silent", until(lambda: rig.states("OK-R") == {"confirmed": 20}, 90), rig.states("OK-R"))
    check("no false group", of("no_answer") == [], of("no_answer"))

    step("The whole feed stops")
    rig.lab(hold=True)
    time.sleep(1)
    rig.flood(ORDERS, 10, "OK-S")
    check("ten are unanswered after five minutes", until(lambda: [x["openCount"] for x in of("no_answer")] == [10], LIMIT * 60 + 120, 5), (of("no_answer"), entry()))
    g = (of("no_answer") or [{}])[0]
    words = g.get("words", [])
    print("   " + "\n   ".join(words))
    check("the words say to look at the feed first", bool(words) and "has been silent since" in words[0] and "Check the feed first." in words[0], words)
    rig.lab()
    check("it comes back, and the group closes by itself", until(lambda: group(g["id"]).get("state") == "closed", 90), group(g["id"]))
    check("every message in it was answered late", {m["state"] for m in group(g["id"])["members"]["items"]} == {"answered_late"}, group(g["id"])["members"])

    step("The refusal whose forward failed: nobody has a case for it")
    check("after ten minutes it is in a group of its own kind", until(lambda: [[m["controlId"] for m in group(x["id"])["members"]["items"]] for x in of("no_case")] == [["NO-R"]], 700 - min(600, time.time() - started) + 60, 5), of("no_case", state="all"))

    step("The two answers on one connection, and the application that answers there")
    check("a second answer the engine throws away is counted", until(lambda: (entry("Twice Out").get("secondAnswers") or {}).get("count", 0) > 0, 700, 10), entry("Twice Out"))
    e = entry("Twice Out")
    check("it can tell, since the connection stays open; nothing else is said of those messages", e["secondAnswers"]["canTell"] is True and [r["state"] for r in rig.rows_like("C2-")] == ["waiting", "waiting"] and of("no_answer", "Twice Out", "all") == [], (e, rig.rows_like("C2-")))
    direct = {h["control"]: h["status"] for h in rig.headers(NS, "Direct Out")}
    check("an answer on the connection is the engine's own: no row, and the refusal has its case", direct == {"AA-1": "Completed", "AE-1": "Suspended"} and rig.rows_like("AA-") + rig.rows_like("AE-") == [] and len(cases("Direct Out")) == 1, (direct, cases("Direct Out")))

    step("What it says of itself")
    doctor = rig.obj(rig.SHUTTER, "##class(Shutter.Operation.GroupWatch).Doctor().%ToJSON()")
    lines = {x["receiver"]: x for x in doctor.get("answers", {}).get("receivers", [])}
    check("the Doctor has the feed's service and its settings", (lines.get("Lab Out", {}).get("service"), lines.get("Lab Out", {}).get("ignore_inbound_ack"), lines.get("Lab Out", {}).get("ack_mode")) == ("Lab ACK In", "0", "Never"), doctor)
    check("and the second answer thrown away", any("second answer" in x for x in lines.get("Twice Out", {}).get("notes", [])), lines)
    text = json.dumps([doctor, a.get("/answers")[1], a.get("/groups?state=all")[1]] + [group(x["id"]) for x in a.get("/groups?state=all")[1]["items"]])
    check("no patient in any of it", "MRN" not in text and "SYNTH" not in text and "9997001001" not in text)
    parts = {p["name"]: p for p in a.get("/groups")[1]["parts"]}
    check("the part runs with no error", parts["answers"]["on"] and parts["answers"]["inBuild"] and not parts["answers"]["error"], parts["answers"])
    said = [x for x in rig.log_rows(rig.SHUTTER, "Group Watch") if x["type"] in ("Error", "Warning")]
    check("and nothing in the log from Group Watch", said == [], said[-3:])


def asked(rig, path):
    """One answer of the API with a sign-in of its own: the measurements wait longer than a sign-in lasts."""
    with rig.api() as a:
        code, r = a.get(path)
    if code != 200:
        raise RigBroken(f"GET {path}: {code} {r}")
    return r


def the_backlog(rig, count):
    """So many messages sent and answered while Shutter was stopped: how long it takes to have read them, and what that costs."""
    step(f"{count} messages were sent and answered while Shutter was stopped")
    rig.load_classes(NS, ("AnsSite.Backlog",))
    rig.declare("measure")
    if not rig.wait_until(lambda: (asked(rig, "/answers")["receivers"] or [{}])[0].get("since"), 60):
        raise RigBroken("the switch did not go on")
    astray = lambda: [asked(rig, "/answers")["receivers"][0][k] for k in ("unmatched", "ambiguous", "gone", "unreadable")]  # noqa: E731
    first = astray()
    rig.asked_until_done(rig.SHUTTER, "StopProduction(60,1)", "stop")
    began = time.time()
    if "<<<ok>>>" not in rig.session(NS, f'Write !,"<<<",##class(AnsSite.Backlog).Make({count},"OK-K"),">>>",!', 7200):
        raise RigBroken("the backlog was not made")
    print(f"   made in {time.time() - began:.0f} s")
    rig.asked_until_done(rig.SHUTTER, 'StartProduction("Shutter.Production")', "start")
    began, before = time.time(), rig.spent()
    ok = rig.wait_until(lambda: rig.states("OK-K") == {"confirmed": count}, 7200, 10)
    took, after = time.time() - began, rig.spent()
    check("all are read, and each has its answer", ok, rig.states("OK-K"))
    print(json.dumps({"seconds": round(took), "a_second": round(count / took, 1), "watch_cpu": after[1] - before[1] if after[0] == before[0] else None, "bytes_a_row": rig.a_row(), "load": round(os.getloadavg()[0], 2)}), flush=True)
    last = astray()
    check("and nothing went astray", last == first, (first, last))


def the_load(rig, count, rounds):
    """A feed as fast as it goes, each message answered, with the index switched on and off in turn. Each stretch with it is held
    against the two beside it, so that what else the machine does matters less than between one run and the next."""
    step(f"{count} messages in one go, {rounds} time{'' if rounds == 1 else 's'}, with the index on and off in turn")
    groups = lambda: [(g["id"], g["state"], g["openCount"]) for g in asked(rig, "/groups?state=all")["items"]]  # noqa: E731
    # All of it: sent, taken by the laboratory, answered by its application, and read by the process on the feed.
    through = lambda: rig.queue(NS, "Lab Out") + json.loads(rig.read_in_container("cat", f"{WORK}/lab-state.json"))["to_say"] + rig.queue(NS, "Lab Answers") == 0  # noqa: E731

    def switch(mode):
        rig.declare(mode)
        if mode:
            on = lambda: asked(rig, "/answers")["receivers"][0]["since"]  # noqa: E731
        else:
            on = lambda: not next(p for p in asked(rig, "/groups")["parts"] if p["name"] == "answers")["lastAt"]  # noqa: E731
        if not rig.wait_until(on, 60):
            raise RigBroken("the switch did not go " + ("on" if mode else "off"))
        if not mode:
            # What it left would be dropped as it goes on again, and that is no part of what a feed costs. Its marks go too, so that the
            # time it began then is not read as this one's.
            rig.session(rig.SHUTTER, 'Do ##class(Shutter.Store.SentMessage).%KillExtent() Kill ^Shutter.Group("mark","answers")')

    def reading():
        """The instance's own seconds, the newest header of the site's namespace, and the seconds of a processor the instance has used."""
        seconds, header = rig.rows(NS, 'Write !,"<<<",$ZHOROLOG,">>>",!,"<<<",^Ens.MessageHeaderD,">>>",!')
        return float(seconds), int(header), rig.used()

    before, slower, dearer = groups(), [], []
    for n in range(1, rounds + 1):
        switch("")
        last, mode, runs = rig.completed(), "", []
        feed = threading.Thread(target=rig.flood, args=(ORDERS, count, f"OK-L{n}X", LOADED, 7200))
        feed.start()
        while True:
            a = reading()
            time.sleep(20)
            b = reading()
            if not feed.is_alive():
                break
            # Two headers a message: to the laboratory, and its answer.
            done = (b[1] - a[1]) / 2
            runs.append((mode, done / (b[0] - a[0]), 1000 * (b[2] - a[2]) / done))
            print(f"   {'on ' if mode else 'off'} {runs[-1][1]:6.1f} messages a second, {runs[-1][2]:.2f} s of a processor a thousand; the machine's load {os.getloadavg()[0]:.1f}", flush=True)
            mode = "" if mode else "measure"
            switch(mode)
        feed.join()
        if not rig.wait_until(through, 600, 2) or not rig.wait_until(lambda: rig.completed(last) == count, 60, 2):
            raise RigBroken(f"the engine completed {rig.completed(last)} of {count}, or not all of their answers came in")
        for i in range(1, len(runs) - 1):
            if runs[i][0]:
                beside = [(x + y) / 2 for x, y in zip(runs[i - 1][1:], runs[i + 1][1:])]
                slower.append(100 * (1 - runs[i][1] / beside[0]))
                dearer.append(100 * (runs[i][2] / beside[1] - 1))
    if len(slower) < 3:
        raise RigBroken(f"too few messages to compare: {len(slower)} stretches with the index")
    (slow, error), (dear, about) = ((statistics.mean(x), 2 * statistics.stdev(x) / len(x) ** 0.5) for x in (slower, dearer))
    print(f"\n{len(slower)} stretches with the index, each beside two without: the feed {slow:+.1f}% slower, give or take {error:.1f}; {dear:+.1f}% more of a processor a message, give or take {about:.1f}")
    check("no group: nothing is judged in measure", groups() == before, (before, groups()))
    if error > 2:
        raise RigBroken("this machine was too busy to say whether that is more than 2%: use a quieter one, or more messages")
    check("no more than 2% slower", slow <= 2, slower)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--ctr", required=True)
    ap.add_argument("--port", type=int, required=True)
    ap.add_argument("--image", default="irishealth-community:2027.1.0AI.109.0")
    ap.add_argument("--module", default="", help="core on IRIS 2026.2")
    ap.add_argument("--keep", action="store_true", help="leave the instance up")
    ap.add_argument("--reuse", action="store_true", help="an instance a run with --keep left up")
    ap.add_argument("--backlog", type=int, default=0, help="measure how it catches up with this many messages")
    ap.add_argument("--load", type=int, default=0, help="measure what the index costs a feed of this many messages")
    ap.add_argument("--rounds", type=int, default=1)
    args = ap.parse_args()
    rig = AnswersRig(args.ctr, args.port, args.image, args.module)
    try:
        if not args.reuse:
            step("A stock instance, Shutter without the demo, and the site")
            rig.start()
            rig.install()
            rig.add_answers()
        rig.lab_up()
        if args.backlog:
            the_backlog(rig, args.backlog)
        if args.load:
            the_load(rig, args.load, args.rounds)
        if not args.backlog and not args.load:
            with rig.api() as a:
                the_day(rig, a)
    except RigBroken as e:
        print(f"RIG BROKEN: {e}", file=sys.stderr)
        sys.exit(3)
    finish(rig, args.keep)


if __name__ == "__main__":
    main()
