# Decisions

Append-only. Newest at the bottom. To change a decision, add a new entry that
supersedes the old one, and note that in the old entry.

## D1: Work on branch development for onboarding (2026-12-04)

- **Decision:** Onboarding work (agent documentation, the onboarding plan, and the follow-up review, documentation and test work) happens on the `development` branch.
- **Alternatives:** A dedicated onboarding branch; working on `main`.
- **Why:** Decided by the human 2026-12-04. The human squash-merges feature branches into `main`.
- **Revisit if:** The human asks for separate branches per milestone.

## D2: Default folder C:\ozo-lab with a C:\ozo-ad-lab fallback, released as 2.0.0 (2026-12-05)

- **Decision:** Without `-OZOADLabDir`, the script uses `$Env:SystemDrive\ozo-lab`, or `ozo-ad-lab` if only that exists (logged). An explicit path is used exactly. New alias `-OZOLabDir`. It ships with the OZO Lab rework as 2.0.0 (first planned as 1.1.0).
- **Why:** The new prerequisites script extracts to `C:\ozo-lab`, so the flow breaks without it. The human chose 2.0.0 for every lab script to signal that 1.x operators may need to start from the beginning. The repo keeps its name until Linux elements are added.

## D3: Fix the remaining safety defects in this release (2026-12-05)

- **Decision:** Besides honouring `-WhatIf` and checking oscdimg's exit code and quoting (done 2026-12-05), this release also fixes: an ISO left mounted after a failure, `Export-WindowsImage` appending on rerun, and the exit code always being 0.
- **Why:** Decided by the human; the lab rebuild will exercise this script.

## D4: Author address and licence wording (2026-12-05)

- **Decision:** `.AUTHOR` becomes `Andy Lievertz <alievertz@onezeroone.dev>`, matching the rest of the family (it had an employer address). Licence wording is GPL-2.0-only, `Copyright (C) 2025-2026 Andy Lievertz`.
- **Why:** Decided by the human; Lawra recommended GPL-2.0-only.

## D5: Version 1.1.0, superseding D2's 2.0.0 (2026-12-05)

- **Decision:** This release is 1.1.0; the rest of D2 stands.
- **Why:** The human's final version plan (global OVERVIEW.md, "Versions, final"): only the OZO-Lab release takes v2.0.0, as the signal for the whole lab; new software starts at 1.0.0 and updated software gets a minor bump.

## D6: An existing ISO is skipped, and the run exits 0 (2026-12-05)

- **Decision:** On a rerun, a custom ISO that already exists is reported as skipped, not as a failure, and the run exits 0 if nothing else failed.
- **Alternatives:** Keep 1.1.0's development behaviour: an existing ISO fails validation, so the run exits 1 and the operator must delete the old ISOs to rebuild. Rejected.
- **Why:** The 1.0.x README promised existing ISOs are skipped, and backwards compatibility comes first; anyone rerunning the whole customization flow shouldn't see a failure. Commela found the change during the step 4 docs pass; the human decided.
- **Status:** Built by Pshelly 2026-12-05 with 4 tests that fail on the old code; README, help and CHANGELOG match.
