/// A message with thousands of patient numbers in one field: each reader of PID-3 and MRG-1 takes the time of the field's length, and says
/// what it says of a short one. Until 1.6.1 twenty thousand numbers took most of them eight seconds and more, and the patient check
/// minutes. Every number is made up.
Class Shutter.Test.ManyIdentifiers Extends %UnitTest.TestCase
{

/// The numbers in one field, and the seconds each step may take: several times what it needs, and less than half of what it took.
Parameter MANY = 20000;

Parameter SECONDS = 3;

/// The headers and bodies a test made, removed after it.
Property Headers As %String [ MultiDimensional ];

Property Bodies As %String [ MultiDimensional ];

Method OnAfterOneTest(testname As %String) As %Status
{
    Set id = "" For { Set id = $ORDER(..Headers(id)) Quit:id=""  Do ##class(Ens.MessageHeader).%DeleteId(id) }
    Set id = "" For { Set id = $ORDER(..Bodies(id)) Quit:id=""  Do ##class(EnsLib.HL7.Message).%DeleteId(id) }
    Kill ..Headers, ..Bodies
    Quit $$$OK
}

/// count numbers of an authority, the last one typed as given and the others PI.
ClassMethod Field(count As %Integer, last As %String = "MR", authority As %String = "HOSP") As %String
{
    Set stream = ##class(%Stream.TmpCharacter).%New()
    For i = 1:1:count { Do stream.Write($SELECT(i = 1: "", 1: "~") _ "T" _ i _ "^^^" _ authority _ "&1.2.3&ISO^" _ $SELECT(i = count: last, 1: "PI")) }
    Do stream.Rewind()
    Quit stream.Read(3600000)
}

ClassMethod Text(event As %String, pid3 As %String, mrg1 As %String = "") As %String
{
    Set cr = $CHAR(13)
    Set text = "MSH|^~\&|PAS|HOSP|WARD|HOSP|20261105100000||ADT^" _ event _ "|M" _ $INCREMENT(^||ManyIdentifiers) _ "|P|2.5.1" _ cr _ "EVN|" _ event _ "|20261105100000" _ cr
    Quit text _ "PID|1||" _ pid3 _ "||Testpatient^Alpha||19800101|U" _ cr _ $SELECT(mrg1 = "": "", 1: "MRG|" _ mrg1 _ cr) _ "PV1|1|I" _ cr
}

Method Saved(text As %String) As EnsLib.HL7.Message
{
    Set message = ##class(EnsLib.HL7.Message).ImportFromString(text, .sc)
    Set message.DocType = "2.5.1:ADT_A01"
    Do $$$AssertStatusOK(message.%Save(), "the message is stored")
    Set ..Bodies(message.%Id()) = ""
    Quit message
}

Method Header(message As EnsLib.HL7.Message, item As %String, status As %Integer) As %String
{
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.TargetConfigName = item, h.SourceConfigName = "Many Identifiers Test In", h.MessageBodyClassName = "EnsLib.HL7.Message", h.MessageBodyId = message.%Id()
    Set h.Status = status, h.TimeCreated = $ZDATETIME($ZTIMESTAMP, 3, 1, 3), h.Type = 1
    Do h.%Save()
    Set ..Headers(h.%Id()) = ""
    Quit h.%Id()
}

Method InTime(since As %Numeric, what As %String)
{
    Set took = $ZHOROLOG - since
    Do $$$AssertTrue(took < ..#SECONDS, what _ ": " _ $FNUMBER(took, "", 2) _ " s")
}

/// The operation key's two readers and the evidence's own: the number typed MR, which comes last.
Method TestTheKeyAndTheEvidence()
{
    Set key = "Shutter.Util.OperationKey", field = ..Field(..#MANY), last = "T" _ ..#MANY
    Set message = ..Saved(..Text("A40", field, field))
    Set t = $ZHOROLOG, id = $CLASSMETHOD(key, "PatientIdentifier", message, .authority, .type)
    Do ..InTime(t, "PatientIdentifier")
    Do $$$AssertEquals(id _ " " _ authority _ " " _ type, last _ " HOSP MR", "PID-3")
    Set op = {}, t = $ZHOROLOG
    Do $CLASSMETHOD(key, "MergeFields", message, op)
    Do ..InTime(t, "MergeFields")
    Do $$$AssertEquals(op."prior_patient_id" _ " " _ op."prior_patient_id_authority" _ " " _ op."merge_groups", last _ " HOSP 1", "MRG-1")
    Set index = "", pid = message.FindSegment("PID", .index), probe = ##class(Shutter.Test.EvidenceProbe).%New("Many Identifiers Test"), t = $ZHOROLOG
    Set cx = probe.Identifier(pid, 3)
    Do ..InTime(t, "the evidence's reader")
    Do $$$AssertEquals(cx, last _ "^^^HOSP^MR", "the evidence")
}

/// The escalation email's NHS number, the last of them.
Method TestTheDraft()
{
    Set message = ..Saved(..Text("A08", ..Field(..#MANY, "NH")))
    Set case = ##class(Shutter.Store.Case).%New()
    Set case.PatientId = "T1", case.PatientIdAuthority = "HOSP", case.SourceHeaderId = ..Header(message, "Many Identifiers Test Out", 9)
    Set t = $ZHOROLOG, o = ##class(Shutter.Util.EscalationDraft).Identifiers(case)
    Do ..InTime(t, "the draft's identifiers")
    Do $$$AssertEquals(o.hospital _ ", " _ o.nhs _ ", " _ o.dob, "T1 (HOSP), T" _ ..#MANY _ ", 1980-01-01", "the last one is the NHS number")
}

/// The patient check reads every number, and holds the message's against those of each newer message: of five thousand on either side, the
/// last of the one is the last of the other, or none is. (IRIS's own copy of a message that is not stored, which the check reads, grows
/// with the square of the numbers: a second for ten thousand.)
Method TestThePatientCheck()
{
    Set check = "Shutter.Util.PatientCheck", message = ..Saved(..Text("A08", ..Field(..#MANY))), t = $ZHOROLOG
    Set patients = $CLASSMETHOD(check, "Patients", message)
    Do ..InTime(t, "Patients")
    Do $$$AssertEquals(patients.%Get(0).keys.%Size(), ..#MANY, "every number is a key")
    Set item = "Many Identifiers Test Out " _ $JOB, part = ..#MANY \ 4, origin = ..Header(..Saved(..Text("A08", ..Field(part))), item, 8)
    Do ..Header(..Saved(..Text("A08", ..Field(part, "MR", "ELSEWHERE"))), item, 9)
    Set t = $ZHOROLOG, r = $CLASSMETHOD(check, "Check", $NAMESPACE, item, origin, "Many Identifiers Test Out")
    Do ..InTime(t, "the check, none shared")
    Do $$$AssertNotTrue(r.hold, "the newer message is about somebody else: " _ r.why)
    Do ..Header(..Saved(..Text("A08", $REPLACE(..Field(part - 1, "PI", "ELSEWHERE"), "T", "U") _ "~T" _ part _ "^^^HOSP^MR")), item, 9)
    Set t = $ZHOROLOG, r = $CLASSMETHOD(check, "Check", $NAMESPACE, item, origin, "Many Identifiers Test Out")
    Do ..InTime(t, "the check, the last one shared")
    Do $$$AssertTrue(r.hold && (r.why [ ("a newer message for identifier T" _ part _ " (HOSP)")), r.why)
}

/// The merge read: every number of a merge, its PID-3 and its MRG-1.
Method TestTheMergeRead()
{
    Set before = ..Saved(..Text("A08", "T1^^^HOSP^MR")), many = 2 * ..#MANY
    Do ..Saved(..Text("A40", "T1^^^HOSP^MR", ..Field(many)))
    Set t = $ZHOROLOG, read = ##class(Shutter.Util.PatientCheck).Identities($NAMESPACE, before.%Id())
    Do ..InTime(t, "the merge read")
    Do $$$AssertEquals(read.why, "", "it was read")
    Set keys = read.events.%Get(0).keys
    Do $$$AssertEquals(keys.%Size() _ " " _ keys.%Get(many).identifier, (many + 1) _ " T" _ many, "every number, the last one last")
}

/// Which number names the patient, and what each is read as, where a field is short, empty, or written in other ways. A copy of a stored
/// message (Shutter.Util.MessageCopy) keeps its segments taken apart, and is read the same.
Method TestWhichOne()
{
    Set rows = $LISTBUILD(
        $LISTBUILD("the first one typed MR", "A^^^H^PI~B^^^H^MR~C^^^H^MR", "B H MR", 3),
        $LISTBUILD("in small letters", "A^^^H^PI~B^^^H^mr", "B H mr", 2),
        $LISTBUILD("none typed MR: the first", "A^^^H^PI~B^^^N^NH", "A H PI", 2),
        $LISTBUILD("MR with something after it is no MR", "A^^^H^PI~B^^^H^MR&x", "A H PI", 2),
        $LISTBUILD("the authority's first part", "A^^^H&1.2&ISO^MR", "A H MR", 1),
        $LISTBUILD("the whole authority where its first part is empty", "A^^^&1.2&ISO^MR", "A &1.2&ISO MR", 1),
        $LISTBUILD("empty ones between", "~~B^^^H^MR~", "B H MR", 1),
        $LISTBUILD("the first one empty, and none typed MR", "~B^^^H^PI", "  ", 1),
        $LISTBUILD("a number alone", "A", "A  ", 1),
        $LISTBUILD("an empty field", "", "  ", 0))
    For i = 1:1:$LISTLENGTH(rows) {
        Set row = $LIST(rows, i), message = ..Saved(..Text("A08", $LIST(row, 2))), header = ..Header(message, "Many Identifiers Test Out", 9)
        For copy = 0, 1 {
            Set:copy message = ##class(Shutter.Util.MessageCopy).Of($NAMESPACE, header)
            Set id = ##class(Shutter.Util.OperationKey).PatientIdentifier(message, .authority, .type)
            Do $$$AssertEquals(id _ " " _ authority _ " " _ type, $LIST(row, 3), $LIST(row, 1) _ $SELECT(copy: ", in a copy", 1: ""))
            Do $$$AssertEquals(##class(Shutter.Util.PatientCheck).Patients(message).%Get(0).keys.%Size(), $LIST(row, 4), "its keys")
        }
    }
}

/// A sender that names fewer separators than HL7 has five of: what it did not name separates nothing, in the message and in its copy.
Method TestFewerSeparators()
{
    For named = "^~", "^" {
        Set message = ..Saved($REPLACE(..Text("A08", "A^^^H&1^PI~B^^^N^MR"), "|^~\&|", "|" _ named _ "|")), header = ..Header(message, "Many Identifiers Test Out", 9)
        For copy = 0, 1 {
            Set:copy message = ##class(Shutter.Util.MessageCopy).Of($NAMESPACE, header)
            Set keys = ##class(Shutter.Util.PatientCheck).Patients(message).%Get(0).keys
            Do $$$AssertEquals(keys.%Size() _ " " _ keys.%Get(0).authority, $SELECT(named = "^": "1 H&1", 1: "2 H&1"), "MSH-2 " _ named _ $SELECT(copy: ", in a copy", 1: ""))
        }
    }
}

/// A field longer than a string can be is cut where IRIS gives it whole: the number typed MR is found behind the cut.
Method TestAFieldLongerThanAString()
{
    Set stream = ##class(%Stream.TmpCharacter).%New(), filler = $TRANSLATE($JUSTIFY("", 30000), " ", "x"), count = ($$$MaxStringLength \ 30000) + 3
    Do stream.Write($PIECE(..Text("A08", "@"), "@", 1))
    For i = 1:1:count { Do stream.Write("T" _ i _ "^" _ filler _ "^^HOSP^" _ $SELECT(i = count: "MR", 1: "PI") _ $SELECT(i = count: "", 1: "~")) }
    Do stream.Write($PIECE(..Text("A08", "@"), "@", 2)), stream.Rewind()
    Set message = ##class(EnsLib.HL7.Message).ImportFromLibraryStream(stream, .sc)
    Do $$$AssertStatusOK(sc, "the message is read")
    Set index = "", pid = message.FindSegment("PID", .index)
    Do pid.GetValueAt(3, , , , , .cut)
    Do $$$AssertTrue(cut, "its PID-3 is longer than a string")
    Do $$$AssertEquals(##class(Shutter.Util.OperationKey).PatientIdentifier(message, .authority, .type) _ " " _ type, "T" _ count _ " MR", "the last one")
    Do $$$AssertEquals(##class(Shutter.Util.PatientCheck).Patients(message).%Get(0).keys.%Size(), count, "every number once")
}

}
