# Status: resume here

Last handoff: 2026-12-04

Onboarding. The project was read for the first time with agents on 2026-12-04 and an onboarding plan was written ([plans/ozo-ad-lab-customize-isos-onboarding-plan-1.md](plans/ozo-ad-lab-customize-isos-onboarding-plan-1.md)). No code or project docs were changed. Early observations (unverified) are in [KNOWLEDGE.md](KNOWLEDGE.md). The most serious: `-WhatIf` is advertised (`SupportsShouldProcess`) but never honoured by the script's own logic, and `oscdimg.exe` failures are reported as success because its exit code is never checked. There is no automated test suite, which is a critical gap.

## Blocker

None.

## Next steps

1. Finish M1: follow section (a) of the onboarding plan. Read the write-up page linked from `../README.md` and the OZO-AD-Lab repo's `Builds/` layout.
2. M2: Pshelly's code review, plan section (b). First experiment (safe, no elevation needed): check whether cmdlets called inside a class method see the script's `$WhatIfPreference` (a short script with `[CmdletBinding(SupportsShouldProcess)]` whose class method calls `New-Item` on a scratch path, run with `-WhatIf`; if the file appears, `-WhatIf` is ignored), to settle how dangerous the `-WhatIf` finding is.
3. M4: build the Pester suite, plan section (d).
4. M3: Commela's pass, plan section (c); README links point at an old OZO-AD-Lab release (v0.0.3).

## Done but unverified

- Nothing executable changed. PSScriptAnalyzer baseline in KNOWLEDGE.md was run 2026-12-04.

## Open questions

- Should `-WhatIf` be implemented properly, or `SupportsShouldProcess` removed? Removing it breaks anyone passing `-WhatIf` today, so implementing it is the compatible choice.
- The `PSScriptInfo` `.AUTHOR` here uses a different email domain from the sibling scripts. Intentional?
- Should a failed customisation make the script exit non-zero (opt-in), so it can be chained?
