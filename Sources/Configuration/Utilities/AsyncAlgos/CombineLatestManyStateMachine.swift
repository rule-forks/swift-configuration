// ===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftConfiguration open source project
//
// Copyright (c) 2025 Apple Inc. and the SwiftConfiguration project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftConfiguration project authors
//
// SPDX-License-Identifier: Apache-2.0
//
// ===----------------------------------------------------------------------===//
// ===----------------------------------------------------------------------===//
//
// This source file is part of the Swift Async Algorithms open source project
//
// Copyright (c) 2025 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
//
// ===----------------------------------------------------------------------===//

// Vendored copy of https://github.com/apple/swift-async-algorithms/pull/360
// Changed by rule.codes: the buffer is the queue of rule.codes' deque.

import Deque
import Link

@available(Configuration 1.0, *)
struct CombineLatestManyStateMachine<Element: Sendable, Failure: Error>: Sendable {
    typealias DownstreamContinuation = UnsafeContinuation<
        Result<[Element]?, Failure>, Never
    >
    typealias Base = AsyncSequence<Element, Failure> & Sendable

    private enum State: Sendable {
        struct Upstream: Sendable {
            var continuation: UnsafeContinuation<Void, Never>?
            var element: Element?
            var isFinished: Bool
        }

        case initial([any Base])

        case waitingForDemand(
            task: Task<Void, Never>,
            upstreams: ([Upstream]),
            buffer: ElementQueue<[Element]>
        )

        case combining(
            task: Task<Void, Never>,
            upstreams: ([Upstream]),
            downstreamContinuation: DownstreamContinuation,
            buffer: ElementQueue<[Element]>
        )

        case upstreamsFinished(
            buffer: ElementQueue<[Element]>
        )

        case upstreamThrew(
            error: Failure
        )

        case finished

        case modifying
    }

    private var state: State

    private let numberOfUpstreamSequences: Int

    init(bases: [any Base]) {
        self.state = .initial(bases)
        self.numberOfUpstreamSequences = bases.count
    }

    enum IteratorDeinitializedAction {
        case cancelTaskAndUpstreamContinuations(
            task: Task<Void, Never>,
            upstreamContinuations: [UnsafeContinuation<Void, Never>]
        )
    }

    mutating func iteratorDeinitialized() -> IteratorDeinitializedAction? {
        switch self.state {
        case .initial:
            return .none

        case .combining:
            preconditionFailure(
                "Internal inconsistency current state \(self.state) and received iteratorDeinitialized()"
            )

        case .waitingForDemand(let task, let upstreams, _):
            self.state = .finished

            return .cancelTaskAndUpstreamContinuations(
                task: task,
                upstreamContinuations: upstreams.map { $0.continuation }
                    .compactMap { $0 }
            )

        case .upstreamThrew, .upstreamsFinished:
            self.state = .finished

            return .none

        case .finished:
            return .none

        case .modifying:
            preconditionFailure("Invalid state")
        }
    }

    mutating func taskIsStarted(
        task: Task<Void, Never>,
        downstreamContinuation: DownstreamContinuation
    ) {
        switch self.state {
        case .initial:
            self.state = .combining(
                task: task,
                upstreams: Array(repeating: .init(isFinished: false), count: self.numberOfUpstreamSequences),
                downstreamContinuation: downstreamContinuation,
                buffer: .init()
            )

        case .combining, .waitingForDemand, .upstreamThrew, .upstreamsFinished, .finished:
            preconditionFailure("Internal inconsistency current state \(self.state) and received taskStarted()")

        case .modifying:
            preconditionFailure("Invalid state")
        }
    }

    enum ChildTaskSuspendedAction {
        case resumeContinuation(
            upstreamContinuation: UnsafeContinuation<Void, Never>
        )
    }

    mutating func childTaskSuspended(
        baseIndex: Int,
        continuation: UnsafeContinuation<Void, Never>
    ) -> ChildTaskSuspendedAction? {
        switch self.state {
        case .initial:
            preconditionFailure("Internal inconsistency current state \(self.state) and received childTaskSuspended()")

        case .upstreamsFinished:
            preconditionFailure("Internal inconsistency current state \(self.state) and received upstreamThrew()")

        case .waitingForDemand(let task, var upstreams, let buffer):
            self.state = .modifying
            upstreams[baseIndex].continuation = continuation

            self.state = .waitingForDemand(
                task: task,
                upstreams: upstreams,
                buffer: buffer
            )

            return .none

        case .combining:

            return .resumeContinuation(upstreamContinuation: continuation)

        case .upstreamThrew, .finished:
            return .resumeContinuation(
                upstreamContinuation: continuation
            )

        case .modifying:
            preconditionFailure("Invalid state")
        }
    }

