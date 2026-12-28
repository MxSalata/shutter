/// Records that a person typed a message's data in at the receiving system (CONTRACTS 21.9). This is the one writer of a
/// handled_by_hand row in the ledger the outage resend reads (Shutter.Store.ResendRecord, 17.8), so Shutter does not offer that
/// message again. The record comes first and what follows it second (the group, its history, the cases): when that fails the message
/// is protected all the same, and the answer says what did not happen. Nothing here sends anything, and nothing here can stop a
/// person who sends the message again from the engine's Message Viewer.
Class Shutter.Util.HandEntry [ Abstract ]
{

Parameter INBUILD = 1;

/// The longest note, and so the longest reason of a close with the tick.
Parameter MAXNOTE = 1000;

/// How many seconds a record waits for another one of the same message.
Parameter WAIT = 10;

/// Writes the row. headerId is any header of the delivery: the row goes under its first one, where the resend set looks. runId says
/// where the record was made: "H" and the outage's id, "G" and the group's, or "C" and the case's row id. recordId is the new row. A
/// message has one record: a second one is refused, with who made the first and when in the status, and who is that row as
/// ResendRecord.ToObject gives it. The look for it and the write are under one lock, so two people at the same moment make one row.
ClassMethod Record(namespace As %String, item As %String, headerId As %String, controlId As %String, caseId As %String, runId As %String, note As %String, by As %String, Output recordId As %String, Output who As %DynamicObject) As %Status
{
    Set recordId = "", who = "", note = $ZSTRIP(note, "<>W")
    If (namespace = "") || (item = "") || (headerId = "") || (runId = "") Quit $$$ERROR($$$GeneralError, "A record needs the message's namespace, item and header, and where it was made")
    If by = "" Quit $$$ERROR($$$GeneralError, "A record needs the person")
    If (note = "") || ($LENGTH(note) > ..#MAXNOTE) Quit $$$ERROR($$$GeneralError, "A record needs a note of 1 to " _ ..#MAXNOTE _ " characters")
    Set sc = $$$OK, ns = $ZCONVERT(namespace, "U"), locked = ""
    Try {
        Set first = ..First(namespace, headerId)
        Lock +^Shutter.HandEntry(ns, first):..#WAIT
        If '$TEST Set sc = $$$ERROR($$$GeneralError, "This message is being recorded by somebody else: try again") Quit
        Set locked = first, headers = ..Headers(namespace, first), who = ..Earlier(namespace, headers)
        If $ISOBJECT(who) Set sc = $$$ERROR($$$GeneralError, ..Already(who)) Quit
        Set row = ##class(Shutter.Store.ResendRecord).%New(), now = ##class(Shutter.Util.Time).NowUTC()
        Set row.RunId = runId, row.Position = 0, row.Namespace = namespace, row.Item = item, row.OriginHeaderId = first
        If $EXTRACT(runId) = "H" Set row.OutageId = $EXTRACT(runId, 2, *)
        Set row.ControlId = $EXTRACT(controlId, 1, 200), row.CaseId = caseId, row.State = "handled_by_hand", row.RecordedBy = by, row.EndedAt = now
        // Where Shutter had tried to send it before, the words leave its sending out. An outage's act says it always, as 17.8 has it.
        Set sent = ($EXTRACT(runId) '= "H") && (($LISTLENGTH(headers) > 1) || ##class(Shutter.Store.ResendRecord).Started(namespace, first))
        Set row.Words = $EXTRACT("Handled by hand, recorded by " _ by _ " at " _ $EXTRACT(now, 12, 16) _ ": " _ note _ "." _ $SELECT(sent: "", 1: " Shutter sent nothing for it."), 1, 1000)
        Set sc = row.%Save()
        If $$$ISOK(sc) Set recordId = row.%Id()
    } Catch ex {
        Set sc = ex.AsStatus()
    }
    Lock:locked'="" -^Shutter.HandEntry(ns, locked)
    Quit sc
}

/// The header the engine first made for a delivery. A copy of Shutter's names the header it was made from, which can be a copy too.
ClassMethod First(namespace As %String, headerId As %String) As %String
{
    Set first = headerId
    For i = 1:1:100 {
        Set before = ##class(Shutter.Store.ResendRecord).OriginOf(namespace, first)
        Quit:before=first
        Set first = before
    }
    Quit first
}

/// Every header a delivery has had: its first one, then Shutter's own copies of it.
ClassMethod Headers(namespace As %String, headerId As %String) As %List
{
    Set all = $LISTBUILD(..First(namespace, headerId)), n = 0
    While $LISTLENGTH(all) > n {
        Set n = n + 1
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT NewHeaderId FROM Shutter_Store.ResendRecord WHERE Namespace = ? AND OriginHeaderId = ? AND NewHeaderId IS NOT NULL ORDER BY ID", namespace, $LIST(all, n))
        If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "Shutter's copies of header " _ $LIST(all, n) _ " could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message))
        While rs.%Next() {
            Set copy = rs.%Get("NewHeaderId")
            If (copy '= "") && '$LISTFIND(all, copy) Set all = all _ $LISTBUILD(copy)
        }
    }
    Quit all
}

/// The record a delivery has, as ResendRecord.ToObject gives it, or "". Each of its headers is asked: before 1.6.0 an outage's act
/// wrote the row under the copy its set offered.
ClassMethod Earlier(namespace As %String, headers As %List) As %DynamicObject
{
    For i = 1:1:$LISTLENGTH(headers) {
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 ID FROM Shutter_Store.ResendRecord WHERE Namespace = ? AND OriginHeaderId = ? AND State = 'handled_by_hand' ORDER BY ID", namespace, $LIST(headers, i))
        If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "Whether header " _ $LIST(headers, i) _ " was recorded before could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message))
        Continue:'rs.%Next()
        Set row = ##class(Shutter.Store.ResendRecord).%OpenId(rs.%Get("ID"))
        If $ISOBJECT(row) Return row.ToObject()
    }
    Quit ""
}

/// Who made a record and when, for the person who came second.
ClassMethod Already(who As %DynamicObject) As %String
{
    Set by = ##class(Shutter.Util.Json).Str(who, "by"), at = ##class(Shutter.Util.Json).Str(who, "at")
    Quit "Already recorded by " _ $SELECT(by = "": "somebody", 1: by) _ $SELECT(at = "": "", 1: " on " _ $EXTRACT(at, 1, 10) _ " at " _ $EXTRACT(at, 12, 16) _ " UTC")
}

/// The delivery a case is about: {"namespace", "item", "headerId", "controlId"}. It is what the case's newest evidence found
/// (Shutter.Util.CaseFindings), never the header the case opened with: that one may be a router's, and a record under it would
/// protect nothing. why says what is missing.
ClassMethod Delivery(case As Shutter.Store.Case, Output why As %String) As %DynamicObject [ Private ]
{
    Set json = "Shutter.Util.Json", summary = "", why = ""
    If $ISOBJECT(case.CurrentSnapshot) Set summary = $CLASSMETHOD(json, "Parse", case.CurrentSnapshot.Summary)
    Set found = $SELECT($ISOBJECT(summary): summary.%Get("findings"), 1: ""), message = $SELECT($ISOBJECT(summary): summary.%Get("message"), 1: "")
    Set out = {"namespace": ($CLASSMETHOD(json, "Str", found, "namespace")), "item": ($CLASSMETHOD(json, "Str", found, "item")), "headerId": ($CLASSMETHOD(json, "Str", found, "header_id")), "controlId": ($CLASSMETHOD(json, "Str", message, "message_control_id"))}
    If out.headerId = "" {
        Set why = "Shutter can't tell which delivery this case is about, so a record would not keep the message from being sent again"
    } ElseIf (out.item = "") || (out.namespace = "") {
        Set why = "Shutter can't tell which item of the production sends this message, so a record would not keep it from being sent again"
    }
    Quit out
}

/// Whether a case's hand close may carry the tick: {"offered", "why"}, why null when it may. Pure reads of the case and the ledger.
ClassMethod Offer(case As Shutter.Store.Case) As %DynamicObject
{
    Try {
        Set d = ..Delivery(case, .why)
        Set who = $SELECT(why = "": ..Earlier(d.namespace, ..Headers(d.namespace, d.headerId)), 1: "")
        Set:$ISOBJECT(who) why = ..Already(who)
    } Catch ex {
        Set why = "Shutter can't tell whether this message was recorded before: " _ ex.DisplayString()
    }
    Set o = {}
    Do o.%Set("offered", (why = ""), "boolean"), o.%Set("why", why, $SELECT(why = "": "null", 1: "string"))
    Quit o
}

/// The tick on a case's hand close: writes the ledger row for the case's delivery. The HTTP status, with reply the error
/// object when it isn't "200 OK". Called before the case is closed, so a close never goes through without its record.
ClassMethod ForCase(case As Shutter.Store.Case, note As %String, by As %String, Output reply As %DynamicObject) As %String
{
    Set reply = "", note = $ZSTRIP(note, "<>W")
    If (note = "") || ($LENGTH(note) > ..#MAXNOTE) Set reply = {"error": "bad_request", "detail": ("With the tick the reason is the record's note: 1 to " _ ..#MAXNOTE _ " characters")} Quit "400 Bad Request"
    Set d = ..Delivery(case, .why)
    If why '= "" Set reply = {"error": "not_offered", "detail": (why)} Quit "409 Conflict"
    Set sc = ..Record(d.namespace, d.item, d.headerId, d.controlId, case.CaseId, "C" _ case.%Id(), note, by, .recordId, .who)
    If $ISOBJECT(who) Set reply = {"error": "not_offered", "detail": (..Already(who))} Quit "409 Conflict"
    If $$$ISERR(sc) Set reply = {"error": "wrong_state", "detail": ("The record could not be written: " _ $SYSTEM.Status.GetErrorText(sc))} Quit "409 Conflict"
    Quit "200 OK"
}

/// Whether a group's messages can be recorded: the row needs the namespace and the item they go through.
ClassMethod Takes(group As Shutter.Store.Group) As %Boolean
{
    Quit ..#INBUILD && (group.Namespace '= "") && (group.Item '= "")
}

/// One open message of a group, the act handled_by_hand (21.4). The HTTP status, with reply the error object when it isn't "200 OK",
/// else {"notDone": [sentence]}: what did not follow the record, which stays. After the record the message ends in the group, the
/// group's history says who did it, and the message's cases are closed.
ClassMethod ForMember(group As Shutter.Store.Group, namespace As %String, headerId As %String, note As %String, by As %String, Output reply As %DynamicObject) As %String
{
    Set reply = "", note = $ZSTRIP(note, "<>W"), id = group.%Id()
    If (note = "") || ($LENGTH(note) > ..#MAXNOTE) Set reply = {"error": "bad_request", "detail": ("A note of 1 to " _ ..#MAXNOTE _ " characters is needed: what was checked at the receiver, and with whom")} Quit "400 Bad Request"
    Set memberId = $SELECT((namespace = "") || (headerId = ""): "", 1: ##class(Shutter.Store.GroupMember).IdOf(id, namespace, headerId))
    Set member = $SELECT(memberId = "": "", 1: ##class(Shutter.Store.GroupMember).%OpenId(memberId))
    If '$ISOBJECT(member) Set reply = {"error": "bad_request", "detail": "namespace and headerId must name a message of this group"} Quit "400 Bad Request"
    If '..Takes(group) Set reply = {"error": "not_offered", "detail": "This group does not say which item its messages go through, so a record would not keep one from being sent again"} Quit "409 Conflict"
    Do member.%Reload()
    // One that reads handled_by_hand has its row, which Record finds below.
    If '$LISTFIND($LISTBUILD("open", "handled_by_hand"), member.State) Set reply = {"error": "wrong_state", "detail": ("This message has ended in the group already: " _ $REPLACE(member.State, "_", " "))} Quit "409 Conflict"
    Set caseId = member.CaseId
    If caseId = "" Set cases = ##class(Shutter.Util.ResendSet).CasesOf(namespace, [{"headerId": (headerId)}]), caseId = $LISTGET(cases, 1)
    Set sc = ..Record(namespace, group.Item, headerId, member.ControlId, caseId, "G" _ id, note, by, .recordId, .who)
    If $ISOBJECT(who) {
        // The group follows the record there is. Its cases are left to whoever made it.
        Do ##class(Shutter.Store.Group).Settle(id, namespace, headerId, "handled_by_hand", who.by)
        Set reply = {"error": "wrong_state", "detail": (..Already(who))}
        Quit "409 Conflict"
    }
    If $$$ISERR(sc) Set reply = {"error": "wrong_state", "detail": ("The record could not be written: " _ $SYSTEM.Status.GetErrorText(sc))} Quit "409 Conflict"
    Set notDone = []
    Set sc = ##class(Shutter.Store.Group).Settle(id, namespace, headerId, "handled_by_hand", by, "", .moved)
    If $$$ISERR(sc) { Do notDone.%Push("The message still reads open in this group: " _ $SYSTEM.Status.GetErrorText(sc) _ ".") } ElseIf 'moved { Do notDone.%Push("The message had ended in this group meanwhile, so the group does not show the record.") }
    Set sc = ##class(Shutter.Store.GroupEvent).Add(id, "handled_by_hand", "header " _ headerId _ $SELECT(member.ControlId = "": "", 1: ", control id " _ member.ControlId) _ ": " _ note, by)
    If $$$ISERR(sc) Do notDone.%Push("The group's history does not show the record: " _ $SYSTEM.Status.GetErrorText(sc) _ ".")
    Try {
        Do ##class(Shutter.API.Outages).CloseCasesByHand(namespace, headerId, ##class(Shutter.Store.ResendRecord).%OpenId(recordId).Words, by, caseId, .open)
        Set it = open.%GetIterator()
        While it.%GetNext(.i, .sentence) { Do notDone.%Push(sentence) }
    } Catch ex {
        Do notDone.%Push("The message's cases were not closed: " _ ex.DisplayString() _ ".")
    }
    Set reply = {"notDone": (notDone)}
    Quit "200 OK"
}

}
