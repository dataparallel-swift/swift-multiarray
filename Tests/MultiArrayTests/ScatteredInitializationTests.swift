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

import Foundation
@testable import MultiArray
import Testing

private enum ScatteredConstructionError: Error, Equatable {
    case expected
}

private final class PrefixDestructionCounts: @unchecked Sendable {
    private let lock = NSLock()
    private var counts: [Int] = []

    func record(_ count: Int) {
        self.lock.lock()
        defer { self.lock.unlock() }
        self.counts.append(count)
    }

    var recorded: [Int] {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.counts
    }
}

// Safe to abandon, but prefix destruction need not be an unobservable no-op.
private struct AbandonableWord: Generic, PartialInitializationArrayData {
    typealias RawRepresentation = Self
    typealias Buffer = UnsafeMutablePointer<Self>

    static let destructions = PrefixDestructionCounts()
    var value: Int32
    var rawRepresentation: Self { self }

    init(_ value: Int32) { self.value = value }
    init(from representation: Self) { self = representation }

    static func deinitialize(_: Buffer, count: Int) {
        self.destructions.record(count)
    }
}

private final class DestructionLog {
    var destroyed: [Int] = []
}

private final class ScatteredTracked {
    let id: Int
    let log: DestructionLog

    init(_ id: Int, log: DestructionLog) {
        self.id = id
        self.log = log
    }

    deinit { self.log.destroyed.append(self.id) }
}

@Suite
struct ScatteredInitializationTests {
    @Test
    func failureDestroysExactlyTheScatteredMultiFieldValues() {
        let log = DestructionLog()
        do {
            _ = try MultiArray<Product<Box<ScatteredTracked>, Box<ScatteredTracked>>>(
                unsafeUninitializedCapacity: 8,
                initializationOrder: .scattered
            ) { buffer, count throws(ScatteredConstructionError) in
                #expect(buffer.flags != nil)
                for index in [6, 1, 4] {
                    buffer.initializeElement(at: index, to: Product(
                        Box(ScatteredTracked(index * 2, log: log)),
                        Box(ScatteredTracked(index * 2 + 1, log: log))
                    ))
                }
                #expect(log.destroyed.isEmpty)
                count = 1 // Deliberately not a description of the scattered writes.
                throw .expected
            }
            Issue.record("expected construction to throw")
        }
        catch {
            #expect(error == .expected)
        }
        #expect(log.destroyed.sorted() == [2, 3, 8, 9, 12, 13])
    }

    @Test
    func successfulTrackedPrefixRetainsCapacityAndOwnership() {
        let log = DestructionLog()
        do {
            let result = MultiArray<Box<ScatteredTracked>>(
                unsafeUninitializedCapacity: 8,
                initializationOrder: .scattered
            ) { buffer, count in
                #expect(count == 0)
                for index in [2, 0, 1] {
                    buffer.initializeElement(at: index, to: Box(ScatteredTracked(index, log: log)))
                }
                count = 3
            }
            #expect(result.count == 3)
            #expect(result.arrayData.capacity == 8)
            #expect(result.map { $0.unbox.id } == [0, 1, 2])
            #expect(log.destroyed.isEmpty)
        }
        #expect(log.destroyed.sorted() == [0, 1, 2])
    }

    @Test
    func trivialRepresentationOmitsFlagsAndProducesCanonicalSnapshot() {
        let result = MultiArray<Product<UInt8, UInt64>>(
            unsafeUninitializedCapacity: 8,
            initializationOrder: .scattered
        ) { buffer, count in
            #expect(buffer.flags == nil)
            for index in [2, 0, 1] {
                buffer.initializeElement(at: index, to: Product(UInt8(index), UInt64(index)))
            }
            count = 3
        }
        #expect(result.arrayData.capacity == 8)
        let exact = MultiArray((0 ..< 3).map { Product(UInt8($0), UInt64($0)) })
        #expect(result.encode() == exact.encode())

        do {
            _ = try MultiArray<Int32>(
                unsafeUninitializedCapacity: 8,
                initializationOrder: .scattered
            ) { buffer, _ throws(ScatteredConstructionError) in
                #expect(buffer.flags == nil)
                buffer.initializeElement(at: 6, to: 99)
                throw .expected
            }
            Issue.record("expected construction to throw")
        }
        catch {
            #expect(error == .expected)
        }
    }

