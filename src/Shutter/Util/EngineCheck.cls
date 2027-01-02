/// The gate's one check of the engine's hands, for a write on a case from a stock HL7 TCP operation (a hook in
/// Shutter.Operation.Gate's ordering): a message the engine is still trying, or has delivered, must not also be written by
/// Shutter, and one the receiver may hold needs a person. Scope is read first and an unknown scope blocks, as an unknown
/// prerequisite always does. Read reads, Judge is the table, and Settle does what a block means for the case.
/// Called from the Gate, a production job, which may switch namespace; the REST process can't.
Class Shutter.Util.EngineCheck Extends %RegisteredObject
{

/// The message's custody and words as they read now, and the gate's row for them.
ClassMethod Row(case As Shutter.Store.Case) As %DynamicObject
{
    Quit ..Judge(..Read(case))
}

/// Everything Judge weighs: { "scope", "why", "namespace", "item", "receiver", "ackRoute", "deliveryHeader", "headers": [ {
/// "headerId", "custody", "status", "itemStatus", "completedAt", "why", "attempts" } ], "effectiveAck", "ackReason" }. The
/// delivery header comes first in headers, then its siblings; attempts is read for a settled header, the acknowledgement
/// level only when a header reads delivered. Never throws: a failed read leaves scope or a custody at unreadable.
ClassMethod Read(case As Shutter.Store.Case) As %DynamicObject
{
    Set facts = {"scope": "unreadable", "why": "", "namespace": (case.SourceNamespace), "item": "", "receiver": (case.Receiver), "deliveryHeader": "", "headers": [], "effectiveAck": "", "ackReason": ""}
    Do facts.%Set("ackRoute", ..AckRoute(case), "boolean")
    Try {
        Set ns = case.SourceNamespace
        Set item = ##class(Shutter.Util.EngineScope).ItemOf(ns, case)
        Set facts.item = item
        Set stock = ##class(Shutter.Util.EngineScope).IsStockTcp(ns, item)
        Set facts.scope = stock
        If (stock '= "yes") && (stock '= "base") Quit
        Set delivery = ##class(Shutter.Util.EngineRead).DeliveryHeader(ns, case.OriginHeaderId, item)
        If delivery.answer '= "found" {
            Set facts.scope = "unreadable", facts.why = delivery.why
            Quit
        }
        Set facts.deliveryHeader = delivery.headerId
        Do facts.headers.%Push(..HeaderFacts(ns, item, delivery.headerId))
        Set siblings = ##class(Shutter.Util.EngineRead).Siblings(ns, delivery.headerId)
        If siblings.answer '= "ok" {
            Set facts.scope = "unreadable", facts.why = siblings.why
            Quit
        }
        Set iter = siblings.rows.%GetIterator()
        While iter.%GetNext(.i, .row) {
            Set h = ..HeaderFacts(ns, item, row.headerId)
            Do h.%Set("edited", row.edited, "boolean")
            Do facts.headers.%Push(h)
        }
        If ..AnyDelivered(facts.headers) {
            Set level = ##class(Shutter.Store.SiteProfile).ReceiverAckLevel(case.Receiver)
            Set facts.effectiveAck = ..AckAt(ns, item, stock, level, .reason), facts.ackReason = reason
        }
    } Catch ex {
        Set facts.scope = "unreadable", facts.why = ex.DisplayString()
    }
    Quit facts
}

