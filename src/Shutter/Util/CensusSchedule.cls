/// The failure census by itself (docs/CONTRACTS.md, 21.8), for a site whose profile gives it a schedule. Group Watch calls Poll,
/// which starts what is due and returns; the item Failure Census does the run (RunOne). A receiver's run is the census of one window
/// (Shutter.Util.FailureCensus.RunScope), kept as a report; a namespace's run reads the forwards Shutter refused and, with routers on,
/// what the routers refused. What has no case joins the no_case group of its receiver, or of its router. It opens no case and
/// sends nothing to anyone.
///
/// A window is schedule_hours long, by when the message was sent, and starts where the one before it ended. A delivery that was
/// not finished when its window was read is kept by its header and looked at again with the next, since no later window holds it.
///
/// The marks, under ^Shutter.Group("mark", part, name), the part census with the receiver's name or census-ns with the namespace:
/// how far it has read; "of" the item it read; "out" the run that is out, $LB(from, to, sent); "cut" the rest of
/// a window with too many deliveries for one run, $LB(to, the last header read); "later" each header to look at again; "missed"
/// how many there was no room to keep; "left" what a long stop left out, $LB(from, to); "last" the last run, $LB(run, ended,
/// completeness, how many had no case, the reasons as JSON); "problem" why it could not read, $LB(words, since, tried, run).
/// Beside them census-counted holds the messages a full group counted without a row, census-completed those whose delivery read
/// completed as it failed, and census-look when a group was last compared with the cases and the resend ledger.
Class Shutter.Util.CensusSchedule Extends %RegisteredObject
{

/// Seconds a window ends before now, beside settle_seconds.
Parameter MARGIN = 10;

/// How far back a window may start, in seconds: seven days.
Parameter FURTHEST = 604800;

/// Seconds before a source that could not be read is tried again, and before a run that never ended is sent again.
Parameter TRYAGAIN = 600;

Parameter SENDAGAIN = 3600;

/// Seconds between two comparisons of a group with the cases.
Parameter LOOKEVERY = 60;

/// A delivery that completed within so many seconds of its forward completed as it failed. Later than that, a later try got through:
/// the engine alerts at the first try that fails, and tries again every 5 seconds unless the site says otherwise.
Parameter ENDING = 2;

/// Who a run on the schedule was asked by.
Parameter BY = "Group Watch";

/// Group Watch's part: the groups compared with the cases, then the runs that are due. An error says what stands in the way, in
/// the same words until it is over.
ClassMethod Poll(now As %String = "") As %Status
{
    Set:now="" now = ##class(Shutter.Util.Time).NowUTC()
    Set scopes = ##class(Shutter.Util.FailureCensus).Scopes()
    Set all = ..Look(now), failed = 0
    Set iter = ..Plan(scopes, now, ##class(Shutter.Util.FailureCensus).Settings()).%GetIterator()
    While iter.%GetNext(.i, .one) {
        If 'failed Set sc = ..Send(one) If $$$ISERR(sc) Set failed = 1, all = $$$ADDSC(all, sc)
        // Not started: the next poll plans it again.
        If failed Kill ^Shutter.Group("mark", ..PartOf(one.receiver), $SELECT(one.receiver = "": one.namespace, 1: one.receiver), "out")
    }
    Set trouble = ..Trouble(scopes, now)
    If trouble '= "" Set all = $$$ADDSC(all, $$$ERROR($$$GeneralError, trouble))
    Quit all
}

ClassMethod PartOf(receiver As %String) As %String [ Private ]
{
    Quit $SELECT(receiver = "": "census-ns", 1: "census")
}

/// The next window of a part that has read up to readTo ("" before its first): {"due", "from", "to", "readTo", "leftOut"}. Its end is
/// no later than now less settle_seconds and MARGIN, so nothing in it is still too new to judge, and the next one starts there,
/// so nothing is skipped. Switched on, or with a clock set back past readTo, it reads from here on. After a stop the windows
/// come one at a time; what is over seven days old is left out, and leftOut says from when to when. Pure: the clock is now.
ClassMethod Due(readTo As %String, now As %String, settings As %DynamicObject) As %DynamicObject
{
    Set out = {"from": "", "to": "", "readTo": (readTo), "leftOut": null}
    Do out.%Set("due", 0, "boolean")
    Set end = ..Shift(now, -(settings."settle_seconds" + ..#MARGIN)), span = settings."schedule_hours" * 3600
    If (readTo = "") || (readTo ]] now) Set out.readTo = end Quit out
    Set waiting = ##class(Shutter.Util.Time).SecondsBetween(readTo, end)
    If waiting < span Quit out
    Set from = readTo
    If waiting > ..#FURTHEST Set from = ..Shift(end, -..#FURTHEST), out.leftOut = {"from": (readTo), "to": (from)}
    Do out.%Set("due", 1, "boolean")
    Set out.from = from, out.to = ..Shift(from, span)
    Quit out
}

/// What starts now, each marked as out: [{"receiver", "namespace", "item", "from", "to"}], a run for each receiver whose window is due
/// and one for each of their namespaces, with no receiver. Nothing while the census or its schedule is off.
ClassMethod Plan(scopes As %DynamicArray, now As %String, settings As %DynamicObject) As %DynamicArray
{
    Set out = []
    Quit:'settings.%Get("enabled")||(settings.%Get("schedule_hours")'>0) out
    Set iter = scopes.%GetIterator()
    While iter.%GetNext(.i, .s) {
        Set ns = $ZCONVERT(s.namespace, "U"), namespaces(ns) = ""
        Set one = ..NextOf("census", s.receiver, ns _ "|" _ s.item, now, settings)
        If $ISOBJECT(one) Set one.receiver = s.receiver, one.namespace = ns, one.item = s.item Do out.%Push(one)
    }
    Set ns = ""
    For {
        Set ns = $ORDER(namespaces(ns)) Quit:ns=""
        Set one = ..NextOf("census-ns", ns, ns, now, settings)
        If $ISOBJECT(one) Set one.receiver = "", one.namespace = ns, one.item = "" Do out.%Push(one)
    }
    Quit out
}

/// One part's next window, marked as out, or "" when there is none: not due, a run still out, or a source that is tried again later.
ClassMethod NextOf(part As %String, name As %String, of As %String, now As %String, settings As %DynamicObject) As %DynamicObject [ Private ]
{
    // A receiver that now names another item starts afresh: the headers kept for the old one mean nothing at the new one.
    If $GET(^Shutter.Group("mark", part, name, "of"), of) '= of Kill ^Shutter.Group("mark", part, name)
    Set ^Shutter.Group("mark", part, name, "of") = of
    Set out = $GET(^Shutter.Group("mark", part, name, "out"))
    If out '= "" {
        // One at a time. The engine gives a run that was cut off back to its item, so this is for one that was lost.
        Quit:##class(Shutter.Util.Time).SecondsBetween($LIST(out,3),now)<..#SENDAGAIN ""
        Quit:##class(Ens.Queue).GetCount("Failure Census")>0 ""
        Set ^Shutter.Group("mark", part, name, "out") = $LISTBUILD($LIST(out, 1), $LIST(out, 2), now)
        Quit {"from": ($LIST(out, 1)), "to": ($LIST(out, 2))}
    }
    Set tried = $LISTGET($GET(^Shutter.Group("mark", part, name, "problem")), 3)
    If tried '= "" Set waited = ##class(Shutter.Util.Time).SecondsBetween(tried, now) Quit:(waited'<0)&&(waited<..#TRYAGAIN) ""
    Set readTo = $GET(^Shutter.Group("mark", part, name)), cut = $GET(^Shutter.Group("mark", part, name, "cut"))
    // The rest of a window that held too much for one run has settled already.
    If cut '= "" {
        Set from = readTo, to = $LIST(cut, 1)
    } Else {
        Set due = ..Due(readTo, now, settings)
        Set ^Shutter.Group("mark", part, name) = due.readTo
        Quit:'due.due ""
        Set from = due.from, to = due.to, ^Shutter.Group("mark", part, name) = from
        If due.%GetTypeOf("leftOut") = "object" {
            Set ^Shutter.Group("mark", part, name, "left") = $LISTBUILD(due.leftOut.from, due.leftOut.to)
            Do ##class(Ens.Util.Log).LogWarning($CLASSNAME(), "NextOf", "The census on a schedule left out " _ due.leftOut.from _ " to " _ due.leftOut.to _ " for " _ name _ ": after a stop it goes back seven days. A person can read that time on the census page")
        }
    }
    Set ^Shutter.Group("mark", part, name, "out") = $LISTBUILD(from, to, now)
    Quit {"from": (from), "to": (to)}
}

