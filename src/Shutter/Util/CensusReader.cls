/// Reads one receiver's deliveries from a watched namespace for the failure coverage census (docs/CONTRACTS.md, section 19), as
/// plain data. It reads only: no lock, no write, no message content copied. Inside the other namespace only Ens, %SQL, %SYS and
/// the message classes the headers name are called, so the read does not depend on what is mapped there, as with
/// Shutter.Util.ProductionReader. A source that cannot be read gives readable false and the reason, never a count: a query
/// that fails returns a result set with a negative %SQLCODE and no rows, which unchecked would read as no failures.
Class Shutter.Util.CensusReader Extends %RegisteredObject
{

/// Ens.MessageHeader statuses that end a delivery as a failure: discarded, suspended, aborted, error. Completed (9) with the
/// error flag set is one too. The others are not finished yet.
Parameter FAILEDSTATUSES = ",4,5,7,8,";

/// How a router's own log row goes on when its validation refuses a message, after IRIS's word for an error, and what it then
/// names.
Parameter REFUSED = " <Ens>ErrGeneral: Not forwarding message ";

Parameter BECAUSE = " because of validation failure";

/// The deliveries to target in [fromOdbc, toOdbc): at most maxHeaders of them, the failed ones in detail, and the session each
/// id in originIds (a %DynamicArray of header ids) belongs to, "" when that header is gone. toTarget is the number of different
/// messages the session sent the target: a resend of one body stays one.
///
/// Two ways in for the census on a schedule: afterId goes on with a window a cap cut, after the last header read (lastId), and
/// ids (a %DynamicArray) reads those headers instead of a window. unfinished lists what was still on its way: {"id", "time"}.
ClassMethod Read(ns As %String, target As %String, fromOdbc As %String, toOdbc As %String, maxHeaders As %Integer, originIds As %DynamicArray, afterId As %Integer = 0, ids As %DynamicArray = "") As %DynamicObject
{
    #define Check(%rs) If %rs.%SQLCODE < 0 { Throw ##class(%Exception.SQL).CreateFromSQLCODE(%rs.%SQLCODE, %rs.%Message) }
    Set data = {"namespace": (ns), "target": (target), "error": "", "scanned": 0, "completed": 0, "notFinished": 0, "missingIds": 0, "failures": [], "unfinished": [], "lastId": "", "origins": {}}
    // Read here: the class itself is not in every watched namespace.
    Set failedStatuses = ..#FAILEDSTATUSES
    Do data.%Set("readable", 0, "boolean"), data.%Set("truncated", 0, "boolean"), data.%Set("reachesBack", 0, "boolean")
    Try {
        If '##class(%SYS.Namespace).Exists(ns) Set data.error = "The namespace " _ ns _ " does not exist" Quit
        New $NAMESPACE
        Set $NAMESPACE = ns
        // The deliveries. %String columns compare without case in SQL, and an item's name is exact: hence the check on each row.
        Set columns = "SELECT ID, SessionId, Status, IsError, TimeCreated, TimeProcessed, TargetConfigName, MessageBodyClassName, MessageBodyId, Description FROM Ens.MessageHeader WHERE ", listed = $ISOBJECT(ids)
        If listed {
            Set walk = ids.%GetIterator()
        } Else {
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, columns _ "Type = 1 AND TargetConfigName = ? AND TimeCreated >= ? AND TimeCreated < ?" _ $SELECT(afterId > 0: " AND ID > " _ (+afterId), 1: "") _ " ORDER BY ID", target, fromOdbc, toOdbc)
            $$$Check(rs)
        }
        Set scanned = 0, completed = 0, unfinished = 0, truncated = 0, failures = data.failures
        For {
            If listed {
                Quit:'walk.%GetNext(.n, .one)
                Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, columns _ "ID = ? AND Type = 1", one)
                $$$Check(rs)
                Continue:'rs.%Next()
            } Else {
                Quit:'rs.%Next(.nextSc)
            }
            Continue:rs.%Get("TargetConfigName")'=target
            If scanned >= maxHeaders Set truncated = 1 Quit
            Set scanned = scanned + 1, data.lastId = rs.%Get("ID")
            Set status = +rs.%Get("Status"), isError = ''rs.%Get("IsError")
            If (status '= 9) && (failedStatuses '[ ("," _ status _ ",")) {
                Set unfinished = unfinished + 1
                Do data.unfinished.%Push({"id": (rs.%Get("ID")), "time": (rs.%Get("TimeCreated"))})
                Continue
            }
            If (status = 9) && 'isError { Set completed = completed + 1 Continue }
            Set f = {"id": (rs.%Get("ID")), "session": (rs.%Get("SessionId")), "status": (status), "time": (rs.%Get("TimeCreated")), "ended": (rs.%Get("TimeProcessed")), "bodyClass": (rs.%Get("MessageBodyClassName")), "bodyId": (rs.%Get("MessageBodyId")), "controlId": "", "resendOf": ""}
            Do f.%Set("isError", isError, "boolean")
            // The engine's own words on a resent header: "Resent <id>", first the one it was resent from.
            Set said = rs.%Get("Description")
            If $EXTRACT(said, 1, 7) = "Resent " Set f.resendOf = +$EXTRACT(said, 8, *)
            Do failures.%Push(f)
        }
        If $$$ISERR($GET(nextSc, 1)) Throw ##class(%Exception.StatusException).CreateFromStatus(nextSc)
        $$$Check(rs)
        Set data.scanned = scanned, data.completed = completed, data.notFinished = unfinished
        Do data.%Set("truncated", truncated, "boolean")
        // Each failure's session and body.
        Set iter = failures.%GetIterator()
        While iter.%GetNext(.i, .f) {
            Set session = f.session
            If session = "" {
                Do f.%Set("hl7InSession", 0, "boolean")
                Set f.toTarget = 0
            } Else {
                If '$DATA(sessions(session)) {
                    Set hl7 = 0, n = 0
                    Kill bodies
                    Set s = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT Type, TargetConfigName, MessageBodyClassName, MessageBodyId FROM Ens.MessageHeader WHERE SessionId = ?", session)
                    $$$Check(s)
                    While s.%Next() {
                        Set cls = s.%Get("MessageBodyClassName")
                        If (cls '= "") && '$DATA(known(cls)) {
                            Set known(cls) = 0
                            Try { Set known(cls) = ''$CLASSMETHOD(cls, "%Extends", "EnsLib.HL7.Message") } Catch inner { Set known(cls) = 0 }
                        }
                        If (cls '= "") && known(cls) Set hl7 = 1
                        If (+s.%Get("Type") = 1) && (s.%Get("TargetConfigName") = target) {
                            Set one = cls _ "|" _ s.%Get("MessageBodyId")
                            If '$DATA(bodies(one)) Set bodies(one) = "", n = n + 1
                        }
                    }
                    $$$Check(s)
                    Set sessions(session) = $LISTBUILD(hl7, n)
                }
                Do f.%Set("hl7InSession", $LIST(sessions(session), 1), "boolean")
                Set f.toTarget = $LIST(sessions(session), 2)
            }
            Set present = 1, family = "", control = "", cls = f.bodyClass, body = f.bodyId
            If (cls '= "") && (body '= "") {
                Try {
                    Set present = ''$CLASSMETHOD(cls, "%ExistsId", body)
                    If present && $CLASSMETHOD(cls, "%Extends", "EnsLib.HL7.Message") {
                        // The message's structure, as ADT_A01, for its family, and its control id: all that is read from the body.
                        Set message = $CLASSMETHOD(cls, "%OpenId", body, 0)
                        Set family = $PIECE(message.Name, "_", 1), control = message.GetValueAt("1:10")
                    }
                } Catch inner {
                    Set present = 0
                }
            }
            Do f.%Set("bodyPresent", present, "boolean")
            Set f.family = family, f.controlId = control
        }
        // Each origin a case names: its session, or "" when it is gone.
        Set iter = originIds.%GetIterator()
        While iter.%GetNext(.i, .id) {
            Set session = ""
            If id = +id {
                Set s = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT SessionId FROM Ens.MessageHeader WHERE ID = ?", id)
                $$$Check(s)
                If s.%Next() Set session = s.%Get("SessionId")
                $$$Check(s)
            }
            Do data.origins.%Set(id, session, "string")
        }
        // What is missing from the store: header ids are issued upwards, so a hole in those around the window is a purge or a
        // delete; a window with nothing before it, in a store that has issued earlier ids, reaches back past what is kept.
        Set s = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT MIN(ID) AS Lo, MAX(ID) AS Hi FROM Ens.MessageHeader WHERE TimeCreated >= ? AND TimeCreated < ?", fromOdbc, toOdbc)
        $$$Check(s)
        Set lo = "", hi = ""
        If 'listed && s.%Next() Set lo = s.%Get("Lo"), hi = s.%Get("Hi")
        Set issued = +$GET(^Ens.MessageHeaderD)
        Set missing = 0, back = 0
        If lo '= "" {
            Set s = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT COUNT(*) AS N FROM Ens.MessageHeader WHERE ID >= ? AND ID <= ?", lo, hi)
            $$$Check(s)
            Do s.%Next()
            Set missing = (hi - lo + 1) - s.%Get("N")
            Set s = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 ID FROM Ens.MessageHeader WHERE ID < ? ORDER BY ID DESC", lo)
            $$$Check(s)
            If s.%Next() {
                Set missing = missing + (lo - s.%Get("ID") - 1)
            } ElseIf lo > 1 {
                Set back = 1
            }
            Set s = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 ID FROM Ens.MessageHeader WHERE ID > ? ORDER BY ID", hi)
            $$$Check(s)
            If s.%Next() {
                Set missing = missing + (s.%Get("ID") - hi - 1)
            } ElseIf issued > hi {
                Set missing = missing + (issued - hi)
            }
        } ElseIf 'listed {
            Set s = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 ID, TimeCreated FROM Ens.MessageHeader ORDER BY ID")
            $$$Check(s)
            If s.%Next() {
                If (s.%Get("ID") > 1) && (s.%Get("TimeCreated") ]] fromOdbc) Set back = 1
            } ElseIf issued > 0 {
                Set back = 1
            }
        }
        Set data.missingIds = missing
        Do data.%Set("reachesBack", back, "boolean")
        Do data.%Set("readable", 1, "boolean")
    } Catch ex {
        Do data.%Set("readable", 0, "boolean")
        Set data.error = $EXTRACT(ex.DisplayString(), 1, 300)
        Set data.failures = [], data.unfinished = [], data.origins = {}
    }
    Quit data
}

