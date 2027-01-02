/// The set gate, as a list for a person: of the messages to one operation item in an outage's window, which the engine
/// shows never reached the receiver and so could be sent again, and why each other one is not. It certifies nothing a send
/// would need: Shutter will not send these messages, and the words say so.
///
/// The item first (rules 2 and 7): the production running, the item enabled, its queue at 0, its Status not Retry and no
/// head message, so nothing is computed while anything is being tried; and its FailureTimeout read now neither -1 nor
/// unknown, since a resend into an operation that retries for ever reads Delivered for ever on an AR. A failed condition
/// gives set.status not_computed with set.reason naming it, never an empty list.
///
/// Then each origin header to the item created in the window, in header id order (the engine's own arrival order), into
/// one of five lists: queued (the engine, or a copy of it, is still trying: wait), closed (a ledger row closed it without a
/// send of its own: the receiver reported it already held it, or a person recorded it as handled by hand; read before its
/// copies, so a refused clone does not read as Shutter's failed resend), offered (status Error; every retained
/// log row a connection that never opened; the log reaching back past it; no production start or active message put back on
/// a queue since it was created, which is when an attempt can go unlogged; no copy resent by hand; no resend of Shutter's
/// but a never-opened clone, which then stands in the origin's place; and the patient check passed), reached (the receiver
/// took it on an attempt: a reply, a lost read, a read timeout) or refused (anything else, with its reason, Suspended and
/// the other set-aside statuses included). A candidate whose case one of the site's own entries stopped is refused, with the
/// entry and its instructions (SiteHold).
Class Shutter.Util.ResendSet [ Abstract ]
{

/// The version of these rules, which the set's digest and an approval bind.
Parameter SETPOLICYVERSION = "2026-11-15.1";

/// The words every surface shows with the set.
Parameter NOTSENT = "Shutter will not send these messages. Review them in the Message Viewer using the site's recovery procedure.";

Parameter NOTCURRENT = "Shutter has not checked whether this order or result is still current.";

/// The set for <var>item</var> in <var>ns</var> over the window <var>from</var> to <var>to</var> (the engine's
/// TimeCreated form, UTC), for the receiver name <var>receiver</var> Shutter's cases carry.
/// {"set": {"digest", "computedAt", "setPolicyVersion", "status", "reason"}, "lists": {"queued", "offered", "reached",
/// "refused", "closed"}, "words": {"first", "critical"}}.
ClassMethod Compute(ns As %String, item As %String, from As %String, to As %String, receiver As %String) As %DynamicObject
{
    Set state = ##class(Shutter.Util.EngineRead).ItemState(ns, item)
    Set isStock = ##class(Shutter.Util.EngineScope).IsStockTcp(ns, item)
    Set ft = ##class(Shutter.Util.EngineRead).ItemSetting(ns, item, "FailureTimeout", isStock)
    Set reason = ..ItemGate(state, ft)
    If reason '= "" Quit ..NotComputed(reason)
    Quit ..Lists(ns, item, from, to, receiver)
}

/// Rules 2 and 7 on what was read of the item: "" when the set may be computed, else the reason it is not.
ClassMethod ItemGate(state As %DynamicObject, ft As %DynamicObject) As %String
{
    Quit:'$ISOBJECT(state) "the item's state could not be read"
    Quit:state.answer'="ok" "the item's state could not be read: " _ state.why
    Quit:state.productionState'="running" "the production is not running"
    Quit:'state.enabled "the item is disabled"
    Quit:+state.queue>0 "the queue holds " _ (+state.queue) _ " message" _ $SELECT(+state.queue = 1: "", 1: "s") _ ": nothing is listed while anything is being tried"
    Quit:state.status="Retry" "the item is retrying a message: nothing is listed while anything is being tried"
    Quit:state.headHeaderId'="" "the engine is trying header " _ state.headHeaderId _ ": nothing is listed while anything is being tried"
    Quit:'$ISOBJECT(ft) "FailureTimeout could not be read, and unknown is treated as -1"
    Quit:ft.source="unknown" "FailureTimeout could not be read (" _ ft.why _ "), and unknown is treated as -1"
    Quit:(+ft.value=-1)&&(ft.value'="") "FailureTimeout is -1: the engine retries without limit, so a message sent again could read Delivered for ever"
    Quit ""
}

/// The five lists, the item's conditions already met.
ClassMethod Lists(ns As %String, item As %String, from As %String, to As %String, receiver As %String) As %DynamicObject
{
    Set out = ..Empty()
    Set out.set.status = "computed"
    Set headers = ..Origins(ns, item, from, to, .why)
    If why '= "" Quit ..NotComputed(why)
    // Rules 1 to 6 per header; the patient check after, on the candidates together, since the set's own cases are left out
    // of it, and its members out of the newer messages of both its rules while the engine has not delivered them.
    Set candidates = [], members = ""
    Set iter = headers.%GetIterator()
    While iter.%GetNext(, .h) {
        // A Completed header is in none of the lists (Place): its body is not read for that, since a busy receiver's window
        // holds thousands of them.
        Continue:(##class(Shutter.Util.EngineRead).StatusWord(h.status)="Completed")
        Set row = ..Row(ns, h)
        Set list = ..Place(ns, h, row)
        Continue:list=""
        // A message whose case one of the site's own entries stopped is held, with the entry and its instructions, for
        // the person who decides on its case (CONTRACTS 6.8): it never joins a set in silence.
        If list = "candidate" {
            Set why = ..SiteHold(ns, h.id, .siteCache)
            If (why = "") && (row.headerId '= h.id) Set why = ..SiteHold(ns, row.headerId, .siteCache)
            If why '= "" Set row.reason = why, list = "refused"
        }
        If list = "candidate" { Do candidates.%Push(row) Set members = members _ $LISTBUILD(row.headerId) } Else { Do out.lists.%Get(list).%Push(row) }
    }
    Set exclude = ..CasesOf(ns, candidates)
    // One pass: the merge read is made once for the set, then only for what arrived since.
    Do ##class(Shutter.Util.PatientCheck).Pass(1)
    Set iter = candidates.%GetIterator()
    While iter.%GetNext(, .row) {
        Set check = ##class(Shutter.Util.PatientCheck).Check(ns, item, row.headerId, receiver, exclude, members)
        If check.hold {
            Set row.reason = "held by the patient check: " _ check.why
            Do out.lists.refused.%Push(row)
        } Else {
            If check.older '= "" Set row.reason = row.reason _ $SELECT(row.reason '= "": "; ", 1: "") _ ..#OLDER _ " (control id " _ check.older _ "); each files under its own order"
            Do out.lists.offered.%Push(row)
        }
    }
    Do ##class(Shutter.Util.PatientCheck).Pass(0)
    Set out.set.digest = ..Digest(out.lists.offered)
    Quit out
}

/// The words an offered row's reason carries when a newer result of another order for the same patient reached the
/// receiver first: the card counts them.
Parameter OLDER = "older than a result of another order for the same patient that already reached the receiver";

/// Where one origin header goes: "queued", "closed", "reached", "refused", "candidate" or "" (Completed: none) (rules 1 to 6 passed). The row's
/// reason, sibling, closure and headerId (a never-opened clone of Shutter's stands in for the origin) are set here.
ClassMethod Place(ns As %String, h As %DynamicObject, row As %DynamicObject) As %String
{
    Set word = row.status
    If (word = "Queued") || (word = "Delivered") {
        Set row.reason = "the engine still has it: wait"
        Quit "queued"
    }
    // A Completed header got through: it is in none of the lists, only in the outage's settled counts.
    Quit:word="Completed" ""
    If word '= "Error" {
        // Suspended is the engine's own answer to the receiver's reply: nothing here says that the message arrived.
        Set row.reason = $SELECT(word = "Suspended": "Suspended: set aside in the engine, after the receiver's refusal as a rule. It will not go by itself: see its case", 1: $SELECT(word '= "": word, 1: "no status") _ ": set aside in the engine, a person's decision")
        Quit "refused"
    }
    // Rule 2: a ledger row that closed it without a send of its own, read before its copies (its refused clone would read
    // as Shutter's failed resend otherwise).
    If ..Closed(ns, row.headerId, row, .unread) Quit "closed"
    If unread Set row.reason = ..#LEDGERUNREAD Quit "refused"
    // Rules 5 and 6: copies of it in its session.
    Set sib = ##class(Shutter.Util.EngineRead).Siblings(ns, row.headerId)
    If sib.answer '= "ok" {
        Set row.reason = "its copies could not be read: " _ sib.why
        Quit "refused"
    }
    // A run reads the rules again for the header it is to send, which can be Shutter's own copy in its message's place: the header
    // that copy was made from is no copy, and ended in Error, or the copy would not be there. An older copy never takes its place.
    Set candidate = row.headerId, note = "", first = ##class(Shutter.Util.HandEntry).First(ns, row.headerId)
    Set iter = sib.rows.%GetIterator()
    While iter.%GetNext(, .s) {
        Continue:(s.headerId=first)&&(s.status="Error")
        Set at = ..Clock(s.at)
        Set row.sibling = {"headerId": (s.headerId), "status": (s.status), "at": (s.at)}
        If ##class(Shutter.Store.ResendRecord).IsOwnClone(ns, s.headerId) {
            // A never-opened clone of an earlier run, sent in the origin's place, closes the origin as its own row would.
            If ..Closed(ns, s.headerId, row, .unread) Return "closed"
            If unread Set row.reason = ..#LEDGERUNREAD Return "refused"
            If (s.status = "Error") && (..AttemptsOf(ns, s.headerId) = "never_opened") {
                Set:s.headerId>candidate candidate = s.headerId, note = "Shutter tried at " _ at _ "; the connection never opened"
                Continue
            }
            Set row.reason = "Shutter resent it at " _ at _ " and that copy reads " _ s.status
            Return "refused"
        }
        If (s.status = "Queued") || (s.status = "Delivered") {
            Set row.reason = "a copy " _ $SELECT(s.edited: "edited and ", 1: "") _ "resent by hand at " _ at _ " is being tried: wait"
            Return "queued"
        }
        Set row.reason = $SELECT(s.edited: "edited and ", 1: "") _ "resent by hand at " _ at _ $SELECT(s.status '= "Completed": " and that copy reads " _ s.status, 1: "")
        Return "refused"
    }
    // Rule 3: every retained row a connection that never opened.
    Set attempts = ..AttemptsOf(ns, candidate)
    Set row.attempts = attempts
    If attempts = "reached_receiver" {
        Set row.reason = "the receiver took it on an attempt (a reply, a lost read or a read timeout): do not send it again before checking the receiver"
        Quit "reached"
    }
    If attempts '= "never_opened" {
        Set row.reason = $CASE(attempts, "no_rows": "the engine's log keeps no attempt for it", : "the engine's log does not show what its attempts did")
        Quit "refused"
    }
    // Rule 4: the log reaches back past it, so no age purge took its history.
    Set back = ##class(Shutter.Util.EngineRead).LogReachesBack(ns, candidate)
    If back.answer '= "yes" {
        Set row.reason = "the engine's log does not reach back to it, so its attempts may have been purged"
        Quit "refused"
    }
    // Rule 8: no stop or crash since it was created, for it or the origin it stands for. Inside one job's uninterrupted
    // handling the engine logs every change of an attempt's words, so a reached attempt always leaves a row; an attempt cut
    // off by a stop or a crash leaves none.
    Set ids = $LISTBUILD(candidate) _ $SELECT(candidate '= row.headerId: $LISTBUILD(row.headerId), 1: "")
    For i = 1:1:$LISTLENGTH(ids) {
        Set cut = ##class(Shutter.Util.EngineRead).Interrupted(ns, $LIST(ids, i))
        Continue:cut.answer="no"
        Set row.reason = $SELECT(cut.answer = "yes": "the production started or the engine put a message back on its queue at " _ ..Clock(cut.at) _ ", after this message was created: an attempt cut off by a stop or a crash leaves no row in the log, so it may have reached the receiver", 1: "whether a stop or a crash came during its attempts could not be read: " _ cut.why)
        Return "refused"
    }
    If candidate '= row.headerId Set row.headerId = candidate, row.reason = note
    Quit "candidate"
}

/// The reason of a message whose ledger rows could not be read.
Parameter LEDGERUNREAD = "Shutter's own record of what became of it could not be read, so it may have been entered at the receiver, or be held there, already";

/// Whether a ledger row closed <var>headerId</var> without a send of its own (closed_as_present or handled_by_hand): the
/// row's closure, closedBy, closedAt and reason are set from it. A person's record is under the message's first header
/// (Shutter.Util.HandEntry), so it closes Shutter's copies of it too. unread is 1 when the ledger could not be read.
ClassMethod Closed(ns As %String, headerId As %String, row As %DynamicObject, Output unread As %Boolean) As %Boolean
{
    Set c = ##class(Shutter.Store.ResendRecord).ClosedFor(ns, headerId, $LISTBUILD(##class(Shutter.Util.HandEntry).First(ns, headerId)), .unread)
    Quit:'$ISOBJECT(c) 0
    Set row.closure = c.closure, row.closedBy = c.by, row.closedAt = c.at
    Set row.reason = ##class(Shutter.Util.Json).Str(c, "words")
    Quit 1
}

/// The origin headers to the item created in the window, oldest first: not a copy (Resent 0 or empty, no "Resent "
/// description), each {"id", "status", "timeCreated", "bodyId"}. why is set when the read failed.
ClassMethod Origins(ns As %String, item As %String, from As %String, to As %String, Output why As %String) As %DynamicArray
{
    Set why = "", list = []
    New $NAMESPACE
    Try {
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID, Status, TimeCreated, MessageBodyId FROM Ens.MessageHeader WHERE TargetConfigName = ? AND TimeCreated >= ? AND TimeCreated <= ? AND (Resent IS NULL OR Resent = 0) AND (Description IS NULL OR NOT (Description %STARTSWITH 'Resent ')) ORDER BY ID", item, from, to)
        If rs.%SQLCODE < 0 {
            Set why = "the engine's headers could not be read (" _ rs.%Message _ ")"
        } Else {
            While rs.%Next() { Do list.%Push({"id": (rs.%Get("ID")), "status": (rs.%Get("Status")), "timeCreated": (rs.%Get("TimeCreated")), "bodyId": (rs.%Get("MessageBodyId"))}) }
            // A read that broke off part way is no list of the window: nothing is offered from it.
            If rs.%SQLCODE < 0 Set why = "the engine's headers could not all be read (" _ rs.%Message _ ")"
        }
    } Catch err {
        Set why = "the engine's headers could not be read (" _ err.DisplayString() _ ")"
    }
    Quit list
}

/// A Row: {"headerId", "controlId", "timeCreated", "status", "attempts", "reason", "patient": {"id", "authority"},
/// "sibling", "acts", "closure", "closedBy", "closedAt"}. acts is composed on read from the receiver's profile
/// (Shutter.API.Outages), as the words are; closure and the two beside it are set for a row of the closed list.
ClassMethod Row(ns As %String, h As %DynamicObject) As %DynamicObject
{
    Set row = {"headerId": (h.id), "controlId": "", "timeCreated": (h.timeCreated), "status": (##class(Shutter.Util.EngineRead).StatusWord(h.status)), "attempts": "", "reason": "", "patient": {"id": "", "authority": ""}, "sibling": null, "acts": [], "closure": null, "closedBy": null, "closedAt": null}
    // The body copied here (Shutter.Util.MessageCopy): read in the watched namespace, judged in Shutter's.
    Set msg = ##class(Shutter.Util.MessageCopy).Of(ns, h.id)
    If $ISOBJECT(msg) {
        Set row.controlId = msg.GetValueAt("MSH:10")
        Set p = ##class(Shutter.Util.PatientCheck).Patients(msg)
        If p.%Size() && p.%Get(0).keys.%Size() Set row.patient = {"id": (p.%Get(0).keys.%Get(0).identifier), "authority": (p.%Get(0).keys.%Get(0).authority)}
    }
    Quit row
}

/// Rule 3's answer for one header: EngineWords.Attempts on its log rows, "unknown" when they could not be read.
/// unanswered is 1 when the receiver may have taken it without an answer, as Attempts says, and "" when the rows could not be
/// read. The patient check asks this of the newer messages (Shutter.Util.PatientCheck.Fate), and judges the rows, which
/// <var>read</var> hands on, a second time and more carefully where this doesn't say that no answer came.
ClassMethod AttemptsOf(ns As %String, headerId As %String, Output unanswered As %Boolean, Output read As %DynamicArray) As %String
{
    Set unanswered = "", read = ""
    Set rows = ##class(Shutter.Util.EngineRead).LogRows(ns, headerId)
    Quit:rows.answer'="ok" "unknown"
    Set read = rows.rows
    Quit ##class(Shutter.Util.EngineWords).Attempts(read, .unanswered)
}

/// Why a message is held for its case: "held by the site's own scenario L1 on case C-000123: " and the entry's
/// instructions, when one of the site's own entries stopped a case on the header, else "". Read when the set is listed and
/// again before each send.
/// A case whose evidence was collected before an entry was activated is held by that entry too, and a message whose cases
/// cannot be read, or whose entries cannot be told, is held all the same (Shutter.Catalogue.SiteEntry.StoppedCase).
/// <var>cache</var> keeps the active entries for one pass.
ClassMethod SiteHold(ns As %String, headerId As %String, ByRef cache) As %String
{
    Set cases = ..CaseRows(ns, headerId, .failed), iter = cases.%GetIterator()
    If failed Quit "held by the site's own entries' rule: Shutter's cases on this message could not be read, so whether one of the site's own entries stopped one cannot be told"
    While iter.%GetNext(, .one) {
        Set case = ##class(Shutter.Store.Case).%OpenId(one.id)
        If '$ISOBJECT(case) Return "held by the site's own entries' rule: case " _ one.caseId _ " on this message could not be read"
        Set stopped = ##class(Shutter.Catalogue.SiteEntry).StoppedCase(case, .cache)
        Continue:'$ISOBJECT(stopped)
        Set who = $SELECT(stopped.entry '= "": "the site's own scenario " _ stopped.entry, 1: "the site's own entries' rule")
        // A case already closed is said as it is, so the refusal is never read as one still waiting.
        Set state = $SELECT(case.State = "resolved": "its case was closed" _ $SELECT(case.Disposition '= "": " (" _ case.Disposition _ ")", 1: "") _ $SELECT(case.ClosedAt '= "": " at " _ case.ClosedAt, 1: "") _ ", and the hold stays", 1: "a person decides on its case")
        Set why = "held by " _ who _ " on case " _ one.caseId _ ": " _ $SELECT(stopped.entry = "": "the site's own entries cannot be told for it (" _ stopped.unread _ "); ", 1: "") _ state
        If stopped.instructions '= "" Set why = why _ ". The site's instructions: " _ stopped.instructions
        Return why
    }
    Quit ""
}

/// The case ids of the candidates' messages: Shutter's cases on those headers in ns, which the patient check leaves out.
ClassMethod CasesOf(ns As %String, rows As %DynamicArray) As %List
{
    Set ids = ""
    Set iter = rows.%GetIterator()
    While iter.%GetNext(, .row) {
        Set cases = ..CaseRows(ns, row.headerId)
        Set c = cases.%GetIterator()
        While c.%GetNext(, .one) { Set:'$LISTFIND(ids, one.caseId) ids = ids _ $LISTBUILD(one.caseId) }
    }
    Quit ids
}

/// Shutter's cases on one header of ns, oldest first: [{"id", "caseId", "state"}]. A copy of Shutter's own has the cases of its
/// message's first header, which are the ones that name it. A case from another production names
/// its header there by SourceNamespace and OriginHeaderId; its SourceHeaderId is Shutter's own stored copy, a header of
/// Shutter's namespace, whose id can equal any header id of another namespace, so it is never matched against ns. A case
/// of Shutter's own feed (no SourceNamespace) names a header of Shutter's namespace, so it counts only when ns is the one
/// this runs in. Called in Shutter's namespace.
/// <var>failed</var> is 1 when the query failed or stopped at a row it could not read: the rows are then not all of them.
ClassMethod CaseRows(ns As %String, headerId As %String, Output failed As %Boolean) As %DynamicArray
{
    Set out = [], failed = 0
    Quit:(ns="")||(headerId="") out
    Set local = ($ZCONVERT(ns, "U") = $ZCONVERT($NAMESPACE, "U")), first = ##class(Shutter.Util.HandEntry).First(ns, headerId)
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID, CaseId, State FROM Shutter_Store.""Case"" WHERE (SourceNamespace = ? AND OriginHeaderId IN (?, ?)) OR (? = 1 AND (SourceNamespace IS NULL OR SourceNamespace = '') AND (OriginHeaderId IN (?, ?) OR SourceHeaderId IN (?, ?))) ORDER BY ID", ns, headerId, first, local, headerId, first, headerId, first)
    If rs.%SQLCODE < 0 Set failed = 1 Quit out
    Set rsc = $$$OK
    Try {
        While rs.%Next(.rsc) { Do out.%Push({"id": (rs.%Get("ID")), "caseId": (rs.%Get("CaseId")), "state": (rs.%Get("State"))}) }
    } Catch ex {
        Set rsc = ex.AsStatus()
    }
    If $$$ISERR(rsc) || (rs.%SQLCODE < 0) Set failed = 1
    Quit out
}

/// SHA-256, hex, of the rules' version and the offered header ids in order.
ClassMethod Digest(offered As %DynamicArray) As %String
{
    Set text = ..#SETPOLICYVERSION
    Set iter = offered.%GetIterator()
    While iter.%GetNext(, .row) { Set text = text _ "|" _ row.headerId }
    Set hash = $SYSTEM.Encryption.SHAHash(256, $ZCONVERT(text, "O", "UTF8")), hex = ""
    For i = 1:1:$LENGTH(hash) { Set hex = hex _ $ZCONVERT($TRANSLATE($JUSTIFY($ZHEX($ASCII(hash, i)), 2), " ", "0"), "L") }
    Quit hex
}

ClassMethod Empty() As %DynamicObject
{
    Quit {"set": {"digest": "", "computedAt": (##class(Shutter.Util.Time).NowUTC()), "setPolicyVersion": (..#SETPOLICYVERSION), "status": "", "reason": ""}, "lists": {"queued": [], "offered": [], "reached": [], "refused": [], "closed": []}, "words": {"first": (..#NOTSENT), "critical": (..#NOTCURRENT)}}
}

ClassMethod NotComputed(reason As %String) As %DynamicObject
{
    Set out = ..Empty()
    Set out.set.status = "not_computed", out.set.reason = reason
    Quit out
}

/// HH:MM of an engine time ("2026-11-09 03:12:01.123"), or the time as given.
ClassMethod Clock(time As %String) As %String [ Private ]
{
    Set t = $PIECE($TRANSLATE(time, "T", " "), " ", 2)
    Quit $SELECT(t '= "": $EXTRACT(t, 1, 5), 1: time)
}

}
