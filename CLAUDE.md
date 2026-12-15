# QC app (QCApp) - instructions for Claude

This repo is the **QC app**: QCApp, the main TNA web app (T&A, F&D, Employee Master, Settings, Production Pay,
God Mode / Global Admin) and the phone app. It is live: clients pay people from it. Treat every change as one that
real users will meet.

## The TNA apps and what we call them

| We say | Repo | What it is |
|---|---|---|
| **QC app** | `lafraseuys-png/tna-qc-prod` (this repo) | QCApp: the main TNA web app and the phone app |
| **GAA app** | `lafraseuys-png/tna-admin` | TNA Admin: central admin for every TNA node. A "node" is a server that runs QCApp |
| **Tickets app** | `lafraseuys-png/tickets` | TNA Africa Support: the ticketing app |
| **Zelri app** | `lafraseuys-png/Zelri-dev-qc` | Zelri Portal. That repo also holds the `tna-skills` plugin |

## Read these before you change anything in their area

- `HANDOFF_TNA_full.md`: the Global Admin and tenant deployment project (written 5 Oct 2026). Section 0 has the working
  rules and the hard security constraints.
- `PHONE_APP_README.md`, `android/CLAUDE.md` and `www/CLAUDE.md`: the phone app. A wrong APK or update channel can burn
  paid face licences. Those files say what never to change and what to warn the developer about first.

## Run it

- Needs Node.js and SQL Server. Run `npm install`.
- Settings live in `secrets.env`, which is never committed. `PORT` must be set there: the server stops without it.
- Start: `npm start` (`node server.js`).
- `npm run build-css` rebuilds `public/css/styles.css` from `input.css` (Tailwind).
- `npm run preview:mobile` runs `tools/mobile-preview.js`.
- QC and production share the same tenant databases. There is no safe "just try it" on live data.

## Test it

- `package.json` has no test command. There is no single test suite.
- Check scripts that exist: `scripts/test-demo-modules.js`, `scripts/test-phone-licence-guard.js`,
  `tools/release-check.js` and `scripts/check-push-setup.ps1`. Read a script before running it.
- Checks that always apply: `node --check` on every changed `.js` file; a new route answers 401 without a login and 200
  with one; a screen opens with no JavaScript errors in light and dark at 1366 wide; read-only counts before and after
  any data change, with a preview or dry run first.
- **In a cloud session (claude.ai) the app cannot run**: there is no SQL Server and no `secrets.env`. Run
  `node --check`, say plainly what was not tested, and leave the rest for the dev PC or the QC server.

## Where things are

- `server.js`: the app. `logic_*.js` in the root: the server logic, one file per area (`logic_ga_*.js` is Global Admin).
- `routes/`, `services/`, `utils/`, `middleware/`, `config/`: the rest of the server.
- `public/`: the web front end. `www/` and `android/`: the phone app. `scripts/` and `tools/`: build, publish and check
  scripts.

## Rules for this app

- **Hard security constraints** (`HANDOFF_TNA_full.md`): never change the Armatura licence request logic; only the
  bcrypt hash of the TNA claim code goes in the repo, never the code; price book prices are TNA cost prices and are
  never shown to the End Client.
- **Ask the grade question on every TNA build:** is it for Essential, Standard and Enterprise, or only some of them?
  The rules are in `utils/systemGrade.js`.
- **A server file change needs a restart, and a restart is the user's decision.** Server files are `logic_*.js`,
  `routes/`, `services/`, `utils/` and `server.js`.
- **One shared copy** of a shared component (for example `public/js/tna_range_picker.js`). Never a second copy inside a
  screen's own file. Bump the `?v=` of a changed script or stylesheet, last.

## House rules (all TNA apps)

The full rules are the `tna-skills` plugin. It is kept in the Zelri repo under `tna-skills/`, and its README has the
install steps. When it is installed, use its skills. The short version:

- **Done means proven.** Say the risk level first (1 small, 2 users see it, 3 mistakes hurt). Agree the "done means"
  lines before building. Give every step a check that runs. Above level 1, have a fresh reviewer check the work.
  Report as a short PASS / FAIL list and say what was not checked. Level 3 (payroll, hours, money, client data, pushes,
  restarts, sign-in and security) waits for Jarod's OK before it goes live.
