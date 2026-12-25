import Buffer
import Buffer_Ring
import Buffer_Sharing
import Deque
import Memory
import Storage
import Store

/// The first-in, first-out queue of rule.codes' deque, with value semantics.
@available(Configuration 1.0, *)
typealias ElementQueue<Element> = Deque<
    Buffer<Buffer<Storage<Memory.Allocator<Memory.Heap>>.Contiguous<Element>>.Ring>.Shared
>
