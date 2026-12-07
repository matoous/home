---
name: go-testing
description: Write, refactor, or review Go tests for public APIs, internal helpers, and integration behavior.
---

# Go testing

## Organize by the API

- Test observable behavior through the exported API by default. Use `package example_test` in ordinary `*_test.go` files and call the package as a consumer would.
- Cover simple unexported helpers through their callers. Test a helper directly when its own logic is complex enough to warrant focused, extensive cases that would be awkward to exercise through the exported API.
- Follow the repository's naming conventions. Prefer the `*_internal_test.go` suffix only in library packages when the same source file needs both external API tests and direct tests of internal behavior. In application and service packages, use an ordinary, descriptive `*_test.go` name for tests that need same-package access.
- Keep test mocks in the package that uses them and update their generator directives when moving them.
- Use one top-level test per API, such as `TestStore_Enqueue` or `TestParse`. Use descriptive `t.Run` scenarios when setup or assertions differ. Use a table when the cases share the same setup, action, and assertions. A simple check can stay in the top-level test.
- Cover the contract that matters. For a retry path, check the observable effect, such as one charge after a retry or the offset remaining available for replay. Add the failure cases that would catch a real regression. Skip permutations that exercise the same behavior.

## Keep scenarios independent

- Give scenarios their own mutable fixtures, mocks, and records. Use `t.Parallel()` when they can run independently. Keep tests that change process-wide state sequential and restore that state with `t.Cleanup`.
- Use `t.Context()` where supported. Use a separate bounded context for cleanup that must finish after cancellation. Synchronize on observable events or use `testing/synctest` on Go 1.25+ when virtual time models the behavior.
- Follow the repository's assertion and mocking conventions. With Testify, use `require` for prerequisites and `assert` for independent checks. Prefer existing generated mocks at dependency boundaries. Exercise real helpers and use disposable infrastructure when database or queue semantics are part of the contract.

## Verify the change

Run the affected test by name, then the package suite. Include race checks for concurrent behavior and run the relevant integration tests with their dependencies configured. Check for skipped tests before reporting coverage. When fixing a bug, verify that the focused regression fails against the old behavior and passes with the fix, when practical.
