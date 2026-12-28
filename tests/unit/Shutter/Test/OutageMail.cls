/// Shutter.Operation.OutageMail: which events mail, how often, an email the ten minutes held back, and an email that names no
/// patient, control id or result. The polls are run by hand at times the test gives, so nothing here waits for a clock. The
/// made-up receivers are in the stored profile for one test, and their outages and the mailer's marks go back after it.
Class Shutter.Test.OutageMail Extends %UnitTest.TestCase
{

/// The start of every test's clock.
Parameter START = "2026-12-28T10:00:00.000Z";

Property Lab As %String;

Property Ward As %String;

Property HadProfileRow As %Boolean;

Property SavedProfile As %String(MAXLEN = "");

Method OnBeforeOneTest(testname As %String) As %Status
{
    Set ..Lab = "Unit Mail Lab " _ $JOB, ..Ward = "Unit Mail Ward " _ $JOB
    Kill ^||OutageMailBefore
    Merge ^||OutageMailBefore = ^Shutter.OutageMail
    Kill ^Shutter.OutageMail
    Set row = ##class(Shutter.Store.SiteProfile).Row()
    Set ..HadProfileRow = $ISOBJECT(row), ..SavedProfile = $SELECT($ISOBJECT(row): row.Json, 1: "")
    Quit ..On(..Lab, ["open", "needs_person", "closed"])
}

Method OnAfterOneTest(testname As %String) As %Status
{
    For receiver = ..Lab, ..Ward {
        &sql(DELETE FROM Shutter_Store.OutageEvent WHERE OutageId IN (SELECT ID FROM Shutter_Store.Outage WHERE Receiver = :receiver))
        &sql(DELETE FROM Shutter_Store.Outage WHERE Receiver = :receiver)
    }
    Set row = ##class(Shutter.Store.SiteProfile).Row()
    If '..HadProfileRow {
        If $ISOBJECT(row) Do ##class(Shutter.Store.SiteProfile).%DeleteId(row.%Id())
    } ElseIf $ISOBJECT(row) {
        Set row.Json = ..SavedProfile
        Do row.%Save()
    }
    Kill ^Shutter.OutageMail
    Merge ^Shutter.OutageMail = ^||OutageMailBefore
    Kill ^||OutageMailBefore
    Quit $$$OK
}

