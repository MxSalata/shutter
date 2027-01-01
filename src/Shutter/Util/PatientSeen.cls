/// What went to a receiver before about the patient of a message it refused (CONTRACTS 21.5), for the open messages of its cause groups:
/// for patient_not_found, whether a registration of the patient was sent there; for merge_failed and demographics_mismatch, whether the
/// NHS number was also sent with another hospital number.
///
/// One pass answers for every message that waits: it reads their own messages, then the headers of the receiver's registration items
/// (adt_items, or its own item when none is named), newest first, HEADERS of them, DAYS or SECONDS at most, and at most one pass a
/// receiver in EVERYSECONDS. A message with no registration seen, a failed one or one still in the engine is looked at again in the later
/// passes, since the site may send it meanwhile.
///
/// "None" is said only where everything was read. A message with more numbers of its patient than NUMBERS, one that can't be read any more,
/// and one the time was over for before it was reached are each said to be so, or wait for the next pass.
///
/// What is kept is on the group's message (Shutter.Store.GroupMember.Seen): a word, header ids, times and an event. The identifiers are
/// compared in this process's memory and are in no table, no global, no log and no error text.
///
/// The namespace is read only, with the engine's own classes; nothing there is locked or written.
Class Shutter.Util.PatientSeen [ Abstract ]
{

Parameter EVERYSECONDS = 600;

/// While refusals keep coming in a pass waits for the rest of them: until none has come for SETTLES seconds, or the first has waited for
/// PATIENCE.
Parameter SETTLES = 20;

Parameter PATIENCE = 120;

/// The most headers, days and seconds of a pass.
Parameter HEADERS = 5000;

Parameter DAYS = 7;

Parameter SECONDS = 10;

/// The most refused messages a pass answers for.
Parameter MEMBERS = 2000;

/// The most numbers read of a PID-3 or an MRG-1, which is also the most such segments of a message, and the most characters of one.
Parameter NUMBERS = 50;

Parameter LONGEST = 10000;

/// Headers read at a time, and the header ids one query spans at most, so that none runs through a busy namespace.
Parameter BATCH = 200;

Parameter SPAN = 100000;

/// The ADT events that show the patient was sent there, and those that make a patient where there was none.
Parameter REGISTERS = ",A28,A31,A01,A04,A05,A08,";

Parameter MAKES = ",A28,A01,A04,A05,";

/// What Shutter can't see of a merge, on every card of a failed one.
Parameter QUEUE = "Shutter sees a failed merge only when the receiver refuses the message. One that waits in the receiver's own queue can't be seen from here: check that queue too.";

/// Which of the two questions a cause asks, "" for a cause that asks none.
ClassMethod Asks(cause As %String) As %String
{
    Quit $CASE(cause, "patient_not_found": "registration", "merge_failed": "number", "demographics_mismatch": "number", : "")
}

/// At most one receiver's pass: of those with messages to look at, the one that was looked at longest ago. list is
/// Shutter.Util.RefusalCause's.
ClassMethod Poll(list As %DynamicArray, now As %String) As %Status
{
    Set best = "", oldest = ""
    Set iter = list.%GetIterator()
    While iter.%GetNext(.i, .r) {
        Set last = $GET(^Shutter.Group("mark", "causes", "seen", r.name)), since = ""
        Set:last'="" since = ##class(Shutter.Util.Time).MillisBetween(last, now)
        // A pass that a clock wrote ahead of this one is no reason to wait.
        Continue:(since'="")&&(since>=0)&&(since<(..#EVERYSECONDS*1000))
        Continue:$ISOBJECT(best)&&(last]]oldest)
        Do ..Members(r.name, now, .waiting, 1)
        If waiting, '..StillComing(r.name, now) Set best = r, oldest = last
    }
    Quit:'$ISOBJECT(best) $$$OK
    Quit ..Pass(best, now)
}

