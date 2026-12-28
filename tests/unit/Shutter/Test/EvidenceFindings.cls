/// Shutter.Util.CaseFindings: which cases get findings, the custody in words, the text the OBX finding matches, the draft's
/// lines, which carry no free text of the receiver's, and that a model sees none of it. Every wording here is made up.
Class Shutter.Test.EvidenceFindings Extends Shutter.Test.RefusedKit
{

/// Orders and results get findings; ADT, SIU and MDM do not, so their evidence is unchanged.
Method TestApplies()
{
    For type = "ORU^R01", "ORM^O01", "OML^O21", "OUL^R22" { Do $$$AssertTrue(##class(Shutter.Util.CaseFindings).Applies({"message_type": (type)}), type) }
    For type = "ADT^A02", "SIU^S12", "MDM^T02", "", "O" { Do $$$AssertNotTrue(##class(Shutter.Util.CaseFindings).Applies({"message_type": (type)}), "not " _ type) }
    Do $$$AssertNotTrue(##class(Shutter.Util.CaseFindings).Applies(""), "no message")
}

/// Design 1.6.0, 5.5: at a receiver whose refusals are grouped by cause, a refused admission or appointment gets them too, and a T02. With
/// the switch off, with another outcome, and for any other message, the evidence stays as it is.
Method TestAppliesWhereCausesAreOn()
{
    Set on = ..Entry(), off = ..Entry({"refusal_causes": {"enabled": false, "rules": (..Rules())}}), none = {"name": (..Receiver)}
    Set refused = ..NewCase("1", "X1", 0), lost = ..NewCase("2", "X2", 0, {"FailureOutcome": "error"})
    For type = "ADT^A28^ADT_A05", "ADT^A40", "SIU^S12^SIU_S12", "MDM^T02^MDM_T02" {
        Do $$$AssertEquals(..Applies(type, refused, on), 1, type _ ", refused, switched on")
        For entry = off, none { Do $$$AssertEquals(..Applies(type, refused, entry), 0, type _ ", refused, not switched on") }
        Do $$$AssertEquals(..Applies(type, refused, ""), 0, type _ ", a receiver the profile does not name")
    }
    For type = "ADT^A28^ADT_A05", "SIU^S12^SIU_S12" { Do $$$AssertEquals(..Applies(type, lost, on), 0, type _ ", not refused") }
    Do $$$AssertEquals(..Applies("MDM^T02^MDM_T02", lost, on), 1, "a T02 as a result: whatever its outcome")
    For type = "MDM^T01^MDM_T01", "MDM^T08", "ACK", "ADTX^A28", "" { Do $$$AssertEquals(..Applies(type, refused, on), 0, "not " _ type) }
    For entry = on, off { Do $$$AssertEquals(..Applies("ORU^R01", lost, entry), 1, "a result has them with the switch on or off") }
}

ClassMethod Applies(type As %String, case As Shutter.Store.Case, entry As %DynamicObject) As %Boolean
{
    Quit +$CLASSMETHOD("Shutter.Util.CaseFindings", "Applies", {"message_type": (type)}, case, entry)
}

/// The findings of a refused admission: the receiver's words by field, and where a character above ASCII stands. One refused on a feed has
/// its words from the answer itself.
Method TestFindingsOfAnAdmission()
{
    Set header = ..Delivery(..Body("ADT^A28^ADT_A05", "A1", "UT100^^^HOSP^MR", "PV1|1|O|WARD " _ $CHAR(233)), 8, 0)
    Do ..LogRow(header, "MSA|AE|A1|Not taken ERR||PID^1^5|207^Internal error^HL70357|E|||A name could not be read")
    Set f = ##class(Shutter.Util.CaseFindings).Build(..NewCase(header, "A1", 0, {"FailureKind": "rejected"}))
    Do $$$AssertEquals(f.item _ "|" _ f."header_id" _ "|" _ f.reply.msa3 _ "|" _ f.reply.errors.%Get(0).code _ "|" _ f.reply.errors.%Get(0).diagnostic, ..Item() _ "|" _ header _ "|Not taken|207|A name could not be read", "the words by field: " _ f.why)
    Do $$$AssertEquals(f.character.kind _ "|" _ $SELECT(f.character.fields.%Size(): f.character.fields.%Get(0).field, 1: ""), "characters|PV1-3", "the character")
    // On a feed the engine's log has no word of it.
    Set sent = ..Delivery(..Body("ADT^A28^ADT_A05", "A2"), 9, 0), answer = ..Body("ACK", "K2", "", "MSA|AE|A2|Not taken" _ $CHAR(13) _ "ERR||PID^1|204^Unknown key identifier^HL70357|E")
    Set s = ##class(Shutter.Store.SentMessage).%New()
    Set s.Receiver = ..Receiver, s.Namespace = $NAMESPACE, s.HeaderId = sent, s.State = "refused", s.AnswerHeaderId = ..Delivery(answer, 9, 1, "UT Answers")
    Do s.%Save()
    Set f = ##class(Shutter.Util.CaseFindings).Build(..NewCase(sent, "A2", 0, {"FailureReasonCode": "ack_AE"}))
    Do $$$AssertEquals(f.reply.source _ "|" _ f.reply.msa3 _ "|" _ $SELECT(f.reply.errors.%Size(): f.reply.errors.%Get(0).code, 1: ""), "reply|Not taken|204", "from the answer on the feed")
}

/// A restricted document (TXA-18) has no words of the receiver's in its evidence, which everyone who works on cases may read: they can
/// hold a name. An unrestricted one has them.
Method TestRestrictedDocument()
{
    For status = "V", "R", "U", "" {
        Set header = ..Delivery(..Body("MDM^T02^MDM_T02", "D" _ status, "UT100^^^HOSP^MR", "TXA|1|CN|TX|20261105||||||||D1|||||AU|" _ status), 8, 0)
        Do ..LogRow(header, "MSA|AE|D|No such patient UTNAME ALPHA ERR||PID^1^3|204^Unknown UTNAME^HL70357|E|||UTNAME unknown|ask UTNAME")
        Set f = ##class(Shutter.Util.CaseFindings).Build(..NewCase(header, "D" _ status, 0)), restricted = (status = "V") || (status = "R")
        Do $$$AssertEquals(f.%ToJSON() [ "UTNAME", 'restricted, "TXA-18 '" _ status _ "': " _ $SELECT(restricted: "no words", 1: "the words"))
        Do $$$AssertEquals(f.reply.errors.%Get(0).code _ "|" _ f.reply.msa1, "204|AE", "its codes in any case")
        If restricted Do $$$AssertTrue(f.custody.words [ "restricted", "and it says so: " _ f.custody.words)
    }
}

/// The findings of a document the receiver refused with these words. gone: its message has been deleted since.
Method OfDocument(status As %String, control As %String, reply As %String, gone As %Boolean = 0, over As %DynamicObject = {{}}) As %DynamicObject
{
    Set body = ..Body("MDM^T02^MDM_T02", control, "UT100^^^HOSP^MR", "TXA|1|CN|TX|20261105||||||||D1|||||AU|" _ status), header = ..Delivery(body, 8, 0)
    Do ..LogRow(header, reply)
    Set c = ..NewCase(header, control, 0, over)
    Do:gone ##class(EnsLib.HL7.Message).%DeleteId(body)
    Quit ##class(Shutter.Util.CaseFindings).Build(c)
}

/// Field by field, what of a restricted document's refusal is copied: the message's own control id, codes with no long number in them,
/// places with none, and HL7's tables. Anything else there may be a patient's number or name.
Method TestRestrictedDocumentFieldByField()
{
    Set f = ..OfDocument("V", "RD1", "MSA|AE|RD1|x ERR||PID^1^3^1^4&2|E207^x^HL70357|E ERR||PID^9990000177|47110^x^UTNAME|E ERR||LEE|UTNAME_ALPHA^x^L|E ERR||PID^1^4711|9990000177^x^HL70357777|E"), e = f.reply.errors
    If '$$$AssertEquals(e.%Size(), 4, "four errors: " _ f.reply.%ToJSON()) Quit
    Do $$$AssertEquals(f.reply.msa1 _ "|" _ f.reply.msa2 _ "|" _ f.reply.msa3, "AE|RD1|", "its own control id")
    Do $$$AssertEquals(e.%Get(0).location _ "|" _ e.%Get(0).code _ "|" _ e.%Get(0).table, "PID^1^3^1^4&2|E207|HL70357", "a place, a code and a table")
    For i = 1:1:3 { Do $$$AssertEquals(e.%Get(i).location _ "|" _ e.%Get(i).code _ "|" _ e.%Get(i).table, "||", "a number or a name where they should be, error " _ (i + 1)) }
    Set old = ..OfDocument("V", "RD3", "MSA|AE|RD3|x ERR|PID^1^3^204&UTNAME unknown&HL70357").reply
    Do $$$AssertEquals(old.errors.%Get(0).location _ "|" _ old.errors.%Get(0).code _ "|" _ (old.%ToJSON() [ "UTNAME"), "PID^1^3|204|0", "an ERR-1, as versions before 2.5 have it: " _ old.%ToJSON())
    For said = "9990000177", "RD1 UTNAME" { Do $$$AssertEquals(..OfDocument("V", "RD2", "MSA|AE|" _ said _ "|x").reply.msa2, "", "an MSA-2 that is not its control id: " _ said) }
}

/// A document whose message is no longer in the engine: whether it was restricted can't be told, so it counts as one, and the findings
/// say why. An order's words are shown as they were.
Method TestDocumentThatIsGone()
{
    Set reply = "MSA|AE|GD|No such patient UTNAME ERR||PID^1^3|204^x^HL70357|E|||UTNAME unknown"
    For over = {"Event": "T02"}, {"DocumentJSON": "{}"} {
        Set f = ..OfDocument("U", "GD", reply, 1, over)
        Do $$$AssertNotTrue(f.%ToJSON() [ "UTNAME", "no words: " _ over.%ToJSON())
        Do $$$AssertEquals(f.reply.errors.%Get(0).code _ "|" _ f.reply.msa2, "204|GD", "its codes, and its control id as the case has it")
        Do $$$AssertTrue(f.custody.words [ "can't be read", "and why: " _ f.custody.words)
    }
    Set body = ..Body("ORM^O01^ORM_O01", "GO"), header = ..Delivery(body, 8, 0)
    Do ..LogRow(header, "MSA|AE|GO|No such patient UTNAME"), ##class(EnsLib.HL7.Message).%DeleteId(body)
    Do $$$AssertEquals(##class(Shutter.Util.CaseFindings).Build(..NewCase(header, "GO", 0, {"Event": "O01"})).reply.msa3, "No such patient UTNAME", "an order")
}

/// What a model sees of a case is byte for byte the same with the findings in the evidence and without, and so are the tokens it is given.
Method TestNoModelSeesThem()
{
    Set header = ..Delivery(..Body("ADT^A28^ADT_A05", "MV1", "UT100^^^HOSP^MR", "PV1|1|O|WARD " _ $CHAR(233)), 8, 0)
    Do ..LogRow(header, "MSA|AE|MV1|No such patient UTNAME ALPHA ERR||PID^1^3|204^x^HL70357|E|||UTSECRET99")
    Set c = ..NewCase(header, "MV1", 0, {"FailureKind": "rejected", "SourceHeaderId": (header), "EncounterId": "UTV1"})
    Set summary = {"case_id": (c.CaseId), "operation": {"operation_key": (c.OperationKey), "patient_id": "UT100", "encounter_id": "UTV1", "payload_digest": "d"}, "failure": {"kind": "rejected", "text": "refused"}, "ward_state": {"state": "x"}, "ward_state_http_status": 200}
    Set with = {}.%FromJSON(summary.%ToJSON()), with.findings = ##class(Shutter.Util.CaseFindings).Build(c)
    Do $$$AssertTrue(with.findings.%ToJSON() [ "UTSECRET99", "the findings have the receiver's words")
    Set view = "Shutter.Util.ModelView"
    Do $$$AssertStatusOK($CLASSMETHOD(view, "Learn", c, summary), "the case is learnt")
    Set plain = $CLASSMETHOD(view, "Reduce", c, summary).%ToJSON(), tokens = ##class(Shutter.Store.CaseToken).Map(c)
    Do $$$AssertStatusOK($CLASSMETHOD(view, "Learn", c, with), "and learnt again with them")
    Do $$$AssertEquals($CLASSMETHOD(view, "Reduce", c, with).%ToJSON(), plain, "the same view: " _ plain)
    Do $$$AssertEquals(##class(Shutter.Store.CaseToken).Map(c), tokens, "the same tokens")
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.CaseToken WHERE ""Case"" = ?", c.%Id())
}

/// The evidence stores the findings as a snapshot item of their own kind. A kind outside the item store's list fails the
/// evidence, and the case with it, before anything is shown (found on the pathology rig: every order and result case
/// ended failed with no snapshot). Every kind the evidence classes add is held here, read from their source.
Method TestEveryItemKindIsStored()
{
    Do $$$AssertStatusOK(##class(Shutter.Store.SnapshotItem).KindIsValid("findings"), "findings is a snapshot item kind")
    Do $$$AssertStatusNotOK(##class(Shutter.Store.SnapshotItem).KindIsValid("no_such_kind"), "an unknown kind is refused")
    Set seen = 0
    For cls = "Shutter.Operation.Evidence", "Shutter.Util.DocumentCase" {
        Set def = ##class(%Dictionary.ClassDefinition).%OpenId(cls)
        Do $$$AssertTrue($ISOBJECT(def), cls _ " has its definition")
        Continue:'$ISOBJECT(def)
        For i = 1:1:def.Methods.Count() {
            Set code = def.Methods.GetAt(i).Implementation
            Do code.Rewind()
            While 'code.AtEnd {
                Set line = code.ReadLine(), at = 1
                For {
                    Set found = $LOCATE(line, "AddItem\(""[a-z_]+""", at, at, match)
                    Quit:'found
                    Set kind = $PIECE(match, """", 2), seen = seen + 1
                    Do $$$AssertStatusOK(##class(Shutter.Store.SnapshotItem).KindIsValid(kind), cls _ " adds " _ kind _ ", a stored kind")
                }
            }
        }
    }
    Do $$$AssertTrue(seen > 10, "the evidence's kinds were read from its source: " _ seen)
}

/// The custody in words: the engine holding the message outranks the log.
Method TestCustodyWords()
{
    Do $$$AssertTrue(##class(Shutter.Util.CaseFindings).CustodyWords("never_opened", "engine") [ "The engine holds it; it is still trying this message", "the engine holds it")
    Do $$$AssertTrue(##class(Shutter.Util.CaseFindings).CustodyWords("reached_receiver", "settled") [ "The receiver took this message on at least one attempt", "reached the receiver")
    Do $$$AssertTrue(##class(Shutter.Util.CaseFindings).CustodyWords("never_opened", "settled") [ "The log may not keep every attempt", "never opened, with its limit")
    Do $$$AssertTrue(##class(Shutter.Util.CaseFindings).CustodyWords("unknown", "unreadable") [ "does not show", "unknown")
}

/// The OBX finding matches codes in MSA-3 and each ERR's words, or the unknown words.
Method TestWordsToMatch()
{
    Set reply = ##class(Shutter.Util.ReplyWords).FromLog("MSA|AE|T-1| ERR||OBR^1^4|103^Table value not found^HL70357|E|||Test code FBX not in test catalogue|Unknown test code")
    Do $$$AssertTrue(##class(Shutter.Util.CaseFindings).WordsToMatch(reply) [ "FBX", "ERR-7's code reached")
    Set reply = ##class(Shutter.Util.ReplyWords).FromLog("REJECTED ZZUNK")
    Do $$$AssertTrue(##class(Shutter.Util.CaseFindings).WordsToMatch(reply) [ "ZZUNK", "unknown words used as they are")
}

/// The draft's lines: the custody, the reply's codes, the OBX and the character, and never the receiver's own words.
Method TestDraftLinesHoldNoFreeText()
{
    Set reply = ##class(Shutter.Util.ReplyWords).FromLog("MSA|AE|T-2|No patient Testpatient Alpha born 1980 ERR||PID^1^3|204^Unknown key identifier^HL70357|E|||No patient with identifier MRN-FAKE-1|Patient not found")
    Set obx = {"kind": "obx", "sentence": "The receiver's words name the 4th OBX of 6, set id OBX-1 = 4, code 'ZZUNK'."}
    Set character = {"kind": "characters", "fields": [{"field": "PID-5", "character": "e with a grave accent, U+00E8", "wire": "E8"}]}
    Set findings = {"custody": {"words": "The engine holds it; it is still trying this message: do not resend it and do not re-enter it by hand."}, "reply": (reply), "obx": (obx), "character": (character)}
    Set lines = ##class(Shutter.Util.CaseFindings).DraftLines(findings)
    Do $$$AssertTrue(lines [ "The engine holds it", "the custody")
    Do $$$AssertTrue(lines [ "The receiver answered AE, error code 204 (HL70357); its words are on the case page.", "the codes only")
    Do $$$AssertTrue(lines [ "set id OBX-1 = 4", "the OBX")
    Do $$$AssertTrue(lines [ "PID-5 holds e with a grave accent, U+00E8; the operation sends E8.", "the character")
    For text = "Testpatient", "1980", "MRN-FAKE-1", "Patient not found", "Unknown key identifier" { Do $$$AssertNotTrue(lines [ text, "no free text: " _ text) }
    Do $$$AssertEquals(##class(Shutter.Util.CaseFindings).DraftLines(""), "", "no findings, no lines")
}

/// CONTRACTS 10: the real finders on a result whose OBX-5 holds a value, units, a comment and an accented character; the
/// draft's lines name the segment, field and code, and carry none of the result's content.
Method TestDraftCarriesNoResultContent()
{
    Set cr = $CHAR(13), eg = $CHAR(232)
    Set text = "MSH|^~&|FAKESEND|SITE|FAKELIMS|LAB|20261105100000||ORU^R01|C77|P|2.5.1" _ cr _ "PID|1||9990000177^^^NHS^NH||Testpatient^Alpha||19800101|U" _ cr _ "OBR|1|ORD77|FIL77|PANEL1^Made-up panel^MADELAB" _ cr _ "OBX|1|ST|TST01^Made-up test 01^MADELAB||RESULT-SECRET-41|mmol/L|1-5|H|||F" _ cr _ "OBX|2|ST|ZZUNK^Made-up test NK^MADELAB||VALUE-SECRET-77 caf" _ eg _ "|g/L|||||F" _ cr _ "NTE|1||COMMENT-SECRET-55"
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString(text, .sc)
    Set msg.DocType = "2.5.1:ORU_R01"
    Set reply = ##class(Shutter.Util.ReplyWords).FromLog("MSA|AE|C77|Test code ZZUNK not recognised for VALUE-SECRET-77")
    Set findings = {"custody": {"words": (##class(Shutter.Util.CaseFindings).CustodyWords("reached_receiver", "settled"))}, "reply": (reply)}
    Set findings.obx = ##class(Shutter.Util.ObxFinding).Find(msg, ##class(Shutter.Util.CaseFindings).WordsToMatch(reply))
    Set findings.character = ##class(Shutter.Util.CharacterFinding).Of(msg, "latin1")
    Set lines = ##class(Shutter.Util.CaseFindings).DraftLines(findings)
    Do $$$AssertTrue(lines [ "set id OBX-1 = 2, code 'ZZUNK'", "the OBX named by set id and code: " _ lines)
    Do $$$AssertTrue(lines [ "OBX-5 holds e with a grave accent, U+00E8", "the field and the character")
    For secret = "VALUE-SECRET-77", "RESULT-SECRET-41", "COMMENT-SECRET-55", "mmol/L", "g/L", "caf", "Testpatient", "not recognised" {
        Do $$$AssertNotTrue(lines [ secret, "no result content in the draft: " _ secret)
    }
}

/// A structure finding says so without quoting the validator's words.
Method TestSchemaLine()
{
    Set lines = ##class(Shutter.Util.CaseFindings).DraftLines({"custody": {}, "reply": {"msa1": "", "errors": []}, "obx": {"kind": "schema", "sentence": "x"}, "character": {}})
    Do $$$AssertTrue(lines [ "does not fit its structure", lines)
}

}
