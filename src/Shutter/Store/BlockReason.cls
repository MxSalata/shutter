/// The catalogue of blocked reasons: for each reason code the gate or the workflow can produce,
/// what is missing, the next permitted action, who owns it and what triggers a re-evaluation. The
/// texts come from knowledge/block-reasons.json; the app renders them beside a blocked case.
Class Shutter.Store.BlockReason Extends (%Persistent, %JSON.Adaptor)
{

Property Code As %String(%JSONFIELDNAME = "code", MAXLEN = 64) [ Required ];

Index CodeIdx On Code [ Unique ];

Property Title As %String(%JSONFIELDNAME = "title", MAXLEN = 200);

Property Prerequisite As %String(%JSONFIELDNAME = "prerequisite", MAXLEN = 1000);

Property NextAction As %String(%JSONFIELDNAME = "nextAction", MAXLEN = 1000);

Property Owner As %String(%JSONFIELDNAME = "owner", MAXLEN = 100);

Property ReevaluateWhen As %String(%JSONFIELDNAME = "reevaluateWhen", MAXLEN = 1000);

Property Text As %String(%JSONFIELDNAME = "text", MAXLEN = 4000);

ClassMethod ByCode(code As %String) As Shutter.Store.BlockReason
{
    Set id = ""
    &sql(SELECT ID INTO :id FROM Shutter_Store.BlockReason WHERE Code = :code)
    If (SQLCODE '= 0) || (id = "") Quit ""
    Quit ..%OpenId(id)
}

/// The reason as a person reads it for one case: ForReceiver's, and for an order or a result (a message Shutter does not
/// model, or one to an orders and results receiver) its own words where the catalogue's speak of a mapping that failed, a
/// category not modelled or a receiver's record that could not be read (one with no API has none to read); the same for
/// any message to a receiver with no record to read, and for a refused one. Its next step says what the engine did with
/// the message (<method>AfterFailure</method>): one that will not go by itself is never called one that may. For a
/// case of a FHIR receiver its own words where the catalogue's promise a wait (<method>ForFHIR</method>). The stored row
/// is never changed. A next step begins with what to do: the page's first line shows only its first sentence, or a long one's
/// first clause.
ClassMethod ForCase(code As %String, case As Shutter.Store.Case) As Shutter.Store.BlockReason
{
    Set r = ..ForReceiver(code, case.Receiver)
    If '$ISOBJECT(r) Quit r
    If ((code = "ENGINE_STILL_TRYING") || (code = "NEWER_MESSAGE_PENDING")) && (##class(Shutter.Store.SiteProfile).ReceiverKind(case.Receiver) = "fhir_r4") Quit ..ForFHIR(r, code)
    If case.Receiver = ##class(Shutter.Util.Onboard).#TESTRECEIVER {
        Set r = r.%ConstructClone()
        Set r.Title = "The onboarding's own test"
        Set r.Prerequisite = "Nothing: no message failed"
        Set r.NextAction = "Mark this case handled. It shows that a failure's alert becomes a case here."
        Set r.Owner = "Operator", r.ReevaluateWhen = "A person marks the case handled"
        Set r.Text = "The onboarding made this case. It is not a failure, there is no patient, and nothing was sent to any receiver."
        Quit r
    }
    Set order = ..OrderOrResult(case), after = ..AfterFailure(case)
    If (after = "delivered") && ($EXTRACT(case.Headline, 1, 4) = "IRIS") {
        // Completed, and the engine's sentence says that this proves no acceptance: the receiver may have refused it.
        Set r = r.%ConstructClone()
        Set r.Title = "The engine has finished with this message since"
        Set r.Prerequisite = "A person's look at the receiver"
        Set r.NextAction = "Check at the receiver whether it took it. If it is there, mark the case handled. If it is not, find out with the receiver's team why before anyone sends it again: the engine keeps no answer that it took as good."
        Set r.Owner = "Operator", r.ReevaluateWhen = "A person marks the case handled"
        Set r.Text = "The source's engine marked the delivery Completed after the failure, and at this operation that doesn't show that the receiver took it, as the case's first line says, so a person closes the case."
        Quit r
    }
    If after = "delivered" {
        Set r = r.%ConstructClone()
        Set r.Title = "The engine has delivered this message since"
        Set r.Prerequisite = "A person's look at the receiver"
        Set r.NextAction = "Check the receiver has it, and do not send it again or enter it by hand. The engine has delivered it since the case opened. Once it is seen there, mark the case handled; if it is not there, ask the receiver's team."
        Set r.Owner = "Operator", r.ReevaluateWhen = "A person marks the case handled"
        Set r.Text = "The source's engine marked the delivery Completed after the failure. What that proves is what the receiver's acknowledgement means, as the case's first line says, so a person closes the case."
        Quit r
    }
    Set own = 0
    If (code = "UNMAPPABLE") || (code = "RECEIVER_NOT_MODELLED") {
        Set own = order || ((after = "refused") && case.NotModelled())
    } ElseIf code = "RECEIVER_UNREADABLE" {
        // Nothing to read, so nothing to collect again. An entry still the onboarding's draft says that first, unless the
        // receiver has answered.
        Set own = (##class(Shutter.Store.SiteProfile).ReceiverPath(case.Receiver, "state", "E") = "") && (order || (after = "refused") || (##class(Shutter.Store.SiteProfile).DraftDetail(case.Receiver) = ""))
    } ElseIf (code = "PARSE_FAILED") || (code = "NEW_PATTERN") || (code = "ESCALATED") {
        // The delivery failed at the receiver, and Shutter sends such a receiver nothing whatever the message holds. A refusal by
        // a receiver with no record to read, a merge's too, has its own step: no findings and no gate's notes are there to read.
        Set own = order && (after '= "") && (case.DocumentJSON = "")
        If (after = "refused") && (##class(Shutter.Store.SiteProfile).ReceiverPath(case.Receiver, "state", "E") = "") Set own = 1
    }
    If 'own && (code = "NEW_PATTERN") && '..AgentsRan(case) {
        Set r = r.%ConstructClone()
        Set r.NextAction = "No agent ran on this case, so there is no analysis to read. Find out at the receiver whether it took the message, then resolve the case by hand; flag it as a candidate catalogue entry."
        Set r.Text = "No entry in the scenario catalogue matches this case's evidence, so nothing is proposed: a person settles a new pattern, and it may become a new entry."
        Quit r
    }
    If 'own Quit r
    // The stored row is an object of this process: a copy, so that what is said of one case is not said of the next.
    Set r = r.%ConstructClone()
    Set r.Owner = "Operator"
    Set r.Title = $SELECT(order: "Shutter does not resend one order or result by itself", 1: "Shutter sends this receiver nothing by itself")
    Set r.Prerequisite = "A person's decision on this " _ $SELECT(order: "order or result", 1: "message")
    Set r.ReevaluateWhen = "The message is sent again by hand or entered at the receiver"
    Set r.Text = $SELECT(..IsOrder(case): "This is an order or a result. Shutter sends nothing for one such message on its own", order: "This receiver keeps orders and results, and Shutter sends it nothing on its own", 1: "This receiver has no record Shutter can read, so what it holds can't be compared, collecting the evidence again changes nothing, and Shutter sends it nothing on its own")
    If after = "refused" {
        Set r.Title = "The receiver refused this message"
        Set r.NextAction = "Read the receiver's answer, then look whether the message has gone since. The receiver refused it and the engine has set it aside: it will not go by itself. If it has gone since (the source's Message Viewer shows a message sent again), or the receiver holds it already (its answer would say so), only mark the case handled. Otherwise put right with the receiver's team what the answer names, then send it again from the Message Viewer or enter it at the receiver by hand, and mark the case handled."
        Set r.Text = r.Text _ ". The receiver answered, and its answer says why."
        Quit r
    }
    If after = "finished" {
        Set r.NextAction = "Check at the receiver whether it took the message. It will not go by itself: the engine has finished with it. Where the log shows that none of the attempts reached the receiver, there is nothing to check. Then send the case to the receiver's team, or mark it handled once it has been sent again or entered at the receiver by hand."
        // An outage's card may list it for one approval, now or once the engine is quiet: typed in as well, the receiver would
        // hold it twice.
        If ..Approvable(case.Receiver) Set r.NextAction = "Look at Incidents first, since an approver may be able to send it from there. It will not go by itself: the engine has finished with it. If this receiver has an outage there that is not closed, go by its card, and do not enter the message by hand beside it. Otherwise check at the receiver whether it took the message; where the log shows that none of the attempts reached the receiver, there is nothing to check. Then send the case to the receiver's team, or mark it handled once it has been sent again or entered at the receiver by hand."
        Set r.Text = r.Text _ ", and the message itself may be sound: a person decides, starting from the source's Message Viewer."
        Quit r
    }
    Set r.NextAction = "Check the source's Message Viewer: an operation that retries may still deliver it. If it will not go by itself, send the case to the receiver's team, or mark it handled once it has been sent again or entered at the receiver by hand."
    Set r.ReevaluateWhen = "The message is delivered, sent again by hand or entered at the receiver"
    Set r.Text = r.Text _ ", and the message itself may be sound: a person decides, starting from the source's Message Viewer."
    Quit r
}

/// Whether an approver can have the engine send a message to this receiver again from the Incidents page, now or once a stop of
/// recovery is cleared, as the outage's card says: its entry says engine_resend, the build has the sender, and it is not shadow mode.
ClassMethod Approvable(receiver As %String) As %Boolean [ Private ]
{
    Quit ##class(Shutter.Operation.OutageClose).Approvable(receiver) && (##class(Shutter.Util.RecoveryControl).Mode() = "enabled")
}

/// What the engine did with a case's message after it failed, from what the case and its evidence hold: "refused" (the
/// receiver answered with a refusal and the engine set the message aside), "finished" (it failed for good), or "" when the
/// engine may still have it or nothing says; "delivered" once the sweep found that the engine delivered it since. The engine's
/// own words for a refusal come first, then the custody the evidence read, then the watch's reading of an operation that never
/// tries again.
ClassMethod AfterFailure(case As Shutter.Store.Case) As %String
{
    If case.DocumentJSON '= "" Quit ""
    If ..SaysDelivered(case) Quit "delivered"
    Set refused = (case.FailureOutcome = "rejected") && ..Answered(case)
    If refused && ($PIECE(case.FailureText, "MSA code", 1) [ "Suspending HL7 Message") Quit "refused"
    Set custody = ""
    If $ISOBJECT(case.CurrentSnapshot) {
        Set iter = case.CurrentSnapshot.Items().%GetIterator()
        While iter.%GetNext(.i, .item) {
            If (item.kind = "findings") && $ISOBJECT(item.data) Set custody = ##class(Shutter.Util.Json).Str(item.data.%Get("custody"), "state")
        }
    }
    If custody = "settled" Quit $SELECT(refused: "refused", 1: "finished")
    If (custody '= "") || '$LISTFIND($LISTBUILD("error", "uncertain"), case.FailureOutcome) Quit ""
    Set reading = ##class(Shutter.Store.ReceiverReading).Find(case.Receiver)
    Quit $SELECT('$ISOBJECT(reading): "", reading.Retry = "none": "finished", 1: "")
}

/// Whether a case classed as refused holds an answer of the receiver's. An alert is classed by its words, and "ae" or "ar" can
/// be a part of an address no connection opened to; any other refusal was told as one (FailureReasonCode names it).
ClassMethod Answered(case As Shutter.Store.Case) As %Boolean
{
    If '$LISTFIND($LISTBUILD("alert", "alert_unread"), case.FailureReasonCode) Quit 1
    Set text = $ZCONVERT(case.FailureText, "L")
    If (text [ "msa") || (text [ "nack") || (text [ "reject") || (text [ "refused by") Quit 1
    Quit $EXTRACT(##class(Shutter.Intake.AlertProcess).HttpStatusIn(case.FailureText), 1) = "4"
}

/// Whether an open case's headline is the engine's sentence for a delivery (EngineWords.DeliveredWords), as
/// Shutter.Util.EngineCheck.NoteDeliveries writes it.
ClassMethod SaysDelivered(case As Shutter.Store.Case) As %Boolean
{
    If (case.State '= "blocked") && (case.State '= "escalated") Quit 0
    Quit ($EXTRACT(case.Headline, 1, 23) = "Delivered by the engine") || ($EXTRACT(case.Headline, 1, 38) = "IRIS marked this delivery Completed. R") || ($EXTRACT(case.Headline, 1, 34) = "IRIS marked the delivery Completed")
}

/// Whether any agent ran on the case, of the board or alone.
ClassMethod AgentsRan(case As Shutter.Store.Case) As %Boolean
{
    Set id = case.%Id(), n = 0
    If id '= "" {
        &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.AgentRun WHERE "Case" = :id)
    }
    Quit n > 0
}

/// Whether the message itself is an order or a result, one of those Shutter does not model ("This message is ORU, not ADT:
/// ...", every such structure starting with O).
ClassMethod IsOrder(case As Shutter.Store.Case) As %Boolean
{
    Quit case.NotModelled() && ($EXTRACT($PIECE(case.FailureText, " ", 4)) = "O")
}

/// The two reasons that elsewhere hold a case until something has finished, as a person reads them for a case of a
/// FHIR receiver. Such a case is held for nothing and is never judged again by itself, so the words say to
/// reinvestigate. A copy: the stored row is never changed.
ClassMethod ForFHIR(stored As Shutter.Store.BlockReason, code As %String) As Shutter.Store.BlockReason [ Private ]
{
    Set r = stored.%ConstructClone()
    If code = "ENGINE_STILL_TRYING" {
        Set r.NextAction = "Read the message in the Message Viewer. Over FHIR the case does not wait for the engine: once the engine has finished with the message, reinvestigate the case, which reads fresh evidence and judges it again."
        Set r.ReevaluateWhen = "A person reinvestigates the case, once the engine has finished with the message"
        Set r.Text = "The message is Queued or Delivered at a stock HL7 TCP operation, or that operation is retrying, or a copy of it is in hand. The engine may still deliver it when the receiver returns, so an update over FHIR now could be followed by the same move over HL7. Nothing is written, and the case stops for a person."
    } Else {
        Set r.NextAction = "Over FHIR the case does not wait for the newer message. Once it has been delivered, reinvestigate the case: it is planned again on fresh evidence, and a newer movement usually means nothing needs writing."
        Set r.ReevaluateWhen = "A person reinvestigates the case, once the newer message is delivered or its delivery has failed"
        Set r.Text = "A newer message for the same patient arrived from the source system and has not yet reached the receiver. Writing first would be pointless at best, and wrong behind a cancellation or a merge, so nothing is written and the case stops for a person."
    }
    Quit r
}

/// Whether a case is an order's or a result's: not a document case, and either an order or result message
/// (<method>IsOrder</method>) or any message to an orders and results receiver.
ClassMethod OrderOrResult(case As Shutter.Store.Case) As %Boolean
{
    If case.DocumentJSON '= "" Quit 0
    If ..IsOrder(case) Quit 1
    Quit ##class(Shutter.Store.SiteProfile).ReceiverCategory(case.Receiver) = "orders_results"
}

/// The reason as a person reads it for a case's receiver: the catalogue's own, except that a receiver unreadable because
/// its site profile entry is still the onboarding's draft (declared with no API) says so, with filling in that entry as
/// the next action. The stored row is never changed.
ClassMethod ForReceiver(code As %String, receiver As %String) As Shutter.Store.BlockReason
{
    Set r = ..ByCode(code)
    If '$ISOBJECT(r) || (code '= "RECEIVER_UNREADABLE") Quit r
    Set detail = ##class(Shutter.Store.SiteProfile).DraftDetail(receiver)
    If detail = "" Quit r
    Set r.Text = detail _ ". Until then nothing about it can be judged, so nothing is eligible."
    Set r.NextAction = ##class(Shutter.Store.SiteProfile).DraftNextAction(receiver)
    Set r.Owner = "Integration team", r.ReevaluateWhen = "A person saves the receiver's entry without draft"
    Quit r
}

/// Load the catalogue from a JSON file: an array of objects with code, title, prerequisite,
/// next_action, owner, reevaluate_when and text. Existing codes are replaced. Returns the count.
ClassMethod SeedFromFile(path As %String, Output count As %Integer) As %Status
{
    Set count = 0
    If '##class(%File).Exists(path) Quit $$$OK
    Set json = ##class(Shutter.Knowledge.Text).ReadFile(path)
    Set arr = ##class(Shutter.Util.Json).Parse(json, .sc)
    Quit:$$$ISERR(sc) sc
    If '$ISOBJECT(arr) Quit $$$OK
    If arr.%IsA("%Library.DynamicObject") && $ISOBJECT(arr.%Get("reasons")) Set arr = arr.%Get("reasons")
    Set iter = arr.%GetIterator()
    While iter.%GetNext(.i, .d) {
        Set code = ##class(Shutter.Util.Json).Str(d, "code")
        Continue:(code="")
        Set r = ..ByCode(code)
        If '$ISOBJECT(r) Set r = ..%New(), r.Code = code
        Set r.Title = ##class(Shutter.Util.Json).Str(d, "title")
        Set r.Prerequisite = ##class(Shutter.Util.Json).Str(d, "prerequisite")
        Set r.NextAction = ##class(Shutter.Util.Json).Str(d, "next_action", ##class(Shutter.Util.Json).Str(d, "nextAction"))
        Set r.Owner = ##class(Shutter.Util.Json).Str(d, "owner")
        Set r.ReevaluateWhen = ##class(Shutter.Util.Json).Str(d, "reevaluate_when", ##class(Shutter.Util.Json).Str(d, "reevaluateWhen"))
        Set r.Text = ##class(Shutter.Util.Json).Str(d, "text")
        Set sc = r.%Save()
        Quit:$$$ISERR(sc)
        Set count = count + 1
    }
    Quit sc
}

Storage Default
{
<Data name="BlockReasonDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>Code</Value>
</Value>
<Value name="3">
<Value>Title</Value>
</Value>
<Value name="4">
<Value>Prerequisite</Value>
</Value>
<Value name="5">
<Value>NextAction</Value>
</Value>
<Value name="6">
<Value>Owner</Value>
</Value>
<Value name="7">
<Value>ReevaluateWhen</Value>
</Value>
<Value name="8">
<Value>Text</Value>
</Value>
</Data>
<DataLocation>^Shutter.Store.BlockReasonD</DataLocation>
<DefaultData>BlockReasonDefaultData</DefaultData>
<IdLocation>^Shutter.Store.BlockReasonD</IdLocation>
<IndexLocation>^Shutter.Store.BlockReasonI</IndexLocation>
<StreamLocation>^Shutter.Store.BlockReasonS</StreamLocation>
<Type>%Storage.Persistent</Type>
}
}
