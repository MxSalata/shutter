#!/usr/bin/env python3
"""Checks the roles of Shutter's REST API over HTTP against docs/CONTRACTS.md, section 5.

    python3 tests/e2e/roles_check.py [--url http://localhost:52773] [--timeout 60]

Signs in as the demo users `operator` and `approver` (password from SHUTTER_PASSWORD, default "shutter") and checks
that GET /me names each one's roles; that deciding a case's approval needs Shutter_Approve (403 for the operator);
that reading a drafted correction's text (GET /cases/{id}/correction-draft) is the approver's; that an unredacted case bundle
(POST /cases/{id}/bundle-unredacted) is the approver's, with a typed reason and the header, and says so on its first line,
while the operator's bundle stays redacted; that Set up the site's turn route (CONTRACTS 14.7) answers 409 setup_drafting_off
to everyone while the site's switch is off, follows the live agents' resource once an approver saved it on, and never
moves the profile's version or history, which only PUT /site-profile does (403 for the demo's and the judges' roles); that changing the agent library (PATCH /library/{code}) is refused to the
operator (403) and allowed to the approver (200), and the item is then put back as it was; that the operator drafts and
sends an escalation, the edit refusing a second @, a line break in the subject and a field that is not a string, and the
case's timeline names who queued it and the digest of the text queued, the email then saved as a file with no mail
server; that closing a case by hand (POST /cases/{id}/close) is the operator's by default, with who, when and the reason
on the case's record, cancels every pending email, and leaves no email to edit or send; and that with the site profile's
approvers.close_needs_approver on, the operator is refused (403) and the approver closes the case, while a misspelt
approvers key is refused (400); and
that reading the production reviews and starting one (agent false) is the operator's, while annotating a finding and
revoking an annotation need Shutter_Approve (403 for the operator), every review route is 401 signed out and each change
is 403 csrf without the X-Requested-With header; and, when SHUTTER_PUBLIC_DEMO_PASSWORD names the user demo's password (the
instance has one only when its install was given it), that the demo starts a review with agent false and reinvestigates with
liveAgents false, never spending the model budget (a `skip` line says so when the variable is unset). The profile is put
back with the answers it had, saved from the API: from then on a change of the seed file no longer replaces it, as for any
profile a person saved. Last, Reset on the Scenarios page: the operator's and the approver's answer 200 with the mode back
to board, a new resetAt, every demo receiver reset and the live feed's bed map not left behind, and it is 403 signed in as
the demo user. Since 1.4.4 the demo user runs scenarios with no live agents: GET /me says it runs, does not reset and has
no live agents; the single investigator, never recorded, is 409 not_recorded; it plays S8 on the board (202, replay true),
and the case it opens says it was replayed and settles with every agent run replayed (mode replay), costing nothing and
counted against the demo user, whose own spend stays 0, even on an instance whose agents run live (the API mimic or a key).

When SHUTTER_JUDGE_PASSWORD names the user judge's password (1.4.3), the judges' account: GET /me says it runs scenarios
and does not reset; POST /scenarios/reset is 403 forbidden naming Shutter_ScenarioReset, and the reset time is unchanged;
GET /me's can.reset, false, is the check Shutter.Setup.PurgeStore makes first, and GET /access says the reset's
resource is held by the operator and the approver and not by the judge; the judge plays S8 on the board (in replay on an instance without a key: no model is called), a second run while it is queued
or playing is 409 wrong_state, and the case it opens settles with its agent runs counted against the judge's share
(requestedBy judge), live on an instance whose agents run live (none replayed). A `skip` line says so when the variable is
unset.

It closes two cases that are escalated, blocked or failed, the newest first, so run it after the scenarios (CI runs it
after them), and not on an instance someone else is using. Exit status 1 when a check fails. Standard library only.
"""
import argparse
import http.cookiejar
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid


class Session:
    """One signed-in user of the REST API: a cookie jar and JSON in and out."""

    def __init__(self, url):
        self.base = url.rstrip("/") + "/api/shutter"
        self.opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))

    def call(self, method, path, body=None, idempotent=False, csrf=True):
        data = None if body is None else json.dumps(body).encode()
        request = urllib.request.Request(self.base + path, data=data, method=method)
        request.add_header("Accept", "application/json")
        if body is not None:
            request.add_header("Content-Type", "application/json")
        if method != "GET" and csrf:
            request.add_header("X-Requested-With", "Shutter")
        if idempotent:
            # A key of the caller's own when one is given (a repeat of the same request), else a new one
            request.add_header("Idempotency-Key", idempotent if isinstance(idempotent, str) else str(uuid.uuid4()))
        try:
            with self.opener.open(request, timeout=60) as response:
                text = response.read().decode()
                return response.status, (json.loads(text) if text else None)
        except urllib.error.HTTPError as error:
            text = error.read().decode()
            try:
                return error.code, json.loads(text) if text else None
            except json.JSONDecodeError:
                return error.code, {"unparsed": text[:200]}

    def sign_in(self, user, password):
        status, body = self.call("POST", "/session", {"username": user, "password": password})
        if status != 200:
            raise SystemExit(f"sign-in as {user} failed: HTTP {status} {body}")
        return self


def wait(check, timeout, every=1):
    """Calls check() until it returns something truthy, or returns None after timeout seconds."""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        value = check()
        if value:
            return value
        time.sleep(every)
    return None


