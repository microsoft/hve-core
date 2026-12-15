---
description: 'Contract-focused TSDoc conventions for TypeScript reusable APIs, types, components, hooks, props, callbacks, and test helpers'
applyTo: '**/*.ts, **/*.tsx, **/*.mts, **/*.cts'
---

# TypeScript Documentation Comments

Document what a caller needs to know that the name and TypeScript signature cannot say: behavior, constraints, side effects, ownership, and failure conditions. Applies to new or materially changed declarations in `.ts`/`.tsx`/`.mts`/`.cts` and authored `.d.ts`/`.d.mts`/`.d.cts` files; do not retrofit unchanged declarations.

## What to Document vs. Skip

* **Document:** Exported functions/helpers used across modules, public classes/interfaces/types/enums whose semantics are non-obvious, shared UI components/hooks, reusable test helpers/fixtures, authored `.d.ts` declarations, and module-local helpers with hidden invariants or side effects.
* **Skip (unless carrying a non-obvious contract):** Routine test blocks (`describe`/`it`/local mocks), framework config default exports, re-export barrels (document at source), self-describing constants with units (`REQUEST_TIMEOUT_MS`), and generated/vendored code.

## Contract Content

Include only facts that apply and are not evident from the signature:

* Units and valid ranges (ms vs. s, positive safe integers) and relative path/URL resolution rules
* Input/state/filesystem mutation and ordering guarantees
* Empty or missing result shape (`[]`, `undefined`, `null`, or thrown error)
* Side effects (network, disk, timers, global state), callback timing (deferred/debounced/batched), and resource ownership (close/dispose/unsubscribe)
* For async APIs: what the promise resolves to, when it rejects, and `AbortSignal` cancellation semantics

## Syntax, Placement, and Tags

* Place `/** ... */` directly above the declaration (above the first decorator if decorated), starting with one caller-oriented summary sentence that does not restate the identifier. Put implementation reasoning in `//` comments inside bodies.
* Document props and callback options on their interface/type properties rather than nested `@param props.name` tags.
* Use tags only when they add information: `@param name - description`, `@returns description`, `@throws description`, `@remarks`, `@typeParam T - description`, `@example`, `@deprecated description` (name the replacement).
* **Avoid:** JSDoc type annotations (`@param {string}` / `@type`), modifier-duplicating tags (`@private`, `@readonly`, `@static`, `@async`), empty tags, or documenting unimplemented/planned behavior.

Update or remove comments in the same change that modifies behavior.
