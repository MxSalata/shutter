/// The groups as the routes give them (CONTRACTS 21.4), and a person's acts on one. Shutter.API.Dispatch's route methods check the
/// caller, the body and the replay first and then call these; the actor is always the signed-in user. Nothing here reads a
/// watched namespace or sends anything.
Class Shutter.API.Groups [ Abstract ]
{

/// The longest body an act takes, as an outage's.
Parameter MAXBODY = 8192;

/// The messages on one page of GET /groups/:id.
Parameter PAGESIZE = 100;

/// The cases one close_cases asks to close, at most.
Parameter CLOSEATONCE = 200;

/// GET /groups: {"items", "parts"}, the newest group first; state is open or all (the newest 200 closed ones).
ClassMethod List(state As %String = "open") As %DynamicObject
{
    Set items = [], closed = 0
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, State FROM Shutter_Store.ProblemGroup" _ $SELECT(state = "all": "", 1: " WHERE State = 'open'") _ " ORDER BY ID DESC")
    If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The groups could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message))
    While rs.%Next() {
        If rs.%Get("State") = "closed" { Set closed = closed + 1 Continue:closed>200 }
        Set g = ##class(Shutter.Store.Group).%OpenId(rs.%Get("ID"))
        If $ISOBJECT(g) Do items.%Push(..One(g))
    }
    Quit {"items": (items), "parts": (##class(Shutter.Operation.GroupWatch).Parts())}
}

/// One group without its messages.
ClassMethod One(g As Shutter.Store.Group) As %DynamicObject
{
    Set o = {"id": (g.%Id()), "kind": (g.Kind), "state": (g.State)}
    Do o.%Set("version", +g.Version, "number")
    Set o.receiver = g.Receiver
    For pair = "namespace:Namespace", "item:Item", "cause:Cause", "ruleId:RuleId", "label:Label", "firstAt:FirstAt", "lastAt:LastAt", "openedAt:OpenedAt", "call:CallLine", "runbook:Runbook", "closedBy:ClosedBy", "closedAt:ClosedAt", "reason:Reason" {
        Do ..Put(o, $PIECE(pair, ":", 1), $PROPERTY(g, $PIECE(pair, ":", 2)))
    }
    Set counts = ##class(Shutter.Store.Group).Counts(g), listed = counts.listed
    Do o.%Set("openCount", +g.OpenCount, "number"), o.%Set("listed", listed, "number"), o.%Set("overflow", +g.Overflow, "number")
    Set o.codes = counts.codes
    Do o.%Set("previous", "", "null")
    If g.PreviousId '= "" {
        Set p = ##class(Shutter.Store.Group).%OpenId(g.PreviousId)
        If $ISOBJECT(p) {
            Set o.previous = {"id": (p.%Id())}
            Do ..Put(o.previous, "closedAt", p.ClosedAt), ..Put(o.previous, "closedBy", p.ClosedBy), ..Put(o.previous, "reason", p.Reason)
        }
    }
    Set o.words = ..Words(g, listed), o.acts = ..Acts(g)
    Quit o
}

