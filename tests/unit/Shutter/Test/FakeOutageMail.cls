/// A stand-in for Outage Mailer (Shutter.Operation.OutageMail) for the unit tests: made with %New outside the production,
/// it keeps each email it hands over instead of queueing it, and refuses as many as Refuse says, as the engine does when the
/// target is not there. Not a test case: the runner leaves it alone.
Class Shutter.Test.FakeOutageMail Extends Shutter.Operation.OutageMail
{

/// What was handed over, one entry per email: "receiver|state|outage id|addresses".
Property Sent As list Of %String(MAXLEN = 1000);

/// The last email's text.
Property LastBody As %String(MAXLEN = "");

/// How many hand-overs to refuse before the next one passes.
Property Refuse As %Integer [ InitialExpression = 0 ];

Method SendRequestAsync(pTargetDispatchName As %String, pRequest As %Library.Persistent, pDescription As %String = "") As %Status
{
    If ..Refuse > 0 {
        Set ..Refuse = ..Refuse - 1
        Quit $$$ERROR($$$GeneralError, "refused by the test")
    }
    Do ..Sent.Insert($PIECE($PIECE(pRequest.Subject, "Shutter: ", 2), ", ", 1) _ "|" _ pRequest.State _ "|" _ pRequest.OutageId _ "|" _ pRequest.ToAddr)
    Set ..LastBody = pRequest.Body
    Quit $$$OK
}

}