/// Whether a receiver's refusals are still coming in, so that a pass now would leave the rest of them to the next, ten minutes later.
ClassMethod StillComing(receiver As %String, now As %String) As %Boolean [ Private ]
{
    Do ..Groups(receiver, .groups)
    Set (first, last, group) = ""
    For {
        Set group = $ORDER(groups(group)) Quit:group=""
        Set rs = ..Select("SELECT MIN(""At"") AS Oldest, MAX(""At"") AS Newest FROM Shutter_Store.GroupMember WHERE GroupId = ? AND State = 'open' AND Seen IS NULL", group)
        Continue:'rs.%Next()||(rs.%Get("Oldest")="")
        Set:(first="")||(first]]rs.%Get("Oldest")) first = rs.%Get("Oldest")
        Set:rs.%Get("Newest")]]last last = rs.%Get("Newest")
    }
    Quit:last="" 0
    Set age = ##class(Shutter.Util.Time).MillisBetween(last, now)
    // One that a clock wrote ahead of this one is no sign of a burst.
    Quit (age >= 0) && (age < (..#SETTLES * 1000)) && (##class(Shutter.Util.Time).MillisBetween(first, now) < (..#PATIENCE * 1000))
}

/// The receiver's open groups whose cause asks something about the patient: groups(row id) = the question.
ClassMethod Groups(receiver As %String, Output groups) [ Private ]
{
    Kill groups
    Set rs = ..Select("SELECT ID, Cause FROM Shutter_Store.ProblemGroup WHERE State = 'open' AND Kind = 'cause' AND Receiver = ?", receiver)
    While rs.%Next() { Set asks = ..Asks(rs.%Get("Cause")) Set:asks'="" groups(rs.%Get("ID")) = asks }
}

/// One pass for a receiver, as Shutter.Util.RefusalCause.ReceiverOf gives it, of about so many seconds: the time is looked at after each
/// message it reads.
ClassMethod Pass(r As %DynamicObject, now As %String, most As %Integer = {..#HEADERS}, seconds As %Numeric = {..#SECONDS}) As %Status
{
    Set sc = $$$OK, until = $ZHOROLOG + seconds, cut = 0
    // When every message was last looked at: not at the last pass when that one left some, or could not read.
    Set before = $SELECT($DATA(^Shutter.Group("mark", "causes", "seen", r.name, "cut")): "", 1: $GET(^Shutter.Group("mark", "causes", "seen", r.name)))
    // Set before it reads, so that a namespace that can't be read isn't tried again every ten seconds.
    Set ^Shutter.Group("mark", "causes", "seen", r.name) = now, ^Shutter.Group("mark", "causes", "seen", r.name, "cut") = 1
    Try {
        Do ..Members(r.name, now, .members, ..#MEMBERS)
        Set:members'<..#MEMBERS cut = 1
        Set items = "", named = (r.adtItems.%Size() > 0), iter = r.adtItems.%GetIterator()
        While iter.%GetNext(.i, .item) { Set items = items _ $LISTBUILD(item) }
        If 'named Set items = $LISTBUILD(r.item)
        Set ns = ""
        For {
            Set ns = $ORDER(members("in", ns)) Quit:ns=""
            Kill m
            // Half of what is left of the time, so that there is some for what was sent.
            Do ..Patients(ns, $ZHOROLOG + ((until - $ZHOROLOG) / 2), .members, .m, .why)
            Do:why="" ..Walk(ns, items, now, most, until, .m, .why)
            If why '= "" Set sc = $$$ERROR($$$GeneralError, "The registrations sent from " _ ns _ " could not be read: " _ why) Continue
            Set wrote = ..Write(ns, .members, .m, named, before)
            // Another write has the groups: the pass is made again in the next poll.
            If $$$ISERR(wrote) Set sc = wrote Kill ^Shutter.Group("mark", "causes", "seen", r.name) Quit
            Set:$DATA(m("later")) cut = 1
        }
        If 'cut, $$$ISOK(sc) Kill ^Shutter.Group("mark", "causes", "seen", r.name, "cut")
    } Catch ex {
        // The name and the place only: an error's own data can hold what was being compared.
        Set sc = $$$ERROR($$$GeneralError, "The patients of refused messages could not be looked at: " _ ex.Name _ " at " _ ex.Location)
    }
    Quit sc
}

/// The messages to look at, most of them: members is their count, members(i) = $LISTBUILD(row id, header, the question, what was seen
/// before), and members("in", namespace, i). Those never looked at come first; then those whose answer can still change.
ClassMethod Members(receiver As %String, now As %String, Output members, most As %Integer)
{
    Kill members
    Set members = 0
    // By the open groups first, which are few: a query over all messages would read every one there is.
    Do ..Groups(receiver, .groups)
    Set since = ##class(Shutter.Util.Time).PlusMillis(now, -(..#DAYS * 86400000))
    For again = 0, 1 {
        Set group = ""
        For {
            Set group = $ORDER(groups(group), 1, asks) Quit:(group="")||(members'<most)
            Continue:again&&(asks'="registration")
            If 'again {
                Set rs = ..Select("SELECT TOP ? ID, Namespace, HeaderId, Seen FROM Shutter_Store.GroupMember WHERE GroupId = ? AND State = 'open' AND Seen IS NULL ORDER BY ID", most - members, group)
            } Else {
                Set rs = ..Select("SELECT TOP ? ID, Namespace, HeaderId, Seen FROM Shutter_Store.GroupMember WHERE GroupId = ? AND State = 'open' AND ""At"" > ? AND (Seen %STARTSWITH '{""word"":""none""' OR Seen %STARTSWITH '{""word"":""failed""' OR Seen %STARTSWITH '{""word"":""not_read"",""why"":""queued""' OR Seen %STARTSWITH '{""word"":""not_read"",""why"":""unread') ORDER BY ID DESC", most - members, group, since)
            }
            While rs.%Next() {
                Set members = members + 1
                Set members(members) = $LISTBUILD(rs.%Get("ID"), rs.%Get("HeaderId"), asks, rs.%Get("Seen")), members("in", rs.%Get("Namespace"), members) = ""
            }
        }
    }
}

ClassMethod Select(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, sql, args...)
    If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "The groups' messages could not be read: SQLCODE " _ rs.%SQLCODE))
    Quit rs
}

/// The refused messages' own patients, into m: "want", identifier, authority, i for the question of a registration; "nhs", number, i,
/// with "own", i, identifier and "authority", i, authority for the other. "why", i says what can't be looked for. "header", i and
/// "created", i are the message's; "of", i what it is, for one that is no order; "cut", i that only some of its numbers were read; "later", i
/// that the time was over before it was reached.
ClassMethod Patients(ns As %String, until As %Numeric, ByRef members, ByRef m, Output why As %String) [ Private ]
{
    Set why = "", over = 0
    // Those never looked at in a round of their own, before the others: a query gives its headers by their ids.
    For again = 0, 1 {
        Quit:why'=""
        Set i = "", ids = "", n = 0
        For {
            Set i = $ORDER(members("in", ns, i))
            If i '= "" {
                Continue:($LIST(members(i),4)'="")'=again
                Set header = $LIST(members(i), 2), m("header", i) = header, m("why", i) = "no_message"
                If over Set m("later", i) = "" Continue
                Set at(header, i) = "", ids = ids _ $LISTBUILD(header), n = n + 1
            }
            If (n = ..#BATCH) || ((i = "") && n) {
                Do ..Read(ns, "SELECT ID, Status, TimeCreated, TimeProcessed, MessageBodyClassName, MessageBodyId FROM Ens.MessageHeader WHERE ID %INLIST ?", until, .rows, .why, ids)
                Quit:why'=""
                For k = 1:1:rows {
                    Set header = $LIST(rows(k), 1), of = ""
                    For { Set of = $ORDER(at(header, of)) Quit:of=""  Do ..Patient(.rows, k, .m, of, $LIST(members(of), 3)) }
                    Kill at(header)
                }
                If $DATA(rows("over")) {
                    Set over = 1, header = ""
                    For {
                        Set header = $ORDER(at(header)) Quit:header=""
                        Set of = ""
                        For { Set of = $ORDER(at(header, of)) Quit:of=""  Set m("later", of) = "" }
                    }
                }
                Kill at
                Set ids = "", n = 0
            }
            Quit:i=""
        }
    }
}

/// One refused message's own patient.
ClassMethod Patient(ByRef rows, k As %Integer, ByRef m, i As %Integer, asks As %String) [ Private ]
{
    Quit:'$LIST(rows(k),6)
    Set m("created", i) = $LIST(rows(k), 3), m("why", i) = "", type = $ZCONVERT($PIECE($LIST(rows(k), 5), $EXTRACT(rows(k, "separators"), 1)), "U")
    If (type = "ORU") || (type = "OUL") { Set m("of", i) = "result" } ElseIf $EXTRACT(type) '= "O" { Set m("of", i) = "message" }
    Do ..Keys(.rows, k, .keys)
    If keys("patients") > 1 Set m("why", i) = "several_patients" Quit
    Set (found, hospital) = 0, cut = $DATA(rows(k, "cut"))
    Set:cut m("cut", i) = ""
    For j = 1:1:keys {
        Set id = $LIST(keys(j), 1), authority = $LIST(keys(j), 2), nhs = $LIST(keys(j), 3)
        If asks = "registration" {
            Set:authority'="" m("want", id, authority, i) = "", found = 1
        } ElseIf nhs '= "" {
            Set m("nhs", nhs, i) = "", found = 1
        } ElseIf authority '= "" {
            Set m("own", i, id) = "", m("authority", i, authority) = "", hospital = 1
        }
    }
    If asks = "registration" {
        If 'found Set m("why", i) = $SELECT(cut: "unread_numbers", 1: "no_identifier")
    } ElseIf cut {
        // One of its own among those left out would pass for another's.
        Set m("why", i) = "unread_numbers"
    } ElseIf 'found {
        Set m("why", i) = "no_nhs"
    } ElseIf 'hospital {
        Set m("why", i) = "no_hospital_number"
    }
}

