/// One open problem that several messages share (CONTRACTS 21): a receiver that accepted messages and never answered, refusals
/// with one cause, or failures that never got a case. A group points at messages and cases; it sends nothing and changes no
/// case. Only the item Group Watch opens one (Shutter.Operation.GroupWatch); a person's act closes one.
///
/// Every write goes through the methods here, under one lock, so the counts always follow the rows.
Class Shutter.Store.Group Extends %Persistent [ SqlTableName = ProblemGroup ]
{

/// The most messages a no_answer or a no_case group lists; the rest are counted in Overflow. A cause group lists every case.
Parameter MAXMEMBERS = 5000;

/// A group that lists more messages than this has what its card counts over them kept (Counts), until it changes.
Parameter KEEPOVER = 200;

/// no_answer, cause or no_case.
Property Kind As %String(MAXLEN = 16, VALUELIST = ",no_answer,cause,no_case") [ Required ];

/// The receiver as the site profile names it; for a router's refusals, the router's item.
Property Receiver As %String(COLLATION = "EXACT", MAXLEN = 128) [ Required ];

Property Namespace As %String(COLLATION = "EXACT", MAXLEN = 64);

Property Item As %String(COLLATION = "EXACT", MAXLEN = 128);

/// For cause: the cause word of the profile's rule, its id and the site's own label. RuleId is empty when no rule matched.
Property Cause As %String(MAXLEN = 32);

Property RuleId As %String(COLLATION = "EXACT", MAXLEN = 64);

Property Label As %String(MAXLEN = 80);

/// What makes it this problem (Key below); kept after a close, so the next group of the same problem finds this one.
Property ProblemKey As %String(COLLATION = "EXACT", MAXLEN = 200) [ Required ];

Index ProblemIdx On ProblemKey;

/// ProblemKey while open, "closed:" and the row id after. Unique: one open group per problem.
Property ActiveKey As %String(COLLATION = "EXACT", MAXLEN = 210) [ Required ];

Index ActiveIdx On ActiveKey [ Unique ];

Property State As %String(MAXLEN = 8, VALUELIST = ",open,closed") [ InitialExpression = "open" ];

Index StateIdx On State;

/// Goes up on every change of the row or its messages; an act names the version it read.
Property Version As %Integer [ InitialExpression = 1 ];

/// The messages still open, and how many were counted without a row.
Property OpenCount As %Integer [ InitialExpression = 0 ];

Property Overflow As %Integer [ InitialExpression = 0 ];

/// The times of the first and the last message, UTC.
Property FirstAt As %String(MAXLEN = 30);

Property LastAt As %String(MAXLEN = 30);

Property OpenedAt As %String(MAXLEN = 30);

/// Who to call and what to check, copied when it opens from the rule, else from the receiver.
Property CallLine As %String(MAXLEN = 400);

Property Runbook As %String(MAXLEN = 1000);

Property ClosedBy As %String(MAXLEN = 128);

Property ClosedAt As %String(MAXLEN = 30);

Property Reason As %String(MAXLEN = 1000);

/// The last closed group of the same problem, or empty.
Property PreviousId As %String(MAXLEN = 20);

/// The problem's key: kind, rule and receiver; a digest of them when they are long.
ClassMethod Key(kind As %String, receiver As %String, ruleId As %String = "") As %String
{
    Set key = kind _ "|" _ ruleId _ "|" _ receiver
    If $LENGTH(key) > 150 Set key = kind _ "|" _ ##class(Shutter.Util.Digest).SHA256Hex(key)
    Quit key
}

/// The open group of a problem, or "".
ClassMethod Active(kind As %String, receiver As %String, ruleId As %String = "") As Shutter.Store.Group
{
    Set key = ..Key(kind, receiver, ruleId), id = ""
    &sql(SELECT ID INTO :id FROM Shutter_Store.ProblemGroup WHERE ActiveKey = :key)
    Quit:(SQLCODE'=0)||(id="") ""
    Quit ..%OpenId(id)
}

/// Puts one message in its problem's open group, opening the group if there is none. problem: {"kind", "receiver", "namespace",
/// "item", "cause", "ruleId", "label", "call", "runbook"}, message: {"namespace", "headerId", "controlId", "caseId", "at",
/// "code"}; only kind, receiver, and the message's namespace and header are needed. The same message twice adds nothing.
/// opened is 1 when this call opened the group, added when the message has a new row or was newly counted in Overflow. A
/// message past MAXMEMBERS has no row to be recognised by, so the caller's own mark is what stops it being counted twice.
ClassMethod Put(problem As %DynamicObject, message As %DynamicObject, Output group As Shutter.Store.Group, Output opened As %Boolean, Output added As %Boolean) As %Status
{
    Set group = "", opened = 0, added = 0
    Set kind = ..Text(problem, "kind"), receiver = ..Text(problem, "receiver"), ruleId = ..Text(problem, "ruleId")
    If '$LISTFIND($LISTBUILD("no_answer", "cause", "no_case"), kind) || (receiver = "") Quit $$$ERROR($$$GeneralError, "A group needs its kind and its receiver")
    If (..Text(message, "namespace") = "") || (..Text(message, "headerId") = "") Quit $$$ERROR($$$GeneralError, "A group's message needs its namespace and its header")
    If '..Take() Quit ..Busy()
    Set entry = $TLEVEL, sc = $$$OK
    Try {
        TSTART
        Set group = ..Active(kind, receiver, ruleId)
        If '$ISOBJECT(group) {
            Set group = ..Fresh(problem, message, .sc)
            Quit:$$$ISERR(sc)
            Set opened = 1
        } Else {
            // The object may be one this process opened before another one's act.
            Set sc = group.%Reload()
            Quit:$$$ISERR(sc)
        }
        If ##class(Shutter.Store.GroupMember).IdOf(group.%Id(), ..Text(message, "namespace"), ..Text(message, "headerId")) = "" {
            Set sc = group.Add(message)
            Quit:$$$ISERR(sc)
            Set added = 1
        }
        TCOMMIT
    } Catch ex {
        Set sc = ex.AsStatus()
    }
    TROLLBACK:$TLEVEL>entry 1
    Do ..Release()
    If $$$ISERR(sc) Set group = "", opened = 0, added = 0
    Quit sc
}

