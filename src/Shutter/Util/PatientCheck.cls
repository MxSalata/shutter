/// The patient check before a message is sent again: is anything newer for its patients, or for its orders, already at the
/// receiver, or still open with Shutter? Every PID in the message is found by name (an ORU can carry several patients), and
/// every PID-3 repetition is a key: identifier and authority, the authority from PID-3.4.1 then PID-3.4, as
/// Shutter.Util.OperationKey reads it. A key with a blank authority is unknown, and holds that patient.
///
/// Two scopes (docs/design-1.4.0.md, part 1). The patient-wide rule (scope patient) is for ADT and every other message, an
/// order or result with no order number, and any message at a receiver whose category is not orders_results: in the source
/// namespace, the item's headers newer than the origin that are Queued, Delivered or Completed, whose body shares a key, hold
/// the message; so does a newer body that can't be read. A message is as old as its first header: a clone made by Shutter's
/// runs, known by the ledger's NewHeaderId rows (Shutter.Store.ResendRecord), counts when the message it was made from is the
/// newer one, whichever run sent it, and is passed over when that message is the older one or the candidate itself. A hand
/// resend's clone has no row and counts by its own header, which is right: someone else is resending. A newer message a
/// person typed in at the receiver (Shutter.Util.HandEntry) counts too, though its header reads Error, and so does one the
/// receiver refused from Shutter because it already had it, and one that failed unless its log shows that it never got there or
/// that the receiver refused it (Fate). Then Shutter's unresolved cases for the patient at this receiver:
/// every state but resolved, since blocked, escalated and failed still need a person; the candidate's own case and the cases
/// of the same approved set are left out.
///
/// A merge or a change of an identifier names the patient in MRG-1, so there the MRG-1 of either message is read as PID-3 is, and
/// so is the patient that an unresolved case merges.
///
/// A newer message that may be this patient's holds as one that is: it has no PID though its type is about a patient
/// (AboutNobody), a PID without an identifier, or the same identifier with no authority (Doubt). Another identifier with no
/// authority holds nothing, or a feed that never sends one would hold every message. A merge or an identity change that names
/// the patient's identifier with no authority holds in the same way. An order or result proven to be about
/// other orders passes, as one of the same patient does.
///
/// The order rule (scope order) is for an ORM, OML, OMG, OMI, ORU or OUL at an orders_results receiver with an order number
/// (Orders): a newer message on the same or a linked order holds it, whatever its patient and its status (N1); a newer
/// message for the same patient that can't be shown to be about other orders, or that replaces an order, holds it (N2); a
/// merge or an identity change of the patient after its creation holds it (N3, Identities); and Shutter's unresolved case
/// at the receiver holds it unless its message is about other orders (N4). What can't be read holds (N5).
///
/// A hold on any patient of a message holds the whole message, since Shutter never splits or edits one. More than CAP newer
/// headers holds the patient, and says so. The patient check reads merges and identity changes only where they pass through
/// this namespace; one made elsewhere is not seen.
Class Shutter.Util.PatientCheck [ Abstract ]
{

/// The most newer headers read; one more holds the patient.
Parameter CAP = 2000;

/// The most newer headers that failed whose log rows the patient-wide rule reads; one more holds the patient.
Parameter FAILEDCAP = 20000;

/// The most ADT bodies the merge read takes after a message; one more holds every candidate.
Parameter IDENTITYCAP = 5000;

/// The most keys that the reads of Shutter's own cases name one by one (Few).
Parameter FEW = 20;

/// The message types the order rule takes (MSH-9.1).
Parameter ORDERTYPES = ",ORM,OML,OMG,OMI,ORU,OUL,";

/// The ADT events that merge or change a patient's identifiers (MSH-9.2).
Parameter IDENTITYEVENTS = ",A18,A24,A30,A34,A35,A36,A37,A39,A40,A41,A42,A44,A45,A46,A47,A48,A49,A50,A51,";

/// The message types (MSH-9.1) that carry no patient by design: acknowledgements, master files, staff, stock and the network's,
/// equipment's and inventory's own messages, and the queries and replies with no PID in any structure of HL7 2.5.1 or 2.7.1. One of
/// these without a PID holds nothing. A display's text (UDM, DSR) is not among them: it can be a result, with the patient's number in
/// URD or QRD.
Parameter NOPATIENT = ",ACK,MCF,MFN,MFK,MFD,MFQ,MFR,PMU,OMS,ORS,OMN,ORN,NMQ,NMD,NMR,EAC,EAN,EAR,ESU,ESR,INU,INR,LSU,LSR,SSU,SSR,TCU,TCR,CCQ,EDR,EQQ,ERP,ORA,OSQ,QBP,QCK,QCN,QRY,QSB,QVR,RDY,RPL,RQQ,RTB,SDR,SLR,SPQ,STC,SUR,TBR,VQQ,VXQ,";

/// The same for one event of a type that is about a patient otherwise (MSH-9.1 and 9.2): a bed's status, and a slot of a schedule
/// that is blocked or opened again.
Parameter NOPATIENTEVENTS = ",ADT^A20,SIU^S23,SIU^S24,";

/// The order control codes (ORC-1) of a replacement, which may carry new order numbers.
Parameter REPLACEMENTS = ",RP,RU,RO,RQ,RR,XO,XR,XX,";

/// The check for the stored message of <var>originHeaderId</var> to <var>item</var> in <var>ns</var>, at
/// <var>receiver</var> (a case's Receiver). <var>exclude</var> is a $LIST of case ids left out: the candidate's own and
/// the approved set's. <var>members</var> is a $LIST of the set's (or the run's) header ids, which both rules leave
/// out of the newer messages while the engine has not delivered them, since the set's header id order already keeps them. {"hold", "scope", "patients": [{"pid",
/// "keys": [{"identifier", "authority"}], "hold", "rule", "why", "newer", "cases"}], "why", "older", "read_ms",
/// "headers_read"}. older is the control id of a newer result of another order for the same patient that reached the
/// receiver and did not hold it, or "".
ClassMethod Check(ns As %String, item As %String, originHeaderId As %String, receiver As %String, exclude As %List = "", members As %List = "") As %DynamicObject
{
    Set t0 = $ZHOROLOG
    Set out = {"hold": false, "scope": "patient", "patients": [], "why": "", "older": "", "read_ms": 0, "headers_read": 0}
    Set msg = ..Body(ns, originHeaderId, .created)
    If '$ISOBJECT(msg) {
        Do out.%Set("hold", 1, "boolean")
        Set out.why = "the stored message could not be read"
        Quit out
    }
    // A copy in its message's place is as old as the message, for a merge as for a newer message (Newer).
    Set first = ##class(Shutter.Util.HandEntry).First(ns, originHeaderId)
    Do:first'=originHeaderId ..Body(ns, first, .created)
    Set out.patients = ..Patients(msg, .merged)
    If out.patients.%Size() = 0 {
        Do out.%Set("hold", 1, "boolean")
        Set out.why = "the message holds no PID, so its patient cannot be checked"
        Quit out
    }
    Set mine = ..Orders(msg)
    Set byOrder = ..OrderScope(msg, receiver, mine)
    Set:byOrder out.scope = "order"
    Set newer = ..Newer(ns, item, originHeaderId, .why, byOrder, members)
    Set out."headers_read" = $LISTLENGTH(newer)
    // Each newer body read once for the pass: its patients' keys, its orders and its control id.
    Kill info
    If why = "" Do ..ReadNewer(ns, newer, .info)
    // The order rule's message-wide reads: N1 (a newer message on the same or a linked order, any patient, any status) and
    // the merge read (N3), once.
    Set whole = ""
    If (why = "") && byOrder Set whole = ..SameOrder(.info, mine)
    Set identity = ""
    If (why = "") && byOrder && (whole = "") Set identity = ..IdentityRead(ns, originHeaderId)
    Set iter = out.patients.%GetIterator()
    While iter.%GetNext(.at, .p) {
        Continue:p.hold
        If why '= "" {
            Do ..Held(p, $SELECT(why [ "more than": "cap", 1: "unreadable"), why)
            Continue
        }
        If $ISOBJECT(whole) {
            Do ..Held(p, whole.rule, whole.why)
            Set p.newer = whole.newer
            Continue
        }
        If byOrder {
            Do ..OrderPatient(p, .info, mine, identity, created, receiver, exclude, out)
        } Else {
            Do ..PatientWide(p, .info, receiver, exclude, $GET(merged(at + 1)))
        }
    }
    Set held = 0
    Set iter = out.patients.%GetIterator()
    While iter.%GetNext(, .p) { Set:p.hold held = held + 1 }
    If held {
        Do out.%Set("hold", 1, "boolean")
        Set out.why = $SELECT(out.patients.%Size() > 1: held _ " of the message's " _ out.patients.%Size() _ " patients held, so the whole message waits: Shutter never splits or edits a message", 1: out.patients.%Get(0).why)
        If $ISOBJECT(whole) Set out.why = whole.why
        Set out.older = ""
    }
    Set out."read_ms" = $NUMBER(($ZHOROLOG - t0) * 1000, 0)
    Quit out
}

