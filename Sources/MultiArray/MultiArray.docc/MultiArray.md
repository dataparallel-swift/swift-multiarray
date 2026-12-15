# ``MultiArray``

Store each field of a Swift value in a separate contiguous buffer.

## Overview

``MultiArray`` decomposes each element into scalar fields and stores every
field in a separate contiguous buffer. Its collection interface reconstructs
ordinary Swift values at the boundary, while operations over the complete
collection can benefit from improved locality and automatic vectorisation.

The ``Generic()`` macro derives the required representation:

@Snippet(path: "Guide", slice: "point")

Use a `MultiArray` for fixed-size collections of elements whose
``Generic`` representation conforms to ``ArrayData``. You can read and replace
elements by index.

## Topics

### Getting started

- <doc:RepresentingCustomTypes>
- <doc:ConstructingArrays>
- <doc:UsingCollections>
- <doc:Serialization>
- <doc:StorageAndVectorization>
- <doc:SupportAPI>

### Collections

- ``MultiArray``
- ``MultiArrayBuffer``

### Define elements

- ``Generic``
- ``Generic()``
- ``Box()``
- ``Product``
- ``Unit``
- ``Box``
- ``RawValueRepresentation``

### Advanced representation support

- ``ArrayData``
- ``BinaryArrayData``
- ``BinaryMultiArrayError``
- ``Sum``
- ``T2``
- ``T3``
- ``T4``
- ``T5``
- ``T6``
- ``T7``
- ``T8``
- ``T9``
- ``T10``
- ``T11``
- ``T12``
- ``T13``
- ``T14``
- ``T15``
- ``T16``

### Unsafe construction

- ``MultiArrayInitializationOrder``
- ``UnsafeUninitializedMultiArrayBuffer``
- ``PartialInitializationArrayData``
