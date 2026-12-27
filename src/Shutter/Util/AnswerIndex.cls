/// What was sent to a receiver whose application answers on a feed of its own, and what it answered (CONTRACTS 21.6). In this
/// build only the shape is here: INBUILD says whether anything acts on app_ack.
Class Shutter.Util.AnswerIndex [ Abstract ]
{

Parameter INBUILD = 0;

/// Group Watch's part "answers", with its own time budget over the receivers in turn.
ClassMethod Poll() As %Status
{
    Quit $$$OK
}

/// GET /answers: {"receivers": [ ... ]}, one entry per receiver whose app_ack is measure or on (CONTRACTS 21.6).
ClassMethod Report() As %DynamicObject
{
    Quit {"receivers": []}
}

/// The receivers whose watch has gone blind, for the notices and the Doctor: [{"receiver", "why"}].
ClassMethod CantJudge() As %DynamicArray
{
    Quit []
}

/// The sentences of a no_answer group's card, or an empty array for the ones Shutter.API.Groups has.
ClassMethod GroupWords(group As Shutter.Store.Group) As %DynamicArray
{
    Quit []
}

/// The Doctor's lines for this part, {} for none: the feed's settings, a watch gone blind, a second answer thrown away. No read of a watched namespace, since the Doctor may run in the
/// REST process.
ClassMethod Doctor() As %DynamicObject
{
    Quit {}
}

}