/// The identifiers of a message's PID-3 and MRG-1: keys is their count, keys(j) = $LISTBUILD(identifier, authority, the NHS number when it
/// is one), keys("patients") the PIDs. The authority is the first part of the fourth component, as Shutter.Util.PatientCheck reads it.
ClassMethod Keys(ByRef rows, k As %Integer, Output keys) [ Private ]
{
    Kill keys
    Set keys = 0, keys("patients") = +$GET(rows(k, "PID"))
    Set component = $EXTRACT(rows(k, "separators"), 1), repeat = $EXTRACT(rows(k, "separators"), 2), part = $EXTRACT(rows(k, "separators"), 3)
    For segment = "PID", "MRG" {
        For s = 1:1:+$GET(rows(k, segment)) {
            Set field = rows(k, segment, s)
            For j = 1:1:$LENGTH(field, repeat) {
                Set one = $PIECE(field, repeat, j), id = $EXTRACT($ZSTRIP($PIECE(one, component, 1), "<>W"), 1, 200)
                Continue:id=""
                Set from = $PIECE(one, component, 4), authority = $PIECE(from, part, 1)
                Set:authority="" authority = from
                Set keys = keys + 1, keys(keys) = $LISTBUILD(id, $EXTRACT(authority, 1, 200), ..NHSNumber(id, $PIECE(one, component, 5)))
            }
        }
    }
}

