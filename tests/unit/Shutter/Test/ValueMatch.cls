/// Where a value that a case knows stands in a text (Shutter.Util.ValueMatch), the one matcher of the model's view and of the
/// published answers: how each kind of value is found, what is another number or word, and that a hard text costs no more
/// than another. What each caller puts in its place is in their own tests (Shutter.Test.ModelView, Shutter.Test.Publish).
Class Shutter.Test.ValueMatch Extends %UnitTest.TestCase
{

/// What the first of a value's patterns to match finds in a text, "" for none.
Method Found(value As %String, kind As %String, text As %String) As %String
{
    Set patterns = ##class(Shutter.Util.ValueMatch).PatternsOf(value, kind), found = ""
    For p = 1:1:$LISTLENGTH(patterns) { Quit:$LOCATE(text, $LIST(patterns, p), 1, after, found) }
    Quit found
}

/// Each row: the value, its kind, a text, and what of the text is taken for the value.
Method TestWhereEachKindOfValueStands()
{
    Kill look
    For row = "9991001026|NHS|ADT_9991001026_001|9991001026", "9991001026|NHS|x9991001026y|9991001026", "9991001026|NHS|999 100 1026.|999 100 1026", "9991001026|NHS|(999) 100-1026|999) 100-1026", "9991001026|NHS|99910010267 and|99910010267", "9991001026|NHS|no 0009991001026|0009991001026", "9991001026|NHS|999%20100%201026|999%20100%201026", "9991001026|NHS|999----1001026|", "9991001026|NHS|9991001027|", "00412345|PID|412345_7|412345", "00412345|PID|V412345678|412345678", "70551|VISIT|x70551y|70551", "70551|VISIT|70,551|70,551", "70551|VISIT|0070551|0070551", "70551|VISIT|70:551|", "70551|VISIT|705510|", "A12|VISIT|bay A12.|A12", "A12|VISIT|A123|", "A12|VISIT|BA12|", "1026|VISIT|no_1026_|1026", "1026|VISIT|x1026|", "1026|VISIT|10261|", "MRN-1002|MRN|mrn: 1002|mrn: 1002", "MRN-1002|MRN|XMRN01002|MRN01002", "MRN-1002|MRN|MRN10021|", "MRN-1002|MRN|1002|", "MRN-100234|MRN|no 100234|100234", "9991001026|NHS|999%100%1026|999%100%1026", "9991001026|NHS|999%20100%1026 now|999%20100%1026", "9991001026|NHS|999&#100;1026;|999&#100;1026", "93931026|PID|(9%3931026)|9%3931026", "99920100|PID|999%2020100|999%2020100", "99920100|PID|999%20100|999%20100", "MRN-1002|MRN|mrn%1002|mrn%1002", "MRN-10025678|MRN|MRN%010025678.|MRN%010025678", "12B45678C|PID|12%B4567%8C|12%B4567%8C", "9992010026|PID|2026-10-15%2008:20 to 10:20%20|", "LEWIS|NAME|Lewis2|Lewis", "LEWIS|NAME|a_LEWIS_b|LEWIS", "LEWIS|NAME|LEWISHAM|", "LI|NAME|LI, AN|LI", "LI|NAME|as li is|", "19800101|DOB|(19800101)|19800101", "19800101|DOB|198001011|", "1980-01-01|DOB|1980-01-01T08:20:00Z|" {
        Set value = $PIECE(row, "|", 1), kind = $PIECE(row, "|", 2), text = $PIECE(row, "|", 3), want = $PIECE(row, "|", 4)
        Do $$$AssertEquals(..Found(value, kind, text), want, value _ " in '" _ text _ "'")
        // The quick look before the patterns never passes over a text they would find it in.
        Do ##class(Shutter.Util.ValueMatch).Look(text, .look)
        If want '= "" Do $$$AssertTrue(##class(Shutter.Util.ValueMatch).MayHold(.look, value), "and the quick look sees it")
    }
    Do ##class(Shutter.Util.ValueMatch).Look("HTTP 503 at 08:20", .look)
    For value = "9991001026", "MRN-1002", "LEWIS" { Do $$$AssertNotTrue(##class(Shutter.Util.ValueMatch).MayHold(.look, value), "a text with nothing of " _ value _ " costs no pattern") }
}

/// A value as it is written, in any letter case, with nothing of another number at its ends: what a token can stand for.
Method TestWhereAValueStandsAsItIsWritten()
{
    For row = "9991001026|NHS|x9991001026_1|9991001026", "9991001026|NHS|a%209991001026%20b|9991001026", "9991001026|NHS|99910010267|", "9991001026|NHS|999 100 1026|", "MRN9003|MRN|adt_mrn9003.|mrn9003", "MRN9003|MRN|MRN90031|", "1026|VISIT|-1026-|1026", "1026|VISIT|x1026|", "O'BRIEN|NAME|O'Brien2|O'Brien", "ANNE|NAME|JOANNE|", "LI|NAME|li|", "19800101|DOB|DOB19800101|19800101", "19800101|DOB|19800101000000|19800101000000", "19800101|DOB|19800101082000|", "1980-01-01|DOB|1980-01-01T00:00:00|1980-01-01", "1980-01-01|DOB|1980-01-01T08:20:00Z|" {
        Set value = $PIECE(row, "|", 1), kind = $PIECE(row, "|", 2), text = $PIECE(row, "|", 3), want = $PIECE(row, "|", 4), found = ""
        Set at = $LOCATE(text, ##class(Shutter.Util.ValueMatch).Written(value, kind), 1, after, found)
        Do $$$AssertEquals($SELECT(at = 0: "", 1: found), want, value _ " in '" _ text _ "'")
    }
}

/// 4000 characters of one digit, alone, with marks between them, and with the value at their end: each of a value's patterns ends
/// in good time, for values that begin, end and are filled with that digit.
Method TestALongRowOfOneDigitIsQuick()
{
    Set values(0) = $LISTBUILD("00412345", "1000001", "90000000", "V0000001", "MRN-000100", "70551", "10001", "9991001026")
    Set values(9) = $LISTBUILD("9999999991", "1999999", "V9999991", "MRN-999999991", "99991", "9991001026")
    For digit = 0, 9 {
        Set row = $TRANSLATE($JUSTIFY("", 3980), " ", digit), four = $EXTRACT(row, 1, 4)
        For v = 1:1:$LISTLENGTH(values(digit)) {
            Set value = $LIST(values(digit), v)
            For text = row, $REPLACE(row, four, digit _ " - "), $REPLACE(row, four, digit _ "%20"), row _ value, $EXTRACT(row, 1, 1990) _ value _ $EXTRACT(row, 1, 1990) {
                Set start = $ZHOROLOG, found = ..Found(value, "PID", text), took = $ZHOROLOG - start
                Do $$$AssertTrue(took < 0.5, value _ " in " _ $LENGTH(text) _ " characters of " _ digit _ ": " _ $FNUMBER(took, "", 3) _ " s")
            }
        }
    }
}

/// A message can hold the text that is the worst for its own number. "%39" before the digits 39 is a character written as an escape,
/// or a percent sign and two digits of the number, and a pattern that tries both at each one takes three times as long for every two
/// digits more. So a number of any length is looked for in good time, in a text that lacks its last digit, and where that comes at last.
Method TestTheWorstTextForANumberEndsInGoodTime()
{
    For size = 21, 27, 41, 81, 199 {
        For shape = "39", "3A", "99", "each pair twice" {
            Set value = "", text = ""
            For i = 1:2:size - 1 {
                Set two = $SELECT($LENGTH(shape) = 2: shape, 1: $TRANSLATE(10 + ((i * 37) # 89), 1, 2))
                Set value = value _ two, text = text _ "%" _ two _ "%" _ two
            }
            For end = "", "1" {
                Set start = $ZHOROLOG, found = ..Found(value _ 1, "PID", text _ end), took = $ZHOROLOG - start
                Do $$$AssertTrue(took < 0.5, size _ " characters, " _ shape _ $SELECT(end = "": "", 1: ", all there") _ ": " _ $FNUMBER(took, "", 3) _ " s")
                // The next one would take minutes, and the last ones years.
                Return:took>0.5
                Do $$$AssertEquals(found '= "", end = 1, "and " _ $SELECT(end = "": "not ", 1: "") _ "found")
            }
        }
    }
}

/// A text with each place of a value taken out.
Method Without(value As %String, text As %String) As %String
{
    Set patterns = ##class(Shutter.Util.ValueMatch).PatternsOf(value, "PID")
    For p = 1:1:$LISTLENGTH(patterns) {
        Set pos = 1
        For {
            Set at = $LOCATE(text, $LIST(patterns, p), pos, after)
            Quit:at=0
            Set text = $EXTRACT(text, 1, at - 1) _ $CHAR(57344) _ $EXTRACT(text, after, *), pos = at + 1
        }
    }
    Quit text
}

/// A text with several escapes can be read in as many ways as they can be combined, each as a character or as a mark and two digits.
/// Whichever of them holds the value, nothing of it is left: on 3000 texts made of a number's digits and of what may stand between
/// them, against a pattern that tries every way. The same texts every time.
Method TestNoReadingOfATextHoldsTheValueAfterwards()
{
    Set mark = "(?:" _ ##class(Shutter.Util.ValueMatch).#ESCAPE _ "|" _ ##class(Shutter.Util.ValueMatch).#MARK _ "){0,3}"
    Set between = $LISTBUILD("", "", "", "", "", "", "", "", "%", "%", "%", " ", "-", "%20", "%39", "%93", "%39", "&#", "&#39;", "&#x39;", "%2C", "9", "39"), seed = 20261228, bad = 0, some = "", held = 0
    For value = "93931026", "3939391", "39203920", "9991001026", "99999999", "00392039" {
        Set all = ""
        For i = 1:1:$LENGTH(value) { Set all = all _ $SELECT(i > 1: mark, 1: "") _ $EXTRACT(value, i) }
        For n = 1:1:500 {
            Set text = ""
            For i = 1:1:$LENGTH(value) {
                Set seed = (seed * 16807) # 2147483647, text = text _ $LIST(between, ((seed \ 64) # $LISTLENGTH(between)) + 1) _ $EXTRACT(value, i)
                Set seed = (seed * 16807) # 2147483647 If (seed \ 64) # 12 = 0 Set text = text _ $LIST(between, ((seed \ 1024) # $LISTLENGTH(between)) + 1)
            }
            Continue:'$LOCATE(text,all)
            Set held = held + 1, left = ..Without(value, text), why = ""
            If $LOCATE(left, all, 1, , found) Set why = "leaves " _ found
            Do ##class(Shutter.Util.ValueMatch).Look(text, .look)
            If '##class(Shutter.Util.ValueMatch).MayHold(.look, value) Set why = why _ " and the quick look passes over it"
            If why '= "" Set bad = bad + 1 If bad < 9 Set some = some _ " || " _ value _ " in " _ text _ " " _ why
        }
    }
    Do $$$AssertEquals(bad, 0, "of " _ held _ " texts that hold the value" _ some)
    Do $$$AssertTrue(held > 1000, "enough of them do: " _ held)
}

}