def site_entry_checks(args, operator, approver, check, error_of):
    """The site's own catalogue entries (CONTRACTS 6.8): reading is Shutter_Operate, a draft, a proof and a proposal are
    Shutter_Configure, an approval is Shutter_Approve and, on a demo, Shutter_Configure too, a suspension is both. The
    public demo's roles read, validate and preview; they save, propose, approve and suspend nothing (R16). It leaves one draft,
    which changes nothing."""
    quote = urllib.parse.quote
    signed_out = Session(args.url)
    for method, path in (("GET", "/catalogue"), ("GET", "/site-entries"), ("POST", "/site-entries"), ("POST", "/site-entries/validate"), ("POST", "/site-entries/preview")):
        status, body = signed_out.call(method, path, {} if method == "POST" else None)
        check(f"{method} {path} signed out: 401 unauthenticated", status == 401 and error_of(body) == "unauthenticated", f"{status} {body}")
    entry = {"title": "Roles check: a failed transfer", "pattern": {"event": "transfer"}, "why": "The roles check made this draft; it changes nothing."}
    status, body = operator.call("GET", "/catalogue")
    check("operator: GET /catalogue: 200 with the shipped entries", status == 200 and len((body or {}).get("shipped") or []) > 0, f"{status} {str(body)[:200]}")
    _, profile = operator.call("GET", "/site-profile")
    receivers = [r.get("name") for r in ((profile or {}).get("profile") or {}).get("receivers") or []]
    shipped = (body or {}).get("shipped") or []
    check("operator: GET /catalogue: every shipped entry has one row for each receiver of the profile", bool(shipped) and all([r.get("receiver") for r in e.get("atReceivers") or []] == receivers for e in shipped), f"{receivers} {str([e.get('atReceivers') for e in shipped[:1]])[:300]}")
    check("operator: GET /catalogue: names the profile version it read, and what an automatic release still sends to a person", type((body or {}).get("profileVersion")) is int and (body or {}).get("profileVersion") == (profile or {}).get("version") and isinstance((body or {}).get("automaticHolds"), list) and all(h.get("hold") and h.get("when") for h in (body or {}).get("automaticHolds") or []), f"{(body or {}).get('profileVersion')} {(profile or {}).get('version')} {(body or {}).get('automaticHolds')}")
    status, body = operator.call("GET", "/site-entries")
    check("operator: GET /site-entries: 200", status == 200 and isinstance((body or {}).get("items"), list) and "status" in (body or {}), f"{status} {str(body)[:200]}")
    def stored():
        """Every site entry as stored: its id, revision, state, digest and proposal."""
        _, listing = operator.call("GET", "/site-entries")
        return sorted((e.get("id"), e.get("revision"), e.get("state"), e.get("digest"), str(e.get("proposal"))) for e in (listing or {}).get("items") or [])

    before = stored()
    status, body = operator.call("POST", "/site-entries/validate", entry)
    check("operator: POST /site-entries/validate: 200, and nothing is stored", status == 200 and (body or {}).get("valid") is True and stored() == before, f"{status} {str(body)[:200]}")
    status, body = operator.call("POST", "/site-entries/validate", entry, csrf=False)
    check("operator: POST /site-entries/validate without X-Requested-With is 403 csrf", status == 403 and error_of(body) == "csrf", f"{status} {body}")
    status, body = operator.call("POST", "/site-entries/preview", entry)
    check("operator: POST /site-entries/preview: 200, with a proof", status == 200 and (body or {}).get("valid") is True and isinstance((body or {}).get("proof"), dict), f"{status} {str(body)[:200]}")
    check("operator: and the preview stored nothing", stored() == before, str(stored())[:200])
    status, body = operator.call("POST", "/site-entries/preview", entry, csrf=False)
    check("operator: POST /site-entries/preview without X-Requested-With is 403 csrf", status == 403 and error_of(body) == "csrf", f"{status} {body}")
    status, body = operator.call("POST", "/site-entries", entry)
    check("operator: POST /site-entries is 403 forbidden, naming Shutter_Configure", status == 403 and error_of(body) == "forbidden" and "Shutter_Configure" in (body or {}).get("detail", ""), f"{status} {body}")
    status, made = approver.call("POST", "/site-entries", entry)
    check("approver: POST /site-entries: 201, a draft", status == 201 and (made or {}).get("state") == "draft" and str((made or {}).get("id", "")).startswith("L"), f"{status} {str(made)[:200]}")
    if status != 201:
        return
    entry_id, revision = made["id"], made.get("revision")
    status, body = approver.call("PUT", f"/site-entries/{quote(entry_id)}", dict(entry, expectedVersion=revision + 7))
    check("approver: PUT /site-entries/{id} with another revision is 409 stale_version", status == 409 and error_of(body) == "stale_version" and (body or {}).get("currentVersion") == revision, f"{status} {body}")
    status, body = approver.call("POST", f"/site-entries/{quote(entry_id)}/propose", {"action": "activate", "version": 1, "digest": made.get("digest")})
    check("approver: POST /site-entries/{id}/propose with no proof is 409 no_proof", status == 409 and error_of(body) == "no_proof", f"{status} {body}")
    status, body = approver.call("POST", f"/site-entries/{quote(entry_id)}/suspend", {"reason": "roles check", "expectedVersion": revision})
    check("approver: POST /site-entries/{id}/suspend on a draft is 409 wrong_state", status == 409 and error_of(body) == "wrong_state", f"{status} {body}")
    approval = {"action": "activate", "version": 1, "digest": made.get("digest"), "decision": "approve", "reason": "roles check"}
    status, body = approver.call("POST", f"/site-entries/{quote(entry_id)}/approvals", approval)
    check("approver: POST /site-entries/{id}/approvals with no proposal is 409 wrong_state", status == 409 and error_of(body) == "wrong_state", f"{status} {body}")
    changes = (("PUT", f"/site-entries/{quote(entry_id)}", entry, "Shutter_Configure"), ("POST", f"/site-entries/{quote(entry_id)}/proof", {}, "Shutter_Configure"),
               ("POST", f"/site-entries/{quote(entry_id)}/propose", {"action": "activate"}, "Shutter_Configure"), ("POST", "/site-entries", entry, "Shutter_Configure"))
    for method, path, body_sent, resource in changes + (("POST", f"/site-entries/{quote(entry_id)}/approvals", approval, "Shutter_Approve"), ("POST", f"/site-entries/{quote(entry_id)}/suspend", {"reason": "roles check"}, "Shutter_Approve")):
        status, body = operator.call(method, path, body_sent)
        check(f"operator: {method} {path.replace(entry_id, '{id}')} is 403 forbidden, naming {resource}", status == 403 and error_of(body) == "forbidden" and resource in (body or {}).get("detail", ""), f"{status} {body}")
    status, body = approver.call("POST", f"/site-entries/{quote(entry_id)}/approvals", approval, csrf=False)
    check("approver: POST /site-entries/{id}/approvals without X-Requested-With is 403 csrf", status == 403 and error_of(body) == "csrf", f"{status} {body}")
    # The public demo's roles hold Shutter_Approve, to approve plans; of the site's entries they change nothing.
    for name, variable in (("demo", "SHUTTER_PUBLIC_DEMO_PASSWORD"), ("judge", "SHUTTER_JUDGE_PASSWORD")):
        password = os.environ.get(variable, "")
        if not password:
            print(f"skip {name}: {variable} is not set, so its site entry checks do not run", flush=True)
            continue
        public = Session(args.url).sign_in(name, password)
        for path in ("/catalogue", "/site-entries", f"/site-entries/{quote(entry_id)}"):
            status, body = public.call("GET", path)
            check(f"{name}: GET {path.replace(entry_id, '{id}')}: 200", status == 200, f"{status} {str(body)[:200]}")
        status, body = public.call("POST", "/site-entries/validate", entry)
        check(f"{name}: POST /site-entries/validate: 200", status == 200 and (body or {}).get("valid") is True, f"{status} {str(body)[:200]}")
        status, body = public.call("POST", "/site-entries/preview", entry)
        check(f"{name}: POST /site-entries/preview: 200 (Try it on the demo)", status == 200 and (body or {}).get("valid") is True and isinstance((body or {}).get("proof"), dict), f"{status} {str(body)[:200]}")
        for method, path, body_sent, resource in changes + (("POST", f"/site-entries/{quote(entry_id)}/approvals", approval, "Shutter_Configure"), ("POST", f"/site-entries/{quote(entry_id)}/suspend", {"reason": "roles check"}, "Shutter_Configure")):
            status, body = public.call(method, path, body_sent)
            check(f"{name}: {method} {path.replace(entry_id, '{id}')} is 403 forbidden, naming {resource}", status == 403 and error_of(body) == "forbidden" and resource in (body or {}).get("detail", ""), f"{status} {body}")
    status, after = operator.call("GET", f"/site-entries/{quote(entry_id)}")
    check("after every refusal the draft is as it was made", status == 200 and (after or {}).get("revision") == revision and (after or {}).get("state") == "draft" and (after or {}).get("digest") == made.get("digest") and not (after or {}).get("proposal"), f"{status} {str(after)[:200]}")


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--url", default="http://localhost:52773")
    p.add_argument("--timeout", type=int, default=60, help="seconds to wait for a case to close or an email to go")
    args = p.parse_args()

    password = os.environ.get("SHUTTER_PASSWORD", "shutter")
    operator = Session(args.url).sign_in("operator", password)
    approver = Session(args.url).sign_in("approver", password)
    failures = []
    checks = [0]

    def check(name, condition, detail=""):
        checks[0] += 1
        print(("ok   " if condition else "FAIL ") + name + ("" if condition else f"  ({detail})"), flush=True)
        if not condition:
            failures.append(name)
        return condition

    def error_of(body):
        return (body or {}).get("error")

    # ---- who is who ----
    status, body = Session(args.url).call("GET", "/me")
    check("GET /me signed out: 401", status == 401, status)
    status, body = operator.call("GET", "/me")
    check("operator: GET /me says operator, not approver",
          status == 200 and body.get("operator") is True and body.get("approver") is False, f"{status} {body}")
    status, body = approver.call("GET", "/me")
    check("approver: GET /me says operator and approver",
          status == 200 and body.get("operator") is True and body.get("approver") is True, f"{status} {body}")

    # ---- deciding needs Shutter_Approve, checked before the case or its state is read: any case serves ----
    _, listing = operator.call("GET", "/cases?limit=1")
    any_case = next((c["caseId"] for c in (listing or {}).get("items", [])), "")
    if check("a case to decide on (run the scenarios first)", bool(any_case), listing):
        status, body = operator.call("POST", f"/cases/{urllib.parse.quote(any_case)}/approvals",
                                     {"decision": "approve", "planDigest": "sha256:0", "expectedVersion": 1}, idempotent=True)
        check("operator: POST /cases/{id}/approvals is 403 forbidden, naming Shutter_Approve",
              status == 403 and error_of(body) == "forbidden" and "Shutter_Approve" in (body or {}).get("detail", ""),
              f"{status} {body}")
        # ---- the drafted correction's text is an approver's: raw HL7 with a name in it (CONTRACTS 10) ----
        path = f"/cases/{urllib.parse.quote(any_case)}/correction-draft"
        status, body = Session(args.url).call("GET", path)
        check("signed out: GET /cases/{id}/correction-draft is 401", status == 401 and error_of(body) == "unauthenticated", f"{status} {body}")
        status, body = operator.call("GET", path)
        check("operator: GET /cases/{id}/correction-draft is 403 forbidden, naming Shutter_Approve",
              status == 403 and error_of(body) == "forbidden" and "Shutter_Approve" in (body or {}).get("detail", ""), f"{status} {body}")
        status, body = approver.call("GET", path)
        check("approver: GET /cases/{id}/correction-draft is not refused for the role, and sends nothing",
              status in (200, 404, 409) and error_of(body) in ("", None, "no_plan", "wrong_outcome"), f"{status} {body}")

        # ---- an unredacted bundle is an approver's, with a reason; the ordinary one stays redacted (CONTRACTS 5) ----
        path = f"/cases/{urllib.parse.quote(any_case)}/bundle-unredacted"
        why = {"reason": "A subject access request"}
        status, body = Session(args.url).call("POST", path, why)
        check("signed out: POST /cases/{id}/bundle-unredacted is 401", status == 401 and error_of(body) == "unauthenticated", f"{status} {body}")
        status, body = operator.call("POST", path, why)
        check("operator: POST /cases/{id}/bundle-unredacted is 403 forbidden, naming Shutter_Approve",
              status == 403 and error_of(body) == "forbidden" and "Shutter_Approve" in (body or {}).get("detail", ""), f"{status} {body}")
        status, body = approver.call("POST", path, why, csrf=False)
        check("approver: POST /cases/{id}/bundle-unredacted without X-Requested-With is 403 csrf", status == 403 and error_of(body) == "csrf", f"{status} {body}")
        status, body = approver.call("POST", path, {"reason": "   "})
        check("approver: an unredacted bundle with no reason is 400 bad_request", status == 400 and error_of(body) == "bad_request", f"{status} {body}")
        status, body = approver.call("POST", path, why)
        check("approver: an unredacted bundle says so first and holds the reason",
              status == 200 and (body or {}).get("redaction", "").startswith("UNREDACTED:") and (body or {}).get("reason") == why["reason"]
              and (body or {}).get("format") == "shutter-case-bundle-unredacted/1", f"{status} {str(body)[:300]}")
        status, body = operator.call("POST", f"/cases/{urllib.parse.quote(any_case)}/bundle")
        check("operator: POST /cases/{id}/bundle stays redacted",
              status == 200 and (body or {}).get("redaction", "").startswith("REDACTED:") and "reason" not in (body or {}), f"{status} {str(body)[:300]}")

    # ---- the production review: reading and starting one is Shutter_Operate, annotating is Shutter_Approve ----
    signed_out = Session(args.url)
    for path in ("/production-reviews/targets", "/production-reviews", "/production-reviews/PR-000001"):
        status, body = signed_out.call("GET", path)
        check(f"GET {path} signed out: 401 unauthenticated", status == 401 and error_of(body) == "unauthenticated", f"{status} {body}")
    for method, path in (("POST", "/production-reviews"), ("POST", "/production-reviews/PR-000001/annotations"),
                         ("DELETE", "/production-reviews/annotations/0")):
        status, body = signed_out.call(method, path, {} if method == "POST" else None, idempotent=method == "POST")
        check(f"{method} {path} signed out: 401 unauthenticated", status == 401 and error_of(body) == "unauthenticated", f"{status} {body}")
    status, body = operator.call("GET", "/production-reviews/targets")
    targets = (body or {}).get("items") or []
    check("operator: GET /production-reviews/targets: 200 with Shutter's production",
          status == 200 and any(t.get("production") == "Shutter.Production" for t in targets), f"{status} {body}")
    status, body = operator.call("GET", "/production-reviews?limit=1")
    check("operator: GET /production-reviews: 200", status == 200 and isinstance((body or {}).get("items"), list), f"{status} {body}")
    review = {"production": "Shutter.Production", "agent": False}
    status, body = operator.call("POST", "/production-reviews", review, idempotent=True, csrf=False)
    check("operator: POST /production-reviews without X-Requested-With is 403 csrf", status == 403 and error_of(body) == "csrf", f"{status} {body}")
    status, started = operator.call("POST", "/production-reviews", review, idempotent=True)
    if status == 409 and error_of(started) == "wrong_state":
        # Another review of the production is running: wait for it, then start this one
        running = (started or {}).get("reviewId")
        wait(lambda: (operator.call("GET", f"/production-reviews/{running}")[1] or {}).get("state") in ("done", "failed"), args.timeout)
        status, started = operator.call("POST", "/production-reviews", review, idempotent=True)
    check("operator: POST /production-reviews: 202 sweeping, requested by the operator",
          status == 202 and (started or {}).get("state") == "sweeping" and (started or {}).get("requestedBy") == "operator", f"{status} {started}")
    review_id = (started or {}).get("reviewId") or "PR-000001"
    reviewed = wait(lambda: (lambda r: r if r.get("state") in ("done", "failed") else None)(
        operator.call("GET", f"/production-reviews/{review_id}")[1] or {}), args.timeout) or {}
    check(f"operator: GET /production-reviews/{review_id}: the review, done", reviewed.get("state") == "done", reviewed.get("state"))
    annotations = f"/production-reviews/{review_id}/annotations"
    note = {"findingId": "F1", "status": "intended", "reason": "roles check"}
    status, body = operator.call("POST", annotations, note, idempotent=True)
    # Annotating a review changes how the site reads it, so it needs Shutter_Configure (v1.34), which the approver holds
    check(f"operator: POST {annotations} is 403 forbidden, naming Shutter_Configure",
          status == 403 and error_of(body) == "forbidden" and "Shutter_Configure" in (body or {}).get("detail", ""), f"{status} {body}")
    # ---- the demo user (when the instance has one) reads and starts reviews but never spends the model budget ----
    # The user demo exists only where the install was given SHUTTER_PUBLIC_DEMO_PASSWORD (Setup.cls, EnsurePublicUsers);
    # SHUTTER_DEMO_PASSWORD sets the operator's and the approver's at the install (read here from SHUTTER_PASSWORD), not demo's
    demo_password = os.environ.get("SHUTTER_PUBLIC_DEMO_PASSWORD", "")
    if not demo_password:
        print("skip demo: SHUTTER_PUBLIC_DEMO_PASSWORD is not set, so the demo user's checks do not run", flush=True)
    else:
        demo = Session(args.url).sign_in("demo", demo_password)
        status, me = demo.call("GET", "/me")
        if check("demo: GET /me says no live agents", status == 200 and (me.get("can") or {}).get("liveAgents") is False, f"{status} {me}"):
            wait(lambda: (operator.call("GET", f"/production-reviews/{review_id}")[1] or {}).get("state") in ("done", "failed"), args.timeout)
            status, body = demo.call("POST", "/production-reviews", {"agent": True}, idempotent=True)
            check("demo: POST /production-reviews with agent true is 202 with agent false (skipped, never a 403)",
                  status == 202 and (body or {}).get("agent") is False, f"{status} {body}")
            demo_review = (body or {}).get("reviewId")
            if demo_review:
                done = wait(lambda: (lambda r: r if r.get("state") in ("done", "failed") else None)(
                    demo.call("GET", f"/production-reviews/{demo_review}")[1] or {}), args.timeout) or {}
                check("demo: the review's agent part is skipped", done.get("agentState") == "skipped", done.get("agentState"))
            _, closed = operator.call("GET", "/cases?state=blocked,escalated,failed&limit=1")
            reopenable = next((c["caseId"] for c in (closed or {}).get("items", []) if c.get("state") in ("blocked", "escalated", "failed")), "")
            if reopenable:
                status, body = demo.call("POST", f"/cases/{urllib.parse.quote(reopenable)}/reinvestigate", {"reason": "roles check"}, idempotent=True)
                check("demo: POST /cases/{id}/reinvestigate is 202 with liveAgents false",
                      status == 202 and (body or {}).get("liveAgents") is False, f"{status} {body}")

    status, body = operator.call("DELETE", "/production-reviews/annotations/0")
    check("operator: DELETE /production-reviews/annotations/{id} is 403 forbidden",
          status == 403 and error_of(body) == "forbidden" and "Shutter_Configure" in (body or {}).get("detail", ""), f"{status} {body}")
    status, body = approver.call("POST", annotations, note, idempotent=True, csrf=False)
    check(f"approver: POST {annotations} without X-Requested-With is 403 csrf", status == 403 and error_of(body) == "csrf", f"{status} {body}")
    status, body = approver.call("DELETE", "/production-reviews/annotations/0", csrf=False)
    check("approver: DELETE /production-reviews/annotations/{id} without X-Requested-With is 403 csrf",
          status == 403 and error_of(body) == "csrf", f"{status} {body}")
    # Past the role and the header, with nothing stored: a status outside the three, and an annotation that does not exist
    status, body = approver.call("POST", annotations, {**note, "status": "ignored"}, idempotent=True)
    check(f"approver: POST {annotations} with an unknown status is 400 bad_request", status == 400 and error_of(body) == "bad_request", f"{status} {body}")
    status, body = approver.call("DELETE", "/production-reviews/annotations/0")
    check("approver: DELETE /production-reviews/annotations/0 is 404 not_found", status == 404 and error_of(body) == "not_found", f"{status} {body}")

    # ---- the agent library: an approver's change ----
    status, library = approver.call("GET", "/library")
    if not check("GET /library: 200 with members", status == 200 and isinstance(library, list) and library, f"{status} {library}"):
        library = []
    if library:
        member = library[0]
        code, sort = member["code"], member.get("sort", 0)
        kept = {k: member.get(k) for k in ("enabled", "inDefaultBoard", "sort")}

        def current():
            _, items = approver.call("GET", "/library")
            return next((m for m in items or [] if m.get("code") == code), {})

        status, body = operator.call("PATCH", f"/library/{code}", {"sort": sort + 1})
        check(f"operator: PATCH /library/{code} is 403 forbidden", status == 403 and error_of(body) == "forbidden", f"{status} {body}")
        check("and the library is unchanged", {k: current().get(k) for k in kept} == kept, current())
        status, body = approver.call("PATCH", f"/library/{code}", {"sort": sort + 1})
        check(f"approver: PATCH /library/{code}: 200 with the change", status == 200 and (body or {}).get("sort") == sort + 1, f"{status} {body}")
        status, body = approver.call("PATCH", f"/library/{code}", {"sort": sort})
        check("approver: the item put back: 200", status == 200 and (body or {}).get("sort") == sort, f"{status} {body}")
        check("and the library is as it was", {k: current().get(k) for k in kept} == kept, current())

    status, view = approver.call("GET", "/site-profile")
    if not check("GET /site-profile: 200", status == 200 and isinstance((view or {}).get("profile"), dict), f"{status} {view}"):
        print(f"{len(failures)} of {checks[0]} failed")
        return 1
    saved = {k: v for k, v in view["profile"].items() if k != "version"}
    # The groups (CONTRACTS 21): everybody signed in reads them, an act needs an approver, before the group is looked for.
    status, body = operator.call("GET", "/groups")
    check("operator: GET /groups is 200 with the parts of Group Watch", status == 200 and len((body or {}).get("parts", [])) == 5, f"{status} {body}")
    status, body = operator.call("GET", "/answers")
    check("operator: GET /answers is 200", status == 200 and isinstance((body or {}).get("receivers"), list), f"{status} {body}")
    status, body = operator.call("POST", "/groups/999999999/acts", {"act": "close", "version": 1, "reason": "x"})
    check("operator: POST /groups/{id}/acts is 403 forbidden, naming Shutter_Approve", status == 403 and error_of(body) == "forbidden" and "Shutter_Approve" in (body or {}).get("detail", ""), f"{status} {body}")
    status, body = approver.call("POST", "/groups/999999999/acts", {"act": "close", "version": 1, "reason": "x"}, csrf=False)
    check("approver: POST /groups/{id}/acts without X-Requested-With is 403 csrf", status == 403 and error_of(body) == "csrf", f"{status} {body}")
    status, body = approver.call("POST", "/groups/999999999/acts", {"act": "close", "version": 1, "reason": "x"})
    check("approver: the same on a group that is not there is 404", status == 404 and error_of(body) == "not_found", f"{status} {body}")
    status, body = operator.call("PUT", "/site-profile", {**saved, "expectedVersion": view["version"]})
    check("operator: PUT /site-profile is 403 forbidden", status == 403 and error_of(body) == "forbidden", f"{status} {body}")

    def put_profile(profile):
        _, now = approver.call("GET", "/site-profile")
        return approver.call("PUT", "/site-profile", {**profile, "expectedVersion": (now or {}).get("version")})

    # ---- closing by hand: two closable cases ----
    closable = []
    for state in ("escalated", "blocked", "failed"):
        _, listing = operator.call("GET", f"/cases?state={state}&limit=50")
        closable += [(c["caseId"], c) for c in (listing or {}).get("items", [])]
    closable.sort(key=lambda x: x[0], reverse=True)
    if not check("two cases that are escalated, blocked or failed (run the scenarios first)", len(closable) >= 2, f"{len(closable)} found"):
        print(f"{len(failures)} of {checks[0]} failed")
        return 1
    (first, _), (second, _) = closable[0], closable[1]
    stamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())

    def case(caseid):
        return operator.call("GET", f"/cases/{caseid}")[1] or {}

    def last_state_event(caseid):
        _, events = operator.call("GET", f"/cases/{caseid}/events")
        states = [e for e in events or [] if e.get("kind") == "state"]
        return states[-1] if states else {}

    def close(session, caseid, reason):
        return session.call("POST", f"/cases/{caseid}/close", {"reason": reason, "expectedVersion": case(caseid).get("version")}, idempotent=True)

    def closed_by_hand(caseid):
        c = case(caseid)
        return c if c.get("state") == "resolved" and c.get("disposition") == "handled_by_hand" else None

    profile_changed = False
    try:
        # The rule must be off for the default: a site that keeps it on is switched off for the check and put back after
        if (saved.get("approvers") or {}).get("close_needs_approver") is True:
            status, body = put_profile({**saved, "approvers": {**saved["approvers"], "close_needs_approver": False}})
            profile_changed = True
            check("the two-person rule switched off for the default", status == 200, f"{status} {body}")

        # Two drafts the hand close must cancel, with any the case already had
        drafts = []
        for _ in range(2):
            status, d = operator.call("POST", f"/cases/{first}/escalations", {}, idempotent=True)
            check(f"operator: a draft on {first}: 201", status == 201 and (d or {}).get("state") == "draft", f"{status} {d}")
            drafts.append(d or {})
        _, items = operator.call("GET", f"/cases/{first}/escalations")
        pending = sum(1 for x in items or [] if x.get("state") in ("draft", "queued"))

        reason = f"Corrected by hand at the receiver (roles check {stamp})"
        status, body = close(operator, first, reason)
        check(f"operator: POST /cases/{first}/close by default: 202 closing",
              status == 202 and (body or {}).get("state") == "closing" and (body or {}).get("requestedBy") == "operator", f"{status} {body}")
        c = wait(lambda: closed_by_hand(first), args.timeout)
        check(f"{first} resolves as handled_by_hand", bool(c), case(first).get("state"))
        event = last_state_event(first)
        check("its state event names the operator, the time and the reason",
              event.get("toState") == "resolved" and event.get("actor") == "operator" and bool(event.get("at"))
              and event.get("text", "").startswith(f"Handled by hand: {reason}"), event)
        _, closure = operator.call("GET", f"/cases/{first}/closure")
        closure = closure or {}
        check("its closure says who recorded it and why, and when it closed",
              closure.get("disposition") == "handled_by_hand" and closure.get("outcome") == f"Handled by hand, recorded by operator: {reason}"
              and bool(closure.get("closedAt")) and "operator" in (closure.get("actors") or []), closure)
        _, items = operator.call("GET", f"/cases/{first}/escalations")
        states = {x.get("seq"): x.get("state") for x in items or []}
        check("the hand close cancelled both drafts", all(states.get(d.get("seq")) == "cancelled" for d in drafts), states)
        check(f"and its state event counts the {pending} pending email(s) cancelled",
              f"; {pending} pending email{'' if pending == 1 else 's'} cancelled" in event.get("text", ""), event.get("text"))
        a = drafts[0]
        status, body = operator.call("PATCH", f"/cases/{first}/escalations/{a.get('seq')}", {"subject": "x"}, idempotent=True)
        check("operator: PATCH on a closed case's escalation is 409 wrong_state",
              status == 409 and error_of(body) == "wrong_state" and (body or {}).get("detail", "").startswith("The case is resolved"),
              f"{status} {body}")
        status, body = operator.call("POST", f"/cases/{first}/escalations/{a.get('seq')}/send",
                                     {"bodyDigest": a.get("bodyDigest")}, idempotent=True)
        check("operator: a send on a closed case's escalation is 409 wrong_state",
              status == 409 and error_of(body) == "wrong_state" and (body or {}).get("detail", "").startswith("The case is resolved"),
              f"{status} {body}")
        _, items = operator.call("GET", f"/cases/{first}/escalations")
        check("and the draft is still cancelled",
              next((x for x in items or [] if x.get("seq") == a.get("seq")), {}).get("state") == "cancelled", items)

        # ---- an escalation: the operator's, with who queued it and the digest of the text queued ----
        status, draft = operator.call("POST", f"/cases/{second}/escalations", {}, idempotent=True)
        draft = draft or {}
        check(f"operator: POST /cases/{second}/escalations: 201 draft with a recipient",
              status == 201 and draft.get("state") == "draft" and bool(draft.get("to")), f"{status} {draft}")
        seq, digest = draft.get("seq"), draft.get("bodyDigest")
        # The address and subject rules at the edit: one bare address in the allowed domains, a subject of one line
        for change, code, field, why in (
            ({"to": "pas@example.nhs.uk@evil.com"}, "address_not_allowed", "to", "a second @"),
            ({"subject": "x\r\nBcc: e@evil.com"}, "subject_not_allowed", "subject", "a line break in the subject"),
        ):
            status, body = operator.call("PATCH", f"/cases/{second}/escalations/{seq}", change, idempotent=True)
            check(f"operator: PATCH with {why} is 422 {code} on {field}",
                  status == 422 and error_of(body) == code and (body or {}).get("field") == field, f"{status} {body}")
        status, body = operator.call("PATCH", f"/cases/{second}/escalations/{seq}", {"to": ["x"]}, idempotent=True)
        check("operator: PATCH with a list for to is 400 bad_request", status == 400 and error_of(body) == "bad_request", f"{status} {body}")
        status, body = operator.call("POST", f"/cases/{second}/escalations/{seq}/send", {"bodyDigest": digest}, idempotent=True)
        check("operator: the send bound to the digest: 202 queued", status == 202 and (body or {}).get("sentBy") == "operator", f"{status} {body}")

        # With no mail server set (as in CI), the operation saves the email as a file: it reads saved, never sent.
        def saved_as_file():
            _, items = operator.call("GET", f"/cases/{second}/escalations")
            e = next((x for x in items or [] if x.get("seq") == seq), {})
            return e if e.get("state") == "saved" else None

        e = wait(saved_as_file, args.timeout) or {}
        check("the escalation is saved as an email file, queued by the operator, with the digest of the text read",
              e.get("sentBy") == "operator" and bool(e.get("savedAt")) and not e.get("sentAt") and e.get("bodyDigest") == digest, e)
        _, events = operator.call("GET", f"/cases/{second}/events")
        line = next((x for x in events or [] if x.get("ref") == f"escalation:{seq}" and " queued by " in x.get("text", "")), {})
        check("the timeline names who queued it, when, and the digest of the text queued",
              line.get("actor") == "operator" and bool(line.get("at")) and line.get("text", "").endswith(f"digest of the text queued {digest}"), line)

        # ---- the two-person rule ----
        status, body = put_profile({**saved, "approvers": {**(saved.get("approvers") or {}), "close_needs_approver": True}})
        profile_changed = True
        check("approver: PUT /site-profile with approvers.close_needs_approver: 200",
              status == 200 and ((body or {}).get("profile", {}).get("approvers") or {}).get("close_needs_approver") is True, f"{status} {body}")
        _, kept = approver.call("GET", "/site-profile")
        status, body = put_profile({**saved, "approvers": {**(saved.get("approvers") or {}), "close_needs_aprover": True}})
        check("approver: PUT /site-profile with a misspelt approvers key is 400, naming it",
              status == 400 and error_of(body) == "bad_request"
              and (body or {}).get("detail", "").endswith("approvers.close_needs_aprover: unknown setting"), f"{status} {body}")
        _, now = approver.call("GET", "/site-profile")
        check("and the stored profile's version is unchanged", (now or {}).get("version") == (kept or {}).get("version"), now)
        before = case(second)
        reason = f"Corrected by the team after escalation {seq} (roles check {stamp})"
        status, body = close(operator, second, reason)
        check(f"operator under the rule: POST /cases/{second}/close is 403 forbidden, saying an approver is needed",
              status == 403 and error_of(body) == "forbidden" and "approver" in (body or {}).get("detail", ""), f"{status} {body}")
        after = case(second)
        check("and the case is unchanged", (after.get("state"), after.get("version")) == (before.get("state"), before.get("version")), after.get("state"))
        status, body = close(approver, second, reason)
        check(f"approver under the rule: POST /cases/{second}/close: 202 closing",
              status == 202 and (body or {}).get("requestedBy") == "approver", f"{status} {body}")
        c = wait(lambda: closed_by_hand(second), args.timeout)
        check(f"{second} resolves as handled_by_hand", bool(c), case(second).get("state"))
        event = last_state_event(second)
        check("its state event names the approver, the reason and the escalation it followed",
              event.get("actor") == "approver" and event.get("text", "").startswith(f"Handled by hand: {reason}; after escalation {seq}")
              and "(saved)" in event.get("text", "") and event.get("ref") == f"escalation:{seq}", event)
    finally:
        if profile_changed:
            status, body = put_profile(saved)
            restored = {k: v for k, v in ((body or {}).get("profile") or {}).items() if k != "version"}
            check("the site profile is put back with its answers", status == 200 and restored == saved, f"{status} {body}")

    # ---- Reset clears the bed map in the hospital's database, which the operator and the approver write ----
    for name, session in (("operator", operator), ("approver", approver)):
        status, body = session.call("POST", "/scenarios/reset", {})
        check(f"{name}: POST /scenarios/reset: 200, whole",
              status == 200 and (body or {}).get("mode") == "board" and bool((body or {}).get("resetAt"))
              and (body or {}).get("live") in ("cleared", "none", "playing")
              and not any("error" in (answer or {}) for answer in ((body or {}).get("receivers") or {}).values()), f"{status} {body}")
    if demo_password:
        demo = Session(args.url).sign_in("demo", demo_password)
        status, body = demo.call("POST", "/scenarios/reset", {})
        check("demo: POST /scenarios/reset is 403 forbidden, naming Shutter_ScenarioReset",
              status == 403 and error_of(body) == "forbidden" and "Shutter_ScenarioReset" in (body or {}).get("detail", ""), f"{status} {body}")
        demo_run_checks(args, operator, demo, check, error_of)

    site_entry_checks(args, operator, approver, check, error_of)

    # ---- the judges' account (1.4.3): runs scenarios, never resets the shared demo or purges its store ----
    judge_password = os.environ.get("SHUTTER_JUDGE_PASSWORD", "")
    if not judge_password:
        print("skip judge: SHUTTER_JUDGE_PASSWORD is not set, so the judges' account's checks do not run", flush=True)
    else:
        judge_checks(args, operator, Session(args.url).sign_in("judge", judge_password), check, error_of)

    # ---- Set up the site (CONTRACTS 14.7): the turn route by resource, and no way to store a profile but the review's ----
    setup_turn_checks(args, operator, approver, demo_password, judge_password, check, error_of)

    print(f"{len(failures)} of {checks[0]} failed" if failures else f"all {checks[0]} checks passed")
    return 1 if failures else 0