/// An identifier's NHS number, by its type and its check digit, or "": a number that stands for none (ten zeros) has no right one, or is
/// one digit all through.
ClassMethod NHSNumber(id As %String, type As %String) As %String
{
    Quit:'$LISTFIND($LISTBUILD("NH","NHS","NI"),$ZCONVERT($ZSTRIP(type,"<>W"),"U")) ""
    Set number = $TRANSLATE(id, " -")
    Quit:'##class(Shutter.Util.CaseReminder).LooksLikeNHSNumber(number) ""
    Quit:$TRANSLATE(number,$EXTRACT(number))="" ""
    Quit number
}

/// The headers sent to the items, newest first, until every message has its answer or a limit is reached. m gets "hit", i and "second", i;
/// "read", the headers; "registrations", whether any was one; "since", how far back it read; "unread", a question, that a message which could
/// answer it was not read, or not whole. One header at least is read, however little time is left.
ClassMethod Walk(ns As %String, items As %List, now As %String, most As %Integer, until As %Numeric, ByRef m, Output why As %String) [ Private ]
{
    Set why = "", limit = ##class(Shutter.Util.AnswerIndex).Engine(##class(Shutter.Util.Time).PlusMillis(now, -(..#DAYS * 86400000)))
    Set (m("read"), m("registrations")) = 0, m("since") = "", floor = ..Floor(ns, limit, .below, .why), i = ""
    For { Set i = $ORDER(m("why", i)) Quit:i=""  Set:m("why",i)="" m("open", i) = "" }
    Quit:why'=""
    While (below > floor) && $DATA(m("open")) && (m("read") < most) {
        Set from = $SELECT((below - ..#SPAN) > floor: below - ..#SPAN, 1: floor), room = $SELECT((most - m("read")) < ..#BATCH: most - m("read"), 1: ..#BATCH)
        Do ..Read(ns, "SELECT TOP ? ID, Status, TimeCreated, TimeProcessed, MessageBodyClassName, MessageBodyId FROM Ens.MessageHeader WHERE TargetConfigName %INLIST ? AND ID >= ? AND ID < ? ORDER BY ID DESC", until, .rows, .why, room, items, from, below)
        Quit:why'=""
        Set old = 0
        For k = 1:1:rows {
            Set created = $LIST(rows(k), 3)
            If limit ]] created Set old = 1 Quit
            Set m("read") = m("read") + 1, m("since") = created
            Do ..Judge(.rows, k, .m)
            Quit:$ZHOROLOG>until
        }
        If old Set m("since") = limit Quit
        Quit:$ZHOROLOG>until
        Set below = $SELECT(rows = room: $LIST(rows(rows), 1), 1: from)
    }
}

