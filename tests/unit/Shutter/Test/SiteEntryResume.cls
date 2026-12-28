/// A suspended site entry resumed after a receiver changed kind (CONTRACTS 21.11): what changed at the site's receivers
/// since the entry stopped applying is listed, with what each change does to the entry, and neither the proposal nor the
/// approval goes until the person deciding has read each one. The profile is changed through the store's own save. Times
/// are set, never waited for: the profile in force at the suspension was stored an hour before it in every test, and is
/// the site's own with two made-up receivers added.
Class Shutter.Test.SiteEntryResume Extends %UnitTest.TestCase
{

/// The made-up receivers: the first a system that shows the current state, the second one that keeps a history.
Parameter FIRST = "UT Kind Ward";

Parameter SECOND = "UT Kind Records";

/// The stored profile as each test found it, put back after it.
Property SavedJson As %String(MAXLEN = "");

Property SavedVersion As %Integer;

Method OnBeforeOneTest() As %Status
{
    Do ##class(Shutter.Test.SiteKit).PurgeAll()
    Set sc = ##class(Shutter.Test.SiteKit).Reset()
    If $$$ISERR(sc) Quit sc
    Set row = ##class(Shutter.Store.SiteProfile).Row()
    Set ..SavedJson = $SELECT($ISOBJECT(row): row.Json, 1: ""), ..SavedVersion = $SELECT($ISOBJECT(row): row.Version, 1: 0)
    Kill row
    // The test goes no further without a version of its own: only those are ever changed or removed here.
    Set version = ..Save({"UT Kind Ward": "current_state", "UT Kind Records": "history_of_record"})
    If version <= ..SavedVersion Quit $$$ERROR($$$GeneralError, "The profile could not be saved with the test's receivers")
    Do ..StoredAt(version, 60)
    Quit $$$OK
}

Method OnAfterOneTest() As %Status
{
    Do ..LetTheProfileGo()
    If ..SavedVersion > 0 {
        Set row = ##class(Shutter.Store.SiteProfile).Row()
        Set row.Json = ..SavedJson, row.Version = ..SavedVersion
        Set sc = row.%Save()
    } Else {
        Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Shutter_Store.SiteProfile WHERE Name = 'current'")
        Set sc = $$$OK
    }
    Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Shutter_Store.SiteProfileVersion WHERE Version > ?", ..SavedVersion)
    Kill ^Shutter.Config("feedZone"), ^Shutter.Config("preventFailures")
    Do ##class(Shutter.Test.SiteKit).PurgeAll()
    Set reset = ##class(Shutter.Test.SiteKit).Reset()
    Quit $SELECT($$$ISERR(sc): sc, 1: reset)
}

/// The profile in force saved again with these receivers' kinds. Returns the new version.
Method Save(kinds As %DynamicObject) As %Integer
{
    Do $$$AssertStatusOK(##class(Shutter.Store.SiteProfile).Store(..With(kinds).%ToJSON(), "unit test", "ut", "", .version), "the site profile is saved with " _ kinds.%ToJSON())
    Quit version
}

/// The profile in force with these receivers' kinds ({name: kind}): a name it doesn't have is added, and an empty kind takes the
/// receiver out.
ClassMethod With(kinds As %DynamicObject) As %DynamicObject
{
    Set profile = ##class(Shutter.Store.SiteProfile).Current(), receivers = []
    Do profile.%Remove("version")
    Set iter = profile.receivers.%GetIterator()
    While iter.%GetNext(, .r) {
        If kinds.%IsDefined(r.name) {
            Set seen(r.name) = ""
            Continue:(kinds.%Get(r.name) = "")
            Set r.category = kinds.%Get(r.name)
        }
        Do receivers.%Push(r)
    }
    Set iter = kinds.%GetIterator()
    While iter.%GetNext(.name, .kind) {
        Continue:$DATA(seen(name))
        Continue:(kind = "")
        Do receivers.%Push({"name": (name), "tier": 2, "category": (kind)})
    }
    Set profile.receivers = receivers
    Quit profile
}

/// A version of the profile this test stored, dated some minutes ago.
Method StoredAt(version As %Integer, minutesAgo As %Integer)
{
    Do ..Update("Shutter_Store.SiteProfileVersion SET UpdatedAt = ? WHERE Version = ? AND Version > ?", ##class(Shutter.Util.Time).FromNow(-60 * minutesAgo), version, ..SavedVersion)
}

/// One stored row changed by SQL, which must find it.
Method Update(what As %String, args...)
{
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE " _ what, args...)
    Do $$$AssertEquals(rs.%SQLCODE _ "|" _ rs.%ROWCOUNT, "0|1", "one row changed: " _ what _ " " _ rs.%Message)
}

/// An active entry for the isolation ward whose pattern reads the receiver's kind, current_state, at any receiver or at
/// the ones named. <var>match</var> is the case it stops and <var>body</var> what it was made from.
Method ActiveEntry(receivers As %DynamicArray = "", Output match As Shutter.Store.Case, Output body As %DynamicObject) As %String
{
    Set kit = "Shutter.Test.SiteKit"
    Set match = $CLASSMETHOD(kit, "Case", {"ward": "WARD-ISO"}), near = $CLASSMETHOD(kit, "Case", {"ward": "WARD-B"})
    Set body = $CLASSMETHOD(kit, "Body", match.CaseId, near.CaseId)
    Do body.pattern.%Set("receiver_category", ["current_state"])
    If $ISOBJECT(receivers) Do body.scope.%Set("receiver", receivers)
    Do $$$AssertEquals($CLASSMETHOD(kit, "Activate", body, .id), "", "an entry that reads the receiver's kind is active")
    Quit id
}

/// The same entry, suspended.
Method SuspendedEntry(receivers As %DynamicArray = "", Output match As Shutter.Store.Case, Output body As %DynamicObject) As %String
{
    Set id = ..ActiveEntry(receivers, .match, .body)
    Do $$$AssertEquals(##class(Shutter.Catalogue.SiteEntry).Suspend(id, "unit test", "ut-approver", "api", .entry, .detail), "", "and suspended: " _ detail)
    Quit id
}

/// The changes a resumption of the entry would be asked about, as JSON.
ClassMethod Changes(id As %String, Output known As %Boolean) As %String
{
    Set known = ""
    Set entry = ##class(Shutter.Catalogue.SiteEntry).ById(id)
    Quit $CLASSMETHOD("Shutter.Catalogue.SiteEntry", "ResumeChanges", entry, .known).%ToJSON()
}

/// A proof of the action, run and passed.
Method Proved(id As %String, action As %String)
{
    Do $$$AssertEquals(##class(Shutter.Catalogue.SiteEntry).Prove(id, action, "ut-author", "api", .result, .detail), "", "the proof for " _ action _ " runs: " _ detail)
    Do $$$AssertTrue($ISOBJECT(result) && result.passed, "and passes")
}

/// A proposal with what the proposer says they read (nothing when it is not given). Returns the code.
ClassMethod Propose(id As %String, action As %String, read = "", Output changes As %String, Output detail As %String) As %String
{
    Set code = $CLASSMETHOD("Shutter.Catalogue.SiteEntry", "Propose", id, action, "ut-author", "api", .entry, .detail, , , read, .extra)
    Set changes = $SELECT($ISOBJECT($GET(extra)): extra.%Get("resumeChanges"), 1: "")
    If $ISOBJECT(changes) Set changes = changes.%ToJSON()
    Quit code
}

/// A second person's decision on the open proposal, with what they say they read. Returns the code.
ClassMethod Decide(id As %String, read = "", Output changes As %String, Output detail As %String, decision As %String = "approve", reason As %String = "unit test") As %String
{
    Set entry = ##class(Shutter.Catalogue.SiteEntry).ById(id)
    Set body = {"action": (entry.ProposalAction), "version": (entry.ProposalVersion), "digest": (entry.ProposalDigest), "decision": (decision), "reason": (reason)}
    If $ISOBJECT(read) Do body.%Set("resumeChangesRead", read)
    Kill entry
    Set code = ##class(Shutter.Catalogue.SiteEntry).Decide(id, body, "ut-approver", "api", .entry, .detail, .extra)
    Set changes = $SELECT($ISOBJECT($GET(extra)): extra.%Get("resumeChanges"), 1: "")
    If $ISOBJECT(changes) Set changes = changes.%ToJSON()
    Quit code
}

/// The newest event of this kind in the entry's history.
ClassMethod Event(id As %String, kind As %String) As %DynamicObject
{
    Set iter = ##class(Shutter.Catalogue.SiteEntryEvent).For(id).%GetIterator()
    While iter.%GetNext(, .event) { If event.kind = kind Return event }
    Quit {"kind": "", "actor": "", "text": ""}
}

/// Another receiver changed kind while the entry was suspended: the proposal waits until the proposer has read it, and so
/// does the approval, whatever the proposer read. A refusal moves nothing and leaves no transaction and no lock. What
/// each of them read, and who, is in the entry's history.
Method TestAChangedReceiverIsReadByBoth()
{
    Set id = ..SuspendedEntry()
    Do ..Save({"UT Kind Ward": "orders_results"})
    Set expected = [{"receiver": (..#FIRST), "from": "current_state", "to": "orders_results", "change": "leaves"}].%ToJSON()
    Do $$$AssertEquals(..Changes(id, .known), expected, "the change is listed, with what it does to the entry")
    Do $$$AssertEquals(known, 1, "and the profile at the suspension is known")
    Do ..Proved(id, "resume")
    Do $$$AssertEquals(..Propose(id, "resume", , .changes, .detail), "resume_change_unread", "a proposal that names nothing read is refused")
    Do $$$AssertEquals(changes, expected, "with the change")
    Do $$$AssertTrue((detail [ ..#FIRST) && (detail [ "current_state to orders_results") && (detail [ "resumeChangesRead"), "and in words: " _ detail)
    Do $$$AssertEquals(..Propose(id, "resume", [], .changes), "resume_change_unread", "and so is one with an empty list")
    Do $$$AssertEquals(..Propose(id, "resume", [(..#SECOND)], .changes), "resume_change_unread", "one that names another receiver")
    Do $$$AssertEquals(..Propose(id, "resume", ..#FIRST, .changes), "resume_change_unread", "one with a word in place of the list")
    Do $$$AssertEquals(..Propose(id, "resume", {"a": (..#FIRST)}, .changes), "resume_change_unread", "and one with an object in its place")
    Do $$$AssertEquals($TLEVEL, 0, "no transaction is left open")
    Do $$$AssertEquals($DATA(^$LOCK("^Shutter.SiteProfile")), 0, "and no lock on the profile")
    Set entry = ##class(Shutter.Catalogue.SiteEntry).ById(id)
    Do $$$AssertEquals(entry.State _ "|" _ entry.ProposalAction, "suspended|", "nothing is proposed")
    Kill entry
    Do $$$AssertEquals(..Event(id, "proposed").text, "Proposed: activate version 1", "and the history has no proposal to resume")
    Do $$$AssertEquals(..Propose(id, "resume", [(..#FIRST)], .changes, .detail), "", "naming the receiver read, the proposal goes: " _ detail)
    Do $$$AssertEquals(changes, "", "with nothing left to read")
    Set event = ..Event(id, "proposed")
    Do $$$AssertTrue((event.text [ "Proposed: resume version 1") && (event.text [ (..#FIRST _ " (current_state to orders_results)")) && (event.text [ "Read what changed"), "the history says what the proposer read: " _ event.text)
    Do $$$AssertEquals(event.actor, "ut-author", "and who")
    // The approver: the proposer's reading is not carried over
    Do $$$AssertEquals(..Decide(id, , .changes, .detail), "resume_change_unread", "an approval that names nothing read is refused")
    Do $$$AssertEquals(changes, expected, "with the same change")
    Set entry = ##class(Shutter.Catalogue.SiteEntry).ById(id)
    Do $$$AssertEquals(entry.State _ "|" _ entry.ProposalAction, "suspended|resume", "the proposal still waits")
    Kill entry
    Do $$$AssertEquals($TLEVEL, 0, "no transaction is left open")
    Do $$$AssertEquals($DATA(^$LOCK("^Shutter.SiteProfile")), 0, "and no lock on the profile")
    Do $$$AssertEquals(..Decide(id, [(..#FIRST)], .changes, .detail), "", "naming the receiver read, the approval goes: " _ detail)
    Do $$$AssertEquals(changes, "", "with nothing left to read")
    Do $$$AssertEquals(##class(Shutter.Catalogue.SiteEntry).ById(id).State, "active", "and the entry applies again")
    Set event = ..Event(id, "approved")
    Do $$$AssertTrue((event.text [ "Approved (resume): unit test") && (event.text [ (..#FIRST _ " (current_state to orders_results)")) && (event.text [ "Read what changed"), "the history says what the approver read: " _ event.text)
    Do $$$AssertEquals(event.actor, "ut-approver", "and who")
}

/// A second receiver changed between the proposal and the approval: the approver is asked about both. (A profile save
/// makes the proof stale, so it is run again first, as before.)
Method TestTheApproverReadsWhatChangedSince()
{
    Set id = ..SuspendedEntry()
    Do ..Save({"UT Kind Ward": "orders_results"})
    Do ..Proved(id, "resume")
    Do $$$AssertEquals(..Propose(id, "resume", [(..#FIRST)], .changes, .detail), "", "proposed: " _ detail)
    Do ..Save({"UT Kind Records": "current_state"})
    Do $$$AssertEquals(..Decide(id, [(..#FIRST), (..#SECOND)]), "proof_failed", "the proof is stale after the save, as it was before this check")
    Do ..Proved(id, "resume")
    Set both = [{"receiver": (..#FIRST), "from": "current_state", "to": "orders_results", "change": "leaves"}, {"receiver": (..#SECOND), "from": "history_of_record", "to": "current_state", "change": "enters"}].%ToJSON()
    Do $$$AssertEquals(..Decide(id, [(..#FIRST)], .changes, .detail), "resume_change_unread", "the first alone is not enough")
    Do $$$AssertEquals(changes, both, "both are listed")
    Do $$$AssertTrue(detail [ ..#SECOND, "the refusal names the one not read: " _ detail)
    Do $$$AssertEquals(..Decide(id, [(..#FIRST), (..#SECOND)], .changes, .detail), "", "with both read the approval goes: " _ detail)
    Do $$$AssertTrue((..Event(id, "approved").text [ ..#FIRST) && (..Event(id, "approved").text [ ..#SECOND), "and the history names both")
}

/// A rejection asks for no reading.
Method TestARejectionAsksForNothing()
{
    Set id = ..SuspendedEntry()
    Do ..Save({"UT Kind Ward": "orders_results"})
    Do ..Proved(id, "resume")
    Do $$$AssertEquals(..Propose(id, "resume", [(..#FIRST)], .changes, .detail), "", "proposed: " _ detail)
    Do $$$AssertEquals(..Decide(id, , .changes, .detail, "reject"), "", "rejected with nothing named as read: " _ detail)
    Do $$$AssertEquals(##class(Shutter.Catalogue.SiteEntry).ById(id).State, "suspended", "the entry stays suspended")
}

/// What counts as a change, and what each does to the entry: a receiver added (no kind before) or removed (none now) is
/// one, read as the matcher reads a receiver the profile doesn't name; one changed and changed back is none; and one
/// outside the entry's receiver scope is listed as doing nothing to it.
Method TestWhatCountsAsAChange()
{
    Set id = ..SuspendedEntry()
    Do ..Save({"UT Kind Ward": "orders_results"})
    Do ..Save({"UT Kind Ward": "current_state"})
    Do $$$AssertEquals(..Changes(id, .known) _ known, "[]1", "changed and changed back is no change")
    Do ..Save({"UT Kind New": "orders_results"})
    Do $$$AssertEquals(..Changes(id), [{"receiver": "UT Kind New", "from": "", "to": "orders_results", "change": "leaves"}].%ToJSON(), "a receiver added: its cases were read as current_state, which the entry stops")
    Do ..Save({"UT Kind New": "current_state"})
    Do $$$AssertEquals(..Changes(id), [{"receiver": "UT Kind New", "from": "", "to": "current_state", "change": "none"}].%ToJSON(), "a receiver added with the kind an unnamed one is read as is listed, and does nothing to the entry")
    Do ..Save({"UT Kind New": "", "UT Kind Records": ""})
    Do $$$AssertEquals(..Changes(id), [{"receiver": (..#SECOND), "from": "history_of_record", "to": "", "change": "enters"}].%ToJSON(), "a receiver removed is read as current_state now")
    Do ..Save({"UT Kind Records": "orders_results"})
    Do $$$AssertEquals(..Changes(id), [{"receiver": (..#SECOND), "from": "history_of_record", "to": "orders_results", "change": "none"}].%ToJSON(), "a change between two kinds the pattern leaves out is listed, and does nothing to the entry")
}

/// The entry's own receiver changed. While its fixture's case is stored, the recheck after the save has dropped the
/// receiver's kind from the entry (R14), so the change does nothing to it as it is matched now; once that case is gone
/// nothing is dropped and the receiver leaves the pattern. Another receiver is outside the entry's scope.
Method TestTheEntrysOwnReceiverChanged()
{
    Set own = $PARAMETER("Shutter.Production", "RECEIVER")
    Do ..StoredAt(..Save({}.%Set(own, "current_state")), 60)
    Set id = ..SuspendedEntry([(own)], .match)
    Do ..Save({"UT Kind Ward": "orders_results"})
    Do $$$AssertEquals(..Changes(id), [{"receiver": (..#FIRST), "from": "current_state", "to": "orders_results", "change": "none"}].%ToJSON(), "a receiver the entry's scope doesn't name is listed, and does nothing to the entry")
    Do ##class(Shutter.Test.SiteKit).Purge(match.CaseId)
    Do ..Save({"UT Kind Ward": "current_state"}.%Set(own, "orders_results"))
    Do $$$AssertEquals(..Changes(id), [{"receiver": (own), "from": "current_state", "to": "orders_results", "change": "leaves"}].%ToJSON(), "with no stored case of it, the entry's own receiver leaves its pattern")
    Do $$$AssertEquals(##class(Shutter.Catalogue.SiteEntry).ById(id).EffectiveJSON, "", "nothing was dropped from the entry")
}

/// The same with the fixture's case stored: the entry is matched without the receiver's kind now.
Method TestAWidenedEntryIsReadAsItIsMatched()
{
    Set own = $PARAMETER("Shutter.Production", "RECEIVER")
    Do ..StoredAt(..Save({}.%Set(own, "current_state")), 60)
    Set id = ..SuspendedEntry([(own)])
    Do ..Save({}.%Set(own, "orders_results"))
    Do $$$AssertNotEquals(##class(Shutter.Catalogue.SiteEntry).ById(id).EffectiveJSON, "", "the save's recheck dropped the receiver's kind from the entry")
    Do $$$AssertEquals(..Changes(id), [{"receiver": (own), "from": "current_state", "to": "orders_results", "change": "none"}].%ToJSON(), "so the change is listed, and does nothing to the entry as it is matched now")
    Do ..Proved(id, "resume")
    Do $$$AssertEquals(..Propose(id, "resume"), "resume_change_unread", "it is still to be read")
}

/// With no change nobody is asked, and the history reads as it did.
Method TestNoChangeAsksForNothing()
{
    Set id = ..SuspendedEntry()
    Do ..Save({})
    Do $$$AssertEquals(..Changes(id, .known) _ known, "[]1", "a save that changes no kind lists nothing")
    Do ..Proved(id, "resume")
    Do $$$AssertEquals(..Propose(id, "resume", , .changes, .detail), "", "proposed with nothing named as read: " _ detail)
    Do $$$AssertEquals(..Event(id, "proposed").text, "Proposed: resume version 1", "the history as before")
    Do $$$AssertEquals(..Decide(id, , .changes, .detail), "", "and approved: " _ detail)
    Do $$$AssertEquals(..Event(id, "approved").text, "Approved (resume): unit test", "the history as before")
    Do $$$AssertEquals(##class(Shutter.Catalogue.SiteEntry).ById(id).State, "active", "the entry applies again")
}

/// The profile in force at the suspension can't be found, or can't be read: what changed can't be told, which is one item
/// with no receiver, and each person says they have read that by naming an empty receiver. Nothing else names it.
Method TestWhatCantBeToldIsReadToo()
{
    Set cant = [{"receiver": "", "from": "", "to": "", "change": "none"}].%ToJSON()
    Set id = ..SuspendedEntry()
    Set version = ##class(Shutter.Store.SiteProfile).Row().Version
    Do ..Update("Shutter_Store.SiteProfileVersion SET Json = 'not a profile' WHERE Version = ? AND Version > ?", version, ..SavedVersion)
    Do $$$AssertEquals(..Changes(id, .known) _ known, cant _ "0", "a version that can't be read")
    Do ..Update("Shutter_Catalogue.SiteEntry SET SuspendedAt = '2020-01-01T00:00:00Z' WHERE EntryId = ?", id)
    Do $$$AssertEquals(..Changes(id, .known) _ known, cant _ "0", "no version as old as the suspension")
    Do ..Proved(id, "resume")
    Do $$$AssertEquals(..Propose(id, "resume", , .changes, .detail), "resume_change_unread", "the proposal waits for a reading all the same")
    Do $$$AssertEquals(changes, cant, "with the one item")
    Do $$$AssertTrue(detail [ "can't be told", "in words: " _ detail)
    Do $$$AssertEquals(..Propose(id, "resume", []), "resume_change_unread", "an empty list doesn't name it")
    Do $$$AssertEquals(..Propose(id, "resume", [null]), "resume_change_unread", "nor does a null")
    Do $$$AssertEquals(..Propose(id, "resume", [(..#FIRST)]), "resume_change_unread", "nor a receiver's name")
    Do $$$AssertEquals(..Propose(id, "resume", [""], .changes, .detail), "", "an empty name does: " _ detail)
    Do $$$AssertTrue(..Event(id, "proposed").text [ "can't be told", "the history says so: " _ ..Event(id, "proposed").text)
    Do $$$AssertEquals(..Decide(id, , .changes), "resume_change_unread", "the approver is asked too")
    Do $$$AssertEquals(..Decide(id, [""], .changes, .detail), "", "and approves: " _ detail)
    Do $$$AssertTrue(..Event(id, "approved").text [ "can't be told", "the history says so: " _ ..Event(id, "approved").text)
}

/// The profile in force at the suspension is the newest version stored before it. Times are to the second, so a version
/// stored in the same second counts as made since: a change is read twice rather than missed.
Method TestTheSameSecondCountsAsSince()
{
    Do ..StoredAt(..Save({"UT Kind Ward": "orders_results"}), 40)
    Set version = ##class(Shutter.Store.SiteProfile).Row().Version
    Set id = ..SuspendedEntry()
    Do $$$AssertEquals(..Changes(id), "[]", "a kind changed before the suspension is none of its changes")
    Do ..Update("Shutter_Catalogue.SiteEntry SET SuspendedAt = (SELECT UpdatedAt FROM Shutter_Store.SiteProfileVersion WHERE Version = ?) WHERE EntryId = ?", version, id)
    Do $$$AssertEquals(..Changes(id), [{"receiver": (..#FIRST), "from": "current_state", "to": "orders_results", "change": "leaves"}].%ToJSON(), "in the same second it is one")
}

/// Activating a draft and retiring are never asked, on a suspended entry too.
Method TestOnlyAResumptionAsks()
{
    Set site = "Shutter.Catalogue.SiteEntry"
    Set id = ..SuspendedEntry(, .match, .body)
    Do ..Save({"UT Kind Ward": "orders_results"})
    Do $$$AssertEquals($CLASSMETHOD(site, "Change", id, body, $CLASSMETHOD(site, "ById", id).Revision, "ut-author", "api", .entry, .problems, .warnings, .detail), "", "a draft beside the suspended version: " _ detail _ " " _ problems.%ToJSON())
    Do ..Proved(id, "activate")
    Do $$$AssertEquals(..Propose(id, "activate", , .changes, .detail), "", "its activation is proposed: " _ detail)
    Do $$$AssertEquals(..Decide(id, , .changes, .detail), "", "and approved: " _ detail)
    Do $$$AssertEquals(..Event(id, "approved").text, "Approved (activate): unit test", "the history says nothing of a reading")
    Do $$$AssertEquals($CLASSMETHOD(site, "Suspend", id, "unit test", "ut-approver", "api", .entry, .detail), "", "suspended again: " _ detail)
    Do ..Save({"UT Kind Records": "current_state"})
    Do ..Proved(id, "retire")
    Do $$$AssertEquals(..Propose(id, "retire", , .changes, .detail), "", "its retirement is proposed: " _ detail)
    Do $$$AssertEquals(..Decide(id, , .changes, .detail), "", "and approved: " _ detail)
    Do $$$AssertEquals($CLASSMETHOD(site, "ById", id).State, "retired", "retired")
}

/// An entry an IRIS administrator set aside is suspended like any other: what changed since is read before it applies
/// again. One already suspended by then stopped applying at the suspension, not when it was set aside, and one whose
/// row had to be written again has only its history to say when.
Method TestAnEntrySetAsideStoppedWhenItWasSuspended()
{
    Set site = "Shutter.Catalogue.SiteEntry"
    Set expected = [{"receiver": (..#FIRST), "from": "current_state", "to": "orders_results", "change": "leaves"}].%ToJSON()
    Set id = ..ActiveEntry()
    Do $$$AssertEquals($CLASSMETHOD(site, "SetAside", id, "ut-admin", "unit test", "terminal", .detail), "", "an active entry is set aside: " _ detail)
    Do ..Save({"UT Kind Ward": "orders_results"})
    Do $$$AssertEquals(..Changes(id), expected, "a change since then is listed")
    Do ..Proved(id, "resume")
    Do $$$AssertEquals(..Propose(id, "resume", , .changes), "resume_change_unread", "and is to be read")
    // Suspended half an hour ago, changed 20 minutes ago, set aside now
    Set version = ##class(Shutter.Store.SiteProfile).Row().Version
    Do ..StoredAt(version, 20)
    Do ..Update("Shutter_Catalogue.SiteEntryEvent SET ""At"" = ? WHERE EntryId = ? AND Kind = 'set_aside'", ##class(Shutter.Util.Time).FromNow(-1800), id)
    Do $$$AssertEquals($CLASSMETHOD(site, "SetAside", id, "ut-admin", "set aside again", "terminal", .detail), "", "the suspended entry is set aside again: " _ detail)
    Do $$$AssertEquals(..Changes(id), expected, "what changed between the two is still listed")
    // Its row damaged and written again
    Set rid = $CLASSMETHOD(site, "RowId", id)
    Set ^Shutter.Catalogue.SiteEntryD(rid) = "not a list"
    Do $$$AssertEquals($CLASSMETHOD(site, "SetAside", id, "ut-admin", "its row is damaged", "terminal", .detail), "", "its row is written again: " _ detail)
    Do $$$AssertEquals(..Changes(id), expected, "and what changed is still listed")
    Do $$$AssertEquals($CLASSMETHOD(site, "ById", id).CreatedBy, "ut-author", "the row written again says who made the entry, from its history")
    // Resumed and suspended again, only what changed since counts
    Do ..Proved(id, "resume")
    Do $$$AssertEquals(..Propose(id, "resume", [(..#FIRST)], .changes, .detail), "", "proposed: " _ detail)
    Do $$$AssertEquals(..Decide(id, [(..#FIRST)], .changes, .detail), "", "resumed: " _ detail)
    Do $$$AssertEquals($CLASSMETHOD(site, "Suspend", id, "unit test", "ut-approver", "api", .entry, .detail), "", "suspended again: " _ detail)
    Do $$$AssertEquals(..Changes(id), "[]", "nothing changed since the last suspension")
}

/// The entry's description carries the changes for as long as it is suspended, and only then.
Method TestADescriptionCarriesTheChanges()
{
    Set site = "Shutter.Catalogue.SiteEntry"
    Set id = ..ActiveEntry()
    Do $$$AssertNotTrue($CLASSMETHOD(site, "ById", id).Describe(1).%IsDefined("resumeChanges"), "an active entry has none")
    Do $$$AssertEquals($CLASSMETHOD(site, "Suspend", id, "unit test", "ut-approver", "api", .entry, .detail), "", "suspended: " _ detail)
    Set o = $CLASSMETHOD(site, "ById", id).Describe()
    Do $$$AssertEquals($SELECT($ISOBJECT(o.%Get("resumeChanges")): o.resumeChanges.%ToJSON(), 1: "none"), "[]", "a suspended one with nothing changed has an empty list")
    Do ..Save({"UT Kind Ward": "orders_results"})
    Set expected = [{"receiver": (..#FIRST), "from": "current_state", "to": "orders_results", "change": "leaves"}].%ToJSON()
    Set listed = ""
    Set iter = $CLASSMETHOD(site, "List").%GetIterator()
    While iter.%GetNext(, .item) { If item.id = id Set listed = item.%Get("resumeChanges") }
    Do $$$AssertEquals($SELECT($ISOBJECT(listed): listed.%ToJSON(), 1: "none"), expected, "the list of the site's entries carries the change")
}

/// A reason as long as an approval's may be never pushes what the approver read out of the history, and a long list of
/// changes is counted where it isn't named.
Method TestTheHistoryKeepsWhatWasRead()
{
    Set id = ..SuspendedEntry()
    Set kinds = {"UT Kind Ward": "orders_results"}, read = [(..#FIRST)]
    For i = 1:1:60 {
        Do kinds.%Set("UT Kind Receiver With A Longer Name " _ i, "orders_results"), read.%Push("UT Kind Receiver With A Longer Name " _ i)
    }
    Do ..Save(kinds)
    Do ..Proved(id, "resume")
    Do $$$AssertEquals(..Propose(id, "resume", read, .changes, .detail), "", "61 changes read: " _ detail)
    Do $$$AssertTrue(..Event(id, "proposed").text ? .E1" and "1.N1" more".E, "the history counts what it doesn't name: " _ ..Event(id, "proposed").text)
    Do $$$AssertEquals(..Decide(id, read, .changes, .detail, "approve", $TRANSLATE($JUSTIFY("", 3000), " ", "r")), "", "approved with a long reason: " _ detail)
    Set text = ..Event(id, "approved").text
    Do $$$AssertTrue((text [ ..#FIRST) && (text ? .E1" and "1.N1" more".E), "what the approver read is kept: ..." _ $EXTRACT(text, *-200, *))
}

/// A save of the profile and a decision to resume wait for each other: while another process writes the profile, the
/// proposal answers busy rather than decide on a profile about to change.
Method TestADecisionWaitsForASaveUnderWay()
{
    Set id = ..SuspendedEntry()
    Do ..Proved(id, "resume")
    Kill ^Shutter.Test.SiteProfileLock
    Job ..HoldTheProfile()
    For i = 1:1:600 { Quit:($GET(^Shutter.Test.SiteProfileLock) '= "")  Hang 0.1 }
    Do $$$AssertEquals($GET(^Shutter.Test.SiteProfileLock), "held", "another process writes the profile")
    Do $$$AssertEquals(..Propose(id, "resume", , .changes, .detail), "busy", "the proposal waits, then says so")
    Do $$$AssertTrue(detail [ "profile", "naming the profile: " _ detail)
    Do $$$AssertEquals($TLEVEL, 0, "no transaction is left open")
    Do ..LetTheProfileGo()
    Do $$$AssertEquals(..Propose(id, "resume", , .changes, .detail), "", "once it is written the proposal goes: " _ detail)
}

/// And the other way round: a person's save (R19) works out under that lock what it does to the entries that apply. One that was
/// suspended when the person looked, and was resumed before they saved, is among them, so nothing is stored until it was read.
Method TestASaveReadsAnEntryResumedSince()
{
    Set store = "Shutter.Store.SiteProfile", id = ..SuspendedEntry(), sent = ..With({"UT Kind Ward": "orders_results"})
    Do $$$AssertEquals(##class(Shutter.Catalogue.SiteEntry).KindChanges($CLASSMETHOD(store, "Current"), sent).%Size(), 0, "a suspended entry gives the save nothing to read")
    Do ..Proved(id, "resume")
    Do $$$AssertEquals(..Propose(id, "resume", , .changes, .detail), "", "its resumption is proposed: " _ detail)
    Do $$$AssertEquals(..Decide(id, , .changes, .detail), "", "and approved: " _ detail)
    Set version = $CLASSMETHOD(store, "Current").version
    Set sc = $CLASSMETHOD(store, "Store", sent.%ToJSON(), "api", "ut", version, .current, [], .kinds)
    Do $$$AssertTrue($$$ISERR(sc) && ($SYSTEM.Status.GetErrorText(sc) [ "kind_change_unread"), "the save that names nothing read is refused: " _ $SYSTEM.Status.GetErrorText(sc))
    Set expected = [{"entry": (id), "receiver": (..#FIRST), "change": "leaves"}].%ToJSON(), listed = []
    If $ISOBJECT($GET(kinds)) { Set iter = kinds.%GetIterator() While iter.%GetNext(, .item) { Do listed.%Push({"entry": (item.entry), "receiver": (item.receiver), "change": (item.change)}) } }
    Do $$$AssertEquals(listed.%ToJSON(), expected, "with what it would do")
    Do $$$AssertEquals($CLASSMETHOD(store, "Current").version, version, "nothing is stored")
    Do $$$AssertEquals($DATA(^$LOCK("^Shutter.SiteProfile")), 0, "and no lock is left")
    Set sc = $CLASSMETHOD(store, "Store", sent.%ToJSON(), "api", "ut", version - 1, .current, [], .kinds)
    Do $$$AssertTrue($$$ISERR(sc) && ($SYSTEM.Status.GetErrorText(sc) [ "stale_version") && '$ISOBJECT($GET(kinds)), "one of an older profile is stale before anything is listed")
    Do $$$AssertStatusOK($CLASSMETHOD(store, "Store", sent.%ToJSON(), "api", "ut", version, .current, [(id)], .kinds), "naming the entry read, it goes")
    Do $$$AssertEquals(current, version + 1, "as the next version")
}

/// The profile's lock held in a process of its own until ^Shutter.Test.SiteProfileLock says release (two minutes at most).
ClassMethod HoldTheProfile()
{
    LOCK +^Shutter.SiteProfile:30
    If '$TEST Set ^Shutter.Test.SiteProfileLock = "not held" Quit
    Set ^Shutter.Test.SiteProfileLock = "held"
    For i = 1:1:1200 { Quit:($GET(^Shutter.Test.SiteProfileLock) = "release")  Hang 0.1 }
    LOCK -^Shutter.SiteProfile
    Set ^Shutter.Test.SiteProfileLock = "done"
}

/// The process that holds the profile's lock, if there is one, told to let it go, and waited for.
ClassMethod LetTheProfileGo()
{
    If $GET(^Shutter.Test.SiteProfileLock) = "held" {
        Set ^Shutter.Test.SiteProfileLock = "release"
        For i = 1:1:600 { Quit:($GET(^Shutter.Test.SiteProfileLock) = "done")  Hang 0.1 }
    }
    Kill ^Shutter.Test.SiteProfileLock
}

}