    enum ElementProducedAction {
        case resumeContinuation(
            downstreamContinuation: DownstreamContinuation,
            result: Result<[Element]?, Failure>
        )
    }

    mutating func elementProduced(value: Element, atBaseIndex baseIndex: Int) -> ElementProducedAction? {
        switch self.state {
        case .initial:
            preconditionFailure("Internal inconsistency current state \(self.state) and received elementProduced()")

        case .upstreamsFinished:
            preconditionFailure("Internal inconsistency current state \(self.state) and received upstreamThrew()")

        case .waitingForDemand(let task, var upstreams, var buffer):

            var upstreamValues = upstreams.compactMap { $0.element }
            guard upstreamValues.count == self.numberOfUpstreamSequences else {
                preconditionFailure("Internal inconsistency current state \(self.state) and received elementProduced()")
            }

            self.state = .modifying

            upstreamValues[baseIndex] = value
            buffer.push(upstreamValues, to: .back)
            upstreams[baseIndex].element = value

            self.state = .waitingForDemand(
                task: task,
                upstreams: upstreams,
                buffer: buffer
            )

            return .none

        case .combining(let task, var upstreams, let downstreamContinuation, let buffer):
            precondition(
                buffer.isEmpty,
                "Internal inconsistency current state \(self.state) and the buffer is not empty"
            )
            self.state = .modifying
            upstreams[baseIndex].element = value

            let nonNilElements = upstreams.compactMap(\.element)
            guard nonNilElements.count == self.numberOfUpstreamSequences else {
                self.state = .combining(
                    task: task,
                    upstreams: upstreams,
                    downstreamContinuation: downstreamContinuation,
                    buffer: buffer
                )

                return .none
            }

            self.state = .waitingForDemand(
                task: task,
                upstreams: upstreams,
                buffer: buffer
            )

            return .resumeContinuation(
                downstreamContinuation: downstreamContinuation,
                result: .success(nonNilElements)
            )

        case .upstreamThrew, .finished:
            return .none

        case .modifying:
            preconditionFailure("Invalid state")
        }
    }

    enum UpstreamFinishedAction {
        case cancelTaskAndUpstreamContinuations(
            task: Task<Void, Never>,
            upstreamContinuations: [UnsafeContinuation<Void, Never>]
        )
        case resumeContinuationWithNilAndCancelTaskAndUpstreamContinuations(
            downstreamContinuation: DownstreamContinuation,
            task: Task<Void, Never>,
            upstreamContinuations: [UnsafeContinuation<Void, Never>]
        )
    }

    mutating func upstreamFinished(baseIndex: Int) -> UpstreamFinishedAction? {
        switch self.state {
        case .initial:
            preconditionFailure("Internal inconsistency current state \(self.state) and received upstreamFinished()")

        case .upstreamsFinished:
            preconditionFailure("Internal inconsistency current state \(self.state) and received upstreamFinished()")

        case .waitingForDemand(let task, var upstreams, let buffer):

            self.state = .modifying
            upstreams[baseIndex].isFinished = true

            guard upstreams.allSatisfy(\.isFinished) else {
                self.state = .waitingForDemand(
                    task: task,
                    upstreams: upstreams,
                    buffer: buffer
                )
                return .none
            }

            if buffer.isEmpty {
                self.state = .finished
            } else {
                self.state = .upstreamsFinished(buffer: buffer)
            }

            return .cancelTaskAndUpstreamContinuations(
                task: task,
                upstreamContinuations: upstreams.map(\.continuation).compactMap { $0 }
            )

        case .combining(let task, var upstreams, let downstreamContinuation, let buffer):

            self.state = .modifying

            let emptyUpstreamFinished = upstreams[baseIndex].element == nil
            upstreams[baseIndex].isFinished = true

            if emptyUpstreamFinished {
                self.state = .finished

                return .resumeContinuationWithNilAndCancelTaskAndUpstreamContinuations(
                    downstreamContinuation: downstreamContinuation,
                    task: task,
                    upstreamContinuations: upstreams.map(\.continuation).compactMap { $0 }
                )

            } else if upstreams.allSatisfy(\.isFinished) {
                self.state = .finished

                return .resumeContinuationWithNilAndCancelTaskAndUpstreamContinuations(
                    downstreamContinuation: downstreamContinuation,
                    task: task,
                    upstreamContinuations: upstreams.map(\.continuation).compactMap { $0 }
                )

            } else {
                self.state = .combining(
                    task: task,
                    upstreams: upstreams,
                    downstreamContinuation: downstreamContinuation,
                    buffer: buffer
                )
                return .none
            }

        case .upstreamThrew, .finished:
            return .none

        case .modifying:
            preconditionFailure("Invalid state")
        }
    }

