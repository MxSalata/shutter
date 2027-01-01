#!/usr/bin/env python3
"""One group for each cause of a refusal (CONTRACTS 21.5), on a real production: a made-up laboratory (groups_site/receiver.py) refuses
orders for three causes the site has named and one it has not, and refuses some of the patients' registrations.

    python3 tests/e2e/groups_check.py --ctr NAME --port PORT --image IMAGE [--module core] [--keep] [--reuse]

A stock instance of its own, with Shutter and no demo; no model and no API key. It plays: a refusal from before the switch, which stays out;
40 refusals, which make four groups; what was sent before about the patients of a group, a registration that failed, one that was
accepted and none, and two hospital numbers under one NHS number; the findings on a refused registration; a refusal on a feed of its
own; a close with the cases, and the next refusal after it; a message typed in by hand, then an outage at the same receiver, whose
set must offer neither that one nor any that was refused; two messages that failed for want of a connection and were refused when they
were sent again; and the switch going off and on again. Nowhere in what Shutter keeps or
shows of a group is a patient's number or a word of the receiver's. About ten minutes. Exit status 0, 1 when a check failed, 3
when the rig broke.
"""
import argparse
import json
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "v11_rig"))
from rig import Rig, RigBroken, WORK, hl7_bytes, stamp  # noqa: E402

NS = "RIGGROUPS"
ORDERS, ADT, FED = 7811, 7812, 7814
LAB, REGISTRATIONS, FEDLAB = 7911, 7912, 7913
QUEUE = "Shutter sees a failed merge only when the receiver refuses the message. One that waits in the receiver's own queue can't be seen from here: check that queue too."
# What no group, notice, log line or mark may hold: the patients' numbers and names, and the receiver's words.
SECRETS = ("PATN", "FIRST76", "SECOND77", "9990000417", "SYNTH", "front desk", "etails differ from", "Unknown key identifier")
passed, failed = 0, []


def check(name, ok, detail=""):
    global passed
    if ok:
        passed += 1
    else:
        failed.append(name)
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else f": {str(detail)[:1200]}"), flush=True)


def step(title):
    print(f"\n== {time.strftime('%H:%M:%S')} {title}", flush=True)


def order(control, hospital, nhs=""):
    now = stamp()
    return hl7_bytes([f"MSH|^~\\&|ORDERS|HOSP|LAB|HOSP|{now}||ORM^O01^ORM_O01|{control}|P|2.5.1",
                      f"PID|1||{hospital}^^^HOSP^MR{'~' + nhs + '^^^NHS^NH' if nhs else ''}||SYNTH^RIG||19751120|F",
                      f"PV1|1|I|WARD-A^BAY1^01^HOSP||||||||||||||||ENC-{control}", f"ORC|NW|{control}||||||||{now}", f"OBR|1|{control}||FBC^Full blood count^L|||{now}"])


def registration(event, control, hospital, nhs=""):
    now = stamp()
    return hl7_bytes([f"MSH|^~\\&|PAS|HOSP|LAB|HOSP|{now}||ADT^{event}^{'ADT_A05' if event == 'A28' else 'ADT_A01'}|{control}|P|2.5.1", f"EVN|{event}|{now}||||{now}",
                      f"PID|1||{hospital}^^^HOSP^MR{'~' + nhs + '^^^NHS^NH' if nhs else ''}||SYNTH^RIG||19751120|F", "PV1|1|N"])


