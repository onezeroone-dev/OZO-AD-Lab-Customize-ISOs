# Plan

## Goal

The script is understood, reviewed, documented to the house standard and covered by an automated Pester suite that runs on a normal workstation with disk-image, DISM and `oscdimg` calls mocked, with Gallery users unaffected (backwards compatibility kept).

## Milestones

Legend: `[x]` done · `[~]` in progress · `[ ]` pending · `[-]` dropped

- [~] **M1: Understand the project**: ISO build pipeline, inputs from the previous step and OZO-AD-Lab, outputs for Create-VMs. Started 2026-12-04 (first read done). Plan: [plans/ozo-ad-lab-customize-isos-onboarding-plan-1.md](plans/ozo-ad-lab-customize-isos-onboarding-plan-1.md), section (a)
- [ ] **M2: Initial code review**: Pshelly's review grouped must fix / should fix / consider, with PSScriptAnalyzer results. Plan section (b)
- [ ] **M3: Comments and documentation pass with Commela**: house comment style, help and README accuracy. Plan section (c)
- [ ] **M4: Automated test suite**: none exists (critical). Pester unit suite with mocks, plus a separate opt-in live set. Plan section (d)

## Plan variants

| Plan file | Status | Notes |
|---|---|---|
| `plans/ozo-ad-lab-customize-isos-onboarding-plan-1.md` | Draft | Onboarding plan written by Pshelly 2026-12-04; awaiting the human's review |
