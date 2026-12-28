/// One message sent to a receiver whose application answers on a feed of its own (CONTRACTS 21.6), kept while its answer is
/// waited for and 7 days after. No body and no patient identifier. Written by Shutter.Util.AnswerIndex.
Class Shutter.Store.SentMessage Extends %Persistent
{

Property Receiver As %String(COLLATION = "EXACT", MAXLEN = 128) [ Required ];

Property Namespace As %String(COLLATION = "EXACT", MAXLEN = 64) [ Required ];

/// The delivery's header in the watched namespace.
Property HeaderId As %String(COLLATION = "EXACT", MAXLEN = 40) [ Required ];

Index HeaderIdx On (Namespace, HeaderId) [ Unique ];

Property BodyId As %String(MAXLEN = 40);

/// The delivery's session: a resend, edited or not, keeps it.
Property SessionId As %String(MAXLEN = 20);

Property ControlId As %String(COLLATION = "EXACT", MAXLEN = 200);

Index ControlIdx On (Receiver, ControlId);

/// MSH-9's first two parts, such as ORM^O01.
Property Type As %String(COLLATION = "EXACT", MAXLEN = 16);

Property CreatedAt As %String(MAXLEN = 30);

/// When the engine completed the delivery: the wait starts here.
Property SentAt As %String(MAXLEN = 30);

Property State As %String(MAXLEN = 12, VALUELIST = ",queued,waiting,confirmed,refused,overdue,gone") [ InitialExpression = "queued" ];

Index StateIdx On (Receiver, State, SentAt);

/// The messages of one type past their limit, and the times the answers took, read without the rows themselves.
Index TypeIdx On (Receiver, State, Type, SentAt) [ Data = WaitSeconds ];

/// Set when the engine ran this header again: an answer from before then is to the earlier run and does not settle this one.
Property NotBefore As %String(MAXLEN = 30);

Property AnsweredAt As %String(MAXLEN = 30);

Property AnswerHeaderId As %String(MAXLEN = 40);

Property WaitSeconds As %Integer;

Storage Default
{
<Data name="SentMessageDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>Receiver</Value>
</Value>
<Value name="3">
<Value>Namespace</Value>
</Value>
<Value name="4">
<Value>HeaderId</Value>
</Value>
<Value name="5">
<Value>BodyId</Value>
</Value>
<Value name="6">
<Value>SessionId</Value>
</Value>
<Value name="7">
<Value>ControlId</Value>
</Value>
<Value name="8">
<Value>Type</Value>
</Value>
<Value name="9">
<Value>CreatedAt</Value>
</Value>
<Value name="10">
<Value>SentAt</Value>
</Value>
<Value name="11">
<Value>State</Value>
</Value>
<Value name="12">
<Value>AnsweredAt</Value>
</Value>
<Value name="13">
<Value>AnswerHeaderId</Value>
</Value>
<Value name="14">
<Value>WaitSeconds</Value>
</Value>
<Value name="15">
<Value>NotBefore</Value>
</Value>
</Data>
<DataLocation>^Shutter.Store.SentMessageD</DataLocation>
<DefaultData>SentMessageDefaultData</DefaultData>
<IdLocation>^Shutter.Store.SentMessageD</IdLocation>
<IndexLocation>^Shutter.Store.SentMessageI</IndexLocation>
<StreamLocation>^Shutter.Store.SentMessageS</StreamLocation>
<Type>%Storage.Persistent</Type>
}
}
