/// Shutter.Util.ResendSet: the item gate as a table, and the four lists on real headers, log rows, copies and ledger rows
/// made in this namespace under an item name of the test's own and removed after each test. The log rows copy the words
/// the engine wrote on 2026.2 and 2027.1.0AI; every patient is made up.
Class Shutter.Test.ResendSet Extends %UnitTest.TestCase
{

Parameter NEVER = "ERROR <Ens>ErrOutConnectExpired: TCP Connect timeout period (5) expired for 127.0.0.1:7202";

Parameter READTIMEOUT = "ERROR <Ens>ErrTCPTerminatedReadTimeoutExpired: TCP Read timeout (30) expired waiting for response message on 127.0.0.1:7202";

Parameter LOSTREAD = "ERROR <Ens>ErrOutConnectionLost: Lost HL7 Read connection to 127.0.0.1:7202 - detected via ERROR #5002: ObjectScript error: <READ>ReadLine+11^%IO.DeviceStream.1";

Parameter REFUSED = "ERROR <Ens>ErrFailureTimeout: FailureTimeout of 0 seconds exceeded in EnsLib.HL7.Operation.TCPOperation; status from last attempt was ERROR <Ens>ErrGeneral: Retrying HL7 Message body 9@EnsLib.HL7.Message / 12 because response 11@EnsLib.HL7.Message MSA code 'AR'";

Parameter SUSPENDING = "ERROR <Ens>ErrGeneral: Suspending HL7 Message body 1@EnsLib.HL7.Message / 1 because response 2@EnsLib.HL7.Message MSA code 'AE' matched ReplyCodeActions";

/// The rows a test broke, put back before its own are taken away (Shutter.Test.BrokenRow).
Property Broken As Shutter.Test.BrokenRow [ InitialExpression = {##class(Shutter.Test.BrokenRow).%New()} ];

Property Item As %String;

Property Made As %String [ MultiDimensional ];

/// The stored profile's text before a test added its receiver, put back after it.
Property ProfileBefore As %String(MAXLEN = "");

/// An orders and results receiver, for the order rule's shape (O5).
Parameter LAB = "ResendSet Lab Out";

Method OnBeforeOneTest(testname As %String) As %Status
{
    Set ..Item = "ResendSet Test Out " _ $JOB _ "-" _ $INCREMENT(^||ResendSetTest)
    // The event log reaches back past every header made here (rule 4): one old row, removed after.
    Set row = ##class(Ens.Util.Log).%New()
    Set row.Type = 4, row.Text = "ResendSet test: the oldest row", row.ConfigName = ..Item, row.TimeLogged = "2000-01-01 00:00:00.000", row.SourceClass = "Shutter.Test.ResendSet", row.SourceMethod = "OnBeforeOneTest"
    Do row.%Save()
    Set ..Made("Ens.Util.Log", row.%Id()) = ""
    Quit $$$OK
}

Method OnAfterOneTest(testname As %String) As %Status
{
    Do ..Broken.PutBack()
    Set class = ""
    For {
        Set class = $ORDER(..Made(class)) Quit:class=""
        Set id = "" For { Set id = $ORDER(..Made(class, id)) Quit:id=""  Do $CLASSMETHOD(class, "%DeleteId", id) }
    }
    Kill ..Made
    If ..ProfileBefore '= "" {
        Set row = ##class(Shutter.Store.SiteProfile).Row()
        If $ISOBJECT(row) Set row.Json = ..ProfileBefore Do row.%Save()
        Set ..ProfileBefore = ""
    }
    Quit $$$OK
}

/// Rules 2 and 7: each condition of the item stops the set, with its reason.
Method TestItemGate()
{
    Set ok = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "status": "OK", "headHeaderId": ""}, ft = {"source": "item", "value": "0"}
    Do $$$AssertEquals(##class(Shutter.Util.ResendSet).ItemGate(ok, ft), "", "every condition met")
    Do $$$AssertEquals(##class(Shutter.Util.ResendSet).ItemGate(ok, {"source": "class_default", "value": "15"}), "", "a bounded FailureTimeout")
    For pair = $LISTBUILD("productionState", "not running", "not running"), $LISTBUILD("enabled", 0, "disabled"), $LISTBUILD("queue", 3, "the queue holds 3 messages"), $LISTBUILD("status", "Retry", "retrying"), $LISTBUILD("headHeaderId", "77", "trying header 77"), $LISTBUILD("answer", "unknown", "could not be read") {
        Set s = {}.%FromJSON(ok.%ToJSON())
        Do s.%Set($LIST(pair, 1), $LIST(pair, 2))
        Set why = ##class(Shutter.Util.ResendSet).ItemGate(s, ft)
        Do $$$AssertTrue(why [ $LIST(pair, 3), $LIST(pair, 1) _ ": " _ why)
    }
    Do $$$AssertTrue(##class(Shutter.Util.ResendSet).ItemGate(ok, {"source": "item", "value": "-1"}) [ "FailureTimeout is -1", "-1 refuses")
    Do $$$AssertTrue(##class(Shutter.Util.ResendSet).ItemGate(ok, {"source": "unknown", "value": "", "why": "no setting"}) [ "unknown is treated as -1", "unknown refuses")
    Set out = ##class(Shutter.Util.ResendSet).NotComputed("the production is not running")
    Do $$$AssertEquals(out.set.status _ "/" _ out.set.reason, "not_computed/the production is not running", "not_computed with the reason")
    Do $$$AssertEquals(out.lists.offered.%Size(), 0, "and no list")
    Do $$$AssertEquals(out.words.first, "Shutter will not send these messages. Review them in the Message Viewer using the site's recovery procedure.", "the words")
}

/// O4.c and O5.b as a list: the never-opened messages offered in order; a read timeout reached; a Suspended AE and a
/// header with no rows refused; a Queued one waits; a Completed one in none.
Method TestFourLists()
{
    Set a = ..Failed("9990000301^^^NHS^NH", 8, ..#NEVER, "CA")
    Set b = ..Failed("9990000302^^^NHS^NH", 8, ..#READTIMEOUT, "CB")
    Set c = ..Failed("9990000303^^^NHS^NH", 5, ..#SUSPENDING, "CC")
    Set d = ..Failed("9990000304^^^NHS^NH", 8, "", "CD")
    Set e = ..Failed("9990000305^^^NHS^NH", 2, "", "CE")
    Set f = ..Failed("9990000306^^^NHS^NH", 8, ..#NEVER, "CF")
    Set out = ..Run()
    Do $$$AssertEquals(out.set.status, "computed", "computed")
    Do $$$AssertEquals(..Controls(out.lists.offered), "CA,CF", "offered: the never-opened, in order")
    Do $$$AssertEquals(..Controls(out.lists.reached), "CB", "reached: the read timeout")
    Do $$$AssertEquals(..Controls(out.lists.refused), "CC,CD", "refused: the Suspended AE and the one with no rows")
    Do $$$AssertEquals(..Controls(out.lists.queued), "CE", "queued: the one the engine still has")
    Do $$$AssertTrue(out.lists.refused.%Get(0).reason [ "Suspended", "Suspended set aside")
    Do $$$AssertEquals(out.lists.offered.%Get(0).patient.id _ "/" _ out.lists.offered.%Get(0).patient.authority, "9990000301/NHS", "the row's patient")
    Do $$$AssertEquals(out.lists.offered.%Get(0).attempts, "never_opened", "the row's attempts")
    Do $$$AssertEquals($LENGTH(out.set.digest), 64, "a SHA-256 digest")
    Do ..Failed("9990000307^^^NHS^NH", 9, "", "CG")
    Do $$$AssertNotTrue(..Controls(..Run().lists.refused) [ "CG", "a Completed header is in no list")
}

/// A copy resent by hand before the list: refused as resent by hand; a copy still being tried: wait.
Method TestResentByHand()
{
    Set a = ..Failed("9990000311^^^NHS^NH", 8, ..#NEVER, "HA")
    Do ..Copy(a, 9, 0)
    Set b = ..Failed("9990000312^^^NHS^NH", 8, ..#NEVER, "HB")
    Do ..Copy(b, 2, 0)
    Set out = ..Run()
    Do $$$AssertEquals(..Controls(out.lists.offered), "", "neither offered")
    Do $$$AssertTrue(out.lists.refused.%Get(0).reason [ "resent by hand at ", out.lists.refused.%Get(0).reason)
    Do $$$AssertTrue(out.lists.queued.%Get(0).reason [ "being tried: wait", "a copy being tried waits")
}

/// Somebody corrected a lost message with "Edit and Resend", to another patient or not: the copy has a body of its own, and the
/// original, as it was, is not offered and not sent. So for Shutter's own copy of it. While the engine tries the corrected one, it waits.
Method TestEditedAndResentByHand()
{
    Set shape = $LIST(..Shapes(), 1), n = 0
    For pid = "9990000581^^^NHS^NH", "9990000582^^^NHS^NH" {
        For status = 9, 3 {
            For own = 0, 1 {
                Set n = n + 1, ..Item = ..Item _ "x", what = "edited to " _ $PIECE(pid, "^") _ ", status " _ status _ $SELECT(own: ", Shutter's copy of it", 1: "") _ ": "
                Set lost = ..Lost(shape, 3, "9990000581^^^NHS^NH", "EDIT" _ n), of = lost
                Set:own of = ..Copy(lost, 8, 1, ..#NEVER)
                Do $$$AssertEquals(..Controls(..ListsAt(shape).offered), "EDIT" _ n, what _ "offered before")
                Do ..Approved("RUN-EDIT-" _ n, $LISTBUILD(of))
                Set fixed = ##class(Ens.MessageHeader).%OpenId(..Lost(shape, 3, pid, "EDIT" _ n)), fixed.SessionId = lost, fixed.Status = status, fixed.Resent = 1, fixed.Description = "Resent " _ of _ $SELECT(own: "," _ lost, 1: "")
                Do $$$AssertStatusOK(fixed.%Save(), what _ "the corrected copy")
                Set lists = ..ListsAt(shape), list = $SELECT(status = 9: lists.refused, 1: lists.queued)
                Do $$$AssertEquals(..Controls(lists.offered), "", what _ "not offered")
                Do $$$AssertTrue($ISOBJECT(list.%Get(0)) && (list.%ToJSON() [ "edited and resent by hand at "), what _ "and why: " _ list.%ToJSON())
                Set check = ..Again(shape, "RUN-EDIT-" _ n, of)
                Do $$$AssertEquals(check.verdict, "stop", what _ "and the sender stops: " _ check.%ToJSON())
            }
        }
    }
}

/// Shutter's own clone in Error with never-opened rows stands in the origin's place; one that reads otherwise refuses.
Method TestOwnClone()
{
    Set a = ..Failed("9990000321^^^NHS^NH", 8, ..#NEVER, "OA")
    Set clone = ..Copy(a, 8, 1, ..#NEVER)
    Set out = ..Run()
    Do $$$AssertEquals(out.lists.offered.%Size(), 1, "offered")
    Do $$$AssertEquals(out.lists.offered.%Get(0).headerId, clone, "the clone in the origin's place")
    Do $$$AssertTrue(out.lists.offered.%Get(0).reason [ "Shutter tried at", "says Shutter tried")
    Set b = ..Failed("9990000322^^^NHS^NH", 8, ..#NEVER, "OB")
    Do ..Copy(b, 9, 1)
    Set out = ..Run()
    Do $$$AssertTrue(..Controls(out.lists.refused) [ "OB", "a completed clone of Shutter's refuses")
}

/// Shutter's own copy in its message's place, though the message has a case, as nearly every one does: that case names the first
/// header, and is no reason to hold the copy. The run that is to send it reads the rules again for the copy: the header it was made
/// from is not "someone else's resend", nor does an older copy take its place. A person's resend still stops it, and so does a
/// record on the message.
Method TestACopyIsReadAgain()
{
    Set a = ..Failed("9990000323^^^NHS^NH", 8, ..#NEVER, "OC"), copy = a, resend = "Shutter.Operation.EngineResend"
    Set case = ##class(Shutter.Store.Case).%OpenId(..Case("RS-COPY-1", $NAMESPACE, a, ""))
    Set case.Receiver = "Results Out", case.PatientId = "9990000323", case.PatientIdAuthority = "NHS"
    Do $$$AssertStatusOK(case.%Save(), "the message's own case, open")
    For i = 1:1:2 {
        Set copy = ..Copy(copy, 8, 1, ..#NEVER), lists = ..Run().lists, one = lists.offered.%Get(0)
        Do $$$AssertEquals($SELECT($ISOBJECT(one): one.headerId, 1: ""), copy, "copy " _ i _ " is offered in its message's place: " _ lists.refused.%ToJSON())
        Set row = ##class(Shutter.Store.ResendRecord).%New()
        Set row.RunId = "RUN-COPY-" _ i, row.Position = 1, row.Namespace = $NAMESPACE, row.Item = ..Item, row.OriginHeaderId = copy, row.State = "approved"
        Do $$$AssertStatusOK(row.%Save(), "a run that is to send it")
        Set ..Made("Shutter.Store.ResendRecord", row.%Id()) = ""
        Set check = $CLASSMETHOD(resend, "Recheck", $NAMESPACE, ..Item, copy, "Results Out", $CLASSMETHOD(resend, "RunCases", row.RunId), $CLASSMETHOD(resend, "RunHeaders", row.RunId))
        Do $$$AssertEquals(check.verdict _ " " _ check.headerId, "go " _ copy, "and it goes: " _ check.%ToJSON())
    }
    Set hand = ..Copy(a, 9, 0)
    Set check = $CLASSMETHOD(resend, "Recheck", $NAMESPACE, ..Item, copy, "Results Out", $LISTBUILD(case.CaseId), $LISTBUILD(copy))
    Do $$$AssertTrue((check.verdict = "stop") && (check.why [ "resent by hand"), "a person's resend stops it: " _ check.%ToJSON())
    Do ##class(Ens.MessageHeader).%DeleteId(hand)
    Do ..Ledger(a, "handled_by_hand", "appr1", "", "Typed in.")
    Set check = $CLASSMETHOD(resend, "Recheck", $NAMESPACE, ..Item, copy, "Results Out", $LISTBUILD(case.CaseId), $LISTBUILD(copy))
    Do $$$AssertTrue((check.verdict = "stop") && (check.why [ "handled by hand"), "so does a record on its message: " _ check.%ToJSON())
}

/// Two failed messages for one patient: both offered, no self-hit; a blank PID-3.4 holds that patient.
Method TestPatientCheck()
{
    Do ..Failed("9990000331^^^NHS^NH", 8, ..#NEVER, "PA")
    Do ..Failed("9990000331^^^NHS^NH", 8, ..#NEVER, "PB")
    Do ..Failed("9990000332^^^^NH", 8, ..#NEVER, "PC")
    Set out = ..Run()
    Do $$$AssertEquals(..Controls(out.lists.offered), "PA,PB", "one patient's two messages both offered")
    Do $$$AssertEquals(..Controls(out.lists.refused), "PC", "a blank authority held")
    Do $$$AssertTrue(out.lists.refused.%Get(0).reason [ "held by the patient check", out.lists.refused.%Get(0).reason)
}

/// The three shapes a message takes here, as $LISTBUILD(words, receiver, older, newer): two ADT of one patient (no order number),
/// an order and its replacement with a new number, and two results without an order number. Each text is without its control id.
Method Shapes() As %List
{
    Do ..OrdersReceiver()
    Quit $LISTBUILD(
        $LISTBUILD("two ADT of one patient", "Results Out", "ADT^A08", "", "ADT^A08", ""),
        $LISTBUILD("an order and its replacement with a new number", ..#LAB, "ORM^O01", "ORC|NW|N71", "ORM^O01", "ORC|RP|N72"),
        $LISTBUILD("two results without an order number", ..#LAB, "ORU^R01", "OBR|1|||PANEL1", "ORU^R01", "OBR|1|||PANEL1"))
}

/// The older (<var>at</var> 3) or the newer (5) message of a shape, lost before the connection opened.
Method Lost(shape As %List, at As %Integer, pid As %String, control As %String) As %String
{
    Set cr = $CHAR(13), type = $LIST(shape, at), order = $LIST(shape, at + 1)
    Set text = "MSH|^~\&|FAKESEND|SITE|FAKELIMS|LAB|20261105100000||" _ type _ "|" _ control _ "|P|2.5.1" _ cr _ "PID|1||" _ pid _ "||Testpatient^Alpha" _ $SELECT(order = "": "", 1: cr _ order)
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString(text, .sc)
    Set msg.DocType = "2.5.1:" _ $CASE($PIECE(type, "^"), "ADT": "ADT_A01", "ORM": "ORM_O01", : "ORU_R01")
    Do $$$AssertStatusOK(msg.%Save(), control _ " is stored")
    Set ..Made("EnsLib.HL7.Message", msg.%Id()) = ""
    Set id = ..Header(msg.%Id(), 8, "", 0, "")
    Do ..Log(id, ..#NEVER)
    Quit id
}

/// The lists for the test's item at the receiver of a shape.
Method ListsAt(shape As %List) As %DynamicObject
{
    Quit ##class(Shutter.Util.ResendSet).Lists($NAMESPACE, ..Item, "2000-01-01 00:00:00", "2999-12-31 23:59:59", $LIST(shape, 2)).lists
}

/// An approved run's rows on the headers of a list, in its order.
Method Approved(runId As %String, headers As %List)
{
    For i = 1:1:$LISTLENGTH(headers) {
        Set row = ##class(Shutter.Store.ResendRecord).%New()
        Set row.RunId = runId, row.Position = i, row.Namespace = $NAMESPACE, row.Item = ..Item, row.OriginHeaderId = $LIST(headers, i), row.State = "approved"
        Do $$$AssertStatusOK(row.%Save(), runId _ ", message " _ i)
        Set ..Made("Shutter.Store.ResendRecord", row.%Id()) = ""
    }
}

/// What the sender's own recheck says of a message of a run: {"verdict", "headerId" or "why"}.
Method Again(shape As %List, runId As %String, headerId As %String) As %DynamicObject
{
    Set resend = "Shutter.Operation.EngineResend"
    Quit $CLASSMETHOD(resend, "Recheck", $NAMESPACE, ..Item, headerId, $LIST(shape, 2), $CLASSMETHOD(resend, "RunCases", runId), $CLASSMETHOD(resend, "RunHeaders", runId))
}

/// Shutter sent the newer of a patient's two lost messages again, and its copy got through or is on its way: the older one is
/// not offered any more, and a run approved before that does not send it, or the receiver would end with the older data. A copy
/// resent by hand from the Message Viewer does the same.
Method TestANewerOneShutterSentHoldsTheOlder()
{
    Set shapes = ..Shapes(), n = 0
    For i = 1:1:$LISTLENGTH(shapes) {
        Set shape = $LIST(shapes, i)
        For how = $LISTBUILD(9, 1, "Shutter's copy got through"), $LISTBUILD(3, 1, "Shutter's copy is on its way"), $LISTBUILD(9, 0, "a copy by hand got through") {
            Set n = n + 1, pid = "99900004" _ (10 + n) _ "^^^NHS^NH", run = "RUN-OLDER-" _ n, what = $LIST(shape, 1) _ ", " _ $LIST(how, 3) _ ": "
            Set ..Item = ..Item _ "x"
            Set older = ..Lost(shape, 3, pid, "OLD" _ n), newer = ..Lost(shape, 5, pid, "NEW" _ n)
            Do $$$AssertEquals(..Controls(..ListsAt(shape).offered), "OLD" _ n _ ",NEW" _ n, what _ "both are offered while both are lost")
            Do ..Approved(run, $LISTBUILD(older))
            Do ..Copy(newer, $LIST(how, 1), $LIST(how, 2))
            Set lists = ..ListsAt(shape)
            Do $$$AssertEquals(..Controls(lists.offered), "", what _ "the older one is not offered")
            Do $$$AssertTrue(lists.refused.%ToJSON() [ ("held by the patient check: a newer message for identifier " _ $PIECE(pid, "^")), what _ "held, and the reason says why: " _ lists.refused.%ToJSON())
            Set check = ..Again(shape, run, older)
            Do $$$AssertEquals(check.verdict, "skip", what _ "and the sender does not send it: " _ check.%ToJSON())
        }
    }
}

/// An A08 of a patient was lost, and the merge of that patient into another got through: the A08 would bring the old number back at
/// the receiver. It is not offered, and a run that had it approved does not send it. Another patient's A08 goes.
Method TestAMergeAtTheReceiverHoldsTheMergedPatientsMessages()
{
    Set shape = $LIST(..Shapes(), 1), run = "RUN-MERGED", old = "9990000471^^^NHS^NH", cr = $CHAR(13)
    Set older = ..Lost(shape, 3, old, "OLDA"), another = ..Lost(shape, 3, "9990000473^^^NHS^NH", "OLDC")
    Do $$$AssertEquals(..Controls(..ListsAt(shape).offered), "OLDA,OLDC", "both are offered while there is no merge")
    Do ..Approved(run, $LISTBUILD(older, another))
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|FAKESEND|SITE|FAKELIMS|LAB|20261105100000||ADT^A40^ADT_A39|MERGE1|P|2.5.1" _ cr _ "EVN|A40|20261105100000" _ cr _ "PID|1||9990000472^^^NHS^NH||Testpatient^Alpha" _ cr _ "MRG|" _ old, .sc)
    Set msg.DocType = "2.5.1:ADT_A39"
    Do $$$AssertStatusOK(msg.%Save(), "the merge is stored")
    Set ..Made("EnsLib.HL7.Message", msg.%Id()) = ""
    Do ..Header(msg.%Id(), 9, "", 0, "")
    Set lists = ..ListsAt(shape)
    Do $$$AssertEquals(..Controls(lists.offered), "OLDC", "the merged patient's is not offered, the other's is")
    Do $$$AssertTrue(lists.refused.%ToJSON() [ "held by the patient check: a newer merge of identifier 9990000471 (NHS)", "and the reason says why: " _ lists.refused.%ToJSON())
    Set check = ..Again(shape, run, older)
    Do $$$AssertEquals(check.verdict, "skip", "the sender does not send it: " _ check.%ToJSON())
    Set check = ..Again(shape, run, another)
    Do $$$AssertEquals(check.verdict, "go", "and sends the other's: " _ check.%ToJSON())
}

/// Shutter sent the newer one again and the receiver refused it because it already had it (closed_as_present, on the message or
/// on Shutter's earlier copy of it): the receiver has the newer data, so the older one is not offered and not sent. The older one
/// refused like that holds nothing.
Method TestTheReceiverAlreadyHasTheNewer()
{
    Set shapes = ..Shapes(), shapes = shapes _ $LISTBUILD($LISTBUILD("two results on one order", ..#LAB, "ORU^R01", "ORC|RE|N74", "ORU^R01", "ORC|RE|N74")), n = 0
    For i = 1:1:$LISTLENGTH(shapes) {
        Set shape = $LIST(shapes, i)
        For refused = "message", "copy" {
            Set n = n + 1, pid = "99900004" _ (50 + n) _ "^^^NHS^NH", run = "RUN-HELD-" _ n, what = $LIST(shape, 1) _ ", its " _ refused _ " refused: "
            Set ..Item = ..Item _ "x"
            Set older = ..Lost(shape, 3, pid, "OLD" _ n), sent = ..Lost(shape, 5, pid, "NEW" _ n)
            Do ..Approved(run, $LISTBUILD(older))
            Set:refused="copy" sent = ..Copy(sent, 8, 1, ..#NEVER)
            Do ..Copy(sent, 5, 1, ..#SUSPENDING), ..Ledger(sent, "closed_as_present", "appr1", "", "The receiver reported it already holds this message.")
            Set lists = ..ListsAt(shape), why = $SELECT(lists.refused.%Size(): lists.refused.%Get(0).reason, 1: "")
            Do $$$AssertEquals(..Controls(lists.closed), "NEW" _ n, what _ "the newer one is closed")
            Do $$$AssertEquals(..Controls(lists.offered), "", what _ "the older one is not offered")
            Do $$$AssertTrue((why [ " is one the receiver already has (control id NEW") || (why [ "replaces an order (ORC-1 RP)"), what _ "held, and the reason says why: " _ why)
            Set check = ..Again(shape, run, older)
            Do $$$AssertEquals(check.verdict, "skip", what _ "and the sender does not send it: " _ check.%ToJSON())
        }
        Set ..Item = ..Item _ "x"
        Set older = ..Lost(shape, 3, pid, "OLDH"), newer = ..Lost(shape, 5, pid, "NEWL")
        Do ..Copy(older, 5, 1, ..#SUSPENDING), ..Ledger(older, "closed_as_present", "appr1", "", "The receiver reported it already holds this message.")
        Do $$$AssertEquals(..Controls(..ListsAt(shape).offered), "NEWL", $LIST(shape, 1) _ ": the older one, already there, holds nothing")
    }
}

/// The newer one got to the receiver and its answer was lost, under its own header, Shutter's copy of it or one by hand: the
/// receiver may have the newer data, so the older one is not offered and not sent, in the newer one's run or in another. The
/// message that the list calls reached is the one that holds. A refusal says that the receiver has not got it, and holds nothing
/// but the same order.
Method TestANewerOneWithoutAnAnswerHoldsTheOlder()
{
    Set shapes = ..Shapes(), shapes = shapes _ $LISTBUILD($LISTBUILD("two results on one order", ..#LAB, "ORU^R01", "ORC|RE|N76", "ORU^R01", "ORC|RE|N76")), n = 0
    For i = 1:1:$LISTLENGTH(shapes) {
        Set shape = $LIST(shapes, i)
        For words = ..#READTIMEOUT, ..#LOSTREAD, ..#REFUSED {
            For how = "itself", "copy", "hand" {
                Set n = n + 1, pid = "99900005" _ (10 + n) _ "^^^NHS^NH", run = "RUN-LOST-" _ n, refused = (words = ..#REFUSED)
                Set what = $LIST(shape, 1) _ ", the newer one " _ $PIECE($PIECE(words, ">", 2), ":") _ ", " _ how _ ": "
                Set ..Item = ..Item _ "x"
                Set older = ..Lost(shape, 3, pid, "OLD" _ n), newer = ..Lost(shape, 5, pid, "NEW" _ n)
                If how = "itself" { Do ..Log(newer, words) } Else { Do ..Copy(newer, 8, how = "copy", words) }
                Do ..Approved(run, $LISTBUILD(older)), ..Approved(run _ "-BOTH", $LISTBUILD(older, newer))
                Set lists = ..ListsAt(shape), why = lists.refused.%ToJSON()
                Do $$$AssertEquals(..Controls(lists.reached), $SELECT(how = "itself": "NEW" _ n, 1: ""), what _ "what the list calls reached")
                If refused && (i < 4) {
                    Do $$$AssertEquals(..Controls(lists.offered), "OLD" _ n, what _ "the older one is offered: " _ why)
                    Do $$$AssertEquals(..Again(shape, run, older).verdict, "go", what _ "and the sender sends it")
                    Continue
                }
                Do $$$AssertEquals(..Controls(lists.offered), "", what _ "the older one is not offered")
                Do:'refused $$$AssertTrue((why [ " may have reached the receiver (no answer came) (control id NEW") || (why [ "replaces an order (ORC-1 RP)") || ((how '= "itself") && (why [ "a newer message on the same order (placer N76), header ")), what _ "held, and the reason says why: " _ why)
                For which = run, $SELECT(refused: "", 1: run _ "-BOTH") {
                    Continue:which=""
                    Set check = ..Again(shape, which, older)
                    Do $$$AssertEquals(check.verdict, "skip", what _ "and the sender does not send it, in " _ which _ ": " _ check.%ToJSON())
                }
            }
        }
    }
    // The other way round: the copy of the older one that timed out holds nothing.
    For i = 1:1:$LISTLENGTH(shapes) {
        Set shape = $LIST(shapes, i), ..Item = ..Item _ "x"
        Set older = ..Lost(shape, 3, "9990000509^^^NHS^NH", "OLDT"), newer = ..Lost(shape, 5, "9990000509^^^NHS^NH", "NEWT")
        Do ..Copy(older, 8, 1, ..#READTIMEOUT)
        Set lists = ..ListsAt(shape)
        Do $$$AssertEquals(..Controls(lists.offered), "NEWT", $LIST(shape, 1) _ ": the older one's copy, with no answer, holds nothing: " _ lists.refused.%ToJSON())
    }
}

/// A newer message that failed holds the older one unless its log proves that the receiver doesn't have it: every row says that
/// nothing was written, or the receiver refused this very message. One set aside in the queue, with no row at all, was never tried.
Method TestANewerOneWhoseLogDoesntRuleItOutHoldsTheOlder()
{
    Set base = "ERROR <Ens>ErrGeneral: Suspending HL7 Message body 1@EnsLib.HL7.Message / 1 because response 2@EnsLib.HL7.Message MSA code '", read = "' matched ReplyCodeActions 1-6 : ':?E=S', resulting in Action code S :  MSH|^~\&|LAB|LAB|X|X|202611070100||ACK|1|P|2.4"
    Set written = "ERROR <Ens>ErrOutConnectionLost: Lost HL7 Write connection to 127.0.0.1:7202 - detected via ERROR #5002: ObjectScript error: <WRITE>FlushWrite+3"
    Set shapes = ..Shapes(), n = 0
    For i = 1:1:$LISTLENGTH(shapes) {
        Set shape = $LIST(shapes, i)
        For row = $LISTBUILD("a reply with no MSA", 8, base _ "~NoMSA" _ read, 1), $LISTBUILD("an AA that names another", 5, base _ "AA" _ read _ " MSA|AA|OTHER", 1), $LISTBUILD("an AE that names another", 5, base _ "AE" _ read _ " MSA|AE|OTHER|No such ward", 1), $LISTBUILD("lost while writing", 8, written, 1), $LISTBUILD("words not known", 8, "ERROR #5001: words that the class does not know", 1),
            $LISTBUILD("Error with no rows", 8, "", 1), $LISTBUILD("aborted while it was tried", 7, written, 1),
            $LISTBUILD("an AE", 5, base _ "AE" _ read _ " MSA|AE|NEW#|No such ward", 0), $LISTBUILD("an AR, then the end of its message", 8, base _ "AR" _ read _ " MSA|AR|NEW# ERR||PID", 0), $LISTBUILD("never opened", 8, ..#NEVER, 0), $LISTBUILD("aborted from the queue", 7, "", 0), $LISTBUILD("discarded from the queue", 4, "", 0), $LISTBUILD("suspended in the queue", 5, "", 0), $LISTBUILD("aborted after a failed connect", 7, ..#NEVER, 0) {
            Set n = n + 1, pid = "99900007" _ (10 + n) _ "^^^NHS^NH", run = "RUN-OPEN-" _ n, what = $LIST(shape, 1) _ ", the newer one: " _ $LIST(row, 1) _ ": ", ..Item = ..Item _ "x"
            Set older = ..Lost(shape, 3, pid, "OLD" _ n), newer = ..Lost(shape, 5, pid, "NEW" _ n)
            // Lost leaves a row of a failed connect, which is not this one's story.
            Do ##class(Ens.Util.Log).%DeleteId($ORDER(..Made("Ens.Util.Log", ""), -1))
            Do:$LIST(row, 3)'="" ..Log(newer, $REPLACE($LIST(row, 3), "NEW#", "NEW" _ n))
            Set h = ##class(Ens.MessageHeader).%OpenId(newer), h.Status = $LIST(row, 2)
            Do $$$AssertStatusOK(h.%Save(), what _ "its status")
            Do ..Approved(run, $LISTBUILD(older)), ..Approved(run _ "-BOTH", $LISTBUILD(older, newer))
            Set lists = ..ListsAt(shape), offered = ..Controls(lists.offered), why = lists.refused.%ToJSON()
            If $LIST(row, 4) {
                Do $$$AssertTrue('$LISTFIND($LISTFROMSTRING(offered), "OLD" _ n), what _ "the older one is not offered: " _ offered)
                Do $$$AssertTrue((why [ (" may have reached the receiver (its log doesn't rule it out) (control id NEW" _ n _ ")")) || (why [ "replaces an order (ORC-1 RP)"), what _ "held, and the reason says why: " _ why)
            } Else {
                Do $$$AssertTrue(+$LISTFIND($LISTFROMSTRING(offered), "OLD" _ n), what _ "the older one is offered: " _ why)
            }
            For which = run, run _ "-BOTH" {
                Set check = ..Again(shape, which, older)
                Do $$$AssertEquals(check.verdict, $SELECT($LIST(row, 4): "skip", 1: "go"), what _ "and the sender, in " _ which _ ": " _ check.%ToJSON())
            }
        }
    }
}

/// Both messages are in one approved run, and the engine has the newer one again under its own header (a script or an administrator
/// resubmitted it): on its way or delivered, it holds the older one. While it is only lost, the older one goes first.
Method TestAMemberTheEngineDeliveredHoldsTheOlder()
{
    Set shapes = ..Shapes(), shapes = shapes _ $LISTBUILD($LISTBUILD("two results on one order", ..#LAB, "ORU^R01", "ORC|RE|N77", "ORU^R01", "ORC|RE|N77")), n = 0
    For i = 1:1:$LISTLENGTH(shapes) {
        Set shape = $LIST(shapes, i)
        For status = 9, 3, 2 {
            Set n = n + 1, pid = "99900005" _ (60 + n) _ "^^^NHS^NH", run = "RUN-MEMBER-" _ n, what = $LIST(shape, 1) _ ", the newer one at status " _ status _ ": "
            Set ..Item = ..Item _ "x"
            Set older = ..Lost(shape, 3, pid, "OLD" _ n), newer = ..Lost(shape, 5, pid, "NEW" _ n)
            Do ..Approved(run, $LISTBUILD(older, newer))
            Do $$$AssertEquals(..Again(shape, run, older).verdict, "go", what _ "before that the older one goes")
            Set h = ##class(Ens.MessageHeader).%OpenId(newer), h.Status = status
            Do $$$AssertStatusOK(h.%Save(), what _ "the engine has it again")
            Set check = ..Again(shape, run, older)
            Do $$$AssertEquals(check.verdict, "skip", what _ "then it does not: " _ check.%ToJSON())
        }
    }
}

/// The other way round: a run sends a patient's two messages in their order, and the copy of the older one, made after the newer
/// one arrived, never holds the newer: not in the same run, and not once that run was halted and the rest is listed and approved again.
Method TestTheCopyOfAnOlderOneHoldsNothing()
{
    Set shapes = ..Shapes(), shapes = shapes _ $LISTBUILD($LISTBUILD("two results on one order", ..#LAB, "ORU^R01", "ORC|RE|N73", "ORU^R01", "ORC|RE|N73"))
    For i = 1:1:$LISTLENGTH(shapes) {
        Set shape = $LIST(shapes, i), pid = "99900004" _ (30 + i) _ "^^^NHS^NH", run = "RUN-ORDER-" _ i, what = $LIST(shape, 1) _ ": "
        Set ..Item = ..Item _ "x"
        Set older = ..Lost(shape, 3, pid, "OLD" _ i), newer = ..Lost(shape, 5, pid, "NEW" _ i)
        Do ..Approved(run, $LISTBUILD(older, newer))
        Set check = ..Again(shape, run, older)
        Do $$$AssertEquals(check.verdict, "go", what _ "the older one goes first: " _ check.%ToJSON())
        Do ..Copy(older, 9, 1)
        Set check = ..Again(shape, run, newer)
        Do $$$AssertEquals(check.verdict, "go", what _ "then the newer one, in the same run: " _ check.%ToJSON())
        Set lists = ..ListsAt(shape)
        Do $$$AssertEquals(..Controls(lists.offered), "NEW" _ i, what _ "halted in between, the newer one is offered again: " _ lists.refused.%ToJSON())
        Do ..Approved(run _ "-B", $LISTBUILD(newer))
        Set check = ..Again(shape, run _ "-B", newer)
        Do $$$AssertEquals(check.verdict, "go", what _ "and goes in the second run: " _ check.%ToJSON())
    }
}

/// Shutter's never-opened copy, offered in its message's place, is as old as that message, though its header is the newest: a
/// newer message that arrived before the copy was made holds it once it is at the receiver, by Shutter's second copy of it, by the
/// engine under its own header, or typed in by hand. While both are lost, both are offered.
Method TestACopyIsAsOldAsItsMessage()
{
    Set shapes = ..Shapes(), n = 0
    For i = 1:1:$LISTLENGTH(shapes) {
        Set shape = $LIST(shapes, i)
        For how = "copy", "engine", "typed" {
            Set n = n + 1, pid = "99900004" _ (40 + n) _ "^^^NHS^NH", run = "RUN-AGE-" _ n, what = $LIST(shape, 1) _ ", " _ how _ ": "
            Set ..Item = ..Item _ "x"
            Set older = ..Lost(shape, 3, pid, "OLD" _ n), newer = ..Lost(shape, 5, pid, "NEW" _ n)
            Set copy = ..Copy(older, 8, 1, ..#NEVER), lists = ..ListsAt(shape)
            Do $$$AssertEquals(..Controls(lists.offered), "OLD" _ n _ ",NEW" _ n, what _ "both lost, both offered: " _ lists.refused.%ToJSON())
            Do $$$AssertEquals(lists.offered.%Get(0).headerId, copy, what _ "the older one by its copy")
            Do ..Approved(run, $LISTBUILD(copy))
            If how = "copy" {
                Do ..Copy(..Copy(newer, 8, 1, ..#NEVER), 9, 1)
            } ElseIf how = "engine" {
                Set h = ##class(Ens.MessageHeader).%OpenId(newer), h.Status = 9
                Do $$$AssertStatusOK(h.%Save(), what _ "the newer one completed under its own header")
            } Else {
                Do ..Ledger(newer, "handled_by_hand", "", "appr1", "Typed in.")
            }
            Set lists = ..ListsAt(shape)
            Do $$$AssertEquals(..Controls(lists.offered), "", what _ "the older one is not offered: " _ lists.offered.%ToJSON())
            Set check = ..Again(shape, run, copy)
            Do $$$AssertEquals(check.verdict, "skip", what _ "and the sender does not send it: " _ check.%ToJSON())
        }
    }
}

/// The same for a merge: Shutter's case on one, opened after the message was created and before Shutter's copy of it was, holds
/// the message and the copy that stands in its place. One opened before the message was created holds neither.
Method TestAMergeBeforeTheCopyHoldsIt()
{
    Set shape = $LISTBUILD("two results on one order", ..#LAB, "ORU^R01", "ORC|RE|N75", "ORU^R01", "ORC|RE|N75")
    Do ..OrdersReceiver()
    For row = $LISTBUILD(-2, "skip", "9990000471"), $LISTBUILD(-3600, "go", "9990000472") {
        Set pid = $LIST(row, 3), ..Item = ..Item _ "x", run = "RUN-MERGE-" _ pid, what = "a merge " _ $LIST(row, 1) _ " s from now: "
        Set message = ..Lost(shape, 3, pid _ "^^^NHS^NH", "M" _ pid)
        Set h = ##class(Ens.MessageHeader).%OpenId(message), h.TimeCreated = $TRANSLATE($EXTRACT(##class(Shutter.Util.Time).FromNow(-4), 1, 19), "T", " ") _ ".000"
        Do $$$AssertStatusOK(h.%Save(), what _ "the message is four seconds old")
        Set case = ##class(Shutter.Store.Case).%OpenId(..Case("RS-MERGE-" _ pid, $NAMESPACE, "", ""))
        Set case.Event = "merge", case.Receiver = "Bed Manager Out", case.PatientId = "9990000479", case.PatientIdAuthority = "NHS", case.PriorPatientId = pid, case.PriorPatientIdAuthority = "NHS"
        Set case.OpenedAt = ##class(Shutter.Util.Time).FromNow($LIST(row, 1))
        Do $$$AssertStatusOK(case.%Save(), what _ "Shutter's case on it")
        For one = "message", "copy" {
            Set header = $SELECT(one = "message": message, 1: ..Copy(message, 8, 1, ..#NEVER)), lists = ..ListsAt(shape)
            Do $$$AssertEquals(..Controls(lists.offered), $SELECT($LIST(row, 2) = "go": "M" _ pid, 1: ""), what _ "the list, by its " _ one _ ": " _ lists.refused.%ToJSON())
            Do ..Approved(run _ one, $LISTBUILD(header))
            Set check = ..Again(shape, run _ one, header)
            Do $$$AssertEquals(check.verdict, $LIST(row, 2), what _ "the sender, by its " _ one _ ": " _ check.%ToJSON())
            Do:check.verdict="skip" $$$AssertTrue(check.why [ ("is a merge naming identifier " _ pid _ " (NHS), opened after this message was created"), what _ "and why: " _ check.why)
        }
    }
}

/// A case from another production names its header there by SourceNamespace and OriginHeaderId; its SourceHeaderId is
/// Shutter's own copy, whose id can equal a header id of the watched namespace, and must never match one (found on the
/// Pathology rig, O7.b: the run took another receiver's case for a message's own, so the patient check held the message).
Method TestCaseRowsByNamespace()
{
    Set rs = "Shutter.Util.ResendSet", here = $NAMESPACE
    Set own = ..Case("RS-T-OWN", "LABSITE-T", 990000156, 990000223)
    Set other = ..Case("RS-T-OTHER", "OTHERNS-T", 990000107, 990000156)
    Set local = ..Case("RS-T-LOCAL", "", "", 990000156)
    Set got = $CLASSMETHOD(rs, "CaseRows", "LABSITE-T", 990000156)
    Do $$$AssertEquals(got.%Size(), 1, "one case on LABSITE-T's header 990000156: " _ got.%ToJSON())
    Do $$$AssertEquals(got.%Get(0).caseId, "RS-T-OWN", "the case whose origin is that header, not the one whose stored copy has that id")
    Do $$$AssertEquals($LISTTOSTRING($CLASSMETHOD(rs, "CasesOf", "LABSITE-T", [{"headerId": 990000156}])), "RS-T-OWN", "CasesOf likewise")
    Set got = $CLASSMETHOD(rs, "CaseRows", here, 990000156)
    Do $$$AssertEquals(got.%Size(), 1, "in Shutter's own namespace, its own feed's case on header 990000156: " _ got.%ToJSON())
    Do $$$AssertEquals(got.%Get(0).caseId, "RS-T-LOCAL", "and only that one")
    Do $$$AssertEquals($CLASSMETHOD(rs, "CaseRows", "OTHERNS-T", 990000156).%Size(), 0, "OTHERNS-T's header 990000156 has no case")
}

Method Case(caseId As %String, ns As %String, origin As %String, source As %String) As %String
{
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.CaseId = caseId, c.OperationKey = "LAB^NHS^999000^^result^2026-11-09T08:00:00Z", c.Receiver = "ResendSet Test Out"
    Set c.FailureKind = "delivery_failed", c.State = "escalated", c.OpenedAt = "2026-11-09T08:00:00Z"
    Set c.SourceNamespace = ns, c.OriginHeaderId = origin, c.SourceHeaderId = source
    Do c.%Save()
    Set ..Made("Shutter.Store.Case", c.%Id()) = ""
    Quit c.%Id()
}

/// A message whose case one of the site's own entries stopped (CONTRACTS 6.8) is held, never offered: refused with the
/// entry and its instructions, for the person who decides on its case. A send run reads it again and skips it.
Method TestASiteEntrysCaseIsHeld()
{
    Do ..Failed("9990000351^^^NHS^NH", 8, ..#NEVER, "SA")
    Set held = ..Failed("9990000352^^^NHS^NH", 8, ..#NEVER, "SB")
    Do $$$AssertEquals(..Controls(..Run().lists.offered), "SA,SB", "both offered while no site entry stopped a case")
    Set c = ..Case("RS-SITE-1", $NAMESPACE, held, "")
    Set case = ##class(Shutter.Store.Case).%OpenId(c)
    Set summary = {"catalogue": {"decision": "person", "entry": "L7", "outcome": "escalate", "matches": [{"id": "L7", "version": 1, "origin": "site", "decides": "person", "title": "Results for the renal unit", "instructions": "Ring the renal registrar before anything is sent."}]}}
    Set snap = ##class(Shutter.Store.Snapshot).Begin(case, 300)
    Do $$$AssertStatusOK(snap.Seal(summary), "the case's evidence names the site entry")
    Do $$$AssertStatusOK(case.SetSnapshot(snap), "as its current evidence")
    Try {
        Set out = ..Run()
        Do $$$AssertEquals(..Controls(out.lists.offered), "SA", "the stopped case's message is not offered")
        Do $$$AssertEquals(..Controls(out.lists.refused), "SB", "it is held")
        Set reason = out.lists.refused.%Get(0).reason
        Do $$$AssertTrue(reason [ "held by the site's own scenario L7 on case RS-SITE-1", "naming the entry and the case: " _ reason)
        Do $$$AssertTrue(reason [ "Ring the renal registrar", "with the site's instructions")
        Set check = ##class(Shutter.Operation.EngineResend).Recheck($NAMESPACE, ..Item, held, "Results Out", "")
        Do $$$AssertEquals(check.verdict, "skip", "a send run reads it again and skips it")
        Do $$$AssertTrue(check.why [ "L7", "saying why: " _ check.why)
    } Catch ex {
        Do $$$AssertTrue(0, "failed: " _ ex.DisplayString())
    }
    Do ##class(Shutter.Store.Case).%OpenId(c).SetSnapshot("")
    Do ##class(Shutter.Store.Snapshot).%DeleteId(snap.%Id())
    Kill ^Shutter.Counter("snapshot", c)
}

/// A case that recorded one of the site's own entries is held by it whatever its current evidence matches (here a
/// shipped entry's), and a case already closed is said as closed, never as one a person still decides on.
Method TestARecordedEntryHoldsTheMessage()
{
    Set held = ..Failed("9990000361^^^NHS^NH", 8, ..#NEVER, "SC")
    Set c = ..Case("RS-SITE-2", $NAMESPACE, held, "")
    Set case = ##class(Shutter.Store.Case).%OpenId(c)
    Set summary = {"catalogue": {"decision": "policy", "entry": "E2", "outcome": "resend", "matches": [{"id": "E2", "version": 1, "decides": "policy", "title": "A transfer the receiver was unavailable for"}]}}
    Set snap = ##class(Shutter.Store.Snapshot).Begin(case, 300)
    Do $$$AssertStatusOK(snap.Seal(summary), "the case's current evidence is a shipped entry's")
    Do $$$AssertStatusOK(case.SetSnapshot(snap), "as its current evidence")
    Do $$$AssertStatusOK(case.MarkSiteEntry("L7"), "an earlier investigation matched the site's L7")
    Try {
        Set why = ##class(Shutter.Util.ResendSet).SiteHold($NAMESPACE, held)
        Do $$$AssertTrue(why [ "held by the site's own scenario L7 on case RS-SITE-2: a person decides on its case", "held by the record: " _ why)
        Set check = ##class(Shutter.Operation.EngineResend).Recheck($NAMESPACE, ..Item, held, "Results Out", "")
        Do $$$AssertEquals(check.verdict, "skip", "a send run skips it")
        Set case.State = "resolved", case.Disposition = "handled_by_hand", case.ClosedAt = "2026-11-16T09:00:00Z"
        Do $$$AssertStatusOK(case.%Save(), "a person closed the case by hand")
        Set why = ##class(Shutter.Util.ResendSet).SiteHold($NAMESPACE, held)
        Do $$$AssertTrue(why [ "its case was closed (handled_by_hand) at 2026-11-16T09:00:00Z, and the hold stays", "still held, said as closed: " _ why)
        Do $$$AssertNotTrue(why [ "a person decides on its case", "never as one still waiting")
    } Catch ex {
        Do $$$AssertTrue(0, "failed: " _ ex.DisplayString())
    }
    Do ##class(Shutter.Store.Case).%OpenId(c).SetSnapshot("")
    Do ##class(Shutter.Store.Snapshot).%DeleteId(snap.%Id())
    Kill ^Shutter.Counter("snapshot", c)
}

/// After a send, a message's case that one of the site's own entries now holds is not resolved by the run: what was sent
/// goes on it as a note, and it is left for the person (EngineResend.Resolve, as the run's settle and a late settle call it).
Method TestASentMessagesHeldCaseIsLeftForAPerson()
{
    Set c = ..Case("RS-SITE-3", $NAMESPACE, "UT-RS-H3-" _ $JOB, "")
    Set case = ##class(Shutter.Store.Case).%OpenId(c)
    Do $$$AssertStatusOK(case.MarkSiteEntry("L7"), "the case recorded the site's L7 after the send")
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open({"name": ("ResendSet Test Out " _ $JOB), "watch": {"namespace": ($NAMESPACE), "item": (..Item)}, "runbook": "", "call": "", "approvers": []}, "cant_tell", "a test", "unit", .o), "an outage")
    Set ..Made("Shutter.Store.Outage", o.%Id()) = ""
    Do ##class(Shutter.Operation.EngineResend).Resolve($NAMESPACE, "UT-RS-H3-" _ $JOB, "Resent by Shutter; new header 9 Completed.", o)
    Set case = ##class(Shutter.Store.Case).%OpenId(c)
    Do $$$AssertEquals(case.State, "escalated", "the case is left as it was")
    Set text = ""
    &sql(SELECT TOP 1 Text INTO :text FROM Shutter_Store.CaseEvent WHERE "Case" = :c AND Kind = 'note' ORDER BY ID DESC)
    Do $$$AssertTrue(text [ "Resent by Shutter", "what was sent is noted: " _ text)
    Do $$$AssertTrue(text [ "L7 asks a person", "with the entry")
    Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Shutter_Store.CaseEvent WHERE ""Case"" = ?", c)
}

/// A run's message held for one of the site's own entries is not the run's any more: its case is left out of the cases
/// the later messages' patient check ignores, so a later message of the same patient is held behind it.
Method TestAHeldMessagesCaseIsNotTheRunsAnyMore()
{
    Set run = "UT-RUN-" _ $JOB
    For n = 1, 2 {
        Set r = ##class(Shutter.Store.ResendRecord).%New()
        Set r.RunId = run, r.Position = n, r.Namespace = $NAMESPACE, r.Item = ..Item, r.OriginHeaderId = "UT-RUN-H" _ n, r.CaseId = "RS-RUN-" _ n
        If n = 1 Set r.State = "stopped", r.Words = "not sent: held by the site's own scenario L7 on case RS-RUN-1: a person decides on its case"
        If n = 2 Set r.State = "approved"
        Do $$$AssertStatusOK(r.%Save(), "row " _ n)
        Set ..Made("Shutter.Store.ResendRecord", r.%Id()) = ""
    }
    Set cases = ##class(Shutter.Operation.EngineResend).RunCases(run)
    Do $$$AssertNotTrue($LISTFIND(cases, "RS-RUN-1"), "the held message's case is not the run's: " _ $LISTTOSTRING(cases))
    Do $$$AssertTrue($LISTFIND(cases, "RS-RUN-2"), "the other message's is")
}

/// The digest moves with the set and stands still without a change.
Method TestDigest()
{
    Do ..Failed("9990000341^^^NHS^NH", 8, ..#NEVER, "DA")
    Set one = ..Run().set.digest
    Do $$$AssertEquals(..Run().set.digest, one, "the same set, the same digest")
    Do ..Failed("9990000342^^^NHS^NH", 8, ..#NEVER, "DB")
    Do $$$AssertNotEquals(..Run().set.digest, one, "another member moves it")
}

/// The two message classes compile and keep their properties, with no sender.
Method TestMessages()
{
    Set rq = ##class(Shutter.Msg.EngineResendRequest).%New()
    Set rq.OriginHeaderId = "12", rq.Namespace = "PATHOLOGY", rq.ApprovalId = "AP-1", rq.CaseId = "C-000001"
    Do $$$AssertStatusOK(rq.%Save(), "the request saves")
    Set ..Made("Shutter.Msg.EngineResendRequest", rq.%Id()) = ""
    Set back = ##class(Shutter.Msg.EngineResendRequest).%OpenId(rq.%Id())
    Do $$$AssertEquals(back.OriginHeaderId _ "/" _ back.Namespace _ "/" _ back.ApprovalId _ "/" _ back.CaseId, "12/PATHOLOGY/AP-1/C-000001", "and reads back")
    Set rs = ##class(Shutter.Msg.EngineResendResult).%New()
    Set rs.NewHeaderId = "13", rs.Status = "Completed", rs.Words = "sent once"
    Do $$$AssertStatusOK(rs.%Save(), "the result saves")
    Set ..Made("Shutter.Msg.EngineResendResult", rs.%Id()) = ""
}

/// O5 in process (v1.53): five never-opened results on their own orders, a newer Completed result of another order for the
/// same NHS number, and an open case on a third: all five are offered, and their rows say they are older than a result of
/// another order.
Method TestOtherOrdersOffered()
{
    Do ..OrdersReceiver()
    Set five = ""
    For i = 1:1:5 { Do ..FailedOrder("9997001101^^^NHS^NH", 8, ..#NEVER, "N5" _ i, "N5" _ i) Set five = five _ $SELECT(five = "": "", 1: ",") _ "N5" _ i }
    Set timed = ..FailedOrder("9997001101^^^NHS^NH", 8, ..#READTIMEOUT, "T5", "T5")
    Do ..FailedOrder("9997001101^^^NHS^NH", 9, "", "C5", "C5")
    // The read timeout's case, on its own order, with Shutter's stored copy.
    Set copy = ..Header(##class(EnsLib.HL7.Message).%OpenId(##class(Ens.MessageHeader).%OpenId(timed).MessageBodyId).%Id(), 9, "", 0, "")
    Set h = ##class(Ens.MessageHeader).%OpenId(copy)
    Set h.TargetConfigName = "ResendSet Case Intake Store"
    Do h.%Save()
    Set c = ..Case("RS-T-O5", "", "", copy)
    Set case = ##class(Shutter.Store.Case).%OpenId(c)
    Set case.Receiver = ..#LAB, case.PatientId = "9997001101", case.PatientIdAuthority = "NHS", case.SourceNamespace = ""
    Do case.%Save()
    Set out = ##class(Shutter.Util.ResendSet).Lists($NAMESPACE, ..Item, "2000-01-01 00:00:00", "2999-12-31 23:59:59", ..#LAB)
    Do $$$AssertEquals(..Controls(out.lists.offered), five, "the five never-opened results are offered: " _ out.lists.refused.%ToJSON())
    Do $$$AssertEquals(..Controls(out.lists.reached), "T5", "the read timeout reached the receiver")
    Do $$$AssertTrue(out.lists.offered.%Get(0).reason [ ##class(Shutter.Util.ResendSet).#OLDER, "the row says it is older: " _ out.lists.offered.%Get(0).reason)
    Do $$$AssertEquals(out.set.setPolicyVersion, "2026-11-15.1", "the rules' version moved")
}

/// A resend of Shutter's that failed (its clone Suspended): read again, the message is refused and never offered again.
Method TestFailedCloneNotOfferedAgain()
{
    Set a = ..Failed("9990000351^^^NHS^NH", 8, ..#NEVER, "FA")
    Do ..Copy(a, 5, 1, ..#SUSPENDING)
    Set out = ..Run()
    Do $$$AssertEquals(..Controls(out.lists.offered), "", "not offered")
    Do $$$AssertTrue((..Controls(out.lists.refused) = "FA") && (out.lists.refused.%Get(0).reason [ "and that copy reads Suspended"), out.lists.refused.%ToJSON())
}

/// A message the receiver reported it already held (closed_as_present) is in the closed list, read before its refused
/// clone, with its closure; the digest is over what is offered alone.
Method TestClosedList()
{
    Set a = ..Failed("9990000361^^^NHS^NH", 8, ..#NEVER, "KA")
    Do ..Failed("9990000362^^^NHS^NH", 8, ..#NEVER, "KB")
    Set before = ..Run().set.digest
    Do ..Copy(a, 5, 1, ..#SUSPENDING)
    Do ..Ledger(a, "closed_as_present", "appr1", "", "The receiver reported it already holds this message.")
    Set out = ..Run()
    Do $$$AssertEquals(..Controls(out.lists.closed), "KA", "closed: " _ out.lists.%ToJSON())
    Set row = out.lists.closed.%Get(0)
    Do $$$AssertEquals(row.closure, "already_delivered", "its closure")
    Do $$$AssertEquals(row.closedBy, "appr1", "closedBy")
    Do $$$AssertTrue(row.closedAt '= "", "closedAt")
    Do $$$AssertEquals(..Controls(out.lists.offered), "KB", "the other is offered")
    Do $$$AssertNotEquals(out.set.digest, before, "the digest is over what is offered")
}

/// A message a person recorded as handled by hand is closed, never offered.
Method TestHandledByHandPlacesClosed()
{
    Set a = ..Failed("9990000371^^^NHS^NH", 8, ..#NEVER, "BA")
    Do ..Ledger(a, "handled_by_hand", "", "appr2", "Handled by hand, recorded by appr2 at 03:20: entered in the lab system. Shutter sent nothing for it.")
    Set out = ..Run()
    Do $$$AssertEquals(..Controls(out.lists.offered), "", "not offered")
    Do $$$AssertEquals(..Controls(out.lists.closed), "BA", "closed")
    Do $$$AssertEquals(out.lists.closed.%Get(0).closure _ "/" _ out.lists.closed.%Get(0).closedBy, "handled_by_hand/appr2", "handled by hand, by whom")
    Do $$$AssertTrue(out.lists.closed.%Get(0).reason [ "Shutter sent nothing for it", "its words")
}

/// A ledger that can't be read doesn't say that nobody entered it: such a message is refused, never offered again.
Method TestAnUnreadLedgerOffersNothing()
{
    Set a = ..Failed("9990000372^^^NHS^NH", 8, ..#NEVER, "BB")
    Do ..Broken.Break("Shutter.Store.ResendRecord", ..Ledger(a, "handled_by_hand", "", "appr2", "Handled by hand"))
    Set out = ..Run()
    Do ..Broken.PutBack()
    Do $$$AssertEquals(..Controls(out.lists.offered) _ "/" _ ..Controls(out.lists.refused), "/BB", "refused, not offered")
    If out.lists.refused.%Size() Do $$$AssertTrue(out.lists.refused.%Get(0).reason [ "Shutter's own record of what became of it could not be read", "and why: " _ out.lists.refused.%Get(0).reason)
}

/// The window's headers read in part: no set, rather than a shorter one.
Method TestAWindowReadInPartIsNoSet()
{
    Do ..Failed("9990000373^^^NHS^NH", 8, ..#NEVER, "BC")
    Set b = ..Failed("9990000374^^^NHS^NH", 8, ..#NEVER, "BD")
    Do ..Broken.Break("Ens.MessageHeader", b)
    Set out = ..Run()
    Do ..Broken.PutBack()
    Do $$$AssertEquals(out.set.status _ "/" _ out.lists.offered.%Size(), "not_computed/0", "no set")
    Do $$$AssertTrue(out.set.reason [ "could not all be read", "and why: " _ out.set.reason)
}

/// A ledger row on header <var>of</var> in state with who approved or recorded it.
Method Ledger(of As %String, state As %String, approvedBy As %String, recordedBy As %String, words As %String) As %String
{
    Set r = ##class(Shutter.Store.ResendRecord).%New()
    Set r.RunId = $SELECT(state = "handled_by_hand": "H-TEST", 1: "RUN-TEST"), r.Namespace = $NAMESPACE, r.Item = ..Item, r.OriginHeaderId = of, r.State = state
    Set r.ApprovedBy = approvedBy, r.RecordedBy = recordedBy, r.Words = words, r.EndedAt = ##class(Shutter.Util.Time).NowUTC()
    Do r.%Save()
    Set ..Made("Shutter.Store.ResendRecord", r.%Id()) = ""
    Quit r.%Id()
}

/// Adds the orders and results receiver to the stored profile for this test (put back after it).
Method OrdersReceiver()
{
    Set sp = "Shutter.Store.SiteProfile"
    Set row = $CLASSMETHOD(sp, "Row")
    If '$ISOBJECT(row) {
        Do $CLASSMETHOD(sp, "Store", $CLASSMETHOD(sp, "Default").%ToJSON(), "test", "test", "", .v)
        Set row = $CLASSMETHOD(sp, "Row")
    }
    Set:..ProfileBefore="" ..ProfileBefore = row.Json
    Set p = {}.%FromJSON(row.Json)
    If '$ISOBJECT(p.receivers) Set p.receivers = []
    Do p.receivers.%Push({"name": (..#LAB), "category": "orders_results", "duplicates": {"behaviour": "refuses", "phrase": "ALREADY HELD"}})
    Set row.Json = p.%ToJSON()
    Do $$$AssertStatusOK(row.%Save(), "the receiver is in the stored profile")
}

/// As Failed, with its own placer order number.
Method FailedOrder(pid As %String, status As %Integer, words As %String, control As %String, placer As %String) As %String
{
    Set cr = $CHAR(13)
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|FAKESEND|SITE|FAKELIMS|LAB|20261105100000||ORU^R01|" _ control _ "|P|2.5.1" _ cr _ "PID|1||" _ pid _ "||Testpatient^Alpha" _ cr _ "ORC|RE|" _ placer _ cr _ "OBR|1|" _ placer _ "||PANEL1" _ cr _ "OBX|1|ST|TST01||VAL10|||||F", .sc)
    Set msg.DocType = "2.5.1:ORU_R01"
    Do msg.%Save()
    Set ..Made("EnsLib.HL7.Message", msg.%Id()) = ""
    Set id = ..Header(msg.%Id(), status, "", 0, "")
    Do:words'="" ..Log(id, words)
    Quit id
}

/// The lists for the test's item over every time.
Method Run() As %DynamicObject
{
    Quit ##class(Shutter.Util.ResendSet).Lists($NAMESPACE, ..Item, "2000-01-01 00:00:00", "2999-12-31 23:59:59", "Results Out")
}

/// A header to the test's item with status <var>status</var> (8 Error, 5 Suspended, 2 Queued, 9 Completed), its own
/// session, a body for PID-3 <var>pid</var> with control id <var>control</var>, and one log row of <var>words</var>.
Method Failed(pid As %String, status As %Integer, words As %String, control As %String) As %String
{
    Set cr = $CHAR(13)
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|FAKESEND|SITE|FAKELIMS|LAB|20261105100000||ORU^R01|" _ control _ "|P|2.5.1" _ cr _ "PID|1||" _ pid _ "||Testpatient^Alpha" _ cr _ "OBR|1|ORD1|FIL1|PANEL1" _ cr _ "OBX|1|ST|TST01||VAL10|||||F", .sc)
    Set msg.DocType = "2.5.1:ORU_R01"
    Do msg.%Save()
    Set ..Made("EnsLib.HL7.Message", msg.%Id()) = ""
    Set id = ..Header(msg.%Id(), status, "", 0, "")
    Do:words'="" ..Log(id, words)
    Quit id
}

/// A copy of header <var>of</var> in its session, as a stock resend makes it; with <var>own</var>, a ledger row names it.
Method Copy(of As %String, status As %Integer, own As %Boolean, words As %String = "") As %String
{
    Set o = ##class(Ens.MessageHeader).%OpenId(of)
    Set id = ..Header(o.MessageBodyId, status, o.SessionId, 1, "Resent " _ of)
    Do:words'="" ..Log(id, words)
    If own {
        Set r = ##class(Shutter.Store.ResendRecord).%New()
        Set r.RunId = "RUN-TEST", r.Namespace = $NAMESPACE, r.Item = ..Item, r.OriginHeaderId = of, r.NewHeaderId = id, r.State = $SELECT(status = 9: "completed", 1: "failed")
        Do r.%Save()
        Set ..Made("Shutter.Store.ResendRecord", r.%Id()) = ""
    }
    Quit id
}

Method Header(bodyId As %String, status As %Integer, session As %String, resent As %Integer, description As %String) As %String
{
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.TargetConfigName = ..Item, h.SourceConfigName = "ResendSet Test In", h.MessageBodyClassName = "EnsLib.HL7.Message", h.MessageBodyId = bodyId
    Set h.Status = status, h.TimeCreated = $ZDATETIME($ZTIMESTAMP, 3, 1, 3), h.Type = 1, h.Resent = resent, h.Description = description
    Do h.%Save()
    Set:session="" session = h.%Id()
    Set h.SessionId = session
    Do h.%Save()
    Set ..Made("Ens.MessageHeader", h.%Id()) = ""
    Quit h.%Id()
}

Method Log(headerId As %String, words As %String)
{
    Set h = ##class(Ens.MessageHeader).%OpenId(headerId)
    Set row = ##class(Ens.Util.Log).%New()
    Set row.Type = 2, row.Text = words, row.SessionId = h.SessionId, row.MessageId = headerId, row.ConfigName = ..Item, row.TimeLogged = $ZDATETIME($ZTIMESTAMP, 3, 1, 3), row.SourceClass = "EnsLib.HL7.Operation.TCPOperation", row.SourceMethod = "OnMessage"
    Do row.%Save()
    Set ..Made("Ens.Util.Log", row.%Id()) = ""
}

/// A list's control ids, comma-separated.
ClassMethod Controls(list As %DynamicArray) As %String
{
    Set text = ""
    Set iter = list.%GetIterator()
    While iter.%GetNext(, .row) { Set text = text _ $SELECT(text = "": "", 1: ",") _ row.controlId }
    Quit text
}

}
