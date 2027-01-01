/// What the tests of a receiver's refusals stand on (Shutter.Test.RefusalCause, Shutter.Test.PatientSeen): messages, deliveries, rows of
/// the engine's log, answers and cases, all made up in this namespace, which is the watched one too, and their removal. It has no test of
/// its own. Every time is made up and in the past, so nothing here waits: a poll is told what time it is.
Class Shutter.Test.RefusedKit Extends %UnitTest.TestCase
{

Parameter CAUSES = "Shutter.Util.RefusalCause";

Parameter SEEN = "Shutter.Util.PatientSeen";

/// Where the test's clock starts.
Parameter BASE = "2026-11-05T08:00:00.000Z";

/// The receiver of the test, new in each.
Property Receiver As %String;

/// The rows the test made, by class.
Property Made As %String [ MultiDimensional ];

Method OnBeforeAllTests() As %Status
{
    Merge ^||saved = ^Shutter.Group("mark", "causes")
    Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
    Kill ^Shutter.Group("mark", "causes")
    Merge ^Shutter.Group("mark", "causes") = ^||saved
    Quit $$$OK
}

Method OnBeforeOneTest() As %Status
{
    Set ..Receiver = "UT Ref " _ $JOB _ " " _ $INCREMENT(^||n)
    Kill ^Shutter.Group("mark", "causes"), i%Made
    Quit $$$OK
}

Method OnAfterOneTest() As %Status
{
    Set like = "UT Ref " _ $JOB _ " %"
    For table = "GroupMember", "GroupEvent" {
        Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store." _ table _ " WHERE GroupId IN (SELECT ID FROM Shutter_Store.ProblemGroup WHERE Receiver LIKE ?)", like)
    }
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.ProblemGroup WHERE Receiver LIKE ?", like)
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.SentMessage WHERE Receiver LIKE ?", like)
    Set class = ""
    For {
        Set class = $ORDER(i%Made(class)) Quit:class=""
        Set id = ""
        For { Set id = $ORDER(i%Made(class, id)) Quit:id=""  Do $CLASSMETHOD(class, "%DeleteId", id) }
    }
    Quit $$$OK
}

/// The test's clock at a number of seconds after its start.
ClassMethod At(seconds As %Numeric) As %String
{
    Quit ##class(Shutter.Util.Time).PlusMillis(..#BASE, seconds * 1000)
}

/// The same as the engine writes a time.
ClassMethod Engine(iso As %String) As %String
{
    Quit $TRANSLATE(iso, "TZ", " ")
}

/// The item of the test's receiver, and the one that carries its registrations.
Method Item() As %String
{
    Quit ..Receiver _ " Out"
}

Method AdtItem() As %String
{
    Quit ..Receiver _ " ADT"
}

/// The rules the tests share, in their order.
ClassMethod Rules() As %DynamicArray
{
    Quit [
        {"id": "lab-code", "cause": "unknown_code", "label": "Test code not in the lab's table", "code": "103", "call": "Lab systems"},
        {"id": "no-patient", "cause": "patient_not_found", "label": "Patient not known", "phrase": "Patient not found"},
        {"id": "merge", "cause": "merge_failed", "label": "Merge failed", "phrase": "Merge failed"},
        {"id": "details", "cause": "demographics_mismatch", "code": "204", "phrase": "Details differ"}
    ]
}

/// The receiver's entry of a site profile, its causes on. over's keys go over the entry's.
Method Entry(over As %DynamicObject = {{}}) As %DynamicObject
{
    Set e = {"name": (..Receiver), "category": "orders_results", "call": "Lab duty desk", "runbook": "Ring the lab first", "watch": {"namespace": ($NAMESPACE), "item": (..Item())},
        "refusal_causes": {"enabled": true, "adt_items": [(..AdtItem())], "rules": (..Rules())}}
    Set iter = over.%GetIterator()
    While iter.%GetNext(.k, .v) { Do e.%Set(k, v) }
    Quit e
}

Method Profile(over As %DynamicObject = {{}}) As %DynamicObject
{
    Quit {"receivers": [(..Entry(over))]}
}

/// One poll at a second of the test's clock. fresh: the switch has just gone on.
Method Poll(second As %Numeric, profile As %DynamicObject = "", fresh As %Boolean = 0) As %Status
{
    Set sc = $CLASSMETHOD(..#CAUSES, "Poll", $SELECT($ISOBJECT(profile): profile, 1: ..Profile()), ..At(second), fresh)
    Do:$$$ISERR(sc) $$$AssertStatusOK(sc, "the poll at " _ second)
    Quit sc
}

/// A stored message: its body's id.
Method Body(type As %String, control As %String, pid3 As %String = "UT100^^^HOSP^MR", more As %String = "") As %String
{
    Set cr = $CHAR(13)
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|OCS|HOSP|LAB|HOSP|20261105000000||" _ type _ "|" _ control _ "|P|2.5.1" _ cr _ $SELECT(pid3 = "": "", 1: "PID|1||" _ pid3 _ "||UTNAME^ALPHA||19800101" _ cr) _ $SELECT(more = "": "", 1: more _ cr))
    Do msg.%Save()
    Set i%Made("EnsLib.HL7.Message", msg.%Id()) = ""
    Quit msg.%Id()
}

/// A delivery of a stored message to an item: its header. status is the engine's number.
Method Delivery(body As %String, status As %Integer, second As %Numeric, item As %String = "") As %String
{
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.SourceConfigName = "UT Router", h.TargetConfigName = $SELECT(item = "": ..Item(), 1: item), h.TargetBusinessType = 3, h.Type = 1
    Set h.MessageBodyClassName = "EnsLib.HL7.Message", h.MessageBodyId = body, h.Status = status
    Set (h.TimeCreated, h.TimeProcessed) = ..Engine(..At(second))
    Do h.%Save()
    Set h.SessionId = h.%Id()
    Do h.%Save()
    Set i%Made("Ens.MessageHeader", h.%Id()) = ""
    Quit h.%Id()
}

/// A row of the engine's log for a delivery, as the stock operation words a refusal. lead: the words before the reply, for another failure.
Method LogRow(headerId As %String, reply As %String, second As %Numeric = 0, lead As %String = "ERROR <Ens>ErrGeneral: Received NACK response ")
{
    Set row = ##class(Ens.Util.Log).%New(), header = ##class(Ens.MessageHeader).%OpenId(headerId)
    Set row.Type = 2, row.Text = lead _ reply, row.SessionId = $SELECT($ISOBJECT(header): header.SessionId, 1: headerId), row.MessageId = headerId
    Set row.ConfigName = ..Item(), row.TimeLogged = ..Engine(..At(second)), row.SourceClass = "EnsLib.HL7.Operation.TCPOperation", row.SourceMethod = "OnMessage"
    Do row.%Save()
    Set i%Made("Ens.Util.Log", row.%Id()) = ""
}

/// The same message sent to the item again, as the Message Viewer's Resend makes it: a header of its own in the same session.
Method Again(headerId As %String, status As %Integer, second As %Numeric) As %String
{
    Set first = ##class(Ens.MessageHeader).%OpenId(headerId), id = ..Delivery(first.MessageBodyId, status, second)
    Set h = ##class(Ens.MessageHeader).%OpenId(id)
    Set h.SessionId = first.SessionId, h.Resent = 1, h.Description = "Resent " _ headerId
    Do h.%Save()
    Quit id
}

/// The engine's status of a delivery from now on.
ClassMethod Status(headerId As %String, status As %Integer)
{
    Set h = ##class(Ens.MessageHeader).%OpenId(headerId)
    Set h.Status = status
    Do h.%Save()
}

/// A message whose first delivery met no answer: its case is of that failure. Its log says so at that second.
Method Unanswered(control As %String, second As %Numeric = 0, over As %DynamicObject = {{}}) As Shutter.Store.Case
{
    Set header = ..Delivery(..Body("ORM^O01^ORM_O01", control), 8, second)
    Do ..LogRow(header, "", second, "ERROR <Ens>ErrFailureTimeout: FailureTimeout of 15 seconds exceeded")
    Set c = ..NewCase(header, control, second, {"FailureKind": "uncertain_outcome", "FailureOutcome": "uncertain", "FailureText": "FailureTimeout of 15 seconds exceeded"})
    Set iter = over.%GetIterator()
    While iter.%GetNext(.k, .v) { Set $PROPERTY(c, k) = v }
    Do c.%Save()
    Quit c
}

/// Shutter's case of a delivery. over's keys are properties of it.
Method NewCase(headerId As %String, control As %String, second As %Numeric, over As %DynamicObject = {{}}) As Shutter.Store.Case
{
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.CaseId = "C-UTR-" _ $JOB _ "-" _ $INCREMENT(^||case), c.OperationKey = "UT^REF^" _ c.CaseId, c.Receiver = ..Receiver, c.State = "escalated"
    Set c.FailureKind = "unmappable", c.FailureOutcome = "rejected", c.FailureReasonCode = "alert", c.FailureText = "This message is ORM, not ADT: the lab refused it"
    Set c.SourceNamespace = $NAMESPACE, c.OriginHeaderId = headerId, c.SourceMessageId = control, c.PatientId = "UT100"
    Set c.OpenedAt = $EXTRACT(..At(second), 1, 19) _ "Z"
    Set iter = over.%GetIterator()
    While iter.%GetNext(.k, .v) { Set $PROPERTY(c, k) = v }
    Set sc = c.%Save()
    Do:$$$ISERR(sc) $$$AssertStatusOK(sc, "a case for " _ control)
    Set i%Made("Shutter.Store.Case", c.%Id()) = ""
    Quit c
}

/// An order the receiver refused on the connection: its message, its delivery in error, the log's row and the case. reply starts at MSA.
Method Refused(control As %String, reply As %String, second As %Numeric = 0, over As %DynamicObject = {{}}, pid3 As %String = "UT100^^^HOSP^MR") As Shutter.Store.Case
{
    Set header = ..Delivery(..Body("ORM^O01^ORM_O01", control, pid3), 8, second)
    Do ..LogRow(header, reply)
    Quit ..NewCase(header, control, second, over)
}

/// The open group of one of the receiver's rules; "" as the rule for the one with no cause.
Method Group(ruleId As %String) As Shutter.Store.Group
{
    Quit ##class(Shutter.Store.Group).Active("cause", ..Receiver, ruleId)
}

/// A group's messages as "case|code", in the order they came.
ClassMethod Members(g As Shutter.Store.Group) As %String
{
    Quit:'$ISOBJECT(g) "no group"
    Set out = "", rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT CaseId, Code FROM Shutter_Store.GroupMember WHERE GroupId = ? ORDER BY ID", g.%Id())
    While rs.%Next() { Set out = out _ $SELECT(out = "": "", 1: ",") _ rs.%Get("CaseId") _ "|" _ rs.%Get("Code") }
    Quit out
}

/// What a group's card says, as one text.
Method CardOf(g As Shutter.Store.Group, second As %Numeric = 60, profile As %DynamicObject = "") As %String
{
    Quit:'$ISOBJECT(g) "no group"
    Set words = $CLASSMETHOD(..#CAUSES, "GroupWords", g, $SELECT($ISOBJECT(profile): profile, 1: ..Profile()), ..At(second)), out = ""
    Set iter = words.%GetIterator()
    While iter.%GetNext(.i, .w) { Set out = out _ $SELECT(out = "": "", 1: " ") _ w }
    Quit out
}

/// The row of a case's message in a group, or "".
ClassMethod MemberOf(c As Shutter.Store.Case) As Shutter.Store.GroupMember
{
    Set caseId = c.CaseId
    &sql(SELECT MAX(ID) INTO :id FROM Shutter_Store.GroupMember WHERE CaseId = :caseId)
    Quit:(SQLCODE'=0)||(id="") ""
    Set m = ##class(Shutter.Store.GroupMember).%OpenId(id)
    Do m.%Reload()
    Quit m
}

/// What was seen for a case's message, {} when nothing is written.
ClassMethod SeenOf(c As Shutter.Store.Case) As %DynamicObject
{
    Set m = ..MemberOf(c)
    Quit $SELECT('$ISOBJECT(m): {}, m.Seen = "": {}, 1: {}.%FromJSON(m.Seen))
}

}
