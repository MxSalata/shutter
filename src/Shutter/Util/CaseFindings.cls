/// The findings on an order or result case, for the person who handles it: what the engine did with the message (the
/// custody), the receiver's own words by field, where the message holds characters above ASCII and what went on the
/// wire, and which OBX the receiver's words name. Read in the source namespace from the delivery header, never from a
/// router's input. The evidence adds them as the snapshot's "findings" item; the model view's allowlists leave them out,
/// so they never reach a model, and the escalation draft takes only the parts with no free text in them.
///
/// A message whose type starts with "O" (ORM, ORU, OML, OUL and the rest of the order and result family) gets findings. At a
/// receiver whose refusals are grouped by cause (refusal_causes in the site profile), so do a refused ADT or SIU and an
/// MDM^T02, without the OBX part. Any other ADT, SIU or MDM case's evidence is unchanged.
Class Shutter.Util.CaseFindings [ Abstract ]
{

/// Whether the case gets findings: its message is an order or a result, by MSH-9.1 as the evidence read it; or, where entry (the
/// receiver's in the site profile) has its refusals grouped by cause, a refused ADT or SIU, or an MDM^T02.
ClassMethod Applies(msgInfo As %DynamicObject, case As Shutter.Store.Case = "", entry As %DynamicObject = "") As %Boolean
{
    Quit:'$ISOBJECT(msgInfo) 0
    Set message = $ZCONVERT(##class(Shutter.Util.Json).Str(msgInfo, "message_type"), "U"), type = $PIECE(message, "^", 1)
    If ($EXTRACT(type) = "O") && ($LENGTH(type) = 3) Quit 1
    Quit:'$ISOBJECT(case) 0
    Quit:'##class(Shutter.Util.GroupSettings).Causes(entry).enabled 0
    If (type = "ADT") || (type = "SIU") Quit case.FailureOutcome = "rejected"
    Quit $PIECE(message, "^", 1, 2) = "MDM^T02"
}

/// The findings for the case: {"namespace", "item", "header_id", "custody": {"attempts", "state", "words"},
/// "reply", "character", "obx", "why"}. why names what could not be read; what was read is kept.
ClassMethod Build(case As Shutter.Store.Case) As %DynamicObject
{
    Set ns = $SELECT(case.SourceNamespace '= "": case.SourceNamespace, 1: $NAMESPACE)
    Set out = {"namespace": (ns), "item": "", "header_id": "", "custody": {}, "reply": {}, "character": {}, "obx": {}, "why": ""}
    Try {
        Set item = ##class(Shutter.Util.EngineScope).ItemOf(ns, case)
        If (item = "") || (item = "unreadable") {
            Set out.why = "the operation the message went to could not be read"
            Quit
        }
        Set out.item = item
        Set origin = $SELECT(case.OriginHeaderId '= "": case.OriginHeaderId, 1: case.SourceHeaderId)
        Set dh = ##class(Shutter.Util.EngineRead).DeliveryHeader(ns, origin, item)
        If dh.answer '= "found" {
            Set out.why = "the delivery header could not be read: " _ dh.why
            Quit
        }
        Set hid = dh.headerId, out."header_id" = hid
        // The custody: what the log's rows show of the attempts, and whether the engine holds the message now.
        Set rows = ##class(Shutter.Util.EngineRead).LogRows(ns, hid)
        Set attempts = $SELECT(rows.answer = "ok": ##class(Shutter.Util.EngineWords).Attempts(rows.rows), 1: "unknown")
        Set custody = ##class(Shutter.Util.EngineRead).Custody(ns, item, hid)
        Set out.custody = {"attempts": (attempts), "state": (custody.answer), "words": (..CustodyWords(attempts, custody.answer))}
        // The receiver's words: the newest row's flat text; for a refusal on a feed of its own, the answer itself, since the
        // log has only the transport's acceptance.
        Set text = "", reply = ""
        If rows.answer = "ok" {
            Set iter = rows.rows.%GetIterator()
            While iter.%GetNext(, .row) { Set:row.text["MSA|" text = row.text }
        }
        If ##class(Shutter.Util.RefusalCause).RefusedOnFeed(case) Set reply = ##class(Shutter.Util.RefusalCause).Answer(ns, hid)
        Set:'$ISOBJECT(reply) reply = ##class(Shutter.Util.ReplyWords).Read(text)
        Set body = ..Body(ns, hid), control = ..FieldOf(body, "MSH", 10)
        If ..IsRestricted(body, case, .unread) {
            // Everyone who works on cases may read this evidence, and the words can hold a name.
            Set reply = ..CodesOnly(reply, $SELECT(control = "": case.SourceMessageId, 1: control))
            Set out.custody.words = out.custody.words _ $SELECT(unread: " Whether this document is restricted can't be read any more", 1: " This document is restricted") _ ", so the receiver's words are not copied here: they are in the engine's Message Viewer."
        }
        Set out.reply = reply
        Set out.character = ##class(Shutter.Util.CharacterFinding).Find(ns, item, hid)
        // Which test code the words name is a question for an order or a result.
        Set type = ..FieldOf(body, "MSH", 9)
        If (type = "") || ($ZCONVERT($EXTRACT(type), "U") = "O") Set out.obx = ##class(Shutter.Util.ObxFinding).Find(body, ..WordsToMatch(out.reply))
    } Catch err {
        Set out.why = "the findings stopped: " _ err.DisplayString()
    }
    Quit out
}

/// The custody in words. The engine holding the message outranks the log: it is still trying.
ClassMethod CustodyWords(attempts As %String, state As %String) As %String
{
    Quit:state="engine" "The engine holds it; it is still trying this message: do not resend it and do not re-enter it by hand."
    Quit:state="delivered" "The engine has marked this message Completed: the receiver took it."
    Quit:attempts="reached_receiver" "The receiver took this message on at least one attempt (its answer, or a connection lost on the read, shows the frame reached it): do not resend it and do not re-enter it by hand before checking the receiver."
    Quit:attempts="never_opened" "Every attempt the engine's log keeps found no listener: those attempts never reached the receiver. The log may not keep every attempt."
    Quit "The engine's log does not show whether the receiver took this message."
}

/// The text the OBX finding matches codes in: MSA-3, each ERR's diagnostic and user message, or the unknown words.
ClassMethod WordsToMatch(reply As %DynamicObject) As %String
{
    Quit:'$ISOBJECT(reply) ""
    Quit:reply.kind="unknown" reply.quote
    Set text = reply.msa3
    Set iter = reply.errors.%GetIterator()
    While iter.%GetNext(, .e) { Set text = text _ " " _ e.diagnostic _ " " _ e."user_message" }
    Quit text
}

/// The lines for the escalation draft, with no free text: the custody, the OBX the receiver's words name, where the
/// characters above ASCII stand and what went out, and the reply's codes. The receiver's own words can hold a name or a
/// result, so they stay on the case page and are not put in an email.
ClassMethod DraftLines(findings As %DynamicObject) As %String
{
    Quit:'$ISOBJECT(findings) ""
    Set nl = $CHAR(13, 10), b = ""
    Set words = ##class(Shutter.Util.Json).Str(findings.custody, "words")
    Set:words'="" b = b _ "  " _ words _ nl
    Set codes = ##class(Shutter.Util.ReplyWords).Codes(findings.reply)
    If codes.msa1 '= "" {
        Set line = "  The receiver answered " _ codes.msa1
        Set iter = codes.errors.%GetIterator()
        While iter.%GetNext(, .e) { Set:e.code'="" line = line _ ", error code " _ e.code _ $SELECT(e.table '= "": " (" _ e.table _ ")", 1: "") }
        Set b = b _ line _ "; its words are on the case page." _ nl
    }
    Set kind = $SELECT($ISOBJECT(findings.obx): findings.obx.kind, 1: "")
    If (kind = "obx") || (kind = "no_match") || (kind = "schema") {
        Set b = b _ "  " _ ..ObxLine(findings.obx) _ nl
    }
    If $ISOBJECT(findings.character) && (findings.character.kind = "characters") {
        // One line per field and character, with each place it stands (1.4.1: a line per place repeated the field).
        Set iter = ##class(Shutter.Util.CharacterFinding).Groups(findings.character).%GetIterator()
        While iter.%GetNext(, .g) { Set b = b _ "  " _ ##class(Shutter.Util.CharacterFinding).GroupLine(g, 0) _ nl }
    }
    Quit b
}

/// The OBX finding's sentence without the schema's own words, which quote the message's structure only.
ClassMethod ObxLine(obx As %DynamicObject) As %String [ Private ]
{
    Quit:obx.kind="schema" "The message does not fit its structure, so the receiver may not have read it as sent."
    Quit obx.sentence
}

/// Whether a message is a document with a restricted TXA-18, as Shutter.Util.DocumentCase judges it. unread: the message of a document's
/// case can't be read any more, so nobody can tell, and it counts as one.
ClassMethod IsRestricted(msg As EnsLib.HL7.Message, case As Shutter.Store.Case, Output unread As %Boolean) As %Boolean [ Private ]
{
    Set type = $ZCONVERT($EXTRACT(..FieldOf(msg, "MSH", 9), 1, 3), "U"), unread = (type = "") && ##class(Shutter.Util.RefusalCause).IsDocument(case)
    Quit:unread 1
    Quit:type'="MDM" 0
    Quit ##class(Shutter.Util.DocumentCase).IsRestricted($ZSTRIP(..FieldOf(msg, "TXA", 18), "<>W"))
}

/// A field of a message's first segment of that name, or "".
ClassMethod FieldOf(msg As EnsLib.HL7.Message, name As %String, field As %Integer) As %String [ Private ]
{
    Quit:'$ISOBJECT(msg) ""
    For i = 1:1:msg.SegCount {
        Set seg = msg.GetSegmentAt(i)
        Continue:'$ISOBJECT(seg)
        If seg.Name = name Return seg.GetValueAt(field)
    }
    Quit ""
}

/// A reply with its codes and places alone, for a restricted document: every field of it is the receiver's text and could hold a number or
/// a name. Kept are MSA-2 when it is the message's own control id, a code and a place with no number in them of more than three digits,
/// and a table of HL7's.
ClassMethod CodesOnly(reply As %DynamicObject, control As %String) As %DynamicObject [ Private ]
{
    Set out = {"source": (reply.source), "msa1": "", "msa2": "", "msa3": "", "errors": [], "kind": "no_words", "quote": ""}
    If $LISTFIND($LISTBUILD("AE", "AR", "CE", "CR", "AA", "CA"), $ZSTRIP(reply.msa1, "<>W")) Set out.msa1 = $ZSTRIP(reply.msa1, "<>W")
    If control '= "", $ZSTRIP(reply.msa2, "<>W") = $ZSTRIP(control, "<>W") Set out.msa2 = reply.msa2
    Set iter = reply.errors.%GetIterator()
    While iter.%GetNext(, .e) {
        Set code = ##class(Shutter.Util.RefusalCause).CodeIn(e), digits = $LENGTH($ZSTRIP(code, "*E'N"))
        Set:'##class(Shutter.Util.RefusalCause).IsCode(code)||(digits=0)||(digits>3) code = ""
        Set place = $SELECT($MATCH(e.location, "[A-Z][A-Z0-9]{2}\^[0-9]{1,3}([\^&~][0-9]{0,3}){0,4}"): e.location, 1: "")
        Do out.errors.%Push({"location": (place), "code": (code), "code_text": "", "table": ($SELECT($MATCH(e.table, "HL7[0-9]{4}"): e.table, 1: "")), "diagnostic": "", "user_message": ""})
        Set one = $SELECT(code = "": "", 1: "code " _ code) _ $SELECT(place = "": "", 1: $SELECT(code = "": "", 1: "; ") _ "at " _ place)
        If one '= "" Set out.kind = "code_only", out.quote = $EXTRACT(out.quote _ $SELECT(out.quote = "": "", 1: "; ") _ one, 1, 300)
    }
    Quit out
}

/// The stored body of a header in ns, copied here (Shutter.Util.MessageCopy), or "".
ClassMethod Body(ns As %String, headerId As %String) [ Private ]
{
    Quit ##class(Shutter.Util.MessageCopy).Of(ns, headerId)
}

}
