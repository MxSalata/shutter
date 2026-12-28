/// What is left to read after Shutter was stopped for a day: so many messages that Lab Out sent and the laboratory took, each with the
/// AA its application gave on the feed. Written straight into the message store as the engine would leave them, since sending
/// a hundred thousand takes the better part of an hour.
Class AnsSite.Backlog [ Abstract ]
{

/// prefix: how their control ids begin. Returns "ok".
ClassMethod Make(count As %Integer, prefix As %String) As %String
{
    Set end = $CHAR(13)
    For i = 1:1:count {
        Set id = prefix _ i
        Do ..One("Orders In", "Lab Out", "MSH|^~\&|ORDERS|HOSP|LAB|HOSP|20261105000000||ORM^O01^ORM_O01|" _ id _ "|P|2.5.1" _ end _ "PID|1||MRN" _ id _ "^^^HOSP^MR||SYNTH^" _ id _ "||19751120|F" _ end _ "PV1|1|I|WARD-A^BAY1^01^HOSP||||||||||||||||ENC-" _ id _ end _ "ORC|NW|" _ id _ end _ "OBR|1|" _ id _ "||FBC^Full blood count^L" _ end)
        Do ..One("Lab ACK In", "Lab Answers", "MSH|^~\&|LAB|HOSP|ORDERS|HOSP|20261105000000||ACK|A" _ id _ "|P|2.5.1" _ end _ "MSA|AA|" _ id _ end)
    }
    Quit "ok"
}

ClassMethod One(from As %String, to As %String, text As %String)
{
    Set message = ##class(EnsLib.HL7.Message).ImportFromString(text, .sc)
    $$$ThrowOnError(sc)
    $$$ThrowOnError(message.%Save())
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.SourceConfigName = from, h.TargetConfigName = to, h.SourceBusinessType = 1, h.Status = 9
    Set h.MessageBodyClassName = "EnsLib.HL7.Message", h.MessageBodyId = message.%Id()
    Set (h.TimeCreated, h.TimeProcessed) = $ZDATETIME($ZTIMESTAMP, 3, 1, 3)
    $$$ThrowOnError(h.%Save())
    Set h.SessionId = h.%Id()
    $$$ThrowOnError(h.%Save())
}

}