- **Auto-heal.** Old and new code must work side by side. Mount new modules in try/catch. With a switch off or a file
  missing, behaviour is exactly as before.
- **Restarts are the user's decision.** Say when a change needs one. Never restart a live app without asking.
- **Code ships, configuration stays.** An update never changes a value a client already chose.
- **Screens follow the UI lessons** (`tna-ui-design`) and are also checked in compact mode (`tna-compact-mode`).
- **Keep it fast** (`tna-fast-ui`): clicks, ticks, hovers and typing stay under 16 ms.
- **Secrets never go in git or in the chat** (`secrets.env`, keys, passwords, the keystores).
- **Wording:** plain English and short sentences. "Sage" means Sage Accounting.

## Working in two places (the dev PC and claude.ai)

- Code on the dev PC in VS Code, where the app runs. Use a cloud session for reading, planning, reviews and small edits.
- Pull before you start. Commit or push only when Jarod says so.
- A cloud session pushes to a branch and opens a pull request. It does not push to `main` unless asked.
- Memory does not sync between the two. This file is the shared memory, so keep "Current work" up to date.

## Current work

_Update this section at the end of every session, on whichever side you worked, and commit it._

Last updated: 15 Dec 2026 (dev PC)

- **Push 38** (15 Dec): logic_employee_pin_tool.js only (all grades, no switch). PIN tool "remove copy" may now take a copy's approval
  lines (TNA_WorkflowEntries) when the copy holds nothing real (Farmsuite: 46 terminated 3-digit copies each held back by one line);
  a copy with real data still refuses, the lines are backed up / restored like the rest. A pending Leave Request / Leave Cancel Request /
  Expense Claim day now counts as real data (refuses remove-copy AND the PIN move). Farmsuite: pull + restart, then the console prompt
  (Jarod: remove the copy completely, its 3-digit number becomes the live 99 record's Display PIN, real PIN stays 99; empty fields of the
  live record filled from the copy first, wage / bank / address / tax only as whole groups; anyone already sent to PaySpace held back).

