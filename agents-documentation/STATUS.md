# Status: resume here

Last handoff: 2026-12-05

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`; cross-repo
next steps: that folder's `STATUS.md`). The repo stays Windows-only and
keeps its name until Linux elements are added. The next release is
**1.1.0** (D5).

Built by Pshelly on 2026-12-05: the `C:\ozo-lab` default with a
`C:\ozo-ad-lab` fallback and the `-OZOLabDir` alias (D2); real `-WhatIf`;
oscdimg's exit code checked and its paths quoted; the ISO dismounted after a
failure; no appending to a leftover `install.wim` (D3); exit 1 on failure;
`.AUTHOR` `alievertz@onezeroone.dev` (D4); `#Requires` OZOLogger 1.1.0 only.

Phase 2 step 4 is done here:
- **D6 (the human's call):** an existing ISO is skipped and the run exits 0,
  as 1.0.x promised. Pshelly built it with 4 tests.
- **Commela:** README (the customization operator's last step, ending in
  the hand-over of the two ISOs), CHANGELOG 1.1.0, help and comments.
- **Lawra:** the `.NOTES` licence paragraph, terms wording and SECURITY.md,
  which PaulBlart reviewed. Hand the ISOs only to people in the same
  organisation, and never publish them (global OVERVIEW.md).

**Tests:** `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1`, and the same
with `powershell.exe -NoProfile -ExecutionPolicy Bypass -File`. Contesta's final official run (2026-12-05) was **green and sound**:
39/39 on 7 and 5.1, exit 0; PSSA 0. Her audit found no test of which
edition is exported (proven by swapping the indexes); Pshelly added it,
plus tests for five failure paths. Pshelly also fixed two bugs, each with
tests that fail on the old code: an Unblock-File failure was reported as a
failed move, and a rerun left a still-blocked ISO skipped with exit 0 (D7).
Paths with `[` or `]` were read as wildcards (now `-LiteralPath`).

## Blocker

None.

## Next steps

1. **Build test from the local `development` branch** (global STATUS step 1):
   the human runs `ozo-ad-lab-customize-isos.ps1` from this working copy,
   after the prerequisites `-Customization` run, on `ZA-XPS-8940`. Check
   that both ISOs in Downloads aren't blocked
   (`Get-Item <iso> -Stream Zone.Identifier` finds nothing). Then rerun
   once: both ISOs skipped, exit 0.
2. **At release** (global STATUS step 3, after OZO-Lab v2.0.0): set the
   CHANGELOG date (the `2026-Dec-05` rows are placeholders), then
   `merge-release`.

## Done but unverified

- The script hasn't built a real ISO since these changes, including the
  unblock on rerun (D7).

## Open questions

- Dinny's no-prompt boot (`efisys_noprompt.bin`) isn't scheduled. It would
  have to ship together with Create-VMs booting from the hard disk first.
  Raise it after the rebuild if it's wanted. Until then, the READMEs tell
  installers to press a key at "Press any key to boot from CD or DVD".