/// A run handed to the item Failure Census, without waiting for it.
ClassMethod Send(one As %DynamicObject) As %Status [ Private ]
{
    Set message = ##class(Shutter.Msg.ScheduledCensus).%New()
    Set message.Receiver = one.receiver, message.Namespace = one.namespace, message.Item = one.item, message.FromUTC = one.from, message.ToUTC = one.to
    Set sc = ##class(Ens.Director).CreateBusinessService("Shutter API", .service)
    Quit:$$$ISERR(sc) sc
    Set service.Target = "Failure Census", service.Async = 1
    Quit service.ProcessInput(message, .answer)
}

/// One run, in the item Failure Census. Its mark moves only when the source was read and everything found is in its group: a
/// run that fails is tried again on the same window, and says why meanwhile. Reading a window twice adds nothing twice.
ClassMethod RunOne(request As Shutter.Msg.ScheduledCensus, now As %String = "", settings As %DynamicObject = "") As %Status
{
    Set:now="" now = ##class(Shutter.Util.Time).NowUTC()
    Set:'$ISOBJECT(settings) settings = ##class(Shutter.Util.FailureCensus).Settings()
    Set part = ..PartOf(request.Receiver), name = $SELECT(request.Receiver = "": request.Namespace, 1: request.Receiver)
    Set out = $GET(^Shutter.Group("mark", part, name, "out"))
    // A second copy of a run that has ended, or one from before a reset.
    Quit:(out="")||($LISTGET(out,1)'=request.FromUTC)||($LISTGET(out,2)'=request.ToUTC) $$$OK
    // Switched off while it waited.
    If 'settings.%Get("enabled") || (settings.%Get("schedule_hours") '> 0) Kill ^Shutter.Group("mark", part, name, "out") Quit $$$OK
    Set found = {"run": "", "completeness": "complete", "reasons": [], "noCase": 0, "lastId": ""}
    Try {
        If part = "census" { Set sc = ..OfReceiver(request, now, settings, found) } Else { Set sc = ..OfNamespace(request, now, settings, found) }
    } Catch ex {
        Set sc = ex.AsStatus()
    }
    If $$$ISERR(sc) {
        Set was = $GET(^Shutter.Group("mark", part, name, "problem"))
        Set words = $EXTRACT($REPLACE($SYSTEM.Status.GetErrorText(sc, "en"), "ERROR #5001: ", ""), 1, 200)
        Set ^Shutter.Group("mark", part, name, "problem") = $LISTBUILD(words, $SELECT(was = "": now, 1: $LIST(was, 2)), now, found.run)
    } Else {
        Kill ^Shutter.Group("mark", part, name, "problem")
        Set ^Shutter.Group("mark", part, name, "last") = $LISTBUILD(found.run, now, found.completeness, found.noCase, found.reasons.%ToJSON())
        If found.lastId '= "" {
            Set ^Shutter.Group("mark", part, name, "cut") = $LISTBUILD(request.ToUTC, found.lastId)
        } Else {
            Kill ^Shutter.Group("mark", part, name, "cut")
            Set ^Shutter.Group("mark", part, name) = request.ToUTC
        }
    }
    // Last, so that a poll in between sees the run as still out.
    Kill ^Shutter.Group("mark", part, name, "out")
    Quit $$$OK
}