- **Push 37** (15 Dec): logic_employees.js, public/js/em_import_sheet.js + css, EmployeeMaster.html (all grades, no switch). The Excel
  import UPDATES an active employee whose PIN is in the file (Jarod: "the system is supposed to see the pin number and know that this
  employee is getting updated"): only filled-in cells change, IsTerminated / TerminationDate / ActivationDate stay as stored, a
  terminated person is skipped, someone else's PIN / Display PIN / ID number is still refused, no login made, a history line old -> new
  + department transfer line. Staging sheet: Update n / No change / Terminated / New number (a person on a temporary 99 PIN with the
  same ID: Import moves them with the PIN tool first, admin only). The old wizards use the same rule. Owed: wage history row + clock
  sync for import updates (Jarod: "push now, fix later"). Server change: QC restarted; prod + clients need pull + restart.

- **Push 36** (14 Dec): logic_employee_pin_tool.js, utils/employeeIdGuard.js, logic_employees.js (all grades, no switch). PIN tool
  "remove copy" (/api/employee-pin-tool/remove-copy/preview|run|restore|list, admin only): an EMPTY duplicate of a person with an
  ACTIVE real record is deleted (Jarod: "nowhere to be found") with its rows in a SAFE table list only (empty days, history, team /
  zone links, roster, accruals, its own ESS login); rows in any other table refuse and name the table (pay / hours / clock / leave
  taken never, other tables only with allowTables); refuses if someone reports to it; name-only matches need byName. Backup in
  EmployeePurgeBackup for 30 days (restore; deleted for good the next time the tool is opened). Lost leading zeros: an all-digit ID
  without its zeros = the same ID (PIN tool + ID guard), the Excel import puts the zeros back (valid SA ID shapes only). Farmsuite:
  pull + restart, then the Chrome cleanup script (A = 88 DUPs, B = 68 active 99 + short pairs: remove copy, then move 99 -> short).

- **Push 35** (14 Dec): logic_employee_pin_tool.js only. The PIN tool no longer counts a timesheet / Team View day with no hours,
  no overtime, no leave name, no proof and no clock-in as data on the set-aside duplicate (Farmsuite: 88 twins each had 7 empty
  Absent/Off days 7-13 Dec). The days stay on the DUP record (change record + history line say how many). Farmsuite: pull + restart,
  then the preview again (expect 88 ready), then `await pinRun()`. 3 people with BOTH records active wait for the client's choice.

- **Push 34** (14 Dec): everything on QC since Push 33 except phone files, NOSCIO web, demo/fake/sync scripts and backups. Headline:
  Farmsuite duplicate employees fix (all grades, no switch): approve refuses a candidate's temporary 99 PIN (bulk approve skips it,
  pop-up box starts empty) and offers "approve onto that employee" for the same ID number; one ACTIVE employee per ID number
  (utils/employeeIdGuard.js: Add 409, Excel row refused, profile save 409); terminate needs a date; start-date activations write a
  history line; a merged duplicate frees its number as a Display PIN; Change PIN / merge tool logic_employee_pin_tool.js
  (/api/employee-pin-tool/*, admin only, preview/run/undo/remove-old/repush) + EmployeePinAlias read by the logic_tna.js sweeper.
  NEVER run the PIN tool on a DB the production app serves before production has Push 34 (its old sweeper drops old-PIN punches).
  Farmsuite: pull + restart, then the option B console prompt (move to the short PIN). Also in Push 34: Countries P1-P6, payroll lock.

- **Push 33** (this commit): everything on QC since Push 32 except phone files, NOSCIO web and stray/dev files. Headline: ESS WhatsApp bot
  phases 1-3 (logic_whatsapp.js, services/wa*.js, server.js mount in try/catch; OFF per tenant and without the WA_* keys): Connection,
  People & consent, My profile link code, Bot flows builder (Levels Full/Thin/strip, step editor, Try-it phone that never moves, Focus
  mode), Apply for leave in the chat (utils/essLeaveSubmit.js = the phone leave route's save part, shared). Also HR Blacklisting +
  Approvals settings (utils/hrBlacklist.js, utils/hrApprovals.js), ESS Settings glow-up, HR / PaySpace / Team View fixes.
- Still only on QC (uncommitted on purpose): NOSCIO web (logic_noscio_web.js, routes/noscioLicences.js, services/noscio*.js, docs/),
  phone files (android/, www/, phone readmes), demo/fake/sync scripts, services/_nightlyAnalyzer_before_listmode.js (backup copy).
- WhatsApp bot still owed: Jarod's Meta set-up, the webhook https address (DNS not chosen), phone part (www/mobile.js) not published.
- Open: in compact mode any redraw on ESS Settings costs ~15-25 ms (tna_compact.css, spread over many rules, existed before).
- Countries (Company Settings, Std+Ent, switch `countryRules` OFF by default): P1 time zones, P2 holidays + holiday pay, P3 overtime +
  legal limits per country (13 Dec: shared rule pop-up js/tna_ot_rule_popup.js, CustomOvertimeRules.Country, warn-only law notes on
  pre-approvals, Employee Costs country rates + payslip prints the rate paid), P4 leave per country (types list, country leave policy in the ladder person > dept > country > default, dept chips; LIVE QC 14 Dec) - all LIVE on QC, NOT committed, prod owed. Do not set a country leave policy on a DB prod serves before prod has P4.
  P5 Work Locations (14 Dec, LIVE QC after restart): Country column from Org; with the switch on no raw zone box on a site /
  Company rules; "Move site zones to Countries" (preview, region zones, refused if anyone's clock would move; WorkLocations.CountryZone
  + TenantSettings countrySiteZones); after the move a site picks a country / region zone (pick-list, live after the 2nd restart);
  clocks + geofences follow the site's Countries zone; switch off = sites' own zones again. Do not press Move or pick site zones on a DB prod serves before prod has P5 (prod reads only the site TimeZone).
- Countries P6 (14 Dec, LIVE QC after restart, not committed, prod owed): own country on the EM profile pop-up + Sheet view
  (Own country switch, country, region zone, "What they get" card; Employees.WorkRegion). Zone order: own TimeZone > own country
  > site > dept > Org country; holidays / overtime / leave always follow the own country. Do not set an own country on a DB prod
  serves before prod has P6 (prod's zone refresh ignores it).
- Payroll lock (14 Dec, front end, QC, not committed): "No payroll system" saved on purpose = EM Payroll sync + Payroll system
  locked (lock note + Open Payroll Systems), Pay runs open without Send / "Sent to"; Std+Ent.
- TNAProdApp: restart after the Push 33 encrypted build, with Jarod's OK (11 Dec).
