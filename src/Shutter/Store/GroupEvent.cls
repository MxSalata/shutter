/// One thing that happened to a group (CONTRACTS 21): it opened, a person acted on it, or it closed. Append only.
Class Shutter.Store.GroupEvent Extends %Persistent
{

Property GroupId As %Integer [ Required ];

Index GroupIdx On GroupId;

Property EventAt As %String(MAXLEN = 30);

/// opened, handled_by_hand, close_cases or closed.
Property Kind As %String(MAXLEN = 32);

Property Detail As %String(MAXLEN = 2000);

/// The person who acted, or the item that did.
Property Actor As %String(MAXLEN = 128);

/// Writes one event. A failure is the caller's to report.
ClassMethod Add(groupId As %String, kind As %String, detail As %String = "", by As %String = "") As %Status
{
    Set e = ..%New()
    Set e.GroupId = groupId, e.EventAt = ##class(Shutter.Util.Time).NowUTC(), e.Kind = kind
    Set e.Detail = $EXTRACT(detail, 1, 2000), e.Actor = by
    Quit e.%Save()
}

/// A group's events, oldest first: [ { "at", "kind", "detail", "by" } ].
ClassMethod Of(groupId As %String) As %DynamicArray
{
    Set out = []
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT EventAt, Kind, Detail, Actor FROM Shutter_Store.GroupEvent WHERE GroupId = ? ORDER BY ID", groupId)
    While rs.%Next() {
        Do out.%Push({"at": (rs.%Get("EventAt")), "kind": (rs.%Get("Kind")), "detail": (rs.%Get("Detail")), "by": (rs.%Get("Actor"))})
    }
    Quit out
}

Storage Default
{
<Data name="GroupEventDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>GroupId</Value>
</Value>
<Value name="3">
<Value>EventAt</Value>
</Value>
<Value name="4">
<Value>Kind</Value>
</Value>
<Value name="5">
<Value>Detail</Value>
</Value>
<Value name="6">
<Value>Actor</Value>
</Value>
</Data>
<DataLocation>^Shutter.Store.GroupEventD</DataLocation>
<DefaultData>GroupEventDefaultData</DefaultData>
<IdLocation>^Shutter.Store.GroupEventD</IdLocation>
<IndexLocation>^Shutter.Store.GroupEventI</IndexLocation>
<StreamLocation>^Shutter.Store.GroupEventS</StreamLocation>
<Type>%Storage.Persistent</Type>
}
}