/// The receiver in the stored profile, with an email for the states on names; no on, no mail block.
Method On(receiver As %String, on As %DynamicArray = "") As %Status
{
    Set p = ##class(Shutter.Store.SiteProfile).Current(), version = +p.version, keep = []
    Do p.%Remove("version")
    If $ISOBJECT(p.%Get("receivers")) {
        Set it = p.receivers.%GetIterator()
        While it.%GetNext(, .r) { Do:r.%Get("name")'=receiver keep.%Push(r) }
    }
    Set entry = {"name": (receiver), "category": "orders_results"}
    If $ISOBJECT(on) Set entry.mail = {"to": ["lab@example.org", "desk@example.org"], "on": (on)}
    Do keep.%Push(entry)
    Set p.receivers = keep
    Set row = ##class(Shutter.Store.SiteProfile).Row()
    If '$ISOBJECT(row) Set row = ##class(Shutter.Store.SiteProfile).%New(), row.Version = version
    Set row.Json = p.%ToJSON()
    Quit row.%Save()
}

/// A mailer whose first poll is behind it, so it reads what comes next.
Method Mailer() As Shutter.Test.FakeOutageMail
{
    Set m = ##class(Shutter.Test.FakeOutageMail).%New("Outage Mailer (unit test)")
    If $GET(^Shutter.OutageMail("mark")) = "" Do $$$AssertStatusOK(m.Poll(..At(-60)), "the first poll"), $$$AssertEquals(m.Sent.Count(), 0, "mails nothing")
    Quit m
}

/// The test's clock, minutes (and seconds) after its start.
ClassMethod At(minutes As %Integer, seconds As %Integer = 0) As %String
{
    Quit ##class(Shutter.Util.Time).PlusMillis(..#START, ((minutes * 60) + seconds) * 1000)
}

/// An outage of a receiver, opened through the store as Receiver Watch does.
Method Opened(receiver As %String) As Shutter.Store.Outage
{
    Do $$$AssertStatusOK(##class(Shutter.Store.Outage).Open(##class(Shutter.Store.SiteProfile).Receiver(receiver), "down", "a test", "unit test", .outage, .opened), "an outage of " _ receiver)
    Do $$$AssertEquals(opened, 1, "opened")
    Quit outage
}

/// Moves an outage on through the store, with its event.
Method Moved(outage As Shutter.Store.Outage, state As %String)
{
    Do $$$AssertStatusOK(outage.Advance(state, "a test", "unit test", , , .moved), "to " _ state)
    Do $$$AssertEquals(moved, 1, "moved")
}

/// Polls at a time and says what went out by then: one word per email, its state.
Method Poll(mailer As Shutter.Test.FakeOutageMail, at As %String, expected As %String, what As %String)
{
    Do mailer.Sent.Clear()
    Do $$$AssertStatusOK(mailer.Poll(at), "polled at " _ at)
    Set states = ""
    For i = 1:1:mailer.Sent.Count() { Set states = states _ $SELECT(states = "": "", 1: ",") _ $PIECE(mailer.Sent.GetAt(i), "|", 2) }
    Do $$$AssertEquals(states, expected, what)
}

/// What is held for a receiver: the outage's id, or "".
Method HeldFor(receiver As %String) As %String
{
    Quit $LISTGET($GET(^Shutter.OutageMail("held", receiver)), 1)
}

/// "A person is needed" inside the ten minutes is kept, and goes out once they are over, once.
Method TestHeldThenSent()
{
    Set m = ..Mailer(), o = ..Opened(..Lab)
    Do ..Poll(m, ..At(0), "open", "the outage opened")
    Do ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(3), "", "3 minutes: nothing yet")
    &sql(SELECT MAX(EventAt) INTO :at FROM Shutter_Store.OutageEvent WHERE OutageId = :o.%Id() AND Kind = 'needs_person')
    Do $$$AssertEquals($LISTTOSTRING($GET(^Shutter.OutageMail("held", ..Lab))), o.%Id() _ "," _ at, "it is held: the outage and the event's time")
    Do ..Poll(m, ..At(9, 59), "", "9:59: nothing yet")
    Do ..Poll(m, ..At(10), "needs_person", "10:00: the email")
    Do $$$AssertEquals(m.Sent.GetAt(1), ..Lab _ "|needs_person|" _ o.%Id() _ "|lab@example.org,desk@example.org", "about that outage, to its people")
    Do $$$AssertTrue(m.LastBody [ "it reads needs person", "as it reads now: " _ m.LastBody)
    Do $$$AssertEquals(..HeldFor(..Lab), "", "no longer held")
    Do ..Poll(m, ..At(10, 5), "", "10:05: not again")
    Do ..Poll(m, ..At(20, 5), "", "nor ten minutes later")
}

/// Closed before the ten minutes are over: nobody is told that a person is needed.
Method TestHeldThenClosed()
{
    Set m = ..Mailer(), o = ..Opened(..Lab)
    Do ..Poll(m, ..At(0), "open", "the outage opened")
    Do ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(3), "", "held")
    Do ..Moved(o, "closed")
    Do ..Poll(m, ..At(6), "", "closed inside the ten minutes: dropped, as before")
    Do ..Poll(m, ..At(10), "", "no email that a person is needed")
    Do $$$AssertEquals($DATA(^Shutter.OutageMail("held", ..Lab)), 0, "the entry is gone")
    Do ..Poll(m, ..At(20), "", "nor later")
}

/// Each receiver has its own ten minutes.
Method TestTwoReceivers()
{
    Do $$$AssertStatusOK(..On(..Ward, ["open", "needs_person"]), "a second receiver")
    Set m = ..Mailer(), lab = ..Opened(..Lab)
    Do ..Poll(m, ..At(0), "open", "the lab's outage")
    Set ward = ..Opened(..Ward)
    Do ..Poll(m, ..At(4), "open", "the ward's, 4 minutes later")
    Do ..Moved(lab, "needs_person"), ..Moved(ward, "needs_person")
    Do ..Poll(m, ..At(5), "", "both held")
    Do ..Poll(m, ..At(10), "needs_person", "at 10 one of them")
    Do $$$AssertEquals($PIECE(m.Sent.GetAt(1), "|", 1), ..Lab, "the lab's")
    Do $$$AssertEquals(..HeldFor(..Ward), ward.%Id(), "the ward's still held")
    Do ..Poll(m, ..At(13, 59), "", "at 13:59 none")
    Do ..Poll(m, ..At(14), "needs_person", "at 14 the other")
    Do $$$AssertEquals($PIECE(m.Sent.GetAt(1), "|", 1), ..Ward, "the ward's")
}

/// The item starts again between the event and the email: what is held is in the database.
Method TestHeldOverARestart()
{
    Set m = ..Mailer(), o = ..Opened(..Lab)
    Do ..Poll(m, ..At(0), "open", "the outage opened")
    Do ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(3), "", "held")
    Set m = ""
    Set again = ..Mailer()
    Do ..Poll(again, ..At(5), "", "a new job, inside the ten minutes")
    Do ..Poll(again, ..At(11), "needs_person", "the new job sends it")
}