    enum UpstreamThrewAction {
        case cancelTaskAndUpstreamContinuations(
            task: Task<Void, Never>,
            upstreamContinuations: [UnsafeContinuation<Void, Never>]
        )
        case resumeContinuationWithFailureAndCancelTaskAndUpstreamContinuations(
            downstreamContinuation: DownstreamContinuation,
            error: Failure,
            task: Task<Void, Never>,
            upstreamContinuations: [UnsafeContinuation<Void, Never>]
        )
    }

    mutating func upstreamThrew(_ error: Failure) -> UpstreamThrewAction? {
        switch self.state {
        case .initial:
            preconditionFailure("Internal inconsistency current state \(self.state) and received upstreamThrew()")

        case .upstreamsFinished:
            return .none

        case .waitingForDemand(let task, let upstreams, _):
            self.state = .upstreamThrew(
                error: error
            )

            return .cancelTaskAndUpstreamContinuations(
                task: task,
                upstreamContinuations: upstreams.map(\.continuation).compactMap { $0 }
            )

        case .combining(let task, let upstreams, let downstreamContinuation, _):
            self.state = .finished

            return .resumeContinuationWithFailureAndCancelTaskAndUpstreamContinuations(
                downstreamContinuation: downstreamContinuation,
                error: error,
                task: task,
                upstreamContinuations: upstreams.map(\.continuation).compactMap { $0 }
            )

        case .upstreamThrew, .finished:
            return .none

        case .modifying:
            preconditionFailure("Invalid state")
        }
    }

    enum CancelledAction {
        case resumeDownstreamContinuationWithNilAndCancelTaskAndUpstreamContinuations(
            downstreamContinuation: DownstreamContinuation,
            task: Task<Void, Never>,
            upstreamContinuations: [UnsafeContinuation<Void, Never>]
        )
        case cancelTaskAndUpstreamContinuations(
            task: Task<Void, Never>,
            upstreamContinuations: [UnsafeContinuation<Void, Never>]
        )
    }

    mutating func cancelled() -> CancelledAction? {
        switch self.state {
        case .initial:
            state = .finished

            return .none

        case .waitingForDemand(let task, let upstreams, _):
            self.state = .finished

            return .cancelTaskAndUpstreamContinuations(
                task: task,
                upstreamContinuations: upstreams.map(\.continuation).compactMap { $0 }
            )

        case .combining(let task, let upstreams, let downstreamContinuation, _):
            self.state = .finished

            return .resumeDownstreamContinuationWithNilAndCancelTaskAndUpstreamContinuations(
                downstreamContinuation: downstreamContinuation,
                task: task,
                upstreamContinuations: upstreams.map(\.continuation).compactMap { $0 }
            )

        case .upstreamsFinished:
            self.state = .finished

            return .none

        case .upstreamThrew, .finished:

            return .none

        case .modifying:
            preconditionFailure("Invalid state")
        }
    }

    enum NextAction {
        case startTask([any Base])
        case resumeUpstreamContinuations(
            upstreamContinuation: [UnsafeContinuation<Void, Never>]
        )
        case resumeContinuation(
            downstreamContinuation: DownstreamContinuation,
            result: Result<[Element]?, Failure>
        )
        case resumeDownstreamContinuationWithNil(DownstreamContinuation)
    }

    mutating func next(for continuation: DownstreamContinuation) -> NextAction {
        switch self.state {
        case .initial(let bases):
            return .startTask(bases)

        case .combining:
            preconditionFailure("Internal inconsistency current state \(self.state) and received next()")

        case .waitingForDemand(let task, var upstreams, var buffer):
            self.state = .modifying

            guard let element = buffer.pop(from: .front) else {
                let upstreamContinuations = upstreams.map(\.continuation).compactMap { $0 }
                for index in 0..<upstreams.count {
                    upstreams[index].continuation = nil
                }

                self.state = .combining(
                    task: task,
                    upstreams: upstreams,
                    downstreamContinuation: continuation,
                    buffer: buffer
                )

                return .resumeUpstreamContinuations(
                    upstreamContinuation: upstreamContinuations
                )
            }
            self.state = .waitingForDemand(
                task: task,
                upstreams: upstreams,
                buffer: buffer
            )

            return .resumeContinuation(
                downstreamContinuation: continuation,
                result: .success(element)
            )

        case .upstreamsFinished(var buffer):
            self.state = .modifying

            guard let element = buffer.pop(from: .front) else {
                self.state = .finished

                return .resumeDownstreamContinuationWithNil(continuation)
            }
            self.state = .upstreamsFinished(buffer: buffer)

            return .resumeContinuation(
                downstreamContinuation: continuation,
                result: .success(element)
            )

        case .upstreamThrew(let error):
            self.state = .finished

            return .resumeContinuation(downstreamContinuation: continuation, result: .failure(error))

        case .finished:
            return .resumeDownstreamContinuationWithNil(continuation)

        case .modifying:
            preconditionFailure("Invalid state")
        }
    }
}
