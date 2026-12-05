# Status: resume here

Last handoff: 2026-12-05

Part of the OZO Lab rework (decisions and release order in
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`). By the human's
decision this repo stays Windows-only and keeps its name until Linux elements
are added. Phase 1 read-only reviews (Pshelly, Dinny, Commela, Lawra,
Contesta) on 2026-12-05 found that it **does need one small change** for the
rework: its `-OZOADLabDir` default is `C:\ozo-ad-lab` (`ozo-ad-lab-customize-isos.ps1:32`),
but the new prerequisites script extracts to `C:\ozo-lab`, so with no
parameters the flow breaks. Full findings:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/REWORK-PHASE1-REVIEW.md`.
Nothing in this repo has changed. There is no test suite (critical).

The 2026-12-04 `-WhatIf` concern is confirmed by Commela and Pshelly:
`SupportsShouldProcess` is declared but `ShouldProcess` is never called, so
`-WhatIf` would still build ISOs.

## Blocker

The human's decision on the default-folder change (below).

## Next steps

1. Ask the human whether to release 1.1.0 with Pshelly's rule: if
   `-OZOADLabDir` isn't given, use `C:\ozo-lab`; if only `C:\ozo-ad-lab`
   exists, use it and log that. Keep the parameter name. It must be published
   in release step 2, alongside the new prerequisites script.
2. If yes: Pshelly makes the change with a small Pester suite (folder choice
   at minimum; a test that fails on 1.0.1), version 1.1.0, CHANGELOG; Commela
   updates help and README (her list in the review).
3. Ask whether 1.1.0 also takes the safety fixes: honour `-WhatIf`, check
   `oscdimg`'s exit code and quote its paths, dismount on failure. And
   whether to adopt Dinny's no-prompt boot (`efisys_noprompt.bin`), which must
   ship together with `ozo-lab-create-vms -AD` booting hard disk first; a
   no-prompt ISO wipes disk 0 with no prompt and is dangerous with the frozen
   `ozo-ad-lab-create-vms` 1.1.0 (DVD first). Lab-test before adopting.

## Done but unverified

- Nothing changed in this repo.

## Open questions

- The default-folder change and its release timing (above).
- Safety fixes and no-prompt boot in the same release, or later?
- `.AUTHOR` uses an employer email address (`ozo-ad-lab-customize-isos.ps1:6`),
  unlike the rest of the family. Intentional? (Public on the Gallery.)
- GPL wording: `GPL-2.0-only` everywhere (Lawra's recommendation)?