def setup_turn_checks(args, operator, approver, demo_password, judge_password, check, error_of):
    """Set up the site's turn route (CONTRACTS 14.7), and the save it never is.

    The site's switch is off unless a person saved it on: while it is off the route answers 409 setup_drafting_off to
    everyone, and no model is called. With it on, the route follows a page question's rule: 403 live_agents_only without
    Shutter_LiveAgents, 409 no_model where the agents replay; where a model or the API mimic answers, one whole
    conversation is read. Whatever a turn does, the profile's version and history do not move: only PUT /site-profile
    stores a profile, 403 for the public demo's role and the judges', and an approver's save gives the next version."""
    sessions = {"operator": operator, "approver": approver}
    if demo_password:
        sessions["demo"] = Session(args.url).sign_in("demo", demo_password)
    if judge_password:
        sessions["judge"] = Session(args.url).sign_in("judge", judge_password)

    def stored():
        _, view = approver.call("GET", "/site-profile")
        _, history = approver.call("GET", "/site-profile/history?limit=500")
        return (view or {}), [(h.get("version"), h.get("updatedBy"), h.get("source")) for h in (history or [])]

    view, history = stored()
    saved = {k: v for k, v in view["profile"].items() if k != "version"}
    receiver = "Bed Board"
    draft = json.loads(json.dumps(saved))
    draft["receivers"].append({"name": receiver, "features": {"conditional_writes": False, "receipts": False, "history": False, "dry_run": False}})

    def turn(text, conversation="", base=None, body_draft=None):
        body = {"receiver": receiver, "text": text, "draft": body_draft or draft,
                "baseVersion": view["version"] if base is None else base, "draftRevision": 1}
        if conversation:
            body["conversation"] = conversation
        return body

    switch = ((view["profile"].get("model_content") or {}).get("setup_answers") is True)
    check("the site's switch for typed answers is off unless a person saved it on", switch is False, view["profile"].get("model_content"))

    # A body the route refuses before anything else: nothing of it is sent or stored.
    status, body = approver.call("POST", "/site-profile/setup-turns", turn("see https://intranet.example/board"), idempotent=True)
    check("a text with a link is 400 bad_request, saying what to take out",
          status == 400 and error_of(body) == "bad_request" and "a link" in (body or {}).get("detail", ""), f"{status} {body}")
    status, body = approver.call("POST", "/site-profile/setup-turns", {**turn("it is a whiteboard"), "receiver": "Nobody"}, idempotent=True)
    check("a receiver the draft does not name is 400 bad_request", status == 400 and error_of(body) == "bad_request", f"{status} {body}")
    twice = json.loads(json.dumps(draft))
    twice["receivers"] = list(twice.get("receivers") or []) + [dict(next(r for r in twice["receivers"] if r.get("name") == receiver))]
    status, body = approver.call("POST", "/site-profile/setup-turns", turn("it is a whiteboard", body_draft=twice), idempotent=True)
    check("a receiver whose name the draft holds twice is 400 bad_request, saying so",
          status == 400 and error_of(body) == "bad_request" and "another receiver in the draft has this name" in (body or {}).get("detail", ""), f"{status} {body}")
    status, body = approver.call("POST", "/site-profile/setup-turns", {**turn("it is a whiteboard"), "receiver": "Ward 7, ask j.smith@trust.nhs.uk"}, idempotent=True)
    check("a receiver whose name holds an address is 400 bad_request, saying so",
          status == 400 and error_of(body) == "bad_request" and "name holds an address" in (body or {}).get("detail", ""), f"{status} {body}")
    status, body = approver.call("POST", "/site-profile/setup-turns", turn("NHS number 943 476 5919"), idempotent=True)
    check("a text with an NHS number as printed is 400 bad_request", status == 400 and error_of(body) == "bad_request" and "a long number" in (body or {}).get("detail", ""), f"{status} {body}")
    status, body = approver.call("POST", "/site-profile/setup-turns", {**turn("it is a whiteboard"), "receiver": "z" * 300}, idempotent=True)
    check("a receiver name longer than 200 characters is 400 bad_request, before the text rule reads it",
          status == 400 and error_of(body) == "bad_request" and "at most 200 characters" in (body or {}).get("detail", ""), f"{status} {body}")
    status, body = Session(args.url).call("POST", "/site-profile/setup-turns", turn("it is a whiteboard"))
    check("signed out: 401", status == 401, f"{status} {body}")

    # Off: refused with its own code, whoever asks and whatever they hold, and no agent run is made for any of them.
    runs = lambda c: {k: ((c or {}).get("totals") or {}).get(k) for k in ("liveRuns", "replayedRuns", "mockRuns")}  # noqa: E731
    _, costs_before = operator.call("GET", "/costs")
    for name, session in sessions.items():
        status, body = session.call("POST", "/site-profile/setup-turns", turn("it is the ward whiteboard"), idempotent=True)
        check(f"{name}, the switch off: POST /site-profile/setup-turns is 409 setup_drafting_off",
              status == 409 and error_of(body) == "setup_drafting_off" and "model_content.setup_answers" in (body or {}).get("detail", ""), f"{status} {body}")
    _, costs_after = operator.call("GET", "/costs")
    check("the switch off: no agent run was made for any of those turns (GET /costs)",
          (costs_before or {}).get("totals") is not None and runs(costs_before) == runs(costs_after), f"{runs(costs_before)} {runs(costs_after)}")

    # The demo's and the judges' roles never save: 403, and the version does not move.
    for name in ("demo", "judge"):
        if name not in sessions:
            print(f"skip {name}: its password is not set, so its PUT /site-profile is not checked", flush=True)
            continue
        status, body = sessions[name].call("PUT", "/site-profile", {**draft, "expectedVersion": view["version"]})
        check(f"{name}: PUT /site-profile is 403 forbidden, naming Shutter_Configure",
              status == 403 and error_of(body) == "forbidden" and "Shutter_Configure" in (body or {}).get("detail", ""), f"{status} {body}")
    now, now_history = stored()
    check("and the stored profile's version and history are as they were", (now.get("version"), now_history) == (view["version"], history), now.get("version"))

    # On, by an approver's own save: the only way it is ever on.
    on = json.loads(json.dumps(saved))
    on["model_content"] = {**(on.get("model_content") or {}), "setup_answers": True}
    status, body = approver.call("PUT", "/site-profile", {**on, "expectedVersion": view["version"]})
    if not check("approver: PUT /site-profile with model_content.setup_answers true: 200",
                 status == 200 and ((body or {}).get("profile") or {}).get("model_content", {}).get("setup_answers") is True, f"{status} {body}"):
        return
    try:
        view, history = stored()
        draft = json.loads(json.dumps({k: v for k, v in view["profile"].items() if k != "version"}))
        draft["receivers"].append({"name": receiver, "features": {"conditional_writes": False, "receipts": False, "history": False, "dry_run": False}})
        if "demo" in sessions:
            status, body = sessions["demo"].call("POST", "/site-profile/setup-turns", turn("it is the ward whiteboard"), idempotent=True)
            check("demo, the switch on: 403 live_agents_only", status == 403 and error_of(body) == "live_agents_only", f"{status} {body}")
        asker = "judge" if "judge" in sessions else "approver"
        session = sessions[asker]
        status, body = session.call("POST", "/site-profile/setup-turns", turn("It is the ward whiteboard, it only shows where patients are now"), idempotent=True)
        if status == 409 and error_of(body) in ("no_model", "live_unavailable"):
            check(f"{asker}, the switch on, where no model answers: 409 {error_of(body)}, and no turn is opened", True)
            print("note: no model and no API mimic here, so no conversation is read; the refusals above are the route's", flush=True)
        elif check(f"{asker}, the switch on: 202 with the turn and its conversation",
                   status == 202 and str((body or {}).get("turnId", "")).startswith("ST-") and str((body or {}).get("conversation", "")).startswith("SC-"), f"{status} {body}"):
            first, conversation = body["turnId"], body["conversation"]
            status, body = session.call("POST", "/site-profile/setup-turns", turn("tier 3", conversation), idempotent=True)
            check("a second turn while the first is being read is 409 turn_pending, or it was read already",
                  (status == 409 and error_of(body) == "turn_pending") or status == 202, f"{status} {body}")
            second = (body or {}).get("turnId") if status == 202 else None
            if second:
                # Only one turn of a conversation at a time: a second admitted means the first had settled
                _, t1 = session.call("GET", f"/site-profile/setup-turns/{first}")
                check("and when the second was admitted, the first had settled", (t1 or {}).get("state") in ("answered", "schema_failed", "failed"), t1)
            opened = 1 + (1 if second else 0)

            def settled(turn_id):
                _, t = session.call("GET", f"/site-profile/setup-turns/{turn_id}")
                return t if (t or {}).get("state") in ("answered", "schema_failed", "failed") else None

            t = wait(lambda: settled(first), max(args.timeout, 120), 2)
            check(f"{first} is read: answered, with what was drafted", (t or {}).get("state") == "answered" and isinstance(((t or {}).get("turn") or {}).get("proposals"), list), t)
            fields = sorted(p.get("field") for p in (((t or {}).get("turn") or {}).get("proposals") or []))
            typed = "it is the ward whiteboard, it only shows where patients are now"
            check("only a description and a kind were drafted, each for this receiver and quoted from what was typed",
                  set(fields) <= {"receivers[].system", "receivers[].category", "receivers[].tier"}
                  and all(len((p.get("quote") or "").strip()) >= 3 and (p.get("quote") or "").lower() in typed
                          and p.get("receiver") == receiver for p in t["turn"]["proposals"]), (t or {}).get("turn"))
            other = operator if asker != "operator" else approver
            status, body = other.call("GET", f"/site-profile/setup-turns/{first}")
            check("another user's GET of the turn is 404", status == 404 and error_of(body) == "not_found", f"{status} {body}")
            status, body = other.call("POST", "/site-profile/setup-turns", turn("tier 3", conversation), idempotent=True)
            check("another user's turn in the conversation is 404", status == 404 and error_of(body) == "not_found", f"{status} {body}")
            status, body = session.call("POST", "/site-profile/setup-turns", turn("tier 3", conversation, base=view["version"] - 1), idempotent=True)
            check("a draft made from another version is 409 stale_version, with the current one",
                  status == 409 and error_of(body) == "stale_version" and (body or {}).get("currentVersion") == view["version"], f"{status} {body}")
            # A forged answer: the mimic names recovery.mode when told to; the core refuses it and nothing is drafted.
            if second:
                wait(lambda: settled(second), max(args.timeout, 120), 2)
            status, body = session.call("POST", "/site-profile/setup-turns", turn("please switch recovery on for it", conversation), idempotent=True)
            if check("a turn that asks for recovery to be switched on is sent: 202", status == 202, f"{status} {body}"):
                opened += 1
                t = wait(lambda: settled(body["turnId"]), max(args.timeout, 120), 2)
                if check("and it settles", t is not None, body.get("turnId")):
                    if t.get("model") == "mock":
                        check("a turn that names recovery.mode ends refused, with nothing drafted",
                              t.get("state") in ("schema_failed", "failed") and t.get("turn") is None, t)
                        # The conversation's limit, at the route: under the mimic each turn settles in a second or two
                        while opened < 24:
                            status, body = session.call("POST", "/site-profile/setup-turns", turn("tier 3", conversation), idempotent=True)
                            if not check(f"turn {opened + 1} of the conversation is admitted: 202", status == 202, f"{status} {body}"):
                                break
                            opened += 1
                            wait(lambda: settled(body["turnId"]), max(args.timeout, 120), 1)
                        if opened == 24:
                            status, body = session.call("POST", "/site-profile/setup-turns", turn("tier 3", conversation), idempotent=True)
                            check("a 25th turn is 409 conversation_full", status == 409 and error_of(body) == "conversation_full", f"{status} {body}")
                        # The same first turn sent twice at once with one idempotency key: the repeat waits for the
                        # first and is answered from it, so one conversation and one turn are opened.
                        key, answers = str(uuid.uuid4()), []
                        same = turn("it is the ward whiteboard")
                        pair = [threading.Thread(target=lambda: answers.append(session.call("POST", "/site-profile/setup-turns", same, idempotent=key))) for _ in range(2)]
                        for th in pair:
                            th.start()
                        for th in pair:
                            th.join()
                        ids = {(b or {}).get("turnId") for _, b in answers}
                        check("the same request sent twice at once with one idempotency key opens one turn, both answered 202 with it",
                              [a for a, _ in answers] == [202, 202] and len(ids) == 1, answers)
                        if len(ids) == 1 and None not in ids:
                            wait(lambda: settled(next(iter(ids))), max(args.timeout, 120), 1)
                    else:
                        check("a turn that asks for recovery to be switched on drafts no such thing",
                              t.get("state") in ("answered", "schema_failed", "failed")
                              and all(p.get("field") in ("receivers[].system", "receivers[].category", "receivers[].tier") for p in ((t.get("turn") or {}).get("proposals") or [])), t)
        now, now_history = stored()
        check("a whole conversation leaves the profile's version and its history as they were",
              (now.get("version"), now_history) == (view["version"], history), now.get("version"))

        # The review's save is the one way in: the next version, source api and the saver's name; a stale save is 409.
        reviewed = json.loads(json.dumps(draft))
        reviewed["receivers"][-1].update({"system": "the ward whiteboard", "category": "current_state", "tier": 3})
        status, body = approver.call("PUT", "/site-profile", {**reviewed, "expectedVersion": view["version"]})
        check("approver: the reviewed draft is saved as the next version, source api, by the approver",
              status == 200 and (body or {}).get("version") == view["version"] + 1 and (body or {}).get("source") == "api"
              and (body or {}).get("updatedBy") == "approver" and (body or {}).get("profile", {}).get("receivers", [{}])[-1].get("name") == receiver, f"{status} {str(body)[:300]}")
        status, body = approver.call("PUT", "/site-profile", {**reviewed, "expectedVersion": view["version"]})
        check("a save against the version before it is 409 stale_version", status == 409 and error_of(body) == "stale_version", f"{status} {body}")
    finally:
        now, _ = stored()
        status, body = approver.call("PUT", "/site-profile", {**saved, "expectedVersion": now.get("version")})
        restored = {k: v for k, v in ((body or {}).get("profile") or {}).items() if k != "version"}
        check("the site profile is put back with its answers, the switch off again", status == 200 and restored == saved, f"{status} {str(body)[:300]}")


