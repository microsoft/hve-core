---
title: Root Cause Analysis (RCA) Template
description: Structured post-incident documentation template for root cause analysis
sidebar_position: 3
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - root cause analysis
  - incident
  - postmortem
  - template
---

This template provides a structured format for post-incident documentation, inspired by industry best practices including [Google's SRE Postmortem Culture](https://sre.google/sre-book/postmortem-culture/) and [Example Postmortem](https://sre.google/sre-book/example-postmortem/).

## Template

```markdown
# Incident Report: {Title}

## Summary

* **Incident ID**: INC-YYYY-MMDD-NNN
* **Date**: {Date}
* **Duration**: {Start} to {End} ({total time})
* **Severity**: {1-4}
* **Services Affected**: {list}
* **Incident Commander**: {Role}
* **Finding Status**: {Complete | Ready for human sign-off | Not established}
* **Stop State**: {Complete | Paused | Blocked | Provisional | Inconclusive}
* **Completion Gate**: {Pass | Not met}
* **Human Sign-Off**: {Recorded (<Role>, <UTC timestamp>) | Pending}
* **Disclosure**: {AI-assisted draft requiring qualified human review before closure}

## Executive Summary

{2-3 sentence summary of what happened, impact, and resolution}

## Timeline

All times in UTC. Label each entry Observed or Inferred.

| Time  | Type     | Event                         |
|-------|----------|-------------------------------|
| HH:MM | Observed | {First symptom detected}      |
| HH:MM | Observed | {Incident declared}           |
| HH:MM | Observed | {Key investigation milestone} |
| HH:MM | Observed | {Mitigation applied}          |
| HH:MM | Observed | {Service restored}            |
| HH:MM | Observed | {Incident resolved}           |

## Impact

* **Users affected**: {count or percentage}
* **Transactions impacted**: {count}
* **Revenue impact**: {if applicable}
* **SLA impact**: {if applicable}
* **Data loss**: {Yes/No, details if applicable}

## Root Cause

{Set A evidence-supported technical explanation of what caused the incident, or explicit Set A "Not established" with Set B working hypothesis and warning if unverified.}

## Contributing Factors

* {Factor 1: e.g., Missing monitoring for specific failure mode}
* {Factor 2: e.g., Documentation gap in runbooks}
* {Factor 3: e.g., Insufficient testing coverage}

## Trigger

{What specific event triggered the incident? Deployment, configuration change, traffic spike, external dependency failure, etc.}

## Resolution

{What was done to resolve the incident? Include specific commands, rollbacks, or configuration changes.}

## Detection

* **How was the incident detected?** {Monitoring alert / Customer report / Manual discovery}
* **Time to detect (TTD)**: {minutes from incident start to detection}
* **Could detection be improved?** {Yes/No, how}

## Response

* **Time to engage (TTE)**: {minutes from detection to first responder}
* **Time to mitigate (TTM)**: {minutes from engagement to mitigation}
* **Time to resolve (TTR)**: {minutes from incident start to full resolution}

## Five Whys Analysis

1. **Why** did the service fail?
   → {Answer}

2. **Why** did that happen?
   → {Answer}

3. **Why** was that the case?
   → {Answer}

4. **Why** wasn't this prevented?
   → {Answer}

5. **Why** wasn't this detected earlier?
   → {Answer}

## Action Items

Map permanent corrective and preventive actions only to Set A root causes or separately evidenced control gaps (`E-nnn`). Set B hypotheses justify only bounded tests, observation, or time-bounded containment.

| ID | Priority | Action                                | Set / Evidence (`E-nnn`) | Verification Criteria                       | Owner  | Due Date | Status |
|----|----------|---------------------------------------|--------------------------|---------------------------------------------|--------|----------|--------|
| 1  | P1       | {Immediate fix to prevent recurrence} | {Set A / E-nnn}          | {Observable pass criterion and test method} | {Role} | {Date}   | Open   |
| 2  | P2       | {Improve monitoring/alerting}         | {Control gap / E-nnn}    | {Alert firing and threshold check}          | {Role} | {Date}   | Open   |
| 3  | P2       | {Update documentation/runbooks}       | {Control gap / E-nnn}    | {Reviewed runbook dry run or checklist}     | {Role} | {Date}   | Open   |
| 4  | P3       | {Long-term systemic improvement}      | {Set A / E-nnn}          | {End-to-end regression or load test pass}   | {Role} | {Date}   | Open   |

## Lessons Learned

### What went well

* {e.g., Quick detection due to recent monitoring improvements}
* {e.g., Effective communication during incident}

### What went poorly

* {e.g., Runbook was outdated}
* {e.g., Escalation path unclear}

### Where we got lucky

* {e.g., Incident occurred during low-traffic period}
* {e.g., Expert happened to be available}

## Supporting Information

* **Related incidents**: {links to similar past incidents}
* **Monitoring dashboards**: {links}
* **Relevant logs/queries**: {redacted locators or references}
* **Incident channel**: {link to incident channel}
```

## Usage Guidelines

1. Start the document immediately when an incident is declared.
2. Update continuously during the incident rather than relying on memory afterward.
3. Keep the record blameless by focusing on systems and processes, not individuals.
4. Preserve Set A vs Set B authority and never present unverified hypotheses as established root causes.
5. Track action items with Set A or control-gap evidence references, accountable role owners, and verification criteria. Set Finding Status to `Ready for human sign-off` with Stop State `Paused` and Completion Gate `Pass` only when all six completion-gate criteria in `references/rca-workflow.md` pass, and hold that state until qualified human sign-off is recorded. When any completion-gate criterion is not met, record Completion Gate `Not met` and Finding Status `Not established`, keep unverified causes in Set B, and record the applicable non-complete Stop State (`Blocked`, `Provisional`, or `Inconclusive`).

## References

* [Google SRE Book: Postmortem Culture](https://sre.google/sre-book/postmortem-culture/)
* [Google SRE Book: Example Postmortem](https://sre.google/sre-book/example-postmortem/)
* [Atlassian Incident Management](https://www.atlassian.com/incident-management/postmortem)
