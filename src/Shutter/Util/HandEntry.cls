/// Records that a person typed a message's data in at the receiving system (CONTRACTS 21.9), in the ledger the outage resend
/// reads, so Shutter never offers that message again. In this build only the shape is here: nothing is offered, and a request
/// that asks for it is refused before anything is written.
Class Shutter.Util.HandEntry [ Abstract ]
{

Parameter INBUILD = 0;

/// Whether a case's hand close may carry the tick: {"offered", "why"}. Pure reads of the case and the ledger.
ClassMethod Offer(case As Shutter.Store.Case) As %DynamicObject
{
    Set o = {"why": "This build does not record it"}
    Do o.%Set("offered", 0, "boolean")
    Quit o
}

/// The tick on a case's hand close: writes the ledger row for the case's delivery. The HTTP status, with reply the error
/// object when it isn't "200 OK". Called before the case is closed, so a close never goes through without its record.
ClassMethod ForCase(case As Shutter.Store.Case, note As %String, by As %String, Output reply As %DynamicObject) As %String
{
    Set reply = {"error": "not_offered", "detail": "This build does not record that a message was typed in at the receiver"}
    Quit "409 Conflict"
}

/// One open message of a group, the act handled_by_hand. The same answer shape.
ClassMethod ForMember(group As Shutter.Store.Group, namespace As %String, headerId As %String, note As %String, by As %String, Output reply As %DynamicObject) As %String
{
    Set reply = {"error": "not_offered", "detail": "This build does not record that a message was typed in at the receiver"}
    Quit "409 Conflict"
}

}
