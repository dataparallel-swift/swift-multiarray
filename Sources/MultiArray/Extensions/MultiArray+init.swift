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

/// Describes the initialization order an initializer body promises to follow.
///
/// Both orders require a fully initialized prefix on success. The order
/// determines how partially initialized storage is cleaned up on throw.
public enum MultiArrayInitializationOrder: Sendable {
    /// Initialized slots must form the reported prefix on return or throw.
    case prefix
    /// Slots may be initialized in any order; cleanup on throw does not rely on the count.
    case scattered
}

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

public extension MultiArray where Element.RawRepresentation: PartialInitializationArrayData {
    /// Creates an array with an explicit initialization order.
    ///
    /// On success, initialize exactly the reported prefix, once per slot. The
    /// count starts at zero; the result retains its allocation capacity.
    /// With `.prefix`, report all initialized slots as a prefix even on throw.
    /// With `.scattered`, slots may remain scattered on throw; cleanup ignores
    /// the reported count and tracks initialized slots only when needed.
    ///
    /// Requires nonnegative capacity and a count in `0...capacity` on success
    /// or throw; violations trap. The body's typed error is otherwise rethrown.
    /// The view must not escape. Join all concurrent writers before returning
    /// or throwing, with one writer per index. See <doc:ConstructingArrays> for
    /// sendability requirements, examples and debug checks.
    ///
    /// - Parameters:
    ///   - count: The maximum number of elements that can be initialized.
    ///   - initializationOrder: The initialization order the body promises to follow.
    ///   - body: Initializes storage and reports the successful prefix length.
    @inlinable
    init<Failure: Error>(
        unsafeUninitializedCapacity count: Int,
        initializationOrder: MultiArrayInitializationOrder,
        initializingWith body: (UnsafeUninitializedMultiArrayBuffer<Element>, inout Int) throws(Failure) -> Void
    ) throws(Failure) {
        switch initializationOrder {
            case .prefix:
                self = try Self(unsafeUninitializedCapacity: count, initializingWith: body)
            case .scattered:
                if !Element.RawRepresentation.requiresInitializationTracking {
                    self = try Self(unsafeUninitializedCapacity: count) { buffer, initializedCount throws(Failure) in
                        var reportedCount = 0
                        defer {
                            precondition(
                                reportedCount >= 0 && reportedCount <= count,
                                "MultiArray initialized count must be between zero and capacity"
                            )
                        }
                        // On throw, abandon storage with count zero rather than
                        // asking a custom prefix destructor to visit scattered slots.
                        try body(buffer, &reportedCount)
                        initializedCount = reportedCount
                    }
                    return
                }
                let owner = ScatteredInitializationOwner<Element>(capacity: count)
                var initializedCount = 0
                defer { withExtendedLifetime(owner) {} }
                do {
                    defer {
                        precondition(
                            initializedCount >= 0 && initializedCount <= count,
                            "MultiArray initialized count must be between zero and capacity"
                        )
                    }
                    try body(owner.buffer, &initializedCount)
                }
                self.arrayData = owner.finish(initializedCount: initializedCount)
        }
    }
}
