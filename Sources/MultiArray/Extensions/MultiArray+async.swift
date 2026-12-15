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

public extension MultiArray where Element.RawRepresentation: PartialInitializationArrayData {
    /// Creates an array by initialising its storage asynchronously.
    ///
    /// The count starts at zero. On success, initialise exactly the reported
    /// prefix, once per slot, in any order. The result retains its allocation
    /// capacity. On throw, MultiArray destroys tracked slots independently of
    /// the count and rethrows the body's error.
    ///
    /// A reported count outside `0...capacity` traps on success or throw.
    /// Keep the buffer inside the body. Concurrent writers must use distinct
    /// indices and finish before the body returns or throws. Set the count
    /// after they finish. See <doc:ConstructingArrays> for sendability
    /// requirements and examples.
    ///
    /// - Parameters:
    ///   - count: The maximum number of elements that can be initialised.
    ///   - body: A closure that initialises storage and reports the prefix length.
    @available(macOS 10.15, iOS 13, tvOS 13, watchOS 9, *)
    @inlinable
    init<Failure: Error>(
        unsafeUninitializedCapacity count: Int,
        initializingWith body: sending(UnsafeUninitializedMultiArrayBuffer<Element>, inout Int) async throws(Failure) -> Void
    ) async throws(Failure) {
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
            try await body(owner.buffer, &initializedCount)
        }
        self.arrayData = owner.finish(initializedCount: initializedCount)
    }
}