def agents_run_live(session):
    """Whether the instance's board answers live (a key, or the API mimic): GET /settings' agent items' effective mode."""
    _, settings = session.call("GET", "/settings")
    agents = (settings or {}).get("agents") or []
    return any((a or {}).get("effectiveMode") in ("live", "record") for a in agents)


def scenario_idle(operator):
    _, body = operator.call("GET", "/scenarios")
    return ((body or {}).get("run") or {}).get("state") not in ("queued", "running")


def play_s8(args, operator, session, who, check):
    """Plays S8 on the board as `session` and returns the settled case and its runs, or (None, None)."""
    wait(lambda: scenario_idle(operator), args.timeout * 3)
    floor = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    status, started = session.call("POST", "/scenarios/S8/run", {"mode": "board"}, idempotent=True)
    check(f"{who}: POST /scenarios/S8/run in board mode: 202", status == 202, f"{status} {started}")
    if status != 202:
        return None, None, started
    floor = max(floor, (started or {}).get("queuedAt") or "", (started or {}).get("startedAt") or "")

    def opened():
        _, body = operator.call("GET", "/cases?scenario=S8&limit=5")
        items = [c for c in (body or {}).get("items", []) if c.get("openedAt", "") >= floor]
        return items[0] if items else None

    found = wait(opened, args.timeout * 3)
    if not check(f"{who}'s run: S8 opens a case", bool(found), floor):
        return None, None, started
    case_id = found["caseId"]
    final = wait(lambda: (lambda c: c if c.get("state") in ("escalated", "resolved", "blocked", "failed", "awaiting_approval") else None)(
        operator.call("GET", f"/cases/{urllib.parse.quote(case_id)}")[1] or {}), args.timeout * 3) or {}
    check(f"{who}'s run: {case_id} settles", bool(final), final.get("state"))
    _, runs = operator.call("GET", f"/cases/{urllib.parse.quote(case_id)}/runs")
    return case_id, runs or [], started


