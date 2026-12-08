# Status: resume here

Last handoff: 2026-12-07

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`). The repo stays Windows-only and
keeps its name until Linux elements are added. The next release is
**1.1.0** (D5, unreleased; latest tag v1.0.1). Phase 2 step 4 (docs,
licensing, security, Contesta's audit) finished 2026-12-05.

**2026-12-07:** `.gitattributes` added (CRLF). **D8** (the human): each
evaluation ISO mounts with no drive letter at `<lab>\Mount\<source ISO name>`
through mountvol, cleaned up in `Finally`, with stale mount points removed
first; a missing `Mount` fails validation. The human approved the
sub-folders and the fail-on-missing choice.

**Build test, 2026-12-07:** the first real run reached oscdimg for both
ISOs, which failed: `ERROR: Failure getting file information for file
"\\?\C:\ozo-lab\Builds\Client\Autounattend.xml"`, `Error 5: Access is
denied` (same for Server), exit code 1. The code runs oscdimg only after
mount, copy, release, WIM move and export succeed (`OzoISO`, about
`:195-230`), so D8's elevated mountvol path **probably worked** (Inferred
from the flow; nothing printed for those steps). The access error came
from the hand-fill `icacls` commands, not this script (empty DACL;
**Verified**): OZO-Lab-Implement-Prerequisites KNOWLEDGE.md, "Build test
with a hand-filled lab folder".

**Tests:** 50/50 on 7 and 5.1, PSSA 0 (Pshelly, 2026-12-07). Contesta
hasn't audited D8's 11 tests yet. Commands in [KNOWLEDGE.md](KNOWLEDGE.md).

## Blocker

None. D9 is decided: staging (the human, 2026-12-07).

## Next steps

1. **Rerun after the folder is re-created** (Implement-Prerequisites STATUS
   step 1), with today's code: the first real test of D8's mountvol path.
   Before removing the old folder, check that the failed run left no image
   attached and `Mount` empty.
2. **Pshelly builds D9** after that run: no elevated writes in
   `Builds`; reparse checks; staging (or the human's alternative); the
   legacy-folder warning; the ISOs to the operator's Downloads (desktop
   SID's profile). Tests that fail on the old code. Also from PaulBlart,
   to confirm in the lab: `mountvol /D` on a *junction* removes the junction,
   not its target.
3. **Contesta** audits D8 and D9 and runs the suite; **Commela** rewords the
   help (`:29`), README (`:28`, `:94`), CHANGELOG and the new messages.
4. **Rerun the build test** (global STATUS): both ISOs built and unblocked
   in Downloads (`Get-Item <iso> -Stream Zone.Identifier` finds nothing);
   then rerun once: both skipped, exit 0.
5. **At release** (after OZO-Lab v2.0.0): set the CHANGELOG dates, then
   `merge-release`.

## Done but unverified

- The elevated Live set (`Invoke-Pester -Path .\Tests\Live -Output
  Detailed`, elevated) has never run.
- No real ISO has been built since the 2026-12-05 changes (D6, D7).

## Open questions

- Dinny's no-prompt boot (`efisys_noprompt.bin`) isn't scheduled; it would
  ship with Create-VMs booting from the hard disk first. Raise it after the
  rebuild if wanted.
