/// Shutter.Util.Notices with the engine's side replaced: the profile, shadow mode, how long an approval waits, what a watched
/// namespace has, what was raised there and where an email goes. The cases, the groups and the notices are real rows, only this
/// test's, and its marks are its own, so the instance's own notices never mix with it.
Class Shutter.Test.FakeNotices Extends Shutter.Util.Notices
{

Parameter PART = "noticesUT";

ClassMethod Profile() As %DynamicObject
{
    Quit {}.%FromJSON(^||Notices("profile"))
}

ClassMethod Suppressed() As %Boolean
{
    Quit +$GET(^||Notices("shadow"))
}

ClassMethod WaitSeconds() As %Integer
{
    Quit $GET(^||Notices("wait"), 86400)
}

ClassMethod Waiting() As %DynamicObject
{
    Set all = ##super(), out = {}, it = all.%GetIterator()
    While it.%GetNext(.id, .one) { If $EXTRACT(id, 1, $LENGTH(^||Notices("cases"))) = ^||Notices("cases") Do out.%Set(id, one) }
    Quit out
}

ClassMethod OpenGroups() As %DynamicArray
{
    Set all = ##super(), out = [], it = all.%GetIterator()
    While it.%GetNext(, .one) { If one.receiver [ ^||Notices("receivers") Do out.%Push(one) }
    Quit out
}

ClassMethod CantJudge() As %DynamicArray
{
    Quit [].%FromJSON($GET(^||Notices("cantJudge"), "[]"))
}

/// The test's service runs in this namespace and stands for the one in the watched namespace.
ClassMethod DueFor(ns As %String) As %DynamicArray
{
    Quit ##super($SELECT(ns = $NAMESPACE: "UNITNS", 1: ns))
}

/// The namespaces the onboarding wired.
ClassMethod Onboarded() As %List
{
    Quit $GET(^||Notices("onboarded"))
}

ClassMethod Route(ns As %String, Output why As %String) As %String
{
    Set ^||Notices("asked") = $GET(^||Notices("asked")) _ $LISTBUILD(ns)
    Set why = $GET(^||Notices("why"))
    Quit:ns="" "mail"
    Quit $GET(^||Notices("route", ns), "alert")
}

ClassMethod Raised(ns As %String, from As %String, ByRef times As %String)
{
    Merge times = ^||Notices("raised", ns)
}

ClassMethod Post(number As %Integer, to As %String, subject As %String, body As %String) As %Status
{
    If $GET(^||Notices("postError")) '= "" Quit $$$ERROR($$$GeneralError, ^||Notices("postError"))
    Set ^||Notices("mail", $INCREMENT(^||Notices("mail"))) = $LISTBUILD(number, to, subject, body)
    Quit $$$OK
}

}
