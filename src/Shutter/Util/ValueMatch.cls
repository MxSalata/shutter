/// Where a value that a case knows stands in a text, however it is joined to other text, cased, padded with zeros or split by
/// marks: one matcher for the two ways anything of a case leaves IRIS, the model's view (Shutter.Util.ModelView) and the
/// published answers (Shutter.Publish.Answers). It says where; what stands in for a place is each caller's own. The regular
/// expressions are ICU's ($LOCATE).
Class Shutter.Util.ValueMatch Extends %RegisteredObject
{

/// What an escape writes in place of a character, and a character that is neither a letter nor a digit (nor one of the private
/// ones a caller puts where it has already hidden something): what may stand inside a number.
Parameter ESCAPE = "%[0-9A-Fa-f]{2}|\\u[0-9A-Fa-f]{4}|&#x?[0-9A-Fa-f]{1,6};|&(?:nbsp|quot|apos|lt|gt|amp);";

Parameter MARK = "[^A-Za-z0-9\uE000-\uF8FF]";

/// Where a digit run may start: not after another digit, unless those digits end a URL's or a JSON string's escape.
Parameter RUNSTART = "(?:(?<![0-9])|(?<=%[0-9A-Fa-f]{2})|(?<=\\u[0-9A-Fa-f]{4}))";

// ---- a quick look, before the patterns ----

/// What MayHold reads of a text: its letters in small, its digits in a row, and those again without the digits of its escapes.
ClassMethod Look(text As %String, Output look)
{
    Kill look
    Set look("low") = $ZCONVERT(text, "L"), look("bare") = $ZSTRIP(text, "*E", "", "0123456789"), look("plain") = look("bare")
    If $LOCATE(text, ..#ESCAPE) Set matcher = ##class(%Regex.Matcher).%New(..#ESCAPE, text), look("plain") = $ZSTRIP(matcher.ReplaceAll(" "), "*E", "", "0123456789")
}

/// Whether a text may hold a value. One whose digits (or, for a name, letters) aren't there in their order is passed over: a case
/// can name hundreds.
ClassMethod MayHold(ByRef look, value As %String) As %Boolean
{
    If value'?.E1N.E Quit look("low") [ $ZCONVERT(value, "L")
    Set core = ..Longest(value)
    Quit (look("bare") [ core) || (look("plain") [ core)
}

/// The longest of a value's runs of digits, its leading zeros dropped: every text that holds the value holds these in a row,
/// once what stands between digits is taken out.
ClassMethod Longest(value As %String) As %String [ Private ]
{
    Set longest = "", run = ""
    For i = 1:1:$LENGTH(value) + 1 {
        Set c = $EXTRACT(value, i)
        If c?1N Set run = run _ c Continue
        Set run = $ZSTRIP(run, "<", "0")
        If $LENGTH(run) > $LENGTH(longest) Set longest = run
        Set run = ""
    }
    Quit longest
}

/// A value's digits with the leading zeros dropped, to tell one number from another.
ClassMethod Digits(value As %String) As %String
{
    Quit $ZSTRIP($ZSTRIP(value, "*E", "", "0123456789"), "<", "0")
}

// ---- the patterns ----

/// Where a value starts and ends in a text, as one or two patterns: when in doubt it is hidden. Punctuation never matters,
/// so a file name, a control id, a path, a URL, JSON and XML all hide it, and nor does upper or lower case.
/// - Six digits or more: anywhere, with up to three marks or escapes of any kind between two digits ("(999) 100 1026",
///   "999,100,1026"), and with the rest of a longer run of digits around it.
/// - Fewer digits, five characters or more: next to letters, but not next to a digit, which makes another number. Five digits
///   may have one mark between two of them ("70,551"), other than a colon, which makes a time.
/// - Three or four characters: next to no letter or digit, or "A12" would be found in every digest.
/// - Letters and digits ("MRN-1002"): whatever stands between them; and the digits alone when there are five or more.
/// - Leading zeros may be more or fewer, fewer only when five digits or more are left, or letters stand before them.
/// - A name (no digit): next to no letter; one of two letters only as written. A birth date: next to no letter or digit.
ClassMethod PatternsOf(value As %String, kind As %String) As %List
{
    Set digits = $LENGTH($ZSTRIP(value, "*E", "", "0123456789")), size = $LENGTH($ZSTRIP(value, "*P")), edge = "[A-Za-z0-9]"
    If digits = 0 {
        Quit:$LENGTH(value)<3 $LISTBUILD("(?<![\p{L}0-9])" _ ..Quoted(value) _ "(?![\p{L}0-9])")
        Quit $LISTBUILD("(?i)(?<!\p{L})" _ ..Quoted(value) _ "(?!\p{L})")
    }
    If kind = "DOB" Quit $LISTBUILD("(?<!" _ edge _ ")" _ ..Quoted(value) _ "(?!" _ edge _ ")")
    // The value's runs of letters and of digits, whatever stands between them dropped.
    Set runs = "", was = "", run = ""
    For i = 1:1:$LENGTH(value) + 1 {
        Set c = $EXTRACT(value, i), is = $SELECT(c = "": "", c?1N: "N", c?1P: "", 1: "A")
        If (is '= was) && (run '= "") Set runs = runs _ $LISTBUILD(run), run = ""
        Set was = is
        If is '= "" Set run = run _ c
    }
    Set mark = "(?:" _ ..#ESCAPE _ "|" _ ..#MARK _ ")", gap = mark _ "{0,4}", group = $SELECT(digits > 5: mark _ "{0,3}", digits = 5: "[^A-Za-z0-9:\uE000-\uF8FF]?", 1: ""), body = "", longest = ""
    For r = 1:1:$LISTLENGTH(runs) {
        Set run = $LIST(runs, r)
        If run'?1.N { Set piece = ..Quoted(run) } Else { Set piece = ..RunPattern(run, $SELECT(r > 1: 3, 1: 5), group, (r = 1) && (digits > 5)) Set:$LENGTH(run)>$LENGTH(longest) longest = run }
        Set body = body _ $SELECT(r > 1: gap, 1: "") _ piece
    }
    Set first = $LIST(runs, 1)?1.N, last = $LIST(runs, *)?1.N
    Set left = $SELECT(first && (digits > 5): "[0-9]*", first && (size > 4): ..#RUNSTART, first: ..#RUNSTART _ "(?<![A-Za-z])", size > 4: "", 1: "(?<!" _ edge _ ")")
    Set right = $SELECT(last && (digits > 5): "[0-9]*", last && (size > 4): "(?![0-9])", size > 4: "", 1: "(?!" _ edge _ ")")
    Set out = $LISTBUILD("(?i)" _ left _ body _ right)
    If ($LISTLENGTH(runs) > 1) && ($LENGTH($ZSTRIP(longest, "<", "0")) > 4) {
        Set wide = $LENGTH($ZSTRIP(longest, "<", "0")) > 5
        Set out = out _ $LISTBUILD($SELECT(wide: "[0-9]*", 1: ..#RUNSTART) _ ..RunPattern(longest, 5, group, wide) _ $SELECT(wide: "[0-9]*", 1: "(?![0-9])"))
    }
    Quit out
}

/// A run of digits, with more leading zeros or, when that leaves enough of them, fewer; group is what may stand between two.
/// open is set when the pattern already begins with any digits: those take the zeros too, and two repeats that both match a
/// zero would try every way to share a long row of them.
ClassMethod RunPattern(run As %String, enough As %Integer, group As %String, open As %Boolean = 0) As %String [ Private ]
{
    Set core = $ZSTRIP(run, "<", "0"), out = $SELECT(open: "", 1: "0*")
    If $LENGTH(core) < enough Set core = run
    For i = 1:1:$LENGTH(core) { Set out = out _ $SELECT(i > 1: group, 1: "") _ $EXTRACT(core, i) }
    Quit out
}

/// Where a value stands as it is written, in any letter case, with nothing of another number at its ends: what one token can
/// stand for, and be turned back from.
/// - A number: a digit at its end is next to no digit, and three or four characters are next to no letter either.
/// - A name: next to no letter from A to Z; one of two letters only as written, and next to no digit.
/// - A birth date: next to no digit. An empty time after it, which a system adds to a date ("1980-01-01T00:00:00",
///   "19800101000000"), hides nothing; with a time of day it is no birth date, but the time of a message about a baby born then.
ClassMethod Written(value As %String, kind As %String) As %String
{
    If kind = "DOB" Quit "(?<![0-9])" _ ..Quoted(value) _ "(?:0{4}(?:0{2})?)?(?![0-9])(?![Tt](?!00:?00)[0-2][0-9]:?[0-5][0-9])"
    If value'?.E1N.E Quit $SELECT($LENGTH(value) < 3: "(?<![A-Za-z0-9])" _ ..Quoted(value) _ "(?![A-Za-z0-9])", 1: "(?i)(?<![A-Za-z])" _ ..Quoted(value) _ "(?![A-Za-z])")
    Set short = $LENGTH($ZSTRIP(value, "*P")) < 5, edge = "[A-Za-z0-9]"
    Set left = $SELECT($EXTRACT(value)?1N: ..#RUNSTART _ $SELECT(short: "(?<![A-Za-z])", 1: ""), short: "(?<!" _ edge _ ")", 1: "")
    Set right = $SELECT(short: "(?!" _ edge _ ")", $EXTRACT(value, *)?1N: "(?![0-9])", 1: "")
    Quit "(?i)" _ left _ ..Quoted(value) _ right
}

/// A text taken literally in a pattern.
ClassMethod Quoted(text As %String) As %String [ Private ]
{
    Quit "\Q" _ $REPLACE(text, "\E", "\E\\E\Q") _ "\E"
}

}
