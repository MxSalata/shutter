/// The REST API for the web application (docs/CONTRACTS.md, section 5). Every route checks the
/// caller's resources on the server; changes need the CSRF header; the POSTs that change a case take
/// an Idempotency-Key. Everything the app shows comes through here.
Class Shutter.API.Dispatch Extends %CSP.REST
{

Parameter HandleCorsRequest = 0;

Parameter CONTENTTYPE = "application/json";

Parameter CHARSET = "utf-8";

Parameter UseSession = 1;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
  <Route Url="/session" Method="POST" Call="Login"/>
  <Route Url="/session" Method="DELETE" Call="Logout"/>
  <Route Url="/me" Method="GET" Call="Me"/>
  <Route Url="/access" Method="GET" Call="Access"/>
  <Route Url="/health" Method="GET" Call="Health"/>
  <Route Url="/scenarios" Method="GET" Call="Scenarios"/>
  <Route Url="/scenarios/reset" Method="POST" Call="ScenarioReset"/>
  <Route Url="/scenarios/:id/run" Method="POST" Call="ScenarioRun"/>
  <Route Url="/cases" Method="GET" Call="Cases"/>
  <Route Url="/cases/:caseId" Method="GET" Call="CaseGet"/>
  <Route Url="/cases/:caseId/events" Method="GET" Call="CaseEvents"/>
  <Route Url="/cases/:caseId/snapshot" Method="GET" Call="CaseSnapshot"/>
  <Route Url="/cases/:caseId/runs" Method="GET" Call="CaseRuns"/>
  <Route Url="/cases/:caseId/plan" Method="GET" Call="CasePlan"/>
  <Route Url="/cases/:caseId/correction-draft" Method="GET" Call="CaseCorrectionDraft"/>
  <Route Url="/cases/:caseId/approvals" Method="GET" Call="CaseApprovals"/>
  <Route Url="/cases/:caseId/approvals" Method="POST" Call="CaseApprove"/>
  <Route Url="/cases/:caseId/precedents" Method="GET" Call="CasePrecedents"/>
  <Route Url="/precedents/:id/retire" Method="POST" Call="PrecedentRetire"/>
  <Route Url="/cases/:caseId/attempts" Method="GET" Call="CaseAttempts"/>
  <Route Url="/cases/:caseId/closure" Method="GET" Call="CaseClosure"/>
  <Route Url="/cases/:caseId/bundle" Method="POST" Call="CaseBundle"/>
  <Route Url="/cases/:caseId/bundle-unredacted" Method="POST" Call="CaseBundleUnredacted"/>
  <Route Url="/cases/:caseId/preview-blind-resend" Method="POST" Call="CasePreview"/>
  <Route Url="/cases/:caseId/blocked-reason" Method="GET" Call="CaseBlockedReason"/>
  <Route Url="/cases/:caseId/receiver-check" Method="GET" Call="CaseReceiverCheck"/>
  <Route Url="/cases/:caseId/reinvestigate" Method="POST" Call="CaseReinvestigate"/>
  <Route Url="/cases/:caseId/further-stop" Method="GET" Call="CaseFurtherStop"/>
  <Route Url="/cases/:caseId/further-release" Method="POST" Call="CaseFurtherRelease"/>
  <Route Url="/cases/:caseId/board" Method="POST" Call="CaseBoard"/>
  <Route Url="/cases/:caseId/close" Method="POST" Call="CaseClose"/>
  <Route Url="/cases/:caseId/abandon" Method="POST" Call="CaseAbandon"/>
  <Route Url="/intake" Method="POST" Call="Intake"/>
  <Route Url="/cases/:caseId/escalations" Method="GET" Call="CaseEscalations"/>
  <Route Url="/cases/:caseId/escalations" Method="POST" Call="CaseEscalationCreate"/>
  <Route Url="/cases/:caseId/escalations/:seq" Method="PATCH" Call="CaseEscalationPatch"/>
  <Route Url="/cases/:caseId/escalations/:seq/send" Method="POST" Call="CaseEscalationSend"/>
  <Route Url="/library" Method="GET" Call="Library"/>
  <Route Url="/library/:code" Method="PATCH" Call="LibraryPatch"/>
  <Route Url="/settings" Method="GET" Call="Settings"/>
  <Route Url="/live/storm" Method="POST" Call="LiveStorm"/>
  <Route Url="/settings/schemas" Method="GET" Call="SchemasGet"/>
  <Route Url="/settings/schemas" Method="POST" Call="SchemasImport"/>
  <Route Url="/settings/namespaces" Method="GET" Call="Shutter.API.Onboarding:List"/>
  <Route Url="/settings/namespaces/:ns/plan" Method="POST" Call="Shutter.API.Onboarding:Plan"/>
  <Route Url="/settings/namespaces/:ns/apply" Method="POST" Call="Shutter.API.Onboarding:Apply"/>
  <Route Url="/settings/namespaces/:ns/test" Method="POST" Call="Shutter.API.Onboarding:Test"/>
  <Route Url="/settings/namespaces/:ns/removal" Method="GET" Call="Shutter.API.Onboarding:Removal"/>
  <Route Url="/settings/namespaces/:ns/remove" Method="POST" Call="Shutter.API.Onboarding:Remove"/>
  <Route Url="/site-profile" Method="GET" Call="SiteProfileGet"/>
  <Route Url="/site-profile" Method="PUT" Call="SiteProfilePut"/>
  <Route Url="/catalogue" Method="GET" Call="Catalogue"/>
  <Route Url="/site-entries" Method="GET" Call="SiteEntries"/>
  <Route Url="/site-entries" Method="POST" Call="SiteEntryCreate"/>
  <Route Url="/site-entries/validate" Method="POST" Call="SiteEntryValidate"/>
  <Route Url="/site-entries/preview" Method="POST" Call="SiteEntryPreview"/>
  <Route Url="/site-entries/:id" Method="GET" Call="SiteEntryGet"/>
  <Route Url="/site-entries/:id" Method="PUT" Call="SiteEntryChange"/>
  <Route Url="/site-entries/:id/proof" Method="POST" Call="SiteEntryProof"/>
  <Route Url="/site-entries/:id/propose" Method="POST" Call="SiteEntryPropose"/>
  <Route Url="/site-entries/:id/approvals" Method="POST" Call="SiteEntryApprove"/>
  <Route Url="/site-entries/:id/suspend" Method="POST" Call="SiteEntrySuspend"/>
  <Route Url="/recovery-control" Method="GET" Call="Shutter.API.Recovery:ControlGet"/>
  <Route Url="/recovery-control/stop" Method="POST" Call="Shutter.API.Recovery:ControlStop"/>
  <Route Url="/recovery-control/clear" Method="POST" Call="Shutter.API.Recovery:ControlClear"/>
  <Route Url="/shadow-observations" Method="GET" Call="Shutter.API.Recovery:ReportGet"/>
  <Route Url="/shadow-observations.csv" Method="GET" Call="Shutter.API.Recovery:ReportCsv"/>
  <Route Url="/site-profile/history" Method="GET" Call="SiteProfileHistory"/>
  <Route Url="/site-profile/setup-turns" Method="POST" Call="SetupTurnAsk"/>
  <Route Url="/site-profile/setup-turns/:id" Method="GET" Call="SetupTurnGet"/>
  <Route Url="/index" Method="GET" Call="IndexStatus"/>
  <Route Url="/index/messages" Method="GET" Call="IndexMessages"/>
  <Route Url="/incidents" Method="GET" Call="Incidents"/>
  <Route Url="/incidents/:id" Method="GET" Call="IncidentGet"/>
  <Route Url="/incidents/:id/events" Method="GET" Call="IncidentEvents"/>
  <Route Url="/incidents/:id/approvals" Method="GET" Call="IncidentApprovals"/>
  <Route Url="/incidents/:id/approvals" Method="POST" Call="IncidentApprove"/>
  <Route Url="/incidents/:id/chains/:seq/approvals" Method="POST" Call="IncidentChainApprove"/>
  <Route Url="/costs" Method="GET" Call="Costs"/>
  <Route Url="/production-reviews/targets" Method="GET" Call="ProductionReviewTargets"/>
  <Route Url="/cases/:id/whatif" Method="GET" Call="CaseWhatIf"/>
  <Route Url="/cases/:caseId/warehouse-history" Method="GET" Call="Shutter.API.WarehouseHistory:HistoryGet"/>
  <Route Url="/cases/:caseId/warehouse-history" Method="POST" Call="Shutter.API.WarehouseHistory:HistoryRead"/>
  <Route Url="/cases/:caseId/questions" Method="GET" Call="CaseQuestions"/>
  <Route Url="/cases/:caseId/questions" Method="POST" Call="CaseQuestionAsk"/>
  <Route Url="/cases/:caseId/questions/suggested" Method="GET" Call="CaseQuestionsSuggested"/>
  <Route Url="/cases/:caseId/questions/:qid" Method="GET" Call="CaseQuestionGet"/>
  <Route Url="/page-questions" Method="POST" Call="PageQuestionAsk"/>
  <Route Url="/page-questions/:qid" Method="GET" Call="PageQuestionGet"/>
  <Route Url="/production-reviews" Method="GET" Call="ProductionReviews"/>
  <Route Url="/production-reviews" Method="POST" Call="ProductionReviewStart"/>
  <Route Url="/production-reviews/annotations/:annotationId" Method="DELETE" Call="ProductionReviewAnnotationDelete"/>
  <Route Url="/production-reviews/:id" Method="GET" Call="ProductionReviewGet"/>
  <Route Url="/production-reviews/:id/annotations" Method="POST" Call="ProductionReviewAnnotate"/>
  <Route Url="/outages" Method="GET" Call="Outages"/>
  <Route Url="/outages/:id" Method="GET" Call="OutageGet"/>
  <Route Url="/outages/:id/acts" Method="POST" Call="OutageAct"/>
  <Route Url="/outages/:id/approvals" Method="POST" Call="OutageApprove"/>
  <Route Url="/groups" Method="GET" Call="Groups"/>
  <Route Url="/groups/:id" Method="GET" Call="GroupGet"/>
  <Route Url="/groups/:id/acts" Method="POST" Call="GroupAct"/>
  <Route Url="/answers" Method="GET" Call="Answers"/>
  <Route Url="/failure-census" Method="GET" Call="Shutter.API.FailureCensus:List"/>
  <Route Url="/failure-census" Method="POST" Call="Shutter.API.FailureCensus:Start"/>
  <Route Url="/failure-census/([^/.]+)\.csv" Method="GET" Call="Shutter.API.FailureCensus:Csv"/>
  <Route Url="/failure-census/:id" Method="GET" Call="Shutter.API.FailureCensus:Get"/>
  <Map Prefix="/summaries" Forward="Shutter.API.Summaries"/>
  <Map Prefix="/assist" Forward="Shutter.API.Assist"/>
</Routes>
}

// ---- plumbing ----

/// The forwarded prefixes and the class each goes to. A build without the class answers 404 on its prefix, never a 500.
ClassMethod ForwardClass(url As %String) As %String
{
    For prefix = "/summaries", "/assist" {
        If (url = prefix) || ($EXTRACT(url, 1, $LENGTH(prefix) + 1) = (prefix _ "/")) Return $CASE(prefix, "/summaries": "Shutter.API.Summaries", : "Shutter.API.Assist")
    }
    Quit ""
}

/// Before any route: a forwarded prefix whose class is not in this build answers 404 not_in_build. A class that is there runs its
/// own checks, as CONTRACTS 17 says every forwarded endpoint must (Allow, the CSRF header, the Idempotency-Key, a bounded body).
ClassMethod OnPreDispatch(pUrl As %String, pMethod As %String, ByRef pContinue As %Boolean) As %Status
{
    Set pContinue = 1
    Set class = ..ForwardClass(pUrl)
    If (class '= "") && '##class(%Dictionary.CompiledClass).%ExistsId(class) {
        Do ..Fail("404 Not Found", "not_in_build", "This build has no " _ $PIECE(pUrl, "/", 2))
        Set pContinue = 0
    }
    Quit $$$OK
}

/// The base class refuses anonymous callers before any route runs; here the sign-in route must run
/// for them, and every other route checks the caller's resources itself (Allow).
ClassMethod AccessCheck(Output pAuthorized As %Boolean = 0) As %Status
{
    Set pAuthorized = 1
    Quit $$$OK
}

/// Write a dynamic object or array as the response.
ClassMethod Json(obj As %DynamicAbstractObject, status As %String = "200 OK") As %Status
{
    Set %response.Status = status
    Set %response.ContentType = "application/json"
    Do obj.%ToJSON()
    Quit $$$OK
}

/// Write an error reply.
ClassMethod Fail(status As %String, code As %String, detail As %String = "", extra As %DynamicObject = "") As %Status
{
    Set o = {}
    If $ISOBJECT(extra) Set o = extra
    Set o.error = code
    If detail '= "" Set o.detail = detail
    Quit ..Json(o, status)
}

/// The signed-in user, or "" for an unauthenticated request.
ClassMethod User() As %String
{
    Quit $SELECT($USERNAME = "UnknownUser": "", 1: $USERNAME)
}

/// Check the caller holds a resource. Returns "" when allowed, else the error reply's status.
ClassMethod Require(resource As %String) As %String
{
    If ..User() = "" Quit "401 Unauthorized"
    If '$SYSTEM.Security.Check(resource, "USE") Quit "403 Forbidden"
    Quit ""
}

