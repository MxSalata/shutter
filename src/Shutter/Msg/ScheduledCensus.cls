/// Group Watch's request to the Failure Census item (docs/CONTRACTS.md, 21.8): one window of the census on a schedule, for one
/// receiver, or for a watched namespace when it names no receiver. No route sends one.
Class Shutter.Msg.ScheduledCensus Extends Ens.Request
{

/// The receiver as the site profile names it; empty for the namespace's own window (its forwards and its routers).
Property Receiver As %String(MAXLEN = 128);

Property Namespace As %String(MAXLEN = 64);

/// The receiver's item in that namespace.
Property Item As %String(MAXLEN = 128);

/// ISO UTC, from inclusive and to exclusive.
Property FromUTC As %String(MAXLEN = 30);

Property ToUTC As %String(MAXLEN = 30);

Storage Default
{
<Data name="ScheduledCensusDefaultData">
<Subscript>"ScheduledCensus"</Subscript>
<Value name="1">
<Value>Receiver</Value>
</Value>
<Value name="2">
<Value>Namespace</Value>
</Value>
<Value name="3">
<Value>Item</Value>
</Value>
<Value name="4">
<Value>FromUTC</Value>
</Value>
<Value name="5">
<Value>ToUTC</Value>
</Value>
</Data>
<DefaultData>ScheduledCensusDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}
}