/// Escalation Mail can't be handed the email: it is tried again at the next poll, and the engine is told each time.
Method TestHandOverFails()
{
    Set m = ..Mailer(), o = ..Opened(..Lab)
    Do ..Poll(m, ..At(0), "open", "the outage opened")
    Do ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(3), "", "held")
    Set m.Refuse = 1
    Do m.Sent.Clear()
    Set sc = m.Poll(..At(10))
    Do $$$AssertEquals(m.Sent.Count(), 0, "refused")
    Do $$$AssertStatusNotOK(sc, "the poll says so")
    Do $$$AssertTrue($SYSTEM.Status.GetErrorText(sc) [ ..Lab, "naming the receiver: " _ $SYSTEM.Status.GetErrorText(sc))
    Do $$$AssertEquals(..HeldFor(..Lab), o.%Id(), "still held")
    Do ..Poll(m, ..At(10, 5), "needs_person", "sent at the next poll")
    Do ..Poll(m, ..At(10, 10), "", "once")
}

/// An email that a person is needed, due at once but refused at the hand-over, is kept the same way. One about anything else
/// is not, as before.
Method TestAFirstHandOverFails()
{
    Set m = ..Mailer(), o = ..Opened(..Lab)
    Set m.Refuse = 1
    Do $$$AssertStatusNotOK(m.Poll(..At(0)), "the outage opened, and its email was refused")
    Do ..Poll(m, ..At(1), "", "that one is not tried again")
    Do ..Moved(o, "needs_person")
    Set m.Refuse = 2
    Do $$$AssertStatusNotOK(m.Poll(..At(2)), "a person is needed, refused too")
    Do $$$AssertEquals(m.Sent.Count() _ "|" _ ..HeldFor(..Lab), "0|" _ o.%Id(), "nothing went, and it is held")
    Do ..Poll(m, ..At(2, 5), "needs_person", "sent at the next poll")
    Do ..Poll(m, ..At(20), "", "once")
}