/// The deliveries to target in the session of each header in originIds, for the census's own link: {"readable", "error",
/// "sessions": {origin: {"messages": how many different ones, "headers": [id]}}}. An origin whose header is gone has none.
ClassMethod Sessions(ns As %String, target As %String, originIds As %DynamicArray) As %DynamicObject
{
    #define Check(%rs) If %rs.%SQLCODE < 0 { Throw ##class(%Exception.SQL).CreateFromSQLCODE(%rs.%SQLCODE, %rs.%Message) }
    Set out = {"error": "", "sessions": {}}
    Do out.%Set("readable", 0, "boolean")
    Try {
        If '##class(%SYS.Namespace).Exists(ns) Set out.error = "The namespace " _ ns _ " does not exist" Quit
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set iter = originIds.%GetIterator()
        While iter.%GetNext(.i, .id) {
            Set one = {"messages": 0, "headers": []}
            Do out.sessions.%Set(id, one)
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT SessionId FROM Ens.MessageHeader WHERE ID = ?", id)
            $$$Check(rs)
            Continue:'rs.%Next()
            Set session = rs.%Get("SessionId")
            Continue:session=""
            Kill bodies
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, TargetConfigName, MessageBodyClassName, MessageBodyId FROM Ens.MessageHeader WHERE SessionId = ? AND Type = 1 ORDER BY ID", session)
            $$$Check(rs)
            While rs.%Next() {
                Continue:rs.%Get("TargetConfigName")'=target
                Set body = rs.%Get("MessageBodyClassName") _ "|" _ rs.%Get("MessageBodyId")
                If '$DATA(bodies(body)) Set bodies(body) = "", one.messages = one.messages + 1
                Do one.headers.%Push(rs.%Get("ID"))
            }
            $$$Check(rs)
        }
        Do out.%Set("readable", 1, "boolean")
    } Catch ex {
        Set out.error = $EXTRACT(ex.DisplayString(), 1, 300), out.sessions = {}
    }
    Quit out
}

