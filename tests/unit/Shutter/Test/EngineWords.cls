/// Shutter.Util.EngineWords, by table. The rows named as measured are the words a stock HL7 TCP operation wrote into its event
/// log with made-up listeners on the loopback address, on 2027.1 build 109 and 2026.2; the reply codes are the engine's own.
Class Shutter.Test.EngineWords Extends %UnitTest.TestCase
{

Parameter CONNECT = "ERROR <Ens>ErrOutConnectExpired: TCP Connect timeout period (5) expired for 127.0.0.1:7202";

Parameter TIMEDOUT = "ERROR <Ens>ErrFailureTimeout: FailureTimeout of 25 seconds exceeded in EnsLib.HL7.Operation.TCPOperation; status from last attempt was ";

Parameter LOSTREAD = "ERROR <Ens>ErrOutConnectionLost: Lost HL7 Read connection to 127.0.0.1:7202 - detected via ERROR #5002: ObjectScript error: <READ>ReadLine+11^%IO.DeviceStream.1";

Parameter READTIMEOUT = "ERROR <Ens>ErrTCPTerminatedReadTimeoutExpired: TCP Read timeout (30) expired waiting for terminator SegTerminator, on 127.0.0.1:7202";

/// Suspended on an AE, as the log wraps it.
Parameter AEROW = "ERROR <Ens>ErrSuspending: Suspending message 12 as requested by message handler with status: ERROR <Ens>ErrGeneral: Suspending HL7 Message body 9@EnsLib.HL7.Message / 12 because response 11@EnsLib.HL7.Message MSA code 'AE' matched ReplyCodeActions 1-6 : ':?R=RF,:?E=S,:~=S,:?A=C,:*=S,:I?=W', resulting in Action code S :  MSH|^~\&|LAB|LAB|X|X|202611070100||ACK|1|P|2.4 MSA|AE|T-1|Patient not found";

/// The first of an AR's two rows.
Parameter ARFIRST = "ERROR <Ens>ErrGeneral: Retrying HL7 Message body 9@EnsLib.HL7.Message / 12 because response 11@EnsLib.HL7.Message MSA code 'AR' matched ReplyCodeActions 1-6 : ':?R=RF,:?E=S,:~=S,:?A=C,:*=S,:I?=W', resulting in Action code RF :  MSH|^~\&|LAB|LAB|X|X|202611070100||ACK|1|P|2.4 MSA|AR|T-1|Patient not found ERR||PID^1^3|204^Unknown key identifier^HL70357|E";

/// The second of an AR's two rows.
Parameter ARSECOND = "Discarding message on ERROR <Ens>ErrFailureTimeout: FailureTimeout of 0 seconds exceeded in EnsLib.HL7.Operation.TCPOperation; status from last attempt was ERROR <Ens>ErrGeneral: Retrying HL7 Message body 9@EnsLib.HL7.Message / 12 because response 11@EnsLib.HL7.Message MSA code 'AR'";

/// The rows for one header, from the texts given, each naming that header.
ClassMethod Rows(texts... As %String) As %DynamicArray
{
    Set rows = []
    For i = 1:1:$GET(texts) {
        Do rows.%Push({"text": (texts(i)), "messageId": "353"})
    }
    Quit rows
}

Method TestAttemptsNeverOpened()
{
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#CONNECT)), "never_opened", "a connect expired alone")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#CONNECT _ " (alert request ID=126)")), "never_opened", "with the type 6 suffix")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#TIMEDOUT _ ..#CONNECT)), "never_opened", "FailureTimeout wrapping only that")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#TIMEDOUT _ ..#CONNECT _ " (alert request ID=126)")), "never_opened", "and its type 6 copy")
    // Measured: nothing listening, FailureTimeout 0 and above 0, types 2 and 6.
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#CONNECT, ..#CONNECT _ " (alert request ID=7)", ..#TIMEDOUT _ ..#CONNECT, ..#TIMEDOUT _ ..#CONNECT _ " (alert request ID=8)")), "never_opened", "the whole measured shape")
}

/// The binding case: the receiver took the frame on the first attempt and the last attempt says never opened.
Method TestAttemptsReachedReceiver()
{
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#LOSTREAD, ..#CONNECT, ..#TIMEDOUT _ ..#CONNECT)), "reached_receiver", "taken, then the last attempt says never opened")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#CONNECT, ..#LOSTREAD)), "reached_receiver", "a later lost read, whatever came first")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#LOSTREAD)), "reached_receiver", "a lost read alone")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#LOSTREAD, ..#TIMEDOUT _ ..#LOSTREAD)), "reached_receiver", "FailureTimeout wrapping a lost read")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#READTIMEOUT)), "reached_receiver", "a read timeout")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#AEROW)), "reached_receiver", "an AE")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#ARFIRST, ..#ARSECOND)), "reached_receiver", "an AR's pair")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#ARSECOND)), "reached_receiver", "the second of the pair alone")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows("Something new MSA|AA|T-1")), "reached_receiver", "any reply segment")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows("Words not held", ..#LOSTREAD)), "reached_receiver", "it outranks words not held")
}

/// What rules out that the receiver has the message: nothing was written, or it refused this one. Everything else leaves it open.
Method TestRuledOut()
{
    Set refused = "ERROR <Ens>ErrGeneral: Suspending HL7 Message body 9@EnsLib.HL7.Message / 12 because response 11@EnsLib.HL7.Message MSA code '", read = ", resulting in Action code S :  MSH|^~\&|LAB|LAB|X|X|202611070100||ACK|1|P|2.4"
    Set open = "ERROR <Ens>ErrOutConnectException: TCP Connect exception: <OPEN>", prewrite = "ERROR <Ens>ErrOutConnectionLost: Lost HL7 pre-write Read connection to 127.0.0.1:7202 - detected via ERROR #5002: ObjectScript error: <READ>HL7Message+12"
    Set written = "ERROR <Ens>ErrOutConnectionLost: Lost HL7 Write connection to 127.0.0.1:7202 - detected via ERROR #5002: ObjectScript error: <WRITE>FlushWrite+3", grace = "Not Alerting during retry grace period (60) for "
    For row = $LISTBUILD($LISTBUILD(..#CONNECT), 1, "never opened"), $LISTBUILD($LISTBUILD(grace _ ..#CONNECT, ..#TIMEDOUT _ ..#CONNECT), 1, "never opened, in the alert's grace period"), $LISTBUILD($LISTBUILD(open), 1, "an exception at the connect"), $LISTBUILD($LISTBUILD(prewrite), 1, "lost before the write"),
        $LISTBUILD($LISTBUILD("FEHLER <Ens>ErrFailureTimeout: Zeit von 25 um; FEHLER <Ens>ErrOutConnectExpired: abgelaufen"), 1, "in another language"), $LISTBUILD($LISTBUILD("ERROR <Ens>ErrGeneral: Could not open MessageBody 4 for MessageHeader #5 with body class EnsLib.HL7.Message:ERROR #5809"), 1, "a body that is gone"),
        $LISTBUILD($LISTBUILD(..#AEROW), 1, "an AE", "T-1|Patient"), $LISTBUILD($LISTBUILD(..#ARFIRST, ..#ARSECOND), 1, "an AR's pair", "T-1"), $LISTBUILD($LISTBUILD(..#CONNECT, ..#AEROW), 1, "never opened, then an AE", "T-1"), $LISTBUILD($LISTBUILD(refused _ "ce' matched" _ read _ " MSA|ce|T-1 ERR||PID"), 1, "a CE in small letters", "T-1 ERR"), $LISTBUILD($LISTBUILD(refused _ "CR' matched" _ read _ " MSA|CR"), 1, "a CR that names nobody"),
        $LISTBUILD($LISTBUILD(..#LOSTREAD), 0, "a lost read"), $LISTBUILD($LISTBUILD(..#READTIMEOUT, ..#AEROW), 0, "a read timeout, then an AE"), $LISTBUILD($LISTBUILD(written), 0, "lost while writing"), $LISTBUILD($LISTBUILD(..#CONNECT, written), 0, "never opened, then lost while writing"), $LISTBUILD($LISTBUILD(..#TIMEDOUT _ written), 0, "FailureTimeout around a lost write"),
        $LISTBUILD($LISTBUILD(refused _ "~NoMSA' matched" _ read), 0, "a reply with no MSA"), $LISTBUILD($LISTBUILD(refused _ "AA' matched" _ read _ " MSA|AA|T-9"), 0, "an AA"), $LISTBUILD($LISTBUILD($PIECE(refused, "MSA code") _ "MSA:2 ControlId 'T-9' does not match original message ControlId 'T-1'" _ read _ " MSA|AE|T-9|MSA code 'AE'"), 0, "an answer that the engine saw names another"),
        $LISTBUILD($LISTBUILD("ERROR #5001: words not held"), 0, "words not held"), $LISTBUILD($LISTBUILD("ERROR #5001: a class of the site says ERROR <Ens>ErrOutConnectExpired: x"), 0, "the known code inside other words"), $LISTBUILD($LISTBUILD(..#TIMEDOUT _ "ERROR <EnsEDI.HL7>ErrStartBlock: got ERROR <Ens>ErrOutConnectExpired: x"), 0, "the known code in what the receiver sent"), $LISTBUILD("", 0, "no rows") {
        Set rows = ..Rows()
        For i = 1:1:$LISTLENGTH($LIST(row, 1)) { Do rows.%Push({"text": ($LIST($LIST(row, 1), i)), "messageId": "353"}) }
        Set answer = ##class(Shutter.Util.EngineWords).RuledOut(rows, .named)
        Do $$$AssertEquals(answer, $LIST(row, 2), $LIST(row, 3))
        Do:answer $$$AssertEquals($PIECE($LISTTOSTRING(named), "|"), $PIECE($LISTGET(row, 4), "|"), $LIST(row, 3) _ ": whom the refusals name")
    }
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).RuledOut([{"text": (..#CONNECT), "messageId": ""}]), 0, "a row that names no header")
}

/// Of what reached the receiver, what it never answered: a lost read or a read timeout, before or after an answer, and never a
/// refusal alone.
Method TestAttemptsUnanswered()
{
    For row = $LISTBUILD($LISTBUILD(..#LOSTREAD), 1, "a lost read"), $LISTBUILD($LISTBUILD(..#READTIMEOUT), 1, "a read timeout"), $LISTBUILD($LISTBUILD(..#CONNECT, ..#TIMEDOUT _ ..#READTIMEOUT), 1, "FailureTimeout around one"), $LISTBUILD($LISTBUILD(..#READTIMEOUT, ..#AEROW), 1, "then an AE"), $LISTBUILD($LISTBUILD(..#ARFIRST, ..#LOSTREAD), 1, "after an AR"), $LISTBUILD($LISTBUILD(..#AEROW), 0, "an AE"), $LISTBUILD($LISTBUILD(..#ARFIRST, ..#ARSECOND), 0, "an AR's pair"), $LISTBUILD($LISTBUILD(..#CONNECT), 0, "never opened"), $LISTBUILD($LISTBUILD("Words not held"), 0, "words not held"), $LISTBUILD("", 0, "no rows") {
        Set rows = ..Rows()
        For i = 1:1:$LISTLENGTH($LIST(row, 1)) { Do rows.%Push({"text": ($LIST($LIST(row, 1), i)), "messageId": "353"}) }
        Set answer = ##class(Shutter.Util.EngineWords).Attempts(rows, .unanswered)
        Do $$$AssertEquals(unanswered, $LIST(row, 2), $LIST(row, 3) _ " (" _ answer _ ")")
        Do:unanswered $$$AssertEquals(answer, "reached_receiver", $LIST(row, 3) _ ": and it reached the receiver")
    }
    Do ##class(Shutter.Util.EngineWords).Attempts("unknown", .unanswered)
    Do $$$AssertEquals(unanswered, 0, "not read")
}

/// Anchored: a word the table knows, inside other words, is not the row the table knows.
Method TestAttemptsUnknown()
{
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows("ERROR <Ens>ErrPreviouslyCrashedMessage: Message 12 was being processed when the job crashed")), "unknown", "crashed")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows("Not Alerting during retry grace period (60) for " _ ..#CONNECT)), "unknown", "the grace period's prefix")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows("Alerting at expiration of retry grace period (60) for " _ ..#CONNECT)), "unknown", "and the other one")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows("ERROR <Ens>ErrOutConnectException: TCP Connect failed for 127.0.0.1:7202")), "unknown", "connect exception, which the rule leaves out")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows("ERROR <Ens>ErrOutConnectionLost: Lost HL7 Write connection to 127.0.0.1:7202")), "unknown", "a lost write")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#TIMEDOUT _ "ERROR <Ens>ErrOutConnectionLost: Lost HL7 Write connection to 127.0.0.1:7202")), "unknown", "FailureTimeout wrapping a lost write")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#CONNECT _ " and then something else")), "unknown", "known words with more after them")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows("Note: " _ ..#CONNECT)), "unknown", "known words with something before them")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows("Discarding message on " _ ..#TIMEDOUT _ ..#CONNECT)), "unknown", "a prefix never seen on these words")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows(..#CONNECT, "Words not held")), "unknown", "one row not held spoils the rest")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(..Rows("")), "unknown", "a row with no words")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts("unknown"), "unknown", "a reader's answer that it could not read")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(""), "unknown", "nothing passed is not an empty log")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts({"text": (..#CONNECT), "messageId": "353"}), "unknown", "an object, not a list")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(["not an object"]), "unknown", "a row that is not an object")
}

/// A session row naming no header, whose text names the item, could be any message's.
Method TestAttemptsRowWithNoMessageId()
{
    Set rows = [{"text": "ERROR <Ens>ErrGeneral: LIMS Out could not start", "messageId": ""}]
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(rows), "unknown", "alone")
    Set rows = ..Rows(..#CONNECT)
    Do rows.%Push({"text": (..#CONNECT), "messageId": ""})
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(rows), "unknown", "beside rows that would pass, even with the same words")
    Set rows = ..Rows(..#CONNECT)
    Do rows.%Push({"text": (..#CONNECT)})
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts(rows), "unknown", "and a row with no such member at all")
}

/// The same rows as IRIS words them in each of its languages, asked of IRIS itself: a server that doesn't speak English writes
/// its event log in its own language, and the row an alert leaves carries those words too.
Method TestAttemptsInEveryLanguage()
{
    Set ew = "Shutter.Util.EngineWords", languages = ##class(%Library.MessageDictionary).GetLanguages("Ens")
    Do $$$AssertTrue(languages.Count() > 9, "IRIS has the engine's words in " _ languages.Count() _ " languages")
    For i = 1:1:languages.Count() {
        Set l = languages.GetAt(i), alert = " (alert request ID=126)"
        Set connect = ..Said(l, "ErrOutConnectExpired", 5, "TCP", "127.0.0.1:7202"), around = ..Around(l, connect)
        Set read = ..Said(l, "ErrOutConnectionLost", "HL7 Read", "127.0.0.1:7202", "x"), write = ..Said(l, "ErrOutConnectionLost", "HL7 Write", "127.0.0.1:7202", "x")
        Do $$$AssertEquals($CLASSMETHOD(ew, "Attempts", ..Rows(connect, connect _ alert, around, around _ alert)), "never_opened", l _ ": a failed connect in all four forms: " _ $ZCONVERT(around, "O", "JSON"))
        Do $$$AssertEquals($CLASSMETHOD(ew, "Attempts", ..Rows(connect, read)), "reached_receiver", l _ ": a lost read beside it")
        Do $$$AssertEquals($CLASSMETHOD(ew, "Attempts", ..Rows(around _ " and then something else")), "unknown", l _ ": more after the words")
        Do $$$AssertEquals($CLASSMETHOD(ew, "Attempts", ..Rows("Note: " _ connect)), "unknown", l _ ": something before them")
        Do $$$AssertEquals($CLASSMETHOD(ew, "Attempts", ..Rows(..Around(l, write))), "unknown", l _ ": FailureTimeout around a lost write")
    }
}

/// One of the engine's errors in a language, as its log would have it.
ClassMethod Said(language As %String, id As %String, args... As %String) As %String
{
    Quit $SYSTEM.Status.GetErrorText($SYSTEM.Status.Error("<Ens>" _ id, args...), language)
}

/// FailureTimeout around a last attempt's words, which are in the server's language already.
ClassMethod Around(language As %String, words As %String) As %String
{
    Quit ..Said(language, "ErrFailureTimeout", 25, words, "EnsLib.HL7.Operation.TCPOperation")
}

/// What reads as an error of IRIS's own: its word for one in any of its languages, then a code.
Method TestIsError()
{
    Set ew = "Shutter.Util.EngineWords", words = $CLASSMETHOD(ew, "ErrorWords"), languages = ##class(%Library.MessageDictionary).GetLanguages("Ens")
    Do $$$AssertTrue($LISTFIND(words, "ERROR") && $LISTFIND(words, "FEHLER"), "the words themselves: " _ $LISTTOSTRING(words))
    For i = 1:1:languages.Count() {
        Set l = languages.GetAt(i)
        Do $$$AssertTrue($CLASSMETHOD(ew, "IsError", $SYSTEM.Status.GetErrorText($$$ERROR($$$GeneralError, "x"), l)) && $CLASSMETHOD(ew, "IsError", ..Said(l, "ErrGeneral", "x")), l _ ": a number and an Ens code")
    }
    For text = "", "ERROR", "Error in the feed", "FEHLER im Feed", "Note: ERROR #5001: x", "ERROR: x", "#5001: x", "HINT #5001: x", "ERROR <Ens> no code" {
        Do $$$AssertNotTrue($CLASSMETHOD(ew, "IsError", text), "not one: '" _ text _ "'")
    }
}

Method TestAttemptsNoRows()
{
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).Attempts([]), "no_rows", "an empty list")
}

/// Asks one row: the answer, and the reason as a whole or a part of it.
Method Ack(level As %String, actions As %String, getReply As %String, answer As %String, reasonHolds As %String = "", label As %String)
{
    Set got = ##class(Shutter.Util.EngineWords).EffectiveAck(level, actions, getReply, .reason)
    Do $$$AssertEquals(got, answer, label _ ": " _ answer)
    If reasonHolds = "" {
        Do $$$AssertEquals(reason, "", label _ ": no reason")
    } Else {
        Do $$$AssertTrue(reason [ reasonHolds, label _ ": the reason '" _ reason _ "' names " _ reasonHolds)
    }
}

Method TestEffectiveAckStands()
{
    Set default = ":?R=RF,:?E=S,:~=S,:?A=C,:*=S,:I?=W,:T?=C"
    Do ..Ack("application", default, 1, "application", "", "application at the default string")
    Do ..Ack("application", "", 1, "application", "", "an empty string on a stock class")
    Do ..Ack("application", "   ", 1, "application", "", "a blank string")
    Do ..Ack("commit", default, 1, "commit", "", "commit at the default")
    Do ..Ack("connection", default, 1, "connection", "", "connection at the default")
    Do ..Ack("", default, 1, "connection", "", "an empty level")
    Do ..Ack("none", default, 1, "connection", "", "none")
    Do ..Ack("verified", default, 1, "connection", "", "a level not known here is not rounded up")
    Do ..Ack("application", ":?R=RF,:?E=S,:~=S,:?A=C,:*=S,:I?=W", 1, "application", "", "the string the log shows, without :T?")
    Do ..Ack("application", ":AA=C,:CA=S,:AE=S,:CE=S,:AR=RF,:CR=RF,:~=S,:*=S", 1, "application", "", "a site that completes on AA alone")
    Do ..Ack("application", ":AA=W,:CA=C,:~=S,:*=S", 1, "application", "", "a warning on AA, with the rest stopped")
    Do ..Ack("application", ":?a=c, :?e=s, :?r=rf, :~=s, :*=s", 1, "application", "", "case and space, as the engine reads them")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:~=S,:*=S,", 1, "application", "", "a trailing comma")
    Do ..Ack("application", ":?A=C,:?E=RF,:?R=RD,E=F,:~=S,:*=S", 1, "application", "", "retries and failures, with the rest stopped")
    Do ..Ack("application", ":?A=C,E=F,:*=S,:~=S", 1, "application", "", "the engine's unmapped path")
    Do ..Ack("application", ":?A=C,:*=RF,:~=D", 1, "application", "", "any final action stops them")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:~=S,:*=S,:T?=C", 1, "application", "", ":T?=C after both")
    Do ..Ack("application", ":?A=C,E=F,:*=S,:~=S,:T?=C", 1, "application", "", ":T?=C after both, on the unmapped path")
    Do ..Ack("application", ":~=S,:*=S,:T?=C,:?A=C,:?E=S,:?R=RF", 1, "application", "", ":T?=C after both, with the codes after it")
    Do ..Ack("application", ":I?=W,:?A=C,:?E=S,:?R=RF,:~=S,:*=S", 1, "application", "", ":I?=W in first place")
    Do ..Ack("application", ":?A=C,:I?=W,:?E=S,:?R=RF,:~=S,:*=S", 1, "application", "", ":I?=W among the codes")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:~=S,:*=S,E=F", 1, "application", "", "an error status that fails")
    Do ..Ack("application", ":?R=RF,:?E=S,:~=S,:?A=C,:*=S,:I?=W,:T?=C,E=RF", 1, "application", "", "an error status retried, then failed")
    Do ..Ack("application", ":AA=R,:CA=C,:AE=S,:CE=S,:AR=RF,:CR=RF,:~=S,:*=S", 1, "application", "", "R alone on AA")
    Do ..Ack("application", ":?A=R,:?E=S,:?R=RF,:~=S,:*=S", 1, "application", "", "R alone on ?A")
}

/// R alone completes once FailureTimeout runs out, on a stock operation on both builds, with nothing listening for the E
/// rows. A label naming a reply says what then read Completed; a string in a map that turns :?E=R into RF is refused too,
/// since the rule does not follow the engine's two paths and writing RF costs a site nothing.
Method TestEffectiveAckRetryAlone()
{
    Set stock = ":?R=RF,:?E=S,:~=S,:?A=C,:*=S,:I?=W,:T?=C"
    Do ..Ack("application", stock _ ",E=R", 1, "not_established", "E=R", "a message that never opened a connection, E=R last")
    Do ..Ack("application", "E=R," _ stock, 1, "not_established", "E=R", "and E=R first")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:~=S,:*=S,E#<Ens>ErrOutConnectExpired=R", 1, "not_established", "E#<Ens>ErrOutConnectExpired=R", "and on the error's name")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:~=S,:*=S,E*Connect=R", 1, "not_established", "E*Connect=R", "and on the error's words")
    Do ..Ack("application", ":?A=C,:?R=RF,E=F,:?E=R,:~=S,:*=S", 1, "not_established", ":?E=R", "AE and CE, outside a map")
    Do ..Ack("application", ":?A=C,:?E=R,E=F,:?R=R,:~=S,:*=S", 1, "not_established", ":?E=R, :?R=R", "AR and CR, outside a map")
    Do ..Ack("application", ":?A=C,:?E=R,:?R=RF,:~=S,:*=S", 1, "not_established", ":?E=R", "inside a map, which would have made it RF")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=R,:~=S,:*=S", 1, "not_established", ":?R=R", ":?R inside a map")
    Do ..Ack("application", ":AE=R", 1, "not_established", ":AE=R", "a literal E code")
    Do ..Ack("application", ":ZZ=R", 1, "not_established", ":ZZ=R", "an unknown code")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:~=S,:*=R", 1, "not_established", ":*=R", "a wildcard, named as written")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:~=R,:*=S", 1, "not_established", ":~=R", "no MSA, named as written")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:~=S,:*=S,X=R", 1, "not_established", "X=R", "no reply at all")
    Do ..Ack("application", ":?A=C,:?e=r,:?R=RF,:~=S,:*=S", 1, "not_established", ":?e=r", "as the engine reads it, in lower case")
    Do ..Ack("application", ":?A=C,:?E=RR,:?R=RF,:~=S,:*=S", 1, "not_established", ":?E=RR", "R twice is still R alone")
    Do ..Ack("commit", stock _ ",E=R", 1, "not_established", "E=R", "commit falls too")
    Do ..Ack("connection", stock _ ",E=R", 1, "not_established", "E=R", "connection falls too")
    Set answer = ##class(Shutter.Util.EngineWords).EffectiveAck("application", stock _ ",E=R", 1, .reason)
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, "03:12", answer, reason), "IRIS marked this delivery Completed. Receiver acceptance has not been established. This operation's reply actions complete on E=R. Header 17 at 03:12.", "the whole sentence")
}

/// :T?=C before the :* or the :~ completes what they would have stopped: run on a stock operation on both builds, and a label
/// naming a reply says what then read Completed. After both it completed nothing but AA and CA.
Method TestEffectiveAckPlaceOfTheException()
{
    Do ..Ack("application", ":T?=C,:?A=C,:?E=S,:?R=RF,:~=S,:*=S", 1, "not_established", ":T?=C", "AE, AR and no MSA, in first place")
    Do ..Ack("application", ":?A=C,:T?=C,:?E=S,:?R=RF,:~=S,:*=S", 1, "not_established", ":T?=C", "AE, AR and no MSA, in second place")
    Do ..Ack("application", ":?A=C,:?E=S,:T?=C,:?R=RF,:~=S,:*=S", 1, "not_established", ":T?=C", "AR and no MSA, in third place")
    Do ..Ack("application", ":?A=C,E=F,:*=S,:T?=C,:~=S", 1, "not_established", ":T?=C", "no MSA, after the :* alone")
    Do ..Ack("application", ":?A=C,E=F,:~=S,:T?=C,:*=S", 1, "not_established", ":T?=C", "after the :~ alone")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:T?=C", 1, "not_established", ":T?=C", "with neither")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:T?=C,:~=S,:*=S", 1, "not_established", ":T?=C", "before both, after the codes")
    Do ..Ack("application", ":?A=C,E=F,:*=R,:~=S,:T?=C", 1, "not_established", ":*=R", "after a :* that does not stop, which is named first")
    Set answer = ##class(Shutter.Util.EngineWords).EffectiveAck("application", ":T?=C,:?A=C,:?E=S,:?R=RF,:~=S,:*=S", 1, .reason)
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, "03:12", answer, reason), "IRIS marked this delivery Completed. Receiver acceptance has not been established. This operation's reply actions complete on :T?=C. Header 17 at 03:12.", "the whole sentence")
}

/// A code the string leaves unmatched completes. These strings were run against a stock operation on both builds with
/// FailureTimeout 2, and a label naming a reply says what then read Completed. The stands above were run too, and none
/// completed anything but AA and CA.
Method TestEffectiveAckLeavesACodeUnmatched()
{
    Do ..Ack("application", ":AA=C,:CA=C", 1, "not_established", ":*", "an AE, with no :*")
    Do ..Ack("application", ":AA=C,:CA=C", 1, "not_established", ":~", "and it names both")
    Do ..Ack("application", ":AA=W,:CA=C", 1, "not_established", ":*", "an AE, with a warning on AA")
    Do ..Ack("application", ":?A=C", 1, "not_established", ":*", "an AR")
    Do ..Ack("application", ":?a=c, :?e=s", 1, "not_established", ":*", "an AR, in lower case")
    Do ..Ack("application", ":?A=C,", 1, "not_established", ":*", "an AR, with a trailing comma")
    Do ..Ack("application", ":?A=C,:?E=RF,:?R=RD,E=F", 1, "not_established", ":~", "no MSA")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF", 1, "not_established", ":*", "an empty MSA-1")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:~=S", 1, "not_established", ":*", "an unknown code, with :~ alone")
    Do ..Ack("application", ":?A=C,E=F,:*=S", 1, "not_established", ":~", "no MSA, with :* alone on the unmapped path")
    Do ..Ack("application", ":?A=C,:?E=S,:?R=RF,:*=S", 1, "not_established", ":~", "the map stops no MSA here, but the rule does not depend on which path a string takes")
    Do ..Ack("application", ":?A=C,:?E=S,E=F,:*=R,:~=S", 1, "not_established", ":*", "an AR, where :* is R alone, once the retry runs out")
    Do ..Ack("application", ":?A=C,:?E=S,E=F,:*=S,:~=R", 1, "not_established", ":~", "no MSA, where :~ is R alone")
    Do ..Ack("application", ":?A=C,*=S,~=S", 1, "not_established", ":*", "with no colon the engine ignores them")
    Do ..Ack("connection", ":?A=C", 1, "not_established", ":*", "connection falls too")
    Do ..Ack("", ":?A=C", 1, "not_established", ":*", "and an empty level")
    Do ..Ack("application", ":?A,:?E=S", 1, "not_established", "unreadable", "a piece that does not read comes first")
    Set answer = ##class(Shutter.Util.EngineWords).EffectiveAck("application", ":?A=C", 1, .reason)
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, "03:12", answer, reason), "IRIS marked this delivery Completed. Receiver acceptance has not been established. This operation's reply actions complete on codes no pattern names (no :* that stops them), replies with no MSA (no :~ that stops them). Header 17 at 03:12.", "the whole sentence")
}

Method TestEffectiveAckFailsOnAPattern()
{
    Set stock = ":?R=RF,:?E=S,:~=S,:?A=C,:*=S,:I?=W,:T?=C"
    Do ..Ack("application", ":?E=C,:?R=RF", 1, "not_established", ":?E=C", "application with ?E")
    Do ..Ack("application", ":?R=C", 1, "not_established", ":?R=C", "with ?R")
    Do ..Ack("application", ":?E=W", 1, "not_established", ":?E=W", "a warning on ?E")
    Do ..Ack("application", ":*=C", 1, "not_established", ":*=C", "a wildcard")
    Do ..Ack("application", ":~=C", 1, "not_established", ":~=C", "no MSA")
    Do ..Ack("application", stock _ ",:I?=C", 1, "not_established", ":I?=C", "I? with C added")
    Do ..Ack("application", ":?A=C,:I?=S", 1, "not_established", ":I?=S", "I? with any other action, a stricter one too")
    Do ..Ack("application", ":?A=C,:T?=W", 1, "not_established", ":T?=W", "T? with any other action")
    Do ..Ack("connection", ":?E=C", 1, "not_established", ":?E=C", "connection falls too")
    Do ..Ack("", ":?E=C", 1, "not_established", ":?E=C", "and an empty level")
    Do ..Ack("application", ":AE=C", 1, "not_established", ":AE=C", "a literal E code")
    Do ..Ack("application", ":CR=W", 1, "not_established", ":CR=W", "a literal R code")
    Do ..Ack("application", ":?e=c", 1, "not_established", ":?e=c", "as the engine reads it, in lower case")
    Do ..Ack("application", ":?E=SW", 1, "not_established", ":?E=SW", "W in a combination")
    Do ..Ack("application", ":_=C", 1, "not_established", ":_=C", "an empty MSA-1")
    Do ..Ack("application", ":ZZ=C", 1, "not_established", ":ZZ=C", "an unknown code")
    Do ..Ack("application", "E=C", 1, "not_established", "E=C", "an error status")
    Do ..Ack("application", "X=C", 1, "not_established", "X=C", "no reply at all")
    Do ..Ack("application", ":?E=C,:*=W", 1, "not_established", ":?E=C, :*=W", "every pattern is named")
}

Method TestEffectiveAckCannotRead()
{
    Do ..Ack("application", ":?A=C,:?R=RF", 0, "not_established", "GetReply off", "GetReply off")
    Do ..Ack("connection", "", 0, "not_established", "GetReply off", "GetReply off at connection too")
    Do ..Ack("application", "unknown", 0, "not_established", "GetReply off", "GetReply off is known even when the string is not")
    Do ..Ack("application", "unknown", 1, "not_established", "unreadable", "the string unknown")
    Do ..Ack("application", "default", 1, "not_established", "unreadable", "a word that is no string of actions")
    Do ..Ack("application", ":?A", 1, "not_established", "unreadable", "a piece with no action")
    Do ..Ack("application", ":?E=Z", 1, "not_established", "unreadable", "an action the engine replaces with its own default")
    Do ..Ack("application", ":?A=", 1, "not_established", "unreadable", "an empty action")
    Do ..Ack("application", ":?E=C,:?A", 1, "not_established", ":?E=C", "a pattern is named before the rest")
    Do ..Ack("application", "", "unknown", "not_established", "unreadable", "GetReply unread is not GetReply off")
    Do ..Ack("application", "", "", "not_established", "unreadable", "GetReply empty")
}

Method TestDeliveredWordsAtALevel()
{
    Set at = "2026-11-07 03:12:01.123"
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, at, "application"), "Delivered by the engine at 03:12 (header 17); accepted by the receiver's application (its ACK), as declared in the site profile; nothing was resent by Shutter.", "application")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, at, "commit"), "Delivered by the engine at 03:12 (header 17); accepted by the receiver's transport; processing not confirmed; nothing was resent by Shutter.", "commit")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, at, "connection"), "Delivered by the engine at 03:12 (header 17); accepted on the connection; nothing was resent by Shutter.", "connection")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, at, "none"), "Delivered by the engine at 03:12 (header 17); accepted on the connection; nothing was resent by Shutter.", "none")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, at, ""), "Delivered by the engine at 03:12 (header 17); accepted on the connection; nothing was resent by Shutter.", "an empty level")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, "2026-11-07T03:12:01Z", "connection"), "Delivered by the engine at 03:12 (header 17); accepted on the connection; nothing was resent by Shutter.", "an ISO time")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, "", "connection"), "Delivered by the engine (header 17); accepted on the connection; nothing was resent by Shutter.", "no time")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, "not a time", "connection"), "Delivered by the engine (header 17); accepted on the connection; nothing was resent by Shutter.", "a time that does not read")
}