/// A new open group, saved, with its event.
ClassMethod Fresh(problem As %DynamicObject, message As %DynamicObject, Output sc As %Status) As Shutter.Store.Group [ Private ]
{
    Set g = ..%New()
    Set g.Kind = ..Text(problem, "kind"), g.Receiver = ..Text(problem, "receiver"), g.RuleId = ..Text(problem, "ruleId")
    Set g.Namespace = ..Text(problem, "namespace"), g.Item = ..Text(problem, "item")
    Set g.Cause = ..Text(problem, "cause"), g.Label = $EXTRACT(..Text(problem, "label"), 1, 80)
    Set g.CallLine = $EXTRACT(..Text(problem, "call"), 1, 400), g.Runbook = $EXTRACT(..Text(problem, "runbook"), 1, 1000)
    Set key = ..Key(g.Kind, g.Receiver, g.RuleId), previous = ""
    &sql(SELECT MAX(ID) INTO :previous FROM Shutter_Store.ProblemGroup WHERE ProblemKey = :key)
    Set:SQLCODE'=0 previous = ""
    Set g.ProblemKey = key, g.ActiveKey = key, g.PreviousId = previous
    Set g.OpenedAt = ##class(Shutter.Util.Time).NowUTC()
    Set sc = g.%Save()
    Quit:$$$ISERR(sc) ""
    Set sc = ##class(Shutter.Store.GroupEvent).Add(g.%Id(), "opened", $SELECT(previous = "": "", 1: "the same problem was closed before, group " _ previous), "Group Watch")
    Quit g
}

/// One message's row, or one more in Overflow, and the counts. Inside Put's lock and transaction.
Method Add(message As %DynamicObject) As %Status [ Private ]
{
    Set at = ..Text(message, "at"), id = ..%Id(), rows = 0
    Set:at="" at = ##class(Shutter.Util.Time).NowUTC()
    If ..Kind '= "cause" {
        &sql(SELECT COUNT(*) INTO :rows FROM Shutter_Store.GroupMember WHERE GroupId = :id)
        If SQLCODE '= 0 Quit $$$ERROR($$$GeneralError, "The group's messages could not be counted: SQLCODE " _ SQLCODE)
    }
    If rows < ..MaxMembers() {
        Set m = ##class(Shutter.Store.GroupMember).%New()
        Set m.GroupId = id, m.Namespace = ..Text(message, "namespace"), m.HeaderId = ..Text(message, "headerId")
        Set m.ControlId = $EXTRACT(..Text(message, "controlId"), 1, 200), m.CaseId = ..Text(message, "caseId"), m.At = at
        Set m.Code = $EXTRACT(..Text(message, "code"), 1, 40)
        Set sc = m.%Save()
        Quit:$$$ISERR(sc) sc
        Set ..OpenCount = ..OpenCount + 1
    } Else {
        Set ..Overflow = ..Overflow + 1
    }
    If (..FirstAt = "") || (at ']] ..FirstAt) Set ..FirstAt = at
    If at ]] ..LastAt Set ..LastAt = at
    Set ..Version = ..Version + 1
    Quit ..%Save()
}

