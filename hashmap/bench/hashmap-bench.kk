/* Point operations, plus persistent algebra on prebuilt operands. The point
   rows use the same count at each size. Algebra rows count whole calls;
   their labels give the operand sizes and overlap pattern. */
import kktest/bench
import hashmap/map
import hashmap/set

pub fun int/hash( i : int ) : int
  (i * 2654435761) % 1000003

fun build-map( n : int, start : int = 0, step : int = 1,
               factor : int = 1, ?hash : int -> int ) : io hmap<int,int>
  fun go( m : hmap<int,int>, i : int ) : io hmap<int,int>
    if i >= n then m
    else
      val key = start + step * i
      go(m.map/insert(key, factor * key), i + 1)
  go(map/empty(), 0)

fun repeat-io( reps : int, body : () -> io int ) : io int
  fun go( i : int, seen : int ) : io int
    if i >= reps then seen else go(i + 1, seen + body())
  go(0, 0)

fun lookup-all( m : hmap<int,int>, n : int ) : io int
  fun go( i : int, seen : int ) : io int
    if i >= n then seen else go(i + 1, seen + m.map/get(i, -1))
  go(0, 0)

// Sum the size after each removal, not just the final (empty) size.
fun remove-all( m : hmap<int,int>, n : int ) : io int
  fun go( acc : hmap<int,int>, i : int, seen : int ) : io int
    if i >= n then seen
    else
      val next = acc.map/remove(i)
      go(next, i + 1, seen + next.map/size)
  go(m, 0, 0)

fun point-ops( n : int ) : io list<measurement>
  val total = 512 * 1024
  val reps = total / n
  val m = build-map(n)
  val label = " (map of " ++ n.show ++ ")"
  [measure("insert" ++ label, total, fn() repeat-io(reps, fn() build-map(n).map/size)),
   measure("lookup" ++ label, total, fn() repeat-io(reps, fn() lookup-all(m, n))),
   measure("remove" ++ label, total, fn() repeat-io(reps, fn() remove-all(m, n)))]

// Compare all results with an order-sensitive fingerprint outside the timed
// loop, and use size and sampled values in the loop so structural sharing
// isn't penalized by a full traversal on every call.
fun measure-map-algebra( label : string, reps : int, probe : int,
                         run : () -> io hmap<int,int>, ?hash : int -> int ) : io measurement
  val result = run()
  val fingerprint = result.map/fold(0, fn(acc, k, v) (acc * 65599 + 7 * k + v) % 1000000007)
  val m = measure(label, reps, fn() repeat-io(reps, fn() {
    val out = run()
    out.map/size + out.map/get(probe, -1)
  }))
  println("check " ++ label ++ ": " ++ result.map/size.show ++ "/" ++ fingerprint.show ++ "/" ++ m.check.show)
  m

fun map-algebra( label : string, reps : int, probe : int, a : hmap<int,int>, b : hmap<int,int>,
                 ?hash : int -> int ) : io list<measurement>
  [measure-map-algebra("union " ++ label, reps, probe, fn() a.map/union(b)),
   measure-map-algebra("intersect " ++ label, reps, probe, fn() a.map/intersect(b)),
   measure-map-algebra("difference " ++ label, reps, probe, fn() a.map/difference(b))]

fun algebra-ops( n : int ) : io list<measurement>
  val reps = 256 * 1024 / n
  val ordered-reps = max(reps, 128)
  val skew-reps = if n <= 1024 then 1024 else 256
  val size-label = " " ++ n.show
  val a = build-map(n, factor = 2)
  val b = build-map(n, start = n / 2, factor = 3)
  val c = build-map(n, start = n, factor = 3)
  val small = build-map(32, start = n - 16, factor = 3)
  val ordered-hash = fn(i : int) i
  val below = build-map(n, start = 0 - n, factor = 2, ?hash = ordered-hash)
  val above = build-map(n, factor = 3, ?hash = ordered-hash)
  map-algebra("half overlap" ++ size-label, reps, n / 2, a, b) ++
    map-algebra("disjoint, interleaved" ++ size-label, reps, n, a, c) ++
    map-algebra("disjoint, ordered" ++ size-label, ordered-reps, 0, below, above, ?hash = ordered-hash) ++
    map-algebra("skew" ++ size-label ++ " x 32", skew-reps, n - 16, a, small) ++
    map-algebra("skew 32 x" ++ size-label, skew-reps, n - 16, small, a)

fun collision-ops( n : int ) : io list<measurement>
  val hash8 = fn(i : int) i % 8
  val a = build-map(n, factor = 2, ?hash = hash8)
  val b = build-map(n, start = n / 2, factor = 3, ?hash = hash8)
  map-algebra("8 buckets " ++ n.show, 64 * 1024 / n, n / 2, a, b, ?hash = hash8)

fun measure-set-algebra( label : string, reps : int, run : () -> io hset<int> ) : io measurement
  val result = run()
  val fingerprint = result.set/fold(0, fn(acc, k) (acc * 65599 + k) % 1000000007)
  val m = measure(label, reps, fn() repeat-io(reps, fn() run().set/size))
  println("check " ++ label ++ ": " ++ result.set/size.show ++ "/" ++ fingerprint.show ++ "/" ++ m.check.show)
  m

fun set-ops( n : int ) : io list<measurement>
  val reps = 256 * 1024 / n
  val a = hset(list(0, n - 1))
  val b = hset(list(n / 2, n + n / 2 - 1))
  val suffix = " half overlap " ++ n.show
  [measure-set-algebra("set union" ++ suffix, reps, fn() a.set/union(b)),
   measure-set-algebra("set intersect" ++ suffix, reps, fn() a.set/intersect(b)),
   measure-set-algebra("set difference" ++ suffix, reps, fn() a.set/difference(b))]

fun main()
  report("hashmap point operations", point-ops(1024) ++ point-ops(4096) ++ point-ops(16384))
  report("hashmap algebra", algebra-ops(1024) ++ algebra-ops(16384) ++ collision-ops(128) ++ collision-ops(512))
  report("hashset algebra", set-ops(1024) ++ set-ops(16384))