/// Guard a route: authentication, the resource, and for changes the CSRF header. Returns 1 when
/// the request may proceed; otherwise the error reply has been written.
ClassMethod Allow(resource As %String = "Shutter_Operate", change As %Boolean = 0) As %Boolean
{
    If ..User() = "" Do ..Fail("401 Unauthorized", "unauthenticated", "Sign in first") Quit 0
    If (resource '= "") && '$SYSTEM.Security.Check(resource, "USE") Do ..Fail("403 Forbidden", "forbidden", "This needs " _ resource) Quit 0
    If change && (%request.GetCgiEnv("HTTP_X_REQUESTED_WITH") '= "Shutter") Do ..Fail("403 Forbidden", "csrf", "Changes need the header X-Requested-With: Shutter") Quit 0
    Quit 1
}

/// The request body as a dynamic object (empty when absent or invalid).
ClassMethod Body() As %DynamicObject
{
    Set o = {}
    Try {
        If $ISOBJECT(%request.Content) {
            Set text = %request.Content.Read($$$MaxStringLength)
        } Else {
            Set text = $GET(%request.Content)
        }
        If $ZSTRIP($GET(text), "<>W") '= "" Set o = ##class(%DynamicObject).%FromJSON(text)
    } Catch ex {
        Set o = {}
    }
    Quit o
}

/// A persistent object's JSON projection as a dynamic object (Shutter.Util.Json.Project, shared with the store classes).
ClassMethod Project(obj As %JSON.Adaptor) As %DynamicObject
{
    Quit ##class(Shutter.Util.Json).Project(obj)
}

/// The case for a public id, or "" after writing a 404.
ClassMethod CaseOr404(caseId As %String) As Shutter.Store.Case
{
    Set case = ##class(Shutter.Store.Case).ByCaseId(caseId)
    If '$ISOBJECT(case) Do ..Fail("404 Not Found", "not_found", "No case " _ caseId)
    Quit case
}

/// Serve an idempotent change: replay a stored reply, or run the handler and store its reply.
ClassMethod Idempotent(bodyText As %String, Output replayed As %Boolean) As %Integer
{
    Set replayed = 0
    Set key = %request.GetCgiEnv("HTTP_IDEMPOTENCY_KEY")
    If key = "" Quit 0
    If $LENGTH(key) > 128 Do ..Fail("400 Bad Request", "bad_request", "Idempotency-Key is longer than 128 characters") Set replayed = 1 Quit -1
    Set digest = ##class(Shutter.Util.Digest).SHA256Hex(bodyText)
    Set found = ##class(Shutter.Store.Idempotency).Lookup(..IdempotencyKey(key), digest, .status, .response)
    If found = -1 Do ..Fail("409 Conflict", "idempotency_key_reused", "This key was used with another body") Set replayed = 1 Quit -1
    If found = 1 {
        Set %response.Status = status
        Set %response.ContentType = "application/json"
        Write response
        Set replayed = 1
        Quit 1
    }
    Quit 0
}

ClassMethod Remember(bodyText As %String, status As %String, response As %String)
{
    Set key = %request.GetCgiEnv("HTTP_IDEMPOTENCY_KEY")
    Quit:(key="")
    Do ##class(Shutter.Store.Idempotency).Store(..IdempotencyKey(key), ##class(Shutter.Util.Digest).SHA256Hex(bodyText), status, response)
}

/// The stored key is scoped to the user, the method and the route, so the same client key on another route (or
/// another user's) is another request, never a replay of this one.
ClassMethod IdempotencyKey(key As %String) As %String
{
    Quit ..User() _ "|" _ %request.Method _ "|" _ %request.URL _ "|" _ key
}

/// Rows of a SQL query as projected objects of a class (Shutter.Util.Json.Rows).
ClassMethod Rows(class As %String, sql As %String, args...) As %DynamicArray
{
    Quit ##class(Shutter.Util.Json).Rows(class, sql, args...)
}

ClassMethod PortalPath() As %String
{
    // The namespace's default web application: /csp/healthshare/<ns>/ on IRIS for Health, /csp/<ns>/ elsewhere.
    Set app = ""
    Try {
        Set app = $SYSTEM.CSP.GetDefaultApp($NAMESPACE)
    } Catch {
    }
    If app = "" Set app = "/csp/" _ $ZCONVERT($NAMESPACE, "L")
    If $EXTRACT(app, *) '= "/" Set app = app _ "/"
    Quit app
}

/// The Management Portal's page of one message, by its header id, under the portal path given, or the namespace's own
/// (PortalPath). The page opens the header by the class its link names: with no HeaderClass it answers "ERROR #5809:
/// Object to Load not found, class ''" for any id, so the link always names Ens.MessageHeader, the class of a
/// production's message headers. The web application builds the same link (web/src/lib/messageLink.ts).
ClassMethod MessageLink(headerId As %String, portal As %String = "") As %String
{
    If portal = "" Set portal = ..PortalPath()
    Quit portal _ "EnsPortal.MessageContents.zen?HeaderClass=Ens.MessageHeader&HeaderId=" _ headerId
}

// ---- session ----

ClassMethod Login() As %Status
{
    Set body = ..Body()
    Set user = ##class(Shutter.Util.Json).Str(body, "username"), pwd = ##class(Shutter.Util.Json).Str(body, "password")
    If (user = "") || (pwd = "") Quit ..Fail("400 Bad Request", "bad_request", "username and password are required")
    Set ok = %session.Login(user, pwd)
    If 'ok Quit ..Fail("401 Unauthorized", "invalid_credentials", "The username or password is wrong")
    Quit ..Me()
}

ClassMethod Logout() As %Status
{
    // Signing out ends the IRIS session as well (1.2.0). Logout alone left the session alive, and with it the licence
    // connection the sign-in took, until the application's timeout: on the Community licence 8 connections for the whole
    // instance, so a few sign-ins and sign-outs refused every new Management Portal session and terminal for 15 minutes.
    // The next request from this browser starts a new, unauthenticated session.
    Do %session.Logout()
    Set %session.EndSession = 1
    Quit ..Json({"signedOut": true})
}

ClassMethod Me() As %Status
{
    If ..User() = "" Quit ..Fail("401 Unauthorized", "unauthenticated", "Sign in first")
    Set o = {}
    Set o.username = ..User()
    Do o.%Set("operator", $SYSTEM.Security.Check("Shutter_Operate", "USE"), "boolean")
    Do o.%Set("approver", $SYSTEM.Security.Check("Shutter_Approve", "USE"), "boolean")
    // What the signed-in user may do (v1.34), so the app shows only that: the demo role approves but neither configures the
    // site nor runs the scenarios.
    Set can = {}
    Do can.%Set("operate", $SYSTEM.Security.Check("Shutter_Operate", "USE"), "boolean")
    Do can.%Set("approve", $SYSTEM.Security.Check("Shutter_Approve", "USE"), "boolean")
    Do can.%Set("configure", $SYSTEM.Security.Check("Shutter_Configure", "USE"), "boolean")
    Do can.%Set("scenarios", $SYSTEM.Security.Check("Shutter_Scenarios", "USE"), "boolean")
    // Resetting the shared demo and purging the store (1.4.3): the operator and the approver; a judge runs scenarios
    // but never resets, so the app shows Run on and Reset off for the judge.
    Do can.%Set("reset", $SYSTEM.Security.Check("Shutter_ScenarioReset", "USE"), "boolean")
    Do can.%Set("stopRecovery", $SYSTEM.Security.Check("Shutter_StopRecovery", "USE"), "boolean")
    // May spend the model budget: live questions and convening the board (operators, approvers and judges; not the demo).
    Do can.%Set("liveAgents", $SYSTEM.Security.Check("Shutter_LiveAgents", "USE"), "boolean")
    Set o.can = can
    Quit ..Json(o)
}

/// What each of Shutter's roles may do beside what the caller may (Shutter.API.Access): every signed-in user, read
/// only. It names roles and resources, never a user.
ClassMethod Access() As %Status
{
    If '..Allow("") Quit $$$OK
    Quit ..Json(##class(Shutter.API.Access).Report())
}

ClassMethod Health() As %Status
{
    // The credential checks are cached ten minutes (v1.38); an operator's ?refresh=1 recomputes them now.
    Set refresh = (%request.Get("refresh") = "1") && $SYSTEM.Security.Check("Shutter_Operate", "USE")
    Set full = ##class(%DynamicObject).%FromJSON(##class(Shutter.Setup).Doctor(refresh))
    If $SYSTEM.Security.Check("Shutter_Operate", "USE") Quit ..Json(full)
    // Anyone may ask whether the instance is up and whether it is the demo; the rest is for signed-in users.
    Set o = {}
    For key = "status", "ok", "demo", "version", "production", "production_state", "mode", "last_live_run", "credentials_ok", "credentials_state", "receivers_ok", "watched_ok" { If full.%IsDefined(key) Do o.%Set(key, full.%Get(key), $CASE(full.%GetTypeOf(key), "boolean": "boolean", "null": "null", : "")) }
    Do o.%Set("ok", ##class(Shutter.Util.Json).Str(full, "production_state") = "running", "boolean")
    // Whether the live hospital is on and how often it fails, so the sign-in page can say what stands behind it; nothing else of it.
    // Read from the hospital when this caller may; else (the hardened demo's UnknownUser has no roles, 1.4.2) from the public copy
    // in Shutter's own namespace, which counts for nothing once stale; with neither, no live key.
    Set status = ##class(Shutter.Setup).LiveStatus(.read, 0)
    Set live = ##class(Shutter.Util.LivePublic).Anonymous(status, read)
    If $ISOBJECT(live) Set o.live = live
    Quit ..Json(o)
}

// ---- scenarios ----

ClassMethod Scenarios() As %Status
{
    If '..Allow() Quit $$$OK
    If '##class(%Dictionary.CompiledClass).%ExistsId("Shutter.Scenarios.Runner") Quit ..Json([])
    Set list = ##class(Shutter.Util.Json).Parse($CLASSMETHOD("Shutter.Scenarios.Runner", "List"), .sc)
    If '$ISOBJECT(list) Set list = []
    Set iter = list.%GetIterator()
    While iter.%GetNext(.i, .sc) {
        Set id = ##class(Shutter.Util.Json).Str(sc, "id")
        Set cid = ""
        &sql(SELECT TOP 1 ID INTO :cid FROM Shutter_Store."Case" WHERE Scenario = :id ORDER BY ID DESC)
        If (SQLCODE = 0) && (cid '= "") {
            Set c = ##class(Shutter.Store.Case).%OpenId(cid)
            Set latest = {}
            Set latest.caseId = c.CaseId, latest.state = c.State, latest.disposition = c.Disposition, latest.headline = c.Headline, latest.updatedAt = c.UpdatedAt
            Set sc.latestCase = latest
        } Else {
            Do sc.%Set("latestCase", "", "null")
        }
    }
    Set out = {}
    Set out.scenarios = list
    // The pathology paths (1.4.6), counted apart from the scenarios: each with its latest case and, for the outage path,
    // the demo results receiver's newest outage. An empty list where the demo's results route is not installed.
    Set out.pathology = ..PathologyPaths()
    Set run = ""
    If ##class(%Dictionary.CompiledMethod).%ExistsId("Shutter.Scenarios.Runner||Status") Set run = ##class(Shutter.Util.Json).Parse($CLASSMETHOD("Shutter.Scenarios.Runner", "Status"), .ssc)
    If $ISOBJECT(run) { Set out.run = run } Else { Do out.%Set("run", "", "null") }
    Quit ..Json(out)
}

/// The pathology paths for GET /scenarios (1.4.6): Runner.ListPathology's entries, each with latestCase as a scenario has
/// it and latestOutage, the newest outage of the demo results receiver ({id, state, openedAt}) for the path that waits for
/// one (P2), else null.
ClassMethod PathologyPaths() As %DynamicArray
{
    If '##class(%Dictionary.CompiledMethod).%ExistsId("Shutter.Scenarios.Runner||ListPathology") Quit []
    Set list = ##class(Shutter.Util.Json).Parse($CLASSMETHOD("Shutter.Scenarios.Runner", "ListPathology"), .sc)
    If '$ISOBJECT(list) || 'list.%IsA("%Library.DynamicArray") Quit []
    Set receiver = $PARAMETER("Shutter.Scenarios.Runner", "LABRECEIVER")
    Set iter = list.%GetIterator()
    While iter.%GetNext(.i, .one) {
        Set id = ##class(Shutter.Util.Json).Str(one, "id"), cid = ""
        &sql(SELECT TOP 1 ID INTO :cid FROM Shutter_Store."Case" WHERE Scenario = :id ORDER BY ID DESC)
        If (SQLCODE = 0) && (cid '= "") {
            Set c = ##class(Shutter.Store.Case).%OpenId(cid)
            Set one.latestCase = {"caseId": (c.CaseId), "state": (c.State), "disposition": (c.Disposition), "headline": (c.Headline), "updatedAt": (c.UpdatedAt)}
        } Else {
            Do one.%Set("latestCase", "", "null")
        }
        Set oid = ""
        If $CLASSMETHOD("Shutter.Scenarios.Runner", "WaitsForOutage", one) {
            &sql(SELECT TOP 1 ID INTO :oid FROM Shutter_Store.Outage WHERE Receiver = :receiver ORDER BY ID DESC)
            If SQLCODE '= 0 Set oid = ""
        }
        Set o = $SELECT(oid '= "": ##class(Shutter.Store.Outage).%OpenId(oid), 1: "")
        If $ISOBJECT(o) {
            Set one.latestOutage = {"id": (+oid), "state": (o.State), "openedAt": (o.OpenedAt)}
        } Else {
            Do one.%Set("latestOutage", "", "null")
        }
    }
    Quit list
}

/// True when the running production (Shutter's own, or the site's that InstallInto put Shutter's items in) has the
/// Scenario Player item enabled.
ClassMethod PlayerEnabled() As %Boolean
{
    Set n = 0, prod = ##class(Shutter.Setup).ProductionName()
    Try {
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT COUNT(*) AS N FROM Ens_Config.Item WHERE Production = ? AND Name = ? AND Enabled = 1", prod, "Scenario Player")
        If rs.%Next() Set n = +rs.%Get("N")
    } Catch {
        Set n = 0
    }
    If n = 0 Quit 0
    Set sc = ##class(Ens.Director).GetProductionStatus(.name, .state)
    Quit (state = 1) && (name = prod)
}

/// The scenarios play on a demo instance only (^Shutter.Config("demo"), the flag GET /status reports): a run resets the
/// receivers first and a reset abandons every open incident and moves resetAt, so on a site install, where the operator
/// and the approver still hold Shutter_Scenarios and Shutter_ScenarioReset, both are refused with 403 not_a_demo_instance and nothing changes, as
/// the demo receiver refuses its own reset and Shutter.Setup.PurgeStore refuses the purge. Writes the refusal and
/// returns 0, or returns 1.
ClassMethod DemoOnly() As %Boolean
{
    If $GET(^Shutter.Config("demo")) Quit 1
    Do ..Fail("403 Forbidden", "not_a_demo_instance", "Scenarios run and reset on a demo instance only: this instance is a site install, where a reset would abandon its open incidents")
    Quit 0
}

ClassMethod ScenarioRun(id As %String) As %Status
{
    If '..Allow("Shutter_Scenarios", 1) Quit $$$OK
    If '..DemoOnly() Quit $$$OK
    If '##class(%Dictionary.CompiledClass).%ExistsId("Shutter.Scenarios.Runner") Quit ..Fail("503 Service Unavailable", "no_runner", "The scenario runner is not installed")
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) Set body = {}
    Set mode = ##class(Shutter.Util.Json).Str(body, "mode", "board")
    If '$LISTFIND($LISTBUILD("board", "single", "rules", "policy"), mode) Quit ..Fail("400 Bad Request", "bad_request", "mode must be board, single, rules or policy")
    // A starter without the live agents (the public demo's role, 1.4.4) runs replay only: every agent of the run's cases
    // answers from its recording, with no model call and nothing counted against the budget or a share. The single
    // investigator was never recorded, so that mode is refused here before anything is queued or reset.
    Set live = $SYSTEM.Security.Check("Shutter_LiveAgents", "USE")
    // A start sent again with its Idempotency-Key gets the first start's answer (R146-04), before the checks below: the
    // outage refusal's answer changes with the first start's own run.
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    // A pathology path (1.4.6) runs no agent, so its mode needs no recording; the outage path is refused here, before
    // anything is queued or reset, while the last run's outage is open or its results are still in the window.
    Set pathology = ##class(Shutter.Scenarios.Runner).FindPathology(id)
    If $ISOBJECT(pathology) {
        Set refused = ##class(Shutter.Scenarios.Runner).PathologyRefusal(pathology)
        If refused '= "" Quit ..Fail("409 Conflict", "wrong_state", refused)
    } Else {
        Set notRecorded = ##class(Shutter.Scenarios.Runner).NotRecorded(mode, live)
        If notRecorded '= "" Quit ..Fail("409 Conflict", "not_recorded", notRecorded)
    }
    If ..PlayerEnabled() {
        // The production's own player plays the steps (one run at a time); the run record says queued
        // until it starts, then running, done or failed (GET /scenarios).
        Set status = ##class(Shutter.Scenarios.Runner).Status()
        Set run = ##class(Shutter.Util.Json).Parse(status, .psc)
        If $ISOBJECT(run) && (run.state = "queued") Quit ..Fail("409 Conflict", "wrong_state", "a run of " _ run.scenario _ " is queued", run)
        If ##class(Shutter.Scenarios.Runner).Running() Quit ..Fail("409 Conflict", "wrong_state", "a run of " _ run.scenario _ " is still playing", run)
        Set out = {"scenario": (id), "mode": (mode), "state": "queued", "files": [], "timeouts": []}
        Do out.%Set("running", 1, "boolean")
        Do out.%Set("replay", 'live, "boolean")
        Set out.queuedAt = ##class(Shutter.Util.Time).NowUTC()
        Set ^Shutter.Scenarios("run") = out.%ToJSON()
        Kill ^Shutter.Scenarios("run", "job")
        Set msg = ##class(Shutter.Msg.ScenarioRun).%New()
        Set msg.Scenario = id, msg.Mode = mode, msg.RequestedBy = $USERNAME, msg.LiveAllowed = live
        Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
        If $$$ISERR(sc) || '$ISOBJECT(service) {
            // Nothing was queued: a record left saying queued would refuse every later run as wrong_state.
            Kill ^Shutter.Scenarios("run")
            Quit ..Fail("503 Service Unavailable", "no_service", "The API service is not running: " _ $SYSTEM.Status.GetErrorText(sc))
        }
        Set service.Target = "Scenario Player", service.Async = 1
        Set sc = service.ProcessInput(msg)
        If $$$ISERR(sc) {
            Kill ^Shutter.Scenarios("run")
            Quit ..Fail("503 Service Unavailable", "not_queued", "The run could not be queued: " _ $SYSTEM.Status.GetErrorText(sc))
        }
    } Else {
        // Without the player: Start plays the steps in a background job and returns at once; Run is the synchronous fallback.
        Set method = $SELECT(##class(%Dictionary.CompiledMethod).%ExistsId("Shutter.Scenarios.Runner||Start"): "Start", 1: "Run")
        Set result = $CLASSMETHOD("Shutter.Scenarios.Runner", method, id, mode)
        Set out = ##class(Shutter.Util.Json).Parse(result, .sc)
        If '$ISOBJECT(out) Set out = {"result": (result)}
        If out.%GetTypeOf("error") '= "unassigned" Quit ..Fail("409 Conflict", "wrong_state", ##class(Shutter.Util.Json).Str(out, "detail", out.error), out)
    }
    Set text = out.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", text)
    Set %response.Status = "202 Accepted"
    Write text
    Quit $$$OK
}

/// Resetting the shared demo needs Shutter_ScenarioReset (1.4.3), which the operator and the approver hold and a judge
/// does not: a judge runs scenarios (Shutter_Scenarios) but must not clear what another judge is reading.
ClassMethod ScenarioReset() As %Status
{
    If '..Allow("Shutter_ScenarioReset", 1) Quit $$$OK
    If '..DemoOnly() Quit $$$OK
    If '##class(%Dictionary.CompiledClass).%ExistsId("Shutter.Scenarios.Runner") Quit ..Fail("503 Service Unavailable", "no_runner", "The scenario runner is not installed")
    Set result = $CLASSMETHOD("Shutter.Scenarios.Runner", "Reset")
    Set out = ##class(Shutter.Util.Json).Parse(result, .sc)
    If '$ISOBJECT(out) Set out = {"result": (result)}
    Set out.resetAt = $GET(^Shutter.Config("resetAt"))
    Quit ..Json(out)
}

// ---- cases ----

/// The cases list's filter (GET /cases, CONTRACTS 5): what follows "WHERE 1=1", with its arguments in args, for the
/// query's state, scenario, open and resolved. open "1" leaves out the closed cases (resolved, blocked, escalated or
/// failed, as Shutter.Store.Case.IsClosed reads a state and the app's CLOSED_STATES lists them). resolved "0" leaves out
/// the resolved cases only, so the blocked, escalated and failed ones, which still need a person, stay. Both are in the
/// query itself, so the total and every page count the same rows. Any other value of either filters nothing.
ClassMethod CasesWhere(state As %String = "", scenario As %String = "", open As %String = "", resolved As %String = "", Output args) As %String
{
    Kill args
    Set where = "", args = 0
    If state '= "" Set where = where _ " AND State = ?", args = args + 1, args(args) = state
    If scenario '= "" Set where = where _ " AND Scenario = ?", args = args + 1, args(args) = scenario
    If open = "1" Set where = where _ " AND State NOT IN ('resolved', 'blocked', 'escalated', 'failed')"
    If resolved = "0" Set where = where _ " AND State <> 'resolved'"
    Quit where
}

ClassMethod Cases() As %Status
{
    If '..Allow() Quit $$$OK
    Set state = $GET(%request.Data("state", 1)), scenario = $GET(%request.Data("scenario", 1))
    Set limit = +$GET(%request.Data("limit", 1), 50), offset = +$GET(%request.Data("offset", 1), 0)
    If limit < 1 Set limit = 50
    If limit > 500 Set limit = 500
    If offset < 0 Set offset = 0
    If offset > 100000 Set offset = 100000
    Set where = ..CasesWhere(state, scenario, $GET(%request.Data("open", 1)), $GET(%request.Data("resolved", 1)), .args)
    Set total = 0
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT COUNT(*) AS N FROM Shutter_Store.""Case"" WHERE 1=1" _ where, args...)
    If rs.%Next() Set total = rs.%Get("N")
    // One page: only the first offset + limit ids are read, newest first, and the offset is skipped (E8).
    // The current plan's origin, the writes and the latest verification come with the ids, so the list opens no plan,
    // attempt or verification row for its columns. A write is an attempt that reached the receiver and may have landed
    // (applied, already committed or uncertain), as the case page's receipt counts them.
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP " _ (offset + limit) _ " c.ID, p.CreatedBy AS PlanCreatedBy,"
        _ " (SELECT COUNT(*) FROM Shutter_Store.ExecutionAttempt a WHERE a.""Case"" = c.ID AND a.Outcome IN ('applied', 'already_committed', 'uncertain')) AS Writes,"
        _ " (SELECT TOP 1 v.Outcome FROM Shutter_Store.Verification v WHERE v.""Case"" = c.ID ORDER BY v.ID DESC) AS Verification"
        _ " FROM Shutter_Store.""Case"" c LEFT JOIN Shutter_Store.Plan p ON c.CurrentPlan = p.ID WHERE 1=1" _ where _ " ORDER BY c.ID DESC", args...)
    Set items = [], n = 0
    While rs.%Next() {
        Set n = n + 1
        If n <= offset Continue
        Set c = ##class(Shutter.Store.Case).%OpenId(rs.%Get("ID"))
        Continue:'$ISOBJECT(c)
        Set o = ..Project(c)
        If $ISOBJECT(c.Incident) Set o.incidentId = c.Incident.IncidentId
        // Who made the current plan (the board's or the investigator's run, the site's policy, rules alone)
        If rs.%Get("PlanCreatedBy") '= "" Set o.planCreatedBy = rs.%Get("PlanCreatedBy")
        Set o.writes = +rs.%Get("Writes"), o.verification = rs.%Get("Verification")
        // The facts Technical shows on the row: the message's type, where it came in, the receiver's class, when the
        // failure was reported, the plan's version and digest, and the trace links (read only; no patient field)
        Do ..Technical(c, o, .seen)
        Do items.%Push(o)
    }
    Set out = {}
    Set out.items = items, out.total = total
    Quit ..Json(out)
}

ClassMethod CaseGet(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set o = ..Project(case)
    If case.DocumentJSON '= "" Set o.document = ##class(Shutter.Util.DocumentCase).View(case)
    If $ISOBJECT(case.CurrentPlan) Set o.planCreatedBy = case.CurrentPlan.CreatedBy
    // The case's place in its incident (CONTRACTS 7.5), when one holds it.
    If $ISOBJECT(case.Incident) Set o.incidentId = case.Incident.IncidentId, o.incident = ##class(Shutter.Store.ChainItem).IncidentContext(case)
    // The cases that wait on this one (v1.29): the other side of waitsOn, so the page links both ways.
    Set waitedOnBy = []
    Set wrs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT CaseId FROM Shutter_Store.""Case"" WHERE WaitsOnCase = ? ORDER BY ID", case.CaseId)
    While wrs.%Next() { Do waitedOnBy.%Push(wrs.%Get("CaseId")) }
    Set o.waitedOnBy = waitedOnBy
    Set id = case.%Id()
    Set counts = {}
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.CaseEvent WHERE "Case" = :id)
    Set counts.events = +n
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.AgentRun WHERE "Case" = :id)
    Set counts.runs = +n
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.Finding WHERE "Case" = :id)
    Set counts.findings = +n
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.Plan WHERE "Case" = :id)
    Set counts.plans = +n
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.Approval WHERE "Case" = :id)
    Set counts.approvals = +n
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.ExecutionAttempt WHERE "Case" = :id)
    Set counts.attempts = +n
    Set o.counts = counts
    // What the case cost (CONTRACTS 5): what its agent runs spent, unpriced when a run's model had no stored price.
    Set o.cost = ##class(Shutter.Util.CaseCost).ForCase(id)
    // Shutter's resends of the case's message (v1.53, CONTRACTS 17.8): the ledger rows on its origin header.
    Set o.resends = $SELECT(case.SourceNamespace '= "": ##class(Shutter.Store.ResendRecord).OfHeader(case.SourceNamespace, case.OriginHeaderId), 1: [])
    // The groups the case is in, and whether its hand close may say that the data was typed in (CONTRACTS 21).
    Set o.groups = ##class(Shutter.API.Groups).OfCase(case.CaseId), o.handEntry = ##class(Shutter.Util.HandEntry).Offer(case)
    Do ..Technical(case, o)
    Quit ..Json(o)
}

/// The facts the list and the case page show in Technical, added to a case's projection, read only and from what the
/// production already holds (no new store field): the source message's HL7 type and trigger as MSH-9 gives them
/// ("ADT^A02"); the production and the item the message came in by (the source production and route of a case another
/// production forwarded); the class of the receiver's item, for a receiver in Shutter's own production; when the feed
/// reported the failure, the time of the case intake's header in the case's session for its receiver (UTC, to the
/// millisecond); the current plan's version, digest and catalogue entry; and the Visual Trace links. Nothing here names
/// the patient: MSH-9 and the items' names only. seen keeps what a list reads once (the production, the item classes,
/// the portal path) between its rows.
ClassMethod Technical(case As Shutter.Store.Case, o As %DynamicObject, ByRef seen)
{
    If '$DATA(seen("production")) {
        Set seen("production") = ##class(Shutter.Setup).ProductionName(), seen("portal") = ..PortalPath()
        Set prod = ##class(Ens.Config.Production).%OpenId(seen("production"))
        If $ISOBJECT(prod) {
            For i = 1:1:prod.Items.Count() {
                Set item = prod.Items.GetAt(i)
                If item.Name '= "" Set seen("class", item.Name) = item.ClassName
            }
        }
    }
    Set links = {}
    Set links.visualTrace = seen("portal") _ "EnsPortal.VisualTrace.zen?SESSIONID=" _ case.EnsSessionId
    Set links.workflowTrace = seen("portal") _ "EnsPortal.VisualTrace.zen?SESSIONID=" _ case.WorkflowSessionId
    Set o.links = links
    Set header = $SELECT(case.SourceHeaderId = "": "", 1: ##class(Ens.MessageHeader).%OpenId(case.SourceHeaderId))
    // MSH-9's type and trigger, from the message itself: the case keeps only Shutter's event word
    Set type = ""
    Try {
        If $ISOBJECT(header) && (header.MessageBodyClassName '= "") && $CLASSMETHOD(header.MessageBodyClassName, "%Extends", "EnsLib.HL7.Message") {
            Set msg = $CLASSMETHOD(header.MessageBodyClassName, "%OpenId", header.MessageBodyId)
            If $ISOBJECT(msg) {
                // By position (segment 1 is MSH): a path by segment name finds nothing in a message with no DocType
                Set type = msg.GetValueAt("1:9.1")
                If msg.GetValueAt("1:9.2") '= "" Set type = type _ "^" _ msg.GetValueAt("1:9.2")
            }
        }
    } Catch {
        Set type = ""
    }
    If type '= "" Set o.messageType = type
    // Where the message came in: the forwarding production's own route, or the item of Shutter's production that sent it
    // to the feed (the source header's sender)
    If case.SourceNamespace '= "" {
        If case.SourceProduction '= "" Set o.production = case.SourceProduction
        If case.SourceRoute '= "" Set o.sourceItem = case.SourceRoute
    } Else {
        Set o.production = seen("production")
        If $ISOBJECT(header) && (header.SourceConfigName '= "") Set o.sourceItem = header.SourceConfigName
        // The receiver's item is in this production only for a case of its own feed
        If (case.Receiver '= "") && ($GET(seen("class", case.Receiver)) '= "") Set o.receiverClass = seen("class", case.Receiver)
    }
    // When the feed reported the failure: the case intake it sent, in the case's session, for the case's receiver
    If case.EnsSessionId '= "" {
        Set sql = "SELECT TOP 1 h.TimeCreated AS T FROM Ens.MessageHeader h, Shutter_Msg.CaseIntake i WHERE h.SessionId = ? AND h.MessageBodyClassName = 'Shutter.Msg.CaseIntake' AND i.ID = h.MessageBodyId"
        Set args = 1, args(1) = case.EnsSessionId
        If case.Receiver '= "" Set sql = sql _ " AND i.Receiver = ?", args = 2, args(2) = case.Receiver
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, sql _ " ORDER BY h.ID", args...)
        // TimeCreated drops trailing zeros ("19:00:02.5"): written back to the millisecond, "19:00:02.500"
        If rs.%Next() && (rs.%Get("T") '= "") Set o.failedAt = $TRANSLATE($ZDATETIME($ZDATETIMEH(rs.%Get("T"), 3), 3, 1, 3), " ", "T") _ "Z"
    }
    // The current plan: its version, its digest and its catalogue entry
    Set planId = case.CurrentPlanGetObjectId()
    If planId '= "" {
        &sql(SELECT Version, Digest, CatalogueEntry INTO :version, :digest, :entry FROM Shutter_Store.Plan WHERE ID = :planId)
        If SQLCODE = 0 {
            If version '= "" Do o.%Set("planVersion", +version, "number")
            If digest '= "" Set o.planDigest = digest
            If entry '= "" Set o.catalogueEntry = entry
        }
    }
}

