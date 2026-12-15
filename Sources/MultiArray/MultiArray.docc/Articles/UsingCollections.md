# Using Collections

Read and replace values with collection semantics, or deliberately choose shared
scratch storage.

## Fixed-size value semantics

``MultiArray`` is a `RandomAccessCollection` and `MutableCollection`, with integer
indices in `0..<count`. Indexed reads reconstruct element values. Assignments
replace existing elements. The collection has a fixed size.

Copies initially share storage. Mutating one copy detaches shared storage without
changing the other copy:

@Snippet(path: "Guide", slice: "collection")

Like `Array`, `MultiArray` retains references when copying elements. Both copies
still refer to the same objects. Replacing an element changes only that copy
of the array. Mutating a shared object can affect both copies.

The specialised ``MultiArray/map(_:)`` returns another `MultiArray`. Through a
generic `Sequence` interface, the standard `map` returns an `Array` instead.
See <doc:StorageAndVectorization> for an example that the compiler vectorises.

Both `description` and `debugDescription` include every element. For bounded
logging, describe `Array(values.prefix(limit))` rather than the whole collection.

## Across isolation domains

A `MultiArray` is `Sendable` when both `Element` and `Element.RawRepresentation`
are `Sendable`. Immutable copies can be read concurrently. Mutable copies
owned by individual tasks detach when necessary:

@Snippet(path: "Guide", slice: "snapshot-concurrency")

This does not allow concurrent access to a single shared mutable variable.
Protect such a variable with actor isolation or another synchronisation mechanism.
The tasks above share an allocation for reads and keep separate local values
for mutation.
Custom representations must follow the shared-state rules in ``Generic``
and ``ArrayData``.

## Reusable reference-semantic scratch

``MultiArrayBuffer`` holds a fixed number of initialised elements. Assignments
write in place, and all references to the owner observe the same storage:

@Snippet(path: "Guide", slice: "scratch")

This type is not a collection and does not conform to `Sendable`. An adapter
that deliberately shares it across isolation domains must keep the owner alive
and audit synchronisation: read/write pairs and multiple writes must use disjoint
logical indices, or overlapping access must be synchronised. Custom conversions
and storage operations must not introduce shared mutable state behind otherwise
disjoint indices. An adapter that declares `@unchecked Sendable` must provide
its own synchronisation. Prefer ordinary `MultiArray` snapshots unless
the algorithm specifically needs shared in-place writes.
