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

/// Owns unfinished storage during arbitrary-order initialisation. Until `finish`, `data.count`
/// stays zero, so only this owner destroys the scattered initialised elements.
@usableFromInline
internal final class ScatteredInitializationOwner<Element>
    where Element: Generic, Element.RawRepresentation: PartialInitializationArrayData
{
    private var data: MultiArrayData<Element.RawRepresentation>?
    private var flags: UnsafeMutablePointer<UInt8>?

    @usableFromInline
    init(capacity: Int) {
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
        return UnsafeUninitializedMultiArrayBuffer(data.storage, count: data.capacity, flags: self.flags)
    }

    @usableFromInline
    func finish(initializedCount: Int) -> MultiArrayData<Element.RawRepresentation> {
        guard let data else { preconditionFailure("MultiArray initialization already finished") }
        if let flags {
            #if DEBUG
            let missingIndices = (0 ..< initializedCount).filter { flags[$0] == 0 }
            assert(missingIndices.isEmpty, "MultiArray initialization left elements \(missingIndices) uninitialized")
            let extraIndices = (initializedCount ..< data.capacity).filter { flags[$0] != 0 }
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
        // On failure the allocation still owns no prefix. Destroy only the
        // slots recorded in the flags before the allocation is released.
        if let data, let flags {
            for index in 0 ..< data.capacity where flags[index] != 0 {
                Element.RawRepresentation.deinitialize(data.storage, at: index)
            }
            flags.deallocate()
        }
    }
}
