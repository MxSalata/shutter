/// The Doctor (Shutter.Setup.Doctor; CONTRACTS 12) on this instance: the checks added for the builds of 25 Oct to 1 Nov say
/// what a fresh install and an upgrade must show: every item of INSTALLITEMS present, the gate's policy version, the
/// catalogue's entries, the records namespace of a demo install, the index's adapter, the question store, Embedded Python.
Class Shutter.Test.Doctor Extends %UnitTest.TestCase
{

Method TestDoctorReportsTheNewPieces()
{
    Set r = ##class(Shutter.Util.Json).Parse(##class(Shutter.Setup).Doctor(), .sc)
    Do $$$AssertStatusOK(sc, "the Doctor answers JSON")
    Do $$$AssertTrue(r.%IsDefined("missing_items") && r.%IsDefined("disabled_items"), "it lists missing and disabled items")
    Do $$$AssertEquals(r."missing_items".%Size(), 0, "every item of INSTALLITEMS is in the production: " _ r."missing_items".%ToJSON())
    Do $$$AssertEquals(r."gate_policy_version", $PARAMETER("Shutter.Operation.Gate", "POLICYVERSION"), "the gate's policy version")
    Do $$$AssertTrue(+r."catalogue_entries" >= 15, "the catalogue's entries are counted: " _ r."catalogue_entries")
    Do $$$AssertTrue(r.%IsDefined("catalogue_ids") && (r."catalogue_ids" [ "E1"), "and listed: " _ r."catalogue_ids")
    Do $$$AssertEquals(r."index_adapter", "Shutter.Index.Adapter", "the index's adapter")
    Do $$$AssertTrue(r.%IsDefined("questions"), "the questions are counted")
    Do $$$AssertTrue(r.%IsDefined("python_zoneinfo"), "Embedded Python's zoneinfo is reported")
    Do $$$AssertTrue(r.%IsDefined("records_namespace"), "the records namespace is reported")
    Do $$$AssertTrue((r.edition = "aihub") || (r.edition = "core"), "the edition is one word, never broken, on an installed instance: " _ r.edition)
    Do $$$AssertTrue(r.%IsDefined("last_live_run") && ((r.%GetTypeOf("last_live_run") = "null") || r."last_live_run".%IsDefined("at")), "the newest run that reached a model, or null (v1.35)")
    If r.demo Do $$$AssertTrue(r."records_namespace", "a demo install has the RECORDS namespace")
    Do $$$AssertTrue(r.%IsDefined("records_webapp"), "the records web application is reported")
}

/// The stored credentials are tried against their users (v1.38) by a login in a background job, never a web request: on
/// this instance every one the install made signs in, a wrong password is refused with a reason, and the result is cached
/// for ten minutes unless a refresh is asked for. The cache is cleared at the end, so the next Doctor recomputes.
Method TestCredentialsAreTried()
{
    Set r = ##class(Shutter.Util.Json).Parse(##class(Shutter.Setup).Doctor(1), .sc)
    Do $$$AssertTrue(r.%IsDefined("credentials") && r.%IsDefined("credentials_ok") && r.%IsDefined("credentials_checked_at"), "the Doctor carries the checks and their time")
    Set it = r.credentials.%GetIterator(), n = 0
    While it.%GetNext(, .c) {
        Set n = n + 1
        Do $$$AssertEquals(c.ok, 1, c.namespace _ ":" _ c.name _ " as " _ c.user _ " is " _ c.status _ ": " _ c.detail)
    }
    If r.demo Do $$$AssertTrue(n >= 1, "a demo install has at least its DownstreamAPI credential to try: " _ n)
    Do $$$AssertEquals(r."credentials_ok", 1, "and all of them sign in")
    Do $$$AssertEquals(##class(Shutter.Setup).TryLogin("operator", "shutter", .reason), 1, "the demo operator signs in: " _ reason)
    Do $$$AssertEquals(##class(Shutter.Setup).TryLogin("operator", "not-the-password", .reason), 0, "a wrong password is refused")
    Do $$$AssertTrue(reason [ "not the user's", "with the reason: " _ reason)
    Do $$$AssertEquals($USERNAME = "operator", 0, "and this process keeps its own identity: " _ $USERNAME)
    Set c = ##class(Shutter.Setup).CredentialCheck("SHUTTER", "NoSuchCredential")
    Do $$$AssertEquals(c.status _ "|" _ c.ok, "missing|0", "a credential the namespace lacks is missing: " _ c.detail)
    Do $$$AssertEquals($DATA(^Shutter.Health("login")), 0, "the jobs' answers are cleaned up")
}

Method TestCredentialChecksAreCached()
{
    Set keep = $GET(^Shutter.Health("credentials", "json")), keepAt = $GET(^Shutter.Health("credentials", "at")), keepIso = $GET(^Shutter.Health("credentials", "iso"))
    Set fresh = ##class(Shutter.Setup).CredentialChecks(1, .state)
    Do $$$AssertEquals(state, "refreshed", "a refresh by a process that may write recomputes and keeps the result")
    Do $$$AssertNotEquals($GET(^Shutter.Health("credentials", "at")), "", "with its time")
    Set ^Shutter.Health("credentials", "json") = "[{""name"":""marker""}]"
    Set cached = ##class(Shutter.Setup).CredentialChecks(0, .state)
    Do $$$AssertEquals(state _ "|" _ cached.%Size() _ "|" _ cached.%Get(0).name, "fresh|1|marker", "within ten minutes the cache is answered, no login made")
    Set ^Shutter.Health("credentials", "at") = ##class(Shutter.Util.Time).EpochSeconds() - 601
    Set again = ##class(Shutter.Setup).CredentialChecks(0, .state)
    Do $$$AssertEquals(state, "refreshed", "after ten minutes the checks run again")
    Do $$$AssertNotEquals($SELECT(again.%Size() > 0: again.%Get(0).name, 1: ""), "marker", "and the marker is gone")
    Do $$$AssertEquals(##class(Shutter.Setup).RefreshCredentialCache(), "fresh", "the sweep's refresh leaves a fresh cache alone")
    Kill ^Shutter.Health("credentials")
    If keepAt '= "" Set ^Shutter.Health("credentials", "json") = keep, ^Shutter.Health("credentials", "at") = keepAt, ^Shutter.Health("credentials", "iso") = keepIso
}

/// A request that cannot write the database (the hardened demo's anonymous health report runs as UnknownUser with no
/// roles, 3 Nov 2026) only reads the cache: fresh or stale as it stands, nothing when there is none, and never a login
/// job or a write. The Doctor then still answers.
Method TestAReadOnlyCallerOnlyReads()
{
    Set keep = $GET(^Shutter.Health("credentials", "json")), keepAt = $GET(^Shutter.Health("credentials", "at")), keepIso = $GET(^Shutter.Health("credentials", "iso"))
    Kill ^Shutter.Health("credentials")
    Set none = ##class(Shutter.Setup).CredentialChecks(0, .state, 0)
    Do $$$AssertEquals(state _ "|" _ none.%Size(), "unchecked|0", "no cache and no right to write: nothing, marked unchecked")
    Do $$$AssertEquals($DATA(^Shutter.Health("credentials")), 0, "and nothing was written")
    Set none = ##class(Shutter.Setup).CredentialChecks(1, .state, 0)
    Do $$$AssertEquals(state _ "|" _ none.%Size(), "unchecked|0", "a refresh asked for by such a caller is ignored")
    Set ^Shutter.Health("credentials", "json") = "[{""name"":""marker"",""ok"":true}]", ^Shutter.Health("credentials", "at") = ##class(Shutter.Util.Time).EpochSeconds() - 601, ^Shutter.Health("credentials", "iso") = "2026-11-03T00:00:00Z"
    Set old = ##class(Shutter.Setup).CredentialChecks(0, .state, 0)
    Do $$$AssertEquals(state _ "|" _ old.%Get(0).name, "stale|marker", "a stale cache is served as it stands, marked stale")
    Set ^Shutter.Health("credentials", "at") = ##class(Shutter.Util.Time).EpochSeconds()
    Set cur = ##class(Shutter.Setup).CredentialChecks(1, .state, 0)
    Do $$$AssertEquals(state _ "|" _ cur.%Get(0).name, "fresh|marker", "a fresh one as fresh, whatever refresh says")
    Do $$$AssertEquals(##class(Shutter.Setup).CanWriteHealth(), 1, "this test's process may write (the probe)")
    Kill ^Shutter.Health("credentials")
    If keepAt '= "" Set ^Shutter.Health("credentials", "json") = keep, ^Shutter.Health("credentials", "at") = keepAt, ^Shutter.Health("credentials", "iso") = keepIso
}

/// A caller that may write here and not read a watched namespace (an operator, where that namespace has a database resource of
/// its own) says nothing about its credential or its items: it answers what the production last read, keeps nothing of its
/// own, and its refresh is left for the sweep. A user made here with Shutter's operator role alone plays it, against a
/// namespace whose database no role of Shutter's holds.
Method TestACallerWithoutTheNamespace()
{
    Set key = "^CacheTemp.ShutterDoctorTest(" _ $JOB _ ")"
    Merge kept = ^Shutter.Health("credentials"), keptOnboard = ^Shutter.Config("onboard")
    Set ns = ..ForeignNamespace()
    If ns = "" Do $$$AssertTrue(1, "no namespace here with a resource of its own that the role lacks: nothing to play") Quit
    Set password = "Unit-" _ $RANDOM(1000000) _ "x", user = "unitdoctor"
    Do ..User(user, password)
    Set ^Shutter.Config("onboard", ns) = "Unit.Production"
    Set now = ##class(Shutter.Util.Time).EpochSeconds()
    Set ^Shutter.Health("credentials", "json") = "[{""name"":""marker"",""ok"":true}]", ^Shutter.Health("credentials", "at") = now - 601, ^Shutter.Health("credentials", "iso") = "2026-01-01T00:00:00Z"
    Kill ^Shutter.Health("credentials", "again")
    Set ^Shutter.Health("watched", ns) = $LISTBUILD(now, "2026-01-01T00:00:00Z", {"namespace": (ns), "marker": "kept", "ok": true}.%ToJSON())
    Job ..AsUser(user, password, key, ns)
    For i = 1:1:100 { Quit:$GET(@key@("done"))  Hang 0.1 }
    Do $$$AssertEquals($GET(@key@("user")), user, "signed in as " _ user _ ": " _ $GET(@key@("error")))
    Do $$$AssertEquals($GET(@key@("may")), 0, "who may not read " _ ns)
    Do $$$AssertEquals($GET(@key@("write")), 1, "and may write Shutter's own")
    Do $$$AssertEquals($GET(@key@("checks")), "stale|marker", "the credential checks answer what was kept")
    Do $$$AssertEquals($GET(^Shutter.Health("credentials", "json")), "[{""name"":""marker"",""ok"":true}]", "and keep nothing of this caller's")
    Do $$$AssertEquals($GET(^Shutter.Health("credentials", "again")), 1, "its refresh is left for the sweep")
    Do $$$AssertEquals($GET(@key@("row")), "kept|2026-01-01T00:00:00Z|1", "the watched namespace is the production's row, with its time")
    Set ^Shutter.Health("watched", ns) = $LISTBUILD(now - 301, "2026-01-01T00:00:00Z", {"namespace": (ns), "marker": "kept", "ok": true}.%ToJSON())
    Kill @key
    Job ..AsUser(user, password, key, ns)
    For i = 1:1:100 { Quit:$GET(@key@("done"))  Hang 0.1 }
    Do $$$AssertEquals($PIECE($GET(@key@("row")), "|", 3), 0, "a row over five minutes old counts for nothing: not ok")
    Do $$$AssertTrue($GET(@key@("problem")) [ "has not in the last 5 minutes", "and says so: " _ $GET(@key@("problem")))
    Do $$$AssertNotEquals(##class(Shutter.Setup).RefreshCredentialCache(), "stale", "the sweep's own check runs then")
    Do $$$AssertEquals($DATA(^Shutter.Health("credentials", "again")), 0, "once")
    // Named by a case and not onboarded: whoever can send a case can name any namespace, so nothing of its production is told.
    Kill @key, ^Shutter.Config("onboard", ns)
    Set case = ##class(Shutter.Store.Case).%New()
    Set case.CaseId = "C-UNITNS", case.OperationKey = "unit-ns", case.SourceNamespace = ns, case.State = "resolved", case.OpenedAt = "2026-01-01T00:00:00Z"
    Do $$$AssertStatusOK(case.%Save(), "a case names it")
    Set full = {"namespace": (ns), "production": "Unit.Production", "production_state": "stopped", "forwarder": true, "last_forward_error": "unit error", "schemas_missing": ["9.9"], "last_case": "C-UNITNS", "problems": ["The production Unit.Production is stopped"]}
    Do full.%Set("onboarded", 0, "boolean"), full.%Set("exists", 1, "boolean"), full.%Set("removed", 0, "boolean"), full.%Set("ok", 0, "boolean")
    // The production's own sweep reads nothing for half a minute, so the row here stays.
    Set ^Shutter.Health("watchedAt") = ##class(Shutter.Util.Time).EpochSeconds()
    Set ^Shutter.Health("watched", ns) = $LISTBUILD(##class(Shutter.Util.Time).EpochSeconds(), "2026-01-01T00:00:00Z", full.%ToJSON()), ^Shutter.Config("schemaNamed", "UNITCAT") = "a unit test"
    Job ..AsUser(user, password, key, ns)
    For i = 1:1:100 { Quit:$GET(@key@("done"))  Hang 0.1 }
    Set told = {}.%FromJSON($GET(@key@("json"), "{}")), names = "", iter = told.%GetIterator()
    While iter.%GetNext(.name, .value) { Set names(name) = "" }
    Set name = "" For { Set name = $ORDER(names(name)) Quit:name=""  Set names = names _ $SELECT(names = "": "", 1: ",") _ name }
    Do $$$AssertEquals(names, "exists,last_case,namespace,ok,onboarded,problems,read_at,removed", "what is told of it")
    Do $$$AssertEquals(told.%Get("ok") _ "/" _ told.%Get("exists") _ "/" _ told.%Get("last_case") _ "/" _ told.%Get("read_at"), "0/1/C-UNITNS/2026-01-01T00:00:00Z", "as it was read: " _ $GET(@key@("json")))
    Do $$$AssertNotTrue($GET(@key@("json"), "Unit.Production") [ "Unit.Production", "and nothing of its production: " _ $GET(@key@("json")))
    Do $$$AssertEquals($GET(@key@("needed")), 1, "and the schemas that are needed are still listed")
    Do ##class(Shutter.Store.Case).%DeleteId(case.%Id())
    Kill ^Shutter.Config("schemaNamed", "UNITCAT")
    Kill @key, ^Shutter.Config("onboard"), ^Shutter.Health("credentials"), ^Shutter.Health("watched", ns)
    Merge ^Shutter.Config("onboard") = keptOnboard, ^Shutter.Health("credentials") = kept
    Do ..User(user)
}

/// What the production keeps for such callers: every watched namespace's row, read again after half a minute and no sooner.
Method TestTheSweepKeepsTheWatchedRows()
{
    Merge kept = ^Shutter.Health("watched"), keptOnboard = ^Shutter.Config("onboard")
    Set ^Shutter.Config("onboard", "NOSUCHNS") = "Unit.Production", ^Shutter.Health("watched", "GONE") = $LISTBUILD(0, "", "{}")
    Do ##class(Shutter.Util.Onboard).KeepWatched(1)
    Set row = ##class(Shutter.Util.Onboard).Kept("NOSUCHNS")
    Do $$$AssertTrue($ISOBJECT(row) && (row."read_at" '= ""), "the row is kept, with its time")
    If $ISOBJECT(row) Do $$$AssertTrue('row.ok && (row.problems.%Get(0) [ "No namespace NOSUCHNS"), "as it was read: " _ row.problems.%ToJSON())
    Do $$$AssertEquals($DATA(^Shutter.Health("watched", "GONE")), 0, "one no longer watched goes")
    Set $LIST(^Shutter.Health("watched", "NOSUCHNS"), 2) = "marker"
    Do ##class(Shutter.Util.Onboard).KeepWatched()
    Do $$$AssertEquals($LISTGET($GET(^Shutter.Health("watched", "NOSUCHNS")), 2), "marker", "not read again within the half minute")
    Kill ^Shutter.Config("onboard"), ^Shutter.Health("watched"), ^Shutter.Health("watchedAt")
    Merge ^Shutter.Config("onboard") = keptOnboard, ^Shutter.Health("watched") = kept
}

/// A namespace whose database has a resource that Shutter's operator role does not hold.
Method ForeignNamespace() As %String [ Private ]
{
    New $NAMESPACE
    Set $NAMESPACE = "%SYS"
    Do ##class(Security.Roles).Get("Shutter_Operator", .role)
    Do ##class(%SYS.Namespace).ListAll(.all)
    Set ns = ""
    For {
        Set ns = $ORDER(all(ns)) Quit:ns=""
        Continue:($EXTRACT(ns)="^")||(ns="%SYS")
        Continue:##class(Config.Namespaces).Get(ns, .p)'=1
        Continue:##class(Config.Databases).Get(p("Globals"), .d)'=1
        Set db = ##class(SYS.Database).%OpenId(d("Directory"))
        Continue:'$ISOBJECT(db)
        Set res = db.ResourceName
        Continue:(res="")||(res="%DB_%DEFAULT")
        Continue:($GET(role("Resources")) [ (res _ ":"))
        Do ##class(Security.Resources).Get(res, .r)
        If $GET(r("PublicPermission")) = "" Return ns
    }
    Quit ""
}

/// Makes the test's user with the operator role, or takes it away with no password.
Method User(user As %String, password As %String = "") [ Private ]
{
    New $NAMESPACE
    Set $NAMESPACE = "%SYS"
    If ##class(Security.Users).Exists(user) Do ##class(Security.Users).Delete(user)
    If password '= "" Do $$$AssertStatusOK(##class(Security.Users).Create(user, "Shutter_Operator", password, "A unit test's user", "", "", "", 0, 1), "the user")
}

/// The background process: signs in and asks as that user.
ClassMethod AsUser(user As %String, password As %String, key As %String, ns As %String)
{
    Try {
        If '$SYSTEM.Security.Login(user, password) Set @key@("error") = "not signed in" Quit
        Set @key@("user") = $USERNAME
        Set @key@("may") = ##class(Shutter.Util.Onboard).MayRead(ns), @key@("write") = ##class(Shutter.Setup).CanWriteHealth()
        Set checks = ##class(Shutter.Setup).CredentialChecks(1, .state)
        Set @key@("checks") = state _ "|" _ $SELECT(checks.%Size(): checks.%Get(0).name, 1: "")
        Set iter = ##class(Shutter.Util.Onboard).Watched().%GetIterator()
        While iter.%GetNext(, .w) {
            Continue:(w.namespace'=ns)
            Set @key@("row") = w.%Get("marker") _ "|" _ w.%Get("read_at") _ "|" _ (+w.ok)
            Set:$ISOBJECT(w.%Get("problems")) @key@("problem") = w.problems.%Get(0)
            Set @key@("json") = w.%ToJSON()
        }
        Set iter = ##class(Shutter.Util.Schemas).Needed(0).%GetIterator()
        While iter.%GetNext(, .s) { If s.category = "UNITCAT" Set @key@("needed") = 1 }
    } Catch ex {
        Set @key@("error") = ex.DisplayString()
    }
    Set @key@("done") = 1
}

}
