/// A mail adapter that sends nothing: each call is counted, with the state and transport the escalation row had at that moment,
/// which is what a restart in the middle of the send would find.
Class Shutter.Test.MailAdapter Extends EnsLib.EMail.OutboundAdapter
{

Property Row As %String;

Method SendMail(pMailMessage As %Net.MailMessage, Output pFailedRecipients As %ListOfDataTypes, pTempSuspend As %Boolean = 0) As %Status
{
    Set id = ..Row, state = "", transport = ""
    &sql(SELECT State, Transport INTO :state, :transport FROM Shutter_Store.Escalation WHERE ID = :id)
    Set ^||Shutter.TestMail($INCREMENT(^||Shutter.TestMail)) = state _ "/" _ transport
    Quit $$$OK
}

}