Method TestDeliveredWordsNotEstablished()
{
    Set at = "2026-11-07 03:12:01"
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, at, "not_established", ":?E=C"), "IRIS marked this delivery Completed. Receiver acceptance has not been established. This operation's reply actions complete on :?E=C. Header 17 at 03:12.", "its pattern")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, at, "not_established", "reply actions unreadable"), "IRIS marked this delivery Completed. Receiver acceptance has not been established. Reply actions unreadable. Header 17 at 03:12.", "unreadable")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, at, "not_established", "GetReply off"), "IRIS marked the delivery Completed without waiting for an acknowledgement. Check receiver acceptance separately. Header 17 at 03:12.", "GetReply off")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, "", "not_established"), "IRIS marked this delivery Completed. Receiver acceptance has not been established. Header 17.", "no reason, no time")
    Do $$$AssertEquals(##class(Shutter.Util.EngineWords).DeliveredWords(17, at, "application, probably"), "IRIS marked this delivery Completed. Receiver acceptance has not been established. Header 17 at 03:12.", "an answer not known here is not rounded up")
}

/// From a real answer through to the sentence, and the words no row may hold.
Method TestWordsNeverClaimMore()
{
    For level = "application", "commit", "connection", "" {
        For actions = ":?R=RF,:?E=S,:~=S,:?A=C,:*=S,:I?=W,:T?=C", ":?E=C", ":*=C", ":I?=C", ":?A=C", ":?A=C,:?E=S,:?R=RF,:*=S", ":?A=C,:?E=S,:?R=RF,:~=S,:*=S,E=R", ":T?=C,:?A=C,:?E=S,:?R=RF,:~=S,:*=S", "unknown" {
            For getReply = 1, 0, "unknown" {
                Set answer = ##class(Shutter.Util.EngineWords).EffectiveAck(level, actions, getReply, .reason)
                Set words = ##class(Shutter.Util.EngineWords).DeliveredWords(17, "03:12", answer, reason)
                Set label = level _ " / " _ actions _ " / " _ getReply
                Do $$$AssertTrue(words '[ "Verified", label _ ": never Verified")
                If answer = "not_established" {
                    Do $$$AssertTrue(words '[ "accepted", label _ ": no acceptance claimed: " _ words)
                    For name = "application", "transport", "connection" {
                        Do $$$AssertTrue(words '[ name, label _ ": no level named")
                    }
                } Else {
                    Do $$$AssertTrue(words [ "accepted", label _ ": a level")
                }
            }
        }
    }
}

}