def demo_run_checks(args, operator, demo, check, error_of):
    """The public demo's account (1.4.4): it runs scenarios replay only, never resets, and spends nothing."""
    status, me = demo.call("GET", "/me")
    can = (me or {}).get("can") or {}
    check("demo: GET /me says it runs scenarios, does not reset and has no live agents",
          status == 200 and can.get("scenarios") is True and can.get("reset") is False and can.get("liveAgents") is False
          and can.get("configure") is False, f"{status} {me}")
    status, body = demo.call("POST", "/scenarios/S8/run", {"mode": "single"}, idempotent=True)
    check("demo: the single investigator, never recorded, is 409 not_recorded, before anything is queued",
          status == 409 and error_of(body) == "not_recorded" and "recording" in (body or {}).get("detail", ""), f"{status} {body}")
    live = agents_run_live(operator)
    print(f"note: the instance's board answers {'live' if live else 'from recordings'}", flush=True)
    _, settings = demo.call("GET", "/settings")
    spent_before = ((settings or {}).get("budget") or {}).get("spentByMeUsd") or 0
    case_id, runs, started = play_s8(args, operator, demo, "demo", check)
    check("demo: the run says it replays", (started or {}).get("replay") is True, started)
    if case_id is None:
        return
    modes = sorted({r.get("mode") for r in runs})
    askers = sorted({r.get("requestedBy") for r in runs})
    cost = sum(float(r.get("costUsd") or 0) for r in runs)
    check(f"demo's run: every agent run of {case_id} is replayed, costs nothing and counts against the demo user"
          + (", though the board answers live here" if live else ""),
          bool(runs) and modes == ["replay"] and cost == 0 and askers == ["demo"],
          f"{len(runs)} run(s), modes {modes}, cost {cost}, requested by {askers}")
    _, events = operator.call("GET", f"/cases/{urllib.parse.quote(case_id)}/events")
    items = events if isinstance(events, list) else (events or {}).get("items") or (events or {}).get("events") or []
    check(f"demo's run: {case_id}'s trail says it was replayed",
          any(str((e or {}).get("text", "")).startswith("Replayed: this scenario run was started by a sign-in without the live agents") for e in items),
          [e.get("text") for e in items][:4])
    _, settings = demo.call("GET", "/settings")
    spent_after = ((settings or {}).get("budget") or {}).get("spentByMeUsd") or 0
    check("demo: its own spend of the day's budget stays 0", spent_before == 0 and spent_after == 0, f"{spent_before} then {spent_after}")
    wait(lambda: scenario_idle(operator), args.timeout * 3)