/// One receiver's refused email holds up no other's.
Method TestOneFailureStopsNoOther()
{
    Do $$$AssertStatusOK(..On(..Ward, ["open", "needs_person"]), "a second receiver")
    Set m = ..Mailer(), lab = ..Opened(..Lab), ward = ..Opened(..Ward)
    Do ..Poll(m, ..At(0), "open,open", "two outages")
    Do ..Moved(lab, "needs_person"), ..Moved(ward, "needs_person")
    Do ..Poll(m, ..At(3), "", "both held")
    Set m.Refuse = 1
    Do m.Sent.Clear()
    Do $$$AssertStatusNotOK(m.Poll(..At(10)), "the first is refused")
    Do $$$AssertEquals(m.Sent.Count() _ "|" _ $PIECE(m.Sent.GetAt(1), "|", 1), "1|" _ ..Ward, "the second went")
    Do $$$AssertEquals(..HeldFor(..Lab) _ "|" _ ..HeldFor(..Ward), lab.%Id() _ "|", "and only the first is still held")
    Do ..Poll(m, ..At(10, 5), "needs_person", "which goes at the next poll")
    Do $$$AssertEquals($PIECE(m.Sent.GetAt(1), "|", 1), ..Lab, "the lab's")
}

/// The site takes needs_person out of mail.on while the email is held: it is dropped.
Method TestNoLongerNamed()
{
    Set m = ..Mailer(), o = ..Opened(..Lab)
    Do ..Poll(m, ..At(0), "open", "the outage opened")
    Do ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(3), "", "held")
    Do $$$AssertStatusOK(..On(..Lab, ["open", "closed"]), "no longer named")
    Do ..Poll(m, ..At(10), "", "no email")
    Do $$$AssertEquals($DATA(^Shutter.OutageMail("held", ..Lab)), 0, "and nothing held")
    // Never named, and no mail block at all: nothing is held either.
    Do ..Moved(o, "closing"), ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(12), "", "a state mail.on does not name")
    Do $$$AssertEquals($DATA(^Shutter.OutageMail("held", ..Lab)), 0, "is not kept")
    Do $$$AssertStatusOK(..On(..Lab), "no mail block")
    Do ..Moved(o, "closing"), ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(13), "", "no email without one")
    Do $$$AssertEquals($DATA(^Shutter.OutageMail("held", ..Lab)), 0, "and nothing kept")
}

/// An older install: its marks have no held part, and one that never polled starts from now.
Method TestOlderMarks()
{
    Set o = ..Opened(..Lab)
    Do ..Moved(o, "needs_person")
    Set m = ##class(Shutter.Test.FakeOutageMail).%New("Outage Mailer (unit test)")
    Do ..Poll(m, ..At(0), "", "no mark: what is there already is not mailed")
    Do $$$AssertEquals($DATA(^Shutter.OutageMail("held")), 0, "or held")
    Do ..Poll(m, ..At(1), "", "nor at the next poll")
    // The marks of 1.5.x: the last event read and when an email last went, nothing held.
    Set ^Shutter.OutageMail("sent", ..Lab) = ..At(-30)
    Do ..Moved(o, "closing"), ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(2), "needs_person", "an event of its own goes at once")
    Do ..Poll(m, ..At(12), "", "once")
}

/// An email about something else starts the ten minutes again, and what is held waits for them.
Method TestAnotherEmailMeanwhile()
{
    Set m = ..Mailer(), o = ..Opened(..Lab)
    Do ..Poll(m, ..At(0), "open", "the outage opened")
    Do ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(3), "", "held")
    Do ..Moved(o, "open"), ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(10), "open", "the outage went back to open: its own email, and the ten minutes start again")
    Do ..Poll(m, ..At(19, 59), "", "nothing at 19:59")
    Do ..Poll(m, ..At(20), "needs_person", "the held one at 20:00")
    Do ..Poll(m, ..At(30), "", "once")
}

