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

import Dispatch
import Foundation
import MultiArray
import Testing

private enum SynchronousInitializationError: Error, Equatable {
    case expected
}

private final class SynchronousDestructionLog: @unchecked Sendable {
    private let lock = NSLock()
    private var ids: [Int] = []

    func record(_ id: Int) {
        self.lock.lock()
        defer { self.lock.unlock() }
        self.ids.append(id)
    }

    var destroyed: [Int] {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.ids
    }
}

private final class SynchronousTracked: Sendable {
    let id: Int
    let log: SynchronousDestructionLog

    init(_ id: Int, log: SynchronousDestructionLog) {
        self.id = id
        self.log = log
    }

    deinit { self.log.record(self.id) }
}

@Suite
struct SanitizerSmokeTests {
    @Test
    func synchronousConcurrentInitializationPublishesAfterJoining() {
        let result = MultiArray<Product<Int32, Box<String>>>(
            unsafeUninitializedCapacity: 256,
            initializationOrder: .scattered
        ) { buffer, count in
            DispatchQueue.concurrentPerform(iterations: buffer.count) { iteration in
                let index = buffer.count - iteration - 1
                buffer.initializeElement(at: index, to: Product(Int32(index), Box(String(index))))
            }
            // concurrentPerform joins all writers before publishing the prefix.
            count = buffer.count
        }
        #expect(result.count == 256)
        for index in result.indices {
            #expect(result[index]._0 == Int32(index))
            #expect(result[index]._1.unbox == String(index))
        }
    }

    @Test
    func synchronousConcurrentFailureCleansUpAfterJoining() {
        let log = SynchronousDestructionLog()
        do {
            _ = try MultiArray<Product<Box<SynchronousTracked>, Box<SynchronousTracked>>>(
                unsafeUninitializedCapacity: 256,
                initializationOrder: .scattered
            ) { buffer, count throws(SynchronousInitializationError) in
                DispatchQueue.concurrentPerform(iterations: buffer.count / 2) { iteration in
                    let index = iteration * 2
                    buffer.initializeElement(at: index, to: Product(
                        Box(SynchronousTracked(index, log: log)),
                        Box(SynchronousTracked(index + 1, log: log))
                    ))
                }
                #expect(log.destroyed.isEmpty)
                #expect(count == 0) // The writes are scattered, not a prefix.
                throw .expected
            }
            Issue.record("expected construction to throw")
        }
        catch {
            #expect(error == .expected)
        }
        #expect(log.destroyed.sorted() == Array(0 ..< 256))
    }

    @Test
    func concurrentSnapshotReads() async {
        let snapshot = MultiArray(Array(0 ..< 256))
        let valid = await withTaskGroup(of: Bool.self, returning: Bool.self) { group in
            for _ in 0 ..< 8 {
                group.addTask {
                    for _ in 0 ..< 64 {
                        for index in snapshot.indices where snapshot[index] != index {
                            return false
                        }
                    }
                    return true
                }
            }
            for await result in group where !result { return false }
            return true
        }
        #expect(valid)
    }

    @Test
    func concurrentCOWDetachmentFromSnapshot() async {
        let snapshot: MultiArray<Product<Int, Box<String>>> = [
            Product(0, Box("original")),
            Product(1, Box("second")),
        ]
        let valid = await withTaskGroup(of: Bool.self, returning: Bool.self) { group in
            for index in 0 ..< 16 {
                group.addTask {
                    for _ in 0 ..< 32 {
                        var copy = snapshot
                        copy[0] = Product(index, Box("changed"))
                        guard copy[0]._0 == index,
                              copy[0]._1.unbox == "changed",
                              copy[1]._1.unbox == "second",
                              snapshot[0]._0 == 0,
                              snapshot[0]._1.unbox == "original" else { return false }
                    }
                    return true
                }
            }
            for await result in group where !result { return false }
            return true
        }
        #expect(valid)
        #expect(snapshot[0]._1.unbox == "original")
    }

    @Test
    func concurrentIndependentBoxedProducts() async {
        let total = await withTaskGroup(of: Int.self, returning: Int.self) { group in
            for i in 0 ..< 8 {
                group.addTask {
                    let original: MultiArray<Product<Int, Box<String>>> = [
                        Product(i, Box("original")),
                        Product(i + 1, Box("second")),
                    ]
                    var copy = original
                    copy[0] = Product(i + 10, Box("changed"))
                    #expect(original[0]._0 == i)
                    #expect(original[0]._1.unbox == "original")
                    #expect(copy[1]._1.unbox == "second")
                    return copy[0]._0
                }
            }

            var sum = 0
            for await value in group { sum += value }
            return sum
        }
        #expect(total == 108)
    }
}
