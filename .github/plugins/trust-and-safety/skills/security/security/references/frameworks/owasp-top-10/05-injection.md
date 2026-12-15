---
title: 'A05: Injection'
description: OWASP Web Top 10 reference for injection vulnerabilities including SQL, XSS, command injection, and related attack patterns
---

# 05 Injection

Identifier: A05:2025
Category: Input Validation

## Description

Injection vulnerabilities occur when an application sends untrusted user input to an interpreter
and the interpreter executes parts of that input as commands.
This happens when user-supplied data is not validated, filtered, or sanitized, when dynamic
queries or non-parameterized calls are used without context-aware escaping, when hostile data is
used within ORM search parameters, or when hostile data is directly concatenated into dynamic
queries, commands, or stored procedures.
Common injection types include SQL, NoSQL, OS command, ORM, LDAP, Expression Language, and
cross-site scripting.
Injection is one of the most tested vulnerability categories, with 100% of applications tested
for some form of injection, and it has the greatest number of CVEs of any category.

## Risk

* Full database compromise through SQL injection enabling unauthorized data access, modification,
  or deletion.
* Remote code execution on the server through OS command injection.
* Cross-site scripting enabling session hijacking, credential theft, and defacement.
* LDAP injection enabling authentication bypass and directory information disclosure.
* ORM injection enabling unauthorized data extraction through manipulated query parameters.
* Server-side template injection enabling arbitrary code execution within the application context.
* Stored injection attacks that execute against all users who access the compromised data.

## Vulnerability checklist

* User-supplied data is not validated, filtered, or sanitized before processing.
* Dynamic queries or non-parameterized calls are used without context-aware escaping.
* Hostile data is used within ORM search parameters to extract additional records.
* Hostile data is directly concatenated into SQL queries, OS commands, or LDAP queries.
* User-supplied structure names such as table names or column names are used in dynamic queries.
* The application does not use parameterized interfaces or safe APIs that avoid interpreter use.
* Source code review and automated testing (SAST, DAST, IAST) are not integrated into the
  CI/CD pipeline.

## Prevention controls

1. Use safe APIs that provide parameterized interfaces or migrate to Object Relational Mapping
   tools to avoid using the interpreter directly.
2. Use positive server-side input validation for all user-supplied data.
3. Escape special characters using the specific escape syntax for the target interpreter for any
   residual dynamic queries.
4. Use LIMIT and other SQL controls within queries to prevent mass disclosure of records in case
   of SQL injection.
5. Integrate SAST, DAST, and IAST tools into the CI/CD pipeline to detect injection flaws before
   production deployment.
6. Avoid concatenating user input into queries even when using ORM frameworks.
7. Never use user-supplied values as SQL structure names such as table or column identifiers.

## Structural vulnerability patterns

### Pattern A — Unparameterized SQL query construction

An application builds a SQL statement by concatenating untrusted request parameters directly into
the query text rather than using bound parameters:

```java
// Vulnerable structural pattern: string concatenation into SQL
String query = "SELECT * FROM accounts WHERE custID='" + request.getParameter("id") + "'";
```

Because input is interpreted as SQL syntax rather than bound data, crafted filter values can alter
query predicates and return unauthorized records.

### Pattern B — Unparameterized ORM query construction

An application uses an ORM query language (such as HQL or JPQL) but still interpolates untrusted
input directly into the query string instead of binding named parameters:

```java
// Vulnerable structural pattern: string concatenation into ORM query
Query hqlQuery = session.createQuery("FROM accounts WHERE custID='" + request.getParameter("id") + "'");
```

Even with an ORM layer, string concatenation breaks separation between query structure and data,
allowing filter bypass and unauthorized data access.

### Pattern C — Shell command construction with untrusted input

An application passes a concatenated string containing untrusted request data to an OS shell or
command runner instead of using a structured argument vector and strict allowlist validation:

```java
// Vulnerable structural pattern: unvalidated input in OS command string
String cmd = "nslookup " + request.getParameter("domain");
Runtime.getRuntime().exec(cmd);
```

Without strict input validation (such as an allowlist of valid hostnames) and argument-array
invocation (`ProcessBuilder` with fixed binary and separate arguments), shell metacharacters or
unexpected flags can alter command execution on the server.

## Detection guidance

* Review source code for dynamic query, template, LDAP, or command construction that concatenates
  or interpolates untrusted input.
* Run automated SAST scans to identify unparameterized sinks and taint flows from untrusted inputs
  to interpreters.
* Inspect parameterized query, ORM binding, and process-invocation call sites to verify that
  parameter binding is not bypassed through string concatenation or dynamic identifier interpolation.
* Verify positive server-side allowlist validation is applied before any interpreter boundary.
* Monitor application logs for database syntax errors, command execution failures, or unexpected
  query patterns.

## Remediation

* Replace all dynamic query construction with parameterized queries, prepared statements, or safe
  typed APIs.
* Add positive server-side input validation (strict allowlists and type constraints) at all
  untrusted data entry points.
* Apply context-appropriate output encoding and escaping for all dynamic rendered content.
* Replace shell-string execution with structured argument-array APIs and strict allowlists of
  permitted executables and arguments.
* Deploy WAF rules as defense-in-depth while completing code-level remediation.
* Re-verify remediated call sites via static analysis and unit tests covering malformed and
  boundary inputs.

---

Content derived from works by the OWASP Foundation, licensed under CC BY-SA 4.0
(<https://creativecommons.org/licenses/by-sa/4.0/>).
Modifications: Restructured into agent-consumable reference format with added
detection and remediation guidance.