/// A receiver's window: the census of it, and what an earlier one left to look at again.
ClassMethod OfReceiver(request As Shutter.Msg.ScheduledCensus, now As %String, settings As %DynamicObject, found As %DynamicObject) As %Status [ Private ]
{
    Set receiver = request.Receiver, ns = request.Namespace, item = request.Item
    Do ##class(Shutter.Store.CensusRun).PurgeOlder(settings."retention_days")
    Set after = +$LISTGET($GET(^Shutter.Group("mark", "census", receiver, "cut")), 2)
    Set sc = ##class(Shutter.Util.FailureCensus).RunScope(receiver, ns, item, request.FromUTC, request.ToUTC, ..#BY, settings, .run, after, .data, .out)
    Quit:$$$ISERR(sc) sc
    Set found.run = run.RunId, found.completeness = run.Completeness
    If run.ReasonsJson '= "" Set found.reasons = ##class(%DynamicArray).%FromJSON(run.ReasonsJson)
    // The report of a try that could not read gives way to this one's: one report for a window.
    Set earlier = $LISTGET($GET(^Shutter.Group("mark", "census", receiver, "problem")), 4)
    If earlier '= "" Do ##class(Shutter.Store.CensusRun).Remove(earlier)
    If '$ISOBJECT(data) || 'data.readable Quit $$$ERROR($$$GeneralError, $SELECT(run.SourceError = "": "the census stopped before it finished", 1: run.SourceError))
    Set problem = ..Problem(receiver, ns, item)
    // What an earlier window left, first: its failures are the older ones.
    Set id = "", oldest = "", ids = []
    For {
        Set id = $ORDER(^Shutter.Group("mark", "census", receiver, "later", id), 1, time) Quit:id=""
        Do ids.%Push(id)
        If (oldest = "") || (oldest ]] time) Set oldest = time
    }
    If ids.%Size() > 0 {
        Set cands = ##class(Shutter.Util.FailureCensus).Candidates(ns, receiver, ##class(Shutter.Util.FailureCensus).Iso(oldest), now, settings."max_headers", .capped)
        Set again = ##class(Shutter.Util.CensusReader).Read(ns, item, "", "", ids.%Size(), ..OriginsOf(cands), 0, ids)
        If 'again.readable Quit $$$ERROR($$$GeneralError, again.error)
        Set sc = ..Take(problem, ##class(Shutter.Util.FailureCensus).Compare(again, cands, settings, now).items, again.unfinished, now, settings, found, .later)
        Quit:$$$ISERR(sc) sc
    }
    Set sc = ..Take(problem, out.items, data.unfinished, now, settings, found, .later)
    Quit:$$$ISERR(sc) sc
    // Those to look at again, as many as one run may read: the oldest, and how many there was no room for. The new ones go in
    // before the others go out, so a run cut off in between loses none.
    Set id = "", n = 0
    For {
        Set id = $ORDER(later(id), 1, time) Quit:id=""
        Set n = n + 1
        If n > settings."max_headers" { Kill later(id) } Else { Set ^Shutter.Group("mark", "census", receiver, "later", id) = time }
    }
    Set id = ""
    For { Set id = $ORDER(^Shutter.Group("mark", "census", receiver, "later", id)) Quit:id=""  Kill:'$DATA(later(id)) ^Shutter.Group("mark", "census", receiver, "later", id) }
    If n > settings."max_headers" { Set ^Shutter.Group("mark", "census", receiver, "missed") = n - settings."max_headers" } Else { Kill ^Shutter.Group("mark", "census", receiver, "missed") }
    If data.truncated Set found.lastId = data.lastId
    Quit $$$OK
}

/// The failures with no case into the receiver's group, but for one that was sent again since and that the receiver took: it is
/// left to nobody. One that ended less than settle_seconds ago is left for later, since its case may be on its way, and so is a
/// delivery that has not ended.
ClassMethod Take(problem As %DynamicObject, items As %DynamicArray, unfinished As %DynamicArray, now As %String, settings As %DynamicObject, found As %DynamicObject, ByRef later) As %Status [ Private ]
{
    Set sc = $$$OK, none = [], ids = []
    Set iter = items.%GetIterator()
    While iter.%GetNext(.i, .o) {
        Continue:(o.deliveryHeaderId="")||(o.linkQuality'="none")
        Set ended = $SELECT(o.ended = "": o.timeCreated, 1: o.ended)
        If (o.explanation = "settling") || ((o.eligibility = "in_scope") && (##class(Shutter.Util.Time).SecondsBetween(##class(Shutter.Util.FailureCensus).Iso(ended), now) < settings."settle_seconds")) {
            Set later(o.deliveryHeaderId) = o.timeCreated
            Continue
        }
        If o.eligibility = "in_scope" Do none.%Push(o), ids.%Push(o.deliveryHeaderId)
    }
    Set iter = unfinished.%GetIterator()
    While iter.%GetNext(.i, .o) { Set later(o.id) = o.time }
    Quit:ids.%Size()=0 $$$OK
    Set since = ##class(Shutter.Util.CensusReader).TakenSince(problem.namespace, problem.item, ids)
    If 'since.readable Quit $$$ERROR($$$GeneralError, since.error)
    Set iter = none.%GetIterator()
    While iter.%GetNext(.i, .o) {
        Continue:since.taken.%Get(o.deliveryHeaderId)'=""
        Set sc = ..Add(problem, o.deliveryHeaderId, o.controlId, o.timeCreated, found)
        Quit:$$$ISERR(sc)
    }
    Quit sc
}

/// A namespace's window: the forwards that did not reach Shutter or that it refused, and with routers on what a router's validation
/// refused. Then what the receivers have taken since.
ClassMethod OfNamespace(request As Shutter.Msg.ScheduledCensus, now As %String, settings As %DynamicObject, found As %DynamicObject) As %Status [ Private ]
{
    Set ns = request.Namespace, refusals = []
    Set from = ##class(Shutter.Util.FailureCensus).Odbc(request.FromUTC), to = ##class(Shutter.Util.FailureCensus).Odbc(request.ToUTC)
    If settings.%Get("routers") {
        Set read = ##class(Shutter.Util.CensusReader).Refusals(ns, from, to, settings."max_headers")
        If 'read.readable Quit $$$ERROR($$$GeneralError, read.error)
        If read.truncated Do found.reasons.%Push("refusal_cap_hit")
        If ..LogShort(read.logFrom, read.firstHeader) Do found.reasons.%Push("log_shorter_than_messages")
        Set refusals = read.refusals
    }
    Set read = ##class(Shutter.Util.CensusReader).Forwards(ns, from, to, settings."max_headers")
    If 'read.readable Quit $$$ERROR($$$GeneralError, read.error)
    If read.truncated Do found.reasons.%Push("forward_cap_hit")
    Set sc = ..TakeForwards(ns, read.forwards, refusals, now, settings, found)
    Quit:$$$ISERR(sc) sc
    If found.reasons.%Size() > 0 Set found.completeness = "incomplete"
    // Also with routers off: a group outlives its switch, and a refusal can come by its handler's forward.
    Set sc = ..TakeRefusals(ns, refusals, now, settings, found)
    Quit:$$$ISERR(sc) sc
    Quit ..SettleTaken(ns)
}

/// Each refused forward into its receiver's group, by the delivery's own header, unless the message has a case after all: a second
/// forward of it may have been taken. One of a message that a service or a router refused, with no receiver to it, joins the
/// refusals.
ClassMethod TakeForwards(ns As %String, forwards As %DynamicArray, refusals As %DynamicArray, now As %String, settings As %DynamicObject, found As %DynamicObject) As %Status [ Private ]
{
    Set iter = ##class(Shutter.Util.FailureCensus).Scopes().%GetIterator()
    While iter.%GetNext(.i, .s) { Set:$ZCONVERT(s.namespace,"U")=ns named(s.item) = s.receiver }
    Set iter = forwards.%GetIterator(), sc = $$$OK, oldest = ""
    While iter.%GetNext(.i, .f) {
        If f.held {
            // A message a router refused is the router's own part when that is on.
            Continue:(f.refused'="")&&settings.%Get("routers")
            Set header = $SELECT(f.refused = "": f.origin, 1: f.refused), name = f.item, item = f.item
            If name = "" Do refusals.%Push({"router": (f.source), "header": (header), "time": (f.time)}) Continue
        } Else {
            // Its header is gone, and with it what would say which receiver it was for.
            If f.item = "" Set gone = 1 Continue
            Set item = f.item, name = $GET(named(item), item)
            Set d = ##class(Shutter.Util.EngineRead).DeliveryHeader(ns, f.origin, item)
            Set header = $SELECT(d.answer = "found": d.headerId, 1: f.origin)
        }
        Set receivers(name) = item, receivers(name, header) = f.origin, told(name, header) = f.time
        If (oldest = "") || (oldest ]] f.time) Set oldest = f.time
    }
    If $DATA(gone) Do found.reasons.%Push("forward_without_receiver")
    Set name = ""
    For {
        Set name = $ORDER(receivers(name), 1, item) Quit:name=""
        Kill covered
        // The forward came after the failure, so a case for it can be older than the forward by as long as it waited: a day is ample.
        Set sc = ..Covered(ns, name, item, ..Shift(##class(Shutter.Util.FailureCensus).Iso(oldest), -86400), now, settings."max_headers", .covered)
        Quit:$$$ISERR(sc)
        Set header = "", ids = []
        For { Set header = $ORDER(receivers(name, header), 1, origin) Quit:header=""  If '$DATA(covered(header)) && '$DATA(covered(origin)) Do ids.%Push(header) }
        Continue:ids.%Size()=0
        Set seen = ##class(Shutter.Util.CensusReader).Headers(ns, ids)
        If 'seen.readable Set sc = $$$ERROR($$$GeneralError, seen.error) Quit
        Set since = ##class(Shutter.Util.CensusReader).TakenSince(ns, item, ids)
        If 'since.readable Set sc = $$$ERROR($$$GeneralError, since.error) Quit
        Set problem = ..Problem(name, ns, item), key = ##class(Shutter.Store.Group).Key("no_case", name)
        Set iter = ids.%GetIterator()
        While iter.%GetNext(.i, .header) {
            Set h = seen.headers.%Get(header), by = since.taken.%Get(header)
            // Taken since: a copy of it, or itself, by a later try.
            Continue:(by'="")&&(by'=header)
            Continue:(by=header)&&(..Seconds(told(name,header),h.ended)>..#ENDING)
            Set sc = ..Add(problem, header, h.controlId, h.time, found)
            Quit:$$$ISERR(sc)
            // It read completed as it failed, so that it completed will not settle it.
            If h.completed Set ^Shutter.Group("mark", "census-completed", key, ns, header) = ""
        }
        Quit:$$$ISERR(sc)
    }
    Quit sc
}

/// From one of the engine's times to another, in seconds.
ClassMethod Seconds(from As %String, to As %String) As %Numeric [ Private ]
{
    Quit:(from="")||(to="") 0
    Quit ##class(Shutter.Util.Time).SecondsBetween(##class(Shutter.Util.FailureCensus).Iso(from), ##class(Shutter.Util.FailureCensus).Iso(to))
}

/// The messages of the receivers' open groups that the receiver has taken since: a copy that somebody sent from the engine's own
/// pages, or the delivery itself, run again by a person or by the engine. One that read completed as it failed needs a copy. Not a
/// router's: a message sent to it again reads completed whether it sent it on or not.
ClassMethod SettleTaken(ns As %String) As %Status [ Private ]
{
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT g.ID, g.Item, g.RuleId, g.ProblemKey, m.HeaderId FROM Shutter_Store.ProblemGroup g, Shutter_Store.GroupMember m WHERE g.Kind = 'no_case' AND g.State = 'open' AND m.GroupId = g.ID AND m.Namespace = ? AND m.State = 'open' ORDER BY m.ID", ns)
    If rs.%SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "The groups' messages could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message)
    While rs.%Next() {
        Continue:$EXTRACT(rs.%Get("RuleId"),1,7)="router:"
        Set id = rs.%Get("ID")
        If '$DATA(groups(id)) Set groups(id) = $LISTBUILD(rs.%Get("Item"), rs.%Get("ProblemKey")), ids(id) = []
        Do ids(id).%Push(rs.%Get("HeaderId"))
    }
    Set id = "", sc = $$$OK
    For {
        Set id = $ORDER(groups(id), 1, group) Quit:id=""
        Set since = ##class(Shutter.Util.CensusReader).TakenSince(ns, $LIST(group, 1), ids(id))
        If 'since.readable Set sc = $$$ERROR($$$GeneralError, since.error) Quit
        Set iter = since.taken.%GetIterator()
        While iter.%GetNext(.header, .by) {
            Continue:(by=header)&&$DATA(^Shutter.Group("mark","census-completed",$LIST(group,2),ns,header))
            Set sc = ##class(Shutter.Store.Group).Settle(id, ns, header, "closed", $SELECT(by = header: "a later try", 1: "a resend"), "", .moved)
            Quit:$$$ISERR(sc)
        }
        Quit:$$$ISERR(sc)
    }
    Quit sc
}

/// Each message a router's validation refused into the router's group, unless it has a case: a router whose bad-message handler is
/// Shutter's forwarder sent it on, and the case names that header. The messages already there are compared in the same way.
ClassMethod TakeRefusals(ns As %String, refusals As %DynamicArray, now As %String, settings As %DynamicObject, found As %DynamicObject) As %Status [ Private ]
{
    Set rule = ..RouterRule(ns), oldest = ""
    Set iter = refusals.%GetIterator()
    While iter.%GetNext(.i, .r) {
        Set routers(r.router) = "", routers(r.router, "new", r.header) = r.time
        If (oldest = "") || (oldest ]] r.time) Set oldest = r.time
    }
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT g.ID, g.Receiver, m.HeaderId, m.""At"" FROM Shutter_Store.ProblemGroup g, Shutter_Store.GroupMember m WHERE g.Kind = 'no_case' AND g.State = 'open' AND g.RuleId = ? AND m.GroupId = g.ID AND m.State = 'open'", rule)
    If rs.%SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "The routers' groups could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message)
    While rs.%Next() {
        Set routers(rs.%Get("Receiver")) = rs.%Get("ID"), routers(rs.%Get("Receiver"), "open", rs.%Get("HeaderId")) = ""
        Set at = ##class(Shutter.Util.FailureCensus).Odbc(rs.%Get("At"))
        If (oldest = "") || (oldest ]] at) Set oldest = at
    }
    Quit:oldest="" $$$OK
    Set cands = ##class(Shutter.Util.FailureCensus).Candidates(ns, "", ##class(Shutter.Util.FailureCensus).Iso(oldest), now, settings."max_headers", .capped)
    Set iter = cands.%GetIterator()
    While iter.%GetNext(.i, .c) { Set has(c.origin) = c.caseId }
    Set router = "", sc = $$$OK
    For {
        Set router = $ORDER(routers(router), 1, group) Quit:router=""
        Set problem = ..Problem(router, ns, router, rule)
        For state = "open", "new" {
            Set header = "", ids = []
            For { Set header = $ORDER(routers(router, state, header)) Quit:header=""  Do ids.%Push(header) }
            // With no case since the first of them, none of the open ones can have got one.
            Continue:(ids.%Size()=0)||((state="open")&&(cands.%Size()=0))
            Set sent = ##class(Shutter.Util.CensusReader).SentOn(ns, router, ids)
            If 'sent.readable Set sc = $$$ERROR($$$GeneralError, sent.error) Quit
            Set iter = ids.%GetIterator()
            While iter.%GetNext(.i, .header) {
                Set caseId = $GET(has(header)), on = sent.sent.%Get(header).%GetIterator()
                While on.%GetNext(.j, .h) { Set:caseId="" caseId = $GET(has(h)) }
                If state = "open" {
                    If caseId '= "" Set sc = ##class(Shutter.Store.Group).Settle(group, ns, header, "closed", "a case opened", caseId, .moved)
                } ElseIf caseId = "" {
                    Set sc = ..Add(problem, header, "", routers(router, "new", header), found)
                }
                Quit:$$$ISERR(sc)
            }
            Quit:$$$ISERR(sc)
        }
        Quit:$$$ISERR(sc)
    }
    Quit sc
}

/// Whether the event log starts later than the first message of a window, so that rows of the window are gone.
ClassMethod LogShort(logFrom As %String, firstHeader As %String) As %Boolean
{
    Quit:firstHeader="" 0
    Quit ##class(Shutter.Util.EngineRead).ReachesBack(logFrom, firstHeader) '= "yes"
}

/// The rule id of a router's group: it keeps the group apart from a receiver of that name and from another namespace's router.
ClassMethod RouterRule(ns As %String) As %String
{
    Quit $EXTRACT("router:" _ ns, 1, 64)
}

/// What a no_case group says of itself (Shutter.Store.Group.Put): the receiver, with its contact lines from the profile, or a router.
ClassMethod Problem(receiver As %String, ns As %String, item As %String, rule As %String = "") As %DynamicObject [ Private ]
{
    Set p = {"kind": "no_case", "receiver": (receiver), "namespace": (ns), "item": (item), "ruleId": (rule)}
    Set entry = $SELECT(rule = "": ##class(Shutter.Store.SiteProfile).Receiver(receiver), 1: "")
    If $ISOBJECT(entry) Set p.call = ##class(Shutter.Util.Json).Str(entry, "call"), p.runbook = ##class(Shutter.Util.Json).Str(entry, "runbook")
    Quit p
}

/// One message with no case into its group, once. A case that names it counts whatever receiver it was opened for, as in
/// Shutter.Store.Group.SettleAll, and so does Shutter's own ledger: a clone of its own, or a message a person closed or a resend
/// delivered. It is there already when a group of the problem has it or had it, closed ones too, or counted it when it was full.
ClassMethod Add(problem As %DynamicObject, header As %String, controlId As %String, time As %String, found As %DynamicObject) As %Status [ Private ]
{
    Set key = ##class(Shutter.Store.Group).Key("no_case", problem.receiver, problem.ruleId), ns = problem.namespace, n = 0
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store."Case" WHERE SourceNamespace = :ns AND OriginHeaderId = :header)
    If SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "The cases could not be read: SQLCODE " _ SQLCODE)
    Quit:n>0 $$$OK
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.ResendRecord WHERE Namespace = :ns AND NewHeaderId = :header)
    If SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "The resend ledger could not be read: SQLCODE " _ SQLCODE)
    Quit:n>0 $$$OK
    Set state = ..Settled(ns, header, .by, .sc)
    Quit:$$$ISERR(sc)||(state'="") sc
    Set found.noCase = found.noCase + 1
    Quit:$DATA(^Shutter.Group("mark","census-counted",key,ns,header)) $$$OK
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.GroupMember m, Shutter_Store.ProblemGroup g
         WHERE m.Namespace = :ns AND m.HeaderId = :header AND g.ID = m.GroupId AND g.ProblemKey = :key)
    If SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "The groups could not be read: SQLCODE " _ SQLCODE)
    Quit:n>0 $$$OK
    // Ids are text wherever they are shown, though they look like numbers.
    Set message = {"namespace": (ns), "headerId": (header _ ""), "controlId": (controlId _ ""), "at": (##class(Shutter.Util.FailureCensus).Iso(time))}
    Set sc = ##class(Shutter.Store.Group).Put(problem, message, .group, .opened, .added)
    Quit:$$$ISERR(sc) sc
    If added && (##class(Shutter.Store.GroupMember).IdOf(group.%Id(), ns, header) = "") Set ^Shutter.Group("mark", "census-counted", key, ns, header) = ""
    Quit $$$OK
}

/// The open groups' messages that a case or the resend ledger has settled since. The groups' own comparison goes by the
/// delivery's header alone (Shutter.Store.Group.SettleAll); this one by the census's link, for a case that names another header of
/// the session. For each group at most once a minute, and the watched namespace is read only when a case has opened there since. A
/// router's group is compared with the cases when its namespace is read.
ClassMethod Look(now As %String) As %Status
{
    Set all = $$$OK
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, Receiver, Namespace, Item, RuleId, FirstAt FROM Shutter_Store.ProblemGroup WHERE State = 'open' AND Kind = 'no_case' ORDER BY ID")
    If rs.%SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "The open groups could not be read: SQLCODE " _ rs.%SQLCODE)
    While rs.%Next() {
        Set id = rs.%Get("ID"), open(id) = "", open(##class(Shutter.Store.Group).Key("no_case", rs.%Get("Receiver"), rs.%Get("RuleId"))) = ""
        Set last = $GET(^Shutter.Group("mark", "census-look", id))
        If last '= "" Set waited = ##class(Shutter.Util.Time).SecondsBetween(last, now) Continue:(waited'<0)&&(waited<..#LOOKEVERY)
        Kill covered
        Set sc = ..FromLedger(id)
        // A case names its origin a moment after it opens, so each look goes back a minute into the last one.
        If $$$ISOK(sc) && ($EXTRACT(rs.%Get("RuleId"), 1, 7) '= "router:") {
            Set from = $SELECT(last = "": rs.%Get("FirstAt"), 1: ..Shift(last, -60))
            Set sc = ..Covered(rs.%Get("Namespace"), rs.%Get("Receiver"), rs.%Get("Item"), from, now, 10000, .covered)
        }
        Set header = ""
        For {
            Quit:$$$ISERR(sc)
            Set header = $ORDER(covered(header), 1, caseId) Quit:header=""
            Continue:##class(Shutter.Store.GroupMember).IdOf(id,rs.%Get("Namespace"),header)=""
            Set sc = ##class(Shutter.Store.Group).Settle(id, rs.%Get("Namespace"), header, "closed", "a case opened", caseId, .moved)
        }
        If $$$ISERR(sc) { Set all = $$$ADDSC(all, sc) } Else { Set ^Shutter.Group("mark", "census-look", id) = now }
    }
    // What was kept for a group goes with it. Asked again, since a group can have opened while the others were compared.
    For part = "census-look", "census-counted", "census-completed" {
        Set k = ""
        For {
            Set k = $ORDER(^Shutter.Group("mark", part, k)) Quit:k=""
            Continue:$DATA(open(k))
            &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.ProblemGroup WHERE ActiveKey = :k)
            If (SQLCODE = 0) && (n = 0) Kill ^Shutter.Group("mark", part, k)
        }
    }
    Quit all
}

/// A group's messages that the resend ledger has settled since they were counted: nobody should go and send them again.
ClassMethod FromLedger(groupId As %String) As %Status [ Private ]
{
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT m.Namespace, m.HeaderId FROM Shutter_Store.GroupMember m WHERE m.GroupId = ? AND m.State = 'open' AND EXISTS (SELECT 1 FROM Shutter_Store.ResendRecord r WHERE r.Namespace = m.Namespace AND r.OriginHeaderId = m.HeaderId)", groupId)
    If rs.%SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "The resend ledger could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message)
    Set sc = $$$OK
    While rs.%Next() {
        Set state = ..Settled(rs.%Get("Namespace"), rs.%Get("HeaderId"), .by, .sc)
        Quit:$$$ISERR(sc)
        Continue:state=""
        Set sc = ##class(Shutter.Store.Group).Settle(groupId, rs.%Get("Namespace"), rs.%Get("HeaderId"), state, by, "", .moved)
        Quit:$$$ISERR(sc)
    }
    Quit sc
}

/// How the resend ledger has settled a delivery (CONTRACTS 17.8): "closed" when an outage's resend delivered it or found it at the
/// receiver, "handled_by_hand" when a person recorded it as typed in, by that person, or "". A copy that failed can be sent again
/// in its turn, under the copy's own header, so the copies are followed.
ClassMethod Settled(ns As %String, header As %String, Output by As %String, Output sc As %Status) As %String [ Private ]
{
    Set by = "", sc = $$$OK, state = "", all = $LISTBUILD(header), n = 0
    While (state = "") && ($LISTLENGTH(all) > n) {
        Set n = n + 1
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT State, NewHeaderId, RecordedBy FROM Shutter_Store.ResendRecord WHERE Namespace = ? AND OriginHeaderId = ? ORDER BY ID", ns, $LIST(all, n))
        If rs.%SQLCODE < 0 Set sc = $$$ERROR($$$GeneralError, "The resend ledger could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message) Quit
        While rs.%Next() {
            Set copy = rs.%Get("NewHeaderId")
            If rs.%Get("State") = "handled_by_hand" { Set state = "handled_by_hand", by = rs.%Get("RecordedBy") } ElseIf $LISTFIND($LISTBUILD("completed", "closed_as_present"), rs.%Get("State")) && (state = "") { Set state = "closed", by = "Shutter's resend" }
            If (copy '= "") && '$LISTFIND(all, copy) Set all = all _ $LISTBUILD(copy)
        }
    }
    Quit state
}

/// The deliveries to an item that have a case opened since from, by the census's own link (Shutter.Util.FailureCensus.Link):
/// covered(header) = case. The delivery the case names, or the one message the session of the header it names sent the item. The
/// header a case names is there as well, whatever it is. With no receiver, any receiver's cases.
ClassMethod Covered(ns As %String, receiver As %String, item As %String, from As %String, now As %String, cap As %Integer, Output covered) As %Status [ Private ]
{
    Set cands = ##class(Shutter.Util.FailureCensus).Candidates(ns, receiver, from, now, cap, .capped)
    Quit:cands.%Size()=0 $$$OK
    Set read = ##class(Shutter.Util.CensusReader).Sessions(ns, item, ..OriginsOf(cands))
    If 'read.readable Quit $$$ERROR($$$GeneralError, "The sessions of " _ ns _ " could not be read: " _ read.error)
    Set iter = cands.%GetIterator()
    While iter.%GetNext(.i, .c) {
        Set covered(c.origin) = c.caseId, session = read.sessions.%Get(c.origin)
        Continue:session.messages'=1
        Set headers = session.headers.%GetIterator()
        While headers.%GetNext(.j, .h) { Set covered(h) = c.caseId }
    }
    Quit $$$OK
}

/// The headers the cases name, each once.
ClassMethod OriginsOf(cands As %DynamicArray) As %DynamicArray [ Private ]
{
    Set ids = [], iter = cands.%GetIterator()
    While iter.%GetNext(.i, .c) { If '$DATA(seen(c.origin)) Set seen(c.origin) = "" Do ids.%Push(c.origin) }
    Quit ids
}

/// Why something was not counted, for Group Watch's status, or "": a source that could not be read, or a run that never ended.
ClassMethod Trouble(scopes As %DynamicArray, now As %String = "") As %String
{
    Set:now="" now = ##class(Shutter.Util.Time).NowUTC()
    Set iter = scopes.%GetIterator()
    While iter.%GetNext(.i, .s) { Set names("census", s.receiver) = s.receiver, names("census-ns", $ZCONVERT(s.namespace, "U")) = "the forwards of " _ $ZCONVERT(s.namespace, "U") }
    For part = "census", "census-ns" {
        Set name = ""
        For {
            Set name = $ORDER(names(part, name), 1, shown) Quit:name=""
            Set problem = $GET(^Shutter.Group("mark", part, name, "problem")), out = $GET(^Shutter.Group("mark", part, name, "out"))
            If problem '= "" Set by($LIST(problem, 1)) = $GET(by($LIST(problem, 1))) _ $LISTBUILD(shown)
            If (problem = "") && (out '= "") && (##class(Shutter.Util.Time).SecondsBetween($LIST(out, 3), now) > ..#SENDAGAIN) Set late = $GET(late) _ $LISTBUILD(shown)
        }
    }
    Set text = "", words = ""
    For {
        Set words = $ORDER(by(words), 1, list) Quit:words=""
        Set text = text _ $SELECT(text = "": "", 1: " ") _ "Not counted since it could not be read, which is not zero failures: " _ $LISTTOSTRING(list, ", ") _ ". " _ words _ "."
    }
    If $DATA(late) Set text = text _ $SELECT(text = "": "", 1: " ") _ "A run has waited over an hour for the item Failure Census: " _ $LISTTOSTRING(late, ", ") _ ". Is the item on?"
    Quit text
}

/// The Doctor's lines, from the marks alone: {"receivers": [...], "namespaces": [...]}, each with how far it has read, its last run, how many
/// it found with no case (null when it could not read, never 0), what it left out and why it could not read.
ClassMethod Doctor(scopes As %DynamicArray, settings As %DynamicObject) As %DynamicObject
{
    Set out = {"receivers": [], "namespaces": []}
    Set iter = scopes.%GetIterator()
    While iter.%GetNext(.i, .s) {
        Set ns = $ZCONVERT(s.namespace, "U"), namespaces(ns) = ""
        Set line = {"receiver": (s.receiver), "namespace": (ns)}
        Do ..Line("census", s.receiver, line), out.receivers.%Push(line)
        Set id = "", n = 0
        For { Set id = $ORDER(^Shutter.Group("mark", "census", s.receiver, "later", id)) Quit:id=""  Set n = n + 1 }
        Do line.%Set("still_on_their_way", n, "number"), line.%Set("not_followed", +$GET(^Shutter.Group("mark", "census", s.receiver, "missed")), "number")
    }
    Set ns = ""
    For {
        Set ns = $ORDER(namespaces(ns)) Quit:ns=""
        Set line = {"namespace": (ns)}
        Do line.%Set("routers", ''settings.%Get("routers"), "boolean")
        Do ..Line("census-ns", ns, line), out.namespaces.%Push(line)
    }
    Quit out
}

ClassMethod Line(part As %String, name As %String, line As %DynamicObject) [ Private ]
{
    Set last = $GET(^Shutter.Group("mark", part, name, "last")), problem = $GET(^Shutter.Group("mark", part, name, "problem")), left = $GET(^Shutter.Group("mark", part, name, "left"))
    Set readTo = $GET(^Shutter.Group("mark", part, name))
    Do line.%Set("read_to", readTo, $SELECT(readTo = "": "null", 1: "string"))
    If part = "census" Do line.%Set("last_run", $LISTGET(last, 1), $SELECT($LISTGET(last, 1) = "": "null", 1: "string"))
    Do line.%Set("last_at", $LISTGET(last, 2), $SELECT(last = "": "null", 1: "string"))
    Set unread = (problem '= "") || (last = "")
    Do line.%Set("completeness", $SELECT(problem '= "": "unknown", 1: $LISTGET(last, 3)), $SELECT((problem = "") && (last = ""): "null", 1: "string"))
    Do line.%Set("no_case", $SELECT(unread: "", 1: $LISTGET(last, 4)), $SELECT(unread: "null", 1: "number"))
    Do line.%Set("reasons", $SELECT(unread || ($LISTGET(last, 5) = ""): [], 1: ##class(%DynamicArray).%FromJSON($LISTGET(last, 5))))
    If left = "" { Do line.%Set("left_out", "", "null") } Else { Set line."left_out" = {"from": ($LIST(left, 1)), "to": ($LIST(left, 2))} }
    Do line.%Set("error", $LISTGET(problem, 1), $SELECT(problem = "": "null", 1: "string"))
    Do line.%Set("since", $LISTGET(problem, 2), $SELECT(problem = "": "null", 1: "string"))
}

/// A no_case group's sentences (CONTRACTS 21.4): how many are still open, whether anyone was told, and where to find them.
ClassMethod Words(group As Shutter.Store.Group) As %DynamicArray
{
    Set words = [], id = group.%Id(), rows = 0, told = 0, router = ($EXTRACT(group.RuleId, 1, 7) = "router:"), open = (group.State = "open")
    If id '= "" {
        Set subject = "group:" _ id
        &sql(SELECT COUNT(*) INTO :rows FROM Shutter_Store.GroupMember WHERE GroupId = :id)
        &sql(SELECT COUNT(*) INTO :told FROM Shutter_Store.Notice WHERE Subject = :subject AND State IN ('raised', 'mailed'))
    }
    Set n = $SELECT(open: group.OpenCount, 1: rows) + group.Overflow, one = (n = 1), many = n _ " message" _ $SELECT(one: "", 1: "s")
    Set have = $SELECT('open: "had", one: "has", 1: "have")
    If router {
        Do words.%Push(group.Receiver _ " did not send on " _ many _ " that did not pass its validation, and " _ $SELECT(one: "it ", 1: "they ") _ have _ " no case in Shutter.")
    } Else {
        Do words.%Push(many _ " to " _ group.Receiver _ " failed and " _ have _ " no case in Shutter.")
    }
    Quit:'open words
    If 'told Do words.%Push("Nobody has been told by Shutter.")
    Do words.%Push("Find " _ $SELECT(one: "it", 1: "them") _ " in the Message Viewer" _ $SELECT(group.Namespace = "": "", 1: " of " _ group.Namespace) _ " by the header id" _ $SELECT(one: "", 1: "s") _ " below.")
    Set settled = rows - group.OpenCount
    If settled > 0 Do words.%Push(settled _ " more in this group " _ $SELECT(settled = 1: "is", 1: "are") _ " settled.")
    Quit words
}

/// An ISO UTC time moved by so many seconds.
ClassMethod Shift(iso As %String, seconds As %Integer) As %String [ Private ]
{
    Quit $PIECE(##class(Shutter.Util.Time).PlusMillis(iso, seconds * 1000), ".", 1) _ "Z"
}

}
