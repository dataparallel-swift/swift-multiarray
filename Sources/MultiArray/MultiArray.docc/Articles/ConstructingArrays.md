# Constructing Arrays

Use the standard initialisers for most values. The unsafe initialisers let
you write directly into the array's storage.

## Ordinary construction

Create a ``MultiArray`` from a collection or sequence, repeat one value with
``MultiArray/init(repeating:count:)``, or generate values by index with
``MultiArray/init(count:with:)``. These initialisers manage partial
initialisation for you.

@Snippet(path: "Guide", slice: "ordinary-construction")

Counts and capacities must be non-negative. If a generating closure throws,
already initialised elements are destroyed and its error is rethrown. Repeating
a reference-valued payload retains it rather than cloning the referenced object.

## Synchronous prefix construction

The synchronous
``MultiArray/init(unsafeUninitializedCapacity:initializingWith:)-6xxxc`` gives
the closure a buffer view and an `inout` count that starts at zero.
Initialise each slot in `0..<initializedCount` exactly once. The result has
that count, which may be smaller than the requested capacity.

@Snippet(path: "Guide", slice: "sync-construction")

Update the count even if the closure throws, typically with `defer`. On throw,
MultiArray destroys the reported prefix and rethrows the closure's error.
Reporting too few elements can leak resources. A count outside `0...capacity`
traps. You are responsible for ensuring that the reported prefix contains
exactly the slots you initialised.

## Synchronous arbitrary-order construction

When the raw representation conforms to ``PartialInitializationArrayData``,
pass `initializationOrder: .scattered` when the body may throw with initialised
slots scattered throughout storage rather than forming the reported prefix:

@Snippet(path: "Guide", slice: "scattered-construction")

On success, initialise exactly the reported prefix, once per slot, with no
initialised slots outside it. The allocation retains its capacity. On failure,
MultiArray destroys tracked slots independently of the count.
The count must still lie in `0...capacity` on both success and throw.

Representations with `requiresInitializationTracking == false` need no cleanup
of individual slots and allocate no tracking flags. Otherwise, scattered mode
tracks initialised indices for cleanup and, in debug builds, asserts on duplicate
writes, missing prefix slots, or initialised slots outside the published prefix.
These checks do not replace the caller's initialisation obligations.

With `initializationOrder: .prefix`, the body must report all initialised slots
as a prefix even on throw. This matches the original synchronous initialiser,
including prefix cleanup on throw and no tracking flags. Omitting the order
continues to select the original API. These orders describe which slots may
remain initialised on failure, not a requirement to visit indices in ascending
order.

## Asynchronous arbitrary-order construction

When `Element.RawRepresentation` conforms to ``PartialInitializationArrayData``,
the async overload
``MultiArray/init(unsafeUninitializedCapacity:initializingWith:)-7w9ux`` accepts
a `sending` closure with an `inout` initialised count, initially zero, and
permits initialisation in any order, including concurrent writes to distinct
indices when both `Element` and its raw
representation are `Sendable`:

@Snippet(path: "Guide", slice: "async-construction")

The async initialiser follows the same prefix and cleanup rules as synchronous
`.scattered` construction. If the body throws, MultiArray releases the
initialised elements that need destruction and rethrows the body's error.
Cancellation takes effect when the body observes it and throws.
The async overload is available on macOS 10.15, iOS 13, tvOS 13, and watchOS 9
or later.

## Keep buffer access inside the closure

The buffer is valid only while the initialiser's closure is running.
Concurrent writes require both the element and its raw representation to
conform to `Sendable`. Assign one writer to each index and wait for every
writer before the closure returns or throws, including after cancellation.
With concurrent construction, update the count yourself after the workers
finish.