/// One header against every message that waits.
ClassMethod Judge(ByRef rows, k As %Integer, ByRef m) [ Private ]
{
    Set header = $LIST(rows(k), 1), status = +$LIST(rows(k), 2), created = $LIST(rows(k), 3), component = $EXTRACT(rows(k, "separators"), 1)
    Set type = $ZCONVERT($LIST(rows(k), 5), "U"), event = $PIECE(type, component, 2), unread = $DATA(rows(k, "unread"))
    Set registers = ($PIECE(type, component, 1) = "ADT") && (event '= "") && (..#REGISTERS [ ("," _ event _ ","))
    // One that can't be read, or not all its numbers, could be any patient's.
    If unread || (registers && $DATA(rows(k, "cut"))) Set m("unread", "registration") = ""
    If unread || $DATA(rows(k, "cut")), status = 9 Set m("unread", "number") = ""
    Quit:'$LIST(rows(k),6)
    Set:registers m("registrations") = 1
    Quit:'registers&&(status'=9)
    Set word = $SELECT(status = 9: "accepted", $LISTFIND($LISTBUILD(4, 5, 7, 8), status): "failed", 1: "queued")
    Set when = $SELECT($LIST(rows(k), 4) '= "": $LIST(rows(k), 4), 1: created)
    Do ..Keys(.rows, k, .keys)
    For j = 1:1:keys {
        Set id = $LIST(keys(j), 1), authority = $LIST(keys(j), 2), nhs = $LIST(keys(j), 3), i = ""
        If registers && (authority '= "") {
            For {
                Set i = $ORDER(m("want", id, authority, i)) Quit:i=""
                Continue:'$DATA(m("open",i))||(m("header",i)=header)
                // Newest first, so the first of a kind stays. One the receiver took says more than one that failed, whichever is newer.
                Continue:$DATA(m("hit",i))&&(word'="accepted")
                Set m("hit", i) = $LISTBUILD(word, header, when, event, created ]] m("created", i))
                Kill:word="accepted" m("open", i)
            }
        }
        // Only what the receiver took was sent to it for certain.
        If (nhs '= "") && (status = 9) {
            For {
                Set i = $ORDER(m("nhs", nhs, i)) Quit:i=""
                Continue:'$DATA(m("open",i))||(m("header",i)=header)
                If ..Another(.keys, .m, i) Set m("second", i) = $LISTBUILD(header, when) Kill m("open", i)
            }
        }
    }
}

/// Whether a message carries a hospital number that isn't one of the refused message's own, from an authority it also has a number of:
/// another hospital's number for the same person says nothing.
ClassMethod Another(ByRef keys, ByRef m, i As %Integer) As %Boolean [ Private ]
{
    For j = 1:1:keys {
        Continue:$LIST(keys(j),3)'=""
        Set id = $LIST(keys(j), 1), authority = $LIST(keys(j), 2)
        Continue:authority=""
        If $DATA(m("authority", i, authority)), '$DATA(m("own", i, id)) Return 1
    }
    Quit 0
}

/// Where the walk may stop: the id of about the first header after limit. below: one above the newest header.
ClassMethod Floor(ns As %String, limit As %String, Output below As %Integer, Output why As %String) As %Integer [ Private ]
{
    Set below = 0, floor = 0, why = ""
    Try {
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 ID FROM Ens.MessageHeader ORDER BY ID DESC")
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
        If rs.%Next() Set below = rs.%Get("ID") + 1
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 ID FROM Ens.MessageHeader WHERE TimeCreated >= ? ORDER BY TimeCreated", limit)
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
        // Ids and times rise together but for the headers of one moment. With none after limit there is nothing to walk.
        If rs.%Next() { Set floor = $SELECT(rs.%Get("ID") > 1000: rs.%Get("ID") - 1000, 1: 0) } Else { Set floor = below }
    } Catch ex {
        Set why = ex.Name
    }
    Quit floor
}

