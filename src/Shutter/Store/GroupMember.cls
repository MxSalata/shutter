/// One message of a group (CONTRACTS 21). It holds ids, codes and times, never a patient identifier or the receiver's free
/// text: both stay on the case and in the engine's own message. Written by Shutter.Store.Group only, so the counts follow;
/// Seen is the exception, set by Note.
Class Shutter.Store.GroupMember Extends %Persistent
{

Property GroupId As %Integer [ Required ];

/// The message, by the delivery's own header in the watched namespace: the header the resend set asks about.
Property Namespace As %String(COLLATION = "EXACT", MAXLEN = 64) [ Required ];

Property HeaderId As %String(COLLATION = "EXACT", MAXLEN = 40) [ Required ];

Index MessageIdx On (GroupId, Namespace, HeaderId) [ Unique ];

Index HeaderIdx On (Namespace, HeaderId);

Index StateIdx On (GroupId, State);

/// MSH-10.
Property ControlId As %String(COLLATION = "EXACT", MAXLEN = 200);

/// The case of the message, by its public id, when it has one.
Property CaseId As %String(MAXLEN = 32);

Index CaseIdx On CaseId;

/// When it was sent or failed, UTC.
Property At As %String(MAXLEN = 30);

/// The receiver's refusal code, cut at 40 characters.
Property Code As %String(MAXLEN = 40);

/// What Shutter saw about the patient's registrations: JSON {"word", "headerId", "at", "since", "secondHeaderId", "secondAt"},
/// ids and times only.
Property Seen As %String(MAXLEN = 1000);

Property State As %String(MAXLEN = 20, VALUELIST = ",open,answered_late,refused_later,handled_by_hand,closed") [ InitialExpression = "open" ];

/// Who or what moved it, and when.
Property By As %String(MAXLEN = 128);

Property StateAt As %String(MAXLEN = 30);

/// The row of a message in a group, or "".
ClassMethod IdOf(groupId As %String, namespace As %String, headerId As %String) As %String
{
    Set id = ""
    &sql(SELECT ID INTO :id FROM Shutter_Store.GroupMember WHERE GroupId = :groupId AND Namespace = :namespace AND HeaderId = :headerId)
    Quit $SELECT(SQLCODE = 0: id, 1: "")
}

/// Records what was seen about the message's patient. It moves no count and no version; the number of notes on the group's messages says
/// that what its card counted of them is out of date (Group.Counts).
ClassMethod Note(memberId As %String, seen As %DynamicObject) As %Status
{
    Set m = ..%OpenId(memberId)
    If '$ISOBJECT(m) Quit $$$ERROR($$$GeneralError, "No group message " _ memberId)
    Set sc = m.%Reload()
    Quit:$$$ISERR(sc) sc
    Set m.Seen = $SELECT($ISOBJECT(seen): seen.%ToJSON(), 1: "")
    Set sc = m.%Save()
    If $$$ISOK(sc), $INCREMENT(^Shutter.Group("noted", m.GroupId))
    Quit sc
}

Storage Default
{
<Data name="GroupMemberDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>GroupId</Value>
</Value>
<Value name="3">
<Value>Namespace</Value>
</Value>
<Value name="4">
<Value>HeaderId</Value>
</Value>
<Value name="5">
<Value>ControlId</Value>
</Value>
<Value name="6">
<Value>CaseId</Value>
</Value>
<Value name="7">
<Value>At</Value>
</Value>
<Value name="8">
<Value>Code</Value>
</Value>
<Value name="9">
<Value>Seen</Value>
</Value>
<Value name="10">
<Value>State</Value>
</Value>
<Value name="11">
<Value>By</Value>
</Value>
<Value name="12">
<Value>StateAt</Value>
</Value>
</Data>
<DataLocation>^Shutter.Store.GroupMemberD</DataLocation>
<DefaultData>GroupMemberDefaultData</DefaultData>
<IdLocation>^Shutter.Store.GroupMemberD</IdLocation>
<IndexLocation>^Shutter.Store.GroupMemberI</IndexLocation>
<StreamLocation>^Shutter.Store.GroupMemberS</StreamLocation>
<Type>%Storage.Persistent</Type>
}
}
