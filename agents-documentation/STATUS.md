# Status: resume here

Last handoff: 2026-12-05

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`). The repo
stays Windows-only and keeps its name until Linux elements are added. Its next
release is **1.1.0** (D5).

On 2026-12-05 Pshelly made these changes:
- `C:\ozo-lab` is the default, with a `C:\ozo-ad-lab` fallback, and there's a
  new `-OZOLabDir` alias;
- `ShouldProcess` now gates each ISO, so `-WhatIf` is real;
- oscdimg is run with `-PassThru`, its exit code is checked and its paths are
  quoted;
- the main block is guarded so tests can load the script;
- GPL-2.0-only, 2025-2026;
- the first Pester suite.

**Tests:** `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1` and
`powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1`.
Both gave 14/14, exit 0, on 2026-12-05 (Pshelly, rerun by the consultant).
PSScriptAnalyzer: 0 findings.

## Blocker

None.

## Next steps

1. **Pshelly:**
   - Set the version to 1.1.0.
   - Change `.AUTHOR` to `Andy Lievertz <alievertz@onezeroone.dev>` (D4).
   - Fix the three remaining defects (D3), each with a test that fails on the
     old code:
     - dismount the ISO after a failure;
     - stop `Export-WindowsImage` appending on a rerun (start from a clean
       target);
     - return a non-zero exit code on failure.
   - Optional nit: drop `#Requires OZO 1.7.0`, because the script calls no
     OZO function.
   - Rerun the suite on both editions.
2. **Step 4:** Commela, then Lawra, then Contesta.
   - Commela covers the folder fallback, `-OZOLabDir`, real `-WhatIf`, the
     CHANGELOG 1.1.0 entry and the help prose.
   - Lawra checks the licence text.
   - Contesta audits and runs the suite.
3. Real run as part of the AD lab rebuild from scratch on `ZA-XPS-8940`.

## Done but unverified

- The script hasn't built a real ISO since these changes.

## Open questions

- Dinny's no-prompt boot (`efisys_noprompt.bin`) isn't scheduled. It would
  have to ship together with Create-VMs booting from the hard disk first.
  Raise it after the rebuild if it's wanted.
