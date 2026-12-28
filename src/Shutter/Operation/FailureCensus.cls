/// Runs the failure coverage census in a production job, which may read a watched namespace where the REST caller's role need
/// not (docs/CONTRACTS.md, section 19). It takes a registered receiver and a window, from a person's request, or from Group Watch
/// for the census on a schedule (21.8). An observer: it writes only its own run and rows and, on the schedule, the groups of
/// what has no case, and nothing here opens or closes a case or sends a message anywhere.
Class Shutter.Operation.FailureCensus Extends Ens.BusinessOperation
{

Parameter INVOCATION = "Queue";

Method OnCensus(request As Shutter.Msg.CensusRequest, Output response As Shutter.Msg.CensusAnswer) As %Status
{
    Set response = ##class(Shutter.Msg.CensusAnswer).%New()
    Set sc = ##class(Shutter.Util.FailureCensus).Run(request.Receiver, request.FromUTC, request.ToUTC, request.RequestedBy, .run, .refused)
    If $ISOBJECT($GET(run)) Set response.RunId = run.RunId
    If $GET(refused) '= "" Set response.Error = refused
    If $$$ISERR(sc) Set response.Error = $SYSTEM.Status.GetErrorText(sc)
    Quit $$$OK
}

/// One window on the schedule. How it went is in the census's own marks, which the Doctor and the Incidents page read.
Method OnScheduled(request As Shutter.Msg.ScheduledCensus, Output response As Ens.Response) As %Status
{
    Set response = ""
    Quit ##class(Shutter.Util.CensusSchedule).RunOne(request)
}

XData MessageMap
{
<MapItems>
  <MapItem MessageType="Shutter.Msg.CensusRequest">
    <Method>OnCensus</Method>
  </MapItem>
  <MapItem MessageType="Shutter.Msg.ScheduledCensus">
    <Method>OnScheduled</Method>
  </MapItem>
</MapItems>
}

}
