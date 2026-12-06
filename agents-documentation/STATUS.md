# Status: resume here

Last handoff: 2026-12-05

Part of the OZO Lab rework (decisions and release order:
`~/Git/Orchestrator/claude/global-projects/ozo-lab/OVERVIEW.md`). The repo
stays Windows-only and keeps its name until Linux elements are added. The
next release is **1.1.0** (D5).

Built by Pshelly on 2026-12-05:
- `C:\ozo-lab` is the default, with a `C:\ozo-ad-lab` fallback, and there's
  a new `-OZOLabDir` alias (D2);
- `ShouldProcess` gates each ISO, so `-WhatIf` is real;
- oscdimg's exit code is checked and its paths are quoted;
- the ISO is dismounted after a failure;
- the script refuses to append to a leftover `install.wim` (D3);
- it exits 1 on failure;
- `.AUTHOR` is `alievertz@onezeroone.dev` (D4);
- `#Requires` is OZOLogger 1.1.0, with OZO dropped because it was unused.

**Tests:** `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1`, and the same
with `powershell.exe -NoProfile -ExecutionPolicy Bypass -File`. Both gave
25/25, exit 0, on 2026-12-05. PSSA: 0 findings. Contesta hasn't audited the
suite yet.

## Blocker

None.

## Next steps

1. **Commela:** CHANGELOG 1.1.0, README, help prose and Acknowledgements.
   CHANGELOG items:
   - the folder fallback and `-OZOLabDir`;
   - real `-WhatIf`;
   - oscdimg quoting and its exit code;
   - the ISO dismounted after failures;
   - no appending to an existing `install.wim`;
   - exit 1 on failure;
   - the `#Requires` change.

   The README also needs the exit codes.
2. **Lawra:** licence text (GPL-2.0-only, 2025-2026) and `.NOTES`.
3. **Contesta:** audit and official run.
4. Real run during the AD lab rebuild from scratch on `ZA-XPS-8940`.

## Done but unverified

- The script hasn't built a real ISO since these changes.

## Open questions

- Dinny's no-prompt boot (`efisys_noprompt.bin`) isn't scheduled. It would
  have to ship together with Create-VMs booting from the hard disk first.
  Raise it after the rebuild if it's wanted.
