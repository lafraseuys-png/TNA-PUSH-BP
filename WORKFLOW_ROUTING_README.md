# Workflow Routing: open points

**For Claude:** when Jarod brings up Workflow Routing (approvers, levels, stand-ins, T&A Settings > Workflow), read this file first and tell him
in plain words what is still open. Take a point out when it is fixed and proven, and add new ones here.

Last updated: 25 Dec 2026

## Done on 25 Dec 2026 (all grades, no switch, bug fixes)

- Leave, leave cancellations and overtime are asked at every level that has an approver. Before, the 1st approver's Approve was final.
- Department approvers are also found when the department's code and name differ.
- Old "Reports to" approvers go away when the company is back on Workflow rules.
- An answered request stays answered. Decided overtime: unlock the day first, then it starts again at the 1st approver.
- The code: `utils/wfSteps.js` (one helper for all of it). Details: CLAUDE.md, "Workflow Routing: every level is asked".
- Status: LIVE on QC (restarted 25 Dec 19:33 with Jarod OK, checks PASS), NOT committed. Production and the clients need the next push.

## Open: needs a decision from Jarod

1. **Rights are only logged, not refused.** Somebody without the Workflow Routing or T&A Settings right can still read the rules and save the settings
   by calling the server directly. The app writes it in the log but lets it through (`utils/permissionGuard`, set to "log" on purpose).
   Question: refuse from now on?
2. **Old personal approver rules made by the fault.** Before the fix, a request could make a personal rule from "Reports to", over the
   department's approvers. Those rules are still used. They look the same as rules somebody set on purpose, so nothing was removed.
   Proposal: a list of all personal rules, and Jarod picks which ones go.
3. **An approver without the person's department in the login.** The approver sees the overtime in the Inbox, but Team View does not let them open that person.
   Only an admin can finish it. Proposal: a warning when such an approver is chosen, or let them open that one day.
4. **Log leave over a waiting request.** A manager can still log leave on a day where the employee's own request waits for the approvers.
   Question: refuse it, or warn?
5. **Some leave requests have no levels.** Requests that sit in the older phone list (table `ESSRequests`), for example Bulk leave, are booked at the
   first Approve. Question: should they follow the levels too?

## Open: small fixes, no decision needed

6. The server accepts an approver who does not exist (the screen does not offer one).
7. No warning when a stand-in is set as away, while they stand in for somebody else.
8. The server accepts a rule with a 1st and a 3rd approver but no 2nd. It works now (it goes on to the 3rd), but the server could close the gap.
9. Saving an employee's profile puts the "Reports to" manager in as 1st approver, also over a personal rule somebody set by hand
   (`logic_employees.js`, "WORKFLOW AUTO-HEAL"; `managerRule()` in `utils/wfSteps.js`).
10. An approver who opens a locked day with open overtime from the Inbox sees Unlock, not Approve. OT Validations does work for that day.

## Good to know

- Somebody with a request still waiting at the old "Reports to" approver keeps that approver, also for a new request, until nothing waits any more.
- With Overtime on and one approver: that approver can no longer correct their own overtime decision without unlocking the day.
- Days that were locked earlier with open overtime now show in the Inbox and can move up by themselves (62 days back at most).
- Seen on 25 Dec 2026: Overtime through the workflow is off at every real company on our server. Only the demo company and MOOIGROND have rules with more than one level.
- Production still runs the old code on the same databases, so an approval done there still skips the levels until the next push.

## Not tested yet

- A real phone (the phone shows its own text, not "waits for the next approver").
- Real shift-transfer days, and both overtime switches on together.
- The ESS Master page in a browser, and the changed messages in the dashboard's Fix pop-up and in Team View Visual.
