/// Group Watch (CONTRACTS 21.3): the one item that opens groups. Each poll runs its parts in order, notices, causes, answers,
/// census, each only when the site profile turns it on and each on its own, so a part that fails leaves the others working and
/// is named in the Doctor. Between causes and answers it brings every open group up to date with the cases, whatever is on,
/// since a group outlives its switch. It sends no message and changes no case.
///
/// The parts are other classes' methods, so the reading and the judging can be tested without this item: a part is a class
/// with a Poll method that does a bounded amount of work and returns a status.
Class Shutter.Operation.GroupWatch Extends Ens.BusinessService
{

Parameter ADAPTER = "Ens.InboundAdapter";

Property Adapter As Ens.InboundAdapter;

/// name:class:method:whether the build has it. Notices first, so a slow read never delays "an approval expires".
Parameter PARTS = "notices:Shutter.Util.Notices:Poll:INBUILD;causes:Shutter.Util.RefusalCause:Poll:INBUILD;settle:Shutter.Store.Group:SettleAll:;answers:Shutter.Util.AnswerIndex:Poll:INBUILD;census:Shutter.Util.FailureCensus:PollSchedule:SCHEDULEINBUILD";

Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
    Set pOutput = ""
    Do ..PollAll()
    Quit $$$OK
}

/// One poll of every part that is on. table stands in for PARTS in a test.
ClassMethod PollAll(table As %String = {..#PARTS})
{
    For i = 1:1:$LENGTH(table, ";") {
        Set part = $PIECE(table, ";", i), name = $PIECE(part, ":", 1)
        Set entry = $TLEVEL
        Try {
            If '..IsOn(name) {
                Kill ^Shutter.Group("part", name)
                Continue
            }
            Set sc = $CLASSMETHOD($PIECE(part, ":", 2), $PIECE(part, ":", 3))
        } Catch ex {
            Set sc = ex.AsStatus()
        }
        // A part that threw inside a transaction must not leave the next one's writes in it.
        While $TLEVEL > entry { TROLLBACK 1 }
        Do ..Note(name, sc)
    }
}

/// Whether the profile turns a part on. settle is always on; a name this build does not know is on too, for a test's table.
ClassMethod IsOn(name As %String, profile As %DynamicObject = "") As %Boolean
{
    Quit $CASE(name,
        "notices": ##class(Shutter.Util.GroupSettings).Notices(profile).enabled,
        "causes": ##class(Shutter.Util.GroupSettings).ReceiversWith("causes", profile).%Size() > 0,
        "answers": ##class(Shutter.Util.GroupSettings).ReceiversWith("answers", profile).%Size() > 0,
        "census": ##class(Shutter.Util.FailureCensus).Scheduled(profile),
        : 1)
}

/// How a part's last poll went. A failure is logged when it starts and when its words change, not every ten seconds.
ClassMethod Note(name As %String, sc As %Status)
{
    Set now = ##class(Shutter.Util.Time).NowUTC(), was = $GET(^Shutter.Group("part", name)), okAt = $LISTGET(was, 2)
    Set problem = $SELECT($$$ISERR(sc): $EXTRACT($SYSTEM.Status.GetErrorText(sc), 1, 500), 1: "")
    If (problem '= "") && (problem '= $LISTGET(was, 3)) $$$LOGWARNING("Group Watch, " _ name _ ": " _ problem)
    Set ^Shutter.Group("part", name) = $LISTBUILD(now, $SELECT(problem = "": now, 1: okAt), problem)
}

/// The parts as GET /groups and the Doctor give them: [{"name", "on", "inBuild", "lastAt", "lastOkAt", "error"}]. inBuild is
/// false for a part whose setting this build takes and nothing yet acts on.
ClassMethod Parts() As %DynamicArray
{
    Set out = [], profile = ##class(Shutter.Store.SiteProfile).Current()
    For i = 1:1:$LENGTH(..#PARTS, ";") {
        Set part = $PIECE(..#PARTS, ";", i), name = $PIECE(part, ":", 1), flag = $PIECE(part, ":", 4)
        Set line = {"name": (name)}, last = $GET(^Shutter.Group("part", name))
        Do line.%Set("on", ..IsOn(name, profile), "boolean")
        Do line.%Set("inBuild", $SELECT(flag = "": 1, 1: +$PARAMETER($PIECE(part, ":", 2), flag)), "boolean")
        For k = 1:1:3 { Do line.%Set($PIECE("lastAt,lastOkAt,error", ",", k), $LISTGET(last, k), $SELECT($LISTGET(last, k) = "": "null", 1: "string")) }
        Do out.%Push(line)
    }
    Quit out
}

/// The Doctor's lines: {"open", "by_kind", "parts", "declared_not_in_build"}, and a part's own lines under its name.
ClassMethod Doctor() As %DynamicObject
{
    Set out = {}, kinds = {}, open = 0
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT Kind, COUNT(*) AS N FROM Shutter_Store.ProblemGroup WHERE State = 'open' GROUP BY %EXACT(Kind)")
    If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The groups could not be counted: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message))
    While rs.%Next() {
        Do kinds.%Set(rs.%Get("Kind"), +rs.%Get("N"), "number")
        Set open = open + rs.%Get("N")
    }
    Do out.%Set("open", open, "number")
    Set out."by_kind" = kinds, out.parts = ..Parts(), missing = []
    Set iter = out.parts.%GetIterator()
    While iter.%GetNext(.i, .line) { If line.on && 'line.inBuild Do missing.%Push(line.name) }
    Set out."declared_not_in_build" = missing
    // What a part itself has to say, under its name; one that throws says so and hides no other.
    For i = 1:1:$LENGTH(..#PARTS, ";") {
        Set part = $PIECE(..#PARTS, ";", i), name = $PIECE(part, ":", 1)
        Continue:name="settle"
        Try { Set lines = $CLASSMETHOD($PIECE(part, ":", 2), "Doctor") } Catch ex { Set lines = {"error": (ex.DisplayString())} }
        If lines.%Size() > 0 Do out.%Set(name, lines)
    }
    Quit out
}

}
