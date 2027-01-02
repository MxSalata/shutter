# Installing Shutter in a hospital

Shutter is an IRIS Interoperability production that recovers failed HL7 ADT deliveries: a failed message becomes a
case, the evidence is collected, a plan is checked by a deterministic gate and approved by a person or by the site's
policy, and the result is verified at the receiver through its API. A receiver's outage has a second path: at a receiver set up
for it, one approval has the engine resend the messages that never arrived, settled by the engine's delivery outcome and the
receiver's declared duplicate handling rather than verified at the receiver (section 11). This document is for the integration team that installs it beside
the productions a hospital already runs; the README's `./install.sh --replay` is the demo.

## 1. In one page

### What Shutter does at your site

| Your receiver | What a failed message becomes today |
| --- | --- |
| An API with state, receipt, capabilities and conditional writes, described in the site profile | ADT: a case, the evidence, a plan and the gate, then a resend once its checks pass, verified in the receiver's receipt and history (case recovery). Orders, results and documents: a case and a drafted email |
| MLLP or TCP with no API | Any message type: a case, the evidence, a diagnosis where the agents can run, and a drafted email. Never a resend from the case |
| An HL7 TCP receiver with a `watch` block and `engine_resend`, during an outage | Outage recovery (1.4.0): the messages that never arrived, any type, resent unchanged by the engine after one approval. Completed in the engine, as far as the declared `ack_level` and duplicate handling say; not verified at the receiver (section 11) |
| FHIR, or anything else that isn't HL7 | No case. The Shutter Forwarder logs a warning in the event log; the alert route passes the alert on and leaves a trace line only |
| Any receiver, a message over 2 MB | A warning in the event log and no case, except a document exception (section 9.10): the forwarder sends a qualifying MDM or report-carrying ORU as metadata only, so the 2 MB limit on a forwarded message doesn't apply to it and no copy is kept in Shutter. That limit is lifted and no more: a whole message posted to the intake is still refused over 2 MB |
| Any receiver, a transport ACK and then lost downstream | Nothing: Shutter doesn't hear of it (section 10). From 1.6.0 it can wait for an application that answers on a feed of its own, and say when an answer is late (section 9.9) |

A production review needs none of this configured. The drafted email is made when a person presses **Escalate to** its team on
the case page (`POST /api/shutter/cases/{id}/escalations` through the API); until then the case has no draft.

- **The demo install is not a hospital install.** The image loads the `iris-shutter` module with `demo=1`: demo
  users, the demo bed-management system (`Downstream.*`), the scenario player, a namespace-wide message purge, and
  `Shutter.Production` as the auto-start production.
- **Shape A, recommended: Shutter in its own namespace, the hospital's productions hooked in.** The hospital's
  productions keep their own processes and routes unchanged. A forwarder in each watched production hands Shutter a failed message over
  HTTP; Shutter stores its own copy, opens the case and records where the original lives.
- **Shape B: Shutter's items inside a production the hospital already runs**, in that namespace, through
  `Setup.InstallInto`. One production to look at, with Shutter's queues, settings and upgrades beside the hospital's.
- **Both start from a non-demo install** (`-Ddemo=0`): no demo users, no demo receiver, no credential of Shutter's, and no
  namespace-wide purge unless asked for. The feed, records and scenario items (`ADT In`, `ADT to Downstream`,
  `Downstream Out`, `ADT to Records`, `Records Out` and `Scenario Player`) are present but switched off in shape A (the
  installer disables them in `Shutter.Production`), and not added at all in shape B (`InstallInto`). A namespace made on IRIS for
  Health also gets a few things of the platform's own (3.1).
- **A new site install (`-Ddemo=0`) starts in shadow mode; the demo seeds recovery as enabled (`docs/CONTRACTS.md`, 18), so a demo install is not in shadow.** In shadow mode Shutter investigates and records what it would propose, and sends no rehearsal, recovery write, resend preview or outage resend, and no escalation or reminder email (unless the profile says `"notifications": {"shadow_delivery": "enabled"}`, which lets both go while recovery stays off); the hospital's ordinary feed goes on as before. An approver enables recovery by saving `"recovery": {"mode": "enabled"}` in the site profile, as a step of its own (section 5, step 9): the save releases no plan made before it and sends no escalation email held before it. Settings has "Stop Shutter recovery", for any operator or approver, and the shadow report (`docs/CONTRACTS.md`, 18).
- **A case at a receiver with no API is escalated, never resent.** A case resends only to a receiver whose site profile
  entry describes its API (state, receipt, capabilities and operations paths), and that write is verified in the
  receiver's receipt and history. A ward system that takes HL7 over TCP and keeps no receipts is investigated and
  escalated; the team corrects it by hand and marks the case handled. The one resend such a receiver can get is an
  outage's, through the engine (next point).
- **A receiver's outage is one incident (v1.1.0).** Give a receiver's profile entry a `watch` block and Shutter reads what the
  engine shows about its HL7 TCP operation, never the receiver, opens one outage for the time it is down, says what to do
  and whom to call, and closes it when every message has settled. Since 1.4.0, at a receiver whose entry says
  `engine_resend`, one approval has the engine resend the messages that never arrived, orders and results included
  (section 11, CONTRACTS 17.8). Each is settled by the engine's delivery outcome and the receiver's declared duplicate
  handling, not verified at the receiver, and **Stop Shutter recovery** and shadow mode hold it. A case never resends an
  order or result.

### A first look, in the trial, before you install