/// Today's patient-wide rule for one patient, with the unreadable tightening: the first newer header (Queued, Delivered,
/// Completed, or one that may have reached the receiver) whose body can't be read or shares a key holds it; then Shutter's unresolved cases at the receiver.
/// <var>merged</var>, the numbers that the message itself merges into this patient or changes (Patients), count as the patient's own.
ClassMethod PatientWide(p As %DynamicObject, ByRef info, receiver As %String, exclude As %List, merged As %DynamicArray = "")
{
    Set keys = p.keys, own = keys.%Size()
    If $ISOBJECT(merged) {
        Set keys = []
        For list = p.keys, merged {
            Set ik = list.%GetIterator()
            While ik.%GetNext(, .k) { Do keys.%Push(k) }
        }
        // Its numbers with no authority: one alone holds nothing, a newer message that names it does.
        Set ik = merged.%GetIterator()
        While ik.%GetNext(, .k) { Set:k.authority="" bare(..Sub(k.identifier)) = "" }
    }
    Do ..Places(keys, .places), ..Ids(keys, .ids)
    For i = 1:1:+$GET(info) {
        Continue:'..Reached(info(i, "status"))
        If info(i, "unreadable") {
            Do ..Held(p, "unreadable", "the newer message in header " _ info(i, "id") _ " could not be read, so it can't be shown to be for another patient")
            Quit
        }
        If ..Shares(keys, .places, info(i, "keys"), .key, .place) {
            Do ..Held(p, "same_patient", "a newer message for " _ ..KeyWords(key) _ $SELECT(place < own: "", 1: ", which this message merges,") _ ..Arrived(info(i, "status"), info(i, "time")) _ " (control id " _ info(i, "control") _ ")")
            Set p.newer = {"header": (info(i, "id")), "time": (info(i, "time")), "control": (info(i, "control")), "key": (key)}
            Quit
        }
        // A merge or a change of the patient's number names it in MRG-1 alone: an older message would bring the old number back.
        If $ISOBJECT(info(i, "merged")) && ..Shares(keys, .places, info(i, "merged"), .key, .place) {
            Do ..Held(p, "same_patient", "a newer merge of " _ ..KeyWords(key) _ $SELECT(place < own: "", 1: ", which this message merges,") _ ..Arrived(info(i, "status"), info(i, "time")) _ " (control id " _ info(i, "control") _ ")")
            Set p.newer = {"header": (info(i, "id")), "time": (info(i, "time")), "control": (info(i, "control")), "key": (key)}
            Quit
        }
        Set doubt = ..Doubt(.ids, info(i, "keys"), info(i, "noPatient")), what = "message"
        If (doubt = "") && $ISOBJECT(info(i, "merged")) Set doubt = ..Doubt(.ids, info(i, "merged"), ""), what = "merge"
        If (doubt = "") && $DATA(bare) Set doubt = ..DoubtOfMine(.bare, info(i, "keys")), what = "message"
        If (doubt = "") && $DATA(bare) && $ISOBJECT(info(i, "merged")) Set doubt = ..DoubtOfMine(.bare, info(i, "merged")), what = "merge"
        If doubt '= "" {
            Do ..HeldInDoubt(p, .info, i, doubt, info(i, "time"), what)
            Quit
        }
    }
    Quit:p.hold
    Set cases = ..OpenCases(keys, receiver, exclude, 0, .unread, .best, 1, .how)
    If unread '= "" {
        Do ..Held(p, "unreadable", unread)
    } ElseIf cases.%Size() {
        Set words = $SELECT(how = 2: "identifier " _ keys.%Get(best).identifier _ " with no assigning authority", 1: ..KeyWords(keys.%Get(best))) _ $SELECT(best < own: "", 1: ", which this message merges,")
        If how {
            Set words = "merge of " _ words
        } Else {
            Set words = "case for " _ $SELECT(best < own: "this patient", 1: words)
        }
        Do ..Held(p, "open_case", "Shutter still has an unresolved " _ words _ " at this receiver: " _ ..CaseWords(cases))
        Set p.cases = cases
    }
}

/// The order rule for one patient, after N1: N2 (a newer message for the patient, reached, not proven about other orders,
/// or a replacement), N3 (a merge or an identity change), N4 (an unresolved case not proven about other orders).
ClassMethod OrderPatient(p As %DynamicObject, ByRef info, mine As %DynamicArray, identity As %DynamicObject, created As %String, receiver As %String, exclude As %List, out As %DynamicObject)
{
    Do ..Places(p.keys, .places), ..Ids(p.keys, .ids)
    // N2.
    For i = 1:1:+$GET(info) {
        Continue:'..Reached(info(i, "status"))
        Continue:(info(i, "unreadable"))
        Set theirs = info(i, "orders")
        If '..Shares(p.keys, .places, info(i, "keys"), .key) {
            Set doubt = ..Doubt(.ids, info(i, "keys"), info(i, "noPatient"))
            Continue:doubt=""
            Continue:(..Replacement(theirs)="")&&..OtherOrders(mine, theirs)
            Do ..HeldInDoubt(p, .info, i, doubt, ..Clock(info(i, "time")))
            Quit
        }
        Set lead = "a newer message for " _ ..KeyWords(key)
        Set rp = ..Replacement(theirs)
        If rp '= "" {
            Do ..Held(p, "replacement", lead _ " replaces an order (ORC-1 " _ rp _ "), and a replacement may carry new order numbers")
            Set p.newer = {"header": (info(i, "id")), "time": (info(i, "time")), "control": (info(i, "control")), "key": (key)}
            Quit
        }
        If ..OtherOrders(mine, theirs) {
            // The card says of it that it reached the receiver, so not one that only may have.
            Set:(out.older="")&&(info(i, "status")'="unanswered")&&(info(i, "status")'="unruled") out.older = info(i, "control")
            Continue
        }
        Do ..Held(p, "same_patient", lead _ ..Arrived(info(i, "status"), ..Clock(info(i, "time"))) _ " (control id " _ info(i, "control") _ "), and " _ ..NotOtherWords(mine, theirs))
        Set p.newer = {"header": (info(i, "id")), "time": (info(i, "time")), "control": (info(i, "control")), "key": (key)}
        Quit
    }
    Quit:p.hold
    // N3: the merge read of the namespace, then Shutter's own cases on a merge or an identity change.
    If '$ISOBJECT(identity) {
        Do ..Held(p, "unreadable", "the merge read could not be made, so a merge of this patient can't be ruled out")
        Quit
    }
    If identity.why '= "" {
        Do ..Held(p, $SELECT(identity.cap: "cap", 1: "unreadable"), identity.why)
        Quit
    }
    Set ei = identity.events.%GetIterator()
    While ei.%GetNext(, .e) {
        If ..Shares(p.keys, .places, e.keys, .key) {
            Do ..Held(p, "identity", "an ADT^" _ e.event _ " at " _ ..Clock(e.time) _ " (" _ $SELECT(e.header '= "": "header " _ e.header, 1: "body " _ e.body) _ ") merges or changes " _ ..KeyWords(key) _ ", after this message was created: the receiver may hold the patient under another identifier")
            Quit
        }
        Set doubt = ..Doubt(.ids, e.keys, "")
        If doubt '= "" {
            Do ..Held(p, "unreadable", "an ADT^" _ e.event _ " at " _ ..Clock(e.time) _ " (" _ $SELECT(e.header '= "": "header " _ e.header, 1: "body " _ e.body) _ "), after this message was created, " _ doubt _ ", so a merge or a change of this patient can't be ruled out")
            Quit
        }
    }
    Quit:p.hold
    Set merge = ..IdentityCase(p.keys, created, .unread)
    If unread '= "" {
        Do ..Held(p, "unreadable", unread)
        Quit
    }
    If merge '= "" {
        Do ..Held(p, "identity", "Shutter's case " _ $LIST(merge, 1) _ " is a merge naming " _ $LIST(merge, 2) _ ", opened after this message was created")
        Quit
    }
    // N4.
    Set cases = ..OpenCases(p.keys, receiver, exclude, 1, .unread)
    If unread '= "" {
        Do ..Held(p, "unreadable", unread)
        Quit
    }
    Set kept = [], same = 0, unread = 0
    Set ci = cases.%GetIterator()
    While ci.%GetNext(, .c) {
        Set copy = ##class(Shutter.Util.MessageCopy).Of($NAMESPACE, c.sourceHeaderId)
        If '$ISOBJECT(copy) {
            Set unread = 1
            Do kept.%Push({"caseId": (c.caseId), "state": (c.state)})
            Continue
        }
        Set theirs = ..Orders(copy)
        If (..Replacement(theirs) = "") && ..OtherOrders(mine, theirs) Continue
        Set:..SameOrder1(mine, theirs)'="" same = 1
        Do kept.%Push({"caseId": (c.caseId), "state": (c.state)})
    }
    If kept.%Size() {
        Set p.cases = kept
        If same {
            Do ..Held(p, "open_case", "Shutter still has an unresolved case on the same order at this receiver: " _ ..CaseWords(kept))
        } ElseIf unread {
            Do ..Held(p, "unreadable", "Shutter still has an unresolved case for this patient at this receiver whose stored copy could not be read, so it can't be shown to be about another order: " _ ..CaseWords(kept))
        } Else {
            Do ..Held(p, "open_case", "Shutter still has an unresolved case for this patient at this receiver, whose message can't be shown to be about another order: " _ ..CaseWords(kept))
        }
    }
}

