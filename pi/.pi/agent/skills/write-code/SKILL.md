---
name: write-code
description: "Must read before writing or editing code."
---

# Clean code

Two filters MUST govern every decision:

- **KISS**: the simplest working solution wins; cleverness is a smell.
- **YAGNI**: add nothing on speculation; the need is a license to add.

## 1. Know the change

- Read until the change is obvious, then stop. Edit only what you understand; an unknown edit is where regressions are born.
- Keep the fix inside the change that brings it. Unrelated repairs get their own change, so each diff can be reviewed and reverted on its own.

## 2. Shape it

Structure first, whole to unit: most maintainability is bought here, cheaply now and costly later, **abide and follow fervently**.

- Give a unit one job: decide, compute, or effect, never two. A unit doing two cannot be named, tested, or reused.
- Split behaviors, never switch them with a boolean flag. A flag means the unit does two things.
- Keep steps at one level of abstraction. Flatten with guard clauses; deep nesting is state the reader has to hold.
- Use a functional core and an imperative shell: pure logic in the center, side effects at the boundary. The core proves itself without mocks. Dependencies point inward; the core never calls the shell.
- Make inputs, outputs, and failure modes visible in the interface. If the design hides them, fix the design, not the tests.
- Build deep modules: a small interface over substantial implementation. Delete pass-through wrappers that add only a hop; shallow modules hide nothing.
- Keep parameters few. At five, group what travels together into a type.
- Put behavior with the data it uses. Tell objects what to do; do not pull their data out and act on it. Every call site that does duplicates the object's knowledge.
- Break message chains (`a.b.c.d()`). Ask the owner for the value. Law of Demeter: talk to immediate collaborators, not strangers reached through them.
- Depend on abstractions, not concretions. Join implementations at the boundary (Dependency Inversion).
- Give each caller the narrowest interface it can honor (Interface Segregation). Never substitute a type that cannot honor the contract (Liskov Substitution). An interface is a promise.
- Keep widely depended-on units stable. Fan-in is blast radius: change them rarely and loudly.
- Follow the language or framework's **best practices**, when appropriate: its style guide, conventions, and idioms. The native patterns its readers expect.

## 3. Name it honestly

- Name so no comment is needed. A name that needs explanation is **WRONG**.
- Use full words and the domain's vocabulary, following the codebase: `effectiveAt`, not `date`.
- Phrase booleans as questions: `isOpen`, not `notClosed`.
- Do not let names lie: a `count` that can hold `null` is not a count.
- Name magic numbers (`secondsPerDay`, not `86400`); leave `0`, `1`, `""` bare.

## 4. Make data honest

- Declare absence in the type or the name. A value that can be missing must say so; an unannounced null is a runtime lie.
- Give meaning a type or a name instead of stringly-typed values. The type is the cheapest documentation.
- Promote data clumps into a type: fields that always travel together belong together.
- Prefer immutable values and change state in the smallest scope that works. No global mutable state; it is a hidden conversation between far-apart code.

## 5. Make failure visible

- Design failure out of the interface where possible. An interface that cannot express failure beats a handler that might forget.
- Fail fast and loud, at the point of failure. Silent or late failure is a mystery for the next reader.
- Never swallow an error in an empty catch. The failure happened; the catch only unspoke it.
- Log what failed, where, and the value. A recoverable trace beats a guess.

## 6. Connect deliberately

- Keep one fact in one home: single source of truth. A simple change must not touch many places; every duplicate is a place you can forget.
- Keep a design decision inside one module, never spanning two. A spanning decision splits its reason across two homes. This is information hiding; the opposite is information leakage.
- Mark deliberate divergence explicitly. The next reader will "fix" it and break the intent.
- Prefer the standard library and existing dependencies over hand-rolled copies. Re-inventing what is installed multiplies what you maintain.

## 7. Leave nothing behind

- Ship nothing unused: no unused parameters, unreachable branches, uncalled methods. Dead code is a promise the codebase cannot keep.
- Delete rather than comment out. History lives in version control; a comment-out is a second opinion nobody asked for.
- MUST write **no comments**. If code needs a comment, rewrite the code to explain itself.
- **Exceptions to the no-comment rule**: license headers, tool directives, cited workarounds, gotchas, boundary contracts. Keep each to at most 10 words MAX.

## Verify

Review on every diff, the seven stages in order. Every diff MUST pass.

## Example

A checkout service prices orders with a discount. One diff, walked through:

1. **Know**: both call sites of the discount helper are read first; the unrelated rounding fix is left for its own change.
2. **Shape**: the pass-through `DiscountHelper` is deleted; the `isVip` flag becomes two named units and callers get only `discountFor(order)`. The discount decision lives on `Order`, the pure pricing keeps the save at the boundary, nested ifs become guards, and `order.customer.tier.rate()` becomes `order.discountRate()`. The widely used `Order` contract is unchanged. It follows the language or framework's conventions and idioms.
3. **Names**: `date` becomes `effectiveAt`, `notExpired` becomes `isActive`, and `86400` becomes `secondsPerDay`; nothing needs a comment after.
4. **Data**: a nullable `discount` now declares so in its type, `"VIP"` becomes `Tier.Vip`, and the recurring customer/tier/rate trio becomes a `PricingContext` value; state stays inside the order.
5. **Failure**: the empty catch becomes a loud failure with value and location, and the log records what failed, where, and the value.
6. **Connection**: the duplicated threshold gets one named home inside the pricing module, the deliberate legacy divergence is marked, and the hand-rolled percent helper is replaced with the standard library one.
7. **Leftovers**: the unused `legacyRate` parameter and commented-out fallback branch are deleted; no comments are added.
