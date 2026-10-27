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

/// A fixed-size, mutable random-access collection with struct-of-arrays storage.
///
/// Field-wise storage can improve locality and enable automatic vectorization.
/// Element replacement is supported; appending and resizing are not.
///
/// `MultiArray` has value semantics: copies initially share storage, and an
/// indexed mutation copies the storage before modifying it when necessary.
///
/// A `MultiArray` can cross isolation domains when both its element and raw
/// representation are `Sendable`. Copies may be read concurrently or mutated
/// independently: mutation detaches shared storage first. This does not make
/// concurrent access to the same mutable variable safe.
public struct MultiArray<Element> where Element: Generic, Element.RawRepresentation: ArrayData {
    @usableFromInline
    internal var arrayData: MultiArrayData<Element.RawRepresentation>

    /// Ensures this value has exclusive ownership of its storage before a
    /// mutation. Every operation that writes to `arrayData` must call this
    /// first so copies retain value semantics.
    @inlinable
    internal mutating func _prepareForMutation() {
        if !isKnownUniquelyReferenced(&self.arrayData) {
            self.arrayData = .init(from: self.arrayData)
        }
    }

    /// The number of elements in the array.
    @inlinable
    public var count: Int { arrayData.count }
}

// Storage contains raw pointers, so the compiler cannot check this conformance.
// Published storage has a fixed initialized extent; indexed writes detach it
// before mutation. Custom Generic and ArrayData conformances must also honor
// their documented purity and ownership requirements.
extension MultiArray: @unchecked Sendable
    where Element: Sendable, Element.RawRepresentation: Sendable {}
