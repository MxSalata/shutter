/// Shutter.Util.EngineCheck: what the gate's engine blocks do to a case, through the workflow's own method, and which cases a
/// Completed header can close. The answers themselves are rows of Shutter.Test.Gate's table.
Class Shutter.Test.EngineCheck Extends %UnitTest.TestCase
{

Property Made As %String [ MultiDimensional ];

Method OnAfterOneTest() As %Status
{
    Set id = ""
    For {
        Set id = $ORDER(i%Made(id))
        Quit:id=""
        Do ##class(Shutter.Store.Case).PurgeCase(id)
    }
    Kill i%Made
    Quit $$$OK
}

Method NewCase(kind As %String = "delivery_failed") As Shutter.Store.Case
{
    Set case = ##class(Shutter.Store.Case).%New()
    Set case.CaseId = "UT-ENGINE-" _ $JOB _ "-" _ $INCREMENT(^||Shutter.Test.EngineCheck)
    Set case.Event = "transfer", case.FailureKind = kind, case.FailureText = "made up", case.EncounterId = "ENC-UT1"
    Set case.PatientId = "MRN-UT1", case.PatientIdAuthority = "HOSP", case.Receiver = "LIMS Out", case.State = "gated", case.Mode = "rules"
    Set case.OperationKey = "PAS^HOSP^MRN-UT1^ENC-UT1^transfer^" _ case.CaseId, case.Disposition = "resend"
    Set case.SourceNamespace = "RIG", case.OriginHeaderId = "16"
    Set now = ##class(Shutter.Util.Time).NowUTC()
    Set case.OpenedAt = now, case.UpdatedAt = now
    Do $$$AssertStatusOK(case.%Save(), "the case is saved")
    Set i%Made(case.%Id()) = ""
    Quit case
}

/// The workflow's own handling of a gate result holding these rows, and whether it took the case.
Method Outcome(case As Shutter.Store.Case, rows As %DynamicArray) As %Boolean
{
    Set result = ##class(Shutter.Msg.GateResult).%New()
    Set result.ChecksJSON = rows.%ToJSON(), result.DecisionId = "1"
    Set wf = ##class(Shutter.Process.CaseWorkflow).%New("Case Workflow")
    Do $$$AssertStatusOK(wf.BedWaitOutcome(case, result, .waited), "the outcome is taken")
    Quit waited
}

Method Facts(custody As %String, ack As %String = "connection", reason As %String = "") As %DynamicObject
{
    Quit {"scope": "yes", "why": "", "namespace": "RIG", "item": "LIMS Out", "receiver": "LIMS Out", "ackRoute": false, "deliveryHeader": "17", "headers": [{"headerId": "17", "custody": (custody), "status": "Delivered", "itemStatus": "Retry", "completedAt": "2026-11-07 03:12:01.123", "why": "", "attempts": ""}], "effectiveAck": (ack), "ackReason": (reason)}
}

Method TestStillTryingWaitsOnTheEngine()
{
    Set case = ..NewCase()
    Set row = ##class(Shutter.Util.EngineCheck).Judge(..Facts("engine"))
    Do $$$AssertTrue(..Outcome(case, [(row)]), "the workflow takes it")
    Set after = ##class(Shutter.Store.Case).ByCaseId(case.CaseId)
    Do $$$AssertEquals(after.State, "blocked", "blocked")
    Do $$$AssertEquals(after.WaitsOnEngine, "RIG:17", "waiting on that header in that namespace")
    Do $$$AssertTrue($EXTRACT(after.Headline, 1, 23) = "Waiting for the engine:", "headline: " _ after.Headline)
    Do $$$AssertEquals(after.Outcome, "", "no outcome yet")
}

Method TestDeliveredResolvesWithTheWords()
{
    Set case = ..NewCase()
    Set row = ##class(Shutter.Util.EngineCheck).Judge(..Facts("delivered"))
    Do $$$AssertTrue(..Outcome(case, [(row)]), "the workflow takes it")
    Set after = ##class(Shutter.Store.Case).ByCaseId(case.CaseId)
    Do $$$AssertEquals(after.State, "resolved", "resolved")
    Do $$$AssertTrue(after.Outcome [ "(header 17); accepted on the connection; nothing was resent by Shutter", "Outcome: " _ after.Outcome)
    Do $$$AssertEquals(after.Disposition, "resend", "the plan's disposition kept")
    Do $$$AssertEquals(after.WaitsOnEngine, "", "no wait")
}

Method TestNotEstablishedIsAPersons()
{
    Set case = ..NewCase()
    Set row = ##class(Shutter.Util.EngineCheck).Judge(..Facts("delivered", "not_established", ":?E=C"))
    Do $$$AssertTrue(..Outcome(case, [(row)]), "the workflow takes it")
    Set after = ##class(Shutter.Store.Case).ByCaseId(case.CaseId)
    Do $$$AssertEquals(after.State, "blocked", "blocked, not resolved")
    Do $$$AssertTrue(after.Outcome [ "IRIS marked this delivery Completed. Receiver acceptance has not been established.", "Outcome: " _ after.Outcome)
    Do $$$AssertTrue(after.Outcome [ ":?E=C", "with the pattern printed")
}

Method TestWhatACompletedHeaderCantClose()
{
    Set row = ##class(Shutter.Util.EngineCheck).Judge(..Facts("delivered"))
    For kind = "rejected", "unmappable", "withheld", "unreadable" {
        Set case = ..NewCase(kind)
        Do ..Outcome(case, [(row)])
        Do $$$AssertEquals(##class(Shutter.Store.Case).ByCaseId(case.CaseId).State, "blocked", kind _ " stays with a person")
    }
    Set case = ..NewCase("uncertain_outcome")
    Do ..Outcome(case, [{"check": "identity", "result": "block", "reason_code": "PATIENT_MISMATCH", "detail": "made up"}, (row)])
    Do $$$AssertEquals(##class(Shutter.Store.Case).ByCaseId(case.CaseId).State, "blocked", "an identity conflict stays with a person")
    Set case = ..NewCase("uncertain_outcome")
    Do ..Outcome(case, [(row)])
    Do $$$AssertEquals(##class(Shutter.Store.Case).ByCaseId(case.CaseId).State, "resolved", "an uncertain delivery the engine completed closes")
}

Method TestMayHoldAndUnreadableStopForAPerson()
{
    Set f = ..Facts("settled")
    Do f.headers.%Get(0).%Set("attempts", "reached_receiver")
    Set case = ..NewCase()
    Do $$$AssertTrue(..Outcome(case, [(##class(Shutter.Util.EngineCheck).Judge(f))]), "the workflow takes the first")
    Set after = ##class(Shutter.Store.Case).ByCaseId(case.CaseId)
    Do $$$AssertEquals(after.State, "blocked", "blocked")
    Do $$$AssertTrue(after.Headline [ "own screen", "the headline names the receiver's screen: " _ after.Headline)
    Set case = ..NewCase()
    Do $$$AssertTrue(..Outcome(case, [(##class(Shutter.Util.EngineCheck).Judge(..Facts("unreadable")))]), "and the second")
    Do $$$AssertEquals(##class(Shutter.Store.Case).ByCaseId(case.CaseId).State, "blocked", "blocked once the refreshes have run out")
}

Method TestUnreadableIsRefreshable()
{
    Set result = ##class(Shutter.Msg.GateResult).%New()
    Set result.ChecksJSON = [(##class(Shutter.Util.EngineCheck).Judge(..Facts("unreadable")))].%ToJSON()
    Set wf = ##class(Shutter.Process.CaseWorkflow).%New("Case Workflow")
    Do $$$AssertTrue(wf.OnlyRefreshable(result), "a failed read is refreshed as a receiver that couldn't be read is")
    Set result.ChecksJSON = [(##class(Shutter.Util.EngineCheck).Judge(..Facts("engine")))].%ToJSON()
    Do $$$AssertNotTrue(wf.OnlyRefreshable(result), "a wait isn't")
}

/// The live read, of an item this namespace can't name: nothing can be read, and the words say so.
Method TestLiveReadOfNoItemIsUnreadable()
{
    Set case = ..NewCase()
    Set case.SourceNamespace = $NAMESPACE, case.OriginHeaderId = "999999999", case.Receiver = "UT No Such Item"
    Set row = ##class(Shutter.Util.EngineCheck).Row(case)
    Do $$$AssertEquals(row."reason_code", "ENGINE_UNREADABLE", "unreadable: " _ row.%ToJSON())
    Do $$$AssertEquals(row.result, "unknown", "which blocks a write")
}

/// An order a person has, delivered by the engine since: the case says so and stays open, and a transfer's is left to the gate.
Method TestAnOpenOrderSaysTheEngineDeliveredIt()
{
    Set case = ..NewCase()
    Set case.FailureText = "This message is ORM, not ADT: a person decides", case.Event = "o01", case.FailureOutcome = "error", case.State = "escalated", case.Headline = "The message was not delivered: alert."
    Do $$$AssertStatusOK(case.%Save(), "the case is saved")
    Do $$$AssertTrue(##class(Shutter.Util.EngineCheck).Notable(case), "an order is looked at")
    Do $$$AssertNotTrue(##class(Shutter.Util.EngineCheck).NoteDelivery(case, ..Facts("engine")), "nothing is said while the engine still has it")
    Do $$$AssertTrue(##class(Shutter.Util.EngineCheck).NoteDelivery(case, ..Facts("delivered")), "it is said")
    Do case.%Reload()
    Do $$$AssertEquals($EXTRACT(case.Headline, 1, 23), "Delivered by the engine", "headline: " _ case.Headline)
    Do $$$AssertEquals(case.State, "escalated", "and the case stays open")
    Set reason = ##class(Shutter.Store.BlockReason).ForCase("UNMAPPABLE", case)
    Do $$$AssertTrue(reason.NextAction [ "do not send it again", "the next step: " _ reason.NextAction)
    Do $$$AssertNotTrue(##class(Shutter.Util.EngineCheck).Notable(case), "and is said once")
    Set move = ..NewCase()
    Set move.State = "blocked"
    Do $$$AssertNotTrue(##class(Shutter.Util.EngineCheck).Notable(move), "a transfer is the gate's")
}

/// An open order behind more newer cases than one pass looks at: the next pass comes to it, and then begins at the newest again.
Method TestEveryOpenCaseIsLookedAtInTurn()
{
    Kill ^Shutter.Release("noted_below")
    Set most = $PARAMETER("Shutter.Util.EngineCheck", "NOTECASES")
    For i = 1:1:(most + 1) {
        Set case = ..NewCase()
        Set case.FailureText = "This message is ORM, not ADT: a person decides", case.FailureOutcome = "error", case.State = "escalated", case.SourceNamespace = "UTNOSUCH"
        Set sc = case.%Save()
        Set:i=1 oldest = case.%Id()
        Set newest = case.%Id()
    }
    Do ##class(Shutter.Util.EngineCheck).NoteDeliveries(1, .looked)
    Do $$$AssertEquals($LISTLENGTH(looked) _ "/" _ $LIST(looked, 1), most _ "/" _ newest, "a full pass, the newest first")
    Do $$$AssertEquals($LISTFIND(looked, oldest), 0, "the oldest is behind them")
    Do ##class(Shutter.Util.EngineCheck).NoteDeliveries(1, .looked)
    Do $$$AssertTrue($LISTFIND(looked, oldest), "the next pass comes to it")
    For i = 1:1:20 { Quit:'$DATA(^Shutter.Release("noted_below"))  Do ##class(Shutter.Util.EngineCheck).NoteDeliveries(1, .looked) }
    Do ##class(Shutter.Util.EngineCheck).NoteDeliveries(1, .looked)
    Do $$$AssertEquals($LIST(looked, 1), newest, "and after the oldest it begins with the newest again")
    Kill ^Shutter.Release("noted_below")
}

/// The receiver was sent it more than once: said, unless its entry says that it refuses a second one.
Method TestAnEarlierAttemptThatReachedItIsSaid()
{
    Set facts = ..Facts("delivered")
    Do facts.headers.%Get(0).%Set("twice", 1, "boolean")
    Set row = ##class(Shutter.Util.EngineCheck).Judge(facts)
    Do $$$AssertTrue(row.engine.words [ "it may hold this message twice", "said: " _ row.engine.words)
    Set row = ##class(Shutter.Util.EngineCheck).Judge(..Facts("delivered"))
    Do $$$AssertNotTrue(row.engine.words [ "twice", "not said after one attempt: " _ row.engine.words)
    // The other attempt is on another header where a person sent the message again.
    For other = "unanswered", "refused", "delivered", "unknown" {
        Set facts = ..Facts("delivered")
        Set h = {"headerId": "12", "custody": ($SELECT(other = "delivered": other, 1: "settled")), "status": "Error", "itemStatus": "OK", "completedAt": "2026-11-07 03:20:00", "why": "", "attempts": ($SELECT(other = "unknown": other, 1: "reached_receiver"))}
        Do h.%Set("twice", (other = "unanswered"), "boolean")
        Do facts.headers.%Push(h)
        Set row = ##class(Shutter.Util.EngineCheck).Judge(facts)
        Do $$$AssertEquals(row.engine.words [ "it may hold this message twice", (other '= "refused"), "sent again after " _ other _ ": " _ row.engine.words)
        // A log that says nothing known, such as the engine's own lock fault, is no proof that the attempt arrived.
        If other = "unknown" Do $$$AssertTrue(row.engine.words [ "An earlier attempt may have reached the receiver too", "may have, not did")
    }
}

/// A copy that somebody edited before sending it again: while the engine has it, the case waits; once it is delivered, a person
/// compares the two, and the case is not closed by it. An unedited delivery beside it closes the case as before.
Method TestAnEditedCopyClosesNothing()
{
    For custody = "engine", "delivered", "both" {
        Set case = ..NewCase(), facts = ..Facts("settled"), lost = facts.headers.%Get(0)
        Set lost.status = "Error", lost.attempts = "never_opened"
        Set h = ..Facts($SELECT(custody = "both": "delivered", 1: custody)).headers.%Get(0), h.headerId = "18"
        Do h.%Set("edited", 1, "boolean")
        Do facts.headers.%Push(h)
        If custody = "both" Set plain = ..Facts("delivered").headers.%Get(0), plain.headerId = "19" Do facts.headers.%Push(plain)
        Set row = ##class(Shutter.Util.EngineCheck).Judge(facts)
        Do $$$AssertTrue(..Outcome(case, [(row)]), custody _ ": the workflow takes it")
        Set after = ##class(Shutter.Store.Case).ByCaseId(case.CaseId)
        Do $$$AssertEquals(after.State, $SELECT(custody = "both": "resolved", 1: "blocked"), custody _ ": the case: " _ after.Headline)
        Do $$$AssertEquals(after.WaitsOnEngine, $SELECT(custody = "engine": "RIG:18", 1: ""), custody _ ": what it waits on")
        Do:custody="delivered" $$$AssertTrue((after.Outcome [ "(header 18)") && (after.Outcome [ "Somebody edited the message before sending it again, so check that the receiver has what this case is about."), custody _ ": and why: " _ after.Outcome)
        Do:custody="both" $$$AssertTrue(after.Outcome [ "(header 19)", custody _ ": by the one nobody edited: " _ after.Outcome)
    }
}

/// The sweep's copy of a case can be old by the time it writes: a person's words, and another job's, stay.
Method TestTheNoteNeverWritesOverAChange()
{
    Set case = ..NewCase()
    Set case.FailureText = "This message is ORM, not ADT: a person decides", case.Event = "o01", case.FailureOutcome = "error", case.State = "escalated", case.Headline = "The message was not delivered: alert."
    Do $$$AssertStatusOK(case.%Save(), "the case is saved")
    Set id = case.%Id()
    For change = "headline", "state" {
        If change = "headline" &sql(UPDATE Shutter_Store."Case" SET Headline = 'Another job wrote this' WHERE ID = :id)
        If change = "state" &sql(UPDATE Shutter_Store."Case" SET Headline = 'The message was not delivered: alert.', State = 'resolved' WHERE ID = :id)
        Do $$$AssertEquals(SQLCODE, 0, "changed by somebody else: " _ change)
        Do $$$AssertNotTrue(##class(Shutter.Util.EngineCheck).NoteDelivery(case, ..Facts("delivered")), "nothing is written: " _ change)
        &sql(SELECT Headline INTO :now FROM Shutter_Store."Case" WHERE ID = :id)
        Do $$$AssertEquals(now, $SELECT(change = "headline": "Another job wrote this", 1: "The message was not delivered: alert."), "it reads as it was left: " _ change)
    }
}

/// A refused message sent again by hand is noted like any other. One whose own header reads Completed is not: the operation's reply
/// actions can complete a message that the receiver refused.
Method TestARefusedOneSentAgainIsNoted()
{
    Set case = ..NewCase()
    Set case.FailureText = "This message is ORM, not ADT: Reply MSA|AE|1|UNKNOWN TEST", case.Event = "o01", case.FailureOutcome = "rejected", case.State = "escalated", case.Headline = "The message was refused."
    Do $$$AssertStatusOK(case.%Save(), "a refused order")
    Do $$$AssertNotTrue(##class(Shutter.Util.EngineCheck).NoteDelivery(case, ..Facts("delivered")), "its own header reads Completed: nothing is said")
    Set facts = ..Facts("settled")
    Set facts.headers.%Get(0).attempts = "reached_receiver"
    Do facts.headers.%Push({"headerId": "23", "custody": "delivered", "status": "Completed", "itemStatus": "OK", "completedAt": "2026-11-07 03:20:00", "why": "", "attempts": ""})
    Do $$$AssertTrue(##class(Shutter.Util.EngineCheck).NoteDelivery(case, facts), "the copy sent since was taken: said")
    Do case.%Reload()
    Do $$$AssertTrue((case.Headline [ "header 23") && '(case.Headline [ "twice"), "the copy's header, and once: " _ case.Headline)
    Kill ^Shutter.Release("noted_below")
    Set other = ..NewCase()
    Set other.FailureText = case.FailureText, other.Event = "o01", other.FailureOutcome = "rejected", other.State = "escalated"
    Do $$$AssertStatusOK(other.%Save(), "another refused order")
    Do ##class(Shutter.Util.EngineCheck).NoteDeliveries(1, .looked)
    Do $$$AssertTrue($LISTFIND(looked, other.%Id()), "and a pass looks at it")
    // Within 30 seconds of a pass the next one looks at nothing.
    Do ##class(Shutter.Util.EngineCheck).NoteDeliveries(0, .looked)
    Do $$$AssertEquals(looked, "", "not again at once")
    // The production's own sweep may take the turn between the two lines, so more than one try.
    For try = 1:1:5 {
        Set ^Shutter.Release("noted_at") = ##class(Shutter.Util.Time).EpochSeconds() - $PARAMETER("Shutter.Util.EngineCheck", "NOTEEVERY") - 1
        Do ##class(Shutter.Util.EngineCheck).NoteDeliveries(0, .looked)
        Quit:looked'=""
    }
    Do $$$AssertTrue($LISTFIND(looked, other.%Id()), "again after them")
    Kill ^Shutter.Release("noted_below")
}

/// What Shutter's own ledger names is not told as the engine's own delivery, and a case one of the site's entries holds keeps the
/// site's instructions: neither gets the note.
Method TestTheNoteLeavesShuttersResendAndTheSitesHold()
{
    Set ec = "Shutter.Util.EngineCheck"
    Set case = ..NewCase()
    Set case.FailureText = "This message is ORM, not ADT: a person decides", case.Event = "o01", case.FailureOutcome = "error", case.State = "escalated", case.Headline = "The message was not delivered: alert."
    Do $$$AssertStatusOK(case.%Save(), "the case is saved")
    Set r = ##class(Shutter.Store.ResendRecord).%New()
    Set r.RunId = "UT-ENGINE-1", r.Position = 1, r.Namespace = "RIG", r.Item = "LIMS Out", r.OriginHeaderId = "12", r.NewHeaderId = "17"
    For state = "sending", "completed", "stopped" {
        Set r.State = state
        Do $$$AssertStatusOK(r.%Save(), "a row of the ledger: " _ state)
        If state '= "stopped" Do $$$AssertNotTrue($CLASSMETHOD(ec, "NoteDelivery", case, ..Facts("delivered")), "Shutter's resend, " _ state _ ": no note")
    }
    Set summary = {"catalogue": {"decision": "person", "entry": "L7", "outcome": "escalate", "matches": [{"id": "L7", "version": 1, "origin": "site", "decides": "person", "title": "Results for the renal unit", "instructions": "Ring the renal unit"}]}}
    Set held = ..NewCase()
    Set held.FailureText = case.FailureText, held.Event = "o01", held.FailureOutcome = "error", held.State = "escalated", held.Headline = case.Headline, held.OriginHeaderId = "18"
    Do $$$AssertStatusOK(held.%Save(), "another case")
    Set snap = ##class(Shutter.Store.Snapshot).Begin(held, 300)
    Do $$$AssertStatusOK(snap.Seal(summary), "evidence with the site's entry")
    Do $$$AssertStatusOK(held.SetSnapshot(snap), "as its current evidence")
    Do $$$AssertTrue($ISOBJECT(##class(Shutter.Catalogue.SiteEntry).StoppedCase(held)), "the site's entry holds the case")
    Do $$$AssertNotTrue($CLASSMETHOD(ec, "NoteDelivery", held, ..Facts("delivered")), "held by the site: no note")
    Do $$$AssertTrue($CLASSMETHOD(ec, "NoteDelivery", case, ..Facts("delivered")), "with a stopped row only, and no hold: noted")
    Do ##class(Shutter.Store.ResendRecord).%DeleteId(r.%Id())
}

/// A person's reopening clears the wait: the line in the workflow, by reading it, since the reopening needs a production.
Method TestReopenClearsTheMarker()
{
    Set m = ##class(%Dictionary.MethodDefinition).%OpenId("Shutter.Process.CaseWorkflow||OnReinvestigate")
    Do $$$AssertTrue(m.Implementation.Read(32000) [ "case.WaitsOnEngine = """"", "the marker is cleared beside the other two")
}

Method TestReleaseFindsItsCases()
{
    Do $$$AssertEquals(##class(Shutter.Store.Case).ReleaseWaitingOnEngine(""), 0, "no header, nothing released")
}

}
