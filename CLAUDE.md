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

Last updated: 11 Dec 2026 (dev PC)

- **Push 33** (this commit): everything on QC since Push 32 except phone files, NOSCIO web and stray/dev files. Headline: ESS WhatsApp bot
  phases 1-3 (logic_whatsapp.js, services/wa*.js, server.js mount in try/catch; OFF per tenant and without the WA_* keys): Connection,
  People & consent, My profile link code, Bot flows builder (Levels Full/Thin/strip, step editor, Try-it phone that never moves, Focus
  mode), Apply for leave in the chat (utils/essLeaveSubmit.js = the phone leave route's save part, shared). Also HR Blacklisting +
  Approvals settings (utils/hrBlacklist.js, utils/hrApprovals.js), ESS Settings glow-up, HR / PaySpace / Team View fixes.
- Still only on QC (uncommitted on purpose): NOSCIO web (logic_noscio_web.js, routes/noscioLicences.js, services/noscio*.js, docs/),
  phone files (android/, www/, phone readmes), demo/fake/sync scripts, services/_nightlyAnalyzer_before_listmode.js (backup copy).
- WhatsApp bot still owed: Jarod's Meta set-up, the webhook https address (DNS not chosen), phone part (www/mobile.js) not published.
- Open: in compact mode any redraw on ESS Settings costs ~15-25 ms (tna_compact.css, spread over many rules, existed before).
- TNAProdApp: restart after the Push 33 encrypted build, with Jarod's OK (11 Dec).
