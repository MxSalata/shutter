/// What Shutter last told the site about one subject (CONTRACTS 21.7), so a restart sends nothing twice and a growing group can
/// be told again. The text names a receiver, case ids, counts and times, never a patient. Written by Shutter.Util.Notices alone.
/// Subjects told together share one alert or one email: the same Number, Text and times.
Class Shutter.Store.Notice Extends %Persistent
{

/// approval_waiting, approval_expiring, no_case, no_answer, cause or cant_judge.
Property Event As %String(MAXLEN = 24, VALUELIST = ",approval_waiting,approval_expiring,no_case,no_answer,cause,cant_judge") [ Required ];

/// What it is about: "case:" and the case id, "group:" and the group id, or "receiver:" and the name.
Property Subject As %String(COLLATION = "EXACT", MAXLEN = 150) [ Required ];

Index SubjectIdx On (Event, Subject) [ Unique ];

/// As the site profile names it; empty for a name it does not list, which can be a caller's words.
Property Receiver As %String(COLLATION = "EXACT", MAXLEN = 128);

/// The watched namespace whose alert process hears it; the service of that namespace reads its rows alone.
Property Namespace As %String(COLLATION = "EXACT", MAXLEN = 64);

/// due (nobody told yet), mailing (handed to Escalation Mail, which has not answered), raised (the service raised it in the
/// watched production), mailed, not_sent, or noted: it was open when notices were switched on, so nobody was told.
Property State As %String(MAXLEN = 12, VALUELIST = ",due,mailing,raised,mailed,not_sent,noted") [ InitialExpression = "due" ];

Index StateIdx On (Namespace, State);

/// The notice's number, at the end of its text: how an alert in the watched production is known to be this one. Counted up, and
/// started again by a reset, so it is always read with DueAt.
Property Number As %Integer;

Index NumberIdx On Number;

/// alert or mail: the route it takes. none: it had no address to go to, and goes once the profile has one.
Property Route As %String(MAXLEN = 8);

Property Text As %String(MAXLEN = 1000);

Property DueAt As %String(MAXLEN = 30);

/// When it was raised or mailed; while mailing, when it was handed over.
Property SentAt As %String(MAXLEN = 30);

/// For an approval: when this wait began, so a later wait of the same case is told anew.
Property Since As %String(MAXLEN = 30);

/// The group's open messages when it was last told or noted.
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
<Value name="13">
<Value>Number</Value>
</Value>
<Value name="14">
<Value>Since</Value>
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
