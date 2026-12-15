# Representation Support API

Choose the representation API deliberately when writing a `MultiArray` element
by hand.

## Public element and storage API

``Generic`` and the ``Generic()`` macro define ordinary element types.
``Product``, ``Unit``, ``Box``, and ``RawValueRepresentation`` are public
representation constructors, useful when a derived representation is not
appropriate. ``Box()`` derives storage for a mutable boxed property. See
<doc:RepresentingCustomTypes> for examples and limitations.

``UnsafeUninitializedMultiArrayBuffer`` is the view passed to the unsafe
construction initialisers. The old name, `UninitializedMultiArrayData`, remains
available as a deprecated alias. See <doc:ConstructingArrays> for the distinct
prefix-cleanup and synchronous/asynchronous scattered-cleanup contracts.

``MultiArrayBuffer`` is separate reusable scratch storage. It has reference
semantics and writes in place, unlike the copy-on-write `MultiArray`. An
adapter that shares it across isolation domains must guarantee disjoint-index
access or synchronise overlapping operations. See <doc:UsingCollections>.

## Advanced protocols and helpers

``ArrayData`` defines storage operations for raw representations. To store a new
application type, conform it to ``Generic`` and decompose it into the supplied
representations. Custom `ArrayData` conformances are for specialised storage
layouts, such as a bit-packed column. They are responsible for memory safety.
``BinaryArrayData`` adds support for native binary snapshots.
``BinaryMultiArrayError`` reports snapshot decoding failures. See
<doc:Serialization> for format limitations and examples.

The `T2` through `T16` tuple-like types help write representations with
multiple fields manually. They remain public and usable, though `@Generic`
normally generates a balanced ``Product`` tree without them.

``Sum`` is public and can model a choice between two `Generic` values, but it
does **not** conform to `ArrayData`. Consequently it cannot yet be used as a
`MultiArray` element's stored raw representation.