/// GET /groups/:id: One, with a page of its messages (from 1) and its events.
ClassMethod Detail(g As Shutter.Store.Group, page As %Integer = 1) As %DynamicObject
{
    Set o = ..One(g), id = g.%Id(), first = page - 1 * ..#PAGESIZE, n = 0
    Set members = {"items": []}
    Do members.%Set("page", page, "number"), members.%Set("pageSize", ..#PAGESIZE, "number"), members.%Set("total", o.listed, "number")
    // The open ones first, then the oldest first.
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.GroupMember WHERE GroupId = ? ORDER BY CASE WHEN State = 'open' THEN 0 ELSE 1 END, ID", id)
    If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The group's messages could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message))
    While rs.%Next() {
        Set n = n + 1
        Continue:n'>first
        Quit:n>(first+..#PAGESIZE)
        Set m = ##class(Shutter.Store.GroupMember).%OpenId(rs.%Get("ID"))
        If $ISOBJECT(m) Do members.items.%Push(..Member(m, g))
    }
    Set o.members = members, o.events = ##class(Shutter.Store.GroupEvent).Of(id)
    Quit o
}

ClassMethod Member(m As Shutter.Store.GroupMember, g As Shutter.Store.Group) As %DynamicObject
{
    Set o = {"namespace": (m.Namespace), "headerId": (m.HeaderId), "state": (m.State)}
    For pair = "controlId:ControlId", "caseId:CaseId", "at:At", "code:Code", "by:By", "stateAt:StateAt" {
        Do ..Put(o, $PIECE(pair, ":", 1), $PROPERTY(m, $PIECE(pair, ":", 2)))
    }
    Do o.%Set("seen", "", "null")
    If m.Seen '= "" Set o.seen = {}.%FromJSON(m.Seen)
    Set o.acts = []
    If (g.State = "open") && (m.State = "open") && ##class(Shutter.Util.HandEntry).Takes(g) Do o.acts.%Push("handled_by_hand")
    Quit o
}

/// The groups that name a case, for its page: [{"id", "kind", "state", "receiver", "label", "cause", "openCount", "listed", "seen"}],
/// newest first. seen is what was read of the patient's registrations for this case's message (21.1, Note), or null.
ClassMethod OfCase(caseId As %String) As %DynamicArray
{
    Set out = []
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT DISTINCT GroupId FROM Shutter_Store.GroupMember WHERE CaseId = ? ORDER BY GroupId DESC", caseId)
    While rs.%Next() {
        Set g = ##class(Shutter.Store.Group).%OpenId(rs.%Get("GroupId"))
        Continue:'$ISOBJECT(g)
        Set o = {"id": (g.%Id()), "kind": (g.Kind), "state": (g.State), "receiver": (g.Receiver)}
        Do ..Put(o, "label", g.Label), ..Put(o, "cause", g.Cause), o.%Set("openCount", +g.OpenCount, "number"), o.%Set("listed", ##class(Shutter.Store.Group).Counts(g).listed, "number")
        Do o.%Set("seen", "", "null")
        Set note = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 Seen FROM Shutter_Store.GroupMember WHERE GroupId = ? AND CaseId = ? AND Seen IS NOT NULL ORDER BY ID DESC", g.%Id(), caseId)
        If note.%Next(), note.%Get("Seen") '= "" Set o.seen = {}.%FromJSON(note.%Get("Seen"))
        Do out.%Push(o)
    }
    Quit out
}

/// What the card says, sentence by sentence: the kind's own class when it has words, else these.
ClassMethod Words(g As Shutter.Store.Group, listed As %Integer) As %DynamicArray
{
    Set words = $CASE(g.Kind, "cause": ##class(Shutter.Util.RefusalCause).GroupWords(g), "no_answer": ##class(Shutter.Util.AnswerIndex).GroupWords(g), : ##class(Shutter.Util.FailureCensus).GroupWords(g))
    If words.%Size() = 0 {
        Set total = listed + g.Overflow, many = total _ " message" _ $SELECT(total = 1: "", 1: "s")
        If g.Kind = "cause" {
            Do words.%Push(g.Receiver _ " refused " _ many _ $SELECT(g.RuleId = "": ", and no rule of the site's names the cause.", 1: " for one cause: " _ $SELECT(g.Label '= "": g.Label, 1: $REPLACE(g.Cause, "_", " ")) _ "."))
        } ElseIf g.Kind = "no_answer" {
            Do words.%Push(g.Receiver _ " accepted " _ many _ " and its application has not answered in time. They may not have been filed.")
            Do words.%Push("Do not send them again before the receiver has been checked: it may hold them.")
        } Else {
            Do words.%Push(many _ " to " _ g.Receiver _ " failed and " _ $SELECT(total = 1: "has", 1: "have") _ " no case in Shutter. Find " _ $SELECT(total = 1: "it", 1: "them") _ " in the Message Viewer by the header ids below.")
        }
    }
    If g.Overflow > 0 Do words.%Push(listed _ " of " _ (listed + g.Overflow) _ " are listed. This group does not close by itself.")
    Quit words
}

/// What a person may do with the group now. close_cases is listed while a linked case can be closed.
ClassMethod Acts(g As Shutter.Store.Group) As %DynamicArray
{
    Quit:g.State'="open" []
    Quit $SELECT(..AnyToClose(g.%Id()): ["close", "close_cases"], 1: ["close"])
}

/// Whether a linked case can be closed. It stops at the first one: every open Incidents page asks, and a group can have a great many.
ClassMethod AnyToClose(groupId As %String) As %Boolean [ Private ]
{
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 c.ID FROM %FIRSTTABLE m Shutter_Store.GroupMember m JOIN Shutter_Store.""Case"" c ON c.CaseId = m.CaseId WHERE c.State IN ('escalated', 'blocked', 'failed') AND (c.State <> 'failed' OR c.Disposition IS NULL OR c.Disposition <> 'abandoned') AND m.GroupId = ? AND m.State IN ('open', 'handled_by_hand')", groupId)
    If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The group's cases could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message))
    Quit ''rs.%Next()
}

/// The group's linked cases that a person can close, oldest first and at most max: their row ids. left counts the other linked cases
/// that are not finished: those past max, and those waiting for an approval or still moving. A case counts once, and only for a
/// message that is open or was typed in, since the case of a message that ended otherwise is about something else by now.
ClassMethod Linked(groupId As %String, max As %Integer, Output left As %Integer) As %DynamicArray [ Private ]
{
    Set ids = [], left = 0
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, State FROM Shutter_Store.""Case"" WHERE CaseId IN (SELECT CaseId FROM Shutter_Store.GroupMember WHERE GroupId = ? AND State IN ('open', 'handled_by_hand')) AND State <> 'resolved' AND (State <> 'failed' OR Disposition IS NULL OR Disposition <> 'abandoned') ORDER BY ID", groupId)
    If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The group's cases could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message))
    While rs.%Next() {
        If (ids.%Size() < max) && $LISTFIND($LISTBUILD("escalated", "blocked", "failed"), rs.%Get("State")) { Do ids.%Push(rs.%Get("ID")) } Else { Set left = left + 1 }
    }
    Quit ids
}

/// POST /groups/:id/acts: the HTTP status, with reply the group (One) or the error object. close and close_cases take a reason,
/// handled_by_hand the message and a note. handled_by_hand adds notDone, what did not follow its record; close_cases adds closing.
ClassMethod Act(g As Shutter.Store.Group, body As %DynamicObject, by As %String, Output reply As %DynamicObject) As %String
{
    Set text = "Shutter.Store.Group", act = $CLASSMETHOD(text, "Text", body, "act"), reply = "", extra = {}
    If g.State '= "open" Set reply = {"error": "wrong_state", "detail": ("Group " _ g.%Id() _ " is closed")} Quit "409 Conflict"
    If '$LISTFIND($LISTBUILD("close", "close_cases", "handled_by_hand"), act) Set reply = {"error": "bad_request", "detail": ("act must be one of " _ ..Acts(g).%ToJSON() _ ", or handled_by_hand for a message that lists it")} Quit "400 Bad Request"
    If body.%GetTypeOf("version") '= "number" Set reply = {"error": "bad_request", "detail": "version is needed: the version of the group you read"} Quit "400 Bad Request"
    If body.version '= +g.Version {
        Set reply = {"error": "version_changed", "detail": "The group has moved on: read it again"}
        Do reply.%Set("currentVersion", +g.Version, "number")
        Quit "409 Conflict"
    }
    If act = "handled_by_hand" {
        Set status = ##class(Shutter.Util.HandEntry).ForMember(g, $CLASSMETHOD(text, "Text", body, "namespace"), $CLASSMETHOD(text, "Text", body, "headerId"), $CLASSMETHOD(text, "Text", body, "note"), by, .reply)
        If +status '= 200 Quit status
        Set extra = reply
    } Else {
        Set reason = $ZSTRIP($CLASSMETHOD(text, "Text", body, "reason"), "<>W")
        If reason = "" Set reply = {"error": "bad_request", "detail": "A close needs a reason"} Quit "400 Bad Request"
        If $LENGTH(reason) > 1000 Set reply = {"error": "bad_request", "detail": "reason is longer than 1000 characters"} Quit "400 Bad Request"
        If act = "close_cases" {
            Set extra = {"closing": (..CloseCases(g.%Id(), reason, by))}
        } Else {
            Set sc = ##class(Shutter.Store.Group).Close(g.%Id(), body.version, reason, by, .moved)
            If $$$ISERR(sc) {
                Set reply = {"error": ($SELECT(moved: "version_changed", 1: "wrong_state")), "detail": ($SYSTEM.Status.GetErrorText(sc))}
                Quit "409 Conflict"
            }
        }
    }
    Do g.%Reload()
    Set reply = ..One(g)
    Set it = extra.%GetIterator()
    While it.%GetNext(.key, .value) { Do reply.%Set(key, value) }
    Quit "200 OK"
}

/// Asks for the group's linked cases to be closed by hand, CLOSEATONCE at a time: {"asked", "left"}, how many were asked now and how many
/// linked cases stay open. A case waiting for an approval, or still moving, is never asked. Each asked case closes on its own, as one
/// closed on its page does, and says which group it was closed with; its message then settles in the group. Nothing is written about
/// the message itself: a message typed in is recorded one by one.
ClassMethod CloseCases(groupId As %String, reason As %String, by As %String) As %DynamicObject [ Private ]
{
    Set ids = ..Linked(groupId, ..#CLOSEATONCE, .left), asked = 0, service = ""
    Set it = ids.%GetIterator()
    While it.%GetNext(.i, .id) {
        Set case = ##class(Shutter.Store.Case).%OpenId(id)
        Continue:'$ISOBJECT(case)||(case.State="resolved")
        If ##class(Shutter.API.Outages).AskToClose(case, reason _ " (closed with the other cases of group " _ groupId _ ")", by, .service) { Set asked = asked + 1 } Else { Set left = left + 1 }
    }
    If asked > 0 Do ##class(Shutter.Store.GroupEvent).Add(groupId, "close_cases", asked _ " case" _ $SELECT(asked = 1: "", 1: "s") _ " asked to close, " _ left _ " left: " _ reason, by)
    Set o = {}
    Do o.%Set("asked", asked, "number"), o.%Set("left", left, "number")
    Quit o
}

/// A text, or null when empty.
ClassMethod Put(o As %DynamicObject, key As %String, value As %String) [ Private ]
{
    Do o.%Set(key, value, $SELECT(value = "": "null", 1: "string"))
}

}
