/// Tells the site's own alert process, or an address where there is none, that something waits (CONTRACTS 21.7). In this build
/// only the shape is here: INBUILD says whether anything acts on notices.
Class Shutter.Util.Notices [ Abstract ]
{

Parameter INBUILD = 0;

/// Group Watch's part "notices".
ClassMethod Poll() As %Status
{
    Quit $$$OK
}

}