/// N1 over the newer bodies, pure on what was read: the first newer header whose body can't be read, or that carries an
/// order group related to one of mine, as {"rule", "why", "newer"}, or "".
ClassMethod SameOrder(ByRef info, mine As %DynamicArray) As %DynamicObject
{
    For i = 1:1:+$GET(info) {
        If info(i, "unreadable") Return {"rule": "unreadable", "why": ("the newer message in header " _ info(i, "id") _ " could not be read, so it can't be shown to be about another order"), "newer": {"header": (info(i, "id"))}}
        Set m = ..SameOrder1(mine, info(i, "orders"))
        Continue:m=""
        Set what = $SELECT($LIST(m, 2): "an order linked to this one (" _ $LIST(m, 1) _ ")", 1: "the same order (" _ $LIST(m, 1) _ ")")
        Set newer = {"header": (info(i, "id")), "time": (info(i, "time")), "control": (info(i, "control"))}
        If ..Reached(info(i, "status")) Return {"rule": ($SELECT($LIST(m, 2): "linked_order", 1: "same_order")), "why": ("a newer message on " _ what _ ..Arrived(info(i, "status"), ..Clock(info(i, "time"))) _ " (control id " _ info(i, "control") _ ")"), "newer": (newer)}
        Return {"rule": ($SELECT($LIST(m, 2): "linked_order", 1: "same_order")), "why": ("a newer message on " _ what _ ", header " _ info(i, "id") _ ", reads " _ ..StatusWord(info(i, "status")) _ ": a person decides the order's messages together"), "newer": (newer)}
    }
    Quit ""
}

/// The first related pair of two messages' order groups: $LISTBUILD(words, linked), or "".
ClassMethod SameOrder1(mine As %DynamicArray, theirs As %DynamicArray) As %List
{
    Set ia = mine.%GetIterator()
    While ia.%GetNext(, .a) {
        Set ib = theirs.%GetIterator()
        While ib.%GetNext(, .b) {
            Set m = ..Related(a, b)
            Return:m'="" m
        }
    }
    Quit ""
}

/// Whether the order rule applies: the receiver's category is orders_results, MSH-9.1 an order or result type, and an
/// order group carries a number.
ClassMethod OrderScope(msg As EnsLib.HL7.Message, receiver As %String, orders As %DynamicArray) As %Boolean
{
    Quit:..Category(receiver)'="orders_results" 0
    Set type = $ZCONVERT(msg.GetValueAt("MSH:9.1"), "U")
    Quit:(type="")||'(..#ORDERTYPES [ ("," _ type _ ",")) 0
    Set iter = orders.%GetIterator()
    While iter.%GetNext(, .g) { Return:$ISOBJECT(g.placer)||$ISOBJECT(g.filler) 1 }
    Quit 0
}

/// The receiver's category in the site profile, or "".
ClassMethod Category(receiver As %String) As %String
{
    Set entry = ##class(Shutter.Store.SiteProfile).Receiver(receiver)
    Quit ##class(Shutter.Util.Json).Str(entry, "category")
}

/// Every order group of a message, read by segment name: an ORC starts a group and the OBR after it joins it, and an OBR
/// with no ORC before it in its group starts its own. Each group: {"placer", "filler" (each {"id", "ns"}, or null),
/// "parents": [{"kind": "placer|filler", "id", "ns"}], "control" (ORC-1), "status" (OBR-25)}; placer is ORC-2, else
/// OBR-2, filler ORC-3, else OBR-3, and the parents those of ORC-8 and OBR-29.
ClassMethod Orders(msg As EnsLib.HL7.Message) As %DynamicArray
{
    Set out = [], g = "", hasObr = 0
    Set cs = $EXTRACT(msg.Separators, 2), ss = $EXTRACT(msg.Separators, 5)
    Set:cs="" cs = "^"
    Set:ss="" ss = "&"
    For i = 1:1:msg.SegCount {
        Set seg = msg.GetSegmentAt(i)
        Continue:'$ISOBJECT(seg)
        Set name = seg.Name
        Continue:(name'="ORC")&&(name'="OBR")
        If (name = "ORC") || '$ISOBJECT(g) || hasObr {
            Set g = {"placer": null, "filler": null, "parents": [], "control": "", "status": ""}, hasObr = 0
            Do out.%Push(g)
        }
        If name = "ORC" {
            Set g.control = $ZCONVERT($ZSTRIP(seg.GetValueAt(1), "<>W"), "U")
            Do ..Number(g, "placer", seg.GetValueAt(2), cs)
            Do ..Number(g, "filler", seg.GetValueAt(3), cs)
            Do ..Parent(g, seg.GetValueAt(8), cs, ss)
        } Else {
            Set hasObr = 1
            Do:'$ISOBJECT(g.placer) ..Number(g, "placer", seg.GetValueAt(2), cs)
            Do:'$ISOBJECT(g.filler) ..Number(g, "filler", seg.GetValueAt(3), cs)
            Do ..Parent(g, seg.GetValueAt(29), cs, ss)
            Set g.status = $ZCONVERT($ZSTRIP(seg.GetValueAt(25), "<>W"), "U")
        }
    }
    Quit out
}

/// An EI (identifier ^ namespace) into g's placer or filler, when it carries an identifier.
ClassMethod Number(g As %DynamicObject, kind As %String, value As %String, cs As %String) [ Private ]
{
    Set id = $ZSTRIP($PIECE(value, cs, 1), "<>W")
    Quit:id=""
    Do g.%Set(kind, {"id": (id), "ns": ($ZSTRIP($PIECE(value, cs, 2), "<>W"))})
}

/// An EIP (placer as .1 with subcomponents, filler as .2) into g's parents.
ClassMethod Parent(g As %DynamicObject, value As %String, cs As %String, ss As %String) [ Private ]
{
    Quit:value=""
    For k = 1, 2 {
        Set part = $PIECE(value, cs, k)
        Set id = $ZSTRIP($PIECE(part, ss, 1), "<>W")
        Continue:id=""
        Do g.parents.%Push({"kind": ($SELECT(k = 1: "placer", 1: "filler")), "id": (id), "ns": ($ZSTRIP($PIECE(part, ss, 2), "<>W"))})
    }
}

