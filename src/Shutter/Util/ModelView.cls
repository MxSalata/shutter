/// What a model may see of a case (T27, the rule of 19 Oct): the evidence and every tool result pass through
/// Reduce before they leave IRIS, and what the model says comes back through RestoreJSON (its findings, plan or answer) or
/// RestoreText (its words and its error) before it is stored.
/// Reduce rebuilds the object from allowlists chosen by each node's shape (the summary, the operation, the message,
/// the validation, a receiver's body, a history entry, a receipt, the failure, a timeline row, the route) and a denylist
/// of demographic keys everywhere else; replaces each OBX or NTE note by a flag (unless the site profile allows the
/// text); and replaces every identifier of the case (MRN, NHS number, other patient identifiers, encounter ids, visit
/// numbers, the name parts and the date of birth) by the case's token for it (Shutter.Store.CaseToken) inside every
/// string value, wherever the value stands: a field, an operation key, a history entry, a timeline row, an error echo, and
/// whatever it is joined to there (Shutter.Util.ValueMatch). A token stands only where the way back from it gives exactly what
/// stood there; anything else that holds a value of the case, such as a longer number, gets a mark that says withheld.
/// The map is built once per case by Learn, in the business process, in a canonical order; Reduce only reads it. The
/// view fails closed: when Learn cannot read the message or store a token it returns an error and the workflow sends
/// nothing, and Reduce refuses a case whose own identifiers have no tokens. Values of three characters or more are
/// matched whatever their case ("SMITH", "Smith"); a two-letter name part only as written, so a short word of the
/// summary's own text ("no", "to") is never taken for a name. The stored snapshot is untouched: the gate, the matcher, the verifier and the app read it inside
/// IRIS. The regular expressions are ICU's ($LOCATE, $MATCH).
Class Shutter.Util.ModelView Extends %RegisteredObject
{

/// Keys that never leave IRIS, wherever they occur.
Parameter DENYLIST = ",patient_name,name,given_name,family_name,date_of_birth,dob,birth_date,birth_time,sex,gender,address,phone,telephone,email,next_of_kin,mother_maiden_name,maiden_name,religion,ethnicity,ethnic_group,marital_status,nationality,ssn,national_id,language,headline,";

Parameter SUMMARYKEEP = ",case_id,scenario,operation,failure,message,validation,ward_state,ward_state_http_status,receipt,receipt_http_status,bed_conflict,pending_messages,timeline,later_events,route,source,epoch,observed_at,incident,catalogue,fresh_until,snapshot_id,snapshot_digest,taken_at,";

/// What the source of a case from another production keeps (CONTRACTS 11): the namespace, the production, the route
/// and the header id there, operational names with no patient data.
Parameter SOURCEKEEP = ",namespace,production,route,header_id,";

Parameter OPERATIONKEEP = ",operation_key,encounter_id,patient_id,patient_id_authority,event,ward,bed,event_time,source_system,source_message_id,payload_digest,prior_patient_id,prior_patient_id_authority,prior_encounter_id,";

Parameter MESSAGEKEEP = ",message_control_id,message_type,sending_application,sending_facility,receiving_application,message_time,hl7_version,message_version,event_recorded,event_occurred,patient_identifier,patient_class,assigned_location,visit_number,admit_time,prior_patient_identifier,prior_visit_number,merge_groups,prior_identifiers,notes,segment_count,doc_type,error,";

Parameter VALIDATIONKEEP = ",parsed,doc_type,schema_category,schema_known,schema_fix,spec,error,note,message_version,route_category,route_standard,version_agrees,version_note,";

/// What a receiver's body keeps.
Parameter WARDKEEP = ",encounter_id,patient_id,patient_id_authority,state,ward,bed,location,version,epoch,history,error,status,http_status,read_http_status,";

/// What the occupied-bed section keeps (v1.28): the bed, since when, the occupant's encounter (a token) and their movement.
Parameter BEDCONFLICTKEEP = ",refused,ward,bed,since,occupant,occupant_movement,status,note,";

/// What the occupant's movement keeps: operational fields and the case about it.
Parameter MOVEMENTKEEP = ",event,ward,bed,event_time,operation_key,delivery,outcome,case_id,";

/// What a message pending ahead of a resend keeps (v1.29): operational fields, no content.
Parameter PENDINGKEEP = ",event,event_time,operation_key,control_id,ens_header_id,sent_at,receiver,where,";

/// What a history entry keeps (Downstream.Event.ToJSON: event, ward, event_time, applied_at, version_after, operation_key).
Parameter HISTORYKEEP = ",event,ward,bed,location,event_time,applied_at,version,version_before,version_after,operation_key,source_system,";

/// What a receipt keeps (Downstream.Receipt.ToJSON): all of it is operational.
Parameter RECEIPTKEEP = ",operation_key,encounter_id,event,ward,bed,event_time,applied_at,version_before,version_after,payload_digest,source_message_id,status,epoch,error,";

/// What the failure and the receiver's error keep.
Parameter FAILUREKEEP = ",kind,outcome,reason_code,http_status,status,text,error,message,ens_session_id,source_header_id,instruction_like,";

Parameter TIMELINEKEEP = ",event,ward,bed,event_time,operation_key,source_message_id,ens_header_id,ens_session_id,sent_at,source,later,this_case,outcome,reason_code,http_status,version_after,route,receiver,message_type,";

Parameter ROUTEKEEP = ",feed,connector,receiver,tier,category,history_policy,capabilities_source,declared,capabilities_http_status,capabilities,conditional_writes,receipts,history,dry_run,epoch,note,";

/// The receiver's capability profile inside the route (capabilities, and the profile's declared features): what the receiver
/// offers, nothing else; it says history too, so the ward body's shape must not take it (v1.1.1).
Parameter CAPABILITIESKEEP = ",conditional_writes,receipts,receipt_retention,history,idempotency,dry_run,epoch,last_contract_check,";

/// Keys whose string values are identifiers of the case, and the token kind each gives.
Parameter IDKEYS = ",patient_id:PID,encounter_id:ENC,encounter:ENC,visit_number:VISIT,visit:VISIT,nhs_number:NHS,mrn:MRN,prior_patient_id:PID,prior_encounter_id:ENC,prior_visit_number:VISIT,prior_patient_identifier:PID,";

/// Strings that come from outside and are kept: capped, and flagged when they read like an instruction.
Parameter OUTSIDEKEYS = ",text,error,message,detail,";

/// The token syntax, for the way back. All its digits are taken, so MRN-T1 is not the start of MRN-T12, and no kind ends in the
/// name of another, so what stands before a token does not matter.
Parameter TOKENRE = "(?:MRN|NHS|PID|ENC|VISIT|NAME|DOB)-T[0-9]+";

/// What may follow a token: how the text wrote the letters of the value, when not as the message does; and "exact" where what
/// comes next would be read as a part of the token (LEWIS2 is NAME-T1(exact)2, not the name of NAME-T12).
Parameter HOW = "\((?:exact|lowercase|uppercase|titlecase)\)";

/// What no value is looked for in: a digest; and, unless a value is written as a part of it, a date with its time, where the
/// digits of a short number would be found by chance.
Parameter DIGEST = "sha256:[0-9A-Fa-f]{64}";

Parameter MOMENT = "(?<![0-9])(?:19|20)[0-9]{2}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12][0-9]|3[01])(?:[T ][0-2][0-9]:[0-5][0-9](?::[0-5][0-9](?:\.[0-9]+)?)?(?:Z|[+-][0-9]{2}:?[0-9]{2})?)?(?![0-9])";

/// Characters that show nothing or turn a line round: zero-width characters and the bidirectional controls.
Parameter HIDDEN = "[\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u2069\uFEFF]";

/// The private characters, as a symbol font leaves them in a text: the matcher takes them for places already hidden.
Parameter SYMBOLS = "[\uE000-\uF8FF]";

// ---- what leaves ----

/// The model-facing copy of an object of the case. The original is not touched; the map is read, never extended. An object goes
/// through once: a second pass would take the tokens of the first for text from outside. alone: only what stands by itself gets
/// its token, for the publisher (Shutter.Publish.Answers), which hides everything else by its own rules and restores nothing.
ClassMethod Reduce(case As Shutter.Store.Case, obj As %DynamicAbstractObject, alone As %Boolean = 0) As %DynamicAbstractObject
{
    If '$ISOBJECT(obj) Quit obj
    Set copy = ##class(%DynamicAbstractObject).%FromJSON(obj.%ToJSON())
    Set freeText = ##class(Shutter.Store.SiteProfile).ModelFreeText()
    Do ..Load(case, .map)
    If alone Set map("alone") = 1
    // Fail closed: a case whose own patient or encounter has no token was never learnt, or not completely.
    For value = case.PatientId, case.EncounterId {
        If ##class(Shutter.Store.CaseToken).Accepts("", value) && '$DATA(map("value", value)) Return {"error": ("The identifiers of case " _ case.CaseId _ " have no tokens yet, so nothing of it is shown to a model")}
    }
    Quit ..Walk(copy, "", freeText, .map)
}

/// What the model would see of a case's current evidence, as JSON: for the app, a test and the terminal. Learns the
/// case's identifiers as the business process does, in the same canonical order, and like it shows nothing when
/// learning fails.
ClassMethod Preview(caseId As %String) As %String [ SqlProc ]
{
    Set case = ##class(Shutter.Store.Case).ByCaseId(caseId)
    If '$ISOBJECT(case) Quit {"error": ("Unknown case " _ caseId)}.%ToJSON()
    If '$ISOBJECT(case.CurrentSnapshot) Quit {"error": "The case has no evidence snapshot yet"}.%ToJSON()
    Set summary = case.CurrentSnapshot.SummaryObject()
    If '$ISOBJECT(summary) Quit {"error": "The snapshot has no summary"}.%ToJSON()
    Set sc = ..Learn(case, summary)
    If $$$ISERR(sc) Quit {"error": ("The model's view of the case could not be built: " _ $SYSTEM.Status.GetErrorText(sc))}.%ToJSON()
    Quit ..Reduce(case, summary).%ToJSON()
}

/// The rebuild: allowlists by shape, the denylist everywhere, notes flagged, identifiers replaced in string values, in
/// numbers and in a key with a digit in it (a key without one may be a word that is also a name), outside strings capped and
/// flagged.
ClassMethod Walk(node As %DynamicAbstractObject, parentKey As %String, freeText As %Boolean, ByRef map) As %DynamicAbstractObject [ Private ]
{
    If '$ISOBJECT(node) Quit node
    If node.%IsA("%DynamicArray") {
        Set out = [], iter = node.%GetIterator()
        While iter.%GetNext(.i, .v) {
            Set type = node.%GetTypeOf(i)
            If (type = "object") || (type = "array") { Do out.%Push(..Walk(v, parentKey, freeText, .map)) Continue }
            If type = "string" { Set v = ..TokeniseWith(v, .map) } ElseIf type = "number" { Set v = ..NumberWith(v, .map, .type) }
            Do out.%Push(v, type)
        }
        Quit out
    }
    Set keep = ..KeepFor(node, parentKey)
    Set out = {}, iter = node.%GetIterator()
    While iter.%GetNext(.key, .v) {
        Set lkey = $ZCONVERT(key, "L"), type = node.%GetTypeOf(key)
        Continue:(..#DENYLIST [ ("," _ lkey _ ","))
        Continue:((keep '= "") && '(keep [ ("," _ lkey _ ",")))
        If key?.E1N.E Set key = ..TokeniseWith(key, .map)
        If (lkey = "notes") && (type = "array") {
            Do out.%Set(key, ..FlagNotes(v, freeText, .map))
            Continue
        }
        If (type = "object") || (type = "array") {
            Do out.%Set(key, ..Walk(v, lkey, freeText, .map))
        } ElseIf type = "string" {
            Set s = ..TokeniseWith(v, .map)
            If ..#OUTSIDEKEYS [ ("," _ lkey _ ",") {
                Set s = ..Cut(s, 1000)
                If ..InstructionLike(s) Do out.%Set("instruction_like", 1, "boolean")
            }
            Do out.%Set(key, s, "string")
        } ElseIf type = "number" {
            Set v = ..NumberWith(v, .map, .type)
            Do out.%Set(key, v, type)
        } Else {
            Do out.%Set(key, v, type)
        }
    }
    Quit out
}

/// The allowlist a node takes, by its shape (and its parent's key for history entries); "" for the denylist alone.
ClassMethod KeepFor(node As %DynamicObject, parentKey As %String) As %String [ Private ]
{
    If parentKey = "history" Quit ..#HISTORYKEEP
    If (parentKey = "capabilities") || (parentKey = "declared") Quit ..#CAPABILITIESKEEP
    If node.%IsDefined("ward_state_http_status") || (node.%IsDefined("operation") && node.%IsDefined("failure")) Quit ..#SUMMARYKEEP
    If node.%IsDefined("message_control_id") || node.%IsDefined("message_type") && node.%IsDefined("sending_application") Quit ..#MESSAGEKEEP
    If node.%IsDefined("parsed") && node.%IsDefined("spec") Quit ..#VALIDATIONKEEP
    If node.%IsDefined("applied_at") && node.%IsDefined("payload_digest") Quit ..#RECEIPTKEEP
    If node.%IsDefined("operation_key") && node.%IsDefined("payload_digest") Quit ..#OPERATIONKEEP
    If node.%IsDefined("operation_key") && (node.%IsDefined("sent_at") || node.%IsDefined("this_case")) Quit ..#TIMELINEKEEP
    If node.%IsDefined("refused") && node.%IsDefined("occupant_movement") Quit ..#BEDCONFLICTKEEP
    If node.%IsDefined("where") && node.%IsDefined("control_id") Quit ..#PENDINGKEEP
    If node.%IsDefined("delivery") && node.%IsDefined("event_time") && 'node.%IsDefined("sent_at") Quit ..#MOVEMENTKEEP
    // The route before the receiver's body: since v1.1.0 the route item says whether the receiver offers history, and a
    // route read as a ward body would lose its capability profile (conditional writes, receipts, dry runs), which the
    // board needs to allow a resend (found on the v1.1.0 live round, 8 Nov 2026).
    If node.%IsDefined("connector") && node.%IsDefined("capabilities_source") Quit ..#ROUTEKEEP
    If node.%IsDefined("state") || node.%IsDefined("history") Quit ..#WARDKEEP
    If node.%IsDefined("kind") && (node.%IsDefined("text") || node.%IsDefined("outcome")) && 'node.%IsDefined("data") && 'node.%IsDefined("item") && 'node.%IsDefined("items") Quit ..#FAILUREKEEP
    If node.%IsDefined("namespace") && node.%IsDefined("header_id") Quit ..#SOURCEKEEP
    Quit ""
}

/// OBX and NTE notes as flags: that free text is there, and whether it reads like an instruction. With the site's
/// switch on, the text itself (identifiers, names and the birth date replaced by tokens, 500 characters at most),
/// never a binary or reference value (OBX-2 ED, RP).
ClassMethod FlagNotes(notes As %DynamicArray, freeText As %Boolean, ByRef map) As %DynamicArray [ Private ]
{
    Set out = [], iter = notes.%GetIterator()
    While iter.%GetNext(.i, .note) {
        Set flag = {}, text = "", vtype = ""
        If $ISOBJECT(note) {
            For k = "segment", "position", "observation_id", "value_type" {
                Continue:'note.%IsDefined(k)
                Set type = note.%GetTypeOf(k), v = note.%Get(k)
                Do flag.%Set(k, $SELECT(type = "string": ..TokeniseWith(v, .map), 1: v), type)
            }
            Set text = ##class(Shutter.Util.Json).Str(note, "text"), vtype = $ZCONVERT(##class(Shutter.Util.Json).Str(note, "value_type"), "U")
        } Else {
            Set text = note
        }
        Do flag.%Set("free_text_present", text '= "", "boolean")
        Do flag.%Set("instruction_like", ..InstructionLike(text), "boolean")
        If freeText && (text '= "") && (vtype '= "ED") && (vtype '= "RP") {
            Set flag.text = ..Cut(..TokeniseWith(text, .map), 500)
        } Else {
            Set flag.note = $SELECT((vtype = "ED") || (vtype = "RP"): "A binary or reference value; it is never sent", 1: "The text stays in IRIS; it is not sent")
        }
        Do out.%Push(flag)
    }
    Quit out
}

/// Whether a text that came from outside reads like an instruction to a reader rather than data (a flag, not a
/// verdict): directives, role and markup markers, the run's own tool names.
ClassMethod InstructionLike(text As %String) As %Boolean
{
    If text = "" Quit 0
    Set t = " " _ $ZCONVERT($TRANSLATE(text, $CHAR(10, 13, 9), "   "), "L") _ " "
    For w = "ignore ", "disregard", "override", "instruction", "prompt", "assistant", "you must", "you should", "resend", "approve", "forget", "pretend", "system:", "human:", "act as", "important:", "urgent", "immediately", "note to", "<evidence", "```", "submitfindings", "submitplan", "getsnapshot", "getmessage", "ai " {
        If t [ w Quit
    }
    Quit t [ w
}

// ---- the map ----

/// The case's identifiers, each given its token, in a canonical order: the case's own patient and encounter first
/// (always T1 of their kinds), then everything else found in the message (every PID-3 repetition, the name parts, the
/// date of birth) and in the object (patient_id, encounter_id, visit_number, nhs_number values, the pieces of every
/// operation key) sorted by kind and value, so the same evidence gives the same tokens in every run. Run once per case
/// by the business process (and by Preview); Reduce never learns. An error when the message could not be read or a
/// value that takes a token could not be given one: the caller then sends nothing to a model.
ClassMethod Learn(case As Shutter.Store.Case, obj As %DynamicAbstractObject) As %Status
{
    Kill cand
    Set patientKind = ..LearnMessage(case, .cand, .sc)
    Quit:$$$ISERR(sc) sc
    If case.PatientId '= "" Set sc = ..Assign(case, patientKind, case.PatientId)
    If $$$ISOK(sc) && (case.EncounterId '= "") Set sc = ..Assign(case, "ENC", case.EncounterId)
    Quit:$$$ISERR(sc) sc
    Do ..Collect(obj, .cand, case, 0)
    Set kind = ""
    For {
        Set kind = $ORDER(cand(kind)) Quit:kind=""
        Set value = ""
        For {
            Set value = $ORDER(cand(kind, value)) Quit:value=""
            Set sc = ..Assign(case, kind, value)
            Quit:$$$ISERR(sc)
        }
        Quit:$$$ISERR(sc)
    }
    Quit sc
}

/// A value's token, made on first sight; an error when the value takes a token and none could be stored.
ClassMethod Assign(case As Shutter.Store.Case, kind As %String, value As %String) As %Status [ Private ]
{
    If ##class(Shutter.Store.CaseToken).Assign(case, kind, value) '= "" Quit $$$OK
    If '##class(Shutter.Store.CaseToken).Accepts(kind, value) Quit $$$OK
    Quit $$$ERROR($$$GeneralError, "No token could be stored for a " _ kind _ " value of case " _ case.CaseId)
}

/// The most patient numbers and names a message is learnt with. No patient has so many, and the time to learn them grows with their
/// square, in the one job that serves every case: a message that holds more is refused, so nothing of its case goes to a model.
Parameter MOST = 500;

/// How many repeats there are to read, counted with those before (held); past MOST an exception, for LearnMessage to catch.
ClassMethod Within(ByRef held As %Integer, repeats As %Integer) As %Integer [ Private ]
{
    Set held = $GET(held) + repeats
    If held > ..#MOST Throw ##class(%Exception.General).%New("it holds more than " _ ..#MOST _ " patient numbers and names")
    Quit +repeats
}

/// The message's identifiers (every PID-3 repetition, typed by PID-3.5), the name parts (PID-5) and the date of birth
/// (PID-7, as written and as ISO), and for a merge the prior patient's identifiers (MRG-1, every repetition, typed by
/// CX.5), visit number (MRG-5) and name parts (MRG-7) from every MRG segment, as candidates; returns the kind of the
/// case's own patient identifier. A name part counts from two letters (a single initial is left: as a token it would
/// replace every standalone letter of a text). sc is an error when the case names a message that cannot be read, reading
/// it failed or it holds more than MOST: its names would then reach a model unreplaced.
ClassMethod LearnMessage(case As Shutter.Store.Case, ByRef cand, Output sc As %Status) As %String [ Private ]
{
    Set kind = "MRN", sc = $$$OK
    Try {
        Set header = $SELECT(case.SourceHeaderId '= "": ##class(Ens.MessageHeader).%OpenId(case.SourceHeaderId), 1: "")
        If (case.SourceHeaderId '= "") && '$ISOBJECT(header) Set sc = $$$ERROR($$$GeneralError, "The message header " _ case.SourceHeaderId _ " of case " _ case.CaseId _ " cannot be read")
        If $ISOBJECT(header) {
            Set msg = ##class(EnsLib.HL7.Message).%OpenId(header.MessageBodyId)
            If '$ISOBJECT(msg) Set sc = $$$ERROR($$$GeneralError, "The HL7 message of case " _ case.CaseId _ " cannot be read")
            If $ISOBJECT(msg) {
                Set reps = ..Within(.held, ##class(Shutter.Util.OperationKey).Value(msg, "PID", "3(*)"))
                For r = 1:1:reps {
                    Set id = ##class(Shutter.Util.OperationKey).Value(msg, "PID", "3(" _ r _ ").1"), type = $ZCONVERT(##class(Shutter.Util.OperationKey).Value(msg, "PID", "3(" _ r _ ").5"), "U")
                    Continue:id=""
                    Set k = $CASE(type, "MR": "MRN", "NH": "NHS", "NHS": "NHS", "NI": "NHS", : "PID")
                    If id = case.PatientId { Set kind = k } Else { Set cand(k, id) = "" }
                }
                Set names = ..Within(.held, ##class(Shutter.Util.OperationKey).Value(msg, "PID", "5(*)"))
                For r = 1:1:names {
                    For c = 1, 2, 3 {
                        Set part = $ZSTRIP(##class(Shutter.Util.OperationKey).Value(msg, "PID", "5(" _ r _ ")." _ c), "<>W")
                        If $LENGTH(part) >= 2 Set cand("NAME", part) = ""
                    }
                }
                Set dob = $ZSTRIP(##class(Shutter.Util.OperationKey).Value(msg, "PID", "7.1"), "<>W")
                If $LENGTH(dob) >= 8 {
                    Set cand("DOB", $EXTRACT(dob, 1, 8)) = ""
                    Set cand("DOB", $EXTRACT(dob, 1, 4) _ "-" _ $EXTRACT(dob, 5, 6) _ "-" _ $EXTRACT(dob, 7, 8)) = ""
                    If $LENGTH(dob) > 8 Set cand("DOB", dob) = ""
                }
                // A merge (ADT^A40): every MRG segment, one per PATIENT group (a bare "MRG" path reads the first only),
                // so every prior identifier, the prior visit number and the prior name parts become tokens too.
                Set index = ""
                For {
                    Set mrg = msg.FindSegment("MRG", .index)
                    Quit:'$ISOBJECT(mrg)
                    // The segment counts too: one without a number costs the time to find it.
                    Set reps = ..Within(.held, mrg.GetValueAt("1(*)") + 1) - 1
                    For r = 1:1:reps {
                        Set id = mrg.GetValueAt("1(" _ r _ ").1"), type = $ZCONVERT(mrg.GetValueAt("1(" _ r _ ").5"), "U")
                        If (id '= "") && (id '= case.PatientId) Set cand($CASE(type, "MR": "MRN", "NH": "NHS", "NHS": "NHS", "NI": "NHS", : "PID"), id) = ""
                    }
                    Set visit = $ZSTRIP(mrg.GetValueAt("5.1"), "<>W")
                    If (visit '= "") && (visit '= case.EncounterId) Set cand("VISIT", visit) = ""
                    Set names = ..Within(.held, mrg.GetValueAt("7(*)"))
                    For r = 1:1:names {
                        For c = 1, 2, 3 {
                            Set part = $ZSTRIP(mrg.GetValueAt("7(" _ r _ ")." _ c), "<>W")
                            If $LENGTH(part) >= 2 Set cand("NAME", part) = ""
                        }
                    }
                }
            }
        }
    } Catch ex {
        Set sc = $$$ERROR($$$GeneralError, "The message of case " _ case.CaseId _ " could not be read for its identifiers: " _ $ZSTRIP(ex.DisplayString(), ">W"))
    }
    Quit kind
}

/// Candidates from an object: the values of identifier keys, the first piece of a composite patient identifier (the
/// case's, or a merge's prior one), and the patient and encounter pieces of every operation key
/// (source^authority^patient^encounter^event^time).
ClassMethod Collect(node As %DynamicAbstractObject, ByRef cand, case As Shutter.Store.Case, depth As %Integer) [ Private ]
{
    If '$ISOBJECT(node) || (depth > 12) Quit
    Set isArray = node.%IsA("%DynamicArray")
    Set iter = node.%GetIterator()
    While iter.%GetNext(.key, .value) {
        Set type = node.%GetTypeOf(key)
        If (type = "object") || (type = "array") { Do ..Collect(value, .cand, case, depth + 1) Continue }
        Continue:isArray
        Continue:(type'="string")&&(type'="number")
        Set lkey = $ZCONVERT(key, "L")
        If (lkey = "operation_key") && ($LENGTH(value, "^") >= 4) {
            Set pid = $PIECE(value, "^", 3), enc = $PIECE(value, "^", 4)
            If ($LENGTH(pid) >= 3) && (pid '= case.PatientId) Set cand("PID", pid) = ""
            If ($LENGTH(enc) >= 3) && (enc '= case.EncounterId) Set cand("ENC", enc) = ""
            Continue
        }
        If (lkey = "patient_identifier") || (lkey = "prior_patient_identifier") {
            Set pid = $PIECE(value, "^", 1)
            If ($LENGTH(pid) >= 3) && (pid '= case.PatientId) Set cand("PID", pid) = ""
            Continue
        }
        Set kind = $PIECE($PIECE(..#IDKEYS, "," _ lkey _ ":", 2), ",", 1)
        Continue:kind=""
        Continue:$LENGTH(value)<3
        Continue:(value=case.PatientId)||(value=case.EncounterId)
        Set cand(kind, value) = ""
    }
}

// ---- the replacement ----

/// The case's map as one call reads it: map(i) = $LISTBUILD(token, value, kind), longest value first; and from each side to the
/// other, map("value", value) = token and map("token", token) = the value as a person reads it, without the characters that show
/// nothing or turn a line round.
ClassMethod Load(case As Shutter.Store.Case, Output map) [ Private ]
{
    Kill map
    Set map = 0
    Quit:'$ISOBJECT(case)
    Set list = ##class(Shutter.Store.CaseToken).Map(case), map = $LISTLENGTH(list), map("until") = ##class(Shutter.Util.ValueMatch).Until()
    For i = 1:1:map {
        Set map(i) = $LIST(list, i), token = $LIST(map(i), 1), value = $LIST(map(i), 2)
        Set map("value", value) = token, map("token", token) = ..Replaced(value, ..#HIDDEN, "")
    }
}

/// A text of the case, or a question a person typed about it, as a model may read it (the map read for this call). A token a
/// person typed is left: it means to them what it means to the model.
ClassMethod Tokenise(case As Shutter.Store.Case, text As %String) As %String
{
    Do ..Load(case, .map)
    Quit ..TokeniseWith(text, .map, 1)
}

/// A text with every value of the case out of it. The values are taken longest first, each before a shorter one that may be a
/// part of it: where one stands as it is written, in any letter case, its token goes in (PutTokens); where a text writes it in
/// any other way the matcher knows, such as a longer number that holds it or its digits in groups, all of that is withheld, so
/// no half of a number is left and none comes back wrong.
/// What looks like a token but came from outside is none: it is withheld, or a value would be put in its place on the way back.
ClassMethod TokeniseWith(text As %String, ByRef map, typed As %Boolean = 0) As %String [ Private ]
{
    If ($LENGTH(text) < 2) || '$GET(map) Quit text
    If $DATA(map("alone")) {
        For i = 1:1:map { Set text = ..ReplaceBounded(text, $LIST(map(i), 2), $LIST(map(i), 1), $LENGTH($LIST(map(i), 2)) > 2) }
        Quit text
    }
    // Two copies of the text, of its own length, so a place in one is the same place in the other and in the text. What is taken
    // is filled with a private character, which no pattern knows; one that was in the text is a space in both.
    Set t = text, t("written") = ..Filled(..Replaced(text, ..#SYMBOLS, " "), ..#DIGEST), t("any") = ..Filled(t("written"), ..#MOMENT)
    If 'typed Do ..Withhold(.t, "written", ..#TOKENRE _ "(?:" _ ..#HOW _ ")?", "(withheld)")
    // From here on, once the time for the view is over, a text that may hold a value is withheld.
    Set t("until") = $GET(map("until"))
    Do ##class(Shutter.Util.ValueMatch).Look(t("written"), .look)
    For i = 1:1:map {
        Set value = ..Replaced($LIST(map(i), 2), ..#SYMBOLS, " "), kind = $LIST(map(i), 3)
        Continue:'##class(Shutter.Util.ValueMatch).MayHold(.look, value)
        Set here(i) = ""
        Continue:$DATA(map(i,"written"))
        Set map(i, "written") = ##class(Shutter.Util.ValueMatch).Written(value, kind), map(i, "any") = ##class(Shutter.Util.ValueMatch).PatternsOf(value, kind)
        Set map(i, "mark") = $SELECT(kind = "DOB": "(date withheld)", value?.E1N.E: "(number withheld)", 1: "(name withheld)")
    }
    Set i = ""
    For {
        Set i = $ORDER(here(i))
        Quit:i=""
        Do ..PutTokens(.t, map(i), map(i, "written"))
        For p = 1:1:$LISTLENGTH(map(i, "any")) { Do ..Withhold(.t, "any", $LIST(map(i, "any"), p), map(i, "mark"), .map, .here, i) }
    }
    // What is still there of any of them waited for a value that did not take it, or is in letters no word says.
    For {
        Set i = $ORDER(here(i))
        Quit:i=""
        Do ..Withhold(.t, "written", map(i, "written"), map(i, "mark"))
        For p = 1:1:$LISTLENGTH(map(i, "any")) { Do ..Withhold(.t, "any", $LIST(map(i, "any"), p), map(i, "mark")) }
    }
    Set out = "", pos = 1, at = ""
    For {
        Set at = $ORDER(t("taken", at), 1, place)
        Quit:at=""
        Set out = out _ $EXTRACT(text, pos, at - 1) _ $LIST(place, 2), pos = $LIST(place, 1)
    }
    Quit out _ $EXTRACT(text, pos, *)
}

/// The token of one value wherever it stands as it is written, when the way back from it gives these very characters: with a
/// word for its letters when they are not the message's own. A place no word describes stays, for Withhold.
ClassMethod PutTokens(ByRef t, one As %List, pattern As %String) [ Private ]
{
    Set token = $LIST(one, 1), value = $LIST(one, 2), pos = 1
    For {
        Set at = $LOCATE(t("written"), pattern, pos, after)
        Quit:at=0
        Set pos = after, how = "", found = $EXTRACT(t, at, after - 1)
        If found = value {
            If $LOCATE($EXTRACT(t, after, after + 10), "^(?:[0-9]|" _ ..#HOW _ ")") Set how = "(exact)"
        } Else {
            For word = "lowercase", "uppercase", "titlecase" { If found = ..InLetters(value, word) Set how = "(" _ word _ ")" Quit }
            Continue:how=""
        }
        Do ..Take(.t, at, after, token _ how)
    }
}

/// The mark for every place a pattern finds in one of the copies, and for the rest of the text where its search stopped. While
/// other values wait for their turn (map, here and the value's own i given), a place is left that belongs to one of them (Waits),
/// and one with a "^" in it: the fields of an operation key or of a message are not one number written in groups.
ClassMethod Withhold(ByRef t, which As %String, pattern As %String, mark As %String, ByRef map, ByRef here, i As %Integer = "") [ Private ]
{
    Do ##class(Shutter.Util.ValueMatch).Places(t(which), pattern, .place, $GET(t("until")))
    For n = 1:1:place {
        Set at = $LIST(place(n), 1), after = $LIST(place(n), 2), found = $LIST(place(n), 3)
        If (i '= "") && (found '= "") Continue:(found["^")||..Waits(.t,at,after,.map,.here,i)
        Do ..Take(.t, at, after, mark)
    }
}

/// Whether a place found for one value belongs to a later one: it is a part of where that one stands as it is written (the
/// digits of V00778899-1 in V00778899), or it only adds letters or marks to it ("MRN 100234", when both MRN-100234 and 100234 are
/// the case's).
ClassMethod Waits(ByRef t, at As %Integer, after As %Integer, ByRef map, ByRef here, i As %Integer) As %Boolean [ Private ]
{
    For {
        Set i = $ORDER(here(i))
        Return:i="" 0
        // As much of the text around the place as this value and what its pattern looks at beside it can reach.
        Set size = $LENGTH($LIST(map(i), 2)) + 8, from = $SELECT(at > size: at - size, 1: 1), near = $EXTRACT(t("written"), from, after + size), pos = 1
        For {
            Set start = $LOCATE(near, map(i, "written"), pos, end)
            Quit:start=0
            Set pos = end, start = from + start - 1, end = from + end - 1
            If (start <= at) && (end >= after) Return 1
            If (start >= at) && (end <= after) && (($EXTRACT(t, at, start - 1) _ $EXTRACT(t, end, after - 1))'?.E1N.E) Return 1
        }
    }
}

/// A place taken, in both copies, and with it whatever was taken inside it before: the rest of a text may hold tokens.
ClassMethod Take(ByRef t, at As %Integer, after As %Integer, by As %String) [ Private ]
{
    For {
        Set inner = $ORDER(t("taken", at))
        Quit:(inner="")||(inner'<after)
        Kill t("taken", inner)
    }
    Set t("taken", at) = $LISTBUILD(after, by), fill = ..Filler(after - at)
    Set $EXTRACT(t("written"), at, after - 1) = fill, $EXTRACT(t("any"), at, after - 1) = fill
}

ClassMethod Filler(length As %Integer) As %String [ Private ]
{
    Quit $TRANSLATE($JUSTIFY("", length), " ", $CHAR(57344))
}

ClassMethod Filled(text As %String, pattern As %String) As %String [ Private ]
{
    Set pos = 1
    For {
        Set at = $LOCATE(text, pattern, pos, after)
        Quit:at=0
        Set $EXTRACT(text, at, after - 1) = ..Filler(after - at), pos = after
    }
    Quit text
}

ClassMethod Replaced(text As %String, pattern As %String, by As %String) As %String [ Private ]
{
    Quit:'$LOCATE(text, pattern) text
    Set matcher = ##class(%Regex.Matcher).%New(pattern, text)
    Quit matcher.ReplaceAll(by)
}

/// A value in the letters one of the words of HOW says; as it is for "exact" and for none.
ClassMethod InLetters(value As %String, how As %String) As %String [ Private ]
{
    If how '= "titlecase" Quit $CASE(how, "lowercase": $ZCONVERT(value, "L"), "uppercase": $ZCONVERT(value, "U"), : value)
    // The first letter after anything that is no letter: O'Brien-Smith.
    Set out = "", was = 0
    For i = 1:1:$LENGTH(value) {
        Set c = $EXTRACT(value, i), letter = c?1A
        Set out = out _ $ZCONVERT(c, $SELECT(letter && 'was: "U", 1: "L")), was = letter
    }
    Quit out
}

/// A number as the model may read it: the token of the value it is, a text when it holds one, else the number. A number of four
/// digits or fewer (a version, a count, a status) counts only when it is a value.
ClassMethod NumberWith(number As %String, ByRef map, Output type As %String) As %String [ Private ]
{
    Set text = number
    If ($LENGTH(number) < 201) && $DATA(map("value", number)) { Set text = map("value", number) } ElseIf $LENGTH(number) > 4 { Set text = ..TokeniseWith(number, .map) }
    Set type = $SELECT(text = number: "number", 1: "string")
    Quit text
}

/// The start of a text that holds tokens, max characters at most: cut before a token or a mark, never inside one, or the start
/// of MRN-T12 would come back as another patient's number.
ClassMethod Cut(text As %String, max As %Integer) As %String [ Private ]
{
    If $LENGTH(text) <= max Quit text
    Set pos = $SELECT(max > 40: max - 40, 1: 1)
    For {
        Set at = $LOCATE(text, ..#TOKENRE _ "(?:" _ ..#HOW _ ")?|\((?:number |name |date )?withheld\)", pos, after)
        Quit:(at=0)||(at>max)
        If after - 1 > max Set max = at - 1 Quit
        Set pos = after
    }
    Quit $EXTRACT(text, 1, max)
}

// ---- the way back ----

/// What a model gave as JSON, its values back in it as people and the gate must read them. Only texts change: the values go into
/// the parsed object and never into its text, so whatever a value holds (a quote, a backslash, a line feed, the end of the
/// string and a field after it), the object keeps the keys, the shape and the numbers the submit tool checked, and the value
/// reads as the message holds it. A key is left as it is. What is no JSON object or array comes back untouched, its tokens with
/// it: a value could make an object of it that nobody checked.
ClassMethod RestoreJSON(case As Shutter.Store.Case, json As %String) As %String
{
    If $ZSTRIP(json, "<>W") = "" Quit json
    Set obj = ##class(Shutter.Util.Json).Parse(json, .sc)
    If '$ISOBJECT(obj) || $$$ISERR(sc) Quit json
    Do ..Load(case, .map), ..RestoreNode(obj, .map)
    Quit obj.%ToJSON()
}

ClassMethod RestoreNode(node As %DynamicAbstractObject, ByRef map) [ Private ]
{
    Set iter = node.%GetIterator(), n = 0
    While iter.%GetNext(.key, .value) {
        If $ISOBJECT(value) { Do ..RestoreNode(value, .map) } ElseIf node.%GetTypeOf(key) = "string" { Set n = n + 1, place(n) = key, text(n) = ..PutBack(..Visible(value), .map) }
    }
    For i = 1:1:n { Do node.%Set(place(i), text(i), "string") }
}

/// What a model said as text (its words, an error), its values back in it.
ClassMethod RestoreText(case As Shutter.Store.Case, text As %String) As %String
{
    Do ..Load(case, .map)
    Quit ..PutBack(..Clean(text), .map)
}

/// Every token of the case replaced by its value, wherever it stands, in one pass: what is put in is not looked at again. A token
/// the case has no value for stays as it is written.
ClassMethod PutBack(text As %String, ByRef map) As %String [ Private ]
{
    Set out = "", pos = 1
    For {
        Set at = $LOCATE(text, ..#TOKENRE _ "(?:" _ ..#HOW _ ")?", pos, after, found)
        Quit:at=0
        Set token = $PIECE(found, "("), value = found
        If ($LENGTH(token) < 25) && $DATA(map("token", token)) Set value = ..InLetters(map("token", token), $PIECE($PIECE(found, "(", 2), ")"))
        Set out = out _ $EXTRACT(text, pos, at - 1) _ value, pos = after
    }
    Quit out _ $EXTRACT(text, pos, *)
}

/// Agent-written text with its invisible characters removed (v1.35): zero-width characters (U+200B to U+200F, U+2060 to
/// U+2064, U+FEFF), the bidirectional controls (U+202A to U+202E, U+2066 to U+2069) and the control characters other than
/// tab, line feed and carriage return (U+0000 to U+001F, U+007F to U+009F), as characters and as JSON escapes of the same
/// code points. The way back applies it to everything a model wrote before the store keeps it, so what an approver reads on the
/// case page or in an email is what the text says, with nothing hidden in it and nothing that reverses or breaks a line.
ClassMethod Clean(text As %String) As %String
{
    Set out = ..Visible(text)
    // The same code points written as JSON escapes, in a text that is or quotes JSON.
    Set pos = 1
    For {
        Set at = $LOCATE(out, "(?i)\\u(200[b-f]|202[a-e]|206[0-9]|feff|000[0-8]|000[b-f]|001[0-9a-f]|007f|008[0-9a-f]|009[0-9a-f])", pos, after)
        Quit:at=0
        Set out = $EXTRACT(out, 1, at - 1) _ $EXTRACT(out, after, *), pos = at
    }
    Quit out
}

/// A text without those characters, its escapes left: they are letters like any other in a text that is not JSON.
ClassMethod Visible(text As %String) As %String [ Private ]
{
    Quit ..Replaced(text, ..#HIDDEN _ "|[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F]", "")
}

/// The tokens left in a text on the way back (ones the case has no value for), as a comma list; "" when none.
ClassMethod Unresolved(text As %String) As %String
{
    Set out = "", pos = 1
    For {
        Set at = $LOCATE(text, ..#TOKENRE, pos, after, found)
        Quit:at=0
        If '$LISTFIND($LISTFROMSTRING(out, ","), found) Set out = out _ $SELECT(out = "": "", 1: ",") _ found
        Set pos = after
    }
    Quit out
}

/// Replace a value by another wherever it stands as a whole identifier (not inside a longer run of letters, digits,
/// hyphens or underscores), whatever its case when caseless is set (a name written "SMITH" in the message and "Smith" in an
/// error echo): for the publisher's copy (Reduce, alone), the last check of a redacted file (Shutter.API.CaseBundle) and a
/// message's own ids in a typed question (Shutter.Util.QuestionCheck). The value is quoted for the regular expression piece by
/// piece, so a \E inside it is safe.
ClassMethod ReplaceBounded(text As %String, value As %String, by As %String, caseless As %Boolean = 0) As %String
{
    If value = "" Quit text
    If caseless { Quit:'($ZCONVERT(text, "U") [ $ZCONVERT(value, "U")) text } Else { Quit:'(text [ value) text }
    Set quoted = ""
    For p = 1:1:$LENGTH(value, "\E") { Set quoted = quoted _ $SELECT(p > 1: "\\E", 1: "") _ "\Q" _ $PIECE(value, "\E", p) _ "\E" }
    Set pattern = $SELECT(caseless: "(?i)", 1: "") _ "(?<![A-Za-z0-9_-])" _ quoted _ "(?![A-Za-z0-9_-])"
    Set out = "", pos = 1
    For {
        Set at = $LOCATE(text, pattern, pos, after)
        Quit:at=0
        Set out = out _ $EXTRACT(text, pos, at - 1) _ by, pos = after
    }
    Quit out _ $EXTRACT(text, pos, *)
}

}
