/// What Shutter last told the site about one subject (CONTRACTS 21.7), so a restart sends nothing twice and a growing group can
/// be told again. The text names a receiver, case ids, counts and times, never a patient. Written by Shutter.Util.Notices.
Class Shutter.Store.Notice Extends %Persistent
{

/// approval_waiting, approval_expiring, no_case, no_answer, cause or cant_judge.
Property Event As %String(MAXLEN = 24, VALUELIST = ",approval_waiting,approval_expiring,no_case,no_answer,cause,cant_judge") [ Required ];

/// What it is about: "case:" and the case id, "group:" and the group id, or "receiver:" and the name.
Property Subject As %String(COLLATION = "EXACT", MAXLEN = 150) [ Required ];

Index SubjectIdx On (Event, Subject) [ Unique ];

Property Receiver As %String(COLLATION = "EXACT", MAXLEN = 128);

/// The watched namespace whose alert process hears it; the service of that namespace reads its rows alone.
Property Namespace As %String(COLLATION = "EXACT", MAXLEN = 64);

/// due (nobody told yet), raised (the service raised it in the watched production), mailed or not_sent.
Property State As %String(MAXLEN = 12, VALUELIST = ",due,raised,mailed,not_sent") [ InitialExpression = "due" ];

Index StateIdx On (Namespace, State);

/// alert or mail: the route chosen when it became due.
Property Route As %String(MAXLEN = 8);

Property Text As %String(MAXLEN = 1000);

Property DueAt As %String(MAXLEN = 30);

Property SentAt As %String(MAXLEN = 30);

/// The group's open messages when it was last told.
Property CountThen As %Integer;

/// Why nobody could be told.
Property Problem As %String(MAXLEN = 500);

Storage Default
{
<Data name="NoticeDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>Event</Value>
</Value>
<Value name="3">
<Value>Subject</Value>
</Value>
<Value name="4">
<Value>Receiver</Value>
</Value>
<Value name="5">
<Value>Namespace</Value>
</Value>
<Value name="6">
<Value>State</Value>
</Value>
<Value name="7">
<Value>Route</Value>
</Value>
<Value name="8">
<Value>Text</Value>
</Value>
<Value name="9">
<Value>DueAt</Value>
</Value>
<Value name="10">
<Value>SentAt</Value>
</Value>
<Value name="11">
<Value>CountThen</Value>
</Value>
<Value name="12">
<Value>Problem</Value>
</Value>
</Data>
<DataLocation>^Shutter.Store.NoticeD</DataLocation>
<DefaultData>NoticeDefaultData</DefaultData>
<IdLocation>^Shutter.Store.NoticeD</IdLocation>
<IndexLocation>^Shutter.Store.NoticeI</IndexLocation>
<StreamLocation>^Shutter.Store.NoticeS</StreamLocation>
<Type>%Storage.Persistent</Type>
}
}
