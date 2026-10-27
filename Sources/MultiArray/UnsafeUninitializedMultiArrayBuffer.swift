// Copyright (c) 2026 The swift-multiarray authors. All rights reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

/// A view of uninitialized storage using the surface element type.
///
/// On success, initialize exactly the prefix reported through `initializedCount`.
/// Prefix-cleanup initialization also requires that count on throw; scattered
/// initialization uses per-index tracking when needed to clean up arbitrary
/// writes on throw. Follow the enclosing initializer's lifetime and concurrency
/// contract.
/// This view does not own the allocation and must not escape the initializer.
public struct UnsafeUninitializedMultiArrayBuffer<Element> where Element: Generic, Element.RawRepresentation: ArrayData {
    @usableFromInline
    let storage: Element.RawRepresentation.Buffer

    @usableFromInline
    let flags: UnsafeMutablePointer<UInt8>?

    /// The number of slots in the uninitialized allocation.
    public let count: Int

    @usableFromInline
    init(_ storage: Element.RawRepresentation.Buffer, count: Int, flags: UnsafeMutablePointer<UInt8>?) {
        self.storage = storage
        self.count = count
        self.flags = flags
    }

    /// Initializes one slot. The caller must not initialize the same slot
    /// twice or use this view after the initializer's body completes.
    /// Tracked duplicate initialization is asserted only in debug builds and
    /// only without a race.
    @inlinable
    public func initializeElement(at index: Int, to value: consuming Element) {
        precondition(index >= 0 && index < self.count, "MultiArray initialization index out of bounds")
        if let flags = self.flags {
            assert(flags[index] == 0, "MultiArray element initialized more than once")
        }
        Element.RawRepresentation.initialize(self.storage, at: index, to: value.rawRepresentation)
        self.flags?[index] = 1
    }
}

@available(*, deprecated, renamed: "UnsafeUninitializedMultiArrayBuffer")
public typealias UninitializedMultiArrayData<Element: Generic> = UnsafeUninitializedMultiArrayBuffer<Element>
    where Element.RawRepresentation: ArrayData

extension UnsafeUninitializedMultiArrayBuffer: @unchecked Sendable
    where Element: Sendable, Element.RawRepresentation: Sendable {}
