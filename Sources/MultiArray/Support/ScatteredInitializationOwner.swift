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

/// Owns unfinished storage during arbitrary-order initialization. Until `finish`, `data.count`
/// stays zero, so only this owner destroys the scattered initialized elements.
@usableFromInline
internal final class ScatteredInitializationOwner<Element>
    where Element: Generic, Element.RawRepresentation: PartialInitializationArrayData
{
    private let capacity: Int
    private var data: MultiArrayData<Element.RawRepresentation>?
    private var flags: UnsafeMutablePointer<UInt8>?

    @usableFromInline
    init(capacity: Int) {
        precondition(capacity >= 0, "MultiArray capacity must be nonnegative")
        self.capacity = capacity
        self.data = MultiArrayData<Element.RawRepresentation>(unsafeUninitializedCapacity: capacity)
        if Element.RawRepresentation.requiresInitializationTracking, capacity > 0 {
            // One byte per index, not packed bits: adjacent element writers
            // must not perform read-modify-write on the same flag byte.
            let flags = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
            flags.initialize(repeating: 0, count: capacity)
            self.flags = flags
        }
    }

    @usableFromInline
    var buffer: UnsafeUninitializedMultiArrayBuffer<Element> {
        guard let data else { preconditionFailure("MultiArray initialization already finished") }
        return UnsafeUninitializedMultiArrayBuffer(data.storage, count: self.capacity, flags: self.flags)
    }

    /// Releases only initialized slots, then relinquishes unfinished storage.
    private func cleanup() {
        guard let data else { return }
        if let flags {
            for index in 0 ..< self.capacity where flags[index] != 0 {
                Element.RawRepresentation.deinitialize(data.storage, at: index)
            }
            flags.deallocate()
            self.flags = nil
        }
        self.data = nil
    }

    @usableFromInline
    func finish(initializedCount: Int) -> MultiArrayData<Element.RawRepresentation> {
        guard let data else { preconditionFailure("MultiArray initialization already finished") }
        if let flags {
            #if DEBUG
            let missingIndices = (0 ..< initializedCount).filter { flags[$0] == 0 }
            assert(missingIndices.isEmpty, "MultiArray initialization left elements \(missingIndices) uninitialized")
            let extraIndices = (initializedCount ..< self.capacity).filter { flags[$0] != 0 }
            assert(extraIndices.isEmpty, "MultiArray initialization initialized elements \(extraIndices) outside the reported prefix")
            #endif
            flags.deallocate()
            self.flags = nil
        }
        data.count = initializedCount
        self.data = nil
        return data
    }

    deinit {
        self.cleanup()
    }
}
