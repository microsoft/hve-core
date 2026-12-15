---
title: Coding Standards/Csharp/Csharp Tests
description: "C# test code authoring conventions using xUnit and NSubstitute"
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - instruction
  - coding-standards
  - coding-standards/csharp/csharp-tests
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                        |
|-------------|----------------------------------------------------------------------------------------------|
| Kind        | instruction                                                                                  |
| Source      | `.github/plugins/delivery/instructions/coding-standards/csharp/csharp-tests.instructions.md` |
| Invocation  | Applied automatically to `**/*Tests*.cs, **/*Test*.cs, **/tests/**/*.cs`                     |
| Interactive | No                                                                                           |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
C# test code authoring conventions using xUnit and NSubstitute
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use these conventions when a C# file defines XUnit tests, fixtures, test data,
or mocks. They extend the general C# standards with behavioral naming,
Arrange/Act/Assert structure, and NSubstitute patterns; production code should
follow the base C# guidance without the test-specific rules.

## Example usage

<!-- asset-docs:stub -->
Provide a concrete example that shows the asset in action, including representative input and the resulting output.