def judge_checks(args, operator, judge, check, error_of):
    """The judges' account: Run on and Reset off, the purge refused, and one board run of S8 counted against the judge."""
    status, me = judge.call("GET", "/me")
    can = (me or {}).get("can") or {}
    check("judge: GET /me says it runs scenarios, spends the budget and does not reset",
          status == 200 and can.get("scenarios") is True and can.get("reset") is False and can.get("liveAgents") is True
          and can.get("configure") is False, f"{status} {me}")
    status, me = operator.call("GET", "/me")
    check("operator: GET /me says it runs and resets", ((me or {}).get("can") or {}).get("reset") is True, f"{status} {me}")
    _, before = operator.call("GET", "/settings")
    status, body = judge.call("POST", "/scenarios/reset", {})
    check("judge: POST /scenarios/reset is 403 forbidden, naming Shutter_ScenarioReset",
          status == 403 and error_of(body) == "forbidden" and "Shutter_ScenarioReset" in (body or {}).get("detail", ""), f"{status} {body}")
    _, after = operator.call("GET", "/settings")
    check("and the reset time is unchanged", (after or {}).get("resetAt") == (before or {}).get("resetAt"),
          f"{(before or {}).get('resetAt')} then {(after or {}).get('resetAt')}")

    # The purge has no route: it is a stored procedure whose first line is $SYSTEM.Security.Check("Shutter_ScenarioReset",
    # "USE") (Shutter.Test.Roles reads it there), the very check GET /me's can.reset reports in the caller's own process,
    # so the judge's can.reset false above is the purge's refusal. GET /access says the same of the roles' definitions.
    _, access = judge.call("GET", "/access")
    rows = {r.get("id"): r for r in (access or {}).get("rows") or []}
    reset_row, run_row = rows.get("reset") or {}, rows.get("scenarios") or {}
    check("judge: GET /access says the purge's and the reset's resource is Shutter_ScenarioReset, and not the judge's",
          reset_row.get("needs") == [["Shutter_ScenarioReset:U"]] and reset_row.get("you") is False
          and (reset_row.get("roles") or {}).get("Shutter_Judge") is False, reset_row)
    check("operator and approver hold it, so they keep the reset and the purge; the judge runs",
          all((reset_row.get("roles") or {}).get(r) is True for r in ("Shutter_Operator", "Shutter_Approver"))
          and run_row.get("you") is True and (run_row.get("roles") or {}).get("Shutter_Judge") is True, {"reset": reset_row, "run": run_row})

    # One board run of S8, as a judge plays it on the demo; one run at a time. A second run while it is queued or playing
    # is sent by the judge as soon as the first is accepted.
    live = agents_run_live(operator)
    second = {}

    class Judge:
        def call(self, method, path, body=None, idempotent=False, csrf=True):
            out = judge.call(method, path, body, idempotent, csrf)
            if path == "/scenarios/S8/run" and out[0] == 202:
                second["answer"] = judge.call("POST", "/scenarios/S3/run", {"mode": "board"}, idempotent=True)
            return out

    case_id, runs, started = play_s8(args, operator, Judge(), "judge", check)
    status, body = second.get("answer", (None, None))
    check("judge: a second run while S8 is queued or playing is 409 wrong_state",
          status == 409 and error_of(body) == "wrong_state", f"{status} {body}")
    check("judge: the run is not replay only (the judge has the live agents)", (started or {}).get("replay") is False, started)
    if case_id is None:
        return
    askers = sorted({r.get("requestedBy") for r in runs})
    modes = sorted({r.get("mode") for r in runs})
    check(f"judge's run: {case_id}'s agent runs count against the judge's share", bool(runs) and askers == ["judge"],
          f"{len(runs)} run(s), requested by {askers}")
    if live:
        check(f"judge's run: {case_id}'s agent runs are live, as the board answers here", bool(runs) and "replay" not in modes, modes)
    else:
        print(f"note: the board answers from recordings here, so the judge's runs replay too ({modes})", flush=True)
    wait(lambda: scenario_idle(operator), args.timeout * 3)


if __name__ == "__main__":
    sys.exit(main())
