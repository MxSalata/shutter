/// What was sent to a receiver whose application answers on a feed of its own, and what it answered (CONTRACTS 21.6). The engine
/// calls such a message completed when the receiver has taken it; whether its application filed it, only the later answer says.
/// Group Watch calls Poll every ten seconds while a receiver's app_ack is measure or on. For each such receiver it
///   1. walks the headers sent to its item and keeps a row for each message (Shutter.Store.SentMessage);
///   2. brings the rows up to date with the engine: completed, failed, sent again, purged;
///   3. reads the feed, never past what the walk has read, and matches each answer by its MSA-2 and nothing else;
///   4. judges, in mode on: a message past its limit joins the receiver's no_answer group, and a refusal that no case took up
///      its no_case group.
/// Both walks go by header id, and the messages and the answers are in one table, so an answer is always read after the message
/// it answers, whatever a clock says. A walk stops at the first header younger than LAG, as the index's own does.
/// The watched namespace is read only: no lock and no write there, a message's MSH-9 and MSH-10 or an answer's MSA-1 and MSA-2 and
/// nothing else of either. While the namespace is switched only the engine's own classes are used.
/// Nothing is judged, and it is said, when the reading cannot be trusted: too few answers matched yet, too many that fit no
/// message, a walk that is behind, a clock that jumped, more messages than it follows, a namespace it cannot read.
/// Its marks are in ^Shutter.Group("mark", "answers"): "receiver", name; "feed", namespace, item; "clock" and "hold"; "turn"; and
/// "off", for a receiver that is no longer followed and still has rows. A row never holds a patient identifier or the receiver's words.
Class Shutter.Util.AnswerIndex [ Abstract ]
{

Parameter INBUILD = 1;

/// Seconds a header must have been there before a walk passes it: one with a lower id may still be being written.
Parameter LAG = 5;

/// Headers a batch, and batches a poll for each receiver and each feed.
Parameter BATCH = 200;

/// Header ids a batch of answers spans at most: few of a busy namespace's are answers, and each query is to stay short.
Parameter SPAN = 100000;

Parameter BATCHES = 5;

/// Seconds a poll takes at most, but for the batch it is in.
Parameter BUDGET = 5;

/// The oldest queued rows compared with the engine in a poll, and the headers a poll reads of those the engine touched.
Parameter QUEUED = 1000;

/// Messages put in a group in a poll.
Parameter JUDGED = 500;

/// Rows dropped in a poll, so that no one delete is large.
Parameter PURGE = 5000;

/// The most rows of one receiver.
Parameter MAXROWS = 500000;

/// Answers it takes before anything is judged, and the most of a day's answers, in percent, that may fit no message.
Parameter NEEDED = 20;

Parameter MISFITS = 10;

/// How long a refusal waits for its case.
Parameter CASESECONDS = 600;

/// How far the machine's clock may move against IRIS's own running seconds between two polls.
Parameter JUMPSECONDS = 60;

/// Days that answered and unanswered rows are kept.
Parameter KEEPDAYS = 7;

Parameter KEEPSILENTDAYS = 8;

/// How often the event log is read for second answers, and the feed's settings.
Parameter EVERYSECONDS = 600;

/// A run that the engine completed began at most this long before, near enough: an earlier answer is to an earlier run.
Parameter RUNSECONDS = 10;

/// The figures of a receiver with more rows than this are counted once in KEEPSECONDS at most, however many pages ask (Figures).
Parameter KEEPOVER = 20000;

Parameter KEEPSECONDS = 60;

/// The most other answers a no_answer group's card counts.
Parameter OTHERS = 1000;

/// Group Watch's part "answers". The arguments are for the tests: a profile, the time (UTC, with milliseconds), IRIS's running
/// seconds and how many batches a walk may take.
ClassMethod Poll(profile As %DynamicObject = "", now As %String = "", running As %Numeric = "", batches As %Integer = {..#BATCHES}) As %Status
{
    Set begun = $ZHOROLOG, all = $$$OK
    Set:now="" now = ##class(Shutter.Util.Time).NowUTCms()
    Set:running="" running = begun
    If '$ISOBJECT(profile) {
        Set profile = ##class(Shutter.Store.SiteProfile).Current()
        // Group Watch keeps no note of a part that is off (CONTRACTS 21.3). With none, the switch has just gone on: what is left
        // of an earlier time would have the walks catch up on all that was sent meanwhile.
        If '$DATA(^Shutter.Group("part", "answers")) Do ..LetGo([], now)
    }
    Set list = ..Receivers(profile), count = list.%Size()
    Do ..LetGo(list, now)
    If count = 0 Quit $$$OK
    Set jumped = ..ClockMoved(now, running), turn = +$GET(^Shutter.Group("mark", "answers", "turn")), served = 0
    // Each has its share of the first three seconds, and one batch in any case.
    For i = 1:1:count {
        Set r = list.%Get((turn + i - 1) # count), served = i
        Set sc = ..ReadSent(r, now, begun + ((3 * i) / count), batches, jumped)
        If $$$ISERR(sc) Set all = $$$ADDSC(all, sc)
        Quit:$ZHOROLOG>(begun+..#BUDGET)
    }
    Set ^Shutter.Group("mark", "answers", "turn") = (turn + served) # count
    Set feeds = ..Feeds(list)
    Set iter = feeds.%GetIterator()
    While iter.%GetNext(.i, .f) {
        Set sc = ..ReadFeed(f, now, begun + ..#BUDGET, batches)
        If $$$ISERR(sc) Set all = $$$ADDSC(all, sc)
    }
    Set iter = list.%GetIterator()
    While iter.%GetNext(.i, .r) {
        Set sc = ..Judge(r, now)
        If $$$ISERR(sc) Set all = $$$ADDSC(all, sc)
    }
    Quit all
}

/// The receivers the profile has at measure or on, one object each: name, ns, item, feed, mode, types, limit (minutes), call,
/// runbook; and what a poll finds: atEnd (both walks have caught up) and blind (why its namespace cannot be read).
ClassMethod Receivers(profile As %DynamicObject) As %DynamicArray
{
    Set out = []
    Set iter = ##class(Shutter.Util.GroupSettings).ReceiversWith("answers", profile).%GetIterator()
    While iter.%GetNext(.i, .entry) {
        Set a = ##class(Shutter.Util.GroupSettings).AppAck(entry), watch = entry.%Get("watch")
        Continue:'$ISOBJECT(watch)||(a.feed="")
        // A namespace's name is upper case in the engine, and the rows are looked up by it.
        Set r = {"name": (entry.%Get("name")), "ns": ($ZCONVERT(watch.%Get("namespace"), "U")), "item": (watch.%Get("item")), "feed": (a.feed), "mode": (a.mode), "call": (entry.%Get("call")), "runbook": (entry.%Get("runbook")), "blind": ""}
        Set r.types = a.types
        Do r.%Set("limit", a.limitMinutes, "number"), r.%Set("atEnd", 0, "boolean")
        Do out.%Push(r)
    }
    Quit out
}

/// The feeds they name, each once with its receivers: {"ns", "feed", "receivers"}.
ClassMethod Feeds(list As %DynamicArray) As %DynamicArray
{
    Set out = []
    Set iter = list.%GetIterator()
    While iter.%GetNext(.i, .r) {
        If '$DATA(at(r.ns, r.feed), f) {
            Set f = {"ns": (r.ns), "feed": (r.feed), "receivers": []}, at(r.ns, r.feed) = f
            Do out.%Push(f)
        }
        Do f.receivers.%Push(r)
    }
    Quit out
}

/// The marks of what is no longer followed go. Its rows follow after a week, at most so many of each receiver. How many rows went.
ClassMethod LetGo(list As %DynamicArray, now As %String, most As %Integer = {..#PURGE}) As %Integer
{
    Set dropped = 0
    Set iter = list.%GetIterator()
    While iter.%GetNext(.i, .r) { Set (on(r.name), feed(r.ns, r.feed)) = "" }
    Set name = ""
    For {
        Set name = $ORDER(^Shutter.Group("mark", "answers", "receiver", name)) Quit:name=""
        Continue:$DATA(on(name))
        Kill ^Shutter.Group("mark", "answers", "receiver", name)
        Set ^Shutter.Group("mark", "answers", "off", name) = now
    }
    Set ns = ""
    For {
        Set ns = $ORDER(^Shutter.Group("mark", "answers", "feed", ns)) Quit:ns=""
        Set item = ""
        For { Set item = $ORDER(^Shutter.Group("mark", "answers", "feed", ns, item)) Quit:item=""  Kill:'$DATA(feed(ns, item)) ^Shutter.Group("mark", "answers", "feed", ns, item) }
    }
    For {
        Set name = $ORDER(^Shutter.Group("mark", "answers", "off", name)) Quit:name=""
        Set before = ..Ago(now, ..#KEEPDAYS * 86400), left = most
        For state = "confirmed", "refused", "gone", "waiting", "overdue", "queued" { Set left = left - ..Expire(name, state, before, left) }
        Set dropped = dropped + (most - left)
        &sql(SELECT TOP 1 ID INTO :row FROM Shutter_Store.SentMessage WHERE Receiver = :name)
        If SQLCODE = 100 Kill ^Shutter.Group("mark", "answers", "off", name)
    }
    Quit dropped
}

/// The rows left by receivers that are no longer followed, for a day when no receiver is: Poll does this itself while one is. All
/// that are past their time go, in pieces, so that no one delete is large. The arguments are for the tests.
ClassMethod PurgeOff(now As %String = "", piece As %Integer = {..#PURGE})
{
    Set:now="" now = ##class(Shutter.Util.Time).NowUTCms()
    // Group Watch lets go of the marks only at its next poll, and it makes none when the last receiver was turned off.
    Set list = ..Receivers(##class(Shutter.Store.SiteProfile).Current())
    If list.%Size() = 0 { For { Quit:'..LetGo(list, now, piece) } }
}

/// Compares the machine's clock with IRIS's own running seconds since the last poll. When it moved by more than a minute, judging
/// waits for as long as it moved and five minutes more. True for the poll that finds it. IRIS starts its seconds again with
/// itself, so only the job that took the last look can compare with it: after a restart there is nothing to compare.
ClassMethod ClockMoved(now As %String, running As %Numeric) As %Boolean
{
    Set was = $GET(^Shutter.Group("mark", "answers", "clock")), moved = 0
    Set ^Shutter.Group("mark", "answers", "clock") = $LISTBUILD(now, running, $JOB)
    If ($LISTGET(was, 3) = $JOB) && (running >= $LISTGET(was, 2)) {
        Set jump = (##class(Shutter.Util.Time).MillisBetween($LIST(was, 1), now) / 1000) - (running - $LIST(was, 2))
        Set moved = $ZABS(jump) > ..#JUMPSECONDS
        If moved Set ^Shutter.Group("mark", "answers", "hold") = $LISTBUILD(..Ago(now, -($ZABS(jump) + 300)), $NUMBER(jump, 0), now)
    }
    Set hold = $GET(^Shutter.Group("mark", "answers", "hold"))
    If (hold '= "") && (now ]] $LIST(hold, 1)) Kill ^Shutter.Group("mark", "answers", "hold")
    Quit moved
}

/// Steps 1 and 2 for one receiver.
ClassMethod ReadSent(r As %DynamicObject, now As %String, until As %Numeric, batches As %Integer, jumped As %Boolean) As %Status
{
    Set sc = $$$OK
    Try {
        // The poll that finds a jump reads nothing: how old a header is cannot be told from this clock yet.
        If ..Begin(r, now) && 'jumped {
            Do ..Walk(r, now, until, batches)
            If r.blind = "" Do ..Follow(r, now, until, batches)
            If r.blind = "" Do ..Aside(r, now), ..Tidy(r, now)
        }
    } Catch ex {
        Set sc = ex.AsStatus(), r.atEnd = 0
    }
    Quit sc
}

/// Whether the receiver can be walked. The first time, and when its entry names another item, namespace or feed, everything
/// starts at the newest header, so that nothing from before is judged; rows left from an earlier time go first.
ClassMethod Begin(r As %DynamicObject, now As %String) As %Boolean
{
    Set name = r.name, of = $LISTBUILD(r.ns, r.item, r.feed)
    If $GET(^Shutter.Group("mark", "answers", "receiver", name)) '= of {
        Set newest = ..Newest(r.ns, .why)
        If why '= "" Set r.blind = why Quit 0
        Kill ^Shutter.Group("mark", "answers", "receiver", name), ^Shutter.Group("mark", "answers", "off", name)
        Set ^Shutter.Group("mark", "answers", "receiver", name) = of
        Set ^Shutter.Group("mark", "answers", "receiver", name, "since") = now
        Set ^Shutter.Group("mark", "answers", "receiver", name, "walk") = newest
        Set ^Shutter.Group("mark", "answers", "receiver", name, "touched") = ..Engine(..Ago(now, ..#LAG))
        Set ^Shutter.Group("mark", "answers", "receiver", name, "old") = 1
        Set read = $GET(^Shutter.Group("mark", "answers", "feed", r.ns, r.feed, "read"))
        If (read = "") || (read > newest) Set ^Shutter.Group("mark", "answers", "feed", r.ns, r.feed, "read") = newest
    }
    If '$DATA(^Shutter.Group("mark", "answers", "receiver", name, "old")) Quit 1
    Set most = ..#PURGE, n = 0
    Set rs = ..Select("SELECT TOP ? ID FROM Shutter_Store.SentMessage WHERE Receiver = ?", most, name)
    While rs.%Next() { Set id = rs.%Get("ID"), n = n + 1 Do ..Delete(id) }
    If n = most Quit 0
    Kill ^Shutter.Group("mark", "answers", "receiver", name, "old")
    Quit 1
}

/// Step 1: what was sent to the item since the last header it read.
ClassMethod Walk(r As %DynamicObject, now As %String, until As %Numeric, batches As %Integer)
{
    Set name = r.name
    For n = 1:1:batches {
        Set heads = ..SentAfter(r.ns, r.item, ^Shutter.Group("mark", "answers", "receiver", name, "walk"), now, .last, .more, .why)
        If why = "" Do ..Bodies(r.ns, heads, .why)
        If why '= "" Set r.blind = why Quit
        // The namespace's messages were wiped and are numbered from 1 again: the next poll starts anew, or it would wait for ever.
        If last < ^Shutter.Group("mark", "answers", "receiver", name, "walk") Set ^Shutter.Group("mark", "answers", "receiver", name) = "" Quit
        Quit:'..Room(name, heads.%Size())
        Set iter = heads.%GetIterator()
        While iter.%GetNext(.i, .h) {
            If h.kind = "hl7" { Do ..Keep(r, h) } ElseIf h.kind = "unread" { Do ..Count("receiver", name, "", "unreadable", ..Iso(h.created)) }
        }
        Set ^Shutter.Group("mark", "answers", "receiver", name, "walk") = last
        If 'more Set r.atEnd = 1 Quit
        Quit:$ZHOROLOG>until
    }
}

/// Step 2: the rows the engine has moved on since. What it touched is found by its own time stamp, so a message completed in an
/// outage's rush, or one sent again a day after it was answered, is seen without reading every row. The oldest queued ones are
/// read again in any case, which also finds those the site has purged.
ClassMethod Follow(r As %DynamicObject, now As %String, until As %Numeric, batches As %Integer)
{
    Set name = r.name, to = ..Engine(..Ago(now, ..#LAG)), from = ^Shutter.Group("mark", "answers", "receiver", name, "touched"), n = 0, done = 0
    // A clock that was set back: what it stamped before that is not looked for again.
    Set:from]]to from = to
    Set walked = ^Shutter.Group("mark", "answers", "receiver", name, "walk")
    For {
        // An hour at a time, so that one query never runs through a busy namespace's whole day.
        Set hour = ..Engine(##class(Shutter.Util.Time).PlusMillis(..Iso(from), 3600000)), step = $SELECT(hour ]] to: to, 1: hour)
        Set heads = ..Touched(r.ns, r.item, from, step, walked, .last, .more, .why)
        If why '= "" Set r.blind = why Quit
        Do ..Compare(r, heads)
        Quit:r.blind'=""
        // More under one time stamp than a query brings is not possible in a millisecond, but it must not stand still.
        Set from = $SELECT('more: step, last = from: ..Engine(##class(Shutter.Util.Time).PlusMillis(..Iso(last), 1)), 1: last)
        Set ^Shutter.Group("mark", "answers", "receiver", name, "touched") = from
        If 'more && (step = to) Set done = 1 Quit
        If heads.%Size() Set n = n + 1
        Quit:(n>=batches)||($ZHOROLOG>until)
    }
    If 'done Set r.atEnd = 0
    Quit:r.blind'=""
    Set ids = "", most = ..#QUEUED
    // A queued one has no SentAt. Said here, the index gives them in the order of their ids and stops at the first thousand.
    Set rs = ..Select("SELECT TOP ? HeaderId FROM Shutter_Store.SentMessage WHERE Receiver = ? AND State = 'queued' AND SentAt IS NULL ORDER BY ID", most, name)
    While rs.%Next() { Set ids = ids _ $LISTBUILD(rs.%Get("HeaderId")) }
    If ids = "" Quit
    Set heads = ..Heads(r.ns, ids, .why)
    If why '= "" Set r.blind = why Quit
    Do ..Compare(r, heads)
}

/// Each header against its row. A message that ran again (Resubmit runs the same header again, perhaps with another body)
/// starts again: its wait, its body and what answered it. One that failed leaves: that failure has its own way to a case. One the site
/// has purged is gone, never unanswered.
ClassMethod Compare(r As %DynamicObject, heads As %DynamicArray)
{
    Set ns = r.ns, read = []
    Set iter = heads.%GetIterator()
    While iter.%GetNext(.i, .h) {
        Set id = h.id, h.act = "", (row, state, sent, body) = ""
        &sql(SELECT ID, State, SentAt, BodyId INTO :row, :state, :sent, :body FROM Shutter_Store.SentMessage WHERE Namespace = :ns AND HeaderId = :id)
        If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The sent messages could not be read: SQLCODE " _ SQLCODE))
        Set h.row = $SELECT(SQLCODE = 0: row, 1: "")
        If h.missing { If (h.row '= "") && $LISTFIND($LISTBUILD("queued", "waiting", "overdue"), state) { Set h.act = "gone" } Continue }
        Set failed = $LISTFIND($LISTBUILD(4, 5, 7, 8), +h.status) > 0, done = (h.status = 9), when = ..Iso(h.processed)
        If h.row = "" {
            // Not followed until now: it had failed, or it is from before the start. Only when it was sent again since.
            If 'failed && ..Again(h) Set h.act = "keep" Do read.%Push(h)
            Continue
        }
        If state = "queued" {
            Set h.act = $SELECT(failed: "drop", done: "sent", h.body '= body: "changed", 1: "")
        } ElseIf (state '= "gone") && (sent = "") {
            // The application answered before the engine had completed it.
            If done Set h.act = "stamp"
        } ElseIf state '= "gone" {
            Set h.act = $SELECT(failed && (when ]] sent): "drop", failed: "", 'done: "again", when ]] sent: "again", 1: "")
        }
        If (h.body '= body) && $LISTFIND($LISTBUILD("sent", "again", "changed"), h.act) Set h.other = 1 Do read.%Push(h)
    }
    If read.%Size() Do ..Bodies(ns, read, .why) If why '= "" Set r.blind = why Quit
    Set iter = heads.%GetIterator()
    While iter.%GetNext(.i, .h) {
        Continue:h.act=""
        Set row = h.row, when = ..Iso(h.processed), done = (h.status = 9)
        If h.act = "keep" Do:h.kind="hl7" ..Keep(r, h) Continue
        If (h.act = "drop") || (h.other && (h.kind '= "hl7")) Do ..Gone(r.name, row) Continue
        If h.act = "gone" {
            &sql(UPDATE Shutter_Store.SentMessage SET State = 'gone' WHERE ID = :row)
            Do ..Check(SQLCODE, "marked as gone"), ..Count("receiver", r.name, "", "gone")
            Continue
        }
        If (h.act = "sent") || (h.act = "stamp") {
            &sql(UPDATE Shutter_Store.SentMessage SET State = CASE State WHEN 'queued' THEN 'waiting' ELSE State END, SentAt = :when WHERE ID = :row)
            Do ..Check(SQLCODE, "marked as sent")
        } ElseIf h.act = "again" {
            Set state = $SELECT(done: "waiting", 1: "queued"), sent = $SELECT(done: when, 1: ""), from = ..RunFrom(h)
            &sql(UPDATE Shutter_Store.SentMessage SET State = :state, SentAt = :sent, NotBefore = :from, AnsweredAt = NULL, AnswerHeaderId = NULL, WaitSeconds = NULL WHERE ID = :row)
            Do ..Check(SQLCODE, "started again")
        }
        If h.other {
            Set body = h.body, control = h.control, type = h.type
            &sql(UPDATE Shutter_Store.SentMessage SET BodyId = :body, ControlId = :control, Type = :type WHERE ID = :row)
            Do ..Check(SQLCODE, "given its new body")
        }
    }
}

/// Whether the engine sent this header again.
ClassMethod Again(h As %DynamicObject) As %Boolean [ Private ]
{
    Quit $EXTRACT(h.description, 1, 11) = "Resubmitted"
}

/// From when an answer can be to this run of a header that was sent again: from when it was queued, or, once it is completed, from
/// shortly before.
ClassMethod RunFrom(h As %DynamicObject) As %String [ Private ]
{
    Quit $SELECT(h.status = 9: ..Ago(..Iso(h.processed), ..#RUNSECONDS), 1: ..Iso(h.processed))
}

/// A row for a header with its body read, unless it failed or was read before.
ClassMethod Keep(r As %DynamicObject, h As %DynamicObject)
{
    If $LISTFIND($LISTBUILD(4, 5, 7, 8), +h.status) Quit
    Set name = r.name, ns = r.ns, id = h.id, body = h.body, session = h.session, control = h.control, type = h.type, created = ..Iso(h.created)
    Set state = $SELECT(h.status = 9: "waiting", 1: "queued"), sent = $SELECT(h.status = 9: ..Iso(h.processed), 1: ""), from = $SELECT(..Again(h): ..RunFrom(h), 1: "")
    &sql(INSERT INTO Shutter_Store.SentMessage (Receiver, Namespace, HeaderId, BodyId, SessionId, ControlId, Type, CreatedAt, SentAt, State, NotBefore)
         VALUES (:name, :ns, :id, :body, :session, :control, :type, :created, :sent, :state, :from))
    If SQLCODE = -119 Quit
    Do ..Check(SQLCODE, "kept")
    If $INCREMENT(^Shutter.Group("mark", "answers", "receiver", name, "rows"))
}

/// Whether so many more rows fit. When not, the oldest answered ones go first; with none left the walk waits, and says so.
ClassMethod Room(name As %String, more As %Integer) As %Boolean
{
    Set over = $GET(^Shutter.Group("mark", "answers", "receiver", name, "rows"), 0) + more - $GET(^Shutter.Group("maxSent"), ..#MAXROWS)
    For state = "confirmed", "refused", "gone" {
        Set over = over - ..Expire(name, state, "9999", over)
    }
    If over < 1 Kill ^Shutter.Group("mark", "answers", "receiver", name, "full") Quit 1
    Set ^Shutter.Group("mark", "answers", "receiver", name, "full") = 1
    Quit 0
}

/// Rows past their time: answered ones, and those never answered a day later, since no limit is longer than seven days. An overdue
/// one stays while its group is open, and a queued one as long as it is queued.
ClassMethod Tidy(r As %DynamicObject, now As %String)
{
    Set name = r.name, left = ..#PURGE, answered = ..Ago(now, ..#KEEPDAYS * 86400), silent = ..Ago(now, ..#KEEPSILENTDAYS * 86400)
    For state = "confirmed", "refused", "gone" { Set left = left - ..Expire(name, state, answered, left) }
    Set left = left - ..Expire(name, "waiting", silent, left)
    If (left > 0) && '$ISOBJECT(##class(Shutter.Store.Group).Active("no_answer", name)) Do ..Expire(name, "overdue", silent, left)
    Set old = $EXTRACT(..Ago(now, (..#KEEPSILENTDAYS + 1) * 86400), 1, 13)
    For node = $NAME(^Shutter.Group("mark", "answers", "receiver", name, "hour")), $NAME(^Shutter.Group("mark", "answers", "feed", r.ns, r.feed, "hour")) {
        For { Set hour = $ORDER(@node@("")) Quit:(hour="")||(hour]]old)  Kill @node@(hour) }
    }
}

/// Drops up to most rows in a state that were sent before a time. One that never was sent goes by when it was made. How many went.
ClassMethod Expire(name As %String, state As %String, before As %String, most As %Integer) As %Integer
{
    Set n = 0
    If most < 1 Quit 0
    Set rs = ..Select("SELECT TOP ? ID FROM Shutter_Store.SentMessage WHERE Receiver = ? AND State = ? AND SentAt < ? ORDER BY SentAt", most, name, state, before)
    While rs.%Next() { Set n = n + 1 Do ..Gone(name, rs.%Get("ID")) }
    If n = most Quit n
    Set rs = ..Select("SELECT TOP ? ID, CreatedAt FROM Shutter_Store.SentMessage WHERE Receiver = ? AND State = ? AND SentAt IS NULL ORDER BY ID", most - n, name, state)
    While rs.%Next() {
        Quit:rs.%Get("CreatedAt")]]before
        Set n = n + 1
        Do ..Gone(name, rs.%Get("ID"))
    }
    Quit n
}

/// One row of a receiver goes, and the count of them follows.
ClassMethod Gone(name As %String, row As %String) [ Private ]
{
    Do ..Delete(row)
    If $GET(^Shutter.Group("mark", "answers", "receiver", name, "rows")) > 0, $INCREMENT(^Shutter.Group("mark", "answers", "receiver", name, "rows"), -1)
    Kill ^Shutter.Group("mark", "answers", "receiver", name, "refused", row)
}

ClassMethod Delete(row As %String) [ Private ]
{
    &sql(DELETE FROM Shutter_Store.SentMessage WHERE ID = :row)
    If SQLCODE '= 100 Do ..Check(SQLCODE, "dropped")
}

/// Step 3: the feed, up to where every one of its receivers has been walked.
ClassMethod ReadFeed(f As %DynamicObject, now As %String, until As %Numeric, batches As %Integer) As %Status
{
    Set sc = $$$OK, atEnd = 0, blind = "", bound = ""
    Try {
        Set iter = f.receivers.%GetIterator()
        While iter.%GetNext(.i, .r) {
            Set walk = $GET(^Shutter.Group("mark", "answers", "receiver", r.name, "walk"))
            If (bound = "") || (walk < bound) Set bound = +walk
        }
        For n = 1:1:batches {
            Set after = $GET(^Shutter.Group("mark", "answers", "feed", f.ns, f.feed, "read"))
            Quit:after=""
            If after >= bound Set atEnd = 1 Quit
            Set answers = ..AnswersAfter(f.ns, f.feed, after, bound, .last, .more, .blind)
            Quit:blind'=""
            Set iter = answers.%GetIterator()
            While iter.%GetNext(.i, .a) {
                Set a.at = ..Iso(a.at)
                Do ..Take(f, a, now)
            }
            Set ^Shutter.Group("mark", "answers", "feed", f.ns, f.feed, "read") = last
            If 'more Set atEnd = 1 Quit
            Quit:$ZHOROLOG>until
        }
        If (blind = "") && (bound > 0) Do ..Settings(f, now)
    } Catch ex {
        Set sc = ex.AsStatus(), atEnd = 0
    }
    Set iter = f.receivers.%GetIterator()
    While iter.%GetNext(.i, .r) {
        Set:'atEnd r.atEnd = 0
        Set:(blind'="")&&(r.blind="") r.blind = blind
    }
    Quit sc
}

/// One answer: what it does, its count and the feed's mark, all or nothing, so each answer is counted once whatever fails.
ClassMethod Take(f As %DynamicObject, a As %DynamicObject, now As %String) [ Private ]
{
    Set entry = $TLEVEL
    TSTART
    Try {
        Set what = ..Match(f, a, now)
        Do ..Count("feed", f.ns, f.feed, what, a.at)
        Set ^Shutter.Group("mark", "answers", "feed", f.ns, f.feed, "read") = a.id, ^Shutter.Group("mark", "answers", "feed", f.ns, f.feed, "lastAt") = a.at
        Set:a.from'="" ^Shutter.Group("mark", "answers", "feed", f.ns, f.feed, "from") = a.from
        If (what = "unmatched") || (what = "nameless") {
            Set ids = $GET(^Shutter.Group("mark", "answers", "feed", f.ns, f.feed, "ids")) _ $LISTBUILD(a.id)
            Set:$LISTLENGTH(ids)>10 ids = $LIST(ids, * - 9, *)
            Set ^Shutter.Group("mark", "answers", "feed", f.ns, f.feed, "ids") = ids
        }
        TCOMMIT
    } Catch ex {
        TROLLBACK:$TLEVEL>entry 1
        Throw ex
    }
}

/// What an answer does to the rows, in a word: matched; again (its message is known and nothing changes); ambiguous (it could be two
/// messages', or two receivers'); unmatched; before (unmatched while the messages from before the start are still being
/// answered); nameless (no MSA-2); transport (a CA, which is not the application's).
ClassMethod Match(f As %DynamicObject, a As %DynamicObject, now As %String) As %String
{
    If a.code = "CA" Quit "transport"
    If a.control = "" Quit "nameless"
    Set accepted = (a.code = "AA")
    If 'accepted && '$LISTFIND($LISTBUILD("AE", "AR", "CE", "CR"), a.code) Quit "unmatched"
    Set fits = 0, early = 0
    Set iter = f.receivers.%GetIterator()
    While iter.%GetNext(.i, .r) {
        Set rows = ..RowsOf(r, a)
        If rows.%Size() Set fits = fits + 1, mine = r, known = rows
        // In measure there may be no limit yet: a day.
        Set grace = $SELECT((r.mode = "on") && r.limit: r.limit * 60, 1: 86400)
        If ..Ago(a.at, grace) ']] $GET(^Shutter.Group("mark", "answers", "receiver", r.name, "since")) Set early = 1
    }
    If fits = 0 Quit $SELECT(early: "before", 1: "unmatched")
    If fits > 1 Quit "ambiguous"
    Set rows = ..Among(known, $LISTBUILD("queued", "waiting", "overdue"), a.at)
    // A refusal after an accept is news; an accept after a refusal takes nothing back.
    If 'accepted && (rows.%Size() = 0) Set rows = ..Among(known, $LISTBUILD("confirmed"), a.at)
    If rows.%Size() = 0 Quit "again"
    If '..OneMessage(rows) Quit "ambiguous"
    Set iter = rows.%GetIterator()
    While iter.%GetNext(.i, .row) { Do ..Answered(mine, row, a, accepted, now) }
    If $INCREMENT(^Shutter.Group("mark", "answers", "receiver", mine.name, "matched"))
    Quit "matched"
}

/// The receiver's rows with the answer's control id that were made before the answer, the newest fifty.
ClassMethod RowsOf(r As %DynamicObject, a As %DynamicObject) As %DynamicArray [ Private ]
{
    Set out = [], ns = r.ns
    Set rs = ..Select("SELECT TOP 50 ID, HeaderId, Namespace, State, BodyId, SessionId, SentAt, NotBefore FROM Shutter_Store.SentMessage WHERE Receiver = ? AND ControlId = ? ORDER BY ID DESC", r.name, a.control)
    While rs.%Next() {
        Continue:(rs.%Get("Namespace")'=ns)||(rs.%Get("HeaderId")>a.id)
        Do out.%Push({"id": (rs.%Get("ID")), "header": (rs.%Get("HeaderId")), "state": (rs.%Get("State")), "body": (rs.%Get("BodyId")), "session": (rs.%Get("SessionId")), "sent": (rs.%Get("SentAt")), "from": (rs.%Get("NotBefore"))})
    }
    Quit out
}

/// Those in one of the states, but for a message that was sent again after the answer was made.
ClassMethod Among(rows As %DynamicArray, states As %List, at As %String) As %DynamicArray [ Private ]
{
    Set out = []
    Set iter = rows.%GetIterator()
    While iter.%GetNext(.i, .row) { If $LISTFIND(states, row.state) && '(row.from ]] at) Do out.%Push(row) }
    Quit out
}

/// Whether the rows are one message: each shares its body or its session with another, as the engine's resend does, edited or not.
ClassMethod OneMessage(rows As %DynamicArray) As %Boolean
{
    Set n = rows.%Size(), in(0) = "", linked = 1
    For {
        Set grew = 0
        For i = 1:1:n - 1 {
            Continue:$DATA(in(i))
            Set row = rows.%Get(i), j = ""
            For { Set j = $ORDER(in(j)) Quit:j=""  Set other = rows.%Get(j) If (row.body = other.body) || ((row.session '= "") && (row.session = other.session)) Set in(i) = "", linked = linked + 1, grew = 1 Quit }
        }
        Quit:'grew
    }
    Quit linked = n
}

/// The answer on one row, and in the group the message may be in. A refusal's case comes from the feed's own process, so it is
/// looked for from here on (Refusals).
ClassMethod Answered(r As %DynamicObject, row As %DynamicObject, a As %DynamicObject, accepted As %Boolean, now As %String) [ Private ]
{
    Set id = row.id, state = $SELECT(accepted: "confirmed", 1: "refused"), at = a.at, header = a.id, wait = 0
    If row.sent '= "" Set wait = ##class(Shutter.Util.Time).MillisBetween(row.sent, at) \ 1000 Set:wait<0 wait = 0
    &sql(UPDATE Shutter_Store.SentMessage SET State = :state, AnsweredAt = :at, AnswerHeaderId = :header, WaitSeconds = :wait WHERE ID = :id)
    Do ..Check(SQLCODE, "marked as answered")
    Set group = ..GroupOf(r.ns, row.header)
    If accepted {
        If group '= "" $$$ThrowOnError(##class(Shutter.Store.Group).Settle(group, r.ns, row.header, "answered_late", "Group Watch"))
    } ElseIf (r.mode = "on") || (group '= "") {
        Set ^Shutter.Group("mark", "answers", "receiver", r.name, "refused", id) = $LISTBUILD(now, a.code)
    }
}

/// The open no_answer group that holds a message as open, or "".
ClassMethod GroupOf(ns As %String, header As %String) As %String
{
    Set group = ""
    &sql(SELECT g.ID INTO :group FROM Shutter_Store.GroupMember m JOIN Shutter_Store.ProblemGroup g ON g.ID = m.GroupId
         WHERE m.Namespace = :ns AND m.HeaderId = :header AND m.State = 'open' AND g.Kind = 'no_answer' AND g.State = 'open')
    If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The groups could not be read: SQLCODE " _ SQLCODE))
    Quit $SELECT(SQLCODE = 0: group, 1: "")
}

/// Step 4: what the receiver's card says of the reading, then the refusals, then the messages past their limit. Every answer up to
/// LAG ago has been read, so that is the time a wait is measured to.
ClassMethod Judge(r As %DynamicObject, now As %String) As %Status
{
    Set sc = $$$OK
    Try {
        Set said = ..Verdict(r, now)
        Set ^Shutter.Group("mark", "answers", "receiver", r.name, "said") = said
        If r.blind = "" Do ..Refusals(r, now)
        If $LIST(said, 1) = "judging" Do ..Overdue(r, ..Ago(now, ..#LAG + (r.limit * 60)))
    } Catch ex {
        Set sc = ex.AsStatus()
    }
    Quit sc
}

/// Messages of the listed types that were sent before a time and are still not answered. Each is read in the engine once more:
/// the site may have purged it, or sent it again.
ClassMethod Overdue(r As %DynamicObject, before As %String)
{
    Set ids = "", left = ..#JUDGED
    Set iter = r.types.%GetIterator()
    While iter.%GetNext(.i, .type) {
        Quit:left<1
        Set rs = ..Select("SELECT TOP ? HeaderId FROM Shutter_Store.SentMessage WHERE Receiver = ? AND State = 'waiting' AND Type = ? AND SentAt <= ? ORDER BY SentAt", left, r.name, type, before)
        While rs.%Next() { Set ids = ids _ $LISTBUILD(rs.%Get("HeaderId")), left = left - 1 }
    }
    If ids = "" Quit
    Set heads = ..Heads(r.ns, ids, .why)
    If why '= "" Set r.blind = why Quit
    Do ..Compare(r, heads)
    Quit:r.blind'=""
    Set ns = r.ns, problem = {"kind": "no_answer", "receiver": (r.name), "namespace": (r.ns), "item": (r.item), "call": (r.call), "runbook": (r.runbook)}
    For i = 1:1:$LISTLENGTH(ids) {
        Set id = $LIST(ids, i), row = ""
        &sql(SELECT ID, ControlId, SentAt INTO :row, :control, :sent FROM Shutter_Store.SentMessage WHERE Namespace = :ns AND HeaderId = :id AND State = 'waiting' AND SentAt <= :before)
        Continue:SQLCODE=100
        Do ..Check(SQLCODE, "read")
        Do ..Together(row, "overdue", problem, {"namespace": (ns), "headerId": (id), "controlId": (control), "at": (sent)})
    }
}

/// A row's state and its place in a group, both or neither.
ClassMethod Together(row As %String, state As %String, problem As %DynamicObject, message As %DynamicObject) [ Private ]
{
    Set entry = $TLEVEL
    TSTART
    Try {
        &sql(UPDATE Shutter_Store.SentMessage SET State = :state WHERE ID = :row)
        Do ..Check(SQLCODE, "marked as " _ state)
        $$$ThrowOnError(##class(Shutter.Store.Group).Put(problem, message))
        TCOMMIT
    } Catch ex {
        TROLLBACK:$TLEVEL>entry 1
        Throw ex
    }
}

/// The refused messages that wait for their case: one that has it settles its place in a no_answer group; one that has none after
/// ten minutes joins the receiver's no_case group.
ClassMethod Refusals(r As %DynamicObject, now As %String)
{
    Set row = "", ns = r.ns
    For n = 1:1:..#QUEUED {
        Set row = $ORDER(^Shutter.Group("mark", "answers", "receiver", r.name, "refused", row), 1, one) Quit:row=""
        Set (state, header, session, control, created, sent, from, answered) = ""
        &sql(SELECT State, HeaderId, SessionId, ControlId, CreatedAt, SentAt, NotBefore, AnsweredAt INTO :state, :header, :session, :control, :created, :sent, :from, :answered FROM Shutter_Store.SentMessage WHERE ID = :row)
        Do ..Check(SQLCODE, "read")
        If state '= "refused" Kill ^Shutter.Group("mark", "answers", "receiver", r.name, "refused", row) Continue
        Set case = ..CaseOf(r, header, session, control, $SELECT(from '= "": from, 1: created))
        If (case = "") && ($LIST(one, 1) ]] ..Ago(now, ..#CASESECONDS)) Continue
        If case = "" Set case = ..JoinedCase(ns, control, answered)
        If (case = "") && (r.mode = "on") {
            Set problem = {"kind": "no_case", "receiver": (r.name), "namespace": (ns), "item": (r.item), "call": (r.call), "runbook": (r.runbook)}
            $$$ThrowOnError(##class(Shutter.Store.Group).Put(problem, {"namespace": (ns), "headerId": (header), "controlId": (control), "at": ($SELECT(sent = "": created, 1: sent)), "code": ($LIST(one, 2))}))
        }
        Set group = ..GroupOf(ns, header)
        If group '= "" $$$ThrowOnError(##class(Shutter.Store.Group).Settle(group, ns, header, "refused_later", "Group Watch", case))
        Kill ^Shutter.Group("mark", "answers", "receiver", r.name, "refused", row)
    }
}

/// The case that has a refused delivery, or "": one from that header, or from another delivery of the same message (a resend joins the
/// open case of its message), when it is still open or was opened since this delivery was made.
ClassMethod CaseOf(r As %DynamicObject, header As %String, session As %String, control As %String, since As %String) As %String
{
    Set case = ..OpenCase(r.ns, header, "", since)
    If case '= "" Quit case
    Set ids = ..SessionHeads(r.ns, session, r.item)
    For i = 1:1:$LISTLENGTH(ids) {
        If $LIST(ids, i) '= header Set case = ..OpenCase(r.ns, $LIST(ids, i), control, since)
        Quit:case'=""
    }
    Quit case
}

/// The case a refusal was added to, or "": a source that sends one event twice, under two control ids, gets one case for both, and
/// only a note on it tells of the second. The note names Shutter's own copy of that message, which has its control id.
ClassMethod JoinedCase(ns As %String, control As %String, since As %String) As %String
{
    Set case = ""
    If (control = "") || (since = "") Quit ""
    Set rs = ..Select("SELECT TOP 500 c.CaseId AS C, e.Ref AS R FROM Shutter_Store.""Case"" c JOIN Shutter_Store.CaseEvent e ON e.""Case"" = c.ID WHERE c.UpdatedAt >= ? AND c.SourceNamespace = ? AND e.""At"" >= ? AND e.Ref %STARTSWITH 'ens:' ORDER BY e.ID", since, ns, since)
    While rs.%Next() {
        Set copy = ##class(Ens.MessageHeader).%OpenId($PIECE(rs.%Get("R"), ":", 2), 0)
        Continue:'$ISOBJECT(copy)
        Continue:copy.MessageBodyClassName'="EnsLib.HL7.Message"
        Set message = ##class(EnsLib.HL7.Message).%OpenId(copy.MessageBodyId, 0)
        If $ISOBJECT(message) && ($ZSTRIP(message.GetValueAt("1:10"), "<>W") = control) Set case = rs.%Get("C") Quit
    }
    Quit case
}

/// control: the message the case must be about, when the header alone does not say so ("" when it does).
ClassMethod OpenCase(ns As %String, header As %String, control As %String, since As %String) As %String [ Private ]
{
    Set case = ""
    Set rs = ..Select("SELECT CaseId, State, Disposition, OpenedAt, SourceMessageId FROM Shutter_Store.""Case"" WHERE SourceNamespace = ? AND OriginHeaderId = ? ORDER BY ID DESC", ns, header)
    While rs.%Next() {
        Continue:(control'="")&&(rs.%Get("SourceMessageId")'="")&&(rs.%Get("SourceMessageId")'=control)
        Set finished = (rs.%Get("State") = "resolved") || ((rs.%Get("State") = "failed") && (rs.%Get("Disposition") = "abandoned"))
        If 'finished || (rs.%Get("OpenedAt") ]] since) Set case = rs.%Get("CaseId") Quit
    }
    Quit case
}

/// How far the reading can be trusted, as a list: the state of 21.6, why, when, and whether it is one to tell people about.
ClassMethod Verdict(r As %DynamicObject, now As %String) As %List
{
    Set name = r.name
    If r.blind '= "" Quit $LISTBUILD("cant_judge", "its namespace " _ r.ns _ " cannot be read", now, 1)
    If $DATA(^Shutter.Group("mark", "answers", "receiver", name, "full")) Quit $LISTBUILD("cant_judge", "too many messages to follow", now, 1)
    Set hold = $GET(^Shutter.Group("mark", "answers", "hold"))
    If hold '= "" Quit $LISTBUILD("catching_up", "this machine's clock moved by " _ $LIST(hold, 2) _ " seconds at " _ ..Shown($LIST(hold, 3), now) _ ": nothing is judged until " _ ..Shown($LIST(hold, 1), now), now, 0)
    If 'r.atEnd {
        Set behind = $GET(^Shutter.Group("mark", "answers", "receiver", name, "behind"))
        If behind = "" Set (behind, ^Shutter.Group("mark", "answers", "receiver", name, "behind")) = now
        // An hour behind is a watch gone blind, not one that is catching up.
        If ..Ago(now, 3600) ]] behind Quit $LISTBUILD("cant_judge", "it has not caught up with the messages since " _ ..Shown(behind, now), now, 1)
        Quit $LISTBUILD("catching_up", "still reading what was sent and what was answered", now, 0)
    }
    Kill ^Shutter.Group("mark", "answers", "receiver", name, "behind")
    If r.mode '= "on" Quit $LISTBUILD("measuring", "", now, 0)
    Set matched = +$GET(^Shutter.Group("mark", "answers", "receiver", name, "matched"))
    // Before the first limit is over there is nothing to miss yet, so nobody is told.
    If matched < ..#NEEDED Quit $LISTBUILD("cant_judge", matched _ " of its answers have been matched so far, and it takes " _ ..#NEEDED _ " to judge", now, ..Ago(now, r.limit * 60) ]] ^Shutter.Group("mark", "answers", "receiver", name, "since"))
    Set misfits = ..Misfits(r, now)
    If misfits > ..#MISFITS Quit $LISTBUILD("cant_judge", $NUMBER(misfits, 0) _ "% of its answers name no message Shutter knows", now, 1)
    Quit $LISTBUILD("judging", "", now, 0)
}

/// Of the last day's answers that name a message, how many in a hundred fit none, or more than one.
ClassMethod Misfits(r As %DynamicObject, now As %String) As %Numeric
{
    Do ..Sum("feed", r.ns, r.feed, ..Ago(now, 86400), .n)
    Set bad = $GET(n("unmatched")) + $GET(n("ambiguous")), all = bad + $GET(n("matched")) + $GET(n("again"))
    Quit $SELECT(all = 0: 0, 1: (100 * bad) / all)
}

/// One more of something, in the hour it was. kind is receiver (a name) or feed (its namespace and its item).
ClassMethod Count(kind As %String, first As %String, second As %String, what As %String, at As %String = "") [ Private ]
{
    Set:at="" at = ##class(Shutter.Util.Time).NowUTCms()
    Set node = $SELECT(kind = "feed": $NAME(^Shutter.Group("mark", "answers", "feed", first, second)), 1: $NAME(^Shutter.Group("mark", "answers", "receiver", first)))
    If $INCREMENT(@node@("hour", $EXTRACT(at, 1, 13), what))
}

/// What was counted since a time, by what it was.
ClassMethod Sum(kind As %String, first As %String, second As %String, since As %String, Output n) [ Private ]
{
    Kill n
    Set node = $SELECT(kind = "feed": $NAME(^Shutter.Group("mark", "answers", "feed", first, second)), 1: $NAME(^Shutter.Group("mark", "answers", "receiver", first)))
    Set hour = $EXTRACT(since, 1, 13)
    For {
        Set hour = $ORDER(@node@("hour", hour)) Quit:hour=""
        Set what = ""
        For { Set what = $ORDER(@node@("hour", hour, what), 1, one) Quit:what=""  Set n(what) = $GET(n(what)) + one }
    }
}

/// GET /answers: {"receivers": [ ... ]}, one entry per receiver whose app_ack is measure or on, every field of CONTRACTS 21.6
/// present. answered counts every message the application answered, refused how many of those it refused; sent is every message
/// the engine completed. The figures are of the last seven days. From Shutter's own tables only: this runs in the REST process.
ClassMethod Report(profile As %DynamicObject = "", now As %String = "") As %DynamicObject
{
    Set:'$ISOBJECT(profile) profile = ##class(Shutter.Store.SiteProfile).Current()
    Set:now="" now = ##class(Shutter.Util.Time).NowUTCms()
    Set out = {"receivers": []}
    Set iter = ..Receivers(profile).%GetIterator()
    While iter.%GetNext(.i, .r) {
        Set said = ..Said(r, now), week = ..Ago(now, 7 * 86400)
        Set one = {"receiver": (r.name), "namespace": (r.ns), "item": (r.item), "feed": (r.feed), "mode": (r.mode)}
        Do ..Number(one, "limitMinutes", $SELECT(r.limit: r.limit, 1: ""))
        Set one.state = $LIST(said, 1)
        Do ..Word(one, "why", $LIST(said, 2)), ..Word(one, "since", $GET(^Shutter.Group("mark", "answers", "receiver", r.name, "since")))
        Set one.types = ..Figures(r, now, .suggested)
        Do ..Sum("feed", r.ns, r.feed, week, .f), ..Sum("receiver", r.name, "", week, .n)
        // Nothing was counted for one that was never read, so its figures are null and not nought.
        Set read = $DATA(^Shutter.Group("mark", "answers", "receiver", r.name, "since"))
        Do ..Number(one, "unmatched", $SELECT(read: $GET(f("unmatched")) + $GET(f("nameless")), 1: "")), ..Number(one, "ambiguous", $SELECT(read: +$GET(f("ambiguous")), 1: ""))
        Do ..Number(one, "gone", $SELECT(read: +$GET(n("gone")), 1: "")), ..Number(one, "unreadable", $SELECT(read: +$GET(n("unreadable")), 1: ""))
        Set one.unmatchedHeaders = [], ids = $GET(^Shutter.Group("mark", "answers", "feed", r.ns, r.feed, "ids"))
        For k = 1:1:$LISTLENGTH(ids) { Do one.unmatchedHeaders.%Push($LIST(ids, k), "string") }
        Do ..Number(one, "suggestedLimitMinutes", suggested)
        Set second = $GET(^Shutter.Group("mark", "answers", "receiver", r.name, "second")), s = {}
        Do ..Number(s, "count", $LISTGET(second, 2)), ..Word(s, "lastAt", $LISTGET(second, 3))
        If second = "" { Do s.%Set("canTell", "", "null") } Else { Do s.%Set("canTell", +$LISTGET(second, 4), "boolean") }
        Set one.secondAnswers = s
        Do out.receivers.%Push(one)
    }
    Quit out
}

/// What the last poll said of a receiver, unless it was too long ago to say anything.
ClassMethod Said(r As %DynamicObject, now As %String) As %List [ Private ]
{
    Set said = $GET(^Shutter.Group("mark", "answers", "receiver", r.name, "said"))
    If said = "" Quit $LISTBUILD("catching_up", "it has not been read yet", now, 0)
    If ..Ago(now, 600) ]] $LIST(said, 3) Quit $LISTBUILD("cant_judge", "nothing has been read since " _ ..Shown($LIST(said, 3), now) _ ": look at the item Group Watch", now, 1)
    Quit said
}

/// Types, as it was counted less than KEEPSECONDS ago for a receiver of more than KEEPOVER rows. One process counts while the others that
/// ask wait for it. The listed types and the time it counts from are kept with it: after a change of either it is counted again.
ClassMethod Figures(r As %DynamicObject, now As %String, Output suggested As %Integer) As %DynamicArray
{
    Set mark = $NAME(^Shutter.Group("mark", "answers", "receiver", r.name)), key = r.types.%ToJSON() _ $GET(@mark@("since"))
    If $GET(@mark@("rows")) '> $GET(^Shutter.Group("keepFigures"), ..#KEEPOVER) Quit ..Types(r, now, .suggested)
    Set kept = $GET(@mark@("figures"))
    If '..IsKept(kept, key, now) {
        Lock +^Shutter.Group("figures", r.name):10
        Set locked = $TEST
        Try {
            Set kept = $GET(@mark@("figures"))
            If '..IsKept(kept, key, now) {
                Set types = ..Types(r, now, .suggested), kept = $LISTBUILD(now, key, suggested, types.%ToJSON())
                Set @mark@("figures") = kept
            }
        } Catch ex {
            Lock:locked -^Shutter.Group("figures", r.name)
            Throw ex
        }
        Lock:locked -^Shutter.Group("figures", r.name)
    }
    Set suggested = $LIST(kept, 3)
    Quit [].%FromJSON($LIST(kept, 4))
}

/// Whether kept figures are of this key and less than KEEPSECONDS old. They may be as much younger than now, since the caller may have waited
/// while another process counted; any younger, and the clock was set back since.
ClassMethod IsKept(kept As %List, key As %String, now As %String) As %Boolean [ Private ]
{
    Set at = $LISTGET(kept, 1)
    Quit ($LISTGET(kept, 2) = key) && (at ]] ..Ago(now, ..#KEEPSECONDS)) && (..Ago(now, -..#KEEPSECONDS) ]] at)
}

/// The last seven days by message type, the listed ones first. suggested: twice the time in which 99 of 100 answers came, of the
/// slowest type the application does answer, in minutes and at least 30, once there are seven days and a hundred answers; else "".
ClassMethod Types(r As %DynamicObject, now As %String, Output suggested As %Integer) As %DynamicArray
{
    Set out = [], suggested = "", since = $GET(^Shutter.Group("mark", "answers", "receiver", r.name, "since")), week = ..Ago(now, 7 * 86400), order = 0, read = (since '= "")
    Set iter = r.types.%GetIterator()
    While iter.%GetNext(.i, .type) { If '$DATA(have(type)) Set have(type) = 1, order = order + 1, at(order) = type }
    // The state as its index holds it, in capitals, so that the index alone answers this.
    Set rs = ..Select("SELECT %EXACT(Type) AS T, State AS S, COUNT(*) AS N FROM Shutter_Store.SentMessage WHERE Receiver = ? AND State IN ('waiting', 'confirmed', 'refused', 'overdue') AND SentAt >= ? GROUP BY %EXACT(Type), State", r.name, week)
    While rs.%Next() {
        Set type = rs.%Get("T"), state = $ZSTRIP($ZCONVERT(rs.%Get("S"), "L"), "<>W")
        If '$DATA(have(type)) Set have(type) = 0, order = order + 1, at(order) = type
        Set n(type) = $GET(n(type)) + rs.%Get("N"), n(type, state) = rs.%Get("N")
    }
    // The waits by how often each came, shortest first: enough for any percentile, without a row in memory.
    Set rs = ..Select("SELECT %EXACT(Type) AS T, WaitSeconds AS W, COUNT(*) AS N FROM Shutter_Store.SentMessage WHERE Receiver = ? AND State IN ('confirmed', 'refused') AND SentAt >= ? GROUP BY %EXACT(Type), WaitSeconds", r.name, week)
    While rs.%Next() { Set waits(rs.%Get("T"), +rs.%Get("W")) = rs.%Get("N") }
    Set answers = 0, slowest = ""
    For k = 1:1:order {
        Set type = at(k), refused = $GET(n(type, "refused")), answered = $GET(n(type, "confirmed")) + refused, sent = +$GET(n(type))
        Set line = {"type": (type)}
        Do line.%Set("listed", have(type), "boolean")
        Do ..Number(line, "sent", $SELECT(read: sent, 1: "")), ..Number(line, "answered", $SELECT(read: +answered, 1: ""))
        Do ..Number(line, "refused", $SELECT(read: +refused, 1: "")), ..Number(line, "unanswered", $SELECT(read: sent - answered, 1: ""))
        Kill mine
        Merge mine = waits(type)
        For p = 50, 95, 99, 100 {
            Set value = ..Percentile(.mine, answered, p)
            Do ..Number(line, $SELECT(p = 100: "maxSeconds", 1: "p" _ p _ "Seconds"), value)
        }
        // Some messages are never answered by some receivers. It takes a day and twenty messages to say so.
        Set never = (sent >= 20) && ((20 * answered) < sent) && (..Ago(now, 86400) ]] since)
        Do ..Word(line, "note", $SELECT(never: "not answered by this receiver", 1: ""))
        If 'never && answered Set answers = answers + answered, value = ..Percentile(.mine, answered, 99) If value > slowest Set slowest = value
        Do out.%Push(line)
    }
    If (answers >= 100) && (since '= "") && (week ]] since) {
        Set suggested = (2 * slowest) \ 60
        Set:(suggested*60)<(2*slowest) suggested = suggested + 1
        Set suggested = $SELECT(suggested < 30: 30, suggested > 10080: 10080, 1: suggested)
    }
    Quit out
}

/// The wait within which p in a hundred of the answers came, or "" for none.
ClassMethod Percentile(ByRef waits, total As %Integer, p As %Integer) As %Integer
{
    If total < 1 Quit ""
    Set seen = 0, wait = "", value = ""
    For {
        Set wait = $ORDER(waits(wait), 1, n) Quit:wait=""
        Set seen = seen + n, value = wait
        Quit:(seen*100)>=(total*p)
    }
    Quit value
}

/// The receivers whose watch has gone blind, for the notices and the Doctor: [{"receiver", "why"}]. Only in mode on: nobody waits
/// for a measurement.
ClassMethod CantJudge(profile As %DynamicObject = "", now As %String = "") As %DynamicArray
{
    Set:'$ISOBJECT(profile) profile = ##class(Shutter.Store.SiteProfile).Current()
    Set:now="" now = ##class(Shutter.Util.Time).NowUTCms()
    Set out = []
    Set iter = ..Receivers(profile).%GetIterator()
    While iter.%GetNext(.i, .r) {
        Continue:r.mode'="on"
        Set said = ..Said(r, now)
        If ($LIST(said, 1) = "cant_judge") && $LIST(said, 4) Do out.%Push({"receiver": (r.name), "why": ($LIST(said, 2))})
    }
    Quit out
}

/// The sentences of a no_answer group's card: some of the receiver's messages were answered meanwhile, or its feed is silent, which is
/// more likely the feed's fault than the application's. Who to call and what to check are the group's own fields.
ClassMethod GroupWords(group As Shutter.Store.Group, profile As %DynamicObject = "", now As %String = "") As %DynamicArray
{
    Set words = []
    If '$ISOBJECT(group) || (group.Kind '= "no_answer") Quit words
    Set:'$ISOBJECT(profile) profile = ##class(Shutter.Store.SiteProfile).Current()
    Set:now="" now = ##class(Shutter.Util.Time).NowUTCms()
    Set open = (group.State = "open"), id = group.%Id(), name = group.Receiver, first = group.FirstAt, n = group.OpenCount
    If 'open {
        &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.GroupMember WHERE GroupId = :id)
        Set:SQLCODE'=0 n = 0
    }
    Set n = n + group.Overflow, limit = "", feed = ""
    Set iter = ..Receivers(profile).%GetIterator()
    While iter.%GetNext(.i, .r) { If r.name = name Set limit = r.limit, feed = $NAME(^Shutter.Group("mark", "answers", "feed", r.ns, r.feed)) }
    // No more than the sentence needs: a busy receiver has hundreds of thousands, and every open Incidents page asks.
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT COUNT(*) AS N FROM (SELECT TOP ? ID FROM Shutter_Store.SentMessage WHERE Receiver = ? AND State IN ('confirmed', 'refused') AND SentAt >= ?)", ..#OTHERS + 1, name, first), others = 0
    If rs.%SQLCODE >= 0, rs.%Next() Set others = rs.%Get("N")
    Set last = $SELECT(feed = "": "", 1: $GET(@feed@("lastAt"))), it = $SELECT(n = 1: "it", 1: "them"), they = $SELECT(n = 1: "It", 1: "They")
    Set within = $SELECT(limit: "within " _ ..Long(limit), 1: "in time")
    If open && (others = 0) && (feed '= "") && (first ]] last) {
        Do words.%Push("The answer feed from " _ name _ " has " _ $SELECT(last = "": "brought no answer since Shutter began to read it", 1: "been silent since " _ ..Shown(last, now)) _ ". The feed may be down, and the messages may well have been filed. Check the feed first.")
        Do words.%Push(n _ " message" _ $SELECT(n = 1: " has", 1: "s have") _ " waited longer than " _ $SELECT(limit: ..Long(limit), 1: "the limit") _ " for an answer.")
    } Else {
        Do words.%Push(name _ " accepted " _ n _ " message" _ $SELECT(n = 1: "", 1: "s") _ " and its application " _ $SELECT(open: "has", 1: "had") _ " not answered " _ it _ " " _ within _ ".")
        Do words.%Push("It answered " _ $SELECT(others = 0: "no other in that time, though its feed brought answers to others", others = 1: "1 other in that time", others > ..#OTHERS: "more than " _ $FNUMBER(..#OTHERS, ",") _ " others in that time", 1: others _ " others in that time") _ ". " _ they _ " may not have been filed.")
    }
    If open Do words.%Push("Do not send " _ it _ " again before the receiver has been checked: it may hold " _ it _ ".")
    Quit words
}

/// The Doctor's lines for this part, {} for none: each receiver's reading, the feed's settings as the last look at them found them,
/// a second answer thrown away, and the watched receivers whose profile entry does not say what their ACK proves. No read of a
/// watched namespace, since the Doctor may run in the REST process.
ClassMethod Doctor(profile As %DynamicObject = "", now As %String = "") As %DynamicObject
{
    Set:'$ISOBJECT(profile) profile = ##class(Shutter.Store.SiteProfile).Current()
    Set:now="" now = ##class(Shutter.Util.Time).NowUTCms()
    Set out = {}, lines = [], silent = []
    Set iter = ..Receivers(profile).%GetIterator()
    While iter.%GetNext(.i, .r) {
        Set said = ..Said(r, now), s = $GET(^Shutter.Group("mark", "answers", "feed", r.ns, r.feed, "settings")), second = $GET(^Shutter.Group("mark", "answers", "receiver", r.name, "second"))
        Set line = {"receiver": (r.name), "mode": (r.mode), "state": ($LIST(said, 1))}
        Do ..Word(line, "why", $LIST(said, 2))
        Set line.feed = r.feed
        Do ..Word(line, "service", $LISTGET(s, 1)), ..Word(line, "ignore_inbound_ack", $LISTGET(s, 2)), ..Word(line, "ack_mode", $LISTGET(s, 3))
        Set line.notes = []
        If $LISTGET(s, 2) = 1 Do line.notes.%Push("IgnoreInboundAck is on at " _ $LIST(s, 1) _ ", so the engine drops the answers: turn it off")
        If ($LISTGET(s, 3) '= "") && ($LIST(s, 3) '= "Never") Do line.notes.%Push("AckMode is " _ $LIST(s, 3) _ " at " _ $LIST(s, 1) _ ": not tried by us, only Never is")
        If $LISTGET(second, 2) Do line.notes.%Push("This receiver sends a second answer that the engine throws away. Shutter cannot read it. Counted: " _ $LIST(second, 2))
        Do lines.%Push(line)
    }
    If lines.%Size() Set out.receivers = lines
    If $ISOBJECT(profile.%Get("receivers")) {
        Set iter = profile.receivers.%GetIterator()
        While iter.%GetNext(.i, .entry) { If $ISOBJECT(entry) && $ISOBJECT(entry.%Get("watch")) && (entry.%Get("ack_level") = "") Do silent.%Push(entry.%Get("name")) }
    }
    If silent.%Size() Set out."no_ack_level" = silent
    Quit out
}

/// Every ten minutes: the engine's warnings that it threw away a second answer on the item's own connection, counted from its event
/// log by id. It gives them only when the connection is kept open for the next message, so without that nothing can be told.
ClassMethod Aside(r As %DynamicObject, now As %String)
{
    Set was = $GET(^Shutter.Group("mark", "answers", "receiver", r.name, "second"))
    If (was '= "") && ($LIST(was, 5) ]] ..Ago(now, ..#EVERYSECONDS)) Quit
    Set count = +$LISTGET(was, 2), last = $LISTGET(was, 3), top = $LISTGET(was, 1)
    Set n = ..Discarded(r.ns, r.item, .top, .at)
    If n Set count = count + n, last = ..Iso(at)
    Set stay = ##class(Shutter.Util.EngineRead).ItemSetting(r.ns, r.item, "StayConnected", ##class(Shutter.Util.EngineScope).IsStockTcp(r.ns, r.item))
    Set tells = (stay.source '= "unknown") && (stay.value '= "") && (stay.value '= 0)
    Set ^Shutter.Group("mark", "answers", "receiver", r.name, "second") = $LISTBUILD(top, count, last, tells, now)
}

/// Every ten minutes: the settings of the service in front of the feed that decide whether an answer arrives at all.
ClassMethod Settings(f As %DynamicObject, now As %String) [ Private ]
{
    Set was = $GET(^Shutter.Group("mark", "answers", "feed", f.ns, f.feed, "settings"))
    If (was '= "") && ($LIST(was, 4) ]] ..Ago(now, ..#EVERYSECONDS)) Quit
    Set service = ..ServiceOf(f.ns, f.feed, $GET(^Shutter.Group("mark", "answers", "feed", f.ns, f.feed, "from")), .stock), (ignore, mode) = ""
    If service '= "" {
        Set one = ##class(Shutter.Util.EngineRead).ItemSetting(f.ns, service, "IgnoreInboundAck", stock)
        Set:one.source'="unknown" ignore = one.value
        Set one = ##class(Shutter.Util.EngineRead).ItemSetting(f.ns, service, "AckMode", stock)
        Set:one.source'="unknown" mode = one.value
    }
    Set ^Shutter.Group("mark", "answers", "feed", f.ns, f.feed, "settings") = $LISTBUILD(service, ignore, mode, now)
}

/// The newest header of a namespace, 0 for none. why: that it cannot be read.
ClassMethod Newest(ns As %String, Output why As %String) As %Integer [ Private ]
{
    Set newest = 0, why = ""
    Try {
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT MAX(ID) AS M FROM Ens.MessageHeader")
        If rs.%SQLCODE < 0 { Set why = "SQLCODE " _ rs.%SQLCODE } ElseIf rs.%Next() { Set newest = +rs.%Get("M") }
    } Catch ex {
        Set why = ex.DisplayString()
    }
    Quit newest
}

/// The next headers sent to an item, oldest first. last: how far the walk has come with them. With fewer than a batch that is the
/// last header it may pass, not the last one that was for the item, so a quiet item's walk does not read a busy namespace
/// again and again. 0 when the headers are numbered from 1 again. more: there may be others below it.
ClassMethod SentAfter(ns As %String, item As %String, after As %Integer, now As %String, Output last As %Integer, Output more As %Boolean, Output why As %String) As %DynamicArray [ Private ]
{
    Set out = [], last = after, more = 0, why = "", most = ..#BATCH, n = 0
    // A header a clock wrote ahead of this one is not young: the clock was set back since.
    Set young = ..Engine(..Ago(now, ..#LAG)), ahead = ..Engine(..Ago(now, -60))
    Try {
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT MAX(ID) AS M FROM Ens.MessageHeader")
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
        Set top = after
        If rs.%Next(), rs.%Get("M") > top Set top = +rs.%Get("M")
        // A purge takes back none of the numbers given. Fewer than the mark: the headers were wiped and are numbered from 1 again.
        If $GET(^Ens.MessageHeaderD) < after Set last = 0 Quit
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT MIN(ID) AS M FROM Ens.MessageHeader WHERE TimeCreated > ? AND TimeCreated <= ? AND ID > ?", young, ahead, after)
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
        If rs.%Next(), rs.%Get("M") '= "", rs.%Get("M") <= top Set top = rs.%Get("M") - 1
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP ? ID, Type, Status, TimeCreated, TimeProcessed, SessionId, MessageBodyClassName, MessageBodyId, Description FROM Ens.MessageHeader WHERE ID > ? AND ID <= ? AND TargetConfigName = ? ORDER BY ID", most, after, top, item)
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
        While rs.%Next() {
            Set n = n + 1, last = rs.%Get("ID")
            // A response that comes back to the item was not sent to its receiver.
            Continue:rs.%Get("Type")=2
            Do out.%Push({"id": (last), "missing": 0, "status": (rs.%Get("Status")), "created": (rs.%Get("TimeCreated")), "processed": (rs.%Get("TimeProcessed")), "session": (rs.%Get("SessionId")), "class": (rs.%Get("MessageBodyClassName")), "body": (rs.%Get("MessageBodyId")), "description": (rs.%Get("Description")), "kind": "", "control": "", "type": "", "act": "", "row": "", "other": 0})
        }
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
        Set more = (n = most)
        Set:'more last = top
    } Catch ex {
        Set why = ex.DisplayString()
    }
    Quit out
}

/// The headers to an item, among those the walk has passed, that the engine stamped between two times, oldest stamp first. The time
/// stamp's own index is the one to use: the item's would read every message it was ever sent.
ClassMethod Touched(ns As %String, item As %String, from As %String, to As %String, walked As %Integer, Output last As %String, Output more As %Boolean, Output why As %String) As %DynamicArray [ Private ]
{
    Set out = [], last = from, more = 0, why = "", most = ..#QUEUED, n = 0
    Try {
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP ? ID, Type, Status, TimeCreated, TimeProcessed, SessionId, MessageBodyClassName, MessageBodyId, Description FROM Ens.MessageHeader WHERE TimeProcessed >= ? AND TimeProcessed <= ? AND %NOINDEX TargetConfigName = ? AND ID <= ? ORDER BY TimeProcessed", most, from, to, item, walked)
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
        While rs.%Next() {
            Set n = n + 1, last = rs.%Get("TimeProcessed")
            Continue:rs.%Get("Type")=2
            Do out.%Push({"id": (rs.%Get("ID")), "missing": 0, "status": (rs.%Get("Status")), "created": (rs.%Get("TimeCreated")), "processed": (last), "session": (rs.%Get("SessionId")), "class": (rs.%Get("MessageBodyClassName")), "body": (rs.%Get("MessageBodyId")), "description": (rs.%Get("Description")), "kind": "", "control": "", "type": "", "act": "", "row": "", "other": 0})
        }
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
        Set more = (n = most)
    } Catch ex {
        Set why = ex.DisplayString()
    }
    Quit out
}

/// The headers of a list of ids, as they are now. One that is not there any more is missing.
ClassMethod Heads(ns As %String, ids As %List, Output why As %String) As %DynamicArray [ Private ]
{
    Set out = [], why = ""
    Try {
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set st = ##class(%SQL.Statement).%New()
        Set sc = st.%Prepare("SELECT Status, TimeCreated, TimeProcessed, SessionId, MessageBodyClassName, MessageBodyId, Description FROM Ens.MessageHeader WHERE ID = ?", 0)
        If $$$ISERR(sc) Set why = $SYSTEM.Status.GetErrorText(sc) Quit
        For i = 1:1:$LISTLENGTH(ids) {
            Set id = $LIST(ids, i), rs = st.%Execute(id)
            If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
            If 'rs.%Next() Do out.%Push({"id": (id), "missing": 1, "act": "", "other": 0}) Continue
            Do out.%Push({"id": (id), "missing": 0, "status": (rs.%Get("Status")), "created": (rs.%Get("TimeCreated")), "processed": (rs.%Get("TimeProcessed")), "session": (rs.%Get("SessionId")), "class": (rs.%Get("MessageBodyClassName")), "body": (rs.%Get("MessageBodyId")), "description": (rs.%Get("Description")), "kind": "", "control": "", "type": "", "act": "", "row": "", "other": 0})
        }
    } Catch ex {
        Set why = ex.DisplayString()
    }
    Quit out
}

/// The control id and the type of each header's message, into the header: kind is hl7, other (no HL7 message) or unread (it is not
/// there, it cannot be read, or it has no control id for an answer to name).
ClassMethod Bodies(ns As %String, heads As %DynamicArray, Output why As %String) [ Private ]
{
    Set why = ""
    Try {
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set iter = heads.%GetIterator()
        While iter.%GetNext(.i, .h) {
            Set class = h.class, h.kind = "other"
            Continue:class=""
            If '$DATA(is(class)) { Try { Set is(class) = $CLASSMETHOD(class, "%Extends", "EnsLib.HL7.Message") } Catch inner { Set is(class) = 0 } }
            Continue:'is(class)
            Set h.kind = "unread"
            Try {
                // Concurrency 0: no lock in a namespace that is not Shutter's.
                Set message = $CLASSMETHOD(class, "%OpenId", h.body, 0)
                If $ISOBJECT(message) {
                    Set control = $EXTRACT($ZSTRIP(message.GetValueAt("1:10"), "<>W"), 1, 200)
                    If control '= "" Set h.control = control, h.type = $EXTRACT(message.GetValueAt("1:9.1") _ "^" _ message.GetValueAt("1:9.2"), 1, 16), h.kind = "hl7"
                }
            } Catch inner {
                Set h.kind = "unread"
            }
        }
    } Catch ex {
        Set why = ex.DisplayString()
    }
}

/// The next answers on the feed, oldest first, each {"id", "at", "code", "control", "from"}: what was sent to the item, or, for a service,
/// what it sent on; one message that went to two targets counts once. The MSA is read by position, as AckMatch.ReadAck does it: that
/// class need not be in this namespace. last and more as SentAfter has them, up to bound.
ClassMethod AnswersAfter(ns As %String, feed As %String, after As %Integer, bound As %Integer, Output last As %Integer, Output more As %Boolean, Output why As %String) As %DynamicArray [ Private ]
{
    Set out = [], last = after, more = 0, why = "", most = ..#BATCH, n = 0
    Set to = $SELECT((bound - after) > ..#SPAN: after + ..#SPAN, 1: bound)
    Try {
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP ? ID, Type, TimeCreated, SourceConfigName, TargetConfigName, MessageBodyClassName, MessageBodyId FROM Ens.MessageHeader WHERE ID > ? AND ID <= ? AND (TargetConfigName = ? OR (SourceConfigName = ? AND SourceBusinessType = 1)) ORDER BY ID", most, after, to, feed, feed)
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
        While rs.%Next() {
            Set n = n + 1, last = rs.%Get("ID"), class = rs.%Get("MessageBodyClassName"), body = rs.%Get("MessageBodyId")
            Continue:(rs.%Get("Type")=2)||(class="")||(body="")||$DATA(done(class, body))
            Set done(class, body) = ""
            If '$DATA(is(class)) { Try { Set is(class) = $CLASSMETHOD(class, "%Extends", "EnsLib.HL7.Message") } Catch inner { Set is(class) = 0 } }
            Continue:'is(class)
            Set (code, control) = ""
            Try {
                Set message = $CLASSMETHOD(class, "%OpenId", body, 0)
                If $ISOBJECT(message) {
                    // The MSA is among the first few segments of an acknowledgement; a result with a thousand has none.
                    For i = 2:1:20 {
                        Set segment = message.GetSegmentAt(i)
                        Quit:'$ISOBJECT(segment)
                        If segment.GetValueAt(0) = "MSA" Set code = $ZCONVERT($ZSTRIP(segment.GetValueAt(1), "<>W"), "U"), control = $EXTRACT($ZSTRIP(segment.GetValueAt(2), "<>W"), 1, 200) Quit
                    }
                }
            } Catch inner {
                Set (code, control) = ""
            }
            Set from = $SELECT($ZCONVERT(rs.%Get("TargetConfigName"), "U") = $ZCONVERT(feed, "U"): rs.%Get("SourceConfigName"), 1: feed)
            Do out.%Push({"id": (last), "at": (rs.%Get("TimeCreated")), "code": (code), "control": (control), "from": (from)})
        }
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
        Set:n<most last = to
        Set more = (last < bound)
    } Catch ex {
        Set why = ex.DisplayString()
    }
    Quit out
}

/// The headers a session sent to the item, at most fifty: the deliveries of one message, and in a session that sent several, of each.
ClassMethod SessionHeads(ns As %String, session As %String, item As %String) As %List [ Private ]
{
    Set out = ""
    If session = "" Quit ""
    Try {
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 50 ID FROM Ens.MessageHeader WHERE SessionId = ? AND TargetConfigName = ? ORDER BY ID DESC", session, item)
        While rs.%Next() { Set out = out _ $LISTBUILD(rs.%Get("ID")) }
    } Catch ex {
        Set out = ""
    }
    Quit out
}

/// The engine's warnings of a second answer on the item's connection since a log row. top: the newest row now; with "" nothing is
/// counted and it is only looked up. at: when the last one was.
ClassMethod Discarded(ns As %String, item As %String, ByRef top As %String, Output at As %String) As %Integer [ Private ]
{
    Set n = 0, at = "", from = top
    Try {
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT MAX(ID) AS M FROM Ens_Util.Log")
        If rs.%SQLCODE < 0 Quit
        Set newest = 0
        If rs.%Next() Set newest = +rs.%Get("M")
        If from '= "" {
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT COUNT(*) AS N, MAX(TimeLogged) AS T FROM Ens_Util.Log WHERE ID > ? AND ID <= ? AND ConfigName = ? AND Text LIKE 'Discarding data found in buffer before HL7 send%'", from, newest, item)
            If rs.%SQLCODE < 0 Quit
            If rs.%Next() Set n = +rs.%Get("N"), at = rs.%Get("T")
        }
        Set top = newest
    } Catch ex {
        Set n = 0
    }
    Quit n
}

/// The service in front of the feed: the feed itself when it is one, else the item an answer came from, else a service of the running
/// production that names the feed among its targets; "" when none can be told. stock: "yes" for an HL7 service of IRIS's own or one
/// made from it, whose unset settings have the values of its class.
ClassMethod ServiceOf(ns As %String, feed As %String, from As %String, Output stock As %String) As %String [ Private ]
{
    Set (service, stock, found) = ""
    Try {
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set production = ##class(Ens.Director).GetActiveProductionName()
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, Name, ClassName FROM Ens_Config.Item WHERE Production = ? AND Enabled = 1", production)
        While rs.%Next() {
            Set name = rs.%Get("Name"), class = rs.%Get("ClassName"), is = 0
            Try { Set is = $CLASSMETHOD(class, "%Extends", "Ens.BusinessService") } Catch inner { Set is = 0 }
            Continue:'is
            If name = feed Set service = name, found = class Quit
            If name = from Set service = name, found = class
            Continue:service'=""
            Set item = ##class(Ens.Config.Item).%OpenId(rs.%Get("ID"), 0)
            Continue:'$ISOBJECT(item)
            For i = 1:1:item.Settings.Count() {
                Set one = item.Settings.GetAt(i)
                If (one.Name = "TargetConfigNames") && (("," _ $REPLACE(one.Value, ", ", ",") _ ",") [ ("," _ feed _ ",")) Set service = name, found = class
            }
        }
        If found '= "", $CLASSMETHOD(found, "%Extends", "EnsLib.HL7.Service.Standard") Set stock = "yes"
    } Catch ex {
        Set (service, stock) = ""
    }
    Quit service
}

/// A query on Shutter's own tables. One that fails is an error of ours, never an empty answer.
ClassMethod Select(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, sql, args...)
    If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The sent messages could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message))
    Quit rs
}

ClassMethod Check(sqlcode As %Integer, what As %String) [ Private ]
{
    If sqlcode < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "A sent message could not be " _ what _ ": SQLCODE " _ sqlcode))
}

/// A time some seconds before another, both as "2026-11-05T08:00:00.000Z", so they compare as text.
ClassMethod Ago(iso As %String, seconds As %Numeric) As %String
{
    Quit ##class(Shutter.Util.Time).PlusMillis(iso, -seconds * 1000)
}

/// The engine's "2026-11-05 08:00:00.000" as that form, and back. Both are UTC.
ClassMethod Iso(engine As %String) As %String
{
    If engine = "" Quit ""
    Quit $TRANSLATE($PIECE(engine, "."), " ", "T") _ "." _ $EXTRACT($PIECE(engine, ".", 2) _ "000", 1, 3) _ "Z"
}

ClassMethod Engine(iso As %String) As %String
{
    Quit $TRANSLATE(iso, "TZ", " ")
}

/// A time as a person in this place reads it: "09:12", with the day when it is another, "09:12 on 5 Nov".
ClassMethod Shown(iso As %String, now As %String) As %String
{
    If iso = "" Quit ""
    Try {
        Set local = ##class(%UTC).ConvertUTCtoLocal($EXTRACT(..Engine(iso), 1, 19)), today = ##class(%UTC).ConvertUTCtoLocal($EXTRACT(..Engine(now), 1, 19))
    } Catch ex {
        Set (local, today) = ..Engine(iso)
    }
    If $EXTRACT(local, 1, 10) = $EXTRACT(today, 1, 10) Quit $EXTRACT(local, 12, 16)
    Set day = $ZDATE($ZDATEH($EXTRACT(local, 1, 10), 3), 2)
    Quit $EXTRACT(local, 12, 16) _ " on " _ +day _ " " _ $PIECE(day, " ", 2)
}

/// Minutes in words: "4 hours", "90 minutes", "2 days".
ClassMethod Long(minutes As %Integer) As %String
{
    Set unit = $SELECT(minutes # 1440 = 0: "day", minutes # 60 = 0: "hour", 1: "minute")
    Set n = minutes \ $CASE(unit, "day": 1440, "hour": 60, : 1)
    Quit n _ " " _ unit _ $SELECT(n = 1: "", 1: "s")
}

/// A number, or null for "".
ClassMethod Number(o As %DynamicObject, key As %String, value As %String) [ Private ]
{
    Do o.%Set(key, value, $SELECT(value = "": "null", 1: "number"))
}

/// A text, or null for "".
ClassMethod Word(o As %DynamicObject, key As %String, value As %String) [ Private ]
{
    Do o.%Set(key, value, $SELECT(value = "": "null", 1: "string"))
}

}
