#!/usr/bin/env python3
"""Notices to a site's own alert process (docs/INSTALL.md 9.11, CONTRACTS 21.7), played on a real instance, on stock classes.

    python3 tests/e2e/notices_check.py [--reuse] [--keep] [--port 52794] [--ctr notices-check] [--image IMAGE] [--module core]

Installs Shutter without the demo beside hospital namespaces that run their own productions, onboards them, and turns notices on.
PATHOLOGY has an alert consumer of its own, so a notice reaches it as an alert; PAS has none, so its notices go by email, to a
mail server that keeps what it is sent, until a person gives its alerts somewhere to go. Played: an approval that waits and is about
to expire, a group that opens, what was open before, a receiver with no address, no mail server, a stop of the productions and then
a kill of IRIS between the raising and its record, shadow mode, an account for the productions that the site has cut down, groups
whose namespace is a caller's words, and a group that Shutter opens itself. No notice opens a case, and none carries an identifier,
a name or a receiver's words. It needs Docker and no API key: no model is called. Run from the repository's root. --module loads
that folder of the repository (core, on 2026.2); --reuse keeps a running container, --keep leaves it. Exit status 1 when a check fails.
"""
import argparse
import http.cookiejar
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.join(HERE, "onboard_site")
ROOT = os.path.dirname(os.path.dirname(HERE))
PW = "Notices-2026x"
HOME = "/home/irisowner"
SIGN_IN = "https://shutter.example/shutter/"
# What the fixtures hold and no notice may: a control id, a header, a patient, and a label with a receiver's words in it.
LABEL = "SYNTH^JANE MRN-LABEL-7 not on file"
SECRETS = ["SYNTH", "MRN", "9997001001", "19751120", "ENC-", "NOTCTL", "987654", "not on file", "WARD-A", "0800 496", "sign-in.example"]
# What somebody who holds the forwarder's sign-in could give as a case's namespace, which a group can take from its cases.
WORDS = ["Ring 0800 496 0123 about the lab results", "https://sign-in.example/shutter?next=1"]

ap = argparse.ArgumentParser()
ap.add_argument("--reuse", action="store_true")
ap.add_argument("--keep", action="store_true")
ap.add_argument("--port", type=int, default=52794)
ap.add_argument("--ctr", default="notices-check")
ap.add_argument("--image", default="irishealth-community:2027.1.0AI.109.0")
ap.add_argument("--module", default="")
args = ap.parse_args()
CTR = args.ctr
TARGET = f"{HOME}/pkg/{args.module}" if args.module else f"{HOME}/pkg"
URL = f"http://127.0.0.1:{args.port}/api/shutter"
failed = []
passed = 0


def check(name, ok, detail=""):
    global passed
    print(("  ok    " if ok else "  FAIL  ") + name + ("" if ok else f"\n        {str(detail)[:1500]}"), flush=True)
    if ok:
        passed += 1
    else:
        failed.append(name)
    return ok


def step(title):
    print(f"\n[{time.strftime('%H:%M:%S')}] {title}", flush=True)


def session(ns, code, timeout=400):
    r = subprocess.run(["docker", "exec", "-i", CTR, "iris", "session", "IRIS", "-U", ns], input=code + "\nHalt\n", capture_output=True, text=True, timeout=timeout, errors="replace")
    return r.stdout


def said(ns, code, timeout=300):
    """The lines a session wrote as <<<...>>>."""
    return re.findall(r"<<<(.*?)>>>", session(ns, code, timeout), re.S)


def value(ns, expr, timeout=300):
    """One ObjectScript expression's value."""
    out = said(ns, f'Set %v = {expr}\nWrite !,"<<<",%v,">>>",!', timeout)
    if not out:
        raise RuntimeError(f"no value for {expr} in {ns}")
    return out[-1]


def query(ns, sql):
    """The rows of a query, each a dict by the names its columns are given."""
    text = sql.replace('"', '""')
    out = said(ns, f'''Set rs=##class(%SQL.Statement).%ExecDirect(,"{text}") If rs.%SQLCODE<0 Write !,"<<<",{{"error":(rs.%Message)}}.%ToJSON(),">>>",!
While rs.%Next() {{ Set o={{}} For i=1:1:rs.%ResultColumnCount {{ Do o.%Set(rs.%GetMetadata().columns.GetAt(i).colName,rs.%GetData(i)) }} Write !,"<<<",o.%ToJSON(),">>>",! }}''')
    rows = [json.loads(o) for o in out]
    if rows and "error" in rows[0]:
        raise RuntimeError(rows[0]["error"])
    return rows


def until(what, seconds=180, every=2):
    """What it answers once that is true, or its last answer."""
    end = time.time() + seconds
    while True:
        got = what()
        if got or time.time() > end:
            return got
        time.sleep(every)


jar = http.cookiejar.CookieJar()
opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))


