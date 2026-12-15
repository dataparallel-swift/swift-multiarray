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

/// Describes the initialisation order an initialiser body promises to follow.
///
/// Both orders require a fully initialised prefix on success. The order
/// determines how partially initialised storage is cleaned up on throw.
public enum MultiArrayInitializationOrder: Sendable {
    /// Initialised slots must form the reported prefix on return or throw.
    case prefix
    /// Slots may be initialised in any order. Cleanup on throw uses the slots
    /// that were initialised.
    case scattered
}

extension MultiArray {
    /// Creates an array with `count` copies of a value.
    ///
    /// Requires a non-negative count. Reference-valued payloads are retained,
    /// not cloned.
    @inlinable
    public init(repeating value: Element, count: Int) {
        precondition(count >= 0)
        self.arrayData = .init(repeating: value.rawRepresentation, count: count)
    }

    // Swift 6.2 needs the body in the client to vectorise MultiArray.map.
    // scripts/check-vectorization.sh checks this across modules.
    /// Creates an array by generating one value for each index in `0..<count`.
    ///
    /// Requires a non-negative count and calls the generator in index order.
    /// If it throws, initialised elements are destroyed and its error is rethrown.
    @inline(__always)
    @inlinable
    public init<Failure: Error>(count: Int, with generator: (Int) throws(Failure) -> Element) throws(Failure) {
        try self.init(unsafeUninitializedCapacity: count) { buffer, initializedCount throws(Failure) in
            var initialized = 0
            // This must also update the count when the generator throws:
            // MultiArrayData.deinit deinitialises exactly this many elements.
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

    /// Creates an array by initialising a prefix of uninitialised storage.
    ///
    /// The closure receives a buffer view and an `inout` count starting
    /// at zero. Initialise each slot in `0..<initializedCount` exactly once and
    /// no slots outside it. Report the prefix length even on throw so cleanup
    /// can destroy those elements. The resulting array retains the capacity.
    ///
    /// Requires a non-negative capacity. A reported count outside `0...capacity`
    /// traps on success or throw. The view must not escape or remain in use after
    /// the closure finishes. If the closure throws, the prefix is destroyed and
    /// its typed error is rethrown. See <doc:ConstructingArrays> for examples.
    ///
    /// - Parameters:
    ///   - count: The maximum number of elements that can be initialised.
    ///   - initializingWith: A closure that initialises the buffer and reports
    ///     the number of initialised elements.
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
    /// Creates an array with an explicit initialisation order.
    ///
    /// On success, initialise exactly the reported prefix, once per slot. The
    /// count starts at zero. The result retains its allocation capacity.
    /// With `.prefix`, report all initialised slots as a prefix even on throw.
    /// With `.scattered`, slots may remain scattered on throw. Cleanup tracks
    /// initialised slots only when they need destruction.
    ///
    /// A negative capacity or a reported count outside `0...capacity` traps.
    /// Otherwise, the initialiser rethrows the body's error.
    /// The view must not escape. Join all concurrent writers before returning
    /// or throwing, with one writer per index. See <doc:ConstructingArrays> for
    /// sendability requirements, examples and debug checks.
    ///
    /// - Parameters:
    ///   - count: The maximum number of elements that can be initialised.
    ///   - initializationOrder: Which slots may be initialised if the body throws.
    ///   - body: Initialises storage and reports the successful prefix length.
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