class GroupsRig(Rig):
    PRODUCTIONS = {NS: "GrpSite.Production"}
    SITE_CLASSES = {NS: ("V11Rig.AlertLog", "GrpSite.Production")}

    def load_classes(self, ns, names, folder=WORK):
        subprocess.run(["docker", "cp", os.path.join(HERE, "groups_site") + "/.", f"{self.ctr}:{WORK}"], check=True)
        super().load_classes(ns, names, folder)

    # ---- The receivers ----

    def receivers_up(self):
        subprocess.run(["docker", "exec", self.ctr, "pkill", "-f", "receiver.py"], capture_output=True)
        subprocess.run(["docker", "exec", self.ctr, "sh", "-c", f"rm -f {WORK}/heard-7911.txt {WORK}/heard-7912.txt {WORK}/heard-7913.txt"], check=True)
        self.down()
        subprocess.run(["docker", "exec", "-d", self.ctr, "python3", f"{WORK}/receiver.py", WORK, "20000"], check=True)
        for port in (LAB, REGISTRATIONS, FEDLAB):
            if not self.wait_until(lambda: self.listening(port), 20, 0.5):
                raise RigBroken(f"nothing listens on {port}")

    def down(self, *ports):
        path = self.put_file(json.dumps({"down": list(ports)}).encode(), "receiver.part")
        subprocess.run(["docker", "exec", self.ctr, "mv", path, f"{WORK}/receiver.json"], check=True)

    def sent_to(self, port):
        return self.read_in_container("sh", "-c", f"cat {WORK}/heard-{port}.txt 2>/dev/null || true").split()

    # ---- The site ----

    def add_answers(self):
        """The process on the feed, as onboarding adds it: its class is in the namespace only once Shutter is connected."""
        out = self.session(NS, """Set p=##class(Ens.Config.Production).%OpenId("GrpSite.Production"),i=##class(Ens.Config.Item).%New()
Set i.Name="Lab Answers",i.ClassName="Shutter.Intake.AckProcess",i.PoolSize=1,i.Enabled=1
Set s=##class(Ens.Config.Setting).%New(),s.Target="Host",s.Name="Receiver",s.Value="Fed Out" Do i.Settings.Insert(s)
Do p.Items.Insert(i) Set sc=p.%Save() Set:sc sc=p.SaveToClass() Set:sc sc=##class(Ens.Director).UpdateProduction(60,1) Write !,"<<<",$SELECT(sc:"ok",1:$SYSTEM.Status.GetErrorText(sc)),">>>",!""")
        if "<<<ok>>>" not in out:
            raise RigBroken("the process on the feed was not added: " + out[-500:])

    def declare(self, on):
        """The receivers' entries, as a person saves them."""
        rules = [{"id": "lab-code", "cause": "unknown_code", "label": "Test code not in the lab's table", "code": "103", "call": "Lab systems, 01632 960200"},
                 {"id": "no-patient", "cause": "patient_not_found", "label": "Patient not known", "phrase": "Patient not found"},
                 {"id": "details", "cause": "demographics_mismatch", "label": "Details differ", "code": "204", "phrase": "Details differ"}]
        entries = []
        for name, category, more in (("Lab Out", "orders_results", {"engine_resend": True, "refusal_causes": {"enabled": on, "adt_items": ["ADT to Lab"], "rules": rules}}),
                                     ("ADT to Lab", "current_state", {"refusal_causes": {"enabled": on}}),
                                     ("Fed Out", "orders_results", {"ack_level": "commit", "app_ack": {"mode": "measure", "feed": "Lab Answers"}, "refusal_causes": {"enabled": on, "rules": rules[:1]}})):
            entries.append({"name": name, "system": "A made-up laboratory", "category": category, "tier": 3, "watch": {"namespace": NS, "item": name}, "duplicates": {"behaviour": "unknown"},
                            "call": "Lab duty desk, 01632 960123", "runbook": "Ring the laboratory first", **more})
        path = self.put_file(json.dumps({"receivers": entries}).encode(), "groups-profile.json")
        out = self.session(self.SHUTTER, f'''Set s=##class(%Stream.FileCharacter).%New() Do s.LinkToFile("{path}") Set p=##class(Shutter.Store.SiteProfile).Current(),d={{}}.%FromJSON(s),p.receivers=d.receivers,p.recovery={{"mode":"enabled"}}
Set sc=##class(Shutter.Store.SiteProfile).Store(p.%ToJSON(),"the groups check","the check") Write !,"<<<",$SELECT(sc:"ok",1:$SYSTEM.Status.GetErrorText(sc)),">>>",!''')
        if "<<<ok>>>" not in out:
            raise RigBroken("the profile was refused: " + out[-600:])

    def watch(self, on):
        """Group Watch paused, so that its next poll sees everything at once, or running again."""
        out = self.session(self.SHUTTER, f'Set sc=##class(Ens.Director).EnableConfigItem("Group Watch",{int(on)},1) Write !,"<<<",$SELECT(sc:"ok",1:$SYSTEM.Status.GetErrorText(sc)),">>>",!')
        if "<<<ok>>>" not in out:
            raise RigBroken("Group Watch did not change: " + out[-300:])

    def marks(self):
        """All that Shutter keeps under its groups' global, as text."""
        return "\n".join(self.rows(self.SHUTTER, 'Set n="^Shutter.Group" For { Set n=$QUERY(@n) Quit:n=""  Write !,"<<<",n,"=",$SELECT($LISTVALID(@n):$LISTTOSTRING(@n,"|",1),1:@n),">>>",! }'))


