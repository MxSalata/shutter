/// What Shutter says of a refused message's patient (Shutter.Util.PatientSeen; design 1.6.0, 5.3 and 5.4): whether a registration was sent
/// to that system before, and whether the NHS number went out with another hospital number. Every message is made up. A word, header ids
/// and times are kept, never a number of the patient's.
Class Shutter.Test.PatientSeen Extends Shutter.Test.RefusedKit
{

/// An order refused because the receiver doesn't know its patient.
Method Unknown(control As %String, pid3 As %String, second As %Numeric = 0) As Shutter.Store.Case
{
    Quit ..Refused(control, "MSA|AE|" _ control _ "|Patient not found", second, , pid3)
}

/// A registration on the item that carries them: its header. status: 9 completed, 8 failed, 2 queued.
Method Registration(event As %String, pid3 As %String, status As %Integer, second As %Numeric, item As %String = "") As %String
{
    Quit ..Delivery(..Body("ADT^" _ event _ "^ADT_A05", event _ $INCREMENT(^||n), pid3), status, second, $SELECT(item = "": ..AdtItem(), 1: item))
}

/// A seen object's sentences, as one text.
Method Says(seen As %DynamicObject, what As %String = "order") As %String
{
    Set out = "", iter = $CLASSMETHOD(..#SEEN, "Words", seen, "Lab", what).%GetIterator()
    While iter.%GetNext(.i, .w) { Set out = out _ $SELECT(out = "": "", 1: " ") _ w }
    Quit out
}

/// The exact words of design 5.3 and 5.4.
Method TestWords()
{
    Set at = "2026-11-02T14:10:00.000Z", since = "2026-10-27T09:00:00.000Z"
    Do ..Sentence({"word": "failed", "headerId": "4711", "at": (at), "event": "A28"}, "An A28 for this patient failed on 2 Nov 14:10 (header 4711), before this order. Without it the patient does not exist there.")
    Do ..Sentence({"word": "failed", "headerId": "4711", "at": (at), "event": "A28", "after": true}, "An A28 for this patient failed on 2 Nov 14:10 (header 4711), after this order. Without it the patient does not exist there.")
    Do ..Sentence({"word": "failed", "headerId": "4711", "at": (at), "event": "A08"}, "An A08 for this patient failed on 2 Nov 14:10 (header 4711), before this order. The patient may not exist there.")
    Do ..Sentence({"word": "accepted", "headerId": "4712", "at": (at), "event": "A28"}, "An A28 for this patient was accepted on 2 Nov 14:10. The receiver may have refused it later.")
    Do ..Sentence({"word": "accepted", "headerId": "4712", "at": (at), "event": "A04", "after": true}, "An A04 for this patient was accepted on 2 Nov 14:10, after this order. The receiver may have refused it later.")
    Do ..Sentence({"word": "none", "since": (since)}, "No A28 or other registration for this patient was sent to Lab from this production since 27 Oct 09:00, which is as far back as Shutter read. The patient may have come with the go-live bulk load or by another route.")
    Do ..Sentence({"word": "not_read", "why": "no_identifier"}, "Shutter could not read whether one was sent: the message names no patient number with its authority.")
    Do ..Sentence({"word": "not_read", "why": "queued", "event": "A28", "headerId": "4713"}, "Shutter could not read whether one was sent: an A28 for this patient is still waiting in the engine (header 4713).")
    Do ..Sentence({"word": "not_read"}, "Shutter could not read whether one was sent.")
    Do ..Sentence({"word": "second_number", "secondHeaderId": "4650", "secondAt": "2026-11-01T11:20:00.000Z"}, "The NHS number in this message was also sent with another hospital number on 1 Nov 11:20 (header 4650). The receiver may have tried to merge the two records by itself and failed because their details differ. Shutter does not merge or correct either. The PAS team decides which record is right.")
    Do ..Sentence({"word": "second_number", "since": (since)}, "Another hospital number under this NHS number was not seen since 27 Oct 09:00, which is as far back as Shutter read.")
    Do ..Sentence({"word": "second_number", "why": "no_nhs"}, "Shutter could not look for another hospital number: the message has no NHS number.")
    Do ..Sentence({"word": "something new"}, "")
    Do $$$AssertEquals($CLASSMETHOD(..#SEEN, "Words", "", "Lab").%Size(), 0, "nothing seen, nothing said")
    Do $$$AssertTrue(..Says({"word": "failed", "headerId": "1", "at": (at), "event": "A28"}, "result") [ ", before this result.", "a result is called a result")
}

Method Sentence(seen As %DynamicObject, expected As %String)
{
    Do $$$AssertEquals(..Says(seen), expected, seen.%ToJSON())
}

/// One pass over the registrations, for orders of several patients: one that failed, one that was accepted, both, none, and one of another
/// authority's patient with the same number.
Method TestRegistrations()
{
    Do ..Poll(0, , 1)
    Set oldest = ..Registration("A28", "UT900^^^HOSP^MR", 9, -172800)
    Set failed = ..Registration("A28", "UT101^^^HOSP^MR", 8, -7200)
    Do ..Registration("A05", "UT102^^^HOSP^MR", 9, -86400), ..Registration("A28", "UT103^^^HOSP^MR", 9, -5000)
    Set accepted = ..Registration("A08", "9990000102^^^NHS^NH~UT102^^^HOSP^MR", 9, -3600)
    Do ..Registration("A28", "UT103^^^HOSP^MR", 8, -4000), ..Registration("A28", "UT105^^^CLINIC^MR", 8, -4000), ..Registration("A02", "UT104^^^HOSP^MR", 9, -3000)
    For i = 1:1:5 { Set c(i) = ..Unknown("R" _ i, "UT10" _ i _ "^^^HOSP^MR", 10 + i) }
    Do ..Poll(60)
    Do $$$AssertEquals(..SeenOf(c(1)).%ToJSON(), {"word": "failed", "headerId": (failed), "at": (..At(-7200)), "event": "A28"}.%ToJSON(), "the one that failed")
    Do $$$AssertEquals(..SeenOf(c(2)).%ToJSON(), {"word": "accepted", "headerId": (accepted), "at": (..At(-3600)), "event": "A08"}.%ToJSON(), "the newest accepted one, by any number of the patient's")
    Do $$$AssertEquals(..SeenOf(c(3)).%Get("word"), "accepted", "an accepted one speaks before a later one that failed")
    Do $$$AssertEquals(..SeenOf(c(4)).%ToJSON(), {"word": "none", "since": (..At(-172800))}.%ToJSON(), "a transfer registers nobody: none, back to the oldest message read")
    Do $$$AssertEquals(..SeenOf(c(5)).%Get("word"), "none", "the same number of another authority is another patient")
}

/// A failed registration names its own case, when it has one.
Method TestTheCaseOfTheFailure()
{
    Do ..Poll(0, , 1)
    Set failed = ..Registration("A28", "UT110^^^HOSP^MR", 8, -7200), own = ..NewCase(failed, "own", -7000, {"Receiver": (..Receiver _ " ADT")}), c = ..Unknown("F1", "UT110^^^HOSP^MR", 10)
    Do ..Poll(60)
    Do $$$AssertEquals(..SeenOf(c).%Get("caseId"), own.CaseId, "its case")
}

/// A registration the engine still holds: said as it is, and looked at again in the next pass.
Method TestStillInTheEngine()
{
    Do ..Poll(0, , 1)
    Set waiting = ..Registration("A28", "UT120^^^HOSP^MR", 2, -100), c = ..Unknown("Q1", "UT120^^^HOSP^MR", 10)
    Do ..Poll(60)
    Set seen = ..SeenOf(c)
    Do $$$AssertEquals(seen.%Get("word") _ "|" _ seen.%Get("why") _ "|" _ seen.%Get("headerId"), "not_read|queued|" _ waiting, "it waits in the engine")
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "UPDATE Ens.MessageHeader SET Status = 9 WHERE ID = ?", waiting)
    Do ..Poll(300)
    Do $$$AssertEquals(..SeenOf(c).%Get("word"), "not_read", "no second pass within ten minutes")
    Do ..Poll(700)
    Do $$$AssertEquals(..SeenOf(c).%Get("word"), "accepted", "the next pass says how it ended")
}

/// A registration sent after the refused message is not left out: saying that none was sent would be wrong.
Method TestSentAfterTheMessage()
{
    Do ..Poll(0, , 1)
    Do ..Registration("A28", "UT900^^^HOSP^MR", 9, -100)
    Set a = ..Unknown("S1", "UT131^^^HOSP^MR", 10), b = ..Unknown("S2", "UT132^^^HOSP^MR", 11)
    Do ..Registration("A28", "UT131^^^HOSP^MR", 9, 20), ..Registration("A28", "UT132^^^HOSP^MR", 8, 21)
    Do ..Poll(60)
    Do $$$AssertEquals(..SeenOf(a).%Get("word") _ ..SeenOf(a).%Get("after"), "accepted1", "accepted, after it")
    Do $$$AssertEquals(..SeenOf(b).%Get("word") _ ..SeenOf(b).%Get("after"), "failed1", "failed, after it")
}

/// What can't be read is said, with why, and never as "none": a message with no number and its authority, one the site has deleted, an item
/// with no message in it, and a receiver whose own item carries no registration while the site named no other.
Method TestNotRead()
{
    Do ..Poll(0, , 1)
    Do ..Registration("A28", "UT900^^^HOSP^MR", 9, -100)
    Set bare = ..Unknown("N1", "UT140", 10), gone = ..Unknown("N2", "UT141^^^HOSP^MR", 11)
    Set body = ##class(Ens.MessageHeader).%OpenId(gone.OriginHeaderId).MessageBodyId
    Do ##class(EnsLib.HL7.Message).%DeleteId(body)
    Do ..Poll(60)
    Do $$$AssertEquals(..SeenOf(bare).%ToJSON(), {"word": "not_read", "why": "no_identifier"}.%ToJSON(), "no authority")
    Do $$$AssertEquals(..SeenOf(gone).%ToJSON(), {"word": "not_read", "why": "no_message"}.%ToJSON(), "the message has gone")
}

Method TestNoRegistrationsWhereItLooked()
{
    Do ..Poll(0, , 1)
    Set c = ..Unknown("E1", "UT150^^^HOSP^MR", 10)
    Do ..Poll(60)
    Do $$$AssertEquals(..SeenOf(c).%ToJSON(), {"word": "not_read", "why": "empty"}.%ToJSON(), "the item the site named has carried nothing")
    // None named: the receiver's own item, which carries orders.
    Do ..OnAfterOneTest(), ..OnBeforeOneTest()
    Set own = ..Profile({"refusal_causes": {"enabled": true, "rules": (..Rules())}})
    Do ..Poll(0, own, 1)
    Set c = ..Unknown("E2", "UT151^^^HOSP^MR", 10)
    Do ..Poll(60, own)
    Do $$$AssertEquals(..SeenOf(c).%ToJSON(), {"word": "not_read", "why": "no_items"}.%ToJSON(), "its own item carries no registration, and no other is named")
    Do ..Registration("A28", "UT900^^^HOSP^MR", 9, 5, ..Item())
    Set d = ..Unknown("E3", "UT152^^^HOSP^MR", 700)
    Do ..Poll(760, own)
    Do $$$AssertEquals(..SeenOf(d).%Get("word"), "none", "one that carries both is read")
}

/// A pass reads seven days, and so many messages at most; "none" says how far back that was.
Method TestHowFarBack()
{
    Do ..Poll(0, , 1)
    Do ..Registration("A28", "UT160^^^HOSP^MR", 8, -8 * 86400), ..Registration("A28", "UT900^^^HOSP^MR", 9, -6 * 86400)
    Set c = ..Unknown("H1", "UT160^^^HOSP^MR", 10)
    Do ..Poll(60)
    Do $$$AssertEquals(..SeenOf(c).%ToJSON(), {"word": "none", "since": (..At(60 - (7 * 86400)))}.%ToJSON(), "eight days ago is past the seven it reads")
    For i = 1:1:12 { Do ..Registration("A08", "UT900^^^HOSP^MR", 9, 100 + i) }
    Set r = ..Unknown("H2", "UT160^^^HOSP^MR", 700)
    Do ..Poll(710)
    Set g = ..Group("no-patient")
    Do ##class(Shutter.Store.GroupMember).Note(..MemberOf(r).%Id(), "")
    Do $CLASSMETHOD(..#SEEN, "Pass", $CLASSMETHOD(..#CAUSES, "ReceiverOf", ..Entry()), ..At(2000), 10)
    Do $$$AssertEquals(..SeenOf(r).%ToJSON(), {"word": "none", "since": (..At(103))}.%ToJSON(), "with ten messages read, back to the tenth")
}

/// The words of "none" never say that no registration exists.
Method TestNoneIsNotNever()
{
    Set says = ..Says({"word": "none", "since": "2026-10-27T09:00:00.000Z"})
    For bad = "does not exist", "never", "no A28 exists", "There is no" { Do $$$AssertNotTrue(says [ bad, "not: " _ bad) }
    Do $$$AssertTrue(says [ "as far back as Shutter read" && (says [ "bulk load"), says)
}

/// Design 5.4: two patients under one NHS number. The other message is named by its header; the number itself is nowhere in what Shutter
/// keeps of the group: not in its rows, its history, its marks, its card or the log.
Method TestSecondNumber()
{
    Do ..Poll(0, , 1)
    Set other = ..Registration("A08", "9990000417^^^NHS^NH~UTSECOND77^^^HOSP^MR", 9, -3600)
    Do ..Registration("A08", "9990000417^^^NHS^NH~UTFIRST76^^^HOSP^MR", 9, -1800)
    &sql(SELECT MAX(ID) INTO :logged FROM Ens_Util.Log)
    Set c = ..Refused("T1", "MSA|AE|T1|Merge failed: UTSECOND77 holds other details", 10, , "UTFIRST76^^^HOSP^MR~999 000 0417^^^NHS^NH")
    Set d = ..Refused("T2", "MSA|AE|T2|Details differ from UTSECOND77 ERR|||204^x", 11, , "9990000417^^^NHS^NH~UTFIRST76^^^HOSP^MR")
    Do ..Poll(60)
    For one = c, d { Do $$$AssertEquals(..SeenOf(one).%ToJSON(), {"word": "second_number", "secondHeaderId": (other), "secondAt": (..At(-3600))}.%ToJSON(), "the other message's header and time, " _ one.SourceMessageId) }
    Set g = ..Group("merge")
    If '$$$AssertTrue($ISOBJECT(g), "a group of failed merges") Quit
    Set all = ##class(Shutter.API.Groups).Detail(g).%ToJSON() _ ##class(Shutter.API.Groups).Detail(..Group("details")).%ToJSON() _ ..CardOf(g)
    Set node = "^Shutter.Group(""mark"")"
    For { Set node = $QUERY(@node) Quit:node'["""mark"""  Set all = all _ node _ $SELECT($LISTVALID(@node): $LISTTOSTRING(@node, "|", 1), 1: @node) }
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceClass <> 'EnsLib.HL7.Operation.TCPOperation'", +logged)
    While rs.%Next() { Set all = all _ rs.%Get("Text") }
    For secret = "UTSECOND77", "UTFIRST76", "9990000417", "999 000 0417", "UTNAME", "other details" { Do $$$AssertNotTrue(all [ secret, "nowhere: " _ secret) }
    Do $$$AssertTrue(..CardOf(g) [ "(header " _ other _ ")", "the card names the header: " _ ..CardOf(g))
}

/// What is no second number: another hospital's number for the same person, the number a merge itself names, and an NHS number that stands
/// for none. Without an NHS number there is nothing to look for.
Method TestNoSecondNumber()
{
    Do ..Poll(0, , 1)
    Set first = ..Registration("A08", "9990000425^^^NHS^NH~UT200^^^HOSP^MR", 9, -3600)
    Do ..Registration("A08", "9990000425^^^NHS^NH~CL500^^^CLINIC^MR", 9, -3500), ..Registration("A08", "0000000000^^^NHS^NH~UT201^^^HOSP^MR", 9, -3400)
    Do ..Registration("A08", "9990000433^^^NHS^NH~UT205^^^HOSP^MR", 9, -3300)
    Set clinic = ..Refused("Z1", "MSA|AE|Z1|Merge failed", 10, , "9990000425^^^NHS^NH~UT200^^^HOSP^MR")
    Set placeholder = ..Refused("Z2", "MSA|AE|Z2|Merge failed", 11, , "0000000000^^^NHS^NH~UT200^^^HOSP^MR")
    Set without = ..Refused("Z3", "MSA|AE|Z3|Merge failed", 12, , "UT200^^^HOSP^MR")
    // A merge of UT205 into UT206 names both.
    Set header = ..Delivery(..Body("ADT^A40^ADT_A39", "Z4", "9990000433^^^NHS^NH~UT206^^^HOSP^MR", "MRG|UT205^^^HOSP^MR"), 8, 13)
    Do ..LogRow(header, "MSA|AE|Z4|Merge failed")
    Set merge = ..NewCase(header, "Z4", 13)
    Do ..Poll(60)
    Set unseen = {"word": "second_number", "since": (..At(-3600))}.%ToJSON()
    Do $$$AssertEquals(..SeenOf(clinic).%ToJSON(), unseen, "another authority's number is not another patient")
    Do $$$AssertEquals(..SeenOf(merge).%ToJSON(), {"word": "second_number", "since": (..At(-3600)), "of": "message"}.%ToJSON(), "the number the merge itself names")
    For one = placeholder, without { Do $$$AssertEquals(..SeenOf(one).%ToJSON(), {"word": "second_number", "why": "no_nhs"}.%ToJSON(), "no NHS number to look by, " _ one.SourceMessageId) }
}

/// Design 5.3: one pass answers for every message that waits, 500 here, and there is no second within ten minutes.
Method TestOnePassForAll()
{
    Do ..Poll(0, , 1)
    For i = 1:1:500 { Do:i#2 ..Registration("A28", "UTM" _ i _ "^^^HOSP^MR", $SELECT(i # 4 = 1: 8, 1: 9), -600 + i) Set c(i) = ..Unknown("M" _ i, "UTM" _ i _ "^^^HOSP^MR", 1) }
    Set began = $ZHOROLOG
    Do ..Poll(60)
    Set took = $NUMBER($ZHOROLOG - began, 2), g = ..Group("no-patient"), id = $SELECT($ISOBJECT(g): g.%Id(), 1: 0)
    For pair = "failed:125", "accepted:125", "none:250" {
        Set like = "{""word"":""" _ $PIECE(pair, ":") _ """"
        &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.GroupMember WHERE GroupId = :id AND Seen %STARTSWITH :like)
        Do $$$AssertEquals(+n, $PIECE(pair, ":", 2), $PIECE(pair, ":") _ ", in one poll of " _ took _ " s")
    }
    Do $$$AssertTrue(took < 15, "grouped and looked at within a part's five seconds and a pass's ten: " _ took _ " s")
    Set card = ..CardOf(g)
    Do $$$AssertTrue((card [ "For 125 ") && (card [ "for 250 "), "the card counts them: " _ card)
    Set late = ..Unknown("LATE", "UTM1^^^HOSP^MR", 61)
    Do ..Poll(90), ..Poll(600)
    Do $$$AssertEquals(..SeenOf(late).%Size(), 0, "not looked at again within ten minutes")
    Do ..Poll(661)
    Do $$$AssertEquals(..SeenOf(late).%Get("word"), "failed", "but after them")
}

/// So many numbers of one patient, as a PID-3 has them.
ClassMethod Numbers(prefix As %String, many As %Integer) As %String
{
    Set out = prefix _ "1^^^HOSP^MR"
    For i = 2:1:many { Set out = out _ "~" _ prefix _ i _ "^^^HOSP^MR" }
    Quit out
}

/// Fifty numbers of a field are read. What they find is said; "none" never is where some were left out, neither of a message with more
/// than fifty nor of one whose number could be among those left out of a registration.
Method TestMoreNumbersThanItReads()
{
    Do ..Poll(0, , 1)
    Do ..Registration("A28", "UT900^^^HOSP^MR", 9, -200)
    Set failed = ..Registration("A28", "UTF7^^^HOSP^MR", 8, -100)
    Set found = ..Unknown("L1", ..Numbers("UTF", 60), 10), cut = ..Unknown("L2", ..Numbers("UTG", 60), 11), whole = ..Unknown("L3", ..Numbers("UTH", 50), 12)
    Set nhs = ..Refused("L4", "MSA|AE|L4|Merge failed", 13, , ..Numbers("UTK", 60) _ "~9990000417^^^NHS^NH"), few = ..Refused("L5", "MSA|AE|L5|Merge failed", 14, , "UTQ1^^^HOSP^MR~9990000425^^^NHS^NH")
    Do ..Poll(60)
    Do $$$AssertEquals(..SeenOf(found).%Get("word") _ "|" _ ..SeenOf(found).%Get("headerId"), "failed|" _ failed, "one of the first fifty")
    Do $$$AssertEquals(..SeenOf(cut).%ToJSON(), {"word": "not_read", "why": "unread_numbers"}.%ToJSON(), "sixty, and none of the first fifty")
    Do $$$AssertEquals(..SeenOf(whole).%Get("word"), "none", "fifty are all of them")
    Do $$$AssertEquals(..SeenOf(nhs).%ToJSON(), {"word": "second_number", "why": "unread_numbers"}.%ToJSON(), "its NHS number is the sixty-first: that it has none would be wrong")
    Do $$$AssertTrue(..SeenOf(few).%Get("since") '= "", "one with two numbers, and nothing left unread")
    // A registration with sixty: it could be anyone's whose number isn't among its first fifty.
    Do ..Registration("A28", ..Numbers("UTJ", 60), 9, 100)
    Set hidden = ..Unknown("L6", "UTJ55^^^HOSP^MR", 110), last = ..Unknown("L7", "UTJ50^^^HOSP^MR", 111)
    Do ..Poll(700)
    Do $$$AssertEquals(..SeenOf(last).%Get("word"), "accepted", "the fiftieth number of a registration")
    For one = hidden, whole { Do $$$AssertEquals(..SeenOf(one).%ToJSON(), {"word": "not_read", "why": "unread_messages"}.%ToJSON(), "not none: " _ one.SourceMessageId) }
    Do $$$AssertEquals(..SeenOf(found).%Get("word"), "failed", "what was seen stays")
    Do $$$AssertEquals(..Says(..SeenOf(cut)), "Shutter could not read whether one was sent: the message holds more numbers of its patient than Shutter reads.", "said of the message")
    Do $$$AssertEquals(..Says(..SeenOf(hidden)), "Shutter could not read whether one was sent: a message that went there could not be read in full, and it may be this patient's.", "said of the registration")
    // Numbers of three hundred characters: the first thirty-odd are read, and none is cut in two.
    Set wide = "UTW1^^^HOSP^MR"
    For i = 2:1:45 { Set wide = wide _ "~UTW" _ i _ $TRANSLATE($JUSTIFY("", 290), " ", "x") _ "^^^HOSP^MR" }
    Do ..Registration("A28", "UTW1^^^HOSP^MR", 8, 120)
    Set first = ..Unknown("L8", wide, 130), rest = ..Unknown("L9", $PIECE(wide, "~", 2, 45), 131)
    Do ..Poll(1301)
    Do $$$AssertEquals(..SeenOf(first).%Get("word") _ "|" _ ..SeenOf(rest).%Get("why"), "failed|unread_numbers", "a field of 13,000 characters")
    // The registration with sixty goes, and the next look can tell again.
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Ens.MessageHeader WHERE TargetConfigName = ? AND TimeCreated > ?", ..AdtItem(), ..Engine(..At(90)))
    Do ..Poll(1902)
    Do $$$AssertEquals(..SeenOf(hidden).%Get("word"), "none", "and with it gone, none")
}

/// A registration that can't be read at all is no "none" either. A message of another kind on the item is no registration.
Method TestARegistrationThatIsGone()
{
    Do ..Poll(0, , 1)
    Do ..Registration("A28", "UT900^^^HOSP^MR", 9, -200)
    Set c = ..Unknown("G1", "UT170^^^HOSP^MR", 10), h = ##class(Ens.MessageHeader).%OpenId(..Registration("A28", "UT901^^^HOSP^MR", 9, -100))
    Set h.MessageBodyClassName = "Ens.StringRequest"
    Do h.%Save(), ..Poll(60)
    Do $$$AssertEquals(..SeenOf(c).%Get("word"), "none", "a message that is not HL7")
    Set h.MessageBodyClassName = "EnsLib.HL7.Message"
    Do h.%Save(), ##class(EnsLib.HL7.Message).%DeleteId(h.MessageBodyId), ..Poll(700)
    Do $$$AssertEquals(..SeenOf(c).%ToJSON(), {"word": "not_read", "why": "unread_messages"}.%ToJSON(), "one whose message is gone")
}

/// A field of tens of thousands of numbers takes no longer than another.
Method TestAFieldOfThousandsOfNumbers()
{
    Do ..Poll(0, , 1)
    Set long = ..Numbers("UTL", 40000)
    For i = 1:1:2 { Do ..Registration("A28", long, 9, -100 * i) }
    Do ..Unknown("W1", long, 10), ..Unknown("W2", "UT1^^^HOSP^MR", 11)
    Set began = $ZHOROLOG
    Do ..Poll(60)
    Set took = $ZHOROLOG - began
    Do $$$AssertTrue(took < 2, "four messages, three of them with 40,000 numbers: " _ $NUMBER(took, 2) _ " s")
}

/// A pass looks at its time after each message, not once in two hundred. What it had no time for is not answered, and not called none: a
/// refused message waits for the next pass, and "none" says how far back this one read.
Method TestItStopsInTime()
{
    Do ..Poll(0, , 1)
    Set lines = "NTE|1||x"
    For i = 2:1:3000 { Set lines = lines _ $CHAR(13) _ "NTE|" _ i _ "||x" }
    // Each takes long to read, since every segment of an order may be another patient's.
    Set body = ..Body("ORM^O01^ORM_O01", "SLOW", "UT900^^^HOSP^MR", lines), r = $CLASSMETHOD(..#CAUSES, "ReceiverOf", ..Entry())
    Do ..Registration("A28", "UT180^^^HOSP^MR", 8, -5000)
    For i = 1:1:40 { Do ..Delivery(body, 9, -1000 + i, ..AdtItem()) }
    Set c = ..Unknown("Y1", "UT180^^^HOSP^MR", 10), d = ..Unknown("Y2", "UT181^^^HOSP^MR", 11)
    // Grouped, with no pass due yet.
    Set ^Shutter.Group("mark", "causes", "seen", ..Receiver) = ..At(50)
    Do ..Poll(60)
    Do $$$AssertStatusOK($CLASSMETHOD(..#SEEN, "Pass", r, ..At(700), 5000, .05), "a pass with a twentieth of a second")
    Set since = ..SeenOf(c).%Get("since")
    Do $$$AssertTrue((..SeenOf(c).%Get("word") = "none") && (since ]] ..At(-999)), "it stopped among the first forty, and says how far it came: " _ ..SeenOf(c).%ToJSON())
    Do $$$AssertStatusOK($CLASSMETHOD(..#SEEN, "Pass", r, ..At(1400)), "one with its usual ten")
    Do $$$AssertEquals(..SeenOf(c).%Get("word") _ "|" _ ..SeenOf(d).%Get("word"), "failed|none", "finds the one behind them")
    // Twelve such refused messages: those never looked at come first, so the one that has its answer has no turn.
    For i = 1:1:12 { Set header = ..Delivery(body, 8, 100) Do ..LogRow(header, "MSA|AE|SLOW|Patient not found"), ..NewCase(header, "SLOW", 100) }
    Set ^Shutter.Group("mark", "causes", "seen", ..Receiver) = ..At(1400)
    Do ..Registration("A28", "UT181^^^HOSP^MR", 9, 1450), ..Poll(1500)
    Set before = ..SeenOf(d).%ToJSON(), id = ..Group("no-patient").%Id()
    Do $$$AssertStatusOK($CLASSMETHOD(..#SEEN, "Pass", r, ..At(2100), 5000, .05), "a short pass again")
    &sql(SELECT COUNT(*), COUNT(Seen) INTO :all, :seen FROM Shutter_Store.GroupMember WHERE GroupId = :id)
    Do $$$AssertTrue((all = 14) && (seen > 2) && (seen < 14), "some have their answer, the others wait: " _ seen _ " of " _ all)
    Do $$$AssertTrue(..CardOf(..Group("no-patient")) [ "has not looked yet at", "and the card says so")
    Do $$$AssertEquals(..SeenOf(d).%ToJSON(), before, "nor was the other looked at again")
    // Six newer ones, and a pass that reads five: between the last look at d and these is one it never read.
    For i = 1:1:6 { Do ..Registration("A28", "UT900^^^HOSP^MR", 9, 2000 + i) }
    Do $$$AssertStatusOK($CLASSMETHOD(..#SEEN, "Pass", r, ..At(2800), 5), "a pass of five headers")
    Do $$$AssertEquals(..SeenOf(d).%ToJSON(), {"word": "none", "since": (..At(2002))}.%ToJSON(), "so none since then only: an older none would be wrong")
    &sql(SELECT COUNT(*), COUNT(Seen) INTO :all, :seen FROM Shutter_Store.GroupMember WHERE GroupId = :id)
    Do $$$AssertEquals(seen, all, "and all have an answer now")
}

/// While refusals keep coming in, the look waits for the rest of them, since the next one is ten minutes away: until none has come for
/// twenty seconds, or the first has waited for two minutes.
Method TestItWaitsForTheRestOfABurst()
{
    Do ..Poll(0, , 1)
    Do ..Registration("A28", "UT900^^^HOSP^MR", 9, -100)
    Set a = ..Unknown("B1", "UT190^^^HOSP^MR", 10)
    Do ..Poll(20)
    Do $$$AssertEquals(..SeenOf(a).%Size(), 0, "the first is ten seconds old, and more may come")
    Set b = ..Unknown("B2", "UT191^^^HOSP^MR", 25)
    Do ..Poll(40)
    Do $$$AssertEquals(..SeenOf(a).%Size(), 0, "one did")
    Do ..Poll(50)
    For one = a, b { Do $$$AssertEquals(..SeenOf(one).%Get("word"), "none", "one look for both: " _ one.SourceMessageId) }
    // Refusals that never stop, one every ten seconds.
    For i = 0:1:14 { Set c(i) = ..Unknown("C" _ i, "UT19" _ i _ "^^^HOSP^MR", 700 + (i * 10)) Do ..Poll(706 + (i * 10)) }
    Do $$$AssertEquals(..SeenOf(c(0)).%Get("word") _ ..SeenOf(c(12)).%Get("word") _ ..SeenOf(c(13)).%Get("word"), "nonenone", "after two minutes it looks at those there are")
}

/// A group of one says its message's own sentence.
Method TestCardOfOne()
{
    Do ..Poll(0, , 1)
    Set failed = ..Registration("A28", "UT300^^^HOSP^MR", 8, -7200)
    Do ..Unknown("O1", "UT300^^^HOSP^MR", 10), ..Poll(60)
    Set card = ..CardOf(..Group("no-patient"))
    Do $$$AssertTrue(card [ ("An A28 for this patient failed on 5 Nov 06:00 (header " _ failed _ "), before this order. Without it the patient does not exist there."), card)
}

}