    @Test
    func explicitPrefixUsesExistingCleanupWithoutTracking() {
        let log = DestructionLog()
        do {
            _ = try MultiArray<Box<ScatteredTracked>>(
                unsafeUninitializedCapacity: 8,
                initializationOrder: .prefix
            ) { buffer, count throws(ScatteredConstructionError) in
                #expect(buffer.flags == nil)
                buffer.initializeElement(at: 0, to: Box(ScatteredTracked(0, log: log)))
                count = 1
                throw .expected
            }
            Issue.record("expected construction to throw")
        }
        catch {
            #expect(error == .expected)
        }
        #expect(log.destroyed == [0])
    }

    @Test
    func untrackedFailureDoesNotDestroyTheReportedPrefix() {
        let initialEntryCount = AbandonableWord.destructions.recorded.count
        do {
            _ = try MultiArray<AbandonableWord>(
                unsafeUninitializedCapacity: 8,
                initializationOrder: .scattered
            ) { buffer, count throws(ScatteredConstructionError) in
                #expect(buffer.flags == nil)
                buffer.initializeElement(at: 6, to: AbandonableWord(99))
                count = 3
                throw .expected
            }
            Issue.record("expected construction to throw")
        }
        catch {
            #expect(error == .expected)
        }
        #expect(Array(AbandonableWord.destructions.recorded.dropFirst(initialEntryCount)) == [0])
    }

    @Test(arguments: [0, 8])
    func emptyTrackedPrefix(capacity: Int) {
        let result = MultiArray<Box<String>>(
            unsafeUninitializedCapacity: capacity,
            initializationOrder: .scattered
        ) { buffer, count in
            #expect(buffer.count == capacity)
            #expect(count == 0)
        }
        #expect(result.isEmpty)
        #expect(result.arrayData.capacity == capacity)
    }

    #if compiler(>=6.2)
    @Test
    func negativeCountTrapsOnSuccess() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            _ = MultiArray<Box<String>>(unsafeUninitializedCapacity: 1, initializationOrder: .scattered) { _, count in
                count = -1
            }
        }
        #if DEBUG
        let output = String(bytes: result?.standardErrorContent ?? [], encoding: .utf8) ?? ""
        #expect(output.contains("MultiArray initialized count must be between zero and capacity"))
        #else
        _ = result
        #endif
    }

    @Test
    func excessiveCountTrapsOnSuccess() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            _ = MultiArray<Box<String>>(unsafeUninitializedCapacity: 1, initializationOrder: .scattered) { _, count in
                count = 2
            }
        }
        #if DEBUG
        let output = String(bytes: result?.standardErrorContent ?? [], encoding: .utf8) ?? ""
        #expect(output.contains("MultiArray initialized count must be between zero and capacity"))
        #else
        _ = result
        #endif
    }

    @Test
    func negativeCountTrapsOnThrow() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            _ = try MultiArray<Box<String>>(
                unsafeUninitializedCapacity: 1,
                initializationOrder: .scattered
            ) { _, count throws(ScatteredConstructionError) in
                count = -1
                throw .expected
            }
        }
        #if DEBUG
        let output = String(bytes: result?.standardErrorContent ?? [], encoding: .utf8) ?? ""
        #expect(output.contains("MultiArray initialized count must be between zero and capacity"))
        #else
        _ = result
        #endif
    }

    @Test
    func excessiveTrivialCountTrapsOnThrow() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            _ = try MultiArray<Int32>(
                unsafeUninitializedCapacity: 1,
                initializationOrder: .scattered
            ) { _, count throws(ScatteredConstructionError) in
                count = 2
                throw .expected
            }
        }
        #if DEBUG
        let output = String(bytes: result?.standardErrorContent ?? [], encoding: .utf8) ?? ""
        #expect(output.contains("MultiArray initialized count must be between zero and capacity"))
        #else
        _ = result
        #endif
    }

    #if DEBUG
    @Test
    func trackedPrefixCompletenessAsserts() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            _ = MultiArray<Box<String>>(unsafeUninitializedCapacity: 3, initializationOrder: .scattered) { buffer, count in
                buffer.initializeElement(at: 1, to: Box("one"))
                count = 2
            }
        }
        let output = String(bytes: result?.standardErrorContent ?? [], encoding: .utf8) ?? ""
        #expect(output.contains("MultiArray initialization left elements [0] uninitialized"))
    }

    @Test
    func trackedSlotOutsidePrefixAsserts() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            _ = MultiArray<Box<String>>(unsafeUninitializedCapacity: 3, initializationOrder: .scattered) { buffer, _ in
                buffer.initializeElement(at: 2, to: Box("two"))
            }
        }
        let output = String(bytes: result?.standardErrorContent ?? [], encoding: .utf8) ?? ""
        #expect(output.contains("MultiArray initialization initialized elements [2] outside the reported prefix"))
    }
    #endif
    #endif
}
