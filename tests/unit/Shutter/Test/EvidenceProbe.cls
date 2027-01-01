/// Reaches the evidence operation's private building of a case's operation, for <class>Shutter.Test.EdgeRows</class>, and its reader of
/// a patient's number, for <class>Shutter.Test.ManyIdentifiers</class>. It's never added to a production.
Class Shutter.Test.EvidenceProbe Extends Shutter.Operation.Evidence
{

Method OperationFor(case As Shutter.Store.Case) As %DynamicObject
{
    Quit ..OperationOf(case)
}

Method Identifier(seg As EnsLib.HL7.Segment, field As %Integer) As %String
{
    Quit ..CXIdentifier(seg, field)
}

}