- **Goal:** see what a failed delivery gives your team as a case, before anything is installed. About ten minutes, in the
  [trial](https://shutter.mxsalata.com/), which starts on its own sign-in page (choose **Approver**, no password) and
  sends nothing to IRIS.
- **Steps:**
  1. Open the trial, choose **Explore on my own**, then **Technical** in the header (on a phone, **Detail: Plain**, then
     **Technical**): codes and UTC times appear beside the plain words.
  2. Open **Health**: the checks an installed Shutter runs on itself, as the recorded instance passed them.
  3. Open **Site profile**: under **Receivers**, each receiver the production feeds, with the category and the tier that
     decide what Shutter may do there.
  4. Open **Cases**, press the **Waiting for approval** tile (**Show**), then open **C-000002**.
  5. Open **1. What failed**: the operation and what the receiver answered (HTTP 503, `ward_unavailable`).
  6. Under **4. Gate and decision**, **At proposal, before the rehearsal** is already open in Technical: each check of the
     plan, with its result and reason code.
  7. Open the **Audit trail** tab: each step of the case, with its time.
- **Done when:** Health says every core check passed (7 of 7), and the gate at proposal says "Passed 10 of 10 applicable
  checks".
- **If it does not work:** a reload starts the trial afresh. On your own instance, the first case comes from
  `SELECT Shutter.Setup_OnboardTest('<namespace>')` once its namespace is onboarded (9.2 to 9.4), with nothing sent.

## Before you install: will it work here?

A report from this guide's list, for an instance with nothing of Shutter on it. It changes nothing on the instance but the two
classes it loads, which you delete afterwards. In a terminal on the server, as `_SYSTEM` or another user who can reach every
namespace, in `USER` or any namespace of your choice:

```objectscript
Do $SYSTEM.OBJ.Load("<repository>/src/Shutter/Util/Onboard.cls", "ck")
Do $SYSTEM.OBJ.Load("<repository>/src/Shutter/Util/SiteCheck.cls", "ck")
Do ##class(Shutter.Util.SiteCheck).Print()
Do $SYSTEM.OBJ.Delete("Shutter.Util.SiteCheck,Shutter.Util.Onboard")
```

`Print("PAS,PATHOLOGY")` looks only at the namespaces you name, and `Report` answers the same as JSON. With no name it looks at every
namespace with Interoperability on and a production. It says one of three things, with what it found by name and the section of this
guide that deals with it: **blocked** (a check fails: fix it first), **changes needed** (it can go here, with those changes), or
nothing found against it.

- **The instance:** the version and which package fits it, this user's rights, IPM, free licence units, the web server's port.
- **Each namespace:** Interoperability, the running production, the item named `Ens.Alert` (two of them, or the name `Site Alerts`
  taken, stops an apply; your own is renamed and still gets every alert first), default settings keyed to that name, and the
  categories its services name.
- **Each stock HL7 operation:** `AlertOnError`, `FailureTimeout` -1, `GetReply`, and how many messages failed there in the last seven
  days and how many were ADT, at most the newest 2,000. Only ADT to a receiver with an API can be resent.

**What it can't tell you:** whether a receiver has an API that meets the contract, what a green message means at that receiver
beyond its settings (9.9), and whether your database is on backed-up storage. It sends no message and calls no receiver. Once Shutter
is installed, the onboarding plan (9.1) goes further, and `SELECT Shutter.Setup_OnboardTest('<namespace>')` opens a first case with
nothing sent.

## 2. What an install creates

- **The package.** `iris-shutter` (the repository root, published on IPM) is the whole of Shutter for an InterSystems IRIS AI
  Hub build: the core, the demo receiver's classes, and the live agents with their tools, policies, schemas and knowledge
  bases. Its manifest requires IRIS 2026.3 or later with Interoperability (the organisers' line: the agents need the `%AI`
  package, which the early access builds 2026.3.0AI.154.0 and 2027.1.0AI.109.0 have and the public 2026.2 and 2026.3 have not), so
  `zpm "install iris-shutter"` on either early access build installs everything (the registry's latest published version, section 3.1) and an
  earlier version of IRIS refuses it. The public 2026.3 passes the manifest's version and fails later: the load compiles for a while and
  stops with "ERROR! Class '%AI.Agent', used by 'Shutter.Agent.Base:superclass', does not exist". Load the core there.
- **The core alone,** for a plain IRIS for Health Community 2026.2 or later that replays recorded agent runs, is the module
  `iris-shutter-core` in the repository's `core/` folder: loaded by path (`zpm "load <repository>/core"`), never published;
  the image build loads one or the other by what the base image has (`WITH_AIHUB`). Without the agents the gate, the
  catalogue and the policy path work, and the board replays recordings. CI runs it on 2026.2; for 1.6.1 it was tried on the public 2026.3
  too: installed with `zpm`, a scenario played and a namespace onboarded.
- **What the manifests run.** Both run `Shutter.Setup.InstallStatus(root, demo, production)`, and the full package then
  `Shutter.Setup.InstallAIHubStatus(root)` (the provider configuration, the knowledge bases, the agent mode, the publisher's
  web application). A failed install stops the load.
- **The parameters.** `demo` is empty by default: a first install, or a load after `zpm "uninstall iris-shutter"`, is then
  the demo, and an upgrade keeps the flag the instance holds (section 8). `zpm "load /path/to/module -Ddemo=0"` installs
  without the demo; `production` (empty by default) names a production of the site's own to install Shutter's items into
  instead (section 4), as in `zpm "load /path/to/module -Ddemo=0 -Dproduction=Your.Production"`.
- **A packaged install,** for a machine without internet: pack the repository's folder as it is, with `module.xml` at the top of the
  archive (`tar -C shutter -czf shutter.tgz .`), which is the form the registry serves, and load that file, `zpm "load /path/to/shutter.tgz"`. It
  carries the `knowledge/`, `fixtures/` and `www/` folders the install reads; IPM keeps the extracted module in its module root (its
  ModuleRoot setting, by default `<data directory>/ipm/iris-shutter/<version>/`), and `/shutter` serves `www/` from there. It needs IPM
  0.10.4 or later: 0.10.0 to 0.10.3 delete the extracted module when the install ends, so the install refuses them and says so; a load
  from a folder works on any IPM. An archive that `zpm "package"` writes of an installed module does not install: it holds the classes
  under `src/cls/`, where the module's first step does not find them. The core is loaded from its folder only.
- **On a plain instance** a load goes into the namespace you run it in (`USER` by default), and the demo install makes the
  rest itself: the `RECORDS` and `HOSPITAL` namespaces, the records system's web application and the hospital's production.
  It doesn't build the Second Parser's jar (below), so that item stays disabled and S25 is decided without its second
  opinion. `scripts/stock-install-check.sh` runs this path; CI runs it on 2026.2 with the core.
- **`zpm "uninstall iris-shutter"` (`iris-shutter-core` where the core alone was loaded) takes off everything the install and
  the onboarding added** (from 1.2.0), in every namespace, and
  stops no production of the site's: a site production Shutter went into is updated in place, keeps running, and its own
  alert item gets its name back. Every case, approval, incident and setting goes with it, so export what you must keep
  first. `SELECT Shutter_Util.Uninstall_Plan()` says what would go and changes nothing. It gives each watched namespace
  one line, its onboarding: under it go the items the apply added there, its two mappings and its credential; the user
  `shutter-fwd` and the Workflow role `Shutter Approvers` go too.
- **What the uninstall leaves:** it takes the global `^Shutter.AlertIntake` in each watched namespace and the embedding
  model's folder `<mgr>/shutter/.fastembed_cache` (about 87 MB), both listed in the plan. When Shutter was loaded into an
  existing namespace such as USER, the model sits in that namespace's database folder (`<mgr>/user/.fastembed_cache`),
  beside the site's database, and stays: delete it by hand. Users you made yourself, such as an approver, stay with Shutter's roles taken off: disable or
  delete them. The package manager stays in the namespace. A line that says it kept a receiver a person edited is about
  that namespace's onboarding; after the whole uninstall the site profile is gone with every other setting.
- **The uninstall refuses, changing nothing,** while a production it did not wire still names one of Shutter's classes (an
  item added by hand), since that production would not start once the classes are gone.
- **In a hospital's namespace the uninstall takes only Shutter's own** messages, log lines and productions: in a site's
  own production, a message to or from an item with a name Shutter also uses goes only when its session also holds one
  of Shutter's own messages, so the site's history stays. The
  package manager removes the module's whole `Hospital` and `Downstream` packages, so while that namespace holds a class of
  its own in either, the uninstall refuses, changes nothing and names the class: move it to a package of your own, then run
  the uninstall again.
- **If a step of the uninstall fails, it stops there** and names the step and the reason. The later steps, Shutter's
  configuration and its data stay in place, so running `zpm "uninstall iris-shutter"` again finishes the job.
  `Shutter.Util.Uninstall.Run()` also returns `stopped`: the step that failed, or empty when every step ran.
- **The uninstall refuses, changing nothing, when a namespace can't be read** for items that use Shutter's classes, and
  names each such namespace with the reason (it skips `%ALL`, a namespace whose database is dismounted, and one the
  configuration doesn't let anyone enter): make it readable to the user running the uninstall, then run it again.
- **Only `uninstall` and an explicit `zpm "iris-shutter clean"` run the uninstall,** so don't use `clean` on an instance
  whose cases you want. A `zpm "load"` over an installed release is an upgrade (section 8).

`Install` creates, in the current namespace, the folders under `<mgr>/shutter/`, the resources `Shutter_Operate`,
`Shutter_Approve` and `Shutter_Intake`, the roles `Shutter_Operator`, `Shutter_Approver`, `Shutter_WebApp` and
`Shutter_Forwarder`, the Workflow role "Shutter Approvers", the seeds, the web applications `/api/shutter` and
`/shutter`, the daily task "Shutter retention", the task "Shutter case reminders" (every 15 minutes; it sends nothing until
the site profile turns reminders on), the default settings, and `Shutter.Production`, started as the
auto-start production. The operator, approver, demo, judge and forwarder roles are granted SQL SELECT on Shutter's schemas
(`Shutter_Store`; all but the forwarder also `Shutter_Index`, `Shutter_Msg`, `Shutter_Bridge` and `Ens_Config`, and the one table outside Shutter's schemas the cases list reads, `Ens.MessageHeader`; the uninstall revokes it): the API
reads without privilege checks, but a cached query that has to be compiled again in the caller's process is checked
as the caller. Once the demo hospital is installed, the operator and approver roles also read its databases. With `demo=1` it also creates the demo users, the demo receiver's resource, role, user and
`/downstream/api`, the `DownstreamAPI` credential and the feed and demo items, and the test FHIR server: the resources
`FHIRFacade_API` and `FHIRFacade_Admin`, the role `Shutter_FHIRFacadeClient`, the user `fhir-client`, the web application
`/fhir-facade/r4` and the `FHIRFacade` credential. For scenario S35 a demo install also places the four FHIR items with
that credential, adds the receiver entry `FHIR Ward Out` to the demo's stored site profile, and records a proof for it,
measured in process against the test FHIR server while the demo is installed. A site install (`demo=0`) does none of
these: a site places the FHIR items with the steps of section 12.

Environment variables read when the installer runs. Eleven of them, `SHUTTER_LIVE`, `SHUTTER_LIVE_SCENARIOS`, `SHUTTER_DEMO_PORTAL`,
`SHUTTER_DAILY_BUDGET_USD`, `SHUTTER_JUDGE_BUDGET_USD`, `SHUTTER_DEMO_BUDGET_USD`, `SHUTTER_DEMO_BUDGET_PERIOD`,
`SHUTTER_PROVIDER_TIMEOUT_SECONDS`, `SHUTTER_PUBLIC_DEMO_PASSWORD`, `SHUTTER_TRACE_PASSWORD` and `SHUTTER_JUDGE_PASSWORD`, are also
applied every time `Shutter.Production` starts (`Shutter.Setup.ApplyEnvironment`, from the production's `OnStart`, which reads exactly these), so in the
image they travel as container environment from `.env` through `docker-compose.yml`, need no build argument (a password in a
build argument would sit in the image's history), and a change takes effect on the next `docker compose up`; a variable that is
empty leaves the instance's setting as it is. `SELECT Shutter.Setup_ApplyEnvironment()` applies them by hand, for an instance
whose production is a site's own (shape B). The provider's four, `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `SHUTTER_PROVIDER` and
`SHUTTER_MODEL`, travel the same way: the aihub module's install reads them, and so does the production's own start, apart from
`ApplyEnvironment`. The others are read once, while the image is built: the purge, the message days and
the escalation days as build arguments, and `SHUTTER_DEMO_PASSWORD` as a BuildKit secret (`docker-compose.yml` sources it from
the environment or `.env`; a plain `docker build` passes `--secret id=shutter_demo_password,env=SHUTTER_DEMO_PASSWORD`), so
neither the build log nor the image's history carries it; the build needs BuildKit, the default builder since Docker 23
(`DOCKER_BUILDKIT=1` before that). Unset, the default applies:

| Variable | Meaning |
| --- | --- |
| `SHUTTER_DEMO_PASSWORD` | The demo users' password (default `shutter`); demo only. |
| `SHUTTER_PUBLIC_DEMO_PASSWORD` | When set, the user `demo` exists with the role `Shutter_Demo`: reads, reinvestigates, approves and asks, and runs the scenarios (since 1.4.4) from their recordings only, with no model call and nothing counted against the budget; it can neither reset the scenarios nor save the site profile, the library or a schema. For a public demo; no default. Before anybody on the internet can reach the demo, change the passwords everybody knows too: `.env.example` says which and how, above this variable. |
| `SHUTTER_TRACE_PASSWORD` | When set, the user `demo-trace` exists with the role `Shutter_Trace`: the Visual Trace and the messages in the Management Portal, read only. No default. |
| `SHUTTER_JUDGE_PASSWORD` | When set, the user `judge` exists with the role `Shutter_Judge`: the public demo's role plus the live agents (live questions, convening the board) and, since 1.4.3, running the scenarios (`Shutter_Scenarios`, one run at a time), under the model budget and the judge's share. It cannot reset the demo or purge its store (`Shutter_ScenarioReset`, the operator's and the approver's). No default. |
| `SHUTTER_JUDGE_BUDGET_USD` | Each user's share of the day's model budget in US dollars (CONTRACTS 9): a user's live run is admitted only while their spend today, their runs in flight and the run's estimate stay within it, else refused `budget_exhausted`. With nothing of theirs spent or in flight, one run is admitted even when its estimate alone is over the share. Empty or 0: no share, the day's cap alone. |
| `ANTHROPIC_API_KEY` | Anthropic's API key, for live agents on the AI Hub edition. The install puts it in the IRIS wallet as the secret `Shutter.Anthropic` and writes the Config Store configuration `AI.LLM.Shutter`, which names the secret by reference; the key is never written to the data volume or a log. With `OPENAI_API_KEY` empty too, the install configures none and the agents replay recorded runs. At every start the production writes the configuration again when the key or the provider changed, or when the instance lost the secret or the configuration (a container recreated on the same volume). |
| `OPENAI_API_KEY` | OpenAI's API key, in Anthropic's place: the secret is `Shutter.OpenAI`, and `AI.LLM.Shutter` names AI Hub's `openai` provider. Read as `ANTHROPIC_API_KEY` is. Not yet measured through the install: every evaluation figure is on Anthropic. **The day's cap and the users' shares do not limit OpenAI runs until they are priced:** the price list holds Anthropic's models only, so a run on OpenAI's model records no cost, shows none on the Costs page, and `SHUTTER_DAILY_BUDGET_USD` and `SHUTTER_JUDGE_BUDGET_USD` do not count what it spends. Keep a spending limit at the provider. The install's provider line says so (`unpriced`). On AI Hub build 109 OpenAI's newer models refuse the runner's `max_tokens` (`docs/readme/another-provider.md`). |
| `SHUTTER_PROVIDER` | `anthropic` or `openai`: the provider to configure. Empty: the one whose key is set, Anthropic when both are. With `openai`, the day's cap and the users' shares do not limit its runs until they are priced (see `OPENAI_API_KEY`). A provider named with its own key empty, or any other name, configures nothing while a key is set: the install fails and says why, and a start logs a warning and leaves the instance as it was. The other provider's key is never used in its place. One provider at a time: configuring one removes the other's secret from the wallet. |
| `SHUTTER_MODEL` | The model for live agents. Empty: `claude-opus-5-5`, or `gpt-4.1` on OpenAI, the model the board was run on by hand. A name that is plainly the other provider's (one beginning with the family of the other provider's default model, `claude-opus-5-5` on OpenAI, `gpt-4.1` on Anthropic) is refused. It is applied when the provider configuration is written, so a change of the model alone takes effect after `SELECT Shutter.Setup_ClearProvider()` and a restart of the production. An agent item's own `Model` setting wins over it. |
| `SHUTTER_PROVIDER_TIMEOUT_SECONDS` | The bound on one model call (CONTRACTS 6.6): the seconds the provider's HTTP client waits for a reply before the call fails, 10 to 600; default 120. Applied at every start of the production, like the budget. |
| `SHUTTER_DAILY_BUDGET_USD` | A cap in US dollars on what the agents' live runs may spend per day (00:00 to 00:00 UTC; CONTRACTS 9). A run is admitted only while the day's spend, the runs in flight and the run's estimate stay within it (with nothing spent or in flight, one run is admitted even when its estimate alone is over the cap); otherwise it is refused with `budget_exhausted`: a case the catalogue gives to the board or a person goes to a person with no plan, and others take the rules path, where the gate still judges the resend. Empty or 0: no cap. It does not limit runs on a model with no price, OpenAI's included: see `OPENAI_API_KEY`. |
| `SHUTTER_DEMO_BUDGET_USD` | The budget the public demo's banner shows (what its owner spends on live runs), a figure in US dollars; it may be enforced outside Shutter while `SHUTTER_DAILY_BUDGET_USD` guards a burst. Unset, the banner shows the cap. Applied at every start of the production. |
| `SHUTTER_DEMO_BUDGET_PERIOD` | The period of that figure, `day` or `hour` (default `day`). Applied at every start of the production. |
| `SHUTTER_LIVE` | `1` turns on the live hospital (CONTRACTS 4.4): the demo hospital plays one of Shutter's scenarios every 7 minutes with fresh patients at present times and real faults, and sends an ordinary message a minute between stories, and the shipped profile's tier 2 single chains wait for an approval, so visitors have a case to approve. Demo only; off by default. `SELECT Hospital.Setup_SetLive(1)` in the HOSPITAL namespace switches it later. |
| `SHUTTER_LIVE_SCENARIOS` | The live hospital's rotation, scenario ids in order (default `S2,S8,S1,S23a,S3,S24,S15`; S11 is left to the storm and to a run on demand). `default` or unset keeps the player's own setting. Applied at every start of the production. |
| `SHUTTER_DEMO_PORTAL` | `1` makes the Management Portal read only at every start of the production (CONTRACTS 12 and 14.5: the portal applications lose their MatchRoles and require `Shutter_Portal`, which only the trace role holds), since that hardening lives in the instance, not the kept data, and a recreated container would come back with the portal open. It also makes a signed-in web session last 120 s without a request instead of 900 (1.2.0), so the Community licence's 8 connections are not held for long by tabs already closed: 8 or more sign-ins within 2 minutes without signing out still lock the portal, until about 2 minutes after the last of them (or a container restart). For a public demo; leave it unset on a local install, where the approver's "In IRIS" links rely on the portal as IRIS made it. |
| `SHUTTER_MESSAGE_PURGE` | `1` creates the daily task "Shutter message purge" (`Ens.Util.Tasks.Purge`, every message type in the namespace). On by default in the demo, off otherwise: only a namespace that holds nothing but Shutter should purge this way. |
| `SHUTTER_MESSAGE_DAYS` | Days the purge keeps (default 90). |
| `SHUTTER_ESCALATION_DAYS` | Days after a case closes (a case counts as closed from when it is blocked, escalated or failed, even if nobody has acted on it yet) before the daily task "Shutter retention" removes the text of its escalation emails (the hospital number, the NHS number and the date of birth) and their `.eml` files; the rows stay with their digest, recipients and who sent them. Default: `SHUTTER_MESSAGE_DAYS` (90); `0` keeps them. An instance upgraded in place runs the default, 90, until the task's `EscalationDays` is changed in the Task Manager. |

The production's name comes from `^Shutter.Config("production")`, which `InstallInto` records (default
`Shutter.Production`); the health report (`GET /api/shutter/health`) and the readiness report (`Shutter.Setup.Doctor`)
read it.

**The Second Parser** (CONTRACTS 6.7) is a Java component: the production item "Second Parser" runs HAPI through PEX to give a
second opinion on a message IRIS cannot read. The Docker image builds it (`pex/build.sh`: the jars from Maven Central with
pinned SHA-256 checks, compiled against the IRIS image's own PEX framework jar and JDK into the manager directory's
`pex/`, outside the data volume; the step never fails the image, it skips with the reason where something is missing). On an instance you
install by hand, run `pex/build.sh` once on the server, as a user who can write to `<mgr>/pex`, with a JDK 11 or later (`javac`
and `jar`, not only a Java runtime), `python3`, `sha256sum`, a route to Maven Central and an IRIS that carries its PEX Java framework under `IRIS_HOME/dev/java`;
where IRIS isn't in `/usr/irissys`, set `IRIS_HOME` (where the script looks for that framework) and give the script `<mgr>/pex`
as its one argument. By default it exits without an error and says why when it skips (`PEX_STRICT=1` makes a skip exit 1), so
a missing tool leaves no jar and no failure. Then run the install again or enable the item;
without the jar the install leaves the item disabled, the evidence carries no second opinion and the Doctor's `second_parser`
says so. Nothing else depends on it.

## 3. Shape A: Shutter in its own namespace

**3.1 The namespace.** Before the module is loaded nothing of Shutter's is on the instance, so load the one class that makes
a namespace first, from a namespace that has no Shutter in it (USER on a stock instance), and make it there (`$SYSTEM.OBJ.Load("<module>/src/Shutter/Setup.cls", "ck")`, then
`Write ##class(Shutter.Setup).CreateNamespace("SHUTTER")`): its database goes under `<mgr>/shutter/`; a site that wants the
data on storage the trust backs up makes the namespace and its database in the Management Portal instead, with
Interoperability on. `src/Shutter/Installer.cls`, as the image uses it, also makes the demo's namespaces, so it is not for a
site. `Shutter.Setup` is needed there only to make the namespace, so the block below deletes the copy in the namespace you
started from (the install puts its own in `SHUTTER`); started from a namespace that already holds a Shutter install, it would delete that install's setup class. IPM (`zpm`) is per namespace, and a stock IRIS for Health image has no
`zpm` command and IPM's classes only in `HSLIB` and `HSSYS`: load `vendor/ipm/zpm-0.10.10.xml` in the new namespace with
`$SYSTEM.OBJ.Load`. Load the module with `-Ddemo=0`: `Shutter.Production` starts with its feed, records and scenario items
disabled (the six named in section 1), so it has no feed of its own until the intake route or the site's own items bring it
one. **Load only in the namespace made for Shutter.** A load in a namespace running another production is refused and says
so, since starting `Shutter.Production` there would stop it; name that production (`-Dproduction=...`) for shape B. On IRIS
for Health, making the namespace also adds the platform's own web applications under `/csp/healthshare/shutter` (`bulkfhir`,
`bulkfhir/api` and `services` below it) and an `HS_Services` credential; they are not Shutter's.

**From the registry.** The IPM in `vendor/ipm` starts with no registry, so `zpm "install iris-shutter"` answers "No repositories are configured and enabled in this namespace" until you run `zpm "repo -reset-defaults"`. `zpm "install iris-shutter"` installs the latest version published on the registry, which can be behind this repository: on 14 Nov 2026 it served 1.4.6, and on 8 Nov 2026 it still served 1.1.1, which has no uninstall and no `Uninstall_Plan` (both are 1.2.0's). `zpm "list"` shows the version installed; for the exact version of a clone, use `zpm "load <module> -Ddemo=0"` instead. `zpm "load"` from a clone doesn't need the registry. For a hospital, install with the demo switched off, as below; without `-Ddemo=0` either command installs the demo, with its users and well-known passwords. The same commands without `-Ddemo=0`, a demo install, took about 2.5 minutes on clean 154 and 109 containers on 7 Nov 2026, and started `Shutter.Production` and `Hospital.Production`:

```
Do $SYSTEM.OBJ.Load("<module>/src/Shutter/Setup.cls", "ck")
Write ##class(Shutter.Setup).CreateNamespace("SHUTTER")
Do $SYSTEM.OBJ.Delete("Shutter.Setup")
zn "SHUTTER"
Do $SYSTEM.OBJ.Load("<module>/vendor/ipm/zpm-0.10.10.xml", "ck")
zpm "repo -reset-defaults"
zpm "install iris-shutter -Ddemo=0"
```

`repo -reset-defaults` prints IPM's own warning about `-password`; the command passes none and the public registry needs none. An install from the registry or by path builds no Second Parser jar (section 2).

**Playing the scenarios from a terminal, on a demo installed by hand.** The web app plays them with nothing more to do. `tests/e2e/scenario_check.py` also reads the demo receiver as `_SYSTEM` / `SYS`, and on a stock image `_SYSTEM` still has its password-change flag set, so that read is refused (HTTP 401) and each scenario reports `DIFFERS ... downstream None None: the downstream system holds None None, ...`, for example `expected admitted WARD-B` for S2, though the cases themselves ran as designed. The Docker image (`iris.script`) and `scripts/stock-install-check.sh` clear the flag; a load by hand does not. On a demo instance only (the call clears the flag for every user), run in `%SYS`:

```
Do ##class(Security.Users).UnExpireUserPasswords("*")
```

Then `python3 tests/e2e/scenario_check.py --url http://localhost:52773 --approve S2 S3 S8` plays three scenarios as the demo's `operator` and `approver` (password `shutter`, or `SHUTTER_PASSWORD`), so it needs the demo: a `-Ddemo=0` install has neither user.

**3.2 The hook.** A failure reaches Shutter through `POST /api/shutter/intake`. The caller signs in with HTTP Basic
authentication as a user holding `Shutter_Forwarder` (the resource `Shutter_Intake`), sends the header
`X-Requested-With: Shutter`, and the body:

```json
{"source": {"namespace": "HOSPITAL", "production": "Hospital.Production", "route": "PAS In", "header_id": "123"},
 "receiver": "Downstream Out",
 "failure": {"kind": "delivery_failed", "text": "...", "outcome": "unavailable", "http_status": 503,
             "reason_code": "ward_unavailable"},
 "message": "<the HL7 text, segments separated by carriage returns>",
 "schema_category": "2.5.1"}
```

`kind` is `delivery_failed`, `rejected`, `uncertain_outcome` or `unmappable`; `outcome` is `unavailable`, `error`,
`uncertain`, `rejected` or empty; `schema_category` is optional (2.5.1). The answer is 202
`{"caseId": "C-000012", "state": "...", "opened": true}`, 400 `bad_request` (not a JSON object, no message, an unknown
kind), 401, 403, or 503 `no_service` when the production is not running. Shutter stores its own copy of the HL7
message, so the evidence, the model view and the index work as in the demo, and the case carries `SourceNamespace`,
`SourceProduction`, `SourceRoute` and `OriginHeaderId`.

The forwarder, `Shutter.Intake.Forwarder`, is a business operation for the watched production: its adapter settings
name Shutter's server, port, URL (`/api/shutter/intake`), SSL configuration and the credential of a user holding
`Shutter_Forwarder`. Section 9 adds it, the alert intake and everything they need for you. The hospital's HL7 process calls it on a failed delivery with the failed message's header id, the
receiver's item name, the outcome and the receiver's answer; the class documents the call.

The alert intake needs no change to the hospital's own code. `Shutter.Intake.AlertProcess`, added as the watched
production's `Ens.Alert` item (the name the engine sends its alerts to), receives every alert an item raises and passes
it first to `PassTo`, the site's own alert consumer renamed (all but the consumer's own alerts, which would loop), so Shutter adds to the production's alerting and never
replaces it. For an alert from one of its `Receivers` whose session holds an HL7 message, it hands that message to the
forwarder (`docs/CONTRACTS.md`, section 11).

**3.3 The index.** Shutter's exact index (the "HL7 Index" item) is per namespace: in SHUTTER it covers the messages
Shutter stores, so a case's timeline shows what the intake brought. An index of a watched production's whole feed,
readable from SHUTTER, is not in this version.

**3.4 The receivers.** Each system Shutter should recover is a receiver entry in the site profile: its name (the
production item that delivers to it), tier, what it takes (cancels, merges) and its API paths. For a system with no API,
such as a plain MLLP receiver, declare its `features` all false and leave `api` out. There is then no read-back, no
receipt lookup and no resend from a case: the gate blocks any write, and the case holds the evidence and the reason nothing was
sent. Nothing goes out by itself: a person reads the case on the Cases page, and its page drafts the email for the team
that owns the system. A receiver you do give an API needs a connector of its name in Shutter's production and the credential
it signs in with (section 9, "Giving a receiver its API"). A resend needs that receiver to offer conditional writes, receipts, a readable history and dry runs. With no history there is no resend (`HISTORY_UNSUPPORTED`), since a move made outside the feed wouldn't show and the verifier reads the operation there; and a receiver that offers one must send `history` as an array on every encounter read, an empty one included, or each case reads it as unknown (`HISTORY_UNREADABLE`). Shutter checks that receiver's answers against the interface contract: a 200 or 404 on a read counts only with the contract's own fields, a 200 on a write only with its receipt, and a receipt closes a case only if it holds the message's own digest, ward and bed. If your receiver answers another way, cases stop for a person saying the receiver could not be read. Look at what it sends, and keep the check on while you and the supplier compare its answers with the contract on a test endpoint. Setting `"strict_answers": false` on its entry reads its answers on their status alone and skips the content checks, among them the comparison of a receipt with the message before a reconcile: a weaker contract, not a routine fix for a blocked case. On a site install a receiver the profile does not name at all
reads as one with no API: nothing is resent to it. `tests/e2e/plain_receiver_check.py` plays this on a stock `EnsLib.HL7.Operation.TCPOperation`,
down and answering AE.

**3.5 Security and operations.** Only holders of `Shutter_Forwarder` can open cases; the web application keeps its
roles. **Give that password an integration credential's care.** A forwarder sign-in can open a case for any receiver,
whichever namespace it is stored in: the source, the receiver and the failure in `POST /intake` are the caller's own word. An automatic release
(section 9.6) therefore checks them: the named namespace must hold the named header, its message must be the text received and its session must have gone to
that receiver; otherwise a person approves, and the case says "Source not verified". This does not stop a genuine message being posted again. A forwarder on another
instance can't be checked: set `feed.prove_origin` to false in the site profile to release its cases by policy anyway, and then a forwarder sign-in can cause a write with no
approval. One user per namespace does not change this, since nothing ties a user to a namespace. The case's notes name the user who posted. Escalation mail goes through the `Escalation Mail` operation's `SMTPServer` setting; unset, it writes `.eml`
files under `<mgr>/shutter/out/mail`. The daily task "Shutter retention" removes the text of each escalation email
and its `.eml` file `SHUTTER_ESCALATION_DAYS` days after the case closed (section 2); the row stays with its digest,
the recipients and who sent it. A case the workflow left in a working state (after a container killed in the middle of its
work) is noted when the production starts, and an approver abandons it with `POST /cases/{id}/abandon` once nothing of
its workflow has moved for `abandonAfterMinutes` (15 by default; 409 `busy` while something has).

**3.6 The production review.** `POST /api/shutter/production-reviews` (an operator's; CONTRACTS 13; an empty body reviews Shutter's own production, so name `namespace` and `production` for a site's) runs on request
only, never at the production's start, in the Doctor or on a timer: one read-only pass over a production's effective
settings, event log errors and failed messages over a window of 1 to 90 days, tied to the cases Shutter opened for it.
It runs in a production job (the Case Review item), so it reads the production, the watched namespace and the message
purge task in `%SYS` as the production's own user, not as the signed-in caller, and it needs nothing configured: the
targets are Shutter's own production and every watched one Shutter knows (`GET /api/shutter/production-reviews/targets`),
each read in its own namespace, as the demo hospital's `Hospital.Production` is read in HOSPITAL. It changes nothing in
a production; a person applies any change in the Management Portal. Marking a finding intended, an accepted risk or a
false positive is an approver's annotation (`POST /api/shutter/production-reviews/{id}/annotations`), bound to the
finding's exact value: it reopens when the value moves, when it expires or when an approver revokes it.

**The worked example: Hospital PAS.** The demo image carries a second, tiny production in its own namespace, the
hospital's side of shape A: an HL7 service (`PAS In`), a delivery (`Downstream Out`) that fails, and the forwarder. Its
failures appear as cases in Shutter's own production in SHUTTER, each recording where the original lives; nothing in
that production is stopped, purged or rerouted. Since 1.4.6 it also carries a results route, three items in the category
Lab: `Lab In` (a feed with no job), `Lab Results Out` (a stock HL7 TCP operation, which `Ens.Alert` hands to Shutter) and
`Results System In`, a stand-in for a results system inside the same instance that answers each result and files
nothing. They talk over one port on the loopback interface, 7650 by default (`^Hospital.Config("labPort")`, written as a
default setting), where the stand-in listens on 127.0.0.1 only and which nothing publishes. On a demo install whose site profile is still the seed's, the hospital's install adds the
receiver `Lab Results Out` to the profile (`orders_results`, watched for outages, `engine_resend`, `ack_level` commit,
`duplicates` unknown) as one new version. The Scenarios page's two pathology paths play through it (CONTRACTS 4.5): two
more production jobs, and no new user, role, resource, credential or environment variable. For scenario S35 it also
carries a ward feed whose HL7 link is down: `FHIR Ward In`, a file service, and `FHIR Ward Out`, a stock HL7 TCP
operation on a loopback port where nothing listens, which `Ens.Alert` hands to Shutter; the demo's site profile describes
that receiver as a FHIR R4 server (section 12).

## 4. Shape B: Shutter's items inside an existing production

Load the module's classes into the production's namespace without the demo installer
(`$SYSTEM.OBJ.LoadDir("/path/to/module/src/", "ck", , 1)`), then
`SELECT Shutter.Setup_InstallInto('Your.Production', '/path/to/module/')`, with your site's own production name in
place of `Your.Production` (not the demo's `Hospital.Production`). It refuses an empty or unknown production name, a name in the
`Hospital.`, `Downstream.` or `Shutter.` packages (Shutter's own demo classes), and
then:

- records the name in `^Shutter.Config("production")` and runs the namespace-level parts of a non-demo install (no
  demo users, no demo receiver, no credential, no message purge: the trust's own purge rules stand);
- adds Shutter's recovery, index, intake and board items to the production when it has none of that name, each as
  `Shutter.Production` defines it (the agent operations when their class is compiled); never the feed or demo items;
- writes the default settings keyed to that production (the receiver's address goes to Shutter's own items, not the
  trust's), saves the definition and, when the production is running, calls `Ens.Director.UpdateProduction()` so it
  takes the items without a stop; a stopped production is left for the site to start.

It never stops a production and never changes the auto-start production; run again after an upgrade, it adds the
items that are new. The hook is in-production: the hospital's HL7 process sends `Shutter.Msg.CaseIntake` to "Case
Workflow", or the forwarder posts to the same instance's intake route. The `HL7 Index` item's `Routes` names the
trust's HL7 services.

## 5. The steps for the integration team

Shape A:

1. On the integration server, create the SHUTTER namespace with its data database on backed-up storage.
2. On an AI Hub build, `zpm "install iris-shutter"` with `-Ddemo=0`, or `zpm "load <repository> -Ddemo=0"` by path (the provider
   key in the environment); on a plain 2026.2 or 2026.3, `zpm "load <repository>/core -Ddemo=0"`. IPM goes in that namespace first (3.1).
   Check `/api/shutter/health`. That route says the production runs; its `mode` is the scenario run mode (`board` unless
   changed), not the recovery mode, so it stays `board` on a site install that is in shadow mode. To see the recovery mode, read
   the banner "Shadow mode." on any page of the web app, or `GET /api/shutter/recovery-control` signed in as an operator or approver (so from
   step 3 on), which answers `"mode":"shadow"`, or in `SHUTTER` run `Write ##class(Shutter.Util.RecoveryControl).Mode()`, which
   answers `shadow`. These installs are checked on IRIS for Health only (Community 2026.2 and 2026.3 for the core; AI Hub builds 154
   and 109 for the whole package); plain InterSystems IRIS has not been tried. An IPM install builds no Second Parser jar: to
   have that item, run `pex/build.sh` on the server and then the install again (section 2).
3. Map the trust's users to `Shutter_Operator` and `Shutter_Approver`; add the approvers to the Workflow role; create
   the forwarder's user with `Shutter_Forwarder` (9.3 does). An operator escalates a case (the escalation is the sign-off),
   marks it handled once the team has corrected the systems and starts a production review (3.6); an approver also
   approves plans and incident releases, saves the site profile, changes the agent library and marks a review's
   finding intended. A trust that wants only an approver to close a case handled
   by hand answers yes to "Closing a case by hand needs an approver" in the site profile
   (`approvers.close_needs_approver`). Shutter checks the role of whoever closes the case, not that a second person
   does: an approver may escalate and close the same case. An approver who decides in the Management Portal's Workflow
   inbox presses **Accept**, reads the task's message and its form (the plan it releases, read-only: the exact action, the
   plan's digest, the evidence, the rehearsal and the versions) and presses **Approve**, with nothing to paste: the task
   was bound to that plan on the server when it was made, and if the plan, the case, the evidence, the receiver, the
   policy, the site profile or the catalogue has moved since, the approval blocks the case with nothing written (the
   recovery is a reinvestigation); the web application names the digest for them. Whoever approves must hold `Shutter_Approve` and be a member of the Workflow role
   "Shutter Approvers". The role check is the last one an approval meets, so a holder outside the role is refused (403) only
   when the approval gets that far: the case must be awaiting approval (otherwise 409 `wrong_state`), the request must carry the
   plan's current digest and the case's current version (otherwise 409 `stale_version`), and recovery must be enabled (in shadow
   mode or stopped, an approval answers 409 `recovery_shadow` or `recovery_stopped` first). A new site install is in shadow mode
   until step 9, so check the Workflow role in the test environment once recovery is enabled there (step 8), not before.
   From a terminal, the users are made in `%SYS` (`Security.Users` is a `%SYS` class: from `SHUTTER` the call answers
   `<CLASS DOES NOT EXIST>`), and the Workflow membership in `SHUTTER`, for each approver, so the block switches namespace
   between them; replace `<password>` with the user's own password. `Shutter_Operator` makes an operator, with no Workflow
   lines. Make the forwarder's user with [9.3](#9-onboarding-several-namespaces), not with this call: 9.3 also stops its
   password expiring, which a lapsed one would turn every forward into a refused one:

   ```
   Set $NAMESPACE="%SYS"
   Set sc=##class(Security.Users).Create("jsmith", "Shutter_Approver", "<password>", "J Smith", "SHUTTER", "", "", 0, 1) Write $SYSTEM.Status.GetErrorText(sc),!
   Set $NAMESPACE="SHUTTER"
   Set sc=##class(EnsLib.Workflow.UserDefinition).CreateUser("jsmith", "J Smith") Write $SYSTEM.Status.GetErrorText(sc),!
   Set sc=##class(EnsLib.Workflow.RoleDefinition).AddUserToRole("Shutter Approvers", "jsmith", 1, "Approver") Write $SYSTEM.Status.GetErrorText(sc),!
   ```

   Each `Set sc` line prints nothing when it worked (the trust guide's
   [section 2](readme/integrating-at-your-trust.md#2-install-beside-the-production-without-the-demo) has the same calls).
4. Fill in the site profile (the web application's questionnaire): receivers, tiers, what each takes, API paths or
   none, the policy per tier, teams and mailboxes, and the mail domains they must lie in (`mail.allowed_domains`: every
   team mailbox and every address a person types must be one bare address in one of those domains or under one; with
   no domain set no email can go, and a profile that names a team mailbox without one is refused, so replace the
   shipped `example.nhs.uk` with the trust's; a profile saved before this rule that names teams and no domains sends
   nothing until an approver saves the list), the feed's time zone, `merges: forbidden`.
5. Set the `Escalation Mail` operation's SMTP server: every email goes through it. For a server that wants TLS, create a TLS/SSL configuration for a client in the
   Management Portal, with your authority's certificate and the server's certificate verified, and put its name in `SSLConfig`: as it is for TLS from the first byte (usually
   port 465), with a `*` behind it for STARTTLS (usually 587). Set `SSLCheckServerIdentity`, so that the certificate must also name your server, and put the sign-in in
   `Credentials`. When the server's certificate, its name or the sign-in is wrong, nothing is sent, the case or the notice says so, and the event log has the reason. Reminders for cases left open use the same server, and are off until the site profile's question 15 turns them on (`docs/CONTRACTS.md`, `reminders`).
6. Onboard each watched namespace (section 9), which adds the forwarder and the alert intake. If your own process delivers
   and you want it to report failures itself, call the forwarder from it on a failed delivery. With the site profile's "prevent failures" on (section
   7): where a routing engine routes the feed, set its `Validation` (`dm`) and its `BadMessageHandler` to the forwarder
   item, and the forwarder's `HeldReceiver` to the receiver it feeds, so a message the engine cannot read against its
   schema reaches Shutter as a held case instead of sitting in a bad-message queue; where your own process delivers, have
   it check `Shutter.Util.Schemas.Known` on each message's category and send an unknown one to the forwarder as
   `Shutter.Intake.Forwarder.ForwardFor` builds it, as the demo hospital's `Hospital.Process.PASToDownstream` does.
7. Replay a known failure in a test environment: a case opens in SHUTTER, the evidence shows the message and the
   receiver's state, and the escalation draft names the right team.
8. Before enabling recovery, test in the test environment. Until recovery is enabled the install stays in shadow mode
   (section 1), and a site that only investigates can stay in it. Run the
   [receiver conformance kit](https://github.com/MxSalata/shutter/blob/main/docs/receiver-conformance.md) against each
   receiver's test endpoint: it reports what that endpoint demonstrated and enables nothing. Then test the stop. In the
   test environment only, enable recovery as step 9 does, then replay a failure whose plan waits for approval (step 7):
   a plan made before the enable is void already. With that plan waiting, press **Stop Shutter recovery** in Settings. The plan can no longer be
   approved and nothing is sent, and at a receiver with `engine_resend` an outage's resend can't be approved either.
   Clearing the stop takes an approver and releases nothing: reject the plan and reinvestigate the case. The pilot pack has
   [a stop drill](https://github.com/MxSalata/shutter/blob/main/docs/pilot/07-stop-and-withdraw.md). The repository's own
   boundary scripts, `tests/e2e/boundary_check.py` (the approval attacks) and `tests/e2e/shadow_pilot_check.py` (counting what
   reaches a receiver in shadow mode), run on a throwaway Docker demo of the same release, not on an instance anyone else uses:
   `shadow_pilot_check.py` changes the demo and restarts it (it takes the container's name, `--ctr`, and needs the docker CLI),
   and `boundary_check.py` resets the receiving system on every run. They sign in as the demo's `operator` and
   `approver` and play scenarios against the demo receiver, so on a `-Ddemo=0` install they stop at the first sign-in
   (`sign-in as operator failed: HTTP 401` from `boundary_check.py`; `shadow_pilot_check.py` prints `sign-in as operator: 401 ...`). On the site install, check the refusals through the REST API as step 3's users.
   An operator's `POST /cases/{id}/approvals` is 403 ("This needs Shutter_Approve"). With recovery enabled in the test
   environment and a plan waiting, an approval (with the plan's digest and the case's version) from an approver who is not in the
   Workflow role "Shutter Approvers" is 403 too (step 3). `PUT /site-profile` and
   `POST /recovery-control/clear` need `Shutter_Configure`: 403 for an operator. `GET /recovery-control` says `shadow`. A case
   posted to `POST /intake` sends nothing: it ends escalated ("Shadow observation: nothing sent.") or, at a receiver Shutter
   cannot read or that has no API, blocked, and `GET /shadow-observations` counts what it would have proposed.
9. Enable recovery, as a step of its own and only once you mean Shutter to write to a receiver: an approver turns on
   **Enable recovery** on the Site profile page (question 14) and saves the profile through the page's review, which
   stores `"recovery": {"mode": "enabled"}`. The switch alone changes nothing until the profile is saved. A plan
   made before that save is not released: reject it and reinvestigate the case. Nor does the save send an escalation
   that shadow mode held: one a person sent in shadow mode reads Not sent until a person sends it again. A site
   that wants escalation and reminder email while still in shadow mode sets
   `"notifications": {"shadow_delivery": "enabled"}` in the profile's JSON (`docs/CONTRACTS.md`, 18).
10. Watch the first weeks on the Settings and costs page and in the Doctor report (`SELECT Shutter.Setup_Doctor()`). A
    watched production's failures run in Site policy from the start (`policy` unless the site sets
    `^Shutter.Config("watchedMode")` to another mode), so there is no mode to switch: the catalogue proposes what it
    knows, and the shipped release policy asks a person before every resend. Releasing any tier without one is a separate
    choice in the site profile, made once the catalogue's entries are reviewed.
    `ok` in the health route says Shutter's production runs, and no more. `receivers_ok` says whether each receiver answered when
    Shutter last read it, and `watched_ok` whether each watched namespace can still be heard (the alert intake and the forwarder
    there and enabled); Shutter's production reads that twice a minute, and a reading over five minutes old counts as false.
    Shutter sends no probe: a receiver that died since its last read reads as it last answered, with the time,
    so silence is not proof. An outside monitor on `receivers_ok`, `watched_ok` and `last_forward` is still yours to set up.

Shape B: section 4 in place of steps 1, 2 and 6; the rest as above.

**To try step 2 on a stock instance first** (Docker, a clone of this repository, nothing of the hospital's): this loads the core on a plain IRIS for Health, in `USER`, with no demo, and ends with the health report saying `"ok":true`.

```sh
docker run -d --name shutter-site -p 127.0.0.1:52773:52773 \
  containers.intersystems.com/intersystems/irishealth-community:2026.2 --check-caps false --ISCAgent false
until docker exec shutter-site iris qlist IRIS 2> /dev/null | grep -q '\^running'; do sleep 5; done; sleep 5
git archive HEAD | docker exec -i -u root shutter-site sh -c \
  'mkdir -p /home/irisowner/pkg && tar -xf - -C /home/irisowner/pkg && chown -R irisowner:irisowner /home/irisowner/pkg'
docker exec -i shutter-site iris session IRIS -U USER << 'EOF'
Do $SYSTEM.OBJ.Load("/home/irisowner/pkg/vendor/ipm/zpm-0.10.10.xml", "ck")
Do ##class(%IPM.Main).Shell("load /home/irisowner/pkg/core -Ddemo=0")
Halt
EOF
curl http://localhost:52773/api/shutter/health
```

The web application is then at http://localhost:52773/shutter/index.html; it has no demo users, so step 3 comes first. `docker rm -f shutter-site` removes it all. `scripts/stock-install-check.sh containers.intersystems.com/intersystems/irishealth-community:2026.2 core --no-demo` does the same and checks that the production runs.

## 6. What stays the same in both shapes

The case, the evidence, the matcher and the catalogue, the gate, approvals and incidents, the escalation by email, the
model view, the REST API and the web application are namespace-local code with settings for the names they need. Only
the scenario player, the demo receiver, the demo users and the store purge (refused on a non-demo instance) know the
demo.

## 7. Using your site's custom schema

A site's feed often carries its own HL7 schema: a local variant of 2.5.1 with Z segments, or a category exported from the
source system's IRIS. Shutter validates each message against the category its route named (the service's
`MessageSchemaCategory` in your production; the message's `DocType` when the hospital's production forwarded it), so that
category has to be loaded in Shutter's namespace too.

- **See what is missing.** `SELECT Shutter.Setup_Doctor()` has an `hl7_schemas` section: `loaded` (the categories this
  namespace holds), `needed` (every `MessageSchemaCategory` your productions' items name, the categories of the newest
  messages in the store, what the services of each watched namespace name that Shutter lacks, and any category a forward
  named that was not loaded, each with where it came from and whether it is known) and `missing`. The same answers
  `GET /api/shutter/settings/schemas`.
- **From a watched namespace on this instance,** the apply of section 9 imports what its services name, and it never
  replaces a schema: a category of that name holding something else here is imported under an alias, and that namespace's
  forwards are read by the alias. By hand: `Do ##class(Shutter.Util.Schemas).ImportFrom("PATHOLOGY", "TRUSTLAB")`.
- **Load it.** Export the schema from the source system's Management Portal (Interoperability, Interoperate, HL7 v2.x,
  HL7 v2.x Schema Structures, Export) or write it, copy the `.xml` onto Shutter's server, and run
  `SELECT Shutter.Setup_ImportSchema('/path/to/schema.xml')` as an approver, or `POST /api/shutter/settings/schemas`
  with `{"path": "/path/to/schema.xml"}`. It is IRIS's own importer (`EnsLib.HL7.SchemaXML`): nothing else changes, except
  that a category of the same name is replaced whole and with no warning, so check the name first.
- **What a case says meanwhile.** A message whose category is not loaded is not called invalid: its evidence says
  `unknown schema` with the category and the fix, and the gate blocks any write with `SCHEMA_UNKNOWN`. Once the schema is
  loaded, reinvestigate the case from its page; the fresh evidence reads the message under that category and the case goes
  on. A forwarded message keeps the category it named, and is read as 2.5.1 only for its identity until then.
- **Prevent failures.** An interface deployed without its schema does not fail loudly: IRIS still reads the message by
  position, so every field can come from the wrong place and the receiver gets a silent stream of wrong data. Answer yes to
  the site profile's last induction question ("Should Shutter hold the feed when a message arrives whose HL7 schema is not
  loaded here, until the schema is imported?", `feed.prevent_failures`) and Shutter holds such a message instead: a case of
  kind `unreadable` opens with the headline "Held: the schema X is not loaded here ...", nothing is delivered, the gate
  blocks it `SCHEMA_UNKNOWN`, and the Doctor's `held_messages` (and the app's Settings page) list the held categories. Import
  the schema as above and set the inbound item's category: within seconds the index's check releases the case, the fresh
  evidence reads the message under its schema, and the resend goes out under your policy and approvals. The setting is off
  by default and in the shipped profile. In the demo, the hospital's `PAS to Downstream` follows it (it checks each message's category
  and hands a held one to the forwarder); in your own productions, step 6 of section 5 says what to set up.
- **Shape B.** When Shutter's items live in your own production, the HL7 service is yours and its category is already
  loaded there; the check still matters for messages forwarded from other namespaces.

## 8. Upgrading in place

**Upgrading to a version with shadow mode needs a decision.** A stored profile with no `recovery` field reads as shadow, so an instance that was resending comes up in shadow until a person saves `"recovery": {"mode": "enabled"}` in the site profile. The demo seeds it. Plans made before that save don't go: reinvestigate them (`docs/CONTRACTS.md`, 18).

The image keeps Shutter's code; the `shutter-mgr` volume keeps the data: the data databases of the SHUTTER, HOSPITAL and
RECORDS namespaces under `db/`, and the HL7 folders. So `docker compose down` and `up` keep every case, approval, review,
profile change and recording, and a rebuilt image (a newer Shutter) starts against the same data. Proven on 1 November 2026:
a 26 October build played two scenarios and a review, the container was removed and started again (the cases stayed), then
the image was rebuilt at that day's main over the same volume (the cases, their plans, approvals and the review stayed, the
new catalogue entries, recordings, gate policy and the Second Parser were there, and new scenarios played).

After a rebuild, run the install once inside the new container, which re-reads the production's definition and the seeds
into the kept data and is safe to repeat:

```sh
printf '%s\n' 'Set r = ##class(Shutter.Setup).Install("/home/irisowner/dev/", 1) Write !,"RESULT: ",r,!' 'Halt' \
  | docker compose exec -T shutter iris session IRIS -U SHUTTER
printf '%s\n' 'Set r = ##class(Hospital.Setup).Install("SHUTTER") Write !,"RESULT: ",r,!' 'Halt' \
  | docker compose exec -T shutter iris session IRIS -U HOSPITAL
```

Each prints the installer's progress (the production's start writes to the terminal too) and then, on a line of its own,
`RESULT: ok`; anything else after `RESULT:` is the error text, and the install stopped there. The `Write` is what shows the
result: `Install` returns `ok` or the error as a string, so a bare `iris session IRIS -U SHUTTER "##class(Shutter.Setup).Install(...)"`
runs it and shows nothing of the outcome. (Or `SELECT Shutter.Setup_Install('/home/irisowner/dev/', 1)` in SHUTTER and
`SELECT Hospital.Setup_Install('SHUTTER')` in HOSPITAL from any SQL tool, each answering `ok`; the second is for the demo
hospital, a demo install only; a site install uses `demo` 0 and its own root.) The install recompiles each production's
class in its namespace, so items that are new in the image reach the kept production definition, then updates the running production, seeds what is new and leaves what is there. Then
`SELECT Shutter.Setup_Doctor()`: `missing_items` and `disabled_items` must be empty, and the rest says what the instance
has. Images built before 1 November 2026 kept the SHUTTER data database at the install directory, outside the volume (the
installer's `DATADIR` was a name `%Installer` reserves); on such an instance the cases live in the container and go with it,
so take what you need from it before replacing it, or copy `/usr/irissys/IRIS.DAT` out, create the database under
`mgr/shutter/db/SHUTTERDATA` and mount it there.

**What a site set on Shutter's production is kept (1.4.9).** Loading a newer tree re-imports `Shutter.Production`'s class,
and compiling it rebuilds the production's definition from the package. Until 1.4.9 an upgrade therefore put every item
back as shipped: a pool size raised in the Production Configuration page (`Receiver Watch` at 3 read 1 after an upgrade of
1.4.7), an item switched off, an adapter or host setting, an item the site added. From 1.4.9 the install keeps them:

- **What is kept.** On each item of `Shutter.Production`: its pool size, enabled flag, foreground, error traps, trace
  flag, schedule, comment and category, and its host and adapter settings, a setting taken out included. On the
  production: its actor pool size, testing and trace flags, description and settings. And the items the site added, whole.
- **What still arrives.** A new item, a new setting, and a new value for a setting the site never set take the package's
  values. An item whose class changed is the package's.
- **What stays the install's.** The six demo items' enabled flags follow the demo flag: a site's install switches them
  off, and when an install changes the flag (`-Ddemo`), what was recorded for them goes. The Second Parser's flag follows its
  jar on the first upgrade to 1.4.9. The four server settings of `FHIR Receiver` and `FHIR Out` and of each receiver's
  connector item come from their records at every install (`docs/CONTRACTS.md`, `RestoreItems`; section 9), so move those
  through the calls that keep the records, not in the Production Configuration page.
- **How.** The module notes the definition before IPM reloads the classes; the install, run by hand as above, notes it
  at its start. After its own changes the install puts the site's values back, updates the running production, and prints
  one line, such as `Shutter: on Shutter.Production, the site's values put back: Receiver Watch: PoolSize 3; ...`. It
  records the site's values and the definition it left in `^Shutter.Config("siteItems")`, and that line's account as JSON
  in `^Shutter.Config("siteItems", "last")`. Between the production's update with the package's definition and this one,
  a few seconds, an item the site switched off runs and the pool sizes are the package's. When the class cannot be written
  (a source-control hook, say) or the running production does not take the update, the line says so after `to check:`; the
  definition is saved, and the next restart or install applies it.
- **A load that stops partway** keeps the definition it noted until an install completes, however long that takes, so run
  the load again (or the install by hand) before changing the production's items; a note more than a day old is named in
  the line.
- **Over 1.4.8 or earlier** there is no record yet, so the install takes every value that differs from the new definition
  to be the site's, apart from comments, categories, the production's description and the values above that stay the
  install's. That holds while 1.4.9's `Shutter.Production` is 1.4.8's (unchanged since 1.4.7): a change to it in 1.4.9 would
  be kept at its earlier value on every instance upgraded from 1.4.8 or earlier. A later release installed straight over
  1.4.8 or earlier would keep the earlier value of any setting that release changed, so such a release needs 1.4.9 first. None
  up to 1.6.2 has changed one: go straight to 1.6.2. With no record nothing counts as taken out, and an added item of a Shutter class
  is left out (the line says so).
- **Giving a value back to Shutter.** A value the site set stays the site's, even one set back to Shutter's own, so a
  later release's new value for it does not arrive. To hand an item of Shutter's back, remove its record in the SHUTTER
  namespace, `Kill ^Shutter.Config("siteItems", "site", "i", "Receiver Watch")` (or one property,
  `Kill ^Shutter.Config("siteItems", "site", "i", "Receiver Watch", "p", "PoolSize")`), and set the value back in the
  Production Configuration page if it differs: the next install takes the package's.
- **Not kept.** The system default settings Shutter writes ("Set by Shutter.Setup": the feed's folders and the receiver's
  address, from Shutter's own configuration), the demo hospital's production, and an item of Shutter's that the site
  deleted, which comes back: switch it off instead. In shape B (section 4) the install never rebuilds the site's
  production, so there is nothing to keep.

**Upgrading to 1.6.2.** Install as above, then stop and start the production Shutter's items run in (`Shutter.Production`, or your own in
shape B): its long-lived jobs keep the old code until then, and nothing says so if you forget it. Nothing else is needed: no new item,
table, index or setting, and the gate's policy and the catalogue are the same, so an approval already given stays good. Read "Before you
load any upgrade" below first; coming from 1.6.0 or earlier, read the sections of the versions between as well. These read differently:

- At a receiver with `engine_resend`, more messages of an outage can wait for a person than before. An older one is held when a newer one
  for the same patient was resent by Shutter, failed in a way that doesn't rule out that the receiver has it (no answer came, for one), or doesn't say which
  patient it is for. Look at the receiver:
  if the newer one arrived, nothing more is needed, since Shutter doesn't send the older one; if that one has a case, close it by hand.
  11.7 has the whole list.
- If somebody resent a later outage before an earlier one at such a receiver since 1.4.0, or approved a list after a newer message of the
  same patient had got no answer, compare those patients with the receiver: an older message may have arrived after a newer one.
- A case whose message somebody corrected with "Edit and Resend" goes to a person instead of waiting for approval.
- With groups of refusals by cause switched on, open cases of the last seven days may join a group in the first minutes: a message that was
  refused only when it was sent again, or whose delivery was found late. Groups grow by them, and a group can appear.
- Everybody whose sign-out is not confirmed has to sign in again, in every tab of that browser.
- With Docker, build the image again: the cure for a killed container is in its entry point now, so a container you start with
  arguments of your own has it as well. One with an `entrypoint` of its own does not.

**Going back from 1.6.2 to 1.6.1** takes only steps 3 and 4 below, with `"1.6.1"` as the version: both releases read the same site profile,
items and tables. With Docker, start the older image on the same volume, run its install once, then stop and start the production.

**Upgrading to 1.6.1.** Install as above, then stop and start the production Shutter's items run in (`Shutter.Production`, or your own in
shape B): its long-lived jobs keep the old code until then, and nothing says so if you forget it. Nothing else is needed. There is no
new item, table, index or setting, and the gate's policy and the catalogue are the same, so an approval already given stays good. These
read differently at once:

- An open outage at a busy receiver that stood with a person only because more than 1,000 messages had gone through may now offer its
  messages for one approval, or close.
- A message with more than 2,000 newer ones to the same receiver is now held for a person, where 1.6.0 could offer it.
- An open case of an order, a result or an appointment that the engine has delivered since says so, some minutes after the start where
  many cases are open. The case stays open until a person closes it.
- `GET /health` answers `credentials_ok` and `watched_ok` as Shutter's production reads them. A monitor that you told to ignore them,
  because they stood at false, can watch them again.
- `receivers_ok` in the same answer is false for an hour after a case of an order, a result or an appointment that failed or got no answer
  too, at a receiver that Shutter has nothing else to read of; 1.6.0 left those three out. A refusal doesn't count, since the receiver
  answered. A monitor on it can alarm more often than before.
- With Docker, build the image again: the cure for a container that was killed is in its start command. A container you start with a
  command of your own does not have it.

**Before you load any upgrade,** true of the earlier ones as well:

- Choose a moment when no receiver is down. A message that fails in the half minute of the load can go to a person for good, outside
  its outage's set, so look afterwards at the cases opened during it.
- An item that you switched off runs for a few seconds during the load (above). If it is `Engine Resend` or `Gate`, it sends what an
  approval has released meanwhile. To hold it, press **Stop Shutter recovery** in Settings before the load, and don't rely on the item's
  switch: nothing goes then, and the approval ends. After the upgrade, clear the stop, then read an outage's set again and approve it
  again; a case is investigated and approved again.
- On a site without the Second Parser's jar, those seconds leave one or two errors of `Second Parser` in the event log
  (`ClassNotFoundException`). You can ignore them.
- From 1.4.x, an outage's resend that is approved and not yet sent ends at the upgrade. Read its set again and approve it again.
- With Docker, finish the open outages first. The demo hospital's production starts again with the container, and what failed before a
  start may have reached the receiver, so it goes to a person and is no longer offered.
- With Docker, take the old container down with `docker compose stop` or `down`. After a kill or a power cut, what people did in the last
  minute or so stands in the container and not yet on the volume: start the old container once and stop it that way before you change
  the image, or a case that was closed by hand can be open again.

**Going back from 1.6.1 to 1.6.0** takes only steps 3 and 4 below, with `"1.6.0"` as the version: both releases read the same site profile,
items and tables. With Docker, start the older image on the same volume, run its install once, then stop and start the production.
Finish the open outages first: 1.6.0's fault at a busy receiver is back with it. Tried by package and with Docker: every case and group
was as it had been, and nothing was sent.

**Upgrading to 1.6.0.** Install as above, then stop and start `Shutter.Production`. What is new watches nothing and tells nobody
until the site profile turns it on. These differ at once:

- There is one more item, `Group Watch`, in Shutter's production, or in your own in shape B. With nothing turned on it has nothing to do.
- An outage's email that says a person is needed, held back because another had gone in the ten minutes before, now goes when they are
  over, if the outage still needs a person (11.6).
- Before a typed question goes to a model, Shutter asks when it sees what may be a patient's number.
- An approver who closes a case by hand can say that the data was typed in at the receiver. Shutter then does not send that message.
- Resuming a suspended entry of your own shows what changed at the receivers meanwhile, and both people tick that they read it.

Turn the rest on one at a time, in this order: refusals with one cause (9.12), which help the same day; notices (9.11), which need the plan and
the apply again in each watched namespace; the census by itself; then a week of measuring answers before you set a limit (9.9).
Each of these is a save of the site profile, and a save cancels the approvals given and not used yet: the page says how many before you
save. A plan that still waits can be approved on its case's page afterwards; its older task in the Workflow inbox blocks the case.

**Going back to a release before 1.6.0.** The package manager refuses an older version over a newer one ("Cannot downgrade"), and
its uninstall takes the cases with it. These steps keep the cases, the site profile and the onboarding; tried from 1.6.0 to 1.5.3 with
Shutter in a namespace of its own and inside a site's production.

**Going back to 1.4.8 or earlier** puts `Shutter.Production` back as that release ships it: an item you switched off runs again,
`Engine Resend` and `Gate` among them, and your pool sizes, your adapter settings (the mail server too) and the items you added are
gone. Note them before step 4, and set them again straight after it. If `Engine Resend` or `Gate` was switched off, press **Stop Shutter
recovery** first when you go back to 1.2.0 or later. A release before 1.2.0 has neither that stop nor the shadow mode: an approval there
sends.

1. Save the site profile without `notices`, and without `schedule_hours` and `routers` under `failure_census`: an older release refuses
   to save a profile that holds them. It ignores `app_ack` and `refusal_causes` on a receiver's entry.
2. In each watched namespace take out the items whose classes the older release does not have: `Shutter Notices`, and any item of
   `Shutter.Intake.AckProcess`, after putting your copy of the example back among the feed's targets. In shape B take out `Group Watch`
   too; Shutter's own production loses it by itself.
3. In Shutter's namespace, tell the package manager which version comes back. It answers 1. The core edition's module is
   `iris-shutter-core`.

   ```
   Set m = ##class(%IPM.Storage.Module).NameOpen("iris-shutter"), m.VersionString = "1.5.3" Write m.%Save()
   ```

4. Load the older release's folder with the same command and flags as an upgrade, **and with `-Ddemo=0` if it is 1.4.7 or earlier**.
   Without that flag such a release sets your site up as the demo, with the demo's users and their published password, and the connector
   to your receiver is gone. Straight after the load, stop and start the production Shutter's items run in: until then the event log can
   show errors of `Case Releaser`.

**With Docker** the volume keeps the data and the image the code, so there is no package manager to tell. Do step 1 and step 2, then start
the older image on the same volume and run its install once, as after a rebuild (above). Until then Shutter's production does not start,
because the kept definition names `Group Watch`, and the container does not read healthy. Tried with both images on one volume: every
case was still there, and new ones ran.

The groups stay in tables the older release does not read. A message recorded as typed in at the receiver is still not offered again.

**Upgrading to 1.5.3 with an acknowledgement feed (section 9.9).** Your process on the feed is your copy of the example, and
`AckMatch` comes with the mapping, so the class needs no edit if it follows the example. After the upgrade, in each such
namespace: restart the process's item (a running job keeps the old code); check that your copy still raises `problem` as an
alert, since two failures that were silent or opened a case on the wrong patient now arrive only that way; and check that
someone receives those alerts (`Ens.Alert`, or the item your alert intake passes them on to). A message the earlier
release handed over is covered too: a refusal of its resend is told by the times of the hand-over and of the delivery. In every
installation, stop and start `Shutter.Production` after the install, as for any release.

**Upgrading to 1.5.3 with `engine_resend` on a receiver.** Approving an outage's resend now needs membership of the Workflow
role "Shutter Approvers" as well as `Shutter_Approve`, as a case's approval does. Before the upgrade, check that everybody
who approves there is in the role (section 5, step 3); one who is not gets 403 and nothing is recorded or sent.

**Upgrading to 1.5.3: cases an earlier release blocked wrongly.** Up to 1.5.2 a write cut off by a restart left its case
blocked with "refused, so nothing changed", though the receiver may have applied it. The upgrade does not change those
cases. Find them in the SHUTTER namespace (your own in shape B) with:

```sql
SELECT c.CaseId, c.State, c.Receiver, c.OperationKey, p.AdmittedAt AS SentAt
FROM Shutter_Store."Case" c JOIN Shutter_Store.DispatchPermit p ON p.CaseId = c.CaseId
WHERE p.ActionKind = 'recovery' AND p.Orphaned = 1
  AND EXISTS (SELECT 1 FROM Shutter_Store.CaseEvent e WHERE e."Case" = c.ID AND e.Text LIKE '%refused (recovery_stopped)%')
ORDER BY p.AdmittedAt
```

For each row look the operation key up at the receiver, before anybody corrects the record by hand: does it hold that
movement, sent at about `SentAt` (UTC)? If it does, the write was applied and there is nothing to correct. If it does not,
correct it as the case says. If the case's drafted email went out, tell that team, since it asked them to correct
the record by hand.

**Upgrading to 1.1.0.** Run the install once, as above, and then stop and start `Shutter.Production`: a business operation
that runs for a long time keeps its old code until its production restarts. The install adds the item `Receiver Watch`
(section 11), and the Doctor's `missing_items` names it until it is there; in shape B, `InstallInto` adds it. Then:

- **Approvals given before the upgrade.** The gate's policy version moves from `2026-11-01.1` to `2026-11-06.1`, and the
  catalogue's entries E1, E7 and E13 have new versions and E19 is new. A plan made before the upgrade is refused at
  dispatch: `APPROVAL_POLICY_CHANGED` when it was approved before the upgrade, `APPROVAL_CATALOGUE_CHANGED` when it is
  approved after, since it was matched against the old catalogue. Investigate the case again and approve the new plan.
- **Precedents.** A failure's signature includes the policy version, so after the upgrade no case finds the precedents
  recorded before it: the approval task reads "Precedents: none" until approvers decide again under the new version. The old
  rows stay on record (`GET /cases/{id}/precedents`).
- **The site profile.** Every saved profile validates as it did; the receiver keys of section 11.1 are optional. Saving the
  profile voids every approval not yet dispatched (`APPROVAL_SITE_PROFILE_CHANGED`), so add a `watch` block when no
  incident or case is waiting to be sent.
- **A forwarder onboarded before 1.1.0** keeps `FailureTimeout` 0 on its item and tries each forward once (section 10).

**Upgrading with the package manager.** `zpm "load <folder>"` of a newer tree over an installed release keeps the
production, its cases, the saved site profile and, from 1.4.9, what the site set on the production's items (above), and
never runs the uninstall. After it, restart `Shutter.Production`
(stop and start it in the Production Configuration page): the load does not restart a running production, so its
long-lived jobs keep the earlier code until then.

**From 1.4.8 an upgrade keeps the install's own demo setting.** The `demo` parameter is empty unless you give it, and an
install with it empty keeps the flag the instance already holds: `zpm "load <folder>"`, or `zpm "install iris-shutter"`
from the registry, with no `-Ddemo` leaves a site's install a site's and a demo a demo. Only a first install, or a load
after `zpm "uninstall iris-shutter"` (which removes the stored flag with the rest of Shutter's settings), with no `-Ddemo`
installs the demo, so pass `-Ddemo=0` whenever a site installs afresh. `-Ddemo=0` on a site's upgrade is still harmless,
and an explicit `-Ddemo=0` or `-Ddemo=1` always wins. Before 1.4.8 the parameter defaulted to 1 and every install wrote it,
so a load of 1.4.7 or earlier without `-Ddemo=0` sets a site up as a demo: pass it there. After any upgrade,
`GET /api/shutter/health` should read `"demo": false` on a site's install; if it reads `true`, an earlier load without
`-Ddemo=0` set the flag, and a load with `-Ddemo=0` sets it back, though it does not remove the demo users, roles, web
applications or namespaces that load made. The demo users `operator`, `approver`, `forwarder`, `downstream-client` and
`fhir-client`, where they exist, sign in with the demo's documented password, so take them off: delete them in the
Management Portal (System Administration, Security, Users), or run `zpm "uninstall iris-shutter"` and install again with
`-Ddemo=0`, which also loses the cases; afterwards check in the Management Portal that the demo users, roles and web
applications are gone.

**The site's own catalogue entries, across an upgrade and a downgrade** (CONTRACTS 6.8). A site entry is a brake the trust
wrote: when it matches a failed message, the case goes to a person. They live in tables the shipped seed never touches,
so an upgrade keeps them, and checks each active one before any case is matched: a condition the new release no longer
knows, or one that reads differently on the entry's own stored case, is dropped from the entry, which then matches more
and never less and is flagged for review on the Site profile page and in the Doctor (`site_entries.needsReview`). An
upgrade also plans again any closure that was planned under the earlier catalogue and not yet verified.

A downgrade to a release from before site entries is different: that release does not read the tables, so every entry
stops applying, and the older code can say nothing about it. Before you downgrade:

1. Read the Doctor's line, `GET /api/shutter/health`, `site_entries.downgrade`: "N site entries active: they stop
   applying below this release, and a case saved there loses its record of the entry that stopped it".
   `GET /api/shutter/site-entries` lists them with their instructions.
2. Decide, with whoever owns each entry, how the cases it stops are handled by hand while it does not apply, and accept
   that in writing in your own change record. Nothing in the product can hold the brake on across a downgrade.
3. After upgrading again, read the Site profile page's **Our own scenarios**: the entries apply again from the first
   match, each rechecked first. A case that the older release saved while it ran has lost its record of the entry that
   stopped it; the outage close, the engine's delivery read and the resend set match its stored evidence against the
   entries again, but a closure the workflow plans on later evidence no longer reads that record, so look again at the
   open cases the entries had stopped.

**Set up the site's switch, across a downgrade below 1.5.0.** Once the site profile holds `model_content.setup_answers`
(`true`, or `false` after it was switched off), a release before 1.5.0 refuses every save of the profile, on the server
and on the page, naming that key as an unknown setting. Before you downgrade, save the profile without the key: `PUT
/api/shutter/site-profile` with `model_content.setup_answers` removed (an older release accepts that save too, so the
way out is the same after the downgrade). The older release has no Set up the site, so nothing is lost.

Who may do what with them: writing a draft, proving it on stored cases and proposing it need `Shutter_Configure`;
approving the proposal needs `Shutter_Approve` and a second person, never the one who wrote or proposed it. The installer's
approver role holds both rights, so two approvers are enough. A site with one approver can have an IRIS administrator lift
the second person from the terminal, for as long as it must and no longer:
`Write ##class(Shutter.Setup).SiteEntriesOnePerson(1, "why, and your change record")`, and `0` to restore it. It is
recorded, and warned about on the page and in the Doctor for as long as it holds.

An active entry that cannot be read or rechecked (a damaged row, say) stops every write and closure on the site until it
is mended, since which cases it would catch cannot be told: the Doctor's `site_entries.warnings` names it and the reason.
If nobody can mend it, an IRIS administrator sets it aside from the terminal, recorded as an event:
`Write ##class(Shutter.Setup).SiteEntriesSetAside("L3", "why, and your change record")`. The entry is suspended (a row
whose own data cannot be read is written again from its versions and events, the damaged data kept beside it), warned
about as any suspension, and the site's other entries apply again; resuming or retiring it takes two people as before.

**Upgrading to 1.2.0.** Run the install once, or load the newer tree, and restart the production as above. Then:

- **An upgrade keeps the further-movement stop.** On a new install another visit's in-patient movement shows on the
  plan instead of stopping the resend (section 10). On a site install over 1.1.1 or earlier, a stored profile that
  doesn't name `further_messages.in_patient_movement` gets `stop` written into it, as a new version with
  "(kept stop on upgrade to 1.2.0)" in its source, so the site behaves as before; a profile that names the setting is
  left as it is. If an older stored profile fails today's checks, the install still writes the stop, that one setting
  only, and prints a warning asking for the profile to be corrected and saved again. To take the new default, a person saves `"further_messages": {"in_patient_movement": "show"}`. Even then a
  write that shows such a movement waits for a person at a tier the site releases by policy, and an incident's chain that
  shows one leaves the shared approval for its own case. A demo install keeps the stop.
- **A large incident's approval.** An incident above about four chains, which 1.1.1 abandoned with every case `failed`,
  now raises one task that lists the first chains and binds them all (CONTRACTS 7.3).
- **Approvals given before the upgrade.** The gate's policy version moves from `2026-11-06.1` to `2026-11-07.1`, so a
  plan approved before the upgrade and not yet dispatched is refused at dispatch with `APPROVAL_POLICY_CHANGED`, and an
  incident's approval is void the same way. Investigate the case again and approve the new plan. As at 1.1.0, precedents
  recorded under the old version aren't found until approvers decide again under the new one.

## 9. Onboarding several namespaces

A trust's integration engine is often several namespaces: order communications and the LIMS in one, documents in another,
the PAS feed in a third. Shutter sits in its own namespace (shape A) and each of those is onboarded on its own, in minutes,
with its production running throughout. `tests/e2e/onboard_check.py` plays this whole section on a stock instance, on five
namespaces with stock classes.

**What you get per namespace.** A failed delivery in that namespace opens a case in Shutter, with where it came from. What
happens next depends on the receiver: ADT to a receiver whose API you describe can be recovered; **every other message type
(ORM, ORU, OML, MDM and the rest) and every receiver with no API escalates with its evidence, and nothing is resent from
the case.** An outage at a receiver set up for it can be resent through the engine (section 11). A
Pathology or Documents namespace gets a durable case and a drafted email per failure, not a recovery (section 10).

**Each step is an SQL call or a terminal line, in Shutter's namespace, as a user who can reach `%SYS` and every namespace involved** (`_SYSTEM`, or a
terminal session on the server). The apply and the removal check `%Admin_Manage`, and it is not enough alone: a role holding only that, with no database
resources, got Access Denied. Options are one JSON object: any other text answers `ok: false` with an `error`, in the plan, the apply
and the removal, and changes nothing. Answers are JSON.

**The same steps in the app.** Settings and costs, then Watched namespaces, shows each namespace's state, reads the plan, applies it, sends the test failure and takes a
namespace off, through the same helpers. The plan comes first and nothing changes until you apply it, and an apply is refused if the plan has moved since you read it. It needs
`Shutter_Configure`, and to apply or take off the same user as above. The credential stays a terminal line (9.3), so the password never passes through the app.

**Before you start, for each receiver: know what a green message means there.** A completed message does not always mean the
message was processed. **A message accepted by a transport ACK and then lost downstream raises nothing in Shutter,** unless its application
answers on a feed of its own and you have Shutter wait for that. Section 9.9 says which level you get, what was measured on a stock operation,
the settings, and how to bring in acknowledgements that arrive on a feed of their own.

**9.1 Read the plan: this changes nothing.**

```sql
SELECT Shutter.Setup_OnboardPlan('PATHOLOGY')
```

It answers the running production; its HL7 services, routers and operations; each schema category the services name, whether
that namespace and Shutter have it and what would be done; what is wired already; and:

- `actions`: exactly what the apply would do, one line each, in the order it would do them;
- `todo`: what only a person can do;
- `warnings`: what you should look at first (two items named `Ens.Alert`, a category not even loaded in that namespace);
- per item in `operations`: `get_reply`, `reply_code_actions`, `alert_on_error`, and `proves`, one plain line on what a completed
  message proves there (9.9).

Options, for this call and the apply alike: `production` (when several exist and none runs), `shutter_host` and `shutter_port`
(the forwarder's target: 127.0.0.1 and this instance's web server port by default; on a licensed instance give the Web
Gateway's), `ssl_config`, `credential` (default `ShutterIntake`), `receivers` (a comma-separated list of items in place of
the namespace's stock HL7 operations, for a site whose connector is its own class; `other_operations` in the plan lists those),
`alert_on_error` (below) and, from 1.6.0, `answer_feeds` (9.9). A name in `receivers` that matches no item is a warning. If no item is chosen at all, the plan warns and
adds no alert intake, because an intake with an empty list would take every item's alerts.

**9.2 Apply it.**

```sql
SELECT Shutter.Setup_OnboardApply('PATHOLOGY')
SELECT Shutter.Setup_OnboardApply('DOCUMENTS', '{"alert_on_error": true}')
```

On a stock HL7 operation `AlertOnError` is off, so pass `{"alert_on_error": true}` to the apply (or turn it on yourself),
or no real failure on that operation opens a case; the plan's `todo` names the items it concerns.

It does what the plan listed and nothing else, answers `changed`, and run again answers "Nothing to do". It never stops a
production: a running one is updated, and only the items it changes restart. In order:

1. Maps `Shutter.Intake` and `Shutter.Util` into that namespace from Shutter's code database, unless the classes already
   resolve there.
2. Imports each custom category the services name into Shutter's namespace, by IRIS's own export and import. The same schema
   already there needs nothing. **A different one of the same name is imported as `<NAMESPACE>_<CATEGORY>`**, since IRIS's
   importer would replace the other namespace's whole; that namespace's forwards are then read by the alias.
3. Adds the item `Shutter Forwarder`, naming the credential and never holding a password.
4. Renames the site's own `Ens.Alert`, if it has one, to `Site Alerts`, and adds `Shutter.Intake.AlertProcess` as `Ens.Alert`
   with `PassTo` set to it, so every alert still reaches it first, and `Receivers` set to the HL7 operations. An alert that item
   raises about itself is not passed back to it, or a failing consumer would alert itself without end: it stays in the event log,
   as it did under the name `Ens.Alert`. Two items named `Ens.Alert` compile and start, and the engine silently uses one: the plan
   warns, and adds none until you have renamed one. The same goes for an item already named `Site Alerts`.
5. Turns `AlertOnError` on for those operations **only if you passed `alert_on_error`**: it is your item's setting, and the
   alert intake hears nothing from an operation with it off. `todo` names the ones affected.
6. Drafts a site profile entry for each operation: tier 3, no API, every feature false, marked `draft`, in one new version of
   the profile. **Nothing can be resent to a draft**: the gate blocks any write and the case escalates. An entry that already
   exists is never touched.

**The same name in two namespaces.** Shutter's site profile has one list of receivers, and a case is matched on its operation
and its receiver, so two namespaces' `Results Out` under one name would pool their cases and incidents. When a name is taken,
the apply sets the forwarder's `ReceiverPrefix` to the namespace, so DOCUMENTS' item is reported and listed as
`DOCUMENTS Results Out`. The item in your production keeps its name. To see it, read `reported_as` in the plan. A name is also
taken when the profile has an entry of that name with an API and no `namespace`, since a case could otherwise write to that other
system: the plan warns and names both. If the entry really is this namespace's system, add `"namespace": "<NAMESPACE>"` to it first.

**9.3 Give the forwarder its sign-in.** In a terminal, in Shutter's namespace:

```
Do ##class(Shutter.Setup).OnboardCredential("PATHOLOGY")
```

It asks for the password with the echo off, creates the user `shutter-fwd` with only the role `Shutter_Forwarder` and a password that does not expire (a lapsed one would turn
every forward into a refused one) when that user does not exist, stores the credential `ShutterIntake` in that namespace, and prints no password. For a user that exists
it first checks that the password signs in, and stores nothing if not, so several namespaces can share one forwarder user. Sharing
decides only what a changed password touches, not what the sign-in may do (section 3.5). It is
not an SQL procedure, so no password passes through a statement. In a script, pass the user and password as the second and
third arguments.

**9.4 Send a test failure.**

```sql
SELECT Shutter.Setup_OnboardTest('PATHOLOGY')
```

It posts a made-up ORU, with no patient, using that namespace's forwarder settings and its stored credential, and answers the
case id. The case says it could not be mapped, `onboarding_test`, its draft says `ONBOARDING TEST`, and its receiver is `Onboarding test`, which no profile names. An ORU has no recovery,
so it escalates with no model called and nothing sent, and closes as escalated by itself; mark it handled only to take it
out of the open list. A failed test says what to check:

| Answer | Meaning |
| --- | --- |
| `http_status` 404 | The sign-in was refused: IRIS answers a refused password this way on a REST application, not with 401. Check the credential and the user's password. |
| 403 | The user signed in and lacks `Shutter_Forwarder`. |
| 503 | `Shutter.Production` is not running. |
| empty, with an error | No answer: check `HTTPServer` and `HTTPPort` on `Shutter Forwarder`. |

The test proves the address, the password and the role. It does not prove the alert path: for that, fail a real delivery in a
test environment (section 5, step 7).

**9.5 Check it.** `SELECT Shutter.Setup_Doctor()` has `watched_namespaces`, one entry per namespace onboarded or named by a
case: `production`, `production_state`, `forwarder`, `alert_intake`, `pass_to`, `classes`, `credential`, `last_forward`,
`last_forward_error`, `refused_72h`, `last_refused`, `last_case`, `schemas_missing`, `operations_unwatched`, `documents_mismatch`, `removed`, `problems`
in words and `ok`. `last_forward_error` is the last forward only, and the next good one clears it; `refused_72h` counts every refused
forward over three days, so a daily read still sees a lost failure. `operations_unwatched` lists HL7 operations added since the last
apply, whose failures reach the site's consumer and open no case: run the plan and the apply again. A namespace taken off reads
`removed` and has no problems. A user who may not read a namespace's database gets what Shutter's production last read there, with the
time in `read_at`. `credentials` tries each namespace's stored
sign-in. `hl7_schemas.missing` includes what a watched namespace's services name.

The web application is at `/shutter/index.html`; `/shutter` and `/shutter/` go on to it.

**9.6 Fill in the receivers.** In the app's site profile (an approver's), review each draft: its system, category
(`current_state`, `history_of_record` or `orders_results`), tier and team, and remove `draft` when you save. Use the name the
draft has: in a second namespace every item is reported with its prefix (`DOCUMENTS Results Out`), including those that clash with
nothing, so a team's `receivers` must say that. A namespace already wired keeps its names when another comes on after it, and the
plan warns if an operation added later takes a name another namespace reports. Through the API, `GET /api/shutter/site-profile`, change the `profile` inside the reply, and
`PUT` that inner object, all of it, back with the header `X-Requested-With: Shutter`; a part alone, or the outer reply, answers 400. A receiver with no API stays declared as it is, and its failures escalate to its team. To have Shutter watch its operation for outages, add a `watch` block (section 11.1). `Shutter_Approver` may save the profile, policy included, so `approval` is a setting an approver can change; `GET /api/shutter/site-profile/history` keeps each version and who saved it.

**What a tier decides.** A receiver's tier is read with the profile's `policy`, by the shape of the failure. As shipped (since 1.1.0), every
tier, a draft's tier 3 included, asks a person to approve a single failed message and an ordered chain, and an interleaved failure goes to
the board, whose plan a person then approves. A value is `automatic`, `approval`, `per_chain` (an incident's chains approved one task
each) or `board`; a missing or unknown one reads as `approval`. Only a tier the profile sets to `automatic` lets a case write to a
receiver with no person, through the gate's checks alone. A demo install keeps the earlier table as its own, labelled setting: tiers 1
and 2 write a single failed message with no approval, tier 1 an ordered chain too, and with the demo hospital's own feed on
(`SHUTTER_LIVE=1`) it asks a person for a single failed message at tier 2 as well.
A non-demo install also starts with no automatic release of its own: the seed's demo receivers are replaced by one draft to fill
in, and every `automatic` in its policy reads `approval`, so every write waits for a person. The earlier table is also what you can
choose for your own tiers: tier 1 writes a single failed message or an ordered chain with no approval; tier 2 writes a single failed
message with no approval and asks for one on an ordered chain; tier 3, a draft's tier, asks for approval on both. An interleaved
failure goes to the board at every tier. So setting a tier's `policy` to `automatic` and giving a receiver at that tier an API is
what lets a case write to it with no person, through the gate's checks alone.

**Giving a receiver its API.** Only a receiver with state, receipt, capabilities and operations paths can be recovered. Add
them in the profile, then, since Shutter writes through a connector item of that receiver's name in its own production:

```sql
SELECT Shutter.Setup_OnboardReceiverItem('Bed Mgmt Out', 'beds.example-trust.nhs.uk', '443', 'DownstreamAPI', 'MySSLConfig')
```

The Doctor's `receivers_without_item` lists any receiver that needs this; a case for one otherwise fails with "not registered to
run". The item is recorded, so a load or an upgrade puts it back. Set the credential in Shutter's namespace
(`Do ##class(Ens.Config.Credentials).SetCredential("DownstreamAPI", "<user>", "<password>", 1)`), which on a site install does
not exist until you do. **One limit stands:** Evidence Collector and Verifier call one server, so every receiver with an API must
answer on the same host and port in this version; the call warns when a second one differs. Called again for an item whose settings
differ, it changes nothing and answers an error naming both hosts: change the item in the production first, then repeat the call with
the same values, so that a load or an upgrade keeps them.

**9.7 Take a namespace off.**

```sql
SELECT Shutter.Setup_OnboardRemove('PATHOLOGY')
SELECT Shutter.Setup_OnboardRemove('PATHOLOGY', '{"unmap": true, "credential": true}')
```

It removes what the apply added: its items, and the site's item gets the name `Ens.Alert` back, `AlertOnError` goes back,
and the drafts still marked `draft` leave the profile. The production is updated, not stopped. It answers `removed` and `kept`.
A service you pointed at the process of an answer feed (9.9) still names it: `kept` says which, and you take the name out.
Kept: Shutter's cases and the imported schemas; an entry a person edited; the credential and the user, unless `credential`; and
the mappings while that namespace still holds messages of Shutter's classes, since its own purge must open them. Purge first, then
run it again with `unmap`. `unmap` does not refuse if you have not: it takes the mappings anyway and says how many messages were
left. Those messages' bodies then stay for good: with 12 left, the purge answered no error, removed every header, and left 12 rows in
`^Ens.MessageBodyD` whose class no longer resolves.

`credential` takes the credential the credential step stored in that namespace, also after an earlier removal that kept it. The user
`shutter-fwd` is shared: it goes with the last namespace onboarded here that signs in with it, and the answer's `kept` names who still
does until then. A user that was there before the credential step stays, and so does the user if you never pass `credential`: its password
does not expire, so disable it by hand.

**On another instance.** A watched namespace on a separate instance cannot take a mapping, and these calls read only their own
instance. Load `src/Shutter/Intake/` (Forward, Forwarded, Forwarder, AlertProcess, AckMatch) and `src/Shutter/Util/Json.cls`, `Schemas.cls` and
`Time.cls` there, add the items by hand with `HTTPServer` naming Shutter's host, and create the user on Shutter's instance. A
partial load compiles and starts, and fails only on the first forward. Not supported yet: a production review of another instance,
and releasing a held case from it (`KnownIn` reads only this instance).

**9.8 Rarer things you may see.**

| What you see | What it means | What to do |
| --- | --- | --- |
| `ZPM "version"` then `<SYNTAX>` | No IPM in this namespace | Load `vendor/ipm/zpm-0.10.10.xml` there |
| `<CLASS DOES NOT EXIST>getProductionItems+51^Ens.Director.1 *Shutter.Intake.AlertProcess` | Items added by hand with no mapping | Use the apply |
| Event log: `HTTP 413 from Shutter ... too_large`; above IRIS's longest string (about 3.6 million characters) `The HL7 message ... could not be written out: ... <MAXSTRING>` | Over 2 MB. No case | For a document or a report with an attachment, a document profile (9.10); otherwise no way round it yet |
| `ErrNoCredentials ... 'DownstreamAPI'`, gate `RECEIVER_UNREADABLE` | A site install has no such credential | `SetCredential`, then reinvestigate |
| Page says "Round 2: the receiver changed after the approval" with no approval given | Wrong words after a reinvestigation | Ignore them |
| "Source message" link: `ERROR #5809` | The link's URL form is wrong, and it opens Shutter's copy | Add `HeaderClass=Ens.MessageHeader&` to the URL |
| `Second Parser ... ClassNotFoundException` | As far as I can tell, its jar is not built | `pex/build.sh`, or leave it. Nothing else depends on it |
| `ErrInNoConnectionPort`, or `#6030 'From' property` from `Site Alerts` | Stock service noise, or your own mail settings | Not Shutter's |

**9.9 What a green message proves here.** Shutter hears of a delivery that failed as the engine sees it. A message the engine completed is
not a failure, whatever happened after. For each receiver, find out which of these you have, and put it in the receiver's notes:

| Level | What a completed message means | Where it shows |
| --- | --- | --- |
| None | It was written to the connection | `get_reply` false |
| Transport or commit | The receiver's listener or its integration engine took it. Its application may still refuse it, or the engine may fail it further on | `MSA` `CA`, or `AA` from an engine that answers on receipt |
| Application | The application itself accepted it | `AA` from the application, on the connection or on a feed of its own |
| Read-back | Someone read it back from the receiver | Not an ACK: a receiver with an API, whose history Shutter reads after a write |

The settings cannot tell the second level from the third: **ask the receiver's supplier what its positive ACK means**, and whether a later failure comes
back, and where. An integration engine in front of an application commonly accepts for it. A stock IRIS TCP service does so too: with its defaults
(`AckMode` Immed, `UseAckCommitCodes` on) it answered `CA` in every run here, even to messages whose delivery then failed.

Settings to read: on the operation, `GetReply` (the TCP adapter's, default on), `ReplyCodeActions` (empty means the engine's default
`:?R=RF,:?E=S,:~=S,:?A=C,:*=S,:I?=W,:T?=C`), `AlertOnError`, and `SaveReplies` to keep the replies. On a service, `AckMode`, `UseAckCommitCodes` and
`IgnoreInboundAck`. The plan gives the first three per operation, each as the value that applies, and `proves`. A class of your own with its own
`OnGetReplyAction` decides for itself, which the plan does not read. The production review reports `REPLY_CODES_LENIENT` (a negative code treated as
sent) and `REPLY_CODES_SUSPEND_UNWATCHED` (a negative code suspends and nothing alerts).

**What was measured.** `tests/e2e/onboard_check.py` sends one message to three stock TCP operations and a listener that answers by the message's
control id, with `AlertOnError` on, `FailureTimeout` 0 and `ResponseTimeout` 3. The status is the message header's, on 2027.1 build 109 and on 2026.2:

| The listener | Stock codes | `GetReply` off | `:AA=C,:CA=S,...` |
| --- | --- | --- | --- |
| AA | Completed | Completed | Completed |
| CA | **Completed** | Completed | Suspended, alert |
| AE or CE | Suspended, alert | **Completed** | Suspended, alert |
| AR or CR | Error after the retry, alert | **Completed** | Error after the retry, alert |
| A reply with no MSA | Suspended, alert | **Completed** | Suspended, alert |
| No reply | Error, alert | **Completed** | Error, alert |
| Closes with no reply | Error, alert | **Completed** | Error, alert |
| CA, then AE on the same connection | **Completed** | Completed | Suspended, alert |

- **`?A` means what it says: AA and CA read alike.** On the stock codes a commit ACK completes a message exactly as an application ACK does.
- **An AE that follows a CA on one connection is lost.** The operation reads the first reply only, and before the next send it throws away the second
  with one warning in the event log ("Discarding data found in buffer before HL7 send"). The message stays Completed and nothing alerts.
- **`GetReply` off awaits nothing.** Every code reads as complete. It is worse than that after a dropped connection: when the listener closed the
  connection, the next message read Completed and **never reached the listener**, and only the one after that failed on the write.
- **Setting `:CA=S` does not make the engine wait for an application ACK.** It suspends every message a receiver answers with CA, and each raises an alert
  and, once onboarded, opens a case. Use it only with a receiver that answers AA from its application on the connection.
- **What opens a case.** Only what does not complete and raises an alert. An AE on the connection was suspended and its alert opened a case. Every
  bold cell in the table raises nothing.

**An application ACK on a feed of its own.** Some receivers answer the connection at once and send their AA, AE or AR later, as a message of their own, to a
service in your namespace. The engine has completed the message by then, and stock IRIS does not relate one to the other. To bring the negative ones in:

1. **The service for the feed:** a stock HL7 service with **`IgnoreInboundAck` off** and `AckMode` `Never`. Measured: with the stock `IgnoreInboundAck` on,
   an AE on that service was dropped, no header reached its target, and no case opened.
2. **The process `Shutter.Intake.AckProcess` as its target** (from 1.6.0; it comes with the mapping the apply makes, so apply first). `Receiver` names the
   item that delivered, or several, separated by commas, when they answer on one feed. `Target` is the forwarder, `Shutter Forwarder` by default, and
   `Lookback` how many of the item's messages it searches, 5000 by default. The apply adds it for you, with these settings, when you name the feed's service and
   the items it answers for: `SELECT Shutter.Setup_OnboardApply('PATHOLOGY', '{"answer_feeds": {"Lab Answers": "Lab Out,Lab Two Out"}}')` adds the item
   `Shutter Lab Answers`. Your service stays yours: the plan's `todo` says to add that item to its `TargetConfigNames` and to turn `IgnoreInboundAck` off, and the
   Doctor (9.5) says while either is not done. A service that sends to a process of your own already is left alone, and the plan says so. A refusal goes to the forwarder; what it cannot place goes to your alerts,
   which must have someone reading them. Up to 1.5.3 this was a class you copied from `tests/e2e/onboard_site/` (`OnbAck.AckProcess.cls`): your copy keeps
   working. To change over, add the new item and put it in the place of yours among the service's targets; a feed needs one of the two.
3. **Test it:** send a message, and send its AE to the feed.

Measured, on a namespace onboarded as above, with a listener answering CA and an ORM sent through it:

| On the feed | Result |
| --- | --- |
| Nothing at all | The message reads Completed. No case |
| AA or CA | The process takes it and does nothing |
| AE | A case on the receiver, holding the message the AE answered, with the service as its route, `originHeaderId` that message's header, and the text "The receiver's acknowledgement feed answered AE to the message ... sent to ...", with the receiver's words. An ORM escalates, as section 10 says |
| AR for an ADT | A case of kind `rejected`, reason `ack_AR`. A draft receiver blocks any write |
| The same AE again, or the first one for a message whose failure on the connection already has its case | No second case and no alert; the second kind leaves a warning in the event log |
| Another AE for a message that has its case, with other words | No second case, and one alert (from 1.5.3) |
| AR naming a control id not found | No case, and an alert to your consumer naming the control id |
| AE for a message that failed, was sent again (Resend in the trace, or Resubmit in Suspended Messages) and was taken | With `Shutter.Intake.AckProcess`, a case of its own and no alert. With a copy of the example, no second case, and one alert naming the control id and the header (from 1.5.3; before, nothing) |
| AE naming a control id two patients' messages were sent with | No case, and one alert naming both headers (from 1.5.3; before, a case on the newer message, which could be the wrong patient's). The same goes for one patient's two messages of different types |
| AE naming a control id one patient's message was sent with twice, the sender having sent it again | A case on the newer one |

Limits of this route: it matches MSA-2 to the MSH-10 of what the operation sent, among the last 5000 messages to that item, newest first (`lookback`; IRIS has no index on it, so a
larger one costs a read of each), so a receiver that answers with another id gets the alert above. A DTL on the route is fine for the match, and the case holds what the operation sent (section 10). A negative code for
another message of a session that has already handed one to Shutter gets no case, and an alert naming that message. Each different refusal that opens no case has its own alert: another
message, another code or other words, also when the receiver sends no MSA-2 or always the same. The same refusal of the same message is not raised
again for a day. Where the message can't be told (no such control id, or one that two messages share), the same again may be another message's, so
repeats are counted and one alert gives their number, an hour after the first. After ten alerts for a receiver in ten minutes the tenth says so, and
the rest of those ten minutes go into one alert with their number and up to eight of their texts. That alert goes out with the first acknowledgement of any
kind after its time, so on a feed that falls silent it waits; meanwhile each refusal it counts is a warning in the namespace's event log. A control id used again more than 5000
messages later is not noticed: the newest message with it gets the case. Only ACKs on an HL7 service were tried, and only on stock TCP services.

**An answer that never comes (from 1.6.0).** Shutter can follow what a receiver was sent and what its application answered on that feed, and say so when
an answer is late. It is off until the receiver's entry in the site profile asks for it, beside the `watch` it needs:

```json
"app_ack": { "mode": "measure", "feed": "Lab Answers" }
```

1. **Measure for a week.** `feed` is the item in the watched namespace that the answers are sent to. `GET /answers` then gives, by message type, how
   many were sent, answered and refused, and how long the answers took. Many receivers answer some types and never others. It starts with what is sent
   from then on.
2. **Then turn it on,** with the types that are answered and a limit of your own, in minutes, 5 to 10080. After a week and 100 answers `GET /answers`
   suggests one: twice the time in which 99 of 100 came, and at least half an hour. Nothing is copied into the profile for you.

```json
"app_ack": { "mode": "on", "feed": "Lab Answers", "types": ["ORM^O01"], "limit_minutes": 240 }
```

A message past its limit joins one group per receiver on the Incidents page, which says how many wait, whether others were answered meanwhile or the whole
feed is silent, and not to send them again before the receiver has been checked. A late answer settles its message, and the group closes when none is left.
What was measured in the last eight days is judged too, so the first group can hold older messages. A refusal that has no case after ten minutes, because
its forward failed, joins a group of its own kind.

- **It says when it cannot tell,** on the card, in the Doctor and as a notice: with fewer than 20 answers matched so far; when more than one in ten of the
  last day's answers name no message it knows, or could be two messages'; when it is an hour behind; past 500,000 messages of one receiver; and when the
  namespace cannot be read. It judges nothing then, nor while it catches up after a stop, nor for a while after the machine's clock moved.
- **Every receiver that answers on a feed needs its own entry,** if only at `measure`. The answers of one with none count as answers that fit nothing.
  Where the feed's process names that receiver, the Doctor says which one it is.
- **A receiver that sends a transport ACK and nothing else cannot be followed:** nothing it sends tells a filed message from a lost one.
- An answer is matched by its MSA-2 and nothing else. Two different messages with one control id are left waiting, and counted.
- A message still in its queue has no clock running, and one your purge took before its answer came counts as gone, not as unanswered.
- It reads the headers of the receiver's item and of the feed, and of each message only MSH-9 and MSH-10, or MSA-1 and MSA-2. It takes no lock and writes
  nothing in your namespace. Shutter keeps the control id and the times for seven days after the answer, never a patient's number.
- It reads up to 1,000 messages a receiver every ten seconds, so a feed may go faster than that only for a while. Measured on 2026.2 and on 2027.1 build 109:
  after a stop, 100,000 messages and their answers were read in under 18 minutes, with 50 seconds of processor time at most, and took about 360 bytes each in
  Shutter's database.
- A receiver that gives both answers on one connection loses the second in the engine, as above. For one in `measure` or `on`, Shutter counts the engine's
  warnings, every ten minutes. It cannot read those answers, and with `StayConnected` 0 there is no warning to count.

### 9.10 Document exceptions

By default a failed MDM or ORU gets the ordinary case below, with the message copied whole into Shutter's store and its first 50 OBX and NTE values into the case's snapshot, and one over 2 MB gets no case. To have a receiver's documents and reports open metadata-only cases instead, at any size and with no copy in Shutter, pass the option to the plan and the apply (9.1, 9.2), which sets both switches:

```sql
SELECT Shutter.Setup_OnboardApply('DOCUMENTS', '{"document_receivers": "Results Out"}')
```

"At any size" means the 2 MB limit on a forwarded message is lifted, because the forwarder then sends the metadata and not the message. It is no promise about capacity, and a whole message posted to the intake is still refused over 2 MB.

Or set them by hand:

1. In the site profile, on the receiver's entry, add this. Saving it needs `Shutter_Configure`.

```json
"documents": {"enabled": true}
```

2. In the production's Portal page, on the **Shutter Forwarder** item, set **DocumentReceivers** to the operation's item name. The production picks it up on Update.

The Doctor's `documents_mismatch` (9.5) lists any receiver where only one of the two is on.

Then a failed MDM T01 to T11 there opens a case that shows the document number, the parent, every PID-3 identifier, the statuses and the delivery, and says what the message store holds for that document. **Nothing is resent from the case, and no model is involved.** The email is a notice with a link. A restricted document (TXA-18 V or R) shows its identity only to a holder of `Shutter_Approve`, as does the receiver's own wording of a refusal.

**What it can't tell you.** Whether the receiver filed the document, whether it holds another copy, or whether the identifiers name the right patient. Merges and identifier changes aren't read. A chain covers the messages to that one item back to the time the case states, so a retention purge or another route is outside it. A chain's messages are read one by one: a receiver with many messages a day may need a higher `chain_read_limit`, at the cost of a longer read.

**Reports (ORU).** An ORU counts when any OBX says ED or RP in OBX-2. A PDF sent as base64 under TX or ST reads as text, and takes the ordinary path. Its case shows the order (OBR-2), the report number (OBR-3), the result status (OBR-25) and every PID-3 identifier, with no result and no attachment. An ORU with only numbers or text stays as it is today. `"report_structures"` in `documents` names the message types that count, `["ORU^R01"]` by default.

A further message for the same order or report under another result status is said plainly on the case, both statuses named. That is all it reads of a chain: it doesn't say which message stands, or what changed. An ORU has no confidentiality field, so a report has no restricted view, and the identifiers show to any operator.

The document itself stays in the source's message store, subject to that store's retention. If it's purged, the case stays and says so. Fields and codes: `docs/CONTRACTS.md`, section 11.2.

### 9.11 Notices to your own alerts

From 1.6.0 Shutter can tell the alert process you already have that something waits for a person. It is off until the site profile says so:

```json
"notices": { "enabled": true }
```

| `events` (all of them by default) | You are told when |
| --- | --- |
| `approval_waiting` | a case starts to wait for an approval |
| `approval_expiring` | that wait ends within `approval_expiring_hours` (4 by default, 1 to 168), or is half over when it is shorter than twice that |
| `no_case` | failed messages have no case: a group opened on the Incidents page |
| `no_answer` | a receiver took messages and its application has not answered (9.9) |
| `cause` | a receiver refused messages for one cause |
| `cant_judge` | Shutter cannot tell whether a receiver answers |

Then plan and apply each watched namespace again (9.1, 9.2). The plan adds one item, `Shutter Notices`. Every 30 seconds it reads, in Shutter's namespace, what is due for
its own, and raises each as an ordinary alert of your production, which goes where your alerts go. Its source is `Shutter Notices`, if your rules sort alerts by source:

> Shutter: 2 cases for Lab wait for an approval. The first expires at 16:40. C-001042, C-001043. Sign in: https://shutter.example/shutter/ (notice 12)

> Shutter: 9 failed messages for Lab have no case (4 when last told). See group 17 on the Incidents page. (notice 13)

A notice names the receiver, case or group numbers, counts and times. It never carries a patient, a message's text or the receiver's words. The address is the profile's
`reminders.sign_in_url`, left out when there is none, and times are in its `feed.time_zone`, or UTC. No notice opens a case.

- **At most one in ten minutes** for each receiver and event; what comes meanwhile goes into the next one. An open group is told again a day later, and only if it has grown.
- **What is open when you turn notices on is not told,** except an approval that still waits.
- **By email instead,** through `Escalation Mail`, to the receiver's own `mail.to`: at once when the namespace has no `Shutter Notices` that is on, or no `Ens.Alert` that passes
  its alerts to somebody (the plan's `todo` says so: give Shutter's `Ens.Alert` a `PassTo`); and after five minutes when no alert appeared, as when that production is stopped. An
  approval at a receiver with no watched namespace goes by email too. The receiver's entry holds `"mail": { "to": ["lab.systems@example.nhs.uk"], "on": ["needs_person"] }`: both keys
  are required, `on` is for its outage emails (section 11), and the address must lie in one of `mail.allowed_domains`. With no address, no mail server set, or an address the server
  refuses, nobody is told: the Incidents page and the Doctor say so, by receiver and reason.
- **In shadow mode** nothing is sent, by either route.
- A stop of the machine between the alert and its record can raise it a second time.

**An account for your productions without `%All`.** Productions run as `_Ensemble`. On a stock instance it holds `%All`, and there is nothing to do. Where you have cut it down, a
production that holds Shutter's items **does not start** until that account may read the database Shutter's classes are in: measured on 2026.2 and on 2027.1 build 109. The plan checks
this first, says so in `error`, and the apply then changes nothing. Give the role that IRIS keeps for that namespace's production READ on the database, in the Management Portal
(System Administration, Security, Roles) or in a terminal, for a namespace `PATHOLOGY` and a database whose resource is `%DB_SHUTTER`:

```
Set $NAMESPACE = "%SYS"
Do ##class(Security.Roles).Get("%EnsRole_ProdPrivs_PATHOLOGY", .p)
Set q("Resources") = p("Resources") _ $SELECT(p("Resources") = "": "", 1: ",") _ "%DB_SHUTTER:R"
Write ##class(Security.Roles).Modify("%EnsRole_ProdPrivs_PATHOLOGY", .q)
```

READ was enough for everything Shutter runs there, the notice service included. Where Shutter's data is in a database of its own, give it READ on that one as well: without it
the production runs, its event log names the role and the right, and the notices go by email. Only a user holding `%Admin_Secure` can see this account's rights, so a plan
read by anybody else says nothing about them.

**To stop them,** take `enabled` out or set it to false: the item stays and raises nothing. Taking the namespace off (9.7) takes the item too. Before you go back to a version
before 1.6.0, take the whole `notices` key out of the profile: an older version refuses to save a setting it does not know.

### 9.12 Refusals with one cause (from 1.6.0)

A receiver can refuse a hundred messages in a morning for one reason, such as a test code its table does not have. Shutter can put a receiver's
refusals in one group for each cause on the Incidents page, with how many there are, who to call and what to check first. It is off until the
receiver's entry in the site profile asks for it, beside the `watch` it needs:

```json
"refusal_causes": { "enabled": true, "adt_items": ["ADT to Lab"], "rules": [
  { "id": "lab-code", "cause": "unknown_code", "label": "Test code not in the lab's table", "code": "103", "call": "Lab systems, 01632 960200" },
  { "id": "no-patient", "cause": "patient_not_found", "label": "Patient not known", "phrase": "Patient not found" } ] }
```

1. **Start with no rules.** Every refusal from then on joins one group, which counts the codes the receiver gave. They show which rules to write. What
   was refused before the switch stays as it is, one case each. A code is shown when it is one word with a digit or an underscore in it and fewer than six
   digits. Anything else in that field could be a patient's number or name, so take it from the case. Of a document, only short codes and those that your rules name are shown (below).
2. **Then write the rules.** The first that fits wins. `code` is the receiver's ERR-3, whole, or the code in an ERR-1 as HL7 before 2.5 has it. `phrase` is
   how MSA-3, ERR-7 or ERR-8 begins, in the same letters, up to the end of a word. With both given, both must fit. Shutter never searches the middle of a
   text, so take the words from a case and leave out the part that changes. A refusal the receiver's `duplicates` entry describes needs no rule.
3. **Name the items that send this receiver its registrations** in `adt_items`. Without them Shutter looks at the receiver's own item.

`cause` is one of `unknown_code`, `patient_not_found`, `demographics_mismatch`, `merge_failed`, `duplicate`, `character` and `other`. Three of them have Shutter look
at what was sent before, in the last seven days, about the patient of each refused message:

| Cause | What the message then says |
| --- | --- |
| `patient_not_found` | Whether an A28, A31, A01, A04, A05 or A08 for the patient failed on its way there or was accepted, with its header. With none it says how far back Shutter read, never that there is none: the patient may have come with the go-live bulk load. Where a message could not be read in full it says that it can't tell |
| `demographics_mismatch`, `merge_failed` | Whether the NHS number was also sent with another hospital number, naming the header and not the number. The receiver may have tried to merge the two by itself. Shutter merges and corrects nothing: the PAS team decides which record is right |

Shutter sees a failed merge only when the receiver refuses the message. One that waits in the receiver's own queue can't be seen from here: check that queue too.

**When the cause is mended,** send or type in what is still needed, then close the group, and its cases with it if you like. The next refusal for that
cause opens a new group, which names the closed one. A group closes by itself when all its cases are closed.

With the switch on, a refused admission or appointment (ADT, SIU) and a document notification (MDM T02) also show on their case what the receiver answered
and what the engine holds, as orders and results do. A model is given none of that. Of a restricted document (TXA-18), and of one whose message is no longer in
the engine, only codes and places are shown: the receiver's words are in the Message Viewer.

- **On a feed of its own** (9.9) the receiver's words are in the answer, so `app_ack` must be at least `measure`. Else those refusals join the group with no cause.
- **A refusal that comes later joins too:** a message that got no answer or no connection at first, and is refused when it is sent again, joins its group within about a minute of
  the refusal, for as long as its case is open and no older than seven days.
- **Some refusals join no group:** one whose delivery Shutter can't find in the engine. It looks again every minute while the case is open, for seven days, and the Doctor counts those it
  has not found.
- **A document's code** is shown when it has one to three digits and at most three letters before them, as on the document's case, or when one of your rules names it. Any other could hold a name or a number of the patient's, so the group counts the message without a code.
- **What it reads:** while there are messages to look at, and every ten minutes at most, up to 5,000 headers of those items, for about ten seconds at most, and of each
  message MSH-9 and the first fifty numbers of PID-3 and MRG-1. While refusals keep coming it waits for the rest of them, two minutes at most. Once a minute it also
  reads the headers and the event log rows of the messages whose open case is in no group, fifty of them every ten seconds at most. It takes no lock and
  writes nothing in your namespace. The numbers are compared and not kept: a group holds your rule's label, a code, header and case numbers, and times.

## 10. What a watched namespace does not get

Say these plainly to whoever owns the feed.

- **Further messages for the patient.** Before a write Shutter reads the patient on every visit it can see. By default an
  in-patient movement on another visit shows on the plan and doesn't stop the resend; a cancel, merge or discharge on the case's own
  visit, or a change to the record, still stops it. A stored profile that doesn't name the setting reads it so after an upgrade on a site's install, and stop on a demo's. To have another visit's
  movement stop the write for a person, as 1.1.0 and 1.1.1 did, set `"further_messages": {"in_patient_movement": "stop"}` in the site profile's JSON (`GET` and `PUT /api/shutter/site-profile`,
  section 9; the Site profile page keeps it as stored). The demo's profile keeps the stop (CONTRACTS 6.4 and 6.5). It can't see a change made by hand
  at the receiver, or a message on a route the index doesn't watch once the index has passed it. In a watched namespace it reads every
  HL7 header since the case's own at each write, for at most 30 seconds (`further_messages.scan_seconds`), and a read that runs out blocks the write (`FURTHER_NOT_READ`). Nothing holds the feed during a
  correction, and a person who reinvestigates a stopped case meets the same stop until they close it by hand, or, where it is only another visit's movement, an approver releases it on the case page for the rows they read.
- **A forwarder sign-in can open a case for any receiver.** An invented movement goes to a person, as the source can't be proved, but a genuine message posted again passes
  that check, so at a tier that releases by policy (9.6) it can write with no approval. A user per namespace does not close this (section 3.5), so that password deserves an integration credential's care.
- **A message accepted by a transport ACK and then lost downstream raises nothing in Shutter,** unless its application answers on a feed of its own and the receiver's
  `app_ack` waits for that (9.9). The engine completed it, so no alert comes and no case opens. The same goes for an operation with `GetReply` off. A negative ACK on
  a feed of its own opens a case only with the process in 9.9.
- **Non-ADT messages have no recovery.** Orders, results and documents open a case and escalate, and a person decides: the case says what the
  receiver did, since the message may be sound. They do not group: 5 failed results are 5 cases. A receiver with a `watch` block also gets one outage for the time it is down (section 11), and its cases are listed with it; without one, an outage is one case per message, not an incident.
- **An MLLP operation retrying forever (`FailureTimeout` -1, the stock TCP operation's default, which the plan now warns of whether
  the item sets it or inherits it).** The alert opens a case on the first failure, even in a short outage, and the engine goes on
  retrying. When the system returns the messages go through by themselves, in order, and no alert says so: the case still reads
  escalated and shows no later messages. Read the message trace before anyone re-enters an order by hand. At a stock HL7 TCP operation whose receiver also has an API, Shutter refuses the resend while the engine is trying, and closes the case when the engine delivers, in words that say only what the acknowledgement can claim (measured on 109, on ADT). A site's own operation class, or a receiver reached through a business process, is not read that way: keep `FailureTimeout` 0 there.
- **`QueueCountAlert` reaches your own alert consumer but opens no case,** and a router's validation refusal, with `AlertOnError` off on
  the router, is only logged: no alert, no case, and its header reads Completed.
- **A forward is retried only while nobody answers.** While `Shutter.Production` is stopped (or a gateway answers 502, 503 or 504, or nothing does), a
  forward waits in the forwarder's own queue and is tried again for the item's `FailureTimeout`: 300 seconds as onboarding sets it, 0 tries once (a namespace onboarded
  before v1.1.0 still reads 0: change it on the item), -1 never gives up.
  The feed does not wait. When that time runs out, or on a wrong password, an over-long body or any other refusal, it is a warning in that namespace's
  event log, an alert to the site's own consumer and `refused_72h` in the Doctor, and no case. A 202 that names no case, from a proxy or a wrong `IntakePath`,
  counts as a refusal too. Restoring the service after that does not bring it back.
- **A hard dependency on Shutter's database.** After the apply the production needs it. With that database dismounted, a failing
  operation's job terminated with `<PROTECT>`, the site's alert consumer received nothing, and the production would not start until it
  was mounted again. Before a failover, a restore or moving it, take the namespace off or plan for it.
- **A message sent to two receivers** gives one forward per receiver that fails, each carrying the message that operation was sent, so a DTL's change
  stays in the case and in any resend. An item that takes no HL7 (a connector taking its own message class) gets the session's first HL7 message, the service's.
- **A session that sends one item several different messages opens no case from an alert.** An alert does not say which message of its session failed, so a
  splitting DTL, a process sending two, or a batch service keeping one session gets a warning and an alert to your consumer naming each message by control id
  and header, once, and no case: read their status in the trace. The same goes for an item that takes no HL7 when the session's messages name more than one
  patient. On the acknowledgement feed the control id does name the message, so the first negative code gets its case, and one for another message of that
  session gets the alert in section 9.9.
- **Alert words Shutter does not know are not read as "not delivered".** A site's own class's words, a `QueueWaitAlert` on a message still being tried, or a
  connection lost after the frame went (`ErrOutConnectionLost`) open a case with an uncertain outcome that matches no entry that resends, so it goes to the board or a person.
- **Nothing over 2 MB, and nothing that is not HL7.** The intake answers 413 or 400, so a large MDM or ORU with its document inline, or a FHIR
  body, is a warning in the event log and no case. A smaller MDM's document is copied whole into Shutter's store, and its first 50
  OBX and NTE values into the case's snapshot: a governance question for the trust. A receiver with a document profile (section 9.10) avoids both for MDM and for an ORU with an attachment.
- **The prevent-failures route (section 7) through a stock routing engine** can name the wrong reason: the engine holds the message, but
  the case reads as a schema failure of the standard the message itself names, because the header's source is the router. Use
  it through a process that checks the category, as the demo hospital's does, or test it first with your feed.
- **Same-instance only:** the links on a case open Shutter's copy of the message, not the source namespace's; `originHeaderId` on the
  case gives its header id there.
- **The cross-namespace timeline** reads Shutter's own connector table only: on a site's stock production it finds no earlier or later
  messages.

## 11. A receiver's outages (v1.1.0)

Shutter watches configured HL7 TCP operations without contacting their receivers. It groups outages, shows whether the
engine is retrying or messages have settled, preserves unresolved exceptions, and shows the site's next action and contact.
It resends an outage's messages that never arrived only at a receiver whose entry says `engine_resend`, after one approval,
through Engine Resend (1.4.0, CONTRACTS 17.8). That is outage recovery: each message is completed in the engine, as far as the
entry's `ack_level` says, or closed as already delivered on the receiver's declared duplicate answer, and nothing is read at
the receiver, where a case's recovery through the receiver's API is verified in its receipt and history. A case at an
`orders_results` receiver gets its findings and goes to a person, with no resend from the case. At supported stock TCP routes, it also prevents Shutter's ADT API recovery from competing
with the engine's delivery (section 10).

**11.1 The watch block.** A receiver is watched when its site profile entry has a `watch` block naming the production item
that delivers to it; with none, nothing below happens for it. The keys (CONTRACTS 6.4), each checked only when present:

```json
{
  "name": "Lab Orders Out",
  "category": "orders_results",
  "tier": 3,
  "watch": {"namespace": "PATHOLOGY", "item": "Lab Orders Out"},
  "runbook": "Restart the listener on the receiving server, then tell the lab desk",
  "call": "Lab desk, 01632 960000",
  "approvers": ["the lab's on-call"],
  "ack_level": "commit",
  "duplicates": {"behaviour": "unknown"},
  "settle_minutes": 10,
  "window_minutes": 5
}
```

- `watch` `{"namespace", "item"}`, both required: the item is read, never changed.
- `runbook` and `call`: your own words, printed as written, for what to do and whom to call.
- `approvers`: names, shown as who may approve here; with none, `approvers.escalation`.
- `ack_level`: `connection` (the default), `commit` or `application`, on any category: what a Completed header proves at
  this receiver, as you declare it (section 9.9). It is never rounded up.
- `duplicates` `{"behaviour", "code", "phrase", "refers_to"}`: `refuses` (with the ERR-3 `code` or the exact MSA-3
  `phrase`), `files_twice` or `unknown` (the default). At a retrying receiver the outage says which, beside "entering one by
  hand first is your downtime procedure's call".
- `settle_minutes` (default 10) and `window_minutes` (default 5), whole numbers of 1 or more; `resend_approval_minutes`
  (default 15) validates and has no use in this build.
- `engine_resend` (1.4.0): `true` lets an approver approve the outage's offered messages, the ones that never reached the
  receiver, and the item `Engine Resend` sends them again one at a time, in order (CONTRACTS 17.8). On a
  `current_state` or `history_of_record` receiver it needs `ack_level` `application`. `hold` and `mail` validate too. The
  Doctor lists any of the three a profile declares in a build without its item in `outages.declared_not_in_build`,
  "declared; not in this build", so a block never appears to enable what the build lacks.

Saving the profile voids every approval given and not yet dispatched (`APPROVAL_SITE_PROFILE_CHANGED`), so add a watch
block when nothing is waiting to be sent.

**11.2 The readings.** The item `Receiver Watch` (in `Shutter.Production`, and added by `InstallInto` in shape B) polls every
5 seconds from Shutter's own production job. Per watched receiver it reads, in the watched namespace, the production's state,
the item's status, adapter state, queue, the oldest header to the item reading Delivered (the head message), the job list's
active message, and the item's `FailureTimeout`, `DefCharEncoding`, `ReplyCodeActions`, `GetReply` and `StayConnected`. It
opens no connection to the receiver and writes nothing in the watched namespace. Every value is stamped, and a failed read
is stored as unknown, never as healthy. The reading is one of `healthy`, `slow` (connected, with a queue), `down`,
`refusing` (the head message refused and tried again), `not_answering` (the head written and no reply), `cant_tell` and
`unknown`; a receiver whose row its watcher has not written for 60 seconds reads `unknown` with its last stamp.
`GET /api/shutter/outages` answers every watched receiver's reading as `receivers` (CONTRACTS 17.3).

**11.3 The outage.** One per receiver, opened when every poll across 30 seconds reads down, when the head message stays
refused or unanswered across two polls while the operation tries it again, or, at an operation that finishes with messages
by itself (`FailureTimeout` 0 or above), on one new Error header whose every attempt says the connection never opened. A
queue's depth alone opens nothing.
The states are CONTRACTS 17.2's:

- `open` while the engine owns everything queued; `draining` once the adapter reads connected and `Status` OK at a
  retrying operation; a dirty read returns it to `open`.
- `closing` when the queue is 0, no head message is read and no header of the window is Queued or Delivered, on two polls
  5 seconds apart. Every header of the window (from the open less `window_minutes` to the drain) is then read and counted by
  what happened to it, and the engine's own alerts for the item in the window are kept beside the record. More than 1,000
  that did not complete are more than one close reads: the outage goes to a person, with their number.
- `closed` when no header of the window ended in Error. With any, `needs_person`: "N messages failed and were not offered;
  a person reads the trace". Since 1.3.0 an outage with failed messages that never reached the receiver reads `offered`
  instead and lists them, and since 1.4.0, at a receiver whose entry says `engine_resend`, one approval has the engine
  send them again (CONTRACTS 17.2, 17.8).
- `needs_person` also when `settle_minutes` pass with the queue never at 0 (a busy feed).
- An outage open an hour or more says "Down longer than the site's limit: the lab's downtime procedure applies."

The cases opened by the receiver's failures in that time are linked to it and listed as `openCases`. A link is no authority
to close one: a linked case is resolved only when it is a failed delivery whose own delivery header reads Completed with an
acknowledgement level established; every other one stays open, with its reason. A closed transport outage can leave
urgent clinical exceptions unresolved: it lists them and settles none of them. The outage's words (`words`: `first`, `do`,
`call`, and `critical` at an `orders_results` receiver) are composed on each read from the row, the reading, the profile
entry and what the build holds, and say "Recovery attempts initiated by Shutter: N.", the messages Shutter itself has sent for the outage: 0 unless an approved engine resend has run (1.4.0).

**11.4 The acts.** `POST /api/shutter/outages/{id}/acts` (an approver's, with `X-Requested-With: Shutter`) takes
`{"act": "pause", "until": "<UTC time>"}`, for a receiver down on purpose until a time, or `{"act": "close", "reason": "..."}`.
The person recorded is the signed-in user. An act the row does not list (`acts`) is refused, 400, and the row is left as it
was; an operator's session reads every route and is refused here with 403. Since 1.3.0 **Read again** computes the offered set afresh; since 1.4.0 an approver approves that set with `POST /api/shutter/outages/{id}/approvals` (CONTRACTS 17.8).

**11.5 The Doctor's lines.** `SELECT Shutter.Setup_Doctor()` has `outages`: the count open and by state; per watched receiver
its reading, stamp and settings with where each came from (`item`, `class_default` or `unknown`), `SaveReplies`, and
`reply_actions_note` where the item's `ReplyCodeActions` is not the engine's default; `approvers_missing`;
`policy_version`; `routers_validating` and `alert_on_error_off` in each watched namespace (a router's validation refusal,
and an operation with `AlertOnError` off, reach no intake); and `declared_not_in_build`. `missing_items` names `Receiver
Watch` when the production lacks it. `release_sweep.engine_unreadable` counts the cases waiting on the engine whose record
the Case Releaser could not read on its last sweep.

**11.6 Who is told.** By default nothing tells anyone an outage has opened. Since 1.3.0 the Incidents page shows each
watched receiver and its outages, and Outage Mailer, an item a site adds and switches on per receiver, sends one email per
outage state the receiver's entry names, at most one every 10 minutes, naming the receiver, the counts and the page, never
a patient. Inside those ten minutes "opened" and "closed" are dropped; "a person is needed" is kept, and goes once they are
over if the outage still needs a person. The engine's own alerts still reach your consumer whether or not outage mail is on
(`Site Alerts` after onboarding), so put the address of Shutter's outages there,
`https://<your Shutter host>/api/shutter/outages`, or the web application's `/shutter/index.html` for the cases, in the
alert's text or your on-call's notification. The `runbook` and `call` lines are for whoever opens it. A watcher that stops
shows as `unknown` with its last stamp; nothing outside Shutter checks that it runs.

**11.7 Limits.** What Shutter does not do or cannot see here, measured on two stock builds (109 and 2026.2) with fake
listeners on the loopback address of a test instance:

- **What Shutter sends.** At an operation that retries (`FailureTimeout` -1, the stock default) there is nothing to resend
  and Shutter sends nothing: the engine goes on attempting delivery, in order, when the listener is back; a refusal, a
  stopped production or a changed setting can still stop one. A `FailureTimeout` above 0 is bounded retries, not "no
  retry". Shutter resends an order or result only through the outage resend, after one approval, at a receiver set up for
  it (CONTRACTS 17.8). It never edits, re-encodes, transliterates or reorders a message, never passes a
  new body or target to the engine, and never suspends, discards or reorders a message in the engine's hands, even when one
  refused message at the head of a retrying queue blocks everything behind it: it names the message and a person acts.
- **The patient check before a resend (1.4.0).** At an `orders_results` receiver an order or result with an order
  number is held by a newer message on the same or a linked order, by a newer message for the same patient that can't be
  shown to be about other orders, by a merge or an identity change of the patient after it, and by an unresolved case that
  is not on another order (CONTRACTS 17.8). Any other message is held by every newer message for the same patient, a merge or a change of the patient's number among them
  (MRG-1 names it: the older message would bring the old number back), and by any unresolved case for the patient there, an unresolved merge
  of the patient too. A merge is held in the same way for the patient it merges. "Newer" goes by when a message was first sent, whoever sent it again. A newer message
  counts once the engine has delivered it or still has it, when a person recorded it as typed in, when the receiver said that it
  already had it, and when it failed and the engine's log doesn't rule out that the receiver has it: no answer came (a read timeout or a
  lost connection), the connection broke while the message was written, the answer was no refusal of this message, or the log has no row
  for a message in Error. The reason says "may have reached the receiver": check there. If the newer one arrived, nothing more is needed: Shutter doesn't send the older one, and if that one has a case, close it
  by hand. One that the receiver refused, or that no
  connection was ever opened for, counts only on the same or a linked order. A newer message that doesn't say which patient it is for holds too: no PID segment, no number in PID-3, or
  the same number with no assigning authority, in MRG-1 too. What is about no patient holds nothing without one: acknowledgements, master files, queries,
  bed status (A20), blocked and reopened slots (S23, S24), and a laboratory's results whose every specimen is marked as a control (Q in
  SPM-11). Display text (UDM, DSR) can be a patient's result, so it holds. A control result without that mark holds, so ask the laboratory system for it. A message that somebody corrected with "Edit and
  Resend" in the Message Viewer isn't offered again. The check reads merges and identity changes only where they pass through the watched
  namespace; one made elsewhere is not seen. Its cost, measured on build 154: a set of 50 candidates with 2,000 newer
  headers to the item and 5,000 ADT bodies in the namespace took 3.5 s, each body read once for the set; past 2,000 newer
  headers (the set's own among them count too) or 5,000 ADT bodies a candidate is held, and so is one without an order number past
  20,000 newer messages that failed. At a receiver that takes more than
  that between a failure and the close, the messages from the outage's beginning are held for a person, each with this reason.
- **A receiver that takes messages and never answers, at an operation that does not try again** (`FailureTimeout` 0) opens no
  outage: each message fails after its response timeout and opens its own case, the next one waits its turn, and the
  receiver reads `cant_tell` with its queue beside it. Watch that queue.
- **No probe.** Shutter never opens a connection to a receiver to see whether it is up. Measured: a connect-and-close probe
  reads a busy healthy listener as down and a hung one as up, logs a warning at the receiver each time, and, badly timed,
  caused the very failure it was looking for. The engine's view is of its own connection, so a network, DNS or VPN fault
  reads as down or can't tell, never as the receiver's fault. TLS on the operation was not tried: a TLS failure's words read
  unknown.
- **Delivery, not diagnosis.** No result value is printed, weighed or sent to a model. Shutter does not assess clinical
  urgency. If delayed reporting may require clinical action, contact the laboratory using the site's critical-results and
  downtime procedure. Do not re-enter or amend a result solely from this page.
- **An acknowledgement proves what the site declares.** A plain AA leaves nothing in the engine that tells an application
  ACK from a commit ACK, and no positive reply is stored on stock settings. The level shown is the site's word, never
  rounded up, and never "Verified" at an MLLP receiver. An AA that carries a warning or an ERR segment is invisible to
  Shutter. On the stock `ReplyCodeActions` the engine does not check that a reply names the message it answered. Where an
  operation's reply actions complete on anything but AA and CA, or `GetReply` is off, or a site's own subclass overrides the
  reply handling, Completed can mean a refusal or that nothing was awaited (section 9.9), so no level is shown: "IRIS marked
  this delivery Completed. Receiver acceptance has not been established." A whole-message ACK does not establish that every
  patient or result group was processed, and a product name cannot establish an installation's ACK, duplicate or correction
  behaviour. A transport ACK followed by silence raises nothing in IRIS, so no case opens; what can be waited for is in 9.9. A receiver's own suspense queue,
  or a restore of it from backup, can undo a Completed: Shutter reads the engine, not the receiver.
- **A hand entry at the receiver is invisible** over HL7. A declared `duplicates` behaviour is the site's word; after the
  receiver's own retention has passed, a duplicate may read there as a new message.
- **Characters above ASCII.** On stock settings a UTF-8 e with a grave accent (U+00E8) and no MSH-18 is stored as two characters and goes out as the
  same two bytes it came in with; a Latin-1 byte read by a service set to UTF-8 becomes `?` and takes the next byte with
  it, which can be a `^` or a `|`, so later fields move along by one, with a commit ACK to the sender, Completed on every
  copy, no log row, and the original bytes gone from the stored message. Shutter cannot detect or repair that, and the
  engine's own retries send it as stored, as they do a truncated body or an identity fault inside a message: Shutter reads
  identifiers, never corrects them. `Charset` does not exist on HL7 TCP items.
- **Orders and results across patients.** Only the patient check before a resend (above) reads merges (A40, A47) and
  identifier corrections, and only to hold a message: for an order or result with an order number those sent to any system, for
  any other message those sent to the same receiver. A case on an order or
  result does not, and arrival order is not proof of order and result, cancellation or amendment order.
- **"Still in the engine's hands" is read for stock HL7 TCP operations.** A site's own operation class, or a receiver
  reached through a business process, is not read, and the ADT guard does not apply there: keep `FailureTimeout` 0 at such
  a receiver that also has an API. At a stock HL7 TCP operation the guard holds in both orders (approval first, or the
  engine first). An ADT message whose first attempt reached the receiver and whose operation then gave up is blocked
  `RECEIVER_MAY_HOLD_IT` for a person. A subclass of the stock operation with its own reply handling is watched with its
  behaviour marked unknown. A case waiting on the engine is judged by the Case Releaser every few seconds; while the
  engine's record can't be read it stays blocked and is counted in the Doctor's `release_sweep.engine_unreadable`. An
  incident's item blocked `ENGINE_STILL_TRYING` stops its chain, as an escalated case does.
- **Operations with `StayConnected` 0** read disconnected whether the receiver is up or down, so they can only be judged by
  their next send, and the reading says can't tell. A silent network drop with no FIN was not measured. A hung listener
  reads connected until a read times out.
- **Counts of attempts are undercounts.** The engine logs a row only when the words change, so the attempts are read from
  the header's own description where it says so, and otherwise as "at least once". A namespace's surviving log rows do not
  prove a complete attempt history: an attempt cut off by a forced stop or a crash leaves no row, so a message whose life
  crosses a production start or an active message put back on a queue is never offered again, and a person sends it.
- **Failures the intake never hears** (a router's validation refusal with `AlertOnError` off, a batch, a message over 2 MB,
  a FHIR or document body) get no case. The outage does not depend on the intake, so it can still open at the operation; a
  router's refusal never reaches the operation and gets neither. A target with no header to it is invisible: nothing reaches
  the item and nothing is read. A no-retry operation with `AlertOnError` on makes one case per failed message; those cases
  are linked to the outage. Whether a long or flapping outage makes more cases from the site's queue alerts was not
  measured.
- **A busy feed may never read a queue of zero,** so after `settle_minutes` the outage goes to a person.
- **A sender replaying older messages after the close** opens a new outage or none: nothing is held back.
- **Times** are read from `TimeCreated` as stored; a clock jump is not corrected.
- **The engine's alert words** are kept to 300 characters, as JSON text: whatever shows them must escape them, never render
  them as markup.
- **Restore, mirror, test copy.** A restored engine, a mirror failover mid-run, or a test copy refreshed from live are not
  guarded: there is no instance identity and no monotonic reference, and the outage watcher is not established as safe
  across a failover or the loss of Shutter's database.
- **No board on any order or result,** no catalogue entry for orders and no correction sequence: an order or result case
  gets its findings and goes to a person. The patient check reads order numbers (placer and filler) since 1.4.0. No probe.
- **Since this section was first written:** 1.3.0 added the offered list of messages that never reached the receiver,
  the outage email (Outage Mailer) and the findings on characters, reply words and OBX (working end to end since 1.4.0),
  and 1.4.0 the resend of the offered messages, orders and results included, after one approval at a receiver set up for
  it (CONTRACTS 17.8). 1.5.0 added Ask Shutter to the site profile's set-up. **Still not in this build:** an agent's
  summary of an outage, and the hold on a patient's ADT traffic (it was not built, so none of its measurements ran).
- **Not measured for this version,** so the words on these points say unknown rather than claim: the engine's `Status`
  through an AR retry loop, after an AE, and after a no-retry receiver returns on an idle feed; the job list's active message
  under retry; whether a header completed after retries keeps its earlier rows.
- **Every receiver behaviour measured is a fake's.** No real laboratory system, order communications system or integration
  engine has been tried, and every reply wording in the measurements was made up for the test. What a real system answers
  to a duplicate is the site's word in its profile and nobody's measurement.

## 12. A FHIR R4 receiver

One FHIR R4 receiver per install can be repaired over FHIR: one ward move on an existing, in-progress Encounter at
InterSystems IRIS for Health's own FHIR R4 server, off until the entry's `recovery_enabled` is set. The entry, what stops a
case and the limits are in [fhir.md](readme/fhir.md). A demo install comes with the profile set up against its test FHIR
server, for scenario S35 ([fhir.md](readme/fhir.md#try-it-s35)); a site install comes with none of it. The site steps:

```
# 1. The entry: GET /api/shutter/site-profile, add the receiver entry of fhir.md with "recovery_enabled": false, PUT it back.
# 2. In a terminal, in Shutter's namespace: the credential and the four items.
Do ##class(Ens.Config.Credentials).SetCredential("FHIRServer", "<user>", "<password>", 1)
Write ##class(Shutter.FHIR.Install).PlaceItems("<host>", "<port>", "FHIRServer", "<TLS configuration, or empty>").%ToJSON()
# 3. The conformance run, against a TEST instance of the same server software: it creates and deletes resources.
FHIR_PASSWORD=<password> python3 tests/conformance/fhir_conformance.py --base https://<test host>/<base> --target iris --user <user> --proof proof.json
Do $SYSTEM.Status.DisplayError(##class(Shutter.Store.FHIRProof).ImportFile("<receiver name>", "<path>/proof.json"))
# 4. Confirm (items_problem empty, endpoints_agree true, proof "matches"), then PUT the entry again with "recovery_enabled": true.
#    "matches" means a measurement is on record for this server software, as the last statement Shutter read names it (before any case has read the server, only that one is on record); the gate compares it with the server's own statement at every decision.
Write ##class(Shutter.FHIR.Install).Doctor().%ToJSON()
```

Once it is on, an edit of the receiver's `fhir` block between a person's approval and the write ends that case "not applied" (`fhir_endpoint_differs`). The host and port of FHIR Receiver and FHIR Out are the site's settings and are not tied to the approval: changed after it, the write goes to the new address. A server or gateway that sends no ETag on a Patient or Location read stops every case at dispatch. One answer has no overall time bound: the size cap ends a read, and each wait ends on the adapter's response timeout (at most 15 seconds with no byte), so a receiver that keeps sending slowly holds the item and the cases behind it wait.

## The publisher: Shutter's read-only tools for an MCP client

On the AI Hub build the install makes the web application `/mcp/shutter`: IRIS's own MCP gateway (`%AI.MCP.Service`)
serving `Shutter.Publish.Tools`, read-only (cases, incidents, evidence, plans, events, precedents, health), with the
patients' identifiers replaced by tokens and an audit row per call (`docs/CONTRACTS.md`, section 15). The core edition
has no gateway; the Doctor's `publish.available` says which build this is.

- **Who may read:** a user who holds the resource `Shutter_Publish`: operators and approvers do (`Shutter_Operator`
  carries it), the forwarder and the public demo's visitors do not. The application asks for a password.
- **From an MCP client** (a desktop assistant, an IDE, your own agent): run the sidecar the image ships with an HTTP or
  SSE transport and point the client at it; the client sends its own HTTP Basic credentials (or a bearer), which the
  sidecar passes through to Shutter, so each person reads as themselves. Inside the container, with a small TOML:

  ```
  cat > /tmp/shutter-mcp.toml <<'EOT'
  [[iris]]
  name = "default"

  [iris.server]
  host = "127.0.0.1"
  port = 1972
  username = "operator"
  password = "shutter"

  [[iris.endpoints]]
  path = "/mcp/shutter"
  EOT
  iris-mcp-server -c /tmp/shutter-mcp.toml --transport http://127.0.0.1:8765 run --iris-host 127.0.0.1 --iris-port 1972 --iris-endpoint /mcp/shutter
  ```

  The client's MCP address is then `http://127.0.0.1:8765/mcp`; the tools appear as `mcp_shutter_ListCases`,
  `mcp_shutter_GetCase` and so on. The `[iris.server]` user is the sidecar's own connection to the superserver; the
  reader's identity comes from the client. A stdio transport carries no client credentials and is refused by the
  publisher; the server's `--help` lists the transports and the TOML keys.
- **From a script:** the gateway answers only the sidecar (a direct call gets 502 `GATEWAY_REQUIRED`), so a script talks to
  the sidecar's HTTP transport with the MCP protocol and HTTP Basic.
- **Nothing here writes.** Approvals, reinvestigations and closures stay in the app and its API, under their own
  resources and the `X-Requested-With` header.
