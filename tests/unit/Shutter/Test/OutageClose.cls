/// How an open outage moves on and closes, by table with no instance state where the judging is pure, and on the store for a
/// close from the poll: the state table, the quiet clock, every header in one place, the close's words, a linked case judged
/// from its own delivery header, the alerts' kinds, the pause's end and the overdue line.
Class Shutter.Test.OutageClose Extends %UnitTest.TestCase
{

Parameter RECEIVER = "Unit Close Receiver";

/// The rows a test broke, put back before its own are taken away (Shutter.Test.BrokenRow).
Property Broken As Shutter.Test.BrokenRow [ InitialExpression = {##class(Shutter.Test.BrokenRow).%New()} ];

Method OnBeforeOneTest() As %Status
{
    Do ..Clean()
    Quit $$$OK
}

Method OnAfterOneTest() As %Status
{
    Do ..Clean()
    Quit $$$OK
}

Method Clean()
{
    Do ..Broken.PutBack()
    Set name = ..#RECEIVER
    &sql(DELETE FROM Shutter_Store.OutageEvent WHERE OutageId IN (SELECT ID FROM Shutter_Store.Outage WHERE Receiver = :name))
    &sql(DELETE FROM Shutter_Store.Outage WHERE Receiver = :name)
    &sql(DELETE FROM Shutter_Store.ReceiverReading WHERE Receiver = :name)
    &sql(DELETE FROM Shutter_Store.CaseEvent WHERE "Case" IN (SELECT ID FROM Shutter_Store."Case" WHERE Receiver = :name))
    &sql(DELETE FROM Shutter_Store."Case" WHERE Receiver = :name)
}

Method Close() As %String [ Private ]
{
    Quit "Shutter.Operation.OutageClose"
}

Method Entry() As %DynamicObject [ Private ]
{
    Quit {"name": (..#RECEIVER), "watch": {"namespace": ($NAMESPACE), "item": "Unit Close Out"}, "runbook": "start the listener", "call": "the on-call", "approvers": ["a person"]}
}

/// A poll's facts for Next: connected and OK, quiet or not, on the path asked.
Method Facts(state As %String, retry As %String, quiet As %Boolean, quietSince As %String = "", word As %String = "connected", status As %String = "OK", reading As %String = "healthy") As %DynamicObject [ Private ]
{
    Set f = {"state": (state), "reading": (reading), "retry": (retry), "stayConnected": "-1", "status": (status), "word": (word), "quietSince": (quietSince), "openedAt": "2026-11-08T01:00:00Z", "drainStartedAt": "", "settleMinutes": 10}
    Do f.%Set("quiet", quiet, "boolean")
    Quit f
}

/// The retry path leaves open only by draining, and an active delivery at the head doesn't stop it: the facts carry no head.
Method TestRetryPathDrains()
{
    Set c = ..Close(), now = "2026-11-08T01:05:00Z"
    Set n = $CLASSMETHOD(c, "Next", ..Facts("open", "unlimited", 0), now)
    Do $$$AssertEquals(n.to, "draining", "connected and OK, a backlog still queued: draining")
    Do $$$AssertEquals(n.drainStartedAt, now, "the drain's clock starts")
    Set n = $CLASSMETHOD(c, "Next", ..Facts("open", "unlimited", 1, "2026-11-08T01:04:00Z", "disconnected", "Retry", "down"), now)
    Do $$$AssertEquals(n.to, "open", "quiet but down: the retry path never closes from open")
    For reading = "refusing", "not_answering" {
        Set n = $CLASSMETHOD(c, "Next", ..Facts("open", "unlimited", 0, "", "connected", "OK", reading), now)
        Do $$$AssertEquals(n.to, "open", "connected and OK while " _ reading _ ": not draining")
    }
    Set n = $CLASSMETHOD(c, "Next", ..Facts("open", "unlimited", 0, "", "connected", "Error"), now)
    Do $$$AssertEquals(n.to, "open", "Status Error: not draining")
    Set f = ..Facts("open", "unlimited", 0), f.stayConnected = 0
    Set n = $CLASSMETHOD(c, "Next", f, now)
    Do $$$AssertEquals(n.to, "open", "StayConnected 0 is the no-retry path: never draining")
    Set f = ..Facts("open", "unlimited", 0), f.stayConnected = ""
    Set n = $CLASSMETHOD(c, "Next", f, now)
    Do $$$AssertEquals(n.to, "open", "StayConnected unread is the no-retry path: never draining")
    Set f = ..Facts("open", "unlimited", 1, "2026-11-08T01:04:55Z", "disconnected", "Retry", "cant_tell"), f.stayConnected = ""
    Set n = $CLASSMETHOD(c, "Next", f, now)
    Do $$$AssertEquals(n.to, "closing", "and it leaves open on two quiet polls, whatever the adapter reads")
    Set f = ..Facts("open", "unlimited", 0), f.stayConnected = ""
    Set n = $CLASSMETHOD(c, "Next", f, "2026-11-08T01:10:00Z")
    Do $$$AssertEquals(n.to, "needs_person", "with the busy feed's clock")
}

/// Two quiet polls at least 4 s apart close the drain; one, or two too close, don't.
Method TestTwoQuietPollsClose()
{
    Set c = ..Close(), now = "2026-11-08T01:05:10Z"
    Set n = $CLASSMETHOD(c, "Next", ..Facts("draining", "unlimited", 1), now)
    Do $$$AssertEquals(n.to, "draining", "the first quiet poll")
    Do $$$AssertEquals(n.quietSince, now, "starts the quiet clock")
    Set n = $CLASSMETHOD(c, "Next", ..Facts("draining", "unlimited", 1, "2026-11-08T01:05:08Z"), now)
    Do $$$AssertEquals(n.to, "draining", "two quiet polls 2 s apart are not enough")
    Set n = $CLASSMETHOD(c, "Next", ..Facts("draining", "unlimited", 1, "2026-11-08T01:05:05Z"), now)
    Do $$$AssertEquals(n.to, "closing", "two quiet polls 5 s apart")
    Set n = $CLASSMETHOD(c, "Next", ..Facts("draining", "unlimited", 0, "2026-11-08T01:05:05Z"), now)
    Do $$$AssertEquals(n.to, "draining", "the queue moved again")
    Do $$$AssertEquals(n.quietSince, "", "and the quiet clock starts again")
}

/// A dirty read during the drain goes back to open with both clocks reset.
Method TestDirtyDrainReopens()
{
    Set c = ..Close(), now = "2026-11-08T01:06:00Z"
    For row = "disconnected:Retry:down", "connected:Retry:cant_tell", "connected:Error:cant_tell", "connected:OK:refusing", "connected:OK:not_answering", "mixed:OK:cant_tell" {
        Set f = ..Facts("draining", "unlimited", 1, "2026-11-08T01:05:00Z", $PIECE(row, ":", 1), $PIECE(row, ":", 2), $PIECE(row, ":", 3))
        Set f.drainStartedAt = "2026-11-08T01:04:00Z"
        Set n = $CLASSMETHOD(c, "Next", f, now)
        Do $$$AssertEquals(n.to, "open", "dirty: " _ row)
        Do $$$AssertEquals(n.quietSince, "", "quiet clock reset: " _ row)
        Do $$$AssertEquals(n.drainStartedAt, "", "drain clock reset: " _ row)
    }
}

/// The no-retry path closes on two quiet polls whatever Status and AdapterState read, and a busy feed goes to a person.
Method TestNoRetryPath()
{
    Set c = ..Close(), now = "2026-11-08T01:05:10Z"
    For retry = "none", "bounded", "unknown" {
        Set n = $CLASSMETHOD(c, "Next", ..Facts("open", retry, 1, "2026-11-08T01:05:05Z", "disconnected", "Error", "cant_tell"), now)
        Do $$$AssertEquals(n.to, "closing", retry _ ": quiet twice, disconnected and Error")
        Set n = $CLASSMETHOD(c, "Next", ..Facts("open", retry, 0, "", "connected", "OK", "cant_tell"), now)
        Do $$$AssertEquals(n.to, "open", retry _ ": never draining")
    }
    Set n = $CLASSMETHOD(c, "Next", ..Facts("open", "none", 0), "2026-11-08T01:09:59Z")
    Do $$$AssertEquals(n.to, "open", "a busy feed before settle_minutes")
    Set n = $CLASSMETHOD(c, "Next", ..Facts("open", "none", 0), "2026-11-08T01:10:00Z")
    Do $$$AssertEquals(n.to, "needs_person", "a busy feed at settle_minutes")
    Do $$$AssertTrue(n.why [ "busy feed", "says so")
    Set n = $CLASSMETHOD(c, "Next", ..Facts("open", "unlimited", 0, "", "disconnected", "Retry", "down"), "2026-11-08T02:00:00Z")
    Do $$$AssertEquals(n.to, "open", "the retry path stays open while down, however long")
    Set f = ..Facts("draining", "unlimited", 0), f.drainStartedAt = "2026-11-08T01:00:00Z", f.settleMinutes = 1
    Set n = $CLASSMETHOD(c, "Next", f, "2026-11-08T01:00:59Z")
    Do $$$AssertEquals(n.to, "draining", "draining before settle_minutes")
    Set n = $CLASSMETHOD(c, "Next", f, "2026-11-08T01:01:00Z")
    Do $$$AssertEquals(n.to, "needs_person", "draining at settle_minutes")
}

/// A poll that could not read the engine judges nothing.
Method TestUnknownJudgesNothing()
{
    Set c = ..Close()
    For state = "open", "draining" {
        Set n = $CLASSMETHOD(c, "Next", ..Facts(state, "none", 1, "2026-11-08T01:00:00Z", "connected", "OK", "unknown"), "2026-11-08T03:00:00Z")
        Do $$$AssertEquals(n.to, state, state _ " stays")
        Do $$$AssertEquals(n.quietSince, "", "and the quiet run starts again")
    }
}

Method TestQuiet()
{
    Set c = ..Close()
    Set f = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "head": ""}
    Do $$$AssertTrue($CLASSMETHOD(c, "Quiet", f), "queue 0, no head")
    Set f.head = 41
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Quiet", f), "a head message")
    Set f.head = "", f.queue = 1
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Quiet", f), "something queued")
    Set f.queue = ""
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Quiet", f), "a queue not read")
    Set f.queue = 0, f.enabled = 0
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Quiet", f), "the item disabled")
    Set f.enabled = 1, f.productionState = "not running"
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Quiet", f), "the production stopped")
    Set f.productionState = "running", f.answer = "unknown"
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Quiet", f), "a failed read")
}

/// Where each header goes: Completed counted, and every other status in one list with its reason.
Method TestDisposition()
{
    Set c = ..Close()
    For row = "Completed::-:completed", "Queued::queued:-", "Delivered::queued:-", "Error:never_opened:refused:error", "Error:reached_receiver:reached:error", "Error:unknown:reached:error", "Error:no_rows:reached:error", "Suspended::refused:suspended", "Aborted::refused:other", "Discarded::refused:other", "Deferred::refused:other", "Created::refused:other", ":unknown:refused:other" {
        Set d = $CLASSMETHOD(c, "Disposition", $PIECE(row, ":", 1), $PIECE(row, ":", 2))
        Do $$$AssertEquals($SELECT(d.list = "": "-", 1: d.list), $PIECE(row, ":", 3), "list " _ row)
        Do $$$AssertEquals($SELECT(d.count = "": "-", 1: d.count), $PIECE(row, ":", 4), "count " _ row)
    }
    Do $$$AssertTrue($CLASSMETHOD(c, "Disposition", "Aborted", "").reason [ "Aborted", "a person's act is named with its status word")
    Do $$$AssertTrue($CLASSMETHOD(c, "Disposition", "Error", "never_opened").reason [ "no set gate in this build", "nothing offered without a set gate")
    Do $$$AssertTrue($CLASSMETHOD(c, "Disposition", "Error", "reached_receiver").reason [ "check its screen", "the receiver's screen")
}

/// Every header of the window is in exactly one place.
Method TestSortPlacesEveryHeaderOnce()
{
    Set c = ..Close()
    Set rows = []
    Set statuses = $LISTBUILD("Completed", "Completed", "Suspended", "Aborted", "Error", "Error", "Queued")
    Set attempts = $LISTBUILD("", "", "", "", "never_opened", "reached_receiver", "")
    For i = 1:1:$LISTLENGTH(statuses) {
        Set h = {"headerId": (100 + i), "controlId": ("C" _ i), "timeCreated": "2026-11-08 01:00:00.000", "status": ($LIST(statuses, i)), "attempts": ($LIST(attempts, i)), "patient": {"id": "", "authority": ""}}
        Do h.%Set("moreThanOnce", (i = 2), "boolean")
        Do rows.%Push(h)
    }
    Set s = $CLASSMETHOD(c, "Sort", {"answer": "ok", "rows": (rows)})
    Do $$$AssertEquals(s.settled.%ToJSON(), "{""completed"":2,""suspended"":1,""error"":2,""other"":1}", "the settled counts")
    Do $$$AssertEquals(s.lists.queued.%Size(), 1, "one still queued")
    Do $$$AssertEquals(s.lists.offered.%Size(), 0, "nothing offered")
    Do $$$AssertEquals(s.lists.reached.%Size(), 1, "one may be at the receiver")
    Do $$$AssertEquals(s.lists.refused.%Size(), 3, "the Suspended, the Aborted and the never-opened Error")
    Do $$$AssertEquals(s.lists.refused.%Get(1).status, "Aborted", "the Aborted header listed with its word")
    Do $$$AssertEquals(s.moreThanOnce.%ToJSON(), "[102]", "the Completed header that may have gone twice")
    Set total = s.settled.completed + s.lists.queued.%Size() + s.lists.reached.%Size() + s.lists.refused.%Size()
    Do $$$AssertEquals(total, rows.%Size(), "every header once")
    Set s = $CLASSMETHOD(c, "Sort", {"answer": "unknown", "why": "no"})
    Do $$$AssertEquals(s.lists.refused.%Size(), 0, "an unread window lists nothing")
}

Method Words(errors As %Integer = 0, open As %Integer = 0, why As %String = "") As %DynamicObject [ Private ]
{
    Set w = {"why": (why), "unreadWhy": "", "errors": (errors), "openCases": (open), "completed": 6, "suspended": 0, "other": 0, "queued": 0, "moreThanOnce": [], "drainedAt": "03:13:00", "recoveredAt": "03:12:01"}
    Do w.%Set("unread", 0, "boolean"), w.%Set("truncated", 0, "boolean")
    Quit w
}

/// The close's verdict: closed only with no Error header and nothing queued; an Error header never closes unread by a person.
Method TestCloseWords()
{
    Set c = ..Close()
    Set r = $CLASSMETHOD(c, "CloseWords", ..Words())
    Do $$$AssertEquals(r.to, "closed", "only Completed: closed")
    Do $$$AssertTrue(r.outcome [ "The engine's connection recovered at 03:12:01. Delivery backlog drained at 03:13:00.", "the return words")
    Do $$$AssertTrue(r.outcome [ "6 deliveries Completed", "the count")
    Do $$$AssertNotTrue(r.outcome [ "Verified", "never verified")
    Set r = $CLASSMETHOD(c, "CloseWords", ..Words(5))
    Do $$$AssertEquals(r.to, "needs_person", "Error headers: a person")
    Do $$$AssertEquals(r.outcome, "5 messages failed and were not offered; a person reads the trace.", "the words")
    Set r = $CLASSMETHOD(c, "CloseWords", ..Words(1))
    Do $$$AssertEquals(r.outcome, "1 message failed and was not offered; a person reads the trace.", "one")
    Set r = $CLASSMETHOD(c, "CloseWords", ..Words(0, 2))
    Do $$$AssertEquals(r.to, "closed", "open cases don't hold the transport outage open")
    Do $$$AssertEquals($EXTRACT(r.outcome, 1, 65), "Transport outage closed. 2 delivery exceptions still need review.", "never green over open work")
    Set r = $CLASSMETHOD(c, "CloseWords", ..Words(0, 1))
    Do $$$AssertTrue(r.outcome [ "1 delivery exception still needs review.", "one exception")
    Set w = ..Words(), w.suspended = 1, w.completed = 5
    Do w.moreThanOnce.%Push(41)
    Set r = $CLASSMETHOD(c, "CloseWords", w)
    Do $$$AssertEquals(r.to, "closed", "an AE in the drain closes as settled")
    Do $$$AssertTrue(r.outcome [ "1 was Suspended and still needs action", "and says so")
    Do $$$AssertTrue(r.outcome [ "Header 41 may have reached the receiver more than once.", "the header that may have gone twice")
    Set w = ..Words(), w.queued = 1
    Do $$$AssertEquals($CLASSMETHOD(c, "CloseWords", w).to, "open", "queued again at the close: a dirty read")
    Set w = ..Words(3, 0, "a busy feed: messages keep failing and the queue is never empty"), w.queued = 2
    Set r = $CLASSMETHOD(c, "CloseWords", w)
    Do $$$AssertEquals(r.to, "needs_person", "a busy feed goes to a person, queue or no queue")
    Do $$$AssertTrue(r.outcome [ "A busy feed" && (r.outcome [ "3 messages failed and were not offered"), r.outcome)
    Set w = ..Words(), w.unread = 1, w.unreadWhy = "no such namespace"
    Do $$$AssertEquals($CLASSMETHOD(c, "CloseWords", w).to, "needs_person", "headers not read: never closed")
    Set w = ..Words(), w.truncated = 1
    Do $$$AssertEquals($CLASSMETHOD(c, "CloseWords", w).to, "needs_person", "headers not all read: never closed")
    Set w = ..Words(1700, 0), w.truncated = 1, w.suspended = 20, w.other = 3
    Set r = $CLASSMETHOD(c, "CloseWords", w)
    Do $$$AssertEquals(r.outcome, "1723 messages of the window did not complete, more than one close reads (1000): a person reads the trace.", "with how many there are")
    Set w = ..Words()
    For i = 1:1:300 { Do w.moreThanOnce.%Push(i) }
    Set r = $CLASSMETHOD(c, "CloseWords", w)
    Do $$$AssertTrue(r.outcome [ "Header 10 may have reached the receiver more than once. So may 290 more.", "ten named, the rest counted")
    Do $$$AssertTrue($LENGTH(r.outcome) < 4000, "so the outcome fits its field: " _ $LENGTH(r.outcome))
}

/// Where the rows are not all of the window, the counts are the engine's own, never the number of rows read.
Method TestSortCountsWhatItDidNotList()
{
    Set rows = [{"headerId": "1", "controlId": "", "timeCreated": "", "status": "Error", "attempts": "never_opened", "moreThanOnce": false, "patient": {"id": "", "authority": ""}}]
    Set read = {"answer": "ok", "completed": 12000, "moreThanOnce": ["7"], "rows": (rows), "truncated": false, "counts": [{"status": "Completed", "n": 12000}, {"status": "Error", "n": 1500}, {"status": "Suspended", "n": 2}, {"status": "Queued", "n": 4}]}
    Set s = $CLASSMETHOD(..Close(), "Sort", read)
    Do $$$AssertEquals(s.settled.%ToJSON(), "{""completed"":12000,""suspended"":0,""error"":1,""other"":0}", "all read: the Completed counted, the rest by row")
    Do $$$AssertEquals(s.moreThanOnce.%ToJSON(), "[""7""]", "with the one that may have gone twice")
    Do read.%Set("truncated", 1, "boolean")
    Set s = $CLASSMETHOD(..Close(), "Sort", read)
    Do $$$AssertEquals(s.settled.completed _ "/" _ s.settled.error _ "/" _ s.settled.suspended _ "/" _ s.queued, "12000/1500/2/4", "not all read: the engine's counts")
}

/// Completes the headers made for TestNoHeaderIsMissedWhileItCompletes one after another, in a job of its own, once told to.
ClassMethod CompleteInTurn(item As %String)
{
    For i = 1:1:1000 { Quit:$DATA(^Shutter.Test.OutageClose("go"))  Hang 0.01 }
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM Ens.MessageHeader WHERE TargetConfigName = ? AND Status = 1 ORDER BY ID", item), n = 0
    While rs.%Next() { Set n = n + 1, id(n) = rs.%Get("ID") }
    For i = 1:1:n {
        Set sc = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Ens.MessageHeader SET Status = 9 WHERE ID = ?", id(i))
        Hang 0.002
    }
    Set ^Shutter.Test.OutageClose("done") = n
}

/// A close at a busy receiver: messages complete while it reads. Each is listed as it was or counted as Completed, never neither.
Method TestNoHeaderIsMissedWhileItCompletes()
{
    Set item = ..Entry().watch.item, stamp = $ZDATETIME($ZTIMESTAMP, 3, 1, 3), all = 600
    Set from = $TRANSLATE($EXTRACT(stamp, 1, 19), " ", "T") _ "Z"
    Kill ^Shutter.Test.OutageClose
    For i = 1:1:all {
        Set h = ##class(Ens.MessageHeader).%New()
        Set h.TargetConfigName = item, h.SourceConfigName = "Unit Close In", h.TimeCreated = stamp, h.Type = 1, h.Resent = 0, h.Status = 1
        Do h.%Save()
        Set made(h.%Id()) = ""
    }
    Job ..CompleteInTurn(item)
    Set least = all, reads = 0, moving = 0, until = $ZHOROLOG + 30, ^Shutter.Test.OutageClose("go") = 1
    For {
        Set done = $DATA(^Shutter.Test.OutageClose("done"))
        Set w = ##class(Shutter.Operation.OutageClose).WindowHeaders($NAMESPACE, item, from, from), reads = reads + 1
        Set sum = w.rows.%Size() + w.completed
        Set:sum<least least = sum
        Set:(w.completed>0)&&(w.completed<all) moving = moving + 1
        Quit:done||($ZHOROLOG>until)
    }
    Set id = "" For { Set id = $ORDER(made(id)) Quit:id=""  Do ##class(Ens.MessageHeader).%DeleteId(id) }
    Kill ^Shutter.Test.OutageClose
    Do $$$AssertTrue(moving > 3, reads _ " reads, " _ moving _ " of them while messages completed")
    Do $$$AssertEquals(least, all, "no read lost one")
}

/// The limit itself: a thousand messages that did not complete are read whole, and one more goes to a person with its number.
Method TestTheLimitOfOneClose()
{
    Set item = ..Entry().watch.item, stamp = $ZDATETIME($ZTIMESTAMP, 3, 1, 3), most = $PARAMETER("Shutter.Operation.OutageClose", "MAXHEADERS")
    Set from = $TRANSLATE($EXTRACT(stamp, 1, 19), " ", "T") _ "Z"
    For i = 1:1:(most + 1) {
        Set h = ##class(Ens.MessageHeader).%New()
        Set h.TargetConfigName = item, h.SourceConfigName = "Unit Close In", h.TimeCreated = stamp, h.Type = 1, h.Resent = 0, h.Status = 8
        Do h.%Save()
        Set made(h.%Id()) = ""
        If i >= most Set read(i) = ##class(Shutter.Operation.OutageClose).WindowHeaders($NAMESPACE, item, from, from)
    }
    Set id = "" For { Set id = $ORDER(made(id)) Quit:id=""  Do ##class(Ens.MessageHeader).%DeleteId(id) }
    For i = most, most + 1 {
        Set s = $CLASSMETHOD(..Close(), "Sort", read(i))
        Do $$$AssertEquals(s.truncated, (i > most), i _ " that did not complete")
        Do $$$AssertEquals(s.settled.error, i, "counted")
        Set w = ..Words(s.settled.error), w.truncated = s.truncated, w.offered = 3
        Set c = $CLASSMETHOD(..Close(), "CloseWords", w)
        Do $$$AssertEquals(c.to, $SELECT(i > most: "needs_person", 1: "offered"), "to: " _ $EXTRACT(c.outcome, 1, 100))
    }
}

/// A busy receiver's window: twelve thousand messages delivered around the three that never reached it. Every one is
/// counted, the three are read, and the close is the one a quiet receiver gets.
Method TestABusyWindowIsReadWhole()
{
    Set item = ..Entry().watch.item, stamp = $ZDATETIME($ZTIMESTAMP, 3, 1, 3)
    For i = 1:1:12030 {
        Set h = ##class(Ens.MessageHeader).%New()
        Set h.TargetConfigName = item, h.SourceConfigName = "Unit Close In", h.TimeCreated = stamp, h.Type = 1, h.Resent = 0
        Set h.Status = $SELECT(i # 4010: 9, 1: 8)
        Do h.%Save()
        Set h.SessionId = h.%Id()
        Do h.%Save()
        Set made(h.%Id()) = ""
        If (h.Status = 8) || (i = 600) {
            Set row = ##class(Ens.Util.Log).%New()
            Set row.Type = 2, row.SessionId = h.%Id(), row.MessageId = h.%Id(), row.ConfigName = item, row.TimeLogged = stamp
            Set row.Text = "ERROR <Ens>" _ $SELECT(i = 600: "ErrTCPTerminatedReadTimeoutExpired: TCP Read timeout (30) expired waiting for response message on 127.0.0.1:7202", 1: "ErrOutConnectExpired: TCP Connect timeout period (5) expired for 127.0.0.1:7202")
            Do row.%Save()
            Set logged(row.%Id()) = ""
            If i = 600 Set twice = h.%Id()
        }
    }
    Set from = $TRANSLATE($EXTRACT(stamp, 1, 19), " ", "T") _ "Z"
    Set began = $ZHOROLOG
    Set read = ##class(Shutter.Operation.OutageClose).WindowHeaders($NAMESPACE, item, from, from)
    Set took = $ZHOROLOG - began
    Set s = $CLASSMETHOD(..Close(), "Sort", read)
    Set id = "" For { Set id = $ORDER(made(id)) Quit:id=""  Do ##class(Ens.MessageHeader).%DeleteId(id) }
    Set id = "" For { Set id = $ORDER(logged(id)) Quit:id=""  Do ##class(Ens.Util.Log).%DeleteId(id) }
    Do $$$AssertEquals(read.answer, "ok", "the window was read: " _ read.%Get("why"))
    Do $$$AssertEquals(s.truncated, 0, "and all of it")
    Do $$$AssertEquals(s.settled.completed _ "/" _ s.settled.error, "12027/3", "with the numbers the engine has, in " _ $FNUMBER(took, "", 2) _ " s")
    Do $$$AssertEquals(s.moreThanOnce.%Size() _ "/" _ s.moreThanOnce.%Get(0), "1/" _ $GET(twice), "and the one Completed after an attempt that wrote")
    Set w = ..Words(s.settled.error), w.completed = s.settled.completed, w.truncated = s.truncated, w.offered = 3
    Do $$$AssertEquals($CLASSMETHOD(..Close(), "CloseWords", w).to, "offered", "so the three are listed for a person")
}

Method Link(state As %String, kind As %String, code As %String = "", custody As %String = "", ack As %String = "") As %DynamicObject [ Private ]
{
    Set c = {"state": (state), "failureKind": (kind), "failureReasonCode": (code), "deliveryHeader": "77", "deliveryCustody": (custody), "deliveryStatus": "", "effectiveAck": (ack), "words": "the shared sentence"}
    Do c.%Set("identity", 0, "boolean")
    Quit c
}

/// Membership is no authority: only an engine delivery failure whose own header reads Completed, at an established level.
Method TestLinkVerdict()
{
    Set c = ..Close()
    Set v = $CLASSMETHOD(c, "LinkVerdict", ..Link("blocked", "delivery_failed", "", "delivered", "connection"))
    Do $$$AssertTrue(v.resolve, "a QueueWaitAlert case whose header completed")
    Set v = $CLASSMETHOD(c, "LinkVerdict", ..Link("escalated", "uncertain_outcome", "", "delivered", "application"))
    Do $$$AssertTrue(v.resolve, "an uncertain outcome, escalated, completed")
    Set v = $CLASSMETHOD(c, "LinkVerdict", ..Link("blocked", "delivery_failed", "ack_AE", "delivered", "connection"))
    Do $$$AssertNotTrue(v.resolve, "an application ACK failure stays")
    Do $$$AssertTrue(v.decided && (v.reason [ "ack_AE"), "known before the engine is read")
    Set v = $CLASSMETHOD(c, "LinkVerdict", ..Link("blocked", "rejected", "", "delivered", "connection"))
    Do $$$AssertNotTrue(v.resolve, "a content refusal stays")
    Set v = $CLASSMETHOD(c, "LinkVerdict", ..Link("blocked", "unmappable", "", "delivered", "connection"))
    Do $$$AssertNotTrue(v.resolve, "an unmappable message stays")
    Set l = ..Link("blocked", "delivery_failed", "", "delivered", "connection"), l.identity = 1
    Do $$$AssertNotTrue($CLASSMETHOD(c, "LinkVerdict", l).resolve, "an identity exception stays")
    For state = "awaiting_approval", "approved", "executing", "verifying" {
        Set v = $CLASSMETHOD(c, "LinkVerdict", ..Link(state, "delivery_failed", "", "delivered", "connection"))
        Do $$$AssertNotTrue(v.resolve, state _ ": under a person's review")
        Do $$$AssertNotTrue(v.finished, state _ " is listed open")
    }
    For state = "detected", "investigating", "gated" {
        Do $$$AssertNotTrue($CLASSMETHOD(c, "LinkVerdict", ..Link(state, "delivery_failed", "", "delivered", "connection")).resolve, state _ ": the workflow's")
    }
    Set v = $CLASSMETHOD(c, "LinkVerdict", ..Link("blocked", "delivery_failed", "", "delivered", "not_established"))
    Do $$$AssertNotTrue(v.resolve, "GetReply off: not established")
    Do $$$AssertEquals(v.reason, "the shared sentence", "and the sentence goes with it")
    For custody = "settled", "engine", "unreadable" {
        Set v = $CLASSMETHOD(c, "LinkVerdict", ..Link("blocked", "delivery_failed", "", custody, ""))
        Do $$$AssertNotTrue(v.resolve, "its own header reads " _ custody _ ": linked by time, not resolved")
        Do $$$AssertTrue(v.reason [ "77", "names its own header")
    }
    Set v = $CLASSMETHOD(c, "LinkVerdict", ..Link("blocked", "delivery_failed"))
    Do $$$AssertNotTrue(v.decided, "not decided before the engine is read")
    For state = "resolved", "failed" {
        Set v = $CLASSMETHOD(c, "LinkVerdict", ..Link(state, "delivery_failed"))
        Do $$$AssertTrue(v.finished && 'v.resolve, state _ ": finished, nothing to do")
    }
}

Method TestAlertKind()
{
    Set c = ..Close()
    Do $$$AssertEquals($CLASSMETHOD(c, "AlertKind", "QueueWaitAlert: Message Header Id '37' queued for config item 'Unit Out' with priority 'Async' has been queued for more than 30 seconds"), "QueueWaitAlert", "queue wait")
    Do $$$AssertEquals($CLASSMETHOD(c, "AlertKind", "QueueCountAlert: Queue count of '3' exceeded for host 'Unit Out'"), "QueueCountAlert", "queue count")
    Do $$$AssertEquals($CLASSMETHOD(c, "AlertKind", "ERROR <Ens>ErrOutConnectExpired: TCP Connect timeout period (5) expired for 127.0.0.1:7712"), "AlertOnError", "an error raised as an alert")
    Do $$$AssertEquals($CLASSMETHOD(c, "AlertKind", "InactivityTimeout of 60 seconds exceeded for 'Unit Out'"), "InactivityTimeout", "inactivity")
    Do $$$AssertEquals($CLASSMETHOD(c, "AlertKind", "FEHLER <Ens>ErrOutConnectExpired: TCP Verbindungstimeout (5) ist abgelaufen"), "AlertOnError", "the same from an IRIS in German")
    Do $$$AssertEquals($CLASSMETHOD(c, "AlertKind", "something else"), "alert", "anything else")
    Do $$$AssertEquals($CLASSMETHOD(c, "AlertKind", "Error in the feed"), "alert", "a site's own words")
}

Method TestMoreThanOnce()
{
    Set c = ..Close()
    Set timeout = {"text": "ERROR <Ens>ErrTCPTerminatedReadTimeoutExpired: TCP Read timeout (30) expired waiting for terminator SegTerminator", "messageId": "41"}
    Set lost = {"text": "ERROR <Ens>ErrOutConnectionLost: TCP Write/Read lost connection during HL7 Read", "messageId": "41"}
    Set connect = {"text": "ERROR <Ens>ErrOutConnectExpired: TCP Connect timeout period (5) expired for 127.0.0.1:7711", "messageId": "41"}
    Do $$$AssertTrue($CLASSMETHOD(c, "MoreThanOnce", "Completed after 2 retries", [(timeout)]), "a read timeout before the completion")
    Do $$$AssertTrue($CLASSMETHOD(c, "MoreThanOnce", "", [(connect), (lost)]), "a lost read, whatever the description")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "MoreThanOnce", "Completed after 3 retries", [(connect), (connect)]), "only failed connects: it went once")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "MoreThanOnce", "", []), "no rows")
}

Method TestPauseOverAndOverdue()
{
    Set c = ..Close()
    Do $$$AssertTrue($CLASSMETHOD(c, "PauseOver", "2026-11-08T06:00:00Z", "2026-11-08T06:00:00Z"), "at the date")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "PauseOver", "2026-11-08T06:00:00Z", "2026-11-08T05:59:59Z"), "before it")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "PauseOver", "not a date", "2026-11-08T05:59:59Z"), "a date that doesn't read never ends by itself")
    Do $$$AssertTrue($CLASSMETHOD(c, "Overdue", "2026-11-08T01:00:00Z", "", "open", "2026-11-08T02:00:00Z", 60), "at 60 minutes")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Overdue", "2026-11-08T01:00:00Z", "", "open", "2026-11-08T01:59:59Z", 60), "before")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Overdue", "2026-11-08T01:00:00Z", "2026-11-08T02:00:00Z", "open", "2026-11-08T03:00:00Z", 60), "once")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Overdue", "2026-11-08T01:00:00Z", "", "closed", "2026-11-08T03:00:00Z", 60), "never on a closed row")
}

/// The poll's change on the store: the state and version move with an event, fields land, a stale copy gives up quietly, and
/// closed lets a new outage open.
Method TestAdvance()
{
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "down", "a test", "unit", .o), "opened")
    Set id = o.%Id()
    Do $$$AssertStatusOK(o.Advance("draining", "the engine is delivering", "unit", {"DrainStartedAt": "2026-11-08T01:00:00Z"}, , .moved), "draining")
    Do $$$AssertTrue(moved, "it moved")
    Do $$$AssertEquals(o.Version, 2, "the version with the state")
    Do $$$AssertStatusOK(o.Advance("draining", "", "unit", {"QuietSince": "2026-11-08T01:00:05Z"}, , .moved), "a field alone")
    Do $$$AssertEquals(o.Version, 2, "no state, no version")
    &sql(UPDATE Shutter_Store.Outage SET State = 'open', Version = 3 WHERE ID = :id)
    Do $$$AssertStatusOK(o.Advance("closing", "quiet", "unit", , , .moved), "a stale copy gives up quietly")
    Do $$$AssertNotTrue(moved, "and doesn't move")
    Do $$$AssertEquals(o.State, "open", "the copy reads the store")
    Do $$$AssertStatusOK(o.Advance("closing", "quiet", "unit", , , .moved), "closing")
    Do $$$AssertStatusOK(o.Advance("closed", "drained", "unit", {"Outcome": "Delivery backlog drained.", "ListRefused": [{"headerId": 9}], "LinkedCases": [{"caseId": "C-1"}]}, , .moved), "closed from closing")
    Set j = o.ToJSON()
    Do $$$AssertEquals(j.state, "closed", "closed")
    Do $$$AssertEquals(j.outcome, "Delivery backlog drained.", "outcome")
    Do $$$AssertEquals(j.lists.refused.%Get(0).headerId, 9, "a list")
    Do $$$AssertEquals(j.linkedCases.%Get(0).caseId, "C-1", "the linked cases")
    Do $$$AssertTrue(j.closedAt '= "", "the time")
    Do $$$AssertNotTrue($ISOBJECT(##class(Shutter.Store.Outage).ActiveFor(..#RECEIVER)), "no longer active")
    Set kinds = ""
    Set events = ##class(Shutter.Store.OutageEvent).Of(id), iter = events.%GetIterator()
    While iter.%GetNext(.i, .e) { Set kinds = kinds _ $SELECT(kinds = "": "", 1: ",") _ e.kind }
    Do $$$AssertEquals(kinds, "opened,draining,closing,closed", "closed only from closing")
    Do $$$AssertStatusOK(o.Advance("open", "again", "unit", , , .moved), "a closed row never changes")
    Do $$$AssertNotTrue(moved, "nothing moved")
}

/// Down on purpose until a date: the poll brings it back to open at the date, with the set no longer withheld.
Method TestPausedByDate()
{
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "down", "a test", "unit", .o), "opened")
    Do $$$AssertStatusOK(o.Pause("2030-01-01T00:00:00Z", "a person"), "paused")
    Do $$$AssertStatusOK(##class(Shutter.Operation.OutageClose).Step(o, ..Entry(), {}, "down", "2026-11-08T01:00:00Z"), "a poll before the date")
    Do $$$AssertEquals(o.State, "paused", "still paused")
    Do $$$AssertStatusOK(##class(Shutter.Operation.OutageClose).Step(o, ..Entry(), {}, "down", "2030-01-01T00:00:01Z"), "a poll after it")
    Set j = o.ToJSON()
    Do $$$AssertEquals(j.state, "open", "open again")
    Do $$$AssertEquals(j.set.status, "not_computed", "the set no longer withheld")
    Do $$$AssertEquals(j.%GetTypeOf("pausedUntil"), "null", "the date cleared")
}

/// A no-retry outage closes from the poll on the store: two quiet polls, every header of the window read (none here), the
/// linked cases judged, and an exception left open with its owner.
Method TestNoRetryClosesWithOpenCases()
{
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .o), "opened")
    Do ..AddCase("rejected", "", "escalated")
    Do ..AddCase("delivery_failed", "ack_AE", "blocked")
    Do ..AddCase("delivery_failed", "", "awaiting_approval")
    Set facts = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "head": "", "retry": "none", "stayConnected": "-1", "status": "Error", "adapterState": "1 job disconnected"}
    Set now = ##class(Shutter.Util.Time).NowUTC()
    Do $$$AssertStatusOK(##class(Shutter.Operation.OutageClose).Step(o, ..Entry(), facts, "cant_tell", now), "the first quiet poll")
    Do $$$AssertEquals(o.State, "open", "one quiet poll is not enough")
    Do $$$AssertTrue(o.QuietSince '= "", "the quiet clock started")
    Do $$$AssertStatusOK(##class(Shutter.Operation.OutageClose).Step(o, ..Entry(), facts, "cant_tell", ##class(Shutter.Util.Time).PlusMillis(now, 5000)), "the second, 5 s on")
    Set j = o.ToJSON()
    Do $$$AssertEquals(j.state, "closed", "closed, whatever Status and AdapterState read")
    Do $$$AssertEquals(j.set.status, "not_computed", "set.status")
    // The set gate is in the build: the unit test's item is in no running production, so the set says why it was not computed.
    Do $$$AssertTrue(j.set.reason '= "", "set.reason says why: " _ j.set.reason)
    Do $$$AssertEquals(j.openCases.%Size(), 3, "three exceptions still open")
    Do $$$AssertEquals(j.linkedCases.%Size(), 3, "three linked")
    Do $$$AssertEquals(j.openCases.%Get(0).owner, "a person", "with their owner")
    Do $$$AssertEquals($EXTRACT(j.outcome, 1, 65), "Transport outage closed. 3 delivery exceptions still need review.", j.outcome)
    Set kinds = ""
    Set events = ##class(Shutter.Store.OutageEvent).Of(o.%Id()), iter = events.%GetIterator()
    While iter.%GetNext(.i, .e) { Set kinds = kinds _ $SELECT(kinds = "": "", 1: ",") _ e.kind }
    Do $$$AssertEquals(kinds, "opened,closing,closed", "through closing")
    Set name = ..#RECEIVER
    &sql(SELECT COUNT(*) INTO :resolved FROM Shutter_Store."Case" WHERE Receiver = :name AND State = 'resolved')
    Do $$$AssertEquals(resolved, 0, "none resolved by membership")
}

/// More cases than one close judges: the finished ones among them never hide the open ones after them.
Method TestCasesPastTheOnesJudgedAreCounted()
{
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .o), "opened")
    Set most = $PARAMETER("Shutter.Operation.OutageClose", "MAXCASES")
    For i = 1:1:most { Do ..AddCase("delivery_failed", "", "resolved") }
    Set now = ##class(Shutter.Util.Time).PlusMillis(##class(Shutter.Util.Time).NowUTC(), 5000)
    Set linked = ##class(Shutter.Operation.OutageClose).Linked(o, now)
    Set listed = 2 * most
    Do $$$AssertEquals(linked.linked.%Size() _ "/" _ linked.open.%Size(), most _ "/0", "as many as one close judges, all finished")
    For i = 1:1:3 { Do ..AddCase("delivery_failed", "", "escalated") }
    Set linked = ##class(Shutter.Operation.OutageClose).Linked(o, now)
    Do $$$AssertEquals(linked.linked.%Size(), most, "no more are judged")
    Do $$$AssertEquals(linked.open.%Size(), 3, "the three open ones after them are listed")
    Do $$$AssertEquals(linked.more, 0, "and none is left uncounted")
    Set o.State = "open", facts = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "head": "", "retry": "none", "stayConnected": "-1", "status": "Error", "adapterState": "1 job disconnected"}
    Do ##class(Shutter.Operation.OutageClose).Step(o, ..Entry(), facts, "cant_tell", now)
    Do ##class(Shutter.Operation.OutageClose).Step(o, ..Entry(), facts, "cant_tell", ##class(Shutter.Util.Time).PlusMillis(now, 5000))
    Do $$$AssertTrue(o.ToJSON().outcome [ " 3 delivery exceptions still need review", "and the outcome says so: " _ o.ToJSON().outcome)
    // More open ones than the outage lists: the rest are in the number.
    For i = 1:1:listed { Do ..AddCase("delivery_failed", "", "escalated") }
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .p), "opened again")
    Do $$$AssertStatusOK(p.Advance("closing", "queue 0 on two polls", "unit"), "closing")
    Set later = ##class(Shutter.Util.Time).PlusMillis(##class(Shutter.Util.Time).NowUTC(), 5000)
    Do ##class(Shutter.Operation.OutageClose).Step(p, ..Entry(), facts, "cant_tell", later)
    Do $$$AssertTrue(p.Outcome [ (" " _ (listed + 3) _ " delivery exceptions still need review"), "all of them counted: " _ p.Outcome)
}

/// Cases read in part never close an outage as if there were no more of them, and a case whose identity question can't be read is
/// not one without a question.
Method TestCasesReadInPartNeedAPerson()
{
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .o), "opened")
    Do $$$AssertStatusOK(o.Advance("closing", "queue 0 on two polls", "unit"), "closing")
    Do ..AddCase("rejected", "", "escalated"), ..AddCase("rejected", "", "escalated")
    Set name = ..#RECEIVER
    &sql(SELECT MIN(ID) INTO :first FROM Shutter_Store."Case" WHERE Receiver = :name)
    Set facts = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "head": "", "retry": "none", "stayConnected": "-1", "status": "Error", "adapterState": "1 job disconnected"}
    Set now = ##class(Shutter.Util.Time).PlusMillis(##class(Shutter.Util.Time).NowUTC(), 5000)
    Do ..Broken.Break("Shutter.Store.Case", first)
    Do ##class(Shutter.Operation.OutageClose).Step(o, ..Entry(), facts, "cant_tell", now)
    Do ..Broken.PutBack()
    Do $$$AssertEquals(o.State, "needs_person", "not closed: " _ o.Outcome)
    Do $$$AssertTrue(o.Outcome [ "cases of this outage could not all be read, so more may need review", "and why: " _ o.Outcome)
    Set case = ##class(Shutter.Store.Case).%OpenId(first)
    Set case.FailureKind = "delivery_failed"
    Do $$$AssertStatusOK(##class(Shutter.Store.GateDecision).Create(case, "", "proposal", "1", "block", [{"check": "identity", "result": "block", "reason_code": "PATIENT_MISMATCH"}], "made up", .d), "a question of identity")
    Do $$$AssertTrue(##class(Shutter.Operation.OutageClose).OpenReason(case, "") [ "identity is open on it", "read: said")
    Do ..Broken.Break("Shutter.Store.GateDecision", d.%Id())
    Set reason = ##class(Shutter.Operation.OutageClose).OpenReason(case, "")
    Do ..Broken.PutBack()
    Do ##class(Shutter.Store.GateDecision).%DeleteId(d.%Id())
    Do $$$AssertTrue(reason [ "identity is open on it could not be read", "not read: said too: " _ reason)
}

/// A message counts once, whatever Shutter sent of it: the first send of a run failed and a second approval sent all three. The
/// window holds Shutter's own headers beside the messages' then, and the card says nothing of a fourth.
Method TestEachMessageCountsOnce()
{
    Set item = "Unit Close Out", error = 8, completed = ##class(Ens.DataType.MessageStatus).DisplayToLogical("Completed"), made = ""
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .o), "opened")
    For status = error, error, error, error, completed {
        Set h = ##class(Ens.MessageHeader).%New()
        Set h.SourceConfigName = "Unit Close In", h.TargetConfigName = item, h.Status = status, h.TimeCreated = $ZDATETIME($ZTIMESTAMP, 3, 1, 3)
        Do $$$AssertStatusOK(h.%Save(), "a header")
        Set made = made _ $LISTBUILD(h.%Id())
    }
    // Three messages, then the first run's sends: the second message's failed, the first's went.
    Set one = $LIST(made, 1), two = $LIST(made, 2), three = $LIST(made, 3), failed = $LIST(made, 4), went = $LIST(made, 5)
    Set run = "R" _ o.%Id() _ "-1"
    Do ..Sent(o, run, 1, one, went, "completed"), ..Sent(o, run, 2, two, failed, "failed"), ..Sent(o, run, 3, three, "", "stopped")
    Set facts = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "head": "", "retry": "none", "stayConnected": "-1", "status": "OK", "adapterState": "1 job connected"}
    Do $$$AssertStatusOK(o.Advance("closing", "read again", "unit"), "read again")
    Do $$$AssertStatusOK(##class(Shutter.Operation.OutageClose).Step(o, ..Entry(), facts, "cant_tell", ##class(Shutter.Util.Time).PlusMillis(##class(Shutter.Util.Time).NowUTC(), 2000)), "the close")
    Do $$$AssertEquals(o.ToJSON().settled.%ToJSON(), "{""completed"":0,""suspended"":0,""error"":3,""other"":0}", "three messages, Shutter's sends beside them")
    Do $$$AssertTrue(o.Outcome [ "3 messages failed", "and so the outcome: " _ o.Outcome)
    Set first = ##class(Shutter.API.Outages).One(o).words.first
    Do $$$AssertTrue((first [ "0 deliveries Completed; Shutter sent 1 again, each new header Completed; 1 failed when Shutter sent it again and still needs action; 1 not sent and still needs action.") && '(first [ "ended in Error"), "before the second approval: " _ first)
    // The second approval sends Shutter's own failed header in its message's place.
    Do ..Sent(o, run _ "0", 1, failed, "999999991", "completed"), ..Sent(o, run _ "0", 2, three, "999999992", "completed")
    Do $$$AssertStatusOK(o.Advance("closed", "done", "unit"), "the run is done")
    Set words = ##class(Shutter.API.Outages).One(o).words
    Do $$$AssertTrue((words.first [ "Shutter sent 3 again, each new header Completed.") && '(words.first [ "ended in Error"), "after it: " _ words.first)
    Do $$$AssertTrue(words.do [ "nothing more for this outage", "and nothing to do: " _ words.do)
    Set id = o.%Id()
    &sql(DELETE FROM Shutter_Store.ResendRecord WHERE OutageId = :id)
    For i = 1:1:$LISTLENGTH(made) { Do ##class(Ens.MessageHeader).%DeleteId($LIST(made, i)) }
}

/// The same where the watched namespace has none of Shutter's classes, as one that is only watched need not: a run sent one message
/// and stopped, and a person's Read again reads the window, computes the set and counts each message once.
Method TestReadAgainWhereShutterIsNotMapped()
{
    Set ns = "USER", item = "Unit Close Out", completed = ##class(Ens.DataType.MessageStatus).DisplayToLogical("Completed")
    Do $$$AssertEquals(..Has(ns, "Ens.MessageHeader") _ ..Has(ns, "Shutter.Util.EngineRead"), "10", ns _ " has the engine's classes and none of Shutter's")
    Set entry = ..Entry(), entry.watch.namespace = ns
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(entry, "cant_tell", "a test", "unit", .o), "opened")
    // Two messages that failed, and Shutter's send of the first.
    Set made = ..HeadersIn(ns, item, $LISTBUILD(8, 8, completed))
    Do $$$AssertEquals($LISTLENGTH(made), 3, "three headers in " _ ns)
    Set run = "R" _ o.%Id() _ "-1", old = ##class(Shutter.Util.Time).PlusMillis(##class(Shutter.Util.Time).NowUTC(), -120000)
    Do ..Sent(o, run, 1, $LIST(made, 1), $LIST(made, 3), "completed"), ..Sent(o, run, 2, $LIST(made, 2), "", "stopped")
    Set stale = {"SetStatus": "not_computed", "SetReason": "as the run left it", "SetComputedAt": (old), "Approval": ({"id": (run), "by": "unit"}.%ToJSON())}
    Do $$$AssertStatusOK(o.Advance("needs_person", "the run stopped", "unit", stale), "with a person after the run")
    Do $$$AssertStatusOK(o.ReadAgain("unit"), "Read again")
    Set facts = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "head": "", "retry": "none", "stayConnected": "-1", "status": "OK", "adapterState": "1 job connected"}, threw = ""
    Try {
        Do $$$AssertStatusOK(##class(Shutter.Operation.OutageClose).Step(o, entry, facts, "cant_tell", ##class(Shutter.Util.Time).PlusMillis(##class(Shutter.Util.Time).NowUTC(), 2000)), "the next poll")
    } Catch ex {
        Set threw = ex.DisplayString()
    }
    Do $$$AssertEquals(threw, "", "nothing is raised")
    Do $$$AssertTrue((o.ReadAgainAt = "") && (o.SetComputedAt '= old) && (o.SetReason '= "as the run left it"), "the set is read again: " _ o.SetStatus _ " " _ o.SetReason)
    Do $$$AssertEquals(o.ToJSON().settled.%ToJSON(), "{""completed"":0,""suspended"":0,""error"":2,""other"":0}", "two messages, Shutter's send beside them")
    Set id = o.%Id()
    &sql(DELETE FROM Shutter_Store.ResendRecord WHERE OutageId = :id)
    Do ..HeadersGone(ns, made)
}

/// Whether a namespace has a class. Like the two below it only touches the engine's own there.
ClassMethod Has(ns As %String, class As %String) As %Boolean
{
    New $NAMESPACE
    Set $NAMESPACE = ns
    Quit ##class(%Dictionary.CompiledClass).%ExistsId(class)
}

/// Headers to an item in a namespace, one per status: their ids.
ClassMethod HeadersIn(ns As %String, item As %String, statuses As %List) As %List
{
    New $NAMESPACE
    Set $NAMESPACE = ns, made = "", ptr = 0
    While $LISTNEXT(statuses, ptr, status) {
        Set h = ##class(Ens.MessageHeader).%New()
        Set h.SourceConfigName = "Unit Close In", h.TargetConfigName = item, h.Status = status, h.TimeCreated = $ZDATETIME($ZTIMESTAMP, 3, 1, 3)
        If $SYSTEM.Status.IsOK(h.%Save()) Set made = made _ $LISTBUILD(h.%Id())
    }
    Quit made
}

ClassMethod HeadersGone(ns As %String, made As %List)
{
    New $NAMESPACE
    Set $NAMESPACE = ns, ptr = 0
    While $LISTNEXT(made, ptr, id) { Do ##class(Ens.MessageHeader).%DeleteId(id) }
}

/// One row of an approved run.
Method Sent(o As Shutter.Store.Outage, run As %String, position As %Integer, origin As %String, new As %String, state As %String) [ Private ]
{
    Set row = ##class(Shutter.Store.ResendRecord).%New()
    Set row.RunId = run, row.Position = position, row.OutageId = o.%Id(), row.Namespace = o.Namespace, row.Item = o.Item
    Set row.OriginHeaderId = origin, row.NewHeaderId = new, row.State = state, row.ApprovedBy = "appr1"
    Do $$$AssertStatusOK(row.%Save(), "the ledger: " _ state)
}

/// A row left in closing (the close's save never came) is closed again by the next poll, which reads everything again.
Method TestRowLeftInClosingClosesOnTheNextPoll()
{
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .o), "opened")
    Do $$$AssertStatusOK(o.Advance("closing", "queue 0 on two polls", "unit", , , .moved), "closing, and the close never ran")
    Do ..AddCase("rejected", "", "escalated")
    Set facts = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "head": "", "retry": "none", "stayConnected": "-1", "status": "Error", "adapterState": "1 job disconnected"}
    Set now = ##class(Shutter.Util.Time).NowUTC()
    Do $$$AssertStatusOK(##class(Shutter.Operation.OutageClose).Step(o, ..Entry(), facts, "cant_tell", now), "the next poll")
    Set j = o.ToJSON()
    Do $$$AssertEquals(j.state, "closed", "closed from closing by the next poll")
    Do $$$AssertEquals(j.openCases.%Size(), 1, "the case judged")
    // The set gate is in the build: the unit test's item is in no running production, so the set says why it was not computed.
    Do $$$AssertTrue(j.set.reason '= "", "set.reason says why: " _ j.set.reason)
    Set kinds = ""
    Set events = ##class(Shutter.Store.OutageEvent).Of(o.%Id()), iter = events.%GetIterator()
    While iter.%GetNext(.i, .e) { Set kinds = kinds _ $SELECT(kinds = "": "", 1: ",") _ e.kind }
    Do $$$AssertEquals(kinds, "opened,closing,closed", "one closing, then closed")
}

/// A header queued again at the close sends the row back to open before any linked case is judged.
Method TestQueuedAtTheCloseJudgesNoCase()
{
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .o), "opened")
    Do $$$AssertStatusOK(o.Advance("closing", "queue 0 on two polls", "unit", , , .moved), "closing")
    Do ..AddCase("rejected", "", "escalated")
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.SourceConfigName = "Unit Close In", h.TargetConfigName = "Unit Close Out", h.Status = ##class(Ens.DataType.MessageStatus).DisplayToLogical("Queued")
    Set h.TimeCreated = $ZDATETIME($ZTIMESTAMP, 3, 1, 3)
    Do $$$AssertStatusOK(h.%Save(), "a header queued at the item")
    Set sc = ##class(Shutter.Operation.OutageClose).Close(o, ..Entry(), {}, ##class(Shutter.Util.Time).NowUTC(), "")
    Do ##class(Ens.MessageHeader).%DeleteId(h.%Id())
    Do $$$AssertStatusOK(sc, "the close")
    Set j = o.ToJSON()
    Do $$$AssertEquals(j.state, "open", "back to open: " _ j.state _ " " _ j.outcome)
    Do $$$AssertEquals(j.linkedCases.%Size(), 0, "no case judged")
    Do $$$AssertEquals(j.openCases.%Size(), 0, "and none listed")
}

/// With the set gate, messages that never reached the receiver are listed for a person and the row reads offered; without a
/// listed message the verdicts are as before.
Method TestOfferedWords()
{
    Set c = ..Close()
    Set w = ..Words(3), w.offered = 2
    Set r = $CLASSMETHOD(c, "CloseWords", w)
    Do $$$AssertEquals(r.to, "offered", "offered")
    Do $$$AssertEquals($PIECE(r.outcome, ".", 1), "3 messages failed; 2 never reached the receiver and are listed for a person", r.outcome)
    Do $$$AssertTrue(r.outcome [ "Shutter will not send these messages.", "Shutter sends nothing")
    // Where one approval sends them, nobody is told to send them by hand beside it.
    Do w.%Set("approvable", 1, "boolean")
    Set r = $CLASSMETHOD(c, "CloseWords", w)
    Do $$$AssertEquals(r.to, "offered", "offered")
    Do $$$AssertTrue('(r.outcome [ "will not send") && '(r.outcome [ "Message Viewer") && (r.outcome [ "listed for one approval"), "approvable: " _ r.outcome)
    // In shadow mode nothing can be approved; after a stop, once it is cleared.
    Set w.recovery = "recovery_shadow", r = $CLASSMETHOD(c, "CloseWords", w)
    Do $$$AssertTrue((r.outcome [ "listed for a person. Shutter will not send these messages.") && '(r.outcome [ "approval"), "shadow mode: " _ r.outcome)
    Set w.recovery = "recovery_stopped", r = $CLASSMETHOD(c, "CloseWords", w)
    Do $$$AssertTrue((r.outcome [ "once an approver has cleared the stop in Settings") && '(r.outcome [ "will not send"), "stopped: " _ r.outcome)
    Set w = ..Words(1), w.offered = 1
    Do $$$AssertTrue($CLASSMETHOD(c, "CloseWords", w).outcome [ "1 message failed; 1 never reached the receiver and is listed", "one")
    Set w = ..Words(3, 0, "a busy feed: messages keep failing and the queue is never empty"), w.offered = 2
    Do $$$AssertEquals($CLASSMETHOD(c, "CloseWords", w).to, "needs_person", "a busy feed still goes to a person")
    Set w = ..Words(0), w.offered = 0
    Do $$$AssertEquals($CLASSMETHOD(c, "CloseWords", w).to, "closed", "nothing failed: closed")
    Do $$$AssertTrue($CLASSMETHOD(c, "Disposition", "Error", "never_opened", "the production is not running").reason [ "not offered: the production is not running", "the set's own reason in the list")
}

/// An offered row: a message tried again sends it back to open with the set withdrawn; a person's row with read_again is
/// closed again by the poll, which clears the mark.
Method TestOfferedOnThePoll()
{
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .o), "opened")
    Do $$$AssertStatusOK(o.Advance("offered", "listed", "unit", {"SetStatus": "computed", "SetDigest": "d1", "SetComputedAt": (##class(Shutter.Util.Time).NowUTC()), "DrainedAt": (##class(Shutter.Util.Time).NowUTC()), "ListOffered": [{"headerId": "41", "controlId": "CA"}]}, , .moved), "offered")
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.SourceConfigName = "Unit Close In", h.TargetConfigName = "Unit Close Out", h.Status = ##class(Ens.DataType.MessageStatus).DisplayToLogical("Queued")
    Set h.TimeCreated = $ZDATETIME($ZTIMESTAMP, 3, 1, 3)
    Do $$$AssertStatusOK(h.%Save(), "a header queued at the item")
    Set facts = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 1, "head": "", "retry": "none", "stayConnected": "-1", "status": "OK", "adapterState": "1 job connected"}
    Set sc = ##class(Shutter.Operation.OutageClose).Step(o, ..Entry(), facts, "cant_tell", ##class(Shutter.Util.Time).NowUTC())
    Do ##class(Ens.MessageHeader).%DeleteId(h.%Id())
    Do $$$AssertStatusOK(sc, "the poll")
    Set j = o.ToJSON()
    Do $$$AssertEquals(j.state, "open", "back to open")
    Do $$$AssertEquals(j.set.status _ "/" _ j.set.reason, "not_computed/the engine is trying a message of the window again", "the set withdrawn")
    Do $$$AssertEquals(j.lists.offered.%Size() _ "/" _ j.set.%GetTypeOf("digest"), "0/null", "nothing reads as offered, and no digest to approve")
    Do $$$AssertEquals(j.%GetTypeOf("drainedAt"), "null", "and no backlog reads as drained while one is being tried")
    Do $$$AssertStatusOK(o.Advance("needs_person", "a person", "unit", , , .moved), "to a person")
    Do $$$AssertStatusOK(o.ReadAgain("unit"), "read_again")
    Do $$$AssertTrue(o.ReadAgainAt '= "", "marked")
    Set facts = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "head": "", "retry": "none", "stayConnected": "-1", "status": "OK", "adapterState": "1 job connected"}
    Do $$$AssertStatusOK(##class(Shutter.Operation.OutageClose).Step(o, ..Entry(), facts, "cant_tell", ##class(Shutter.Util.Time).NowUTC()), "the next poll")
    Do $$$AssertStatusOK(o.%Reload(), "read")
    Do $$$AssertEquals(o.ReadAgainAt, "", "the mark cleared")
    Do $$$AssertTrue(o.SetComputedAt '= "", "the set computed again")
    Do $$$AssertEquals(o.State, "closed", "nothing failed in the window: closed")
}

/// The time the backlog drained is the first close's: a set computed again each minute over the same quiet doesn't move it, and
/// a busy one takes it back.
Method TestTheDrainKeepsItsTime()
{
    Set c = ..Close(), t = "Shutter.Util.Time", now = $CLASSMETHOD(t, "NowUTC"), old = $CLASSMETHOD(t, "PlusMillis", now, -120000)
    Set quiet = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "head": "", "retry": "none", "stayConnected": "-1", "status": "OK", "adapterState": "1 job connected"}
    Set busy = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 3, "head": "", "retry": "none", "stayConnected": "-1", "status": "Error", "adapterState": "1 job disconnected"}
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .o), "opened")
    Do $$$AssertStatusOK(o.Advance("offered", "listed", "unit", {"SetStatus": "computed", "SetDigest": "d1", "SetComputedAt": (old), "DrainedAt": (old)}), "offered two minutes ago")
    Do $$$AssertStatusOK($CLASSMETHOD(c, "Step", o, ..Entry(), quiet, "cant_tell", now), "computed again")
    Do $$$AssertTrue(o.SetComputedAt '= old, "the set is of now")
    Do $$$AssertEquals(o.DrainedAt _ "/" _ o.WindowTo, old _ "/" _ now, "the drain keeps its time, the window goes on")
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .p), "opened again")
    Do $$$AssertStatusOK(p.Advance("needs_person", "a person", "unit", {"SetComputedAt": (old), "DrainedAt": (old)}), "with a person, drained")
    Do $$$AssertStatusOK($CLASSMETHOD(c, "Step", p, ..Entry(), busy, "cant_tell", now), "a queue again")
    Do $$$AssertEquals(p.State _ "/" _ p.DrainedAt, "needs_person/", "no longer drained")
    Set later = $CLASSMETHOD(t, "PlusMillis", now, 61000)
    Do $$$AssertStatusOK($CLASSMETHOD(c, "Step", p, ..Entry(), quiet, "cant_tell", later), "quiet a minute on")
    Do $$$AssertEquals(p.DrainedAt, later, "drained at the new time")
}

/// A close that couldn't read its window says so: no time of a drain, and nobody is told that there is nothing to do.
Method TestAnUnreadWindowIsNotDrained()
{
    Set entry = ..Entry(), entry.watch.namespace = "UTNOSUCH"
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(entry, "down", "a test", "unit", .o), "opened")
    Do $$$AssertStatusOK(o.Advance("closing", "queue 0 on two polls", "unit"), "closing")
    Set facts = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "head": "", "retry": "unlimited", "stayConnected": "-1", "status": "OK", "adapterState": "1 job connected"}
    Do $$$AssertStatusOK($CLASSMETHOD(..Close(), "Step", o, entry, facts, "healthy", ##class(Shutter.Util.Time).NowUTC()), "the close")
    Do $$$AssertEquals(o.State _ "/" _ o.DrainedAt, "needs_person/", "with a person, not drained: " _ o.Outcome)
    Set j = o.ToJSON()
    Set j.readings = {"retry": "unlimited", "failureTimeout": -1, "queue": 0, "reading": "healthy"}
    Set words = ##class(Shutter.API.Outages).Words(j, entry, {"setGate": true, "send": true})
    Do $$$AssertTrue('(words.first [ "drained at") && '(words.do [ "nothing to do"), "its card: " _ words.first _ " " _ words.do)
}

/// A person's row where no run was approved is computed again by the poll every minute: while the engine still tries
/// something of the window it stays with a person, its set and lists read as they are now, and no event is written; once
/// nothing is tried it moves on as a close does. A row whose approved run stopped waits for a person's Read again.
Method TestNeedsPersonComputedAgain()
{
    Set c = ..Close(), t = "Shutter.Util.Time"
    Do $$$AssertTrue($CLASSMETHOD(c, "Recomputes", "needs_person", ""), "no approval: computed again")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Recomputes", "needs_person", "{""id"":""R1-1""}"), "after an approved run: a person")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Recomputes", "offered", ""), "only a person's row")
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .o), "opened")
    Set now = $CLASSMETHOD(t, "NowUTC"), old = $CLASSMETHOD(t, "PlusMillis", now, -120000)
    Set stale = {"SetStatus": "not_computed", "SetReason": "the queue holds 4 messages: nothing is listed while anything is being tried", "SetComputedAt": (old), "ListQueued": [{"headerId": "311", "status": "Queued"}]}
    Do $$$AssertStatusOK(o.Advance("needs_person", "a busy feed", "unit", stale), "with a person, its set read two minutes ago")
    Set busy = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 3, "head": "", "retry": "none", "stayConnected": "-1", "status": "Error", "adapterState": "1 job disconnected"}
    Do $$$AssertStatusOK($CLASSMETHOD(c, "Step", o, ..Entry(), busy, "cant_tell", now), "a busy poll")
    Do $$$AssertEquals(o.State, "needs_person", "still busy: still with a person")
    Do $$$AssertTrue(o.SetComputedAt '= old, "its set read again")
    Do $$$AssertEquals(o.ToJSON().lists.queued.%Size(), 0, "the stale list read again")
    Set quiet = {"answer": "ok", "productionState": "running", "enabled": 1, "queue": 0, "head": "", "retry": "none", "stayConnected": "-1", "status": "OK", "adapterState": "1 job connected"}
    Do $$$AssertStatusOK($CLASSMETHOD(c, "Step", o, ..Entry(), quiet, "cant_tell", $CLASSMETHOD(t, "PlusMillis", now, 61000)), "a quiet poll a minute on")
    Do $$$AssertEquals(o.State, "closed", "nothing being tried and nothing failed: closed by itself")
    Set kinds = "", iter = ##class(Shutter.Store.OutageEvent).Of(o.%Id()).%GetIterator()
    While iter.%GetNext(, .e) { Set kinds = kinds _ $SELECT(kinds = "": "", 1: ",") _ e.kind }
    Do $$$AssertEquals(kinds, "opened,needs_person,closed", "the busy recompute wrote no event")
    // After an approved run stopped, nothing moves the row but a person.
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(..Entry(), "cant_tell", "a test", "unit", .p), "opened again")
    Set stale.Approval = {"id": "R9-1", "by": "unit"}.%ToJSON()
    Do $$$AssertStatusOK(p.Advance("needs_person", "the resend failed", "unit", stale), "with a person after a run")
    Do $$$AssertStatusOK($CLASSMETHOD(c, "Step", p, ..Entry(), quiet, "cant_tell", $CLASSMETHOD(t, "PlusMillis", now, 61000)), "a quiet poll")
    Do $$$AssertEquals(p.State _ "/" _ p.SetComputedAt, "needs_person/" _ old, "left for a person, its set as it was")
}

/// The reasons a linked case stays open, in plain words a person acts on.
Method TestLinkVerdictWords()
{
    Set c = ..Close()
    Do $$$AssertEquals($CLASSMETHOD(c, "LinkVerdict", ..Link("escalated", "unmappable")).reason, "Shutter has no resend of its own for this one message: a person decides on its case", "unmappable")
    Do $$$AssertEquals($CLASSMETHOD(c, "LinkVerdict", ..Link("blocked", "rejected")).reason, "the receiver refused what it says: a person reads the refusal on its case", "rejected")
    Do $$$AssertEquals($CLASSMETHOD(c, "LinkVerdict", ..Link("awaiting_approval", "delivery_failed")).reason, "its case waits on a person (awaiting approval)", "under review")
    For kind = "unmappable", "rejected", "withheld", "unreadable", "", "odd" {
        Set why = $CLASSMETHOD(c, "LinkVerdict", ..Link("escalated", kind)).reason
        Do $$$AssertTrue('(why [ "Completed header") && '(why [ "does not settle"), kind _ ": no jargon (" _ why _ ")")
    }
}

Method AddCase(kind As %String, code As %String, state As %String) [ Private ]
{
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.CaseId = "C-U" _ $INCREMENT(^||UnitCloseCase), c.OperationKey = "unit-close-" _ c.CaseId, c.Receiver = ..#RECEIVER
    Set c.FailureKind = kind, c.FailureReasonCode = code, c.State = state, c.SourceNamespace = $NAMESPACE
    Set c.OpenedAt = ##class(Shutter.Util.Time).NowUTC(), c.UpdatedAt = c.OpenedAt
    Do $$$AssertStatusOK(c.%Save(), "a case " _ kind _ " " _ code)
}

}
