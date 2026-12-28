/// A site's own entry in the catalogue (CONTRACTS 6.8), id L<n>: a pattern, a scope and words, of one kind, stop. When
/// it matches a case, the case goes to a person with the site's words; it can never resend, close, reconcile or release,
/// because it has no field for who decides or the outcome: the matcher writes person and escalate for every site entry
/// it reads (Shutter.Catalogue.Matcher). This row is the entry's state; its content is in its versions
/// (Shutter.Catalogue.SiteEntryVersion), its proofs in Shutter.Catalogue.SiteEntryProof and what was done to it in
/// Shutter.Catalogue.SiteEntryEvent. The shipped seed never touches these tables.
///
/// The lifecycle: a draft (anyone with Shutter_Configure edits it and runs proofs), a proposal (frozen: the action, the
/// version and the digest are fixed and a passing proof of that digest is attached), active (a second person approved
/// it; the catalogue's version carries it), retired (history kept, the id never used again). One approver may suspend
/// an active entry at once; resuming and retiring are proposals like an activation.
Class Shutter.Catalogue.SiteEntry Extends (%Persistent, %JSON.Adaptor)
{

/// L1, L2, ...: given by Shutter, never reused, never an E id.
Property EntryId As %String(MAXLEN = 16) [ Required ];

Index EntryIdx On EntryId [ Unique ];

/// draft (never active yet), active, suspended or retired.
Property State As %String(MAXLEN = 16) [ InitialExpression = "draft" ];

Index StateIdx On State;

/// The version in force (or last in force, for a suspended or retired entry); 0 while there has been none.
Property ActiveVersion As %Integer [ InitialExpression = 0 ];

/// The open draft's version number, 0 when there is none. A draft beside an active version changes nothing until it
/// is approved.
Property DraftVersion As %Integer [ InitialExpression = 0 ];

/// The active version's priority: among site entries that match the same case, the lowest leads, then the older id.
Property Priority As %Integer [ InitialExpression = 100 ];

/// The open proposal, when ProposalAction is not empty: activate (the draft), retire or resume (the active version).
Property ProposalAction As %String(MAXLEN = 16);

Property ProposalVersion As %Integer;

Property ProposalDigest As %String(MAXLEN = 80);

Property ProposalBy As %String(MAXLEN = 160);

Property ProposalAt As %String(MAXLEN = 30);

Property ProposalProofId As %String(MAXLEN = 20);

/// Set by the recheck after an upgrade or a profile save (R14): the entry still applies, and a person should look.
Property NeedsReview As %Boolean [ InitialExpression = 0 ];

/// What the recheck found: {dropped: [{condition, why}], notes: [...], trigger, release, checked_at}.
Property ReviewJSON As %String(MAXLEN = "");

/// The pattern the matcher uses when the recheck dropped a predicate: the active version's without it, so the entry
/// matches more and never less. Empty when the version's own pattern stands. What a recheck dropped stays dropped until
/// a new version of the entry is approved.
Property EffectiveJSON As %String(MAXLEN = "");

/// The scope the matcher uses when the recheck dropped a scope fact (a fact the entry's own matching fixture reads
/// differently under this release): the active version's without it, so the entry matches more and never less. Empty
/// when the version's own scope stands; kept, as EffectiveJSON is, until a new version is approved.
Property EffectiveScopeJSON As %String(MAXLEN = "");

Property SuspendedBy As %String(MAXLEN = 160);

Property SuspendedAt As %String(MAXLEN = 30);

Property SuspendedReason As %String(MAXLEN = 1000);

/// Counts every change of the row, for expectedVersion on a change of the draft.
Property Revision As %Integer [ InitialExpression = 1 ];

Property CreatedBy As %String(MAXLEN = 160);

Property CreatedAt As %String(MAXLEN = 30);

Property UpdatedAt As %String(MAXLEN = 30);

/// How long a match waits for a recheck another process is running, in seconds: longer than an approval holds the lock.
Parameter RECHECKWAIT = 15;

/// How many characters of an entry's history a list of changed receivers may take (an event holds 2,000).
Parameter LISTWORDS = 700;

// ---- reading ----

/// The entry with this id, letter for letter: the column compares without regard to case, so "l1" would find L1, while
/// every other comparison of ids (the proof's other entries, the impact's leader) is exact. "" for no such entry.
ClassMethod ById(id As %String) As Shutter.Catalogue.SiteEntry
{
    Set rid = ..RowId(id)
    If rid = "" Quit ""
    Set e = ..%OpenId(rid)
    If '$ISOBJECT(e) || (e.EntryId '= id) Quit ""
    Quit e
}

/// The stored row of an entry, read again from the disk: under the lock, a copy the process already has open (a
/// caller's, or this method's own from before the lock) is never taken for the stored row, since %OpenId would hand it
/// back as it was read.
ClassMethod Fresh(id As %String) As Shutter.Catalogue.SiteEntry [ Private ]
{
    Set e = ..ById(id)
    If $ISOBJECT(e) $$$ThrowOnError(e.%Reload())
    Quit e
}

