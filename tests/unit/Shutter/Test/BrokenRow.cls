/// A stored row whose data is no list, for the tests of a read that breaks off part way: the SQL read that comes to it ends there
/// with SQLCODE -400, and its loop ends as it does after the last row. The rows are put back as they were before anything else
/// is taken away.
Class Shutter.Test.BrokenRow Extends %RegisteredObject
{

Property Kept As %String [ MultiDimensional ];

/// Breaks the row id of the global a class keeps its data in.
Method Break(class As %String, id As %String)
{
    Set global = $CASE(class, "Ens.MessageHeader": "^Ens.MessageHeaderD", "EnsLib.HL7.Message": "^EnsLib.H.MessageD", : "^" _ class _ "D")
    Set ..Kept(global, id) = @global@(id), @global@(id) = "broken"
}

Method PutBack()
{
    Set global = ""
    For {
        Set global = $ORDER(..Kept(global)) Quit:global=""
        Set id = ""
        For { Set id = $ORDER(..Kept(global, id), 1, was) Quit:id=""  Set @global@(id) = was }
    }
    Kill ..Kept
}

}
