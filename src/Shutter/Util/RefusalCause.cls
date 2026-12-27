/// The site's words for why a receiver refused (CONTRACTS 21.5): matches a refusal to a rule of the receiver's refusal_causes and
/// puts refused cases into groups. In this build only the shape is here: INBUILD says whether anything acts on the setting.
Class Shutter.Util.RefusalCause [ Abstract ]
{

Parameter INBUILD = 0;

/// Group Watch's part "causes".
ClassMethod Poll() As %Status
{
    Quit $$$OK
}

/// The sentences of a cause group's card, or an empty array for the ones Shutter.API.Groups has.
ClassMethod GroupWords(group As Shutter.Store.Group) As %DynamicArray
{
    Quit []
}

/// The Doctor's lines for this part, {} for none: a site with no rule, a receiver with many refusals no rule matched. No read of a watched namespace, since the Doctor may run in the
/// REST process.
ClassMethod Doctor() As %DynamicObject
{
    Quit {}
}

}
