/// Looks at a question a person typed, before anything is sent to a model, for what may be a patient's number (CONTRACTS
/// 21.10). The person decides: the warning is answered by sending the same question again with sendAsTyped true.
/// It finds an NHS number with a right check digit; the case's own patient and visit numbers, in any letter case and with
/// other punctuation; and a number with the letters in front and the count of digits that this site's own have, as its recent
/// cases show. It can't see a name, a date of birth, or a number of any other shape.
/// Nothing here repeats the number: the two sentences are fixed, and a failure is logged without the text it met.
Class Shutter.Util.QuestionCheck [ Abstract ]
{

/// The number would reach the model.
Parameter SENT = "Your question may hold a patient's number, and it would be sent to the model as you typed it.";

/// The number is this case's own, in whatever way it is written, and the model's view (CONTRACTS 9, 14.3) takes it out.
Parameter REPLACED = "Your question holds this case's own patient or visit number. Shutter takes it out before the question goes to the model.";

/// How many of the last cases with a patient's number show the site's shapes, and how many rows are read at most to find
/// them.
Parameter CASES = 200;

Parameter ROWS = 2000;

/// What has as many digits and is nobody's number: Shutter's own ids, an IP address, a date and a time as people and as HL7
/// write them, and a telephone number with its country code.
Parameter OWNID = "(?i)(?<![\p{L}\p{N}])(C|FC|I|P|PR|Q|SC|SR|ST)-\d{6,}(?![\p{L}\p{N}])";

Parameter ADDRESS = "(?<!\d)(?<!\d\.)\d{1,3}(\.\d{1,3}){3}(?!\.?\d)";

Parameter DATE = "(?<!\d)(\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])|(0?[1-9]|[12]\d|3[01])[/.-](0?[1-9]|[12]\d|3[01])[/.-](\d{4}|\d{2}))(?!\d)";

Parameter STAMP = "(?<![\p{L}\p{N}])(19|20)\d{2}(0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])(([01]\d|2[0-3])[0-5]\d([0-5]\d(\.\d+)?)?)?([+-]\d{4})?(?![\p{L}\p{N}])";

Parameter TIME = "(?<!\d)\d{1,2}:\d{2}(:\d{2}(\.\d+)?)?([+-]\d{2}:?\d{2})?(?!\d)";

Parameter TELEPHONE = "\+[1-9]([ ()-]{0,2}\d){7,13}(?!\d)";

/// "" to go on, else the sentence of the warning. It never repeats the number. case is the case the question is about, or "".
/// A check that breaks lets the question go on: the answer is "" and the event log has one warning.
ClassMethod Warning(text As %String, case As Shutter.Store.Case = "") As %String
{
    Set warning = ""
    Try {
        Set typed = ##class(Shutter.Util.ProfileSetup).Spaces(text), sent = typed
        If $ISOBJECT(case) Set sent = ##class(Shutter.Util.ProfileSetup).Spaces(..AsSent(text, case))
        If ..Holds(sent, case) {
            Set warning = ..#SENT
        } ElseIf (sent '= typed) && ..Holds(typed, case) {
            Set warning = ..#REPLACED
        }
    } Catch ex {
        Set warning = ""
        Try { Do ##class(Ens.Util.Log).LogWarning($CLASSNAME(), "Warning", ..Failure(ex)) } Catch { }
    }
    Quit warning
}

/// What the log says of a failure: the error and its place. Never its data, nor a name its thrower wrote, which can hold the
/// question.
ClassMethod Failure(ex As %Exception.AbstractException) As %String
{
    Set what = $SELECT(ex.%IsA("%Exception.SystemException"): ex.Name, 1: $CLASSNAME(ex) _ " " _ ex.Code)
    Quit "The check for a patient's number in a question broke, so the question went on unchecked: " _ what _ " at " _ ex.Location
}

/// A question about a case as the model would get it: the case's identifiers taken out, in whatever way the text writes them
/// (Shutter.Util.ValueMatch). The patient's and the visit's always have a token by then (ModelView.Learn), so they count
/// before the first agent has read the case; any other counts once it has one.
ClassMethod AsSent(text As %String, case As Shutter.Store.Case) As %String [ Private ]
{
    For value = case.PatientId, case.EncounterId {
        Set value = $ZSTRIP(value, "<>W")
        Continue:'##class(Shutter.Store.CaseToken).Accepts("PID", value)
        Set patterns = ##class(Shutter.Util.ValueMatch).PatternsOf(value, "PID")
        For i = 1:1:$LISTLENGTH(patterns) {
            Do ##class(Shutter.Util.ValueMatch).Places(text, $LIST(patterns, i), .place)
            For n = place:-1:1 { Set $EXTRACT(text, $LIST(place(n), 1), $LIST(place(n), 2) - 1) = ";" }
        }
    }
    Quit ##class(Shutter.Util.ModelView).Tokenise(case, text)
}

/// Whether a text, its spaces and dashes made plain, holds what may be a patient's number.
ClassMethod Holds(text As %String, case As Shutter.Store.Case) As %Boolean [ Private ]
{
    If $ISOBJECT(case) {
        For value = case.PatientId, case.EncounterId, case.PriorPatientId, case.PriorEncounterId {
            Set pattern = ..Pattern(value, 1)
            If (pattern '= "") && $LOCATE(text, pattern) Return 1
        }
    }
    For pattern = ..#OWNID, ..#ADDRESS, ..#DATE, ..#STAMP, ..#TIME, ..#TELEPHONE {
        Set text = ##class(%Regex.Matcher).%New(pattern, text).ReplaceAll(";")
    }
    // Fewer than six digits left can't be an NHS number or a number of the site's shape: no case is read.
    If $LENGTH($ZSTRIP(text, "*E'N")) < 6 Quit 0
    Do ..Recent(.shapes, .ids, case)
    Set id = ""
    For {
        Set id = $ORDER(ids(id))
        Quit:id=""
        Set text = ##class(Shutter.Util.ModelView).ReplaceBounded(text, id, ";", 1)
    }
    If ..HoldsNHSNumber(text) Quit 1
    Set shape = ""
    For {
        Set shape = $ORDER(shapes(shape))
        Quit:shape=""
        If $LOCATE(text, ..Pattern(shape, 0)) Return 1
    }
    Quit 0
}

/// The pattern that finds a number as a whole token, in any letter case: up to three marks where its letters meet its digits
/// and where it has a mark itself. exact: its own digits, with one mark or none between those of a long number; else any
/// digits in their place. "" for a value that is no number: fewer than three letters and digits, or no digit.
ClassMethod Pattern(value As %String, exact As %Boolean) As %String [ Private ]
{
    Set digits = $LENGTH($ZSTRIP(value, "*E'N")), pattern = "", last = "", n = 0
    For i = 1:1:$LENGTH(value) {
        Set c = $EXTRACT(value, i), kind = $SELECT(c ? 1N: "digit", $MATCH(c, "\p{L}"): "letter", 1: "mark")
        If kind = "mark" Set:n last = kind Continue
        If n Set pattern = pattern _ $SELECT(last '= kind: "[^\p{L}\p{N}]{0,3}", (kind = "digit") && exact && (digits >= 6): "[ ./-]?", 1: "")
        Set pattern = pattern _ $SELECT((kind = "digit") && 'exact: "\d", 1: c), last = kind, n = n + 1
    }
    If (n < 3) || (digits = 0) Quit ""
    Quit "(?i)(?<![\p{L}\p{N}])" _ pattern _ "(?![\p{L}\p{N}])"
}

/// Whether a text holds an NHS number: ten digits with a right check digit, alone or in whole groups with up to three spaces,
/// hyphens or dots between. A letter against a group makes it part of something else, but for "NHS" in front.
ClassMethod HoldsNHSNumber(text As %String) As %Boolean [ Private ]
{
    Set runs = ##class(%Regex.Matcher).%New("(?i)((?<![\p{L}\p{N}])|(?<=NHS))\d+([ .-]{1,3}\d+)*(?![\p{L}\p{N}])", text)
    While runs.Locate() {
        Set groups = $ZSTRIP($TRANSLATE(runs.Group, ".-", "  "), "=W")
        For i = 1:1:$LENGTH(groups, " ") {
            Set number = ""
            For j = i:1:$LENGTH(groups, " ") {
                Set number = number _ $PIECE(groups, " ", j)
                Quit:$LENGTH(number)>9
            }
            If ##class(Shutter.Util.CaseReminder).LooksLikeNHSNumber(number) Return 1
        }
    }
    Quit 0
}

/// What the site's recent cases show: shapes(number), a 9 for every digit, for each patient's or visit's number that is
/// letters, then six digits or more; and ids(id) for the messages' own ids (control id, header and session), the case's too.
ClassMethod Recent(Output shapes, Output ids, case As Shutter.Store.Case = "", cases As %Integer = {..#CASES}, rows As %Integer = {..#ROWS})
{
    Kill shapes, ids
    If $ISOBJECT(case) {
        For id = case.SourceMessageId, case.SourceHeaderId, case.EnsSessionId, case.OriginHeaderId { If id '= "" Set ids($ZCONVERT(id, "U")) = "" }
    }
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP ? PatientId, EncounterId, PriorPatientId, PriorEncounterId, SourceMessageId, SourceHeaderId, EnsSessionId, OriginHeaderId FROM Shutter_Store.""Case"" ORDER BY ID DESC", rows)
    Set seen = 0
    While (seen < cases) && rs.%Next() {
        For i = 5:1:8 { If rs.%GetData(i) '= "" Set ids($ZCONVERT(rs.%GetData(i), "U")) = "" }
        Continue:rs.%GetData(1)=""
        Set seen = seen + 1
        For i = 1:1:4 {
            Set number = $ZCONVERT(rs.%GetData(i), "U")
            Continue:($LENGTH($ZSTRIP(number, "*E'N")) < 6)||'$MATCH(number, "\p{L}*[^\p{L}]*")
            Set shapes($TRANSLATE(number, "0123456789", "9999999999")) = "", numbers(number) = ""
        }
    }
    If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, "The recent cases could not be read")
    // A feed can use the patient's or the visit's number as the message's id: it is a patient's first.
    Set number = ""
    For {
        Set number = $ORDER(numbers(number))
        Quit:number=""
        Kill ids(number)
    }
}

}
