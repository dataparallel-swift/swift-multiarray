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

extension MultiArray {
    /// Creates an array with `count` copies of a value.
    ///
    /// Requires a nonnegative count. Reference-valued payloads are retained,
    /// not cloned.
    @inlinable
    public init(repeating value: Element, count: Int) {
        precondition(count >= 0)
        self.arrayData = .init(repeating: value.rawRepresentation, count: count)
    }

    // Swift 6.2 needs the body in the client to vectorize MultiArray.map;
    // scripts/check-vectorization.sh enforces this cross-module contract.
    /// Creates an array by generating one value for each index in `0..<count`.
    ///
    /// Requires a nonnegative count and calls the generator in index order.
    /// If it throws, initialized elements are destroyed and its error is rethrown.
    @inline(__always)
    @inlinable
    public init<Failure: Error>(count: Int, with generator: (Int) throws(Failure) -> Element) throws(Failure) {
        try self.init(unsafeUninitializedCapacity: count) { buffer, initializedCount throws(Failure) in
            var initialized = 0
            // This must also update the count when the generator throws:
            // MultiArrayData.deinit deinitializes exactly this many elements.
            defer { initializedCount = initialized }
            for i in 0 ..< count {
                let value = try generator(i)
                buffer.initializeElement(at: i, to: value)
                initialized += 1
            }
        }
    }

    /// Creates a MultiArray containing the elements of a collection.
    @inlinable
    public init<C: Collection>(_ elements: C) where Self.Element == C.Element {
        self.init(count: elements.count) { i in
            elements[elements.index(elements.startIndex, offsetBy: i)]
        }
    }

    /// Creates a MultiArray containing the elements of a sequence.
    @inlinable
    public init<S: Sequence>(_ elements: S) where Self.Element == S.Element {
        if #available(macOS 13.0.0, *), let c = elements as? any Collection<Self.Element> {
            self.init(c)
        }
        else {
            // Sequence does not provide an exact count of the number of
            // elements, so we can't directly create a MultiArray that is
            // guaranteed to contain all of the elements of the sequence in a
            // single pass. So, first buffer the sequence into a normal Array
            // (which has an optimised implementation already) and then convert
            // into a MultiArray from there (via the Collection initialiser).
            self.init(Array(elements))
        }
    }

    /// Creates an array by initializing a prefix of uninitialized storage.
    ///
    /// The closure receives the requested capacity and an `inout` count starting
    /// at zero. Initialize each slot in `0..<initializedCount` exactly once and
    /// no slots outside it. Report the prefix length even on throw so cleanup
    /// can destroy those elements. The resulting array retains the capacity.
    ///
    /// Requires a nonnegative capacity. A reported count outside `0...capacity`
    /// traps on success or throw. The view must not escape or remain in use after
    /// the closure finishes. If the closure throws, the prefix is destroyed and
    /// its typed error is rethrown. See <doc:ConstructingArrays> for examples.
    ///
    /// - Parameters:
    ///   - count: The maximum number of elements that can be initialized.
    ///   - initializingWith: A closure that initializes the buffer and reports
    ///     the number of initialized elements.
    @inlinable
    public init<Failure: Error>(
        unsafeUninitializedCapacity count: Int,
        initializingWith: (UnsafeUninitializedMultiArrayBuffer<Element>, inout Int) throws(Failure) -> Void
    ) throws(Failure) {
        precondition(count >= 0)
        let arrayData = MultiArrayData<Element.RawRepresentation>(unsafeUninitializedCapacity: count)
        let buffer = UnsafeUninitializedMultiArrayBuffer<Element>(arrayData.storage, count: count, flags: nil)
        defer {
            precondition(
                arrayData.count >= 0 && arrayData.count <= count,
                "MultiArray initialized count must be between zero and capacity"
            )
        }
        try initializingWith(buffer, &arrayData.count)
        self.arrayData = arrayData
    }
}
