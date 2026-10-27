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

// TODO: It would be better if this is generic over the underlying storage
// method. Then, we can specialise it for raw pointers on the heap (as we have
// now), or as pointers into GPU memory, or some other format such as
// individually GC-ed arrays so that we can support O(1) zip and unzip.
//
@usableFromInline
internal final class MultiArrayData<A: ArrayData> {
    /// Determines the allocation layout and maximum storage capacity
    @usableFromInline
    let capacity: Int

    /// The number of elements actually initialised
    @usableFromInline
    var count: Int

    @usableFromInline
    let context: UnsafeMutableRawPointer

    // Field pointers use capacity-sized offsets and stay valid for this owner's
    // lifetime. Changing the initialized count must not recompute their layout.
    @usableFromInline
    let storage: A.Buffer

    /// Allocates uninitialized memory for the given number of elements.
    @inlinable
    init(unsafeUninitializedCapacity count: Int) {
        precondition(count >= 0, "MultiArray capacity must be nonnegative")
        guard let byteCount = A.rawSize(capacity: count, from: 0) else {
            preconditionFailure("MultiArray capacity cannot be represented by its storage layout")
        }
        var context = UnsafeMutableRawPointer.allocate(byteCount: byteCount, alignment: multiArrayAllocationAlignment)
        self.count = 0
        self.capacity = count
        self.context = context
        self.storage = A.reserve(capacity: count, from: &context)
    }

    /// Creates independently mutable storage containing the source elements.
    @inlinable
    init(from source: MultiArrayData<A>) {
        guard let byteCount = A.rawSize(capacity: source.count, from: 0) else {
            preconditionFailure("MultiArray capacity cannot be represented by its storage layout")
        }
        var context = UnsafeMutableRawPointer.allocate(byteCount: byteCount, alignment: multiArrayAllocationAlignment)
        self.capacity = source.count
        self.count = source.count
        self.context = context
        self.storage = A.reserve(capacity: source.count, from: &context)
        A.initialize(self.storage, from: source.storage, count: source.count)
    }

    @inlinable
    init(repeating value: A, count: Int) {
        precondition(count >= 0, "MultiArray capacity must be nonnegative")
        guard let byteCount = A.rawSize(capacity: count, from: 0) else {
            preconditionFailure("MultiArray capacity cannot be represented by its storage layout")
        }
        var context = UnsafeMutableRawPointer.allocate(byteCount: byteCount, alignment: multiArrayAllocationAlignment)
        self.capacity = count
        self.count = count
        self.context = context
        self.storage = A.reserve(capacity: count, from: &context)
        A.initialize(self.storage, repeating: value, count: count)
    }

    @inlinable
    subscript(index: Int) -> A {
        get {
            A.read(self.storage, at: index)
        }
        set(value) {
            A.write(self.storage, at: index, to: value)
        }
    }

    deinit {
        A.deinitialize(self.storage, count: self.count)
        self.context.deallocate()
    }
}
