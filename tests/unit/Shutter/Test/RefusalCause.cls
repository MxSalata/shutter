/// One group for each cause of a receiver's refusals (Shutter.Util.RefusalCause; CONTRACTS 21.5): the match of a refusal against the site's
/// rules, which cases are grouped and when, and what the card says. tests/e2e/groups_check.py plays the same on a real production.
Class Shutter.Test.RefusalCause Extends Shutter.Test.RefusedKit
{

/// A reply of the receiver's, read by field. text is its segments after MSH, each on its own line.
ClassMethod Reply(text As %String) As %DynamicObject
{
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|LAB|HOSP|OCS|HOSP|20261105000000||ACK|K1|P|2.5.1" _ $CHAR(13) _ $REPLACE(text, $CHAR(10), $CHAR(13)) _ $CHAR(13))
    Quit ##class(Shutter.Util.ReplyWords).FromReply(msg)
}

ClassMethod Err(code As %String = "", err7 As %String = "", err8 As %String = "") As %String
{
    Quit $CHAR(10) _ "ERR||OBR^1|" _ code _ "|E|||" _ err7 _ "|" _ err8
}

/// The id of the rule that fits, "" for none.
Method Fit(text As %String, rules As %DynamicArray = "", duplicates As %DynamicObject = "") As %String
{
    Set rule = $CLASSMETHOD(..#CAUSES, "Match", $SELECT($ISOBJECT(text): text, 1: ..Reply(text)), $SELECT($ISOBJECT(rules): rules, 1: ..Table()), duplicates)
    Quit $SELECT($ISOBJECT(rule): rule.%Get("id"), 1: "")
}

ClassMethod Table() As %DynamicArray
{
    Set rules = [
        {"id": "code", "cause": "unknown_code", "code": "103"},
        {"id": "code-again", "cause": "other", "code": "103"},
        {"id": "phrase", "cause": "patient_not_found", "code": "", "phrase": "Patient not found"},
        {"id": "both", "cause": "demographics_mismatch", "code": "204", "phrase": "Details differ"},
        {"id": "plain", "cause": "other", "phrase": "Bad .*(value)"}
    ]
    // Words of other languages, as a site would write them.
    Do rules.%Push({"id": "accent", "cause": "other", "phrase": ("Patient inconnu " _ $CHAR(224) _ " l'h" _ $CHAR(244) _ "pital")})
    Do rules.%Push({"id": "cyrillic", "cause": "other", "phrase": ("" _ $CHAR(1055, 1072, 1094, 1080, 1077, 1085, 1090) _ " " _ $CHAR(1085, 1077) _ " " _ $CHAR(1085, 1072, 1081, 1076, 1077, 1085))})
    Quit rules
}

/// The table of design 5.7: a code alone, a phrase alone, both, two that fit, the fields a phrase is tried in, and what is no match.
Method TestMatch()
{
    Set ae = "MSA|AE|T1", long = $TRANSLATE($JUSTIFY("", 10000), " ", "x")
    Set patient = $CHAR(1055, 1072, 1094, 1080, 1077, 1085, 1090) _ " " _ $CHAR(1085, 1077) _ " " _ $CHAR(1085, 1072, 1081, 1076, 1077, 1085)
    Set rows = $LISTBUILD(
        $LISTBUILD("a code alone, and the first of two rules that fit", "code", ae _ ..Err("103^Table value not found^HL70357")),
        $LISTBUILD("a code with spaces round it", "code", ae _ ..Err(" 103 ^Table value not found")),
        $LISTBUILD("the second ERR's code", "code", ae _ ..Err("207^Internal error") _ ..Err("103^Table value not found")),
        $LISTBUILD("the code of an ERR-1, as versions before 2.5 have it", "code", ae _ $CHAR(10) _ "ERR|PID^1^11^103&Table value not found&HL70357"),
        $LISTBUILD("another code there", "", ae _ $CHAR(10) _ "ERR|PID^1^11^1031&Something else&HL70357"),
        $LISTBUILD("a code that only begins alike", "", ae _ ..Err("1031^Something else")),
        $LISTBUILD("a code inside another", "", ae _ ..Err("9103")),
        $LISTBUILD("a code in the words is no code", "", ae _ "|103"),
        $LISTBUILD("a phrase alone, in MSA-3", "phrase", ae _ "|Patient not found"),
        $LISTBUILD("MSA-3 starting with it", "phrase", ae _ "|  Patient not found: T1, ward 4"),
        $LISTBUILD("in ERR-7", "phrase", ae _ "|Refused" _ ..Err("", "Patient not found in the index")),
        $LISTBUILD("in ERR-8", "phrase", ae _ ..Err("100", "", "Patient not found")),
        $LISTBUILD("in the second ERR's ERR-8", "phrase", ae _ ..Err("100") _ ..Err("100", "x", "Patient not found")),
        $LISTBUILD("a phrase that ends inside a word", "", ae _ "|Patient not foundry"),
        $LISTBUILD("a phrase in the middle", "", ae _ "|The answer is: Patient not found"),
        $LISTBUILD("other letters", "", ae _ "|PATIENT NOT FOUND"),
        $LISTBUILD("both given, both fit", "both", ae _ ..Err("204", "", "Details differ")),
        $LISTBUILD("both given, the code alone", "", ae _ ..Err("204")),
        $LISTBUILD("both given, the phrase alone", "", ae _ "|Details differ"),
        $LISTBUILD("both given, from two fields", "both", ae _ "|Details differ, see the record" _ ..Err("204")),
        $LISTBUILD("a phrase is never a pattern", "", ae _ "|Bad value"),
        $LISTBUILD("but is compared as it stands", "plain", ae _ "|Bad .*(value)"),
        $LISTBUILD("words with accents", "accent", ae _ "|Patient inconnu " _ $CHAR(224) _ " l'h" _ $CHAR(244) _ "pital."),
        $LISTBUILD("10,000 characters after it", "phrase", ae _ "|Patient not found " _ long),
        $LISTBUILD("10,000 characters before it", "", ae _ "|" _ long _ " Patient not found"),
        $LISTBUILD("10,000 characters in ERR-7, the code beside them", "code", ae _ ..Err("103", long)),
        $LISTBUILD("AR", "code", "MSA|AR|T1" _ ..Err("103")),
        $LISTBUILD("CE and CR refuse too", "code", "MSA|CR|T1" _ ..Err("103")),
        $LISTBUILD("AA refuses nothing", "", "MSA|AA|T1" _ ..Err("103")),
        $LISTBUILD("CA refuses nothing", "", "MSA|CA|T1|Patient not found"),
        $LISTBUILD("no MSA", "", "NTE|1||Patient not found"),
        $LISTBUILD("an MSA with nothing beside its code", "", ae))
    For i = 1:1:$LISTLENGTH(rows) { Set r = $LIST(rows, i) Do $$$AssertEquals(..Fit($LIST(r, 3)), $LIST(r, 2), $LIST(r, 1)) }
    // Another alphabet, as the engine's log has it.
    For row = "cyrillic|" _ patient _ ", T1", "|" _ patient _ $CHAR(1072), "cyrillic| ERR|||100^x|E|||" _ patient, "|x" _ patient {
        Do $$$AssertEquals(..Fit(##class(Shutter.Util.ReplyWords).FromLog("NACK MSA|AE|T1|" _ $PIECE(row, "|", 2, *))), $PIECE(row, "|"), "another alphabet: " _ row)
    }
    Do $$$AssertEquals(..Fit(ae _ ..Err("103"), []), "", "no rule, no cause")
    Do $$$AssertEquals($CLASSMETHOD(..#CAUSES, "Match", "", ..Table()), "", "no reply, no cause")
}

/// What the site declared for a resend is tried first and gives duplicate, by the same words as the resend itself: a code or a phrase,
/// and the phrase in MSA-3 alone. A receiver declared otherwise refuses nothing as a duplicate.
Method TestDuplicatesFirst()
{
    Set d = {"behaviour": "refuses", "phrase": "ALREADY HELD", "code": "205"}, rules = [{"id": "held", "cause": "other", "phrase": "ALREADY HELD"}]
    Set rule = $CLASSMETHOD(..#CAUSES, "Match", ..Reply("MSA|AE|T1|ALREADY HELD, entered by hand"), rules, d)
    Do $$$AssertEquals($SELECT($ISOBJECT(rule): rule.%Get("cause"), 1: "none"), "duplicate", "before the site's rules")
    Do $$$AssertNotTrue($ISOBJECT(rule) && $MATCH(rule.%Get("id"), "[A-Za-z0-9-]{1,64}"), "under an id no rule of the site's can have")
    Set rule = $CLASSMETHOD(..#CAUSES, "Match", ..Reply("MSA|AE|T1" _ ..Err("205")), rules, d)
    Do $$$AssertEquals($SELECT($ISOBJECT(rule): rule.%Get("cause"), 1: "none"), "duplicate", "its code alone is enough")
    Do $$$AssertEquals(..Fit("MSA|AE|T1|Refused" _ ..Err("", "ALREADY HELD"), rules, d), "held", "ERR-7 is the rules' field, not the resend's")
    For behaviour = "unknown", "files_twice" {
        Do $$$AssertEquals(..Fit("MSA|AE|T1|ALREADY HELD", rules, {"behaviour": (behaviour), "phrase": "ALREADY HELD"}), "held", "a receiver declared " _ behaviour)
    }
}

/// Design 5.2: the mark starts at the newest case when the switch goes on, so what is open already is never grouped; each refusal after
/// it is, once.
Method TestFromTheSwitchOn()
{
    Set before = ..Refused("OLD", "MSA|AE|OLD| ERR|||103^x", 0)
    Do ..Poll(60, , 1)
    Do $$$AssertEquals(..Members(..Group("lab-code")), "no group", "a case from before the switch opens nothing")
    Set after = ..Refused("NEW", "MSA|AE|NEW| ERR|||103^x", 70)
    Do ..Poll(100), ..Poll(110)
    Set g = ..Group("lab-code")
    If '$$$AssertEquals(..Members(g), after.CaseId _ "|103", "the one after it, once in two polls") Quit
    Do $$$AssertEquals(g.Cause _ "|" _ g.Label _ "|" _ g.CallLine _ "|" _ g.Runbook, "unknown_code|Test code not in the lab's table|Lab systems|Ring the lab first", "the rule's cause, label and call, the receiver's runbook")
    Set m = ..MemberOf(after)
    Do $$$AssertEquals(g.Namespace _ "|" _ g.Item _ "|" _ m.Namespace _ "|" _ m.HeaderId _ "|" _ m.ControlId, $NAMESPACE _ "|" _ ..Item() _ "|" _ $NAMESPACE _ "|" _ after.OriginHeaderId _ "|NEW", "the delivery's item and header")
    // The switch goes off and on again: what was refused meanwhile stays out.
    Set between = ..Refused("BETWEEN", "MSA|AE|BETWEEN| ERR|||103^x", 120)
    Do ..Poll(200, , 1)
    Do $$$AssertEquals(..Members(g), after.CaseId _ "|103", "refused while the switch was off")
    // Nothing of an earlier time is left when no receiver has it on.
    Do ..Poll(210, {"receivers": []})
    Do $$$AssertNotTrue($DATA(^Shutter.Group("mark", "causes")), "the marks go with the switch")
}

/// A receiver switched on later than another takes up at its own time, even while the walk is behind.
Method TestReceiverSwitchedOnLater()
{
    Set early = ..Refused("EARLY", "MSA|AE|EARLY| ERR|||103^x", 0), other = {"receivers": [(..Entry({"name": (..Receiver _ " other")}))]}
    Do ..Poll(60, other, 1)
    Set meanwhile = ..Refused("MEANWHILE", "MSA|AE|MEANWHILE| ERR|||103^x", 61)
    // Both on now, before the walk reached the case.
    Set both = {"receivers": [(..Entry({"name": (..Receiver _ " other")})), (..Entry())]}
    Do ..Poll(100, both)
    Do $$$AssertEquals(..Members(..Group("lab-code")), "no group", "refused before its own switch")
    Set after = ..Refused("AFTER", "MSA|AE|AFTER| ERR|||103^x", 110)
    Do ..Poll(150, both)
    Do $$$AssertEquals(..Members(..Group("lab-code")), after.CaseId _ "|103", "refused after it")
}

/// Which cases count: those refused, by their outcome, whatever Shutter calls the failure. An order's refusal reads unmappable, an
/// admission's rejected. One that was not delivered, or not answered, is no refusal.
Method TestWhichCases()
{
    Do ..Poll(0, , 1)
    Set order = ..Refused("ORDER", "MSA|AE|ORDER| ERR|||103^x", 1)
    Set adt = ..Refused("ADT", "MSA|AE|ADT| ERR|||103^x", 2, {"FailureKind": "rejected", "FailureText": "refused"})
    Set lost = ..Refused("LOST", "MSA|AE|LOST| ERR|||103^x", 3, {"FailureOutcome": "error"})
    Set silent = ..Refused("SILENT", "MSA|AE|SILENT| ERR|||103^x", 4, {"FailureOutcome": "uncertain"})
    Set elsewhere = ..Refused("ELSEWHERE", "MSA|AE|ELSEWHERE| ERR|||103^x", 5, {"Receiver": (..Receiver _ " off")})
    Do ..Poll(60)
    Do $$$AssertEquals(..Members(..Group("lab-code")), order.CaseId _ "|103," _ adt.CaseId _ "|103", "an order and an admission, no other")
}

/// A case is saved a moment before its outcome is. The walk waits for it, and goes by a case whose clock is wrong.
Method TestCaseStillBeingWritten()
{
    Do ..Poll(0, , 1)
    Set c = ..Refused("SLOW", "MSA|AE|SLOW| ERR|||103^x", 30, {"FailureOutcome": ""})
    Do ..Poll(32)
    Set c.FailureOutcome = "rejected"
    Do c.%Save()
    Do ..Poll(42)
    Do $$$AssertEquals(..Members(..Group("lab-code")), c.CaseId _ "|103", "grouped once its outcome was there")
    Set ahead = ..Refused("AHEAD", "MSA|AE|AHEAD| ERR|||103^x", 7200), next = ..Refused("NEXT", "MSA|AE|NEXT| ERR|||103^x", 50)
    Do ..Poll(60)
    Do $$$AssertEquals($LENGTH(..Members(..Group("lab-code")), ","), 3, "a clock set back holds up nothing")
    // One whose workflow is held up for longer than the walk waits: it is looked at again, and no other waits for it.
    Set held = ..Refused("HELD", "MSA|AE|HELD| ERR|||103^x", 100, {"State": "detected", "FailureOutcome": ""}), other = ..Refused("OTHER", "MSA|AE|OTHER| ERR|||103^x", 101)
    Do ..Poll(120)
    Do $$$AssertEquals($LENGTH(..Members(..Group("lab-code")), ","), 4, "the one behind it is grouped")
    Set held.FailureOutcome = "rejected", held.State = "collecting"
    Do held.%Save(), ..Poll(130)
    Do $$$AssertTrue(..Members(..Group("lab-code")) [ (held.CaseId _ "|103"), "and so is it, once its outcome was there")
}

/// Design 5.2: a refusal no rule fits goes to one group of the receiver, with its codes counted; a refusal that names no code is counted too.
Method TestNotRecognised()
{
    Do ..Poll(0, , 1)
    For i = 1:1:3 { Do ..Refused("U" _ i, "MSA|AE|U" _ i _ "| ERR|||207^Internal error", i) }
    Do ..Refused("U4", "MSA|AE|U4| ERR|PID^1^5^101&Required field missing&HL70357", 4), ..Refused("U5", "MSA|AE|U5|Not today", 5)
    Do ..Poll(60)
    Set g = ..Group("")
    If '$$$AssertTrue($ISOBJECT(g), "one group for them all") Quit
    Do $$$AssertEquals(g.OpenCount _ "|" _ g.Cause _ "|" _ g.Label _ "|" _ g.CallLine, "5|||Lab duty desk", "with no cause, and the receiver's own call")
    Do $$$AssertEquals(##class(Shutter.Store.Group).CodesOf(g.%Id()).%ToJSON(), "[{""code"":""207"",""count"":3},{""code"":null,""count"":1},{""code"":""101"",""count"":1}]", "its codes")
    Do $$$AssertTrue(..CardOf(g) [ (..Receiver _ " refused 5 messages, and no rule of the site's names the cause."), ..CardOf(g))
}

/// A refusal on a feed of its own is read from the answer itself, once the index has it. One that waits holds up no other, and after two
/// minutes it goes to the group with no cause.
Method TestRefusedOnAFeed()
{
    Set profile = ..Profile({"app_ack": {"mode": "measure", "feed": "UT Answers"}})
    Do ..Poll(0, profile, 1)
    Set over = {"FailureReasonCode": "ack_AE", "FailureText": "The receiver's acknowledgement feed answered AE to the message F1"}
    Set feed = ..NewCase(..Delivery(..Body("ORM^O01^ORM_O01", "F1"), 9, 1), "F1", 1, over), never = ..NewCase(..Delivery(..Body("ORM^O01^ORM_O01", "F2"), 9, 2), "F2", 2, over)
    Set direct = ..Refused("D1", "MSA|AE|D1| ERR|||103^x", 3)
    Do ..Poll(60, profile)
    Do $$$AssertEquals(..Members(..Group("lab-code")), direct.CaseId _ "|103", "the one behind it is grouped, though the first two wait")
    Do ..AnswerTo(feed, "MSA|AE|F1" _ $CHAR(13) _ "ERR||OBR^1|103^Table value not found^HL70357|E")
    Do ..Poll(70, profile)
    Do $$$AssertEquals(..Members(..Group("lab-code")), direct.CaseId _ "|103," _ feed.CaseId _ "|103", "its answer names the code")
    Do $$$AssertEquals(..Members(..Group("")), "no group", "the last one still waits")
    Do ..Poll(200, profile)
    Do $$$AssertEquals(..Members(..Group("")), never.CaseId _ "|", "after two minutes it goes to the group with no cause")
    Do $$$AssertTrue(..CardOf(..Group(""), 200, profile) [ "had not read", "and the card says why: " _ ..CardOf(..Group(""), 200, profile))
    // With the feed not read at all there is nothing to wait for.
    Set off = ..NewCase(..Delivery(..Body("ORM^O01^ORM_O01", "F3"), 9, 210), "F3", 210, over)
    Do ..Poll(240)
    Do $$$AssertEquals(..Members(..Group("")), never.CaseId _ "|," _ off.CaseId _ "|", "at once when the site does not have the feed read")
    Do $$$AssertTrue(..CardOf(..Group(""), 240) [ "app_ack", "and the card says what would change it: " _ ..CardOf(..Group(""), 240))
}

/// The answer to a case's message, as the index keeps it.
Method AnswerTo(c As Shutter.Store.Case, segments As %String, second As %Numeric = 5)
{
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|LAB|HOSP|OCS|HOSP|20261105000000||ACK|K1|P|2.5.1" _ $CHAR(13) _ segments _ $CHAR(13))
    Do msg.%Save()
    Set i%Made("EnsLib.HL7.Message", msg.%Id()) = ""
    Set s = ##class(Shutter.Store.SentMessage).%New()
    Set s.Receiver = ..Receiver, s.Namespace = $NAMESPACE, s.HeaderId = c.OriginHeaderId, s.ControlId = c.SourceMessageId, s.State = "refused"
    Set s.AnswerHeaderId = ..Delivery(msg.%Id(), 9, second, "UT Answers"), s.AnsweredAt = ..At(second)
    Do s.%Save()
}

/// A refusal whose words are only in what the case was told is read there.
Method TestWordsFromTheCase()
{
    Do ..Poll(0, , 1)
    Set header = ..Delivery(..Body("ORM^O01^ORM_O01", "W1"), 8, 1)
    Set c = ..NewCase(header, "W1", 1, {"FailureText": "Alert from the lab: NACK MSA|AE|W1|Patient not found"})
    Do ..Poll(60)
    Do $$$AssertEquals(..Members(..Group("no-patient")), c.CaseId _ "|", "the failure's own text")
}

/// A case whose delivery can't be told is tried for two minutes and then left alone: a record under another header would protect nothing.
/// The Doctor counts it.
Method TestDeliveryNotFound()
{
    Do ..Poll(0, , 1)
    Set lost = ..NewCase("999999999", "N1", 1, {"FailureText": "NACK MSA|AE|N1| ERR|||103^x"}), next = ..Refused("N2", "MSA|AE|N2| ERR|||103^x", 2)
    Do ..Poll(60), ..Poll(200)
    Do $$$AssertEquals(..Members(..Group("lab-code")), next.CaseId _ "|103", "only the one whose delivery is known")
    Set doctor = $CLASSMETHOD(..#CAUSES, "Doctor", ..Profile())
    Do $$$AssertTrue(doctor.%ToJSON() [ """not_placed"":1", "counted: " _ doctor.%ToJSON())
}

/// The delivery of a case that was given up is looked for again every minute while the case is open: the engine's namespace may be back.
Method TestDeliveryFoundLater()
{
    Do ..Poll(0, , 1)
    Set header = ..Delivery(..Body("ORM^O01^ORM_O01", "L1"), 8, 1)
    Do ..LogRow(header, "MSA|AE|L1| ERR|||103^x")
    Set late = ..NewCase("999999999", "L1", 1), never = ..NewCase("999999998", "L2", 2)
    Do ..Poll(60), ..Poll(200), ..Poll(270)
    Do $$$AssertEquals(..NotPlaced() _ "|" _ ..Members(..Group("lab-code")) _ "|" _ ..Members(..Group("")), "2|no group|no group", "neither is in a group, and both are counted")
    Set late.OriginHeaderId = header
    Do late.%Save(), ..Poll(331)
    Do $$$AssertEquals(..Members(..Group("lab-code")) _ "|" _ ..NotPlaced(), late.CaseId _ "|103|1", "the one that is found joins its group")
    Set never.State = "resolved"
    Do never.%Save(), ..Poll(400)
    Do $$$AssertEquals(..NotPlaced(), 0, "and one whose case is closed is counted no more")
    // 1.6.1 kept a number where the cases stand now.
    Set ^Shutter.Group("mark", "causes", "unplaced", ..Receiver) = 7
    Do ..Poll(410)
    Do $$$AssertEquals(..NotPlaced(), 0, "an old number says nothing")
}

/// How many refusals the Doctor says are in no group since their delivery wasn't found.
Method NotPlaced() As %Integer
{
    Quit $CLASSMETHOD(..#CAUSES, "Doctor", ..Profile()).receivers.%Get(0)."not_placed"
}

/// A case opened for another failure joins its group once the receiver refuses the message: the same header sent again, or a copy of it.
Method TestRefusedLater()
{
    Set old = ..Unanswered("R0", -600)
    Do ..Poll(0, , 1)
    Set same = ..Unanswered("R1", 1), copy = ..Unanswered("R2", 2), other = ..Unanswered("R3", 3, {"Event": "T02", "PatientId": ""})
    Do ..Poll(60)
    Do $$$AssertEquals(..Members(..Group("lab-code")), "no group", "no answer is no refusal")
    Do ..LogRow(same.OriginHeaderId, "MSA|AE|R1| ERR|||103^x", 100), ..LogRow(..Again(copy.OriginHeaderId, 5, 101), "MSA|AR|R2| ERR|||103^x", 101)
    Do ..LogRow(other.OriginHeaderId, "MSA|AE|R3| ERR|||207^x", 102), ..LogRow(old.OriginHeaderId, "MSA|AE|R0| ERR|||103^x", 103)
    Do ..Poll(110)
    Do $$$AssertEquals(..Members(..Group("lab-code")), "no group", "it looks once a minute")
    Do ..Poll(121)
    Do $$$AssertEquals(..Members(..Group("lab-code")), copy.CaseId _ "|103," _ same.CaseId _ "|103," _ old.CaseId _ "|103", "each is there, the one from before the switch too: it was refused after it")
    Do $$$AssertEquals(..Members(..Group("")), other.CaseId _ "|207", "and a document that no rule names, with its code")
    Set m = ..MemberOf(copy)
    Do $$$AssertEquals(m.HeaderId _ "|" _ m.At, copy.OriginHeaderId _ "|" _ $EXTRACT(..At(101), 1, 19) _ "Z", "by the delivery's own header, at the time of the refusal")
    // Once: not after a person has closed the group either.
    Set g = ..Group("lab-code")
    Do ##class(Shutter.Store.Group).Close(g.%Id(), g.Version, "table mended", "A. Smith"), ..Poll(190), ..Poll(260)
    Do $$$AssertEquals(..Members(..Group("lab-code")), "no group", "and it is not put in a second one")
}

/// Where the last word on a message is no refusal, or can't be known, its case stays out.
Method TestNotRefusedLater()
{
    Do ..Unanswered("N0", -600), ..LogRow(..Unanswered("N1", -600).OriginHeaderId, "MSA|AE|N1| ERR|||103^x", -500), ..Poll(0, , 1)
    For i = 2:1:7 { Set c(i) = ..Unanswered("N" _ i, i), h = c(i).OriginHeaderId Do ..LogRow(h, "MSA|AE|N" _ i _ "| ERR|||103^x", 20) }
    Do ..Again(c(2).OriginHeaderId, 9, 30), ..Again(c(3).OriginHeaderId, 1, 30), ..Status(c(4).OriginHeaderId, 9), ..Status(c(5).OriginHeaderId, 1)
    Do ..LogRow(c(6).OriginHeaderId, "", 31, "ERROR <Ens>ErrFailureTimeout: FailureTimeout of 15 seconds exceeded")
    Set c(7).State = "resolved"
    Do c(7).%Save(), ..Poll(60), ..Poll(121)
    Do $$$AssertEquals(..Members(..Group("lab-code")), "no group", "refused before the switch; a copy was taken; a copy waits; taken itself; sent again now; no answer since; its case is closed")
    Do ..Status(c(5).OriginHeaderId, 8), ..Poll(182)
    Do $$$AssertEquals(..Members(..Group("lab-code")), c(5).CaseId _ "|103", "the one that was sent again, once the engine has ended it")
}

/// On a feed of its own the answer refuses what the engine has completed. Such a message whose delivery had failed before has the case of
/// that failure.
Method TestRefusedLaterOnAFeed()
{
    Set profile = ..Profile({"app_ack": {"mode": "measure", "feed": "UT Answers"}})
    Do ..Poll(0, profile, 1)
    Set c = ..Unanswered("F1", 1), silent = ..Unanswered("F2", 2)
    Do ..Status(c.OriginHeaderId, 9), ..Status(silent.OriginHeaderId, 9), ..Poll(60, profile)
    Do $$$AssertEquals(..Members(..Group("lab-code")), "no group", "not answered yet")
    Do ..AnswerTo(c, "MSA|AE|F1" _ $CHAR(13) _ "ERR||OBR^1|103^Table value not found^HL70357|E", 100), ..Poll(121, profile)
    Do $$$AssertEquals(..Members(..Group("lab-code")), c.CaseId _ "|103", "its answer names the code")
    // The refusal can have a case of its own beside that of the failure: the message has one place, and none again once its group is closed.
    Set first = ..Unanswered("F3", 130), second = ..NewCase(first.OriginHeaderId, "F3", 131, {"FailureReasonCode": "ack_AE", "FailureText": "The receiver's acknowledgement feed answered AE to the message F3"})
    Do ..Status(first.OriginHeaderId, 9), ..AnswerTo(first, "MSA|AE|F3" _ $CHAR(13) _ "ERR||OBR^1|103^Table value not found^HL70357|E", 131), ..Poll(140, profile), ..Poll(190, profile)
    Do $$$AssertEquals(..Members(..Group("lab-code")), c.CaseId _ "|103," _ second.CaseId _ "|103", "the message is there once, by the case of its refusal")
    Set g = ..Group("lab-code")
    Do ##class(Shutter.Store.Group).Close(g.%Id(), g.Version, "table mended", "A. Smith"), ..Poll(260, profile), ..Poll(330, profile)
    Do $$$AssertEquals(..Members(..Group("lab-code")), "no group", "and the case of the failure puts it in no second group")
}

/// A case whose outcome is put right after the walk has passed it: the site's own report of the failure replaces the alert's words.
Method TestOutcomePutRight()
{
    Do ..Poll(0, , 1)
    Set c = ..Refused("T1", "MSA|AE|T1| ERR|||103^x", 1, {"FailureOutcome": "error"})
    Do ..Poll(60)
    Set c.FailureOutcome = "rejected"
    Do c.%Save(), ..Poll(121), ..Poll(131)
    Do $$$AssertEquals(..Members(..Group("lab-code")), c.CaseId _ "|103", "it has its place")
}

/// A great many open cases are gone over in turn, so many a poll, and a round that is over waits for the next minute.
Method TestManyOpenCases()
{
    Do ..Poll(0, , 1)
    For i = 1:1:120 { Set c = ..Unanswered("G" _ i, 1) Do ..LogRow(c.OriginHeaderId, "MSA|AE|G" _ i _ "| ERR|||103^x", 2) }
    For second = 60, 70, 80, 90 {
        Do ..Poll(second)
        Set g = ..Group("lab-code")
        If $ISOBJECT(g) Do g.%Reload()
        Set seen = $GET(seen) _ $SELECT($ISOBJECT(g): +g.OpenCount, 1: 0) _ " "
    }
    Do $$$AssertEquals(seen, "50 100 120 120 ", "fifty a poll, the newest first")
}

/// Design 5.2: after a close the next refusal with the cause opens a new group, which names the closed one.
Method TestAfterAClose()
{
    Do ..Poll(0, , 1)
    Do ..Refused("A1", "MSA|AE|A1| ERR|||103^x", 1), ..Poll(60)
    Set g = ..Group("lab-code")
    If '$$$AssertTrue($ISOBJECT(g), "a group") Quit
    Do ##class(Shutter.Store.Group).Close(g.%Id(), g.Version, "table fixed", "A. Smith", .moved)
    Set c = ..Refused("A2", "MSA|AE|A2| ERR|||103^x", 70)
    Do ..Poll(120)
    Set again = ..Group("lab-code")
    Do $$$AssertEquals(..Members(again), c.CaseId _ "|103", "a new group with the new refusal alone")
    Set previous = $SELECT($ISOBJECT(again): ##class(Shutter.API.Groups).One(again).%Get("previous"), 1: "")
    Do $$$AssertEquals($SELECT($ISOBJECT(previous): previous.closedBy _ "|" _ previous.reason, 1: "none"), "A. Smith|table fixed", "that names the closed one")
    // It counts from the close, so since when the switch is on would say something else. Turned off and on again later, that is what it counts from.
    Set g.ClosedAt = ..At(65)
    Do $$$AssertStatusOK(g.%Save(), "closed at 08:01:05 by the test's clock")
    Do $$$AssertNotTrue(..CardOf(again, 125) [ "since", ..CardOf(again, 125))
    Do ..Poll(130, , 1)
    Do $$$AssertTrue(..CardOf(again, 140) [ "since 08:02", "off and on again at 08:02:10: " _ ..CardOf(again, 140))
}

/// A write to the groups that takes too long is an error of this poll, and the case is there for the next.
Method TestLockedOut()
{
    Do ..Poll(0, , 1)
    Set c = ..Refused("B1", "MSA|AE|B1| ERR|||103^x", 1)
    Kill ^Shutter.Test("held", $JOB)
    Job ..Hold($JOB)
    For i = 1:1:100 { Quit:$GET(^Shutter.Test("held", $JOB))  Hang .1 }
    Set sc = $CLASSMETHOD(..#CAUSES, "Poll", ..Profile(), ..At(60), 0)
    Do $$$AssertStatusNotOK(sc, "the poll says so")
    Kill ^Shutter.Test("held", $JOB)
    For i = 1:1:100 { Lock +^Shutter.Group("write"):1 Quit:$TEST }
    Lock -^Shutter.Group("write")
    Do ..Poll(70)
    Do $$$AssertEquals(..Members(..Group("lab-code")), c.CaseId _ "|103", "nothing was passed by")
}

/// Holds the groups' lock until its caller is done with it, thirty seconds at most.
ClassMethod Hold(caller As %String)
{
    Lock +^Shutter.Group("write"):10
    Set ^Shutter.Test("held", caller) = 1
    For i = 1:1:300 { Quit:'$DATA(^Shutter.Test("held", caller))  Hang .1 }
    Lock -^Shutter.Group("write")
}

/// ERR-3 is the receiver's text and may hold anything: only what looks like a code is kept, and never one of the patient's numbers.
Method TestOnlyCodesAreKept()
{
    Do ..Poll(0, , 1)
    Set over = {"PatientId": "UT4711", "EncounterId": "V00815"}
    Do ..Refused("K1", "MSA|AE|K1| ERR|||No patient UTNAME ALPHA^x", 1, over), ..Refused("K2", "MSA|AE|K2| ERR|||UT4711^x", 2, over)
    Do ..Refused("K3", "MSA|AE|K3| ERR|||9990000177^x", 3, over), ..Refused("K4", "MSA|AE|K4| ERR|||E-207.b^x", 4, over), ..Refused("K5", "MSA|AE|K5| ERR|||V00815^x", 5, over)
    Do ..Poll(60)
    Do $$$AssertEquals(##class(Shutter.Store.Group).CodesOf($SELECT($ISOBJECT(..Group("")): ..Group("").%Id(), 1: 0)).%ToJSON(), "[{""code"":null,""count"":4},{""code"":""E-207.b"",""count"":1}]", "one code, and four that are none")
}

/// What only looks like a code: a number or a date with marks in it, and a name. A word is taken for one when it has a digit or an
/// underscore, since a surname has neither.
Method TestNumbersAndNamesAreNoCodes()
{
    For text = "103", "0", "E-207.b", "AR01", "LAB:4001/2", "NO_PATIENT", "HL7-207" { Do $$$AssertEquals(+$CLASSMETHOD(..#CAUSES, "IsCode", text), 1, "a code: " _ text) }
    For text = "9990000177", "999-000-0177", "999.000.0177", "99:90:00:01:77", "1975-11-20", "20.11.1975", "20/11/1975", "12-34-56", "A1B2C3D4E5F6", "UTNAME", "Utname-Alpha", "UT.NAME", "Lee", "UTNAME ALPHA", "_1", "" {
        Do $$$AssertEquals(+$CLASSMETHOD(..#CAUSES, "IsCode", text), 0, "none: " _ text)
    }
}

/// One of the patient's own numbers is no code, whichever marks it is written with and whether its letters or its zeros are there. A short
/// code that happens to stand inside a number is one.
Method TestOwnNumbersWithOtherMarks()
{
    Do ..Poll(0, , 1)
    Set over = {"PatientId": "UT-47/11", "PriorPatientId": "0058123", "EncounterId": "V 00 815"}
    For code = "UT4711", "ut.47.11", "X:UT-4711", "58123", "V00815", "v-00815" { Do ..Refused("O" _ $INCREMENT(n), "MSA|AE|O" _ n _ "| ERR|||" _ code _ "^x", n, over) }
    Do ..Refused("O7", "MSA|AE|O7| ERR|||581^x", 7, over)
    Do ..Poll(60)
    Do $$$AssertEquals(##class(Shutter.Store.Group).CodesOf($SELECT($ISOBJECT(..Group("")): ..Group("").%Id(), 1: 0)).%ToJSON(), "[{""code"":null,""count"":6},{""code"":""581"",""count"":1}]", "one code, and six that are the patient's")
}

/// A document's case has no number of its patient's to compare with, since those are kept apart for those who may see them: only a code
/// that one of the receiver's rules names is kept, or a short one, as HL7's own are, which its case shows too.
Method TestCodesOfADocument()
{
    Do ..Poll(0, , 1)
    Do ..Refused("P1", "MSA|AE|P1| ERR|||47110^x", 1, {"Event": "T02", "PatientId": ""}), ..Refused("P2", "MSA|AE|P2| ERR|||47110^x", 2, {"DocumentJSON": "{}", "PatientId": ""})
    Do ..Refused("P3", "MSA|AE|P3|Other words ERR|||47110^x ERR|||204^x", 3, {"Event": "T02", "PatientId": ""}), ..Refused("P4", "MSA|AE|P4| ERR|||103^x", 4, {"Event": "T02", "PatientId": ""})
    Do ..Poll(60)
    Do $$$AssertEquals(##class(Shutter.Store.Group).CodesOf($SELECT($ISOBJECT(..Group("")): ..Group("").%Id(), 1: 0)).%ToJSON(), "[{""code"":null,""count"":2},{""code"":""204"",""count"":1}]", "a code in no rule is not kept, one in a rule that doesn't fit is")
    Do $$$AssertEquals($PIECE(..Members(..Group("lab-code")), "|", 2), "103", "and the code of the rule that fits")
    Do ..Refused("P5", "MSA|AE|P5| ERR|||207^x", 61, {"Event": "T02", "PatientId": ""}), ..Refused("P6", "MSA|AE|P6| ERR|||SMITH^x", 62, {"DocumentJSON": "{}", "PatientId": ""})
    Do ..Refused("P7", "MSA|AE|P7| ERR|||4711^x", 63, {"Event": "T02", "PatientId": ""}), ..Poll(100)
    Do $$$AssertEquals($PIECE(..Members(..Group("")), ",", 4, 6), ..CaseIdOf("P5") _ "|207," _ ..CaseIdOf("P6") _ "|," _ ..CaseIdOf("P7") _ "|", "a short code is shown with no rule for it, a name and a longer number are not")
    Set shown = ""
    For code = "207", "E101", "ERR-17", "SMITH_JANE-7", "JONES.3", "4711", "ERR-", "K12/3" { Set shown = shown _ ##class(Shutter.Util.RefusalCause).IsShort(code) }
    Do $$$AssertEquals(shown, "11100000", "at most three letters, one mark and three digits: a name with a digit behind it is no short code")
}

/// The case of a message of this test.
ClassMethod CaseIdOf(control As %String) As %String
{
    Set like = "C-UTR-" _ $JOB _ "-%", id = ""
    &sql(SELECT MAX(ID) INTO :row FROM Shutter_Store."Case" WHERE SourceMessageId = :control AND CaseId LIKE :like)
    &sql(SELECT CaseId INTO :id FROM Shutter_Store."Case" WHERE ID = :row)
    Quit id
}

/// Design 5.2 and 5.4: what the card says first, since when it counts, and the sentence on merges that wait at the receiver, which is
/// there whatever was seen.
Method TestCard()
{
    Do ..Poll(0, , 1)
    Do ..Refused("C1", "MSA|AE|C1| ERR|||103^x", 1), ..Refused("C2", "MSA|AE|C2|Merge failed: details differ", 2), ..Refused("C3", "MSA|AE|C3|Details differ ERR|||204^x", 3)
    Do ..Poll(60)
    Set card = ..CardOf(..Group("lab-code"))
    Do $$$AssertTrue(card [ (..Receiver _ " refused 1 message for one cause: Test code not in the lab's table."), card)
    Do $$$AssertTrue(card [ "since 08:00", "since when it counts: " _ card)
    Set queue = "Shutter sees a failed merge only when the receiver refuses the message. One that waits in the receiver's own queue can't be seen from here: check that queue too."
    Do $$$AssertNotTrue(card [ queue, "nothing about merges beside another cause")
    For rule = "merge", "details" { Set card = ..CardOf(..Group(rule)) Do $$$AssertTrue(card [ queue, "the queue at the receiver, for " _ rule _ ": " _ card) }
    // A rule with no label is called by its cause.
    Do $$$AssertTrue(..CardOf(..Group("details")) [ "refused 1 message for one cause: ", ..CardOf(..Group("details")))
    // What the receiver said is on the case, never on the card.
    For rule = "lab-code", "merge", "details" { Do $$$AssertNotTrue(..CardOf(..Group(rule)) [ "etails differ", "none of the receiver's words, " _ rule) }
    Do $$$AssertEquals($CLASSMETHOD(..#CAUSES, "GroupWords", "").%Size(), 0, "no group, no words")
    // Long after the switch the card no longer says when it began.
    Do $$$AssertNotTrue(..CardOf(..Group("lab-code"), 86400 * 9) [ "since", "nine days later: " _ ..CardOf(..Group("lab-code"), 86400 * 9))
}

/// What the Doctor says: nothing while no receiver has it on, a receiver with no rule, and one whose refusals the rules mostly miss.
Method TestDoctor()
{
    Do $$$AssertEquals($CLASSMETHOD(..#CAUSES, "Doctor", {"receivers": []}).%Size(), 0, "nothing while it is off")
    Set bare = ..Profile({"refusal_causes": {"enabled": true}})
    Do ..Poll(0, bare, 1)
    Set doctor = $CLASSMETHOD(..#CAUSES, "Doctor", bare)
    Do $$$AssertTrue(doctor.%ToJSON() [ "no rule", "a receiver with no rule: " _ doctor.%ToJSON())
    For i = 1:1:21 { Do ..Refused("M" _ i, "MSA|AE|M" _ i _ "| ERR|||207^x", i) }
    Do ..Poll(60)
    Set doctor = $CLASSMETHOD(..#CAUSES, "Doctor", ..Profile())
    Do $$$AssertTrue(doctor.%ToJSON() [ "21 of 21", "a receiver whose refusals no rule fits: " _ doctor.%ToJSON())
    Do $$$AssertEquals(+$PARAMETER(..#CAUSES, "INBUILD"), 1, "this build acts on the setting")
}

/// The poll's length: 500 refusals in one poll, within the five seconds a part may take, and the rest in the next.
Method TestManyAtOnce()
{
    Do ..Poll(0, , 1)
    Set body = ..Body("ORM^O01^ORM_O01", "MANY")
    For i = 1:1:520 { Set header = ..Delivery(body, 8, 1) Do ..LogRow(header, "MSA|AE|MANY| ERR|||103^x"), ..NewCase(header, "MANY", 1) }
    Set began = $ZHOROLOG
    Do ..Poll(60)
    Set took = $ZHOROLOG - began, g = ..Group("lab-code")
    Do $$$AssertEquals($SELECT($ISOBJECT(g): +g.OpenCount, 1: 0), 500, "500 in one poll, in " _ $NUMBER(took, 2) _ " s")
    Do $$$AssertTrue(took < 5, "inside its time: " _ $NUMBER(took, 2) _ " s")
    Do ..Poll(70)
    If $ISOBJECT(g) Do g.%Reload() Do $$$AssertEquals(+g.OpenCount, 520, "the rest in the next")
}

}