/// One header's custody and, once the engine has settled it, its words.
ClassMethod HeaderFacts(ns As %String, item As %String, headerId As %String) As %DynamicObject [ Private ]
{
    Set custody = ##class(Shutter.Util.EngineRead).Custody(ns, item, headerId)
    Set h = {"headerId": (headerId), "custody": (custody.answer), "status": (custody.headerStatus), "itemStatus": (custody.itemStatus), "completedAt": (custody.completedAt), "why": (custody.why), "attempts": ""}
    If custody.answer = "settled" {
        Set rows = ##class(Shutter.Util.EngineRead).LogRows(ns, headerId)
        If rows.answer = "ok" {
            Set h.attempts = ##class(Shutter.Util.EngineWords).Attempts(rows.rows)
            // Written and no answer: the receiver may have it from here, where another header was delivered.
            Do h.%Set("twice", ##class(Shutter.Operation.OutageClose).MoreThanOnce("", rows.rows), "boolean")
        } Else {
            // A log that could not be read says nothing of the attempts: that is an unreadable engine, not unknown words.
            Set h.custody = "unreadable", h.why = rows.why
        }
    } ElseIf custody.answer = "delivered" {
        Set rows = ##class(Shutter.Util.EngineRead).LogRows(ns, headerId)
        If rows.answer = "ok" Do h.%Set("twice", ##class(Shutter.Operation.OutageClose).MoreThanOnce("", rows.rows), "boolean")
    }
    Quit h
}

/// What a Completed header can claim at this item, from the site's declaration and the item's reply settings as read now.
/// A class that overrides the reply handling can't be read that way, whatever its settings say.
ClassMethod AckAt(ns As %String, item As %String, stock As %String, level As %String, Output reason As %String) As %String [ Private ]
{
    Set actions = "unknown", getReply = ""
    If stock = "yes" {
        Set read = ##class(Shutter.Util.EngineRead).ItemSetting(ns, item, "ReplyCodeActions", stock)
        If read.source '= "unknown" Set actions = read.value
        Set read = ##class(Shutter.Util.EngineRead).ItemSetting(ns, item, "GetReply", stock)
        If read.source '= "unknown" Set getReply = read.value
    }
    Quit ##class(Shutter.Util.EngineWords).EffectiveAck(level, actions, getReply, .reason)
}

/// Whether the case came from the application-ACK feed: the engine had finished with its message before the case existed.
/// Decided by the route and never by the clock: an alert can open a case after the engine delivered.
ClassMethod AckRoute(case As Shutter.Store.Case) As %Boolean
{
    Quit $EXTRACT(case.FailureReasonCode, 1, 4) = "ack_"
}

ClassMethod AnyDelivered(headers As %DynamicArray) As %Boolean [ Private ]
{
    Set iter = headers.%GetIterator()
    While iter.%GetNext(.i, .h) {
        If h.custody = "delivered" Return 1
    }
    Quit 0
}

/// The table, from what Read found: the gate's row, with what Settle needs under "engine". In order: scope; a header the
/// engine holds; an unread one; a delivered one, by route; then the words of what has settled.
ClassMethod Judge(facts As %DynamicObject) As %DynamicObject
{
    If facts.scope = "no" Quit ..Answer("pass", "ENGINE_NOT_IN_SCOPE", "The target is not a stock HL7 TCP operation; the engine's hands are not read here")
    If facts.scope = "unreadable" Quit ..Unreadable($SELECT(facts.why '= "": facts.why, 1: "the item or its class could not be read"))
    Set (engine, unread, delivered, held) = "", (twice, perhaps) = 0
    Set iter = facts.headers.%GetIterator()
    While iter.%GetNext(.i, .h) {
        If (h.custody = "engine") && (engine = "") Set engine = h
        If (h.custody '= "engine") && (h.custody '= "delivered") && (h.custody '= "settled") && (unread = "") Set unread = h
        If h.%Get("twice") || ((h.custody = "delivered") && $ISOBJECT(delivered)) Set twice = 1
        If (h.custody = "settled") && (h.attempts = "unknown") Set perhaps = 1
        // The message itself before a copy that somebody edited.
        If (h.custody = "delivered") && ((delivered = "") || (delivered.%Get("edited") && 'h.%Get("edited"))) Set delivered = h
        If (h.custody = "settled") && (h.attempts '= "never_opened") && (held = "") Set held = h
    }
    If $ISOBJECT(engine) {
        Set row = ..Answer("block", "ENGINE_STILL_TRYING", "The engine is still trying this message at the receiver (status " _ engine.status _ ", operation " _ engine.itemStatus _ "): a resend now would deliver it twice. The case waits; it is judged again when the engine has finished.")
        Set row.engine = {"marker": (facts.namespace _ ":" _ engine.headerId)}
        Quit row
    }
    If $ISOBJECT(unread) Quit ..Unreadable(unread.why)
    If facts.headers.%Size() = 0 Quit ..Unreadable("no delivery header")
    Set clock = ""
    If $ISOBJECT(delivered) Set clock = ..LocalTime(delivered.completedAt)
    If $ISOBJECT(delivered) && 'facts.ackRoute {
        Set words = ##class(Shutter.Util.EngineWords).DeliveredWords(delivered.headerId, clock, facts.effectiveAck, facts.ackReason)
        // Another attempt, of this header or of a copy somebody sent, wrote the message and had no answer, or was delivered too. Or
        // the log says nothing known of it, as at the engine's own lock fault after a delivery: then it may have.
        Set entry = ##class(Shutter.Store.SiteProfile).Receiver(facts.receiver), duplicates = $SELECT($ISOBJECT(entry): entry.%Get("duplicates"), 1: "")
        If (twice || perhaps) && (##class(Shutter.Util.Json).Str(duplicates, "behaviour") '= "refuses") {
            Set words = words _ $SELECT(twice: " Another attempt reached the receiver too", 1: " An earlier attempt may have reached the receiver too") _ ", so it may hold this message twice: check there."
        }
        // What an edited copy said is not known here, so its delivery closes nothing: a person compares the two.
        Set edited = ''delivered.%Get("edited")
        Set:edited words = words _ " Somebody edited the message before sending it again, so check that the receiver has what this case is about."
        Set open = (facts.effectiveAck = "not_established") || edited
        Set row = ..Answer("block", "ENGINE_DELIVERED", $SELECT(open: words, 1: "The engine delivered this message itself" _ $SELECT(clock '= "": " at " _ $EXTRACT(clock, 12, 16), 1: "") _ " (header " _ delivered.headerId _ "): nothing to resend."))
        Set row.engine = {"words": (words)}
        Do row.engine.%Set("established", 'open, "boolean")
        Quit row
    }
    If $ISOBJECT(held) Quit ..Answer("block", "RECEIVER_MAY_HOLD_IT", "The receiver may hold this message: its first attempt reached the receiver (the connection was lost after the frame was written, a read timed out, or the log does not say), and the operation then gave up. A resend could file it twice. A person checks the receiver's own screen first.")
    If $ISOBJECT(delivered) Quit ..Answer("pass", "ENGINE_SETTLED", "The engine had finished with this message (Completed" _ $SELECT(clock '= "": " at " _ $EXTRACT(clock, 12, 16), 1: "") _ ") before the case opened: the receiver's acknowledgement feed raised it")
    Quit ..Answer("pass", "ENGINE_SETTLED", "The engine has finished with this message, and every attempt in its retained log failed before a connection opened")
}

/// What the gate's engine blocks mean for the case. Still trying: blocked, waiting on the engine. May hold it: blocked for a
/// person, the receiver's screen in the headline. Delivered: resolved with the engine's words and the plan's disposition kept, or
/// blocked for a person when those words can't establish acceptance or the case is one a Completed header doesn't settle.
/// A case one of the site's own entries stopped is never resolved here: the delivery is noted on it and it is blocked for
/// the person, with the site's instructions (CONTRACTS 6.8).
ClassMethod Settle(case As Shutter.Store.Case, row As %DynamicObject, checks As %DynamicArray, ref As %String) As %Status
{
    Set code = ##class(Shutter.Util.Json).Str(row, "reason_code")
    Set detail = ##class(Shutter.Util.Json).Str(row, "detail")
    Set engine = row.%Get("engine")
    If code = "ENGINE_STILL_TRYING" {
        Set case.WaitsOnEngine = ##class(Shutter.Util.Json).Str(engine, "marker")
        Set case.Headline = "Waiting for the engine: it is still trying this message at " _ case.Receiver
        Quit case.Transition("blocked", detail, "gate", ref)
    }
    If code = "RECEIVER_MAY_HOLD_IT" {
        // A receiver that answered with a refusal has said what it did with the message: its answer comes before its screen.
        Set case.Headline = "Stopped for a person: the receiver " _ $SELECT(##class(Shutter.Store.BlockReason).AfterFailure(case) = "refused": "refused this message, so read its answer first", 1: "may hold this message, so check its own screen first")
        Quit case.Transition("blocked", detail, "gate", ref)
    }
    Set words = ##class(Shutter.Util.Json).Str(engine, "words")
    Set case.Outcome = words
    If ##class(Shutter.Util.Json).Bool(engine, "established") && ..Resolvable(case, checks) {
        // A case one of the site's own entries stopped is never closed without a person (CONTRACTS 6.8, R18): what the
        // engine did goes on the case as a note, and the case waits for the person with the site's instructions.
        Set stopped = ##class(Shutter.Catalogue.SiteEntry).StoppedCase(case)
        If $ISOBJECT(stopped) {
            Set note = "The engine delivered this message (" _ words _ "); " _ ##class(Shutter.Catalogue.SiteEntry).StoppedWords(stopped) _ ". The case is left for them"
            Set sc = case.Note("note", note, "gate", ref)
            Quit:$$$ISERR(sc) sc
            Set label = ##class(Shutter.Catalogue.SiteEntry).StoppedLabel(stopped)
            Set case.Headline = "Stopped for a person: the engine delivered this message, and " _ label _ " asks a person"
            Quit case.Transition("blocked", $ZCONVERT($EXTRACT(label), "U") _ $EXTRACT(label, 2, *) _ " holds this case, so the engine's delivery does not close it: a person decides", "gate", ref)
        }
        Set case.Headline = words
        Quit case.Transition("resolved", words, "gate", ref)
    }
    Set case.Headline = "Stopped for a person: " _ ##class(Shutter.Util.Json).Clip(words, 200)
    Quit case.Transition("blocked", words, "gate", ref)
}

/// Whether a Completed header can close this case: only a delivery the engine was failing to make, and no identity conflict.
/// A receiver's refusal or a message that maps to nothing isn't settled by the transport finishing.
ClassMethod Resolvable(case As Shutter.Store.Case, checks As %DynamicArray) As %Boolean
{
    If (case.FailureKind '= "delivery_failed") && (case.FailureKind '= "uncertain_outcome") Quit 0
    Set iter = checks.%GetIterator()
    While iter.%GetNext(.i, .c) {
        If ##class(Shutter.Util.Json).Str(c, "reason_code") = "PATIENT_MISMATCH" Return 0
    }
    Quit 1
}

/// The most open cases one pass of NoteDeliveries looks at, and the seconds between two passes.
Parameter NOTECASES = 200;

Parameter NOTEEVERY = 30;

/// Says on an open case that the engine has delivered its message since, where nothing else looks again: a case that waits for a
/// person with a message Shutter does not resend from it (an order, a result, an appointment, or anything to an orders and
/// results receiver). The headline becomes the engine's sentence and the event is noted; the state stays, since a person closes
/// such a case. The Case Releaser's sweep calls it, as the production's user. A pass goes on where the one before it stopped,
/// from the newest case to the oldest and round again, so none is out of reach behind NOTECASES newer ones. Answers how many
/// cases it wrote on; looked is the row ids it looked at.
ClassMethod NoteDeliveries(force As %Boolean = 0, Output looked As %List) As %Integer
{
    Set looked = ""
    Set now = ##class(Shutter.Util.Time).EpochSeconds(), at = $GET(^Shutter.Release("noted_at")), noted = 0, ids = ""
    If 'force && (at '= "") && (now >= at) && ((now - at) < ..#NOTEEVERY) Quit 0
    Set ^Shutter.Release("noted_at") = now
    Set below = $GET(^Shutter.Release("noted_below"))
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP " _ ..#NOTECASES _ " ID FROM Shutter_Store.""Case"" WHERE ID < ? AND State IN ('blocked', 'escalated') AND FailureOutcome IN ('error', 'uncertain', 'rejected') AND WaitsOnEngine IS NULL AND OriginHeaderId IS NOT NULL AND SourceNamespace IS NOT NULL AND DocumentJSON IS NULL ORDER BY ID DESC", $SELECT(below = "": 999999999999999, 1: below))
    While rs.%Next() { Set ids = ids _ $LISTBUILD(rs.%Get("ID")) }
    // A pass that wasn't full reached the oldest: the next one begins with the newest again.
    If $LISTLENGTH(ids) < ..#NOTECASES { Kill ^Shutter.Release("noted_below") } Else { Set ^Shutter.Release("noted_below") = $LIST(ids, *) }
    Set looked = ids
    For i = 1:1:$LISTLENGTH(ids) {
        Set case = ##class(Shutter.Store.Case).%OpenId($LIST(ids, i))
        Continue:'$ISOBJECT(case)
        Continue:'..Notable(case)
        If ..NoteDelivery(case, ..Read(case)) Set noted = noted + 1
    }
    Quit noted
}

/// Whether nothing but NoteDeliveries looks at the engine again for this open case, and it doesn't say so yet.
ClassMethod Notable(case As Shutter.Store.Case) As %Boolean
{
    If ##class(Shutter.Store.BlockReason).SaysDelivered(case) Quit 0
    Quit case.NotModelled() || ##class(Shutter.Store.BlockReason).OrderOrResult(case)
}

/// Writes the engine's sentence on the open case when Judge says of Read's facts that the message was delivered. Not where
/// Shutter's own ledger names one of its headers, since the sentence says that Shutter resent nothing, and not on a case that one
/// of the site's entries holds: that one keeps the site's instructions. Nor where the header the receiver refused reads Completed
/// itself, since an operation's reply actions can complete a refused message: only a copy sent since says anything. The headline alone is written, and only while the case is
/// as it was read: the workflow or a person may be writing it. Answers whether it wrote.
ClassMethod NoteDelivery(case As Shutter.Store.Case, facts As %DynamicObject) As %Boolean
{
    Set row = ..Judge(facts)
    If ##class(Shutter.Util.Json).Str(row, "reason_code") '= "ENGINE_DELIVERED" Quit 0
    If (case.FailureOutcome = "rejected") && ..OwnCompleted(facts) Quit 0
    If ..InLedger(facts) || $ISOBJECT(##class(Shutter.Catalogue.SiteEntry).StoppedCase(case)) Quit 0
    Set id = case.%Id(), words = $EXTRACT(row.engine.words, 1, 500), was = case.Headline
    &sql(UPDATE Shutter_Store."Case" SET Headline = :words WHERE ID = :id AND State IN ('blocked', 'escalated') AND Headline = :was)
    If (SQLCODE '= 0) || (%ROWCOUNT = 0) Quit 0
    Set sc = case.Note("note", words _ " The case stays open: a person closes it.", "system")
    Quit 1
}

/// Whether the case's own header is among the delivered ones.
ClassMethod OwnCompleted(facts As %DynamicObject) As %Boolean [ Private ]
{
    Set iter = facts.headers.%GetIterator()
    While iter.%GetNext(.i, .h) { If (h.custody = "delivered") && (h.headerId = facts.deliveryHeader) Return 1 }
    Quit 0
}

/// Whether a row of Shutter's ledger names one of the message's headers, as the one that failed or the one Shutter made. A row
/// that a stopped run never sent doesn't count; a ledger that can't be read does.
ClassMethod InLedger(facts As %DynamicObject) As %Boolean [ Private ]
{
    Set ns = facts.namespace, iter = facts.headers.%GetIterator()
    While iter.%GetNext(.i, .h) {
        Set id = h.headerId
        &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.ResendRecord WHERE Namespace = :ns AND (OriginHeaderId = :id OR NewHeaderId = :id) AND State <> 'stopped')
        If (SQLCODE < 0) || (n > 0) Return 1
    }
    Quit 0
}

ClassMethod Unreadable(why As %String) As %DynamicObject [ Private ]
{
    Quit ..Answer("unknown", "ENGINE_UNREADABLE", "The engine's record of this message could not be read (" _ ##class(Shutter.Util.Json).Clip(why, 200) _ "), so whether it is still trying it is not known. Nothing is sent")
}

ClassMethod Answer(result As %String, code As %String, detail As %String) As %DynamicObject [ Private ]
{
    Set c = {}
    Set c.check = "ordering", c.result = result, c."reason_code" = code, c.detail = detail
    Quit c
}

/// The engine's UTC time as this instance's local "yyyy-mm-dd hh:mm:ss", the form a person's words want; as given if it won't
/// convert, or "" for none.
ClassMethod LocalTime(utc As %String) As %String [ Private ]
{
    If utc = "" Quit ""
    Try {
        Set local = ##class(%UTC).ConvertUTCtoLocal($EXTRACT(utc, 1, 19))
    } Catch ex {
        Set local = utc
    }
    Quit local
}

}
