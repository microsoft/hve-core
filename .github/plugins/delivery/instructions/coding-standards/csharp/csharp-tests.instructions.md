---
applyTo: '**/*Tests*.cs, **/*Test*.cs, **/tests/**/*.cs'
description: 'C# test code authoring conventions using xUnit and NSubstitute'
---

# C# Test Instructions

Conventions for C# test code. All conventions from [csharp.instructions.md](csharp.instructions.md) apply, including member ordering and `_camelCase` private fields.

## Framework and Mocking

* Use xUnit with **NSubstitute** (preferred for new projects) or FakeItEasy. Keep Moq only in existing projects (pinned to `4.18.x` or `4.20.2+`).
* Focus tests on observable class behavior rather than implementation details. Do not assert on logger mocks.
* Use `[Fact]` for single scenarios and `[Theory]` with `[InlineData]` or `[MemberData]` for parameterized cases.
* Implement `IAsyncLifetime` (`InitializeAsync` / `DisposeAsync`) when tests need per-test async setup or teardown.

## Naming and Organization

* Test class name matches class under test: `<ClassName>Tests`.
* Test method name: `GivenContext_WhenAction_ExpectedResult` (Arrange / Act / Assert structure; prefer one logical assertion per test).
* Order class members: `readonly` fields alphabetically after underscore (`_httpClient`, `_options`, `_sut` for system under test) → constructor (common mock setup) → helper methods → test methods grouped by behavior and sorted alphabetically within groups → nested fakes/stubs.
* Extract shared test fixtures and fakes into `*TestsBase` base classes when multiple test classes share setup.

## NSubstitute Patterns

```csharp
var service = Substitute.For<IDataService>();
service.GetAsync(Arg.Any<int>()).Returns(Task.FromResult(data));
service.Process(Arg.Is<Request>(r => r.Id > 0)).Returns(result);

await service.Received(1).SaveAsync(Arg.Any<Data>());
service.DidNotReceive().Delete(Arg.Any<int>());
```
