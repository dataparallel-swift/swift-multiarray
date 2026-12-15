# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/2.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [3.1.0] - 2026-12-15

### Added

- Add synchronous construction with `initializationOrder: .scattered`. If the closure throws, MultiArray destroys the slots that were initialised. Storage that needs no element destruction also needs no tracking allocation.

### Fixed

- Throw a decoding error for a negative count in Codable input.

## [3.0.0] - 2026-10-16

### Added

- Architecture documentation
- Developer scripts for Linux and macOS builds, tests, formatting, and preflight checks
- `Generic` witnesses and structurally validated storage for `RawRepresentable` types, including `Int`/`UInt` raw values via their fixed-width representations
- `@Generic` derivation for structs: balanced tree representation with no property count limit, preserved memberwise initializers, and non-public encoded fields; inferred, conditionally compiled, and declaration-initialized immutable stored properties, and private nested types, are diagnosed
- `@Generic` derivation for raw-value enums; enums with associated values or with no possible raw type are diagnosed
- `@Box` for transparently storing mutable non-`Generic` properties, including default values, module-qualified attributes, and escaped property names; stored properties without an explicit type annotation are diagnosed, and an invalid `@Box` declaration does not cascade into `@Generic` errors
- `Box: Equatable` conformance
- Checked conditional `Sendable` conformances for the representation constructors
- Conditional `Sendable` conformance for immutable `MultiArray` snapshots with sendable elements and raw representations
- Fixed-size `MultiArrayBuffer` for reusable, reference-semantic SoA scratch with disjoint-index concurrency
- DocC guides with compiler-checked examples and a cross-version automatic-vectorization regression check
- A Swift 6.0 through 6.4 strict-concurrency signature compatibility check
- An opt-in `PartialInitializationArrayData` refinement for per-index cleanup of scattered initialization
- Async arbitrary-order prefix construction with a published initialized count and exact cleanup of partially initialized tracked representations

### Changed

- Update the project's lint and formatting rules
- Support SwiftSyntax releases from 600 through 603
- Reorganize the test suite and expand coverage for empty arrays, Boolean fields, and large arrays
- **Breaking:** Change `init(unsafeUninitializedCapacity:initializingWith:)` to report the initialized prefix for cleanup when the closure throws; counts outside `0...capacity` now trap
- **Breaking:** Make `ArrayData.rawSize(capacity:from:)` return an optional checked size
- **Breaking:** Binary snapshot encoding advances to version 2, rejecting version-1 snapshots; nested-product snapshots no longer contain unused opaque-struct padding
- **Breaking:** Add `BinaryArrayData.appendPayload` for canonical field-wise snapshot copying; custom conformances whose `Buffer` is not `UnsafeMutablePointer<Self>` must supply an implementation
- **Breaking:** Pass the synchronous unsafe initializer's buffer view by value instead of `inout`; the initialized count remains `inout`
- Rename the construction view to `UnsafeUninitializedMultiArrayBuffer`; retain `UninitializedMultiArrayData` as a deprecated source-compatible alias
- Improve `init(repeating:count:)` by decomposing the repeated value only once
- Remove redundant per-element platform integer layout assertions
- **Breaking:** Raise the minimum watchOS deployment target from 4 to 9, the oldest target supported by Swift 6.4

### Fixed

- Avoid force-unwrapping unavailable `Data` storage during binary decoding
- Reject negative or overflowing storage layouts before allocation and enforce the 16-byte maximum field alignment
- Decode binary snapshots correctly from nonzero-index `Data` slices
- Encode only initialized field prefixes after partial-capacity construction, producing the same binary snapshot as exact-capacity construction
- Reject out-of-domain `RawRepresentable` values during binary decoding
- Preserve `MultiArray` value semantics by copying shared storage before indexed mutation
- Remove unstable raw storage addresses from `MultiArray.debugDescription`
- Restore automatic vectorization of `MultiArray.map` with Swift 6.2 and later

## [2.1.0] - 2025-12-16

### Added

- Generic conformance for (unboxed) UUID and Date
- Explicit version tag in Codable instances

### Changed

- Box's type parameter from `A` to `Element`

### Fixed

- Box's payloads are correctly initialised and deinitialised

## [2.0.0] - 2025-12-10

### Added

- Protocol conformances to:
    - Equatable
    - Hashable
    - Encodable
    - Decodable
    - CustomStringConvertible
    - CustomDebugStringConvertible
    - ExpressibleByArrayLiteral
    - MutableCollection
    - RandomAccessCollection

### Changed

- Rename `Generic.Representation` to `Generic.RawRepresentation`
- Convert `Generic.from` from static function to computed property
- Convert `Generic.to` from static function to type initialiser

## [1.0.0] - 2025-11-25

### Added

- Initial release

[Unreleased]: https://github.com/dataparallel-swift/swift-multiarray/compare/3.1.0...HEAD
[3.1.0]: https://github.com/dataparallel-swift/swift-multiarray/compare/3.0.0...3.1.0
[3.0.0]: https://github.com/dataparallel-swift/swift-multiarray/compare/2.1.0...3.0.0
[2.1.0]: https://github.com/dataparallel-swift/swift-multiarray/compare/2.0.0...2.1.0
[2.0.0]: https://github.com/dataparallel-swift/swift-multiarray/compare/1.0.0...2.0.0
[1.0.0]: https://github.com/dataparallel-swift/swift-multiarray/releases/tag/1.0.0
