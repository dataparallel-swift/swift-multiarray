# MultiArray

[![Swift compatibility](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fdataparallel-swift%2Fswift-multiarray%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/dataparallel-swift/swift-multiarray)
[![Platform compatibility](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fdataparallel-swift%2Fswift-multiarray%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/dataparallel-swift/swift-multiarray)

`MultiArray<Element>` is a fixed-size Swift collection that stores each scalar
field in its own contiguous buffer. This layout improves locality when processing
one field at a time and helps Swift vectorise suitable loops.

## Getting started

Add the package dependency and include the `MultiArray` product in your target.

```swift
// In the package's dependencies:
.package(url: "https://github.com/dataparallel-swift/swift-multiarray.git", from: "3.0.0")

// In the target's dependencies:
.product(name: "MultiArray", package: "swift-multiarray")
```

Import `MultiArray` and use `@Generic` to derive the storage representation
for a struct or raw-value enum. The documentation starts with a working example
and covers construction, boxed fields, and vectorisation.
[MultiArray documentation](https://swiftpackageindex.com/dataparallel-swift/swift-multiarray/documentation/multiarray)

## Development

Run tests, compiler checks and DocC with the Linux toolchain.

```sh
scripts/check-linux.sh tests codegen consumers docs
```

CI tests Swift 6.0 through 6.4 on Linux and also runs native macOS tests.
The package declares deployment targets of macOS 10.15, iOS 12, tvOS 12
and watchOS 9. The async initialiser requires iOS and tvOS 13 or later.

See the contribution guide for validation commands and the architecture notes
for storage and ownership decisions.
[Contributing](CONTRIBUTING.md) · [Architecture](docs/ARCHITECTURE.md)

## License

MultiArray is available under the [Apache License 2.0](LICENSE).