ClassMethod CaseEvents(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Quit ..Json(case.Events())
}

ClassMethod CaseSnapshot(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set snap = case.CurrentSnapshot
    If '$ISOBJECT(snap) Quit ..Fail("404 Not Found", "no_snapshot", "The case has no snapshot yet")
    Set o = ..Project(snap)
    Set o.summary = snap.SummaryObject()
    Set o.items = snap.Items()
    Quit ..Json(o)
}

ClassMethod CaseRuns(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set out = []
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.AgentRun WHERE ""Case"" = ? ORDER BY ID", case.%Id())
    While rs.%Next() {
        Set run = ##class(Shutter.Store.AgentRun).%OpenId(rs.%Get("ID"))
        Continue:'$ISOBJECT(run)
        Set o = ..Project(run)
        If run.ResultJSON '= "" Set o.result = ##class(Shutter.Util.Json).Parse(run.ResultJSON, .psc)
        Set m = ##class(Shutter.Store.BoardMember).ByCode(run.MemberCode)
        If $ISOBJECT(m) { Set mm = {} Set mm.code = m.Code, mm.name = m.Name, mm.perspective = m.Perspective Set o.member = mm } Else { Do o.%Set("member", "", "null") }
        Set fid = "", rid = run.%Id()
        &sql(SELECT TOP 1 ID INTO :fid FROM Shutter_Store.Finding WHERE Run = :rid)
        If (SQLCODE = 0) && (fid '= "") { Set o.finding = ..Project(##class(Shutter.Store.Finding).%OpenId(fid)) } Else { Do o.%Set("finding", "", "null") }
        Set o.toolCalls = ##class(Shutter.Bridge.ToolCall).ForRun(run.EnsMessageId)
        Set o.messageLink = ..MessageLink(run.EnsMessageId)
        Do out.%Push(o)
    }
    Quit ..Json(out)
}

ClassMethod CasePlan(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set plan = case.CurrentPlan
    If '$ISOBJECT(plan) Quit ..Fail("404 Not Found", "no_plan", "The case has no plan yet")
    Set o = {}
    Set p = ..Project(plan)
    Set p.plan = plan.PlanObject()
    For f = "preconditions", "evidenceRefs", "disagreements" {
        If p.%GetTypeOf(f) = "string" Do p.%Set(f, ##class(Shutter.Util.Json).Parse(p.%Get(f), .psc))
    }
    Set o.plan = p
    Set o.gateDecisions = ..Rows("Shutter.Store.GateDecision", "SELECT ID FROM Shutter_Store.GateDecision WHERE Plan = ? ORDER BY ID", plan.%Id())
    Set iter = o.gateDecisions.%GetIterator()
    While iter.%GetNext(.i, .d) { If d.%GetTypeOf("checks") = "string" Set d.checks = ##class(Shutter.Util.Json).Parse(d.checks, .psc) }
    Set rid = "", planId = plan.%Id()
    &sql(SELECT TOP 1 ID INTO :rid FROM Shutter_Store.Rehearsal WHERE Plan = :planId ORDER BY ID DESC)
    If (SQLCODE = 0) && (rid '= "") {
        Set r = ..Project(##class(Shutter.Store.Rehearsal).%OpenId(rid))
        If r.%GetTypeOf("response") = "string" Set r.response = ##class(Shutter.Util.Json).Parse(r.response, .psc)
        Set o.rehearsal = r
    } Else { Do o.%Set("rehearsal", "", "null") }
    Quit ..Json(o)
}

/// The precedents a case's conditions match at its receiver (CONTRACTS 6.4, v1.35): the summary the approval task
/// quotes, the signature, the conditions, and the rows newest first, retired ones included with active false.
ClassMethod CasePrecedents(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set o = {}
    Set conditions = ##class(Shutter.Store.Precedent).ConditionsOf(case)
    Set o.receiver = case.Receiver
    If $ISOBJECT(conditions) { Set o.conditions = conditions } Else { Do o.%Set("conditions", "", "null") }
    Set o.summary = ##class(Shutter.Store.Precedent).Summary(case.Receiver, conditions)
    Set o.precedents = ##class(Shutter.Store.Precedent).RowsFor(case)
    Quit ..Json(o)
}

/// Retire a precedent (Shutter_Approve, X-Requested-With; body {reason}, required): it stays on record and counts for
/// nothing. 400 bad_request without a reason; 404 not_found; 409 already_retired with retiredBy, retiredAt and retiredReason.
ClassMethod PrecedentRetire(id As %String) As %Status
{
    If '..Allow("Shutter_Approve", 1) Quit $$$OK
    Set body = ..Body()
    Set reason = $ZSTRIP(##class(Shutter.Util.Json).Str(body, "reason"), "<>W")
    If reason = "" Quit ..Fail("400 Bad Request", "bad_request", "reason is required: say why the precedent no longer counts", {"field": "reason"})
    Set why = ##class(Shutter.Store.Precedent).Retire(id, ..User(), reason, .p)
    If why = "not_found" Quit ..Fail("404 Not Found", "not_found", "No precedent " _ id)
    If why = "already_retired" Quit ..Fail("409 Conflict", "already_retired", "Precedent " _ id _ " was retired on " _ p.RetiredAt _ " by " _ p.RetiredBy, {"retiredBy": (p.RetiredBy), "retiredAt": (p.RetiredAt), "retiredReason": (p.RetiredReason)})
    If why '= "" Quit ..Fail("500 Internal Server Error", "save_failed", why)
    Quit ..Json(p.Projection())
}

ClassMethod CaseApprovals(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set o = {}
    Try {
        Set o.approvals = ..Rows("Shutter.Store.Approval", "SELECT ID FROM Shutter_Store.Approval WHERE ""Case"" = ? ORDER BY ID", case.%Id())
    } Catch ex {
        Set o.approvals = [], o.approvalsError = ex.DisplayString()
    }
    Try {
        Set o.tasks = ##class(Shutter.Util.Workflow).TasksFor(caseId)
    } Catch ex {
        Set o.tasks = [], o.tasksError = ex.DisplayString()
    }
    Quit ..Json(o)
}

ClassMethod CaseApprove(caseId As %String) As %Status
{
    If '..Allow("Shutter_Approve", 1) Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) Set body = {}
    Set decision = $ZCONVERT(##class(Shutter.Util.Json).Str(body, "decision"), "L")
    If '$LISTFIND($LISTBUILD("approve", "reject"), decision) Quit ..Fail("400 Bad Request", "bad_request", "decision must be approve or reject")
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    If case.State '= "awaiting_approval" {
        // A second decision meets the first (v1.35): who decided, what and when, so two approvers see the same answer.
        Set extra = {}, a = case.CurrentApproval
        If $ISOBJECT(a) { Set extra.approval = {} Set extra.approval.decision = a.Decision, extra.approval.approver = a.Approver, extra.approval.decidedAt = a.DecidedAt, extra.approval.planDigest = a.PlanDigest }
        Quit ..Fail("409 Conflict", "wrong_state", "The case is " _ case.State _ ", not awaiting approval" _ $SELECT($ISOBJECT(a) && (a.Decision '= ""): "; " _ a.Decision _ " by " _ a.Approver _ " at " _ a.DecidedAt, 1: ""), extra)
    }
    Set plan = case.CurrentPlan
    Set digest = ##class(Shutter.Util.Json).Str(body, "planDigest")
    If '$ISOBJECT(plan) || (digest '= plan.Digest) {
        Set extra = {} Set extra.currentDigest = $SELECT($ISOBJECT(plan): plan.Digest, 1: "")
        Quit ..Fail("409 Conflict", "stale_version", "planDigest is not the current plan's digest", extra)
    }
    Set expected = ##class(Shutter.Util.Json).Str(body, "expectedVersion")
    If (expected = "") || (+expected '= case.Version) {
        Set extra = {} Set extra.currentVersion = case.Version
        Quit ..Fail("409 Conflict", "stale_version", "expectedVersion is not the case's version", extra)
    }
    If decision = "approve" { Set refusal = ##class(Shutter.Util.RecoveryControl).CaseApprovalRefusal(plan, .refused) If refusal '= "" Quit ..Fail("409 Conflict", refused, refusal) }
    Set comment = ##class(Shutter.Util.Json).Str(body, "comment")
    // The decider is the signed-in user, never a name from the body; the task takes the digest the body named (CONTRACTS 5).
    // One decision at a time on a case: two tabs at the same moment could both read the task open and both be told 202. The
    // second now finds the task gone and answers 409, as a later one does.
    Lock +^Shutter.Store.CaseDecision(caseId):10
    If '$TEST Quit ..Fail("409 Conflict", "wrong_state", "Another decision on this case is being made")
    Set result = ##class(Shutter.Util.Workflow).Decide(caseId, $SELECT(decision = "reject": "Reject", 1: "Approve"), digest, comment)
    Lock -^Shutter.Store.CaseDecision(caseId)
    Set out = ##class(Shutter.Util.Json).Parse(result, .psc)
    If '$ISOBJECT(out) Set out = {"result": (result)}
    If out.%GetTypeOf("error") '= "unassigned" {
        If $LISTFIND($LISTBUILD("not_in_role", "forbidden"), ##class(Shutter.Util.Json).Str(out, "code")) Quit ..Fail("403 Forbidden", "forbidden", out.error)
        Quit ..DecisionRefused(out, case)
    }
    Set reply = {}
    Set reply.taskId = out."task_id", reply.decision = decision, reply.caseId = caseId, reply.approver = out.user
    Set text = reply.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", text)
    Set %response.Status = "202 Accepted"
    Write text
    Quit $$$OK
}

/// The 409 for a decision the task refused. When another decision reached the task first (decided), another approver
/// has accepted it (assigned_to_other) or it is no longer open (no_task), the reply carries the approval block a
/// decision on a decided case gets (CONTRACTS 5): from the task when it names its decision, else from the case's
/// current approval, so the approver who lost the race is told who decided, what and when.
ClassMethod DecisionRefused(out As %DynamicObject, case As Shutter.Store.Case = "") As %Status
{
    Set code = ##class(Shutter.Util.Json).Str(out, "code"), extra = {}
    If $LISTFIND($LISTBUILD("decided", "assigned_to_other", "no_task"), code) {
        Set action = ##class(Shutter.Util.Json).Str(out, "action")
        If action '= "" {
            Set extra.approval = {}
            Set extra.approval.decision = $CASE(action, "Approve": "approved", "Reject": "rejected", "Cancel": "cancelled", : $ZCONVERT(action, "L"))
            Set extra.approval.approver = out.user, extra.approval.decidedAt = out.completedAt
        } ElseIf $ISOBJECT(case) {
            Do case.%Reload()
            Set a = case.CurrentApproval
            If $ISOBJECT(a) && (a.Decision '= "") {
                Set extra.approval = {} Set extra.approval.decision = a.Decision, extra.approval.approver = a.Approver, extra.approval.decidedAt = a.DecidedAt, extra.approval.planDigest = a.PlanDigest
                Quit ..Fail("409 Conflict", "wrong_state", out.error _ "; " _ a.Decision _ " by " _ a.Approver _ " at " _ a.DecidedAt, extra)
            }
        }
    }
    Quit ..Fail("409 Conflict", "wrong_state", out.error, extra)
}

ClassMethod CaseAttempts(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set out = []
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.ExecutionAttempt WHERE ""Case"" = ? ORDER BY ID", case.%Id())
    While rs.%Next() {
        Set a = ##class(Shutter.Store.ExecutionAttempt).%OpenId(rs.%Get("ID"))
        Continue:'$ISOBJECT(a)
        Set pair = {}
        Set ap = ..Project(a)
        For f = "receipt", "response" { If ap.%GetTypeOf(f) = "string" Do ap.%Set(f, ##class(Shutter.Util.Json).Parse(ap.%Get(f), .psc)) }
        Set pair.attempt = ap
        Set vid = "", aid = a.%Id()
        &sql(SELECT TOP 1 ID INTO :vid FROM Shutter_Store.Verification WHERE Attempt = :aid ORDER BY ID DESC)
        If (SQLCODE = 0) && (vid '= "") {
            Set v = ..Project(##class(Shutter.Store.Verification).%OpenId(vid))
            If v.%GetTypeOf("detail") = "string" Set v.detail = ##class(Shutter.Util.Json).Parse(v.detail, .psc)
            Set pair.verification = v
        } Else { Do pair.%Set("verification", "", "null") }
        Do out.%Push(pair)
    }
    // Verifications without an attempt (non-write dispositions).
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.Verification WHERE ""Case"" = ? AND Attempt IS NULL ORDER BY ID", case.%Id())
    While rs.%Next() {
        Set v = ..Project(##class(Shutter.Store.Verification).%OpenId(rs.%Get("ID")))
        If v.%GetTypeOf("detail") = "string" Set v.detail = ##class(Shutter.Util.Json).Parse(v.detail, .psc)
        Set pair = {} Do pair.%Set("attempt", "", "null") Set pair.verification = v
        Do out.%Push(pair)
    }
    Quit ..Json(out)
}

/// GET /cases/{id}/correction-draft (CONTRACTS 10): the drafted sequence's text, for an approver, redrawn on every read. It
/// never reads the receiver and sends nothing; a read of a drawn one is recorded on the case.
ClassMethod CaseCorrectionDraft(caseId As %String) As %Status
{
    If '..Allow("Shutter_Approve") Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set plan = case.CurrentPlan
    If '$ISOBJECT(plan) Quit ..Fail("404 Not Found", "no_plan", "The case has no plan yet")
    Set p = plan.PlanObject()
    If '$ISOBJECT(p.%Get("correction_steps")) Quit ..Fail("409 Conflict", "wrong_outcome", "The case's plan is not a history correction")
    Set summary = $SELECT($ISOBJECT(case.CurrentSnapshot): case.CurrentSnapshot.SummaryObject(), 1: "")
    Quit ..Json(##class(Shutter.Util.HistoryDraft).Read(case, ..User(), summary, ##class(Shutter.Util.Json).Str(p, "catalogue_entry")))
}

ClassMethod CaseClosure(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    If 'case.IsClosed() Quit ..Fail("404 Not Found", "not_closed", "The case is still " _ case.State)
    Quit ..Json(..ClosureObject(case))
}

/// One case's bundle for audit and support handoff (CONTRACTS 5): a file, redacted, and a record on the case.
ClassMethod CaseBundle(caseId As %String) As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set text = ##class(Shutter.API.CaseBundle).Download(case, ..User(), .why)
    If text = "" Quit ..Fail("409 Conflict", "not_redactable", why)
    Set %response.ContentType = "application/json"
    Do %response.SetHeader("Content-Disposition", "attachment; filename=""shutter-case-" _ case.CaseId _ "-redacted.json""")
    Do %response.SetHeader("Cache-Control", "no-store")
    Write text
    Quit $$$OK
}

/// The same file unredacted, for an approver with a typed reason recorded on the case (CONTRACTS 5). A file, never a link.
ClassMethod CaseBundleUnredacted(caseId As %String) As %Status
{
    If '..Allow("Shutter_Approve", 1) Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set reason = ##class(Shutter.Util.Json).Str(..Body(), "reason")
    If $ZSTRIP(reason, "<>WC") = "" Quit ..Fail("400 Bad Request", "bad_request", "Say the reason you need the identifiers", {"field": "reason"})
    Set text = ##class(Shutter.API.CaseBundle).DownloadUnredacted(case, ..User(), reason, .why)
    If text = "" Quit ..Fail("409 Conflict", "not_recorded", why)
    Set %response.ContentType = "application/json"
    Do %response.SetHeader("Content-Disposition", "attachment; filename=""shutter-case-" _ case.CaseId _ "-UNREDACTED.json""")
    Do %response.SetHeader("Cache-Control", "no-store")
    Write text
    Quit $$$OK
}

/// The closure record of a closed case. Its actors are who took part in the case: taking a file of it (a bundle: ref) is not.
ClassMethod ClosureObject(case As Shutter.Store.Case) As %DynamicObject
{
    Set o = {}
    Set o.caseId = case.CaseId, o.state = case.State, o.disposition = case.Disposition, o.outcome = case.Outcome, o.closedAt = case.ClosedAt
    Set vid = "", id = case.%Id()
    &sql(SELECT TOP 1 ID INTO :vid FROM Shutter_Store.Verification WHERE "Case" = :id ORDER BY ID DESC)
    Set verified = [], unverified = []
    If (SQLCODE = 0) && (vid '= "") {
        Set v = ##class(Shutter.Store.Verification).%OpenId(vid)
        Set vp = ..Project(v)
        Set detail = ##class(Shutter.Util.Json).Parse(v.DetailJSON, .psc)
        If $ISOBJECT(detail) Set vp.detail = detail
        Set o.verification = vp
        If (v.Outcome = "verified") && $ISOBJECT(detail) {
            Set enc = detail.%Get("encounter")
            If $ISOBJECT(enc) Do verified.%Push("The downstream system holds encounter " _ case.EncounterId _ " as " _ ##class(Shutter.Util.Json).Str(enc, "state") _ $SELECT(##class(Shutter.Util.Json).Str(enc, "ward") '= "": " in " _ enc.ward, 1: "") _ " at version " _ ##class(Shutter.Util.Json).Str(enc, "version"))
            If detail.%GetTypeOf("receipt") = "object" && (##class(Shutter.Util.Json).Str(detail, "receipt_http_status") = 200) Do verified.%Push("A receipt exists for the operation key")
            If ##class(Shutter.Util.Json).Str(detail, "history_note") '= "" Do unverified.%Push(detail."history_note")
        }
    } Else { Do o.%Set("verification", "", "null") }
    Do unverified.%Push(..ClosureLimit(case.Receiver))
    Set o.verifiedEffects = verified, o.unverified = unverified
    Set actors = []
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT DISTINCT %EXACT(Actor) AS Actor FROM Shutter_Store.CaseEvent WHERE ""Case"" = ? AND (Ref IS NULL OR Ref NOT LIKE 'bundle:%') ORDER BY Actor", id)
    While rs.%Next() { Do actors.%Push(rs.%Get("Actor")) }
    Set o.actors = actors
    Set pv = ""
    &sql(SELECT TOP 1 PolicyVersion INTO :pv FROM Shutter_Store.GateDecision WHERE "Case" = :id ORDER BY ID DESC)
    Set o.policyVersion = $GET(pv)
    Quit o
}

/// The closure's sentence on what was not verified, by the receiver's category: an ADT receiver's reads as it always has; at an
/// orders and results receiver Shutter reads nothing, so nothing there was verified.
ClassMethod ClosureLimit(receiver As %String, category As %String = "") As %String
{
    If category = "" Set category = ##class(Shutter.Store.SiteProfile).ReceiverCategory(receiver)
    If category = "orders_results" Quit "Shutter can't read this receiver, so nothing there was verified; what it and any system beyond it hold is outside the production's view"
    Quit "Consumers beyond the downstream system are outside the production's view and are not verified"
}

ClassMethod CasePreview(caseId As %String) As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set refusal = ##class(Shutter.Util.RecoveryControl).Refusal(.refused)
    If refusal '= "" Quit ..Fail("409 Conflict", refused, refusal _ "; nothing was sent")
    If case.IsClosed() Quit ..Fail("409 Conflict", "wrong_state", "The case is closed")
    // A preview is a dry run: it goes only to a receiver whose capability profile, as the case's evidence read it, reports one
    // (v1.21); to any other it would be a live write conditional on nothing, so nothing is sent.
    Set snap = case.CurrentSnapshot
    Set route = $SELECT($ISOBJECT(snap): snap.SummaryObject().%Get("route"), 1: "")
    If '$ISOBJECT(route) || (##class(Shutter.Util.Json).Str(route, "capabilities_http_status") '= 200) || '##class(Shutter.Util.Json).Bool(route, "dry_run") {
        Quit ..Fail("409 Conflict", "dry_run_unsupported", "The receiver's capability profile reports no dry run (or could not be read), so a preview cannot be made without writing; nothing was sent")
    }
    Set op = {}
    Set op."operation_key" = case.OperationKey, op."encounter_id" = case.EncounterId
    Set op."patient_id" = case.PatientId, op."patient_id_authority" = case.PatientIdAuthority
    Set op."event" = case.Event
    If case.Ward '= "" { Set op."ward" = case.Ward } Else { Do op.%Set("ward", "", "null") }
    Set op."event_time" = case.EventTime, op."source_system" = case.SourceSystem, op."source_message_id" = case.SourceMessageId
    Set w = ##class(Shutter.Msg.WardOperation).FromOperation(op)
    Set w.Purpose = "rehearsal", w.DryRun = 1, w.CaseId = case.CaseId
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .svc)
    If $$$ISERR(sc) || '$ISOBJECT($GET(svc)) Quit ..Fail("503 Service Unavailable", "no_production", "The production's API service is not running: " _ $SYSTEM.Status.GetErrorText(sc))
    Set svc.Target = $SELECT(case.Receiver '= "": case.Receiver, 1: $PARAMETER("Shutter.Production", "RECEIVER"))
    Set sc = svc.ProcessInput(w, .result)
    If $$$ISERR(sc) || '$ISOBJECT($GET(result)) Quit ..Fail("502 Bad Gateway", "ward_error", $SYSTEM.Status.GetErrorText(sc))
    Set resp = result.ResponseObject()
    Set applied = result.IsInEffect()
    Set rolledBack = (result.Outcome = "would_apply") || (result.Outcome = "would_not_apply")
    Set o = {}
    Do o.%Set("wouldApply", result.Outcome = "would_apply", "boolean")
    Set o.outcome = result.Outcome, o.reason = result.ReasonCode
    Set o.encounterAfter = resp.%Get("encounter_after")
    // What the dry run was checked against; a preview is conditional on nothing, so its expected version is null.
    Set checked = {}
    If result.EncounterVersion '= "" { Set checked.version = result.EncounterVersion } Else { Do checked.%Set("version", "", "null") }
    If result.Epoch '= "" { Set checked.epoch = result.Epoch } Else { Do checked.%Set("epoch", "", "null") }
    Set o.checkedAgainst = checked
    Do o.%Set("expectedVersion", "", "null")
    Do o.%Set("applied", applied, "boolean")
    Set against = $SELECT(result.EncounterVersion '= "": " at version " _ result.EncounterVersion, 1: "") _ $SELECT(result.Epoch '= "": " (epoch " _ result.Epoch _ ")", 1: "")
    If applied {
        // The receiver wrote the preview: it does not honour dry_run. The effect is on the case's record as an execution.
        Set o.note = "The receiver applied the preview (HTTP " _ result.HttpStatus _ "): it does not honour dry_run and the operation is now in effect"
        Do ##class(Ens.Util.Log).LogAlert($CLASSNAME(), "CasePreview", "Receiver " _ svc.Target _ " applied a blind-resend preview of " _ case.OperationKey _ " for " _ case.CaseId _ ": it does not honour dry_run")
        Do case.Note("execution", "The receiver applied the blind-resend preview requested by " _ ..User() _ " (HTTP " _ result.HttpStatus _ "): it does not honour dry_run and the operation is now in effect" _ against, ..User())
        Set sc = ..PreviewWrote(case, result, ..User())
        If $$$ISERR(sc) Do ##class(Ens.Util.Log).LogError($CLASSNAME(), "CasePreview", "Could not stop " _ case.CaseId _ " after the preview's write: " _ $SYSTEM.Status.GetErrorText(sc))
        Set o.state = case.State
    } Else {
        Set o.note = $SELECT(rolledBack: "What a blind resend with no expected version would do at the downstream system now" _ against _ "; the dry run was rolled back and nothing was written", 1: "The downstream system did not answer the dry run as one (" _ result.Outcome _ $SELECT(result.Error '= "": ", " _ result.Error, 1: "") _ "); nothing is known to have been written")
        Do case.Note("note", "Blind-resend preview requested by " _ ..User() _ ": " _ result.Outcome _ $SELECT(result.ReasonCode '= "": " (" _ result.ReasonCode _ ")", 1: "") _ against, ..User())
    }
    Quit ..Json(o)
}

/// A preview the receiver applied: a write that no plan, gate or person released. It goes on the record as an attempt, and the case
/// stops for a person, since the operation is in effect whatever the case was about to do.
ClassMethod PreviewWrote(case As Shutter.Store.Case, result As Shutter.Msg.WardResult, who As %String) As %Status
{
    Set sc = ##class(Shutter.Store.ExecutionAttempt).Create(case, "", "", "", result.HttpStatus, result.Outcome, result.ResponseObject(), "written by the receiver during a blind-resend preview", .attempt)
    Quit:$$$ISERR(sc) sc
    Do case.%Reload()
    Set case.Headline = "Blocked: the receiver wrote during a rehearsal, with no release"
    Quit case.Transition("blocked", "A write made during a rehearsal, with no release: the receiver applied the blind-resend preview " _ who _ " asked for (HTTP " _ result.HttpStatus _ "). It does not honour dry_run and the operation is in effect; a person must check it at the receiver", who, "attempt:" _ attempt.%Id())
}

ClassMethod CaseBlockedReason(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    If '$LISTFIND($LISTBUILD("blocked", "escalated"), case.State) Quit ..Fail("404 Not Found", "not_blocked", "The case is " _ case.State)
    Set id = case.%Id(), did = "", text = ""
    &sql(SELECT TOP 1 Text INTO :text FROM Shutter_Store.CaseEvent WHERE "Case" = :id AND ToState IN ('blocked','escalated') ORDER BY Seq DESC)
    Set failing = [], code = ""
    // What stopped the case after the gate had passed it says so itself: a failing gate decision from an earlier round is not why.
    If '..StoppedAfterTheGate(text) {
        &sql(SELECT TOP 1 ID INTO :did FROM Shutter_Store.GateDecision WHERE "Case" = :id AND Outcome <> 'pass' ORDER BY ID DESC)
        If (SQLCODE = 0) && (did '= "") {
            Set d = ##class(Shutter.Store.GateDecision).%OpenId(did)
            Set checks = ##class(Shutter.Util.Json).Parse(d.ChecksJSON, .psc)
            If $ISOBJECT(checks) {
                Set iter = checks.%GetIterator()
                While iter.%GetNext(.i, .c) { If c.result '= "pass" { Do failing.%Push(c) If code = "" Set code = c."reason_code" } }
            }
        }
    }
    If code = "" Set code = ..ReasonFromEvent(text, case.State)
    Set o = {}
    Set o.code = code
    Set r = ##class(Shutter.Store.BlockReason).ForCase(code, case)
    If $ISOBJECT(r) { Set o.catalogue = ..Project(r) } Else { Do o.%Set("catalogue", "", "null") }
    Set o.failingChecks = failing
    Set o.state = case.State, o.headline = case.Headline
    Quit ..Json(o)
}

/// What to check at the receiver on a stopped case (CONTRACTS 5.2): no model, no receiver call and no write.
ClassMethod CaseReceiverCheck(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    If '$LISTFIND($LISTBUILD("blocked", "escalated", "failed"), case.State) Quit ..Fail("404 Not Found", "not_stopped", "The case is " _ case.State)
    Quit ..Json(##class(Shutter.Util.ReceiverCheck).ForCase(case))
}

/// A write whose answer was lost (Verify.Judge: not committed, or unknown after the last read), a rehearsal nobody answered,
/// or a case no board could answer, which never reached the gate this round.
ClassMethod StoppedAfterTheGate(text As %String) As %Boolean
{
    Quit (text [ "during a rehearsal") || (text [ "Not committed:") || (text [ "Not verified (unknown)") || (text [ "outcome of the resend is unknown") || (text [ "no usable answer") || (text [ "Error from the write call") || (text [ "no board member could answer") || (..FHIRCode(text) '= "")
}

/// The reason code a stop of a FHIR case's flow closes its text with, or "" (Shutter.FHIR.Flow: a stop that no failing
/// row of the gate explains ends with its code in brackets, and only an escalated plan's is then followed by the gate's
/// note). A code quoted anywhere else in a text is not the case's reason, and a rejection's words are the approver's.
ClassMethod FHIRCode(text As %String) As %String
{
    If $EXTRACT(text, 1, 12) = "Rejected by " Quit ""
    Set note = $FIND(text, ") (the gate noted: ")
    If note Set text = $EXTRACT(text, 1, note - $LENGTH(" (the gate noted: ") - 1)
    If $EXTRACT(text, *) '= ")" Quit ""
    Set code = $PIECE($EXTRACT(text, 1, * - 1), "(", *)
    Quit $SELECT(code ? 1"FHIR_"1.(1U,1"_",1N): code, 1: "")
}

/// The reason code of a stopped case no failing gate check names, from the words of the event that stopped it. A rehearsal
/// that got no usable answer showed nothing about the action, so it is no refusal, whatever the word rehearsal suggests.
ClassMethod ReasonFromEvent(text As %String, state As %String) As %String
{
    Quit $SELECT(..FHIRCode(text) '= "": ..FHIRCode(text), text [ "during a rehearsal": "WRITE_NOT_RELEASED", text [ "FURTHER_MOVEMENT": "FURTHER_MOVEMENT", text [ "no board member could answer": "NO_BOARD_ANSWER", text [ "Error from the write call": "WRITE_OUTCOME_UNKNOWN", text [ "Rejected by": "REJECTED_BY_APPROVER", text [ "no usable answer": "BLOCKED", text [ "rehearsal": "REHEARSAL_WOULD_NOT_APPLY", text [ "refused": "DISPATCH_REFUSED", text [ "Not committed:": "WRITE_NOT_COMMITTED", (text [ "Not verified (unknown)") || (text [ "outcome of the resend is unknown"): "WRITE_OUTCOME_UNKNOWN", text [ "person": "ESCALATED", state = "escalated": "ESCALATED", 1: "BLOCKED")
}

// ---- library, settings, costs ----

/// Reopen a blocked, escalated or failed case: a fresh instance collects fresh evidence and plans again.
// ---- escalations to the people who correct systems by hand (T29, S13) ----

/// The case's escalation drafts and sent emails, oldest first.
ClassMethod CaseEscalations(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Quit ..Json(##class(Shutter.Store.Escalation).ForCase(case))
}

/// A draft email for a team, built from the stored case without a model; a person edits and sends it.
ClassMethod CaseEscalationCreate(caseId As %String) As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) Set body = {}
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    If 'case.IsClosed() || (case.State = "resolved") Quit ..Fail("409 Conflict", "wrong_state", "The case is " _ case.State _ "; only a blocked, escalated or failed case is escalated by email")
    Set sc = ##class(Shutter.Store.Escalation).Draft(case, $EXTRACT(##class(Shutter.Util.Json).Str(body, "teamId"), 1, 64), ..User(), .esc)
    If $$$ISERR(sc) Quit ..Fail("500 Internal Server Error", "draft_failed", $SYSTEM.Status.GetErrorText(sc))
    Set text = esc.ToObject().%ToJSON()
    Do ..Remember(bodyText, "201 Created", text)
    Set %response.Status = "201 Created"
    Set %response.ContentType = "application/json"
    Write text
    Quit $$$OK
}

/// Edit a draft (or a failed email): subject, body, to and cc; the body's digest moves with it.
ClassMethod CaseEscalationPatch(caseId As %String, seq As %String) As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set esc = ##class(Shutter.Store.Escalation).BySeq(case, +seq)
    If '$ISOBJECT(esc) Quit ..Fail("404 Not Found", "not_found", "The case has no escalation " _ seq)
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || $$$ISERR(psc) Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object with subject, body, to and cc")
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    // An escalation is edited only while its case still stands with the team (blocked, escalated or failed): after a
    // hand close or a reopening nothing more is written for the team to act on.
    If '$LISTFIND($LISTBUILD("blocked", "escalated", "failed"), case.State) Quit ..Fail("409 Conflict", "wrong_state", "The case is " _ case.State _ "; an escalation is edited only while the case is blocked, escalated or failed")
    Set json = "Shutter.Util.Json"
    For field = "subject", "body", "to", "cc" {
        If body.%IsDefined(field) && (body.%GetTypeOf(field) '= "string") Return ..Fail("400 Bad Request", "bad_request", "subject, body, to and cc must be strings")
    }
    Set subject = $SELECT(body.%IsDefined("subject"): $CLASSMETHOD(json, "Str", body, "subject"), 1: esc.Subject)
    Set text = $SELECT(body.%IsDefined("body"): $CLASSMETHOD(json, "Str", body, "body"), 1: esc.Body)
    Set to = $SELECT(body.%IsDefined("to"): $CLASSMETHOD(json, "Str", body, "to"), 1: esc.ToAddr)
    Set cc = $SELECT(body.%IsDefined("cc"): $CLASSMETHOD(json, "Str", body, "cc"), 1: esc.CcAddr)
    // The email as it would stand: the subject carries no line break, and the addresses a person types are bare
    // addresses inside the site's allowed domains (CONTRACTS 10).
    Set problem = ##class(Shutter.Store.Escalation).Problem(subject, to, cc, .field)
    If problem '= "" Quit ..EscalationRefused(field, problem)
    Set sc = esc.Edit(subject, text, to, cc, ..User())
    If $$$ISERR(sc) {
        Set why = $SYSTEM.Status.GetErrorText(sc)
        Set field = $SELECT($EXTRACT(why, 1, 9) = "subject: ": "subject", $EXTRACT(why, 1, 4) = "to: ": "to", $EXTRACT(why, 1, 4) = "cc: ": "cc", 1: "")
        If field '= "" Quit ..EscalationRefused(field, $PIECE(why, ": ", 2, *))
        If $ZCONVERT(why, "U") [ "MAXLEN" Quit ..Fail("400 Bad Request", "bad_request", "too long: the subject at most 500 characters, to and cc at most 2000")
        Quit ..Fail("409 Conflict", "wrong_state", why)
    }
    Set text = esc.ToObject().%ToJSON()
    Do ..Remember(bodyText, "200 OK", text)
    Set %response.ContentType = "application/json"
    Write text
    Quit $$$OK
}

/// The 422 of an escalation's subject or address the rules refuse (CONTRACTS 10): subject_not_allowed for the subject,
/// address_not_allowed for to and cc, the field named.
ClassMethod EscalationRefused(field As %String, problem As %String) As %Status [ Private ]
{
    Set extra = {} Set extra.field = field
    If field = "subject" Quit ..Fail("422 Unprocessable Entity", "subject_not_allowed", "The subject must not contain line breaks or control characters", extra)
    Quit ..Fail("422 Unprocessable Entity", "address_not_allowed", "The " _ field _ " address is not allowed: " _ problem, extra)
}

/// The 503 of a send no operation took: the escalation reads failed, so it can be sent again, and never stays queued. "Not
/// sent" leads its result, as for any email held before it left.
ClassMethod EscalationNotQueued(esc As Shutter.Store.Escalation, code As %String, why As %String) As %Status [ Private ]
{
    Set sc = esc.MarkFailed("Not sent: " _ why)
    If $$$ISERR(sc) Do ##class(Ens.Util.Log).LogWarning($CLASSNAME(), "CaseEscalationSend", "Escalation " _ esc.Seq _ " could not be marked failed: " _ $SYSTEM.Status.GetErrorText(sc))
    Quit ..Fail("503 Service Unavailable", code, why)
}

/// Send a draft: the body's digest must be the one the person read; the mail goes through the Escalation Mail
/// operation (the site's mail server, or an .eml file when none is set), and the answer is the queued escalation.
ClassMethod CaseEscalationSend(caseId As %String, seq As %String) As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set esc = ##class(Shutter.Store.Escalation).BySeq(case, +seq)
    If '$ISOBJECT(esc) Quit ..Fail("404 Not Found", "not_found", "The case has no escalation " _ seq)
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) Set body = {}
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    // Sent only while the case still stands with the team: a case closed by hand or reopened takes no more email.
    If '$LISTFIND($LISTBUILD("blocked", "escalated", "failed"), case.State) Quit ..Fail("409 Conflict", "wrong_state", "The case is " _ case.State _ "; an escalation is sent only while the case is blocked, escalated or failed")
    Set digest = ##class(Shutter.Util.Json).Str(body, "bodyDigest")
    If digest = "" Quit ..Fail("400 Bad Request", "bad_request", "bodyDigest is required: the digest of the body as read")
    If esc.ToAddr = "" Quit ..Fail("409 Conflict", "no_recipient", "The escalation has no recipient; edit it with a team mailbox first")
    // Checked again at the send: the allowed domains may have changed since the draft was edited.
    Set problem = esc.Check(.field)
    If problem '= "" Quit ..EscalationRefused(field, problem)
    Set sc = esc.Queue(digest, ..User())
    If $$$ISERR(sc) {
        Set why = $SYSTEM.Status.GetErrorText(sc)
        Set field = $SELECT($EXTRACT(why, 1, 9) = "subject: ": "subject", $EXTRACT(why, 1, 4) = "to: ": "to", $EXTRACT(why, 1, 4) = "cc: ": "cc", 1: "")
        If field '= "" Quit ..EscalationRefused(field, $PIECE(why, ": ", 2, *))
        Set extra = {} Set extra.bodyDigest = esc.BodyDigest, extra.state = esc.State
        Quit ..Fail("409 Conflict", $SELECT($ZCONVERT(why, "L") [ "digest": "body_changed", 1: "wrong_state"), why, extra)
    }
    Set msg = ##class(Shutter.Msg.EscalationSend).%New()
    Set msg.EscalationId = esc.%Id()
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    If $$$ISERR(sc) || '$ISOBJECT(service) Quit ..EscalationNotQueued(esc, "no_service", "The API service is not running: " _ $SYSTEM.Status.GetErrorText(sc))
    Set service.Target = "Escalation Mail", service.Async = 1
    Set sc = service.ProcessInput(msg)
    If $$$ISERR(sc) Quit ..EscalationNotQueued(esc, "not_queued", "The email could not be queued: " _ $SYSTEM.Status.GetErrorText(sc))
    Set text = esc.ToObject().%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", text)
    Set %response.Status = "202 Accepted"
    Set %response.ContentType = "application/json"
    Write text
    Quit $$$OK
}

/// Convene the board on a case (v1.34, the judges): the case is reopened as a reinvestigation is, and on the fresh
/// evidence the board convenes live whatever the site policy says; the earlier plan and approval stay as history. For
/// callers who may spend the model budget (Shutter_LiveAgents), on a blocked, escalated or failed case, within the day's
/// budget and the caller's share.
ClassMethod CaseBoard(caseId As %String) As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    If '$SYSTEM.Security.Check("Shutter_LiveAgents", "USE") Quit ..Fail("403 Forbidden", "forbidden", "Convening the board spends the model budget; it takes the live agents (a judge, an operator or an approver)")
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    // The body is optional here (a bare POST convenes), and %request.Content is a plain property when there is none.
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: "")
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    If 'case.IsClosed() || (case.State = "resolved") Quit ..Fail("409 Conflict", "wrong_state", "The case is " _ case.State _ "; the board convenes on a blocked, escalated or failed case" _ $SELECT(case.State = "awaiting_approval": " (approve or reject the plan first)", 1: ""))
    // The provider refusing the key (v1.37): a board would only fail, so it is refused here, before the budget.
    Set avail = ##class(Shutter.Util.LiveAgents).Availability(..User())
    If 'avail.available && (avail.reason = "provider_auth") {
        Set extra = {} Set extra.live = avail
        Quit ..Fail("409 Conflict", "live_unavailable", avail.detail, extra)
    }
    If '##class(Shutter.Util.Budget).AllowsFor(..User(), .budget) {
        Set extra = {}
        Set extra.budget = budget
        Quit ..Fail("409 Conflict", "budget_exhausted", ##class(Shutter.Util.Budget).Refusal(budget), extra)
    }
    Set msg = ##class(Shutter.Msg.Reinvestigate).%New()
    Set msg.CaseId = caseId, msg.RequestedBy = ..User(), msg.Reason = "the board convened by " _ ..User(), msg.ForceBoard = 1
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    If $$$ISERR(sc) || '$ISOBJECT(service) Quit ..Fail("503 Service Unavailable", "no_service", "The API service is not running: " _ $SYSTEM.Status.GetErrorText(sc))
    Set service.Target = "Case Workflow", service.Async = 1
    Set sc = service.ProcessInput(msg)
    If $$$ISERR(sc) Quit ..Fail("503 Service Unavailable", "not_queued", "The board could not be convened: " _ $SYSTEM.Status.GetErrorText(sc))
    Set reply = {}
    Set reply.caseId = caseId, reply.state = "evidence", reply.requestedBy = ..User()
    Set text = reply.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", text)
    Set %response.Status = "202 Accepted"
    Write text
    Quit $$$OK
}

ClassMethod CaseReinvestigate(caseId As %String) As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) Set body = {}
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    If 'case.IsClosed() || (case.State = "resolved") Quit ..Fail("409 Conflict", "wrong_state", "The case is " _ case.State _ "; only a blocked, escalated or failed case can be reopened")
    Quit ..Reopen(caseId, $EXTRACT(##class(Shutter.Util.Json).Str(body, "reason"), 1, 2000), bodyText)
}

/// Sends the case back through fresh evidence, and answers 202: a reinvestigation, or what follows a release.
ClassMethod Reopen(caseId As %String, reason As %String, bodyText As %String) As %Status [ Private ]
{
    Set msg = ##class(Shutter.Msg.Reinvestigate).%New()
    Set msg.CaseId = caseId, msg.RequestedBy = ..User(), msg.Reason = reason
    // Who may spend the model budget (v1.39): the reopened case's runs count against the requester's share, and without
    // the live agents, or while the provider refuses the key, they answer from recordings only (a board with none leaves
    // the case escalated for a person), as a question does (14). Before this every reopening ran live as "system", on nobody's share.
    Set liveAllowed = $SYSTEM.Security.Check("Shutter_LiveAgents", "USE")
    If liveAllowed {
        Set avail = ##class(Shutter.Util.LiveAgents).Availability(..User())
        If 'avail.available && (avail.reason = "provider_auth") Set liveAllowed = 0
    }
    Set msg.LiveAllowed = liveAllowed
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    If $$$ISERR(sc) || '$ISOBJECT(service) Quit ..Fail("503 Service Unavailable", "no_service", "The API service is not running: " _ $SYSTEM.Status.GetErrorText(sc))
    Set service.Target = "Case Workflow", service.Async = 1
    Set sc = service.ProcessInput(msg)
    If $$$ISERR(sc) Quit ..Fail("503 Service Unavailable", "not_queued", "The case could not be reopened: " _ $SYSTEM.Status.GetErrorText(sc))
    Set reply = {}
    Set reply.caseId = caseId, reply.state = "reopening", reply.requestedBy = ..User()
    Do reply.%Set("liveAgents", liveAllowed, "boolean")
    Set text = reply.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", text)
    Set %response.Status = "202 Accepted"
    Write text
    Quit $$$OK
}

/// What stops a case's write for further messages, read fresh, with the digest a release must name (CONTRACTS 6.5). Anyone
/// signed in may read it; a read costs a scan of the patient's messages, so the case page asks only on a stop of this kind.
ClassMethod CaseFurtherStop(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set util = "Shutter.Util.FurtherMessages", found = $CLASSMETHOD(util, "Find", case)
    Set o = {}, rows = []
    Set it = found.%Get("stops").%GetIterator()
    While it.%GetNext(, .item) { Do rows.%Push({"line": ($CLASSMETHOD(util, "Line", case, item)), "visit": ($CLASSMETHOD("Shutter.Util.Json", "Str", item, "visit_number"))}) }
    Set o.rows = rows, o.digest = $CLASSMETHOD(util, "RowsDigest", found), o.whyNot = $CLASSMETHOD(util, "NotReleasable", found)
    Do o.%Set("releasable", o.whyNot = "", "boolean")
    Set record = $SELECT(case.FurtherReleaseJSON '= "": ##class(Shutter.Util.Json).Parse(case.FurtherReleaseJSON, .psc), 1: "")
    If $ISOBJECT(record) {
        Do record.%Set("stands", $CLASSMETHOD(util, "Released", case, found), "boolean")
        Set o.release = record
    } Else {
        Do o.%Set("release", "", "null")
    }
    Quit ..Json(o)
}

/// A person releases one case's stop on another visit's movement (Shutter_Approve, X-Requested-With; body {digest, reason},
/// both required): the digest of the rows they read and why. A fresh read must give that digest; the case then goes through
/// fresh evidence, where the gate checks the same again, every other check runs, and a write waits for its approval.
ClassMethod CaseFurtherRelease(caseId As %String) As %Status
{
    If '..Allow("Shutter_Approve", 1) Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) Set body = {}
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    Set reason = $ZSTRIP(##class(Shutter.Util.Json).Str(body, "reason"), "<>WC"), digest = ##class(Shutter.Util.Json).Str(body, "digest")
    If reason = "" Quit ..Fail("400 Bad Request", "bad_request", "Say why it is safe to send", {"field": "reason"})
    If digest = "" Quit ..Fail("400 Bad Request", "bad_request", "Name the digest of the rows you read", {"field": "digest"})
    If case.State '= "blocked" Quit ..Fail("409 Conflict", "wrong_state", "The case is " _ case.State _ "; only a blocked case's stop can be released")
    If '##class(Shutter.Util.FurtherMessages).Release(case, digest, reason, ..User(), .code, .words) Quit ..Fail("409 Conflict", code, words)
    Quit ..Reopen(caseId, "the stop on further messages was released", bodyText)
}

/// Close a case the team handled by hand (T31, 2.6): an escalated, blocked or failed case resolves with disposition
/// handled_by_hand through the Case Workflow item, as a reopening runs through it, and its open approval task is
/// cancelled. Reinvestigate stays for a correction the receiver's state can prove. An operator closes it, unless the
/// site profile keeps the two-person rule (approvers.close_needs_approver), when only an approver does.
ClassMethod CaseClose(caseId As %String) As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    If ##class(Shutter.Store.SiteProfile).CloseNeedsApprover() && '$SYSTEM.Security.Check("Shutter_Approve", "USE") Quit ..Fail("403 Forbidden", "forbidden", "On this site closing a case by hand needs an approver (the site profile's approvers.close_needs_approver): ask an approver to mark it handled")
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || $$$ISERR(psc) Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object with reason")
    If $CLASSNAME(body) '= "%Library.DynamicObject" Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object with reason")
    Set reason = ""
    If $LISTFIND($LISTBUILD("string", "number"), body.%GetTypeOf("reason")) Set reason = $ZSTRIP($EXTRACT(##class(Shutter.Util.Json).Str(body, "reason"), 1, 2000), "<>W")
    If reason = "" Quit ..Fail("400 Bad Request", "bad_request", "reason is required: what the team did")
    Set typedIn = (body.%GetTypeOf("typedIn") = "boolean") && body.typedIn
    If typedIn && '$SYSTEM.Security.Check("Shutter_Approve", "USE") Quit ..Fail("403 Forbidden", "forbidden", "Recording that the data was typed in at the receiving system needs Shutter_Approve")
    Set expected = ##class(Shutter.Util.Json).Str(body, "expectedVersion")
    If (expected '= "") && (+expected '= case.Version) {
        Set extra = {} Set extra.currentVersion = case.Version
        Quit ..Fail("409 Conflict", "stale_version", "expectedVersion is not the case's version", extra)
    }
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    If '$LISTFIND($LISTBUILD("escalated", "blocked", "failed"), case.State) Quit ..Fail("409 Conflict", "wrong_state", "The case is " _ case.State _ "; only an escalated, blocked or failed case can be marked handled")
    // The tick "the data was typed in at the receiving system" (CONTRACTS 21.9): the ledger first, then the case.
    If typedIn {
        Set status = ##class(Shutter.Util.HandEntry).ForCase(case, reason, ..User(), .refused)
        If +status '= 200 Quit ..Fail(status, refused.error, refused.detail)
    }
    Set msg = ##class(Shutter.Msg.CaseClose).%New()
    Set msg.CaseId = caseId, msg.Reason = reason, msg.Actor = ..User()
    If expected '= "" Set msg.ExpectedVersion = +expected
    // A failure from here on leaves that record, and the answer says so.
    Set kept = $SELECT(typedIn: ". The record that the data was typed in was made and stays: close the case without the tick", 1: "")
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    If $$$ISERR(sc) || '$ISOBJECT(service) Quit ..Fail("503 Service Unavailable", "no_service", "The API service is not running: " _ $SYSTEM.Status.GetErrorText(sc) _ kept)
    Set service.Target = "Case Workflow", service.Async = 1
    Set sc = service.ProcessInput(msg)
    If $$$ISERR(sc) Quit ..Fail("503 Service Unavailable", "not_queued", "The case could not be closed: " _ $SYSTEM.Status.GetErrorText(sc) _ kept)
    Set reply = {}
    Set reply.caseId = caseId, reply.state = "closing", reply.requestedBy = ..User(), reply.reason = reason
    Set text = reply.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", text)
    Set %response.Status = "202 Accepted"
    Write text
    Quit $$$OK
}

/// Abandon a case the workflow left in a working state (CONTRACTS 5): an approver gives up a case whose instance
/// stopped moving (a restart in the middle of its work, an answer that never came), through the Case Workflow item as
/// a close runs through it, so it shows in the trace. Approver only, whatever the site profile says. Refused while the
/// case's workflow has a message in flight (409 busy, with what is in flight: Shutter.Store.Case.InFlight), so a case
/// that is merely waiting, on an approver among others, is not thrown away; a closed case is marked handled or
/// reopened instead (409 wrong_state).
ClassMethod CaseAbandon(caseId As %String) As %Status
{
    If '..Allow("Shutter_Approve", 1) Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || $$$ISERR(psc) Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object with reason")
    If $CLASSNAME(body) '= "%Library.DynamicObject" Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object with reason")
    Set reason = ""
    If $LISTFIND($LISTBUILD("string", "number"), body.%GetTypeOf("reason")) Set reason = $ZSTRIP($EXTRACT(##class(Shutter.Util.Json).Str(body, "reason"), 1, 2000), "<>W")
    If reason = "" Quit ..Fail("400 Bad Request", "bad_request", "reason is required: why the case is given up")
    Set expected = ##class(Shutter.Util.Json).Str(body, "expectedVersion")
    If (expected '= "") && (+expected '= case.Version) {
        Set extra = {} Set extra.currentVersion = case.Version
        Quit ..Fail("409 Conflict", "stale_version", "expectedVersion is not the case's version", extra)
    }
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    If case.IsClosed() Quit ..Fail("409 Conflict", "wrong_state", "The case is " _ case.State _ "; a closed case is marked handled (POST /cases/" _ caseId _ "/close) or reopened (POST /cases/" _ caseId _ "/reinvestigate), not abandoned")
    Set minutes = ##class(Shutter.Store.Case).AbandonAfterMinutes()
    Set inFlight = ##class(Shutter.Store.Case).InFlight(case, minutes, .newestAt, .deferred, .session)
    If inFlight > 0 {
        Set extra = {}
        Set extra.state = case.State, extra.inFlight = inFlight
        If newestAt '= "" { Set extra.newestAt = newestAt } Else { Do extra.%Set("newestAt", "", "null") }
        Do extra.%Set("deferred", ''deferred, "boolean")
        If deferred {
            Set detail = "The case waits for a person: an approval task is open, so reject the plan (POST /cases/" _ caseId _ "/approvals) instead of abandoning the case"
        } ElseIf session = "" {
            Set detail = "The case moved at " _ newestAt _ " and has no workflow session yet; a case counts as left behind once nothing has moved for " _ minutes _ " minutes"
        } Else {
            Set detail = "The case's workflow has " _ inFlight _ " message" _ $SELECT(inFlight = 1: "", 1: "s") _ " in flight (newest " _ newestAt _ "); a case counts as left behind once nothing has moved for " _ minutes _ " minutes"
        }
        Quit ..Fail("409 Conflict", "busy", detail, extra)
    }
    Set msg = ##class(Shutter.Msg.CaseAbandon).%New()
    Set msg.CaseId = caseId, msg.Reason = reason, msg.Actor = ..User()
    If expected '= "" Set msg.ExpectedVersion = +expected
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    If $$$ISERR(sc) || '$ISOBJECT(service) Quit ..Fail("503 Service Unavailable", "no_service", "The API service is not running: " _ $SYSTEM.Status.GetErrorText(sc))
    Set service.Target = "Case Workflow", service.Async = 1
    Set sc = service.ProcessInput(msg)
    If $$$ISERR(sc) Quit ..Fail("503 Service Unavailable", "not_queued", "The case could not be abandoned: " _ $SYSTEM.Status.GetErrorText(sc))
    Set reply = {}
    Set reply.caseId = caseId, reply.state = "abandoning", reply.requestedBy = ..User(), reply.reason = reason
    Set text = reply.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", text)
    Set %response.Status = "202 Accepted"
    Write text
    Quit $$$OK
}

/// Open a case for a delivery that failed in another production (CONTRACTS 11): the forwarder in the watched
/// production posts the HL7 message's text with where it came from, the receiver and how the delivery failed. The
/// intake goes through the API service to the Case Intake item synchronously, so the answer carries the case id.
/// Shutter_Intake, the X-Requested-With header and an optional Idempotency-Key; 202 {caseId, state, opened}; 400
/// bad_request naming the field when the body is not a JSON object, message is missing or is not an HL7 message, or
/// failure.kind is not one of the five kinds.
ClassMethod Intake() As %Status
{
    If '..Allow("Shutter_Intake", 1) Quit $$$OK
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    // A bound on the raw body (v1.35): an HL7 message with its envelope is far under 2 MB, and a forwarder gone wrong should not fill the store.
    If $LENGTH(bodyText) > 2097152 Quit ..Fail("413 Payload Too Large", "too_large", "The intake body is over 2 MB; an HL7 message and its envelope are far smaller")
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || $$$ISERR(psc) Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object with message, failure, source and receiver")
    If $CLASSNAME(body) '= "%Library.DynamicObject" Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object with message, failure, source and receiver")
    If ##class(Shutter.API.DocumentIntake).Takes(body) Quit ##class(Shutter.API.DocumentIntake).Post(body, bodyText)
    Set message = ""
    If body.%GetTypeOf("message") = "string" Set message = body.%Get("message")
    If $ZSTRIP(message, "<>WC") = "" Quit ..Fail("400 Bad Request", "bad_request", "message is required: the HL7 message's text, segments separated by carriage returns")
    If $EXTRACT($ZSTRIP(message, "<WC"), 1, 3) '= "MSH" Quit ..Fail("400 Bad Request", "bad_request", "message must be an HL7 message: it does not start with MSH")
    If body.%GetTypeOf("failure") '= "object" Quit ..Fail("400 Bad Request", "bad_request", "failure is required: an object with kind")
    Set failure = body.failure
    Set kind = ##class(Shutter.Util.Json).Str(failure, "kind")
    If '$LISTFIND($LISTBUILD("delivery_failed", "rejected", "uncertain_outcome", "unmappable", "unreadable"), kind) Quit ..Fail("400 Bad Request", "bad_request", "failure.kind must be delivery_failed, rejected, uncertain_outcome, unmappable or unreadable")
    Set mode = ##class(Shutter.Util.Json).Str(body, "mode")
    If (mode '= "") && '$LISTFIND($LISTBUILD("board", "single", "rules", "policy"), mode) Quit ..Fail("400 Bad Request", "bad_request", "mode must be board, single, rules or policy")
    Set source = $SELECT(body.%GetTypeOf("source") = "object": body.source, 1: {})
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    Set msg = ##class(Shutter.Msg.ExternalIntake).%New()
    Set msg.SourceNamespace = $EXTRACT(##class(Shutter.Util.Json).Str(source, "namespace"), 1, 64)
    Set msg.SourceProduction = $EXTRACT(##class(Shutter.Util.Json).Str(source, "production"), 1, 128)
    Set msg.SourceRoute = $EXTRACT(##class(Shutter.Util.Json).Str(source, "route"), 1, 128)
    Set msg.OriginHeaderId = $EXTRACT(##class(Shutter.Util.Json).Str(source, "header_id"), 1, 40)
    Set msg.Receiver = $EXTRACT(##class(Shutter.Util.Json).Str(body, "receiver"), 1, 128)
    Set msg.FailureKind = kind
    Set msg.FailureText = $EXTRACT(##class(Shutter.Util.Json).Str(failure, "text"), 1, 2000)
    Set msg.FailureOutcome = $EXTRACT(##class(Shutter.Util.Json).Str(failure, "outcome"), 1, 32)
    Set msg.FailureReasonCode = $EXTRACT(##class(Shutter.Util.Json).Str(failure, "reason_code"), 1, 100)
    Set status = ##class(Shutter.Util.Json).Str(failure, "http_status")
    If +status > 0 Set msg.FailureHttpStatus = +status
    Set msg.MessageText = message
    Set msg.SchemaCategory = $EXTRACT(##class(Shutter.Util.Json).Str(body, "schema_category", "2.5.1"), 1, 32)
    Set msg.Mode = mode
    Set msg.SignedInUser = $USERNAME
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    If $$$ISERR(sc) || '$ISOBJECT($GET(service)) Quit ..Fail("503 Service Unavailable", "no_service", "The API service is not running: " _ $SYSTEM.Status.GetErrorText(sc))
    Set service.Target = "Case Intake", service.Async = 0
    Set sc = service.ProcessInput(msg, .started)
    If $$$ISERR(sc) Quit ..Fail("503 Service Unavailable", "not_queued", "The case could not be opened: " _ $SYSTEM.Status.GetErrorText(sc))
    If '$ISOBJECT($GET(started)) || 'started.%IsA("Shutter.Msg.CaseStarted") Quit ..Fail("503 Service Unavailable", "not_queued", "The case intake did not answer")
    Set reply = {}
    Set reply.caseId = started.CaseId, reply.state = started.State
    Do reply.%Set("opened", ''started.Opened, "boolean")
    // Shutter's own resend (v1.53): no case opened, the earlier case named when there is one.
    If started.OwnResend Do reply.%Set("ownResend", 1, "boolean")
    Set text = reply.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", text)
    Set %response.Status = "202 Accepted"
    Write text
    Quit $$$OK
}

ClassMethod Library() As %Status
{
    If '..Allow() Quit $$$OK
    Quit ..Json(..Rows("Shutter.Store.BoardMember", "SELECT ID FROM Shutter_Store.BoardMember ORDER BY Sort, Code"))
}

/// Change which agents sit on the board: by an approver, as the site profile is saved.
ClassMethod LibraryPatch(code As %String) As %Status
{
    If '..Allow("Shutter_Configure", 1) Quit $$$OK
    Set m = ##class(Shutter.Store.BoardMember).ByCode(code)
    If '$ISOBJECT(m) Quit ..Fail("404 Not Found", "not_found", "No library member " _ code)
    Set body = ..Body()
    Set iter = body.%GetIterator()
    Set bad = ""
    While iter.%GetNext(.key, .value) {
        If key = "enabled" { Set m.Enabled = ''value }
        ElseIf key = "inDefaultBoard" { Set m.InDefaultBoard = ''value }
        ElseIf key = "sort" { Set m.Sort = +value }
        Else { Set bad = key Quit }
    }
    If bad '= "" Quit ..Fail("400 Bad Request", "bad_request", bad _ " is code-defined and cannot be changed here")
    Set sc = m.%Save()
    If $$$ISERR(sc) Quit ..Fail("500 Internal Server Error", "save_failed", $SYSTEM.Status.GetErrorText(sc))
    Quit ..Json(..Project(m))
}

/// The current site profile (CONTRACTS 6.4) with its version and who set it.
ClassMethod SiteProfileGet() As %Status
{
    If '..Allow() Quit $$$OK
    Set o = {}
    Set o.profile = ##class(Shutter.Store.SiteProfile).Current()
    Set row = ##class(Shutter.Store.SiteProfile).Row()
    Set o.version = $SELECT($ISOBJECT(row): row.Version, 1: 0)
    Set o.source = $SELECT($ISOBJECT(row): row.Source, 1: "defaults"), o.updatedAt = $SELECT($ISOBJECT(row): row.UpdatedAt, 1: ""), o.updatedBy = $SELECT($ISOBJECT(row): row.UpdatedBy, 1: "")
    Set o.catalogueEntries = ##class(Shutter.Catalogue.Entry).Count()
    Quit ..Json(o)
}

/// Replace the site profile: the questionnaire's answers, by an approver.
ClassMethod SiteProfilePut() As %Status
{
    If '..Allow("Shutter_Configure", 1) Quit $$$OK
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || $$$ISERR(psc) Quit ..Fail("400 Bad Request", "bad_request", "The body must be the profile as a JSON object")
    // An optional expectedVersion guards against overwriting a change someone else made meanwhile (last write
    // would otherwise win): the stored version must still be the one the caller read.
    Set expected = ##class(Shutter.Util.Json).Str(body, "expectedVersion")
    If body.%IsDefined("expectedVersion") Do body.%Remove("expectedVersion")
    // kindChangesRead: the ids of the site's own entries whose change by this save a person read (CONTRACTS 6.8, R19)
    Set read = []
    If body.%IsDefined("kindChangesRead") {
        Set read = body.%Get("kindChangesRead")
        Do body.%Remove("kindChangesRead")
        If '$ISOBJECT(read) || 'read.%IsA("%Library.DynamicArray") Quit ..Fail("400 Bad Request", "bad_request", "kindChangesRead must be a list of site entry ids")
    }
    Set problem = ##class(Shutter.Store.SiteProfile).Validate(body)
    If problem '= "" Quit ..Fail("400 Bad Request", "bad_request", "The profile is not valid (CONTRACTS 6.4): " _ problem)
    // A save of a profile that has moved since the caller read it is stale before anything else is said of it: R19's list
    // below is of what this save does to the profile in force, which the caller has not read. The store checks the
    // version again under its lock.
    Set inForce = ##class(Shutter.Store.SiteProfile).Current(), row = ##class(Shutter.Store.SiteProfile).Row()
    Set stored = $SELECT($ISOBJECT(row): +row.Version, 1: 0)
    Kill row
    If (expected '= "") && (+expected '= stored) {
        Set extra = {} Set extra.currentVersion = stored
        Quit ..Fail("409 Conflict", "stale_version", "expectedVersion is not the stored profile's version", extra)
    }
    // A changed kind can take a receiver out of, or into, the pattern of one of the site's own entries that reads it, or
    // widen one: the save waits for a person to have read each such change (R19).
    Set kinds = ##class(Shutter.Catalogue.SiteEntry).KindChanges(inForce, body)
    Set refused = ##class(Shutter.Catalogue.SiteEntry).KindChangeRefusal(kinds, read)
    If refused '= "" {
        Set extra = {}
        Set extra.kindChanges = kinds
        Quit ..Fail("409 Conflict", "kind_change_unread", refused, extra)
    }
    // The store checks the version under its own lock, so the check and the write are one step.
    Set sc = ##class(Shutter.Store.SiteProfile).Store(body.%ToJSON(), "api", $USERNAME, expected, .current)
    If $$$ISERR(sc) && ($SYSTEM.Status.GetErrorText(sc) [ "stale_version") {
        Set extra = {} Set extra.currentVersion = +current
        Quit ..Fail("409 Conflict", "stale_version", "expectedVersion is not the stored profile's version", extra)
    }
    If $$$ISERR(sc) Quit ..Fail("500 Internal Server Error", "store_failed", $SYSTEM.Status.GetErrorText(sc))
    Quit ..SiteProfileGet()
}

/// Every version of the profile, newest first, with who stored it.
ClassMethod SiteProfileHistory() As %Status
{
    If '..Allow() Quit $$$OK
    Set limit = +$GET(%request.Data("limit", 1), 50)
    If limit < 1 Set limit = 50
    If limit > 500 Set limit = 500
    Quit ..Json(##class(Shutter.Store.SiteProfileVersion).History(limit))
}

// ---- the catalogue and the site's own entries (CONTRACTS 6.8) ----

/// Each route checks the caller here and hands the work to Shutter.API.SiteEntries. Reading needs Shutter_Operate; a
/// draft, a proof and a proposal need Shutter_Configure; an approval needs Shutter_Approve and, on a demo instance,
/// Shutter_Configure too; a suspension needs both.
ClassMethod Catalogue() As %Status
{
    If '..Allow() Quit $$$OK
    Quit ##class(Shutter.API.SiteEntries).Catalogue()
}

ClassMethod SiteEntries() As %Status
{
    If '..Allow() Quit $$$OK
    Quit ##class(Shutter.API.SiteEntries).List()
}

ClassMethod SiteEntryGet(id As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Quit ##class(Shutter.API.SiteEntries).Get(id)
}

ClassMethod SiteEntryValidate() As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Quit ##class(Shutter.API.SiteEntries).Validate()
}

/// The preview stores nothing, so it needs only what reading needs (R16: the public demo's roles run it).
ClassMethod SiteEntryPreview() As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Quit ##class(Shutter.API.SiteEntries).Preview()
}

ClassMethod SiteEntryCreate() As %Status
{
    If '..Allow("Shutter_Configure", 1) Quit $$$OK
    Quit ##class(Shutter.API.SiteEntries).Create()
}

ClassMethod SiteEntryChange(id As %String) As %Status
{
    If '..Allow("Shutter_Configure", 1) Quit $$$OK
    Quit ##class(Shutter.API.SiteEntries).Change(id)
}

ClassMethod SiteEntryProof(id As %String) As %Status
{
    If '..Allow("Shutter_Configure", 1) Quit $$$OK
    Quit ##class(Shutter.API.SiteEntries).Proof(id)
}

ClassMethod SiteEntryPropose(id As %String) As %Status
{
    If '..Allow("Shutter_Configure", 1) Quit $$$OK
    Quit ##class(Shutter.API.SiteEntries).Propose(id)
}

/// The public demo's roles approve plans, so they hold Shutter_Approve; of the site's entries they change nothing
/// (R16), so on a demo instance an approval needs Shutter_Configure as well (Shutter.API.SiteEntries.Approve).
ClassMethod SiteEntryApprove(id As %String) As %Status
{
    If '..Allow("Shutter_Approve", 1) Quit $$$OK
    Quit ##class(Shutter.API.SiteEntries).Approve(id)
}

/// One person holding Shutter_Approve and Shutter_Configure (R12): the second is checked in Shutter.API.SiteEntries.Suspend.
ClassMethod SiteEntrySuspend(id As %String) As %Status
{
    If '..Allow("Shutter_Approve", 1) Quit $$$OK
    Quit ##class(Shutter.API.SiteEntries).Suspend(id)
}

// ---- the exact index (CONTRACTS 8) ----

/// Where the indexer's walk stands: rows, high-water mark, the newest header, the last pass.
ClassMethod IndexStatus() As %Status
{
    If '..Allow() Quit $$$OK
    Set o = ##class(Shutter.Index.Indexer).Status()
    // The Case Releaser (8.1, v1.35), the host that took the releases over from the index adapter.
    Try { Set o.releases = ##class(Shutter.Operation.Releaser).Status() } Catch ex { Set o.releases = {"error": (ex.DisplayString())} }
    Quit ..Json(o)
}

/// The indexed messages for a visit number (?encounter=), a patient (?patient=) or an operation key (?key=), newest
/// event last; at most 500.
ClassMethod IndexMessages() As %Status
{
    If '..Allow() Quit $$$OK
    Set encounter = $GET(%request.Data("encounter", 1)), patient = $GET(%request.Data("patient", 1)), key = $GET(%request.Data("key", 1))
    If (encounter = "") && (patient = "") && (key = "") Quit ..Fail("400 Bad Request", "bad_request", "Give encounter, patient or key")
    Set where = "", args = 0
    If encounter '= "" Set where = where _ " AND VisitNumber = ?", args = args + 1, args(args) = encounter
    If patient '= "" Set where = where _ " AND PatientId = ?", args = args + 1, args(args) = patient
    If key '= "" Set where = where _ " AND OperationKey = ?", args = args + 1, args(args) = key
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 500 ID FROM Shutter_Index.Message WHERE 1=1" _ where _ " ORDER BY EventTime, ID", args...)
    Set items = []
    While rs.%Next() {
        Set r = ##class(Shutter.Index.Message).%OpenId(rs.%Get("ID"))
        Continue:'$ISOBJECT(r)
        Do items.%Push(r.ToObject())
    }
    Set out = {}
    Set out.items = items, out.total = items.%Size()
    Quit ..Json(out)
}

// ---- incidents (CONTRACTS 7.5) ----

ClassMethod IncidentOr404(id As %String) As Shutter.Store.Incident
{
    Set inc = ##class(Shutter.Store.Incident).ByIncidentId(id)
    If '$ISOBJECT(inc) Do ..Fail("404 Not Found", "not_found", "No incident " _ id)
    Quit inc
}

ClassMethod IncidentSummary(inc As Shutter.Store.Incident) As %DynamicObject
{
    Set o = ..Project(inc)
    Set o.progress = inc.Progress()
    Quit o
}

/// The incidents, newest first: id, receiver, state, times, the plan's digest, and the chains counted by kind and state.
ClassMethod Incidents() As %Status
{
    If '..Allow() Quit $$$OK
    Set state = $GET(%request.Data("state", 1))
    Set limit = +$GET(%request.Data("limit", 1), 50)
    If limit < 1 Set limit = 50
    If limit > 500 Set limit = 500
    Set where = "", args = 0
    If state '= "" Set where = " AND State = ?", args = 1, args(1) = state
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.Incident WHERE 1=1" _ where _ " ORDER BY ID DESC", args...)
    Set items = [], total = 0
    While rs.%Next() {
        Set total = total + 1
        Continue:(items.%Size() >= limit)
        Set inc = ##class(Shutter.Store.Incident).%OpenId(rs.%Get("ID"))
        Continue:'$ISOBJECT(inc)
        Do items.%Push(..IncidentSummary(inc))
    }
    Set out = {}
    Set out.items = items, out.total = total
    Quit ..Json(out)
}

/// One incident: the chains with their items, the plan, the approvals, the Workflow tasks, progress and links.
ClassMethod IncidentGet(id As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set inc = ..IncidentOr404(id)
    If '$ISOBJECT(inc) Quit $$$OK
    Set o = ..IncidentSummary(inc)
    Set o.chains = inc.Chains()
    Set plan = ##class(Shutter.Util.Json).Parse(inc.PlanJSON, .psc)
    If $ISOBJECT(plan) { Set o.plan = plan } Else { Do o.%Set("plan", "", "null") }
    Set o.approvals = inc.Approvals()
    Set tasks = ##class(Shutter.Util.Workflow).TasksFor(inc.IncidentId)
    Set iter = o.chains.%GetIterator()
    While iter.%GetNext(.i, .ch) {
        Continue:(ch.%Get("policy") '= "per_chain")
        Set more = ##class(Shutter.Util.Workflow).TasksFor(inc.IncidentId _ "/" _ ch.%Get("seq"))
        Set it2 = more.%GetIterator()
        While it2.%GetNext(.j, .t) { Do tasks.%Push(t) }
    }
    Set o.tasks = tasks
    Set links = {}
    Set links.workflowTrace = ..PortalPath() _ "EnsPortal.VisualTrace.zen?SESSIONID=" _ inc.WorkflowSessionId
    Set o.links = links
    Quit ..Json(o)
}

ClassMethod IncidentEvents(id As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set inc = ..IncidentOr404(id)
    If '$ISOBJECT(inc) Quit $$$OK
    Quit ..Json(inc.Events())
}

ClassMethod IncidentApprovals(id As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set inc = ..IncidentOr404(id)
    If '$ISOBJECT(inc) Quit $$$OK
    Quit ..Json(inc.Approvals())
}

/// Approve or reject the incident's policy chains under one approval: the body names the plan digest it binds.
ClassMethod IncidentApprove(id As %String) As %Status
{
    Quit ..IncidentDecide(id, "")
}

/// Approve or reject one chain released under its own approval (policy per_chain).
ClassMethod IncidentChainApprove(id As %String, seq As %String) As %Status
{
    Quit ..IncidentDecide(id, seq)
}

ClassMethod IncidentDecide(id As %String, seq As %String) As %Status
{
    If '..Allow("Shutter_Approve", 1) Quit $$$OK
    Set inc = ..IncidentOr404(id)
    If '$ISOBJECT(inc) Quit $$$OK
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) Set body = {}
    Set decision = $ZCONVERT(##class(Shutter.Util.Json).Str(body, "decision", ##class(Shutter.Util.Json).Str(body, "action")), "L")
    If '$LISTFIND($LISTBUILD("approve", "reject"), decision) Quit ..Fail("400 Bad Request", "bad_request", "decision must be approve or reject")
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    // The incident keeps releasing its automatic and board chains while a task is open, so its state is not the test:
    // a chain must be awaiting this approval.
    If inc.State = "closed" Quit ..Fail("409 Conflict", "wrong_state", "The incident is closed")
    If seq = "" {
        Set waiting = 0, iid = inc.%Id()
        &sql(SELECT COUNT(*) INTO :waiting FROM Shutter_Store.Chain WHERE Incident = :iid AND State = 'awaiting_approval' AND Policy = 'approval')
        If +waiting = 0 Quit ..Fail("409 Conflict", "wrong_state", "No chain of " _ id _ " awaits the incident's approval (the incident is " _ inc.State _ ")")
    }
    If seq '= "" {
        Set chain = inc.ChainAt(seq)
        If '$ISOBJECT(chain) Quit ..Fail("404 Not Found", "not_found", "No chain " _ seq _ " in " _ id)
        If (chain.State '= "awaiting_approval") || (chain.Policy '= "per_chain") Quit ..Fail("409 Conflict", "wrong_state", "Chain " _ seq _ " is " _ chain.State _ " under policy " _ chain.Policy _ ", not awaiting its own approval")
    }
    Set digest = ##class(Shutter.Util.Json).Str(body, "planDigest")
    If digest '= inc.PlanDigest {
        Set extra = {} Set extra.currentDigest = inc.PlanDigest
        Quit ..Fail("409 Conflict", "plan_changed", "planDigest is not the incident plan's digest", extra)
    }
    If decision = "approve" { Set refusal = ##class(Shutter.Util.RecoveryControl).IncidentApprovalRefusal(.refused) If refusal '= "" Quit ..Fail("409 Conflict", refused, refusal) }
    Set comment = ##class(Shutter.Util.Json).Str(body, "comment")
    // The decider is the signed-in user, never a name from the body; the task takes the digest the body named (CONTRACTS 5).
    Set result = ##class(Shutter.Util.Workflow).Decide(id _ $SELECT(seq '= "": "/" _ seq, 1: ""), $SELECT(decision = "reject": "Reject", 1: "Approve"), digest, comment)
    Set out = ##class(Shutter.Util.Json).Parse(result, .psc)
    If '$ISOBJECT(out) Set out = {"result": (result)}
    If out.%GetTypeOf("error") '= "unassigned" {
        If $LISTFIND($LISTBUILD("not_in_role", "forbidden"), ##class(Shutter.Util.Json).Str(out, "code")) Quit ..Fail("403 Forbidden", "forbidden", out.error)
        Quit ..DecisionRefused(out)
    }
    Set reply = {}
    Set reply.taskId = out."task_id", reply.decision = decision, reply.incidentId = id, reply.approver = out.user
    If seq '= "" Set reply.chainSeq = +seq
    Set text = reply.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", text)
    Set %response.Status = "202 Accepted"
    Write text
    Quit $$$OK
}

// ---- receiver outages (CONTRACTS 17) ----

/// The receivers' outages, newest first: state open (the default: not closed) or all, with the always-on reading of every
/// watched receiver.
ClassMethod Outages() As %Status
{
    If '..Allow() Quit $$$OK
    Set state = $GET(%request.Data("state", 1), "open")
    If '$LISTFIND($LISTBUILD("open", "all"), state) Quit ..Fail("400 Bad Request", "bad_request", "state must be open or all")
    Quit ..Json(##class(Shutter.API.Outages).List(state))
}

/// One outage, with its readings, lists, set, acts and the card's words.
ClassMethod OutageGet(id As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set row = ..OutageOr404(id)
    If '$ISOBJECT(row) Quit $$$OK
    Quit ..Json(##class(Shutter.API.Outages).One(row))
}

/// A person's act: { "act": "pause", "until" } or { "act": "close", "reason" }, as the row's acts list them. An approver's;
/// an operator reads and cannot act. The body is bounded before it is parsed; an Idempotency-Key replays the stored reply.
ClassMethod OutageAct(id As %String) As %Status
{
    If '..Allow("Shutter_Approve", 1) Quit $$$OK
    Set row = ..OutageOr404(id)
    If '$ISOBJECT(row) Quit $$$OK
    Set max = ##class(Shutter.API.Outages).#MAXBODY
    Set bodyText = ""
    If $ISOBJECT(%request.Content) {
        If %request.Content.Size > max Quit ..Fail("413 Payload Too Large", "too_large", "The body is longer than " _ max _ " characters")
        Set bodyText = %request.Content.Read(max + 1)
    } Else {
        Set bodyText = $GET(%request.Content)
    }
    If $LENGTH(bodyText) > max Quit ..Fail("413 Payload Too Large", "too_large", "The body is longer than " _ max _ " characters")
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || 'body.%IsA("%DynamicObject") Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object")
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    Set status = ##class(Shutter.API.Outages).Act(row, body, ..User(), .reply)
    Set text = reply.%ToJSON()
    If +status < 300 Do ..Remember(bodyText, status, text)
    Set %response.Status = status
    Set %response.ContentType = "application/json"
    Write text
    Quit $$$OK
}

/// A person's one approval of an offered set: { "digest", "version", "note" }, an approver's. The sender, Engine Resend, a
/// production job, sends the set; this records the approval and the run. Bounded and idempotent as the acts are.
ClassMethod OutageApprove(id As %String) As %Status
{
    If '..Allow("Shutter_Approve", 1) Quit $$$OK
    Set row = ..OutageOr404(id)
    If '$ISOBJECT(row) Quit $$$OK
    Set max = ##class(Shutter.API.Outages).#MAXBODY
    Set bodyText = ""
    If $ISOBJECT(%request.Content) {
        If %request.Content.Size > max Quit ..Fail("413 Payload Too Large", "too_large", "The body is longer than " _ max _ " characters")
        Set bodyText = %request.Content.Read(max + 1)
    } Else {
        Set bodyText = $GET(%request.Content)
    }
    If $LENGTH(bodyText) > max Quit ..Fail("413 Payload Too Large", "too_large", "The body is longer than " _ max _ " characters")
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || 'body.%IsA("%DynamicObject") Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object")
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    Set status = ##class(Shutter.API.Outages).Approve(row, body, ..User(), .reply)
    Set text = reply.%ToJSON()
    If +status < 300 Do ..Remember(bodyText, status, text)
    Set %response.Status = status
    Set %response.ContentType = "application/json"
    Write text
    Quit $$$OK
}

ClassMethod OutageOr404(id As %String) As Shutter.Store.Outage
{
    Set row = ""
    If id?1.N Set row = ##class(Shutter.Store.Outage).%OpenId(id)
    If '$ISOBJECT(row) Do ..Fail("404 Not Found", "not_found", "No outage " _ id)
    Quit row
}

/// GET /groups?state=open|all (CONTRACTS 21.4): the messages that share a problem, and what Group Watch is doing.
ClassMethod Groups() As %Status
{
    If '..Allow() Quit $$$OK
    Set state = $GET(%request.Data("state", 1), "open")
    If '$LISTFIND($LISTBUILD("open", "all"), state) Quit ..Fail("400 Bad Request", "bad_request", "state must be open or all")
    Quit ..Json(##class(Shutter.API.Groups).List(state))
}

/// GET /groups/:id?page=1: one group with a page of its messages and its events.
ClassMethod GroupGet(id As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set group = ..GroupOr404(id)
    If '$ISOBJECT(group) Quit $$$OK
    Set page = $GET(%request.Data("page", 1), 1)
    If (page '? 1.6N) || (page < 1) Quit ..Fail("400 Bad Request", "bad_request", "page must be a whole number from 1")
    Quit ..Json(##class(Shutter.API.Groups).Detail(group, +page))
}

/// POST /groups/:id/acts {act, version, reason}: a person's act, for a holder of Shutter_Approve as on an outage.
ClassMethod GroupAct(id As %String) As %Status
{
    If '..Allow("Shutter_Approve", 1) Quit $$$OK
    Set group = ..GroupOr404(id)
    If '$ISOBJECT(group) Quit $$$OK
    Set max = ##class(Shutter.API.Groups).#MAXBODY
    Set bodyText = ""
    If $ISOBJECT(%request.Content) {
        If %request.Content.Size > max Quit ..Fail("413 Payload Too Large", "too_large", "The body is longer than " _ max _ " characters")
        Set bodyText = %request.Content.Read(max + 1)
    } Else {
        Set bodyText = $GET(%request.Content)
    }
    If $LENGTH(bodyText) > max Quit ..Fail("413 Payload Too Large", "too_large", "The body is longer than " _ max _ " characters")
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || 'body.%IsA("%DynamicObject") Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object")
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    Set status = ##class(Shutter.API.Groups).Act(group, body, ..User(), .reply)
    Set text = reply.%ToJSON()
    If +status < 300 Do ..Remember(bodyText, status, text)
    Set %response.Status = status
    Set %response.ContentType = "application/json"
    Write text
    Quit $$$OK
}

/// GET /answers (CONTRACTS 21.6): what each receiver's application answered, for a receiver whose app_ack is measure or on.
ClassMethod Answers() As %Status
{
    If '..Allow() Quit $$$OK
    Quit ..Json(##class(Shutter.Util.AnswerIndex).Report())
}

/// The group with this row id, freshly read, or 404 and "".
ClassMethod GroupOr404(id As %String) As Shutter.Store.Group
{
    Set group = ""
    If id?1.15N Set group = ##class(Shutter.Store.Group).%OpenId(id)
    If $ISOBJECT(group) Do group.%Reload()
    If '$ISOBJECT(group) Do ..Fail("404 Not Found", "not_found", "No group " _ id)
    Quit group
}

/// "Break the feed" (CONTRACTS 4.4, v1.35): asks the live hospital for a storm. 202 with the storm's record (state
/// requested; the player picks it up within 5 s); 409 live_off, storm_in_progress or cooldown (Shutter.Setup.StormRefusal);
/// 503 no_service when no hospital namespace is recorded. An Idempotency-Key replays the reply.
ClassMethod LiveStorm() As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    Set hospital = $GET(^Shutter.Config("hospitalNamespace"))
    If hospital = "" Quit ..Fail("503 Service Unavailable", "no_service", "No live hospital: the hospital namespace is not recorded")
    // A press not yet picked up by the player counts as the storm in progress; else the player's record decides.
    Set pending = $GET(^Shutter.Live("storm", "request"))
    Set refusal = ##class(Shutter.Setup).StormRefusal(''$GET(^|hospital|Hospital.Config("live")), $SELECT(pending '= "": pending, 1: $GET(^|hospital|Hospital.Live("storm"))), ##class(Shutter.Setup).StormCooldownMinutes())
    If $ISOBJECT(refusal) {
        Set status = refusal.status, detail = refusal.%Get("detail")
        Do refusal.%Remove("status"), refusal.%Remove("detail")
        Quit ..Fail(status, refusal.error, detail, refusal)
    }
    Set n = $INCREMENT(^Shutter.Live("storm", "n"))
    Set out = {}
    Set out.stormId = "ST-" _ $TRANSLATE($JUSTIFY(n, 6), " ", "0"), out.state = "requested"
    Set out.startedAt = ##class(Shutter.Util.Time).NowUTC(), out.requestedBy = ..User()
    Set out.patients = 4, out.movements = 8, out.sent = 0
    Set out.receiverDownSeconds = ##class(Hospital.LivePlayer).#STORMDOWNSECONDS, out.pickupWithinSeconds = 5
    Set out.endsAt = ##class(Shutter.Util.Time).FromNow(##class(Hospital.LivePlayer).#STORMMINUTES * 60)
    Set out.cooldownUntil = ##class(Shutter.Util.Time).FromNow(##class(Shutter.Setup).StormCooldownMinutes() * 60)
    // The request waits here for the player (the API's users write nothing in the hospital's database); the player moves it
    // into its own record within one call.
    Set ^Shutter.Live("storm", "request") = out.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", out.%ToJSON())
    Quit ..Json(out, "202 Accepted")
}

ClassMethod Settings() As %Status
{
    If '..Allow() Quit $$$OK
    Set o = {}
    Set o.mode = $GET(^Shutter.Config("mode")), o.scenario = $GET(^Shutter.Config("scenario")), o.resetAt = $GET(^Shutter.Config("resetAt"))
    // The mode a watched production's failures run in (v1.38): policy unless the site set another.
    Set o.watchedMode = $GET(^Shutter.Config("watchedMode"), "policy")
    Do o.%Set("demo", ''$GET(^Shutter.Config("demo")), "boolean")
    // The live hospital's player (v1.34), for the app's banner: {enabled, every_minutes, scenarios, last_played, next}.
    Set o.live = ##class(Shutter.Setup).LiveStatus()
    // The day's model budget (v1.34): {dailyUsd, spentTodayUsd, exhausted, since, resetsAt, perUserUsd, spentByMeUsd,
    // shareExhausted}, the caller's own spend included.
    Set o.budget = ##class(Shutter.Util.Budget).StatusFor(..User())
    // Whether the live agents can run now (v1.37): the budget and the provider's answer to the key, for the web's notice.
    Do o.live.%Set("agents", ##class(Shutter.Util.LiveAgents).Availability(..User()))
    // The demo's budget note for the live banner (v1.37), when the build set one.
    Set note = ##class(Shutter.Util.Budget).DemoBudgetNote()
    If $ISOBJECT(note) Do o.live.%Set("budgetNote", note)
    // The hold for a schema not loaded (v1.34, "prevent failures"): the site's setting, and the held cases by category.
    Do o.%Set("preventFailures", ##class(Shutter.Store.SiteProfile).PreventFailures(), "boolean")
    Set o.heldMessages = ##class(Shutter.Util.Schemas).Held()
    // The API mimic's switch (CONTRACTS 4), read once for every item: while it is set, an item that resolves to live is
    // answered by the mimic, with no model, and the reply says so.
    Set mock = ##class(Shutter.Setup).MockConfig()
    Set items = []
    Set prod = ##class(Ens.Config.Production).%OpenId(##class(Shutter.Setup).ProductionName())
    If $ISOBJECT(prod) {
        For i = 1:1:prod.Items.Count() {
            Set item = prod.Items.GetAt(i)
            If item.ClassName '= "Shutter.Bridge.Operation.Agent" Continue
            Set a = {}
            Set a.name = item.Name
            Do a.%Set("enabled", ''item.Enabled, "boolean")
            For j = 1:1:item.Settings.Count() {
                Set st = item.Settings.GetAt(j)
                Set name = st.Name
                Do a.%Set($ZCONVERT($EXTRACT(name, 1), "L") _ $EXTRACT(name, 2, *), $SELECT(name = "Model": ##class(Shutter.Util.Secret).CleanModel(st.Value), 1: ##class(Shutter.Util.Secret).Clean(st.Value)))
            }
            Set a.effectiveMode = ##class(Shutter.Bridge.Operation.Agent).ResolveMode(##class(Shutter.Util.Json).Str(a, "mode", "auto"), mock)
            // Who answers a run that goes to a model: the mimic while its switch is set, else the item's provider
            // configuration (a name of fewer than three parts is under AI.LLM, as the runner reads it), else the
            // instance's. A replaying item has none.
            If (mock '= "") && (a.effectiveMode = "live") {
                Set a.answeredBy = "the API mimic"
            } ElseIf (a.effectiveMode = "live") || (a.effectiveMode = "record") {
                Set by = ##class(Shutter.Util.Json).Str(a, "providerConfig")
                If (by '= "") && (by '= "hidden") && ($LENGTH(by, ".") < 3) Set by = "AI.LLM." _ by
                If by = "" Set by = ##class(Shutter.Util.Secret).Clean($GET(^Shutter.Config("aihub", "provider")))
                If by '= "" Set a.answeredBy = by
            }
            Do items.%Push(a)
        }
    }
    Set o.agentItems = items
    Set o.agentMode = $GET(^Shutter.Config("aihub", "mode"), "auto")
    Do o.%Set("mock", mock '= "", "boolean")
    Set o.mockConfig = mock
    Set o.mockModel = $SELECT(mock '= "": $GET(^Shutter.Config("aihub", "mockModel")), 1: "")
    Do o.%Set("providerConfigured", ''##class(Shutter.Setup).ProviderConfigured(), "boolean")
    Set o.prices = ..Rows("Shutter.Store.ModelPrice", "SELECT ID FROM Shutter_Store.ModelPrice ORDER BY Model")
    Do o.%Set("aiHubPresent", ''##class(%Dictionary.CompiledClass).%ExistsId("%AI.Agent"), "boolean")
    Do o.%Set("liveRunnerPresent", ''##class(%Dictionary.CompiledClass).%ExistsId("Shutter.Bridge.Runner.AIHub"), "boolean")
    Quit ..Json(o)
}

ClassMethod Costs() As %Status
{
    If '..Allow() Quit $$$OK
    Set since = $GET(%request.Data("since", 1)), until = $GET(%request.Data("until", 1))
    Set where = "", args = 0
    If since '= "" Set where = where _ " AND StartedAt >= ?", args = args + 1, args(args) = since
    If until '= "" Set where = where _ " AND StartedAt <= ?", args = args + 1, args(args) = until
    Set o = {}
    // Live and record runs spend money; a replay copies a recording's tokens and spends nothing, so the
    // rows carry the mode and replays sit apart, with their recorded tokens and a cost of 0.
    Set byModel = []
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT %EXACT(Model) AS Model, %EXACT(Mode) AS Mode, COUNT(*) AS Runs, SUM(PromptTokens) AS P, SUM(CompletionTokens) AS C, SUM(CacheReadTokens) AS R, SUM(CostUSD) AS Cost FROM Shutter_Store.AgentRun WHERE 1=1" _ where _ " GROUP BY %EXACT(Model), %EXACT(Mode) ORDER BY %EXACT(Model), %EXACT(Mode)", args...)
    While rs.%Next() { Set r = {} Set r.model = rs.%Get("Model"), r.mode = rs.%Get("Mode"), r.runs = +rs.%Get("Runs"), r.promptTokens = +rs.%Get("P"), r.completionTokens = +rs.%Get("C"), r.cacheReadTokens = +rs.%Get("R"), r.costUsd = $SELECT(rs.%Get("Mode") = "replay": 0, 1: +rs.%Get("Cost")) Do byModel.%Push(r) }
    // A run the API mimic answered (model mock, tests/mock) is counted apart: no model was called, and it cost 0.
    Set totals = {}
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT SUM(CASE WHEN Mode = 'replay' THEN 0 ELSE CostUSD END) AS Spent, SUM(CASE WHEN Mode = 'replay' THEN 1 ELSE 0 END) AS Replays, SUM(CASE WHEN Mode <> 'replay' AND Model = 'mock' THEN 1 ELSE 0 END) AS Mock, SUM(CASE WHEN Mode = 'replay' OR Model = 'mock' THEN 0 ELSE 1 END) AS Live FROM Shutter_Store.AgentRun WHERE 1=1" _ where, args...)
    If rs.%Next() Set totals.spentUsd = +rs.%Get("Spent"), totals.liveRuns = +rs.%Get("Live"), totals.replayedRuns = +rs.%Get("Replays"), totals.mockRuns = +rs.%Get("Mock")
    Set o.totals = totals
    Set byDay = []
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT SUBSTRING(StartedAt,1,10) AS Day, COUNT(*) AS Runs, SUM(CASE WHEN Mode = 'replay' THEN 1 ELSE 0 END) AS Replays, SUM(CASE WHEN Mode = 'replay' THEN 0 ELSE CostUSD END) AS Cost FROM Shutter_Store.AgentRun WHERE 1=1" _ where _ " GROUP BY SUBSTRING(StartedAt,1,10) ORDER BY Day", args...)
    While rs.%Next() { Set r = {} Set r.day = rs.%Get("Day"), r.runs = +rs.%Get("Runs"), r.replayedRuns = +rs.%Get("Replays"), r.costUsd = +rs.%Get("Cost") Do byDay.%Push(r) }
    Set byCase = []
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT %EXACT(c.CaseId) AS CaseId, COUNT(*) AS Runs, SUM(CASE WHEN a.Mode = 'replay' THEN 1 ELSE 0 END) AS Replays, SUM(CASE WHEN a.Mode = 'replay' THEN 0 ELSE a.CostUSD END) AS Cost FROM Shutter_Store.AgentRun a JOIN Shutter_Store.""Case"" c ON a.""Case"" = c.ID WHERE 1=1" _ where _ " GROUP BY %EXACT(c.CaseId) ORDER BY %EXACT(c.CaseId) DESC", args...)
    While rs.%Next() { Set r = {} Set r.caseId = rs.%Get("CaseId"), r.runs = +rs.%Get("Runs"), r.replayedRuns = +rs.%Get("Replays"), r.costUsd = +rs.%Get("Cost") Do byCase.%Push(r) }
    // The production reviews' agent runs (Shutter.Store.Review, CONTRACTS 13) are not AgentRun rows: they are listed
    // apart, counted in reviewRuns, and what they spent (a replay or a mimic run spends nothing) is added to spentUsd.
    Set byReview = [], reviewRuns = 0, reviewSpent = 0
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ReviewId, Production, Model, Mode, CostUSD, StartedAt FROM Shutter_Store.Review WHERE Mode IS NOT NULL" _ where _ " ORDER BY ID DESC", args...)
    While rs.%Next() {
        Set r = {}
        Set r.reviewId = rs.%Get("ReviewId"), r.production = rs.%Get("Production"), r.model = rs.%Get("Model"), r.mode = rs.%Get("Mode")
        Set r.costUsd = $SELECT((rs.%Get("Mode") = "replay") || (rs.%Get("Model") = "mock"): 0, 1: +rs.%Get("CostUSD"))
        Set r.startedAt = rs.%Get("StartedAt")
        Do byReview.%Push(r)
        Set reviewRuns = reviewRuns + 1, reviewSpent = reviewSpent + r.costUsd
    }
    Set totals.reviewRuns = reviewRuns
    Set totals.spentUsd = +totals.spentUsd + reviewSpent
    // The questions' runs (CONTRACTS 14.2) are AgentRun rows naming their question: already in the totals above, and
    // listed by question here, with questionRuns counting them. A question about a page (P-nnnnnn, 14.6) has no case, so
    // the join is outer and its caseId is null.
    Set byQuestion = [], questionRuns = 0
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT %EXACT(a.QuestionId) AS QuestionId, %EXACT(c.CaseId) AS CaseId, COUNT(*) AS Runs, SUM(CASE WHEN a.Mode = 'replay' THEN 1 ELSE 0 END) AS Replays, SUM(CASE WHEN a.Mode = 'replay' OR a.Model = 'mock' THEN 0 ELSE a.CostUSD END) AS Cost FROM Shutter_Store.AgentRun a LEFT JOIN Shutter_Store.""Case"" c ON a.""Case"" = c.ID WHERE a.QuestionId IS NOT NULL" _ where _ " GROUP BY %EXACT(a.QuestionId), %EXACT(c.CaseId) ORDER BY %EXACT(a.QuestionId)", args...)
    While rs.%Next() {
        Set r = {}
        Set r.questionId = rs.%Get("QuestionId"), r.runs = +rs.%Get("Runs"), r.replayedRuns = +rs.%Get("Replays"), r.costUsd = +rs.%Get("Cost")
        If rs.%Get("CaseId") = "" { Do r.%Set("caseId", "", "null") } Else { Set r.caseId = rs.%Get("CaseId") }
        Do byQuestion.%Push(r)
        Set questionRuns = questionRuns + r.runs
    }
    Set totals.questionRuns = questionRuns
    Set o.byModel = byModel, o.byDay = byDay, o.byCase = byCase, o.byReview = byReview, o.byQuestion = byQuestion
    Quit ..Json(o)
}

// ---- questions about a case (CONTRACTS 14.2) ----

/// The questions asked about a case, oldest first: {items: [...], total}. A question left pending or answering for 15
/// minutes is marked failed on the way.
ClassMethod CaseQuestions(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set o = {}
    Set o.items = ##class(Shutter.Store.CaseQuestion).ListForCase(case)
    Set o.total = o.items.%Size()
    Quit ..Json(o)
}

/// The scenario's suggested conversations with what has been asked (knowledge/questions/<S>.json); a case without a
/// scenario, or a scenario without a file, has none.
ClassMethod CaseQuestionsSuggested(caseId As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Quit ..Json(##class(Shutter.Store.CaseQuestion).Suggested(case))
}

/// One question with its answer, the facts it was checked against, the members' answers, the resolved change and its runs.
ClassMethod CaseQuestionGet(caseId As %String, qid As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    Set q = ##class(Shutter.Store.CaseQuestion).ByQuestionId(qid)
    If '$ISOBJECT(q) || (q.Case.%Id() '= case.%Id()) Quit ..Fail("404 Not Found", "not_found", "No question " _ qid _ " about " _ caseId)
    Quit ..Json(q.ToObject(1))
}

/// Ask about a case (CONTRACTS 14.2): {tier: "explain" | "board", question | suggested: {conversation, turn}, conversation?}.
/// A suggested turn comes from the scenario's file (its tier when the body gives none) and is recorded and replayable; a
/// free question, alone or as a follow-up inside a conversation, runs live only. The request goes through the API service
/// to the Case Question item, which opens the question and answers at once with its id while the agents run: 202
/// {questionId, conversation, turn, tier, source, state, askedBy}. 400 bad_request for a body that is not what is listed,
/// 404 unknown_suggested for a turn the file does not have, 409 no_evidence for a case whose evidence is not collected yet.
/// Nothing is written by a question, whatever its text; a live run spends model credit as a scenario run does.
ClassMethod CaseQuestionAsk(caseId As %String) As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Set case = ..CaseOr404(caseId)
    If '$ISOBJECT(case) Quit $$$OK
    If case.DocumentJSON '= "" Quit ..Fail("409 Conflict", "no_agents", "A document case has no agents, so a person reads its evidence")
    Set shape = "The body must be a JSON object: {tier, question | suggested: {conversation, turn}, conversation?}"
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || $$$ISERR(psc) || ($CLASSNAME(body) '= "%Library.DynamicObject") Quit ..Fail("400 Bad Request", "bad_request", shape)
    Set tier = $ZSTRIP(##class(Shutter.Util.Json).Str(body, "tier"), "<>W")
    Set conversation = $ZSTRIP(##class(Shutter.Util.Json).Str(body, "conversation"), "<>W")
    Set text = "", source = "free", turn = 0
    Set suggested = body.%Get("suggested")
    If $ISOBJECT(suggested) && suggested.%IsA("%Library.DynamicObject") {
        Set conversation = $ZSTRIP(##class(Shutter.Util.Json).Str(suggested, "conversation"), "<>W"), turn = +##class(Shutter.Util.Json).Str(suggested, "turn")
        If (conversation = "") || (turn < 1) Quit ..Fail("400 Bad Request", "bad_request", "suggested needs the conversation's id and a turn from 1")
        If '##class(Shutter.Store.CaseQuestion).SuggestedTurn(case, conversation, turn, .stier, .text) Quit ..Fail("404 Not Found", "unknown_suggested", "The case's scenario has no suggested turn " _ conversation _ "." _ turn _ " (GET /cases/" _ caseId _ "/questions/suggested lists them)")
        If tier = "" Set tier = stier
        Set source = "suggested"
    } Else {
        Set text = $ZSTRIP(##class(Shutter.Util.Json).Str(body, "question"), "<>W")
        If text = "" Quit ..Fail("400 Bad Request", "bad_request", "question is required, or suggested: {conversation, turn}; " _ shape)
        If $LENGTH(text) > 2000 Quit ..Fail("400 Bad Request", "bad_request", "question is at most 2000 characters")
        If $LENGTH(conversation) > 64 Quit ..Fail("400 Bad Request", "bad_request", "conversation is at most 64 characters")
    }
    If (tier '= "explain") && (tier '= "board") Quit ..Fail("400 Bad Request", "bad_request", "tier must be explain or board")
    // A patient's number typed in the question (CONTRACTS 21.10): said before anything is sent, and the person decides.
    Set asTyped = (source = "free") && (body.%GetTypeOf("sendAsTyped") = "boolean") && body.sendAsTyped
    If (source = "free") && 'asTyped {
        Set warning = ##class(Shutter.Util.QuestionCheck).Warning(text, case)
        If warning '= "" Quit ..Fail("409 Conflict", "patient_number_seen", warning)
    }
    If '$ISOBJECT(case.CurrentSnapshot) Quit ..Fail("409 Conflict", "no_evidence", "The case's evidence is not collected yet; ask once it is")
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    // Who may spend the model budget (v1.34): without the live agents, only a recorded answer is given, and a question that
    // has none is refused here, before anything runs.
    Set liveAllowed = $SYSTEM.Security.Check("Shutter_LiveAgents", "USE")
    // The provider refusing the key (v1.37): a live question would only fail, so one with no recorded answer is refused
    // here as the board is, and one with a recording is answered from it.
    Set avail = ##class(Shutter.Util.LiveAgents).Availability(..User())
    Set providerDown = liveAllowed && 'avail.available && (avail.reason = "provider_auth")
    If providerDown Set liveAllowed = 0
    If 'liveAllowed {
        Set recorded = 0
        If (source = "suggested") && (case.Scenario '= "") {
            Set base = ##class(Shutter.Process.Question).RecordKeyBaseFor(case.Scenario, case.EncounterId, case.Event, case.Receiver)
            Set pattern = base _ "|" _ tier _ "|%|" _ conversation _ "." _ turn _ "|%"
            &sql(SELECT COUNT(*) INTO :recorded FROM Shutter_Bridge.Record WHERE "Key" LIKE :pattern)
            If SQLCODE '= 0 Set recorded = 0
        }
        If 'recorded && providerDown { Set extra = {} Set extra.live = avail Quit ..Fail("409 Conflict", "live_unavailable", avail.detail, extra) }
        If 'recorded Quit ..Fail("409 Conflict", "no_recorded_answer", "This question has no recorded answer; a judge can ask it live")
    }
    Set msg = ##class(Shutter.Msg.QuestionRequest).%New()
    Set msg.CaseId = case.CaseId, msg.Tier = tier, msg.Source = source, msg.Text = text
    Set msg.Conversation = conversation, msg.Turn = turn, msg.AskedBy = ..User(), msg.LiveAllowed = liveAllowed, msg.SentAsTyped = asTyped
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    If $$$ISERR(sc) || '$ISOBJECT(service) Quit ..Fail("503 Service Unavailable", "no_service", "The API service is not running: " _ $SYSTEM.Status.GetErrorText(sc))
    // Synchronous: the Case Question item answers with the question's id at once and goes on with the agents.
    Set service.Target = "Case Question"
    Set sc = service.ProcessInput(msg, .started)
    If $$$ISERR(sc) Quit ..Fail("503 Service Unavailable", "not_queued", "The question could not be sent: " _ $SYSTEM.Status.GetErrorText(sc))
    If '$ISOBJECT(started) || 'started.%IsA("Shutter.Msg.QuestionStarted") Quit ..Fail("502 Bad Gateway", "no_answer", "The Case Question item did not answer")
    If started.QuestionId = "" Quit ..Fail("500 Internal Server Error", "question_failed", $SELECT(started.Error '= "": started.Error, 1: "No question was opened"))
    Set reply = {}
    Set reply.questionId = started.QuestionId, reply.conversation = started.Conversation, reply.turn = started.Turn
    Set reply.tier = tier, reply.source = source, reply.state = started.State, reply.askedBy = ..User()
    Set replyText = reply.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", replyText)
    Set %response.Status = "202 Accepted"
    Write replyText
    Quit $$$OK
}

// ---- questions about a page of the web app (CONTRACTS 14.6) ----

/// Ask about what is on the screen (the Ask Shutter panel): {page, question, context}. page is the page's name (a lower-case
/// word with hyphens); question 1 to 500 characters; context the web app's summary of what is in view, ids and labels only,
/// at most 4000 characters as the agent reads it (Shutter.Util.PageQuestion.CleanContext; 400 bad_request otherwise). Live
/// only, by the case questions' rule for a live answer: 403 live_agents_only without Shutter_LiveAgents, 409
/// live_unavailable while the day's budget or the caller's share is spent or the provider refuses the key (with live as GET
/// /settings gives it), 409 no_model when no model answers here. The request goes through the API service to the Case
/// Question item, which opens the question and answers at once while the Explain agent runs in the tier page (its knowledge
/// search and SubmitAnswer, nothing that reads a case or writes): 202 {questionId, page, state, askedBy}. Nothing is written
/// by a question but its own row and its run, and nothing is recorded.
ClassMethod PageQuestionAsk() As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Set shape = "The body must be a JSON object: {page, question, context}"
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    If $LENGTH(bodyText) > 16000 Quit ..Fail("400 Bad Request", "bad_request", "The body is longer than 16000 characters")
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || $$$ISERR(psc) || ($CLASSNAME(body) '= "%Library.DynamicObject") Quit ..Fail("400 Bad Request", "bad_request", shape)
    Set pq = "Shutter.Util.PageQuestion"
    Set page = ##class(Shutter.Util.Json).Str(body, "page")
    If $ISOBJECT(page) || '$CLASSMETHOD(pq, "IsPage", page) Quit ..Fail("400 Bad Request", "bad_request", "page must be the page's name: a lower-case word with hyphens, at most 40 characters")
    Set raw = body.%Get("question")
    If $ISOBJECT(raw) Quit ..Fail("400 Bad Request", "bad_request", "question must be text")
    Set text = $CLASSMETHOD(pq, "CleanQuestion", raw, .problem)
    If problem '= "" Quit ..Fail("400 Bad Request", "bad_request", problem)
    Set context = $CLASSMETHOD(pq, "CleanContext", body.%Get("context"), .problem)
    If problem '= "" Quit ..Fail("400 Bad Request", "bad_request", problem)
    // A patient's number typed in the question (CONTRACTS 21.10): said before anything is sent, and the person decides.
    Set asTyped = (body.%GetTypeOf("sendAsTyped") = "boolean") && body.sendAsTyped
    If 'asTyped {
        Set warning = ##class(Shutter.Util.QuestionCheck).Warning(text)
        If warning '= "" Quit ..Fail("409 Conflict", "patient_number_seen", warning)
    }
    // Who may spend the model budget, as a live case question: the live agents' resource, the day's budget and the caller's
    // share, the provider's answer to the key, and a model to answer at all. A page has no recorded answers.
    Set avail = ##class(Shutter.Util.LiveAgents).Availability(..User())
    Set mode = $CLASSMETHOD(pq, "ItemMode")
    If '$CLASSMETHOD(pq, "Admit", $SYSTEM.Security.Check("Shutter_LiveAgents", "USE"), avail, mode, .status, .code, .detail) {
        Set extra = ""
        If code = "live_unavailable" Set extra = {} Set extra.live = avail
        Quit ..Fail(status, code, detail, extra)
    }
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    Set msg = ##class(Shutter.Msg.PageQuestionRequest).%New()
    Set msg.Page = page, msg.Text = text, msg.ContextJSON = context.%ToJSON(), msg.AskedBy = ..User(), msg.SentAsTyped = asTyped
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    If $$$ISERR(sc) || '$ISOBJECT(service) Quit ..Fail("503 Service Unavailable", "no_service", "The API service is not running: " _ $SYSTEM.Status.GetErrorText(sc))
    // Synchronous: the Case Question item answers with the question's id at once and goes on with the agent.
    Set service.Target = "Case Question"
    Set sc = service.ProcessInput(msg, .started)
    If $$$ISERR(sc) Quit ..Fail("503 Service Unavailable", "not_queued", "The question could not be sent: " _ $SYSTEM.Status.GetErrorText(sc))
    If '$ISOBJECT(started) || 'started.%IsA("Shutter.Msg.QuestionStarted") Quit ..Fail("502 Bad Gateway", "no_answer", "The Case Question item did not answer")
    If started.QuestionId = "" Quit ..Fail("500 Internal Server Error", "question_failed", $SELECT(started.Error '= "": started.Error, 1: "No question was opened"))
    Set reply = {}
    Set reply.questionId = started.QuestionId, reply.page = page, reply.state = started.State, reply.askedBy = ..User()
    Set replyText = reply.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", replyText)
    Set %response.Status = "202 Accepted"
    Write replyText
    Quit $$$OK
}

/// One question about a page with its answer, for the one who asked it (404 for anyone else, as for an id that is not
/// there). A question left waiting past its time is marked failed on the way.
ClassMethod PageQuestionGet(qid As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set q = ##class(Shutter.Store.PageQuestion).ByQuestionId(qid)
    If '$ISOBJECT(q) || (q.AskedBy '= ..User()) Quit ..Fail("404 Not Found", "not_found", "No question " _ qid _ " of yours about a page")
    Do q.CloseIfStale()
    Quit ..Json(q.ToObject())
}

// ---- Set up the site: a typed answer read by an agent (CONTRACTS 14.7) ----

/// One turn of Set up the site: {conversation, receiver, text, draft, baseVersion, draftRevision}. receiver names a
/// receiver of the draft; text is what the person typed about it, 1 to 500 characters, refused when it holds a link, an
/// address, a run of six or more digits or the shape of a credential (it is then neither sent nor stored); draft is the
/// profile as the page holds it; baseVersion the stored version it was made from. 409 setup_drafting_off while the site
/// profile has not switched typed answers on (model_content.setup_answers, off by default), with no model called; then a
/// page question's rule for a live answer (403 live_agents_only, 409 live_unavailable, 409 no_model); 409 stale_version
/// when the stored version moved; 404 for a conversation that is not the caller's; 409 turn_pending while the
/// conversation has a turn being read; 409 conversation_full after 24 turns. The request goes through the API service to
/// the Case Question item, which opens the turn and answers at once while the Set-up guide agent runs in the tier setup:
/// 202 {turnId, conversation, state}. The route reads the stored profile and stores none: nothing is written but the
/// turn's own row (with what the agent is shown and the part of the draft its checks read, never the whole draft) and its
/// run, and nothing is recorded.
ClassMethod SetupTurnAsk() As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Set shape = "The body must be a JSON object: {conversation, receiver, text, draft, baseVersion, draftRevision}"
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    If $LENGTH(bodyText) > 400000 Quit ..Fail("400 Bad Request", "bad_request", "The body is longer than 400000 characters")
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || $$$ISERR(psc) || ($CLASSNAME(body) '= "%Library.DynamicObject") Quit ..Fail("400 Bad Request", "bad_request", shape)
    Set ps = "Shutter.Util.ProfileSetup"
    Set receiver = $SELECT(body.%GetTypeOf("receiver") = "string": body.%Get("receiver"), 1: "")
    If receiver = "" Quit ..Fail("400 Bad Request", "bad_request", "receiver must name the receiver the answer is about")
    // A name longer than a turn keeps is refused before the text rule reads it.
    Set maxName = $PARAMETER(ps, "MAXNAME")
    If $LENGTH(receiver) > maxName Quit ..Fail("400 Bad Request", "bad_request", "receiver is at most " _ maxName _ " characters")
    // The agent is shown the receiver's name and drafts for it by that name: a name that fails the text rule is never sent.
    Set problem = $CLASSMETHOD(ps, "NameProblem", receiver)
    If problem '= "" Quit ..Fail("400 Bad Request", "bad_request", problem)
    If body.%GetTypeOf("text") '= "string" Quit ..Fail("400 Bad Request", "bad_request", "text must be text")
    Set text = $CLASSMETHOD(ps, "CleanText", body.%Get("text"), .problem)
    If problem '= "" Quit ..Fail("400 Bad Request", "bad_request", problem)
    Set draft = body.%Get("draft")
    Set frame = $CLASSMETHOD(ps, "Frame", draft, receiver, .problem)
    If problem '= "" Quit ..Fail("400 Bad Request", "bad_request", problem)
    If body.%GetTypeOf("baseVersion") '= "number" Quit ..Fail("400 Bad Request", "bad_request", "baseVersion must be the stored profile's version the draft was made from")
    Set conversation = $SELECT(body.%GetTypeOf("conversation") = "string": body.%Get("conversation"), 1: "")
    If (conversation '= "") && '##class(Shutter.Store.SetupTurn).IsConversation(conversation) Quit ..Fail("400 Bad Request", "bad_request", "conversation must be a conversation's id, or left out for a first turn")
    // The site's own switch comes first: while it is off no typed answer goes to a model, whoever asks.
    Set avail = ##class(Shutter.Util.LiveAgents).Availability(..User())
    Set mode = ##class(Shutter.Util.PageQuestion).ItemMode()
    If '$CLASSMETHOD(ps, "Admit", ##class(Shutter.Store.SiteProfile).SetupAnswers(), $SYSTEM.Security.Check("Shutter_LiveAgents", "USE"), avail, mode, .status, .code, .detail) {
        Set extra = ""
        If code = "live_unavailable" Set extra = {} Set extra.live = avail
        Quit ..Fail(status, code, detail, extra)
    }
    // The draft must have been made from the version in force: a turn read against another would be dropped anyway.
    Set row = ##class(Shutter.Store.SiteProfile).Row()
    Set version = $SELECT($ISOBJECT(row): +row.Version, 1: 0)
    If +body.%Get("baseVersion") '= version {
        Set extra = {} Set extra.currentVersion = version
        Quit ..Fail("409 Conflict", "stale_version", "baseVersion is not the stored profile's version", extra)
    }
    // A repeat of a request with its idempotency key is answered from the first, even one sent while the first is
    // still being admitted: the key is held from the lookup until its answer is kept, so the repeat waits for it.
    Set key = %request.GetCgiEnv("HTTP_IDEMPOTENCY_KEY"), held = ""
    If (key '= "") && ($LENGTH(key) <= 128) {
        Set held = ##class(Shutter.Util.Digest).SHA256Hex(..IdempotencyKey(key))
        Lock +^Shutter.Lock("idem", held):30
        If '$TEST Quit ..Fail("409 Conflict", "turn_pending", "A request with this idempotency key is still being answered: one turn at a time")
    }
    Try {
        Set sc = ..SetupTurnKeyed(conversation, receiver, text, draft, frame, version, body, bodyText)
    } Catch ex {
        Set sc = ex.AsStatus()
    }
    If held '= "" Lock -^Shutter.Lock("idem", held)
    Quit sc
}

/// POST /site-profile/setup-turns from the idempotency lookup on, the request's key held by the caller.
ClassMethod SetupTurnKeyed(conversation As %String, receiver As %String, text As %String, draft As %DynamicObject, frame As %DynamicObject, version As %Integer, body As %DynamicObject, bodyText As %String) As %Status [ Private ]
{
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    // A later turn holds its conversation from the checks below until its row is opened, so two requests sent at once
    // cannot both pass them; a first turn's conversation is new, and no one else can name it yet.
    If conversation = "" Quit ..SetupTurnSend(conversation, receiver, text, draft, frame, version, body, bodyText)
    If '##class(Shutter.Store.SetupTurn).Claim(conversation) {
        Quit ..Fail("409 Conflict", "turn_pending", "Another turn of this conversation is being sent: one turn at a time")
    }
    Try {
        Set sc = ..SetupTurnSend(conversation, receiver, text, draft, frame, version, body, bodyText)
    } Catch ex {
        Set sc = ex.AsStatus()
    }
    Do ##class(Shutter.Store.SetupTurn).Release(conversation)
    Quit sc
}

/// The rest of POST /site-profile/setup-turns, once the body, the switch, the reader and the version have passed: the
/// conversation's own checks, then the turn sent to the Case Question item, which opens its row before it answers.
ClassMethod SetupTurnSend(conversation As %String, receiver As %String, text As %String, draft As %DynamicObject, frame As %DynamicObject, version As %Integer, body As %DynamicObject, bodyText As %String) As %Status [ Private ]
{
    Set ps = "Shutter.Util.ProfileSetup"
    // The conversation is the server's: a first turn gets its id here, a later one must be the caller's own, with no
    // turn still being read and fewer than the limit behind it.
    If conversation = "" {
        Set conversation = ##class(Shutter.Store.SetupTurn).NewConversation()
    } Else {
        If ##class(Shutter.Store.SetupTurn).OwnerOf(conversation) '= ..User() Quit ..Fail("404 Not Found", "not_found", "No conversation " _ conversation _ " of yours")
        Set pending = ##class(Shutter.Store.SetupTurn).Pending(conversation)
        If pending '= "" {
            Set extra = {} Set extra.turnId = pending
            Quit ..Fail("409 Conflict", "turn_pending", "Turn " _ pending _ " of this conversation is still being read: one turn at a time", extra)
        }
        If ##class(Shutter.Store.SetupTurn).Count(conversation) >= $PARAMETER(ps, "MAXTURNS") Quit ..Fail("409 Conflict", "conversation_full", "This conversation has its " _ $PARAMETER(ps, "MAXTURNS") _ " turns: discard the draft or go on with the page's controls")
    }
    Set view = $CLASSMETHOD(ps, "View", ##class(Shutter.Store.SiteProfile).Current(), draft, receiver)
    Set msg = ##class(Shutter.Msg.SetupTurnRequest).%New()
    Set msg.Conversation = conversation, msg.Receiver = receiver, msg.Text = text
    Set msg.ViewJSON = view.%ToJSON(), msg.FrameJSON = frame.%ToJSON()
    Set msg.BaseVersion = version, msg.DraftRevision = +body.%Get("draftRevision"), msg.AskedBy = ..User()
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    If $$$ISERR(sc) || '$ISOBJECT(service) Quit ..Fail("503 Service Unavailable", "no_service", "The API service is not running: " _ $SYSTEM.Status.GetErrorText(sc))
    // Synchronous: the Case Question item answers with the turn's id at once and goes on with the agent.
    Set service.Target = "Case Question"
    Set sc = service.ProcessInput(msg, .started)
    If $$$ISERR(sc) Quit ..Fail("503 Service Unavailable", "not_queued", "The turn could not be sent: " _ $SYSTEM.Status.GetErrorText(sc))
    If '$ISOBJECT(started) || 'started.%IsA("Shutter.Msg.QuestionStarted") Quit ..Fail("502 Bad Gateway", "no_answer", "The Case Question item did not answer")
    If started.QuestionId = "" Quit ..Fail("500 Internal Server Error", "turn_failed", $SELECT(started.Error '= "": started.Error, 1: "No turn was opened"))
    Set reply = {}
    Set reply.turnId = started.QuestionId, reply.conversation = conversation, reply.state = started.State
    Set replyText = reply.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", replyText)
    Set %response.Status = "202 Accepted"
    Write replyText
    Quit $$$OK
}

/// One turn of Set up the site with what the agent said and drafted, for the one who asked it (404 for anyone else, as
/// for an id that is not there). A turn left waiting past its time is marked failed on the way.
ClassMethod SetupTurnGet(id As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set t = ##class(Shutter.Store.SetupTurn).ByTurnId(id)
    If '$ISOBJECT(t) || (t.AskedBy '= ..User()) Quit ..Fail("404 Not Found", "not_found", "No turn " _ id _ " of yours")
    Do t.CloseIfStale()
    Quit ..Json(t.ToObject())
}

// ---- HL7 schemas (CONTRACTS 12, v1.32) ----

/// The schema categories this namespace holds, those the production and the recent messages need, and what is missing.
ClassMethod SchemasGet() As %Status
{
    If '..Allow() Quit $$$OK
    Quit ..Json(##class(Shutter.Util.Schemas).Report())
}

/// Import a site's schema XML from a path on this server (Shutter_Configure): {path} -> 200 {ok, category, loaded}; 400 for a
/// body without a path; 422 import_failed with the importer's words (a file that is not there, not .xml, or not a schema).
ClassMethod SchemasImport() As %Status
{
    If '..Allow("Shutter_Configure", 1) Quit $$$OK
    Set body = ..Body()
    Set path = $ZSTRIP(##class(Shutter.Util.Json).Str(body, "path"), "<>W")
    If path = "" Quit ..Fail("400 Bad Request", "bad_request", "The body must be {path}: a schema XML file on this server")
    Set sc = ##class(Shutter.Util.Schemas).Import(path, .category)
    If $$$ISERR(sc) Quit ..Fail("422 Unprocessable Entity", "import_failed", $SYSTEM.Status.GetErrorText(sc))
    Set o = {}
    Do o.%Set("ok", 1, "boolean")
    Set o.category = category, o.loaded = ##class(Shutter.Util.Schemas).Categories(), o.importedBy = ..User()
    Quit ..Json(o)
}

// ---- production reviews (CONTRACTS 13) ----

/// The productions a review may be asked for: Shutter's own and the watched ones it knows (Shutter.Review.Sweep.Targets).
ClassMethod ProductionReviewTargets() As %Status
{
    If '..Allow() Quit $$$OK
    Set items = "", problem = ""
    Try {
        Set items = ##class(Shutter.Review.Sweep).Targets()
    } Catch ex {
        Set problem = ex.DisplayString()
    }
    If problem '= "" Quit ..Fail("500 Internal Server Error", "targets_failed", "The review targets could not be listed: " _ problem)
    If '$ISOBJECT(items) Set items = []
    Set o = {}
    Set o.items = items
    Quit ..Json(o)
}

/// The reviews, newest first: ?namespace=, ?production= filter, ?limit= (50, at most 500); total counts the filter's rows.
/// What the case's outcome turned on in the site profile, and what it would have done under the catalogue's alternatives
/// (CONTRACTS 14): deterministic, no model, for the case page's card and the case chat's agents. Shutter_Operate.
ClassMethod CaseWhatIf(id As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set case = ##class(Shutter.Store.Case).ByCaseId(id)
    If '$ISOBJECT(case) Quit ..Fail("404 Not Found", "not_found", "No case " _ id)
    Quit ..Json(##class(Shutter.Util.WhatIf).ForCase(case))
}

ClassMethod ProductionReviews() As %Status
{
    If '..Allow() Quit $$$OK
    Set ns = $GET(%request.Data("namespace", 1)), prod = $GET(%request.Data("production", 1))
    Set limit = +$GET(%request.Data("limit", 1))
    If limit < 1 Set limit = 50
    If limit > 500 Set limit = 500
    Set o = {}
    Set o.items = ##class(Shutter.Store.Review).List(ns, prod, limit, .sc)
    If $$$ISERR(sc) Quit ..Fail("500 Internal Server Error", "list_failed", $SYSTEM.Status.GetErrorText(sc))
    Set o.total = ##class(Shutter.Store.Review).Count(ns, prod, .sc)
    If $$$ISERR(sc) Quit ..Fail("500 Internal Server Error", "list_failed", $SYSTEM.Status.GetErrorText(sc))
    Quit ..Json(o)
}

/// Start a review (CONTRACTS 13): {namespace?, production?, windowDays? (7; 1 to 90), agent? (true)}. The target must be
/// one GET /production-reviews/targets lists (400 bad_request otherwise), so a caller's string never becomes a namespace
/// switch. The request goes through the API service to the Case Review item, which opens the review and answers at once
/// with its id while the sweep goes on: 202 {reviewId, state, requestedBy}; 409 wrong_state while a review of the same
/// production is still sweeping or ranking; 503 no_service when the production is not running. Shutter_Operate: the
/// review reads only; its agent part takes Shutter_LiveAgents and spends the caller's share as a question does (v1.39),
/// and without it (or while the provider refuses the key) the agent is skipped and the 202 says agent false, never a
/// 403, since the web app and the README's example send no agent field.
ClassMethod ProductionReviewStart() As %Status
{
    If '..Allow("Shutter_Operate", 1) Quit $$$OK
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || $$$ISERR(psc) Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object: {namespace?, production?, windowDays?, agent?}")
    If $CLASSNAME(body) '= "%Library.DynamicObject" Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object: {namespace?, production?, windowDays?, agent?}")
    Set ns = $ZSTRIP(##class(Shutter.Util.Json).Str(body, "namespace"), "<>W")
    Set prod = $ZSTRIP(##class(Shutter.Util.Json).Str(body, "production"), "<>W")
    If ns = "" Set ns = $NAMESPACE
    If prod = "" Set prod = ##class(Shutter.Setup).ProductionName()
    Set days = ##class(Shutter.Util.Json).Str(body, "windowDays", 7)
    If (days = "") || (days '= +days) || (+days '= (+days \ 1)) || (+days < 1) || (+days > 90) Quit ..Fail("400 Bad Request", "bad_request", "windowDays must be a whole number of days from 1 to 90")
    Set agent = ##class(Shutter.Util.Json).Bool(body, "agent", 1)
    If agent {
        Set liveAllowed = $SYSTEM.Security.Check("Shutter_LiveAgents", "USE")
        If liveAllowed {
            Set avail = ##class(Shutter.Util.LiveAgents).Availability(..User())
            If 'avail.available && (avail.reason = "provider_auth") Set liveAllowed = 0
        }
        If 'liveAllowed Set agent = 0
    }
    Set known = 0
    Try {
        Set known = ##class(Shutter.Review.Sweep).IsTarget(ns, prod)
    } Catch ex {
        Set known = 0
    }
    If 'known Quit ..Fail("400 Bad Request", "bad_request", prod _ " in " _ ns _ " is not a production Shutter knows: GET /production-reviews/targets lists them")
    Set r = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    Set running = ##class(Shutter.Store.Review).Running(ns, prod)
    If $ISOBJECT(running) {
        Set extra = {} Set extra.reviewId = running.ReviewId, extra.state = running.State
        Quit ..Fail("409 Conflict", "wrong_state", "A review of " _ prod _ " in " _ ns _ " is already " _ running.State _ " (" _ running.ReviewId _ "); wait for it to finish", extra)
    }
    Set msg = ##class(Shutter.Msg.ReviewRequest).%New()
    Set msg.Namespace = ns, msg.Production = prod, msg.WindowDays = +days, msg.Agent = agent, msg.RequestedBy = ..User()
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    If $$$ISERR(sc) || '$ISOBJECT(service) Quit ..Fail("503 Service Unavailable", "no_service", "The API service is not running: " _ $SYSTEM.Status.GetErrorText(sc))
    // Synchronous: the Case Review item answers with the review id at once and goes on with the sweep.
    Set service.Target = "Case Review"
    Set sc = service.ProcessInput(msg, .started)
    If $$$ISERR(sc) Quit ..Fail("503 Service Unavailable", "not_queued", "The review could not be started: " _ $SYSTEM.Status.GetErrorText(sc))
    If '$ISOBJECT(started) || 'started.%IsA("Shutter.Msg.ReviewStarted") Quit ..Fail("502 Bad Gateway", "no_answer", "The Case Review item did not answer")
    If started.ReviewId = "" Quit ..Fail("500 Internal Server Error", "review_failed", $SELECT(started.Error '= "": started.Error, 1: "No review was opened"))
    If started.Error '= "" {
        // Another review of the production won the race.
        Set extra = {} Set extra.reviewId = started.ReviewId, extra.state = started.State
        Quit ..Fail("409 Conflict", "wrong_state", started.Error, extra)
    }
    Set reply = {}
    Set reply.reviewId = started.ReviewId, reply.state = started.State, reply.requestedBy = ..User()
    Do reply.%Set("agent", agent, "boolean")
    Set text = reply.%ToJSON()
    Do ..Remember(bodyText, "202 Accepted", text)
    Set %response.Status = "202 Accepted"
    Write text
    Quit $$$OK
}

/// One review with its findings in baseline order, the annotations as they stand now and the agent's part; a review
/// still sweeping or ranking shows what is stored so far.
ClassMethod ProductionReviewGet(id As %String) As %Status
{
    If '..Allow() Quit $$$OK
    Set r = ##class(Shutter.Store.Review).ByReviewId(id)
    If '$ISOBJECT(r) Quit ..Fail("404 Not Found", "not_found", "No review " _ id)
    Quit ..Json(r.ToObject(1))
}

/// Annotate a finding (Shutter_Configure): {findingId, status (intended|accepted_risk|false_positive), reason, expiresAt?,
/// owner?}. The annotation binds the finding's code, item, setting and effective value, so every later review's matching
/// finding carries the status until the value changes, the annotation expires or it is revoked. 201 the annotation; 404
/// not_found for an unknown review or finding id; 400 bad_request for a status outside the three or a missing reason.
ClassMethod ProductionReviewAnnotate(id As %String) As %Status
{
    If '..Allow("Shutter_Configure", 1) Quit $$$OK
    Set review = ##class(Shutter.Store.Review).ByReviewId(id)
    If '$ISOBJECT(review) Quit ..Fail("404 Not Found", "not_found", "No review " _ id)
    Set bodyText = $SELECT($ISOBJECT(%request.Content): %request.Content.Read($$$MaxStringLength), 1: $GET(%request.Content))
    Set body = ##class(Shutter.Util.Json).Parse(bodyText, .psc)
    If '$ISOBJECT(body) || $$$ISERR(psc) Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object with findingId, status and reason")
    If $CLASSNAME(body) '= "%Library.DynamicObject" Quit ..Fail("400 Bad Request", "bad_request", "The body must be a JSON object with findingId, status and reason")
    Set findingId = $ZSTRIP(##class(Shutter.Util.Json).Str(body, "findingId"), "<>W")
    Set status = $ZSTRIP(##class(Shutter.Util.Json).Str(body, "status"), "<>W")
    Set reason = $ZSTRIP($EXTRACT(##class(Shutter.Util.Json).Str(body, "reason"), 1, 2000), "<>W")
    Set expiresAt = $ZSTRIP(##class(Shutter.Util.Json).Str(body, "expiresAt"), "<>W")
    Set owner = $ZSTRIP($EXTRACT(##class(Shutter.Util.Json).Str(body, "owner"), 1, 100), "<>W")
    If owner = "" Set owner = ..User()
    If findingId = "" Quit ..Fail("400 Bad Request", "bad_request", "findingId is required: the finding's id in this review (F1, F2, ...)")
    If '##class(Shutter.Store.ReviewAnnotation).IsStatus(status) Quit ..Fail("400 Bad Request", "bad_request", "status must be intended, accepted_risk or false_positive")
    If reason = "" Quit ..Fail("400 Bad Request", "bad_request", "reason is required: why the finding is intended, an accepted risk or a false positive")
    If (expiresAt '= "") && '$MATCH(expiresAt, "^[0-9]{4}-[0-9]{2}-[0-9]{2}(T[0-9]{2}:[0-9]{2}(:[0-9]{2})?Z)?$") Quit ..Fail("400 Bad Request", "bad_request", "expiresAt must be an ISO 8601 UTC time, for example 2026-12-31T00:00:00Z")
    If '$ISOBJECT(review.Finding(findingId)) Quit ..Fail("404 Not Found", "not_found", "No finding " _ findingId _ " in review " _ id)
    Set rc = ..Idempotent(bodyText, .replayed)
    If replayed Quit $$$OK
    Set sc = ##class(Shutter.Store.ReviewAnnotation).Create(review, findingId, status, reason, owner, expiresAt, ..User(), .a)
    If $$$ISERR(sc) || '$ISOBJECT(a) Quit ..Fail("500 Internal Server Error", "annotation_failed", $SYSTEM.Status.GetErrorText(sc))
    Set text = a.ToObject().%ToJSON()
    Do ..Remember(bodyText, "201 Created", text)
    Set %response.Status = "201 Created"
    Write text
    Quit $$$OK
}

/// Revoke an annotation (Shutter_Configure): the finding reopens as new at the next read; the row is kept for the record.
/// 204; 404 not_found for an unknown id. Revoking twice is a 204 too.
ClassMethod ProductionReviewAnnotationDelete(annotationId As %String) As %Status
{
    If '..Allow("Shutter_Configure", 1) Quit $$$OK
    Set a = ##class(Shutter.Store.ReviewAnnotation).ById(annotationId)
    If '$ISOBJECT(a) Quit ..Fail("404 Not Found", "not_found", "No annotation " _ annotationId)
    If 'a.Revoked {
        Set sc = a.Revoke(..User())
        If $$$ISERR(sc) Quit ..Fail("500 Internal Server Error", "annotation_failed", $SYSTEM.Status.GetErrorText(sc))
    }
    Set %response.Status = "204 No Content"
    Quit $$$OK
}

}
