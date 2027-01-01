/// One group for each cause of a receiver's refusals (CONTRACTS 21.5). A site names its causes in the receiver's refusal_causes: rules
/// of a code, a phrase or both. Group Watch calls Poll every ten seconds while a receiver has it on. It walks Shutter's cases by
/// row id from the newest one there was when the switch went on, reads the receiver's own words for each refusal, and puts the case
/// in the open group of the first rule that fits, or in the receiver's one group for refusals no rule names. Every minute it goes over the
/// open cases that are in none of these groups, for a refusal that came after the walk had passed (Missed). Then it has the messages'
/// patients looked at (Shutter.Util.PatientSeen).
///
/// The receiver's words are compared with the site's, field by field, never searched, never run, and never kept: a group holds the
/// rule's own label, a code and ids. It sends nothing and changes no case. The watched namespace is read, by ids it has; nothing is
/// locked or written there.
///
/// Its marks are in ^Shutter.Group("mark", "causes"): "case", the last case walked; "receiver", name, its newest case when its switch
/// went on, and when; "wait", a case whose delivery or answer isn't there yet; "unread", a group's refusals whose words were never
/// found; "unplaced", a receiver's refusals whose delivery wasn't found yet, by their case; "round", how far Missed is and when it began;
/// "seen" (PatientSeen).
Class Shutter.Util.RefusalCause [ Abstract ]
{

Parameter INBUILD = 1;

/// Cases walked in a poll.
Parameter CASES = 500;

/// Seconds a case must have been there: its first save comes a moment before its receiver and its outcome are in it.
Parameter LAG = 5;

/// How long a case waits for its delivery to be found or its answer to be read.
Parameter WAITSECONDS = 120;

/// Missed: the seconds from the start of a round to the next one's, how many open cases a poll goes over and how many of them it looks
/// up in the engine, and how many days after it was opened a case is looked at.
Parameter ROUNDSECONDS = 60;

Parameter OPEN = 1000;

Parameter LOOKS = 50;

Parameter BACKDAYS = 7;

/// Seconds a poll takes at most, but for the case it is in; the waiting cases have half of them.
Parameter BUDGET = 5;

/// Where a rule's id goes for a duplicate the receiver itself is declared to say. No rule of a site's can have an underscore.
Parameter DUPLICATE = "declared_duplicate";

/// How many days a card says since when it counts.
Parameter NEWDAYS = 7;

/// Refusals no rule fits before the Doctor says so, when they are more than half of the open ones.
Parameter MANY = 20;

/// Group Watch's part "causes". The arguments are for the tests: a profile, the time (UTC, with milliseconds), and that the switch has
/// just gone on.
ClassMethod Poll(profile As %DynamicObject = "", now As %String = "", fresh As %Boolean = 0) As %Status
{
    Set begun = $ZHOROLOG
    Set:now="" now = ##class(Shutter.Util.Time).NowUTCms()
    If '$ISOBJECT(profile) {
        Set profile = ##class(Shutter.Store.SiteProfile).Current()
        // Group Watch keeps no note of a part that is off (CONTRACTS 21.3). With none, the switch has just gone on: marks left of an
        // earlier time would group what was refused meanwhile.
        Set fresh = '$DATA(^Shutter.Group("part", "causes"))
    }
    Set list = ..Receivers(profile)
    If fresh || (list.%Size() = 0) Kill ^Shutter.Group("mark", "causes")
    If list.%Size() = 0 Quit $$$OK
    Set sc = ..Begin(list, now)
    If $$$ISERR(sc) Quit sc
    Set iter = list.%GetIterator()
    While iter.%GetNext(.i, .r) { Set on(r.name) = r }
    Set sc = ..Waiting(.on, now, begun + (..#BUDGET / 2))
    // Nothing can be written: the walk would only wait for the same lock.
    If $$$ISERR(sc) Quit sc
    Set sc = ..Walk(.on, now, begun + ..#BUDGET)
    If $$$ISOK(sc) Set sc = ..Missed(.on, now, begun + ..#BUDGET)
    Set seen = ##class(Shutter.Util.PatientSeen).Poll(list, now)
    Quit $SELECT($$$ISERR(sc) && $$$ISERR(seen): $$$ADDSC(sc, seen), $$$ISERR(seen): seen, 1: sc)
}

/// The receivers that have it on, one object each: name, ns, item, adtItems, rules, duplicates, call, runbook, and mode, how their
/// application's answers are read (app_ack).
ClassMethod Receivers(profile As %DynamicObject) As %DynamicArray
{
    Set out = []
    Set iter = ##class(Shutter.Util.GroupSettings).ReceiversWith("causes", profile).%GetIterator()
    While iter.%GetNext(.i, .entry) { Do out.%Push(..ReceiverOf(entry)) }
    Quit out
}

/// One of them, from its entry in the profile.
ClassMethod ReceiverOf(entry As %DynamicObject) As %DynamicObject
{
    Set causes = ##class(Shutter.Util.GroupSettings).Causes(entry), watch = entry.%Get("watch")
    Set r = {"name": (entry.%Get("name")), "ns": ($NAMESPACE), "item": "", "call": (entry.%Get("call")), "runbook": (entry.%Get("runbook")), "duplicates": (entry.%Get("duplicates"))}
    If $ISOBJECT(watch) Set r.item = watch.%Get("item") Set:watch.%Get("namespace")'="" r.ns = $ZCONVERT(watch.%Get("namespace"), "U")
    Set r.adtItems = causes.adtItems, r.rules = causes.rules, r.mode = ##class(Shutter.Util.GroupSettings).AppAck(entry).mode
    Quit r
}

/// The marks: where the walk starts, and from which case on each receiver counts. A receiver switched on while the walk is behind
/// starts at its own time, and one switched off is forgotten.
ClassMethod Begin(list As %DynamicArray, now As %String) As %Status
{
    Set mark = $GET(^Shutter.Group("mark", "causes", "case")), newest = ""
    // The table was emptied and its ids begin again: from its first case, or nothing would be grouped until they pass the mark.
    If (mark '= "") && ($GET(^Shutter.Store.CaseD) < mark) {
        Kill ^Shutter.Group("mark", "causes")
        Set (mark, newest, ^Shutter.Group("mark", "causes", "case")) = 0
    }
    Set iter = list.%GetIterator()
    While iter.%GetNext(.i, .r) {
        Set on(r.name) = ""
        If (mark '= "") && $DATA(^Shutter.Group("mark", "causes", "receiver", r.name)) Continue
        If newest = "" {
            &sql(SELECT TOP 1 ID INTO :newest FROM Shutter_Store."Case" ORDER BY ID DESC)
            If SQLCODE < 0 Return $$$ERROR($$$GeneralError, "Shutter's cases could not be read: SQLCODE " _ SQLCODE)
            Set:SQLCODE=100 newest = 0
        }
        If mark = "" Set (mark, ^Shutter.Group("mark", "causes", "case")) = newest
        Set ^Shutter.Group("mark", "causes", "receiver", r.name) = $LISTBUILD(newest, now)
    }
    For kind = "receiver", "unplaced", "seen" {
        Set name = ""
        For {
            Set name = $ORDER(^Shutter.Group("mark", "causes", kind, name)) Quit:name=""
            If '$DATA(on(name)) Kill ^Shutter.Group("mark", "causes", kind, name) Continue
            // 1.6.1 and before kept a number here and not the cases: Missed finds those that are still open.
            If kind = "unplaced" ZKill ^Shutter.Group("mark", "causes", kind, name)
        }
    }
    // A group that was purged.
    Set id = ""
    For {
        Set id = $ORDER(^Shutter.Group("mark", "causes", "unread", id)) Quit:id=""
        Kill:'##class(Shutter.Store.Group).%ExistsId(id) ^Shutter.Group("mark", "causes", "unread", id)
    }
    Quit $$$OK
}

/// The new cases, in the order of their ids. The mark moves past each one it has dealt with. It stops at the first that is younger
/// than LAG, and at a write it could not make.
ClassMethod Walk(ByRef on, now As %String, until As %Numeric) As %Status
{
    Set mark = +$GET(^Shutter.Group("mark", "causes", "case")), most = ..#CASES, n = 0
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP ? ID, Receiver, State, FailureOutcome, OpenedAt FROM Shutter_Store.""Case"" WHERE ID > ? ORDER BY ID", most, mark)
    If rs.%SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "Shutter's cases could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message)
    While rs.%Next() { Set n = n + 1, cases(n) = $LISTBUILD(rs.%Get("ID"), rs.%Get("Receiver"), rs.%Get("State"), rs.%Get("FailureOutcome"), rs.%Get("OpenedAt")) }
    Kill rs
    Set sc = $$$OK
    For i = 1:1:n {
        Set id = $LIST(cases(i), 1), name = $LIST(cases(i), 2), age = ##class(Shutter.Util.Time).MillisBetween($LIST(cases(i), 5), now)
        // Either way round: a case that a clock wrote ahead of this one is not young, the clock was set back since.
        Quit:(age'="")&&($ZABS(age)<(..#LAG*1000))
        If ($LIST(cases(i), 3) = "detected") && ($LIST(cases(i), 4) = "") && $SELECT(name = "": 1, 1: $DATA(on(name))) {
            // Its workflow is held up before its second save, which has the outcome: looked at again.
            Do ..Later(id, now)
        } ElseIf (name '= "") && $DATA(on(name)) && ($LIST(cases(i), 4) = "rejected") && (id > $LISTGET($GET(^Shutter.Group("mark", "causes", "receiver", name)), 1)) {
            Set sc = ..One(.on, id, 0, .again)
            Quit:$$$ISERR(sc)
            Do:again ..Later(id, now)
        }
        Set ^Shutter.Group("mark", "causes", "case") = id
        Quit:$ZHOROLOG>until
    }
    Quit sc
}

/// Puts a case on the list of those that wait.
ClassMethod Later(id As %String, now As %String) [ Private ]
{
    Set ^Shutter.Group("mark", "causes", "wait", id) = ##class(Shutter.Util.Time).PlusMillis(now, ..#WAITSECONDS * 1000)
}

/// The cases that wait, each poll from where the last one stopped. One past its time is taken as it is.
ClassMethod Waiting(ByRef on, now As %String, until As %Numeric) As %Status
{
    Set sc = $$$OK, from = $GET(^Shutter.Group("mark", "causes", "waited")), n = 0
    For way = 1, 2 {
        Set id = $SELECT(way = 1: from, 1: "")
        For {
            Set id = $ORDER(^Shutter.Group("mark", "causes", "wait", id), 1, end) Quit:id=""
            If way = 2, id > from Quit
            Set n = n + 1, ids(n) = id, ends(n) = end
        }
    }
    For i = 1:1:n {
        Set sc = ..One(.on, ids(i), now ]] ends(i), .again)
        Quit:$$$ISERR(sc)
        Kill:'again ^Shutter.Group("mark", "causes", "wait", ids(i))
        Set ^Shutter.Group("mark", "causes", "waited") = ids(i)
        Quit:$ZHOROLOG>until
    }
    Quit sc
}

/// The open cases of the last BACKDAYS that are in no group of a cause, from the newest to the oldest and round again. The walk passes a case once,
/// so it misses the one that was opened for another failure and whose message the receiver has refused since, the one whose outcome was
/// put right to a refusal later, and the one whose delivery wasn't found in time. A case that still moves waits for a later round.
ClassMethod Missed(ByRef on, now As %String, until As %Numeric) As %Status
{
    Set round = $GET(^Shutter.Group("mark", "causes", "round")), below = $LISTGET(round, 1), begun = $LISTGET(round, 2), sc = $$$OK
    If below = "" {
        Set age = ##class(Shutter.Util.Time).MillisBetween(begun, now)
        If (age '= "") && (age >= 0) && (age < (..#ROUNDSECONDS * 1000)) Quit sc
        Do ..DropFinished()
        Set below = 999999999999999, begun = now
    }
    Set most = ..#OPEN, n = 0, since = ##class(Shutter.Util.AnswerIndex).Ago(now, ..#BACKDAYS * 86400), walked = +$GET(^Shutter.Group("mark", "causes", "case"))
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP ? ID, CaseId, Receiver, FailureOutcome, SourceNamespace, OriginHeaderId FROM Shutter_Store.""Case"" WHERE ID < ? AND State IN ('blocked', 'escalated', 'awaiting_approval', 'grouped', 'failed') AND (Disposition IS NULL OR Disposition <> 'abandoned') AND FailureOutcome IN ('error', 'uncertain', 'rejected') AND OpenedAt > ? ORDER BY ID DESC", most, below, since)
    If rs.%SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "Shutter's open cases could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message)
    While rs.%Next() { Set n = n + 1, cases(n) = $LISTBUILD(rs.%Get("ID"), rs.%Get("CaseId"), rs.%Get("Receiver"), rs.%Get("FailureOutcome"), rs.%Get("SourceNamespace"), rs.%Get("OriginHeaderId")) }
    Kill rs
    Set (looks, passed) = 0
    For i = 1:1:n {
        Set id = $LIST(cases(i), 1), name = $LIST(cases(i), 3), refused = ($LIST(cases(i), 4) = "rejected")
        If (name '= "") && $DATA(on(name)) && (id <= walked) && '$DATA(^Shutter.Group("mark", "causes", "wait", id)) && '..IsGrouped($LIST(cases(i), 2)) && '..IsPlaced($LIST(cases(i), 5), $LIST(cases(i), 6)) {
            If 'refused {
                Set looks = looks + 1, sc = ..One(.on, id, 0, , 1)
            } ElseIf $DATA(^Shutter.Group("mark", "causes", "unplaced", name, id)) {
                Set looks = looks + 1, sc = ..One(.on, id, 1)
            } ElseIf id > $LISTGET($GET(^Shutter.Group("mark", "causes", "receiver", name)), 1) {
                Do ..Later(id, now)
            }
            Quit:$$$ISERR(sc)
        }
        Set below = id, passed = i
        Quit:(looks'<..#LOOKS)||($ZHOROLOG>until)
    }
    Set:(passed=n)&&(n<most) below = ""
    Set ^Shutter.Group("mark", "causes", "round") = $LISTBUILD(below, begun)
    Quit sc
}

/// Whether a case has its place in a group of a cause already, open or closed.
ClassMethod IsGrouped(caseId As %String) As %Boolean [ Private ]
{
    &sql(SELECT TOP 1 m.ID INTO :member FROM Shutter_Store.GroupMember m JOIN Shutter_Store.ProblemGroup g ON g.ID = m.GroupId WHERE m.CaseId = :caseId AND g.Kind = 'cause')
    If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The groups could not be read: SQLCODE " _ SQLCODE))
    Quit SQLCODE = 0
}

/// Whether the message itself has its place in one already, by another case: a receiver that answers on a feed can have a case of the failed
/// delivery and one of the refusal.
ClassMethod IsPlaced(ns As %String, header As %String) As %Boolean [ Private ]
{
    Quit:header="" 0
    Set space = $SELECT(ns = "": $NAMESPACE, 1: $ZCONVERT(ns, "U"))
    &sql(SELECT TOP 1 m.ID INTO :member FROM Shutter_Store.GroupMember m JOIN Shutter_Store.ProblemGroup g ON g.ID = m.GroupId WHERE m.Namespace = :space AND m.HeaderId = :header AND g.Kind = 'cause')
    If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The groups could not be read: SQLCODE " _ SQLCODE))
    Quit SQLCODE = 0
}

/// The refusals whose delivery wasn't found are kept for as long as their case is open.
ClassMethod DropFinished() [ Private ]
{
    Set name = ""
    For {
        Set name = $ORDER(^Shutter.Group("mark", "causes", "unplaced", name)) Quit:name=""
        Set id = ""
        For {
            Set id = $ORDER(^Shutter.Group("mark", "causes", "unplaced", name, id)) Quit:id=""
            Set state = "", disposition = ""
            &sql(SELECT State, Disposition INTO :state, :disposition FROM Shutter_Store."Case" WHERE ID = :id)
            If (SQLCODE = 100) || (state = "resolved") || ((state = "failed") && (disposition = "abandoned")) Kill ^Shutter.Group("mark", "causes", "unplaced", name, id)
        }
    }
}

/// Whether the receiver has refused a message since Shutter opened its case for another failure: every delivery of it has ended, none was
/// taken, and the last thing known of any is a refusal. at is when, fed whether it came on the receiver's acknowledgement feed, and reply
/// its words, "" when they can't be read any more. Whatever can't be read, or is still under way, is no refusal.
ClassMethod RefusedSince(ns As %String, header As %String, Output reply As %DynamicObject, Output fed As %Boolean, Output at As %String) As %Boolean
{
    Set (reply, at, text, answered) = "", fed = 0, space = $ZCONVERT(ns, "U")
    Set deliveries = ##class(Shutter.Util.EngineRead).Deliveries(ns, header)
    If deliveries.answer '= "ok" Quit 0
    Set iter = deliveries.rows.%GetIterator()
    While iter.%GetNext(.i, .d) {
        If d.status = "Completed" {
            Set id = d.headerId, (state, when) = ""
            &sql(SELECT State, AnsweredAt INTO :state, :when FROM Shutter_Store.SentMessage WHERE Namespace = :space AND HeaderId = :id)
            If (SQLCODE '= 0) || (state '= "refused") Return 0
            If when ]] at Set at = when, answered = id
            Continue
        }
        If (d.status '= "Error") && (d.status '= "Suspended") Return 0
        Set log = ##class(Shutter.Util.EngineRead).LogRows(ns, d.headerId)
        If log.answer '= "ok" Return 0
        Set rows = log.rows.%GetIterator()
        While rows.%GetNext(.k, .row) {
            Set when = ##class(Shutter.Util.AnswerIndex).Iso(row.timeLogged)
            If at ']] when Set at = when, answered = "", text = row.text
        }
    }
    If at = "" Quit 0
    If answered '= "" Set fed = 1, reply = ..Answer(ns, answered) Quit 1
    If text '[ "MSA|" Quit 0
    Set reply = ##class(Shutter.Util.ReplyWords).Read(text)
    Quit $LISTFIND($LISTBUILD("AE", "AR", "CE", "CR"), $ZCONVERT($ZSTRIP(reply.msa1, "<>W"), "U")) > 0
}

/// One refused case into its group. again: its delivery or its answer isn't there yet, and last is 0. An error is a write that could
/// not be made now; what is wrong with the case itself makes it wait like the others. later 1: a case opened for another failure, which
/// joins only when the receiver has refused its message after the switch went on.
ClassMethod One(ByRef on, id As %String, last As %Boolean, Output again As %Boolean, later As %Boolean = 0) As %Status
{
    Set again = 0, sc = $$$OK
    Try {
        Set case = ##class(Shutter.Store.Case).%OpenId(id, 0)
        // Purged, turned off meanwhile, or not refused after all.
        If '$ISOBJECT(case) Quit
        If (case.Receiver = "") || ((case.State = "detected") && (case.FailureOutcome = "")), 'last, 'later Set again = 1 Quit
        If (case.Receiver = "") || ((case.FailureOutcome = "rejected") = later) Quit
        Set from = $GET(^Shutter.Group("mark", "causes", "receiver", case.Receiver))
        If '$DATA(on(case.Receiver)) || ('later && (id '> $LISTGET(from, 1))) Quit
        Set r = on(case.Receiver), at = case.OpenedAt
        Set ns = $SELECT(case.SourceNamespace '= "": $ZCONVERT(case.SourceNamespace, "U"), 1: $NAMESPACE), header = ..HeaderOf(ns, case, r, .item)
        If header = "" {
            // No row without it: a message kept under another header would tell a resend, and a person, the wrong thing.
            If 'last { Set again = 1 } Else { Set ^Shutter.Group("mark", "causes", "unplaced", r.name, id) = "" }
            Quit
        }
        If (later || $DATA(^Shutter.Group("mark", "causes", "unplaced", r.name, id))) && ..IsPlaced(ns, header) Kill ^Shutter.Group("mark", "causes", "unplaced", r.name, id) Quit
        If later {
            If '..RefusedSince(ns, header, .reply, .fed, .at) Quit
            If ##class(Shutter.Util.Time).MillisBetween($LISTGET(from, 2), at) '> 0 Quit
            Set at = $EXTRACT(at, 1, 19) _ "Z"
        } Else {
            Set reply = ..Reply(ns, header, case, .fed)
            If fed && '$ISOBJECT(reply) && 'last && (r.mode '= "off") Set again = 1 Quit
        }
        Set rule = ..Match(reply, r.rules, r.duplicates)
        Set problem = {"kind": "cause", "receiver": (r.name), "namespace": (ns), "item": (item), "ruleId": "", "cause": "", "label": "", "call": (r.call), "runbook": (r.runbook)}
        If $ISOBJECT(rule) {
            Set problem.ruleId = rule.%Get("id"), problem.cause = rule.%Get("cause"), problem.label = rule.%Get("label")
            Set:rule.%Get("call")'="" problem.call = rule.%Get("call")
        }
        Set message = {"namespace": (ns), "headerId": (header), "controlId": (case.SourceMessageId), "caseId": (case.CaseId), "at": (at), "code": (..CodeOf(reply, rule, case, r.rules))}
        // The groups' own lock, taken here first, so that an error of Put's is the case's and not another write's.
        Lock +^Shutter.Group("write"):5
        If '$TEST Set sc = $$$ERROR($$$GeneralError, "Another write to the groups is still running: the refusals wait for the next poll") Quit
        Set put = ##class(Shutter.Store.Group).Put(problem, message, .group, .opened, .added)
        If $$$ISOK(put) && added && fed && '$ISOBJECT(reply) Set unread = $INCREMENT(^Shutter.Group("mark", "causes", "unread", group.%Id()))
        Lock -^Shutter.Group("write")
        If $$$ISERR(put) Do ..Failed(case, $SYSTEM.Status.GetErrorCodes(put), last, .again) Quit
        Kill ^Shutter.Group("mark", "causes", "unplaced", r.name, id)
    } Catch ex {
        Do ..Failed($GET(case), ex.Name _ " at " _ ex.Location, last, .again)
    }
    Quit sc
}

/// A case that could not be put in a group: tried again, and after its time counted and logged, once. what is an error's code, or its name and
/// place: its own data could hold the message's.
ClassMethod Failed(case As Shutter.Store.Case, what As %String, last As %Boolean, Output again As %Boolean) [ Private ]
{
    Set again = 'last
    Quit:again||'$ISOBJECT(case)
    Quit:$DATA(^Shutter.Group("mark","causes","unplaced",case.Receiver,case.%Id()))
    Set ^Shutter.Group("mark", "causes", "unplaced", case.Receiver, case.%Id()) = ""
    Do ##class(Ens.Util.Log).LogWarning("Shutter.Util.RefusalCause", "One", "The refused case " _ case.CaseId _ " could not be put in a group: " _ what)
}

/// The delivery's own header, and the item it went to; "" when it can't be told.
ClassMethod HeaderOf(ns As %String, case As Shutter.Store.Case, r As %DynamicObject, Output item As %String) As %String [ Private ]
{
    Set item = ##class(Shutter.Util.EngineScope).ItemOf(ns, case)
    Set:(item="")||(item="unreadable") item = r.item
    If item = "" Quit ""
    Set found = ##class(Shutter.Util.EngineRead).DeliveryHeader(ns, $SELECT(case.OriginHeaderId '= "": case.OriginHeaderId, 1: case.SourceHeaderId), item)
    Quit $SELECT(found.answer = "found": found.headerId, 1: "")
}

/// The receiver's words for a refusal, by field, or "" for none. fed: it was refused on a feed of its own, where the engine's log has
/// only the transport's acceptance, and the words are in the answer message.
ClassMethod Reply(ns As %String, header As %String, case As Shutter.Store.Case, Output fed As %Boolean) As %DynamicObject
{
    Set fed = ..RefusedOnFeed(case)
    If fed Quit ..Answer(ns, header)
    Set rows = ##class(Shutter.Util.EngineRead).LogRows(ns, header), text = ""
    If rows.answer = "ok" {
        Set iter = rows.rows.%GetIterator()
        While iter.%GetNext(.i, .row) { Set:row.text["MSA|" text = row.text }
    }
    // A document case keeps the receiver's words apart, for those who may read them.
    If text = "", case.DocumentJSON '= "" {
        Set block = ##class(Shutter.Util.Json).Parse(case.DocumentJSON)
        If $ISOBJECT(block), $ISOBJECT(block.%Get("refusal")) Set text = block.refusal.%Get("text")
    }
    Quit ##class(Shutter.Util.ReplyWords).Read($SELECT(text '= "": text, 1: case.FailureText))
}

/// Whether the refusal came on the receiver's acknowledgement feed (Shutter.Intake.AckMatch).
ClassMethod RefusedOnFeed(case As Shutter.Store.Case) As %Boolean
{
    Quit $EXTRACT(case.FailureReasonCode, 1, 4) = "ack_"
}

/// The words of a refusal on a feed, from the answer that Shutter.Util.AnswerIndex found for the delivery, or "".
ClassMethod Answer(ns As %String, header As %String) As %DynamicObject
{
    Set answer = "", ns = $ZCONVERT(ns, "U")
    &sql(SELECT AnswerHeaderId INTO :answer FROM Shutter_Store.SentMessage WHERE Namespace = :ns AND HeaderId = :header AND State = 'refused')
    If (SQLCODE '= 0) || (answer = "") Quit ""
    Set msg = ##class(Shutter.Util.MessageCopy).Of(ns, answer)
    If '$ISOBJECT(msg) Quit ""
    Set reply = ##class(Shutter.Util.ReplyWords).FromReply(msg)
    Quit $SELECT(reply.msa1 = "": "", 1: reply)
}

/// The first rule that fits a reply (as Shutter.Util.ReplyWords gives it), or "". Pure. What the receiver is declared to say of a
/// duplicate (its duplicates entry) is tried first, and comes back as a rule of the cause duplicate.
ClassMethod Match(reply As %DynamicObject, rules As %DynamicArray, duplicates As %DynamicObject = "") As %DynamicObject
{
    Quit:'$ISOBJECT(reply) ""
    If $ISOBJECT(duplicates), duplicates.%Get("behaviour") = "refuses", ..Fits(reply, duplicates, 0) {
        Quit {"id": (..#DUPLICATE), "cause": "duplicate", "label": "The receiver says it already holds the message", "code": (duplicates.%Get("code"))}
    }
    Quit:'$ISOBJECT(rules) ""
    Set iter = rules.%GetIterator()
    While iter.%GetNext(.i, .rule) { Return:..Fits(reply,rule,1) rule }
    Quit ""
}

/// Whether a reply fits a {"code", "phrase"}, pure: the code equal to an ERR-3, the phrase equal to a field or its beginning, up to
/// where a word ends; letters keep their case. Never a pattern, and never a search in the whole reply.
/// asRule 0, what a receiver is declared to say of a duplicate: an AE or AR, and either is enough, the phrase in MSA-3 only. A resend
/// turns on this one (Shutter.Operation.EngineResend). asRule 1, a rule of the site's: CE and CR as well, the phrase in MSA-3, ERR-7 or
/// ERR-8, and both must fit when both are given.
ClassMethod Fits(reply As %DynamicObject, want As %DynamicObject, asRule As %Boolean) As %Boolean
{
    Set ack = $ZCONVERT($ZSTRIP(reply.msa1, "<>W"), "U")
    Quit:'$LISTFIND($SELECT(asRule:$LISTBUILD("AE","AR","CE","CR"),1:$LISTBUILD("AE","AR")),ack) 0
    Set code = want.%Get("code"), phrase = want.%Get("phrase"), codeFits = 0
    Set phraseFits = (phrase '= "") && ..Begins(reply.msa3, phrase)
    Set iter = reply.errors.%GetIterator()
    While iter.%GetNext(.i, .e) {
        If code '= "" Set:$SELECT(asRule:..CodeIn(e),1:e.code)=code codeFits = 1
        If asRule, phrase '= "", 'phraseFits Set phraseFits = ..Begins(e.diagnostic, phrase) || ..Begins(e."user_message", phrase)
    }
    Quit:'asRule codeFits||phraseFits
    Quit:(code="")&&(phrase="") 0
    Quit ((code = "") || codeFits) && ((phrase = "") || phraseFits)
}

/// Whether a field is the phrase, or begins with it where the next character is neither a letter nor a digit ("ALREADY HELD, entered
/// by hand").
ClassMethod Begins(field As %String, phrase As %String) As %Boolean [ Private ]
{
    Set said = $ZSTRIP(field, "<>W")
    Quit:$EXTRACT(said,1,$LENGTH(phrase))'=phrase 0
    Quit '$MATCH($EXTRACT(said, $LENGTH(phrase) + 1), "[\p{L}\p{N}]")
}

/// An error's code by itself. In an ERR-1, which HL7 had before 2.5, it stands with its text and its table: 103&Table value not found&HL70357.
ClassMethod CodeIn(e As %DynamicObject) As %String
{
    Quit $ZSTRIP($PIECE(e.code, "&", 1), "<>W")
}

/// The refusal's code for the group: the rule's own when it has one, else the first the receiver gave that can be shown. ERR-3 is the
/// receiver's text and could hold a name or a number: it must look like a code and be none of the case's own numbers. A document's case has
/// no number to compare with, since those are kept apart from it, so of a document only a code that one of the rules names is shown, or a
/// short one, which is neither a patient's number nor a name: the document's own case shows such a code too (CaseFindings).
ClassMethod CodeOf(reply As %DynamicObject, rule As %DynamicObject, case As Shutter.Store.Case, rules As %DynamicArray) As %String [ Private ]
{
    If $ISOBJECT(rule), rule.%Get("code") '= "" Quit rule.%Get("code")
    If '$ISOBJECT(reply) Quit ""
    Set document = ..IsDocument(case), named = ""
    If document { Set iter = rules.%GetIterator() While iter.%GetNext(.i, .one) { Set named = named _ $LISTBUILD(one.%Get("code")) } }
    Set iter = reply.errors.%GetIterator()
    While iter.%GetNext(.i, .e) {
        Set code = ..CodeIn(e)
        Continue:code=""
        Return:$SELECT(document:$LISTFIND(named,code)||..IsShort(code),1:..IsCode(code)&&'..IsOwn(code,case)) code
    }
    Quit ""
}

/// Whether a text of the receiver's looks like a code: one word with a digit or an underscore in it, which a surname has not, and fewer
/// than six digits whatever marks stand between them, so no patient's number and no date of birth.
ClassMethod IsCode(text As %String) As %Boolean
{
    Quit:'$MATCH(text,"[A-Za-z0-9][A-Za-z0-9_.:/-]{0,39}") 0
    Quit:'$MATCH(text,".*[0-9_].*") 0
    Quit $LENGTH($ZSTRIP(text, "*E'N")) < 6
}

/// Whether it is a short code: one to three digits, as HL7's own have, with at most three letters and one mark before them (E101, ERR-17).
/// More letters could be a name.
ClassMethod IsShort(text As %String) As %Boolean
{
    Quit $MATCH(text, "[A-Za-z]{0,3}[_.:/-]?[0-9]{1,3}")
}

/// Whether a code holds one of the case's own numbers, or its five digits stand in one, whichever marks either is written with.
ClassMethod IsOwn(code As %String, case As Shutter.Store.Case) As %Boolean [ Private ]
{
    Set said = $ZCONVERT($ZSTRIP(code, "*E'A'N"), "U"), digits = $ZSTRIP(code, "*E'N"), own = 0
    For id = case.PatientId, case.PriorPatientId, case.EncounterId, case.PriorEncounterId {
        Set number = $ZCONVERT($ZSTRIP(id, "*E'A'N"), "U")
        If $LENGTH(number) > 2, said [ number Set own = 1
        If $LENGTH(digits) > 4, number [ digits Set own = 1
    }
    Quit own
}

/// Whether a case is a document's: one of a receiver with a document profile, or an MDM message.
ClassMethod IsDocument(case As Shutter.Store.Case) As %Boolean
{
    Quit (case.DocumentJSON '= "") || $MATCH(case.Event, "T[0-9]{2}")
}

/// The sentences of a cause group's card, [] for another kind. The arguments are for the tests.
ClassMethod GroupWords(group As Shutter.Store.Group, profile As %DynamicObject = "", now As %String = "") As %DynamicArray
{
    Set words = []
    If '$ISOBJECT(group) Quit words
    If group.Kind '= "cause" Quit words
    Set:now="" now = ##class(Shutter.Util.Time).NowUTCms()
    Set name = group.Receiver, count = ##class(Shutter.Store.Group).Counts(group).listed, one = (count = 1)
    Set label = $SELECT(group.Label '= "": group.Label, 1: $REPLACE(group.Cause, "_", " "))
    Do words.%Push(name _ " refused " _ count _ " message" _ $SELECT(one: "", 1: "s") _ $SELECT(group.RuleId = "": ", and no rule of the site's names the cause.", 1: " for one cause: " _ label _ "."))
    // Since when: only while the switch is new, and only on the problem's first group since it went on.
    Set started = $LISTGET($GET(^Shutter.Group("mark", "causes", "receiver", name)), 2)
    If (started '= "") && (##class(Shutter.Util.Time).MillisBetween(started, now) < (..#NEWDAYS * 86400000)) && ..FirstSince(group, started) {
        Do words.%Push("Refusals are counted since " _ ##class(Shutter.Util.AnswerIndex).Shown(started, now) _ ", when this was turned on. Earlier ones are in no group.")
    }
    If group.RuleId = "" Do ..UnreadWords(words, group, profile)
    Do ##class(Shutter.Util.PatientSeen).GroupWords(words, group, count)
    If group.Cause = "duplicate" Do words.%Push("Check there what became of " _ $SELECT(one: "it", 1: "them") _ " before anyone sends " _ $SELECT(one: "it", 1: "them") _ " again.")
    If group.Cause = "character" Do words.%Push("Each case shows where its message holds such a character and what went out.")
    Quit words
}

/// Whether a group is its problem's first since a time: it follows none, or one that was closed before.
ClassMethod FirstSince(group As Shutter.Store.Group, started As %String) As %Boolean [ Private ]
{
    Quit:group.PreviousId="" 1
    Set last = ##class(Shutter.Store.Group).%OpenId(group.PreviousId)
    Quit:'$ISOBJECT(last) 0
    Quit ##class(Shutter.Util.Time).MillisBetween(last.ClosedAt, started) >= 0
}

/// For refusals no rule fits: those whose words were never read, and what would have them read.
ClassMethod UnreadWords(words As %DynamicArray, group As Shutter.Store.Group, profile As %DynamicObject) [ Private ]
{
    Set unread = +$GET(^Shutter.Group("mark", "causes", "unread", group.%Id()))
    Quit:unread=0
    Set:'$ISOBJECT(profile) profile = ##class(Shutter.Store.SiteProfile).Current()
    Set mode = "off"
    Set iter = ..Receivers(profile).%GetIterator()
    While iter.%GetNext(.i, .r) { Set:r.name=group.Receiver mode = r.mode }
    Set lead = unread _ " of these refusals came on the receiver's own acknowledgement feed, "
    Do words.%Push(lead _ $SELECT(mode = "off": "and Shutter reads the words there only when the receiver's app_ack is measure or on.", 1: "and Shutter had not read the answer within " _ (..#WAITSECONDS \ 60) _ " minutes. Its words are in the engine's Message Viewer."))
}

/// The Doctor's lines for this part, {} for none: for each receiver its rules, its open refusals, those no rule names, and what keeps
/// a refusal from its cause. No read of a watched namespace, since the Doctor may run in the REST process.
ClassMethod Doctor(profile As %DynamicObject = "") As %DynamicObject
{
    Set:'$ISOBJECT(profile) profile = ##class(Shutter.Store.SiteProfile).Current()
    Set out = {}, lines = []
    Set iter = ..Receivers(profile).%GetIterator()
    While iter.%GetNext(.i, .r) {
        Set (open, none) = 0, line = {"receiver": (r.name)}
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT RuleId, OpenCount FROM Shutter_Store.ProblemGroup WHERE Kind = 'cause' AND State = 'open' AND Receiver = ?", r.name)
        While rs.%Next() { Set open = open + rs.%Get("OpenCount") Set:rs.%Get("RuleId")="" none = none + rs.%Get("OpenCount") }
        Set unplaced = 0, rules = r.rules.%Size(), id = ""
        For { Set id = $ORDER(^Shutter.Group("mark", "causes", "unplaced", r.name, id)) Quit:id=""  Set unplaced = unplaced + 1 }
        Do line.%Set("rules", rules, "number"), line.%Set("open", open, "number"), line.%Set("no_rule_fits", none, "number"), line.%Set("not_placed", unplaced, "number")
        Set line.notes = []
        If rules = 0 {
            Do line.notes.%Push("There is no rule yet, so every refusal goes to one group. Its codes show which rules to write.")
        } ElseIf (none > ..#MANY) && ((none * 2) > open) {
            Do line.notes.%Push("No rule fits " _ none _ " of " _ open _ " open refusals. The codes in their group show which rules to write.")
        }
        If unplaced Do line.notes.%Push("The delivery of " _ unplaced _ " refused message" _ $SELECT(unplaced = 1: "", 1: "s") _ " could not be found in the engine, so " _ $SELECT(unplaced = 1: "it is", 1: "they are") _ " in no group. The case is there, and Shutter looks again every minute for " _ ..#BACKDAYS _ " days.")
        If r.mode = "off", ..FedCases(r.name) Do line.notes.%Push("Refusals came on its acknowledgement feed. Their words are read only when app_ack is measure or on.")
        Do lines.%Push(line)
    }
    If lines.%Size() Set out.receivers = lines
    Set id = "", waiting = 0
    For { Set id = $ORDER(^Shutter.Group("mark", "causes", "wait", id)) Quit:id=""  Set waiting = waiting + 1 }
    If lines.%Size() Do out.%Set("waiting", waiting, "number")
    Quit out
}

/// Whether an open group of the receiver's has refusals whose words were on its feed and never read.
ClassMethod FedCases(name As %String) As %Boolean [ Private ]
{
    Set group = ##class(Shutter.Store.Group).Active("cause", name, "")
    Quit:'$ISOBJECT(group) 0
    Quit +$GET(^Shutter.Group("mark", "causes", "unread", group.%Id())) > 0
}

}
