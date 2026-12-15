---
applyTo: '**/*.cs'
description: 'C# 14 and .NET 10 code authoring conventions'
---

# C# Instructions

Conventions for C# development targeting .NET 10 and C# 14.

## Project Layout and Configuration

* Place `.sln` and `Dockerfile` at repo root; place projects under `src/<Project>/<Project>.csproj` and tests under `src/<Project>.Tests/<Project>.Tests.csproj`.
* Keep files flat at project root while fewer than 16 files exist; when splitting into folders, prefer domain-oriented names (`Application`, `Domain`, `Infrastructure`, `Services`, `Repositories`, `Controllers`).
* Target `net10.0` (or `net10.0-windows` / `net10.0-{platform}`) with `<ImplicitUsings>enable</ImplicitUsings>` and `<Nullable>enable</Nullable>`. Omit `LangVersion` (do not set `LangVersion=latest`).
* Use `Directory.Build.props` for shared multi-project settings and reuse existing NuGet package versions already present in the solution.

## Naming and Class Structure

* `PascalCase` for classes, files, methods, and properties; `IPascalCase` for interfaces; `PascalCaseBase` for abstract base classes; `TName` for type parameters; `_camelCase` for private instance fields.
* Use file-scoped namespaces aligned with folder structure (`namespace Company.Project.Feature;`).
* Order members: (1) `const` → `static readonly` → `readonly` → instance fields, (2) constructors, (3) properties, (4) methods; within each group: `public` → `protected` → `private` → `internal`.
* Modifier order: `[access] [static] [readonly] [async] [override|virtual|abstract] [partial]`.

## Modern C# Idioms and Nullability

* Prefer primary constructors for straightforward DI/field initialization; use traditional constructors when pre-assignment validation or multiple overloads are needed.
* Use `var` when the right-hand type is obvious, target-typed `new()` when declared on the left, collection expressions (`[1, 2, 3]`, `[..existing, 4]`), `required` for non-nullable properties without defaults, and `field` for simple property backing accessors.
* Prefer early returns over deep nesting, `Span<T>` / `ReadOnlySpan<T>` for hot array slicing, `out var` for `Try*` calls, and `System.Threading.Lock` with `using (_lock.EnterScope())` for synchronization.
* Avoid the null-forgiving operator `!` except where unannotated framework APIs, test assertions, or immediately preceding validation guarantees non-null. Use nullable attributes (`[NotNull]`, `[MaybeNull]`, `[NotNullWhen]`) when needed.
* Guard public inputs with `ArgumentNullException.ThrowIfNull` / `ArgumentException.ThrowIfNullOrWhiteSpace` and accept `CancellationToken` on async APIs.

## XML Documentation

Public and protected APIs require XML documentation comments:

* Include `<summary>`, `<param>` for all parameters, `<returns>` for non-void methods, and `<exception cref="...">` for thrown exceptions.
* Use `<see cref="..."/>` for type/member references and `<inheritdoc/>` on interface implementations and overrides.
