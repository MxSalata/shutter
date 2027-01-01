/// The REST API answers in English whatever language the browser asks for, IRIS's own errors in an answer included: until 1.6.1 somebody
/// who signed in with a browser set to German read "The API service is not running: FEHLER ...".
Class Shutter.Test.AnswerLanguage Extends %UnitTest.TestCase
{

/// The language of this process, which a response's language changes.
Property Spoken As %String;

Method OnBeforeOneTest() As %Status
{
    Set ..Spoken = ##class(%Library.MessageDictionary).GetSessionLanguage()
    Quit $$$OK
}

Method OnAfterOneTest() As %Status
{
    Do ##class(%Library.MessageDictionary).SetSessionLanguage(..Spoken)
    Quit $$$OK
}

/// One of IRIS's own errors as a route words it, where IRIS has given the response the browser's language; dispatched: after what runs
/// ahead of every route.
ClassMethod Worded(language As %String, dispatched As %Boolean) As %String
{
    New %response
    Set %response = ##class(%CSP.Response).%New(), %response.Language = language
    If dispatched Do ##class(Shutter.API.Dispatch).OnPreDispatch("/cases", "GET", .continue) Quit:'continue "stopped"
    Quit $SYSTEM.Status.GetErrorText($SYSTEM.Status.Error(5351, "Made.Up"))
}

Method TestEnglishForEveryBrowser()
{
    Set english = $SYSTEM.Status.GetErrorText($SYSTEM.Status.Error(5351, "Made.Up"), "en")
    Do $$$AssertTrue($EXTRACT(english, 1, 11) = "ERROR #5351", english)
    For language = "en", "de", "ja", "fr" {
        Do:language'="en" $$$AssertNotEquals(..Worded(language, 0), english, "IRIS by itself words it in '" _ language _ "'")
        Do $$$AssertEquals(..Worded(language, 1), english, "an answer to a browser in '" _ language _ "'")
    }
}

}
