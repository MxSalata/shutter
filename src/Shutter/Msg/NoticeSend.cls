/// One notice for Escalation Mail to send, when no alert could reach anybody (CONTRACTS 21.7). It names the receiver, case ids or
/// groups, counts and times, never a patient, a message or the receiver's words.
Class Shutter.Msg.NoticeSend Extends Ens.Request
{

/// The notice's number: Escalation Mail asks Shutter.Util.Notices whether it may still go, and tells it how it went.
Property Notice As %Integer;

/// The receiver's mail.to, comma-separated, each address checked by the site's mail rules.
Property ToAddr As %String(MAXLEN = 2000);

Property Subject As %String(MAXLEN = 300);

Property Body As %String(MAXLEN = 3000);

Storage Default
{
<Data name="NoticeSendDefaultData">
<Subscript>"NoticeSend"</Subscript>
<Value name="1">
<Value>Notice</Value>
</Value>
<Value name="2">
<Value>ToAddr</Value>
</Value>
<Value name="3">
<Value>Subject</Value>
</Value>
<Value name="4">
<Value>Body</Value>
</Value>
</Data>
<DefaultData>NoticeSendDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}
}