/// An event's own email that a person is needed takes the place of what is held.
Method TestItsOwnEmailDropsTheHeldOne()
{
    Set m = ..Mailer(), o = ..Opened(..Lab)
    Do ..Poll(m, ..At(0), "open", "the outage opened")
    Do ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(3), "", "held")
    Do ..Moved(o, "closing"), ..Moved(o, "needs_person")
    Do ..Poll(m, ..At(10), "needs_person", "one email for the two")
    Do $$$AssertEquals($DATA(^Shutter.OutageMail("held", ..Lab)), 0, "nothing held")
    Do ..Poll(m, ..At(20), "", "and none later")
}

/// One is held per receiver, the newest outage's.
Method TestTheNewestOutage()
{
    Set m = ..Mailer(), first = ..Opened(..Lab)
    Do ..Poll(m, ..At(0), "open", "the first outage")
    Do ..Moved(first, "needs_person")
    Do ..Poll(m, ..At(1), "", "held")
    Do ..Moved(first, "closed")
    Set second = ..Opened(..Lab)
    Do ..Moved(second, "needs_person")
    Do ..Poll(m, ..At(2), "", "the second needs a person too")
    Do $$$AssertEquals(..HeldFor(..Lab), second.%Id(), "the second is held")
    Do ..Poll(m, ..At(10), "needs_person", "one email")
    Do $$$AssertEquals($PIECE(m.Sent.GetAt(1), "|", 3), second.%Id(), "about the second")
}

/// What is held names an outage that is no longer there, or is now another receiver's (a store that was emptied): dropped.
Method TestHeldNamesNoOutage()
{
    Do $$$AssertStatusOK(..On(..Ward, ["needs_person"]), "a second receiver")
    Set m = ..Mailer(), ward = ..Opened(..Ward)
    Do ..Moved(ward, "needs_person")
    Do ..Poll(m, ..At(0), "needs_person", "the ward's own email")
    Set ^Shutter.OutageMail("held", ..Lab) = $LISTBUILD(ward.%Id(), ..At(0))
    Do ..Poll(m, ..At(1), "", "another receiver's outage: no email")
    Do $$$AssertEquals($DATA(^Shutter.OutageMail("held", ..Lab)), 0, "dropped")
    Set ^Shutter.OutageMail("held", ..Lab) = $LISTBUILD("999999999", ..At(0))
    Do ..Poll(m, ..At(2), "", "no such outage: no email")
    Do $$$AssertEquals($DATA(^Shutter.OutageMail("held", ..Lab)), 0, "dropped")
}

/// The events that are states mail.on can name, and no others.
Method TestStateOf()
{
    Set c = "Shutter.Operation.OutageMail"
    Do $$$AssertEquals($CLASSMETHOD(c, "StateOf", "opened"), "open", "opened")
    Do $$$AssertEquals($CLASSMETHOD(c, "StateOf", "needs_person"), "needs_person", "needs_person")
    Do $$$AssertEquals($CLASSMETHOD(c, "StateOf", "closed"), "closed", "closed")
    For kind = "closing", "draining", "offered", "paused", "read_again", "overdue", "" { Do $$$AssertEquals($CLASSMETHOD(c, "StateOf", kind), "", "no email for " _ kind) }
}

/// Only a state on names, and at most one email every 10 minutes per receiver.
Method TestDue()
{
    Set c = "Shutter.Operation.OutageMail", on = ["open", "closed"]
    Do $$$AssertTrue($CLASSMETHOD(c, "Due", "open", on, "", "2026-11-09T04:00:00Z"), "open, never mailed")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Due", "needs_person", on, "", "2026-11-09T04:00:00Z"), "a state on does not name")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Due", "closed", on, "2026-11-09T03:55:00Z", "2026-11-09T04:00:00Z"), "5 minutes after the last")
    Do $$$AssertTrue($CLASSMETHOD(c, "Due", "closed", on, "2026-11-09T03:50:00Z", "2026-11-09T04:00:00Z"), "10 minutes after the last")
    Do $$$AssertNotTrue($CLASSMETHOD(c, "Due", "open", "", "", "2026-11-09T04:00:00Z"), "no on, no email")
}