def finish(rig, keep):
    if not keep:
        rig.remove()
    print(f"\n{passed} passed, {len(failed)} failed" + ("".join("\n  " + x for x in failed)), flush=True)
    sys.exit(1 if failed else 0)


def play(rig, a):
    until = rig.wait_until

    def groups(receiver="Lab Out", state="open"):
        """The receiver's cause groups by rule id, "" for the one with no cause."""
        code, r = a.get("/groups?state=" + state)
        if code != 200:
            raise RigBroken(f"GET /groups: {code} {str(r)[:300]}")
        return {g.get("ruleId") or "": g for g in r["items"] if g["kind"] == "cause" and g["receiver"] == receiver}

    def group(gid):
        return a.get(f"/groups/{gid}")[1]

    def members(gid):
        return {m["controlId"]: m for m in group(gid)["members"]["items"]}

    def cases():
        """{control id: case} of the site's cases."""
        return {c.get("sourceMessageId"): c for c in a.get("/cases?limit=500")[1].get("items", []) if c.get("sourceNamespace") == NS}

    def case_of(control, state=""):
        until(lambda: control in cases() and (not state or cases()[control]["state"] == state), 120)
        return cases().get(control, {})

    def outage():
        for o in a.get("/outages")[1].get("items", []):
            if o.get("receiver") == "Lab Out" and o.get("state") != "closed":
                return a.get(f"/outages/{o['id']}")[1]
        return {}

    def listed(name):
        return [x.get("controlId") for x in (outage().get("lists") or {}).get(name, [])]

    def part():
        return {p["name"]: p for p in a.get("/groups")[1]["parts"]}["causes"]

    def turned(on):
        """The switch, and Group Watch has seen it: it keeps no note of a part that is off."""
        rig.declare(on)
        return until(lambda: bool(part()["lastOkAt"]) is on, 60, 1)

    tag = time.strftime("%H%M%S")

    def name(kind, n):
        return f"{kind}-{tag}{n}"

    step("A refusal from before the switch, then the switch")
    check("off at first", turned(False), part())
    for g in a.get("/groups?state=open")[1]["items"]:  # an earlier run's, on an instance that was kept
        a.post(f"/groups/{g['id']}/acts", {"act": "close", "version": g["version"], "reason": "An earlier run's"})
    old = name("C103", "OLD")
    rig.send(ORDERS, order(old, "PATN0"), "old")
    check("it has its case, as before", bool(case_of(old).get("caseId")), cases())
    check("on, and it runs", turned(True), part())

    step("The registrations: three fail, three are taken, and one patient went out under two hospital numbers")
    rig.watch(False)
    for n in range(1, 7):
        control = name("C207" if n < 4 else "OK", f"R{n}")
        rig.send(ADT, registration("A28", control, f"PATN{n}"), control)
    other = name("OK", "R7")
    rig.send(ADT, registration("A08", other, "SECOND77", "9990000417"), other)
    check("the laboratory had all seven", until(lambda: len(rig.sent_to(REGISTRATIONS)) == 7, 60), rig.sent_to(REGISTRATIONS))
    heads = {h["control"]: h for h in rig.headers(NS, "ADT to Lab")}
    check("three are suspended, four completed", [heads[name("C207" if n < 4 else "OK", f"R{n}")]["status"] for n in range(1, 8)] == ["Suspended"] * 3 + ["Completed"] * 4, heads)

    step("Forty orders refused: ten for each of three causes, and ten for reasons no rule names")
    mine = []
    for n in range(1, 11):
        mine += [(name("C103", n), order(name("C103", n), f"PATN{20 + n}")), (name("NOPAT", n), order(name("NOPAT", n), f"PATN{n}")),
                 (name("DIFF", n), order(name("DIFF", n), "FIRST76", "9990000417") if n == 1 else order(name("DIFF", n), f"PATN{40 + n}", "")),
                 (name("C207" if n < 8 else "C101", n), order(name("C207" if n < 8 else "C101", n), f"PATN{60 + n}"))]
    for control, data in mine:
        rig.send(ORDERS, data, control)
    check("each has its case", until(lambda: len(set(c for c, _ in mine) & set(cases())) == 40, 240), len(cases()))
    began = time.time()
    rig.watch(True)
    ok = until(lambda: {k: g["openCount"] for k, g in groups().items()} == {"lab-code": 10, "no-patient": 10, "details": 10, "": 10}, 90, 1)
    print(f"   from Group Watch's start to four groups of ten: {time.time() - began:.0f} s")
    check("forty refusals make four groups of ten", ok, {k: g["openCount"] for k, g in groups().items()})
    now = groups()
    if len(now) < 4:
        raise RigBroken("without the groups there is nothing more to check")
    check("the one from before the switch is in none", all(old not in members(g["id"]) for g in now.values()))
    check("each says its cause and how many", [now[k]["words"][0] for k in ("lab-code", "no-patient", "details", "")] == [
        "Lab Out refused 10 messages for one cause: Test code not in the lab's table.", "Lab Out refused 10 messages for one cause: Patient not known.",
        "Lab Out refused 10 messages for one cause: Details differ.", "Lab Out refused 10 messages, and no rule of the site's names the cause."], [g["words"] for g in now.values()])
    check("and since when it counts", all("Refusals are counted since " in g["words"][1] for g in now.values()), [g["words"] for g in now.values()])
    check("who to call: the rule's own, else the receiver's", (now["lab-code"]["call"], now["no-patient"]["call"], now[""]["runbook"]) == ("Lab systems, 01632 960200", "Lab duty desk, 01632 960123", "Ring the laboratory first"), now)
    codes = {c["code"]: c["count"] for c in group(now[""]["id"]).get("codes", [])}
    check("the one with no cause counts its codes", codes == {"207": 7, "101": 3}, group(now[""]["id"]).get("codes"))
    check("each message is there by the delivery's own header", {m["headerId"] for m in members(now["lab-code"]["id"]).values()} == {h["id"] for h in rig.headers(NS, "Lab Out") if h["control"] in [name("C103", n) for n in range(1, 11)]}, members(now["lab-code"]["id"]))
    check("a registration it refused is in that receiver's own group", until(lambda: groups("ADT to Lab").get("", {}).get("openCount") == 3, 30), groups("ADT to Lab"))

    step("What was sent before about their patients")
    gid = now["no-patient"]["id"]
    check("one look answered all ten", until(lambda: all(m.get("seen") for m in members(gid).values()), 60), members(gid))
    seen = {n: members(gid)[name("NOPAT", n)].get("seen") or {} for n in range(1, 11)}
    check("three: a registration failed, by its header, with its case", all(seen[n].get("word") == "failed" and seen[n].get("headerId") == heads[name("C207", f"R{n}")]["id"] and seen[n].get("event") == "A28" and seen[n].get("caseId") == cases()[name("C207", f"R{n}")]["caseId"] for n in (1, 2, 3)), seen)
    check("three: one was accepted", all(seen[n].get("word") == "accepted" and seen[n].get("headerId") == heads[name("OK", f"R{n}")]["id"] for n in (4, 5, 6)), seen)
    check("four: none, and since when it read", all(seen[n].get("word") == "none" and seen[n].get("since") for n in (7, 8, 9, 10)), seen)
    words = " ".join(group(gid)["words"])
    print("   " + "\n   ".join(group(gid)["words"]))
    check("the card counts them", "For 3 of them an A28 or another registration of the patient failed" in words and "For 3 of them one was accepted" in words and "None was seen for 4 of them" in words, words)
    gid = now["details"]["id"]
    check("two hospital numbers: the other message is named by its header", until(lambda: (members(gid)[name("DIFF", 1)].get("seen") or {}).get("secondHeaderId") == heads[other]["id"], 60), members(gid)[name("DIFF", 1)])
    check("and the others say what they had not", all((members(gid)[name("DIFF", n)].get("seen") or {}).get("why") == "no_nhs" for n in range(2, 11)), members(gid))
    print("   " + "\n   ".join(group(gid)["words"]))
    check("the card says that a merge can wait at the receiver", QUEUE in group(gid)["words"], group(gid)["words"])

    step("The findings on a refused registration")
    path = f"/cases/{case_of(name('C207', 'R1'))['caseId']}/snapshot"
    check("its evidence is collected", until(lambda: a.get(path)[0] == 200, 120), a.get(path))
    text = json.dumps(a.get(path)[1])
    check("and has what the receiver answered, by field", "\"findings\"" in text and "code 207" in text, text[:900])

    step("A refusal on a feed of its own")
    fed = name("C103", "FED")
    rig.send(FED, order(fed, "PATN90"), "fed")
    check("the engine calls it completed", until(lambda: [h["status"] for h in rig.headers(NS, "Fed Out") if h["control"] == fed] == ["Completed"], 60), rig.headers(NS, "Fed Out"))
    began = time.time()
    check("its answer names the cause", until(lambda: groups("Fed Out").get("lab-code", {}).get("openCount") == 1, 150, 1), (groups("Fed Out"), cases().get(fed)))
    print(f"   in {time.time() - began:.0f} s")
    g = groups("Fed Out").get("lab-code")
    check("with its code", bool(g) and members(g["id"])[fed]["code"] == "103", g and members(g["id"]))

    step("The cause is mended: a person closes the group with its cases, and the next refusal opens another")
    for n in range(1, 11):
        case_of(name("C103", n), "escalated")
    g = group(now["lab-code"]["id"])
    code, r = a.post(f"/groups/{g['id']}/acts", {"act": "close_cases", "version": g["version"], "reason": "The lab's table has the code now"})
    check("the cases are asked to close", code == 200, (code, str(r)[:500]))
    closed = lambda: all(cases()[name("C103", n)]["state"] == "resolved" for n in range(1, 11))  # noqa: E731
    check("all ten close", until(closed, 180), {k: v["state"] for k, v in cases().items() if k.startswith("C103")})
    check("the group closes with them", until(lambda: group(g["id"])["state"] == "closed", 60), group(g["id"]).get("state"))
    check("the case from before is as it was", cases()[old]["state"] != "resolved", cases()[old])
    again = name("C103", "AGAIN")
    rig.send(ORDERS, order(again, "PATN91"), "again")
    check("the next refusal opens a new group", until(lambda: groups().get("lab-code", {}).get("openCount") == 1, 90), groups())
    fresh = groups().get("lab-code", {})
    check("which names the closed one", (fresh.get("previous") or {}).get("id") == g["id"] and fresh.get("id") != g["id"], fresh)

    step("One refused order is typed in by hand; then the laboratory goes away for five more")
    typed = name("NOPAT", 7)
    case_of(typed, "escalated")
    g = group(now["no-patient"]["id"])
    code, r = a.post(f"/groups/{g['id']}/acts", {"act": "handled_by_hand", "version": g["version"], "namespace": NS, "headerId": members(g["id"])[typed]["headerId"], "note": "typed in at the laboratory"})
    check("recorded from the group", code == 200 and r.get("openCount") == 9 and r.get("notDone") == [], (code, str(r)[:500]))
    check("its case is closed", bool(case_of(typed, "resolved").get("state") == "resolved"), cases()[typed])
    rig.down(LAB)
    if not until(lambda: not rig.listening(LAB), 20, 0.5):
        raise RigBroken("the laboratory did not go away")
    late = [name("OK", f"L{n}") for n in range(1, 6)]
    for control in late:
        rig.send(ORDERS, order(control, "PATN7" if control == late[0] else f"PATN{control[-1]}00"), control)
    status = lambda: {h["control"]: h["status"] for h in rig.headers(NS, "Lab Out") if h["control"] in late}  # noqa: E731
    check("the five fail", until(lambda: list(status().values()) == ["Error"] * 5, 240), status())
    check("each has its case, and none is in a group", until(lambda: set(late) <= set(cases()), 120) and not any(set(late) & set(members(x["id"])) for x in groups().values()), cases().keys())
    for control in late:
        case_of(control, "escalated")
    check("an outage opens", until(outage, 180), a.get("/outages"))
    code, r = a.post(f"/cases/{cases()[late[1]]['caseId']}/close", {"reason": "typed in at the laboratory", "typedIn": True})
    check("one of the five is typed in through its case", code == 202, (code, str(r)[:400]))
    rig.down()
    rest = [late[0]] + late[2:]
    ok = until(lambda: outage().get("state") == "offered" and listed("offered") == rest, 420)
    check("the laboratory is back, and the set offers the other four and nothing that was refused", ok, (outage().get("state"), outage().get("lists")))
    check("neither typed one is offered", not {typed, late[1]} & set(listed("offered")), listed("offered"))
    o = outage()
    before = len(rig.sent_to(LAB))
    code, r = a.post(f"/outages/{o['id']}/approvals", {"digest": (o.get("set") or {}).get("digest"), "version": o.get("version"), "note": "checked with the duty desk", "receiverChecked": True})
    check("approved", code == 200, (code, str(r)[:400]))
    until(lambda: len(rig.sent_to(LAB)) - before >= len(rest), 240)
    check("the laboratory had those four once each, in order, and nothing else", rig.sent_to(LAB)[before:] == rest, rig.sent_to(LAB)[before:])
    check("their cases close, and the outage with them", until(lambda: not outage() and all(cases()[x]["state"] == "resolved" for x in rest), 300), (outage().get("state"), {x: cases()[x]["state"] for x in rest}))

    step("Two messages that no connection took are sent again, and refused")
    unheard = {"ADT to Lab": name("C207", "LATER"), "Fed Out": name("C103", "LATER")}
    rig.down(REGISTRATIONS, FEDLAB)
    if not until(lambda: not rig.listening(REGISTRATIONS) and not rig.listening(FEDLAB), 20, 0.5):
        raise RigBroken("the two receivers did not go away")
    was = {item: {k: g["openCount"] for k, g in groups(item).items()} for item in unheard}
    rig.send(ADT, registration("A28", unheard["ADT to Lab"], "PATN94"), "unheard")
    rig.send(FED, order(unheard["Fed Out"], "PATN95"), "unheard-fed")
    first = {}
    for item, control in unheard.items():
        check(f"{item}: it has the case of that failure", bool(case_of(control, "escalated").get("caseId")), cases().get(control))
        first[item] = next((h for h in rig.headers(NS, item) if h["control"] == control), {})
    check("which is no refusal", [a.get(f"/cases/{cases()[c]['caseId']}")[1].get("failureOutcome") for c in unheard.values()] == ["error", "error"], [cases().get(c) for c in unheard.values()])
    check("and is in no group", {item: {k: g["openCount"] for k, g in groups(item).items()} for item in unheard} == was, was)
    rig.down()
    if not until(lambda: rig.listening(REGISTRATIONS) and rig.listening(FEDLAB), 20, 0.5):
        raise RigBroken("the two receivers did not come back")
    for item, h in first.items():
        rig.session(NS, f"Do ##class(Ens.MessageHeader).ResubmitMessage({h['id']})")
    check("one is suspended, the other completed", until(lambda: {item: next(h["status"] for h in rig.headers(NS, item) if h["id"] == first[item]["id"]) for item in first} == {"ADT to Lab": "Suspended", "Fed Out": "Completed"}, 60),
          [h for item in first for h in rig.headers(NS, item)][-2:])
    began = time.time()
    for item, rule in (("ADT to Lab", ""), ("Fed Out", "lab-code")):
        check(f"{item}: its case joins the group", until(lambda: unheard[item] in members(groups(item)[rule]["id"]), 150, 1), (groups(item), cases().get(unheard[item])))
        m = members(groups(item)[rule]["id"]).get(unheard[item], {})
        own = [c["caseId"] for c in a.get("/cases?limit=500")[1]["items"] if c.get("sourceMessageId") == unheard[item]]
        check("by the delivery's own header, with a case of its own and the code", (m.get("headerId"), m.get("code")) == (first[item]["id"], "207" if rule == "" else "103") and m.get("caseId") in own, (m, own))
    print(f"   in {time.time() - began:.0f} s")

    step("What it keeps and what it says")
    everything = a.get("/groups?state=all")[1]
    doctor = rig.obj(rig.SHUTTER, "##class(Shutter.Operation.GroupWatch).Doctor().%ToJSON()")
    log = [x for x in rig.log_rows(rig.SHUTTER, "Group Watch")]
    text = json.dumps([everything, doctor, log] + [group(x["id"]) for x in everything["items"]]) + rig.marks()
    check("no number or name of a patient, and none of the receiver's words", not [x for x in SECRETS if x in text], [x for x in SECRETS if x in text])
    causes = {x["receiver"]: x for x in doctor.get("causes", {}).get("receivers", [])}
    print("   " + json.dumps(causes))
    check("the Doctor has each receiver's rules and what none of them names", causes.get("Lab Out", {}).get("rules") == 3 and causes.get("Lab Out", {}).get("no_rule_fits") == 10 and causes.get("ADT to Lab", {}).get("rules") == 0 and "There is no rule yet" in str(causes.get("ADT to Lab", {}).get("notes")), causes)
    check("nothing waits and nothing was lost", doctor["causes"]["waiting"] == 0 and all(x["not_placed"] == 0 for x in causes.values()), doctor["causes"])
    check("the part runs with no error", part()["on"] and part()["inBuild"] and not part()["error"], part())
    said = [x for x in log if x["type"] in ("Error", "Warning")]
    check("and nothing in the log from Group Watch", said == [], said[-3:])

    step("The switch goes off, and on again")
    was = {k: sorted(members(g["id"])) for k, g in groups().items()}
    check("off", turned(False), part())
    off, on = name("C103", "OFF"), name("C103", "ON")
    rig.send(ORDERS, order(off, "PATN92"), "off")
    check("the next refusal has its case", bool(case_of(off).get("caseId")), cases().keys())
    check("on again", turned(True), part())
    time.sleep(20)
    check("it is in no group, now or once the switch is on again, and the open ones stayed for a person", {k: sorted(members(g["id"])) for k, g in groups().items()} == was and len(was) == 4, (was, groups()))
    rig.send(ORDERS, order(on, "PATN93"), "on")
    check("the one after it is", until(lambda: groups()["lab-code"]["openCount"] == 2 and on in members(groups()["lab-code"]["id"]), 90), groups()["lab-code"])


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--ctr", required=True)
    ap.add_argument("--port", type=int, required=True)
    ap.add_argument("--image", default="irishealth-community:2027.1.0AI.109.0")
    ap.add_argument("--module", default="", help="core on IRIS 2026.2")
    ap.add_argument("--keep", action="store_true", help="leave the instance up")
    ap.add_argument("--reuse", action="store_true", help="an instance a run with --keep left up")
    args = ap.parse_args()
    rig = GroupsRig(args.ctr, args.port, args.image, args.module)
    try:
        if not args.reuse:
            step("A stock instance, Shutter without the demo, and the site")
            rig.start()
            rig.install()
            rig.add_answers()
        rig.receivers_up()
        with rig.api() as a:
            play(rig, a)
    except RigBroken as e:
        print(f"RIG BROKEN: {e}", file=sys.stderr)
        sys.exit(3)
    finish(rig, args.keep)


if __name__ == "__main__":
    main()