/// MAXMEMBERS, or the lower number a unit test set.
ClassMethod MaxMembers() As %Integer
{
    Quit $GET(^Shutter.Group("maxMembers"), ..#MAXMEMBERS)
}

/// What a group's card counts over its messages: {"listed", "codes", "seen"}, how many it lists, their codes (CodesOf) and what was seen
/// of their patients (Shutter.Util.PatientSeen.Tally). Every open Incidents page asks for it every 15 seconds, so what was counted for a
/// group of more than KEEPOVER messages is kept in ^Shutter.Group("counts", id), with the group's version and the number of notes on its
/// messages (GroupMember.Note). Both are read before the count: one that a change overtakes is kept under the old pair, and the next
/// call counts again.
ClassMethod Counts(g As Shutter.Store.Group) As %DynamicObject
{
    Set id = g.%Id(), key = +g.Version _ ":" _ $GET(^Shutter.Group("noted", id), 0), kept = $GET(^Shutter.Group("counts", id))
    If $LISTGET(kept, 1) = key Quit {}.%FromJSON($LIST(kept, 2))
    Set listed = 0
    &sql(SELECT COUNT(*) INTO :listed FROM Shutter_Store.GroupMember WHERE GroupId = :id)
    Set counts = {"codes": (..CodesOf(id)), "seen": (##class(Shutter.Util.PatientSeen).Tally(g))}
    Do counts.%Set("listed", +listed, "number")
    If listed > $GET(^Shutter.Group("keepOver"), ..#KEEPOVER) Set ^Shutter.Group("counts", id) = $LISTBUILD(key, counts.%ToJSON())
    Quit counts
}

/// The refusal codes in a group, the most frequent first, at most 20: [{"code", "count"}]. A message with no code is counted under null.
ClassMethod CodesOf(groupId As %String) As %DynamicArray
{
    Set out = []
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 20 %EXACT(Code) AS C, COUNT(*) AS N FROM Shutter_Store.GroupMember WHERE GroupId = ? GROUP BY %EXACT(Code) ORDER BY 2 DESC, 1", groupId)
    While rs.%Next() {
        Set one = {}, code = rs.%Get("C")
        Do one.%Set("code", code, $SELECT(code = "": "null", 1: "string")), one.%Set("count", +rs.%Get("N"), "number")
        Do out.%Push(one)
    }
    Quit out
}

/// One message of a group reaches an end: answered_late, refused_later, handled_by_hand or closed. caseId, when given, is
/// the case that now has it. Only an open message moves, so a second call changes nothing (moved = 0).
ClassMethod Settle(groupId As %String, namespace As %String, headerId As %String, state As %String, by As %String = "", caseId As %String = "", Output moved As %Boolean) As %Status
{
    Set moved = 0
    If '$LISTFIND($LISTBUILD("answered_late", "refused_later", "handled_by_hand", "closed"), state) Quit $$$ERROR($$$GeneralError, "No such end for a group's message: " _ state)
    If '..Take() Quit ..Busy()
    Set entry = $TLEVEL, sc = $$$OK
    Try {
        TSTART
        Set m = ##class(Shutter.Store.GroupMember).IdOf(groupId, namespace, headerId)
        If m '= "" Set m = ##class(Shutter.Store.GroupMember).%OpenId(m)
        If $ISOBJECT(m) {
            Set sc = m.%Reload()
            Quit:$$$ISERR(sc)
            If m.State = "open" {
                Set m.State = state, m.By = by, m.StateAt = ##class(Shutter.Util.Time).NowUTC()
                Set:caseId'="" m.CaseId = caseId
                Set sc = m.%Save()
                Quit:$$$ISERR(sc)
                Set sc = ..Recount(groupId)
                Quit:$$$ISERR(sc)
                Set moved = 1
            }
        }
        TCOMMIT
    } Catch ex {
        Set sc = ex.AsStatus()
    }
    TROLLBACK:$TLEVEL>entry 1
    Do ..Release()
    Set:$$$ISERR(sc) moved = 0
    Quit sc
}

/// OpenCount from the rows, and the version on. Inside a lock and a transaction.
ClassMethod Recount(groupId As %String) As %Status [ Private ]
{
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.GroupMember WHERE GroupId = :groupId AND State = 'open')
    If SQLCODE '= 0 Quit $$$ERROR($$$GeneralError, "The group's messages could not be counted: SQLCODE " _ SQLCODE)
    Set g = ..%OpenId(groupId)
    If '$ISOBJECT(g) Quit $$$ERROR($$$GeneralError, "No group " _ groupId)
    Set sc = g.%Reload()
    Quit:$$$ISERR(sc) sc
    Set g.OpenCount = n, g.Version = g.Version + 1
    Quit g.%Save()
}

/// Every open group brought up to date with the cases, then closed when nothing in it is left open. A cause or an unanswered
/// message settles when its case is finished (resolved, or failed and abandoned); a message with no case settles when a case
/// that names it appears. Two statements a group and never a read per message. A group with an overflow is never closed here: a
/// person closes it, since the messages with no row cannot be followed. closed is how many closed.
ClassMethod SettleAll(Output closed As %Integer) As %Status
{
    Set closed = 0, all = $$$OK
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.ProblemGroup WHERE State = 'open' ORDER BY ID")
    If rs.%SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "The open groups could not be read: SQLCODE " _ rs.%SQLCODE)
    Set ids = ""
    While rs.%Next() { Set ids = ids _ $LISTBUILD(rs.%Get("ID")) }
    For i = 1:1:$LISTLENGTH(ids) {
        Set sc = ..SettleOne($LIST(ids, i), .one)
        If $$$ISERR(sc) { Set all = $$$ADDSC(all, sc) } Else { Set closed = closed + one }
    }
    Quit all
}

ClassMethod SettleOne(groupId As %String, Output closed As %Boolean) As %Status [ Private ]
{
    Set closed = 0
    If '..Take() Quit ..Busy()
    Set entry = $TLEVEL, sc = $$$OK
    Try {
        TSTART
        Set now = ##class(Shutter.Util.Time).NowUTC(), moved = 0
        Set g = ..%OpenId(groupId)
        If $ISOBJECT(g) {
            Set sc = g.%Reload()
            Quit:$$$ISERR(sc)
            If g.Kind = "no_case" {
                // A case that names the message now has it: the group no longer needs to say that nobody was told. One that was
                // finished before this message's own time does not: a header sent again keeps its id, and that case was the earlier run's.
                &sql(UPDATE Shutter_Store.GroupMember m SET m.State = 'closed', m.StateAt = :now, m."By" = 'a case opened',
                       m.CaseId = (SELECT MAX(c.CaseId) FROM Shutter_Store."Case" c WHERE c.SourceNamespace = m.Namespace AND c.OriginHeaderId = m.HeaderId
                         AND (m."At" IS NULL OR c.OpenedAt >= m."At" OR (c.State <> 'resolved' AND (c.State <> 'failed' OR c.Disposition IS NULL OR c.Disposition <> 'abandoned'))))
                     WHERE m.GroupId = :groupId AND m.State = 'open' AND EXISTS (SELECT 1 FROM Shutter_Store."Case" c WHERE c.SourceNamespace = m.Namespace AND c.OriginHeaderId = m.HeaderId
                         AND (m."At" IS NULL OR c.OpenedAt >= m."At" OR (c.State <> 'resolved' AND (c.State <> 'failed' OR c.Disposition IS NULL OR c.Disposition <> 'abandoned')))))
            } Else {
                &sql(UPDATE Shutter_Store.GroupMember SET State = 'closed', StateAt = :now, "By" = 'the case closed'
                     WHERE GroupId = :groupId AND State = 'open' AND CaseId IN (SELECT CaseId FROM Shutter_Store."Case" WHERE State = 'resolved' OR (State = 'failed' AND Disposition = 'abandoned')))
            }
            If (SQLCODE '= 0) && (SQLCODE '= 100) Set sc = $$$ERROR($$$GeneralError, "Group " _ groupId _ " could not be compared with the cases: SQLCODE " _ SQLCODE _ " " _ $GET(%msg)) Quit
            If (SQLCODE = 0) && (%ROWCOUNT > 0) {
                Set sc = ..Recount(groupId)
                Quit:$$$ISERR(sc)
                Set sc = g.%Reload()
                Quit:$$$ISERR(sc)
            }
            If (g.State = "open") && (g.OpenCount = 0) && (g.Overflow = 0) {
                Set sc = g.Finish("Every message in it is settled", "Group Watch")
                Quit:$$$ISERR(sc)
                Set closed = 1
            }
        }
        TCOMMIT
    } Catch ex {
        Set sc = ex.AsStatus()
    }
    TROLLBACK:$TLEVEL>entry 1
    Do ..Release()
    Set:$$$ISERR(sc) closed = 0
    Quit sc
}

/// A person closes a group with a reason. Refused when the group has moved on since expected was read (moved = 1) or is
/// closed. Its open messages are done with: a later one of the same problem opens a new group, which names this one.
ClassMethod Close(groupId As %String, expected As %Integer, reason As %String, by As %String, Output moved As %Boolean) As %Status
{
    Set moved = 0, reason = $ZSTRIP(reason, "<>W")
    If (reason = "") || ($LENGTH(reason) > 1000) Quit $$$ERROR($$$GeneralError, "A close needs a reason of 1 to 1,000 characters")
    If by = "" Quit $$$ERROR($$$GeneralError, "A close needs the person")
    If '..Take() Quit ..Busy()
    Set entry = $TLEVEL, sc = $$$OK
    Try {
        TSTART
        Set g = ..%OpenId(groupId)
        If '$ISOBJECT(g) Set sc = $$$ERROR($$$GeneralError, "No group " _ groupId) Quit
        Set sc = g.%Reload()
        Quit:$$$ISERR(sc)
        If g.State '= "open" Set moved = 1, sc = $$$ERROR($$$GeneralError, "Group " _ groupId _ " is closed") Quit
        If g.Version '= +expected Set moved = 1, sc = $$$ERROR($$$GeneralError, "Group " _ groupId _ " has moved on") Quit
        Set sc = g.Finish(reason, by)
        Quit:$$$ISERR(sc)
        TCOMMIT
    } Catch ex {
        Set sc = ex.AsStatus()
    }
    TROLLBACK:$TLEVEL>entry 1
    Do ..Release()
    Quit sc
}

/// The close itself: the open messages, the row and the event. Inside a lock and a transaction.
Method Finish(reason As %String, by As %String) As %Status [ Private ]
{
    Set id = ..%Id(), now = ##class(Shutter.Util.Time).NowUTC()
    &sql(UPDATE Shutter_Store.GroupMember SET State = 'closed', "By" = :by, StateAt = :now WHERE GroupId = :id AND State = 'open')
    If (SQLCODE '= 0) && (SQLCODE '= 100) Quit $$$ERROR($$$GeneralError, "The group's messages could not be closed: SQLCODE " _ SQLCODE)
    Set ..State = "closed", ..ActiveKey = "closed:" _ id, ..ClosedBy = by, ..ClosedAt = now, ..Reason = reason
    Set ..OpenCount = 0, ..Version = ..Version + 1
    Set sc = ..%Save()
    Quit:$$$ISERR(sc) sc
    Quit ##class(Shutter.Store.GroupEvent).Add(id, "closed", reason, by)
}

/// A case is about to be purged (Shutter.Store.Case.PurgeCase, inside its transaction): its messages keep their place in the
/// group without it. A case is purged only once it is finished, so a message still open is settled.
ClassMethod CasePurged(caseId As %String) As %Status
{
    Quit:caseId="" $$$OK
    Set now = ##class(Shutter.Util.Time).NowUTC()
    &sql(UPDATE Shutter_Store.GroupMember SET State = 'closed', "By" = 'the case closed', StateAt = :now WHERE CaseId = :caseId AND State = 'open')
    If (SQLCODE '= 0) && (SQLCODE '= 100) Quit $$$ERROR($$$GeneralError, "The groups of case " _ caseId _ ": SQLCODE " _ SQLCODE)
    If SQLCODE = 0 {
        // The counts follow; a group left with nothing open is closed by the next SettleAll.
        &sql(UPDATE Shutter_Store.ProblemGroup g SET g.OpenCount = (SELECT COUNT(*) FROM Shutter_Store.GroupMember m WHERE m.GroupId = g.ID AND m.State = 'open'), g.Version = g.Version + 1
             WHERE g.State = 'open' AND g.ID IN (SELECT GroupId FROM Shutter_Store.GroupMember WHERE CaseId = :caseId))
        If (SQLCODE '= 0) && (SQLCODE '= 100) Quit $$$ERROR($$$GeneralError, "The groups of case " _ caseId _ ": SQLCODE " _ SQLCODE)
    }
    &sql(UPDATE Shutter_Store.GroupMember SET CaseId = NULL WHERE CaseId = :caseId)
    If (SQLCODE '= 0) && (SQLCODE '= 100) Quit $$$ERROR($$$GeneralError, "The groups of case " _ caseId _ ": SQLCODE " _ SQLCODE)
    Quit $$$OK
}

/// Closed groups older than cutoff go with their messages and events, each in its own transaction. Returns how many went.
ClassMethod PurgeClosedBefore(cutoff As %String) As %Integer
{
    Set n = 0
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.ProblemGroup WHERE State = 'closed' AND ClosedAt < ?", cutoff)
    While rs.%Next() {
        Set id = rs.%Get("ID"), sc = $$$OK
        TSTART
        For table = "GroupMember", "GroupEvent" {
            If $$$ISOK(sc) {
                Set d = ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store." _ table _ " WHERE GroupId = ?", id)
                If d.%SQLCODE < 0 Set sc = $$$ERROR($$$GeneralError, table _ ": SQLCODE " _ d.%SQLCODE)
            }
        }
        If $$$ISOK(sc) Set sc = ..%DeleteId(id)
        If $$$ISOK(sc) {
            TCOMMIT
            Kill ^Shutter.Group("counts", id), ^Shutter.Group("noted", id)
            Set n = n + 1
        } Else {
            TROLLBACK 1
        }
    }
    Quit n
}

/// The one lock of every write to the groups.
ClassMethod Take() As %Boolean [ Private ]
{
    Lock +^Shutter.Group("write"):5
    Quit $TEST
}

ClassMethod Release() [ Private ]
{
    Lock -^Shutter.Group("write")
}

ClassMethod Busy() As %Status [ Private ]
{
    Quit $$$ERROR($$$GeneralError, "Another write to the groups is still running: try again")
}

/// A key's text, "" when absent, null or not text or a number.
ClassMethod Text(o As %DynamicObject, key As %String) As %String
{
    Quit:'$ISOBJECT(o) ""
    Quit $SELECT($LISTFIND($LISTBUILD("string", "number"), o.%GetTypeOf(key)): o.%Get(key), 1: "")
}

Storage Default
{
<Data name="GroupDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>Kind</Value>
</Value>
<Value name="3">
<Value>Receiver</Value>
</Value>
<Value name="4">
<Value>Namespace</Value>
</Value>
<Value name="5">
<Value>Item</Value>
</Value>
<Value name="6">
<Value>Cause</Value>
</Value>
<Value name="7">
<Value>RuleId</Value>
</Value>
<Value name="8">
<Value>Label</Value>
</Value>
<Value name="9">
<Value>ProblemKey</Value>
</Value>
<Value name="10">
<Value>ActiveKey</Value>
</Value>
<Value name="11">
<Value>State</Value>
</Value>
<Value name="12">
<Value>Version</Value>
</Value>
<Value name="13">
<Value>OpenCount</Value>
</Value>
<Value name="14">
<Value>Overflow</Value>
</Value>
<Value name="15">
<Value>FirstAt</Value>
</Value>
<Value name="16">
<Value>LastAt</Value>
</Value>
<Value name="17">
<Value>OpenedAt</Value>
</Value>
<Value name="18">
<Value>CallLine</Value>
</Value>
<Value name="19">
<Value>Runbook</Value>
</Value>
<Value name="20">
<Value>ClosedBy</Value>
</Value>
<Value name="21">
<Value>ClosedAt</Value>
</Value>
<Value name="22">
<Value>Reason</Value>
</Value>
<Value name="23">
<Value>PreviousId</Value>
</Value>
</Data>
<DataLocation>^Shutter.Store.GroupD</DataLocation>
<DefaultData>GroupDefaultData</DefaultData>
<IdLocation>^Shutter.Store.GroupD</IdLocation>
<IndexLocation>^Shutter.Store.GroupI</IndexLocation>
<StreamLocation>^Shutter.Store.GroupS</StreamLocation>
<Type>%Storage.Persistent</Type>
}
}