/// The row id of an entry, read from the index alone (so a row whose data cannot be read is still found), or "".
ClassMethod RowId(id As %String) As %String
{
    If '..IsSiteId(id) Quit ""
    Set rid = ""
    &sql(SELECT ID INTO :rid FROM Shutter_Catalogue.SiteEntry WHERE EntryId = :id)
    If (SQLCODE '= 0) || (rid = "") Quit ""
    Quit rid
}

/// The entry id a row is indexed under, read from the index alone, or "".
ClassMethod IdOfRow(rid As %String) As %String [ Private ]
{
    Set key = ""
    For {
        Set key = $ORDER(^Shutter.Catalogue.SiteEntryI("EntryIdx", key)) Quit:key=""
        If $DATA(^Shutter.Catalogue.SiteEntryI("EntryIdx", key, rid)) Return $ZSTRIP(key, "<>W")
    }
    Quit ""
}

/// Whether an id has the form of a site entry's.
ClassMethod IsSiteId(id As %String) As %Boolean
{
    Quit $MATCH(id, "L[1-9][0-9]*")
}

/// The generation: raised at every activation, suspension, resumption and retirement and never lowered, so an approval
/// voided by one change is not made valid again by undoing it. 0 on a site that never activated an entry.
ClassMethod Generation() As %Integer
{
    Quit +$GET(^Shutter.Catalogue.Site("generation"))
}

/// What the catalogue's version carries after the shipped list: "" on a site that never activated an entry (its
/// version string stays the shipped one), else ";g<generation>:" and the active entries' ids and versions. When the
/// entries can't be read the part after the generation is "unreadable", which no plan's version ever equals.
ClassMethod VersionSuffix() As %String
{
    Set generation = ..Generation()
    If generation = 0 Quit ""
    Set ids = ..ActiveIds(, .problem)
    Quit ";g" _ generation _ ":" _ $SELECT(problem '= "": "unreadable", 1: ids)
}

/// The active entries as "L1@2,L4@1", in the order they were made, leaving one out when asked. A query that fails sets
/// <var>problem</var>: the matcher then answers error (R13), never "no entries".
ClassMethod ActiveIds(exceptId As %String = "", Output problem As %String) As %String
{
    Set out = "", problem = ""
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT EntryId, ActiveVersion FROM Shutter_Catalogue.SiteEntry WHERE State = 'active' ORDER BY ID")
    If rs.%SQLCODE < 0 Set problem = "the active site entries cannot be listed (SQLCODE " _ rs.%SQLCODE _ ")" Quit ""
    Set sc = $$$OK
    Try {
        While rs.%Next(.sc) {
            Continue:(rs.%Get("EntryId") = exceptId)
            Set out = out _ $SELECT(out = "": "", 1: ",") _ rs.%Get("EntryId") _ "@" _ rs.%Get("ActiveVersion")
        }
    } Catch ex {
        Set sc = ex.AsStatus()
    }
    If $$$ISERR(sc) || (rs.%SQLCODE < 0) Set problem = "the active site entries cannot be listed: " _ $SELECT($$$ISERR(sc): $SYSTEM.Status.GetErrorText(sc), 1: "SQLCODE " _ rs.%SQLCODE) Quit ""
    Quit out
}

/// How many entries are active, one left out when asked. <var>failed</var> is 1 when the count could not be read: a
/// caller then never takes it for none.
ClassMethod ActiveCount(exceptId As %String = "", Output failed As %Boolean) As %Integer
{
    Set n = 0, failed = 0
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Catalogue.SiteEntry WHERE State = 'active' AND (:exceptId IS NULL OR EntryId <> :exceptId))
    If SQLCODE < 0 Set failed = 1
    Quit +n
}

/// What a completed recheck is bound to: this release and the inputs it read, which every save of the site profile and
/// every change of the vocabulary in force counts (InputsChanged). A recheck stores it in ^Shutter.Catalogue.Site("checked")
/// as it read it when it began, so a profile saved during or after a recheck always leaves the stored mark another, and
/// the entries are checked again before any case is matched on them. The stored profile's own version is part of it too,
/// so a save that committed is never taken for one already checked, even when it was not counted (the saving process
/// ended between its commit and the count). A version that cannot be read gives a mark no recheck recorded, so each
/// match checks the entries again first.
ClassMethod CheckedMark() As %String
{
    Set version = ""
    &sql(SELECT Version INTO :version FROM Shutter_Store.SiteProfile WHERE Name = 'current')
    If SQLCODE < 0 Set version = "unreadable:" _ $JOB _ ":" _ $ZHOROLOG
    Quit $PARAMETER("Shutter.Setup", "VERSION") _ "|" _ (+$GET(^Shutter.Catalogue.Site("inputs"))) _ "|" _ version
}

/// Whether a recheck completed under this release and the inputs in force.
ClassMethod IsChecked() As %Boolean
{
    Quit $GET(^Shutter.Catalogue.Site("checked")) = ..CheckedMark()
}

/// Something the recheck reads has changed (the site profile was saved, another vocabulary was put in force): the entries
/// are checked again before the next case is matched on them.
ClassMethod InputsChanged(cause As %String = "profile")
{
    Set n = $INCREMENT(^Shutter.Catalogue.Site("inputs"))
    // Why the entries are to be checked again, until a recheck completes: a catch-up recheck at the next read names it
    Set ^Shutter.Catalogue.Site("cause") = cause
}

/// What a pending recheck is for: the change that left the entries unchecked (a profile save, a vocabulary put in force,
/// or a recheck that could not complete), else the upgrade.
ClassMethod PendingCause() As %String
{
    Quit $GET(^Shutter.Catalogue.Site("cause"), "upgrade")
}

/// One entry as the matcher reads it: what a stored row gives it and nothing else.
ClassMethod MatchItem(id As %String, version As %Integer, content As %DynamicObject, pattern As %DynamicObject, scope As %DynamicObject = "") As %DynamicObject
{
    Set json = "Shutter.Util.Json"
    Set m = {}
    Set m.id = id, m.version = +version, m.title = $CLASSMETHOD(json, "Str", content, "title")
    Do m.%Set("priority", +$CLASSMETHOD(json, "Str", content, "priority", 100), "number")
    Set m.scope = $SELECT($ISOBJECT(scope): scope, $ISOBJECT(content.%Get("scope")): content.%Get("scope"), 1: {})
    Set m.pattern = $SELECT($ISOBJECT(pattern): pattern, 1: {})
    Set m.why = $CLASSMETHOD(json, "Str", content, "why"), m.team = $CLASSMETHOD(json, "Str", content, "team")
    Set m.instructions = $CLASSMETHOD(json, "Str", content, "instructions"), m.prose = $CLASSMETHOD(json, "Str", content, "prose")
    Quit m
}

/// A list of match items with one more laid over it, in the matcher's order: the priority, then the id's number.
ClassMethod Ordered(list As %DynamicArray, extra As %DynamicObject = "") As %DynamicArray
{
    Set it = list.%GetIterator()
    While it.%GetNext(, .m) { Set sorted(+m.priority, +$EXTRACT(m.id, 2, *), m.id) = m }
    If $ISOBJECT(extra) Set sorted(+extra.priority, +$EXTRACT(extra.id, 2, *), extra.id) = extra
    Set out = [], p = ""
    For {
        Set p = $ORDER(sorted(p)) Quit:p=""
        Set n = ""
        For {
            Set n = $ORDER(sorted(p, n)) Quit:n=""
            Set id = ""
            For { Set id = $ORDER(sorted(p, n, id), 1, m) Quit:id=""  Do out.%Push(m) }
        }
    }
    Quit out
}

/// The active entries as the matcher reads them, in its order. After an upgrade they are rechecked first (R14), before
/// any case is matched. An active row that can't be read sets <var>problem</var>: the matcher then answers error, which
/// stops every write, and the entry is never skipped (R13). So does a site with active entries that no recheck has
/// completed under this release yet (one could not take the lock, or could not save what it found): the recheck is tried
/// again at every match until one completes, and until then no case is matched on entries that were not checked.
ClassMethod ActiveList(Output problem As %String, exceptId As %String = "") As %DynamicArray
{
    Set problem = "", list = []
    Set release = $PARAMETER("Shutter.Setup", "VERSION")
    If '..IsChecked() {
        // A recheck another process is running is waited for, not taken for one that failed: the wait is longer than an
        // approval's, and one completed meanwhile is not run again. A caller that cannot write gets error until a process
        // that can has run it.
        Set ok = 0
        Try { Do ..Recheck(..PendingCause(), 1, .ok, ..#RECHECKWAIT, 1) } Catch ex { Set ok = 0 }
        Set count = ..ActiveCount(, .failed)
        If 'ok && ((count > 0) || failed) Set problem = ..UncheckedWords(release) Quit []
    }
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, EntryId FROM Shutter_Catalogue.SiteEntry WHERE State = 'active' ORDER BY ID")
    If rs.%SQLCODE < 0 Set problem = "the active site entries cannot be read (SQLCODE " _ rs.%SQLCODE _ ")" Quit []
    Set rsc = $$$OK
    Try {
        While rs.%Next(.rsc) {
            Set id = rs.%Get("EntryId")
            Continue:(id = exceptId)
            Set e = ..%OpenId(rs.%Get("ID"))
            If '$ISOBJECT(e) Set problem = "the row of site entry " _ id _ " cannot be opened" Quit
            Set v = ##class(Shutter.Catalogue.SiteEntryVersion).Find(e.EntryId, e.ActiveVersion)
            Set content = $SELECT($ISOBJECT(v): v.Content(), 1: "")
            If '$ISOBJECT(content) Set problem = "version " _ e.ActiveVersion _ " of site entry " _ id _ " cannot be read" Quit
            Set pattern = content.%Get("pattern")
            If e.EffectiveJSON '= "" Set pattern = ##class(Shutter.Util.Json).Parse(e.EffectiveJSON, .sc)
            If '$ISOBJECT(pattern) || 'pattern.%IsA("%Library.DynamicObject") Set problem = "the pattern of site entry " _ id _ " cannot be read" Quit
            Set scope = content.%Get("scope")
            If e.EffectiveScopeJSON '= "" {
                Set scope = ##class(Shutter.Util.Json).Parse(e.EffectiveScopeJSON, .sc)
                If '$ISOBJECT(scope) || 'scope.%IsA("%Library.DynamicObject") Set problem = "the widened scope of site entry " _ id _ " cannot be read" Quit
            }
            If $ISOBJECT(scope) && 'scope.%IsA("%Library.DynamicObject") Set problem = "the scope of site entry " _ id _ " cannot be read" Quit
            Do list.%Push(..MatchItem(e.EntryId, e.ActiveVersion, content, pattern, scope))
        }
    } Catch ex {
        Set rsc = ex.AsStatus()
    }
    // A row the query itself cannot read ends the listing early: it is a problem, never the end of the entries (R13).
    If (problem = "") && ($$$ISERR(rsc) || (rs.%SQLCODE < 0)) Set problem = "the active site entries cannot be read: " _ $SELECT($$$ISERR(rsc): $SYSTEM.Status.GetErrorText(rsc), 1: "SQLCODE " _ rs.%SQLCODE)
    If problem '= "" Quit []
    Quit ..Ordered(list)
}

/// Which of the site's own entries stopped a case, for the closures that run outside the case workflow (the outage close,
/// the engine's delivery read, the resend set and the outage run's settle), so that none of them settles such a case, or
/// offers its message, without a person seeing the brake. In order: the match its current evidence carries, when that
/// match is a site entry's; the entry the case recorded from earlier evidence (Shutter.Store.Case.SiteEntry); and, on a
/// site that has activated an entry, its stored evidence matched now against the active entries, so a case whose evidence
/// was collected before an entry was activated is held by it too. {entry, title, instructions}, or "" for a case no site
/// entry stops. When that cannot be told (the case's record, the active entries or its stored evidence cannot be read, the
/// evidence was matched as error, or matching it now fails) the case is held all the same: entry is "" and unread says why.
/// <var>cache</var> keeps the active entries between calls of one pass (the resend set's).
ClassMethod StoppedCase(case As Shutter.Store.Case, ByRef cache) As %DynamicObject
{
    Set json = "Shutter.Util.Json", matcher = "Shutter.Catalogue.Matcher"
    If '$ISOBJECT(case) Quit ""
    // The case's current evidence: unread says why, when it is on record and cannot be read.
    Set summary = "", evidence = ""
    Try {
        Set snap = case.CurrentSnapshot
        Set summary = $SELECT($ISOBJECT(snap): snap.SummaryObject(), 1: "")
    } Catch ex {
        Set summary = "", evidence = "its stored evidence cannot be read: " _ $EXTRACT(ex.DisplayString(), 1, 200)
    }
    If (evidence = "") && '$ISOBJECT(summary) && (case.CurrentSnapshotGetObjectId() '= "") Set evidence = "its stored evidence cannot be read"
    Set cat = $SELECT($ISOBJECT(summary): summary.%Get("catalogue"), 1: "")
    Set m = $SELECT($ISOBJECT(cat) && (cat.%GetTypeOf("matches") = "array") && (cat.%Get("matches").%Size() > 0): cat.%Get("matches").%Get(0), 1: "")
    If $ISOBJECT(m) && ($CLASSMETHOD(json, "Str", m, "origin") = "site") {
        Quit {"entry": ($CLASSMETHOD(json, "Str", m, "id")), "title": ($CLASSMETHOD(json, "Str", m, "title")), "instructions": ($CLASSMETHOD(json, "Str", m, "instructions"))}
    }
    // Earlier evidence of the case matched one (the case keeps it, Shutter.Store.Case.SiteEntry): its words as the
    // entry's version in force (or last in force) gives them.
    Set marked = case.StoredSiteEntry(.unreadable)
    If unreadable Quit ..Unread("the case's record of its site entry cannot be read")
    If marked = "" {
        // The evidence was matched when the site's entries could not be read: that answered nothing either way.
        If $ISOBJECT(cat) && ($CLASSMETHOD(json, "Str", cat, "decision") = "error") Quit ..Unread("its evidence was matched while the site's own entries could not be read")
        If ..Generation() = 0 Quit ""
        If '$DATA(cache("list")) Set cache("list") = ..ActiveList(.problem), cache("problem") = problem
        If cache("problem") '= "" Quit ..Unread(cache("problem"))
        Set list = cache("list")
        If list.%Size() = 0 Quit ""
        // A case with no evidence yet has nothing to match. One whose evidence is on record but cannot be read is never
        // taken for a case no entry stops.
        If evidence '= "" Quit ..Unread(evidence)
        If '$ISOBJECT(summary) Quit ""
        // The stored evidence matched now: an entry activated since it was collected holds the case as well.
        Set hit = "", failed = ""
        Try {
            Set conditions = $CLASSMETHOD(matcher, "Conditions", case, summary, ##class(Shutter.Store.ChainItem).KindFor(case))
            Set scope = $CLASSMETHOD(matcher, "Scope", case, summary)
            Set it = list.%GetIterator()
            While it.%GetNext(, .s) { If $CLASSMETHOD(matcher, "ScopeHolds", s.%Get("scope"), scope) && $CLASSMETHOD(matcher, "SiteHolds", s.%Get("pattern"), conditions) Set hit = s Quit }
        } Catch ex {
            Set failed = "its evidence could not be matched against the site's own entries: " _ $EXTRACT(ex.DisplayString(), 1, 200)
        }
        If failed '= "" Quit ..Unread(failed)
        If '$ISOBJECT(hit) Quit ""
        Quit {"entry": (hit.id), "title": (hit.title), "instructions": (hit.instructions)}
    }
    Set out = {"entry": (marked), "title": "", "instructions": ""}
    Set e = ..ById(marked)
    Set v = $SELECT($ISOBJECT(e) && (e.ActiveVersion > 0): ##class(Shutter.Catalogue.SiteEntryVersion).Find(marked, e.ActiveVersion), 1: "")
    Set content = $SELECT($ISOBJECT(v): v.Content(), 1: "")
    If $ISOBJECT(content) Set out.title = $CLASSMETHOD(json, "Str", content, "title"), out.instructions = $CLASSMETHOD(json, "Str", content, "instructions")
    Quit out
}

/// The words for a case one of the site's own entries stopped: the entry, and its instructions when it has them.
ClassMethod StoppedWords(stopped As %DynamicObject) As %String
{
    If stopped.entry = "" Quit "the site's own entries cannot be told for this case (" _ stopped.unread _ "), so a person decides"
    Set words = "the site's own scenario " _ stopped.entry _ " asks a person"
    If stopped.instructions '= "" Set words = words _ ": " _ stopped.instructions
    Quit words
}

/// What holds a case, as a headline names it: "the site's own scenario L1", or the entries that could not be told.
ClassMethod StoppedLabel(stopped As %DynamicObject) As %String
{
    Quit $SELECT(stopped.entry '= "": "the site's own scenario " _ stopped.entry, 1: "a site entry that could not be told")
}

/// A hold whose entry cannot be told, with the reason.
ClassMethod Unread(why As %String) As %DynamicObject [ Private ]
{
    Quit {"entry": "", "title": "", "instructions": "", "unread": (why)}
}

/// How many cases an entry sent to a person: the cases with a plan that names it, in all or since a number of days.
ClassMethod CasesSent(id As %String, days As %Integer = 0) As %Integer
{
    Set n = 0
    If days > 0 {
        Set since = ##class(Shutter.Util.Time).FromNow(-86400 * days)
        &sql(SELECT COUNT(DISTINCT "Case") INTO :n FROM Shutter_Store.Plan WHERE CatalogueEntry = :id AND CreatedAt >= :since)
    } Else {
        &sql(SELECT COUNT(DISTINCT "Case") INTO :n FROM Shutter_Store.Plan WHERE CatalogueEntry = :id)
    }
    Quit +n
}

/// The state a person reads: proposed while a never-active entry waits for its approval, else the row's state.
Method ShownState() As %String
{
    Quit $SELECT((..State = "draft") && (..ProposalAction '= ""): "proposed", 1: ..State)
}

/// How many cases each entry sent to a person, in all (<var>all</var>) and in the last 30 days (<var>recent</var>), by
/// the entry's id: two counts over the plans for the whole list, where CasesSent per entry would read them twice for
/// every entry.
ClassMethod SentCounts(Output all, Output recent)
{
    Kill all, recent
    Set since = ##class(Shutter.Util.Time).FromNow(-86400 * 30)
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT CatalogueEntry AS e, COUNT(DISTINCT ""Case"") AS n FROM Shutter_Store.Plan WHERE CatalogueEntry IS NOT NULL GROUP BY CatalogueEntry")
    While rs.%Next() { Set all(rs.%Get("e")) = +rs.%Get("n") }
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT CatalogueEntry AS e, COUNT(DISTINCT ""Case"") AS n FROM Shutter_Store.Plan WHERE CatalogueEntry IS NOT NULL AND CreatedAt >= ? GROUP BY CatalogueEntry", since)
    While rs.%Next() { Set recent(rs.%Get("e")) = +rs.%Get("n") }
}

/// The entry for the API. <var>full</var> adds every version, the proofs and the events. <var>all</var> and
/// <var>recent</var>, when given, are the counts SentCounts read for a whole list.
Method Describe(full As %Boolean = 0, ByRef all, ByRef recent) As %DynamicObject
{
    Set json = "Shutter.Util.Json", versionClass = "Shutter.Catalogue.SiteEntryVersion"
    Set o = {}
    Set o.id = ..EntryId, o.state = ..ShownState(), o.kind = "stop"
    Do o.%Set("activeVersion", +..ActiveVersion, "number"), o.%Set("draftVersion", +..DraftVersion, "number"), o.%Set("revision", +..Revision, "number")
    Set active = $SELECT(..ActiveVersion > 0: $CLASSMETHOD(versionClass, "Find", ..EntryId, ..ActiveVersion), 1: "")
    Set draft = $SELECT(..DraftVersion > 0: $CLASSMETHOD(versionClass, "Find", ..EntryId, ..DraftVersion), 1: "")
    Set shown = $SELECT($ISOBJECT(active): active, 1: draft)
    Set content = $SELECT($ISOBJECT(shown): shown.Content(), 1: "")
    If $ISOBJECT(content) {
        Set o.title = $CLASSMETHOD(json, "Str", content, "title"), o.sentence = $CLASSMETHOD(versionClass, "Sentence", content)
        Set o.content = content, o.digest = shown.Digest
        Do o.%Set("version", +shown.Version, "number")
    } Else {
        Set o.title = "", o.sentence = "", o.unreadable = "This entry's content cannot be read"
    }
    If $ISOBJECT(active) Set o.approvedBy = active.ApprovedBy, o.approvedAt = active.ApprovedAt
    If $ISOBJECT(draft) && $ISOBJECT(active) {
        Set d = {}
        Do d.%Set("version", +draft.Version, "number")
        Set d.digest = draft.Digest, d.writtenBy = draft.WrittenBy, d.writtenAt = draft.WrittenAt
        Set dc = draft.Content()
        If $ISOBJECT(dc) Set d.content = dc, d.sentence = $CLASSMETHOD(versionClass, "Sentence", dc)
        Set o.draft = d
    }
    If ..ProposalAction '= "" {
        Set p = {}
        Set p.action = ..ProposalAction, p.digest = ..ProposalDigest, p.by = ..ProposalBy, p.at = ..ProposalAt, p.proofId = ..ProposalProofId
        Do p.%Set("version", +..ProposalVersion, "number")
        // Which proof an approval stands on now, and whether the one proposed on is still current: an approver reads that
        // proof's impact, not a stale one's.
        Set own = ##class(Shutter.Catalogue.SiteEntryProof).%OpenId(..ProposalProofId)
        Do p.%Set("proofCurrent", $ISOBJECT(own) && own.Passed && own.Current(), "boolean")
        Set stands = ..StandsOn()
        Set p.standsOn = $SELECT($ISOBJECT(stands): stands.%Id() _ "", 1: "")
        Set o.proposal = p
    }
    Do o.%Set("needsReview", ''..NeedsReview, "boolean")
    If ..ReviewJSON '= "" Set o.review = $CLASSMETHOD(json, "Parse", ..ReviewJSON, .sc)
    If ..EffectiveJSON '= "" Set o.effectivePattern = $CLASSMETHOD(json, "Parse", ..EffectiveJSON, .sc)
    If ..EffectiveScopeJSON '= "" Set o.effectiveScope = $CLASSMETHOD(json, "Parse", ..EffectiveScopeJSON, .sc)
    If ..State = "suspended" {
        Set o.suspended = {"by": (..SuspendedBy), "at": (..SuspendedAt), "reason": (..SuspendedReason)}
        // What a person reads before proposing or approving that it applies again (CONTRACTS 21.11)
        Set o.resumeChanges = ..ResumeChanges($THIS)
    }
    If $DATA(all) || $DATA(recent) {
        Do o.%Set("casesSent", +$GET(all(..EntryId)), "number"), o.%Set("casesSent30", +$GET(recent(..EntryId)), "number")
    } Else {
        Do o.%Set("casesSent", ..CasesSent(..EntryId), "number"), o.%Set("casesSent30", ..CasesSent(..EntryId, 30), "number")
    }
    Set o.createdBy = ..CreatedBy, o.createdAt = ..CreatedAt, o.updatedAt = ..UpdatedAt
    If full {
        Set versions = []
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Catalogue.SiteEntryVersion WHERE EntryId = ? ORDER BY Version DESC", ..EntryId)
        While rs.%Next() {
            Set v = $CLASSMETHOD(versionClass, "%OpenId", rs.%Get("ID"))
            If $ISOBJECT(v) Do versions.%Push(v.ToObject())
        }
        Set o.versions = versions
        Set o.proofs = ##class(Shutter.Catalogue.SiteEntryProof).For(..EntryId)
        Set o.events = ##class(Shutter.Catalogue.SiteEntryEvent).For(..EntryId)
    }
    Quit o
}

/// Every entry, the active ones first in the matcher's order, then the rest, newest first.
ClassMethod List() As %DynamicArray
{
    Set out = []
    // The plans are counted once for the whole list, not twice for each entry: the page reads the list every 15 s.
    Do ..SentCounts(.all, .recent)
    // Defined even when no entry sent a case, so Describe reads these counts rather than counting again
    Set all = "", recent = ""
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Catalogue.SiteEntry ORDER BY CASE State WHEN 'active' THEN 0 WHEN 'suspended' THEN 1 WHEN 'draft' THEN 2 ELSE 3 END, Priority, ID")
    While rs.%Next() {
        Set e = ..%OpenId(rs.%Get("ID"))
        If $ISOBJECT(e) Do out.%Push(e.Describe(0, .all, .recent))
    }
    Quit out
}

/// The site's entries as a whole: the counts, the generation, who lifted the two-person rule if anyone did, and the
/// warnings the page and the Doctor show for as long as they hold.
ClassMethod Status() As %DynamicObject
{
    Set o = {}, warnings = [], suspended = [], review = [], active = 0, proposed = 0
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT EntryId, State, NeedsReview, ProposalAction, SuspendedBy, SuspendedAt, ReviewJSON FROM Shutter_Catalogue.SiteEntry ORDER BY ID")
    Set rsc = $$$OK
    Try {
        If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "SQLCODE " _ rs.%SQLCODE))
        While rs.%Next(.rsc) {
            Set id = rs.%Get("EntryId"), state = rs.%Get("State")
            If state = "active" Set active = active + 1
            If rs.%Get("ProposalAction") '= "" Set proposed = proposed + 1
            If state = "suspended" {
                Do suspended.%Push(id)
                Do warnings.%Push("Site entry " _ id _ " is suspended (by " _ rs.%Get("SuspendedBy") _ ", " _ rs.%Get("SuspendedAt") _ "): its protection is off until a second person approves resuming it")
            }
            If rs.%Get("NeedsReview") && ((state = "active") || (state = "suspended")) {
                Do review.%Push(id)
                Do warnings.%Push("Site entry " _ id _ " needs review: an upgrade or a change of the site profile touched it. It still applies")
            }
            // A fixture whose case is gone leaves only the vocabulary check for it (design 7): said where people read.
            If (state = "active") && (rs.%Get("ReviewJSON") [ "is no longer stored") Do warnings.%Push("Site entry " _ id _ ": the case of one or more of its fixtures is no longer stored, so an upgrade checks only its words and the frozen copy for them. Prove it on a stored case")
        }
        If $$$ISERR(rsc) || (rs.%SQLCODE < 0) $$$ThrowStatus($SELECT($$$ISERR(rsc): rsc, 1: $$$ERROR($$$GeneralError, "SQLCODE " _ rs.%SQLCODE)))
    } Catch ex {
        Do warnings.%Push("The site's own entries cannot all be read (" _ $EXTRACT(ex.DisplayString(), 1, 200) _ "): the matcher answers error until they can, or until an IRIS administrator sets the damaged one aside from the terminal (Shutter.Setup.SiteEntriesSetAside)")
    }
    // What the last recheck could not check, entry by entry (R13, R14).
    Set id = ""
    For {
        Set id = $ORDER(^Shutter.Catalogue.Site("unchecked", id), 1, row) Quit:id=""
        If $LISTGET(row, 1) = "active" {
            Do warnings.%Push("Site entry " _ id _ " could not be rechecked under release " _ $LISTGET(row, 4) _ " (" _ $LISTGET(row, 2) _ "): until it is, every case on the site is matched as error and goes to a person. Mend it, or an IRIS administrator sets it aside from the terminal: Write ##class(Shutter.Setup).SiteEntriesSetAside(""" _ id _ """, ""reason"")")
        } Else {
            Do warnings.%Push("Site entry " _ id _ " (" _ $LISTGET(row, 1) _ ") could not be rechecked under release " _ $LISTGET(row, 4) _ " (" _ $LISTGET(row, 2) _ "): it is not in force, and it needs review before anyone resumes it")
        }
    }
    Set one = ..OnePerson()
    If $ISOBJECT(one) Do warnings.%Push("The two-person rule for site entries is lifted (by " _ one.by _ ", " _ one.at _ "): one person may propose and approve their own entry")
    Do o.%Set("active", active, "number"), o.%Set("proposed", proposed, "number"), o.%Set("generation", ..Generation(), "number")
    Do o.%Set("limit", $PARAMETER("Shutter.Catalogue.SiteEntryVersion", "MAXACTIVE"), "number")
    Set o.suspended = suspended, o.needsReview = review
    If $ISOBJECT(one) { Set o.onePerson = one } Else { Do o.%Set("onePerson", "", "null") }
    Set o.warnings = warnings
    // What a downgrade costs, said where the person who plans one reads (docs/INSTALL.md).
    If active > 0 Set o.downgrade = active _ " site " _ $SELECT(active = 1: "entry", 1: "entries") _ " active: they stop applying below this release, and a case saved there loses its record of the entry that stopped it"
    Quit o
}

// ---- the two-person rule ----

/// Who lifted the two-person rule, as {by, at, reason}, or "" while it holds.
ClassMethod OnePerson() As %DynamicObject
{
    Set row = $GET(^Shutter.Catalogue.Site("onePerson"))
    If row = "" Quit ""
    Quit {"by": ($LISTGET(row, 1)), "at": ($LISTGET(row, 2)), "reason": ($LISTGET(row, 3))}
}

/// Lift or restore the two-person rule, recorded as an event. Called by Shutter.Setup.SiteEntriesOnePerson, which an
/// IRIS administrator runs from the terminal; no route and no SQL procedure reaches it.
/// The lift and its event are written together, or neither, under the entries' lock: an approval in flight reads the
/// rule once and holds the lock until it commits, so a restore waits for it and every later approval reads the rule restored.
ClassMethod SetOnePerson(on As %Boolean, who As %String, reason As %String, source As %String = "terminal") As %Status [ Internal ]
{
    If '..Lock() Quit $$$ERROR($$$GeneralError, "busy: the site entries are being changed; try again")
    Set sc = $$$OK
    Try {
        Set sc = ..WriteOnePerson(on, who, reason, source)
    } Catch ex {
        Set sc = ex.AsStatus()
    }
    Do ..Unlock()
    Quit sc
}

ClassMethod WriteOnePerson(on As %Boolean, who As %String, reason As %String, source As %String) As %Status [ Private ]
{
    Set level = $TLEVEL
    TSTART
    If on {
        Set sc = ##class(Shutter.Catalogue.SiteEntryEvent).Record("", "", "two_person_lifted", who, source, "The two-person rule for site entries is lifted: " _ reason)
        If $$$ISOK(sc) Set ^Shutter.Catalogue.Site("onePerson") = $LISTBUILD(who, ##class(Shutter.Util.Time).NowUTC(), reason)
    } Else {
        Set sc = ##class(Shutter.Catalogue.SiteEntryEvent).Record("", "", "two_person_restored", who, source, "The two-person rule for site entries holds again" _ $SELECT(reason '= "": ": " _ reason, 1: ""))
        If $$$ISOK(sc) Kill ^Shutter.Catalogue.Site("onePerson")
    }
    If $$$ISOK(sc) {
        TCOMMIT
    } Else {
        While $TLEVEL > level { TROLLBACK 1 }
    }
    Quit sc
}

// ---- changes ----

ClassMethod Lock() As %Boolean [ Private ]
{
    LOCK +^Shutter.Catalogue.Site("lock"):5
    Quit $TEST
}

ClassMethod Unlock() [ Private ]
{
    LOCK -^Shutter.Catalogue.Site("lock")
}

Method Touch() As %Status [ Private ]
{
    Set ..Revision = ..Revision + 1, ..UpdatedAt = ##class(Shutter.Util.Time).NowUTC()
    Quit ..%Save()
}

/// A body that starts from a stored case: the pattern is every condition the case showed (the reserved ones aside),
/// the scope its facts, and the case is the first fixture, expected to match. What the body itself gives stands.
ClassMethod FromCase(caseId As %String, body As %DynamicObject, Output problem As %String) As %DynamicObject
{
    Set problem = ""
    Set frozen = ##class(Shutter.Catalogue.SiteEntryProof).Freeze(caseId, "match", .problem)
    If '$ISOBJECT(frozen) Quit body
    Set out = ##class(%DynamicObject).%FromJSON(body.%ToJSON())
    Do out.%Remove("fromCase")
    Set vocabulary = ##class(Shutter.Catalogue.Vocabulary).Current()
    Set reserved = ##class(Shutter.Catalogue.Vocabulary).SiteList(vocabulary, "reserved_conditions")
    If 'out.%IsDefined("pattern") {
        Set pattern = {}, it = frozen.conditions.%GetIterator()
        While it.%GetNext(.name, .value) { If '##class(Shutter.Catalogue.Vocabulary).In(reserved, name) Do pattern.%Set(name, value) }
        Set out.pattern = pattern
    }
    If 'out.%IsDefined("scope") {
        Set scope = {}, it = frozen.scope.%GetIterator()
        While it.%GetNext(.name, .value) { If value '= "" Do scope.%Set(name, value) }
        Set out.scope = scope
    }
    If 'out.%IsDefined("fixtures") Set out.fixtures = [{"case": (caseId), "expect": "match"}]
    Quit out
}

/// Make a draft from a body (R1 to R5). Returns "" and the entry, or bad_request with the problems, or busy.
ClassMethod Create(body As %DynamicObject, actor As %String, source As %String, Output entry As Shutter.Catalogue.SiteEntry, Output problems As %DynamicArray, Output warnings As %DynamicArray) As %String
{
    Set entry = "", problems = [], warnings = []
    If $ISOBJECT(body) && body.%IsA("%Library.DynamicObject") && body.%IsDefined("fromCase") {
        Set body = ..FromCase(##class(Shutter.Util.Json).Str(body, "fromCase"), body, .problem)
        If problem '= "" Do problems.%Push({"rule": "R1", "field": "fromCase", "text": (problem)}) Quit "bad_request"
    }
    Do ##class(Shutter.Catalogue.SiteEntryVersion).Normalise(body, "", .content, .problems, .warnings)
    If problems.%Size() > 0 Quit "bad_request"
    If '..Lock() Quit "busy"
    Set code = ""
    Try {
        TSTART
        Set now = ##class(Shutter.Util.Time).NowUTC()
        Set entry = ..%New()
        Set entry.EntryId = "L" _ $INCREMENT(^Shutter.Catalogue.Site("next"))
        Set entry.State = "draft", entry.DraftVersion = 1, entry.CreatedBy = $EXTRACT(actor, 1, 160), entry.CreatedAt = now, entry.UpdatedAt = now
        Set content.id = entry.EntryId
        $$$ThrowOnError(entry.%Save())
        $$$ThrowOnError(..WriteDraft(entry.EntryId, 1, content, actor))
        $$$ThrowOnError(##class(Shutter.Catalogue.SiteEntryEvent).Record(entry.EntryId, 1, "created", actor, source, "Draft made: " _ ##class(Shutter.Util.Json).Str(content, "title")))
        TCOMMIT
    } Catch ex {
        If $TLEVEL > 0 TROLLBACK
        Set code = "failed", entry = ""
        Do problems.%Push({"rule": "", "field": "", "text": (ex.DisplayString())})
    }
    Do ..Unlock()
    Quit code
}

/// The draft's row written: a new one, or the open draft rewritten. An approved version is never written again.
ClassMethod WriteDraft(entryId As %String, version As %Integer, content As %DynamicObject, actor As %String) As %Status [ Private ]
{
    Set v = ##class(Shutter.Catalogue.SiteEntryVersion).Find(entryId, version)
    If '$ISOBJECT(v) Set v = ##class(Shutter.Catalogue.SiteEntryVersion).%New(), v.EntryId = entryId, v.Version = version
    If v.Status = "approved" Quit $$$ERROR($$$GeneralError, "Version " _ version _ " of " _ entryId _ " is approved and cannot be changed")
    Set v.Status = "draft"
    Set v.Json = ##class(Shutter.Util.Digest).Canonical(content), v.Digest = ##class(Shutter.Catalogue.SiteEntryVersion).DigestOf(content)
    Set v.WrittenBy = $EXTRACT(actor, 1, 160), v.WrittenAt = ##class(Shutter.Util.Time).NowUTC()
    Quit v.%Save()
}

/// Change the draft, or begin one beside the active version. expectedVersion is the revision the caller read, and is
/// required (stale_version when it is missing or not the entry's). The state, an open proposal and the revision are
/// read again under the lock, so a change racing a proposal never rewrites the version that was frozen.
ClassMethod Change(id As %String, body As %DynamicObject, expectedVersion As %String, actor As %String, source As %String, Output entry As Shutter.Catalogue.SiteEntry, Output problems As %DynamicArray, Output warnings As %DynamicArray, Output detail As %String) As %String
{
    Set problems = [], warnings = [], detail = ""
    Set entry = ..ById(id)
    If '$ISOBJECT(entry) Quit "not_found"
    Set code = ..Changeable(entry, expectedVersion, .detail)
    If code '= "" Quit code
    Do ##class(Shutter.Catalogue.SiteEntryVersion).Normalise(body, id, .content, .problems, .warnings)
    If problems.%Size() > 0 Quit "bad_request"
    If '..Lock() Quit "busy"
    Set code = ""
    Try {
        TSTART
        // The stored row, read again from the disk: the copy read before the lock is never the one checked or saved.
        Set entry = ..Fresh(id)
        Set code = $SELECT('$ISOBJECT(entry): "not_found", 1: ..Changeable(entry, expectedVersion, .detail))
        If code = "" {
            If entry.DraftVersion = 0 Set entry.DraftVersion = ..NextVersion(id)
            $$$ThrowOnError(..WriteDraft(id, entry.DraftVersion, content, actor))
            $$$ThrowOnError(entry.Touch())
            $$$ThrowOnError(##class(Shutter.Catalogue.SiteEntryEvent).Record(id, entry.DraftVersion, "edited", actor, source, "Draft version " _ entry.DraftVersion _ " changed"))
        }
        TCOMMIT
    } Catch ex {
        If $TLEVEL > 0 TROLLBACK
        Set code = "failed", detail = ex.DisplayString()
        // The copy in memory is the stored row again, as the rollback left it.
        If $ISOBJECT($GET(entry)) {
            Try { Do entry.%Reload() } Catch reload { }
        }
    }
    Do ..Unlock()
    Quit code
}

/// Whether the entry's draft may be changed now by a caller who read <var>expectedVersion</var>: "" when it may, else
/// the code, with the words (or the revision, for stale_version) in <var>detail</var>.
ClassMethod Changeable(entry As Shutter.Catalogue.SiteEntry, expectedVersion As %String, Output detail As %String) As %String [ Private ]
{
    Set detail = ""
    If entry.State = "retired" Set detail = entry.EntryId _ " is retired: its history is kept and it is not changed again" Quit "wrong_state"
    If entry.ProposalAction = "activate" Set detail = "Version " _ entry.ProposalVersion _ " of " _ entry.EntryId _ " waits for approval and is frozen until it is approved or rejected" Quit "wrong_state"
    If ($ZSTRIP(expectedVersion, "<>W") = "") || (+expectedVersion '= +entry.Revision) Set detail = entry.Revision Quit "stale_version"
    Quit ""
}

/// The number the next version takes: one more than the highest the entry has had.
ClassMethod NextVersion(id As %String) As %Integer [ Private ]
{
    Set n = 0
    &sql(SELECT MAX(Version) INTO :n FROM Shutter_Catalogue.SiteEntryVersion WHERE EntryId = :id)
    Quit +n + 1
}

/// The version an action is about and why the action can't be taken now ("" when it can): activate is about the open
/// draft, retire and resume about the active version.
Method VersionFor(action As %String, Output why As %String) As Shutter.Catalogue.SiteEntryVersion
{
    Set why = ""
    If action = "activate" {
        If ..State = "retired" Set why = ..EntryId _ " is retired" Quit ""
        If ..DraftVersion = 0 Set why = ..EntryId _ " has no draft to activate" Quit ""
        Quit ##class(Shutter.Catalogue.SiteEntryVersion).Find(..EntryId, ..DraftVersion)
    }
    If action = "retire" {
        If (..State '= "active") && (..State '= "suspended") Set why = ..EntryId _ " is " _ ..State _ ": only an active or suspended entry is retired" Quit ""
        Quit ##class(Shutter.Catalogue.SiteEntryVersion).Find(..EntryId, ..ActiveVersion)
    }
    If action = "resume" {
        If ..State '= "suspended" Set why = ..EntryId _ " is " _ ..State _ ": only a suspended entry is resumed" Quit ""
        Quit ##class(Shutter.Catalogue.SiteEntryVersion).Find(..EntryId, ..ActiveVersion)
    }
    Set why = "The action is activate, retire or resume"
    Quit ""
}

/// Run a proof for an action (activate when none is named and a draft is open) and keep it.
ClassMethod Prove(id As %String, action As %String, actor As %String, source As %String, Output result As %DynamicObject, Output detail As %String) As %String
{
    Set result = "", detail = ""
    Set entry = ..ById(id)
    If '$ISOBJECT(entry) Quit "not_found"
    If action = "" Set action = "activate"
    Set v = entry.VersionFor(action, .detail)
    If '$ISOBJECT(v) Quit $SELECT(detail [ "The action is": "bad_request", 1: "wrong_state")
    Set content = v.Content()
    If '$ISOBJECT(content) Set detail = "Version " _ v.Version _ " of " _ id _ " cannot be read" Quit "wrong_state"
    // A retirement or a resumption is proved on the entry as it is matched now, widened by a recheck or not.
    Set held = content
    If action '= "activate" Set held = entry.InForce(content, .detail)
    If '$ISOBJECT(held) Quit "wrong_state"
    // The proof and its event together, or neither: no proof a proposal could stand on is kept without its line in the
    // entry's history.
    Set level = $TLEVEL, code = ""
    Try {
        TSTART
        Set result = ##class(Shutter.Catalogue.SiteEntryProof).Run(id, v.Version, content, action, actor, "api", 1, .proof, 1, held.%Get("pattern"), held.%Get("scope"))
        $$$ThrowOnError(##class(Shutter.Catalogue.SiteEntryEvent).Record(id, v.Version, "proved", actor, source, "Proof for " _ action _ ": " _ $SELECT(result.passed: "passed", 1: "did not pass"), $SELECT($ISOBJECT(proof): "proof:" _ proof.%Id(), 1: "")))
        TCOMMIT
    } Catch ex {
        While $TLEVEL > level { TROLLBACK 1 }
        Set code = "failed", detail = "The proof could not be kept with its event: " _ ex.DisplayString(), result = ""
    }
    Quit code
}

/// Propose an action: the version and its digest are frozen for a second person, with a passing proof of that digest
/// made under the catalogue, profile, gate policy and release in force (409 no_proof otherwise). <var>version</var> and
/// <var>digest</var> are the ones the proposer read: when they are passed (the route always passes them), either one
/// missing or not the version the action is about is digest_mismatch, so nobody proposes a draft rewritten since they
/// read it. A terminal caller that names no version leaves them out. <var>read</var> is the body's resumeChangesRead: a
/// resumption waits until it names every receiver whose kind changed since the suspension (ResumeRead), and
/// <var>extra</var> then carries those changes.
ClassMethod Propose(id As %String, action As %String, actor As %String, source As %String, Output entry As Shutter.Catalogue.SiteEntry, Output detail As %String, version As %String, digest As %String, read As %DynamicArray = "", Output extra As %DynamicObject) As %String
{
    Set detail = "", extra = {}
    If '..Lock() Quit "busy"
    Set code = "", holding = 0, readWords = ""
    Try {
        Set entry = ..Fresh(id)
        If '$ISOBJECT(entry) Set code = "not_found" Quit
        If entry.ProposalAction '= "" Set code = "wrong_state", detail = "A proposal to " _ entry.ProposalAction _ " " _ id _ " already waits for approval" Quit
        Set v = entry.VersionFor(action, .detail)
        If '$ISOBJECT(v) Set code = $SELECT(detail [ "The action is": "bad_request", 1: "wrong_state") Quit
        If $DATA(version) || $DATA(digest) {
            If ($ZSTRIP($GET(version), "<>W") = "") || (+$GET(version) '= +v.Version) || ($GET(digest) '= v.Digest) Set code = "digest_mismatch", detail = "To " _ action _ " " _ id _ " is about version " _ v.Version _ " with digest " _ v.Digest _ ": the version and digest sent are not those. Someone changed the entry: read it again" Quit
        }
        Set content = v.Content()
        If '$ISOBJECT(content) Set code = "wrong_state", detail = "Version " _ v.Version _ " of " _ id _ " cannot be read" Quit
        If action '= "retire" {
            // A resumption is checked as the entry is matched now: a condition a recheck dropped is not read again.
            Set held = $SELECT(action = "resume": entry.InForce(content, .detail), 1: content)
            If '$ISOBJECT(held) Set code = "wrong_state" Quit
            Set detail = ..StillValid(held, id)
            If detail '= "" Set code = "bad_request" Quit
        }
        If (action = "activate") && (entry.State '= "active") && ((..ActiveCount(id, .failed) >= $PARAMETER("Shutter.Catalogue.SiteEntryVersion", "MAXACTIVE")) || failed) Set code = "too_many", detail = $SELECT(failed: "The active site entries cannot be counted", 1: "The site has its " _ $PARAMETER("Shutter.Catalogue.SiteEntryVersion", "MAXACTIVE") _ " active site entries already") Quit
        Set proof = ##class(Shutter.Catalogue.SiteEntryProof).Latest(id, v.Digest, action)
        If '$ISOBJECT(proof) Set code = "no_proof", detail = "No proof of this version's digest for " _ action _ ": run the proof first" Quit
        If 'proof.Passed Set code = "no_proof", detail = "The latest proof of this digest did not pass" Quit
        If 'proof.Current() Set code = "no_proof", detail = "The proof is stale: the catalogue, the site profile, the gate's policy or the release changed since it ran. Run it again" Quit
        // The proposal and its event together, or neither.
        TSTART
        If action = "resume" {
            Set code = ..ResumeRead(entry, read, .holding, .readWords, .detail, extra)
            If code '= "" TROLLBACK 1 Quit
        }
        Set entry.ProposalAction = action, entry.ProposalVersion = v.Version, entry.ProposalDigest = v.Digest
        Set entry.ProposalBy = $EXTRACT(actor, 1, 160), entry.ProposalAt = ##class(Shutter.Util.Time).NowUTC(), entry.ProposalProofId = proof.%Id()
        $$$ThrowOnError(entry.Touch())
        $$$ThrowOnError(##class(Shutter.Catalogue.SiteEntryEvent).Record(id, v.Version, "proposed", actor, source, "Proposed: " _ action _ " version " _ v.Version _ readWords, v.Digest))
        TCOMMIT
    } Catch ex {
        If $TLEVEL > 0 TROLLBACK
        Set code = "failed", detail = ex.DisplayString()
        // The copy in memory is the stored row again, as the rollback left it.
        If $ISOBJECT($GET(entry)) {
            Try { Do entry.%Reload() } Catch reload { }
        }
    }
    If holding LOCK -^Shutter.SiteProfile#"S"
    Do ..Unlock()
    Quit code
}

/// Whether a content still passes the rules now (the site profile or the vocabulary may have changed since it was
/// written): "" or the first problem.
ClassMethod StillValid(content As %DynamicObject, id As %String) As %String [ Private ]
{
    Set body = ##class(%DynamicObject).%FromJSON(content.%ToJSON())
    // The fixtures were frozen when the draft was written; they are not read again here.
    Do body.%Remove("fixtures")
    Do ##class(Shutter.Catalogue.SiteEntryVersion).Normalise(body, id, .again, .problems, .warnings, 0)
    If problems.%Size() = 0 Quit ""
    Quit problems.%Get(0).text
}

/// Whether one of the active entries' patterns in force (the version's own, or the widened one a recheck left) names a
/// condition. An active entry that cannot be read answers 1, so a caller that keeps something from a model while an
/// entry reads a condition errs on the side of a person. Read straight from the rows: no recheck is run for it.
ClassMethod ActiveReads(condition As %String) As %Boolean
{
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Catalogue.SiteEntry WHERE State = 'active'")
    If rs.%SQLCODE < 0 Quit 1
    Set reads = 0
    Try {
        While rs.%Next() {
            Set e = ..%OpenId(rs.%Get("ID"))
            If '$ISOBJECT(e) Set reads = 1 Quit
            If e.EffectiveJSON '= "" {
                Set pattern = ##class(Shutter.Util.Json).Parse(e.EffectiveJSON, .sc)
            } Else {
                Set v = ##class(Shutter.Catalogue.SiteEntryVersion).Find(e.EntryId, e.ActiveVersion)
                Set content = $SELECT($ISOBJECT(v): v.Content(), 1: "")
                Set pattern = $SELECT($ISOBJECT(content): content.%Get("pattern"), 1: "")
            }
            If '$ISOBJECT(pattern) || pattern.%IsDefined(condition) Set reads = 1 Quit
        }
    } Catch ex {
        Set reads = 1
    }
    Quit reads
}

/// What a save of the site profile does to the site's own active entries that read a receiver's kind (CONTRACTS 6.8, R19,
/// v1.71). A receiver's kind is read as the matcher reads it (SiteProfile.CategoryOf: current_state when its entry names
/// none or the profile has no entry of that name), in <var>before</var> (the profile in force) and in <var>after</var> (the
/// one sent). For each receiver whose kind differs, each active entry whose pattern in force (the version's own, or the
/// widened one a recheck left) names receiver_category, and whose scope in force admits the receiver when it lists
/// receivers, is listed when the receiver's kind is among the pattern's values before and not after (leaves) or after and
/// not before (enters). An entry one of whose matching fixtures is a stored case of a receiver this save changes, and read
/// its kind otherwise when it was frozen than the profile sent gives it, is widened by the recheck after the save (R14:
/// receiver_category is dropped, so it then stops its cases whatever the receiver's kind, and is flagged): it is listed
/// as widens, once for each such receiver with the first such case, in place of its leaves and enters. An active entry
/// whose row, version or pattern cannot be read is listed once as unread while any kind changes, since it may read the
/// kind. Each item is {entry, title, receiver, from, to, change}, and a widens item also has case; in the entries' order,
/// then the order of the receivers in the profile sent, then those only the profile in force names. Read from the rows
/// and the fixtures' stored cases as the recheck reads them (SiteEntryProof.Replay): no recheck is run for it.
ClassMethod KindChanges(before As %DynamicObject, after As %DynamicObject) As %DynamicArray
{
    Set out = [], json = "Shutter.Util.Json"
    // The receivers whose kind the save changes, in order
    Set n = 0, count = ..ReceiverKinds(before, after, .kinds)
    For i = 1:1:count {
        Continue:($LIST(kinds(i), 2) = $LIST(kinds(i), 3))
        Set n = n + 1, changed(n) = kinds(i), index($LIST(kinds(i), 1)) = n
    }
    If n = 0 Quit out
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, EntryId FROM Shutter_Catalogue.SiteEntry WHERE State = 'active' ORDER BY ID")
    If rs.%SQLCODE < 0 Do out.%Push({"entry": "", "title": "", "receiver": "", "from": "", "to": "", "change": "unread"}) Quit out
    Try {
        While rs.%Next() {
            Set id = rs.%Get("EntryId"), held = "", problem = "", content = ""
            Set e = ..%OpenId(rs.%Get("ID"))
            If $ISOBJECT(e) {
                Set v = ##class(Shutter.Catalogue.SiteEntryVersion).Find(e.EntryId, e.ActiveVersion)
                Set content = $SELECT($ISOBJECT(v): v.Content(), 1: "")
                If $ISOBJECT(content) Set held = e.InForce(content, .problem)
            }
            Set pattern = $SELECT($ISOBJECT(held): held.%Get("pattern"), 1: "")
            If '$ISOBJECT(pattern) || 'pattern.%IsA("%Library.DynamicObject") {
                Do out.%Push({"entry": (id), "title": "", "receiver": "", "from": "", "to": "", "change": "unread"})
                Continue
            }
            Continue:'pattern.%IsDefined("receiver_category")
            // The entry's own matching fixtures, as the recheck after the save reads them (R14): a stored case of a receiver
            // this save changes, whose frozen kind is not the one the profile sent gives it, has receiver_category dropped.
            Kill wide
            Set fixtures = content.%Get("fixtures")
            If $ISOBJECT(fixtures) && fixtures.%IsA("%Library.DynamicArray") {
                Set fi = fixtures.%GetIterator()
                While fi.%GetNext(, .f) {
                    Continue:'$ISOBJECT(f)
                    Continue:'f.%IsA("%Library.DynamicObject")
                    Continue:($CLASSMETHOD(json, "Str", f, "expect") '= "match")
                    Set frozen = f.%Get("conditions")
                    Continue:'$ISOBJECT(frozen)
                    Set now = ##class(Shutter.Catalogue.SiteEntryProof).Replay(f, .source, .why)
                    Continue:(source '= "evidence")
                    Set name = $CLASSMETHOD(json, "Str", now.scope, "receiver")
                    Continue:(name = "")
                    Set i = $GET(index(name))
                    Continue:(i = "")
                    Continue:$DATA(wide(i))
                    If $CLASSMETHOD(json, "Str", frozen, "receiver_category") '= $LIST(changed(i), 3) Set wide(i) = $CLASSMETHOD(json, "Str", f, "case")
                }
            }
            If $DATA(wide) {
                For i = 1:1:n {
                    Continue:'$DATA(wide(i))
                    Do out.%Push({"entry": (id), "title": ($CLASSMETHOD(json, "Str", held, "title")), "receiver": ($LIST(changed(i), 1)), "from": ($LIST(changed(i), 2)), "to": ($LIST(changed(i), 3)), "change": "widens", "case": (wide(i))})
                }
                Continue
            }
            For i = 1:1:n {
                Set name = $LIST(changed(i), 1), from = $LIST(changed(i), 2), to = $LIST(changed(i), 3)
                Set change = ..KindEffect(held, name, from, to)
                Continue:(change = "none")
                Do out.%Push({"entry": (id), "title": ($CLASSMETHOD(json, "Str", held, "title")), "receiver": (name), "from": (from), "to": (to), "change": (change)})
            }
        }
    } Catch ex {
        Do out.%Push({"entry": "", "title": "", "receiver": "", "from": "", "to": "", "change": "unread"})
    }
    Quit out
}

/// Every receiver either of two profiles names, with its kind in each as the matcher reads it (SiteProfile.CategoryOf):
/// kinds(n) = $LISTBUILD(name, kind before, kind after, named before, named after), in the order of <var>after</var>, then
/// those only <var>before</var> names. Returns how many there are. KindChanges and ResumeChanges both read this.
ClassMethod ReceiverKinds(before As %DynamicObject, after As %DynamicObject, Output kinds) As %Integer [ Private ]
{
    Kill kinds
    Set n = 0, sp = "Shutter.Store.SiteProfile"
    For which = 1, 2 {
        Set p = $SELECT(which = 1: after, 1: before)
        Set list = $SELECT($ISOBJECT(p): p.%Get("receivers"), 1: "")
        Continue:'$ISOBJECT(list)
        Continue:'list.%IsA("%Library.DynamicArray")
        Set iter = list.%GetIterator()
        While iter.%GetNext(, .r) {
            Continue:'$ISOBJECT(r)
            Continue:'r.%IsA("%Library.DynamicObject")
            Set name = ##class(Shutter.Util.Json).Str(r, "name")
            Continue:(name = "")
            If '$DATA(at(name)) Set n = n + 1, at(name) = n, kinds(n) = $LISTBUILD(name, $CLASSMETHOD(sp, "CategoryOf", before, name), $CLASSMETHOD(sp, "CategoryOf", after, name), 0, 0)
            Set $LIST(kinds(at(name)), $SELECT(which = 1: 5, 1: 4)) = 1
        }
    }
    Quit n
}

/// What a receiver's change of kind does to an entry matched as <var>held</var> (InForce): leaves when the receiver's
/// cases were in its pattern and are not now, enters for the other way round, and none when its pattern reads no kind or
/// reads both the same way, or its scope names receivers and not this one. KindChanges and ResumeChanges both ask this.
ClassMethod KindEffect(held As %DynamicObject, receiver As %String, from As %String, to As %String) As %String [ Private ]
{
    Set pattern = held.%Get("pattern"), scope = held.%Get("scope")
    If 'pattern.%IsDefined("receiver_category") Quit "none"
    If $ISOBJECT(scope) && scope.%IsA("%Library.DynamicObject") && scope.%IsDefined("receiver") && '..Among(scope.%Get("receiver"), receiver) Quit "none"
    Set was = ..Among(pattern.%Get("receiver_category"), from), now = ..Among(pattern.%Get("receiver_category"), to)
    Quit $SELECT(was = now: "none", was: "leaves", 1: "enters")
}

/// Whether a pattern's or a scope's value (a list of values, or one) holds this one, compared as the matcher compares.
ClassMethod Among(allowed, value As %String) As %Boolean [ Private ]
{
    If '$ISOBJECT(allowed) Quit ("" _ allowed) = value
    If 'allowed.%IsA("%Library.DynamicArray") Quit 0
    Set iter = allowed.%GetIterator()
    While iter.%GetNext(, .v) { If ("" _ v) = value Return 1 }
    Quit 0
}

/// A line of KindChanges in words, for the refusal and the Doctor: what the save does to that entry.
ClassMethod KindChangeWords(item As %DynamicObject) As %String
{
    Set json = "Shutter.Util.Json"
    Set id = $CLASSMETHOD(json, "Str", item, "entry"), title = $CLASSMETHOD(json, "Str", item, "title")
    Set change = $CLASSMETHOD(json, "Str", item, "change")
    Set who = $SELECT(id = "": "an active site entry", title = "": id, 1: id _ " (" _ title _ ")")
    If change = "unread" Quit who _ " cannot be read, so it may read the kind"
    Set kinds = " (" _ $CLASSMETHOD(json, "Str", item, "from") _ " to " _ $CLASSMETHOD(json, "Str", item, "to") _ ")"
    Set receiver = $CLASSMETHOD(json, "Str", item, "receiver")
    If change = "widens" Quit receiver _ kinds _ " is the receiver of case " _ $CLASSMETHOD(json, "Str", item, "case") _ ", a matching fixture of " _ who _ ": the recheck after the save drops receiver_category from that entry, which then stops its cases whatever the receiver's kind and is flagged for review"
    If change = "leaves" Quit receiver _ kinds _ " leaves the pattern of " _ who _ ", which then no longer stops its cases"
    Quit receiver _ kinds _ " comes into the pattern of " _ who _ ", which then stops its cases too"
}

/// Why a save is refused under R19, or "": an entry KindChanges lists that <var>read</var> (the body's kindChangesRead, the
/// ids of the entries the person read the changes of) does not name. An entry listed as unread with no id is never
/// acknowledged: the save waits until the entries can be read.
ClassMethod KindChangeRefusal(changes As %DynamicArray, read As %DynamicArray) As %String
{
    Set words = "", json = "Shutter.Util.Json"
    Set iter = changes.%GetIterator()
    While iter.%GetNext(, .item) {
        Set id = $CLASSMETHOD(json, "Str", item, "entry")
        Continue:((id '= "") && ..Among(read, id))
        Set words = words _ $SELECT(words = "": "", 1: "; ") _ ..KindChangeWords(item)
    }
    If words = "" Quit ""
    Quit "This save changes a receiver's kind that one of the site's own active entries reads (receiver_category): " _ words _ ". Send kindChangesRead with the id of each entry once a person has read what the save does to it (CONTRACTS 6.8, R19)"
}

/// What changed at the site's receivers since a suspended entry stopped applying (CONTRACTS 21.11), which nobody was
/// asked to read at the time: KindChanges is about active entries only. Each receiver whose kind now is another than in
/// the profile in force then, or that only one of the two profiles names, is {receiver, from, to, change}: from is empty
/// for one added since and to for one removed, and change is what it does to the entry as it is matched now (KindEffect,
/// which reads a receiver the profile doesn't name as the matcher does, current_state). A kind changed and changed back
/// is no change. The profile in force then is the newest version stored before the entry stopped applying (StoppedAt);
/// one stored in the same second counts as made since, so that a change is read twice rather than missed.
///
/// <var>known</var> is 0 when none of this can be told: there is no such version, or it or the entry's own pattern can't
/// be read. The answer is then one item with an empty receiver, which a person acknowledges by an empty name.
ClassMethod ResumeChanges(entry As Shutter.Catalogue.SiteEntry, Output known As %Boolean) As %DynamicArray
{
    Set known = 0, out = []
    Try {
        Set at = entry.StoppedAt(), text = ""
        If at '= "" {
            &sql(SELECT TOP 1 Json INTO :text FROM Shutter_Store.SiteProfileVersion WHERE UpdatedAt < :at ORDER BY Version DESC)
            If SQLCODE '= 0 Set text = ""
        }
        Set before = $SELECT(text = "": "", 1: ##class(Shutter.Util.Json).Parse(text, .sc))
        Set v = ##class(Shutter.Catalogue.SiteEntryVersion).Find(entry.EntryId, entry.ActiveVersion)
        Set content = $SELECT($ISOBJECT(v): v.Content(), 1: ""), held = $SELECT($ISOBJECT(content): entry.InForce(content, .problem), 1: "")
        Set pattern = $SELECT($ISOBJECT(held): held.%Get("pattern"), 1: "")
        If $ISOBJECT(before) && before.%IsA("%Library.DynamicObject") && $ISOBJECT(pattern) && pattern.%IsA("%Library.DynamicObject") {
            Set count = ..ReceiverKinds(before, ##class(Shutter.Store.SiteProfile).Current(), .kinds)
            For i = 1:1:count {
                Set $LISTBUILD(name, from, to, was, is) = kinds(i)
                Continue:((from = to) && (was = is))
                Do out.%Push({"receiver": (name), "from": ($SELECT(was: from, 1: "")), "to": ($SELECT(is: to, 1: "")), "change": (..KindEffect(held, name, from, to))})
            }
            Set known = 1
        }
    } Catch ex {
        Set known = 0
    }
    If 'known Set out = [{"receiver": "", "from": "", "to": "", "change": "none"}]
    Quit out
}

/// When a suspended entry stopped applying: the first suspension or setting aside in its history since it last began to
/// apply, or SuspendedAt where that is earlier or the history has none. SuspendedAt alone would lose what changed before
/// an administrator set aside an entry already suspended, and a damaged row written again has no other time than that.
Method StoppedAt() As %String [ Private ]
{
    Set id = ..EntryId, at = ..SuspendedAt, first = ""
    &sql(SELECT TOP 1 "At" INTO :first FROM Shutter_Catalogue.SiteEntryEvent WHERE EntryId = :id AND Kind IN ('suspended', 'set_aside') AND ID > (SELECT NVL(MAX(ID), 0) FROM Shutter_Catalogue.SiteEntryEvent WHERE EntryId = :id AND Kind IN ('activated', 'resumed')) ORDER BY ID)
    If (SQLCODE = 0) && (first '= "") && ((at = "") || (at ] first)) Quit first
    Quit at
}

/// Whether the person deciding to resume an entry has read what changed since it stopped applying: "" when nothing did or
/// <var>read</var> (the body's resumeChangesRead) names every receiver of ResumeChanges, by its exact name, with what
/// they read in <var>words</var> for the entry's history; else resume_change_unread, with every change in
/// <var>extra</var>.resumeChanges; or busy. Only a list counts, and in it only strings, so neither a field left out nor a
/// null is ever taken for the empty name that acknowledges what can't be told. Asked inside the transaction that moves
/// the entry. The profile is read under its own lock, shared, which the caller lets go after its commit when
/// <var>holding</var> is 1: no save lands between what the person was asked about and the entry applying again.
ClassMethod ResumeRead(entry As Shutter.Catalogue.SiteEntry, read As %DynamicArray, Output holding As %Boolean, Output words As %String, Output detail As %String, extra As %DynamicObject) As %String [ Private ]
{
    Set holding = 0, words = "", detail = ""
    LOCK +^Shutter.SiteProfile#"S":5
    If '$TEST Set detail = "The site profile is being written by someone else; try again" Quit "busy"
    Set holding = 1, changes = ..ResumeChanges(entry, .known)
    If changes.%Size() = 0 Quit ""
    Set unread = [], iter = changes.%GetIterator()
    While iter.%GetNext(, .item) { If '..Named(read, item.receiver) Do unread.%Push(item) }
    If unread.%Size() = 0 Set words = $SELECT(known: ". Read what changed since the suspension: ", 1: ". Read that what changed since the suspension can't be told: ") _ ..ResumeWords(changes) Quit ""
    Set extra.resumeChanges = changes
    Set detail = $SELECT(known: "The site profile changed since " _ entry.EntryId _ " was suspended, and a person has not read: " _ ..ResumeWords(unread) _ ". Send resumeChangesRead with the name of each receiver", 1: "What changed at the site's receivers since " _ entry.EntryId _ " was suspended can't be told: " _ ..ResumeWords(unread) _ ". Send resumeChangesRead with an empty name") _ " once a person has read this (CONTRACTS 21.11)"
    Quit "resume_change_unread"
}

/// Whether a body's resumeChangesRead names this receiver, letter for letter.
ClassMethod Named(read, receiver As %String) As %Boolean [ Private ]
{
    If '$ISOBJECT(read) Quit 0
    If 'read.%IsA("%Library.DynamicArray") Quit 0
    Set iter = read.%GetIterator()
    While iter.%GetNext(, .name, .type) { If (type = "string") && (name = receiver) Return 1 }
    Quit 0
}

/// The changes of ResumeChanges in words, for the refusal and the entry's history: as many as <var>LISTWORDS</var>
/// characters hold, then how many more there are.
ClassMethod ResumeWords(changes As %DynamicArray) As %String [ Private ]
{
    Set out = "", iter = changes.%GetIterator(), left = changes.%Size()
    While iter.%GetNext(, .item) {
        If item.receiver = "" Return "the site profile in force then can't be found or read"
        Set kinds = $SELECT(item.from = "": "added, " _ item.to, item.to = "": "removed, was " _ item.from, 1: item.from _ " to " _ item.to)
        Set one = item.receiver _ " (" _ kinds _ ") " _ $CASE(item.change, "leaves": "leaves the entry's pattern", "enters": "comes into the entry's pattern", : "changes nothing for the entry")
        If ($LENGTH(out) + $LENGTH(one)) > ..#LISTWORDS Return out _ $SELECT(out = "": "", 1: " and ") _ left _ $SELECT(out = "": " receivers", 1: " more")
        Set out = out _ $SELECT(out = "": "", 1: "; ") _ one, left = left - 1
    }
    Quit out
}

/// The proof an approval of the open proposal stands on, or "": the proposal's own while it passed and is current, else
/// the newest one a person ran of the same digest and action since, when that one passed and is current (the author
/// proved again after the catalogue, the profile, the gate's policy or the release changed). Decide reruns this proof;
/// Describe names it (proposal.standsOn) so the approver reads the proof the approval will stand on.
Method StandsOn() As Shutter.Catalogue.SiteEntryProof
{
    If ..ProposalAction = "" Quit ""
    Set proof = ##class(Shutter.Catalogue.SiteEntryProof).%OpenId(..ProposalProofId)
    If $ISOBJECT(proof) && proof.Passed && proof.Current() Quit proof
    Set proof = ##class(Shutter.Catalogue.SiteEntryProof).Latest(..EntryId, ..ProposalDigest, ..ProposalAction)
    If $ISOBJECT(proof) && proof.Passed && proof.Current() Quit proof
    Quit ""
}

/// A version's content as the matcher holds the entry to it now: a copy with the pattern and the scope in force, which
/// leave out what a recheck dropped (EffectiveJSON, EffectiveScopeJSON, R14). A retirement and a resumption are about the
/// entry in force, so their proofs and checks read this, not the narrower version as written. "" with <var>problem</var>
/// when a widened pattern or scope cannot be read.
Method InForce(content As %DynamicObject, Output problem As %String) As %DynamicObject
{
    Set problem = ""
    Set held = ##class(%DynamicObject).%FromJSON(content.%ToJSON())
    If ..EffectiveJSON '= "" {
        Set pattern = ##class(Shutter.Util.Json).Parse(..EffectiveJSON, .sc)
        If '$ISOBJECT(pattern) || 'pattern.%IsA("%Library.DynamicObject") Set problem = "The widened pattern of " _ ..EntryId _ " cannot be read" Quit ""
        Set held.pattern = pattern
    }
    If ..EffectiveScopeJSON '= "" {
        Set scope = ##class(Shutter.Util.Json).Parse(..EffectiveScopeJSON, .sc)
        If '$ISOBJECT(scope) || 'scope.%IsA("%Library.DynamicObject") Set problem = "The widened scope of " _ ..EntryId _ " cannot be read" Quit ""
        Set held.scope = scope
    }
    Quit held
}

/// A second person's decision on the open proposal (R6 to R8). The body is {action, version, digest, decision, reason,
/// safetyReference?}: the action, version and digest are the ones the approver read. On approve the proof is run again
/// (P1 and P2) and must answer as the proposal's did; then the change is made, the generation raised and the events
/// written, all or nothing. <var>extra</var> carries waitingPlans, the open cases whose plan was made under the old
/// catalogue version (none of them completes under it), and the new catalogueVersion. An approval of a resumption also
/// waits until the body's resumeChangesRead names every receiver whose kind changed since the suspension (ResumeRead,
/// CONTRACTS 21.11), read anew for this person: what the proposer read is not carried over.
ClassMethod Decide(id As %String, body As %DynamicObject, actor As %String, source As %String, Output entry As Shutter.Catalogue.SiteEntry, Output detail As %String, Output extra As %DynamicObject) As %String
{
    Set json = "Shutter.Util.Json", detail = "", extra = {}
    Set decision = $CLASSMETHOD(json, "Str", body, "decision"), reason = $ZSTRIP(##class(Shutter.Util.ModelView).Clean($CLASSMETHOD(json, "Str", body, "reason")), "<>W")
    If (decision '= "approve") && (decision '= "reject") Set detail = "decision is approve or reject" Quit "bad_request"
    If reason = "" Set detail = "A reason is required" Quit "bad_request"
    If '..Lock() Quit "busy"
    Set code = "", holding = 0, readWords = ""
    Try {
        Set entry = ..Fresh(id)
        If '$ISOBJECT(entry) Set code = "not_found" Quit
        If entry.ProposalAction = "" Set code = "wrong_state", detail = "No proposal waits for approval on " _ id Quit
        Set action = entry.ProposalAction
        If ($CLASSMETHOD(json, "Str", body, "action") '= action) || (+$CLASSMETHOD(json, "Str", body, "version") '= +entry.ProposalVersion) || ($CLASSMETHOD(json, "Str", body, "digest") '= entry.ProposalDigest) {
            Set code = "digest_mismatch", detail = "The proposal is to " _ action _ " version " _ entry.ProposalVersion _ " with digest " _ entry.ProposalDigest _ ": the action, version and digest sent are not all those"
            Quit
        }
        // A rejection returns the entry to its draft, and its event is written with it. It is taken even when the stored
        // version no longer has the digest proposed, so a proposal can never be left stuck.
        If decision = "reject" {
            Set version = entry.ProposalVersion, digest = entry.ProposalDigest
            TSTART
            Set entry.ProposalAction = "", entry.ProposalVersion = "", entry.ProposalDigest = "", entry.ProposalBy = "", entry.ProposalAt = "", entry.ProposalProofId = ""
            $$$ThrowOnError(entry.Touch())
            $$$ThrowOnError(##class(Shutter.Catalogue.SiteEntryEvent).Record(id, version, "rejected", actor, source, "Rejected (" _ action _ "): " _ reason, digest))
            TCOMMIT
            Quit
        }
        Set v = ##class(Shutter.Catalogue.SiteEntryVersion).Find(id, entry.ProposalVersion)
        Set content = $SELECT($ISOBJECT(v): v.Content(), 1: "")
        If '$ISOBJECT(content) || (v.Digest '= entry.ProposalDigest) Set code = "digest_mismatch", detail = "The proposed version is no longer the one proposed: reject the proposal, and the draft can be changed and proposed again" Quit
        // Two people (R6): the approver neither proposed this nor last changed the version, for every action (a retirement
        // and a resumption as an activation), unless an IRIS administrator lifted the rule from the terminal, which every
        // such approval then says. A user name is the same person whatever its letters' case, as IRIS reads it at sign-in.
        Set who = $ZCONVERT(actor, "U")
        Set alone = (who = $ZCONVERT(entry.ProposalBy, "U")) || (who = $ZCONVERT(v.WrittenBy, "U"))
        If alone && '$ISOBJECT(..OnePerson()) Set code = "same_person", detail = "A second person approves a site entry: " _ actor _ " proposed this or wrote the version" Quit
        Set held = content
        If action '= "activate" Set held = entry.InForce(content, .detail)
        If '$ISOBJECT(held) Set code = "wrong_state" Quit
        If action '= "retire" {
            Set detail = ..StillValid(held, id)
            If detail '= "" Set code = "bad_request" Quit
            Set detail = ""
        }
        If (action '= "retire") && ((..ActiveCount(id, .failed) >= $PARAMETER("Shutter.Catalogue.SiteEntryVersion", "MAXACTIVE")) || failed) Set code = "too_many", detail = $SELECT(failed: "The active site entries cannot be counted", 1: "The site has its " _ $PARAMETER("Shutter.Catalogue.SiteEntryVersion", "MAXACTIVE") _ " active site entries already") Quit
        // The proof again (R8, P5): nobody activates on a stale proof, or on one the evidence no longer bears out.
        // A proposal whose own proof went stale stands on the newest one a person ran of the same digest since, if any.
        Set proposed = entry.StandsOn()
        If '$ISOBJECT(proposed) Set code = "proof_failed", detail = "The proof of this digest is stale: the catalogue, the site profile, the gate's policy or the release changed since it ran. Run the proof again" Quit
        Set again = ##class(Shutter.Catalogue.SiteEntryProof).Run(id, v.Version, content, action, actor, "approval", 0, .proofNow, 1, held.%Get("pattern"), held.%Get("scope"))
        // Each fixture must assert what it asserted at the proposal; a case the retention task took since is read from
        // its frozen copy, which is no difference.
        Set proofClass = "Shutter.Catalogue.SiteEntryProof"
        If 'again.passed || '$ISOBJECT(proofNow) || (##class(Shutter.Util.Digest).Canonical($CLASSMETHOD(proofClass, "Asserted", again.fixtures)) '= ##class(Shutter.Util.Digest).Canonical($CLASSMETHOD(proofClass, "Asserted", proposed.ToObject().result.%Get("fixtures")))) {
            Set code = "proof_failed", detail = "The proof run again at approval did not answer as the proposal's did"
            Set extra.proof = again
            Quit
        }
        Set before = ##class(Shutter.Catalogue.Entry).CatalogueVersion()
        Set now = ##class(Shutter.Util.Time).NowUTC()
        TSTART
        If action = "resume" {
            Set code = ..ResumeRead(entry, body.%Get("resumeChangesRead"), .holding, .readWords, .detail, extra)
            If code '= "" TROLLBACK 1 Quit
        }
        If action = "activate" {
            Set v.Status = "approved", v.ApprovedBy = $EXTRACT(actor, 1, 160), v.ApprovedAt = now, v.Reason = $EXTRACT(reason, 1, 1000)
            Set v.SafetyReference = $EXTRACT($ZSTRIP(##class(Shutter.Util.ModelView).Clean($CLASSMETHOD(json, "Str", body, "safetyReference")), "<>W"), 1, 300)
            Set v.ProofId = proofNow.%Id(), v.Release = $PARAMETER("Shutter.Setup", "VERSION")
            $$$ThrowOnError(v.%Save())
            Set entry.ActiveVersion = v.Version, entry.DraftVersion = 0, entry.State = "active"
            Set entry.Priority = +$CLASSMETHOD(json, "Str", content, "priority", 100)
        } ElseIf action = "retire" {
            Set entry.State = "retired"
        } Else {
            Set entry.State = "active"
        }
        Set entry.SuspendedBy = "", entry.SuspendedAt = "", entry.SuspendedReason = ""
        Set entry.ProposalAction = "", entry.ProposalVersion = "", entry.ProposalDigest = "", entry.ProposalBy = "", entry.ProposalAt = "", entry.ProposalProofId = ""
        // A newly approved version is a person's review: what earlier rechecks dropped, and their flag, clear only here.
        // A resumption keeps them, since its version is the one they were found on.
        If (action = "activate") || (entry.State '= "active") Set entry.NeedsReview = 0, entry.ReviewJSON = "", entry.EffectiveJSON = "", entry.EffectiveScopeJSON = ""
        If entry.State = "active" Do entry.Review(##class(Shutter.Catalogue.Vocabulary).Current(), "approval")
        $$$ThrowOnError(entry.Touch())
        Set generation = $INCREMENT(^Shutter.Catalogue.Site("generation"))
        Set words = $SELECT(alone: " The same person proposed it or wrote the version, and approved it: the two-person rule is lifted.", 1: "")
        $$$ThrowOnError(##class(Shutter.Catalogue.SiteEntryEvent).Record(id, v.Version, "approved", actor, source, "Approved (" _ action _ "): " _ $SELECT(readWords = "": reason, 1: $EXTRACT(reason, 1, 1000)) _ words _ readWords, v.Digest))
        $$$ThrowOnError(##class(Shutter.Catalogue.SiteEntryEvent).Record(id, v.Version, $CASE(action, "activate": "activated", "retire": "retired", : "resumed"), actor, source, "Version " _ v.Version _ " " _ $CASE(action, "activate": "is active", "retire": "is retired", : "applies again") _ "; catalogue generation " _ generation, "proof:" _ proofNow.%Id()))
        TCOMMIT
        Do extra.%Set("waitingPlans", ..WaitingPlans(before), "number")
        Set extra.catalogueVersion = ##class(Shutter.Catalogue.Entry).CatalogueVersion()
    } Catch ex {
        If $TLEVEL > 0 TROLLBACK
        Set code = "failed", detail = ex.DisplayString()
        // The copy in memory is the stored row again, as the rollback left it.
        If $ISOBJECT($GET(entry)) {
            Try { Do entry.%Reload() } Catch reload { }
        }
    }
    If holding LOCK -^Shutter.SiteProfile#"S"
    Do ..Unlock()
    Quit code
}

/// The open cases whose current plan was made under a catalogue version: none of them completes under it (a write is
/// void at dispatch, a closure is planned again).
ClassMethod WaitingPlans(version As %String) As %Integer
{
    Set n = 0
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store."Case" WHERE State IN ('proposed', 'gated', 'rehearsing', 'awaiting_approval', 'approved', 'executing', 'verifying') AND CurrentPlan->CatalogueVersion = :version)
    Quit +n
}

/// Suspend one active entry at once (R12): one person holding Shutter_Approve and Shutter_Configure, with a reason. The
/// site returns to the shipped catalogue and gate for the cases it caught; the generation rises, so plans made while it
/// applied do not complete; the suspension is recorded and warned about for as long as it lasts. <var>expectedVersion</var> is
/// the entry's revision as the person read it: when it is passed (the route always passes it), missing or another is
/// stale_version, with the revision in <var>detail</var>, so a newer version is never switched off for a reason written
/// about an older one. A terminal caller leaves it out.
ClassMethod Suspend(id As %String, reason As %String, actor As %String, source As %String, Output entry As Shutter.Catalogue.SiteEntry, Output detail As %String, expectedVersion As %String) As %String
{
    Set detail = ""
    Set reason = $ZSTRIP(##class(Shutter.Util.ModelView).Clean(reason), "<>W")
    If reason = "" Set detail = "A reason is required" Quit "bad_request"
    If '..Lock() Quit "busy"
    Set code = ""
    Try {
        Set entry = ..Fresh(id)
        If '$ISOBJECT(entry) Set code = "not_found" Quit
        If entry.State '= "active" Set code = "wrong_state", detail = id _ " is " _ entry.State _ ": only an active entry is suspended" Quit
        If $DATA(expectedVersion) && (($ZSTRIP(expectedVersion, "<>W") = "") || (+expectedVersion '= +entry.Revision)) Set code = "stale_version", detail = entry.Revision Quit
        TSTART
        Set entry.State = "suspended", entry.SuspendedBy = $EXTRACT(actor, 1, 160), entry.SuspendedAt = ##class(Shutter.Util.Time).NowUTC(), entry.SuspendedReason = $EXTRACT(reason, 1, 1000)
        $$$ThrowOnError(entry.Touch())
        Set generation = $INCREMENT(^Shutter.Catalogue.Site("generation"))
        $$$ThrowOnError(##class(Shutter.Catalogue.SiteEntryEvent).Record(id, entry.ActiveVersion, "suspended", actor, source, "Suspended: " _ reason _ "; catalogue generation " _ generation))
        TCOMMIT
    } Catch ex {
        If $TLEVEL > 0 TROLLBACK
        Set code = "failed", detail = ex.DisplayString()
        // The copy in memory is the stored row again, as the rollback left it.
        If $ISOBJECT($GET(entry)) {
            Try { Do entry.%Reload() } Catch reload { }
        }
    }
    Do ..Unlock()
    Quit code
}

// ---- the recheck (R14) ----

/// Check every active or suspended entry against the vocabulary and the site profile in force, and replay its fixtures:
/// after an upgrade (the catalogue's seed, or the first match under a new release) and after every save of the site
/// profile. Nothing is retired or narrowed: an entry can only come out matching more, flagged for a person, and what one
/// recheck dropped no later one restores. An entry that comes out widened raises the generation, so a plan made before
/// it is not completed, as after an activation. Returns how many entries are flagged.
///
/// <var>ok</var> is 1 only when every active entry was checked and what changed was saved with its event; only then is
/// the mark of what was checked (CheckedMark, as read when the recheck began) recorded. A recheck that could not take the
/// lock, load the vocabulary, list the entries or check an active one is tried again at the next match, which answers error
/// until one completes (ActiveList). Each entry is checked on its own: an active one that cannot be is named, with the
/// reason, in ^Shutter.Catalogue.Site("unchecked") and on the Doctor (Status), and an IRIS administrator can set it aside
/// from the terminal (SetAside); a suspended one is not in force, so it is flagged and named there, and stops nothing.
/// The lock is released on every path. <var>reload</var> 0 keeps the vocabulary in force instead of reading the
/// installed file; <var>wait</var> is how long the lock is waited for; <var>ifNeeded</var> 1 does nothing once the lock
/// is taken if another process completed a recheck of the same inputs meanwhile.
ClassMethod Recheck(trigger As %String = "upgrade", reload As %Boolean = 1, Output ok As %Boolean, wait As %Integer = 5, ifNeeded As %Boolean = 0) As %Integer
{
    Set flagged = 0, ok = 0
    LOCK +^Shutter.Catalogue.Site("lock"):wait
    If '$TEST {
        Try { Kill ^Shutter.Catalogue.Site("checked") } Catch ex { }
        // The catch-up recheck names what this one was for, unless an earlier cause still waits
        Try { If $GET(^Shutter.Catalogue.Site("cause")) = "" Set ^Shutter.Catalogue.Site("cause") = trigger } Catch ex { }
        Quit 0
    }
    Set complete = 1, mark = ""
    Kill unchecked
    Try {
        If ifNeeded && ..IsChecked() Set ok = 1 Quit
        Set root = $GET(^Shutter.Config("root"))
        If reload && (root '= "") $$$ThrowOnError(##class(Shutter.Catalogue.Vocabulary).Load(##class(%File).NormalizeDirectory(root) _ "knowledge/catalogue/vocabulary.json"))
        // What this recheck reads, as it begins: a profile saved or a vocabulary put in force from here on leaves the
        // stored mark another, so it is checked again.
        Set mark = ..CheckedMark()
        Set vocabulary = ##class(Shutter.Catalogue.Vocabulary).Current()
        // Each state listed apart, from the state's index alone: a row whose data cannot be read is still listed.
        For state = "active", "suspended" {
            Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Catalogue.SiteEntry WHERE State = ? ORDER BY ID", state)
            If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the site entries cannot be listed (SQLCODE " _ rs.%SQLCODE _ ")"))
            Set rsc = $$$OK
            While rs.%Next(.rsc) {
                Set rid = rs.%Get("ID")
                Set flagged = flagged + ..RecheckOne(rid, state, vocabulary, trigger, .why)
                Continue:why=""
                Set id = ..IdOfRow(rid)
                Set unchecked($SELECT(id '= "": id, 1: "row " _ rid)) = $LISTBUILD(state, $EXTRACT(why, 1, 300), ##class(Shutter.Util.Time).NowUTC(), $PARAMETER("Shutter.Setup", "VERSION"))
                If state = "active" Set complete = 0
                Try { Do ##class(%SYS.System).WriteToConsoleLog("Shutter: site entry " _ $SELECT(id '= "": id, 1: "row " _ rid) _ " (" _ state _ ") could not be rechecked: " _ why, 0, 1) } Catch ex2 { }
            }
            // A row the query itself cannot read ends the listing early: the recheck is then not complete.
            If $$$ISERR(rsc) || (rs.%SQLCODE < 0) $$$ThrowStatus($SELECT($$$ISERR(rsc): rsc, 1: $$$ERROR($$$GeneralError, "the site entries cannot be listed (SQLCODE " _ rs.%SQLCODE _ ")")))
        }
    } Catch ex {
        Set complete = 0
        Try { Do ##class(%SYS.System).WriteToConsoleLog("Shutter: the recheck of the site entries failed: " _ ex.DisplayString(), 0, 1) } Catch ex2 { }
    }
    Try {
        If 'ok {
            // What could not be checked, said on the Doctor until a recheck checks it (Status).
            If mark '= "" {
                Kill ^Shutter.Catalogue.Site("unchecked")
                Merge ^Shutter.Catalogue.Site("unchecked") = unchecked
            }
            If complete && (mark '= "") {
                Set ^Shutter.Catalogue.Site("checked") = mark, ok = 1
                // Checked as the mark says: nothing waits any more, unless the inputs moved while this one ran
                If mark = ..CheckedMark() Kill ^Shutter.Catalogue.Site("cause")
            } Else {
                Kill ^Shutter.Catalogue.Site("checked")
                If $GET(^Shutter.Catalogue.Site("cause")) = "" Set ^Shutter.Catalogue.Site("cause") = trigger
            }
        }
    } Catch ex {
        Set ok = 0
    }
    LOCK -^Shutter.Catalogue.Site("lock")
    Quit flagged
}

/// One entry of the recheck, under the lock: its row read again from the disk, checked, and what changed saved with its
/// event and, for an active entry that comes out matching more, the generation raised last. Returns 1 when the entry is
/// flagged. <var>why</var> is "" when the entry was checked, else why it could not be; a suspended one that could not be is
/// flagged on its row where the row allows it.
ClassMethod RecheckOne(rid As %String, state As %String, vocabulary As %DynamicObject, trigger As %String, Output why As %String) As %Boolean [ Private ]
{
    Set why = "", flagged = 0, level = $TLEVEL, e = ""
    Try {
        Set e = ..%OpenId(rid)
        If '$ISOBJECT(e) $$$ThrowStatus($$$ERROR($$$GeneralError, "its row cannot be opened"))
        $$$ThrowOnError(e.%Reload())
        Set before = e.NeedsReview _ "|" _ e.EffectiveJSON _ "|" _ e.EffectiveScopeJSON _ "|" _ e.ReviewWords()
        Do e.Review(vocabulary, trigger, .widened)
        Set after = e.NeedsReview _ "|" _ e.EffectiveJSON _ "|" _ e.EffectiveScopeJSON _ "|" _ e.ReviewWords()
        Set flagged = ''e.NeedsReview
        If before '= after {
            TSTART
            $$$ThrowOnError(e.%Save())
            Set words = $SELECT(e.NeedsReview: "Needs review: " _ e.ReviewWords(), 1: "Rechecked: nothing to review")
            // The generation is raised last, once the row and its event are written: a rolled back transaction does not
            // undo an increment. Every change of the generation holds this lock, so the next value is known here.
            Set raise = widened && (e.State = "active")
            If raise Set words = words _ "; the entry matches more now, so the catalogue generation is " _ (..Generation() + 1)
            $$$ThrowOnError(##class(Shutter.Catalogue.SiteEntryEvent).Record(e.EntryId, e.ActiveVersion, "rechecked", "system", trigger, words))
            If raise Set generation = $INCREMENT(^Shutter.Catalogue.Site("generation"))
            TCOMMIT
        }
    } Catch one {
        While $TLEVEL > level { TROLLBACK 1 }
        Set why = $EXTRACT(one.DisplayString(), 1, 300)
        // The copy in memory is the stored row again, so a later recheck in this process compares against what is stored.
        If $ISOBJECT(e) {
            Try { Do e.%Reload() } Catch reload { }
        }
        If state '= "active" {
            Set flagged = 1
            Try { &sql(UPDATE Shutter_Catalogue.SiteEntry SET NeedsReview = 1 WHERE ID = :rid) } Catch flag { }
        }
    }
    Quit flagged
}

/// What the matcher says while the entries are not rechecked: the release, and each active entry the last recheck could
/// not check, with its reason and the way out.
ClassMethod UncheckedWords(release As %String) As %String [ Private ]
{
    Set words = "the site entries have not been rechecked under release " _ release _ " and the site profile in force yet (the recheck is tried again at the next match)"
    Set id = ""
    For {
        Set id = $ORDER(^Shutter.Catalogue.Site("unchecked", id), 1, row) Quit:id=""
        Continue:($LISTGET(row, 1) '= "active")
        Set words = words _ "; site entry " _ id _ " could not be rechecked (" _ $LISTGET(row, 2) _ "): an IRIS administrator can set it aside from the terminal (Shutter.Setup.SiteEntriesSetAside)"
    }
    Quit words
}

/// An IRIS administrator's way out for an active or suspended entry that cannot be read or rechecked, when it stops the
/// site's matching (R13) and nobody can mend it: Shutter.Setup.SiteEntriesSetAside, from the terminal. The entry is
/// suspended, so it stops applying, with the administrator, the time and the reason, flagged for review, recorded as an
/// event (set_aside) and warned about for as long as it lasts, as any suspension is; the generation rises. A row whose own
/// data cannot be read is first written again from what its versions and events still say, and the damaged node kept
/// beside it (^Shutter.Catalogue.Site("damaged", row)). Nothing is deleted. Resuming or retiring it afterwards is a
/// proposal and a second person's approval. Returns "" and the words, or not_found, wrong_state, busy or failed.
ClassMethod SetAside(id As %String, who As %String, reason As %String, source As %String = "terminal", Output detail As %String) As %String [ Internal ]
{
    Set detail = "", code = ""
    Set reason = $ZSTRIP(##class(Shutter.Util.ModelView).Clean(reason), "<>W")
    If reason = "" Set detail = "A reason is required" Quit "bad_request"
    Set rid = ..RowId(id)
    If rid = "" Set detail = "No site entry " _ id Quit "not_found"
    If '..Lock() Set detail = "The site entries are being changed; try again" Quit "busy"
    Set level = $TLEVEL
    Try {
        Set now = ##class(Shutter.Util.Time).NowUTC(), rebuilt = 0, e = ""
        Try {
            Set e = ..%OpenId(rid)
            // A copy this process already holds is read again from the disk; a row that cannot be is written again below.
            If $ISOBJECT(e) $$$ThrowOnError(e.%Reload())
        } Catch unreadable {
            Set e = ""
        }
        TSTART
        If '$ISOBJECT(e) {
            If '$DATA(^Shutter.Catalogue.SiteEntryI("StateIdx", " ACTIVE", rid)) && '$DATA(^Shutter.Catalogue.SiteEntryI("StateIdx", " SUSPENDED", rid)) {
                Set code = "wrong_state", detail = "The row of " _ id _ " cannot be read, and it is not indexed as active or suspended: it is not in force, so there is nothing to set aside"
                While $TLEVEL > level { TROLLBACK 1 }
                Quit
            }
            // The row's own data cannot be read: written again as a suspended entry from its versions and events.
            Set ^Shutter.Catalogue.Site("damaged", rid) = $GET(^Shutter.Catalogue.SiteEntryD(rid))
            $$$ThrowOnError(..Rebuild(rid, id, now))
            Set e = ..%OpenId(rid)
            If '$ISOBJECT(e) $$$ThrowStatus($$$ERROR($$$GeneralError, "the row could not be written again"))
            $$$ThrowOnError(e.%Reload())
            Set rebuilt = 1
        }
        If (e.State '= "active") && (e.State '= "suspended") && 'rebuilt {
            Set code = "wrong_state", detail = id _ " is " _ e.State _ ": only an active or suspended entry is set aside"
            While $TLEVEL > level { TROLLBACK 1 }
            Quit
        }
        Set was = e.State
        Set e.State = "suspended", e.SuspendedBy = $EXTRACT(who, 1, 160), e.SuspendedAt = now, e.SuspendedReason = $EXTRACT("Set aside by an IRIS administrator: " _ reason, 1, 1000)
        Set e.NeedsReview = 1
        $$$ThrowOnError(e.Touch())
        Set generation = ..Generation() + 1
        Set words = "Set aside from the terminal (" _ $SELECT(rebuilt: "its row could not be read and was written again from its versions and events", 1: "it was " _ was) _ "): " _ reason _ "; it stops applying until a second person approves resuming it; catalogue generation " _ generation
        $$$ThrowOnError(##class(Shutter.Catalogue.SiteEntryEvent).Record(id, e.ActiveVersion, "set_aside", who, source, words))
        Set generation = $INCREMENT(^Shutter.Catalogue.Site("generation"))
        Kill ^Shutter.Catalogue.Site("unchecked", id), ^Shutter.Catalogue.Site("checked")
        TCOMMIT
        Set detail = id _ " is set aside (suspended); the next match rechecks the site's entries"
    } Catch ex {
        While $TLEVEL > level { TROLLBACK 1 }
        Set code = "failed", detail = ex.DisplayString()
    }
    Do ..Unlock()
    Quit code
}

/// A row written again, under the lock, from what the entry's versions and events still say: the latest approved version
/// as the version in force, a later draft as the draft, the priority of the version in force, who made it and when. Its
/// state index is put right for the new row; the caller sets the state.
ClassMethod Rebuild(rid As %String, id As %String, now As %String) As %Status [ Private ]
{
    Set active = 0, draft = 0, createdBy = "", createdAt = "", priority = 100
    &sql(SELECT MAX(Version) INTO :active FROM Shutter_Catalogue.SiteEntryVersion WHERE EntryId = :id AND Status = 'approved')
    Set active = +active
    &sql(SELECT MAX(Version) INTO :draft FROM Shutter_Catalogue.SiteEntryVersion WHERE EntryId = :id AND Status = 'draft' AND Version > :active)
    Set draft = +draft
    &sql(SELECT TOP 1 Actor, "At" INTO :createdBy, :createdAt FROM Shutter_Catalogue.SiteEntryEvent WHERE EntryId = :id AND Kind = 'created' ORDER BY ID)
    Set v = $SELECT(active > 0: ##class(Shutter.Catalogue.SiteEntryVersion).Find(id, active), 1: "")
    Set content = $SELECT($ISOBJECT(v): v.Content(), 1: "")
    If $ISOBJECT(content) Set priority = +##class(Shutter.Util.Json).Str(content, "priority", 100)
    // What earlier rechecks dropped was on the damaged row only: the note says so, so that resuming the version as it
    // was written is never taken for keeping the entry as it stood.
    Set review = {"dropped": [], "notes": ["The entry's row could not be read and was written again from its versions and events: what earlier rechecks dropped from it cannot be told (see its rechecked events), so a person reviews it before it applies again"], "trigger": "set_aside", "release": ($PARAMETER("Shutter.Setup", "VERSION"))}
    // The storage's values in order (Storage Default below): the class name, then each property.
    Set node = $LISTBUILD("", id, "suspended", active, draft, priority, "", "", "", "", "", "", 1, review.%ToJSON(), "", "", "", "", 1, createdBy, createdAt, now, "")
    // Every state the damaged row may have been indexed under is cleared, then the new one indexed.
    Set state = ""
    For {
        Set state = $ORDER(^Shutter.Catalogue.SiteEntryI("StateIdx", state)) Quit:state=""
        Kill ^Shutter.Catalogue.SiteEntryI("StateIdx", state, rid)
    }
    Set ^Shutter.Catalogue.SiteEntryD(rid) = node
    // The index holds the state as the column's collation gives it (SQLUPPER: a space, then the word in capitals).
    Set ^Shutter.Catalogue.SiteEntryI("StateIdx", " " _ $ZCONVERT("suspended", "U"), rid) = ""
    Quit $$$OK
}

/// What the last recheck found, in words.
Method ReviewWords() As %String
{
    If ..ReviewJSON = "" Quit ""
    Set r = ##class(Shutter.Util.Json).Parse(..ReviewJSON, .sc), out = ""
    If '$ISOBJECT(r) Quit ""
    For key = "dropped", "notes" {
        Set list = r.%Get(key)
        Continue:'$ISOBJECT(list)
        Set it = list.%GetIterator()
        While it.%GetNext(, .item) {
            If $ISOBJECT(item) {
                Set name = $SELECT(item.%Get("part") = "scope": "the scope's " _ item.condition, 1: item.condition)
                Set out = out _ $SELECT(out = "": "", 1: "; ") _ name _ " dropped (" _ item.why _ ")"
            } Else {
                Set out = out _ $SELECT(out = "": "", 1: "; ") _ item
            }
        }
    }
    Quit out
}

/// This entry checked (R14). A predicate that names a condition or a value the vocabulary no longer knows is dropped
/// whole, and so is a predicate whose value on one of the entry's own matching fixtures reads differently now than when
/// the version was written, and a scope fact (receiver, sending system, ward, reason word) that such a fixture reads
/// differently: the entry then matches more, never less, and is flagged. A matching fixture the entry no longer matches
/// as a whole, a receiver or a team the site profile no longer names, a near miss the entry now matches, and a shipped
/// entry that asks for a person on every case this one matches, are flagged and change nothing.
///
/// What an earlier recheck dropped stays dropped, and the flag stays set, until a new version is approved (Decide clears
/// them): a release that reads a fixture as it did before, or a fixture whose case is no longer stored, never narrows
/// the entry back. Sets NeedsReview, ReviewJSON, EffectiveJSON and EffectiveScopeJSON; <var>widened</var> says whether
/// this check dropped anything more. The caller saves.
Method Review(vocabulary As %DynamicObject, trigger As %String, Output widened As %Boolean) As %Boolean
{
    Set json = "Shutter.Util.Json", vocabularyClass = "Shutter.Catalogue.Vocabulary", matcher = "Shutter.Catalogue.Matcher"
    Set widened = 0
    Set v = ##class(Shutter.Catalogue.SiteEntryVersion).Find(..EntryId, ..ActiveVersion)
    Set content = $SELECT($ISOBJECT(v): v.Content(), 1: "")
    // A version that can't be read is not this method's to mend, and is never taken for one that was checked: the
    // entry's recheck fails, so an active one keeps the matcher at error (R13) and a suspended one is flagged.
    If '$ISOBJECT(content) || '$ISOBJECT(content.%Get("pattern")) $$$ThrowStatus($$$ERROR($$$GeneralError, "version " _ ..ActiveVersion _ " of " _ ..EntryId _ " cannot be read"))
    Set pattern = ##class(%DynamicObject).%FromJSON(content.%Get("pattern").%ToJSON())
    Set scope = $SELECT($ISOBJECT(content.%Get("scope")): ##class(%DynamicObject).%FromJSON(content.%Get("scope").%ToJSON()), 1: {})
    Set dropped = [], notes = []
    // What earlier rechecks found, carried over: their drops still apply, their notes still stand.
    Set old = $SELECT(..ReviewJSON '= "": $CLASSMETHOD(json, "Parse", ..ReviewJSON, .sc), 1: "")
    If $ISOBJECT(old) && $ISOBJECT(old.%Get("dropped")) {
        Set it = old.%Get("dropped").%GetIterator()
        While it.%GetNext(, .item) {
            Continue:'$ISOBJECT(item)
            Set part = $SELECT(item.%Get("part") = "scope": "scope", 1: "pattern"), name = $CLASSMETHOD(json, "Str", item, "condition")
            Continue:(name = "")||$DATA(seen(part, name))
            Set seen(part, name) = ""
            If part = "scope" { Do scope.%Remove(name) } Else { Do pattern.%Remove(name) }
            Do dropped.%Push(item)
        }
    }
    If $ISOBJECT(old) && $ISOBJECT(old.%Get("notes")) {
        Set it = old.%Get("notes").%GetIterator()
        While it.%GetNext(, .note) { Do ..AddNote(notes, .said, note) }
    }
    // The widened pattern and scope in force, read too, so a drop is kept even if the review's words were lost.
    For part = "pattern", "scope" {
        Set text = $SELECT(part = "pattern": ..EffectiveJSON, 1: ..EffectiveScopeJSON)
        Continue:text=""
        Set effective = $CLASSMETHOD(json, "Parse", text, .sc)
        // A widening that cannot be read is never taken for none (that would narrow the entry back): the recheck of the
        // entry fails, and the matcher answers error for it as it does already (R13).
        If '$ISOBJECT(effective) || 'effective.%IsA("%Library.DynamicObject") $$$ThrowStatus($$$ERROR($$$GeneralError, "the widened " _ part _ " of " _ ..EntryId _ " cannot be read"))
        Set mine = $SELECT(part = "pattern": pattern, 1: scope), names = "", it = mine.%GetIterator()
        While it.%GetNext(.name) { Set names = names _ $LISTBUILD(name) }
        For i = 1:1:$LISTLENGTH(names) {
            Set name = $LIST(names, i)
            Continue:effective.%IsDefined(name)
            Do mine.%Remove(name)
            Set seen(part, name) = ""
            Do dropped.%Push({"condition": (name), "part": (part), "why": "an earlier recheck dropped it"})
        }
    }
    Set carried = dropped.%Size()
    If '$ISOBJECT(vocabulary) {
        Do ..AddNote(notes, .said, "No condition vocabulary is installed, so the pattern's words were not checked")
    } Else {
        Set it = content.%Get("pattern").%GetIterator()
        While it.%GetNext(.condition, .values) {
            Continue:'pattern.%IsDefined(condition)
            Set allowed = $CLASSMETHOD(vocabularyClass, "ValuesOf", vocabulary, condition)
            If '$ISOBJECT(allowed) Do pattern.%Remove(condition), dropped.%Push({"condition": (condition), "part": "pattern", "why": "this release's vocabulary has no such condition"}) Continue
            Set vi = values.%GetIterator()
            While vi.%GetNext(, .word) {
                If '$CLASSMETHOD(vocabularyClass, "In", allowed, word) Do pattern.%Remove(condition), dropped.%Push({"condition": (condition), "part": "pattern", "why": ("this release's vocabulary has no value " _ word _ " for it")}) Quit
            }
        }
        // The scope, as the pattern: a fact this release's vocabulary no longer lists is one the matcher no longer reads,
        // and a fact the case does not carry never holds (Matcher.ScopeHolds), so it is dropped whole.
        Set known = $CLASSMETHOD(vocabularyClass, "SiteList", vocabulary, "scope"), names = "", si = scope.%GetIterator()
        While si.%GetNext(.name) { Set names = names _ $LISTBUILD(name) }
        For i = 1:1:$LISTLENGTH(names) {
            Set name = $LIST(names, i)
            If '$CLASSMETHOD(vocabularyClass, "In", known, name) Do scope.%Remove(name), dropped.%Push({"condition": (name), "part": "scope", "why": "this release's vocabulary has no such scope fact"})
        }
    }
    Set nearer = 0
    Set fixtures = content.%Get("fixtures")
    If $ISOBJECT(fixtures) {
        Set fi = fixtures.%GetIterator()
        While fi.%GetNext(, .f) {
            Set caseId = $CLASSMETHOD(json, "Str", f, "case"), expect = $CLASSMETHOD(json, "Str", f, "expect")
            Set now = ##class(Shutter.Catalogue.SiteEntryProof).Replay(f, .source, .why)
            // A fixture whose case is gone is noted, and its frozen copy still proves the pattern's logic below.
            If source = "frozen" Do ..AddNote(notes, .said, "Case " _ caseId _ " is no longer stored, so its evidence was not read again: only the vocabulary and its frozen copy were checked for it")
            // A stored case this release cannot read is a failure, never a case that is gone: it flags the entry.
            If source = "error" Do ..AddNote(notes, .said, "Case " _ caseId _ " is stored, but " _ why _ ": the entry is not checked against it until a person looks") Continue
            If expect = "match" {
                Set frozen = f.%Get("conditions")
                If $ISOBJECT(frozen) {
                    Set names = "", pi = pattern.%GetIterator()
                    While pi.%GetNext(.condition) { Set names = names _ $LISTBUILD(condition) }
                    For i = 1:1:$LISTLENGTH(names) {
                        Set condition = $LIST(names, i)
                        Set was = $CLASSMETHOD(json, "Str", frozen, condition), is = $CLASSMETHOD(json, "Str", now.conditions, condition)
                        If was '= is Do pattern.%Remove(condition), dropped.%Push({"condition": (condition), "part": "pattern", "why": ("case " _ caseId _ " read " _ was _ " when the version was written and reads " _ $SELECT(is = "": "nothing", 1: is) _ " under this release")})
                    }
                }
                // The scope facts the entry names, as the fixture read them when it was frozen and as they read now.
                Set frozenScope = f.%Get("scope")
                If $ISOBJECT(frozenScope) {
                    Set names = "", si = scope.%GetIterator()
                    While si.%GetNext(.name) { Set names = names _ $LISTBUILD(name) }
                    For i = 1:1:$LISTLENGTH(names) {
                        Set name = $LIST(names, i)
                        Set was = $CLASSMETHOD(json, "Str", frozenScope, name), is = $CLASSMETHOD(json, "Str", now.scope, name)
                        If name = "reason_code" Set was = $ZCONVERT(was, "L"), is = $ZCONVERT(is, "L")
                        If was '= is Do scope.%Remove(name), dropped.%Push({"condition": (name), "part": "scope", "why": ("case " _ caseId _ " read " _ $SELECT(was = "": "nothing", 1: was) _ " when the version was written and reads " _ $SELECT(is = "": "nothing", 1: is) _ " under this release")})
                    }
                }
                // And the fixture as a whole: the entry, as it now stands, must still match the case it was approved on.
                If '($CLASSMETHOD(matcher, "ScopeHolds", scope, now.scope) && $CLASSMETHOD(matcher, "SiteHolds", pattern, now.conditions)) Do ..AddNote(notes, .said, "The entry no longer matches case " _ caseId _ ", which it was approved to match")
            } ElseIf $CLASSMETHOD(matcher, "ScopeHolds", scope, now.scope) && $CLASSMETHOD(matcher, "SiteHolds", pattern, now.conditions) {
                // A near miss the entry now matches is a widening this release made: new to this check, it raises the
                // generation as a drop does, so a plan made before it is not completed.
                If ..AddNote(notes, .said, "The entry now matches case " _ caseId _ ", which it was approved to leave alone") Set nearer = 1
            }
        }
    }
    // The site profile: a receiver or a team it no longer names silently disables that part of the entry.
    Set receivers = scope.%Get("receiver")
    If $ISOBJECT(receivers) {
        Set ri = receivers.%GetIterator()
        While ri.%GetNext(, .name) { If '$ISOBJECT(##class(Shutter.Store.SiteProfile).Receiver(name)) Do ..AddNote(notes, .said, "The site profile no longer names the receiver " _ name _ ", so the entry matches no case of it") }
    }
    Set team = $CLASSMETHOD(json, "Str", content, "team")
    If (team '= "") && '##class(Shutter.Catalogue.SiteEntryVersion).TeamKnown(team) Do ..AddNote(notes, .said, "The site profile no longer names the team " _ team)
    Set oi = ##class(Shutter.Catalogue.SiteEntryVersion).Overlap(content.%Get("pattern")).%GetIterator()
    While oi.%GetNext(, .row) {
        If row.covers && (row.decides = "person") && 'row.leads Do ..AddNote(notes, .said, "The shipped entry " _ row.id _ " asks for a person on every case this pattern matches")
    }
    // The first note, of a vocabulary that is not installed, and a fixture no longer stored, flag nothing by themselves;
    // a flag once set stays until a new version is approved.
    Set flag = (dropped.%Size() > 0) || ..NeedsReview, ni = notes.%GetIterator()
    While ni.%GetNext(, .note) { If (note '[ "is no longer stored") && (note '[ "No condition vocabulary") Set flag = 1 }
    Set widened = (dropped.%Size() > carried) || nearer
    Set ..NeedsReview = flag
    Set anyPattern = 0, anyScope = 0, di = dropped.%GetIterator()
    While di.%GetNext(, .item) { If item.%Get("part") = "scope" { Set anyScope = 1 } Else { Set anyPattern = 1 } }
    Set ..EffectiveJSON = $SELECT(anyPattern: pattern.%ToJSON(), 1: "")
    Set ..EffectiveScopeJSON = $SELECT(anyScope: scope.%ToJSON(), 1: "")
    If (dropped.%Size() = 0) && (notes.%Size() = 0) {
        Set ..ReviewJSON = ""
    } Else {
        Set review = {}
        Set review.dropped = dropped, review.notes = notes, review.trigger = trigger, review.release = $PARAMETER("Shutter.Setup", "VERSION")
        Set ..ReviewJSON = review.%ToJSON()
    }
    Quit flag
}

/// A note added once. Returns 1 when it was not there yet.
ClassMethod AddNote(notes As %DynamicArray, ByRef said, note As %String) As %Boolean [ Private ]
{
    Set key = $EXTRACT(note, 1, 200) _ "|" _ $ZCRC(note, 7)
    If $DATA(said(key)) Quit 0
    Set said(key) = ""
    Do notes.%Push(note)
    Quit 1
}

// ---- removal ----

/// Every site entry, version, proof and event removed, with the generation, the id counter and the two-person lift: the
/// uninstall's step, after it has named them (Shutter.Util.Uninstall), and the unit tests' way back to an instance that
/// never had one. It is not a route and not an SQL procedure, and it needs %Admin_Manage: there is no switch that turns
/// every site entry off together (R11).
ClassMethod RemoveAll() As %Status
{
    If '$SYSTEM.Security.Check("%Admin_Manage", "USE") Quit $$$ERROR($$$GeneralError, "%Admin_Manage is required to remove the site's entries")
    Set sc = $$$OK
    For class = "Shutter.Catalogue.SiteEntryEvent", "Shutter.Catalogue.SiteEntryProof", "Shutter.Catalogue.SiteEntryVersion", "Shutter.Catalogue.SiteEntry" {
        Set one = $CLASSMETHOD(class, "%KillExtent")
        If $$$ISERR(one) Set sc = one
    }
    // The generation, the counter and the marks go only with every entry: a removal that failed leaves the entries it
    // could not remove with their generation, so the catalogue's version still carries them.
    If $$$ISOK(sc) Kill ^Shutter.Catalogue.Site
    Quit sc
}

/// The entries in one line, for the uninstall's plan.
ClassMethod CountLine() As %String
{
    Set n = 0, active = 0
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Catalogue.SiteEntry)
    &sql(SELECT COUNT(*) INTO :active FROM Shutter_Catalogue.SiteEntry WHERE State = 'active')
    Quit "The site's own catalogue entries (Shutter.Catalogue.SiteEntry): " _ (+n) _ " in all, " _ (+active) _ " active, with their versions, proofs and events"
}

Storage Default
{
<Data name="SiteEntryDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>EntryId</Value>
</Value>
<Value name="3">
<Value>State</Value>
</Value>
<Value name="4">
<Value>ActiveVersion</Value>
</Value>
<Value name="5">
<Value>DraftVersion</Value>
</Value>
<Value name="6">
<Value>Priority</Value>
</Value>
<Value name="7">
<Value>ProposalAction</Value>
</Value>
<Value name="8">
<Value>ProposalVersion</Value>
</Value>
<Value name="9">
<Value>ProposalDigest</Value>
</Value>
<Value name="10">
<Value>ProposalBy</Value>
</Value>
<Value name="11">
<Value>ProposalAt</Value>
</Value>
<Value name="12">
<Value>ProposalProofId</Value>
</Value>
<Value name="13">
<Value>NeedsReview</Value>
</Value>
<Value name="14">
<Value>ReviewJSON</Value>
</Value>
<Value name="15">
<Value>EffectiveJSON</Value>
</Value>
<Value name="16">
<Value>SuspendedBy</Value>
</Value>
<Value name="17">
<Value>SuspendedAt</Value>
</Value>
<Value name="18">
<Value>SuspendedReason</Value>
</Value>
<Value name="19">
<Value>Revision</Value>
</Value>
<Value name="20">
<Value>CreatedBy</Value>
</Value>
<Value name="21">
<Value>CreatedAt</Value>
</Value>
<Value name="22">
<Value>UpdatedAt</Value>
</Value>
<Value name="23">
<Value>EffectiveScopeJSON</Value>
</Value>
</Data>
<DataLocation>^Shutter.Catalogue.SiteEntryD</DataLocation>
<DefaultData>SiteEntryDefaultData</DefaultData>
<IdLocation>^Shutter.Catalogue.SiteEntryD</IdLocation>
<IndexLocation>^Shutter.Catalogue.SiteEntryI</IndexLocation>
<StreamLocation>^Shutter.Catalogue.SiteEntryS</StreamLocation>
<Type>%Storage.Persistent</Type>
}
}
