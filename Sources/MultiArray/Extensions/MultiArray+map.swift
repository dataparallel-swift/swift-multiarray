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
    /// Returns an array containing the results of mapping the given closure
    /// over the array's elements.
    ///
    /// Returns `MultiArray<B>` rather than `[B]` when the receiver is statically
    /// known to be `MultiArray`. The transform runs once per element, in order.
    /// If it throws, MultiArray destroys the initialised result elements and
    /// rethrows the error.
    @inlinable
    public func map<B: Generic>(_ transform: (Self.Element) throws -> B) rethrows -> MultiArray<B> {
        // Keep the source buffer loop-invariant. Swift 6.2 and 6.3 otherwise
        // reload it through self[i] on every iteration, blocking vectorisation.
        let source = self.arrayData.storage
        // Keep the owner of source's raw pointers alive through the loop.
        // withExtendedLifetime currently blocks the vectorisation check.
        defer { _fixLifetime(self) }
        return try .init(count: self.count) { i in
            try transform(Element(from: Element.RawRepresentation.read(source, at: i)))
        }
    }
}
