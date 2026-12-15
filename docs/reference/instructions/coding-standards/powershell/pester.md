---
title: Coding Standards/Powershell/Pester
description: "Pester 6.x PowerShell testing conventions, SUT import patterns, mocking, and isolation"
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - instruction
  - coding-standards
  - coding-standards/powershell/pester
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                      |
|-------------|--------------------------------------------------------------------------------------------|
| Kind        | instruction                                                                                |
| Source      | `.github/plugins/delivery/instructions/coding-standards/powershell/pester.instructions.md` |
| Invocation  | Applied automatically to `**/*.Tests.ps1`                                                  |
| Interactive | No                                                                                         |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Pester 6.x PowerShell testing conventions, SUT import patterns, mocking, and isolation
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use these instructions whenever a `.Tests.ps1` file adds or changes Pester
coverage, fixtures, mocks, or cleanup. They extend the PowerShell conventions
with repository test layout and Pester 6 patterns; run tests through the
repository test runner when it is available rather than invoking Pester
directly.

## Example usage

<!-- asset-docs:stub -->
Provide a concrete example that shows the asset in action, including representative input and the resulting output.
