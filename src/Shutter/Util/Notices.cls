/// Tells the site's own alert process that something waits (CONTRACTS 21.7): an approval that waits or is about to expire, a group
/// that opened or has grown, a receiver whose answers cannot be judged. Group Watch's part "notices" finds what is due by reading,
/// so no other part calls this class. Two routes: the item Shutter Notices of the watched production (Shutter.Intake.NoticeService)
/// asks DueFor and raises each as an alert there, which reaches whatever the site's alerts reach; or, where no alert can or does
/// appear, one email to the receiver's own addresses.
///
/// A notice names the receiver as the site profile does, case ids, group numbers, counts, times and the site's sign-in address:
/// never a patient, a message's text, or the receiver's words. At most one goes for each receiver and event in ten minutes, the
/// rest gathered into the next. A stop between the sending and its record can send one twice, never none.
///
/// Every method takes the time and the methods under "the engine's side" are the only ones that read a clock, the profile or
/// another namespace, so a test can stand in for them.
Class Shutter.Util.Notices [ Abstract ]
{

Parameter INBUILD = 1;

/// Its name in Group Watch; its marks are ^Shutter.Group("mark", PART).
Parameter PART = "notices";

/// The item that raises the alerts in a watched production.
Parameter ITEM = "Shutter Notices";

/// Seconds: between two notices about one receiver and event; before something open is told again; an alert may take to
/// appear before the email goes; Escalation Mail may take to answer; and what is over is kept.
Parameter GATHER = 600;

Parameter AGAIN = 86400;

Parameter ALERTWAIT = 300;

Parameter MAILWAIT = 900;

Parameter KEEP = 604800;

/// How many case ids or groups a notice names; the rest are counted.
Parameter NAMES = 10;

/// How long an approval waits where the Case Workflow item cannot be read: that setting's own default.
Parameter WAITDEFAULT = 86400;

/// Group Watch's part "notices". A status that is an error when somebody could not be told of something still open, so the
/// Incidents page says so.
ClassMethod Poll(now As %String = "") As %Status
{
    If now = "" Set now = ##class(Shutter.Util.Time).NowUTC()
    // Shadow mode stops notices where it stops every email: it is as good as off.
    If ..Suppressed() {
        Do ..Forget()
        Quit $$$OK
    }
    // Group Watch drops the part's node while the profile has it off, so none means it was just switched on.
    If '$DATA(^Shutter.Group("part", ..#PART)) Do ..Forget()
    Set profile = ..Profile(), on = ..On(profile), open = ..Open(profile, $LISTFIND(on, "cant_judge") > 0)
    Set events = ##class(Shutter.Util.GroupSettings).#EVENTS
    For i = 1:1:$LENGTH(events, ",") {
        Set event = $PIECE(events, ",", i), marked = $DATA(^Shutter.Group("mark", ..#PART, "on", event)) > 0
        If '$LISTFIND(on, event) {
            If marked Do ..Forget(event)
        } ElseIf 'marked {
            Do ..Note(event, open, now)
        }
    }
    Do ..Follow(open, profile, now)
    Do ..Find(on, open, profile, now)
    Do ..Clean(open, now)
    Quit ..Unsent(on, open)
}

/// What the item Shutter Notices raises in a namespace now: [{"key", "text"}]. It runs in a job of the watched production, with
/// $NAMESPACE switched to Shutter's, and writes nothing. key is this notice for good, a reset's new numbers included. An approval
/// decided since the poll is left out, and out of the text of the others it was gathered with.
ClassMethod DueFor(ns As %String) As %DynamicArray
{
    Set out = []
    Quit:..Suppressed() out
    Set profile = ..Profile(), on = ..On(profile)
    Quit:on="" out
    Set rs = ..Query("SELECT DISTINCT Number FROM Shutter_Store.Notice WHERE Namespace = ? AND State = 'due' AND Route = 'alert' ORDER BY Number", ns)
    While rs.%Next() { Set numbers($INCREMENT(numbers)) = rs.%Get("Number") }
    Quit:'$DATA(numbers) out
    Set open = ..Open(profile, 0)
    For i = 1:1:numbers {
        Do ..Rows(numbers(i), .rows)
        Continue:rows=0
        Continue:'$LISTFIND(on,rows(1).Event)
        Set all = ..Standing(.rows, open, .standing)
        Continue:standing=0
        Set text = $SELECT(all: rows(1).Text, 1: ..Compose(..Facts(.standing, open, profile, rows(1).DueAt)))
        Do out.%Push({"key": (numbers(i) _ "|" _ rows(1).DueAt), "text": (text)})
    }
    Quit out
}

/// Whether Escalation Mail may send a notice it was handed: notices are still on, nothing is held by shadow mode, and one of
/// its subjects is still open.
ClassMethod MayMail(number As %Integer) As %Boolean
{
    Quit:..Suppressed() 0
    Set profile = ..Profile(), on = ..On(profile)
    Do ..Rows(number, .rows)
    Quit:rows=0 0
    Quit:'$LISTFIND(on,rows(1).Event) 0
    Do ..Standing(.rows, ..Open(profile, 0), .standing)
    Quit standing > 0
}

/// Escalation Mail's answer about a notice: sent when problem is empty, else not sent, and why. Returns how many subjects it was
/// about. An answer that comes late still counts; what was told already stays so.
ClassMethod Mailed(number As %Integer, problem As %String = "", now As %String = "") As %Integer
{
    If now = "" Set now = ##class(Shutter.Util.Time).NowUTC()
    Set rs = ..Query("UPDATE Shutter_Store.Notice SET State = ?, SentAt = ?, Problem = ? WHERE Number = ? AND State IN ('due', 'mailing', 'not_sent')", $SELECT(problem = "": "mailed", 1: "not_sent"), $SELECT(problem = "": now, 1: ""), $EXTRACT(problem, 1, 500), number)
    Quit rs.%ROWCOUNT
}

/// The Doctor's lines for this part, {} for none: notices held back by shadow mode, and those of the last week that reached
/// nobody, by receiver, event and reason. No read of a watched namespace, since the Doctor may run in the REST process.
ClassMethod Doctor() As %DynamicObject
{
    Set out = {}
    Quit:..On(..Profile())="" out
    If ..Suppressed() Set out.held = "Shadow mode holds notices back, as it does every email"
    Set list = []
    Set rs = ..Query("SELECT TOP 20 %EXACT(Receiver) AS Who, Event, %EXACT(Problem) AS Why, COUNT(*) AS N, MAX(DueAt) AS LatestAt FROM Shutter_Store.Notice WHERE State = 'not_sent' AND DueAt > ? GROUP BY %EXACT(Receiver), %EXACT(Problem), Event ORDER BY LatestAt DESC", ##class(Shutter.Util.Time).FromNow(-..#KEEP))
    While rs.%Next() {
        Set line = {"receiver": (..Who(rs.%Get("Who"))), "event": ($ZCONVERT($ZSTRIP(rs.%Get("Event"), "<W"), "L")), "why": (rs.%Get("Why")), "last_at": ($ZSTRIP(rs.%Get("LatestAt"), "<W"))}
        Do line.%Set("count", +rs.%Get("N"), "number"), list.%Push(line)
    }
    If list.%Size() Set out."not_sent" = list
    Quit out
}

/// When an approval is about to expire, or "" for a wait with no end: so many hours before the end, or at half of a wait too
/// short for that.
ClassMethod ExpiringAt(since As %String, wait As %Integer, hours As %Integer) As %String
{
    Quit:(wait<=0)||(since="") ""
    Set before = hours * 3600
    Quit ..Plus(since, $SELECT(wait < (2 * before): wait \ 2, 1: wait - before))
}

// ---- one poll ----

/// The events the profile has on, as a list; "" when notices are off.
ClassMethod On(profile As %DynamicObject) As %List
{
    Set settings = ##class(Shutter.Util.GroupSettings).Notices(profile), out = ""
    Quit:'settings.enabled out
    Set it = settings.events.%GetIterator()
    While it.%GetNext(, .event) { Set out = out _ $LISTBUILD(event) }
    Quit out
}

/// What is open now: {"waiting": {case id: ...}, "groups": {group id: ...}, "unjudged": {receiver: ...} or null when it was not
/// read, "entries": {receiver: its profile entry}, "watched": {namespace: ""}, "problem"}.
ClassMethod Open(profile As %DynamicObject, judged As %Boolean) As %DynamicObject
{
    Set open = {"waiting": (..Waiting()), "groups": {}, "unjudged": null, "entries": {}, "watched": {}, "problem": ""}, json = "Shutter.Util.Json"
    Set it = ..OpenGroups().%GetIterator()
    While it.%GetNext(, .one) { Do open.groups.%Set(one.id, one) }
    Set wired = ..Onboarded()
    For i = 1:1:$LISTLENGTH(wired) { Do open.watched.%Set($ZCONVERT($LIST(wired, i), "U"), "") }
    If $ISOBJECT(profile.%Get("receivers")) {
        Set it = profile.receivers.%GetIterator()
        While it.%GetNext(, .one) {
            Continue:'$ISOBJECT(one)
            Do open.entries.%Set($CLASSMETHOD(json, "Str", one, "name"), one)
            // The onboarding's draft names it itself, a receiver watched for outages in its watch.
            Set watch = one.%Get("watch")
            For ns = $CLASSMETHOD(json, "Str", one, "namespace"), $SELECT($ISOBJECT(watch): $CLASSMETHOD(json, "Str", watch, "namespace"), 1: "") { If ns '= "" Do open.watched.%Set($ZCONVERT(ns, "U"), "") }
        }
    }
    If judged {
        Try {
            Set list = {}, it = ..CantJudge().%GetIterator()
            While it.%GetNext(, .one) { Do list.%Set(one.receiver, "") }
            Set open.unjudged = list
        } Catch ex {
            Set open.problem = "The receivers whose answers cannot be judged could not be read: " _ ex.DisplayString()
        }
    }
    Quit open
}

/// A namespace that Shutter watches, as the engine writes it, or "" for any other. A case's comes from the forwarder's request and can
/// be any words, and a group can have it from its cases: so none is repeated, switched to or counted apart.
ClassMethod Watched(ns As %String, open As %DynamicObject) As %String
{
    Set ns = $ZCONVERT(ns, "U")
    Quit $SELECT(open.watched.%IsDefined(ns): ns, 1: "")
}

/// Everything an event is about now: [{"subject", "id", "receiver", "namespace", "since", "count", "cause", "row"}], row the id of the
/// notice it had. receiver is empty for a case whose receiver the profile does not list, since that can be a caller's words at the
/// intake, and so is a namespace (Watched).
ClassMethod Subjects(event As %String, open As %DynamicObject) As %DynamicArray
{
    Set out = []
    If $EXTRACT(event, 1, 9) = "approval_" {
        Set it = open.waiting.%GetIterator()
        While it.%GetNext(.id, .one) {
            Do out.%Push({"subject": ("case:" _ id), "id": (id), "receiver": ($SELECT(open.entries.%IsDefined(one.receiver): one.receiver, 1: "")), "namespace": (..Watched(one.namespace, open)), "since": (one.since), "count": 0, "cause": ""})
        }
    } ElseIf event = "cant_judge" {
        Set it = $SELECT($ISOBJECT(open.unjudged): open.unjudged, 1: {}).%GetIterator()
        While it.%GetNext(.name, .one) {
            Set entry = open.entries.%Get(name), watch = $SELECT($ISOBJECT(entry): entry.%Get("watch"), 1: "")
            Do out.%Push({"subject": ("receiver:" _ name), "id": "", "receiver": (name), "namespace": (..Watched($SELECT($ISOBJECT(watch): ##class(Shutter.Util.Json).Str(watch, "namespace"), 1: ""), open)), "since": "", "count": 0, "cause": ""})
        }
    } Else {
        Set it = open.groups.%GetIterator()
        While it.%GetNext(.id, .one) {
            If one.kind = event Do out.%Push({"subject": ("group:" _ id), "id": (id), "receiver": (one.receiver), "namespace": (..Watched(one.namespace, open)), "since": "", "count": (one.count), "cause": (one.cause)})
        }
    }
    // Their rows, read together: IRIS chooses a plan while the table is small, and then each look-up of one reads all of it.
    Set rs = ..Query("SELECT ID, %EXACT(Subject) AS Subject FROM Shutter_Store.Notice WHERE Event = ?", event)
    While rs.%Next() { Set had(rs.%Get("Subject")) = rs.%Get("ID") }
    Set it = out.%GetIterator()
    While it.%GetNext(, .one) { Set one.row = $GET(had(one.subject)) }
    Quit out
}

/// The first poll with an event on: what is open is noted and told to nobody, except an approval that waits.
ClassMethod Note(event As %String, open As %DynamicObject, now As %String)
{
    If $EXTRACT(event, 1, 9) '= "approval_" {
        Set it = ..Subjects(event, open).%GetIterator()
        While it.%GetNext(, .one) {
            Set row = ..Row(event, one, now)
            Set row.State = "noted", row.Route = "", row.Number = "", row.Text = ""
            $$$ThrowOnError(row.%Save())
        }
    }
    Set ^Shutter.Group("mark", ..#PART, "on", event) = now
}

/// Switched off, for one event or for all: what nobody was told yet is dropped, and the next poll with it on starts afresh.
ClassMethod Forget(event As %String = "")
{
    If event = "" { Kill ^Shutter.Group("mark", ..#PART, "on") } Else { Kill ^Shutter.Group("mark", ..#PART, "on", event) }
    Set rs = ..Query("SELECT ID, Event FROM Shutter_Store.Notice WHERE State IN ('due', 'mailing')")
    While rs.%Next() { If (event = "") || (rs.%Get("Event") = event) Set ids($INCREMENT(ids)) = rs.%Get("ID") }
    For i = 1:1:$GET(ids) {
        Set rows = 1, rows(1) = ##class(Shutter.Store.Notice).%OpenId(ids(i))
        If $ISOBJECT(rows(1)) Do ..Withdraw(.rows)
    }
}

/// The notices nobody was told yet: raised by now, over by now, or due by the other route. One that had no address goes once the
/// profile has one.
ClassMethod Follow(open As %DynamicObject, profile As %DynamicObject, now As %String)
{
    Set rs = ..Query("SELECT DISTINCT Number FROM Shutter_Store.Notice WHERE State IN ('due', 'mailing') OR (State = 'not_sent' AND Route = 'none') ORDER BY Number")
    While rs.%Next() { Set numbers($INCREMENT(numbers)) = rs.%Get("Number") }
    For i = 1:1:$GET(numbers) {
        Do ..Rows(numbers(i), .rows)
        Continue:rows=0
        Set first = rows(1), alert = (first.State = "due") && (first.Route = "alert")
        If alert {
            // Before anything else: what was raised was told, even if it is over since.
            Kill times
            Do ..Raised(first.Namespace, first.DueAt, .times)
            Set at = $GET(times(numbers(i)))
            If (at '= "") && (##class(Shutter.Util.Time).MillisBetween(first.DueAt, at) >= 0) {
                Do ..Set(.rows, "raised", at)
                Do ..Last(first, at)
                Continue
            }
        }
        Set all = ..Standing(.rows, open, .standing)
        If standing = 0 {
            Do ..Withdraw(.rows)
            Continue
        }
        If first.State = "mailing" {
            If '..Within(first.SentAt, now, ..#MAILWAIT) Do ..Set(.rows, "not_sent", "", "Escalation Mail did not answer for " _ (..#MAILWAIT \ 60) _ " minutes: see that the item is on and what its log says")
            Continue
        }
        If alert && ..Within(first.DueAt, now, ..#ALERTWAIT) Continue
        If 'all {
            For j = 1:1:rows { If '..Stands(rows(j), open) $$$ThrowOnError(##class(Shutter.Store.Notice).%DeleteId(rows(j).%Id())) }
            Kill rows
            Merge rows = standing
        }
        If 'all || (first.State = "not_sent") {
            Set text = ..Compose(..Facts(.rows, open, profile, now))
            For j = 1:1:rows { Set rows(j).Text = text }
        }
        Do ..Email(.rows, $SELECT(alert: "there was no alert in " _ first.Namespace _ " for " _ (..#ALERTWAIT \ 60) _ " minutes", 1: ""), profile, open, now)
    }
}

/// What is due now, gathered: one notice for each event, receiver and namespace, unless one went in the last ten minutes. The rest
/// is found again at the next poll, since nothing is written for it.
ClassMethod Find(on As %List, open As %DynamicObject, profile As %DynamicObject, now As %String)
{
    Set wait = ..WaitSeconds(), hours = ##class(Shutter.Util.GroupSettings).Notices(profile).expiringHours
    For i = 1:1:$LISTLENGTH(on) {
        Set event = $LIST(on, i)
        Kill due
        Set it = ..Subjects(event, open).%GetIterator()
        While it.%GetNext(, .one) {
            Continue:'..IsDue(event,one,now,wait,hours)
            Set key = one.receiver _ "|" _ one.namespace, due(key, $INCREMENT(due(key))) = one
        }
        Set key = ""
        For {
            Set key = $ORDER(due(key)) Quit:key=""
            Continue:..Within($GET(^Shutter.Group("mark",..#PART,"last",event,key)),now,..#GATHER)
            Kill batch
            Merge batch = due(key)
            Do ..Make(event, .batch, open, profile, now)
        }
    }
}

/// Whether one subject of an event is due: an approval once for each wait, a group when it is new and a day on if it has grown, a
/// receiver that cannot be judged once a day.
ClassMethod IsDue(event As %String, one As %DynamicObject, now As %String, wait As %Integer, hours As %Integer) As %Boolean
{
    Set row = $SELECT(one.row = "": "", 1: ##class(Shutter.Store.Notice).%OpenId(one.row))
    If $EXTRACT(event, 1, 9) = "approval_" {
        If $ISOBJECT(row) && (row.Since = one.since) Quit 0
        If event = "approval_waiting" Quit 1
        Set at = ..ExpiringAt(one.since, wait, hours)
        // Past its end the workflow's own alarm acts.
        Quit (at '= "") && '(at ] now) && (..Plus(one.since, wait) ] now)
    }
    If '$ISOBJECT(row) Quit 1
    If (row.State = "due") || (row.State = "mailing") Quit 0
    If ..Within($SELECT(row.SentAt '= "": row.SentAt, 1: row.DueAt), now, ..#AGAIN) Quit 0
    Quit (event = "cant_judge") || (one.count > row.CountThen)
}

/// One notice for the subjects gathered: its rows, in one transaction, and the email at once where no alert can reach anybody.
ClassMethod Make(event As %String, ByRef batch, open As %DynamicObject, profile As %DynamicObject, now As %String)
{
    Set number = $INCREMENT(^Shutter.Group("mark", ..#PART, "number")), route = ..Route(batch(1).namespace, .why)
    For i = 1:1:batch {
        Set rows(i) = ..Row(event, batch(i), now, .told), was(i) = told
        Set rows(i).State = "due", rows(i).Route = route, rows(i).Number = number
    }
    Set rows = batch, text = ..Compose(..Facts(.rows, open, profile, now, .was)), entry = $TLEVEL
    TSTART
    Try {
        For i = 1:1:rows { Set rows(i).Text = text $$$ThrowOnError(rows(i).%Save()) }
        TCOMMIT
    } Catch ex {
        TROLLBACK:$TLEVEL>entry 1
        Throw ex
    }
    Do ..Last(rows(1), now)
    If route = "mail" Do ..Email(.rows, why, profile, open, now)
}

/// The email for a notice whose alert cannot go or did not: handed to Escalation Mail, which answers through Mailed; or not sent,
/// and why. The route is written first, so a stop right after the hand-over sends it again rather than never.
ClassMethod Email(ByRef rows, why As %String, profile As %DynamicObject, open As %DynamicObject, now As %String)
{
    Set first = rows(1), to = ..Address(first.Receiver, open, profile, .problem)
    If problem '= "" {
        Do ..Set(.rows, "not_sent", "", problem, "none")
        Quit
    }
    Do ..Set(.rows, "due", "", "", "mail")
    Set nl = $CHAR(13, 10), body = first.Text _ nl _ $SELECT(why '= "": nl _ "This came by email because " _ why _ "." _ nl, 1: "")
    Set sc = ..Post(first.Number, to, ..Subject(first.Event, first.Receiver), body)
    If $$$ISERR(sc) {
        Set problem = "It could not be handed to Escalation Mail: " _ $SYSTEM.Status.GetErrorText(sc)
        // Tried again at each poll for as long as an answer would be waited for.
        Do ..Set(.rows, $SELECT(..Within(first.DueAt, now, ..#MAILWAIT): "due", 1: "not_sent"), "", problem, "mail")
        Quit
    }
    // Escalation Mail may have answered already: only what still reads due moves.
    Do ..Query("UPDATE Shutter_Store.Notice SET State = 'mailing', SentAt = ? WHERE Number = ? AND State = 'due'", now, first.Number)
    Do ..Last(first, now)
}

/// The receiver's own addresses, as mail.to in its profile entry, by commas; or "" and why there is none to use.
ClassMethod Address(receiver As %String, open As %DynamicObject, profile As %DynamicObject, Output problem As %String) As %String
{
    Set problem = "", to = "", entry = $SELECT(receiver = "": "", 1: open.entries.%Get(receiver))
    If '$ISOBJECT(entry) Set problem = "There is no address: the site profile does not list the receiver" Quit ""
    Set mail = entry.%Get("mail"), list = $SELECT($ISOBJECT(mail): mail.%Get("to"), 1: "")
    If $ISOBJECT(list) {
        Set it = list.%GetIterator()
        While it.%GetNext(, .one) { Set to = to _ $SELECT(to = "": "", 1: ",") _ one }
    }
    If to = "" Set problem = "There is no address: the receiver has no mail.to in the site profile" Quit ""
    Set mail = profile.%Get("mail"), domains = $SELECT($ISOBJECT(mail): ##class(Shutter.Util.Mail).Domains(mail.%Get("allowed_domains")), 1: "")
    Set refused = ##class(Shutter.Util.Mail).AddressesProblem(to, domains)
    If refused '= "" Set problem = "An address in the receiver's mail.to cannot be used: " _ $PIECE(refused, ": ", $LENGTH(refused, ": ")) Quit ""
    Quit to
}

/// What is over and a week old goes, once an hour. A group still open keeps its row, or it would be told as new.
ClassMethod Clean(open As %DynamicObject, now As %String)
{
    Quit:..Within($GET(^Shutter.Group("mark",..#PART,"cleaned")),now,3600)
    Set ^Shutter.Group("mark", ..#PART, "cleaned") = now
    Set rs = ..Query("SELECT ID FROM Shutter_Store.Notice WHERE DueAt < ? AND State NOT IN ('due', 'mailing')", ..Plus(now, -..#KEEP))
    While rs.%Next() { Set ids($INCREMENT(ids)) = rs.%Get("ID") }
    For i = 1:1:$GET(ids) {
        Set row = ##class(Shutter.Store.Notice).%OpenId(ids(i))
        If $ISOBJECT(row) && '..Stands(row, open) Do ##class(Shutter.Store.Notice).%DeleteId(ids(i))
    }
}

/// An error that says who could not be told of what is still open, and why; OK when there is nothing to say.
ClassMethod Unsent(on As %List, open As %DynamicObject) As %Status
{
    Set rs = ..Query("SELECT ID FROM Shutter_Store.Notice WHERE State = 'not_sent' ORDER BY ID"), said = "", lines = 0
    While rs.%Next() {
        Set row = ##class(Shutter.Store.Notice).%OpenId(rs.%Get("ID"))
        Continue:'$ISOBJECT(row)
        Continue:'$LISTFIND(on,row.Event)||'..Stands(row,open)
        Set line = ..Who(row.Receiver) _ ": " _ row.Problem
        If '$DATA(seen(line)) Set seen(line) = "", lines = lines + 1 Set:lines<=3 said = said _ $SELECT(said = "": "", 1: ". ") _ line
    }
    If lines > 3 Set said = said _ ". And " _ (lines - 3) _ " more, in the Doctor"
    If said '= "" Set said = "Nobody could be told of something that waits. " _ said
    If open.problem '= "" Set said = said _ $SELECT(said = "": "", 1: ". ") _ open.problem
    Quit $SELECT(said = "": $$$OK, 1: $$$ERROR($$$GeneralError, said))
}

// ---- rows ----

/// The rows of one notice that nobody was told yet, into rows(1..rows).
ClassMethod Rows(number As %Integer, Output rows)
{
    Kill rows
    Set rows = 0, rs = ..Query("SELECT ID FROM Shutter_Store.Notice WHERE Number = ? AND State IN ('due', 'mailing', 'not_sent') ORDER BY ID", number)
    While rs.%Next() {
        Set row = ##class(Shutter.Store.Notice).%OpenId(rs.%Get("ID"))
        If $ISOBJECT(row) Set rows = rows + 1, rows(rows) = row
    }
}

/// The row of an event and subject, new or the one there is, with what it is about now. Not saved. told is the count the site was
/// last told, 0 when it never was.
ClassMethod Row(event As %String, one As %DynamicObject, now As %String, Output told As %Integer) As Shutter.Store.Notice
{
    Set row = $SELECT(one.row = "": "", 1: ##class(Shutter.Store.Notice).%OpenId(one.row)), told = 0
    If '$ISOBJECT(row) {
        Set row = ##class(Shutter.Store.Notice).%New(), row.Event = event, row.Subject = one.subject
    } ElseIf (row.State = "raised") || (row.State = "mailed") {
        Set told = +row.CountThen
    }
    Set row.Receiver = one.receiver, row.Namespace = one.namespace, row.Since = one.since, row.CountThen = one.count
    Set row.DueAt = now, row.SentAt = "", row.Problem = ""
    Quit row
}

/// Whether what a row is about is still so: the same wait for an approval, an open group, a receiver that cannot be judged. One that
/// was not read counts as so.
ClassMethod Stands(row As Shutter.Store.Notice, open As %DynamicObject) As %Boolean
{
    Set kind = $PIECE(row.Subject, ":", 1), id = $PIECE(row.Subject, ":", 2, *)
    If kind = "case" Set one = open.waiting.%Get(id) Quit $SELECT($ISOBJECT(one): one.since = row.Since, 1: 0)
    If kind = "group" Quit $ISOBJECT(open.groups.%Get(id))
    Quit $SELECT($ISOBJECT(open.unjudged): open.unjudged.%IsDefined(id), 1: 1)
}

/// Those of the rows that still stand, into standing(1..standing); 1 when all do.
ClassMethod Standing(ByRef rows, open As %DynamicObject, Output standing) As %Boolean
{
    Kill standing
    Set standing = 0
    For i = 1:1:rows { If ..Stands(rows(i), open) Set standing = standing + 1, standing(standing) = rows(i) }
    Quit standing = rows
}

ClassMethod Set(ByRef rows, state As %String, sentAt As %String, problem As %String = "", route As %String = "")
{
    For i = 1:1:rows {
        Set rows(i).State = state, rows(i).SentAt = sentAt, rows(i).Problem = $EXTRACT(problem, 1, 500)
        If route '= "" Set rows(i).Route = route
        $$$ThrowOnError(rows(i).%Save())
    }
}

/// A notice nobody was told and nobody needs: its rows go, and it holds back no other. One already handed to the mail may
/// have gone, so that one still counts.
ClassMethod Withdraw(ByRef rows)
{
    If rows(1).State '= "mailing" Kill ^Shutter.Group("mark", ..#PART, "last", rows(1).Event, rows(1).Receiver _ "|" _ rows(1).Namespace)
    For i = 1:1:rows { $$$ThrowOnError(##class(Shutter.Store.Notice).%DeleteId(rows(i).%Id())) }
}

/// When the last notice about this event, receiver and namespace went.
ClassMethod Last(row As Shutter.Store.Notice, at As %String)
{
    Set ^Shutter.Group("mark", ..#PART, "last", row.Event, row.Receiver _ "|" _ row.Namespace) = at
}

ClassMethod Query(sql As %String, args...) As %SQL.StatementResult
{
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, sql, args...)
    If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The notices could not be read or written: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message))
    Quit rs
}

// ---- time ----

/// Whether a time is less than so many seconds ago. Not for none, nor for one ahead of now, so a clock set back holds nothing up.
ClassMethod Within(at As %String, now As %String, seconds As %Integer) As %Boolean
{
    Quit:at="" 0
    Set gap = ##class(Shutter.Util.Time).SecondsBetween($PIECE(at, "."), now)
    Quit (gap '= "") && (gap >= 0) && (gap < seconds)
}

/// A UTC time moved by seconds, to the second.
ClassMethod Plus(iso As %String, seconds As %Integer) As %String
{
    Quit $PIECE(##class(Shutter.Util.Time).PlusMillis($PIECE($PIECE(iso, "Z"), ".") _ "Z", seconds * 1000), ".") _ "Z"
}

/// A UTC time in the site's zone: "at 16:40", with the day when it is not today's.
ClassMethod When(utc As %String, zone As %String, now As %String) As %String
{
    Quit:utc="" ""
    If zone = "" Set zone = "UTC"
    Set there = ##class(Shutter.Util.CaseReminder).LocalTime(utc, zone)
    Quit:there="" ""
    Set words = "at " _ $EXTRACT(there, 12, 16) _ $SELECT(zone = "UTC": " UTC", 1: "")
    If $EXTRACT(##class(Shutter.Util.CaseReminder).LocalTime(now, zone), 1, 10) = $EXTRACT(there, 1, 10) Quit words
    Quit "on " _ $PIECE($ZDATE($ZDATEH($EXTRACT(there, 1, 10), 3), 2), " ", 1, 2) _ " " _ words
}

// ---- words ----

/// What a notice's text is made of, for Compose. was(i), when given, is each group's count when it was last told.
ClassMethod Facts(ByRef rows, open As %DynamicObject, profile As %DynamicObject, now As %String, ByRef was) As %DynamicObject
{
    Set settings = ##class(Shutter.Util.CaseReminder).Settings(profile), first = rows(1), ends = "", wait = ..WaitSeconds()
    Set facts = {"event": (first.Event), "receiver": (first.Receiver), "number": (first.Number), "now": (now), "zone": (settings.zone), "url": (settings."sign_in_url"), "subjects": []}
    For i = 1:1:rows {
        Set id = $PIECE(rows(i).Subject, ":", 2, *), group = $SELECT($PIECE(rows(i).Subject, ":") = "group": open.groups.%Get(id), 1: "")
        Do facts.subjects.%Push({"id": ($SELECT($PIECE(rows(i).Subject, ":") = "receiver": "", 1: id)), "count": ($SELECT($ISOBJECT(group): group.count, 1: 0)), "was": (+$GET(was(i))), "cause": ($SELECT($ISOBJECT(group): group.cause, 1: ""))})
        If (rows(i).Since '= "") && (wait > 0) Set end = ..Plus(rows(i).Since, wait) If (ends = "") || (ends ] end) Set ends = end
    }
    Set facts.endsAt = ends
    Quit facts
}

/// The text of a notice, one line of at most 1,000 characters: {"event", "receiver", "subjects": [{"id", "count", "was", "cause"}], "endsAt",
/// "now", "zone", "url", "number"}. What is missing is left out, never made up.
ClassMethod Compose(facts As %DynamicObject) As %String
{
    Set json = "Shutter.Util.Json", event = $CLASSMETHOD(json, "Str", facts, "event"), who = ..Who($CLASSMETHOD(json, "Str", facts, "receiver"))
    Set n = 0, ids = "", count = 0, was = 0, cause = "", list = facts.%Get("subjects")
    If $ISOBJECT(list) {
        Set it = list.%GetIterator()
        While it.%GetNext(, .one) {
            Set n = n + 1, id = $CLASSMETHOD(json, "Str", one, "id"), count = count + one.%Get("count"), was = was + one.%Get("was"), cause = $CLASSMETHOD(json, "Str", one, "cause")
            If (id '= "") && (n <= ..#NAMES) Set ids = ids _ $SELECT(ids = "": "", 1: ", ") _ id
        }
    }
    If (ids '= "") && (n > ..#NAMES) Set ids = ids _ ", and " _ (n - ..#NAMES) _ " more"
    Set when = ..When($CLASSMETHOD(json, "Str", facts, "endsAt"), $CLASSMETHOD(json, "Str", facts, "zone"), $CLASSMETHOD(json, "Str", facts, "now"))
    Set messages = count _ $SELECT(count = 1: " message", 1: " messages"), have = $SELECT(count = 1: "has", 1: "have"), then = $SELECT(was > 0: " (" _ was _ " when last told)", 1: "")
    Set see = $SELECT(ids = "": "", 1: " See group" _ $SELECT(n = 1: " ", 1: "s ") _ ids _ " on the Incidents page.")
    If event = "approval_waiting" {
        Set text = ": " _ $SELECT(n = 1: "1 case for " _ who _ " waits", 1: n _ " cases for " _ who _ " wait") _ " for an approval."
        If when '= "" Set text = text _ $SELECT(n = 1: " It expires ", 1: " The first expires ") _ when _ "."
        If ids '= "" Set text = text _ " " _ ids _ "."
    } ElseIf event = "approval_expiring" {
        Set text = ": " _ $SELECT(n = 1: "1 approval for " _ who _ " expires " _ $SELECT(when = "": "soon", 1: when), 1: n _ " approvals for " _ who _ " expire soon" _ $SELECT(when = "": "", 1: ", the first " _ when)) _ ". After that nothing is sent until a person acts."
        If ids '= "" Set text = text _ " " _ ids _ "."
    } ElseIf event = "no_case" {
        Set text = ": " _ count _ " failed " _ $PIECE(messages, " ", 2) _ " for " _ who _ " " _ have _ " no case" _ then _ "." _ see
    } ElseIf event = "no_answer" {
        Set text = ": " _ messages _ " that " _ who _ " accepted " _ have _ " no answer from its application" _ then _ "." _ see
    } ElseIf event = "cause" {
        Set text = ": " _ who _ " refused " _ messages _ $SELECT(n > 1: ", in " _ n _ " groups by cause", cause = "": " that no rule of the site profile explains", 1: " for one cause: " _ ..CauseWords(cause)) _ then _ "." _ see
    } ElseIf event = "cant_judge" {
        Set text = " cannot tell whether " _ who _ " answers what it accepts, so it says nothing of missing answers there. The Incidents page says why."
    } Else {
        Set text = ": something waits for a person."
    }
    Set number = $CLASSMETHOD(json, "Str", facts, "number"), url = $CLASSMETHOD(json, "Str", facts, "url"), tail = $SELECT(number = "": "", 1: " (notice " _ number _ ")")
    If (url '= "") && ($LENGTH(text _ url _ tail) < 980) Set text = text _ " Sign in: " _ url
    Quit ##class(Shutter.Util.Mail).HeaderValue("Shutter" _ text _ tail)
}

/// A cause of the profile's rules in Shutter's own words: the site's label and the receiver's words stay on the page.
ClassMethod CauseWords(cause As %String) As %String
{
    Quit $CASE(cause, "unknown_code": "a code it does not know", "patient_not_found": "a patient it does not have", "demographics_mismatch": "patient details that do not match its own", "merge_failed": "a merge it could not make", "duplicate": "a message it already has", "character": "a character it cannot read", : "one the site's rules name")
}

/// The receiver's name on one line, or words for one the profile does not list.
ClassMethod Who(receiver As %String) As %String
{
    Set name = $ZSTRIP(##class(Shutter.Util.Mail).HeaderValue(receiver), "<>W")
    Quit $SELECT(name = "": "a receiver the site profile does not list", 1: name)
}

ClassMethod Subject(event As %String, receiver As %String) As %String
{
    Quit "Shutter: " _ ..Who(receiver) _ ", " _ $CASE(event, "approval_waiting": "an approval waits", "approval_expiring": "an approval is about to expire", "no_case": "failures with no case", "no_answer": "no answer from its application", "cause": "refusals with one cause", "cant_judge": "its answers cannot be judged", : "something waits")
}

// ---- the engine's side ----

ClassMethod Profile() As %DynamicObject
{
    Quit ##class(Shutter.Store.SiteProfile).Current()
}

ClassMethod Suppressed() As %Boolean
{
    Quit ##class(Shutter.Util.RecoveryControl).MailSuppressed()
}

/// How long an approval waits, in seconds; 0 for ever.
ClassMethod WaitSeconds() As %Integer
{
    Set wait = ""
    Try {
        Set wait = ##class(Ens.Director).GetItemSettingValue("Case Workflow", "Host", "ApprovalWaitSeconds", .sc)
        If $$$ISERR(sc) Set wait = ""
    } Catch ex {
        Set wait = ""
    }
    Quit $SELECT(wait = "": ..#WAITDEFAULT, 1: +wait)
}

/// The cases that wait for an approval: {case id: {"receiver", "namespace", "since"}}. since is when this wait began: a case can wait
/// more than once.
ClassMethod Waiting() As %DynamicObject
{
    Set out = {}
    Set rs = ..Query("SELECT c.CaseId AS CaseId, c.Receiver AS Receiver, c.SourceNamespace AS Ns, (SELECT MAX(%EXACT(e.""At"")) FROM Shutter_Store.CaseEvent e WHERE e.""Case"" = c.ID AND e.Kind = 'state' AND e.ToState = 'awaiting_approval') AS Since FROM Shutter_Store.""Case"" c WHERE c.State = 'awaiting_approval'")
    While rs.%Next() { Do out.%Set(rs.%Get("CaseId"), {"receiver": (rs.%Get("Receiver")), "namespace": (rs.%Get("Ns")), "since": (rs.%Get("Since"))}) }
    Quit out
}

/// The open groups: [{"id", "kind", "receiver", "namespace", "cause", "count"}].
ClassMethod OpenGroups() As %DynamicArray
{
    Set out = [], rs = ..Query("SELECT ID, Kind, Receiver, Namespace, Cause, OpenCount, Overflow FROM Shutter_Store.ProblemGroup WHERE State = 'open' ORDER BY ID")
    While rs.%Next() { Do out.%Push({"id": (rs.%Get("ID")), "kind": (rs.%Get("Kind")), "receiver": (rs.%Get("Receiver")), "namespace": (rs.%Get("Namespace")), "cause": (rs.%Get("Cause")), "count": (rs.%Get("OpenCount") + rs.%Get("Overflow"))}) }
    Quit out
}

/// [{"receiver", "why"}]; why is not repeated in a notice.
ClassMethod CantJudge() As %DynamicArray
{
    Quit ##class(Shutter.Util.AnswerIndex).CantJudge()
}

/// The namespaces the onboarding wired, as a list.
ClassMethod Onboarded() As %List
{
    Set out = "", ns = ""
    For { Set ns = $ORDER(^Shutter.Config("onboard", ns)) Quit:ns=""  Set out = out _ $LISTBUILD(ns) }
    Quit out
}

/// Which way a notice for a namespace goes: alert when its production has the item Shutter Notices on, and an Ens.Alert that
/// reaches somebody (the site's own, or Shutter's alert intake with a PassTo that is on); else mail, with why. A production that
/// does not run raises nothing, so its notices go by email once the wait is over.
ClassMethod Route(ns As %String, Output why As %String) As %String
{
    Set why = "", item = ..#ITEM
    If ns = "" Set why = "no watched namespace is known for it" Quit "mail"
    New $NAMESPACE
    Try {
        Set $NAMESPACE = ns
        Set production = ##class(Ens.Director).GetActiveProductionName(), class = ""
        If '##class(Ens.Director).IsItemEnabled(item, .sc) Set why = ns _ " has no item " _ item _ " that is on" Quit
        If '##class(Ens.Director).IsItemEnabled("Ens.Alert", .sc) Set why = "the production of " _ ns _ " has no Ens.Alert that is on" Quit
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ClassName FROM Ens_Config.Item WHERE Production = ? AND Name = 'Ens.Alert' ORDER BY Enabled DESC", production)
        If rs.%Next() Set class = rs.%Get("ClassName")
        Quit:class'="Shutter.Intake.AlertProcess"
        Set to = ##class(Ens.Director).GetItemSettingValue("Ens.Alert", "Host", "PassTo", .sc)
        If (to = "") || '##class(Ens.Director).IsItemEnabled(to, .sc) Set why = "the Ens.Alert of " _ ns _ " passes its alerts to nobody"
    } Catch ex {
        Set why = "the production of " _ ns _ " could not be read"
    }
    Quit $SELECT(why = "": "alert", 1: "mail")
}

/// When each notice was raised in a namespace, times(number), from the headers of the item's alerts since a time.
ClassMethod Raised(ns As %String, from As %String, ByRef times As %String)
{
    Set item = ..#ITEM, after = $TRANSLATE($PIECE(from, "Z"), "T", " ")
    New $NAMESPACE
    Try {
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT h.TimeCreated AS Raised, a.AlertText AS Said FROM Ens.MessageHeader h JOIN Ens.AlertRequest a ON a.ID = h.MessageBodyId WHERE h.SourceConfigName = ? AND h.TargetConfigName = 'Ens.Alert' AND h.MessageBodyClassName = 'Ens.AlertRequest' AND h.TimeCreated >= ? ORDER BY h.ID", item, after)
        While rs.%Next() {
            Set said = rs.%Get("Said"), number = +$PIECE(said, "(notice ", $LENGTH(said, "(notice "))
            If (number > 0) && '$DATA(times(number)) Set times(number) = $TRANSLATE(rs.%Get("Raised"), " ", "T") _ "Z"
        }
    } Catch ex {
        // Not seen is not raised: the email goes once the wait is over.
    }
}

/// Hands one email to Escalation Mail.
ClassMethod Post(number As %Integer, to As %String, subject As %String, body As %String) As %Status
{
    Set message = ##class(Shutter.Msg.NoticeSend).%New()
    Set message.Notice = number, message.ToAddr = to, message.Subject = subject, message.Body = body
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    Quit:$$$ISERR(sc) sc
    If '$ISOBJECT($GET(service)) Quit $$$ERROR($$$GeneralError, "The item Shutter API is not running")
    Set service.Target = "Escalation Mail", service.Async = 1
    Quit service.ProcessInput(message)
}

}
