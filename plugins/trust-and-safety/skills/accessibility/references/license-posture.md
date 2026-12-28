---
title: Accessibility Standards License Posture
description: Source-class licensing and cite-only enforcement rules for WCAG 2.2, ARIA APG, COGA, Section 508, and EN 301 549.
---

# Accessibility Standards License Posture

Apply these source rules to all accessibility framework references, review findings, and planning artifacts. Prefer original assessment criteria and paraphrased guidance linked to official sources. Never reproduce restricted standards text, excerpts, or tables.

## Source-Class Mapping

| Upstream Source                             | Source Class                         | Reproduction Rule                                                                                                        |
|---------------------------------------------|--------------------------------------|--------------------------------------------------------------------------------------------------------------------------|
| WCAG 2.2                                    | W3C Document License                 | Verbatim permitted with W3C attribution; paraphrase preferred                                                            |
| WAI-ARIA Authoring Practices Guide (APG)    | W3C Document License                 | Verbatim permitted with W3C attribution; adapted code samples attributed                                                 |
| Cognitive Accessibility (COGA)              | W3C Document License                 | Verbatim permitted with W3C attribution; cited as guidance, not normative                                                |
| Section 508 / US Access Board ICT standards | Public domain (US government works)  | Verbatim legally permitted; paraphrase preferred for stylistic consistency                                               |
| EN 301 549 (CEN / CENELEC / ETSI)           | **Restricted standards (cite-only)** | **NEVER reproduced** (no excerpts, clauses, or tables); cite the official ETSI portal and stable clause identifiers only |

## Accessibility-Specific Rules

* EN 301 549 reference material vendors only stable clause identifiers (`## Clause <id>`), paraphrased engineering guidance, and a link to the official ETSI portal.
* Flag any verbatim EN 301 549 text as a gating license-violation finding during review.
* Section 508 references follow the same paraphrased skeleton as W3C-licensed references for stylistic consistency.

## Official Source References

* W3C Document License: <https://www.w3.org/Consortium/Legal/2015/doc-license>
* US Access Board, Section 508 ICT Refresh: <https://www.access-board.gov/ict/>
* ETSI EN 301 549 portal: <https://www.etsi.org/deliver/etsi_en/301500_301599/301549/>
