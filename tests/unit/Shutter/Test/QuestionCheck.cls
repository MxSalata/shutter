/// What is said of a patient's number typed in a question (Shutter.Util.QuestionCheck; CONTRACTS 21.10): the numbers it finds
/// and what it lets through, the case's own among them, which the model's view takes out, a site whose cases show none, its
/// sentence, a check that breaks, and the two routes, where it comes before anything is stored or spent and sendAsTyped
/// passes it. Every number is made up: NHS numbers of the test
/// range (999), and patient and visit numbers with letters no feed uses. A message names its row and never the number, as the
/// check's own words do. The cases are made by hand and purged after each test, with what the check wrote to the event log.
Class Shutter.Test.QuestionCheck Extends %UnitTest.TestCase
{

/// The case a question is about: its patient, visit and prior numbers are too short to show a shape.
Parameter ASKED = "UT-QC-0001";

/// Another case of the site, whose numbers show the shape: three letters and seven digits, and three letters, a hyphen and six.
Parameter SITE = "UT-QC-0002";

Property LogBefore As %Integer;

Method OnBeforeOneTest(testname As %String) As %Status
{
    Do ..Clear()
    &sql(SELECT MAX(ID) INTO :last FROM Ens_Util.Log)
    Set ..LogBefore = +$GET(last)
    Quit $$$OK
}

Method OnAfterOneTest(testname As %String) As %Status
{
    Do ..Clear()
    Set last = ..LogBefore
    &sql(DELETE FROM Ens_Util.Log WHERE ID > :last AND SourceClass = 'Shutter.Util.QuestionCheck')
    Quit $$$OK
}

ClassMethod Clear()
{
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM Shutter_Store.""Case"" WHERE CaseId %STARTSWITH 'UT-QC-'")
    While rs.%Next() { Do ##class(Shutter.Store.Case).PurgeCase(rs.%Get("ID")) }
}

/// A case with the numbers a row needs.
ClassMethod Make(caseId As %String, patient As %String, visit As %String, priorPatient As %String = "", priorVisit As %String = "", control As %String = "") As Shutter.Store.Case
{
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.CaseId = caseId, c.OperationKey = "UT^UT^" _ patient _ "^" _ visit _ "^transfer^" _ caseId
    Set c.Event = "transfer", c.PatientId = patient, c.EncounterId = visit, c.PriorPatientId = priorPatient, c.PriorEncounterId = priorVisit
    Set c.SourceMessageId = control, c.FailureKind = "delivery_failed", c.State = "escalated", c.Receiver = "Downstream Out"
    Set c.OpenedAt = "2026-10-20T10:00:00Z", c.UpdatedAt = c.OpenedAt
    Set sc = c.%Save()
    If $$$ISERR(sc) Throw ##class(%Exception.StatusException).CreateFromStatus(sc)
    Quit c
}

ClassMethod Asked() As Shutter.Store.Case
{
    Quit ..Make(..#ASKED, "QK9107", "VQ-9107", "QK9108", "VQ-9108")
}

ClassMethod Site(control As %String = "") As Shutter.Store.Case
{
    Quit ..Make(..#SITE, "ZQX1000001", "VZQ-100001", , , control)
}

/// What the check says of a text, without the text: goes on, warned (a number would be sent as typed), or other words.
ClassMethod Says(text As %String, case As Shutter.Store.Case = "") As %String
{
    Set warning = ##class(Shutter.Util.QuestionCheck).Warning(text, case)
    Quit $SELECT(warning = "": "goes on", warning [ "would be sent to the model as you typed it": "warned", 1: "other words")
}

/// One row: what is in the text, the text, and what is said of it.
Method Row(what As %String, text As %String, expected As %String, case As Shutter.Store.Case = "")
{
    Do $$$AssertEquals(..Says(text, case), expected, what)
}

/// An NHS number is ten digits with a right check digit, alone or in groups, and not a part of a longer number.
Method TestNHSNumbers()
{
    Do ..Row("an NHS number inside a sentence", "Why was 9990000018 admitted twice?", "warned")
    Do ..Row("one with spaces, as it is printed", "Why was 999 000 0018 admitted twice?", "warned")
    Do ..Row("one with hyphens", "Is 999-000-0018 the same person?", "warned")
    Do ..Row("one pasted with no-break spaces", "Is 999" _ $CHAR(160) _ "000" _ $CHAR(160) _ "0018 the same person?", "warned")
    Do ..Row("one pasted with typographic hyphens", "Is 999" _ $CHAR(8209) _ "000" _ $CHAR(8209) _ "0018 the same person?", "warned")
    Do ..Row("one after a colon", "NHS number:9990000026", "warned")
    Do ..Row("one written against the letters NHS", "Look at NHS9990000026.", "warned")
    Do ..Row("one after another number", "On ward 4 999 000 0018 has no bed", "warned")
    Do ..Row("a wrong check digit", "Why was 9990000019 admitted twice?", "goes on")
    Do ..Row("ten digits no check digit fits", "Why was 9990000145 admitted twice?", "goes on")
    Do ..Row("a longer number that ends with one", "Why was 99990000018 refused?", "goes on")
    Do ..Row("a longer number that starts with one", "Why was 99900000181 refused?", "goes on")
    Do ..Row("one inside a longer code", "Why was X9990000018 refused?", "goes on")
}

/// What has as many digits and is nobody's number, several of them with ten digits whose last would be a right check digit.
Method TestWhatIsNobodysNumber()
{
    Do ..Site()
    Do ..Row("no number at all", "Why did the last three transfers fail?", "goes on")
    Do ..Row("a case's id", "Why does C-000042 wait on C-000041?", "goes on")
    Do ..Row("an incident's id", "What opened I-000007?", "goes on")
    Do ..Row("ids of a question, a page's question, a review and a census run", "Compare Q-000012, P-000003, PR-000001 and FC-000002", "goes on")
    Do ..Row("a telephone number with its country code", "Who answers +44 7700 900019?", "goes on")
    Do ..Row("a telephone number without one", "Who answers 01632 960018?", "goes on")
    Do ..Row("a date", "What failed on 28/12/2026, 28.12.2026 or 2026-12-28?", "goes on")
    Do ..Row("a date and a time", "What arrived on 2026-12-01 10:15?", "goes on")
    Do ..Row("a date, day first, and a time", "What arrived on 01-12-2026 08:30?", "goes on")
    Do ..Row("a time with its zone", "What arrived at 2026-12-28T10:30:00Z, or 2026-12-28T10:30:00.250+01:00?", "goes on")
    Do ..Row("a time as HL7 writes it", "What arrived at 20261228103000+0000, 202612281030 or on 20261228?", "goes on")
    Do ..Row("an IP address", "Is 192.168.10.12 the receiver?", "goes on")
    Do ..Row("a digest", "Is sha256:9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08 this plan's?", "goes on")
    Do ..Row("a token of the model's view", "What did MRN-T1 wait for?", "goes on")
}

/// Questions with the case's own number in them: each goes on without a word, before the case's first agent has read it and
/// after, and the model gets it without the number's digits. case is a case with no token yet.
Method OwnNumbers(ByRef questions, digits As %String, case As Shutter.Store.Case)
{
    For state = "before a token", "with its tokens" {
        If state = "with its tokens" {
            Do $$$AssertNotEquals(##class(Shutter.Store.CaseToken).Assign(case, "PID", case.PatientId), "", "the patient's number has its token")
            Do $$$AssertNotEquals(##class(Shutter.Store.CaseToken).Assign(case, "ENC", case.EncounterId), "", "and the visit's")
        }
        Set what = ""
        For {
            Set what = $ORDER(questions(what), 1, text)
            Quit:what=""
            Do ..Row(what _ ", " _ state, text, "goes on", case)
            Continue:state="before a token"
            Set sent = $ZSTRIP(##class(Shutter.Util.ModelView).Tokenise(case, text), "*E'N")
            Do $$$AssertNotTrue(sent [ digits, what _ ": the model gets the question without it")
        }
    }
}

/// The case's own patient and visit numbers, and a merge's prior ones, as whole tokens. In whatever way it is written, the
/// case's own is taken out before the question goes to the model, so it stops nothing; a prior one once it has a token.
Method TestTheCasesOwnNumbers()
{
    Set case = ..Asked()
    Set own("the patient's number as the case has it") = "Why was QK9107 not moved?"
    Set own("the patient's number in small letters") = "Why was qk9107 not moved?"
    Set own("the patient's number with a hyphen") = "Why was QK-9107 not moved?"
    Set own("the patient's number with a colon and a space") = "Why was qk: 9107 not moved?"
    Set own("the visit's number as the case has it") = "Why was VQ-9107 not moved?"
    Set own("the visit's number without its hyphen") = "Why was VQ9107 not moved?"
    Do ..OwnNumbers(.own, "9107", case)
    Do ..Row("the prior patient's number, before the case has a token for it", "Was it merged from QK9108?", "warned", case)
    Do ..Row("the prior visit's number with a space", "Was it merged from VQ 9108?", "warned", case)
    Do ..Row("the case's own number and a prior one", "Was QK9107 merged from QK9108?", "warned", case)
    Do ##class(Shutter.Store.CaseToken).Assign(case, "PID", "QK9108")
    Do ..Row("the prior patient's number, once the case has a token for it", "Was it merged from QK9108?", "goes on", case)
    Do ..Row("with a hyphen too", "Was it merged from QK-9108?", "goes on", case)
    Do ..Row("the number inside a longer one", "Why was QK91071 not moved, or XQK9107?", "goes on", case)
    Do ..Row("its digits alone", "Why were 9107 messages held?", "goes on", case)
    Do ..Row("no number", "Why was it not moved?", "goes on", case)
    Do ..Row("the same number with no case to compare with", "Why was QK9107 not moved?", "goes on")
}

/// A number that is digits only is found in groups too, and a number replaced doesn't hide another that isn't.
Method TestOwnNumbersOfDigits()
{
    Set case = ..Make(..#ASKED, "70010203", "9990000042")
    Set patient("the number as the case has it") = "Why was 70010203 not moved?"
    Set patient("the number in groups") = "Why was 7001 0203 not moved?"
    Set patient("the number with dots") = "Why was 70.01.02.03 not moved?"
    Do ..OwnNumbers(.patient, "70010203", case)
    Do ..Clear()
    Set case = ..Make(..#ASKED, "70010203", "9990000042")
    Set visit("an NHS number as the case has it") = "Why was 9990000042 not moved?"
    Set visit("the same with spaces") = "Why was 999 000 0042 not moved?"
    Do ..OwnNumbers(.visit, "9990000042", case)
    Do ..Row("the case's own and another's", "Is 70010203 the same person as 9990000050?", "warned", case)
}

/// A question can be the worst text for the case's number: at every two of its digits an escape that may as well be those two. The
/// answer comes in good time all the same.
Method TestTheWorstQuestionIsAnsweredInGoodTime()
{
    Set number = "", text = "Why was "
    For i = 1:1:20 { Set number = number _ "39", text = text _ "%39%39" }
    Set case = ..Make(..#ASKED, number _ "1", "VQ-9107"), start = $ZHOROLOG, said = ..Says(text _ " not moved?", case), took = $ZHOROLOG - start
    Do $$$AssertTrue(took < 1, "in " _ $FNUMBER(took, "", 3) _ " s: " _ said)
}

/// Another patient's number, or a visit's, by the letters in front and the count of digits the site's recent cases show.
Method TestNumbersOfThisSitesShape()
{
    Do ..Site()
    Do ..Row("another patient's number", "Why was ZQX7654321 not moved?", "warned")
    Do ..Row("in small letters with a space", "Why was zqx 7654321 not moved?", "warned")
    Do ..Row("two of them with a slash", "Are ZQX7654321/ZQX7654322 the same person?", "warned")
    Do ..Row("another visit's number", "Why was VZQ-765432 not moved?", "warned")
    Do ..Row("without its hyphen", "Why was VZQ765432 not moved?", "warned")
    Do ..Row("asked about a case", "Is ZQX7654321 the same person?", "warned", ..Asked())
    Do ..Row("one digit fewer", "Why was ZQX765432 not moved?", "goes on")
    Do ..Row("one digit more", "Why was ZQX76543210 not moved?", "goes on")
    Do ..Row("other letters in front", "Why was ZQY7654321 not moved?", "goes on")
    Do ..Row("no letters in front", "Why was 7654321 not moved?", "goes on")
    Do ..Row("letters behind", "Why was ZQX7654321A not moved?", "goes on")
}

/// A site whose numbers are digits alone, and one whose cases carry no patient's number: those teach the check nothing, the
/// visit's number of such a case included.
Method TestSitesOfOtherKinds()
{
    Do ..Make(..#SITE, "80001111", "")
    Do ..Row("digits alone, at a site whose numbers are", "Why was 80762543 not moved?", "warned")
    Do ..Row("the same behind a word", "patient:80762543", "warned")
    Do ..Row("a date of as many digits", "What failed on 20261228?", "goes on")
    Do ..Clear()
    Do ..Make(..#SITE, "", "VZQ-100001", , , "ZQX2000002")
    Do ..Row("a visit's shape that only a case with no patient shows", "Why was VZQ-765432 not moved?", "goes on")
    Do ..Row("an NHS number is found all the same", "Why was 9990000018 not moved?", "warned")
    Do $$$AssertEquals(..Logged(), 0, "and nothing went wrong on the way")
}

/// Only the last cases with a patient's number count, and no more than a fixed number of rows is read to find them.
Method TestOnlyRecentCasesAreRead()
{
    Do ..Site()
    Do ..Make("UT-QC-0003", "QQZ1000001", "")
    Do ..Make("UT-QC-0004", "", "")
    Set check = "Shutter.Util.QuestionCheck"
    Do $CLASSMETHOD(check, "Recent", .shapes, .ids)
    Do $$$AssertTrue($DATA(shapes("ZQX9999999")) && $DATA(shapes("QQZ9999999")) && $DATA(shapes("VZQ-999999")), "both cases show their shapes, with no number kept")
    Do $CLASSMETHOD(check, "Recent", .shapes, .ids, "", 1)
    Do $$$AssertTrue($DATA(shapes("QQZ9999999")) && '$DATA(shapes("ZQX9999999")), "the last case with a patient's number alone, when one is asked for")
    Do $CLASSMETHOD(check, "Recent", .shapes, .ids, "", 200, 1)
    Do $$$AssertEquals($DATA(shapes), 0, "one row read, a case with no patient: no shape")
    Do $$$AssertEquals($PARAMETER(check, "CASES") _ " of " _ $PARAMETER(check, "ROWS"), "200 of 2000", "the last 200 cases, among at most 2,000 rows")
}

/// A message's own id (its control id, header or session) is on the page and nobody's number, unless the feed uses the
/// patient's number for it.
Method TestAMessagesOwnIdIsLetThrough()
{
    Do ..Site("ZQX2000002")
    Do ..Row("a control id of a recent case with the shape of a patient's number", "Why was ZQX2000002 refused?", "goes on")
    Do ..Row("a control id and a patient's number", "Why was ZQX2000002 refused for ZQX7654321?", "warned")
    Do ..Clear()
    Do ..Site("ZQX1000001")
    Do ..Row("a control id that is the patient's number", "Why was ZQX1000001 refused?", "warned")
}

/// The sentence holds no digit, so it repeats no number.
Method TestTheWordsHoldNoNumber()
{
    Set sent = ##class(Shutter.Util.QuestionCheck).Warning("Is QK-9107 the same person as 9990000018?", ..Asked())
    Do $$$AssertTrue((sent '= "") && '$MATCH(sent, ".*\d.*"), "no digit in the words")
}

/// How many lines the check wrote to the event log during the test.
Method Logged() As %Integer
{
    Set last = ..LogBefore, n = 0
    &sql(SELECT COUNT(*) INTO :n FROM Ens_Util.Log WHERE ID > :last AND SourceClass = 'Shutter.Util.QuestionCheck')
    Quit n
}

/// A check that breaks lets the question go on, and leaves one warning that says where it broke and nothing of the question.
/// It is given an object that is no case, so reading the patient's number throws.
Method TestACheckThatBreaksLetsTheQuestionGoOn()
{
    Set broken = ##class(%Stream.TmpCharacter).%New()
    Do $$$AssertEquals(..Says("Why was 9990000018 admitted twice?", broken), "goes on", "the check throws: the question goes on")
    Do $$$AssertEquals(..Logged(), 1, "with one line in the log")
    Set last = ..LogBefore, (text, type) = ""
    &sql(SELECT Text, %EXTERNAL(Type) INTO :text, :type FROM Ens_Util.Log WHERE ID > :last AND SourceClass = 'Shutter.Util.QuestionCheck')
    Do $$$AssertEquals(type, "Warning", "a warning")
    Do $$$AssertTrue((text [ "PROPERTY DOES NOT EXIST") && (text [ "QuestionCheck"), "that says what broke and where")
    Do $$$AssertNotTrue((text [ "999") || (text [ "admitted"), "and nothing of the question")
    // An error can carry the value it stumbled on: its name and its place are logged, never its data.
    Set ex = ##class(%Exception.SystemException).%New("<ILLEGAL VALUE>", 21, "Warning+3^Shutter.Util.QuestionCheck.1", "9990000018 admitted")
    Set words = $CLASSMETHOD("Shutter.Util.QuestionCheck", "Failure", ex)
    Do $$$AssertTrue((words [ "<ILLEGAL VALUE>") && (words [ "Warning+3^Shutter.Util.QuestionCheck.1"), "a system error: its name and its place")
    Do $$$AssertNotTrue((words [ "999") || (words [ "admitted"), "without its data")
    Set ex = ##class(%Exception.General).%New("9990000018 admitted", 5001, "Warning+4^Shutter.Util.QuestionCheck.1", "9990000018 admitted")
    Set words = $CLASSMETHOD("Shutter.Util.QuestionCheck", "Failure", ex)
    Do $$$AssertTrue((words [ "5001") && (words [ "Warning+4^Shutter.Util.QuestionCheck.1"), "any other error: its number and its place")
    Do $$$AssertNotTrue((words [ "999") || (words [ "admitted"), "without its name, which a caller writes")
}

/// Everything a question could leave behind: its rows, runs, remembered replies and the two counters.
ClassMethod Kept() As %String
{
    Set out = $GET(^Shutter.Counter("question")) _ "|" _ $GET(^Shutter.Counter("pagequestion"))
    For table = "CaseQuestion", "PageQuestion", "AgentRun", "Idempotency" {
        Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS N FROM Shutter_Store." _ table), out = out _ "|" _ $SELECT(rs.%Next(): rs.%Get("N"), 1: "?")
    }
    Quit out
}

/// Both routes ask before anything else: 409 patient_number_seen, whatever the evidence and the budget would say, and nothing
/// stored, run or spent. The same body with sendAsTyped true goes on to what stopped the question before: here the model's
/// provider refuses the key, so no model is called on any edition.
Method TestBothRoutesAskFirst()
{
    Set guard = "Shutter.Test.ScenarioGuard", case = ..Asked(), number = "999 000 0018"
    Set held = $DATA(^Shutter.Config("provider", "authFailedAt"), was)
    Set ^Shutter.Config("provider", "authFailedAt") = ##class(Shutter.Util.Time).NowUTC()
    Set before = ..Kept()
    Try {
        Set body = {"tier": "explain", "question": ("Why was " _ number _ " admitted twice?")}
        Set status = $CLASSMETHOD(guard, "Call", "CaseQuestionAsk", .body, case.CaseId)
        Do $$$AssertEquals(+status _ " " _ body.error, "409 patient_number_seen", "about a case: asked first, though it has no evidence yet")
        Do $$$AssertNotTrue($TRANSLATE(body.%ToJSON(), " ") [ $TRANSLATE(number, " "), "the reply doesn't repeat the number")
        Set body = {"page": "cases", "question": ("Why was " _ number _ " admitted twice?"), "context": {}}
        Set status = $CLASSMETHOD(guard, "Call", "PageQuestionAsk", .body)
        Do $$$AssertEquals(+status _ " " _ body.error, "409 patient_number_seen", "about a page: asked before the budget")
        Do $$$AssertNotTrue($TRANSLATE(body.%ToJSON(), " ") [ $TRANSLATE(number, " "), "the reply doesn't repeat the number")
        Set body = {"page": "cases", "question": ("Why was " _ number _ " admitted twice?"), "context": {}, "sendAsTyped": "true"}
        Do $CLASSMETHOD(guard, "Call", "PageQuestionAsk", .body)
        Do $$$AssertEquals(body.error, "patient_number_seen", "the word true is no yes")

        Set body = {"tier": "explain", "question": ("Why was " _ number _ " admitted twice?"), "sendAsTyped": true}
        Set status = $CLASSMETHOD(guard, "Call", "CaseQuestionAsk", .body, case.CaseId)
        Do $$$AssertEquals(+status _ " " _ body.error, "409 no_evidence", "about a case, sent as typed: on to the evidence")
        Set snapshot = ##class(Shutter.Store.Snapshot).Begin(case)
        Do $$$AssertStatusOK(snapshot.%Save(), "a snapshot")
        Do $$$AssertStatusOK(case.SetSnapshot(snapshot), "is the case's")
        Set body = {"tier": "explain", "question": ("Why was " _ number _ " admitted twice?"), "sendAsTyped": true}
        Set status = $CLASSMETHOD(guard, "Call", "CaseQuestionAsk", .body, case.CaseId)
        Do $$$AssertEquals(+status _ " " _ body.error, "409 live_unavailable", "and with evidence, on to whether a model may be asked")
        Set body = {"page": "cases", "question": ("Why was " _ number _ " admitted twice?"), "context": {}, "sendAsTyped": true}
        Set status = $CLASSMETHOD(guard, "Call", "PageQuestionAsk", .body)
        Do $$$AssertEquals(+status _ " " _ body.error, "409 live_unavailable", "about a page, sent as typed: on to the same")
        Set body = {"page": "cases", "question": "Why did it fail?", "context": {}}
        Set status = $CLASSMETHOD(guard, "Call", "PageQuestionAsk", .body)
        Do $$$AssertEquals(+status _ " " _ body.error, "409 live_unavailable", "a question with no number isn't asked about")
    } Catch ex {
        Do $$$AssertTrue(0, "no error: " _ ex.Name _ " at " _ ex.Location)
    }
    If held { Set ^Shutter.Config("provider", "authFailedAt") = was } Else { Kill ^Shutter.Config("provider", "authFailedAt") }
    Do $$$AssertEquals(..Kept(), before, "no question's row, no run, no remembered reply, and no number drawn")
}

}
