# A trust's own stop rule: a worked example

> **Built as site entries (`docs/CONTRACTS.md`, section 6.8), through the API.** The page that writes, proves and approves one in the app is not built yet; the Site profile page lists them read only. The trust, its cases and every result below are synthetic and illustrative, not the output of a test.

[Back to the README](https://github.com/MxSalata/shutter#at-your-site-investigate-first-enable-recovery-deliberately)

## What the shipped catalogue does

- **The shipped file is the whole shipped catalogue.** `SeedFromFile` in `src/Shutter/Catalogue/Entry.cls` removes every entry not in `knowledge/catalogue/catalogue.json`, so a trust's own entry can't live there: site entries live in tables of their own (`src/Shutter/Catalogue/SiteEntry.cls`), which the seed never touches.
- **No shipped entry can single out a ward.** Entries name only the fixed conditions (`knowledge/catalogue/vocabulary.json`; `Conditions` in `src/Shutter/Catalogue/Matcher.cls`), none of them a ward. A site entry's scope can.
- **E19 answers alone.** A death on the message replaces every other match (`Match` in `Matcher.cls`).
- **A closure needs no approval.** A plan that writes nothing and passes the gate is verified and closed (`OnGateProposal` in `src/Shutter/Process/CaseWorkflow.cls`), unless one of the two closure rules below holds it (`ClosureHeld`).
- **Approvals bind the catalogue's version.** A write planned under another version is refused at dispatch (`InvalidReason` in `src/Shutter/Store/Approval.cls`).

## The case

The synthetic trust's PAS sends an A02 transfer into WARD-ISO, a side-room isolation ward, to the receiver Downstream Out. The receiver times out and holds no receipt, and nothing later changed the encounter.

With the shipped catalogue alone, read from the entries and not run, this case matches E2, "Not delivered, still current": a resend decided by site policy (`knowledge/catalogue/E2.md`). The shipped site profile asks a person to approve it (`policy` in `knowledge/site/profile.json`); with recovery enabled and the tier set to `automatic`, Site policy mode can resend it with nobody asked (`PolicyPath` in `CaseWorkflow.cls`).

### Why a trust needs this

At one trust we would have daily checks for all interfaces to review failed messages. I wrote a 30-page document on handling failures.

For results back into ICE from WinPath, one order can have multiple results; we would have checks to see the current state of ICE against the message, otherwise we could overwrite history for unfinalised results. Something to highlight is that not every clinical application has safety checks on its interface, so even if a message is old, the downstream system could treat it as current. NerveCentre is a PAS with a bed management module. A real case is where clinicians make bed transfers in I.PM (Inpatient Manager by Dedalus), the transfer fails to be sent to NerveCentre, and clinicians correct the history in NerveCentre by hand. Now if you resend your failed messages in order, you risk displacing multiple patients while you are correcting the history of a single patient, because in NerveCentre you couldn't have two patients in the same bed, so they'd be automatically displaced into the waiting area. For demographic updates, you run the risk of sending out-of-date demographics, which is why checking for future A31s is vital. In the interface I built between NerveCentre and System C's Careflow, if you blindly resent patients' coding messages from NerveCentre, it would falsely overwrite the coding, adding an end date of today to the coding. With older PAS systems, if you resent an A02 for a previous visit (spell), it could re-open the visit, meaning that the patient has two active spells; this is behaviour that I saw with multiple systems at various trusts.

## The rule

```yaml
id: L1        # given by Shutter, never reused
kind: stop    # the only kind
title: A failed transfer into the isolation ward
scope:
  receiver: [Downstream Out]
  source_system: [PAS]
  ward: [WARD-ISO]
pattern:
  event: transfer
  delivery: [failed, rejected, uncertain]
why: Infection control places every patient in this ward by hand, so a resend can't know the bed is right.
team: infection-control
instructions: Ring the ward's nurse in charge before anything is entered. Do not resend.
fixtures:
  - case: C-001041
    expect: match
  - case: C-001057
    expect: no_match
```

The pattern uses the shipped vocabulary only; every scope fact must hold, and the team must be one the site profile names. No field sets who decides or the outcome: the matcher writes a person and escalate itself (`MatchWith` in `Matcher.cls`). A matching rule answers alone, after E19 and before every other entry, showing the shipped entries it displaced.

## A matching fixture and a near miss

Illustrative: the two cases are made up. A proof computes these rows from a site's stored, closed cases (`POST /api/shutter/site-entries/{id}/proof`).

| Fixture | The case | Expected | Illustrative result |
| --- | --- | --- | --- |
| Case C-001041 | A02 from PAS to Downstream Out into WARD-ISO; the receiver timed out | match | L1 alone: a person decides. Without it: E2, resend |
| Case C-001057 | The same, into WARD-B | no_match | L1 stays silent; E2 decides, as it does without the rule |

## From the case to an active rule

Each step is a route under `/api/shutter` (`docs/api/openapi.json`); the actor is whoever is signed in.

1. **Draft.** Someone who may change the site (`Shutter_Configure`) posts the rule to `/site-entries`, or starts from a stored case with `{"fromCase": "C-001041"}`. A draft changes nothing.
2. **Prove.** `/site-entries/L1/proof` answers a row per fixture and what the rule would have changed among the last 200 stored cases.
3. **Propose.** `/site-entries/L1/propose` freezes the version and its digest. Without a passing proof it is refused.
4. **Approve.** A second person (`Shutter_Approve`) sends the action, the version and the digest they read to `/site-entries/L1/approvals`. The approval of whoever proposed the action or wrote the version is refused, for a retirement and a resumption as for an activation.
5. **Afterwards.** One approver can suspend the rule at once; resuming it, changing it and retiring it each take the same two people.

## Why no automatic resend, and no automatic closure

Here infection control decides who goes into the isolation ward, often by phone, before the PAS catches up. Shutter's evidence is the message, the receiver's state and its receipts; none of them says what infection control decided.

- **A resend** can pass every check the gate makes and still record a placement infection control has since changed.
- **A closure**, as E1 makes by policy when a later transfer was applied (`knowledge/catalogue/E1.md`), ends the case with nobody told, though the bed board showed the patient in the wrong place for a while. A wrong closure is as silent as a wrong write.

So the rule stops and tells a person.

## What the rule can and cannot promise

- **It can restrict automated writes and closures**, nothing more: no field asks for a resend or a closure. Delay is still a harm, and a rule drawn too broadly floods people with escalations.
- **Checked against these fixtures and sampled historical cases.** Shutter runs each fixture's stored evidence, and the last 200 stored cases, through the real matcher with and without the rule, sending nothing; a match and a near miss are required. A second person, not the author, approves the exact action, version and digest, and the proof is run again as they do. This is not clinical validation: the trust's safety process decides whether the rule is right.
- **The gate is unchanged; the risk is not low.** Its existing checks block every write on such a case (`OUTCOME_MISMATCH`, `ENTRY_NOT_NAMED_WRITE`, `PATTERN_NOT_MATCHED` in `src/Shutter/Operation/Gate.cls`), but it judges plans against the matcher's result. This change sits in the matcher and workflow, which decide what reaches the gate.
- **Suspension.** One approver may switch one rule off at once, with a reason, if it floods people. Until a second person approves resuming it, the protection is off and a warning shows. If a receiver's kind changed meanwhile, both people read what that does to the rule, and tick that they have, before it applies again.
- **Widening.** If an upgrade no longer knows a condition or a scope fact the rule names, or reads its fixture differently (a condition, or the ward, receiver, sending system or reason word), that part is dropped and the rule flagged for review; so is a near miss the rule now matches. It then matches more, never less, and stays so until a second person approves a new version: a later upgrade, a profile save, a resumption or a purged fixture never narrows it back. A fixture whose case was purged is checked by its words and frozen copy only, and the page and the Doctor say so. That keeps the brake on every case it caught, not the site's overall safety.
- **A receiver's kind.** A rule whose pattern reads the receiver's kind (`receiver_category`) depends on the site profile: changing a receiver's kind on the Site profile page, or adding, removing or renaming one, can take it out of the rule or bring it in, with no stored case to show it. A rule proved on a stored case of that receiver widens instead: the check after the save finds the case reads the kind differently, drops the kind from the rule and flags it for review. The review before the save names each such rule, the receiver, the two kinds and which of these happens, and Save waits for a tick that you have read it; `PUT /site-profile` refuses such a save without it (`409 kind_change_unread`, CONTRACTS 6.8, R19).
- **A rule that cannot be read.** An active rule whose stored row cannot be read, or that the recheck after an upgrade or a profile save cannot check, stops every write and closure on the site (the matcher answers error), since which cases it would catch cannot be told. The Doctor names it and the reason. If nobody can mend it, an IRIS administrator sets it aside from the terminal (`Shutter.Setup.SiteEntriesSetAside`): it is suspended, recorded and warned about, and the other rules apply again. A suspended rule that cannot be read is flagged and stops nothing.
- **The activation window.** The version check runs at dispatch (`InvalidReason`), so a resend whose check passed just before activation can still go, as with any catalogue update. A closure planned earlier is planned again on fresh evidence, and a case the rule matched is never closed without a person, a board a person convenes on it included. If the engine itself delivers the message, an outage closes, or an outage's resend settles, that is noted on the case and the case stays for the person; an outage's resend set holds the message with the rule's instructions. These read the case's record of the rule and match its stored evidence against the rules in force now, so a case whose evidence was collected before the rule was activated is held too, and so is one whose rules cannot be read. A case the rule matched once is never released automatically either: its write waits for a person's approval, and an incident's release of it stops.
- **Words.** A rule's words can reach a model; an NHS number check catches obvious identifiers, not all patient information.
