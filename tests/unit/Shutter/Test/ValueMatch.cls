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
    For row = "9991001026|NHS|ADT_9991001026_001|9991001026", "9991001026|NHS|x9991001026y|9991001026", "9991001026|NHS|999 100 1026.|999 100 1026", "9991001026|NHS|(999) 100-1026|999) 100-1026", "9991001026|NHS|99910010267 and|99910010267", "9991001026|NHS|no 0009991001026|0009991001026", "9991001026|NHS|999%20100%201026|999%20100%201026", "9991001026|NHS|999----1001026|", "9991001026|NHS|9991001027|", "00412345|PID|412345_7|412345", "00412345|PID|V412345678|412345678", "70551|VISIT|x70551y|70551", "70551|VISIT|70,551|70,551", "70551|VISIT|0070551|0070551", "70551|VISIT|70:551|", "70551|VISIT|705510|", "A12|VISIT|bay A12.|A12", "A12|VISIT|A123|", "A12|VISIT|BA12|", "1026|VISIT|no_1026_|1026", "1026|VISIT|x1026|", "1026|VISIT|10261|", "MRN-1002|MRN|mrn: 1002|mrn: 1002", "MRN-1002|MRN|XMRN01002|MRN01002", "MRN-1002|MRN|MRN10021|", "MRN-1002|MRN|1002|", "MRN-100234|MRN|no 100234|100234", "LEWIS|NAME|Lewis2|Lewis", "LEWIS|NAME|a_LEWIS_b|LEWIS", "LEWIS|NAME|LEWISHAM|", "LI|NAME|LI, AN|LI", "LI|NAME|as li is|", "19800101|DOB|(19800101)|19800101", "19800101|DOB|198001011|", "1980-01-01|DOB|1980-01-01T08:20:00Z|" {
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

/// 4000 characters of zeros, alone, with marks between them, and with the value at their end: each of a value's patterns ends in
/// good time, for values that begin, end and are filled with zeros.
Method TestALongRowOfZerosIsQuick()
{
    Set zeros = $TRANSLATE($JUSTIFY("", 3980), " ", "0")
    For value = "00412345", "1000001", "90000000", "V0000001", "MRN-000100", "70551", "10001", "9991001026" {
        For text = zeros, $REPLACE(zeros, "0000", "0 - "), $REPLACE(zeros, "0000", "0%20"), zeros _ value, $EXTRACT(zeros, 1, 1990) _ value _ $EXTRACT(zeros, 1, 1990) {
            Set start = $ZHOROLOG, found = ..Found(value, "PID", text), took = $ZHOROLOG - start
            Do $$$AssertTrue(took < 1, value _ " in " _ $LENGTH(text) _ " characters: " _ $FNUMBER(took, "", 3) _ " s")
        }
    }
}

}