/// Two numbers are the same: identifiers equal, and namespaces equal or either blank.
ClassMethod Same(a As %DynamicObject, b As %DynamicObject) As %Boolean
{
    Quit:'$ISOBJECT(a)||'$ISOBJECT(b) 0
    Quit:(a.id="")||(a.id'=b.id) 0
    Quit (a.ns = b.ns) || (a.ns = "") || (b.ns = "")
}

/// Whether two order groups are related, pure: any of their numbers or parents the same, own to own, own to parent, parent
/// to own or parent to parent, a placer only with a placer and a filler only with a filler. $LISTBUILD(words, linked) for
/// the first match ("placer ORD1", "parent placer ORD1"), linked when a parent took part; "" when not related.
ClassMethod Related(a As %DynamicObject, b As %DynamicObject) As %List
{
    For kind = "placer", "filler" {
        If ..Same(a.%Get(kind), b.%Get(kind)) Return $LISTBUILD(kind _ " " _ a.%Get(kind).id, 0)
    }
    Set ia = a.parents.%GetIterator()
    While ia.%GetNext(, .pa) {
        If ..Same(pa, b.%Get(pa.kind)) Return $LISTBUILD("parent " _ pa.kind _ " " _ pa.id, 1)
        Set ib = b.parents.%GetIterator()
        While ib.%GetNext(, .pb) {
            If (pa.kind = pb.kind) && ..Same(pa, pb) Return $LISTBUILD("parent " _ pa.kind _ " " _ pa.id, 1)
        }
    }
    Set ib = b.parents.%GetIterator()
    While ib.%GetNext(, .pb) {
        If ..Same(pb, a.%Get(pb.kind)) Return $LISTBUILD("parent " _ pb.kind _ " " _ pb.id, 1)
    }
    Quit ""
}

/// Whether two order groups are proven distinct, pure: not related, and both carry a placer or both a filler.
ClassMethod Distinct(a As %DynamicObject, b As %DynamicObject) As %Boolean
{
    Quit:..Related(a, b)'="" 0
    Quit ($ISOBJECT(a.placer) && $ISOBJECT(b.placer)) || ($ISOBJECT(a.filler) && $ISOBJECT(b.filler))
}

/// Whether two messages are about other orders, pure: each has an order group and every pair, one from each, is proven
/// distinct.
ClassMethod OtherOrders(mine As %DynamicArray, theirs As %DynamicArray) As %Boolean
{
    Quit:(mine.%Size()=0)||(theirs.%Size()=0) 0
    Set ia = mine.%GetIterator()
    While ia.%GetNext(, .a) {
        Set ib = theirs.%GetIterator()
        While ib.%GetNext(, .b) { Return:'..Distinct(a, b) 0 }
    }
    Quit 1
}

/// The first replacement code (ORC-1) among a message's order groups, or "".
ClassMethod Replacement(orders As %DynamicArray) As %String
{
    Set iter = orders.%GetIterator()
    While iter.%GetNext(, .g) { Return:(g.control'="")&&(..#REPLACEMENTS [ ("," _ g.control _ ",")) g.control }
    Quit ""
}

/// Why a newer message for the patient can't be shown to be about other orders, as the end of a sentence.
ClassMethod NotOtherWords(mine As %DynamicArray, theirs As %DynamicArray) As %String [ Private ]
{
    Set numbered = 0
    Set iter = theirs.%GetIterator()
    While iter.%GetNext(, .g) { Set:$ISOBJECT(g.placer)||$ISOBJECT(g.filler) numbered = 1 }
    Quit:'numbered "it names no order, so it can't be shown to be about another order"
    Set mp = ..Kinds(mine), tp = ..Kinds(theirs)
    If (mp = "placer") && (tp = "filler") Quit "it carries only a filler number where this one has only a placer number"
    If (mp = "filler") && (tp = "placer") Quit "it carries only a placer number where this one has only a filler number"
    Quit "it can't be shown to be about another order"
}

/// "placer", "filler", "both" or "" for the kinds of number a message's groups carry.
ClassMethod Kinds(orders As %DynamicArray) As %String [ Private ]
{
    Set p = 0, f = 0
    Set iter = orders.%GetIterator()
    While iter.%GetNext(, .g) { Set:$ISOBJECT(g.placer) p = 1  Set:$ISOBJECT(g.filler) f = 1 }
    Quit $SELECT(p && f: "both", p: "placer", f: "filler", 1: "")
}

/// Every PID by segment name, with every PID-3 repetition as a key. A patient with a key whose authority is blank is held
/// at once: an identifier with no authority cannot be told apart from another site's. merged(n) is set to the numbers that the
/// message merges into patient n, or changes: every MRG-1 repetition of each MRG after that PID, as keys too.
ClassMethod Patients(msg, Output merged) As %DynamicArray
{
    Kill merged
    Set list = [], n = 0
    For i = 1:1:msg.SegCount {
        Set seg = msg.GetSegmentAt(i)
        Continue:'$ISOBJECT(seg)
        If seg.Name = "MRG" {
            Kill walk
            Set to = $SELECT(n: n, 1: 1)
            While ##class(Shutter.Util.OperationKey).NextIdentifier(seg, 1, .walk) {
                Continue:walk("id")=""
                Set:'$DATA(merged(to)) merged(to) = []
                Do merged(to).%Push({"identifier": (walk("id")), "authority": (walk("authority"))})
            }
        }
        Continue:seg.Name'="PID"
        Set n = n + 1
        Set p = {"pid": (n), "segment": (i), "keys": [], "hold": false, "rule": "", "why": "", "newer": null, "cases": []}
        Do p.%Set("pid", n, "number")
        Set blank = 0
        Kill walk
        While ##class(Shutter.Util.OperationKey).NextIdentifier(seg, 3, .walk) {
            Continue:walk("id")=""
            Set:walk("authority")="" blank = 1
            Do p.keys.%Push({"identifier": (walk("id")), "authority": (walk("authority"))})
        }
        If p.keys.%Size() = 0 {
            Do ..Held(p, "unreadable", "patient " _ n _ " of the message has no identifier in PID-3")
        } ElseIf blank {
            Do ..Held(p, "unreadable", "an identifier of patient " _ n _ " has no assigning authority, so it is unknown which patient it is")
        }
        Do list.%Push(p)
    }
    Quit list
}

/// The keys' places in their list, by authority and identifier: the first place of each, none for a key with no authority. inSql:
/// as Shutter's tables compare them, in capitals.
ClassMethod Places(keys As %DynamicArray, Output places, inSql As %Boolean = 0) [ Private ]
{
    Kill places
    Set iter = keys.%GetIterator()
    While iter.%GetNext(.i, .k) {
        Continue:(k.authority="")||(k.identifier="")
        Set authority = ..Sub(k.authority, inSql), id = ..Sub(k.identifier, inSql)
        Set:'$DATA(places(authority, id)) places(authority, id) = i
    }
}

/// A text as a subscript, which has a greatest length: a longer one by its length and its digest.
ClassMethod Sub(text As %String, inSql As %Boolean = 0) As %String [ Private ]
{
    Set:inSql text = $SYSTEM.SQL.Functions.SQLUPPER(text)
    Quit $SELECT($LENGTH(text) < 200: text, 1: $LENGTH(text) _ $CHAR(0) _ $SYSTEM.Encryption.SHAHash(256, $ZCONVERT(text, "O", "UTF8")))
}

/// The identifiers of the keys without their authorities, exactly as written.
ClassMethod Ids(keys As %DynamicArray, Output ids) [ Private ]
{
    Kill ids
    Set iter = keys.%GetIterator()
    While iter.%GetNext(, .k) { Set:k.identifier'="" ids(..Sub(k.identifier)) = "" }
}

/// Why a newer message that shares no key with the patient may be the patient's all the same, or "": what ReadNewer found
/// missing (noPatient), else one of its identifiers with no authority that is one of the patient's (ids).
ClassMethod Doubt(ByRef ids, theirs As %DynamicArray, noPatient As %String) As %String [ Private ]
{
    Quit:noPatient'="" noPatient
    Set iter = theirs.%GetIterator()
    While iter.%GetNext(, .k) {
        If (k.authority = "") && (k.identifier '= "") && $DATA(ids(..Sub(k.identifier))) Return "names identifier " _ k.identifier _ " with no assigning authority"
    }
    Quit ""
}

/// The same the other way round: one of the newer message's identifiers that the patient's own message merges or changes with no
/// authority (bare).
ClassMethod DoubtOfMine(ByRef bare, theirs As %DynamicArray) As %String [ Private ]
{
    Set iter = theirs.%GetIterator()
    While iter.%GetNext(, .k) {
        If (k.identifier '= "") && $DATA(bare(..Sub(k.identifier))) Return "names " _ ..KeyWords(k) _ ", a number that this message merges with no assigning authority"
    }
    Quit ""
}

/// The patient held by the newer message i, which may be the patient's (Doubt). what is "merge" when its MRG-1 says so.
ClassMethod HeldInDoubt(p As %DynamicObject, ByRef info, i As %Integer, doubt As %String, time As %String, what As %String = "message") [ Private ]
{
    Do ..Held(p, "unreadable", "a newer " _ what _ ..Arrived(info(i, "status"), time) _ " (control id " _ info(i, "control") _ ") and " _ doubt _ ", so it can't be shown to be for another patient")
    Set p.newer = {"header": (info(i, "id")), "time": (info(i, "time")), "control": (info(i, "control"))}
}

/// Whether two key lists share a key (identifier and authority, both exactly): the first of a's that b has. places is a's
/// (Places), so that one list can be held against thousands of others. first is the key's place in a.
ClassMethod Shares(a As %DynamicArray, ByRef places, b As %DynamicArray, Output key As %DynamicObject, Output first As %Integer) As %Boolean
{
    Set key = "", first = ""
    Set ib = b.%GetIterator()
    While ib.%GetNext(, .y) {
        Continue:(y.authority="")||(y.identifier="")
        Set place = $GET(places(..Sub(y.authority), ..Sub(y.identifier)))
        Set:(place'="")&&((first="")||(place<first)) first = place
    }
    Quit:first="" 0
    Set key = a.%Get(first)
    Quit 1
}

/// The item's headers in ns newer than the origin, oldest first, less the set's members that the engine has not delivered since,
/// and Shutter's own clones of messages that are not newer (each message's age is its first header's, Shutter.Util.HandEntry.First, the origin's too): Queued
/// (2), Delivered (3) or Completed (9) for the patient-wide rule, every status for the order rule. One that a person recorded
/// as typed in at the receiver has the status "typed", and one the receiver refused from Shutter because it already had it
/// (closed_as_present) the status "held", under either rule and in the set or not: it is there already. One of any other status
/// that the receiver may have has the status "unanswered" or "unruled" (Fate), under either rule and in the set or not; one that
/// never got there, or that the receiver refused, is no newer message at the receiver. Each entry is $LISTBUILD(id, status). why is set,
/// and the list empty, when a read failed, or passed CAP or FAILEDCAP.
ClassMethod Newer(ns As %String, item As %String, originHeaderId As %String, Output why As %String, allStatuses As %Boolean = 0, members As %List = "") As %List
{
    Set why = "", count = 0, failures = 0, here = $NAMESPACE
    // The origin can be Shutter's own clone in its message's place, made after messages that are newer than its own.
    Set first = ##class(Shutter.Util.HandEntry).First(ns, originHeaderId)
    Try {
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP " _ (..#CAP + ..#FAILEDCAP + 2) _ " ID, Status, SessionId, TimeProcessed FROM Ens.MessageHeader WHERE TargetConfigName = ? AND ID > ? ORDER BY ID", item, +first)
        If rs.%SQLCODE < 0 {
            Set why = "the engine's headers could not be read (" _ rs.%Message _ ")"
        } Else {
            While rs.%Next() {
                Set id = rs.%Get("ID"), status = rs.%Get("Status"), failed = (status'=2)&&(status'=3)&&(status'=9)
                // What the patient-wide rule reads for its log alone has a count of its own: thousands of refusals would fill the CAP.
                If failed && 'allStatuses {
                    Set failures = failures + 1
                    Quit:failures>..#FAILEDCAP
                } Else {
                    // Every row counts, a member of the set too: past CAP rows the read ends early, and what comes after is not known.
                    Set count = count + 1
                    Quit:count>..#CAP
                }
                Set:failed log(id) = $LISTBUILD(rs.%Get("SessionId"), rs.%Get("TimeProcessed"))
                Set rows(id) = status
            }
            // A read that broke off part way ends the loop as the last row does: what came after is not known.
            If rs.%SQLCODE < 0 Set why = "the engine's headers could not all be read (" _ rs.%Message _ ")"
        }
    } Catch err {
        Set why = "the engine's headers could not be read (" _ err.DisplayString() _ ")"
    }
    // Back in Shutter's namespace, where the ledger is.
    Set $NAMESPACE = here
    If (why = "") && (count > ..#CAP) Set why = ..PastCap()
    If (why = "") && (failures > ..#FAILEDCAP) Set why = "more than " _ ..#FAILEDCAP _ " newer messages to this receiver failed, more than Shutter reads the engine's log for, so this patient is held"
    Quit:why'="" ""
    // The ledger lives in Shutter's namespace, the headers in ns: clones of messages that are not newer go out, what was typed in
    // by hand, or was at the receiver already, comes in.
    Set kept = ""
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT OriginHeaderId, State FROM Shutter_Store.ResendRecord WHERE Namespace = ? AND Item = ? AND State IN ('handled_by_hand', 'closed_as_present')", ns, item)
    If rs.%SQLCODE < 0 Set why = "the messages recorded as already at the receiver or typed in by hand could not be read (" _ rs.%Message _ ")" Quit ""
    While rs.%Next() {
        // The refused one can be a clone: it stands for its message, as above.
        Set id = ##class(Shutter.Util.HandEntry).First(ns, rs.%Get("OriginHeaderId"))
        Continue:id'>first
        Set:$GET(rows(id))'="typed" rows(id) = $SELECT(rs.%Get("State") = "handled_by_hand": "typed", 1: "held")
    }
    If rs.%SQLCODE < 0 Set why = "the messages recorded as already at the receiver or typed in by hand could not all be read (" _ rs.%Message _ ")" Quit ""
    Set id = ""
    For {
        Set id = $ORDER(rows(id), 1, status)
        Quit:id=""
        If $DATA(log(id), one) && '..Reached(status) {
            Set fate = ..Fate(ns, id, status, $LIST(one, 1), $LIST(one, 2))
            If fate = "" Set why = "the engine's log of the newer message in header " _ id _ " could not be read, so whether it reached the receiver is not known" Quit
            // One that never got there, or was refused, counts for the order rule only, and there unless it is in the set.
            If fate '= "ruled_out" { Set status = fate } ElseIf 'allStatuses || $LISTFIND(members, id) { Continue }
        }
        Continue:##class(Shutter.Util.HandEntry).First(ns, id)'>first
        Set kept = kept _ $LISTBUILD($LISTBUILD(id, status))
    }
    Quit:why'="" ""
    If $LISTLENGTH(kept) > ..#CAP Set why = ..PastCap() Quit ""
    Quit kept
}

/// What the engine's log says of a header that did not complete: "unanswered", an attempt was written and no answer came
/// (ResendSet.AttemptsOf, the test that puts a message in the set's reached list); "ruled_out", every row shows that nothing was
/// written or that the receiver refused this message (EngineWords.RuledOut); "unruled", anything else, so the receiver may have
/// it. With no row, a header in Error (8) or Deferred (6) was tried, since the engine gives these only after an attempt: unruled.
/// One Aborted, Discarded or Suspended was set aside without one, and one only Created was not queued yet: ruled_out. "" when the
/// log could not be read. Inside a pass (Pass) the answer is kept for as long as the engine has not worked on the header again:
/// each attempt leaves another <var>processed</var> (the header's TimeProcessed).
ClassMethod Fate(ns As %String, headerId As %String, status As %String, session As %String, processed As %String) As %String [ Private ]
{
    Set at = $LISTBUILD(status, processed)
    If $DATA(^||ShutterPatientCheck("log", ns, headerId), kept) Quit:($LIST(kept, 1)=at) $LIST(kept, 2)
    // The log is kept by session: a header with none has no rows.
    Set unanswered = 0, rows = []
    Do:session'="" ##class(Shutter.Util.ResendSet).AttemptsOf(ns, headerId, .unanswered, .rows)
    Quit:unanswered="" ""
    If unanswered {
        Set fate = "unanswered"
    } ElseIf rows.%Size() = 0 {
        Set fate = $SELECT((status = 8) || (status = 6): "unruled", 1: "ruled_out")
    } Else {
        Set fate = $SELECT(##class(Shutter.Util.EngineWords).RuledOut(rows, .named) && ..NamesIt(ns, headerId, named): "ruled_out", 1: "unruled")
    }
    Set:$DATA(^||ShutterPatientCheck("pass")) ^||ShutterPatientCheck("log", ns, headerId) = $LISTBUILD(at, fate)
    Quit fate
}

/// Whether each control id that a header's refusals name is the message's own. A row writes the answer's segments on one line, so
/// MSA-2 can have the next segment's name after it.
ClassMethod NamesIt(ns As %String, headerId As %String, named As %List) As %Boolean [ Private ]
{
    Quit:named="" 1
    Set msg = ..Body(ns, headerId)
    Quit:'$ISOBJECT(msg) 0
    Set control = msg.GetValueAt("1:10") _ " "
    For i = 1:1:$LISTLENGTH(named) { Return:$EXTRACT($LIST(named, i) _ " ", 1, $LENGTH(control))'=control 0 }
    Quit 1
}

/// Why a patient is held behind more newer messages than CAP.
ClassMethod PastCap() As %String [ Private ]
{
    Quit "more than " _ ..#CAP _ " newer messages went to this receiver, more than Shutter reads, so this patient is held"
}

/// Each newer header's body read once: info(i, "id"), "status", "time", "control", "unreadable", "keys" (every PID-3 key
/// of every PID), "merged" (every MRG-1 key, or "" for none), "noPatient" (what its PID lacks, as words, or "") and "orders" (Orders). Inside a pass (Pass) what a body
/// gave is kept by header id, since the candidates of one set share most of their newer headers; the status is read again
/// each time.
ClassMethod ReadNewer(ns As %String, newer As %List, ByRef info) [ Private ]
{
    Set info = $LISTLENGTH(newer), pass = $DATA(^||ShutterPatientCheck("pass"))
    For i = 1:1:info {
        Set one = $LIST(newer, i), id = $LIST(one, 1)
        Set info(i, "id") = id, info(i, "status") = $LIST(one, 2)
        If pass && $DATA(^||ShutterPatientCheck("body", ns, id), kept) {
            Set info(i, "time") = $LIST(kept, 1), info(i, "unreadable") = $LIST(kept, 2), info(i, "control") = $LIST(kept, 3)
            Set info(i, "keys") = [].%FromJSON($LIST(kept, 4)), info(i, "orders") = [].%FromJSON($LIST(kept, 5)), info(i, "noPatient") = $LIST(kept, 6)
            Set info(i, "merged") = $SELECT($LIST(kept, 7) = "": "", 1: [].%FromJSON($LIST(kept, 7)))
            Continue
        }
        Set msg = ..Body(ns, id, .time)
        Set info(i, "time") = time, info(i, "unreadable") = '$ISOBJECT(msg)
        Set info(i, "keys") = [], info(i, "orders") = [], info(i, "control") = "", info(i, "noPatient") = "", info(i, "merged") = ""
        Continue:'$ISOBJECT(msg)
        // By the segment's place: a message with no DocType has no names for its segments here.
        Set info(i, "control") = msg.GetValueAt("1:10")
        Set patients = ..Patients(msg, .merged), iter = patients.%GetIterator()
        If (patients.%Size() = 0) && '..AboutNobody(msg) Set info(i, "noPatient") = "has no PID"
        While iter.%GetNext(, .p) {
            Set:p.keys.%Size()=0 info(i, "noPatient") = "has a PID with no identifier"
            Set ik = p.keys.%GetIterator()
            While ik.%GetNext(, .k) { Do info(i, "keys").%Push(k) }
        }
        Set n = ""
        For {
            Set n = $ORDER(merged(n), 1, numbers) Quit:n=""
            Set:(info(i, "merged")="") info(i, "merged") = []
            Set ik = numbers.%GetIterator()
            While ik.%GetNext(, .k) { Do info(i, "merged").%Push(k) }
        }
        Set info(i, "orders") = ..Orders(msg)
        Set:pass ^||ShutterPatientCheck("body", ns, id) = $LISTBUILD(info(i, "time"), info(i, "unreadable"), info(i, "control"), info(i, "keys").%ToJSON(), info(i, "orders").%ToJSON(), info(i, "noPatient"), $SELECT($ISOBJECT(info(i, "merged")): info(i, "merged").%ToJSON(), 1: ""))
    }
}

/// Whether a message with no PID is about no patient, so that it holds nothing: by its type (NOPATIENT), by its type and event
/// (NOPATIENTEVENTS), or as a result whose every specimen is a control.
ClassMethod AboutNobody(msg As EnsLib.HL7.Message) As %Boolean [ Private ]
{
    Set type = $ZCONVERT($ZSTRIP(msg.GetValueAt("1:9.1"), "<>W"), "U"), event = $ZCONVERT($ZSTRIP(msg.GetValueAt("1:9.2"), "<>W"), "U")
    Quit:type="" 0
    Quit:..#NOPATIENT[("," _ type _ ",") 1
    Quit:..#NOPATIENTEVENTS[("," _ type _ "^" _ event _ ",") 1
    Quit ((type = "ORU") || (type = "OUL")) && ..ControlsOnly(msg, type = "OUL")
}

/// Whether every specimen of a result is a control: each SPM has the role Q in SPM-11 and no other (an empty one is a patient's), and
/// each OBR has a specimen, the one after it or, in an OUL that begins with its specimen (R22, R23), the one before it
/// (<var>either</var>: an ORU has no such order, so there an OBR with none after it holds).
ClassMethod ControlsOnly(msg As EnsLib.HL7.Message, either As %Boolean) As %Boolean [ Private ]
{
    Set cs = $EXTRACT(msg.Separators, 2), rs = $EXTRACT(msg.Separators, 3), specimens = 0, before = "", waiting = 0
    Set:cs="" cs = "^"
    Set:rs="" rs = "~"
    For i = 1:1:msg.SegCount {
        Set seg = msg.GetSegmentAt(i)
        Return:'$ISOBJECT(seg) 0
        If seg.Name = "SPM" {
            Set specimens = specimens + 1, waiting = 0, role = seg.GetValueAt(11)
            Set:before="" before = either
            For k = 1:1:$LENGTH(role, rs) { Return:$ZCONVERT($ZSTRIP($PIECE($PIECE(role, rs, k), cs, 1), "<>W"), "U")'="Q" 0 }
        } ElseIf seg.Name = "OBR" {
            Return:waiting 0
            Set:before="" before = 0
            Set waiting = 'before
        }
    }
    Quit (specimens > 0) && 'waiting
}

/// The merge read for one candidate: Identities from its body on. {"why", "cap", "events"}.
ClassMethod IdentityRead(ns As %String, originHeaderId As %String) As %DynamicObject [ Private ]
{
    Set bodyId = ..BodyIdOf(ns, originHeaderId)
    If bodyId = "" Quit {"why": "the stored message's body id could not be read, so a merge of its patient can't be ruled out", "cap": false, "events": []}
    Quit ..Identities(ns, bodyId)
}

/// Every HL7 body of ns newer than <var>fromBodyId</var>, to any item, whose DocType names an ADT structure or is blank,
/// read for an event that merges or changes identifiers (IDENTITYEVENTS): {"why", "cap", "events": [{"body", "header",
/// "event", "time", "keys"}]}, keys every PID-3 and MRG-1 identifier with its authority. More than IDENTITYCAP such
/// bodies, or a failed read, sets why. Inside a pass (Pass) what was read is kept, and only what arrived since is read.
ClassMethod Identities(ns As %String, fromBodyId As %String) As %DynamicObject
{
    Set out = {"why": "", "cap": false, "events": []}
    Set fromBodyId = +fromBodyId
    Set cached = $DATA(^||ShutterPatientCheck("pass")) && $DATA(^||ShutterPatientCheck("ns", ns, "from"))
    If cached && (fromBodyId >= ^||ShutterPatientCheck("ns", ns, "from")) {
        // Only what arrived since the last read.
        Set ok = ..ReadIdentities(ns, ^||ShutterPatientCheck("ns", ns, "to"), .why, .rows)
    } Else {
        Kill:cached ^||ShutterPatientCheck("ns", ns)
        Set cached = 0
        Set ok = ..ReadIdentities(ns, fromBodyId, .why, .rows)
    }
    If 'ok {
        Set out.why = why
        Do out.%Set("cap", why [ "more than", "boolean")
        Quit out
    }
    // rows(id) = $LISTBUILD(event, keys JSON, time, header) for an identity event, "" for another ADT body.
    Set id = "", to = $GET(^||ShutterPatientCheck("ns", ns, "to"), fromBodyId)
    For {
        Set id = $ORDER(rows(id), 1, v) Quit:id=""
        Set ^||ShutterPatientCheck("ns", ns, "adt", id) = v
        Set:id>to to = id
    }
    Set ^||ShutterPatientCheck("ns", ns, "to") = $SELECT(to > fromBodyId: to, 1: fromBodyId)
    Set:'cached ^||ShutterPatientCheck("ns", ns, "from") = fromBodyId
    Set count = 0, id = fromBodyId
    For {
        Set id = $ORDER(^||ShutterPatientCheck("ns", ns, "adt", id), 1, v) Quit:id=""
        Set count = count + 1
        If count > ..#IDENTITYCAP {
            Set out.why = "more than " _ ..#IDENTITYCAP _ " ADT messages passed through this namespace since this one, more than Shutter reads for merges"
            Do out.%Set("cap", 1, "boolean")
            Quit
        }
        Continue:v=""
        Do out.events.%Push({"body": (id), "event": ($LIST(v, 1)), "keys": ([].%FromJSON($LIST(v, 2))), "time": ($LIST(v, 3)), "header": ($LIST(v, 4))})
    }
    // Outside a pass nothing is kept.
    Kill:'$DATA(^||ShutterPatientCheck("pass")) ^||ShutterPatientCheck("ns", ns)
    Quit out
}

/// Starts (on 1) or ends (on 0) a pass, inside which the merge read keeps what it read: a set's computation, an Engine
/// Resend run.
ClassMethod Pass(on As %Boolean)
{
    Kill ^||ShutterPatientCheck
    Set:on ^||ShutterPatientCheck("pass") = 1
}

/// The ADT bodies of ns above <var>after</var>: rows(id) as Identities keeps them. 0 with why when the read failed or
/// passed IDENTITYCAP.
ClassMethod ReadIdentities(ns As %String, after As %String, Output why As %String, Output rows) As %Boolean [ Private ]
{
    Kill rows
    Set why = "", here = $NAMESPACE, n = 0
    Try {
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP " _ (..#IDENTITYCAP + 1) _ " ID, TimeCreated FROM EnsLib_HL7.Message WHERE ID > ? AND (DocType IS NULL OR DocType = '' OR DocType [ ':ADT') ORDER BY ID", +after)
        If rs.%SQLCODE < 0 {
            Set why = "the namespace's HL7 messages could not be read for merges (" _ rs.%Message _ ")"
        } Else {
            While rs.%Next() {
                Set n = n + 1
                If n > ..#IDENTITYCAP Set why = "more than " _ ..#IDENTITYCAP _ " ADT messages passed through this namespace since this one, more than Shutter reads for merges" Quit
                Set id = rs.%Get("ID")
                Set rows(id) = ..IdentityOf(id, rs.%Get("TimeCreated"))
            }
            If (why = "") && (rs.%SQLCODE < 0) Set why = "the namespace's HL7 messages could not all be read for merges (" _ rs.%Message _ ")"
        }
    } Catch err {
        Set why = "the namespace's HL7 messages could not be read for merges (" _ err.DisplayString() _ ")"
    }
    Set $NAMESPACE = here
    Kill:why'="" rows
    Quit why = ""
}

/// One body, read while switched to its namespace (Shutter.Util.MessageCopy's rule: nothing read here is used after the
/// switch back but strings): "" for a body that is not an identity event, else $LISTBUILD(event, keys JSON, time, header).
ClassMethod IdentityOf(bodyId As %String, time As %String) As %String [ Private ]
{
    Set msg = ##class(EnsLib.HL7.Message).%OpenId(bodyId, 0)
    Quit:'$ISOBJECT(msg) ""
    Set seps = msg.Separators, fs = $EXTRACT(seps, 1), cs = $EXTRACT(seps, 2), rs = $EXTRACT(seps, 3), ss = $EXTRACT(seps, 5)
    Set:fs="" fs = "|"
    Set:cs="" cs = "^"
    Set:rs="" rs = "~"
    Set:ss="" ss = "&"
    Set msh = msg.GetSegmentAt(1)
    Set mshText = $SELECT($ISOBJECT(msh): msh.OutputToString(seps), 1: "")
    // MSH-9 is the ninth piece of the segment's text, since MSH-1 is the field separator itself.
    Set type = $PIECE(mshText, fs, 9)
    Set structure = $ZCONVERT($PIECE(type, cs, 1), "U"), event = $ZCONVERT($PIECE(type, cs, 2), "U")
    If (structure '= "ADT") || '(..#IDENTITYEVENTS [ ("," _ event _ ",")) Kill msg Quit ""
    Set keys = []
    For i = 2:1:msg.SegCount {
        Set seg = msg.GetSegmentAt(i)
        Continue:'$ISOBJECT(seg)
        Set name = seg.Name
        Continue:(name'="PID")&&(name'="MRG")
        Set text = $ZSTRIP(seg.OutputToString(seps), ">", $CHAR(13, 10))
        Set field = $PIECE(text, fs, $SELECT(name = "PID": 4, 1: 2))
        // From its beginning to its end: a piece asked for by its number is counted from the first each time.
        Set at = 1
        While at {
            Set from = at, at = $FIND(field, rs, from), rep = $SELECT(at: $EXTRACT(field, from, at - 2), 1: $EXTRACT(field, from, *)), id = $PIECE(rep, cs, 1)
            Continue:id=""
            Set auth = $PIECE($PIECE(rep, cs, 4), ss, 1)
            Set:auth="" auth = $PIECE(rep, cs, 4)
            Do keys.%Push({"identifier": (id), "authority": (auth)})
        }
    }
    Kill msg
    Set header = ""
    Set hr = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 ID FROM Ens.MessageHeader WHERE MessageBodyClassName = 'EnsLib.HL7.Message' AND MessageBodyId = ? ORDER BY ID", bodyId)
    If hr.%SQLCODE >= 0, hr.%Next() Set header = hr.%Get("ID")
    Quit $LISTBUILD(event, keys.%ToJSON(), time, header)
}

/// Shutter's own case on a merge or an identity change, any state and any receiver, opened after <var>created</var> (the
/// candidate's TimeCreated) and naming one of the keys as its patient or its prior patient: $LISTBUILD(caseId, the key in
/// words), or "". why is set when the cases could not all be read: "" then says nothing.
ClassMethod IdentityCase(keys As %DynamicArray, created As %String, Output why As %String) As %List
{
    Set after = ..Iso(created), why = "", found = "", first = ""
    Do ..Places(keys, .places, 1)
    Quit:'$DATA(places) ""
    // One read of the merges for all the keys: a patient's number has no index, so a read for each key went through the cases each time.
    Set few = ..Few(keys, $LISTBUILD("PatientId", "PriorPatientId"), .args)
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT CaseId, Event, OpenedAt, PatientId, PatientIdAuthority, PriorPatientId, PriorPatientIdAuthority FROM Shutter_Store.""Case"" WHERE Event IN ('MERGE', '" _ $REPLACE($EXTRACT(..#IDENTITYEVENTS, 2, *-1), ",", "', '") _ "')" _ few _ " ORDER BY ID", args...)
    If rs.%SQLCODE < 0 Set why = ..CasesUnread(rs.%Message, "a merge of this patient") Quit ""
    While rs.%Next() {
        Set event = $ZCONVERT(rs.%Get("Event"), "U")
        Continue:(event'="MERGE")&&'(..#IDENTITYEVENTS [ ("," _ event _ ","))
        Continue:(after'="")&&'($EXTRACT(rs.%Get("OpenedAt"), 1, 19) ] $EXTRACT(after, 1, 19))
        For side = "", "Prior" {
            Set place = ..PlaceOf(.places, rs.%Get(side _ "PatientIdAuthority"), rs.%Get(side _ "PatientId"))
            // The first of the keys that a merge names, and the first such merge.
            If (place '= "") && ((first = "") || (place < first)) Set first = place, found = rs.%Get("CaseId")
        }
    }
    If rs.%SQLCODE < 0 Set why = ..CasesUnread(rs.%Message, "a merge of this patient") Quit ""
    Quit $SELECT(first = "": "", 1: $LISTBUILD(found, ..KeyWords(keys.%Get(first))))
}

/// The condition that one of the columns holds one of the keys' identifiers, with its arguments added to args, where the keys are at
/// most FEW: the read then passes the other cases over by itself. "" for more, which the reader tells apart.
ClassMethod Few(keys As %DynamicArray, columns As %List, ByRef args) As %String [ Private ]
{
    Set args = $GET(args, 0), size = keys.%Size(), sql = ""
    Quit:(size=0)||(size>..#FEW) ""
    For i = 1:1:$LISTLENGTH(columns) {
        Set sql = sql _ $SELECT(i = 1: "", 1: " OR ") _ $LIST(columns, i) _ " IN (?" _ $REPLACE($JUSTIFY("", size - 1), " ", ", ?") _ ")"
        For k = 0:1:size-1 { Set args = args + 1, args(args) = keys.%Get(k).identifier }
    }
    Quit " AND (" _ sql _ ")"
}

/// Where a number with no authority stands among the keys, compared as Shutter's tables do, or "".
ClassMethod PlaceOfNumber(keys As %DynamicArray, id As %String) As %String [ Private ]
{
    Set id = ..Sub(id, 1), iter = keys.%GetIterator()
    While iter.%GetNext(.i, .k) { Return:..Sub(k.identifier, 1)=id i }
    Quit ""
}

/// Where a case's patient stands among the keys (Places, inSql), or "".
ClassMethod PlaceOf(ByRef places, authority As %String, id As %String) As %String [ Private ]
{
    Quit:(authority="")||(id="") ""
    Quit $GET(places(..Sub(authority, 1), ..Sub(id, 1)))
}

/// Why a patient is held whose cases of Shutter's could not all be read.
ClassMethod CasesUnread(message As %String, what As %String) As %String [ Private ]
{
    Quit "Shutter's own cases could not all be read (" _ message _ "), so " _ what _ " can't be ruled out"
}

/// Shutter's unresolved cases for any of the keys at the receiver, less <var>exclude</var>: [{"caseId", "state"}], with
/// <var>withCopy</var> each with its "sourceHeaderId" (Shutter's stored copy of the message) too. why is set when they
/// could not all be read. best is the place of the first of the keys that has one. With <var>prior</var> a case on a merge is one for
/// the patient it merges too, with that very number when the merge gave it no authority; how is then 0 when a case is for a key as
/// its patient, 1 when the cases only merge one, and 2 when they do so with no authority.
ClassMethod OpenCases(keys As %DynamicArray, receiver As %String, exclude As %List = "", withCopy As %Boolean = 0, Output why As %String, Output best As %Integer, prior As %Boolean = 0, Output how As %Integer) As %DynamicArray
{
    Set cases = [], why = "", best = "", how = ""
    Do ..Places(keys, .places, 1)
    Quit:'$DATA(places) cases
    // One read for all the keys, as in IdentityCase; then the cases in the order of the keys, each key's oldest first.
    Set args = 1, args(1) = receiver, few = ..Few(keys, $SELECT(prior: $LISTBUILD("PatientId", "PriorPatientId"), 1: $LISTBUILD("PatientId")), .args)
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT CaseId, State, SourceHeaderId, PatientId, PatientIdAuthority, PriorPatientId, PriorPatientIdAuthority FROM Shutter_Store.""Case"" WHERE Receiver = ? AND State <> 'resolved'" _ few _ " ORDER BY ID", args...)
    If rs.%SQLCODE < 0 Set why = ..CasesUnread(rs.%Message, "an unresolved one for this patient") Quit cases
    While rs.%Next() {
        Set id = rs.%Get("CaseId"), place = ..PlaceOf(.places, rs.%Get("PatientIdAuthority"), rs.%Get("PatientId")), as = 0
        If prior && (place = "") {
            Set as = 1, place = ..PlaceOf(.places, rs.%Get("PriorPatientIdAuthority"), rs.%Get("PriorPatientId"))
            If (place = "") && (rs.%Get("PriorPatientId") '= "") && (rs.%Get("PriorPatientIdAuthority") = "") Set as = 2, place = ..PlaceOfNumber(keys, rs.%Get("PriorPatientId"))
        }
        Continue:(place="")||$LISTFIND(exclude, id)
        Set found(as, place, $INCREMENT(found)) = $LISTBUILD(id, rs.%Get("State"), rs.%Get("SourceHeaderId"))
    }
    If rs.%SQLCODE < 0 Set why = ..CasesUnread(rs.%Message, "an unresolved one for this patient")
    Set as = ""
    For {
        Set as = $ORDER(found(as)) Quit:as=""
        Set:how="" how = as, best = $ORDER(found(as, ""))
        Set place = ""
        For {
            Set place = $ORDER(found(as, place)) Quit:place=""
            Set n = ""
            For {
                Set n = $ORDER(found(as, place, n), 1, one) Quit:n=""
                Set c = {"caseId": ($LIST(one, 1)), "state": ($LIST(one, 2))}
                Set:withCopy c.sourceHeaderId = $LIST(one, 3)
                Do cases.%Push(c)
            }
        }
    }
    Quit cases
}

/// The stored body of a header in ns, copied here (Shutter.Util.MessageCopy), with its creation time (UTC), or "".
ClassMethod Body(ns As %String, headerId As %String, Output time As %String) [ Private ]
{
    Quit ##class(Shutter.Util.MessageCopy).Of(ns, headerId, .time)
}

/// The body id of a header in ns, or "".
ClassMethod BodyIdOf(ns As %String, headerId As %String) As %String [ Private ]
{
    Set here = $NAMESPACE, id = ""
    Try {
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MessageBodyId FROM Ens.MessageHeader WHERE ID = ? AND MessageBodyClassName = 'EnsLib.HL7.Message'", headerId)
        If rs.%Next() Set id = rs.%Get("MessageBodyId")
    } Catch {
        Set id = ""
    }
    Set $NAMESPACE = here
    Quit id
}

ClassMethod Held(p As %DynamicObject, rule As %String, why As %String) [ Private ]
{
    Do p.%Set("hold", 1, "boolean")
    Set p.rule = rule, p.why = why
}

/// Queued (2), Delivered (3) or Completed (9): the message reached the receiver, or the engine still has it. "typed": a person
/// recorded that its data was typed in there. "held": the receiver said that it already had it. "unanswered": it was written to the
/// receiver, which never answered. "unruled": its log doesn't rule out that it got there (both Fate).
ClassMethod Reached(status As %String) As %Boolean [ Private ]
{
    Quit (status = 2) || (status = 3) || (status = 9) || (status = "typed") || (status = "held") || (status = "unanswered") || (status = "unruled")
}

/// How a newer message came to be at the receiver, as the end of a sentence.
ClassMethod Arrived(status As %String, time As %String) As %String [ Private ]
{
    Quit $SELECT(status = "typed": " was typed in at the receiver by hand", status = "held": " is one the receiver already has", status = "unanswered": " may have reached the receiver (no answer came)", status = "unruled": " may have reached the receiver (its log doesn't rule it out)", 1: " reached the receiver at " _ time)
}

ClassMethod StatusWord(status As %String) As %String [ Private ]
{
    Quit ##class(Shutter.Util.EngineRead).StatusWord(status)
}

/// HH:MM of an engine time ("2026-11-09 03:12:01.123"), or the time as given.
ClassMethod Clock(time As %String) As %String [ Private ]
{
    Set t = $PIECE($TRANSLATE(time, "T", " "), " ", 2)
    Quit $SELECT(t '= "": $EXTRACT(t, 1, 5), 1: time)
}

/// An engine time as ISO 8601 UTC ("2026-11-09T03:12:01"), or "".
ClassMethod Iso(time As %String) As %String [ Private ]
{
    Quit:time="" ""
    Quit $TRANSLATE($EXTRACT(time, 1, 19), " ", "T")
}

ClassMethod KeyWords(key As %DynamicObject) As %String [ Private ]
{
    Quit "identifier " _ key.identifier _ " (" _ key.authority _ ")"
}

ClassMethod CaseWords(cases As %DynamicArray) As %String [ Private ]
{
    Set text = ""
    Set iter = cases.%GetIterator()
    While iter.%GetNext(, .c) { Set text = text _ $SELECT(text = "": "", 1: ", ") _ c.caseId _ " (" _ c.state _ ")" }
    Quit text
}

}
