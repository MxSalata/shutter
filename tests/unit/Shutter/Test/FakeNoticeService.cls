/// The service that raises notices in a watched production, asking Shutter.Test.FakeNotices, and keeping its alerts here. It
/// stops right after an alert, before anything is remembered of it, as often as ^||Notices("crash") says.
Class Shutter.Test.FakeNoticeService Extends Shutter.Intake.NoticeService
{

Parameter ASKS = "Shutter.Test.FakeNotices";

Method SendAlert(pAlertRequest As Ens.AlertRequest) As %Status
{
    Set ^||Notices("alerts", $INCREMENT(^||Notices("alerts"))) = $LISTBUILD(pAlertRequest.SourceConfigName, pAlertRequest.AlertText)
    If $GET(^||Notices("crash")) {
        Set ^||Notices("crash") = ^||Notices("crash") - 1
        Throw ##class(%Exception.General).%New("the job ended")
    }
    Quit $$$OK
}

}