/// Runs a query on the headers and reads each one's message, with the engine's own classes only while it is in the other namespace. rows is
/// their count; rows(k) = $LISTBUILD(id, status, created, processed, MSH-9, whether the message was read); rows(k, "separators") its
/// component, repetition and subcomponent separators; rows(k, "PID", n) and rows(k, "MRG", n) the text of PID-3 and MRG-1, of which NUMBERS
/// at most; rows(k, "cut") that there was more; rows(k, "unread") that the message is HL7 and can't be read; rows("over") that the time was
/// over, after the first of them at the earliest.
ClassMethod Read(ns As %String, sql As %String, until As %Numeric, Output rows, Output why As %String, args...) [ Private ]
{
    Kill rows
    Set rows = 0, why = "", registers = ..#REGISTERS, numbers = ..#NUMBERS, longest = ..#LONGEST
    Try {
        New $NAMESPACE
        Set $NAMESPACE = ns
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, sql, args...)
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE Quit
        While rs.%Next() {
            Set rows = rows + 1, type = "", read = 0, rows(rows, "separators") = "^~&", body = rs.%Get("MessageBodyId")
            If (rs.%Get("MessageBodyClassName") = "EnsLib.HL7.Message") && (body '= "") {
                Try {
                    Set msg = ##class(EnsLib.HL7.Message).%OpenId(body, 0)
                    If $ISOBJECT(msg) {
                        Set all = msg.Separators, field = $SELECT($EXTRACT(all) = "": "|", 1: $EXTRACT(all)), component = $SELECT($EXTRACT(all, 2) = "": "^", 1: $EXTRACT(all, 2))
                        Set repeat = $SELECT($EXTRACT(all, 3) = "": "~", 1: $EXTRACT(all, 3)), rows(rows, "separators") = component _ repeat _ $SELECT($EXTRACT(all, 5) = "": "&", 1: $EXTRACT(all, 5))
                        Set segment = msg.GetSegmentAt(1)
                        // MSH-9 is the ninth piece of the text, since MSH-1 is the separator itself.
                        If $ISOBJECT(segment) Set type = $PIECE($ZSTRIP(segment.OutputToString(all), ">", $CHAR(13, 10)), field, 9)
                        Set event = $PIECE(type, component, 2), short = ($PIECE(type, component, 1) = "ADT") && (event '= "") && (registers [ ("," _ event _ ","))
                        For i = 2:1:msg.SegCount {
                            Set segment = msg.GetSegmentAt(i)
                            Continue:'$ISOBJECT(segment)
                            Set name = segment.Name
                            // A registration has one patient, and nothing of theirs after it.
                            Quit:short&&(name'="PID")&&$DATA(rows(rows,"PID"))
                            Continue:(name'="PID")&&(name'="MRG")
                            If $GET(rows(rows, name)) = numbers Set rows(rows, "cut") = "" Continue
                            Set text = $PIECE($ZSTRIP(segment.OutputToString(all), ">", $CHAR(13, 10)), field, $SELECT(name = "PID": 4, 1: 2)), first = $PIECE(text, repeat, 1, numbers)
                            // Without the one the cut runs through.
                            Set:$LENGTH(first)>longest first = $PIECE($EXTRACT(first, 1, longest), repeat, 1, * - 1)
                            Set n = $INCREMENT(rows(rows, name)), rows(rows, name, n) = first
                            Set:first'=text rows(rows, "cut") = ""
                        }
                        Set read = (type '= "")
                    }
                } Catch {
                    Set read = 0
                }
                Kill msg, segment
                Set:'read rows(rows, "unread") = ""
            }
            Set rows(rows) = $LISTBUILD(rs.%Get("ID"), rs.%Get("Status"), rs.%Get("TimeCreated"), rs.%Get("TimeProcessed"), type, read)
            If $ZHOROLOG > until Set rows("over") = "" Quit
        }
        If rs.%SQLCODE < 0 Set why = "SQLCODE " _ rs.%SQLCODE
    } Catch ex {
        Set why = ex.Name
    }
}

/// What was found, on each message. before: when the receiver was looked at last, for a message that had no registration then.
ClassMethod Write(ns As %String, ByRef members, ByRef m, named As %Boolean, before As %String) As %Status [ Private ]
{
    Set sc = $$$OK, i = ""
    For {
        Set i = $ORDER(members("in", ns, i)) Quit:i=""
        Continue:$DATA(m("later",i))
        Set was = $LIST(members(i), 4), seen = ..SeenOf(ns, .m, i, $LIST(members(i), 3), named)
        If was '= "" {
            Set old = {}.%FromJSON(was)
            // A failed one that is out of reach by now was seen all the same.
            Continue:(old.word="failed")&&((seen.word="none")||(seen.word="not_read"))
            // Still none, and nothing between the two looks was left unread: what it says stays true.
            Continue:(old.word="none")&&(seen.word="none")&&(before'="")&&(before]]seen.since)
            Continue:seen.%ToJSON()=was
        }
        // The groups' own lock: Note saves the whole row, and a person's act on it must not be undone.
        Lock +^Shutter.Group("write"):5
        If '$TEST Set sc = $$$ERROR($$$GeneralError, "Another write to the groups is still running: the patients wait for the next poll") Quit
        Set noted = ##class(Shutter.Store.GroupMember).Note($LIST(members(i), 1), seen)
        Lock -^Shutter.Group("write")
        // A message whose group was purged meanwhile has no row any more.
        If $$$ISERR(noted), ##class(Shutter.Store.GroupMember).%ExistsId($LIST(members(i), 1)) Set sc = $$$ERROR($$$GeneralError, "What was seen of a patient could not be kept: " _ $SYSTEM.Status.GetErrorCodes(noted))
    }
    Quit sc
}

/// One message's answer: {"word"} accepted, failed, none or not_read, with the registration's "headerId", "at" and "event", "after" when it
/// went after the message and "caseId" for a failed one's case; "since" for none and "why" for not_read. For the other question the word is
/// second_number with "secondHeaderId" and "secondAt", or "since" when none was seen, or "why". "of" is result or message for one that
/// is no order.
ClassMethod SeenOf(ns As %String, ByRef m, i As %Integer, asks As %String, named As %Boolean) As %DynamicObject [ Private ]
{
    Set number = (asks = "number"), seen = {"word": ($SELECT(number: "second_number", 1: "not_read"))}, why = m("why", i), hit = $GET(m("hit", i))
    If (why = "") && (m("read") = 0) Set why = "empty"
    If (why = "") && 'number && (hit = "") && 'named && 'm("registrations") Set why = "no_items"
    If (why = "") && ($LISTGET(hit, 1) = "queued") Set why = "queued"
    // Nothing was found, and not everything was read: that there is none can't be said.
    If (why = "") && $SELECT(number: '$DATA(m("second", i)), 1: hit = "") Set why = $SELECT($DATA(m("cut", i)): "unread_numbers", $DATA(m("unread", asks)): "unread_messages", 1: "")
    If why '= "" {
        Do seen.%Set("why", why)
        If why = "queued" Do seen.%Set("headerId", $LIST(hit, 2), "string"), seen.%Set("event", $LIST(hit, 4))
    } ElseIf number {
        If $DATA(m("second", i)) {
            Do seen.%Set("secondHeaderId", $LIST(m("second", i), 1), "string"), seen.%Set("secondAt", ##class(Shutter.Util.AnswerIndex).Iso($LIST(m("second", i), 2)))
        } Else {
            Do seen.%Set("since", ##class(Shutter.Util.AnswerIndex).Iso(m("since")))
        }
    } ElseIf hit = "" {
        Set seen.word = "none"
        Do seen.%Set("since", ##class(Shutter.Util.AnswerIndex).Iso(m("since")))
    } Else {
        Set seen.word = $LIST(hit, 1)
        Do seen.%Set("headerId", $LIST(hit, 2), "string"), seen.%Set("at", ##class(Shutter.Util.AnswerIndex).Iso($LIST(hit, 3))), seen.%Set("event", $LIST(hit, 4))
        If $LIST(hit, 5) Do seen.%Set("after", 1, "boolean")
        If seen.word = "failed" Set caseId = ..CaseOf(ns, $LIST(hit, 2)) Do:caseId'="" seen.%Set("caseId", caseId)
    }
    Do:$GET(m("of",i))'="" seen.%Set("of", m("of", i))
    Quit seen
}

/// The case of a delivery, by its header, or "".
ClassMethod CaseOf(ns As %String, header As %String) As %String [ Private ]
{
    Set caseId = ""
    &sql(SELECT TOP 1 CaseId INTO :caseId FROM Shutter_Store."Case" WHERE SourceNamespace = :ns AND OriginHeaderId = :header ORDER BY ID DESC)
    Quit $SELECT(SQLCODE = 0: caseId, 1: "")
}

/// What was seen for one message, in sentences; [] when nothing was. receiver is its name on the page, what the kind of message it was: an
/// order, a result or a message, as seen says when it isn't given. It never says that no registration exists.
ClassMethod Words(seen As %DynamicObject, receiver As %String, what As %String = "") As %DynamicArray
{
    Set words = []
    Quit:'$ISOBJECT(seen) words
    Set word = seen.%Get("word"), event = seen.%Get("event"), header = seen.%Get("headerId"), at = ..Clock(seen.%Get("at")), why = seen.%Get("why")
    Set:what="" what = $SELECT(seen.%Get("of") '= "": seen.%Get("of"), 1: "order")
    Set registration = $SELECT(event = "": "A registration", 1: "An " _ event)
    If word = "failed" {
        Do words.%Push(registration _ " for this patient failed on " _ at _ " (header " _ header _ "), " _ $SELECT(seen.%Get("after"): "after", 1: "before") _ " this " _ what _ ". " _ $SELECT(..#MAKES [ ("," _ event _ ","): "Without it the patient does not exist there.", 1: "The patient may not exist there."))
    } ElseIf word = "accepted" {
        Do words.%Push(registration _ " for this patient was accepted on " _ at _ $SELECT(seen.%Get("after"): ", after this " _ what, 1: "") _ ". The receiver may have refused it later.")
    } ElseIf word = "none" {
        Do words.%Push("No A28 or other registration for this patient was sent to " _ receiver _ " from this production since " _ ..Clock(seen.%Get("since")) _ ", which is as far back as Shutter read. The patient may have come with the go-live bulk load or by another route.")
    } ElseIf word = "not_read" {
        Set because = $SELECT(why = "queued": $SELECT(event = "": "a registration", 1: "an " _ event) _ " for this patient is still waiting in the engine (header " _ header _ ")", 1: ..Why(why))
        Do words.%Push("Shutter could not read whether one was sent" _ $SELECT(because = "": "", 1: ": " _ because) _ ".")
    } ElseIf word = "second_number" {
        If seen.%Get("secondHeaderId") '= "" {
            Do words.%Push("The NHS number in this message was also sent with another hospital number on " _ ..Clock(seen.%Get("secondAt")) _ " (header " _ seen.%Get("secondHeaderId") _ "). The receiver may have tried to merge the two records by itself and failed because their details differ. Shutter does not merge or correct either. The PAS team decides which record is right.")
        } ElseIf seen.%Get("since") '= "" {
            Do words.%Push("Another hospital number under this NHS number was not seen since " _ ..Clock(seen.%Get("since")) _ ", which is as far back as Shutter read.")
        } Else {
            Do words.%Push("Shutter could not look for another hospital number" _ $SELECT(..Why(why) = "": "", 1: ": " _ ..Why(why)) _ ".")
        }
    }
    Quit words
}

/// Why something could not be read, as the end of a sentence.
ClassMethod Why(why As %String) As %String [ Private ]
{
    Quit $CASE(why,
        "no_message": "the refused message is no longer in the engine",
        "no_identifier": "the message names no patient number with its authority",
        "several_patients": "the message holds more than one patient",
        "empty": "no message went to the items that carry its registrations, as far back as Shutter read",
        "no_items": "the receiver's own item carries no registrations, and the site has named no other",
        "no_nhs": "the message has no NHS number",
        "no_hospital_number": "the message has no hospital number with its authority",
        "unread_numbers": "the message holds more numbers of its patient than Shutter reads",
        "unread_messages": "a message that went there could not be read in full, and it may be this patient's",
        : "")
}

/// What was seen of a group's messages: how many with each word, "second" for another hospital number that was seen and "waits" for those not
/// looked at, and "last", what is kept of the last one read. {} for a cause that asks nothing about the patient.
ClassMethod Tally(group As Shutter.Store.Group) As %DynamicObject
{
    Quit:..Asks(group.Cause)="" {}
    Set out = {"last": ""}, last = ""
    Set rs = ..Select("SELECT Seen FROM Shutter_Store.GroupMember WHERE GroupId = ?", group.%Id())
    While rs.%Next() {
        Set last = rs.%Get("Seen"), word = $SELECT(last = "": "waits", 1: $PIECE(last, """", 4))
        Set:word="second_number" word = $SELECT(last [ """secondHeaderId""": "second", last [ """since""": "none", 1: "not_read")
        Set:word'="" n(word) = $GET(n(word)) + 1
    }
    Set word = ""
    For { Set word = $ORDER(n(word), 1, many) Quit:word=""  Do out.%Set(word, many, "number") }
    Set out.last = last
    Quit out
}

/// The sentences of a group's card on what was seen of its messages, count of them: a single message's own, or how many of each.
ClassMethod GroupWords(words As %DynamicArray, group As Shutter.Store.Group, count As %Integer)
{
    Set asks = ..Asks(group.Cause)
    Quit:asks=""
    Set seen = ##class(Shutter.Store.Group).Counts(group).seen, last = seen.last
    For word = "failed", "accepted", "none", "not_read", "second", "waits" { Set n(word) = +seen.%Get(word) }
    If (count = 1) && (last '= "") {
        Set iter = ..Words({}.%FromJSON(last), group.Receiver).%GetIterator()
        While iter.%GetNext(.i, .sentence) { Do words.%Push(sentence) }
    } ElseIf asks = "registration" {
        If n("failed") Do words.%Push("For " _ n("failed") _ " of them an A28 or another registration of the patient failed, and the patient may not exist there. Each message names the header.")
        If n("accepted") Do words.%Push("For " _ n("accepted") _ " of them one was accepted. The receiver may have refused it later.")
        If n("none") Do words.%Push("None was seen for " _ n("none") _ " of them, as far back as Shutter read. Those patients may have come with the go-live bulk load or by another route.")
        If n("not_read") Do words.%Push("For " _ n("not_read") _ " of them Shutter could not read whether one was sent.")
    } Else {
        If n("second") Do words.%Push("For " _ n("second") _ " of them the NHS number was also sent with another hospital number. Each message names the header. The receiver may have tried to merge the two records by itself and failed because their details differ. Shutter does not merge or correct either. The PAS team decides which record is right.")
        If n("none") Do words.%Push("For " _ n("none") _ " of them no other hospital number was seen, as far back as Shutter read.")
        If n("not_read") Do words.%Push("For " _ n("not_read") _ " of them Shutter could not look for one.")
    }
    If n("waits") && (group.State = "open") Do words.%Push("Shutter has not looked yet at " _ $SELECT(count = 1: "its patient", n("waits") = count: "their patients", 1: "the patients of " _ n("waits") _ " of them") _ ". It looks every ten minutes.")
    Do:asks="number" words.%Push(..#QUEUE)
}

/// A time as the sentences give it, in this place's own: "2 Jan 14:10".
ClassMethod Clock(iso As %String) As %String
{
    Quit:iso="" ""
    Set local = $EXTRACT($TRANSLATE(iso, "TZ", " "), 1, 19)
    Try { Set local = ##class(%UTC).ConvertUTCtoLocal(local) } Catch ex { }
    Set day = $ZDATE($ZDATEH($EXTRACT(local, 1, 10), 3), 2)
    Quit +day _ " " _ $PIECE(day, " ", 2) _ " " _ $EXTRACT(local, 12, 16)
}

}
