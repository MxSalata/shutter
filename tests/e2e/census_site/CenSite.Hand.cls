/// A way in with no adapter: the check has the production send what it gives it, as a process of the site's own would.
Class CenSite.Hand Extends Ens.BusinessService
{
/// The item it goes to, set by the caller.
Property Target As %String(MAXLEN = 128);

Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
    Quit ..SendRequestSync(..Target, pInput, .pOutput, 30)
}
}
