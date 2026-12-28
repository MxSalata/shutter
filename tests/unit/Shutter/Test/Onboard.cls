/// Onboarding a namespace (Shutter.Util.Onboard; CONTRACTS 11.1, v1.42): the plan changes nothing and says what it would do,
/// a receiver keeps apart from another namespace's of the same name, a site's unnamed receiver has no API, the schema's
/// local name, a forward naming a category not loaded here, a test forward's advice, and the guard on a live namespace.
/// tests/e2e/onboard_check.py plays the whole of it on real productions.
Class Shutter.Test.Onboard Extends %UnitTest.TestCase
{

Parameter NS = "ONBTESTNS";

Method OnAfterAllTests() As %Status
{
    Kill ^Shutter.Config("onboard", ..#NS), ^Shutter.Config("schemaAlias", ..#NS), ^Shutter.Config("schemaNamed", "ONBNOSUCH")
    Quit $$$OK
}

Method TestReadOfANamespaceThatIsNotThere()
{
    Set r = ##class(Shutter.Util.Onboard).Read(..#NS)
    Do $$$AssertEquals(r.exists, 0, "a namespace that is not there")
    Do $$$AssertTrue(r.error [ "No namespace", "says so: " _ r.error)
    Set p = ##class(Shutter.Util.Onboard).Plan(..#NS)
    Do $$$AssertTrue(p.error [ "No namespace", "the plan carries it: " _ p.error)
    Do $$$AssertEquals(p.actions.%Size(), 0, "and proposes nothing")
    Set e = ##class(Shutter.Util.Onboard).Read("")
    Do $$$AssertTrue(e.error [ "No namespace", "an empty name too")
}

/// Shutter's own namespace has nothing to onboard, and a plan there changes nothing.
Method TestPlanRefusesShuttersOwnNamespaceAndChangesNothing()
{
    Set before = $GET(^Shutter.Config("schemaEpoch")) _ "|" _ $DATA(^Shutter.Config("onboard", $NAMESPACE))
    Set p = ##class(Shutter.Util.Onboard).Plan($NAMESPACE)
    Do $$$AssertTrue(p.error [ "own namespace", "the plan says so: " _ p.error)
    Do $$$AssertEquals(p.actions.%Size(), 0, "and proposes nothing")
    Do $$$AssertEquals($GET(^Shutter.Config("schemaEpoch")) _ "|" _ $DATA(^Shutter.Config("onboard", $NAMESPACE)), before, "and nothing moved")
}

Method TestSqlFormsAnswerJson()
{
    Set p = ##class(%DynamicObject).%FromJSON(##class(Shutter.Setup).OnboardPlan(..#NS, $CHAR(0)))
    Do $$$AssertEquals(p.namespace, ..#NS, "SQL's empty argument is no option")
    For bad = "not json", "{""production"":""X""", "{'production':'X'}", "{" _ $CHAR(8220) _ "production" _ $CHAR(8221) _ ":""X""}", "[1]" {
        Do ##class(Shutter.Util.Onboard).Options(bad, .refused)
        Do $$$AssertTrue(refused [ "not a JSON object", "options that are no JSON object are refused: " _ bad)
    }
    Do ##class(Shutter.Util.Onboard).Options("{""production"":""X""}", .refused)
    Do $$$AssertEquals(refused, "", "a JSON object is not")
    For one = ##class(Shutter.Setup).OnboardPlan(..#NS, "not json"), ##class(Shutter.Setup).OnboardApply(..#NS, "not json"), ##class(Shutter.Setup).OnboardRemove(..#NS, "not json") {
        Set a = ##class(%DynamicObject).%FromJSON(one)
        Do $$$AssertTrue('a.ok && (a.error [ "not a JSON object"), "each procedure answers so: " _ one)
    }
    Do $$$AssertEquals(##class(Shutter.Util.Onboard).NS(" pathology "_$CHAR(0)), "PATHOLOGY", "a namespace's name is trimmed and upper case")
}

/// The plan's line on what a completed message proves, from the settings that apply (measured in the e2e).
Method TestCompletedProves()
{
    Set o = "Shutter.Util.Onboard", stock = ":?R=RF,:?E=S,:~=S,:?A=C,:*=S,:I?=W,:T?=C"
    Do $$$AssertTrue($CLASSMETHOD(o, "CompletedProves", 1, stock) [ "any positive code counts as complete", "the stock codes: CA reads as AA")
    Do $$$AssertTrue($CLASSMETHOD(o, "CompletedProves", 0, stock) [ "Nothing is awaited", "GetReply off, whatever the codes")
    Do $$$AssertTrue($CLASSMETHOD(o, "CompletedProves", "", stock) [ "GetReply does not apply", "an adapter without the setting")
    Do $$$AssertTrue($CLASSMETHOD(o, "CompletedProves", 1, ":AA=C,:CA=S,:?R=RF,:?E=S,:*=S") [ "only AA completes (CA=S)", "CA set not to complete")
    Set lenient = $CLASSMETHOD(o, "CompletedProves", 1, ":?A=C,:?E=C,:?R=S")
    Do $$$AssertTrue((lenient [ "negative code") && (lenient [ "AE=C") && (lenient [ "CE=C"), "a NACK that completes is named: " _ lenient)
    Do $$$AssertTrue($CLASSMETHOD(o, "CompletedProves", 1, ":*=S") [ "neither AA nor CA completes", "nothing positive completes")
}

/// A name another namespace holds is taken, and so is one a person gave an API with no namespace.
Method TestReceiverNameTakenElsewhere()
{
    Set onb = "Shutter.Util.Onboard"
    Do $$$AssertEquals($CLASSMETHOD(onb, "TakenElsewhere", "OTHERNS", "Onboard Unit Out"), 0, "a free name")
    Set ^Shutter.Config("onboard", ..#NS, "receivers", "Onboard Unit Out") = "Onboard Unit Out"
    Do $$$AssertEquals($CLASSMETHOD(onb, "TakenElsewhere", "OTHERNS", "Onboard Unit Out"), 1, "taken by another namespace")
    Do $$$AssertEquals($CLASSMETHOD(onb, "TakenElsewhere", ..#NS, "Onboard Unit Out"), 0, "not by its own")
    Kill ^Shutter.Config("onboard", ..#NS)
    Set shipped = $PARAMETER("Shutter.Production", "RECEIVER")
    Do $$$AssertEquals($CLASSMETHOD(onb, "TakenElsewhere", "OTHERNS", shipped), 1, "an entry with an API and no namespace is nobody's to share")
}

Method TestReportedReceiver()
{
    Set f = "Shutter.Intake.Forwarder"
    Do $$$AssertEquals($CLASSMETHOD(f, "ReportedReceiver", "Results Out", ""), "Results Out", "no prefix: the item's name")
    Do $$$AssertEquals($CLASSMETHOD(f, "ReportedReceiver", "Results Out", "DOCUMENTS"), "DOCUMENTS Results Out", "with the namespace in front")
    Do $$$AssertEquals($CLASSMETHOD(f, "ReportedReceiver", "", "DOCUMENTS"), "", "an empty receiver stays empty: Shutter's connector item")
}

/// A site's receiver its profile does not name reads nothing, and claims nothing: the defaults are the demo's. A demo's keeps them.
Method TestAnUnnamedReceiverOnASiteHasNoApi()
{
    Set sp = "Shutter.Store.SiteProfile", keep = $GET(^Shutter.Config("demo"))
    Try {
        Set ^Shutter.Config("demo") = 0
        Do $$$AssertEquals($CLASSMETHOD(sp, "ReceiverPath", "Nobody Out", "state", "E1"), "", "a site: no path")
        Set f = $CLASSMETHOD(sp, "ReceiverFeatures", "Nobody Out")
        Do $$$AssertEquals(f."conditional_writes" _ f.receipts _ f.history _ f."dry_run", "0000", "a site: no feature")
        Set ^Shutter.Config("demo") = 1
        Do $$$AssertTrue($CLASSMETHOD(sp, "ReceiverPath", "Nobody Out", "state", "E1") [ "/downstream/api", "the demo keeps its defaults")
        Set f = $CLASSMETHOD(sp, "ReceiverFeatures", "Nobody Out")
        Do $$$AssertEquals(f."conditional_writes", 1, "and its features")
    } Catch ex {
        Do $$$AssertTrue(0, ex.DisplayString())
    }
    If keep = "" { Kill ^Shutter.Config("demo") } Else { Set ^Shutter.Config("demo") = keep }
}

Method TestSchemaLocalName()
{
    Set s = "Shutter.Util.Schemas"
    Do $$$AssertEquals($CLASSMETHOD(s, "LocalName", ..#NS, "TRUSTLAB"), "TRUSTLAB", "no alias: its own name")
    Set ^Shutter.Config("schemaAlias", ..#NS, "TRUSTLAB") = "ONBTESTNS_TRUSTLAB"
    Do $$$AssertEquals($CLASSMETHOD(s, "LocalName", ..#NS, "TRUSTLAB"), "ONBTESTNS_TRUSTLAB", "the alias")
    Do $$$AssertEquals($CLASSMETHOD(s, "LocalName", "OTHERNS", "TRUSTLAB"), "TRUSTLAB", "only for that namespace")
    Do $$$AssertEquals($CLASSMETHOD(s, "LocalName", "", "TRUSTLAB"), "TRUSTLAB", "no namespace: its own name")
    Do $$$AssertEquals($CLASSMETHOD(s, "ImportNeeded", ..#NS, "TRUSTLAB", .as), "import_as", "an alias not loaded yet is still to import")
    Kill ^Shutter.Config("schemaAlias", ..#NS)
    Do $$$AssertEquals($CLASSMETHOD(s, "ImportNeeded", "", "2.5.1", .as), "none", "the same category here: nothing to do")
    Do $$$AssertEquals($CLASSMETHOD(s, "ImportNeeded", "", "ONBNOSUCH", .as), "import", "a free name is imported under itself")
    Do $$$AssertEquals(as, "ONBNOSUCH", "with that name")
}

/// The words of a message Shutter does not model (1.4.1): no claim that Shutter resends only ADT, the outage resend named,
/// and NotModelled and the block reason still read them. Words stored before read the same way, the source's own words
/// after them kept, and no other text changes.
Method TestNotModelledWordsAreTrue()
{
    Set d = "Shutter.Store.Case"
    Set w = $CLASSMETHOD(d, "NotModelledWords", "ORU")
    Do $$$AssertEquals(w, "This message is ORU, not ADT: Shutter does not resend it from its case, so a person decides; where its receiver is set up for the outage resend, an approver can have the engine send it again from the Incidents page", w)
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.FailureText = w _ ". The source reported: Alert"
    Do $$$AssertTrue(c.NotModelled(), "NotModelled still reads them")
    Set old = "This message is ORU, not ADT: Shutter resends only ADT, so it sends nothing and a person decides. The source reported: Alert from Quillon O9 Out"
    Do $$$AssertEquals($CLASSMETHOD(d, "ShownFailureText", old), w _ ". The source reported: Alert from Quillon O9 Out", "stored words read as now")
    Do $$$AssertEquals($CLASSMETHOD(d, "ShownFailureText", "This message is MDM, not ADT: Shutter resends only ADT"), $CLASSMETHOD(d, "NotModelledWords", "MDM"), "the short form")
    Do $$$AssertEquals($CLASSMETHOD(d, "ShownFailureText", "There is no operation to resend. This message is ORM, not ADT: Shutter resends only ADT, so nothing is planned"), "There is no operation to resend. " _ $CLASSMETHOD(d, "NotModelledWords", "ORM"), "inside a gate check's words")
    Do $$$AssertEquals($CLASSMETHOD(d, "ShownFailureText", "The connection was refused"), "The connection was refused", "any other text as it is")
    Do $$$AssertEquals($CLASSMETHOD(d, "ShownFailureText", ""), "", "empty")
    Do $$$AssertEquals(##class(Shutter.Util.DocumentCase).FailureWords({}), $CLASSMETHOD(d, "NotModelledWords", "MDM"), "a document's words are the same")
}

/// An order, a result or a document that failed says what the receiver did, and never blames the message or a mapping; an
/// ADT message that really could not be mapped keeps those words.
Method TestAFailedOrderSaysWhatTheReceiverDid()
{
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.FailureKind = "unmappable", c.Event = "R01", c.EventTime = "2026-11-05T10:00:00Z", c.EncounterId = "ENC-1", c.Receiver = "Results Out"
    Set c.FailureText = "This message is ORU, not ADT: Shutter resends only ADT, so it sends nothing and a person decides. The source reported: Alert"
    Do $$$AssertTrue(c.NotModelled(), "the words mark it")
    Set d = "Shutter.Store.Case"
    Do $$$AssertTrue($CLASSMETHOD(d, "DescribeFailure", c) [ "failed at Results Out", "before the outcome is known it claims only that it failed")
    Set c.FailureOutcome = "error"
    Do $$$AssertTrue($CLASSMETHOD(d, "DescribeFailure", c) [ "was not delivered to Results Out", "a connection that never opened")
    Set c.FailureOutcome = "uncertain"
    Do $$$AssertTrue($CLASSMETHOD(d, "DescribeFailure", c) [ "may have reached Results Out", "a receiver that did not answer may hold it")
    Set c.FailureOutcome = "rejected"
    Do $$$AssertTrue($CLASSMETHOD(d, "DescribeFailure", c) [ "was refused by Results Out", "a refusal")
    Do $$$AssertTrue('($CLASSMETHOD(d, "DescribeFailure", c) [ "mapped"), "and no talk of a mapping")
    // A result with no PV1 has no encounter: no empty clause, in these words or in the others.
    Set c.EncounterId = ""
    Do $$$AssertNotTrue($CLASSMETHOD(d, "DescribeFailure", c) [ "for encounter", "no encounter, no clause: " _ $CLASSMETHOD(d, "DescribeFailure", c))
    Set c.FailureText = "x", c.Event = "transfer"
    Do $$$AssertNotTrue($CLASSMETHOD(d, "DescribeFailure", c) [ "for encounter", "nor here: " _ $CLASSMETHOD(d, "DescribeFailure", c))
    Set c.EncounterId = "ENC-1", c.Event = "R01"
    Set c.FailureText = "The message could not be mapped to an operation for the downstream system: no visit number"
    Do $$$AssertTrue('c.NotModelled(), "an ADT that could not be mapped is not this")
    Do $$$AssertTrue($CLASSMETHOD(d, "DescribeFailure", c) [ "could not be mapped", "and keeps its words")
}

/// A forward naming a category not loaded here says so on the stored copy, and the evidence reads that word; a loaded one
/// leaves no note.
Method TestAForwardNamingAnUnloadedCategory()
{
    Set s = "Shutter.Util.Schemas"
    Set text = "MSH|^~\&|LIMS|HOSP|ICE|HOSP|20261105010000||ORU^R01^ORU_R01|C1|P|2.5.1" _ $CHAR(13) _ "PID|1||M1^^^HOSP^MR||A^B" _ $CHAR(13)
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString(text, .sc)
    Do $$$AssertStatusOK(sc, "the message parses")
    Do $$$AssertEquals($CLASSMETHOD(s, "NamedUnloaded", msg, "2.5.1", ..#NS), 0, "a loaded category leaves no note")
    Do $$$AssertEquals($CLASSMETHOD(s, "NamedCategory", msg), "", "and none reads back")
    Do $$$AssertEquals($CLASSMETHOD(s, "NamedUnloaded", msg, "ONBNOSUCH", ..#NS), 1, "an unloaded one does")
    Do $$$AssertEquals($CLASSMETHOD(s, "NamedCategory", msg), "ONBNOSUCH", "under its name")
    Set ^Shutter.Config("schemaAlias", ..#NS, "ONBNOSUCH") = "ONBTESTNS_ONBNOSUCH"
    Do $$$AssertEquals($CLASSMETHOD(s, "NamedCategory", msg), "ONBTESTNS_ONBNOSUCH", "and an alias made since is followed")
    Kill ^Shutter.Config("schemaAlias", ..#NS)
    Do $$$AssertEquals(msg.DocType, "", "the note types nothing")
}

Method TestTestAdviceNamesWhatToCheck()
{
    Set onb = "Shutter.Util.Onboard"
    Do $$$AssertEquals($CLASSMETHOD(onb, "TestAdvice", 202, , , "C-000001"), "", "taken: no advice")
    Do $$$AssertTrue($CLASSMETHOD(onb, "TestAdvice", 202) [ "no case id", "a 202 that names no case took nothing, and something other than Shutter answered")
    Do $$$AssertTrue($CLASSMETHOD(onb, "TestAdvice", 404, "ShutterIntake", "shutter-fwd") [ "password", "404 is a refused sign-in on a REST application")
    Do $$$AssertTrue($CLASSMETHOD(onb, "TestAdvice", 403, "ShutterIntake", "shutter-fwd") [ "Shutter_Forwarder", "403 is the role")
    Do $$$AssertTrue($CLASSMETHOD(onb, "TestAdvice", 503) [ "not running", "503 is the production")
    Do $$$AssertTrue($CLASSMETHOD(onb, "TestAdvice", "") [ "HTTPServer", "no answer is the address")
}

/// A running production of the site's refuses the install; Shutter's own, or a stopped one, does not.
Method TestLiveNamespaceGuard()
{
    Set st = "Shutter.Setup"
    Do $$$AssertTrue($CLASSMETHOD(st, "LiveNamespaceProblem", "Trust.Production", 1) [ "would stop it", "a site's running production")
    Do $$$AssertEquals($CLASSMETHOD(st, "LiveNamespaceProblem", "Shutter.Production", 1), "", "Shutter's own: an upgrade")
    Do $$$AssertEquals($CLASSMETHOD(st, "LiveNamespaceProblem", "Trust.Production", 2), "", "a stopped one stops nothing")
}

/// A connect that timed out sent nothing: a failed delivery, not an uncertain outcome. A response that timed out stays uncertain.
Method TestClassifyAConnectTimeout()
{
    Set ap = "Shutter.Intake.AlertProcess"
    Do $$$AssertEquals($CLASSMETHOD(ap, "Classify", "ERROR <Ens>ErrOutConnectExpired: TCP Connect timeout period (5) expired for 127.0.0.1:7201"), "delivery_failed", "a dead MLLP port")
    Do $$$AssertEquals($CLASSMETHOD(ap, "Classify", "Response timeout after 15 seconds"), "uncertain_outcome", "a response that never came")
}

/// The Doctor names the watched namespaces and the receivers with no connector, whatever the instance holds.
Method TestDoctorListsWatchedNamespaces()
{
    Set r = ##class(%DynamicObject).%FromJSON(##class(Shutter.Setup).Doctor())
    Do $$$AssertTrue(r.%IsDefined("watched_namespaces") && r."watched_namespaces".%IsA("%DynamicArray"), "the namespaces")
    Do $$$AssertTrue(r.%IsDefined("receivers_without_item"), "and the receivers")
    Set it = r."watched_namespaces".%GetIterator()
    While it.%GetNext(, .w) { Do $$$AssertTrue(w.%IsDefined("schemas_missing") && w.%IsDefined("ok"), "each says how it stands: " _ w.namespace) }
}

/// ReceiverItem refuses a receiver with no API: no connector, nothing recorded.
Method TestAReceiverItemNeedsAnApi()
{
    Set r = ##class(Shutter.Util.Onboard).ReceiverItem("Nobody Out")
    Do $$$AssertEquals(r.ok, 0, "refused")
    Do $$$AssertTrue(r.error [ "no API", "says why: " _ r.error)
    Do $$$AssertEquals($DATA(^Shutter.Config("receiverItems", "Nobody Out")), 0, "and nothing was recorded")
}

/// What Read gives of a production with two lab connectors and a feed of answers, with the settings a stock service has.
ClassMethod Lab(feed As %DynamicObject = "") As %DynamicObject
{
    Set service = {"name": "Lab Answers", "class": "EnsLib.HL7.Service.TCPService", "kind": "hl7_service", "enabled": true, "targets": "Lab Rule", "ignore_inbound_ack": true, "ack_mode": "Immed"}
    If $ISOBJECT(feed) { Set it = feed.%GetIterator() While it.%GetNext(.k, .v) { Do service.%Set(k, v, feed.%GetTypeOf(k)) } }
    Set read = {"production": "Lab.Production", "items": [
        {"name": "Lab Out", "class": "EnsLib.HL7.Operation.TCPOperation", "kind": "hl7_operation", "enabled": true},
        {"name": "Lab Two Out", "class": "EnsLib.HL7.Operation.TCPOperation", "kind": "hl7_operation", "enabled": true},
        {"name": "Lab Rule", "class": "EnsLib.HL7.MsgRouter.RoutingEngine", "kind": "router", "enabled": true}]}
    Do read.items.%Push(service)
    Quit read
}

/// The plan's three lists for one step, as Plan starts them.
ClassMethod Empty() As %DynamicObject
{
    Quit {"production": "Lab.Production", "actions": [], "todo": [], "warnings": [], "error": ""}
}

/// The item that raises the notices: planned where the site has notices on and the production has none, and never twice.
Method TestTheNoticeServiceIsPlanned()
{
    Set onb = "Shutter.Util.Onboard", read = ..Lab(), plan = ..Empty()
    Do $CLASSMETHOD(onb, "PlanNotices", plan, read, 0, "Site Alerts")
    Do $$$AssertEquals(plan.%ToJSON(), ..Empty().%ToJSON(), "notices off: nothing at all")
    Do $CLASSMETHOD(onb, "PlanNotices", plan, read, 1, "Site Alerts")
    Do $$$AssertEquals(plan.actions.%Size() _ "|" _ plan.todo.%Size() _ "|" _ plan.warnings.%Size(), "1|0|0", "one action")
    Set a = plan.actions.%Get(0)
    Do $$$AssertEquals(a.do _ "|" _ a.item _ "|" _ a.shutter, "add_notice_service|Shutter Notices|" _ $NAMESPACE, "the item, and the namespace it reads")
    Do $$$AssertTrue((a.says [ "Shutter Notices") && (a.says [ "Lab.Production") && (a.says [ $NAMESPACE), a.says)
    // Nobody hears Ens.Alert there: the notices take the other route, and the plan says so.
    Set plan = ..Empty()
    Do $CLASSMETHOD(onb, "PlanNotices", plan, read, 1, "")
    Do $$$AssertTrue((plan.actions.%Size() = 1) && (plan.todo.%Size() = 1) && (plan.todo.%Get(0) [ "PassTo") && (plan.todo.%Get(0) [ "mail.to"), "nobody hears the alerts: " _ plan.todo.%ToJSON())
    // The item is there; under another name nobody would know its alerts, so the plan says that.
    For name = "Shutter Notices", "Our Notices" {
        Set read = ..Lab(), plan = ..Empty()
        Do read.items.%Push({"name": (name), "class": "Shutter.Intake.NoticeService", "kind": "other", "enabled": true})
        Do $CLASSMETHOD(onb, "PlanNotices", plan, read, 1, "Site Alerts")
        Do $$$AssertEquals(plan.actions.%Size() _ "|" _ plan.todo.%Size() _ "|" _ plan.warnings.%Size(), "0|0|" _ (name = "Our Notices"), "there already as " _ name _ ": nothing to add")
    }
    // Another item has the name.
    Set read = ..Lab(), plan = ..Empty()
    Do read.items.%Push({"name": "Shutter Notices", "class": "EnsLib.HL7.Operation.FileOperation", "kind": "hl7_operation", "enabled": true})
    Do $CLASSMETHOD(onb, "PlanNotices", plan, read, 1, "Site Alerts")
    Do $$$AssertTrue((plan.actions.%Size() = 0) && (plan.warnings.%Get(0) [ "EnsLib.HL7.Operation.FileOperation"), "the name is taken: " _ plan.warnings.%ToJSON())
}

/// An account for the productions that a site has cut down. With items whose code is in Shutter's database a production
/// does not start under it, so the resource it may not read is known before anything is written. CSPSystem stands in for
/// such an account: it is on every instance, with no role that reads a database.
Method TestAnEngineAccountThatMayNotReadShutter()
{
    Set onb = "Shutter.Util.Onboard"
    For code = 1, 0 {
        Do $$$AssertEquals($CLASSMETHOD(onb, "EngineCannotRead", ..#NS, code, "_SYSTEM"), "", "an account with %All may read " _ $SELECT(code: "the code", 1: "the data"))
        Do $$$AssertEquals($CLASSMETHOD(onb, "EngineCannotRead", ..#NS, code, "CSPSystem"), ##class(Shutter.Setup).DatabaseResource($NAMESPACE, code), "one without a role may not, and the resource is named")
    }
    Do $$$AssertEquals($CLASSMETHOD(onb, "EngineCannotRead", ..#NS, 1, "unit-no-such-user"), "", "an account that is not there: nothing is claimed")
    Set text = $CLASSMETHOD(onb, "EngineProblem", "Unit.Production", ..#NS, "%DB_UNIT")
    Do $$$AssertTrue((text [ "Unit.Production would not start") && (text [ "%EnsRole_ProdPrivs_" _ ..#NS) && (text [ "READ on the resource %DB_UNIT"), "what would happen, the role and the right: " _ text)
    Do $$$AssertTrue(text '[ "<PROTECT>", "in words of its own: the page reads <PROTECT> as the signed-in user's trouble")
}

/// The process on a feed of answers: planned with what a person sets on the site's own service, and nothing when all is so.
Method TestTheAnswerProcessIsPlanned()
{
    Set onb = "Shutter.Util.Onboard", plan = ..Empty()
    Do $CLASSMETHOD(onb, "PlanAnswerFeeds", plan, ..Lab(), {"Lab Answers": " Lab Out, Lab Two Out "}, "Shutter Forwarder")
    Do $$$AssertEquals(plan.actions.%Size() _ "|" _ plan.warnings.%Size(), "1|0", "one action: " _ plan.%ToJSON())
    Set a = plan.actions.%Get(0)
    Do $$$AssertEquals(a.do _ "|" _ a.item _ "|" _ a.service _ "|" _ a.receivers _ "|" _ a.target _ "|" _ a.lookback, "add_answer_process|Shutter Lab Answers|Lab Answers|Lab Out,Lab Two Out|Shutter Forwarder|5000", "the item and its settings")
    Do $$$AssertTrue((a.says [ "Shutter Lab Answers") && (a.says [ "Lab Out, Lab Two Out"), a.says)
    Set todo = plan.todo.%ToJSON()
    Do $$$AssertTrue((todo [ "TargetConfigNames") && (todo [ "Shutter Lab Answers"), "by hand: the service's target: " _ todo)
    Do $$$AssertTrue(todo [ "IgnoreInboundAck", "by hand: IgnoreInboundAck off")
    Do $$$AssertTrue((todo [ "AckMode") && (todo [ "not tried"), "another AckMode is said, not called a fault")
    // Applied, and the service set: nothing left.
    Set read = ..Lab({"targets": "Lab Rule, Shutter Lab Answers", "ignore_inbound_ack": false, "ack_mode": "Never"})
    Do read.items.%Push({"name": "Shutter Lab Answers", "class": "Shutter.Intake.AckProcess", "kind": "process", "enabled": true, "receiver": "Lab Out,Lab Two Out"})
    Set plan = ..Empty()
    Do $CLASSMETHOD(onb, "PlanAnswerFeeds", plan, read, {"Lab Answers": "Lab Out,Lab Two Out"}, "Shutter Forwarder")
    Do $$$AssertEquals(plan.%ToJSON(), ..Empty().%ToJSON(), "a second time: nothing")
    // Applied, and the service not touched yet: no second item, and the todo stays.
    Set read = ..Lab(), plan = ..Empty()
    Do read.items.%Push({"name": "Shutter Lab Answers", "class": "Shutter.Intake.AckProcess", "kind": "process", "enabled": true, "receiver": "Lab Out,Lab Two Out"})
    Do $CLASSMETHOD(onb, "PlanAnswerFeeds", plan, read, {"Lab Answers": "Lab Out,Lab Two Out"}, "Shutter Forwarder")
    Do $$$AssertTrue((plan.actions.%Size() = 0) && (plan.todo.%ToJSON() [ "IgnoreInboundAck"), "a second time before the hand work: " _ plan.%ToJSON())
    // A receiver the item does not have is the item's setting to change.
    Set read = ..Lab(), plan = ..Empty()
    Do read.items.%Push({"name": "Shutter Lab Answers", "class": "Shutter.Intake.AckProcess", "kind": "process", "enabled": true, "receiver": "Lab Out"})
    Do $CLASSMETHOD(onb, "PlanAnswerFeeds", plan, read, {"Lab Answers": "Lab Out,Lab Two Out"}, "Shutter Forwarder")
    Do $$$AssertTrue((plan.actions.%Size() = 0) && (plan.warnings.%Get(0) [ "Lab Two Out") && (plan.warnings.%Get(0) [ "Receiver"), "one receiver more: " _ plan.warnings.%ToJSON())
}

/// A production with an answer process of its own is left alone, and the plan says so.
Method TestAnAnswerProcessOfTheSitesOwn()
{
    Set read = ..Lab({"targets": "Lab ACK Match", "ignore_inbound_ack": false, "ack_mode": "Never"}), plan = ..Empty()
    Do read.items.%Push({"name": "Lab ACK Match", "class": "LabSite.AckProcess", "kind": "process", "enabled": true})
    Do ##class(Shutter.Util.Onboard).PlanAnswerFeeds(plan, read, {"Lab Answers": "Lab Out"}, "Shutter Forwarder")
    Do $$$AssertEquals(plan.actions.%Size() _ "|" _ plan.todo.%Size(), "0|0", "nothing is added and nothing asked")
    Set said = plan.warnings.%Get(0)
    Do $$$AssertTrue((said [ "Lab ACK Match") && (said [ "LabSite.AckProcess") && (said [ "left"), said)
}

/// What the option names has to be there, and a slip adds nothing.
Method TestAnAnswerFeedThatIsNotThere()
{
    Set onb = "Shutter.Util.Onboard"
    For row = "Lab Anwsers|Lab Out|Lab Anwsers", "Lab Answers|Lab Owt|Lab Owt", "Lab Answers|Lab Out,Lab Rule|Lab Rule", "Lab Answers| , |Lab Answers", "Lab Out|Lab Two Out|Lab Out", " Lab Answers|Lab Out| Lab Answers: no HL7 service" {
        Set plan = ..Empty(), feeds = {}
        Do feeds.%Set($PIECE(row, "|", 1), $PIECE(row, "|", 2))
        Do $CLASSMETHOD(onb, "PlanAnswerFeeds", plan, ..Lab(), feeds, "Shutter Forwarder")
        Do $$$AssertTrue((plan.actions.%Size() = 0) && (plan.warnings.%Size() = 1) && (plan.warnings.%Get(0) [ $PIECE(row, "|", 3)), row _ ": " _ plan.warnings.%ToJSON())
    }
    Set plan = ..Empty()
    Do $CLASSMETHOD(onb, "PlanAnswerFeeds", plan, ..Lab(), {"Lab Answers": "Lab Out"}, "")
    Do $$$AssertTrue((plan.actions.%Size() = 0) && (plan.warnings.%Get(0) [ "forwarder"), "no forwarder to hand a refusal to: " _ plan.warnings.%ToJSON())
    // Not an object of words: the whole plan is refused, as any option that is no option.
    For feeds = "Lab Answers", ["Lab Answers"], {"Lab Answers": ["Lab Out"]}, {"Lab Answers": 1}, {"Lab Answers": null}, {" ": "Lab Out"} {
        Do $$$AssertTrue($CLASSMETHOD(onb, "FeedsProblem", {"answer_feeds": (feeds)}) [ "answer_feeds", "refused: " _ $SELECT($ISOBJECT(feeds): feeds.%ToJSON(), 1: feeds))
    }
    Do $$$AssertEquals($CLASSMETHOD(onb, "FeedsProblem", {}) _ $CLASSMETHOD(onb, "FeedsProblem", {"answer_feeds": {}}) _ $CLASSMETHOD(onb, "FeedsProblem", {"answer_feeds": {"Lab Answers": "Lab Out"}}), "", "none, an empty one and a good one are not")
}

/// The Doctor checks afterwards what the plan asked for: the faults, and an AckMode nobody tried as a word and no fault.
Method TestTheAnswerFeedsAreChecked()
{
    Set onb = "Shutter.Util.Onboard", item = {"name": "Shutter Lab Answers", "class": "Shutter.Intake.AckProcess", "kind": "process", "enabled": true, "receiver": "Lab Out"}
    Set feeds = $CLASSMETHOD(onb, "AnswerFeeds", ..Lab(), .problems)
    Do $$$AssertEquals(feeds.%Size() _ "|" _ problems.%Size(), "0|0", "a production with none")
    Set read = ..Lab({"targets": "Shutter Lab Answers", "ignore_inbound_ack": false, "ack_mode": "Never"})
    Do read.items.%Push(item)
    Set feeds = $CLASSMETHOD(onb, "AnswerFeeds", read, .problems)
    Do $$$AssertEquals(problems.%Size(), 0, "as the plan asked: no problem")
    Do $$$AssertEquals(feeds.%Get(0).item _ "|" _ feeds.%Get(0).service _ "|" _ feeds.%Get(0).receivers _ "|" _ feeds.%Get(0).note, "Shutter Lab Answers|Lab Answers|Lab Out|", "and the feed is listed")
    Set read = ..Lab({"targets": "Shutter Lab Answers", "ignore_inbound_ack": false, "ack_mode": "App"})
    Do read.items.%Push(item)
    Set feeds = $CLASSMETHOD(onb, "AnswerFeeds", read, .problems)
    Do $$$AssertTrue((problems.%Size() = 0) && (feeds.%Get(0).note [ "not tried"), "another AckMode: " _ feeds.%ToJSON())
    Set read = ..Lab({"targets": "Shutter Lab Answers"})
    Do read.items.%Push(item)
    Do $CLASSMETHOD(onb, "AnswerFeeds", read, .problems)
    Do $$$AssertTrue((problems.%Size() = 1) && (problems.%Get(0) [ "IgnoreInboundAck"), "the engine drops the answers: " _ problems.%ToJSON())
    Set read = ..Lab()
    Do read.items.%Push(item)
    Do $CLASSMETHOD(onb, "AnswerFeeds", read, .problems)
    Do $$$AssertTrue((problems.%Size() = 1) && (problems.%Get(0) [ "TargetConfigNames"), "no service sends to it: " _ problems.%ToJSON())
    // Through the site's router: what its rules do is not read, so neither a fault nor a promise.
    Set read = ..Lab({"ignore_inbound_ack": false})
    Do read.items.%Push(item)
    Set feeds = $CLASSMETHOD(onb, "AnswerFeeds", read, .problems)
    Do $$$AssertTrue((problems.%Size() = 0) && (feeds.%Get(0).note [ "does not read"), "through a router: " _ feeds.%ToJSON())
    Set read = ..Lab({"targets": "Shutter Lab Answers", "ignore_inbound_ack": false}), off = {}.%FromJSON(item.%ToJSON())
    Do off.%Set("enabled", 0, "boolean"), read.items.%Push(off)
    Do $CLASSMETHOD(onb, "AnswerFeeds", read, .problems)
    Do $$$AssertTrue((problems.%Size() = 1) && (problems.%Get(0) [ "disabled"), "the item is off: " _ problems.%ToJSON())
}

/// Receivers that share a feed are followed together or the answers of the one left out fit nothing: that one is named.
Method TestAReceiverLeftOutOnASharedFeedIsNamed()
{
    Set onb = "Shutter.Util.Onboard", feeds = [{"item": "Shutter Lab Answers", "service": "Lab Answers", "receivers": "Lab Out, Lab Two Out"}]
    Set one = {"name": "Lab", "watch": {"namespace": "Path", "item": "Lab Out"}, "app_ack": {"mode": "measure", "feed": "Lab Answers"}}
    Set two = {"name": "Lab Two", "watch": {"namespace": "PATH", "item": "Lab Two Out"}}
    Set lines = $CLASSMETHOD(onb, "NotFollowed", "PATH", feeds, {"receivers": [(one), (two)]})
    Do $$$AssertTrue((lines.%Size() = 1) && (lines.%Get(0) [ "for Lab Two Out, which answers on Lab Answers") && (lines.%Get(0) [ "app_ack"), "the one with none: " _ lines.%ToJSON())
    Do $$$AssertEquals($CLASSMETHOD(onb, "NotFollowed", "ELSEWHERE", feeds, {"receivers": [(one), (two)]}).%Size(), 0, "followed in another namespace: nothing said here")
    Do $$$AssertEquals($CLASSMETHOD(onb, "NotFollowed", "PATH", feeds, {"receivers": [(two)]}).%Size(), 0, "nobody followed: nothing to say")
    // The profile may name the feed by the process that reads it.
    Set two."app_ack" = {"mode": "on", "feed": "Shutter Lab Answers", "types": ["ORM^O01"], "limit_minutes": 240}
    Do $$$AssertEquals($CLASSMETHOD(onb, "NotFollowed", "PATH", feeds, {"receivers": [(one), (two)]}).%Size(), 0, "each by a name of its own: both followed")
    Set two."app_ack" = {"mode": "off"}
    Do $$$AssertEquals($CLASSMETHOD(onb, "NotFollowed", "PATH", feeds, {"receivers": [(one), (two)]}).%Size(), 1, "off is not followed")
}

/// The process is Shutter's and goes with a removal; the service that names it is the site's and stays as it is, so it is said.
Method TestARemovalSaysWhatStillNamesTheProcess()
{
    Set onb = "Shutter.Util.Onboard", taken = ["Ens.Alert", "Shutter Forwarder", "Shutter Lab Answers"]
    Set read = ..Lab({"targets": "Lab Rule, Shutter Lab Answers"}), lines = $CLASSMETHOD(onb, "StillNamed", read.items, taken)
    Do $$$AssertTrue((lines.%Size() = 1) && (lines.%Get(0) [ "Lab Answers") && (lines.%Get(0) [ "TargetConfigNames"), "the service and its setting: " _ lines.%ToJSON())
    Do $$$AssertEquals($CLASSMETHOD(onb, "StillNamed", ..Lab({"targets": "Lab Rule"}).items, taken).%Size(), 0, "nothing names it: nothing said")
}

}