/// Which of these deliveries the item has taken since: {"readable", "error", "taken": {id: the header that got through}}. That is a
/// copy that somebody sent again, edited or not, by the engine's own record: it names every header it comes from ("Resent 72,71").
/// With no such copy it is the delivery itself, when it reads completed.
ClassMethod TakenSince(ns As %String, target As %String, ids As %DynamicArray) As %DynamicObject
{
    #define Check(%rs) If %rs.%SQLCODE < 0 { Throw ##class(%Exception.SQL).CreateFromSQLCODE(%rs.%SQLCODE, %rs.%Message) }
    Set out = {"error": "", "taken": {}}
    Do out.%Set("readable", 0, "boolean")
    Try {
        If '##class(%SYS.Namespace).Exists(ns) Set out.error = "The namespace " _ ns _ " does not exist" Quit
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set iter = ids.%GetIterator()
        While iter.%GetNext(.i, .id) {
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT SessionId, TargetConfigName, Status, IsError FROM Ens.MessageHeader WHERE ID = ?", id)
            $$$Check(rs)
            Continue:'rs.%Next()
            If (rs.%Get("Status") = 9) && 'rs.%Get("IsError") && (rs.%Get("TargetConfigName") = target) Do out.taken.%Set(id, id)
            If rs.%Get("SessionId") '= "" Set asked(rs.%Get("SessionId"), id) = ""
        }
        // A whole batch can be one session, so each is read once.
        Set session = ""
        For {
            Set session = $ORDER(asked(session)) Quit:session=""
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, TargetConfigName, IsError, Description FROM Ens.MessageHeader WHERE SessionId = ? AND Type = 1 AND Status = 9 ORDER BY ID", session)
            $$$Check(rs)
            While rs.%Next() {
                Set said = rs.%Get("Description")
                Continue:(rs.%Get("TargetConfigName")'=target)||rs.%Get("IsError")||(said'["Resent ")
                Set from = $PIECE($PIECE(said, "Resent ", 2), ":")
                For k = 1:1:$LENGTH(from, ",") {
                    Set id = $PIECE(from, ",", k)
                    If (id '= "") && $DATA(asked(session, id)) Do out.taken.%Set(id, rs.%Get("ID"))
                }
            }
            $$$Check(rs)
        }
        Do out.%Set("readable", 1, "boolean")
    } Catch ex {
        Set out.error = $EXTRACT(ex.DisplayString(), 1, 300), out.taken = {}
    }
    Quit out
}

/// When each of these headers was made, whether it completed, and its message's control id (MSH-10, all that is read of the message):
/// {"readable", "error", "headers": {id: {"time", "completed", "controlId"}}}. All are empty for a header that is gone.
ClassMethod Headers(ns As %String, ids As %DynamicArray) As %DynamicObject
{
    #define Check(%rs) If %rs.%SQLCODE < 0 { Throw ##class(%Exception.SQL).CreateFromSQLCODE(%rs.%SQLCODE, %rs.%Message) }
    Set out = {"error": "", "headers": {}}
    Do out.%Set("readable", 0, "boolean")
    Try {
        If '##class(%SYS.Namespace).Exists(ns) Set out.error = "The namespace " _ ns _ " does not exist" Quit
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set iter = ids.%GetIterator()
        While iter.%GetNext(.i, .id) {
            Set one = {"time": "", "ended": "", "completed": "", "controlId": ""}
            Do out.headers.%Set(id, one)
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TimeCreated, TimeProcessed, Status, IsError, MessageBodyClassName, MessageBodyId FROM Ens.MessageHeader WHERE ID = ?", id)
            $$$Check(rs)
            Continue:'rs.%Next()
            Set one.time = rs.%Get("TimeCreated"), one.ended = rs.%Get("TimeProcessed"), one.completed = (rs.%Get("Status") = 9) && 'rs.%Get("IsError"), cls = rs.%Get("MessageBodyClassName")
            Try {
                If (cls '= "") && $CLASSMETHOD(cls, "%Extends", "EnsLib.HL7.Message") {
                    Set message = $CLASSMETHOD(cls, "%OpenId", rs.%Get("MessageBodyId"), 0)
                    If $ISOBJECT(message) Set one.controlId = message.GetValueAt("1:10")
                }
            } Catch inner {
                Set one.controlId = ""
            }
        }
        Do out.%Set("readable", 1, "boolean")
    } Catch ex {
        Set out.error = $EXTRACT(ex.DisplayString(), 1, 300), out.headers = {}
    }
    Quit out
}

/// What Shutter's forwarder in ns could not hand over in [fromOdbc, toOdbc): the forwards answered with an error then, as
/// Shutter.Util.Onboard counts them, and those that ended in an error themselves then, however long ago they were sent. {"readable",
/// "error", "truncated", "forwards": [{"origin", "item", "source", "held", "refused", "time"}]}: origin is the header the forward named, item the
/// receiver's item. held is 1 for a message a service or a router refused and sent to the forwarder as its bad-message
/// handler: source is that item, item the forwarder's HeldReceiver, origin the header it went on, and refused the header it had
/// come to a router on.
ClassMethod Forwards(ns As %String, fromOdbc As %String, toOdbc As %String, max As %Integer) As %DynamicObject
{
    #define Check(%rs) If %rs.%SQLCODE < 0 { Throw ##class(%Exception.SQL).CreateFromSQLCODE(%rs.%SQLCODE, %rs.%Message) }
    Set out = {"error": "", "forwards": []}
    Do out.%Set("readable", 0, "boolean"), out.%Set("truncated", 0, "boolean")
    Try {
        If '##class(%SYS.Namespace).Exists(ns) Set out.error = "The namespace " _ ns _ " does not exist" Quit
        New $NAMESPACE
        Set $NAMESPACE = ns
        // A namespace that was never onboarded has no forwarder, so nothing of it was refused.
        If ##class(%Dictionary.CompiledClass).%ExistsId("Shutter.Intake.Forwarder") {
            Set n = 0
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT h.CorrespondingMessageId AS Request FROM Ens.MessageHeader h, Shutter_Intake.Forwarded f WHERE h.MessageBodyClassName = 'Shutter.Intake.Forwarded' AND f.ID = h.MessageBodyId AND f.Error IS NOT NULL AND f.Error <> '' AND h.TimeCreated >= ? AND h.TimeCreated < ? ORDER BY h.ID", fromOdbc, toOdbc)
            $$$Check(rs)
            While rs.%Next() { Set:rs.%Get("Request")'="" requests(rs.%Get("Request")) = "" }
            $$$Check(rs)
            // The forwarders, whatever the site named them: what took a forward, and the items of the class. The engine sets
            // TimeProcessed with every change of a header's status.
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT DISTINCT %EXACT(TargetConfigName) AS Name FROM Ens.MessageHeader WHERE MessageBodyClassName = 'Shutter.Intake.Forward' AND TimeProcessed >= ? AND TimeProcessed < ?", fromOdbc, toOdbc)
            $$$Check(rs)
            While rs.%Next() { Set:rs.%Get("Name")'="" forwarders(rs.%Get("Name")) = "" }
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT Name FROM Ens_Config.Item WHERE ClassName = 'Shutter.Intake.Forwarder'")
            $$$Check(rs)
            While rs.%Next() { Set forwarders(rs.%Get("Name")) = "" }
            Set name = ""
            For {
                Set name = $ORDER(forwarders(name)) Quit:name=""
                Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, TargetConfigName FROM Ens.MessageHeader WHERE Type = 1 AND TargetConfigName = ? AND Status IN (4, 5, 7, 8) AND TimeProcessed >= ? AND TimeProcessed < ?", name, fromOdbc, toOdbc)
                $$$Check(rs)
                While rs.%Next() { Set:rs.%Get("TargetConfigName")=name requests(rs.%Get("ID")) = "" }
                $$$Check(rs)
            }
            Set request = ""
            For {
                Set request = $ORDER(requests(request)) Quit:request=""
                If n >= max Do out.%Set("truncated", 1, "boolean") Quit
                Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT SourceConfigName, TargetConfigName, SessionId, TimeCreated, MessageBodyClassName, MessageBodyId FROM Ens.MessageHeader WHERE ID = ?", request)
                $$$Check(rs)
                Continue:'rs.%Next()
                Set n = n + 1, f = {"origin": (request), "item": "", "source": (rs.%Get("SourceConfigName")), "refused": "", "held": 1, "time": (rs.%Get("TimeCreated"))}
                If rs.%Get("MessageBodyClassName") = "Shutter.Intake.Forward" {
                    Set b = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT HeaderId, Receiver FROM Shutter_Intake.Forward WHERE ID = ?", rs.%Get("MessageBodyId"))
                    $$$Check(b)
                    Continue:'b.%Next()
                    Set f.origin = b.%Get("HeaderId"), f.item = b.%Get("Receiver"), f.held = 0
                    // A site's own process may leave the receiver out: it is the item the failed delivery was for.
                    If f.item = "" {
                        Set b = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TargetConfigName FROM Ens.MessageHeader WHERE ID = ?", f.origin)
                        $$$Check(b)
                        If b.%Next() Set f.item = b.%Get("TargetConfigName")
                    }
                } Else {
                    // The header the message came to a router on: the same body, in the session, to the item that refused it.
                    Set b = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, TargetConfigName FROM Ens.MessageHeader WHERE SessionId = ? AND Type = 1 AND MessageBodyClassName = ? AND MessageBodyId = ? ORDER BY ID", rs.%Get("SessionId"), rs.%Get("MessageBodyClassName"), rs.%Get("MessageBodyId"))
                    $$$Check(b)
                    While b.%Next() { If b.%Get("TargetConfigName") = f.source Set f.refused = b.%Get("ID") Quit }
                    Set sc = ##class(Ens.Director).GetHostSettings(rs.%Get("TargetConfigName"), .settings)
                    Set f.item = $GET(settings("HeldReceiver"))
                }
                Do out.forwards.%Push(f)
            }
        }
        Do out.%Set("readable", 1, "boolean")
    } Catch ex {
        Set out.error = $EXTRACT(ex.DisplayString(), 1, 300), out.forwards = []
    }
    Quit out
}

/// The messages a router's validation refused in [fromOdbc, toOdbc), from the event log: {"readable", "error", "truncated",
/// "logFrom", "firstHeader", "refusals": [{"router", "header", "time"}]}. The router writes the row itself, of type error, or alert
/// when it raises one, and its header reads Completed in either, as it does when no rule matched, which leaves no row. A router that
/// failed (a missing transform or target) writes other words and leaves its header in Error. The row's text can hold what the
/// message held, so nothing of it is returned. The words are the engine's, English in every language but for the first. logFrom
/// is the oldest row the log still has, firstHeader the first message of the window: a log that starts later has lost rows.
ClassMethod Refusals(ns As %String, fromOdbc As %String, toOdbc As %String, max As %Integer) As %DynamicObject
{
    #define Check(%rs) If %rs.%SQLCODE < 0 { Throw ##class(%Exception.SQL).CreateFromSQLCODE(%rs.%SQLCODE, %rs.%Message) }
    // Read here: the class itself is not in every watched namespace.
    Set refused = ..#REFUSED, because = ..#BECAUSE, errors = ##class(Shutter.Util.EngineWords).ErrorWords()
    Set out = {"error": "", "logFrom": "", "firstHeader": "", "refusals": []}
    Do out.%Set("readable", 0, "boolean"), out.%Set("truncated", 0, "boolean")
    Try {
        If '##class(%SYS.Namespace).Exists(ns) Set out.error = "The namespace " _ ns _ " does not exist" Quit
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set n = 0
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ConfigName, SourceClass, SessionId, MessageId, TimeLogged, Text FROM Ens_Util.Log WHERE Type IN (2, 6) AND TimeLogged >= ? AND TimeLogged < ? ORDER BY ID", fromOdbc, toOdbc)
        $$$Check(rs)
        While rs.%Next(.nextSc) {
            Set text = rs.%Get("Text"), router = rs.%Get("ConfigName"), header = rs.%Get("MessageId")
            Set word = $PIECE(text, " ", 1)
            Continue:($EXTRACT(text,$LENGTH(word)+1,$LENGTH(word)+$LENGTH(refused))'=refused)||'$LISTFIND(errors,word)||(text'[because)||(router="")||(header="")
            // A row of the item itself: another item that logs the alert's words again is no router.
            If '$DATA(routers(router)) {
                Set routers(router) = 0, cls = ""
                Set c = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT Name, ClassName FROM Ens_Config.Item WHERE Name = ?", router)
                $$$Check(c)
                While c.%Next() { If c.%Get("Name") = router Set cls = c.%Get("ClassName") }
                Set:cls="" cls = rs.%Get("SourceClass")
                If cls '= "" Try { Set routers(router) = ''$CLASSMETHOD(cls, "%Extends", "EnsLib.HL7.MsgRouter.RoutingEngine") } Catch inner { Set routers(router) = 0 }
            }
            Continue:'routers(router)||$DATA(seen(router,header))
            If n >= max Do out.%Set("truncated", 1, "boolean") Quit
            Set at = rs.%Get("TimeLogged")
            Set h = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT SessionId, TimeCreated FROM Ens.MessageHeader WHERE ID = ?", header)
            $$$Check(h)
            If h.%Next() {
                Continue:h.%Get("SessionId")'=rs.%Get("SessionId")
                Set at = h.%Get("TimeCreated")
            }
            Set n = n + 1, seen(router, header) = ""
            Do out.refusals.%Push({"router": (router), "header": (header), "time": (at)})
        }
        If $$$ISERR($GET(nextSc, 1)) Throw ##class(%Exception.StatusException).CreateFromStatus(nextSc)
        $$$Check(rs)
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 TimeLogged FROM Ens_Util.Log ORDER BY ID")
        $$$Check(rs)
        If rs.%Next() Set out.logFrom = rs.%Get("TimeLogged")
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT MIN(TimeCreated) AS T FROM Ens.MessageHeader WHERE TimeCreated >= ? AND TimeCreated < ?", fromOdbc, toOdbc)
        $$$Check(rs)
        If rs.%Next() Set out.firstHeader = rs.%Get("T")
        Do out.%Set("readable", 1, "boolean")
    } Catch ex {
        Set out.error = $EXTRACT(ex.DisplayString(), 1, 300), out.refusals = []
    }
    Quit out
}

/// The headers a router sent each of these messages on by, its bad-message handler's among them: {"readable", "error", "sent": {header:
/// [id]}}. The same body in the same session, from the router.
ClassMethod SentOn(ns As %String, router As %String, headers As %DynamicArray) As %DynamicObject
{
    #define Check(%rs) If %rs.%SQLCODE < 0 { Throw ##class(%Exception.SQL).CreateFromSQLCODE(%rs.%SQLCODE, %rs.%Message) }
    Set out = {"error": "", "sent": {}}
    Do out.%Set("readable", 0, "boolean")
    Try {
        If '##class(%SYS.Namespace).Exists(ns) Set out.error = "The namespace " _ ns _ " does not exist" Quit
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set iter = headers.%GetIterator()
        While iter.%GetNext(.i, .header) {
            Set list = []
            Do out.sent.%Set(header, list)
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT SessionId, MessageBodyClassName, MessageBodyId FROM Ens.MessageHeader WHERE ID = ?", header)
            $$$Check(rs)
            Continue:'rs.%Next()
            Set s = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, SourceConfigName FROM Ens.MessageHeader WHERE SessionId = ? AND Type = 1 AND MessageBodyClassName = ? AND MessageBodyId = ?", rs.%Get("SessionId"), rs.%Get("MessageBodyClassName"), rs.%Get("MessageBodyId"))
            $$$Check(s)
            While s.%Next() { If s.%Get("SourceConfigName") = router Do list.%Push(s.%Get("ID")) }
            $$$Check(s)
        }
        Do out.%Set("readable", 1, "boolean")
    } Catch ex {
        Set out.error = $EXTRACT(ex.DisplayString(), 1, 300), out.sent = {}
    }
    Quit out
}

}