/// The email: the receiver, the reading, the counts, the Do and Call lines and the page; none of the lists' rows.
Method TestComposeNamesNoPatient()
{
    Set row = {"headerId": "41", "controlId": "CTL-SECRET-41", "status": "Error", "attempts": "never_opened", "reason": "", "patient": {"id": "MRN-SECRET-9", "authority": "HOSP"}}
    Set o = {"id": "7", "receiver": "Results Out", "item": "Results Out", "namespace": "LABSITE", "state": "offered", "readings": {"reading": "cant_tell"}, "settled": {"completed": 3, "error": 2, "suspended": 1, "other": 0}, "lists": {"offered": [(row)], "queued": [], "reached": [], "refused": [(row)]}, "words": {"first": "Header 41 failed.", "do": "Do: start the listener.", "call": "Call: the lab on 01632 960998.", "critical": null}}
    Set m = ##class(Shutter.Operation.OutageMail).Compose(o, "needs_person", "https://shutter.example/shutter/index.html#/incidents")
    Do $$$AssertEquals(m.subject, "Shutter: Results Out, a person is needed", "the subject")
    For text = "Receiver: Results Out (Results Out in LABSITE)", "it reads offered", "The engine's reading: cant tell.", "Settled so far: 3 Completed, 2 Error, 1 Suspended, 0 set aside.", "1 message never reached the receiver and is listed on the page for a person. Shutter will not send them.", "Do: start the listener.", "Call: the lab on 01632 960998.", "https://shutter.example/shutter/index.html#/incidents" {
        Do $$$AssertTrue(m.body [ text, "says: " _ text)
    }
    // A receiver set up for it: an approver may be about to release these very messages, so nobody is told Shutter will not.
    Do o.%Set("approvable", 1, "boolean")
    Set may = ##class(Shutter.Operation.OutageMail).Compose(o, "needs_person")
    Do $$$AssertNotTrue(may.body [ "will not send", "approvable: it does not say Shutter will not send them")
    Do $$$AssertTrue(may.body [ "only if an approver approves it on the page: check there before anyone sends them by hand", "it says who decides, and to check first: " _ may.body)
    Do o.%Set("approvable", 0, "boolean")
    Do $$$AssertTrue(##class(Shutter.Operation.OutageMail).Compose(o, "needs_person").body [ "Shutter will not send them.", "not approvable: it will not")
    For secret = "CTL-SECRET-41", "MRN-SECRET-9", "Header 41" { Do $$$AssertNotTrue((m.body _ m.subject) [ secret, "names no " _ secret) }
    Set m = ##class(Shutter.Operation.OutageMail).Compose(o, "open")
    Do $$$AssertTrue(m.body [ "on Shutter's Incidents page", "no link set: the page by name")
}

/// Escalation Mail writes an outage email as an .eml file when no mail server is set.
Method TestWritesAnEml()
{
    Set op = ##class(Shutter.Operation.EscalationMail).%New("Escalation Mail Test")
    Set op.OutputFolder = ##class(%File).NormalizeDirectory($SYSTEM.Util.ManagerDirectory() _ "shutter-outage-mail-test")
    Set path = op.WriteNamed("outage-7-open-test.eml", "lab@nhs.net", "Shutter: Results Out, an outage opened", "Receiver: Results Out")
    Do $$$AssertTrue(##class(%File).Exists(path), "the file: " _ path)
    Set f = ##class(%Stream.FileCharacter).%New(), f.TranslateTable = "UTF8"
    Do f.LinkToFile(path)
    Set text = f.Read(32000)
    Do $$$AssertTrue(text [ "To: lab@nhs.net", "addressed")
    Do $$$AssertTrue(text [ "Receiver: Results Out", "the body")
    Kill f
    Do ##class(%File).Delete(path), ##class(%File).RemoveDirectory(op.OutputFolder)
}

}