def api(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(URL + path, data=data, method=method, headers={"X-Requested-With": "Shutter", "Content-Type": "application/json"})
    try:
        with opener.open(req, timeout=60) as r:
            text, code = r.read().decode(), r.status
    except urllib.error.HTTPError as e:
        text, code = e.read().decode(), e.code
    try:
        return code, json.loads(text)
    except ValueError:
        return code, text


def profile_edit(change):
    code, prof = api("GET", "/site-profile")
    body = prof["profile"]
    change(body)
    body["expectedVersion"] = prof["version"]
    code, ans = api("PUT", "/site-profile", body)
    return check("the profile is saved", code == 200, ans)


def receiver(body, name):
    return next(r for r in body["receivers"] if r["name"] == name)


def onboard(what, ns):
    return json.loads(value("SHUTTER", f'##class(Shutter.Setup).Onboard{what}("{ns}","")'))


def dos(plan):
    return [a["do"] for a in plan["actions"]]


def watched(ns):
    d = json.loads(value("SHUTTER", "##class(Shutter.Setup).Doctor(1)"))
    return next((w for w in d.get("watched_namespaces", []) if w["namespace"] == ns), None)


def doctor():
    return (json.loads(value("SHUTTER", "##class(Shutter.Setup).Doctor(1)")).get("groups") or {}).get("notices") or {}


def part(name="notices"):
    """One of Group Watch's parts, as GET /groups gives it."""
    return next(p for p in api("GET", "/groups")[1]["parts"] if p["name"] == name)


def polls(n=2, name="notices"):
    """Waits until the part has run n times more."""
    last, seen = part(name).get("lastAt"), 0

    def more():
        nonlocal last, seen
        at = part(name).get("lastAt")
        if at != last:
            last, seen = at, seen + 1
        return seen >= n
    return until(more)


def group(kind, name, ns, n=1, rule="", cause=""):
    """Opens a group as Group Watch's own parts do, with n messages in it; its number."""
    global headers
    headers += n
    code = f'''Set p={{"kind":"{kind}","receiver":"{name}","namespace":"{ns}","ruleId":"{rule}","cause":"{cause}","label":"{LABEL}","call":"{LABEL}"}}
For i=1:1:{n} Set h={headers}-i,sc=##class(Shutter.Store.Group).Put(p,{{"namespace":"{ns}","headerId":(h),"controlId":("NOTCTL"_h),"at":(##class(Shutter.Util.Time).NowUTC()),"code":"204"}},.g)
Write !,"<<<",$SELECT(sc:g.%Id(),1:$SYSTEM.Status.GetErrorText(sc)),">>>",!'''
    return said("SHUTTER", code)[-1]


headers = 987654000
SAID = []  # every notice met on the way: turning notices off and on again takes the text out of the table


def notice(event, subject):
    got = query("SHUTTER", f"SELECT ID, Event, Subject, Receiver, Namespace, State, Route, Number AS Num, Text AS Words, DueAt, SentAt, Problem FROM Shutter_Store.Notice WHERE Event = '{event}' AND Subject = '{subject}'")
    return got[0] if got else None


def told(event, subject, *states):
    """The notice about a subject once it is in one of these states, or as it was when the time ran out."""
    seen = []

    def there():
        seen[:] = [notice(event, subject)]
        return seen[0] and seen[0]["State"] in states
    until(there)
    SAID.append(seen[0])
    return seen[0] or {"State": "none", "Words": "", "Problem": "", "Route": ""}


def alerts(ns, number=None):
    """What the site's own consumer was given by Shutter Notices, or of those the notice with this number."""
    out = said(ns, 'Set k="" For { Set k=$ORDER(^OnbSite.Alerts(k),1,v) Quit:k=""  Write !,"<<<",v,">>>",! }')
    ours = [a.split(" | ", 1)[1] for a in out if a.startswith("Shutter Notices | ")]
    return ours if number is None else [a for a in ours if a.endswith(f"(notice {number})")]


def mails():
    r = subprocess.run(["docker", "exec", CTR, "sh", "-c", "cat /tmp/onb_site/mail.jsonl 2>/dev/null || true"], capture_output=True, text=True)
    return [json.loads(line) for line in r.stdout.splitlines()]


def mail_of(number):
    return [m for m in mails() if f"(notice {number})" in m["body"]]


def edit(ns, production, lines):
    """A person's edit in the Management Portal: p is the production; saved, compiled and taken by the running one."""
    out = said(ns, f'''Set p=##class(Ens.Config.Production).%OpenId("{production}")
{lines}
Set sc=p.%Save() Set:sc sc=p.SaveToClass() Set:sc sc=##class(Ens.Director).UpdateProduction(60)
Write !,"<<<",$SELECT(sc:"ok",1:$SYSTEM.Status.GetErrorText(sc)),">>>",!''')
    check(f"{production} takes the change", out and out[-1] == "ok", out)


def setting(ns, production, item, target, name, val):
    edit(ns, production, f'''Set i=p.FindItemByConfigName("{item}"),one="" For j=1:1:i.Settings.Count() If i.Settings.GetAt(j).Name="{name}" Set one=i.Settings.GetAt(j)
If '$ISOBJECT(one) Set one=##class(Ens.Config.Setting).%New(),one.Target="{target}",one.Name="{name}" Do i.Settings.Insert(one)
Set one.Value="{val}"''')


def add_consumer(ns, production, item):
    edit(ns, production, f'''Set i=##class(Ens.Config.Item).%New(),i.Name="{item}",i.ClassName="OnbSite.AlertLog",i.PoolSize=1,i.Enabled=1,i.Production=p Do p.Items.Insert(i)''')


def restart(ns, production):
    out = said(ns, f'''Do ##class(Ens.Director).StopProduction(60,1) Set sc=##class(Ens.Director).StartProduction("{production}")
Write !,"<<<",$SELECT(sc:"ok",1:$SYSTEM.Status.GetErrorText(sc)),">>>",!''')
    return out[-1] if out else "no answer"


def system(code):
    """Lines run in %SYS, each status said."""
    return said("SHUTTER", 'Set $NAMESPACE="%SYS"\n' + code)


def log_lines(ns, item):
    return [r["Words"] for r in query(ns, f"SELECT Text AS Words FROM Ens_Util.Log WHERE ConfigName = '{item}' AND Type IN (2, 3) ORDER BY ID")]


def a01(control):
    now = time.strftime("%Y%m%d%H%M%S", time.gmtime(time.time() - 120))
    segs = [f"MSH|^~\\&|PAS|HOSP|BEDS|HOSP|{now}||ADT^A01^ADT_A01|{control}|P|2.5.1", f"EVN|A01|{now}||||{now}", f"PID|1||MRN{control}^^^HOSP^MR~9997001001^^^NHS^NH||SYNTH^{control}||19751120|F", f"PV1|1|I|WARD-A^BAY1^{control[-2:]}^HOSP||||||||||||||||ENC-{control}|||||||||||||||||||||||||{now}"]
    subprocess.run(["docker", "exec", "-i", CTR, "sh", "-c", f"cat > /tmp/onb_site/{control}.hl7"], input="\r".join(segs) + "\r", text=True, check=True)
    r = subprocess.run(["docker", "exec", CTR, "python3", "/tmp/onb_site/mllp.py", "7121", f"/tmp/onb_site/{control}.hl7"], capture_output=True, text=True, timeout=60)
    print(" ", r.stdout.strip())


def cases():
    return api("GET", "/cases")[1].get("items", [])


def signed_in():
    """Whether the web server answers and takes the approver; not while IRIS starts."""
    try:
        return api("POST", "/session", {"username": "appr1", "password": PW})[0] in (200, 201)
    except OSError:
        return False


def mail_server():
    subprocess.run(["docker", "exec", CTR, "pkill", "-f", "smtp_sink.py"], capture_output=True)
    subprocess.Popen(["docker", "exec", CTR, "python3", "/tmp/onb_site/smtp_sink.py", "2525", "/tmp/onb_site/mail.jsonl"])


def running(ns, production):
    out = said(ns, 'Set sc=##class(Ens.Director).GetProductionStatus(.p,.s) Write !,"<<<",$GET(p),"|",$GET(s),">>>",!')
    return bool(out) and out[-1] == production + "|1"


# ---- the instance ----
def instance():
    step("A stock instance, with Shutter installed without the demo, and the hospital's namespaces running")
    subprocess.run(["docker", "rm", "-f", CTR], capture_output=True)
    subprocess.run(["docker", "run", "-d", "--name", CTR, "-p", f"127.0.0.1:{args.port}:52773", args.image, "--check-caps", "false", "--ISCAgent", "false"], check=True, capture_output=True)
    check("IRIS runs", until(lambda: "<<<up>>>" in session("USER", 'Write !,"<<<up>>>",!'), 300, 3))
    tar = subprocess.Popen(["tar", "-C", ROOT, "-cf", "-", "--exclude=.git", "--exclude=node_modules", "--exclude=web", "."], stdout=subprocess.PIPE)
    subprocess.run(["docker", "exec", "-i", "-u", "root", CTR, "sh", "-c", f"mkdir -p {HOME}/pkg && tar -xf - -C {HOME}/pkg && chown -R irisowner:irisowner {HOME}/pkg"], stdin=tar.stdout, check=True)
    out = session("USER", f'Set sc=$SYSTEM.OBJ.Load("{HOME}/pkg/src/Shutter/Setup.cls","ck") Write !,"[ns] ",##class(Shutter.Setup).CreateNamespace("SHUTTER"),"|",!')
    check("the namespace is made", "ok|" in out, out[-500:])
    out = session("SHUTTER", f'Set sc=$SYSTEM.OBJ.Load("{HOME}/pkg/vendor/ipm/zpm-0.10.10.xml","ck")\nSet sc=##class(%IPM.Main).Shell("load {TARGET} -Ddemo=0") Write !,"RESULT: ",$SELECT(sc:"ok",1:$SYSTEM.Status.GetErrorText(sc)),!', 900)
    check("Shutter loads", "RESULT: ok" in out, out[-1500:])
    subprocess.run(["docker", "cp", SITE + "/.", f"{CTR}:/tmp/onb_site"], check=True)
    subprocess.run(["docker", "exec", "-u", "root", CTR, "chown", "-R", "irisowner:irisowner", "/tmp/onb_site"], check=True)
    for ns, files, schema, prod in (
        ("PATHOLOGY", ["OnbSite.AlertLog", "OnbPath.Rule", "OnbPath.Production"], "TRUSTLAB-pathology", "OnbPath.Production"),
        ("PAS", ["OnbSite.AlertLog", "OnbPas.Production"], None, "OnbPas.Production"),
        ("DOCUMENTS", ["OnbSite.AlertLog", "OnbDocs.Rule", "OnbDocs.Production"], "TRUSTLAB-documents", "OnbDocs.Production"),
        ("BEDS", [], None, None),
    ):
        session("SHUTTER", f'Write ##class(Shutter.Setup).CreateNamespace("{ns}")')
        lines = [f'Set sc=##class(EnsLib.HL7.SchemaXML).Import("/tmp/onb_site/{schema}.xml")'] if schema else []
        lines += [f'Set sc=$SYSTEM.OBJ.Load("/tmp/onb_site/{f}.cls","ck-d")' for f in files]
        if prod:
            lines.append(f'Set sc=##class(Ens.Director).StartProduction("{prod}") Write !,"[start] ",$SELECT(sc:"ok",1:$SYSTEM.Status.GetErrorText(sc)),!')
            out = session(ns, "\n".join(lines))
            check(f"{ns} runs {prod}", "[start] ok" in out, out[-600:])
    out = session("BEDS", f'''Set sc=$SYSTEM.OBJ.LoadDir("{HOME}/pkg/src/Downstream/","ck-d",,1) Write !,"[beds] ",sc,!
Set sc=##class(Downstream.Installer).Install(0) Write !,"[beds] ",sc,!
Set $NAMESPACE="%SYS"
Set sc=##class(Security.Roles).Create("Beds_Client","The bed system's API client","Downstream_API:U,%DB_BEDS:RW") Write !,"[beds] ",sc,!
Set sc=##class(Security.Users).Create("beds-client","Beds_Client","{PW}","The bed system's API client","BEDS","","",0,1) Write !,"[beds] ",sc,!
Kill a Set a("NameSpace")="BEDS",a("Description")="Bed management API",a("Enabled")=1,a("AutheEnabled")=32,a("DispatchClass")="Downstream.API",a("Resource")="Downstream_API",a("UseCookies")=2,a("CookiePath")="/beds/api/"
Set sc=##class(Security.Applications).Create("/beds/api",.a) Write !,"[beds] ",sc,!''')
    check("the bed system's API is there", "[beds] 1" in out and "ERROR" not in out, out[-600:])
    session("SHUTTER", f'''Set $NAMESPACE="%SYS"
Set a=##class(Security.Users).Create("appr1","Shutter_Approver","{PW}","An approver","SHUTTER","","",0,1)
Set $NAMESPACE="SHUTTER"
Set d=##class(EnsLib.Workflow.UserDefinition).CreateUser("appr1","An approver")
Set e=##class(EnsLib.Workflow.RoleDefinition).AddUserToRole("Shutter Approvers","appr1",1,"Approver")''')


if not args.reuse:
    instance()
check("the approver signs in", signed_in())
mail_server()
BEFORE = [c["caseId"] for c in cases()]

# ---- before notices are on ----
step("Onboarded with notices off: nothing of them in the plan. An approval waits and a group is open before they are turned on")
for ns in ("PATHOLOGY", "PAS"):
    p = onboard("Plan", ns)
    check(f"{ns}: the plan has no notice service", "add_notice_service" not in dos(p) and p["error"] == "", p)
    a = onboard("Apply", ns)
    check(f"{ns}: applied", a["ok"], a)
    session("SHUTTER", f'Do ##class(Shutter.Setup).OnboardCredential("{ns}","shutter-fwd","{PW}")')


def filled_in(body):
    r = receiver(body, "Bed Mgmt Out")
    r.pop("draft", None)
    r.update(tier=2, system="the bed management system", category="current_state")
    r["api"] = {"base": "/beds/api", "state": "/encounters/{encounter}", "receipt": "/receipts/{key}", "capabilities": "/capabilities", "operations": "/operations"}
    r["features"] = {"conditional_writes": True, "receipts": True, "history": True, "dry_run": True}
    body["policy"]["2"]["single"] = "approval"
    body["recovery"] = {"mode": "enabled"}
    body["reminders"] = {**(body.get("reminders") or {}), "sign_in_url": SIGN_IN}


profile_edit(filled_in)
session("SHUTTER", f'Do ##class(Ens.Config.Credentials).SetCredential("DownstreamAPI","beds-client","{PW}",1)')
item = json.loads(value("SHUTTER", '##class(Shutter.Setup).OnboardReceiverItem("Bed Mgmt Out","127.0.0.1","52773","DownstreamAPI")'))
check("the receiver's connector is added", item["ok"], item)
# Ten minutes for an approval, so half of it is where "about to expire" starts.
setting("SHUTTER", "Shutter.Production", "Case Workflow", "Host", "ApprovalWaitSeconds", "600")
control = "NTA" + time.strftime("%H%M%S")
a01(control)
waits = until(lambda: [c for c in cases() if c["caseId"] not in BEFORE and c.get("state") == "awaiting_approval"])
check("a failed admission waits for an approval", bool(waits), cases())
CASE = waits[0]["caseId"] if waits else "none"
old = group("no_case", "LIMS Out", "PATHOLOGY", 3)

step("Notices turned on: the approval is told, the group that was open is not. PAS has nobody to tell and no address")
profile_edit(lambda b: b.update(notices={"enabled": True}))
n = told("approval_waiting", "case:" + CASE, "not_sent")
check("nobody could be told of the approval, and it says why", n["State"] == "not_sent" and n["Route"] == "none" and "no mail.to in the site profile" in n["Problem"], n)
check("the text is whole", re.fullmatch(rf"Shutter: 1 case for Bed Mgmt Out waits for an approval\. It expires at \d\d:\d\d\. {CASE}\. Sign in: {SIGN_IN} \(notice \d+\)", n["Words"]), n["Words"])
n = told("no_case", "group:" + old, "noted")
check("what was open is noted and told to nobody", n["State"] == "noted" and n["Words"] == "", n)
error = until(lambda: part().get("error"))
check("the Incidents page says nobody could be told", error and "Bed Mgmt Out: There is no address" in error, error)
d = doctor()
check("and so does the Doctor", any(x["receiver"] == "Bed Mgmt Out" and x["event"] == "approval_waiting" and "no mail.to" in x["why"] and x["count"] == 1 for x in d.get("not_sent", [])), d)

step("An address, and still no mail server: a file, which tells nobody")
profile_edit(lambda b: receiver(b, "Bed Mgmt Out").update(mail={"to": ["bed.systems@example.nhs.uk"], "on": ["needs_person"]}))
until(lambda: (notice("approval_waiting", "case:" + CASE) or {}).get("Route") == "mail")
n = told("approval_waiting", "case:" + CASE, "not_sent", "mailed")
check("it was written to a file and counts as not sent", n["State"] == "not_sent" and "no mail server" in n["Problem"] and n["Problem"].endswith(".eml"), n)
eml = subprocess.run(["docker", "exec", CTR, "cat", n["Problem"].split(": ")[-1]], capture_output=True, text=True).stdout
check("the file has the address and the text", "To: bed.systems@example.nhs.uk" in eml and CASE in eml, eml[:800])

step("The mail server is set: PAS has no consumer for its alerts, so the next notice goes by email at once")
setting("SHUTTER", "Shutter.Production", "Escalation Mail", "Adapter", "SMTPPort", "2525")
setting("SHUTTER", "Shutter.Production", "Escalation Mail", "Adapter", "SMTPServer", "127.0.0.1")
g = group("no_case", "Bed Mgmt Out", "PAS", 4)
n = told("no_case", "group:" + g, "mailed", "not_sent")
got = mail_of(n.get("Num"))
check("the notice is mailed", n["State"] == "mailed" and n["Route"] == "mail" and len(got) == 1, (n, got))
if got:
    check("to the receiver's own address, with the text", got[0]["rcpt"] == ["bed.systems@example.nhs.uk"] and got[0]["body"].startswith(f"Shutter: 4 failed messages for Bed Mgmt Out have no case. See group {g} on the Incidents page. Sign in: {SIGN_IN} (notice {n['Num']})"), got)
    check("and why it came by email", "PAS has no item Shutter Notices that is on" in got[0]["body"] and "failures with no case" in got[0]["subject"], got)

step("The mail server refuses the address: nobody is told, and it says so")
profile_edit(lambda b: receiver(b, "Bed Mgmt Out")["mail"].update(to=["nobody@example.nhs.uk"]))
g = group("cause", "Bed Mgmt Out", "PAS", 2, "r4", "duplicate")
n = told("cause", "group:" + g, "mailed", "not_sent")
check("not sent, by the server's word", n["State"] == "not_sent" and "The mail server refused" in n["Problem"] and mail_of(n["Num"]) == [], (n, mails()))
error = until(lambda: "The mail server refused" in part().get("error", "") and part()["error"])
check("the Incidents page says it", bool(error), part())
profile_edit(lambda b: receiver(b, "Bed Mgmt Out")["mail"].update(to=["bed.systems@example.nhs.uk"]))

step("Planned and applied again with notices on: one item more, and nothing the second time")
for ns, reaches in (("PATHOLOGY", True), ("PAS", False)):
    p = onboard("Plan", ns)
    check(f"{ns}: the plan adds the notice service and nothing else", dos(p) == ["add_notice_service"], p["actions"])
    check(f"{ns}: " + ("nothing is left to do for it" if reaches else "it says that Ens.Alert passes its alerts to nobody"), any("passes its alerts to nobody" in t for t in p["todo"]) != reaches, p["todo"])
    a = onboard("Apply", ns)
    check(f"{ns}: applied", a["ok"], a)
    a = onboard("Apply", ns)
    check(f"{ns}: a second apply has nothing to do", a["ok"] and a["changed"] == [], a)
    w = watched(ns)
    check(f"{ns}: the Doctor names the route", w["notices"]["route"] == ("alert" if reaches else "mail") and (w["notices"]["why"] == "") == reaches, w["notices"])

# ---- the site's own alerts ----
step("PATHOLOGY: a group opens, and the site's own consumer hears of it as an alert of its production")
g = group("cause", "LIMS Out", "PATHOLOGY", 9, "r1", "patient_not_found")
n = told("cause", "group:" + g, "raised")
heard = alerts("PATHOLOGY", n.get("Num"))
check("raised, and recorded as such", n["State"] == "raised" and n["Route"] == "alert" and n["SentAt"] >= n["DueAt"], n)
check("the consumer has it once, in Shutter's own words", heard == [n["Words"]] and n["Words"].startswith(f"Shutter: LIMS Out refused 9 messages for one cause: a patient it does not have. See group {g} on the Incidents page."), (heard, n))
again = group("cause", "LIMS Out", "PATHOLOGY", 2, "r2", "unknown_code")
polls()
check("a second group in the same ten minutes waits for the next notice", notice("cause", "group:" + again) is None, notice("cause", "group:" + again))

step("PAS: a person gives Ens.Alert somewhere to pass its alerts to, as the plan said")
add_consumer("PAS", "OnbPas.Production", "Site Alerts")
setting("PAS", "OnbPas.Production", "Ens.Alert", "Host", "PassTo", "Site Alerts")
g = group("no_answer", "Bed Mgmt Out", "PAS", 1)
n = told("no_answer", "group:" + g, "raised", "mailed", "not_sent")
check("the next notice is an alert there", n["State"] == "raised" and len(alerts("PAS", n["Num"])) == 1, (n, alerts("PAS")))

step("Shutter stops between the raising and its record, and so does the watched production: twice at most, never none")
out = said("SHUTTER", 'Set sc=##class(Ens.Director).StopProduction(60,1) Write !,"<<<",$SELECT(sc:"ok",1:$SYSTEM.Status.GetErrorText(sc)),">>>",!')
check("Shutter's production is stopped", out and out[-1] == "ok", out)
g = group("no_answer", "LIMS Out", "PATHOLOGY", 5)
# The last poll before the stop, run by hand.
session("SHUTTER", "Do ##class(Shutter.Util.Notices).Poll()")
n = notice("no_answer", "group:" + g)
heard = until(lambda: alerts("PATHOLOGY", n["Num"]))
check("raised while Shutter is stopped, and still due in its table", len(heard) == 1 and notice("no_answer", "group:" + g)["State"] == "due", (heard, n))
# What the watched production had not yet written down when it stopped.
session("PATHOLOGY", 'Kill ^Shutter.AlertIntake("notice")')
check("the watched production restarts", restart("PATHOLOGY", "OnbPath.Production") == "ok")
heard = until(lambda: len(alerts("PATHOLOGY", n["Num"])) > 1 and alerts("PATHOLOGY", n["Num"]))
check("it is raised once more", heard and len(heard) == 2, heard)
check("Shutter's production starts", restart("SHUTTER", "Shutter.Production") == "ok")
n = told("no_answer", "group:" + g, "raised")
check("and records it", n["State"] == "raised", n)
fence = group("no_case", "Results Out", "PATHOLOGY", 1)
m = told("no_case", "group:" + fence, "raised")
check("the next notice is told, and the last one no third time", m["State"] == "raised" and len(alerts("PATHOLOGY", n["Num"])) == 2 and len(alerts("PATHOLOGY", m["Num"])) == 1, (m, alerts("PATHOLOGY")))

step("Shadow mode: neither route")
was = (len(alerts("PATHOLOGY")), len(alerts("PAS")), len(mails()))
profile_edit(lambda b: b.update(recovery={"mode": "shadow"}))
g = group("no_answer", "Results Out", "PATHOLOGY", 2)
check("the part goes on running", polls(3))
check("nothing is due, raised or mailed", notice("no_answer", "group:" + g) is None and (len(alerts("PATHOLOGY")), len(alerts("PAS")), len(mails())) == was, (notice("no_answer", "group:" + g), was))
check("the Doctor says they are held", "Shadow mode holds notices back" in doctor().get("held", ""), doctor())
profile_edit(lambda b: b.update(recovery={"mode": "enabled"}))
n = told("no_answer", "group:" + g, "noted")
check("enabled again: what opened meanwhile is noted, not told", n["State"] == "noted", n)

step("The approval is about to expire: told at half of its ten minutes, by the route PAS had by then")
until(lambda: (notice("approval_expiring", "case:" + CASE) or {}).get("State") in ("raised", "mailed", "not_sent"), 420, 5)
n = told("approval_expiring", "case:" + CASE, "raised", "mailed", "not_sent")
check("one alert or one email", (n["State"], len(alerts("PAS", n.get("Num"))), len(mail_of(n.get("Num")))) in (("raised", 1, 0), ("mailed", 0, 1)), (n, alerts("PAS"), mails()))
check("with the time it ends", bool(re.match(rf"Shutter: 1 approval for Bed Mgmt Out expires at \d\d:\d\d\. After that nothing is sent until a person acts\. {CASE}\. ", n["Words"])), n)

step("IRIS is killed with a notice raised and not recorded: it is recorded after the start, told twice at most")
SITES = (("PATHOLOGY", "OnbPath.Production"), ("PAS", "OnbPas.Production"), ("DOCUMENTS", "OnbDocs.Production"))
for ns, production in SITES:
    session(ns, f'Do ##class(Ens.Director).SetAutoStart("{production}")')
said("SHUTTER", "Do ##class(Ens.Director).StopProduction(60,1)")
g = group("cause", "Results Out", "PATHOLOGY", 4, "r5", "character")
session("SHUTTER", "Do ##class(Shutter.Util.Notices).Poll()")
n = notice("cause", "group:" + g)
heard = until(lambda: alerts("PATHOLOGY", n["Num"]))
check("raised, and still due in Shutter's table", len(heard) == 1 and notice("cause", "group:" + g)["State"] == "due", (heard, n))
subprocess.run(["docker", "kill", CTR], check=True, capture_output=True)
subprocess.run(["docker", "start", CTR], check=True, capture_output=True)
check("IRIS starts again", until(signed_in, 400, 3))
mail_server()
check("and the productions with it", until(lambda: all(running(ns, production) for ns, production in SITES + (("SHUTTER", "Shutter.Production"),)), 300, 5))
n = told("cause", "group:" + g, "raised", "mailed", "not_sent")
check("the notice is recorded as raised", n["State"] == "raised", n)
polls(3)
check("and the site has it once or twice", len(alerts("PATHOLOGY", n["Num"])) in (1, 2) and mail_of(n["Num"]) == [], (n, alerts("PATHOLOGY"), mails()))

# ---- an account the site has cut down ----
step("The productions' account is cut down: a mapped namespace would not start, so nothing is applied until it may read Shutter")
r = json.loads(value("SHUTTER", '##class(Shutter.Setup).OnboardRemove("PATHOLOGY","{""unmap"":true}")'))
check("PATHOLOGY is taken off, the notice service with it", r["ok"] and any("Shutter Notices" in x for x in r["removed"]), r)
check("its own Ens.Alert is back", value("PATHOLOGY", '##class(Ens.Config.Production).%OpenId("OnbPath.Production").FindItemByConfigName("Ens.Alert").ClassName') == "OnbSite.AlertLog")
out = system('''Set sc=##class(Security.Roles).Create("Site_Engine","The site's own account for its productions","","%EnsRole_ProductionInternal") Write !,"<<<",sc,">>>",!
Do ##class(Security.Roles).Get("%EnsRole_ProdPrivs_SHUTTER",.p) Set q("GrantedRoles")=$SELECT(p("GrantedRoles")="":"",1:p("GrantedRoles")_",")_"%All",sc=##class(Security.Roles).Modify("%EnsRole_ProdPrivs_SHUTTER",.q) Write !,"<<<",sc,">>>",!
Set v("Roles")="Site_Engine",sc=##class(Security.Users).Modify("_Ensemble",.v) Write !,"<<<",sc,">>>",!''')
check("_Ensemble has the least a production needs, and Shutter's own production everything", out[-3:] == ["1", "1", "1"], out)
RES = value("SHUTTER", '##class(Shutter.Setup).DatabaseResource("SHUTTER",1)')
p = onboard("Plan", "PATHOLOGY")
check("the plan names the role and the right", "OnbPath.Production would not start again" in p["error"] and "%EnsRole_ProdPrivs_PATHOLOGY READ on the resource " + RES in p["error"], p["error"])
a = onboard("Apply", "PATHOLOGY")
check("the apply changes nothing", a["ok"] is False and a["changed"] == [] and value("PATHOLOGY", '##class(%Dictionary.CompiledClass).%ExistsId("Shutter.Intake.Forwarder")') == "0", a)
check("the site's production starts under that account", restart("PATHOLOGY", "OnbPath.Production") == "ok")


def grant(ns):
    out = system(f'''Do ##class(Security.Roles).Get("%EnsRole_ProdPrivs_{ns}",.p) Set q("Resources")=p("Resources")_$SELECT(p("Resources")="":"",1:",")_"{RES}:R",sc=##class(Security.Roles).Modify("%EnsRole_ProdPrivs_{ns}",.q) Write !,"<<<",sc,">>>",!''')
    check(f"the role %EnsRole_ProdPrivs_{ns} is given READ on {RES}", out and out[-1] == "1", out)


grant("PATHOLOGY")
a = onboard("Apply", "PATHOLOGY")
check("then it is applied", a["ok"] and a["error"] == "", a)
check("and the production starts with Shutter's items", restart("PATHOLOGY", "OnbPath.Production") == "ok")
who = said("PATHOLOGY", 'Set rs=##class(%ResultSet).%New("Ens.Job:Enumerate") Do rs.Execute() While rs.Next() { If rs.Get("ConfigName")="Shutter Notices" Write !,"<<<",##class(%SYS.ProcessQuery).%OpenId(rs.Get("Job")).UserName,"|",##class(%SYS.ProcessQuery).%OpenId(rs.Get("Job")).Roles,">>>",! }')
print("  Shutter Notices runs as", who)
check("the notice service runs without %All", who and who[-1].startswith("_Ensemble|") and "%All" not in who[-1], who)
# Ten minutes gone since the last about this receiver.
session("SHUTTER", 'Kill ^Shutter.Group("mark","notices","last","cause")')
g = group("cause", "Results Out", "PATHOLOGY", 2, "r3", "duplicate")
n = told("cause", "group:" + g, "raised", "mailed", "not_sent")
check("a notice is raised there", n["State"] == "raised" and len(alerts("PATHOLOGY", n["Num"])) == 1, n)

step("DOCUMENTS has Shutter's classes of its own, so it starts: its log names the right it lacks, and email takes over")
add_consumer("DOCUMENTS", "OnbDocs.Production", "Ens.Alert")
out = session("DOCUMENTS", f'''Set sc=$SYSTEM.OBJ.LoadDir("{HOME}/pkg/src/Shutter/Intake/","-d")
For f="Json","Time","Schemas","EngineRead","DocumentFacts","DocumentChain" Set sc=$SYSTEM.OBJ.Load("{HOME}/pkg/src/Shutter/Util/"_f_".cls","-d")
Set sc=$SYSTEM.OBJ.CompilePackage("Shutter","ck-d") Write !,"[own] ",##class(%Dictionary.CompiledClass).%ExistsId("Shutter.Intake.NoticeService"),!''')
check("the classes are its own", "[own] 1" in out, out[-600:])
p = onboard("Plan", "DOCUMENTS")
check("the plan maps nothing, and says notices go by email until the right is there", p["error"] == "" and "map_package" not in dos(p) and any("may not read Shutter's data" in t and RES in t for t in p["todo"]), p)
a = onboard("Apply", "DOCUMENTS")
check("applied", a["ok"], a)
profile_edit(lambda b: receiver(b, "DOCUMENTS Results Out").update(mail={"to": ["documents@example.nhs.uk"], "on": ["needs_person"]}))
started = restart("DOCUMENTS", "OnbDocs.Production")
check("the production starts under the account as it is", started == "ok", started)
lines = until(lambda: log_lines("DOCUMENTS", "Shutter Notices"))
check("the event log names the role and the right", lines and "Give the role %EnsRole_ProdPrivs_DOCUMENTS READ" in lines[-1] and "<PROTECT>" in lines[-1], lines)
g = group("no_case", "DOCUMENTS Results Out", "DOCUMENTS", 6)
n = told("no_case", "group:" + g, "due")
check("the notice waits for an alert first", n["State"] == "due" and n["Route"] == "alert", n)
# Six minutes gone.
session("SHUTTER", f'Set n=##class(Shutter.Store.Notice).%OpenId({n["ID"]}),n.DueAt=##class(Shutter.Util.Time).FromNow(-360),sc=n.%Save()')
n = told("no_case", "group:" + g, "mailed", "not_sent")
got = mail_of(n.get("Num"))
check("five minutes on, the email goes, and says why", n["State"] == "mailed" and len(got) == 1 and "there was no alert in DOCUMENTS for 5 minutes" in got[0]["body"], (n, got))
lines = log_lines("DOCUMENTS", "Shutter Notices")
check("the log says it once for each start of the item, not at every poll", len(lines) <= 2, lines)
grant("DOCUMENTS")
g = group("no_answer", "DOCUMENTS Results Out", "DOCUMENTS", 1)
n = told("no_answer", "group:" + g, "raised", "mailed", "not_sent")
check("once it may read, the next one is an alert", n["State"] == "raised" and len(alerts("DOCUMENTS", n["Num"])) == 1, n)

# ---- a caller's words ----
step("Two groups whose namespace is a caller's words, a sentence and a web address: one email, with none of it")
made = [group("cause", "Bed Mgmt Out", text, 2, f"w{i}", "duplicate") for i, text in enumerate(WORDS)]
n = told("cause", "group:" + made[0], "mailed", "not_sent")
polls(3)
rows = [x for x in (notice("cause", "group:" + g) for g in made) if x]
check("told by email, as of no namespace", n["State"] == "mailed" and n["Route"] == "mail" and not n["Namespace"], n)
check("the second is in the same email, or waits its ten minutes", {x["Num"] for x in rows} == {n["Num"]}, rows)
got = [m for m in mails() if "no watched namespace is known for it" in m["body"]]
check("one email, which says that no watched namespace is known", len(got) == 1 and got == mail_of(n["Num"]), got)

# ---- a group Shutter opens itself ----
step("PAS: the receiver refuses an admission, and Shutter groups the refusal itself: told as an alert there")
profile_edit(lambda b: receiver(b, "Bed Mgmt Out").update(refusal_causes={"enabled": True}))
polls(2, "causes")
# Ten minutes gone since the last about this receiver.
session("SHUTTER", 'Kill ^Shutter.Group("mark","notices","last","cause")')
subprocess.Popen(["docker", "exec", CTR, "python3", "/tmp/onb_site/ack_listener.py", "7221", "/tmp/onb_site/ack-7221.log", "300"])
known = [c["caseId"] for c in cases()]
a01("AE-" + time.strftime("%H%M%S"))
refused = until(lambda: [c["caseId"] for c in cases() if c["caseId"] not in known]) or ["none"]
own = until(lambda: query("SHUTTER", f"SELECT GroupId AS Num FROM Shutter_Store.GroupMember WHERE CaseId = '{refused[0]}'")) or [{"Num": "none"}]
n = told("cause", f"group:{own[0]['Num']}", "raised", "mailed", "not_sent")
check("its case is in a group, and the site hears of it once", len(refused) == 1 and n["State"] == "raised" and len(alerts("PAS", n["Num"])) == 1, (refused, own, n, part("causes")))
check("in these words", "Bed Mgmt Out refused 1 message that no rule of the site profile explains" in n["Words"], n["Words"])

# ---- over all of it ----
step("Over all of it")
mine = [c for c in cases() if c["caseId"] not in BEFORE + [CASE] + refused]
check("no notice opened a case", mine == [], [(c.get("caseId"), c.get("receiver"), c.get("failureText")) for c in mine])
texts = {"notices": [{k: n[k] for k in ("Words", "Problem")} for n in SAID if n], "alerts": [alerts(ns) for ns in ("PATHOLOGY", "PAS", "DOCUMENTS")], "mails": mails(), "file": eml, "log": log_lines("DOCUMENTS", "Shutter Notices") + log_lines("PATHOLOGY", "Shutter Notices") + log_lines("SHUTTER", "Escalation Mail") + log_lines("SHUTTER", "Group Watch"), "doctor": doctor(), "part": part()}
print("  searched:", {k: len(v) if isinstance(v, (list, str)) else 1 for k, v in texts.items()})
words = json.dumps(texts)
check("no identifier, name or receiver's words in any of it", len(texts["notices"]) >= 10 and not [s for s in SECRETS if s in words], [s for s in SECRETS if s in words])
r = json.loads(value("SHUTTER", '##class(Shutter.Setup).OnboardRemove("PAS","")'))
check("PAS is taken off again, its own consumer left", r["ok"] and any("Shutter Notices" in x for x in r["removed"]) and value("PAS", '$ISOBJECT(##class(Ens.Config.Production).%OpenId("OnbPas.Production").FindItemByConfigName("Shutter Notices"))') == "0", r)

print(f"\n{passed} checks passed, {len(failed)} failed")
for f in failed:
    print("  FAILED:", f)
if not args.keep:
    subprocess.run(["docker", "rm", "-f", CTR], capture_output=True)
sys.exit(1 if failed else 0)
